import Foundation
import SwiftData

struct LegendDayExportDTO: Codable {
    let type: String
    let date: String
    let exportedAt: String
    let timeZone: String
    let entryCount: Int
    let totalXP: Int
    let entries: [LegendDayEntryDTO]
}

struct LegendDayEntryDTO: Codable {
    let id: String
    let questStableId: String
    let title: String
    let category: String
    let difficultyTier: Int
    let xpEarned: Int
    let completedAt: String
    let completedTime: String
    let momentumBonusApplied: Bool
}

@Observable
final class ExportEngine {
    private var modelContext: ModelContext
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    // ── Step 13: Full State Export ──────────────────
    
    func exportFullState() throws -> String {
        let questFetch = FetchDescriptor<Quest>()
        let quests = try modelContext.fetch(questFetch)
        
        let legendFetch = FetchDescriptor<LegendEntry>()
        let legendEntries = try modelContext.fetch(legendFetch)

        let orbitFetch = FetchDescriptor<Orbit>(sortBy: [SortDescriptor(\Orbit.createdAt)])
        let orbits = try modelContext.fetch(orbitFetch)
        
        let questDTOs = quests.map { q in
            QuestDTO(
                id: q.stableId,
                importId: q.importId,
                title: q.title,
                description: q.questDescription,
                category: q.category,
                tags: q.tags,
                difficultyTier: q.difficultyTier,
                difficulty: q.difficultyTier,
                xpBase: q.xpBase,
                xpPerObjective: q.xpPerObjective,
                objectives: q.decodedObjectives.map { ObjectiveDTO(id: $0.id, text: $0.text, completed: $0.completed) },
                status: q.statusRaw,
                dueDate: q.dueDate.flatMap(DateHelpers.formatYYYYMMDD),
                dueTime: q.dueTimeMinutes.map(DateHelpers.formatTimeString),
                overdueThresholdDays: q.overdueThresholdDays,
                overdueEscalationDays: q.overdueEscalationDays,
                urgencyLevel: q.urgencyRaw,
                priority: q.priorityRaw,
                snooze: q.exportedSnooze,
                recurringRule: q.recurringRule.flatMap { RecurrenceRuleDTO(type: $0.type.rawValue, interval: $0.interval, daysOfWeek: $0.daysOfWeek, dayOfMonth: $0.dayOfMonth) },
                template: q.template,
                createdAt: DateHelpers.formatISO(q.createdAt),
                updatedAt: q.updatedAt.map(DateHelpers.formatISO),
                completedAt: q.completedAt.flatMap { DateHelpers.formatISO($0) },
                lastProgressAt: DateHelpers.formatISO(q.lastProgressAt)
            )
        }
        
        let legendDTOs = legendEntries.map { l in
            LegendEntryDTO(
                id: l.id,
                questId: l.questStableId,
                title: l.title,
                category: l.category,
                difficultyTier: l.difficultyTier,
                difficulty: l.difficultyTier,
                xpEarned: l.xpEarned,
                completedAt: DateHelpers.formatISO(l.completedAt),
                momentumBonusApplied: l.momentumBonusApplied
            )
        }

        let orbitDTOs = orbits.map { orbit in
            OrbitDTO(
                id: orbit.stableId,
                title: orbit.title,
                targetAt: DateHelpers.formatISO(orbit.targetAt),
                anchorType: orbit.anchorType.rawValue,
                state: orbit.state.rawValue,
                note: orbit.note,
                createdAt: DateHelpers.formatISO(orbit.createdAt),
                archivedAt: orbit.archivedAt.map(DateHelpers.formatISO),
                reminderMode: orbit.reminderMode.rawValue,
                customReminderOffsets: orbit.customReminderOffsets,
                sourceEventIdentifier: orbit.sourceEventIdentifier
            )
        }
        
        let state = SystemStateDTO(
            type: "state",
            version: 3,
            exportedAt: DateHelpers.formatISO(Date()),
            quests: questDTOs,
            legendLog: legendDTOs,
            orbits: orbitDTOs,
            orbitAlertPreferences: OrbitAlertPreferencesDTO(
                defaultReminderOffsets: OrbitAlertPreferences.load().defaultReminderOffsets
            )
        )
        
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(state)
        _ = try QuestForgeImportParser.parseFullState(data: data)
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    func exportLegendLog(for day: Date) throws -> String {
        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: day)
        guard let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay) else {
            throw CocoaError(.coderInvalidValue)
        }

        let predicate = #Predicate<LegendEntry> {
            $0.completedAt >= startOfDay && $0.completedAt < endOfDay
        }
        let descriptor = FetchDescriptor<LegendEntry>(
            predicate: predicate,
            sortBy: [SortDescriptor(\LegendEntry.completedAt)]
        )
        let entries = try modelContext.fetch(descriptor)

        let payload = LegendDayExportDTO(
            type: "legend-day-export",
            date: DateHelpers.formatYYYYMMDD(startOfDay),
            exportedAt: DateHelpers.formatISO(.now),
            timeZone: TimeZone.current.identifier,
            entryCount: entries.count,
            totalXP: entries.reduce(0) { $0 + $1.xpEarned },
            entries: entries.map { entry in
                LegendDayEntryDTO(
                    id: entry.id,
                    questStableId: entry.questStableId,
                    title: entry.title,
                    category: entry.category,
                    difficultyTier: entry.difficultyTier,
                    xpEarned: entry.xpEarned,
                    completedAt: DateHelpers.formatISO(entry.completedAt),
                    completedTime: DateHelpers.formatLocalTime(entry.completedAt),
                    momentumBonusApplied: entry.momentumBonusApplied
                )
            }
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(payload)
        return String(data: data, encoding: .utf8) ?? "{}"
    }
}

// ── Date Formatting Helpers ─────────────────────

extension DateHelpers {
    nonisolated static func formatYYYYMMDD(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: date)
    }
    
    nonisolated static func formatISO(_ date: Date) -> String {
        return makeISOFormatter().string(from: date)
    }

    nonisolated static func formatLocalTime(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }
}
