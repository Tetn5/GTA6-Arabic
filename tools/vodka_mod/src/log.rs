use std::fs::{File, OpenOptions};
use std::io::Write;
use std::path::Path;
use std::sync::{Mutex, OnceLock};
use std::time::{SystemTime, UNIX_EPOCH};

static LOG_FILE: OnceLock<Mutex<Option<File>>> = OnceLock::new();

pub fn init(mod_dir: &Path, dll_stem: &str) {
    let path = mod_dir.join(format!("{dll_stem}.log"));
    let file = OpenOptions::new()
        .create(true)
        .write(true)
        .truncate(true)
        .open(&path)
        .ok();
    let _ = LOG_FILE.set(Mutex::new(file));
}

pub fn line(msg: &str) {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_or(0, |d| d.as_secs());
    if let Some(lock) = LOG_FILE.get()
        && let Ok(mut guard) = lock.lock()
        && let Some(ref mut f) = *guard
    {
        let _ = writeln!(f, "[{secs}] {msg}");
        let _ = f.flush();
    }
}

#[macro_export]
macro_rules! mod_log {
    ($($arg:tt)*) => {
        $crate::log::line(&format!($($arg)*))
    };
}
