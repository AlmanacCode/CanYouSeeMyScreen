import Testing
@testable import App

/// A version found during a recording is announced afterwards, once, and stays in the menu until answered.
@Test @MainActor func aNewVersionWaitsForAFreeNotch() {
    let updates = Updates()
    var shown = [String]()
    updates.found("0.8.0")
    updates.announce { _ in false }
    updates.announce { shown.append($0); return true }
    updates.announce { shown.append($0); return true }
    #expect(shown == ["0.8.0"])
    #expect(updates.waiting == "0.8.0")
    updates.found("0.8.1")
    updates.announce { shown.append($0); return true }
    #expect(shown == ["0.8.0", "0.8.1"])
    updates.answered()
    #expect(updates.waiting == nil)
}
