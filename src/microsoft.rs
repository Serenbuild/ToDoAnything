use super::*;
use std::collections::HashSet;

// The exact normalized rows the user previewed are passed back on confirmation.
// Parse one at a time and keep the imported identity through sync and backup.
pub fn import_microsoft(path: &Path, rows: &[u8], apply: bool) -> Result<Value> {
    let mut db = connect(path)?;
    let tx = db.transaction_with_behavior(if apply {
        TransactionBehavior::Immediate
    } else {
        TransactionBehavior::Deferred
    })?;
    let device: String = tx.query_row("SELECT device FROM state", [], |r| r.get(0))?;
    let latest: i64 = tx.query_row("SELECT coalesce(max(version),0) FROM task", [], |r| r.get(0))?;
    let mut version = (SystemTime::now().duration_since(UNIX_EPOCH)?.as_millis() as i64).max(latest + 1);
    let mut existing = tx.prepare("SELECT EXISTS(SELECT 1 FROM task WHERE id=?)")?;
    let mut seen = HashSet::new();
    let (mut added, mut duplicate, mut done) = (0, 0, 0);
    let mut backup = None;
    let mut sample = String::new();
    for row in rows.split(|&b| b == b'\n').filter(|r| !r.is_empty()) {
        let mut t: Task = serde_json::from_slice(row)?;
        t.writer.clone_from(&device);
        t.version = version;
        t.deleted = false;
        t.pinned = false;
        validate(&t)?;
        // Also skip local deletions. Re-importing a spreadsheet must not resurrect them.
        if !seen.insert(t.id.clone()) || existing.query_row([&t.id], |r| r.get::<_, bool>(0))? {
            duplicate += 1;
            continue;
        }
        if added == 0 {
            sample = format!("{}  ·  {}", t.list, t.title.chars().take(70).collect::<String>());
            if apply {
                let nonce: String = tx.query_row("SELECT lower(hex(randomblob(8)))", [], |r| r.get(0))?;
                let dest = path.with_file_name(format!("Before-ToDo-{version}-{nonce}.todoarchive"));
                archive::export(&tx, &dest, false)?;
                backup = Some(dest);
            }
        }
        if apply {
            save(&tx, &t)?;
        }
        added += 1;
        done += i32::from(t.done);
        version += 1;
    }
    drop(existing);
    if apply && added > 0 {
        tx.execute("UPDATE state SET dirty=1", [])?;
    }
    tx.commit()?;
    Ok(json!({"added":added,"duplicate":duplicate,"done":done,"backup":backup,"sample":sample}))
}

/// # Safety
/// The caller provides a live UTF-8 path and an immutable buffer for the duration of this call.
#[no_mangle]
pub unsafe extern "C" fn todo_microsoft(
    path: *const c_char, bytes: *const u8, length: usize, apply: i32,
) -> *mut c_char {
    reply(std::panic::catch_unwind(|| -> Result<Value> {
        let p = unsafe { CStr::from_ptr(path) }.to_str()?;
        let rows = unsafe { std::slice::from_raw_parts(bytes, length) };
        import_microsoft(Path::new(p), rows, apply != 0)
    }))
}
