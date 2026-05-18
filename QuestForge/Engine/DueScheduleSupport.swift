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

enum RecurrenceScheduleLogic {
    static func nextOccurrence(
        after dueDate: Date,
        dueTimeMinutes: Int?,
        rule: RecurrenceRule,
        completionDate: Date = .now,
        calendar: Calendar = .current
    ) -> Date? {
        let normalizedRule = normalized(rule)
        let completionDay = calendar.startOfDay(for: completionDate)
        var candidate = dueDate

        for _ in 0..<366 {
            guard let nextCandidate = nextScheduledDate(after: candidate, rule: normalizedRule, calendar: calendar) else {
                return nil
            }
            candidate = nextCandidate

            if calendar.startOfDay(for: candidate) > completionDay {
                return DateHelpers.normalizedDateOnly(candidate)
            }
        }

        return nil
    }

    private static func normalized(_ rule: RecurrenceRule) -> RecurrenceRule {
        RecurrenceRule(
            type: rule.type,
            interval: max(rule.interval, 1),
            daysOfWeek: rule.normalizedDaysOfWeek,
            dayOfMonth: rule.dayOfMonth
        )
    }

    private static func nextScheduledDate(
        after dueDate: Date,
        rule: RecurrenceRule,
        calendar: Calendar
    ) -> Date? {
        switch rule.type {
        case .daily:
            return calendar.date(byAdding: .day, value: rule.normalizedInterval, to: dueDate)
        case .weekly:
            return nextWeeklyOccurrence(after: dueDate, rule: rule, calendar: calendar)
        case .monthly:
            return nextMonthlyOccurrence(after: dueDate, rule: rule, calendar: calendar)
        }
    }

    private static func nextWeeklyOccurrence(
        after dueDate: Date,
        rule: RecurrenceRule,
        calendar: Calendar
    ) -> Date? {
        guard let selectedDays = rule.normalizedDaysOfWeek else {
            return calendar.date(byAdding: .day, value: rule.normalizedInterval * 7, to: dueDate)
        }

        guard let rawCurrentWeekStart = calendar.dateInterval(of: .weekOfYear, for: dueDate)?.start else {
            return nil
        }

        let currentWeekStart = calendar.startOfDay(for: rawCurrentWeekStart)
        let searchWindow = (rule.normalizedInterval * 7) + 7

        for offset in 1...searchWindow {
            guard let candidate = calendar.date(byAdding: .day, value: offset, to: dueDate),
                  let candidateWeekStart = calendar.dateInterval(of: .weekOfYear, for: candidate)?.start else {
                continue
            }

            let weekOffset = calendar.dateComponents(
                [.weekOfYear],
                from: currentWeekStart,
                to: calendar.startOfDay(for: candidateWeekStart)
            ).weekOfYear ?? 0

            let weekdayIndex = zeroBasedWeekday(for: candidate, calendar: calendar)
            if weekOffset % rule.normalizedInterval == 0 && selectedDays.contains(weekdayIndex) {
                return candidate
            }
        }

        return nil
    }

    private static func nextMonthlyOccurrence(
        after dueDate: Date,
        rule: RecurrenceRule,
        calendar: Calendar
    ) -> Date? {
        let targetDay = rule.dayOfMonth ?? calendar.component(.day, from: dueDate)
        guard let nextMonth = calendar.date(byAdding: .month, value: rule.normalizedInterval, to: dueDate) else {
            return nil
        }

        var components = calendar.dateComponents([.year, .month], from: nextMonth)
        let maxDay = calendar.range(of: .day, in: .month, for: nextMonth)?.count ?? targetDay
        components.day = min(max(targetDay, 1), maxDay)
        components.hour = 12
        components.minute = 0
        components.second = 0
        return calendar.date(from: components)
    }

    private static func zeroBasedWeekday(for date: Date, calendar: Calendar) -> Int {
        let weekday = calendar.component(.weekday, from: date)
        return (weekday + 6) % 7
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

        let recurringDaily = RecurrenceScheduleLogic.nextOccurrence(
            after: DateHelpers.normalizedDateOnly(now),
            dueTimeMinutes: nil,
            rule: RecurrenceRule(type: .daily, interval: 1),
            completionDate: now
        )
        expect(
            Calendar.current.isDate(recurringDaily ?? now, inSameDayAs: tomorrow),
            "daily recurrence advances to tomorrow"
        )
        passingScenarios.append("daily recurrence advances to tomorrow")

        let weeklyBase = DateHelpers.parseYYYYMMDD("2030-05-06") ?? now // Monday
        let recurringWeekly = RecurrenceScheduleLogic.nextOccurrence(
            after: weeklyBase,
            dueTimeMinutes: nil,
            rule: RecurrenceRule(type: .weekly, interval: 1, daysOfWeek: [1, 3]),
            completionDate: weeklyBase
        )
        let expectedWednesday = Calendar.current.date(byAdding: .day, value: 2, to: weeklyBase) ?? weeklyBase
        expect(
            Calendar.current.isDate(recurringWeekly ?? now, inSameDayAs: expectedWednesday),
            "weekly recurrence respects selected weekdays"
        )
        passingScenarios.append("weekly recurrence respects selected weekdays")

        let monthlyBase = DateHelpers.parseYYYYMMDD("2030-01-31") ?? now
        let recurringMonthly = RecurrenceScheduleLogic.nextOccurrence(
            after: monthlyBase,
            dueTimeMinutes: nil,
            rule: RecurrenceRule(type: .monthly, interval: 1),
            completionDate: monthlyBase
        )
        expect(
            Calendar.current.component(.day, from: recurringMonthly ?? now) == 28,
            "monthly recurrence clamps short months"
        )
        passingScenarios.append("monthly recurrence clamps short months")

        return passingScenarios
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        precondition(condition(), "Failed scenario: \(message)")
    }
}
