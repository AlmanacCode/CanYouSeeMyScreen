import Foundation
import Vision

func countChartTokens(at url: URL) throws {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(url: url).perform([request])
    let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
    let combined = lines.joined(separator: "\n")
    let tokens = combined.matches(of: try Regex("row_[0-9]+"))
    print(tokens.count)
}
