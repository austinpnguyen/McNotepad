import AppKit
import SwiftUI

/// Custom `NSScrollView` that continuously keeps the TextKit 1 `ProNotepadNSTextView` frame width,
/// optimal reading measure inset, and `NSTextContainer` width in perfect sync on every layout pass
/// (window resize, `NavigationSplitView` sidebar toggle, mode switch, and large paste).
final class EditorialTextScrollView: NSScrollView {
    var wordWrapEnabled: Bool = true
    var isRawMarkdownMode: Bool = false
    var showColumnRuler: Bool = false

    override func layout() {
        super.layout()
        syncDocumentGeometry()
    }

    func syncDocumentGeometry() {
        guard let tv = documentView as? ProNotepadNSTextView,
              let container = tv.textContainer
        else { return }

        let contentW = max(200, contentSize.width)
        let contentH = max(200, contentSize.height)

        // Optimal Editorial Reading Measure on wide screens in WYSIWYG mode;
        // precision left margin in Raw Markdown or when Column Ruler is shown.
        let horizontalInset: CGFloat
        if !isRawMarkdownMode && wordWrapEnabled && !showColumnRuler && contentW > 820 {
            horizontalInset = max(44, min(140, (contentW - 740) * 0.5))
        } else {
            horizontalInset = showColumnRuler ? 24 : 36
        }

        if abs(tv.textContainerInset.width - horizontalInset) > 0.5 || abs(tv.textContainerInset.height - 28) > 0.5 {
            tv.textContainerInset = NSSize(width: horizontalInset, height: 28)
        }

        hasHorizontalScroller = !wordWrapEnabled
        tv.isHorizontallyResizable = !wordWrapEnabled
        tv.minSize = NSSize(width: contentW, height: contentH)

        if wordWrapEnabled {
            let targetContainerW = max(120, contentW - horizontalInset * 2)
            container.widthTracksTextView = false
            if abs(container.containerSize.width - targetContainerW) > 0.5 || container.containerSize.height < 1_000_000 {
                container.containerSize = NSSize(width: targetContainerW, height: CGFloat.greatestFiniteMagnitude)
            }
            if abs(tv.frame.size.width - contentW) > 0.5 {
                var f = tv.frame
                f.size.width = contentW
                f.size.height = max(f.size.height, contentH)
                tv.frame = f
            }
        } else {
            container.widthTracksTextView = false
            container.containerSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            if tv.frame.size.width < contentW {
                var f = tv.frame
                f.size.width = contentW
                f.size.height = max(f.size.height, contentH)
                tv.frame = f
            }
        }

        verticalRulerView?.needsDisplay = true
    }
}

/// Editorial-grade single-pane Live WYSIWYG `NSTextView` for macOS:
/// - Explicit TextKit 1 stack from birth (zero TextKit 2 → 1 fallback blank-canvas glitches)
/// - Sanitizes pasted text (`⌘V`) so dark-mode HTML/RTF never pastes invisible white-on-white text
/// - Draws Apple Notes / Things 3-style Retina vector circular checkboxes directly over `☐`/`☑`
/// - Whisper-subtle, seamless Line Numbers gutter with active-line accent bar
struct MacTextView: NSViewRepresentable {
    let tabID: UUID
    let markdownText: String
    let externalRevision: Int
    let isRawMarkdownMode: Bool
    let font: NSFont
    let accentColor: NSColor
    let wordWrap: Bool
    let showLineNumbers: Bool
    let showColumnRuler: Bool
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

    func makeNSView(context: Context) -> EditorialTextScrollView {
        let scrollView = EditorialTextScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = !wordWrap
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder
        scrollView.drawsBackground = true
        scrollView.backgroundColor = .textBackgroundColor
        scrollView.wordWrapEnabled = wordWrap
        scrollView.isRawMarkdownMode = isRawMarkdownMode
        scrollView.showColumnRuler = showColumnRuler

        let textView = ProNotepadNSTextView.makeTextKit1(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        textView.delegate = context.coordinator
        textView.isRichText = !isRawMarkdownMode
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.usesFindBar = false
        textView.usesAdaptiveColorMappingForDarkAppearance = true
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = spellCheck
        textView.isContinuousSpellCheckingEnabled = spellCheck
        textView.drawsBackground = true
        textView.backgroundColor = .textBackgroundColor
        textView.textColor = .labelColor
        textView.insertionPointColor = accentColor
        textView.textContainerInset = NSSize(width: 44, height: 28)
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 200, height: 200)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = !wordWrap
        textView.baseFont = font
        textView.accentColor = accentColor
        textView.isRawMarkdownMode = isRawMarkdownMode
        textView.onDidMutateRichText = { [weak coord = context.coordinator] tv in
            coord?.syncMarkdownFromTextView(tv)
        }

        scrollView.documentView = textView
        applyDocumentContent(to: textView, markdown: markdownText, baseFont: font, accent: accentColor, rawMode: isRawMarkdownMode)

        let ruler = LineNumberRulerView(textView: textView)
        ruler.accentColor = accentColor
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

        scrollView.syncDocumentGeometry()

        context.coordinator.lastTabID = tabID
        context.coordinator.lastFont = font
        context.coordinator.lastAccent = accentColor
        context.coordinator.lastRawMode = isRawMarkdownMode
        context.coordinator.lastExternalRevision = externalRevision
        DispatchQueue.main.async {
            scrollView.syncDocumentGeometry()
            onTextViewReady(textView)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: EditorialTextScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scrollView.documentView as? ProNotepadNSTextView else { return }

        scrollView.wordWrapEnabled = wordWrap
        scrollView.isRawMarkdownMode = isRawMarkdownMode
        scrollView.showColumnRuler = showColumnRuler

        tv.baseFont = font
        tv.accentColor = accentColor
        tv.insertionPointColor = accentColor
        tv.isRawMarkdownMode = isRawMarkdownMode

        if let ruler = scrollView.verticalRulerView as? LineNumberRulerView {
            ruler.accentColor = accentColor
        }

        let switchedTab = context.coordinator.lastTabID != tabID
        let fontChanged = context.coordinator.lastFont != font
        let accentChanged = context.coordinator.lastAccent != accentColor
        let modeChanged = context.coordinator.lastRawMode != isRawMarkdownMode
        let externalChanged = context.coordinator.lastExternalRevision != externalRevision

        if switchedTab || fontChanged || accentChanged || modeChanged || externalChanged {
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
            applyDocumentContent(to: tv, markdown: mdSource, baseFont: font, accent: accentColor, rawMode: isRawMarkdownMode)
            let maxLen = (tv.string as NSString).length
            tv.setSelectedRange(NSRange(location: min(savedSel.location, maxLen), length: 0))
            if switchedTab {
                tv.undoManager?.removeAllActions()
            }
            context.coordinator.isProgrammaticUpdate = false
            context.coordinator.lastTabID = tabID
            context.coordinator.lastFont = font
            context.coordinator.lastAccent = accentColor
            context.coordinator.lastRawMode = isRawMarkdownMode
            context.coordinator.lastExternalRevision = externalRevision
        }

        tv.isContinuousSpellCheckingEnabled = spellCheck
        tv.isAutomaticSpellingCorrectionEnabled = spellCheck

        if scrollView.rulersVisible != showLineNumbers {
            scrollView.hasVerticalRuler = showLineNumbers
            scrollView.rulersVisible = showLineNumbers
        }

        scrollView.syncDocumentGeometry()
        if let tc = tv.textContainer {
            tv.layoutManager?.ensureLayout(for: tc)
        }
        scrollView.verticalRulerView?.needsDisplay = true
        tv.needsDisplay = true

        applyMatchHighlights(to: tv, matches: findMatches, activeIndex: activeMatchIndex)
        onTextViewReady(tv)
    }

    private func applyDocumentContent(to tv: ProNotepadNSTextView, markdown: String, baseFont: NSFont, accent: NSColor, rawMode: Bool) {
        if rawMode {
            tv.isRichText = false
            let monoFont = NSFont.monospacedSystemFont(ofSize: max(11.5, baseFont.pointSize - 0.5), weight: .regular)
            let rawAttrs: [NSAttributedString.Key: Any] = [
                .font: monoFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(spacingAfter: 2),
            ]
            tv.textStorage?.setAttributedString(NSAttributedString(string: markdown, attributes: rawAttrs))
            tv.textColor = .labelColor
            tv.typingAttributes = rawAttrs
        } else {
            tv.isRichText = true
            let attr = MacWysiwygCodec.attributedString(fromMarkdown: markdown, baseFont: baseFont, accent: accent)
            tv.textStorage?.setAttributedString(attr)
            tv.typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        }
        if let tc = tv.textContainer {
            tv.layoutManager?.ensureLayout(for: tc)
        }
        tv.sizeToFit()
        tv.needsDisplay = true
    }

    private func applyMatchHighlights(to tv: NSTextView, matches: [NSRange], activeIndex: Int?) {
        guard let lm = tv.layoutManager, let storage = tv.textStorage else { return }
        let fullRange = NSRange(location: 0, length: storage.length)
        lm.removeTemporaryAttribute(.backgroundColor, forCharacterRange: fullRange)
        guard !matches.isEmpty else { return }

        let normalBg = NSColor.systemYellow.withAlphaComponent(0.32)
        let activeBg = accentColor.withAlphaComponent(0.45)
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
        var lastAccent: NSColor = .controlAccentColor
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
            if let sv = tv.enclosingScrollView as? EditorialTextScrollView {
                sv.syncDocumentGeometry()
            }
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

/// Live WYSIWYG `NSTextView` built explicitly on TextKit 1 with sanitized paste (`⌘V`),
/// Retina CoreGraphics circular interactive checkboxes, pointing-hand hover feedback,
/// soft active-line highlight, and live Markdown shortcuts.
final class ProNotepadNSTextView: NSTextView {
    var baseFont: NSFont = NSFont.systemFont(ofSize: 15)
    var accentColor: NSColor = .controlAccentColor
    var isRawMarkdownMode: Bool = false
    var onDidMutateRichText: ((ProNotepadNSTextView) -> Void)?
    private var hoverTrackingArea: NSTrackingArea?
    private var hoveredCheckboxLocation: Int?

    static func makeTextKit1(frame: NSRect) -> ProNotepadNSTextView {
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(width: max(200, frame.width - 88), height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = false
        layoutManager.addTextContainer(container)
        return ProNotepadNSTextView(frame: frame, textContainer: container)
    }

    /// Always sanitize pasted text so dark-mode HTML/RTF (white text, dark backgrounds, foreign fonts)
    /// NEVER produces invisible white-on-white text in McNotepad.
    override func paste(_ sender: Any?) {
        let pb = NSPasteboard.general
        guard let raw = pb.string(forType: .string) else {
            super.pasteAsPlainText(sender)
            return
        }
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        if isRawMarkdownMode {
            let monoFont = NSFont.monospacedSystemFont(ofSize: max(11.5, baseFont.pointSize - 0.5), weight: .regular)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: monoFont,
                .foregroundColor: NSColor.labelColor,
                .paragraphStyle: MacWysiwygCodec.baseParagraphStyle(spacingAfter: 2),
            ]
            insertText(NSAttributedString(string: normalized, attributes: attrs), replacementRange: selectedRange())
        } else {
            let rich = MacWysiwygCodec.attributedString(fromMarkdown: normalized, baseFont: baseFont, accent: accentColor)
            insertText(rich, replacementRange: selectedRange())
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        }
        if let sv = enclosingScrollView as? EditorialTextScrollView {
            sv.syncDocumentGeometry()
        }
        needsDisplay = true
        onDidMutateRichText?(self)
    }

    override func pasteAsPlainText(_ sender: Any?) {
        paste(sender)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let existing = hoverTrackingArea {
            removeTrackingArea(existing)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .cursorUpdate, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    private func checkboxLineRange(at point: NSPoint) -> NSRange? {
        guard !isRawMarkdownMode, let lm = layoutManager, let tc = textContainer else { return nil }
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
            .insetBy(dx: -5, dy: -3)
        return boxRect.contains(containerPoint) ? lineRange : nil
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let hit = checkboxLineRange(at: point)
        let newLoc = hit?.location
        if newLoc != hoveredCheckboxLocation {
            hoveredCheckboxLocation = newLoc
            needsDisplay = true
        }
        if hit != nil {
            NSCursor.pointingHand.set()
            return
        }
        super.mouseMoved(with: event)
    }

    override func mouseExited(with event: NSEvent) {
        if hoveredCheckboxLocation != nil {
            hoveredCheckboxLocation = nil
            needsDisplay = true
        }
        super.mouseExited(with: event)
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
        accentColor.withAlphaComponent(0.032).setFill()
        highlightRect.fill()
    }

    /// Draws Apple Notes / Things 3-style Retina circular vector checkboxes over every visible `☐  ` / `☑  ` line!
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard !isRawMarkdownMode,
              let lm = layoutManager,
              let tc = textContainer,
              let ctx = NSGraphicsContext.current?.cgContext
        else { return }

        let containerDirty = dirtyRect.offsetBy(dx: -textContainerOrigin.x, dy: -textContainerOrigin.y)
        let glyphRange = lm.glyphRange(forBoundingRect: containerDirty, in: tc)
        let charRange = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)
        let ns = string as NSString
        guard ns.length > 0 else { return }

        ctx.saveGState()
        var pos = charRange.location
        while pos <= NSMaxRange(charRange) && pos < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: pos, length: 0))
            let lineStr = ns.substring(with: lineRange)
            let isUnchecked = lineStr.hasPrefix("☐  ")
            let isChecked = lineStr.hasPrefix("☑  ")
            if isUnchecked || isChecked {
                let gRange = lm.glyphRange(forCharacterRange: NSRange(location: lineRange.location, length: 1), actualCharacterRange: nil)
                if gRange.location < lm.numberOfGlyphs {
                    let bRect = lm.boundingRect(forGlyphRange: gRange, in: tc)
                    let diameter = min(17.5, max(14.0, baseFont.pointSize * 1.04))
                    let cx = bRect.minX + textContainerOrigin.x + diameter * 0.5 + 0.5
                    let cy = bRect.midY + textContainerOrigin.y - 0.5
                    let circleRect = CGRect(
                        x: cx - diameter * 0.5,
                        y: cy - diameter * 0.5,
                        width: diameter,
                        height: diameter
                    )
                    let isHovered = (hoveredCheckboxLocation == lineRange.location)

                    if isChecked {
                        ctx.setFillColor(accentColor.cgColor)
                        ctx.fillEllipse(in: circleRect)

                        ctx.setStrokeColor(NSColor.white.cgColor)
                        ctx.setLineWidth(1.85)
                        ctx.setLineCap(.round)
                        ctx.setLineJoin(.round)
                        ctx.beginPath()
                        ctx.move(to: CGPoint(x: circleRect.minX + diameter * 0.27, y: circleRect.midY + diameter * 0.02))
                        ctx.addLine(to: CGPoint(x: circleRect.minX + diameter * 0.44, y: circleRect.midY + diameter * 0.20))
                        ctx.addLine(to: CGPoint(x: circleRect.minX + diameter * 0.74, y: circleRect.midY - diameter * 0.18))
                        ctx.strokePath()
                    } else {
                        if isHovered {
                            ctx.setFillColor(accentColor.withAlphaComponent(0.12).cgColor)
                            ctx.fillEllipse(in: circleRect)
                        }
                        let stroke = isHovered ? accentColor : NSColor.tertiaryLabelColor.withAlphaComponent(0.85)
                        ctx.setStrokeColor(stroke.cgColor)
                        ctx.setLineWidth(1.55)
                        ctx.strokeEllipse(in: circleRect.insetBy(dx: 0.75, dy: 0.75))
                    }
                }
            }
            let nextPos = NSMaxRange(lineRange)
            if nextPos <= pos { break }
            pos = nextPos
        }
        ctx.restoreGState()
    }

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
            storage.replaceCharacters(in: iconRange, with: NSAttributedString(string: "☑  ", attributes: MacWysiwygCodec.checkboxPrefixAttributes(baseFont: baseFont)))
            storage.addAttributes([
                .foregroundColor: NSColor.secondaryLabelColor,
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .strikethroughColor: NSColor.tertiaryLabelColor,
            ], range: bodyRange)
        } else if lineStr.hasPrefix("☑  ") {
            storage.replaceCharacters(in: iconRange, with: NSAttributedString(string: "☐  ", attributes: MacWysiwygCodec.checkboxPrefixAttributes(baseFont: baseFont)))
            storage.addAttributes([
                .foregroundColor: NSColor.labelColor,
                .strikethroughStyle: 0,
            ], range: bodyRange)
        }
        storage.endEditing()
        needsDisplay = true
        onDidMutateRichText?(self)
    }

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
            storage.replaceCharacters(in: triggerRange, with: NSAttributedString(string: "•  ", attributes: MacWysiwygCodec.bulletPrefixAttributes(baseFont: baseFont, accent: accentColor)))
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        case "[] ":
            storage.replaceCharacters(in: triggerRange, with: NSAttributedString(string: "☐  ", attributes: MacWysiwygCodec.checkboxPrefixAttributes(baseFont: baseFont)))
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

        if cleanLine == "☐  " || cleanLine == "☑  " || cleanLine == "•  " {
            let delLen = line.hasSuffix("\n") ? lineRange.length - 1 : lineRange.length
            textStorage?.replaceCharacters(in: NSRange(location: lineRange.location, length: delLen), with: "")
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            onDidMutateRichText?(self)
            return true
        }

        let curAttrs = typingAttributes
        let isHeading = (curAttrs[MacWysiwygCodec.headingLevelKey] as? Int) != nil
        if isHeading {
            let bodyAttrs = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            insertText(NSAttributedString(string: "\n", attributes: bodyAttrs), replacementRange: sel)
            typingAttributes = bodyAttrs
            onDidMutateRichText?(self)
            return true
        }

        if cleanLine.hasPrefix("☐  ") || cleanLine.hasPrefix("☑  ") {
            let out = NSMutableAttributedString(string: "\n", attributes: MacWysiwygCodec.bodyAttributes(baseFont: baseFont))
            out.append(NSAttributedString(string: "☐  ", attributes: MacWysiwygCodec.checkboxPrefixAttributes(baseFont: baseFont)))
            insertText(out, replacementRange: sel)
            typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
            onDidMutateRichText?(self)
            return true
        }

        if cleanLine.hasPrefix("•  ") {
            let out = NSMutableAttributedString(string: "\n", attributes: MacWysiwygCodec.bodyAttributes(baseFont: baseFont))
            out.append(NSAttributedString(string: "•  ", attributes: MacWysiwygCodec.bulletPrefixAttributes(baseFont: baseFont, accent: accentColor)))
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
                attrs[.font] = MacWysiwygCodec.font(base: baseFont, scale: 0.91, monospace: true)
                attrs[.foregroundColor] = accentColor
                attrs[.backgroundColor] = accentColor.withAlphaComponent(0.085)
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
                .font: MacWysiwygCodec.font(base: baseFont, scale: 0.91, monospace: true),
                .foregroundColor: accentColor,
                .backgroundColor: accentColor.withAlphaComponent(0.085),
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
            : MacWysiwygCodec.headingAttributes(level: level, baseFont: baseFont, accent: accentColor)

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
        let prefix = NSAttributedString(string: "☐  ", attributes: MacWysiwygCodec.checkboxPrefixAttributes(baseFont: baseFont))
        storage.insert(prefix, at: lineRange.location)
        storage.endEditing()
        setSelectedRange(NSRange(location: sel.location + 3, length: sel.length))
        typingAttributes = MacWysiwygCodec.bodyAttributes(baseFont: baseFont)
        needsDisplay = true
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
            let prefix = NSAttributedString(string: "•  ", attributes: MacWysiwygCodec.bulletPrefixAttributes(baseFont: baseFont, accent: accentColor))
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
        p.lineHeightMultiple = 1.50
        p.firstLineHeadIndent = 16
        p.headIndent = 16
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
        attrs[.foregroundColor] = accentColor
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
        let rich = MacWysiwygCodec.attributedString(fromMarkdown: markdown, baseFont: baseFont, accent: accentColor)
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

/// Whisper-subtle CotEditor / Nova-grade Line Numbers gutter:
/// blends seamlessly into the canvas with no heavy gray box, highlights the active line with an accent bar.
final class LineNumberRulerView: NSRulerView {
    weak var textView: NSTextView?
    var accentColor: NSColor = .controlAccentColor

    init(textView: NSTextView) {
        self.textView = textView
        super.init(scrollView: textView.enclosingScrollView, orientation: .verticalRuler)
        clientView = textView
        ruleThickness = 44
    }

    required init(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let tv = textView,
              let lm = tv.layoutManager,
              let tc = tv.textContainer
        else { return }

        NSColor.textBackgroundColor.setFill()
        rect.fill()

        NSColor.separatorColor.withAlphaComponent(0.16).setFill()
        NSRect(x: bounds.maxX - 0.5, y: rect.minY, width: 0.5, height: rect.height).fill()

        let visibleRect = tv.visibleRect
        let glyphRange = lm.glyphRange(forBoundingRect: visibleRect, in: tc)
        let ns = tv.string as NSString
        let charRange = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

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

        let normalFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        let activeFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        let normalAttrs: [NSAttributedString.Key: Any] = [
            .font: normalFont,
            .foregroundColor: NSColor.quaternaryLabelColor.blended(withFraction: 0.35, of: .secondaryLabelColor) ?? NSColor.tertiaryLabelColor,
        ]
        let activeAttrs: [NSAttributedString.Key: Any] = [
            .font: activeFont,
            .foregroundColor: accentColor,
        ]

        if ns.length == 0 {
            let extra = lm.extraLineFragmentRect
            let h = extra.height > 0 ? extra.height : 22
            let y = tv.textContainerOrigin.y - visibleRect.minY
            drawActivePill(y: y, height: h)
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
                    drawActivePill(y: y, height: lineRect.height)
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

        if ns.length > 0 && ns.character(at: ns.length - 1) == 10 {
            let extra = lm.extraLineFragmentRect
            if extra.height > 0 {
                let y = extra.minY + tv.textContainerOrigin.y - visibleRect.minY
                let isCurrent = (lineNumber == activeLine)
                if isCurrent {
                    drawActivePill(y: y, height: extra.height)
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

    private func drawActivePill(y: CGFloat, height: CGFloat) {
        let barH = max(10, height - 6)
        let barRect = NSRect(x: 3, y: y + (height - barH) * 0.5, width: 2.5, height: barH)
        let path = NSBezierPath(roundedRect: barRect, xRadius: 1.25, yRadius: 1.25)
        accentColor.withAlphaComponent(0.85).setFill()
        path.fill()
    }
}
