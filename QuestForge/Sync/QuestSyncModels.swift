import Foundation

struct QuestSyncEnvelope: Codable, Equatable {
    var schemaVersion: Int
    var device: QuestSyncDeviceInfo
    var updatedAt: Date
    var quests: [QuestSyncQuest]
    var tombstones: [QuestSyncTombstone]

    init(
        schemaVersion: Int = 1,
        device: QuestSyncDeviceInfo,
        updatedAt: Date,
        quests: [QuestSyncQuest] = [],
        tombstones: [QuestSyncTombstone] = []
    ) {
        self.schemaVersion = schemaVersion
        self.device = device
        self.updatedAt = updatedAt
        self.quests = quests
        self.tombstones = tombstones
    }
}

struct QuestSyncQuest: Codable, Equatable, Identifiable {
    var id: String
    var importId: String?
    var title: String
    var questDescription: String
    var category: String
    var tags: [String]
    var difficultyTier: Int
    var xpBase: Int
    var xpPerObjective: Int
    var objectives: [QuestSyncObjective]
    var status: String
    var dueDate: Date?
    var dueTimeMinutes: Int?
    var hasDueTime: Bool
    var orbitStableId: String?
    var overdueThresholdDays: Int?
    var overdueEscalationDays: Int?
    var urgency: String
    var priority: Int
    var template: String?
    var createdAt: Date
    var updatedAt: Date
    var completedAt: Date?
    var lastProgressAt: Date?

    init(
        id: String,
        importId: String? = nil,
        title: String,
        questDescription: String = "",
        category: String = "",
        tags: [String] = [],
        difficultyTier: Int = 2,
        xpBase: Int = AppConstants.XP_DEFAULT_BASE,
        xpPerObjective: Int = AppConstants.XP_DEFAULT_PER_OBJECTIVE,
        objectives: [QuestSyncObjective] = [],
        status: String = QuestStatus.active.rawValue,
        dueDate: Date? = nil,
        dueTimeMinutes: Int? = nil,
        hasDueTime: Bool = false,
        orbitStableId: String? = nil,
        overdueThresholdDays: Int? = nil,
        overdueEscalationDays: Int? = nil,
        urgency: String = Urgency.low.rawValue,
        priority: Int = Priority.medium.rawValue,
        template: String? = nil,
        createdAt: Date,
        updatedAt: Date,
        completedAt: Date? = nil,
        lastProgressAt: Date? = nil
    ) {
        self.id = id
        self.importId = importId
        self.title = title
        self.questDescription = questDescription
        self.category = category
        self.tags = tags
        self.difficultyTier = difficultyTier
        self.xpBase = xpBase
        self.xpPerObjective = xpPerObjective
        self.objectives = objectives
        self.status = status
        self.dueDate = dueDate
        self.dueTimeMinutes = dueTimeMinutes
        self.hasDueTime = hasDueTime
        self.orbitStableId = orbitStableId
        self.overdueThresholdDays = overdueThresholdDays
        self.overdueEscalationDays = overdueEscalationDays
        self.urgency = urgency
        self.priority = priority
        self.template = template
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.completedAt = completedAt
        self.lastProgressAt = lastProgressAt
    }
}

struct QuestSyncObjective: Codable, Equatable {
    var id: String?
    var text: String
    var completed: Bool
    var updatedAt: Date?
    var completedAt: Date?

    init(
        id: String? = nil,
        text: String,
        completed: Bool = false,
        updatedAt: Date? = nil,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.text = text
        self.completed = completed
        self.updatedAt = updatedAt
        self.completedAt = completedAt
    }
}

struct QuestSyncTombstone: Codable, Equatable {
    var questId: String?
    var importId: String?
    var deletedAt: Date
    var deletedByDeviceId: String?
    var reason: String?

    init(
        questId: String? = nil,
        importId: String? = nil,
        deletedAt: Date,
        deletedByDeviceId: String? = nil,
        reason: String? = nil
    ) {
        self.questId = questId
        self.importId = importId
        self.deletedAt = deletedAt
        self.deletedByDeviceId = deletedByDeviceId
        self.reason = reason
    }
}

struct QuestSyncDeviceInfo: Codable, Equatable {
    var deviceId: String
    var deviceName: String
    var platform: String
    var appVersion: String?

    init(
        deviceId: String,
        deviceName: String,
        platform: String,
        appVersion: String? = nil
    ) {
        self.deviceId = deviceId
        self.deviceName = deviceName
        self.platform = platform
        self.appVersion = appVersion
    }
}

struct QuestSyncMergeResult: Equatable {
    var mergedEnvelope: QuestSyncEnvelope
    var localQuestCount: Int
    var cloudQuestCount: Int
    var mergedQuestCount: Int
    var addedFromLocalCount: Int
    var addedFromCloudCount: Int
    var mergedByQuestIdCount: Int
    var mergedByImportIdCount: Int
    var tombstoneSuppressedQuestCount: Int
    var mergedTombstoneCount: Int
    var warningNotes: [String]
    var conflictNotes: [String]

    var hasWarnings: Bool {
        !warningNotes.isEmpty
    }

    var hasConflicts: Bool {
        !conflictNotes.isEmpty
    }
}
