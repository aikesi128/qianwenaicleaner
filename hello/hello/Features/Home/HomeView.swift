//
//  HomeView.swift
//  hello
//
//  首页：空间环 + 一键扫描 + 分类入口捷径。
//

import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var app: AppState

    private var reclaimable: Int64 { app.scanEngine.snapshot.photoReclaimableBytes }
    private var ringProgress: Double {
        min(Double(reclaimable) / Double(512 * 1024 * 1024), 1)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    SpaceRingView(
                        progress: app.scanEngine.isScanning ? app.scanEngine.progress : ringProgress,
                        centerTitle: ByteCountFormatter.string(fromByteCount: reclaimable, countStyle: .file),
                        centerSubtitle: L10n.tr("home.reclaimable")
                    )
                    .padding(.top, 12)
                    .scaleEffect(app.scanEngine.isScanning ? 0.98 : 1)
                    .animation(.spring(response: 0.45, dampingFraction: 0.8), value: app.scanEngine.isScanning)

                    VStack(spacing: 8) {
                        Text(L10n.tr("home.brand"))
                            .font(.system(size: 30, weight: .bold, design: .rounded))
                            .foregroundStyle(AppTheme.ink)
                        Text(L10n.tr("home.tagline"))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    Button {
                        Task { @MainActor in
                            await app.startScan()
                        }
                    } label: {
                        HStack {
                            if app.scanEngine.isScanning {
                                ProgressView()
                                    .tint(.white)
                                Text(app.scanEngine.stageText)
                                    .lineLimit(1)
                            } else {
                                Image(systemName: "wand.and.stars")
                                Text(L10n.tr("home.scan"))
                            }
                        }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            LinearGradient(
                                colors: [AppTheme.accent, AppTheme.accentDeep],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            in: Capsule()
                        )
                        .foregroundStyle(.white)
                    }
                    .disabled(app.scanEngine.isScanning)
                    .padding(.horizontal)

                    if !app.scanEngine.isScanning && app.scanEngine.snapshot.scannedAt != nil {
                        Text(app.scanEngine.stageText)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AppTheme.accentDeep)
                            .padding(.horizontal)
                    }

                    if let err = app.scanEngine.lastError {
                        Text(err)
                            .font(.footnote)
                            .foregroundStyle(AppTheme.danger)
                            .padding(.horizontal)
                            .multilineTextAlignment(.center)
                    }

                    if let at = app.scanEngine.snapshot.scannedAt {
                        Text(
                            L10n.tr(
                                "home.last_scan",
                                at.formatted(date: .abbreviated, time: .shortened),
                                "\(app.scanEngine.snapshot.totalSuggestedItemCount)"
                            )
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 10) {
                        ForEach([CleanCategory.screenshots, .largeVideos, .duplicates, .similar, .blurry], id: \.self) { cat in
                            Button {
                                app.selectedTab = .clean
                                app.cleanPath = cat
                            } label: {
                                CategoryRow(
                                    category: cat,
                                    count: app.scanEngine.snapshot.count(for: cat),
                                    bytes: app.scanEngine.snapshot.bytes(for: cat)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                    .padding(.bottom, 24)
                }
            }
            .appScreenBackground()
            .navigationBarTitleDisplayMode(.inline)
            .restoreTabBarOnAppear()
        }
    }
}
