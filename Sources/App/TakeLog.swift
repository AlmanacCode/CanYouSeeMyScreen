import Foundation
import os

@MainActor final class TakeLog {
    private var steps = [(String, Date, String)]()
    var release: Date?
    var folder: String? {
        didSet {
            for (category, date, message) in steps { write(category, message, at: date) }
            steps.removeAll()
        }
    }

    func write(_ category: String, _ message: String, at date: Date = Date()) {
        guard let folder else {
            steps.append((category, date, message))
            return
        }
        let elapsed = Int(date.timeIntervalSince(release ?? date) * 1000)
        Logger(subsystem: "dev.almanac.cysms", category: category)
            .notice("\(folder, privacy: .public) \(elapsed, privacy: .public)ms \(message, privacy: .public)")
    }
}
