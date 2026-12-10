import SwiftUI
import UniformTypeIdentifiers

struct MacMainView: View {
    @ObservedObject var store: MacDocumentStore
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            // 1. Sleek Apple-Native Frosted Tab Strip (Windows 11 Notepad multi-tab comfort!)
            tabBar

            // 2. Clean, Self-Explanatory Formatting & Preview Bar (toggleable via View menu)
            if store.settings.showFormattingBar || store.isPreviewingMarkdown {
                formattingToolbar
            }

            // 3. Main Content: Native CoreText NSTextView OR Interactive Markdown Preview + Floating Find Pill
            ZStack(alignment: .topTrailing) {
                if let tab = store.activeTab {
                    let binding = Binding<String>(
                        get: { store.activeTab?.content ?? "" },
                        set: { store.updateActiveContent($0) }
                    )

                    if store.isPreviewingMarkdown {
                        MacMarkdownPreviewView(
                            content: tab.content,
                            baseFontSize: store.settings.effectiveFontSize,
                            onToggleCheckboxLine: { lineIdx in
                                store.toggleCheckboxInPreview(lineIndex: lineIdx)
                            }
                        )
                    } else {
                        MacTextView(
                            tabID: tab.id,
                            text: binding,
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
                            onSelectionChange: { range in
                                store.selectedRange = range
                            }
                        )
                    }
                }

                if store.showFindBar && !store.isPreviewingMarkdown {
                    MacFindBar(store: store)
                        .padding(.top, 12)
                        .padding(.trailing, 16)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Subtle transient toast pill at bottom center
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

            // 4. Clean Native Frosted Windows 11 Status Bar
            if store.settings.showStatusBar, let tab = store.activeTab {
                statusBar(tab)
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
                        Task { @MainActor in
                            store.openURL(url)
                        }
                    }
                }
            }
            return true
        }
    }

    private var tabBar: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(store.tabs) { tab in
                        tabChip(tab)
                    }
                }
                .padding(.vertical, 5)
            }

            Button {
                withAnimation(.snappy(duration: 0.18)) {
                    store.newTab()
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .semibold))
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("New Tab (⌘T)")

            Spacer(minLength: 8)

            // Quick iCloud Sync menu
            Menu {
                Button("New iCloud Note", systemImage: "icloud.and.arrow.up") {
                    store.newICloudNote()
                }
                Button("Sync Now", systemImage: "arrow.triangle.2.circlepath") {
                    store.syncICloudNow()
                }
                Button("Open iCloud Folder in Finder", systemImage: "folder") {
                    store.openICloudFolderInFinder()
                }
                Divider()
                Toggle("Auto-Sync iCloud Drive", isOn: $store.settings.icloudSyncEnabled)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: store.settings.icloudSyncEnabled ? "icloud.fill" : "icloud.slash")
                        .font(.system(size: 12))
                        .foregroundStyle(store.settings.icloudSyncEnabled ? Color.accentColor : Color.secondary)
                    if store.icloudSyncedCount > 0 {
                        Text("\(store.icloudSyncedCount)")
                            .font(.system(size: 11, weight: .medium, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color(nsColor: .controlBackgroundColor).opacity(0.65), in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("iCloud Drive Sync (Mac ↔ iPhone)")

            Button {
                openSettings()
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 13))
                    .frame(width: 26, height: 26)
            }
            .buttonStyle(.borderless)
            .help("Settings (⌘,)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 12)
        .frame(height: 38)
        .background(.bar)
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func tabChip(_ tab: MacNoteTab) -> some View {
        let isActive = store.activeTabID == tab.id
        return HStack(spacing: 6) {
            Image(systemName: tab.isICloudNote ? "icloud" : "doc.text")
                .font(.system(size: 11))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)

            Text(tab.displayTitle)
                .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                .foregroundStyle(isActive ? .primary : .secondary)
                .lineLimit(1)

            if tab.isDirty {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 6, height: 6)
            }

            Button {
                withAnimation(.snappy(duration: 0.16)) {
                    store.closeTab(tab.id)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 16, height: 16)
                    .background(Color.primary.opacity(0.06), in: Circle())
            }
            .buttonStyle(.plain)
            .opacity(isActive ? 0.9 : 0.45)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .frame(minWidth: 110, maxWidth: 215)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isActive ? Color(nsColor: .textBackgroundColor) : Color.clear)
                .shadow(color: isActive ? .black.opacity(0.07) : .clear, radius: 2, y: 1)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isActive ? Color(nsColor: .separatorColor).opacity(0.65) : Color.clear, lineWidth: 0.8)
        )
        .contentShape(RoundedRectangle(cornerRadius: 8))
        .onTapGesture {
            withAnimation(.snappy(duration: 0.14)) {
                store.activeTabID = tab.id
            }
        }
    }

    private var formattingToolbar: some View {
        HStack(spacing: 6) {
            if !store.isPreviewingMarkdown {
                Menu {
                    Button("Title (H1)") { store.applyRustFormat(.heading1) }
                    Button("Heading (H2)") { store.applyRustFormat(.heading2) }
                    Button("Subheading (H3)") { store.applyRustFormat(.heading3) }
                    Divider()
                    Button("Body Text") { store.applyRustFormat(.body) }
                } label: {
                    Label("Style", systemImage: "textformat.size")
                        .font(.system(size: 12, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("Heading & paragraph style")

                Divider().frame(height: 15)

                fmtButton("bold", help: "Bold (⌘B)") { store.applyRustFormat(.bold) }
                fmtButton("italic", help: "Italic (⌘I)") { store.applyRustFormat(.italic) }
                fmtButton("chevron.left.forwardslash.chevron.right", help: "Inline Code") {
                    store.applyRustFormat(.inlineCode)
                }

                Divider().frame(height: 15)

                fmtButton("list.bullet", help: "Bulleted List") { store.applyRustFormat(.bulletList) }
                fmtButton("list.number", help: "Numbered List") { store.applyRustFormat(.numberedList) }
                fmtButton("checklist", help: "Checklist (- [ ])") { store.applyRustFormat(.checklist) }

                Divider().frame(height: 15)

                fmtButton("link", help: "Insert Link… (⌘K)") { store.showInsertLinkSheet = true }

                Button {
                    store.applyRustFormat(.clearFormatting)
                } label: {
                    Label("Clear", systemImage: "eraser")
                        .font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .help("Clear Markdown formatting on selection or line")

                Divider().frame(height: 15)

                Button {
                    store.showTagPopover.toggle()
                } label: {
                    Label("Tags", systemImage: "tag")
                        .font(.system(size: 12))
                }
                .buttonStyle(.borderless)
                .popover(isPresented: $store.showTagPopover, arrowEdge: .bottom) {
                    MacTagPopover { snippet in
                        store.insertTextAtCursor(snippet)
                    }
                }
                .help("Insert Markdown tag or quick template")
            } else {
                Label("Markdown Preview — click any checkbox to toggle", systemImage: "eye")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Picker("", selection: $store.isPreviewingMarkdown) {
                Text("Edit").tag(false)
                Text("Preview").tag(true)
            }
            .pickerStyle(.segmented)
            .frame(width: 126)
            .controlSize(.small)
            .help("Toggle Markdown Preview (⇧⌘M)")

            Button {
                withAnimation(.snappy(duration: 0.16)) {
                    store.showFindBar.toggle()
                    if store.showFindBar { store.recomputeFindMatches() }
                }
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12.5))
                    .foregroundStyle(store.showFindBar ? Color.accentColor : Color.primary)
                    .frame(width: 26, height: 24)
            }
            .buttonStyle(.borderless)
            .help("Find & Replace (⌘F)")
        }
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }

    private func fmtButton(_ systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12.5, weight: .medium))
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(help)
    }

    private func statusBar(_ tab: MacNoteTab) -> some View {
        let (ln, col) = tab.lineAndCol(forUtf16Offset: store.selectedRange.location)
        let chars = tab.charCountExcludingNewlines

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
                Text("\(chars) characters · \(tab.wordCount) words")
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
        }
        .padding(.horizontal, 16)
        .frame(height: 27)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
        }
    }
}
