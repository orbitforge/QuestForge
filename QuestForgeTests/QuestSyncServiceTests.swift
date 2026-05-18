import XCTest
@testable import QuestForge

final class QuestSyncServiceTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    func testFirstSyncCreatesSyncFileFromLocalEnvelopeWithoutBackup() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let backupFolder = tempFolder.appendingPathComponent("Backups")
        let localQuest = makeQuest(id: "local-1", title: "Local first sync", updatedAt: day(2))
        let service = makeService()

        let result = try service.performManualSync(
            localQuests: [localQuest],
            device: makeDevice(id: "local"),
            syncFileURL: syncURL,
            backupFolderURL: backupFolder
        )

        XCTAssertTrue(result.isFirstSync)
        XCTAssertNil(result.backupURL)
        XCTAssertNil(result.cloudEnvelope)
        XCTAssertEqual(result.mergeResult.addedFromLocalCount, 1)
        XCTAssertEqual(try readEnvelope(at: syncURL).quests.map(\.id), ["local-1"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupFolder.path))
    }

    func testExistingCloudFileIsBackedUpBeforeMergedWrite() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let backupFolder = tempFolder.appendingPathComponent("Backups")
        let cloudEnvelope = makeEnvelope(
            quests: [makeSyncQuest(id: "cloud-1", title: "Cloud original", updatedAt: day(1))],
            updatedAt: day(1),
            deviceId: "cloud"
        )
        let service = makeService()

        try writeEnvelope(cloudEnvelope, to: syncURL)
        let result = try service.performManualSync(
            localQuests: [makeQuest(id: "local-1", title: "Local new", updatedAt: day(2))],
            device: makeDevice(id: "local"),
            syncFileURL: syncURL,
            backupFolderURL: backupFolder,
            sourceLabel: "Desk Mac"
        )

        let backupURL = try XCTUnwrap(result.backupURL)
        XCTAssertFalse(result.isFirstSync)
        XCTAssertEqual(backupURL.lastPathComponent, "questforge_sync_2027-01-19T08-00-00Z_before_desk_mac.json")
        XCTAssertEqual(try readEnvelope(at: backupURL), cloudEnvelope)
        XCTAssertEqual(Set(try readEnvelope(at: syncURL).quests.map(\.id)), ["cloud-1", "local-1"])
    }

    func testCloudOnlyQuestAppearsInMergedResultAndUpdatePlan() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let cloudQuest = makeSyncQuest(id: "cloud-only", title: "Cloud only", updatedAt: day(3))
        let service = makeService()

        try writeEnvelope(makeEnvelope(quests: [cloudQuest], updatedAt: day(3), deviceId: "cloud"), to: syncURL)
        let result = try service.performManualSync(
            localQuests: [],
            device: makeDevice(id: "local"),
            syncFileURL: syncURL,
            backupFolderURL: tempFolder.appendingPathComponent("Backups")
        )

        XCTAssertEqual(result.mergeResult.addedFromCloudCount, 1)
        XCTAssertEqual(result.mergeResult.mergedEnvelope.quests.map(\.id), ["cloud-only"])
        XCTAssertEqual(result.localUpdatePlans.map(\.stableId), ["cloud-only"])
        XCTAssertEqual(result.localUpdatePlans.first?.title, "Cloud only")
    }

    func testLocalOnlyQuestIsWrittenToSyncFile() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let service = makeService()

        try writeEnvelope(makeEnvelope(quests: [], updatedAt: day(1), deviceId: "cloud"), to: syncURL)
        let result = try service.performManualSync(
            localQuests: [makeQuest(id: "local-only", title: "Local only", updatedAt: day(2))],
            device: makeDevice(id: "local"),
            syncFileURL: syncURL,
            backupFolderURL: tempFolder.appendingPathComponent("Backups")
        )

        XCTAssertEqual(result.mergeResult.addedFromLocalCount, 1)
        XCTAssertEqual(try readEnvelope(at: syncURL).quests.map(\.id), ["local-only"])
    }

    func testDuplicateImportIdDoesNotDuplicateAfterSync() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let cloudQuest = makeSyncQuest(id: "cloud-id", importId: "import-1", title: "Cloud", updatedAt: day(2))
        let localQuest = makeQuest(id: "local-id", importId: "import-1", title: "Local", updatedAt: day(3))
        let service = makeService()

        try writeEnvelope(makeEnvelope(quests: [cloudQuest], updatedAt: day(2), deviceId: "cloud"), to: syncURL)
        let result = try service.performManualSync(
            localQuests: [localQuest],
            device: makeDevice(id: "local"),
            syncFileURL: syncURL,
            backupFolderURL: tempFolder.appendingPathComponent("Backups")
        )

        XCTAssertEqual(result.mergeResult.mergedByImportIdCount, 1)
        XCTAssertEqual(result.warningNotes.count, 1)
        XCTAssertEqual(try readEnvelope(at: syncURL).quests.count, 1)
        XCTAssertEqual(try readEnvelope(at: syncURL).quests.first?.importId, "import-1")
    }

    func testTombstoneSuppressesOlderLocalAndCloudQuest() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let tombstone = QuestSyncTombstone(questId: "deleted-quest", deletedAt: day(3), deletedByDeviceId: "cloud")
        let cloudEnvelope = makeEnvelope(
            quests: [makeSyncQuest(id: "deleted-quest", title: "Old cloud", updatedAt: day(1))],
            tombstones: [tombstone],
            updatedAt: day(3),
            deviceId: "cloud"
        )
        let service = makeService()

        try writeEnvelope(cloudEnvelope, to: syncURL)
        let result = try service.performManualSync(
            localQuests: [makeQuest(id: "deleted-quest", title: "Old local", updatedAt: day(2))],
            device: makeDevice(id: "local"),
            syncFileURL: syncURL,
            backupFolderURL: tempFolder.appendingPathComponent("Backups")
        )

        XCTAssertTrue(result.mergeResult.mergedEnvelope.quests.isEmpty)
        XCTAssertEqual(result.mergeResult.tombstoneSuppressedQuestCount, 1)
        XCTAssertEqual(result.mergeResult.mergedEnvelope.tombstones, [tombstone])
        XCTAssertTrue(result.localUpdatePlans.isEmpty)
        XCTAssertTrue(try readEnvelope(at: syncURL).quests.isEmpty)
    }

    func testMalformedCloudFileFailsClearlyAndDoesNotOverwrite() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let backupFolder = tempFolder.appendingPathComponent("Backups")
        let malformedData = Data("{ definitely not sync json".utf8)
        let service = makeService()

        try malformedData.write(to: syncURL)

        XCTAssertThrowsError(
            try service.performManualSync(
                localQuests: [makeQuest(id: "local", title: "Local", updatedAt: day(2))],
                device: makeDevice(id: "local"),
                syncFileURL: syncURL,
                backupFolderURL: backupFolder
            )
        ) { error in
            guard let fileStoreError = error as? QuestSyncFileStoreError else {
                return XCTFail("Expected QuestSyncFileStoreError, got \(error)")
            }
            XCTAssertTrue(fileStoreError.localizedDescription.contains("Malformed QuestSyncEnvelope JSON"))
        }

        XCTAssertEqual(try Data(contentsOf: syncURL), malformedData)
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupFolder.path))
    }

    func testBackupIsCreatedBeforeOverwriteOnNormalSync() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let backupFolder = tempFolder.appendingPathComponent("Backups")
        let originalCloudEnvelope = makeEnvelope(
            quests: [makeSyncQuest(id: "cloud-original", title: "Cloud original", updatedAt: day(1))],
            updatedAt: day(1),
            deviceId: "cloud"
        )
        let service = makeService()

        try writeEnvelope(originalCloudEnvelope, to: syncURL)
        let result = try service.performManualSync(
            localQuests: [makeQuest(id: "local-new", title: "Local new", updatedAt: day(4))],
            device: makeDevice(id: "local"),
            syncFileURL: syncURL,
            backupFolderURL: backupFolder
        )

        let backupURL = try XCTUnwrap(result.backupURL)
        XCTAssertEqual(try readEnvelope(at: backupURL), originalCloudEnvelope)
        XCTAssertEqual(Set(try readEnvelope(at: syncURL).quests.map(\.id)), ["cloud-original", "local-new"])
    }

    private func makeService() -> QuestSyncService {
        QuestSyncService(fileStore: QuestSyncFileStore(dateProvider: { self.day(4) }))
    }

    private func makeTempFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuestSyncServiceTests")
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    private func writeEnvelope(_ envelope: QuestSyncEnvelope, to url: URL) throws {
        try QuestSyncFileStore().writeEnvelope(envelope, to: url)
    }

    private func readEnvelope(at url: URL) throws -> QuestSyncEnvelope {
        try QuestSyncFileStore().readEnvelope(from: url)
    }

    private func makeEnvelope(
        quests: [QuestSyncQuest],
        tombstones: [QuestSyncTombstone] = [],
        updatedAt: Date,
        deviceId: String
    ) -> QuestSyncEnvelope {
        QuestSyncEnvelope(
            device: makeDevice(id: deviceId),
            updatedAt: updatedAt,
            quests: quests,
            tombstones: tombstones
        )
    }

    private func makeQuest(
        id: String,
        importId: String? = nil,
        title: String,
        updatedAt: Date
    ) -> Quest {
        Quest(
            stableId: id,
            importId: importId,
            title: title,
            objectives: [Objective(id: "\(id)-objective", text: "Objective")],
            createdAt: day(0),
            lastProgressAt: updatedAt
        )
    }

    private func makeSyncQuest(
        id: String,
        importId: String? = nil,
        title: String,
        updatedAt: Date
    ) -> QuestSyncQuest {
        QuestSyncQuest(
            id: id,
            importId: importId,
            title: title,
            objectives: [QuestSyncObjective(id: "\(id)-objective", text: "Objective")],
            createdAt: day(0),
            updatedAt: updatedAt
        )
    }

    private func makeDevice(id: String) -> QuestSyncDeviceInfo {
        QuestSyncDeviceInfo(deviceId: id, deviceName: id, platform: "test")
    }

    private func day(_ offset: TimeInterval) -> Date {
        base.addingTimeInterval(offset * 86_400)
    }
}
