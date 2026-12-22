// One system-wide shortcut, through Carbon's hot key API (it needs no accessibility permission).
import AppKit
import Carbon.HIToolbox

private var hotKeyAction: (() -> Void)?

final class HotKey {
  private var ref: EventHotKeyRef?
  private var handler: EventHandlerRef?

  /** `keyCode` is a kVK_ code, `modifiers` Carbon flags (controlKey, optionKey, cmdKey, shiftKey). */
  init?(keyCode: Int, modifiers: Int, action: @escaping () -> Void) {
    hotKeyAction = action
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    let status = InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
      DispatchQueue.main.async { hotKeyAction?() }
      return noErr
    }, 1, &spec, nil, &handler)
    guard status == noErr else { return nil }
    let id = EventHotKeyID(signature: OSType(0x4841_5255), id: 1) // 'HARU'
    guard RegisterEventHotKey(UInt32(keyCode), UInt32(modifiers), id, GetApplicationEventTarget(), 0, &ref) == noErr else { return nil }
  }

  deinit {
    if let ref { UnregisterEventHotKey(ref) }
    if let handler { RemoveEventHandler(handler) }
  }
}

/** The shortcuts the menu offers; "" is none. The first ones can be pressed with the left hand alone. Other apps
    take some of these (window managers like ⌃⌥), hence a choice. */
struct Shortcut {
  let id: String
  let label: String
  let keyCode: Int
  let modifiers: Int
  static let all = [
    Shortcut(id: "opt-grave", label: "⌥`", keyCode: kVK_ANSI_Grave, modifiers: optionKey),
    Shortcut(id: "opt-space", label: "⌥Space", keyCode: kVK_Space, modifiers: optionKey),
    Shortcut(id: "ctrl-shift", label: "⌃⇧T", keyCode: kVK_ANSI_T, modifiers: controlKey | shiftKey),
    Shortcut(id: "opt-shift", label: "⌥⇧T", keyCode: kVK_ANSI_T, modifiers: optionKey | shiftKey),
    Shortcut(id: "ctrl-opt-cmd", label: "⌃⌥⌘T", keyCode: kVK_ANSI_T, modifiers: controlKey | optionKey | cmdKey),
    Shortcut(id: "ctrl-opt", label: "⌃⌥T", keyCode: kVK_ANSI_T, modifiers: controlKey | optionKey),
  ]
  static let standard = "opt-grave"
  static func named(_ id: String) -> Shortcut? { all.first { $0.id == id } }
}
