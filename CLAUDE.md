# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Haru (하루): a menu bar app for macOS that keeps a researcher's projects and today's to-dos.

## Commands

```sh
swift build                       # debug build
swift run HaruCheck               # the checks; exits 1 when one fails
./scripts/build-app.sh            # dist/Haru.app (release, ad-hoc signed); --install copies it to ~/Applications
HARU_DB=/tmp/x.db swift run Haru snapshot out.png [history|projects]   # the panel as a PNG, for looking at a UI change
```

`HaruCheck` always runs every case (there is no filter) and takes under a second once built; a failure prints the line, what it got and what it wanted.

`snapshot` takes more words after the file, each putting the panel in one state (`Snapshot.swift` is the list): `calendar`, `day=YYYY-MM-DD`, `newtodo`, `picks`, `renaming`; with `projects`: `unfold`, `adding`, `editing`, `progress`, `open` (opens all but the first project, so their progress and events show), `open=<name>` (opens that one), `addevent`. `window` draws the ordinary window instead of the panel (`width=<n>` that wide: 640 or more for the dates' own column), with `adddate`, `alldates`, `pastdates` for the dates. `drop=<text>@<y>` acts out dragging that item, group or project to height y and also writes `<out>.after.png`. `HARU_DARK=1` draws it dark, `HARU_SCALE=1.2` at another text size. It uses the real clock, so a made-up list needs days near today.

This Mac has Command Line Tools only, no Xcode: `swift test` does not work (no XCTest, no Swift Testing), which is why the checks are an executable target. No widgets or app extensions for the same reason.

## Layout

- `Sources/HaruCore`: no UI. `Store.swift` is the `todos` table, `Todos.swift` the rules (`apply(TodoOp)`, `load(day)`, `history`, `month`, `poll`), `Days.swift` day and month maths on `YYYY-MM-DD` strings (civil-calendar arithmetic, no time zones), `Projects.swift` the projects (a `projects` table in the same file; eight statuses, shown in the order of `ProjectStatus`; `kind` and `track` are free-text tags and `kinds()`/`tracks()` the ones in use; each tag's colour is fixed the first time it is used (`tag_colors` table, `tagColors()`) so it does not change as others come and go; `startDay` is only ever what the manager gave (never made up; with none, no dates are shown), `progress` is free text on how it is going, dated by `progressDay` whenever it changes; `endDay` is dated when a project is closed, with the list's own day, and can be set by hand on a closed one; `span()` counts years, months and days; `events` are what was done for it on a day (talks, posters, lab meetings: the `project_events` table, a free-text `kind` and a line of text, at least one of the two; latest first; `eventKinds()` the kinds in use, most used first; deleted with their project); tied to the list only by name (the to-do form offers open projects as groups, and `Model.submitProject` renames the group along with the project): `openTodos` counts the open to-dos of the group with the project's name), `Dates.swift` the dates to keep in mind (`KeyDates`, the `key_dates` table: a line of text on a day or from `day` to `endDay`, with free-text `notes`, never ticked off, `upcoming()` until the day after its last and `past()` from then; `countdown()` says how far off one is; each keeps the colour it was given when added; `dateLanes()` puts those that share a day on different lines of a calendar), `SQLite.swift` a thin layer over the system SQLite, `Lang.swift` `L(ko, en)`.
- `Sources/Haru`: `main.swift` (the `icon`, `path`, `snapshot`, `toggle` commands, else the app; `toggle` opens or closes the running app's menu bar panel, which is also how to try the panel without a mouse), `AppDelegate.swift` (status item, the menu bar panel (`MenuPanel.swift`: a non-activating panel, so showing it never brings the ordinary window forward; do not call `NSApp.activate` for it), window, the hot key (`Shortcut.all` in `HotKey.swift` lists the choices, default ⌥`), login item; `applyDock()` makes the activation policy `.regular` (a Dock icon) while "Always show in the Dock" is on or the window is open (`Icon.swift` draws it; `Haru icon <out.png>` writes it and `scripts/build-app.sh` packs it into the bundle's `.icns`), `.accessory` otherwise), `Model.swift` (what the panel shows; after every change it reads the list again), `PanelView.swift` (its header switches `Model.tab` between today's list and the projects), `ProjectsView.swift`, `CalendarView.swift` (with `showDates`, a bar under each day for the dates on it, laid out week by week; each carries the date's name, written from its first cell in the week over the next ones, which is why that cell has the higher `zIndex`; the calendar is `fixedSize` vertically because a `minHeight` frame lets a `VStack` squeeze it), `DatesView.swift` (the list of dates with their D-days, and their form), `HistoryView.swift`, `Editors.swift` (the forms, each on a `FormCard`; `DayField` is the date field of three parts that hands the keyboard on as each fills up, by the rules of `dayPartTyped` in `Days.swift`), `DragDrop.swift` (one drop target for the whole list; `Model.plan(at:)` turns the pointer's height into the gap a dragged group or item goes into).
- `Sources/HaruCheck/main.swift`: the checks, each an `it("…") { }` named by what can be observed, using `expect(got, want)`. `setup()` gives an in-memory list with a clock the case moves (`clock.now = at(2026, 11, 24, 9)`). New behaviour in HaruCore gets a case here.

## How it fits together

- One `Store` (one SQLite file) is shared by `Todos` and `Projects`. `Store.init` is also the migration: tables are `CREATE TABLE IF NOT EXISTS`, and each column added later is an `ALTER TABLE` run when `PRAGMA table_info` lacks it (`user_version` for changes to the data). A new column needs both the `CREATE` and the `ALTER`, and the last check ("opens a list made before…") opens an older file to prove it.
- `Todos` and `Projects` take a `now` closure, which is how the checks move time. `Projects` also takes `today`; the app must give it the list's own day (`Todos.today`), or a project closed at 2 a.m. is dated a day late.
- The views never touch the store. They call `Model`, which calls HaruCore inside `attempt` (an error becomes the `notice` line) and then `refresh()`, which reads everything again; there is no partial update. A 30 s timer calls `Model.poll()`, which refreshes only when the day has turned.
- The menu bar panel (`PopoverPanel`, a fixed-size wrapper) and the window both show `PanelView` on the same `Model`, so a change to one shows in the other. The window's is made with `inWindow: true`, and only it shows the dates to keep in mind: the panel is to-dos only, by choice. From `PanelView.wideWidth` on, the window puts the dates in a column on the right; narrower, they are a few lines between the calendar and the list.
- Settings (hide done, day start, text size, language, shortcut, Dock, window) are in `UserDefaults` under `Keys` (`AppDelegate.swift`), not in the database, so `HARU_DB` does not set them apart: a snapshot is drawn with the real app's language and text size unless `HARU_SCALE` says otherwise.

## Rules

- The list lives at `~/Library/Application Support/Haru/todos.db`. Never commit a database or real to-do text; checks and examples use made-up items. `HARU_DB` points the app at another file.
- Every string a person reads goes through `L(ko, en)` at use time, whole sentences. Dates are formatted with `displayLocale()`.
- Every date the list uses goes through `Todos.today()` (the day starts at `dayStartHour`, default 4); `doneAt` stays the real time.
- Fonts and text-bound lengths in the panel go through `fs(.style)` / `sz(n)` (`TextSize.swift`), never `.font(.caption)` directly, or the text-size setting skips them.
- Two-space indent. Commit subjects short, imperative, sentence-case. README.md and README.ko.md are kept in step. Their pictures in `docs/` are drawn with `Haru snapshot` (and `Haru icon`) from a made-up list through `HARU_DB`, never from the real one; redraw them when the panel's look changes.
