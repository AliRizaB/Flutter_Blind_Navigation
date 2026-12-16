# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Indoor navigation app for blind/visually impaired users (TÜBİTAK project). NFC tags are placed at locations in a building. Each tag is a node in a graph. The app reads a tag to find where the user is, computes a route, and speaks Turkish turn-by-turn directions. Users give input by voice (Turkish STT). All user-facing strings, TTS phrases, and log messages are in **Turkish**. Keep new UI text in Turkish, and give interactive widgets `Semantics` labels so screen readers (TalkBack/VoiceOver) can announce them.

## Commands

```bash
flutter pub get          # install dependencies
flutter run              # run on a connected device (NFC/STT/TTS need a real Android phone, not an emulator)
flutter analyze          # lint (flutter_lints via analysis_options.yaml)
flutter test             # run tests (fakes for TTS/STT/NFC/SQLite live in test/support/)
flutter test test/foo_test.dart --plain-name "name"   # run a single test
```

## Architecture

**GetX** handles state, dependency injection, and (later) routing. The layout is:

- `lib/service/`: `GetxService` singletons that wrap hardware or storage: `TtsService` (flutter_tts, tr-TR), `SttService` (speech_to_text, picks a `tr*` locale), `NfcService` (nfc_manager), `DatabaseService` (sqflite). Each one has an async `init()` that returns `this`. `main.dart` registers them in order with `await Get.putAsync(() => X().init())` before `runApp`. To add a service, follow the same pattern.
- `lib/modules/<feature>/`: one feature per folder. Each holds a `GetxController` (gets services with `Get.find<T>()`) and a `GetView<Controller>` page. Controllers re-expose service `Rx` fields through getters, and pages read them with `Obx`. Controllers are registered in `main.dart` with `Get.lazyPut`. `home` is the real user flow (`HomeController` owns NFC → location → voice → route → speech); `test_page` is a debug-only harness for testing TTS/STT/NFC by hand.
- `lib/routing/`: pure Dart, no Flutter: `destination_matcher.dart` (spoken text → place), `voice_commands.dart` (commands, yes/no), `route_planner.dart` (Dijkstra via `more`), `route_instructions.dart` (Turkish sentences).
- `lib/repository/`: sqflite queries (`NodeRepository`, `SettingsRepository`).
- `lib/debug/field_seed.dart`: debug-only loader for `--dart-define-from-file=tool/field_seed.json` (format documented in `docs/PROJECT_OVERVIEW.md`).

See `docs/PROJECT_OVERVIEW.md` for the user flow, voice commands and design decisions (e.g. why route text is not a TalkBack live region).
- `lib/model/`: plain data classes with `fromMap`/`toMap` for sqflite.

### Navigation graph data model

- `nodes` table → `NavigationNode` (`node_id`, `node_name`, unique `node_nfc_id`, optional `node_note` warning).
- `node_connections` table → `NodeConnections`: a **directed** edge (`start_node_id` → `destination_node_id`) with `distance_meters` (> 0), a `direction`, optional `door_side` (`left`/`right`/`front`, door side when arriving via this edge) and optional `connection_note`.
- `settings` table: key/value user settings (speech rate, step length). The schema is at version 3; each version has an `onUpgrade` step.
- `TurnDirection` enum ([lib/model/node_connections.dart](lib/model/node_connections.dart)) holds each direction's DB string, its Turkish TTS phrase, and a short label. The DB has a `CHECK` constraint that lists the allowed `direction` strings. **If you add or rename a `TurnDirection`, also update the CHECK in `DatabaseService._onCreate`, bump the DB `version`, and add an `onUpgrade` migration.**
- All table and column names live in `DBConstants` ([lib/service/database_service.dart](lib/service/database_service.dart)). Always use those constants and never hard-coded strings. Foreign keys are turned on in `onConfigure`, and deleting a node cascades to its edges.
- Place-name matching is done in Dart, not SQL: SQLite's `LOWER()` does not handle Turkish İ/ı.

### Platform notes

- The NFC tag ID is the hardware UID, formatted as uppercase colon-separated hex (e.g. `04:A1:2B:9C`). It is read only through `NfcTagAndroid`, so iOS returns no ID right now. Polling is limited to `iso14443`.
- Android permissions (`RECORD_AUDIO`, `INTERNET`, `NFC`) are in `android/app/src/main/AndroidManifest.xml`. iOS `Info.plist` has no NFC, speech, or microphone usage descriptions yet.
