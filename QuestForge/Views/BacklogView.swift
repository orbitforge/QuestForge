import SwiftUI
import SwiftData

struct BacklogView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\Quest.lastProgressAt, order: .reverse)])
    private var allQuests: [Quest]
    @Query(sort: [SortDescriptor(\Orbit.createdAt, order: .reverse)])
    private var allOrbits: [Orbit]

    @State private var pendingActivationOrbit: Orbit?

    var pendingOrbits: [Orbit] {
        allOrbits.filter(\.isPending)
    }

    var activeOrbit: Orbit? {
        allOrbits.first(where: \.isActive)
    }

    var snoozedQuests: [Quest] {
        allQuests.filter { $0.status == .snoozed }
    }

    var retiredQuests: [Quest] {
        allQuests.filter { $0.status == .retired }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                QuestForgeBackground()

                List {
                    Section {
                        QuestSectionHeaderView(
                            title: "Staging Orbits",
                            subtitle: pendingOrbits.isEmpty ? "No pending orbits waiting in reserve" : "Pending orbits ready to activate",
                            accent: QuestForgePalette.accent
                        )
                        .listRowInsets(EdgeInsets(top: 12, leading: 2, bottom: 6, trailing: 2))
                        .listRowBackground(Color.clear)

                        if pendingOrbits.isEmpty {
                            backlogEmptyState("No staged orbits.")
                        } else {
                            ForEach(pendingOrbits) { orbit in
                                PendingOrbitRowView(orbit: orbit)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                                    .listRowBackground(Color.clear)
                                    .swipeActions(edge: .leading, allowsFullSwipe: false) {
                                        Button {
                                            activatePendingOrbit(orbit)
                                        } label: {
                                            Label("Activate", systemImage: "play.circle")
                                        }
                                        .tint(.green)
                                    }
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button {
                                            OrbitEngine(modelContext: modelContext).archiveOrbit(orbit)
                                        } label: {
                                            Label("Archive", systemImage: "archivebox")
                                        }
                                        .tint(.orange)
                                    }
                            }
                        }
                    }

                    Section {
                        QuestSectionHeaderView(
                            title: "Snoozed",
                            subtitle: snoozedQuests.isEmpty ? "No resting quests right now" : "Quests waiting to wake back up",
                            accent: QuestForgePalette.glow
                        )
                        .listRowInsets(EdgeInsets(top: 12, leading: 2, bottom: 6, trailing: 2))
                        .listRowBackground(Color.clear)

                        if snoozedQuests.isEmpty {
                            backlogEmptyState("No snoozed quests.")
                        } else {
                            ForEach(snoozedQuests) { quest in
                                ViewThatFits(in: .horizontal) {
                                    HStack(alignment: .center, spacing: QuestForgeSpacing.medium) {
                                        QuestCardView(quest: quest, isDimmed: false)
                                        snoozeWakeTime(for: quest, alignment: .trailing)
                                    }

                                    VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                                        QuestCardView(quest: quest, isDimmed: false)
                                        snoozeWakeTime(for: quest, alignment: .leading)
                                    }
                                }
                                .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                                .listRowBackground(Color.clear)
                                .swipeActions {
                                    Button {
                                        QuestEngine(modelContext: modelContext).restoreQuest(quest: quest)
                                    } label: {
                                        Label("Wake Up", systemImage: "sun.max")
                                    }
                                    .tint(.blue)
                                }
                            }
                        }
                    }

                    Section {
                        QuestSectionHeaderView(
                            title: "Retired",
                            subtitle: retiredQuests.isEmpty ? "No retired quests" : "Archived quests you can restore later",
                            accent: QuestForgePalette.warning
                        )
                        .listRowInsets(EdgeInsets(top: 12, leading: 2, bottom: 6, trailing: 2))
                        .listRowBackground(Color.clear)

                        if retiredQuests.isEmpty {
                            backlogEmptyState("No retired quests.")
                        } else {
                            ForEach(retiredQuests) { quest in
                                QuestCardView(quest: quest, isDimmed: true)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                                    .listRowBackground(Color.clear)
                                    .swipeActions(edge: .leading) {
                                        Button {
                                            QuestEngine(modelContext: modelContext).restoreQuest(quest: quest)
                                        } label: {
                                            Label("Restore", systemImage: "arrow.uturn.backward")
                                        }
                                        .tint(.green)
                                    }
                                    .swipeActions(edge: .trailing) {
                                        Button(role: .destructive) {
                                            QuestEngine(modelContext: modelContext).deleteQuest(quest)
                                        } label: {
                                            Label("Delete", systemImage: "trash")
                                        }
                                    }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .navigationTitle("Staging")
            }
        }
        .confirmationDialog(
            "Activate Orbit",
            isPresented: Binding(
                get: { pendingActivationOrbit != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingActivationOrbit = nil
                    }
                }
            ),
            titleVisibility: .visible
        ) {
            if let orbit = pendingActivationOrbit {
                Button("Archive Current Active Orbit") {
                    OrbitEngine(modelContext: modelContext).activateOrbit(
                        orbit,
                        resolvingActiveOrbitWith: .archiveCurrentActive
                    )
                    pendingActivationOrbit = nil
                }

                Button("Send Current Active Orbit to Pending") {
                    OrbitEngine(modelContext: modelContext).activateOrbit(
                        orbit,
                        resolvingActiveOrbitWith: .sendCurrentToPending
                    )
                    pendingActivationOrbit = nil
                }
            }

            Button("Cancel", role: .cancel) {
                pendingActivationOrbit = nil
            }
        } message: {
            if let orbit = pendingActivationOrbit, let activeOrbit {
                Text("Activate \"\(orbit.title)\" and replace \"\(activeOrbit.title)\".")
            }
        }
    }

    private func activatePendingOrbit(_ orbit: Orbit) {
        let orbitEngine = OrbitEngine(modelContext: modelContext)
        guard orbitEngine.hasActiveOrbit(excluding: orbit) else {
            orbitEngine.activateOrbit(orbit)
            return
        }

        pendingActivationOrbit = orbit
    }

    private func backlogEmptyState(_ message: String) -> some View {
        Text(message)
            .font(QuestForgeTypography.meta(using: appearance))
            .foregroundStyle(QuestForgePalette.textSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(appearance.spacing(QuestForgeSpacing.large))
            .questForgeCardStyle()
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
            .listRowBackground(Color.clear)
    }

    @ViewBuilder
    private func snoozeWakeTime(for quest: Quest, alignment: HorizontalAlignment) -> some View {
        if let until = quest.snoozedUntil {
            VStack(alignment: alignment, spacing: 4) {
                Text("Wakes in")
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textMuted)
                Text(until, style: .relative)
                    .font(.system(.caption, design: appearance.fontPreset.design, weight: .bold).monospacedDigit())
                    .foregroundStyle(QuestForgePalette.gold)
            }
        }
    }
}

private struct PendingOrbitRowView: View {
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let orbit: Orbit

    var body: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: appearance.spacing(QuestForgeSpacing.medium)) {
                    orbitTitle

                    Spacer()

                    orbitStateChip
                }

                VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                    orbitTitle

                    orbitStateChip
                }
            }

            if !orbit.note.isEmpty {
                Text(orbit.note)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
                    .lineLimit(3)
            }
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .questForgeCardStyle()
    }

    private var orbitTitle: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Text(orbit.title)
                .font(QuestForgeTypography.title(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)
                .lineLimit(2)
                .minimumScaleFactor(0.9)

            Text(orbit.targetAt.formatted(date: .abbreviated, time: .shortened))
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textSecondary)
        }
    }

    private var orbitStateChip: some View {
        QuestTagChip(
            title: orbit.state.label,
            tint: QuestForgePalette.glow.opacity(0.22),
            foreground: QuestForgePalette.textPrimary,
            systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90"
        )
    }
}
