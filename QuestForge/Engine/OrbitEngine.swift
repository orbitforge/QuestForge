import Foundation
import SwiftData

enum OrbitActivationConflictResolution {
    case archiveCurrentActive
    case sendCurrentToPending
}

@Observable
final class OrbitEngine {
    private var modelContext: ModelContext

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func activeOrbit() -> Orbit? {
        sortedOrbits().first(where: \.isActive)
    }

    func hasActiveOrbit(excluding orbit: Orbit? = nil) -> Bool {
        sortedOrbits().contains { candidate in
            candidate.isActive && candidate.stableId != orbit?.stableId
        }
    }

    @discardableResult
    func createOrbit(
        title: String,
        targetAt: Date,
        anchorType: OrbitAnchorType,
        state: OrbitState = .active,
        note: String = "",
        reminderMode: OrbitReminderMode = .inheritGlobal,
        customReminderOffsets: [Int]? = nil,
        sourceEventIdentifier: String? = nil
    ) -> Orbit? {
        if state == .active {
            applyState(.archived, toAllActiveOrbitsExcluding: nil)
        }

        let orbit = Orbit(
            title: title,
            targetAt: targetAt,
            anchorType: anchorType,
            state: state,
            note: note,
            reminderMode: reminderMode,
            customReminderOffsets: customReminderOffsets,
            sourceEventIdentifier: sourceEventIdentifier
        )
        modelContext.insert(orbit)

        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "create orbit")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
            return orbit
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "create orbit", error: error)
            return nil
        }
    }

    func saveOrbit(
        _ orbit: Orbit,
        title: String,
        targetAt: Date,
        anchorType: OrbitAnchorType,
        note: String,
        reminderMode: OrbitReminderMode,
        customReminderOffsets: [Int]? = nil
    ) {
        orbit.title = title
        orbit.targetAt = targetAt
        orbit.anchorType = anchorType
        orbit.note = note
        orbit.reminderMode = reminderMode
        orbit.customReminderOffsets = customReminderOffsets

        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "save orbit")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "save orbit", error: error)
        }
    }

    func archiveActiveOrbit() {
        applyStateAndPersist(.archived, toAllActiveOrbitsExcluding: nil, operation: "archive active orbit")
    }

    func archiveOrbit(_ orbit: Orbit) {
        orbit.state = .archived

        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "archive orbit")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "archive orbit", error: error)
        }
    }

    func sendOrbitToPending(_ orbit: Orbit) {
        orbit.state = .pending

        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "send orbit to pending")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "send orbit to pending", error: error)
        }
    }

    func activateOrbit(
        _ orbit: Orbit,
        resolvingActiveOrbitWith resolution: OrbitActivationConflictResolution = .archiveCurrentActive
    ) {
        let currentActiveOrbits = sortedOrbits().filter {
            $0.isActive && $0.stableId != orbit.stableId
        }

        switch resolution {
        case .archiveCurrentActive:
            currentActiveOrbits.forEach { $0.state = .archived }
        case .sendCurrentToPending:
            currentActiveOrbits.forEach { $0.state = .pending }
        }

        orbit.state = .active

        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "activate orbit")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "activate orbit", error: error)
        }
    }

    func assign(_ quest: Quest, to orbit: Orbit?) {
        let now = Date()
        quest.orbitStableId = orbit?.stableId
        quest.lastProgressAt = now
        quest.touchUpdatedAt(now)

        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "assign quest to orbit")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "assign quest to orbit", error: error)
        }
    }

    func removeFromOrbit(_ quest: Quest) {
        assign(quest, to: nil)
    }

    func importedSourceEventIdentifiers() -> Set<String> {
        Set(sortedOrbits().compactMap(\.sourceEventIdentifier))
    }

    private func sortedOrbits() -> [Orbit] {
        let descriptor = FetchDescriptor<Orbit>(
            sortBy: [SortDescriptor(\Orbit.createdAt, order: .reverse)]
        )
        return (try? modelContext.fetch(descriptor)) ?? []
    }

    private func applyStateAndPersist(
        _ state: OrbitState,
        toAllActiveOrbitsExcluding orbit: Orbit?,
        operation: String
    ) {
        applyState(state, toAllActiveOrbitsExcluding: orbit)

        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: operation)
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: operation, error: error)
        }
    }

    private func applyState(_ state: OrbitState, toAllActiveOrbitsExcluding orbit: Orbit?) {
        sortedOrbits()
            .filter { $0.isActive && $0.stableId != orbit?.stableId }
            .forEach { $0.state = state }
    }
}
