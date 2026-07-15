//
//  VaultViews.swift
//  hello
//
//  保险箱入口：设置 PIN / Face ID 解锁 / 加密相册浏览。
//

import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct VaultGateView: View {
    @EnvironmentObject private var app: AppState
    @ObservedObject private var vault = VaultService.shared

    @State private var pin = ""
    @State private var confirmPIN = ""
    @State private var errorText: String?

    var body: some View {
        Group {
            if vault.isUnlocked {
                VaultGalleryView()
            } else if !vault.hasPIN {
                setupForm
            } else {
                unlockForm
            }
        }
        .navigationTitle(L10n.tr("vault.title"))
        .alert(L10n.tr("vault.tip"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(L10n.tr("common.ok"), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private var setupForm: some View {
        Form {
            Section(L10n.tr("vault.create_pin")) {
                SecureField(L10n.tr("vault.enter_pin"), text: $pin)
                    .keyboardType(.numberPad)
                SecureField(L10n.tr("vault.confirm_pin"), text: $confirmPIN)
                    .keyboardType(.numberPad)
            }
            Section {
                Toggle(L10n.tr("vault.enable_faceid"), isOn: Binding(
                    get: { vault.biometryEnabled },
                    set: { vault.biometryEnabled = $0 }
                ))
                Button(L10n.tr("vault.create")) {
                    guard pin == confirmPIN else {
                        errorText = L10n.tr("vault.pin_mismatch")
                        return
                    }
                    do {
                        try vault.setupPIN(pin)
                    } catch {
                        errorText = error.localizedDescription
                    }
                }
            }
        }
    }

    private var unlockForm: some View {
        VStack(spacing: 20) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 56))
                .foregroundStyle(AppTheme.accent)
                .padding(.top, 40)

            SecureField(L10n.tr("vault.enter_pin"), text: $pin)
                .keyboardType(.numberPad)
                .textFieldStyle(.roundedBorder)
                .padding(.horizontal, 40)

            Button(L10n.tr("vault.unlock")) {
                if !vault.unlockWithPIN(pin) {
                    errorText = L10n.tr("vault.pin_wrong")
                }
                pin = ""
            }
            .buttonStyle(.borderedProminent)
            .tint(AppTheme.accent)

            if vault.biometryEnabled && app.permissions.biometryAvailable {
                Button(L10n.tr("vault.use_faceid")) {
                    Task {
                        let ok = await vault.unlockWithBiometrics()
                        if !ok { errorText = L10n.tr("vault.bio_fail") }
                    }
                }
            }

            Spacer()
        }
        .appScreenBackground()
    }
}

struct VaultGalleryView: View {
    @ObservedObject private var vault = VaultService.shared
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var preview: VaultPreview?
    @State private var errorText: String?

    private let columns = [GridItem(.adaptive(minimum: 100), spacing: 8)]

    var body: some View {
        ScrollView {
            if vault.items.isEmpty {
                EmptyHint(text: L10n.tr("vault.empty"))
                    .padding(.top, 40)
            } else {
                LazyVGrid(columns: columns, spacing: 8) {
                    ForEach(vault.items) { item in
                        Button {
                            openPreview(item)
                        } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(AppTheme.mist)
                                VStack {
                                    Image(systemName: "lock.doc")
                                    Text(ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file))
                                        .font(.caption2)
                                }
                                .foregroundStyle(.secondary)
                            }
                            .aspectRatio(1, contentMode: .fit)
                        }
                        .contextMenu {
                            Button("删除", role: .destructive) {
                                try? vault.deleteItem(item)
                            }
                        }
                    }
                }
                .padding()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images) {
                    Image(systemName: "plus")
                }
            }
            ToolbarItem(placement: .topBarLeading) {
                Button(L10n.tr("vault.lock")) { vault.lock() }
            }
        }
        .onChange(of: pickerItems) { _, items in
            Task { await importItems(items) }
        }
        .sheet(item: $preview) { wrap in
            Image(uiImage: wrap.image)
                .resizable()
                .scaledToFit()
                .padding()
        }
        .alert(L10n.tr("common.error"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(L10n.tr("common.ok"), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func importItems(_ items: [PhotosPickerItem]) async {
        for item in items {
            do {
                if let transfer = try await item.loadTransferable(type: VaultImageTransfer.self) {
                    try vault.importImageData(transfer.data, suggestedName: UUID().uuidString)
                }
            } catch {
                errorText = error.localizedDescription
            }
        }
        pickerItems = []
    }

    private func openPreview(_ item: VaultItem) {
        do {
            let data = try vault.decryptItem(item)
            if let image = UIImage(data: data) {
                preview = VaultPreview(image: image)
            }
        } catch {
            errorText = error.localizedDescription
        }
    }
}

private struct VaultPreview: Identifiable {
    let id = UUID()
    let image: UIImage
}

/// PhotosPicker 导入用的轻量 Transferable 包装
struct VaultImageTransfer: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(importedContentType: .image) { data in
            VaultImageTransfer(data: data)
        }
        DataRepresentation(importedContentType: .jpeg) { data in
            VaultImageTransfer(data: data)
        }
        DataRepresentation(importedContentType: .png) { data in
            VaultImageTransfer(data: data)
        }
    }
}
