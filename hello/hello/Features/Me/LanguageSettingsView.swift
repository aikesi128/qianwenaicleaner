//
//  LanguageSettingsView.swift
//  hello
//
//  「我的」内切换主流 8 种显示语言。
//

import SwiftUI

struct LanguageSettingsView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var language = LanguageManager.shared

    var body: some View {
        List {
            Section {
                ForEach(AppLanguage.allCases) { lang in
                    Button {
                        language.setLanguage(lang)
                    } label: {
                        HStack {
                            Text(lang.nativeDisplayName)
                                .foregroundStyle(AppTheme.ink)
                            Spacer()
                            if language.language == lang {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(AppTheme.accent)
                            }
                        }
                    }
                }
            } header: {
                Text(L10n.tr("lang.section"))
            } footer: {
                Text(L10n.tr("lang.footer"))
            }
        }
        .navigationTitle(L10n.tr("lang.title"))
    }
}
