import Foundation
import SwiftData

enum QuestForgeImportMode: String, Identifiable {
    case quests
    case fullState

    var id: String { rawValue }

    var title: String {
        switch self {
        case .quests:
            return "Import Quests"
        case .fullState:
            return "Import Full State"
        }
    }

    var successTitle: String {
        switch self {
        case .quests:
            return "Quest import complete."
        case .fullState:
            return "Full state restored."
        }
    }

    var instructions: String {
        switch self {
        case .quests:
            return "Paste or choose generated quest-package JSON. Duplicate quests replace existing quests by importId when available, otherwise by stable id."
        case .fullState:
            return "Paste or choose a full-state QuestForge export. This replaces the current local quests and legend log after validation succeeds."
        }
    }
}

struct QuestImportReport {
    let importedCount: Int
    let insertedCount: Int
    let replacedCount: Int

    var message: String {
        var parts: [String] = ["\(importedCount) quest\(importedCount == 1 ? "" : "s") processed"]
        if insertedCount > 0 {
            parts.append("\(insertedCount) added")
        }
        if replacedCount > 0 {
            parts.append("\(replacedCount) replaced as duplicate\(replacedCount == 1 ? "" : "s")")
        }
        if replacedCount == 0 {
            parts.append("no duplicates found")
        }
        return parts.joined(separator: ", ") + "."
    }
}

struct FullStateImportReport {
    let questCount: Int
    let legendEntryCount: Int

    var message: String {
        "\(questCount) quest\(questCount == 1 ? "" : "s") and \(legendEntryCount) legend entr\(legendEntryCount == 1 ? "y" : "ies") restored."
    }
}

enum QuestForgeImportError: LocalizedError {
    case invalidJSON(String)
    case unsupportedSchema(expected: QuestForgeImportMode, details: String)
    case invalidDueSchedule(String)

    var errorDescription: String? {
        switch self {
        case .invalidJSON(let details):
            return "Invalid JSON: \(details)"
        case .unsupportedSchema(let expected, let details):
            return "Unsupported schema for \(expected.title.lowercased()): \(details)"
        case .invalidDueSchedule(let details):
            return "Invalid due schedule: \(details)"
        }
    }
}

enum QuestForgeImportParser {
    static func parseQuestPackage(data: Data) throws -> [QuestDTO] {
        let normalizedData = try validatedJSONData(from: data)
        let decoder = JSONDecoder()

        do {
            return try decoder.decode([QuestDTO].self, from: normalizedData)
        } catch let arrayError {
            do {
                return [try decoder.decode(QuestDTO.self, from: normalizedData)]
            } catch {
                throw QuestForgeImportError.unsupportedSchema(
                    expected: .quests,
                    details: describePrimaryError(arrayError, fallback: error)
                )
            }
        }
    }

    static func parseFullState(data: Data) throws -> SystemStateDTO {
        let normalizedData = try validatedJSONData(from: data)
        let decoder = JSONDecoder()

        do {
            return try decoder.decode(SystemStateDTO.self, from: normalizedData)
        } catch let decodingError as DecodingError {
            throw QuestForgeImportError.unsupportedSchema(
                expected: .fullState,
                details: describe(decodingError)
            )
        } catch {
            throw QuestForgeImportError.unsupportedSchema(
                expected: .fullState,
                details: error.localizedDescription
            )
        }
    }

    static func errorMessage(for error: Error) -> String {
        if let importError = error as? QuestForgeImportError {
            return importError.errorDescription ?? "Import failed."
        }
        if let decodingError = error as? DecodingError {
            return "Unsupported schema: \(describe(decodingError))."
        }
        return "Import failed: \(error.localizedDescription)"
    }

    private static func validatedJSONData(from data: Data) throws -> Data {
        let normalizedData = normalized(data: data)
        do {
            _ = try JSONSerialization.jsonObject(with: normalizedData)
            return normalizedData
        } catch {
            throw QuestForgeImportError.invalidJSON(error.localizedDescription)
        }
    }

    private static func normalized(data: Data) -> Data {
        var data = data
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            data.removeFirst(3)
        }
        return data
    }

    private static func describePrimaryError(_ primary: Error, fallback: Error) -> String {
        if let decodingError = primary as? DecodingError {
            return describe(decodingError)
        }
        if let decodingError = fallback as? DecodingError {
            return describe(decodingError)
        }
        return primary.localizedDescription
    }

    private static func describe(_ error: DecodingError) -> String {
        switch error {
        case .typeMismatch(let type, let context):
            return "type mismatch for \(type) at \(codingPath(context.codingPath)): \(context.debugDescription)"
        case .valueNotFound(let type, let context):
            return "missing \(type) at \(codingPath(context.codingPath)): \(context.debugDescription)"
        case .keyNotFound(let key, let context):
            return "missing key '\(key.stringValue)' at \(codingPath(context.codingPath)): \(context.debugDescription)"
        case .dataCorrupted(let context):
            return "invalid data near \(codingPath(context.codingPath)): \(context.debugDescription)"
        @unknown default:
            return "unknown decoding error"
        }
    }

    private static func codingPath(_ codingPath: [CodingKey]) -> String {
        guard !codingPath.isEmpty else {
            return "root"
        }

        return codingPath.map(\.stringValue).joined(separator: ".")
    }
}

enum QuestForgeImportRunner {
    static func runImport(mode: QuestForgeImportMode, data: Data, modelContext: ModelContext) -> String {
        let engine = ImportEngine(modelContext: modelContext)

        do {
            switch mode {
            case .quests:
                let questDTOs = try QuestForgeImportParser.parseQuestPackage(data: data)
                let report = try engine.importQuestDefinitions(dtos: questDTOs)
                return "\(mode.successTitle) \(report.message)"
            case .fullState:
                let stateDTO = try QuestForgeImportParser.parseFullState(data: data)
                let report = try engine.importSystemState(dto: stateDTO)
                return "\(mode.successTitle) \(report.message)"
            }
        } catch {
            return QuestForgeImportParser.errorMessage(for: error)
        }
    }

    static func runImport(mode: QuestForgeImportMode, json: String, modelContext: ModelContext) -> String {
        guard let data = json.data(using: .utf8) else {
            return "Invalid text encoding."
        }

        return runImport(mode: mode, data: data, modelContext: modelContext)
    }
}

@Observable
final class ImportEngine {
    private var modelContext: ModelContext
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    // ── Step 9: mergeObjectives Algorithm ───────────
    
    func mergeObjectives(existing: [Objective], incoming: [ObjectiveDTO]) -> [Objective] {
        var existingById: [String: Objective] = [:]
        for obj in existing {
            existingById[obj.id] = obj
        }
        
        var merged: [Objective] = []
        
        for incObj in incoming {
            var match: Objective? = nil
            
            // 1. Primary match: by stable ID
            if let id = incObj.id, let existingMatch = existingById[id] {
                match = existingMatch
                existingById.removeValue(forKey: id)
            }
            
            // 2. Fallback match: by exact text
            if match == nil {
                let incomingTextTrimmed = incObj.text.trimmingCharacters(in: .whitespacesAndNewlines)
                if let foundId = existingById.first(where: { $1.text.trimmingCharacters(in: .whitespacesAndNewlines) == incomingTextTrimmed })?.key {
                    match = existingById[foundId]
                    existingById.removeValue(forKey: foundId)
                }
            }
            
            if let match = match {
                // Preserve completed state, update text
                merged.append(Objective(
                    id: match.id,
                    text: incObj.text,
                    completed: match.completed
                ))
            } else {
                // New objective
                merged.append(Objective(
                    id: incObj.id ?? UUID().uuidString,
                    text: incObj.text,
                    completed: incObj.completed ?? false
                ))
            }
        }
        
        // 3. Append remaining unmatched existing (local) objectives
        for remaining in existingById.values {
            merged.append(remaining)
        }
        
        return merged
    }
    
    // ── Step 10: amendQuest ─────────────────────────
    
    func amendQuest(existing: Quest, dto: QuestDTO) throws {
        let questEngine = QuestEngine(modelContext: modelContext)

        // Definition updates (overwrite)
        existing.title = dto.title
        existing.questDescription = dto.description ?? ""
        existing.category = dto.category ?? ""
        existing.tags = dto.tags ?? []
        
        let tier = dto.difficultyTier ?? dto.difficulty ?? 2
        existing.difficultyTier = tier
        
        existing.xpBase = dto.xpBase ?? AppConstants.XP_DEFAULT_BASE
        existing.xpPerObjective = dto.xpPerObjective ?? AppConstants.XP_DEFAULT_PER_OBJECTIVE
        
        let dueSchedule = try DateHelpers.parseDueSchedule(
            dueDate: dto.dueDate,
            dueTime: dto.dueTime,
            dueAt: dto.dueAt,
            dueDateTime: dto.dueDateTime
        )
        existing.dueDate = dueSchedule?.date
        existing.dueTimeMinutes = dueSchedule?.timeMinutes
        
        existing.overdueThresholdDays = dto.overdueThresholdDays
        existing.overdueEscalationDays = dto.overdueEscalationDays
        
        if let status = dto.status {
            existing.statusRaw = QuestStatus.storageValue(from: status)
        }
        if let urgencyLevel = dto.urgencyLevel {
            existing.urgencyRaw = Urgency.storageValue(from: urgencyLevel)
        }
        if let priority = dto.priority {
            existing.priorityRaw = priority
        }
        if let snooze = dto.snooze {
            applySnooze(snooze, to: existing)
        }
        
        if let ruleDTO = dto.recurringRule {
            existing.recurringRule = RecurrenceRule(
                type: RecurrenceType(rawValue: ruleDTO.type) ?? .daily,
                interval: ruleDTO.interval ?? 1,
                daysOfWeek: ruleDTO.daysOfWeek,
                dayOfMonth: ruleDTO.dayOfMonth
            )
        }
        
        existing.template = dto.template
        
        // Identity update
        if let impIdx = dto.importId {
            existing.importId = impIdx
        }
        
        // Logic Merge
        if let incomingObjs = dto.objectives {
            existing.decodedObjectives = mergeObjectives(existing: existing.decodedObjectives, incoming: incomingObjs)
        }

        questEngine.refreshScheduleStatus(for: existing)
        if let updatedAt = dto.updatedAt.flatMap(DateHelpers.parseISO) {
            existing.updatedAt = updatedAt
        } else {
            existing.touchUpdatedAt()
        }
    }
    
    // ── Step 11: importQuestDefinitions ───────────
    
    func importQuestDefinitions(dtos: [QuestDTO]) throws -> QuestImportReport {
        var insertedCount = 0
        var replacedCount = 0

        do {
            for dto in dtos {
                let matches = try matchingQuests(for: dto)
                let existing = matches.first

                if let existingQuest = existing {
                    try amendQuest(existing: existingQuest, dto: dto)
                    for duplicate in matches.dropFirst() {
                        modelContext.delete(duplicate)
                    }
                    replacedCount += 1
                } else {
                    let newQuest = Quest()
                    newQuest.stableId = dto.id ?? UUID().uuidString
                    try amendQuest(existing: newQuest, dto: dto)
                    modelContext.insert(newQuest)
                    insertedCount += 1
                }
            }

            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "import quest definitions")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
            return QuestImportReport(
                importedCount: dtos.count,
                insertedCount: insertedCount,
                replacedCount: replacedCount
            )
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "import quest definitions", error: error)
            throw error
        }
    }
    
    // ── Step 12: importSystemState ───────────────────
    
    func importSystemState(dto: SystemStateDTO) throws -> FullStateImportReport {
        do {
            // Warning: This wipes current state entirely
            try modelContext.delete(model: Quest.self)
            try modelContext.delete(model: LegendEntry.self)
            try modelContext.delete(model: Orbit.self)
            
            // 1. Import Quests
            for questDTO in dto.quests {
                let newQuest = Quest()
                newQuest.stableId = questDTO.id ?? UUID().uuidString
                try amendQuest(existing: newQuest, dto: questDTO)
                
                // Override progress fields for full state restore
                if let statusStr = questDTO.status {
                    newQuest.statusRaw = QuestStatus.storageValue(from: statusStr)
                }
                if let completedAtStr = questDTO.completedAt {
                    newQuest.completedAt = DateHelpers.parseISO(completedAtStr)
                }
                if let lastProgressAtStr = questDTO.lastProgressAt {
                    newQuest.lastProgressAt = DateHelpers.parseISO(lastProgressAtStr) ?? .now
                }
                if let createdAtStr = questDTO.createdAt {
                    newQuest.createdAt = DateHelpers.parseISO(createdAtStr) ?? .now
                }

                QuestEngine(modelContext: modelContext).refreshScheduleStatus(for: newQuest)
                if let updatedAt = questDTO.updatedAt.flatMap(DateHelpers.parseISO) {
                    newQuest.updatedAt = updatedAt
                } else {
                    newQuest.updatedAt = newQuest.fallbackUpdatedAt
                }
                
                modelContext.insert(newQuest)
            }
            
            // 2. Import Legend Log
            for logDTO in dto.legendLog {
                let entry = LegendEntry(
                    id: logDTO.id ?? UUID().uuidString,
                    questStableId: logDTO.questId ?? "",
                    title: logDTO.title,
                    category: logDTO.category ?? "",
                    difficultyTier: logDTO.difficultyTier ?? logDTO.difficulty ?? 2,
                    xpEarned: logDTO.xpEarned,
                    completedAt: DateHelpers.parseISO(logDTO.completedAt) ?? .now,
                    momentumBonusApplied: logDTO.momentumBonusApplied ?? false
                )
                modelContext.insert(entry)
            }

            for orbitDTO in dto.orbits {
                let createdAt = orbitDTO.createdAt.flatMap(DateHelpers.parseISO) ?? .now
                let orbit = Orbit(
                    stableId: orbitDTO.id ?? UUID().uuidString,
                    title: orbitDTO.title,
                    targetAt: orbitDTO.targetAt.flatMap(DateHelpers.parseISO) ?? createdAt,
                    anchorType: OrbitAnchorType(rawValue: orbitDTO.anchorType ?? "") ?? .hardEvent,
                    state: OrbitState(rawValue: orbitDTO.state ?? "") ?? (orbitDTO.archivedAt == nil ? .active : .archived),
                    note: orbitDTO.note ?? "",
                    createdAt: createdAt,
                    archivedAt: orbitDTO.archivedAt.flatMap(DateHelpers.parseISO),
                    reminderMode: OrbitReminderMode(rawValue: orbitDTO.reminderMode ?? "") ?? .inheritGlobal,
                    customReminderOffsets: orbitDTO.customReminderOffsets,
                    sourceEventIdentifier: orbitDTO.sourceEventIdentifier
                )
                modelContext.insert(orbit)
            }

            if let orbitAlertPreferences = dto.orbitAlertPreferences {
                OrbitAlertPreferences(
                    defaultReminderOffsets: orbitAlertPreferences.defaultReminderOffsets
                ).save()
            }
            
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "import full state")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
            return FullStateImportReport(
                questCount: dto.quests.count,
                legendEntryCount: dto.legendLog.count
            )
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "import full state", error: error)
            throw error
        }
    }

    private func matchingQuests(for dto: QuestDTO) throws -> [Quest] {
        var matches: [Quest] = []

        if let importId = dto.importId {
            let predicate = #Predicate<Quest> { $0.importId == importId }
            let descriptor = FetchDescriptor<Quest>(predicate: predicate)
            matches.append(contentsOf: try modelContext.fetch(descriptor))
        }

        if let stableId = dto.id {
            let predicate = #Predicate<Quest> { $0.stableId == stableId }
            let descriptor = FetchDescriptor<Quest>(predicate: predicate)
            matches.append(contentsOf: try modelContext.fetch(descriptor))
        }

        var seen = Set<ObjectIdentifier>()
        return matches
            .filter { seen.insert(ObjectIdentifier($0)).inserted }
            .sorted(by: preferredQuestOrder)
    }

    private func preferredQuestOrder(_ lhs: Quest, _ rhs: Quest) -> Bool {
        if lhs.lastProgressAt != rhs.lastProgressAt {
            return lhs.lastProgressAt > rhs.lastProgressAt
        }
        if lhs.createdAt != rhs.createdAt {
            return lhs.createdAt < rhs.createdAt
        }
        if lhs.stableId != rhs.stableId {
            return lhs.stableId < rhs.stableId
        }
        return (lhs.importId ?? "") < (rhs.importId ?? "")
    }

    private func applySnooze(_ snooze: JSONValue, to quest: Quest) {
        quest.snooze = snooze

        if case .null = snooze {
            quest.snoozedUntil = nil
            quest.snoozeTypeRaw = nil
            return
        }

        quest.snoozedUntil = snooze.untilString.flatMap(DateHelpers.parseISO)
        quest.snoozeTypeRaw = snooze.typeString.map(SnoozeType.storageValue(from:))
    }
}

// ── Helpers ─────────────────────────────────────

struct DateHelpers {
    struct ParsedDueSchedule {
        let date: Date
        let timeMinutes: Int?
    }

    nonisolated static func makeISOFormatter() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }
    
    nonisolated static func makeISONoFractionFormatter() -> ISO8601DateFormatter {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }
    
    nonisolated static func parseYYYYMMDD(_ str: String) -> Date? {
        let parts = str
            .split(separator: "-")
            .compactMap { Int($0) }

        guard parts.count == 3 else { return nil }

        var components = DateComponents()
        components.year = parts[0]
        components.month = parts[1]
        components.day = parts[2]
        components.hour = 12
        components.minute = 0
        components.second = 0

        return Calendar.current.date(from: components)
    }
    
    nonisolated static func parseISO(_ str: String) -> Date? {
        if let d = makeISOFormatter().date(from: str) { return d }
        return makeISONoFractionFormatter().date(from: str)
    }

    nonisolated static func normalizedDateOnly(_ date: Date) -> Date {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return Calendar.current.date(from: DateComponents(
            year: components.year,
            month: components.month,
            day: components.day,
            hour: 12,
            minute: 0,
            second: 0
        )) ?? date
    }

    nonisolated static func parseDueSchedule(
        dueDate: String?,
        dueTime: String?,
        dueAt: String?,
        dueDateTime: String?
    ) throws -> ParsedDueSchedule? {
        let dueDate = dueDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        let dueTime = dueTime?.trimmingCharacters(in: .whitespacesAndNewlines)
        let dueAt = dueAt?.trimmingCharacters(in: .whitespacesAndNewlines)
        let dueDateTime = dueDateTime?.trimmingCharacters(in: .whitespacesAndNewlines)

        let hasDateOnlyFields = !(dueDate?.isEmpty ?? true) || !(dueTime?.isEmpty ?? true)
        let isoSource = [dueAt, dueDateTime]
            .compactMap { $0 }
            .first { !$0.isEmpty }

        if isoSource != nil && hasDateOnlyFields {
            throw QuestForgeImportError.invalidDueSchedule(
                "Provide either dueDate/dueTime or dueAt/dueDateTime, not both."
            )
        }

        if let isoSource {
            guard let parsed = parseISO(isoSource) else {
                throw QuestForgeImportError.invalidDueSchedule("Could not parse ISO due datetime '\(isoSource)'.")
            }

            return ParsedDueSchedule(
                date: normalizedDateOnly(parsed),
                timeMinutes: timeMinutes(for: parsed)
            )
        }

        guard let dueDate, !dueDate.isEmpty else {
            if let dueTime, !dueTime.isEmpty {
                throw QuestForgeImportError.invalidDueSchedule("A dueTime requires a dueDate.")
            }
            return nil
        }

        if let dateOnly = parseYYYYMMDD(dueDate) {
            let parsedTime = try dueTime.flatMap(parseTimeString(_:))
            return ParsedDueSchedule(date: dateOnly, timeMinutes: parsedTime)
        }

        if let parsedLegacyISO = parseISO(dueDate) {
            if let dueTime, !dueTime.isEmpty {
                throw QuestForgeImportError.invalidDueSchedule(
                    "Legacy ISO dueDate cannot be combined with a separate dueTime."
                )
            }

            return ParsedDueSchedule(
                date: normalizedDateOnly(parsedLegacyISO),
                timeMinutes: timeMinutes(for: parsedLegacyISO)
            )
        }

        throw QuestForgeImportError.invalidDueSchedule("Could not parse dueDate '\(dueDate)'.")
    }

    nonisolated static func parseTimeString(_ value: String) throws -> Int {
        let components = value.split(separator: ":")
        guard components.count == 2,
              let hour = Int(components[0]),
              let minute = Int(components[1]),
              (0...23).contains(hour),
              (0...59).contains(minute) else {
            throw QuestForgeImportError.invalidDueSchedule("Could not parse dueTime '\(value)'. Expected HH:mm.")
        }

        return (hour * 60) + minute
    }

    nonisolated static func formatTimeString(_ minutes: Int) -> String {
        let hour = minutes / 60
        let minute = minutes % 60
        return String(format: "%02d:%02d", hour, minute)
    }

    nonisolated static func timeMinutes(for date: Date) -> Int {
        let components = Calendar.current.dateComponents([.hour, .minute], from: date)
        let hour = components.hour ?? 0
        let minute = components.minute ?? 0
        return (hour * 60) + minute
    }

    nonisolated static func combinedLocalDate(dueDate: Date, timeMinutes: Int) -> Date? {
        let dateComponents = Calendar.current.dateComponents([.year, .month, .day], from: dueDate)
        return Calendar.current.date(from: DateComponents(
            year: dateComponents.year,
            month: dateComponents.month,
            day: dateComponents.day,
            hour: timeMinutes / 60,
            minute: timeMinutes % 60,
            second: 0
        ))
    }

    nonisolated static func defaultDueTimeSelection(on date: Date) -> Date {
        combinedLocalDate(dueDate: date, timeMinutes: 9 * 60) ?? date
    }

    nonisolated static func normalizedDueSchedule(date: Date?, timeMinutes: Int?) -> ParsedDueSchedule? {
        guard let date else {
            return nil
        }

        return ParsedDueSchedule(
            date: normalizedDateOnly(date),
            timeMinutes: timeMinutes
        )
    }
}
