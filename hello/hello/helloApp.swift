//
//  helloApp.swift
//  hello
//
//  App 入口：注入全局状态、深链、前后台刷新与冷启动引导。
//

import SwiftUI

@main
struct helloApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(appState.language)
                // 语言切换时强制重建整棵界面树
                .id(appState.language.layoutEpoch)
                .environment(\.locale, appState.language.language.locale)
                .task {
                    await appState.bootstrapIfNeeded()
                }
                .onOpenURL { url in
                    appState.handleDeepLink(url)
                }
                .onChange(of: appState.language.language) { _, _ in
                    // 语言切换后刷新空闲态扫描文案
                    appState.scanEngine.reloadLocalizedStageIfIdle()
                }
        }
    }
}
