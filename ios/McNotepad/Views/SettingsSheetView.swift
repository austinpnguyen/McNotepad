import SwiftUI
import UniformTypeIdentifiers

struct SettingsSheetView: View {
    @ObservedObject var store: NoteStore
    @ObservedObject var cloudSync: CloudSyncManager
    @Environment(\.dismiss) private var dismiss
    @State private var showFolderPicker = false

    init(store: NoteStore) {
        self.store = store
        self.cloudSync = store.cloudSync
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Appearance") {
                    Picker("App theme", selection: $store.settings.theme) {
                        ForEach(AppThemeOption.allCases) { opt in
                            Text(opt.rawValue).tag(opt)
                        }
                    }

                    HStack {
                        Text("Accent color")
                        Spacer()
                        HStack(spacing: 12) {
                            ForEach(iOSAccentPalette.allCases) { pal in
                                Button {
                                    store.settings.accentPalette = pal
                                } label: {
                                    ZStack {
                                        Circle()
                                            .fill(pal.swiftUIColor)
                                            .frame(width: 24, height: 24)
                                        if store.settings.accentPalette == pal {
                                            Circle()
                                                .strokeBorder(.white, lineWidth: 2.2)
                                                .frame(width: 16, height: 16)
                                        }
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Picker("Left tab bar on launch", selection: $store.settings.defaultRailMode) {
                        ForEach(LeftRailMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .onChange(of: store.settings.defaultRailMode) { _, newValue in
                        store.railMode = newValue
                    }
                }

                Section("Font") {
                    Picker("Family", selection: $store.settings.font) {
                        ForEach(EditorFontOption.allCases) { opt in
                            Text(opt.rawValue).tag(opt)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Size")
                            Spacer()
                            Text("\(Int(store.settings.fontSize)) pt")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $store.settings.fontSize, in: 11...28, step: 1)
                    }

                    // Live Font Preview (exact Windows 11 Notepad preview style)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Preview")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("The quick brown fox jumps over the lazy dog.\nXin chào Việt Nam! 0123456789")
                            .font(Font(store.settings.font.uiFont(size: CGFloat(store.settings.fontSize))))
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
                    }
                    .padding(.vertical, 4)
                }

                Section("Text Editing") {
                    Toggle("Word wrap", isOn: $store.settings.wordWrap)
                    Toggle("Show line numbers (left margin)", isOn: $store.settings.showLineNumbers)
                    Toggle("Show status bar (Ln, Col)", isOn: $store.settings.showStatusBar)
                    Toggle("Keyboard quick toolbar", isOn: $store.settings.showKeyboardToolbar)
                    Toggle("Auto-indent & checklist continue", isOn: $store.settings.autoIndent)
                    Toggle("Spell check & autocorrect", isOn: $store.settings.spellCheck)
                }

                Section {
                    HStack {
                        Label(
                            cloudSync.isConnected ? "iCloud Drive: \(cloudSync.folderName)" : "Not Connected",
                            systemImage: cloudSync.isConnected ? "icloud.fill" : "icloud.slash"
                        )
                        .foregroundStyle(cloudSync.isConnected ? Color.accentColor : Color.secondary)
                        Spacer()
                        if let last = cloudSync.lastSyncDate {
                            Text(last, style: .time)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Button {
                        showFolderPicker = true
                    } label: {
                        Label(
                            cloudSync.isConnected ? "Change iCloud Drive Folder" : "Connect iCloud Drive/McNotepad",
                            systemImage: "folder.badge.gearshape"
                        )
                    }

                    if cloudSync.isConnected {
                        Button {
                            store.syncNow()
                        } label: {
                            Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                        }

                        Button("Disconnect iCloud Sync", role: .destructive) {
                            cloudSync.disconnect()
                        }
                    }
                } header: {
                    Text("iCloud Drive Sync (Mac ↔ iPhone)")
                } footer: {
                    Text("Select the McNotepad folder inside iCloud Drive to sync plain-text notes automatically with McNotepad on macOS.")
                }

                Section("Trash") {
                    HStack {
                        Text("Items in Trash")
                        Spacer()
                        Text("\(store.trashedTabs.count)")
                            .foregroundStyle(.secondary)
                    }
                    if !store.trashedTabs.isEmpty {
                        Button("Empty Trash", role: .destructive) {
                            store.emptyTrash()
                        }
                    }
                }

                Section("About McNotepad") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("McNotepad 1.0.0")
                            .font(.headline)
                        Text("Fast, plain-text Notes replacement for iPhone with left-side tabs and Windows 11 Notepad features.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)

                    Button("Reset settings to defaults", role: .destructive) {
                        store.resetSettings()
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        store.saveNow()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onChange(of: store.settings) { _, _ in
                store.scheduleSave()
            }
            .fileImporter(
                isPresented: $showFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let folderURL = urls.first {
                    store.connectICloudFolder(folderURL)
                }
            }
        }
    }
}
