import Foundation

#if DEBUG

enum QuestFactoryRunMode: String, CaseIterable, Identifiable, Sendable {
    case quick
    case quality
    case plain
    case opera

    nonisolated var id: String {
        rawValue
    }

    nonisolated var displayName: String {
        switch self {
        case .quick:
            return "Quick Mode"
        case .quality:
            return "Quality Mode"
        case .plain:
            return "Plain Mode"
        case .opera:
            return "Full Goblin Opera"
        }
    }

    nonisolated var commandLineArgument: String {
        switch self {
        case .quick:
            return "quick"
        case .quality:
            return "quality"
        case .plain:
            return "plain"
        case .opera:
            return "opera"
        }
    }

    nonisolated var summary: String {
        switch self {
        case .quick:
            return "Single llama3_1_8b extractor with Arbiter Rick, flavor, finalizer, and assembler."
        case .quality:
            return "Validated pipeline with extractor auditions, Arbiter Rick, flavor, finalizer, and assembler."
        case .plain:
            return "Factual output using one extractor, Arbiter Rick, a plain finalizer, and the assembler."
        case .opera:
            return "Experimental mode. Currently aliases to Quality Mode until a larger pipeline exists."
        }
    }
}

struct QuestFactoryProcessResult: Sendable {
    let executablePath: String
    let arguments: [String]
    let workingDirectoryPath: String?
    let runMode: QuestFactoryRunMode?
    let runStartedAt: Date?
    let stdout: String
    let stderr: String
    let exitCode: Int32
    let questforgeImportJSONPath: String?
    let questforgeImportJSONFound: Bool?
    let questforgeImportJSONModificationDate: Date?
    let factoryRunReportPath: String?
    let factoryRunReportFound: Bool?
    let factoryRunReportModificationDate: Date?
}

enum QuestFactoryProcessRunner {
    nonisolated private static let staleOutputArtifactNames = [
        "questforge_import.json",
        "factory_run_report.json",
        "extracted_tasks_clean.json",
        "flavored_tasks.json",
        "arbiter_report.json",
        "flavor_raw.txt",
        "flavored_tasks_llm_raw.txt",
    ]

    nonisolated static func runEchoSmokeTest() async throws -> QuestFactoryProcessResult {
        try await run(
            executablePath: "/bin/echo",
            arguments: ["hello from QuestForge factory"]
        )
    }

    nonisolated static func runQuestFactoryScriptTest(
        rawTaskDump: String,
        runMode: QuestFactoryRunMode,
        questFactoryDirectoryURL: URL
    ) async throws -> QuestFactoryProcessResult {
        try await Task.detached(priority: .userInitiated) {
            let didStartAccess = questFactoryDirectoryURL.startAccessingSecurityScopedResource()
            defer {
                if didStartAccess {
                    questFactoryDirectoryURL.stopAccessingSecurityScopedResource()
                }
            }

            let rawTasksURL = questFactoryDirectoryURL.appendingPathComponent("raw_tasks.txt")
            let scriptURL = questFactoryDirectoryURL.appendingPathComponent("run_quest_factory.sh")
            let questforgeImportJSONURL = questFactoryDirectoryURL.appendingPathComponent("questforge_import.json")
            let factoryRunReportURL = questFactoryDirectoryURL.appendingPathComponent("factory_run_report.json")

            try deleteStaleOutputArtifacts(in: questFactoryDirectoryURL)

            do {
                try rawTaskDump.write(
                    to: rawTasksURL,
                    atomically: true,
                    encoding: .utf8
                )
            } catch {
                throw QuestFactoryProcessRunnerError.rawTaskWriteFailed(
                    path: rawTasksURL.path,
                    underlyingError: error
                )
            }

            let runStartedAt = Date()
            return try runSync(
                executablePath: scriptURL.path,
                arguments: ["--mode", runMode.commandLineArgument],
                workingDirectoryPath: questFactoryDirectoryURL.path,
                runMode: runMode,
                runStartedAt: runStartedAt,
                questforgeImportJSONPath: questforgeImportJSONURL.path,
                factoryRunReportPath: factoryRunReportURL.path
            )
        }.value
    }

    nonisolated private static func runSync(
        executablePath: String,
        arguments: [String],
        workingDirectoryPath: String? = nil,
        runMode: QuestFactoryRunMode? = nil,
        runStartedAt: Date? = nil,
        questforgeImportJSONPath: String? = nil,
        factoryRunReportPath: String? = nil
    ) throws -> QuestFactoryProcessResult {
#if os(macOS)
        let process = Process()
        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()

        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        if let workingDirectoryPath {
            process.currentDirectoryURL = URL(fileURLWithPath: workingDirectoryPath)
        }
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe

        try process.run()
        process.waitUntilExit()

        let stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        let stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
        let questforgeImportJSONFound = questforgeImportJSONPath.map { FileManager.default.fileExists(atPath: $0) }
        let factoryRunReportFound = factoryRunReportPath.map { FileManager.default.fileExists(atPath: $0) }

        return QuestFactoryProcessResult(
            executablePath: executablePath,
            arguments: arguments,
            workingDirectoryPath: workingDirectoryPath,
            runMode: runMode,
            runStartedAt: runStartedAt,
            stdout: String(data: stdoutData, encoding: .utf8) ?? "",
            stderr: String(data: stderrData, encoding: .utf8) ?? "",
            exitCode: process.terminationStatus,
            questforgeImportJSONPath: questforgeImportJSONPath,
            questforgeImportJSONFound: questforgeImportJSONFound,
            questforgeImportJSONModificationDate: modificationDateIfFileExists(atPath: questforgeImportJSONPath),
            factoryRunReportPath: factoryRunReportPath,
            factoryRunReportFound: factoryRunReportFound,
            factoryRunReportModificationDate: modificationDateIfFileExists(atPath: factoryRunReportPath)
        )
#else
        throw QuestFactoryProcessRunnerError.unsupportedPlatform
#endif
    }

    nonisolated private static func run(
        executablePath: String,
        arguments: [String],
        workingDirectoryPath: String? = nil,
        runMode: QuestFactoryRunMode? = nil,
        runStartedAt: Date? = nil,
        questforgeImportJSONPath: String? = nil,
        factoryRunReportPath: String? = nil
    ) async throws -> QuestFactoryProcessResult {
        try await Task.detached(priority: .userInitiated) {
            try runSync(
                executablePath: executablePath,
                arguments: arguments,
                workingDirectoryPath: workingDirectoryPath,
                runMode: runMode,
                runStartedAt: runStartedAt,
                questforgeImportJSONPath: questforgeImportJSONPath,
                factoryRunReportPath: factoryRunReportPath
            )
        }.value
    }

    nonisolated private static func deleteStaleOutputArtifacts(in questFactoryDirectoryURL: URL) throws {
        for artifactName in staleOutputArtifactNames {
            let artifactURL = questFactoryDirectoryURL.appendingPathComponent(artifactName)
            try deleteFileIfPresent(at: artifactURL)
        }

        let modelAuditionsURL = questFactoryDirectoryURL.appendingPathComponent("model_auditions")
        var isDirectory = ObjCBool(false)
        guard FileManager.default.fileExists(atPath: modelAuditionsURL.path, isDirectory: &isDirectory) else {
            return
        }
        guard isDirectory.boolValue else {
            throw QuestFactoryProcessRunnerError.outputCleanupFailed(
                path: modelAuditionsURL.path,
                reason: "Expected model_auditions to be a directory."
            )
        }

        let auditionFiles: [URL]
        do {
            auditionFiles = try FileManager.default.contentsOfDirectory(
                at: modelAuditionsURL,
                includingPropertiesForKeys: nil
            )
        } catch {
            throw QuestFactoryProcessRunnerError.outputCleanupFailed(
                path: modelAuditionsURL.path,
                reason: error.localizedDescription
            )
        }

        for auditionFile in auditionFiles where auditionFile.lastPathComponent.hasSuffix("_raw.txt") {
            try deleteFileIfPresent(at: auditionFile)
        }
    }

    nonisolated private static func deleteFileIfPresent(at url: URL) throws {
        var isDirectory = ObjCBool(false)
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else {
            return
        }
        guard !isDirectory.boolValue else {
            throw QuestFactoryProcessRunnerError.outputCleanupFailed(
                path: url.path,
                reason: "Expected a file but found a directory."
            )
        }

        do {
            try FileManager.default.removeItem(at: url)
        } catch {
            throw QuestFactoryProcessRunnerError.outputCleanupFailed(
                path: url.path,
                reason: error.localizedDescription
            )
        }
    }

    nonisolated private static func modificationDateIfFileExists(atPath path: String?) -> Date? {
        guard let path,
              FileManager.default.fileExists(atPath: path),
              let attributes = try? FileManager.default.attributesOfItem(atPath: path) else {
            return nil
        }

        return attributes[.modificationDate] as? Date
    }
}

enum QuestFactoryProcessRunnerError: LocalizedError {
    case rawTaskWriteFailed(path: String, underlyingError: Error)
    case outputCleanupFailed(path: String, reason: String)
    case unsupportedPlatform

    var errorDescription: String? {
        switch self {
        case let .rawTaskWriteFailed(path, underlyingError):
            return "Could not write raw_tasks.txt at \(path). Check that the selected QuestFactory folder has write permission. Underlying error: \(underlyingError.localizedDescription)"
        case let .outputCleanupFailed(path, reason):
            return "Could not delete stale Factory output at \(path). The Factory run was stopped so stale output cannot be previewed or imported. Reason: \(reason)"
        case .unsupportedPlatform:
            return "Process smoke tests are only available in the macOS debug app."
        }
    }
}

#endif
