//
//  AdStepGate.swift
//  hello
//
//  导航步进门禁：每次 push / pop 计 1 步；
//  每 N 步（N 可配置，默认 4）先展示插页，广告结束后再执行真正的跳转。
//

import Foundation
import Combine

@MainActor
final class AdStepGate: ObservableObject {
    static let shared = AdStepGate()

    /// 累计步数（仅调试/设置页展示）
    @Published private(set) var stepCount: Int = 0

    private init() {}

    /// 执行一次导航步（push 或 pop 共用）。
    /// - Parameter action: 广告流程结束后再调用（真正 `path.append` / `dismiss` 等）
    func performNavigationStep(_ action: @escaping () -> Void) {
        stepCount += 1
        let interval = max(AdConfig.shared.interstitialStepInterval, 1)

        // 命中间隔：先插页，完成后再跳转
        if stepCount % interval == 0 {
            InterstitialAdManager.shared.showThen {
                action()
            }
        } else {
            action()
        }
        objectWillChange.send()
    }

    func resetStepCount() {
        stepCount = 0
    }
}
