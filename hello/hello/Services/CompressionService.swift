//
//  CompressionService.swift
//  hello
//
//  照片 JPEG 多档压缩、视频 AVAssetExport 压成更小副本并写回相册。
//

import Foundation
import UIKit
import Photos
import AVFoundation

enum PhotoCompressQuality: String, CaseIterable, Identifiable {
    case high
    case medium
    case low

    var id: String { rawValue }

    var title: String {
        switch self {
        case .high: return L10n.tr("compress.high")
        case .medium: return L10n.tr("compress.medium")
        case .low: return L10n.tr("compress.low")
        }
    }

    var jpegQuality: CGFloat {
        switch self {
        case .high: return 0.85
        case .medium: return 0.55
        case .low: return 0.3
        }
    }
}

enum VideoCompressPreset: String, CaseIterable, Identifiable {
    case medium
    case low

    var id: String { rawValue }

    var title: String {
        switch self {
        case .medium: return L10n.tr("compress.video_medium")
        case .low: return L10n.tr("compress.video_low")
        }
    }

    var avPreset: String {
        switch self {
        case .medium: return AVAssetExportPreset1280x720
        case .low: return AVAssetExportPreset960x540
        }
    }
}

enum CompressionService {

    /// 压缩照片并另存到相册，返回新文件估算体积
    static func compressPhoto(localId: String, quality: PhotoCompressQuality) async throws -> Int64 {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localId], options: nil).firstObject else {
            throw PhotoLibraryError.deleteFailed("找不到照片")
        }
        let image: UIImage = try await withCheckedThrowingContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.isNetworkAccessAllowed = true
            opts.deliveryMode = .highQualityFormat
            var finished = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: PHImageManagerMaximumSize,
                contentMode: .aspectFit,
                options: opts
            ) { img, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                guard !degraded, !finished else { return }
                finished = true
                if let img {
                    cont.resume(returning: img)
                } else {
                    cont.resume(throwing: PhotoLibraryError.deleteFailed("读取照片失败"))
                }
            }
        }
        guard let data = image.jpegData(compressionQuality: quality.jpegQuality) else {
            throw PhotoLibraryError.deleteFailed("压缩失败")
        }
        try await PHPhotoLibrary.shared().performChanges {
            let req = PHAssetCreationRequest.forAsset()
            req.addResource(with: .photo, data: data, options: nil)
        }
        return Int64(data.count)
    }

    /// 导出压缩视频并写入相册
    static func compressVideo(localId: String, preset: VideoCompressPreset) async throws -> Int64 {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localId], options: nil).firstObject else {
            throw PhotoLibraryError.deleteFailed("找不到视频")
        }
        let avAsset: AVAsset = try await withCheckedThrowingContinuation { cont in
            let opts = PHVideoRequestOptions()
            opts.isNetworkAccessAllowed = true
            PHImageManager.default().requestAVAsset(forVideo: asset, options: opts) { av, _, _ in
                if let av {
                    cont.resume(returning: av)
                } else {
                    cont.resume(throwing: PhotoLibraryError.deleteFailed("读取视频失败"))
                }
            }
        }

        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("compress-\(UUID().uuidString).mp4")
        if FileManager.default.fileExists(atPath: outURL.path) {
            try? FileManager.default.removeItem(at: outURL)
        }

        guard let export = AVAssetExportSession(asset: avAsset, presetName: preset.avPreset) else {
            throw PhotoLibraryError.deleteFailed("导出器不可用")
        }
        export.outputURL = outURL
        export.outputFileType = .mp4
        export.shouldOptimizeForNetworkUse = true
        await export.export()
        guard export.status == .completed else {
            throw PhotoLibraryError.deleteFailed(export.error?.localizedDescription ?? "视频压缩失败")
        }

        let size = (try? outURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? 0
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outURL)
        }
        try? FileManager.default.removeItem(at: outURL)
        return size
    }
}
