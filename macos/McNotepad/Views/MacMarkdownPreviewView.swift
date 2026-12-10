import SwiftUI

struct MacMarkdownPreviewView: View {
    let content: String
    let baseFontSize: CGFloat
    let onToggleCheckboxLine: (Int) -> Void

    private enum Block: Identifiable {
        case heading(id: Int, level: Int, text: String)
        case checklist(id: Int, lineIndex: Int, checked: Bool, text: String)
        case bullet(id: Int, text: String)
        case numbered(id: Int, num: String, text: String)
        case quote(id: Int, text: String)
        case codeBlock(id: Int, code: String)
        case divider(id: Int)
        case paragraph(id: Int, text: String)
        case spacer(id: Int)

        var id: Int {
            switch self {
            case .heading(let id, _, _),
                 .checklist(let id, _, _, _),
                 .bullet(let id, _),
                 .numbered(let id, _, _),
                 .quote(let id, _),
                 .codeBlock(let id, _),
                 .divider(let id),
                 .paragraph(let id, _),
                 .spacer(let id):
                return id
            }
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("Nothing to preview yet — switch back to Edit to start writing.")
                        .font(.system(size: baseFontSize))
                        .foregroundStyle(.secondary)
                        .padding(.top, 16)
                } else {
                    ForEach(parseBlocks()) { block in
                        render(block)
                    }
                }
            }
            .frame(maxWidth: 780, alignment: .leading)
            .padding(.horizontal, 36)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .textBackgroundColor))
    }

    @ViewBuilder
    private func render(_ block: Block) -> some View {
        switch block {
        case .heading(_, let level, let text):
            let scale: CGFloat = level == 1 ? 1.6 : (level == 2 ? 1.32 : 1.14)
            inlineMarkdown(text)
                .font(.system(size: baseFontSize * scale, weight: .bold))
                .foregroundStyle(level == 3 ? Color.accentColor : Color.primary)
                .padding(.top, level == 1 ? 4 : 8)

        case .checklist(_, let lineIdx, let checked, let text):
            Button {
                onToggleCheckboxLine(lineIdx)
            } label: {
                HStack(alignment: .top, spacing: 9) {
                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: baseFontSize + 2))
                        .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                    inlineMarkdown(text)
                        .font(.system(size: baseFontSize))
                        .strikethrough(checked)
                        .foregroundStyle(checked ? .secondary : .primary)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(.plain)

        case .bullet(_, let text):
            HStack(alignment: .top, spacing: 8) {
                Text("•")
                    .font(.system(size: baseFontSize, weight: .bold))
                    .foregroundStyle(Color.accentColor)
                inlineMarkdown(text)
                    .font(.system(size: baseFontSize))
            }

        case .numbered(_, let num, let text):
            HStack(alignment: .top, spacing: 8) {
                Text("\(num).")
                    .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.accentColor)
                inlineMarkdown(text)
                    .font(.system(size: baseFontSize))
            }

        case .quote(_, let text):
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.accentColor.opacity(0.75))
                    .frame(width: 3)
                inlineMarkdown(text)
                    .font(.system(size: baseFontSize))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))

        case .codeBlock(_, let code):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(size: max(12, baseFontSize - 1), design: .monospaced))
                    .textSelection(.enabled)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
            .overlay(
                RoundedRectangle(cornerRadius: 9)
                    .stroke(Color(nsColor: .separatorColor).opacity(0.6), lineWidth: 1)
            )

        case .divider:
            Divider().padding(.vertical, 4)

        case .paragraph(_, let text):
            inlineMarkdown(text)
                .font(.system(size: baseFontSize))
                .lineSpacing(5)
                .textSelection(.enabled)

        case .spacer:
            Spacer().frame(height: 2)
        }
    }

    private func inlineMarkdown(_ raw: String) -> Text {
        if let attr = try? AttributedString(
            markdown: raw,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
        ) {
            return Text(attr)
        }
        return Text(raw)
    }

    private func parseBlocks() -> [Block] {
        let lines = content.components(separatedBy: "\n")
        var blocks: [Block] = []
        var inCode = false
        var codeBuf: [String] = []
        var id = 0

        for (idx, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if inCode {
                    blocks.append(.codeBlock(id: id, code: codeBuf.joined(separator: "\n")))
                    id += 1
                    codeBuf.removeAll()
                    inCode = false
                } else {
                    inCode = true
                }
                continue
            }
            if inCode {
                codeBuf.append(line)
                continue
            }
            if trimmed.isEmpty {
                blocks.append(.spacer(id: id))
            } else if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                blocks.append(.divider(id: id))
            } else if line.hasPrefix("### ") {
                blocks.append(.heading(id: id, level: 3, text: String(line.dropFirst(4))))
            } else if line.hasPrefix("## ") {
                blocks.append(.heading(id: id, level: 2, text: String(line.dropFirst(3))))
            } else if line.hasPrefix("# ") {
                blocks.append(.heading(id: id, level: 1, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("- [ ] ") {
                blocks.append(.checklist(id: id, lineIndex: idx, checked: false, text: String(line.dropFirst(6))))
            } else if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
                blocks.append(.checklist(id: id, lineIndex: idx, checked: true, text: String(line.dropFirst(6))))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                blocks.append(.bullet(id: id, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("> ") {
                blocks.append(.quote(id: id, text: String(line.dropFirst(2))))
            } else if let r = line.range(of: #"^\d+\. "#, options: .regularExpression) {
                let num = String(line[..<r.upperBound]).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
                blocks.append(.numbered(id: id, num: num, text: String(line[r.upperBound...])))
            } else {
                blocks.append(.paragraph(id: id, text: line))
            }
            id += 1
        }
        if inCode && !codeBuf.isEmpty {
            blocks.append(.codeBlock(id: id, code: codeBuf.joined(separator: "\n")))
        }
        return blocks
    }
}
