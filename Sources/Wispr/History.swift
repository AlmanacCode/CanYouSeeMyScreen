import Foundation
import SQLite3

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
