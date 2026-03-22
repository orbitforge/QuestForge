import SwiftUI
import SwiftData

struct QuestDetailView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    @Environment(\.modelContext) private var modelContext
    let quest: Quest
    @State private var showingEditSheet = false
    
    var body: some View {
        ZStack {
            QuestForgeBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.large)) {
                    VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
                        HStack(alignment: .top) {
                            Text(quest.title)
                                .font(QuestForgeTypography.hero(using: appearance))
                                .foregroundStyle(QuestForgePalette.textPrimary)
                            Spacer()
                            QuestPriorityBadge(priority: quest.priority)
                        }

                        HStack(spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                            QuestTagChip(
                                title: quest.category.isEmpty ? "Uncategorized" : quest.category,
                                tint: QuestForgePalette.glow.opacity(0.22),
                                foreground: QuestForgePalette.textPrimary
                            )
                            QuestDifficultyBadge(difficulty: quest.difficulty)
                            QuestStatusBadge(status: quest.status)
                        }

                        if let due = quest.dueAt ?? quest.dueDate {
                            Label(
                                due.formatted(
                                    date: .abbreviated,
                                    time: quest.hasDueTime ? .shortened : .omitted
                                ),
                                systemImage: "calendar"
                            )
                                .font(QuestForgeTypography.meta(using: appearance))
                                .foregroundStyle(quest.status == .overdue ? QuestForgePalette.danger : QuestForgePalette.textSecondary)
                        }
                    }
                    .padding(appearance.spacing(QuestForgeSpacing.large))
                    .questForgeCardStyle()

                    if !quest.questDescription.isEmpty {
                        Text(quest.questDescription)
                            .font(QuestForgeTypography.body(using: appearance))
                            .foregroundStyle(QuestForgePalette.textSecondary)
                            .padding(appearance.spacing(QuestForgeSpacing.large))
                            .questForgeCardStyle()
                    }

                    VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
                        Text("Objectives")
                            .font(QuestForgeTypography.section(using: appearance))
                            .foregroundStyle(QuestForgePalette.textPrimary)

                        ForEach(quest.decodedObjectives) { objective in
                            ObjectiveRow(quest: quest, objective: objective)
                        }
                    }
                    .padding(appearance.spacing(QuestForgeSpacing.large))
                    .questForgeCardStyle()

                    VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                        Text("Details")
                            .font(QuestForgeTypography.section(using: appearance))
                            .foregroundStyle(QuestForgePalette.textPrimary)

                        DetailRow(label: "Created", value: quest.createdAt.formatted())
                        DetailRow(label: "Last Progress", value: quest.lastProgressAt.formatted())
                        if let completed = quest.completedAt {
                            DetailRow(label: "Completed", value: completed.formatted())
                        }
                        DetailRow(label: "XP Value", value: "\(QuestEngine(modelContext: modelContext).calculateXP(quest: quest)) XP")
                    }
                    .padding(appearance.spacing(QuestForgeSpacing.large))
                    .questForgeCardStyle()

                    HStack(spacing: appearance.spacing(QuestForgeSpacing.medium)) {
                        Button {
                            QuestEngine(modelContext: modelContext).retireQuest(quest: quest)
                        } label: {
                            Label("Retire", systemImage: "archivebox")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)

                        Button(role: .destructive) {
                            QuestEngine(modelContext: modelContext).deleteQuest(quest)
                        } label: {
                            Label("Delete", systemImage: "trash")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.horizontal, appearance.spacing(QuestForgeSpacing.medium))
                .padding(.vertical, appearance.spacing(QuestForgeSpacing.large))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("Edit") {
                    showingEditSheet = true
                }
            }
        }
        .sheet(isPresented: $showingEditSheet) {
            QuestFormView(quest: quest)
        }
    }
}

struct ObjectiveRow: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    @Environment(\.modelContext) private var modelContext
    let quest: Quest
    let objective: Objective
    
    var body: some View {
        HStack {
            Image(systemName: objective.completed ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(objective.completed ? QuestForgePalette.success : QuestForgePalette.textMuted)
                .font(.title3)
            
            Text(objective.text)
                .font(QuestForgeTypography.body(using: appearance))
                .strikethrough(objective.completed)
                .foregroundStyle(objective.completed ? QuestForgePalette.textMuted : QuestForgePalette.textPrimary)
            
            Spacer()
        }
        .padding(.horizontal, appearance.spacing(QuestForgeSpacing.medium))
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: QuestForgeRadius.chip, style: .continuous)
                .fill(QuestForgePalette.surface)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation {
                QuestEngine(modelContext: modelContext).toggleObjective(quest: quest, objectiveId: objective.id)
            }
        }
    }
}

struct DetailRow: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(QuestForgePalette.textSecondary)
            Spacer()
            Text(value)
                .bold()
                .foregroundStyle(QuestForgePalette.textPrimary)
        }
        .font(QuestForgeTypography.meta(using: appearance))
    }
}
