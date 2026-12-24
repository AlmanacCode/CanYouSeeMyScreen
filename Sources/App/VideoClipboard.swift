import AppKit
import UniformTypeIdentifiers

/// Keep the movie's identity even if its folder is moved or reused. Mapping
/// does not read its frames into memory. AppKit asks for bytes only if the
/// destination chooses video, so copying to a text editor stays inexpensive.
final class VideoClipboard: NSObject, NSPasteboardItemDataProvider {
    static let type = NSPasteboard.PasteboardType(UTType.mpeg4Movie.identifier)
    private let bytes: Data

    init(movie: URL) throws {
        bytes = try Data(contentsOf: movie, options: .alwaysMapped)
        guard !bytes.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    }

    func offer(on item: NSPasteboardItem) -> Bool {
        item.setDataProvider(self, forTypes: [Self.type])
    }

    func pasteboard(_ pasteboard: NSPasteboard?, item: NSPasteboardItem,
                    provideDataForType type: NSPasteboard.PasteboardType) {
        if type == Self.type { item.setData(bytes, forType: type) }
    }

    /// The explicit action offers a file to Finder and movie bytes to chat apps.
    /// It has no text representation that might paste a local path into a chat.
    @MainActor static func copyVideo(_ url: URL, to board: NSPasteboard = .general) async throws {
        let video = try VideoClipboard(movie: url)
        let item = NSPasteboardItem()
        guard video.offer(on: item), item.setString(url.absoluteString, forType: .fileURL) else {
            throw TakeFailure.write
        }
        try Task.checkCancellation()
        RecordingPaste.stopRestoring()
        let revision = board.clearContents()
        guard board.changeCount == revision else { throw TakeFailure.changed }
        guard board.writeObjects([item]) else { throw TakeFailure.write }
        guard board.changeCount == revision, board.types?.contains(type) == true else { throw TakeFailure.changed }
    }
}
