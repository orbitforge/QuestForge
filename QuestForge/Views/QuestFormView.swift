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
    @State private var isRecurring: Bool = false
    @State private var recurrenceType: RecurrenceType = .daily
    @State private var recurrenceInterval: Int = 1
    @State private var recurrenceDaysOfWeek: Set<Int> = []
    @State private var recurrenceDayOfMonth: Int = 1
    @State private var validationMessage: String?
    @FocusState private var focusedObjectiveID: String?
    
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
        _isRecurring = State(initialValue: quest?.recurringRule != nil)
        _recurrenceType = State(initialValue: quest?.recurringRule?.type ?? .daily)
        _recurrenceInterval = State(initialValue: max(quest?.recurringRule?.interval ?? 1, 1))
        _recurrenceDaysOfWeek = State(initialValue: Set(quest?.recurringRule?.normalizedDaysOfWeek ?? []))
        _recurrenceDayOfMonth = State(initialValue: quest?.recurringRule?.dayOfMonth ?? Calendar.current.component(.day, from: formState.dueDate))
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

                Section("Recurrence") {
                    Toggle("Repeats", isOn: $isRecurring)

                    if isRecurring {
                        Picker("Frequency", selection: $recurrenceType) {
                            ForEach(RecurrenceType.allCases) { type in
                                Text(type.label).tag(type)
                            }
                        }

                        Stepper(value: $recurrenceInterval, in: 1...31) {
                            Text(intervalLabel)
                        }

                        if recurrenceType == .weekly {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Repeat On")
                                    .font(.subheadline.weight(.medium))

                                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                                    ForEach(weekdayOptions, id: \.value) { weekday in
                                        Button {
                                            toggleRecurringWeekday(weekday.value)
                                        } label: {
                                            Text(weekday.label)
                                                .frame(maxWidth: .infinity)
                                        }
                                        .buttonStyle(.borderedProminent)
                                        .tint(recurrenceDaysOfWeek.contains(weekday.value) ? .accentColor : .secondary.opacity(0.35))
                                    }
                                }

                                Text("If no day is selected, the quest repeats on its due weekday.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }

                        if recurrenceType == .monthly {
                            Stepper(value: $recurrenceDayOfMonth, in: 1...31) {
                                Text("Repeat on day \(recurrenceDayOfMonth) of the month")
                            }
                        }

                        if !hasDueDate {
                            Text("Recurring quests need a due date so the next occurrence can be computed.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
                
                Section("Objectives") {
                    ForEach($objectives) { $objective in
                        TextField("Objective text", text: $objective.text)
                            .focused($focusedObjectiveID, equals: objective.id)
                            .submitLabel(.next)
                            .onSubmit {
                                handleObjectiveSubmit(currentID: objective.id)
                            }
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
            .questForgeInlineNavigationTitleDisplayMode()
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
        .alert("Quest Form", isPresented: .constant(validationMessage != nil), actions: {
            Button("OK") { validationMessage = nil }
        }, message: {
            Text(validationMessage ?? "")
        })
        .onChange(of: isRecurring) { _, newValue in
            guard newValue else { return }
            if !hasDueDate {
                hasDueDate = true
            }
            if recurrenceType == .weekly && recurrenceDaysOfWeek.isEmpty {
                recurrenceDaysOfWeek = [defaultWeeklySelection]
            }
            if recurrenceType == .monthly && recurrenceDayOfMonth < 1 {
                recurrenceDayOfMonth = Calendar.current.component(.day, from: dueDate)
            }
        }
        .onChange(of: recurrenceType) { _, newValue in
            if newValue == .weekly && recurrenceDaysOfWeek.isEmpty {
                recurrenceDaysOfWeek = [defaultWeeklySelection]
            }
            if newValue == .monthly {
                recurrenceDayOfMonth = min(max(recurrenceDayOfMonth, 1), 31)
            }
        }
    }
    
    private func save() {
        guard !isRecurring || hasDueDate else {
            validationMessage = "Recurring quests need a due date."
            return
        }

        let engine = QuestEngine(modelContext: modelContext)
        let recurringRule = makeRecurringRule()
        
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
            quest.recurringRule = recurringRule
            quest.recurrenceProcessed = false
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
                objectives: objectives,
                recurringRule: recurringRule
            )
        }
        
        dismiss()
    }

    private var intervalLabel: String {
        let frequency: String
        switch recurrenceType {
        case .daily:
            frequency = recurrenceInterval == 1 ? "day" : "days"
        case .weekly:
            frequency = recurrenceInterval == 1 ? "week" : "weeks"
        case .monthly:
            frequency = recurrenceInterval == 1 ? "month" : "months"
        }
        return "Every \(recurrenceInterval) \(frequency)"
    }

    private var weekdayOptions: [(value: Int, label: String)] {
        Calendar.current.shortWeekdaySymbols.enumerated().map { ($0.offset, $0.element) }
    }

    private var defaultWeeklySelection: Int {
        let weekday = Calendar.current.component(.weekday, from: dueDate)
        return (weekday + 6) % 7
    }

    private func toggleRecurringWeekday(_ day: Int) {
        if recurrenceDaysOfWeek.contains(day) {
            recurrenceDaysOfWeek.remove(day)
        } else {
            recurrenceDaysOfWeek.insert(day)
        }
    }

    private func handleObjectiveSubmit(currentID: String) {
        guard let currentIndex = objectives.firstIndex(where: { $0.id == currentID }) else {
            return
        }

        let nextIndex = currentIndex + 1
        if objectives.indices.contains(nextIndex) {
            focusedObjectiveID = objectives[nextIndex].id
            return
        }

        let nextObjective = Objective(text: "")
        objectives.append(nextObjective)
        DispatchQueue.main.async {
            focusedObjectiveID = nextObjective.id
        }
    }

    private func makeRecurringRule() -> RecurrenceRule? {
        guard isRecurring else { return nil }

        let daysOfWeek = recurrenceType == .weekly ? Array(recurrenceDaysOfWeek).sorted() : nil
        let dayOfMonth = recurrenceType == .monthly ? recurrenceDayOfMonth : nil

        return RecurrenceRule(
            type: recurrenceType,
            interval: max(recurrenceInterval, 1),
            daysOfWeek: daysOfWeek,
            dayOfMonth: dayOfMonth
        )
    }
}
