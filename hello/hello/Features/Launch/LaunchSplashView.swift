//
//  LaunchSplashView.swift
//  hello
//
//  启动页（由 root present）：
//  1) ATT → 2) 12 秒进度条开始走 → 3) 请求开屏 → 成功展示
//  失败 / 关闭广告 / 超时：dismiss 回 root。
//

import SwiftUI

struct LaunchSplashView: View {
    /// dismiss 回调（关启动页）
    var onFinished: () -> Void

    @State private var progress: CGFloat = 0
    @State private var didFinish = false
    @State private var isAdShowing = false
    @State private var statusText = ""

    /// 进度条总时长（秒），ATT 完成后启动
    private let progressSeconds: Double = 12

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.90, green: 0.96, blue: 0.95),
                    Color(red: 0.95, green: 0.97, blue: 0.98)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                Spacer().frame(height: 80)

                // 顶部：App Icon + App Name
                VStack(spacing: 14) {
                    appIconView
                        .frame(width: 96, height: 96)
                        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                        .shadow(color: .black.opacity(0.12), radius: 12, y: 6)

                    Text(L10n.tr("home.brand"))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                        .foregroundStyle(AppTheme.ink)
                }

                Spacer()

                // 底部：进度条 + 状态
                VStack(spacing: 12) {
                    if !statusText.isEmpty {
                        Text(statusText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AppTheme.ringTrack)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [AppTheme.accent, AppTheme.accentDeep],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(6, geo.size.width * progress))
                        }
                    }
                    .frame(height: 8)
                    .padding(.horizontal, 32)
                    .padding(.bottom, 48)
                }
            }
        }
        .interactiveDismissDisabled(true)
        .task {
            await runLaunchPipeline()
        }
    }

    // MARK: - Icon

    @ViewBuilder
    private var appIconView: some View {
        // 优先取 Assets 中的 AppIcon；失败则用渐变占位
        if let uiImage = UIImage(named: "AppIcon") ?? Self.bundleAppIcon() {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFill()
        } else {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [AppTheme.accent, AppTheme.accentDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    Image(systemName: "sparkles")
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(.white)
                }
        }
    }

    /// 从 Asset Catalog 的 AppIcon 集尝试取出 1024 主图（部分环境 UIImage(named:) 不可用）
    private static func bundleAppIcon() -> UIImage? {
        if let icons = Bundle.main.infoDictionary?["CFBundleIcons"] as? [String: Any],
           let primary = icons["CFBundlePrimaryIcon"] as? [String: Any],
           let files = primary["CFBundleIconFiles"] as? [String],
           let name = files.last {
            return UIImage(named: name)
        }
        return nil
    }

    // MARK: - Pipeline

    private func runLaunchPipeline() async {
        statusText = L10n.tr("ad.splash.init")

        // 0) SDK 初始化
        await AdBootstrap.shared.ensureStarted()

        // 1) ATT（任意结果都继续；必须在广告请求前完成）
        statusText = L10n.tr("ad.splash.att")
        _ = await AttService.requestTrackingIfNeeded()

        // 2) ATT 完成后启动 12s 进度条
        statusText = L10n.tr("ad.splash.loading")
        withAnimation(.linear(duration: progressSeconds)) {
            progress = 1
        }

        // 12s 超时：若广告未在展示中则 dismiss（已展示则等关闭回调）
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(progressSeconds * 1_000_000_000))
            if !didFinish && !isAdShowing {
                finishSplash()
            }
        }

        // 每日上限
        guard AdConfig.shared.canShowOpenAdToday else {
            statusText = L10n.tr("ad.splash.capped")
            finishSplash()
            return
        }

        // 3) 请求并展示开屏
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            AppOpenAdManager.shared.loadAndPresent(
                onWillPresent: {
                    isAdShowing = true
                },
                completion: { result in
                    Task { @MainActor in
                        // 成功关闭 / 任意失败 → dismiss 启动页露出 root
                        _ = result
                        finishSplash()
                        cont.resume()
                    }
                }
            )
        }
    }

    private func finishSplash() {
        guard !didFinish else { return }
        didFinish = true
        isAdShowing = false
        // 启动页结束后预载插页，降低首次命中间隔时的等待
        InterstitialAdManager.shared.preload()
        onFinished()
    }
}
