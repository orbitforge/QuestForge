import Foundation

struct QuestSyncProjector {
    static let questUpdatedAtNote = "Quest.updatedAt"
    static let missingTrueUpdatedAtNote = "Quest.updatedAt is missing; projection uses the newest available app timestamp from lastProgressAt, completedAt, and createdAt as a deterministic fallback."

    var emptyEnvelopeUpdatedAt: Date

    init(emptyEnvelopeUpdatedAt: Date = Date(timeIntervalSince1970: 0)) {
        self.emptyEnvelopeUpdatedAt = emptyEnvelopeUpdatedAt
    }

    func makeEnvelope(
        from quests: [Quest],
        device: QuestSyncDeviceInfo,
        tombstones: [QuestSyncTombstone] = []
    ) -> QuestSyncEnvelope {
        let syncQuests = quests.map(makeSyncQuest(from:))
        let envelopeUpdatedAt = syncQuests.map(\.updatedAt).max()
            ?? tombstones.map(\.deletedAt).max()
            ?? emptyEnvelopeUpdatedAt

        return QuestSyncEnvelope(
            device: device,
            updatedAt: envelopeUpdatedAt,
            quests: syncQuests,
            tombstones: tombstones
        )
    }

    func makeSyncQuest(from quest: Quest) -> QuestSyncQuest {
        let projectedUpdatedAt = projectedUpdatedAt(for: quest)

        return QuestSyncQuest(
            id: quest.stableId,
            importId: quest.importId,
            title: quest.title,
            questDescription: quest.questDescription,
            category: quest.category,
            tags: quest.tags,
            difficultyTier: quest.difficultyTier,
            xpBase: quest.xpBase,
            xpPerObjective: quest.xpPerObjective,
            objectives: quest.decodedObjectives.map {
                makeSyncObjective(
                    from: $0,
                    questUpdatedAt: projectedUpdatedAt.date,
                    questCompletedAt: quest.completedAt
                )
            },
            status: quest.statusRaw,
            dueDate: quest.dueDate,
            dueTimeMinutes: quest.dueTimeMinutes,
            hasDueTime: quest.hasDueTime,
            orbitStableId: quest.orbitStableId,
            overdueThresholdDays: quest.overdueThresholdDays,
            overdueEscalationDays: quest.overdueEscalationDays,
            urgency: quest.urgencyRaw,
            priority: quest.priorityRaw,
            template: quest.template,
            createdAt: quest.createdAt,
            updatedAt: projectedUpdatedAt.date,
            completedAt: quest.completedAt,
            lastProgressAt: quest.lastProgressAt
        )
    }

    func makeLocalUpdatePlan(from syncQuest: QuestSyncQuest) -> QuestSyncLocalUpdatePlan {
        QuestSyncLocalUpdatePlan(
            stableId: syncQuest.id,
            importId: syncQuest.importId,
            title: syncQuest.title,
            questDescription: syncQuest.questDescription,
            category: syncQuest.category,
            tags: syncQuest.tags,
            difficultyTier: syncQuest.difficultyTier,
            xpBase: syncQuest.xpBase,
            xpPerObjective: syncQuest.xpPerObjective,
            objectives: syncQuest.objectives.map {
                Objective(id: $0.id ?? UUID().uuidString, text: $0.text, completed: $0.completed)
            },
            statusRaw: syncQuest.status,
            dueDate: syncQuest.dueDate,
            dueTimeMinutes: syncQuest.dueTimeMinutes,
            hasDueTime: syncQuest.hasDueTime,
            orbitStableId: syncQuest.orbitStableId,
            overdueThresholdDays: syncQuest.overdueThresholdDays,
            overdueEscalationDays: syncQuest.overdueEscalationDays,
            urgencyRaw: syncQuest.urgency,
            priorityRaw: syncQuest.priority,
            template: syncQuest.template,
            createdAt: syncQuest.createdAt,
            completedAt: syncQuest.completedAt,
            lastProgressAt: syncQuest.lastProgressAt ?? syncQuest.updatedAt,
            sourceUpdatedAt: syncQuest.updatedAt
        )
    }

    func projectedUpdatedAt(for quest: Quest) -> QuestSyncProjectedUpdatedAt {
        if let updatedAt = quest.updatedAt {
            return QuestSyncProjectedUpdatedAt(
                date: updatedAt,
                source: .questUpdatedAt,
                note: Self.questUpdatedAtNote
            )
        }

        return QuestSyncProjectedUpdatedAt(
            date: quest.fallbackUpdatedAt,
            source: .appTimestampFallback,
            note: Self.missingTrueUpdatedAtNote
        )
    }

    private func makeSyncObjective(
        from objective: Objective,
        questUpdatedAt: Date,
        questCompletedAt: Date?
    ) -> QuestSyncObjective {
        QuestSyncObjective(
            id: objective.id,
            text: objective.text,
            completed: objective.completed,
            updatedAt: questUpdatedAt,
            completedAt: objective.completed ? (questCompletedAt ?? questUpdatedAt) : nil
        )
    }
}

struct QuestSyncProjectedUpdatedAt: Equatable {
    var date: Date
    var source: QuestSyncProjectedUpdatedAtSource
    var note: String
}

enum QuestSyncProjectedUpdatedAtSource: Equatable {
    case questUpdatedAt
    case appTimestampFallback
}

struct QuestSyncLocalUpdatePlan {
    var stableId: String
    var importId: String?
    var title: String
    var questDescription: String
    var category: String
    var tags: [String]
    var difficultyTier: Int
    var xpBase: Int
    var xpPerObjective: Int
    var objectives: [Objective]
    var statusRaw: String
    var dueDate: Date?
    var dueTimeMinutes: Int?
    var hasDueTime: Bool
    var orbitStableId: String?
    var overdueThresholdDays: Int?
    var overdueEscalationDays: Int?
    var urgencyRaw: String
    var priorityRaw: Int
    var template: String?
    var createdAt: Date
    var completedAt: Date?
    var lastProgressAt: Date
    var sourceUpdatedAt: Date
}
