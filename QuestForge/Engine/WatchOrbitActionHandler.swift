import Foundation
import SwiftData

struct WatchObjectiveToggleIntent: Equatable {
    let orbitId: String
    let questId: String
    let objectiveId: String
    let isCompleted: Bool

    init?(message: [String: Any]) {
        guard
            let orbitId = message["orbitId"] as? String,
            let questId = message["questId"] as? String,
            let objectiveId = message["objectiveId"] as? String,
            let isCompleted = message["isCompleted"] as? Bool
        else {
            return nil
        }

        self.orbitId = orbitId
        self.questId = questId
        self.objectiveId = objectiveId
        self.isCompleted = isCompleted
    }
}

@MainActor
final class WatchOrbitActionHandler {
    private let modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func apply(_ intent: WatchObjectiveToggleIntent) -> Bool {
        let questId = intent.questId
        let predicate = #Predicate<Quest> { quest in
            quest.stableId == questId
        }
        let descriptor = FetchDescriptor<Quest>(predicate: predicate)

        guard
            let quest = try? modelContext.fetch(descriptor).first,
            quest.orbitStableId == intent.orbitId
        else {
            return false
        }

        let engine = QuestEngine(modelContext: modelContext)
        return engine.setObjectiveCompletion(
            quest: quest,
            objectiveId: intent.objectiveId,
            isCompleted: intent.isCompleted
        )
    }
}
