// The panel under the menu bar icon. It is a panel that takes the keyboard without making Haru the active app,
// so opening it brings nothing else of Haru's forward (its ordinary window stays where it is, behind other apps
// if that is where it was) and closing it leaves you in the app you were in.
import AppKit
import SwiftUI

final class MenuPanel: NSPanel {
  var onClose: (() -> Void)?

  init(content: NSView) {
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    isFloatingPanel = true
    level = .popUpMenu
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    isMovable = false
    // rounded corners: the window itself is clear, the list is clipped to the shape
    content.wantsLayer = true
    content.layer?.cornerRadius = 10
    content.layer?.masksToBounds = true
    content.layer?.borderWidth = 0.5
    content.layer?.borderColor = NSColor.separatorColor.cgColor
    contentView = content
  }

  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }

  /** Esc, when no form in the list took it */
  override func cancelOperation(_ sender: Any?) { onClose?() }

  /** Puts the panel just under `anchor` (the menu bar icon's own window), kept inside the screen. */
  func place(under anchor: NSRect, size: NSSize, on screen: NSScreen?) {
    var x = anchor.midX - size.width / 2
    if let v = screen?.visibleFrame { x = min(max(x, v.minX + 6), v.maxX - size.width - 6) }
    setFrame(NSRect(x: x.rounded(), y: (anchor.minY - size.height - 4).rounded(), width: size.width, height: size.height), display: true)
    invalidateShadow()
  }
}
