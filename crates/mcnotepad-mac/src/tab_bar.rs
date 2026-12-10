use crate::icons;
use crate::theme::Palette;
use eframe::egui::{
    self, Align, CornerRadius, FontId, Layout, Pos2, Rect, Sense, Stroke, Vec2, ViewportCommand,
};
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

    // Unified macOS titlebar + Windows 11 tab strip (78px left clears native traffic lights).
    let frame = egui::Frame::NONE
        .fill(palette.tab_strip_bg)
        .inner_margin(egui::Margin {
            left: 78,
            right: 12,
            top: 7,
            bottom: 0,
        });

    let inner = frame.show(ui, |ui| {
        ui.set_min_height(33.0);
        ui.horizontal(|ui| {
            ui.spacing_mut().item_spacing = Vec2::new(4.0, 0.0);

            let right_controls_width = 40.0;
            let plus_btn_width = 34.0;
            let avail = (ui.available_width() - right_controls_width - plus_btn_width).max(160.0);
            let count = docs.len().max(1) as f32;
            let tab_width = (avail / count).clamp(145.0, 235.0);
            let strip_width = (tab_width * count + (count - 1.0) * 4.0).min(avail);

            egui::ScrollArea::horizontal()
                .id_salt("tab_bar_scroll")
                .scroll_bar_visibility(egui::scroll_area::ScrollBarVisibility::AlwaysHidden)
                .max_width(strip_width)
                .show(ui, |ui| {
                    ui.horizontal(|ui| {
                        ui.spacing_mut().item_spacing = Vec2::new(4.0, 0.0);
                        for (idx, doc) in docs.iter().enumerate() {
                            let is_active = idx == active_index && !settings_open;
                            match draw_single_tab(ui, doc, tab_width, is_active, palette) {
                                SingleTabClick::Select => action = TabBarAction::Select(idx),
                                SingleTabClick::Close => action = TabBarAction::Close(idx),
                                SingleTabClick::None => {}
                            }
                        }
                    });
                });

            // Crisp vector `+` New Tab button
            let (plus_rect, plus_resp) =
                ui.allocate_exact_size(Vec2::new(28.0, 28.0), Sense::click());
            if plus_resp.hovered() {
                ui.painter().rect_filled(
                    plus_rect.shrink(1.0),
                    CornerRadius::same(7),
                    palette.tab_hover_bg,
                );
            }
            icons::draw_plus(
                ui.painter(),
                plus_rect.center(),
                10.0,
                if plus_resp.hovered() {
                    palette.text_primary
                } else {
                    palette.text_secondary
                },
            );
            if plus_resp.on_hover_text("New tab (⌘T)").clicked() {
                action = TabBarAction::NewTab;
            }

            // Draggable empty titlebar spacer
            let drag_w = (ui.available_width() - 34.0).max(8.0);
            let (_, drag_resp) =
                ui.allocate_exact_size(Vec2::new(drag_w, 28.0), Sense::click_and_drag());
            if drag_resp.is_pointer_button_down_on() && ui.input(|i| i.pointer.primary_pressed()) {
                ui.ctx().send_viewport_cmd(ViewportCommand::StartDrag);
            }
            if drag_resp.double_clicked() {
                let maximized = ui.input(|i| i.viewport().maximized.unwrap_or(false));
                ui.ctx()
                    .send_viewport_cmd(ViewportCommand::Maximized(!maximized));
            }

            // Right-aligned crisp vector Settings gear
            ui.with_layout(Layout::right_to_left(Align::Center), |ui| {
                let (gear_rect, gear_resp) =
                    ui.allocate_exact_size(Vec2::new(30.0, 28.0), Sense::click());
                if gear_resp.hovered() || settings_open {
                    ui.painter().rect_filled(
                        gear_rect.shrink(1.0),
                        CornerRadius::same(7),
                        if settings_open {
                            palette.tab_active_bg
                        } else {
                            palette.tab_hover_bg
                        },
                    );
                }
                icons::draw_gear(
                    ui.painter(),
                    gear_rect.center(),
                    5.6,
                    if settings_open {
                        palette.accent
                    } else if gear_resp.hovered() {
                        palette.text_primary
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

    let rect = inner.response.rect;
    ui.painter().line_segment(
        [
            Pos2::new(rect.left(), rect.bottom()),
            Pos2::new(rect.right(), rect.bottom()),
        ],
        Stroke::new(1.0, palette.subtle_border),
    );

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
    let height = 33.0;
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
        nw: 8,
        ne: 8,
        sw: 0,
        se: 0,
    };

    if bg != egui::Color32::TRANSPARENT {
        ui.painter().rect_filled(rect, rounding, bg);
    }

    if is_active {
        // Subtle crisp top accent indicator + side border blending seamlessly into toolbar
        ui.painter().line_segment(
            [
                Pos2::new(rect.left() + 8.0, rect.top() + 0.5),
                Pos2::new(rect.right() - 8.0, rect.top() + 0.5),
            ],
            Stroke::new(1.0, palette.border),
        );
        ui.painter().line_segment(
            [
                Pos2::new(rect.left() + 0.5, rect.top() + 8.0),
                Pos2::new(rect.left() + 0.5, rect.bottom() + 1.0),
            ],
            Stroke::new(1.0, palette.subtle_border),
        );
        ui.painter().line_segment(
            [
                Pos2::new(rect.right() - 0.5, rect.top() + 8.0),
                Pos2::new(rect.right() - 0.5, rect.bottom() + 1.0),
            ],
            Stroke::new(1.0, palette.subtle_border),
        );
    } else if !tab_hovered {
        ui.painter().line_segment(
            [
                Pos2::new(rect.right() - 0.5, rect.top() + 9.0),
                Pos2::new(rect.right() - 0.5, rect.bottom() - 9.0),
            ],
            Stroke::new(1.0, palette.subtle_border),
        );
    }

    // Crisp vector page icon on left side of tab
    let icon_center = Pos2::new(rect.left() + 15.0, rect.center().y);
    icons::draw_doc_icon(
        ui.painter(),
        icon_center,
        if is_active {
            palette.accent
        } else {
            palette.text_muted
        },
    );

    // Tab title clipped cleanly between icon and close button
    let title = doc.display_title();
    let title_clip = Rect::from_min_max(
        Pos2::new(rect.left() + 26.0, rect.top()),
        Pos2::new(close_rect.left() - 6.0, rect.bottom()),
    );
    let text_color = if is_active {
        palette.text_primary
    } else {
        palette.text_secondary
    };
    ui.painter().with_clip_rect(title_clip).text(
        Pos2::new(rect.left() + 26.0, rect.center().y),
        egui::Align2::LEFT_CENTER,
        &title,
        FontId::proportional(12.5),
        text_color,
    );

    // Unsaved dirty dot or crisp vector × close button
    let dirty = doc.is_dirty();
    if dirty && !close_hovered {
        ui.painter()
            .circle_filled(close_rect.center(), 3.2, palette.dirty_dot);
    } else if is_active || tab_hovered {
        if close_hovered {
            ui.painter()
                .rect_filled(close_rect, CornerRadius::same(5), palette.border);
        }
        icons::draw_close(
            ui.painter(),
            close_rect.center(),
            7.5,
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
