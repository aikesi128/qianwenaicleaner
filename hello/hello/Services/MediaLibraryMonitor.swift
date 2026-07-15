//
//  MediaLibraryMonitor.swift
//  hello
//
//  监听系统相册变更；从后台拍视频/连拍后回到前台时可据此触发重新扫描。
//

import Foundation
import Photos
import Combine

@MainActor
final class MediaLibraryMonitor: NSObject, ObservableObject {
    /// 每次相册变更自增，供界面以 `.task(id:)` 重新拉数
    @Published private(set) var changeToken: UInt64 = 0

    private var registered = false

    /// 取得相册权限后再注册，避免无权限时无效观察
    func startIfNeeded() {
        let status = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard status == .authorized || status == .limited else { return }
        guard !registered else { return }
        PHPhotoLibrary.shared().register(self)
        registered = true
    }

    /// 主动 bump：用于「回前台」场景（部分设备上 observer 回调有延迟）
    func markNeedsRefresh() {
        changeToken &+= 1
    }
}

extension MediaLibraryMonitor: PHPhotoLibraryChangeObserver {
    nonisolated func photoLibraryDidChange(_ changeInstance: PHChange) {
        Task { @MainActor in
            self.changeToken &+= 1
        }
    }
}
