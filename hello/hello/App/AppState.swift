//
//  AppState.swift
//  hello
//
//  全局路由与依赖注入：Tab、深链、扫描引擎、权限、前后台刷新、语言、联系人种子。
//

import Foundation
import SwiftUI
import Combine

enum MainTab: Hashable {
    case home
    case clean
    case organize
    case me
}

@MainActor
final class AppState: ObservableObject {
    @Published var selectedTab: MainTab = .home
    @Published var cleanPath: CleanCategory?
    @Published var openVault = false
    @Published var openCharge = false
    @Published var showCleanupBanner = false
    /// 相册/前台变更版本号：子页面用 `.task(id:)` 重新拉数
    @Published private(set) var dataRevision: UInt64 = 0
    /// 初始化联系人种子结果提示（一次性）
    @Published var bootstrapMessage: String?
    /// 由 root present 的启动页（冷启动默认打开；热启动按配置打开）
    @Published var showLaunchSplash = true
    /// 热启动 present/dismiss 启动页时关闭系统转场动画
    @Published private(set) var suppressLaunchSplashAnimation = false

    let permissions = PermissionManager()
    let scanEngine = ScanEngine()
    let vault = VaultService.shared
    let language = LanguageManager.shared
    let mediaMonitor = MediaLibraryMonitor()
    let adConfig = AdConfig.shared

    /// 嵌套 ObservableObject 的变更默认不会冒泡到 AppState，需手动转发
    private var observationBag: Set<AnyCancellable> = []
    /// 自动重扫防抖，避免连拍时扫风暴
    private var autoRescanWorkItem: DispatchWorkItem?
    private var lastAutoRescanAt: Date?
    private var didBootstrap = false
    /// 是否已进入过后台（用于区分冷启动首次 active 与热启动）
    private var didEnterBackground = false
    /// 「已释放…」等成功反馈横幅的自动消失任务（连续触发时重置计时）
    private var cleanupBannerDismissWorkItem: DispatchWorkItem?

    init() {
        bindNestedObjects()
    }

    private func bindNestedObjects() {
        let forward: () -> Void = { [weak self] in
            self?.objectWillChange.send()
        }
        scanEngine.objectWillChange
            .receive(on: RunLoop.main)
            .sink { _ in forward() }
            .store(in: &observationBag)
        permissions.objectWillChange
            .receive(on: RunLoop.main)
            .sink { _ in forward() }
            .store(in: &observationBag)
        vault.objectWillChange
            .receive(on: RunLoop.main)
            .sink { _ in forward() }
            .store(in: &observationBag)
        language.objectWillChange
            .receive(on: RunLoop.main)
            .sink { _ in forward() }
            .store(in: &observationBag)
        mediaMonitor.objectWillChange
            .receive(on: RunLoop.main)
            .sink { _ in forward() }
            .store(in: &observationBag)
        adConfig.objectWillChange
            .receive(on: RunLoop.main)
            .sink { _ in forward() }
            .store(in: &observationBag)

        // 相册变更 → 递增 dataRevision，并在曾扫描过时自动重扫
        mediaMonitor.$changeToken
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.handleLibraryOrForegroundChange(reason: "photoLibrary")
            }
            .store(in: &observationBag)
    }

    /// 启动页结束：dismiss 回 root（热启动无动画进出），并执行 A 计划。
    /// A 计划：开屏关闭或无开屏进首页后，自动执行一次「一键扫描」。
    func dismissLaunchSplash() {
        if suppressLaunchSplashAnimation {
            var transaction = Transaction()
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                showLaunchSplash = false
                suppressLaunchSplashAnimation = false
            }
        } else {
            showLaunchSplash = false
        }
        // 进首页后跑 A 计划（开屏展示过并关闭 / 未展示开屏都会走到这里）
        Task { await runPlanA() }
    }

    /// A 计划：切到首页并自动触发一次一键扫描
    func runPlanA() async {
        selectedTab = .home
        // 启动页刚结束，稍晚一帧再扫，避免与 fullScreenCover dismiss 动画抢主线程
        try? await Task.sleep(nanoseconds: 200_000_000)
        guard !scanEngine.isScanning else { return }
        await startScan()
    }

    /// 热启动弹出启动页：立即盖住 root，不带动画
    private func presentLaunchSplashWithoutAnimation() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            suppressLaunchSplashAnimation = true
            showLaunchSplash = true
        }
    }

    // MARK: - Bootstrap

    /// App 冷启动：权限刷新、联系人种子、相册监听
    func bootstrapIfNeeded() async {
        guard !didBootstrap else { return }
        didBootstrap = true
        permissions.refresh()

        // 联系人为空时写入演示数据（需通讯录权限）
        if await permissions.ensureContacts() {
            do {
                let count = try await ContactSeedService.shared.seedIfNeeded()
                if count > 0 {
                    bootstrapMessage = language.tr("seed.contacts_ready")
                }
            } catch {
                // 种子失败不阻断主流程；用户仍可在整理页手动授权后重试
            }
        }

        if permissions.photosGranted {
            mediaMonitor.startIfNeeded()
        }
    }

    // MARK: - Foreground / library refresh

    func handleScenePhase(_ phase: ScenePhase) {
        if phase == .background || phase == .inactive {
            // inactive 也可能进多任务；以 background 为准记热启动
            if phase == .background {
                didEnterBackground = true
            }
            return
        }
        guard phase == .active else { return }

        // 热启动：按配置文件决定是否再次 present 启动页以拉开屏
        if didEnterBackground {
            didEnterBackground = false
            if adConfig.showOnHotStart && !showLaunchSplash {
                presentLaunchSplashWithoutAnimation()
            }
        }

        permissions.refresh()
        // 启动页展示期间暂缓相册重扫，避免与广告初始化抢资源
        guard !showLaunchSplash else { return }

        if permissions.photosGranted {
            mediaMonitor.startIfNeeded()
        }
        handleLibraryOrForegroundChange(reason: "foreground")
    }

    private func handleLibraryOrForegroundChange(reason: String) {
        dataRevision &+= 1

        // 仅在「曾经扫过」且当前未在扫时自动重扫，让首页数字与真实相册同步
        guard scanEngine.snapshot.scannedAt != nil,
              !scanEngine.isScanning,
              permissions.photosGranted else { return }

        autoRescanWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // 最少间隔 2 秒，连拍场景合并为一次扫描
            if let last = self.lastAutoRescanAt, Date().timeIntervalSince(last) < 2 {
                return
            }
            self.lastAutoRescanAt = Date()
            Task { await self.startScan() }
        }
        autoRescanWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    // MARK: - Deep link / scan

    func handleDeepLink(_ url: URL) {
        guard let link = AppDeepLink.parse(url) else { return }
        switch link {
        case .home:
            selectedTab = .home
        case .clean:
            selectedTab = .clean
        case .organize:
            selectedTab = .organize
        case .vault:
            selectedTab = .me
            // 深链进入也计 1 步 push；插页完成后再打开
            AdStepGate.shared.performNavigationStep { [weak self] in
                self?.openVault = true
            }
        case .charge:
            selectedTab = .me
            AdStepGate.shared.performNavigationStep { [weak self] in
                self?.openCharge = true
            }
        case .scan:
            selectedTab = .home
            Task { await startScan() }
        }
    }

    func startScan() async {
        scanEngine.prepareForScan()
        permissions.refresh()

        let photoOK = await permissions.ensurePhotos()
        guard photoOK else {
            scanEngine.failScan(message: language.tr("home.photo_permission"))
            return
        }
        mediaMonitor.startIfNeeded()

        await scanEngine.runFullScan(
            includeContacts: permissions.contactsGranted,
            includeCalendar: permissions.calendarGranted
        )
        // 扫描完成后同步 bump，确保清理子页与最新结果一致
        dataRevision &+= 1
    }

    func notifyCleanup(bytes: Int64) {
        scanEngine.recordCleanup(bytes: bytes)
        withAnimation { showCleanupBanner = true }
        // 成功反馈类横幅：2 秒后自动消失；再次清理时取消旧计时并重新计时
        scheduleCleanupBannerAutoDismiss()
        // 删除后相册会变，主动触发变更链路
        mediaMonitor.markNeedsRefresh()
    }

    /// 手动关闭清理反馈横幅（同时取消自动消失计时，避免关闭后再次闪一下）
    func dismissCleanupBanner() {
        cleanupBannerDismissWorkItem?.cancel()
        cleanupBannerDismissWorkItem = nil
        withAnimation { showCleanupBanner = false }
    }

    /// 成功提示统一 2s 自动消失
    private func scheduleCleanupBannerAutoDismiss() {
        cleanupBannerDismissWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            withAnimation { self.showCleanupBanner = false }
            self.cleanupBannerDismissWorkItem = nil
        }
        cleanupBannerDismissWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }
}
