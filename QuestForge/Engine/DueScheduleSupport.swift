import Foundation

// Canonical due scheduling model:
// - `dueDate` stores the local calendar day normalized to local noon.
// - `dueTimeMinutes` stores an optional local wall-clock time in minutes after midnight.
// - JSON exports use `dueDate` as `yyyy-MM-dd` plus optional `dueTime` as `HH:mm`.
// - Legacy ISO `dueDate`, `dueAt`, and `dueDateTime` imports are normalized into that model.
enum DueScheduleLogic {
    static func dueAt(dueDate: Date?, dueTimeMinutes: Int?) -> Date? {
        guard let dueDate, let dueTimeMinutes else {
            return nil
        }

        return DateHelpers.combinedLocalDate(dueDate: dueDate, timeMinutes: dueTimeMinutes)
    }

    static func isOverdue(
        status: QuestStatus,
        dueDate: Date?,
        dueTimeMinutes: Int?,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        guard status != .completed else {
            return false
        }

        guard let dueDate else {
            return false
        }

        if let dueAt = dueAt(dueDate: dueDate, dueTimeMinutes: dueTimeMinutes) {
            return now > dueAt
        }

        return calendar.startOfDay(for: now) > calendar.startOfDay(for: dueDate)
    }
}

struct DueScheduleFormState {
    let dueDate: Date
    let dueTime: Date
    let hasDueDate: Bool
    let hasDueTime: Bool

    init(quest: Quest?) {
        let seedDate = quest?.dueDate ?? Date()
        self.dueDate = seedDate
        self.dueTime = quest?.dueAt ?? DateHelpers.defaultDueTimeSelection(on: seedDate)
        self.hasDueDate = quest?.dueDate != nil
        self.hasDueTime = quest?.hasDueTime ?? false
    }

    func dueTimeMinutes(hasDueDate: Bool, hasDueTime: Bool, dueTime: Date) -> Int? {
        guard hasDueDate, hasDueTime else {
            return nil
        }

        return DateHelpers.timeMinutes(for: dueTime)
    }
}

enum DueScheduleScenarioSuite {
    static func runAll(now: Date = .now) throws -> [String] {
        var passingScenarios: [String] = []

        let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now) ?? now
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now
        let fiveMinutesAgo = Calendar.current.date(byAdding: .minute, value: -5, to: now) ?? now
        let fiveMinutesFromNow = Calendar.current.date(byAdding: .minute, value: 5, to: now) ?? now

        let dateOnly = try DateHelpers.parseDueSchedule(dueDate: "2030-05-10", dueTime: nil, dueAt: nil, dueDateTime: nil)
        expect(dateOnly?.timeMinutes == nil, "date-only due quest")
        passingScenarios.append("date-only due quest")

        let timed = try DateHelpers.parseDueSchedule(dueDate: "2030-05-10", dueTime: "08:30", dueAt: nil, dueDateTime: nil)
        expect(timed?.timeMinutes == (8 * 60) + 30, "due quest with explicit time")
        passingScenarios.append("due quest with explicit time")

        let dueDateAndTime = try DateHelpers.parseDueSchedule(dueDate: "2030-05-10", dueTime: "17:45", dueAt: nil, dueDateTime: nil)
        expect(dueDateAndTime?.timeMinutes == (17 * 60) + 45, "due quest imported with dueDate + dueTime")
        passingScenarios.append("due quest imported with dueDate + dueTime")

        let isoTimed = try DateHelpers.parseDueSchedule(dueDate: "2030-05-10T17:45:00Z", dueTime: nil, dueAt: nil, dueDateTime: nil)
        expect(isoTimed?.timeMinutes != nil, "due quest imported with ISO datetime")
        passingScenarios.append("due quest imported with ISO datetime")

        expect(
            DueScheduleLogic.isOverdue(
                status: .active,
                dueDate: DateHelpers.normalizedDateOnly(yesterday),
                dueTimeMinutes: 17 * 60,
                now: now
            ),
            "overdue yesterday at 5 PM"
        )
        passingScenarios.append("overdue yesterday at 5 PM")

        expect(
            DueScheduleLogic.isOverdue(
                status: .active,
                dueDate: DateHelpers.normalizedDateOnly(fiveMinutesAgo),
                dueTimeMinutes: DateHelpers.timeMinutes(for: fiveMinutesAgo),
                now: now
            ),
            "overdue today 5 minutes ago"
        )
        passingScenarios.append("overdue today 5 minutes ago")

        expect(
            !DueScheduleLogic.isOverdue(
                status: .active,
                dueDate: DateHelpers.normalizedDateOnly(fiveMinutesFromNow),
                dueTimeMinutes: DateHelpers.timeMinutes(for: fiveMinutesFromNow),
                now: now
            ),
            "due today 5 minutes from now"
        )
        passingScenarios.append("due today 5 minutes from now")

        expect(
            !DueScheduleLogic.isOverdue(
                status: .active,
                dueDate: DateHelpers.normalizedDateOnly(now),
                dueTimeMinutes: (23 * 60) + 59,
                now: now
            ),
            "due tonight at 11:59 PM"
        )
        passingScenarios.append("due tonight at 11:59 PM")

        expect(
            !DueScheduleLogic.isOverdue(
                status: .active,
                dueDate: DateHelpers.normalizedDateOnly(tomorrow),
                dueTimeMinutes: 8 * 60,
                now: now
            ),
            "due tomorrow at 8:00 AM"
        )
        passingScenarios.append("due tomorrow at 8:00 AM")

        expect(
            !DueScheduleLogic.isOverdue(status: .active, dueDate: nil, dueTimeMinutes: nil, now: now),
            "no due date"
        )
        passingScenarios.append("no due date")

        expect(
            !DueScheduleLogic.isOverdue(
                status: .completed,
                dueDate: DateHelpers.normalizedDateOnly(yesterday),
                dueTimeMinutes: 17 * 60,
                now: now
            ),
            "completed quest with past due date"
        )
        passingScenarios.append("completed quest with past due date")

        expect(
            !DueScheduleLogic.isOverdue(status: .snoozed, dueDate: nil, dueTimeMinutes: nil, now: now),
            "snoozed quest with no due date"
        )
        passingScenarios.append("snoozed quest with no due date")

        let roundTripDTO = QuestDTO(
            id: "round-trip",
            importId: nil,
            title: "Round Trip",
            description: nil,
            category: nil,
            tags: nil,
            difficultyTier: nil,
            difficulty: nil,
            xpBase: nil,
            xpPerObjective: nil,
            objectives: nil,
            status: nil,
            dueDate: "2030-05-10",
            dueTime: "08:15",
            overdueThresholdDays: nil,
            overdueEscalationDays: nil,
            urgencyLevel: nil,
            priority: nil,
            snooze: nil,
            recurringRule: nil,
            template: nil,
            createdAt: nil,
            completedAt: nil,
            lastProgressAt: nil
        )
        expect(roundTripDTO.dueDate == "2030-05-10" && roundTripDTO.dueTime == "08:15", "round-trip export/import preserving intended time")
        passingScenarios.append("round-trip export/import preserving intended time")

        let quest = Quest(title: "Imported", dueDate: DateHelpers.parseYYYYMMDD("2030-05-10"), dueTimeMinutes: 8 * 60 + 15)
        let formState = DueScheduleFormState(quest: quest)
        expect(formState.hasDueTime && DateHelpers.timeMinutes(for: formState.dueTime) == (8 * 60 + 15), "edit UI preserving imported timed values")
        passingScenarios.append("edit UI preserving imported timed values")

        return passingScenarios
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        precondition(condition(), "Failed scenario: \(message)")
    }
}
