import XCTest
@testable import QuestForge

final class QuestSyncLocationResolverTests: XCTestCase {
    func testBuildsExpectedICloudSyncPathsFromInjectedContainerURL() throws {
        let containerURL = URL(fileURLWithPath: "/tmp/QuestForgeLocationResolverTests/iCloud.FleatCo.QuestForge", isDirectory: true)
        let resolver = QuestSyncLocationResolver(
            ubiquityContainerURLProvider: { _ in containerURL }
        )

        let locations = try resolver.resolveLocations()

        XCTAssertEqual(locations.containerURL, containerURL)
        XCTAssertEqual(
            locations.syncFileURL.path,
            "/tmp/QuestForgeLocationResolverTests/iCloud.FleatCo.QuestForge/Documents/QuestForge/sync/questforge_sync.json"
        )
        XCTAssertEqual(
            locations.backupFolderURL.path,
            "/tmp/QuestForgeLocationResolverTests/iCloud.FleatCo.QuestForge/Documents/QuestForge/backups"
        )
    }

    func testResolveDoesNotCreateDirectoriesUnlessRequested() throws {
        let tempFolder = try makeTempFolder()
        let containerURL = tempFolder.appendingPathComponent("iCloud.FleatCo.QuestForge", isDirectory: true)
        let resolver = QuestSyncLocationResolver(
            ubiquityContainerURLProvider: { _ in containerURL }
        )

        let locations = try resolver.resolveLocations(createDirectories: false)

        XCTAssertFalse(FileManager.default.fileExists(atPath: locations.syncFileURL.deletingLastPathComponent().path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: locations.backupFolderURL.path))
    }

    func testCreateDirectoriesWhenRequested() throws {
        let tempFolder = try makeTempFolder()
        let containerURL = tempFolder.appendingPathComponent("iCloud.FleatCo.QuestForge", isDirectory: true)
        let resolver = QuestSyncLocationResolver(
            ubiquityContainerURLProvider: { _ in containerURL }
        )

        let locations = try resolver.resolveLocations(createDirectories: true)

        XCTAssertTrue(FileManager.default.fileExists(atPath: locations.syncFileURL.deletingLastPathComponent().path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: locations.backupFolderURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: locations.syncFileURL.path))
    }

    func testUnavailableICloudContainerReturnsClearError() {
        let resolver = QuestSyncLocationResolver(
            ubiquityContainerURLProvider: { _ in nil }
        )

        XCTAssertThrowsError(try resolver.resolveLocations()) { error in
            guard let resolverError = error as? QuestSyncLocationResolverError else {
                return XCTFail("Expected QuestSyncLocationResolverError, got \(error)")
            }

            XCTAssertEqual(resolverError, .iCloudContainerUnavailable)
            XCTAssertTrue(resolverError.localizedDescription.contains("iCloud sync container is unavailable"))
            XCTAssertTrue(resolverError.localizedDescription.contains("iCloud Documents capability"))
        }
    }

    func testResolveRequestsExplicitQuestForgeICloudContainerIdentifier() throws {
        let containerURL = URL(fileURLWithPath: "/tmp/QuestForgeLocationResolverTests/iCloud.FleatCo.QuestForge", isDirectory: true)
        var requestedContainerIdentifier: String?
        let resolver = QuestSyncLocationResolver(
            ubiquityContainerURLProvider: { containerIdentifier in
                requestedContainerIdentifier = containerIdentifier
                return containerURL
            }
        )

        _ = try resolver.resolveLocations()

        XCTAssertEqual(requestedContainerIdentifier, "iCloud.FleatCo.QuestForge")
        XCTAssertEqual(QuestSyncLocationResolver.iCloudContainerIdentifier, "iCloud.FleatCo.QuestForge")
    }

    private func makeTempFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuestSyncLocationResolverTests")
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }
}
