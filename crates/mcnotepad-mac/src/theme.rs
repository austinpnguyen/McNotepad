use eframe::egui::{self, Color32, CornerRadius, Stroke, Visuals};
use mcnotepad_core::ThemeMode;

#[derive(Debug, Clone, Copy)]
pub struct Palette {
    pub is_dark: bool,
    pub tab_strip_bg: Color32,
    pub tab_inactive_bg: Color32,
    pub tab_hover_bg: Color32,
    pub tab_active_bg: Color32,
    pub menu_bar_bg: Color32,
    pub editor_bg: Color32,
    pub status_bar_bg: Color32,
    pub panel_bg: Color32,
    pub card_bg: Color32,
    pub border: Color32,
    pub subtle_border: Color32,
    pub text_primary: Color32,
    pub text_secondary: Color32,
    pub text_muted: Color32,
    pub accent: Color32,
    pub selection_bg: Color32,
    pub caret: Color32,
    pub find_match_bg: Color32,
    pub find_active_bg: Color32,
    pub dirty_dot: Color32,
}

impl Palette {
    pub fn resolve(mode: ThemeMode) -> Self {
        let dark = match mode {
            ThemeMode::Dark => true,
            ThemeMode::Light => false,
            ThemeMode::System => matches!(dark_light::detect(), Ok(dark_light::Mode::Dark)),
        };
        if dark { Self::dark() } else { Self::light() }
    }

    pub fn dark() -> Self {
        Self {
            is_dark: true,
            tab_strip_bg: Color32::from_rgb(32, 32, 32),
            tab_inactive_bg: Color32::TRANSPARENT,
            tab_hover_bg: Color32::from_rgb(45, 45, 45),
            tab_active_bg: Color32::from_rgb(44, 44, 44),
            menu_bar_bg: Color32::from_rgb(44, 44, 44),
            editor_bg: Color32::from_rgb(39, 39, 39),
            status_bar_bg: Color32::from_rgb(44, 44, 44),
            panel_bg: Color32::from_rgb(45, 45, 45),
            card_bg: Color32::from_rgb(50, 50, 50),
            border: Color32::from_rgb(66, 66, 66),
            subtle_border: Color32::from_rgb(54, 54, 54),
            text_primary: Color32::from_rgb(243, 243, 243),
            text_secondary: Color32::from_rgb(198, 198, 198),
            text_muted: Color32::from_rgb(150, 150, 150),
            accent: Color32::from_rgb(96, 205, 255),
            selection_bg: Color32::from_rgba_unmultiplied(38, 118, 200, 128),
            caret: Color32::from_rgb(245, 245, 245),
            find_match_bg: Color32::from_rgba_unmultiplied(212, 160, 23, 95),
            find_active_bg: Color32::from_rgba_unmultiplied(245, 130, 32, 175),
            dirty_dot: Color32::from_rgb(96, 205, 255),
        }
    }

    pub fn light() -> Self {
        Self {
            is_dark: false,
            tab_strip_bg: Color32::from_rgb(232, 236, 241),
            tab_inactive_bg: Color32::TRANSPARENT,
            tab_hover_bg: Color32::from_rgb(240, 243, 247),
            tab_active_bg: Color32::from_rgb(249, 249, 249),
            menu_bar_bg: Color32::from_rgb(249, 249, 249),
            editor_bg: Color32::from_rgb(255, 255, 255),
            status_bar_bg: Color32::from_rgb(243, 243, 243),
            panel_bg: Color32::from_rgb(252, 252, 252),
            card_bg: Color32::from_rgb(255, 255, 255),
            border: Color32::from_rgb(218, 222, 228),
            subtle_border: Color32::from_rgb(232, 234, 238),
            text_primary: Color32::from_rgb(26, 26, 26),
            text_secondary: Color32::from_rgb(76, 76, 76),
            text_muted: Color32::from_rgb(112, 112, 112),
            accent: Color32::from_rgb(0, 103, 192),
            selection_bg: Color32::from_rgba_unmultiplied(0, 120, 215, 76),
            caret: Color32::from_rgb(20, 20, 20),
            find_match_bg: Color32::from_rgba_unmultiplied(255, 230, 90, 150),
            find_active_bg: Color32::from_rgba_unmultiplied(255, 150, 50, 195),
            dirty_dot: Color32::from_rgb(0, 103, 192),
        }
    }

    pub fn apply_to_egui(&self, ctx: &egui::Context) {
        let mut visuals = if self.is_dark {
            Visuals::dark()
        } else {
            Visuals::light()
        };

        visuals.panel_fill = self.editor_bg;
        visuals.window_fill = self.panel_bg;
        visuals.window_stroke = Stroke::new(1.0, self.border);
        visuals.window_corner_radius = CornerRadius::same(8);
        visuals.menu_corner_radius = CornerRadius::same(8);
        visuals.override_text_color = Some(self.text_primary);
        visuals.selection.bg_fill = self.selection_bg;
        visuals.selection.stroke = Stroke::new(1.0, self.accent);
        visuals.widgets.noninteractive.bg_fill = self.panel_bg;
        visuals.widgets.noninteractive.bg_stroke = Stroke::new(1.0, self.subtle_border);
        visuals.widgets.noninteractive.fg_stroke = Stroke::new(1.0, self.text_primary);
        visuals.widgets.inactive.bg_fill = if self.is_dark {
            Color32::from_rgb(56, 56, 56)
        } else {
            Color32::from_rgb(245, 245, 245)
        };
        visuals.widgets.inactive.weak_bg_fill = Color32::TRANSPARENT;
        visuals.widgets.inactive.bg_stroke = Stroke::new(1.0, self.border);
        visuals.widgets.inactive.corner_radius = CornerRadius::same(5);
        visuals.widgets.hovered.bg_fill = self.tab_hover_bg;
        visuals.widgets.hovered.weak_bg_fill = self.tab_hover_bg;
        visuals.widgets.hovered.bg_stroke = Stroke::new(1.0, self.accent);
        visuals.widgets.hovered.corner_radius = CornerRadius::same(5);
        visuals.widgets.active.bg_fill = self.accent.linear_multiply(0.25);
        visuals.widgets.active.corner_radius = CornerRadius::same(5);
        visuals.extreme_bg_color = self.editor_bg;

        ctx.set_visuals(visuals);
    }
}
