import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ImportView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    let importMode: QuestForgeImportMode
    @State private var jsonText: String = ""
    @State private var statusMessage: String?
    @State private var showingFileImporter = false

    var body: some View {
        NavigationStack {
            importContent
                .navigationTitle(importMode.title)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                }
                .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.json]) { result in
                    switch result {
                    case .success(let url):
                        importFile(at: url)
                    case .failure(let error):
                        statusMessage = "Import canceled or failed: \(error.localizedDescription)"
                    }
                }
        }
    }

    private var importContent: some View {
        Group {
#if os(macOS)
            importControls
                .frame(minWidth: 520, minHeight: 420)
#else
            importControls
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
#endif
        }
    }

    private var importControls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(importMode.instructions)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                TextEditor(text: $jsonText)
                    .font(.system(.caption, design: .monospaced))
                    .frame(minHeight: 180)
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(Color.secondary.opacity(0.25))
                    }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        importSourceButtons
                    }

                    VStack(alignment: .leading, spacing: 12) {
                        importSourceButtons
                    }
                }

                HStack {
                    Spacer()

                    Button(importMode.title) {
                        runImport()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(jsonText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                Text(statusMessage ?? "Ready to import JSON.")
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(statusMessage == nil ? .secondary : .primary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20)
        }
    }

    private var importSourceButtons: some View {
        Group {
            Button("Choose JSON File") {
                showingFileImporter = true
            }
            .buttonStyle(.bordered)

#if os(macOS) && DEBUG
            Button("Debug Import Sample Factory JSON") {
                importFile(at: URL(fileURLWithPath: "/Users/elbancol/Documents/Xcode/QuestForge/Tools/QuestFactory/questforge_import_sample.json"))
            }
            .buttonStyle(.bordered)
#endif
        }
    }

    private func runImport() {
        guard let data = jsonText.data(using: .utf8) else {
            statusMessage = "Invalid text encoding."
            return
        }

        statusMessage = runImport(from: data)
    }

    private func importFile(at url: URL) {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer {
            if hasAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        do {
            let data = try Data(contentsOf: url)
            if let text = String(data: data, encoding: .utf8) {
                jsonText = text
            }
            statusMessage = runImport(from: data)
        } catch {
            statusMessage = "Failed to read file: \(error.localizedDescription)"
        }
    }

    private func runImport(from data: Data) -> String {
        QuestForgeImportRunner.runImport(mode: importMode, data: data, modelContext: modelContext)
    }
}
