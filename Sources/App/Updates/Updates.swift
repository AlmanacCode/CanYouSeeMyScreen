import Foundation
import Sparkle

/// Sparkle checks, downloads, verifies and installs. This only decides how someone hears about a
/// new version: the notch says so once, and the menu keeps a button until they answer. A window
/// that opens by itself could cover what they are recording.
@MainActor final class Updates: NSObject, @preconcurrency SPUStandardUserDriverDelegate {
    /// The version someone has not answered yet.
    private(set) var waiting: String?
    /// The notch has already said so.
    private var announced = false
    var onChange: () -> Void = {}
    private lazy var controller = SPUStandardUpdaterController(
        startingUpdater: false, updaterDelegate: nil, userDriverDelegate: self)
    /// The Dev build has no feed, so it is never replaced by a release.
    let available = Bundle.main.object(forInfoDictionaryKey: "SUFeedURL") != nil

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
    }

    func start() { if available { controller.startUpdater() } }

    /// Opens Sparkle's window, on the waiting version if there is one.
    func check() { if available { controller.checkForUpdates(nil) } }

    var automatic: Bool {
        get { available && controller.updater.automaticallyChecksForUpdates }
        set { if available { controller.updater.automaticallyChecksForUpdates = newValue } }
    }

    func found(_ version: String) {
        if waiting != version { announced = false }
        waiting = version
        onChange()
    }
    func answered() {
        waiting = nil
        onChange()
    }
    /// Gives the version to announce to `show`, which returns false while the notch is busy.
    func announce(_ show: (String) -> Bool) {
        guard let waiting, !announced else { return }
        announced = show(waiting)
    }

    // MARK: Sparkle

    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem, andInImmediateFocus immediateFocus: Bool
    ) -> Bool { false }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool, forUpdate update: SUAppcastItem, state: SPUUserUpdateState
    ) {
        if !handleShowingUpdate { found(update.displayVersionString) }
    }

    func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) { answered() }
    func standardUserDriverWillFinishUpdateSession() { answered() }
}
