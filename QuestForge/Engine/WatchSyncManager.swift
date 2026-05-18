import Foundation

#if canImport(WatchConnectivity)
import WatchConnectivity

typealias WatchSyncPlatformDelegate = WCSessionDelegate
#else
protocol WatchSyncPlatformDelegate: AnyObject {}
#endif

struct WatchSyncDiagnostics: Equatable {
    var isSupported = false
    var isPaired = false
    var isWatchAppInstalled = false
    var isReachable = false
    var activationState = "inactive"
    var lastSyncAttemptAt: Date?
    var lastSyncSucceededAt: Date?
    var lastSyncReason: String?
    var lastErrorDescription: String?
    var lastSnapshotOrbitTitle: String?
    var lastSnapshotOrbitID: String?
    var lastPayloadHadOrbit = false
}

final class WatchSyncManager: NSObject, WatchSyncPlatformDelegate {
#if canImport(WatchConnectivity)
    private let session: WCSession?
#endif
    var objectiveToggleHandler: ((WatchObjectiveToggleIntent) async -> Bool)?
    private var syncDiagnostics = WatchSyncDiagnostics()

    override init() {
#if canImport(WatchConnectivity)
        if WCSession.isSupported() {
            session = WCSession.default
        } else {
            session = nil
        }
#endif
        super.init()
        updateSessionDiagnostics()
    }

    func activateIfNeeded() {
#if canImport(WatchConnectivity)
        guard let session else { return }
        if session.delegate == nil {
            session.delegate = self
        }
        if session.activationState != .activated {
            session.activate()
        }
        updateSessionDiagnostics()
#endif
    }

    func sync(snapshot: UrgentOrbitWatchSnapshot?, reason: String) async -> WatchSyncDiagnostics {
        activateIfNeeded()

        let now = Date()
        syncDiagnostics.lastSyncAttemptAt = now
        syncDiagnostics.lastSyncReason = reason
        syncDiagnostics.lastSnapshotOrbitTitle = snapshot?.orbitTitle
        syncDiagnostics.lastSnapshotOrbitID = snapshot?.orbitId
        syncDiagnostics.lastPayloadHadOrbit = snapshot != nil
        syncDiagnostics.lastErrorDescription = nil
        updateSessionDiagnostics()

#if canImport(WatchConnectivity)
        guard let session else {
            syncDiagnostics.lastErrorDescription = "WatchConnectivity is unavailable on this device."
            return syncDiagnostics
        }
        guard session.isPaired else {
            syncDiagnostics.lastErrorDescription = "No paired Apple Watch was detected."
            return syncDiagnostics
        }
        guard session.isWatchAppInstalled else {
            syncDiagnostics.lastErrorDescription = "The Apple Watch app is not installed."
            return syncDiagnostics
        }

        let payload: [String: Any]
        if let snapshot {
            let data = (try? JSONEncoder().encode(snapshot)) ?? Data()
            payload = [
                "hasOrbit": true,
                "payloadVersion": 2,
                AppConstants.ORBIT_WATCH_CONTEXT_KEY: data
            ]
        } else {
            payload = [
                "hasOrbit": false,
                "payloadVersion": 2
            ]
        }

        do {
            try session.updateApplicationContext(payload)
            syncDiagnostics.lastSyncSucceededAt = now
            syncDiagnostics.lastErrorDescription = nil
        } catch {
            syncDiagnostics.lastErrorDescription = error.localizedDescription
        }
        updateSessionDiagnostics()
        return syncDiagnostics
#else
        syncDiagnostics.lastErrorDescription = "WatchConnectivity is unavailable on this device."
        return syncDiagnostics
#endif
    }

    func diagnostics() -> WatchSyncDiagnostics {
        updateSessionDiagnostics()
        return syncDiagnostics
    }

    private func updateSessionDiagnostics() {
#if canImport(WatchConnectivity)
        syncDiagnostics.isSupported = session != nil
        guard let session else {
            syncDiagnostics.isPaired = false
            syncDiagnostics.isWatchAppInstalled = false
            syncDiagnostics.isReachable = false
            syncDiagnostics.activationState = "unsupported"
            return
        }

        syncDiagnostics.isPaired = session.isPaired
        syncDiagnostics.isWatchAppInstalled = session.isWatchAppInstalled
        syncDiagnostics.isReachable = session.isReachable
        syncDiagnostics.activationState = activationStateDescription(session.activationState)
#else
        syncDiagnostics.isSupported = false
        syncDiagnostics.isPaired = false
        syncDiagnostics.isWatchAppInstalled = false
        syncDiagnostics.isReachable = false
        syncDiagnostics.activationState = "unsupported"
#endif
    }

#if canImport(WatchConnectivity)
    private func activationStateDescription(_ state: WCSessionActivationState) -> String {
        switch state {
        case .notActivated:
            return "not activated"
        case .inactive:
            return "inactive"
        case .activated:
            return "activated"
        @unknown default:
            return "unknown"
        }
    }

    nonisolated func session(_: WCSession, activationDidCompleteWith _: WCSessionActivationState, error _: Error?) {}

    nonisolated func session(
        _: WCSession,
        didReceiveMessage message: [String: Any],
        replyHandler: @escaping ([String: Any]) -> Void
    ) {
        Task { @MainActor in
            guard
                let objectiveToggleHandler = self.objectiveToggleHandler,
                let intent = WatchObjectiveToggleIntent(message: message)
            else {
                replyHandler([
                    "success": false,
                    "error": "invalid-payload"
                ])
                return
            }

            let success = await objectiveToggleHandler(intent)
            replyHandler(["success": success])
        }
    }

#if os(iOS)
    nonisolated func sessionDidBecomeInactive(_: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }
#endif
#endif
}
