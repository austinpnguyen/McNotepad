import SwiftUI
import UniformTypeIdentifiers

struct MacMainView: View {
    @ObservedObject var store: MacDocumentStore
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            // Clean native macOS-style slim tab strip (shown when tabs are open)
            tabBar

            // ONE Single Live WYSIWYG Editor + Floating Frosted-Glass Find Pill
            ZStack(alignment: .topTrailing) {
                if let tab = store.activeTab {
                    MacTextView(
                        tabID: tab.id,
                        markdownText: tab.content,
                        externalRevision: store.externalRevision,
                        isRawMarkdownMode: store.isRawMarkdownMode,
                        font: store.settings.font.nsFont(size: store.settings.effectiveFontSize),
                        wordWrap: store.settings.wordWrap,
                        showLineNumbers: store.settings.showLineNumbers,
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

                if store.showFindBar {
                    MacFindBar(store: store)
                        .padding(.top, 12)
                        .padding(.trailing, 16)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                if let msg = store.toastMessage {
                    VStack {
                        Spacer()
                        HStack {
                            Spacer()
                            Text(msg)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(.regularMaterial, in: Capsule())
                                .overlay(Capsule().stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.8))
                                .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                            Spacer()
                        }
                        .padding(.bottom, 16)
                    }
                    .allowsHitTesting(false)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Windows 11-style Status Bar (Ln/Col, chars/words, Zoom, EOL, Encoding + 1-click hide button)
            if store.settings.showStatusBar, let tab = store.activeTab {
                statusBar(tab)
            }
        }
        // 100% NATIVE APPLE macOS UNIFIED WINDOW TOOLBAR (Liquid Glass / macOS native NSToolbar!)
        .toolbar {
            ToolbarItemGroup(placement: .navigation) {
                Button {
                    withAnimation(.snappy(duration: 0.16)) { store.newTab() }
                } label: {
                    Label("New Tab", systemImage: "plus")
                }
                .help("New Tab (⌘T)")
            }

            ToolbarItemGroup(placement: .principal) {
                Menu {
                    Button("Title (H1)") { store.setHeading(level: 1) }
                    Button("Heading (H2)") { store.setHeading(level: 2) }
                    Button("Subheading (H3)") { store.setHeading(level: 3) }
                    Divider()
                    Button("Body Text") { store.setHeading(level: 0) }
                } label: {
                    Label("Style", systemImage: "textformat.size")
                }
                .help("Text Style (Heading / Body)")

                Button { store.toggleBold() } label: {
                    Label("Bold", systemImage: "bold")
                }
                .help("Bold (⌘B)")

                Button { store.toggleItalic() } label: {
                    Label("Italic", systemImage: "italic")
                }
                .help("Italic (⌘I)")

                Button { store.toggleUnderline() } label: {
                    Label("Underline", systemImage: "underline")
                }
                .help("Underline (⌘U)")

                Button { store.toggleChecklist() } label: {
                    Label("Checklist", systemImage: "checklist")
                }
                .help("Insert Checklist (click box to check off)")

                Menu {
                    Button("Bulleted List", systemImage: "list.bullet") { store.toggleBulletList() }
                    Button("Blockquote", systemImage: "text.quote") { store.toggleQuote() }
                    Button("Inline Code", systemImage: "chevron.left.forwardslash.chevron.right") { store.toggleInlineCode() }
                    Divider()
                    Button("Insert Link…", systemImage: "link") { store.showInsertLinkSheet = true }
                    Button("Clear Formatting", systemImage: "eraser") { store.clearFormatting() }
                } label: {
                    Label("More Format", systemImage: "list.bullet")
                }
                .help("Lists, Code, Link & Clear Formatting")

                Button {
                    store.showTagPopover.toggle()
                } label: {
                    Label("Templates", systemImage: "tag")
                }
                .popover(isPresented: $store.showTagPopover, arrowEdge: .bottom) {
                    MacTagPopover { snippet in
                        store.insertTextAtCursor(snippet)
                    }
                }
                .help("Insert Templates & Snippets")
            }

            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    withAnimation(.snappy(duration: 0.14)) {
                        store.isRawMarkdownMode.toggle()
                    }
                } label: {
                    Label(
                        store.isRawMarkdownMode ? "Formatted" : "Markdown",
                        systemImage: store.isRawMarkdownMode ? "doc.richtext" : "chevron.left.forwardslash.chevron.right"
                    )
                }
                .help(store.isRawMarkdownMode ? "Switch to Live WYSIWYG Preview (⇧⌘M)" : "View / Edit Raw Markdown Source (⇧⌘M)")

                Button {
                    withAnimation(.snappy(duration: 0.16)) {
                        store.showFindBar.toggle()
                        if store.showFindBar { store.recomputeFindMatches() }
                    }
                } label: {
                    Label("Find", systemImage: "magnifyingglass")
                }
                .help("Find & Replace (⌘F)")

                Menu {
                    Button("New iCloud Note", systemImage: "icloud.and.arrow.up") { store.newICloudNote() }
                    Button("Sync Now", systemImage: "arrow.triangle.2.circlepath") { store.syncICloudNow() }
                    Button("Open iCloud Folder in Finder", systemImage: "folder") { store.openICloudFolderInFinder() }
                    Divider()
                    Toggle("Auto-Sync iCloud Drive", isOn: $store.settings.icloudSyncEnabled)
                } label: {
                    Label("iCloud", systemImage: store.settings.icloudSyncEnabled ? "icloud.fill" : "icloud.slash")
                }
                .help("iCloud Drive Sync (Mac ↔ iPhone)")

                Button {
                    openSettings()
                } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Settings (⌘,)")
            }
        }
        .preferredColorScheme(store.settings.theme.colorScheme)
        .sheet(isPresented: $store.showGoToLineSheet) {
            MacGoToLineSheet(store: store)
        }
        .sheet(isPresented: $store.showInsertLinkSheet) {
            MacInsertLinkSheet(store: store)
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

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(store.tabs) { tab in
                    tabChip(tab)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
        .frame(height: 32)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func tabChip(_ tab: MacNoteTab) -> some View {
        let isActive = store.activeTabID == tab.id
        return HStack(spacing: 6) {
            Image(systemName: tab.isICloudNote ? "icloud" : "doc.text")
                .font(.system(size: 10.5))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)

            Text(tab.displayTitle)
                .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? .primary : .secondary)
                .lineLimit(1)

            if tab.isDirty {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 5.5, height: 5.5)
            }

            Button {
                withAnimation(.snappy(duration: 0.16)) { store.closeTab(tab.id) }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 15, height: 15)
                    .background(Color.primary.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)
            .opacity(isActive ? 0.9 : 0.45)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 3.5)
        .frame(minWidth: 105, maxWidth: 210)
        .background(
            RoundedRectangle(cornerRadius: 7)
                .fill(isActive ? Color(nsColor: .textBackgroundColor) : Color.clear)
                .shadow(color: isActive ? .black.opacity(0.06) : .clear, radius: 1.5, y: 0.5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7)
                .stroke(isActive ? Color(nsColor: .separatorColor).opacity(0.6) : Color.clear, lineWidth: 0.7)
        )
        .contentShape(RoundedRectangle(cornerRadius: 7))
        .onTapGesture {
            withAnimation(.snappy(duration: 0.14)) { store.activeTabID = tab.id }
        }
    }

    private func statusBar(_ tab: MacNoteTab) -> some View {
        let visibleText = store.textView?.string ?? tab.content
        let (ln, col) = lineAndCol(in: visibleText, offset: store.selectedRange.location)
        let chars = visibleText.reduce(0) { $0 + ($1 == "\n" || $1 == "\r" ? 0 : 1) }
        let words = visibleText.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count

        return HStack(spacing: 12) {
            Button("Ln \(ln), Col \(col)") {
                store.showGoToLineSheet = true
            }
            .buttonStyle(.plain)
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(.secondary)
            .help("Go to Line (⌘L)")

            Divider().frame(height: 11)

            if store.selectedRange.length > 0 {
                Text("\(store.selectedRange.length) of \(chars) characters")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            } else {
                Text("\(chars) characters · \(words) words")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Menu("\(store.settings.zoomPercent)%") {
                Button("Zoom In (⌘+)") { store.settings.zoomIn(); store.saveSettings() }
                Button("Zoom Out (⌘-)") { store.settings.zoomOut(); store.saveSettings() }
                Button("Restore Default (⌘0)") { store.settings.resetZoom(); store.saveSettings() }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(.system(size: 11.5, design: .monospaced))
            .foregroundStyle(.secondary)

            Divider().frame(height: 11)

            Menu(tab.lineEnding.displayName) {
                ForEach(MacLineEnding.allCases) { eol in
                    Button(eol.displayName) { store.setLineEnding(eol) }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)

            Divider().frame(height: 11)

            Menu(tab.encoding.displayName) {
                ForEach(MacTextEncoding.allCases) { enc in
                    Button(enc.displayName) { store.setEncoding(enc) }
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .font(.system(size: 11.5))
            .foregroundStyle(.secondary)

            Divider().frame(height: 11)

            // 1-click hide Status Bar (can be re-enabled in View → Status Bar or Settings)
            Button {
                withAnimation(.snappy(duration: 0.16)) {
                    store.settings.showStatusBar = false
                    store.saveSettings()
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Hide Status Bar (show again via View → Status Bar or Settings)")
        }
        .padding(.horizontal, 16)
        .frame(height: 26)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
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
}
