import SwiftUI

/// Floating Liquid Glass micro-HUD capsule for iPhone (replaces the cramped gray bar):
/// Shows crisp live `Ln · Col`, word count, and interactive Zoom / EOL / Encoding menu cleanly.
struct StatusFooterView: View {
    let tab: NoteTab
    let selectionRange: NSRange
    let zoomPercent: Int
    let onTapGoToLine: () -> Void
    let onSelectLineEnding: (LineEndingStyle) -> Void
    let onSelectEncoding: (TextEncodingStyle) -> Void
    let onZoomIn: () -> Void
    let onZoomOut: () -> Void
    let onResetZoom: () -> Void
    let onHideStatusBar: () -> Void

    var body: some View {
        let pos = tab.lineAndColumn(forUtf16Offset: selectionRange.location)

        HStack(spacing: 8) {
            Button(action: onTapGoToLine) {
                HStack(spacing: 4) {
                    Text("Ln \(pos.line)")
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text("Col \(pos.col)")
                        .foregroundStyle(.secondary)
                }
                .font(.system(size: 12, design: .monospaced))
            }
            .buttonStyle(.plain)

            Divider().frame(height: 12)

            Menu {
                Section("Document") {
                    Text("\(tab.characterCountExcludingNewlines) chars · \(tab.wordCount) words · \(tab.lineCount) lines")
                }
                Section("Zoom (\(zoomPercent)%)") {
                    Button("Zoom In", systemImage: "plus.magnifyingglass", action: onZoomIn)
                    Button("Zoom Out", systemImage: "minus.magnifyingglass", action: onZoomOut)
                    Button("Reset (100%)", systemImage: "1.magnifyingglass", action: onResetZoom)
                }
                Section("Line Ending (\(tab.lineEnding.shortLabel))") {
                    ForEach(LineEndingStyle.allCases) { style in
                        Button {
                            onSelectLineEnding(style)
                        } label: {
                            if style == tab.lineEnding {
                                Label(style.rawValue, systemImage: "checkmark")
                            } else {
                                Text(style.rawValue)
                            }
                        }
                    }
                }
                Section("Encoding (\(tab.encoding.shortLabel))") {
                    ForEach(TextEncodingStyle.allCases) { enc in
                        Button {
                            onSelectEncoding(enc)
                        } label: {
                            if enc == tab.encoding {
                                Label(enc.rawValue, systemImage: "checkmark")
                            } else {
                                Text(enc.rawValue)
                            }
                        }
                    }
                }
                Divider()
                Button("Hide Status Pill", systemImage: "eye.slash", action: onHideStatusBar)
            } label: {
                HStack(spacing: 4) {
                    Text("\(tab.wordCount)w")
                        .font(.system(size: 11.5, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                    Text(tab.lineEnding.shortLabel)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                }
                .frame(minHeight: 30)
                .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .iosGlassCapsule()
    }
}
