import Foundation

struct Objective: Codable, Identifiable {
    let id: String
    var text: String
    var completed: Bool
    
    init(id: String = UUID().uuidString, text: String, completed: Bool = false) {
        self.id = id
        self.text = text
        self.completed = completed
    }
}

struct RecurrenceRule: Codable {
    var type: RecurrenceType
    var interval: Int
    var daysOfWeek: [Int]?    // 0 = Sunday, 1 = Monday, etc.
    var dayOfMonth: Int?
    
    init(type: RecurrenceType, interval: Int = 1, daysOfWeek: [Int]? = nil, dayOfMonth: Int? = nil) {
        self.type = type
        self.interval = interval
        self.daysOfWeek = daysOfWeek
        self.dayOfMonth = dayOfMonth
    }
}

extension RecurrenceRule {
    var normalizedInterval: Int {
        max(interval, 1)
    }

    var normalizedDaysOfWeek: [Int]? {
        guard let daysOfWeek else { return nil }
        let sanitized = Array(Set(daysOfWeek.filter { (0...6).contains($0) })).sorted()
        return sanitized.isEmpty ? nil : sanitized
    }

    var summary: String {
        switch type {
        case .daily:
            return normalizedInterval == 1 ? "Repeats daily" : "Every \(normalizedInterval) days"
        case .weekly:
            if let normalizedDaysOfWeek {
                let dayList = normalizedDaysOfWeek
                    .map { Self.shortWeekdaySymbol(for: $0) }
                    .joined(separator: ", ")
                if normalizedInterval == 1 {
                    return "Repeats weekly on \(dayList)"
                }
                return "Every \(normalizedInterval) weeks on \(dayList)"
            }
            return normalizedInterval == 1 ? "Repeats weekly" : "Every \(normalizedInterval) weeks"
        case .monthly:
            if let dayOfMonth {
                if normalizedInterval == 1 {
                    return "Repeats monthly on day \(dayOfMonth)"
                }
                return "Every \(normalizedInterval) months on day \(dayOfMonth)"
            }
            return normalizedInterval == 1 ? "Repeats monthly" : "Every \(normalizedInterval) months"
        }
    }

    static func shortWeekdaySymbol(for zeroBasedIndex: Int, calendar: Calendar = .current) -> String {
        let symbols = calendar.shortWeekdaySymbols
        guard (0...6).contains(zeroBasedIndex), symbols.count == 7 else {
            return "?"
        }
        return symbols[zeroBasedIndex]
    }
}
