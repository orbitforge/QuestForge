import Foundation

#if canImport(UserNotifications)
import UserNotifications
#endif

struct OrbitNotificationRequestSpec: Identifiable {
    let id: String
    let orbitStableId: String
    let fireDate: Date
    let title: String
    let body: String
    let userInfo: [AnyHashable: Any]
}

struct OrbitNotificationScheduler {
    func requestAuthorizationIfNeeded() async {
#if canImport(UserNotifications)
        do {
            _ = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        } catch {
            return
        }
#endif
    }

    func makeNotificationPlan(
        orbits: [Orbit],
        quests: [Quest],
        defaultReminderOffsets: [Int],
        now: Date = .now
    ) -> [OrbitNotificationRequestSpec] {
        let urgencyEngine = OrbitUrgencyEngine()
        let questsByOrbit = Dictionary(grouping: quests.compactMap { quest -> (String, Quest)? in
            guard let orbitStableId = quest.orbitStableId else { return nil }
            return (orbitStableId, quest)
        }, by: \.0)

        return orbits.flatMap { orbit -> [OrbitNotificationRequestSpec] in
            let deadline = orbit.targetAt
            guard orbit.isActive, deadline > now else {
                return []
            }

            let assignedQuests = (questsByOrbit[orbit.stableId] ?? []).map(\.1)
            let remainingObjectivesCount = assignedQuests.reduce(0) { partialResult, quest in
                partialResult + urgencyEngine.remainingObjectives(for: quest)
            }

            guard remainingObjectivesCount > 0 else {
                return []
            }

            let offsets = orbit.reminderMode == .custom
                ? OrbitAlertPreferences.sanitize(orbit.customReminderOffsets ?? [])
                : OrbitAlertPreferences.sanitize(defaultReminderOffsets)

            let reminderSpecs = offsets.compactMap { offset -> OrbitNotificationRequestSpec? in
                let fireDate = deadline.addingTimeInterval(TimeInterval(offset * -60))
                guard fireDate > now else { return nil }
                return OrbitNotificationRequestSpec(
                    id: reminderIdentifier(for: orbit.stableId, offsetMinutes: offset),
                    orbitStableId: orbit.stableId,
                    fireDate: fireDate,
                    title: "Orbit closing in \(offset) min",
                    body: "\(remainingObjectivesCount) objective\(remainingObjectivesCount == 1 ? "" : "s") left before orbit closes",
                    userInfo: [
                        "orbitStableId": orbit.stableId,
                        "kind": "reminder",
                        "offsetMinutes": offset
                    ]
                )
            }

            let closureSpec = OrbitNotificationRequestSpec(
                id: closureIdentifier(for: orbit.stableId),
                orbitStableId: orbit.stableId,
                fireDate: deadline,
                title: "Orbit expired",
                body: orbit.title,
                userInfo: [
                    "orbitStableId": orbit.stableId,
                    "kind": "closure"
                ]
            )

            return reminderSpecs + [closureSpec]
        }
        .sorted { $0.fireDate < $1.fireDate }
    }

    func reconcile(
        orbits: [Orbit],
        quests: [Quest],
        defaultReminderOffsets: [Int],
        now: Date = .now
    ) async {
#if canImport(UserNotifications)
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let managedIDs = pending
            .map(\.identifier)
            .filter { $0.hasPrefix(AppConstants.ORBIT_NOTIFICATION_PREFIX) }
        if !managedIDs.isEmpty {
            center.removePendingNotificationRequests(withIdentifiers: managedIDs)
        }

        let plan = makeNotificationPlan(
            orbits: orbits,
            quests: quests,
            defaultReminderOffsets: defaultReminderOffsets,
            now: now
        )

        for spec in plan {
            let content = UNMutableNotificationContent()
            content.title = spec.title
            content.body = spec.body
            content.sound = .default
            content.userInfo = spec.userInfo

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second],
                from: spec.fireDate
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let request = UNNotificationRequest(identifier: spec.id, content: content, trigger: trigger)

            do {
                try await center.add(request)
            } catch {
                continue
            }
        }
#endif
    }

    func reminderIdentifier(for orbitStableId: String, offsetMinutes: Int) -> String {
        "\(AppConstants.ORBIT_NOTIFICATION_PREFIX).\(orbitStableId).reminder.\(offsetMinutes)"
    }

    func closureIdentifier(for orbitStableId: String) -> String {
        "\(AppConstants.ORBIT_NOTIFICATION_PREFIX).\(orbitStableId).closure"
    }
}
