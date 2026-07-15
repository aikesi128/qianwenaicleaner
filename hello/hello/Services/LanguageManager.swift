//
//  LanguageManager.swift
//  hello
//
//  App 内 8 语切换：不依赖重启进程；通过刷新根视图 + 自建文案表生效。
//

import Foundation
import Combine
import SwiftUI

/// 主流 8 种语言（与产品需求对齐）
enum AppLanguage: String, CaseIterable, Identifiable, Hashable {
    case english = "en"
    case chineseSimplified = "zh-Hans"
    case chineseTraditional = "zh-Hant"
    case japanese = "ja"
    case korean = "ko"
    case spanish = "es"
    case french = "fr"
    case german = "de"

    var id: String { rawValue }

    /// 语言列表里展示用的本地名称（各自母语，不随当前 UI 语言变）
    var nativeDisplayName: String {
        switch self {
        case .english: return "English"
        case .chineseSimplified: return "简体中文"
        case .chineseTraditional: return "繁體中文"
        case .japanese: return "日本語"
        case .korean: return "한국어"
        case .spanish: return "Español"
        case .french: return "Français"
        case .german: return "Deutsch"
        }
    }

    var locale: Locale { Locale(identifier: rawValue) }

    /// 按系统首选语言匹配；无匹配则英文
    static func matchedSystem() -> AppLanguage {
        for code in Locale.preferredLanguages {
            let lower = code.lowercased()
            if lower.hasPrefix("zh-hans") || lower.hasPrefix("zh-cn") { return .chineseSimplified }
            if lower.hasPrefix("zh-hant") || lower.hasPrefix("zh-tw") || lower.hasPrefix("zh-hk") {
                return .chineseTraditional
            }
            if lower.hasPrefix("ja") { return .japanese }
            if lower.hasPrefix("ko") { return .korean }
            if lower.hasPrefix("es") { return .spanish }
            if lower.hasPrefix("fr") { return .french }
            if lower.hasPrefix("de") { return .german }
            if lower.hasPrefix("en") { return .english }
        }
        return .english
    }
}

@MainActor
final class LanguageManager: ObservableObject {
    static let shared = LanguageManager()

    private let storageKey = "app.language.code"

    @Published private(set) var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: storageKey) }
    }

    /// 切换时递增，根视图 `.id` 绑定它以强制重建
    @Published private(set) var layoutEpoch: UInt64 = 0

    init() {
        if let raw = UserDefaults.standard.string(forKey: storageKey),
           let saved = AppLanguage(rawValue: raw) {
            language = saved
        } else {
            language = AppLanguage.matchedSystem()
        }
    }

    func setLanguage(_ newValue: AppLanguage) {
        guard newValue != language else { return }
        language = newValue
        layoutEpoch &+= 1
    }

    func tr(_ key: String) -> String {
        L10nTable.string(key, language: language)
    }

    /// 带插值的简易格式（占位符 `%@` / `%d`）
    func tr(_ key: String, _ args: CVarArg...) -> String {
        let format = tr(key)
        return String(format: format, locale: language.locale, arguments: args)
    }
}

/// 便捷入口，视图中写 `L10n.tr("tab.home")`
enum L10n {
    @MainActor
    static func tr(_ key: String) -> String {
        LanguageManager.shared.tr(key)
    }

    @MainActor
    static func tr(_ key: String, _ args: CVarArg...) -> String {
        let format = LanguageManager.shared.tr(key)
        return String(format: format, locale: LanguageManager.shared.language.locale, arguments: args)
    }
}
