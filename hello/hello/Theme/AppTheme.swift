//
//  AppTheme.swift
//  hello
//
//  全 App 视觉主题：青绿存储向配色，避开紫/奶油陶土泛 AI 套式。
//

import SwiftUI

enum AppTheme {
    /// 主色：青绿，贴近「存储/清理」心智
    static let accent = Color(red: 0.08, green: 0.62, blue: 0.56)
    static let accentDeep = Color(red: 0.05, green: 0.42, blue: 0.40)
    static let warning = Color(red: 0.92, green: 0.55, blue: 0.18)
    static let danger = Color(red: 0.86, green: 0.28, blue: 0.28)
    static let ink = Color(red: 0.12, green: 0.16, blue: 0.18)
    static let mist = Color(red: 0.94, green: 0.96, blue: 0.96)
    static let ringTrack = Color(red: 0.86, green: 0.90, blue: 0.90)

    /// 首页氛围渐变背景
    static var homeBackground: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.90, green: 0.96, blue: 0.95),
                Color(red: 0.96, green: 0.97, blue: 0.98),
                Color(red: 0.93, green: 0.95, blue: 0.97)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var cardBackground: Color { Color.white.opacity(0.86) }
}

extension View {
    /// 统一页面背景
    func appScreenBackground() -> some View {
        background(AppTheme.homeBackground.ignoresSafeArea())
    }
}
