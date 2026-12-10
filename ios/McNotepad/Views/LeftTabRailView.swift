import SwiftUI
import UIKit

/// Native iOS 26/27 Liquid Glass helpers with clean fallbacks for older iOS releases.
extension View {
    @ViewBuilder
    func iosGlassCapsule(interactive: Bool = false) -> some View {
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: .capsule)
            } else {
                self.glassEffect(.regular, in: .capsule)
            }
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.09), radius: 10, y: 3)
        }
    }

    @ViewBuilder
    func iosGlassPanel(cornerRadius: CGFloat = 26) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            self
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(Color.primary.opacity(0.09), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(0.16), radius: 22, x: 4, y: 6)
        }
    }
}

/// Floating Liquid Glass Left Tab Rail (Apple Notes / Things 3 / iOS 26 craft):
/// Glides effortlessly over the left edge with 44pt+ touch targets, spacious note previews,
/// and ergonomic bottom thumb-zone actions — never crushing the editor text!
struct LeftTabRailView: View {
    @ObservedObject var store: NoteStore
    let onDismissRail: () -> Void
    let onOpenSettings: () -> Void
    let onOpenSearchAll: () -> Void
    let onRenameRequest: (NoteTab) -> Void
    let onExportRequest: (NoteTab) -> Void

    private var accent: Color { store.settings.accentPalette.swiftUIColor }

    var body: some View {
        VStack(spacing: 0) {
            // Editorial Rail Header
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(store.showingTrash ? "Recently Deleted" : "Notes")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                    Text(store.showingTrash ? "\(store.trashedTabs.count) item(s)" : "\(store.activeTabs.count) note(s)")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)

                Button(action: onOpenSearchAll) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(width: 40, height: 40)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)

                Button(action: onDismissRail) {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 36, height: 36)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 10)

            // Spacious Tab List
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 6) {
                    if store.showingTrash {
                        if store.trashedTabs.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "trash")
                                    .font(.system(size: 24))
                                    .foregroundStyle(.tertiary)
                                Text("Trash is empty")
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.top, 48)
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
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
            }

            // Ergonomic Thumb-Zone Footer (44pt Apple HIG targets, no loud harsh boxes)
            HStack(spacing: 10) {
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        _ = store.createNewTab()
                        onDismissRail()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 15, weight: .semibold))
                        Text("New Note")
                            .font(.system(size: 14.5, weight: .semibold))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(accent, in: Capsule())
                }
                .buttonStyle(.plain)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.snappy(duration: 0.18)) {
                        store.showingTrash.toggle()
                    }
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: store.showingTrash ? "doc.text" : "trash")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(store.showingTrash ? accent : .secondary)
                            .frame(width: 44, height: 44)
                            .background(
                                store.showingTrash ? accent.opacity(0.14) : Color.primary.opacity(0.06),
                                in: Circle()
                            )
                        if !store.showingTrash && !store.trashedTabs.isEmpty {
                            Text("\(store.trashedTabs.count)")
                                .font(.system(size: 9.5, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(accent, in: Capsule())
                                .offset(x: 2, y: -2)
                        }
                    }
                }
                .buttonStyle(.plain)

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .background(Color.primary.opacity(0.06), in: Circle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .frame(width: 274)
        .iosGlassPanel(cornerRadius: 28)
        .padding(.leading, 8)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private func activeTabRow(_ tab: NoteTab) -> some View {
        let isActive = store.activeTabID == tab.id && !store.showingTrash

        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            store.selectTab(tab.id)
            onDismissRail()
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(isActive ? accent : Color.clear)
                    .frame(width: 3, height: 34)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        if tab.isPinned {
                            Image(systemName: "pin.fill")
                                .font(.system(size: 9.5))
                                .foregroundStyle(accent)
                        }
                        Text(tab.displayTitle)
                            .font(.system(size: 14.5, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        if tab.syncFileName != nil {
                            Image(systemName: "icloud")
                                .font(.system(size: 10))
                                .foregroundStyle(accent.opacity(0.8))
                        }
                    }

                    HStack(spacing: 6) {
                        Text(shortDate(tab.updatedAt))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.tertiary)
                        Text(tab.previewSnippet.isEmpty ? "No additional text" : tab.previewSnippet)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isActive ? accent.opacity(0.11) : Color.clear)
            )
            .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { onRenameRequest(tab) } label: { Label("Rename", systemImage: "pencil") }
            Button { store.togglePin(tab.id) } label: { Label(tab.isPinned ? "Unpin" : "Pin to Top", systemImage: tab.isPinned ? "pin.slash" : "pin") }
            Button { store.duplicateTab(tab.id) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
            Button { onExportRequest(tab) } label: { Label("Share / Export", systemImage: "square.and.arrow.up") }
            Divider()
            Button(role: .destructive) {
                withAnimation { store.moveTabToTrash(tab.id) }
            } label: {
                Label("Move to Trash", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private func trashedTabRow(_ tab: NoteTab) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tab.displayTitle)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            HStack(spacing: 12) {
                Button("Restore") {
                    withAnimation { store.restoreFromTrash(tab.id) }
                }
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(accent)

                Spacer()

                Button(role: .destructive) {
                    withAnimation { store.deletePermanently(tab.id) }
                } label: {
                    Text("Delete")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(.red)
                }
            }
        }
        .padding(12)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func shortDate(_ date: Date) -> String {
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.dateFormat = cal.isDateInToday(date) ? "h:mm a" : "MMM d"
        return fmt.string(from: date)
    }
}
