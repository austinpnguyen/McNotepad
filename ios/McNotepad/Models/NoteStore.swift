import Foundation
import SwiftUI

@MainActor
final class NoteStore: ObservableObject {
    @Published var tabs: [NoteTab] = []
    @Published var activeTabID: UUID?
    @Published var settings: AppSettings = AppSettings()
    @Published var railMode: LeftRailMode = .hidden
    @Published var searchFilter: String = ""
    @Published var showingTrash: Bool = false
    let cloudSync = CloudSyncManager()

    private var saveWorkItem: DispatchWorkItem?
    private var cloudPushWorkItem: DispatchWorkItem?
    private var syncTimer: Timer?
    private let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }()
    private let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    private struct PersistedState: Codable {
        var tabs: [NoteTab]
        var activeTabID: UUID?
        var settings: AppSettings
    }

    init() {
        loadFromDisk()
        railMode = settings.defaultRailMode
        ensureAtLeastOneActiveTab()
        startCloudSyncTimer()
        if cloudSync.isConnected {
            syncFromCloud()
        }
    }

    func connectICloudFolder(_ url: URL) {
        cloudSync.connectFolder(url: url)
        syncFromCloud()
        pushAllActiveTabsToCloud()
    }

    func syncNow() {
        guard cloudSync.isConnected else { return }
        pushAllActiveTabsToCloud()
        syncFromCloud()
    }

    func syncFromCloud() {
        guard cloudSync.isConnected else { return }
        let remoteFiles = cloudSync.pullChangedFiles()
        var changed = false

        for file in remoteFiles {
            if let idx = tabs.firstIndex(where: { $0.syncFileName == file.filename && !$0.isTrashed }) {
                if tabs[idx].content != file.content && file.modifiedAt >= tabs[idx].updatedAt.addingTimeInterval(-1.0) {
                    tabs[idx].content = file.content
                    tabs[idx].lineEnding = file.lineEnding
                    tabs[idx].encoding = file.encoding
                    tabs[idx].updatedAt = file.modifiedAt
                    changed = true
                }
            } else {
                let stem = (file.filename as NSString).deletingPathExtension
                let newTab = NoteTab(
                    customTitle: stem,
                    content: file.content,
                    createdAt: file.modifiedAt,
                    updatedAt: file.modifiedAt,
                    lineEnding: file.lineEnding,
                    encoding: file.encoding,
                    syncFileName: file.filename
                )
                tabs.insert(newTab, at: 0)
                changed = true
            }
        }

        if changed {
            ensureAtLeastOneActiveTab()
            scheduleSave()
        }
    }

    private func pushAllActiveTabsToCloud() {
        guard cloudSync.isConnected else { return }
        for i in tabs.indices where !tabs[i].isTrashed {
            if tabs[i].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && tabs[i].syncFileName == nil {
                continue
            }
            if let filename = cloudSync.pushNote(tabs[i]) {
                tabs[i].syncFileName = filename
            }
        }
        scheduleSave()
    }

    private func scheduleCloudPush(for id: UUID) {
        guard cloudSync.isConnected else { return }
        cloudPushWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self,
                  let idx = self.tabs.firstIndex(where: { $0.id == id && !$0.isTrashed })
            else { return }
            if let filename = self.cloudSync.pushNote(self.tabs[idx]) {
                self.tabs[idx].syncFileName = filename
                self.scheduleSave()
            }
        }
        cloudPushWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: item)
    }

    private func startCloudSyncTimer() {
        syncTimer?.invalidate()
        syncTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncFromCloud()
            }
        }
    }

    var activeTabs: [NoteTab] {
        let base = tabs.filter { !$0.isTrashed }
        let sorted = base.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return false
        }
        let q = searchFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return sorted }
        return sorted.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(q)
                || $0.content.localizedCaseInsensitiveContains(q)
        }
    }

    var trashedTabs: [NoteTab] {
        tabs.filter { $0.isTrashed }
            .sorted { ($0.trashedAt ?? $0.updatedAt) > ($1.trashedAt ?? $1.updatedAt) }
    }

    var activeTabIndex: Int? {
        guard let id = activeTabID else { return nil }
        return tabs.firstIndex(where: { $0.id == id && !$0.isTrashed })
    }

    var activeTab: NoteTab? {
        guard let idx = activeTabIndex else { return nil }
        return tabs[idx]
    }

    func selectTab(_ id: UUID) {
        if let idx = tabs.firstIndex(where: { $0.id == id && !$0.isTrashed }) {
            activeTabID = tabs[idx].id
            showingTrash = false
            // Classic Windows Notepad `.LOG` behavior when opening a tab
            if tabs[idx].content.hasPrefix(".LOG\n") || tabs[idx].content == ".LOG" {
                let prefix = tabs[idx].content.hasSuffix("\n") ? "" : "\n"
                tabs[idx].content += "\(prefix)\(NoteTab.currentTimestampString())\n"
                tabs[idx].updatedAt = Date()
            }
            scheduleSave()
        }
    }

    @discardableResult
    func createNewTab(title: String? = nil, content: String = "", select: Bool = true) -> NoteTab {
        let tab = NoteTab(customTitle: title, content: content)
        // Insert right after pinned tabs so new notes are immediately visible near the top
        let insertIdx = tabs.firstIndex(where: { !$0.isPinned && !$0.isTrashed }) ?? tabs.count
        tabs.insert(tab, at: insertIdx)
        if select {
            activeTabID = tab.id
            showingTrash = false
        }
        scheduleSave()
        return tab
    }

    func duplicateTab(_ id: UUID) {
        guard let orig = tabs.first(where: { $0.id == id }) else { return }
        let copyTitle = orig.customTitle.map { "\($0) Copy" }
        _ = createNewTab(title: copyTitle, content: orig.content, select: true)
    }

    func togglePin(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[idx].isPinned.toggle()
        scheduleSave()
    }

    func renameTab(_ id: UUID, newTitle: String) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        tabs[idx].customTitle = trimmed.isEmpty ? nil : trimmed
        tabs[idx].updatedAt = Date()
        scheduleSave()
    }

    func updateContent(for id: UUID, content: String) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        if tabs[idx].content != content {
            tabs[idx].content = content
            tabs[idx].updatedAt = Date()
            scheduleSave()
            scheduleCloudPush(for: id)
        }
    }

    func updateCursor(for id: UUID, location: Int) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[idx].cursorLocation = location
    }

    func setLineEnding(for id: UUID, style: LineEndingStyle) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[idx].lineEnding = style
        tabs[idx].updatedAt = Date()
        scheduleSave()
    }

    func setEncoding(for id: UUID, style: TextEncodingStyle) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[idx].encoding = style
        tabs[idx].updatedAt = Date()
        scheduleSave()
    }

    func moveTabToTrash(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        if let syncedName = tabs[idx].syncFileName {
            cloudSync.removeFile(named: syncedName)
            tabs[idx].syncFileName = nil
        }
        // If empty and untitled, remove immediately instead of cluttering trash
        if tabs[idx].content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (tabs[idx].customTitle == nil || tabs[idx].customTitle!.isEmpty)
        {
            tabs.remove(at: idx)
        } else {
            tabs[idx].isTrashed = true
            tabs[idx].isPinned = false
            tabs[idx].trashedAt = Date()
        }
        ensureAtLeastOneActiveTab()
        scheduleSave()
    }

    func restoreFromTrash(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        tabs[idx].isTrashed = false
        tabs[idx].trashedAt = nil
        activeTabID = tabs[idx].id
        showingTrash = false
        scheduleSave()
    }

    func deletePermanently(_ id: UUID) {
        tabs.removeAll { $0.id == id }
        ensureAtLeastOneActiveTab()
        scheduleSave()
    }

    func emptyTrash() {
        tabs.removeAll { $0.isTrashed }
        scheduleSave()
    }

    func moveActiveTabs(from source: IndexSet, to destination: Int) {
        var visible = activeTabs
        visible.move(fromOffsets: source, toOffset: destination)
        let trashed = tabs.filter { $0.isTrashed }
        tabs = visible + trashed
        scheduleSave()
    }

    func importFile(from url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }

        var encoding: TextEncodingStyle = .utf8
        let rawText: String
        if data.starts(with: [0xEF, 0xBB, 0xBF]), let s = String(data: data.dropFirst(3), encoding: .utf8) {
            encoding = .utf8Bom
            rawText = s
        } else if data.starts(with: [0xFF, 0xFE]), let s = String(data: data.dropFirst(2), encoding: .utf16LittleEndian) {
            encoding = .utf16Le
            rawText = s
        } else if data.starts(with: [0xFE, 0xFF]), let s = String(data: data.dropFirst(2), encoding: .utf16BigEndian) {
            encoding = .utf16Be
            rawText = s
        } else if let s = String(data: data, encoding: .utf8) {
            encoding = .utf8
            rawText = s
        } else {
            rawText = String(decoding: data, as: UTF8.self)
        }

        let lineEnding: LineEndingStyle = rawText.contains("\r\n")
            ? .crlf
            : (rawText.contains("\r") && !rawText.contains("\n") ? .cr : .lf)
        let normalized = rawText.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")

        var tab = NoteTab(
            customTitle: url.lastPathComponent,
            content: normalized,
            lineEnding: lineEnding,
            encoding: encoding
        )
        if normalized.hasPrefix(".LOG\n") || normalized == ".LOG" {
            let prefix = normalized.hasSuffix("\n") ? "" : "\n"
            tab.content += "\(prefix)\(NoteTab.currentTimestampString())\n"
        }
        tabs.insert(tab, at: 0)
        activeTabID = tab.id
        showingTrash = false
        scheduleSave()
    }

    func exportURL(for tab: NoteTab) -> URL? {
        let safeName = tab.displayTitle
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let baseName = safeName.isEmpty ? "Untitled" : safeName
        let filename = baseName.contains(".") ? baseName : "\(baseName).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
        do {
            try tab.encodedData().write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    func resetSettings() {
        settings = AppSettings()
        railMode = settings.defaultRailMode
        scheduleSave()
    }

    func saveNow() {
        saveWorkItem?.cancel()
        persistToDisk()
    }

    func scheduleSave() {
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.persistToDisk()
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    private func ensureAtLeastOneActiveTab() {
        if let activeID = activeTabID,
           tabs.contains(where: { $0.id == activeID && !$0.isTrashed })
        {
            return
        }
        if let first = tabs.first(where: { !$0.isTrashed }) {
            activeTabID = first.id
        } else {
            let welcome = NoteTab(
                customTitle: nil,
                content: ""
            )
            tabs.insert(welcome, at: 0)
            activeTabID = welcome.id
        }
    }

    private static var storageDirectory: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dir = docs.appendingPathComponent("McNotepad", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var stateFileURL: URL {
        storageDirectory.appendingPathComponent("session.json")
    }

    private func loadFromDisk() {
        guard let data = try? Data(contentsOf: Self.stateFileURL),
              let state = try? decoder.decode(PersistedState.self, from: data)
        else {
            tabs = [
                NoteTab(
                    customTitle: "Welcome",
                    content: """
                    Welcome to McNotepad!
                    Fast, clean plain-text notes with left-side tabs.

                    Tips:
                    - [ ] Tap tabs on the left to switch instantly
                    - [ ] Tap the sidebar icon to expand or hide the left tab rail
                    - [ ] Tap + at the bottom left for a new note
                    - [ ] Use Find & Replace, Go To Line, and F5 timestamps anytime
                    """
                ),
            ]
            activeTabID = tabs.first?.id
            return
        }
        tabs = state.tabs
        activeTabID = state.activeTabID
        settings = state.settings
    }

    private func persistToDisk() {
        let state = PersistedState(tabs: tabs, activeTabID: activeTabID, settings: settings)
        guard let data = try? encoder.encode(state) else { return }
        try? data.write(to: Self.stateFileURL, options: .atomic)
    }
}
