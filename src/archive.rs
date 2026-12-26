use super::*;
use std::{
    fs::{self, File, OpenOptions},
    io::{BufRead, BufReader, BufWriter, Read, Write},
    os::unix::fs::OpenOptionsExt,
};

const HEADER: &str = "ToDoAnything/1";
pub(super) fn export(db: &Connection, path: &Path, sync: bool) -> Result<()> {
    let nonce: String = db.query_row("SELECT lower(hex(randomblob(16)))", [], |r| r.get(0))?;
    let tmp = path.with_file_name(format!(".{nonce}.tmp"));
    let f = OpenOptions::new()
        .create_new(true)
        .write(true)
        .mode(0o600)
        .open(&tmp)?;
    let write = || -> Result<()> {
        let mut out = BufWriter::new(f);
        writeln!(out, "{HEADER}")?;
        let sql = if sync {
            "SELECT * FROM task_view ORDER BY id"
        } else {
            "SELECT * FROM task_view WHERE deleted=0 ORDER BY id"
        };
        let mut stmt = db.prepare(sql)?;
        let mut count = 0;
        for row in stmt.query_map([], read_task)? {
            let mut item = row?;
            if item.deleted {
                item.title = "-".into();
                item.note.clear();
                item.list.clear();
                item.due.clear();
            }
            serde_json::to_writer(&mut out, &item)?;
            writeln!(out)?;
            count += 1;
        }
        writeln!(out, "END {count}")?;
        out.flush()?;
        out.get_ref().sync_all()?;
        fs::rename(&tmp, path)?;
        Ok(())
    };
    let result = write();
    if result.is_err() {
        let _ = fs::remove_file(&tmp);
    }
    result
}
pub(super) fn import(db: &mut Connection, path: &Path, manual: bool) -> Result<usize> {
    let tx = db.transaction_with_behavior(TransactionBehavior::Immediate)?;
    let changed = merge_file(&tx, path, manual)?;
    tx.commit()?;
    Ok(changed)
}

fn merge_file(tx: &Connection, path: &Path, manual: bool) -> Result<usize> {
    let mut reader = BufReader::new(File::open(path)?);
    let mut line = String::new();
    reader.by_ref().take(64).read_line(&mut line)?;
    if line.trim_end() != HEADER {
        return Err("不是 ToDoAnything 备份".into());
    }
    let mut n = 0;
    let mut changed = 0;
    loop {
        line.clear();
        let size = reader.by_ref().take(131072).read_line(&mut line)?;
        if size == 0 || !line.ends_with('\n') {
            return Err("文件不完整，未合并".into());
        }
        if line.starts_with("END ") {
            if line.trim_end() != format!("END {n}") || !reader.fill_buf()?.is_empty() {
                return Err("任务数量校验失败".into());
            }
            break;
        }
        let mut t: Task = serde_json::from_str(&line)?;
        if manual && t.deleted {
            return Err("请使用手动导出的备份".into());
        }
        // Restoring a previously removed task must outrank the tombstone.
        if manual && valid_id(&t.id) {
            if let Some(v) = tx
                .query_row(
                    "SELECT version FROM task WHERE id=? AND deleted=1",
                    [&t.id],
                    |r| r.get::<_, i64>(0),
                )
                .optional()?
            {
                t.version = v + 1;
                t.writer = tx.query_row("SELECT device FROM state", [], |r| r.get(0))?;
            }
        }
        changed += save(tx, &t)?;
        n += 1;
    }
    if changed > 0 {
        tx.execute("UPDATE state SET dirty=1", [])?;
    }
    Ok(changed)
}
pub(super) fn sync(db: &mut Connection, dir: &Path) -> Result<Value> {
    let tx = db.transaction_with_behavior(TransactionBehavior::Immediate)?;
    let device: String = tx.query_row("SELECT device FROM state", [], |r| r.get(0))?;
    let own = dir.join(format!("{device}.todoarchive"));
    let mut changed = 0;
    let mut archives = Vec::new();
    for entry in fs::read_dir(dir)? {
        let e = entry?;
        let p = e.path();
        if p.extension().and_then(|s| s.to_str()) == Some("todoarchive")
            && e.file_type()?.is_file()
            && p.file_stem().and_then(|s| s.to_str()).is_some_and(valid_id)
        {
            archives.push(p);
        }
    }
    archives.sort();
    for path in archives {
        changed += merge_file(&tx, &path, false)?;
    }
    let location = dir.to_str().ok_or("路径无效")?;
    let dirty: bool = tx.query_row("SELECT dirty OR location<>? FROM state", [location], |r| {
        r.get(0)
    })?;
    if dirty || !own.exists() {
        export(&tx, &own, true)?;
        tx.execute("UPDATE state SET dirty=0,location=?", [location])?;
    }
    tx.commit()?;
    Ok(json!({"changed":changed}))
}
