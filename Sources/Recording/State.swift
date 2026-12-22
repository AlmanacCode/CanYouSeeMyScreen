import CryptoKit
import Foundation

struct IndexState: Codable {
    let source: Data
    let rows: [Moment]
    var selectionVersion: Int?

    static func fingerprint(_ folder: URL) throws -> Data {
        var hash = SHA256()
        for file in [RecordingFile.manifest, .transcript, .events] {
            hash.update(data: try Data(contentsOf: folder.appending(path: file.rawValue), options: .mappedIfSafe))
        }
        return Data(hash.finalize())
    }

    static func read(_ folder: URL) throws -> IndexState {
        let url = folder.appending(path: RecordingFile.index.rawValue)
        return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    }
}
