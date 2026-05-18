import XCTest
@testable import QuestForge

final class QuestSyncMergerTests: XCTestCase {
    private let merger = QuestSyncMerger()
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    func testIdenticalLocalAndCloudProducesNoDuplicates() {
        let quest = makeQuest(id: "quest-1", title: "Pay the blacksmith", updatedAt: day(1))
        let result = merger.merge(
            local: makeEnvelope(quests: [quest], updatedAt: day(1), deviceId: "local"),
            cloud: makeEnvelope(quests: [quest], updatedAt: day(1), deviceId: "cloud")
        )

        XCTAssertEqual(result.mergedEnvelope.quests.count, 1)
        XCTAssertEqual(result.mergedEnvelope.quests.first?.id, "quest-1")
        XCTAssertEqual(result.mergedByQuestIdCount, 1)
        XCTAssertEqual(result.addedFromLocalCount, 0)
        XCTAssertEqual(result.addedFromCloudCount, 0)
    }

    func testCloudNewQuestIsIncluded() {
        let result = merger.merge(
            local: makeEnvelope(quests: [], updatedAt: day(1), deviceId: "local"),
            cloud: makeEnvelope(
                quests: [makeQuest(id: "cloud-new", title: "Cloud quest", updatedAt: day(2))],
                updatedAt: day(2),
                deviceId: "cloud"
            )
        )

        XCTAssertEqual(result.mergedEnvelope.quests.map(\.id), ["cloud-new"])
        XCTAssertEqual(result.addedFromCloudCount, 1)
    }

    func testLocalNewQuestIsIncluded() {
        let result = merger.merge(
            local: makeEnvelope(
                quests: [makeQuest(id: "local-new", title: "Local quest", updatedAt: day(2))],
                updatedAt: day(2),
                deviceId: "local"
            ),
            cloud: makeEnvelope(quests: [], updatedAt: day(1), deviceId: "cloud")
        )

        XCTAssertEqual(result.mergedEnvelope.quests.map(\.id), ["local-new"])
        XCTAssertEqual(result.addedFromLocalCount, 1)
    }

    func testSameImportIdWithDifferentLocalIdMergesAsOneQuest() {
        let localQuest = makeQuest(id: "local-id", importId: "import-1", title: "Local", updatedAt: day(3))
        let cloudQuest = makeQuest(id: "cloud-id", importId: "import-1", title: "Cloud", updatedAt: day(2))

        let result = merger.merge(
            local: makeEnvelope(quests: [localQuest], updatedAt: day(3), deviceId: "local"),
            cloud: makeEnvelope(quests: [cloudQuest], updatedAt: day(2), deviceId: "cloud")
        )

        XCTAssertEqual(result.mergedEnvelope.quests.count, 1)
        XCTAssertEqual(result.mergedEnvelope.quests.first?.id, "local-id")
        XCTAssertEqual(result.mergedEnvelope.quests.first?.title, "Local")
        XCTAssertEqual(result.mergedByImportIdCount, 1)
        XCTAssertTrue(result.hasWarnings)
    }

    func testNewerLocalTitleAndStatusBeatOlderCloud() {
        let localQuest = makeQuest(id: "quest-1", title: "New title", status: "completed", updatedAt: day(3))
        let cloudQuest = makeQuest(id: "quest-1", title: "Old title", status: "active", updatedAt: day(1))

        let result = merger.merge(
            local: makeEnvelope(quests: [localQuest], updatedAt: day(3), deviceId: "local"),
            cloud: makeEnvelope(quests: [cloudQuest], updatedAt: day(1), deviceId: "cloud")
        )

        XCTAssertEqual(result.mergedEnvelope.quests.first?.title, "New title")
        XCTAssertEqual(result.mergedEnvelope.quests.first?.status, "completed")
    }

    func testNewerCloudDueDateBeatsOlderLocal() {
        let localQuest = makeQuest(id: "quest-1", title: "Quest", dueDate: day(5), updatedAt: day(1))
        let cloudQuest = makeQuest(id: "quest-1", title: "Quest", dueDate: day(10), updatedAt: day(4))

        let result = merger.merge(
            local: makeEnvelope(quests: [localQuest], updatedAt: day(1), deviceId: "local"),
            cloud: makeEnvelope(quests: [cloudQuest], updatedAt: day(4), deviceId: "cloud")
        )

        XCTAssertEqual(result.mergedEnvelope.quests.first?.dueDate, day(10))
    }

    func testCompletedObjectiveDoesNotRegressFromOlderIncompleteObjective() {
        let completed = QuestSyncObjective(
            id: "objective-1",
            text: "Sharpen blade",
            completed: true,
            updatedAt: day(3),
            completedAt: day(3)
        )
        let staleIncomplete = QuestSyncObjective(
            id: "objective-1",
            text: "Sharpen blade",
            completed: false,
            updatedAt: day(1)
        )
        let localQuest = makeQuest(id: "quest-1", title: "Quest", objectives: [completed], updatedAt: day(3))
        let cloudQuest = makeQuest(id: "quest-1", title: "Quest", objectives: [staleIncomplete], updatedAt: day(1))

        let result = merger.merge(
            local: makeEnvelope(quests: [localQuest], updatedAt: day(3), deviceId: "local"),
            cloud: makeEnvelope(quests: [cloudQuest], updatedAt: day(1), deviceId: "cloud")
        )

        XCTAssertEqual(result.mergedEnvelope.quests.first?.objectives.first?.completed, true)
        XCTAssertEqual(result.mergedEnvelope.quests.first?.objectives.first?.completedAt, day(3))
    }

    func testTombstonePreventsOlderQuestResurrection() {
        let oldCloudQuest = makeQuest(id: "deleted-quest", title: "Deleted", updatedAt: day(1))
        let tombstone = QuestSyncTombstone(questId: "deleted-quest", deletedAt: day(2), deletedByDeviceId: "local")

        let result = merger.merge(
            local: makeEnvelope(quests: [], tombstones: [tombstone], updatedAt: day(2), deviceId: "local"),
            cloud: makeEnvelope(quests: [oldCloudQuest], updatedAt: day(1), deviceId: "cloud")
        )

        XCTAssertTrue(result.mergedEnvelope.quests.isEmpty)
        XCTAssertEqual(result.tombstoneSuppressedQuestCount, 1)
        XCTAssertEqual(result.mergedEnvelope.tombstones, [tombstone])
    }

    func testNewerEditAfterTombstoneIsKeptAndFlaggedAsConflict() {
        let resurrectedWithNewEdit = makeQuest(id: "quest-1", title: "Edited after delete", updatedAt: day(4))
        let tombstone = QuestSyncTombstone(questId: "quest-1", deletedAt: day(2), deletedByDeviceId: "cloud")

        let result = merger.merge(
            local: makeEnvelope(quests: [resurrectedWithNewEdit], updatedAt: day(4), deviceId: "local"),
            cloud: makeEnvelope(quests: [], tombstones: [tombstone], updatedAt: day(2), deviceId: "cloud")
        )

        XCTAssertEqual(result.mergedEnvelope.quests.first?.id, "quest-1")
        XCTAssertTrue(result.hasConflicts)
    }

    private func makeEnvelope(
        quests: [QuestSyncQuest],
        tombstones: [QuestSyncTombstone] = [],
        updatedAt: Date,
        deviceId: String
    ) -> QuestSyncEnvelope {
        QuestSyncEnvelope(
            device: QuestSyncDeviceInfo(deviceId: deviceId, deviceName: deviceId, platform: "test"),
            updatedAt: updatedAt,
            quests: quests,
            tombstones: tombstones
        )
    }

    private func makeQuest(
        id: String,
        importId: String? = nil,
        title: String,
        status: String = "active",
        dueDate: Date? = nil,
        objectives: [QuestSyncObjective] = [],
        updatedAt: Date
    ) -> QuestSyncQuest {
        QuestSyncQuest(
            id: id,
            importId: importId,
            title: title,
            objectives: objectives,
            status: status,
            dueDate: dueDate,
            createdAt: day(0),
            updatedAt: updatedAt
        )
    }

    private func day(_ offset: TimeInterval) -> Date {
        base.addingTimeInterval(offset * 86_400)
    }
}
