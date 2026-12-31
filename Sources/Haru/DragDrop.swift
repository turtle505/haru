// Dragging a to-do or a group heading to a new place. One drop target covers the whole list: from where the
// pointer is it works out the gap the thing would go into, shows a line there, and on release moves it there.
import SwiftUI
import HaruCore

/** what is being dragged, and what a frame on screen belongs to */
enum Piece: Hashable {
  case group(String)
  case item(Int64)
  case project(Int64)
}

/** Where each group and each item is drawn, in the list's own coordinates. */
struct FramesKey: PreferenceKey {
  static var defaultValue: [Piece: CGRect] = [:]
  static func reduce(value: inout [Piece: CGRect], nextValue: () -> [Piece: CGRect]) {
    value.merge(nextValue()) { _, new in new }
  }
}

extension View {
  /** Reports this view's frame under `piece`. */
  func frame(as piece: Piece) -> some View {
    background(GeometryReader { geo in
      Color.clear.preference(key: FramesKey.self, value: [piece: geo.frame(in: .named(listSpace))])
    })
  }
}

let listSpace = "haru-list"

/** A drop worked out: where the line goes, whether releasing there changes anything, and what it does. */
struct DropPlan {
  let lineY: CGFloat
  /** false where the thing already is: no line is drawn there, so a line always means "it goes here" */
  let moves: Bool
  let run: () -> Void
}

/** The line that shows where the thing being dragged would land, in the panel or in the window. */
struct DropLine: Equatable {
  let inWindow: Bool
  let y: CGFloat
  /** a group's: heavier and wider than an item's, since it stands for the whole group */
  let strong: Bool
}

struct DropLineView: View {
  @ObservedObject var m: Model
  let inWindow: Bool
  var body: some View {
    if let l = m.dropLine, l.inWindow == inWindow {
      Capsule().fill(accent).frame(height: l.strong ? 3 : 2).padding(.horizontal, l.strong ? 4 : 10).offset(y: l.y - (l.strong ? 1.5 : 1)).allowsHitTesting(false)
    }
  }
}

/**
 * Where a list really is on screen. It is a view of AppKit's put at the list's top left corner, so the pointer's
 * height in the list can be read from AppKit (the pointer and this view, both in the window's coordinates)
 * however far the list is scrolled, and the scroll view around the list can be found to scroll it.
 */
final class ListAnchor {
  weak var view: NSView?

  /** the pointer's height in the list's own coordinates (0 at its top, growing downwards) */
  func pointerY() -> CGFloat? {
    guard let v = view, let w = v.window else { return nil }
    return v.convert(NSPoint.zero, to: nil).y - w.convertPoint(fromScreen: NSEvent.mouseLocation).y
  }

  /** With the pointer near the top or the bottom of what is in view, moves the list a little that way. */
  func scrollNearEdge() {
    guard let v = view, let w = v.window, let sv = v.enclosingScrollView, let doc = sv.documentView else { return }
    let clip = sv.contentView
    // from the top of what is in view down to the pointer
    let p = sv.convert(w.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
    let fromTop = sv.isFlipped ? p.y : sv.bounds.height - p.y
    let edge: CGFloat = 26
    let down = fromTop > sv.bounds.height - edge
    guard down || fromTop < edge else { return }
    let most = max(0, doc.frame.height - clip.bounds.height)
    var o = clip.bounds.origin
    o.y = min(max(o.y + (down == doc.isFlipped ? 9 : -9), 0), most)
    if o.y == clip.bounds.origin.y { return }
    clip.setBoundsOrigin(o)
    sv.reflectScrolledClipView(clip)
  }
}

struct ListAnchorView: NSViewRepresentable {
  let anchor: ListAnchor
  func makeNSView(context: Context) -> NSView {
    let v = NSView()
    anchor.view = v
    return v
  }
  func updateNSView(_ v: NSView, context: Context) { anchor.view = v }
}

extension View {
  /**
   * Makes the list inside `self` (a scroll view) the place its pieces are dropped: one target for all of it, the
   * empty part under the last row too, and while nothing is being dragged it clears what a drag given up left.
   */
  func dropsList(_ m: Model, inWindow: Bool, anchor: ListAnchor) -> some View {
    onDrop(of: [.plainText], delegate: ListDrop(m: m, inWindow: inWindow, anchor: anchor))
      .onContinuousHover { _ in if (m.dragging != nil || m.dragShown != nil) && NSEvent.pressedMouseButtons == 0 { m.endDrag() } }
  }

  /** What the list itself (the content of the scroll view) carries for dragging: its frames, its anchor, the line. */
  func listSurface(_ m: Model, inWindow: Bool, anchor: ListAnchor) -> some View {
    coordinateSpace(name: listSpace)
      .onPreferenceChange(FramesKey.self) { m.frames[inWindow] = $0 }
      .background(alignment: .topLeading) { ListAnchorView(anchor: anchor).frame(width: 0, height: 0) }
      .overlay(alignment: .topLeading) { DropLineView(m: m, inWindow: inWindow) }
  }
}

/** What follows the pointer while a group or a project is dragged: its name and how much comes with it. */
func dragChip(_ name: String, _ detail: String) -> some View {
  HStack(spacing: 6) {
    Text(name).font(fs(.body).weight(.bold))
    if !detail.isEmpty { Text(detail).font(fs(.caption)).foregroundStyle(.secondary) }
  }
  .padding(.horizontal, 10)
  .padding(.vertical, 5)
  .background(RoundedRectangle(cornerRadius: 6).fill(Color(nsColor: .windowBackgroundColor)))
  .overlay(RoundedRectangle(cornerRadius: 6).stroke(accent.opacity(0.6), lineWidth: 1))
}

/**
 * The gap among `rows` (top to bottom, the dragged one left out) that `y` falls into: the number of rows whose
 * middle is above it. The line is drawn halfway into the space before that row, or after the last one.
 */
func gap(at y: CGFloat, rows: [CGRect], spacing: CGFloat, emptyAt: CGFloat) -> (index: Int, lineY: CGFloat) {
  let k = rows.filter { $0.midY < y }.count
  if rows.isEmpty { return (0, emptyAt) }
  return (k, k < rows.count ? rows[k].minY - spacing / 2 : rows[rows.count - 1].maxY + spacing / 2)
}

extension Model {
  /** `inWindow` says whose layout to go by: the panel and the window draw the same list at different widths. */
  func plan(at y: CGFloat, inWindow: Bool) -> DropPlan? {
    guard let dragging, let frames = frames[inWindow] else { return nil }
    let groups = shown.groups
    switch dragging {
    case .project(let id):
      // a project moves among the ones of its own status
      guard let p = projectList.first(where: { $0.id == id }), let own = frames[.project(id)] else { return nil }
      let others = projectList.filter { $0.status == p.status && $0.id != id }
      let rows = others.compactMap { frames[.project($0.id)] }
      guard rows.count == others.count else { return nil }
      let g = gap(at: y, rows: rows, spacing: projectSpacing, emptyAt: own.minY)
      var ids = others.map { $0.id }
      ids.insert(id, at: g.index)
      let now = projectList.filter { $0.status == p.status }.map { $0.id }
      return DropPlan(lineY: g.lineY, moves: ids != now) { [weak self] in self?.orderProjects(ids) }

    case .group(let name):
      let others = groups.map { $0.name }.filter { $0 != name }
      let rows = others.compactMap { frames[.group($0)] }
      guard rows.count == others.count, !rows.isEmpty else { return nil }
      let g = gap(at: y, rows: rows, spacing: 14, emptyAt: 0)
      var names = others
      names.insert(name, at: g.index)
      return DropPlan(lineY: g.lineY, moves: names != groups.map { $0.name }) { [weak self] in self?.orderGroups(names) }

    case .item(let id):
      guard let it = shown.all.first(where: { $0.id == id }) else { return nil }
      if let parent = it.parentId {
        // a sub-item moves among its siblings only
        guard let p = shown.all.first(where: { $0.id == parent }) else { return nil }
        let others = p.children.filter { visible($0) && $0.id != id }
        let rows = others.compactMap { frames[.item($0.id)] }
        guard rows.count == others.count, let own = frames[.item(id)] else { return nil }
        let g = gap(at: y, rows: rows, spacing: 6, emptyAt: own.minY)
        var ids = others.map { $0.id }
        ids.insert(id, at: g.index)
        let now = p.children.filter { visible($0) }.map { $0.id }
        return DropPlan(lineY: g.lineY, moves: ids != now) { [weak self] in self?.moveItem(id, toGroup: nil, ids: ids) }
      }
      // a top-level item goes into the group the pointer is over (the nearest one, between groups)
      let placed = groups.compactMap { g in frames[.group(g.name)].map { (g, $0) } }
      guard let (group, frame) = placed.min(by: { distance(y, $0.1) < distance(y, $1.1) }) else { return nil }
      let others = group.items.filter { visible($0) && $0.id != id }
      let rows = others.compactMap { frames[.item($0.id)] }
      guard rows.count == others.count else { return nil }
      let g = gap(at: y, rows: rows, spacing: 6, emptyAt: frame.maxY)
      var ids = others.map { $0.id }
      ids.insert(id, at: g.index)
      let now = group.items.filter { visible($0) }.map { $0.id }
      return DropPlan(lineY: g.lineY, moves: ids != now) { [weak self] in self?.moveItem(id, toGroup: group.name, ids: ids) }
    }
  }
}

private func distance(_ y: CGFloat, _ r: CGRect) -> CGFloat { y < r.minY ? r.minY - y : y > r.maxY ? y - r.maxY : 0 }

struct ListDrop: DropDelegate {
  let m: Model
  let inWindow: Bool
  let anchor: ListAnchor

  func validateDrop(info: DropInfo) -> Bool { m.dragging != nil }

  func dropEntered(info: DropInfo) { update(info) }

  func dropUpdated(info: DropInfo) -> DropProposal? {
    update(info)
    return DropProposal(operation: .move)
  }

  private func update(_ info: DropInfo) {
    anchor.scrollNearEdge()
    if m.dragShown != m.dragging { m.dragShown = m.dragging }
    var strong = false
    if case .group = m.dragging { strong = true }
    let plan = m.plan(at: anchor.pointerY() ?? info.location.y, inWindow: inWindow)
    let line = plan.flatMap { $0.moves ? DropLine(inWindow: inWindow, y: $0.lineY, strong: strong) : nil }
    if m.dropLine != line { m.dropLine = line }
  }

  func dropExited(info: DropInfo) {
    m.dropLine = nil
    m.dragShown = nil
  }

  func performDrop(info: DropInfo) -> Bool {
    let plan = m.plan(at: anchor.pointerY() ?? info.location.y, inWindow: inWindow)
    m.endDrag()
    if plan?.moves == true { plan?.run() }
    return plan != nil
  }
}
