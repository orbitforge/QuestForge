import SwiftData
import XCTest
@testable import QuestForge

@MainActor
final class QuestSyncManualUpdateApplicatorTests: XCTestCase {
    private let applicator = QuestSyncManualUpdateApplicator()
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    func testCloudOnlyQuestIsInsertedIntoSwiftData() throws {
        let context = try makeContext()
        let result = makeSyncResult(
            plans: [
                makePlan(stableId: "cloud-only", importId: "import-1", title: "Cloud only", sourceUpdatedAt: day(3))
            ]
        )

        let applicationResult = try applicator.apply(result, to: [], modelContext: context)
        let quests = try fetchQuests(in: context)

        XCTAssertFalse(applicationResult.blockedDueToConflicts)
        XCTAssertEqual(applicationResult.insertedCount, 1)
        XCTAssertEqual(quests.map(\.stableId), ["cloud-only"])
        XCTAssertEqual(quests.first?.title, "Cloud only")
        XCTAssertEqual(quests.first?.importId, "import-1")
    }

    func testNewerPlanUpdatesExistingSwiftDataQuest() throws {
        let context = try makeContext()
        let localQuest = makeQuest(stableId: "quest-1", title: "Old", updatedAt: day(1))
        context.insert(localQuest)
        try context.save()
        let result = makeSyncResult(
            plans: [
                makePlan(stableId: "quest-1", title: "New", sourceUpdatedAt: day(3))
            ]
        )

        let applicationResult = try applicator.apply(result, to: try fetchQuests(in: context), modelContext: context)
        let quests = try fetchQuests(in: context)

        XCTAssertEqual(applicationResult.updatedCount, 1)
        XCTAssertEqual(quests.count, 1)
        XCTAssertEqual(quests.first?.title, "New")
        XCTAssertEqual(quests.first?.updatedAt, day(3))
    }

    func testTombstoneDeletesOlderSwiftDataQuest() throws {
        let context = try makeContext()
        let localQuest = makeQuest(stableId: "deleted", title: "Deleted", updatedAt: day(1))
        context.insert(localQuest)
        try context.save()
        let result = makeSyncResult(
            tombstones: [
                QuestSyncTombstone(questId: "deleted", deletedAt: day(3), deletedByDeviceId: "cloud")
            ]
        )

        let applicationResult = try applicator.apply(result, to: try fetchQuests(in: context), modelContext: context)

        XCTAssertEqual(applicationResult.deletedCount, 1)
        XCTAssertTrue(try fetchQuests(in: context).isEmpty)
    }

    func testConflictNotesBlockSwiftDataMutation() throws {
        let context = try makeContext()
        let localQuest = makeQuest(stableId: "quest-1", title: "Local", updatedAt: day(1))
        context.insert(localQuest)
        try context.save()
        let result = makeSyncResult(
            plans: [
                makePlan(stableId: "quest-1", title: "Cloud", sourceUpdatedAt: day(3))
            ],
            conflictNotes: ["Conflict should block application."]
        )

        let applicationResult = try applicator.apply(result, to: try fetchQuests(in: context), modelContext: context)
        let quests = try fetchQuests(in: context)

        XCTAssertTrue(applicationResult.blockedDueToConflicts)
        XCTAssertEqual(applicationResult.pendingLocalUpdatePlanCount, 1)
        XCTAssertEqual(applicationResult.updatedCount, 0)
        XCTAssertEqual(quests.count, 1)
        XCTAssertEqual(quests.first?.title, "Local")
    }

    func testImportIdMatchAvoidsDuplicateInsert() throws {
        let context = try makeContext()
        let localQuest = makeQuest(
            stableId: "local-id",
            importId: "shared-import",
            title: "Local",
            updatedAt: day(1)
        )
        context.insert(localQuest)
        try context.save()
        let result = makeSyncResult(
            plans: [
                makePlan(
                    stableId: "cloud-id",
                    importId: "shared-import",
                    title: "Cloud",
                    sourceUpdatedAt: day(3)
                )
            ]
        )

        let applicationResult = try applicator.apply(result, to: try fetchQuests(in: context), modelContext: context)
        let quests = try fetchQuests(in: context)

        XCTAssertEqual(applicationResult.insertedCount, 0)
        XCTAssertEqual(applicationResult.updatedCount, 1)
        XCTAssertEqual(applicationResult.matchedByImportIdCount, 1)
        XCTAssertEqual(quests.count, 1)
        XCTAssertEqual(quests.first?.stableId, "local-id")
        XCTAssertEqual(quests.first?.title, "Cloud")
    }

    private func makeContext() throws -> ModelContext {
        let schema = Schema([
            Quest.self,
            LegendEntry.self,
            Orbit.self
        ])
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: true,
            cloudKitDatabase: .none
        )
        let container = try ModelContainer(for: schema, configurations: [configuration])
        return ModelContext(container)
    }

    private func fetchQuests(in context: ModelContext) throws -> [Quest] {
        try context.fetch(FetchDescriptor<Quest>(sortBy: [SortDescriptor(\Quest.createdAt)]))
    }

    private func makeQuest(
        stableId: String,
        importId: String? = nil,
        title: String,
        updatedAt: Date
    ) -> Quest {
        Quest(
            stableId: stableId,
            importId: importId,
            title: title,
            objectives: [Objective(id: "\(stableId)-objective", text: "Step")],
            createdAt: day(0),
            updatedAt: updatedAt,
            lastProgressAt: updatedAt
        )
    }

    private func makePlan(
        stableId: String,
        importId: String? = nil,
        title: String,
        sourceUpdatedAt: Date
    ) -> QuestSyncLocalUpdatePlan {
        QuestSyncLocalUpdatePlan(
            stableId: stableId,
            importId: importId,
            title: title,
            questDescription: "Description",
            category: "General",
            tags: ["sync"],
            difficultyTier: 2,
            xpBase: 20,
            xpPerObjective: 10,
            objectives: [Objective(id: "\(stableId)-objective", text: "Step")],
            statusRaw: QuestStatus.active.rawValue,
            dueDate: nil,
            dueTimeMinutes: nil,
            hasDueTime: false,
            orbitStableId: nil,
            overdueThresholdDays: nil,
            overdueEscalationDays: nil,
            urgencyRaw: Urgency.low.rawValue,
            priorityRaw: Priority.medium.rawValue,
            template: nil,
            createdAt: day(0),
            completedAt: nil,
            lastProgressAt: sourceUpdatedAt,
            sourceUpdatedAt: sourceUpdatedAt
        )
    }

    private func makeSyncResult(
        plans: [QuestSyncLocalUpdatePlan] = [],
        tombstones: [QuestSyncTombstone] = [],
        conflictNotes: [String] = []
    ) -> QuestSyncManualSyncResult {
        QuestSyncManualSyncResult(
            syncFileURL: URL(fileURLWithPath: "/tmp/questforge_sync.json"),
            isFirstSync: false,
            backupURL: nil,
            localEnvelope: makeEnvelope(quests: [], tombstones: [], updatedAt: day(1)),
            cloudEnvelope: nil,
            mergeResult: QuestSyncMergeResult(
                mergedEnvelope: makeEnvelope(quests: [], tombstones: tombstones, updatedAt: day(3)),
                localQuestCount: 0,
                cloudQuestCount: plans.count,
                mergedQuestCount: plans.count,
                addedFromLocalCount: 0,
                addedFromCloudCount: plans.count,
                mergedByQuestIdCount: 0,
                mergedByImportIdCount: 0,
                tombstoneSuppressedQuestCount: tombstones.count,
                mergedTombstoneCount: tombstones.count,
                warningNotes: [],
                conflictNotes: conflictNotes
            ),
            localUpdatePlans: plans
        )
    }

    private func makeEnvelope(
        quests: [QuestSyncQuest],
        tombstones: [QuestSyncTombstone],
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
