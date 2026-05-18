import XCTest
@testable import QuestForge

final class QuestSyncProjectorTests: XCTestCase {
    private let projector = QuestSyncProjector()
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    func testAppQuestProjectsToSyncQuestWithCoreFieldsAndObjectives() {
        let quest = makeQuest(
            stableId: "quest-1",
            importId: "import-1",
            title: "Tune the forge",
            category: "Crafting",
            objectives: [
                Objective(id: "objective-1", text: "Clean anvil", completed: false),
                Objective(id: "objective-2", text: "Sort ingots", completed: true)
            ],
            lastProgressAt: day(2)
        )

        let envelope = projector.makeEnvelope(from: [quest], device: makeDevice())
        let syncQuest = envelope.quests.first

        XCTAssertEqual(envelope.quests.count, 1)
        XCTAssertEqual(syncQuest?.id, "quest-1")
        XCTAssertEqual(syncQuest?.importId, "import-1")
        XCTAssertEqual(syncQuest?.title, "Tune the forge")
        XCTAssertEqual(syncQuest?.category, "Crafting")
        XCTAssertEqual(syncQuest?.objectives.map(\.id), ["objective-1", "objective-2"])
        XCTAssertEqual(syncQuest?.objectives.map(\.text), ["Clean anvil", "Sort ingots"])
        XCTAssertEqual(envelope.updatedAt, day(2))
    }

    func testObjectiveCompletionSurvivesProjection() {
        let quest = makeQuest(
            objectives: [Objective(id: "objective-1", text: "Finish step", completed: true)],
            completedAt: day(3),
            lastProgressAt: day(3)
        )

        let syncQuest = projector.makeSyncQuest(from: quest)

        XCTAssertEqual(syncQuest.objectives.first?.completed, true)
        XCTAssertEqual(syncQuest.objectives.first?.completedAt, day(3))
        XCTAssertEqual(syncQuest.objectives.first?.updatedAt, day(3))
    }

    func testImportIdSurvivesProjectionAndLocalUpdatePlan() {
        let quest = makeQuest(stableId: "quest-1", importId: "import-1")

        let syncQuest = projector.makeSyncQuest(from: quest)
        let plan = projector.makeLocalUpdatePlan(from: syncQuest)

        XCTAssertEqual(syncQuest.importId, "import-1")
        XCTAssertEqual(plan.stableId, "quest-1")
        XCTAssertEqual(plan.importId, "import-1")
    }

    func testMissingTrueUpdatedAtFallbackIsDeterministicAndDocumented() {
        let quest = makeQuest(createdAt: day(1), lastProgressAt: day(4))
        quest.updatedAt = nil

        let firstProjection = projector.projectedUpdatedAt(for: quest)
        let secondProjection = projector.projectedUpdatedAt(for: quest)

        XCTAssertEqual(firstProjection, secondProjection)
        XCTAssertEqual(firstProjection.date, day(4))
        XCTAssertEqual(firstProjection.source, .appTimestampFallback)
        XCTAssertEqual(firstProjection.note, QuestSyncProjector.missingTrueUpdatedAtNote)
    }

    func testProjectedUpdatedAtPrefersQuestUpdatedAt() {
        let quest = makeQuest(
            createdAt: day(1),
            updatedAt: day(2),
            completedAt: day(3),
            lastProgressAt: day(4)
        )

        let projection = projector.projectedUpdatedAt(for: quest)

        XCTAssertEqual(projection.date, day(2))
        XCTAssertEqual(projection.source, QuestSyncProjectedUpdatedAtSource.questUpdatedAt)
        XCTAssertEqual(projection.note, QuestSyncProjector.questUpdatedAtNote)
    }

    func testTouchUpdatedAtSetsReliableTimestamp() {
        let quest = makeQuest(updatedAt: day(1))

        quest.touchUpdatedAt(day(5))

        XCTAssertEqual(quest.updatedAt, day(5))
    }

    func testProjectedEnvelopeCanBeMergedWithoutDuplicates() {
        let quest = makeQuest(
            stableId: "quest-1",
            importId: "import-1",
            title: "Projected quest",
            objectives: [Objective(id: "objective-1", text: "Keep identity", completed: true)],
            lastProgressAt: day(2)
        )
        let localEnvelope = projector.makeEnvelope(from: [quest], device: makeDevice(id: "local"))
        let cloudEnvelope = projector.makeEnvelope(from: [quest], device: makeDevice(id: "cloud"))

        let result = QuestSyncMerger().merge(local: localEnvelope, cloud: cloudEnvelope)

        XCTAssertEqual(result.mergedEnvelope.quests.count, 1)
        XCTAssertEqual(result.mergedEnvelope.quests.first?.id, "quest-1")
        XCTAssertEqual(result.mergedEnvelope.quests.first?.importId, "import-1")
        XCTAssertEqual(result.mergedByQuestIdCount, 1)
        XCTAssertEqual(result.addedFromLocalCount, 0)
        XCTAssertEqual(result.addedFromCloudCount, 0)
    }

    private func makeQuest(
        stableId: String = "quest-1",
        importId: String? = nil,
        title: String = "Quest",
        questDescription: String = "Description",
        category: String = "General",
        objectives: [Objective] = [],
        createdAt: Date? = nil,
        updatedAt: Date? = nil,
        completedAt: Date? = nil,
        lastProgressAt: Date? = nil
    ) -> Quest {
        Quest(
            stableId: stableId,
            importId: importId,
            title: title,
            questDescription: questDescription,
            category: category,
            tags: ["one", "two"],
            difficultyTier: 3,
            xpBase: 15,
            xpPerObjective: 5,
            objectives: objectives,
            status: completedAt == nil ? .active : .completed,
            dueDate: day(7),
            dueTimeMinutes: 9 * 60,
            hasDueTime: true,
            orbitStableId: "orbit-1",
            overdueThresholdDays: 1,
            overdueEscalationDays: 3,
            urgency: .moderate,
            priority: .high,
            template: "daily",
            createdAt: createdAt ?? day(0),
            updatedAt: updatedAt,
            completedAt: completedAt,
            lastProgressAt: lastProgressAt ?? day(1)
        )
    }

    private func makeDevice(id: String = "device-1") -> QuestSyncDeviceInfo {
        QuestSyncDeviceInfo(deviceId: id, deviceName: id, platform: "test")
    }

    private func day(_ offset: TimeInterval) -> Date {
        base.addingTimeInterval(offset * 86_400)
    }
}
