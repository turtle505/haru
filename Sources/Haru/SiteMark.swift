// The small mark drawn before a link to a site the list knows (`LinkSite`): GitHub's own, and a symbol for a
// paper or a video call. Drawn here, never fetched: the app does not use the network.
import AppKit
import SwiftUI
import HaruCore

/** The mark and the sliver of space after it, as text, so it sits in the line and wraps with it. */
func siteMark(_ site: LinkSite) -> Text {
  let mark: Text
  switch site {
  case .github: mark = Text(Image(nsImage: githubMark(sz(11)))).baselineOffset(-sz(1))
  case .paper: mark = Text(Image(systemName: "doc.text"))
  case .meeting: mark = Text(Image(systemName: "video"))
  }
  return (mark + Text("\u{2009}")).foregroundStyle(accent)
}

/** GitHub's mark (16 × 16), the one command after another of its outline: a start, relative curves, the rim. */
private let githubOutline: [CGFloat] = [
  0, 3.54, 2.29, 6.53, 5.47, 7.59, 0.4, 0.07, 0.55, -0.17, 0.55, -0.38, 0, -0.19, -0.01, -0.82, -0.01, -1.49,
  -2.01, 0.37, -2.53, -0.49, -2.69, -0.94, -0.09, -0.23, -0.48, -0.94, -0.82, -1.13, -0.28, -0.15, -0.68, -0.52, -0.01, -0.53,
  0.63, -0.01, 1.08, 0.58, 1.23, 0.82, 0.72, 1.21, 1.87, 0.87, 2.33, 0.66, 0.07, -0.52, 0.28, -0.87, 0.51, -1.07,
  -1.78, -0.2, -3.64, -0.89, -3.64, -3.95, 0, -0.87, 0.31, -1.59, 0.82, -2.15, -0.08, -0.2, -0.36, -1.02, 0.08, -2.12,
  0, 0, 0.67, -0.21, 2.2, 0.82, 0.64, -0.18, 1.32, -0.27, 2, -0.27, 0.68, 0, 1.36, 0.09, 2, 0.27,
  1.53, -1.04, 2.2, -0.82, 2.2, -0.82, 0.44, 1.1, 0.16, 1.92, 0.08, 2.12, 0.51, 0.56, 0.82, 1.27, 0.82, 2.15,
  0, 3.07, -1.87, 3.75, -3.65, 3.95, 0.29, 0.25, 0.54, 0.73, 0.54, 1.48, 0, 1.07, -0.01, 1.93, -0.01, 2.2,
  0, 0.21, 0.15, 0.46, 0.55, 0.38,
]

private var githubMarks: [CGFloat: NSImage] = [:]

/** The mark `side` points square, as a template: it takes the colour of the text it stands in. */
func githubMark(_ side: CGFloat) -> NSImage {
  if let made = githubMarks[side] { return made }
  let image = NSImage(size: NSSize(width: side, height: side), flipped: true) { _ in
    let k = side / 16
    let path = NSBezierPath()
    // from the left of the rim down and round the inside (the cat), which ends on the rim at the lower right
    var p = CGPoint(x: 0, y: 8)
    path.move(to: CGPoint(x: p.x * k, y: p.y * k))
    for i in stride(from: 0, to: githubOutline.count, by: 6) {
      let n = githubOutline[i..<i + 6].map { $0 }
      path.curve(
        to: CGPoint(x: (p.x + n[4]) * k, y: (p.y + n[5]) * k),
        controlPoint1: CGPoint(x: (p.x + n[0]) * k, y: (p.y + n[1]) * k),
        controlPoint2: CGPoint(x: (p.x + n[2]) * k, y: (p.y + n[3]) * k))
      p = CGPoint(x: p.x + n[4], y: p.y + n[5])
    }
    // then the rim itself, back round the right and over the top to the start
    let from = atan2(p.y - 8, p.x - 8)
    for step in 1...48 {
      let t = from - (from + .pi) * CGFloat(step) / 48
      path.line(to: CGPoint(x: (8 + 8 * cos(t)) * k, y: (8 + 8 * sin(t)) * k))
    }
    path.close()
    NSColor.black.setFill()
    path.fill()
    return true
  }
  image.isTemplate = true
  githubMarks[side] = image
  return image
}
