use crate::buffer::TextBuffer;
use crate::document::Document;
use crate::encoding::{LineEnding, TextEncoding};
use crate::settings::AppSettings;
use serde::{Deserialize, Serialize};
use std::fs;
use std::path::PathBuf;

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct SavedTab {
    pub path: Option<PathBuf>,
    pub untitled_number: usize,
    /// Present when the tab has unsaved content (or is an untitled scratch buffer).
    pub unsaved_content: Option<String>,
    pub encoding: TextEncoding,
    pub line_ending: LineEnding,
    pub caret: usize,
    pub anchor: usize,
    pub scroll_offset: [f32; 2],
    pub dirty: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize, Default)]
pub struct SessionState {
    pub tabs: Vec<SavedTab>,
    pub active_index: usize,
}

impl SessionState {
    pub fn session_path() -> Option<PathBuf> {
        AppSettings::app_data_dir().map(|d| d.join("session.json"))
    }

    pub fn capture(docs: &[Document], active_index: usize) -> Self {
        let tabs = docs
            .iter()
            .map(|doc| {
                let dirty = doc.is_dirty();
                let unsaved_content = if dirty || doc.path.is_none() {
                    Some(doc.buffer.to_string_full())
                } else {
                    None
                };
                SavedTab {
                    path: doc.path.clone(),
                    untitled_number: doc.untitled_number,
                    unsaved_content,
                    encoding: doc.encoding,
                    line_ending: doc.line_ending,
                    caret: doc.buffer.selection().head,
                    anchor: doc.buffer.selection().anchor,
                    scroll_offset: doc.scroll_offset,
                    dirty,
                }
            })
            .collect();
        Self { tabs, active_index }
    }

    pub fn save(&self) {
        let Some(path) = Self::session_path() else {
            return;
        };
        if let Some(parent) = path.parent() {
            let _ = fs::create_dir_all(parent);
        }
        if let Ok(json) = serde_json::to_string(self) {
            let tmp = path.with_extension("json.tmp");
            if fs::write(&tmp, &json).is_ok() {
                let _ = fs::rename(&tmp, &path);
            } else {
                let _ = fs::write(&path, json);
            }
        }
    }

    pub fn load() -> Option<Self> {
        let path = Self::session_path()?;
        let raw = fs::read_to_string(path).ok()?;
        let state: Self = serde_json::from_str(&raw).ok()?;
        if state.tabs.is_empty() {
            None
        } else {
            Some(state)
        }
    }

    pub fn clear() {
        if let Some(path) = Self::session_path() {
            let _ = fs::remove_file(path);
        }
    }

    pub fn restore_documents(&self, next_id: &mut u64) -> (Vec<Document>, usize) {
        let mut docs = Vec::new();
        for tab in &self.tabs {
            let id = *next_id;
            *next_id += 1;

            let doc = if let Some(content) = &tab.unsaved_content {
                let mut buffer = TextBuffer::from_str(content);
                buffer.set_selection(tab.anchor, tab.caret);
                let saved_revision = if tab.dirty {
                    buffer.revision().wrapping_sub(1)
                } else {
                    buffer.revision()
                };
                Document {
                    id,
                    path: tab.path.clone(),
                    untitled_number: tab.untitled_number,
                    buffer,
                    encoding: tab.encoding,
                    line_ending: tab.line_ending,
                    saved_revision,
                    metadata_dirty: tab.dirty && tab.path.is_some(),
                    scroll_offset: tab.scroll_offset,
                }
            } else if let Some(path) = &tab.path {
                match Document::from_file(id, path.clone()) {
                    Ok(mut loaded) => {
                        loaded.buffer.set_selection(tab.anchor, tab.caret);
                        loaded.scroll_offset = tab.scroll_offset;
                        loaded
                    }
                    Err(_) => continue,
                }
            } else {
                Document::new_untitled(id, tab.untitled_number.max(1))
            };
            docs.push(doc);
        }
        let active = if docs.is_empty() {
            0
        } else {
            self.active_index.min(docs.len() - 1)
        };
        (docs, active)
    }
}
