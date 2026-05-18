import Foundation

struct QuestSyncUpdateApplier {
    var projector: QuestSyncProjector

    init(projector: QuestSyncProjector = QuestSyncProjector()) {
        self.projector = projector
    }

    @discardableResult
    func apply(
        _ plans: [QuestSyncLocalUpdatePlan],
        tombstones: [QuestSyncTombstone] = [],
        to localQuests: inout [Quest]
    ) -> QuestSyncUpdateApplyResult {
        var result = QuestSyncUpdateApplyResult()

        for plan in plans {
            apply(plan, to: &localQuests, result: &result)
        }

        apply(tombstones: tombstones, to: &localQuests, result: &result)

        return result
    }

    @discardableResult
    func apply(
        _ syncResult: QuestSyncManualSyncResult,
        to localQuests: inout [Quest]
    ) -> QuestSyncUpdateApplyResult {
        apply(
            syncResult.localUpdatePlans,
            tombstones: syncResult.mergeResult.mergedEnvelope.tombstones,
            to: &localQuests
        )
    }

    private func apply(
        _ plan: QuestSyncLocalUpdatePlan,
        to localQuests: inout [Quest],
        result: inout QuestSyncUpdateApplyResult
    ) {
        let match = matchingQuest(for: plan, in: localQuests)

        guard let existingQuest = match.quest else {
            let newQuest = makeQuest(from: plan)
            localQuests.append(newQuest)
            result.insertedQuests.append(newQuest)
            return
        }

        if match.matchedByImportId {
            result.matchedByImportIdCount += 1
        }

        let localUpdatedAt = projector.projectedUpdatedAt(for: existingQuest).date
        guard plan.sourceUpdatedAt > localUpdatedAt else {
            result.skippedOlderPlanCount += 1
            return
        }

        update(existingQuest, from: plan)
        result.updatedQuests.append(existingQuest)
    }

    private func apply(
        tombstones: [QuestSyncTombstone],
        to localQuests: inout [Quest],
        result: inout QuestSyncUpdateApplyResult
    ) {
        guard !tombstones.isEmpty else { return }

        var indexesToDelete = Set<Int>()

        for (index, quest) in localQuests.enumerated() {
            guard let tombstone = newestMatchingTombstone(for: quest, tombstones: tombstones) else {
                continue
            }

            let localUpdatedAt = projector.projectedUpdatedAt(for: quest).date
            guard tombstone.deletedAt >= localUpdatedAt else {
                result.tombstoneConflictCount += 1
                result.warningNotes.append(
                    "Skipped tombstone for quest '\(quest.stableId)' because local state is newer than the delete marker."
                )
                continue
            }

            indexesToDelete.insert(index)
        }

        for index in indexesToDelete.sorted(by: >) {
            result.deletedQuests.append(localQuests[index])
            localQuests.remove(at: index)
        }
    }

    private func matchingQuest(
        for plan: QuestSyncLocalUpdatePlan,
        in localQuests: [Quest]
    ) -> QuestSyncUpdatePlanMatch {
        if let quest = localQuests.first(where: { $0.stableId == plan.stableId }) {
            return QuestSyncUpdatePlanMatch(quest: quest, matchedByImportId: false)
        }

        guard let importId = plan.importId,
              let quest = localQuests.first(where: { $0.importId == importId }) else {
            return QuestSyncUpdatePlanMatch(quest: nil, matchedByImportId: false)
        }

        return QuestSyncUpdatePlanMatch(quest: quest, matchedByImportId: true)
    }

    private func update(_ quest: Quest, from plan: QuestSyncLocalUpdatePlan) {
        quest.title = plan.title
        quest.questDescription = plan.questDescription
        quest.category = plan.category
        quest.tags = plan.tags
        quest.difficultyTier = plan.difficultyTier
        quest.xpBase = plan.xpBase
        quest.xpPerObjective = plan.xpPerObjective
        quest.decodedObjectives = mergedObjectives(existing: quest.decodedObjectives, incoming: plan.objectives)
        quest.statusRaw = plan.statusRaw
        quest.dueDate = plan.dueDate
        quest.dueTimeMinutes = plan.hasDueTime ? plan.dueTimeMinutes : nil
        quest.orbitStableId = plan.orbitStableId
        quest.overdueThresholdDays = plan.overdueThresholdDays
        quest.overdueEscalationDays = plan.overdueEscalationDays
        quest.urgencyRaw = plan.urgencyRaw
        quest.priorityRaw = plan.priorityRaw
        quest.template = plan.template
        quest.completedAt = plan.completedAt
        quest.lastProgressAt = plan.lastProgressAt
        quest.updatedAt = plan.sourceUpdatedAt

        if quest.importId == nil {
            quest.importId = plan.importId
        }
    }

    private func makeQuest(from plan: QuestSyncLocalUpdatePlan) -> Quest {
        Quest(
            stableId: plan.stableId,
            importId: plan.importId,
            title: plan.title,
            questDescription: plan.questDescription,
            category: plan.category,
            tags: plan.tags,
            difficultyTier: plan.difficultyTier,
            xpBase: plan.xpBase,
            xpPerObjective: plan.xpPerObjective,
            objectives: plan.objectives,
            status: QuestStatus.fromStorage(plan.statusRaw) ?? .active,
            dueDate: plan.dueDate,
            dueTimeMinutes: plan.hasDueTime ? plan.dueTimeMinutes : nil,
            orbitStableId: plan.orbitStableId,
            overdueThresholdDays: plan.overdueThresholdDays,
            overdueEscalationDays: plan.overdueEscalationDays,
            urgency: Urgency.fromStorage(plan.urgencyRaw) ?? .low,
            priority: Priority(rawValue: plan.priorityRaw) ?? .medium,
            template: plan.template,
            createdAt: plan.createdAt,
            updatedAt: plan.sourceUpdatedAt,
            completedAt: plan.completedAt,
            lastProgressAt: plan.lastProgressAt
        )
    }

    private func mergedObjectives(existing: [Objective], incoming: [Objective]) -> [Objective] {
        var existingById: [String: Objective] = [:]
        for objective in existing {
            existingById[objective.id] = objective
        }

        return incoming.map { incomingObjective in
            guard let existingObjective = existingById[incomingObjective.id] else {
                return incomingObjective
            }

            return Objective(
                id: existingObjective.id,
                text: incomingObjective.text,
                completed: incomingObjective.completed
            )
        }
    }

    private func newestMatchingTombstone(
        for quest: Quest,
        tombstones: [QuestSyncTombstone]
    ) -> QuestSyncTombstone? {
        tombstones
            .filter { tombstone in
                tombstone.questId == quest.stableId ||
                (quest.importId != nil && tombstone.importId == quest.importId)
            }
            .max { lhs, rhs in
                lhs.deletedAt < rhs.deletedAt
            }
    }
}

struct QuestSyncUpdateApplyResult {
    var insertedQuests: [Quest] = []
    var updatedQuests: [Quest] = []
    var deletedQuests: [Quest] = []
    var matchedByImportIdCount = 0
    var skippedOlderPlanCount = 0
    var tombstoneConflictCount = 0
    var warningNotes: [String] = []
}

private struct QuestSyncUpdatePlanMatch {
    var quest: Quest?
    var matchedByImportId: Bool
}
