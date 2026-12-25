import Foundation

public enum FlowFailure: String, LocalizedError {
    public var errorDescription: String? { guidance(usedApple: false) }

    public func guidance(usedApple: Bool) -> String {
        let reason: String
        let action: String
        switch self {
        case .missing:
            reason = "Wispr isn’t installed"
            action = "install Wispr"
        case .stopped:
            reason = "Wispr isn’t running"
            action = "open Wispr"
        case .signedOut:
            reason = "Wispr is signed out"
            action = "sign in to Wispr"
        case .empty:
            reason = "Wispr returned no words"
            action = "check Wispr’s history"
        case .timeout:
            reason = "Wispr took too long"
            action = "check Wispr’s history"
        case .historyUnavailable, .schemaUnavailable:
            reason = "Wispr’s history couldn’t be read"
            action = "check its history settings"
        case .preferencesUnavailable:
            reason = "Wispr’s settings couldn’t be read"
            action = "reopen Wispr"
        case .helperUnavailable:
            reason = "Wispr’s helper wasn’t ready"
            action = "reopen Wispr"
        case .interrupted:
            reason = "Wispr was interrupted"
            action = "check Wispr’s history"
        case .released:
            reason = "the recording stopped and Wispr kept your dictation"
            action = "finish it in Wispr"
        case .deliveryFailed, .unconfirmed:
            reason = "Wispr didn’t respond"
            action = "reopen Wispr"
        }
        let prefix = usedApple ? "Apple transcribed because " : ""
        return "\(prefix)\(reason) — \(action)."
    }

    case missing, stopped, signedOut, preferencesUnavailable, schemaUnavailable, helperUnavailable
    case empty, unconfirmed, historyUnavailable
    case interrupted, timeout, deliveryFailed, released
}
