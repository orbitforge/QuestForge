import XCTest
@testable import QuestForge

final class QuestSyncUpdateApplierTests: XCTestCase {
    private let applier = QuestSyncUpdateApplier()
    private let projector = QuestSyncProjector()
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    func testCloudOnlyQuestBecomesLocalQuest() {
        var localQuests: [Quest] = []
        let plan = makePlan(
            stableId: "cloud-only",
            importId: "import-1",
            title: "Cloud only",
            objectives: [Objective(id: "objective-1", text: "Arrive", completed: false)],
            sourceUpdatedAt: day(3)
        )

        let result = applier.apply([plan], to: &localQuests)

        XCTAssertEqual(localQuests.count, 1)
        XCTAssertEqual(localQuests.first?.stableId, "cloud-only")
        XCTAssertEqual(localQuests.first?.importId, "import-1")
        XCTAssertEqual(localQuests.first?.title, "Cloud only")
        XCTAssertEqual(localQuests.first?.decodedObjectives.map(\.id), ["objective-1"])
        XCTAssertEqual(localQuests.first?.updatedAt, day(3))
        XCTAssertEqual(result.insertedQuests.map(\.stableId), ["cloud-only"])
    }

    func testExistingQuestUpdatesTitleStatusAndDueFields() {
        let localQuest = makeQuest(
            stableId: "quest-1",
            title: "Old title",
            status: .active,
            dueDate: day(2),
            dueTimeMinutes: nil,
            lastProgressAt: day(1)
        )
        var localQuests = [localQuest]
        let plan = makePlan(
            stableId: "quest-1",
            title: "New title",
            statusRaw: QuestStatus.completed.rawValue,
            dueDate: day(7),
            dueTimeMinutes: 9 * 60,
            hasDueTime: true,
            completedAt: day(4),
            lastProgressAt: day(4),
            sourceUpdatedAt: day(4)
        )

        let result = applier.apply([plan], to: &localQuests)

        XCTAssertEqual(localQuests.count, 1)
        XCTAssertEqual(localQuest.title, "New title")
        XCTAssertEqual(localQuest.status, .completed)
        XCTAssertEqual(localQuest.dueDate, day(7))
        XCTAssertEqual(localQuest.dueTimeMinutes, 9 * 60)
        XCTAssertEqual(localQuest.completedAt, day(4))
        XCTAssertEqual(localQuest.updatedAt, day(4))
        XCTAssertEqual(result.updatedQuests.map(\.stableId), ["quest-1"])
    }

    func testDuplicateImportIdDoesNotCreateDuplicateQuest() {
        let localQuest = makeQuest(
            stableId: "local-id",
            importId: "shared-import",
            title: "Local",
            lastProgressAt: day(1)
        )
        var localQuests = [localQuest]
        let plan = makePlan(
            stableId: "cloud-id",
            importId: "shared-import",
            title: "Cloud update",
            lastProgressAt: day(3),
            sourceUpdatedAt: day(3)
        )

        let result = applier.apply([plan], to: &localQuests)

        XCTAssertEqual(localQuests.count, 1)
        XCTAssertEqual(localQuest.stableId, "local-id")
        XCTAssertEqual(localQuest.importId, "shared-import")
        XCTAssertEqual(localQuest.title, "Cloud update")
        XCTAssertTrue(result.insertedQuests.isEmpty)
        XCTAssertEqual(result.matchedByImportIdCount, 1)
    }

    func testObjectiveCompletionIsApplied() {
        let localQuest = makeQuest(
            stableId: "quest-1",
            objectives: [Objective(id: "objective-1", text: "Step", completed: false)],
            lastProgressAt: day(1)
        )
        var localQuests = [localQuest]
        let plan = makePlan(
            stableId: "quest-1",
            objectives: [Objective(id: "objective-1", text: "Step", completed: true)],
            lastProgressAt: day(2),
            sourceUpdatedAt: day(2)
        )

        applier.apply([plan], to: &localQuests)

        XCTAssertEqual(localQuest.decodedObjectives.first?.completed, true)
    }

    func testObjectiveIdsArePreservedWhenTextChanges() {
        let localQuest = makeQuest(
            stableId: "quest-1",
            objectives: [Objective(id: "objective-1", text: "Old text", completed: false)],
            lastProgressAt: day(1)
        )
        var localQuests = [localQuest]
        let plan = makePlan(
            stableId: "quest-1",
            objectives: [Objective(id: "objective-1", text: "New text", completed: true)],
            lastProgressAt: day(3),
            sourceUpdatedAt: day(3)
        )

        applier.apply([plan], to: &localQuests)

        XCTAssertEqual(localQuest.decodedObjectives.map(\.id), ["objective-1"])
        XCTAssertEqual(localQuest.decodedObjectives.map(\.text), ["New text"])
        XCTAssertEqual(localQuest.decodedObjectives.map(\.completed), [true])
    }

    func testTombstoneDeletesOlderLocalQuestDeterministically() {
        let localQuest = makeQuest(stableId: "quest-1", lastProgressAt: day(1))
        var localQuests = [localQuest]
        let tombstone = QuestSyncTombstone(
            questId: "quest-1",
            deletedAt: day(3),
            deletedByDeviceId: "cloud"
        )

        let result = applier.apply([], tombstones: [tombstone], to: &localQuests)

        XCTAssertTrue(localQuests.isEmpty)
        XCTAssertEqual(result.deletedQuests.map(\.stableId), ["quest-1"])
    }

    func testOlderTombstoneDoesNotDeleteNewerLocalQuest() {
        let localQuest = makeQuest(stableId: "quest-1", lastProgressAt: day(5))
        var localQuests = [localQuest]
        let tombstone = QuestSyncTombstone(
            questId: "quest-1",
            deletedAt: day(3),
            deletedByDeviceId: "cloud"
        )

        let result = applier.apply([], tombstones: [tombstone], to: &localQuests)

        XCTAssertEqual(localQuests.map(\.stableId), ["quest-1"])
        XCTAssertTrue(result.deletedQuests.isEmpty)
        XCTAssertEqual(result.tombstoneConflictCount, 1)
    }

    func testOlderUpdatePlanDoesNotOverwriteNewerLocalState() {
        let localQuest = makeQuest(
            stableId: "quest-1",
            title: "Newer local",
            lastProgressAt: day(5)
        )
        var localQuests = [localQuest]
        let plan = makePlan(
            stableId: "quest-1",
            title: "Older cloud",
            lastProgressAt: day(2),
            sourceUpdatedAt: day(2)
        )

        let result = applier.apply([plan], to: &localQuests)

        XCTAssertEqual(localQuest.title, "Newer local")
        XCTAssertTrue(result.updatedQuests.isEmpty)
        XCTAssertEqual(result.skippedOlderPlanCount, 1)
    }

    func testAppliesManualSyncResultPlansAndTombstonesTogether() {
        let localQuest = makeQuest(stableId: "deleted", lastProgressAt: day(1))
        var localQuests = [localQuest]
        let tombstone = QuestSyncTombstone(questId: "deleted", deletedAt: day(3))
        let syncResult = QuestSyncManualSyncResult(
            syncFileURL: URL(fileURLWithPath: "/tmp/questforge_sync.json"),
            isFirstSync: false,
            backupURL: nil,
            localEnvelope: makeEnvelope(quests: [projector.makeSyncQuest(from: localQuest)], updatedAt: day(1)),
            cloudEnvelope: nil,
            mergeResult: QuestSyncMergeResult(
                mergedEnvelope: makeEnvelope(quests: [], tombstones: [tombstone], updatedAt: day(3)),
                localQuestCount: 1,
                cloudQuestCount: 0,
                mergedQuestCount: 0,
                addedFromLocalCount: 0,
                addedFromCloudCount: 0,
                mergedByQuestIdCount: 0,
                mergedByImportIdCount: 0,
                tombstoneSuppressedQuestCount: 1,
                mergedTombstoneCount: 1,
                warningNotes: [],
                conflictNotes: []
            ),
            localUpdatePlans: []
        )

        let result = applier.apply(syncResult, to: &localQuests)

        XCTAssertTrue(localQuests.isEmpty)
        XCTAssertEqual(result.deletedQuests.map(\.stableId), ["deleted"])
    }

    private func makeQuest(
        stableId: String,
        importId: String? = nil,
        title: String = "Quest",
        status: QuestStatus = .active,
        dueDate: Date? = nil,
        dueTimeMinutes: Int? = nil,
        objectives: [Objective] = [],
        createdAt: Date? = nil,
        completedAt: Date? = nil,
        lastProgressAt: Date? = nil
    ) -> Quest {
        Quest(
            stableId: stableId,
            importId: importId,
            title: title,
            objectives: objectives,
            status: status,
            dueDate: dueDate,
            dueTimeMinutes: dueTimeMinutes,
            hasDueTime: dueTimeMinutes != nil,
            createdAt: createdAt ?? day(0),
            completedAt: completedAt,
            lastProgressAt: lastProgressAt ?? day(1)
        )
    }

    private func makePlan(
        stableId: String,
        importId: String? = nil,
        title: String = "Quest",
        questDescription: String = "Description",
        category: String = "General",
        tags: [String] = ["sync"],
        difficultyTier: Int = 3,
        xpBase: Int = 20,
        xpPerObjective: Int = 10,
        objectives: [Objective] = [],
        statusRaw: String = QuestStatus.active.rawValue,
        dueDate: Date? = nil,
        dueTimeMinutes: Int? = nil,
        hasDueTime: Bool = false,
        orbitStableId: String? = nil,
        overdueThresholdDays: Int? = nil,
        overdueEscalationDays: Int? = nil,
        urgencyRaw: String = Urgency.low.rawValue,
        priorityRaw: Int = Priority.medium.rawValue,
        template: String? = nil,
        createdAt: Date? = nil,
        completedAt: Date? = nil,
        lastProgressAt: Date? = nil,
        sourceUpdatedAt: Date
    ) -> QuestSyncLocalUpdatePlan {
        QuestSyncLocalUpdatePlan(
            stableId: stableId,
            importId: importId,
            title: title,
            questDescription: questDescription,
            category: category,
            tags: tags,
            difficultyTier: difficultyTier,
            xpBase: xpBase,
            xpPerObjective: xpPerObjective,
            objectives: objectives,
            statusRaw: statusRaw,
            dueDate: dueDate,
            dueTimeMinutes: dueTimeMinutes,
            hasDueTime: hasDueTime,
            orbitStableId: orbitStableId,
            overdueThresholdDays: overdueThresholdDays,
            overdueEscalationDays: overdueEscalationDays,
            urgencyRaw: urgencyRaw,
            priorityRaw: priorityRaw,
            template: template,
            createdAt: createdAt ?? day(0),
            completedAt: completedAt,
            lastProgressAt: lastProgressAt ?? sourceUpdatedAt,
            sourceUpdatedAt: sourceUpdatedAt
        )
    }

    private func makeEnvelope(
        quests: [QuestSyncQuest],
        tombstones: [QuestSyncTombstone] = [],
        updatedAt: Date
    ) -> QuestSyncEnvelope {
        QuestSyncEnvelope(
            device: QuestSyncDeviceInfo(deviceId: "device", deviceName: "Device", platform: "test"),
            updatedAt: updatedAt,
            quests: quests,
            tombstones: tombstones
        )
    }

    private func day(_ offset: TimeInterval) -> Date {
        base.addingTimeInterval(offset * 86_400)
    }
}
