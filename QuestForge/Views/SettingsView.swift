import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var showingCalendarImportSheet = false
    @State private var iCloudSyncStatus = ICloudSyncDiagnosticStatus.notChecked

    var body: some View {
        NavigationStack {
            List {
                Section("Calendar") {
                    Button {
                        showingCalendarImportSheet = true
                    } label: {
                        Label("Import from Calendar", systemImage: "calendar.badge.plus")
                    }
                }

                Section("iCloud Sync") {
                    Button {
                        checkICloudSyncStorage(createDirectories: false)
                    } label: {
                        Label("Check iCloud Sync Storage", systemImage: "icloud")
                    }

                    Button {
                        checkICloudSyncStorage(createDirectories: true)
                    } label: {
                        Label("Prepare Sync Folders", systemImage: "folder.badge.plus")
                    }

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
                }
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

    @ViewBuilder
    private func iCloudSyncPathRow(title: String, path: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(path)
                .font(.caption2)
                .textSelection(.enabled)
        }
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
