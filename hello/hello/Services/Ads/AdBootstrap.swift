//
//  AdBootstrap.swift
//  hello
//
//  Google Mobile Ads SDK 一次性初始化。
//

import Foundation
import GoogleMobileAds

@MainActor
final class AdBootstrap {
    static let shared = AdBootstrap()

    private var didStart = false
    private var startingTask: Task<Void, Never>?

    func ensureStarted() async {
        if didStart { return }
        if let startingTask {
            await startingTask.value
            return
        }
        let task = Task { @MainActor in
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                MobileAds.shared.start { _ in
                    cont.resume()
                }
            }
            self.didStart = true
            self.startingTask = nil
        }
        startingTask = task
        await task.value
    }
}
