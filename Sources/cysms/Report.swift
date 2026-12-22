import Foundation
import Recording

struct Report: Encodable {
    var recording: String
    var summary: [String] = []
    var moments: [Evidence] = []
    var files: [String] = []
    var transcript: String?
    var duration: Double?
    var engine: String?
    var imageTimes: [[Double]] = []

    mutating func addSheet(_ media: Inspection, times: [Double], plain: Bool, box: CGRect? = nil) async throws {
        let url = try await media.sheet(times, trails: !plain, box: box)
        files.append(url.path)
        imageTimes.append(times.sorted())
    }

    func output(json: Bool) throws {
        if json { try emit(self); return }
        for line in summary { print(line) }
        var previous = ""
        for row in moments {
            print(String(format: "%.3fs", row.time), row.event, row.speech == previous ? "" : row.speech)
            previous = row.speech
        }
        for path in files { print(path) }
        if let transcript { print(transcript) }
    }
}

func emit(_ value: some Encodable) throws {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.withoutEscapingSlashes, .sortedKeys]
    print(String(decoding: try encoder.encode(value), as: UTF8.self))
}

func stamp(_ t: Double) -> String { String(format: "%.3f", t) }
func boxText(_ box: CGRect) -> String { [box.minX,box.minY,box.width,box.height].map { String(Int($0)) }.joined(separator: ",") }
func sample<T>(_ values: [T], limit: Int) -> [T] {
    if values.count <= limit { return values }
    return (0..<limit).map { values[$0 * (values.count - 1) / (limit - 1)] }
}
func distinct(_ times: [Double]) -> [Double] {
    var result = [Double]()
    for t in times where result.allSatisfy({ abs($0 - t) >= 1.0 / 60 }) {
        result.append(t)
        if result.count == 12 { break }
    }
    return result.sorted()
}
