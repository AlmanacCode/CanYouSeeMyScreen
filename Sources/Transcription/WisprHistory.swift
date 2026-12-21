import Foundation
import SQLite3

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
        case .busy:
            reason = "Wispr was already dictating"
            action = "finish that dictation first"
        case .timeout:
            reason = "Wispr took too long"
            action = "try again"
        case .historyUnavailable, .schemaUnavailable:
            reason = "Wispr’s history couldn’t be read"
            action = "check its history settings"
        case .preferencesUnavailable:
            reason = "Wispr’s settings couldn’t be read"
            action = "reopen Wispr"
        case .noSpeech:
            reason = "Wispr heard no speech"
            action = "speak closer to the microphone"
        case .helperUnavailable, .noPasteGuard:
            reason = "Wispr’s helper wasn’t ready"
            action = "reopen Wispr"
        case .interrupted:
            reason = "Wispr was interrupted"
            action = "try again"
        case .deliveryFailed, .unconfirmed:
            reason = "Wispr didn’t respond"
            action = "reopen Wispr"
        }
        let prefix = usedApple ? "Apple transcribed because " : ""
        return "\(prefix)\(reason) — \(action)."
    }

    case missing, stopped, signedOut, preferencesUnavailable, schemaUnavailable, helperUnavailable
    case busy, noPasteGuard, unconfirmed, historyUnavailable
    case interrupted, timeout, noSpeech, deliveryFailed
}

struct FlowPreferences: Decodable {
    struct Session: Decodable {
        let uuid: String
        let startTimestamp: Double
    }
    struct User: Decodable {
        let shortcuts: [String: String]?
        let email: String?
        let localDataPolicy: String?
        let commandModeEnabled: Bool?

        private enum Keys: CodingKey { case shortcuts, email, localDataPolicy, commandModeEnabled }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: Keys.self)
            shortcuts = try values.decodeIfPresent([String: String].self, forKey: .shortcuts)
            email = try values.decodeIfPresent(String.self, forKey: .email)
            localDataPolicy = try values.decodeIfPresent(String.self, forKey: .localDataPolicy)
            // An unrecognized switch value cannot establish that a feature is disabled.
            do { commandModeEnabled = try values.decodeIfPresent(Bool.self, forKey: .commandModeEnabled) }
            catch DecodingError.typeMismatch { commandModeEnabled = nil }
        }
    }
    let user: User?
    let activeDictationSession: Session?

    private enum Keys: CodingKey { case user, activeDictationSession }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        user = try values.decode(User?.self, forKey: .user)
        activeDictationSession = try values.decode(Session?.self, forKey: .activeDictationSession)
    }

    static let folder = URL.homeDirectory.appending(path: "Library/Application Support/Wispr Flow")
    static func read() throws -> Self {
        struct Config: Decodable { let prefs: FlowPreferences }
        do {
            let data = try Data(contentsOf: folder.appending(path: "config.json"))
            return try JSONDecoder().decode(Config.self, from: data).prefs
        } catch { throw FlowFailure.preferencesUnavailable }
    }
}

actor WisprHistory {
    private let connection: HistoryConnection

    init() throws { connection = try HistoryConnection() }
    func text(for id: String) throws -> String? { try connection.text(for: id) }
}

private final class HistoryConnection {
    private let db: OpaquePointer
    private let statement: OpaquePointer

    init() throws {
        let path = FlowPreferences.folder.appending(path: "flow.sqlite").path
        var connection: OpaquePointer?
        guard sqlite3_open_v2(path, &connection, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              let connection else {
            sqlite3_close(connection)
            throw FlowFailure.historyUnavailable
        }
        var prepared: OpaquePointer?
        let query = "SELECT status, formattedText FROM History WHERE transcriptEntityId = ?"
        guard sqlite3_prepare_v2(connection, query, -1, &prepared, nil) == SQLITE_OK, let prepared else {
            sqlite3_close(connection)
            throw FlowFailure.schemaUnavailable
        }
        db = connection
        statement = prepared
    }

    deinit {
        sqlite3_finalize(statement)
        sqlite3_close(db)
    }

    func text(for id: String) throws -> String? {
        defer { sqlite3_reset(statement) }
        guard sqlite3_bind_text(statement, 1, id, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
        else { throw FlowFailure.historyUnavailable }
        switch sqlite3_step(statement) {
        case SQLITE_DONE, SQLITE_BUSY: return nil
        case SQLITE_ROW:
            guard let raw = sqlite3_column_text(statement, 0) else { return nil }
            let status = String(cString: raw)
            if status == "no_audio" { throw FlowFailure.noSpeech }
            guard status == "formatted", let text = sqlite3_column_text(statement, 1) else { return nil }
            let result = String(cString: text).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !result.isEmpty else { throw FlowFailure.noSpeech }
            return result
        default: throw FlowFailure.historyUnavailable
        }
    }
}
