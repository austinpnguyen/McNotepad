use crate::fonts::FontManager;
use crate::theme::Palette;
use eframe::egui::{
    self, Color32, CursorIcon, Event, FontId, Galley, ImeEvent, Key, Pos2, Rect, ScrollArea, Sense,
    Stroke, Vec2,
    text::{CCursor, LayoutJob},
};
use mcnotepad_core::{Document, MatchSpan};
use std::sync::Arc;

#[derive(Default)]
pub struct EditorState {
    pub ime_preedit: Option<String>,
    pub scroll_to_caret: bool,
    pub dragging_selection: bool,
    pub last_click_time: f64,
    pub last_click_pos: Pos2,
    pub click_streak: u8,
    pub caret_blink_reset: f64,
    cached_doc_id: u64,
    cached_revision: u64,
    cached_font_bits: u32,
    cached_wrap_width_px: i32,
    cached_word_wrap: bool,
    /// Cumulative Y offsets per line (len = num_lines + 1) when word wrap is enabled.
    line_y_offsets: Vec<f32>,
    max_unwrapped_width: f32,
}

pub enum EditorContextAction {
    None,
    Undo,
    Redo,
    Cut,
    Copy,
    Paste,
    Delete,
    SelectAll,
    SearchWeb,
    TimeDate,
    ZoomIn,
    ZoomOut,
}

pub struct EditorOutput {
    pub modified: bool,
    pub context_action: EditorContextAction,
    pub copied_text: Option<String>,
}

const PAD_LEFT: f32 = 26.0;
const PAD_RIGHT: f32 = 26.0;
const PAD_TOP: f32 = 18.0;
const PAD_BOTTOM: f32 = 40.0;

pub fn show_editor(
    ui: &mut egui::Ui,
    doc: &mut Document,
    state: &mut EditorState,
    palette: &Palette,
    font_size: f32,
    word_wrap: bool,
    formatting_enabled: bool,
    show_line_numbers: bool,
    tab_width: usize,
    auto_indent: bool,
    matches: &[MatchSpan],
    active_match: Option<usize>,
    block_keyboard: bool,
) -> EditorOutput {
    let mut output = EditorOutput {
        modified: false,
        context_action: EditorContextAction::None,
        copied_text: None,
    };

    let font_id = FontId::new(font_size, FontManager::editor_font_family());
    let line_height = (font_size * 1.58).max(19.0);
    let viewport_size = ui.available_size();
    let gutter_width = if show_line_numbers {
        let digits = doc.buffer.len_lines().max(1).to_string().len().max(2) as f32;
        (digits * font_size * 0.68 + 26.0).max(46.0)
    } else {
        0.0
    };
    let text_left_pad = if show_line_numbers {
        gutter_width + 14.0
    } else {
        PAD_LEFT
    };
    let wrap_width = (viewport_size.x - text_left_pad - PAD_RIGHT - 14.0).max(80.0);

    // Handle keyboard, text, and macOS IME events when the editor has focus (and no dialog blocks input)
    let editor_id = ui.make_persistent_id("mcnotepad_editor_canvas");
    let has_focus = !block_keyboard;

    if has_focus {
        let now = ui.input(|i| i.time);
        let events = ui.input(|i| i.events.clone());
        let page_lines = ((viewport_size.y / line_height).floor() as isize).max(1);

        for event in events {
            match event {
                Event::Text(text) => {
                    if !text.is_empty() && !text.chars().all(|c| c.is_control()) {
                        state.ime_preedit = None;
                        doc.buffer.insert_text(&text);
                        output.modified = true;
                        state.scroll_to_caret = true;
                        state.caret_blink_reset = now;
                    }
                }
                Event::Ime(ime) => match ime {
                    ImeEvent::Preedit { text, .. } => {
                        if text.is_empty() {
                            state.ime_preedit = None;
                        } else {
                            state.ime_preedit = Some(text);
                        }
                        state.scroll_to_caret = true;
                        state.caret_blink_reset = now;
                    }
                    ImeEvent::Commit(text) => {
                        state.ime_preedit = None;
                        if !text.is_empty() {
                            doc.buffer.insert_text(&text);
                            output.modified = true;
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                    }
                    ImeEvent::DeleteSurrounding {
                        before_chars,
                        after_chars,
                    } => {
                        let caret = doc.buffer.caret();
                        let start = caret.saturating_sub(before_chars);
                        let end = (caret + after_chars).min(doc.buffer.len_chars());
                        if start < end {
                            doc.buffer.replace_range(start, end, "");
                            output.modified = true;
                            state.scroll_to_caret = true;
                        }
                    }
                    #[allow(deprecated)]
                    _ => {}
                },
                Event::Paste(text) => {
                    if !text.is_empty() {
                        state.ime_preedit = None;
                        doc.buffer.insert_text(&text);
                        output.modified = true;
                        state.scroll_to_caret = true;
                        state.caret_blink_reset = now;
                    }
                }
                Event::Copy => {
                    let sel = doc.buffer.selected_text();
                    if !sel.is_empty() {
                        output.copied_text = Some(sel);
                    }
                }
                Event::Cut => {
                    let sel = doc.buffer.selected_text();
                    if !sel.is_empty() {
                        output.copied_text = Some(sel);
                        doc.buffer.backspace();
                        output.modified = true;
                        state.scroll_to_caret = true;
                    }
                }
                Event::Key {
                    key,
                    pressed: true,
                    modifiers,
                    ..
                } => {
                    let cmd = modifiers.command || modifiers.mac_cmd;
                    let alt = modifiers.alt;
                    let shift = modifiers.shift;

                    match key {
                        Key::Enter if !cmd && !alt => {
                            state.ime_preedit = None;
                            doc.buffer.insert_newline(auto_indent);
                            output.modified = true;
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::Tab if !cmd && !alt && !modifiers.ctrl => {
                            let spaces = " ".repeat(tab_width.max(1));
                            doc.buffer.insert_text(&spaces);
                            output.modified = true;
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::Backspace if !cmd => {
                            if alt {
                                doc.buffer.backspace_word();
                            } else {
                                doc.buffer.backspace();
                            }
                            output.modified = true;
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::Delete if !cmd => {
                            if alt {
                                doc.buffer.delete_word_forward();
                            } else {
                                doc.buffer.delete_forward();
                            }
                            output.modified = true;
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::ArrowLeft => {
                            if cmd {
                                doc.buffer.move_line_start(shift);
                            } else if alt {
                                doc.buffer.move_word_left(shift);
                            } else {
                                doc.buffer.move_left(shift);
                            }
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::ArrowRight => {
                            if cmd {
                                doc.buffer.move_line_end(shift);
                            } else if alt {
                                doc.buffer.move_word_right(shift);
                            } else {
                                doc.buffer.move_right(shift);
                            }
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::ArrowUp => {
                            if cmd {
                                doc.buffer.move_doc_start(shift);
                            } else {
                                doc.buffer.move_up(shift);
                            }
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::ArrowDown => {
                            if cmd {
                                doc.buffer.move_doc_end(shift);
                            } else {
                                doc.buffer.move_down(shift);
                            }
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::Home => {
                            if cmd {
                                doc.buffer.move_doc_start(shift);
                            } else {
                                doc.buffer.move_line_start(shift);
                            }
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::End => {
                            if cmd {
                                doc.buffer.move_doc_end(shift);
                            } else {
                                doc.buffer.move_line_end(shift);
                            }
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::PageUp => {
                            doc.buffer.move_page(-page_lines, shift);
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        Key::PageDown => {
                            doc.buffer.move_page(page_lines, shift);
                            state.scroll_to_caret = true;
                            state.caret_blink_reset = now;
                        }
                        _ => {}
                    }
                }
                Event::MouseWheel {
                    delta, modifiers, ..
                } if modifiers.command || modifiers.ctrl => {
                    if delta.y > 0.0 {
                        output.context_action = EditorContextAction::ZoomIn;
                    } else if delta.y < 0.0 {
                        output.context_action = EditorContextAction::ZoomOut;
                    }
                }
                _ => {}
            }
        }
    }

    let num_lines = doc.buffer.len_lines();

    // Maintain wrapped line heights cache when word wrap is enabled
    let font_bits = font_size.to_bits();
    let wrap_px = wrap_width.round() as i32;
    let cache_stale = state.cached_doc_id != doc.id
        || state.cached_revision != doc.buffer.revision()
        || state.cached_font_bits != font_bits
        || state.cached_word_wrap != word_wrap
        || (word_wrap && (state.cached_wrap_width_px - wrap_px).abs() > 2);

    if cache_stale {
        state.cached_doc_id = doc.id;
        state.cached_revision = doc.buffer.revision();
        state.cached_font_bits = font_bits;
        state.cached_wrap_width_px = wrap_px;
        state.cached_word_wrap = word_wrap;

        if word_wrap {
            rebuild_wrapped_heights(
                ui,
                doc,
                &font_id,
                line_height,
                wrap_width,
                &mut state.line_y_offsets,
            );
        } else {
            state.line_y_offsets.clear();
            state.max_unwrapped_width = estimate_max_unwrapped_width(doc, font_size);
        }
    }

    let total_text_height = if word_wrap {
        state.line_y_offsets.last().copied().unwrap_or(line_height)
    } else {
        num_lines as f32 * line_height
    };

    let content_height = (total_text_height + PAD_TOP + PAD_BOTTOM).max(viewport_size.y);
    let content_width = if word_wrap {
        viewport_size.x
    } else {
        (state.max_unwrapped_width + PAD_LEFT + PAD_RIGHT + 60.0).max(viewport_size.x)
    };

    // Auto-scroll target Y if caret moved
    let mut scroll_area = ScrollArea::both()
        .id_salt(("mcnotepad_editor_scroll", doc.id))
        .auto_shrink([false, false]);

    if state.scroll_to_caret {
        let caret_pos = doc.buffer.cursor_position();
        let caret_line_0 = caret_pos.line.saturating_sub(1);
        let caret_y = line_top_y(caret_line_0, word_wrap, line_height, &state.line_y_offsets);
        let cur_y = doc.scroll_offset[1];
        let margin = line_height * 2.0;
        if caret_y < cur_y + margin {
            doc.scroll_offset[1] = (caret_y - margin).max(0.0);
        } else if caret_y + line_height > cur_y + viewport_size.y - margin {
            doc.scroll_offset[1] = (caret_y + line_height - viewport_size.y + margin).max(0.0);
        }
        scroll_area = scroll_area.scroll_offset(Vec2::new(
            doc.scroll_offset[0],
            doc.scroll_offset[1],
        ));
        state.scroll_to_caret = false;
    }

    let scroll_out = scroll_area.show_viewport(ui, |ui, viewport| {
        let (canvas_rect, response) =
            ui.allocate_exact_size(Vec2::new(content_width, content_height), Sense::click_and_drag());

        if response.hovered() {
            ui.ctx().set_cursor_icon(CursorIcon::Text);
        }

        let painter = ui.painter_at(canvas_rect.intersect(Rect::from_min_size(
            canvas_rect.min + viewport.min.to_vec2(),
            viewport.size(),
        )));

        // Background
        painter.rect_filled(canvas_rect, 0.0, palette.editor_bg);

        // Optional clean Line Numbers gutter background + hairline divider
        if show_line_numbers {
            let gutter_rect = Rect::from_min_max(
                canvas_rect.min,
                Pos2::new(canvas_rect.min.x + gutter_width, canvas_rect.max.y),
            );
            painter.rect_filled(gutter_rect, 0.0, palette.status_bar_bg);
            painter.line_segment(
                [
                    Pos2::new(gutter_rect.right(), canvas_rect.min.y),
                    Pos2::new(gutter_rect.right(), canvas_rect.max.y),
                ],
                Stroke::new(1.0, palette.subtle_border),
            );
        }

        // Subtle empty-document hint (vanishes immediately once user types)
        if doc.buffer.is_empty() && state.ime_preedit.is_none() {
            painter.text(
                Pos2::new(canvas_rect.min.x + text_left_pad, canvas_rect.min.y + PAD_TOP),
                egui::Align2::LEFT_TOP,
                "Start typing…   ⌘F Find · ⌘B Bold · ⌘, Settings",
                font_id.clone(),
                palette.text_muted.linear_multiply(0.55),
            );
        }

        // Determine visible line range with small overscan
        let vis_top = (viewport.min.y - PAD_TOP - line_height * 2.0).max(0.0);
        let vis_bottom = (viewport.max.y - PAD_TOP + line_height * 2.0).max(0.0);

        let (first_line, last_line) = if word_wrap {
            visible_wrapped_range(&state.line_y_offsets, vis_top, vis_bottom, num_lines)
        } else {
            let f = (vis_top / line_height).floor() as usize;
            let l = ((vis_bottom / line_height).ceil() as usize).min(num_lines);
            (f.min(num_lines), l)
        };

        let sel = doc.buffer.selection();
        let caret_char = doc.buffer.caret();
        let caret_line_0 = doc.buffer.rope().char_to_line(caret_char);

        // Layout only visible lines and keep their galleys for hit-testing!
        let mut visible_galleys: Vec<(usize, Pos2, Arc<Galley>, usize, usize)> =
            Vec::with_capacity(last_line.saturating_sub(first_line) + 1);

        let mut caret_screen_rect: Option<Rect> = None;

        for line_idx in first_line..last_line {
            let y = canvas_rect.min.y
                + PAD_TOP
                + line_top_y(line_idx, word_wrap, line_height, &state.line_y_offsets);
            let line_pos = Pos2::new(canvas_rect.min.x + text_left_pad, y);

            // Subtle active-line highlight for crisp pro readability
            if line_idx == caret_line_0 && sel.is_empty() {
                let row_h = if word_wrap {
                    let next_y = line_top_y(line_idx + 1, true, line_height, &state.line_y_offsets);
                    (next_y - line_top_y(line_idx, true, line_height, &state.line_y_offsets))
                        .max(line_height)
                } else {
                    line_height
                };
                let hl_color = if palette.is_dark {
                    Color32::from_rgba_unmultiplied(255, 255, 255, 8)
                } else {
                    Color32::from_rgba_unmultiplied(0, 80, 180, 7)
                };
                painter.rect_filled(
                    Rect::from_min_size(
                        Pos2::new(canvas_rect.min.x + gutter_width, y - 2.0),
                        Vec2::new(canvas_rect.width() - gutter_width, row_h),
                    ),
                    0.0,
                    hl_color,
                );
            }

            if show_line_numbers {
                let num_color = if line_idx == caret_line_0 {
                    palette.text_primary
                } else {
                    palette.text_muted
                };
                painter.text(
                    Pos2::new(canvas_rect.min.x + gutter_width - 10.0, y + 1.0),
                    egui::Align2::RIGHT_TOP,
                    format!("{}", line_idx + 1),
                    FontId::new((font_size * 0.85).max(10.0), FontManager::editor_font_family()),
                    num_color,
                );
            }

            let line_start_char = doc.buffer.rope().line_to_char(line_idx);
            let line_len = doc.buffer.line_len_without_newline(line_idx);
            let line_end_char = line_start_char + line_len;
            let mut line_text = doc.buffer.line_text_without_newline(line_idx);

            // Splice IME preedit composition text on the caret's line for live Vietnamese/CJK preview
            let mut preedit_local_range: Option<(usize, usize)> = None;
            if line_idx == caret_line_0
                && let Some(preedit) = &state.ime_preedit
            {
                let local_caret = caret_char.saturating_sub(line_start_char).min(line_len);
                let byte_pos = char_to_byte_idx(&line_text, local_caret);
                line_text.insert_str(byte_pos, preedit);
                preedit_local_range = Some((local_caret, local_caret + preedit.chars().count()));
            }

            let mut job = if formatting_enabled {
                build_markdown_layout_job(&line_text, font_size, palette)
            } else {
                LayoutJob::single_section(
                    line_text,
                    egui::TextFormat {
                        font_id: font_id.clone(),
                        color: palette.text_primary,
                        ..Default::default()
                    },
                )
            };
            job.wrap.max_width = if word_wrap { wrap_width } else { f32::INFINITY };

            let galley = ui.fonts_mut(|f| f.layout_job(job));
            if !word_wrap && galley.rect.width() > state.max_unwrapped_width {
                state.max_unwrapped_width = galley.rect.width();
            }

            // 1. Paint Find & Replace match highlights intersecting this line
            if !matches.is_empty() {
                let first_m = matches.partition_point(|m| m.end <= line_start_char);
                for (m_idx, m) in matches.iter().enumerate().skip(first_m) {
                    if m.start >= line_end_char {
                        break;
                    }
                    let hs = m.start.max(line_start_char) - line_start_char;
                    let he = m.end.min(line_end_char) - line_start_char;
                    if hs < he {
                        let color = if active_match == Some(m_idx) {
                            palette.find_active_bg
                        } else {
                            palette.find_match_bg
                        };
                        paint_char_range(&painter, &galley, line_pos, hs, he, color, line_height);
                    }
                }
            }

            // 2. Paint selection highlight intersecting this line
            if !sel.is_empty() && sel.end() > line_start_char && sel.start() <= line_end_char {
                let ss = sel.start().max(line_start_char) - line_start_char;
                let se = sel.end().min(line_end_char) - line_start_char;
                paint_char_range(
                    &painter,
                    &galley,
                    line_pos,
                    ss,
                    se,
                    palette.selection_bg,
                    line_height,
                );
                // If selection spans past this line's newline, highlight a small trailing slab
                if sel.end() > line_end_char {
                    let end_rect = galley.pos_from_cursor(CCursor::new(line_len));
                    let slab = Rect::from_min_size(
                        Pos2::new(line_pos.x + end_rect.min.x, line_pos.y + end_rect.min.y),
                        Vec2::new(font_size * 0.45, end_rect.height().max(line_height)),
                    );
                    painter.rect_filled(slab, 0.0, palette.selection_bg);
                }
            }

            // 3. Paint the text galley
            painter.galley(line_pos, galley.clone(), palette.text_primary);

            // 4. Underline IME preedit if present
            if let Some((ps, pe)) = preedit_local_range {
                let r1 = galley.pos_from_cursor(CCursor::new(ps));
                let r2 = galley.pos_from_cursor(CCursor::new(pe));
                painter.line_segment(
                    [
                        Pos2::new(line_pos.x + r1.min.x, line_pos.y + r1.max.y),
                        Pos2::new(line_pos.x + r2.min.x, line_pos.y + r2.max.y),
                    ],
                    Stroke::new(1.5, palette.accent),
                );
            }

            // 5. Compute & paint blinking caret
            if line_idx == caret_line_0 && has_focus {
                let mut local_caret = caret_char.saturating_sub(line_start_char).min(line_len);
                if let Some((_, pe)) = preedit_local_range {
                    local_caret = pe;
                }
                let cursor_rect = galley.pos_from_cursor(CCursor::new(local_caret));
                let cx = line_pos.x + cursor_rect.min.x;
                let cy = line_pos.y + cursor_rect.min.y;
                let ch = cursor_rect.height().max(line_height * 0.85);
                let rect = Rect::from_min_size(Pos2::new(cx, cy), Vec2::new(1.8, ch));
                caret_screen_rect = Some(rect);

                let now = ui.input(|i| i.time);
                let elapsed = (now - state.caret_blink_reset).max(0.0);
                let visible = ((elapsed / 0.53) as u64) % 2 == 0;
                if visible {
                    painter.rect_filled(rect, 0.0, palette.caret);
                }
                ui.ctx()
                    .request_repaint_after(std::time::Duration::from_millis(530));
            }

            visible_galleys.push((line_idx, line_pos, galley, line_start_char, line_len));
        }

        // Report IME cursor area to macOS so candidate popup appears right under the caret!
        if let Some(rect) = caret_screen_rect {
            ui.ctx().output_mut(|o| {
                o.ime = Some(egui::output::IMEOutput {
                    purpose: egui::IMEPurpose::Normal,
                    rect: canvas_rect,
                    cursor_rect: rect,
                    should_interrupt_composition: false,
                });
            });
        }

        // Handle pointer clicks & drag selection using the laid-out visible galleys
        let doc_len_chars = doc.buffer.len_chars();
        let hit_test = |pos: Pos2| -> usize {
            for (_, line_pos, galley, line_start_char, line_len) in &visible_galleys {
                let bottom = line_pos.y + galley.rect.height().max(line_height);
                if pos.y >= line_pos.y && pos.y <= bottom {
                    let rel = pos - *line_pos;
                    let cc = galley.cursor_from_pos(rel);
                    return line_start_char + cc.index.0.min(*line_len);
                }
            }
            if let Some((_, first_pos, _, first_start, _)) = visible_galleys.first()
                && pos.y < first_pos.y
            {
                return *first_start;
            }
            doc_len_chars
        };

        let pointer_primary_pressed =
            response.is_pointer_button_down_on() && ui.input(|i| i.pointer.primary_pressed());
        if pointer_primary_pressed
            && let Some(pos) = ui.input(|i| i.pointer.interact_pos())
        {
            ui.memory_mut(|m| m.request_focus(editor_id));
            let now = ui.input(|i| i.time);
            let char_idx = hit_test(pos);
            let shift = ui.input(|i| i.modifiers.shift);

            if now - state.last_click_time < 0.35 && pos.distance(state.last_click_pos) < 8.0 {
                state.click_streak = (state.click_streak % 3) + 1;
            } else {
                state.click_streak = 1;
            }
            state.last_click_time = now;
            state.last_click_pos = pos;
            state.caret_blink_reset = now;

            match state.click_streak {
                2 => {
                    doc.buffer.select_word_at(char_idx);
                    state.dragging_selection = false;
                }
                3 => {
                    doc.buffer.select_line_at(char_idx);
                    state.dragging_selection = false;
                }
                _ => {
                    if shift {
                        let anchor = doc.buffer.selection().anchor;
                        doc.buffer.set_selection(anchor, char_idx);
                    } else {
                        doc.buffer.set_caret(char_idx);
                    }
                    state.dragging_selection = true;
                }
            }
        }

        if state.dragging_selection {
            if ui.input(|i| i.pointer.primary_down()) {
                if let Some(pos) = ui.input(|i| i.pointer.interact_pos()) {
                    let char_idx = hit_test(pos);
                    let anchor = doc.buffer.selection().anchor;
                    doc.buffer.set_selection(anchor, char_idx);
                }
            } else {
                state.dragging_selection = false;
            }
        }

        // Right-click context menu (authentic Windows 11 Notepad editor context menu)
        response.context_menu(|ui| {
            ui.set_min_width(190.0);
            let has_sel = !doc.buffer.selection().is_empty();
            if ui
                .add_enabled(doc.buffer.can_undo(), egui::Button::new("Undo"))
                .clicked()
            {
                output.context_action = EditorContextAction::Undo;
                ui.close();
            }
            if ui
                .add_enabled(doc.buffer.can_redo(), egui::Button::new("Redo"))
                .clicked()
            {
                output.context_action = EditorContextAction::Redo;
                ui.close();
            }
            ui.separator();
            if ui.add_enabled(has_sel, egui::Button::new("Cut")).clicked() {
                output.context_action = EditorContextAction::Cut;
                ui.close();
            }
            if ui.add_enabled(has_sel, egui::Button::new("Copy")).clicked() {
                output.context_action = EditorContextAction::Copy;
                ui.close();
            }
            if ui.button("Paste").clicked() {
                output.context_action = EditorContextAction::Paste;
                ui.close();
            }
            if ui
                .add_enabled(has_sel, egui::Button::new("Delete"))
                .clicked()
            {
                output.context_action = EditorContextAction::Delete;
                ui.close();
            }
            ui.separator();
            if ui.button("Select all").clicked() {
                output.context_action = EditorContextAction::SelectAll;
                ui.close();
            }
            if ui
                .add_enabled(has_sel, egui::Button::new("Search the web"))
                .clicked()
            {
                output.context_action = EditorContextAction::SearchWeb;
                ui.close();
            }
            if ui.button("Insert Time/Date (F5)").clicked() {
                output.context_action = EditorContextAction::TimeDate;
                ui.close();
            }
        });
    });

    let off = scroll_out.state.clamped_offset();
    doc.scroll_offset = [off.x, off.y];
    output
}

fn paint_char_range(
    painter: &egui::Painter,
    galley: &Galley,
    origin: Pos2,
    start_char: usize,
    end_char: usize,
    color: Color32,
    line_height: f32,
) {
    if start_char >= end_char {
        return;
    }
    let r_start = galley.pos_from_cursor(CCursor::new(start_char));
    let r_end = galley.pos_from_cursor(CCursor::new(end_char));

    if (r_start.min.y - r_end.min.y).abs() < 2.0 {
        let rect = Rect::from_min_max(
            Pos2::new(origin.x + r_start.min.x, origin.y + r_start.min.y),
            Pos2::new(
                origin.x + r_end.max.x.max(r_start.min.x + 2.0),
                origin.y + r_start.max.y.max(r_start.min.y + line_height),
            ),
        );
        painter.rect_filled(rect, 1.0, color);
    } else {
        // Multi-row wrapped highlight within a single paragraph
        for row in &galley.rows {
            let row_top = origin.y + row.rect().min.y;
            let row_bot = origin.y + row.rect().max.y;
            let sel_top = origin.y + r_start.min.y;
            let sel_bot = origin.y + r_end.max.y;
            if row_bot <= sel_top + 1.0 || row_top >= sel_bot - 1.0 {
                continue;
            }
            let x1 = if (row_top - sel_top).abs() < 2.0 {
                origin.x + r_start.min.x
            } else {
                origin.x + row.rect().min.x
            };
            let x2 = if (row_bot - sel_bot).abs() < 2.0 {
                origin.x + r_end.max.x
            } else {
                origin.x + row.rect().max.x
            };
            if x2 > x1 {
                painter.rect_filled(
                    Rect::from_min_max(Pos2::new(x1, row_top), Pos2::new(x2, row_bot)),
                    1.0,
                    color,
                );
            }
        }
    }
}

fn line_top_y(line_idx: usize, word_wrap: bool, line_height: f32, offsets: &[f32]) -> f32 {
    if word_wrap {
        offsets
            .get(line_idx)
            .copied()
            .unwrap_or(line_idx as f32 * line_height)
    } else {
        line_idx as f32 * line_height
    }
}

fn visible_wrapped_range(
    offsets: &[f32],
    vis_top: f32,
    vis_bottom: f32,
    num_lines: usize,
) -> (usize, usize) {
    if offsets.len() < 2 {
        return (0, num_lines.min(1));
    }
    let first = offsets
        .partition_point(|&y| y <= vis_top)
        .saturating_sub(1)
        .min(num_lines);
    let last = offsets.partition_point(|&y| y < vis_bottom).min(num_lines);
    (first, last.max((first + 1).min(num_lines)))
}

fn rebuild_wrapped_heights(
    ui: &egui::Ui,
    doc: &Document,
    font_id: &FontId,
    line_height: f32,
    wrap_width: f32,
    offsets: &mut Vec<f32>,
) {
    let num_lines = doc.buffer.len_lines();
    offsets.clear();
    offsets.reserve(num_lines + 1);
    let mut y = 0.0f32;
    offsets.push(y);

    // For very large files (> 12,000 lines) estimate fast using char width to stay instant (< 5ms).
    let avg_char_w = (font_id.size * 0.62).max(5.0);
    let exact_layout_limit = 12_000usize;

    if num_lines <= exact_layout_limit {
        ui.fonts_mut(|fonts| {
            for line_idx in 0..num_lines {
                let len = doc.buffer.line_len_without_newline(line_idx);
                let h = if len == 0 || (len as f32 * avg_char_w) < wrap_width * 0.72 {
                    line_height
                } else {
                    let text = doc.buffer.line_text_without_newline(line_idx);
                    let mut job = LayoutJob::single_section(
                        text,
                        egui::TextFormat {
                            font_id: font_id.clone(),
                            ..Default::default()
                        },
                    );
                    job.wrap.max_width = wrap_width;
                    let galley = fonts.layout_job(job);
                    galley.rect.height().max(line_height)
                };
                y += h;
                offsets.push(y);
            }
        });
    } else {
        let chars_per_row = (wrap_width / avg_char_w).floor().max(1.0);
        for line_idx in 0..num_lines {
            let len = doc.buffer.line_len_without_newline(line_idx) as f32;
            let rows = (len / chars_per_row).ceil().max(1.0);
            y += rows * line_height;
            offsets.push(y);
        }
    }
}

fn estimate_max_unwrapped_width(doc: &Document, font_size: f32) -> f32 {
    let sample_limit = doc.buffer.len_lines().min(2000);
    let mut max_chars = 0usize;
    for i in 0..sample_limit {
        let len = doc.buffer.line_len_without_newline(i);
        if len > max_chars {
            max_chars = len;
        }
    }
    max_chars as f32 * font_size * 0.65
}

fn char_to_byte_idx(s: &str, char_idx: usize) -> usize {
    s.char_indices()
        .nth(char_idx)
        .map(|(b, _)| b)
        .unwrap_or(s.len())
}

/// Builds a styled `LayoutJob` for a single line while preserving exact 1-to-1 character positions.
/// Renders `#` headings, `**bold**`, `*italic*`, `` `code` ``, and `- [x]` completed checklist items.
fn build_markdown_layout_job(line: &str, font_size: f32, palette: &Palette) -> LayoutJob {
    let mut job = LayoutJob::default();
    let normal_fmt = egui::TextFormat {
        font_id: FontId::new(font_size, FontManager::editor_font_family()),
        color: palette.text_primary,
        ..Default::default()
    };

    if line.is_empty() {
        return job;
    }

    // Headings (`# `, `## `, `### `)
    let hashes = line.bytes().take_while(|&b| b == b'#').count();
    if (1..=3).contains(&hashes) && line.as_bytes().get(hashes) == Some(&b' ') {
        let marker_fmt = egui::TextFormat {
            font_id: FontId::new(font_size, FontManager::editor_bold_font_family()),
            color: palette.text_muted,
            ..Default::default()
        };
        let heading_fmt = egui::TextFormat {
            font_id: FontId::new(font_size, FontManager::editor_bold_font_family()),
            color: palette.accent,
            ..Default::default()
        };
        job.append(&line[..hashes + 1], 0.0, marker_fmt);
        job.append(&line[hashes + 1..], 0.0, heading_fmt);
        return job;
    }

    // Completed checklist item (`- [x] ` or `- [X] `)
    if line.starts_with("- [x] ") || line.starts_with("- [X] ") {
        let check_fmt = egui::TextFormat {
            font_id: FontId::new(font_size, FontManager::editor_bold_font_family()),
            color: palette.accent,
            ..Default::default()
        };
        let done_fmt = egui::TextFormat {
            font_id: FontId::new(font_size, FontManager::editor_font_family()),
            color: palette.text_muted,
            strikethrough: Stroke::new(1.0, palette.text_muted),
            ..Default::default()
        };
        job.append(&line[..6], 0.0, check_fmt);
        job.append(&line[6..], 0.0, done_fmt);
        return job;
    }

    // Open checklist item (`- [ ] `)
    let mut i = 0usize;
    if line.starts_with("- [ ] ") {
        let box_fmt = egui::TextFormat {
            font_id: FontId::new(font_size, FontManager::editor_bold_font_family()),
            color: palette.accent,
            ..Default::default()
        };
        job.append(&line[..6], 0.0, box_fmt);
        i = 6;
    }

    let bytes = line.as_bytes();
    let bold_fmt = egui::TextFormat {
        font_id: FontId::new(font_size, FontManager::editor_bold_font_family()),
        color: palette.text_primary,
        ..Default::default()
    };
    let italic_fmt = egui::TextFormat {
        font_id: FontId::new(font_size, FontManager::editor_italic_font_family()),
        color: palette.text_secondary,
        ..Default::default()
    };
    let code_fmt = egui::TextFormat {
        font_id: FontId::new(font_size, FontManager::editor_font_family()),
        color: palette.accent,
        background: if palette.is_dark {
            Color32::from_rgba_unmultiplied(255, 255, 255, 18)
        } else {
            Color32::from_rgba_unmultiplied(0, 0, 0, 14)
        },
        ..Default::default()
    };
    let syntax_fmt = egui::TextFormat {
        font_id: FontId::new(font_size, FontManager::editor_font_family()),
        color: palette.text_muted.linear_multiply(0.55),
        ..Default::default()
    };
    let link_fmt = egui::TextFormat {
        font_id: FontId::new(font_size, FontManager::editor_font_family()),
        color: palette.accent,
        underline: Stroke::new(1.0, palette.accent),
        ..Default::default()
    };

    let mut plain_start = i;
    while i < bytes.len() {
        // Markdown Link `[label](url)`
        if bytes[i] == b'[' {
            if let Some(mid) = line[i + 1..].find("](") {
                let label_end = i + 1 + mid;
                if let Some(close_rel) = line[label_end + 2..].find(')') {
                    let url_end = label_end + 2 + close_rel;
                    if plain_start < i {
                        job.append(&line[plain_start..i], 0.0, normal_fmt.clone());
                    }
                    job.append("[", 0.0, syntax_fmt.clone());
                    job.append(&line[i + 1..label_end], 0.0, link_fmt.clone());
                    job.append(&line[label_end..=url_end], 0.0, syntax_fmt.clone());
                    i = url_end + 1;
                    plain_start = i;
                    continue;
                }
            }
        }
        // Bold `**...**`
        if i + 1 < bytes.len() && bytes[i] == b'*' && bytes[i + 1] == b'*' {
            if let Some(rel_end) = line[i + 2..].find("**") {
                let end = i + 2 + rel_end;
                if end > i + 2 {
                    if plain_start < i {
                        job.append(&line[plain_start..i], 0.0, normal_fmt.clone());
                    }
                    job.append("**", 0.0, syntax_fmt.clone());
                    job.append(&line[i + 2..end], 0.0, bold_fmt.clone());
                    job.append("**", 0.0, syntax_fmt.clone());
                    i = end + 2;
                    plain_start = i;
                    continue;
                }
            }
        }
        // Inline code `` `...` ``
        if bytes[i] == b'`' {
            if let Some(rel_end) = line[i + 1..].find('`') {
                let end = i + 1 + rel_end;
                if end > i + 1 {
                    if plain_start < i {
                        job.append(&line[plain_start..i], 0.0, normal_fmt.clone());
                    }
                    job.append(&line[i..=end], 0.0, code_fmt.clone());
                    i = end + 1;
                    plain_start = i;
                    continue;
                }
            }
        }
        // Italic `*...*`
        if bytes[i] == b'*' {
            if let Some(rel_end) = line[i + 1..].find('*') {
                let end = i + 1 + rel_end;
                if end > i + 1 && bytes[i + 1] != b' ' {
                    if plain_start < i {
                        job.append(&line[plain_start..i], 0.0, normal_fmt.clone());
                    }
                    job.append("*", 0.0, syntax_fmt.clone());
                    job.append(&line[i + 1..end], 0.0, italic_fmt.clone());
                    job.append("*", 0.0, syntax_fmt.clone());
                    i = end + 1;
                    plain_start = i;
                    continue;
                }
            }
        }
        // Advance to next UTF-8 char boundary
        let ch_len = line[i..].chars().next().map(|c| c.len_utf8()).unwrap_or(1);
        i += ch_len;
    }

    if plain_start < line.len() {
        job.append(&line[plain_start..], 0.0, normal_fmt);
    }

    job
}
