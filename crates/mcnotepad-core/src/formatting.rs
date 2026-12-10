use crate::buffer::TextBuffer;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum FormatAction {
    Bold,
    Italic,
    InlineCode,
    Heading(u8), // 1, 2, 3, or 0 for Body
    BulletList,
    NumberedList,
    Checklist,
    Link,
    ClearFormatting,
}

/// Applies a Windows 11 Notepad-style Markdown formatting action to `buffer`.
pub fn apply_format(buffer: &mut TextBuffer, action: FormatAction) {
    match action {
        FormatAction::Bold => toggle_inline_wrap(buffer, "**"),
        FormatAction::Italic => toggle_inline_wrap(buffer, "*"),
        FormatAction::InlineCode => toggle_inline_wrap(buffer, "`"),
        FormatAction::Heading(level) => apply_heading(buffer, level),
        FormatAction::BulletList => toggle_line_prefix(buffer, "- "),
        FormatAction::NumberedList => apply_numbered_list(buffer),
        FormatAction::Checklist => toggle_checklist(buffer),
        FormatAction::Link => insert_link(buffer),
        FormatAction::ClearFormatting => clear_formatting(buffer),
    }
}

fn toggle_inline_wrap(buffer: &mut TextBuffer, marker: &str) {
    let sel = buffer.selection();
    let m_chars = marker.chars().count();

    if sel.is_empty() {
        let pos = sel.start();
        let placeholder = match marker {
            "**" => "bold text",
            "*" => "italic text",
            "`" => "code",
            _ => "text",
        };
        let wrapped = format!("{}{}{}", marker, placeholder, marker);
        buffer.replace_range(pos, pos, &wrapped);
        buffer.set_selection(pos + m_chars, pos + m_chars + placeholder.chars().count());
        return;
    }

    let start = sel.start();
    let end = sel.end();
    let selected = buffer.selected_text();

    // Case 1: selection itself includes markers -> unwrap
    if selected.starts_with(marker)
        && selected.ends_with(marker)
        && selected.chars().count() >= m_chars * 2
    {
        let inner = &selected[marker.len()..selected.len() - marker.len()];
        let inner_chars = inner.chars().count();
        buffer.replace_range(start, end, inner);
        buffer.set_selection(start, start + inner_chars);
        return;
    }

    // Case 2: markers immediately surround selection -> unwrap
    if start >= m_chars && end + m_chars <= buffer.len_chars() {
        let before = buffer.rope().slice(start - m_chars..start).to_string();
        let after = buffer.rope().slice(end..end + m_chars).to_string();
        if before == marker && after == marker {
            let sel_chars = end - start;
            buffer.replace_range(start - m_chars, end + m_chars, &selected);
            buffer.set_selection(start - m_chars, start - m_chars + sel_chars);
            return;
        }
    }

    // Case 3: wrap selection
    let wrapped = format!("{}{}{}", marker, selected, marker);
    let sel_chars = selected.chars().count();
    buffer.replace_range(start, end, &wrapped);
    buffer.set_selection(start + m_chars, start + m_chars + sel_chars);
}

fn selected_line_bounds(buffer: &TextBuffer) -> (usize, usize, usize, usize) {
    let sel = buffer.selection();
    let start_line = buffer.rope().char_to_line(sel.start());
    let end_char = if sel.is_empty() {
        sel.end()
    } else {
        sel.end().saturating_sub(1).max(sel.start())
    };
    let end_line = buffer.rope().char_to_line(end_char);

    let range_start = buffer.rope().line_to_char(start_line);
    let range_end = if end_line + 1 < buffer.len_lines() {
        buffer.rope().line_to_char(end_line + 1).saturating_sub(1)
    } else {
        buffer.len_chars()
    };
    (start_line, end_line, range_start, range_end)
}

fn apply_heading(buffer: &mut TextBuffer, level: u8) {
    let (_, _, range_start, range_end) = selected_line_bounds(buffer);
    let block = buffer.rope().slice(range_start..range_end).to_string();
    let prefix = if level == 0 {
        String::new()
    } else {
        format!("{} ", "#".repeat(level.min(6) as usize))
    };

    let updated: Vec<String> = block
        .split('\n')
        .map(|line| {
            let stripped = strip_heading_prefix(line);
            format!("{}{}", prefix, stripped)
        })
        .collect();
    let result = updated.join("\n");
    let res_chars = result.chars().count();
    buffer.replace_range(range_start, range_end, &result);
    buffer.set_caret(range_start + res_chars);
}

fn strip_heading_prefix(line: &str) -> &str {
    let trimmed = line.trim_start_matches('#');
    if trimmed.len() < line.len() && trimmed.starts_with(' ') {
        &trimmed[1..]
    } else {
        line
    }
}

fn toggle_line_prefix(buffer: &mut TextBuffer, prefix: &str) {
    let (_, _, range_start, range_end) = selected_line_bounds(buffer);
    let block = buffer.rope().slice(range_start..range_end).to_string();
    let lines: Vec<&str> = block.split('\n').collect();
    let all_have = lines.iter().all(|l| l.starts_with(prefix));

    let updated: Vec<String> = lines
        .iter()
        .map(|l| {
            if all_have {
                l.strip_prefix(prefix).unwrap_or(l).to_owned()
            } else {
                format!("{}{}", prefix, l)
            }
        })
        .collect();
    let result = updated.join("\n");
    let res_chars = result.chars().count();
    buffer.replace_range(range_start, range_end, &result);
    buffer.set_selection(range_start, range_start + res_chars);
}

fn apply_numbered_list(buffer: &mut TextBuffer) {
    let (_, _, range_start, range_end) = selected_line_bounds(buffer);
    let block = buffer.rope().slice(range_start..range_end).to_string();
    let updated: Vec<String> = block
        .split('\n')
        .enumerate()
        .map(|(i, l)| format!("{}. {}", i + 1, l))
        .collect();
    let result = updated.join("\n");
    let res_chars = result.chars().count();
    buffer.replace_range(range_start, range_end, &result);
    buffer.set_selection(range_start, range_start + res_chars);
}

fn toggle_checklist(buffer: &mut TextBuffer) {
    let (_, _, range_start, range_end) = selected_line_bounds(buffer);
    let block = buffer.rope().slice(range_start..range_end).to_string();
    let updated: Vec<String> = block
        .split('\n')
        .map(|l| {
            if let Some(rest) = l.strip_prefix("- [ ] ") {
                format!("- [x] {}", rest)
            } else if let Some(rest) = l.strip_prefix("- [x] ").or_else(|| l.strip_prefix("- [X] "))
            {
                rest.to_owned()
            } else {
                format!("- [ ] {}", l)
            }
        })
        .collect();
    let result = updated.join("\n");
    let res_chars = result.chars().count();
    buffer.replace_range(range_start, range_end, &result);
    buffer.set_caret(range_start + res_chars);
}

fn insert_link(buffer: &mut TextBuffer) {
    let sel = buffer.selection();
    let start = sel.start();
    let end = sel.end();
    let label = if sel.is_empty() {
        "link text".to_owned()
    } else {
        buffer.selected_text()
    };
    let snippet = format!("[{}](https://)", label);
    let url_start = start + 1 + label.chars().count() + 2;
    let url_end = url_start + "https://".len();
    buffer.replace_range(start, end, &snippet);
    buffer.set_selection(url_start, url_end);
}

fn clear_formatting(buffer: &mut TextBuffer) {
    let sel = buffer.selection();
    let (start, end) = if sel.is_empty() {
        let (_, _, rs, re) = selected_line_bounds(buffer);
        (rs, re)
    } else {
        (sel.start(), sel.end())
    };
    let raw = buffer.rope().slice(start..end).to_string();

    // First strip single-line AND multi-line Markdown links `[label\n...](url)` -> `label\n...`
    let unlinked = strip_markdown_links(&raw);

    let cleaned: Vec<String> = unlinked
        .split('\n')
        .map(|line| {
            let mut s = strip_heading_prefix(line).to_owned();
            for prefix in ["- [ ] ", "- [x] ", "- [X] ", "- ", "* ", "> "] {
                if let Some(rest) = s.strip_prefix(prefix) {
                    s = rest.to_owned();
                    break;
                }
            }
            // Strip numbered list prefix like "1. " or "12. "
            let digits = s.bytes().take_while(|b| b.is_ascii_digit()).count();
            if digits > 0 && s[digits..].starts_with(". ") {
                s = s[digits + 2..].to_owned();
            }
            s = s
                .replace("**", "")
                .replace("__", "")
                .replace("~~", "")
                .replace('`', "")
                .replace('*', "");
            s
        })
        .collect();
    let result = cleaned.join("\n");
    if result != raw {
        let res_chars = result.chars().count();
        buffer.replace_range(start, end, &result);
        buffer.set_selection(start, start + res_chars);
    }
}

fn strip_markdown_links(input: &str) -> String {
    let mut out = String::with_capacity(input.len());
    let mut rest = input;
    while let Some(open_b) = rest.find('[') {
        out.push_str(&rest[..open_b]);
        let after_open = &rest[open_b + 1..];
        if let Some(mid) = after_open.find("](") {
            let label = &after_open[..mid];
            let after_mid = &after_open[mid + 2..];
            if let Some(close_p) = after_mid.find(')') {
                out.push_str(label);
                rest = &after_mid[close_p + 1..];
                continue;
            }
        }
        out.push('[');
        rest = after_open;
    }
    out.push_str(rest);
    out
}
