// The small forms a row turns into. Each keeps its own draft, so what is being typed survives a redraw.
import SwiftUI
import HaruCore

struct SaveCancel: View {
  /** off where a text field's own Return already saves, so one press is not two saves */
  var returnSaves = false
  let save: () -> Void
  let cancel: () -> Void
  var body: some View {
    HStack(spacing: 6) {
      if returnSaves {
        Button(L("저장", "Save"), action: save).keyboardShortcut(.defaultAction)
      } else {
        Button(L("저장", "Save"), action: save)
      }
      Button(L("취소", "Cancel"), action: cancel).keyboardShortcut(.cancelAction)
    }
    .controlSize(.small)
  }
}

/** One line of text; `group` (non-nil) adds a field for the group name, with the names used lately to pick from. */
struct LineEditor: View {
  @State var text: String
  @State var group: String
  let placeholder: String
  let withGroup: Bool
  let known: [String]
  let projects: [String]
  let save: (String, String?) -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool

  init(text: String = "", placeholder: String, group: String? = nil, known: [String] = [], projects: [String] = [], save: @escaping (String, String?) -> Void, cancel: @escaping () -> Void) {
    _text = State(initialValue: text)
    _group = State(initialValue: group ?? "")
    self.placeholder = placeholder
    withGroup = group != nil
    self.known = known
    self.projects = projects
    self.save = save
    self.cancel = cancel
  }

  private func submit() { save(text, withGroup ? group : nil) }

  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      TextField(placeholder, text: $text)
        .textFieldStyle(.roundedBorder)
        .focused($focused)
        .onSubmit(submit)
      HStack(spacing: 6) {
        if withGroup {
          TextField(L("묶음 (선택)", "Group (optional)"), text: $group)
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: sz(150))
            .onSubmit(submit)
          if !known.isEmpty || !projects.isEmpty {
            Menu {
              if !projects.isEmpty {
                Section(L("프로젝트", "Projects")) { ForEach(projects, id: \.self) { g in Button(g) { group = g } } }
              }
              if !known.isEmpty {
                Section(L("최근 쓴 묶음", "Groups used lately")) { ForEach(known, id: \.self) { g in Button(g) { group = g } } }
              }
            } label: {
              Image(systemName: "chevron.down")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(L("프로젝트나 최근 쓴 묶음에서 고르기", "Pick a project or a group used lately"))
          }
        }
        Spacer()
        SaveCancel(save: submit, cancel: cancel)
      }
    }
    .onAppear { focused = true }
  }
}

struct NotesEditor: View {
  @State var text: String
  let save: (String) -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool

  var body: some View {
    VStack(alignment: .trailing, spacing: 5) {
      TextEditor(text: $text)
        .font(fs(.body))
        .frame(height: sz(90))
        .scrollContentBackground(.hidden)
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .textBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
        .focused($focused)
      HStack(spacing: 6) {
        Text(L("⌘↩ 저장", "⌘↩ saves")).font(fs(.caption)).foregroundStyle(.secondary)
        Button(L("저장", "Save")) { save(text) }.keyboardShortcut(.return, modifiers: .command)
        Button(L("취소", "Cancel"), action: cancel).keyboardShortcut(.cancelAction)
      }
      .controlSize(.small)
    }
    .onAppear { focused = true }
  }
}

/** The date an item is moved to (today or later). */
struct DayEditor: View {
  @State var date: Date
  let today: String
  let save: (String) -> Void
  let cancel: () -> Void

  var body: some View {
    HStack(spacing: 6) {
      DatePicker("", selection: $date, in: dateOf(today)..., displayedComponents: .date)
        .labelsHidden()
        .datePickerStyle(.field).environment(\.locale, dateFieldLocale())
      Spacer()
      SaveCancel(returnSaves: true, save: { save(localDate(date)) }, cancel: cancel)
    }
  }
}
