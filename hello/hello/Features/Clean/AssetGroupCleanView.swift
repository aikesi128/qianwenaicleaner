//
//  AssetGroupCleanView.swift
//  hello
//
//  重复/相似分组清理；随 dataRevision 在回前台后刷新。
//

import SwiftUI

struct AssetGroupCleanView: View {
    @EnvironmentObject private var app: AppState

    let title: String
    let loader: () async -> [AssetGroup]

    @State private var groups: [AssetGroup] = []
    @State private var selected = Set<String>()
    @State private var isLoading = true
    @State private var showConfirm = false
    @State private var isDeleting = false
    @State private var errorText: String?

    private var selectedBytes: Int64 {
        groups.flatMap(\.items).filter { selected.contains($0.id) }.reduce(0) { $0 + $1.byteSize }
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView(L10n.tr("clean.analyzing"))
            } else if groups.isEmpty {
                EmptyHint(text: L10n.tr("clean.empty", title))
            } else {
                List {
                    ForEach(groups) { group in
                        Section {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(Array(group.items.enumerated()), id: \.element.id) { idx, item in
                                        Button {
                                            toggle(item.id)
                                        } label: {
                                            VStack(spacing: 4) {
                                                AssetThumbnailView(
                                                    localId: item.id,
                                                    selected: selected.contains(item.id)
                                                )
                                                .frame(width: 96, height: 96)
                                                Text(idx == group.keepIndex ? L10n.tr("clean.keep") : item.formattedSize)
                                                    .font(.caption2)
                                                    .foregroundStyle(idx == group.keepIndex ? AppTheme.accent : .secondary)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.vertical, 4)
                            }
                        } header: {
                            Text(
                                L10n.tr(
                                    "clean.group_header",
                                    "\(group.items.count)",
                                    ByteCountFormatter.string(fromByteCount: group.reclaimableBytes, countStyle: .file)
                                )
                            )
                        }
                    }
                }
                .listStyle(.insetGrouped)
            }
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.tr("clean.select_suggested")) {
                    selected = Set(groups.flatMap(\.suggestedDeletes).map(\.id))
                }
            }
            ToolbarItem(placement: .bottomBar) {
                Button(L10n.tr("clean.delete_selected", "\(selected.count)"), role: .destructive) {
                    showConfirm = true
                }
                .disabled(selected.isEmpty || isDeleting)
            }
        }
        .deleteConfirm(isPresented: $showConfirm, count: selected.count, bytes: selectedBytes) {
            Task { await deleteSelected() }
        }
        .alert(L10n.tr("clean.error"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(L10n.tr("clean.ok"), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .task(id: app.dataRevision) {
            await reload()
        }
    }

    private func toggle(_ id: String) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    private func reload() async {
        isLoading = true
        let photoOK = await app.permissions.ensurePhotos()
        guard photoOK else {
            errorText = L10n.tr("clean.need_photos")
            isLoading = false
            return
        }
        groups = await loader()
        selected = Set(groups.flatMap(\.suggestedDeletes).map(\.id))
        isLoading = false
    }

    private func deleteSelected() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            let ids = Array(selected)
            let bytes = selectedBytes
            _ = try await PhotoLibraryService.shared.deleteAssets(localIdentifiers: ids)
            groups = groups.compactMap { g in
                var copy = g
                copy.items.removeAll { selected.contains($0.id) }
                return copy.items.count > 1 ? copy : nil
            }
            selected.removeAll()
            app.notifyCleanup(bytes: bytes)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
