//
//  ContactSeedService.swift
//  hello
//
//  首次启动若通讯录为空，写入演示联系人（含重复组、无效项），保证「整理」可演示。
//  组织字段标记为 HelloCleaner Demo，便于识别。
//

import Foundation
import Contacts

actor ContactSeedService {
    static let shared = ContactSeedService()

    /// 演示数据组织名，便于日后识别/清理
    static let demoOrganization = "HelloCleaner Demo"

    private let store = CNContactStore()
    private let seededFlagKey = "contacts.demo.seeded.v1"

    private let keys: [CNKeyDescriptor] = [
        CNContactIdentifierKey as CNKeyDescriptor,
        CNContactGivenNameKey as CNKeyDescriptor,
        CNContactFamilyNameKey as CNKeyDescriptor,
        CNContactOrganizationNameKey as CNKeyDescriptor,
        CNContactPhoneNumbersKey as CNKeyDescriptor,
        CNContactEmailAddressesKey as CNKeyDescriptor
    ]

    /// 通讯录是否为空（无任何联系人）
    func isEmpty() throws -> Bool {
        let request = CNContactFetchRequest(keysToFetch: [CNContactIdentifierKey as CNKeyDescriptor])
        var count = 0
        try store.enumerateContacts(with: request) { _, stop in
            count += 1
            stop.pointee = true
        }
        return count == 0
    }

    /// 仅在「从未种过 + 当前为空」时写入，避免重复污染通讯录
    @discardableResult
    func seedIfNeeded() throws -> Int {
        if UserDefaults.standard.bool(forKey: seededFlagKey) {
            // 已种过仍为空（用户删光了）时可再种一次
            if try !isEmpty() { return 0 }
        }
        guard try isEmpty() else {
            UserDefaults.standard.set(true, forKey: seededFlagKey)
            return 0
        }

        let save = CNSaveRequest()
        var created = 0

        // —— 重复组 1：同一手机号，两条记录（可合并）——
        save.add(makeContact(
            given: "Amy", family: "Chen",
            phones: ["13800138001"], emails: ["amy.chen@example.com"]
        ), toContainerWithIdentifier: nil)
        created += 1
        save.add(makeContact(
            given: "Amy", family: "Chen",
            phones: ["13800138001"], emails: ["amy.c@demo.com"]
        ), toContainerWithIdentifier: nil)
        created += 1

        // —— 重复组 2：同名不同写法 / 同号 ——
        save.add(makeContact(
            given: "Bob", family: "Wang",
            phones: ["13900139002"], emails: ["bob@example.com"]
        ), toContainerWithIdentifier: nil)
        created += 1
        save.add(makeContact(
            given: "Bob", family: "Wang",
            phones: ["13900139002"], emails: []
        ), toContainerWithIdentifier: nil)
        created += 1

        // —— 重复组 3：公司维度 ——
        save.add(makeContact(
            given: "Cathy", family: "Liu",
            phones: ["13700137003"], emails: ["cathy@work.com"]
        ), toContainerWithIdentifier: nil)
        created += 1
        save.add(makeContact(
            given: "Cathy", family: "Liu",
            phones: ["13700137003"], emails: ["cathy.liu@mail.com"]
        ), toContainerWithIdentifier: nil)
        created += 1

        // —— 无效 / 不完整：无号码无邮箱 ——
        save.add(makeContact(given: "Incomplete", family: "One", phones: [], emails: []), toContainerWithIdentifier: nil)
        created += 1
        save.add(makeContact(given: "", family: "", org: "Empty Shell Co", phones: [], emails: []), toContainerWithIdentifier: nil)
        created += 1
        save.add(makeContact(given: "Draft", family: "Contact", phones: [], emails: []), toContainerWithIdentifier: nil)
        created += 1

        // —— 正常可保留联系人 ——
        save.add(makeContact(
            given: "David", family: "Zhang",
            phones: ["13600136004"], emails: ["david.zhang@example.com"]
        ), toContainerWithIdentifier: nil)
        created += 1
        save.add(makeContact(
            given: "Emily", family: "Sun",
            phones: ["13500135005"], emails: ["emily.sun@example.com"]
        ), toContainerWithIdentifier: nil)
        created += 1
        save.add(makeContact(
            given: "Frank", family: "Zhao",
            phones: ["13400134006", "01088886666"], emails: ["frank@example.com"]
        ), toContainerWithIdentifier: nil)
        created += 1

        try store.execute(save)
        UserDefaults.standard.set(true, forKey: seededFlagKey)
        return created
    }

    private func makeContact(
        given: String,
        family: String,
        org: String = ContactSeedService.demoOrganization,
        phones: [String],
        emails: [String]
    ) -> CNMutableContact {
        let c = CNMutableContact()
        c.givenName = given
        c.familyName = family
        c.organizationName = org
        c.phoneNumbers = phones.map {
            CNLabeledValue(label: CNLabelPhoneNumberMobile, value: CNPhoneNumber(stringValue: $0))
        }
        c.emailAddresses = emails.map {
            CNLabeledValue(label: CNLabelHome, value: $0 as NSString)
        }
        return c
    }
}
