//
//  AppOpenAdManager.swift
//  hello
//
//  开屏广告：加载 → present → 成功/失败/关闭回调。
//  单元 ID / 每日上限等以 AdConfig 为准。
//

import Foundation
import GoogleMobileAds
import UIKit

enum AppOpenAdError: Error {
    case noRoot
    case loadFailed(String)
    case presentFailed(String)
    case capped
}

@MainActor
final class AppOpenAdManager: NSObject {
    static let shared = AppOpenAdManager()

    private var appOpenAd: AppOpenAd?
    private var isShowing = false
    /// 展示结束（成功关闭 / 失败）后的一次性回调
    private var completion: ((Result<Void, Error>) -> Void)?
    /// 广告即将铺满屏幕（用于启动页禁止 12s 超时拆页面）
    private var onWillPresent: (() -> Void)?

    /// 加载并立即展示开屏；遵守 AdConfig 每日上限。
    func loadAndPresent(
        onWillPresent: (() -> Void)? = nil,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        guard !isShowing else { return }

        let config = AdConfig.shared
        guard config.canShowOpenAdToday else {
            completion(.failure(AppOpenAdError.capped))
            return
        }

        self.completion = completion
        self.onWillPresent = onWillPresent
        let unitID = config.appOpenUnitID
        let request = Request()

        AppOpenAd.load(with: unitID, request: request) { [weak self] ad, error in
            Task { @MainActor in
                guard let self else { return }
                if let error {
                    self.finish(.failure(AppOpenAdError.loadFailed(error.localizedDescription)))
                    return
                }
                guard let ad else {
                    self.finish(.failure(AppOpenAdError.loadFailed("ad is nil")))
                    return
                }
                self.appOpenAd = ad
                ad.fullScreenContentDelegate = self
                self.present(ad)
            }
        }
    }

    private func present(_ ad: AppOpenAd) {
        guard let root = UIKitBridge.topViewController else {
            finish(.failure(AppOpenAdError.noRoot))
            return
        }
        isShowing = true
        ad.present(from: root)
    }

    private func finish(_ result: Result<Void, Error>) {
        let cb = completion
        completion = nil
        onWillPresent = nil
        appOpenAd = nil
        isShowing = false
        cb?(result)
    }
}

extension AppOpenAdManager: FullScreenContentDelegate {
    func adWillPresentFullScreenContent(_ ad: FullScreenPresentingAd) {
        // 成功露出才计次，避免 present 失败仍消耗上限
        AdConfig.shared.recordOpenAdShown()
        onWillPresent?()
    }

    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        finish(.success(()))
    }

    func ad(
        _ ad: FullScreenPresentingAd,
        didFailToPresentFullScreenContentWithError error: Error
    ) {
        finish(.failure(AppOpenAdError.presentFailed(error.localizedDescription)))
    }
}
