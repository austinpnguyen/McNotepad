use crate::fonts::FontManager;
use crate::theme::Palette;
use eframe::egui::{self, Align, Button, ComboBox, CornerRadius, FontId, Layout, RichText, ScrollArea, Stroke, Vec2};
use mcnotepad_core::{AppSettings, FontStyle, OpenFileBehavior, StartupBehavior, ThemeMode};

pub enum SettingsAction {
    None,
    Close,
    Changed,
    SyncICloudNow,
    OpenICloudFolder,
    ResetDefaults,
}

pub fn show_settings_view(
    ui: &mut egui::Ui,
    settings: &mut AppSettings,
    fonts: &FontManager,
    icloud_dir_display: Option<&str>,
    palette: &Palette,
) -> SettingsAction {
    let mut action = SettingsAction::None;

    let frame = egui::Frame::NONE
        .fill(palette.editor_bg)
        .inner_margin(egui::Margin::symmetric(28, 18));

    frame.show(ui, |ui| {
        // Header bar: Back arrow + "Settings"
        ui.horizontal(|ui| {
            if ui
                .add(
                    Button::new(RichText::new("←").font(FontId::proportional(18.0)))
                        .min_size(Vec2::new(34.0, 32.0)),
                )
                .on_hover_text("Back to editor (Esc)")
                .clicked()
            {
                action = SettingsAction::Close;
            }
            ui.add_space(6.0);
            ui.label(
                RichText::new("Settings")
                    .font(FontId::proportional(24.0))
                    .strong()
                    .color(palette.text_primary),
            );
        });

        ui.add_space(14.0);

        ScrollArea::vertical()
            .id_salt("settings_scroll")
            .auto_shrink([false, false])
            .show(ui, |ui| {
                ui.set_max_width(760.0);

                // Section: Appearance
                section_heading(ui, "Appearance", palette);

                setting_card(ui, palette, |ui| {
                    ui.horizontal(|ui| {
                        ui.vertical(|ui| {
                            ui.label(
                                RichText::new("App theme")
                                    .font(FontId::proportional(14.0))
                                    .color(palette.text_primary),
                            );
                            ui.label(
                                RichText::new("Select which app theme to display")
                                    .font(FontId::proportional(12.0))
                                    .color(palette.text_muted),
                            );
                        });
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            ComboBox::from_id_salt("theme_combo")
                                .width(180.0)
                                .selected_text(settings.theme.display_name())
                                .show_ui(ui, |ui| {
                                    for mode in [ThemeMode::System, ThemeMode::Light, ThemeMode::Dark] {
                                        if ui
                                            .selectable_value(
                                                &mut settings.theme,
                                                mode,
                                                mode.display_name(),
                                            )
                                            .changed()
                                        {
                                            action = SettingsAction::Changed;
                                        }
                                    }
                                });
                        });
                    });
                });

                ui.add_space(8.0);

                // Card: Font (with Family, Style, Size, and Live Preview just like Win11 Notepad!)
                setting_card(ui, palette, |ui| {
                    ui.label(
                        RichText::new("Font")
                            .font(FontId::proportional(14.0))
                            .color(palette.text_primary),
                    );
                    ui.add_space(8.0);

                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Family")
                                .font(FontId::proportional(13.0))
                                .color(palette.text_secondary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            ComboBox::from_id_salt("font_family_combo")
                                .width(220.0)
                                .selected_text(&settings.font_family)
                                .show_ui(ui, |ui| {
                                    for fam in fonts.available_families() {
                                        if ui
                                            .selectable_value(
                                                &mut settings.font_family,
                                                fam.clone(),
                                                fam,
                                            )
                                            .changed()
                                        {
                                            action = SettingsAction::Changed;
                                        }
                                    }
                                });
                        });
                    });

                    ui.add_space(6.0);

                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Style")
                                .font(FontId::proportional(13.0))
                                .color(palette.text_secondary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            ComboBox::from_id_salt("font_style_combo")
                                .width(220.0)
                                .selected_text(settings.font_style.display_name())
                                .show_ui(ui, |ui| {
                                    for style in FontStyle::ALL {
                                        if ui
                                            .selectable_value(
                                                &mut settings.font_style,
                                                style,
                                                style.display_name(),
                                            )
                                            .changed()
                                        {
                                            action = SettingsAction::Changed;
                                        }
                                    }
                                });
                        });
                    });

                    ui.add_space(6.0);

                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Size")
                                .font(FontId::proportional(13.0))
                                .color(palette.text_secondary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            let sizes: [f32; 16] = [
                                8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0, 16.0, 18.0, 20.0, 22.0,
                                24.0, 28.0, 36.0, 48.0, 72.0,
                            ];
                            ComboBox::from_id_salt("font_size_combo")
                                .width(220.0)
                                .selected_text(format!("{}", settings.font_size as u32))
                                .show_ui(ui, |ui| {
                                    for sz in sizes {
                                        if ui
                                            .selectable_value(
                                                &mut settings.font_size,
                                                sz,
                                                format!("{}", sz as u32),
                                            )
                                            .changed()
                                        {
                                            action = SettingsAction::Changed;
                                        }
                                    }
                                });
                        });
                    });

                    ui.add_space(10.0);

                    // Live font preview box (exact Windows 11 Notepad preview phrase!)
                    egui::Frame::NONE
                        .fill(palette.editor_bg)
                        .stroke(Stroke::new(1.0, palette.border))
                        .corner_radius(CornerRadius::same(6))
                        .inner_margin(egui::Margin::same(14))
                        .show(ui, |ui| {
                            ui.set_width(ui.available_width());
                            ui.label(
                                RichText::new("The quick brown fox jumps over the lazy dog.\nXin chào Việt Nam! 0123456789")
                                    .font(FontId::new(
                                        settings.font_size.clamp(10.0, 36.0),
                                        FontManager::editor_font_family(),
                                    ))
                                    .color(palette.text_primary),
                            );
                        });
                });

                ui.add_space(16.0);
                section_heading(ui, "Opening McNotepad", palette);

                setting_card(ui, palette, |ui| {
                    ui.horizontal(|ui| {
                        ui.vertical(|ui| {
                            ui.label(
                                RichText::new("Opening files")
                                    .font(FontId::proportional(14.0))
                                    .color(palette.text_primary),
                            );
                            ui.label(
                                RichText::new("Choose where opened files appear")
                                    .font(FontId::proportional(12.0))
                                    .color(palette.text_muted),
                            );
                        });
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            ComboBox::from_id_salt("open_file_combo")
                                .width(220.0)
                                .selected_text(settings.open_file_behavior.display_name())
                                .show_ui(ui, |ui| {
                                    for opt in [OpenFileBehavior::NewTab, OpenFileBehavior::NewWindow] {
                                        if ui
                                            .selectable_value(
                                                &mut settings.open_file_behavior,
                                                opt,
                                                opt.display_name(),
                                            )
                                            .changed()
                                        {
                                            action = SettingsAction::Changed;
                                        }
                                    }
                                });
                        });
                    });
                });

                ui.add_space(8.0);

                setting_card(ui, palette, |ui| {
                    ui.horizontal(|ui| {
                        ui.vertical(|ui| {
                            ui.label(
                                RichText::new("When McNotepad starts")
                                    .font(FontId::proportional(14.0))
                                    .color(palette.text_primary),
                            );
                            ui.label(
                                RichText::new("Automatically restore open tabs and unsaved notes")
                                    .font(FontId::proportional(12.0))
                                    .color(palette.text_muted),
                            );
                        });
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            ComboBox::from_id_salt("startup_combo")
                                .width(260.0)
                                .selected_text(settings.startup_behavior.display_name())
                                .show_ui(ui, |ui| {
                                    for opt in [
                                        StartupBehavior::ContinuePreviousSession,
                                        StartupBehavior::OpenNewWindow,
                                    ] {
                                        if ui
                                            .selectable_value(
                                                &mut settings.startup_behavior,
                                                opt,
                                                opt.display_name(),
                                            )
                                            .changed()
                                        {
                                            action = SettingsAction::Changed;
                                        }
                                    }
                                });
                        });
                    });
                });

                ui.add_space(16.0);
                section_heading(ui, "Text editing", palette);

                setting_card(ui, palette, |ui| {
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Word wrap")
                                .font(FontId::proportional(14.0))
                                .color(palette.text_primary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            if ui.checkbox(&mut settings.word_wrap, "").changed() {
                                action = SettingsAction::Changed;
                            }
                        });
                    });
                    ui.separator();
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Show status bar")
                                .font(FontId::proportional(14.0))
                                .color(palette.text_primary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            if ui.checkbox(&mut settings.show_status_bar, "").changed() {
                                action = SettingsAction::Changed;
                            }
                        });
                    });
                    ui.separator();
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Show line numbers")
                                .font(FontId::proportional(14.0))
                                .color(palette.text_primary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            if ui.checkbox(&mut settings.show_line_numbers, "").changed() {
                                action = SettingsAction::Changed;
                            }
                        });
                    });
                    ui.separator();
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Formatting toolbar & Markdown styling")
                                .font(FontId::proportional(14.0))
                                .color(palette.text_primary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            if ui.checkbox(&mut settings.formatting_enabled, "").changed() {
                                action = SettingsAction::Changed;
                            }
                        });
                    });
                    ui.separator();
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Auto-indent on Enter")
                                .font(FontId::proportional(14.0))
                                .color(palette.text_primary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            if ui.checkbox(&mut settings.auto_indent, "").changed() {
                                action = SettingsAction::Changed;
                            }
                        });
                    });
                    ui.separator();
                    ui.horizontal(|ui| {
                        ui.label(
                            RichText::new("Tab width (spaces)")
                                .font(FontId::proportional(14.0))
                                .color(palette.text_primary),
                        );
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            ComboBox::from_id_salt("tab_width_combo")
                                .width(100.0)
                                .selected_text(format!("{} spaces", settings.tab_width))
                                .show_ui(ui, |ui| {
                                    for w in [2usize, 4, 8] {
                                        if ui
                                            .selectable_value(
                                                &mut settings.tab_width,
                                                w,
                                                format!("{} spaces", w),
                                            )
                                            .changed()
                                        {
                                            action = SettingsAction::Changed;
                                        }
                                    }
                                });
                        });
                    });
                });

                ui.add_space(16.0);
                section_heading(ui, "iCloud Drive Sync (Mac ↔ iPhone)", palette);

                setting_card(ui, palette, |ui| {
                    ui.horizontal(|ui| {
                        ui.vertical(|ui| {
                            ui.label(
                                RichText::new("Sync notes via iCloud Drive")
                                    .font(FontId::proportional(14.0))
                                    .color(palette.text_primary),
                            );
                            let sub = match icloud_dir_display {
                                Some(path) => format!("Shared folder: {}", path),
                                None => "iCloud Drive folder not found on this Mac".to_owned(),
                            };
                            ui.label(
                                RichText::new(sub)
                                    .font(FontId::proportional(12.0))
                                    .color(palette.text_muted),
                            );
                        });
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            if ui.checkbox(&mut settings.icloud_sync_enabled, "").changed() {
                                action = SettingsAction::Changed;
                            }
                        });
                    });

                    if icloud_dir_display.is_some() {
                        ui.add_space(8.0);
                        ui.horizontal(|ui| {
                            if ui.button("Sync now").clicked() {
                                action = SettingsAction::SyncICloudNow;
                            }
                            if ui.button("Open iCloud folder in Finder").clicked() {
                                action = SettingsAction::OpenICloudFolder;
                            }
                        });
                    }
                });

                ui.add_space(16.0);
                section_heading(ui, "About McNotepad", palette);

                setting_card(ui, palette, |ui| {
                    ui.horizontal(|ui| {
                        ui.vertical(|ui| {
                            ui.label(
                                RichText::new("McNotepad 1.0.0")
                                    .font(FontId::proportional(14.0))
                                    .strong()
                                    .color(palette.text_primary),
                            );
                            ui.label(
                                RichText::new("Fast, GPU-accelerated Windows 11-style Notepad for macOS written in Rust.")
                                    .font(FontId::proportional(12.0))
                                    .color(palette.text_muted),
                            );
                        });
                        ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                            if ui.button("Reset to defaults").clicked() {
                                action = SettingsAction::ResetDefaults;
                            }
                        });
                    });
                });

                ui.add_space(24.0);
            });
    });

    action
}

fn section_heading(ui: &mut egui::Ui, title: &str, palette: &Palette) {
    ui.label(
        RichText::new(title)
            .font(FontId::proportional(13.0))
            .strong()
            .color(palette.text_secondary),
    );
    ui.add_space(6.0);
}

fn setting_card(ui: &mut egui::Ui, palette: &Palette, add_contents: impl FnOnce(&mut egui::Ui)) {
    egui::Frame::NONE
        .fill(palette.card_bg)
        .stroke(Stroke::new(1.0, palette.subtle_border))
        .corner_radius(CornerRadius::same(8))
        .inner_margin(egui::Margin::symmetric(16, 12))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            add_contents(ui);
        });
}
