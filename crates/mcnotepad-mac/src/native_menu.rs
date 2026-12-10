use crate::menu_bar::MenuAction;
use mcnotepad_core::{AppSettings, FormatAction};
use muda::{
    CheckMenuItem, Menu, MenuEvent, MenuId, MenuItem, PredefinedMenuItem, Submenu,
    accelerator::{Accelerator, Code, Modifiers},
};

/// Native macOS top system Menu Bar (`McNotepad | File | Edit | Format | View | Window`).
pub struct NativeMenuBar {
    _menu: Menu,
    word_wrap_item: CheckMenuItem,
    status_bar_item: CheckMenuItem,
    line_numbers_item: CheckMenuItem,
    formatting_bar_item: CheckMenuItem,
    preview_md_item: CheckMenuItem,
    icloud_sync_item: CheckMenuItem,
}

impl NativeMenuBar {
    pub fn install(settings: &AppSettings) -> Self {
        let menu = Menu::new();

        // 1. Apple App Menu (`McNotepad`)
        let app_menu = Submenu::new("McNotepad", true);
        let _ = app_menu.append_items(&[
            &PredefinedMenuItem::about(Some("About McNotepad"), None),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id(
                "app.settings",
                "Settings…",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::Comma)),
            ),
            &PredefinedMenuItem::separator(),
            &PredefinedMenuItem::services(None),
            &PredefinedMenuItem::separator(),
            &PredefinedMenuItem::hide(Some("Hide McNotepad")),
            &PredefinedMenuItem::hide_others(None),
            &PredefinedMenuItem::show_all(None),
            &PredefinedMenuItem::separator(),
            &PredefinedMenuItem::quit(Some("Quit McNotepad")),
        ]);

        // 2. File Menu (Windows 11 Notepad items + native macOS shortcuts)
        let file_menu = Submenu::new("File", true);
        let _ = file_menu.append_items(&[
            &MenuItem::with_id(
                "file.new_tab",
                "New Tab",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyT)),
            ),
            &MenuItem::with_id(
                "file.new_icloud",
                "New iCloud Note",
                true,
                Some(Accelerator::new(
                    Some(Modifiers::SUPER | Modifiers::SHIFT),
                    Code::KeyI,
                )),
            ),
            &MenuItem::with_id(
                "file.new_window",
                "New Window",
                true,
                Some(Accelerator::new(
                    Some(Modifiers::SUPER | Modifiers::SHIFT),
                    Code::KeyN,
                )),
            ),
            &MenuItem::with_id(
                "file.open",
                "Open…",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyO)),
            ),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id(
                "file.save",
                "Save",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyS)),
            ),
            &MenuItem::with_id(
                "file.save_as",
                "Save As…",
                true,
                Some(Accelerator::new(
                    Some(Modifiers::SUPER | Modifiers::SHIFT),
                    Code::KeyS,
                )),
            ),
            &MenuItem::with_id(
                "file.save_all",
                "Save All",
                true,
                Some(Accelerator::new(
                    Some(Modifiers::SUPER | Modifiers::ALT),
                    Code::KeyS,
                )),
            ),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id(
                "file.print",
                "Print…",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyP)),
            ),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id(
                "file.close_tab",
                "Close Tab",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyW)),
            ),
            &MenuItem::with_id(
                "file.close_window",
                "Close Window",
                true,
                Some(Accelerator::new(
                    Some(Modifiers::SUPER | Modifiers::SHIFT),
                    Code::KeyW,
                )),
            ),
        ]);

        // 3. Edit Menu
        let edit_menu = Submenu::new("Edit", true);
        let _ = edit_menu.append_items(&[
            &MenuItem::with_id(
                "edit.undo",
                "Undo",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyZ)),
            ),
            &MenuItem::with_id(
                "edit.redo",
                "Redo",
                true,
                Some(Accelerator::new(
                    Some(Modifiers::SUPER | Modifiers::SHIFT),
                    Code::KeyZ,
                )),
            ),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id(
                "edit.cut",
                "Cut",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyX)),
            ),
            &MenuItem::with_id(
                "edit.copy",
                "Copy",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyC)),
            ),
            &MenuItem::with_id(
                "edit.paste",
                "Paste",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyV)),
            ),
            &MenuItem::with_id("edit.delete", "Delete", true, None),
            &MenuItem::with_id(
                "edit.select_all",
                "Select All",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyA)),
            ),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id(
                "edit.find",
                "Find…",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyF)),
            ),
            &MenuItem::with_id(
                "edit.find_next",
                "Find Next",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyG)),
            ),
            &MenuItem::with_id(
                "edit.find_prev",
                "Find Previous",
                true,
                Some(Accelerator::new(
                    Some(Modifiers::SUPER | Modifiers::SHIFT),
                    Code::KeyG,
                )),
            ),
            &MenuItem::with_id(
                "edit.replace",
                "Replace…",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyH)),
            ),
            &MenuItem::with_id(
                "edit.goto",
                "Go to Line…",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyL)),
            ),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id(
                "edit.time_date",
                "Insert Time/Date",
                true,
                Some(Accelerator::new(None, Code::F5)),
            ),
            &MenuItem::with_id(
                "edit.search_web",
                "Search the Web",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyE)),
            ),
        ]);

        // 4. Format Menu (Apple native convention + Windows 11 Notepad formatting!)
        let format_menu = Submenu::new("Format", true);
        let word_wrap_item = CheckMenuItem::with_id(
            "format.word_wrap",
            "Word Wrap",
            true,
            settings.word_wrap,
            Some(Accelerator::new(Some(Modifiers::ALT), Code::KeyZ)),
        );
        let _ = format_menu.append_items(&[
            &MenuItem::with_id(
                "format.bold",
                "Bold",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyB)),
            ),
            &MenuItem::with_id(
                "format.italic",
                "Italic",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyI)),
            ),
            &MenuItem::with_id("format.code", "Inline Code", true, None),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id("format.h1", "Title (Heading 1)", true, None),
            &MenuItem::with_id("format.h2", "Heading 2", true, None),
            &MenuItem::with_id("format.h3", "Heading 3", true, None),
            &MenuItem::with_id("format.body", "Body Text", true, None),
            &PredefinedMenuItem::separator(),
            &MenuItem::with_id("format.bullet", "Bulleted List", true, None),
            &MenuItem::with_id("format.numbered", "Numbered List", true, None),
            &MenuItem::with_id("format.checklist", "Checklist (- [ ])", true, None),
            &MenuItem::with_id(
                "format.link",
                "Insert Link…",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::KeyK)),
            ),
            &MenuItem::with_id("format.clear", "Clear Formatting", true, None),
            &PredefinedMenuItem::separator(),
            &word_wrap_item,
            &MenuItem::with_id("format.font", "Font…", true, None),
        ]);

        // 5. View Menu
        let view_menu = Submenu::new("View", true);
        let status_bar_item = CheckMenuItem::with_id(
            "view.status_bar",
            "Status Bar",
            true,
            settings.show_status_bar,
            None,
        );
        let line_numbers_item = CheckMenuItem::with_id(
            "view.line_numbers",
            "Line Numbers",
            true,
            settings.show_line_numbers,
            None,
        );
        let formatting_bar_item = CheckMenuItem::with_id(
            "view.formatting_bar",
            "Formatting Toolbar",
            true,
            settings.formatting_enabled,
            None,
        );
        let preview_md_item = CheckMenuItem::with_id(
            "view.preview_md",
            "Markdown Preview",
            true,
            false,
            Some(Accelerator::new(
                Some(Modifiers::SUPER | Modifiers::SHIFT),
                Code::KeyM,
            )),
        );
        let icloud_sync_item = CheckMenuItem::with_id(
            "view.icloud_toggle",
            "Auto-Sync iCloud Drive",
            true,
            settings.icloud_sync_enabled,
            None,
        );
        let _ = view_menu.append_items(&[
            &MenuItem::with_id(
                "view.zoom_in",
                "Zoom In",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::Equal)),
            ),
            &MenuItem::with_id(
                "view.zoom_out",
                "Zoom Out",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::Minus)),
            ),
            &MenuItem::with_id(
                "view.zoom_reset",
                "Restore Default Zoom",
                true,
                Some(Accelerator::new(Some(Modifiers::SUPER), Code::Digit0)),
            ),
            &PredefinedMenuItem::separator(),
            &preview_md_item,
            &formatting_bar_item,
            &status_bar_item,
            &line_numbers_item,
            &PredefinedMenuItem::separator(),
            &icloud_sync_item,
            &MenuItem::with_id("view.icloud_sync_now", "Sync iCloud Drive Now", true, None),
            &MenuItem::with_id(
                "view.icloud_open",
                "Open iCloud Folder in Finder",
                true,
                None,
            ),
        ]);

        // 6. Window Menu
        let window_menu = Submenu::new("Window", true);
        let _ = window_menu.append_items(&[
            &PredefinedMenuItem::minimize(None),
            &PredefinedMenuItem::maximize(None),
            &PredefinedMenuItem::separator(),
            &PredefinedMenuItem::fullscreen(None),
        ]);

        let _ = menu.append_items(&[
            &app_menu,
            &file_menu,
            &edit_menu,
            &format_menu,
            &view_menu,
            &window_menu,
        ]);

        #[cfg(target_os = "macos")]
        {
            menu.init_for_nsapp();
            window_menu.set_as_windows_menu_for_nsapp();
        }

        Self {
            _menu: menu,
            word_wrap_item,
            status_bar_item,
            line_numbers_item,
            formatting_bar_item,
            preview_md_item,
            icloud_sync_item,
        }
    }

    pub fn sync_checkmarks(&self, settings: &AppSettings, preview_md: bool) {
        self.word_wrap_item.set_checked(settings.word_wrap);
        self.status_bar_item.set_checked(settings.show_status_bar);
        self.line_numbers_item
            .set_checked(settings.show_line_numbers);
        self.formatting_bar_item
            .set_checked(settings.formatting_enabled);
        self.preview_md_item.set_checked(preview_md);
        self.icloud_sync_item
            .set_checked(settings.icloud_sync_enabled);
    }

    pub fn poll_actions(&self) -> Vec<MenuAction> {
        let mut actions = Vec::new();
        while let Ok(ev) = MenuEvent::receiver().try_recv() {
            if let Some(act) = map_menu_id(&ev.id) {
                actions.push(act);
            }
        }
        actions
    }
}

fn map_menu_id(id: &MenuId) -> Option<MenuAction> {
    Some(match id.0.as_str() {
        "app.settings" | "format.font" => MenuAction::OpenFontSettings,
        "file.new_tab" => MenuAction::NewTab,
        "file.new_icloud" => MenuAction::NewICloudTab,
        "file.new_window" => MenuAction::NewWindow,
        "file.open" => MenuAction::Open,
        "file.save" => MenuAction::Save,
        "file.save_as" => MenuAction::SaveAs,
        "file.save_all" => MenuAction::SaveAll,
        "file.print" => MenuAction::Print,
        "file.close_tab" => MenuAction::CloseTab,
        "file.close_window" => MenuAction::CloseWindow,
        "edit.undo" => MenuAction::Undo,
        "edit.redo" => MenuAction::Redo,
        "edit.cut" => MenuAction::Cut,
        "edit.copy" => MenuAction::Copy,
        "edit.paste" => MenuAction::Paste,
        "edit.delete" => MenuAction::Delete,
        "edit.select_all" => MenuAction::SelectAll,
        "edit.find" => MenuAction::Find,
        "edit.find_next" => MenuAction::FindNext,
        "edit.find_prev" => MenuAction::FindPrevious,
        "edit.replace" => MenuAction::Replace,
        "edit.goto" => MenuAction::GoTo,
        "edit.time_date" => MenuAction::TimeDate,
        "edit.search_web" => MenuAction::SearchWeb,
        "format.bold" => MenuAction::Format(FormatAction::Bold),
        "format.italic" => MenuAction::Format(FormatAction::Italic),
        "format.code" => MenuAction::Format(FormatAction::InlineCode),
        "format.h1" => MenuAction::Format(FormatAction::Heading(1)),
        "format.h2" => MenuAction::Format(FormatAction::Heading(2)),
        "format.h3" => MenuAction::Format(FormatAction::Heading(3)),
        "format.body" => MenuAction::Format(FormatAction::Heading(0)),
        "format.bullet" => MenuAction::Format(FormatAction::BulletList),
        "format.numbered" => MenuAction::Format(FormatAction::NumberedList),
        "format.checklist" => MenuAction::Format(FormatAction::Checklist),
        "format.link" => MenuAction::OpenInsertLink,
        "format.clear" => MenuAction::Format(FormatAction::ClearFormatting),
        "format.word_wrap" => MenuAction::ToggleWordWrap,
        "view.zoom_in" => MenuAction::ZoomIn,
        "view.zoom_out" => MenuAction::ZoomOut,
        "view.zoom_reset" => MenuAction::RestoreZoom,
        "view.status_bar" => MenuAction::ToggleStatusBar,
        "view.line_numbers" => MenuAction::ToggleLineNumbers,
        "view.formatting_bar" => MenuAction::ToggleFormatting,
        "view.preview_md" => MenuAction::ToggleMarkdownPreview,
        "view.icloud_toggle" => MenuAction::ToggleICloudSync,
        "view.icloud_sync_now" => MenuAction::SyncICloudNow,
        "view.icloud_open" => MenuAction::OpenICloudFolder,
        _ => return None,
    })
}
