import Foundation

enum LineEndingStyle: String, Codable, CaseIterable, Identifiable {
    case lf = "Unix (LF)"
    case crlf = "Windows (CRLF)"
    case cr = "Macintosh (CR)"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .lf: return "LF"
        case .crlf: return "CRLF"
        case .cr: return "CR"
        }
    }

    var separator: String {
        switch self {
        case .lf: return "\n"
        case .crlf: return "\r\n"
        case .cr: return "\r"
        }
    }
}

enum TextEncodingStyle: String, Codable, CaseIterable, Identifiable {
    case utf8 = "UTF-8"
    case utf8Bom = "UTF-8 with BOM"
    case utf16Le = "UTF-16 LE"
    case utf16Be = "UTF-16 BE"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .utf8: return "UTF-8"
        case .utf8Bom: return "UTF-8 BOM"
        case .utf16Le: return "UTF-16 LE"
        case .utf16Be: return "UTF-16 BE"
        }
    }
}

struct NoteTab: Identifiable, Codable, Equatable {
    var id: UUID
    var customTitle: String?
    var content: String
    var createdAt: Date
    var updatedAt: Date
    var isPinned: Bool
    var isTrashed: Bool
    var trashedAt: Date?
    var lineEnding: LineEndingStyle
    var encoding: TextEncodingStyle
    var cursorLocation: Int
    var syncFileName: String?

    init(
        id: UUID = UUID(),
        customTitle: String? = nil,
        content: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        isPinned: Bool = false,
        isTrashed: Bool = false,
        trashedAt: Date? = nil,
        lineEnding: LineEndingStyle = .lf,
        encoding: TextEncodingStyle = .utf8,
        cursorLocation: Int = 0,
        syncFileName: String? = nil
    ) {
        self.id = id
        self.customTitle = customTitle
        self.content = content
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isPinned = isPinned
        self.isTrashed = isTrashed
        self.trashedAt = trashedAt
        self.lineEnding = lineEnding
        self.encoding = encoding
        self.cursorLocation = cursorLocation
        self.syncFileName = syncFileName
    }

    var displayTitle: String {
        if let custom = customTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        for line in content.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let cleaned = trimmed
                    .replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "^-\\s*\\[[ xX]\\]\\s*", with: "", options: .regularExpression)
                let finalTitle = cleaned.isEmpty ? trimmed : cleaned
                return String(finalTitle.prefix(40))
            }
        }
        return "Untitled"
    }

    var previewSnippet: String {
        let lines = content
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        if lines.count > 1 {
            return String(lines[1].prefix(70))
        }
        if let custom = customTitle, !custom.isEmpty, let first = lines.first {
            return String(first.prefix(70))
        }
        return "Empty note"
    }

    var characterCountExcludingNewlines: Int {
        content.reduce(0) { $0 + ($1 == "\n" || $1 == "\r" ? 0 : 1) }
    }

    var wordCount: Int {
        content.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    var lineCount: Int {
        max(1, content.reduce(1) { $0 + ($1 == "\n" ? 1 : 0) })
    }

    func lineAndColumn(forUtf16Offset offset: Int) -> (line: Int, col: Int) {
        let ns = content as NSString
        let clamped = max(0, min(offset, ns.length))
        var line = 1
        var lastLineStart = 0
        var i = 0
        while i < clamped {
            if ns.character(at: i) == 10 { // '\n'
                line += 1
                lastLineStart = i + 1
            }
            i += 1
        }
        return (line, (clamped - lastLineStart) + 1)
    }

    func utf16Offset(forLine1Based targetLine: Int) -> Int {
        if targetLine <= 1 { return 0 }
        let ns = content as NSString
        var line = 1
        var i = 0
        while i < ns.length {
            if ns.character(at: i) == 10 {
                line += 1
                if line == targetLine {
                    return i + 1
                }
            }
            i += 1
        }
        return ns.length
    }

    func encodedData() -> Data {
        let normalized = content.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let withEndings = lineEnding == .lf
            ? normalized
            : normalized.replacingOccurrences(of: "\n", with: lineEnding.separator)

        switch encoding {
        case .utf8:
            return Data(withEndings.utf8)
        case .utf8Bom:
            var data = Data([0xEF, 0xBB, 0xBF])
            data.append(Data(withEndings.utf8))
            return data
        case .utf16Le:
            var data = Data([0xFF, 0xFE])
            if let body = withEndings.data(using: .utf16LittleEndian) {
                data.append(body)
            }
            return data
        case .utf16Be:
            var data = Data([0xFE, 0xFF])
            if let body = withEndings.data(using: .utf16BigEndian) {
                data.append(body)
            }
            return data
        }
    }

    static func currentTimestampString() -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a M/d/yyyy"
        return formatter.string(from: Date())
    }
}
