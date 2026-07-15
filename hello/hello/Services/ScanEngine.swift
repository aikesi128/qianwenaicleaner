//
//  ScanEngine.swift
//  hello
//
//  一键扫描编排：相册分析 +（可选）联系人/日历计数，更新 ScanSnapshot。
//

import Foundation
import Combine

@MainActor
final class ScanEngine: ObservableObject {
    @Published var snapshot = ScanSnapshot()
    @Published var isScanning = false
    @Published var progress: Double = 0
    @Published var stageText: String = ""
    @Published var lastError: String?
    @Published var lastCleanedBytes: Int64 = 0

    private let photos = PhotoLibraryService.shared
    private let contacts = ContactCleanService.shared
    private let calendar = CalendarCleanService.shared
    private var pipelineRunning = false

    private var L: LanguageManager { LanguageManager.shared }

    init() {
        stageText = L.tr("scan.standby")
    }

    func prepareForScan() {
        guard !isScanning else { return }
        isScanning = true
        lastError = nil
        progress = 0.02
        stageText = L.tr("scan.requesting")
    }

    func failScan(message: String) {
        lastError = message
        isScanning = false
        pipelineRunning = false
        stageText = L.tr("scan.failed")
        progress = 0
    }

    func runFullScan(includeContacts: Bool, includeCalendar: Bool) async {
        guard !pipelineRunning else { return }
        pipelineRunning = true
        if !isScanning {
            prepareForScan()
        }
        lastError = nil
        defer {
            pipelineRunning = false
            isScanning = false
            progress = 1
        }

        var next = ScanSnapshot()
        next.scannedAt = Date()

        do {
            stageText = L.tr("scan.screenshots")
            progress = 0.1
            next.screenshots = await photos.scanScreenshots()

            stageText = L.tr("scan.large_videos")
            progress = 0.25
            next.largeVideos = await photos.scanLargeVideos()

            stageText = L.tr("scan.duplicates")
            progress = 0.4
            next.duplicateGroups = await photos.scanExactDuplicates()

            stageText = L.tr("scan.similar")
            progress = 0.6
            next.similarGroups = await photos.scanSimilar()

            stageText = L.tr("scan.blurry")
            progress = 0.75
            next.blurry = await photos.scanBlurry()

            if includeContacts {
                stageText = L.tr("scan.contacts")
                progress = 0.88
                let report = try await contacts.analyze()
                next.contactsDuplicateCount = report.duplicateGroups.reduce(0) { $0 + max($1.members.count - 1, 0) }
                next.contactsIncompleteCount = report.incomplete.count
            }

            if includeCalendar {
                stageText = L.tr("scan.calendar")
                progress = 0.95
                let events = try await calendar.fetchExpiredEvents()
                next.expiredEventCount = events.count
            }

            snapshot = next
            let count = next.totalSuggestedItemCount
            let bytes = next.photoReclaimableBytes
            if count == 0 {
                stageText = L.tr("scan.done_empty")
            } else {
                stageText = L.tr(
                    "scan.done_items",
                    "\(count)" as CVarArg,
                    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) as CVarArg
                )
            }
        } catch {
            lastError = error.localizedDescription
            stageText = L.tr("scan.interrupted")
            snapshot = next
        }
    }

    func recordCleanup(bytes: Int64) {
        lastCleanedBytes = bytes
    }

    /// 语言切换后刷新当前阶段文案（避免仍显示旧语言）
    func reloadLocalizedStageIfIdle() {
        guard !isScanning else { return }
        if snapshot.scannedAt == nil {
            stageText = L.tr("scan.standby")
        } else {
            let count = snapshot.totalSuggestedItemCount
            let bytes = snapshot.photoReclaimableBytes
            stageText = count == 0
                ? L.tr("scan.done_empty")
                : L.tr(
                    "scan.done_items",
                    "\(count)" as CVarArg,
                    ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file) as CVarArg
                )
        }
    }
}
