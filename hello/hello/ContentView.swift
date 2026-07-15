//
//  ContentView.swift
//  hello
//
//  根 Tab；并由 root present 启动页（冷/热启动开屏广告）。
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var app: AppState
    /// 在根视图监听前后台，比挂在 App 上更可靠
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack(alignment: .top) {
            TabView(selection: $app.selectedTab) {
                HomeView()
                    .tabItem { Label(L10n.tr("tab.home"), systemImage: "house.fill") }
                    .tag(MainTab.home)

                CleanHubView()
                    .tabItem { Label(L10n.tr("tab.clean"), systemImage: "trash.fill") }
                    .tag(MainTab.clean)

                OrganizeHubView()
                    .tabItem { Label(L10n.tr("tab.organize"), systemImage: "person.crop.rectangle.stack") }
                    .tag(MainTab.organize)

                MeView()
                    .tabItem { Label(L10n.tr("tab.me"), systemImage: "gearshape.fill") }
                    .tag(MainTab.me)
            }
            .tint(AppTheme.accent)

            if app.showCleanupBanner {
                CleanupBanner(bytes: app.scanEngine.lastCleanedBytes) {
                    // 与自动消失共用入口，避免手动关闭后计时器再弹一次
                    app.dismissCleanupBanner()
                }
                .padding(.top, 8)
                .zIndex(1)
            }
        }
        // 1) root 已设置；2) present 启动页做 ATT + 开屏
        // 热启动时 disablesAnimations，避免从底部滑入
        .fullScreenCover(isPresented: $app.showLaunchSplash) {
            LaunchSplashView {
                app.dismissLaunchSplash()
            }
            .transaction { transaction in
                if app.suppressLaunchSplashAnimation {
                    transaction.disablesAnimations = true
                }
            }
        }
        .transaction { transaction in
            if app.suppressLaunchSplashAnimation {
                transaction.disablesAnimations = true
            }
        }
        .onChange(of: scenePhase) { _, phase in
            app.handleScenePhase(phase)
        }
        .alert(
            L10n.tr("vault.tip"),
            isPresented: Binding(
                get: { app.bootstrapMessage != nil },
                set: { if !$0 { app.bootstrapMessage = nil } }
            )
        ) {
            Button(L10n.tr("common.ok"), role: .cancel) {}
        } message: {
            Text(app.bootstrapMessage ?? "")
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(AppState())
}
