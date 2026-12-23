// The dates to keep in mind (a deadline, a defence, a conference), each with how many days are left. Only the
// window shows them: a few lines between the calendar and the list, or a column of their own when it is wide.
import SwiftUI
import HaruCore

/** "D-12", "D-DAY", "2/3일째": where a date stands today, and how loud that is. */
func countdownLabel(_ c: Countdown) -> (text: String, color: Color) {
  switch c {
  case .ahead(let n): return ("D-\(n)", n <= 3 ? .red : n <= 7 ? .orange : .secondary)
  case .today: return ("D-DAY", .red)
  case .running(let day, let of): return (L("\(of)일 중 \(day)일째", "day \(day) of \(of)"), .red)
  case .past(let n): return ("D+\(n)", .secondary)
  }
}

/** "1. 4. (월)" for one day, "1. 12. ~ 1. 14." for several. */
func dateSpanLabel(_ d: KeyDate) -> String {
  d.endDay == d.day ? dayLabel(d.day) : "\(shortDay(d.day)) ~ \(shortDay(d.endDay))"
}

struct DatesList: View {
  @ObservedObject var m: Model
  /** a column of its own (all of them, scrolling), not the few lines of the narrow window */
  let wide: Bool

  /** how many the narrow window shows until it is asked for all */
  private let few = 3

  var body: some View {
    if wide {
      ScrollView { content.padding(12) }
    } else {
      content.padding(.horizontal, 12).padding(.vertical, 8)
    }
  }

  private var content: some View {
    let all = wide || m.allDatesOpen
    let shown = all ? m.upcomingDates : Array(m.upcomingDates.prefix(few))
    let rest = m.upcomingDates.count - shown.count
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text(L("다가오는 일정", "Coming up")).font(fs(.body).weight(.bold))
        Text("\(m.upcomingDates.count)").font(fs(.caption).monospacedDigit()).foregroundStyle(.secondary)
        Spacer()
        if !wide && (rest > 0 || m.allDatesOpen) && (m.upcomingDates.count > few || !m.pastDates.isEmpty) {
          Button { m.allDatesOpen.toggle() } label: {
            Text(m.allDatesOpen ? L("접기", "Fewer") : L("\(rest)개 더", "\(rest) more")).font(fs(.caption))
          }
          .buttonStyle(.borderless)
        }
        Button { m.dateEditing = .add } label: { Image(systemName: "plus") }
          .buttonStyle(.borderless)
          .font(fs(.caption))
          .help(L("일정 추가", "Add a date"))
      }
      if m.dateEditing == .add {
        // on the day picked in the calendar, when it is one still to come
        DateEditor(nil, today: m.viewDay.flatMap { $0 > m.real.today ? $0 : nil } ?? m.real.today, save: { m.submitDate(nil, text: $0, day: $1, endDay: $2, notes: $3) }, cancel: { m.dateEditing = nil })
      }
      if m.upcomingDates.isEmpty && m.dateEditing != .add {
        Text(L("적어 둔 일정이 없습니다. ＋ 로 마감이나 발표 날을 적어 보세요.", "No dates yet. Put a deadline or a talk here with ＋."))
          .font(fs(.callout)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      ForEach(shown) { d in row(d) }
      if all && !m.pastDates.isEmpty {
        Button { m.pastDatesOpen.toggle() } label: {
          HStack(spacing: 4) {
            Image(systemName: m.pastDatesOpen ? "chevron.down" : "chevron.right").font(fs(.caption2))
            Text(L("지난 일정 \(m.pastDates.count)", "Past \(m.pastDates.count)")).font(fs(.caption))
          }
          .foregroundStyle(.secondary)
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
        if m.pastDatesOpen { ForEach(m.pastDates) { d in row(d) } }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  @ViewBuilder private func row(_ d: KeyDate) -> some View {
    if m.dateEditing == .edit(d.id) {
      DateEditor(d, today: m.real.today, save: { m.submitDate(d, text: $0, day: $1, endDay: $2, notes: $3) }, cancel: { m.dateEditing = nil })
    } else {
      let c = countdownLabel(countdown(d, today: m.real.today))
      let over = d.endDay < m.real.today
      // the day picked in the calendar: the dates on it stand out
      let picked = m.viewDay.map { d.covers($0) } ?? false
      let notesOpen = m.openDateNotes.contains(d.id) && !d.notes.isEmpty
      VStack(alignment: .leading, spacing: 3) {
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Circle().fill(kindColors[d.color % kindColors.count]).frame(width: sz(7), height: sz(7)).opacity(over ? 0.4 : 1).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
        Text(c.text).font(fs(.callout).weight(.semibold).monospacedDigit()).foregroundStyle(c.color).fixedSize()
          .frame(minWidth: wide ? sz(38) : nil, alignment: .leading)
        if wide {
          VStack(alignment: .leading, spacing: 1) {
            Text(inline(d.text)).foregroundStyle(over ? Color.secondary : Color.primary).fixedSize(horizontal: false, vertical: true)
            Text(dateSpanLabel(d)).font(fs(.caption).monospacedDigit()).foregroundStyle(.secondary)
          }
        } else {
          Text(inline(d.text)).foregroundStyle(over ? Color.secondary : Color.primary).lineLimit(1).truncationMode(.tail)
          Text(dateSpanLabel(d)).font(fs(.caption).monospacedDigit()).foregroundStyle(.secondary).fixedSize()
        }
        if !d.notes.isEmpty {
          Button {
            if notesOpen { m.openDateNotes.remove(d.id) } else { m.openDateNotes.insert(d.id) }
          } label: {
            Image(systemName: notesOpen ? "note.text" : "note").font(fs(.caption))
          }
          .buttonStyle(.borderless)
          .help(L("메모 보기/접기", "Show or hide the notes"))
        }
        Spacer(minLength: 0)
      }
      if notesOpen {
        Text(inline(d.notes))
          .font(fs(.callout))
          .foregroundStyle(.secondary)
          .textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.leading, sz(7) + 6)
      }
      }
      .padding(.horizontal, 4)
      .padding(.vertical, 2)
      .background(RoundedRectangle(cornerRadius: 5).fill(Color.accentColor.opacity(picked ? 0.14 : 0)))
      .padding(.horizontal, -4)
      .contentShape(Rectangle())
      .onTapGesture(count: 2) { m.dateEditing = .edit(d.id) }
      .onTapGesture { m.pick(d.day) }
      .contextMenu {
        Button(L("수정", "Edit")) { m.dateEditing = .edit(d.id) }
        Button(L("삭제", "Delete"), role: .destructive) { m.deleteDate(d) }
      }
      .help(L("눌러서 달력에서 보기 · 더블클릭해서 고치기 · 오른쪽 클릭해서 삭제", "Click to see it in the calendar · double-click to edit · right-click to delete"))
    }
  }
}

/** The form for a date: what it is, its day, and a last day when it runs over several. */
struct DateEditor: View {
  @State var text: String
  @State var date: Date
  @State var ranged: Bool
  @State var endDate: Date
  @State var notes: String
  let isNew: Bool
  let save: (_ text: String, _ day: String, _ endDay: String?, _ notes: String) -> Void
  let cancel: () -> Void
  @FocusState private var focused: Bool

  init(_ d: KeyDate?, today: String, save: @escaping (String, String, String?, String) -> Void, cancel: @escaping () -> Void) {
    _text = State(initialValue: d?.text ?? "")
    _notes = State(initialValue: d?.notes ?? "")
    _date = State(initialValue: dateOf(d?.day ?? today))
    _ranged = State(initialValue: d.map { $0.endDay != $0.day } ?? false)
    _endDate = State(initialValue: dateOf(d?.endDay ?? today))
    isNew = d == nil
    self.save = save
    self.cancel = cancel
  }

  private func submit() { save(text, localDate(date), ranged ? localDate(endDate) : nil, notes) }

  private func label(_ s: String) -> some View {
    Text(s).font(fs(.caption)).foregroundStyle(.secondary).frame(width: sz(44), alignment: .leading)
  }

  private func picker(_ d: Binding<Date>) -> some View {
    DayField(date: d, submit: submit)
  }

  var body: some View {
    FormCard {
      TextField("", text: $text)
        .textFieldStyle(.plain)
        .font(fs(.body))
        .hint(L("무슨 일정인지 (예: 학회 초록 마감)", "What it is (e.g. abstract due)"), show: text.isEmpty, font: fs(.body))
        .focused($focused)
        .onSubmit(submit)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
      Divider()
      VStack(alignment: .leading, spacing: 5) {
        HStack(alignment: .center, spacing: 8) {
          label(ranged ? L("시작", "From") : L("날짜", "Day"))
          picker($date)
          Spacer(minLength: 0)
        }
        HStack(alignment: .center, spacing: 8) {
          label(L("끝", "To"))
          if ranged {
            picker($endDate)
            Button { ranged = false } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }
              .buttonStyle(.plain)
              .help(L("하루짜리로", "Make it one day"))
          } else {
            Button {
              // a last day starts out as the day after the first
              if endDate <= date { endDate = dateOf(shiftDay(localDate(date), 1)) }
              ranged = true
            } label: {
              Label(L("여러 날이면 끝나는 날", "A last day, if it runs over several"), systemImage: "calendar")
                .font(fs(.callout))
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
          }
          Spacer(minLength: 0)
        }
        // notes: as many lines as they take (Return saves, Shift-Return starts a new line)
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          label(L("메모", "Notes"))
          TextField("", text: $notes, axis: .vertical)
            .lineLimit(1...5)
            .textFieldStyle(.plain)
            .font(fs(.callout))
            .hint(L("장소, 준비할 것 등 (선택)", "Where, what to bring (optional)"), show: notes.isEmpty, font: fs(.callout))
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.secondary.opacity(0.10)))
            .onSubmit(submit)
            .shiftReturnNewLine()
        }
        .padding(.top, 1)
      }
      .padding(.horizontal, 10)
      .padding(.vertical, 8)
      Divider()
      HStack(spacing: 8) {
        Text(L("↩ 저장 · ⇧↩ 줄 바꿈", "↩ saves · ⇧↩ new line")).font(fs(.caption2)).foregroundStyle(.tertiary).lineLimit(1)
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
