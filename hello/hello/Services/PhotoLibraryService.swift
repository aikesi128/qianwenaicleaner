//
//  PhotoLibraryService.swift
//  hello
//
//  Photos 封装：枚举资产、取缩略/原数据、批量删除。
//

import Foundation
import Photos
import UIKit

enum PhotoLibraryError: LocalizedError {
    case denied
    case deleteFailed(String)

    var errorDescription: String? {
        switch self {
        case .denied: return "相册权限未授权"
        case .deleteFailed(let msg): return msg
        }
    }
}

actor PhotoLibraryService {
    static let shared = PhotoLibraryService()

    /// 大视频阈值：默认 100MB
    private let largeVideoBytes: Int64 = 100 * 1024 * 1024
    /// 模糊判定阈值（拉普拉斯方差）
    private let blurThreshold: Double = 80
    /// 相似 aHash 汉明距离阈值
    private let similarDistance = 8
    /// 相似/模糊扫描最大采样数（保证首版速度）
    private let analysisCap = 400

    // MARK: - Fetch

    func fetchAllAssets(mediaType: PHAssetMediaType? = nil) -> PHFetchResult<PHAsset> {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.includeHiddenAssets = false
        if let mediaType {
            options.predicate = NSPredicate(format: "mediaType == %d", mediaType.rawValue)
        }
        return PHAsset.fetchAssets(with: options)
    }

    func approximateByteSize(of asset: PHAsset) -> Int64 {
        let resources = PHAssetResource.assetResources(for: asset)
        if let resource = resources.first,
           let size = resource.value(forKey: "fileSize") as? CLong {
            return Int64(size)
        }
        // 回退估算：像素 × 估算系数
        let pixels = Int64(asset.pixelWidth) * Int64(asset.pixelHeight)
        if asset.mediaType == .video {
            let duration = Int64(max(asset.duration, 1))
            return max(pixels / 4, duration * 350_000)
        }
        return max(pixels / 6, 80_000)
    }

    func makeItem(from asset: PHAsset) -> MediaAssetItem {
        MediaAssetItem(
            id: asset.localIdentifier,
            assetLocalIdentifier: asset.localIdentifier,
            byteSize: approximateByteSize(of: asset),
            creationDate: asset.creationDate,
            isVideo: asset.mediaType == .video
        )
    }

    func asset(for localId: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [localId], options: nil).firstObject
    }

    // MARK: - Category scans

    func scanScreenshots() -> [MediaAssetItem] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.predicate = NSPredicate(format: "(mediaSubtype & %d) != 0", PHAssetMediaSubtype.photoScreenshot.rawValue)
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var items: [MediaAssetItem] = []
        result.enumerateObjects { asset, _, _ in
            items.append(self.makeItem(from: asset))
        }
        return items
    }

    func scanLargeVideos() -> [MediaAssetItem] {
        let result = fetchAllAssets(mediaType: .video)
        var items: [MediaAssetItem] = []
        result.enumerateObjects { asset, _, _ in
            let item = self.makeItem(from: asset)
            if item.byteSize >= self.largeVideoBytes {
                items.append(item)
            }
        }
        return items.sorted { $0.byteSize > $1.byteSize }
    }

    /// 精确重复：对资源取 MD5 分组（限制前 N 张以免过慢）
    func scanExactDuplicates(limit: Int = 300) async -> [AssetGroup] {
        let result = fetchAllAssets(mediaType: .image)
        var hashMap: [String: [MediaAssetItem]] = [:]
        var count = 0
        var assets: [PHAsset] = []
        result.enumerateObjects { asset, _, stop in
            assets.append(asset)
            count += 1
            if count >= limit { stop.pointee = true }
        }

        for asset in assets {
            if let data = await requestImageData(for: asset) {
                let digest = ImageAlgorithms.md5Hex(of: data)
                let item = makeItem(from: asset)
                hashMap[digest, default: []].append(item)
            }
        }

        return hashMap.values
            .filter { $0.count > 1 }
            .enumerated()
            .map { idx, items in
                let sorted = items.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
                return AssetGroup(id: "dup-\(idx)", items: sorted, keepIndex: 0)
            }
            .sorted { $0.reclaimableBytes > $1.reclaimableBytes }
    }

    /// 相似图：aHash + 汉明距离聚类（简易 O(n²) 小样本）
    func scanSimilar(limit: Int? = nil) async -> [AssetGroup] {
        let cap = limit ?? analysisCap
        let thumbs = await loadThumbnailBatch(limit: cap)
        var tagged: [(MediaAssetItem, UInt64)] = []
        for (item, image) in thumbs {
            if let hash = ImageAlgorithms.averageHash(from: image) {
                var mutable = item
                mutable.aHash = hash
                tagged.append((mutable, hash))
            }
        }

        var used = Set<String>()
        var groups: [AssetGroup] = []
        for i in 0..<tagged.count {
            let (itemI, hashI) = tagged[i]
            if used.contains(itemI.id) { continue }
            var cluster = [itemI]
            used.insert(itemI.id)
            for j in (i + 1)..<tagged.count {
                let (itemJ, hashJ) = tagged[j]
                if used.contains(itemJ.id) { continue }
                if ImageAlgorithms.hammingDistance(hashI, hashJ) <= similarDistance {
                    cluster.append(itemJ)
                    used.insert(itemJ.id)
                }
            }
            if cluster.count > 1 {
                let sorted = cluster.sorted { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }
                groups.append(AssetGroup(id: "sim-\(groups.count)", items: sorted, keepIndex: 0))
            }
        }
        return groups.sorted { $0.reclaimableBytes > $1.reclaimableBytes }
    }

    /// 模糊图：拉普拉斯方差低于阈值
    func scanBlurry(limit: Int? = nil) async -> [MediaAssetItem] {
        let cap = limit ?? analysisCap
        let thumbs = await loadThumbnailBatch(limit: cap)
        var blurry: [MediaAssetItem] = []
        for (item, image) in thumbs {
            if let score = ImageAlgorithms.laplacianVariance(of: image), score < blurThreshold {
                var mutable = item
                mutable.blurScore = score
                blurry.append(mutable)
            }
        }
        return blurry.sorted { ($0.blurScore ?? 0) < ($1.blurScore ?? 0) }
    }

    // MARK: - Thumbnails / data

    func requestThumbnail(for localId: String, targetSize: CGSize = CGSize(width: 240, height: 240)) async -> UIImage? {
        guard let asset = asset(for: localId) else { return nil }
        return await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.deliveryMode = .highQualityFormat
            opts.resizeMode = .fast
            opts.isNetworkAccessAllowed = true
            var finished = false
            PHImageManager.default().requestImage(
                for: asset,
                targetSize: targetSize,
                contentMode: .aspectFill,
                options: opts
            ) { image, info in
                let degraded = (info?[PHImageResultIsDegradedKey] as? Bool) ?? false
                guard !degraded, !finished else { return }
                finished = true
                cont.resume(returning: image)
            }
        }
    }

    /// 最近视频列表（压缩页候选回退）
    func fetchRecentVideos(limit: Int = 20) -> [MediaAssetItem] {
        let result = fetchAllAssets(mediaType: .video)
        var items: [MediaAssetItem] = []
        result.enumerateObjects { asset, idx, stop in
            items.append(self.makeItem(from: asset))
            if idx + 1 >= limit { stop.pointee = true }
        }
        return items
    }

    private func loadThumbnailBatch(limit: Int) async -> [(MediaAssetItem, UIImage)] {
        let result = fetchAllAssets(mediaType: .image)
        var assets: [PHAsset] = []
        var count = 0
        result.enumerateObjects { asset, _, stop in
            assets.append(asset)
            count += 1
            if count >= limit { stop.pointee = true }
        }
        var out: [(MediaAssetItem, UIImage)] = []
        for asset in assets {
            if let image = await requestThumbnail(for: asset.localIdentifier, targetSize: CGSize(width: 160, height: 160)) {
                out.append((makeItem(from: asset), image))
            }
        }
        return out
    }

    private func requestImageData(for asset: PHAsset) async -> Data? {
        await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.isNetworkAccessAllowed = true
            opts.deliveryMode = .highQualityFormat
            opts.isSynchronous = false
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: opts) { data, _, _, _ in
                cont.resume(returning: data)
            }
        }
    }

    // MARK: - Delete

    func deleteAssets(localIdentifiers: [String]) async throws -> Int {
        guard !localIdentifiers.isEmpty else { return 0 }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: localIdentifiers, options: nil)
        return try await withCheckedThrowingContinuation { cont in
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.deleteAssets(assets)
            }, completionHandler: { success, error in
                if let error {
                    cont.resume(throwing: PhotoLibraryError.deleteFailed(error.localizedDescription))
                } else if success {
                    cont.resume(returning: localIdentifiers.count)
                } else {
                    cont.resume(throwing: PhotoLibraryError.deleteFailed("删除未完成"))
                }
            })
        }
    }
}
