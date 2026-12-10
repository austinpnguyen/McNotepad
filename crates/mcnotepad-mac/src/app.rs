use crate::editor::{EditorContextAction, EditorState, show_editor};
use crate::find_bar::{
    FindBarAction, FindBarState, GoToAction, GoToDialogState, show_find_bar, show_goto_dialog,
};
use crate::fonts::FontManager;
use crate::markdown_preview::show_markdown_preview;
use crate::menu_bar::{MenuAction, show_toolbar};
use crate::native_menu::NativeMenuBar;
use crate::settings_ui::{SettingsAction, show_settings_view};
use crate::status_bar::{StatusBarAction, show_status_bar};
use crate::tab_bar::{TabBarAction, show_tab_bar};
use crate::theme::Palette;
use eframe::egui::{
    self, CentralPanel, Key, Panel, Pos2, RichText, TextEdit, Vec2, ViewportCommand,
};
use mcnotepad_core::{
    AppSettings, Document, FormatAction, OpenFileBehavior, SessionState, StartupBehavior,
    TextBuffer, ThemeMode, allocate_note_path, apply_format, find_all, icloud_notes_dir,
    is_in_sync_dir, next_match_index, poll_changed_files, prev_match_index, replace_all,
    write_synced_note,
};
use std::collections::HashMap;
use std::path::PathBuf;
use std::process::Command;
use std::time::{Duration, Instant};

enum PendingClose {
    None,
    Tab(usize),
    Window,
}

#[derive(Default)]
struct InsertLinkDialog {
    open: bool,
    label: String,
    url: String,
    focus_next_frame: bool,
}

pub struct McNotepadApp {
    docs: Vec<Document>,
    closed_tabs: Vec<Document>,
    active_index: usize,
    next_doc_id: u64,
    untitled_counter: usize,
    settings: AppSettings,
    settings_open: bool,
    preview_md: bool,
    native_menu: NativeMenuBar,
    fonts: FontManager,
    palette: Palette,
    last_theme_check: Instant,
    editor_state: EditorState,
    find_state: FindBarState,
    goto_state: GoToDialogState,
    link_dialog: InsertLinkDialog,
    pending_close: PendingClose,
    allow_close_now: bool,
    session_dirty: bool,
    last_session_save: Instant,
    icloud_dir: Option<PathBuf>,
    icloud_known_mtimes: HashMap<PathBuf, u128>,
    last_icloud_poll: Instant,
    toast: Option<(String, Instant)>,
    last_window_title: String,
}

impl McNotepadApp {
    pub fn new(
        cc: &eframe::CreationContext<'_>,
        cli_files: Vec<PathBuf>,
        force_new_window: bool,
    ) -> Self {
        let settings = AppSettings::load();
        let palette = Palette::resolve(settings.theme);
        palette.apply_to_egui(&cc.egui_ctx);

        let mut fonts = FontManager::new();
        fonts.sync_editor_font(&cc.egui_ctx, &settings.font_family, settings.font_style);

        let mut next_doc_id = 1u64;
        let mut docs = Vec::new();
        let mut active_index = 0usize;

        if !force_new_window
            && settings.startup_behavior == StartupBehavior::ContinuePreviousSession
            && let Some(session) = SessionState::load()
        {
            let (restored, idx) = session.restore_documents(&mut next_doc_id);
            docs = restored;
            active_index = idx;
        }

        for path in cli_files {
            if let Ok(doc) = Document::from_file(next_doc_id, path) {
                next_doc_id += 1;
                docs.push(doc);
                active_index = docs.len() - 1;
            }
        }

        let mut untitled_counter = docs
            .iter()
            .map(|d| d.untitled_number)
            .max()
            .unwrap_or(0);

        if docs.is_empty() {
            untitled_counter += 1;
            docs.push(Document::new_untitled(next_doc_id, untitled_counter));
            next_doc_id += 1;
            active_index = 0;
        }

        let native_menu = NativeMenuBar::install(&settings);
        let icloud_dir = icloud_notes_dir(settings.icloud_sync_enabled);
        let mut app = Self {
            docs,
            closed_tabs: Vec::new(),
            active_index,
            next_doc_id,
            untitled_counter,
            settings,
            settings_open: false,
            preview_md: false,
            native_menu,
            fonts,
            palette,
            last_theme_check: Instant::now(),
            editor_state: EditorState::default(),
            find_state: FindBarState::new(),
            goto_state: GoToDialogState::default(),
            link_dialog: InsertLinkDialog::default(),
            pending_close: PendingClose::None,
            allow_close_now: false,
            session_dirty: false,
            last_session_save: Instant::now(),
            icloud_dir,
            icloud_known_mtimes: HashMap::new(),
            last_icloud_poll: Instant::now(),
            toast: None,
            last_window_title: String::new(),
        };

        if app.settings.icloud_sync_enabled && app.icloud_dir.is_some() {
            app.sync_icloud_pull(false);
        }
        app
    }

    fn active_doc(&self) -> &Document {
        &self.docs[self.active_index]
    }

    fn active_doc_mut(&mut self) -> &mut Document {
        &mut self.docs[self.active_index]
    }

    fn notify(&mut self, msg: impl Into<String>) {
        self.toast = Some((msg.into(), Instant::now()));
    }

    fn new_tab(&mut self) {
        self.untitled_counter += 1;
        let doc = Document::new_untitled(self.next_doc_id, self.untitled_counter);
        self.next_doc_id += 1;
        self.docs.push(doc);
        self.active_index = self.docs.len() - 1;
        self.settings_open = false;
        self.session_dirty = true;
    }

    fn new_icloud_tab(&mut self) {
        let Some(sync_dir) = self.icloud_dir.clone().or_else(|| icloud_notes_dir(true)) else {
            self.notify("iCloud Drive not available on this Mac");
            return;
        };
        self.icloud_dir = Some(sync_dir.clone());
        let path = allocate_note_path(&sync_dir, "Note");
        if let Ok(mtime) = write_synced_note(
            &path,
            "",
            mcnotepad_core::TextEncoding::Utf8,
            mcnotepad_core::LineEnding::Lf,
        ) {
            self.icloud_known_mtimes.insert(path.clone(), mtime);
            if let Ok(doc) = Document::from_file(self.next_doc_id, path) {
                self.next_doc_id += 1;
                self.docs.push(doc);
                self.active_index = self.docs.len() - 1;
                self.settings_open = false;
                self.session_dirty = true;
                self.notify("Created iCloud Drive note");
            }
        }
    }

    fn sync_icloud_pull(&mut self, notify_user: bool) {
        let Some(sync_dir) = self.icloud_dir.clone() else {
            return;
        };
        let (changes, _removed) = poll_changed_files(&sync_dir, &mut self.icloud_known_mtimes);
        let mut updated_count = 0usize;

        for change in changes {
            if let Some(existing) = self
                .docs
                .iter_mut()
                .find(|d| d.path.as_ref() == Some(&change.path))
            {
                // Apply remote update cleanly if content differs and tab isn't mid-unsaved local edit
                if !existing.is_dirty() && existing.buffer.to_string_full() != change.content {
                    let caret = existing.buffer.caret();
                    existing.buffer = TextBuffer::from_str(&change.content);
                    existing.buffer.set_caret(caret);
                    existing.encoding = change.encoding;
                    existing.line_ending = change.line_ending;
                    existing.saved_revision = existing.buffer.revision();
                    existing.metadata_dirty = false;
                    updated_count += 1;
                }
            } else {
                let mut doc = Document {
                    id: self.next_doc_id,
                    path: Some(change.path.clone()),
                    untitled_number: 0,
                    buffer: TextBuffer::from_str(&change.content),
                    encoding: change.encoding,
                    line_ending: change.line_ending,
                    saved_revision: 0,
                    metadata_dirty: false,
                    scroll_offset: [0.0, 0.0],
                };
                doc.saved_revision = doc.buffer.revision();
                self.next_doc_id += 1;

                // Replace the initial empty Untitled tab if it's the only untouched tab
                let replace_empty = self.docs.len() == 1
                    && self.docs[0].path.is_none()
                    && !self.docs[0].is_dirty()
                    && self.docs[0].buffer.is_empty();
                if replace_empty {
                    self.docs[0] = doc;
                    self.active_index = 0;
                } else {
                    self.docs.push(doc);
                }
                updated_count += 1;
            }
        }

        self.last_icloud_poll = Instant::now();
        if notify_user {
            if updated_count > 0 {
                self.notify(format!("Synced {} note(s) from iCloud Drive", updated_count));
            } else {
                self.notify("iCloud Drive is up to date");
            }
        }
    }

    fn sync_icloud_push_dirty(&mut self) {
        let Some(sync_dir) = self.icloud_dir.clone() else {
            return;
        };
        if !self.settings.icloud_sync_enabled {
            return;
        }
        for doc in &mut self.docs {
            if let Some(path) = doc.path.clone()
                && is_in_sync_dir(&path, &sync_dir)
                && doc.is_dirty()
            {
                let content = doc.buffer.to_string_full();
                if let Ok(mtime) = write_synced_note(&path, &content, doc.encoding, doc.line_ending)
                {
                    self.icloud_known_mtimes.insert(path, mtime);
                    doc.saved_revision = doc.buffer.revision();
                    doc.metadata_dirty = false;
                }
            }
        }
    }

    fn icloud_synced_tab_count(&self) -> usize {
        let Some(sync_dir) = &self.icloud_dir else {
            return 0;
        };
        self.docs
            .iter()
            .filter(|d| d.path.as_ref().is_some_and(|p| is_in_sync_dir(p, sync_dir)))
            .count()
    }

    fn reopen_closed_tab(&mut self) {
        if let Some(doc) = self.closed_tabs.pop() {
            self.docs.push(doc);
            self.active_index = self.docs.len() - 1;
            self.settings_open = false;
            self.session_dirty = true;
        }
    }

    fn spawn_new_window(&self, file: Option<&PathBuf>) {
        if let Ok(exe) = std::env::current_exe() {
            let mut cmd = Command::new(exe);
            cmd.arg("--new-window");
            if let Some(path) = file {
                cmd.arg(path);
            }
            let _ = cmd.spawn();
        }
    }

    fn open_files_dialog(&mut self) {
        let Some(paths) = rfd::FileDialog::new()
            .set_title("Open file")
            .add_filter(
                "Text Documents",
                &[
                    "txt", "md", "log", "json", "toml", "yaml", "yml", "xml", "csv", "rs", "swift",
                    "py", "js", "ts", "c", "cpp", "h", "sh", "ini", "cfg",
                ],
            )
            .add_filter("All Files", &["*"])
            .pick_files()
        else {
            return;
        };

        for path in paths {
            self.open_path(path);
        }
    }

    fn open_path(&mut self, path: PathBuf) {
        if self.settings.open_file_behavior == OpenFileBehavior::NewWindow {
            self.spawn_new_window(Some(&path));
            return;
        }

        // If already open in a tab, switch straight to it.
        if let Some(idx) = self
            .docs
            .iter()
            .position(|d| d.path.as_ref() == Some(&path))
        {
            self.active_index = idx;
            self.settings_open = false;
            return;
        }

        match Document::from_file(self.next_doc_id, path.clone()) {
            Ok(doc) => {
                self.next_doc_id += 1;
                self.settings.add_recent_file(path);
                self.settings.save();

                // Reuse the single clean Untitled tab if it's empty and untouched
                let replace_current = self.docs.len() == 1
                    && self.docs[0].path.is_none()
                    && !self.docs[0].is_dirty()
                    && self.docs[0].buffer.is_empty();

                if replace_current {
                    self.docs[0] = doc;
                    self.active_index = 0;
                } else {
                    self.docs.push(doc);
                    self.active_index = self.docs.len() - 1;
                }
                self.settings_open = false;
                self.session_dirty = true;
            }
            Err(err) => {
                self.notify(format!("Could not open file: {}", err));
            }
        }
    }

    fn save_tab(&mut self, idx: usize) -> bool {
        let existing_path = self.docs[idx].path.clone();
        if let Some(path) = existing_path {
            match self.docs[idx].save_to_path(&path) {
                Ok(()) => {
                    self.session_dirty = true;
                    self.notify(format!("Saved {}", self.docs[idx].display_title()));
                    true
                }
                Err(err) => {
                    self.notify(format!("Save failed: {}", err));
                    false
                }
            }
        } else {
            self.save_tab_as(idx)
        }
    }

    fn save_tab_as(&mut self, idx: usize) -> bool {
        let default_name = self.docs[idx]
            .path
            .as_ref()
            .and_then(|p| p.file_name())
            .and_then(|n| n.to_str())
            .map(ToOwned::to_owned)
            .unwrap_or_else(|| format!("{}.txt", self.docs[idx].display_title()));

        let Some(path) = rfd::FileDialog::new()
            .set_title("Save As")
            .set_file_name(&default_name)
            .add_filter("Text Documents (*.txt)", &["txt"])
            .add_filter("Markdown (*.md)", &["md"])
            .add_filter("All Files", &["*"])
            .save_file()
        else {
            return false;
        };

        match self.docs[idx].save_to_path(&path) {
            Ok(()) => {
                self.settings.add_recent_file(path);
                self.settings.save();
                self.session_dirty = true;
                self.notify(format!("Saved {}", self.docs[idx].display_title()));
                true
            }
            Err(err) => {
                self.notify(format!("Save failed: {}", err));
                false
            }
        }
    }

    fn save_all(&mut self) {
        let count = self.docs.len();
        for idx in 0..count {
            if self.docs[idx].is_dirty() {
                let _ = self.save_tab(idx);
            }
        }
    }

    fn request_close_tab(&mut self, idx: usize) {
        if idx >= self.docs.len() {
            return;
        }
        if self.docs[idx].is_dirty() {
            self.active_index = idx;
            self.pending_close = PendingClose::Tab(idx);
        } else {
            self.force_close_tab(idx);
        }
    }

    fn force_close_tab(&mut self, idx: usize) {
        if idx >= self.docs.len() {
            return;
        }
        let removed = self.docs.remove(idx);
        if !removed.buffer.is_empty() || removed.path.is_some() {
            self.closed_tabs.push(removed);
            if self.closed_tabs.len() > 20 {
                self.closed_tabs.remove(0);
            }
        }

        if self.docs.is_empty() {
            self.untitled_counter += 1;
            self.docs
                .push(Document::new_untitled(self.next_doc_id, self.untitled_counter));
            self.next_doc_id += 1;
            self.active_index = 0;
        } else if self.active_index >= self.docs.len() {
            self.active_index = self.docs.len() - 1;
        }
        self.session_dirty = true;
    }

    fn copy_to_clipboard(&mut self, ctx: &egui::Context, text: String) {
        ctx.copy_text(text.clone());
        if let Ok(mut cb) = arboard::Clipboard::new() {
            let _ = cb.set_text(text);
        }
    }

    fn paste_from_clipboard(&mut self) {
        if let Ok(mut cb) = arboard::Clipboard::new()
            && let Ok(text) = cb.get_text()
            && !text.is_empty()
        {
            self.active_doc_mut().buffer.insert_text(&text);
            self.editor_state.scroll_to_caret = true;
            self.session_dirty = true;
        }
    }

    fn search_web_selection(&self) {
        let selected = self.active_doc().buffer.selected_text();
        let trimmed = selected.trim();
        if trimmed.is_empty() {
            return;
        }
        let encoded = url_encode(trimmed);
        let url = format!("{}{}", self.settings.search_engine_url, encoded);
        let _ = Command::new("open").arg(url).spawn();
    }

    fn print_current_document(&mut self) {
        let title = self.active_doc().display_title();
        let content = self.active_doc().buffer.to_string_full();
        let tmp_txt = std::env::temp_dir().join(format!("McNotepad_{}.txt", sanitize_filename(&title)));
        let tmp_pdf = std::env::temp_dir().join(format!("McNotepad_{}.pdf", sanitize_filename(&title)));

        if std::fs::write(&tmp_txt, &content).is_err() {
            self.notify("Could not prepare document for printing");
            return;
        }

        // Convert plain text to PDF via macOS cupsfilter and open in Preview for standard Print dialog
        let converted = Command::new("/usr/sbin/cupsfilter")
            .arg("-m")
            .arg("application/pdf")
            .arg(&tmp_txt)
            .output();

        if let Ok(out) = converted
            && out.status.success()
            && std::fs::write(&tmp_pdf, &out.stdout).is_ok()
        {
            let _ = Command::new("open").arg("-a").arg("Preview").arg(&tmp_pdf).spawn();
            self.notify("Opened print preview");
        } else {
            let _ = Command::new("open").arg("-a").arg("TextEdit").arg(&tmp_txt).spawn();
            self.notify("Opened document in TextEdit for printing");
        }
    }

    fn refresh_find_matches(&mut self) {
        let doc_id = self.docs[self.active_index].id;
        let doc_rev = self.docs[self.active_index].buffer.revision();
        if !self.find_state.open || self.find_state.query.is_empty() {
            self.find_state.matches.clear();
            self.find_state.active_match = None;
            self.find_state.regex_error = None;
            self.find_state.mark_refreshed(doc_id, doc_rev);
            return;
        }
        if !self.find_state.needs_refresh(doc_id, doc_rev) {
            return;
        }
        let res = find_all(
            &self.docs[self.active_index].buffer,
            &self.find_state.query,
            &self.find_state.options,
        );
        self.find_state.matches = res.matches;
        self.find_state.regex_error = res.error;
        self.find_state.mark_refreshed(doc_id, doc_rev);

        // Snap active_match to match at or after caret
        let caret = self.docs[self.active_index].buffer.selection().start();
        self.find_state.active_match = self
            .find_state
            .matches
            .iter()
            .position(|m| m.start >= caret)
            .or_else(|| (!self.find_state.matches.is_empty()).then_some(0));
    }

    fn find_next(&mut self) {
        self.refresh_find_matches();
        let from = self.active_doc().buffer.selection().end();
        let next = next_match_index(
            &self.find_state.matches,
            from,
            self.find_state.options.wrap_around,
        );
        if let Some(idx) = next {
            let span = self.find_state.matches[idx];
            self.find_state.active_match = Some(idx);
            self.active_doc_mut().buffer.set_selection(span.start, span.end);
            self.editor_state.scroll_to_caret = true;
        } else if !self.find_state.query.is_empty() {
            self.notify(format!("Cannot find \"{}\"", self.find_state.query));
        }
    }

    fn find_prev(&mut self) {
        self.refresh_find_matches();
        let from = self.active_doc().buffer.selection().start();
        let prev = prev_match_index(
            &self.find_state.matches,
            from,
            self.find_state.options.wrap_around,
        );
        if let Some(idx) = prev {
            let span = self.find_state.matches[idx];
            self.find_state.active_match = Some(idx);
            self.active_doc_mut().buffer.set_selection(span.start, span.end);
            self.editor_state.scroll_to_caret = true;
        } else if !self.find_state.query.is_empty() {
            self.notify(format!("Cannot find \"{}\"", self.find_state.query));
        }
    }

    fn replace_current(&mut self) {
        self.refresh_find_matches();
        if self.find_state.matches.is_empty() {
            return;
        }
        let sel = self.active_doc().buffer.selection();
        let matches_sel = self
            .find_state
            .matches
            .iter()
            .position(|m| m.start == sel.start() && m.end == sel.end());

        if let Some(idx) = matches_sel {
            let span = self.find_state.matches[idx];
            let replacement = self.find_state.replacement.clone();
            self.active_doc_mut()
                .buffer
                .replace_range(span.start, span.end, &replacement);
            self.session_dirty = true;
            self.refresh_find_matches();
            self.find_next();
        } else {
            self.find_next();
        }
    }

    fn replace_all_matches(&mut self) {
        let query = self.find_state.query.clone();
        let replacement = self.find_state.replacement.clone();
        let opts = self.find_state.options.clone();
        match replace_all(&mut self.active_doc_mut().buffer, &query, &replacement, &opts) {
            Ok(count) => {
                self.session_dirty = true;
                self.refresh_find_matches();
                self.notify(format!("Replaced {} occurrence(s)", count));
            }
            Err(err) => {
                self.find_state.regex_error = Some(err);
            }
        }
    }

    fn open_find(&mut self, with_replace: bool) {
        let sel = self.active_doc().buffer.selected_text();
        if !sel.is_empty() && !sel.contains('\n') && sel.len() <= 120 {
            self.find_state.query = sel;
        }
        self.find_state.open = true;
        self.find_state.show_replace = with_replace;
        self.find_state.focus_query_next_frame = true;
        self.settings_open = false;
        self.refresh_find_matches();
    }

    fn open_goto(&mut self) {
        let cur = self.active_doc().buffer.cursor_position().line;
        self.goto_state.input = cur.to_string();
        self.goto_state.error = None;
        self.goto_state.open = true;
        self.goto_state.focus_next_frame = true;
    }

    fn save_session_if_enabled(&mut self) {
        if self.settings.startup_behavior == StartupBehavior::ContinuePreviousSession {
            let session = SessionState::capture(&self.docs, self.active_index);
            session.save();
        } else {
            SessionState::clear();
        }
        self.session_dirty = false;
        self.last_session_save = Instant::now();
    }

    fn execute_menu_action(&mut self, ctx: &egui::Context, action: MenuAction) {
        match action {
            MenuAction::None => {}
            MenuAction::NewTab => self.new_tab(),
            MenuAction::NewICloudTab => self.new_icloud_tab(),
            MenuAction::NewWindow => self.spawn_new_window(None),
            MenuAction::Open => self.open_files_dialog(),
            MenuAction::OpenRecent(path) => self.open_path(path),
            MenuAction::ClearRecent => {
                self.settings.recent_files.clear();
                self.settings.save();
            }
            MenuAction::Save => {
                let idx = self.active_index;
                self.save_tab(idx);
            }
            MenuAction::SaveAs => {
                let idx = self.active_index;
                self.save_tab_as(idx);
            }
            MenuAction::SaveAll => self.save_all(),
            MenuAction::Print => self.print_current_document(),
            MenuAction::CloseTab => self.request_close_tab(self.active_index),
            MenuAction::CloseWindow | MenuAction::Exit => {
                ctx.send_viewport_cmd(ViewportCommand::Close);
            }
            MenuAction::Undo => {
                if self.active_doc_mut().buffer.undo() {
                    self.editor_state.scroll_to_caret = true;
                    self.session_dirty = true;
                }
            }
            MenuAction::Redo => {
                if self.active_doc_mut().buffer.redo() {
                    self.editor_state.scroll_to_caret = true;
                    self.session_dirty = true;
                }
            }
            MenuAction::Cut => {
                let sel = self.active_doc().buffer.selected_text();
                if !sel.is_empty() {
                    self.copy_to_clipboard(ctx, sel);
                    self.active_doc_mut().buffer.backspace();
                    self.editor_state.scroll_to_caret = true;
                    self.session_dirty = true;
                }
            }
            MenuAction::Copy => {
                let sel = self.active_doc().buffer.selected_text();
                if !sel.is_empty() {
                    self.copy_to_clipboard(ctx, sel);
                }
            }
            MenuAction::Paste => self.paste_from_clipboard(),
            MenuAction::Delete => {
                self.active_doc_mut().buffer.delete_forward();
                self.session_dirty = true;
            }
            MenuAction::SearchWeb => self.search_web_selection(),
            MenuAction::Find => self.open_find(false),
            MenuAction::FindNext => self.find_next(),
            MenuAction::FindPrevious => self.find_prev(),
            MenuAction::Replace => self.open_find(true),
            MenuAction::GoTo => self.open_goto(),
            MenuAction::SelectAll => self.active_doc_mut().buffer.select_all(),
            MenuAction::TimeDate => {
                self.active_doc_mut().insert_time_date();
                self.editor_state.scroll_to_caret = true;
                self.session_dirty = true;
            }
            MenuAction::OpenFontSettings => self.settings_open = true,
            MenuAction::ZoomIn => {
                self.settings.zoom_in();
                self.settings.save();
            }
            MenuAction::ZoomOut => {
                self.settings.zoom_out();
                self.settings.save();
            }
            MenuAction::RestoreZoom => {
                self.settings.reset_zoom();
                self.settings.save();
            }
            MenuAction::ToggleStatusBar => {
                self.settings.show_status_bar = !self.settings.show_status_bar;
                self.settings.save();
            }
            MenuAction::ToggleWordWrap => {
                self.settings.word_wrap = !self.settings.word_wrap;
                self.settings.save();
            }
            MenuAction::ToggleLineNumbers => {
                self.settings.show_line_numbers = !self.settings.show_line_numbers;
                self.settings.save();
            }
            MenuAction::ToggleFormatting => {
                self.settings.formatting_enabled = !self.settings.formatting_enabled;
                self.settings.save();
            }
            MenuAction::ToggleMarkdownPreview => {
                self.preview_md = !self.preview_md;
                self.settings_open = false;
            }
            MenuAction::OpenInsertLink => {
                let sel = self.active_doc().buffer.selected_text();
                self.link_dialog.label = if sel.contains('\n') || sel.len() > 80 {
                    String::new()
                } else {
                    sel
                };
                self.link_dialog.url = "https://".to_owned();
                self.link_dialog.open = true;
                self.link_dialog.focus_next_frame = true;
            }
            MenuAction::InsertSnippet(snippet) => {
                self.preview_md = false;
                self.active_doc_mut().buffer.insert_text(&snippet);
                self.editor_state.scroll_to_caret = true;
                self.session_dirty = true;
            }
            MenuAction::Format(fmt_action) => {
                let before_rev = self.active_doc().buffer.revision();
                apply_format(&mut self.active_doc_mut().buffer, fmt_action);
                let after_rev = self.active_doc().buffer.revision();
                self.editor_state.scroll_to_caret = true;
                if after_rev != before_rev {
                    self.session_dirty = true;
                    if fmt_action == FormatAction::ClearFormatting {
                        self.notify("Cleared formatting");
                    }
                } else if fmt_action == FormatAction::ClearFormatting {
                    self.notify("No Markdown formatting on current line/selection");
                }
            }
            MenuAction::SyncICloudNow => {
                self.sync_icloud_push_dirty();
                self.sync_icloud_pull(true);
            }
            MenuAction::OpenICloudFolder => {
                if let Some(dir) = self.icloud_dir.clone().or_else(|| icloud_notes_dir(true)) {
                    let _ = Command::new("open").arg(&dir).spawn();
                }
            }
            MenuAction::ToggleICloudSync => {
                self.settings.icloud_sync_enabled = !self.settings.icloud_sync_enabled;
                self.settings.save();
                if self.settings.icloud_sync_enabled {
                    self.icloud_dir = icloud_notes_dir(true);
                    self.sync_icloud_pull(true);
                } else {
                    self.notify("iCloud Drive auto-sync paused");
                }
            }
            MenuAction::CycleTheme => {
                self.settings.theme = match self.settings.theme {
                    ThemeMode::System => {
                        if self.palette.is_dark {
                            ThemeMode::Light
                        } else {
                            ThemeMode::Dark
                        }
                    }
                    ThemeMode::Light => ThemeMode::Dark,
                    ThemeMode::Dark => ThemeMode::Light,
                };
                self.palette = Palette::resolve(self.settings.theme);
                self.palette.apply_to_egui(ctx);
                self.settings.save();
            }
        }
    }

    fn handle_shortcuts(&mut self, ctx: &egui::Context) {
        let dialog_blocking = !matches!(self.pending_close, PendingClose::None)
            || self.goto_state.open
            || self.link_dialog.open;
        if dialog_blocking {
            return;
        }

        let input_events = ctx.input(|i| i.events.clone());
        let find_has_focus = self.find_state.open && ctx.memory(|m| m.focused().is_some());

        for ev in input_events {
            let egui::Event::Key {
                key,
                pressed: true,
                modifiers,
                ..
            } = ev
            else {
                continue;
            };

            let cmd = modifiers.command || modifiers.mac_cmd;
            let shift = modifiers.shift;
            let alt = modifiers.alt;
            let ctrl = modifiers.ctrl;

            match key {
                Key::T if cmd && shift => self.reopen_closed_tab(),
                Key::T if cmd => self.new_tab(),
                Key::N if cmd && shift => self.spawn_new_window(None),
                Key::N if cmd => self.new_tab(),
                Key::O if cmd => self.open_files_dialog(),
                Key::S if cmd && alt => self.save_all(),
                Key::S if cmd && shift => {
                    let idx = self.active_index;
                    self.save_tab_as(idx);
                }
                Key::S if cmd => {
                    let idx = self.active_index;
                    self.save_tab(idx);
                }
                Key::W if cmd && shift => ctx.send_viewport_cmd(ViewportCommand::Close),
                Key::W if cmd => self.request_close_tab(self.active_index),
                Key::Q if cmd => ctx.send_viewport_cmd(ViewportCommand::Close),
                Key::P if cmd => self.print_current_document(),
                Key::Comma if cmd => self.settings_open = !self.settings_open,
                Key::F if cmd && !alt => self.open_find(false),
                Key::F if cmd && alt => self.open_find(true),
                Key::H if cmd => self.open_find(true),
                Key::G if cmd && shift => self.find_prev(),
                Key::G if cmd => self.find_next(),
                Key::G if ctrl => self.open_goto(),
                Key::L if cmd => self.open_goto(),
                Key::I if cmd && shift => self.new_icloud_tab(),
                Key::B if cmd && !find_has_focus && !self.settings_open => {
                    apply_format(&mut self.active_doc_mut().buffer, FormatAction::Bold);
                    self.session_dirty = true;
                }
                Key::I if cmd && !find_has_focus && !self.settings_open => {
                    apply_format(&mut self.active_doc_mut().buffer, FormatAction::Italic);
                    self.session_dirty = true;
                }
                Key::K if cmd && !find_has_focus && !self.settings_open => {
                    self.execute_menu_action(ctx, MenuAction::OpenInsertLink);
                }
                Key::M if cmd && shift && !self.settings_open => {
                    self.preview_md = !self.preview_md;
                }
                Key::E if cmd => self.search_web_selection(),
                Key::F3 if shift => self.find_prev(),
                Key::F3 => self.find_next(),
                Key::F5 if !self.settings_open => {
                    self.active_doc_mut().insert_time_date();
                    self.editor_state.scroll_to_caret = true;
                    self.session_dirty = true;
                }
                Key::Z if alt && !cmd => {
                    self.settings.word_wrap = !self.settings.word_wrap;
                    self.settings.save();
                }
                Key::Z if cmd && shift && !find_has_focus && !self.settings_open => {
                    if self.active_doc_mut().buffer.redo() {
                        self.editor_state.scroll_to_caret = true;
                        self.session_dirty = true;
                    }
                }
                Key::Z if cmd && !find_has_focus && !self.settings_open => {
                    if self.active_doc_mut().buffer.undo() {
                        self.editor_state.scroll_to_caret = true;
                        self.session_dirty = true;
                    }
                }
                Key::Y if cmd && !find_has_focus && !self.settings_open => {
                    if self.active_doc_mut().buffer.redo() {
                        self.editor_state.scroll_to_caret = true;
                        self.session_dirty = true;
                    }
                }
                Key::A if cmd && !find_has_focus && !self.settings_open => {
                    self.active_doc_mut().buffer.select_all();
                }
                Key::Equals | Key::Plus if cmd => {
                    self.settings.zoom_in();
                    self.settings.save();
                }
                Key::Minus if cmd => {
                    self.settings.zoom_out();
                    self.settings.save();
                }
                Key::Num0 if cmd => {
                    self.settings.reset_zoom();
                    self.settings.save();
                }
                Key::Tab if ctrl && shift => {
                    if !self.docs.is_empty() {
                        self.active_index = if self.active_index == 0 {
                            self.docs.len() - 1
                        } else {
                            self.active_index - 1
                        };
                        self.settings_open = false;
                    }
                }
                Key::Tab if ctrl => {
                    if !self.docs.is_empty() {
                        self.active_index = (self.active_index + 1) % self.docs.len();
                        self.settings_open = false;
                    }
                }
                Key::Escape => {
                    if self.settings_open {
                        self.settings_open = false;
                    } else if self.find_state.open {
                        self.find_state.open = false;
                    }
                }
                Key::Num1 if cmd => self.select_tab_number(0),
                Key::Num2 if cmd => self.select_tab_number(1),
                Key::Num3 if cmd => self.select_tab_number(2),
                Key::Num4 if cmd => self.select_tab_number(3),
                Key::Num5 if cmd => self.select_tab_number(4),
                Key::Num6 if cmd => self.select_tab_number(5),
                Key::Num7 if cmd => self.select_tab_number(6),
                Key::Num8 if cmd => self.select_tab_number(7),
                Key::Num9 if cmd => {
                    if !self.docs.is_empty() {
                        self.active_index = self.docs.len() - 1;
                        self.settings_open = false;
                    }
                }
                _ => {}
            }
        }
    }

    fn select_tab_number(&mut self, idx: usize) {
        if idx < self.docs.len() {
            self.active_index = idx;
            self.settings_open = false;
        }
    }

    fn handle_dropped_files(&mut self, ctx: &egui::Context) {
        let dropped: Vec<PathBuf> = ctx.input(|i| {
            i.raw
                .dropped_files
                .iter()
                .map(|f| f.path().to_path_buf())
                .collect()
        });
        for path in dropped {
            self.open_path(path);
        }
    }

    fn handle_window_close_request(&mut self, ctx: &egui::Context) {
        if ctx.input(|i| i.viewport().close_requested()) && !self.allow_close_now {
            if self.settings.startup_behavior == StartupBehavior::ContinuePreviousSession {
                self.save_session_if_enabled();
                self.settings.save();
                self.allow_close_now = true;
            } else {
                let any_dirty = self.docs.iter().any(|d| d.is_dirty());
                if any_dirty {
                    ctx.send_viewport_cmd(ViewportCommand::CancelClose);
                    self.pending_close = PendingClose::Window;
                } else {
                    self.settings.save();
                    self.allow_close_now = true;
                }
            }
        }
    }

    fn show_insert_link_dialog(&mut self, ctx: &egui::Context) {
        if !self.link_dialog.open {
            return;
        }
        let mut insert_now = false;
        let mut close_now = false;

        egui::Window::new("Insert Link")
            .collapsible(false)
            .resizable(false)
            .anchor(egui::Align2::CENTER_CENTER, Vec2::ZERO)
            .fixed_size(Vec2::new(340.0, 145.0))
            .show(ctx, |ui| {
                ui.label(RichText::new("Display text:").color(self.palette.text_secondary));
                let label_resp = ui.add_sized(
                    Vec2::new(ui.available_width(), 26.0),
                    TextEdit::singleline(&mut self.link_dialog.label).hint_text("Link text"),
                );
                if self.link_dialog.focus_next_frame {
                    label_resp.request_focus();
                    self.link_dialog.focus_next_frame = false;
                }
                ui.add_space(6.0);
                ui.label(RichText::new("URL:").color(self.palette.text_secondary));
                let url_resp = ui.add_sized(
                    Vec2::new(ui.available_width(), 26.0),
                    TextEdit::singleline(&mut self.link_dialog.url).hint_text("https://example.com"),
                );
                ui.add_space(10.0);

                let enter = (label_resp.has_focus() || url_resp.has_focus())
                    && ui.input(|i| i.key_pressed(Key::Enter));
                let esc = ui.input(|i| i.key_pressed(Key::Escape));

                ui.with_layout(egui::Layout::right_to_left(egui::Align::Center), |ui| {
                    if ui.button("Cancel").clicked() || esc {
                        close_now = true;
                    }
                    if ui.button("Insert").clicked() || enter {
                        insert_now = true;
                    }
                });
            });

        if insert_now {
            let url = self.link_dialog.url.trim().to_owned();
            let label = if self.link_dialog.label.trim().is_empty() {
                url.clone()
            } else {
                self.link_dialog.label.trim().to_owned()
            };
            let md = format!("[{}]({})", label, url);
            self.active_doc_mut().buffer.insert_text(&md);
            self.editor_state.scroll_to_caret = true;
            self.session_dirty = true;
            self.link_dialog.open = false;
        } else if close_now {
            self.link_dialog.open = false;
        }
    }

    fn show_unsaved_dialog(&mut self, ctx: &egui::Context) {
        let prompt = match self.pending_close {
            PendingClose::None => return,
            PendingClose::Tab(idx) => {
                let title = self
                    .docs
                    .get(idx)
                    .map(|d| d.display_title())
                    .unwrap_or_else(|| "Untitled".to_owned());
                format!("Do you want to save changes to {}?", title)
            }
            PendingClose::Window => {
                "You have unsaved changes. Save all modified tabs before closing?".to_owned()
            }
        };

        let mut close_window = false;
        let mut finish_close_tab: Option<usize> = None;
        let mut clear_pending = false;

        egui::Window::new("McNotepad")
            .collapsible(false)
            .resizable(false)
            .anchor(egui::Align2::CENTER_CENTER, Vec2::ZERO)
            .fixed_size(Vec2::new(380.0, 115.0))
            .show(ctx, |ui| {
                ui.label(RichText::new(prompt).color(self.palette.text_primary));
                ui.add_space(16.0);
                ui.horizontal(|ui| {
                    if ui.button("Save").clicked() {
                        match self.pending_close {
                            PendingClose::Tab(idx) => {
                                if self.save_tab(idx) {
                                    finish_close_tab = Some(idx);
                                    clear_pending = true;
                                }
                            }
                            PendingClose::Window => {
                                self.save_all();
                                if !self.docs.iter().any(|d| d.is_dirty()) {
                                    close_window = true;
                                    clear_pending = true;
                                }
                            }
                            PendingClose::None => {}
                        }
                    }
                    if ui.button("Don't save").clicked() {
                        match self.pending_close {
                            PendingClose::Tab(idx) => {
                                finish_close_tab = Some(idx);
                                clear_pending = true;
                            }
                            PendingClose::Window => {
                                close_window = true;
                                clear_pending = true;
                            }
                            PendingClose::None => {}
                        }
                    }
                    if ui.button("Cancel").clicked()
                        || ui.input(|i| i.key_pressed(Key::Escape))
                    {
                        clear_pending = true;
                    }
                });
            });

        if clear_pending {
            self.pending_close = PendingClose::None;
        }
        if let Some(idx) = finish_close_tab {
            self.force_close_tab(idx);
        }
        if close_window {
            self.allow_close_now = true;
            ctx.send_viewport_cmd(ViewportCommand::Close);
        }
    }
}

impl eframe::App for McNotepadApp {
    fn ui(&mut self, ui: &mut egui::Ui, _frame: &mut eframe::Frame) {
        let ctx = ui.ctx().clone();

        // Periodically re-check macOS light/dark mode if ThemeMode::System is active
        if self.settings.theme == mcnotepad_core::ThemeMode::System
            && self.last_theme_check.elapsed() >= Duration::from_secs(2)
        {
            self.last_theme_check = Instant::now();
            let resolved = Palette::resolve(self.settings.theme);
            if resolved.is_dark != self.palette.is_dark {
                self.palette = resolved;
                self.palette.apply_to_egui(&ctx);
            }
        }

        self.fonts
            .sync_editor_font(&ctx, &self.settings.font_family, self.settings.font_style);

        // Poll native macOS top menu bar events & sync checkmarks
        for native_action in self.native_menu.poll_actions() {
            self.execute_menu_action(&ctx, native_action);
        }
        self.native_menu
            .sync_checkmarks(&self.settings, self.preview_md);

        self.handle_window_close_request(&ctx);
        self.handle_dropped_files(&ctx);
        self.handle_shortcuts(&ctx);

        // Update native window title when active tab or dirty status changes
        let new_title = self.active_doc().window_title();
        if new_title != self.last_window_title {
            self.last_window_title = new_title.clone();
            ctx.send_viewport_cmd(ViewportCommand::Title(new_title));
        }

        // Throttled session & iCloud Drive auto-save + background pull
        if self.session_dirty && self.last_session_save.elapsed() >= Duration::from_millis(750) {
            self.sync_icloud_push_dirty();
            self.save_session_if_enabled();
        }
        if self.settings.icloud_sync_enabled
            && self.icloud_dir.is_some()
            && self.last_icloud_poll.elapsed() >= Duration::from_millis(1600)
        {
            self.sync_icloud_pull(false);
        }

        // 1. Top Tab Bar (Windows 11 rounded tabs + "+" + Settings gear)
        Panel::top("mcnotepad_tab_bar")
            .frame(egui::Frame::NONE)
            .show(ui, |ui| {
                let tab_action = show_tab_bar(
                    ui,
                    &self.docs,
                    self.active_index,
                    self.settings_open,
                    &self.palette,
                );
                match tab_action {
                    TabBarAction::None => {}
                    TabBarAction::Select(idx) => {
                        self.active_index = idx;
                        self.settings_open = false;
                        self.session_dirty = true;
                    }
                    TabBarAction::Close(idx) => self.request_close_tab(idx),
                    TabBarAction::NewTab => self.new_tab(),
                    TabBarAction::ToggleSettings => self.settings_open = !self.settings_open,
                }
            });

        // 2. Clean Formatting & Preview Toolbar (only shown when Formatting Toolbar is enabled)
        if !self.settings_open && (self.settings.formatting_enabled || self.preview_md) {
            Panel::top("mcnotepad_toolbar")
                .frame(egui::Frame::NONE)
                .show(ui, |ui| {
                    let icloud_avail = self.icloud_dir.is_some();
                    let icloud_count = self.icloud_synced_tab_count();
                    let action = show_toolbar(
                        ui,
                        &self.settings,
                        self.preview_md,
                        icloud_avail,
                        icloud_count,
                        &self.palette,
                    );
                    self.execute_menu_action(&ctx, action);
                });
        }

        // 3. Bottom Status Bar (Windows 11 layout)
        if !self.settings_open && self.settings.show_status_bar {
            Panel::bottom("mcnotepad_status_bar")
                .frame(egui::Frame::NONE)
                .show(ui, |ui| {
                    let status_action = show_status_bar(
                        ui,
                        self.active_doc(),
                        self.settings.zoom_percent,
                        &self.palette,
                    );
                    match status_action {
                        StatusBarAction::None => {}
                        StatusBarAction::OpenGoToLine => self.open_goto(),
                        StatusBarAction::SetEncoding(enc) => {
                            self.active_doc_mut().set_encoding(enc);
                            self.session_dirty = true;
                        }
                        StatusBarAction::SetLineEnding(eol) => {
                            self.active_doc_mut().set_line_ending(eol);
                            self.session_dirty = true;
                        }
                        StatusBarAction::ZoomIn => {
                            self.settings.zoom_in();
                            self.settings.save();
                        }
                        StatusBarAction::ZoomOut => {
                            self.settings.zoom_out();
                            self.settings.save();
                        }
                        StatusBarAction::ResetZoom => {
                            self.settings.reset_zoom();
                            self.settings.save();
                        }
                    }
                });
        }

        // 4. Main Central Area: Settings view OR High-Speed Virtualized Rope Text Editor
        let mut editor_top_right = Pos2::new(800.0, 68.0);
        CentralPanel::default()
            .frame(egui::Frame::NONE.fill(self.palette.editor_bg))
            .show(ui, |ui| {
                editor_top_right = ui.max_rect().right_top();

                if self.settings_open {
                    let icloud_display = self
                        .icloud_dir
                        .as_ref()
                        .map(|_| "iCloud Drive/McNotepad");
                    let s_action = show_settings_view(
                        ui,
                        &mut self.settings,
                        &self.fonts,
                        icloud_display,
                        &self.palette,
                    );
                    match s_action {
                        SettingsAction::None => {}
                        SettingsAction::Close => self.settings_open = false,
                        SettingsAction::Changed => {
                            self.palette = Palette::resolve(self.settings.theme);
                            self.palette.apply_to_egui(&ctx);
                            self.fonts.sync_editor_font(
                                &ctx,
                                &self.settings.font_family,
                                self.settings.font_style,
                            );
                            if self.settings.icloud_sync_enabled && self.icloud_dir.is_none() {
                                self.icloud_dir = icloud_notes_dir(true);
                            }
                            self.settings.save();
                        }
                        SettingsAction::SyncICloudNow => {
                            self.sync_icloud_push_dirty();
                            self.sync_icloud_pull(true);
                        }
                        SettingsAction::OpenICloudFolder => {
                            if let Some(dir) =
                                self.icloud_dir.clone().or_else(|| icloud_notes_dir(true))
                            {
                                let _ = Command::new("open").arg(&dir).spawn();
                            }
                        }
                        SettingsAction::ResetDefaults => {
                            self.settings = AppSettings::default();
                            self.palette = Palette::resolve(self.settings.theme);
                            self.palette.apply_to_egui(&ctx);
                            self.fonts.sync_editor_font(
                                &ctx,
                                &self.settings.font_family,
                                self.settings.font_style,
                            );
                            self.settings.save();
                            self.notify("Settings reset to defaults");
                        }
                    }
                } else if self.preview_md {
                    let font_size = self.settings.effective_font_size();
                    let palette = self.palette;
                    let doc = &mut self.docs[self.active_index];
                    if show_markdown_preview(ui, doc, font_size, &palette) {
                        self.session_dirty = true;
                    }
                } else {
                    self.refresh_find_matches();

                    let block_keyboard = !matches!(self.pending_close, PendingClose::None)
                        || self.goto_state.open
                        || self.link_dialog.open
                        || (self.find_state.open && ctx.memory(|m| m.focused().is_some()));

                    let font_size = self.settings.effective_font_size();
                    let word_wrap = self.settings.word_wrap;
                    let formatting_enabled = self.settings.formatting_enabled;
                    let show_line_numbers = self.settings.show_line_numbers;
                    let tab_width = self.settings.tab_width;
                    let auto_indent = self.settings.auto_indent;
                    let matches = self.find_state.matches.clone();
                    let active_match = self.find_state.active_match;
                    let palette = self.palette;

                    let doc = &mut self.docs[self.active_index];
                    let ed_out = show_editor(
                        ui,
                        doc,
                        &mut self.editor_state,
                        &palette,
                        font_size,
                        word_wrap,
                        formatting_enabled,
                        show_line_numbers,
                        tab_width,
                        auto_indent,
                        &matches,
                        active_match,
                        block_keyboard,
                    );

                    if ed_out.modified {
                        self.session_dirty = true;
                    }
                    if let Some(copied) = ed_out.copied_text {
                        self.copy_to_clipboard(&ctx, copied);
                    }
                    match ed_out.context_action {
                        EditorContextAction::None => {}
                        EditorContextAction::Undo => self.execute_menu_action(&ctx, MenuAction::Undo),
                        EditorContextAction::Redo => self.execute_menu_action(&ctx, MenuAction::Redo),
                        EditorContextAction::Cut => self.execute_menu_action(&ctx, MenuAction::Cut),
                        EditorContextAction::Copy => self.execute_menu_action(&ctx, MenuAction::Copy),
                        EditorContextAction::Paste => self.execute_menu_action(&ctx, MenuAction::Paste),
                        EditorContextAction::Delete => self.execute_menu_action(&ctx, MenuAction::Delete),
                        EditorContextAction::SelectAll => self.execute_menu_action(&ctx, MenuAction::SelectAll),
                        EditorContextAction::SearchWeb => self.execute_menu_action(&ctx, MenuAction::SearchWeb),
                        EditorContextAction::TimeDate => self.execute_menu_action(&ctx, MenuAction::TimeDate),
                        EditorContextAction::ZoomIn => self.execute_menu_action(&ctx, MenuAction::ZoomIn),
                        EditorContextAction::ZoomOut => self.execute_menu_action(&ctx, MenuAction::ZoomOut),
                    }
                }
            });

        // 5. Floating Find & Replace pill overlay
        if !self.settings_open {
            let find_action =
                show_find_bar(&ctx, editor_top_right, &mut self.find_state, &self.palette);
            match find_action {
                FindBarAction::None => {}
                FindBarAction::FindNext => self.find_next(),
                FindBarAction::FindPrev => self.find_prev(),
                FindBarAction::ReplaceOne => self.replace_current(),
                FindBarAction::ReplaceAll => self.replace_all_matches(),
                FindBarAction::Close => self.find_state.open = false,
            }
        }

        // 6. Go To Line dialog
        let max_lines = self.active_doc().buffer.len_lines();
        match show_goto_dialog(&ctx, &mut self.goto_state, max_lines, &self.palette) {
            GoToAction::None => {}
            GoToAction::Jump(line) => {
                self.active_doc_mut().buffer.goto_line(line);
                self.editor_state.scroll_to_caret = true;
                self.goto_state.open = false;
            }
            GoToAction::Close => self.goto_state.open = false,
        }

        // 7. Insert Link & Unsaved changes dialogs
        self.show_insert_link_dialog(&ctx);
        self.show_unsaved_dialog(&ctx);

        // 8. Transient subtle toast notification (e.g., "Saved notes.txt")
        if let Some((msg, shown_at)) = &self.toast {
            if shown_at.elapsed() < Duration::from_secs(2) {
                egui::Area::new(egui::Id::unique("mcnotepad_toast"))
                    .order(egui::Order::Tooltip)
                    .anchor(egui::Align2::CENTER_BOTTOM, Vec2::new(0.0, -38.0))
                    .show(&ctx, |ui| {
                        egui::Frame::NONE
                            .fill(self.palette.panel_bg)
                            .stroke(egui::Stroke::new(1.0, self.palette.border))
                            .corner_radius(egui::CornerRadius::same(6))
                            .inner_margin(egui::Margin::symmetric(12, 6))
                            .show(ui, |ui| {
                                ui.label(
                                    RichText::new(msg)
                                        .font(egui::FontId::proportional(12.0))
                                        .color(self.palette.text_primary),
                                );
                            });
                    });
                ctx.request_repaint_after(Duration::from_millis(250));
            } else {
                self.toast = None;
            }
        }
    }
}

fn url_encode(input: &str) -> String {
    let mut out = String::with_capacity(input.len() * 2);
    for b in input.bytes() {
        match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                out.push(b as char);
            }
            b' ' => out.push('+'),
            _ => out.push_str(&format!("%{:02X}", b)),
        }
    }
    out
}

fn sanitize_filename(name: &str) -> String {
    name.chars()
        .map(|c| if c.is_alphanumeric() || c == '_' || c == '-' { c } else { '_' })
        .take(40)
        .collect()
}
