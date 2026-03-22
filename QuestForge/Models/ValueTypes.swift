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
