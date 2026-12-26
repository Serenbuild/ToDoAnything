use serde_json::{json, Value};
use std::{env, fs, path::PathBuf};
use todoanything::request;

struct Temp(PathBuf);
impl Temp {
    fn new(test: &str) -> Self {
        let root = env::temp_dir().join(format!(
            "todo-test-{test}-{}-{}",
            std::process::id(),
            std::time::SystemTime::now()
                .duration_since(std::time::UNIX_EPOCH)
                .unwrap()
                .as_nanos()
        ));
        fs::create_dir(&root).unwrap();
        Self(root)
    }
    fn call(&self, name: &str, q: Value) -> Value {
        request(&self.0.join(name), q).unwrap()
    }
    fn save(&self, name: &str, t: Value) -> Value {
        self.call(name, json!({"cmd":"save","task":t}))["task"].take()
    }
    fn sync(&self, name: &str) {
        self.call(name, json!({"cmd":"sync","path":self.0}));
    }
    fn tasks(&self, name: &str) -> Value {
        self.call(name, json!({"cmd":"view"}))["tasks"].take()
    }
}
impl Drop for Temp {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}
#[test]
fn offline_edits_deletes_and_stale_windows() {
    let d = Temp::new("sync");
    let first = d.save("a", json!({"title":"one"}));
    d.sync("a");
    d.sync("b");
    d.save("b", json!({"title":"two"}));
    let mut deleted = first.clone();
    deleted["deleted"] = json!(true);
    d.save("a", deleted);
    d.sync("b");
    d.sync("a");
    d.sync("b");
    d.sync("a");
    assert_eq!(d.tasks("a"), d.tasks("b"));
    assert_eq!(d.tasks("b").as_array().unwrap().len(), 1);
    assert_eq!(d.tasks("b")[0]["title"], "two");
    assert!(request(&d.0.join("a"), json!({"cmd":"save","task":first})).is_err());
}
#[test]
fn simultaneous_versions_converge() {
    let d = Temp::new("concurrent");
    let mut item = d.save("a", json!({"title":"shared"}));
    d.sync("a");
    d.sync("b");
    item["title"] = json!("A");
    d.save("a", item.clone());
    item["title"] = json!("B");
    d.save("b", item);
    d.sync("b");
    d.sync("a");
    d.sync("b");
    assert_eq!(d.tasks("a"), d.tasks("b"));
    assert_ne!(d.tasks("b")[0]["title"], "shared");
}
#[test]
fn recover_or_rollback() {
    let d = Temp::new("backup");
    let mut t = d.save("a", json!({"title":"你好","note":"分行\n备注"}));
    let p = d.0.join("backup.todoarchive");
    d.call("a", json!({"cmd":"export","path":p}));
    t["deleted"] = json!(true);
    d.save("a", t);
    d.call("a", json!({"cmd":"import","path":p}));
    assert_eq!(d.tasks("a")[0]["note"], "分行\n备注");
    let file = fs::read_to_string(&p).unwrap();
    fs::write(&p, file.split("END ").next().unwrap()).unwrap();
    assert!(request(&d.0.join("b"), json!({"cmd":"import","path":p})).is_err());
    assert!(d.tasks("b").as_array().unwrap().is_empty());
}
#[test]
fn date_search_and_page_bounds() {
    let d = Temp::new("filters");
    for i in 0..55 {
        d.save("a", json!({"title":format!("t{i}"),"list":"项目"}));
    }
    d.save(
        "a",
        json!({"title":"计划","star":true,"due":"2028-02-29","note":"A%B"}),
    );
    let q = |scope: &str, search: &str, offset: usize| {
        d.call("a",json!({"cmd":"view","scope":scope,"search":search,"offset":offset,"day":"2028-03-01","list":"项目"}))
    };
    assert_eq!(q("all", "", 0)["tasks"].as_array().unwrap().len(), 24);
    assert_eq!(q("list", "", 48)["tasks"].as_array().unwrap().len(), 7);
    assert_eq!(q("today", "%", 0)["count"], 1);
    assert_eq!(q("star", "计划", 0)["counts"], json!([56, 1, 1, 0]));
    assert!(request(
        &d.0.join("a"),
        json!({"cmd":"save","task":{"title":"a","due":"2027-02-29"}})
    )
    .is_err());
}

#[test]
fn inbox_groups_legacy_tasks_without_changing_sync_history() {
    let d = Temp::new("inbox");
    let inbox = |db: &str| {
        d.call(db, json!({"cmd":"view","scope":"list","list":"收件箱"}))
    };
    assert_eq!(inbox("a")["inbox"], 0);
    let legacy = d.save("a", json!({"title":"old"}));
    d.save("a", json!({"title":"new","list":"收件箱"}));
    d.save("a", json!({"title":"closed","done":true}));
    d.save("a", json!({"title":"removed","deleted":true}));
    d.save("a", json!({"title":"other","list":"旅行"}));
    d.sync("a");
    d.sync("b");
    for db in ["a", "b"] {
        let page = inbox(db);
        assert_eq!(page["inbox"], 2);
        assert_eq!(page["count"], 2);
        assert_eq!(page["tasks"][1], legacy);
        assert_eq!(page["lists"], json!([{"name":"旅行","count":1}]));
        let search = d.call(db, json!({"cmd":"view","search":"收件箱","listOffset":20}));
        assert_eq!(search["count"], 2);
        assert_eq!(search["inbox"], 2);
    }
}

#[test]
fn menu_includes_lists_beyond_sidebar_page() {
    let d = Temp::new("menu");
    for i in 0..30 {
        d.save("a", json!({"title":"task","list":format!("f{i:02}")}));
    }
    d.save("a", json!({"title":"legacy"}));
    d.save("a", json!({"title":"named","list":"收件箱"}));
    d.save("a", json!({"title":"again","list":"f01"}));
    d.save("a", json!({"title":"gone","list":"gone","deleted":true}));
    let names = d.call("a", json!({"cmd":"listNames"}));
    assert_eq!(names["names"].as_array().unwrap().len(), 30);
    assert_eq!(names["names"][29], "f29");
}

#[test]
fn pin_migrates_sorts_syncs_and_survives_backup() {
    let d = Temp::new("pin");
    let mut task = d.save("a", json!({"title":"keep"}));
    // Recreate the original schema and a v1 backup with no pin field.
    let db = rusqlite::Connection::open(d.0.join("a")).unwrap();
    db.execute_batch("DROP VIEW task_view; DROP TABLE task_pin; PRAGMA user_version=1;").unwrap();
    drop(db);
    task.as_object_mut().unwrap().remove("pinned");
    let old = d.0.join("old.todoarchive");
    fs::write(&old, format!("ToDoAnything/1\n{task}\nEND 1\n")).unwrap();
    d.call("legacy", json!({"cmd":"import","path":old}));
    assert_eq!(d.tasks("legacy")[0]["pinned"], false);
    assert_eq!(d.tasks("a")[0]["pinned"], false);
    d.save("a", json!({"title":"due","star":true,"due":"2026-12-01"}));
    task["pinned"] = json!(true);
    let mut pinned = d.save("a", task);
    assert_eq!(d.tasks("a")[0], pinned);
    assert_eq!(pinned["star"], false);
    d.sync("a");
    d.sync("b");
    assert_eq!(d.tasks("b")[0], pinned);
    d.call("b", json!({"cmd":"import","path":old}));
    assert_eq!(d.tasks("b")[0], pinned);
    let backup = d.0.join("pins.todoarchive");
    d.call("b", json!({"cmd":"export","path":backup}));
    d.call("c", json!({"cmd":"import","path":backup}));
    assert_eq!(d.tasks("c")[0], pinned);
    pinned["pinned"] = json!(false);
    d.save("b", pinned);
    d.sync("b");
    d.sync("a");
    assert_eq!(d.tasks("a")[0]["title"], "due");
    assert_eq!(d.tasks("a")[1]["pinned"], false);
}

#[test]
fn previews_never_replace_complete_notes() {
    let d = Temp::new("previews");
    let a = d.save("a", json!({"title":"t","note":"松".repeat(5000)+"tail"}));
    let page = d.call("a", json!({"cmd":"view","preview":true,"search":"tail"}));
    let short = &page["tasks"][0];
    assert_eq!(short["preview"], true);
    assert_eq!(short["note"], "松".repeat(128));
    assert!(request(&d.0.join("a"), json!({"cmd":"save","task":short})).is_err());
    let load = json!({"cmd":"fullTask","id":a["id"],"writer":a["writer"],"version":a["version"]});
    assert_eq!(d.call("a", load.clone())["task"], a);
    d.save("a", a);
    assert!(request(&d.0.join("a"), load).is_err());
}

#[test]
fn microsoft_import_is_atomic_and_preserves_edits_and_deletions() {
    use todoanything::import_microsoft;
    let d = Temp::new("ms");
    let path = d.0.join("a");
    d.save("a", json!({"title":"keep"}));
    let row = json!({"id":"1234567890abcdef1234567890abcdef","title":"source","list":"工作"});
    let rows = format!("{row}\n{row}\n");
    let preview = import_microsoft(&path, rows.as_bytes(), false).unwrap();
    assert_eq!(preview["added"], 1);
    assert_eq!(preview["duplicate"], 1);
    assert_eq!(d.tasks("a").as_array().unwrap().len(), 1);
    let bad = format!("{row}\ninvalid");
    assert!(import_microsoft(&path, bad.as_bytes(), true).is_err());
    assert_eq!(d.tasks("a").as_array().unwrap().len(), 1);
    let summary = import_microsoft(&path, rows.as_bytes(), true).unwrap();
    d.call("before", json!({"cmd":"import","path":summary["backup"]}));
    assert_eq!(d.tasks("before")[0]["title"], "keep");
    assert_eq!(d.tasks("before").as_array().unwrap().len(), 1);
    let mut t = d.tasks("a")[0].clone();
    t["title"] = json!("local");
    t = d.save("a", t);
    assert_eq!(import_microsoft(&path, rows.as_bytes(), true).unwrap()["added"], 0);
    assert_eq!(d.tasks("a")[0]["title"], "local");
    t["deleted"] = json!(true);
    d.save("a", t);
    d.sync("a");
    d.sync("b");
    assert_eq!(import_microsoft(&d.0.join("b"), rows.as_bytes(), true).unwrap()["added"], 0);
    assert_eq!(d.tasks("b").as_array().unwrap().len(), 1);
}

#[test]
fn sync_rolls_back_a_complete_file_before_a_damaged_one() {
    let d = Temp::new("rollback-batch");
    d.save("a", json!({"title":"from a"}));
    d.sync("a");
    let bad = d.0.join("ffffffffffffffffffffffffffffffff.todoarchive");
    fs::write(&bad, "ToDoAnything/1\n").unwrap();
    assert!(request(&d.0.join("b"), json!({"cmd":"sync","path":d.0})).is_err());
    assert!(d.tasks("b").as_array().unwrap().is_empty());
    fs::remove_file(bad).unwrap();
    d.sync("b");
    d.sync("b");
    assert_eq!(d.tasks("b").as_array().unwrap().len(), 1);
}

#[test]
fn private_database_repairs_legacy_mode_and_refuses_links() {
    use std::os::unix::fs::{symlink, PermissionsExt};
    let d = Temp::new("private");
    let path = d.0.join("local");
    d.save("local", json!({"title":"kept"}));
    assert_eq!(fs::metadata(&path).unwrap().permissions().mode() & 0o777, 0o600);
    fs::set_permissions(&path, fs::Permissions::from_mode(0o644)).unwrap();
    assert_eq!(d.tasks("local")[0]["title"], "kept");
    assert_eq!(fs::metadata(&path).unwrap().permissions().mode() & 0o777, 0o600);
    let link = d.0.join("alias");
    symlink(&path, &link).unwrap();
    assert!(request(&link, json!({"cmd":"view"})).is_err());
    fs::remove_file(&link).unwrap();
    fs::hard_link(&path, &link).unwrap();
    assert!(request(&link, json!({"cmd":"view"})).is_err());
}
