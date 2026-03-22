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
        objectives: [Objective] = []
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
            priority: priority
        )
        // Ensure priority is set correctly (constructor defaults)
        quest.priority = priority
        refreshScheduleStatus(for: quest)
        
        modelContext.insert(quest)
        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "create quest")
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
        } catch {}
    }
    
    func deleteQuest(_ quest: Quest) {
        modelContext.delete(quest)
        do {
            try PersistenceEngine.saveIfNeeded(context: modelContext, operation: "delete quest")
        } catch {
            PersistenceEngine.rollback(context: modelContext, operation: "delete quest", error: error)
        }
    }
    
    // ── Step 16: Toggle Objective & Auto-complete ───
    
    func toggleObjective(quest: Quest, objectiveId: String) {
        var objs = quest.decodedObjectives
        if let index = objs.firstIndex(where: { $0.id == objectiveId }) {
            objs[index].completed.toggle()
            quest.decodedObjectives = objs
            quest.lastProgressAt = .now
            
            // Check for auto-completion
            checkAutoCompletion(quest: quest)
            
            saveQuest(quest)
        }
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
    
    // ── Step 17: Complete Quest Logic ────────────────
    
    func completeQuest(quest: Quest) {
        guard quest.status != .completed else { return }
        
        // 1. Mark status
        quest.status = .completed
        quest.completedAt = .now
        quest.lastProgressAt = .now
        
        // 2. Calculate XP
        let xpTotal = calculateXP(quest: quest)
        
        // 3. Log to Legend
        let entry = LegendEntry(
            questStableId: quest.stableId,
            title: quest.title,
            category: quest.category,
            difficultyTier: quest.difficultyTier,
            xpEarned: xpTotal,
            completedAt: .now,
            momentumBonusApplied: false // Momentum deferred to Phase 6
        )
        modelContext.insert(entry)
        
        saveQuest(quest)
        
        // 4. Handle Recurrence (Step 29 - Deferred to Phase 6, but stubbed)
        if !quest.recurrenceProcessed && quest.recurringRule != nil {
            // Note: In Phase 1, we just mark it processed. 
            // Real spawning logic comes later.
            quest.recurrenceProcessed = true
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
}
