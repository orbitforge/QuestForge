import SwiftUI

struct ContentView: View {
    @State private var viewModel = WatchOrbitViewModel()

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = viewModel.snapshot {
                    UrgentOrbitView(snapshot: snapshot, viewModel: viewModel)
                } else {
                    EmptyOrbitStateView()
                }
            }
            .alert("Watch Sync", isPresented: errorBinding) {
                Button("OK") {
                    viewModel.dismissError()
                }
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { newValue in
                if !newValue {
                    viewModel.dismissError()
                }
            }
        )
    }
}

private struct UrgentOrbitView: View {
    let snapshot: WatchUrgentOrbitSnapshot
    let viewModel: WatchOrbitViewModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Urgent Orbit")
                            .font(.caption2)
                            .foregroundStyle(.secondary)

                        Text(snapshot.orbitTitle)
                            .font(.headline)
                            .lineLimit(3)

                        Label {
                            Text(snapshot.closingDate.formatted(date: .abbreviated, time: .shortened))
                        } icon: {
                            Image(systemName: "calendar")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)

                        Text(timeRemainingText(now: context.date))
                            .font(.title3)
                            .fontWeight(.semibold)
                            .monospacedDigit()

                        Text("\(snapshot.pendingQuestCount) quests, \(snapshot.pendingSubtaskCount) subtasks")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Section("Pending Quests") {
                    if snapshot.pendingQuests.isEmpty {
                        Text("No pending quests.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(snapshot.pendingQuests) { quest in
                            NavigationLink {
                                QuestSubtasksView(
                                    orbitId: snapshot.orbitId,
                                    quest: quest,
                                    viewModel: viewModel
                                )
                            } label: {
                                QuestRowView(quest: quest)
                            }
                        }
                    }
                }
            }
        }
    }

    private func timeRemainingText(now: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full

        if snapshot.closingDate <= now {
            return "Expired"
        }

        return formatter.localizedString(for: snapshot.closingDate, relativeTo: now)
    }
}

private struct QuestRowView: View {
    let quest: WatchQuestSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(quest.questTitle)
                .lineLimit(2)
            Text("\(quest.pendingSubtaskCount) pending")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

private struct QuestSubtasksView: View {
    let orbitId: String
    let quest: WatchQuestSnapshot
    let viewModel: WatchOrbitViewModel

    var body: some View {
        List {
            if quest.subtasks.isEmpty {
                Text("No subtasks.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(quest.subtasks) { subtask in
                    Button {
                        viewModel.toggleObjective(
                            orbitId: orbitId,
                            questId: quest.questId,
                            objectiveId: subtask.id,
                            isCompleted: !subtask.completed
                        )
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.pendingObjectiveIDs.contains(subtask.id) {
                                ProgressView()
                                    .controlSize(.small)
                            } else {
                                Image(systemName: subtask.completed ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(subtask.completed ? .green : .secondary)
                            }

                            Text(subtask.title)
                                .strikethrough(subtask.completed)
                                .foregroundStyle(subtask.completed ? .secondary : .primary)
                                .multilineTextAlignment(.leading)

                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(viewModel.pendingObjectiveIDs.contains(subtask.id))
                }
            }
        }
        .navigationTitle(quest.questTitle)
    }
}

private struct EmptyOrbitStateView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: "moonphase.waning.crescent")
                .font(.title2)
                .foregroundStyle(.secondary)

            Text("No Active Orbit")
                .font(.headline)

            Text("Your iPhone has no urgent orbit to show.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding()
    }
}

#Preview("Orbit") {
    NavigationStack {
        UrgentOrbitView(
            snapshot: WatchUrgentOrbitSnapshot(
                orbitId: "orbit-1",
                orbitTitle: "Launch Sprint",
                closingDate: .now.addingTimeInterval(2_700),
                generatedAt: .now,
                pendingQuestCount: 2,
                pendingSubtaskCount: 3,
                pendingQuests: [
                    WatchQuestSnapshot(
                        questId: "quest-1",
                        questTitle: "Ship notifications",
                        pendingSubtaskCount: 2,
                        subtasks: [
                            WatchSubtaskSnapshot(id: "obj-1", title: "Wire scheduler", completed: false),
                            WatchSubtaskSnapshot(id: "obj-2", title: "Verify permissions", completed: true),
                            WatchSubtaskSnapshot(id: "obj-3", title: "Test final expiry", completed: false)
                        ]
                    ),
                    WatchQuestSnapshot(
                        questId: "quest-2",
                        questTitle: "Polish watch UI",
                        pendingSubtaskCount: 1,
                        subtasks: [
                            WatchSubtaskSnapshot(id: "obj-4", title: "Tune spacing", completed: false)
                        ]
                    )
                ]
            ),
            viewModel: WatchOrbitViewModel()
        )
    }
}

#Preview("Empty") {
    EmptyOrbitStateView()
}
