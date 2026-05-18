import Foundation

struct QuestSyncService {
    var fileStore: QuestSyncFileStore
    var projector: QuestSyncProjector
    var merger: QuestSyncMerger

    init(
        fileStore: QuestSyncFileStore = QuestSyncFileStore(),
        projector: QuestSyncProjector = QuestSyncProjector(),
        merger: QuestSyncMerger = QuestSyncMerger()
    ) {
        self.fileStore = fileStore
        self.projector = projector
        self.merger = merger
    }

    func readSharedEnvelopeIfPresent(at syncFileURL: URL) throws -> QuestSyncEnvelope? {
        try fileStore.readEnvelopeIfExists(from: syncFileURL)
    }

    @discardableResult
    func writeSharedEnvelopeWithBackup(
        _ envelope: QuestSyncEnvelope,
        to syncFileURL: URL,
        backupFolderURL: URL,
        sourceLabel: String? = nil
    ) throws -> QuestSyncFileStoreWriteResult {
        try fileStore.overwriteEnvelopeWithBackup(
            envelope,
            at: syncFileURL,
            backupFolderURL: backupFolderURL,
            sourceLabel: sourceLabel
        )
    }

    func performManualSync(
        localQuests: [Quest],
        device: QuestSyncDeviceInfo,
        syncFileURL: URL,
        backupFolderURL: URL,
        tombstones: [QuestSyncTombstone] = [],
        sourceLabel: String? = "manual_sync"
    ) throws -> QuestSyncManualSyncResult {
        let localEnvelope = projector.makeEnvelope(
            from: localQuests,
            device: device,
            tombstones: tombstones
        )
        let cloudEnvelope = try readSharedEnvelopeIfPresent(at: syncFileURL)
        let isFirstSync = cloudEnvelope == nil
        let cloudEnvelopeForMerge = cloudEnvelope ?? emptyCloudEnvelope(for: localEnvelope)

        let mergeResult = merger.merge(local: localEnvelope, cloud: cloudEnvelopeForMerge)
        let writeResult = try writeSharedEnvelopeWithBackup(
            mergeResult.mergedEnvelope,
            to: syncFileURL,
            backupFolderURL: backupFolderURL,
            sourceLabel: sourceLabel
        )

        return QuestSyncManualSyncResult(
            syncFileURL: writeResult.syncFileURL,
            isFirstSync: isFirstSync,
            backupURL: writeResult.backupURL,
            localEnvelope: localEnvelope,
            cloudEnvelope: cloudEnvelope,
            mergeResult: mergeResult,
            localUpdatePlans: makeLocalUpdatePlans(
                from: mergeResult.mergedEnvelope,
                localEnvelope: localEnvelope
            )
        )
    }

    private func emptyCloudEnvelope(for localEnvelope: QuestSyncEnvelope) -> QuestSyncEnvelope {
        QuestSyncEnvelope(
            schemaVersion: localEnvelope.schemaVersion,
            device: localEnvelope.device,
            updatedAt: localEnvelope.updatedAt,
            quests: [],
            tombstones: []
        )
    }

    private func makeLocalUpdatePlans(
        from mergedEnvelope: QuestSyncEnvelope,
        localEnvelope: QuestSyncEnvelope
    ) -> [QuestSyncLocalUpdatePlan] {
        let localQuestsById = Dictionary(uniqueKeysWithValues: localEnvelope.quests.map { ($0.id, $0) })
        var localQuestsByImportId: [String: QuestSyncQuest] = [:]

        for quest in localEnvelope.quests {
            guard let importId = quest.importId else { continue }
            if let existing = localQuestsByImportId[importId], existing.updatedAt >= quest.updatedAt {
                continue
            }
            localQuestsByImportId[importId] = quest
        }

        return mergedEnvelope.quests.compactMap { mergedQuest in
            let localQuest = localQuestsById[mergedQuest.id]
                ?? mergedQuest.importId.flatMap { localQuestsByImportId[$0] }

            guard let localQuest else {
                return projector.makeLocalUpdatePlan(from: mergedQuest)
            }

            guard mergedQuest.updatedAt > localQuest.updatedAt else {
                return nil
            }

            return projector.makeLocalUpdatePlan(from: mergedQuest)
        }
    }
}

struct QuestSyncManualSyncResult {
    var syncFileURL: URL
    var isFirstSync: Bool
    var backupURL: URL?
    var localEnvelope: QuestSyncEnvelope
    var cloudEnvelope: QuestSyncEnvelope?
    var mergeResult: QuestSyncMergeResult
    var localUpdatePlans: [QuestSyncLocalUpdatePlan]

    var warningNotes: [String] {
        mergeResult.warningNotes
    }

    var conflictNotes: [String] {
        mergeResult.conflictNotes
    }
}
