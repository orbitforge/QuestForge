import XCTest
@testable import QuestForge

final class QuestSyncFileStoreTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    func testWriteThenReadEnvelopeRoundTrip() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let envelope = makeEnvelope(
            quests: [makeQuest(id: "quest-1", title: "Sharpen the axe", updatedAt: day(1))],
            updatedAt: day(1)
        )
        let store = QuestSyncFileStore()

        try store.writeEnvelope(envelope, to: syncURL)
        let decoded = try store.readEnvelope(from: syncURL)

        XCTAssertEqual(decoded, envelope)
        XCTAssertTrue(store.syncFileExists(at: syncURL))
    }

    func testBackupIsCreatedBeforeOverwrite() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let backupFolder = tempFolder.appendingPathComponent("Backups")
        let originalEnvelope = makeEnvelope(
            quests: [makeQuest(id: "original", title: "Original", updatedAt: day(1))],
            updatedAt: day(1)
        )
        let replacementEnvelope = makeEnvelope(
            quests: [makeQuest(id: "replacement", title: "Replacement", updatedAt: day(2))],
            updatedAt: day(2)
        )
        let store = QuestSyncFileStore(dateProvider: { self.day(4) })

        try store.writeEnvelope(originalEnvelope, to: syncURL)
        let result = try store.overwriteEnvelopeWithBackup(
            replacementEnvelope,
            at: syncURL,
            backupFolderURL: backupFolder,
            sourceLabel: "MacBook"
        )

        let backupURL = try XCTUnwrap(result.backupURL)
        XCTAssertEqual(backupURL.lastPathComponent, "questforge_sync_2027-01-19T08-00-00Z_before_macbook.json")
        XCTAssertEqual(try store.readEnvelope(from: backupURL), originalEnvelope)
        XCTAssertEqual(try store.readEnvelope(from: syncURL), replacementEnvelope)
    }

    func testMissingSyncFileCanBeHandledAsFirstSync() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let backupFolder = tempFolder.appendingPathComponent("Backups")
        let envelope = makeEnvelope(
            quests: [makeQuest(id: "first", title: "First", updatedAt: day(1))],
            updatedAt: day(1)
        )
        let store = QuestSyncFileStore()

        XCTAssertNil(try store.readEnvelopeIfExists(from: syncURL))
        let result = try store.overwriteEnvelopeWithBackup(
            envelope,
            at: syncURL,
            backupFolderURL: backupFolder,
            sourceLabel: "MacBook"
        )

        XCTAssertNil(result.backupURL)
        XCTAssertEqual(try store.readEnvelope(from: syncURL), envelope)
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupFolder.path))
    }

    func testMalformedJSONReturnsClearError() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        try "{ definitely not sync json".data(using: .utf8)?.write(to: syncURL)
        let store = QuestSyncFileStore()

        XCTAssertThrowsError(try store.readEnvelope(from: syncURL)) { error in
            guard let fileStoreError = error as? QuestSyncFileStoreError else {
                return XCTFail("Expected QuestSyncFileStoreError, got \(error)")
            }

            switch fileStoreError {
            case let .malformedJSON(url, underlyingDescription):
                XCTAssertEqual(url, syncURL)
                XCTAssertFalse(underlyingDescription.isEmpty)
                XCTAssertTrue(fileStoreError.localizedDescription.contains("Malformed QuestSyncEnvelope JSON"))
            }
        }
    }

    func testBackupFolderIsCreatedIfMissing() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let backupFolder = tempFolder.appendingPathComponent("MissingBackups")
        let store = QuestSyncFileStore(dateProvider: { self.day(2) })

        try store.writeEnvelope(makeEnvelope(updatedAt: day(1)), to: syncURL)
        let backupURL = try store.backupExistingSyncFile(
            at: syncURL,
            to: backupFolder,
            sourceLabel: "MacBook"
        )

        XCTAssertTrue(FileManager.default.fileExists(atPath: backupFolder.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: try XCTUnwrap(backupURL).path))
    }

    func testBackupFilenameIncludesTimestampAndSafeDeviceLabel() {
        let store = QuestSyncFileStore()

        let filename = store.backupFileName(sourceLabel: "Eli's MacBook Pro / Desk", date: day(4))

        XCTAssertEqual(filename, "questforge_sync_2027-01-19T08-00-00Z_before_eli_s_macbook_pro_desk.json")
    }

    func testWriteUsesAtomicDataReplacementAndCreatesReadableFile() throws {
        let tempFolder = try makeTempFolder()
        let nestedURL = tempFolder
            .appendingPathComponent("Nested")
            .appendingPathComponent("questforge_sync.json")
        let envelope = makeEnvelope(
            quests: [makeQuest(id: "atomic", title: "Atomic", updatedAt: day(1))],
            updatedAt: day(1)
        )
        let store = QuestSyncFileStore()

        try store.writeEnvelope(envelope, to: nestedURL)

        XCTAssertEqual(try store.readEnvelope(from: nestedURL), envelope)
        XCTAssertFalse(FileManager.default.fileExists(atPath: nestedURL.path + ".tmp"))
    }

    func testServiceReadsAndWritesThroughCallerProvidedLocalURLs() throws {
        let tempFolder = try makeTempFolder()
        let syncURL = tempFolder.appendingPathComponent("questforge_sync.json")
        let backupFolder = tempFolder.appendingPathComponent("Backups")
        let service = QuestSyncService(
            fileStore: QuestSyncFileStore(dateProvider: { self.day(4) })
        )
        let envelope = makeEnvelope(updatedAt: day(1))
        let replacement = makeEnvelope(
            quests: [makeQuest(id: "service", title: "Service", updatedAt: day(2))],
            updatedAt: day(2)
        )

        XCTAssertNil(try service.readSharedEnvelopeIfPresent(at: syncURL))
        try service.writeSharedEnvelopeWithBackup(envelope, to: syncURL, backupFolderURL: backupFolder)
        let result = try service.writeSharedEnvelopeWithBackup(
            replacement,
            to: syncURL,
            backupFolderURL: backupFolder,
            sourceLabel: "Desk Mac"
        )

        XCTAssertEqual(try service.readSharedEnvelopeIfPresent(at: syncURL), replacement)
        XCTAssertEqual(result.backupURL?.lastPathComponent, "questforge_sync_2027-01-19T08-00-00Z_before_desk_mac.json")
    }

    private func makeTempFolder() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuestSyncFileStoreTests")
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        addTeardownBlock {
            try? FileManager.default.removeItem(at: url)
        }
        return url
    }

    private func makeEnvelope(
        quests: [QuestSyncQuest] = [],
        tombstones: [QuestSyncTombstone] = [],
        updatedAt: Date
    ) -> QuestSyncEnvelope {
        QuestSyncEnvelope(
            device: QuestSyncDeviceInfo(deviceId: "device-1", deviceName: "Device", platform: "test"),
            updatedAt: updatedAt,
            quests: quests,
            tombstones: tombstones
        )
    }

    private func makeQuest(id: String, title: String, updatedAt: Date) -> QuestSyncQuest {
        QuestSyncQuest(
            id: id,
            title: title,
            objectives: [QuestSyncObjective(id: "\(id)-objective", text: "Objective")],
            createdAt: day(0),
            updatedAt: updatedAt
        )
    }

    private func day(_ offset: TimeInterval) -> Date {
        base.addingTimeInterval(offset * 86_400)
    }
}
