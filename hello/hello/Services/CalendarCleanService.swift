//
//  CalendarCleanService.swift
//  hello
//
//  过期日程扫描与批量删除。
//

import Foundation
import EventKit

struct CalendarEventItem: Identifiable, Hashable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let calendarTitle: String
}

actor CalendarCleanService {
    static let shared = CalendarCleanService()
    private let store = EKEventStore()

    /// 结束时间早于「现在」的事件视为过期
    func fetchExpiredEvents(lookbackDays: Int = 365) throws -> [CalendarEventItem] {
        let now = Date()
        let start = Calendar.current.date(byAdding: .day, value: -lookbackDays, to: now) ?? now
        let predicate = store.predicateForEvents(withStart: start, end: now, calendars: nil)
        let events = store.events(matching: predicate)
        return events
            .filter { $0.endDate < now }
            .map {
                CalendarEventItem(
                    id: $0.eventIdentifier,
                    title: $0.title.isEmpty ? "无标题" : $0.title,
                    startDate: $0.startDate,
                    endDate: $0.endDate,
                    calendarTitle: $0.calendar.title
                )
            }
            .sorted { $0.endDate > $1.endDate }
    }

    func deleteEvents(identifiers: [String]) throws {
        for id in identifiers {
            if let event = store.event(withIdentifier: id) {
                try store.remove(event, span: .thisEvent, commit: false)
            }
        }
        try store.commit()
    }
}
