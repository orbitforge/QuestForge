import Foundation
import Observation
import SwiftData

#if canImport(EventKit)
import EventKit
#endif

enum CalendarAuthorizationState: Equatable {
    case fullAccess
    case notDetermined
    case denied
    case restricted
    case writeOnly
    case unknown

#if canImport(EventKit)
    init(status: EKAuthorizationStatus) {
        switch status {
        case .fullAccess:
            self = .fullAccess
        case .notDetermined:
            self = .notDetermined
        case .denied:
            self = .denied
        case .restricted:
            self = .restricted
        case .writeOnly:
            self = .writeOnly
        case .authorized:
            self = .fullAccess
        @unknown default:
            self = .unknown
        }
    }
#endif

    var canReadEvents: Bool {
        self == .fullAccess
    }
}

struct CalendarImportEvent: Identifiable, Equatable {
    let sourceEventIdentifier: String
    let title: String
    let startDate: Date
    let endDate: Date?
    let isAllDay: Bool
    let calendarTitle: String?
    let notes: String
    let location: String?

    var id: String {
        sourceEventIdentifier
    }
}

protocol CalendarPermissionProviding {
    func authorizationState() -> CalendarAuthorizationState
    func requestAccess() async -> CalendarAuthorizationState
}

protocol CalendarEventProviding {
    func fetchUpcomingEvents(withinDays days: Int) throws -> [CalendarImportEvent]
}

protocol CalendarOrbitImporting {
    func importedSourceEventIdentifiers() -> Set<String>
    func importEvent(_ event: CalendarImportEvent) throws -> Orbit
}

enum CalendarImportError: LocalizedError {
    case duplicateEvent
    case missingSourceIdentifier
    case createOrbitFailed

    var errorDescription: String? {
        switch self {
        case .duplicateEvent:
            return "This calendar event was already imported."
        case .missingSourceIdentifier:
            return "This calendar event is missing an identifier and can’t be imported."
        case .createOrbitFailed:
            return "QuestForge couldn’t create an orbit from this event."
        }
    }
}

@MainActor
final class CalendarAccessManager: CalendarPermissionProviding {
    static let shared = CalendarAccessManager()

#if canImport(EventKit)
    let eventStore = EKEventStore()
#endif

    private init() {}

    func authorizationState() -> CalendarAuthorizationState {
#if canImport(EventKit)
        CalendarAuthorizationState(status: EKEventStore.authorizationStatus(for: .event))
#else
        .restricted
#endif
    }

    func requestAccess() async -> CalendarAuthorizationState {
#if canImport(EventKit)
        do {
            if #available(iOS 17.0, *) {
                _ = try await eventStore.requestFullAccessToEvents()
            } else {
                _ = try await eventStore.requestAccess(to: .event)
            }
            eventStore.reset()
        } catch {
            return authorizationState()
        }

        return authorizationState()
#else
        authorizationState()
#endif
    }
}

@MainActor
final class CalendarEventService: CalendarEventProviding {
    private let accessManager: CalendarAccessManager

    init(accessManager: CalendarAccessManager) {
        self.accessManager = accessManager
    }

    func fetchUpcomingEvents(withinDays days: Int) throws -> [CalendarImportEvent] {
#if canImport(EventKit)
        let startDate = Date()
        let endDate = Calendar.current.date(byAdding: .day, value: max(days, 1), to: startDate) ?? startDate
        let predicate = accessManager.eventStore.predicateForEvents(
            withStart: startDate,
            end: endDate,
            calendars: nil
        )

        return accessManager.eventStore.events(matching: predicate)
            .compactMap(CalendarImportMapper.eventSnapshot(from:))
            .sorted(by: CalendarImportMapper.sortEvents)
#else
        []
#endif
    }
}

struct CalendarImportMapper {
    struct OrbitDraft {
        let title: String
        let targetAt: Date
        let anchorType: OrbitAnchorType
        let note: String
        let sourceEventIdentifier: String
    }

#if canImport(EventKit)
    static func eventSnapshot(from event: EKEvent) -> CalendarImportEvent? {
        guard let sourceEventIdentifier = CalendarImportIdentifier.makeSourceEventIdentifier(for: event) else {
            return nil
        }

        let normalizedTitle = normalizedTitle(from: event.title)
        let note = normalizedNote(location: event.location, notes: event.notes ?? "")
        let trimmedCalendarTitle = event.calendar.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let endDate = normalizedEndDate(startDate: event.startDate, endDate: event.endDate)

        return CalendarImportEvent(
            sourceEventIdentifier: sourceEventIdentifier,
            title: normalizedTitle,
            startDate: event.startDate,
            endDate: endDate,
            isAllDay: event.isAllDay,
            calendarTitle: trimmedCalendarTitle.isEmpty ? nil : trimmedCalendarTitle,
            notes: note,
            location: event.location?.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }

    static func makeOrbitDraft(from event: CalendarImportEvent) -> OrbitDraft {
        OrbitDraft(
            title: normalizedTitle(from: event.title),
            targetAt: event.startDate,
            anchorType: .hardEvent,
            note: normalizedNote(location: event.location, notes: event.notes),
            sourceEventIdentifier: event.sourceEventIdentifier
        )
    }

    static func sortEvents(lhs: CalendarImportEvent, rhs: CalendarImportEvent) -> Bool {
        if lhs.startDate != rhs.startDate {
            return lhs.startDate < rhs.startDate
        }
        if lhs.endDate != rhs.endDate {
            return (lhs.endDate ?? lhs.startDate) < (rhs.endDate ?? rhs.startDate)
        }
        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }

    private static func normalizedTitle(from rawTitle: String?) -> String {
        let trimmed = rawTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? "Untitled Event" : trimmed
    }

    private static func normalizedNote(location: String?, notes: String) -> String {
        let trimmedLocation = location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)

        return [
            trimmedLocation.isEmpty ? nil : "Location: \(trimmedLocation)",
            trimmedNotes.isEmpty ? nil : trimmedNotes
        ]
        .compactMap { $0 }
        .joined(separator: "\n\n")
    }

    private static func normalizedEndDate(startDate: Date, endDate: Date?) -> Date? {
        guard let endDate, endDate > startDate else { return nil }
        return endDate
    }
#else
    static func makeOrbitDraft(from event: CalendarImportEvent) -> OrbitDraft {
        OrbitDraft(
            title: event.title,
            targetAt: event.startDate,
            anchorType: .hardEvent,
            note: event.notes,
            sourceEventIdentifier: event.sourceEventIdentifier
        )
    }

    static func sortEvents(lhs: CalendarImportEvent, rhs: CalendarImportEvent) -> Bool {
        if lhs.startDate != rhs.startDate {
            return lhs.startDate < rhs.startDate
        }
        if lhs.endDate != rhs.endDate {
            return (lhs.endDate ?? lhs.startDate) < (rhs.endDate ?? rhs.startDate)
        }
        return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
    }
#endif
}

#if canImport(EventKit)
enum CalendarImportIdentifier {
    static func makeSourceEventIdentifier(for event: EKEvent) -> String? {
        let baseIdentifier: String
        if let externalIdentifier = event.calendarItemExternalIdentifier,
           !externalIdentifier.isEmpty {
            baseIdentifier = externalIdentifier
        } else if !event.calendarItemIdentifier.isEmpty {
            baseIdentifier = event.calendarItemIdentifier
        } else {
            baseIdentifier = event.eventIdentifier
        }
        let occurrenceDate = event.occurrenceDate ?? event.startDate

        return makeSourceEventIdentifier(baseIdentifier: baseIdentifier, occurrenceDate: occurrenceDate)
    }

    static func makeSourceEventIdentifier(baseIdentifier: String?, occurrenceDate: Date?) -> String? {
        let trimmedBaseIdentifier = baseIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedBaseIdentifier.isEmpty else { return nil }

        let occurrenceDateString = occurrenceDate.map(DateHelpers.formatISO) ?? "unknown-date"
        return "\(trimmedBaseIdentifier)|\(occurrenceDateString)"
    }
}
#endif

@MainActor
final class CalendarOrbitImportService: CalendarOrbitImporting {
    private let modelContext: ModelContext
    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    func importedSourceEventIdentifiers() -> Set<String> {
        OrbitEngine(modelContext: modelContext).importedSourceEventIdentifiers()
    }

    func importEvent(_ event: CalendarImportEvent) throws -> Orbit {
        guard !event.sourceEventIdentifier.isEmpty else {
            throw CalendarImportError.missingSourceIdentifier
        }

        let existingIdentifiers = importedSourceEventIdentifiers()
        guard !existingIdentifiers.contains(event.sourceEventIdentifier) else {
            throw CalendarImportError.duplicateEvent
        }

        let draft = CalendarImportMapper.makeOrbitDraft(from: event)
        let orbitEngine = OrbitEngine(modelContext: modelContext)

        guard let orbit = orbitEngine.createOrbit(
            title: draft.title,
            targetAt: draft.targetAt,
            anchorType: draft.anchorType,
            state: .active,
            note: draft.note,
            sourceEventIdentifier: draft.sourceEventIdentifier
        ) else {
            throw CalendarImportError.createOrbitFailed
        }

        return orbit
    }
}

@MainActor
@Observable
final class CalendarImportViewModel {
    let daysAhead: Int

    private let permissionProvider: CalendarPermissionProviding
    private let eventProvider: CalendarEventProviding
    private let importService: CalendarOrbitImporting

    var authorizationState: CalendarAuthorizationState
    var events: [CalendarImportEvent] = []
    var importedIdentifiers: Set<String> = []
    var isLoading = false
    var errorMessage: String?

    init(
        daysAhead: Int = 14,
        permissionProvider: CalendarPermissionProviding,
        eventProvider: CalendarEventProviding,
        importService: CalendarOrbitImporting
    ) {
        self.daysAhead = daysAhead
        self.permissionProvider = permissionProvider
        self.eventProvider = eventProvider
        self.importService = importService
        self.authorizationState = permissionProvider.authorizationState()
    }

    convenience init(
        modelContext: ModelContext,
        daysAhead: Int = 14
    ) {
        let accessManager = CalendarAccessManager.shared
        self.init(
            daysAhead: daysAhead,
            permissionProvider: accessManager,
            eventProvider: CalendarEventService(accessManager: accessManager),
            importService: CalendarOrbitImportService(modelContext: modelContext)
        )
    }

    func load() async {
        await refresh(requestAccessIfNeeded: true)
    }

    func refresh(requestAccessIfNeeded: Bool = false) async {
        isLoading = true
        errorMessage = nil
        authorizationState = permissionProvider.authorizationState()
        importedIdentifiers = importService.importedSourceEventIdentifiers()

        if requestAccessIfNeeded, authorizationState == .notDetermined {
            authorizationState = await permissionProvider.requestAccess()
        }

        guard authorizationState.canReadEvents else {
            events = []
            isLoading = false
            return
        }

        do {
            events = try eventProvider.fetchUpcomingEvents(withinDays: daysAhead)
            importedIdentifiers = importService.importedSourceEventIdentifiers()
        } catch {
            events = []
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }

    func isImported(_ event: CalendarImportEvent) -> Bool {
        importedIdentifiers.contains(event.sourceEventIdentifier)
    }

    func importEvent(_ event: CalendarImportEvent) throws -> String {
        let orbit = try importService.importEvent(event)
        importedIdentifiers.insert(event.sourceEventIdentifier)
        return orbit.title
    }
}
