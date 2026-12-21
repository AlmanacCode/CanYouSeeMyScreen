import os
import Foundation
@preconcurrency import ScreenCaptureKit

/// Some system permission decisions suspend the framework operation. Bound the
/// caller's wait while leaving the system free to complete its own prompt.
final class PendingCapture<Value>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<Value, Error>?

    init(_ continuation: CheckedContinuation<Value, Error>) { self.continuation = continuation }

    @discardableResult func resolve(_ result: sending Result<Value, Error>) -> Bool {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        pending?.resume(with: result)
        return pending != nil
    }
}

@MainActor func captureDeadline<Value>(
    _ operation: String, timeout: DispatchTimeInterval = .seconds(8),
    launch: (PendingCapture<Value>) -> Void
) async throws -> Value {
    try await withCheckedThrowingContinuation { continuation in
        let pending = PendingCapture(continuation)
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
            pending.resolve(.failure(CaptureError.captureTimeout(operation)))
        }
        launch(pending)
    }
}

private struct Catalog: @unchecked Sendable { let content: SCShareableContent }

@MainActor func shareableContent(onScreenOnly: Bool) async throws -> SCShareableContent {
    let catalog: Catalog = try await captureDeadline("enumerate displays") { pending in
        SCShareableContent.getExcludingDesktopWindows(false, onScreenWindowsOnly: onScreenOnly) { @Sendable content, error in
            if let content { pending.resolve(.success(Catalog(content: content))) }
            else { pending.resolve(.failure(error ?? CaptureError.displayMissing)) }
        }
    }
    return catalog.content
}


@MainActor extension SCStream {
    func activate() async throws {
        try await captureDeadline("start stream") { (pending: PendingCapture<Void>) in
            startCapture { @Sendable error in
                if let error { pending.resolve(.failure(error)) }
                else if !pending.resolve(.success(())) {
                    // The system started the stream after our request had expired.
                    Task { @MainActor in
                        do { try await self.deactivate() }
                        catch { Logger(subsystem: "dev.almanac.cysms", category: "take").error("Late stream shutdown failed code=\((error as NSError).code, privacy: .public)") }
                    }
                }
            }
        }
    }

    func deactivate() async throws {
        try await captureDeadline("stop stream") { (pending: PendingCapture<Void>) in
            stopCapture { @Sendable error in
                pending.resolve(error.map { .failure($0) } ?? .success(()))
            }
        }
    }

    func replaceFilter(_ filter: SCContentFilter) async throws {
        try await captureDeadline("change display") { (pending: PendingCapture<Void>) in
            updateContentFilter(filter) { @Sendable error in
                pending.resolve(error.map { .failure($0) } ?? .success(()))
            }
        }
    }
}
