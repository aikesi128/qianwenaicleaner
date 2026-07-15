//
//  AdConfig.swift
//  hello
//
//  广告配置文件：开屏上限 / 热启动 / 单元 ID / 插页步进间隔。
//  设置页可改；展示广告前必须遵守本配置。
//

import Foundation
import Combine

@MainActor
final class AdConfig: ObservableObject {
    static let shared = AdConfig()

    /// Google 测试开屏单元
    static let defaultAppOpenUnitID = "ca-app-pub-3940256099942544/5575463023"
    /// Google 测试插页单元
    static let defaultInterstitialUnitID = "ca-app-pub-3940256099942544/4411468910"

    static let defaultDailyCap = 2
    static let minDailyCap = 1
    static let maxDailyCap = 1000

    /// 插页步进间隔默认 4（push/pop 各计 1 步）
    static let defaultInterstitialStepInterval = 4
    static let minInterstitialStepInterval = 1
    static let maxInterstitialStepInterval = 100

    private enum Keys {
        static let dailyCap = "ad.config.open.dailyCap"
        static let hotStart = "ad.config.open.hotStart"
        static let unitID = "ad.config.open.unitID"
        static let shownCount = "ad.stats.open.shownCount"
        static let shownDay = "ad.stats.open.shownDay"
        static let interstitialSteps = "ad.config.interstitial.stepInterval"
        static let interstitialUnitID = "ad.config.interstitial.unitID"
    }

    /// 每日开屏展示上限，默认 2，取值 1...1000
    @Published var dailyCap: Int {
        didSet {
            let clamped = Self.clamp(dailyCap, min: Self.minDailyCap, max: Self.maxDailyCap)
            if clamped != dailyCap {
                dailyCap = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.dailyCap)
        }
    }

    /// 是否在热启动展示启动页/开屏广告
    @Published var showOnHotStart: Bool {
        didSet { UserDefaults.standard.set(showOnHotStart, forKey: Keys.hotStart) }
    }

    /// 开屏广告单元 ID
    @Published var appOpenUnitID: String {
        didSet {
            let trimmed = appOpenUnitID.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed != appOpenUnitID {
                appOpenUnitID = trimmed.isEmpty ? Self.defaultAppOpenUnitID : trimmed
                return
            }
            UserDefaults.standard.set(trimmed, forKey: Keys.unitID)
        }
    }

    /// 每 N 次 push/pop 展示 1 次插页，默认 4
    @Published var interstitialStepInterval: Int {
        didSet {
            let clamped = Self.clamp(
                interstitialStepInterval,
                min: Self.minInterstitialStepInterval,
                max: Self.maxInterstitialStepInterval
            )
            if clamped != interstitialStepInterval {
                interstitialStepInterval = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: Keys.interstitialSteps)
        }
    }

    /// 插页广告单元 ID（默认 Google 测试 ID）
    @Published var interstitialUnitID: String {
        didSet {
            let trimmed = interstitialUnitID.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed != interstitialUnitID {
                interstitialUnitID = trimmed.isEmpty ? Self.defaultInterstitialUnitID : trimmed
                return
            }
            UserDefaults.standard.set(trimmed, forKey: Keys.interstitialUnitID)
        }
    }

    private init() {
        let defaults = UserDefaults.standard
        let storedCap = defaults.object(forKey: Keys.dailyCap) as? Int
        dailyCap = Self.clamp(storedCap ?? Self.defaultDailyCap, min: Self.minDailyCap, max: Self.maxDailyCap)

        if defaults.object(forKey: Keys.hotStart) == nil {
            showOnHotStart = true
        } else {
            showOnHotStart = defaults.bool(forKey: Keys.hotStart)
        }

        let unit = defaults.string(forKey: Keys.unitID)?.trimmingCharacters(in: .whitespacesAndNewlines)
        appOpenUnitID = (unit?.isEmpty == false) ? unit! : Self.defaultAppOpenUnitID

        let steps = defaults.object(forKey: Keys.interstitialSteps) as? Int
        interstitialStepInterval = Self.clamp(
            steps ?? Self.defaultInterstitialStepInterval,
            min: Self.minInterstitialStepInterval,
            max: Self.maxInterstitialStepInterval
        )

        let interUnit = defaults.string(forKey: Keys.interstitialUnitID)?.trimmingCharacters(in: .whitespacesAndNewlines)
        interstitialUnitID = (interUnit?.isEmpty == false) ? interUnit! : Self.defaultInterstitialUnitID

        rollDayIfNeeded()
    }

    // MARK: - 每日开屏上限

    var todayShownCount: Int {
        rollDayIfNeeded()
        return UserDefaults.standard.integer(forKey: Keys.shownCount)
    }

    var canShowOpenAdToday: Bool {
        todayShownCount < dailyCap
    }

    func recordOpenAdShown() {
        rollDayIfNeeded()
        let next = UserDefaults.standard.integer(forKey: Keys.shownCount) + 1
        UserDefaults.standard.set(next, forKey: Keys.shownCount)
        objectWillChange.send()
    }

    func increaseDailyCap() {
        dailyCap = Self.clamp(dailyCap + 1, min: Self.minDailyCap, max: Self.maxDailyCap)
    }

    func decreaseDailyCap() {
        dailyCap = Self.clamp(dailyCap - 1, min: Self.minDailyCap, max: Self.maxDailyCap)
    }

    func increaseInterstitialStepInterval() {
        interstitialStepInterval = Self.clamp(
            interstitialStepInterval + 1,
            min: Self.minInterstitialStepInterval,
            max: Self.maxInterstitialStepInterval
        )
    }

    func decreaseInterstitialStepInterval() {
        interstitialStepInterval = Self.clamp(
            interstitialStepInterval - 1,
            min: Self.minInterstitialStepInterval,
            max: Self.maxInterstitialStepInterval
        )
    }

    func resetUnitIDToDefault() {
        appOpenUnitID = Self.defaultAppOpenUnitID
    }

    func resetInterstitialUnitIDToDefault() {
        interstitialUnitID = Self.defaultInterstitialUnitID
    }

    // MARK: - Helpers

    private static func clamp(_ value: Int, min: Int, max: Int) -> Int {
        Swift.min(Swift.max(value, min), max)
    }

    private func rollDayIfNeeded() {
        let today = Self.dayString(Date())
        let stored = UserDefaults.standard.string(forKey: Keys.shownDay)
        if stored != today {
            UserDefaults.standard.set(today, forKey: Keys.shownDay)
            UserDefaults.standard.set(0, forKey: Keys.shownCount)
        }
    }

    private static func dayString(_ date: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
}
