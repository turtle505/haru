// What the panel shows and what it is in the middle of. The list itself lives in HaruCore; after every change
// the model simply reads it again.
import Foundation
import SwiftUI
import HaruCore

enum Editing: Equatable {
  case edit(Int64)
  case notes(Int64)
  /** moving an item to another day */
  case day(Int64)
  /** `group` nil = the panel's own ＋, which also asks for the group */
  case add(group: String?, parent: Int64?)
  /** renaming a group */
  case group(String)
}

enum Tab { case today, projects }

enum ProjectEditing: Equatable {
  case add
  case edit(Int64)
  case notes(Int64)
  /** writing how a project is going */
  case progress(Int64)
  /** writing down something done for a project: a new one (`event` nil) or one being changed */
  case event(project: Int64, event: Int64?)
}

/** the form for a date to keep in mind: a new one, or one being changed */
enum DateEditing: Equatable {
  case add
  case edit(Int64)
}

final class Model: ObservableObject {
  let todos: Todos
  let projects: Projects
  let dates: KeyDates
  /** the dates still to come or under way, the nearest first; shown in the window only */
  @Published var upcomingDates: [KeyDate] = []
  /** the ones that are over, the latest first */
  @Published var pastDates: [KeyDate] = []
  /** the kinds dates have been given, the one used most first, and each one's place in the palette (by its name in lower case) */
  @Published var dateKinds: [String] = []
  @Published var dateKindColors: [String: Int] = [:]
  @Published var dateEditing: DateEditing?
  /** goes up with each date added, which makes the form for a new one again (empty, with the keyboard) */
  @Published var dateRound = 0
  /** the narrow window's list of dates shows all of them, not the nearest few */
  @Published var allDatesOpen = false
  @Published var pastDatesOpen = false
  /** dates whose notes are shown */
  @Published var openDateNotes: Set<Int64> = []
  /** which of the two lists the panel shows */
  @Published var tab: Tab = .today
  @Published var projectList: [Project] = []
  /** the kinds projects have been given, in the order they first were */
  @Published var projectKinds: [String] = []
  @Published var projectTracks: [String] = []
  @Published var projectEditing: ProjectEditing?
  @Published var projectConfirmDelete: Int64?
  @Published var openProjectNotes: Set<Int64> = []
  /** projects that are opened: their progress and events are in sight; the others show neither */
  @Published var openProjects: Set<Int64> = []
  /** the kinds events have been given, the one used most first */
  @Published var projectEventKinds: [String] = []
  /** statuses whose projects are folded away: the closed ones, until they are opened */
  @Published var foldedStatuses: Set<ProjectStatus> = [.completed, .dropped]
  /** today's list */
  @Published var real: TodayTodos
  /** the day in view when it is not today, and its list */
  @Published var viewDay: String?
  @Published var viewData: TodayTodos?
  /** month the calendar shows (YYYY-MM); nil = the month of the day in view */
  @Published var calMonth: String?
  @Published var monthData: [String: DayCount] = [:]
  @Published var editing: Editing?
  /** the item whose delete is waiting for a yes */
  @Published var confirmDelete: Int64?
  /** items whose notes are shown */
  @Published var openNotes: Set<Int64> = []
  @Published var hideDone: Bool { didSet { UserDefaults.standard.set(hideDone, forKey: Keys.hideDone) } }
  @Published var calOpen: Bool { didSet { UserDefaults.standard.set(calOpen, forKey: Keys.calendar) } }
  /** a line shown at the bottom for a few seconds */
  @Published var notice: String?
  @Published var showHistory = false
  @Published var history = TodoHistory()
  @Published var dayStartHour: Int
  /** "ko", "en" or "" (follow the system) */
  @Published var language: String = UserDefaults.standard.string(forKey: Keys.language) ?? ""

  /** the group or item being dragged, and where the line showing its new place is drawn */
  var dragging: Piece?
  /** the same, once the drag is over a list: it is drawn faint there, so what is moving can be seen */
  @Published var dragShown: Piece?
  /**
   * where each group and item is drawn in the list (kept here, not published: it changes with every layout), in
   * the panel (false) and in the window (true), which lay the same list out at their own widths
   */
  var frames: [Bool: [Piece: CGRect]] = [:]
  @Published var dropLine: DropLine?

  /** The drag is over, dropped or given up. */
  func endDrag() {
    dragging = nil
    if dragShown != nil { dragShown = nil }
    if dropLine != nil { dropLine = nil }
  }

  /** 1 = the system's text sizes */
  @Published var textScale: Double = 1 {
    didSet {
      Haru.textScale = CGFloat(textScale)
      UserDefaults.standard.set(textScale, forKey: Keys.textScale)
      sizeChanged?()
    }
  }

  var onChange: (() -> Void)?
  /** the panel's size follows the text size */
  var sizeChanged: (() -> Void)?
  var openWindow: (() -> Void)?
  /** puts the menu bar panel away (after a link in it is opened) */
  var closePanel: (() -> Void)?
  var onTopChanged: (() -> Void)?
  var shortcutChanged: (() -> Void)?
  @Published var shortcut: String = UserDefaults.standard.string(forKey: Keys.shortcut) ?? Shortcut.standard {
    didSet {
      UserDefaults.standard.set(shortcut, forKey: Keys.shortcut)
      shortcutChanged?()
    }
  }
  var dockChanged: (() -> Void)?
  /** the app keeps its Dock icon even with no window open */
  @Published var showInDock: Bool = UserDefaults.standard.object(forKey: Keys.dock) as? Bool ?? true {
    didSet {
      UserDefaults.standard.set(showInDock, forKey: Keys.dock)
      dockChanged?()
    }
  }
  /** the window floats above other windows */
  @Published var onTop: Bool = UserDefaults.standard.bool(forKey: Keys.onTop) {
    didSet {
      UserDefaults.standard.set(onTop, forKey: Keys.onTop)
      onTopChanged?()
    }
  }

  init(todos: Todos) throws {
    self.todos = todos
    // a project's dates turn over when the list's day does
    projects = Projects(store: todos.store, today: { todos.today() })
    dates = KeyDates(store: todos.store, today: { todos.today() })
    upcomingDates = try dates.upcoming()
    pastDates = try dates.past()
    dateKinds = try dates.kinds()
    dateKindColors = try dates.kindColors()
    projectList = try projects.list()
    projectKinds = try projects.kinds()
    projectTracks = try projects.tracks()
    tagColorIndex = try projects.tagColors()
    projectEventKinds = try projects.eventKinds()
    real = try todos.load()
    dayStartHour = todos.dayStartHour
    hideDone = UserDefaults.standard.bool(forKey: Keys.hideDone)
    calOpen = UserDefaults.standard.object(forKey: Keys.calendar) as? Bool ?? true
    monthData = (try? todos.month(monthOf(real.date))) ?? [:]
    let saved = UserDefaults.standard.double(forKey: Keys.textScale)
    textScale = saved > 0 ? min(max(saved, 0.8), 1.6) : 1
    Haru.textScale = CGFloat(textScale)
  }

  /** the list on screen */
  var shown: TodayTodos { viewData ?? real }
  var month: String { calMonth ?? monthOf(viewDay ?? real.date) }
  var isToday: Bool { viewDay == nil }
  var isFuture: Bool { viewDay.map { $0 > real.today } ?? false }

  /** open items on today's list, sub-items included: the number in the menu bar */
  var openCount: Int { real.all.filter { !$0.done }.count }

  func say(_ text: String) {
    notice = text
    DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
      if self?.notice == text { self?.notice = nil }
    }
  }

  private func attempt(_ body: () throws -> Void) {
    do { try body() } catch { say(error.localizedDescription) }
  }

  /** Read everything on screen again. */
  func refresh() {
    attempt {
      real = try todos.load()
      if let d = viewDay, d == real.today { viewDay = nil }
      viewData = try viewDay.map { try todos.load($0) }
      monthData = try todos.month(month)
      if showHistory { history = try todos.history() }
      // the item being edited is gone: close the editor
      let ids = Set(shown.all.map { $0.id })
      switch editing {
      case .edit(let id), .notes(let id), .day(let id): if !ids.contains(id) { editing = nil }
      case .add(_, let parent?): if !ids.contains(parent) { editing = nil }
      case .group(let name): if !shown.groups.contains(where: { $0.name == name }) { editing = nil }
      default: break
      }
      if let id = confirmDelete, !ids.contains(id) { confirmDelete = nil }
      projectList = try projects.list()
      projectKinds = try projects.kinds()
      projectTracks = try projects.tracks()
      tagColorIndex = try projects.tagColors()
      projectEventKinds = try projects.eventKinds()
      let pids = Set(projectList.map { $0.id })
      switch projectEditing {
      case .edit(let id), .notes(let id), .progress(let id), .event(let id, nil): if !pids.contains(id) { projectEditing = nil }
      case .event(_, let eid?): if !projectList.contains(where: { $0.events.contains { $0.id == eid } }) { projectEditing = nil }
      default: break
      }
      if let id = projectConfirmDelete, !pids.contains(id) { projectConfirmDelete = nil }
      upcomingDates = try dates.upcoming()
      pastDates = try dates.past()
      dateKinds = try dates.kinds()
      dateKindColors = try dates.kindColors()
      if case .edit(let id) = dateEditing, !(upcomingDates + pastDates).contains(where: { $0.id == id }) { dateEditing = nil }
    }
    onChange?()
  }

  /** Called every half minute: the list rolls over when the day has changed. */
  func poll() {
    if (try? todos.poll()) != nil { refresh() }
  }

  func apply(_ op: TodoOp) {
    attempt { try todos.apply(op) }
    refresh()
  }

  func closeEditors() {
    editing = nil
    confirmDelete = nil
    projectEditing = nil
    projectConfirmDelete = nil
    dateEditing = nil
  }

  // ---- dates to keep in mind

  /** Saves a new date (`d` nil) or a changed one. One that says nothing leaves the form open, and so does a new one, for the next. */
  func submitDate(_ d: KeyDate?, text: String, day: String, endDay: String?, notes: String, kind: String, time: String) {
    do {
      if let d {
        try dates.update(d.id, text: text, day: day, endDay: endDay ?? "", notes: notes, kind: kind, time: time)
        // notes just written are in sight
        if notes.trimmingCharacters(in: .whitespacesAndNewlines) != d.notes && !notes.isEmpty { openDateNotes.insert(d.id) }
      } else {
        let id = try dates.add(text: text, day: day, endDay: endDay, notes: notes, kind: kind, time: time)
        if !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { openDateNotes.insert(id) }
      }
      // after a new one the form stays open, empty, for the next
      if d == nil { dateRound += 1 } else { dateEditing = nil }
    } catch { say(error.localizedDescription) }
    refresh()
  }

  func deleteDate(_ d: KeyDate) {
    attempt { try dates.delete(d.id) }
    refresh()
  }

  // ---- projects

  /** The ＋ of whichever list is in view. */
  func startAdding() {
    if tab == .projects { projectEditing = .add } else { editing = .add(group: nil, parent: nil) }
  }

  /** Saves a new project (`p` nil) or a changed one. A name that cannot be used leaves the form open. */
  func submitProject(_ p: Project?, _ d: ProjectDraft) {
    do {
      if let p {
        try projects.update(p.id, name: d.name, summary: d.summary, progress: d.progress, kind: d.kind, track: d.track, startDay: d.startDay ?? "", endDay: d.endDay, status: d.status)
        // the group of its to-dos goes by the project's name: it follows a new name
        let name = d.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if name != p.name {
          for g in try todos.store.todoGroups(limit: 1000) where g.lowercased() == p.name.lowercased() { try todos.renameGroup(g, to: name) }
        }
      } else {
        try projects.add(name: d.name, summary: d.summary, kind: d.kind, track: d.track, startDay: d.startDay, endDay: d.endDay, progress: d.progress, status: d.status)
      }
      if d.status != p?.status { foldedStatuses.remove(d.status) }
      projectEditing = nil
    } catch { say(error.localizedDescription) }
    refresh()
  }

  func submitProjectProgress(_ p: Project, progress raw: String) {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    projectEditing = nil
    openProjects.insert(p.id)
    if text != p.progress { attempt { try projects.update(p.id, progress: text) } }
    refresh()
  }

  func submitProjectNotes(_ p: Project, notes raw: String) {
    let notes = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    projectEditing = nil
    if !notes.isEmpty { openProjectNotes.insert(p.id) }
    if notes != p.notes { attempt { try projects.update(p.id, notes: notes) } }
    refresh()
  }

  /** Saves a new event of the project (`e` nil) or a changed one. One that says nothing leaves the form open. */
  func submitEvent(_ p: Project, _ e: ProjectEvent?, day: String, kind: String, text: String) {
    do {
      if let e { try projects.updateEvent(e.id, day: day, kind: kind, text: text) } else { try projects.addEvent(p.id, day: day, kind: kind, text: text) }
      openProjects.insert(p.id)
      projectEditing = nil
    } catch { say(error.localizedDescription) }
    refresh()
  }

  func deleteEvent(_ e: ProjectEvent) {
    attempt { try projects.deleteEvent(e.id) }
    refresh()
  }

  func setStatus(_ p: Project, _ s: ProjectStatus) {
    if s == p.status { return }
    attempt { try projects.update(p.id, status: s) }
    // it went into a folded section: open it, so the project does not seem to vanish
    foldedStatuses.remove(s)
    refresh()
  }

  func setKind(_ p: Project, _ kind: String) {
    attempt { try projects.update(p.id, kind: kind) }
    refresh()
  }

  func setTrack(_ p: Project, _ track: String) {
    attempt { try projects.update(p.id, track: track) }
    refresh()
  }

  func deleteProject(_ p: Project) {
    projectConfirmDelete = nil
    attempt { try projects.delete(p.id) }
    refresh()
  }

  func orderProjects(_ ids: [Int64]) {
    attempt { try projects.reorder(ids) }
    refresh()
  }

  // ---- the calendar

  func pick(_ day: String) {
    viewDay = day == real.today ? nil : day
    calMonth = monthOf(day)
    closeEditors()
    refresh()
  }

  func shiftCalendar(_ n: Int) {
    calMonth = shiftMonth(month, n)
    refresh()
  }

  // ---- what the editors hand back

  func submitAdd(text raw: String, group typed: String?) {
    guard case .add(let group, let parent) = editing else { return }
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if text.isEmpty { return }
    // the form stays open, for the next one
    if let parent { return apply(.add(text: text, parentId: parent)) }
    // a later day in view plans it for that day; an earlier one cannot take new items, so it goes on today's list
    let day = isFuture ? viewDay : nil
    if let d = viewDay, d < real.today { say(L("지난 날에는 추가할 수 없어 오늘 목록에 넣었습니다.", "An earlier day takes no new items; it went on today's list.")) }
    apply(.add(text: text, group: group ?? typed?.trimmingCharacters(in: .whitespaces) ?? "", day: day))
  }

  func submitEdit(_ it: TodoItem, text raw: String, group typed: String?) {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    editing = nil
    // an emptied text asks whether the item should go
    if text.isEmpty { return confirmDelete = it.id }
    let group = typed?.trimmingCharacters(in: .whitespaces)
    let newText = text != it.text ? text : nil
    let newGroup = group != nil && group != it.group ? group : nil
    if newText != nil || newGroup != nil { apply(.edit(id: it.id, text: newText, group: newGroup)) }
  }

  func submitNotes(_ it: TodoItem, notes raw: String) {
    let notes = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    editing = nil
    if !notes.isEmpty { openNotes.insert(it.id) }
    if notes != it.notes { apply(.edit(id: it.id, notes: notes)) }
  }

  func submitDay(_ it: TodoItem, day: String) {
    editing = nil
    if day != it.day { apply(.edit(id: it.id, day: day)) }
  }

  // ---- the groups

  /** Projects still open, by name: offered as groups, so a to-do can be filed under one (the project then counts it). */
  var projectNames: [String] { projectList.filter { !$0.status.closed }.map { $0.name } }
  /** group names used lately that are not a project's */
  var otherGroups: [String] {
    let taken = Set(projectNames.map { $0.lowercased() })
    return shown.knownGroups.filter { !taken.contains($0.lowercased()) }
  }

  func submitGroupName(_ from: String, to raw: String) {
    editing = nil
    attempt { try todos.renameGroup(from, to: raw) }
    refresh()
  }

  func orderGroups(_ names: [String]) {
    if names == shown.groups.map({ $0.name }) { return }
    attempt { try todos.orderGroups(names) }
    refresh()
  }

  /** An item dropped into `ids`, the list it now belongs to (see `Todos.moveItem`). */
  func moveItem(_ id: Int64, toGroup group: String?, ids: [Int64]) {
    attempt {
      // groups never placed by hand follow their first item, so moving an item could drag its group along:
      // write the order on screen down first, and the groups stay where they are
      try todos.orderGroups(shown.groups.map { $0.name })
      try todos.moveItem(id, toGroup: group, order: ids)
    }
    refresh()
  }

  /** whether an item is on screen: with "hide done" on, a finished one only while a sub-item of it is open */
  func visible(_ it: TodoItem) -> Bool { !hideDone || !it.done || it.children.contains(where: visible) }

  /** One place up (-1) or down (1) among the groups on screen. */
  func moveGroup(_ name: String, by step: Int) {
    var names = shown.groups.map { $0.name }
    guard let i = names.firstIndex(of: name), names.indices.contains(i + step) else { return }
    names.swapAt(i, i + step)
    orderGroups(names)
  }

  // ---- history

  func openHistory() {
    attempt { history = try todos.history() }
    showHistory = true
  }

  func moreHistory() {
    guard let last = history.days.last?.date else { return }
    attempt {
      let next = try todos.history(before: last)
      history = TodoHistory(days: history.days + next.days, more: next.more)
    }
  }

  // ---- settings

  func setLanguage(_ code: String) {
    language = code
    if code.isEmpty { UserDefaults.standard.removeObject(forKey: Keys.language) } else { UserDefaults.standard.set(code, forKey: Keys.language) }
    applyLanguage()
    refresh()
  }

  func setDayStart(_ hour: Int) {
    dayStartHour = hour
    todos.dayStartHour = hour
    UserDefaults.standard.set(hour, forKey: Keys.dayStart)
    refresh()
  }
}
