import SwiftUI
import SwiftData

struct QuestFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    
    // Existing quest for editing
    var quest: Quest?
    
    // Form State
    @State private var title: String = ""
    @State private var description: String = ""
    @State private var category: String = ""
    @State private var difficulty: DifficultyTier = .medium
    @State private var priority: Priority = .medium
    @State private var dueDate: Date = Date()
    @State private var dueTime: Date = Date()
    @State private var hasDueDate: Bool = false
    @State private var hasDueTime: Bool = false
    @State private var objectives: [Objective] = []
    
    init(quest: Quest? = nil) {
        self.quest = quest
        let formState = DueScheduleFormState(quest: quest)
        _title = State(initialValue: quest?.title ?? "")
        _description = State(initialValue: quest?.questDescription ?? "")
        _category = State(initialValue: quest?.category ?? "")
        _difficulty = State(initialValue: quest?.difficulty ?? .medium)
        _priority = State(initialValue: quest?.priority ?? .medium)
        _dueDate = State(initialValue: formState.dueDate)
        _dueTime = State(initialValue: formState.dueTime)
        _hasDueDate = State(initialValue: formState.hasDueDate)
        _hasDueTime = State(initialValue: formState.hasDueTime)
        _objectives = State(initialValue: quest?.decodedObjectives ?? [])
    }
    
    var body: some View {
        NavigationStack {
            Form {
                Section("Basic Info") {
                    TextField("Title", text: $title)
                    TextField("Description", text: $description, axis: .vertical)
                        .lineLimit(3...5)
                    TextField("Category (e.g. Work, Fitness)", text: $category)
                }
                
                Section("Settings") {
                    Picker("Difficulty", selection: $difficulty) {
                        ForEach(DifficultyTier.allCases, id: \.self) { tier in
                            Text(tier.label).tag(tier)
                        }
                    }
                    
                    Picker("Priority", selection: $priority) {
                        ForEach(Priority.allCases, id: \.self) { p in
                            Text(p.label).tag(p)
                        }
                    }
                    
                    Toggle("Set Due Date", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("Due Date", selection: $dueDate, displayedComponents: .date)
                        Toggle("Set Due Time", isOn: $hasDueTime)
                        if hasDueTime {
                            DatePicker("Due Time", selection: $dueTime, displayedComponents: .hourAndMinute)
                        }
                    }
                }
                
                Section("Objectives") {
                    ForEach($objectives) { $objective in
                        TextField("Objective text", text: $objective.text)
                    }
                    .onDelete { indices in
                        objectives.remove(atOffsets: indices)
                    }
                    
                    Button(action: {
                        objectives.append(Objective(text: ""))
                    }) {
                        Label("Add Objective", systemImage: "plus.circle")
                    }
                }
            }
            .navigationTitle(quest == nil ? "New Quest" : "Edit Quest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
    
    private func save() {
        let engine = QuestEngine(modelContext: modelContext)
        
        if let quest = quest {
            // Edit
            quest.title = title
            quest.questDescription = description
            quest.category = category
            quest.difficulty = difficulty
            quest.priority = priority
            quest.dueDate = hasDueDate ? dueDate : nil
            quest.dueTimeMinutes = hasDueDate && hasDueTime ? DateHelpers.timeMinutes(for: dueTime) : nil
            quest.decodedObjectives = objectives
            engine.saveQuest(quest)
        } else {
            // Create
            _ = engine.createQuest(
                title: title,
                description: description,
                category: category,
                difficulty: difficulty,
                priority: priority,
                dueDate: hasDueDate ? dueDate : nil,
                dueTimeMinutes: hasDueDate && hasDueTime ? DateHelpers.timeMinutes(for: dueTime) : nil,
                objectives: objectives
            )
        }
        
        dismiss()
    }
}
