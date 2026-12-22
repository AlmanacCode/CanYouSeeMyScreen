import Foundation
import Recording

let help = """
cysms                              recordings, newest first
cysms REC                          read the brief
cysms REC 12.5                     frame at 12.5 seconds
cysms REC 12.5 pointer             close-up around the pointer
cysms REC 12.5 400,300,600,200     crop X,Y,W,H in video pixels
cysms REC 10..14                   a few frames across a span
cysms REC "retry"                  times the phrase was spoken
cysms REC "retry" --context        nearby speech, drawing and frames
cysms REC 12.5 --context           same, around a specific time

REC is a folder path, . or latest. Times also accept 1:23 and '#3' for moment 3.
--plain removes the caption and pointer. --video saves a span as an MP4.
"""

struct Failure: Error {
    let message: String
    init(_ message: String) { self.message = message }
    static let usage = Failure("Run cysms --help for examples.")
}

func run(_ args: [String]) async throws {
    let reader = Reader()
    guard let path = args.first else {
        let folders = try reader.list()
        if folders.isEmpty { print("No recordings yet.") }
        for folder in folders { print(folder.path) }
        return
    }
    if path == "--help" || path == "-h" {
        print(help)
        return
    }
    var options = Array(args.dropFirst())
    func flag(_ name: String) -> Bool {
        guard let index = options.firstIndex(of: name) else { return false }
        options.remove(at: index)
        return true
    }
    let video = flag("--video")
    let plain = flag("--plain")
    let context = flag("--context")
    if context && (options.count != 1 || video) { throw Failure.usage }
    guard options.count <= 2, !options.contains(where: { $0.hasPrefix("--") }) else { throw Failure.usage }
    let local = URL(filePath: (path as NSString).expandingTildeInPath).standardizedFileURL
    let folder: URL
    if FileManager.default.fileExists(atPath: local.path) {
        folder = local
    } else if path == "latest" {
        guard let latest = try reader.list().first else { throw Failure("Record a take before using latest.") }
        folder = latest
    } else {
        guard !path.contains("/"), !path.hasPrefix("~") else { throw Failure("Type cysms followed by an existing folder.") }
        folder = Library.root.appending(path: path)
    }
    guard (try? folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else {
        throw Failure("Type cysms followed by an existing recording folder.")
    }
    if !Index.isComplete(folder) { try await Index.build(folder) }
    guard let when = options.first else {
        guard !video && !plain else { throw Failure.usage }
        print(try Inspection.show(folder), terminator: "")
        return
    }
    let media = try Inspection(folder)
    func time(_ raw: String) throws -> Double? {
        if raw.hasPrefix("#") {
            guard let n = Int(raw.dropFirst()) else { throw MediaError.target }
            return try media.moment(n)
        }
        if raw.contains(":") {
            let parts = raw.components(separatedBy: ":")
            guard parts.count == 2, let m = Int(parts[0]), m >= 0, let s = Double(parts[1]), s >= 0, s < 60
            else { throw MediaError.target }
            return media.resolveTime(Double(m) * 60 + s)
        }
        return Double(raw).map(media.resolveTime)
    }
    var box: CGRect?
    let focus = options.count == 2 && options[1] == "pointer"
    if options.count == 2 && !focus {
        let parts = options[1].components(separatedBy: ",")
        let n = parts.compactMap { Int($0) }
        guard parts.count == 4, n.count == 4, n[0] >= 0, n[1] >= 0, n[2] > 0, n[3] > 0 else {
            throw MediaError.crop
        }
        box = CGRect(x: n[0], y: n[1], width: n[2], height: n[3])
    }
    let times: [Double]
    if context {
        guard !when.contains("..") else { throw Failure.usage }
        let anchor: Double
        if let t = try time(when) {
            anchor = t
        } else {
            let hits = media.matches(when)
            guard let first = hits.first else { throw Failure("No matching phrase in the transcript.") }
            guard hits.count == 1 else {
                throw Failure("Multiple matches. Use --context with a time in seconds: " +
                              hits.prefix(12).map { String(format: "%.3f", $0) }.joined(separator: ", "))
            }
            anchor = first
        }
        let scene = try media.context(at: anchor)
        print(scene.summary)
        times = scene.times
    } else if when.contains("..") {
        let parts = when.components(separatedBy: "..")
        guard parts.count == 2, let start = try time(parts[0]), let end = try time(parts[1]),
              start >= 0, start < end, end <= media.duration else { throw MediaError.range }
        if video {
            guard !plain, options.count == 1 else { throw Failure.usage }
            print(try await media.clip(start...end).path)
            return
        }
        let count = min(6, max(3, Int(ceil(end - start))))
        times = (0..<count).map { start + (end - start) * Double($0) / Double(count - 1) }
    } else if video {
        throw Failure("Type cysms REC 10..14 --video with a start and end time.")
    } else if let t = try time(when) {
        times = [t]
    } else {
        guard options.count == 1 && !plain else { throw Failure.usage }
        let matches = media.matches(when)
        guard !matches.isEmpty else { throw Failure("Try cysms REC with a phrase from the brief.") }
        for t in matches { print(String(format: "%.3f", t)) }
        return
    }
    for url in try await media.frames(times, box: box, focus: focus, plain: plain) { print(url.path) }
}

do {
    try await run(Array(CommandLine.arguments.dropFirst()))
} catch {
    let message = (error as? Failure)?.message ?? (error as? MediaError)?.rawValue ??
        "Run cysms with the path to a complete, writable recording folder."
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}
