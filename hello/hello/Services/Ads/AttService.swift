//
//  AttService.swift
//  hello
//
//  App Tracking Transparency：启动页在请求开屏广告之前完成 ATT。
//

import Foundation
import AppTrackingTransparency
import AdSupport

enum AttService {
    /// 请求跟踪授权；已决定过则直接返回当前状态。
    @MainActor
    static func requestTrackingIfNeeded() async -> ATTrackingManager.AuthorizationStatus {
        let current = ATTrackingManager.trackingAuthorizationStatus
        // 仅 notDetermined 需要弹窗；其余状态直接继续广告流程
        guard current == .notDetermined else { return current }

        return await withCheckedContinuation { cont in
            ATTrackingManager.requestTrackingAuthorization { status in
                cont.resume(returning: status)
            }
        }
    }
}
