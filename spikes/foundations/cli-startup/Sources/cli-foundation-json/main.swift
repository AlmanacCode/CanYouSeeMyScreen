import Foundation
struct Manifest: Decodable { var formatVersion: Int; var id: String; var durationSeconds: Double }
let path = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "manifest.json"
let data = try Data(contentsOf: URL(fileURLWithPath: path))
let m = try JSONDecoder().decode(Manifest.self, from: data)
print("\(m.id) \(m.durationSeconds)s")
