import Foundation
import OSLog
import SwiftData

enum PersistenceEngine {
    private static let logger = Logger(subsystem: "QuestForge", category: "Persistence")

    static func saveIfNeeded(context: ModelContext, operation: String) throws {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            logger.error("Persistence failed during \(operation, privacy: .public): \(error.localizedDescription, privacy: .public)")
            assertionFailure("Persistence failed during \(operation): \(error.localizedDescription)")
            throw error
        }
    }

    static func rollback(context: ModelContext, operation: String, error: Error) {
        logger.error("Rolling back \(operation, privacy: .public) after error: \(error.localizedDescription, privacy: .public)")
        context.rollback()
    }
}
