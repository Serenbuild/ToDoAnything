// This file runs as a separate integration test in a temporary copy only.
use serde_json::{json, Value};
use std::{fs, path::PathBuf};
use todoanything::request;

struct Lab(PathBuf);
impl Lab {
    fn new(id: &str) -> Self {
        let p = std::env::temp_dir().join(format!("quality-{}-{}", std::process::id(), id));
        fs::create_dir(&p).unwrap();
        Self(p)
    }
    fn call(&self, db: &str, q: Value) -> Value {
        request(&self.0.join(db), q).unwrap()
    }
    fn add(&self, db: &str, title: &str) -> Value {
        self.call(db, json!({"cmd":"save","task":{"title":title}}))["task"].clone()
    }
    fn view(&self, db: &str) -> Value {
        self.call(db, json!({"cmd":"view"}))["tasks"].clone()
    }
    fn sync(&self, db: &str) {
        self.call(db, json!({"cmd":"sync","path":self.0}));
    }
}
impl Drop for Lab {
    fn drop(&mut self) { let _ = fs::remove_dir_all(&self.0); }
}

#[test]
fn damaged_import_preserves_existing_rows() {
    let lab = Lab::new("atomic");
    lab.add("existing", "keep me");
    lab.add("source", "导入一 🌲");
    lab.add("source", "导入二");
    let before = lab.view("existing");
    let file = lab.0.join("export.todoarchive");
    lab.call("source", json!({"cmd":"export","path":file}));
    let original = fs::read_to_string(&file).unwrap();
    let body = original.strip_suffix("END 2\n").unwrap();
    for suffix in ["", "END 1\n", "END 2\nextra", "{\nEND 3\n"] {
        fs::write(&file, format!("{body}{suffix}")).unwrap();
        assert!(request(&lab.0.join("existing"), json!({"cmd":"import","path":file})).is_err());
        assert_eq!(lab.view("existing"), before);
    }
    fs::write(&file, original).unwrap();
    for _ in 0..2 {
        lab.call("existing", json!({"cmd":"import","path":file}));
        let rows = lab.view("existing");
        assert_eq!(rows.as_array().unwrap().len(), 3);
        for expected in ["keep me", "导入一 🌲", "导入二"] {
            assert_eq!(rows.as_array().unwrap().iter().filter(|t| t["title"] == expected).count(), 1);
        }
    }
}

#[test]
fn separate_stores_do_not_mix() {
    let lab = Lab::new("stores");
    let a = lab.add("a", "A only");
    let b = lab.add("b", "B only");
    assert_eq!(lab.view("a"), json!([a]));
    assert_eq!(lab.view("b"), json!([b]));
}

#[test]
fn three_replicas_deletion_and_replay() {
    let lab = Lab::new("replay");
    let mut old = lab.add("a", "gone");
    lab.sync("a");
    lab.sync("b");
    lab.sync("c");
    let mut stale = old.clone();
    old["deleted"] = json!(true);
    lab.call("a", json!({"cmd":"save","task":old}));
    let keep_b = lab.add("b", "from B");
    let keep_c = lab.add("c", "from C");
    for db in ["b","a","c","b","a","c","a","b","c"] { lab.sync(db); }
    for db in ["a","b","c"] {
        let rows = lab.view(db);
        let list = rows.as_array().unwrap();
        assert_eq!(list.len(), 2);
        assert!(list.contains(&keep_b) && list.contains(&keep_c));
        stale["title"] = json!("stale");
        assert!(request(&lab.0.join(db), json!({"cmd":"save","task":stale})).is_err());
    }
}

#[test]
fn concurrent_writers_keep_every_distinct_task() {
    let lab = Lab::new("writers");
    lab.view("db");
    let start = std::sync::Barrier::new(4);
    std::thread::scope(|s| {
        for w in 0..4 {
            let lab = &lab;
            let start = &start;
            s.spawn(move || {
                start.wait();
                for i in 0..5 { lab.add("db", &format!("{w}-{i}")); }
            });
        }
    });
    let rows = lab.view("db");
    let list = rows.as_array().unwrap();
    assert_eq!(list.len(), 20);
    for w in 0..4 {
        for i in 0..5 {
            assert!(list.iter().any(|t| t["title"] == format!("{w}-{i}")));
        }
    }
}
