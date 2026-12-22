// 하루: today's to-dos in the menu bar.
import AppKit
import HaruCore

/** Where the list is kept. HARU_DB points somewhere else (for trying things out without touching the real list). */
func databasePath() throws -> String {
  if let p = ProcessInfo.processInfo.environment["HARU_DB"], !p.isEmpty { return p }
  let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true).appendingPathComponent("Haru")
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  return dir.appendingPathComponent("todos.db").path
}

let args = Array(CommandLine.arguments.dropFirst())
// `Haru icon <out.png>`: the app icon as a picture, for scripts/build-app.sh
if args.first == "icon", args.count >= 2 {
  do { try writeIcon(to: args[1]) } catch {
    FileHandle.standardError.write("\(error.localizedDescription)\n".data(using: .utf8)!)
    exit(1)
  }
  exit(0)
}
// `Haru toggle`: opens or closes the menu bar panel of the Haru that is running
if args.first == "toggle" {
  DistributedNotificationCenter.default().postNotificationName(toggleNote, object: nil, userInfo: nil, deliverImmediately: true)
  exit(0)
}
if args.first == "path" {
  print((try? databasePath()) ?? "")
  exit(0)
}

// `Haru snapshot <out.png> [history] [drop=<text>@<y>]`: draws the panel into a picture without showing it (for
// looking at a change). `drop=` acts out dragging the item or group with that text to height y of the list: the
// first picture shows the line, a second one (`<out>.after.png`) the list after letting go.
if args.first == "snapshot", args.count >= 2 {
  do { try snapshot(to: args[1], history: args.contains("history"), drop: args.dropFirst(2).first { $0.hasPrefix("drop=") }.map { String($0.dropFirst(5)) }) } catch {
    FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
    exit(1)
  }
  exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
// a menu bar app: no Dock icon, no app menu on screen
app.setActivationPolicy(.accessory)
app.run()
