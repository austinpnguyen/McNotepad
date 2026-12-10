#ifndef MCNOTEPAD_FFI_H
#define MCNOTEPAD_FFI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    uint8_t *ptr;
    size_t len;
    size_t cap;
} McByteBuffer;

typedef struct {
    char *text;
    int32_t encoding;    // 0=UTF8, 1=UTF8BOM, 2=UTF16LE, 3=UTF16BE, 4=ANSI
    int32_t line_ending; // 0=LF, 1=CRLF, 2=CR
} McDecodedResult;

McDecodedResult mc_decode_bytes(const uint8_t *data, size_t len);
void mc_free_decoded(McDecodedResult res);

McByteBuffer mc_encode_text(const char *utf8_text, int32_t encoding, int32_t line_ending);
void mc_free_bytes(McByteBuffer buf);

/// Applies a Markdown format action (0=Bold,1=Italic,2=Code,3=H1,4=H2,5=H3,6=Body,7=Bullet,8=Numbered,9=Checklist,10=Clear).
/// Returns JSON `{"text":"...","sel_start":0,"sel_end":0}` (UTF-16 offsets for NSTextView!).
char *mc_apply_format(const char *utf8_text, size_t sel_start_utf16, size_t sel_end_utf16, int32_t action);

/// Finds all matches and returns JSON `{"matches":[[start_utf16,len_utf16],...],"error":null}`.
char *mc_find_all(const char *utf8_text, const char *query, int32_t case_sensitive, int32_t whole_word, int32_t use_regex);

/// Replaces all matches and returns JSON `{"text":"...","count":0,"error":null}`.
char *mc_replace_all(const char *utf8_text, const char *query, const char *replacement, int32_t case_sensitive, int32_t whole_word, int32_t use_regex);

void mc_free_string(char *s);

#ifdef __cplusplus
}
#endif

#endif
