// The `todos` table. One row per to-do; a sub-item points at its parent. Nothing is ever moved between days:
// a row has the day it is planned for (`startDay`) and, once finished, the day that happened (`doneDay`).
import Foundation

public struct TodoRow: Equatable {
  public var id: Int64
  public var parentId: Int64?
  public var grp: String
  public var text: String
  public var notes: String
  /** local YYYY-MM-DD */
  public var createdDay: String
  /** local YYYY-MM-DD it is planned for: the day it joins the list */
  public var startDay: String
  public var doneAt: Int64?
  public var doneDay: String?
  public var createdAt: Int64
  public var updatedAt: Int64
  /** marked as something that has to get done */
  public var must: Bool
  /** history rows only: the text of the item this one sits under */
  public var parentText: String?

  init(_ r: SQLRow) {
    id = r["id"]?.int ?? 0
    parentId = r["parentId"]?.int
    grp = r["grp"]?.text ?? ""
    text = r["text"]?.text ?? ""
    notes = r["notes"]?.text ?? ""
    createdDay = r["createdDay"]?.text ?? ""
    startDay = r["startDay"]?.text ?? createdDay
    doneAt = r["doneAt"]?.int
    doneDay = r["doneDay"]?.text
    createdAt = r["createdAt"]?.int ?? 0
    updatedAt = r["updatedAt"]?.int ?? 0
    must = (r["must"]?.int ?? 0) != 0
    parentText = r["parentText"]?.text
  }
}

public struct DayCount: Equatable {
  public var done = 0
  public var planned = 0
  public init(done: Int = 0, planned: Int = 0) {
    self.done = done
    self.planned = planned
  }
}

public struct TodoPatch {
  public var text: String?
  public var notes: String?
  public var grp: String?
  public var startDay: String?
  public var must: Bool?
  public init() {}
}

public func nowMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }

public final class Store {
  public let db: Database

  /** `path` is a file, or ":memory:" for a list that lives only as long as the object. */
  public init(path: String) throws {
    db = try Database(path: path)
    if path != ":memory:" { try db.exec("PRAGMA journal_mode = WAL") }
    try db.exec("""
      CREATE TABLE IF NOT EXISTS todos (
        id INTEGER PRIMARY KEY AUTOINCREMENT, parentId INTEGER, grp TEXT NOT NULL DEFAULT '',
        text TEXT NOT NULL, notes TEXT NOT NULL DEFAULT '', createdDay TEXT NOT NULL, startDay TEXT NOT NULL,
        doneAt INTEGER, doneDay TEXT, createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL, pos INTEGER NOT NULL DEFAULT 0,
        must INTEGER NOT NULL DEFAULT 0);
      CREATE INDEX IF NOT EXISTS todos_done ON todos(doneDay);
      CREATE INDEX IF NOT EXISTS todos_start ON todos(startDay);
      CREATE TABLE IF NOT EXISTS group_order (name TEXT PRIMARY KEY, pos INTEGER NOT NULL);
      CREATE TABLE IF NOT EXISTS tag_colors (scope TEXT NOT NULL, name TEXT NOT NULL, color INTEGER NOT NULL, PRIMARY KEY (scope, name));
      CREATE TABLE IF NOT EXISTS projects (
        id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'planned',
        summary TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', progress TEXT NOT NULL DEFAULT '', progressDay TEXT, pos INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL, kind TEXT NOT NULL DEFAULT '',
        track TEXT NOT NULL DEFAULT '', startDay TEXT, endDay TEXT);
      CREATE TABLE IF NOT EXISTS project_events (
        id INTEGER PRIMARY KEY AUTOINCREMENT, projectId INTEGER NOT NULL, day TEXT NOT NULL, kind TEXT NOT NULL DEFAULT '',
        text TEXT NOT NULL DEFAULT '', createdAt INTEGER NOT NULL);
      CREATE INDEX IF NOT EXISTS project_events_project ON project_events(projectId);
      CREATE TABLE IF NOT EXISTS key_dates (
        id INTEGER PRIMARY KEY AUTOINCREMENT, text TEXT NOT NULL, day TEXT NOT NULL, endDay TEXT NOT NULL, color INTEGER NOT NULL DEFAULT 0,
        createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL, notes TEXT NOT NULL DEFAULT '', kind TEXT NOT NULL DEFAULT '', time TEXT NOT NULL DEFAULT '');
      """)
    // a list from before items could be moved: they were in the order they were added
    let cols = try db.query("PRAGMA table_info(todos)").compactMap { $0["name"]?.text }
    if !cols.contains("pos") {
      try db.exec("ALTER TABLE todos ADD COLUMN pos INTEGER NOT NULL DEFAULT 0; UPDATE todos SET pos = id;")
    }
    // and from before one could be marked as a must: none is
    // projects from before one could be given a kind: none has one
    let pcols = try db.query("PRAGMA table_info(projects)").compactMap { $0["name"]?.text }
    if !pcols.contains("kind") { try db.exec("ALTER TABLE projects ADD COLUMN kind TEXT NOT NULL DEFAULT ''") }
    // nor a track, nor dates: one already closed ended the day it was last touched
    if !pcols.contains("track") {
      try db.exec("""
        ALTER TABLE projects ADD COLUMN track TEXT NOT NULL DEFAULT '';
        ALTER TABLE projects ADD COLUMN startDay TEXT;
        ALTER TABLE projects ADD COLUMN endDay TEXT;
        UPDATE projects SET endDay = date(updatedAt / 1000, 'unixepoch', 'localtime') WHERE status IN ('completed', 'dropped');
        """)
    }
    // nor a place to say how it is going
    if !pcols.contains("progress") {
      try db.exec("ALTER TABLE projects ADD COLUMN progress TEXT NOT NULL DEFAULT ''; ALTER TABLE projects ADD COLUMN progressDay TEXT;")
    }
    // until writing up and being under review were told apart, "review" was the name of writing up
    if (try db.query("PRAGMA user_version").first?["user_version"]?.int ?? 0) < 1 {
      try db.exec("UPDATE projects SET status = 'writing' WHERE status = 'review'; PRAGMA user_version = 1;")
    }
    // dates from before one could carry notes: none has any
    let dcols = try db.query("PRAGMA table_info(key_dates)").compactMap { $0["name"]?.text }
    if !dcols.contains("notes") { try db.exec("ALTER TABLE key_dates ADD COLUMN notes TEXT NOT NULL DEFAULT ''") }
    // nor a kind: none has one (the `color` column is from then, when each date had a colour of its own; it is no longer read)
    if !dcols.contains("kind") { try db.exec("ALTER TABLE key_dates ADD COLUMN kind TEXT NOT NULL DEFAULT ''") }
    // nor a time of day
    if !dcols.contains("time") { try db.exec("ALTER TABLE key_dates ADD COLUMN time TEXT NOT NULL DEFAULT ''") }
    if !cols.contains("must") { try db.exec("ALTER TABLE todos ADD COLUMN must INTEGER NOT NULL DEFAULT 0") }
  }

  private func rows(_ sql: String, _ args: [SQLValue] = []) throws -> [TodoRow] {
    try db.query(sql, args).map(TodoRow.init)
  }

  public func getTodo(_ id: Int64) throws -> TodoRow? {
    try rows("SELECT * FROM todos WHERE id = ?", [.int(id)]).first
  }

  @discardableResult
  public func addTodo(parentId: Int64?, grp: String, text: String, notes: String, createdDay: String, startDay: String? = nil, must: Bool = false, now: Int64 = nowMs()) throws -> Int64 {
    try db.query(
      "INSERT INTO todos (parentId, grp, text, notes, createdDay, startDay, createdAt, updatedAt, must, pos) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, (SELECT coalesce(max(pos), 0) + 1 FROM todos))",
      [parentId.map { .int($0) } ?? .null, .text(grp), .text(text), .text(notes), .text(createdDay), .text(startDay ?? createdDay), .int(now), .int(now), .int(must ? 1 : 0)])
    return db.lastInsertId
  }

  /** Change the text, the notes, the group or the day it is planned for; sub-items follow their parent to its new group and day. */
  public func updateTodo(_ id: Int64, _ patch: TodoPatch, now: Int64 = nowMs()) throws {
    guard let cur = try getTodo(id) else { return }
    try db.transaction {
      try db.query(
        "UPDATE todos SET text = ?, notes = ?, grp = ?, startDay = ?, must = ?, updatedAt = ? WHERE id = ?",
        [.text(patch.text ?? cur.text), .text(patch.notes ?? cur.notes), .text(patch.grp ?? cur.grp), .text(patch.startDay ?? cur.startDay), .int((patch.must ?? cur.must) ? 1 : 0), .int(now), .int(id)])
      if let d = patch.startDay, d != cur.startDay {
        try db.query("UPDATE todos SET startDay = ? WHERE parentId = ? AND doneAt IS NULL", [.text(d), .int(id)])
      }
      if let g = patch.grp, g != cur.grp {
        try db.query("UPDATE todos SET grp = ? WHERE parentId = ?", [.text(g), .int(id)])
      }
    }
  }

  /** `doneAt` nil reopens it. */
  public func setTodoDone(_ id: Int64, doneAt: Int64?, doneDay: String?) throws {
    try db.query(
      "UPDATE todos SET doneAt = ?, doneDay = ?, updatedAt = ? WHERE id = ?",
      [doneAt.map { .int($0) } ?? .null, doneDay.map { .text($0) } ?? .null, .int(doneAt ?? nowMs()), .int(id)])
  }

  /** Removes the item and its sub-items; returns how many rows went. */
  @discardableResult
  public func deleteTodo(_ id: Int64) throws -> Int {
    try db.query("DELETE FROM todos WHERE id = ? OR parentId = ?", [.int(id), .int(id)])
    return db.changes
  }

  /**
   * The rows of a day's list, oldest first. Up to today: the top-level items planned for that day or earlier that
   * were not finished before it (still open, finished that day or later, or with such a sub-item), and all of
   * their sub-items; for today itself that is everything open plus what was finished today. A day still to
   * come: only the open items planned for exactly that day (what is open now will have carried over by then,
   * or been finished; it is not repeated on every future day).
   */
  public func todosForDay(_ day: String, today: String) throws -> [TodoRow] {
    if day > today {
      return try rows("""
        WITH top AS (SELECT id FROM todos WHERE parentId IS NULL AND startDay = ? AND doneAt IS NULL)
        SELECT * FROM todos WHERE id IN (SELECT id FROM top) OR parentId IN (SELECT id FROM top) ORDER BY pos, id
        """, [.text(day)])
    }
    return try rows("""
      WITH top AS (
        SELECT id FROM todos t WHERE parentId IS NULL AND startDay <= ?
          AND (doneAt IS NULL OR doneDay >= ? OR EXISTS (SELECT 1 FROM todos c WHERE c.parentId = t.id AND (c.doneAt IS NULL OR c.doneDay >= ?))))
      SELECT * FROM todos WHERE id IN (SELECT id FROM top) OR parentId IN (SELECT id FROM top) ORDER BY pos, id
      """, [.text(day), .text(day), .text(day)])
  }

  /** How many top-level items are open on today's list (they carry over into the days to come). */
  public func openTodoCount(today: String) throws -> Int {
    let r = try db.query("SELECT count(*) AS n FROM todos WHERE parentId IS NULL AND doneAt IS NULL AND startDay <= ?", [.text(today)])
    return Int(r.first?["n"]?.int ?? 0)
  }

  /**
   * A month ('YYYY-MM') at a glance: per day, how many items were finished on it, and how many open top-level
   * items are planned for it (days after today only; before that they are simply on the list).
   */
  public func todoMonth(_ month: String, today: String) throws -> [String: DayCount] {
    var out: [String: DayCount] = [:]
    for r in try db.query("SELECT doneDay AS d, count(*) AS n FROM todos WHERE doneDay LIKE ? GROUP BY doneDay", [.text("\(month)-%")]) {
      if let d = r["d"]?.text { out[d, default: DayCount()].done = Int(r["n"]?.int ?? 0) }
    }
    for r in try db.query(
      "SELECT startDay AS d, count(*) AS n FROM todos WHERE parentId IS NULL AND doneAt IS NULL AND startDay > ? AND startDay LIKE ? GROUP BY startDay",
      [.text(today), .text("\(month)-%")]) {
      if let d = r["d"]?.text { out[d, default: DayCount()].planned = Int(r["n"]?.int ?? 0) }
    }
    return out
  }

  /** Days on which something was finished, newest first, strictly before `before` when given. */
  public func todoDoneDays(before: String?, limit: Int) throws -> [String] {
    let r = try before.map {
      try db.query("SELECT DISTINCT doneDay FROM todos WHERE doneDay IS NOT NULL AND doneDay < ? ORDER BY doneDay DESC LIMIT ?", [.text($0), .int(Int64(limit))])
    } ?? db.query("SELECT DISTINCT doneDay FROM todos WHERE doneDay IS NOT NULL ORDER BY doneDay DESC LIMIT ?", [.int(Int64(limit))])
    return r.compactMap { $0["doneDay"]?.text }
  }

  /** What was finished on these days, with the text of the item each one sits under (`parentText`). */
  public func todosDoneOn(_ days: [String]) throws -> [TodoRow] {
    if days.isEmpty { return [] }
    let marks = days.map { _ in "?" }.joined(separator: ",")
    return try rows(
      "SELECT t.*, p.text AS parentText FROM todos t LEFT JOIN todos p ON p.id = t.parentId WHERE t.doneDay IN (\(marks)) ORDER BY t.doneAt, t.id",
      days.map { .text($0) })
  }

  /** Group names in use, most recently used first. */
  public func todoGroups(limit: Int = 30) throws -> [String] {
    try db.query("SELECT grp, max(id) AS last FROM todos WHERE grp != '' GROUP BY grp ORDER BY last DESC LIMIT ?", [.int(Int64(limit))]).compactMap { $0["grp"]?.text }
  }

  /**
   * Puts these items in this order among themselves: the places they hold now are handed out again, first to
   * last, so items not named (on another day, or hidden) stay where they were relative to the rest.
   */
  public func reorder(_ ids: [Int64]) throws {
    if ids.count < 2 { return }
    let marks = ids.map { _ in "?" }.joined(separator: ",")
    let rows = try db.query("SELECT id, pos FROM todos WHERE id IN (\(marks))", ids.map { .int($0) })
    let have = Set(rows.compactMap { $0["id"]?.int })
    let places = rows.compactMap { $0["pos"]?.int }.sorted()
    let order = ids.filter { have.contains($0) }
    try db.transaction {
      for (id, pos) in zip(order, places) {
        try db.query("UPDATE todos SET pos = ? WHERE id = ?", [.int(pos), .int(id)])
      }
    }
  }

  /** The groups the manager has put in an order of their own, first to last ("" is the unnamed group). */
  public func groupOrder() throws -> [String] {
    try db.query("SELECT name FROM group_order ORDER BY pos").compactMap { $0["name"]?.text }
  }

  public func setGroupOrder(_ names: [String]) throws {
    try db.transaction {
      try db.exec("DELETE FROM group_order")
      for (i, n) in names.enumerated() {
        try db.query("INSERT OR REPLACE INTO group_order (name, pos) VALUES (?, ?)", [.text(n), .int(Int64(i))])
      }
    }
  }

  /**
   * Gives a group another name: every to-do in it, finished ones too, and its place among the groups. A name
   * another group already has puts the two together, at that group's place.
   */
  public func renameGroup(_ from: String, to: String) throws {
    if from == to { return }
    try db.transaction {
      try db.query("UPDATE todos SET grp = ? WHERE grp = ?", [.text(to), .text(from)])
      let taken = try db.query("SELECT 1 FROM group_order WHERE name = ?", [.text(to)]).isEmpty == false
      if taken {
        try db.query("DELETE FROM group_order WHERE name = ?", [.text(from)])
      } else {
        try db.query("UPDATE group_order SET name = ? WHERE name = ?", [.text(to), .text(from)])
      }
    }
  }

  public func count() throws -> Int {
    Int(try db.query("SELECT count(*) AS n FROM todos").first?["n"]?.int ?? 0)
  }
}
