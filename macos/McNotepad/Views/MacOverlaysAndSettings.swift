import SwiftUI

/// Apple Notes-inspired visual `Aa` Format Popover for macOS.
struct MacFormatPopover: View {
    @ObservedObject var store: MacDocumentStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Typography hierarchy cards
            VStack(alignment: .leading, spacing: 6) {
                Text("Style")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .textCase(.uppercase)

                HStack(spacing: 6) {
                    styleTile("Title", size: 17, weight: .bold) { store.setHeading(level: 1) }
                    styleTile("Heading", size: 14.5, weight: .bold) { store.setHeading(level: 2) }
                    styleTile("Sub", size: 13, weight: .semibold) { store.setHeading(level: 3) }
                    styleTile("Body", size: 13, weight: .regular) { store.setHeading(level: 0) }
                }
            }

            Divider().opacity(0.5)

            // Inline styles
            HStack(spacing: 6) {
                formatButton("bold", title: "Bold", shortcut: "⌘B") { store.toggleBold() }
                formatButton("italic", title: "Italic", shortcut: "⌘I") { store.toggleItalic() }
                formatButton("underline", title: "Underline", shortcut: "⌘U") { store.toggleUnderline() }
                formatButton("chevron.left.forwardslash.chevron.right", title: "Code", shortcut: nil) { store.toggleInlineCode() }
            }

            // Block styles
            HStack(spacing: 6) {
                formatButton("checkmark.circle", title: "Checklist", shortcut: nil) { store.toggleChecklist() }
                formatButton("list.bullet", title: "Bullet", shortcut: nil) { store.toggleBulletList() }
                formatButton("text.quote", title: "Quote", shortcut: nil) { store.toggleQuote() }
                formatButton("link", title: "Link", shortcut: "⌘K") {
                    dismiss()
                    store.showInsertLinkSheet = true
                }
            }

            Divider().opacity(0.5)

            Button {
                store.clearFormatting()
                dismiss()
            } label: {
                HStack {
                    Image(systemName: "eraser")
                        .font(.system(size: 12))
                    Text("Clear Formatting")
                        .font(.system(size: 12.5, weight: .medium))
                    Spacer()
                }
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(14)
        .frame(width: 288)
    }

    private func styleTile(_ label: String, size: CGFloat, weight: Font.Weight, action: @escaping () -> Void) -> some View {
        Button {
            action()
            dismiss()
        } label: {
            Text(label)
                .font(.system(size: size, weight: weight))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 36)
                .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private func formatButton(_ symbol: String, title: String, shortcut: String?, action: @escaping () -> Void) -> some View {
        Button {
            action()
        } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(.primary)
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .help(shortcut.map { "\(title) (\($0))" } ?? title)
    }
}

/// Floating Liquid Glass Find & Replace card powered by Rust regex search.
struct MacFindBar: View {
    @ObservedObject var store: MacDocumentStore
    @FocusState private var findFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.snappy(duration: 0.16)) {
                        store.showReplaceRow.toggle()
                    }
                } label: {
                    Image(systemName: store.showReplaceRow ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .frame(width: 20, height: 22)
                }
                .buttonStyle(.borderless)

                TextField("Find in note…", text: $store.findQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                    .frame(width: 200)
                    .focused($findFocused)
                    .onSubmit { store.findNext() }

                if !store.findQuery.isEmpty {
                    Text(matchBadge)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(store.findMatches.isEmpty ? .red : .secondary)
                        .frame(minWidth: 36)
                }

                Button { store.findPrev() } label: {
                    Image(systemName: "chevron.up")
                }
                .buttonStyle(.borderless)
                .help("Find Previous (⇧⌘G)")

                Button { store.findNext() } label: {
                    Image(systemName: "chevron.down")
                }
                .buttonStyle(.borderless)
                .help("Find Next (⌘G)")

                Button {
                    withAnimation(.snappy(duration: 0.16)) {
                        store.showFindBar = false
                        store.findMatches = []
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(.borderless)
                .help("Close (Esc)")
            }

            if store.showReplaceRow {
                HStack(spacing: 6) {
                    Spacer().frame(width: 20)
                    TextField("Replace with…", text: $store.replaceQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 13))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                        .frame(width: 200)

                    Button("Replace") { store.replaceCurrentMatch() }
                        .controlSize(.small)
                    Button("All") { store.replaceAllMatches() }
                        .controlSize(.small)
                }
            }

            HStack(spacing: 6) {
                Spacer().frame(width: 20)
                optionPill("Aa", help: "Match Case", isOn: $store.findCaseSensitive)
                optionPill("W", help: "Whole Word", isOn: $store.findWholeWord)
                optionPill(".*", help: "Regular Expression", isOn: $store.findUseRegex)
                if let err = store.findError {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }
            }
        }
        .padding(12)
        .macGlassCard(cornerRadius: 15)
        .onAppear { findFocused = true }
        .onChange(of: store.findQuery) { _, _ in store.recomputeFindMatches() }
        .onChange(of: store.findCaseSensitive) { _, _ in store.recomputeFindMatches() }
        .onChange(of: store.findWholeWord) { _, _ in store.recomputeFindMatches() }
        .onChange(of: store.findUseRegex) { _, _ in store.recomputeFindMatches() }
    }

    private var matchBadge: String {
        if store.findError != nil { return "Err" }
        if store.findMatches.isEmpty { return "0/0" }
        return "\((store.activeMatchIndex ?? 0) + 1)/\(store.findMatches.count)"
    }

    private func optionPill(_ title: String, help: String, isOn: Binding<Bool>) -> some View {
        let tint = store.settings.accentPalette.swiftUIColor
        return Button {
            isOn.wrappedValue.toggle()
        } label: {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(isOn.wrappedValue ? tint : Color.secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(isOn.wrappedValue ? tint.opacity(0.15) : Color.primary.opacity(0.04))
                )
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct MacTagPopover: View {
    let onInsert: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let tags: [(String, String, String, String)] = [
        ("Title (H1)", "# Heading", "textformat.size.larger", "# "),
        ("Section (H2)", "## Section", "textformat.size", "## "),
        ("Bold", "**bold**", "bold", "**bold**"),
        ("Italic", "*italic*", "italic", "*italic*"),
        ("Inline Code", "`code`", "chevron.left.forwardslash.chevron.right", "`code`"),
        ("Checklist", "- [ ] Task", "checkmark.circle", "- [ ] "),
        ("Bullet List", "- Item", "list.bullet", "- "),
        ("Quote", "> Quote", "text.quote", "> "),
        ("Code Block", "```code```", "terminal", "```\n\n```\n"),
        ("Table", "2-column", "tablecells", "| Column 1 | Column 2 |\n| --- | --- |\n| Value 1 | Value 2 |\n"),
        ("Meeting Notes", "Template", "person.2", "# Meeting Notes\n\n## Agenda\n- \n\n## Action Items\n- [ ] \n"),
        ("Daily To-Do", "Template", "checklist", "# Today\n- [ ] Priority 1\n- [ ] Priority 2\n- [ ] Priority 3\n"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Templates & Tags")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.bottom, 2)

            LazyVGrid(columns: [GridItem(.fixed(156)), GridItem(.fixed(156))], spacing: 7) {
                ForEach(tags, id: \.0) { item in
                    Button {
                        onInsert(item.3)
                        dismiss()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: item.2)
                                .font(.system(size: 13))
                                .foregroundStyle(.tint)
                                .frame(width: 18)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.0)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(.primary)
                                Text(item.1)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
    }
}

struct MacGoToLineSheet: View {
    @ObservedObject var store: MacDocumentStore
    @State private var lineInput = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Go to Line")
                .font(.headline)
            Text("Enter a line number between 1 and \(store.activeTab?.lineCount ?? 1):")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            TextField("Line number", text: $lineInput)
                .textFieldStyle(.roundedBorder)
                .onSubmit { jump() }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Go to Line") { jump() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 320)
        .onAppear {
            if let tab = store.activeTab {
                lineInput = "\(tab.lineAndCol(forUtf16Offset: store.selectedRange.location).0)"
            }
        }
    }

    private func jump() {
        if let n = Int(lineInput.trimmingCharacters(in: .whitespaces)), n >= 1 {
            store.jumpToLine(n)
            dismiss()
        }
    }
}

struct MacInsertLinkSheet: View {
    @ObservedObject var store: MacDocumentStore
    @State private var label = ""
    @State private var url = "https://"
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Insert Link")
                .font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                Text("Display text")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("Link title", text: $label)
                    .textFieldStyle(.roundedBorder)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("URL")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("https://example.com", text: $url)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { insert() }
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Insert") { insert() }
                    .keyboardShortcut(.defaultAction)
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear {
            if let tv = store.textView, tv.selectedRange().length > 0 {
                let sel = (tv.string as NSString).substring(with: tv.selectedRange())
                if !sel.contains("\n") && sel.count <= 80 {
                    label = sel
                }
            }
        }
    }

    private func insert() {
        let trimmedURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalLabel = trimmedLabel.isEmpty ? trimmedURL : trimmedLabel
        store.insertRichLink(label: finalLabel, url: trimmedURL)
        dismiss()
    }
}

/// Native Apple macOS Settings window (`⌘,`).
struct MacSettingsView: View {
    @ObservedObject var store: MacDocumentStore

    var body: some View {
        TabView {
            Form {
                Picker("App Theme", selection: $store.settings.theme) {
                    ForEach(MacThemeOption.allCases) { opt in
                        Text(opt.rawValue).tag(opt)
                    }
                }

                LabeledContent("Accent Color") {
                    HStack(spacing: 10) {
                        ForEach(MacAccentPalette.allCases) { pal in
                            Button {
                                store.settings.accentPalette = pal
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(pal.swiftUIColor)
                                        .frame(width: 20, height: 20)
                                    if store.settings.accentPalette == pal {
                                        Circle()
                                            .strokeBorder(.white, lineWidth: 2)
                                            .frame(width: 14, height: 14)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .help(pal.rawValue)
                        }
                    }
                }

                Toggle("Restore open notes on startup", isOn: $store.settings.restoreSession)
                Toggle("Show floating Status HUD (Ln · Col)", isOn: $store.settings.showStatusBar)

                Section {
                    Button("Reset All Settings to Defaults", role: .destructive) {
                        store.resetSettings()
                    }
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("General", systemImage: "gearshape")
            }

            Form {
                Picker("Font Family", selection: $store.settings.font) {
                    ForEach(MacFontChoice.allCases) { font in
                        Text(font.rawValue).tag(font)
                    }
                }

                HStack {
                    Text("Font Size")
                    Slider(value: $store.settings.fontSize, in: 11...32, step: 1)
                    Text("\(Int(store.settings.fontSize)) pt")
                        .monospacedDigit()
                        .frame(width: 44, alignment: .trailing)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Preview")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("The quick brown fox jumps over the lazy dog.\nXin chào Việt Nam! 0123456789")
                        .font(Font(store.settings.font.nsFont(size: CGFloat(store.settings.fontSize))))
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 0.8)
                        )
                }

                Section("Editor") {
                    Toggle("Word Wrap", isOn: $store.settings.wordWrap)
                    Toggle("Show Line Numbers", isOn: $store.settings.showLineNumbers)
                    Toggle("Show Column Ruler", isOn: $store.settings.showColumnRuler)
                    Toggle("Auto-Indent & Checklist Continue", isOn: $store.settings.autoIndent)
                    Toggle("Spell Check", isOn: $store.settings.spellCheck)
                }
            }
            .formStyle(.grouped)
            .tabItem {
                Label("Editor & Font", systemImage: "textformat")
            }

            Form {
                Toggle("Auto-sync notes with iCloud Drive", isOn: $store.settings.icloudSyncEnabled)
                LabeledContent("Shared Folder") {
                    Text(store.icloudFolderURL != nil ? "iCloud Drive / McNotepad" : "Not available")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Button("Sync Now") { store.syncICloudNow() }
                    Button("Open in Finder") { store.openICloudFolderInFinder() }
                }
                Text("Notes saved in iCloud Drive / McNotepad sync automatically between McNotepad on macOS and iPhone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .formStyle(.grouped)
            .tabItem {
                Label("iCloud Drive", systemImage: "icloud")
            }
        }
        .frame(width: 500, height: 400)
        .onChange(of: store.settings) { _, _ in
            store.saveSettings()
        }
    }
}
