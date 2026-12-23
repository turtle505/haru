// Text size. macOS does not scale an app's text for it, so every font in the panel is asked for through `fs`,
// which multiplies the system's sizes by the scale chosen in the menu.
import SwiftUI

/** 1 = the system's sizes. Set by `Model.textScale`; read whenever a view is drawn. */
var textScale: CGFloat = 1

enum TextStyle {
  case headline, body, callout, subheadline, caption, caption2

  /** the size macOS gives the style */
  var points: CGFloat {
    switch self {
    case .headline, .body: return 13
    case .callout: return 12
    case .subheadline: return 11
    case .caption, .caption2: return 10
    }
  }
}

func fs(_ style: TextStyle) -> Font {
  .system(size: (style.points * textScale).rounded(), weight: style == .headline ? .bold : .regular)
}

/** A length that grows with the text (a checkbox's width, an indent). */
func sz(_ n: CGFloat) -> CGFloat { (n * textScale).rounded() }

/**
 * the app's own blue for today, the day picked and a ticked box: quieter than the system accent, which shouts
 * beside the dates' muted colours
 */
let accent = Color(red: 0.31, green: 0.49, blue: 0.80)

/** the colour of a to-do marked as a must: an orange red that reads on a light and on a dark window */
let mustColor = Color(red: 0.93, green: 0.34, blue: 0.18)

/** the sizes offered in the menu */
let textScales: [(scale: Double, ko: String, en: String)] = [
  (0.9, "작게", "Small"), (1.0, "보통", "Normal"), (1.15, "크게", "Large"), (1.3, "더 크게", "Larger"), (1.5, "아주 크게", "Largest"),
]
