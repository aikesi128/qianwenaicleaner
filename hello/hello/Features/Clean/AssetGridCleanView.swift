//
//  AssetGridCleanView.swift
//  hello
//
//  列表式相册清理：多选 → 二次确认 → 删除 → 释放反馈。
//  依赖 app.dataRevision：后台拍视频/连拍回到前台后自动重新拉数。
//

import SwiftUI

struct AssetGridCleanView: View {
    @EnvironmentObject private var app: AppState

    let title: String
    let loader: () async -> [MediaAssetItem]

    @State private var items: [MediaAssetItem] = []
    @State private var selected = Set<String>()
    @State private var isLoading = true
    @State private var showConfirm = false
    @State private var isDeleting = false
    @State private var errorText: String?

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    private var selectedBytes: Int64 {
        items.filter { selected.contains($0.id) }.reduce(0) { $0 + $1.byteSize }
    }

    var body: some View {
        Group {
            if isLoading {
                ProgressView(L10n.tr("clean.analyzing"))
            } else if items.isEmpty {
                EmptyHint(text: L10n.tr("clean.empty", title))
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(items) { item in
                            Button {
                                toggle(item.id)
                            } label: {
                                AssetThumbnailView(localId: item.id, selected: selected.contains(item.id))
                                    .overlay(alignment: .bottom) {
                                        Text(item.formattedSize)
                                            .font(.caption2.weight(.semibold))
                                            .padding(4)
                                            .frame(maxWidth: .infinity)
                                            .background(.black.opacity(0.45))
                                            .foregroundStyle(.white)
                                    }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding()
                }
            }
        }
        .navigationTitle(title)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(L10n.tr("clean.select_all")) { selected = Set(items.map(\.id)) }
                    Button(L10n.tr("clean.select_none")) { selected.removeAll() }
                    Button(L10n.tr("clean.select_suggested")) { selected = Set(items.map(\.id)) }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
            ToolbarItem(placement: .bottomBar) {
                Button(role: .destructive) {
                    showConfirm = true
                } label: {
                    if isDeleting {
                        ProgressView()
                    } else {
                        Text(L10n.tr("clean.delete_selected", "\(selected.count)"))
                            .frame(maxWidth: .infinity)
                    }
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
        // 相册变更 / 回前台时 dataRevision 递增，强制重新扫描本页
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
        items = await loader()
        // 剔除已不在相册中的选中项
        selected = selected.intersection(Set(items.map(\.id)))
        isLoading = false
    }

    private func deleteSelected() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            let ids = Array(selected)
            let bytes = selectedBytes
            _ = try await PhotoLibraryService.shared.deleteAssets(localIdentifiers: ids)
            items.removeAll { selected.contains($0.id) }
            selected.removeAll()
            app.notifyCleanup(bytes: bytes)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
