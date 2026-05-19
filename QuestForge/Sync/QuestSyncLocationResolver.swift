import Foundation

struct QuestSyncLocationResolver {
    static let iCloudContainerIdentifier = "iCloud.FleatCo.QuestForge"

    var fileManager: FileManager
    var ubiquityContainerURLProvider: (String?) -> URL?

    init(
        fileManager: FileManager = .default,
        ubiquityContainerURLProvider: @escaping (String?) -> URL? = { containerIdentifier in
            FileManager.default.url(forUbiquityContainerIdentifier: containerIdentifier)
        }
    ) {
        self.fileManager = fileManager
        self.ubiquityContainerURLProvider = ubiquityContainerURLProvider
    }

    func resolveLocations(createDirectories: Bool = false) throws -> QuestSyncResolvedLocations {
        guard let containerURL = ubiquityContainerURLProvider(Self.iCloudContainerIdentifier) else {
            throw QuestSyncLocationResolverError.iCloudContainerUnavailable
        }

        return try resolveLocations(
            in: containerURL,
            createDirectories: createDirectories
        )
    }

    func resolveLocations(
        in containerURL: URL,
        createDirectories: Bool = false
    ) throws -> QuestSyncResolvedLocations {
        let questForgeFolderURL = containerURL
            .appendingPathComponent("Documents", isDirectory: true)
            .appendingPathComponent("QuestForge", isDirectory: true)
        let syncFolderURL = questForgeFolderURL
            .appendingPathComponent("sync", isDirectory: true)
        let backupFolderURL = questForgeFolderURL
            .appendingPathComponent("backups", isDirectory: true)
        let syncFileURL = syncFolderURL
            .appendingPathComponent("questforge_sync.json", isDirectory: false)

        if createDirectories {
            try createDirectory(syncFolderURL)
            try createDirectory(backupFolderURL)
        }

        return QuestSyncResolvedLocations(
            containerURL: containerURL,
            syncFileURL: syncFileURL,
            backupFolderURL: backupFolderURL
        )
    }

    private func createDirectory(_ url: URL) throws {
        do {
            try fileManager.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            throw QuestSyncLocationResolverError.directoryCreationFailed(url: url, underlyingDescription: String(describing: error))
        }
    }
}

struct QuestSyncResolvedLocations: Equatable {
    var containerURL: URL
    var syncFileURL: URL
    var backupFolderURL: URL
}

enum QuestSyncLocationResolverError: Error, Equatable, LocalizedError {
    case iCloudContainerUnavailable
    case directoryCreationFailed(url: URL, underlyingDescription: String)

    var errorDescription: String? {
        switch self {
        case .iCloudContainerUnavailable:
            return "QuestForge iCloud sync container is unavailable. Confirm iCloud Drive is enabled for this device and the QuestForge app target has the iCloud Documents capability."
        case let .directoryCreationFailed(url, underlyingDescription):
            return "QuestForge could not create the iCloud sync directory at \(url.path): \(underlyingDescription)"
        }
    }
}
