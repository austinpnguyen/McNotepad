use crate::theme::Palette;
use eframe::egui::{self, Align, Button, FontId, Layout, RichText, Stroke, Vec2};
use mcnotepad_core::AppSettings;
use std::path::PathBuf;

#[derive(Debug, Clone)]
pub enum MenuAction {
    None,
    NewTab,
    NewWindow,
    Open,
    OpenRecent(PathBuf),
    ClearRecent,
    Save,
    SaveAs,
    SaveAll,
    Print,
    CloseTab,
    CloseWindow,
    Exit,
    Undo,
    Redo,
    Cut,
    Copy,
    Paste,
    Delete,
    SearchWeb,
    Find,
    FindNext,
    FindPrevious,
    Replace,
    GoTo,
    SelectAll,
    TimeDate,
    OpenFontSettings,
    ZoomIn,
    ZoomOut,
    RestoreZoom,
    ToggleStatusBar,
    ToggleWordWrap,
}

pub fn show_menu_bar(
    ui: &mut egui::Ui,
    settings: &AppSettings,
    can_undo: bool,
    can_redo: bool,
    has_selection: bool,
    palette: &Palette,
) -> MenuAction {
    let mut action = MenuAction::None;

    let frame = egui::Frame::NONE
        .fill(palette.menu_bar_bg)
        .stroke(Stroke::new(1.0, palette.subtle_border))
        .inner_margin(egui::Margin {
            left: 8,
            right: 8,
            top: 3,
            bottom: 3,
        });

    frame.show(ui, |ui| {
        ui.set_min_height(26.0);
        egui::MenuBar::new().ui(ui, |ui| {
            ui.spacing_mut().item_spacing = Vec2::new(6.0, 2.0);

            ui.menu_button(
                RichText::new("File")
                    .font(FontId::proportional(13.0))
                    .color(palette.text_primary),
                |ui| {
                    ui.set_min_width(230.0);
                    if menu_item(ui, "New tab", "⌘T", true, palette) {
                        action = MenuAction::NewTab;
                        ui.close();
                    }
                    if menu_item(ui, "New window", "⇧⌘N", true, palette) {
                        action = MenuAction::NewWindow;
                        ui.close();
                    }
                    if menu_item(ui, "Open", "⌘O", true, palette) {
                        action = MenuAction::Open;
                        ui.close();
                    }
                    ui.menu_button("Recent", |ui| {
                        ui.set_min_width(240.0);
                        if settings.recent_files.is_empty() {
                            ui.add_enabled(false, Button::new("No recent files").frame(false));
                        } else {
                            for path in &settings.recent_files {
                                let label = path
                                    .file_name()
                                    .and_then(|n| n.to_str())
                                    .unwrap_or("File");
                                if ui
                                    .button(label)
                                    .on_hover_text(path.display().to_string())
                                    .clicked()
                                {
                                    action = MenuAction::OpenRecent(path.clone());
                                    ui.close();
                                }
                            }
                            ui.separator();
                            if ui.button("Clear recent list").clicked() {
                                action = MenuAction::ClearRecent;
                                ui.close();
                            }
                        }
                    });
                    if menu_item(ui, "Save", "⌘S", true, palette) {
                        action = MenuAction::Save;
                        ui.close();
                    }
                    if menu_item(ui, "Save as", "⇧⌘S", true, palette) {
                        action = MenuAction::SaveAs;
                        ui.close();
                    }
                    if menu_item(ui, "Save all", "⌥⌘S", true, palette) {
                        action = MenuAction::SaveAll;
                        ui.close();
                    }
                    ui.separator();
                    if menu_item(ui, "Print", "⌘P", true, palette) {
                        action = MenuAction::Print;
                        ui.close();
                    }
                    ui.separator();
                    if menu_item(ui, "Close tab", "⌘W", true, palette) {
                        action = MenuAction::CloseTab;
                        ui.close();
                    }
                    if menu_item(ui, "Close window", "⇧⌘W", true, palette) {
                        action = MenuAction::CloseWindow;
                        ui.close();
                    }
                    if menu_item(ui, "Exit", "⌘Q", true, palette) {
                        action = MenuAction::Exit;
                        ui.close();
                    }
                },
            );

            ui.menu_button(
                RichText::new("Edit")
                    .font(FontId::proportional(13.0))
                    .color(palette.text_primary),
                |ui| {
                    ui.set_min_width(240.0);
                    if menu_item(ui, "Undo", "⌘Z", can_undo, palette) {
                        action = MenuAction::Undo;
                        ui.close();
                    }
                    if menu_item(ui, "Redo", "⇧⌘Z", can_redo, palette) {
                        action = MenuAction::Redo;
                        ui.close();
                    }
                    ui.separator();
                    if menu_item(ui, "Cut", "⌘X", has_selection, palette) {
                        action = MenuAction::Cut;
                        ui.close();
                    }
                    if menu_item(ui, "Copy", "⌘C", has_selection, palette) {
                        action = MenuAction::Copy;
                        ui.close();
                    }
                    if menu_item(ui, "Paste", "⌘V", true, palette) {
                        action = MenuAction::Paste;
                        ui.close();
                    }
                    if menu_item(ui, "Delete", "⌫", has_selection, palette) {
                        action = MenuAction::Delete;
                        ui.close();
                    }
                    ui.separator();
                    if menu_item(ui, "Search the web", "⌘E", has_selection, palette) {
                        action = MenuAction::SearchWeb;
                        ui.close();
                    }
                    ui.separator();
                    if menu_item(ui, "Find", "⌘F", true, palette) {
                        action = MenuAction::Find;
                        ui.close();
                    }
                    if menu_item(ui, "Find next", "F3", true, palette) {
                        action = MenuAction::FindNext;
                        ui.close();
                    }
                    if menu_item(ui, "Find previous", "⇧F3", true, palette) {
                        action = MenuAction::FindPrevious;
                        ui.close();
                    }
                    if menu_item(ui, "Replace", "⌘H", true, palette) {
                        action = MenuAction::Replace;
                        ui.close();
                    }
                    if menu_item(ui, "Go to", "⌘L", true, palette) {
                        action = MenuAction::GoTo;
                        ui.close();
                    }
                    ui.separator();
                    if menu_item(ui, "Select all", "⌘A", true, palette) {
                        action = MenuAction::SelectAll;
                        ui.close();
                    }
                    if menu_item(ui, "Time/Date", "F5", true, palette) {
                        action = MenuAction::TimeDate;
                        ui.close();
                    }
                    ui.separator();
                    if menu_item(ui, "Font", "⌘,", true, palette) {
                        action = MenuAction::OpenFontSettings;
                        ui.close();
                    }
                },
            );

            ui.menu_button(
                RichText::new("View")
                    .font(FontId::proportional(13.0))
                    .color(palette.text_primary),
                |ui| {
                    ui.set_min_width(220.0);
                    ui.menu_button("Zoom", |ui| {
                        ui.set_min_width(210.0);
                        if menu_item(ui, "Zoom in", "⌘+", true, palette) {
                            action = MenuAction::ZoomIn;
                            ui.close();
                        }
                        if menu_item(ui, "Zoom out", "⌘-", true, palette) {
                            action = MenuAction::ZoomOut;
                            ui.close();
                        }
                        if menu_item(ui, "Restore default zoom", "⌘0", true, palette) {
                            action = MenuAction::RestoreZoom;
                            ui.close();
                        }
                    });
                    ui.separator();
                    if check_menu_item(ui, "Status bar", "", settings.show_status_bar, palette) {
                        action = MenuAction::ToggleStatusBar;
                        ui.close();
                    }
                    if check_menu_item(ui, "Word wrap", "⌥Z", settings.word_wrap, palette) {
                        action = MenuAction::ToggleWordWrap;
                        ui.close();
                    }
                },
            );
        });
    });

    action
}

fn menu_item(
    ui: &mut egui::Ui,
    label: &str,
    shortcut: &str,
    enabled: bool,
    palette: &Palette,
) -> bool {
    let mut clicked = false;
    ui.add_enabled_ui(enabled, |ui| {
        let desired = Vec2::new(ui.available_width(), 24.0);
        let (rect, resp) = ui.allocate_exact_size(desired, egui::Sense::click());
        if resp.hovered() && enabled {
            ui.painter()
                .rect_filled(rect, egui::CornerRadius::same(4), palette.tab_hover_bg);
        }
        let text_col = if enabled {
            palette.text_primary
        } else {
            palette.text_muted
        };
        ui.painter().text(
            egui::Pos2::new(rect.left() + 8.0, rect.center().y),
            egui::Align2::LEFT_CENTER,
            label,
            FontId::proportional(12.5),
            text_col,
        );
        if !shortcut.is_empty() {
            ui.painter().text(
                egui::Pos2::new(rect.right() - 8.0, rect.center().y),
                egui::Align2::RIGHT_CENTER,
                shortcut,
                FontId::proportional(11.5),
                palette.text_muted,
            );
        }
        clicked = resp.clicked();
    });
    clicked
}

fn check_menu_item(
    ui: &mut egui::Ui,
    label: &str,
    shortcut: &str,
    checked: bool,
    palette: &Palette,
) -> bool {
    let mut clicked = false;
    ui.with_layout(Layout::left_to_right(Align::Center), |ui| {
        let prefix = if checked { "✓  " } else { "     " };
        let full = format!("{}{}", prefix, label);
        clicked = menu_item(ui, &full, shortcut, true, palette);
    });
    clicked
}
