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
        case .deliveryFailed, .unconfirmed:
            reason = "Wispr didn’t respond"
            action = "reopen Wispr"
        }
        let prefix = usedApple ? "Apple transcribed because " : ""
        return "\(prefix)\(reason) — \(action)."
    }

    case missing, stopped, signedOut, preferencesUnavailable, schemaUnavailable, helperUnavailable
    case empty, unconfirmed, historyUnavailable
    case interrupted, timeout, deliveryFailed
}

struct FlowPreferences: Decodable {
    struct Session: Decodable {
        let uuid: String
        let startTimestamp: Double

        func startedSince(_ firstFn: Date?) -> Bool {
            guard let firstFn else { return false }
            return startTimestamp >= floor(firstFn.timeIntervalSince1970 * 1000)
        }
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

    init(file: URL = FlowPreferences.folder.appending(path: "flow.sqlite")) throws {
        connection = try HistoryConnection(path: file.path)
    }
    func row(for id: String) throws -> FlowRow? { try connection.row(for: id) }
}

private final class HistoryConnection {
    private let db: OpaquePointer
    private let statement: OpaquePointer

    init(path: String) throws {
        var connection: OpaquePointer?
        guard sqlite3_open_v2(path, &connection, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              let connection else {
            sqlite3_close(connection)
            throw FlowFailure.historyUnavailable
        }
        var prepared: OpaquePointer?
        // Wispr stores rich lists as HTML in formattedText. The editor and
        // clipboard receive pastedText, including its plain-text list markers.
        // Older databases predate this column.
        let hasPaste = sqlite3_table_column_metadata(connection, nil, "History", "pastedText",
                                                    nil, nil, nil, nil, nil) == SQLITE_OK
        let query = "SELECT status, formattedText, asrText, \(hasPaste ? "pastedText" : "NULL") FROM History WHERE transcriptEntityId = ?"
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

    func row(for id: String) throws -> FlowRow? {
        defer { sqlite3_reset(statement) }
        guard sqlite3_bind_text(statement, 1, id, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
        else { throw FlowFailure.historyUnavailable }
        switch sqlite3_step(statement) {
        case SQLITE_DONE, SQLITE_BUSY: return nil
        case SQLITE_ROW:
            func column(_ index: Int32) -> String? {
                sqlite3_column_text(statement, index).map { String(cString: $0) }
            }
            return FlowRow(status: column(0), formatted: column(1), raw: column(2), pasted: column(3))
        default: throw FlowFailure.historyUnavailable
        }
    }
}

struct FlowRow: Sendable {
    let status: String?
    let formatted: String?
    let raw: String?
    var pasted: String? = nil

    // nil is still processing. An empty string is a completed silent take.
    var result: String? {
        switch status {
        case "no_audio": return ""
        case "raw_transcript" where raw?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true:
            return ""
        case "formatted":
            if let plain = pasted?.trimmingCharacters(in: .whitespacesAndNewlines), !plain.isEmpty { return plain }
            return formatted?.trimmingCharacters(in: .whitespacesAndNewlines)
        default: return nil
        }
    }
}
