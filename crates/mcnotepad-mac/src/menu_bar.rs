use crate::icons;
use crate::theme::Palette;
use eframe::egui::{self, Align, Button, CornerRadius, FontId, Layout, RichText, Sense, Stroke, Vec2};
use mcnotepad_core::{AppSettings, FormatAction};
use std::path::PathBuf;

#[derive(Debug, Clone)]
pub enum MenuAction {
    None,
    NewTab,
    NewICloudTab,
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
    ToggleLineNumbers,
    ToggleFormatting,
    Format(FormatAction),
    SyncICloudNow,
    OpenICloudFolder,
    ToggleICloudSync,
    CycleTheme,
}

pub fn show_menu_bar(
    ui: &mut egui::Ui,
    settings: &AppSettings,
    can_undo: bool,
    can_redo: bool,
    has_selection: bool,
    icloud_available: bool,
    icloud_synced_count: usize,
    palette: &Palette,
) -> MenuAction {
    let mut action = MenuAction::None;

    let frame = egui::Frame::NONE
        .fill(palette.menu_bar_bg)
        .stroke(Stroke::new(1.0, palette.subtle_border))
        .inner_margin(egui::Margin {
            left: 12,
            right: 12,
            top: 4,
            bottom: 4,
        });

    frame.show(ui, |ui| {
        ui.set_min_height(30.0);
        ui.style_mut().visuals.widgets.inactive.bg_fill = egui::Color32::TRANSPARENT;
        ui.style_mut().visuals.widgets.inactive.weak_bg_fill = egui::Color32::TRANSPARENT;
        ui.style_mut().visuals.widgets.inactive.bg_stroke = Stroke::NONE;

        egui::MenuBar::new().ui(ui, |ui| {
            ui.spacing_mut().item_spacing = Vec2::new(4.0, 2.0);

            ui.menu_button(
                RichText::new("File")
                    .font(FontId::proportional(13.0))
                    .color(palette.text_primary),
                |ui| {
                    ui.set_min_width(240.0);
                    if menu_item(ui, "New tab", "⌘T", true, palette) {
                        action = MenuAction::NewTab;
                        ui.close();
                    }
                    if icloud_available && menu_item(ui, "New iCloud note", "⇧⌘I", true, palette) {
                        action = MenuAction::NewICloudTab;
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
                    if menu_item(ui, "Font & Settings", "⌘,", true, palette) {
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
                    ui.set_min_width(230.0);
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
                    if check_menu_item(ui, "Line numbers", "", settings.show_line_numbers, palette)
                    {
                        action = MenuAction::ToggleLineNumbers;
                        ui.close();
                    }
                    if check_menu_item(
                        ui,
                        "Formatting toolbar",
                        "",
                        settings.formatting_enabled,
                        palette,
                    ) {
                        action = MenuAction::ToggleFormatting;
                        ui.close();
                    }
                },
            );

            // Windows 11 Notepad Formatting Controls (crisp Retina vector icons!)
            if settings.formatting_enabled {
                bar_divider(ui, palette);

                ui.menu_button(
                    RichText::new("H ▾")
                        .font(FontId::proportional(12.5))
                        .strong()
                        .color(palette.text_primary),
                    |ui| {
                        ui.set_min_width(160.0);
                        if ui.button(RichText::new("Title (H1)").size(16.0).strong()).clicked() {
                            action = MenuAction::Format(FormatAction::Heading(1));
                            ui.close();
                        }
                        if ui.button(RichText::new("Heading (H2)").size(14.5).strong()).clicked() {
                            action = MenuAction::Format(FormatAction::Heading(2));
                            ui.close();
                        }
                        if ui.button(RichText::new("Subheading (H3)").size(13.0).strong()).clicked()
                        {
                            action = MenuAction::Format(FormatAction::Heading(3));
                            ui.close();
                        }
                        ui.separator();
                        if ui.button("Body text").clicked() {
                            action = MenuAction::Format(FormatAction::Heading(0));
                            ui.close();
                        }
                    },
                );

                if text_icon_btn(ui, "B", true, false, "Bold (⌘B)", palette) {
                    action = MenuAction::Format(FormatAction::Bold);
                }
                if text_icon_btn(ui, "I", false, true, "Italic (⌘I)", palette) {
                    action = MenuAction::Format(FormatAction::Italic);
                }
                if text_icon_btn(ui, "</>", false, false, "Inline code", palette) {
                    action = MenuAction::Format(FormatAction::InlineCode);
                }

                bar_divider(ui, palette);

                if vector_btn(ui, "Bulleted list", palette, |p, c, col| {
                    icons::draw_bullet_list(p, c, col);
                }) {
                    action = MenuAction::Format(FormatAction::BulletList);
                }
                if vector_btn(ui, "Numbered list", palette, |p, c, col| {
                    icons::draw_numbered_list(p, c, col);
                }) {
                    action = MenuAction::Format(FormatAction::NumberedList);
                }
                if vector_btn(ui, "Checklist (- [ ])", palette, |p, c, col| {
                    icons::draw_checklist(p, c, col);
                }) {
                    action = MenuAction::Format(FormatAction::Checklist);
                }
                if vector_btn(ui, "Insert link (⌘K)", palette, |p, c, col| {
                    icons::draw_link(p, c, col);
                }) {
                    action = MenuAction::Format(FormatAction::Link);
                }
                if vector_btn(
                    ui,
                    "Clear formatting (strips **bold**, *italic*, #, lists, links)",
                    palette,
                    |p, c, _| {
                        icons::draw_clear_format(p, c, palette);
                    },
                ) {
                    action = MenuAction::Format(FormatAction::ClearFormatting);
                }
            }

            // Right-aligned pro quick actions: Theme, Find, Wrap, Aa, iCloud Drive Sync
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                ui.spacing_mut().item_spacing = Vec2::new(6.0, 0.0);

                if vector_btn(ui, "Switch Light / Dark theme", palette, |p, c, col| {
                    if palette.is_dark {
                        icons::draw_sun(p, c, col);
                    } else {
                        icons::draw_moon(p, c, col, palette.menu_bar_bg);
                    }
                }) {
                    action = MenuAction::CycleTheme;
                }

                if vector_btn(ui, "Find (⌘F)", palette, |p, c, col| {
                    icons::draw_search(p, c, col);
                }) {
                    action = MenuAction::Find;
                }

                if pill_toggle(ui, "Wrap", settings.word_wrap, "Word wrap (⌥Z)", palette) {
                    action = MenuAction::ToggleWordWrap;
                }

                if pill_toggle(
                    ui,
                    "Aa",
                    settings.formatting_enabled,
                    "Toggle Markdown formatting bar & live styling",
                    palette,
                ) {
                    action = MenuAction::ToggleFormatting;
                }

                // Crisp iCloud Drive Sync pill with custom vector cloud
                let cloud_active = icloud_available && settings.icloud_sync_enabled;
                let cloud_text = if cloud_active {
                    format!("iCloud ({})", icloud_synced_count)
                } else if icloud_available {
                    "iCloud Off".to_owned()
                } else {
                    "Local".to_owned()
                };

                ui.menu_button(
                    RichText::new(cloud_text)
                        .font(FontId::proportional(11.5))
                        .color(if cloud_active {
                            palette.accent
                        } else {
                            palette.text_muted
                        }),
                    |ui| {
                        ui.set_min_width(225.0);
                        if icloud_available {
                            if menu_item(ui, "New iCloud note", "⇧⌘I", true, palette) {
                                action = MenuAction::NewICloudTab;
                                ui.close();
                            }
                            if menu_item(ui, "Sync now", "", true, palette) {
                                action = MenuAction::SyncICloudNow;
                                ui.close();
                            }
                            if menu_item(ui, "Open iCloud folder in Finder", "", true, palette) {
                                action = MenuAction::OpenICloudFolder;
                                ui.close();
                            }
                            ui.separator();
                            if check_menu_item(
                                ui,
                                "Auto-sync iCloud Drive",
                                "",
                                settings.icloud_sync_enabled,
                                palette,
                            ) {
                                action = MenuAction::ToggleICloudSync;
                                ui.close();
                            }
                        } else {
                            ui.label(
                                RichText::new("Sign in to iCloud Drive in macOS Settings to enable sync.")
                                    .size(11.5)
                                    .color(palette.text_muted),
                            );
                        }
                    },
                );

                // Vector cloud icon immediately to the left of the iCloud menu button
                let (cloud_rect, _) = ui.allocate_exact_size(Vec2::new(15.0, 20.0), Sense::hover());
                icons::draw_cloud(
                    ui.painter(),
                    cloud_rect.center(),
                    if cloud_active {
                        palette.accent
                    } else {
                        palette.text_muted
                    },
                );
            });
        });
    });

    action
}

fn bar_divider(ui: &mut egui::Ui, palette: &Palette) {
    let (rect, _) = ui.allocate_exact_size(Vec2::new(9.0, 16.0), Sense::hover());
    ui.painter().line_segment(
        [rect.center_top(), rect.center_bottom()],
        Stroke::new(1.0, palette.subtle_border),
    );
}

fn text_icon_btn(
    ui: &mut egui::Ui,
    label: &str,
    bold: bool,
    italic: bool,
    tooltip: &str,
    palette: &Palette,
) -> bool {
    let w = if label.len() > 1 { 28.0 } else { 24.0 };
    let (rect, resp) = ui.allocate_exact_size(Vec2::new(w, 24.0), Sense::click());
    if resp.hovered() {
        ui.painter()
            .rect_filled(rect, CornerRadius::same(6), palette.tab_hover_bg);
    }
    let mut rt = RichText::new(label)
        .font(FontId::proportional(if label.len() > 1 { 11.0 } else { 13.0 }))
        .color(palette.text_primary);
    if bold {
        rt = rt.strong();
    }
    if italic {
        rt = rt.italics();
    }
    let galley = ui.painter().layout_no_wrap(
        label.to_owned(),
        FontId::proportional(if label.len() > 1 { 11.0 } else { 13.0 }),
        palette.text_primary,
    );
    let _ = rt;
    let pos = rect.center() - galley.size() * 0.5;
    if bold {
        // Subtle crisp faux-weight double-pass for single-letter "B" on Proportional UI font
        ui.painter().galley(pos, galley.clone(), palette.text_primary);
        ui.painter()
            .galley(pos + Vec2::new(0.45, 0.0), galley, palette.text_primary);
    } else if italic {
        ui.painter().text(
            rect.center(),
            egui::Align2::CENTER_CENTER,
            label,
            FontId::new(13.0, crate::fonts::FontManager::editor_italic_font_family()),
            palette.text_primary,
        );
    } else {
        ui.painter().galley(pos, galley, palette.text_secondary);
    }
    resp.on_hover_text(tooltip).clicked()
}

fn vector_btn(
    ui: &mut egui::Ui,
    tooltip: &str,
    palette: &Palette,
    draw: impl FnOnce(&egui::Painter, egui::Pos2, egui::Color32),
) -> bool {
    let (rect, resp) = ui.allocate_exact_size(Vec2::new(26.0, 24.0), Sense::click());
    if resp.hovered() {
        ui.painter()
            .rect_filled(rect, CornerRadius::same(6), palette.tab_hover_bg);
    }
    let col = if resp.hovered() {
        palette.text_primary
    } else {
        palette.text_secondary
    };
    draw(ui.painter(), rect.center(), col);
    resp.on_hover_text(tooltip).clicked()
}

fn pill_toggle(
    ui: &mut egui::Ui,
    label: &str,
    active: bool,
    tooltip: &str,
    palette: &Palette,
) -> bool {
    let text = RichText::new(label)
        .font(FontId::proportional(11.0))
        .color(if active {
            palette.accent
        } else {
            palette.text_muted
        });
    ui.add(
        Button::new(text)
            .fill(if active {
                palette.accent.linear_multiply(0.14)
            } else {
                egui::Color32::TRANSPARENT
            })
            .stroke(Stroke::new(
                1.0,
                if active {
                    palette.accent.linear_multiply(0.45)
                } else {
                    palette.subtle_border
                },
            ))
            .corner_radius(CornerRadius::same(5))
            .min_size(Vec2::new(32.0, 21.0)),
    )
    .on_hover_text(tooltip)
    .clicked()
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
        let width = ui.available_width().clamp(185.0, 250.0);
        let desired = Vec2::new(width, 25.0);
        let (rect, resp) = ui.allocate_exact_size(desired, Sense::click());
        if resp.hovered() && enabled {
            ui.painter()
                .rect_filled(rect, CornerRadius::same(5), palette.tab_hover_bg);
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
    let prefix = if checked { "✓  " } else { "     " };
    let full = format!("{}{}", prefix, label);
    menu_item(ui, &full, shortcut, true, palette)
}
