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
    #[allow(dead_code)]
    OpenRecent(PathBuf),
    #[allow(dead_code)]
    ClearRecent,
    Save,
    SaveAs,
    SaveAll,
    Print,
    CloseTab,
    CloseWindow,
    #[allow(dead_code)]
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
    ToggleMarkdownPreview,
    OpenInsertLink,
    InsertSnippet(String),
    Format(FormatAction),
    SyncICloudNow,
    OpenICloudFolder,
    ToggleICloudSync,
    #[allow(dead_code)]
    CycleTheme,
}

/// Clean Apple-native in-window formatting & workspace toolbar.
/// All app menus (`McNotepad | File | Edit | Format | View | Window`) live in the native macOS
/// top system menu bar (`native_menu.rs`).
pub fn show_toolbar(
    ui: &mut egui::Ui,
    settings: &AppSettings,
    preview_md: bool,
    icloud_available: bool,
    icloud_synced_count: usize,
    palette: &Palette,
) -> MenuAction {
    let mut action = MenuAction::None;

    let frame = egui::Frame::NONE
        .fill(palette.menu_bar_bg)
        .stroke(Stroke::new(1.0, palette.subtle_border))
        .inner_margin(egui::Margin {
            left: 14,
            right: 14,
            top: 4,
            bottom: 4,
        });

    frame.show(ui, |ui| {
        ui.set_min_height(30.0);
        ui.style_mut().visuals.widgets.inactive.bg_fill = egui::Color32::TRANSPARENT;
        ui.style_mut().visuals.widgets.inactive.weak_bg_fill = egui::Color32::TRANSPARENT;
        ui.style_mut().visuals.widgets.inactive.bg_stroke = Stroke::NONE;

        ui.horizontal(|ui| {
            ui.spacing_mut().item_spacing = Vec2::new(4.0, 0.0);

            if !preview_md {
                // Heading / Paragraph style dropdown
                ui.menu_button(
                    RichText::new("Style ▾")
                        .font(FontId::proportional(12.5))
                        .color(palette.text_primary),
                    |ui| {
                        ui.set_min_width(170.0);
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

                bar_divider(ui, palette);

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

                bar_divider(ui, palette);

                if vector_btn(ui, "Insert link… (⌘K)", palette, |p, c, col| {
                    icons::draw_link(p, c, col);
                }) {
                    action = MenuAction::OpenInsertLink;
                }

                // Clear Formatting — explicitly labeled so every user immediately understands it
                if ui
                    .add(
                        Button::new(
                            RichText::new("Clear")
                                .font(FontId::proportional(12.0))
                                .color(palette.text_secondary),
                        )
                        .frame(false)
                        .min_size(Vec2::new(40.0, 24.0)),
                    )
                    .on_hover_text("Clear Markdown formatting on selection or current line")
                    .clicked()
                {
                    action = MenuAction::Format(FormatAction::ClearFormatting);
                }

                bar_divider(ui, palette);

                // Markdown Tags & Templates popup
                ui.menu_button(
                    RichText::new("Tags ▾")
                        .font(FontId::proportional(12.0))
                        .color(palette.text_secondary),
                    |ui| {
                        ui.set_min_width(210.0);
                        ui.label(
                            RichText::new("Markdown Snippets")
                                .size(11.0)
                                .color(palette.text_muted),
                        );
                        for (label, snippet) in [
                            ("Checklist task (- [ ])", "- [ ] Task item\n"),
                            ("Code block (```)", "```\ncode here\n```\n"),
                            (
                                "Table (2 columns)",
                                "| Column 1 | Column 2 |\n| --- | --- |\n| Value 1 | Value 2 |\n",
                            ),
                            ("Blockquote (>)", "> Quote text\n"),
                            ("Divider (---)", "\n---\n"),
                        ] {
                            if ui.button(label).clicked() {
                                action = MenuAction::InsertSnippet(snippet.to_owned());
                                ui.close();
                            }
                        }
                        ui.separator();
                        ui.label(
                            RichText::new("Quick Templates")
                                .size(11.0)
                                .color(palette.text_muted),
                        );
                        if ui.button("Meeting Notes").clicked() {
                            action = MenuAction::InsertSnippet(
                                "# Meeting Notes\n\n## Agenda\n- \n\n## Action Items\n- [ ] \n"
                                    .to_owned(),
                            );
                            ui.close();
                        }
                        if ui.button("Daily Checklist").clicked() {
                            action = MenuAction::InsertSnippet(
                                "# Today\n- [ ] Priority 1\n- [ ] Priority 2\n- [ ] Priority 3\n"
                                    .to_owned(),
                            );
                            ui.close();
                        }
                        if ui.button("Timestamp (F5)").clicked() {
                            action = MenuAction::TimeDate;
                            ui.close();
                        }
                    },
                );
            } else {
                ui.label(
                    RichText::new("Markdown Preview — click checkboxes to toggle")
                        .font(FontId::proportional(12.0))
                        .color(palette.text_muted),
                );
            }

            // Right side: Clean segmented Edit / Preview toggle, Find, and iCloud Drive menu
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                ui.spacing_mut().item_spacing = Vec2::new(8.0, 0.0);

                // Find button
                if vector_btn(ui, "Find & Replace (⌘F)", palette, |p, c, col| {
                    icons::draw_search(p, c, col);
                }) {
                    action = MenuAction::Find;
                }

                // Segmented Preview toggle (`Preview` / `Edit`)
                let preview_label = if preview_md { "Edit" } else { "Preview" };
                let preview_btn = Button::new(
                    RichText::new(preview_label)
                        .font(FontId::proportional(12.0))
                        .color(if preview_md {
                            palette.accent
                        } else {
                            palette.text_primary
                        }),
                )
                .fill(if preview_md {
                    palette.accent.linear_multiply(0.14)
                } else {
                    egui::Color32::TRANSPARENT
                })
                .stroke(Stroke::new(
                    1.0,
                    if preview_md {
                        palette.accent.linear_multiply(0.5)
                    } else {
                        palette.border
                    },
                ))
                .corner_radius(CornerRadius::same(6))
                .min_size(Vec2::new(58.0, 22.0));
                if ui
                    .add(preview_btn)
                    .on_hover_text("Toggle Markdown Preview (⇧⌘M)")
                    .clicked()
                {
                    action = MenuAction::ToggleMarkdownPreview;
                }

                // iCloud Drive Sync dropdown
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
                        ui.set_min_width(220.0);
                        if icloud_available {
                            if ui.button("New iCloud Note (⇧⌘I)").clicked() {
                                action = MenuAction::NewICloudTab;
                                ui.close();
                            }
                            if ui.button("Sync Now").clicked() {
                                action = MenuAction::SyncICloudNow;
                                ui.close();
                            }
                            if ui.button("Open iCloud Folder in Finder").clicked() {
                                action = MenuAction::OpenICloudFolder;
                                ui.close();
                            }
                            ui.separator();
                            let lbl = if settings.icloud_sync_enabled {
                                "✓ Auto-Sync iCloud Drive"
                            } else {
                                "   Auto-Sync iCloud Drive"
                            };
                            if ui.button(lbl).clicked() {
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
    let galley = ui.painter().layout_no_wrap(
        label.to_owned(),
        FontId::proportional(if label.len() > 1 { 11.0 } else { 13.0 }),
        palette.text_primary,
    );
    let pos = rect.center() - galley.size() * 0.5;
    if bold {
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
