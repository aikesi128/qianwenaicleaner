//
//  CleanHubView.swift
//  hello
//
//  「清理」Tab：相册子模块入口；push/pop 经 AdStepGate 计步插页。
//

import SwiftUI

struct CleanHubView: View {
    @EnvironmentObject private var app: AppState
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section(L10n.tr("clean.section.album")) {
                    ForEach([CleanCategory.screenshots, .largeVideos, .duplicates, .similar, .blurry, .swipe], id: \.self) { cat in
                        Button {
                            AdStepGate.shared.performNavigationStep {
                                path.append(cat)
                            }
                        } label: {
                            CategoryRow(
                                category: cat,
                                count: app.scanEngine.snapshot.count(for: cat),
                                bytes: app.scanEngine.snapshot.bytes(for: cat)
                            )
                            .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                            .listRowBackground(Color.clear)
                        }
                        .buttonStyle(.plain)
                    }
                }

                Section(L10n.tr("clean.section.compress")) {
                    ForEach([CleanCategory.compressPhoto, .compressVideo], id: \.self) { cat in
                        Button {
                            AdStepGate.shared.performNavigationStep {
                                path.append(cat)
                            }
                        } label: {
                            CategoryRow(category: cat, count: 0, bytes: 0)
                                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                                .listRowBackground(Color.clear)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .appScreenBackground()
            .navigationTitle(L10n.tr("tab.clean"))
            .restoreTabBarOnAppear()
            .navigationDestination(for: CleanCategory.self) { cat in
                destination(for: cat)
                    .gatedDismissBack()
            }
            .onChange(of: app.cleanPath) { _, newValue in
                // 首页捷径：计 1 步 push，广告完成后再压栈
                guard let newValue else { return }
                let target = newValue
                app.cleanPath = nil
                AdStepGate.shared.performNavigationStep {
                    path.append(target)
                }
            }
        }
    }

    @ViewBuilder
    private func destination(for category: CleanCategory) -> some View {
        switch category {
        case .screenshots:
            AssetGridCleanView(
                title: category.title,
                loader: { await PhotoLibraryService.shared.scanScreenshots() }
            )
        case .largeVideos:
            LargeVideoCleanView()
        case .duplicates:
            AssetGroupCleanView(
                title: category.title,
                loader: { await PhotoLibraryService.shared.scanExactDuplicates() }
            )
        case .similar:
            AssetGroupCleanView(
                title: category.title,
                loader: { await PhotoLibraryService.shared.scanSimilar() }
            )
        case .blurry:
            AssetGridCleanView(
                title: category.title,
                loader: { await PhotoLibraryService.shared.scanBlurry() }
            )
        case .swipe:
            SwipeCleanView()
        case .compressPhoto:
            PhotoCompressView()
        case .compressVideo:
            VideoCompressView()
        }
    }
}
