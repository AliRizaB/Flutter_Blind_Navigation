# Dijital Kampüs Asistanı: Project Overview

Indoor navigation for blind and visually impaired users (TÜBİTAK project).
NFC cards placed around a building mark known points. The user scans a card to
say "I am here", speaks a destination in Turkish, and the phone gives spoken,
step-by-step directions. Every user-facing string is Turkish.

This document covers how the app works today, what changed in the latest round
of work, and what we suggest doing next.

---

## 1. How a user uses it

1. **Open the app.** NFC scanning starts by itself. If NFC is off, the phone
   says *"Telefonunuzun NFC özelliği kapalı. Konum bulmak için Ayarlar'dan
   NFC'yi açın."* If the phone has no NFC, it says *"Bu telefonda NFC yok.
   Konum kartları okunamaz."* When the user turns NFC on in Settings and comes
   back, the app says *"NFC açıldı…"* and starts scanning.
2. **Scan the nearest card.** The phone vibrates once and says *"Konumunuz:
   Toplantı Odası 1."* plus the place's warning, if it has one. An unregistered
   card gives two short vibrations and *"Bu etiket kayıtlı değil…"*. A card held
   on the phone is announced only once (repeat reads within 2 s are ignored).
3. **Ask for a destination.** Tap the big mic button. Without TalkBack you can
   also double-tap anywhere on the screen. The phone says *"Dinliyorum."*,
   vibrates, and listens. Natural sentences work: *"Ali Veli'nin odasına gitmek
   istiyorum"*, *"Toplantı odasına nasıl giderim?"*, *"yüz üç"*.
4. **Confirm if needed.** If only part of a name was recognized, the phone asks
   *"Hedef: Toplantı Odası 1. Doğru mu? Evet veya hayır deyin."* and opens the
   mic by itself for the answer. If the full name was said, it doesn't ask.
5. **Walk one step at a time.** The phone reads the summary and **only the next
   step**, for example *"İlk önce 5 metre (yaklaşık 8 adım) düz ilerleyin.
   Sonraki nokta: Toplantı Odası 1. Oradaki kartı okutunca devam edeceğim."*
   The screen shows every step.
6. **Scan cards along the way.**
   - On the route: *"Doğru yoldasınız"* + the next step.
   - Off the route: *"Rotadan çıktınız. Yeni rota hesaplandı"* + a new route
     to the same destination.
   - At the destination: *"Hedefe ulaştınız: 103 numaralı oda, sağınızdaki
     kapı."*

### Voice commands

| Say (examples) | What happens |
|---|---|
| *Tekrar et*, *Anlamadım, bir daha tekrar eder misin?* | Repeats the last announcement |
| *Tüm yolu söyle* | Reads every step of the current route |
| *Neredeyim?*, *Burası neresi?* | Current location, its warning, destination and next step |
| *Ne kadar kaldı?* | Remaining distance in meters and footsteps |
| *Hangi odalar var?* | Lists all registered places |
| *Daha yavaş konuş* / *Daha hızlı konuş* / *Normal hızda konuş* | Changes speech rate (saved) |
| *Daha yavaş tekrar eder misin?* | Slows down **and** repeats the last announcement |
| *Adımım 65 santim* | Sets step length for the footstep estimate (saved) |
| *Evet* / *Hayır* | Answers the "Doğru mu?" confirmation |

A sentence containing "tekrar" that also clearly names a place (*"toplantı
odasına tekrar gitmek istiyorum"*) is treated as a destination.

---

## 2. How it works inside

### Structure

```
lib/
  main.dart                     registers services (Get.putAsync) and runs the app
  service/                      hardware and storage wrappers (GetxService)
    tts_service.dart            flutter_tts, tr-TR, speech rate
    stt_service.dart            speech_to_text, Turkish locale, final-result fallback
    nfc_service.dart            nfc_manager, UID formatting, on/off/missing state, 2 s repeat filter
    database_service.dart       sqflite schema (v3) and migrations, DBConstants
    haptics.dart                vibration cues (card known / unknown / listening)
  repository/
    node_repository.dart        places and paths queries
    settings_repository.dart    saved speech rate and step length
  routing/
    destination_matcher.dart    spoken text → place (sentence matching, numbers, suffixes)
    voice_commands.dart         command and yes/no parsing
    route_planner.dart          Dijkstra over the directed graph (`more` package)
    route_instructions.dart     route → Turkish sentences (footsteps, door side, warnings)
  modules/home/
    home_controller.dart        the whole user flow (state, speech, re-routing)
    home_page.dart              accessible UI
  modules/test_page/            developer page for raw TTS/STT/NFC tests (debug only)
  debug/field_seed.dart         loads test places and paths in debug builds
```

### Data model (SQLite, schema version 3)

**`nodes`**: one row per NFC card / place

| Column | Meaning |
|---|---|
| `node_id` | auto number |
| `node_name` | name that is spoken and matched by voice; a number-only name is read as "… numaralı oda" |
| `node_nfc_id` | card UID exactly as the phone reads it, e.g. `04:95:C2:51:CC:2A:81` |
| `node_note` | optional warning read at this place (v3) |

**`node_connections`**: one row per **one-way** path

| Column | Meaning |
|---|---|
| `start_node_id` → `destination_node_id` | from where to where |
| `distance_meters` | length (> 0) |
| `direction` | `forward`, `left`, `right`, `backward`, `up_stairs`, `down_stairs`, `up_elevator`, `down_elevator` |
| `door_side` | optional: door is `left` / `right` / `front` when arriving this way (v2) |
| `connection_note` | optional warning read with this step (v3) |

**`settings`**: key/value (`speech_rate`, `step_length_m`) (v3)

Migrations: v1 → v2 adds `door_side`. v2 → v3 adds both note columns and the
`settings` table. Both have been run on the test phone.

### Key behaviours and why

- **Sentence matching.** The matcher scores each place by how many of its name
  words appear in the sentence (Turkish suffixes match by shared stem), so extra
  words are ignored. Words shared by several names ("oda") can't pick a place
  on their own. Numbers must match exactly ("Toplantı Odası 2" never picks room 1).
  An article "bir" ("bir daha") is not the number 1.
- **Final-result fallback.** On the test phone, Google often sends an empty or
  truncated final result (`""`, `" lütfen"`). The app then uses the last
  in-progress text, which is what the user saw on screen.
- **TalkBack.** Changing text is not a "live region", because the app already
  speaks it and two voices would overlap. The mic's TalkBack label never
  changes while listening, since TalkBack re-reads a focused item whose label
  changes and the mic would hear it. With TalkBack on, the mic opens about
  0.8 s after "Dinliyorum". TalkBack reads in this order: mic → route → NFC →
  title.
- **Door side is stored per path, not per room.** The same door is on the
  right from one end of a corridor and on the left from the other.

### Debug logs (debug builds only)

| Prefix | Meaning |
|---|---|
| `[NFC] Etiket UID: … → name` / `Kayıtlı olmayan etiket…` | every card read, with the exact UID to copy into the seed |
| `[STT] Duyulan: "…"` / `Nihai eksik geldi …` | exact text sent to matching; fallback used |
| `[SAHA] …` | what the seed loader inserted or updated |

---

## 3. Running and testing

```bash
flutter pub get
flutter test                       # 269 tests, no device needed
flutter run -d <device> --dart-define-from-file=tool/field_seed.json
```

`tool/field_seed.json` (git-ignored) loads places and paths into the phone's
database at startup, **in debug builds only**. Format:

```json
{
  "FIELD_SEED_NODES": "04:95:… = Profesör Ali Veli'nin Odası | 04:AB:… = Toplantı Odası 1 # Dikkat: kapı ağır | E4:BC:A8:D2 = 103",
  "FIELD_SEED_EDGES": "1>2 5 forward door:left | 2>1 5 backward door:right | 2>3 3 right door:right # Dikkat: eşik var | 3>2 3 backward door:left"
}
```

- Places are numbered 1, 2, 3… in list order.
- A path is `from>to meters direction [door:side] [# warning]`.
- Paths are one-way: write the return path too.
- Running it again is safe. It updates names, notes and distances, and never
  deletes anything.
- `tool/field_seed.example.json` is the template.

The tests use fakes for TTS, STT, NFC and SQLite (`test/support/fakes.dart`).
`test/support/real_cards.dart` mirrors the three real test cards and must
stay identical to `tool/field_seed.json` (a test checks this).

---

## 4. Latest updates (this round)

**Build and device**
- Fixed the Android build (removed the `kotlinOptions` block that Kotlin 2.4 rejects).

**NFC**
- Three real cards mapped, including a 4-byte UID. Paths work in both directions.
- Scanning starts automatically and restarts when the app returns to the
  foreground. NFC off / missing / turned on is spoken. A card held on the
  phone is no longer announced twice.
- Vibration on card read: one buzz for a known card, two for an unknown one.

**Voice**
- Sentence-level destination matching.
- Turkish number words with suffixes ("ikiye", "yüz üçe").
- Fallback for empty or truncated speech results.
- Natural "repeat" requests.
- Confirmation for partial matches, with the mic opening automatically for the answer.
- New voice commands (see the table above). Speech rate and step length are saved.
- Listening cue: "Dinliyorum" + vibration, and the mic opens only after the cue finishes.

**Directions**
- "İlk önce / Sonra / Son olarak" wording.
- Distances also in approximate footsteps.
- Spoken one step at a time, with the full route on screen and via "Tüm yolu söyle".
- Location announced on every card read.
- Re-routing when a card is off the route ("Rotadan çıktınız").
- Arrival announced with the door side.
- Warning notes per place and per path. The fields exist now; the texts will
  be filled during real mapping.

**Screen and TalkBack**
- Buttons no longer move: the route card is at the bottom and the heard-text
  area has a fixed height.
- TalkBack order and labels fixed, overlapping speech reduced, and
  double-tap anywhere to talk.

---

## 5. Known limitations

- **Turns ignore which way the user faces.** Each path has one fixed
  instruction, so a C → B → A route says "geri dönün" twice. See the compass
  proposal below.
- **The seed only works in debug builds.** A release build has no way to
  receive the building map yet.
- **Vibration depends on Android's "touch vibration" setting.**
- **iOS:** the NFC UID is read only on Android, and Info.plist has no NFC,
  speech or microphone usage texts.
- **The app speaks with its own voice even when TalkBack is on.** This needs
  feedback from real TalkBack users.

---

## 6. Suggested next steps

In priority order:

1. **Map the real building.** Place cards, measure distances, and record door
   sides and warnings (the fields are ready).
2. **Load the building map in release builds**: a JSON asset shipped with the
   app, or an admin import screen. This is required before real users.
3. **TalkBack session with a real blind user.** Check speech overlap, the
   reading order, and whether the confirmation question is welcome or tiring.
4. **Compass "yönü bul" prototype** on one corridor (see the separate Turkish
   pros/cons page). The test phone has a magnetometer but no gyroscope.
5. **Offline Turkish speech recognition** (`onDevice`), if the phone supports
   it: faster, works without internet, and may reduce empty results.
6. **A button to open NFC settings directly** (a small plugin or a few lines of
   Android code).
7. **Volume key to start listening.** Deferred on purpose: taking over a volume
   key also blocks volume changes, and conflicts with TalkBack's
   hold-both-volume-keys shortcut. Revisit after the TalkBack session.
8. **Build hygiene.**
   - Update `flutter_tts`, `nfc_manager` and `speech_to_text` once they support
     Flutter's built-in Kotlin (future Flutter versions will refuse the old setup).
   - Migrate off the deprecated `material.dart` import.
   - Build per-ABI APKs (about 3× smaller each) and drop the test page from release builds.
9. **iOS support.** Read the tag UID on iOS and add the Info.plist usage texts.
