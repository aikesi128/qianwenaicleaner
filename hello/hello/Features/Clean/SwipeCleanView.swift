//
//  SwipeCleanView.swift
//  hello
//
//  滑动决策清理：左滑删除队列、右滑保留（类似 Tinder）。
//

import SwiftUI

struct SwipeCleanView: View {
    @EnvironmentObject private var app: AppState

    @State private var deck: [MediaAssetItem] = []
    @State private var pendingDelete: [MediaAssetItem] = []
    @State private var dragOffset: CGSize = .zero
    @State private var isLoading = true
    @State private var showConfirm = false
    @State private var errorText: String?

    var body: some View {
        VStack(spacing: 16) {
            if isLoading {
                Spacer()
                ProgressView(L10n.tr("clean.preparing_cards"))
                Spacer()
            } else if deck.isEmpty {
                EmptyHint(text: pendingDelete.isEmpty ? L10n.tr("clean.swipe_empty") : L10n.tr("clean.swipe_done"))
                if !pendingDelete.isEmpty {
                    Button(L10n.tr("clean.confirm_delete_n", "\(pendingDelete.count)")) { showConfirm = true }
                        .buttonStyle(.borderedProminent)
                        .tint(AppTheme.danger)
                }
            } else {
                ZStack {
                    ForEach(Array(deck.prefix(3).enumerated().reversed()), id: \.element.id) { _, item in
                        card(for: item)
                            .offset(item.id == deck.first?.id ? dragOffset : .zero)
                            .rotationEffect(
                                item.id == deck.first?.id
                                ? .degrees(Double(dragOffset.width / 12))
                                : .zero
                            )
                    }
                }
                .frame(height: 420)
                .padding(.horizontal)

                HStack(spacing: 40) {
                    roundAction(symbol: "xmark", color: AppTheme.danger) { swipeLeft() }
                    roundAction(symbol: "heart.fill", color: AppTheme.accent) { swipeRight() }
                }

                Text(L10n.tr("clean.swipe_hint", "\(pendingDelete.count)"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(L10n.tr("category.swipe"))
        .task(id: app.dataRevision) { await load() }
        .deleteConfirm(
            isPresented: $showConfirm,
            count: pendingDelete.count,
            bytes: pendingDelete.reduce(0) { $0 + $1.byteSize }
        ) {
            Task { await commitDeletes() }
        }
        .alert(L10n.tr("clean.error"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(L10n.tr("clean.ok"), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .gesture(
            DragGesture()
                .onChanged { dragOffset = $0.translation }
                .onEnded { value in
                    if value.translation.width < -120 {
                        swipeLeft()
                    } else if value.translation.width > 120 {
                        swipeRight()
                    } else {
                        withAnimation(.spring) { dragOffset = .zero }
                    }
                }
        )
    }

    private func card(for item: MediaAssetItem) -> some View {
        AssetThumbnailView(localId: item.id)
            .frame(maxWidth: .infinity)
            .frame(height: 420)
            .clipShape(RoundedRectangle(cornerRadius: 24))
            .shadow(color: .black.opacity(0.12), radius: 16, y: 8)
            .overlay(alignment: .topLeading) {
                if dragOffset.width < -40 {
                    label(L10n.tr("clean.delete"), color: AppTheme.danger).padding()
                }
            }
            .overlay(alignment: .topTrailing) {
                if dragOffset.width > 40 {
                    label(L10n.tr("clean.keep_label"), color: AppTheme.accent).padding()
                }
            }
    }

    private func label(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.title2.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .overlay {
                RoundedRectangle(cornerRadius: 8).stroke(color, lineWidth: 3)
            }
            .rotationEffect(.degrees(text == L10n.tr("clean.delete") ? -12 : 12))
    }

    private func roundAction(symbol: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title)
                .foregroundStyle(color)
                .frame(width: 64, height: 64)
                .background(color.opacity(0.12), in: Circle())
        }
    }

    private func swipeLeft() {
        guard let top = deck.first else { return }
        withAnimation(.easeIn) {
            dragOffset = CGSize(width: -500, height: 40)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            pendingDelete.append(top)
            deck.removeFirst()
            dragOffset = .zero
        }
    }

    private func swipeRight() {
        guard !deck.isEmpty else { return }
        withAnimation(.easeIn) {
            dragOffset = CGSize(width: 500, height: 40)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            deck.removeFirst()
            dragOffset = .zero
        }
    }

    private func load() async {
        isLoading = true
        let photoOK = await app.permissions.ensurePhotos()
        guard photoOK else {
            errorText = L10n.tr("clean.need_photos")
            isLoading = false
            return
        }
        // 滑动池：截图 + 模糊（更像「待决策垃圾」）
        let shots = await PhotoLibraryService.shared.scanScreenshots()
        let blur = await PhotoLibraryService.shared.scanBlurry(limit: 80)
        var seen = Set<String>()
        var merged: [MediaAssetItem] = []
        for item in shots + blur where seen.insert(item.id).inserted {
            merged.append(item)
        }
        deck = Array(merged.prefix(60))
        isLoading = false
    }

    private func commitDeletes() async {
        do {
            let ids = pendingDelete.map(\.id)
            let bytes = pendingDelete.reduce(0) { $0 + $1.byteSize }
            _ = try await PhotoLibraryService.shared.deleteAssets(localIdentifiers: ids)
            pendingDelete.removeAll()
            app.notifyCleanup(bytes: bytes)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
