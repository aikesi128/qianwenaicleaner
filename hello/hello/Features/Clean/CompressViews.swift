//
//  CompressViews.swift
//  hello
//
//  照片 / 视频压缩：选档位 → 选媒体 → 导出副本到相册。
//

import SwiftUI
import Photos

struct PhotoCompressView: View {
    @EnvironmentObject private var app: AppState
    @State private var quality: PhotoCompressQuality = .medium
    @State private var candidates: [MediaAssetItem] = []
    @State private var selected = Set<String>()
    @State private var status: String = ""
    @State private var busy = false
    @State private var errorText: String?

    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 8)]

    var body: some View {
        VStack(spacing: 0) {
            Picker(L10n.tr("compress.quality"), selection: $quality) {
                ForEach(PhotoCompressQuality.allCases) { q in
                    Text(q.title).tag(q)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            if candidates.isEmpty {
                EmptyHint(text: L10n.tr("compress.no_photos"))
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(candidates) { item in
                            Button {
                                if selected.contains(item.id) {
                                    selected.remove(item.id)
                                } else {
                                    selected.insert(item.id)
                                }
                            } label: {
                                AssetThumbnailView(localId: item.id, selected: selected.contains(item.id))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }

            Text(status)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding()

            Button {
                Task { await compress() }
            } label: {
                if busy {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                } else {
                    Text(L10n.tr("compress.photo_action", "\(selected.count)"))
                        .frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(AppTheme.accent)
            .disabled(selected.isEmpty || busy)
            .padding()
        }
        .navigationTitle(L10n.tr("category.compress_photo"))
        .task(id: app.dataRevision) { await load() }
        .alert(L10n.tr("clean.error"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(L10n.tr("clean.ok"), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .onAppear {
            if status.isEmpty { status = L10n.tr("compress.photo_hint") }
        }
    }

    private func load() async {
        let ok = await app.permissions.ensurePhotos()
        guard ok else {
            errorText = L10n.tr("clean.need_photos")
            return
        }
        // 复用截图池作默认候选，量级可控
        let shots = await PhotoLibraryService.shared.scanScreenshots()
        if shots.isEmpty {
            let blur = await PhotoLibraryService.shared.scanBlurry(limit: 40)
            candidates = blur
        } else {
            candidates = Array(shots.prefix(60))
        }
    }

    private func compress() async {
        busy = true
        defer { busy = false }
        var saved: Int64 = 0
        var count = 0
        for id in selected {
            do {
                let size = try await CompressionService.compressPhoto(localId: id, quality: quality)
                saved += size
                count += 1
            } catch {
                errorText = error.localizedDescription
            }
        }
        if count > 0 {
            status = L10n.tr(
                "compress.photo_done",
                "\(count)",
                ByteCountFormatter.string(fromByteCount: saved, countStyle: .file)
            )
            selected.removeAll()
            app.notifyCleanup(bytes: 0)
        }
    }
}

struct VideoCompressView: View {
    @EnvironmentObject private var app: AppState
    @State private var preset: VideoCompressPreset = .medium
    @State private var videos: [MediaAssetItem] = []
    @State private var selected: String?
    @State private var busy = false
    @State private var status = ""
    @State private var errorText: String?

    var body: some View {
        List {
            Section(L10n.tr("compress.preset")) {
                Picker(L10n.tr("compress.preset"), selection: $preset) {
                    ForEach(VideoCompressPreset.allCases) { p in
                        Text(p.title).tag(p)
                    }
                }
            }
            Section(L10n.tr("compress.video_candidates")) {
                if videos.isEmpty {
                    Text(L10n.tr("compress.no_videos"))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(videos) { v in
                        Button {
                            selected = v.id
                        } label: {
                            HStack {
                                AssetThumbnailView(localId: v.id, selected: selected == v.id)
                                    .frame(width: 64, height: 64)
                                VStack(alignment: .leading) {
                                    Text(v.formattedSize)
                                    Text(v.creationDate?.formatted() ?? "")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if selected == v.id {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(AppTheme.accent)
                                }
                            }
                        }
                    }
                }
            }
            Section {
                Button {
                    Task { await run() }
                } label: {
                    if busy { ProgressView() } else { Text(L10n.tr("compress.video_start")) }
                }
                .disabled(selected == nil || busy)
                Text(status.isEmpty ? L10n.tr("compress.video_hint") : status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(L10n.tr("category.compress_video"))
        .task(id: app.dataRevision) {
            let ok = await app.permissions.ensurePhotos()
            guard ok else { return }
            var list = await PhotoLibraryService.shared.scanLargeVideos()
            if list.isEmpty {
                list = await PhotoLibraryService.shared.fetchRecentVideos(limit: 20)
            }
            videos = list
        }
        .alert(L10n.tr("clean.error"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(L10n.tr("clean.ok"), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func run() async {
        guard let selected else { return }
        busy = true
        defer { busy = false }
        do {
            let size = try await CompressionService.compressVideo(localId: selected, preset: preset)
            status = L10n.tr(
                "compress.video_done",
                ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
            )
            app.notifyCleanup(bytes: 0)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
