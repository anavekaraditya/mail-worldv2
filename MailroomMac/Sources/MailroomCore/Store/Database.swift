import Foundation
import SQLite3

public struct StoreError: Error, CustomStringConvertible { public let description: String }

enum Value { case text(String), real(Double), int(Int), null }

/// Minimal SQLite wrapper. A lock makes it safe to share; every statement is bound, never interpolated.
final class Database: @unchecked Sendable {
    private var handle: OpaquePointer?
    private let lock = NSRecursiveLock()
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    init(path: String) throws {
        guard sqlite3_open(path, &handle) == SQLITE_OK else { throw failure() }
        try run("PRAGMA foreign_keys = ON")
        try run("PRAGMA journal_mode = WAL")
    }
    deinit { sqlite3_close_v2(handle) }

    private func failure() -> StoreError { StoreError(description: String(cString: sqlite3_errmsg(handle))) }

    @discardableResult
    func run(_ sql: String, _ values: [Value] = []) throws -> [[String: Value]] {
        lock.lock(); defer { lock.unlock() }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK else { throw failure() }
        defer { sqlite3_finalize(statement) }
        for (i, value) in values.enumerated() {
            let n = Int32(i + 1)
            switch value {
            case .text(let s): sqlite3_bind_text(statement, n, s, -1, Self.transient)
            case .real(let d): sqlite3_bind_double(statement, n, d)
            case .int(let v): sqlite3_bind_int64(statement, n, Int64(v))
            case .null: sqlite3_bind_null(statement, n)
            }
        }
        var rows: [[String: Value]] = []
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return rows }
            guard code == SQLITE_ROW else { throw failure() }
            var row: [String: Value] = [:]
            for c in 0..<sqlite3_column_count(statement) {
                let name = String(cString: sqlite3_column_name(statement, c))
                switch sqlite3_column_type(statement, c) {
                case SQLITE_INTEGER: row[name] = .int(Int(sqlite3_column_int64(statement, c)))
                case SQLITE_FLOAT: row[name] = .real(sqlite3_column_double(statement, c))
                case SQLITE_NULL: row[name] = .null
                default: row[name] = .text(String(cString: sqlite3_column_text(statement, c)))
                }
            }
            rows.append(row)
        }
    }

    func transaction<T>(_ body: () throws -> T) throws -> T {
        lock.lock(); defer { lock.unlock() }
        try run("BEGIN IMMEDIATE")
        do { let result = try body(); try run("COMMIT"); return result }
        catch { _ = try? run("ROLLBACK"); throw error }
    }
}

extension Dictionary where Key == String, Value == MailroomCore.Value {
    func text(_ k: String) -> String { if case .text(let s)? = self[k] { return s }; return "" }
    func optional(_ k: String) -> String? { if case .text(let s)? = self[k] { return s }; return nil }
    func int(_ k: String) -> Int { if case .int(let i)? = self[k] { return i }; return 0 }
    func real(_ k: String) -> Double {
        switch self[k] { case .real(let d)?: return d; case .int(let i)?: return Double(i); default: return 0 }
    }
}
