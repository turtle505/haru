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

extension View {
  /**
   * For a text field of several lines: Shift-Return starts a new line (Return alone still saves), as in the
   * notes boxes. A field does this by itself only with Option.
   */
  func shiftReturnNewLine() -> some View {
    onKeyPress(.return, phases: .down) { press in
      guard press.modifiers.contains(.shift) else { return .ignored }
      NSApp.sendAction(#selector(NSResponder.insertNewlineIgnoringFieldEditor(_:)), to: nil, from: nil)
      return .handled
    }
  }
}

/** The card every form is drawn on. */
struct FormCard<Content: View>: View {
  @ViewBuilder let content: () -> Content
  var body: some View {
    VStack(alignment: .leading, spacing: 0, content: content)
      .background(RoundedRectangle(cornerRadius: 9).fill(Color(nsColor: .controlBackgroundColor)))
      .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1))
      .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
  }
}

/** Lays its views out left to right and starts a new line when one does not fit, like words in a paragraph. */
struct Flow: Layout {
  var spacing: CGFloat = 5

  private func lines(_ subviews: Subviews, width: CGFloat) -> (frames: [CGRect], height: CGFloat) {
    var frames: [CGRect] = []
    var x: CGFloat = 0, y: CGFloat = 0, lineHeight: CGFloat = 0
    for v in subviews {
      let size = v.sizeThatFits(.unspecified)
      if x > 0 && x + size.width > width {
        x = 0
        y += lineHeight + spacing
        lineHeight = 0
      }
      frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
      x += size.width + spacing
      lineHeight = max(lineHeight, size.height)
    }
    return (frames, y + lineHeight)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? .infinity
    let l = lines(subviews, width: width)
    return CGSize(width: width.isFinite ? width : (l.frames.map { $0.maxX }.max() ?? 0), height: l.height)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for (v, f) in zip(subviews, lines(subviews, width: bounds.width).frames) {
      v.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: ProposedViewSize(f.size))
    }
  }
}

/** A line of a list to pick from: a mark, a name, and a tick when it is the one chosen. */
struct PickLine: View {
  let label: String
  let icon: String
  let on: Bool
  let action: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: action) {
      HStack(spacing: 7) {
        Image(systemName: icon).font(fs(.caption)).foregroundStyle(.secondary).frame(width: sz(16))
        Text(label).font(fs(.callout)).lineLimit(1)
        Spacer(minLength: 4)
        if on { Image(systemName: "checkmark").font(fs(.caption).weight(.semibold)).foregroundStyle(accent) }
      }
      .padding(.horizontal, 6)
      .padding(.vertical, 4)
      .background(RoundedRectangle(cornerRadius: 5).fill(Color.secondary.opacity(hover ? 0.14 : 0)))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hover = $0 }
  }
}

/** Gives a form's field the keyboard once the form is in the window: asked for any sooner, it is sometimes not taken. */
@MainActor func focusSoon(_ focus: @escaping @MainActor () -> Void) {
  focus()
  DispatchQueue.main.async { focus() }
}

/**
 * One line of text, as a card. `group` (non-nil) adds a row for the group: a field to type it in, and a toggle
 * that unfolds the open projects and the groups used lately as a list to pick from.
 */
struct LineEditor: View {
  @State var text: String
  @State var group: String
  let placeholder: String
  let withGroup: Bool
  let isNew: Bool
  let known: [String]
  let projects: [String]
  let save: (String, String?) -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool
  /** whether the projects and groups to pick from are in sight: folded until asked for */
  @State private var picking = LineEditor.picksOpen
  /** how the list of picks starts out; only the pictures change it */
  nonisolated(unsafe) static var picksOpen = false
  /** goes up with each one added, which makes the text field again */
  @State private var round = 0

  init(text: String = "", placeholder: String, group: String? = nil, known: [String] = [], projects: [String] = [], save: @escaping (String, String?) -> Void, cancel: @escaping () -> Void) {
    _text = State(initialValue: text)
    _group = State(initialValue: group ?? "")
    self.placeholder = placeholder
    withGroup = group != nil
    isNew = text.isEmpty
    self.known = known
    self.projects = projects
    self.save = save
    self.cancel = cancel
  }

  private func submit() {
    save(text, withGroup ? group : nil)
    // a new one leaves the form open for the next, empty and with the keyboard (the field is made again, so a
    // syllable still being composed does not come back into it)
    if isNew && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      text = ""
      round += 1
      focusSoon { focused = true }
    }
  }

  private var buttons: some View {
    HStack(spacing: 8) {
      Button(L("취소", "Cancel"), action: cancel).keyboardShortcut(.cancelAction)
      Button(isNew ? L("추가", "Add") : L("저장", "Save"), action: submit).buttonStyle(.borderedProminent)
    }
    .controlSize(.small)
  }

  /** One line of the list to pick from: choosing it fills the field and folds the list. */
  private func pick(_ name: String, icon: String) -> some View {
    let on = name.lowercased() == group.trimmingCharacters(in: .whitespaces).lowercased()
    return PickLine(label: name, icon: icon, on: on) {
      group = on ? "" : name
      if !on { picking = false }
    }
  }

  var body: some View {
    FormCard {
      HStack(spacing: 8) {
        TextField("", text: $text)
          .textFieldStyle(.plain)
          .font(fs(.body))
          .hint(placeholder, show: text.isEmpty, font: fs(.body))
          .focused($focused)
          .onSubmit(submit)
          .id(round)
        // a form with nothing else in it keeps its buttons on the same line
        if !withGroup { buttons }
      }
      .padding(.horizontal, 10)
      .padding(.vertical, withGroup ? 9 : 6)
      if withGroup {
        Divider()
        HStack(alignment: .center, spacing: 8) {
          Text(L("묶음", "Group")).font(fs(.caption)).foregroundStyle(.secondary).frame(width: sz(44), alignment: .leading)
          TextField("", text: $group)
            .textFieldStyle(.plain)
            .font(fs(.callout))
            .hint(L("없음", "none"), show: group.isEmpty, font: fs(.callout))
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
            .frame(width: sz(120))
            .onSubmit(submit)
          if !projects.isEmpty || !known.isEmpty {
            Button { picking.toggle() } label: {
              HStack(spacing: 3) {
                Text(L("고르기", "Pick")).font(fs(.caption))
                Image(systemName: picking ? "chevron.up" : "chevron.down").font(fs(.caption2))
              }
              .foregroundStyle(.secondary)
              .padding(.horizontal, 7)
              .padding(.vertical, 4)
              .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(picking ? 0.18 : 0.10)))
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(L("프로젝트나 최근 쓴 묶음에서 고르기", "Pick a project or a group used lately"))
          }
          Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, picking && !(projects.isEmpty && known.isEmpty) ? 0 : 8)
        // every project and group, one to a line, once asked for
        if picking && (!projects.isEmpty || !known.isEmpty) {
          VStack(alignment: .leading, spacing: 0) {
            ForEach(projects, id: \.self) { pick($0, icon: "folder") }
            if !projects.isEmpty && !known.isEmpty { Divider().padding(.vertical, 3) }
            ForEach(known, id: \.self) { pick($0, icon: "tray") }
          }
          .padding(.leading, 10 + sz(44) + 8)
          .padding(.trailing, 10)
          .padding(.top, 5)
          .padding(.bottom, 7)
        }
        Divider()
        HStack(spacing: 8) {
          Text(L("↩ 저장 · esc 취소 · 맨 앞에 ! 를 붙이면 꼭 할 일", "↩ saves · esc cancels · start with ! for a must"))
            .font(fs(.caption2)).foregroundStyle(.tertiary).lineLimit(1)
            .opacity(isNew ? 1 : 0)
          Spacer()
          buttons
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
      }
    }
    .onAppear { focusSoon { focused = true } }
  }
}

struct NotesEditor: View {
  @State var text: String
  /** grey words shown while it is empty */
  var placeholder = ""
  let save: (String) -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool

  /** What is in the box now, a syllable still being composed included (the binding may not have it yet). */
  private func typed() -> String {
    (NSApp.keyWindow?.firstResponder as? NSTextView)?.string ?? text
  }

  var body: some View {
    VStack(alignment: .trailing, spacing: 5) {
      TextEditor(text: $text)
        .font(fs(.body))
        .frame(height: sz(90))
        .scrollContentBackground(.hidden)
        .padding(4)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color(nsColor: .textBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
        .overlay(alignment: .topLeading) {
          if text.isEmpty && !placeholder.isEmpty {
            Text(placeholder).font(fs(.body)).foregroundStyle(.tertiary).padding(.horizontal, 9).padding(.vertical, 4).allowsHitTesting(false)
          }
        }
        .focused($focused)
        // Return saves, as in a chat box; with Shift, Option or Command it starts a new line
        .onKeyPress(.return, phases: .down) { press in
          if press.modifiers.contains(.shift) || press.modifiers.contains(.option) { return .ignored } // the text view's own new line
          if press.modifiers.contains(.command) {
            NSApp.sendAction(#selector(NSResponder.insertNewline(_:)), to: nil, from: nil)
            return .handled
          }
          save(typed())
          return .handled
        }
      HStack(spacing: 6) {
        Text(L("↩ 저장 · ⇧↩ 줄 바꿈", "↩ saves · ⇧↩ new line")).font(fs(.caption)).foregroundStyle(.secondary)
        Button(L("저장", "Save")) { save(typed()) }
        Button(L("취소", "Cancel"), action: cancel).keyboardShortcut(.cancelAction)
      }
      .controlSize(.small)
    }
    .onAppear { focusSoon { focused = true } }
  }
}

/**
 * A day typed as year, month, day: each part hands the keyboard to the next when it is full (four digits of a
 * year, two of a month, or one that cannot be the first of two), so a date is typed straight through. The rules
 * are `dayPartTyped` in HaruCore.
 */
struct DayField: View {
  @Binding var date: Date
  var submit: () -> Void = {}
  @State private var y = ""
  @State private var mo = ""
  @State private var d = ""
  /** the part that has just taken the keyboard: the first digit typed into it replaces what it holds */
  @State private var freshPart: DayPart?
  @FocusState private var focus: DayPart?

  private func load() {
    let s = localDate(date)
    y = String(s.prefix(4))
    mo = String(Int(s.dropFirst(5).prefix(2)) ?? 1)
    d = String(Int(s.suffix(2)) ?? 1)
  }

  /** Hands what the parts make to whoever holds the date, once they make one. */
  private func push() {
    if let s = dayFromParts(y, mo, d), s != localDate(date) { date = dateOf(s) }
  }

  private func part(_ p: DayPart, _ text: Binding<String>, width: CGFloat) -> some View {
    TextField("", text: text)
      .textFieldStyle(.plain)
      .multilineTextAlignment(.center)
      .font(fs(.callout).monospacedDigit())
      .frame(width: width)
      .focused($focus, equals: p)
      .onChange(of: text.wrappedValue) { old, new in
        let r = dayPartTyped(p, was: old, now: new, fresh: freshPart == p)
        if freshPart == p { freshPart = nil }
        if r.text != new { text.wrappedValue = r.text }
        push()
        if r.done && focus == p {
          if p == .year { focus = .month } else if p == .month { focus = .day }
        }
      }
      // backwards out of an empty part
      .onKeyPress(.delete, phases: .down) { _ in
        guard text.wrappedValue.isEmpty, p != .year else { return .ignored }
        focus = p == .day ? .month : .year
        return .handled
      }
      .onSubmit {
        push()
        submit()
      }
  }

  var body: some View {
    let sep = prefersKorean ? "." : "-"
    HStack(spacing: 1) {
      part(.year, $y, width: sz(34))
      Text(sep).foregroundStyle(.tertiary)
      part(.month, $mo, width: sz(19))
      Text(sep).foregroundStyle(.tertiary)
      part(.day, $d, width: sz(19))
      if prefersKorean { Text(sep).foregroundStyle(.tertiary) }
    }
    .font(fs(.callout).monospacedDigit())
    .padding(.horizontal, 6)
    .padding(.vertical, 4)
    .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
    .fixedSize()
    .onAppear(perform: load)
    // the keyboard has left a part: what was half typed goes back to the day it stands for
    .onChange(of: focus) { old, new in
      if old != nil {
        push()
        load()
      }
      freshPart = new
    }
    .onChange(of: date) { _, _ in
      if dayFromParts(y, mo, d) != localDate(date) && focus == nil { load() }
    }
    .help(L("연도 네 자리를 치면 월로, 월을 치면 일로 넘어갑니다", "Type the year and it moves on to the month, then to the day"))
  }
}

/**
 * A time of day typed as hour and minute, the same way as `DayField`; both parts empty is no time. `time` is
 * "HH:MM" or "".
 */
struct TimeField: View {
  @Binding var time: String
  var submit: () -> Void = {}
  @State private var h = ""
  @State private var mi = ""
  @State private var freshPart: TimePart?
  @FocusState private var focus: TimePart?

  private func load() {
    let p = time.split(separator: ":").map(String.init)
    h = p.count == 2 ? p[0] : ""
    mi = p.count == 2 ? p[1] : ""
  }

  private func push() {
    if let t = timeFromParts(h, mi), t != time { time = t }
  }

  private func part(_ p: TimePart, _ text: Binding<String>, hint: String) -> some View {
    TextField("", text: text)
      .textFieldStyle(.plain)
      .multilineTextAlignment(.center)
      .font(fs(.callout).monospacedDigit())
      .hint(hint, show: text.wrappedValue.isEmpty, font: fs(.callout))
      .frame(width: sz(19))
      .focused($focus, equals: p)
      .onChange(of: text.wrappedValue) { old, new in
        let r = timePartTyped(p, was: old, now: new, fresh: freshPart == p)
        if freshPart == p { freshPart = nil }
        if r.text != new { text.wrappedValue = r.text }
        push()
        if r.done && focus == p && p == .hour { focus = .minute }
      }
      .onKeyPress(.delete, phases: .down) { _ in
        guard text.wrappedValue.isEmpty, p == .minute else { return .ignored }
        focus = .hour
        return .handled
      }
      .onSubmit {
        push()
        submit()
      }
  }

  var body: some View {
    HStack(spacing: 1) {
      part(.hour, $h, hint: "--")
      Text(":").foregroundStyle(.tertiary)
      part(.minute, $mi, hint: "--")
    }
    .font(fs(.callout).monospacedDigit())
    .padding(.horizontal, 6)
    .padding(.vertical, 4)
    .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
    .fixedSize()
    .onAppear(perform: load)
    .onChange(of: focus) { old, new in
      if old != nil {
        push()
        load()
      }
      freshPart = new
    }
    .onChange(of: time) { _, _ in
      // taken away from outside (the form's own button) while the keyboard may still be here
      if timeFromParts(h, mi) != time && (focus == nil || time.isEmpty) { load() }
    }
    .help(L("24시간으로 적습니다 (예: 14:30). 비워 두면 시간 없는 일정", "On the 24-hour clock (14:30). Empty for a date with no time"))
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
