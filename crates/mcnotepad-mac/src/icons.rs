use crate::theme::Palette;
use eframe::egui::{Color32, Painter, Pos2, Rect, Stroke, Vec2};
use std::f32::consts::TAU;

pub fn draw_plus(painter: &Painter, center: Pos2, size: f32, color: Color32) {
    let r = size * 0.5;
    let stroke = Stroke::new(1.5, color);
    painter.line_segment(
        [Pos2::new(center.x - r, center.y), Pos2::new(center.x + r, center.y)],
        stroke,
    );
    painter.line_segment(
        [Pos2::new(center.x, center.y - r), Pos2::new(center.x, center.y + r)],
        stroke,
    );
}

pub fn draw_close(painter: &Painter, center: Pos2, size: f32, color: Color32) {
    let r = size * 0.42;
    let stroke = Stroke::new(1.35, color);
    painter.line_segment(
        [Pos2::new(center.x - r, center.y - r), Pos2::new(center.x + r, center.y + r)],
        stroke,
    );
    painter.line_segment(
        [Pos2::new(center.x + r, center.y - r), Pos2::new(center.x - r, center.y + r)],
        stroke,
    );
}

pub fn draw_doc_icon(painter: &Painter, center: Pos2, color: Color32) {
    let rect = Rect::from_center_size(center, Vec2::new(10.0, 12.5));
    let stroke = Stroke::new(1.15, color);
    painter.rect_stroke(rect, 2.0, stroke, eframe::egui::StrokeKind::Middle);
    // Two tiny text lines inside page
    painter.line_segment(
        [Pos2::new(rect.left() + 2.5, rect.top() + 4.5), Pos2::new(rect.right() - 2.5, rect.top() + 4.5)],
        Stroke::new(1.0, color),
    );
    painter.line_segment(
        [Pos2::new(rect.left() + 2.5, rect.top() + 7.5), Pos2::new(rect.right() - 3.8, rect.top() + 7.5)],
        Stroke::new(1.0, color),
    );
}

pub fn draw_gear(painter: &Painter, center: Pos2, radius: f32, color: Color32) {
    let stroke = Stroke::new(1.35, color);
    painter.circle_stroke(center, radius * 0.42, stroke);
    painter.circle_stroke(center, radius * 0.78, stroke);
    for i in 0..8 {
        let angle = (i as f32 / 8.0) * TAU;
        let dir = Vec2::new(angle.cos(), angle.sin());
        let p1 = center + dir * (radius * 0.74);
        let p2 = center + dir * (radius * 1.05);
        painter.line_segment([p1, p2], Stroke::new(1.7, color));
    }
}

pub fn draw_cloud(painter: &Painter, center: Pos2, color: Color32) {
    let stroke = Stroke::new(1.3, color);
    let base_y = center.y + 3.2;
    painter.line_segment(
        [Pos2::new(center.x - 4.8, base_y), Pos2::new(center.x + 4.8, base_y)],
        stroke,
    );
    painter.circle_stroke(Pos2::new(center.x - 4.0, center.y + 0.8), 2.5, stroke);
    painter.circle_stroke(Pos2::new(center.x - 0.5, center.y - 1.2), 3.6, stroke);
    painter.circle_stroke(Pos2::new(center.x + 4.2, center.y + 0.8), 2.5, stroke);
}

pub fn draw_search(painter: &Painter, center: Pos2, color: Color32) {
    let stroke = Stroke::new(1.4, color);
    let c = Pos2::new(center.x - 1.2, center.y - 1.2);
    painter.circle_stroke(c, 4.3, stroke);
    painter.line_segment(
        [Pos2::new(c.x + 3.1, c.y + 3.1), Pos2::new(c.x + 6.0, c.y + 6.0)],
        stroke,
    );
}

pub fn draw_sun(painter: &Painter, center: Pos2, color: Color32) {
    let stroke = Stroke::new(1.3, color);
    painter.circle_stroke(center, 3.2, stroke);
    for i in 0..8 {
        let angle = (i as f32 / 8.0) * TAU;
        let dir = Vec2::new(angle.cos(), angle.sin());
        painter.line_segment([center + dir * 4.8, center + dir * 6.5], stroke);
    }
}

pub fn draw_moon(painter: &Painter, center: Pos2, color: Color32, bg: Color32) {
    painter.circle_filled(center, 5.4, color);
    painter.circle_filled(Pos2::new(center.x + 2.6, center.y - 1.8), 4.6, bg);
}

pub fn draw_bullet_list(painter: &Painter, center: Pos2, color: Color32) {
    let stroke = Stroke::new(1.3, color);
    for row in [-3.8f32, 0.0, 3.8] {
        let y = center.y + row;
        painter.circle_filled(Pos2::new(center.x - 5.2, y), 1.2, color);
        painter.line_segment(
            [Pos2::new(center.x - 2.0, y), Pos2::new(center.x + 5.8, y)],
            stroke,
        );
    }
}

pub fn draw_numbered_list(painter: &Painter, center: Pos2, color: Color32) {
    let stroke = Stroke::new(1.3, color);
    for (idx, row) in [-3.8f32, 0.0, 3.8].iter().enumerate() {
        let y = center.y + *row;
        painter.line_segment(
            [Pos2::new(center.x - 1.4, y), Pos2::new(center.x + 5.8, y)],
            stroke,
        );
        // Compact numeric glyph dots/ticks on left
        let x = center.x - 5.2;
        if idx == 0 {
            painter.line_segment([Pos2::new(x, y - 1.2), Pos2::new(x, y + 1.2)], Stroke::new(1.2, color));
        } else {
            painter.circle_filled(Pos2::new(x, y), 1.0, color);
        }
    }
}

pub fn draw_checklist(painter: &Painter, center: Pos2, color: Color32) {
    let box_rect = Rect::from_center_size(Pos2::new(center.x - 3.6, center.y), Vec2::splat(7.0));
    painter.rect_stroke(
        box_rect,
        1.8,
        Stroke::new(1.2, color),
        eframe::egui::StrokeKind::Middle,
    );
    // Checkmark inside box
    painter.line_segment(
        [Pos2::new(box_rect.left() + 1.6, box_rect.center().y), Pos2::new(box_rect.center().x - 0.3, box_rect.bottom() - 1.7)],
        Stroke::new(1.25, color),
    );
    painter.line_segment(
        [Pos2::new(box_rect.center().x - 0.3, box_rect.bottom() - 1.7), Pos2::new(box_rect.right() - 1.4, box_rect.top() + 1.8)],
        Stroke::new(1.25, color),
    );
    // Line next to box
    painter.line_segment(
        [Pos2::new(center.x + 1.5, center.y), Pos2::new(center.x + 6.4, center.y)],
        Stroke::new(1.3, color),
    );
}

pub fn draw_link(painter: &Painter, center: Pos2, color: Color32) {
    let stroke = Stroke::new(1.35, color);
    let left = Rect::from_center_size(Pos2::new(center.x - 2.6, center.y), Vec2::new(6.8, 4.6));
    let right = Rect::from_center_size(Pos2::new(center.x + 2.6, center.y), Vec2::new(6.8, 4.6));
    painter.rect_stroke(left, 2.3, stroke, eframe::egui::StrokeKind::Middle);
    painter.rect_stroke(right, 2.3, stroke, eframe::egui::StrokeKind::Middle);
}

pub fn draw_clear_format(painter: &Painter, center: Pos2, palette: &Palette) {
    let stroke = Stroke::new(1.35, palette.text_primary);
    // Crisp "T"
    painter.line_segment(
        [Pos2::new(center.x - 5.0, center.y - 4.5), Pos2::new(center.x + 3.8, center.y - 4.5)],
        stroke,
    );
    painter.line_segment(
        [Pos2::new(center.x - 0.6, center.y - 4.5), Pos2::new(center.x - 0.6, center.y + 4.8)],
        stroke,
    );
    // Diagonal slash across T indicating clear formatting
    painter.line_segment(
        [Pos2::new(center.x - 5.5, center.y + 5.0), Pos2::new(center.x + 5.5, center.y - 5.0)],
        Stroke::new(1.35, palette.text_muted),
    );
}
