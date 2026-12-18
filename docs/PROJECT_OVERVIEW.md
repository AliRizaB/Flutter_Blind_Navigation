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
5. **Follow the instructions one at a time.** The phone reads the summary and
   **only the first instruction**, e.g. *"1. adım: Giriş kapısına sırtınızı
   verin. Yaklaşık 4,5 metre düz ilerleyin. Sonraki nokta: 2 numaralı giriş
   kavşağı. Hazır olunca "tamam" deyin."*, then opens the mic. Saying
   *"tamam"* reads the next instruction and opens the mic again. The
   instruction that reaches a point with a card ends with *"Oradaki kartı
   okutunca devam edeceğim."* and the mic stays closed; the route continues
   when that card is scanned. The last instruction ends with *"Bu son adım."*
   If the mic hears nothing, the phone says *"Sizi duyamadım. Hazır olunca
   mikrofona dokunup "tamam" deyin."* A one-instruction route is read
   without numbering.
   **Short instructions are merged.** An instruction of 5 steps or fewer
   (`shortStepMaxSteps`; about 3,3 m with the default 65 cm step, same
   rounding as the spoken "yaklaşık N adım") is read together with the next
   one, without waiting for "tamam". Short ones chain until a longer one.
   Merging never passes the instruction that reaches a card, and the last
   instruction ends the group. "Tekrar et" repeats the whole group;
   "önceki" goes back to the previous group.
   The screen shows every step. With plan headings (A Blok pilot) the first
   step tells the user how to stand: *"Giriş kapısına sırtınızı verin. Sola
   dönün ve yaklaşık 7 metre ilerleyin."*
   - **Another floor:** if the destination is on another floor, the phone lists
     the elevator and stairs options with walking distance, nearest first, and
     opens the mic: say *"asansör"*, *"merdiven"* (nearest stairs) or *"sağ
     merdiven"* / *"sol merdiven"*, or tap the button.
     - **Elevator (has a card):** at the elevator card it says *"Asansörle
       yukarı çıkın ve 1. kata gelin…"*; the route continues when a card on
       the new floor is scanned.
     - **Stairs (no card, by design):** the route leads to the stairs by
       distance. The last step reads the stairs' own instruction from the data
       (*"Önünüzde 10 basamak var. Çıktıktan sonra sağa dönüp 1 adım
       ilerleyin…"*) and *"Merdiveni bitirip 1. kata gelince "tamam"
       deyin."*; the mic opens. On *"tamam"* the user is taken to be at the
       same stairs on the new floor (an **estimated** location, shown as
       "Tahmini konum") and the route continues from there; the next card
       read confirms the location.
     Saying *"merdiven"* or *"asansör"* later in the same trip switches to the
     other option from wherever the user is.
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
| *Tamam*, *Sonraki*, *Devam et* | Reads the next instruction (talimat); after the last one says there are no more |
| *Talimat*, *Talimatı baştan söyle* | Starts the instructions again from step 1 (with the step count) |
| *Önceki adım* | Reads the previous instruction; *Tekrar et* repeats the current one |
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
    database_service.dart       sqflite schema (v4) and migrations, DBConstants
    haptics.dart                vibration cues (card known / unknown / listening)
  repository/
    node_repository.dart        places and paths queries
    settings_repository.dart    saved speech rate and step length
  routing/
    destination_matcher.dart    spoken text → place (sentence matching, numbers, suffixes)
    voice_commands.dart         command and yes/no parsing
    route_planner.dart          Dijkstra over the directed graph (`more` package)
    route_instructions.dart     route → Turkish sentences (footsteps, door side, warnings)
    guidance.dart               plan headings → left/right turns from the user's stance
    floor_transition.dart       elevator/stairs choice and floor-change instructions
  modules/home/
    home_controller.dart        the whole user flow (state, speech, re-routing)
    home_page.dart              accessible UI
  modules/test_page/            developer page (debug only): raw TTS/STT/NFC tests,
                                card-free route trial, node map (graph_map_page.dart)
  debug/graph_layout.dart       node positions for the map, from headings and distances
  debug/field_seed.dart         loads test places and paths in debug builds (JSON, see docs/field_seed.md)
```

### Data model (SQLite, schema version 5)

**`nodes`**: one row per place (tagged card or untagged waypoint)

| Column | Meaning |
|---|---|
| `node_id` | auto number |
| `node_name` | name that is spoken and matched by voice; a number-only name is read as "… numaralı oda" |
| `node_nfc_id` | card UID exactly as the phone reads it, e.g. `04:95:C2:51:CC:2A:81`; empty for waypoints and not-yet-bound cards |
| `arrival_note` | optional note/warning read when the card is scanned and on arrival |
| `floor`, `door_number` | floor (ground = 0) and door number as text |
| `node_key`, `plan_code` | stable id from the seed file; floor-plan reference (not spoken) |
| `node_kind` | `room`, `entrance`, `elevator`, `stairs`, `waypoint` |
| `facing_heading` | plan direction the user faces in the stance the kind describes ("kapıya sırtınızı verin") |
| `transition_group` | same elevator/stairs on different floors |
| `stairs_guidance` | stairs only: instruction read at the stairs (steps, landing turn); stairs never have a card |

**`node_connections`**: one row per **one-way** path

| Column | Meaning |
|---|---|
| `start_node_id` → `destination_node_id` | from where to where |
| `distance_meters` | length (> 0) |
| `direction` | `forward`, `left`, `right`, `backward`, `up_stairs`, `down_stairs`, `up_elevator`, `down_elevator` |
| `heading` | optional plan direction (0–359); turns are computed from consecutive headings |
| `door_side` | optional: door is `left` / `right` / `front` when arriving this way |
| `connection_note` | optional warning read with this step |

**`settings`**: key/value (`speech_rate`, `step_length_m`)

Migrations (details in `docs/field_seed.md`): v1 → v2 → v3 come from the floor
data branch (floor, door number, nullable UID, keys, kinds, headings). v4 adds
`door_side`, `connection_note` and `settings`, and also upgrades a phone that
ran the earlier voice branch's own v3 (its `node_note` moves to `arrival_note`).
v5 adds `stairs_guidance`.

### Key behaviours and why

- **Sentence matching.** The matcher scores each place by how many of its name
  words appear in the sentence (Turkish suffixes match by shared stem), so extra
  words are ignored. Words shared by several names ("oda") can't pick a place
  on their own. Numbers must match exactly ("Toplantı Odası 2" never picks room 1).
  An article "bir" ("bir daha") is not the number 1. Words with digits (room
  codes like "P104") must match exactly, never by stem, so "P104" does not
  also match "P101".
- **Short names in route text.** Place names in the pilot carry titles and
  people's names ("P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan
  odası"). Route sentences use the short form "P104 (Oğuzhan Arı ve Burak
  Arslan)"; confirmation, location and arrival keep the full name. A user can
  say the code, a person's name or both; an ambiguous answer lists short
  names and asks for the room code or the person's name.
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
flutter test                       # no device needed
flutter run -d <device> --dart-define-from-file=tool/field_seed.json
```

Seed files load places and paths into the phone's database at startup, **in
debug builds only**. They are JSON files with `nodes` and `connections`; the
full format (keys, kinds, headings, `door_side`, `note`), the A Blok pilot and
the Windows command line steps are in [field_seed.md](field_seed.md):

```cmd
dart run toolield_seed_define.dart toolield_seed.json
flutter run --debug -d CIHAZ_ID --dart-define-from-file=buildield_seed.define.json
```

`tool/field_seed.json` holds the three real test cards.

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
