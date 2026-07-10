# PWA to Native Swift Conversion Review

## Overview
This document outlines the findings from the review of the process of converting the QuestForge PWA into a native Swift application.

## Strengths
- **Architecture**: The application follows a modular architecture separating concerns into Engine, Models, Sync, and Views cleanly.
- **Modern Swift**: Excellent adoption of modern Swift paradigms including `@Observable` macros and `SwiftData` for local persistence.
- **Local-First Principles**: The app maintains strict adherence to local-first principles, ensuring data privacy and offline capability by design (e.g. `QuestSyncService`, local model context usage).

## Inefficiencies
- **SwiftData Anti-Patterns**: The use of JSON Data blobs to store relationships (e.g., `objectiveData` and `recurringRuleData` in `Quest.swift`) circumvents SwiftData's built-in `@Relationship` functionality, leading to complex boilerplate for serialization/deserialization on every read/write.
- **Manual Sync Implementation**: The custom manual sync implementation (`QuestSyncService`, `QuestSyncMerger`, etc.) introduces significant complexity and potential for merge conflicts. This could be largely avoided by utilizing SwiftData's native CloudKit support.
- **Excessive Explicit Saves**: Calling `try modelContext.save()` explicitly on virtually every action (e.g. inside `PersistenceEngine.saveIfNeeded` called from `QuestEngine.swift` CRUD methods) can cause performance bottlenecks. It is generally better to rely on SwiftData's auto-save functionality or batch saves when appropriate.

## Contradictions
- **File Importer Status**: `Docs/QuestForge_Status.md` and `AGENTS.md` explicitly state that the "JSON file import picker / `NSOpenPanel`" path is "parked due crashes." However, `QuestForge/Views/ImportView.swift` actively utilizes the `.fileImporter` modifier (which invokes `NSOpenPanel` on macOS) indicating a divergence between the documented status/guardrails and the active codebase implementation.
