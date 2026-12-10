import Foundation
import SwiftUI
import UniformTypeIdentifiers

/// Manages two-way iCloud Drive folder synchronization (`iCloud Drive/McNotepad`)
/// using a persistent security-scoped folder bookmark + `NSFileCoordinator`.
/// Works with both free and paid Apple Developer accounts without private entitlements.
@MainActor
final class CloudSyncManager: ObservableObject {
    @Published var isConnected: Bool = false
    @Published var folderName: String = ""
    @Published var lastSyncDate: Date?
    @Published var statusMessage: String = "Not connected"

    private let bookmarkKey = "mcnotepad.icloud.folderBookmark"
    private var folderURL: URL?
    private var knownMtimes: [String: Date] = [:]

    init() {
        restoreBookmark()
    }

    func connectFolder(url: URL) {
        let accessed = url.startAccessingSecurityScopedResource()
        defer { if accessed { url.stopAccessingSecurityScopedResource() } }

        do {
            let bookmark = try url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            UserDefaults.standard.set(bookmark, forKey: bookmarkKey)
            folderURL = url
            folderName = url.lastPathComponent
            isConnected = true
            knownMtimes.removeAll()
            statusMessage = "Connected to \(folderName)"
        } catch {
            statusMessage = "Could not save folder access: \(error.localizedDescription)"
        }
    }

    func disconnect() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
        folderURL = nil
        folderName = ""
        isConnected = false
        knownMtimes.removeAll()
        statusMessage = "Disconnected"
    }

    private func restoreBookmark() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkKey) else { return }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return
        }
        if isStale {
            connectFolder(url: url)
        } else {
            folderURL = url
            folderName = url.lastPathComponent
            isConnected = true
            statusMessage = "Connected to \(folderName)"
        }
    }

    struct RemoteFile {
        let filename: String
        let content: String
        let modifiedAt: Date
        let lineEnding: LineEndingStyle
        let encoding: TextEncodingStyle
    }

    /// Scans the connected iCloud Drive folder and returns new or updated `.txt`/`.md`/`.log` files.
    func pullChangedFiles() -> [RemoteFile] {
        guard let dir = folderURL else { return [] }
        let accessed = dir.startAccessingSecurityScopedResource()
        defer { if accessed { dir.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        let allowedExt: Set<String> = ["txt", "md", "log"]
        var results: [RemoteFile] = []

        for url in items {
            let name = url.lastPathComponent
            if name.hasPrefix(".") || name.hasSuffix(".tmp") { continue }

            // Trigger iCloud download if the file is an evicted `.icloud` stub
            if name.hasSuffix(".icloud") {
                try? fm.startDownloadingUbiquitousItem(at: url)
                continue
            }

            guard allowedExt.contains(url.pathExtension.lowercased()) else { continue }

            let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey])
            guard vals?.isRegularFile == true else { continue }
            let mtime = vals?.contentModificationDate ?? Date()

            if let prev = knownMtimes[name], abs(prev.timeIntervalSince(mtime)) < 0.05 {
                continue
            }

            if let decoded = coordinatedRead(url: url) {
                knownMtimes[name] = mtime
                results.append(
                    RemoteFile(
                        filename: name,
                        content: decoded.text,
                        modifiedAt: mtime,
                        lineEnding: decoded.lineEnding,
                        encoding: decoded.encoding
                    )
                )
            }
        }

        lastSyncDate = Date()
        statusMessage = "Synced"
        return results
    }

    /// Writes a note to the connected iCloud Drive folder using `NSFileCoordinator`.
    @discardableResult
    func pushNote(_ tab: NoteTab) -> String? {
        guard let dir = folderURL else { return nil }
        let accessed = dir.startAccessingSecurityScopedResource()
        defer { if accessed { dir.stopAccessingSecurityScopedResource() } }

        let filename = tab.syncFileName ?? allocateFilename(in: dir, baseTitle: tab.displayTitle)
        let targetURL = dir.appendingPathComponent(filename)
        let data = tab.encodedData()

        var coordError: NSError?
        var writeOK = false
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(writingItemAt: targetURL, options: .forReplacing, error: &coordError) { url in
            do {
                try data.write(to: url, options: .atomic)
                writeOK = true
            } catch {
                writeOK = false
            }
        }

        if writeOK {
            if let vals = try? targetURL.resourceValues(forKeys: [.contentModificationDateKey]),
               let mtime = vals.contentModificationDate
            {
                knownMtimes[filename] = mtime
            } else {
                knownMtimes[filename] = Date()
            }
            lastSyncDate = Date()
            statusMessage = "Synced"
            return filename
        }
        return nil
    }

    /// Removes a trashed note's `.txt` file from the synced iCloud Drive folder.
    func removeFile(named filename: String) {
        guard let dir = folderURL else { return }
        let accessed = dir.startAccessingSecurityScopedResource()
        defer { if accessed { dir.stopAccessingSecurityScopedResource() } }

        let targetURL = dir.appendingPathComponent(filename)
        let coordinator = NSFileCoordinator()
        var coordError: NSError?
        coordinator.coordinate(writingItemAt: targetURL, options: .forDeleting, error: &coordError) { url in
            try? FileManager.default.removeItem(at: url)
        }
        knownMtimes.removeValue(forKey: filename)
    }

    private func coordinatedRead(url: URL) -> (text: String, lineEnding: LineEndingStyle, encoding: TextEncodingStyle)? {
        var coordError: NSError?
        var loadedData: Data?
        let coordinator = NSFileCoordinator()
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { readURL in
            loadedData = try? Data(contentsOf: readURL)
        }
        guard let data = loadedData else { return nil }

        let encoding: TextEncodingStyle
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
            encoding = .utf8
            rawText = String(decoding: data, as: UTF8.self)
        }

        let lineEnding: LineEndingStyle = rawText.contains("\r\n")
            ? .crlf
            : (rawText.contains("\r") && !rawText.contains("\n") ? .cr : .lf)
        let normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        return (normalized, lineEnding, encoding)
    }

    private func allocateFilename(in dir: URL, baseTitle: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\:*?\"<>|\n\r\t")
        let cleaned = baseTitle
            .components(separatedBy: invalid)
            .joined(separator: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        let safe = cleaned.isEmpty ? "Note" : String(cleaned.prefix(48))
        let base = safe.hasSuffix(".txt") || safe.hasSuffix(".md") ? safe : "\(safe).txt"
        if !FileManager.default.fileExists(atPath: dir.appendingPathComponent(base).path) {
            return base
        }
        let stem = (base as NSString).deletingPathExtension
        let ext = (base as NSString).pathExtension.isEmpty ? "txt" : (base as NSString).pathExtension
        for n in 2...9999 {
            let candidate = "\(stem) (\(n)).\(ext)"
            if !FileManager.default.fileExists(atPath: dir.appendingPathComponent(candidate).path) {
                return candidate
            }
        }
        return "\(stem)_\(Int(Date().timeIntervalSince1970)).\(ext)"
    }
}
