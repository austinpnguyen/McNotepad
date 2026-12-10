use encoding_rs::{UTF_8, UTF_16BE, UTF_16LE, WINDOWS_1252};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize, Default)]
pub enum TextEncoding {
    #[default]
    Utf8,
    Utf8Bom,
    Utf16Le,
    Utf16Be,
    Ansi,
}

impl TextEncoding {
    pub const ALL: [TextEncoding; 5] = [
        TextEncoding::Utf8,
        TextEncoding::Utf8Bom,
        TextEncoding::Utf16Le,
        TextEncoding::Utf16Be,
        TextEncoding::Ansi,
    ];

    pub fn display_name(self) -> &'static str {
        match self {
            TextEncoding::Utf8 => "UTF-8",
            TextEncoding::Utf8Bom => "UTF-8 with BOM",
            TextEncoding::Utf16Le => "UTF-16 LE",
            TextEncoding::Utf16Be => "UTF-16 BE",
            TextEncoding::Ansi => "ANSI (Windows-1252)",
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub enum LineEnding {
    Lf,
    Crlf,
    Cr,
}

impl Default for LineEnding {
    fn default() -> Self {
        #[cfg(target_os = "windows")]
        {
            LineEnding::Crlf
        }
        #[cfg(not(target_os = "windows"))]
        {
            LineEnding::Lf
        }
    }
}

impl LineEnding {
    pub const ALL: [LineEnding; 3] = [LineEnding::Lf, LineEnding::Crlf, LineEnding::Cr];

    pub fn display_name(self) -> &'static str {
        match self {
            LineEnding::Crlf => "Windows (CRLF)",
            LineEnding::Lf => "Unix (LF)",
            LineEnding::Cr => "Macintosh (CR)",
        }
    }

    pub fn short_name(self) -> &'static str {
        match self {
            LineEnding::Crlf => "CRLF",
            LineEnding::Lf => "LF",
            LineEnding::Cr => "CR",
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            LineEnding::Crlf => "\r\n",
            LineEnding::Lf => "\n",
            LineEnding::Cr => "\r",
        }
    }
}

#[derive(Debug, Clone)]
pub struct DecodedText {
    /// Internally normalized to `\n` so rope line indexing is consistent and fast.
    pub text: String,
    pub encoding: TextEncoding,
    pub line_ending: LineEnding,
}

/// Decodes raw file bytes into UTF-8 normalized text (`\n`), detecting encoding and line endings.
pub fn decode_bytes(bytes: &[u8]) -> DecodedText {
    let (raw_text, encoding) = if bytes.starts_with(&[0xEF, 0xBB, 0xBF]) {
        let (cow, _, _) = UTF_8.decode(&bytes[3..]);
        (cow.into_owned(), TextEncoding::Utf8Bom)
    } else if bytes.starts_with(&[0xFF, 0xFE]) {
        let (cow, _, _) = UTF_16LE.decode(&bytes[2..]);
        (cow.into_owned(), TextEncoding::Utf16Le)
    } else if bytes.starts_with(&[0xFE, 0xFF]) {
        let (cow, _, _) = UTF_16BE.decode(&bytes[2..]);
        (cow.into_owned(), TextEncoding::Utf16Be)
    } else if looks_like_utf16_le(bytes) {
        let (cow, _, _) = UTF_16LE.decode(bytes);
        (cow.into_owned(), TextEncoding::Utf16Le)
    } else if looks_like_utf16_be(bytes) {
        let (cow, _, _) = UTF_16BE.decode(bytes);
        (cow.into_owned(), TextEncoding::Utf16Be)
    } else if let Ok(valid_utf8) = std::str::from_utf8(bytes) {
        (valid_utf8.to_owned(), TextEncoding::Utf8)
    } else {
        let (cow, _, _) = WINDOWS_1252.decode(bytes);
        (cow.into_owned(), TextEncoding::Ansi)
    };

    let line_ending = detect_line_ending(&raw_text);
    let normalized = normalize_line_endings(&raw_text);

    DecodedText {
        text: normalized,
        encoding,
        line_ending,
    }
}

/// Encodes internally normalized `\n` text back to raw bytes with the chosen encoding and line ending.
pub fn encode_text(text: &str, encoding: TextEncoding, line_ending: LineEnding) -> Vec<u8> {
    let with_endings = apply_line_endings(text, line_ending);
    match encoding {
        TextEncoding::Utf8 => with_endings.into_bytes(),
        TextEncoding::Utf8Bom => {
            let mut out = Vec::with_capacity(with_endings.len() + 3);
            out.extend_from_slice(&[0xEF, 0xBB, 0xBF]);
            out.extend_from_slice(with_endings.as_bytes());
            out
        }
        TextEncoding::Utf16Le => {
            let mut out = Vec::with_capacity(with_endings.len() * 2 + 2);
            out.extend_from_slice(&[0xFF, 0xFE]);
            for unit in with_endings.encode_utf16() {
                out.extend_from_slice(&unit.to_le_bytes());
            }
            out
        }
        TextEncoding::Utf16Be => {
            let mut out = Vec::with_capacity(with_endings.len() * 2 + 2);
            out.extend_from_slice(&[0xFE, 0xFF]);
            for unit in with_endings.encode_utf16() {
                out.extend_from_slice(&unit.to_be_bytes());
            }
            out
        }
        TextEncoding::Ansi => {
            let (cow, _, _) = WINDOWS_1252.encode(&with_endings);
            cow.into_owned()
        }
    }
}

pub fn detect_line_ending(text: &str) -> LineEnding {
    let bytes = text.as_bytes();
    let mut crlf = 0usize;
    let mut lf = 0usize;
    let mut cr = 0usize;
    let mut i = 0;
    while i < bytes.len() {
        match bytes[i] {
            b'\r' => {
                if i + 1 < bytes.len() && bytes[i + 1] == b'\n' {
                    crlf += 1;
                    i += 2;
                } else {
                    cr += 1;
                    i += 1;
                }
            }
            b'\n' => {
                lf += 1;
                i += 1;
            }
            _ => i += 1,
        }
    }
    if crlf == 0 && lf == 0 && cr == 0 {
        LineEnding::default()
    } else if crlf >= lf && crlf >= cr {
        LineEnding::Crlf
    } else if lf >= cr {
        LineEnding::Lf
    } else {
        LineEnding::Cr
    }
}

pub fn normalize_line_endings(text: &str) -> String {
    if !text.contains('\r') {
        return text.to_owned();
    }
    let mut out = String::with_capacity(text.len());
    let mut chars = text.chars().peekable();
    while let Some(ch) = chars.next() {
        if ch == '\r' {
            if chars.peek() == Some(&'\n') {
                chars.next();
            }
            out.push('\n');
        } else {
            out.push(ch);
        }
    }
    out
}

pub fn apply_line_endings(normalized: &str, target: LineEnding) -> String {
    match target {
        LineEnding::Lf => normalized.to_owned(),
        LineEnding::Crlf => {
            let mut out = String::with_capacity(normalized.len() + normalized.len() / 16);
            for ch in normalized.chars() {
                if ch == '\n' {
                    out.push_str("\r\n");
                } else {
                    out.push(ch);
                }
            }
            out
        }
        LineEnding::Cr => normalized.replace('\n', "\r"),
    }
}

fn looks_like_utf16_le(bytes: &[u8]) -> bool {
    let sample_len = bytes.len().min(256);
    if sample_len < 4 || sample_len % 2 != 0 {
        return false;
    }
    let mut even_nonzero = 0usize;
    let mut odd_zero = 0usize;
    let pairs = sample_len / 2;
    for i in 0..pairs {
        if bytes[i * 2] != 0 {
            even_nonzero += 1;
        }
        if bytes[i * 2 + 1] == 0 {
            odd_zero += 1;
        }
    }
    odd_zero * 4 >= pairs * 3 && even_nonzero * 4 >= pairs * 3
}

fn looks_like_utf16_be(bytes: &[u8]) -> bool {
    let sample_len = bytes.len().min(256);
    if sample_len < 4 || sample_len % 2 != 0 {
        return false;
    }
    let mut even_zero = 0usize;
    let mut odd_nonzero = 0usize;
    let pairs = sample_len / 2;
    for i in 0..pairs {
        if bytes[i * 2] == 0 {
            even_zero += 1;
        }
        if bytes[i * 2 + 1] != 0 {
            odd_nonzero += 1;
        }
    }
    even_zero * 4 >= pairs * 3 && odd_nonzero * 4 >= pairs * 3
}
