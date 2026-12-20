import Foundation
import ScreenCaptureKit

/// Some system permission decisions suspend the framework operation. Bound the
/// caller's wait while leaving the system free to complete its own prompt.
private final class PendingCapture<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?

    init(_ continuation: CheckedContinuation<Value, Error>) { self.continuation = continuation }

    @discardableResult func resolve(_ result: Result<Value, Error>) -> Bool {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result)
        return pending != nil
    }
}

private func captureDeadline<Value>(
    _ operation: String,
    launch: (PendingCapture<Value>) -> Void
) async throws -> Value {
    try await withCheckedThrowingContinuation { continuation in
        let pending = PendingCapture(continuation)
        DispatchQueue.global().asyncAfter(deadline: .now() + 8) {
            pending.resolve(.failure(CaptureError.captureTimeout(operation)))
        }
        launch(pending)
    }
}

func shareableContent(onScreenOnly: Bool) async throws -> SCShareableContent {
    try await captureDeadline("enumerate displays") { pending in
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: onScreenOnly) { content, error in
            if let content { pending.resolve(.success(content)) }
            else { pending.resolve(.failure(error ?? CaptureError.displayMissing)) }
        }
    }
}

extension SCStream {
    func activate() async throws {
        try await captureDeadline("start stream") { (pending: PendingCapture<Void>) in
            startCapture { error in
                if let error { pending.resolve(.failure(error)) }
                else if !pending.resolve(.success(())) {
                    // The system started the stream after our request had expired.
                    self.stopCapture { _ in }
                }
            }
        }
    }

    func deactivate() async throws {
        try await captureDeadline("stop stream") { (pending: PendingCapture<Void>) in
            stopCapture { error in
                pending.resolve(error.map { .failure($0) } ?? .success(()))
            }
        }
    }

    func replaceFilter(_ filter: SCContentFilter) async throws {
        try await captureDeadline("change display") { (pending: PendingCapture<Void>) in
            updateContentFilter(filter) { error in
                pending.resolve(error.map { .failure($0) } ?? .success(()))
            }
        }
    }
}
