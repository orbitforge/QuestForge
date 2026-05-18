import Foundation

indirect enum JSONValue: Codable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    init(from decoder: Decoder) throws {
        if let container = try? decoder.singleValueContainer() {
            if container.decodeNil() {
                self = .null
                return
            }
            if let value = try? container.decode(Bool.self) {
                self = .bool(value)
                return
            }
            if let value = try? container.decode(Double.self) {
                self = .number(value)
                return
            }
            if let value = try? container.decode(String.self) {
                self = .string(value)
                return
            }
        }

        if let container = try? decoder.container(keyedBy: DynamicCodingKey.self) {
            var object: [String: JSONValue] = [:]
            for key in container.allKeys {
                object[key.stringValue] = try container.decode(JSONValue.self, forKey: key)
            }
            self = .object(object)
            return
        }

        var container = try decoder.unkeyedContainer()
        var values: [JSONValue] = []
        while !container.isAtEnd {
            values.append(try container.decode(JSONValue.self))
        }
        self = .array(values)
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .string(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .number(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .bool(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .object(let value):
            var container = encoder.container(keyedBy: DynamicCodingKey.self)
            for (key, jsonValue) in value {
                guard let codingKey = DynamicCodingKey(stringValue: key) else { continue }
                try container.encode(jsonValue, forKey: codingKey)
            }
        case .array(let value):
            var container = encoder.unkeyedContainer()
            for jsonValue in value {
                try container.encode(jsonValue)
            }
        case .null:
            var container = encoder.singleValueContainer()
            try container.encodeNil()
        }
    }

    var stringValue: String? {
        switch self {
        case .string(let value):
            return value
        case .number(let value):
            return value.rounded(.towardZero) == value ? String(Int(value)) : String(value)
        case .bool(let value):
            return String(value)
        default:
            return nil
        }
    }

    subscript(key: String) -> JSONValue? {
        guard case .object(let object) = self else { return nil }
        return object[key]
    }

    var untilString: String? {
        switch self {
        case .string(let value):
            return value
        case .object:
            return self["until"]?.stringValue
                ?? self["snoozedUntil"]?.stringValue
                ?? self["date"]?.stringValue
        default:
            return nil
        }
    }

    var typeString: String? {
        switch self {
        case .object:
            return self["type"]?.stringValue ?? self["snoozeType"]?.stringValue
        default:
            return nil
        }
    }
}

private struct DynamicCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int?

    init?(stringValue: String) {
        self.stringValue = stringValue
        self.intValue = Int(stringValue)
    }

    init?(intValue: Int) {
        self.stringValue = String(intValue)
        self.intValue = intValue
    }
}

struct QuestDTO: Codable {
    let id: String?
    let importId: String?
    let title: String
    let description: String?
    let category: String?
    let tags: [String]?
    let difficultyTier: Int?
    let difficulty: Int? // Fallback for legacy web field
    let xpBase: Int?
    let xpPerObjective: Int?
    let objectives: [ObjectiveDTO]?
    let status: String?
    let dueDate: String? // Canonical local date string: YYYY-MM-DD
    let dueTime: String? // Canonical local time string: HH:mm
    let dueAt: String? // Legacy/alternate ISO datetime input
    let dueDateTime: String? // Legacy/alternate ISO datetime input
    let overdueThresholdDays: Int?
    let overdueEscalationDays: Int?
    let urgencyLevel: String?
    let priority: Int?
    let snooze: JSONValue?
    let recurringRule: RecurrenceRuleDTO?
    let template: String?
    let createdAt: String?
    let updatedAt: String?
    let completedAt: String?
    let lastProgressAt: String?

    private enum CodingKeys: String, CodingKey {
        case id
        case importId
        case importID
        case title
        case name
        case description
        case questDescription
        case category
        case tags
        case difficultyTier
        case difficulty
        case xpBase
        case xpPerObjective
        case objectives
        case status
        case dueDate
        case dueTime
        case dueAt
        case dueDateTime
        case overdueThresholdDays
        case overdueEscalationDays
        case urgencyLevel
        case priority
        case snooze
        case snoozedUntil
        case snoozeType
        case recurringRule
        case template
        case createdAt
        case updatedAt
        case completedAt
        case lastProgressAt
    }

    init(
        id: String?,
        importId: String?,
        title: String,
        description: String?,
        category: String?,
        tags: [String]?,
        difficultyTier: Int?,
        difficulty: Int?,
        xpBase: Int?,
        xpPerObjective: Int?,
        objectives: [ObjectiveDTO]?,
        status: String?,
        dueDate: String?,
        dueTime: String? = nil,
        dueAt: String? = nil,
        dueDateTime: String? = nil,
        overdueThresholdDays: Int?,
        overdueEscalationDays: Int?,
        urgencyLevel: String?,
        priority: Int?,
        snooze: JSONValue?,
        recurringRule: RecurrenceRuleDTO?,
        template: String?,
        createdAt: String?,
        updatedAt: String? = nil,
        completedAt: String?,
        lastProgressAt: String?
    ) {
        self.id = id
        self.importId = importId
        self.title = title
        self.description = description
        self.category = category
        self.tags = tags
        self.difficultyTier = difficultyTier
        self.difficulty = difficulty
        self.xpBase = xpBase
        self.xpPerObjective = xpPerObjective
        self.objectives = objectives
        self.status = status
        self.dueDate = dueDate
        self.dueTime = dueTime
        self.dueAt = dueAt
        self.dueDateTime = dueDateTime
        self.overdueThresholdDays = overdueThresholdDays
        self.overdueEscalationDays = overdueEscalationDays
        self.urgencyLevel = urgencyLevel
        self.priority = priority
        self.snooze = snooze
        self.recurringRule = recurringRule
        self.template = template
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.completedAt = completedAt
        self.lastProgressAt = lastProgressAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decodeFlexibleStringIfPresent(forKeys: [.id])
        importId = try container.decodeFlexibleStringIfPresent(forKeys: [.importId, .importID])
        title = try container.decodeFlexibleString(forKeys: [.title, .name])
        description = try container.decodeFlexibleStringIfPresent(forKeys: [.description, .questDescription])
        category = try container.decodeFlexibleStringIfPresent(forKeys: [.category])
        tags = try container.decodeFlexibleStringArrayIfPresent(forKeys: [.tags])
        difficultyTier = try container.decodeFlexibleIntIfPresent(forKeys: [.difficultyTier])
        difficulty = try container.decodeFlexibleIntIfPresent(forKeys: [.difficulty])
        xpBase = try container.decodeFlexibleIntIfPresent(forKeys: [.xpBase])
        xpPerObjective = try container.decodeFlexibleIntIfPresent(forKeys: [.xpPerObjective])
        objectives = try container.decodeFlexibleObjectiveArrayIfPresent(forKeys: [.objectives])
        status = try container.decodeFlexibleStringIfPresent(forKeys: [.status])
        dueDate = try container.decodeFlexibleStringIfPresent(forKeys: [.dueDate])
        dueTime = try container.decodeFlexibleStringIfPresent(forKeys: [.dueTime])
        dueAt = try container.decodeFlexibleStringIfPresent(forKeys: [.dueAt])
        dueDateTime = try container.decodeFlexibleStringIfPresent(forKeys: [.dueDateTime])
        overdueThresholdDays = try container.decodeFlexibleIntIfPresent(forKeys: [.overdueThresholdDays])
        overdueEscalationDays = try container.decodeFlexibleIntIfPresent(forKeys: [.overdueEscalationDays])
        urgencyLevel = try container.decodeFlexibleStringIfPresent(forKeys: [.urgencyLevel])
        priority = try container.decodeFlexibleIntIfPresent(forKeys: [.priority])
        if container.contains(.snooze) {
            if try container.decodeNil(forKey: .snooze) {
                snooze = .null
            } else {
                snooze = try container.decode(JSONValue.self, forKey: .snooze)
            }
        } else {
            let legacyUntil = try container.decodeFlexibleStringIfPresent(forKeys: [.snoozedUntil])
            let legacyType = try container.decodeFlexibleStringIfPresent(forKeys: [.snoozeType])
            snooze = QuestDTO.makeLegacySnooze(until: legacyUntil, type: legacyType)
        }
        recurringRule = try container.decodeIfPresent(RecurrenceRuleDTO.self, forKey: .recurringRule)
        template = try container.decodeFlexibleStringIfPresent(forKeys: [.template])
        createdAt = try container.decodeFlexibleStringIfPresent(forKeys: [.createdAt])
        updatedAt = try container.decodeFlexibleStringIfPresent(forKeys: [.updatedAt])
        completedAt = try container.decodeFlexibleStringIfPresent(forKeys: [.completedAt])
        lastProgressAt = try container.decodeFlexibleStringIfPresent(forKeys: [.lastProgressAt])
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encodeIfPresent(importId, forKey: .importId)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(description, forKey: .description)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encodeIfPresent(tags, forKey: .tags)
        try container.encodeIfPresent(difficultyTier, forKey: .difficultyTier)
        try container.encodeIfPresent(difficulty, forKey: .difficulty)
        try container.encodeIfPresent(xpBase, forKey: .xpBase)
        try container.encodeIfPresent(xpPerObjective, forKey: .xpPerObjective)
        try container.encodeIfPresent(objectives, forKey: .objectives)
        try container.encodeIfPresent(status, forKey: .status)
        try container.encodeIfPresent(dueDate, forKey: .dueDate)
        try container.encodeIfPresent(dueTime, forKey: .dueTime)
        try container.encodeIfPresent(overdueThresholdDays, forKey: .overdueThresholdDays)
        try container.encodeIfPresent(overdueEscalationDays, forKey: .overdueEscalationDays)
        try container.encodeIfPresent(urgencyLevel, forKey: .urgencyLevel)
        try container.encodeIfPresent(priority, forKey: .priority)
        try container.encodeIfPresent(snooze, forKey: .snooze)
        try container.encodeIfPresent(recurringRule, forKey: .recurringRule)
        try container.encodeIfPresent(template, forKey: .template)
        try container.encodeIfPresent(createdAt, forKey: .createdAt)
        try container.encodeIfPresent(updatedAt, forKey: .updatedAt)
        try container.encodeIfPresent(completedAt, forKey: .completedAt)
        try container.encodeIfPresent(lastProgressAt, forKey: .lastProgressAt)
    }

    private static func makeLegacySnooze(until: String?, type: String?) -> JSONValue? {
        guard until != nil || type != nil else { return nil }

        var object: [String: JSONValue] = [:]
        if let until {
            object["until"] = .string(until)
        }
        if let type {
            object["type"] = .string(type)
        }
        return .object(object)
    }
}

struct ObjectiveDTO: Codable {
    let id: String?
    let text: String
    let completed: Bool?

    private enum CodingKeys: String, CodingKey {
        case id
        case text
        case title
        case completed
        case done
    }

    init(id: String?, text: String, completed: Bool?) {
        self.id = id
        self.text = text
        self.completed = completed
    }

    init(from decoder: Decoder) throws {
        if let singleValue = try? decoder.singleValueContainer(),
           let text = try? singleValue.decode(String.self) {
            self = ObjectiveDTO(id: nil, text: text, completed: nil)
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeFlexibleStringIfPresent(forKeys: [.id])
        text = try container.decodeFlexibleString(forKeys: [.text, .title])
        completed = try container.decodeFlexibleBoolIfPresent(forKeys: [.completed, .done])
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encode(text, forKey: .text)
        try container.encodeIfPresent(completed, forKey: .completed)
    }
}

struct RecurrenceRuleDTO: Codable {
    let type: String
    let interval: Int?
    let daysOfWeek: [Int]?
    let dayOfMonth: Int?
}

extension RecurrenceRuleDTO {
    private enum CodingKeys: String, CodingKey {
        case type
        case interval
        case daysOfWeek
        case dayOfMonth
    }

    private struct DynamicCodingKeys: CodingKey {
        var stringValue: String
        var intValue: Int?
        init?(stringValue: String) { self.stringValue = stringValue; self.intValue = Int(stringValue) }
        init?(intValue: Int) { self.stringValue = String(intValue); self.intValue = intValue }
    }

    init(from decoder: Decoder) throws {
        // Try object form first
        if let container = try? decoder.container(keyedBy: CodingKeys.self) {
            // If this container actually contains a proper `type`, decode normally
            if let type = try? container.decode(String.self, forKey: .type) {
                let interval = try? container.decodeIfPresent(Int.self, forKey: .interval)
                let days = try? container.decodeIfPresent([Int].self, forKey: .daysOfWeek)
                let dom = try? container.decodeIfPresent(Int.self, forKey: .dayOfMonth)
                self = RecurrenceRuleDTO(type: type, interval: interval, daysOfWeek: days, dayOfMonth: dom)
                return
            } else {
                // Fallback: legacy character-index map like {"0":"d","1":"a",...}
                if let dyn = try? decoder.container(keyedBy: DynamicCodingKeys.self) {
                    // Collect (index, char) pairs for numeric keys
                    var chars: [(Int, String)] = []
                    for key in dyn.allKeys {
                        if let idx = key.intValue, let ch = try? dyn.decode(String.self, forKey: key) {
                            chars.append((idx, ch))
                        }
                    }
                    if !chars.isEmpty {
                        let sorted = chars.sorted { $0.0 < $1.0 }
                        let reconstructed = sorted.map { $0.1 }.joined()
                        self = RecurrenceRuleDTO(type: reconstructed, interval: nil, daysOfWeek: nil, dayOfMonth: nil)
                        return
                    }
                }
            }
        }

        // Try single string form (e.g., "daily")
        if let single = try? decoder.singleValueContainer(), let typeString = try? single.decode(String.self) {
            self = RecurrenceRuleDTO(type: typeString, interval: nil, daysOfWeek: nil, dayOfMonth: nil)
            return
        }

        // As a last resort, default to daily
        self = RecurrenceRuleDTO(type: "daily", interval: 1, daysOfWeek: nil, dayOfMonth: nil)
    }
}

struct SystemStateDTO: Codable {
    let type: String
    let version: Int?
    let exportedAt: String?
    let quests: [QuestDTO]
    let legendLog: [LegendEntryDTO]
    let orbits: [OrbitDTO]
    let orbitAlertPreferences: OrbitAlertPreferencesDTO?

    private enum CodingKeys: String, CodingKey {
        case type
        case version
        case exportedAt
        case quests
        case questsData
        case legendLog
        case legendEntries
        case legend
        case orbits
        case orbitAlertPreferences
    }

    init(
        type: String,
        version: Int?,
        exportedAt: String?,
        quests: [QuestDTO],
        legendLog: [LegendEntryDTO],
        orbits: [OrbitDTO] = [],
        orbitAlertPreferences: OrbitAlertPreferencesDTO? = nil
    ) {
        self.type = type
        self.version = version
        self.exportedAt = exportedAt
        self.quests = quests
        self.legendLog = legendLog
        self.orbits = orbits
        self.orbitAlertPreferences = orbitAlertPreferences
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        type = try container.decodeFlexibleStringIfPresent(forKeys: [.type]) ?? "state"
        version = try container.decodeFlexibleIntIfPresent(forKeys: [.version])
        exportedAt = try container.decodeFlexibleStringIfPresent(forKeys: [.exportedAt])
        quests = try container.decodeFlexibleQuestArray(forKeys: [.quests, .questsData])
        legendLog = try container.decodeFlexibleLegendArrayIfPresent(forKeys: [.legendLog, .legendEntries, .legend]) ?? []
        orbits = try container.decodeIfPresent([OrbitDTO].self, forKey: .orbits) ?? []
        orbitAlertPreferences = try container.decodeIfPresent(OrbitAlertPreferencesDTO.self, forKey: .orbitAlertPreferences)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(type, forKey: .type)
        try container.encodeIfPresent(version, forKey: .version)
        try container.encodeIfPresent(exportedAt, forKey: .exportedAt)
        try container.encode(quests, forKey: .quests)
        try container.encode(legendLog, forKey: .legendLog)
        try container.encode(orbits, forKey: .orbits)
        try container.encodeIfPresent(orbitAlertPreferences, forKey: .orbitAlertPreferences)
    }
}

struct OrbitDTO: Codable {
    let id: String?
    let title: String
    let targetAt: String?
    let anchorType: String?
    let state: String?
    let note: String?
    let createdAt: String?
    let archivedAt: String?
    let reminderMode: String?
    let customReminderOffsets: [Int]?
    let sourceEventIdentifier: String?
}

struct OrbitAlertPreferencesDTO: Codable {
    let defaultReminderOffsets: [Int]
}

struct LegendEntryDTO: Codable {
    let id: String?
    let questId: String?
    let title: String
    let category: String?
    let difficultyTier: Int?
    let difficulty: Int?
    let xpEarned: Int
    let completedAt: String
    let momentumBonusApplied: Bool?

    private enum CodingKeys: String, CodingKey {
        case id
        case questId
        case questStableId
        case title
        case category
        case difficultyTier
        case difficulty
        case xpEarned
        case completedAt
        case momentumBonusApplied
    }

    init(
        id: String?,
        questId: String?,
        title: String,
        category: String?,
        difficultyTier: Int?,
        difficulty: Int?,
        xpEarned: Int,
        completedAt: String,
        momentumBonusApplied: Bool?
    ) {
        self.id = id
        self.questId = questId
        self.title = title
        self.category = category
        self.difficultyTier = difficultyTier
        self.difficulty = difficulty
        self.xpEarned = xpEarned
        self.completedAt = completedAt
        self.momentumBonusApplied = momentumBonusApplied
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        id = try container.decodeFlexibleStringIfPresent(forKeys: [.id])
        questId = try container.decodeFlexibleStringIfPresent(forKeys: [.questId, .questStableId])
        title = try container.decodeFlexibleString(forKeys: [.title])
        category = try container.decodeFlexibleStringIfPresent(forKeys: [.category])
        difficultyTier = try container.decodeFlexibleIntIfPresent(forKeys: [.difficultyTier])
        difficulty = try container.decodeFlexibleIntIfPresent(forKeys: [.difficulty])
        xpEarned = try container.decodeFlexibleInt(forKeys: [.xpEarned])
        completedAt = try container.decodeFlexibleString(forKeys: [.completedAt])
        momentumBonusApplied = try container.decodeFlexibleBoolIfPresent(forKeys: [.momentumBonusApplied])
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(id, forKey: .id)
        try container.encodeIfPresent(questId, forKey: .questId)
        try container.encode(title, forKey: .title)
        try container.encodeIfPresent(category, forKey: .category)
        try container.encodeIfPresent(difficultyTier, forKey: .difficultyTier)
        try container.encodeIfPresent(difficulty, forKey: .difficulty)
        try container.encode(xpEarned, forKey: .xpEarned)
        try container.encode(completedAt, forKey: .completedAt)
        try container.encodeIfPresent(momentumBonusApplied, forKey: .momentumBonusApplied)
    }
}

private extension KeyedDecodingContainer {
    func decodeFlexibleStringIfPresent(forKeys keys: [K]) throws -> String? {
        for key in keys {
            if let value = try? decodeIfPresent(String.self, forKey: key) {
                return value
            }
            if let value = try? decodeIfPresent(Int.self, forKey: key) {
                return String(value)
            }
            if let value = try? decodeIfPresent(Double.self, forKey: key) {
                return String(value)
            }
            if let value = try? decodeIfPresent(Bool.self, forKey: key) {
                return String(value)
            }
        }
        return nil
    }

    func decodeFlexibleString(forKeys keys: [K]) throws -> String {
        if let value = try decodeFlexibleStringIfPresent(forKeys: keys) {
            return value
        }

        let context = DecodingError.Context(codingPath: codingPath, debugDescription: "Missing string for keys: \(keys.map(\.stringValue).joined(separator: ", "))")
        throw DecodingError.keyNotFound(keys[0], context)
    }

    func decodeFlexibleIntIfPresent(forKeys keys: [K]) throws -> Int? {
        for key in keys {
            if let value = try? decodeIfPresent(Int.self, forKey: key) {
                return value
            }
            if let value = try? decodeIfPresent(String.self, forKey: key),
               let intValue = Int(value.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return intValue
            }
            if let value = try? decodeIfPresent(Double.self, forKey: key) {
                return Int(value)
            }
        }
        return nil
    }

    func decodeFlexibleInt(forKeys keys: [K]) throws -> Int {
        if let value = try decodeFlexibleIntIfPresent(forKeys: keys) {
            return value
        }

        let context = DecodingError.Context(codingPath: codingPath, debugDescription: "Missing int for keys: \(keys.map(\.stringValue).joined(separator: ", "))")
        throw DecodingError.keyNotFound(keys[0], context)
    }

    func decodeFlexibleBoolIfPresent(forKeys keys: [K]) throws -> Bool? {
        for key in keys {
            if let value = try? decodeIfPresent(Bool.self, forKey: key) {
                return value
            }
            if let value = try? decodeIfPresent(Int.self, forKey: key) {
                return value != 0
            }
            if let value = try? decodeIfPresent(String.self, forKey: key) {
                switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
                case "true", "1", "yes":
                    return true
                case "false", "0", "no":
                    return false
                default:
                    continue
                }
            }
        }
        return nil
    }

    func decodeFlexibleStringArrayIfPresent(forKeys keys: [K]) throws -> [String]? {
        for key in keys {
            if let value = try? decodeIfPresent([String].self, forKey: key) {
                return value
            }
            if let value = try? decodeIfPresent(String.self, forKey: key) {
                return value
                    .split(separator: ",")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
        }
        return nil
    }

    func decodeFlexibleObjectiveArrayIfPresent(forKeys keys: [K]) throws -> [ObjectiveDTO]? {
        for key in keys {
            if let value = try? decodeIfPresent([ObjectiveDTO].self, forKey: key) {
                return value
            }
            if let value = try? decodeIfPresent([String].self, forKey: key) {
                return value.map { ObjectiveDTO(id: nil, text: $0, completed: nil) }
            }
        }
        return nil
    }

    func decodeFlexibleJSONValueIfPresent(forKeys keys: [K]) throws -> JSONValue? {
        for key in keys where contains(key) {
            if try decodeNil(forKey: key) {
                return .null
            }
            if let value = try? decode(JSONValue.self, forKey: key) {
                return value
            }
        }
        return nil
    }

    func decodeFlexibleQuestArray(forKeys keys: [K]) throws -> [QuestDTO] {
        for key in keys {
            if let value = try? decodeIfPresent([QuestDTO].self, forKey: key) {
                return value
            }
        }

        let context = DecodingError.Context(codingPath: codingPath, debugDescription: "Missing quests array.")
        throw DecodingError.keyNotFound(keys[0], context)
    }

    func decodeFlexibleLegendArrayIfPresent(forKeys keys: [K]) throws -> [LegendEntryDTO]? {
        for key in keys {
            if let value = try? decodeIfPresent([LegendEntryDTO].self, forKey: key) {
                return value
            }
        }
        return nil
    }
}
