use crate::theme::Palette;
use eframe::egui::{self, Align, CornerRadius, FontId, Layout, Pos2, Rect, Sense, Stroke, Vec2};
use mcnotepad_core::Document;

pub enum TabBarAction {
    None,
    Select(usize),
    Close(usize),
    NewTab,
    ToggleSettings,
}

pub fn show_tab_bar(
    ui: &mut egui::Ui,
    docs: &[Document],
    active_index: usize,
    settings_open: bool,
    palette: &Palette,
) -> TabBarAction {
    let mut action = TabBarAction::None;

    let frame = egui::Frame::NONE
        .fill(palette.tab_strip_bg)
        .inner_margin(egui::Margin {
            left: 8,
            right: 8,
            top: 6,
            bottom: 0,
        });

    frame.show(ui, |ui| {
        ui.set_min_height(32.0);
        ui.horizontal(|ui| {
            ui.spacing_mut().item_spacing = Vec2::new(3.0, 0.0);

            let right_controls_width = 40.0;
            let plus_btn_width = 30.0;
            let avail = (ui.available_width() - right_controls_width - plus_btn_width).max(120.0);
            let count = docs.len().max(1) as f32;
            let tab_width = (avail / count).clamp(96.0, 210.0);

            egui::ScrollArea::horizontal()
                .id_salt("tab_bar_scroll")
                .scroll_bar_visibility(egui::scroll_area::ScrollBarVisibility::AlwaysHidden)
                .max_width(avail)
                .show(ui, |ui| {
                    ui.horizontal(|ui| {
                        ui.spacing_mut().item_spacing = Vec2::new(3.0, 0.0);
                        for (idx, doc) in docs.iter().enumerate() {
                            let is_active = idx == active_index && !settings_open;
                            let tab_action = draw_single_tab(ui, doc, tab_width, is_active, palette);
                            match tab_action {
                                SingleTabClick::Select => action = TabBarAction::Select(idx),
                                SingleTabClick::Close => action = TabBarAction::Close(idx),
                                SingleTabClick::None => {}
                            }
                        }
                    });
                });

            // `+` New Tab button right next to the tab strip
            let plus_rect = ui.allocate_exact_size(Vec2::new(28.0, 28.0), Sense::click());
            let plus_resp = plus_rect.1;
            let hovered = plus_resp.hovered();
            if hovered {
                ui.painter().rect_filled(
                    plus_rect.0.shrink(2.0),
                    CornerRadius::same(6),
                    palette.tab_hover_bg,
                );
            }
            ui.painter().text(
                plus_rect.0.center(),
                egui::Align2::CENTER_CENTER,
                "+",
                FontId::proportional(17.0),
                palette.text_primary,
            );
            if plus_resp.on_hover_text("New tab (⌘T)").clicked() {
                action = TabBarAction::NewTab;
            }

            // Right-aligned Settings gear icon (exact Windows 11 Notepad placement)
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                let (gear_rect, gear_resp) =
                    ui.allocate_exact_size(Vec2::new(30.0, 28.0), Sense::click());
                if gear_resp.hovered() || settings_open {
                    ui.painter().rect_filled(
                        gear_rect.shrink(2.0),
                        CornerRadius::same(6),
                        if settings_open {
                            palette.tab_active_bg
                        } else {
                            palette.tab_hover_bg
                        },
                    );
                }
                ui.painter().text(
                    gear_rect.center(),
                    egui::Align2::CENTER_CENTER,
                    "⚙",
                    FontId::proportional(15.0),
                    if settings_open {
                        palette.accent
                    } else {
                        palette.text_secondary
                    },
                );
                if gear_resp.on_hover_text("Settings (⌘,)").clicked() {
                    action = TabBarAction::ToggleSettings;
                }
            });
        });
    });

    action
}

enum SingleTabClick {
    None,
    Select,
    Close,
}

fn draw_single_tab(
    ui: &mut egui::Ui,
    doc: &Document,
    width: f32,
    is_active: bool,
    palette: &Palette,
) -> SingleTabClick {
    let height = 32.0;
    let (rect, response) = ui.allocate_exact_size(Vec2::new(width, height), Sense::click());

    let close_size = 18.0;
    let close_rect = Rect::from_center_size(
        Pos2::new(rect.right() - 15.0, rect.center().y),
        Vec2::splat(close_size),
    );

    let pointer_pos = ui.input(|i| i.pointer.hover_pos());
    let close_hovered = pointer_pos.is_some_and(|p| close_rect.contains(p));
    let tab_hovered = response.hovered();

    let bg = if is_active {
        palette.tab_active_bg
    } else if tab_hovered {
        palette.tab_hover_bg
    } else {
        palette.tab_inactive_bg
    };

    let rounding = CornerRadius {
        nw: 7,
        ne: 7,
        sw: 0,
        se: 0,
    };

    if bg != egui::Color32::TRANSPARENT {
        ui.painter().rect_filled(rect, rounding, bg);
    }

    if is_active {
        // Subtle top/side border on active Windows 11 tab
        ui.painter().line_segment(
            [
                Pos2::new(rect.left() + 6.0, rect.top() + 0.5),
                Pos2::new(rect.right() - 6.0, rect.top() + 0.5),
            ],
            Stroke::new(1.0, palette.subtle_border),
        );
    } else if !tab_hovered {
        // Subtle vertical divider between inactive tabs
        ui.painter().line_segment(
            [
                Pos2::new(rect.right() - 0.5, rect.top() + 7.0),
                Pos2::new(rect.right() - 0.5, rect.bottom() - 7.0),
            ],
            Stroke::new(1.0, palette.subtle_border),
        );
    }

    // Tab title clipped cleanly before the close button
    let title = doc.display_title();
    let title_clip = Rect::from_min_max(
        Pos2::new(rect.left() + 10.0, rect.top()),
        Pos2::new(close_rect.left() - 4.0, rect.bottom()),
    );
    let text_color = if is_active {
        palette.text_primary
    } else {
        palette.text_secondary
    };
    ui.painter().with_clip_rect(title_clip).text(
        Pos2::new(rect.left() + 11.0, rect.center().y),
        egui::Align2::LEFT_CENTER,
        &title,
        FontId::proportional(12.5),
        text_color,
    );

    // Dirty dot when modified & not hovering close, otherwise crisp × button
    let dirty = doc.is_dirty();
    if dirty && !close_hovered {
        ui.painter()
            .circle_filled(close_rect.center(), 3.2, palette.dirty_dot);
    } else if is_active || tab_hovered {
        if close_hovered {
            ui.painter()
                .rect_filled(close_rect, CornerRadius::same(4), palette.border);
        }
        ui.painter().text(
            close_rect.center(),
            egui::Align2::CENTER_CENTER,
            "×",
            FontId::proportional(13.5),
            if close_hovered {
                palette.text_primary
            } else {
                palette.text_muted
            },
        );
    }

    if let Some(path) = &doc.path {
        let _ = response.clone().on_hover_text(path.display().to_string());
    }

    if response.middle_clicked() {
        return SingleTabClick::Close;
    }

    if response.clicked() {
        if let Some(pos) = response.interact_pointer_pos()
            && close_rect.expand(2.0).contains(pos)
        {
            return SingleTabClick::Close;
        }
        return SingleTabClick::Select;
    }

    SingleTabClick::None
}
