use mcnotepad_core::{
    FormatAction, LineEnding, SearchOptions, TextBuffer, TextEncoding, apply_format, decode_bytes,
    encode_text, find_all, replace_all,
};
use serde::Serialize;
use std::ffi::{CStr, CString};
use std::os::raw::c_char;
use std::slice;

#[repr(C)]
pub struct McByteBuffer {
    pub ptr: *mut u8,
    pub len: usize,
    pub cap: usize,
}

#[repr(C)]
pub struct McDecodedResult {
    pub text: *mut c_char,
    pub encoding: i32,
    pub line_ending: i32,
}

fn enc_to_i32(e: TextEncoding) -> i32 {
    match e {
        TextEncoding::Utf8 => 0,
        TextEncoding::Utf8Bom => 1,
        TextEncoding::Utf16Le => 2,
        TextEncoding::Utf16Be => 3,
        TextEncoding::Ansi => 4,
    }
}

fn i32_to_enc(v: i32) -> TextEncoding {
    match v {
        1 => TextEncoding::Utf8Bom,
        2 => TextEncoding::Utf16Le,
        3 => TextEncoding::Utf16Be,
        4 => TextEncoding::Ansi,
        _ => TextEncoding::Utf8,
    }
}

fn eol_to_i32(e: LineEnding) -> i32 {
    match e {
        LineEnding::Lf => 0,
        LineEnding::Crlf => 1,
        LineEnding::Cr => 2,
    }
}

fn i32_to_eol(v: i32) -> LineEnding {
    match v {
        1 => LineEnding::Crlf,
        2 => LineEnding::Cr,
        _ => LineEnding::Lf,
    }
}

fn to_c_string(s: String) -> *mut c_char {
    let cleaned = s.replace('\0', "");
    CString::new(cleaned)
        .map(CString::into_raw)
        .unwrap_or(std::ptr::null_mut())
}

unsafe fn from_c_str<'a>(ptr: *const c_char) -> &'a str {
    if ptr.is_null() {
        return "";
    }
    unsafe { CStr::from_ptr(ptr).to_str().unwrap_or("") }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn mc_decode_bytes(data: *const u8, len: usize) -> McDecodedResult {
    let bytes = if data.is_null() || len == 0 {
        &[]
    } else {
        unsafe { slice::from_raw_parts(data, len) }
    };
    let decoded = decode_bytes(bytes);
    McDecodedResult {
        text: to_c_string(decoded.text),
        encoding: enc_to_i32(decoded.encoding),
        line_ending: eol_to_i32(decoded.line_ending),
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn mc_free_decoded(res: McDecodedResult) {
    if !res.text.is_null() {
        unsafe {
            let _ = CString::from_raw(res.text);
        }
    }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn mc_encode_text(
    utf8_text: *const c_char,
    encoding: i32,
    line_ending: i32,
) -> McByteBuffer {
    let text = unsafe { from_c_str(utf8_text) };
    let mut vec = encode_text(text, i32_to_enc(encoding), i32_to_eol(line_ending));
    let ptr = vec.as_mut_ptr();
    let len = vec.len();
    let cap = vec.capacity();
    std::mem::forget(vec);
    McByteBuffer { ptr, len, cap }
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn mc_free_bytes(buf: McByteBuffer) {
    if !buf.ptr.is_null() && buf.cap > 0 {
        unsafe {
            let _ = Vec::from_raw_parts(buf.ptr, buf.len, buf.cap);
        }
    }
}

#[derive(Serialize)]
struct FormatOut {
    text: String,
    sel_start: usize,
    sel_end: usize,
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn mc_apply_format(
    utf8_text: *const c_char,
    sel_start_utf16: usize,
    sel_end_utf16: usize,
    action: i32,
) -> *mut c_char {
    let text = unsafe { from_c_str(utf8_text) };
    let mut buf = TextBuffer::from_str(text);
    let max_u16 = buf.rope().len_utf16_cu();
    let s_char = buf.rope().utf16_cu_to_char(sel_start_utf16.min(max_u16));
    let e_char = buf.rope().utf16_cu_to_char(sel_end_utf16.min(max_u16));
    buf.set_selection(s_char, e_char);

    let act = match action {
        0 => FormatAction::Bold,
        1 => FormatAction::Italic,
        2 => FormatAction::InlineCode,
        3 => FormatAction::Heading(1),
        4 => FormatAction::Heading(2),
        5 => FormatAction::Heading(3),
        6 => FormatAction::Heading(0),
        7 => FormatAction::BulletList,
        8 => FormatAction::NumberedList,
        9 => FormatAction::Checklist,
        _ => FormatAction::ClearFormatting,
    };
    apply_format(&mut buf, act);

    let sel = buf.selection();
    let out = FormatOut {
        text: buf.to_string_full(),
        sel_start: buf.rope().char_to_utf16_cu(sel.start()),
        sel_end: buf.rope().char_to_utf16_cu(sel.end()),
    };
    to_c_string(serde_json::to_string(&out).unwrap_or_default())
}

#[derive(Serialize)]
struct FindOut {
    matches: Vec<[usize; 2]>,
    error: Option<String>,
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn mc_find_all(
    utf8_text: *const c_char,
    query: *const c_char,
    case_sensitive: i32,
    whole_word: i32,
    use_regex: i32,
) -> *mut c_char {
    let text = unsafe { from_c_str(utf8_text) };
    let q = unsafe { from_c_str(query) };
    let buf = TextBuffer::from_str(text);
    let opts = SearchOptions {
        case_sensitive: case_sensitive != 0,
        whole_word: whole_word != 0,
        use_regex: use_regex != 0,
        wrap_around: true,
    };
    let res = find_all(&buf, q, &opts);
    let matches = res
        .matches
        .into_iter()
        .map(|m| {
            let s = buf.rope().char_to_utf16_cu(m.start);
            let e = buf.rope().char_to_utf16_cu(m.end);
            [s, e.saturating_sub(s)]
        })
        .collect();
    let out = FindOut {
        matches,
        error: res.error,
    };
    to_c_string(serde_json::to_string(&out).unwrap_or_default())
}

#[derive(Serialize)]
struct ReplaceOut {
    text: String,
    count: usize,
    error: Option<String>,
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn mc_replace_all(
    utf8_text: *const c_char,
    query: *const c_char,
    replacement: *const c_char,
    case_sensitive: i32,
    whole_word: i32,
    use_regex: i32,
) -> *mut c_char {
    let text = unsafe { from_c_str(utf8_text) };
    let q = unsafe { from_c_str(query) };
    let rep = unsafe { from_c_str(replacement) };
    let mut buf = TextBuffer::from_str(text);
    let opts = SearchOptions {
        case_sensitive: case_sensitive != 0,
        whole_word: whole_word != 0,
        use_regex: use_regex != 0,
        wrap_around: true,
    };
    let out = match replace_all(&mut buf, q, rep, &opts) {
        Ok(count) => ReplaceOut {
            text: buf.to_string_full(),
            count,
            error: None,
        },
        Err(err) => ReplaceOut {
            text: text.to_owned(),
            count: 0,
            error: Some(err),
        },
    };
    to_c_string(serde_json::to_string(&out).unwrap_or_default())
}

#[unsafe(no_mangle)]
pub unsafe extern "C" fn mc_free_string(s: *mut c_char) {
    if !s.is_null() {
        unsafe {
            let _ = CString::from_raw(s);
        }
    }
}
