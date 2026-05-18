# QuestForge Codex Guide

## Project Summary

QuestForge is a Swift/SwiftUI app for converting tasks into RPG-style quests.

## Architecture Guardrails

- Native app imports should use the existing `QuestForgeImportRunner`.
- Factory UI is macOS DEBUG-only.
- Factory runs local QuestFactory scripts from `Tools/QuestFactory/`.
- Do not port the Python/MLX pipeline into Swift.
- Do not create a parallel importer.
- JSON file picker / `NSOpenPanel` path is parked due crashes.
- Preferred Factory path: raw task text -> QuestFactory pipeline -> preview -> import.

## Important Paths

- QuestForge app source: `QuestForge/`
- QuestFactory tools: `Tools/QuestFactory/`
- Factory output: `Tools/QuestFactory/questforge_import.json`
- Factory report: `Tools/QuestFactory/factory_run_report.json`

## Build Commands

macOS Debug:

```sh
xcodebuild -project QuestForge.xcodeproj -scheme QuestForge -configuration Debug -destination platform=macOS -derivedDataPath /tmp/QuestForgeDerivedData CODE_SIGNING_ALLOWED=NO build
```

iOS Simulator Debug:

```sh
xcodebuild -project QuestForge.xcodeproj -scheme QuestForge -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 16' -derivedDataPath /tmp/QuestForgeiOSDerivedData CODE_SIGNING_ALLOWED=NO build
```

## Testing Guidance

- If Swift UI/platform files change, build macOS and iOS when relevant.
- If QuestFactory scripts change, run quick/plain/quality from `Tools/QuestFactory/`.
- Do not run expensive scripts unless the task explicitly calls for them.

## Platform Guidance

- Hide/disable Factory on iPhone/iOS.
- Keep macOS DEBUG Factory available.

## Codex Response Style

- Keep routine repo-inspection narration minimal.
- Mention unrelated dirty files only once when they are relevant to scope or safety.
- Keep final reports focused on changed files, validation, assumptions/gaps, and any requested tracking phrase.

## Design Doctrine

- Downstream robustness before upstream abundance.
- Don't automate the ore drill until the smelter stops exploding.
- Lean Goblin Doctrine:
  - Prefer one-shot local models over resident servers unless justified.
  - Keep file handoffs inspectable.
  - Prioritize observability before polish.
  - Treat memory release/resource cleanup as a design goal.
