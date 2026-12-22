// The month calendar: a count under each day (finished on it, or planned for it), today and the day in view marked.
import SwiftUI
import HaruCore

/** The way back to today: filled with the accent colour while another day or month is in view, quiet otherwise. */
struct TodayButton: View {
  let label: String
  let strong: Bool
  let action: () -> Void
  var body: some View {
    Button(action: action) {
      HStack(spacing: 3) {
        Image(systemName: "arrow.uturn.backward").font(fs(.caption2).weight(.semibold))
        Text(label).font(fs(.caption).weight(.semibold))
      }
      .foregroundStyle(strong ? Color.white : Color.accentColor)
      .padding(.horizontal, 8)
      .padding(.vertical, 3)
      .background(Capsule().fill(strong ? Color.accentColor : Color.accentColor.opacity(0.14)))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}

struct CalendarView: View {
  @ObservedObject var m: Model

  private var weekdays: [String] {
    var c = Calendar.current
    c.locale = displayLocale()
    return c.veryShortWeekdaySymbols // Sunday first, as the grid is
  }

  var body: some View {
    let month = m.month
    let today = m.real.today
    let selected = m.viewDay ?? today
    VStack(spacing: 4) {
      HStack {
        Button { m.shiftCalendar(-1) } label: { Image(systemName: "chevron.left") }
          .help(L("이전 달", "Previous month"))
        Spacer()
        Text(monthLabel(month)).font(fs(.subheadline).weight(.semibold))
        Spacer()
        TodayButton(label: L("오늘", "Today"), strong: selected != today || month != String(today.prefix(7))) { m.pick(today) }
        Button { m.shiftCalendar(1) } label: { Image(systemName: "chevron.right") }
          .help(L("다음 달", "Next month"))
      }
      .buttonStyle(.borderless)
      Grid(horizontalSpacing: 2, verticalSpacing: 2) {
        GridRow {
          ForEach(Array(weekdays.enumerated()), id: \.offset) { _, d in
            Text(d).font(fs(.caption2)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
          }
        }
        ForEach(monthGrid(month), id: \.self) { week in
          GridRow {
            ForEach(week, id: \.self) { day in
              DayCell(day: day, inMonth: monthOf(day) == month, isToday: day == today, isSelected: day == selected, past: day < today, count: m.monthData[day]) { m.pick(day) }
            }
          }
        }
      }
    }
    .padding(.horizontal, 12)
    .padding(.bottom, 8)
  }
}

private struct DayCell: View {
  let day: String
  let inMonth: Bool
  let isToday: Bool
  let isSelected: Bool
  let past: Bool
  let count: DayCount?
  let pick: () -> Void

  var body: some View {
    Button(action: pick) {
      VStack(spacing: 0) {
        Text(String(Int(day.suffix(2)) ?? 0))
          .font(fs(.caption).weight(isToday ? .bold : .regular))
          .foregroundStyle(isToday ? Color.accentColor : (past ? Color.secondary : Color.primary))
        // planned (a day to come) or finished (a day gone by)
        Group {
          if let c = count, c.planned > 0 {
            Text("\(c.planned)").foregroundStyle(Color.orange).help(L("예정 \(c.planned)개", "\(c.planned) planned"))
          } else if let c = count, c.done > 0 {
            Text("✓\(c.done)").foregroundStyle(Color.green).help(L("완료 \(c.done)개", "\(c.done) finished"))
          } else {
            Text(" ")
          }
        }
        .font(.system(size: sz(9)))
      }
      .frame(maxWidth: .infinity, minHeight: sz(30))
      .background(RoundedRectangle(cornerRadius: 5).fill(isSelected ? Color.accentColor.opacity(0.22) : Color.clear))
      .overlay(RoundedRectangle(cornerRadius: 5).stroke(isToday ? Color.accentColor.opacity(0.6) : Color.clear))
      .opacity(inMonth ? 1 : 0.35)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
  }
}
