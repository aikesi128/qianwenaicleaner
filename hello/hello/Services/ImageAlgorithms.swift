//
//  ImageAlgorithms.swift
//  hello
//
//  本地轻量算法：MD5 精确指纹、aHash 相似、拉普拉斯模糊评分。
//  不上 Core ML / 云端，符合可行方案约束。
//

import Foundation
import UIKit
import CryptoKit
import CoreGraphics

enum ImageAlgorithms {

    // MARK: - MD5（精确重复）

    /// 对 JPEG/二进制数据做 MD5，用于精确重复检测
    static func md5Hex(of data: Data) -> String {
        let digest = Insecure.MD5.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - aHash（相似图）

    /// 8×8 平均哈希：缩略图灰度后与均值比较生成 64bit
    static func averageHash(from image: UIImage) -> UInt64? {
        guard let cg = resizedGray(image, size: 8) else { return nil }
        let w = 8
        let h = 8
        guard let data = cg.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return nil }

        var pixels = [UInt8](repeating: 0, count: w * h)
        let bytesPerPixel = max(cg.bitsPerPixel / 8, 1)
        let bytesPerRow = cg.bytesPerRow
        for y in 0..<h {
            for x in 0..<w {
                let offset = y * bytesPerRow + x * bytesPerPixel
                pixels[y * w + x] = ptr[offset]
            }
        }
        let avg = pixels.map { Int($0) }.reduce(0, +) / pixels.count
        var hash: UInt64 = 0
        for (i, p) in pixels.enumerated() where Int(p) >= avg {
            hash |= (1 as UInt64) << i
        }
        return hash
    }

    /// 汉明距离：位数差异越小越相似
    static func hammingDistance(_ a: UInt64, _ b: UInt64) -> Int {
        (a ^ b).nonzeroBitCount
    }

    // MARK: - 拉普拉斯方差（模糊）

    /// 分数越低越模糊；常见阈值约 50~120，首版取 80
    static func laplacianVariance(of image: UIImage) -> Double? {
        guard let gray = resizedGray(image, size: 64) else { return nil }
        let w = gray.width
        let h = gray.height
        guard let data = gray.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else { return nil }
        let bpp = max(gray.bitsPerPixel / 8, 1)
        let bpr = gray.bytesPerRow

        func pixel(_ x: Int, _ y: Int) -> Double {
            Double(ptr[y * bpr + x * bpp])
        }

        var values: [Double] = []
        values.reserveCapacity((w - 2) * (h - 2))
        // 拉普拉斯核: 中心 4，上下左右 -1
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let v = -pixel(x - 1, y) - pixel(x + 1, y)
                    - pixel(x, y - 1) - pixel(x, y + 1)
                    + 4 * pixel(x, y)
                values.append(v)
            }
        }
        guard !values.isEmpty else { return nil }
        let mean = values.reduce(0, +) / Double(values.count)
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)
        return variance
    }

    // MARK: - Helpers

    /// 输出指定边长的灰度位图，供 aHash / 拉普拉斯复用
    private static func resizedGray(_ image: UIImage, size: Int) -> CGImage? {
        let width = size
        let height = size
        let colorSpace = CGColorSpaceCreateDeviceGray()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }
        context.interpolationQuality = .low
        UIGraphicsPushContext(context)
        image.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
        UIGraphicsPopContext()
        return context.makeImage()
    }
}
