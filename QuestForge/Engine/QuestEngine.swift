import Foundation
import SwiftData
import Observation

@Observable
final class QuestEngine {
    private var modelContext: ModelContext
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    // ── Step 15: CRUD Operations ────────────────────
    
    func createQuest(
        title: String,
        description: String = "",
        category: String = "",
        difficulty: DifficultyTier = .easy,
        priority: Priority = .medium,
        dueDate: Date? = nil,
        dueTimeMinutes: Int? = nil,
        objectives: [Objective] = [],
        recurringRule: RecurrenceRule? = nil
    ) -> Quest {
        let normalizedDueSchedule = DateHelpers.normalizedDueSchedule(date: dueDate, timeMinutes: dueTimeMinutes)
        let quest = Quest(
            title: title,
            questDescription: description,
            category: category,
            difficultyTier: difficulty.rawValue,
            objectives: objectives,
            dueDate: normalizedDueSchedule?.date,
            dueTimeMinutes: normalizedDueSchedule?.timeMinutes,
            priority: priority,
            recurringRule: recurringRule
        )
        // Ensure priority is set correctly (constructor defaults)
        quest.priority = priority
        quest.recurrenceProcessed = false
        refreshScheduleStatus(for: quest)
        
        modelContext.insert(quest)
        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "create quest")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {}
        return quest
    }
    
    func saveQuest(_ quest: Quest) {
        let normalizedDueSchedule = DateHelpers.normalizedDueSchedule(
            date: quest.dueDate,
            timeMinutes: quest.dueTimeMinutes
        )
        quest.dueDate = normalizedDueSchedule?.date
        quest.dueTimeMinutes = normalizedDueSchedule?.timeMinutes
        refreshScheduleStatus(for: quest)
        quest.lastProgressAt = .now
        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "save quest")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {}
    }
    
    func deleteQuest(_ quest: Quest) {
        modelContext.delete(quest)
        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "delete quest")
            OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "delete quest", error: error)
        }
    }
    
    // ── Step 16: Toggle Objective & Auto-complete ───
    
    func toggleObjective(quest: Quest, objectiveId: String) {
        let currentState = quest.decodedObjectives.first(where: { $0.id == objectiveId })?.completed ?? false
        _ = setObjectiveCompletion(quest: quest, objectiveId: objectiveId, isCompleted: !currentState)
    }

    @discardableResult
    func setObjectiveCompletion(quest: Quest, objectiveId: String, isCompleted: Bool) -> Bool {
        var objs = quest.decodedObjectives
        guard let index = objs.firstIndex(where: { $0.id == objectiveId }) else {
            return false
        }

        guard objs[index].completed != isCompleted else {
            return true
        }

        let now = Date()
        objs[index].completed = isCompleted
        quest.decodedObjectives = objs
        quest.lastProgressAt = now
        quest.touchUpdatedAt(now)

        if isCompleted {
            checkAutoCompletion(quest: quest)
        } else {
            reopenQuestIfNeeded(quest: quest)
            saveQuest(quest)
        }

        return true
    }
    
    private func checkAutoCompletion(quest: Quest) {
        let objs = quest.decodedObjectives
        if !objs.isEmpty && objs.allSatisfy({ $0.completed }) {
            if quest.status == .active || quest.status == .overdue {
                // Trigger full completion logic (Step 17)
                completeQuest(quest: quest)
            }
        }
    }

    private func reopenQuestIfNeeded(quest: Quest) {
        guard quest.status == .completed else { return }
        quest.completedAt = nil
        quest.status = isOverdue(quest: quest) ? .overdue : .active
    }
    
    // ── Step 17: Complete Quest Logic ────────────────
    
    func completeQuest(quest: Quest) {
        guard quest.status != .completed else { return }

        let completionDate = Date()
        let xpTotal = calculateXP(quest: quest)

        let entry = LegendEntry(
            questStableId: quest.stableId,
            title: quest.title,
            category: quest.category,
            difficultyTier: quest.difficultyTier,
            xpEarned: xpTotal,
            completedAt: completionDate,
            momentumBonusApplied: false // Momentum deferred to Phase 6
        )
        modelContext.insert(entry)

        if applyRecurringCompletion(to: quest, completionDate: completionDate) {
            saveQuest(quest)
        } else {
            quest.status = .completed
            quest.completedAt = completionDate
            quest.lastProgressAt = completionDate
            quest.recurrenceProcessed = false
            saveQuest(quest)
        }
    }
    
    // ── Step 21: XP Calculation Formula ─────────────
    
    func calculateXP(quest: Quest) -> Int {
        let base = quest.xpBase
        let perObj = quest.xpPerObjective
        let objCount = quest.decodedObjectives.count
        let multiplier = quest.difficulty.multiplier
        
        // Basic formula: (base + perObj * count) * multiplier
        let subtotal = Double(base + (perObj * objCount))
        let total = subtotal * multiplier
        
        return Int(total.rounded())
    }
    
    // ── Step 18: Retire & Restore Logic ─────────────
    
    func retireQuest(quest: Quest) {
        quest.status = .retired
        saveQuest(quest)
    }
    
    func restoreQuest(quest: Quest) {
        quest.status = isOverdue(quest: quest) ? .overdue : .active
        saveQuest(quest)
    }
    
    // ── Step 19: Snooze Logic & Expiry Check ─────────
    
    func snoozeQuest(quest: Quest, until date: Date, type: SnoozeType = .soft) {
        quest.status = .snoozed
        quest.snoozedUntil = date
        quest.snoozeType = type
        saveQuest(quest)
    }
    
    func checkSnoozeExpiry() {
        let now = Date()
        let predicate = #Predicate<Quest> { $0.statusRaw == "snoozed" }
        let descriptor = FetchDescriptor<Quest>(predicate: predicate)
        
        if let snoozedQuests = try? modelContext.fetch(descriptor) {
            for q in snoozedQuests {
                if let until = q.snoozedUntil, until <= now {
                    // Wake up
                    q.snoozedUntil = nil
                    q.snoozeType = nil
                    
                    // Determine status after wake
                    q.status = isOverdue(quest: q, now: now) ? .overdue : .active
                }
            }
            do {
                try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "expire snoozed quests")
                OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
            } catch {
                PersistenceEngine.rollback(context: modelContext, operation: "expire snoozed quests", error: error)
            }
        }
    }
    
    // ── Step 20: Overdue Check ───────────────────────
    
    func checkOverdue() {
        let now = Date()
        // Only statuses derived from schedule are normalized here.
        let predicate = #Predicate<Quest> { $0.statusRaw == "active" || $0.statusRaw == "overdue" }
        let descriptor = FetchDescriptor<Quest>(predicate: predicate)
        
        if let scheduledQuests = try? modelContext.fetch(descriptor) {
            for q in scheduledQuests {
                q.status = isOverdue(quest: q, now: now) ? .overdue : .active
            }
            do {
                try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "mark overdue quests")
                OrbitAlertCoordinator.shared.refreshSoon(modelContext: modelContext)
            } catch {
                PersistenceEngine.rollback(context: modelContext, operation: "mark overdue quests", error: error)
            }
        }
    }

    func refreshScheduleStatus(for quest: Quest, now: Date = .now) {
        guard quest.status == .active || quest.status == .overdue else { return }
        quest.status = isOverdue(quest: quest, now: now) ? .overdue : .active
    }

    private func isOverdue(quest: Quest, now: Date = .now) -> Bool {
        DueScheduleLogic.isOverdue(
            status: quest.status,
            dueDate: quest.dueDate,
            dueTimeMinutes: quest.dueTimeMinutes,
            now: now
        )
    }

    private func applyRecurringCompletion(to quest: Quest, completionDate: Date) -> Bool {
        guard let recurringRule = quest.recurringRule,
              let dueDate = quest.dueDate,
              let nextDueDate = RecurrenceScheduleLogic.nextOccurrence(
                after: dueDate,
                dueTimeMinutes: quest.dueTimeMinutes,
                rule: recurringRule,
                completionDate: completionDate
              ) else {
            return false
        }

        quest.dueDate = nextDueDate
        quest.completedAt = nil
        quest.status = .active
        quest.lastProgressAt = completionDate
        quest.decodedObjectives = quest.decodedObjectives.map {
            Objective(id: $0.id, text: $0.text, completed: false)
        }
        quest.recurrenceProcessed = false
        return true
    }
}
