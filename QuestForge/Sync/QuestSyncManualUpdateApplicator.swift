import Foundation
import SwiftData

struct QuestSyncManualUpdateApplicator {
    var applier: QuestSyncUpdateApplier

    init(applier: QuestSyncUpdateApplier = QuestSyncUpdateApplier()) {
        self.applier = applier
    }

    @discardableResult
    func apply(
        _ syncResult: QuestSyncManualSyncResult,
        to localQuests: [Quest],
        modelContext: ModelContext
    ) throws -> QuestSyncManualUpdateApplicationResult {
        guard syncResult.conflictNotes.isEmpty else {
            return QuestSyncManualUpdateApplicationResult(
                blockedDueToConflicts: true,
                pendingLocalUpdatePlanCount: syncResult.localUpdatePlans.count
            )
        }

        var mutableQuests = localQuests
        let applyResult = applier.apply(syncResult, to: &mutableQuests)

        for quest in applyResult.insertedQuests {
            modelContext.insert(quest)
        }

        for quest in applyResult.deletedQuests {
            modelContext.delete(quest)
        }

        if applyResult.hasChanges {
            try modelContext.save()
        }

        return QuestSyncManualUpdateApplicationResult(
            blockedDueToConflicts: false,
            pendingLocalUpdatePlanCount: syncResult.localUpdatePlans.count,
            applyResult: applyResult
        )
    }
}

struct QuestSyncManualUpdateApplicationResult: Equatable {
    var blockedDueToConflicts: Bool
    var pendingLocalUpdatePlanCount: Int
    var insertedCount: Int
    var updatedCount: Int
    var deletedCount: Int
    var matchedByImportIdCount: Int
    var skippedOlderPlanCount: Int
    var tombstoneConflictCount: Int
    var warningNotes: [String]

    init(
        blockedDueToConflicts: Bool,
        pendingLocalUpdatePlanCount: Int,
        applyResult: QuestSyncUpdateApplyResult = QuestSyncUpdateApplyResult()
    ) {
        self.blockedDueToConflicts = blockedDueToConflicts
        self.pendingLocalUpdatePlanCount = pendingLocalUpdatePlanCount
        insertedCount = applyResult.insertedQuests.count
        updatedCount = applyResult.updatedQuests.count
        deletedCount = applyResult.deletedQuests.count
        matchedByImportIdCount = applyResult.matchedByImportIdCount
        skippedOlderPlanCount = applyResult.skippedOlderPlanCount
        tombstoneConflictCount = applyResult.tombstoneConflictCount
        warningNotes = applyResult.warningNotes
    }
}

private extension QuestSyncUpdateApplyResult {
    var hasChanges: Bool {
        !insertedQuests.isEmpty || !updatedQuests.isEmpty || !deletedQuests.isEmpty
    }
}
