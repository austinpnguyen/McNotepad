use crate::buffer::TextBuffer;
use crate::encoding::{LineEnding, TextEncoding, decode_bytes, encode_text};
use chrono::Local;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};

#[derive(Debug, Clone)]
pub struct Document {
    pub id: u64,
    pub path: Option<PathBuf>,
    pub untitled_number: usize,
    pub buffer: TextBuffer,
    pub encoding: TextEncoding,
    pub line_ending: LineEnding,
    pub saved_revision: u64,
    pub metadata_dirty: bool,
    pub scroll_offset: [f32; 2],
}

impl Document {
    pub fn new_untitled(id: u64, untitled_number: usize) -> Self {
        Self {
            id,
            path: None,
            untitled_number,
            buffer: TextBuffer::default(),
            encoding: TextEncoding::Utf8,
            line_ending: LineEnding::default(),
            saved_revision: 0,
            metadata_dirty: false,
            scroll_offset: [0.0, 0.0],
        }
    }

    pub fn from_file(id: u64, path: PathBuf) -> io::Result<Self> {
        let bytes = fs::read(&path)?;
        let decoded = decode_bytes(&bytes);
        let mut buffer = TextBuffer::from_str(&decoded.text);
        let saved_revision = buffer.revision();

        // Classic Windows Notepad `.LOG` feature:
        // If a file begins with `.LOG` on line 1, append the current date/time at the end.
        let mut metadata_dirty = false;
        if starts_with_dot_log(&decoded.text) {
            let end = buffer.len_chars();
            buffer.set_caret(end);
            let prefix = if decoded.text.ends_with('\n') || decoded.text.is_empty() {
                ""
            } else {
                "\n"
            };
            let stamp = format!("{}{}\n", prefix, current_timestamp_string());
            buffer.insert_text(&stamp);
            metadata_dirty = true;
        }

        Ok(Self {
            id,
            path: Some(path),
            untitled_number: 0,
            buffer,
            encoding: decoded.encoding,
            line_ending: decoded.line_ending,
            saved_revision,
            metadata_dirty,
            scroll_offset: [0.0, 0.0],
        })
    }

    pub fn is_dirty(&self) -> bool {
        if self.metadata_dirty {
            return true;
        }
        if self.path.is_none() {
            return !self.buffer.is_empty();
        }
        self.buffer.revision() != self.saved_revision
    }

    pub fn display_title(&self) -> String {
        if let Some(path) = &self.path
            && let Some(name) = path.file_name().and_then(|n| n.to_str())
        {
            return name.to_owned();
        }
        // Windows 11 Notepad shows first line preview on untitled tabs when non-empty!
        if !self.buffer.is_empty() {
            let first_line = self.buffer.line_text_without_newline(0);
            let trimmed = first_line.trim();
            if !trimmed.is_empty() {
                let mut preview: String = trimmed.chars().take(24).collect();
                if trimmed.chars().count() > 24 {
                    preview.push('…');
                }
                return preview;
            }
        }
        if self.untitled_number <= 1 {
            "Untitled".to_owned()
        } else {
            format!("Untitled {}", self.untitled_number)
        }
    }

    pub fn window_title(&self) -> String {
        let dirty = if self.is_dirty() { "*" } else { "" };
        format!("{}{} - McNotepad", dirty, self.display_title())
    }

    pub fn set_encoding(&mut self, encoding: TextEncoding) {
        if self.encoding != encoding {
            self.encoding = encoding;
            self.metadata_dirty = true;
        }
    }

    pub fn set_line_ending(&mut self, line_ending: LineEnding) {
        if self.line_ending != line_ending {
            self.line_ending = line_ending;
            self.metadata_dirty = true;
        }
    }

    pub fn save_to_path(&mut self, path: &Path) -> io::Result<()> {
        let content = self.buffer.to_string_full();
        let encoded = encode_text(&content, self.encoding, self.line_ending);

        // Atomic write via sibling temp file when possible.
        if let Some(parent) = path.parent() {
            fs::create_dir_all(parent)?;
        }
        let tmp_name = format!(
            ".{}.mcnotepad.tmp",
            path.file_name()
                .and_then(|n| n.to_str())
                .unwrap_or("document")
        );
        let tmp_path = path.with_file_name(tmp_name);
        if fs::write(&tmp_path, &encoded).is_ok() && fs::rename(&tmp_path, path).is_ok() {
            // Atomic rename succeeded
        } else {
            let _ = fs::remove_file(&tmp_path);
            fs::write(path, &encoded)?;
        }

        self.path = Some(path.to_path_buf());
        self.saved_revision = self.buffer.revision();
        self.metadata_dirty = false;
        Ok(())
    }

    pub fn insert_time_date(&mut self) {
        self.buffer.insert_text(&current_timestamp_string());
    }
}

/// Formats date and time like Windows Notepad `F5` (e.g., `9:52 PM 12/9/2026`).
pub fn current_timestamp_string() -> String {
    Local::now().format("%-I:%M %p %-m/%-d/%Y").to_string()
}

fn starts_with_dot_log(text: &str) -> bool {
    let first_line = text.lines().next().unwrap_or("");
    first_line == ".LOG"
}
