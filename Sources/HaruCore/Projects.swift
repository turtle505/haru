// Projects: what is planned, under way, on hold or closed, each with a line saying what it is. They live beside the
// to-dos in the same file and know nothing of days. The only tie to the list is by name: a project whose name is
// also a group's shows how many to-dos are still open in that group.
import Foundation

public enum ProjectStatus: String, CaseIterable {
  /** the order they are shown in: what is being worked on, what waits, what is closed */
  case active, review, planned, hold, completed, dropped

  /** closed for good: finished or given up */
  public var closed: Bool { self == .completed || self == .dropped }
}

public struct Project: Identifiable, Equatable {
  public var id: Int64
  public var name: String
  public var status: ProjectStatus
  /** one line, shown under the name */
  public var summary: String
  public var notes: String
  /** what sort of project it is, in the manager's own words ("Method", "Application"); "" is none */
  public var kind = ""
  /** open to-dos in the group of the same name, sub-items included */
  public var openTodos = 0
}

public struct ProjectError: Error, LocalizedError {
  public let message: String
  public var errorDescription: String? { message }
}

public final class Projects {
  private let db: Database
  private let now: () -> Date

  public init(store: Store, now: @escaping () -> Date = { Date() }) {
    db = store.db
    self.now = now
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
    let all = try db.query("SELECT * FROM projects ORDER BY pos, id").map { r in
      let name = r["name"]?.text ?? ""
      return Project(
        id: r["id"]?.int ?? 0, name: name, status: ProjectStatus(rawValue: r["status"]?.text ?? "") ?? .planned,
        summary: r["summary"]?.text ?? "", notes: r["notes"]?.text ?? "", kind: r["kind"]?.text ?? "", openTodos: open[key(name)] ?? 0)
    }
    return ProjectStatus.allCases.flatMap { s in all.filter { $0.status == s } }
  }

  /** The kinds in use, in the order each was first given: the form offers them, and a kind's colour is its place here. */
  public func kinds() throws -> [String] {
    var seen = Set<String>()
    return try db.query("SELECT kind FROM projects WHERE kind != '' ORDER BY id").compactMap { $0["kind"]?.text }.filter { seen.insert(key($0)).inserted }
  }

  /** A kind typed again in other capitals is the kind already there. */
  private func kindAs(_ raw: String) throws -> String {
    let k = clean(raw)
    return try kinds().first { key($0) == key(k) } ?? k
  }

  private func nameTaken(_ name: String, except id: Int64? = nil) throws -> Bool {
    try list().contains { $0.id != id && key($0.name) == key(name) }
  }

  private func checked(_ raw: String, except id: Int64? = nil) throws -> String {
    let name = clean(raw)
    if name.isEmpty { throw ProjectError(message: L("프로젝트 이름을 적어 주세요.", "A project needs a name.")) }
    if try nameTaken(name, except: id) { throw ProjectError(message: L("같은 이름의 프로젝트가 이미 있습니다: \(name)", "There is already a project called \(name).")) }
    return name
  }

  private func nextPos() throws -> Int64 {
    (try db.query("SELECT coalesce(max(pos), 0) + 1 AS p FROM projects").first?["p"]?.int) ?? 1
  }

  /** A new project starts as planned, last among them. */
  @discardableResult
  public func add(name: String, summary: String = "", kind: String = "", status: ProjectStatus = .planned) throws -> Int64 {
    let name = try checked(name)
    let t = ms()
    try db.query(
      "INSERT INTO projects (name, status, summary, kind, notes, pos, createdAt, updatedAt) VALUES (?, ?, ?, ?, '', ?, ?, ?)",
      [.text(name), .text(status.rawValue), .text(clean(summary)), .text(try kindAs(kind)), .int(try nextPos()), .int(t), .int(t)])
    return db.lastInsertId
  }

  /** Changes what is given. A project whose status changes goes to the end of the ones already in that status. */
  public func update(_ id: Int64, name: String? = nil, summary: String? = nil, notes: String? = nil, kind: String? = nil, status: ProjectStatus? = nil) throws {
    guard let cur = try list().first(where: { $0.id == id }) else { return }
    let newName = try name.map { try checked($0, except: id) } ?? cur.name
    let moved = status != nil && status != cur.status
    try db.query(
      "UPDATE projects SET name = ?, summary = ?, notes = ?, kind = ?, status = ?, pos = ?, updatedAt = ? WHERE id = ?",
      [.text(newName), .text(summary.map(clean) ?? cur.summary), .text(notes.map(clean) ?? cur.notes), .text(try kind.map(kindAs) ?? cur.kind), .text((status ?? cur.status).rawValue),
       moved ? .int(try nextPos()) : (try db.query("SELECT pos FROM projects WHERE id = ?", [.int(id)]).first?["pos"] ?? .int(0)), .int(ms()), .int(id)])
  }

  /** Removes the project only; the to-dos of the group with its name stay. */
  public func delete(_ id: Int64) throws {
    try db.query("DELETE FROM projects WHERE id = ?", [.int(id)])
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
