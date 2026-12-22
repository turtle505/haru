// The projects tab: every project under its status, with a line saying what it is.
import SwiftUI
import HaruCore

func statusLabel(_ s: ProjectStatus) -> String {
  switch s {
  case .active: return L("진행 중", "Active")
  case .review: return L("검토 중", "Review")
  case .planned: return L("예정", "Planned")
  case .hold: return L("보류", "On Hold")
  case .completed: return L("완료", "Completed")
  case .dropped: return L("중단", "Dropped")
  }
}

func statusIcon(_ s: ProjectStatus) -> String {
  switch s {
  case .active: return "play.circle.fill"
  case .review: return "eye.circle.fill"
  case .planned: return "circle.dashed"
  case .hold: return "pause.circle.fill"
  case .completed: return "checkmark.circle.fill"
  case .dropped: return "xmark.circle.fill"
  }
}

func statusColor(_ s: ProjectStatus) -> Color {
  switch s {
  case .active: return Color(red: 0.20, green: 0.66, blue: 0.36)
  case .review: return Color(red: 0.56, green: 0.42, blue: 0.86)
  case .planned: return .secondary
  case .hold: return Color(red: 0.92, green: 0.60, blue: 0.16)
  case .completed: return .accentColor
  case .dropped: return .secondary
  }
}

/** A kind's colour: its place among the kinds in use, so each keeps its colour as others are added after it. */
private let kindColors: [Color] = [
  Color(red: 0.20, green: 0.52, blue: 0.90), Color(red: 0.86, green: 0.36, blue: 0.56), Color(red: 0.16, green: 0.64, blue: 0.62),
  Color(red: 0.80, green: 0.52, blue: 0.14), Color(red: 0.50, green: 0.46, blue: 0.86), Color(red: 0.46, green: 0.60, blue: 0.24),
]
func kindColor(_ kind: String, among kinds: [String]) -> Color {
  kindColors[(kinds.firstIndex { $0.lowercased() == kind.lowercased() } ?? 0) % kindColors.count]
}

struct KindChip: View {
  let kind: String
  let kinds: [String]
  var body: some View {
    let c = kindColor(kind, among: kinds)
    Text(kind)
      .font(fs(.caption2).weight(.medium))
      .foregroundStyle(c)
      .padding(.horizontal, 5)
      .padding(.vertical, 1)
      .background(Capsule().fill(c.opacity(0.16)))
      .fixedSize()
  }
}

struct ProjectsView: View {
  @ObservedObject var m: Model

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if m.projectEditing == .add {
          ProjectEditor(known: m.projectKinds, save: { name, summary, kind in m.submitProject(nil, name: name, summary: summary, kind: kind) }, cancel: { m.projectEditing = nil })
        }
        ForEach(ProjectStatus.allCases, id: \.self) { s in
          let rows = m.projectList.filter { $0.status == s }
          if !rows.isEmpty { section(s, rows) }
        }
        if m.projectList.isEmpty && m.projectEditing != .add {
          Text(L("프로젝트가 없습니다. ＋ 로 적어 보세요.", "No projects yet. Add one with ＋.")).font(fs(.callout)).foregroundStyle(.secondary)
        }
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .coordinateSpace(name: listSpace)
      .onPreferenceChange(FramesKey.self) { m.frames = $0 }
      .overlay(alignment: .topLeading) {
        if let y = m.dropY {
          Capsule().fill(Color.accentColor).frame(height: 2).padding(.horizontal, 10).offset(y: y - 1).allowsHitTesting(false)
        }
      }
      .onDrop(of: [.plainText], delegate: ListDrop(m: m))
    }
  }

  private func section(_ s: ProjectStatus, _ rows: [Project]) -> some View {
    let folded = m.foldedStatuses.contains(s)
    return VStack(alignment: .leading, spacing: projectSpacing) {
      Button {
        if folded { m.foldedStatuses.remove(s) } else { m.foldedStatuses.insert(s) }
      } label: {
        HStack(spacing: 5) {
          Image(systemName: statusIcon(s)).foregroundStyle(statusColor(s))
          Text(statusLabel(s)).font(fs(.subheadline).weight(.semibold))
          Text("\(rows.count)").font(fs(.caption).monospacedDigit()).foregroundStyle(.secondary)
          Image(systemName: folded ? "chevron.right" : "chevron.down").font(fs(.caption2)).foregroundStyle(.tertiary)
          Spacer()
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .help(folded ? L("펴기", "Show") : L("접기", "Hide"))
      if !folded {
        ForEach(rows) { p in ProjectRow(m: m, p: p).frame(as: .project(p.id)) }
      }
    }
  }
}

/** the space between two projects of a section */
let projectSpacing: CGFloat = 8

private struct ProjectRow: View {
  @ObservedObject var m: Model
  let p: Project
  @State private var hover = false

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      if m.projectEditing == .edit(p.id) {
        ProjectEditor(name: p.name, summary: p.summary, kind: p.kind, known: m.projectKinds, save: { name, summary, kind in m.submitProject(p, name: name, summary: summary, kind: kind) }, cancel: { m.projectEditing = nil })
      } else {
        line
      }
      if m.projectConfirmDelete == p.id { deleteConfirm }
      if m.projectEditing == .notes(p.id) {
        NotesEditor(text: p.notes, save: { m.submitProjectNotes(p, notes: $0) }, cancel: { m.projectEditing = nil })
          .padding(.leading, sz(22))
      } else if m.openProjectNotes.contains(p.id) && !p.notes.isEmpty {
        Text(inline(p.notes))
          .font(fs(.callout))
          .foregroundStyle(.secondary)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.leading, sz(22))
      }
    }
  }

  private var line: some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      // the status: click to pick another
      Menu { statusChoices } label: {
        Image(systemName: statusIcon(p.status)).foregroundStyle(statusColor(p.status)).frame(width: sz(16))
      }
      .menuStyle(.button)
      .buttonStyle(.plain)
      .menuIndicator(.hidden)
      .fixedSize()
      .help(L("상태 바꾸기: \(statusLabel(p.status))", "Change the status: \(statusLabel(p.status))"))
      VStack(alignment: .leading, spacing: 2) {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(p.name)
            .fontWeight(.semibold)
            .foregroundStyle(p.status.closed ? Color.secondary : Color.primary)
            .fixedSize(horizontal: false, vertical: true)
          if !p.kind.isEmpty { KindChip(kind: p.kind, kinds: m.projectKinds).opacity(p.status.closed ? 0.6 : 1) }
          if p.openTodos > 0 {
            Text(L("남은 할 일 \(p.openTodos)", "\(p.openTodos) to do"))
              .font(fs(.caption2).monospacedDigit())
              .foregroundStyle(.secondary)
              .padding(.horizontal, 5)
              .padding(.vertical, 1)
              .background(Capsule().fill(Color.secondary.opacity(0.14)))
              .help(L("같은 이름의 묶음에 남아 있는 할 일", "To-dos still open in the group of the same name"))
          }
          if !p.notes.isEmpty {
            Button {
              if m.openProjectNotes.contains(p.id) { m.openProjectNotes.remove(p.id) } else { m.openProjectNotes.insert(p.id) }
            } label: {
              Image(systemName: m.openProjectNotes.contains(p.id) ? "note.text" : "note").font(fs(.caption))
            }
            .buttonStyle(.borderless)
            .help(L("메모 보기/접기", "Show or hide the notes"))
          }
        }
        if !p.summary.isEmpty {
          Text(inline(p.summary)).font(fs(.callout)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
      .onTapGesture(count: 2) { m.projectEditing = .edit(p.id) }
      .help(L("더블클릭해서 수정", "Double-click to edit"))
      Spacer(minLength: 4)
      Menu { actions } label: { Image(systemName: "ellipsis").frame(width: 16, height: 14) }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .opacity(hover ? 1 : 0.25)
    }
    .contentShape(Rectangle())
    .padding(.vertical, 2)
    .onHover { hover = $0 }
    .contextMenu { actions }
    .onDrag {
      m.dragging = .project(p.id)
      return NSItemProvider(object: p.name as NSString)
    }
  }

  @ViewBuilder private var statusChoices: some View {
    ForEach(ProjectStatus.allCases, id: \.self) { s in
      Button { m.setStatus(p, s) } label: {
        Label(statusLabel(s), systemImage: s == p.status ? "checkmark" : statusIcon(s))
      }
    }
  }

  @ViewBuilder private var actions: some View {
    Button(L("수정", "Edit")) { m.projectEditing = .edit(p.id) }
    Button(p.notes.isEmpty ? L("메모 쓰기", "Add notes") : L("메모 고치기", "Edit notes")) { m.projectEditing = .notes(p.id) }
    Menu(L("상태", "Status")) { statusChoices }
    if !m.projectKinds.isEmpty {
      Menu(L("종류", "Kind")) {
        ForEach(m.projectKinds, id: \.self) { k in
          Button { m.setKind(p, k) } label: {
            if k.lowercased() == p.kind.lowercased() { Label(k, systemImage: "checkmark") } else { Text(k) }
          }
        }
        Divider()
        Button(L("종류 없음", "No kind")) { m.setKind(p, "") }
      }
    }
    Divider()
    Button(L("삭제", "Delete"), role: .destructive) { m.projectConfirmDelete = p.id }
  }

  private var deleteConfirm: some View {
    HStack(spacing: 6) {
      Text(L("프로젝트를 삭제할까요? 할 일은 그대로 남습니다.", "Delete the project? Its to-dos stay."))
        .font(fs(.caption))
        .foregroundStyle(.red)
        .fixedSize(horizontal: false, vertical: true)
      Spacer()
      Button(L("삭제", "Delete"), role: .destructive) { m.deleteProject(p) }
      Button(L("취소", "Cancel")) { m.projectConfirmDelete = nil }
    }
    .controlSize(.small)
    .padding(.leading, sz(22))
  }
}

/** A project's name, the line saying what it is, and its kind (typed, or picked from the ones in use). */
struct ProjectEditor: View {
  @State var name: String
  @State var summary: String
  @State var kind: String
  let known: [String]
  let save: (String, String, String) -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool

  init(name: String = "", summary: String = "", kind: String = "", known: [String] = [], save: @escaping (String, String, String) -> Void, cancel: @escaping () -> Void) {
    _name = State(initialValue: name)
    _summary = State(initialValue: summary)
    _kind = State(initialValue: kind)
    self.known = known
    self.save = save
    self.cancel = cancel
  }

  private func submit() { save(name, summary, kind) }

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      TextField(L("프로젝트 이름", "Project name"), text: $name)
        .textFieldStyle(.roundedBorder)
        .focused($focused)
        .onSubmit(submit)
      TextField(L("한 줄 설명 (선택)", "What it is, in a line (optional)"), text: $summary)
        .textFieldStyle(.roundedBorder)
        .onSubmit(submit)
      HStack(spacing: 6) {
        TextField(L("종류 (선택)", "Kind (optional)"), text: $kind)
          .textFieldStyle(.roundedBorder)
          .frame(maxWidth: sz(150))
          .onSubmit(submit)
        if !known.isEmpty {
          Menu {
            ForEach(known, id: \.self) { k in Button(k) { kind = k } }
          } label: {
            Image(systemName: "chevron.down")
          }
          .menuStyle(.borderlessButton)
          .menuIndicator(.hidden)
          .fixedSize()
          .help(L("쓰고 있는 종류", "Kinds in use"))
        }
        Spacer()
        SaveCancel(save: submit, cancel: cancel)
      }
    }
    .onAppear { focused = true }
  }
}
