import Foundation
import SwiftData

@Observable
final class XPEngine {
    private var modelContext: ModelContext
    
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }
    
    // ── Step 22: Daily XP Accumulation ─────────────
    
    func getDailyXP() -> Int {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        
        // Fetch legend entries for today
        let predicate = #Predicate<LegendEntry> { $0.completedAt >= startOfToday }
        let descriptor = FetchDescriptor<LegendEntry>(predicate: predicate)
        
        if let entries = try? modelContext.fetch(descriptor) {
            return entries.reduce(0) { $0 + $1.xpEarned }
        }
        
        return 0
    }
    
    func getWeeklyXP() -> Int {
        let calendar = Calendar.current
        let now = Date()
        guard let startOfWeek = calendar.date(from: calendar.dateComponents([.yearForWeekOfYear, .weekOfYear], from: now)) else { return 0 }
        
        let predicate = #Predicate<LegendEntry> { $0.completedAt >= startOfWeek }
        let descriptor = FetchDescriptor<LegendEntry>(predicate: predicate)
        
        if let entries = try? modelContext.fetch(descriptor) {
            return entries.reduce(0) { $0 + $1.xpEarned }
        }
        
        return 0
    }
}
