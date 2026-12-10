import SwiftUI
import UIKit

final class NotepadEditorController: ObservableObject {
    weak var textView: UITextView?
    @Published var selectedRange: NSRange = NSRange(location: 0, length: 0)
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false

    func refreshUndoState() {
        canUndo = textView?.undoManager?.canUndo ?? false
        canRedo = textView?.undoManager?.canRedo ?? false
    }

    func undo() {
        textView?.undoManager?.undo()
        refreshUndoState()
    }

    func redo() {
        textView?.undoManager?.redo()
        refreshUndoState()
    }

    func insertText(_ string: String) {
        guard let tv = textView else { return }
        tv.insertText(string)
        refreshUndoState()
    }

    func toggleWrapSelection(marker: String, placeholder: String) {
        guard let tv = textView else { return }
        let ns = (tv.text ?? "") as NSString
        let sel = tv.selectedRange
        let selected = sel.length > 0 ? ns.substring(with: sel) : ""

        if sel.length == 0 {
            let wrapped = "\(marker)\(placeholder)\(marker)"
            tv.insertText(wrapped)
            let start = sel.location + (marker as NSString).length
            tv.selectedRange = NSRange(location: start, length: (placeholder as NSString).length)
        } else if selected.hasPrefix(marker) && selected.hasSuffix(marker) && selected.count >= marker.count * 2 {
            let inner = String(selected.dropFirst(marker.count).dropLast(marker.count))
            if let startPos = tv.position(from: tv.beginningOfDocument, offset: sel.location),
               let endPos = tv.position(from: startPos, offset: sel.length),
               let textRange = tv.textRange(from: startPos, to: endPos)
            {
                tv.replace(textRange, withText: inner)
                tv.selectedRange = NSRange(location: sel.location, length: (inner as NSString).length)
            }
        } else {
            let wrapped = "\(marker)\(selected)\(marker)"
            if let startPos = tv.position(from: tv.beginningOfDocument, offset: sel.location),
               let endPos = tv.position(from: startPos, offset: sel.length),
               let textRange = tv.textRange(from: startPos, to: endPos)
            {
                tv.replace(textRange, withText: wrapped)
                let start = sel.location + (marker as NSString).length
                tv.selectedRange = NSRange(location: start, length: (selected as NSString).length)
            }
        }
        refreshUndoState()
    }

    func cycleHeadingOnCurrentLine() {
        guard let tv = textView else { return }
        let ns = (tv.text ?? "") as NSString
        let sel = tv.selectedRange
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let lineText = ns.substring(with: lineRange)

        let replacement: String
        if lineText.hasPrefix("### ") {
            replacement = String(lineText.dropFirst(4))
        } else if lineText.hasPrefix("## ") {
            replacement = "### " + lineText.dropFirst(3)
        } else if lineText.hasPrefix("# ") {
            replacement = "## " + lineText.dropFirst(2)
        } else {
            replacement = "# " + lineText
        }

        if let startPos = tv.position(from: tv.beginningOfDocument, offset: lineRange.location),
           let endPos = tv.position(from: startPos, offset: lineRange.length),
           let textRange = tv.textRange(from: startPos, to: endPos)
        {
            tv.replace(textRange, withText: replacement)
            refreshUndoState()
        }
    }

    func toggleChecklistOnCurrentLine() {
        guard let tv = textView else { return }
        let ns = (tv.text ?? "") as NSString
        let sel = tv.selectedRange
        let lineRange = ns.lineRange(for: NSRange(location: min(sel.location, ns.length), length: 0))
        let lineText = ns.substring(with: lineRange)

        let replacement: String
        if lineText.hasPrefix("- [ ] ") {
            replacement = "- [x] " + lineText.dropFirst(6)
        } else if lineText.hasPrefix("- [x] ") || lineText.hasPrefix("- [X] ") {
            replacement = String(lineText.dropFirst(6))
        } else {
            replacement = "- [ ] " + lineText
        }

        if let startPos = tv.position(from: tv.beginningOfDocument, offset: lineRange.location),
           let endPos = tv.position(from: startPos, offset: lineRange.length),
           let textRange = tv.textRange(from: startPos, to: endPos)
        {
            tv.replace(textRange, withText: replacement)
            refreshUndoState()
        }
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
    }
}

struct NotepadTextView: UIViewRepresentable {
    let tabID: UUID
    @Binding var text: String
    let font: UIFont
    let wordWrap: Bool
    let autoIndent: Bool
    let spellCheck: Bool
    let showKeyboardToolbar: Bool
    let findMatches: [NSRange]
    let activeMatchIndex: Int?
    @ObservedObject var controller: NotepadEditorController
    let onFindTapped: () -> Void
    let onSelectionChanged: (NSRange) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        tv.backgroundColor = .systemBackground
        tv.textColor = .label
        tv.font = font
        tv.alwaysBounceVertical = true
        tv.keyboardDismissMode = .interactive
        tv.textContainerInset = UIEdgeInsets(top: 12, left: 10, bottom: 28, right: 10)
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.smartInsertDeleteType = .no
        tv.autocapitalizationType = .sentences
        tv.text = text

        if showKeyboardToolbar {
            tv.inputAccessoryView = context.coordinator.buildAccessoryToolbar()
        }

        controller.textView = tv
        context.coordinator.lastTabID = tabID
        return tv
    }

    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        controller.textView = tv

        let switchedTab = context.coordinator.lastTabID != tabID
        if switchedTab {
            context.coordinator.lastTabID = tabID
            tv.undoManager?.removeAllActions()
        }

        if tv.font != font {
            tv.font = font
        }

        let spellType: UITextSpellCheckingType = spellCheck ? .yes : .no
        if tv.spellCheckingType != spellType {
            tv.spellCheckingType = spellType
            tv.autocorrectionType = spellCheck ? .default : .no
        }

        // Word wrap ON vs OFF (horizontal scroll container width)
        if wordWrap {
            tv.textContainer.widthTracksTextView = true
            tv.textContainer.size = CGSize(width: tv.bounds.width, height: CGFloat.greatestFiniteMagnitude)
            tv.isScrollEnabled = true
        } else {
            tv.textContainer.widthTracksTextView = false
            tv.textContainer.size = CGSize(width: CGFloat(100_000), height: CGFloat.greatestFiniteMagnitude)
            tv.isScrollEnabled = true
        }

        let desiredAccessory = showKeyboardToolbar ? context.coordinator.accessoryToolbar : nil
        if tv.inputAccessoryView !== desiredAccessory {
            tv.inputAccessoryView = desiredAccessory
            tv.reloadInputViews()
        }

        // Sync text only when externally modified (e.g., tab switch, Replace All, import)
        if tv.text != text && tv.markedTextRange == nil {
            let savedSel = tv.selectedRange
            tv.text = text
            let newLen = (text as NSString).length
            if switchedTab {
                tv.selectedRange = NSRange(location: min(savedSel.location, newLen), length: 0)
            } else {
                let loc = min(savedSel.location, newLen)
                tv.selectedRange = NSRange(location: loc, length: 0)
            }
        }

        // Apply Find match background highlights cleanly without disturbing IME composition
        if tv.markedTextRange == nil {
            context.coordinator.applyHighlightsIfNeeded(
                to: tv,
                matches: findMatches,
                activeIndex: activeMatchIndex
            )
        }

        DispatchQueue.main.async {
            controller.refreshUndoState()
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: NotepadTextView
        var lastTabID: UUID?
        private var lastHighlightSignature: Int = 0
        lazy var accessoryToolbar: UIToolbar = buildAccessoryToolbar()

        init(_ parent: NotepadTextView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: UITextView) {
            let updated = textView.text ?? ""
            if parent.text != updated {
                parent.text = updated
            }
            parent.controller.selectedRange = textView.selectedRange
            parent.controller.refreshUndoState()
            parent.onSelectionChanged(textView.selectedRange)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            let sel = textView.selectedRange
            parent.controller.selectedRange = sel
            parent.onSelectionChanged(sel)
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText text: String
        ) -> Bool {
            // Auto-indent on Enter
            if parent.autoIndent && text == "\n" {
                let ns = (textView.text ?? "") as NSString
                let lineRange = ns.lineRange(for: NSRange(location: min(range.location, ns.length), length: 0))
                let line = ns.substring(with: lineRange)
                var prefix = ""
                for ch in line {
                    if ch == " " || ch == "\t" {
                        prefix.append(ch)
                    } else {
                        break
                    }
                }
                // Continue checklist automatically if current line is a non-empty checklist item!
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if (trimmed.hasPrefix("- [ ] ") || trimmed.hasPrefix("- [x] ")) && trimmed.count > 6 {
                    prefix += "- [ ] "
                }
                if !prefix.isEmpty {
                    textView.insertText("\n" + prefix)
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
            if sig == lastHighlightSignature && matches.isEmpty {
                return
            }
            lastHighlightSignature = sig

            let storage = tv.textStorage
            let fullRange = NSRange(location: 0, length: storage.length)
            storage.beginEditing()
            storage.removeAttribute(.backgroundColor, range: fullRange)
            let normalHighlight = UIColor.systemYellow.withAlphaComponent(0.35)
            let activeHighlight = UIColor.systemOrange.withAlphaComponent(0.65)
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
            let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 42))
            bar.barStyle = .default
            bar.isTranslucent = true

            let boldBtn = UIBarButtonItem(
                image: UIImage(systemName: "bold"),
                style: .plain,
                target: self,
                action: #selector(handleBold)
            )
            let italicBtn = UIBarButtonItem(
                image: UIImage(systemName: "italic"),
                style: .plain,
                target: self,
                action: #selector(handleItalic)
            )
            let headingBtn = UIBarButtonItem(
                title: "H",
                style: .plain,
                target: self,
                action: #selector(handleHeading)
            )
            let checkBtn = UIBarButtonItem(
                image: UIImage(systemName: "checklist"),
                style: .plain,
                target: self,
                action: #selector(handleChecklist)
            )
            let bulletBtn = UIBarButtonItem(
                image: UIImage(systemName: "list.bullet"),
                style: .plain,
                target: self,
                action: #selector(handleBullet)
            )
            let timeBtn = UIBarButtonItem(
                image: UIImage(systemName: "clock"),
                style: .plain,
                target: self,
                action: #selector(handleTimestamp)
            )
            let undoBtn = UIBarButtonItem(
                image: UIImage(systemName: "arrow.uturn.backward"),
                style: .plain,
                target: self,
                action: #selector(handleUndo)
            )
            let redoBtn = UIBarButtonItem(
                image: UIImage(systemName: "arrow.uturn.forward"),
                style: .plain,
                target: self,
                action: #selector(handleRedo)
            )
            let findBtn = UIBarButtonItem(
                image: UIImage(systemName: "magnifyingglass"),
                style: .plain,
                target: self,
                action: #selector(handleFind)
            )
            let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
            let doneBtn = UIBarButtonItem(
                image: UIImage(systemName: "keyboard.chevron.compact.down"),
                style: .plain,
                target: self,
                action: #selector(handleDismiss)
            )

            bar.items = [boldBtn, italicBtn, headingBtn, checkBtn, bulletBtn, timeBtn, flex, undoBtn, redoBtn, findBtn, doneBtn]
            bar.sizeToFit()
            return bar
        }

        @objc private func handleBold() { parent.controller.toggleWrapSelection(marker: "**", placeholder: "bold") }
        @objc private func handleItalic() { parent.controller.toggleWrapSelection(marker: "*", placeholder: "italic") }
        @objc private func handleHeading() { parent.controller.cycleHeadingOnCurrentLine() }
        @objc private func handleChecklist() { parent.controller.toggleChecklistOnCurrentLine() }
        @objc private func handleBullet() { parent.controller.insertText("- ") }
        @objc private func handleTimestamp() { parent.controller.insertText(NoteTab.currentTimestampString()) }
        @objc private func handleUndo() { parent.controller.undo() }
        @objc private func handleRedo() { parent.controller.redo() }
        @objc private func handleFind() { parent.onFindTapped() }
        @objc private func handleDismiss() { parent.controller.dismissKeyboard() }
    }
}
