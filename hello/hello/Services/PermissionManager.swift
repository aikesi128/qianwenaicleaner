//
//  PermissionManager.swift
//  hello
//
//  统一请求/查询相册、通讯录、日历、Face ID 权限状态。
//

import Foundation
import Photos
import Contacts
import EventKit
import LocalAuthentication
import Combine

@MainActor
final class PermissionManager: ObservableObject {
    @Published var photoStatus: PHAuthorizationStatus = .notDetermined
    @Published var contactStatus: CNAuthorizationStatus = .notDetermined
    @Published var calendarStatus: EKAuthorizationStatus = .notDetermined
    @Published var biometryAvailable = false

    private let eventStore = EKEventStore()

    init() {
        refresh()
    }

    func refresh() {
        photoStatus = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        contactStatus = CNContactStore.authorizationStatus(for: .contacts)
        if #available(iOS 17.0, *) {
            calendarStatus = EKEventStore.authorizationStatus(for: .event)
        } else {
            calendarStatus = EKEventStore.authorizationStatus(for: .event)
        }
        let context = LAContext()
        var error: NSError?
        biometryAvailable = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error)
    }

    @discardableResult
    func requestPhotos() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
        photoStatus = status
        return status == .authorized || status == .limited
    }

    @discardableResult
    func requestContacts() async -> Bool {
        let store = CNContactStore()
        do {
            let granted = try await store.requestAccess(for: .contacts)
            contactStatus = CNContactStore.authorizationStatus(for: .contacts)
            return granted
        } catch {
            contactStatus = CNContactStore.authorizationStatus(for: .contacts)
            return false
        }
    }

    @discardableResult
    func requestCalendar() async -> Bool {
        do {
            let granted: Bool
            if #available(iOS 17.0, *) {
                granted = try await eventStore.requestFullAccessToEvents()
            } else {
                granted = try await eventStore.requestAccess(to: .event)
            }
            calendarStatus = EKEventStore.authorizationStatus(for: .event)
            return granted
        } catch {
            calendarStatus = EKEventStore.authorizationStatus(for: .event)
            return false
        }
    }

    var photosGranted: Bool {
        photoStatus == .authorized || photoStatus == .limited
    }

    var contactsGranted: Bool {
        contactStatus == .authorized
    }

    var calendarGranted: Bool {
        if #available(iOS 17.0, *) {
            return calendarStatus == .fullAccess || calendarStatus == .writeOnly
        }
        return calendarStatus == .authorized
    }

    /// 已授权则直接返回 true，否则弹出系统授权（避免 `a || await b` 语法限制）
    func ensurePhotos() async -> Bool {
        if photosGranted { return true }
        return await requestPhotos()
    }

    func ensureContacts() async -> Bool {
        if contactsGranted { return true }
        return await requestContacts()
    }

    func ensureCalendar() async -> Bool {
        if calendarGranted { return true }
        return await requestCalendar()
    }
}
