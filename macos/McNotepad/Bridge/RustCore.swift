import Foundation

enum MacTextEncoding: Int32, Codable, CaseIterable, Identifiable {
    case utf8 = 0
    case utf8Bom = 1
    case utf16Le = 2
    case utf16Be = 3
    case ansi = 4

    var id: Int32 { rawValue }

    var displayName: String {
        switch self {
        case .utf8: return "UTF-8"
        case .utf8Bom: return "UTF-8 with BOM"
        case .utf16Le: return "UTF-16 LE"
        case .utf16Be: return "UTF-16 BE"
        case .ansi: return "ANSI (Windows-1252)"
        }
    }
}

enum MacLineEnding: Int32, Codable, CaseIterable, Identifiable {
    case lf = 0
    case crlf = 1
    case cr = 2

    var id: Int32 { rawValue }

    var displayName: String {
        switch self {
        case .lf: return "Unix (LF)"
        case .crlf: return "Windows (CRLF)"
        case .cr: return "Macintosh (CR)"
        }
    }
}

enum RustFormatAction: Int32 {
    case bold = 0
    case italic = 1
    case inlineCode = 2
    case heading1 = 3
    case heading2 = 4
    case heading3 = 5
    case body = 6
    case bulletList = 7
    case numberedList = 8
    case checklist = 9
    case clearFormatting = 10
}

/// Thin Swift wrapper over the compiled Rust `mcnotepad-core` static library (`libmcnotepad_ffi.a`).
enum RustCore {
    struct DecodedFile {
        let text: String
        let encoding: MacTextEncoding
        let lineEnding: MacLineEnding
    }

    struct FormatResult: Decodable {
        let text: String
        let sel_start: Int
        let sel_end: Int
    }

    struct FindResult: Decodable {
        let matches: [[Int]]
        let error: String?
    }

    struct ReplaceResult: Decodable {
        let text: String
        let count: Int
        let error: String?
    }

    static func decode(data: Data) -> DecodedFile {
        let res: McDecodedResult = data.withUnsafeBytes { raw in
            let ptr = raw.bindMemory(to: UInt8.self).baseAddress
            return mc_decode_bytes(ptr, data.count)
        }
        defer { mc_free_decoded(res) }
        let text = res.text.map { String(cString: $0) } ?? ""
        return DecodedFile(
            text: text,
            encoding: MacTextEncoding(rawValue: res.encoding) ?? .utf8,
            lineEnding: MacLineEnding(rawValue: res.line_ending) ?? .lf
        )
    }

    static func encode(text: String, encoding: MacTextEncoding, lineEnding: MacLineEnding) -> Data {
        let buf = text.withCString { cstr in
            mc_encode_text(cstr, encoding.rawValue, lineEnding.rawValue)
        }
        defer { mc_free_bytes(buf) }
        guard let ptr = buf.ptr, buf.len > 0 else { return Data() }
        return Data(bytes: ptr, count: buf.len)
    }

    static func applyFormat(text: String, selection: NSRange, action: RustFormatAction) -> (String, NSRange)? {
        let rawPtr = text.withCString { cstr in
            mc_apply_format(cstr, selection.location, selection.location + selection.length, action.rawValue)
        }
        guard let rawPtr else { return nil }
        defer { mc_free_string(rawPtr) }
        let json = Data(String(cString: rawPtr).utf8)
        guard let decoded = try? JSONDecoder().decode(FormatResult.self, from: json) else { return nil }
        let range = NSRange(location: decoded.sel_start, length: max(0, decoded.sel_end - decoded.sel_start))
        return (decoded.text, range)
    }

    static func findAll(
        in text: String,
        query: String,
        caseSensitive: Bool,
        wholeWord: Bool,
        useRegex: Bool
    ) -> ([NSRange], String?) {
        guard !query.isEmpty else { return ([], nil) }
        let rawPtr = text.withCString { tPtr in
            query.withCString { qPtr in
                mc_find_all(tPtr, qPtr, caseSensitive ? 1 : 0, wholeWord ? 1 : 0, useRegex ? 1 : 0)
            }
        }
        guard let rawPtr else { return ([], nil) }
        defer { mc_free_string(rawPtr) }
        let json = Data(String(cString: rawPtr).utf8)
        guard let decoded = try? JSONDecoder().decode(FindResult.self, from: json) else {
            return ([], nil)
        }
        let ranges = decoded.matches.compactMap { pair -> NSRange? in
            guard pair.count == 2 else { return nil }
            return NSRange(location: pair[0], length: pair[1])
        }
        return (ranges, decoded.error)
    }

    static func replaceAll(
        in text: String,
        query: String,
        replacement: String,
        caseSensitive: Bool,
        wholeWord: Bool,
        useRegex: Bool
    ) -> (String, Int, String?) {
        guard !query.isEmpty else { return (text, 0, nil) }
        let rawPtr = text.withCString { tPtr in
            query.withCString { qPtr in
                replacement.withCString { rPtr in
                    mc_replace_all(tPtr, qPtr, rPtr, caseSensitive ? 1 : 0, wholeWord ? 1 : 0, useRegex ? 1 : 0)
                }
            }
        }
        guard let rawPtr else { return (text, 0, nil) }
        defer { mc_free_string(rawPtr) }
        let json = Data(String(cString: rawPtr).utf8)
        guard let decoded = try? JSONDecoder().decode(ReplaceResult.self, from: json) else {
            return (text, 0, nil)
        }
        return (decoded.text, decoded.count, decoded.error)
    }
}
