import SwiftUI
import SwiftData

@main
struct QuestForgeApp: App {
    @Environment(\.scenePhase) private var scenePhase
    let container: ModelContainer
    @State private var appearanceSettings = QuestForgeAppearanceSettings.load()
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
                .modelContainer(container)
                .environment(appearanceSettings)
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
    let xpEngine: XPEngine
    
    init() {
        // Need a hack to get context for XPEngine if we aren't passing it in.
        // For simplicity in Phase 1, we'll use a real view with @Query instead.
        self.xpEngine = XPEngine(modelContext: ModelContext(try! ModelContainer(for: Quest.self, LegendEntry.self)))
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section("XP Progress") {
                    StatRow(label: "Daily XP", value: "\(XPEngine(modelContext: modelContext).getDailyXP())")
                    StatRow(label: "Weekly XP", value: "\(XPEngine(modelContext: modelContext).getWeeklyXP())")
                }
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
            Spacer()
            Text(value).bold()
        }
    }
}
