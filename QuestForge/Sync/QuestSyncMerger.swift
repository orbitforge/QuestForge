import Foundation

struct QuestSyncMerger {
    func merge(local localEnvelope: QuestSyncEnvelope, cloud cloudEnvelope: QuestSyncEnvelope) -> QuestSyncMergeResult {
        var context = MergeContext(
            localQuestCount: localEnvelope.quests.count,
            cloudQuestCount: cloudEnvelope.quests.count
        )
        let localQuests = normalizedQuests(localEnvelope.quests, source: .local, context: &context)
        let cloudQuests = normalizedQuests(cloudEnvelope.quests, source: .cloud, context: &context)
        let tombstones = mergedTombstones(localEnvelope.tombstones + cloudEnvelope.tombstones)

        let cloudQuestsById = Dictionary(uniqueKeysWithValues: cloudQuests.map { ($0.id, $0) })
        var cloudIdsUsed = Set<String>()
        var mergedQuests: [QuestSyncQuest] = []

        for localQuest in localQuests {
            if let cloudQuest = cloudQuestsById[localQuest.id] {
                cloudIdsUsed.insert(cloudQuest.id)
                context.mergedByQuestIdCount += 1
                appendIfNotDeleted(
                    mergeQuest(localQuest, cloudQuest, context: &context),
                    tombstones: tombstones,
                    context: &context,
                    mergedQuests: &mergedQuests
                )
                continue
            }

            if let importId = localQuest.importId,
               let cloudQuest = firstUnusedQuest(in: cloudQuests, matchingImportId: importId, excluding: cloudIdsUsed) {
                cloudIdsUsed.insert(cloudQuest.id)
                context.mergedByImportIdCount += 1
                context.warningNotes.append(
                    "Matched quests by importId '\(importId)' because quest ids differ: local '\(localQuest.id)', cloud '\(cloudQuest.id)'."
                )
                appendIfNotDeleted(
                    mergeQuest(localQuest, cloudQuest, context: &context),
                    tombstones: tombstones,
                    context: &context,
                    mergedQuests: &mergedQuests
                )
                continue
            }

            context.addedFromLocalCount += 1
            appendIfNotDeleted(localQuest, tombstones: tombstones, context: &context, mergedQuests: &mergedQuests)
        }

        for cloudQuest in cloudQuests where !cloudIdsUsed.contains(cloudQuest.id) {
            context.addedFromCloudCount += 1
            appendIfNotDeleted(cloudQuest, tombstones: tombstones, context: &context, mergedQuests: &mergedQuests)
        }

        recordTitleOnlyWarnings(for: mergedQuests, context: &context)

        let mergedEnvelope = QuestSyncEnvelope(
            schemaVersion: max(localEnvelope.schemaVersion, cloudEnvelope.schemaVersion),
            device: localEnvelope.updatedAt >= cloudEnvelope.updatedAt ? localEnvelope.device : cloudEnvelope.device,
            updatedAt: max(localEnvelope.updatedAt, cloudEnvelope.updatedAt),
            quests: mergedQuests.sorted { lhs, rhs in
                if lhs.updatedAt == rhs.updatedAt {
                    return lhs.id < rhs.id
                }
                return lhs.updatedAt > rhs.updatedAt
            },
            tombstones: tombstones.sorted { lhs, rhs in
                if lhs.deletedAt == rhs.deletedAt {
                    return tombstoneSortKey(lhs) < tombstoneSortKey(rhs)
                }
                return lhs.deletedAt > rhs.deletedAt
            }
        )

        return QuestSyncMergeResult(
            mergedEnvelope: mergedEnvelope,
            localQuestCount: context.localQuestCount,
            cloudQuestCount: context.cloudQuestCount,
            mergedQuestCount: mergedEnvelope.quests.count,
            addedFromLocalCount: context.addedFromLocalCount,
            addedFromCloudCount: context.addedFromCloudCount,
            mergedByQuestIdCount: context.mergedByQuestIdCount,
            mergedByImportIdCount: context.mergedByImportIdCount,
            tombstoneSuppressedQuestCount: context.tombstoneSuppressedQuestCount,
            mergedTombstoneCount: mergedEnvelope.tombstones.count,
            warningNotes: context.warningNotes,
            conflictNotes: context.conflictNotes
        )
    }

    private func mergeQuest(
        _ localQuest: QuestSyncQuest,
        _ cloudQuest: QuestSyncQuest,
        context: inout MergeContext
    ) -> QuestSyncQuest {
        var merged = localQuest.updatedAt >= cloudQuest.updatedAt ? localQuest : cloudQuest
        merged.objectives = mergeObjectives(
            localQuest.objectives,
            cloudQuest.objectives,
            localQuestUpdatedAt: localQuest.updatedAt,
            cloudQuestUpdatedAt: cloudQuest.updatedAt,
            context: &context
        )
        merged.updatedAt = max(localQuest.updatedAt, cloudQuest.updatedAt)

        if localQuest.id != cloudQuest.id, localQuest.importId != nil, localQuest.importId == cloudQuest.importId {
            merged.id = localQuest.updatedAt >= cloudQuest.updatedAt ? localQuest.id : cloudQuest.id
        }

        return merged
    }

    private func mergeObjectives(
        _ localObjectives: [QuestSyncObjective],
        _ cloudObjectives: [QuestSyncObjective],
        localQuestUpdatedAt: Date,
        cloudQuestUpdatedAt: Date,
        context: inout MergeContext
    ) -> [QuestSyncObjective] {
        var cloudObjectivesById: [String: QuestSyncObjective] = [:]
        for objective in cloudObjectives {
            guard let id = objective.id else { continue }
            if let existing = cloudObjectivesById[id] {
                cloudObjectivesById[id] = newerObjective(
                    existing,
                    objective,
                    lhsFallbackUpdatedAt: cloudQuestUpdatedAt,
                    rhsFallbackUpdatedAt: cloudQuestUpdatedAt
                )
            } else {
                cloudObjectivesById[id] = objective
            }
        }

        var usedCloudIds = Set<String>()
        var merged: [QuestSyncObjective] = []

        for localObjective in localObjectives {
            guard let id = localObjective.id, let cloudObjective = cloudObjectivesById[id] else {
                merged.append(localObjective)
                continue
            }

            usedCloudIds.insert(id)
            let mergedObjective = mergeObjective(
                localObjective,
                cloudObjective,
                localFallbackUpdatedAt: localQuestUpdatedAt,
                cloudFallbackUpdatedAt: cloudQuestUpdatedAt
            )
            merged.append(mergedObjective)
        }

        for cloudObjective in cloudObjectives {
            guard let id = cloudObjective.id else {
                merged.append(cloudObjective)
                continue
            }
            if !usedCloudIds.contains(id) {
                merged.append(cloudObjective)
            }
        }

        return merged
    }

    private func mergeObjective(
        _ localObjective: QuestSyncObjective,
        _ cloudObjective: QuestSyncObjective,
        localFallbackUpdatedAt: Date,
        cloudFallbackUpdatedAt: Date
    ) -> QuestSyncObjective {
        let localUpdatedAt = localObjective.updatedAt ?? localFallbackUpdatedAt
        let cloudUpdatedAt = cloudObjective.updatedAt ?? cloudFallbackUpdatedAt
        var merged = localUpdatedAt >= cloudUpdatedAt ? localObjective : cloudObjective

        if localObjective.completed != cloudObjective.completed {
            if localObjective.completed && localUpdatedAt >= cloudUpdatedAt {
                merged.completed = true
                merged.completedAt = latestDate(localObjective.completedAt, cloudObjective.completedAt)
            } else if cloudObjective.completed && cloudUpdatedAt >= localUpdatedAt {
                merged.completed = true
                merged.completedAt = latestDate(localObjective.completedAt, cloudObjective.completedAt)
            } else if localUpdatedAt == cloudUpdatedAt {
                merged.completed = localObjective.completed || cloudObjective.completed
                merged.completedAt = latestDate(localObjective.completedAt, cloudObjective.completedAt)
            }
        }

        merged.updatedAt = latestDate(localObjective.updatedAt, cloudObjective.updatedAt)
        return merged
    }

    private func newerObjective(
        _ lhs: QuestSyncObjective,
        _ rhs: QuestSyncObjective,
        lhsFallbackUpdatedAt: Date,
        rhsFallbackUpdatedAt: Date
    ) -> QuestSyncObjective {
        let lhsUpdatedAt = lhs.updatedAt ?? lhsFallbackUpdatedAt
        let rhsUpdatedAt = rhs.updatedAt ?? rhsFallbackUpdatedAt
        return lhsUpdatedAt >= rhsUpdatedAt ? lhs : rhs
    }

    private func appendIfNotDeleted(
        _ quest: QuestSyncQuest,
        tombstones: [QuestSyncTombstone],
        context: inout MergeContext,
        mergedQuests: inout [QuestSyncQuest]
    ) {
        guard let tombstone = newestMatchingTombstone(for: quest, tombstones: tombstones) else {
            mergedQuests.append(quest)
            return
        }

        if quest.updatedAt > tombstone.deletedAt {
            context.conflictNotes.append(
                "Quest '\(quest.id)' has a newer edit at \(quest.updatedAt) after tombstone at \(tombstone.deletedAt); kept the newer quest state."
            )
            mergedQuests.append(quest)
        } else {
            context.tombstoneSuppressedQuestCount += 1
        }
    }

    private func newestMatchingTombstone(
        for quest: QuestSyncQuest,
        tombstones: [QuestSyncTombstone]
    ) -> QuestSyncTombstone? {
        tombstones
            .filter { tombstone in
                tombstone.questId == quest.id ||
                (quest.importId != nil && tombstone.importId == quest.importId)
            }
            .max { lhs, rhs in lhs.deletedAt < rhs.deletedAt }
    }

    private func mergedTombstones(_ tombstones: [QuestSyncTombstone]) -> [QuestSyncTombstone] {
        var newestByKey: [String: QuestSyncTombstone] = [:]

        for tombstone in tombstones {
            guard let key = tombstoneKey(tombstone) else { continue }
            if let existing = newestByKey[key], existing.deletedAt >= tombstone.deletedAt {
                continue
            }
            newestByKey[key] = tombstone
        }

        return Array(newestByKey.values)
    }

    private func normalizedQuests(
        _ quests: [QuestSyncQuest],
        source: MergeSource,
        context: inout MergeContext
    ) -> [QuestSyncQuest] {
        var newestById: [String: QuestSyncQuest] = [:]

        for quest in quests {
            if let existing = newestById[quest.id] {
                newestById[quest.id] = quest.updatedAt >= existing.updatedAt ? quest : existing
                context.warningNotes.append(
                    "Collapsed duplicate \(source.rawValue) quest id '\(quest.id)' before merge."
                )
            } else {
                newestById[quest.id] = quest
            }
        }

        return Array(newestById.values)
    }

    private func firstUnusedQuest(
        in quests: [QuestSyncQuest],
        matchingImportId importId: String,
        excluding usedIds: Set<String>
    ) -> QuestSyncQuest? {
        quests
            .filter { $0.importId == importId && !usedIds.contains($0.id) }
            .max { lhs, rhs in
                if lhs.updatedAt == rhs.updatedAt {
                    return lhs.id > rhs.id
                }
                return lhs.updatedAt < rhs.updatedAt
            }
    }

    private func recordTitleOnlyWarnings(for quests: [QuestSyncQuest], context: inout MergeContext) {
        var questsByTitle: [String: [QuestSyncQuest]] = [:]

        for quest in quests {
            let normalizedTitle = quest.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalizedTitle.isEmpty else { continue }
            questsByTitle[normalizedTitle, default: []].append(quest)
        }

        for (title, quests) in questsByTitle where quests.count > 1 {
            context.warningNotes.append(
                "Title-only match refused for '\(title)'; quests require matching quest id or importId."
            )
        }
    }

    private func latestDate(_ lhs: Date?, _ rhs: Date?) -> Date? {
        switch (lhs, rhs) {
        case (.some(let lhs), .some(let rhs)):
            return max(lhs, rhs)
        case (.some(let lhs), nil):
            return lhs
        case (nil, .some(let rhs)):
            return rhs
        case (nil, nil):
            return nil
        }
    }

    private func tombstoneKey(_ tombstone: QuestSyncTombstone) -> String? {
        if let questId = tombstone.questId {
            return "id:\(questId)"
        }
        if let importId = tombstone.importId {
            return "import:\(importId)"
        }
        return nil
    }

    private func tombstoneSortKey(_ tombstone: QuestSyncTombstone) -> String {
        tombstoneKey(tombstone) ?? ""
    }
}

private struct MergeContext {
    var localQuestCount: Int
    var cloudQuestCount: Int
    var addedFromLocalCount = 0
    var addedFromCloudCount = 0
    var mergedByQuestIdCount = 0
    var mergedByImportIdCount = 0
    var tombstoneSuppressedQuestCount = 0
    var warningNotes: [String] = []
    var conflictNotes: [String] = []
}

private enum MergeSource: String {
    case local
    case cloud
}
