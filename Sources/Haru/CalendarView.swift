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

/** One date's piece of bar in a day's cell: where it starts and ends the bar is rounded, elsewhere it runs on. */
struct BarPiece {
  let color: Color
  let starts: Bool
  let ends: Bool
  /** the name, on the first day of the bar in this week, and how many days it has to itself from there */
  var label: String?
  var span = 1
}

struct CalendarView: View {
  @ObservedObject var m: Model
  /** draw the dates to keep in mind as bars under the days (the window does, the menu bar panel does not) */
  var showDates = false

  /** What the date on one line of a day's cell looks like there. */
  private func piece(_ d: KeyDate, day: String, week: [String]) -> BarPiece {
    let from = max(d.day, week[0]), to = min(d.endDay, week[week.count - 1])
    let span = carryDays(from, to) + 1
    return BarPiece(color: dateColor(d.color), starts: d.day == day, ends: d.endDay == day,
                    label: day == from ? d.text : nil, span: span)
  }

  private func cell(_ day: String, week: [String], inWeek: [KeyDate], lanes: [Int64: Int], lines: Int, month: String, today: String, selected: String) -> DayCell {
    let on = inWeek.filter { $0.covers(day) }
    var bars: [BarPiece?]?
    if showDates {
      bars = (0..<lines).map { lane in on.first { lanes[$0.id] == lane }.map { piece($0, day: day, week: week) } }
    }
    let more = on.contains { (lanes[$0.id] ?? 0) >= 3 }
    return DayCell(day: day, inMonth: monthOf(day) == month, isToday: day == today, isSelected: day == selected, past: day < today, count: m.monthData[day],
                   bars: bars, more: more, names: on.map { $0.time.isEmpty ? $0.text : "\($0.time) \($0.text)" }.joined(separator: "\n"), column: week.firstIndex(of: day) ?? 0) { m.pick(day) }
  }

  private var weekdays: [String] {
    var c = Calendar.current
    c.locale = displayLocale()
    return c.veryShortWeekdaySymbols // Sunday first, as the grid is
  }

  var body: some View {
    let month = m.month
    let today = m.real.today
    let selected = m.viewDay ?? today
    let grid = monthGrid(month)
    // the dates that touch this month's grid, each on its line
    let inGrid = showDates ? (m.upcomingDates + m.pastDates).filter { d in grid.first?.first.map { d.endDay >= $0 } ?? false && grid.last?.last.map { d.day <= $0 } ?? false } : []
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
        ForEach(grid, id: \.self) { week in
          // each week lays its dates out afresh, on as many lines as it needs (three at most; a day with more
          // says so with a +), so a week with none keeps its height
          let inWeek = inGrid.filter { $0.endDay >= week[0] && $0.day <= week[week.count - 1] }
          let lanes = dateLanes(inWeek)
          let lines = min(3, (lanes.values.max() ?? -1) + 1)
          GridRow {
            ForEach(week, id: \.self) { day in
              cell(day, week: week, inWeek: inWeek, lanes: lanes, lines: lines, month: month, today: today, selected: selected)
            }
          }
        }
      }
    }
    // its own height, whatever else wants room: squeezed, a week with bars runs into the ones beside it
    .fixedSize(horizontal: false, vertical: true)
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
  /** the dates on this day, one to a line (nil = no bar there); nil when the calendar draws no dates */
  var bars: [BarPiece?]?
  /** more dates on this day than there are lines */
  var more = false
  var names = ""
  /** its place in the week, 0 first */
  var column = 0
  let pick: () -> Void

  /**
   * A piece of a date's bar, thick enough to carry the date's name: it reaches the cell's edges (and the gap to
   * the next cell) where the date runs on. The name is written from the bar's first cell in the week over the
   * ones that follow; a date of one day has its one cell, so a long name is cut short there.
   */
  private func bar(_ p: BarPiece?) -> some View {
    let r: CGFloat = 3
    let starts = p?.starts == true, ends = p?.ends == true
    return UnevenRoundedRectangle(topLeadingRadius: starts ? r : 0, bottomLeadingRadius: starts ? r : 0, bottomTrailingRadius: ends ? r : 0, topTrailingRadius: ends ? r : 0)
      .fill(p?.color ?? Color.clear)
      .padding(.leading, starts ? 1 : -1)
      .padding(.trailing, ends ? 1 : -1)
      .frame(height: sz(11))
      .overlay(alignment: .leading) {
        if let p, let label = p.label {
          GeometryReader { g in
            // as wide as the days it runs over in this week (the cells are 2 apart), less a little at each end
            Text(label)
              .font(.system(size: sz(8.5), weight: .medium))
              .foregroundStyle(.white)
              .lineLimit(1)
              .truncationMode(.tail)
              .frame(width: max(0, g.size.width * CGFloat(p.span) + 2 * CGFloat(p.span - 1) - 7), height: g.size.height, alignment: .leading)
              .offset(x: 4)
          }
          .allowsHitTesting(false)
        }
      }
  }

  var body: some View {
    Button(action: pick) {
      VStack(spacing: 0) {
        Text(String(Int(day.suffix(2)) ?? 0))
          .font(fs(.caption).weight(isToday ? .bold : .regular))
          .foregroundStyle(isToday ? Color.white : (past ? Color.secondary : Color.primary))
          // a disc behind the number and nothing round the cell: filled for today, faint for another day picked
          .frame(minWidth: sz(18), minHeight: sz(18))
          .background { if isToday { Circle().fill(Color.accentColor) } else if isSelected { Circle().fill(Color.accentColor.opacity(0.22)) } }
          .opacity(inMonth ? 1 : 0.35)
          .overlay(alignment: .trailing) {
            if more { Text("+").font(.system(size: sz(8), weight: .bold)).foregroundStyle(.secondary).fixedSize().offset(x: sz(9)) }
          }
        // the dates on this day, right under its number: a bar each, running on into the next day's
        if let bars, !bars.isEmpty {
          VStack(spacing: 1.5) {
            ForEach(Array(bars.enumerated()), id: \.offset) { _, p in bar(p) }
          }
          .padding(.top, 1)
          .help(names)
        }
        // planned (a day to come) or finished (a day gone by)
        Group {
          if let c = count, c.planned > 0 {
            Text("\(c.planned)").foregroundStyle(Color.secondary).help(L("예정 \(c.planned)개", "\(c.planned) planned"))
          } else if let c = count, c.done > 0 {
            Text("✓\(c.done)").foregroundStyle(Color.secondary.opacity(0.75)).help(L("완료 \(c.done)개", "\(c.done) finished"))
          } else {
            Text(" ")
          }
        }
        .font(.system(size: sz(9)))
        .opacity(inMonth ? 1 : 0.35)
      }
      // room under a week that has bars, so its counts are not read as the next week's
      .padding(.bottom, bars?.isEmpty == false ? 5 : 0)
      .frame(maxWidth: .infinity, minHeight: sz(30))
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    // a name written over the cells that follow is not painted over by them: the earlier day is on top
    .zIndex(bars?.contains { $0?.label != nil } == true ? Double(10 - column) : 0)
  }
}
