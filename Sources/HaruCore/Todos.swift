// The to-do list's rules. An item stays on today's list until it is done or deleted, so nothing is carried over
// by hand; what was finished stays in the table and is the history.
import Foundation

public let MAX_TEXT = 500
public let MAX_NOTES = 4000
public let MAX_GROUP = 60
/** days of history given per request */
public let HISTORY_DAYS = 14

public struct TodoItem: Identifiable, Equatable {
  public var id: Int64
  public var parentId: Int64?
  /** name of the group it is filed under ("" = none); a sub-item has its parent's */
  public var group: String
  public var text: String
  /** free-form description, may span lines ("" = none) */
  public var notes: String
  public var done: Bool
  public var doneAt: Int64?
  /** local YYYY-MM-DD it was added on / finished on */
  public var createdDay: String
  public var doneDay: String?
  /** local YYYY-MM-DD it is planned for: the day it joins the list (a sub-item goes with its parent) */
  public var day: String
  /** days it has been carried over: from the day it was planned for to today, or to the day it was finished */
  public var carry: Int
  /** marked as something that has to get done: drawn in colour */
  public var must = false
  public var children: [TodoItem] = []
  /** history rows only: the text of the item this one sits under */
  public var parentText: String?
}

public struct TodoGroup: Equatable, Identifiable {
  public var name: String
  public var items: [TodoItem]
  public var id: String { name }
}

/**
 * One day's list. Today: everything still open, plus what was finished today. An earlier day: what was on the
 * list then and not finished before it. A day to come: only what is planned for that day.
 */
public struct TodayTodos: Equatable {
  /** the day this list is of, YYYY-MM-DD (local) */
  public var date: String
  /** the real today (equal to `date` for today's list) */
  public var today: String
  /** for a day to come: how many items open today will have carried over into it unless finished first */
  public var carried: Int
  public var groups: [TodoGroup]
  /** group names used lately, newest first (suggestions for the add form) */
  public var knownGroups: [String]

  /** every item of the list, sub-items after their parent */
  public var all: [TodoItem] { groups.flatMap { $0.items.flatMap { [$0] + $0.children } } }
}

public struct HistoryDay: Equatable, Identifiable {
  public var date: String
  public var items: [TodoItem]
  public var id: String { date }
}

/** Finished to-dos by the day they were finished, newest day first. */
public struct TodoHistory: Equatable {
  public var days: [HistoryDay]
  /** there are older days: ask again with `before` = the last date here */
  public var more: Bool
  public init(days: [HistoryDay] = [], more: Bool = false) {
    self.days = days
    self.more = more
  }
}

public enum TodoOp {
  /**
   * `day` (YYYY-MM-DD, today or later) plans it for that day; without it, today. A text that begins with "!"
   * is a must: the mark is set and the "!" taken off.
   */
  case add(text: String, group: String? = nil, parentId: Int64? = nil, notes: String? = nil, day: String? = nil, must: Bool = false)
  case toggle(id: Int64)
  /** `day` moves a top-level item (and its open sub-items) to another day, today or later */
  case edit(id: Int64, text: String? = nil, notes: String? = nil, group: String? = nil, day: String? = nil, must: Bool? = nil)
  case delete(id: Int64)
}

public struct TodoError: Error, LocalizedError, Equatable {
  public let message: String
  public var errorDescription: String? { message }
}

/** Line breaks and the space around them become one space; the ends are trimmed. */
func oneLine(_ s: String?) -> String {
  (s ?? "").replacingOccurrences(of: "\\s*\\r?\\n\\s*", with: " ", options: .regularExpression).trimmingCharacters(in: .whitespacesAndNewlines)
}

/** "!Send the report" → ("Send the report", a must). The half-width and the full-width mark both count. */
func mustMark(_ text: String, _ must: Bool) -> (String, Bool) {
  guard let first = text.first, first == "!" || first == "！" else { return (text, must) }
  return (String(text.drop { $0 == "!" || $0 == "！" }).trimmingCharacters(in: .whitespaces), true)
}

private func toItem(_ r: TodoRow, today: String) -> TodoItem {
  TodoItem(
    id: r.id, parentId: r.parentId, group: r.grp, text: r.text, notes: r.notes, done: r.doneAt != nil, doneAt: r.doneAt,
    createdDay: r.createdDay, doneDay: r.doneDay, day: r.startDay, carry: carryDays(r.startDay, r.doneDay ?? today),
    must: r.must, parentText: r.parentText)
}

/**
 * Rows of one day's list → groups. Groups named in `order` come in that order; the rest follow in the order
 * their first item was added, except that an unplaced unnamed group stays first.
 */
public func groupTodos(_ rows: [TodoRow], today: String, order: [String] = []) -> [TodoGroup] {
  var seen: [String] = []
  var groups: [String: [TodoItem]] = [:]
  var kids: [Int64: [TodoItem]] = [:]
  for r in rows {
    if let p = r.parentId { kids[p, default: []].append(toItem(r, today: today)) }
  }
  for r in rows where r.parentId == nil {
    var it = toItem(r, today: today)
    it.children = kids[r.id] ?? []
    if groups[r.grp] == nil { seen.append(r.grp) }
    groups[r.grp, default: []].append(it)
  }
  let out = seen.map { TodoGroup(name: $0, items: groups[$0] ?? []) }
  let place = Dictionary(order.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
  func rank(_ name: String) -> Int { place[name] ?? (name.isEmpty ? -1 : Int.max) }
  // a stable sort: groups of the same rank keep the order they were first added in
  return out.enumerated().sorted { (rank($0.element.name), $0.offset) < (rank($1.element.name), $1.offset) }.map { $0.element }
}

/**
 * The stored order after the groups on screen were put in a new one: the places those groups held go to them
 * in their new order, groups not on screen today keep theirs, and a group never placed before goes to the end.
 */
public func mergeGroupOrder(stored: [String], shown: [String]) -> [String] {
  let onScreen = Set(shown)
  var next = shown.makeIterator()
  var out = stored.map { onScreen.contains($0) ? (next.next() ?? $0) : $0 }
  while let n = next.next() { out.append(n) }
  // each name once
  var seenNames = Set<String>()
  out = out.filter { seenNames.insert($0).inserted }
  return out
}

public final class Todos {
  public let store: Store
  private let now: () -> Date
  /** hour the list's day begins; 0 = midnight */
  public var dayStartHour: Int
  private var lastDay = ""

  public init(store: Store, now: @escaping () -> Date = { Date() }, dayStartHour: Int = 0) {
    self.store = store
    self.now = now
    self.dayStartHour = dayStartHour
  }

  public func today() -> String { todoDay(now(), startHour: dayStartHour) }
  private func ms() -> Int64 { Int64(now().timeIntervalSince1970 * 1000) }

  /** Today's list, or the list of another day (`day`, YYYY-MM-DD; anything else is read as today). */
  public func load(_ day: String? = nil) throws -> TodayTodos {
    let today = today()
    let date = day.flatMap { isDay($0) ? $0 : nil } ?? today
    if date == today { lastDay = today }
    return TodayTodos(
      date: date, today: today,
      carried: date > today ? try store.openTodoCount(today: today) : 0,
      groups: groupTodos(try store.todosForDay(date, today: today), today: today, order: try store.groupOrder()),
      knownGroups: try store.todoGroups())
  }

  /** A month ('YYYY-MM') for the calendar: finished and planned counts per day. */
  public func month(_ month: String) throws -> [String: DayCount] {
    isMonth(month) ? try store.todoMonth(month, today: today()) : [:]
  }

  /** The day a to-do is planned for: a well-formed day that is not in the past, else today. */
  private func planDay(_ day: String?) -> String {
    let today = today()
    if let d = day, isDay(d), d > today { return d }
    return today
  }

  /** The list again, but only when the date has changed since it was last built (yesterday's finished items leave). */
  public func poll() throws -> TodayTodos? {
    today() == lastDay ? nil : try load()
  }

  private func need(_ id: Int64) throws -> TodoRow {
    guard let row = try store.getTodo(id) else { throw TodoError(message: L("그 할 일은 이미 없습니다.", "That to-do no longer exists.")) }
    return row
  }

  @discardableResult
  public func apply(_ op: TodoOp) throws -> TodayTodos {
    switch op {
    case let .add(text, group, parentId, notes, day, must):
      let (text, must) = mustMark(String(oneLine(text).prefix(MAX_TEXT)), must)
      if text.isEmpty { throw TodoError(message: L("내용이 비어 있습니다.", "The text is empty.")) }
      let parent = try parentId.map { try need($0) }
      if let p = parent, p.parentId != nil {
        throw TodoError(message: L("하위 할 일 아래에는 더 넣을 수 없습니다.", "A sub-item cannot have sub-items of its own."))
      }
      let today = today()
      try store.addTodo(
        parentId: parent?.id,
        grp: parent?.grp ?? String(oneLine(group).prefix(MAX_GROUP)),
        text: text,
        notes: String((notes ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(MAX_NOTES)),
        createdDay: today,
        // a sub-item goes with its parent; added to one planned for later, it waits for that day too
        startDay: parent.map { $0.startDay > today ? $0.startDay : today } ?? planDay(day),
        must: must,
        now: ms())
    case let .toggle(id):
      let row = try need(id)
      if row.doneAt == nil { try store.setTodoDone(row.id, doneAt: ms(), doneDay: today()) } else { try store.setTodoDone(row.id, doneAt: nil, doneDay: nil) }
    case let .edit(id, text, notes, group, day, must):
      let row = try need(id)
      var patch = TodoPatch()
      patch.must = must
      // moving to another day: top-level items only (a sub-item is on the list with its parent)
      if day != nil, row.parentId == nil { patch.startDay = planDay(day) }
      if let t = text {
        let t = String(oneLine(t).prefix(MAX_TEXT))
        if t.isEmpty { throw TodoError(message: L("내용이 비어 있습니다. 지우려면 삭제를 쓰세요.", "The text is empty. Use delete to remove the item.")) }
        patch.text = t
      }
      if let n = notes { patch.notes = String(n.trimmingCharacters(in: .whitespacesAndNewlines).prefix(MAX_NOTES)) }
      // a sub-item's group is its parent's
      if let g = group, row.parentId == nil { patch.grp = String(oneLine(g).prefix(MAX_GROUP)) }
      try store.updateTodo(row.id, patch, now: ms())
    case let .delete(id):
      try store.deleteTodo(try need(id).id)
    }
    return try load()
  }

  /** Renames a named group (see `Store.renameGroup`); an emptied name puts its to-dos among the ungrouped ones. */
  public func renameGroup(_ from: String, to raw: String) throws {
    if from.isEmpty { return }
    try store.renameGroup(from, to: raw.trimmingCharacters(in: .whitespacesAndNewlines))
  }

  /** Puts the groups on screen in a new order (`names`, every group of the list in view, first to last). */
  public func orderGroups(_ names: [String]) throws {
    try store.setGroupOrder(mergeGroupOrder(stored: try store.groupOrder(), shown: names))
  }

  /**
   * An item dropped in a new place: `ids` is the list it now sits in, first to last, itself included (the
   * top-level items of a group, or the sub-items of one item). A top-level item dropped in another group joins
   * that group, its sub-items with it. A sub-item stays under its parent.
   */
  public func moveItem(_ id: Int64, toGroup group: String? = nil, order ids: [Int64]) throws {
    let row = try need(id)
    if let g = group, row.parentId == nil, g != row.grp {
      var patch = TodoPatch()
      patch.grp = String(oneLine(g).prefix(MAX_GROUP))
      try store.updateTodo(row.id, patch, now: ms())
    }
    // only items of the same kind change places: a sub-item among its siblings, a top-level item among top-level ones
    var same: [Int64] = []
    for i in ids {
      if let r = try store.getTodo(i), r.parentId == row.parentId { same.append(i) }
    }
    try store.reorder(same)
  }

  /** Finished items by day, newest day first; `before` (YYYY-MM-DD) continues an earlier answer. */
  public func history(before: String? = nil, days: Int = HISTORY_DAYS) throws -> TodoHistory {
    let from = before.flatMap { isDay($0) ? $0 : nil }
    let found = try store.todoDoneDays(before: from, limit: days + 1)
    let shown = Array(found.prefix(days))
    let today = today()
    var byDay: [String: [TodoItem]] = [:]
    for r in try store.todosDoneOn(shown) {
      if let d = r.doneDay { byDay[d, default: []].append(toItem(r, today: today)) }
    }
    return TodoHistory(days: shown.map { HistoryDay(date: $0, items: byDay[$0] ?? []) }, more: found.count > days)
  }
}
