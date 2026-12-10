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

    private var accent: Color { store.settings.accentPalette.swiftUIColor }
    private var isRailOpen: Bool { store.railMode != .hidden }

    var body: some View {
        ZStack(alignment: .leading) {
            // 1. FULL-WIDTH EDITORIAL CONTENT LAYER (Apple Liquid Glass Two-Layer Rule!)
            ZStack {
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
                        accentColor: store.settings.accentPalette.uiColor,
                        topClearance: findState.isPresented ? 168 : 68,
                        wordWrap: store.settings.wordWrap,
                        autoIndent: store.settings.autoIndent,
                        spellCheck: store.settings.spellCheck,
                        showKeyboardToolbar: store.settings.showKeyboardToolbar,
                        findMatches: findState.matches,
                        activeMatchIndex: findState.activeMatchIndex,
                        controller: editorController,
                        onFindTapped: {
                            withAnimation(.snappy(duration: 0.2)) {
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
                    .ignoresSafeArea(.container, edges: .bottom)
                }

                // 2. FLOATING LIQUID GLASS NAVIGATION LAYER (Top + Find + Bottom Thumb Dock)
                VStack(spacing: 8) {
                    floatingTopBar

                    if findState.isPresented {
                        FindReplaceBar(
                            state: $findState,
                            onFindNext: findNext,
                            onFindPrev: findPrev,
                            onReplaceOne: replaceCurrentMatch,
                            onReplaceAll: replaceAllMatches,
                            onClose: {
                                withAnimation(.snappy(duration: 0.18)) {
                                    findState.isPresented = false
                                    findState.matches = []
                                    findState.activeMatchIndex = nil
                                }
                            }
                        )
                        .padding(.horizontal, 12)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Spacer()

                    // Floating Bottom Action Dock (hides smoothly while keyboard is up)
                    if !editorController.isEditing, let tab = store.activeTab {
                        floatingBottomDock(tab)
                            .padding(.horizontal, 14)
                            .padding(.bottom, 8)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemBackground))
            // Left-edge swipe gesture opens the Floating Glass Left Rail immediately
            .overlay(alignment: .leading) {
                if !isRailOpen {
                    Color.clear
                        .frame(width: 24)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 14)
                                .onEnded { value in
                                    if value.translation.width > 24 {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        editorController.dismissKeyboard()
                                        withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                                            store.railMode = .rail
                                        }
                                    }
                                }
                        )
                }
            }

            // 3. FLOATING LIQUID GLASS LEFT TAB RAIL OVERLAY
            if isRailOpen {
                Color.black.opacity(0.18)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            store.railMode = .hidden
                        }
                    }
                    .transition(.opacity)

                LeftTabRailView(
                    store: store,
                    onDismissRail: {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                            store.railMode = .hidden
                        }
                    },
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
                .gesture(
                    DragGesture(minimumDistance: 20)
                        .onEnded { value in
                            if value.translation.width < -36 {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                                    store.railMode = .hidden
                                }
                            }
                        }
                )
                .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .tint(accent)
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
        .alert("Rename Note", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Note title (blank = auto)", text: $renameText)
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

    // MARK: - Floating Liquid Glass Top Controls (Apple HIG 44pt targets)

    private var floatingTopBar: some View {
        HStack(spacing: 10) {
            // Left Rail Trigger Pill (44pt height, instant 1-tap open!)
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                editorController.dismissKeyboard()
                withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                    store.railMode = store.railMode.toggled
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sidebar.left")
                        .font(.system(size: 16, weight: .medium))
                    Text("\(store.activeTabs.count)")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                }
                .foregroundStyle(.primary)
                .padding(.horizontal, 13)
                .frame(height: 44)
                .iosGlassCapsule(interactive: true)
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            // Center Calm Title & Live Ln/Col Micro-Caption
            if let tab = store.activeTab {
                let pos = tab.lineAndColumn(forUtf16Offset: editorController.selectedRange.location)
                Button {
                    renameTarget = tab
                    renameText = tab.customTitle ?? tab.displayTitle
                } label: {
                    VStack(spacing: 1) {
                        HStack(spacing: 4) {
                            if tab.isPinned {
                                Image(systemName: "pin.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(accent)
                            }
                            Text(tab.displayTitle)
                                .font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                        }
                        Text(isRawMarkdownMode ? "Markdown · Ln \(pos.line), Col \(pos.col)" : "Ln \(pos.line) · Col \(pos.col)")
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .iosGlassCapsule()
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 4)

            // Right Floating Liquid Glass Action Capsule
            if editorController.isEditing {
                Button {
                    editorController.dismissKeyboard()
                } label: {
                    Text("Done")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .iosGlassCapsule(interactive: true)
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 2) {
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        withAnimation(.snappy(duration: 0.16)) {
                            isRawMarkdownMode.toggle()
                        }
                    } label: {
                        Image(systemName: isRawMarkdownMode ? "doc.richtext" : "chevron.left.forwardslash.chevron.right")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(isRawMarkdownMode ? accent : .primary)
                            .frame(width: 40, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    moreMenu
                }
                .padding(.horizontal, 4)
                .iosGlassCapsule()
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }

    private var moreMenu: some View {
        Menu {
            if let tab = store.activeTab {
                Section {
                    Button("New Note", systemImage: "square.and.pencil") {
                        _ = store.createNewTab()
                    }
                    Button("Import .txt / .md", systemImage: "square.and.arrow.down") {
                        showImporter = true
                    }
                    Button("Share / Export", systemImage: "square.and.arrow.up") {
                        if let url = store.exportURL(for: tab) {
                            shareItem = ShareFileItem(url: url)
                        }
                    }
                    Button("Print", systemImage: "printer") {
                        printTab(tab)
                    }
                }

                Section {
                    Button("Find & Replace", systemImage: "magnifyingglass") {
                        withAnimation(.snappy(duration: 0.18)) {
                            findState.isPresented = true
                            findState.showReplace = true
                            recomputeFind()
                        }
                    }
                    Button("Go to Line…", systemImage: "arrow.right.to.line") {
                        let pos = tab.lineAndColumn(forUtf16Offset: editorController.selectedRange.location)
                        goToLineText = "\(pos.line)"
                        showGoToLine = true
                    }
                    Button("Insert Time/Date", systemImage: "clock") {
                        editorController.insertText(NoteTab.currentTimestampString())
                    }
                }

                Section("Editor") {
                    Toggle("Line Numbers", isOn: $store.settings.showLineNumbers)
                    Toggle("Status Pill (Ln · Col)", isOn: $store.settings.showStatusBar)
                    Toggle("Word Wrap", isOn: $store.settings.wordWrap)
                    Button {
                        store.togglePin(tab.id)
                    } label: {
                        Label(tab.isPinned ? "Unpin Note" : "Pin Note", systemImage: tab.isPinned ? "pin.slash" : "pin")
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
            Image(systemName: "ellipsis")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 40, height: 44)
                .contentShape(Rectangle())
        }
    }

    // MARK: - Floating Liquid Glass Bottom Thumb Dock (iOS 26 Apple Notes style)

    private func floatingBottomDock(_ tab: NoteTab) -> some View {
        HStack(spacing: 10) {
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
                        withAnimation(.snappy(duration: 0.16)) {
                            store.settings.showStatusBar = false
                            store.scheduleSave()
                        }
                    }
                )
            }

            Spacer(minLength: 4)

            HStack(spacing: 2) {
                Button {
                    showTagPopup = true
                } label: {
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)

                Button {
                    withAnimation(.snappy(duration: 0.18)) {
                        findState.isPresented.toggle()
                        recomputeFind()
                    }
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(findState.isPresented ? accent : .primary)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        _ = store.createNewTab()
                    }
                } label: {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 16.5, weight: .semibold))
                        .foregroundStyle(accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 6)
            .iosGlassCapsule()
        }
    }

    private func recomputeFind() {
        guard let text = store.activeTab?.content else { return }
        findState.recomputeMatches(in: text)
    }

    private func findNext() {
        recomputeFind()
        guard !findState.matches.isEmpty else { return }
        let nextIdx = findState.activeMatchIndex.map { ($0 + 1) % findState.matches.count } ?? 0
        findState.activeMatchIndex = nextIdx
        editorController.selectAndScroll(to: findState.matches[nextIdx])
    }

    private func findPrev() {
        recomputeFind()
        guard !findState.matches.isEmpty else { return }
        let prevIdx = findState.activeMatchIndex.map { ($0 - 1 + findState.matches.count) % findState.matches.count } ?? (findState.matches.count - 1)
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
                    store.railMode = .hidden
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
                    .padding(.vertical, 3)
                }
            }
            .searchable(text: $query, prompt: "Search all notes…")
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
