import Foundation

struct UrgentOrbitWatchSubtaskSnapshot: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let completed: Bool
}

struct WatchQuestSnapshot: Codable, Equatable, Identifiable {
    let questId: String
    let questTitle: String
    let pendingSubtaskCount: Int
    let subtasks: [UrgentOrbitWatchSubtaskSnapshot]

    var id: String { questId }
}

struct UrgentOrbitWatchSnapshot: Codable, Equatable {
    let orbitId: String
    let orbitTitle: String
    let closingDate: Date
    let generatedAt: Date
    let pendingQuestCount: Int
    let pendingSubtaskCount: Int
    let pendingQuests: [WatchQuestSnapshot]
}

struct UrgentOrbitWatchSnapshotBuilder {
    private let urgencyEngine: OrbitUrgencyEngine

    init(urgencyEngine: OrbitUrgencyEngine = OrbitUrgencyEngine()) {
        self.urgencyEngine = urgencyEngine
    }

    func snapshot(orbits: [Orbit], quests: [Quest], now: Date = .now) -> UrgentOrbitWatchSnapshot? {
        guard let urgentOrbit = urgencyEngine.mostUrgentOrbit(orbits: orbits, quests: quests, now: now) else {
            return nil
        }

        let pendingQuests = questSnapshots(forOrbitId: urgentOrbit.id, quests: quests)
        let pendingSubtaskCount = pendingQuests.reduce(0) { $0 + $1.pendingSubtaskCount }

        return UrgentOrbitWatchSnapshot(
            orbitId: urgentOrbit.id,
            orbitTitle: urgentOrbit.title,
            closingDate: urgentOrbit.deadline,
            generatedAt: now,
            pendingQuestCount: pendingQuests.count,
            pendingSubtaskCount: pendingSubtaskCount,
            pendingQuests: pendingQuests
        )
    }

    func questSnapshots(forOrbitId orbitId: String, quests: [Quest]) -> [WatchQuestSnapshot] {
        quests
            .filter { $0.orbitStableId == orbitId }
            .filter(isPendingQuest(_:))
            .sorted(by: compareQuests)
            .map { quest in
                let subtasks = quest.decodedObjectives
                    .map { objective in
                        UrgentOrbitWatchSubtaskSnapshot(
                            id: objective.id,
                            title: objective.text,
                            completed: objective.completed
                        )
                    }

                return WatchQuestSnapshot(
                    questId: quest.stableId,
                    questTitle: quest.title,
                    pendingSubtaskCount: subtasks.filter { !$0.completed }.count,
                    subtasks: subtasks
                )
            }
    }

    func isPendingQuest(_ quest: Quest) -> Bool {
        guard quest.status != .completed, quest.status != .retired else {
            return false
        }

        let objectives = quest.decodedObjectives
        return objectives.isEmpty || objectives.contains(where: { !$0.completed })
    }

    private func compareQuests(_ lhs: Quest, _ rhs: Quest) -> Bool {
        if lhs.lastProgressAt != rhs.lastProgressAt {
            return lhs.lastProgressAt > rhs.lastProgressAt
        }
        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }
        if lhs.title != rhs.title {
            return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
        }
        return lhs.stableId < rhs.stableId
    }
}
