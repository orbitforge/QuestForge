import Foundation
import SwiftData

@Model
final class Quest {
    @Attribute(.unique) var stableId: String
    var importId: String?
    var title: String
    var questDescription: String
    var category: String
    var tags: [String]
    var difficultyTier: Int
    var xpBase: Int
    var xpPerObjective: Int
    
    // Store as encoded JSON Data blobs to avoid relationship complexity
    var objectiveData: Data
    var recurringRuleData: Data?
    
    var statusRaw: String
    var dueDate: Date?
    var dueTimeMinutesRaw: Int?
    var hasDueTimeRaw: Bool?
    var orbitStableId: String?
    var overdueThresholdDays: Int?
    var overdueEscalationDays: Int?
    var urgencyRaw: String
    var priorityRaw: Int
    var snoozeData: Data?
    var snoozedUntil: Date?
    var snoozeTypeRaw: String?
    
    var template: String?
    var createdAt: Date
    var updatedAt: Date?
    var completedAt: Date?
    var lastProgressAt: Date
    var recurrenceProcessed: Bool
    
    init(
        stableId: String = UUID().uuidString,
        importId: String? = nil,
        title: String = "",
        questDescription: String = "",
        category: String = "",
        tags: [String] = [],
        difficultyTier: Int = 2,
        xpBase: Int = AppConstants.XP_DEFAULT_BASE,
        xpPerObjective: Int = AppConstants.XP_DEFAULT_PER_OBJECTIVE,
        objectives: [Objective] = [],
        status: QuestStatus = .active,
        dueDate: Date? = nil,
        dueTimeMinutes: Int? = nil,
        hasDueTime: Bool = false,
        orbitStableId: String? = nil,
        overdueThresholdDays: Int? = nil,
        overdueEscalationDays: Int? = nil,
        urgency: Urgency = .low,
        priority: Priority = .medium,
        snooze: JSONValue? = nil,
        snoozedUntil: Date? = nil,
        snoozeType: SnoozeType? = nil,
        recurringRule: RecurrenceRule? = nil,
        template: String? = nil,
        createdAt: Date = .now,
        updatedAt: Date? = nil,
        completedAt: Date? = nil,
        lastProgressAt: Date = .now,
        recurrenceProcessed: Bool = false
    ) {
        self.stableId = stableId
        self.importId = importId
        self.title = title
        self.questDescription = questDescription
        self.category = category
        self.tags = tags
        self.difficultyTier = difficultyTier
        self.xpBase = xpBase
        self.xpPerObjective = xpPerObjective
        
        // Encode objectives immediately
        self.objectiveData = (try? JSONEncoder().encode(objectives)) ?? Data()
        self.recurringRuleData = recurringRule.flatMap { try? JSONEncoder().encode($0) }
        
        self.statusRaw = status.rawValue
        self.dueDate = dueDate
        self.dueTimeMinutesRaw = dueTimeMinutes
        self.hasDueTimeRaw = dueTimeMinutes != nil ? true : hasDueTime
        self.orbitStableId = orbitStableId
        self.overdueThresholdDays = overdueThresholdDays
        self.overdueEscalationDays = overdueEscalationDays
        self.urgencyRaw = urgency.rawValue
        self.priorityRaw = priority.rawValue
        self.snoozeData = snooze.flatMap { try? JSONEncoder().encode($0) }
        self.snoozedUntil = snoozedUntil
        self.snoozeTypeRaw = snoozeType?.rawValue
        
        self.template = template
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? Self.fallbackUpdatedAt(
            createdAt: createdAt,
            completedAt: completedAt,
            lastProgressAt: lastProgressAt
        )
        self.completedAt = completedAt
        self.lastProgressAt = lastProgressAt
        self.recurrenceProcessed = recurrenceProcessed
    }

    func touchUpdatedAt(_ date: Date = .now) {
        updatedAt = date
    }

    var fallbackUpdatedAt: Date {
        Self.fallbackUpdatedAt(
            createdAt: createdAt,
            completedAt: completedAt,
            lastProgressAt: lastProgressAt
        )
    }

    static func fallbackUpdatedAt(
        createdAt: Date,
        completedAt: Date?,
        lastProgressAt: Date
    ) -> Date {
        [lastProgressAt, completedAt, createdAt].compactMap { $0 }.max() ?? createdAt
    }
    
    // ── Computed Properties (Step 7) ────────────────
    
    var status: QuestStatus {
        get { QuestStatus.fromStorage(statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }

    var hasDueTime: Bool {
        dueTimeMinutes != nil
    }

    var dueTimeMinutes: Int? {
        get {
            if let dueTimeMinutesRaw {
                return dueTimeMinutesRaw
            }

            guard hasDueTimeRaw == true, let dueDate else {
                return nil
            }

            return DateHelpers.timeMinutes(for: dueDate)
        }
        set {
            dueTimeMinutesRaw = newValue
            hasDueTimeRaw = newValue != nil
        }
    }

    var dueAt: Date? {
        DueScheduleLogic.dueAt(dueDate: dueDate, dueTimeMinutes: dueTimeMinutes)
    }
    
    var urgency: Urgency {
        get { Urgency.fromStorage(urgencyRaw) ?? .low }
        set { urgencyRaw = newValue.rawValue }
    }
    
    var priority: Priority {
        get { Priority(rawValue: priorityRaw) ?? .medium }
        set { priorityRaw = newValue.rawValue }
    }
    
    var snoozeType: SnoozeType? {
        get { snoozeTypeRaw.flatMap { SnoozeType.fromStorage($0) } }
        set { snoozeTypeRaw = newValue?.rawValue }
    }

    var snooze: JSONValue? {
        get {
            snoozeData.flatMap { try? JSONDecoder().decode(JSONValue.self, from: $0) }
        }
        set {
            snoozeData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }

    var exportedSnooze: JSONValue? {
        if let snooze {
            return snooze
        }

        guard snoozedUntil != nil || snoozeTypeRaw != nil else {
            return nil
        }

        var object: [String: JSONValue] = [:]
        if let snoozedUntil {
            object["until"] = .string(DateHelpers.formatISO(snoozedUntil))
        }
        if let snoozeTypeRaw {
            object["type"] = .string(snoozeTypeRaw)
        }
        return .object(object)
    }
    
    var difficulty: DifficultyTier {
        get { DifficultyTier(rawValue: difficultyTier) ?? .easy }
        set { difficultyTier = newValue.rawValue }
    }
    
    var decodedObjectives: [Objective] {
        get {
            (try? JSONDecoder().decode([Objective].self, from: objectiveData)) ?? []
        }
        set {
            objectiveData = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }
    
    var recurringRule: RecurrenceRule? {
        get {
            recurringRuleData.flatMap { try? JSONDecoder().decode(RecurrenceRule.self, from: $0) }
        }
        set {
            recurringRuleData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }
}
