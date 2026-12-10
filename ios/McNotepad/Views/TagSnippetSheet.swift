import SwiftUI

struct TagSnippet: Identifiable {
    let id = UUID()
    let title: String
    let subtitle: String
    let icon: String
    let text: String
}

/// Pop-up sheet of ready-to-insert Markdown tags, blocks, and note templates ("tag mẫu pop up").
struct TagSnippetSheet: View {
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let markdownTags: [TagSnippet] = [
        TagSnippet(title: "Title (H1)", subtitle: "# Heading", icon: "textformat.size.larger", text: "# "),
        TagSnippet(title: "Section (H2)", subtitle: "## Section", icon: "textformat.size", text: "## "),
        TagSnippet(title: "Subsection (H3)", subtitle: "### Subheading", icon: "textformat.size.smaller", text: "### "),
        TagSnippet(title: "Bold", subtitle: "**bold**", icon: "bold", text: "**bold**"),
        TagSnippet(title: "Italic", subtitle: "*italic*", icon: "italic", text: "*italic*"),
        TagSnippet(title: "Inline Code", subtitle: "`code`", icon: "chevron.left.forwardslash.chevron.right", text: "`code`"),
        TagSnippet(title: "Strikethrough", subtitle: "~~text~~", icon: "strikethrough", text: "~~text~~"),
        TagSnippet(title: "Link", subtitle: "[Title](https://)", icon: "link", text: "[Title](https://)"),
        TagSnippet(title: "Checklist", subtitle: "- [ ] Task", icon: "checklist", text: "- [ ] "),
        TagSnippet(title: "Bullet Item", subtitle: "- Item", icon: "list.bullet", text: "- "),
        TagSnippet(title: "Quote", subtitle: "> Quote", icon: "text.quote", text: "> "),
        TagSnippet(title: "Divider", subtitle: "---", icon: "minus", text: "\n---\n"),
    ]

    private let blockTemplates: [TagSnippet] = [
        TagSnippet(
            title: "Code Block",
            subtitle: "``` ... ```",
            icon: "terminal",
            text: "```\n\n```\n"
        ),
        TagSnippet(
            title: "Markdown Table",
            subtitle: "2-column table",
            icon: "tablecells",
            text: "| Column 1 | Column 2 |\n| --- | --- |\n| Value 1 | Value 2 |\n"
        ),
        TagSnippet(
            title: "Meeting Notes",
            subtitle: "Title, Agenda, Action items",
            icon: "person.2",
            text: "# Meeting Notes\n\(NoteTab.currentTimestampString())\n\n## Agenda\n- \n\n## Action Items\n- [ ] \n"
        ),
        TagSnippet(
            title: "Daily Checklist",
            subtitle: "Quick to-do list",
            icon: "checkmark.square",
            text: "# Today — \(NoteTab.currentTimestampString())\n- [ ] Priority 1\n- [ ] Priority 2\n- [ ] Priority 3\n"
        ),
        TagSnippet(
            title: "Timestamp (F5)",
            subtitle: NoteTab.currentTimestampString(),
            icon: "clock",
            text: NoteTab.currentTimestampString()
        ),
    ]

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    sectionHeader("Markdown Tags")
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(markdownTags) { item in
                            tagButton(item)
                        }
                    }

                    sectionHeader("Blocks & Templates")
                    VStack(spacing: 8) {
                        ForEach(blockTemplates) { item in
                            templateRow(item)
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Insert Tag / Template")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
    }

    private func tagButton(_ item: TagSnippet) -> some View {
        Button {
            onSelect(item.text)
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(item.subtitle)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
    }

    private func templateRow(_ item: TagSnippet) -> some View {
        Button {
            onSelect(item.text)
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: item.icon)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.primary)
                    Text(item.subtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(Color.accentColor.opacity(0.85))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 11))
        }
        .buttonStyle(.plain)
    }
}
