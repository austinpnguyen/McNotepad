use crate::encoding::{LineEnding, TextEncoding, decode_bytes, encode_text};
use std::collections::HashMap;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};
use std::time::{SystemTime, UNIX_EPOCH};

/// Canonical folder name inside Apple iCloud Drive shared between macOS and iPhone.
pub const ICLOUD_FOLDER_NAME: &str = "McNotepad";

/// Supported plain-text extensions synced inside the shared iCloud Drive folder.
const SYNC_EXTENSIONS: [&str; 3] = ["txt", "md", "log"];

#[derive(Debug, Clone)]
pub struct CloudFileSnapshot {
    pub path: PathBuf,
    pub modified_ms: u128,
}

#[derive(Debug, Clone)]
pub struct CloudSyncChange {
    pub path: PathBuf,
    pub content: String,
    pub encoding: TextEncoding,
    pub line_ending: LineEnding,
    pub modified_ms: u128,
}

/// Resolves the macOS iCloud Drive root (`~/Library/Mobile Documents/com~apple~CloudDocs`).
pub fn icloud_drive_root() -> Option<PathBuf> {
    let home = dirs::home_dir()?;
    let root = home
        .join("Library")
        .join("Mobile Documents")
        .join("com~apple~CloudDocs");
    if root.is_dir() {
        Some(root)
    } else {
        None
    }
}

/// Resolves (and optionally creates) `iCloud Drive/McNotepad`.
pub fn icloud_notes_dir(create_if_missing: bool) -> Option<PathBuf> {
    let root = icloud_drive_root()?;
    let dir = root.join(ICLOUD_FOLDER_NAME);
    if create_if_missing && !dir.exists() {
        let _ = fs::create_dir_all(&dir);
    }
    if dir.is_dir() {
        Some(dir)
    } else {
        None
    }
}

/// Checks whether a file path lives inside the active iCloud Drive sync folder.
pub fn is_in_sync_dir(path: &Path, sync_dir: &Path) -> bool {
    path.parent() == Some(sync_dir)
}

/// Scans `sync_dir` for plain-text notes and returns only files that are new or have a newer
/// modification timestamp than `known_mtimes`.
pub fn poll_changed_files(
    sync_dir: &Path,
    known_mtimes: &mut HashMap<PathBuf, u128>,
) -> (Vec<CloudSyncChange>, Vec<PathBuf>) {
    let mut changes = Vec::new();
    let mut seen = HashMap::new();

    let Ok(entries) = fs::read_dir(sync_dir) else {
        return (changes, Vec::new());
    };

    for entry in entries.flatten() {
        let path = entry.path();
        if !path.is_file() {
            continue;
        }
        let Some(name) = path.file_name().and_then(|n| n.to_str()) else {
            continue;
        };
        // Skip hidden dotfiles, temp files, and macOS `.icloud` evicted placeholders
        if name.starts_with('.') || name.ends_with(".tmp") || name.ends_with(".icloud") {
            continue;
        }
        let ext_ok = path
            .extension()
            .and_then(|e| e.to_str())
            .is_some_and(|ext| {
                SYNC_EXTENSIONS
                    .iter()
                    .any(|allowed| allowed.eq_ignore_ascii_case(ext))
            });
        if !ext_ok {
            continue;
        }

        let modified_ms = file_mtime_ms(&path).unwrap_or(0);
        seen.insert(path.clone(), modified_ms);

        let prev = known_mtimes.get(&path).copied();
        if prev != Some(modified_ms) {
            if let Ok(bytes) = fs::read(&path) {
                let decoded = decode_bytes(&bytes);
                known_mtimes.insert(path.clone(), modified_ms);
                changes.push(CloudSyncChange {
                    path,
                    content: decoded.text,
                    encoding: decoded.encoding,
                    line_ending: decoded.line_ending,
                    modified_ms,
                });
            }
        }
    }

    // Detect files removed remotely (e.g., trashed on iPhone)
    let removed: Vec<PathBuf> = known_mtimes
        .keys()
        .filter(|p| !seen.contains_key(*p))
        .cloned()
        .collect();
    for p in &removed {
        known_mtimes.remove(p);
    }

    changes.sort_by(|a, b| a.path.cmp(&b.path));
    (changes, removed)
}

/// Generates a unique `.txt` file path inside `sync_dir` based on a human-readable title.
pub fn allocate_note_path(sync_dir: &Path, desired_title: &str) -> PathBuf {
    let base = sanitize_note_title(desired_title);
    let candidate = sync_dir.join(format!("{}.txt", base));
    if !candidate.exists() {
        return candidate;
    }
    for n in 2..=9999 {
        let next = sync_dir.join(format!("{} ({}).txt", base, n));
        if !next.exists() {
            return next;
        }
    }
    let ts = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    sync_dir.join(format!("{}_{}.txt", base, ts))
}

/// Atomically writes a note into `path` and returns its resulting mtime in ms so the caller
/// can record it and avoid echoing its own write back as a remote change.
pub fn write_synced_note(
    path: &Path,
    text: &str,
    encoding: TextEncoding,
    line_ending: LineEnding,
) -> io::Result<u128> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let encoded = encode_text(text, encoding, line_ending);
    let tmp_name = format!(
        ".{}.mcnotepad.tmp",
        path.file_name()
            .and_then(|n| n.to_str())
            .unwrap_or("note")
    );
    let tmp_path = path.with_file_name(tmp_name);
    if fs::write(&tmp_path, &encoded).is_ok() && fs::rename(&tmp_path, path).is_ok() {
        // Atomic rename succeeded
    } else {
        let _ = fs::remove_file(&tmp_path);
        fs::write(path, &encoded)?;
    }
    Ok(file_mtime_ms(path).unwrap_or(0))
}

pub fn file_mtime_ms(path: &Path) -> Option<u128> {
    let meta = fs::metadata(path).ok()?;
    let mtime = meta.modified().ok()?;
    mtime
        .duration_since(UNIX_EPOCH)
        .ok()
        .map(|d| d.as_millis())
}

pub fn sanitize_note_title(raw: &str) -> String {
    let trimmed = raw.trim();
    let mut out = String::new();
    for ch in trimmed.chars() {
        if matches!(ch, '/' | '\\' | ':' | '*' | '?' | '"' | '<' | '>' | '|') || ch.is_control() {
            out.push(' ');
        } else {
            out.push(ch);
        }
    }
    let collapsed = out.split_whitespace().collect::<Vec<_>>().join(" ");
    let truncated: String = collapsed.chars().take(48).collect();
    if truncated.is_empty() {
        "Note".to_owned()
    } else {
        truncated
    }
}
