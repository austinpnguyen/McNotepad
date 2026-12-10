import SwiftUI
import UIKit

struct LeftTabRailView: View {
    @ObservedObject var store: NoteStore
    let onOpenSettings: () -> Void
    let onOpenSearchAll: () -> Void
    let onRenameRequest: (NoteTab) -> Void
    let onExportRequest: (NoteTab) -> Void

    var body: some View {
        VStack(spacing: 0) {
            // Sleek compact header: section label + 1-tap Search All Notes button
            HStack(spacing: 4) {
                Text(store.showingTrash ? "TRASH" : "NOTES")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
                    .tracking(0.8)
                Spacer(minLength: 2)
                Button(action: onOpenSearchAll) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 24, height: 24)
                        .background(Color(.tertiarySystemFill), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 8)

            // Tab List
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 5) {
                    if store.showingTrash {
                        if store.trashedTabs.isEmpty {
                            VStack(spacing: 6) {
                                Image(systemName: "trash")
                                    .font(.system(size: 18))
                                    .foregroundStyle(.tertiary)
                                Text("Empty")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 28)
                        } else {
                            ForEach(store.trashedTabs) { tab in
                                trashedTabRow(tab)
                            }
                        }
                    } else {
                        ForEach(store.activeTabs) { tab in
                            activeTabRow(tab)
                        }
                    }
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
            }

            Divider()

            // Ergonomic Bottom-Left Thumb Zone
            VStack(spacing: 7) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                        _ = store.createNewTab()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .bold))
                        Text("New")
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.white)
                    .shadow(color: Color.accentColor.opacity(0.28), radius: 5, y: 2)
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
                                .font(.system(size: 12.5))
                            if !store.showingTrash && !store.trashedTabs.isEmpty {
                                Text("\(store.trashedTabs.count)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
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
                            .font(.system(size: 13.5))
                            .frame(width: 38, height: 30)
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
    private func activeTabRow(_ tab: NoteTab) -> some View {
        let isActive = store.activeTabID == tab.id && !store.showingTrash

        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            store.selectTab(tab.id)
        } label: {
            HStack(spacing: 0) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(isActive ? Color.accentColor : Color.clear)
                    .frame(width: 3, height: 24)
                    .padding(.trailing, 6)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 3) {
                        if tab.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(Color.accentColor)
                        }
                        if tab.syncFileName != nil {
                            Image(systemName: "icloud.fill")
                                .font(.system(size: 8.5))
                                .foregroundStyle(Color.accentColor.opacity(0.75))
                        }
                        Text(tab.displayTitle)
                            .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                            .foregroundStyle(isActive ? .primary : .secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }

                    Text(shortDate(tab.updatedAt))
                        .font(.system(size: 9.5))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 8)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(isActive ? Color(.systemBackground) : Color.clear)
                    .shadow(
                        color: isActive ? Color.black.opacity(0.07) : Color.clear,
                        radius: 3, x: 0, y: 1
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
                Label("Move to Trash", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func trashedTabRow(_ tab: NoteTab) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(tab.displayTitle)
                .font(.system(size: 11.5, weight: .medium))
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
        .background(Color(.tertiarySystemBackground), in: RoundedRectangle(cornerRadius: 9))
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
