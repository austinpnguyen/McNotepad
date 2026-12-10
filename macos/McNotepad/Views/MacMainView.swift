import SwiftUI
import UniformTypeIdentifiers

/// Native macOS 26/27 Liquid Glass helpers with clean fallbacks for older macOS releases.
extension View {
    @ViewBuilder
    func macGlassCapsule(interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .capsule)
            } else {
                self.glassEffect(.regular, in: .capsule)
            }
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color(nsColor: .separatorColor).opacity(0.45), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.08), radius: 10, y: 3)
        }
    }

    @ViewBuilder
    func macGlassCard(cornerRadius: CGFloat = 16) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: cornerRadius))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(Color(nsColor: .separatorColor).opacity(0.5), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.14), radius: 16, y: 6)
        }
    }
}

struct MacMainView: View {
    @ObservedObject var store: MacDocumentStore
    @Environment(\.openSettings) private var openSettings

    private var accent: Color { store.settings.accentPalette.swiftUIColor }

    var body: some View {
        NavigationSplitView(columnVisibility: $store.sidebarVisibility) {
            sidebarView
                .navigationSplitViewColumnWidth(min: 200, ideal: 238, max: 310)
        } detail: {
            editorCanvas
        }
        .navigationSplitViewStyle(.balanced)
        .tint(accent)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    withAnimation(.snappy(duration: 0.18)) { store.newTab() }
                } label: {
                    Label("New Note", systemImage: "square.and.pencil")
                }
                .help("New Note (⌘T)")
            }

            ToolbarItem(placement: .principal) {
                Picker("View Mode", selection: Binding(
                    get: { store.isRawMarkdownMode },
                    set: { newVal in
                        withAnimation(.snappy(duration: 0.15)) {
                            store.isRawMarkdownMode = newVal
                        }
                    }
                )) {
                    Text("Preview").tag(false)
                    Text("Markdown").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 168)
                .help("Switch between Live WYSIWYG Preview and Raw Markdown Source (⇧⌘M)")
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    store.showFormatPopover.toggle()
                } label: {
                    Label("Format", systemImage: "textformat.alt")
                }
                .popover(isPresented: $store.showFormatPopover, arrowEdge: .bottom) {
                    MacFormatPopover(store: store)
                }
                .help("Text Formatting (Bold, Italic, Headings, Checklists)")

                Button {
                    store.showTagPopover.toggle()
                } label: {
                    Label("Templates", systemImage: "sparkles")
                }
                .popover(isPresented: $store.showTagPopover, arrowEdge: .bottom) {
                    MacTagPopover { snippet in
                        store.insertTextAtCursor(snippet)
                    }
                }
                .help("Insert Markdown Templates & Snippets")

                Button {
                    withAnimation(.snappy(duration: 0.18)) {
                        store.showFindBar.toggle()
                        if store.showFindBar { store.recomputeFindMatches() }
                    }
                } label: {
                    Label("Find", systemImage: "magnifyingglass")
                }
                .help("Find & Replace (⌘F)")

                Menu {
                    Section("Editor Guides") {
                        Toggle("Line Numbers", isOn: $store.settings.showLineNumbers)
                        Toggle("Column Ruler", isOn: $store.settings.showColumnRuler)
                        Toggle("Status HUD (Ln · Col)", isOn: $store.settings.showStatusBar)
                        Toggle("Word Wrap", isOn: $store.settings.wordWrap)
                    }
                    Divider()
                    Section("iCloud Drive") {
                        Button("New iCloud Note", systemImage: "icloud.and.arrow.up") { store.newICloudNote() }
                        Button("Sync Now", systemImage: "arrow.triangle.2.circlepath") { store.syncICloudNow() }
                        Button("Open iCloud Folder", systemImage: "folder") { store.openICloudFolderInFinder() }
                        Toggle("Auto-Sync iCloud Drive", isOn: $store.settings.icloudSyncEnabled)
                    }
                    Divider()
                    Button("Go to Line…", systemImage: "arrow.right.to.line") { store.showGoToLineSheet = true }
                    Button("Settings…", systemImage: "gearshape") { openSettings() }
                } label: {
                    Label("More", systemImage: "ellipsis.circle")
                }
                .help("View Options, iCloud Sync & Settings")
            }
        }
        .preferredColorScheme(store.settings.theme.colorScheme)
        .sheet(isPresented: $store.showGoToLineSheet) {
            MacGoToLineSheet(store: store)
        }
        .sheet(isPresented: $store.showInsertLinkSheet) {
            MacInsertLinkSheet(store: store)
        }
        .onChange(of: store.settings) { _, _ in
            store.saveSettings()
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for provider in providers {
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    if let url {
                        Task { @MainActor in store.openURL(url) }
                    }
                }
            }
            return true
        }
    }

    // MARK: - Native Floating Liquid Glass Sidebar (Apple Notes / Bear style)

    private var sidebarView: some View {
        VStack(spacing: 0) {
            // Subtle sidebar search pill
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.tertiary)
                TextField("Filter notes", text: $store.sidebarFilter)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                if !store.sidebarFilter.isEmpty {
                    Button {
                        store.sidebarFilter = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 12)
            .padding(.top, 8)
            .padding(.bottom, 6)

            List(selection: Binding(
                get: { store.activeTabID },
                set: { newID in
                    if let newID { store.activeTabID = newID }
                }
            )) {
                Section {
                    ForEach(store.filteredTabs) { tab in
                        sidebarRow(tab)
                            .tag(tab.id)
                            .contextMenu {
                                Button("Save", systemImage: "square.and.arrow.down") {
                                    if let idx = store.tabs.firstIndex(where: { $0.id == tab.id }) {
                                        store.saveTab(at: idx)
                                    }
                                }
                                Button("Save As…", systemImage: "doc.badge.plus") {
                                    if let idx = store.tabs.firstIndex(where: { $0.id == tab.id }) {
                                        store.saveTabAs(at: idx)
                                    }
                                }
                                Button("Duplicate", systemImage: "plus.square.on.square") {
                                    store.duplicateTab(tab.id)
                                }
                                if tab.filePath != nil {
                                    Button("Reveal in Finder", systemImage: "folder") {
                                        store.revealTabInFinder(tab)
                                    }
                                }
                                Divider()
                                Button("Close Note", systemImage: "xmark", role: .destructive) {
                                    withAnimation(.snappy(duration: 0.18)) {
                                        store.closeTab(tab.id)
                                    }
                                }
                            }
                    }
                } header: {
                    HStack {
                        Text("Notes")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(store.tabs.count)")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }
                }
            }
            .listStyle(.sidebar)

            // Whisper-quiet iCloud status footer
            HStack(spacing: 6) {
                Image(systemName: store.settings.icloudSyncEnabled ? "icloud.fill" : "icloud.slash")
                    .font(.system(size: 11))
                    .foregroundStyle(store.settings.icloudSyncEnabled ? accent : .secondary)
                Text(store.settings.icloudSyncEnabled ? "iCloud · \(store.icloudSyncedCount) synced" : "Local only")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Button {
                    store.syncICloudNow()
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Sync iCloud Drive now")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
    }

    private func sidebarRow(_ tab: MacNoteTab) -> some View {
        let isActive = store.activeTabID == tab.id
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(tab.displayTitle)
                    .font(.system(size: 13, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if tab.isICloudNote {
                    Image(systemName: "icloud")
                        .font(.system(size: 10))
                        .foregroundStyle(accent.opacity(0.8))
                }
                if tab.isDirty {
                    Circle()
                        .fill(accent)
                        .frame(width: 6, height: 6)
                }
            }

            HStack(spacing: 6) {
                Text(shortDate(tab.updatedAt))
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                Text(tab.previewSnippet)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - Editorial Canvas + Floating Liquid Glass HUD

    private var editorCanvas: some View {
        VStack(spacing: 0) {
            if store.settings.showColumnRuler {
                columnRulerStrip
            }

            ZStack {
                if let tab = store.activeTab {
                    MacTextView(
                        tabID: tab.id,
                        markdownText: tab.content,
                        externalRevision: store.externalRevision,
                        isRawMarkdownMode: store.isRawMarkdownMode,
                        font: store.settings.font.nsFont(size: store.settings.effectiveFontSize),
                        accentColor: store.settings.accentPalette.nsColor,
                        wordWrap: store.settings.wordWrap,
                        showLineNumbers: store.settings.showLineNumbers,
                        showColumnRuler: store.settings.showColumnRuler,
                        autoIndent: store.settings.autoIndent,
                        spellCheck: store.settings.spellCheck,
                        findMatches: store.findMatches,
                        activeMatchIndex: store.activeMatchIndex,
                        onTextViewReady: { tv in
                            store.textView = tv
                        },
                        onMarkdownChanged: { updatedMD in
                            store.updateActiveContent(updatedMD)
                        },
                        onSelectionChange: { range in
                            store.selectedRange = range
                        }
                    )
                }

                // Floating Find & Replace Liquid Glass Card (top-right)
                if store.showFindBar {
                    VStack {
                        HStack {
                            Spacer()
                            MacFindBar(store: store)
                                .padding(.top, 14)
                                .padding(.trailing, 18)
                        }
                        Spacer()
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Floating Liquid Glass Status HUD Pill (bottom-right, Notepad++ Ln/Col without heavy bar!)
                if store.settings.showStatusBar, let tab = store.activeTab {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            floatingStatusPill(tab)
                                .padding(.trailing, 18)
                                .padding(.bottom, 14)
                        }
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }

                // Subtle Floating Toast
                if let msg = store.toastMessage {
                    VStack {
                        Spacer()
                        Text(msg)
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .macGlassCapsule()
                            .padding(.bottom, 54)
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.95)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(nsColor: .textBackgroundColor))
        }
    }

    private func floatingStatusPill(_ tab: MacNoteTab) -> some View {
        let visibleText = store.textView?.string ?? tab.content
        let (ln, col) = lineAndCol(in: visibleText, offset: store.selectedRange.location)
        let lines = max(1, visibleText.reduce(1) { $0 + ($1 == "\n" ? 1 : 0) })
        let words = visibleText.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count

        return HStack(spacing: 9) {
            Button {
                store.showGoToLineSheet = true
            } label: {
                HStack(spacing: 4) {
                    Text("Ln \(ln)/\(lines)")
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text("Col \(col)")
                        .foregroundStyle(.secondary)
                    if store.selectedRange.length > 0 {
                        Text("(\(store.selectedRange.length) sel)")
                            .foregroundStyle(accent)
                    }
                }
                .font(.system(size: 11, design: .monospaced))
            }
            .buttonStyle(.plain)
            .help("Go to Line (⌘L)")

            Divider().frame(height: 10)

            Text("\(words)w")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)

            Divider().frame(height: 10)

            Menu("\(store.settings.zoomPercent)%") {
                Button("Zoom In (⌘+)") { store.settings.zoomIn(); store.saveSettings() }
                Button("Zoom Out (⌘-)") { store.settings.zoomOut(); store.saveSettings() }
                Button("Reset Zoom (⌘0)") { store.settings.resetZoom(); store.saveSettings() }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)

            Menu(tab.lineEnding == .crlf ? "CRLF" : (tab.lineEnding == .cr ? "CR" : "LF")) {
                ForEach(MacLineEnding.allCases) { eol in
                    Button(eol.displayName) { store.setLineEnding(eol) }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(.secondary)

            Menu(tab.encoding.displayName) {
                ForEach(MacTextEncoding.allCases) { enc in
                    Button(enc.displayName) { store.setEncoding(enc) }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(.system(size: 11))
            .foregroundStyle(.secondary)

            Button {
                withAnimation(.snappy(duration: 0.16)) {
                    store.settings.showStatusBar = false
                    store.saveSettings()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Hide Status HUD (⇧⌘B to show again)")
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 6)
        .macGlassCapsule()
    }

    private var columnRulerStrip: some View {
        let visibleText = store.textView?.string ?? store.activeTab?.content ?? ""
        let (_, col) = lineAndCol(in: visibleText, offset: store.selectedRange.location)
        let gutterPad: CGFloat = store.settings.showLineNumbers ? 44 : 0
        let charStep = max(6.5, store.settings.effectiveFontSize * 0.6)

        return GeometryReader { _ in
            Canvas { ctx, size in
                let startX = gutterPad + 24
                let maxCols = Int((size.width - startX) / charStep)
                for c in 1...max(1, maxCols) {
                    let x = startX + CGFloat(c - 1) * charStep
                    let isTen = c % 10 == 0
                    let isFive = c % 5 == 0
                    let tickH: CGFloat = isTen ? 7 : (isFive ? 4.5 : 2.5)
                    var path = Path()
                    path.move(to: CGPoint(x: x, y: size.height))
                    path.addLine(to: CGPoint(x: x, y: size.height - tickH))
                    ctx.stroke(path, with: .color(.secondary.opacity(isTen ? 0.45 : 0.2)), lineWidth: 0.75)
                    if isTen {
                        ctx.draw(
                            Text("\(c)").font(.system(size: 8.5, design: .monospaced)).foregroundStyle(.tertiary),
                            at: CGPoint(x: x, y: 5.5)
                        )
                    }
                }
                let curX = startX + CGFloat(max(0, col - 1)) * charStep
                if curX <= size.width {
                    let marker = Path(roundedRect: CGRect(x: curX - 1.25, y: size.height - 9, width: 2.5, height: 9), cornerRadius: 1.25)
                    ctx.fill(marker, with: .color(accent))
                }
            }
        }
        .frame(height: 19)
        .background(Color(nsColor: .textBackgroundColor))
        .overlay(alignment: .bottom) {
            Divider().opacity(0.45)
        }
    }

    private func lineAndCol(in text: String, offset: Int) -> (Int, Int) {
        let ns = text as NSString
        let clamped = max(0, min(offset, ns.length))
        var line = 1
        var lineStart = 0
        var i = 0
        while i < clamped {
            if ns.character(at: i) == 10 {
                line += 1
                lineStart = i + 1
            }
            i += 1
        }
        return (line, (clamped - lineStart) + 1)
    }

    private func shortDate(_ date: Date) -> String {
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.dateFormat = cal.isDateInToday(date) ? "h:mm a" : "MMM d"
        return fmt.string(from: date)
    }
}
