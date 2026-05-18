import Foundation

struct OrbitAlertPreferences: Codable, Equatable {
    var defaultReminderOffsets: [Int]

    init(defaultReminderOffsets: [Int] = AppConstants.ORBIT_DEFAULT_REMINDER_OFFSETS) {
        self.defaultReminderOffsets = OrbitAlertPreferences.sanitize(defaultReminderOffsets)
    }

    static func load(userDefaults: UserDefaults = .standard) -> OrbitAlertPreferences {
        guard
            let data = userDefaults.data(forKey: AppConstants.ORBIT_ALERT_DEFAULTS_KEY),
            let decoded = try? JSONDecoder().decode(OrbitAlertPreferences.self, from: data)
        else {
            return OrbitAlertPreferences()
        }

        return OrbitAlertPreferences(defaultReminderOffsets: decoded.defaultReminderOffsets)
    }

    func save(userDefaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        userDefaults.set(data, forKey: AppConstants.ORBIT_ALERT_DEFAULTS_KEY)
    }

    static func parseOffsets(from text: String) -> [Int] {
        let separators = CharacterSet(charactersIn: ", ")
        let values = text
            .components(separatedBy: separators)
            .filter { !$0.isEmpty }
            .compactMap(Int.init)
        return sanitize(values)
    }

    static func displayString(for offsets: [Int]) -> String {
        sanitize(offsets)
            .map(String.init)
            .joined(separator: ", ")
    }

    static func sanitize(_ offsets: [Int]) -> [Int] {
        Array(Set(offsets.filter { $0 > 0 })).sorted()
    }
}
