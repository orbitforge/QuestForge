import SwiftUI
import SwiftData

struct OrbitFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let orbit: Orbit?
    let initialState: OrbitState
    let onSave: ((Orbit) -> Void)?
    @State private var title = ""
    @State private var targetAt = Date()
    @State private var anchorType: OrbitAnchorType = .hardEvent
    @State private var note = ""

    init(
        orbit: Orbit? = nil,
        seedQuest: Quest? = nil,
        initialState: OrbitState = .active,
        onSave: ((Orbit) -> Void)? = nil
    ) {
        self.orbit = orbit
        self.initialState = initialState
        self.onSave = onSave
        _title = State(initialValue: orbit?.title ?? seedQuest?.title ?? "")
        _targetAt = State(initialValue: orbit?.targetAt ?? seedQuest?.dueAt ?? seedQuest?.dueDate ?? .now)
        _anchorType = State(initialValue: orbit?.anchorType ?? .hardEvent)
        _note = State(initialValue: orbit?.note ?? "")
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Anchor") {
                    TextField("Title", text: $title)
                    Picker("Type", selection: $anchorType) {
                        ForEach(OrbitAnchorType.allCases) { type in
                            Text(type.label).tag(type)
                        }
                    }
                    DatePicker("Target", selection: $targetAt)
                }

                Section("Notes") {
                    TextField("Optional note", text: $note, axis: .vertical)
                        .lineLimit(2...4)
                }
            }
            .navigationTitle(orbit == nil ? "New Orbit" : "Edit Orbit")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveOrbit()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func saveOrbit() {
        let engine = OrbitEngine(modelContext: modelContext)
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if let orbit {
            engine.saveOrbit(
                orbit,
                title: trimmedTitle,
                targetAt: targetAt,
                anchorType: anchorType,
                note: trimmedNote,
                reminderMode: orbit.reminderMode,
                customReminderOffsets: orbit.customReminderOffsets
            )
            onSave?(orbit)
        } else {
            guard let orbit = engine.createOrbit(
                title: trimmedTitle,
                targetAt: targetAt,
                anchorType: anchorType,
                state: initialState,
                note: trimmedNote
            ) else {
                return
            }
            onSave?(orbit)
        }
        dismiss()
    }
}
