use crate::theme::Palette;
use eframe::egui::{self, Align, Button, FontId, Layout, RichText, Stroke, Vec2};
use mcnotepad_core::{Document, LineEnding, TextEncoding};

pub enum StatusBarAction {
    None,
    OpenGoToLine,
    SetEncoding(TextEncoding),
    SetLineEnding(LineEnding),
    ZoomIn,
    ZoomOut,
    ResetZoom,
}

pub fn show_status_bar(
    ui: &mut egui::Ui,
    doc: &Document,
    zoom_percent: u16,
    palette: &Palette,
) -> StatusBarAction {
    let mut action = StatusBarAction::None;

    let frame = egui::Frame::NONE
        .fill(palette.status_bar_bg)
        .stroke(Stroke::new(1.0, palette.subtle_border))
        .inner_margin(egui::Margin {
            left: 16,
            right: 16,
            top: 4,
            bottom: 4,
        });

    frame.show(ui, |ui| {
        ui.set_min_height(22.0);
        // Flat borderless Fluent buttons inside status bar
        ui.style_mut().visuals.widgets.inactive.bg_fill = egui::Color32::TRANSPARENT;
        ui.style_mut().visuals.widgets.inactive.weak_bg_fill = egui::Color32::TRANSPARENT;
        ui.style_mut().visuals.widgets.inactive.bg_stroke = Stroke::NONE;

        ui.horizontal(|ui| {
            ui.spacing_mut().item_spacing = Vec2::new(12.0, 0.0);

            let pos = doc.buffer.cursor_position();
            let ln_col_label = format!("Ln {}, Col {}", pos.line, pos.col);
            if ui
                .add(
                    Button::new(
                        RichText::new(ln_col_label)
                            .font(FontId::proportional(11.5))
                            .color(palette.text_secondary),
                    )
                    .frame(false),
                )
                .on_hover_text("Go to line (⌘L)")
                .clicked()
            {
                action = StatusBarAction::OpenGoToLine;
            }

            separator(ui, palette);

            let total_chars = doc.buffer.char_count_excluding_newlines();
            let sel = doc.buffer.selection();
            let char_text = if sel.is_empty() {
                format!(
                    "{} {}",
                    total_chars,
                    if total_chars == 1 {
                        "character"
                    } else {
                        "characters"
                    }
                )
            } else {
                let selected_chars = doc.buffer.selected_char_count_excluding_newlines();
                format!("{} of {} characters", selected_chars, total_chars)
            };
            ui.label(
                RichText::new(char_text)
                    .font(FontId::proportional(11.5))
                    .color(palette.text_secondary),
            );

            // Right side: Encoding | Line Ending | Zoom (flat borderless Windows 11 layout)
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                ui.spacing_mut().item_spacing = Vec2::new(12.0, 0.0);

                ui.menu_button(
                    RichText::new(doc.encoding.display_name())
                        .font(FontId::proportional(11.5))
                        .color(palette.text_secondary),
                    |ui| {
                        ui.set_min_width(168.0);
                        for enc in TextEncoding::ALL {
                            let selected = doc.encoding == enc;
                            if ui.selectable_label(selected, enc.display_name()).clicked() {
                                action = StatusBarAction::SetEncoding(enc);
                                ui.close();
                            }
                        }
                    },
                );

                separator(ui, palette);

                ui.menu_button(
                    RichText::new(doc.line_ending.display_name())
                        .font(FontId::proportional(11.5))
                        .color(palette.text_secondary),
                    |ui| {
                        ui.set_min_width(154.0);
                        for eol in LineEnding::ALL {
                            let selected = doc.line_ending == eol;
                            if ui.selectable_label(selected, eol.display_name()).clicked() {
                                action = StatusBarAction::SetLineEnding(eol);
                                ui.close();
                            }
                        }
                    },
                );

                separator(ui, palette);

                ui.menu_button(
                    RichText::new(format!("{}%", zoom_percent))
                        .font(FontId::proportional(11.5))
                        .color(palette.text_secondary),
                    |ui| {
                        ui.set_min_width(148.0);
                        if ui.button("Zoom in (⌘+)").clicked() {
                            action = StatusBarAction::ZoomIn;
                            ui.close();
                        }
                        if ui.button("Zoom out (⌘-)").clicked() {
                            action = StatusBarAction::ZoomOut;
                            ui.close();
                        }
                        if ui.button("Restore default (⌘0)").clicked() {
                            action = StatusBarAction::ResetZoom;
                            ui.close();
                        }
                    },
                );
            });
        });
    });

    action
}

fn separator(ui: &mut egui::Ui, palette: &Palette) {
    let (rect, _) = ui.allocate_exact_size(Vec2::new(1.0, 12.0), egui::Sense::hover());
    ui.painter().line_segment(
        [rect.center_top(), rect.center_bottom()],
        Stroke::new(1.0, palette.border),
    );
}
