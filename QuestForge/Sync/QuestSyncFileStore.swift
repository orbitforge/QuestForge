import Foundation

struct QuestSyncFileStore {
    private let fileManager: FileManager
    private let dateProvider: () -> Date

    init(
        fileManager: FileManager = .default,
        dateProvider: @escaping () -> Date = Date.init
    ) {
        self.fileManager = fileManager
        self.dateProvider = dateProvider
    }

    func syncFileExists(at url: URL) -> Bool {
        fileManager.fileExists(atPath: url.path)
    }

    func readEnvelope(from url: URL) throws -> QuestSyncEnvelope {
        let data = try Data(contentsOf: url)

        do {
            return try Self.decoder.decode(QuestSyncEnvelope.self, from: data)
        } catch {
            throw QuestSyncFileStoreError.malformedJSON(url: url, underlyingDescription: String(describing: error))
        }
    }

    func readEnvelopeIfExists(from url: URL) throws -> QuestSyncEnvelope? {
        guard syncFileExists(at: url) else { return nil }
        return try readEnvelope(from: url)
    }

    func writeEnvelope(_ envelope: QuestSyncEnvelope, to url: URL) throws {
        try createParentDirectoryIfNeeded(for: url)
        let data = try Self.encoder.encode(envelope)
        try data.write(to: url, options: [.atomic])
    }

    @discardableResult
    func backupExistingSyncFile(
        at syncFileURL: URL,
        to backupFolderURL: URL,
        sourceLabel: String? = nil
    ) throws -> URL? {
        guard syncFileExists(at: syncFileURL) else { return nil }

        try fileManager.createDirectory(at: backupFolderURL, withIntermediateDirectories: true)
        let destinationURL = uniqueBackupURL(
            in: backupFolderURL,
            sourceLabel: sourceLabel,
            date: dateProvider()
        )
        try fileManager.copyItem(at: syncFileURL, to: destinationURL)
        return destinationURL
    }

    @discardableResult
    func overwriteEnvelopeWithBackup(
        _ envelope: QuestSyncEnvelope,
        at syncFileURL: URL,
        backupFolderURL: URL,
        sourceLabel: String? = nil
    ) throws -> QuestSyncFileStoreWriteResult {
        let backupURL = try backupExistingSyncFile(
            at: syncFileURL,
            to: backupFolderURL,
            sourceLabel: sourceLabel
        )
        try writeEnvelope(envelope, to: syncFileURL)
        return QuestSyncFileStoreWriteResult(syncFileURL: syncFileURL, backupURL: backupURL)
    }

    func backupFileName(sourceLabel: String? = nil, date: Date) -> String {
        let label = Self.safeSourceLabel(sourceLabel) ?? "overwrite"
        return "questforge_sync_\(Self.backupTimestampFormatter.string(from: date))_before_\(label).json"
    }

    static func safeSourceLabel(_ sourceLabel: String?) -> String? {
        guard let sourceLabel else { return nil }
        let lowercased = sourceLabel.lowercased()
        let scalars = lowercased.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : "_"
        }
        let collapsed = String(scalars).split(separator: "_").joined(separator: "_")
        return collapsed.isEmpty ? nil : collapsed
    }

    private func createParentDirectoryIfNeeded(for url: URL) throws {
        let parentURL = url.deletingLastPathComponent()
        guard !parentURL.path.isEmpty else { return }
        try fileManager.createDirectory(at: parentURL, withIntermediateDirectories: true)
    }

    private func uniqueBackupURL(in folderURL: URL, sourceLabel: String?, date: Date) -> URL {
        let filename = backupFileName(sourceLabel: sourceLabel, date: date)
        let baseURL = folderURL.appendingPathComponent(filename)
        guard syncFileExists(at: baseURL) else { return baseURL }

        let stem = baseURL.deletingPathExtension().lastPathComponent
        let fileExtension = baseURL.pathExtension
        var suffix = 2

        while true {
            let candidate = folderURL.appendingPathComponent("\(stem)_\(suffix).\(fileExtension)")
            if !syncFileExists(at: candidate) {
                return candidate
            }
            suffix += 1
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    private static let backupTimestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd'T'HH-mm-ss'Z'"
        return formatter
    }()
}

struct QuestSyncFileStoreWriteResult: Equatable {
    var syncFileURL: URL
    var backupURL: URL?
}

enum QuestSyncFileStoreError: Error, Equatable, LocalizedError {
    case malformedJSON(url: URL, underlyingDescription: String)

    var errorDescription: String? {
        switch self {
        case let .malformedJSON(url, underlyingDescription):
            return "Malformed QuestSyncEnvelope JSON at \(url.path): \(underlyingDescription)"
        }
    }
}
