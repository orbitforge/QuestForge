import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(\.modelContext) private var modelContext
    @State private var showingCalendarImportSheet = false

    var body: some View {
        NavigationStack {
            List {
                Section("Calendar") {
                    Button {
                        showingCalendarImportSheet = true
                    } label: {
                        Label("Import from Calendar", systemImage: "calendar.badge.plus")
                    }
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingCalendarImportSheet) {
                CalendarImportView(modelContext: modelContext)
            }
        }
    }
}
