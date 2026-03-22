import Foundation
import SwiftData

@Model
final class LegendEntry {
    @Attribute(.unique) var id: String
    var questStableId: String
    var title: String
    var category: String
    var difficultyTier: Int
    var xpEarned: Int
    var completedAt: Date
    var momentumBonusApplied: Bool
    
    init(
        id: String = UUID().uuidString,
        questStableId: String,
        title: String,
        category: String,
        difficultyTier: Int,
        xpEarned: Int,
        completedAt: Date = .now,
        momentumBonusApplied: Bool = false
    ) {
        self.id = id
        self.questStableId = questStableId
        self.title = title
        self.category = category
        self.difficultyTier = difficultyTier
        self.xpEarned = xpEarned
        self.completedAt = completedAt
        self.momentumBonusApplied = momentumBonusApplied
    }
}
