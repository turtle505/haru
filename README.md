<p align="center"><img src="docs/icon.png" alt="Haru's icon: a white check mark on a green square" width="112"></p>

<h1 align="center">Haru (하루)</h1>

<p align="center"><strong>Research projects and today's to-dos, in the Mac menu bar.</strong><br>For researchers and graduate students who run several projects at once: where each one stands, and what to do about it today. Press ⌥` anywhere and it drops down.</p>

<p align="center">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-6fa3dc" alt="MIT license"></a>
  <a href="Package.swift"><img src="https://img.shields.io/badge/macOS-14%2B-5fae7d?logo=apple&amp;logoColor=white" alt="macOS 14 or newer"></a>
  <a href="Package.swift"><img src="https://img.shields.io/badge/Swift-6-f05138?logo=swift&amp;logoColor=white" alt="Swift 6"></a>
  <a href="README.ko.md"><img src="https://img.shields.io/badge/language-EN%20%2F%20KO-f0c050" alt="English and Korean"></a>
</p>

<p align="center"><strong>English</strong> · <a href="README.ko.md">한국어</a> &nbsp;|&nbsp; <a href="#why">Why</a> · <a href="#installation">Installation</a> · <a href="#controls">Controls</a> · <a href="#your-data">Your data</a> · <a href="#for-developers">For developers</a></p>

<p align="center">
  <img src="docs/projects-dark.png" alt="The projects tab in dark mode: projects under Active, Writing, Review, Waiting, Planned and Completed; the first is opened, showing its progress and three activities (two lab meetings and a poster)" width="360">
  &nbsp;
  <img src="docs/panel.png" alt="Today's list in light mode: a calendar, then to-dos in groups, one marked as a must" width="360">
</p>

## Why

Research is rarely one project. There is a paper being written, another under review, an analysis waiting on someone's experiment, a grant, a course, and next year's idea. Two questions come up many times a day: **where does each project stand**, and **what do I do today**. General to-do apps answer only the second, and project tools are built for teams and tickets, not for one person's papers.

Haru keeps both in one small native app (SwiftUI, about 1 MB, no dependencies) that sits in the menu bar, one key press away. The number beside the icon is how many of today's items are still open.

### Keeping track of projects

| | |
|---|---|
| 🧭 **Statuses that follow how research goes.** Active → Writing (the work is done and is being written up) → Review (submitted) → Completed, with Waiting (your part is done; someone else's result is awaited), Planned, On Hold and Dropped beside them. | 🏷️ **Track and kind, in your own words.** What the project is for (`Paper`, `Grant`, `Coursework`, `Competition`) and what sort of work it is (`Method`, `Application`). Each tag keeps its own colour. |
| ⏱️ **How long it has been running.** `3 mo 21 d  since 2026-09-01` under each project; a closed one shows from when to when it ran. | 📈 **Progress and results.** A few lines on where it stands or what came of it, dated the day you wrote them. |
| 🔗 **Tied to the daily list.** A to-do filed under a project is counted on it (`3 to do`), so a project with nothing moving is easy to spot. | 📝 **A line saying what it is, and notes**, for when you come back to it in three months. |
| 🎤 **Talks, posters, lab meetings.** What you did for the project and on which day, each with a kind in your own words, the latest first. | 🗓️ **Dates to keep in mind.** A deadline, a defence, a conference of several days: a bar in the window's calendar and `D-12` in a list beside it. |

### Getting through the day

| | |
|---|---|
| ↻ **Nothing is carried over by hand.** An item stays on today's list until it is done or deleted. `↻3` says it has been there three days; from the third day it turns red. | 📅 **Calendar.** Pick any day: an earlier one shows what was on the list then, a later one what is planned. Under each day is how many items were finished (✓) or are planned. |
| 🗂️ **Groups, sub-items, notes.** A to-do can sit in a group (a project, or any name), have one level of sub-items, and carry free-text notes. | 🕘 **History.** Everything finished, by day: handy when writing a weekly report. Reopen puts an item back on today's list. |
| ❗ **Musts.** Mark a to-do as one that has to get done and its row is drawn in colour. | 🌙 **The day starts at 4 a.m.** (changeable). What you finish at 2 a.m. counts for the evening before, and the list does not roll over at midnight. |
| ✋ **Your own order.** Drag a to-do or a group to where you want it. | 🪟 **Menu bar or window.** The same list can stay open as an ordinary window, on top of other apps if you like. |

Everything stays in one file on your Mac; the app does not use the network. Korean or English, following the system or chosen in the menu.

> **Project status:** Built for my own daily use as a graduate student and still changing.

---

## Installation

### Requirements

- **macOS 14 or newer.**
- **The Swift toolchain.** `xcode-select --install` is enough; Xcode is not needed.

There is no download to install: you build the app on your own Mac, which takes about a minute.

### Run

```sh
git clone https://github.com/turtle505/haru.git
cd haru
./scripts/build-app.sh --install   # builds dist/Haru.app and copies it to ~/Applications
open ~/Applications/Haru.app
```

A checklist icon appears in the menu bar. If it does not, the menu bar is probably full and the icon is behind the notch: hold ⌘ and drag another icon out of the way.

---

## Controls

| Action | How |
|---|---|
| Open or close the list | Click the menu bar icon, or press ⌥` anywhere (Option and the key above Tab; another shortcut can be chosen in the ⋯ menu) |
| Add a to-do | **＋** at the top (⌘N), or **＋** on a group's heading to add to that group |
| Finish a to-do | Click its checkbox. Click again to undo |
| Edit | Double-click the text, or **Edit** in the row's ⋯ menu (also on right-click) |
| Mark as a must | The **!** button that shows when the pointer is on the row, **Mark as a must** in the row's menu, or start the text with `!` when adding (`!Send the report`) |
| Add a sub-item or notes | **Add a sub-item** and **Edit notes** in the row's menu |
| Plan for a later day | Pick the day in the calendar and add there, or **Move to another day** in the row's menu. The item joins the list when that day comes |
| File a to-do under a project | **Pick** beside the group field of the to-do form unfolds your open projects (with a folder mark), then groups used lately, one to a line. A to-do in a group named like a project is counted on that project |
| Rename a group | Double-click its heading, or the pencil that shows when the pointer is on it. Every to-do in it follows; a name another group has joins the two. Renaming a project renames the group of its to-dos with it |
| Put a link in | Type or paste a web address anywhere (a to-do, notes, a project, a date) and it becomes a link: click it to open the page. `[a name](https://…)` shows the name instead. A link to GitHub gets GitHub's mark, one to a paper (arXiv, a DOI) or a video call (Zoom, Meet) a small symbol |
| Change the order | Drag a to-do or a group's heading; a line shows where it will land, and what is being dragged turns faint. A to-do dropped in another group joins that group. Near the top or the bottom the list scrolls. Groups also have arrows on their heading |
| Look at another day | Open the calendar with the calendar button and pick a day; **Back to today** returns |
| See what was finished | The clock button: everything finished, by day, with **Reopen** |
| Delete | **Delete** in the row's menu. This is the only thing that removes an item for good, and it is not kept in the history |

### Projects

**Projects** at the top left switches from today's list to the projects. The menu bar panel always opens on today's list.

| Action | How |
|---|---|
| Add a project | **＋** at the top (⌘N): a card opens for the name and, if you like, a line saying what it is, the status (Planned unless you pick another), a track, a kind and a start day |
| Say how it is going | The form's **Progress** row, or **⋯ → Write progress or results**, takes a few lines for where the project stands or what came of it. It is inside the project: click the project to open it, and it shows with the day it was written; a double click edits it. On a closed project it is headed Result |
| Write down a talk, a poster, a lab meeting | **⋯ → Add an activity** opens a card for what was done, its kind in your own words (say `Lab meeting`, `Poster`; the kinds already used are shown to click) and the day, today unless you pick another. They are inside the project too: click the project to open it and they are listed, the latest first, with a **＋** to add another. Double-click one to edit it; right-click to delete it |
| Change the status | Click the round status mark on the row and pick one: Active, Writing (the work is done and is being written up), Review (sent off and being reviewed), Waiting (your part is done and someone else's result is awaited), Planned, On Hold (put aside by choice), Completed or Dropped. Projects are listed under their status in that order; Completed and Dropped start folded, and a click on any heading folds or unfolds it |
| Give it a track and a kind | Two tags in your own words, typed in the **Track** and **Kind** fields when adding or editing: the track for what the project is for (say `Paper`, `Grant`, `Coursework`), the kind for what sort of work it is (say `Method`, `Application`). They show beside the name, the track as an outlined box and the kind as a filled tag. Ones already in use are shown beside the field to click, and are also under **Track** and **Kind** in the row's menu |
| Start day | Under the project is how long it has been running, in the colour of its status, and the day it started (`3 mo 21 d  since 2026-09-01`). The day is whatever you set in the form's **Start** row; a project with none shows no dates until it is closed (the day it is closed becomes its end day, which the form's **End** row can change), and one still to come reads `in 2 mo 8 d  starts …`. A project that is Completed or Dropped shows from when to when it ran |
| Edit, notes | Double-click the name, or **Edit** and **Edit notes** in the row's ⋯ menu |
| Change the order | Drag a project to another place among those of the same status |
| See its to-dos | A project whose name is also a group's shows how many to-dos are still open in that group (`3 to do`). Nothing has to be linked: the same name is enough |
| Delete | **Delete** in the row's menu. The project goes, with its activities; its to-dos stay |

### Dates to keep in mind

A deadline, a defence, a conference: things that happen on a day whether or not anything is ticked off. They show in the window only (**⋯ → Open in a window**); the menu bar panel stays a list of to-dos.

<p align="center"><img src="docs/dates.png" alt="The window, wide: the calendar with a named bar under each date's days, the to-dos below it, and on the right the dates coming up with D-1, D-5 and so on, each in the colour of its kind" width="560"></p>

| Action | How |
|---|---|
| Add a date | **＋** beside **Coming up**: what it is and its day (the day picked in the calendar, when that is a later one). **Kind** is a tag in your own words (say `Conference`, `Deadline`, `Meeting`; the ones already used are shown to click) and gives the date its colour. **Time** is optional, on the 24-hour clock (`14:30`); it shows after the day, and a day's dates are in the order of their times. **A last day** makes it run over several days, and **Notes** takes a few lines (where, what to bring); a date with notes has a note button on its line that shows or hides them |
| See how long is left | Each line says `D-12`, `D-DAY` on the day, or `day 2 of 3` while a date of several days is under way; within a week it turns orange, within three days red. A date leaves the list the day after its last one and is kept under **Past** |
| See them in the calendar | Each date is a bar under its day with its name written on it, in the colour of its kind (grey with none), the same as the dot on its line; one that lasts several days runs across them. A name too long for its bar is cut short. Up to three bars a day; a `+` says there are more. The pointer on a bar names it; a click on a line shows its day |
| Where the list is | Between the calendar and the to-dos, the nearest three until **more** is clicked. In a window 640 points wide or more it has a column of its own on the right |
| Edit, delete | Double-click a line to edit it; right-click to delete it |

### Settings

The ⋯ button at the top right holds the settings:

- **Hide done**, **The day starts at**, **Text size**, **Language**.
- **Shortcut from anywhere**: ⌥`, ⌥Space, ⌃⇧T, ⌥⇧T, ⌃⌥⌘T, ⌃⌥T or none, for when another app already uses one of them.
- **Open in a window**: the same list as an ordinary window that stays open. It comes back at the next launch until you close it. The menu bar panel and the shortcut work the same with the window open, and do not bring the window forward.
- **Keep the window on top**: the window floats above other apps, on every desktop.
- **Always show in the Dock** (on to begin with): Haru keeps a Dock icon, and a click on it opens the window. Turned off, Haru is in the Dock and the ⌘Tab list only while its window is open, and in the menu bar only otherwise.
- **Start at login**.

---

## Your data

The list is one file: `~/Library/Application Support/Haru/todos.db` (SQLite). It is outside this folder, so it is never part of the repository. Copy that file to back the list up. Nothing is sent anywhere; the app does not use the network.

---

## For developers

```sh
swift run HaruCheck        # the checks (a plain program: Command Line Tools ship no test framework)
swift run Haru             # run without building the .app
HARU_DB=/tmp/try.db swift run Haru                    # on a throwaway list
HARU_DB=/tmp/try.db swift run Haru snapshot out.png   # draw the panel into a picture
~/Applications/Haru.app/Contents/MacOS/Haru toggle    # open or close the running app's menu bar panel
```

```
Sources/HaruCore/    the list: storage, rules, calendar maths; no UI
Sources/Haru/        the app: menu bar item, panel, window
Sources/HaruCheck/   the checks
scripts/build-app.sh builds and installs Haru.app; --release makes a notarised zip to hand out (needs a Developer ID)
```

[CLAUDE.md](CLAUDE.md) explains the structure in more detail.

## License

MIT
