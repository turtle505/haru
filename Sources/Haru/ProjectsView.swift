// The projects tab: every project under its status, with a line saying what it is.
import SwiftUI
import HaruCore

func statusLabel(_ s: ProjectStatus) -> String {
  switch s {
  case .active: return L("진행 중", "Active")
  case .writing: return L("논문 작업 중", "Writing")
  case .review: return L("심사 중", "Review")
  case .waiting: return L("대기 중", "Waiting")
  case .planned: return L("예정", "Planned")
  case .hold: return L("보류", "On Hold")
  case .completed: return L("완료", "Completed")
  case .dropped: return L("중단", "Dropped")
  }
}

func statusIcon(_ s: ProjectStatus) -> String {
  switch s {
  case .active: return "play.circle.fill"
  case .writing: return "pencil.circle.fill"
  case .review: return "eye.circle.fill"
  case .waiting: return "hourglass.circle.fill"
  case .planned: return "circle.dashed"
  case .hold: return "pause.circle.fill"
  case .completed: return "checkmark.circle.fill"
  case .dropped: return "xmark.circle.fill"
  }
}

func statusColor(_ s: ProjectStatus) -> Color {
  switch s {
  case .active: return Color(red: 0.20, green: 0.66, blue: 0.36)
  case .writing: return Color(red: 0.56, green: 0.42, blue: 0.86)
  case .review: return Color(red: 0.16, green: 0.60, blue: 0.66)
  case .waiting: return Color(red: 0.44, green: 0.53, blue: 0.64)
  case .planned: return .secondary
  case .hold: return Color(red: 0.92, green: 0.60, blue: 0.16)
  case .completed: return .accentColor
  case .dropped: return .secondary
  }
}

/** The palette of the tags; `Projects.tagColors()` says which of these each kind and track has. */
private let kindColors: [Color] = [
  // calm, greyed colours only, and no pink
  // (blue, ochre, teal, violet, sage, brown: neighbours in the list are far apart, since the first tags are the ones seen most)
  Color(red: 0.27, green: 0.47, blue: 0.72), Color(red: 0.72, green: 0.54, blue: 0.22), Color(red: 0.20, green: 0.56, blue: 0.55),
  Color(red: 0.47, green: 0.45, blue: 0.72), Color(red: 0.45, green: 0.57, blue: 0.30), Color(red: 0.60, green: 0.45, blue: 0.35),
]

/** Each tag's place in the palette, read again with the projects (see `Model.refresh`). */
var tagColorIndex: [String: Int] = [:]

/** A kind is a filled round tag; a track (`outlined`) a box with only its edge drawn, so the two read apart. */
struct KindChip: View {
  let kind: String
  var outlined = false
  var body: some View {
    let i = tagColorIndex[(outlined ? "track:" : "kind:") + kind.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] ?? 0
    // tracks take the colours from the other end, so the first track is not the first kind's colour
    let c = kindColors[(outlined ? kindColors.count - 1 - i : i) % kindColors.count]
    Text(kind)
      .font(fs(.caption2).weight(.medium))
      .foregroundStyle(c)
      .padding(.horizontal, 5)
      .padding(.vertical, 1)
      .background { if outlined { RoundedRectangle(cornerRadius: 4).strokeBorder(c.opacity(0.75), lineWidth: 1) } else { Capsule().fill(c.opacity(0.16)) } }
      .fixedSize()
  }
}

/** "3개월 21일", "1년 2개월", "12일": the time between two days, the way it is said. */
func spanText(_ from: String, _ to: String) -> String {
  let s = span(from, to)
  if s.years > 0 { return s.months > 0 ? L("\(s.years)년 \(s.months)개월", "\(s.years) yr \(s.months) mo") : L("\(s.years)년", "\(s.years) yr") }
  if s.months > 0 { return s.days > 0 ? L("\(s.months)개월 \(s.days)일", "\(s.months) mo \(s.days) d") : L("\(s.months)개월", "\(s.months) mo") }
  return L("\(s.days)일", s.days == 1 ? "1 day" : "\(s.days) days")
}

/**
 * What is said under a project about its dates: `elapsed` is how long it has run (or how long until it starts),
 * shown large, `detail` the days themselves. nil when it has no dates.
 */
func dateParts(_ p: Project, today: String) -> (elapsed: String?, detail: String)? {
  // a closed project always says the day it was closed, and how long it ran when its start is known
  if let end = p.endDay {
    let how = p.status == .dropped ? L("중단", "dropped") : L("완료", "completed")
    guard let start = p.startDay else { return (nil, L("\(end) \(how)", "\(how) \(end)")) }
    return (end > start ? spanText(start, end) : nil, L("\(start) ~ \(end) \(how)", "\(start) – \(end), \(how)"))
  }
  // no start given: nothing is said about dates
  guard let start = p.startDay else { return nil }
  if start > today { return (L("\(spanText(today, start)) 뒤", "in \(spanText(today, start))"), L("\(start) 시작 예정", "starts \(start)")) }
  if start == today { return (L("오늘 시작", "started today"), start) }
  return (L("\(spanText(start, today))째", spanText(start, today)), L("\(start) 시작", "since \(start)"))
}

/** What the project form hands back. */
struct ProjectDraft {
  var name = ""
  var summary = ""
  var kind = ""
  var track = ""
  /** nil = no start day */
  var startDay: String?
  /** the day it was closed; only read for a closed project, nil = as it is, or today */
  var endDay: String?
  /** how it is going, or what came of it */
  var progress = ""
  var status: ProjectStatus = .planned
}

struct ProjectsView: View {
  @ObservedObject var m: Model

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        if m.projectEditing == .add {
          ProjectEditor(today: m.real.today, kinds: m.projectKinds, tracks: m.projectTracks, save: { m.submitProject(nil, $0) }, cancel: { m.projectEditing = nil })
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
        ProjectEditor(ProjectDraft(name: p.name, summary: p.summary, kind: p.kind, track: p.track, startDay: p.startDay, endDay: p.endDay, progress: p.progress, status: p.status), isNew: false, today: m.real.today, kinds: m.projectKinds, tracks: m.projectTracks, save: { m.submitProject(p, $0) }, cancel: { m.projectEditing = nil })
      } else {
        line
      }
      if m.projectConfirmDelete == p.id { deleteConfirm }
      // how it is going and what was done for it are inside: in sight only once the project is opened
      let open = m.openProjects.contains(p.id) && m.projectEditing != .edit(p.id)
      if m.projectEditing == .progress(p.id) {
        NotesEditor(text: p.progress, placeholder: L("지금 어디까지 왔는지, 어떤 결과가 나왔는지", "Where it stands, what came of it"), save: { m.submitProjectProgress(p, progress: $0) }, cancel: { m.projectEditing = nil })
          .padding(.leading, sz(22))
      } else if open {
        progressBox
      }
      if open { eventsBox }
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

  /** The heading of one part of an opened project: a mark and a name, and a button at the far end. */
  private func partHead(_ title: String, icon: String, detail: String? = nil, button: String, help: String, action: @escaping () -> Void) -> some View {
    HStack(alignment: .firstTextBaseline, spacing: 6) {
      Label(title, systemImage: icon).labelStyle(.titleAndIcon).font(fs(.caption).weight(.medium).monospacedDigit()).foregroundStyle(.secondary).fixedSize()
      if let detail { Text(detail).font(fs(.caption2).monospacedDigit()).foregroundStyle(.tertiary).fixedSize() }
      Spacer(minLength: 0)
      Button(action: action) { Image(systemName: button).font(fs(.caption)) }.buttonStyle(.borderless).help(help)
    }
    .padding(.leading, sz(22))
    .padding(.top, 2)
  }

  /** How it is going, all of it, with the day it was written. A double click edits it. */
  @ViewBuilder private var progressBox: some View {
    partHead(p.status.closed ? L("결과", "Result") : L("진행 상황", "Progress"), icon: "chart.line.uptrend.xyaxis",
             detail: p.progressDay.map { L("\($0) 적음", "written \($0)") }, button: "pencil",
             help: p.progress.isEmpty ? L("진행 상황·결과 쓰기", "Write progress or results") : L("진행 상황·결과 고치기", "Edit progress or results")) { m.projectEditing = .progress(p.id) }
    if p.progress.isEmpty {
      Text(L("아직 적은 것이 없습니다.", "Nothing written yet.")).font(fs(.callout)).foregroundStyle(.tertiary).padding(.leading, sz(22) + sz(10) + 5)
    } else {
      Text(inline(p.progress))
        .font(fs(.callout))
        .foregroundStyle(p.status.closed ? Color.secondary : Color.primary.opacity(0.85))
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, sz(22) + sz(10) + 5)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { m.projectEditing = .progress(p.id) }
        .help(L("더블클릭해서 고치기", "Double-click to edit"))
    }
  }

  private func eventForm(_ e: ProjectEvent?) -> some View {
    EventEditor(e, today: m.real.today, kinds: m.projectEventKinds, save: { m.submitEvent(p, e, day: $0, kind: $1, text: $2) }, cancel: { m.projectEditing = nil })
      .padding(.leading, sz(22))
  }

  private func eventKind(_ kind: String) -> some View {
    Text(kind).font(fs(.caption2).weight(.medium)).foregroundStyle(.secondary).padding(.horizontal, 5).padding(.vertical, 1)
      .background(Capsule().fill(Color.secondary.opacity(0.14))).fixedSize()
  }

  /** What was done for it (talks, posters, lab meetings), the latest first. A double click on one edits it. */
  @ViewBuilder private var eventsBox: some View {
    partHead(L("활동 \(p.events.count)", p.events.count == 1 ? "1 activity" : "\(p.events.count) activities"), icon: "person.wave.2",
             button: "plus", help: L("활동 적기", "Add an activity")) { m.projectEditing = .event(project: p.id, event: nil) }
    if m.projectEditing == .event(project: p.id, event: nil) { eventForm(nil) }
    ForEach(p.events) { e in
      if m.projectEditing == .event(project: p.id, event: e.id) {
        eventForm(e)
      } else {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text(e.day).font(fs(.caption2).monospacedDigit()).foregroundStyle(.tertiary).fixedSize()
          if !e.kind.isEmpty { eventKind(e.kind) }
          Text(inline(e.text)).font(fs(.callout)).foregroundStyle(p.status.closed ? Color.secondary : Color.primary.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
          Spacer(minLength: 0)
        }
        .padding(.leading, sz(22) + sz(10) + 5)
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { m.projectEditing = .event(project: p.id, event: e.id) }
        .contextMenu {
          Button(L("수정", "Edit")) { m.projectEditing = .event(project: p.id, event: e.id) }
          Button(L("삭제", "Delete"), role: .destructive) { m.deleteEvent(e) }
        }
        .help(L("더블클릭해서 고치기 · 오른쪽 클릭해서 삭제", "Double-click to edit · right-click to delete"))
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
          if !p.track.isEmpty { KindChip(kind: p.track, outlined: true).opacity(p.status.closed ? 0.6 : 1) }
          if !p.kind.isEmpty { KindChip(kind: p.kind).opacity(p.status.closed ? 0.6 : 1) }
          if p.openTodos > 0 {
            Text(L("남은 할 일 \(p.openTodos)", "\(p.openTodos) to do"))
              .font(fs(.caption2).monospacedDigit())
              .foregroundStyle(.secondary)
              .padding(.horizontal, 5)
              .padding(.vertical, 1)
              .background(Capsule().fill(Color.secondary.opacity(0.14)))
              .help(L("같은 이름의 묶음에 남아 있는 할 일", "To-dos still open in the group of the same name"))
          }
          Image(systemName: m.openProjects.contains(p.id) ? "chevron.down" : "chevron.right").font(fs(.caption2)).foregroundStyle(.tertiary)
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
        if let d = dateParts(p, today: m.real.today) {
          HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let e = d.elapsed {
              // how long it has run is what one looks for: in the status's colour, with a clock
              Label(e, systemImage: "clock")
                .labelStyle(.titleAndIcon)
                .font(fs(.subheadline).weight(.semibold).monospacedDigit())
                .foregroundStyle(p.status == .planned || p.status == .dropped ? Color.secondary : statusColor(p.status))
            }
            Text(d.detail).font(fs(.caption).monospacedDigit()).foregroundStyle(.secondary)
          }
          .padding(.top, 1)
        }
      }
      .contentShape(Rectangle())
      .onTapGesture(count: 2) { m.projectEditing = .edit(p.id) }
      .onTapGesture { if m.openProjects.contains(p.id) { m.openProjects.remove(p.id) } else { m.openProjects.insert(p.id) } }
      .help(L("눌러서 진행 상황과 활동 보기 · 더블클릭해서 수정", "Click for its progress and activities · double-click to edit"))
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
    Button(p.progress.isEmpty ? L("진행 상황·결과 쓰기", "Write progress or results") : L("진행 상황·결과 고치기", "Edit progress or results")) {
      m.openProjects.insert(p.id)
      m.projectEditing = .progress(p.id)
    }
    Button(L("활동 적기 (발표·포스터·랩미팅…)", "Add an activity (talk, poster, lab meeting…)")) {
      m.openProjects.insert(p.id)
      m.projectEditing = .event(project: p.id, event: nil)
    }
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
    if !m.projectTracks.isEmpty {
      Menu(L("트랙", "Track")) {
        ForEach(m.projectTracks, id: \.self) { k in
          Button { m.setTrack(p, k) } label: {
            if k.lowercased() == p.track.lowercased() { Label(k, systemImage: "checkmark") } else { Text(k) }
          }
        }
        Divider()
        Button(L("트랙 없음", "No track")) { m.setTrack(p, "") }
      }
    }
    Divider()
    Button(L("삭제", "Delete"), role: .destructive) { m.projectConfirmDelete = p.id }
  }

  private var deleteConfirm: some View {
    HStack(spacing: 6) {
      Text(p.events.isEmpty ? L("프로젝트를 삭제할까요? 할 일은 그대로 남습니다.", "Delete the project? Its to-dos stay.")
           : L("프로젝트를 삭제할까요? 활동 기록 \(p.events.count)개도 함께 지워지고, 할 일은 그대로 남습니다.", "Delete the project? What was done for it (\(p.events.count)) goes with it; its to-dos stay."))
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

extension View {
  /** The grey words in an empty field, drawn here so they are grey whether or not the field has the keyboard. */
  func hint(_ text: String, show: Bool, font: Font) -> some View {
    background(alignment: .leading) {
      if show { Text(text).font(font).foregroundStyle(.tertiary).lineLimit(1).allowsHitTesting(false) }
    }
  }
}

/**
 * The project form, as a card: the name and the line saying what it is on top, then one labelled row each for the
 * status, the track, the kind, the start day and, for a closed project, the end day. Tracks and kinds already in use are offered as tags to click.
 */
struct ProjectEditor: View {
  @State var d: ProjectDraft
  @State var dated: Bool
  @State var date: Date
  @State var endDate: Date
  let isNew: Bool
  let kinds: [String]
  let tracks: [String]
  let save: (ProjectDraft) -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool

  init(_ draft: ProjectDraft = ProjectDraft(), isNew: Bool = true, today: String, kinds: [String] = [], tracks: [String] = [], save: @escaping (ProjectDraft) -> Void, cancel: @escaping () -> Void) {
    _d = State(initialValue: draft)
    _dated = State(initialValue: draft.startDay != nil)
    _date = State(initialValue: dateOf(draft.startDay ?? today))
    _endDate = State(initialValue: dateOf(draft.endDay ?? today))
    self.isNew = isNew
    self.kinds = kinds
    self.tracks = tracks
    self.save = save
    self.cancel = cancel
  }

  private func submit() {
    var out = d
    out.startDay = dated ? localDate(date) : nil
    out.endDay = d.status.closed ? localDate(endDate) : nil
    save(out)
  }

  /** One row of the card: a small label on the left, the control beside it. */
  private func row<C: View>(_ label: String, @ViewBuilder _ content: () -> C) -> some View {
    HStack(alignment: .center, spacing: 8) {
      Text(label).font(fs(.caption)).foregroundStyle(.secondary).frame(width: sz(44), alignment: .leading)
      content()
      Spacer(minLength: 0)
    }
    .frame(minHeight: sz(24))
  }

  private func box(_ placeholder: String, _ text: Binding<String>) -> some View {
    TextField("", text: text)
      .textFieldStyle(.plain)
      .font(fs(.callout))
      .hint(placeholder, show: text.wrappedValue.isEmpty, font: fs(.callout))
      .padding(.horizontal, 7)
      .padding(.vertical, 4)
      .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
      .frame(width: sz(120))
      .onSubmit(submit)
  }

  /** A tag typed in, with the ones in use beside it: a click on one puts it in (or takes it out again). */
  @ViewBuilder private func tagRow(_ label: String, _ placeholder: String, _ text: Binding<String>, _ known: [String], outlined: Bool) -> some View {
    row(label) {
      box(placeholder, text)
    }
    // all of them in sight, on as many lines as they take
    if !known.isEmpty {
      Flow(spacing: 5) {
        ForEach(known, id: \.self) { k in
          let on = k.lowercased() == text.wrappedValue.trimmingCharacters(in: .whitespaces).lowercased()
          Button { text.wrappedValue = on ? "" : k } label: {
            KindChip(kind: k, outlined: outlined).opacity(on || text.wrappedValue.isEmpty ? 1 : 0.45)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(.leading, sz(44) + 8)
      .padding(.bottom, 3)
    }
  }

  var body: some View {
    FormCard {
      VStack(alignment: .leading, spacing: 3) {
        TextField("", text: $d.name)
          .textFieldStyle(.plain)
          .font(fs(.headline))
          .hint(L("프로젝트 이름", "Project name"), show: d.name.isEmpty, font: fs(.headline))
          .focused($focused)
          .onSubmit(submit)
        TextField("", text: $d.summary)
          .textFieldStyle(.plain)
          .font(fs(.callout))
          .hint(L("무엇인지 한 줄로 (선택)", "What it is, in a line (optional)"), show: d.summary.isEmpty, font: fs(.callout))
          .onSubmit(submit)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 9)
      Divider()
      VStack(alignment: .leading, spacing: 5) {
        row(L("상태", "Status")) {
          Menu {
            ForEach(ProjectStatus.allCases, id: \.self) { s in
              Button { d.status = s } label: { Label(statusLabel(s), systemImage: statusIcon(s)) }
            }
          } label: {
            HStack(spacing: 4) {
              Image(systemName: statusIcon(d.status)).foregroundStyle(statusColor(d.status))
              Text(statusLabel(d.status)).font(fs(.callout))
              Image(systemName: "chevron.up.chevron.down").font(fs(.caption2)).foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
            .contentShape(Rectangle())
          }
          .menuStyle(.button)
          .buttonStyle(.plain)
          .menuIndicator(.hidden)
          .fixedSize()
        }
        tagRow(L("트랙", "Track"), L("예: Paper", "e.g. Paper"), $d.track, tracks, outlined: true)
        tagRow(L("종류", "Kind"), L("예: Method", "e.g. Method"), $d.kind, kinds, outlined: false)
        row(L("시작일", "Start")) {
          if dated {
            DatePicker("", selection: $date, displayedComponents: .date).labelsHidden().datePickerStyle(.field).environment(\.locale, dateFieldLocale()).fixedSize()
            Button { dated = false } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
              .buttonStyle(.plain)
              .help(L("시작일 지우기", "Take the start day away"))
          } else {
            Button { dated = true } label: {
              Label(L("날짜 정하기", "Set a day"), systemImage: "calendar")
                .font(fs(.callout))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
          }
        }
        // how it is going: as many lines as it takes (Return saves, Option-Return starts a new line)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(d.status.closed ? L("결과", "Result") : L("진행", "Progress")).font(fs(.caption)).foregroundStyle(.secondary).frame(width: sz(44), alignment: .leading)
          TextField("", text: $d.progress, axis: .vertical)
            .lineLimit(1...5)
            .textFieldStyle(.plain)
            .font(fs(.callout))
            .hint(L("어디까지 왔는지, 어떤 결과가 나왔는지 (선택)", "Where it stands, what came of it (optional)"), show: d.progress.isEmpty, font: fs(.callout))
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
            .onSubmit(submit)
        }
        .padding(.top, 1)
        // the day it ended, only for a project that is closed
        if d.status.closed {
          row(L("종료일", "End")) {
            DatePicker("", selection: $endDate, displayedComponents: .date).labelsHidden().datePickerStyle(.field).environment(\.locale, dateFieldLocale()).fixedSize()
          }
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      Divider()
      HStack(spacing: 8) {
        Text(L("↩ 저장 · ⌥↩ 줄 바꿈 · esc 취소", "↩ saves · ⌥↩ new line · esc cancels")).font(fs(.caption2)).foregroundStyle(.tertiary).lineLimit(1)
        Spacer()
        Button(L("취소", "Cancel"), action: cancel).keyboardShortcut(.cancelAction)
        Button(isNew ? L("추가", "Add") : L("저장", "Save"), action: submit).buttonStyle(.borderedProminent)
      }
      .controlSize(.small)
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
    }
    .onAppear { focused = true }
  }
}

/**
 * The form for something done for a project: what it was on top, then its kind (the kinds in use are offered as
 * tags to click) and the day it happened.
 */
struct EventEditor: View {
  @State var kind: String
  @State var text: String
  @State var date: Date
  let isNew: Bool
  let kinds: [String]
  let save: (_ day: String, _ kind: String, _ text: String) -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool

  init(_ e: ProjectEvent? = nil, today: String, kinds: [String] = [], save: @escaping (String, String, String) -> Void, cancel: @escaping () -> Void) {
    _kind = State(initialValue: e?.kind ?? "")
    _text = State(initialValue: e?.text ?? "")
    _date = State(initialValue: dateOf(e?.day ?? today))
    isNew = e == nil
    self.kinds = kinds
    self.save = save
    self.cancel = cancel
  }

  private func submit() { save(localDate(date), kind, text) }

  private func label(_ s: String) -> some View {
    Text(s).font(fs(.caption)).foregroundStyle(.secondary).frame(width: sz(44), alignment: .leading)
  }

  var body: some View {
    FormCard {
      TextField("", text: $text)
        .textFieldStyle(.plain)
        .font(fs(.body))
        .hint(L("무엇을 했는지 (예: 중간 결과 발표)", "What was done (e.g. talk on first results)"), show: text.isEmpty, font: fs(.body))
        .focused($focused)
        .onSubmit(submit)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
      Divider()
      VStack(alignment: .leading, spacing: 5) {
        HStack(alignment: .center, spacing: 8) {
          label(L("종류", "Kind"))
          TextField("", text: $kind)
            .textFieldStyle(.plain)
            .font(fs(.callout))
            .hint(L("예: 랩미팅", "e.g. Lab meeting"), show: kind.isEmpty, font: fs(.callout))
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
            .frame(width: sz(120))
            .onSubmit(submit)
          Spacer(minLength: 0)
        }
        if !kinds.isEmpty {
          Flow(spacing: 5) {
            ForEach(kinds, id: \.self) { k in
              let on = k.lowercased() == kind.trimmingCharacters(in: .whitespaces).lowercased()
              Button { kind = on ? "" : k } label: {
                Text(k).font(fs(.caption2).weight(.medium)).foregroundStyle(on ? Color.accentColor : Color.secondary).padding(.horizontal, 5).padding(.vertical, 1)
                  .background(Capsule().fill((on ? Color.accentColor : Color.secondary).opacity(0.16)))
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.leading, sz(44) + 8)
          .padding(.bottom, 3)
        }
        HStack(alignment: .center, spacing: 8) {
          label(L("날짜", "Day"))
          DatePicker("", selection: $date, displayedComponents: .date).labelsHidden().datePickerStyle(.field).environment(\.locale, dateFieldLocale()).fixedSize()
          Spacer(minLength: 0)
        }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      Divider()
      HStack(spacing: 8) {
        Text(L("↩ 저장 · esc 취소", "↩ saves · esc cancels")).font(fs(.caption2)).foregroundStyle(.tertiary).lineLimit(1)
        Spacer()
        Button(L("취소", "Cancel"), action: cancel).keyboardShortcut(.cancelAction)
        Button(isNew ? L("추가", "Add") : L("저장", "Save"), action: submit).buttonStyle(.borderedProminent)
      }
      .controlSize(.small)
      .padding(.horizontal, 10)
      .padding(.vertical, 7)
    }
    .onAppear { focused = true }
  }
}
