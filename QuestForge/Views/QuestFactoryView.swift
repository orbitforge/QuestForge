import SwiftUI
import SwiftData

#if DEBUG

struct QuestFactoryView: View {
    private static let defaultQuestFactoryFolderURL = URL(fileURLWithPath: "/Users/elbancol/Documents/Xcode/QuestForge/Tools/QuestFactory")

    @Environment(\.modelContext) private var modelContext
    @Environment(QuestForgeAppearanceSettings.self) private var appearance
    @State private var rawTaskDump = ""
    @State private var questFactoryFolderURL = QuestFactoryView.defaultQuestFactoryFolderURL
    @State private var selectedRunMode: QuestFactoryRunMode = .quality
    @State private var isRunning = false
    @State private var runningDescription = ""
    @State private var processResult: QuestFactoryProcessResult?
    @State private var errorMessage: String?
    @State private var generatedQuestPreview: GeneratedQuestImportPreview?
    @State private var generatedQuestPreviewError: String?
    @State private var generatedQuestImportStatus: String?
    @State private var generatedQuestImportFailed = false
    @State private var factoryRunReport: FactoryRunReportSummary?
    @State private var factoryRunReportError: String?
    @State private var latestSuccessfulFactoryOutput: LatestSuccessfulFactoryOutput?
    @State private var isDeveloperToolsExpanded = false
    @State private var isFactoryLogExpanded = false

    var body: some View {
        NavigationStack {
            ZStack {
                QuestForgeBackground()

                ScrollView {
                    VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.large)) {
                        header
                        platformSupportNotice
                        folderAccess
                        taskDumpEditor
                        actionRow
                        generatedQuestPreviewSection
                        factoryRunReportSection
                        console
                    }
                    .padding(appearance.spacing(QuestForgeSpacing.large))
                    .frame(maxWidth: 860, alignment: .leading)
                }
            }
            .navigationTitle("Quest Factory")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Text("Quest Factory")
                .font(QuestForgeTypography.title(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)

            Text("Generate import-ready quests from a raw task dump")
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textSecondary)
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .questForgeCardStyle()
    }

    @ViewBuilder
    private var platformSupportNotice: some View {
        if !canRunLocalFactoryRunner {
            VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                Label("Local Runner Unavailable On This Platform", systemImage: "exclamationmark.triangle.fill")
                    .font(QuestForgeTypography.section(using: appearance))
                    .foregroundStyle(QuestForgePalette.warning)

                Text(platformExecutionNotice)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
            }
            .padding(appearance.spacing(QuestForgeSpacing.medium))
            .questForgeCardStyle()
        }
    }

    private var folderAccess: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
            Label("DEBUG local QuestFactory path", systemImage: "folder.badge.gearshape")
                .font(QuestForgeTypography.section(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)

            Text(questFactoryFolderURL.path)
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textSecondary)
                .textSelection(.enabled)
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .questForgeCardStyle()
    }

    private var taskDumpEditor: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
            Label("Raw Task Dump", systemImage: "text.alignleft")
                .font(QuestForgeTypography.section(using: appearance))
                .foregroundStyle(QuestForgePalette.textPrimary)

            runModePicker

            TextEditor(text: $rawTaskDump)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(QuestForgePalette.textPrimary)
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(minHeight: 180)
                .background(QuestForgePalette.backgroundTop.opacity(0.42))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(QuestForgePalette.border, lineWidth: 1)
                }
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .questForgeCardStyle()
    }

    private var runModePicker: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Picker("Factory Run Mode", selection: $selectedRunMode) {
                ForEach(QuestFactoryRunMode.allCases) { mode in
                    Text(mode.displayName)
                        .tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .disabled(isRunning)

            Text(selectedRunMode.summary)
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textSecondary)
                .textSelection(.enabled)
        }
    }

    private var actionRow: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
            HStack(spacing: appearance.spacing(QuestForgeSpacing.medium)) {
                Button {
                    runQuestFactoryScriptTest()
                } label: {
                    Label("Generate Quests", systemImage: "hammer")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(QuestForgePalette.backgroundTop)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(QuestForgePalette.gold)
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(QuestForgePalette.warning.opacity(0.65), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(isRunning || !canRunLocalFactoryRunner)
                .opacity((isRunning || !canRunLocalFactoryRunner) ? 0.55 : 1)

                Button {
                    clearFactoryOutput()
                } label: {
                    Label("Clear Factory Output", systemImage: "xmark.circle")
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(QuestForgePalette.textPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(QuestForgePalette.surface.opacity(0.85))
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(QuestForgePalette.border, lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(isRunning)
                .opacity(isRunning ? 0.55 : 1)

                if isRunning {
                    ProgressView()
                        .controlSize(.small)
                    Text(runningDescription)
                        .font(QuestForgeTypography.meta(using: appearance))
                        .foregroundStyle(QuestForgePalette.textSecondary)
                }

                Spacer()
            }

            DisclosureGroup("Developer Tools", isExpanded: $isDeveloperToolsExpanded) {
                Button {
                    runProcessSmokeTest()
                } label: {
                    Label("Run Process Smoke Test", systemImage: "terminal")
                        .font(QuestForgeTypography.meta(using: appearance).weight(.semibold))
                        .foregroundStyle(QuestForgePalette.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(QuestForgePalette.surface.opacity(0.55))
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(QuestForgePalette.border.opacity(0.75), lineWidth: 1)
                        }
                }
                .buttonStyle(.plain)
                .disabled(isRunning || !canRunLocalFactoryRunner)
                .opacity((isRunning || !canRunLocalFactoryRunner) ? 0.55 : 1)
                .padding(.top, appearance.spacing(QuestForgeSpacing.xSmall))
            }
            .font(QuestForgeTypography.meta(using: appearance))
            .foregroundStyle(QuestForgePalette.textSecondary)
        }
    }

    private var console: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
            HStack {
                Label("Factory Log", systemImage: statusIcon)
                    .font(QuestForgeTypography.section(using: appearance))
                    .foregroundStyle(QuestForgePalette.textPrimary)

                Spacer()

                Text(statusTitle)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(statusColor)

                if let exitCode = processResult?.exitCode {
                    Text("Exit \(exitCode)")
                        .font(QuestForgeTypography.meta(using: appearance))
                        .foregroundStyle(QuestForgePalette.textSecondary)
                }
            }

            DisclosureGroup("Show stdout / stderr console", isExpanded: $isFactoryLogExpanded) {
                Text(consoleText)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(QuestForgePalette.textPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                    .padding(appearance.spacing(QuestForgeSpacing.small))
                    .background(QuestForgePalette.backgroundTop.opacity(0.62))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(QuestForgePalette.border, lineWidth: 1)
                    }
                    .padding(.top, appearance.spacing(QuestForgeSpacing.xSmall))
            }
            .font(QuestForgeTypography.meta(using: appearance))
            .foregroundStyle(QuestForgePalette.textSecondary)

            if !isFactoryLogExpanded {
                Text(factoryLogSummary)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(appearance.spacing(QuestForgeSpacing.small))
                    .background(QuestForgePalette.backgroundTop.opacity(0.28))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(QuestForgePalette.border.opacity(0.75), lineWidth: 1)
                    }
            }
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .questForgeCardStyle()
    }

    private var generatedQuestPreviewSection: some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
            HStack {
                Label("Generated Quest Preview", systemImage: "scroll")
                    .font(QuestForgeTypography.section(using: appearance))
                    .foregroundStyle(QuestForgePalette.textPrimary)

                Spacer()

                if let generatedQuestPreview {
                    Text("\(generatedQuestPreview.quests.count) quest\(generatedQuestPreview.quests.count == 1 ? "" : "s")")
                        .font(QuestForgeTypography.meta(using: appearance))
                        .foregroundStyle(QuestForgePalette.textSecondary)
                }
            }

            Button {
                importGeneratedQuests()
            } label: {
                Label("Import Generated Quests", systemImage: "square.and.arrow.down")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(canImportGeneratedQuests ? QuestForgePalette.backgroundTop : QuestForgePalette.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(canImportGeneratedQuests ? QuestForgePalette.success : QuestForgePalette.surface.opacity(0.75))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(canImportGeneratedQuests ? QuestForgePalette.success.opacity(0.8) : QuestForgePalette.border, lineWidth: 1)
                    }
            }
            .buttonStyle(.plain)
            .disabled(!canImportGeneratedQuests)
            .opacity(canImportGeneratedQuests ? 1 : 0.55)

            if let generatedQuestImportStatus {
                Text(generatedQuestImportStatus)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(generatedQuestImportFailed ? QuestForgePalette.danger : QuestForgePalette.success)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(appearance.spacing(QuestForgeSpacing.small))
                    .background((generatedQuestImportFailed ? QuestForgePalette.danger : QuestForgePalette.success).opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke((generatedQuestImportFailed ? QuestForgePalette.danger : QuestForgePalette.success).opacity(0.55), lineWidth: 1)
                    }
            }

            if let generatedQuestPreviewError {
                Text(generatedQuestPreviewError)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.danger)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(appearance.spacing(QuestForgeSpacing.small))
                    .background(QuestForgePalette.danger.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(QuestForgePalette.danger.opacity(0.55), lineWidth: 1)
                    }
            } else if let generatedQuestPreview {
                if generatedQuestPreview.quests.isEmpty {
                    Text("questforge_import.json decoded, but it did not contain any quests to preview.")
                        .font(QuestForgeTypography.meta(using: appearance))
                        .foregroundStyle(QuestForgePalette.textSecondary)
                } else {
                    LazyVStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                        ForEach(generatedQuestPreview.quests) { quest in
                            generatedQuestPreviewCard(for: quest)
                        }
                    }
                }
            } else {
                Text("Generate Quests to create questforge_import.json and preview its quests here.")
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
            }
        }
        .padding(appearance.spacing(QuestForgeSpacing.medium))
        .questForgeCardStyle()
    }

    @ViewBuilder
    private var factoryRunReportSection: some View {
        if let factoryRunReportError {
            VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                Label("Factory Run Report", systemImage: "gauge.medium")
                    .font(QuestForgeTypography.section(using: appearance))
                    .foregroundStyle(QuestForgePalette.textPrimary)

                Text(factoryRunReportError)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.danger)
                    .textSelection(.enabled)
            }
            .padding(appearance.spacing(QuestForgeSpacing.medium))
            .questForgeCardStyle()
        } else if let factoryRunReport {
            VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.small)) {
                HStack {
                    Label("Factory Run Report", systemImage: "gauge.medium")
                        .font(QuestForgeTypography.section(using: appearance))
                        .foregroundStyle(QuestForgePalette.textPrimary)

                    Spacer()

                    if let exitStatus = factoryRunReport.exitStatus {
                        Text("Exit \(exitStatus)")
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(exitStatus == 0 ? QuestForgePalette.success : QuestForgePalette.warning)
                    }
                }

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 140), spacing: appearance.spacing(QuestForgeSpacing.small))],
                    alignment: .leading,
                    spacing: appearance.spacing(QuestForgeSpacing.small)
                ) {
                    factoryReportMetric("Mode", factoryRunReport.modeDisplay)
                    factoryReportMetric("Elapsed", factoryRunReport.elapsedSecondsDisplay)
                    factoryReportMetric("Tasks", factoryRunReport.tasksExtractedDisplay)
                    factoryReportMetric("Quests", factoryRunReport.questsGeneratedDisplay)
                    factoryReportMetric("Models", factoryRunReport.modelsAttemptedDisplay)
                    factoryReportMetric("Arbiter", factoryRunReport.arbiterWinnerDisplay)
                    factoryReportMetric("Status", factoryRunReport.exitStatusDisplay)
                }

                factoryReportMessages(
                    title: "Warnings",
                    messages: factoryRunReport.warningMessages,
                    tint: QuestForgePalette.warning
                )

                factoryReportMessages(
                    title: "Errors",
                    messages: factoryRunReport.errorMessages,
                    tint: QuestForgePalette.danger
                )

                if !factoryRunReport.stageTimingRows.isEmpty {
                    DisclosureGroup("Stage timings") {
                        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
                            ForEach(factoryRunReport.stageTimingRows) { timing in
                                HStack(alignment: .firstTextBaseline) {
                                    Text(timing.name)
                                        .lineLimit(1)
                                        .truncationMode(.middle)

                                    Spacer()

                                    Text(timing.elapsedSecondsDisplay)

                                    if let status = timing.status {
                                        Text("status \(status)")
                                            .foregroundStyle(status == 0 ? QuestForgePalette.success : QuestForgePalette.warning)
                                    }
                                }
                                .font(QuestForgeTypography.meta(using: appearance))
                                .foregroundStyle(QuestForgePalette.textSecondary)
                            }
                        }
                        .padding(.top, appearance.spacing(QuestForgeSpacing.xSmall))
                    }
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.textSecondary)
                }
            }
            .padding(appearance.spacing(QuestForgeSpacing.medium))
            .questForgeCardStyle()
        }
    }

    private var canImportGeneratedQuests: Bool {
        guard !isRunning,
              let generatedQuestPreview,
              !generatedQuestPreview.quests.isEmpty,
              generatedQuestPreviewError == nil,
              let latestSuccessfulFactoryOutput else {
            return false
        }

        return isFactoryOutputStillCurrent(latestSuccessfulFactoryOutput)
    }

    private var generatedQuestImportJSONURL: URL {
        questFactoryFolderURL.appendingPathComponent("questforge_import.json")
    }

    private var factoryRunReportURL: URL {
        questFactoryFolderURL.appendingPathComponent("factory_run_report.json")
    }

    private func factoryReportMetric(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(QuestForgePalette.textSecondary)

            Text(value)
                .font(.callout.weight(.semibold))
                .foregroundStyle(QuestForgePalette.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(appearance.spacing(QuestForgeSpacing.small))
        .background(QuestForgePalette.backgroundTop.opacity(0.36))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(QuestForgePalette.border, lineWidth: 1)
        }
    }

    @ViewBuilder
    private func factoryReportMessages(title: String, messages: [String], tint: Color) -> some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            Text("\(title): \(messages.count)")
                .font(QuestForgeTypography.meta(using: appearance))
                .foregroundStyle(messages.isEmpty ? QuestForgePalette.textSecondary : tint)

            if !messages.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(messages, id: \.self) { message in
                        Text("- \(message)")
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(QuestForgePalette.textPrimary)
                            .textSelection(.enabled)
                    }
                }
                .padding(appearance.spacing(QuestForgeSpacing.small))
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(tint.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(tint.opacity(0.55), lineWidth: 1)
                }
            }
        }
    }

    private func generatedQuestPreviewCard(for quest: GeneratedQuestPreviewQuest) -> some View {
        VStack(alignment: .leading, spacing: appearance.spacing(QuestForgeSpacing.xSmall)) {
            HStack(alignment: .firstTextBaseline) {
                Text(quest.title)
                    .font(.headline)
                    .foregroundStyle(QuestForgePalette.textPrimary)

                Spacer()

                Text(quest.categoryDisplay)
                    .font(QuestForgeTypography.meta(using: appearance))
                    .foregroundStyle(QuestForgePalette.gold)
            }

            HStack(spacing: appearance.spacing(QuestForgeSpacing.small)) {
                Label("\(quest.objectives.count) objective\(quest.objectives.count == 1 ? "" : "s")", systemImage: "checklist")

                if let dueDateTimeDisplay = quest.dueDateTimeDisplay {
                    Label(dueDateTimeDisplay, systemImage: "calendar")
                }

                if let priorityDisplay = quest.priorityDisplay {
                    Label(priorityDisplay, systemImage: "flag")
                }

                if let difficultyDisplay = quest.difficultyDisplay {
                    Label(difficultyDisplay, systemImage: "gauge.medium")
                }
            }
            .font(QuestForgeTypography.meta(using: appearance))
            .foregroundStyle(QuestForgePalette.textSecondary)

            if !quest.objectiveBulletTexts.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(quest.objectiveBulletTexts, id: \.self) { objectiveText in
                        Text("- \(objectiveText)")
                            .font(QuestForgeTypography.meta(using: appearance))
                            .foregroundStyle(QuestForgePalette.textPrimary)
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(appearance.spacing(QuestForgeSpacing.small))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(QuestForgePalette.backgroundTop.opacity(0.38))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(QuestForgePalette.border, lineWidth: 1)
        }
    }

    private var statusTitle: String {
        if isRunning {
            return "Running"
        }
        if errorMessage != nil {
            return "Error"
        }
        if let processResult {
            return processResult.exitCode == 0 ? "Completed" : "Exited with Failure"
        }
        return "Ready"
    }

    private var statusIcon: String {
        if isRunning {
            return "hourglass"
        }
        if errorMessage != nil {
            return "exclamationmark.triangle.fill"
        }
        if let processResult {
            return processResult.exitCode == 0 ? "checkmark.circle.fill" : "xmark.octagon.fill"
        }
        return "terminal"
    }

    private var statusColor: Color {
        if isRunning {
            return QuestForgePalette.gold
        }
        if errorMessage != nil {
            return QuestForgePalette.danger
        }
        if let processResult {
            return processResult.exitCode == 0 ? QuestForgePalette.success : QuestForgePalette.warning
        }
        return QuestForgePalette.textSecondary
    }

    private var consoleText: String {
        if isRunning {
            return runningDescription
        }

        if let errorMessage {
            return "Error:\n\(errorMessage)"
        }

        guard let processResult else {
            return "No process has been run yet."
        }

        return """
        Mode:
        \(processResult.runMode?.displayName ?? "(not applicable)")

        Command:
        \(commandLine(for: processResult))

        Working directory:
        \(processResult.workingDirectoryPath ?? "(default)")

        Stdout:
        \(display(processResult.stdout))

        Stderr:
        \(display(processResult.stderr))

        questforge_import.json:
        \(questforgeImportJSONStatus(for: processResult))

        factory_run_report.json:
        \(factoryRunReportStatus(for: processResult))
        """
    }

    private var factoryLogSummary: String {
        if isRunning {
            return runningDescription
        }

        if let errorMessage {
            return "Error: \(errorMessage)"
        }

        guard let processResult else {
            return "No factory process output yet."
        }

        return "\(processResult.runMode?.displayName ?? "Process") completed with exit \(processResult.exitCode). \(questforgeImportJSONStatus(for: processResult)); \(factoryRunReportStatus(for: processResult))"
    }

    private func clearFactoryOutput() {
        processResult = nil
        errorMessage = nil
        generatedQuestPreview = nil
        generatedQuestPreviewError = nil
        generatedQuestImportStatus = nil
        generatedQuestImportFailed = false
        factoryRunReport = nil
        factoryRunReportError = nil
        latestSuccessfulFactoryOutput = nil
        runningDescription = ""
        isFactoryLogExpanded = false
    }

    private func handleQuestFactoryProcessResult(_ result: QuestFactoryProcessResult) {
        processResult = result
        loadFactoryRunReportIfAvailable(from: result)
        loadGeneratedQuestPreviewIfAvailable(from: result)
    }

    private func runProcessSmokeTest() {
        guard canRunLocalFactoryRunner else {
            clearFactoryOutput()
            errorMessage = platformExecutionNotice
            return
        }

        clearFactoryOutput()
        isRunning = true
        runningDescription = "Executing: /bin/echo hello from QuestForge factory"

        Task {
            do {
                processResult = try await QuestFactoryProcessRunner.runEchoSmokeTest()
            } catch {
                errorMessage = error.localizedDescription
            }
            isRunning = false
            runningDescription = ""
        }
    }

    private func runQuestFactoryScriptTest() {
        guard canRunLocalFactoryRunner else {
            clearFactoryOutput()
            errorMessage = platformExecutionNotice
            return
        }

        clearFactoryOutput()
        isRunning = true
        runningDescription = "Executing \(selectedRunMode.displayName): \(questFactoryFolderURL.appendingPathComponent("run_quest_factory.sh").path) --mode \(selectedRunMode.commandLineArgument)"

        Task {
            do {
                let result = try await QuestFactoryProcessRunner.runQuestFactoryScriptTest(
                    rawTaskDump: rawTaskDump,
                    runMode: selectedRunMode,
                    questFactoryDirectoryURL: questFactoryFolderURL
                )
                handleQuestFactoryProcessResult(result)
            } catch {
                errorMessage = error.localizedDescription
            }
            isRunning = false
            runningDescription = ""
        }
    }

    private func importGeneratedQuests() {
        guard canImportGeneratedQuests else {
            generatedQuestImportStatus = "Generate Quests and confirm the generated preview before importing."
            generatedQuestImportFailed = true
            return
        }

        guard let latestSuccessfulFactoryOutput,
              isFactoryOutputStillCurrent(latestSuccessfulFactoryOutput) else {
            generatedQuestImportStatus = "Generated quest import is no longer tied to the latest successful Factory run. Generate Quests again before importing."
            generatedQuestImportFailed = true
            return
        }

        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: latestSuccessfulFactoryOutput.questforgeImportJSONPath))
            let result = QuestForgeImportRunner.runImport(mode: .quests, data: data, modelContext: modelContext)
            generatedQuestImportStatus = result
            generatedQuestImportFailed = result.lowercased().contains("failed")
                || result.lowercased().contains("invalid")
                || result.lowercased().contains("unsupported")
        } catch {
            generatedQuestImportStatus = "Failed to read generated quest import JSON: \(error.localizedDescription)"
            generatedQuestImportFailed = true
        }
    }

    private func commandLine(for result: QuestFactoryProcessResult) -> String {
        let arguments = result.arguments.joined(separator: " ")
        return arguments.isEmpty ? result.executablePath : "\(result.executablePath) \(arguments)"
    }

    private func questforgeImportJSONStatus(for result: QuestFactoryProcessResult) -> String {
        guard let path = result.questforgeImportJSONPath,
              let found = result.questforgeImportJSONFound else {
            return "(not checked)"
        }

        return found ? "Found at \(path)" : "Not found at \(path)"
    }

    private func factoryRunReportStatus(for result: QuestFactoryProcessResult) -> String {
        guard let path = result.factoryRunReportPath,
              let found = result.factoryRunReportFound else {
            return "(not checked)"
        }

        return found ? "Found at \(path)" : "Not found at \(path)"
    }

    private func display(_ text: String) -> String {
        text.isEmpty ? "(empty)" : text.trimmingCharacters(in: .newlines)
    }

    private var canRunLocalFactoryRunner: Bool {
#if os(macOS)
        true
#else
        false
#endif
    }

    private var platformExecutionNotice: String {
#if os(macOS)
        "QuestFactory local shell execution is available in macOS debug builds."
#elseif os(iOS)
        if ProcessInfo.processInfo.isiOSAppOnMac {
            return "Running as Designed for iPad on Mac. This debug screen is available, but local QuestFactory script execution requires a true macOS debug build."
        }
        return "QuestFactory local shell execution is macOS-only. Use a true macOS debug build to run the local QuestFactory pipeline."
#else
        "QuestFactory local shell execution is unavailable on this platform."
#endif
    }

    private func loadGeneratedQuestPreviewIfAvailable(from result: QuestFactoryProcessResult) {
        latestSuccessfulFactoryOutput = nil
        generatedQuestPreview = nil

        guard let runStartedAt = result.runStartedAt else {
            generatedQuestPreviewError = "Factory run did not provide freshness metadata. Preview/import blocked."
            return
        }

        guard result.exitCode == 0 else {
            generatedQuestPreviewError = "Factory exited with status \(result.exitCode). Preview stayed empty and questforge_import.json was not read; see Factory Log and Factory Run Report for details."
            return
        }

        guard result.questforgeImportJSONFound == true,
              let path = result.questforgeImportJSONPath else {
            generatedQuestPreviewError = "Factory completed but did not produce questforge_import.json after this run. Preview/import blocked."
            return
        }

        guard result.factoryRunReportFound == true,
              let factoryRunReportPath = result.factoryRunReportPath else {
            generatedQuestPreviewError = "Factory completed but did not produce factory_run_report.json after this run. Preview/import blocked."
            return
        }

        guard let questforgeImportModificationDate = result.questforgeImportJSONModificationDate,
              questforgeImportModificationDate >= runStartedAt else {
            generatedQuestPreviewError = "questforge_import.json is not fresh for this run. Modified: \(factoryDateDisplay(result.questforgeImportJSONModificationDate)); run started: \(factoryDateDisplay(runStartedAt)). Preview/import blocked."
            return
        }

        guard let factoryRunReportModificationDate = result.factoryRunReportModificationDate,
              factoryRunReportModificationDate >= runStartedAt else {
            generatedQuestPreviewError = "factory_run_report.json is not fresh for this run. Modified: \(factoryDateDisplay(result.factoryRunReportModificationDate)); run started: \(factoryDateDisplay(runStartedAt)). Preview/import blocked."
            return
        }

        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: path))
            generatedQuestPreview = try JSONDecoder().decode(GeneratedQuestImportPreview.self, from: data)
            generatedQuestPreviewError = nil
            latestSuccessfulFactoryOutput = LatestSuccessfulFactoryOutput(
                runStartedAt: runStartedAt,
                questforgeImportJSONPath: path,
                questforgeImportJSONModificationDate: questforgeImportModificationDate,
                factoryRunReportPath: factoryRunReportPath,
                factoryRunReportModificationDate: factoryRunReportModificationDate
            )
        } catch {
            generatedQuestPreview = nil
            generatedQuestPreviewError = "Could not decode questforge_import.json for preview: \(error.localizedDescription)"
        }
    }

    private func loadFactoryRunReportIfAvailable(from result: QuestFactoryProcessResult) {
        guard result.factoryRunReportFound == true,
              let factoryRunReportPath = result.factoryRunReportPath else {
            if result.exitCode == 0 {
                factoryRunReportError = "Factory completed but did not produce factory_run_report.json after this run."
            }
            return
        }

        if let runStartedAt = result.runStartedAt {
            guard let factoryRunReportModificationDate = result.factoryRunReportModificationDate,
                  factoryRunReportModificationDate >= runStartedAt else {
                factoryRunReportError = "factory_run_report.json is not fresh for this run. Modified: \(factoryDateDisplay(result.factoryRunReportModificationDate)); run started: \(factoryDateDisplay(runStartedAt))."
                return
            }
        }

        guard FileManager.default.fileExists(atPath: factoryRunReportPath) else {
            return
        }

        do {
            let data = try Data(contentsOf: URL(fileURLWithPath: factoryRunReportPath))
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            factoryRunReport = try decoder.decode(FactoryRunReportSummary.self, from: data)
            factoryRunReportError = nil
        } catch {
            factoryRunReport = nil
            factoryRunReportError = "Could not decode factory_run_report.json: \(error.localizedDescription)"
        }
    }

    private func isFactoryOutputStillCurrent(_ output: LatestSuccessfulFactoryOutput) -> Bool {
        guard output.questforgeImportJSONPath == generatedQuestImportJSONURL.path,
              output.factoryRunReportPath == factoryRunReportURL.path,
              let currentImportModificationDate = modificationDate(at: generatedQuestImportJSONURL),
              let currentReportModificationDate = modificationDate(at: factoryRunReportURL) else {
            return false
        }

        return currentImportModificationDate == output.questforgeImportJSONModificationDate
            && currentReportModificationDate == output.factoryRunReportModificationDate
            && currentImportModificationDate >= output.runStartedAt
            && currentReportModificationDate >= output.runStartedAt
    }

    private func modificationDate(at url: URL) -> Date? {
        guard FileManager.default.fileExists(atPath: url.path),
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
            return nil
        }

        return attributes[.modificationDate] as? Date
    }

    private func factoryDateDisplay(_ date: Date?) -> String {
        guard let date else {
            return "(missing)"
        }

        return ISO8601DateFormatter().string(from: date)
    }
}

private struct LatestSuccessfulFactoryOutput {
    let runStartedAt: Date
    let questforgeImportJSONPath: String
    let questforgeImportJSONModificationDate: Date
    let factoryRunReportPath: String
    let factoryRunReportModificationDate: Date
}

private struct FactoryRunReportSummary: Decodable {
    let mode: String?
    let elapsedSeconds: Double?
    let tasksExtracted: Int?
    let questsGenerated: Int?
    let modelsAttempted: [String]?
    let arbiterWinner: String?
    let stageTimings: [FactoryRunStageTiming]?
    let warnings: [String]?
    let errors: [String]?
    let exitStatus: Int?

    var modeDisplay: String {
        mode?.nilIfBlank ?? "(unknown)"
    }

    var elapsedSecondsDisplay: String {
        guard let elapsedSeconds else {
            return "(unknown)"
        }
        return "\(String(format: "%.2f", elapsedSeconds))s"
    }

    var tasksExtractedDisplay: String {
        countDisplay(tasksExtracted)
    }

    var questsGeneratedDisplay: String {
        countDisplay(questsGenerated)
    }

    var modelsAttemptedDisplay: String {
        guard let models = modelsAttempted?.compactMap(\.nilIfBlank),
              !models.isEmpty else {
            return "(none)"
        }
        return models.joined(separator: ", ")
    }

    var arbiterWinnerDisplay: String {
        arbiterWinner?.nilIfBlank ?? "(none)"
    }

    var exitStatusDisplay: String {
        guard let exitStatus else {
            return "(unknown)"
        }
        return "\(exitStatus)"
    }

    var warningMessages: [String] {
        warnings?.compactMap(\.nilIfBlank) ?? []
    }

    var errorMessages: [String] {
        errors?.compactMap(\.nilIfBlank) ?? []
    }

    var stageTimingRows: [FactoryRunStageTiming] {
        self.stageTimings?.filter { !$0.name.isEmpty } ?? []
    }

    private func countDisplay(_ value: Int?) -> String {
        guard let value else {
            return "(unknown)"
        }
        return "\(value)"
    }
}

private struct FactoryRunStageTiming: Decodable, Identifiable {
    let name: String
    let elapsedSeconds: Double?
    let status: Int?

    var id: String {
        "\(name)-\(elapsedSecondsDisplay)-\(status.map(String.init) ?? "unknown")"
    }

    var elapsedSecondsDisplay: String {
        guard let elapsedSeconds else {
            return "(unknown)"
        }
        return "\(String(format: "%.2f", elapsedSeconds))s"
    }
}

private struct GeneratedQuestImportPreview: Decodable {
    let quests: [GeneratedQuestPreviewQuest]

    init(from decoder: Decoder) throws {
        let singleValueContainer = try decoder.singleValueContainer()
        if let quests = try? singleValueContainer.decode([GeneratedQuestPreviewQuest].self) {
            self.quests = quests
            return
        }

        let keyedContainer = try decoder.container(keyedBy: CodingKeys.self)
        if let quests = try keyedContainer.decodeIfPresent([GeneratedQuestPreviewQuest].self, forKey: .quests) {
            self.quests = quests
            return
        }
        if let quests = try keyedContainer.decodeIfPresent([GeneratedQuestPreviewQuest].self, forKey: .generatedQuests) {
            self.quests = quests
            return
        }
        self.quests = try keyedContainer.decode([GeneratedQuestPreviewQuest].self, forKey: .items)
    }

    private enum CodingKeys: String, CodingKey {
        case quests
        case generatedQuests
        case items
    }
}

private struct GeneratedQuestPreviewQuest: Decodable, Identifiable {
    let importId: String?
    let title: String
    let category: String?
    let objectives: [GeneratedQuestPreviewObjective]
    let dueDate: String?
    let dueTime: String?
    let priority: Int?
    let difficultyTier: Int?
    let difficulty: String?

    var id: String {
        importId ?? "\(title)-\(categoryDisplay)-\(dueDateTimeDisplay ?? "no-due-date")"
    }

    var categoryDisplay: String {
        category?.nilIfBlank ?? "Uncategorized"
    }

    var objectiveBulletTexts: [String] {
        objectives
            .map(\.text)
            .compactMap(\.nilIfBlank)
            .map { text in
                text.count > 96 ? "\(String(text.prefix(93)))..." : text
            }
    }

    var dueDateTimeDisplay: String? {
        guard let dueDate = dueDate?.nilIfBlank else {
            return nil
        }
        guard let dueTime = dueTime?.nilIfBlank else {
            return dueDate
        }
        return "\(dueDate) \(dueTime)"
    }

    var priorityDisplay: String? {
        priority.map { "Priority \($0)" }
    }

    var difficultyDisplay: String? {
        if let difficulty = difficulty?.nilIfBlank {
            return difficulty
        }
        return difficultyTier.map { "Difficulty \($0)" }
    }

    private enum CodingKeys: String, CodingKey {
        case importId
        case title
        case category
        case objectives
        case dueDate
        case dueTime
        case priority
        case difficultyTier
        case difficulty
    }
}

private struct GeneratedQuestPreviewObjective: Decodable {
    let text: String
}

private extension String {
    var nilIfBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

#endif
