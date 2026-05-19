import Foundation
import WatchConnectivity

@MainActor
@Observable
final class WatchOrbitViewModel: NSObject, WCSessionDelegate {
    private(set) var snapshot: WatchUrgentOrbitSnapshot?
    private(set) var pendingObjectiveIDs: Set<String> = []
    var errorMessage: String?

    override init() {
        super.init()

        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        apply(applicationContext: session.receivedApplicationContext)
    }

    func toggleObjective(
        orbitId: String,
        questId: String,
        objectiveId: String,
        isCompleted: Bool
    ) {
        guard WCSession.isSupported() else {
            errorMessage = "Watch connectivity unavailable."
            return
        }

        let session = WCSession.default
        guard session.isReachable else {
            errorMessage = "iPhone is not reachable right now."
            return
        }

        pendingObjectiveIDs.insert(objectiveId)

        let message = WatchObjectiveToggleMessage(
            orbitId: orbitId,
            questId: questId,
            objectiveId: objectiveId,
            isCompleted: isCompleted
        )

        session.sendMessage(message.payload) { [weak self] reply in
            Task { @MainActor in
                guard let self else { return }
                self.pendingObjectiveIDs.remove(objectiveId)

                let success = reply["success"] as? Bool ?? false
                guard success else {
                    self.errorMessage = "iPhone rejected the update."
                    return
                }

                self.applyLocalToggle(
                    orbitId: orbitId,
                    questId: questId,
                    objectiveId: objectiveId,
                    isCompleted: isCompleted
                )
            }
        } errorHandler: { [weak self] _ in
            Task { @MainActor in
                self?.pendingObjectiveIDs.remove(objectiveId)
                self?.errorMessage = "Failed to contact iPhone."
            }
        }
    }

    func dismissError() {
        errorMessage = nil
    }

    nonisolated func session(_: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: Error?) {}

    nonisolated func session(_: WCSession, didReceiveApplicationContext applicationContext: [String: Any]) {
        Task { @MainActor in
            self.apply(applicationContext: applicationContext)
        }
    }

    private func apply(applicationContext: [String: Any]) {
        pendingObjectiveIDs.removeAll()

        guard applicationContext["hasOrbit"] as? Bool == true else {
            snapshot = nil
            return
        }

        guard
            let data = applicationContext[WatchOrbitSyncConstants.contextKey] as? Data,
            let snapshot = try? JSONDecoder().decode(WatchUrgentOrbitSnapshot.self, from: data)
        else {
            snapshot = nil
            return
        }

        self.snapshot = snapshot
    }

    private func applyLocalToggle(
        orbitId: String,
        questId: String,
        objectiveId: String,
        isCompleted: Bool
    ) {
        guard let snapshot, snapshot.orbitId == orbitId else { return }

        let updatedQuests = snapshot.pendingQuests.compactMap { quest -> WatchQuestSnapshot? in
            guard quest.questId == questId else { return quest }

            let updatedSubtasks = quest.subtasks.map { subtask in
                guard subtask.id == objectiveId else { return subtask }
                return WatchSubtaskSnapshot(id: subtask.id, title: subtask.title, completed: isCompleted)
            }

            let pendingCount = updatedSubtasks.filter { !$0.completed }.count
            if pendingCount == 0 && !updatedSubtasks.isEmpty {
                return nil
            }

            return WatchQuestSnapshot(
                questId: quest.questId,
                questTitle: quest.questTitle,
                pendingSubtaskCount: pendingCount,
                subtasks: updatedSubtasks
            )
        }

        self.snapshot = WatchUrgentOrbitSnapshot(
            orbitId: snapshot.orbitId,
            orbitTitle: snapshot.orbitTitle,
            closingDate: snapshot.closingDate,
            generatedAt: snapshot.generatedAt,
            pendingQuestCount: updatedQuests.count,
            pendingSubtaskCount: updatedQuests.reduce(0) { $0 + $1.pendingSubtaskCount },
            pendingQuests: updatedQuests
        )
    }
}
