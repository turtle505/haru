// The checks, as a plain program: `swift run HaruCheck`. Each case is named by what can be observed.
import Foundation
import HaruCore

var failures = 0
var current = ""
func it(_ name: String, _ body: () throws -> Void) {
  current = name
  let before = failures
  do { try body() } catch {
    failures += 1
    print("    threw: \(error)")
  }
  print("\(failures == before ? "✓" : "✗") \(name)")
}
func expect<T: Equatable>(_ a: T, _ b: T, line: Int = #line) {
  if a != b {
    failures += 1
    print("    line \(line): got \(a)\n    line \(line): want \(b)")
  }
}
func expectThrows(_ body: () throws -> Void, line: Int = #line) {
  do {
    try body()
    failures += 1
    print("    line \(line): did not throw")
  } catch {}
}

prefersKorean = false

/** a local moment, months 1-12 */
func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
  Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
}

final class Clock { var now = at(2026, 11, 23, 9) }

/** a list whose clock the test moves */
func setup(startHour: Int = 0) throws -> (clock: Clock, store: Store, todos: Todos) {
  let clock = Clock()
  let store = try Store(path: ":memory:")
  return (clock, store, Todos(store: store, now: { clock.now }, dayStartHour: startHour))
}
func flat(_ t: Todos) throws -> [TodoItem] { try t.load().groups.flatMap { $0.items } }
func idOf(_ t: Todos, _ text: String) throws -> Int64 { try t.load().all.first { $0.text == text }!.id }

it("counts whole days between two dates") {
  expect(carryDays("2026-11-23", "2026-11-23"), 0)
  expect(carryDays("2026-11-23", "2026-11-26"), 3)
  expect(carryDays("2026-12-31", "2027-01-01"), 1)
  expect(carryDays("2026-11-26", "2026-11-23"), 0)
  expect(carryDays("nonsense", "2026-11-23"), 0)
}

it("shifts days and months across a year end and a leap day") {
  expect(shiftDay("2026-12-31", 1), "2027-01-01")
  expect(shiftDay("2028-03-01", -1), "2028-02-29")
  expect(shiftMonth("2026-12", 1), "2027-01")
  expect(shiftMonth("2026-01", -1), "2025-12")
  expect(shiftMonth("2026-03", -14), "2025-01")
  expect(monthOf("2026-12-09"), "2026-12")
  expect(dayNumber("2026-02-30"), nil)
  expect(dayNumber("1970-01-01"), 0)
}

it("lays a month out in complete weeks from Sunday, or from another day") {
  let g = monthGrid("2026-12")
  expect(g.count, 5)
  expect(g.first!, ["2026-11-29", "2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05"])
  expect(g.last!.last!, "2027-01-02")
  expect(monthGrid("2026-02").count, 4) // 1 February 2026 is a Sunday
  expect(monthGrid("2026-12", weekStart: 1).first!.first!, "2026-11-30")
  expect(monthGrid("2026-08").count, 6)
}

it("keeps the hours before the day's start on the day before") {
  expect(todoDay(at(2026, 11, 24, 3, 59), startHour: 4), "2026-11-23")
  expect(todoDay(at(2026, 11, 24, 4, 0), startHour: 4), "2026-11-24")
  expect(todoDay(at(2026, 11, 24, 23, 59), startHour: 4), "2026-11-24")
  expect(todoDay(at(2026, 12, 1, 1, 0), startHour: 4), "2026-11-30")
  expect(todoDay(at(2026, 11, 24, 0, 0), startHour: 0), "2026-11-24")
}

it("files what is finished at 2 a.m. under the evening before, and rolls the list at the start hour") {
  let s = try setup(startHour: 4)
  s.clock.now = at(2026, 11, 23, 22)
  try s.todos.apply(.add(text: "Late one"))
  try s.todos.apply(.add(text: "Left open"))
  s.clock.now = at(2026, 11, 24, 2)
  expect(try s.todos.poll() == nil, true)
  let t = try s.todos.apply(.toggle(id: try idOf(s.todos, "Late one")))
  expect(t.groups[0].items[0].doneDay, "2026-11-23")
  s.clock.now = at(2026, 11, 24, 4, 1)
  let next = try s.todos.poll()
  expect(next?.date, "2026-11-24")
  expect(next?.groups.flatMap { $0.items }.map { $0.text }, ["Left open"])
  expect(try s.todos.history().days.map { "\($0.date) \($0.items.map { $0.text })" }, ["2026-11-23 [\"Late one\"]"])
}

it("files items under their group, the unnamed group first, and suggests the group names") {
  let s = try setup()
  try s.todos.apply(.add(text: "Make the figures", group: "Paper draft"))
  try s.todos.apply(.add(text: " Buy\nmilk "))
  let t = try s.todos.apply(.add(text: "Rewrite the methods", group: "Paper draft", notes: "Requested by the client.\nPipeline first"))
  expect(t.date, "2026-11-23")
  expect(t.groups.map { $0.name }, ["", "Paper draft"])
  expect(t.groups.map { $0.items.map { $0.text } }, [["Buy milk"], ["Make the figures", "Rewrite the methods"]])
  expect(t.groups[1].items[1].notes, "Requested by the client.\nPipeline first")
  expect(t.knownGroups, ["Paper draft"])
}

it("keeps a to-do planned for a later day off the list until that day, then carries it from there") {
  let s = try setup()
  try s.todos.apply(.add(text: "Today thing"))
  try s.todos.apply(.add(text: "Friday thing", group: "Paper", day: "2026-11-27"))
  expect(try flat(s.todos).map { $0.text }, ["Today thing"])
  s.clock.now = at(2026, 11, 27, 9)
  expect(try flat(s.todos).map { "\($0.text) \($0.carry)" }, ["Today thing 4", "Friday thing 0"])
  s.clock.now = at(2026, 11, 29, 9)
  expect(try flat(s.todos).map { "\($0.text) \($0.carry)" }, ["Today thing 6", "Friday thing 2"])
}

it("plans a to-do for today when the day asked for is past or malformed") {
  let s = try setup()
  try s.todos.apply(.add(text: "a", day: "2026-11-01"))
  try s.todos.apply(.add(text: "b", day: "tomorrow"))
  expect(try flat(s.todos).map { $0.day }, ["2026-11-23", "2026-11-23"])
}

it("shows a day to come with only what is planned for it, and says how many will carry into it") {
  let s = try setup()
  try s.todos.apply(.add(text: "Open one"))
  try s.todos.apply(.add(text: "Open two"))
  try s.todos.apply(.add(text: "For Friday", day: "2026-11-27"))
  try s.todos.apply(.add(text: "For Saturday", day: "2026-11-28"))
  let fri = try s.todos.load("2026-11-27")
  expect(fri.groups.flatMap { $0.items }.map { $0.text }, ["For Friday"])
  expect(fri.carried, 2)
  expect(try s.todos.load("2026-11-26").groups, [])
  expect(try s.todos.load().carried, 0)
  expect(try s.todos.load("nonsense").date, "2026-11-23")
}

it("shows an earlier day with what was on the list then") {
  let s = try setup()
  try s.todos.apply(.add(text: "Done on Monday"))
  try s.todos.apply(.add(text: "Done on Wednesday"))
  try s.todos.apply(.add(text: "Still open"))
  try s.todos.apply(.toggle(id: try idOf(s.todos, "Done on Monday")))
  s.clock.now = at(2026, 11, 24, 9)
  try s.todos.apply(.add(text: "Added on Tuesday"))
  s.clock.now = at(2026, 11, 25, 9)
  try s.todos.apply(.toggle(id: try idOf(s.todos, "Done on Wednesday")))
  s.clock.now = at(2026, 11, 26, 9)
  func on(_ day: String) throws -> [String] {
    try s.todos.load(day).groups.flatMap { $0.items.map { "\($0.text)\($0.done ? "@\($0.doneDay!)" : "")" } }
  }
  expect(try on("2026-11-23"), ["Done on Monday@2026-11-23", "Done on Wednesday@2026-11-25", "Still open"])
  expect(try on("2026-11-24"), ["Done on Wednesday@2026-11-25", "Still open", "Added on Tuesday"])
  expect(try on("2026-11-26"), ["Still open", "Added on Tuesday"])
  expect(try on("2026-11-22"), [])
}

it("moves an item to another day with its open sub-items, and never into the past") {
  let s = try setup()
  try s.todos.apply(.add(text: "Parent"))
  let parent = try idOf(s.todos, "Parent")
  try s.todos.apply(.add(text: "Child", parentId: parent))
  let child = try idOf(s.todos, "Child")
  try s.todos.apply(.edit(id: parent, day: "2026-11-30"))
  expect(try flat(s.todos).count, 0)
  expect([try s.store.getTodo(parent)!.startDay, try s.store.getTodo(child)!.startDay], ["2026-11-30", "2026-11-30"])
  expect(try s.todos.load("2026-11-30").groups[0].items[0].children.map { $0.text }, ["Child"])
  try s.todos.apply(.add(text: "Late child", parentId: parent))
  expect(try s.todos.load("2026-11-30").groups[0].items[0].children.map { $0.day }, ["2026-11-30", "2026-11-30"])
  try s.todos.apply(.edit(id: parent, day: "2026-11-01")) // the past: back to today
  expect(try s.store.getTodo(parent)!.startDay, "2026-11-23")
  try s.todos.apply(.edit(id: child, day: "2026-12-05")) // a sub-item goes with its parent
  expect(try s.store.getTodo(child)!.startDay, "2026-11-23")
}

it("counts a month's finished and planned items per day") {
  let s = try setup()
  for t in ["a", "b", "open today"] { try s.todos.apply(.add(text: t)) }
  try s.todos.apply(.toggle(id: try idOf(s.todos, "a")))
  try s.todos.apply(.toggle(id: try idOf(s.todos, "b")))
  try s.todos.apply(.add(text: "fri 1", day: "2026-11-27"))
  try s.todos.apply(.add(text: "fri 2", day: "2026-11-27"))
  try s.todos.apply(.add(text: "december", day: "2026-12-02"))
  expect(try s.todos.month("2026-11"), ["2026-11-23": DayCount(done: 2, planned: 0), "2026-11-27": DayCount(done: 0, planned: 2)])
  expect(try s.todos.month("2026-12"), ["2026-12-02": DayCount(done: 0, planned: 1)])
  expect(try s.todos.month("2026-13x"), [:])
  s.clock.now = at(2026, 11, 27, 9) // the planned day has come: those are simply on the list now
  expect(try s.todos.month("2026-11")["2026-11-27"], nil)
}

it("drops what was finished yesterday from the list and shows it in the history under that day") {
  let s = try setup()
  try s.todos.apply(.add(text: "Collect budget numbers", group: "Grant"))
  try s.todos.apply(.add(text: "Outline the report", group: "Grant"))
  s.clock.now = at(2026, 11, 24, 17, 30)
  try s.todos.apply(.toggle(id: try idOf(s.todos, "Collect budget numbers")))
  expect(try flat(s.todos).map { "\($0.text) \($0.done)" }, ["Collect budget numbers true", "Outline the report false"])
  s.clock.now = at(2026, 11, 25, 9)
  expect(try flat(s.todos).map { $0.text }, ["Outline the report"])
  let h = try s.todos.history()
  expect(h.more, false)
  expect(h.days.map { $0.date }, ["2026-11-24"])
  let first = h.days[0].items[0]
  expect([first.text, first.group, first.doneDay ?? "", "\(first.done)", "\(first.carry)"], ["Collect budget numbers", "Grant", "2026-11-24", "true", "1"])
}

it("puts a reopened item back on the list and takes it out of the history") {
  let s = try setup()
  try s.todos.apply(.add(text: "Call Sam"))
  try s.todos.apply(.toggle(id: try idOf(s.todos, "Call Sam")))
  s.clock.now = at(2026, 11, 25, 9)
  expect(try flat(s.todos), [])
  let id = try s.todos.history().days[0].items[0].id
  expect(try s.todos.apply(.toggle(id: id)).groups[0].items.map { "\($0.text) \($0.done) \($0.carry)" }, ["Call Sam false 2"])
  expect(try s.todos.history().days, [])
}

it("keeps a finished item on the list while one of its sub-items is open") {
  let s = try setup()
  try s.todos.apply(.add(text: "Make the figures", group: "Paper"))
  let parent = try idOf(s.todos, "Make the figures")
  try s.todos.apply(.add(text: "Results plot", group: "ignored", parentId: parent))
  try s.todos.apply(.add(text: "Error bars", parentId: parent))
  try s.todos.apply(.toggle(id: parent))
  try s.todos.apply(.toggle(id: try idOf(s.todos, "Error bars")))
  s.clock.now = at(2026, 11, 24, 9)
  let top = try flat(s.todos)
  expect(top.map { "\($0.text) \($0.done)" }, ["Make the figures true"])
  expect(top[0].children.map { "\($0.text) \($0.done) \($0.group)" }, ["Results plot false Paper", "Error bars true Paper"])
  // a sub-item in the history says what it belonged to
  expect(try s.todos.history().days[0].items.first { $0.text == "Error bars" }?.parentText, "Make the figures")
  try s.todos.apply(.toggle(id: try idOf(s.todos, "Results plot")))
  s.clock.now = at(2026, 11, 25, 9)
  expect(try flat(s.todos), [])
}

it("refuses an empty text, a sub-item of a sub-item and an item that is gone") {
  let s = try setup()
  expectThrows { try s.todos.apply(.add(text: "  \n ")) }
  try s.todos.apply(.add(text: "Parent"))
  let parent = try idOf(s.todos, "Parent")
  try s.todos.apply(.add(text: "Child", parentId: parent))
  let child = try idOf(s.todos, "Child")
  expectThrows { try s.todos.apply(.add(text: "Grandchild", parentId: child)) }
  expectThrows { try s.todos.apply(.edit(id: parent, text: " ")) }
  expectThrows { try s.todos.apply(.toggle(id: 999)) }
  expect(try s.todos.load().all.count, 2)
}

it("renames the group of an item and its sub-items together, and deletes them together") {
  let s = try setup()
  try s.todos.apply(.add(text: "Parent", group: "Old"))
  let parent = try idOf(s.todos, "Parent")
  try s.todos.apply(.add(text: "Child", parentId: parent))
  let t = try s.todos.apply(.edit(id: parent, text: "Parent 2", group: "New"))
  expect(t.groups.map { $0.name }, ["New"])
  expect(t.all.map { "\($0.text) \($0.group)" }, ["Parent 2 New", "Child New"])
  expect(try s.todos.apply(.delete(id: parent)).all, [])
  expect(try s.store.count(), 0)
}

it("pages the history fourteen days at a time") {
  let s = try setup()
  for i in 0..<16 {
    s.clock.now = at(2026, 11, 1 + i, 9)
    try s.todos.apply(.add(text: "day \(i)"))
    try s.todos.apply(.toggle(id: try idOf(s.todos, "day \(i)")))
  }
  let h = try s.todos.history()
  expect(h.days.count, 14)
  expect(h.more, true)
  expect(h.days.first?.date, "2026-11-16")
  let rest = try s.todos.history(before: h.days.last?.date)
  expect(rest.days.map { $0.date }, ["2026-11-02", "2026-11-01"])
  expect(rest.more, false)
}

it("keeps the groups in the order they were put in, also on a day that shows only some of them") {
  let s = try setup()
  try s.todos.apply(.add(text: "loose"))
  for g in ["A", "B", "C"] { try s.todos.apply(.add(text: "in \(g)", group: g)) }
  try s.todos.apply(.add(text: "later", group: "D", day: "2026-11-27"))
  func names(_ day: String? = nil) throws -> [String] { try s.todos.load(day).groups.map { $0.name } }
  expect(try names(), ["", "A", "B", "C"])
  try s.todos.orderGroups(["C", "A", "", "B"])
  expect(try names(), ["C", "A", "", "B"])
  // a group never placed goes after the placed ones; one placed stays put when others are away
  s.clock.now = at(2026, 11, 27, 9)
  expect(try names(), ["C", "A", "", "B", "D"])
  try s.todos.apply(.toggle(id: try idOf(s.todos, "in A")))
  try s.todos.apply(.toggle(id: try idOf(s.todos, "in C")))
  s.clock.now = at(2026, 11, 28, 9)
  expect(try names(), ["", "B", "D"])
  try s.todos.orderGroups(["D", "B", ""])
  try s.todos.apply(.add(text: "back in A", group: "A"))
  try s.todos.apply(.add(text: "back in C", group: "C"))
  expect(try names(), ["C", "A", "D", "B", ""])
  expect(mergeGroupOrder(stored: ["x", "y"], shown: ["n", "y", "x"]), ["n", "y", "x"])
}

it("puts an item where it was dropped, in another group too, and leaves the rest in order") {
  let s = try setup()
  for t in ["a", "b", "c"] { try s.todos.apply(.add(text: t, group: "G")) }
  try s.todos.apply(.add(text: "x", group: "H"))
  let id = { (t: String) in try idOf(s.todos, t) }
  func texts(_ g: String) throws -> [String] { try s.todos.load().groups.first { $0.name == g }?.items.map { $0.text } ?? [] }
  try s.todos.moveItem(try id("a"), order: [try id("b"), try id("c"), try id("a")])
  expect(try texts("G"), ["b", "c", "a"])
  try s.todos.apply(.add(text: "d", group: "G"))
  expect(try texts("G"), ["b", "c", "a", "d"]) // a new item goes last
  // into another group, above what is there; its sub-item comes along
  try s.todos.apply(.add(text: "c1", parentId: try id("c")))
  try s.todos.apply(.add(text: "c2", parentId: try id("c")))
  try s.todos.moveItem(try id("c"), toGroup: "H", order: [try id("c"), try id("x")])
  expect(try texts("G"), ["b", "a", "d"])
  expect(try texts("H"), ["c", "x"])
  expect(try s.todos.load().all.filter { $0.parentId != nil }.map { "\($0.text) \($0.group)" }, ["c1 H", "c2 H"])
  // sub-items change places among themselves; a top-level id in the list is ignored
  try s.todos.moveItem(try id("c2"), order: [try id("c2"), try id("x"), try id("c1")])
  expect(try s.todos.load().all.filter { $0.parentId != nil }.map { $0.text }, ["c2", "c1"])
  expect(try texts("H"), ["c", "x"])
  // with one item hidden from the list handed in, it keeps its place relative to the others
  try s.todos.moveItem(try id("d"), order: [try id("d"), try id("b")])
  expect(try texts("G"), ["d", "a", "b"])
}

it("opens a list made before items could be moved, in the order they were added") {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("haru-check-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  let file = dir.appendingPathComponent("todos.db").path
  do {
    let old = try Database(path: file)
    try old.exec("""
      CREATE TABLE todos (id INTEGER PRIMARY KEY AUTOINCREMENT, parentId INTEGER, grp TEXT NOT NULL DEFAULT '', text TEXT NOT NULL,
        notes TEXT NOT NULL DEFAULT '', createdDay TEXT NOT NULL, startDay TEXT NOT NULL, doneAt INTEGER, doneDay TEXT, createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL);
      INSERT INTO todos (id, text, createdDay, startDay, createdAt, updatedAt) VALUES (3, 'first', '2026-11-20', '2026-11-20', 1, 1);
      INSERT INTO todos (id, text, createdDay, startDay, createdAt, updatedAt) VALUES (8, 'second', '2026-11-20', '2026-11-20', 1, 1);
      """)
  }
  let clock = Clock()
  let todos = Todos(store: try Store(path: file), now: { clock.now })
  try todos.apply(.add(text: "third"))
  expect(try flat(todos).map { $0.text }, ["first", "second", "third"])
  expect(try flat(todos).map { $0.must }, [false, false, false]) // nor could they be marked as a must
  try todos.moveItem(try idOf(todos, "third"), order: [try idOf(todos, "third"), try idOf(todos, "first"), try idOf(todos, "second")])
  expect(try flat(Todos(store: try Store(path: file), now: { clock.now })).map { $0.text }, ["third", "first", "second"])
}

it("marks a to-do as a must, by the menu or by a leading exclamation mark, and unmarks it") {
  let s = try setup()
  try s.todos.apply(.add(text: "Plain"))
  try s.todos.apply(.add(text: "! Send the report"))
  try s.todos.apply(.add(text: "！！전화하기", must: false))
  try s.todos.apply(.add(text: "Flagged", must: true))
  expect(try flat(s.todos).map { "\($0.text) \($0.must)" }, ["Plain false", "Send the report true", "전화하기 true", "Flagged true"])
  expectThrows { try s.todos.apply(.add(text: "!")) } // nothing left once the mark is off
  // a sub-item is marked on its own; marking the parent does not paint it
  let parent = try idOf(s.todos, "Plain")
  try s.todos.apply(.add(text: "Child", parentId: parent))
  try s.todos.apply(.edit(id: parent, must: true))
  expect(try s.todos.load().all.filter { $0.text == "Plain" || $0.text == "Child" }.map { $0.must }, [true, false])
  // other edits leave the mark alone; it stays through done and into the history
  try s.todos.apply(.edit(id: parent, text: "Plain 2"))
  try s.todos.apply(.toggle(id: parent))
  expect(try s.todos.history().days[0].items.map { "\($0.text) \($0.must)" }, ["Plain 2 true"])
  try s.todos.apply(.edit(id: parent, must: false))
  expect(try s.store.getTodo(parent)!.must, false)
  // editing a text to start with "!" is just a text
  try s.todos.apply(.edit(id: try idOf(s.todos, "Flagged"), text: "!important word", must: false))
  expect(try s.todos.load().all.first { $0.text == "!important word" }?.must, false)
}

it("re-sends the list only once the day has changed") {
  let s = try setup()
  try s.todos.apply(.add(text: "Outline the report"))
  s.clock.now = at(2026, 11, 23, 23, 59)
  expect(try s.todos.poll() == nil, true)
  s.clock.now = at(2026, 11, 24, 0, 1)
  expect(try s.todos.poll()?.date, "2026-11-24")
  expect(try s.todos.poll() == nil, true)
}

it("renames a group with everything in it, and joins it to a group that has the new name") {
  let s = try setup()
  try s.todos.apply(.add(text: "A1", group: "Alpha"))
  try s.todos.apply(.add(text: "A2", group: "Alpha"))
  try s.todos.apply(.add(text: "A2 child", parentId: try idOf(s.todos, "A2")))
  try s.todos.apply(.add(text: "B1", group: "Beta"))
  try s.todos.apply(.add(text: "Loose"))
  try s.todos.apply(.toggle(id: try idOf(s.todos, "A1")))
  try s.todos.orderGroups(["Beta", "Alpha", ""])
  try s.todos.renameGroup("Alpha", to: "  Thesis ")
  var l = try s.todos.load()
  expect(l.groups.map { "\($0.name):\($0.items.map { $0.text }.joined(separator: ","))" }, ["Beta:B1", "Thesis:A1,A2", ":Loose"])
  expect(l.all.first { $0.text == "A2 child" }?.group, "Thesis")
  expect(try s.todos.history().days.first?.items.first?.group, "Thesis") // the finished one too
  try s.todos.renameGroup("Thesis", to: "Beta")
  l = try s.todos.load()
  expect(l.groups.map { "\($0.name):\($0.items.map { $0.text }.joined(separator: ","))" }, ["Beta:A1,A2,B1", ":Loose"])
  try s.todos.renameGroup("Beta", to: "")
  expect(try s.todos.load().groups.map { $0.name }, [""])
  try s.todos.renameGroup("", to: "Nope") // the ungrouped ones have no name to change
  expect(try s.todos.load().groups.map { $0.name }, [""])
}

it("keeps projects by status, under way first and closed last, a new one planned") {
  let s = try setup()
  let p = Projects(store: s.store, now: { s.clock.now })
  let a = try p.add(name: "  Thesis ", summary: " Chapter drafts ")
  let b = try p.add(name: "Course project")
  try p.add(name: "Old paper", status: .completed)
  try p.add(name: "Side idea", status: .hold)
  try p.add(name: "Abandoned", status: .dropped)
  try p.add(name: "Submitted", status: .review)
  expect(try p.list().map { "\($0.name)|\($0.status.rawValue)|\($0.summary)" }, ["Submitted|review|", "Thesis|planned|Chapter drafts", "Course project|planned|", "Side idea|hold|", "Old paper|completed|", "Abandoned|dropped|"])
  // the whole order: worked on, written up, under review, waiting for someone, planned, put aside, closed
  let q = Projects(store: try Store(path: ":memory:"))
  for st in ProjectStatus.allCases.reversed() { try q.add(name: st.rawValue, status: st) }
  expect(try q.list().map { $0.name }, ["active", "writing", "review", "waiting", "planned", "hold", "completed", "dropped"])
  try p.update(b, status: .active)
  expect(try p.list().prefix(3).map { $0.name }, ["Course project", "Submitted", "Thesis"])
  // a status change puts it last among those already there
  try p.update(a, status: .active)
  expect(try p.list().prefix(3).map { $0.name }, ["Course project", "Thesis", "Submitted"])
  try p.reorder([a, b])
  expect(try p.list().map { $0.name }, ["Thesis", "Course project", "Submitted", "Side idea", "Old paper", "Abandoned"])
  try p.update(a, name: "Thesis v2", summary: "", notes: " line one\nline two ")
  let t = try p.list()[0]
  expect("\(t.name)|\(t.summary)|\(t.notes)|\(t.status.rawValue)", "Thesis v2||line one\nline two|active")
}

it("gives a project a kind in the manager's own words, and offers the kinds in use") {
  let s = try setup()
  let p = Projects(store: s.store)
  let a = try p.add(name: "Cell typing", kind: " Application ")
  let b = try p.add(name: "New encoder", kind: "Method")
  try p.add(name: "Atlas", kind: "application") // other capitals: the kind already there
  try p.add(name: "Untyped")
  expect(try p.list().map { $0.kind }, ["Application", "Method", "Application", ""])
  expect(try p.kinds(), ["Application", "Method"])
  try p.update(a, kind: "Benchmark")
  try p.update(b, kind: "")
  expect(try p.list().map { $0.kind }, ["Benchmark", "", "Application", ""])
  expect(try p.kinds(), ["Benchmark", "Application"])
  try p.update(a, summary: "kept") // a change of something else leaves the kind
  expect(try p.list()[0].kind, "Benchmark")
}

it("keeps a tag's colour for good, and gives two tags of a sort different colours") {
  let s = try setup()
  let p = Projects(store: s.store)
  let a = try p.add(name: "One", kind: "Method", track: "Paper")
  expect(try p.tagColors(), ["kind:method": 0, "track:paper": 0])
  // the only project changes its kind: the new kind is not the old one's colour
  try p.update(a, kind: "Application")
  expect(try p.tagColors()["kind:application"], 1)
  try p.update(a, kind: "method")
  expect(try p.tagColors()["kind:method"], 0)
  try p.add(name: "Two", kind: "Benchmark", track: "Grant")
  let c = try p.tagColors()
  expect([c["kind:method"], c["kind:application"], c["kind:benchmark"], c["track:paper"], c["track:grant"]], [0, 1, 2, 0, 1])
  // past the palette they start again from the least used
  for i in 0..<5 { try p.add(name: "More \(i)", kind: "K\(i)") }
  let d = try p.tagColors()
  expect((0..<5).map { d["kind:k\($0)"] ?? -1 }, [3, 4, 5, 0, 1])
}

it("gives a project a track beside its kind") {
  let s = try setup()
  let p = Projects(store: s.store)
  let a = try p.add(name: "Cell typing", kind: "Application", track: "Paper")
  try p.add(name: "Lab grant", track: "Grant")
  try p.add(name: "Second paper", track: "paper")
  expect(try p.list().map { "\($0.kind)|\($0.track)" }, ["Application|Paper", "|Grant", "|Paper"])
  expect(try p.tracks(), ["Paper", "Grant"])
  expect(try p.kinds(), ["Application"])
  try p.update(a, track: "")
  expect(try p.list()[0].track, "")
  expect(try p.list()[0].kind, "Application")
}

it("gives a project only the start it was given, and dates its end when it is closed") {
  let s = try setup()
  var day = "2026-11-23"
  let p = Projects(store: s.store, today: { day })
  let a = try p.add(name: "Waiting")
  let b = try p.add(name: "Running", status: .active)
  let c = try p.add(name: "Given", startDay: "2026-09-01")
  expect(try p.list().map { "\($0.name) \($0.startDay ?? "-") \($0.endDay ?? "-")" }, ["Running - -", "Waiting - -", "Given 2026-09-01 -"])
  day = "2026-12-01"
  try p.update(a, status: .active) // starting it makes no date up
  try p.update(c, status: .review)
  var l = try p.list()
  expect(l.map { "\($0.name) \($0.startDay ?? "-")" }, ["Running -", "Waiting -", "Given 2026-09-01"])
  day = "2026-12-20"
  try p.update(a, status: .completed)
  try p.update(c, status: .dropped)
  l = try p.list()
  expect(l.map { "\($0.name) \($0.startDay ?? "-") \($0.endDay ?? "-")" }, ["Running - -", "Waiting - 2026-12-20", "Given 2026-09-01 2026-12-20"])
  day = "2026-12-25"
  try p.update(c, summary: "still closed") // the end does not move
  expect(try p.list().first { $0.id == c }?.endDay, "2026-12-20")
  try p.update(c, status: .active) // opened again: no end, the start as it was
  expect(try p.list().first { $0.id == c }.map { "\($0.startDay ?? "-") \($0.endDay ?? "-")" }, "2026-09-01 -")
  // the end can be set by hand, but only on a closed project
  try p.update(a, endDay: "2026-12-10")
  expect(try p.list().first { $0.id == a }?.endDay, "2026-12-10")
  try p.update(a, endDay: "nonsense")
  expect(try p.list().first { $0.id == a }?.endDay, "2026-12-10")
  try p.update(c, endDay: "2026-12-24")
  expect(try p.list().first { $0.id == c }?.endDay, nil)
  try p.update(c, endDay: "2026-12-24", status: .completed)
  expect(try p.list().first { $0.id == c }?.endDay, "2026-12-24")
  try p.update(c, status: .active)
  let late = try p.add(name: "Long done", endDay: "2026-01-31", status: .completed)
  expect(try p.list().first { $0.id == late }?.endDay, "2026-01-31")
  try p.update(b, startDay: "2026-08-15")
  expect(try p.list().first { $0.id == b }?.startDay, "2026-08-15")
  try p.update(b, startDay: "")
  expect(try p.list().first { $0.id == b }?.startDay, nil)
}

it("keeps how a project is going, dated the day it was written") {
  let s = try setup()
  var day = "2026-12-01"
  let p = Projects(store: s.store, today: { day })
  let a = try p.add(name: "Model", status: .active)
  expect(try p.list()[0].progress, "")
  expect(try p.list()[0].progressDay, nil)
  try p.update(a, progress: "  baseline trained\nAUROC 0.81 ")
  expect(try p.list()[0].progress, "baseline trained\nAUROC 0.81")
  expect(try p.list()[0].progressDay, "2026-12-01")
  day = "2026-12-05"
  try p.update(a, summary: "other things change") // the date is of the progress, not of the project
  try p.update(a, progress: "baseline trained\nAUROC 0.81")
  expect(try p.list()[0].progressDay, "2026-12-01")
  try p.update(a, progress: "AUROC 0.86 with the new loss")
  expect(try p.list()[0].progressDay, "2026-12-05")
  let b = try p.add(name: "Written at once", progress: " first numbers in ")
  expect(try p.list().first { $0.id == b }.map { "\($0.progress)|\($0.progressDay ?? "-")" }, "first numbers in|2026-12-05")
  try p.update(a, progress: " ")
  expect(try p.list()[0].progress, "")
  expect(try p.list()[0].progressDay, nil)
}

it("keeps what was done for a project, the latest first, and offers the kinds in use") {
  let s = try setup()
  var day = "2026-11-23"
  let p = Projects(store: s.store, today: { day })
  let a = try p.add(name: "Atlas"), b = try p.add(name: "Borealis")
  func events(_ id: Int64) throws -> [String] { try p.list().first { $0.id == id }!.events.map { "\($0.day) \($0.kind)|\($0.text)" } }
  // with no day given it is dated the list's own day
  let first = try p.addEvent(a, kind: "Lab meeting", text: " First results ")
  try p.addEvent(a, day: "2026-10-02", kind: "Poster", text: "Autumn workshop")
  day = "2026-11-30"
  try p.addEvent(a, kind: "lab meeting")
  try p.addEvent(b, day: "nonsense", text: "Talk at the seminar")
  expect(try events(a), ["2026-11-30 Lab meeting|", "2026-11-23 Lab meeting|First results", "2026-10-02 Poster|Autumn workshop"])
  expect(try events(b), ["2026-11-30 |Talk at the seminar"])
  // the kind used most first
  expect(try p.eventKinds(), ["Lab meeting", "Poster"])
  // one with neither a kind nor a text is refused
  expectThrows { try p.addEvent(a, kind: " ", text: "") }
  expectThrows { try p.updateEvent(first, kind: "", text: "") }
  expectThrows { try p.addEvent(999, text: "Nowhere") }
  try p.updateEvent(first, day: "2026-12-01", text: "Second results")
  try p.updateEvent(first, day: "nonsense")
  expect(try events(a).first, "2026-12-01 Lab meeting|Second results")
  try p.deleteEvent(first)
  expect(try events(a).count, 2)
  // they go with their project, and only with it
  try p.delete(a)
  expect(try s.store.db.query("SELECT id FROM project_events").count, 1)
  expect(try events(b).count, 1)
}

it("keeps dates to keep in mind, the nearest first, and drops one the day after its last") {
  let s = try setup()
  var day = "2026-12-23"
  let k = KeyDates(store: s.store, today: { day })
  let talk = try k.add(text: " Abstract due ", day: "2027-01-04")
  let conf = try k.add(text: "Conference", day: "2027-01-12", endDay: "2027-01-14")
  try k.add(text: "Seminar", day: "2026-12-23")
  // an end that is not later than the start leaves one day
  let odd = try k.add(text: "Backwards", day: "2027-02-10", endDay: "2027-02-01")
  func lines(_ ds: [KeyDate]) -> [String] { ds.map { "\($0.text) \($0.day)\($0.endDay == $0.day ? "" : "~" + $0.endDay)" } }
  expect(lines(try k.upcoming()), ["Seminar 2026-12-23", "Abstract due 2027-01-04", "Conference 2027-01-12~2027-01-14", "Backwards 2027-02-10"])
  expect(try k.past().count, 0)
  let all = try k.list()
  func cd(_ id: Int64) throws -> Countdown { countdown(try k.list().first { $0.id == id }!, today: day) }
  expect(countdown(all[0], today: day), .today)
  expect(try cd(talk), .ahead(12))
  expect(try cd(conf), .ahead(20))
  // a date of several days is under way from its first day to its last, and past the day after
  day = "2027-01-13"
  expect(try cd(conf), .running(day: 2, of: 3))
  expect(lines(try k.upcoming()), ["Conference 2027-01-12~2027-01-14", "Backwards 2027-02-10"])
  expect(lines(try k.past()), ["Abstract due 2027-01-04", "Seminar 2026-12-23"])
  day = "2027-01-15"
  expect(try cd(conf), .past(1))
  expect(lines(try k.upcoming()), ["Backwards 2027-02-10"])
  // what can be changed, and what is refused
  try k.update(odd, text: "Defence", endDay: "2027-02-11")
  try k.update(conf, endDay: "")
  expect(lines(try k.list().filter { [odd, conf].contains($0.id) }), ["Conference 2027-01-12", "Defence 2027-02-10~2027-02-11"])
  expectThrows { try k.add(text: " ", day: "2027-03-01") }
  expectThrows { try k.add(text: "No day", day: "soon") }
  expectThrows { try k.update(odd, text: "") }
  try k.delete(odd)
  expect(try k.upcoming().count, 0)
  // notes, kept through a change that does not name them
  let n = try k.add(text: "Viva", day: "2027-03-01", notes: " Room 301\nBring the slides ")
  try k.update(n, text: "Defence")
  expect(try k.list().first { $0.id == n }?.notes, "Room 301\nBring the slides")
  try k.update(n, notes: "")
  expect(try k.list().first { $0.id == n }?.notes, "")
}

it("gives a date a time of day, and orders a day's dates by it") {
  let s = try setup()
  let k = KeyDates(store: s.store, today: { "2026-12-23" })
  let late = try k.add(text: "Seminar", day: "2027-01-04", time: "16:30")
  try k.add(text: "Stand-up", day: "2027-01-04", time: "9:5")
  try k.add(text: "Abstract due", day: "2027-01-04")
  // none first, then by the clock; a time is kept as HH:MM
  expect(try k.list().map { "\($0.text) \($0.time)" }, ["Abstract due ", "Stand-up 09:05", "Seminar 16:30"])
  try k.update(late, text: "Colloquium")
  expect(try k.list().last?.time, "16:30")
  try k.update(late, time: "")
  expect(try k.list().first { $0.id == late }?.time, "")
  expectThrows { try k.add(text: "Never", day: "2027-01-04", time: "25:00") }
  expectThrows { try k.update(late, time: "noon") }
  // typing one: the hour moves on at two digits or at one that cannot start two
  func typed(_ p: TimePart, _ old: String, _ new: String, fresh: Bool = false) -> String { let r = timePartTyped(p, was: old, now: new, fresh: fresh); return "\(r.text)\(r.done ? ">" : "")" }
  expect(typed(.hour, "", "1"), "1")
  expect(typed(.hour, "1", "14"), "14>")
  expect(typed(.hour, "", "9"), "9>")
  expect(typed(.hour, "2", "27"), "23>")
  expect(typed(.hour, "", "0"), "0")
  expect(typed(.hour, "", "9:"), "9>")
  expect(typed(.minute, "", "3"), "3")
  expect(typed(.minute, "3", "30"), "30>")
  expect(typed(.minute, "30", "304", fresh: true), "4")
  expect(timeFromParts("14", "30"), "14:30")
  expect(timeFromParts("9", ""), "09:00")
  expect(timeFromParts("", ""), "")
  expect(timeFromParts("", "30"), nil)
}

it("colours a date by its kind, a colour the kind keeps for good") {
  let s = try setup()
  let k = KeyDates(store: s.store, today: { "2026-12-23" })
  let a = try k.add(text: "Abstract due", day: "2027-01-04", kind: "Deadline")
  let b = try k.add(text: "Spring meeting", day: "2027-01-12", endDay: "2027-01-14", kind: "Conference")
  try k.add(text: "Camera-ready", day: "2027-02-01", kind: " deadline ")
  let plain = try k.add(text: "Dentist", day: "2027-01-05")
  func of(_ id: Int64) throws -> KeyDate { try k.list().first { $0.id == id }! }
  // the same kind in other capitals is the one already there, and has its colour; another kind has another
  expect(try k.list().map { $0.kind }, ["Deadline", "", "Conference", "Deadline"])
  expect(try k.list().filter { $0.kind == "Deadline" }.map { $0.color }, [0, 0])
  expect(try of(b).color, 1)
  // none without a kind
  expect(try of(plain).color, nil)
  // the kind used most first
  expect(try k.kinds(), ["Deadline", "Conference"])
  // a kind keeps its colour when the dates that had it are gone, and a new kind does not take it
  try k.update(a, kind: "Meeting")
  expect(try of(a).color, 2)
  try k.update(b, kind: "")
  expect(try of(b).color, nil)
  try k.update(plain, kind: "conference")
  expect(try of(plain).color, 1)
  // a change that does not name the kind leaves it
  try k.update(a, text: "Group meeting")
  expect(try of(a).kind, "Meeting")
}

it("draws dates that share a day on different lines of the calendar") {
  func d(_ id: Int64, _ a: String, _ b: String) -> KeyDate { KeyDate(id: id, text: "", day: a, endDay: b, color: 0) }
  let lanes = dateLanes([d(1, "2027-01-12", "2027-01-14"), d(2, "2027-01-13", "2027-01-13"), d(3, "2027-01-14", "2027-01-20"), d(4, "2027-01-15", "2027-01-15"), d(5, "2027-01-12", "2027-01-12")])
  // the longer of two that start together is on the first line; a line is taken again once it is free
  expect(lanes, [1: 0, 5: 1, 2: 1, 3: 1, 4: 0])
}

it("moves on through a date field as its parts fill up") {
  func typed(_ p: DayPart, _ old: String, _ new: String, fresh: Bool = false) -> String { let r = dayPartTyped(p, was: old, now: new, fresh: fresh); return "\(r.text)\(r.done ? ">" : "")" }
  // a year is done at four digits
  expect(typed(.year, "202", "2027"), "2027>")
  expect(typed(.year, "20", "202"), "202")
  // or at its last two, which are of this century; "20" and "19" wait, as they may start a whole year
  expect(typed(.year, "2", "27"), "2027>")
  expect(typed(.year, "0", "05"), "2005>")
  expect(typed(.year, "2", "20"), "20")
  expect(typed(.year, "1", "19"), "19")
  expect(typed(.year, "20", "20."), "2020>")
  expect(typed(.year, "2026", "20262", fresh: true), "2")
  // a month at two, or at one that cannot start a two-digit month
  expect(typed(.month, "", "1"), "1")
  expect(typed(.month, "1", "12"), "12>")
  expect(typed(.month, "", "3"), "3>")
  expect(typed(.month, "1", "19"), "12>")
  // a day likewise: 1 to 3 wait for a second digit
  expect(typed(.day, "", "3"), "3")
  expect(typed(.day, "", "4"), "4>")
  expect(typed(.day, "3", "31"), "31>")
  expect(typed(.day, "", "0"), "0")
  // the first digit typed into a part that already holds something replaces it
  expect(typed(.month, "12", "123", fresh: true), "3>")
  expect(typed(.year, "2026", "20262", fresh: true), "2")
  expect(typed(.day, "23", "231"), "23>")
  // a separator finishes a part; anything that is not a digit is dropped
  expect(typed(.month, "", "1/"), "1>")
  expect(typed(.day, "", "x"), "")
  // the parts make a day, one past the month's end taken as its last
  expect(dayFromParts("2027", "1", "4"), "2027-01-04")
  expect(dayFromParts("2027", "2", "31"), "2027-02-28")
  expect(dayFromParts("2028", "2", "31"), "2028-02-29")
  expect(dayFromParts("202", "2", "3"), nil)
  expect(dayFromParts("20", "2", "3"), "2020-02-03")
  expect(dayFromParts("2027", "", "3"), nil)
  expect(dayFromParts("2027", "13", "3"), nil)
  expect(dayFromParts("2027", "1", "0"), nil)
}

it("counts the time between two days in years, months and days") {
  func f(_ a: String, _ b: String) -> String { let s = span(a, b); return "\(s.years) \(s.months) \(s.days)" }
  expect(f("2026-09-01", "2026-09-01"), "0 0 0")
  expect(f("2026-09-01", "2026-09-30"), "0 0 29")
  expect(f("2026-09-01", "2026-12-22"), "0 3 21")
  expect(f("2026-01-31", "2026-03-01"), "0 1 1")
  expect(f("2025-12-22", "2026-12-22"), "1 0 0")
  expect(f("2024-02-29", "2026-03-01"), "2 0 1")
  expect(f("2026-12-22", "2026-09-01"), "0 0 0")
}

it("refuses a project with no name or with a name already taken") {
  let s = try setup()
  let p = Projects(store: s.store)
  let a = try p.add(name: "Thesis")
  expectThrows { try p.add(name: "   ") }
  expectThrows { try p.add(name: "thesis") }
  let b = try p.add(name: "Other")
  expectThrows { try p.update(b, name: "THESIS") }
  try p.update(a, name: "Thesis") // its own name is not a clash
  expect(try p.list().count, 2)
}

it("shows on a project how many to-dos are open in the group of the same name, and keeps them when it is deleted") {
  let s = try setup()
  let p = Projects(store: s.store)
  let id = try p.add(name: "Thesis")
  try p.add(name: "Unrelated")
  try s.todos.apply(.add(text: "Write intro", group: "thesis"))
  try s.todos.apply(.add(text: "Figures", group: "Thesis"))
  try s.todos.apply(.add(text: "Fig. 1", parentId: try idOf(s.todos, "Figures")))
  try s.todos.apply(.add(text: "Elsewhere", group: "Chores"))
  try s.todos.apply(.add(text: "Later", group: "Thesis", day: "2026-12-01"))
  expect(try p.list().map { "\($0.name) \($0.openTodos)" }, ["Thesis 4", "Unrelated 0"])
  try s.todos.apply(.toggle(id: try idOf(s.todos, "Write intro")))
  expect(try p.list()[0].openTodos, 3)
  try p.delete(id)
  expect(try p.list().map { $0.name }, ["Unrelated"])
  expect(try s.store.count(), 5)
}

it("reads the old name of writing up as writing, once") {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("haru-check-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  let file = dir.appendingPathComponent("old.db").path
  do {
    let old = try Store(path: file)
    try Projects(store: old).add(name: "Draft", status: .review)
    try old.db.exec("PRAGMA user_version = 0")
  }
  let p = Projects(store: try Store(path: file))
  expect(try p.list().map { "\($0.name) \($0.status.rawValue)" }, ["Draft writing"])
  // from now on review is its own status and stays what it is
  try p.add(name: "Sent", status: .review)
  let again = Projects(store: try Store(path: file))
  expect(try again.list().map { "\($0.name) \($0.status.rawValue)" }, ["Draft writing", "Sent review"])
}

it("finds a web address typed as it is, and leaves out what only ends the sentence") {
  expect(bareLinks(in: "see https://example.org/a_b?q=1 today").map { $0.url }, ["https://example.org/a_b?q=1"])
  expect(bareLinks(in: "It is at https://example.org/paper.").map { $0.url }, ["https://example.org/paper"])
  expect(bareLinks(in: "(https://example.org/x)").map { $0.url }, ["https://example.org/x"])
  expect(bareLinks(in: "https://en.wikipedia.org/wiki/Haru_(film)").map { $0.url }, ["https://en.wikipedia.org/wiki/Haru_(film)"])
  expect(bareLinks(in: "https://example.org에서 받기").map { $0.url }, ["https://example.org"])
  expect(bareLinks(in: "a http://one.example, b https://two.example!").map { $0.url }, ["http://one.example", "https://two.example"])
  expect(bareLinks(in: "no address here, not even http:// or www.").map { $0.url }, [])
}

it("takes www. as an address and opens it over https") {
  let l = bareLinks(in: "at www.example.org/a now")
  expect(l.map { $0.text }, ["www.example.org/a"])
  expect(l.map { $0.url }, ["https://www.example.org/a"])
  expect(bareLinks(in: "https://www.example.org").map { $0.url }, ["https://www.example.org"])
}

it("leaves an address alone when it is already Markdown's or part of a word") {
  expect(bareLinks(in: "[the repo](https://example.org/r)").count, 0)
  expect(bareLinks(in: "<https://example.org/r>").count, 0)
  expect(bareLinks(in: "run `curl https://example.org/r` first").count, 0)
  expect(bareLinks(in: "me@www.example.org").count, 0)
  expect(autolinked("[the repo](https://example.org/r) and https://example.org/s"), "[the repo](https://example.org/r) and [https://example.org/s](<https://example.org/s>)")
}

it("writes a bare address as a Markdown link that shows it as typed") {
  expect(autolinked("see https://example.org/a_b."), "see [https://example.org/a\\_b](<https://example.org/a_b>).")
  expect(autolinked("www.example.org"), "[www.example.org](<https://www.example.org>)")
  expect(autolinked("nothing to link"), "nothing to link")
}

it("knows GitHub, a paper and a video call by the host, and is not fooled by a look-alike") {
  expect(linkSite("https://github.com/someone/repo"), .github)
  expect(linkSite("https://gist.github.com/someone/abc"), .github)
  expect(linkSite("https://www.GitHub.com/someone"), .github)
  expect(linkSite("https://github.com.evil.example/someone"), nil)
  expect(linkSite("https://notgithub.com/someone"), nil)
  expect(linkSite("https://arxiv.org/abs/2601.00001"), .paper)
  expect(linkSite("https://doi.org/10.1000/xyz"), .paper)
  expect(linkSite("https://lab.zoom.us/j/123"), .meeting)
  expect(linkSite("https://example.org"), nil)
}

it("opens web pages and mail only") {
  expect(linkOpens("https://example.org"), true)
  expect(linkOpens("HTTP://example.org"), true)
  expect(linkOpens("mailto:someone@example.org"), true)
  expect(linkOpens("file:///etc/passwd"), false)
  expect(linkOpens("x-apple.systempreferences:"), false)
  expect(linkOpens("not a url"), false)
}

it("opens a list made before there were projects, or before they had kinds") {
  let dir = FileManager.default.temporaryDirectory.appendingPathComponent("haru-check-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: dir) }
  let file = dir.appendingPathComponent("old.db").path
  do {
    let old = try Store(path: file)
    try old.addTodo(parentId: nil, grp: "", text: "Kept", notes: "", createdDay: "2026-11-23")
    try old.db.exec("DROP TABLE projects")
  }
  do {
    // and one made before a project could be given a kind
    let old = try Database(path: file)
    try old.exec("""
      CREATE TABLE projects (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, status TEXT NOT NULL DEFAULT 'planned',
        summary TEXT NOT NULL DEFAULT '', notes TEXT NOT NULL DEFAULT '', pos INTEGER NOT NULL DEFAULT 0, createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL);
      INSERT INTO projects (name, pos, createdAt, updatedAt) VALUES ('Earlier', 1, 1, 1);
      """)
  }
  let store = try Store(path: file)
  let p = Projects(store: store)
  expect(try p.list().map { "\($0.name)|\($0.kind)|\($0.track)|\($0.startDay ?? "-")" }, ["Earlier|||-"])
  try p.add(name: "First", kind: "Method")
  expect(try p.list().map { "\($0.name)|\($0.kind)" }, ["Earlier|", "First|Method"])
  expect(try store.count(), 1)
  // and dates from before they had notes
  try store.db.exec("DROP TABLE key_dates; CREATE TABLE key_dates (id INTEGER PRIMARY KEY AUTOINCREMENT, text TEXT NOT NULL, day TEXT NOT NULL, endDay TEXT NOT NULL, color INTEGER NOT NULL DEFAULT 0, createdAt INTEGER NOT NULL, updatedAt INTEGER NOT NULL); INSERT INTO key_dates (text, day, endDay, createdAt, updatedAt) VALUES ('Old date', '2027-01-04', '2027-01-04', 1, 1);")
  let dates = KeyDates(store: try Store(path: file))
  expect(try dates.list().map { "\($0.text)|\($0.notes)|\($0.kind)|\($0.color ?? -1)" }, ["Old date|||-1"])
  try dates.update(try dates.list()[0].id, notes: "Kept")
  expect(try dates.list()[0].notes, "Kept")
}

print(failures == 0 ? "\nall checks passed" : "\n\(failures) failed")
exit(failures == 0 ? 0 : 1)
