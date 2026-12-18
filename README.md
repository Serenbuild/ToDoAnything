# ToDoAnything

A native, local-first task board for Apple Silicon Macs. Swift and AppKit draw the interface. Rust stores your tasks in SQLite and merges offline changes. The interface is currently in Simplified Chinese.

**0.1.0 preview** · macOS 13 or newer · [中文使用说明](README.zh-CN.md) · [Mac builds](../../actions/workflows/mac.yml)

### Everyday use

Press **⌘N**, type a task and hit Return. Keep typing to add another. Click the circle to complete, the star to prioritize or the title to edit the list, due date and note. Today includes overdue items. A new list appears when you save its first task.

| Action | Keys |
| --- | --- |
| Add task / create a list | ⌘N / ⇧⌘N |
| Search this view | ⌘F |
| All, Today, Starred, Completed | ⌘1–4 |
| Select, edit, complete | ↑ ↓, Return, Space |
| Leave the editor / undo last saved change | Esc / ⌘Z outside text fields |

### Data and recovery

The database lives at `~/Library/Application Support/ToDoAnything/Tasks.sqlite`. Use the bottom-left menu to export a portable `.todoarchive` or merge a backup. Plain UTF-8 archives contain a version header, one JSON object per line and a record count. Keep them private.

To sync between Macs, select the same private iCloud Drive folder on each Mac. The app writes a separate snapshot per database inside **ToDoAnything Sync**. It watches the directory and reconciles on activation and after edits. macOS handles transport. There is no app server. The status refers to the local folder, not confirmation that another device has downloaded your changes.

Changes to different tasks merge independently. Concurrent edits to the same task keep the higher timestamp-based revision, with device ID as a deterministic tie breaker. There is no field-level merge. Deletion markers prevent stale copies from restoring removed tasks. Disabling sync leaves both local data and previously exported files in place.

### Build and verify

On macOS with Xcode Command Line Tools and stable Rust installed, run

```sh
cargo test --locked
bash scripts/build.sh
bash scripts/check.sh
```

The app is signed ad hoc for preview testing. The build writes a disk image to `dist/`. The check launches the optimized binary with a temporary database. It exercises editing, 256 tasks, paging, search and a folder round trip. The screenshot is captured in a separate process. The memory report uses the kernel's lifetime maximum physical footprint in bytes. A successful build does not certify the 10,000,000-byte budget. See the Chinese guide for test limits.
