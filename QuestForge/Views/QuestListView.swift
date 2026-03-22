import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct QuestListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    @Query(sort: [SortDescriptor(\Quest.priorityRaw, order: .reverse), SortDescriptor(\Quest.dueDate)])
    private var allQuests: [Quest]

    @State private var selectedCategory: String = "All"
    @State private var sortOrder: SortType = .priority
    @State private var showingCreateSheet: Bool = false
    @State private var showingQuestImportSheet: Bool = false
    @State private var showingQuestFileImporter: Bool = false
    @State private var importStatusMessage: String?

    enum SortType: String, CaseIterable {
        case priority = "Priority"
        case dueDate = "Due Date"
        case difficulty = "Difficulty"
        case created = "Created"
    }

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
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                    }

                    Section {
                        QuestToolbarView(
                            categories: categories,
                            selectedCategory: $selectedCategory,
                            sortOrder: $sortOrder
                        )
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                    }

                    if !overdueQuests.isEmpty {
                        Section {
                            QuestSectionHeaderView(
                                title: "Overdue",
                                subtitle: "Urgent quests that need attention",
                                accent: QuestForgePalette.danger
                            )
                            .listRowInsets(EdgeInsets(top: 10, leading: 2, bottom: 6, trailing: 2))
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
                        .listRowInsets(EdgeInsets(top: 10, leading: 2, bottom: 6, trailing: 2))
                        .listRowBackground(Color.clear)

                        if activeQuests.isEmpty {
                            EmptyQuestStateView(
                                title: "No active quests",
                                subtitle: "Forge a new mission to start earning progress and XP."
                            )
                            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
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
                            .listRowInsets(EdgeInsets(top: 10, leading: 2, bottom: 6, trailing: 2))
                            .listRowBackground(Color.clear)

                            ForEach(recentlyCompletedQuests) { quest in
                                NavigationLink(destination: QuestDetailView(quest: quest)) {
                                    QuestCardView(quest: quest, isDimmed: true)
                                }
                                .buttonStyle(.plain)
                                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                                .listRowBackground(Color.clear)
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .navigationTitle("Quests")
                .navigationBarTitleDisplayMode(.inline)
                .sheet(isPresented: $showingCreateSheet) {
                    QuestFormView()
                }
                .sheet(isPresented: $showingQuestImportSheet) {
                    ImportView(importMode: .quests)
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
        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
        .listRowBackground(Color.clear)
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
}

#Preview {
    QuestListView()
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
