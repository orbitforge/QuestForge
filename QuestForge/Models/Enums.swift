import Foundation

enum QuestStatus: String, Codable, CaseIterable {
    case active, completed, overdue, dormant, retired, snoozed

    nonisolated static func storageValue(from rawValue: String) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return QuestStatus(rawValue: trimmed.lowercased())?.rawValue ?? trimmed
    }

    nonisolated static func fromStorage(_ rawValue: String) -> QuestStatus? {
        QuestStatus(rawValue: rawValue) ?? QuestStatus(rawValue: rawValue.lowercased())
    }
}

enum Urgency: String, Codable, CaseIterable {
    case low, moderate, critical

    nonisolated static func storageValue(from rawValue: String) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return Urgency(rawValue: trimmed.lowercased())?.rawValue ?? trimmed
    }

    nonisolated static func fromStorage(_ rawValue: String) -> Urgency? {
        Urgency(rawValue: rawValue) ?? Urgency(rawValue: rawValue.lowercased())
    }
}

enum Priority: Int, Codable, CaseIterable {
    case low = 1, medium = 2, high = 3, critical = 4
    
    var label: String {
        switch self {
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        case .critical: return "Critical"
        }
    }
}

enum SnoozeType: String, Codable, CaseIterable {
    case soft, hard

    nonisolated static func storageValue(from rawValue: String) -> String {
        let trimmed = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        return SnoozeType(rawValue: trimmed.lowercased())?.rawValue ?? trimmed
    }

    nonisolated static func fromStorage(_ rawValue: String) -> SnoozeType? {
        SnoozeType(rawValue: rawValue) ?? SnoozeType(rawValue: rawValue.lowercased())
    }
}

enum RecurrenceType: String, Codable, CaseIterable, Identifiable {
    case daily, weekly, monthly

    var id: String { rawValue }

    var label: String {
        switch self {
        case .daily:
            return "Daily"
        case .weekly:
            return "Weekly"
        case .monthly:
            return "Monthly"
        }
    }
}

enum DifficultyTier: Int, Codable, CaseIterable {
    case trivial = 1, easy = 2, medium = 3, hard = 4
    case expert = 5, master = 6, legendary = 7
    
    var label: String {
        switch self {
        case .trivial: return "Trivial"
        case .easy: return "Easy"
        case .medium: return "Medium"
        case .hard: return "Hard"
        case .expert: return "Expert"
        case .master: return "Master"
        case .legendary: return "Legendary"
        }
    }
    
    var multiplier: Double {
        switch self {
        case .trivial: return 0.8
        case .easy: return 1.0
        case .medium: return 1.3
        case .hard: return 1.7
        case .expert: return 2.2
        case .master: return 2.8
        case .legendary: return 3.5
        }
    }
}

enum OrbitAnchorType: String, Codable, CaseIterable, Identifiable {
    case hardEvent = "hard-event"
    case softBoundary = "soft-boundary"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .hardEvent:
            return "Hard Event"
        case .softBoundary:
            return "Soft Boundary"
        }
    }
}

enum OrbitReminderMode: String, Codable, CaseIterable, Identifiable {
    case inheritGlobal = "inherit-global"
    case custom = "custom"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .inheritGlobal:
            return "Use Global Defaults"
        case .custom:
            return "Custom Reminders"
        }
    }
}

enum OrbitState: String, Codable, CaseIterable, Identifiable {
    case pending
    case active
    case archived

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pending:
            return "Pending"
        case .active:
            return "Active"
        case .archived:
            return "Archived"
        }
    }
}
