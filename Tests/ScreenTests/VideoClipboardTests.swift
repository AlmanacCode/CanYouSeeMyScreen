import AppKit
import Recording
import Testing
@testable import App

@MainActor private func withMovie(_ body: @MainActor (URL, Data, NSPasteboard) async throws -> Void) async throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let movie = folder.appending(path: RecordingFile.movie.rawValue)
    let bytes = Data(repeating: 42, count: 32_768)
    try bytes.write(to: movie)
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    try await body(movie, bytes, board)
}

@Test @MainActor func smartCopyOffersOriginalMovieAndTextOnOneItem() async throws {
    try await withMovie { movie, bytes, board in
        try autoreleasepool { try Outbox(board).open().copy("prompt", movie: movie) }
        try Data([0]).write(to: movie, options: .atomic)
        #expect(board.pasteboardItems?.count == 1)
        #expect(board.string(forType: .string) == "prompt")
        #expect(board.data(forType: VideoClipboard.type) == bytes)
        #expect(board.string(forType: .fileURL) == nil)
    }
}

@Test @MainActor func explicitVideoCopyOmitsPromptAndProvidesFile() async throws {
    try await withMovie { movie, bytes, board in
        board.setString("prompt", forType: .string)
        try Outbox(board).open().copyVideo(movie)
        #expect(board.string(forType: .string) == nil)
        #expect(board.string(forType: .fileURL) == movie.absoluteString)
        #expect(board.data(forType: VideoClipboard.type) == bytes)
    }
}

@MainActor private final class PasteProbe: PasteTarget {
    let board: NSPasteboard
    var stillFocused = true
    var changed = false
    var replace = false
    var confirmed = true
    init(_ board: NSPasteboard) { self.board = board }

    func paste(_ insertion: String, log: TakeLog) async -> Insertion {
        #expect(board.string(forType: .string) == insertion)
        #expect(board.types?.contains(VideoClipboard.type) != true)
        if replace {
            board.clearContents()
            board.setString("newer", forType: .string)
        }
        return confirmed ? .seen : .posted
    }
}

@Test @MainActor func autoPasteOnlyOffersMovieAfterConfirmedDeliveryOnOwnedBoard() async throws {
    try await withMovie { movie, bytes, board in
        let editor = PasteProbe(board)
        for (automatic, confirmed, replace, video) in [
            (true, true, false, true), (true, false, false, false),
            (true, true, true, false), (false, false, false, true)
        ] {
            editor.confirmed = confirmed
            editor.replace = replace
            let folder = movie.deletingLastPathComponent()
            let pasted = try await Outbox(board).open(target: editor).deliver(
                text: "words", folder: folder, flow: nil, autoPaste: automatic, log: TakeLog())
            #expect(pasted == (!automatic ? .copied : confirmed ? .pasted : .posted))
            #expect(board.string(forType: .string) == (replace ? "newer" : Library.paste("words", folder: folder)))
            #expect(board.data(forType: VideoClipboard.type) == (video ? bytes : nil))
        }
    }
}

@Test @MainActor func smartPasteUsesTheSameCaptionedMovieAsShare() async throws {
    let shelf = VideoTestShelf()
    defer { shelf.remove() }
    let clip = Recording(manifest: Manifest(date: .now, duration: 2, width: 640, height: 360),
                         transcript: Transcript(text: "What is this?", words: []),
                         events: Events(pointer: [], clicks: [], strokes: []))
    let folder = try await shelf.add(clip)
    let board = NSPasteboard.withUniqueName()
    defer { board.releaseGlobally() }
    for captions in [true, false] {
        _ = try await Outbox(board).open().deliver(text: clip.transcript.text, folder: folder, flow: nil,
            autoPaste: false, log: TakeLog(), subtitles: captions)
        let expected = try await SharedVideo.prepare(folder: folder, subtitles: captions)
        let bytes = try Data(contentsOf: expected)
        #expect(board.data(forType: VideoClipboard.type) == bytes)
        #expect(board.string(forType: .string) == Library.paste(clip.transcript.text, folder: folder))
    }
}
