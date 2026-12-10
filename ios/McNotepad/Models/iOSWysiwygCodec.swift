import UIKit

/// Lossless Markdown ↔ Live WYSIWYG `NSAttributedString` codec for iPhone `UITextView`.
enum iOSWysiwygCodec {
    static let headingLevelKey = NSAttributedString.Key("McHeadingLevel")
    static let inlineCodeKey = NSAttributedString.Key("McInlineCode")

    static func paragraphStyle(spacingBefore: CGFloat = 0, spacingAfter: CGFloat = 3, indent: CGFloat = 0) -> NSParagraphStyle {
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.44
        p.paragraphSpacingBefore = spacingBefore
        p.paragraphSpacing = spacingAfter
        p.firstLineHeadIndent = indent
        p.headIndent = indent
        return p
    }

    static func font(base: UIFont, bold: Bool = false, italic: Bool = false, scale: CGFloat = 1.0, monospace: Bool = false) -> UIFont {
        let size = max(10, base.pointSize * scale)
        if monospace {
            return UIFont.monospacedSystemFont(ofSize: size, weight: bold ? .semibold : .regular)
        }
        var traits = base.fontDescriptor.symbolicTraits
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }
        if let desc = base.fontDescriptor.withSymbolicTraits(traits) {
            return UIFont(descriptor: desc, size: size)
        }
        return UIFont.systemFont(ofSize: size, weight: bold ? .bold : .regular)
    }

    static func bodyAttributes(baseFont: UIFont) -> [NSAttributedString.Key: Any] {
        [
            .font: baseFont,
            .foregroundColor: UIColor.label,
            .paragraphStyle: paragraphStyle(),
        ]
    }

    static func headingAttributes(level: Int, baseFont: UIFont) -> [NSAttributedString.Key: Any] {
        let scale: CGFloat = level == 1 ? 1.56 : (level == 2 ? 1.3 : 1.14)
        let color: UIColor = level == 3 ? .tintColor : .label
        return [
            .font: font(base: baseFont, bold: true, scale: scale),
            .foregroundColor: color,
            .paragraphStyle: paragraphStyle(spacingBefore: level == 1 ? 6 : 8, spacingAfter: 4),
            headingLevelKey: level,
        ]
    }

    static func attributedString(fromMarkdown markdown: String, baseFont: UIFont) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let lines = markdown.components(separatedBy: "\n")
        for (idx, line) in lines.enumerated() {
            result.append(parseLine(line, baseFont: baseFont))
            if idx < lines.count - 1 {
                result.append(NSAttributedString(string: "\n", attributes: bodyAttributes(baseFont: baseFont)))
            }
        }
        return result
    }

    private static func parseLine(_ line: String, baseFont: UIFont) -> NSAttributedString {
        if line.hasPrefix("# ") {
            let attrs = headingAttributes(level: 1, baseFont: baseFont)
            return parseInline(String(line.dropFirst(2)), baseAttrs: attrs, baseFont: font(base: baseFont, bold: true, scale: 1.56))
        }
        if line.hasPrefix("## ") {
            let attrs = headingAttributes(level: 2, baseFont: baseFont)
            return parseInline(String(line.dropFirst(3)), baseAttrs: attrs, baseFont: font(base: baseFont, bold: true, scale: 1.3))
        }
        if line.hasPrefix("### ") {
            let attrs = headingAttributes(level: 3, baseFont: baseFont)
            return parseInline(String(line.dropFirst(4)), baseAttrs: attrs, baseFont: font(base: baseFont, bold: true, scale: 1.14))
        }
        if line.hasPrefix("- [ ] ") {
            let out = NSMutableAttributedString()
            out.append(NSAttributedString(string: "☐  ", attributes: [
                .font: font(base: baseFont, bold: true, scale: 1.08),
                .foregroundColor: UIColor.tintColor,
                .paragraphStyle: paragraphStyle(),
            ]))
            out.append(parseInline(String(line.dropFirst(6)), baseAttrs: bodyAttributes(baseFont: baseFont), baseFont: baseFont))
            return out
        }
        if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
            let out = NSMutableAttributedString()
            out.append(NSAttributedString(string: "☑  ", attributes: [
                .font: font(base: baseFont, bold: true, scale: 1.08),
                .foregroundColor: UIColor.tintColor,
                .paragraphStyle: paragraphStyle(),
            ]))
            var doneAttrs = bodyAttributes(baseFont: baseFont)
            doneAttrs[.foregroundColor] = UIColor.secondaryLabel
            doneAttrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            out.append(parseInline(String(line.dropFirst(6)), baseAttrs: doneAttrs, baseFont: baseFont))
            return out
        }
        if line.hasPrefix("- ") || line.hasPrefix("* ") {
            let out = NSMutableAttributedString()
            out.append(NSAttributedString(string: "•  ", attributes: [
                .font: font(base: baseFont, bold: true),
                .foregroundColor: UIColor.tintColor,
                .paragraphStyle: paragraphStyle(),
            ]))
            out.append(parseInline(String(line.dropFirst(2)), baseAttrs: bodyAttributes(baseFont: baseFont), baseFont: baseFont))
            return out
        }
        if line.hasPrefix("> ") {
            let qAttrs: [NSAttributedString.Key: Any] = [
                .font: font(base: baseFont, italic: true),
                .foregroundColor: UIColor.secondaryLabel,
                .paragraphStyle: paragraphStyle(indent: 14),
            ]
            return parseInline(String(line.dropFirst(2)), baseAttrs: qAttrs, baseFont: font(base: baseFont, italic: true))
        }
        return parseInline(line, baseAttrs: bodyAttributes(baseFont: baseFont), baseFont: baseFont)
    }

    private static func parseInline(_ text: String, baseAttrs: [NSAttributedString.Key: Any], baseFont: UIFont) -> NSAttributedString {
        let out = NSMutableAttributedString()
        var idx = text.startIndex

        while idx < text.endIndex {
            if text[idx] == "[",
               let mid = text[text.index(after: idx)...].range(of: "]("),
               let close = text[mid.upperBound...].firstIndex(of: ")")
            {
                let label = String(text[text.index(after: idx)..<mid.lowerBound])
                let urlStr = String(text[mid.upperBound..<close])
                var attrs = baseAttrs
                attrs[.foregroundColor] = UIColor.tintColor
                attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                if let url = URL(string: urlStr) { attrs[.link] = url }
                out.append(NSAttributedString(string: label, attributes: attrs))
                idx = text.index(after: close)
                continue
            }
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
            if text[idx] == "`",
               let close = text[text.index(after: idx)...].firstIndex(of: "`"),
               close > text.index(after: idx)
            {
                let inner = String(text[text.index(after: idx)..<close])
                var attrs = baseAttrs
                attrs[.font] = font(base: baseFont, scale: 0.93, monospace: true)
                attrs[.foregroundColor] = UIColor.tintColor
                attrs[.backgroundColor] = UIColor.tintColor.withAlphaComponent(0.10)
                attrs[inlineCodeKey] = true
                out.append(NSAttributedString(string: inner, attributes: attrs))
                idx = text.index(after: close)
                continue
            }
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

    static func markdown(from attributed: NSAttributedString, baseFontSize: CGFloat) -> String {
        let full = attributed.string as NSString
        if full.length == 0 { return "" }

        var lines: [String] = []
        var loc = 0
        while loc <= full.length {
            let lineRange = full.lineRange(for: NSRange(location: min(loc, max(0, full.length - 1)), length: 0))
            let raw = full.substring(with: lineRange)
            let hasNL = raw.hasSuffix("\n")
            let contentRange = NSRange(location: lineRange.location, length: hasNL ? max(0, lineRange.length - 1) : lineRange.length)
            lines.append(serializeLine(attributed, range: contentRange, baseFontSize: baseFontSize))
            if NSMaxRange(lineRange) >= full.length {
                if hasNL { lines.append("") }
                break
            }
            loc = NSMaxRange(lineRange)
        }
        return lines.joined(separator: "\n")
    }

    private static func serializeLine(_ attr: NSAttributedString, range: NSRange, baseFontSize: CGFloat) -> String {
        guard range.length > 0 else { return "" }
        let lineStr = (attr.string as NSString).substring(with: range)
        let first = attr.attributes(at: range.location, effectiveRange: nil)

        var prefix = ""
        var scanRange = range
        var suppressStrike = false
        var isHeading = false

        if let lvl = first[headingLevelKey] as? Int, (1...3).contains(lvl) {
            prefix = String(repeating: "#", count: lvl) + " "
            isHeading = true
        } else if let f = first[.font] as? UIFont {
            let ratio = f.pointSize / max(1, baseFontSize)
            if ratio >= 1.45 { prefix = "# "; isHeading = true }
            else if ratio >= 1.22 { prefix = "## "; isHeading = true }
            else if ratio >= 1.09 && f.fontDescriptor.symbolicTraits.contains(.traitBold) { prefix = "### "; isHeading = true }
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
            } else if let p = first[.paragraphStyle] as? NSParagraphStyle, p.headIndent >= 12 {
                prefix = "> "
            }
        }

        var body = ""
        attr.enumerateAttributes(in: scanRange, options: []) { attrs, sub, _ in
            let chunk = (attr.string as NSString).substring(with: sub)
            if chunk.isEmpty { return }
            if let url = attrs[.link] as? URL {
                body += "[\(chunk)](\(url.absoluteString))"
                return
            }
            if (attrs[inlineCodeKey] as? Bool) == true {
                body += "`\(chunk)`"
                return
            }
            var styled = chunk
            let traits = (attrs[.font] as? UIFont)?.fontDescriptor.symbolicTraits ?? []
            let isBold = !isHeading && traits.contains(.traitBold)
            let isItalic = traits.contains(.traitItalic) && prefix != "> "
            let isStrike = !suppressStrike && ((attrs[.strikethroughStyle] as? Int) ?? 0) != 0
            if isStrike { styled = "~~\(styled)~~" }
            if isItalic { styled = "*\(styled)*" }
            if isBold { styled = "**\(styled)**" }
            body += styled
        }
        return prefix + body
    }
}
