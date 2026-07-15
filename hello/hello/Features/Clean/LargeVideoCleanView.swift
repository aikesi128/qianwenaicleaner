//
//  LargeVideoCleanView.swift
//  hello
//
//  大视频清理：尺寸分类筛选（每 50MB 一档）+ 排序下拉。
//  尺寸区间采用左闭右开 [下限, 上限)，故恰好 50MB 归入「50–100 MB」。
//

import SwiftUI

// MARK: - 尺寸筛选

/// 大视频尺寸筛选。边界约定：左闭右开 `[lower, upper)`，单位 MB。
/// 例：50MB 整 → 属于 50–100，不属于 0–50。
enum LargeVideoSizeFilter: Hashable, Identifiable {
    case all
    /// upperMB == nil 表示无上限：`[lower, +∞)`
    case range(lowerMB: Int, upperMB: Int?)

    var id: String {
        switch self {
        case .all: return "all"
        case .range(let lo, let hi):
            return hi.map { "\(lo)-\($0)" } ?? "\(lo)+"
        }
    }

    var title: String {
        switch self {
        case .all:
            return L10n.tr("video.filter.all")
        case .range(let lo, let hi):
            if let hi {
                return L10n.tr("video.filter.range", "\(lo)", "\(hi)")
            }
            return L10n.tr("video.filter.range_up", "\(lo)")
        }
    }

    /// 是否命中该档（字节与 MB 换算后按左闭右开判断）
    func matches(_ bytes: Int64) -> Bool {
        switch self {
        case .all:
            return true
        case .range(let lowerMB, let upperMB):
            let lower = Int64(lowerMB) * 1024 * 1024
            guard bytes >= lower else { return false }
            if let upperMB {
                let upper = Int64(upperMB) * 1024 * 1024
                return bytes < upper
            }
            return true
        }
    }

    /// 生成「全部 + 每 50MB 一档」；**仅保留当前数据有落入的区间**（空档不展示）。
    static func filters(for items: [MediaAssetItem]) -> [LargeVideoSizeFilter] {
        guard let maxBytes = items.map(\.byteSize).max() else {
            return [.all]
        }
        let step = 50
        let maxMB = Int((maxBytes + 1024 * 1024 - 1) / (1024 * 1024)) // ceil 到 MB
        let stepsNeeded = max((maxMB + step - 1) / step, 1)
        var list: [LargeVideoSizeFilter] = [.all]
        for i in 0..<stepsNeeded {
            let bucket: LargeVideoSizeFilter = .range(lowerMB: i * step, upperMB: (i + 1) * step)
            // 没有任何视频落在该左闭右开区间则不展示
            if items.contains(where: { bucket.matches($0.byteSize) }) {
                list.append(bucket)
            }
        }
        return list
    }
}

// MARK: - 排序

/// 大视频排序（文案面向用户，避免「时间最近」等口语）
enum LargeVideoSortOption: String, CaseIterable, Identifiable {
    case newestFirst
    case oldestFirst
    case largestFirst
    case smallestFirst

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newestFirst: return L10n.tr("video.sort.newest")
        case .oldestFirst: return L10n.tr("video.sort.oldest")
        case .largestFirst: return L10n.tr("video.sort.largest")
        case .smallestFirst: return L10n.tr("video.sort.smallest")
        }
    }

    func sorted(_ items: [MediaAssetItem]) -> [MediaAssetItem] {
        switch self {
        case .newestFirst:
            return items.sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }
        case .oldestFirst:
            return items.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
        case .largestFirst:
            return items.sorted { $0.byteSize > $1.byteSize }
        case .smallestFirst:
            return items.sorted { $0.byteSize < $1.byteSize }
        }
    }
}

// MARK: - 页面

struct LargeVideoCleanView: View {
    @EnvironmentObject private var app: AppState

    @State private var allItems: [MediaAssetItem] = []
    @State private var selected = Set<String>()
    @State private var isLoading = true
    @State private var showConfirm = false
    @State private var isDeleting = false
    @State private var errorText: String?

    @State private var sizeFilter: LargeVideoSizeFilter = .all
    @State private var sortOption: LargeVideoSortOption = .newestFirst

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    private var sizeFilters: [LargeVideoSizeFilter] {
        LargeVideoSizeFilter.filters(for: allItems)
    }

    /// 当前筛选 + 排序后的列表
    private var displayedItems: [MediaAssetItem] {
        let filtered = allItems.filter { sizeFilter.matches($0.byteSize) }
        return sortOption.sorted(filtered)
    }

    private var selectedBytes: Int64 {
        displayedItems.filter { selected.contains($0.id) }.reduce(0) { $0 + $1.byteSize }
    }

    var body: some View {
        VStack(spacing: 0) {
            if !isLoading && !allItems.isEmpty {
                filterAndSortBar
            }

            Group {
                if isLoading {
                    ProgressView(L10n.tr("clean.analyzing"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if allItems.isEmpty {
                    EmptyHint(text: L10n.tr("clean.empty", L10n.tr("category.large_videos")))
                } else if displayedItems.isEmpty {
                    EmptyHint(text: L10n.tr("video.filter.empty"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(displayedItems) { item in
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
        }
        .navigationTitle(L10n.tr("category.large_videos"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(L10n.tr("clean.select_all")) {
                        selected = Set(displayedItems.map(\.id))
                    }
                    Button(L10n.tr("clean.select_none")) { selected.removeAll() }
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
        .task(id: app.dataRevision) {
            await reload()
        }
        .onChange(of: sizeFilter) { _, _ in
            // 切换筛选后去掉不在当前列表中的选中项
            let visible = Set(displayedItems.map(\.id))
            selected = selected.intersection(visible)
        }
    }

    // MARK: - 筛选 / 排序栏

    private var filterAndSortBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 尺寸分类：横向胶囊
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(sizeFilters) { filter in
                        Button {
                            sizeFilter = filter
                        } label: {
                            Text(filter.title)
                                .font(.subheadline.weight(.medium))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(
                                    sizeFilter == filter ? AppTheme.accent : AppTheme.mist,
                                    in: Capsule()
                                )
                                .foregroundStyle(sizeFilter == filter ? Color.white : AppTheme.ink)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }

            // 排序下拉
            HStack {
                Text(L10n.tr("video.sort.label"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Menu {
                    ForEach(LargeVideoSortOption.allCases) { option in
                        Button {
                            sortOption = option
                        } label: {
                            if option == sortOption {
                                Label(option.title, systemImage: "checkmark")
                            } else {
                                Text(option.title)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(sortOption.title)
                            .font(.subheadline.weight(.semibold))
                        Image(systemName: "chevron.up.chevron.down")
                            .font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(AppTheme.accent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(AppTheme.accent.opacity(0.12), in: Capsule())
                }
                Spacer()
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 10)
        .background(AppTheme.cardBackground.opacity(0.6))
    }

    // MARK: - Actions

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
        allItems = await PhotoLibraryService.shared.scanLargeVideos()
        // 默认按「最新优先」；若当前筛选档因数据变化消失则回到「全部」
        if !sizeFilters.contains(sizeFilter) {
            sizeFilter = .all
        }
        selected = selected.intersection(Set(allItems.map(\.id)))
        isLoading = false
    }

    private func deleteSelected() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            let ids = Array(selected)
            let bytes = selectedBytes
            _ = try await PhotoLibraryService.shared.deleteAssets(localIdentifiers: ids)
            allItems.removeAll { selected.contains($0.id) }
            selected.removeAll()
            // 删除后若当前尺寸档已无数据，回退到「全部」
            if !sizeFilters.contains(sizeFilter) {
                sizeFilter = .all
            }
            app.notifyCleanup(bytes: bytes)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
