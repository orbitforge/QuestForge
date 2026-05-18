import Foundation
import SwiftData

final class OrbitAlertCoordinator {
    static let shared = OrbitAlertCoordinator()

    private let notificationScheduler: OrbitNotificationScheduler
    private let watchSyncManager: WatchSyncManager
    private let urgencyEngine: OrbitUrgencyEngine
    private let watchSnapshotBuilder: UrgentOrbitWatchSnapshotBuilder
    private var watchActionHandler: WatchOrbitActionHandler?

    init(
        notificationScheduler: OrbitNotificationScheduler = OrbitNotificationScheduler(),
        watchSyncManager: WatchSyncManager = WatchSyncManager(),
        urgencyEngine: OrbitUrgencyEngine = OrbitUrgencyEngine(),
        watchSnapshotBuilder: UrgentOrbitWatchSnapshotBuilder = UrgentOrbitWatchSnapshotBuilder()
    ) {
        self.notificationScheduler = notificationScheduler
        self.watchSyncManager = watchSyncManager
        self.urgencyEngine = urgencyEngine
        self.watchSnapshotBuilder = watchSnapshotBuilder
    }

    func prepare(modelContext: ModelContext) {
        watchActionHandler = WatchOrbitActionHandler(modelContext: modelContext)
        watchSyncManager.objectiveToggleHandler = { [weak self] intent in
            guard let self, let watchActionHandler = self.watchActionHandler else {
                return false
            }
            let success = watchActionHandler.apply(intent)
            if success {
                await self.refresh(modelContext: modelContext)
            }
            return success
        }
        watchSyncManager.activateIfNeeded()
        Task {
            await notificationScheduler.requestAuthorizationIfNeeded()
            await refresh(modelContext: modelContext, reason: "app-launch")
        }
    }

    func refresh(modelContext: ModelContext, now: Date = .now, reason: String = "automatic") async {
        let orbitDescriptor = FetchDescriptor<Orbit>(sortBy: [SortDescriptor(\Orbit.createdAt)])
        let questDescriptor = FetchDescriptor<Quest>()

        let orbits = (try? modelContext.fetch(orbitDescriptor)) ?? []
        let quests = (try? modelContext.fetch(questDescriptor)) ?? []
        let preferences = OrbitAlertPreferences.load()

        await notificationScheduler.reconcile(
            orbits: orbits,
            quests: quests,
            defaultReminderOffsets: preferences.defaultReminderOffsets,
            now: now
        )

        let snapshot = watchSnapshotBuilder.snapshot(orbits: orbits, quests: quests, now: now)
        _ = await watchSyncManager.sync(snapshot: snapshot, reason: reason)
    }

    func refreshSoon(modelContext: ModelContext, reason: String = "automatic") {
        Task { @MainActor in
            await refresh(modelContext: modelContext, reason: reason)
        }
    }

    func syncWatchNow(modelContext: ModelContext) async -> WatchSyncDiagnostics {
        await refresh(modelContext: modelContext, reason: "manual")
        return watchSyncManager.diagnostics()
    }

    func watchSyncDiagnostics() -> WatchSyncDiagnostics {
        watchSyncManager.diagnostics()
    }
}
