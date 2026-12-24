import Foundation
import Recording

let help = """
see                      the latest 10 recordings
see REC                  one picture of the whole recording, its events and its words
see REC 10               before, during and after 0:10
see REC 9..14            six pictures from 0:09 to 0:14
see REC 9..10 --frames   consecutive video frames, up to 16 per sheet
see REC 9..14 --events   clicks, marks and switches without images
see REC "copy button"    every time it was said, with pictures of the first three
see REC 13 28 41 50      those times on one sheet

--every 0.5              the step between pictures in a stretch
--zoom [x,y,w,h]         closer: around the pointer or mark, or a box in % of the screen
--full                   video pixels

REC is @~/Movies/CanYouSeeMyScreen/TAKE, a path, a recording's name, . or latest.
"""

/// Reads what was typed. Anything that is not a time or a stretch is a phrase.
func look(_ words: [String]) throws -> Look? {
    var mode = Look.Mode.sample
    var places = [String](), every: Double?, zoom: Look.Zoom?, full = false
    var words = words[...]
    while let word = words.popFirst() {
        switch word {
        case "--events", "--frames":
            guard mode == .sample else { throw SeeError("Use just one of --events or --frames.") }
            mode = word == "--events" ? .events : .frames
        case "--full": full = true
        case "--every":
            guard let value = words.popFirst().flatMap(Double.init), value.isFinite, value >= 0.02 else {
                throw SeeError("Give --every a number of seconds, like --every 0.5.")
            }
            every = value
        case "--zoom":
            guard let box = words.first?.wholeMatch(of: /[\d.]+(,[\d.]+)+/)?.0 else { zoom = .pointer; continue }
            words.removeFirst()
            let n = box.split(separator: ",").compactMap { Double($0) }
            guard n.count == 4, n[0] < 100, n[1] < 100, n[2] > 0, n[3] > 0 else {
                throw SeeError("Give --zoom four numbers from 0 to 100, like --zoom 50,0,50,40.")
            }
            zoom = .box(CGRect(x: n[0] / 100, y: n[1] / 100, width: min(100 - n[0], n[2]) / 100,
                               height: min(100 - n[1], n[3]) / 100))
        case _ where word.hasPrefix("--"): throw SeeError("There is no \(word). Run see --help.")
        default: places.append(word)
        }
    }
    func seconds(_ text: Substring) -> Double {
        text.split(separator: ":").reduce(0) { $0 * 60 + (Double($1) ?? 0) }
    }
    if mode != .sample && (places.count != 1 || every != nil || (mode == .events && (zoom != nil || full))) {
        throw SeeError("Use see REC 9..14 --events or see REC 9..10 --frames. Do not combine with --every.")
    }
    if places.isEmpty {
        guard every == nil, zoom == nil, !full else { throw SeeError("Say where to look, like see REC 10 --full.") }
        return nil
    }
    let time = /(?:\d+:)?\d+(?:\.\d+)?/
    if places.count == 1,
       let range = places[0].wholeMatch(of: /((?:\d+:)?\d+(?:\.\d+)?)(?:\.\.|-|–)((?:\d+:)?\d+(?:\.\d+)?)/) {
        var rangeLook = Look(.range(seconds(range.1), seconds(range.2)), every: every, zoom: zoom, full: full)
        rangeLook.mode = mode
        return rangeLook
    }
    if mode != .sample { throw SeeError("Give a stretch like 9..14.") }
    guard every == nil else { throw SeeError("--every needs a stretch, like see REC 9..14 --every 0.5.") }
    if places.allSatisfy({ $0.wholeMatch(of: time) != nil }) {
        return Look(.times(places.map { seconds($0[...]) }), zoom: zoom, full: full)
    }
    if places.contains(where: { $0.wholeMatch(of: /[\d:.]+(\.\.|-|–)[\d:.]+/) != nil }) {
        throw SeeError("Ask for one stretch at a time, or a list of single times.")
    }
    return Look(.phrase(places.joined(separator: " ")), zoom: zoom, full: full)
}

func find(_ name: String) throws -> URL {
    let path = (name.hasPrefix("@") ? String(name.dropFirst()) : name).trimmingCharacters(in: .whitespaces)
    if path == "latest" {
        guard let latest = try Reader().list().first else { throw SeeError("There are no recordings yet.") }
        return latest
    }
    var url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath).standardizedFileURL
    if !path.contains("/"), !FileManager.default.fileExists(atPath: url.path) { url = Library.root.appending(path: path) }
    // A path to a file in the folder means the folder.
    if ["mp4", "md", "jpg"].contains(url.pathExtension) { url.deleteLastPathComponent() }
    guard !path.isEmpty, FileManager.default.fileExists(atPath: url.appending(path: RecordingFile.movie.rawValue).path)
            || FileManager.default.fileExists(atPath: url.appending(path: RecordingFile.manifest.rawValue).path) else {
        throw SeeError("There is no recording at \(url.path). Run see for the latest ones.")
    }
    return url
}

func list() async throws {
    let folders = try Reader().list().prefix(10)
    if folders.isEmpty { print("There are no recordings yet.") }
    for folder in folders {
        let name = folder.lastPathComponent.padding(toLength: 18, withPad: " ", startingAt: 0)
        do {
            let take = try await Reader().summary(folder)
            let words = take.words.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let start = words.count > 70 ? words.prefix(70) + "…" : words
            print(name, String(repeating: " ", count: max(0, 5 - stamp(take.duration).count)) + stamp(take.duration),
                  words.isEmpty ? " (no speech)" : " \"\(start)\"")
        } catch { print(name, "    ?  (unreadable)") }
    }
}

do {
    let words = Array(CommandLine.arguments.dropFirst())
    if words.contains("--help") || words.contains("-h") { print(help) }
    else if let name = words.first {
        let folder = try find(name)
        if let look = try look(Array(words.dropFirst())) { print(try await look.report(folder), terminator: "") }
        else { print(try await Overview.read(folder), terminator: "") }
    } else { try await list() }
} catch {
    FileHandle.standardError.write(Data((((error as? SeeError)?.message ?? error.localizedDescription) + "\n").utf8))
    exit(1)
}
