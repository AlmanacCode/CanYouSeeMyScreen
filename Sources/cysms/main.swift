import Foundation
import Recording

do {
    let reader = Reader()
    switch CommandLine.arguments.count {
    case 1:
        for folder in try reader.list() { print(folder.path) }
    case 2:
        let path = (CommandLine.arguments[1] as NSString).expandingTildeInPath
        let recording = try reader.read(URL(filePath: path))
        print(recording.transcript.text)
        for word in recording.transcript.words {
            print(String(format: "%.3f–%.3f", word.start, word.end), word.text)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        print(String(decoding: try encoder.encode(recording.events), as: UTF8.self))
    default:
        throw CocoaError(.fileReadInvalidFileName)
    }
} catch {
    FileHandle.standardError.write(Data("cysms [folder] — \(error.localizedDescription)\n".utf8))
    exit(1)
}
