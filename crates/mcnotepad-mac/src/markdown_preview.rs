use crate::fonts::FontManager;
use crate::theme::Palette;
use eframe::egui::{self, Color32, CornerRadius, FontId, RichText, ScrollArea, Stroke, Vec2};
use mcnotepad_core::Document;

/// Renders a clean, interactive Markdown preview of `doc` (tappable checkboxes toggle `- [ ]`/`- [x]`!).
/// Returns `true` if a checkbox was toggled and modified the document.
pub fn show_markdown_preview(
    ui: &mut egui::Ui,
    doc: &mut Document,
    base_size: f32,
    palette: &Palette,
) -> bool {
    let mut modified = false;
    let content = doc.buffer.to_string_full();
    let lines: Vec<String> = content.split('\n').map(ToOwned::to_owned).collect();
    let mut toggle_line: Option<usize> = None;

    ScrollArea::vertical()
        .id_salt(("mcnotepad_md_preview", doc.id))
        .auto_shrink([false, false])
        .show(ui, |ui| {
            egui::Frame::NONE
                .fill(palette.editor_bg)
                .inner_margin(egui::Margin::symmetric(34, 22))
                .show(ui, |ui| {
                    ui.set_max_width(820.0);
                    ui.spacing_mut().item_spacing = Vec2::new(6.0, 8.0);

                    let mut in_code_block = false;
                    let mut code_lines: Vec<String> = Vec::new();

                    for (idx, line) in lines.iter().enumerate() {
                        let trimmed = line.trim();

                        if trimmed.starts_with("```") {
                            if in_code_block {
                                render_code_block(ui, &code_lines.join("\n"), base_size, palette);
                                code_lines.clear();
                                in_code_block = false;
                            } else {
                                in_code_block = true;
                            }
                            continue;
                        }

                        if in_code_block {
                            code_lines.push(line.clone());
                            continue;
                        }

                        if trimmed.is_empty() {
                            ui.add_space(6.0);
                            continue;
                        }

                        if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                            ui.separator();
                            continue;
                        }

                        // Headings
                        if let Some(rest) = line.strip_prefix("# ") {
                            ui.label(
                                RichText::new(strip_inline_md(rest))
                                    .font(FontId::new(
                                        base_size * 1.6,
                                        FontManager::editor_bold_font_family(),
                                    ))
                                    .color(palette.text_primary),
                            );
                            continue;
                        }
                        if let Some(rest) = line.strip_prefix("## ") {
                            ui.add_space(4.0);
                            ui.label(
                                RichText::new(strip_inline_md(rest))
                                    .font(FontId::new(
                                        base_size * 1.32,
                                        FontManager::editor_bold_font_family(),
                                    ))
                                    .color(palette.text_primary),
                            );
                            continue;
                        }
                        if let Some(rest) = line.strip_prefix("### ") {
                            ui.add_space(2.0);
                            ui.label(
                                RichText::new(strip_inline_md(rest))
                                    .font(FontId::new(
                                        base_size * 1.14,
                                        FontManager::editor_bold_font_family(),
                                    ))
                                    .color(palette.accent),
                            );
                            continue;
                        }

                        // Interactive checklist items
                        if let Some(rest) = line.strip_prefix("- [ ] ") {
                            let mut checked = false;
                            ui.horizontal_wrapped(|ui| {
                                if ui.checkbox(&mut checked, "").clicked() {
                                    toggle_line = Some(idx);
                                }
                                render_inline_rich(ui, rest, base_size, palette, false);
                            });
                            continue;
                        }
                        if let Some(rest) = line
                            .strip_prefix("- [x] ")
                            .or_else(|| line.strip_prefix("- [X] "))
                        {
                            let mut checked = true;
                            ui.horizontal_wrapped(|ui| {
                                if ui.checkbox(&mut checked, "").clicked() {
                                    toggle_line = Some(idx);
                                }
                                render_inline_rich(ui, rest, base_size, palette, true);
                            });
                            continue;
                        }

                        // Blockquote
                        if let Some(rest) = line.strip_prefix("> ") {
                            egui::Frame::NONE
                                .fill(palette.status_bar_bg)
                                .stroke(Stroke::new(1.0, palette.subtle_border))
                                .corner_radius(CornerRadius::same(6))
                                .inner_margin(egui::Margin::symmetric(12, 8))
                                .show(ui, |ui| {
                                    render_inline_rich(ui, rest, base_size, palette, false);
                                });
                            continue;
                        }

                        // Bullet list
                        if let Some(rest) = line.strip_prefix("- ").or_else(|| line.strip_prefix("* ")) {
                            ui.horizontal_wrapped(|ui| {
                                ui.label(
                                    RichText::new("•")
                                        .font(FontId::proportional(base_size))
                                        .color(palette.accent),
                                );
                                render_inline_rich(ui, rest, base_size, palette, false);
                            });
                            continue;
                        }

                        // Normal paragraph with inline bold/italic/code/link rendering
                        render_inline_rich(ui, line, base_size, palette, false);
                    }

                    if in_code_block && !code_lines.is_empty() {
                        render_code_block(ui, &code_lines.join("\n"), base_size, palette);
                    }
                });
        });

    // Apply interactive checkbox toggle back to underlying plain-text Rope buffer!
    if let Some(line_idx) = toggle_line {
        let start = doc.buffer.rope().line_to_char(line_idx);
        let len = doc.buffer.line_len_without_newline(line_idx);
        let orig = doc.buffer.line_text_without_newline(line_idx);
        let toggled = if let Some(rest) = orig.strip_prefix("- [ ] ") {
            format!("- [x] {}", rest)
        } else if let Some(rest) = orig
            .strip_prefix("- [x] ")
            .or_else(|| orig.strip_prefix("- [X] "))
        {
            format!("- [ ] {}", rest)
        } else {
            orig
        };
        doc.buffer.replace_range(start, start + len, &toggled);
        modified = true;
    }

    modified
}

fn render_code_block(ui: &mut egui::Ui, code: &str, base_size: f32, palette: &Palette) {
    egui::Frame::NONE
        .fill(palette.status_bar_bg)
        .stroke(Stroke::new(1.0, palette.subtle_border))
        .corner_radius(CornerRadius::same(8))
        .inner_margin(egui::Margin::same(12))
        .show(ui, |ui| {
            ui.set_width(ui.available_width());
            ui.label(
                RichText::new(code)
                    .font(FontId::new(
                        (base_size * 0.92).max(11.0),
                        FontManager::editor_font_family(),
                    ))
                    .color(palette.text_primary),
            );
        });
}

fn render_inline_rich(
    ui: &mut egui::Ui,
    line: &str,
    base_size: f32,
    palette: &Palette,
    strikethrough: bool,
) {
    let mut job = egui::text::LayoutJob::default();
    let normal_color = if strikethrough {
        palette.text_muted
    } else {
        palette.text_primary
    };
    let strike = if strikethrough {
        Stroke::new(1.0, palette.text_muted)
    } else {
        Stroke::NONE
    };

    let normal_fmt = egui::TextFormat {
        font_id: FontId::proportional(base_size),
        color: normal_color,
        strikethrough: strike,
        ..Default::default()
    };
    let bold_fmt = egui::TextFormat {
        font_id: FontId::new(base_size, FontManager::editor_bold_font_family()),
        color: normal_color,
        strikethrough: strike,
        ..Default::default()
    };
    let italic_fmt = egui::TextFormat {
        font_id: FontId::new(base_size, FontManager::editor_italic_font_family()),
        color: palette.text_secondary,
        strikethrough: strike,
        ..Default::default()
    };
    let code_fmt = egui::TextFormat {
        font_id: FontId::new(
            (base_size * 0.92).max(11.0),
            FontManager::editor_font_family(),
        ),
        color: palette.accent,
        background: if palette.is_dark {
            Color32::from_rgba_unmultiplied(255, 255, 255, 20)
        } else {
            Color32::from_rgba_unmultiplied(0, 0, 0, 14)
        },
        ..Default::default()
    };
    let link_fmt = egui::TextFormat {
        font_id: FontId::proportional(base_size),
        color: palette.accent,
        underline: Stroke::new(1.0, palette.accent),
        ..Default::default()
    };

    let bytes = line.as_bytes();
    let mut i = 0;
    let mut plain_start = 0;

    while i < bytes.len() {
        if bytes[i] == b'[' {
            if let Some(mid) = line[i + 1..].find("](") {
                let label_end = i + 1 + mid;
                if let Some(close_rel) = line[label_end + 2..].find(')') {
                    let url_end = label_end + 2 + close_rel;
                    if plain_start < i {
                        job.append(&line[plain_start..i], 0.0, normal_fmt.clone());
                    }
                    job.append(&line[i + 1..label_end], 0.0, link_fmt.clone());
                    i = url_end + 1;
                    plain_start = i;
                    continue;
                }
            }
        }
        if i + 1 < bytes.len() && bytes[i] == b'*' && bytes[i + 1] == b'*' {
            if let Some(rel_end) = line[i + 2..].find("**") {
                let end = i + 2 + rel_end;
                if end > i + 2 {
                    if plain_start < i {
                        job.append(&line[plain_start..i], 0.0, normal_fmt.clone());
                    }
                    job.append(&line[i + 2..end], 0.0, bold_fmt.clone());
                    i = end + 2;
                    plain_start = i;
                    continue;
                }
            }
        }
        if bytes[i] == b'`' {
            if let Some(rel_end) = line[i + 1..].find('`') {
                let end = i + 1 + rel_end;
                if end > i + 1 {
                    if plain_start < i {
                        job.append(&line[plain_start..i], 0.0, normal_fmt.clone());
                    }
                    job.append(&line[i + 1..end], 0.0, code_fmt.clone());
                    i = end + 1;
                    plain_start = i;
                    continue;
                }
            }
        }
        if bytes[i] == b'*' {
            if let Some(rel_end) = line[i + 1..].find('*') {
                let end = i + 1 + rel_end;
                if end > i + 1 && bytes[i + 1] != b' ' {
                    if plain_start < i {
                        job.append(&line[plain_start..i], 0.0, normal_fmt.clone());
                    }
                    job.append(&line[i + 1..end], 0.0, italic_fmt.clone());
                    i = end + 1;
                    plain_start = i;
                    continue;
                }
            }
        }
        let ch_len = line[i..].chars().next().map(|c| c.len_utf8()).unwrap_or(1);
        i += ch_len;
    }

    if plain_start < line.len() {
        job.append(&line[plain_start..], 0.0, normal_fmt);
    }

    ui.label(job);
}

fn strip_inline_md(s: &str) -> String {
    s.replace("**", "").replace("__", "").replace('`', "")
}
