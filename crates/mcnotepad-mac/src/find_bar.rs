use crate::theme::Palette;
use eframe::egui::{self, Align, Area, Button, CornerRadius, FontId, Id, Key, Order, Pos2, RichText, Stroke, TextEdit, Vec2};
use mcnotepad_core::{MatchSpan, SearchOptions};

#[derive(Debug, Default)]
pub struct FindBarState {
    pub open: bool,
    pub show_replace: bool,
    pub query: String,
    pub replacement: String,
    pub options: SearchOptions,
    pub matches: Vec<MatchSpan>,
    pub active_match: Option<usize>,
    pub regex_error: Option<String>,
    pub focus_query_next_frame: bool,
    pub last_doc_id: u64,
    pub last_doc_revision: u64,
    pub last_query: String,
    pub last_options: SearchOptions,
}

impl FindBarState {
    pub fn new() -> Self {
        Self {
            options: SearchOptions {
                wrap_around: true,
                ..Default::default()
            },
            ..Default::default()
        }
    }

    pub fn needs_refresh(&self, doc_id: u64, revision: u64) -> bool {
        self.last_doc_id != doc_id
            || self.last_doc_revision != revision
            || self.last_query != self.query
            || self.last_options != self.options
    }

    pub fn mark_refreshed(&mut self, doc_id: u64, revision: u64) {
        self.last_doc_id = doc_id;
        self.last_doc_revision = revision;
        self.last_query = self.query.clone();
        self.last_options = self.options.clone();
    }
}

pub enum FindBarAction {
    None,
    FindNext,
    FindPrev,
    ReplaceOne,
    ReplaceAll,
    Close,
}

pub fn show_find_bar(
    ctx: &egui::Context,
    anchor_top_right: Pos2,
    state: &mut FindBarState,
    palette: &Palette,
) -> FindBarAction {
    if !state.open {
        return FindBarAction::None;
    }

    let mut action = FindBarAction::None;
    let width = 440.0;

    Area::new(Id::unique("find_replace_overlay"))
        .order(Order::Foreground)
        .fixed_pos(Pos2::new(
            (anchor_top_right.x - width - 16.0).max(16.0),
            anchor_top_right.y + 8.0,
        ))
        .show(ctx, |ui| {
            let frame = egui::Frame::NONE
                .fill(palette.panel_bg)
                .stroke(Stroke::new(1.0, palette.border))
                .corner_radius(CornerRadius::same(8))
                .shadow(egui::Shadow {
                    offset: [0, 4],
                    blur: 14,
                    spread: 0,
                    color: egui::Color32::from_black_alpha(if palette.is_dark { 110 } else { 35 }),
                })
                .inner_margin(egui::Margin::same(10));

            frame.show(ui, |ui| {
                ui.set_width(width - 20.0);
                ui.spacing_mut().item_spacing = Vec2::new(6.0, 6.0);

                // Row 1: expand replace chevron, Find input, match count, prev/next, options, close
                ui.horizontal(|ui| {
                    let chevron = if state.show_replace { "▾" } else { "▸" };
                    if ui
                        .add(Button::new(chevron).min_size(Vec2::new(22.0, 24.0)))
                        .on_hover_text("Toggle Replace")
                        .clicked()
                    {
                        state.show_replace = !state.show_replace;
                    }

                    let query_id = Id::unique("mcnotepad_find_input");
                    let find_resp = ui.add_sized(
                        Vec2::new(195.0, 24.0),
                        TextEdit::singleline(&mut state.query)
                            .id(query_id)
                            .hint_text("Find"),
                    );
                    if state.focus_query_next_frame {
                        find_resp.request_focus();
                        state.focus_query_next_frame = false;
                    }
                    if find_resp.has_focus() {
                        if ui.input(|i| i.key_pressed(Key::Enter)) {
                            if ui.input(|i| i.modifiers.shift) {
                                action = FindBarAction::FindPrev;
                            } else {
                                action = FindBarAction::FindNext;
                            }
                        } else if ui.input(|i| i.key_pressed(Key::Escape)) {
                            action = FindBarAction::Close;
                        }
                    }

                    // Match counter (e.g., "3 of 12" or "No results")
                    let count_text = if state.query.is_empty() {
                        String::new()
                    } else if state.regex_error.is_some() {
                        "Invalid".to_owned()
                    } else if state.matches.is_empty() {
                        "0/0".to_owned()
                    } else {
                        let cur = state.active_match.map(|i| i + 1).unwrap_or(0);
                        format!("{}/{}", cur, state.matches.len())
                    };
                    if !count_text.is_empty() {
                        ui.label(
                            RichText::new(count_text)
                                .font(FontId::proportional(11.0))
                                .color(if state.matches.is_empty() {
                                    egui::Color32::from_rgb(230, 100, 100)
                                } else {
                                    palette.text_muted
                                }),
                        );
                    }

                    ui.with_layout(egui::Layout::right_to_left(Align::Center), |ui| {
                        if ui
                            .add(Button::new("×").min_size(Vec2::new(24.0, 24.0)))
                            .on_hover_text("Close (Esc)")
                            .clicked()
                        {
                            action = FindBarAction::Close;
                        }
                        if ui
                            .add(Button::new("↓").min_size(Vec2::new(24.0, 24.0)))
                            .on_hover_text("Find next (F3 / Enter)")
                            .clicked()
                        {
                            action = FindBarAction::FindNext;
                        }
                        if ui
                            .add(Button::new("↑").min_size(Vec2::new(24.0, 24.0)))
                            .on_hover_text("Find previous (⇧F3)")
                            .clicked()
                        {
                            action = FindBarAction::FindPrev;
                        }
                    });
                });

                // Row 2 (optional): Replace input & buttons
                if state.show_replace {
                    ui.horizontal(|ui| {
                        ui.add_space(28.0);
                        let rep_resp = ui.add_sized(
                            Vec2::new(195.0, 24.0),
                            TextEdit::singleline(&mut state.replacement).hint_text("Replace"),
                        );
                        if rep_resp.has_focus() && ui.input(|i| i.key_pressed(Key::Escape)) {
                            action = FindBarAction::Close;
                        }
                        if ui
                            .add(Button::new("Replace").min_size(Vec2::new(66.0, 24.0)))
                            .clicked()
                        {
                            action = FindBarAction::ReplaceOne;
                        }
                        if ui
                            .add(Button::new("Replace all").min_size(Vec2::new(78.0, 24.0)))
                            .clicked()
                        {
                            action = FindBarAction::ReplaceAll;
                        }
                    });
                }

                // Row 3: Windows 11 Notepad option pills (Match case, Whole word, Wrap around, Regex)
                ui.horizontal(|ui| {
                    ui.add_space(28.0);
                    toggle_pill(
                        ui,
                        "Aa",
                        "Match case",
                        &mut state.options.case_sensitive,
                        palette,
                    );
                    toggle_pill(
                        ui,
                        "W",
                        "Match whole word",
                        &mut state.options.whole_word,
                        palette,
                    );
                    toggle_pill(
                        ui,
                        ".*",
                        "Regular expression",
                        &mut state.options.use_regex,
                        palette,
                    );
                    toggle_pill(
                        ui,
                        "Wrap",
                        "Wrap around",
                        &mut state.options.wrap_around,
                        palette,
                    );
                });

                if let Some(err) = &state.regex_error {
                    ui.label(
                        RichText::new(err)
                            .font(FontId::proportional(11.0))
                            .color(egui::Color32::from_rgb(230, 100, 100)),
                    );
                }
            });
        });

    action
}

fn toggle_pill(
    ui: &mut egui::Ui,
    label: &str,
    tooltip: &str,
    value: &mut bool,
    palette: &Palette,
) {
    let text = RichText::new(label)
        .font(FontId::proportional(11.5))
        .color(if *value {
            palette.accent
        } else {
            palette.text_secondary
        });
    let btn = Button::new(text)
        .fill(if *value {
            palette.accent.linear_multiply(0.18)
        } else {
            egui::Color32::TRANSPARENT
        })
        .stroke(Stroke::new(
            1.0,
            if *value {
                palette.accent
            } else {
                palette.border
            },
        ))
        .corner_radius(CornerRadius::same(4))
        .min_size(Vec2::new(28.0, 22.0));

    if ui.add(btn).on_hover_text(tooltip).clicked() {
        *value = !*value;
    }
}

#[derive(Debug, Default)]
pub struct GoToDialogState {
    pub open: bool,
    pub input: String,
    pub focus_next_frame: bool,
    pub error: Option<String>,
}

pub enum GoToAction {
    None,
    Jump(usize),
    Close,
}

pub fn show_goto_dialog(
    ctx: &egui::Context,
    state: &mut GoToDialogState,
    max_lines: usize,
    palette: &Palette,
) -> GoToAction {
    if !state.open {
        return GoToAction::None;
    }

    let mut action = GoToAction::None;
    egui::Window::new("Go to line")
        .collapsible(false)
        .resizable(false)
        .anchor(egui::Align2::CENTER_CENTER, Vec2::ZERO)
        .fixed_size(Vec2::new(300.0, 120.0))
        .show(ctx, |ui| {
            ui.label(
                RichText::new(format!("Line number (1 – {}):", max_lines))
                    .color(palette.text_secondary),
            );
            ui.add_space(6.0);
            let resp = ui.add_sized(
                Vec2::new(ui.available_width(), 26.0),
                TextEdit::singleline(&mut state.input).hint_text("Line number"),
            );
            if state.focus_next_frame {
                resp.request_focus();
                state.focus_next_frame = false;
            }
            if let Some(err) = &state.error {
                ui.add_space(4.0);
                ui.label(
                    RichText::new(err)
                        .font(FontId::proportional(11.5))
                        .color(egui::Color32::from_rgb(230, 100, 100)),
                );
            }
            ui.add_space(10.0);

            let submit = resp.has_focus() && ui.input(|i| i.key_pressed(Key::Enter));
            let escape = ui.input(|i| i.key_pressed(Key::Escape));

            ui.with_layout(egui::Layout::right_to_left(Align::Center), |ui| {
                if ui.button("Cancel").clicked() || escape {
                    action = GoToAction::Close;
                }
                if ui.button("Go to").clicked() || submit {
                    match state.input.trim().parse::<usize>() {
                        Ok(n) if n >= 1 && n <= max_lines => {
                            state.error = None;
                            action = GoToAction::Jump(n);
                        }
                        _ => {
                            state.error = Some(format!(
                                "Enter a line number between 1 and {}.",
                                max_lines
                            ));
                        }
                    }
                }
            });
        });

    action
}
