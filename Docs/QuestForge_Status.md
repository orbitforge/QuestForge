# QuestForge Status

## Current Validated Milestones

- Factory UI runs QuestFactory pipeline from app.
- Preview renders generated quests.
- Import Generated Quests uses `QuestForgeImportRunner.runImport(mode: .quests, data:modelContext:)`.
- Stable `importId` dedupe confirmed.
- Run modes exist: quick, quality, plain, opera.
- `factory_run_report.json` benchmark breadcrumbs exist.
- v0.1 app icon installed.
- Stale-output guard implemented.
- Real task dump robustness fix implemented.

## Recently Completed

- iPhone responsive layout pass implemented across Quests, Staging, Legend, detail, orbit, calendar, settings, and import surfaces.
- Factory tab hidden from iPhone/iOS using macOS DEBUG gating.
- Local Factory sample import button kept macOS DEBUG-only.
- Generic iOS Simulator build passed.
- macOS Debug build passed.

## Parked

- JSON file import picker / `NSOpenPanel`.
- iPhone Factory support.

## Current Known Work

- Manual visual inspection on actual iPhone/simulator.
- Mode evaluation over real use.
- Possible per-model timing inside quality script later.
