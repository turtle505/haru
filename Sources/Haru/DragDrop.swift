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

/** A drop worked out: where the line goes, and what releasing there does. */
struct DropPlan {
  let lineY: CGFloat
  let run: () -> Void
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
  func plan(at y: CGFloat) -> DropPlan? {
    guard let dragging else { return nil }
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
      return DropPlan(lineY: g.lineY) { [weak self] in self?.orderProjects(ids) }

    case .group(let name):
      let others = groups.map { $0.name }.filter { $0 != name }
      let rows = others.compactMap { frames[.group($0)] }
      guard rows.count == others.count, !rows.isEmpty else { return nil }
      let g = gap(at: y, rows: rows, spacing: 14, emptyAt: 0)
      var names = others
      names.insert(name, at: g.index)
      return DropPlan(lineY: g.lineY) { [weak self] in self?.orderGroups(names) }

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
        return DropPlan(lineY: g.lineY) { [weak self] in self?.moveItem(id, toGroup: nil, ids: ids) }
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
      return DropPlan(lineY: g.lineY) { [weak self] in self?.moveItem(id, toGroup: group.name, ids: ids) }
    }
  }
}

private func distance(_ y: CGFloat, _ r: CGRect) -> CGFloat { y < r.minY ? r.minY - y : y > r.maxY ? y - r.maxY : 0 }

struct ListDrop: DropDelegate {
  let m: Model

  func validateDrop(info: DropInfo) -> Bool { m.dragging != nil }

  func dropUpdated(info: DropInfo) -> DropProposal? {
    let y = m.plan(at: info.location.y)?.lineY
    if m.dropY != y { m.dropY = y }
    return DropProposal(operation: .move)
  }

  func dropExited(info: DropInfo) { m.dropY = nil }

  func performDrop(info: DropInfo) -> Bool {
    let plan = m.plan(at: info.location.y)
    m.dropY = nil
    m.dragging = nil
    plan?.run()
    return plan != nil
  }
}
