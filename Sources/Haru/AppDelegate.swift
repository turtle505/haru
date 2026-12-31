import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI
import HaruCore

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private var statusItem: NSStatusItem!
  private var panel: MenuPanel!
  private var panelHost: NSHostingView<PopoverPanel>!
  /** when the panel last closed because the keyboard went elsewhere (a click on the icon does that too) */
  private var panelLostKey = Date.distantPast
  private var model: Model!
  private var window: NSWindow?
  private var timer: Timer?
  private var hotKey: HotKey?

  func applicationDidFinishLaunching(_ note: Notification) {
    applyLanguage()
    do {
      let hour = UserDefaults.standard.object(forKey: Keys.dayStart) as? Int ?? 4
      model = try Model(todos: Todos(store: Store(path: databasePath()), dayStartHour: hour))
    } catch {
      let a = NSAlert()
      a.messageText = L("할 일 목록을 열 수 없습니다.", "The to-do list could not be opened.")
      a.informativeText = error.localizedDescription
      NSApp.activate(ignoringOtherApps: true)
      a.runModal()
      NSApp.terminate(nil)
      return
    }
    NSApp.mainMenu = mainMenu()

    statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    if let b = statusItem.button {
      b.image = NSImage(systemSymbolName: "checklist", accessibilityDescription: L("하루", "Haru"))
      b.imagePosition = .imageLeading
      b.target = self
      b.action = #selector(togglePanel)
    }
    panelHost = NSHostingView(rootView: PopoverPanel(m: model))
    panel = MenuPanel(content: panelHost)
    panel.onClose = { [weak self] in self?.closePanel() }
    // a click anywhere else, or another app coming forward, puts it away
    NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: panel, queue: .main) { [weak self] _ in
      guard let self, self.panel.isVisible else { return }
      self.panelLostKey = Date()
      self.closePanel()
    }
    // `Haru toggle` from a terminal or a script does what the shortcut does
    DistributedNotificationCenter.default().addObserver(forName: toggleNote, object: nil, queue: .main) { [weak self] _ in self?.togglePanel() }
    model.sizeChanged = { [weak self] in DispatchQueue.main.async { self?.placePanel() } }

    model.onChange = { [weak self] in self?.updateTitle() }
    model.openWindow = { [weak self] in self?.showWindow() }
    model.closePanel = { [weak self] in self?.closePanel() }
    model.onTopChanged = { [weak self] in self?.applyOnTop() }
    model.dockChanged = { [weak self] in self?.applyDock() }
    NSApp.applicationIconImage = appIcon()
    applyDock()
    updateTitle()
    // the window was open when the app last quit: it is part of the desk, put it back
    if UserDefaults.standard.bool(forKey: Keys.windowOpen) { showWindow(activate: false) }

    // the list rolls over when the day changes, even if nothing is clicked
    timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in self?.model.poll() }
    model.shortcutChanged = { [weak self] in self?.applyShortcut() }
    applyShortcut()
  }

  /** The number of open items beside the icon; nothing when the list is clear. */
  private func updateTitle() {
    let n = model.openCount
    statusItem.button?.title = n > 0 ? " \(n)" : ""
  }

  /** The shortcut chosen in the menu, from anywhere. */
  private func applyShortcut() {
    hotKey = nil // let go of the old one first
    guard let s = Shortcut.named(model.shortcut) else { return }
    hotKey = HotKey(keyCode: s.keyCode, modifiers: s.modifiers) { [weak self] in self?.hotKeyPressed() }
    if hotKey == nil { model.say(L("\(s.label)는 다른 앱이 쓰고 있어 등록하지 못했습니다.", "\(s.label) is taken by another app.")) }
  }

  /** The shortcut opens and closes the menu bar panel, whether or not the window is open. */
  private func hotKeyPressed() { togglePanel() }

  @objc func togglePanel() {
    if panel.isVisible { return closePanel() }
    // the click on the icon that took the keyboard away has just closed it: that click was meant to close
    if Date().timeIntervalSince(panelLostKey) < 0.25 { return }
    // the menu bar panel always opens on today's list
    model.tab = .today
    model.refresh()
    placePanel()
    // key without activating the app: none of its other windows comes forward
    panel.makeKeyAndOrderFront(nil)
  }

  private func placePanel() {
    guard let anchor = statusItem.button?.window else { return }
    panelHost.layoutSubtreeIfNeeded()
    panel.place(under: anchor.frame, size: panelHost.fittingSize, on: anchor.screen)
  }

  private func closePanel() {
    if !panel.isVisible { return }
    panel.orderOut(nil)
    model.closeEditors()
  }

  /** The same list in an ordinary window that stays open. */
  private func showWindow(activate: Bool = true) {
    closePanel()
    if window == nil {
      let w = NSWindow(contentViewController: NSHostingController(rootView: PanelView(m: model, inWindow: true).frame(minWidth: 380, minHeight: 420)))
      w.title = L("하루", "Haru")
      w.setContentSize(NSSize(width: 440, height: 680))
      w.isReleasedWhenClosed = false
      w.setFrameAutosaveName("haru-window")
      w.delegate = self
      window = w
      applyOnTop()
    }
    model.refresh()
    UserDefaults.standard.set(true, forKey: Keys.windowOpen)
    applyDock(windowOpen: true)
    if activate {
      NSApp.activate(ignoringOtherApps: true)
      window?.makeKeyAndOrderFront(nil)
    } else {
      window?.orderFront(nil)
    }
  }

  /** "Keep on top": the window floats above other apps' windows and follows to every desktop. */
  private func applyOnTop() {
    guard let w = window else { return }
    w.level = model.onTop ? .floating : .normal
    w.collectionBehavior = model.onTop ? [.canJoinAllSpaces, .fullScreenAuxiliary] : []
  }

  func windowWillClose(_ notification: Notification) {
    // closed by hand: it stays closed at the next launch (quitting the app does not come through here)
    UserDefaults.standard.set(false, forKey: Keys.windowOpen)
    model.closeEditors()
    DispatchQueue.main.async { [weak self] in self?.applyDock(windowOpen: false) }
  }

  /**
   * In the Dock and the ⌘Tab list, or in the menu bar only. "Show in the Dock" keeps it there all the time;
   * without it the app is there only while its window is open, like any app with a window.
   */
  private func applyDock(windowOpen: Bool? = nil) {
    let open = windowOpen ?? (window?.isVisible ?? false)
    let want: NSApplication.ActivationPolicy = model.showInDock || open ? .regular : .accessory
    if NSApp.activationPolicy() != want { NSApp.setActivationPolicy(want) }
  }

  /** A click on the Dock icon brings the window back. */
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    showWindow()
    return false
  }

  /** Shown only while the window is open (the app is then in the Dock); it is what makes ⌘C ⌘V ⌘X ⌘A ⌘Z work in the fields. */
  private func mainMenu() -> NSMenu {
    let main = NSMenu()
    let appItem = NSMenuItem()
    appItem.submenu = NSMenu()
    appItem.submenu?.addItem(withTitle: L("하루 종료", "Quit Haru"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    main.addItem(appItem)
    let editItem = NSMenuItem()
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
    let redo = edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "z")
    redo.keyEquivalentModifierMask = [.command, .shift]
    edit.addItem(.separator())
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editItem.submenu = edit
    main.addItem(editItem)
    return main
  }
}

/** The language chosen in the menu, or the system's. */
func applyLanguage() {
  switch UserDefaults.standard.string(forKey: Keys.language) {
  case "ko": prefersKorean = true
  case "en": prefersKorean = false
  default: prefersKorean = systemPrefersKorean()
  }
}

/** what `Haru toggle` sends to the running app */
let toggleNote = Notification.Name("app.haru.todo.toggle")

enum Keys {
  static let dayStart = "dayStartHour"
  static let hideDone = "hideDone"
  static let calendar = "calendarOpen"
  /** "ko", "en", or absent = follow the system */
  static let language = "language"
  static let windowOpen = "windowOpen"
  static let onTop = "windowOnTop"
  static let textScale = "textScale"
  /** absent = shown */
  static let dock = "showInDock"
  /** a `Shortcut.id`, or "" for none */
  static let shortcut = "shortcut"
}

/** Start at login, through the system's own list (System Settings › General › Login Items). Only a built .app can be registered. */
enum LoginItem {
  static var available: Bool { Bundle.main.bundleIdentifier != nil }
  static var isOn: Bool { SMAppService.mainApp.status == .enabled }
  static func set(_ on: Bool) throws {
    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
  }
}
