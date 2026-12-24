<h1 align="center">ToDoAnything</h1>

<p align="center">
  <a href="https://github.com/Serenbuild/ToDoAnything/actions/workflows/mac.yml"><img alt="Mac CI" src="https://github.com/Serenbuild/ToDoAnything/actions/workflows/mac.yml/badge.svg?branch=main"></a>
  <a href="https://github.com/Serenbuild/ToDoAnything/releases"><img alt="Release" src="https://img.shields.io/github/v/release/Serenbuild/ToDoAnything?include_prereleases&amp;style=flat&amp;label=release"></a>
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-green?style=flat"></a>
  <img alt="Source version 0.6.0 preview" src="https://img.shields.io/badge/source-0.6.0_preview-d1244f?style=flat">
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
  <img src="docs/images/en/task-board.png" width="812" alt="ToDoAnything showing lists, starred tasks and due dates in the All Tasks view">
  <br>
  <sub>Running on macOS with sample tasks</sub>
</p>

**[⬇ Download ToDoAnything 0.6.0 Preview (DMG, Apple Silicon)](https://github.com/Serenbuild/ToDoAnything/releases/download/v0.6.0-preview/ToDoAnything-0.6.0-preview-arm64.dmg)** · [Checksums and release notes](https://github.com/Serenbuild/ToDoAnything/releases/tag/v0.6.0-preview)

> A development preview, not notarized by Apple. If macOS blocks the first launch and you trust the download, allow it under **System Settings → Privacy & Security → Open Anyway**.

### Language

On first launch the app follows your system: Chinese for Chinese systems, English otherwise. Switch between **中文** and **English** at the top of **Settings**. The change applies immediately and stays on this Mac. Your tasks, list names and notes are never translated. Only the built-in Inbox label follows the language.

### Type and press Return

The quick-entry field stays at the bottom as you scroll. Start typing as soon as the window opens. **Return** saves the task and leaves the cursor ready for the next one. The menu on the right of the entry field sets the destination for consecutive entries. Selecting a sidebar view resets the destination.

- All Tasks sends new tasks to the pinned Inbox. It also shows previously unfiled tasks alongside any existing list named 收件箱 (the stored name of the Inbox), without rewriting records.
- Select a list to add tasks there. Today sets the due date to today, and Important adds a star, even when you pick another destination from the menu.
- Click a list’s dot or right-click its name to [choose a color](docs/images/en/colors.png). Select **Auto** to reset. Colors are stored by list name on this Mac and survive reordering and theme changes.

### Appearance and sound

Click **Settings** at the bottom of the sidebar or press **⌘,**. Choose Rose Whisper, Fields of Light, Moonlit Ink or Pine Spring. The app starts with Rose Whisper and the Dew chime. Changes take effect immediately and stay on this Mac.

Use the play buttons to preview Dew, Wood and Orbit. Select a card to set the sound or choose Silent. Chimes play after a local completion is saved. Reopening a task, undoing a change and syncing are silent.

[Pine Spring](docs/images/en/pine.png) · [Fields of Light](docs/images/en/parasol.png) · [Moonlit Ink](docs/images/en/monochrome.png)

<details>
<summary>View the settings panel</summary>

<img src="docs/images/en/settings.png" width="812" alt="Four theme previews above a choice of three completion sounds with play buttons and a silent option">

</details>

### Everyday use

Right-click or Control-click a task to pin, complete, star, edit or delete it. Pins sort ahead of due dates and stars and travel with backups and folder sync. After deleting a task, click Undo within 3.5 seconds. Once the notification disappears, the top-right menu still offers undo until you make another change or quit.

The task menu, list picker and top-right menu follow the selected theme. Use the arrow keys and Return, or press Esc to dismiss. File and folder pickers use macOS controls.

Click the circle to complete, the star to prioritize or the title to edit the list, due date and note. Today includes overdue items. A new list appears when you save its first task.

[Task menu](docs/images/en/task-menu.png) · [More menu](docs/images/en/more-menu.png) · [Undo after deletion](docs/images/en/deleted.png)

| Action | Keys |
| --- | --- |
| Focus task entry / create a list | ⌘N / ⇧⌘N |
| Search this view | ⌘F |
| All, Today, Starred, Completed | ⌘1–4 |
| Select, edit, complete | ↑ ↓, Return, Space |
| Leave the editor / undo last saved change | Esc / ⌘Z with empty task entry |

### Import from Microsoft To Do

Choose **… → Import from Microsoft To Do** and open a CSV, TSV or unencrypted Excel .xlsx file with column names on its first row. Choose one worksheet at a time. Adjust the suggested column matches by clicking them. Check how many new tasks are complete, how many duplicates were found and whether any rows would be skipped.

<img src="docs/images/en/import.png" width="812" alt="Preview of a Microsoft To Do spreadsheet with duplicate detection and editable column matching">

- Task, list, status, importance and due date map to native fields. Lists with the same name merge. Missing names use a list ID suffix or the Inbox. Prefer YYYY-MM-DD or Excel dates. Year-last dates use month/day/year.
- Steps, time details, reminders and attachment metadata are preserved in notes. The app does not schedule notifications, execute formulas or download attachments.
- The first valid row per task ID wins. Existing edits and deletions survive repeat imports. Without an ID, the app matches list, title, due day, creation time and original note. Identical rows can merge.
- Preview leaves tasks untouched. Confirmation creates a private plaintext `Before-ToDo-*.todoarchive` beside the database before inserting new rows in one transaction. Merging that backup does not remove new tasks. Folder sync includes imported tasks when enabled.
- Files are processed locally. Limits include 16 MiB per file, 25,000 tasks, 128 columns and 400,000 cells per sheet. Convert .xls to .xlsx or UTF-8 CSV first.

### In-app updates

If you have 0.3.1 or earlier, quit the app and drag the new copy from the disk image into a writable Applications folder once. Launch it there. Open **Settings → App Updates** or choose **Check for Updates** in the top-right menu.

<img src="docs/images/en/updates.png" width="812" alt="The update panel in the pine theme with the current version, manual check and local installer options">

- **Check online** to search the 30 most recent GitHub releases, including published previews. Checks are manual. Private access requires GitHub CLI signed in with repository read access. The app stores no token. For Actions builds without a release, use the local option.
- **Choose a local DMG** and paste the 64-character SHA-256 from an independent, trusted source. The “Build Apple Silicon preview” step prints the checksum in the build log.
- **Install and restart** when ready. The app checks the digest, bundle identity, version and signature. Finish edits and let sync complete first. Replacement leaves tasks and preferences in place. If macOS refuses to launch the new copy, the updater attempts to restore the previous one. After a successful launch it tries to move the old copy to Trash.

The ad hoc signature does not authenticate the publisher. Use a trusted release or an independently verified image. For releases, increment both the version and build number. Tag `vX.Y.Z` or `vX.Y.Z-preview` and attach `ToDoAnything-X.Y.Z-arm64.dmg` or `ToDoAnything-X.Y.Z-preview-arm64.dmg` with a SHA-256 asset digest.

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

The app is signed ad hoc for preview testing. The build writes a disk image to `dist/`. The check launches the optimized binary with a temporary database. It runs in both languages, covering language switching, consecutive entries, editing, list colors, themes, sound selection, 256 tasks, paging, search and a folder round trip. A second process tests scrolling and editing 512 tasks with 15,000-byte notes. The app reads short previews and checks the revision before fetching the full note for an edit. Spreadsheet import, screenshots and the isolated DMG upgrade, rollback and relaunch tests run separately. The update tests use simulated GitHub responses with the actual disk image. The memory report uses the kernel's lifetime maximum physical footprint in bytes. A successful build does not certify the 10,000,000-byte budget. See the Chinese guide for test limits.
