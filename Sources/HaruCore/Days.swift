// Day and month arithmetic. Days are local YYYY-MM-DD strings and months YYYY-MM; the maths counts whole days
// from 1970-01-01 on the civil calendar, so no time zone or daylight-saving change can shift a date.
import Foundation

private func pad(_ n: Int) -> String { n < 10 ? "0\(n)" : "\(n)" }

/** Days from 1970-01-01 to a civil date (months and days out of range roll over, as in `Date.UTC`). */
func daysFromCivil(_ year: Int, _ month: Int, _ day: Int) -> Int {
  // bring the month into 1...12 first
  let m0 = month - 1
  let y = year + Int((Double(m0) / 12).rounded(.down))
  let m = ((m0 % 12) + 12) % 12 + 1
  let yy = m <= 2 ? y - 1 : y
  let era = (yy >= 0 ? yy : yy - 399) / 400
  let yoe = yy - era * 400
  let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  return era * 146_097 + doe - 719_468 + (day - 1)
}

func civilFromDays(_ z0: Int) -> (year: Int, month: Int, day: Int) {
  let z = z0 + 719_468
  let era = (z >= 0 ? z : z - 146_096) / 146_097
  let doe = z - era * 146_097
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let d = doy - (153 * mp + 2) / 5 + 1
  let m = mp < 10 ? mp + 3 : mp - 9
  return (yoe + era * 400 + (m <= 2 ? 1 : 0), m, d)
}

private func iso(_ n: Int) -> String {
  let c = civilFromDays(n)
  return "\(String(format: "%04d", c.year))-\(pad(c.month))-\(pad(c.day))"
}

/** Whether a string has the shape YYYY-MM-DD. */
public func isDay(_ s: String) -> Bool {
  let u = Array(s.utf8)
  guard u.count == 10 else { return false }
  for (i, c) in u.enumerated() {
    if i == 4 || i == 7 { if c != UInt8(ascii: "-") { return false } } else if c < 48 || c > 57 { return false }
  }
  return true
}

/** Whether a string has the shape YYYY-MM. */
public func isMonth(_ s: String) -> Bool { isDay(s + "-01") }

/** The number of a day (days since 1970-01-01), nil for anything that is not a real date. */
public func dayNumber(_ day: String) -> Int? {
  guard isDay(day) else { return nil }
  let p = day.split(separator: "-").compactMap { Int($0) }
  guard p.count == 3, (1...12).contains(p[1]), p[2] >= 1 else { return nil }
  let n = daysFromCivil(p[0], p[1], p[2])
  return iso(n) == day ? n : nil
}

/** Whole days from `from` to `to` (both YYYY-MM-DD), never negative. */
public func carryDays(_ from: String, _ to: String) -> Int {
  guard let a = dayNumber(from), let b = dayNumber(to) else { return 0 }
  return max(0, b - a)
}

/** The month a day is in: '2026-12-09' → '2026-12'. */
public func monthOf(_ day: String) -> String { String(day.prefix(7)) }

/** A month `n` months away: ('2026-12', 1) → '2027-01'. */
public func shiftMonth(_ month: String, _ n: Int) -> String {
  let p = month.split(separator: "-").compactMap { Int($0) }
  guard p.count == 2 else { return month }
  return String(iso(daysFromCivil(p[0], p[1] + n, 1)).prefix(7))
}

/** The day `n` days away: ('2026-12-31', 1) → '2027-01-01'. */
public func shiftDay(_ day: String, _ n: Int) -> String {
  guard let d = dayNumber(day) else { return day }
  return iso(d + n)
}

/**
 * The weeks a month's calendar shows, each seven days starting on `weekStart` (0 = Sunday): the first and last
 * week are filled out with the neighbouring months' days, so every row is complete.
 */
public func monthGrid(_ month: String, weekStart: Int = 0) -> [[String]] {
  let p = month.split(separator: "-").compactMap { Int($0) }
  guard p.count == 2 else { return [] }
  let first = daysFromCivil(p[0], p[1], 1)
  let daysIn = daysFromCivil(p[0], p[1] + 1, 1) - first
  // 1970-01-01 was a Thursday
  let weekday = ((first + 4) % 7 + 7) % 7
  let lead = (weekday - weekStart + 7) % 7
  var weeks: [[String]] = []
  var i = -lead
  while i < daysIn {
    weeks.append((0..<7).map { iso(first + i + $0) })
    i += 7
  }
  return weeks
}

/** A moment's local date as YYYY-MM-DD. */
public func localDate(_ d: Date, calendar: Calendar = .current) -> String {
  let c = calendar.dateComponents([.year, .month, .day], from: d)
  return "\(String(format: "%04d", c.year ?? 0))-\(pad(c.month ?? 1))-\(pad(c.day ?? 1))"
}

/**
 * The day of the to-do list at a moment: the local date, except that the hours before `startHour` still belong
 * to the day before (someone working through the night is not moved to a new list at midnight).
 */
public func todoDay(_ now: Date, startHour: Int = 0, calendar: Calendar = .current) -> String {
  localDate(now.addingTimeInterval(-Double(startHour) * 3600), calendar: calendar)
}

/** A day's local midnight, for date pickers and labels. */
public func dateOf(_ day: String, calendar: Calendar = .current) -> Date {
  let p = day.split(separator: "-").compactMap { Int($0) }
  guard p.count == 3 else { return Date() }
  return calendar.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12)) ?? Date()
}

// ---- typing a day into a field of three parts

public enum DayPart: Hashable { case year, month, day }

/**
 * What a part of a date field holds after a keystroke, and whether it is finished, so that the next part takes the
 * keyboard: a year at four digits, or at two that do not start a whole year (anything but "19" and "20": "27"
 * is 2027, written out), a month or a day at two, or at one that cannot be the first of two (a month from 2, a
 * day from 4). A separator typed after a digit finishes the part too. `fresh` is the first keystroke
 * since the part took the keyboard: a digit typed then replaces what was there, not adds to it.
 */
public func dayPartTyped(_ part: DayPart, was old: String, now new: String, fresh: Bool) -> (text: String, done: Bool) {
  let isDigit: (Character) -> Bool = { ("0"..."9").contains($0) }
  var digits = String(new.filter(isDigit))
  if fresh, !old.isEmpty, digits.count == old.count + 1, digits.hasPrefix(old) { digits = String(digits.suffix(1)) }
  let separated = !digits.isEmpty && new.last.map { !isDigit($0) } == true
  switch part {
  case .year:
    digits = String(digits.prefix(4))
    // the last two digits are enough: the century is this one
    if digits.count <= 2, separated || (digits.count == 2 && digits != "19" && digits != "20") {
      digits = String(format: "%04d", 2000 + (Int(digits) ?? 0))
    }
    return (digits, digits.count == 4 || separated)
  case .month, .day:
    let top = part == .month ? 12 : 31, firstOfTwo = part == .month ? 1 : 3
    digits = String(digits.prefix(2))
    if let n = Int(digits), n > top { digits = String(top) }
    if digits == "00" { digits = "0" }
    let one = digits.count == 1 ? Int(digits) ?? 0 : 0
    return (digits, digits.count == 2 || one > firstOfTwo || (separated && digits != "0"))
  }
}

// ---- and a time of day, as hour and minute

public enum TimePart: Hashable { case hour, minute }

/** The same for the two parts of a time: an hour is finished at two digits or at one from 3, a minute at two or at one from 6. */
public func timePartTyped(_ part: TimePart, was old: String, now new: String, fresh: Bool) -> (text: String, done: Bool) {
  let isDigit: (Character) -> Bool = { ("0"..."9").contains($0) }
  var digits = String(new.filter(isDigit))
  if fresh, !old.isEmpty, digits.count == old.count + 1, digits.hasPrefix(old) { digits = String(digits.suffix(1)) }
  let separated = !digits.isEmpty && new.last.map { !isDigit($0) } == true
  let top = part == .hour ? 23 : 59, firstOfTwo = part == .hour ? 2 : 5
  digits = String(digits.prefix(2))
  if let n = Int(digits), n > top { digits = String(top) }
  let one = digits.count == 1 ? Int(digits) ?? 0 : 0
  return (digits, digits.count == 2 || one > firstOfTwo || separated)
}

/** "HH:MM" from two typed parts (no minute is the full hour), "" when both are empty, nil when they make no time. */
public func timeFromParts(_ hour: String, _ minute: String) -> String? {
  if hour.isEmpty && minute.isEmpty { return "" }
  guard let h = Int(hour), (0...23).contains(h) else { return nil }
  let m = minute.isEmpty ? 0 : Int(minute) ?? -1
  guard (0...59).contains(m) else { return nil }
  return String(format: "%02d:%02d", h, m)
}

/** "9:5" or "09:05" as "09:05"; "" stays ""; nil for what is no time of day. */
public func cleanTime(_ s: String) -> String? {
  let t = s.trimmingCharacters(in: .whitespaces)
  if t.isEmpty { return "" }
  let parts = t.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
  guard parts.count == 2, !parts[0].isEmpty, parts.allSatisfy({ $0.count <= 2 && $0.allSatisfy { ("0"..."9").contains($0) } }) else { return nil }
  return timeFromParts(parts[0], parts[1])
}

/** The day three typed parts make, a day past the month's end taken as its last one; nil while they make none. */
public func dayFromParts(_ year: String, _ month: String, _ day: String) -> String? {
  // a year left at one or two digits ("20", walked away from) is of this century
  let year = (1...2).contains(year.count) && Int(year) != nil ? String(2000 + (Int(year) ?? 0)) : year
  guard year.count == 4, let y = Int(year), y > 0, let m = Int(month), (1...12).contains(m), let d = Int(day), d >= 1 else { return nil }
  let ym = String(format: "%04d-%02d", y, m)
  let last = Int(shiftDay(shiftMonth(ym, 1) + "-01", -1).suffix(2)) ?? 28
  return ym + String(format: "-%02d", min(d, last))
}
