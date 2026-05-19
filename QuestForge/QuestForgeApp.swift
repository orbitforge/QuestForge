import SwiftUI
import SwiftData

@main
struct QuestForgeApp: App {
    @Environment(\.scenePhase) private var scenePhase
    let container: ModelContainer
    @State private var appearanceSettings = QuestForgeAppearanceSettings.load()
    @State private var questRefreshState = QuestForgeQuestRefreshState()
    private let orbitAlertCoordinator = OrbitAlertCoordinator.shared
    
    init() {
        do {
            let schema = Schema([
                Quest.self,
                LegendEntry.self,
                Orbit.self
            ])
            let configuration = ModelConfiguration(
                schema: schema,
                isStoredInMemoryOnly: false,
                cloudKitDatabase: .none
            )
            container = try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Could not initialize ModelContainer: \(error.localizedDescription)")
        }
    }
    
    var body: some Scene {
        WindowGroup {
            MainTabView()
                .preferredColorScheme(.dark)
                .modelContainer(container)
                .environment(appearanceSettings)
                .environment(questRefreshState)
                .dynamicTypeSize(appearanceSettings.dynamicTypeSize)
                .task {
                    orbitAlertCoordinator.prepare(modelContext: container.mainContext)
                }
                .onChange(of: scenePhase) { old, new in
                    if new == .active {
                        refreshScheduleState()
                    }
                }
                .task(id: scenePhase) {
                    guard scenePhase == .active else { return }
                    refreshScheduleState()
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(30))
                        guard !Task.isCancelled, scenePhase == .active else { return }
                        refreshScheduleState()
                    }
                }
        }
    }

    @MainActor
    private func refreshScheduleState() {
        let engine = QuestEngine(modelContext: container.mainContext)
        engine.checkSnoozeExpiry()
        engine.checkOverdue()
        orbitAlertCoordinator.refreshSoon(modelContext: container.mainContext)
    }
}

@Observable
final class QuestForgeQuestRefreshState {
    var questDataRevision = 0

    func bumpQuestDataRevision() {
        questDataRevision += 1
    }
}

struct MainTabView: View {
    var body: some View {
        TabView {
            QuestListView()
                .tabItem {
                    Label("Quests", systemImage: "bolt.fill")
                }
            
            BacklogView()
                .tabItem {
                    Label("Staging", systemImage: "archivebox.fill")
                }
            
            LegendLogView()
                .tabItem {
                    Label("Legend", systemImage: "sparkles")
                }
            
            StatsView()
                .tabItem {
                    Label("Stats", systemImage: "chart.bar.fill")
                }

#if os(macOS) && DEBUG
            QuestFactoryView()
                .tabItem {
                    Label("Factory", systemImage: "terminal")
                }
#endif
            
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
        }
    }
}

struct StatsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(QuestForgeAppearanceSettings.self) private var appearance

    private var xpEngine: XPEngine {
        XPEngine(modelContext: modelContext)
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                QuestForgeBackground()

                List {
                    Section {
                        StatRow(label: "Daily XP", value: "\(xpEngine.getDailyXP())")
                        StatRow(label: "Weekly XP", value: "\(xpEngine.getWeeklyXP())")
                    } header: {
                        Text("XP Progress")
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(QuestForgePalette.gold)
                    }
                    .listRowInsets(QuestForgeScreenLayout.rowInsets(using: appearance))
                    .listRowBackground(QuestForgePalette.surface)
                }
                .questForgeDarkListStyle()
            }
            .navigationTitle("Stats")
        }
    }
}

struct StatRow: View {
    let label: String
    let value: String
    var body: some View {
        HStack {
            Text(label)
                .foregroundStyle(QuestForgePalette.textSecondary)
            Spacer()
            Text(value)
                .foregroundStyle(QuestForgePalette.textPrimary)
                .bold()
        }
    }
}
