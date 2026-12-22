// Projects: what is planned, under way, on hold or closed, each with a line saying what it is. They live beside
// the to-dos in the same file. The only tie to the list is by name: a project whose name is also a group's shows
// how many to-dos are still open in that group.
import Foundation

public enum ProjectStatus: String, CaseIterable {
  /**
   * The order they are shown in, which is also the way a project usually goes: being worked on, being written
   * up, sent off and under review; then the ones that wait (`waiting`: my part is done and someone else's result
   * is awaited; `planned`; `hold`: put aside by choice) and the closed ones.
   */
  case active, writing, review, waiting, planned, hold, completed, dropped

  /** closed for good: finished or given up */
  public var closed: Bool { self == .completed || self == .dropped }
}

/** Something done for a project on a day: a talk, a poster, a lab meeting. */
public struct ProjectEvent: Identifiable, Equatable {
  public var id: Int64
  public var projectId: Int64
  /** the day it happened (YYYY-MM-DD) */
  public var day: String
  /** what sort of thing it was, in the manager's own words ("Lab meeting", "Poster"); "" is none */
  public var kind: String
  /** what it was: where, on what; "" when the kind says it all */
  public var text: String
}

public struct Project: Identifiable, Equatable {
  public var id: Int64
  public var name: String
  public var status: ProjectStatus
  /** one line, shown under the name */
  public var summary: String
  public var notes: String
  /** how it is going, or what came of it: free text, always in sight under the project; "" is none */
  public var progress = ""
  /** the day `progress` was last written (the list's own day); nil with no progress */
  public var progressDay: String?
  /** what sort of project it is, in the manager's own words ("Method", "Application"); "" is none */
  public var kind = ""
  /** what it is for, in the manager's own words ("Paper", "Grant", "Coursework"); "" is none */
  public var track = ""
  /** the day it started or is to start (YYYY-MM-DD), as the manager gave it; nil when none was given */
  public var startDay: String?
  /** the day it was completed or dropped; nil while it is open */
  public var endDay: String?
  /** open to-dos in the group of the same name, sub-items included */
  public var openTodos = 0
  /** what was done for it (talks, posters, lab meetings), the latest first */
  public var events: [ProjectEvent] = []
}

public struct ProjectError: Error, LocalizedError {
  public let message: String
  public var errorDescription: String? { message }
}

/** Whole years, months and days from one day to a later one, the way a person counts them (Jan 31 to Mar 1 is 1 month 1 day). */
public func span(_ from: String, _ to: String) -> (years: Int, months: Int, days: Int) {
  guard isDay(from), isDay(to), from <= to else { return (0, 0, 0) }
  let months = (0...).lazy.map { $0 + 1 }.first { shiftMonthDay(from, $0) > to }! - 1
  let anchor = shiftMonthDay(from, months)
  return (months / 12, months % 12, carryDays(anchor, to))
}

/** `day` moved on by `n` months; a day the month does not have becomes its last one (Jan 31 + 1 month = Feb 28). */
func shiftMonthDay(_ day: String, _ n: Int) -> String {
  let month = shiftMonth(monthOf(day), n)
  let d = Int(day.suffix(2)) ?? 1
  let last = Int(shiftDay(shiftMonth(month, 1) + "-01", -1).suffix(2)) ?? 28
  return month + "-" + String(format: "%02d", min(d, last))
}

public final class Projects {
  private let db: Database
  private let now: () -> Date
  private let today: () -> String

  /** `today` is the day a start or an end is dated with; left out, it is the calendar day of `now`. */
  public init(store: Store, now: @escaping () -> Date = { Date() }, today: (() -> String)? = nil) {
    db = store.db
    self.now = now
    self.today = today ?? { localDate(now()) }
  }

  private func ms() -> Int64 { Int64(now().timeIntervalSince1970 * 1000) }
  private func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
  private func key(_ name: String) -> String { clean(name).lowercased() }

  /** Every project, status by status in the order of `ProjectStatus`; within each, in the order they were put in. */
  public func list() throws -> [Project] {
    var open: [String: Int] = [:]
    for r in try db.query("SELECT grp, count(*) AS n FROM todos WHERE doneAt IS NULL AND grp != '' GROUP BY grp") {
      open[key(r["grp"]?.text ?? ""), default: 0] += Int(r["n"]?.int ?? 0)
    }
    var events: [Int64: [ProjectEvent]] = [:]
    for r in try db.query("SELECT * FROM project_events ORDER BY day DESC, id DESC") {
      let e = ProjectEvent(id: r["id"]?.int ?? 0, projectId: r["projectId"]?.int ?? 0, day: r["day"]?.text ?? "", kind: r["kind"]?.text ?? "", text: r["text"]?.text ?? "")
      events[e.projectId, default: []].append(e)
    }
    let all = try db.query("SELECT * FROM projects ORDER BY pos, id").map { r in
      let name = r["name"]?.text ?? ""
      let progress = r["progress"]?.text ?? ""
      return Project(
        id: r["id"]?.int ?? 0, name: name, status: ProjectStatus(rawValue: r["status"]?.text ?? "") ?? .planned,
        summary: r["summary"]?.text ?? "", notes: r["notes"]?.text ?? "", progress: progress,
        progressDay: progress.isEmpty ? nil : r["progressDay"]?.text.flatMap { isDay($0) ? $0 : nil }, kind: r["kind"]?.text ?? "", track: r["track"]?.text ?? "",
        startDay: r["startDay"]?.text.flatMap { isDay($0) ? $0 : nil }, endDay: r["endDay"]?.text.flatMap { isDay($0) ? $0 : nil },
        openTodos: open[key(name)] ?? 0, events: events[r["id"]?.int ?? 0] ?? [])
    }
    return ProjectStatus.allCases.flatMap { s in all.filter { $0.status == s } }
  }

  /** The values of a tag column in use, in the order each was first given. */
  private func inUse(_ column: String) throws -> [String] {
    var seen = Set<String>()
    return try db.query("SELECT \(column) AS v FROM projects WHERE \(column) != '' ORDER BY id").compactMap { $0["v"]?.text }.filter { seen.insert(key($0)).inserted }
  }

  /** The kinds in use, in the order each was first given: the form offers them, and a kind's colour is its place here. */
  public func kinds() throws -> [String] { try inUse("kind") }
  /** The tracks in use, likewise. */
  public func tracks() throws -> [String] { try inUse("track") }

  /** how many colours a tag can have; the app's palette has as many */
  public static let tagColorCount = 6

  /**
   * The colour of every kind and track ever used, as a number below `tagColorCount`, under "kind:<name>" and
   * "track:<name>" in lower case. A tag gets its colour the first time it is seen and keeps it for good, whatever
   * else comes and goes; a new one takes the colour the fewest tags of its sort have, the first of those.
   */
  public func tagColors() throws -> [String: Int] {
    var out: [String: Int] = [:]
    var used: [String: [Int]] = [:]
    for r in try db.query("SELECT scope, name, color FROM tag_colors ORDER BY rowid") {
      guard let scope = r["scope"]?.text, let name = r["name"]?.text else { continue }
      let c = Int(r["color"]?.int ?? 0)
      out["\(scope):\(name)"] = c
      used[scope, default: []].append(c)
    }
    for (scope, names) in [("kind", try kinds()), ("track", try tracks())] {
      for n in names.map(key) where out["\(scope):\(n)"] == nil {
        let taken = used[scope] ?? []
        let c = (0..<Projects.tagColorCount).min { a, b in taken.filter { $0 == a }.count < taken.filter { $0 == b }.count } ?? 0
        try db.query("INSERT OR REPLACE INTO tag_colors (scope, name, color) VALUES (?, ?, ?)", [.text(scope), .text(n), .int(Int64(c))])
        out["\(scope):\(n)"] = c
        used[scope, default: []].append(c)
      }
    }
    return out
  }

  /** A tag typed again in other capitals is the one already there. */
  private func tagAs(_ raw: String, among known: [String]) -> String {
    let k = clean(raw)
    return known.first { key($0) == key(k) } ?? k
  }

  private func checked(_ raw: String, except id: Int64? = nil) throws -> String {
    let name = clean(raw)
    if name.isEmpty { throw ProjectError(message: L("프로젝트 이름을 적어 주세요.", "A project needs a name.")) }
    if try list().contains(where: { $0.id != id && key($0.name) == key(name) }) {
      throw ProjectError(message: L("같은 이름의 프로젝트가 이미 있습니다: \(name)", "There is already a project called \(name)."))
    }
    return name
  }

  private func nextPos() throws -> Int64 {
    (try db.query("SELECT coalesce(max(pos), 0) + 1 AS p FROM projects").first?["p"]?.int) ?? 1
  }

  private func day(_ d: String?) -> SQLValue { d.map { .text($0) } ?? .null }

  /**
   * A new project starts as planned, last among them. `startDay` is the day it started or will; left out, it has
   * none (a start is never made up). One added already closed ended on `endDay`, or today.
   */
  @discardableResult
  public func add(name: String, summary: String = "", kind: String = "", track: String = "", startDay: String? = nil, endDay: String? = nil, progress: String = "", status: ProjectStatus = .planned) throws -> Int64 {
    let name = try checked(name)
    let t = ms()
    let start = startDay.flatMap { isDay($0) ? $0 : nil }
    try db.query(
      "INSERT INTO projects (name, status, summary, kind, track, startDay, endDay, notes, pos, createdAt, updatedAt) VALUES (?, ?, ?, ?, ?, ?, ?, '', ?, ?, ?)",
      [.text(name), .text(status.rawValue), .text(clean(summary)), .text(tagAs(kind, among: try kinds())), .text(tagAs(track, among: try tracks())),
       day(start), day(status.closed ? (endDay.flatMap { isDay($0) ? $0 : nil } ?? today()) : nil), .int(try nextPos()), .int(t), .int(t)])
    let id = db.lastInsertId
    if !clean(progress).isEmpty { try update(id, progress: progress) }
    return id
  }

  /**
   * Changes what is given. `startDay` "" takes the start away. A project whose status changes goes to the end of
   * the ones already in that status; closing it dates the end today, and opening it again takes the end away. The
   * start is only ever what was given. `endDay` sets the end of a project that is (or is being) closed, and is
   * ignored for an open one. `progress` that differs from what was there is dated today.
   */
  public func update(_ id: Int64, name: String? = nil, summary: String? = nil, notes: String? = nil, progress: String? = nil, kind: String? = nil, track: String? = nil,
                     startDay: String? = nil, endDay: String? = nil, status: ProjectStatus? = nil) throws {
    guard let cur = try list().first(where: { $0.id == id }) else { return }
    let newName = try name.map { try checked($0, except: id) } ?? cur.name
    let to = status ?? cur.status
    let moved = to != cur.status
    var start = cur.startDay
    if let s = startDay { start = isDay(s) ? s : nil }
    let end = to.closed ? (endDay.flatMap { isDay($0) ? $0 : nil } ?? cur.endDay ?? today()) : nil
    let prog = progress.map(clean) ?? cur.progress
    let progDay = prog.isEmpty ? nil : (prog == cur.progress ? cur.progressDay : today())
    try db.query(
      "UPDATE projects SET progress = ?, progressDay = ? WHERE id = ?", [.text(prog), day(progDay), .int(id)])
    try db.query(
      "UPDATE projects SET name = ?, summary = ?, notes = ?, kind = ?, track = ?, startDay = ?, endDay = ?, status = ?, pos = ?, updatedAt = ? WHERE id = ?",
      [.text(newName), .text(summary.map(clean) ?? cur.summary), .text(notes.map(clean) ?? cur.notes),
       .text(try kind.map { tagAs($0, among: try kinds()) } ?? cur.kind), .text(try track.map { tagAs($0, among: try tracks()) } ?? cur.track),
       day(start), day(end), .text(to.rawValue),
       moved ? .int(try nextPos()) : (try db.query("SELECT pos FROM projects WHERE id = ?", [.int(id)]).first?["pos"] ?? .int(0)), .int(ms()), .int(id)])
  }

  /** Removes the project and what was done for it; the to-dos of the group with its name stay. */
  public func delete(_ id: Int64) throws {
    try db.transaction {
      try db.query("DELETE FROM project_events WHERE projectId = ?", [.int(id)])
      try db.query("DELETE FROM projects WHERE id = ?", [.int(id)])
    }
  }

  // ---- what was done for a project

  /** The kinds events have been given, the one used most first: the form offers them. */
  public func eventKinds() throws -> [String] {
    var seen = Set<String>()
    return try db.query("SELECT kind, count(*) AS n, min(id) AS first FROM project_events WHERE kind != '' GROUP BY lower(kind) ORDER BY n DESC, first")
      .compactMap { $0["kind"]?.text }.filter { seen.insert(key($0)).inserted }
  }

  /** One line each, and at least one of the two. */
  private func eventParts(kind: String, text: String) throws -> (kind: String, text: String) {
    let k = tagAs(oneLine(kind), among: try eventKinds()), t = oneLine(text)
    if k.isEmpty && t.isEmpty { throw ProjectError(message: L("무엇을 했는지 적어 주세요.", "Say what was done.")) }
    return (k, t)
  }

  /** Writes down something done for a project. `day` left out (or not a day) is today. */
  @discardableResult
  public func addEvent(_ projectId: Int64, day: String? = nil, kind: String = "", text: String = "") throws -> Int64 {
    guard try db.query("SELECT id FROM projects WHERE id = ?", [.int(projectId)]).first != nil else {
      throw ProjectError(message: L("프로젝트를 찾을 수 없습니다.", "There is no such project."))
    }
    let p = try eventParts(kind: kind, text: text)
    try db.query("INSERT INTO project_events (projectId, day, kind, text, createdAt) VALUES (?, ?, ?, ?, ?)",
                 [.int(projectId), .text(day.flatMap { isDay($0) ? $0 : nil } ?? today()), .text(p.kind), .text(p.text), .int(ms())])
    return db.lastInsertId
  }

  /** Changes what is given of an event; a `day` that is not one is left as it was. */
  public func updateEvent(_ id: Int64, day: String? = nil, kind: String? = nil, text: String? = nil) throws {
    guard let r = try db.query("SELECT * FROM project_events WHERE id = ?", [.int(id)]).first else { return }
    let p = try eventParts(kind: kind ?? r["kind"]?.text ?? "", text: text ?? r["text"]?.text ?? "")
    try db.query("UPDATE project_events SET day = ?, kind = ?, text = ? WHERE id = ?",
                 [.text(day.flatMap { isDay($0) ? $0 : nil } ?? r["day"]?.text ?? today()), .text(p.kind), .text(p.text), .int(id)])
  }

  public func deleteEvent(_ id: Int64) throws {
    try db.query("DELETE FROM project_events WHERE id = ?", [.int(id)])
  }

  /** Puts these projects in this order among themselves (the places they hold now are handed out again). */
  public func reorder(_ ids: [Int64]) throws {
    if ids.count < 2 { return }
    let marks = ids.map { _ in "?" }.joined(separator: ",")
    let rows = try db.query("SELECT id, pos FROM projects WHERE id IN (\(marks))", ids.map { .int($0) })
    let have = Set(rows.compactMap { $0["id"]?.int })
    let places = rows.compactMap { $0["pos"]?.int }.sorted()
    try db.transaction {
      for (id, pos) in zip(ids.filter { have.contains($0) }, places) {
        try db.query("UPDATE projects SET pos = ? WHERE id = ?", [.int(pos), .int(id)])
      }
    }
  }
}
