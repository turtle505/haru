# CLAUDE.md

Haru (하루): a menu bar app for macOS that keeps a researcher's projects and today's to-dos.

## Commands

```sh
swift build                       # debug build
swift run HaruCheck               # the checks; exits 1 when one fails
./scripts/build-app.sh            # dist/Haru.app (release, ad-hoc signed); --install copies it to ~/Applications
HARU_DB=/tmp/x.db swift run Haru snapshot out.png [history|projects]   # the panel as a PNG, for looking at a UI change
```

This Mac has Command Line Tools only, no Xcode: `swift test` does not work (no XCTest, no Swift Testing), which is why the checks are an executable target. No widgets or app extensions for the same reason.

## Layout

- `Sources/HaruCore`: no UI. `Store.swift` is the `todos` table, `Todos.swift` the rules (`apply(TodoOp)`, `load(day)`, `history`, `month`, `poll`), `Days.swift` day and month maths on `YYYY-MM-DD` strings (civil-calendar arithmetic, no time zones), `Projects.swift` the projects (a `projects` table in the same file; eight statuses, shown in the order of `ProjectStatus`; `kind` and `track` are free-text tags and `kinds()`/`tracks()` the ones in use; each tag's colour is fixed the first time it is used (`tag_colors` table, `tagColors()`) so it does not change as others come and go; `startDay` is only ever what the manager gave (never made up; with none, no dates are shown), `progress` is free text on how it is going, dated by `progressDay` whenever it changes; `endDay` is dated when a project is closed, with the list's own day, and can be set by hand on a closed one; `span()` counts years, months and days; tied to the list only by name (the to-do form offers open projects as groups, and `Model.submitProject` renames the group along with the project): `openTodos` counts the open to-dos of the group with the project's name), `SQLite.swift` a thin layer over the system SQLite, `Lang.swift` `L(ko, en)`.
- `Sources/Haru`: `main.swift` (the `icon`, `path`, `snapshot`, `toggle` commands, else the app; `toggle` opens or closes the running app's menu bar panel, which is also how to try the panel without a mouse), `AppDelegate.swift` (status item, the menu bar panel (`MenuPanel.swift`: a non-activating panel, so showing it never brings the ordinary window forward; do not call `NSApp.activate` for it), window, the hot key (`Shortcut.all` in `HotKey.swift` lists the choices, default ⌥`), login item; `applyDock()` makes the activation policy `.regular` (a Dock icon) while "Always show in the Dock" is on or the window is open (`Icon.swift` draws it; `Haru icon <out.png>` writes it and `scripts/build-app.sh` packs it into the bundle's `.icns`), `.accessory` otherwise), `Model.swift` (what the panel shows; after every change it reads the list again), `PanelView.swift` (its header switches `Model.tab` between today's list and the projects), `ProjectsView.swift`, `CalendarView.swift`, `HistoryView.swift`, `Editors.swift` (the forms, each on a `FormCard`), `DragDrop.swift` (one drop target for the whole list; `Model.plan(at:)` turns the pointer's height into the gap a dragged group or item goes into).
- `Sources/HaruCheck/main.swift`: the checks, each named by what can be observed. New behaviour in HaruCore gets a case here.

## Rules

- The list lives at `~/Library/Application Support/Haru/todos.db`. Never commit a database or real to-do text; checks and examples use made-up items. `HARU_DB` points the app at another file.
- Every string a person reads goes through `L(ko, en)` at use time, whole sentences. Dates are formatted with `displayLocale()`.
- Every date the list uses goes through `Todos.today()` (the day starts at `dayStartHour`, default 4); `doneAt` stays the real time.
- Fonts and text-bound lengths in the panel go through `fs(.style)` / `sz(n)` (`TextSize.swift`), never `.font(.caption)` directly, or the text-size setting skips them.
- Two-space indent. Commit subjects short, imperative, sentence-case. README.md and README.ko.md are kept in step. Their pictures in `docs/` are drawn with `Haru snapshot` (and `Haru icon`) from a made-up list through `HARU_DB`, never from the real one; redraw them when the panel's look changes.
