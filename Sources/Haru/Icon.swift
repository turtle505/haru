import AppKit

/** The app's icon, drawn here: a white check mark on a green square. `Haru icon <out.png>` writes it for the bundle. */
func appIcon() -> NSImage {
  NSImage(size: NSSize(width: 512, height: 512), flipped: false) { _ in
    let box = NSRect(x: 50, y: 50, width: 412, height: 412)
    let path = NSBezierPath(roundedRect: box, xRadius: 92, yRadius: 92)
    NSGradient(starting: NSColor(red: 0.36, green: 0.82, blue: 0.62, alpha: 1), ending: NSColor(red: 0.10, green: 0.62, blue: 0.48, alpha: 1))?.draw(in: path, angle: -90)
    let conf = NSImage.SymbolConfiguration(pointSize: 230, weight: .semibold).applying(.init(paletteColors: [.white]))
    if let sym = NSImage(systemSymbolName: "checkmark", accessibilityDescription: nil)?.withSymbolConfiguration(conf) {
      let s = sym.size
      sym.draw(in: NSRect(x: 256 - s.width / 2, y: 256 - s.height / 2, width: s.width, height: s.height))
    }
    return true
  }
}

/** Writes the icon as a 1024-pixel PNG. */
func writeIcon(to path: String) throws {
  let px = 1024
  guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
                                   hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let ctx = NSGraphicsContext(bitmapImageRep: rep) else { throw CocoaError(.fileWriteUnknown) }
  rep.size = NSSize(width: px, height: px)
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = ctx
  appIcon().draw(in: NSRect(x: 0, y: 0, width: px, height: px))
  NSGraphicsContext.restoreGraphicsState()
  guard let data = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
  try data.write(to: URL(fileURLWithPath: path))
}
