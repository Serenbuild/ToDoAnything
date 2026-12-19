<h1 align="center">ToDoAnything</h1>

<p align="center">
  <img alt="v0.3.1 preview" src="https://img.shields.io/badge/version-0.3.1_preview-d1244f?style=flat">
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-30383c?style=flat&amp;logo=apple&amp;logoColor=white">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple_Silicon-arm64-456a76?style=flat">
  <img alt="Swift · AppKit" src="https://img.shields.io/badge/Swift-AppKit-e05a35?style=flat&amp;logo=swift&amp;logoColor=white">
  <img alt="Rust · SQLite" src="https://img.shields.io/badge/Rust-SQLite-327b94?style=flat&amp;logo=rust&amp;logoColor=white">
</p>

<p align="center">
  A native task app for Apple Silicon Macs. Keep tasks on your Mac or sync them across Macs with iCloud Drive.
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a> · <a href="https://github.com/Serenbuild/ToDoAnything/actions/workflows/mac.yml">Mac builds</a>
</p>

<p align="center">
  <img src="docs/images/task-board.png" width="812" alt="ToDoAnything showing lists, starred tasks and due dates in the All Tasks view">
  <br>
  <sub>Running on macOS with sample tasks · The interface is currently in Simplified Chinese.</sub>
</p>

### Type and press Return

Start typing as soon as the window opens. **Return** saves the task and leaves the cursor ready for the next one. The menu on the right of the entry field sets the destination for consecutive entries. Selecting a sidebar view resets the destination.

- All Tasks sends new tasks to the pinned Inbox (收件箱). It also shows previously unfiled tasks alongside any existing list named 收件箱, without rewriting records.
- Select a list to add tasks there. Today sets the due date to today, and Important adds a star, even when you pick another destination from the menu.
- Click a list’s dot or right-click its name to [choose a color](docs/images/colors.png). Select 自动 to reset. Colors are stored by list name on this Mac and survive reordering and theme changes.

### Appearance and sound

Click **设置** at the bottom of the sidebar or press **⌘,**. Choose Rose Whisper, Fields of Light, Moonlit Ink or Pine Spring. The app starts with Rose Whisper and the Dew chime. Changes take effect immediately and stay on this Mac.

Use the play buttons to preview Dew, Wood and Orbit. Select a card to set the sound or choose Silent. Chimes play after a local completion is saved. Reopening a task, undoing a change and syncing are silent.

[Pine Spring](docs/images/pine.png) · [Fields of Light](docs/images/parasol.png) · [Moonlit Ink](docs/images/monochrome.png)

<details>
<summary>View the settings panel</summary>

<img src="docs/images/settings.png" width="812" alt="Four theme previews above a choice of three completion sounds with play buttons and a silent option">

</details>

### Everyday use

Right-click or Control-click a task to pin, complete, star, edit or delete it. Pins sort ahead of due dates and stars and travel with backups and folder sync. After deleting a task, click Undo within 3.5 seconds. Once the notification disappears, the top-right menu still offers undo until you make another change or quit.

The task menu, list picker and top-right menu follow the selected theme. Use the arrow keys and Return, or press Esc to dismiss. File and folder pickers use macOS controls.

Click the circle to complete, the star to prioritize or the title to edit the list, due date and note. Today includes overdue items. A new list appears when you save its first task.

[Task menu](docs/images/task-menu.png) · [More menu](docs/images/more-menu.png) · [Undo after deletion](docs/images/deleted.png)

| Action | Keys |
| --- | --- |
| Focus task entry / create a list | ⌘N / ⇧⌘N |
| Search this view | ⌘F |
| All, Today, Starred, Completed | ⌘1–4 |
| Select, edit, complete | ↑ ↓, Return, Space |
| Leave the editor / undo last saved change | Esc / ⌘Z with empty task entry |

### Data and recovery

The database lives at `~/Library/Application Support/ToDoAnything/Tasks.sqlite`. Use the top-right menu to export a portable `.todoarchive` or merge a backup. Plain UTF-8 archives contain a version header, one JSON object per line and a record count. Keep them private.

To sync between Macs, select the same private iCloud Drive folder on each Mac. The app writes a separate snapshot per database inside **ToDoAnything Sync**. It watches the directory and reconciles on activation and after edits. macOS handles transport. There is no app server. The status refers to the local folder, not confirmation that another device has downloaded your changes.

Changes to different tasks merge independently. Concurrent edits to the same task keep the higher timestamp-based revision, with device ID as a deterministic tie breaker. There is no field-level merge. Deletion markers prevent stale copies from restoring removed tasks. Disabling sync leaves both local data and previously exported files in place.

### Build and verify

On macOS with Xcode Command Line Tools, Python 3, and stable Rust installed, run

```sh
cargo test --locked
bash scripts/build.sh
bash scripts/check.sh
```

The app is signed ad hoc for preview testing. The build writes a disk image to `dist/`. The check launches the optimized binary with a temporary database. It exercises consecutive entries, editing, list colors, themes, sound selection, 256 tasks, paging, search and a folder round trip. A second process tests scrolling and editing 512 tasks with 15,000-byte notes. The app reads short previews and checks the revision before fetching the full note for an edit. Screenshots run separately. The memory report uses the kernel's lifetime maximum physical footprint in bytes. A successful build does not certify the 10,000,000-byte budget. See the Chinese guide for test limits.
