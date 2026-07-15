//
//  ContactCleanService.swift
//  hello
//
//  联系人查重 / 无效联系人识别 / 删除与合并。
//

import Foundation
import Contacts

struct ContactRecord: Identifiable, Hashable {
    let id: String
    let fullName: String
    let phones: [String]
    let emails: [String]
    let isIncomplete: Bool
}

struct ContactDuplicateGroup: Identifiable, Hashable {
    let id: String
    var members: [ContactRecord]
}

struct ContactAnalysisReport {
    var duplicateGroups: [ContactDuplicateGroup]
    var incomplete: [ContactRecord]
}

actor ContactCleanService {
    static let shared = ContactCleanService()
    private let store = CNContactStore()

    private let keys: [CNKeyDescriptor] = [
        CNContactIdentifierKey as CNKeyDescriptor,
        CNContactGivenNameKey as CNKeyDescriptor,
        CNContactFamilyNameKey as CNKeyDescriptor,
        CNContactOrganizationNameKey as CNKeyDescriptor,
        CNContactPhoneNumbersKey as CNKeyDescriptor,
        CNContactEmailAddressesKey as CNKeyDescriptor
    ]

    func analyze() throws -> ContactAnalysisReport {
        let request = CNContactFetchRequest(keysToFetch: keys)
        var records: [ContactRecord] = []
        try store.enumerateContacts(with: request) { contact, _ in
            records.append(self.map(contact))
        }

        // 按规范化手机号分桶，再对空手机号用「姓名+邮箱」兜底
        var phoneBuckets: [String: [ContactRecord]] = [:]
        for r in records {
            if let phone = r.phones.first {
                phoneBuckets[phone, default: []].append(r)
            }
        }
        var groups: [ContactDuplicateGroup] = []
        var seen = Set<String>()
        for (_, members) in phoneBuckets where members.count > 1 {
            let ids = members.map(\.id).sorted().joined(separator: "|")
            if seen.insert(ids).inserted {
                groups.append(ContactDuplicateGroup(id: ids, members: members))
            }
        }

        // 姓名完全相同也视为疑似重复
        var nameBuckets: [String: [ContactRecord]] = [:]
        for r in records where !r.fullName.isEmpty {
            nameBuckets[r.fullName.lowercased(), default: []].append(r)
        }
        for (name, members) in nameBuckets where members.count > 1 {
            let uniqueIds = Set(members.map(\.id))
            // 已因手机号成组则跳过
            if groups.contains(where: { Set($0.members.map(\.id)) == uniqueIds }) { continue }
            groups.append(ContactDuplicateGroup(id: "name-\(name)", members: members))
        }

        let incomplete = records.filter(\.isIncomplete)
        return ContactAnalysisReport(duplicateGroups: groups, incomplete: incomplete)
    }

    func deleteContacts(identifiers: [String]) throws {
        let predicate = CNContact.predicateForContacts(withIdentifiers: identifiers)
        let contacts = try store.unifiedContacts(matching: predicate, keysToFetch: keys)
        let save = CNSaveRequest()
        for c in contacts {
            if let mutable = c.mutableCopy() as? CNMutableContact {
                save.delete(mutable)
            }
        }
        try store.execute(save)
    }

    /// 简易合并：保留第一个，汇总其余手机/邮箱后删除其它
    func mergeGroup(_ group: ContactDuplicateGroup) throws {
        guard let keeperId = group.members.first?.id else { return }
        let predicate = CNContact.predicateForContacts(withIdentifiers: group.members.map(\.id))
        let contacts = try store.unifiedContacts(matching: predicate, keysToFetch: keys)
        guard let primary = contacts.first(where: { $0.identifier == keeperId })?.mutableCopy() as? CNMutableContact
                ?? (contacts.first?.mutableCopy() as? CNMutableContact) else { return }

        var existingPhones = Set(primary.phoneNumbers.map { $0.value.stringValue })
        var existingEmails = Set(primary.emailAddresses.map { $0.value as String })
        for c in contacts where c.identifier != primary.identifier {
            for phone in c.phoneNumbers where !existingPhones.contains(phone.value.stringValue) {
                primary.phoneNumbers.append(phone)
                existingPhones.insert(phone.value.stringValue)
            }
            for email in c.emailAddresses {
                let value = email.value as String
                if !existingEmails.contains(value) {
                    primary.emailAddresses.append(email)
                    existingEmails.insert(value)
                }
            }
        }

        let save = CNSaveRequest()
        save.update(primary)
        for c in contacts where c.identifier != primary.identifier {
            if let mutable = c.mutableCopy() as? CNMutableContact {
                save.delete(mutable)
            }
        }
        try store.execute(save)
    }

    private func map(_ contact: CNContact) -> ContactRecord {
        let name = [contact.familyName, contact.givenName]
            .filter { !$0.isEmpty }
            .joined(separator: "")
        let org = contact.organizationName
        let display = name.isEmpty ? org : name
        let phones = contact.phoneNumbers.map { normalizePhone($0.value.stringValue) }.filter { !$0.isEmpty }
        let emails = contact.emailAddresses.map { ($0.value as String).lowercased() }
        let incomplete = display.isEmpty || (phones.isEmpty && emails.isEmpty)
        return ContactRecord(
            id: contact.identifier,
            // UI 层再本地化「未命名」较难跨 actor，固定英文占位即可识别
            fullName: display.isEmpty ? "Unnamed" : display,
            phones: phones,
            emails: emails,
            isIncomplete: incomplete
        )
    }

    private func normalizePhone(_ raw: String) -> String {
        let digits = raw.filter { $0.isNumber }
        // 保留后 11 位以兼容国内号
        if digits.count > 11 { return String(digits.suffix(11)) }
        return digits
    }
}
