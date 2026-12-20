# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project

Indoor navigation app for blind/visually impaired users (TÜBİTAK project). NFC tags are placed at locations in a building. Each tag is a node in a graph. The app reads a tag to find where the user is, computes a route, and speaks turn-by-turn directions. Users give input by voice (STT). The main language is **Turkish**; English is the second language. Log messages, comments and the debug menu stay Turkish. Give interactive widgets `Semantics` labels so screen readers (TalkBack/VoiceOver) can announce them.

**Localization:** every user-facing spoken or on-screen text lives in `lib/l10n/`: `app_strings.dart` (abstract `AppStrings`, the list of texts), `strings_tr.dart` (`TrStrings`) and `strings_en.dart` (`EnStrings`). Code reads the current language through the global `l10n` getter (`l10n.onRoute`, `l10n.arrived(name)`); never write a user-facing literal in code. To add a text, add it to `AppStrings` and to **both** language files. `L10n.use(AppLanguage)` switches the language (`L10n.changes` rebuilds `MainApp`); the setting is `SettingKeys.language` (`LanguageSetting` system/tr/en, system = Turkish if the phone is Turkish, otherwise English), chosen in the debug menu. `TtsService.setLanguage`/`SttService.setLanguage` follow it. Tests run in Turkish (default); a test that switches language must `L10n.use(AppLanguage.tr)` in `tearDown`. Voice commands (`voice_commands.dart`) accept Turkish and English words in every language. Spoken distances: no "yaklaşık" before meters, only before footsteps.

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
- `lib/debug/field_seed.dart`: debug-only loader for `--dart-define-from-file=tool/field_seed.json` (format documented in `docs/field_seed.md`).

See `docs/PROJECT_OVERVIEW.md` for the user flow, voice commands and design decisions (e.g. why route text is not a TalkBack live region).
- `lib/model/`: plain data classes with `fromMap`/`toMap` for sqflite.

### Navigation graph data model

- `nodes` table → `NavigationNode` (`node_id`, `node_name`, unique nullable `node_nfc_id` (null = tag not bound yet, untagged waypoint, or stairs), nullable `arrival_note` (read on arrival and when the tag is scanned), `floor` (ground floor = 0), `door_number` (TEXT), unique `node_key` (stable location id from the seed file), `plan_code`, `node_kind`, `facing_heading`, `transition_group`, `stairs_guidance` (stairs only: step/landing instruction read at the stairs)).
- `NodeKind` enum ([lib/model/navigation_node.dart](lib/model/navigation_node.dart)) has a DB `CHECK` list like `TurnDirection`. **If you add or rename a `NodeKind`, also update the CHECK in `DatabaseService._nodesTableSql`, bump the version, and add an `onUpgrade` migration.** `waypoint` nodes cannot have an NFC id (table CHECK) and are never voice destinations.
- `node_connections` table → `NodeConnections`: a **directed** edge (`start_node_id` → `destination_node_id`) with `distance_meters` (> 0), a `direction`, an optional plan `heading` (0–359), optional `door_side` (`left`/`right`/`front`, door side when arriving via this edge) and optional `connection_note`. With headings, left/right turns are computed from consecutive headings ([lib/routing/guidance.dart](lib/routing/guidance.dart)) and `direction` is stored as `forward`.
- `settings` table: key/value user settings (speech rate, step length), read through `SettingsRepository`.
- Schema version is `DatabaseService.schemaVersion` (5; v5 added `stairs_guidance`). v4 merged the two v3 schemas of the `huseyin/issue-11-ground-floor-seed` and `feature/sesli-navigasyon-guncellemeleri` branches; `_upgradeToV4` also upgrades the voice branch's v3 (`node_note` → `arrival_note`). `openOptions()` holds version/onConfigure/onCreate/onUpgrade/onOpen and is reused by tests with `sqflite_common_ffi` (real SQLite). Foreign keys are turned on in `onOpen` (off during migrations, because v3 rebuilds `nodes`). A new column needs `_onCreate`, an `onUpgrade` step, and a migration test in `test/service/database_migration_test.dart`.
- Debug-only field data loader: [lib/debug/field_seed.dart](lib/debug/field_seed.dart); usage in [docs/field_seed.md](docs/field_seed.md). The seed reaches the app as a gzip + Base64 `FIELD_SEED_JSON_GZ` dart-define ([lib/debug/field_seed_payload.dart](lib/debug/field_seed_payload.dart), pure Dart, shared with `tool/`), because plain JSON overflowed the Windows Gradle command line; plain `FIELD_SEED_JSON` is still read. A Blok pilot graph and NFC pairing: [docs/pilot_a_blok.md](docs/pilot_a_blok.md) (real UIDs live in `tool/pilot_uids.json`, committed so the team shares the same bindings).
- Floor changes use `transition_group` (same elevator/stairs on different floors), not graph edges ([lib/routing/floor_transition.dart](lib/routing/floor_transition.dart)). Only the nearest stairs and the nearest elevator are offered (`nearestPerKind`), without names; the user says "merdiven" or "asansör" or taps a button (one usable kind → picked without asking). The whole-trip distance (`TransitionOption.tripMeters`) is said only at trip start; mid-trip recomputes (`continuing`) never repeat totals. **Elevators have cards:** route to the elevator tag, give the floor-change instruction, continue only after a real tag read on the target floor. **Stairs never have cards** (`NavigationNode.isCardless`; parser, loader and `tool/pilot_uid.dart` reject a stairs UID): the stairs instruction (`stairs_guidance`) is a separate step after the step that reaches the stairs; steps reaching an elevator/stairs and the stairs step are `standalone` (never merged by the short-step rule) and wait for "tamam"; on "tamam" the location becomes the same stairs on the other floor with `LocationStatus.estimated`, and the route continues from there until the next real tag read.
- Every spoken name uses `shortPlaceName` ([lib/routing/destination_matcher.dart](lib/routing/destination_matcher.dart)): room code plus people's names without titles, e.g. "P104 (Oğuzhan Arı ve Burak Arslan)"; names without a room code go through `withoutTitles`. Matching still accepts titles.
- Home UI: trips start step by step ("Toplam N adım" + step 1) and open `StepPanel` (five fixed buttons: top Kapat | Neredeyim (calls `lost()`), middle Konuş (mic only on tap), bottom Önceki | Sonraki; full intro only on the first trip per app run, [lib/modules/home/home_layouts.dart](lib/modules/home/home_layouts.dart)); "Sonraki adım" = "tamam". While the panel is open (`_stepsByButton`), steps never auto-open the mic and no "tamam deyin" hint is spoken (`stepSpeech(panel: true)`); only questions (confirm, stairs/elevator choice) auto-listen. Three trial layouts (`HomeLayout` in [lib/modules/home/home_layout.dart](lib/modules/home/home_layout.dart): classic, bigMic, quadrants) are chosen in the debug menu and saved as the `home_layout` setting. Words with digits (room codes) match exactly, never by stem.
- "Adım bul" step-length test ([lib/routing/step_calibration.dart](lib/routing/step_calibration.dart), `HomeController.calibration`): two test cards (Test-1/Test-2) a known distance apart; their UIDs and distance are **settings, not graph nodes**, so they never become destinations or locations. Spoken distances have no "yaklaşık" before meters (only before footsteps). "Test iptal" stops the test in any state.
- Debug menu (`test_page`): "Kartsız rota denemesi" sets location/destination without a card (`HomeController.debugSetLocation`, `selectDestination`), and `GraphMapPage` draws the graph per floor ([lib/debug/graph_layout.dart](lib/debug/graph_layout.dart) computes positions from headings and distances; colors from `cardStateOf` in [lib/debug/graph_listing.dart](lib/debug/graph_listing.dart): green bound, yellow waiting, red never gets a card).
- `TurnDirection` enum ([lib/model/node_connections.dart](lib/model/node_connections.dart)) holds each direction's DB string, its Turkish TTS phrase, and a short label. The DB has a `CHECK` constraint that lists the allowed `direction` strings. **If you add or rename a `TurnDirection`, also update the CHECK in `DatabaseService._onCreate`, bump the DB `version`, and add an `onUpgrade` migration.**
- All table and column names live in `DBConstants` ([lib/service/database_service.dart](lib/service/database_service.dart)). Always use those constants and never hard-coded strings. Deleting a node cascades to its edges.
- Queries live in `NodeRepository` ([lib/repository/node_repository.dart](lib/repository/node_repository.dart)); routes use `RoutePlanner` (Dijkstra from the `more` package).
- Place-name matching is done in Dart, not SQL: SQLite's `LOWER()` does not handle Turkish İ/ı.
- Route speech: the screen shows every step; TTS reads the summary and the steps up to the next **tagged** point (waypoints have no tag), then "Oradaki kartı okutunca devam edeceğim." if more remain.

### Platform notes

- **The app must become iOS-compatible later.** Only add packages that support iOS as well as Android (e.g. `wakelock_plus` for `ScreenAwake`, Flutter `HapticFeedback` for `Haptics`); keep Android-only calls behind a platform check.
- Device helpers with a swappable static function for tests: `Haptics.play` ([lib/service/haptics.dart](lib/service/haptics.dart)), `ScreenAwake.set` ([lib/service/screen_awake.dart](lib/service/screen_awake.dart), screen kept on while a trip is active).

- The NFC tag ID is the hardware UID, formatted as uppercase colon-separated hex (e.g. `04:A1:2B:9C`). It is read only through `NfcTagAndroid`, so iOS returns no ID right now. Polling is limited to `iso14443`.
- Android permissions (`RECORD_AUDIO`, `INTERNET`, `NFC`) are in `android/app/src/main/AndroidManifest.xml`. iOS `Info.plist` has no NFC, speech, or microphone usage descriptions yet.
