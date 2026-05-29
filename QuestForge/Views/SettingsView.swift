import SwiftData
import SwiftUI

#if os(iOS)
import UIKit
#endif

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(QuestForgeQuestRefreshState.self) private var questRefreshState
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    @State private var showingCalendarImportSheet = false
    @State private var iCloudSyncStatus = ICloudSyncDiagnosticStatus.notChecked
    @State private var manualSyncStatus = ManualICloudSyncStatus.notStarted
    @State private var isManualSyncRunning = false
    @State private var lastSuccessfulManualSyncAt: Date?
    @State private var lastFailedManualSyncAt: Date?

    var body: some View {
        NavigationStack {
            ZStack {
                QuestForgeBackground()

                List {
                    Section {
                        Button {
                            showingCalendarImportSheet = true
                        } label: {
                            Label("Import from Calendar", systemImage: "calendar.badge.plus")
                                .foregroundStyle(QuestForgePalette.textPrimary)
                        }
                    } header: {
                        Text("Calendar")
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(QuestForgePalette.gold)
                    }
                    .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance))
                    .listRowBackground(QuestForgePalette.surface)

                    Section {
                        Button {
                            checkICloudSyncStorage(createDirectories: false)
                        } label: {
                            Label("Check iCloud Sync Storage", systemImage: "icloud")
                                .foregroundStyle(QuestForgePalette.textPrimary)
                        }

                        Button {
                            checkICloudSyncStorage(createDirectories: true)
                        } label: {
                            Label("Prepare Sync Folders", systemImage: "folder.badge.plus")
                                .foregroundStyle(QuestForgePalette.textPrimary)
                        }

                        Button {
                            startManualICloudSync()
                        } label: {
                            Label(
                                isManualSyncRunning ? "Manual Sync Running" : "Manual Sync Now",
                                systemImage: "arrow.triangle.2.circlepath.icloud"
                            )
                            .foregroundStyle(isManualSyncRunning ? QuestForgePalette.textMuted : QuestForgePalette.textPrimary)
                        }
                        .disabled(isManualSyncRunning)

                        manualSyncCompactFeedback()

                        switch iCloudSyncStatus {
                        case .notChecked:
                            EmptyView()
                        case let .available(syncFilePath, backupFolderPath, syncFileExists, preparedFolders):
                            LabeledContent("Container", value: "Available")
                            LabeledContent("Sync File Exists", value: syncFileExists ? "Yes" : "No")
                            LabeledContent("Folders Prepared", value: preparedFolders ? "Yes" : "No")
                            iCloudSyncPathRow(title: "Sync File", path: syncFilePath)
                            iCloudSyncPathRow(title: "Backups", path: backupFolderPath)
                        case let .unavailable(message):
                            LabeledContent("Container", value: "Unavailable")
                            iCloudSyncPathRow(title: "Error", path: message)
                        }

                        switch manualSyncStatus {
                        case .notStarted:
                            EmptyView()
                        case .running(_):
                            LabeledContent("Manual Sync", value: "Running")
                        case let .completed(summary, _):
                            manualSyncResultRows(summary)
                        case let .failed(message, _):
                            LabeledContent("Manual Sync", value: "Failed")
                            if let lastSuccessfulManualSyncAt {
                                LabeledContent("Last Successful Sync", value: manualSyncTimestampText(lastSuccessfulManualSyncAt))
                            }
                            if let lastFailedManualSyncAt {
                                LabeledContent("Last Failed Sync", value: manualSyncTimestampText(lastFailedManualSyncAt))
                            }
                            iCloudSyncPathRow(title: "Error", path: message)
                        }
                    } header: {
                        Text("iCloud Sync")
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(QuestForgePalette.gold)
                    }
                    .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance))
                    .listRowBackground(QuestForgePalette.surface)
                    .foregroundStyle(QuestForgePalette.textPrimary)

#if DEBUG && !os(watchOS)
                    Section {
                        NavigationLink {
                            QuestFactoryView()
                        } label: {
                            Label("Quest Factory (Debug)", systemImage: "hammer.fill")
                                .foregroundStyle(QuestForgePalette.textPrimary)
                        }

                        Text(factoryDebugAvailabilityText)
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(QuestForgePalette.textSecondary)
                    } header: {
                        Text("Developer")
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(QuestForgePalette.gold)
                    }
                    .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance))
                    .listRowBackground(QuestForgePalette.surface)
#endif
                }
                .questForgeDarkListStyle()
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingCalendarImportSheet) {
                CalendarImportView(modelContext: modelContext)
            }
        }
    }

    private func checkICloudSyncStorage(createDirectories: Bool) {
        do {
            let locations = try QuestSyncLocationResolver().resolveLocations(createDirectories: createDirectories)
            let syncFileExists = QuestSyncFileStore().syncFileExists(at: locations.syncFileURL)
            iCloudSyncStatus = .available(
                syncFilePath: locations.syncFileURL.path,
                backupFolderPath: locations.backupFolderURL.path,
                syncFileExists: syncFileExists,
                preparedFolders: createDirectories
            )
        } catch {
            iCloudSyncStatus = .unavailable(message: error.localizedDescription)
        }
    }

    @MainActor
    private func startManualICloudSync() {
        guard !isManualSyncRunning else { return }

        isManualSyncRunning = true
        manualSyncStatus = .running(startedAt: Date())

        Task { @MainActor in
            await performManualICloudSync()
        }
    }

    @MainActor
    private func performManualICloudSync() async {
        defer {
            isManualSyncRunning = false
        }

        await Task.yield()

        do {
            let locations = try QuestSyncLocationResolver().resolveLocations(createDirectories: true)
            let quests = try modelContext.fetch(FetchDescriptor<Quest>(sortBy: [SortDescriptor(\Quest.createdAt)]))
            let result = try QuestSyncService().performManualSync(
                localQuests: quests,
                device: makeSyncDeviceInfo(),
                syncFileURL: locations.syncFileURL,
                backupFolderURL: locations.backupFolderURL,
                sourceLabel: "settings_manual_sync"
            )
            let applicationResult: QuestSyncManualUpdateApplicationResult
            if result.conflictNotes.isEmpty {
                let currentQuests = try modelContext.fetch(FetchDescriptor<Quest>(sortBy: [SortDescriptor(\Quest.createdAt)]))
                applicationResult = try QuestSyncManualUpdateApplicator().apply(
                    result,
                    to: currentQuests,
                    modelContext: modelContext
                )
            } else {
                applicationResult = QuestSyncManualUpdateApplicationResult(
                    blockedDueToConflicts: true,
                    pendingLocalUpdatePlanCount: result.localUpdatePlans.count
                )
            }
            let syncFileExists = QuestSyncFileStore().syncFileExists(at: locations.syncFileURL)

            iCloudSyncStatus = .available(
                syncFilePath: locations.syncFileURL.path,
                backupFolderPath: locations.backupFolderURL.path,
                syncFileExists: syncFileExists,
                preparedFolders: true
            )
            let completedAt = Date()
            lastSuccessfulManualSyncAt = completedAt
            manualSyncStatus = .completed(
                ManualICloudSyncSummary(
                    result: result,
                    applicationResult: applicationResult
                ),
                completedAt: completedAt
            )

            let appliedLocalChangeCount = applicationResult.insertedCount
                + applicationResult.updatedCount
                + applicationResult.deletedCount
            if appliedLocalChangeCount > 0 {
                questRefreshState.bumpQuestDataRevision()
            }
        } catch {
            let failedAt = Date()
            lastFailedManualSyncAt = failedAt
            manualSyncStatus = .failed(message: error.localizedDescription, failedAt: failedAt)
        }
    }

    private func makeSyncDeviceInfo() -> QuestSyncDeviceInfo {
        let defaultsKey = "QuestForgeManualSyncDeviceId"
        let defaults = UserDefaults.standard
        let deviceId: String

        if let existingDeviceId = defaults.string(forKey: defaultsKey), !existingDeviceId.isEmpty {
            deviceId = existingDeviceId
        } else {
            let newDeviceId = UUID().uuidString
            defaults.set(newDeviceId, forKey: defaultsKey)
            deviceId = newDeviceId
        }

        return QuestSyncDeviceInfo(
            deviceId: deviceId,
            deviceName: syncDeviceName(),
            platform: syncPlatformName(),
            appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        )
    }

    private func syncDeviceName() -> String {
        #if os(macOS)
        return Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        #elseif os(iOS)
        return UIDevice.current.name
        #else
        return ProcessInfo.processInfo.hostName
        #endif
    }

    private func syncPlatformName() -> String {
        #if os(macOS)
        return "macOS"
        #elseif os(iOS)
        return "iOS"
        #else
        return "Apple"
        #endif
    }

#if DEBUG && !os(watchOS)
    private var factoryDebugAvailabilityText: String {
#if os(macOS)
        return "Local QuestFactory runner is available in macOS debug builds."
#elseif os(iOS)
        if ProcessInfo.processInfo.isiOSAppOnMac {
            return "Running as Designed for iPad on Mac. QuestFactory screen is available, but local shell execution remains macOS-only."
        }
        return "QuestFactory screen is debug-only here. Local shell execution remains macOS-only."
#else
        return "QuestFactory screen is debug-only. Local shell execution remains macOS-only."
#endif
    }
#endif

    @ViewBuilder
    private func manualSyncCompactFeedback() -> some View {
        switch manualSyncStatus {
        case .notStarted:
            EmptyView()
        case let .running(startedAt):
            compactSyncStatusRow(
                title: "Sync running",
                detail: "Checking iCloud and applying local updates.",
                systemImage: "arrow.triangle.2.circlepath.icloud",
                tint: .blue,
                timestampText: "Started \(manualSyncTimestampText(startedAt))"
            )
        case let .completed(summary, completedAt):
            compactSyncStatusRow(
                title: "Sync complete",
                detail: summary.compactStatusText,
                systemImage: summary.localApplicationBlockedByConflicts ? "exclamationmark.triangle.fill" : "checkmark.icloud.fill",
                tint: summary.localApplicationBlockedByConflicts ? .orange : .green,
                timestampText: "Last successful sync \(manualSyncTimestampText(completedAt))"
            )
        case let .failed(message, failedAt):
            compactSyncStatusRow(
                title: "Sync failed",
                detail: message,
                systemImage: "xmark.icloud.fill",
                tint: .red,
                timestampText: "Failed \(manualSyncTimestampText(failedAt))"
            )
        }
    }

    private func compactSyncStatusRow(
        title: String,
        detail: String,
        systemImage: String,
        tint: Color,
        timestampText: String
    ) -> some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(QuestForgePalette.textPrimary)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(QuestForgePalette.textSecondary)
                    .lineLimit(3)
                Text(timestampText)
                    .font(.caption2)
                    .foregroundStyle(QuestForgePalette.textSecondary)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(tint)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(tint.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(tint.opacity(0.35), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func iCloudSyncPathRow(title: String, path: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(QuestForgePalette.textSecondary)
            Text(path)
                .font(.caption2)
                .foregroundStyle(QuestForgePalette.textPrimary)
                .textSelection(.enabled)
        }
    }

    @ViewBuilder
    private func manualSyncResultRows(_ summary: ManualICloudSyncSummary) -> some View {
        LabeledContent("Manual Sync", value: "Complete")
        if let lastSuccessfulManualSyncAt {
            LabeledContent("Last Successful Sync", value: manualSyncTimestampText(lastSuccessfulManualSyncAt))
        }
        LabeledContent("First Sync", value: summary.isFirstSync ? "Yes" : "No")
        LabeledContent("Local Count", value: "\(summary.localQuestCount)")
        LabeledContent("Cloud Count", value: "\(summary.cloudQuestCount)")
        LabeledContent("Merged Count", value: "\(summary.mergedQuestCount)")
        LabeledContent("Added From Local", value: "\(summary.addedFromLocalCount)")
        LabeledContent("Added From Cloud", value: "\(summary.addedFromCloudCount)")
        LabeledContent("Pending Local Updates", value: "\(summary.pendingLocalUpdatePlanCount)")
        LabeledContent("Local Update Application", value: summary.localApplicationStatus)
        LabeledContent("Inserted Locally", value: "\(summary.insertedLocalQuestCount)")
        LabeledContent("Updated Locally", value: "\(summary.updatedLocalQuestCount)")
        LabeledContent("Deleted Locally", value: "\(summary.deletedLocalQuestCount)")
        LabeledContent("Matched By Import ID", value: "\(summary.matchedByImportIdCount)")
        LabeledContent("Skipped Older Updates", value: "\(summary.skippedOlderPlanCount)")
        LabeledContent("Tombstone Conflicts", value: "\(summary.tombstoneConflictCount)")
        iCloudSyncPathRow(title: "Sync File", path: summary.syncFilePath)

        if let backupPath = summary.backupPath {
            iCloudSyncPathRow(title: "Backup Created", path: backupPath)
        }

        if !summary.warningNotes.isEmpty {
            manualSyncNotes(title: "Warnings", notes: summary.warningNotes)
        }

        if !summary.conflictNotes.isEmpty {
            manualSyncNotes(title: "Conflicts", notes: summary.conflictNotes)
        }
    }

    @ViewBuilder
    private func manualSyncNotes(title: String, notes: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(QuestForgePalette.textSecondary)
            ForEach(notes, id: \.self) { note in
                Text(note)
                    .font(.caption2)
                    .foregroundStyle(QuestForgePalette.textPrimary)
                    .textSelection(.enabled)
            }
        }
    }

    private func manualSyncTimestampText(_ date: Date) -> String {
        date.formatted(date: .abbreviated, time: .shortened)
    }
}

private enum ICloudSyncDiagnosticStatus: Equatable {
    case notChecked
    case available(
        syncFilePath: String,
        backupFolderPath: String,
        syncFileExists: Bool,
        preparedFolders: Bool
    )
    case unavailable(message: String)
}

private enum ManualICloudSyncStatus: Equatable {
    case notStarted
    case running(startedAt: Date)
    case completed(ManualICloudSyncSummary, completedAt: Date)
    case failed(message: String, failedAt: Date)
}

private struct ManualICloudSyncSummary: Equatable {
    var syncFilePath: String
    var backupPath: String?
    var isFirstSync: Bool
    var localQuestCount: Int
    var cloudQuestCount: Int
    var mergedQuestCount: Int
    var addedFromLocalCount: Int
    var addedFromCloudCount: Int
    var pendingLocalUpdatePlanCount: Int
    var localApplicationBlockedByConflicts: Bool
    var insertedLocalQuestCount: Int
    var updatedLocalQuestCount: Int
    var deletedLocalQuestCount: Int
    var matchedByImportIdCount: Int
    var skippedOlderPlanCount: Int
    var tombstoneConflictCount: Int
    var warningNotes: [String]
    var conflictNotes: [String]

    var compactStatusText: String {
        if localApplicationBlockedByConflicts {
            return "Blocked by conflicts. \(pendingLocalUpdatePlanCount) pending updates, \(conflictNotes.count) conflict\(conflictNotes.count == 1 ? "" : "s")."
        }

        let changeText = "\(insertedLocalQuestCount) inserted, \(updatedLocalQuestCount) updated, \(deletedLocalQuestCount) deleted"
        let countText = "\(localQuestCount) local, \(cloudQuestCount) cloud, \(mergedQuestCount) merged"
        let noteCount = warningNotes.count + conflictNotes.count
        guard noteCount > 0 else {
            return "\(changeText). \(countText)."
        }

        return "\(changeText). \(countText). \(noteCount) note\(noteCount == 1 ? "" : "s")."
    }

    var localApplicationStatus: String {
        if localApplicationBlockedByConflicts {
            return "Blocked by Conflicts"
        }

        if insertedLocalQuestCount == 0,
           updatedLocalQuestCount == 0,
           deletedLocalQuestCount == 0 {
            return "No Local Changes"
        }

        return "Applied"
    }

    init(
        result: QuestSyncManualSyncResult,
        applicationResult: QuestSyncManualUpdateApplicationResult
    ) {
        syncFilePath = result.syncFileURL.path
        backupPath = result.backupURL?.path
        isFirstSync = result.isFirstSync
        localQuestCount = result.mergeResult.localQuestCount
        cloudQuestCount = result.mergeResult.cloudQuestCount
        mergedQuestCount = result.mergeResult.mergedQuestCount
        addedFromLocalCount = result.mergeResult.addedFromLocalCount
        addedFromCloudCount = result.mergeResult.addedFromCloudCount
        pendingLocalUpdatePlanCount = result.localUpdatePlans.count
        localApplicationBlockedByConflicts = applicationResult.blockedDueToConflicts
        insertedLocalQuestCount = applicationResult.insertedCount
        updatedLocalQuestCount = applicationResult.updatedCount
        deletedLocalQuestCount = applicationResult.deletedCount
        matchedByImportIdCount = applicationResult.matchedByImportIdCount
        skippedOlderPlanCount = applicationResult.skippedOlderPlanCount
        tombstoneConflictCount = applicationResult.tombstoneConflictCount
        warningNotes = result.warningNotes + applicationResult.warningNotes
        conflictNotes = result.conflictNotes
    }
}
