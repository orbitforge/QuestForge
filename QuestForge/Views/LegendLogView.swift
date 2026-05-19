import SwiftUI
import SwiftData

struct LegendLogView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\LegendEntry.completedAt, order: .reverse)])
    private var entries: [LegendEntry]

    var groupedEntries: [(Date, [LegendEntry])] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: entries) { entry in
            calendar.startOfDay(for: entry.completedAt)
        }
        return groups.sorted { $0.key > $1.key }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                QuestForgeBackground()

                List {
                    if entries.isEmpty {
                        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                            Text("No Legends Yet")
                                .font(QuestForgeTypography.section(using: appearance))
                                .foregroundStyle(QuestForgePalette.textPrimary)
                            Text("Complete quests to see your history here.")
                                .font(QuestForgeTypography.meta(using: appearance))
                                .foregroundStyle(QuestForgePalette.textSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(appearance.spacing(QuestForgeSpacing.large))
                        .questForgeCardStyle()
                        .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance, top: 0, bottom: 0))
                        .listRowBackground(Color.clear)
                    } else {
                        ForEach(groupedEntries, id: \.0) { date, dayEntries in
                            Section {
                                ForEach(dayEntries) { entry in
                                    LegendRow(entry: entry)
                                        .padding(appearance.spacing(QuestForgeSpacing.medium))
                                        .questForgeCardStyle()
                                        .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance))
                                        .listRowBackground(Color.clear)
                                }
                            } header: {
                                HStack {
                                    Text(date, style: .date)
                                        .foregroundStyle(QuestForgePalette.textPrimary)
                                    Spacer()
                                    Text("\(dayEntries.reduce(0) { $0 + $1.xpEarned }) XP")
                                        .font(QuestForgeTypography.meta(using: appearance))
                                        .foregroundStyle(QuestForgePalette.gold)
                                        .bold()
                                }
                                .padding(.horizontal, appearance.spacing(QuestForgeSpacing.large) + 2)
                            }
                        }
                    }
                }
                .questForgeDarkListStyle()
            }
            .navigationTitle("Legend Log")
        }
    }
}

struct LegendRow: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let entry: LegendEntry

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                legendTitle

                Spacer()

                legendMeta(alignment: .trailing)
            }

            VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                legendTitle

                legendMeta(alignment: .leading)
            }
        }
    }

    private var legendTitle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title)
                .font(QuestForgeTypography.section(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
                .bold()
                .lineLimit(2)
            Text(entry.category)
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textSecondary)
        }
    }

    private func legendMeta(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Text("+\(entry.xpEarned) XP")
                .font(QuestForgeTypography.section(using: appearance))
                .foregroundStyle(QuestForgePalette.success)
                .bold()
            Text(entry.completedAt, style: .time)
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textSecondary)
        }
    }
}
