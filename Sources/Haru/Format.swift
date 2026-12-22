import Foundation
import SwiftUI
import HaruCore

/** `**bold**`, `code`, links: inline Markdown only, line breaks kept. Anything that does not parse is shown as typed. */
func inline(_ s: String) -> AttributedString {
  (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
}

private func formatted(_ day: String, _ template: String) -> String {
  let f = DateFormatter()
  f.locale = displayLocale()
  f.setLocalizedDateFormatFromTemplate(template)
  return f.string(from: dateOf(day))
}

/** "12. 22. (화)" / "Tue, 12/22" */
func dayLabel(_ day: String) -> String { formatted(day, "MdE") }
/** "12. 22." / "12/22" */
func shortDay(_ day: String) -> String { formatted(day, "Md") }
/** "2026년 12월 22일 (화)" */
func longDay(_ day: String) -> String { formatted(day, "yMMMMdE") }
/** "2026년 12월" */
func monthLabel(_ month: String) -> String { formatted("\(month)-01", "yMMMM") }

func clock(_ ms: Int64) -> String {
  let f = DateFormatter()
  f.dateFormat = "HH:mm"
  return f.string(from: Date(timeIntervalSince1970: Double(ms) / 1000))
}

/** done and total of a list, sub-items counted */
func tally(_ items: [TodoItem]) -> (done: Int, total: Int) {
  items.reduce((0, 0)) { acc, it in
    let kids = tally(it.children)
    return (acc.0 + (it.done ? 1 : 0) + kids.done, acc.1 + 1 + kids.total)
  }
}

/** For a date field: year, month, day in that order in either language (2026. 9. 1. or 2026-09-01), never month first. */
func dateFieldLocale() -> Locale { Locale(identifier: prefersKorean ? "ko_KR" : "en_SE") }
