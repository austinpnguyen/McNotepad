import AppKit
import Foundation

enum WysiwygParagraphStyle: Int {
    case body = 0
    case h1 = 1
    case h2 = 2
    case h3 = 3
}

/// Editorial-grade Markdown ↔ Live WYSIWYG `NSAttributedString` codec for macOS `NSTextView`.
/// Checkbox markers (`☐  ` / `☑  `) stay in the text storage for lossless serialization & selection
/// while rendered invisibly so `ProNotepadNSTextView` draws crisp Retina circular vector checkboxes over them.
enum MacWysiwygCodec {
    static let headingLevelKey = NSAttributedString.Key("McHeadingLevel")
    static let inlineCodeKey = NSAttributedString.Key("McInlineCode")

    static func baseParagraphStyle(spacingBefore: CGFloat = 0, spacingAfter: CGFloat = 4) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.50
        p.paragraphSpacingBefore = spacingBefore
        p.paragraphSpacing = spacingAfter
        return p
    }

    static func font(base: NSFont, bold: Bool = false, italic: Bool = false, scale: CGFloat = 1.0, monospace: Bool = false) -> NSFont {
        let size = max(9, base.pointSize * scale)
        var f: NSFont = monospace
            ? NSFont.monospacedSystemFont(ofSize: size, weight: bold ? .semibold : .regular)
            : (NSFont(descriptor: base.fontDescriptor, size: size) ?? base)

        let fm = NSFontManager.shared
        if bold {
            f = fm.convert(f, toHaveTrait: .boldFontMask)
        }
        if italic {
            f = fm.convert(f, toHaveTrait: .italicFontMask)
        }
        return f
    }

    static func bodyAttributes(baseFont: NSFont) -> [NSAttributedString.Key: Any] {
        [
            .font: baseFont,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: baseParagraphStyle(),
        ]
    }

    static func headingAttributes(level: Int, baseFont: NSFont, accent: NSColor = .controlAccentColor) -> [NSAttributedString.Key: Any] {
        let scale: CGFloat = level == 1 ? 1.72 : (level == 2 ? 1.34 : 1.15)
        let color: NSColor = level == 3 ? accent : .labelColor
        let kern: CGFloat = level == 1 ? -0.45 : (level == 2 ? -0.2 : 0)
        return [
            .font: font(base: baseFont, bold: true, scale: scale),
            .foregroundColor: color,
            .kern: kern,
            .paragraphStyle: baseParagraphStyle(spacingBefore: level == 1 ? 4 : 10, spacingAfter: level == 1 ? 8 : 5),
            headingLevelKey: level,
        ]
    }

    static func checkboxPrefixAttributes(baseFont: NSFont) -> [NSAttributedString.Key: Any] {
        [
            .font: font(base: baseFont, bold: true, scale: 1.05),
            .foregroundColor: NSColor.clear,
            .paragraphStyle: baseParagraphStyle(),
        ]
    }

    static func bulletPrefixAttributes(baseFont: NSFont, accent: NSColor) -> [NSAttributedString.Key: Any] {
        [
            .font: font(base: baseFont, bold: true),
            .foregroundColor: accent,
            .paragraphStyle: baseParagraphStyle(),
        ]
    }

    /// Parses Markdown/plain text into a live WYSIWYG `NSAttributedString`.
    static func attributedString(fromMarkdown markdown: String, baseFont: NSFont, accent: NSColor = .controlAccentColor) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let lines = markdown.components(separatedBy: "\n")

        for (idx, line) in lines.enumerated() {
            let lineAttr = parseLine(line, baseFont: baseFont, accent: accent)
            result.append(lineAttr)
            if idx < lines.count - 1 {
                result.append(NSAttributedString(string: "\n", attributes: bodyAttributes(baseFont: baseFont)))
            }
        }
        return result
    }

    private static func parseLine(_ line: String, baseFont: NSFont, accent: NSColor) -> NSAttributedString {
        if line.hasPrefix("# ") {
            let body = String(line.dropFirst(2))
            let attrs = headingAttributes(level: 1, baseFont: baseFont, accent: accent)
            return parseInline(body, baseAttrs: attrs, baseFont: font(base: baseFont, bold: true, scale: 1.72), accent: accent)
        }
        if line.hasPrefix("## ") {
            let body = String(line.dropFirst(3))
            let attrs = headingAttributes(level: 2, baseFont: baseFont, accent: accent)
            return parseInline(body, baseAttrs: attrs, baseFont: font(base: baseFont, bold: true, scale: 1.34), accent: accent)
        }
        if line.hasPrefix("### ") {
            let body = String(line.dropFirst(4))
            let attrs = headingAttributes(level: 3, baseFont: baseFont, accent: accent)
            return parseInline(body, baseAttrs: attrs, baseFont: font(base: baseFont, bold: true, scale: 1.15), accent: accent)
        }
        if line.hasPrefix("- [ ] ") {
            let out = NSMutableAttributedString()
            out.append(NSAttributedString(string: "☐  ", attributes: checkboxPrefixAttributes(baseFont: baseFont)))
            out.append(parseInline(String(line.dropFirst(6)), baseAttrs: bodyAttributes(baseFont: baseFont), baseFont: baseFont, accent: accent))
            return out
        }
        if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
            let out = NSMutableAttributedString()
            out.append(NSAttributedString(string: "☑  ", attributes: checkboxPrefixAttributes(baseFont: baseFont)))
            var doneAttrs = bodyAttributes(baseFont: baseFont)
            doneAttrs[.foregroundColor] = NSColor.secondaryLabelColor
            doneAttrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            doneAttrs[.strikethroughColor] = NSColor.tertiaryLabelColor
            out.append(parseInline(String(line.dropFirst(6)), baseAttrs: doneAttrs, baseFont: baseFont, accent: accent))
            return out
        }
        if line.hasPrefix("- ") || line.hasPrefix("* ") {
            let out = NSMutableAttributedString()
            out.append(NSAttributedString(string: "•  ", attributes: bulletPrefixAttributes(baseFont: baseFont, accent: accent)))
            out.append(parseInline(String(line.dropFirst(2)), baseAttrs: bodyAttributes(baseFont: baseFont), baseFont: baseFont, accent: accent))
            return out
        }
        if line.hasPrefix("> ") {
            let p = NSMutableParagraphStyle()
            p.lineHeightMultiple = 1.50
            p.firstLineHeadIndent = 16
            p.headIndent = 16
            p.paragraphSpacing = 4
            let quoteAttrs: [NSAttributedString.Key: Any] = [
                .font: font(base: baseFont, italic: true),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: p,
            ]
            return parseInline(String(line.dropFirst(2)), baseAttrs: quoteAttrs, baseFont: font(base: baseFont, italic: true), accent: accent)
        }

        return parseInline(line, baseAttrs: bodyAttributes(baseFont: baseFont), baseFont: baseFont, accent: accent)
    }

    private static func parseInline(_ text: String, baseAttrs: [NSAttributedString.Key: Any], baseFont: NSFont, accent: NSColor) -> NSAttributedString {
        let out = NSMutableAttributedString()
        var idx = text.startIndex

        while idx < text.endIndex {
            // Link `[label](url)`
            if text[idx] == "[",
               let mid = text[text.index(after: idx)...].range(of: "]("),
               let close = text[mid.upperBound...].firstIndex(of: ")")
            {
                let label = String(text[text.index(after: idx)..<mid.lowerBound])
                let urlStr = String(text[mid.upperBound..<close])
                var attrs = baseAttrs
                attrs[.foregroundColor] = accent
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                if let url = URL(string: urlStr) {
                    attrs[.link] = url
                }
                out.append(NSAttributedString(string: label, attributes: attrs))
                idx = text.index(after: close)
                continue
            }

            // Bold `**...**`
            if text[idx...].hasPrefix("**"),
               let afterOpen = text.index(idx, offsetBy: 2, limitedBy: text.endIndex),
               let close = text[afterOpen...].range(of: "**"),
               close.lowerBound > afterOpen
            {
                let inner = String(text[afterOpen..<close.lowerBound])
                var attrs = baseAttrs
                attrs[.font] = font(base: baseFont, bold: true)
                out.append(NSAttributedString(string: inner, attributes: attrs))
                idx = close.upperBound
                continue
            }

            // Strikethrough `~~...~~`
            if text[idx...].hasPrefix("~~"),
               let afterOpen = text.index(idx, offsetBy: 2, limitedBy: text.endIndex),
               let close = text[afterOpen...].range(of: "~~"),
               close.lowerBound > afterOpen
            {
                let inner = String(text[afterOpen..<close.lowerBound])
                var attrs = baseAttrs
                attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
                out.append(NSAttributedString(string: inner, attributes: attrs))
                idx = close.upperBound
                continue
            }

            // Inline Code `` `...` ``
            if text[idx] == "`",
               let close = text[text.index(after: idx)...].firstIndex(of: "`"),
               close > text.index(after: idx)
            {
                let inner = String(text[text.index(after: idx)..<close])
                var attrs = baseAttrs
                attrs[.font] = font(base: baseFont, scale: 0.91, monospace: true)
                attrs[.foregroundColor] = accent
                attrs[.backgroundColor] = accent.withAlphaComponent(0.085)
                attrs[inlineCodeKey] = true
                out.append(NSAttributedString(string: inner, attributes: attrs))
                idx = text.index(after: close)
                continue
            }

            // Italic `*...*`
            if text[idx] == "*",
               let afterOpen = text.index(idx, offsetBy: 1, limitedBy: text.endIndex),
               afterOpen < text.endIndex,
               text[afterOpen] != " ",
               let close = text[afterOpen...].firstIndex(of: "*"),
               close > afterOpen
            {
                let inner = String(text[afterOpen..<close])
                var attrs = baseAttrs
                attrs[.font] = font(base: baseFont, italic: true)
                out.append(NSAttributedString(string: inner, attributes: attrs))
                idx = text.index(after: close)
                continue
            }

            // Plain character run up to next potential marker
            var next = text.index(after: idx)
            while next < text.endIndex {
                let c = text[next]
                if c == "*" || c == "`" || c == "[" || c == "~" { break }
                next = text.index(after: next)
            }
            out.append(NSAttributedString(string: String(text[idx..<next]), attributes: baseAttrs))
            idx = next
        }

        return out
    }

    /// Serializes a live WYSIWYG `NSAttributedString` cleanly back to standard Markdown/plain text.
    static func markdown(from attributed: NSAttributedString, baseFontSize: CGFloat) -> String {
        let full = attributed.string as NSString
        if full.length == 0 { return "" }

        var outputLines: [String] = []
        var loc = 0

        while loc <= full.length {
            let lineRange = full.lineRange(for: NSRange(location: min(loc, max(0, full.length - 1)), length: 0))
            let rawLine = full.substring(with: lineRange)
            let hasTrailingNewline = rawLine.hasSuffix("\n")
            let cleanLen = hasTrailingNewline ? max(0, lineRange.length - 1) : lineRange.length
            let contentRange = NSRange(location: lineRange.location, length: cleanLen)

            outputLines.append(serializeLine(attributed, range: contentRange, baseFontSize: baseFontSize))

            if NSMaxRange(lineRange) >= full.length {
                if hasTrailingNewline {
                    outputLines.append("")
                }
                break
            }
            loc = NSMaxRange(lineRange)
        }

        return outputLines.joined(separator: "\n")
    }

    private static func serializeLine(_ attr: NSAttributedString, range: NSRange, baseFontSize: CGFloat) -> String {
        guard range.length > 0 else { return "" }
        let lineStr = (attr.string as NSString).substring(with: range)

        var prefix = ""
        var scanRange = range
        var suppressStrike = false
        var isHeading = false

        let firstAttrs = attr.attributes(at: range.location, effectiveRange: nil)
        if let lvl = firstAttrs[headingLevelKey] as? Int, (1...3).contains(lvl) {
            prefix = String(repeating: "#", count: lvl) + " "
            isHeading = true
        } else if let f = firstAttrs[.font] as? NSFont {
            let ratio = f.pointSize / max(1, baseFontSize)
            if ratio >= 1.48 {
                prefix = "# "
                isHeading = true
            } else if ratio >= 1.24 {
                prefix = "## "
                isHeading = true
            } else if ratio >= 1.10 && f.fontDescriptor.symbolicTraits.contains(.bold) {
                prefix = "### "
                isHeading = true
            }
        }

        if !isHeading {
            if lineStr.hasPrefix("☐  ") {
                prefix = "- [ ] "
                scanRange = NSRange(location: range.location + 3, length: max(0, range.length - 3))
            } else if lineStr.hasPrefix("☑  ") {
                prefix = "- [x] "
                scanRange = NSRange(location: range.location + 3, length: max(0, range.length - 3))
                suppressStrike = true
            } else if lineStr.hasPrefix("•  ") {
                prefix = "- "
                scanRange = NSRange(location: range.location + 3, length: max(0, range.length - 3))
            } else if let p = firstAttrs[.paragraphStyle] as? NSParagraphStyle, p.headIndent >= 12 {
                prefix = "> "
            }
        }

        var body = ""
        attr.enumerateAttributes(in: scanRange, options: []) { attrs, subRange, _ in
            let chunk = (attr.string as NSString).substring(with: subRange)
            if chunk.isEmpty { return }

            if let url = attrs[.link] as? URL {
                body += "[\(chunk)](\(url.absoluteString))"
                return
            }
            if let urlStr = attrs[.link] as? String {
                body += "[\(chunk)](\(urlStr))"
                return
            }

            if (attrs[inlineCodeKey] as? Bool) == true {
                body += "`\(chunk)`"
                return
            }

            var styled = chunk
            let font = attrs[.font] as? NSFont
            let traits = font?.fontDescriptor.symbolicTraits ?? []
            let isBold = !isHeading && traits.contains(.bold)
            let isItalic = traits.contains(.italic) && prefix != "> "
            let isStrike = !suppressStrike && ((attrs[.strikethroughStyle] as? Int) ?? 0) != 0

            if isStrike { styled = "~~\(styled)~~" }
            if isItalic { styled = "*\(styled)*" }
            if isBold { styled = "**\(styled)**" }
            body += styled
        }

        return prefix + body
    }
}
