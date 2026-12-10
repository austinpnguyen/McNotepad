import SwiftUI
import UIKit

final class NotepadEditorController: ObservableObject {
    weak var textView: UITextView?
    var baseFont: UIFont = UIFont.systemFont(ofSize: 17)
    var accentColor: UIColor = UIColor(red: 0.85, green: 0.47, blue: 0.02, alpha: 1.0)
    var onRichMutation: (() -> Void)?

    @Published var selectedRange: NSRange = NSRange(location: 0, length: 0)
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    @Published var isEditing: Bool = false

    func refreshUndoState() {
        canUndo = textView?.undoManager?.canUndo ?? false
        canRedo = textView?.undoManager?.canRedo ?? false
    }

    func undo() {
        textView?.undoManager?.undo()
        onRichMutation?()
        refreshUndoState()
    }

    func redo() {
        textView?.undoManager?.redo()
        onRichMutation?()
        refreshUndoState()
    }

    func insertText(_ string: String) {
        guard let tv = textView else { return }
        tv.insertText(string)
        onRichMutation?()
        refreshUndoState()
    }

    func insertMarkdownTemplate(_ markdown: String) {
        guard let tv = textView else { return }
        let rich = iOSWysiwygCodec.attributedString(fromMarkdown: markdown, baseFont: baseFont, accent: accentColor)
        let sel = tv.selectedRange
        tv.textStorage.beginEditing()
        tv.textStorage.replaceCharacters(in: sel, with: rich)
        tv.textStorage.endEditing()
        tv.selectedRange = NSRange(location: sel.location + rich.length, length: 0)
        tv.typingAttributes = iOSWysiwygCodec.bodyAttributes(baseFont: baseFont)
        tv.setNeedsDisplay()
        onRichMutation?()
        refreshUndoState()
    }

    func toggleTrait(_ trait: UIFontDescriptor.SymbolicTraits) {
        guard let tv = textView else { return }
        let sel = tv.selectedRange
        if sel.length == 0 {
            var attrs = tv.typingAttributes
            let cur = (attrs[.font] as? UIFont) ?? baseFont
            var traits = cur.fontDescriptor.symbolicTraits
            if traits.contains(trait) { traits.remove(trait) } else { traits.insert(trait) }
            if let desc = cur.fontDescriptor.withSymbolicTraits(traits) {
                attrs[.font] = UIFont(descriptor: desc, size: cur.pointSize)
                tv.typingAttributes = attrs
            }
            return
        }
        let firstFont = (tv.textStorage.attribute(.font, at: sel.location, effectiveRange: nil) as? UIFont) ?? baseFont
        let remove = firstFont.fontDescriptor.symbolicTraits.contains(trait)
        tv.textStorage.beginEditing()
        tv.textStorage.enumerateAttribute(.font, in: sel, options: []) { val, range, _ in
            let f = (val as? UIFont) ?? baseFont
            var traits = f.fontDescriptor.symbolicTraits
            if remove { traits.remove(trait) } else { traits.insert(trait) }
            if let desc = f.fontDescriptor.withSymbolicTraits(traits) {
                tv.textStorage.addAttribute(.font, value: UIFont(descriptor: desc, size: f.pointSize), range: range)
            }
        }
        tv.textStorage.endEditing()
        onRichMutation?()
    }

    func cycleHeadingOnCurrentLine() {
        guard let tv = textView else { return }
        let ns = (tv.text ?? "") as NSString
        let sel = tv.selectedRange
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let currentLevel: Int = (lineRange.length > 0)
            ? ((tv.textStorage.attribute(iOSWysiwygCodec.headingLevelKey, at: lineRange.location, effectiveRange: nil) as? Int) ?? 0)
            : ((tv.typingAttributes[iOSWysiwygCodec.headingLevelKey] as? Int) ?? 0)
        let nextLevel = (currentLevel + 1) % 4
        let attrs = nextLevel == 0
            ? iOSWysiwygCodec.bodyAttributes(baseFont: baseFont)
            : iOSWysiwygCodec.headingAttributes(level: nextLevel, baseFont: baseFont, accent: accentColor)

        if lineRange.length > 0 {
            tv.textStorage.beginEditing()
            tv.textStorage.setAttributes(attrs, range: lineRange)
            tv.textStorage.endEditing()
        }
        tv.typingAttributes = attrs
        tv.setNeedsDisplay()
        onRichMutation?()
    }

    func toggleChecklistOnCurrentLine() {
        guard let tv = textView else { return }
        let ns = (tv.text ?? "") as NSString
        let sel = tv.selectedRange
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let lineStr = ns.substring(with: lineRange)
        let hasNL = lineStr.hasSuffix("\n")
        let contentLen = hasNL ? max(0, lineRange.length - 1) : lineRange.length

        tv.textStorage.beginEditing()
        if lineStr.hasPrefix("☐  ") {
            let iconRange = NSRange(location: lineRange.location, length: 3)
            let bodyRange = NSRange(location: lineRange.location + 3, length: max(0, contentLen - 3))
            tv.textStorage.replaceCharacters(in: iconRange, with: NSAttributedString(string: "☑  ", attributes: iOSWysiwygCodec.checkboxPrefixAttributes(baseFont: baseFont)))
            tv.textStorage.addAttributes([
                .foregroundColor: UIColor.secondaryLabel,
                .strikethroughStyle: NSUnderlineStyle.single.rawValue,
                .strikethroughColor: UIColor.tertiaryLabel,
            ], range: bodyRange)
        } else if lineStr.hasPrefix("☑  ") {
            let iconRange = NSRange(location: lineRange.location, length: 3)
            let bodyRange = NSRange(location: lineRange.location + 3, length: max(0, contentLen - 3))
            tv.textStorage.replaceCharacters(in: iconRange, with: NSAttributedString(string: "☐  ", attributes: iOSWysiwygCodec.checkboxPrefixAttributes(baseFont: baseFont)))
            tv.textStorage.addAttributes([
                .foregroundColor: UIColor.label,
                .strikethroughStyle: 0,
            ], range: bodyRange)
        } else {
            let prefix = NSAttributedString(string: "☐  ", attributes: iOSWysiwygCodec.checkboxPrefixAttributes(baseFont: baseFont))
            tv.textStorage.insert(prefix, at: lineRange.location)
            tv.selectedRange = NSRange(location: sel.location + 3, length: sel.length)
        }
        tv.textStorage.endEditing()
        tv.typingAttributes = iOSWysiwygCodec.bodyAttributes(baseFont: baseFont)
        tv.setNeedsDisplay()
        onRichMutation?()
    }

    func selectAndScroll(to range: NSRange) {
        guard let tv = textView else { return }
        let maxLen = (tv.text as NSString?)?.length ?? 0
        let loc = min(max(0, range.location), maxLen)
        let len = min(max(0, range.length), maxLen - loc)
        let clamped = NSRange(location: loc, length: len)
        tv.selectedRange = clamped
        tv.scrollRangeToVisible(clamped)
        selectedRange = clamped
    }

    func dismissKeyboard() {
        textView?.resignFirstResponder()
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        isEditing = false
    }
}

/// Editorial Live WYSIWYG `UITextView` for iPhone:
/// - Draws whisper-subtle seamless Line Numbers gutter with active-line accent bar
/// - Draws Apple Notes / Things 3-style Retina circular vector checkboxes over `☐`/`☑`
/// - Scrolls content smoothly underneath floating Liquid Glass top/bottom controls!
final class LineNumberUITextView: UITextView {
    var showLineNumbers: Bool = true {
        didSet {
            if oldValue != showLineNumbers {
                updateGutterInset()
                setNeedsDisplay()
            }
        }
    }
    var isRawMarkdownMode: Bool = false
    var accentColor: UIColor = UIColor(red: 0.85, green: 0.47, blue: 0.02, alpha: 1.0)
    var editorBaseFont: UIFont = UIFont.systemFont(ofSize: 17)
    var topClearance: CGFloat = 68 {
        didSet {
            if abs(oldValue - topClearance) > 0.5 { updateGutterInset() }
        }
    }
    var onSanitizedPaste: (() -> Void)?

    let gutterWidth: CGFloat = 32

    static func makeTextKit1(frame: CGRect) -> LineNumberUITextView {
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: CGSize(width: max(200, frame.width), height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        layoutManager.addTextContainer(container)
        return LineNumberUITextView(frame: frame, textContainer: container)
    }

    /// Always sanitize pasted text so dark-mode web/chat/PDF copies never paste invisible white-on-white text.
    override func paste(_ sender: Any?) {
        guard let raw = UIPasteboard.general.string else {
            super.paste(sender)
            return
        }
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let sel = selectedRange
        if isRawMarkdownMode {
            let mono = UIFont.monospacedSystemFont(ofSize: max(12, editorBaseFont.pointSize - 1.5), weight: .regular)
            let attrs: [NSAttributedString.Key: Any] = [
                .font: mono,
                .foregroundColor: UIColor.label,
                .paragraphStyle: iOSWysiwygCodec.paragraphStyle(spacingAfter: 2),
            ]
            let attr = NSAttributedString(string: normalized, attributes: attrs)
            textStorage.beginEditing()
            textStorage.replaceCharacters(in: sel, with: attr)
            textStorage.endEditing()
            selectedRange = NSRange(location: sel.location + attr.length, length: 0)
            typingAttributes = attrs
        } else {
            let rich = iOSWysiwygCodec.attributedString(fromMarkdown: normalized, baseFont: editorBaseFont, accent: accentColor)
            textStorage.beginEditing()
            textStorage.replaceCharacters(in: sel, with: rich)
            textStorage.endEditing()
            selectedRange = NSRange(location: sel.location + rich.length, length: 0)
            typingAttributes = iOSWysiwygCodec.bodyAttributes(baseFont: editorBaseFont)
        }
        setNeedsDisplay()
        onSanitizedPaste?()
    }

    func updateGutterInset() {
        let leftInset: CGFloat = showLineNumbers ? (gutterWidth + 12) : 20
        let target = UIEdgeInsets(top: topClearance, left: leftInset, bottom: 96, right: 20)
        if textContainerInset != target {
            textContainerInset = target
        }
    }

    override func draw(_ rect: CGRect) {
        super.draw(rect)
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        let ns = (text ?? "") as NSString

        // 1. Draw Retina vector circular checkboxes in WYSIWYG mode
        if !isRawMarkdownMode && ns.length > 0 {
            drawVectorCheckboxes(in: ctx, ns: ns)
        }

        // 2. Draw whisper-subtle seamless Line Numbers gutter
        guard showLineNumbers else { return }
        drawLineNumberGutter(in: ctx, ns: ns)
    }

    private func drawVectorCheckboxes(in ctx: CGContext, ns: NSString) {
        let visibleRect = CGRect(x: 0, y: max(0, contentOffset.y - 40), width: bounds.width, height: bounds.height + 80)
        let glyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        ctx.saveGState()
        var pos = charRange.location
        while pos <= NSMaxRange(charRange) && pos < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: pos, length: 0))
            let lineStr = ns.substring(with: lineRange)
            let isUnchecked = lineStr.hasPrefix("☐  ")
            let isChecked = lineStr.hasPrefix("☑  ")
            if isUnchecked || isChecked {
                let gRange = layoutManager.glyphRange(forCharacterRange: NSRange(location: lineRange.location, length: 1), actualCharacterRange: nil)
                if gRange.location < layoutManager.numberOfGlyphs {
                    let bRect = layoutManager.boundingRect(forGlyphRange: gRange, in: textContainer)
                    let diameter = min(20.0, max(16.0, editorBaseFont.pointSize * 1.06))
                    let cx = bRect.minX + textContainerInset.left + diameter * 0.5
                    let cy = bRect.midY + textContainerInset.top
                    let circleRect = CGRect(
                        x: cx - diameter * 0.5,
                        y: cy - diameter * 0.5,
                        width: diameter,
                        height: diameter
                    )

                    if isChecked {
                        ctx.setFillColor(accentColor.cgColor)
                        ctx.fillEllipse(in: circleRect)

                        ctx.setStrokeColor(UIColor.white.cgColor)
                        ctx.setLineWidth(2.0)
                        ctx.setLineCap(.round)
                        ctx.setLineJoin(.round)
                        ctx.beginPath()
                        ctx.move(to: CGPoint(x: circleRect.minX + diameter * 0.27, y: circleRect.midY + diameter * 0.02))
                        ctx.addLine(to: CGPoint(x: circleRect.minX + diameter * 0.44, y: circleRect.midY + diameter * 0.20))
                        ctx.addLine(to: CGPoint(x: circleRect.minX + diameter * 0.74, y: circleRect.midY - diameter * 0.18))
                        ctx.strokePath()
                    } else {
                        ctx.setStrokeColor(UIColor.tertiaryLabel.withAlphaComponent(0.85).cgColor)
                        ctx.setLineWidth(1.65)
                        ctx.strokeEllipse(in: circleRect.insetBy(dx: 0.85, dy: 0.85))
                    }
                }
            }
            let nextPos = NSMaxRange(lineRange)
            if nextPos <= pos { break }
            pos = nextPos
        }
        ctx.restoreGState()
    }

    private func drawLineNumberGutter(in ctx: CGContext, ns: NSString) {
        let visibleTop = contentOffset.y
        let visibleHeight = max(bounds.height, contentSize.height)
        let gutterRect = CGRect(x: 0, y: min(0, visibleTop), width: gutterWidth, height: visibleHeight + abs(visibleTop) + 200)

        // Seamless paper background + ultra-hairline separator
        ctx.setFillColor(UIColor.systemBackground.cgColor)
        ctx.fill(gutterRect)

        ctx.setFillColor(UIColor.separator.withAlphaComponent(0.16).cgColor)
        ctx.fill(CGRect(x: gutterWidth - 0.5, y: gutterRect.minY, width: 0.5, height: gutterRect.height))

        let caretLoc = min(selectedRange.location, ns.length)
        var activeLine = 1
        var c = 0
        while c < caretLoc {
            if ns.character(at: c) == 10 { activeLine += 1 }
            c += 1
        }

        let normalAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
            .foregroundColor: UIColor.tertiaryLabel.withAlphaComponent(0.75),
        ]
        let activeAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: accentColor,
        ]

        if ns.length == 0 {
            drawActiveBar(in: ctx, y: textContainerInset.top, height: 22)
            let label = "1" as NSString
            let sz = label.size(withAttributes: activeAttrs)
            label.draw(at: CGPoint(x: gutterWidth - sz.width - 7, y: textContainerInset.top + (22 - sz.height) * 0.5), withAttributes: activeAttrs)
            return
        }

        let visibleRect = CGRect(x: 0, y: max(0, contentOffset.y - 40), width: bounds.width, height: bounds.height + 80)
        let glyphRange = layoutManager.glyphRange(forBoundingRect: visibleRect, in: textContainer)
        let charRange = layoutManager.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        var lineNumber = 1
        var idx = 0
        while idx < charRange.location && idx < ns.length {
            if ns.character(at: idx) == 10 { lineNumber += 1 }
            idx += 1
        }

        var pos = charRange.location
        while pos <= NSMaxRange(charRange) && pos < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: pos, length: 0))
            let lineGlyphRange = layoutManager.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            if lineGlyphRange.location < layoutManager.numberOfGlyphs {
                let lineRect = layoutManager.lineFragmentRect(forGlyphAt: lineGlyphRange.location, effectiveRange: nil, withoutAdditionalLayout: true)
                let y = lineRect.minY + textContainerInset.top
                let isCurrent = (lineNumber == activeLine)
                if isCurrent {
                    drawActiveBar(in: ctx, y: y, height: lineRect.height)
                }
                let attrs = isCurrent ? activeAttrs : normalAttrs
                let label = "\(lineNumber)" as NSString
                let sz = label.size(withAttributes: attrs)
                label.draw(at: CGPoint(x: gutterWidth - sz.width - 7, y: y + (lineRect.height - sz.height) * 0.5), withAttributes: attrs)
            }
            lineNumber += 1
            let nextPos = NSMaxRange(lineRange)
            if nextPos <= pos { break }
            pos = nextPos
        }

        if ns.length > 0 && ns.character(at: ns.length - 1) == 10 {
            let extra = layoutManager.extraLineFragmentRect
            if extra.height > 0 {
                let y = extra.minY + textContainerInset.top
                let isCurrent = (lineNumber == activeLine)
                if isCurrent {
                    drawActiveBar(in: ctx, y: y, height: extra.height)
                }
                let attrs = isCurrent ? activeAttrs : normalAttrs
                let label = "\(lineNumber)" as NSString
                let sz = label.size(withAttributes: attrs)
                label.draw(at: CGPoint(x: gutterWidth - sz.width - 7, y: y + (extra.height - sz.height) * 0.5), withAttributes: attrs)
            }
        }
    }

    private func drawActiveBar(in ctx: CGContext, y: CGFloat, height: CGFloat) {
        let barH = max(10, height - 6)
        let barRect = CGRect(x: 2.5, y: y + (height - barH) * 0.5, width: 2.5, height: barH)
        let path = UIBezierPath(roundedRect: barRect, cornerRadius: 1.25)
        ctx.setFillColor(accentColor.withAlphaComponent(0.9).cgColor)
        ctx.addPath(path.cgPath)
        ctx.fillPath()
    }
}

struct NotepadTextView: UIViewRepresentable {
    let tabID: UUID
    @Binding var text: String
    let isRawMarkdownMode: Bool
    let showLineNumbers: Bool
    let font: UIFont
    let accentColor: UIColor
    let topClearance: CGFloat
    let wordWrap: Bool
    let autoIndent: Bool
    let spellCheck: Bool
    let showKeyboardToolbar: Bool
    let findMatches: [NSRange]
    let activeMatchIndex: Int?
    @ObservedObject var controller: NotepadEditorController
    let onFindTapped: () -> Void
    let onTagPopupTapped: () -> Void
    let onSelectionChanged: (NSRange) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> LineNumberUITextView {
        let tv = LineNumberUITextView.makeTextKit1(frame: CGRect(x: 0, y: 0, width: 390, height: 700))
        tv.delegate = context.coordinator
        tv.onSanitizedPaste = { [weak coord = context.coordinator, weak tv] in
            guard let tv else { return }
            coord?.syncMarkdownFrom(tv)
        }
        tv.backgroundColor = .systemBackground
        tv.textColor = .label
        tv.tintColor = accentColor
        tv.allowsEditingTextAttributes = true
        tv.alwaysBounceVertical = true
        tv.keyboardDismissMode = .interactive
        tv.showLineNumbers = showLineNumbers
        tv.isRawMarkdownMode = isRawMarkdownMode
        tv.accentColor = accentColor
        tv.editorBaseFont = font
        tv.topClearance = topClearance
        tv.updateGutterInset()
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.smartInsertDeleteType = .no
        tv.autocapitalizationType = .sentences
        applyContent(to: tv, markdown: text, font: font, accent: accentColor, rawMode: isRawMarkdownMode)

        if showKeyboardToolbar {
            tv.inputAccessoryView = context.coordinator.accessoryToolbar
        }

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleCheckboxTap(_:)))
        tap.cancelsTouchesInView = false
        tv.addGestureRecognizer(tap)

        controller.textView = tv
        controller.baseFont = font
        controller.accentColor = accentColor
        controller.onRichMutation = { [weak coord = context.coordinator, weak tv] in
            guard let tv else { return }
            coord?.syncMarkdownFrom(tv)
        }
        context.coordinator.lastTabID = tabID
        context.coordinator.lastFont = font
        context.coordinator.lastAccent = accentColor
        context.coordinator.lastRawMode = isRawMarkdownMode
        context.coordinator.lastSyncedMarkdown = text
        return tv
    }

    func updateUIView(_ tv: LineNumberUITextView, context: Context) {
        context.coordinator.parent = self
        controller.textView = tv
        controller.baseFont = font
        controller.accentColor = accentColor
        tv.tintColor = accentColor
        tv.accentColor = accentColor
        tv.editorBaseFont = font
        tv.isRawMarkdownMode = isRawMarkdownMode
        tv.showLineNumbers = showLineNumbers
        tv.topClearance = topClearance
        tv.updateGutterInset()

        let switchedTab = context.coordinator.lastTabID != tabID
        let fontChanged = context.coordinator.lastFont != font
        let accentChanged = context.coordinator.lastAccent != accentColor
        let modeChanged = context.coordinator.lastRawMode != isRawMarkdownMode
        let externalTextChanged = text != context.coordinator.lastSyncedMarkdown

        if (switchedTab || fontChanged || accentChanged || modeChanged || externalTextChanged) && tv.markedTextRange == nil {
            let savedSel = tv.selectedRange
            context.coordinator.isProgrammaticUpdate = true
            applyContent(to: tv, markdown: text, font: font, accent: accentColor, rawMode: isRawMarkdownMode)
            let newLen = (tv.text as NSString?)?.length ?? 0
            tv.selectedRange = NSRange(location: min(savedSel.location, newLen), length: 0)
            if switchedTab {
                tv.undoManager?.removeAllActions()
            }
            context.coordinator.lastTabID = tabID
            context.coordinator.lastFont = font
            context.coordinator.lastAccent = accentColor
            context.coordinator.lastRawMode = isRawMarkdownMode
            context.coordinator.lastSyncedMarkdown = text
            context.coordinator.isProgrammaticUpdate = false
        }

        let spellType: UITextSpellCheckingType = spellCheck ? .yes : .no
        if tv.spellCheckingType != spellType {
            tv.spellCheckingType = spellType
            tv.autocorrectionType = spellCheck ? .default : .no
        }

        if wordWrap {
            tv.textContainer.widthTracksTextView = true
            tv.textContainer.size = CGSize(width: tv.bounds.width, height: CGFloat.greatestFiniteMagnitude)
        } else {
            tv.textContainer.widthTracksTextView = false
            tv.textContainer.size = CGSize(width: CGFloat(100_000), height: CGFloat.greatestFiniteMagnitude)
        }

        context.coordinator.accessoryToolbar.tintColor = accentColor
        let desiredAccessory = showKeyboardToolbar ? context.coordinator.accessoryToolbar : nil
        if tv.inputAccessoryView !== desiredAccessory {
            tv.inputAccessoryView = desiredAccessory
            tv.reloadInputViews()
        }

        if tv.markedTextRange == nil {
            context.coordinator.applyHighlightsIfNeeded(
                to: tv,
                matches: findMatches,
                activeIndex: activeMatchIndex
            )
        }
        tv.setNeedsDisplay()

        DispatchQueue.main.async {
            controller.refreshUndoState()
        }
    }

    private func applyContent(to tv: UITextView, markdown: String, font: UIFont, accent: UIColor, rawMode: Bool) {
        if rawMode {
            tv.allowsEditingTextAttributes = false
            let mono = UIFont.monospacedSystemFont(ofSize: max(12, font.pointSize - 1.5), weight: .regular)
            let rawAttrs: [NSAttributedString.Key: Any] = [
                .font: mono,
                .foregroundColor: UIColor.label,
                .paragraphStyle: iOSWysiwygCodec.paragraphStyle(spacingAfter: 2),
            ]
            tv.attributedText = NSAttributedString(string: markdown, attributes: rawAttrs)
            tv.typingAttributes = rawAttrs
        } else {
            tv.allowsEditingTextAttributes = true
            tv.attributedText = iOSWysiwygCodec.attributedString(fromMarkdown: markdown, baseFont: font, accent: accent)
            tv.typingAttributes = iOSWysiwygCodec.bodyAttributes(baseFont: font)
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: NotepadTextView
        var lastTabID: UUID?
        var lastFont: UIFont = UIFont.systemFont(ofSize: 17)
        var lastAccent: UIColor = UIColor(red: 0.85, green: 0.47, blue: 0.02, alpha: 1.0)
        var lastRawMode: Bool = false
        var lastSyncedMarkdown: String = ""
        var isProgrammaticUpdate = false
        private var lastHighlightSignature: Int = 0
        lazy var accessoryToolbar: UIToolbar = buildAccessoryToolbar()

        init(_ parent: NotepadTextView) {
            self.parent = parent
        }

        func syncMarkdownFrom(_ tv: UITextView) {
            guard !isProgrammaticUpdate else { return }
            let md = parent.isRawMarkdownMode
                ? (tv.text ?? "")
                : iOSWysiwygCodec.markdown(from: tv.attributedText, baseFontSize: parent.font.pointSize)
            lastSyncedMarkdown = md
            if parent.text != md {
                parent.text = md
            }
            parent.controller.selectedRange = tv.selectedRange
            parent.controller.refreshUndoState()
            parent.onSelectionChanged(tv.selectedRange)
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            DispatchQueue.main.async { self.parent.controller.isEditing = true }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            DispatchQueue.main.async { self.parent.controller.isEditing = false }
        }

        func textViewDidChange(_ textView: UITextView) {
            guard !isProgrammaticUpdate else { return }
            if !parent.isRawMarkdownMode {
                handleLiveShortcuts(in: textView)
            }
            syncMarkdownFrom(textView)
            textView.setNeedsDisplay()
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            let sel = textView.selectedRange
            parent.controller.selectedRange = sel
            parent.onSelectionChanged(sel)
            textView.setNeedsDisplay()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            scrollView.setNeedsDisplay()
        }

        @objc func handleCheckboxTap(_ recognizer: UITapGestureRecognizer) {
            guard !parent.isRawMarkdownMode, let tv = recognizer.view as? UITextView else { return }
            var location = recognizer.location(in: tv)
            location.x -= tv.textContainerInset.left
            location.y -= tv.textContainerInset.top
            let charIdx = tv.layoutManager.characterIndex(
                for: location,
                in: tv.textContainer,
                fractionOfDistanceBetweenInsertionPoints: nil
            )
            let ns = (tv.text ?? "") as NSString
            guard charIdx < ns.length else { return }
            let lineRange = ns.lineRange(for: NSRange(location: charIdx, length: 0))
            let offset = charIdx - lineRange.location
            let lineStr = ns.substring(with: lineRange)
            if offset <= 2 && (lineStr.hasPrefix("☐  ") || lineStr.hasPrefix("☑  ")) {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                tv.selectedRange = NSRange(location: lineRange.location, length: 0)
                parent.controller.toggleChecklistOnCurrentLine()
            }
        }

        private func handleLiveShortcuts(in tv: UITextView) {
            guard tv.markedTextRange == nil else { return }
            let sel = tv.selectedRange
            guard sel.length == 0 else { return }
            let ns = (tv.text ?? "") as NSString
            let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
            let prefixLen = sel.location - lineRange.location
            guard prefixLen >= 2 && prefixLen <= 4 else { return }
            let typed = ns.substring(with: NSRange(location: lineRange.location, length: prefixLen))
            let trig = NSRange(location: lineRange.location, length: prefixLen)

            switch typed {
            case "# ":
                tv.textStorage.replaceCharacters(in: trig, with: "")
                tv.typingAttributes = iOSWysiwygCodec.headingAttributes(level: 1, baseFont: parent.font, accent: parent.accentColor)
            case "## ":
                tv.textStorage.replaceCharacters(in: trig, with: "")
                tv.typingAttributes = iOSWysiwygCodec.headingAttributes(level: 2, baseFont: parent.font, accent: parent.accentColor)
            case "- ":
                tv.textStorage.replaceCharacters(in: trig, with: NSAttributedString(string: "•  ", attributes: iOSWysiwygCodec.bulletPrefixAttributes(baseFont: parent.font, accent: parent.accentColor)))
                tv.typingAttributes = iOSWysiwygCodec.bodyAttributes(baseFont: parent.font)
            case "[] ":
                tv.textStorage.replaceCharacters(in: trig, with: NSAttributedString(string: "☐  ", attributes: iOSWysiwygCodec.checkboxPrefixAttributes(baseFont: parent.font)))
                tv.typingAttributes = iOSWysiwygCodec.bodyAttributes(baseFont: parent.font)
            default:
                break
            }
        }

        func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
            if text == "\n" && !parent.isRawMarkdownMode {
                let ns = (textView.text ?? "") as NSString
                let lineRange = ns.lineRange(for: NSRange(location: min(range.location, ns.length), length: 0))
                let line = ns.substring(with: lineRange).trimmingCharacters(in: .newlines)

                if (textView.typingAttributes[iOSWysiwygCodec.headingLevelKey] as? Int) != nil {
                    let bodyAttrs = iOSWysiwygCodec.bodyAttributes(baseFont: parent.font)
                    textView.textStorage.replaceCharacters(in: range, with: NSAttributedString(string: "\n", attributes: bodyAttrs))
                    textView.selectedRange = NSRange(location: range.location + 1, length: 0)
                    textView.typingAttributes = bodyAttrs
                    syncMarkdownFrom(textView)
                    return false
                }

                if (line.hasPrefix("☐  ") || line.hasPrefix("☑  ")) && line.count > 3 {
                    let nextLine = NSMutableAttributedString(string: "\n", attributes: iOSWysiwygCodec.bodyAttributes(baseFont: parent.font))
                    nextLine.append(NSAttributedString(string: "☐  ", attributes: iOSWysiwygCodec.checkboxPrefixAttributes(baseFont: parent.font)))
                    textView.textStorage.replaceCharacters(in: range, with: nextLine)
                    textView.selectedRange = NSRange(location: range.location + nextLine.length, length: 0)
                    textView.typingAttributes = iOSWysiwygCodec.bodyAttributes(baseFont: parent.font)
                    textView.setNeedsDisplay()
                    syncMarkdownFrom(textView)
                    return false
                }
            }
            return true
        }

        func applyHighlightsIfNeeded(to tv: UITextView, matches: [NSRange], activeIndex: Int?) {
            var hasher = Hasher()
            hasher.combine(matches.count)
            hasher.combine(activeIndex)
            for m in matches.prefix(200) {
                hasher.combine(m.location)
                hasher.combine(m.length)
            }
            let sig = hasher.finalize()
            if sig == lastHighlightSignature && matches.isEmpty { return }
            lastHighlightSignature = sig

            let storage = tv.textStorage
            let fullRange = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.removeAttribute(.backgroundColor, range: fullRange)
            let normalHighlight = UIColor.systemYellow.withAlphaComponent(0.32)
            let activeHighlight = parent.accentColor.withAlphaComponent(0.45)
            for (idx, r) in matches.enumerated() {
                if r.location >= 0 && r.location + r.length <= storage.length {
                    storage.addAttribute(
                        .backgroundColor,
                        value: (idx == activeIndex) ? activeHighlight : normalHighlight,
                        range: r
                    )
                }
            }
            storage.endEditing()
        }

        func buildAccessoryToolbar() -> UIToolbar {
            let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 44))
            bar.barStyle = .default
            bar.isTranslucent = true
            bar.tintColor = parent.accentColor

            let tagBtn = UIBarButtonItem(image: UIImage(systemName: "sparkles"), style: .plain, target: self, action: #selector(handleTagPopup))
            let boldBtn = UIBarButtonItem(image: UIImage(systemName: "bold"), style: .plain, target: self, action: #selector(handleBold))
            let italicBtn = UIBarButtonItem(image: UIImage(systemName: "italic"), style: .plain, target: self, action: #selector(handleItalic))
            let headingBtn = UIBarButtonItem(image: UIImage(systemName: "textformat.size"), style: .plain, target: self, action: #selector(handleHeading))
            let checkBtn = UIBarButtonItem(image: UIImage(systemName: "checkmark.circle"), style: .plain, target: self, action: #selector(handleChecklist))
            let undoBtn = UIBarButtonItem(image: UIImage(systemName: "arrow.uturn.backward"), style: .plain, target: self, action: #selector(handleUndo))
            let redoBtn = UIBarButtonItem(image: UIImage(systemName: "arrow.uturn.forward"), style: .plain, target: self, action: #selector(handleRedo))
            let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
            let doneBtn = UIBarButtonItem(title: "Done", style: .done, target: self, action: #selector(handleDismiss))

            bar.items = [tagBtn, boldBtn, italicBtn, headingBtn, checkBtn, flex, undoBtn, redoBtn, doneBtn]
            bar.sizeToFit()
            return bar
        }

        @objc private func handleTagPopup() { parent.onTagPopupTapped() }
        @objc private func handleBold() { parent.controller.toggleTrait(.traitBold) }
        @objc private func handleItalic() { parent.controller.toggleTrait(.traitItalic) }
        @objc private func handleHeading() { parent.controller.cycleHeadingOnCurrentLine() }
        @objc private func handleChecklist() { parent.controller.toggleChecklistOnCurrentLine() }
        @objc private func handleUndo() { parent.controller.undo() }
        @objc private func handleRedo() { parent.controller.redo() }
        @objc private func handleDismiss() { parent.controller.dismissKeyboard() }
    }
}
