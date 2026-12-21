import Foundation
import Recording

let help = """
cysms — inspect a screen recording

  cysms
  cysms show DIR [--grep TEXT]
  cysms status DIR
  cysms frame DIR TARGET... [--box X,Y,W,H | --focus] [--clean] [--compare]
  cysms grid DIR START..END [--cols N] [--rows N]
  cysms motion DIR START..END [--top N] [--strip]
  cysms clip DIR START..END [--audio]
  cysms words DIR
  cysms audio DIR

DIR is a path, recording name or latest. No arguments lists recordings newest first.
Use seconds or timeline IDs such as s1, c1 and d1 for frames. Boxes start at
the top left in native video pixels. --focus crops around the pointer. --compare
uses the last target's focus area for every panel. --clean hides the ring.
Grids take up to 16 panels. Motion takes 1–5 changes. Open printed paths locally.
"""

struct Failure: Error {
    let message: String
    init(_ message: String) { self.message = message }
    static let usage = Failure("Run cysms --help for commands and options.")
}

struct Arguments {
    var items: [String]

    mutating func flag(_ name: String) -> Bool {
        guard let i = items.firstIndex(of: name) else { return false }
        items.remove(at: i)
        return true
    }

    mutating func value(_ name: String) throws -> String? {
        guard let i = items.firstIndex(of: name) else { return nil }
        items.remove(at: i)
        guard i < items.count, !items[i].hasPrefix("--") else { throw Failure.usage }
        return items.remove(at: i)
    }

    mutating func count(_ name: String) throws -> Int {
        guard let raw = try value(name) else { return 3 }
        guard let n = Int(raw) else { throw Failure.usage }
        return n
    }

    func range(_ duration: Double) throws -> ClosedRange<Double> {
        guard items.count == 1 else { throw Failure.usage }
        let parts = items[0].components(separatedBy: "..")
        guard parts.count == 2, let start = Double(parts[0]), let end = Double(parts[1]),
              start >= 0, start < end, end <= duration else { throw MediaError.range }
        return start...end
    }

    func check() throws {
        guard items.isEmpty else { throw Failure.usage }
    }
}

func run(_ args: [String]) async throws {
    let reader = Reader()
    guard let verb = args.first else {
        let folders = try reader.list()
        if folders.isEmpty { print("No recordings yet.") }
        for folder in folders { print(folder.path) }
        return
    }
    if args.contains("--help") || verb == "-h" {
        print(help)
        return
    }
    guard args.count >= 2 else { throw Failure.usage }
    let path = args[1]
    let folder: URL
    if path == "latest" {
        guard let latest = try reader.list().first else { throw Failure("No recordings yet.") }
        folder = latest
    } else if path.contains("/") || path.hasPrefix("~") || path == "." {
        folder = URL(filePath: (path as NSString).expandingTildeInPath).standardizedFileURL
    } else {
        folder = Library.root.appending(path: path)
    }
    let media = try Inspection(folder)
    var options = Arguments(items: Array(args.dropFirst(2)))
    if !media.ready && !["show", "words", "status"].contains(verb) {
        throw Failure("The movie is unavailable, so use the listed frames or retry when ready.")
    }
    switch verb {
    case "status":
        try options.check()
        print(media.ready ? "ready" : "finalizing")
    case "show":
        let grep = try options.value("--grep")
        try options.check()
        let text = try media.show()
        if let grep {
            let lines = text.split(separator: "\n").filter { $0.localizedCaseInsensitiveContains(grep) }
            guard !lines.isEmpty else { throw Failure("No matching lines were found.") }
            print(lines.joined(separator: "\n"))
        } else {
            print(text, terminator: "")
        }
    case "words":
        try options.check()
        let transcript = media.take.transcript
        if transcript.words.isEmpty { print(transcript.text.isEmpty ? "No speech recorded." : transcript.text) }
        for word in transcript.words {
            print(String(format: "%.3f\t%.3f\t", word.start, word.end) + word.text)
        }
    case "frame":
        let clean = options.flag("--clean")
        let focus = options.flag("--focus")
        let compare = options.flag("--compare")
        var box: CGRect?
        if let raw = try options.value("--box") {
            let parts = raw.components(separatedBy: ",")
            let n = parts.compactMap { Int($0) }
            guard !focus, parts.count == 4, n.count == 4, n[0] >= 0, n[1] >= 0, n[2] > 0, n[3] > 0 else {
                throw MediaError.crop
            }
            box = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
        }
        let paths = try await media.frames(options.items, box: box, focus: focus, clean: clean, compare: compare)
        for url in paths { print(url.path) }
    case "grid":
        let columns = try options.count("--cols")
        let rows = try options.count("--rows")
        print(try await media.grid(options.range(media.duration), columns: columns, rows: rows).path)
    case "motion":
        let strip = options.flag("--strip")
        let top = try options.count("--top")
        print(try await media.motion(options.range(media.duration), top: top, strip: strip))
    case "clip":
        let audio = options.flag("--audio")
        print(try await media.clip(options.range(media.duration), audio: audio).path)
    case "audio":
        try options.check()
        print(try await media.clip(0...media.duration, audio: true).path)
    default:
        throw Failure.usage
    }
}

do {
    try await run(Array(CommandLine.arguments.dropFirst()))
} catch {
    let message = (error as? Failure)?.message ?? (error as? MediaError)?.rawValue ??
        "Could not read or write the recording, so check the folder and its permissions."
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
