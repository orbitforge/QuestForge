import Foundation

enum WatchOrbitSyncConstants {
    static let contextKey = "urgentOrbit"
}

struct WatchSubtaskSnapshot: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let completed: Bool
}

struct WatchQuestSnapshot: Codable, Equatable, Identifiable {
    let questId: String
    let questTitle: String
    let pendingSubtaskCount: Int
    let subtasks: [WatchSubtaskSnapshot]

    var id: String { questId }
}

struct WatchUrgentOrbitSnapshot: Codable, Equatable {
    let orbitId: String
    let orbitTitle: String
    let closingDate: Date
    let generatedAt: Date
    let pendingQuestCount: Int
    let pendingSubtaskCount: Int
    let pendingQuests: [WatchQuestSnapshot]
}

struct WatchObjectiveToggleMessage {
    let orbitId: String
    let questId: String
    let objectiveId: String
    let isCompleted: Bool

    var payload: [String: Any] {
        [
            "orbitId": orbitId,
            "questId": questId,
            "objectiveId": objectiveId,
            "isCompleted": isCompleted
        ]
    }
}
