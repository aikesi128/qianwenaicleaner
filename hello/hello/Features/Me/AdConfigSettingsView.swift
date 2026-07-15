//
//  AdConfigSettingsView.swift
//  hello
//
//  设置 → 配置文件：开屏 / 热启动 / 插页步进 / 广告单元。
//

import SwiftUI

struct AdConfigSettingsView: View {
    @ObservedObject private var config = AdConfig.shared
    @ObservedObject private var stepGate = AdStepGate.shared
    @State private var openUnitDraft: String = ""
    @State private var interstitialUnitDraft: String = ""
    @FocusState private var focusedField: Field?

    private enum Field {
        case openUnit
        case interstitialUnit
    }

    var body: some View {
        Form {
            // —— 开屏 ——
            Section {
                stepperRow(
                    title: L10n.tr("ad.config.daily_cap"),
                    value: config.dailyCap,
                    decrease: { config.decreaseDailyCap() },
                    increase: { config.increaseDailyCap() },
                    canDecrease: config.dailyCap > AdConfig.minDailyCap,
                    canIncrease: config.dailyCap < AdConfig.maxDailyCap
                )

                HStack {
                    Text(L10n.tr("ad.config.today_shown"))
                    Spacer()
                    Text("\(config.todayShownCount) / \(config.dailyCap)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            } header: {
                Text(L10n.tr("ad.config.section.cap"))
            } footer: {
                Text(L10n.tr("ad.config.cap_footer"))
            }

            Section {
                Toggle(L10n.tr("ad.config.hot_start"), isOn: $config.showOnHotStart)
            } header: {
                Text(L10n.tr("ad.config.section.hot"))
            } footer: {
                Text(L10n.tr("ad.config.hot_footer"))
            }

            // —— 插页步进 ——
            Section {
                stepperRow(
                    title: L10n.tr("ad.config.interstitial_steps"),
                    value: config.interstitialStepInterval,
                    decrease: { config.decreaseInterstitialStepInterval() },
                    increase: { config.increaseInterstitialStepInterval() },
                    canDecrease: config.interstitialStepInterval > AdConfig.minInterstitialStepInterval,
                    canIncrease: config.interstitialStepInterval < AdConfig.maxInterstitialStepInterval
                )

                HStack {
                    Text(L10n.tr("ad.config.current_steps"))
                    Spacer()
                    Text("\(stepGate.stepCount)")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            } header: {
                Text(L10n.tr("ad.config.section.interstitial"))
            } footer: {
                Text(L10n.tr("ad.config.interstitial_footer"))
            }

            // —— 开屏单元 ——
            Section {
                TextField(L10n.tr("ad.config.unit_id"), text: $openUnitDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.footnote.monospaced())
                    .focused($focusedField, equals: .openUnit)

                Button(L10n.tr("ad.config.apply_unit")) {
                    config.appOpenUnitID = openUnitDraft
                    focusedField = nil
                }
                .disabled(openUnitDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button(L10n.tr("ad.config.reset_unit")) {
                    config.resetUnitIDToDefault()
                    openUnitDraft = config.appOpenUnitID
                }
            } header: {
                Text(L10n.tr("ad.config.section.unit"))
            } footer: {
                Text(L10n.tr("ad.config.unit_footer", AdConfig.defaultAppOpenUnitID))
            }

            // —— 插页单元 ——
            Section {
                TextField(L10n.tr("ad.config.interstitial_unit_id"), text: $interstitialUnitDraft)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.footnote.monospaced())
                    .focused($focusedField, equals: .interstitialUnit)

                Button(L10n.tr("ad.config.apply_interstitial_unit")) {
                    config.interstitialUnitID = interstitialUnitDraft
                    focusedField = nil
                    InterstitialAdManager.shared.preload()
                }
                .disabled(interstitialUnitDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                Button(L10n.tr("ad.config.reset_interstitial_unit")) {
                    config.resetInterstitialUnitIDToDefault()
                    interstitialUnitDraft = config.interstitialUnitID
                    InterstitialAdManager.shared.preload()
                }
            } header: {
                Text(L10n.tr("ad.config.section.interstitial_unit"))
            } footer: {
                Text(L10n.tr("ad.config.interstitial_unit_footer", AdConfig.defaultInterstitialUnitID))
            }
        }
        .navigationTitle(L10n.tr("ad.config.title"))
        .onAppear {
            openUnitDraft = config.appOpenUnitID
            interstitialUnitDraft = config.interstitialUnitID
        }
        .onChange(of: config.appOpenUnitID) { _, new in
            if focusedField != .openUnit { openUnitDraft = new }
        }
        .onChange(of: config.interstitialUnitID) { _, new in
            if focusedField != .interstitialUnit { interstitialUnitDraft = new }
        }
    }

    private func stepperRow(
        title: String,
        value: Int,
        decrease: @escaping () -> Void,
        increase: @escaping () -> Void,
        canDecrease: Bool,
        canIncrease: Bool
    ) -> some View {
        HStack {
            Text(title)
            Spacer()
            Button(action: decrease) {
                Image(systemName: "minus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(AppTheme.accent)
            }
            .buttonStyle(.plain)
            .disabled(!canDecrease)

            Text("\(value)")
                .font(.title3.monospacedDigit().weight(.semibold))
                .frame(minWidth: 36)

            Button(action: increase) {
                Image(systemName: "plus.circle.fill")
                    .font(.title2)
                    .foregroundStyle(AppTheme.accent)
            }
            .buttonStyle(.plain)
            .disabled(!canIncrease)
        }
    }
}
