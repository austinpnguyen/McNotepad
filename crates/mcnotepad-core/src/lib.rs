pub mod buffer;
pub mod document;
pub mod encoding;
pub mod search;
pub mod session;
pub mod settings;

pub use buffer::{CursorPosition, Selection, TextBuffer};
pub use document::{Document, current_timestamp_string};
pub use encoding::{DecodedText, LineEnding, TextEncoding, decode_bytes, encode_text};
pub use search::{MatchSpan, SearchOptions, SearchResult, find_all, next_match_index, prev_match_index, replace_all};
pub use session::{SavedTab, SessionState};
pub use settings::{AppSettings, FontStyle, OpenFileBehavior, StartupBehavior, ThemeMode};

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn encoding_roundtrip_all_formats() {
        let sample = "Xin chào VXNQR!\nLine 2\nLine 3";
        for enc in [
            TextEncoding::Utf8,
            TextEncoding::Utf8Bom,
            TextEncoding::Utf16Le,
            TextEncoding::Utf16Be,
        ] {
            for eol in LineEnding::ALL {
                let bytes = encode_text(sample, enc, eol);
                let decoded = decode_bytes(&bytes);
                assert_eq!(decoded.text, sample);
                assert_eq!(decoded.encoding, enc);
                assert_eq!(decoded.line_ending, eol);
            }
        }
    }

    #[test]
    fn buffer_undo_redo_and_cursor_positions() {
        let mut buf = TextBuffer::default();
        buf.insert_text("Hello");
        buf.insert_newline(false);
        buf.insert_text("World");
        assert_eq!(buf.to_string_full(), "Hello\nWorld");
        assert_eq!(buf.cursor_position(), CursorPosition { line: 2, col: 6 });
        assert_eq!(buf.char_count_excluding_newlines(), 10);
        assert_eq!(buf.word_count(), 2);

        assert!(buf.undo());
        assert_eq!(buf.to_string_full(), "Hello\n");
        assert!(buf.undo());
        assert_eq!(buf.to_string_full(), "Hello");
        assert!(buf.redo());
        assert_eq!(buf.to_string_full(), "Hello\n");
        assert!(buf.redo());
        assert_eq!(buf.to_string_full(), "Hello\nWorld");
    }

    #[test]
    fn search_and_replace_all_works() {
        let mut buf = TextBuffer::from_str("foo Foo FOO foobar");
        let opts = SearchOptions {
            case_sensitive: false,
            whole_word: true,
            use_regex: false,
            wrap_around: true,
        };
        let res = find_all(&buf, "foo", &opts);
        assert_eq!(res.matches.len(), 3);
        assert_eq!(next_match_index(&res.matches, 5, true), Some(2));
        assert_eq!(next_match_index(&res.matches, 12, true), Some(0));
        assert_eq!(prev_match_index(&res.matches, 0, true), Some(2));

        let replaced = replace_all(&mut buf, "foo", "bar", &opts).unwrap();
        assert_eq!(replaced, 3);
        assert_eq!(buf.to_string_full(), "bar bar bar foobar");

        assert!(buf.undo());
        assert_eq!(buf.to_string_full(), "foo Foo FOO foobar");
    }

    #[test]
    fn dot_log_appends_timestamp_on_open() {
        let tmp = std::env::temp_dir().join("mcnotepad_dot_log_test.txt");
        std::fs::write(&tmp, ".LOG\nFirst entry").unwrap();
        let doc = Document::from_file(1, tmp.clone()).unwrap();
        let _ = std::fs::remove_file(&tmp);
        assert!(doc.is_dirty());
        assert!(doc.buffer.to_string_full().starts_with(".LOG\nFirst entry\n"));
        assert!(doc.buffer.len_lines() >= 3);
    }
}
