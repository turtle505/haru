import Foundation
import SwiftUI
import HaruCore

/**
 * A line of text or notes as it is drawn: `**bold**`, `code` and links (inline Markdown only, line breaks kept),
 * with a web address typed as it is made a link too, and the mark of its site before a link to GitHub, a paper
 * or a video call. Anything that does not parse is shown as typed.
 */
func inline(_ s: String) -> Text {
  guard var a = try? AttributedString(markdown: autolinked(s), options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)) else { return Text(s) }
  let links = a.runs.compactMap { run in run.link.map { (run.range, $0) } }
  if links.isEmpty { return Text(a) }
  // where a mark goes: before the first run of each link to a site that has one
  var marks: [(AttributedString.Index, LinkSite)] = []
  var last: (end: AttributedString.Index, url: URL)?
  for (range, url) in links {
    a[range].foregroundColor = accent
    a[range].underlineStyle = Text.LineStyle(pattern: .solid, color: accent.opacity(0.45))
    if last?.end != range.lowerBound || last?.url != url, let site = linkSite(url.absoluteString) { marks.append((range.lowerBound, site)) }
    last = (range.upperBound, url)
  }
  var out = Text("")
  var from = a.startIndex
  for (at, site) in marks {
    out = out + Text(AttributedString(a[from..<at])) + siteMark(site)
    from = at
  }
  return out + Text(AttributedString(a[from...]))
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
