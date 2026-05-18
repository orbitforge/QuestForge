import Foundation

struct AppConstants {
    static let DORMANCY_THRESHOLD_DAYS = 7
    static let DEFAULT_OVERDUE_THRESHOLD_DAYS = 3
    static let DEFAULT_ESCALATION_DAYS = 3
    static let OVERDUE_REDEMPTION_BONUS = 0.15
    
    static let XP_DEFAULT_BASE = 50
    static let XP_DEFAULT_PER_OBJECTIVE = 10

    static let ORBIT_NOTIFICATION_PREFIX = "orbit.notification"
    static let ORBIT_WATCH_CONTEXT_KEY = "urgentOrbit"
    static let ORBIT_ALERT_DEFAULTS_KEY = "orbitAlertDefaults"
    static let ORBIT_DEFAULT_REMINDER_OFFSETS = [20, 60]
}
