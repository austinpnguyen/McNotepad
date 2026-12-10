use ropey::Rope;
use std::time::{Duration, Instant};

const MAX_UNDO_STEPS: usize = 500;
const COALESCE_WINDOW: Duration = Duration::from_millis(650);

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Selection {
    /// Anchor char offset (where selection began).
    pub anchor: usize,
    /// Head/caret char offset (active end of selection).
    pub head: usize,
}

impl Selection {
    pub fn caret(pos: usize) -> Self {
        Self {
            anchor: pos,
            head: pos,
        }
    }

    pub fn range(anchor: usize, head: usize) -> Self {
        Self { anchor, head }
    }

    pub fn is_empty(self) -> bool {
        self.anchor == self.head
    }

    pub fn start(self) -> usize {
        self.anchor.min(self.head)
    }

    pub fn end(self) -> usize {
        self.anchor.max(self.head)
    }

    pub fn len(self) -> usize {
        self.end() - self.start()
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum EditKind {
    Insert,
    Backspace,
    Delete,
    Other,
}

#[derive(Debug, Clone)]
struct UndoEntry {
    start: usize,
    removed: String,
    inserted: String,
    before_sel: Selection,
    after_sel: Selection,
    kind: EditKind,
    timestamp: Instant,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct CursorPosition {
    /// 1-based line number (Windows Notepad convention).
    pub line: usize,
    /// 1-based column number (in Unicode scalar chars).
    pub col: usize,
}

#[derive(Debug, Clone)]
pub struct TextBuffer {
    rope: Rope,
    selection: Selection,
    undo_stack: Vec<UndoEntry>,
    redo_stack: Vec<UndoEntry>,
    revision: u64,
    preferred_col: Option<usize>,
}

impl Default for TextBuffer {
    fn default() -> Self {
        Self::from_str("")
    }
}

impl TextBuffer {
    pub fn from_str(text: &str) -> Self {
        Self {
            rope: Rope::from_str(text),
            selection: Selection::caret(0),
            undo_stack: Vec::new(),
            redo_stack: Vec::new(),
            revision: 0,
            preferred_col: None,
        }
    }

    pub fn rope(&self) -> &Rope {
        &self.rope
    }

    pub fn revision(&self) -> u64 {
        self.revision
    }

    pub fn len_chars(&self) -> usize {
        self.rope.len_chars()
    }

    pub fn len_lines(&self) -> usize {
        self.rope.len_lines().max(1)
    }

    pub fn is_empty(&self) -> bool {
        self.rope.len_chars() == 0
    }

    pub fn to_string_full(&self) -> String {
        self.rope.to_string()
    }

    pub fn selection(&self) -> Selection {
        self.selection
    }

    pub fn caret(&self) -> usize {
        self.selection.head
    }

    pub fn set_caret(&mut self, pos: usize) {
        let clamped = pos.min(self.len_chars());
        self.selection = Selection::caret(clamped);
        self.preferred_col = None;
    }

    pub fn set_selection(&mut self, anchor: usize, head: usize) {
        let max = self.len_chars();
        self.selection = Selection::range(anchor.min(max), head.min(max));
        self.preferred_col = None;
    }

    pub fn select_all(&mut self) {
        self.selection = Selection::range(0, self.len_chars());
        self.preferred_col = None;
    }

    pub fn selected_text(&self) -> String {
        if self.selection.is_empty() {
            return String::new();
        }
        self.rope
            .slice(self.selection.start()..self.selection.end())
            .to_string()
    }

    pub fn cursor_position(&self) -> CursorPosition {
        self.char_to_line_col(self.selection.head)
    }

    pub fn char_to_line_col(&self, char_idx: usize) -> CursorPosition {
        let clamped = char_idx.min(self.len_chars());
        let line_idx = self.rope.char_to_line(clamped);
        let line_start = self.rope.line_to_char(line_idx);
        CursorPosition {
            line: line_idx + 1,
            col: (clamped - line_start) + 1,
        }
    }

    /// Returns the char index for 1-based line and 1-based col.
    pub fn line_col_to_char(&self, line_1based: usize, col_1based: usize) -> usize {
        let total_lines = self.len_lines();
        let line_idx = line_1based.saturating_sub(1).min(total_lines - 1);
        let line_start = self.rope.line_to_char(line_idx);
        let line_len = self.line_len_without_newline(line_idx);
        line_start + col_1based.saturating_sub(1).min(line_len)
    }

    pub fn line_len_without_newline(&self, line_idx: usize) -> usize {
        if line_idx >= self.rope.len_lines() {
            return 0;
        }
        let line = self.rope.line(line_idx);
        let len = line.len_chars();
        if len > 0 && line.char(len - 1) == '\n' {
            len - 1
        } else {
            len
        }
    }

    pub fn line_text_without_newline(&self, line_idx: usize) -> String {
        if line_idx >= self.rope.len_lines() {
            return String::new();
        }
        let line = self.rope.line(line_idx);
        let len = self.line_len_without_newline(line_idx);
        line.slice(0..len).to_string()
    }

    /// Fast character count excluding newline characters, matching Windows 11 Notepad's behavior,
    /// OR total characters. Windows 11 Notepad counts characters excluding line breaks.
    pub fn char_count_excluding_newlines(&self) -> usize {
        let total = self.rope.len_chars();
        let newlines = self.len_lines().saturating_sub(1);
        // Check if rope ends with newline; rope.len_lines() counts trailing empty line after '\n'
        total.saturating_sub(newlines)
    }

    pub fn selected_char_count_excluding_newlines(&self) -> usize {
        if self.selection.is_empty() {
            return 0;
        }
        self.rope
            .slice(self.selection.start()..self.selection.end())
            .chars()
            .filter(|&c| c != '\n')
            .count()
    }

    pub fn word_count(&self) -> usize {
        let mut count = 0usize;
        let mut in_word = false;
        for chunk in self.rope.chunks() {
            for ch in chunk.chars() {
                if ch.is_whitespace() {
                    in_word = false;
                } else if !in_word {
                    in_word = true;
                    count += 1;
                }
            }
        }
        count
    }

    pub fn can_undo(&self) -> bool {
        !self.undo_stack.is_empty()
    }

    pub fn can_redo(&self) -> bool {
        !self.redo_stack.is_empty()
    }

    pub fn insert_text(&mut self, text: &str) {
        let normalized = crate::encoding::normalize_line_endings(text);
        if normalized.is_empty() && self.selection.is_empty() {
            return;
        }
        let kind = if self.selection.is_empty()
            && normalized.chars().count() == 1
            && !normalized.contains('\n')
        {
            EditKind::Insert
        } else {
            EditKind::Other
        };
        let start = self.selection.start();
        let end = self.selection.end();
        self.apply_edit(start, end, &normalized, kind);
    }

    pub fn insert_newline(&mut self, auto_indent: bool) {
        let indent = if auto_indent {
            let line_idx = self.rope.char_to_line(self.selection.start());
            let line = self.rope.line(line_idx);
            let mut prefix = String::new();
            for ch in line.chars() {
                if ch == ' ' || ch == '\t' {
                    prefix.push(ch);
                } else {
                    break;
                }
            }
            prefix
        } else {
            String::new()
        };
        let mut insert = String::with_capacity(1 + indent.len());
        insert.push('\n');
        insert.push_str(&indent);
        let start = self.selection.start();
        let end = self.selection.end();
        self.apply_edit(start, end, &insert, EditKind::Other);
    }

    pub fn backspace(&mut self) {
        if !self.selection.is_empty() {
            let start = self.selection.start();
            let end = self.selection.end();
            self.apply_edit(start, end, "", EditKind::Other);
        } else if self.selection.head > 0 {
            let start = self.selection.head - 1;
            let end = self.selection.head;
            self.apply_edit(start, end, "", EditKind::Backspace);
        }
    }

    pub fn backspace_word(&mut self) {
        if !self.selection.is_empty() {
            self.backspace();
            return;
        }
        let end = self.selection.head;
        let start = self.prev_word_boundary(end);
        if start < end {
            self.apply_edit(start, end, "", EditKind::Other);
        }
    }

    pub fn delete_forward(&mut self) {
        if !self.selection.is_empty() {
            let start = self.selection.start();
            let end = self.selection.end();
            self.apply_edit(start, end, "", EditKind::Other);
        } else if self.selection.head < self.len_chars() {
            let start = self.selection.head;
            let end = start + 1;
            self.apply_edit(start, end, "", EditKind::Delete);
        }
    }

    pub fn delete_word_forward(&mut self) {
        if !self.selection.is_empty() {
            self.delete_forward();
            return;
        }
        let start = self.selection.head;
        let end = self.next_word_boundary(start);
        if start < end {
            self.apply_edit(start, end, "", EditKind::Other);
        }
    }

    pub fn replace_range(&mut self, start: usize, end: usize, replacement: &str) {
        let max = self.len_chars();
        let s = start.min(max);
        let e = end.min(max).max(s);
        let normalized = crate::encoding::normalize_line_endings(replacement);
        self.apply_edit(s, e, &normalized, EditKind::Other);
    }

    pub fn replace_all_text(&mut self, new_text: &str) {
        let normalized = crate::encoding::normalize_line_endings(new_text);
        self.apply_edit(0, self.len_chars(), &normalized, EditKind::Other);
    }

    pub fn undo(&mut self) -> bool {
        let Some(entry) = self.undo_stack.pop() else {
            return false;
        };
        let inserted_chars = entry.inserted.chars().count();
        if inserted_chars > 0 {
            self.rope.remove(entry.start..entry.start + inserted_chars);
        }
        if !entry.removed.is_empty() {
            self.rope.insert(entry.start, &entry.removed);
        }
        self.selection = entry.before_sel;
        self.preferred_col = None;
        self.redo_stack.push(entry);
        self.revision = self.revision.wrapping_add(1);
        true
    }

    pub fn redo(&mut self) -> bool {
        let Some(entry) = self.redo_stack.pop() else {
            return false;
        };
        let removed_chars = entry.removed.chars().count();
        if removed_chars > 0 {
            self.rope.remove(entry.start..entry.start + removed_chars);
        }
        if !entry.inserted.is_empty() {
            self.rope.insert(entry.start, &entry.inserted);
        }
        self.selection = entry.after_sel;
        self.preferred_col = None;
        self.undo_stack.push(entry);
        self.revision = self.revision.wrapping_add(1);
        true
    }

    pub fn move_left(&mut self, extend: bool) {
        let target = if !extend && !self.selection.is_empty() {
            self.selection.start()
        } else {
            self.selection.head.saturating_sub(1)
        };
        self.update_cursor(target, extend);
        self.preferred_col = None;
    }

    pub fn move_right(&mut self, extend: bool) {
        let target = if !extend && !self.selection.is_empty() {
            self.selection.end()
        } else {
            (self.selection.head + 1).min(self.len_chars())
        };
        self.update_cursor(target, extend);
        self.preferred_col = None;
    }

    pub fn move_word_left(&mut self, extend: bool) {
        let target = self.prev_word_boundary(self.selection.head);
        self.update_cursor(target, extend);
        self.preferred_col = None;
    }

    pub fn move_word_right(&mut self, extend: bool) {
        let target = self.next_word_boundary(self.selection.head);
        self.update_cursor(target, extend);
        self.preferred_col = None;
    }

    pub fn move_up(&mut self, extend: bool) {
        self.move_vertical(-1, extend);
    }

    pub fn move_down(&mut self, extend: bool) {
        self.move_vertical(1, extend);
    }

    pub fn move_page(&mut self, delta_lines: isize, extend: bool) {
        self.move_vertical(delta_lines, extend);
    }

    fn move_vertical(&mut self, delta: isize, extend: bool) {
        let pos = self.cursor_position();
        let target_col = self.preferred_col.unwrap_or(pos.col);
        let cur_line_0 = pos.line - 1;
        let max_line_0 = self.len_lines().saturating_sub(1);

        let new_line_0 = if delta < 0 {
            cur_line_0.saturating_sub(delta.unsigned_abs())
        } else {
            (cur_line_0 + delta as usize).min(max_line_0)
        };

        let target = if delta < 0 && cur_line_0 == 0 {
            0
        } else if delta > 0 && cur_line_0 == max_line_0 {
            self.len_chars()
        } else {
            self.line_col_to_char(new_line_0 + 1, target_col)
        };

        self.update_cursor(target, extend);
        self.preferred_col = Some(target_col);
    }

    pub fn move_line_start(&mut self, extend: bool) {
        let line_idx = self.rope.char_to_line(self.selection.head);
        let line_start = self.rope.line_to_char(line_idx);
        self.update_cursor(line_start, extend);
        self.preferred_col = None;
    }

    pub fn move_line_end(&mut self, extend: bool) {
        let line_idx = self.rope.char_to_line(self.selection.head);
        let line_start = self.rope.line_to_char(line_idx);
        let line_len = self.line_len_without_newline(line_idx);
        self.update_cursor(line_start + line_len, extend);
        self.preferred_col = None;
    }

    pub fn move_doc_start(&mut self, extend: bool) {
        self.update_cursor(0, extend);
        self.preferred_col = None;
    }

    pub fn move_doc_end(&mut self, extend: bool) {
        self.update_cursor(self.len_chars(), extend);
        self.preferred_col = None;
    }

    pub fn select_word_at(&mut self, char_idx: usize) {
        let len = self.len_chars();
        if len == 0 {
            return;
        }
        let idx = char_idx.min(len.saturating_sub(1));
        let ch = self.rope.char(idx);
        let class = char_class(ch);
        let mut start = idx;
        while start > 0 && char_class(self.rope.char(start - 1)) == class {
            start -= 1;
        }
        let mut end = idx + 1;
        while end < len && char_class(self.rope.char(end)) == class {
            end += 1;
        }
        self.selection = Selection::range(start, end);
        self.preferred_col = None;
    }

    pub fn select_line_at(&mut self, char_idx: usize) {
        let clamped = char_idx.min(self.len_chars());
        let line_idx = self.rope.char_to_line(clamped);
        let start = self.rope.line_to_char(line_idx);
        let end = if line_idx + 1 < self.rope.len_lines() {
            self.rope.line_to_char(line_idx + 1)
        } else {
            self.len_chars()
        };
        self.selection = Selection::range(start, end);
        self.preferred_col = None;
    }

    pub fn goto_line(&mut self, line_1based: usize) {
        let target = self.line_col_to_char(line_1based.max(1), 1);
        self.set_caret(target);
    }

    fn update_cursor(&mut self, target: usize, extend: bool) {
        if extend {
            self.selection.head = target;
        } else {
            self.selection = Selection::caret(target);
        }
    }

    fn prev_word_boundary(&self, from: usize) -> usize {
        if from == 0 {
            return 0;
        }
        let mut idx = from;
        // Skip whitespace/newlines backwards first
        while idx > 0 && self.rope.char(idx - 1).is_whitespace() {
            idx -= 1;
            if idx < from && self.rope.char(idx) == '\n' {
                return idx;
            }
        }
        if idx == 0 {
            return 0;
        }
        let class = char_class(self.rope.char(idx - 1));
        while idx > 0 && char_class(self.rope.char(idx - 1)) == class {
            idx -= 1;
        }
        idx
    }

    fn next_word_boundary(&self, from: usize) -> usize {
        let len = self.len_chars();
        if from >= len {
            return len;
        }
        let mut idx = from;
        let first = self.rope.char(idx);
        if first == '\n' {
            return idx + 1;
        }
        let class = char_class(first);
        while idx < len && char_class(self.rope.char(idx)) == class {
            idx += 1;
        }
        while idx < len {
            let c = self.rope.char(idx);
            if c.is_whitespace() && c != '\n' {
                idx += 1;
            } else {
                break;
            }
        }
        idx
    }

    fn apply_edit(&mut self, start: usize, end: usize, insert: &str, kind: EditKind) {
        let before_sel = self.selection;
        let removed = if start < end {
            self.rope.slice(start..end).to_string()
        } else {
            String::new()
        };

        if start < end {
            self.rope.remove(start..end);
        }
        if !insert.is_empty() {
            self.rope.insert(start, insert);
        }

        let new_pos = start + insert.chars().count();
        let after_sel = Selection::caret(new_pos);
        self.selection = after_sel;
        self.preferred_col = None;
        self.redo_stack.clear();
        self.revision = self.revision.wrapping_add(1);

        let now = Instant::now();
        let can_coalesce = if let Some(last) = self.undo_stack.last_mut() {
            let recent = now.duration_since(last.timestamp) <= COALESCE_WINDOW;
            if recent && kind == EditKind::Insert && last.kind == EditKind::Insert {
                let last_end = last.start + last.inserted.chars().count();
                if start == last_end && removed.is_empty() {
                    last.inserted.push_str(insert);
                    last.after_sel = after_sel;
                    last.timestamp = now;
                    true
                } else {
                    false
                }
            } else if recent && kind == EditKind::Backspace && last.kind == EditKind::Backspace {
                if end == last.start && insert.is_empty() {
                    last.start = start;
                    let mut combined = removed.clone();
                    combined.push_str(&last.removed);
                    last.removed = combined;
                    last.after_sel = after_sel;
                    last.timestamp = now;
                    true
                } else {
                    false
                }
            } else if recent && kind == EditKind::Delete && last.kind == EditKind::Delete {
                if start == last.start && insert.is_empty() {
                    last.removed.push_str(&removed);
                    last.after_sel = after_sel;
                    last.timestamp = now;
                    true
                } else {
                    false
                }
            } else {
                false
            }
        } else {
            false
        };

        if !can_coalesce {
            self.undo_stack.push(UndoEntry {
                start,
                removed,
                inserted: insert.to_owned(),
                before_sel,
                after_sel,
                kind,
                timestamp: now,
            });
            if self.undo_stack.len() > MAX_UNDO_STEPS {
                self.undo_stack.remove(0);
            }
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum CharClass {
    Word,
    Whitespace,
    Punctuation,
}

fn char_class(ch: char) -> CharClass {
    if ch.is_alphanumeric() || ch == '_' {
        CharClass::Word
    } else if ch.is_whitespace() {
        CharClass::Whitespace
    } else {
        CharClass::Punctuation
    }
}
