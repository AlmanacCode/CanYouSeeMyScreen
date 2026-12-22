import AppKit

extension Coast {
    static let detent: NSSound? = {
        let url =
            Bundle.main.url(forResource: "detent", withExtension: "wav")
            ?? Bundle.module.url(forResource: "detent", withExtension: "wav")
        return url.flatMap { NSSound(contentsOf: $0, byReference: false) }
    }()
    /// Read the sound before it is needed, so the first click is not late.
    public static func readyOpenSound() { _ = detent }
    /// Only for a click that opens the notch.
    public static func playOpenSound() {
        detent?.stop()
        detent?.play()
    }
}
