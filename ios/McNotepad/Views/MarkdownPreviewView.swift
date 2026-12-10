import SwiftUI

/// Interactive Markdown preview for iPhone: renders headings, bold/italic/code/links,
/// fenced code blocks, blockquotes, lists, dividers, and tappable `- [ ]`/`- [x]` checklists!
struct MarkdownPreviewView: View {
    let content: String
    let baseFontSize: CGFloat
    let onToggleCheckboxLine: (Int) -> Void

    private enum Block: Identifiable {
        case heading(id: Int, level: Int, text: String)
        case checklist(id: Int, lineIndex: Int, checked: Bool, text: String)
        case bullet(id: Int, text: String)
        case numbered(id: Int, number: String, text: String)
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
                    Text("Empty note — switch to Edit to start writing.")
                        .font(.system(size: baseFontSize))
                        .foregroundStyle(.secondary)
                        .padding(.top, 20)
                } else {
                    ForEach(parseBlocks()) { block in
                        render(block)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(.systemBackground))
    }

    @ViewBuilder
    private func render(_ block: Block) -> some View {
        switch block {
        case .heading(_, let level, let text):
            let scale: CGFloat = level == 1 ? 1.55 : (level == 2 ? 1.3 : 1.12)
            inlineMarkdownText(text)
                .font(.system(size: baseFontSize * scale, weight: .bold))
                .foregroundStyle(level == 3 ? Color.accentColor : Color.primary)
                .padding(.top, level == 1 ? 4 : 8)

        case .checklist(_, let lineIndex, let checked, let text):
            Button {
                onToggleCheckboxLine(lineIndex)
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: baseFontSize + 3))
                        .foregroundStyle(checked ? Color.accentColor : Color.secondary)
                        .padding(.top, 1)
                    inlineMarkdownText(text)
                        .font(.system(size: baseFontSize))
                        .strikethrough(checked)
                        .foregroundStyle(checked ? .secondary : .primary)
                        .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

        case .bullet(_, let text):
            HStack(alignment: .top, spacing: 8) {
                Text("•")
                    .font(.system(size: baseFontSize, weight: .bold))
                    .foregroundStyle(Color.accentColor)
                inlineMarkdownText(text)
                    .font(.system(size: baseFontSize))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .numbered(_, let num, let text):
            HStack(alignment: .top, spacing: 8) {
                Text("\(num).")
                    .font(.system(size: baseFontSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.accentColor)
                inlineMarkdownText(text)
                    .font(.system(size: baseFontSize))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

        case .quote(_, let text):
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.accentColor.opacity(0.7))
                    .frame(width: 3)
                inlineMarkdownText(text)
                    .font(.system(size: baseFontSize))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 10)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 8))

        case .codeBlock(_, let code):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(.system(size: max(12, baseFontSize - 1.5), design: .monospaced))
                    .foregroundStyle(.primary)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color(.separator).opacity(0.5), lineWidth: 0.5)
            )

        case .divider:
            Divider().padding(.vertical, 4)

        case .paragraph(_, let text):
            inlineMarkdownText(text)
                .font(.system(size: baseFontSize))
                .lineSpacing(4)
                .textSelection(.enabled)

        case .spacer:
            Spacer().frame(height: 2)
        }
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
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
        var nextID = 0

        for (idx, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                if inCode {
                    blocks.append(.codeBlock(id: nextID, code: codeBuf.joined(separator: "\n")))
                    nextID += 1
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
                blocks.append(.spacer(id: nextID))
                nextID += 1
                continue
            }
            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                blocks.append(.divider(id: nextID))
                nextID += 1
                continue
            }
            if line.hasPrefix("### ") {
                blocks.append(.heading(id: nextID, level: 3, text: String(line.dropFirst(4))))
            } else if line.hasPrefix("## ") {
                blocks.append(.heading(id: nextID, level: 2, text: String(line.dropFirst(3))))
            } else if line.hasPrefix("# ") {
                blocks.append(.heading(id: nextID, level: 1, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("- [ ] ") {
                blocks.append(.checklist(id: nextID, lineIndex: idx, checked: false, text: String(line.dropFirst(6))))
            } else if line.hasPrefix("- [x] ") || line.hasPrefix("- [X] ") {
                blocks.append(.checklist(id: nextID, lineIndex: idx, checked: true, text: String(line.dropFirst(6))))
            } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                blocks.append(.bullet(id: nextID, text: String(line.dropFirst(2))))
            } else if line.hasPrefix("> ") {
                blocks.append(.quote(id: nextID, text: String(line.dropFirst(2))))
            } else if let dotRange = line.range(of: #"^\d+\. "#, options: .regularExpression) {
                let num = String(line[..<dotRange.upperBound]).trimmingCharacters(in: CharacterSet(charactersIn: ". "))
                let rest = String(line[dotRange.upperBound...])
                blocks.append(.numbered(id: nextID, number: num, text: rest))
            } else {
                blocks.append(.paragraph(id: nextID, text: line))
            }
            nextID += 1
        }

        if inCode && !codeBuf.isEmpty {
            blocks.append(.codeBlock(id: nextID, code: codeBuf.joined(separator: "\n")))
        }
        return blocks
    }
}
