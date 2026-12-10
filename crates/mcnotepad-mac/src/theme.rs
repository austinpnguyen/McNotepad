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
            tab_strip_bg: Color32::from_rgb(28, 28, 30),
            tab_inactive_bg: Color32::TRANSPARENT,
            tab_hover_bg: Color32::from_rgb(44, 44, 48),
            tab_active_bg: Color32::from_rgb(40, 40, 44),
            menu_bar_bg: Color32::from_rgb(40, 40, 44),
            editor_bg: Color32::from_rgb(30, 30, 32),
            status_bar_bg: Color32::from_rgb(36, 36, 39),
            panel_bg: Color32::from_rgb(42, 42, 46),
            card_bg: Color32::from_rgb(44, 44, 48),
            border: Color32::from_rgb(64, 64, 70),
            subtle_border: Color32::from_rgb(50, 50, 56),
            text_primary: Color32::from_rgb(242, 242, 245),
            text_secondary: Color32::from_rgb(192, 192, 200),
            text_muted: Color32::from_rgb(138, 138, 148),
            accent: Color32::from_rgb(82, 190, 255),
            selection_bg: Color32::from_rgba_unmultiplied(40, 128, 220, 118),
            caret: Color32::from_rgb(82, 190, 255),
            find_match_bg: Color32::from_rgba_unmultiplied(230, 178, 35, 92),
            find_active_bg: Color32::from_rgba_unmultiplied(255, 138, 38, 185),
            dirty_dot: Color32::from_rgb(82, 190, 255),
        }
    }

    pub fn light() -> Self {
        Self {
            is_dark: false,
            tab_strip_bg: Color32::from_rgb(236, 238, 242),
            tab_inactive_bg: Color32::TRANSPARENT,
            tab_hover_bg: Color32::from_rgb(243, 245, 248),
            tab_active_bg: Color32::from_rgb(252, 252, 253),
            menu_bar_bg: Color32::from_rgb(252, 252, 253),
            editor_bg: Color32::from_rgb(255, 255, 255),
            status_bar_bg: Color32::from_rgb(246, 247, 249),
            panel_bg: Color32::from_rgb(253, 253, 254),
            card_bg: Color32::from_rgb(255, 255, 255),
            border: Color32::from_rgb(220, 223, 229),
            subtle_border: Color32::from_rgb(234, 236, 240),
            text_primary: Color32::from_rgb(24, 25, 28),
            text_secondary: Color32::from_rgb(82, 86, 94),
            text_muted: Color32::from_rgb(126, 131, 140),
            accent: Color32::from_rgb(0, 108, 209),
            selection_bg: Color32::from_rgba_unmultiplied(0, 118, 228, 66),
            caret: Color32::from_rgb(0, 108, 209),
            find_match_bg: Color32::from_rgba_unmultiplied(255, 228, 86, 165),
            find_active_bg: Color32::from_rgba_unmultiplied(255, 152, 46, 205),
            dirty_dot: Color32::from_rgb(0, 108, 209),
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
        visuals.window_corner_radius = CornerRadius::same(10);
        visuals.menu_corner_radius = CornerRadius::same(10);
        visuals.popup_shadow = egui::Shadow {
            offset: [0, 6],
            blur: 18,
            spread: 0,
            color: Color32::from_black_alpha(if self.is_dark { 120 } else { 32 }),
        };
        visuals.override_text_color = Some(self.text_primary);
        visuals.selection.bg_fill = self.selection_bg;
        visuals.selection.stroke = Stroke::new(1.0, self.accent);

        // Flat, modern borderless Fluent/macOS button styling by default
        visuals.widgets.noninteractive.bg_fill = self.panel_bg;
        visuals.widgets.noninteractive.bg_stroke = Stroke::new(1.0, self.subtle_border);
        visuals.widgets.noninteractive.fg_stroke = Stroke::new(1.0, self.text_primary);

        visuals.widgets.inactive.bg_fill = if self.is_dark {
            Color32::from_rgb(52, 52, 58)
        } else {
            Color32::from_rgb(241, 243, 246)
        };
        visuals.widgets.inactive.weak_bg_fill = Color32::TRANSPARENT;
        visuals.widgets.inactive.bg_stroke = Stroke::NONE;
        visuals.widgets.inactive.corner_radius = CornerRadius::same(6);
        visuals.widgets.inactive.fg_stroke = Stroke::new(1.0, self.text_primary);

        visuals.widgets.hovered.bg_fill = self.tab_hover_bg;
        visuals.widgets.hovered.weak_bg_fill = self.tab_hover_bg;
        visuals.widgets.hovered.bg_stroke = Stroke::new(1.0, self.subtle_border);
        visuals.widgets.hovered.corner_radius = CornerRadius::same(6);
        visuals.widgets.hovered.fg_stroke = Stroke::new(1.0, self.text_primary);

        visuals.widgets.active.bg_fill = self.accent.linear_multiply(0.20);
        visuals.widgets.active.weak_bg_fill = self.accent.linear_multiply(0.20);
        visuals.widgets.active.bg_stroke = Stroke::new(1.0, self.accent.linear_multiply(0.5));
        visuals.widgets.active.corner_radius = CornerRadius::same(6);

        visuals.widgets.open.bg_fill = self.tab_hover_bg;
        visuals.widgets.open.weak_bg_fill = self.tab_hover_bg;
        visuals.widgets.open.bg_stroke = Stroke::NONE;
        visuals.widgets.open.corner_radius = CornerRadius::same(6);

        visuals.extreme_bg_color = self.editor_bg;

        ctx.set_visuals(visuals);
    }
}
