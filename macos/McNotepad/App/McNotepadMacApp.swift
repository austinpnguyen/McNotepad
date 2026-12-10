import AppKit
import SwiftUI

final class AppLifecycleDelegate: NSObject, NSApplicationDelegate {
    var onTerminate: (() -> Void)?
    var onOpenURLs: (([URL]) -> Void)?

    func applicationWillTerminate(_ notification: Notification) {
        onTerminate?()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        onOpenURLs?(urls)
    }
}

@main
struct McNotepadMacApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycleDelegate.self) var appDelegate
    @StateObject private var store = MacDocumentStore()

    var body: some Scene {
        WindowGroup(store.activeTab?.displayTitle ?? "McNotepad") {
            MacMainView(store: store)
                .frame(minWidth: 680, minHeight: 420)
                .onAppear {
                    appDelegate.onTerminate = { store.saveSessionNow() }
                    appDelegate.onOpenURLs = { urls in
                        for url in urls { store.openURL(url) }
                    }
                }
        }
        .defaultSize(width: 1020, height: 680)
        .windowStyle(.automatic)
        .commands {
            // Native Apple File Menu
            CommandGroup(replacing: .newItem) {
                Button("New Tab") { store.newTab() }
                    .keyboardShortcut("t", modifiers: .command)
                Button("New iCloud Note") { store.newICloudNote() }
                    .keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Open…") { store.openFileDialog() }
                    .keyboardShortcut("o", modifiers: .command)

                Menu("Open Recent") {
                    if store.settings.recentFiles.isEmpty {
                        Text("No Recent Files")
                    } else {
                        ForEach(store.settings.recentFiles, id: \.self) { path in
                            Button(URL(fileURLWithPath: path).lastPathComponent) {
                                store.openURL(URL(fileURLWithPath: path))
                            }
                        }
                        Divider()
                        Button("Clear Menu") {
                            store.settings.recentFiles.removeAll()
                            store.saveSettings()
                        }
                    }
                }

                Divider()
                Button("Reopen Closed Tab") { store.reopenClosedTab() }
                    .keyboardShortcut("t", modifiers: [.command, .shift])
                Button("Close Tab") {
                    if let id = store.activeTabID { store.closeTab(id) }
                }
                .keyboardShortcut("w", modifiers: .command)
            }

            CommandGroup(replacing: .saveItem) {
                Button("Save") { store.saveActiveTab() }
                    .keyboardShortcut("s", modifiers: .command)
                Button("Save As…") { store.saveActiveTabAs() }
                    .keyboardShortcut("s", modifiers: [.command, .shift])
                Button("Save All") { store.saveAllTabs() }
                    .keyboardShortcut("s", modifiers: [.command, .option])
            }

            CommandGroup(replacing: .printItem) {
                Button("Print…") { store.printActiveDocument() }
                    .keyboardShortcut("p", modifiers: .command)
            }

            // Native Apple Edit Menu additions (Find, Replace, Go To, Time/Date, Search Web)
            CommandGroup(after: .pasteboard) {
                Divider()
                Button("Find…") {
                    store.showFindBar = true
                    store.showReplaceRow = false
                    store.recomputeFindMatches()
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("Find & Replace…") {
                    store.showFindBar = true
                    store.showReplaceRow = true
                    store.recomputeFindMatches()
                }
                .keyboardShortcut("h", modifiers: .command)

                Button("Find Next") { store.findNext() }
                    .keyboardShortcut("g", modifiers: .command)

                Button("Find Previous") { store.findPrev() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])

                Button("Go to Line…") { store.showGoToLineSheet = true }
                    .keyboardShortcut("l", modifiers: .command)

                Divider()
                Button("Insert Time/Date") { store.insertTimestamp() }
                    .keyboardShortcut(.init(Character(UnicodeScalar(NSF5FunctionKey)!)), modifiers: [])

                Button("Search the Web") { store.searchWebSelection() }
                    .keyboardShortcut("e", modifiers: .command)
            }

            // Native Apple Format Menu
            CommandMenu("Format") {
                Button("Bold") { store.applyRustFormat(.bold) }
                    .keyboardShortcut("b", modifiers: .command)
                Button("Italic") { store.applyRustFormat(.italic) }
                    .keyboardShortcut("i", modifiers: .command)
                Button("Inline Code") { store.applyRustFormat(.inlineCode) }
                Divider()
                Button("Title (H1)") { store.applyRustFormat(.heading1) }
                Button("Heading (H2)") { store.applyRustFormat(.heading2) }
                Button("Subheading (H3)") { store.applyRustFormat(.heading3) }
                Button("Body Text") { store.applyRustFormat(.body) }
                Divider()
                Button("Bulleted List") { store.applyRustFormat(.bulletList) }
                Button("Numbered List") { store.applyRustFormat(.numberedList) }
                Button("Checklist (- [ ])") { store.applyRustFormat(.checklist) }
                Button("Insert Link…") { store.showInsertLinkSheet = true }
                    .keyboardShortcut("k", modifiers: .command)
                Button("Clear Formatting") { store.applyRustFormat(.clearFormatting) }
                Divider()
                Toggle("Word Wrap", isOn: $store.settings.wordWrap)
                    .keyboardShortcut("z", modifiers: .option)
            }

            // Native Apple View Menu
            CommandGroup(after: .toolbar) {
                Button("Zoom In") { store.settings.zoomIn(); store.saveSettings() }
                    .keyboardShortcut("=", modifiers: .command)
                Button("Zoom Out") { store.settings.zoomOut(); store.saveSettings() }
                    .keyboardShortcut("-", modifiers: .command)
                Button("Restore Default Zoom") { store.settings.resetZoom(); store.saveSettings() }
                    .keyboardShortcut("0", modifiers: .command)
                Divider()
                Toggle("Markdown Preview", isOn: $store.isPreviewingMarkdown)
                    .keyboardShortcut("m", modifiers: [.command, .shift])
                Toggle("Formatting Toolbar", isOn: $store.settings.showFormattingBar)
                Toggle("Status Bar", isOn: $store.settings.showStatusBar)
                Toggle("Line Numbers", isOn: $store.settings.showLineNumbers)
                Divider()
                Button("Sync iCloud Drive Now") { store.syncICloudNow() }
                Button("Open iCloud Folder in Finder") { store.openICloudFolderInFinder() }
            }
        }

        Settings {
            MacSettingsView(store: store)
        }
    }
}
