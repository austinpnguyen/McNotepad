import AppKit
import SwiftUI

/// True single-pane Live WYSIWYG `NSTextView` for macOS:
/// - Bold, Italic, Underline, Headings, Checklists, Bullets, Quotes, Inline Code & clickable Links render LIVE as you type!
/// - Clicking directly on `☐` or `☑` toggles the checkbox in place with smooth strikethrough!
/// - Typing `# `, `## `, `### `, `- `, or `[] ` auto-formats the line live!
/// - Serializes cleanly to standard Markdown/plain text for saving & Mac ↔ iPhone iCloud Drive sync.
struct MacTextView: NSViewRepresentable {
    let tabID: UUID
    let markdownText: String
    let externalRevision: Int
    let isRawMarkdownMode: Bool
    let font: NSFont
    let wordWrap: Bool
    let showLineNumbers: Bool
    let autoIndent: Bool
    let spellCheck: Bool
    let findMatches: [NSRange]
    let activeMatchIndex: Int?
    let onTextViewReady: (ProNotepadNSTextView) -> Void
    let onMarkdownChanged: (String) -> Void
    let onSelectionChange: (NSRange) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = !wordWrap
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor

        let textView = ProNotepadNSTextView()
        textView.delegate = context.coordinator
        textView.isRichText = true
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.usesFindBar = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = spellCheck
        textView.isContinuousSpellCheckingEnabled = spellCheck
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        textView.textColor = .labelColor
        textView.insertionPointColor = .controlAccentColor
        textView.textContainerInset = NSSize(width: 34, height: 24)
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = !wordWrap
        textView.baseFont = font
        textView.isRawMarkdownMode = isRawMarkdownMode
        textView.onDidMutateRichText = { [weak coord = context.coordinator] tv in
            coord?.syncMarkdownFromTextView(tv)
        }

        applyDocumentContent(to: textView, markdown: markdownText, baseFont: font, rawMode: isRawMarkdownMode)

        scrollView.documentView = textView

        let ruler = LineNumberRulerView(textView: textView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = showLineNumbers
        scrollView.rulersVisible = showLineNumbers

        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            forName: NSView.boundsDidChangeNotification,
            object: scrollView.contentView,
            queue: .main
        ) { [weak ruler] _ in
            ruler?.needsDisplay = true
        }

        context.coordinator.lastTabID = tabID
        context.coordinator.lastFont = font
        context.coordinator.lastRawMode = isRawMarkdownMode
        context.coordinator.lastExternalRevision = externalRevision
        DispatchQueue.main.async {
            onTextViewReady(textView)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scrollView.documentView as? ProNotepadNSTextView else { return }
        tv.baseFont = font
        tv.isRawMarkdownMode = isRawMarkdownMode

        let switchedTab = context.coordinator.lastTabID != tabID
        let fontChanged = context.coordinator.lastFont != font
        let modeChanged = context.coordinator.lastRawMode != isRawMarkdownMode
        let externalChanged = context.coordinator.lastExternalRevision != externalRevision

        if switchedTab || fontChanged || modeChanged || externalChanged {
            let savedSel = tv.selectedRange()
            let mdSource: String
            if switchedTab || externalChanged || modeChanged {
                mdSource = markdownText
            } else if context.coordinator.lastRawMode {
                mdSource = tv.string
            } else {
                mdSource = MacWysiwygCodec.markdown(from: tv.attributedString(), baseFontSize: context.coordinator.lastFont.pointSize)
            }

            context.coordinator.isProgrammaticUpdate = true
            applyDocumentContent(to: tv, markdown: mdSource, baseFont: font, rawMode: isRawMarkdownMode)
            let maxLen = (tv.string as NSString).length
            tv.setSelectedRange(NSRange(location: min(savedSel.location, maxLen), length: 0))
            if switchedTab {
                tv.undoManager?.removeAllActions()
            }
            context.coordinator.isProgrammaticUpdate = false
            context.coordinator.lastTabID = tabID
            context.coordinator.lastFont = font
            context.coordinator.lastRawMode = isRawMarkdownMode
            context.coordinator.lastExternalRevision = externalRevision
        }

        // Sync Word Wrap
        scrollView.hasHorizontalScroller = !wordWrap
        tv.isHorizontallyResizable = !wordWrap
        if let container = tv.textContainer {
            if wordWrap {
                container.widthTracksTextView = true
                container.containerSize = NSSize(
                    width: max(120, scrollView.contentSize.width - 68),
                    height: CGFloat.greatestFiniteMagnitude
                )
            } else {
                container.widthTracksTextView = false
                container.containerSize = NSSize(
                    width: CGFloat.greatestFiniteMagnitude,
                    height: CGFloat.greatestFiniteMagnitude
                )
            }
        }

        tv.isContinuousSpellCheckingEnabled = spellCheck
        tv.isAutomaticSpellingCorrectionEnabled = spellCheck

        if scrollView.rulersVisible != showLineNumbers {
            scrollView.hasVerticalRuler = showLineNumbers
            scrollView.rulersVisible = showLineNumbers
        }
        scrollView.verticalRulerView?.needsDisplay = true

        applyMatchHighlights(to: tv, matches: findMatches, activeIndex: activeMatchIndex)
        onTextViewReady(tv)
    }

    private func applyDocumentContent(to tv: ProNotepadNSTextView, markdown: String, baseFont: NSFont, rawMode: Bool) {
        if rawMode {
            tv.isRichText = false
            let monoFont = NSFont.monospacedSystemFont(ofSize: max(11, baseFont.pointSize - 0.5), weight: .regular)
            let rawAttrs: [NSAttributedString.Key: Any] = [
                .font: monoFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(),
            ]
            tv.textStorage?.setAttributedString(NSAttributedString(string: markdown, attributes: rawAttrs))
            tv.typingAttributes = rawAttrs
        } else {
            tv.isRichText = true
            let attr = MacWysiwygCodec.attributedString(fromMarkdown: markdown, baseFont: baseFont)
            tv.textStorage?.setAttributedString(attr)
            tv.typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        }
    }

    private func applyMatchHighlights(to tv: NSTextView, matches: [NSRange], activeIndex: Int?) {
        guard let lm = tv.layoutManager, let storage = tv.textStorage else { return }
        let fullRange = NSRange(location: 0, length: storage.length)
        lm.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)
        guard !matches.isEmpty else { return }

        let normalBg = NSColor.systemYellow.withAlphaComponent(0.36)
        let activeBg = NSColor.systemOrange.withAlphaComponent(0.68)
        for (i, r) in matches.enumerated() {
            if r.location >= 0 && r.location + r.length <= storage.length {
                lm.addTemporaryAttribute(
                    .backgroundColor,
                    value: (i == activeIndex) ? activeBg : normalBg,
                    forCharacterRange: r
                )
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: MacTextView
        var lastTabID: UUID?
        var lastFont: NSFont = NSFont.systemFont(ofSize: 15)
        var lastRawMode: Bool = false
        var lastExternalRevision: Int = 0
        var isProgrammaticUpdate = false

        init(_ parent: MacTextView) {
            self.parent = parent
        }

        func syncMarkdownFromTextView(_ tv: ProNotepadNSTextView) {
            guard !isProgrammaticUpdate else { return }
            let md = tv.isRawMarkdownMode
                ? tv.string
                : MacWysiwygCodec.markdown(from: tv.attributedString(), baseFontSize: tv.baseFont.pointSize)
            parent.onMarkdownChanged(md)
            parent.onSelectionChange(tv.selectedRange())
            tv.enclosingScrollView?.verticalRulerView?.needsDisplay = true
            tv.needsDisplay = true
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? ProNotepadNSTextView, !isProgrammaticUpdate else { return }
            if !tv.isRawMarkdownMode {
                tv.handleLiveMarkdownShortcutsIfNeeded()
            }
            syncMarkdownFromTextView(tv)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.onSelectionChange(tv.selectedRange())
            tv.enclosingScrollView?.verticalRulerView?.needsDisplay = true
            tv.needsDisplay = true
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            guard let tv = textView as? ProNotepadNSTextView else { return false }
            if !tv.isRawMarkdownMode && commandSelector == #selector(NSResponder.insertNewline(_:)) {
                return tv.handleSmartReturn(autoIndent: parent.autoIndent)
            }
            return false
        }
    }
}

/// Live WYSIWYG `NSTextView` with clickable checkboxes (`☐` / `☑`), pointing-hand hover cursor,
/// subtle active-line highlight, live Markdown shortcuts (`# `, `## `, `- `, `[] `), and rich formatting.
final class ProNotepadNSTextView: NSTextView {
    var baseFont: NSFont = NSFont.systemFont(ofSize: 15)
    var isRawMarkdownMode: Bool = false
    var onDidMutateRichText: ((ProNotepadNSTextView) -> Void)?
    private var hoverTrackingArea: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = hoverTrackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    private func checkboxLineRange(at point: NSPoint) -> NSRange? {
        guard let lm = layoutManager, let tc = textContainer else { return nil }
        let containerPoint = NSPoint(
            x: point.x - textContainerOrigin.x,
            y: point.y - textContainerOrigin.y
        )
        var fraction: CGFloat = 0
        let glyphIdx = lm.glyphIndex(for: containerPoint, in: tc, fractionOfDistanceThroughGlyph: &fraction)
        let charIdx = lm.characterIndexForGlyph(at: glyphIdx)
        let ns = string as NSString
        guard charIdx < ns.length else { return nil }

        let lineRange = ns.lineRange(for: NSRange(location: charIdx, length: 0))
        let lineStr = ns.substring(with: lineRange)
        guard lineStr.hasPrefix("☐  ") || lineStr.hasPrefix("☑  ") else { return nil }

        let checkboxGlyphRange = lm.glyphRange(
            forCharacterRange: NSRange(location: lineRange.location, length: 2),
            actualCharacterRange: nil
        )
        let boxRect = lm.boundingRect(forGlyphRange: checkboxGlyphRange, in: tc)
            .insetBy(dx: -4, dy: -2)
        return boxRect.contains(containerPoint) ? lineRange : nil
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if checkboxLineRange(at: point) != nil {
            NSCursor.pointingHand.set()
            return
        }
        super.mouseMoved(with: event)
    }

    override func cursorUpdate(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if checkboxLineRange(at: point) != nil {
            NSCursor.pointingHand.set()
            return
        }
        super.cursorUpdate(with: event)
    }

    override func drawBackground(in rect: NSRect) {
        super.drawBackground(in: rect)
        guard selectedRange().length == 0,
              let lm = layoutManager,
              let tc = textContainer
        else { return }

        let ns = string as NSString
        let loc = min(selectedRange().location, ns.length)
        let lineRange = ns.lineRange(for: NSRange(location: loc, length: 0))
        let glyphRange = lm.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
        var lineRect = lm.boundingRect(forGlyphRange: glyphRange, in: tc)
        if lineRect.height == 0 { lineRect = lm.extraLineFragmentRect }
        guard lineRect.height > 0 else { return }

        let highlightRect = NSRect(
            x: 0,
            y: lineRect.origin.y + textContainerOrigin.y,
            width: bounds.width,
            height: lineRect.height
        )
        NSColor.controlAccentColor.withAlphaComponent(0.035).setFill()
        highlightRect.fill()
    }

    /// Click directly on `☐` or `☑` anywhere in the editor to toggle checked/unchecked live!
    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let lineRange = checkboxLineRange(at: point) {
            toggleCheckboxAtLine(lineRange: lineRange)
            return
        }
        super.mouseDown(with: event)
    }

    func toggleCheckboxAtLine(lineRange: NSRange) {
        guard let storage = textStorage else { return }
        let ns = string as NSString
        let lineStr = ns.substring(with: lineRange)
        let hasNewline = lineStr.hasSuffix("\n")
        let contentLen = hasNewline ? max(0, lineRange.length - 1) : lineRange.length
        let bodyRange = NSRange(location: lineRange.location + 3, length: max(0, contentLen - 3))
        let iconRange = NSRange(location: lineRange.location, length: 3)

        storage.beginEditing()
        if lineStr.hasPrefix("☐  ") {
            storage.replaceCharacters(in: iconRange, with: "☑  ")
            storage.addAttributes([
                .foregroundColor: NSColor.secondaryLabelColor,
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
            ], range: bodyRange)
        } else if lineStr.hasPrefix("☑  ") {
            storage.replaceCharacters(in: iconRange, with: "☐  ")
            storage.addAttributes([
                .foregroundColor: NSColor.labelColor,
                .strikethroughStyle: 0,
            ], range: bodyRange)
        }
        storage.endEditing()
        onDidMutateRichText?(self)
    }

    /// Auto-converts `# `, `## `, `### `, `- `, and `[] ` live as you type at line start!
    func handleLiveMarkdownShortcutsIfNeeded() {
        guard !hasMarkedText(), let storage = textStorage else { return }
        let sel = selectedRange()
        guard sel.length == 0 else { return }
        let ns = string as NSString
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let prefixLen = sel.location - lineRange.location
        guard prefixLen >= 2 && prefixLen <= 4 else { return }
        let typed = ns.substring(with: NSRange(location: lineRange.location, length: prefixLen))

        let triggerRange = NSRange(location: lineRange.location, length: prefixLen)
        switch typed {
        case "# ":
            storage.replaceCharacters(in: triggerRange, with: "")
            applyHeading(level: 1)
        case "## ":
            storage.replaceCharacters(in: triggerRange, with: "")
            applyHeading(level: 2)
        case "### ":
            storage.replaceCharacters(in: triggerRange, with: "")
            applyHeading(level: 3)
        case "- ", "* ":
            storage.replaceCharacters(in: triggerRange, with: NSAttributedString(string: "•  ", attributes: [
                .font: MacWysiwygCodec.font(base: baseFont, bold: true),
                .foregroundColor: NSColor.controlAccentColor,
                .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(),
            ]))
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        case "[] ":
            storage.replaceCharacters(in: triggerRange, with: NSAttributedString(string: "☐  ", attributes: [
                .font: MacWysiwygCodec.font(base: baseFont, bold: true, scale: 1.05),
                .foregroundColor: NSColor.controlAccentColor,
                .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(),
            ]))
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        default:
            break
        }
    }

    func handleSmartReturn(autoIndent: Bool) -> Bool {
        let ns = string as NSString
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let line = ns.substring(with: lineRange)
        let cleanLine = line.trimmingCharacters(in: .newlines)

        // Pressing Enter on an empty bullet/checkbox exits the list cleanly
        if cleanLine == "☐  " || cleanLine == "☑  " || cleanLine == "•  " {
            let delLen = line.hasSuffix("\n") ? lineRange.length - 1 : lineRange.length
            textStorage?.replaceCharacters(in: NSRange(location: lineRange.location, length: delLen), with: "")
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            onDidMutateRichText?(self)
            return true
        }

        // Pressing Enter inside a Heading resets the next line to clean Body text!
        let curAttrs = typingAttributes
        let isHeading = (curAttrs[MacWysiwygCodec.headingLevelKey] as? Int) != nil
        if isHeading {
            let bodyAttrs = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            insertText(NSAttributedString(string: "\n", attributes: bodyAttrs), replacementRange: sel)
            typingAttributes = bodyAttrs
            onDidMutateRichText?(self)
            return true
        }

        // Continue checklist or bullet automatically!
        if cleanLine.hasPrefix("☐  ") || cleanLine.hasPrefix("☑  ") {
            let out = NSMutableAttributedString(string: "\n", attributes: MacWysiwygCodec.bodyAttributes(baseFont: baseFont))
            out.append(NSAttributedString(string: "☐  ", attributes: [
                .font: MacWysiwygCodec.font(base: baseFont, bold: true, scale: 1.05),
                .foregroundColor: NSColor.controlAccentColor,
                .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(),
            ]))
            insertText(out, replacementRange: sel)
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            onDidMutateRichText?(self)
            return true
        }

        if cleanLine.hasPrefix("•  ") {
            let out = NSMutableAttributedString(string: "\n", attributes: MacWysiwygCodec.bodyAttributes(baseFont: baseFont))
            out.append(NSAttributedString(string: "•  ", attributes: [
                .font: MacWysiwygCodec.font(base: baseFont, bold: true),
                .foregroundColor: NSColor.controlAccentColor,
                .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(),
            ]))
            insertText(out, replacementRange: sel)
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            onDidMutateRichText?(self)
            return true
        }

        if autoIndent {
            var indent = ""
            for ch in cleanLine {
                if ch == " " || ch == "\t" { indent.append(ch) } else { break }
            }
            if !indent.isEmpty {
                insertText("\n" + indent, replacementRange: sel)
                return true
            }
        }
        return false
    }

    // MARK: - Live WYSIWYG Formatting Commands

    func toggleFontTrait(_ trait: NSFontTraitMask) {
        let fm = NSFontManager.shared
        let sel = selectedRange()

        if sel.length == 0 {
            let current = (typingAttributes[.font] as? NSFont) ?? baseFont
            let hasTrait = current.fontDescriptor.symbolicTraits.contains(trait == .boldFontMask ? .bold : .italic)
            let nextFont = hasTrait ? fm.convert(current, toNotHaveTrait: trait) : fm.convert(current, toHaveTrait: trait)
            var attrs = typingAttributes
            attrs[.font] = nextFont
            typingAttributes = attrs
            return
        }

        guard let storage = textStorage else { return }
        let firstFont = (storage.attribute(.font, at: sel.location, effectiveRange: nil) as? NSFont) ?? baseFont
        let remove = firstFont.fontDescriptor.symbolicTraits.contains(trait == .boldFontMask ? .bold : .italic)

        storage.beginEditing()
        storage.enumerateAttribute(.font, in: sel, options: []) { value, range, _ in
            let f = (value as? NSFont) ?? baseFont
            let converted = remove ? fm.convert(f, toNotHaveTrait: trait) : fm.convert(f, toHaveTrait: trait)
            storage.addAttribute(.font, value: converted, range: range)
        }
        storage.endEditing()
        onDidMutateRichText?(self)
    }

    func toggleUnderlineStyle() {
        let sel = selectedRange()
        if sel.length == 0 {
            var attrs = typingAttributes
            let cur = (attrs[.underlineStyle] as? Int) ?? 0
            attrs[.underlineStyle] = cur == 0 ? NSUnderlineStyle.single.rawValue : 0
            typingAttributes = attrs
            return
        }
        guard let storage = textStorage else { return }
        let cur = (storage.attribute(.underlineStyle, at: sel.location, effectiveRange: nil) as? Int) ?? 0
        storage.beginEditing()
        storage.addAttribute(.underlineStyle, value: cur == 0 ? NSUnderlineStyle.single.rawValue : 0, range: sel)
        storage.endEditing()
        onDidMutateRichText?(self)
    }

    func toggleInlineCodeStyle() {
        let sel = selectedRange()
        if sel.length == 0 {
            var attrs = typingAttributes
            let isCode = (attrs[MacWysiwygCodec.inlineCodeKey] as? Bool) == true
            if isCode {
                attrs[.font] = baseFont
                attrs[.foregroundColor] = NSColor.labelColor
                attrs.removeValue(forKey: .backgroundColor)
                attrs.removeValue(forKey: MacWysiwygCodec.inlineCodeKey)
            } else {
                attrs[.font] = MacWysiwygCodec.font(base: baseFont, scale: 0.93, monospace: true)
                attrs[.foregroundColor] = NSColor.controlAccentColor
                attrs[.backgroundColor] = NSColor.controlAccentColor.withAlphaComponent(0.09)
                attrs[MacWysiwygCodec.inlineCodeKey] = true
            }
            typingAttributes = attrs
            return
        }
        guard let storage = textStorage else { return }
        let isCode = (storage.attribute(MacWysiwygCodec.inlineCodeKey, at: sel.location, effectiveRange: nil) as? Bool) == true
        storage.beginEditing()
        if isCode {
            storage.addAttribute(.font, value: baseFont, range: sel)
            storage.addAttribute(.foregroundColor, value: NSColor.labelColor, range: sel)
            storage.removeAttribute(.backgroundColor, range: sel)
            storage.removeAttribute(MacWysiwygCodec.inlineCodeKey, range: sel)
        } else {
            storage.addAttributes([
                .font: MacWysiwygCodec.font(base: baseFont, scale: 0.93, monospace: true),
                .foregroundColor: NSColor.controlAccentColor,
                .backgroundColor: NSColor.controlAccentColor.withAlphaComponent(0.09),
                MacWysiwygCodec.inlineCodeKey: true,
            ], range: sel)
        }
        storage.endEditing()
        onDidMutateRichText?(self)
    }

    func applyHeading(level: Int) {
        guard let storage = textStorage else { return }
        let ns = string as NSString
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: sel.length))
        let attrs = level == 0
            ? MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            : MacWysiwygCodec.headingAttributes(level: level, baseFont: baseFont)

        storage.beginEditing()
        if lineRange.length > 0 {
            storage.setAttributes(attrs, range: lineRange)
        }
        storage.endEditing()
        typingAttributes = attrs
        onDidMutateRichText?(self)
    }

    func toggleChecklistOnSelection() {
        guard let storage = textStorage else { return }
        let ns = string as NSString
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let lineStr = ns.substring(with: lineRange)

        if lineStr.hasPrefix("☐  ") || lineStr.hasPrefix("☑  ") {
            toggleCheckboxAtLine(lineRange: lineRange)
            return
        }

        storage.beginEditing()
        let prefix = NSAttributedString(string: "☐  ", attributes: [
            .font: MacWysiwygCodec.font(base: baseFont, bold: true, scale: 1.05),
            .foregroundColor: NSColor.controlAccentColor,
            .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(),
        ])
        storage.insert(prefix, at: lineRange.location)
        storage.endEditing()
        setSelectedRange(NSRange(location: sel.location + 3, length: sel.length))
        typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        onDidMutateRichText?(self)
    }

    func toggleBulletOnSelection() {
        guard let storage = textStorage else { return }
        let ns = string as NSString
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let lineStr = ns.substring(with: lineRange)

        storage.beginEditing()
        if lineStr.hasPrefix("•  ") {
            storage.replaceCharacters(in: NSRange(location: lineRange.location, length: 3), with: "")
            storage.endEditing()
            setSelectedRange(NSRange(location: max(lineRange.location, sel.location - 3), length: sel.length))
        } else {
            let prefix = NSAttributedString(string: "•  ", attributes: [
                .font: MacWysiwygCodec.font(base: baseFont, bold: true),
                .foregroundColor: NSColor.controlAccentColor,
                .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(),
            ])
            storage.insert(prefix, at: lineRange.location)
            storage.endEditing()
            setSelectedRange(NSRange(location: sel.location + 3, length: sel.length))
        }
        typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        onDidMutateRichText?(self)
    }

    func toggleQuoteOnSelection() {
        guard let storage = textStorage else { return }
        let ns = string as NSString
        let sel = selectedRange()
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: sel.length))
        let p = NSMutableParagraphStyle()
        p.lineHeightMultiple = 1.46
        p.firstLineHeadIndent = 14
        p.headIndent = 14
        let quoteAttrs: [NSAttributedString.Key: Any] = [
            .font: MacWysiwygCodec.font(base: baseFont, italic: true),
            .foregroundColor: NSColor.secondaryLabelColor,
            .paragraphStyle: p,
        ]
        storage.beginEditing()
        if lineRange.length > 0 {
            storage.setAttributes(quoteAttrs, range: lineRange)
        }
        storage.endEditing()
        typingAttributes = quoteAttrs
        onDidMutateRichText?(self)
    }

    func insertRichLink(label: String, urlString: String) {
        var attrs = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        attrs[.foregroundColor] = NSColor.linkColor
        attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        if let url = URL(string: urlString) {
            attrs[.link] = url
        }
        let linkAttr = NSAttributedString(string: label, attributes: attrs)
        insertText(linkAttr, replacementRange: selectedRange())
        typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        onDidMutateRichText?(self)
    }

    func insertMarkdownSnippetAsRichText(_ markdown: String) {
        let rich = MacWysiwygCodec.attributedString(fromMarkdown: markdown, baseFont: baseFont)
        insertText(rich, replacementRange: selectedRange())
        typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        onDidMutateRichText?(self)
    }

    func clearRichFormatting() -> Bool {
        guard let storage = textStorage else { return false }
        let ns = string as NSString
        let sel = selectedRange()
        let targetRange: NSRange = sel.length > 0
            ? sel
            : ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        guard targetRange.length > 0 else {
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            return false
        }

        let bodyAttrs = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        let rawSlice = ns.substring(with: targetRange)
        let strippedText = rawSlice
            .replacingOccurrences(of: "☐  ", with: "")
            .replacingOccurrences(of: "☑  ", with: "")
            .replacingOccurrences(of: "•  ", with: "")

        storage.beginEditing()
        if strippedText != rawSlice {
            storage.replaceCharacters(in: targetRange, with: NSAttributedString(string: strippedText, attributes: bodyAttrs))
        } else {
            storage.setAttributes(bodyAttrs, range: targetRange)
        }
        storage.endEditing()
        typingAttributes = bodyAttrs
        onDidMutateRichText?(self)
        return true
    }
}

/// Sleek Notepad++-grade macOS Line Numbers gutter (`View → Line Numbers`, ON by default).
/// Highlights the active cursor line number in accent color and auto-tracks smooth 120Hz scroll.
final class LineNumberRulerView: NSRulerView {
    weak var textView: NSTextView?

    init(textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 48
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let tv = textView,
              let lm = tv.layoutManager,
              let tc = tv.textContainer
        else { return }

        NSColor.controlBackgroundColor.withAlphaComponent(0.55).setFill()
        rect.fill()

        NSColor.separatorColor.withAlphaComponent(0.55).setFill()
        NSRect(x: bounds.maxX - 0.5, y: rect.minY, width: 0.5, height: rect.height).fill()

        let visibleRect = tv.visibleRect
        let glyphRange = lm.glyphRange(forBoundingRect: visibleRect, in: tc)
        let ns = tv.string as NSString
        let charRange = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        // Determine active line number for accent highlight
        let caretLoc = min(tv.selectedRange().location, ns.length)
        var activeLine = 1
        var c = 0
        while c < caretLoc {
            if ns.character(at: c) == 10 { activeLine += 1 }
            c += 1
        }

        var lineNumber = 1
        var idx = 0
        while idx < charRange.location && idx < ns.length {
            if ns.character(at: idx) == 10 { lineNumber += 1 }
            idx += 1
        }

        let normalFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        let activeFont = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        let normalAttrs: [NSAttributedString.Key: Any] = [
            .font: normalFont,
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]
        let activeAttrs: [NSAttributedString.Key: Any] = [
            .font: activeFont,
            .foregroundColor: NSColor.controlAccentColor,
        ]

        // Handle completely empty document so line "1" still renders cleanly
        if ns.length == 0 {
            let extra = lm.extraLineFragmentRect
            let h = extra.height > 0 ? extra.height : 20
            let y = tv.textContainerOrigin.y - visibleRect.minY
            NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
            NSRect(x: 0, y: y, width: ruleThickness - 0.5, height: h).fill()
            let label = "1" as NSString
            let size = label.size(withAttributes: activeAttrs)
            label.draw(at: NSPoint(x: ruleThickness - size.width - 10, y: y + (h - size.height) * 0.5), withAttributes: activeAttrs)
            return
        }

        var pos = charRange.location
        while pos <= NSMaxRange(charRange) && pos < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: pos, length: 0))
            let lineGlyphRange = lm.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            if lineGlyphRange.location < lm.numberOfGlyphs {
                let lineRect = lm.lineFragmentRect(forGlyphAt: lineGlyphRange.location, effectiveRange: nil, withoutAdditionalLayout: true)
                let y = lineRect.minY + tv.textContainerOrigin.y - visibleRect.minY
                let isCurrent = (lineNumber == activeLine)
                if isCurrent {
                    NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
                    NSRect(x: 0, y: y, width: ruleThickness - 0.5, height: lineRect.height).fill()
                }
                let attrs = isCurrent ? activeAttrs : normalAttrs
                let label = "\(lineNumber)" as NSString
                let size = label.size(withAttributes: attrs)
                label.draw(
                    at: NSPoint(x: ruleThickness - size.width - 10, y: y + (lineRect.height - size.height) * 0.5),
                    withAttributes: attrs
                )
            }
            lineNumber += 1
            let nextPos = NSMaxRange(lineRange)
            if nextPos <= pos { break }
            pos = nextPos
        }

        // Trailing empty line after a final '\n'
        if ns.length > 0 && ns.character(at: ns.length - 1) == 10 {
            let extra = lm.extraLineFragmentRect
            if extra.height > 0 {
                let y = extra.minY + tv.textContainerOrigin.y - visibleRect.minY
                let isCurrent = (lineNumber == activeLine)
                if isCurrent {
                    NSColor.controlAccentColor.withAlphaComponent(0.08).setFill()
                    NSRect(x: 0, y: y, width: ruleThickness - 0.5, height: extra.height).fill()
                }
                let attrs = isCurrent ? activeAttrs : normalAttrs
                let label = "\(lineNumber)" as NSString
                let size = label.size(withAttributes: attrs)
                label.draw(
                    at: NSPoint(x: ruleThickness - size.width - 10, y: y + (extra.height - size.height) * 0.5),
                    withAttributes: attrs
                )
            }
        }
    }
}
