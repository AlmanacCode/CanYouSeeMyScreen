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
}
