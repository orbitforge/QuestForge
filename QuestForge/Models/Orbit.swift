import Foundation
import SwiftData

@Model
final class Orbit {
    @Attribute(.unique) var stableId: String
    var title: String
    var targetAt: Date
    var anchorTypeRaw: String
    var stateRaw: String?
    var note: String
    var createdAt: Date
    var archivedAt: Date?
    var reminderModeRaw: String?
    var reminderOffsetsData: Data?
    var sourceEventIdentifier: String?

    init(
        stableId: String = UUID().uuidString,
        title: String,
        targetAt: Date,
        anchorType: OrbitAnchorType = .hardEvent,
        state: OrbitState = .active,
        note: String = "",
        createdAt: Date = .now,
        archivedAt: Date? = nil,
        reminderMode: OrbitReminderMode = .inheritGlobal,
        customReminderOffsets: [Int]? = nil,
        sourceEventIdentifier: String? = nil
    ) {
        self.stableId = stableId
        self.title = title
        self.targetAt = targetAt
        self.anchorTypeRaw = anchorType.rawValue
        self.stateRaw = state.rawValue
        self.note = note
        self.createdAt = createdAt
        self.archivedAt = state == .archived ? (archivedAt ?? createdAt) : nil
        self.reminderModeRaw = reminderMode.rawValue
        self.reminderOffsetsData = customReminderOffsets.flatMap { try? JSONEncoder().encode($0) }
        self.sourceEventIdentifier = sourceEventIdentifier
    }

    var anchorType: OrbitAnchorType {
        get { OrbitAnchorType(rawValue: anchorTypeRaw) ?? .hardEvent }
        set { anchorTypeRaw = newValue.rawValue }
    }

    var state: OrbitState {
        get {
            guard let stateRaw else {
                return archivedAt == nil ? .active : .archived
            }

            return OrbitState(rawValue: stateRaw) ?? (archivedAt == nil ? .active : .archived)
        }
        set {
            stateRaw = newValue.rawValue
            switch newValue {
            case .pending, .active:
                archivedAt = nil
            case .archived:
                archivedAt = archivedAt ?? .now
            }
        }
    }

    var isArchived: Bool {
        state == .archived
    }

    var isActive: Bool {
        state == .active
    }

    var isPending: Bool {
        state == .pending
    }

    var reminderMode: OrbitReminderMode {
        get { reminderModeRaw.flatMap(OrbitReminderMode.init(rawValue:)) ?? .inheritGlobal }
        set { reminderModeRaw = newValue.rawValue }
    }

    var customReminderOffsets: [Int]? {
        get {
            reminderOffsetsData.flatMap { try? JSONDecoder().decode([Int].self, from: $0) }
        }
        set {
            reminderOffsetsData = newValue.flatMap { try? JSONEncoder().encode($0) }
        }
    }

    var isExpired: Bool {
        return targetAt <= .now
    }
}
