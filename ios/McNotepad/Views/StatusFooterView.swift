import SwiftUI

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
        let totalChars = tab.characterCountExcludingNewlines

        HStack(spacing: 8) {
            Button(action: onTapGoToLine) {
                Text("Ln \(pos.line), Col \(pos.col)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            Text("·")
                .foregroundStyle(.tertiary)

            if selectionRange.length > 0 {
                Text("\(selectionRange.length)/\(totalChars) ch")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            } else {
                Text("\(totalChars) ch · \(tab.wordCount) w")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            Menu {
                Button("Zoom In", systemImage: "plus.magnifyingglass", action: onZoomIn)
                Button("Zoom Out", systemImage: "minus.magnifyingglass", action: onZoomOut)
                Button("Reset (100%)", systemImage: "1.magnifyingglass", action: onResetZoom)
            } label: {
                Text("\(zoomPercent)%")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Menu {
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
            } label: {
                Text(tab.lineEnding.shortLabel)
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Menu {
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
            } label: {
                Text(tab.encoding.shortLabel)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }

            Button(action: onHideStatusBar) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .frame(width: 18, height: 18)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Color(.secondarySystemBackground))
        .overlay(alignment: .top) {
            Divider()
        }
    }
}
