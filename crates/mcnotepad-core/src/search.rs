use crate::buffer::TextBuffer;
use regex::RegexBuilder;

#[derive(Debug, Clone, PartialEq, Eq, Default)]
pub struct SearchOptions {
    pub case_sensitive: bool,
    pub whole_word: bool,
    pub use_regex: bool,
    pub wrap_around: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct MatchSpan {
    /// Start char index in the rope.
    pub start: usize,
    /// Exclusive end char index in the rope.
    pub end: usize,
}

#[derive(Debug, Clone, Default)]
pub struct SearchResult {
    pub matches: Vec<MatchSpan>,
    pub error: Option<String>,
}

/// Finds all matches of `query` in `buffer`.
pub fn find_all(buffer: &TextBuffer, query: &str, opts: &SearchOptions) -> SearchResult {
    if query.is_empty() {
        return SearchResult::default();
    }

    let pattern = if opts.use_regex {
        if opts.whole_word {
            format!(r"\b(?:{})\b", query)
        } else {
            query.to_owned()
        }
    } else {
        let escaped = regex::escape(query);
        if opts.whole_word {
            format!(r"\b{}\b", escaped)
        } else {
            escaped
        }
    };

    let regex = match RegexBuilder::new(&pattern)
        .case_insensitive(!opts.case_sensitive)
        .multi_line(true)
        .build()
    {
        Ok(r) => r,
        Err(err) => {
            return SearchResult {
                matches: Vec::new(),
                error: Some(err.to_string()),
            };
        }
    };

    let full = buffer.to_string_full();
    let rope = buffer.rope();
    let mut matches = Vec::new();

    for m in regex.find_iter(&full) {
        if m.start() == m.end() {
            continue;
        }
        let start_char = rope.byte_to_char(m.start());
        let end_char = rope.byte_to_char(m.end());
        matches.push(MatchSpan {
            start: start_char,
            end: end_char,
        });
    }

    SearchResult {
        matches,
        error: None,
    }
}

/// Finds the next match index after `from_char`.
pub fn next_match_index(
    matches: &[MatchSpan],
    from_char: usize,
    wrap_around: bool,
) -> Option<usize> {
    if matches.is_empty() {
        return None;
    }
    if let Some(pos) = matches.iter().position(|m| m.start >= from_char) {
        Some(pos)
    } else if wrap_around {
        Some(0)
    } else {
        None
    }
}

/// Finds the previous match index strictly before `from_char`.
pub fn prev_match_index(
    matches: &[MatchSpan],
    from_char: usize,
    wrap_around: bool,
) -> Option<usize> {
    if matches.is_empty() {
        return None;
    }
    if let Some(pos) = matches.iter().rposition(|m| m.start < from_char) {
        Some(pos)
    } else if wrap_around {
        Some(matches.len() - 1)
    } else {
        None
    }
}

/// Replaces all occurrences in `buffer` in a single undoable edit. Returns count replaced.
pub fn replace_all(
    buffer: &mut TextBuffer,
    query: &str,
    replacement: &str,
    opts: &SearchOptions,
) -> Result<usize, String> {
    if query.is_empty() {
        return Ok(0);
    }

    let pattern = if opts.use_regex {
        if opts.whole_word {
            format!(r"\b(?:{})\b", query)
        } else {
            query.to_owned()
        }
    } else {
        let escaped = regex::escape(query);
        if opts.whole_word {
            format!(r"\b{}\b", escaped)
        } else {
            escaped
        }
    };

    let regex = RegexBuilder::new(&pattern)
        .case_insensitive(!opts.case_sensitive)
        .multi_line(true)
        .build()
        .map_err(|e| e.to_string())?;

    let full = buffer.to_string_full();
    let count = regex.find_iter(&full).filter(|m| m.start() != m.end()).count();
    if count == 0 {
        return Ok(0);
    }

    let replaced = if opts.use_regex {
        regex.replace_all(&full, replacement).into_owned()
    } else {
        regex
            .replace_all(&full, regex::NoExpand(replacement))
            .into_owned()
    };

    buffer.replace_all_text(&replaced);
    Ok(count)
}
