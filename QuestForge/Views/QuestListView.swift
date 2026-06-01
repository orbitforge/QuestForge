import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct QuestListView: View {
    @Environment(QuestForgeQuestRefreshState.self) private var questRefreshState

    enum SortType: String, CaseIterable {
        case priority = "Priority"
        case dueDate = "Due Date"
        case difficulty = "Difficulty"
        case created = "Created"
    }

    var body: some View {
        QuestListContent()
            .id(questRefreshState.questDataRevision)
    }
}

private struct QuestListContent: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    @Query(sort: [SortDescriptor(\Quest.priorityRaw, order: .reverse), SortDescriptor(\Quest.dueDate)])
    private var allQuests: [Quest]
    @Query(sort: [SortDescriptor(\Orbit.createdAt, order: .reverse)])
    private var allOrbits: [Orbit]

    @State private var selectedCategory: String = "All"
    @State private var sortOrder: QuestListView.SortType = .priority
    @State private var showingCreateSheet: Bool = false
    @State private var showingQuestImportSheet: Bool = false
    @State private var showingQuestFileImporter: Bool = false
    @State private var showingOrbitSheet: Bool = false
    @State private var orbitDetailsExpanded: Bool = true
    @State private var importStatusMessage: String?

    var filteredQuests: [Quest] {
        var quests = allQuests
        if selectedCategory != "All" {
            quests = quests.filter { $0.category == selectedCategory }
        }

        switch sortOrder {
        case .priority:
            return quests.sorted(by: { $0.priorityRaw > $1.priorityRaw })
        case .dueDate:
            return quests.sorted(by: { ($0.dueAt ?? $0.dueDate ?? Date.distantFuture) < ($1.dueAt ?? $1.dueDate ?? Date.distantFuture) })
        case .difficulty:
            return quests.sorted(by: { $0.difficultyTier > $1.difficultyTier })
        case .created:
            return quests.sorted(by: { $0.createdAt > $1.createdAt })
        }
    }

    var overdueQuests: [Quest] {
        filteredQuests.filter { $0.status == .overdue }
    }

    var activeQuests: [Quest] {
        filteredQuests.filter { $0.status == .active }
    }

    var recentlyCompletedQuests: [Quest] {
        filteredQuests.filter { $0.status == .completed }
            .sorted(by: { ($0.completedAt ?? Date()) > ($1.completedAt ?? Date()) })
            .prefix(10)
            .map { $0 }
    }

    var categories: [String] {
        let set = Set(allQuests.map { $0.category }.filter { !$0.isEmpty })
        return ["All"] + Array(set).sorted()
    }

    var activeOrbit: Orbit? {
        allOrbits.first(where: \.isActive)
    }

    var orbitAssignedQuests: [Quest] {
        guard let activeOrbit else { return [] }
        return allQuests
            .filter { $0.orbitStableId == activeOrbit.stableId }
            .sorted { $0.lastProgressAt > $1.lastProgressAt }
    }

    var dailyXP: Int {
        XPEngine(modelContext: modelContext).getDailyXP()
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                QuestForgeBackground()

                List {
                    Section {
                        QuestHeaderView(
                            dailyXP: dailyXP,
                            activeCount: activeQuests.count,
                            overdueCount: overdueQuests.count
                        )
                        .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance, top: 0, bottom: 0))
                        .listRowBackground(Color.clear)
                    }

                    Section {
                        QuestToolbarView(
                            categories: categories,
                            selectedCategory: $selectedCategory,
                            sortOrder: $sortOrder
                        )
                        .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance, top: 0, bottom: 0))
                        .listRowBackground(Color.clear)
                    }

                    Section {
                        OrbitPanelView(
                            orbit: activeOrbit,
                            assignedQuests: orbitAssignedQuests,
                            isExpanded: $orbitDetailsExpanded,
                            onCreateOrbit: { showingOrbitSheet = true },
                            onEditOrbit: { showingOrbitSheet = true },
                            onRemoveQuest: removeQuestFromOrbit(_:),
                            onArchiveOrbit: archiveActiveOrbit
                        )
                        .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance, top: 0, bottom: 0))
                        .listRowBackground(Color.clear)
                    }

                    if !overdueQuests.isEmpty {
                        Section {
                            QuestSectionHeaderView(
                                title: "Overdue",
                                subtitle: "Urgent quests that need attention",
                                accent: QuestForgePalette.danger
                            )
                            .listRowInsets(QuestForgeScreenLayout.sectionHeaderInsets(using: appearance, top: 10, bottom: 6))
                            .listRowBackground(Color.clear)

                            ForEach(overdueQuests) { quest in
                                questRow(for: quest, isDimmed: false)
                            }
                        }
                    }

                    Section {
                        QuestSectionHeaderView(
                            title: "Active Quests",
                            subtitle: activeQuests.isEmpty ? "Nothing in progress right now" : "\(activeQuests.count) quests currently underway",
                            accent: QuestForgePalette.accent
                        )
                        .listRowInsets(QuestForgeScreenLayout.sectionHeaderInsets(using: appearance, top: 10, bottom: 6))
                        .listRowBackground(Color.clear)

                        if activeQuests.isEmpty {
                            EmptyQuestStateView(
                                title: "No active quests",
                                subtitle: "Forge a new mission to start earning progress and XP."
                            )
                            .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance, top: 0, bottom: 0))
                            .listRowBackground(Color.clear)
                        } else {
                            ForEach(activeQuests) { quest in
                                questRow(for: quest, isDimmed: false)
                            }
                        }
                    }

                    if !recentlyCompletedQuests.isEmpty {
                        Section {
                            QuestSectionHeaderView(
                                title: "Recently Completed",
                                subtitle: "Recent victories from your campaign log",
                                accent: QuestForgePalette.gold
                            )
                            .listRowInsets(QuestForgeScreenLayout.sectionHeaderInsets(using: appearance, top: 10, bottom: 6))
                            .listRowBackground(Color.clear)

                            ForEach(recentlyCompletedQuests) { quest in
                                NavigationLink(destination: QuestDetailView(quest: quest)) {
                                    QuestCardView(quest: quest, isDimmed: true)
                                }
                                .buttonStyle(.plain)
                                .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance))
                                .listRowBackground(Color.clear)
                            }
                        }
                    }
                }
                .questForgeDarkListStyle()
                .navigationTitle("Quests")
                .questForgeInlineNavigationTitleDisplayMode()
                .sheet(isPresented: $showingCreateSheet) {
                    QuestFormView()
                }
                .sheet(isPresented: $showingQuestImportSheet) {
                    ImportView(importMode: .quests)
                }
                .sheet(isPresented: $showingOrbitSheet) {
                    OrbitFormView(orbit: activeOrbit)
                }
                .alert("Import Quests", isPresented: .constant(importStatusMessage != nil), actions: {
                    Button("OK") { importStatusMessage = nil }
                }, message: {
                    Text(importStatusMessage ?? "")
                })
                .fileImporter(isPresented: $showingQuestFileImporter, allowedContentTypes: [UTType.json]) { result in
                    switch result {
                    case .success(let url):
                        importQuestFile(at: url)
                    case .failure(let error):
                        importStatusMessage = "Import canceled or failed: \(error.localizedDescription)"
                    }
                }

                Menu {
                    Button {
                        showingCreateSheet = true
                    } label: {
                        Label("Add Quest", systemImage: "plus")
                    }

                    Button {
                        showingQuestImportSheet = true
                    } label: {
                        Label("Paste JSON", systemImage: "doc.on.clipboard")
                    }

                    Button {
                        showingQuestFileImporter = true
                    } label: {
                        Label("Import JSON File", systemImage: "square.and.arrow.down")
                    }
                } label: {
                    FloatingActionButtonLabel(accessibilityLabel: "Add or import quest")
                }
                .padding(.trailing, appearance.spacing(QuestForgeSpacing.large))
                .padding(.bottom, appearance.spacing(QuestForgeSpacing.large))
            }
        }
    }

    @ViewBuilder
    private func questRow(for quest: Quest, isDimmed: Bool) -> some View {
        NavigationLink(destination: QuestDetailView(quest: quest)) {
            QuestCardView(quest: quest, isDimmed: isDimmed)
        }
        .buttonStyle(.plain)
        .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance))
        .listRowBackground(Color.clear)
        .contextMenu {
            if let activeOrbit {
                Button {
                    toggleOrbitAssignment(for: quest, activeOrbit: activeOrbit)
                } label: {
                    Label(
                        quest.orbitStableId == activeOrbit.stableId ? "Remove Orbit" : "Add to Orbit",
                        systemImage: quest.orbitStableId == activeOrbit.stableId ? "minus.circle" : "plus.circle"
                    )
                }
            }
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                QuestEngine(modelContext: modelContext).deleteQuest(quest)
            } label: {
                Label("Delete", systemImage: "trash")
            }

            Button {
                let engine = QuestEngine(modelContext: modelContext)
                engine.snoozeQuest(
                    quest: quest,
                    until: Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
                )
            } label: {
                Label("Snooze", systemImage: "clock")
            }
            .tint(.blue)

            if let activeOrbit {
                Button {
                    toggleOrbitAssignment(for: quest, activeOrbit: activeOrbit)
                } label: {
                    Label(
                        quest.orbitStableId == activeOrbit.stableId ? "Remove Orbit" : "Add to Orbit",
                        systemImage: quest.orbitStableId == activeOrbit.stableId ? "minus.circle" : "target"
                    )
                }
                .tint(quest.orbitStableId == activeOrbit.stableId ? .gray : .purple)
            }
        }
        .swipeActions(edge: .leading) {
            Button {
                let engine = QuestEngine(modelContext: modelContext)
                engine.retireQuest(quest: quest)
            } label: {
                Label("Retire", systemImage: "archivebox")
            }
            .tint(.orange)
        }
    }

    private func importQuestFile(at url: URL) {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let data = try Data(contentsOf: url)
            importStatusMessage = QuestForgeImportRunner.runImport(mode: .quests, data: data, modelContext: modelContext)
        } catch {
            importStatusMessage = "Failed to read file: \(error.localizedDescription)"
        }
    }

    private func toggleOrbitAssignment(for quest: Quest, activeOrbit: Orbit) {
        let orbitEngine = OrbitEngine(modelContext: modelContext)
        if quest.orbitStableId == activeOrbit.stableId {
            orbitEngine.removeFromOrbit(quest)
        } else {
            orbitEngine.assign(quest, to: activeOrbit)
        }
    }

    private func removeQuestFromOrbit(_ quest: Quest) {
        OrbitEngine(modelContext: modelContext).removeFromOrbit(quest)
    }

    private func archiveActiveOrbit() {
        OrbitEngine(modelContext: modelContext).archiveActiveOrbit()
    }
}

#Preview {
    QuestListView()
}


private struct OrbitPanelView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let orbit: Orbit?
    let assignedQuests: [Quest]
    @Binding var isExpanded: Bool
    let onCreateOrbit: () -> Void
    let onEditOrbit: () -> Void
    let onRemoveQuest: (Quest) -> Void
    let onArchiveOrbit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
            if let orbit {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        isExpanded.toggle()
                    }
                } label: {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .top, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
                            orbitHeaderTitle(for: orbit)
                            Spacer()
                            orbitHeaderMeta(for: orbit, alignment: .trailing)
                        }

                        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                            orbitHeaderTitle(for: orbit)
                            orbitHeaderMeta(for: orbit, alignment: .leading)
                        }
                    }
                }
                .buttonStyle(.plain)

                if !orbit.note.isEmpty {
                    Text(orbit.note)
                        .font(QuestForgeTypography.meta(using: appearance))
                        .foregroundStyle(QuestForgePalette.textSecondary)
                }

                if isExpanded {
                    if assignedQuests.isEmpty {
                        Text("No quests assigned yet. Use the quest row action to move a quest into this orbit.")
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(QuestForgePalette.textSecondary)
                    } else {
                        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                            ForEach(assignedQuests) { quest in
                                NavigationLink(destination: QuestDetailView(quest: quest)) {
                                    OrbitQuestSummaryRow(quest: quest)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button {
                                        onRemoveQuest(quest)
                                    } label: {
                                        Label("Remove from Orbit", systemImage: "rectangle.portrait.and.arrow.right")
                                    }
                                }
                            }
                        }
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: appearance.spacing(QuestForgeSpacing.small)) {
                        orbitActionButtons
                    }

                    VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                        orbitActionButtons
                    }
                }
            } else {
                Text("No active orbit")
                    .font(QuestForgeTypography.title(using: appearance))
                    .foregroundStyle(QuestForgePalette.textPrimary)
                Text("Create a focus anchor to track the current time-framed quest context.")
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
                Button("Create Orbit") {
                    onCreateOrbit()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(appearance.spacing(QuestForgeSpacing.large))
        .questForgeCardStyle()
    }

    private var orbitActionButtons: some View {
        Group {
            Button("Edit Orbit") {
                onEditOrbit()
            }
            .buttonStyle(.borderedProminent)

            Button("Archive") {
                onArchiveOrbit()
            }
            .buttonStyle(.bordered)
        }
    }

    private func orbitHeaderTitle(for orbit: Orbit) -> some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Text("Active Orbit")
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.gold)
                .textCase(.uppercase)
            Text(orbit.title)
                .font(QuestForgeTypography.title(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.9)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                    orbitBadges(for: orbit)
                }

                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                    orbitBadges(for: orbit)
                }
            }
        }
    }

    private func orbitBadges(for orbit: Orbit) -> some View {
        Group {
            QuestBadgeView(
                title: orbit.anchorType.label,
                tint: orbit.isExpired ? QuestForgePalette.warning : QuestForgePalette.accent,
                systemImage: orbit.anchorType == .hardEvent ? "flag.fill" : "moon.stars.fill"
            )
            QuestBadgeView(
                title: "\(assignedQuests.count) quests",
                tint: QuestForgePalette.glow,
                systemImage: "list.bullet"
            )
        }
    }

    private func orbitHeaderMeta(for orbit: Orbit, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Image(systemName: isExpanded ? "chevron.up.circle.fill" : "chevron.down.circle.fill")
                .foregroundStyle(QuestForgePalette.textMuted)
            Text(orbit.targetAt.formatted(date: .abbreviated, time: .shortened))
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
        }
    }
}

private struct OrbitQuestSummaryRow: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let quest: Quest

    var body: some View {
        HStack(alignment: .top, spacing: appearance.spacing(QuestForgeSpacing.small)) {
            Image(systemName: quest.status == .completed ? "checkmark.circle.fill" : "circle.dashed")
                .font(.title3)
                .foregroundStyle(quest.status == .completed ? QuestForgePalette.success : QuestForgePalette.glow)

            VStack(alignment: .leading, spacing: 4) {
                Text(quest.title)
                    .font(QuestForgeTypography.body(using: appearance))
                    .foregroundStyle(quest.status == .completed ? QuestForgePalette.textMuted : QuestForgePalette.textPrimary)
                    .strikethrough(quest.status == .completed)
                    .lineLimit(2)

                if !quest.questDescription.isEmpty {
                    Text(quest.questDescription)
                        .font(QuestForgeTypography.meta(using: appearance))
                        .foregroundStyle(QuestForgePalette.textSecondary)
                        .lineLimit(2)
                }
            }

            Spacer()
            QuestStatusBadge(status: quest.status)
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .background(
            RoundedRectangle(cornerRadius: QuestForgeRadius.card, style: .continuous)
                .fill(QuestForgePalette.surface)
        )
    }
}

private struct EmptyQuestStateView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Text(title)
                .font(QuestForgeTypography.section(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
            Text(subtitle)
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(appearance.spacing(QuestForgeSpacing.large))
        .questForgeCardStyle()
    }
}
