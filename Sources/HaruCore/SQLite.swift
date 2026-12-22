// A thin layer over the SQLite that ships with macOS: no package to fetch.
import Foundation
import SQLite3

private let TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public struct SQLiteError: Error, LocalizedError {
  public let message: String
  public var errorDescription: String? { message }
}

public enum SQLValue: Equatable {
  case int(Int64)
  case text(String)
  case null

  public var int: Int64? { if case .int(let v) = self { return v } else { return nil } }
  public var text: String? { if case .text(let v) = self { return v } else { return nil } }
}

public typealias SQLRow = [String: SQLValue]

public final class Database {
  private var handle: OpaquePointer?

  public init(path: String, readOnly: Bool = false) throws {
    let flags = readOnly ? SQLITE_OPEN_READONLY : (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
    if sqlite3_open_v2(path, &handle, flags, nil) != SQLITE_OK {
      let msg = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "cannot open"
      sqlite3_close(handle)
      throw SQLiteError(message: "\(path): \(msg)")
    }
    sqlite3_busy_timeout(handle, 3000)
  }

  deinit { sqlite3_close(handle) }

  private func fail() -> SQLiteError { SQLiteError(message: String(cString: sqlite3_errmsg(handle))) }

  public func exec(_ sql: String) throws {
    if sqlite3_exec(handle, sql, nil, nil, nil) != SQLITE_OK { throw fail() }
  }

  /** Runs one statement and returns its rows (none for a write). */
  @discardableResult
  public func query(_ sql: String, _ args: [SQLValue] = []) throws -> [SQLRow] {
    var st: OpaquePointer?
    guard sqlite3_prepare_v2(handle, sql, -1, &st, nil) == SQLITE_OK else { throw fail() }
    defer { sqlite3_finalize(st) }
    for (i, a) in args.enumerated() {
      let n = Int32(i + 1)
      switch a {
      case .int(let v): sqlite3_bind_int64(st, n, v)
      case .text(let v): sqlite3_bind_text(st, n, v, -1, TRANSIENT)
      case .null: sqlite3_bind_null(st, n)
      }
    }
    var rows: [SQLRow] = []
    while true {
      let rc = sqlite3_step(st)
      if rc == SQLITE_DONE { break }
      guard rc == SQLITE_ROW else { throw fail() }
      var row: SQLRow = [:]
      for c in 0..<sqlite3_column_count(st) {
        let name = String(cString: sqlite3_column_name(st, c))
        switch sqlite3_column_type(st, c) {
        case SQLITE_NULL: row[name] = .null
        case SQLITE_INTEGER: row[name] = .int(sqlite3_column_int64(st, c))
        case SQLITE_FLOAT: row[name] = .int(Int64(sqlite3_column_double(st, c)))
        default: row[name] = .text(sqlite3_column_text(st, c).map { String(cString: $0) } ?? "")
        }
      }
      rows.append(row)
    }
    return rows
  }

  public var lastInsertId: Int64 { sqlite3_last_insert_rowid(handle) }
  public var changes: Int { Int(sqlite3_changes(handle)) }

  /** Everything in `body` or nothing. */
  public func transaction(_ body: () throws -> Void) throws {
    try exec("BEGIN IMMEDIATE")
    do {
      try body()
      try exec("COMMIT")
    } catch {
      try? exec("ROLLBACK")
      throw error
    }
  }
}
