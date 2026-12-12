# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Indoor navigation app for blind/visually impaired users (TÜBİTAK project). NFC tags are placed at locations in a building. Each tag is a node in a graph. The app reads a tag to find where the user is, computes a route, and speaks Turkish turn-by-turn directions. Users give input by voice (Turkish STT). All user-facing strings, TTS phrases, and log messages are in **Turkish**. Keep new UI text in Turkish, and give interactive widgets `Semantics` labels so screen readers (TalkBack/VoiceOver) can announce them.

## Commands

```bash
flutter pub get          # install dependencies
flutter run              # run on a connected device (NFC/STT/TTS need a real Android phone, not an emulator)
flutter analyze          # lint (flutter_lints via analysis_options.yaml)
flutter test             # run tests (there is no test/ directory yet)
flutter test test/foo_test.dart --plain-name "name"   # run a single test
```

## Architecture

**GetX** handles state, dependency injection, and (later) routing. The layout is:

- `lib/service/`: `GetxService` singletons that wrap hardware or storage: `TtsService` (flutter_tts, tr-TR), `SttService` (speech_to_text, picks a `tr*` locale), `NfcService` (nfc_manager), `DatabaseService` (sqflite). Each one has an async `init()` that returns `this`. `main.dart` registers them in order with `await Get.putAsync(() => X().init())` before `runApp`. To add a service, follow the same pattern.
- `lib/modules/<feature>/`: one feature per folder. Each holds a `GetxController` (gets services with `Get.find<T>()`) and a `GetView<Controller>` page. Controllers re-expose service `Rx` fields through getters, and pages read them with `Obx`. Controllers are registered in `main.dart` with `Get.lazyPut`. Right now the only module is `test_page`, a harness for testing TTS/STT/NFC by hand.
- `lib/model/`: plain data classes with `fromMap`/`toMap` for sqflite.

### Navigation graph data model

- `nodes` table → `NavigationNode` (`node_id`, `node_name`, unique `node_nfc_id`, nullable `arrival_note`, `floor` (ground floor = 0) and `door_number` (TEXT)).
- Schema version is `DatabaseService.schemaVersion` (2). `openOptions()` holds version/onCreate/onUpgrade and is reused by tests with `sqflite_common_ffi` (real SQLite). A new column needs `_onCreate`, an `onUpgrade` step, and a migration test in `test/service/database_migration_test.dart`.
- Debug-only field data loader: [lib/debug/field_seed.dart](lib/debug/field_seed.dart); usage in [docs/field_seed.md](docs/field_seed.md).
- `node_connections` table → `NodeConnections`: a **directed** edge (`start_node_id` → `destination_node_id`) with `distance_meters` (> 0) and a `direction`.
- `TurnDirection` enum ([lib/model/node_connections.dart](lib/model/node_connections.dart)) holds each direction's DB string, its Turkish TTS phrase, and a short label. The DB has a `CHECK` constraint that lists the allowed `direction` strings. **If you add or rename a `TurnDirection`, also update the CHECK in `DatabaseService._onCreate`, bump the DB `version`, and add an `onUpgrade` migration.**
- All table and column names live in `DBConstants` ([lib/service/database_service.dart](lib/service/database_service.dart)). Always use those constants and never hard-coded strings. Foreign keys are turned on in `onConfigure`, and deleting a node cascades to its edges.
- The query/repository layer has not been written yet (see the TODO in `DatabaseService`).
- The `more` package is a dependency so its graph and `shortestPath` (Dijkstra) can do route computation. This is not wired up yet.

### Platform notes

- The NFC tag ID is the hardware UID, formatted as uppercase colon-separated hex (e.g. `04:A1:2B:9C`). It is read only through `NfcTagAndroid`, so iOS returns no ID right now. Polling is limited to `iso14443`.
- Android permissions (`RECORD_AUDIO`, `INTERNET`, `NFC`) are in `android/app/src/main/AndroidManifest.xml`. iOS `Info.plist` has no NFC, speech, or microphone usage descriptions yet.
