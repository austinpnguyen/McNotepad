import SwiftUI

struct LeftTabRailView: View {
    @ObservedObject var store: NoteStore
    let onOpenSettings: () -> Void
    let onRenameRequest: (NoteTab) -> Void
    let onExportRequest: (NoteTab) -> Void

    var body: some View {
        let isExpanded = store.railMode == .expanded

        VStack(spacing: 0) {
            // Top bar of the left tab rail: App badge / search / trash toggle
            if isExpanded {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    TextField("Search notes...", text: $store.searchFilter)
                        .font(.system(size: 13))
                        .textFieldStyle(.plain)
                        .autocorrectionDisabled()
                    if !store.searchFilter.isEmpty {
                        Button {
                            store.searchFilter = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .padding(.bottom, 6)
            } else {
                // Compact Rail header: quick count & rail expand button
                HStack {
                    Text(store.showingTrash ? "Trash" : "TABS")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                        .tracking(0.6)
                    Spacer()
                    Text("\(store.showingTrash ? store.trashedTabs.count : store.activeTabs.count)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.top, 10)
                .padding(.bottom, 6)
            }

            // Tab List
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 4) {
                    if store.showingTrash {
                        if store.trashedTabs.isEmpty {
                            Text("Trash is empty")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .padding(.top, 24)
                        } else {
                            ForEach(store.trashedTabs) { tab in
                                trashedTabRow(tab, expanded: isExpanded)
                            }
                        }
                    } else {
                        ForEach(store.activeTabs) { tab in
                            activeTabRow(tab, expanded: isExpanded)
                        }
                    }
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
            }

            Divider()

            // Bottom Thumb Zone (optimized for one-handed iPhone 18 Pro Max use!)
            VStack(spacing: 6) {
                Button {
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                        _ = store.createNewTab()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 14, weight: .bold))
                        if isExpanded {
                            Text("New Note")
                                .font(.system(size: 13, weight: .semibold))
                        } else {
                            Text("New")
                                .font(.system(size: 12, weight: .semibold))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 9))
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                HStack(spacing: 6) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            store.showingTrash.toggle()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: store.showingTrash ? "doc.text" : "trash")
                                .font(.system(size: 13))
                            if isExpanded {
                                Text(store.showingTrash ? "Notes" : "Trash")
                                    .font(.system(size: 11, weight: .medium))
                            }
                            if !store.showingTrash && !store.trashedTabs.isEmpty {
                                Text("\(store.trashedTabs.count)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(
                            store.showingTrash
                                ? Color.accentColor.opacity(0.18)
                                : Color(.tertiarySystemFill),
                            in: RoundedRectangle(cornerRadius: 8)
                        )
                        .foregroundStyle(store.showingTrash ? Color.accentColor : Color.secondary)
                    }
                    .buttonStyle(.plain)

                    Button(action: onOpenSettings) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 14))
                            .frame(width: 36, height: 30)
                            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(8)
        }
        .frame(width: store.railMode.width)
        .background(Color(.secondarySystemBackground))
        .overlay(alignment: .trailing) {
            Divider()
        }
    }

    @ViewBuilder
    private func activeTabRow(_ tab: NoteTab, expanded: Bool) -> some View {
        let isActive = store.activeTabID == tab.id && !store.showingTrash

        Button {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            store.selectTab(tab.id)
        } label: {
            HStack(spacing: 0) {
                // Windows 11-style vertical accent pill on the left edge of the active tab
                RoundedRectangle(cornerRadius: 2)
                    .fill(isActive ? Color.accentColor : Color.clear)
                    .frame(width: 3, height: expanded ? 34 : 24)
                    .padding(.trailing, 6)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if tab.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9))
                                .foregroundStyle(Color.accentColor)
                        }
                        Text(tab.displayTitle)
                            .font(.system(size: expanded ? 13 : 12, weight: isActive ? .semibold : .regular))
                            .foregroundStyle(isActive ? .primary : .secondary)
                            .lineLimit(expanded ? 1 : 2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }

                    if expanded {
                        Text(tab.previewSnippet)
                            .font(.system(size: 11))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }

                    Text(shortDate(tab.updatedAt))
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, expanded ? 8 : 7)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isActive ? Color(.systemBackground) : Color.clear)
                    .shadow(
                        color: isActive ? Color.black.opacity(0.06) : Color.clear,
                        radius: 2, x: 0, y: 1
                    )
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                onRenameRequest(tab)
            } label: {
                Label("Rename Tab", systemImage: "pencil")
            }

            Button {
                store.togglePin(tab.id)
            } label: {
                Label(tab.isPinned ? "Unpin" : "Pin to Top", systemImage: tab.isPinned ? "pin.slash" : "pin")
            }

            Button {
                store.duplicateTab(tab.id)
            } label: {
                Label("Duplicate", systemImage: "plus.square.on.square")
            }

            Button {
                onExportRequest(tab)
            } label: {
                Label("Export / Share .txt", systemImage: "square.and.arrow.up")
            }

            Divider()

            Button(role: .destructive) {
                withAnimation {
                    store.moveTabToTrash(tab.id)
                }
            } label: {
                Label("Close & Move to Trash", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func trashedTabRow(_ tab: NoteTab, expanded: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(tab.displayTitle)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(2)

            HStack(spacing: 6) {
                Button("Restore") {
                    withAnimation {
                        store.restoreFromTrash(tab.id)
                    }
                }
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Color.accentColor)

                Spacer()

                Button {
                    withAnimation {
                        store.deletePermanently(tab.id)
                    }
                } label: {
                    Image(systemName: "trash.slash")
                        .font(.system(size: 11))
                        .foregroundStyle(.red)
                }
            }
        }
        .padding(7)
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 8))
    }

    private func shortDate(_ date: Date) -> String {
        let cal = Calendar.current
        let fmt = DateFormatter()
        if cal.isDateInToday(date) {
            fmt.dateFormat = "h:mm a"
        } else {
            fmt.dateFormat = "MMM d"
        }
        return fmt.string(from: date)
    }
}
