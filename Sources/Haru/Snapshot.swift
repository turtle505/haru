import AppKit
import SwiftUI
import HaruCore

/** The panel as a PNG, drawn in a window that is never put on screen. */
func snapshot(to file: String, history: Bool, drop: String? = nil) throws {
  _ = NSApplication.shared
  if ProcessInfo.processInfo.environment["HARU_DARK"] != nil { NSApp.appearance = NSAppearance(named: .darkAqua) }
  applyLanguage()
  let model = try Model(todos: Todos(store: Store(path: databasePath()), dayStartHour: 4))
  if history { model.openHistory() }
  if CommandLine.arguments.contains("renaming"), let g = model.real.groups.first(where: { !$0.name.isEmpty }) { model.editing = .group(g.name) }
  LineEditor.picksOpen = CommandLine.arguments.contains("picks")
  if CommandLine.arguments.contains("calendar") { model.calOpen = true }
  if let d = CommandLine.arguments.first(where: { $0.hasPrefix("day=") }) { model.pick(String(d.dropFirst(4))) }
  if CommandLine.arguments.contains("newtodo") { model.editing = .add(group: nil, parent: nil) }
  if CommandLine.arguments.contains("projects") {
    model.tab = .projects
    if let id = model.projectList.first(where: { !$0.notes.isEmpty })?.id { model.openProjectNotes.insert(id) }
    if CommandLine.arguments.contains("unfold") { model.foldedStatuses = [] }
    if CommandLine.arguments.contains("adding") { model.projectEditing = .add }
    if CommandLine.arguments.contains("progress"), let id = model.projectList.dropFirst().first?.id { model.projectEditing = .progress(id) }
    if CommandLine.arguments.contains("open") { model.openProjects = Set(model.projectList.dropFirst().map { $0.id }) }
    for name in CommandLine.arguments.filter({ $0.hasPrefix("open=") }).map({ String($0.dropFirst(5)) }) {
      if let id = model.projectList.first(where: { $0.name == name })?.id { model.openProjects.insert(id) }
    }
    if CommandLine.arguments.contains("addevent"), let id = model.projectList.first?.id { model.projectEditing = .event(project: id, event: nil) }
    if CommandLine.arguments.contains("editing"), let id = model.projectList.first?.id { model.projectEditing = .edit(id) }
  }
  if let id = model.real.all.first(where: { !$0.notes.isEmpty })?.id { model.openNotes.insert(id) }
  if let s = ProcessInfo.processInfo.environment["HARU_SCALE"].flatMap(Double.init) { model.textScale = s }
  // `window` draws the ordinary window (which also shows the dates), `width=<n>` that wide
  let asWindow = CommandLine.arguments.contains("window")
  let wide = CommandLine.arguments.first { $0.hasPrefix("width=") }.flatMap { Double($0.dropFirst(6)) }
  if CommandLine.arguments.contains("adddate") { model.dateEditing = .add }
  if CommandLine.arguments.contains("alldates") { model.allDatesOpen = true }
  model.openDateNotes = Set(model.upcomingDates.filter { !$0.notes.isEmpty }.map { $0.id })
  if CommandLine.arguments.contains("editdate"), let id = model.upcomingDates.first?.id { model.dateEditing = .edit(id) }
  if CommandLine.arguments.contains("pastdates") { model.pastDatesOpen = true }
  let size = asWindow ? NSSize(width: wide ?? 440, height: 680) : NSSize(width: (420 * min(model.textScale, 1.3)).rounded(), height: (620 * min(model.textScale, 1.25)).rounded())
  let view = asWindow ? NSHostingView(rootView: AnyView(PanelView(m: model, inWindow: true).frame(width: size.width, height: size.height))) : NSHostingView(rootView: AnyView(PopoverPanel(m: model)))
  let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
  window.contentView = view
  func draw(_ path: String) throws {
    view.layoutSubtreeIfNeeded()
    RunLoop.main.run(until: Date().addingTimeInterval(0.5))
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
    view.cacheDisplay(in: view.bounds, to: rep)
    try rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
  }
  try draw(file)
  guard let drop, let at = drop.lastIndex(of: "@"), let y = Double(drop[drop.index(after: at)...]) else { return }
  // act out a drag: what the drop target would do with the pointer at this height
  let text = String(drop[..<at])
  model.dragging = model.tab == .projects
    ? model.projectList.first { $0.name == text }.map { .project($0.id) }
    : model.shown.all.first { $0.text == text }.map { .item($0.id) } ?? .group(text)
  guard let plan = model.plan(at: y, inWindow: asWindow) else { return print("no place to drop at \(y)") }
  print(plan.moves ? "line at \(plan.lineY)" : "stays where it is")
  var strong = false
  if case .group = model.dragging { strong = true }
  model.dragShown = model.dragging
  model.dropLine = plan.moves ? DropLine(inWindow: asWindow, y: plan.lineY, strong: strong) : nil
  try draw(file)
  model.endDrag()
  if plan.moves { plan.run() }
  try draw(file.replacingOccurrences(of: ".png", with: ".after.png"))
}
