//
//  CleanModels.swift
//  hello
//
//  清理模块共用数据模型：分类、媒体项、分组与扫描结果。
//

import Foundation
import Photos

/// 首页 / 清理页展示的可扫描分类
enum CleanCategory: String, CaseIterable, Identifiable, Hashable {
    case screenshots
    case largeVideos
    case duplicates
    case similar
    case blurry
    case swipe
    case compressPhoto
    case compressVideo

    var id: String { rawValue }

    var title: String {
        switch self {
        case .screenshots: return L10n.tr("category.screenshots")
        case .largeVideos: return L10n.tr("category.large_videos")
        case .duplicates: return L10n.tr("category.duplicates")
        case .similar: return L10n.tr("category.similar")
        case .blurry: return L10n.tr("category.blurry")
        case .swipe: return L10n.tr("category.swipe")
        case .compressPhoto: return L10n.tr("category.compress_photo")
        case .compressVideo: return L10n.tr("category.compress_video")
        }
    }

    var systemImage: String {
        switch self {
        case .screenshots: return "camera.viewfinder"
        case .largeVideos: return "film"
        case .duplicates: return "rectangle.on.rectangle"
        case .similar: return "square.stack.3d.up"
        case .blurry: return "eye.slash"
        case .swipe: return "hand.draw"
        case .compressPhoto: return "photo.badge.arrow.down"
        case .compressVideo: return "video.badge.ellipsis"
        }
    }

    var subtitle: String {
        switch self {
        case .screenshots: return L10n.tr("category.sub.screenshots")
        case .largeVideos: return L10n.tr("category.sub.large_videos")
        case .duplicates: return L10n.tr("category.sub.duplicates")
        case .similar: return L10n.tr("category.sub.similar")
        case .blurry: return L10n.tr("category.sub.blurry")
        case .swipe: return L10n.tr("category.sub.swipe")
        case .compressPhoto: return L10n.tr("category.sub.compress_photo")
        case .compressVideo: return L10n.tr("category.sub.compress_video")
        }
    }
}

/// 单条可展示/删除的媒体资产摘要
struct MediaAssetItem: Identifiable, Hashable {
    let id: String
    let assetLocalIdentifier: String
    let byteSize: Int64
    let creationDate: Date?
    let isVideo: Bool
    var blurScore: Double?
    var aHash: UInt64?

    var formattedSize: String {
        ByteCountFormatter.string(fromByteCount: byteSize, countStyle: .file)
    }
}

/// 重复/相似分组：组内除「最佳/保留项」外可建议删除
struct AssetGroup: Identifiable, Hashable {
    let id: String
    var items: [MediaAssetItem]
    /// 建议保留的第一个（通常为最早或清晰度最高）
    var keepIndex: Int = 0

    var suggestedDeletes: [MediaAssetItem] {
        items.enumerated().compactMap { $0.offset == keepIndex ? nil : $0.element }
    }

    var reclaimableBytes: Int64 {
        suggestedDeletes.reduce(0) { $0 + $1.byteSize }
    }
}

/// 一键扫描汇总，供首页空间环与分类入口使用
struct ScanSnapshot: Equatable {
    var screenshots: [MediaAssetItem] = []
    var largeVideos: [MediaAssetItem] = []
    var duplicateGroups: [AssetGroup] = []
    var similarGroups: [AssetGroup] = []
    var blurry: [MediaAssetItem] = []
    var contactsDuplicateCount: Int = 0
    var contactsIncompleteCount: Int = 0
    var expiredEventCount: Int = 0
    var scannedAt: Date?

    var photoReclaimableBytes: Int64 {
        let shot = screenshots.reduce(0) { $0 + $1.byteSize }
        let large = largeVideos.reduce(0) { $0 + $1.byteSize }
        let dup = duplicateGroups.reduce(0) { $0 + $1.reclaimableBytes }
        let sim = similarGroups.reduce(0) { $0 + $1.reclaimableBytes }
        let blur = blurry.reduce(0) { $0 + $1.byteSize }
        return shot + large + dup + sim + blur
    }

    var totalSuggestedItemCount: Int {
        screenshots.count
            + largeVideos.count
            + duplicateGroups.reduce(0) { $0 + $1.suggestedDeletes.count }
            + similarGroups.reduce(0) { $0 + $1.suggestedDeletes.count }
            + blurry.count
            + contactsDuplicateCount
            + contactsIncompleteCount
            + expiredEventCount
    }

    func count(for category: CleanCategory) -> Int {
        switch category {
        case .screenshots: return screenshots.count
        case .largeVideos: return largeVideos.count
        case .duplicates: return duplicateGroups.reduce(0) { $0 + $1.suggestedDeletes.count }
        case .similar: return similarGroups.reduce(0) { $0 + $1.suggestedDeletes.count }
        case .blurry: return blurry.count
        case .swipe: return screenshots.count + blurry.count
        case .compressPhoto, .compressVideo: return 0
        }
    }

    func bytes(for category: CleanCategory) -> Int64 {
        switch category {
        case .screenshots: return screenshots.reduce(0) { $0 + $1.byteSize }
        case .largeVideos: return largeVideos.reduce(0) { $0 + $1.byteSize }
        case .duplicates: return duplicateGroups.reduce(0) { $0 + $1.reclaimableBytes }
        case .similar: return similarGroups.reduce(0) { $0 + $1.reclaimableBytes }
        case .blurry: return blurry.reduce(0) { $0 + $1.byteSize }
        case .swipe:
            return screenshots.reduce(0) { $0 + $1.byteSize } + blurry.reduce(0) { $0 + $1.byteSize }
        case .compressPhoto, .compressVideo: return 0
        }
    }
}

/// App 内深链目标（主 App + Widget 说明共用）
enum AppDeepLink: String {
    case home
    case clean
    case organize
    case vault
    case charge
    case scan

    static let scheme = "hellocleaner"

    var url: URL {
        URL(string: "\(Self.scheme)://\(rawValue)")!
    }

    static func parse(_ url: URL) -> AppDeepLink? {
        guard url.scheme == scheme else { return nil }
        return AppDeepLink(rawValue: url.host ?? url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
    }
}
