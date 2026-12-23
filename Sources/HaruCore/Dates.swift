// Dates to keep in mind: a deadline, a defence, a conference. Each is a line of text on a day, or from a day to a
// later one. They live beside the to-dos in the same file and are not to-dos: nothing is ticked off, a date simply
// comes, and is past the day after its last one.
import Foundation

public struct KeyDate: Identifiable, Equatable {
  public var id: Int64
  public var text: String
  /** its day, or its first one (YYYY-MM-DD) */
  public var day: String
  /** its last day; the same as `day` when it is one day */
  public var endDay: String
  /** what sort of date it is, in the manager's own words ("Conference", "Deadline", "Meeting"); "" is none */
  public var kind = ""
  /** when on its (first) day it is, as "HH:MM"; "" when it has no time of day */
  public var time = ""
  /** its kind's place in the app's palette, below `KeyDates.colorCount`: the bar in the calendar and the dot in the list; nil with no kind */
  public var color: Int?
  /** free text: where, what to bring; "" is none */
  public var notes = ""

  public init(id: Int64, text: String, day: String, endDay: String, color: Int? = nil, notes: String = "", kind: String = "", time: String = "") {
    self.time = time
    self.notes = notes
    self.kind = kind
    self.id = id
    self.text = text
    self.day = day
    self.endDay = endDay
    self.color = color
  }

  public var days: Int { carryDays(day, endDay) + 1 }
  public func covers(_ d: String) -> Bool { day <= d && d <= endDay }
}

/** Where a date stands on a day. */
public enum Countdown: Equatable {
  /** so many days to go (1 or more) */
  case ahead(Int)
  /** a one-day date, today */
  case today
  /** a date of several days, under way: its `day`th of `of` */
  case running(day: Int, of: Int)
  /** over since so many days (1 or more) */
  case past(Int)
}

public func countdown(_ d: KeyDate, today: String) -> Countdown {
  if today < d.day { return .ahead(carryDays(today, d.day)) }
  if today > d.endDay { return .past(carryDays(d.endDay, today)) }
  return d.days == 1 ? .today : .running(day: carryDays(d.day, today) + 1, of: d.days)
}

/**
 * The line each date is drawn on in a calendar, so that two that share a day are not on the same one: dates in the
 * order they start (the longer first), each on the first line that is free by then.
 */
public func dateLanes(_ dates: [KeyDate]) -> [Int64: Int] {
  var free: [String] = [] // the last day taken on each line
  var out: [Int64: Int] = [:]
  for d in dates.sorted(by: { ($0.day, $1.endDay, $0.id) < ($1.day, $0.endDay, $1.id) }) {
    if let i = free.firstIndex(where: { $0 < d.day }) {
      free[i] = d.endDay
      out[d.id] = i
    } else {
      out[d.id] = free.count
      free.append(d.endDay)
    }
  }
  return out
}

public final class KeyDates {
  private let db: Database
  private let now: () -> Date
  private let today: () -> String

  /** how many colours a date can have; the app's palette has as many */
  public static let colorCount = 6

  /** `today` is the list's own day; left out, it is the calendar day of `now`. */
  public init(store: Store, now: @escaping () -> Date = { Date() }, today: (() -> String)? = nil) {
    db = store.db
    self.now = now
    self.today = today ?? { localDate(now()) }
  }

  private func ms() -> Int64 { Int64(now().timeIntervalSince1970 * 1000) }
  private func key(_ kind: String) -> String { kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

  /** The kinds dates have been given, the one used most first: the form offers them. */
  public func kinds() throws -> [String] {
    var seen = Set<String>()
    return try db.query("SELECT kind, count(*) AS n, min(id) AS first FROM key_dates WHERE kind != '' GROUP BY lower(kind) ORDER BY n DESC, first")
      .compactMap { $0["kind"]?.text }.filter { seen.insert(key($0)).inserted }
  }

  /**
   * The colour of every kind ever used, as a number below `colorCount`, under its name in lower case. A kind gets
   * its colour the first time it is seen and keeps it for good; a new one takes the colour the fewest kinds have,
   * the first of those. (Kept with the projects' tag colours, under the scope "date".)
   */
  public func kindColors() throws -> [String: Int] {
    var out: [String: Int] = [:]
    var used: [Int] = []
    for r in try db.query("SELECT name, color FROM tag_colors WHERE scope = 'date' ORDER BY rowid") {
      guard let name = r["name"]?.text else { continue }
      out[name] = Int(r["color"]?.int ?? 0) % KeyDates.colorCount
      used.append(out[name] ?? 0)
    }
    for k in try db.query("SELECT kind FROM key_dates WHERE kind != '' ORDER BY id").compactMap({ $0["kind"]?.text }).map(key) where out[k] == nil {
      let c = (0..<KeyDates.colorCount).min { a, b in used.filter { $0 == a }.count < used.filter { $0 == b }.count } ?? 0
      try db.query("INSERT OR REPLACE INTO tag_colors (scope, name, color) VALUES ('date', ?, ?)", [.text(k), .int(Int64(c))])
      out[k] = c
      used.append(c)
    }
    return out
  }

  /** Every date, in the order they come. */
  public func list() throws -> [KeyDate] {
    let colors = try kindColors()
    return try db.query("SELECT * FROM key_dates ORDER BY day, time, endDay, id").map { r in
      let day = r["day"]?.text ?? ""
      let end = r["endDay"]?.text ?? day
      let kind = r["kind"]?.text ?? ""
      return KeyDate(id: r["id"]?.int ?? 0, text: r["text"]?.text ?? "", day: day, endDay: end >= day ? end : day, color: colors[key(kind)], notes: r["notes"]?.text ?? "", kind: kind, time: cleanTime(r["time"]?.text ?? "") ?? "")
    }
  }

  /** One line, and a kind typed again in other capitals is the one already there. */
  private func kindAs(_ raw: String) throws -> String {
    let k = oneLine(raw)
    return try kinds().first { key($0) == key(k) } ?? k
  }

  /** The ones not over yet, the nearest first. */
  public func upcoming() throws -> [KeyDate] {
    let t = today()
    return try list().filter { $0.endDay >= t }
  }

  /** The ones that are over, the latest first. */
  public func past() throws -> [KeyDate] {
    let t = today()
    return try list().filter { $0.endDay < t }.reversed()
  }

  private func checked(text: String, day: String, endDay: String?) throws -> (text: String, day: String, end: String) {
    let text = oneLine(text)
    if text.isEmpty { throw ProjectError(message: L("무슨 일정인지 적어 주세요.", "Say what the date is.")) }
    if !isDay(day) { throw ProjectError(message: L("날짜를 알 수 없습니다: \(day)", "That is not a day: \(day)")) }
    // an end that is not a later day leaves a date of one day
    let end = endDay.flatMap { isDay($0) && $0 > day ? $0 : nil } ?? day
    return (text, day, end)
  }

  private func checkedTime(_ raw: String) throws -> String {
    guard let t = cleanTime(raw) else { throw ProjectError(message: L("시간을 알 수 없습니다: \(raw)", "That is not a time: \(raw)")) }
    return t
  }

  /** `time` is "HH:MM", or "" for a date with no time of day. On a day, those with none come first, then by time. */
  @discardableResult
  public func add(text: String, day: String, endDay: String? = nil, notes: String = "", kind: String = "", time: String = "") throws -> Int64 {
    let c = try checked(text: text, day: day, endDay: endDay)
    let t = ms()
    try db.query("INSERT INTO key_dates (text, day, endDay, time, kind, notes, createdAt, updatedAt) VALUES (?, ?, ?, ?, ?, ?, ?, ?)",
                 [.text(c.text), .text(c.day), .text(c.end), .text(try checkedTime(time)), .text(try kindAs(kind)), .text(notes.trimmingCharacters(in: .whitespacesAndNewlines)), .int(t), .int(t)])
    return db.lastInsertId
  }

  /** Changes what is given. `endDay` "" (or a day that is not later than the first) makes it a date of one day. */
  public func update(_ id: Int64, text: String? = nil, day: String? = nil, endDay: String? = nil, notes: String? = nil, kind: String? = nil, time: String? = nil) throws {
    guard let cur = try list().first(where: { $0.id == id }) else { return }
    let c = try checked(text: text ?? cur.text, day: day ?? cur.day, endDay: endDay ?? cur.endDay)
    try db.query("UPDATE key_dates SET text = ?, day = ?, endDay = ?, time = ?, notes = ?, kind = ?, updatedAt = ? WHERE id = ?",
                 [.text(c.text), .text(c.day), .text(c.end), .text(try time.map(checkedTime) ?? cur.time), .text(notes?.trimmingCharacters(in: .whitespacesAndNewlines) ?? cur.notes), .text(try kind.map(kindAs) ?? cur.kind), .int(ms()), .int(id)])
  }

  public func delete(_ id: Int64) throws {
    try db.query("DELETE FROM key_dates WHERE id = ?", [.int(id)])
  }
}
