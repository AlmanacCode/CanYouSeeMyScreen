import AppKit
@testable import Transcription

extension Branch {
    @MainActor static func adjacent(_ field: NSTextView) async throws {
        let timeout = CommandLine.arguments.contains("timeout")
        for index in 1...10 {
            guard NSApp.isActive, try active() == nil else { print("focus", NSApp.isActive, "busy", try active() != nil); return }
            field.string = ""
            let flow = WisprFlow()
            if timeout { flow.resultDeadline = .milliseconds(1) }
            let take = try await flow.start()
            try await pause(500)
            try await speak("Purple button")
            try await pause(250)
            let result = Task { try await take.finish() }
            if timeout {
                do { _ = try await result.value }
                catch FlowFailure.timeout { print("timeout", index) }
                try await pause(2000)
            } else {
                print("A", try await result.value.text.lowercased().contains("purple"))
                post(63, .maskSecondaryFn)
                try await pause(600)
                print("B active", try active() != nil)
                try await speak("Orange menu")
                try await pause(200)
                post(63, [])
                try await pause(2100)
            }
            print("check", index, field.string.lowercased().contains("orange"),
                  field.string.lowercased().contains("purple"), flow.attemptedAt != nil, try active() == nil)
        }
    }
}
