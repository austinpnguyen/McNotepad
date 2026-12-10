import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var store: NoteStore
    @StateObject private var editorController = NotepadEditorController()
    @State private var findState = FindReplaceState()
    @State private var showSettings = false
    @State private var showSearchAll = false
    @State private var showTagPopup = false
    @State private var isRawMarkdownMode = false
    @State private var showGoToLine = false
    @State private var goToLineText = ""
    @State private var renameTarget: NoteTab?
    @State private var renameText = ""
    @State private var showImporter = false
    @State private var shareItem: ShareFileItem?

    var body: some View {
        HStack(spacing: 0) {
            // LEFT-SIDE TAB RAIL (Signature iPhone Notes replacement layout!)
            if store.railMode != .hidden {
                LeftTabRailView(
                    store: store,
                    onOpenSettings: { showSettings = true },
                    onOpenSearchAll: { showSearchAll = true },
                    onRenameRequest: { tab in
                        renameTarget = tab
                        renameText = tab.customTitle ?? tab.displayTitle
                    },
                    onExportRequest: { tab in
                        if let url = store.exportURL(for: tab) {
                            shareItem = ShareFileItem(url: url)
                        }
                    }
                )
                .transition(.move(edge: .leading))
            }

            // MAIN NOTEPAD EDITOR COLUMN
            VStack(spacing: 0) {
                topToolbar

                if findState.isPresented {
                    FindReplaceBar(
                        state: $findState,
                        onFindNext: findNext,
                        onFindPrev: findPrev,
                        onReplaceOne: replaceCurrentMatch,
                        onReplaceAll: replaceAllMatches,
                        onClose: {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                findState.isPresented = false
                                findState.matches = []
                                findState.activeMatchIndex = nil
                            }
                        }
                    )
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                if let tab = store.activeTab {
                    let contentBinding = Binding<String>(
                        get: { store.activeTab?.content ?? "" },
                        set: { newValue in
                            store.updateContent(for: tab.id, content: newValue)
                            if findState.isPresented {
                                findState.recomputeMatches(in: newValue)
                            }
                        }
                    )

                    NotepadTextView(
                        tabID: tab.id,
                        text: contentBinding,
                        isRawMarkdownMode: isRawMarkdownMode,
                        showLineNumbers: store.settings.showLineNumbers,
                        font: store.settings.font.uiFont(size: store.settings.effectiveFontSize),
                        wordWrap: store.settings.wordWrap,
                        autoIndent: store.settings.autoIndent,
                        spellCheck: store.settings.spellCheck,
                        showKeyboardToolbar: store.settings.showKeyboardToolbar,
                        findMatches: findState.matches,
                        activeMatchIndex: findState.activeMatchIndex,
                        controller: editorController,
                        onFindTapped: {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                findState.isPresented.toggle()
                                if findState.isPresented, let text = store.activeTab?.content {
                                    findState.recomputeMatches(in: text)
                                }
                            }
                        },
                        onTagPopupTapped: {
                            showTagPopup = true
                        },
                        onSelectionChanged: { range in
                            store.updateCursor(for: tab.id, location: range.location)
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(alignment: .leading) {
                        // Subtle swipe-open edge grabber when in Focus Mode (rail hidden)
                        if store.railMode == .hidden {
                            Color.clear
                                .frame(width: 18)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 16)
                                        .onEnded { value in
                                            if value.translation.width > 24 {
                                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                                    store.railMode = .rail
                                                }
                                            }
                                        }
                                )
                        }
                    }

                    if store.settings.showStatusBar {
                        StatusFooterView(
                            tab: tab,
                            selectionRange: editorController.selectedRange,
                            zoomPercent: store.settings.zoomPercent,
                            onTapGoToLine: {
                                let pos = tab.lineAndColumn(forUtf16Offset: editorController.selectedRange.location)
                                goToLineText = "\(pos.line)"
                                showGoToLine = true
                            },
                            onSelectLineEnding: { style in
                                store.setLineEnding(for: tab.id, style: style)
                            },
                            onSelectEncoding: { enc in
                                store.setEncoding(for: tab.id, style: enc)
                            },
                            onZoomIn: {
                                store.settings.zoomIn()
                                store.scheduleSave()
                            },
                            onZoomOut: {
                                store.settings.zoomOut()
                                store.scheduleSave()
                            },
                            onResetZoom: {
                                store.settings.resetZoom()
                                store.scheduleSave()
                            },
                            onHideStatusBar: {
                                withAnimation(.easeInOut(duration: 0.16)) {
                                    store.settings.showStatusBar = false
                                    store.scheduleSave()
                                }
                            }
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemBackground))
        }
        .preferredColorScheme(store.settings.theme.colorScheme)
        .sheet(isPresented: $showSettings) {
            SettingsSheetView(store: store)
        }
        .sheet(isPresented: $showSearchAll) {
            SearchAllNotesSheet(store: store)
        }
        .sheet(isPresented: $showTagPopup) {
            TagSnippetSheet { snippet in
                if editorController.textView != nil {
                    editorController.insertMarkdownTemplate(snippet)
                } else if let tab = store.activeTab {
                    let sep = tab.content.isEmpty || tab.content.hasSuffix("\n") ? "" : "\n"
                    store.updateContent(for: tab.id, content: tab.content + sep + snippet)
                }
            }
        }
        .sheet(item: $shareItem) { item in
            ActivityShareSheet(items: [item.url])
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.plainText, .text, .utf8PlainText],
            allowsMultipleSelection: true
        ) { result in
            if case .success(let urls) = result {
                for url in urls {
                    store.importFile(from: url)
                }
            }
        }
        .alert("Go to Line", isPresented: $showGoToLine) {
            TextField("Line number", text: $goToLineText)
                .keyboardType(.numberPad)
            Button("Go") {
                if let tab = store.activeTab, let line = Int(goToLineText.trimmingCharacters(in: .whitespaces)), line >= 1 {
                    let offset = tab.utf16Offset(forLine1Based: line)
                    editorController.selectAndScroll(to: NSRange(location: offset, length: 0))
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let tab = store.activeTab {
                Text("Enter a line number between 1 and \(tab.lineCount).")
            }
        }
        .alert("Rename Tab", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Tab title (blank = auto)", text: $renameText)
            Button("Save") {
                if let target = renameTarget {
                    store.renameTab(target.id, newTitle: renameText)
                }
                renameTarget = nil
            }
            Button("Cancel", role: .cancel) {
                renameTarget = nil
            }
        }
        .onChange(of: findState.query) { _, _ in recomputeFind() }
        .onChange(of: findState.caseSensitive) { _, _ in recomputeFind() }
        .onChange(of: findState.wholeWord) { _, _ in recomputeFind() }
        .onChange(of: findState.useRegex) { _, _ in recomputeFind() }
        .onChange(of: store.activeTabID) { _, _ in recomputeFind() }
    }

    private var topToolbar: some View {
        HStack(spacing: 10) {
            // 1-tap toggle Left Tab Rail: Visible <-> Hidden (never squashes your note!)
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.spring(response: 0.24, dampingFraction: 0.86)) {
                    store.railMode = store.railMode.toggled
                }
            } label: {
                Image(systemName: store.railMode == .hidden ? "sidebar.left" : "sidebar.leading")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(store.railMode == .hidden ? Color.accentColor : Color.primary)
                    .frame(width: 30, height: 30)
                    .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
            }
            .buttonStyle(.plain)

            if let tab = store.activeTab {
                Button {
                    renameTarget = tab
                    renameText = tab.customTitle ?? tab.displayTitle
                } label: {
                    HStack(spacing: 4) {
                        if tab.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(Color.accentColor)
                        }
                        Text(tab.displayTitle)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            // Prominent 1-tap Done button whenever keyboard is open!
            if editorController.isEditing {
                Button("Done") {
                    editorController.dismissKeyboard()
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.accentColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 7))
                .buttonStyle(.plain)
            }

            // 1-tap toggle between Live WYSIWYG (Preview) & Raw Markdown Code (`</>`)
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                withAnimation(.easeInOut(duration: 0.14)) {
                    isRawMarkdownMode.toggle()
                }
            } label: {
                Image(systemName: isRawMarkdownMode ? "doc.richtext" : "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(isRawMarkdownMode ? Color.accentColor : Color.primary)
                    .frame(width: 28, height: 28)
                    .background(
                        isRawMarkdownMode ? Color.accentColor.opacity(0.14) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 7)
                    )
            }
            .buttonStyle(.plain)

            // Tag / Template snippet pop-up button
            Button {
                showTagPopup = true
            } label: {
                Image(systemName: "tag")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.primary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)

            Button {
                editorController.dismissKeyboard()
                withAnimation(.easeInOut(duration: 0.16)) {
                    findState.isPresented.toggle()
                    recomputeFind()
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(findState.isPresented ? Color.accentColor : Color.primary)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)

            Menu {
                if let tab = store.activeTab {
                    Section {
                        Button("New Tab", systemImage: "plus") {
                            _ = store.createNewTab()
                        }
                        Button("Import .txt / .md", systemImage: "square.and.arrow.down") {
                            showImporter = true
                        }
                        Button("Export / Share .txt", systemImage: "square.and.arrow.up") {
                            if let url = store.exportURL(for: tab) {
                                shareItem = ShareFileItem(url: url)
                            }
                        }
                        Button("Print", systemImage: "printer") {
                            printTab(tab)
                        }
                    }

                    Section {
                        Button("Find & Replace", systemImage: "arrow.left.arrow.right") {
                            withAnimation {
                                findState.isPresented = true
                                findState.showReplace = true
                                recomputeFind()
                            }
                        }
                        Button("Go to Line...", systemImage: "arrow.right.to.line") {
                            let pos = tab.lineAndColumn(forUtf16Offset: editorController.selectedRange.location)
                            goToLineText = "\(pos.line)"
                            showGoToLine = true
                        }
                        Button("Insert Time/Date (F5)", systemImage: "clock") {
                            editorController.insertText(NoteTab.currentTimestampString())
                        }
                    }

                    Section {
                        Button {
                            store.settings.wordWrap.toggle()
                            store.scheduleSave()
                        } label: {
                            Label(
                                store.settings.wordWrap ? "Word Wrap: On" : "Word Wrap: Off",
                                systemImage: store.settings.wordWrap ? "checkmark.circle.fill" : "circle"
                            )
                        }
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                store.settings.showLineNumbers.toggle()
                                store.scheduleSave()
                            }
                        } label: {
                            Label(
                                store.settings.showLineNumbers ? "Line Numbers: On" : "Line Numbers: Off",
                                systemImage: store.settings.showLineNumbers ? "checkmark.circle.fill" : "circle"
                            )
                        }
                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                store.settings.showStatusBar.toggle()
                                store.scheduleSave()
                            }
                        } label: {
                            Label(
                                store.settings.showStatusBar ? "Status Bar (Ln, Col): On" : "Status Bar (Ln, Col): Off",
                                systemImage: store.settings.showStatusBar ? "checkmark.circle.fill" : "circle"
                            )
                        }
                        Button {
                            store.togglePin(tab.id)
                        } label: {
                            Label(tab.isPinned ? "Unpin Tab" : "Pin Tab", systemImage: tab.isPinned ? "pin.slash" : "pin")
                        }
                        Button("Settings", systemImage: "gearshape") {
                            showSettings = true
                        }
                    }

                    Section {
                        Button("Move to Trash", systemImage: "trash", role: .destructive) {
                            withAnimation {
                                store.moveTabToTrash(tab.id)
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 17))
                    .frame(width: 28, height: 28)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color(.systemBackground))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func recomputeFind() {
        guard let text = store.activeTab?.content else { return }
        findState.recomputeMatches(in: text)
    }

    private func findNext() {
        recomputeFind()
        guard !findState.matches.isEmpty else { return }
        let nextIdx: Int
        if let cur = findState.activeMatchIndex {
            nextIdx = (cur + 1) % findState.matches.count
        } else {
            nextIdx = 0
        }
        findState.activeMatchIndex = nextIdx
        editorController.selectAndScroll(to: findState.matches[nextIdx])
    }

    private func findPrev() {
        recomputeFind()
        guard !findState.matches.isEmpty else { return }
        let prevIdx: Int
        if let cur = findState.activeMatchIndex {
            prevIdx = (cur - 1 + findState.matches.count) % findState.matches.count
        } else {
            prevIdx = findState.matches.count - 1
        }
        findState.activeMatchIndex = prevIdx
        editorController.selectAndScroll(to: findState.matches[prevIdx])
    }

    private func replaceCurrentMatch() {
        guard let tab = store.activeTab,
              let idx = findState.activeMatchIndex,
              idx < findState.matches.count
        else { return }

        let range = findState.matches[idx]
        let mutable = NSMutableString(string: tab.content)
        if range.location + range.length <= mutable.length {
            mutable.replaceCharacters(in: range, with: findState.replacement)
            store.updateContent(for: tab.id, content: mutable as String)
            recomputeFind()
            if !findState.matches.isEmpty {
                let nextIdx = min(idx, findState.matches.count - 1)
                findState.activeMatchIndex = nextIdx
                editorController.selectAndScroll(to: findState.matches[nextIdx])
            }
        }
    }

    private func replaceAllMatches() {
        guard let tab = store.activeTab, !findState.matches.isEmpty else { return }
        let mutable = NSMutableString(string: tab.content)
        for range in findState.matches.reversed() {
            if range.location + range.length <= mutable.length {
                mutable.replaceCharacters(in: range, with: findState.replacement)
            }
        }
        store.updateContent(for: tab.id, content: mutable as String)
        recomputeFind()
    }

    private func toggleCheckbox(in tab: NoteTab, lineIndex: Int) {
        var lines = tab.content.components(separatedBy: "\n")
        guard lineIndex >= 0 && lineIndex < lines.count else { return }
        let line = lines[lineIndex]
        if line.hasPrefix("- [ ] ") {
            lines[lineIndex] = "- [x] " + line.dropFirst(6)
        } else if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
            lines[lineIndex] = "- [ ] " + line.dropFirst(6)
        }
        store.updateContent(for: tab.id, content: lines.joined(separator: "\n"))
    }

    private func printTab(_ tab: NoteTab) {
        let controller = UIPrintInteractionController.shared
        let info = UIPrintInfo(dictionary: nil)
        info.outputType = .general
        info.jobName = tab.displayTitle
        controller.printInfo = info
        let formatter = UISimpleTextPrintFormatter(text: tab.content)
        formatter.font = store.settings.font.uiFont(size: 12)
        controller.printFormatter = formatter
        controller.present(animated: true)
    }
}

private struct ShareFileItem: Identifiable {
    let id = UUID()
    let url: URL
}

private struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct SearchAllNotesSheet: View {
    @ObservedObject var store: NoteStore
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    private var filtered: [NoteTab] {
        let active = store.tabs.filter { !$0.isTrashed }
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return active }
        return active.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(q)
                || $0.content.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { tab in
                Button {
                    store.selectTab(tab.id)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tab.displayTitle)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(tab.previewSnippet)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .padding(.vertical, 2)
                }
            }
            .searchable(text: $query, prompt: "Search all notes...")
            .navigationTitle("All Notes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }
}
