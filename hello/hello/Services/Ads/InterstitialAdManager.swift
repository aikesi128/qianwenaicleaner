//
//  InterstitialAdManager.swift
//  hello
//
//  AdMob 插页：预加载 + 展示；关闭/失败后执行后续导航。
//  使用 AdConfig.interstitialUnitID（默认 Google 测试单元）。
//

import Foundation
import GoogleMobileAds
import UIKit

@MainActor
final class InterstitialAdManager: NSObject {
    static let shared = InterstitialAdManager()

    private var interstitial: InterstitialAd?
    private var isShowing = false
    private var isLoading = false
    private var pendingCompletion: (() -> Void)?

    /// 后台预加载，供步进命中时即时展示
    func preload() {
        guard interstitial == nil, !isLoading, !isShowing else { return }
        isLoading = true
        let unitID = AdConfig.shared.interstitialUnitID
        InterstitialAd.load(with: unitID, request: Request()) { [weak self] ad, error in
            Task { @MainActor in
                guard let self else { return }
                self.isLoading = false
                if let error {
                    print("[Interstitial] load failed: \(error.localizedDescription)")
                    self.interstitial = nil
                    return
                }
                self.interstitial = ad
                ad?.fullScreenContentDelegate = self
            }
        }
    }

    /// 展示插页；结束后（成功关闭或任意失败）调用 completion，再执行页面跳转。
    func showThen(completion: @escaping () -> Void) {
        if isShowing {
            completion()
            return
        }

        pendingCompletion = completion

        if let ad = interstitial {
            present(ad)
            return
        }

        // 无缓存则现场加载再展示；失败则直接放行导航
        isLoading = true
        let unitID = AdConfig.shared.interstitialUnitID
        InterstitialAd.load(with: unitID, request: Request()) { [weak self] ad, error in
            Task { @MainActor in
                guard let self else { return }
                self.isLoading = false
                if let error {
                    print("[Interstitial] load failed: \(error.localizedDescription)")
                    self.finishAndContinue()
                    return
                }
                guard let ad else {
                    self.finishAndContinue()
                    return
                }
                self.interstitial = ad
                ad.fullScreenContentDelegate = self
                self.present(ad)
            }
        }
    }

    private func present(_ ad: InterstitialAd) {
        guard let root = UIKitBridge.topViewController else {
            finishAndContinue()
            return
        }
        isShowing = true
        ad.present(from: root)
    }

    private func finishAndContinue() {
        let cb = pendingCompletion
        pendingCompletion = nil
        interstitial = nil
        isShowing = false
        cb?()
        // 展示结束后预载下一条，降低下次命中等待
        preload()
    }
}

extension InterstitialAdManager: FullScreenContentDelegate {
    func adDidDismissFullScreenContent(_ ad: FullScreenPresentingAd) {
        finishAndContinue()
    }

    func ad(
        _ ad: FullScreenPresentingAd,
        didFailToPresentFullScreenContentWithError error: Error
    ) {
        finishAndContinue()
    }
}
