// The panel: a day's to-dos by group, the calendar that picks the day, and the forms rows turn into.
import SwiftUI
import HaruCore

/** The panel at the size the menu bar shows it: it grows with the text. */
struct PopoverPanel: View {
  @ObservedObject var m: Model
  var body: some View {
    PanelView(m: m).frame(width: (420 * min(m.textScale, 1.3)).rounded(), height: (620 * min(m.textScale, 1.25)).rounded())
  }
}

struct PanelView: View {
  @ObservedObject var m: Model
  /** the ordinary window, which also shows the dates to keep in mind; the menu bar panel shows to-dos only */
  var inWindow = false
  /** the window's width: from `wideWidth` on, the dates have a column of their own */
  @State private var width: CGFloat = 0
  @State private var anchor = ListAnchor()

  /** how wide the window has to be for the dates to stand beside the list */
  static let wideWidth: CGFloat = 640

  var body: some View {
    let wide = inWindow && width >= PanelView.wideWidth
    VStack(spacing: 0) {
      if m.showHistory {
        HistoryView(m: m)
      } else {
        header
        if m.tab == .projects {
          Divider()
          ProjectsView(m: m, inWindow: inWindow)
        } else if wide {
          Divider()
          HStack(spacing: 0) {
            VStack(spacing: 0) {
              if m.calOpen { CalendarView(m: m, showDates: true).padding(.top, 8) }
              Divider()
              list
            }
            Divider()
            DatesList(m: m, wide: true).frame(width: sz(250))
          }
        } else {
          if m.calOpen { CalendarView(m: m, showDates: inWindow) }
          if inWindow {
            Divider()
            DatesList(m: m, wide: false)
          }
          Divider()
          list
        }
      }
      if let n = m.notice {
        Divider()
        Text(n).font(fs(.caption)).foregroundStyle(.secondary).padding(8).frame(maxWidth: .infinity, alignment: .leading)
      }
    }
    .font(fs(.body))
    // a new size redraws everything, the small views that do not watch the model too
    .id(m.textScale)
    .background(Color(nsColor: .windowBackgroundColor))
    // a click on a link: web pages and mail only; the menu bar panel gets out of the browser's way
    .environment(\.openURL, OpenURLAction { url in
      guard linkOpens(url.absoluteString) else { return .discarded }
      NSWorkspace.shared.open(url)
      if !inWindow { m.closePanel?() }
      return .handled
    })
    .background(GeometryReader { g in Color.clear.onAppear { width = g.size.width }.onChange(of: g.size.width) { _, w in width = w } })
  }

  private var title: String {
    m.isToday ? L("오늘", "Today") : m.isFuture ? L("예정", "Planned") : L("지난 날", "Earlier")
  }

  /** The two lists of the panel, side by side: the one in view is raised. */
  private var tabs: some View {
    HStack(spacing: 2) {
      tabButton(title, .today)
      tabButton(L("프로젝트", "Projects"), .projects)
    }
    .padding(2)
    .background(RoundedRectangle(cornerRadius: 7).fill(Color.secondary.opacity(0.14)))
  }

  private func tabButton(_ label: String, _ tab: Tab) -> some View {
    let on = m.tab == tab
    return Button {
      m.closeEditors()
      m.endDrag()
      m.tab = tab
    } label: {
      Text(label)
        .font(fs(.subheadline).weight(on ? .semibold : .regular))
        .foregroundStyle(on ? Color.primary : Color.secondary)
        .padding(.horizontal, sz(9))
        .padding(.vertical, sz(3))
        .background {
          if on { RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .controlBackgroundColor)).shadow(color: .black.opacity(0.15), radius: 1, y: 0.5) }
        }
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }

  private var header: some View {
    let t = tally(m.shown.groups.flatMap { $0.items })
    let projects = m.tab == .projects
    return HStack(spacing: 8) {
      tabs
      if !projects {
        Text(dayLabel(m.viewDay ?? m.real.date)).font(fs(.subheadline)).foregroundStyle(.secondary)
        if !m.isToday {
          TodayButton(label: L("오늘로", "Today"), strong: true) { m.pick(m.real.today) }
        }
      }
      Spacer()
      if !projects {
        Text("\(t.done)/\(t.total)").font(fs(.caption).monospacedDigit()).foregroundStyle(.secondary).help(L("완료/전체", "done/total"))
        Button { m.calOpen.toggle() } label: { Image(systemName: "calendar") }
          .help(L("달력 펴기/접기", "Show or hide the calendar"))
        Button { m.openHistory() } label: { Image(systemName: "clock.arrow.circlepath") }
          .help(L("완료한 할 일을 날짜별로 보기", "Finished to-dos by day"))
      }
      Button { m.startAdding() } label: { Image(systemName: "plus") }
        .keyboardShortcut("n", modifiers: .command)
        .help(projects ? L("프로젝트 추가 (⌘N)", "Add a project (⌘N)") : L("할 일 추가 (⌘N)", "Add a to-do (⌘N)"))
      SettingsMenu(m: m)
    }
    .buttonStyle(.borderless)
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
  }

  private var emptyText: String {
    m.isToday
      ? L("할 일이 없습니다. ＋ 로 적어 보세요.", "Nothing to do. Add one with ＋.")
      : m.isFuture
        ? L("이 날로 예정한 할 일이 없습니다. ＋ 로 미리 적어 둘 수 있습니다.", "Nothing is planned for this day. ＋ puts a to-do on it ahead of time.")
        : L("이 날의 할 일 기록이 없습니다.", "No to-dos on record for this day.")
  }

  private var list: some View {
    let td = m.shown
    let adding = m.editing == .add(group: nil, parent: nil)
    return ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        if adding {
          LineEditor(
            placeholder: m.isFuture ? L("\(shortDay(m.viewDay ?? "")) 에 할 일", "To-do for \(shortDay(m.viewDay ?? ""))") : L("새 할 일", "New to-do"),
            group: "", known: m.otherGroups, projects: m.projectNames,
            save: { text, group in m.submitAdd(text: text, group: group) },
            cancel: { m.editing = nil })
        }
        ForEach(td.groups) { g in GroupView(m: m, group: g) }
        if td.groups.isEmpty && !adding {
          Text(emptyText).font(fs(.callout)).foregroundStyle(.secondary)
        }
        if m.isFuture && td.carried > 0 {
          Text(L("오늘까지 남은 \(td.carried)개는 끝내기 전까지 그대로 이월됩니다.", "The \(td.carried) still open today carry over until they are finished."))
            .font(fs(.caption)).foregroundStyle(.secondary)
        }
      }
      .padding(12)
      .frame(maxWidth: .infinity, alignment: .leading)
      // dragging: one target for the whole list, and a line where the thing would land
      .listSurface(m, inWindow: inWindow, anchor: anchor)
    }
    .dropsList(m, inWindow: inWindow, anchor: anchor)
  }
}

private struct SettingsMenu: View {
  @ObservedObject var m: Model
  @State private var loginOn = LoginItem.isOn

  var body: some View {
    Menu {
      Toggle(L("완료 숨기기", "Hide done"), isOn: $m.hideDone)
      Picker(L("하루 시작 시각", "The day starts at"), selection: Binding(get: { m.dayStartHour }, set: { m.setDayStart($0) })) {
        ForEach(0..<9) { h in Text(h == 0 ? L("자정", "midnight") : L("새벽 \(h)시", "\(h) a.m.")).tag(h) }
      }
      Picker(L("글씨 크기", "Text size"), selection: $m.textScale) {
        ForEach(textScales, id: \.scale) { t in Text(L(t.ko, t.en)).tag(t.scale) }
      }
      Picker(L("언어", "Language"), selection: Binding(get: { m.language }, set: { m.setLanguage($0) })) {
        Text(L("시스템 따름", "Follow the system")).tag("")
        Text("한국어").tag("ko")
        Text("English").tag("en")
      }
      Divider()
      Button(L("창으로 열기", "Open in a window")) { m.openWindow?() }
      Toggle(L("창을 항상 위에 두기", "Keep the window on top"), isOn: $m.onTop)
      Toggle(L("Dock에 항상 보이기", "Always show in the Dock"), isOn: $m.showInDock)
      if LoginItem.available {
        Toggle(L("로그인할 때 실행", "Start at login"), isOn: Binding(get: { loginOn }, set: { on in
          do { try LoginItem.set(on) } catch { m.say(error.localizedDescription) }
          loginOn = LoginItem.isOn
        }))
      }
      Picker(L("어디서나 여는 단축키", "Shortcut from anywhere"), selection: $m.shortcut) {
        ForEach(Shortcut.all, id: \.id) { s in Text(s.label).tag(s.id) }
        Text(L("사용 안 함", "None")).tag("")
      }
      Divider()
      Button(L("하루 종료", "Quit Haru")) { NSApp.terminate(nil) }
    } label: {
      Image(systemName: "ellipsis.circle")
    }
    .menuStyle(.borderlessButton)
    .menuIndicator(.hidden)
    .fixedSize()
  }
}

private struct GroupView: View {
  @ObservedObject var m: Model
  let group: TodoGroup

  @State private var hover = false

  private func visible(_ it: TodoItem) -> Bool { m.visible(it) }

  var body: some View {
    let shown = group.items.filter(visible)
    let t = tally(group.items)
    let adding = m.editing == .add(group: group.name, parent: nil)
    VStack(alignment: .leading, spacing: 6) {
      if m.editing == .group(group.name) {
        LineEditor(text: group.name, placeholder: L("묶음 이름", "Group name"), save: { text, _ in m.submitGroupName(group.name, to: text) }, cancel: { m.editing = nil })
      } else {
      HStack(spacing: 6) {
        Text(group.name.isEmpty ? L("할 일", "To-dos") : group.name).font(fs(.body).weight(.bold))
          .onTapGesture(count: 2) { if !group.name.isEmpty { m.editing = .group(group.name) } }
          .help(group.name.isEmpty ? "" : L("더블클릭해서 이름 바꾸기", "Double-click to rename"))
        Text("\(t.done)/\(t.total)").font(fs(.caption).monospacedDigit()).foregroundStyle(.secondary)
        // a hairline out to the edge: the heading reads as the start of a section, not as one more item, and
        // stays quiet beside a must's colour
        Rectangle().fill(Color.secondary.opacity(0.22)).frame(height: 1).frame(maxWidth: .infinity)
        if !group.name.isEmpty {
          Button { m.editing = .group(group.name) } label: { Image(systemName: "pencil") }
            .buttonStyle(.borderless)
            .font(fs(.caption))
            .opacity(hover ? 1 : 0)
            .help(L("묶음 이름 바꾸기", "Rename the group"))
        }
        // the group's place in the list: the arrows, or drag the heading onto another group
        if m.shown.groups.count > 1 {
          let names = m.shown.groups.map { $0.name }
          Group {
            Button { m.moveGroup(group.name, by: -1) } label: { Image(systemName: "chevron.up") }
              .disabled(names.first == group.name)
              .help(L("묶음을 위로", "Move the group up"))
            Button { m.moveGroup(group.name, by: 1) } label: { Image(systemName: "chevron.down") }
              .disabled(names.last == group.name)
              .help(L("묶음을 아래로", "Move the group down"))
          }
          .buttonStyle(.borderless)
          .font(fs(.caption))
          .opacity(hover ? 1 : 0)
        }
        Button { m.editing = .add(group: group.name, parent: nil) } label: { Image(systemName: "plus") }
          .buttonStyle(.borderless)
          .font(fs(.caption))
          .help(L("이 묶음에 추가", "Add to this group"))
      }
      .padding(.top, 3)
      .contentShape(Rectangle())
      .onHover { hover = $0 }
      .contextMenu {
        if !group.name.isEmpty { Button(L("묶음 이름 바꾸기", "Rename the group")) { m.editing = .group(group.name) } }
        Button(L("이 묶음에 추가", "Add to this group")) { m.editing = .add(group: group.name, parent: nil) }
      }
      .onDrag {
        m.dragging = .group(group.name)
        return NSItemProvider(object: group.name as NSString)
      } preview: {
        dragChip(group.name.isEmpty ? L("할 일", "To-dos") : group.name, L("할 일 \(t.total)개", t.total == 1 ? "1 to-do" : "\(t.total) to-dos"))
      }
      }
      ForEach(shown) { it in
        // an item and its sub-items are one block: that is what moves, and what another item is dropped beside
        VStack(alignment: .leading, spacing: 6) {
          ItemRow(m: m, it: it)
          // sub-items, one level
          let kids = it.children.filter(visible)
          let addingChild = m.editing == .add(group: it.group, parent: it.id)
          if !kids.isEmpty || addingChild {
            VStack(alignment: .leading, spacing: 6) {
              ForEach(kids) { c in ItemRow(m: m, it: c).frame(as: .item(c.id)) }
              if addingChild {
                LineEditor(placeholder: L("하위 할 일", "Sub-item"), save: { text, _ in m.submitAdd(text: text, group: nil) }, cancel: { m.editing = nil })
              }
            }
            .padding(.leading, sz(22))
          }
        }
        .frame(as: .item(it.id))
      }
      if adding {
        LineEditor(placeholder: L("새 할 일", "New to-do"), save: { text, _ in m.submitAdd(text: text, group: nil) }, cancel: { m.editing = nil })
      }
      if t.total > 0 && shown.isEmpty && !adding {
        Text(L("✓ 모두 완료", "✓ All done")).font(fs(.caption)).foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .frame(as: .group(group.name))
    .opacity(m.dragShown == .group(group.name) ? 0.35 : 1)
  }
}

/** One to-do: its checkbox and text, and below them whichever form or note is open for it. */
private struct ItemRow: View {
  @ObservedObject var m: Model
  let it: TodoItem
  @State private var hover = false

  private var top: Bool { it.parentId == nil }

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      if m.editing == .edit(it.id) {
        LineEditor(
          text: it.text, placeholder: L("할 일", "To-do"), group: top ? it.group : nil, known: m.otherGroups, projects: m.projectNames,
          save: { text, group in m.submitEdit(it, text: text, group: group) },
          cancel: { m.editing = nil })
      } else {
        line
      }
      if m.confirmDelete == it.id { deleteConfirm }
      if m.editing == .day(it.id) {
        DayEditor(date: dateOf(max(it.day, m.real.today)), today: m.real.today, save: { m.submitDay(it, day: $0) }, cancel: { m.editing = nil })
          .padding(.leading, sz(22))
      }
      if m.editing == .notes(it.id) {
        NotesEditor(text: it.notes, save: { m.submitNotes(it, notes: $0) }, cancel: { m.editing = nil })
          .padding(.leading, sz(22))
      } else if m.openNotes.contains(it.id) && !it.notes.isEmpty {
        inline(it.notes)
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
      Button { m.apply(.toggle(id: it.id)) } label: {
        Image(systemName: it.done ? "checkmark.square.fill" : "square")
          .foregroundStyle(it.done ? accent : it.must ? mustColor : Color.secondary)
          .fontWeight(it.must && !it.done ? .semibold : .regular)
          .frame(width: sz(16))
      }
      .buttonStyle(.plain)
      .help(L("완료 체크", "Mark done"))
      inline(it.text)
        .fontWeight(it.must && !it.done ? .semibold : .regular)
        .strikethrough(it.done)
        .foregroundStyle(it.done ? Color.secondary : it.must ? mustColor : Color.primary)
        .fixedSize(horizontal: false, vertical: true)
        .onTapGesture(count: 2) { m.editing = .edit(it.id) }
        .help(L("더블클릭해서 수정", "Double-click to edit"))
      if it.carry > 0 { CarryBadge(it: it) }
      // on another day's list: when it was actually finished
      if it.done, let d = it.doneDay, d != m.shown.date {
        Text(L("\(shortDay(d)) 완료", "done \(shortDay(d))")).font(fs(.caption2)).foregroundStyle(.secondary)
      }
      if !it.notes.isEmpty {
        Button {
          if m.openNotes.contains(it.id) { m.openNotes.remove(it.id) } else { m.openNotes.insert(it.id) }
        } label: {
          Image(systemName: m.openNotes.contains(it.id) ? "note.text" : "note").font(fs(.caption))
        }
        .buttonStyle(.borderless)
        .help(L("메모 보기/접기", "Show or hide the notes"))
      }
      Spacer(minLength: 4)
      // the must mark: only while the pointer is on the row (a must already shows in its text and its bar)
      Button { m.apply(.edit(id: it.id, must: !it.must)) } label: {
        Image(systemName: it.must ? "exclamationmark.circle.fill" : "exclamationmark.circle")
          .foregroundStyle(it.must ? mustColor.opacity(it.done ? 0.45 : 1) : Color.secondary)
      }
      .buttonStyle(.plain)
      .opacity(hover ? 1 : 0)
      .help(it.must ? L("꼭 해야 할 일 표시 해제", "Unmark as a must") : L("꼭 해야 할 일로 표시", "Mark as a must"))
      Menu { actions } label: { Image(systemName: "ellipsis").frame(width: 16, height: 14) }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .opacity(hover ? 1 : 0.25)
    }
    .contentShape(Rectangle())
    .padding(.vertical, 2)
    // a must: its text, box and mark in the must colour, heavier type, and a bar down the left edge (the colour is
    // in the line itself, not a band behind it, which read as a highlighter); once done only a faint bar is left
    .overlay(alignment: .leading) {
      if it.must {
        Capsule().fill(mustColor.opacity(it.done ? 0.35 : 1)).frame(width: 3).offset(x: -8)
      }
    }
    .onHover { hover = $0 }
    .contextMenu { actions }
    .onDrag {
      m.dragging = .item(it.id)
      return NSItemProvider(object: it.text as NSString)
    }
    .opacity(m.dragShown == .item(it.id) ? 0.35 : 1)
  }

  @ViewBuilder private var actions: some View {
    Button(L("수정", "Edit")) { m.editing = .edit(it.id) }
    Button(it.must ? L("꼭 해야 할 일 표시 해제", "Unmark as a must") : L("꼭 해야 할 일로 표시", "Mark as a must")) { m.apply(.edit(id: it.id, must: !it.must)) }
    Button(it.notes.isEmpty ? L("메모 쓰기", "Add notes") : L("메모 고치기", "Edit notes")) { m.editing = .notes(it.id) }
    if top {
      Button(L("하위 할 일 추가", "Add a sub-item")) { m.editing = .add(group: it.group, parent: it.id) }
      Button(L("다른 날로 옮기기", "Move to another day")) { m.editing = .day(it.id) }
    }
    Divider()
    Button(L("삭제", "Delete"), role: .destructive) { m.confirmDelete = it.id }
  }

  private var deleteConfirm: some View {
    HStack(spacing: 6) {
      Text(it.children.isEmpty
        ? L("삭제할까요? 기록에도 남지 않습니다.", "Delete? It will not be kept in the history.")
        : L("하위 항목 \(it.children.count)개와 함께 삭제할까요? 기록에도 남지 않습니다.", "Delete with its \(it.children.count) sub-items? Nothing is kept in the history."))
        .font(fs(.caption))
        .foregroundStyle(.red)
        .fixedSize(horizontal: false, vertical: true)
      Spacer()
      Button(L("삭제", "Delete"), role: .destructive) {
        m.confirmDelete = nil
        m.apply(.delete(id: it.id))
      }
      Button(L("취소", "Cancel")) { m.confirmDelete = nil }
    }
    .controlSize(.small)
    .padding(.leading, sz(22))
  }
}
