//! Storage and merge engine. Every command uses an independent SQLite connection.
use rusqlite::{params, Connection, OptionalExtension, Row, TransactionBehavior};
use serde::{Deserialize, Serialize};
use serde_json::{json, Value};
use std::{
    ffi::{c_char, CStr, CString},
    path::Path,
    time::{Duration, SystemTime, UNIX_EPOCH},
};
mod archive;
mod microsoft;
pub use microsoft::import_microsoft;
type Result<T> = std::result::Result<T, Box<dyn std::error::Error>>;

#[derive(Serialize, Deserialize, Default, Debug, Clone)]
#[serde(default)]
struct Task {
    id: String,
    title: String,
    list: String,
    note: String,
    due: String,
    star: bool,
    pinned: bool,
    done: bool,
    deleted: bool,
    version: i64,
    writer: String,
}
fn read_task(row: &Row<'_>) -> rusqlite::Result<Task> {
    Ok(Task {
        id: row.get(0)?,
        title: row.get(1)?,
        list: row.get(2)?,
        note: row.get(3)?,
        due: row.get(4)?,
        star: row.get(5)?,
        done: row.get(6)?,
        deleted: row.get(7)?,
        version: row.get(8)?,
        writer: row.get(9)?,
        pinned: row.get(10)?,
    })
}
fn valid_id(s: &str) -> bool {
    s.len() == 32 && s.bytes().all(|x| x.is_ascii_hexdigit())
}
fn valid_day(s: &str) -> bool {
    if s.is_empty() {
        return true;
    }
    if s.len() != 10 || !s.is_ascii() || &s[4..5] != "-" || &s[7..8] != "-" {
        return false;
    }
    let (Ok(y), Ok(m), Ok(d)) = (
        s[..4].parse::<u32>(),
        s[5..7].parse::<u32>(),
        s[8..].parse::<u32>(),
    ) else {
        return false;
    };
    let leap = y % 4 == 0 && (y % 100 != 0 || y % 400 == 0);
    y >= 1000
        && (1..=12).contains(&m)
        && d >= 1
        && d <= [31, 28 + leap as u32, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][m as usize - 1]
}
fn validate(t: &Task) -> Result<()> {
    if !valid_id(&t.id)
        || !valid_id(&t.writer)
        || t.version <= 0
        || t.version > 253402300799999
        || !valid_day(&t.due)
        || t.title.trim().is_empty()
        || t.title.len() > 1024
        || t.list.len() > 160
        || t.note.len() > 16384
    {
        return Err("任务数据无效。请检查日期、标题、清单或备注长度。".into());
    }
    Ok(())
}
fn save(db: &Connection, t: &Task) -> Result<usize> {
    validate(t)?;
    let changed = db.execute("INSERT INTO task VALUES(?1,?2,?3,?4,?5,?6,?7,?8,?9,?10)
        ON CONFLICT(id) DO UPDATE SET title=excluded.title,folder=excluded.folder,note=excluded.note,
        due=excluded.due,star=excluded.star,done=excluded.done,deleted=excluded.deleted,
        version=excluded.version,writer=excluded.writer
        WHERE (excluded.version,excluded.writer)>(task.version,task.writer)",
        params![t.id,t.title,t.list,t.note,t.due,t.star,t.done,t.deleted,t.version,t.writer])?;
    // Change pin state only when this revision wins, inside the same transaction.
    if changed > 0 {
        if t.pinned && !t.deleted {
            db.execute("INSERT OR IGNORE INTO task_pin VALUES(?)", [&t.id])?;
        } else {
            db.execute("DELETE FROM task_pin WHERE task_id=?", [&t.id])?;
        }
    }
    Ok(changed)
}
fn mutate(db: &mut Connection, q: &Value) -> Result<Value> {
    let tx = db.transaction_with_behavior(TransactionBehavior::Immediate)?;
    if q["task"]["preview"] == true {
        return Err("请重新打开任务以加载完整备注。".into());
    }
    let mut t: Task = serde_json::from_value(q["task"].clone())?;
    if t.id.is_empty() {
        t.id = tx.query_row("SELECT lower(hex(randomblob(16)))", [], |r| r.get(0))?;
    } else {
        let prev = tx
            .query_row("SELECT * FROM task_view WHERE id=?", [&t.id], read_task)
            .optional()?;
        if prev
            .as_ref()
            .is_none_or(|p| p.version != t.version || p.writer != t.writer)
        {
            return Err("这条任务已更新。请重新打开后再编辑。".into());
        }
    }
    t.title = t.title.trim().to_owned();
    t.list = t.list.trim().to_owned();
    t.writer = tx.query_row("SELECT device FROM state", [], |r| r.get(0))?;
    let latest: i64 = tx.query_row("SELECT coalesce(max(version),0) FROM task", [], |r| {
        r.get(0)
    })?;
    t.version = (SystemTime::now().duration_since(UNIX_EPOCH)?.as_millis() as i64).max(latest + 1);
    save(&tx, &t)?;
    tx.execute("UPDATE state SET dirty=1", [])?;
    tx.commit()?;
    Ok(json!({"task":t}))
}
fn view(db: &Connection, q: &Value) -> Result<Value> {
    let day = q["day"].as_str().unwrap_or("");
    let needle = q["search"].as_str().unwrap_or("").trim();
    let folder = q["list"].as_str().unwrap_or("");
    let scope = match q["scope"].as_str().unwrap_or("all") {
        "today" => "done=0 AND due<>'' AND due<=?1",
        "star" => "done=0 AND star=1",
        "done" => "done=1",
        "list" if folder.is_empty() || folder == "收件箱" => "done=0 AND folder IN ('','收件箱')",
        "list" => "done=0 AND folder=?2",
        "all" => "done=0",
        _ => return Err("未知视图".into()),
    };
    let filter=format!("deleted=0 AND {scope} AND (?3='' OR instr(lower(title||char(10)||note||char(10)||coalesce(nullif(folder,''),'收件箱')),lower(?3))>0)");
    let count: i64 = db.query_row(
        &format!("SELECT count(*) FROM task WHERE {filter}"),
        params![day, folder, needle],
        |r| r.get(0),
    )?;
    let offset = q["offset"]
        .as_i64()
        .unwrap_or(0)
        .clamp(0, (count - 1).max(0));
    let limit = q["limit"].as_i64().unwrap_or(24).clamp(1, 24);
    // Sort and skip only keys, never whole notes. Materialize the visible page last.
    let order = "pinned DESC,done,CASE WHEN done=1 THEN '' ELSE coalesce(nullif(due,''),'9999-99-99') END,
                 star DESC,version DESC,id";
    let columns = if q["preview"] == true {
        "id,title,folder,CASE WHEN length(CAST(note AS BLOB))>512 THEN substr(note,1,128) ELSE note END,
         due,star,done,deleted,version,writer,pinned,length(CAST(note AS BLOB))>512"
    } else {
        "*,0"
    };
    let mut stmt = db.prepare(&format!(
        "SELECT {columns} FROM task_view WHERE id IN
         (SELECT id FROM task_view WHERE {filter} ORDER BY {order} LIMIT ?5 OFFSET ?4)
         ORDER BY {order}"
    ))?;
    let mut tasks = Vec::with_capacity(limit as usize);
    let mut page = stmt.query(params![day, folder, needle, offset, limit])?;
    while let Some(row) = page.next()? {
        let mut task = serde_json::to_value(read_task(row)?)?;
        if row.get::<_, bool>(11)? {
            task["preview"] = Value::Bool(true);
        }
        tasks.push(task);
    }
    drop(page);
    drop(stmt);
    let counts = db.query_row(
        "SELECT count(*) FILTER (WHERE done=0),
        count(*) FILTER (WHERE done=0 AND due<>'' AND due<=?1),
        count(*) FILTER (WHERE done=0 AND star),count(*) FILTER (WHERE done=1)
        FROM task WHERE deleted=0",
        [day],
        |r| Ok([r.get::<_, i64>(0)?, r.get(1)?, r.get(2)?, r.get(3)?]),
    )?;
    // Keep legacy unnamed tasks and a pre-existing named inbox together without
    // rewriting versions, backups or sync records. The inbox never paginates.
    let inbox: i64 = db.query_row(
        "SELECT count(*) FROM task WHERE deleted=0 AND done=0 AND folder IN ('','收件箱')",
        [],
        |r| r.get(0),
    )?;
    let mut stmt=db.prepare("SELECT folder,count(*) FILTER (WHERE done=0) FROM task
        WHERE deleted=0 AND folder NOT IN ('','收件箱') GROUP BY folder ORDER BY folder COLLATE NOCASE,folder LIMIT 24 OFFSET ?")?;
    let lists = stmt
        .query_map([q["listOffset"].as_i64().unwrap_or(0).max(0)], |r| {
            Ok(json!({"name":r.get::<_,String>(0)?,"count":r.get::<_,i64>(1)?}))
        })?
        .collect::<rusqlite::Result<Vec<_>>>()?;
    let mut result = json!({"count":count,"offset":offset,"counts":counts,"inbox":inbox});
    result["tasks"] = Value::Array(tasks);
    result["lists"] = Value::Array(lists);
    Ok(result)
}
fn connect(path: &Path) -> Result<Connection> {
    use std::os::unix::fs::{MetadataExt, OpenOptionsExt, PermissionsExt};
    use std::fs::{self, OpenOptions};
    // Keep the database private from first creation. Do not follow a redirected
    // database or change the permissions of another file through a hard link.
    match OpenOptions::new().create_new(true).write(true).mode(0o600).open(path) {
        Ok(_) => (),
        Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => {
            let meta = fs::symlink_metadata(path)?;
            if !meta.is_file() || meta.nlink() != 1 { return Err("Invalid database path".into()); }
            if meta.mode() & 0o777 != 0o600 {
                fs::set_permissions(path, fs::Permissions::from_mode(0o600))?;
            }
        }
        Err(e) => return Err(e.into()),
    }
    let db = Connection::open(path)?;
    db.busy_timeout(Duration::from_secs(4))?;
    db.execute_batch("PRAGMA secure_delete=ON; PRAGMA cache_size=-128; PRAGMA mmap_size=0; PRAGMA temp_store=FILE;")?;
    if db.query_row("PRAGMA user_version", [], |r| r.get::<_, i64>(0))? < 2 {
        db.execute_batch("BEGIN IMMEDIATE;
        CREATE TABLE IF NOT EXISTS task(id TEXT PRIMARY KEY,title TEXT,folder TEXT,note TEXT,due TEXT,
            star INTEGER,done INTEGER,deleted INTEGER,version INTEGER,writer TEXT);
        CREATE INDEX IF NOT EXISTS recent ON task(version);
        CREATE INDEX IF NOT EXISTS folders ON task(folder,done) WHERE deleted=0;
        CREATE INDEX IF NOT EXISTS pending ON task(done,due,star) WHERE deleted=0;
        CREATE TABLE IF NOT EXISTS state(device TEXT PRIMARY KEY,dirty INTEGER,location TEXT);
        INSERT INTO state SELECT lower(hex(randomblob(16))),1,'' WHERE NOT EXISTS (SELECT 1 FROM state);
        CREATE TABLE IF NOT EXISTS task_pin(task_id TEXT PRIMARY KEY) WITHOUT ROWID;
        CREATE VIEW IF NOT EXISTS task_view AS
            SELECT task.*, EXISTS(SELECT 1 FROM task_pin WHERE task_id=task.id) AS pinned FROM task;
        PRAGMA user_version=2; COMMIT;")?;
    }
    Ok(db)
}
pub fn request(path: &Path, q: Value) -> Result<Value> {
    let mut db = connect(path)?;
    let file = Path::new(q["path"].as_str().unwrap_or(""));
    match q["cmd"].as_str() {
        Some("view") => {
            let tx = db.transaction()?;
            view(&tx, &q)
        }
        // Fetch names only when the destination menu opens, independently of sidebar paging.
        Some("listNames") => {
            let mut stmt = db.prepare(
                "SELECT DISTINCT folder FROM task
                 WHERE deleted=0 AND folder NOT IN ('','收件箱')
                 ORDER BY folder COLLATE NOCASE,folder",
            )?;
            let names = stmt
                .query_map([], |row| row.get::<_, String>(0))?
                .collect::<rusqlite::Result<Vec<_>>>()?;
            Ok(json!({"names":names}))
        }
        Some("fullTask") => {
            let task = db.query_row(
                "SELECT * FROM task_view WHERE id=? AND writer=? AND version=? AND deleted=0",
                params![q["id"].as_str(), q["writer"].as_str(), q["version"].as_i64()],
                read_task,
            ).optional()?.ok_or("任务已更新，请重新打开。")?;
            Ok(json!({"task":task}))
        }
        Some("save") => mutate(&mut db, &q),
        Some("sync") => archive::sync(&mut db, file),
        Some("export") => {
            archive::export(&db, file, false)?;
            Ok(json!({}))
        }
        Some("import") => {
            let n = archive::import(&mut db, file, true)?;
            Ok(json!({"changed":n}))
        }
        _ => Err("未知操作".into()),
    }
}
/// # Safety
/// Inputs must be live NUL-terminated UTF-8 strings for the duration of the call.
#[no_mangle]
pub unsafe extern "C" fn todo_request(path: *const c_char, input: *const c_char) -> *mut c_char {
    let result = std::panic::catch_unwind(|| -> Result<Value> {
        let p = unsafe { CStr::from_ptr(path) }.to_str()?;
        let q = serde_json::from_slice(unsafe { CStr::from_ptr(input) }.to_bytes())?;
        request(Path::new(p), q)
    });
    reply(result)
}
fn reply(result: std::thread::Result<Result<Value>>) -> *mut c_char {
    let v = match result {
        Ok(Ok(v)) => v,
        Ok(Err(e)) => json!({"error":e.to_string()}),
        Err(_) => json!({"error":"存储操作未完成"}),
    };
    CString::new(v.to_string()).unwrap().into_raw()
}
/// # Safety
/// The argument must be an unreleased pointer returned by todo_request.
#[no_mangle]
pub unsafe extern "C" fn todo_free(s: *mut c_char) {
    drop(unsafe { CString::from_raw(s) })
}
