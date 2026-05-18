import Foundation

struct OrbitUrgencySummary: Codable, Equatable, Identifiable {
    let id: String
    let title: String
    let deadline: Date
    let remainingObjectivesCount: Int
    let createdAt: Date
}

struct UrgentOrbitSnapshot: Codable, Equatable {
    let stableId: String
    let title: String
    let deadline: Date
    let remainingObjectivesCount: Int
    let generatedAt: Date

    init(summary: OrbitUrgencySummary, generatedAt: Date = .now) {
        self.stableId = summary.id
        self.title = summary.title
        self.deadline = summary.deadline
        self.remainingObjectivesCount = summary.remainingObjectivesCount
        self.generatedAt = generatedAt
    }

    var applicationContext: [String: Any] {
        [
            "stableId": stableId,
            "title": title,
            "deadline": deadline.timeIntervalSince1970,
            "remainingObjectivesCount": remainingObjectivesCount,
            "generatedAt": generatedAt.timeIntervalSince1970
        ]
    }

    static func from(applicationContext: [String: Any]) -> UrgentOrbitSnapshot? {
        guard
            let stableId = applicationContext["stableId"] as? String,
            let title = applicationContext["title"] as? String,
            let deadlineInterval = applicationContext["deadline"] as? TimeInterval,
            let remainingObjectivesCount = applicationContext["remainingObjectivesCount"] as? Int,
            let generatedAtInterval = applicationContext["generatedAt"] as? TimeInterval
        else {
            return nil
        }

        return UrgentOrbitSnapshot(
            stableId: stableId,
            title: title,
            deadline: Date(timeIntervalSince1970: deadlineInterval),
            remainingObjectivesCount: remainingObjectivesCount,
            generatedAt: Date(timeIntervalSince1970: generatedAtInterval)
        )
    }

    private init(
        stableId: String,
        title: String,
        deadline: Date,
        remainingObjectivesCount: Int,
        generatedAt: Date
    ) {
        self.stableId = stableId
        self.title = title
        self.deadline = deadline
        self.remainingObjectivesCount = remainingObjectivesCount
        self.generatedAt = generatedAt
    }
}

struct OrbitUrgencyEngine {
    func summaries(orbits: [Orbit], quests: [Quest], now _: Date = .now) -> [OrbitUrgencySummary] {
        let questsByOrbit = Dictionary(grouping: quests.compactMap { quest -> (String, Quest)? in
            guard let orbitStableId = quest.orbitStableId else { return nil }
            return (orbitStableId, quest)
        }, by: \.0)

        return orbits.compactMap { orbit in
            let deadline = orbit.targetAt
            guard orbit.isActive else {
                return nil
            }

            let assignedQuests = (questsByOrbit[orbit.stableId] ?? []).map(\.1)
            let remainingObjectivesCount = assignedQuests.reduce(0) { partialResult, quest in
                partialResult + remainingObjectives(for: quest)
            }

            return OrbitUrgencySummary(
                id: orbit.stableId,
                title: orbit.title,
                deadline: deadline,
                remainingObjectivesCount: remainingObjectivesCount,
                createdAt: orbit.createdAt
            )
        }
    }

    func mostUrgentSummary(from summaries: [OrbitUrgencySummary]) -> OrbitUrgencySummary? {
        summaries.sorted(by: compare).first
    }

    func mostUrgentOrbit(orbits: [Orbit], quests: [Quest], now: Date = .now) -> OrbitUrgencySummary? {
        mostUrgentSummary(from: summaries(orbits: orbits, quests: quests, now: now))
    }

    func snapshot(orbits: [Orbit], quests: [Quest], now: Date = .now) -> UrgentOrbitSnapshot? {
        guard let summary = mostUrgentOrbit(orbits: orbits, quests: quests, now: now) else {
            return nil
        }

        return UrgentOrbitSnapshot(summary: summary, generatedAt: now)
    }

    func remainingObjectives(for quest: Quest) -> Int {
        guard quest.status != .completed, quest.status != .retired else {
            return 0
        }

        let objectives = quest.decodedObjectives
        if objectives.isEmpty {
            return 1
        }

        return objectives.filter { !$0.completed }.count
    }

    private func compare(_ lhs: OrbitUrgencySummary, _ rhs: OrbitUrgencySummary) -> Bool {
        if lhs.deadline != rhs.deadline {
            return lhs.deadline < rhs.deadline
        }
        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }
        return lhs.id < rhs.id
    }
}
