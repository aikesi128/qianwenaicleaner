//
//  VaultService.swift
//  hello
//
//  隐私保险箱：PIN（哈希）+ Face ID，媒体落到沙盒并 AES-GCM 加密。
//  PIN / 生物识别仅作鉴权；对称密钥同源持久化，保证两种解锁方式可解密同一批文件。
//

import Foundation
import CryptoKit
import LocalAuthentication
import Security
import Combine

struct VaultItem: Identifiable, Hashable {
    let id: String
    let fileName: String
    let createdAt: Date
    let byteSize: Int64
    var isVideo: Bool { fileName.lowercased().hasSuffix(".mp4") }
}

@MainActor
final class VaultService: ObservableObject {
    static let shared = VaultService()

    @Published private(set) var isUnlocked = false
    @Published private(set) var hasPIN = false
    @Published private(set) var items: [VaultItem] = []

    private let pinKey = "vault.pin.sha256"
    private let biometryKey = "vault.biometry.enabled"
    private let keychainService = "com.2e3.test.hello.vault"
    private let keychainAccount = "aes-key"
    private var sessionKey: SymmetricKey?

    private var vaultDirectory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("SecretVault", isDirectory: true)
    }

    init() {
        hasPIN = UserDefaults.standard.string(forKey: pinKey) != nil
        try? FileManager.default.createDirectory(at: vaultDirectory, withIntermediateDirectories: true)
        refreshListing()
    }

    var biometryEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: biometryKey) }
        set { UserDefaults.standard.set(newValue, forKey: biometryKey) }
    }

    // MARK: - PIN

    func setupPIN(_ pin: String) throws {
        guard pin.count >= 4 else { throw VaultError.weakPIN }
        let hash = Self.hashPIN(pin)
        UserDefaults.standard.set(hash, forKey: pinKey)
        hasPIN = true
        let key = Self.deriveKey(from: pin)
        try KeychainBox.save(keyData: key.rawData, service: keychainService, account: keychainAccount)
        sessionKey = key
        isUnlocked = true
    }

    func unlockWithPIN(_ pin: String) -> Bool {
        guard let stored = UserDefaults.standard.string(forKey: pinKey) else { return false }
        guard Self.hashPIN(pin) == stored else { return false }
        // 优先读已持久化密钥；旧安装可从 PIN 重新派生并回写
        if let data = KeychainBox.load(service: keychainService, account: keychainAccount) {
            sessionKey = SymmetricKey(data: data)
        } else {
            let key = Self.deriveKey(from: pin)
            try? KeychainBox.save(keyData: key.rawData, service: keychainService, account: keychainAccount)
            sessionKey = key
        }
        isUnlocked = true
        refreshListing()
        return true
    }

    func unlockWithBiometrics() async -> Bool {
        guard biometryEnabled, hasPIN else { return false }
        let context = LAContext()
        context.localizedCancelTitle = "使用密码"
        do {
            let ok = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "解锁隐私保险箱"
            )
            guard ok else { return false }
            guard let data = KeychainBox.load(service: keychainService, account: keychainAccount) else {
                return false
            }
            sessionKey = SymmetricKey(data: data)
            isUnlocked = true
            refreshListing()
            return true
        } catch {
            return false
        }
    }

    func lock() {
        isUnlocked = false
        sessionKey = nil
    }

    // MARK: - Items

    func refreshListing() {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(
            at: vaultDirectory,
            includingPropertiesForKeys: [.fileSizeKey, .creationDateKey],
            options: [.skipsHiddenFiles]
        ) else {
            items = []
            return
        }
        items = files
            .filter { $0.pathExtension == "vault" }
            .compactMap { url -> VaultItem? in
                let values = try? url.resourceValues(forKeys: [.fileSizeKey, .creationDateKey])
                let metaName = url.deletingPathExtension().lastPathComponent
                return VaultItem(
                    id: url.lastPathComponent,
                    fileName: metaName,
                    createdAt: values?.creationDate ?? Date(),
                    byteSize: Int64(values?.fileSize ?? 0)
                )
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func importImageData(_ data: Data, suggestedName: String) throws {
        guard isUnlocked, let key = sessionKey else { throw VaultError.locked }
        let sealed = try AES.GCM.seal(data, using: key)
        guard let combined = sealed.combined else { throw VaultError.cryptoFailed }
        let name = "\(suggestedName.isEmpty ? UUID().uuidString : suggestedName).jpg.vault"
        let url = vaultDirectory.appendingPathComponent(name)
        try combined.write(to: url)
        refreshListing()
    }

    func decryptItem(_ item: VaultItem) throws -> Data {
        guard isUnlocked, let key = sessionKey else { throw VaultError.locked }
        let url = vaultDirectory.appendingPathComponent(item.id)
        let data = try Data(contentsOf: url)
        let box = try AES.GCM.SealedBox(combined: data)
        return try AES.GCM.open(box, using: key)
    }

    func deleteItem(_ item: VaultItem) throws {
        let url = vaultDirectory.appendingPathComponent(item.id)
        try FileManager.default.removeItem(at: url)
        refreshListing()
    }

    // MARK: - Crypto helpers

    private static func hashPIN(_ pin: String) -> String {
        let digest = SHA256.hash(data: Data(pin.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func deriveKey(from pin: String) -> SymmetricKey {
        let salt = Data("hello.vault.v1".utf8)
        let input = Data(pin.utf8) + salt
        let hash = SHA256.hash(data: input)
        return SymmetricKey(data: Data(hash))
    }
}

enum VaultError: LocalizedError {
    case weakPIN
    case locked
    case cryptoFailed

    var errorDescription: String? {
        switch self {
        case .weakPIN: return "PIN 至少 4 位"
        case .locked: return "保险箱未解锁"
        case .cryptoFailed: return "加密失败"
        }
    }
}

// MARK: - Keychain

enum KeychainBox {
    static func save(keyData: Data, service: String, account: String) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        var add = query
        add[kSecValueData as String] = keyData
        add[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw VaultError.cryptoFailed }
    }

    static func load(service: String, account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var out: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &out)
        guard status == errSecSuccess else { return nil }
        return out as? Data
    }
}

private extension SymmetricKey {
    var rawData: Data {
        withUnsafeBytes { Data($0) }
    }
}
