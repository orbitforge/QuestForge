import SwiftData
import SwiftUI

#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

struct CalendarImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(QuestForgeAppearanceSettings.self) private var appearance

    @State private var viewModel: CalendarImportViewModel
    @State private var pendingImportEvent: CalendarImportEvent?
    @State private var statusMessage: String?

    init(modelContext: ModelContext) {
        _viewModel = State(initialValue: CalendarImportViewModel(modelContext: modelContext))
    }

    var body: some View {
        NavigationStack {
            Group {
                if viewModel.isLoading && viewModel.events.isEmpty {
                    ProgressView("Loading upcoming events…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !viewModel.authorizationState.canReadEvents {
                    permissionStateView
                } else if let errorMessage = viewModel.errorMessage {
                    CalendarImportStateView(
                        title: "Couldn’t Load Calendar Events",
                        message: errorMessage,
                        primaryActionTitle: "Try Again",
                        primaryAction: { Task { await viewModel.refresh() } }
                    )
                } else if viewModel.events.isEmpty {
                    CalendarImportStateView(
                        title: "No Upcoming Events",
                        message: "QuestForge didn’t find any calendar events in the next \(viewModel.daysAhead) days.",
                        primaryActionTitle: "Refresh",
                        primaryAction: { Task { await viewModel.refresh() } }
                    )
                } else {
                    List {
                        Section {
                            Text("Select an upcoming calendar event to turn it into a QuestForge orbit marker.")
                                .font(QuestForgeTypography.meta(using: appearance))
                                .foregroundStyle(.secondary)
                                .listRowBackground(Color.clear)
                        }

                        Section("Upcoming \(viewModel.daysAhead) Days") {
                            ForEach(viewModel.events) { event in
                                CalendarImportEventRow(
                                    event: event,
                                    isImported: viewModel.isImported(event),
                                    onImport: {
                                        pendingImportEvent = event
                                    }
                                )
                            }
                        }
                    }
                    .listStyle(calendarImportListStyle)
                }
            }
            .navigationTitle("Import Calendar")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task {
                            await viewModel.refresh()
                        }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(viewModel.isLoading)
                }
            }
            .refreshable {
                await viewModel.refresh()
            }
            .task {
                await viewModel.load()
            }
            .onChange(of: scenePhase) { _, newPhase in
                guard newPhase == .active else { return }
                Task {
                    await viewModel.refresh()
                }
            }
            .confirmationDialog(
                "Import Event",
                isPresented: Binding(
                    get: { pendingImportEvent != nil },
                    set: { isPresented in
                        if !isPresented {
                            pendingImportEvent = nil
                        }
                    }
                ),
                titleVisibility: .visible
            ) {
                Button("Import") {
                    guard let event = pendingImportEvent else { return }
                    do {
                        let importedTitle = try viewModel.importEvent(event)
                        statusMessage = "Imported \"\(importedTitle)\" as a new orbit."
                    } catch {
                        statusMessage = error.localizedDescription
                    }
                    pendingImportEvent = nil
                }
                Button("Cancel", role: .cancel) {
                    pendingImportEvent = nil
                }
            } message: {
                if let pendingImportEvent {
                    Text("Import \"\(pendingImportEvent.title)\" into QuestForge. QuestForge keeps one active orbit at a time, so the current active orbit will be archived.")
                }
            }
            .alert(
                "Calendar Import",
                isPresented: Binding(
                    get: { statusMessage != nil },
                    set: { isPresented in
                        if !isPresented {
                            statusMessage = nil
                        }
                    }
                )
            ) {
                Button("OK") {
                    statusMessage = nil
                }
            } message: {
                Text(statusMessage ?? "")
            }
        }
    }

    @ViewBuilder
    private var permissionStateView: some View {
        switch viewModel.authorizationState {
        case .notDetermined:
            CalendarImportStateView(
                title: "Calendar Access Needed",
                message: "QuestForge needs calendar access to read your upcoming events and let you choose which ones to import.",
                primaryActionTitle: "Allow Access",
                primaryAction: { Task { await viewModel.refresh(requestAccessIfNeeded: true) } }
            )
        case .denied, .restricted, .writeOnly, .unknown:
            CalendarImportStateView(
                title: "Calendar Access Unavailable",
                message: permissionMessage(for: viewModel.authorizationState),
                primaryActionTitle: "Open Settings",
                primaryAction: openSettings
            )
        case .fullAccess:
            EmptyView()
        }
    }

    private func permissionMessage(for state: CalendarAuthorizationState) -> String {
        switch state {
        case .denied:
            return "Calendar access is denied. Enable Calendar access for QuestForge in Settings to import upcoming events."
        case .restricted:
            return "Calendar access is restricted on this device, so QuestForge can’t read events."
        case .writeOnly:
            return "QuestForge needs full calendar access to read existing events. Update the app’s calendar permission in Settings."
        case .unknown:
            return "QuestForge couldn’t confirm calendar access. Check the app’s calendar permission in Settings."
        case .notDetermined, .fullAccess:
            return ""
        }
    }

    private func openSettings() {
        #if canImport(UIKit)
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        #elseif canImport(AppKit)
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") else { return }
        #else
        return
        #endif
        openURL(url)
    }

    private var calendarImportListStyle: some ListStyle {
#if os(macOS)
        return .inset(alternatesRowBackgrounds: true)
#else
        return .insetGrouped
#endif
    }
}

private struct CalendarImportEventRow: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance

    let event: CalendarImportEvent
    let isImported: Bool
    let onImport: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
                    eventText

                    Spacer(minLength: appearance.spacing(QuestForgeSpacing.small))

                    importControl
                }

                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                    eventText

                    importControl
                }
            }

            if !event.notes.isEmpty {
                Text(event.notes)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(.secondary)
                    .lineLimit(3)
            }
        }
        .padding(.vertical, appearance.spacing(QuestForgeSpacing.xSmall))
    }

    private var eventText: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Text(event.title)
                .font(QuestForgeTypography.body(using: appearance))
                .foregroundStyle(.primary)
                .lineLimit(2)

            Text(scheduleText(for: event))
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if let calendarTitle = event.calendarTitle {
                Text(calendarTitle)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    private var importControl: some View {
        Group {
            if isImported {
                Text("Imported")
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(.secondary)
            } else {
                Button("Import", action: onImport)
                    .buttonStyle(.borderedProminent)
            }
        }
    }

    private func scheduleText(for event: CalendarImportEvent) -> String {
        if event.isAllDay {
            if let endDate = event.endDate {
                return "All day • \(formattedRange(start: event.startDate, end: endDate, includesTime: false))"
            }
            return "All day • \(event.startDate.formatted(date: .abbreviated, time: .omitted))"
        }

        if let endDate = event.endDate {
            return formattedRange(start: event.startDate, end: endDate, includesTime: true)
        }

        return event.startDate.formatted(date: .abbreviated, time: .shortened)
    }

    private func formattedRange(start: Date, end: Date, includesTime: Bool) -> String {
        let formatter = DateIntervalFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = includesTime ? .short : .none
        return formatter.string(from: start, to: end)
    }
}

private struct CalendarImportStateView: View {
    let title: String
    let message: String
    let primaryActionTitle: String
    let primaryAction: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "calendar.badge.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button(primaryActionTitle, action: primaryAction)
                .buttonStyle(.borderedProminent)
        }
    }
}
