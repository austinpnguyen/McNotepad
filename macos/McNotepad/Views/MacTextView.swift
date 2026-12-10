import AppKit
import SwiftUI

/// Native AppKit `NSTextView` wrapped for SwiftUI:
/// - True Apple CoreText typography & 120Hz ProMotion smooth inertial scrolling
/// - Native Vietnamese Telex/VNI IME, Dictation, Services, Spell Check & Print
/// - Live Find & Replace match highlighting via `NSLayoutManager` temporary attributes (zero Undo pollution)
/// - Optional sleek Line Numbers gutter (`NSRulerView`)
struct MacTextView: NSViewRepresentable {
    let tabID: UUID
    @Binding var text: String
    let font: NSFont
    let wordWrap: Bool
    let showLineNumbers: Bool
    let autoIndent: Bool
    let spellCheck: Bool
    let findMatches: [NSRange]
    let activeMatchIndex: Int?
    let onTextViewReady: (NSTextView) -> Void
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
        textView.isRichText = false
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
        textView.textContainerInset = NSSize(width: 30, height: 22)
        textView.autoresizingMask = [.width]
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = !wordWrap

        applyTypography(to: textView, font: font)
        textView.string = text

        scrollView.documentView = textView

        let ruler = LineNumberRulerView(textView: textView)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = showLineNumbers
        scrollView.rulersVisible = showLineNumbers

        context.coordinator.lastTabID = tabID
        context.coordinator.textView = textView
        DispatchQueue.main.async {
            onTextViewReady(textView)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let tv = scrollView.documentView as? ProNotepadNSTextView else { return }

        let switchedTab = context.coordinator.lastTabID != tabID
        if switchedTab {
            context.coordinator.lastTabID = tabID
            tv.undoManager?.removeAllActions()
        }

        // Sync font & generous paragraph spacing
        if tv.font != font {
            applyTypography(to: tv, font: font)
        }

        // Sync Word Wrap
        scrollView.hasHorizontalScroller = !wordWrap
        tv.isHorizontallyResizable = !wordWrap
        if let container = tv.textContainer {
            if wordWrap {
                container.widthTracksTextView = true
                container.containerSize = NSSize(
                    width: max(100, scrollView.contentSize.width - 60),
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

        // Sync Spell Check
        tv.isContinuousSpellCheckingEnabled = spellCheck
        tv.isAutomaticSpellingCorrectionEnabled = spellCheck

        // Sync Line Numbers gutter
        if scrollView.rulersVisible != showLineNumbers {
            scrollView.hasVerticalRuler = showLineNumbers
            scrollView.rulersVisible = showLineNumbers
        }
        scrollView.verticalRulerView?.needsDisplay = true

        // Sync text only when externally updated (tab switch, format, iCloud sync, replace)
        if tv.string != text && !tv.hasMarkedText() {
            let saved = tv.selectedRange()
            tv.string = text
            let len = (text as NSString).length
            let loc = min(saved.location, len)
            tv.setSelectedRange(NSRange(location: loc, length: 0))
            applyTypography(to: tv, font: font)
        }

        // Apply non-destructive Find & Replace match highlights via NSLayoutManager
        applyMatchHighlights(to: tv, matches: findMatches, activeIndex: activeMatchIndex)
        onTextViewReady(tv)
    }

    private func applyTypography(to tv: NSTextView, font: NSFont) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.48
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.labelColor,
            .paragraphStyle: paragraph,
        ]
        tv.font = font
        tv.typingAttributes = attrs
        if let storage = tv.textStorage, storage.length > 0 {
            storage.beginEditing()
            storage.addAttributes(attrs, range: NSRange(location: 0, length: storage.length))
            storage.endEditing()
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
        weak var textView: NSTextView?

        init(_ parent: MacTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let updated = tv.string
            if parent.text != updated {
                parent.text = updated
            }
            parent.onSelectionChange(tv.selectedRange())
            tv.enclosingScrollView?.verticalRulerView?.needsDisplay = true
            tv.needsDisplay = true
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            parent.onSelectionChange(tv.selectedRange())
            tv.enclosingScrollView?.verticalRulerView?.needsDisplay = true
            tv.needsDisplay = true
        }

        func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            if parent.autoIndent && commandSelector == #selector(NSResponder.insertNewline(_:)) {
                let ns = textView.string as NSString
                let sel = textView.selectedRange()
                let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
                let line = ns.substring(with: lineRange)
                var prefix = ""
                for ch in line {
                    if ch == " " || ch == "\t" {
                        prefix.append(ch)
                    } else {
                        break
                    }
                }
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if (trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("- [x] ")) && trimmed.count > 6 {
                    prefix += "- [ ] "
                }
                if !prefix.isEmpty {
                    textView.insertText("\n" + prefix, replacementRange: sel)
                    return true
                }
            }
            return false
        }
    }
}

/// Custom `NSTextView` subclass that paints a subtle, calm active-line highlight just like pro Mac editors.
final class ProNotepadNSTextView: NSTextView {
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
        if lineRect.height == 0 {
            lineRect = lm.extraLineFragmentRect
        }
        guard lineRect.height > 0 else { return }

        let highlightRect = NSRect(
            x: 0,
            y: lineRect.origin.y + textContainerOrigin.y,
            width: bounds.width,
            height: lineRect.height
        )
        NSColor.controlAccentColor.withAlphaComponent(0.055).setFill()
        highlightRect.fill()
    }
}

/// Sleek macOS-native Line Numbers ruler gutter (`View → Line Numbers`).
final class LineNumberRulerView: NSRulerView {
    weak var textView: NSTextView?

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

        NSColor.controlBackgroundColor.withAlphaComponent(0.45).setFill()
        rect.fill()

        NSColor.separatorColor.withAlphaComponent(0.45).setFill()
        NSRect(x: bounds.maxX - 0.5, y: rect.minY, width: 0.5, height: rect.height).fill()

        let visibleRect = tv.visibleRect
        let glyphRange = lm.glyphRange(forBoundingRect: visibleRect, in: tc)
        let ns = tv.string as NSString
        let charRange = lm.characterRange(forGlyphRange: glyphRange, actualGlyphRange: nil)

        var lineNumber = 1
        var idx = 0
        while idx < charRange.location && idx < ns.length {
            if ns.character(at: idx) == 10 { lineNumber += 1 }
            idx += 1
        }

        let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]

        var pos = charRange.location
        while pos <= NSMaxRange(charRange) && pos <= ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: min(pos, max(0, ns.length - 1)), length: 0))
            let lineGlyphRange = lm.glyphRange(forCharacterRange: lineRange, actualCharacterRange: nil)
            let lineRect = lm.lineFragmentRect(forGlyphAt: lineGlyphRange.location, effectiveRange: nil, withoutAdditionalLayout: true)
            let y = lineRect.minY + tv.textContainerOrigin.y - visibleRect.minY
            let label = "\(lineNumber)" as NSString
            let size = label.size(withAttributes: attrs)
            label.draw(
                at: NSPoint(x: ruleThickness - size.width - 10, y: y + (lineRect.height - size.height) * 0.5),
                withAttributes: attrs
            )
            lineNumber += 1
            if NSMaxRange(lineRange) <= pos { break }
            pos = NSMaxRange(lineRange)
            if pos >= ns.length { break }
        }
    }
}
