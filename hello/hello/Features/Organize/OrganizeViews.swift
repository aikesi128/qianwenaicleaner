//
//  OrganizeViews.swift
//  hello
//
//  「整理」Tab：联系人查重/无效删除、过期日程清理。
//

import SwiftUI

struct OrganizeHubView: View {
    @EnvironmentObject private var app: AppState

    var body: some View {
        NavigationStack {
            List {
                Section(L10n.tr("organize.section.contacts")) {
                    GatedNavigationLink {
                        ContactsCleanView()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.tr("organize.contacts"))
                                Text(
                                    L10n.tr(
                                        "organize.contacts_stats",
                                        "\(app.scanEngine.snapshot.contactsDuplicateCount)",
                                        "\(app.scanEngine.snapshot.contactsIncompleteCount)"
                                    )
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "person.2.badge.gearshape")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                }
                Section(L10n.tr("organize.section.calendar")) {
                    GatedNavigationLink {
                        CalendarCleanView()
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.tr("organize.calendar"))
                                Text(L10n.tr("organize.calendar_stats", "\(app.scanEngine.snapshot.expiredEventCount)"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            Image(systemName: "calendar.badge.clock")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                }
            }
            .navigationTitle(L10n.tr("tab.organize"))
            .appScreenBackground()
            .scrollContentBackground(.hidden)
            .restoreTabBarOnAppear()
        }
    }
}

struct ContactsCleanView: View {
    @EnvironmentObject private var app: AppState
    @State private var report: ContactAnalysisReport?
    @State private var selected = Set<String>()
    @State private var errorText: String?
    @State private var busy = false

    var body: some View {
        List {
            if let report {
                Section(L10n.tr("organize.dup_section")) {
                    if report.duplicateGroups.isEmpty {
                        Text(L10n.tr("organize.no_dup"))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(report.duplicateGroups) { group in
                            VStack(alignment: .leading, spacing: 8) {
                                ForEach(group.members) { m in
                                    contactRow(m)
                                }
                                Button(L10n.tr("organize.merge")) {
                                    Task { await merge(group) }
                                }
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AppTheme.accent)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
                Section(L10n.tr("organize.incomplete_section")) {
                    if report.incomplete.isEmpty {
                        Text(L10n.tr("organize.no_incomplete"))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(report.incomplete) { m in
                            contactRow(m)
                        }
                    }
                }
            } else {
                Section { ProgressView(L10n.tr("organize.analyzing_contacts")) }
            }
        }
        .navigationTitle(L10n.tr("organize.contacts"))
        .toolbar {
            ToolbarItem(placement: .bottomBar) {
                Button(L10n.tr("organize.delete_selected", "\(selected.count)"), role: .destructive) {
                    Task { await deleteSelected() }
                }
                .disabled(selected.isEmpty || busy)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.tr("organize.refresh")) { Task { await reload() } }
            }
        }
        .task(id: app.dataRevision) { await reload() }
        .alert(L10n.tr("common.error"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(L10n.tr("common.ok"), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func contactRow(_ m: ContactRecord) -> some View {
        Button {
            if selected.contains(m.id) { selected.remove(m.id) } else { selected.insert(m.id) }
        } label: {
            HStack {
                VStack(alignment: .leading) {
                    Text(m.fullName)
                    Text(m.phones.first ?? m.emails.first ?? L10n.tr("organize.no_phone_email"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: selected.contains(m.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(AppTheme.accent)
            }
        }
        .foregroundStyle(AppTheme.ink)
    }

    private func reload() async {
        let ok = await app.permissions.ensureContacts()
        guard ok else {
            errorText = L10n.tr("organize.need_contacts")
            return
        }
        // 授权后若仍为空则补种，保证功能可演示
        _ = try? await ContactSeedService.shared.seedIfNeeded()
        do {
            report = try await ContactCleanService.shared.analyze()
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func deleteSelected() async {
        busy = true
        defer { busy = false }
        do {
            try await ContactCleanService.shared.deleteContacts(identifiers: Array(selected))
            selected.removeAll()
            await reload()
            app.notifyCleanup(bytes: 0)
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func merge(_ group: ContactDuplicateGroup) async {
        busy = true
        defer { busy = false }
        do {
            try await ContactCleanService.shared.mergeGroup(group)
            await reload()
        } catch {
            errorText = error.localizedDescription
        }
    }
}

struct CalendarCleanView: View {
    @EnvironmentObject private var app: AppState
    @State private var events: [CalendarEventItem] = []
    @State private var selected = Set<String>()
    @State private var errorText: String?
    @State private var busy = false

    var body: some View {
        List {
            if events.isEmpty {
                Text(L10n.tr("organize.no_events"))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(events) { e in
                    Button {
                        if selected.contains(e.id) { selected.remove(e.id) } else { selected.insert(e.id) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(e.title)
                                Text("\(e.calendarTitle) · \(e.endDate.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: selected.contains(e.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(AppTheme.accent)
                        }
                    }
                    .foregroundStyle(AppTheme.ink)
                }
            }
        }
        .navigationTitle(L10n.tr("organize.calendar"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.tr("clean.select_all")) { selected = Set(events.map(\.id)) }
            }
            ToolbarItem(placement: .bottomBar) {
                Button(L10n.tr("organize.delete_selected", "\(selected.count)"), role: .destructive) {
                    Task { await deleteSelected() }
                }
                .disabled(selected.isEmpty || busy)
            }
        }
        .task(id: app.dataRevision) { await reload() }
        .alert(L10n.tr("common.error"), isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })) {
            Button(L10n.tr("common.ok"), role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func reload() async {
        let ok = await app.permissions.ensureCalendar()
        guard ok else {
            errorText = L10n.tr("organize.need_calendar")
            return
        }
        do {
            events = try await CalendarCleanService.shared.fetchExpiredEvents()
            selected = Set(events.map(\.id))
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func deleteSelected() async {
        busy = true
        defer { busy = false }
        do {
            try await CalendarCleanService.shared.deleteEvents(identifiers: Array(selected))
            selected.removeAll()
            await reload()
            app.notifyCleanup(bytes: 0)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
