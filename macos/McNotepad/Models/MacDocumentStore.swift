import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum MacThemeOption: String, Codable, CaseIterable, Identifiable {
    case system = "Use system setting"
    case light = "Light"
    case dark = "Dark"
    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Curated Apple Design Award-inspired accent personalities (defaults to Warm Amber like Apple Notes).
enum MacAccentPalette: String, Codable, CaseIterable, Identifiable {
    case warmAmber = "Warm Amber"
    case cobalt = "Cobalt Ink"
    case crimson = "Editorial Crimson"
    case graphite = "Monochrome Ink"
    case system = "macOS Accent"

    var id: String { rawValue }

    var swiftUIColor: Color {
        switch self {
        case .warmAmber: return Color(red: 0.85, green: 0.47, blue: 0.02) // #D97706
        case .cobalt: return Color(red: 0.15, green: 0.39, blue: 0.92)    // #2563EB
        case .crimson: return Color(red: 0.76, green: 0.25, blue: 0.05)   // #C2410C
        case .graphite: return Color(red: 0.35, green: 0.36, blue: 0.40)
        case .system: return Color.accentColor
        }
    }

    var nsColor: NSColor {
        switch self {
        case .warmAmber: return NSColor(calibratedRed: 0.85, green: 0.47, blue: 0.02, alpha: 1.0)
        case .cobalt: return NSColor(calibratedRed: 0.15, green: 0.39, blue: 0.92, alpha: 1.0)
        case .crimson: return NSColor(calibratedRed: 0.76, green: 0.25, blue: 0.05, alpha: 1.0)
        case .graphite: return NSColor.secondaryLabelColor
        case .system: return NSColor.controlAccentColor
        }
    }
}

enum MacFontChoice: String, Codable, CaseIterable, Identifiable {
    case sfPro = "SF Pro"
    case newYork = "New York"
    case sfMono = "SF Mono"
    case menlo = "Menlo"
    case helveticaNeue = "Helvetica Neue"

    var id: String { rawValue }

    func nsFont(size: CGFloat) -> NSFont {
        switch self {
        case .sfPro:
            return NSFont.systemFont(ofSize: size, weight: .regular)
        case .sfMono:
            return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .menlo:
            return NSFont(name: "Menlo-Regular", size: size) ?? NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        case .newYork:
            if let desc = NSFontDescriptor.preferredFontDescriptor(forTextStyle: .body).withDesign(.serif) {
                return NSFont(descriptor: desc, size: size) ?? NSFont.systemFont(ofSize: size)
            }
            return NSFont.systemFont(ofSize: size)
        case .helveticaNeue:
            return NSFont(name: "HelveticaNeue", size: size) ?? NSFont.systemFont(ofSize: size)
        }
    }
}

struct MacAppSettings: Codable, Equatable {
    var theme: MacThemeOption = .system
    var accentPalette: MacAccentPalette = .warmAmber
    var font: MacFontChoice = .sfPro
    var fontSize: Double = 15
    var zoomPercent: Int = 100
    var wordWrap: Bool = true
    var showStatusBar: Bool = true
    var showFormattingBar: Bool = true
    var showLineNumbers: Bool = true
    var showColumnRuler: Bool = false
    var restoreSession: Bool = true
    var autoIndent: Bool = true
    var spellCheck: Bool = false
    var icloudSyncEnabled: Bool = true
    var recentFiles: [String] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(MacThemeOption.self, forKey: .theme) ?? .system
        accentPalette = try c.decodeIfPresent(MacAccentPalette.self, forKey: .accentPalette) ?? .warmAmber
        font = try c.decodeIfPresent(MacFontChoice.self, forKey: .font) ?? .sfPro
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 15
        zoomPercent = try c.decodeIfPresent(Int.self, forKey: .zoomPercent) ?? 100
        wordWrap = try c.decodeIfPresent(Bool.self, forKey: .wordWrap) ?? true
        showStatusBar = try c.decodeIfPresent(Bool.self, forKey: .showStatusBar) ?? true
        showFormattingBar = try c.decodeIfPresent(Bool.self, forKey: .showFormattingBar) ?? true
        showLineNumbers = try c.decodeIfPresent(Bool.self, forKey: .showLineNumbers) ?? true
        showColumnRuler = try c.decodeIfPresent(Bool.self, forKey: .showColumnRuler) ?? false
        restoreSession = try c.decodeIfPresent(Bool.self, forKey: .restoreSession) ?? true
        autoIndent = try c.decodeIfPresent(Bool.self, forKey: .autoIndent) ?? true
        spellCheck = try c.decodeIfPresent(Bool.self, forKey: .spellCheck) ?? false
        icloudSyncEnabled = try c.decodeIfPresent(Bool.self, forKey: .icloudSyncEnabled) ?? true
        recentFiles = try c.decodeIfPresent([String].self, forKey: .recentFiles) ?? []
    }

    var effectiveFontSize: CGFloat {
        CGFloat(min(max(fontSize * Double(zoomPercent) / 100.0, 9), 72))
    }

    mutating func zoomIn() { zoomPercent = min(zoomPercent + 10, 400) }
    mutating func zoomOut() { zoomPercent = max(zoomPercent - 10, 50) }
    mutating func resetZoom() { zoomPercent = 100 }
}

struct MacNoteTab: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var filePath: String?
    var untitledNumber: Int = 1
    var content: String = ""
    var encoding: MacTextEncoding = .utf8
    var lineEnding: MacLineEnding = .lf
    var isDirty: Bool = false
    var isICloudNote: Bool = false
    var updatedAt: Date = Date()

    init(
        id: UUID = UUID(),
        filePath: String? = nil,
        untitledNumber: Int = 1,
        content: String = "",
        encoding: MacTextEncoding = .utf8,
        lineEnding: MacLineEnding = .lf,
        isDirty: Bool = false,
        isICloudNote: Bool = false,
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.filePath = filePath
        self.untitledNumber = untitledNumber
        self.content = content
        self.encoding = encoding
        self.lineEnding = lineEnding
        self.isDirty = isDirty
        self.isICloudNote = isICloudNote
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        filePath = try c.decodeIfPresent(String.self, forKey: .filePath)
        untitledNumber = try c.decodeIfPresent(Int.self, forKey: .untitledNumber) ?? 1
        content = try c.decodeIfPresent(String.self, forKey: .content) ?? ""
        encoding = try c.decodeIfPresent(MacTextEncoding.self, forKey: .encoding) ?? .utf8
        lineEnding = try c.decodeIfPresent(MacLineEnding.self, forKey: .lineEnding) ?? .lf
        isDirty = try c.decodeIfPresent(Bool.self, forKey: .isDirty) ?? false
        isICloudNote = try c.decodeIfPresent(Bool.self, forKey: .isICloudNote) ?? false
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    var displayTitle: String {
        if let path = filePath {
            let name = URL(fileURLWithPath: path).lastPathComponent
            if name.hasSuffix(".txt") || name.hasSuffix(".md") {
                return (name as NSString).deletingPathExtension
            }
            return name
        }
        for line in content.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let cleaned = trimmed
                    .replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "^-\\s*\\[[ xX]\\]\\s*", with: "", options: .regularExpression)
                return String((cleaned.isEmpty ? trimmed : cleaned).prefix(38))
            }
        }
        return untitledNumber <= 1 ? "Untitled Note" : "Untitled \(untitledNumber)"
    }

    /// Clean 1-line secondary preview for the Apple Notes-style floating sidebar.
    var previewSnippet: String {
        let lines = content
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return "Empty note" }
        let startIdx = (filePath == nil && lines.count > 1) ? 1 : 0
        let raw = lines[startIdx]
            .replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression)
            .replacingOccurrences(of: "^-\\s*\\[[ xX]\\]\\s*", with: "", options: .regularExpression)
            .replacingOccurrences(of: "^-\\s+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
        return raw.isEmpty ? "No additional text" : raw
    }

    var charCountExcludingNewlines: Int {
        content.reduce(0) { $0 + ($1 == "\n" || $1 == "\r" ? 0 : 1) }
    }

    var wordCount: Int {
        content.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
    }

    var lineCount: Int {
        max(1, content.reduce(1) { $0 + ($1 == "\n" ? 1 : 0) })
    }

    func lineAndCol(forUtf16Offset offset: Int) -> (Int, Int) {
        let ns = content as NSString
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

    func utf16Offset(forLine1Based target: Int) -> Int {
        if target <= 1 { return 0 }
        let ns = content as NSString
        var line = 1
        var i = 0
        while i < ns.length {
            if ns.character(at: i) == 10 {
                line += 1
                if line == target { return i + 1 }
            }
            i += 1
        }
        return ns.length
    }
}

@MainActor
final class MacDocumentStore: ObservableObject {
    @Published var tabs: [MacNoteTab] = []
    @Published var activeTabID: UUID?
    @Published var settings: MacAppSettings = MacAppSettings()
    @Published var isRawMarkdownMode: Bool = false
    @Published var externalRevision: Int = 0
    @Published var showFindBar: Bool = false
    @Published var showReplaceRow: Bool = false
    @Published var findQuery: String = ""
    @Published var replaceQuery: String = ""
    @Published var findCaseSensitive: Bool = false
    @Published var findWholeWord: Bool = false
    @Published var findUseRegex: Bool = false
    @Published var findMatches: [NSRange] = []
    @Published var activeMatchIndex: Int? = nil
    @Published var findError: String? = nil
    @Published var selectedRange: NSRange = NSRange(location: 0, length: 0)
    @Published var toastMessage: String? = nil
    @Published var showGoToLineSheet: Bool = false
    @Published var showInsertLinkSheet: Bool = false
    @Published var showTagPopover: Bool = false
    @Published var showFormatPopover: Bool = false
    @Published var sidebarFilter: String = ""
    @Published var sidebarVisibility: NavigationSplitViewVisibility = .all

    weak var textView: ProNotepadNSTextView?

    private var closedTabs: [MacNoteTab] = []
    private var untitledCounter: Int = 1
    private var saveTimer: DispatchWorkItem?
    private var cloudTimer: Timer?
    private var cloudMtimes: [String: Date] = [:]

    private struct SessionPayload: Codable {
        var tabs: [MacNoteTab]
        var activeTabID: UUID?
    }

    init() {
        loadSettings()
        if settings.restoreSession {
            loadSession()
        }
        if settings.icloudSyncEnabled {
            syncICloudPull(notify: false)
        }
        ensureAtLeastOneTab()
        startCloudSyncTimer()
    }

    var filteredTabs: [MacNoteTab] {
        let q = sidebarFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return tabs }
        return tabs.filter {
            $0.displayTitle.localizedCaseInsensitiveContains(q)
                || $0.content.localizedCaseInsensitiveContains(q)
        }
    }

    var activeTabIndex: Int? {
        guard let id = activeTabID else { return nil }
        return tabs.firstIndex(where: { $0.id == id })
    }

    var activeTab: MacNoteTab? {
        guard let idx = activeTabIndex else { return nil }
        return tabs[idx]
    }

    var icloudFolderURL: URL? {
        let root = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        guard FileManager.default.fileExists(atPath: root.path) else { return nil }
        let dir = root.appendingPathComponent("McNotepad", isDirectory: true)
        if settings.icloudSyncEnabled && !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    var icloudSyncedCount: Int {
        tabs.filter(\.isICloudNote).count
    }

    func toggleSidebar() {
        withAnimation(.snappy(duration: 0.22)) {
            sidebarVisibility = (sidebarVisibility == .detailOnly) ? .all : .detailOnly
        }
    }

    func showToast(_ message: String) {
        toastMessage = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [weak self] in
            if self?.toastMessage == message {
                self?.toastMessage = nil
            }
        }
    }

    func newTab() {
        untitledCounter += 1
        let tab = MacNoteTab(untitledNumber: untitledCounter, updatedAt: Date())
        tabs.insert(tab, at: 0)
        activeTabID = tab.id
        scheduleSessionSave()
    }

    func duplicateTab(_ id: UUID) {
        guard let orig = tabs.first(where: { $0.id == id }) else { return }
        untitledCounter += 1
        let copy = MacNoteTab(
            untitledNumber: untitledCounter,
            content: orig.content,
            encoding: orig.encoding,
            lineEnding: orig.lineEnding,
            isDirty: true,
            isICloudNote: false,
            updatedAt: Date()
        )
        tabs.insert(copy, at: 0)
        activeTabID = copy.id
        scheduleSessionSave()
    }

    func newICloudNote() {
        guard let dir = icloudFolderURL else {
            showToast("iCloud Drive is not enabled on this Mac")
            return
        }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = allocateUniqueFileURL(in: dir, baseName: "Note")
        let data = RustCore.encode(text: "", encoding: .utf8, lineEnding: .lf)
        try? data.write(to: url, options: .atomic)
        if let mtime = fileModificationDate(url) {
            cloudMtimes[url.path] = mtime
        }
        let tab = MacNoteTab(
            filePath: url.path,
            content: "",
            encoding: .utf8,
            lineEnding: .lf,
            isDirty: false,
            isICloudNote: true,
            updatedAt: Date()
        )
        tabs.insert(tab, at: 0)
        activeTabID = tab.id
        scheduleSessionSave()
        showToast("Created iCloud Drive note")
    }

    func openFileDialog() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.plainText, .text, .utf8PlainText, .data]
        if panel.runModal() == .OK {
            for url in panel.urls {
                openURL(url)
            }
        }
    }

    func openURL(_ url: URL) {
        if let existing = tabs.first(where: { $0.filePath == url.path }) {
            activeTabID = existing.id
            return
        }
        guard let raw = try? Data(contentsOf: url) else {
            showToast("Could not read \(url.lastPathComponent)")
            return
        }
        let decoded = RustCore.decode(data: raw)
        var text = decoded.text
        var dirty = false
        if text == ".LOG" || text.hasPrefix(".LOG\n") {
            let prefix = text.hasSuffix("\n") ? "" : "\n"
            text += "\(prefix)\(currentTimestamp())\n"
            dirty = true
        }
        let inICloud = icloudFolderURL.map { url.deletingLastPathComponent().path == $0.path } ?? false
        let mtime = fileModificationDate(url) ?? Date()
        let tab = MacNoteTab(
            filePath: url.path,
            content: text,
            encoding: decoded.encoding,
            lineEnding: decoded.lineEnding,
            isDirty: dirty,
            isICloudNote: inICloud,
            updatedAt: mtime
        )

        if tabs.count == 1 && tabs[0].filePath == nil && tabs[0].content.isEmpty && !tabs[0].isDirty {
            tabs[0] = tab
        } else {
            tabs.insert(tab, at: 0)
        }
        activeTabID = tab.id
        addRecentFile(url.path)
        scheduleSessionSave()
    }

    func saveActiveTab() {
        guard let idx = activeTabIndex else { return }
        saveTab(at: idx)
    }

    func saveTab(at idx: Int) {
        guard idx < tabs.count else { return }
        if let path = tabs[idx].filePath {
            writeTab(at: idx, to: URL(fileURLWithPath: path))
        } else {
            saveTabAs(at: idx)
        }
    }

    func saveActiveTabAs() {
        guard let idx = activeTabIndex else { return }
        saveTabAs(at: idx)
    }

    func saveTabAs(at idx: Int) {
        guard idx < tabs.count else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = tabs[idx].displayTitle.contains(".")
            ? tabs[idx].displayTitle
            : "\(tabs[idx].displayTitle).txt"
        panel.allowedContentTypes = [.plainText, .utf8PlainText]
        if panel.runModal() == .OK, let url = panel.url {
            writeTab(at: idx, to: url)
            addRecentFile(url.path)
        }
    }

    func saveAllTabs() {
        for i in tabs.indices where tabs[i].isDirty {
            saveTab(at: i)
        }
    }

    private func writeTab(at idx: Int, to url: URL) {
        let data = RustCore.encode(
            text: tabs[idx].content,
            encoding: tabs[idx].encoding,
            lineEnding: tabs[idx].lineEnding
        )
        do {
            try data.write(to: url, options: .atomic)
            tabs[idx].filePath = url.path
            tabs[idx].isDirty = false
            tabs[idx].updatedAt = Date()
            tabs[idx].isICloudNote = icloudFolderURL.map { url.deletingLastPathComponent().path == $0.path } ?? false
            if tabs[idx].isICloudNote, let mtime = fileModificationDate(url) {
                cloudMtimes[url.path] = mtime
            }
            scheduleSessionSave()
            showToast("Saved \(url.lastPathComponent)")
        } catch {
            showToast("Save failed: \(error.localizedDescription)")
        }
    }

    func closeTab(_ id: UUID) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        if tabs[idx].isDirty && !tabs[idx].isICloudNote {
            let alert = NSAlert()
            alert.messageText = "Save changes to \"\(tabs[idx].displayTitle)\"?"
            alert.informativeText = "Your changes will be lost if you don't save them."
            alert.addButton(withTitle: "Save")
            alert.addButton(withTitle: "Don't Save")
            alert.addButton(withTitle: "Cancel")
            let resp = alert.runModal()
            if resp == .alertFirstButtonReturn {
                saveTab(at: idx)
                if tabs[idx].isDirty { return }
            } else if resp == .alertThirdButtonReturn {
                return
            }
        }
        let removed = tabs.remove(at: idx)
        if !removed.content.isEmpty || removed.filePath != nil {
            closedTabs.append(removed)
        }
        if activeTabID == id {
            let nextIdx = min(idx, max(0, tabs.count - 1))
            activeTabID = tabs.indices.contains(nextIdx) ? tabs[nextIdx].id : nil
        }
        ensureAtLeastOneTab()
        scheduleSessionSave()
    }

    func reopenClosedTab() {
        guard let last = closedTabs.popLast() else { return }
        tabs.insert(last, at: 0)
        activeTabID = last.id
        scheduleSessionSave()
    }

    func updateActiveContent(_ newText: String) {
        guard let idx = activeTabIndex else { return }
        if tabs[idx].content != newText {
            tabs[idx].content = newText
            tabs[idx].isDirty = true
            tabs[idx].updatedAt = Date()
            if showFindBar {
                recomputeFindMatches()
            }
            scheduleSessionSave()
        }
    }

    func setEncoding(_ enc: MacTextEncoding) {
        guard let idx = activeTabIndex else { return }
        tabs[idx].encoding = enc
        tabs[idx].isDirty = true
        scheduleSessionSave()
    }

    func setLineEnding(_ eol: MacLineEnding) {
        guard let idx = activeTabIndex else { return }
        tabs[idx].lineEnding = eol
        tabs[idx].isDirty = true
        scheduleSessionSave()
    }

    func toggleBold() { textView?.toggleFontTrait(.boldFontMask) }
    func toggleItalic() { textView?.toggleFontTrait(.italicFontMask) }
    func toggleUnderline() { textView?.toggleUnderlineStyle() }
    func toggleInlineCode() { textView?.toggleInlineCodeStyle() }
    func setHeading(level: Int) { textView?.applyHeading(level: level) }
    func toggleChecklist() { textView?.toggleChecklistOnSelection() }
    func toggleBulletList() { textView?.toggleBulletOnSelection() }
    func toggleQuote() { textView?.toggleQuoteOnSelection() }

    func insertRichLink(label: String, url: String) {
        textView?.insertRichLink(label: label, urlString: url)
    }

    func clearFormatting() {
        if textView?.clearRichFormatting() == true {
            showToast("Cleared formatting")
        } else {
            showToast("Nothing to clear")
        }
    }

    func insertTextAtCursor(_ snippet: String) {
        if let tv = textView {
            tv.insertMarkdownSnippetAsRichText(snippet)
            selectedRange = tv.selectedRange()
        } else if let idx = activeTabIndex {
            tabs[idx].content += snippet
            tabs[idx].isDirty = true
            tabs[idx].updatedAt = Date()
            externalRevision += 1
            scheduleSessionSave()
        }
    }

    func insertTimestamp() {
        textView?.insertText(currentTimestamp(), replacementRange: textView?.selectedRange() ?? selectedRange)
    }

    func recomputeFindMatches() {
        let visibleText = textView?.string ?? activeTab?.content ?? ""
        guard showFindBar, !findQuery.isEmpty else {
            findMatches = []
            activeMatchIndex = nil
            findError = nil
            return
        }
        let (ranges, err) = RustCore.findAll(
            in: visibleText,
            query: findQuery,
            caseSensitive: findCaseSensitive,
            wholeWord: findWholeWord,
            useRegex: findUseRegex
        )
        findMatches = ranges
        findError = err
        if ranges.isEmpty {
            activeMatchIndex = nil
        } else if let cur = activeMatchIndex, cur < ranges.count {
            activeMatchIndex = cur
        } else {
            activeMatchIndex = 0
        }
    }

    func findNext() {
        recomputeFindMatches()
        guard !findMatches.isEmpty else {
            if !findQuery.isEmpty { showToast("Cannot find \"\(findQuery)\"") }
            return
        }
        let next = activeMatchIndex.map { ($0 + 1) % findMatches.count } ?? 0
        activeMatchIndex = next
        jumpToRange(findMatches[next])
    }

    func findPrev() {
        recomputeFindMatches()
        guard !findMatches.isEmpty else {
            if !findQuery.isEmpty { showToast("Cannot find \"\(findQuery)\"") }
            return
        }
        let prev = activeMatchIndex.map { ($0 - 1 + findMatches.count) % findMatches.count } ?? (findMatches.count - 1)
        activeMatchIndex = prev
        jumpToRange(findMatches[prev])
    }

    func replaceCurrentMatch() {
        guard let tv = textView,
              let storage = tv.textStorage,
              let mIdx = activeMatchIndex,
              mIdx < findMatches.count
        else { return }
        let range = findMatches[mIdx]
        if range.location + range.length <= storage.length {
            storage.replaceCharacters(in: range, with: replaceQuery)
            tv.onDidMutateRichText?(tv)
            recomputeFindMatches()
            if !findMatches.isEmpty {
                let next = min(mIdx, findMatches.count - 1)
                activeMatchIndex = next
                jumpToRange(findMatches[next])
            }
        }
    }

    func replaceAllMatches() {
        guard let tv = textView, let storage = tv.textStorage else { return }
        recomputeFindMatches()
        let count = findMatches.count
        guard count > 0 else { return }
        storage.beginEditing()
        for range in findMatches.reversed() {
            if range.location + range.length <= storage.length {
                storage.replaceCharacters(in: range, with: replaceQuery)
            }
        }
        storage.endEditing()
        tv.onDidMutateRichText?(tv)
        recomputeFindMatches()
        showToast("Replaced \(count) occurrence(s)")
    }

    func jumpToLine(_ line1Based: Int) {
        let visible = textView?.string ?? activeTab?.content ?? ""
        let ns = visible as NSString
        var offset = 0
        if line1Based > 1 {
            var line = 1
            var i = 0
            while i < ns.length {
                if ns.character(at: i) == 10 {
                    line += 1
                    if line == line1Based {
                        offset = i + 1
                        break
                    }
                }
                i += 1
            }
            if line < line1Based { offset = ns.length }
        }
        jumpToRange(NSRange(location: offset, length: 0))
    }

    func jumpToRange(_ range: NSRange) {
        selectedRange = range
        if let tv = textView {
            let maxLen = (tv.string as NSString).length
            let loc = min(max(0, range.location), maxLen)
            let len = min(max(0, range.length), maxLen - loc)
            let safe = NSRange(location: loc, length: len)
            tv.setSelectedRange(safe)
            tv.scrollRangeToVisible(safe)
            tv.window?.makeFirstResponder(tv)
        }
    }

    func printActiveDocument() {
        guard let tv = textView else { return }
        let op = NSPrintOperation(view: tv)
        op.showsPrintPanel = true
        op.showsProgressPanel = true
        op.run()
    }

    func searchWebSelection() {
        guard let tv = textView else { return }
        let sel = tv.selectedRange()
        guard sel.length > 0 else { return }
        let text = (tv.string as NSString).substring(with: sel).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              let encoded = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://www.google.com/search?q=\(encoded)")
        else { return }
        NSWorkspace.shared.open(url)
    }

    func openICloudFolderInFinder() {
        guard let dir = icloudFolderURL else { return }
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        NSWorkspace.shared.open(dir)
    }

    func revealTabInFinder(_ tab: MacNoteTab) {
        guard let path = tab.filePath else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func syncICloudNow() {
        pushDirtyICloudTabs()
        syncICloudPull(notify: true)
    }

    private func pushDirtyICloudTabs() {
        guard settings.icloudSyncEnabled else { return }
        for i in tabs.indices where tabs[i].isICloudNote && tabs[i].isDirty {
            guard let path = tabs[i].filePath else { continue }
            let url = URL(fileURLWithPath: path)
            let data = RustCore.encode(text: tabs[i].content, encoding: tabs[i].encoding, lineEnding: tabs[i].lineEnding)
            if (try? data.write(to: url, options: .atomic)) != nil {
                tabs[i].isDirty = false
                if let mtime = fileModificationDate(url) {
                    cloudMtimes[path] = mtime
                }
            }
        }
    }

    func syncICloudPull(notify: Bool) {
        guard settings.icloudSyncEnabled, let dir = icloudFolderURL else { return }
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return }

        let allowed: Set<String> = ["txt", "md", "log"]
        var updated = 0

        for url in items {
            let name = url.lastPathComponent
            if name.hasPrefix(".") || name.hasSuffix(".tmp") || name.hasSuffix(".icloud") { continue }
            guard allowed.contains(url.pathExtension.lowercased()) else { continue }
            let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
            guard vals?.isRegularFile == true else { continue }
            let mtime = vals?.contentModificationDate ?? Date()

            if let prev = cloudMtimes[url.path], abs(prev.timeIntervalSince(mtime)) < 0.05 {
                continue
            }
            guard let raw = try? Data(contentsOf: url) else { continue }
            let decoded = RustCore.decode(data: raw)
            cloudMtimes[url.path] = mtime

            if let idx = tabs.firstIndex(where: { $0.filePath == url.path }) {
                if !tabs[idx].isDirty && tabs[idx].content != decoded.text {
                    tabs[idx].content = decoded.text
                    tabs[idx].encoding = decoded.encoding
                    tabs[idx].lineEnding = decoded.lineEnding
                    tabs[idx].updatedAt = mtime
                    if tabs[idx].id == activeTabID {
                        externalRevision += 1
                    }
                    updated += 1
                }
            } else {
                let tab = MacNoteTab(
                    filePath: url.path,
                    content: decoded.text,
                    encoding: decoded.encoding,
                    lineEnding: decoded.lineEnding,
                    isDirty: false,
                    isICloudNote: true,
                    updatedAt: mtime
                )
                if tabs.count == 1 && tabs[0].filePath == nil && tabs[0].content.isEmpty && !tabs[0].isDirty {
                    tabs[0] = tab
                    activeTabID = tab.id
                } else {
                    tabs.append(tab)
                }
                updated += 1
            }
        }

        if notify {
            showToast(updated > 0 ? "Synced \(updated) note(s) from iCloud Drive" : "iCloud Drive is up to date")
        }
    }

    private func startCloudSyncTimer() {
        cloudTimer?.invalidate()
        cloudTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.syncICloudPull(notify: false)
            }
        }
    }

    private func ensureAtLeastOneTab() {
        if tabs.isEmpty {
            let welcome = MacNoteTab(
                untitledNumber: 1,
                content: """
                # Welcome to McNotepad
                A fast, native macOS & iPhone notepad designed with editorial clarity and instant iCloud Drive sync.

                - [ ] Click any circle right inside your note to check it off
                - [ ] Press ⌘B for **Bold**, ⌘I for *Italic*, or click `Aa` in the toolbar
                - [ ] Switch cleanly between Preview and `Markdown` source anytime
                - [ ] Press ⌘\\ to collapse the floating sidebar into pure focus mode
                """
            )
            tabs.append(welcome)
            activeTabID = welcome.id
        } else if activeTabID == nil || !tabs.contains(where: { $0.id == activeTabID }) {
            activeTabID = tabs.first?.id
        }
    }

    private func currentTimestamp() -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "h:mm a M/d/yyyy"
        return fmt.string(from: Date())
    }

    private func addRecentFile(_ path: String) {
        settings.recentFiles.removeAll { $0 == path }
        settings.recentFiles.insert(path, at: 0)
        if settings.recentFiles.count > 12 {
            settings.recentFiles.removeLast(settings.recentFiles.count - 12)
        }
        saveSettings()
    }

    func saveSettings() {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        try? data.write(to: Self.settingsFileURL, options: .atomic)
    }

    func resetSettings() {
        settings = MacAppSettings()
        saveSettings()
        showToast("Settings reset to defaults")
    }

    private func loadSettings() {
        guard let data = try? Data(contentsOf: Self.settingsFileURL),
              let loaded = try? JSONDecoder().decode(MacAppSettings.self, from: data)
        else { return }
        settings = loaded
    }

    func saveSessionNow() {
        pushDirtyICloudTabs()
        guard settings.restoreSession else {
            try? FileManager.default.removeItem(at: Self.sessionFileURL)
            return
        }
        let payload = SessionPayload(tabs: tabs, activeTabID: activeTabID)
        guard let data = try? JSONEncoder().encode(payload) else { return }
        try? data.write(to: Self.sessionFileURL, options: .atomic)
    }

    private func scheduleSessionSave() {
        saveTimer?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.saveSessionNow()
        }
        saveTimer = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65, execute: item)
    }

    private func loadSession() {
        guard let data = try? Data(contentsOf: Self.sessionFileURL),
              let payload = try? JSONDecoder().decode(SessionPayload.self, from: data),
              !payload.tabs.isEmpty
        else { return }
        tabs = payload.tabs
        activeTabID = payload.activeTabID
        untitledCounter = tabs.map(\.untitledNumber).max() ?? 1
    }

    private func allocateUniqueFileURL(in dir: URL, baseName: String) -> URL {
        let first = dir.appendingPathComponent("\(baseName).txt")
        if !FileManager.default.fileExists(atPath: first.path) { return first }
        for n in 2...9999 {
            let candidate = dir.appendingPathComponent("\(baseName) (\(n)).txt")
            if !FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return dir.appendingPathComponent("\(baseName)_\(Int(Date().timeIntervalSince1970)).txt")
    }

    private func fileModificationDate(_ url: URL) -> Date? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    private static var appSupportDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("McNotepadMac", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private static var settingsFileURL: URL {
        appSupportDir.appendingPathComponent("settings.json")
    }

    private static var sessionFileURL: URL {
        appSupportDir.appendingPathComponent("session.json")
    }
}
