//
//  MeViews.swift
//  hello
//
//  「我的」：保险箱、充电动画、权限、语言、Widget 说明、关于。
//

import SwiftUI

struct MeView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        NavigationStack {
            List {
                Section(L10n.tr("me.privacy")) {
                    GatedNavigationLink {
                        VaultGateView()
                    } label: {
                        Label(L10n.tr("me.vault"), systemImage: "lock.shield.fill")
                    }
                }

                Section(L10n.tr("me.personalize")) {
                    GatedNavigationLink {
                        ChargingAnimationView()
                    } label: {
                        Label(L10n.tr("me.charging"), systemImage: "battery.100.bolt")
                    }
                    GatedNavigationLink {
                        WidgetGuideView()
                    } label: {
                        Label(L10n.tr("me.widget"), systemImage: "rectangle.3.group")
                    }
                }

                Section(L10n.tr("me.system")) {
                    GatedNavigationLink {
                        AdConfigSettingsView()
                    } label: {
                        Label(L10n.tr("ad.config.title"), systemImage: "slider.horizontal.3")
                    }
                    GatedNavigationLink {
                        LanguageSettingsView()
                    } label: {
                        HStack {
                            Label(L10n.tr("me.language"), systemImage: "globe")
                            Spacer()
                            Text(app.language.language.nativeDisplayName)
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                        }
                    }
                    GatedNavigationLink {
                        PermissionsSettingsView()
                    } label: {
                        Label(L10n.tr("me.permissions"), systemImage: "checkmark.shield")
                    }
                    GatedNavigationLink {
                        AboutView()
                    } label: {
                        Label(L10n.tr("me.about"), systemImage: "info.circle")
                    }
                }
            }
            .navigationTitle(L10n.tr("tab.me"))
            .restoreTabBarOnAppear()
            .navigationDestination(isPresented: $app.openVault) {
                VaultGateView()
                    .gatedDismissBack()
            }
            .navigationDestination(isPresented: $app.openCharge) {
                ChargingAnimationView()
                    .gatedDismissBack()
            }
        }
    }
}

struct PermissionsSettingsView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        List {
            permissionRow(
                title: L10n.tr("me.photos"),
                granted: app.permissions.photosGranted,
                action: { Task { _ = await app.permissions.requestPhotos() } }
            )
            permissionRow(
                title: L10n.tr("me.contacts"),
                granted: app.permissions.contactsGranted,
                action: {
                    Task {
                        if await app.permissions.requestContacts() {
                            // 授权后若通讯录仍空，补种演示数据
                            _ = try? await ContactSeedService.shared.seedIfNeeded()
                        }
                    }
                }
            )
            permissionRow(
                title: L10n.tr("me.calendar"),
                granted: app.permissions.calendarGranted,
                action: { Task { _ = await app.permissions.requestCalendar() } }
            )
            HStack {
                Text(L10n.tr("me.biometry"))
                Spacer()
                Text(app.permissions.biometryAvailable ? L10n.tr("me.available") : L10n.tr("me.unavailable"))
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(L10n.tr("me.permissions"))
        .onAppear { app.permissions.refresh() }
    }

    private func permissionRow(title: String, granted: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(granted ? L10n.tr("me.granted") : L10n.tr("me.denied"))
                .foregroundStyle(granted ? AppTheme.accent : AppTheme.warning)
            if !granted {
                Button(L10n.tr("me.request"), action: action)
                    .font(.subheadline.weight(.semibold))
            }
        }
    }
}

struct WidgetGuideView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(L10n.tr("me.widget.title"))
                    .font(.title2.bold())
                Text(L10n.tr("me.widget.body"))
                    .foregroundStyle(.secondary)

                Group {
                    linkRow(L10n.tr("me.widget.scan"), AppDeepLink.scan.url)
                    linkRow(L10n.tr("me.widget.clean"), AppDeepLink.clean.url)
                    linkRow(L10n.tr("me.widget.vault"), AppDeepLink.vault.url)
                    linkRow(L10n.tr("me.widget.charge"), AppDeepLink.charge.url)
                }

                Text(L10n.tr("me.widget.hint"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        .navigationTitle(L10n.tr("me.widget"))
        .appScreenBackground()
    }

    private func linkRow(_ title: String, _ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(url.absoluteString)
                .font(.caption.monospaced())
                .foregroundStyle(AppTheme.accent)
                .textSelection(.enabled)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct AboutView: View {
    var body: some View {
        List {
            Section {
                LabeledContent(L10n.tr("me.about.app"), value: "Hello Cleaner")
                LabeledContent(L10n.tr("me.about.version"), value: "1.0")
                LabeledContent(L10n.tr("me.about.algo"), value: "MD5 / aHash / Laplacian")
            }
            Section(L10n.tr("me.about.boundary")) {
                Text(L10n.tr("me.about.boundary_text"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(L10n.tr("me.about"))
    }
}

struct ChargingAnimationView: View {
    @State private var pulse = false
    @State private var level: CGFloat = 0.35

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.05, green: 0.12, blue: 0.14),
                    Color(red: 0.08, green: 0.28, blue: 0.26)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 28) {
                Text("Charging")
                    .font(.system(size: 36, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                ZStack {
                    Capsule()
                        .stroke(.white.opacity(0.25), lineWidth: 4)
                        .frame(width: 140, height: 260)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [AppTheme.accent, Color.green.opacity(0.9)],
                                startPoint: .bottom,
                                endPoint: .top
                            )
                        )
                        .frame(width: 120, height: 240 * level)
                        .frame(width: 120, height: 240, alignment: .bottom)
                        .clipShape(Capsule())

                    Image(systemName: "bolt.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.white)
                        .scaleEffect(pulse ? 1.15 : 0.9)
                        .opacity(pulse ? 1 : 0.7)
                }
                .shadow(color: AppTheme.accent.opacity(0.5), radius: pulse ? 28 : 10)

                Text(L10n.tr("me.charging.hint"))
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                pulse = true
            }
            withAnimation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true)) {
                level = 0.85
            }
        }
    }
}
