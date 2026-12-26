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
4. **Confirm.** The phone asks *"Toplantı Odası 1 hedefine gidelim mi? Evet
   ya da hayır deyin."* and opens the mic by itself for the answer. A
   destination picked from the list is not confirmed.
5. **Follow the instructions one at a time.** The trip starts like the
   *"Talimat"* command: the summary with the **total distance** (said only
   here, never again mid-trip), a short description of the step screen, the
   instruction count (*"Toplam 2 adım."*) and **only the first instruction**,
   without its number (v12), e.g. *"Giriş kapısına sırtınızı verin. 4,5
   metre (yaklaşık 7 adım) düz ilerleyin. Hazır olunca "tamam" deyin."*,
   then opens the mic. Saying
   *"tamam"* reads the next instruction and opens the mic again. The
   instruction that reaches a point with a card ends with *"Oradaki kartı
   okutun."* and the mic stays closed; the route continues when that card
   is scanned. After the last step, "Sonraki" says *"Başka adım yok."*
   If the mic hears nothing, the phone says *"Sizi duyamadım. Hazır olunca
   mikrofona dokunup "tamam" deyin."* A one-instruction route is read
   without numbering.
   **Short instructions are merged.** An instruction of 5 steps or fewer
   (`shortStepMaxSteps`; about 3,3 m with the default 65 cm step, same
   rounding as the spoken "yaklaşık N adım") is read together with the next
   one when the route is built (v12), forming a single numbered step.
   Short ones chain until a longer one. Merging never passes the instruction
   that reaches a card. "Tekrar et" repeats the current step; "önceki" goes
   back one step. The instruction that reaches an
   elevator or stairs, and the elevator/stairs steps themselves, are **never
   merged**: each is read on its own and waits for "tamam".
   **Step screen (v9).** When a trip starts, a screen covering almost the
   whole display opens: the **right half is "Sonraki adım"** (same as saying
   "tamam"), the **left half is "Önceki adım"**, and a wide **"Kapat"** button
   is at the top. The current instruction is written in the middle. The phone
   describes this screen once when it opens. While it is open the phone
   **does not ask for "tamam" and never opens the mic by itself** after a
   step (so it cannot hear its own voice); the mic opens only when the user
   taps it, and questions (Evet/Hayır, Merdiven/Asansör) still open it. At
   the stairs/elevator it says *"… gelince sonraki adıma geçin."* /
   *"İnince sonraki adıma geçin."* instead of "tamam deyin". With the screen
   closed, the voice flow ("tamam" + automatic mic) works as before. Every button has a TalkBack
   label and hint. Closing it keeps the trip and voice commands running; it
   does not reopen by itself on the next card, and an "Adım ekranı" button
   brings it back. It closes on arrival.
   **Card read mid-trip:** the phone says the location, *"Doğru yoldasınız"*
   (or the re-route message) and the next instruction, without the summary
   or total distance.
   The screen shows every step. With plan headings (A Blok pilot) the first
   step tells the user how to stand: *"Giriş kapısına sırtınızı verin. Sola
   dönün ve 7 metre ilerleyin."*
   - **Another floor:** if the destination is on another floor, the phone
     offers only the **nearest stairs and the nearest elevator**, without
     their names: *"Merdivenle mi, asansörle mi gitmek istersiniz? Merdiven:
     7 metre uzakta. Asansör: …"*. Say *"merdiven"* or *"asansör"*,
     or tap one of the two buttons. Stairs and elevators have no cards, so
     both are always offered; if only one kind exists, the nearest one is
     used without asking. The
     route summary then gives the **whole trip** (both floors): *"Toplam yol
     37,7 metre; arada merdivenle kat değiştireceksiniz. Önce …
     noktasına gidin: 7 metre."*
     - **Elevator (v12, like the stairs):** after the walk to the
       elevator come two steps, *"Asansörü çağırın, binin ve 1. kat
       düğmesine basın."* and *"Asansör 1. katta durup kapı açılınca inin.
       İnince sonraki adıma geçin."*; "Sonraki" then continues from the
       elevator on the new floor (estimated location). Elevators have no
       card (by design).
     - **Stairs (no card, by design):** the route leads to the stairs by
       distance; that step ends with *"Varınca "tamam" deyin."* (nothing
       with the step screen open). After "tamam" the stairs' own instruction is a **separate
       step** (*"Önünüzde 10 basamak var. Çıktıktan sonra sağa dönüp 1 adım
       ilerleyin…"*) ending with *"Merdiveni bitirip 1. kata gelince "tamam"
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
| *Neredeyim?*, *Burası neresi?* | Without a trip: current location and its warning. During a trip: the long *Kayboldum* answer (the Neredeyim buttons do the same) |
| *Adım bul*, *Adımımı ölç* | Step-length test (v11): scan Test-1, walk straight counting steps, scan Test-2, say the count; step length = distance ÷ steps is saved |
| *Test iptal*, *Testi bırak* | Stops a running step-length test at any point (also when asked for the step count) |
| *Kayboldum*, *Yolumu kaybettim* | Last card read (or estimated location), current step, the two nearest carded points with walking distance, and a request to find and scan a card (v10; also a button on the step screen) |
| *Ne kadar kaldı?* | Remaining distance in meters and footsteps |
| *Hangi odalar var?* | Lists all registered places |
| *Daha yavaş konuş* / *Daha hızlı konuş* / *Normal hızda konuş* | Changes speech rate (saved) |
| *Daha yavaş tekrar eder misin?* | Slows down **and** repeats the last announcement |
| *Adımım 65 santim* | Sets step length for the footstep estimate (saved) |
| *Evet* / *Hayır* | Answers the "Doğru mu?" confirmation |

English commands (*where am I*, *next*, *previous*, *repeat*, *how far*,
*I am lost*, *find my step*, *cancel test*, *yes*/*no*) are recognized in
both languages, so switching the language never breaks a command.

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
    home_controller.dart        the whole user flow (state, speech, re-routing, step screen)
    home_page.dart              accessible UI; picks the layout, shows overlays
    home_layout.dart            the three trial layouts (A classic, B big mic, C four buttons)
    home_layouts.dart           step screen, choice popup, status strip, layouts B and C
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

**`settings`**: key/value (`speech_rate`, `step_length_m`, `home_layout`)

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
- **Short names, no titles.** Place names in the pilot carry titles and
  people's names ("P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan
  odası"). Everything the app says uses the short form "P104 (Oğuzhan Arı ve
  Burak Arslan)": route steps, confirmation, location, arrival and the place
  list (v9; before, confirmation/location/arrival read the full name). Names
  without a room code just drop the titles ("Profesör Ali Veli'nin Odası" →
  "Ali Veli'nin Odası"). The data keeps the full name and matching still
  accepts titles. A user can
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

## 4. Accessibility, phase 1 (TalkBack, after v13)

Details, per finding, are in [ACCESSIBILITY_FIX_REPORT.md](../ACCESSIBILITY_FIX_REPORT.md);
the audit is [ACCESSIBILITY_AUDIT.md](../ACCESSIBILITY_AUDIT.md).

- **Reading order:** TalkBack reads the microphone first in every layout;
  the debug button is read last. Classic: mic → route → NFC → title →
  "Listeden hedef seç" → "Konumumu listeden seç". The classic screen is a
  `SingleChildScrollView` (not a `ListView`), so at large text the mic is
  still in the semantics tree.
- **Large text:** big buttons and the step screen's top buttons follow the
  phone's text size (`fitWords` only shrinks a word that would not fit on
  one line); white buttons have a 2 dp border.
- **Names:** "Manuel Konum Seç" is now **"Listeden hedef seç"**; the
  classic screen also has a separate **"Konumumu listeden seç"** card.
  Hints describe what a double tap does (no "Dokunun.").
- **Spoken feedback:** a card whose location cannot be loaded says *"Kart
  okundu ama konum bilgisi okunamadı…"* with the "unknown card" vibration
  (the location stays unverified); list load errors and empty lists are
  spoken; with TalkBack off the app says *"Uygulama hazır…"* once at start
  (not when TalkBack is on, the screen description is off, a card was read
  or the mic is open). "Önce bulunduğunuz yeri seçin" and the list intro are
  one utterance, so one no longer cuts the other off.
- **Language (L3):** the UI language (`MaterialApp.locale`) is the app
  language, tr-TR or en-US, not the phone's. Android passes it to TalkBack,
  so Turkish labels are read with a Turkish voice even on an English phone
  (before, the app reported en-US and TalkBack used an English accent).
  TTS checks that the phone has a voice in the app language and otherwise
  says so (*"Bu telefonda Türkçe konuşma sesi yüklü değil…"*); STT uses
  tr_TR / en_US. The debug menu shows both under "Uygulama dili".
- **Tests:** `test/accessibility/accessibility_test.dart` (3 layouts × text
  1.0/1.3/2.0 × home, confirm, stairs choice and step screen; tap targets,
  labels, contrast, reading order, font sizes with Roboto, lists, error
  feedback, TalkBack on/off).
- **Still open (phase 2, needs a real phone):** the app's own TTS and
  TalkBack talking at the same time (H1) and moving TalkBack focus when a
  panel opens (M5).

---

## 5. New map (batı/doğu), after v12

- **New A Blok map** ([docs/pilot_a_blok.md](pilot_a_blok.md)): 64 points
  (34 ground floor, 30 first floor), 72 two-way connections. The drawing
  says west/east (batı/doğu) instead of right/left, so the keys were renamed
  (`Z_SAG_GIRIS` → `Z_BATI_GIRIS`, ...). **Phones with v12 data must clear
  the app data** (`adb shell pm clear ...`); the loader stops with a clear
  error otherwise.
- **28 carded places:** both entrances, the 21 ground-floor rooms (P105 is
  an electrical room and only a waypoint) and 5 first-floor rooms (P202,
  P209, P213, P220, P222). Their UIDs are in `tool/pilot_uids.json`.
- **Elevators have no cards either** (like the stairs). Both are always
  offered for a floor change; the tools and the loader refuse an elevator
  UID. Reaching the elevator: *"Burada kart yok; asansörün önüne
  geldiniz."*
- **Straight walks are not split at carded doors.** Every door now has a
  card; a walk past P101–P103 to P104 is one step ("13,8 metre"), not one
  step per door.
- **Search:** "merdiven" no longer matches "Kazım Mert" (stairs/elevator
  words only match stairs/elevator names). "Koç", "Turan" and "Burçin" ask
  which room.

## 6. Prototype v12 updates

Changes from the field test feedback.

- **Shorter speech.**
  - Step numbers are not spoken ("1. adım: …" is gone); the number stays
    on screen ("2. adım / 5").
  - "Bu son adım" is dropped; the end of the route is *"Başka adım yok."*
  - The card hint is *"Oradaki kartı okutun."*
  - The step-screen intro is shorter.
  - The confirmation is *"P104 (…) gidelim mi? Evet ya da hayır deyin."*
  - The choice prompt ends with *"Seçmek için "merdiven" ya da "asansör"
    deyin."*
  - Untagged waypoints are no longer named ("Sonraki nokta: P101 köşesi"
    is dropped); a next point is named only when it is a real place.
  - The "Tekrar et" hint stays on screen but is not spoken.
  - "Tüm yolu söyle" reads the steps without numbers.
- **Short steps are merged when the route is built**, not while reading.
  An instruction of 5 footsteps or fewer joins the next one into **one
  numbered step**, so the screen count matches what is spoken ("Toplam 2
  adım"). Plan-guided steps are numbered on screen; plain routes keep their
  "İlk önce / Son olarak" wording without numbers.
- **The elevator works like the stairs.** The route leads to the elevator,
  then gives two separate steps:
  1. *"Asansörü çağırın, binin ve 1. kat düğmesine basın."*
  2. *"Asansör 1. katta durup kapı açılınca inin. İnince sonraki adıma
     geçin."*

  Pressing **Sonraki adım** (or "tamam") after getting out moves the user
  to the elevator on the new floor as an **estimated** location (*"Asansörle
  1. kata geldiniz."*), and the route continues; the next card confirms it.
  The step that reaches the elevator and both elevator steps are **never
  merged** with short steps. Scanning the elevator card is optional: it
  confirms the location and starts again from the "call the elevator" step.
  A card on the new floor still re-routes from there.
- **After choosing stairs or elevator, the steps start right away.** The
  question already said the distances, so the trip intro (destination, total
  distance) is not repeated; the phone says the step-screen intro, the step
  count and step 1. If only one kind is usable (no question), the intro is
  still said.
- **"Tekrar et" during a trip repeats only the current step**, not the whole
  first announcement.
- **Destination matching.**
  - Elevators and stairs are candidates only when the sentence says
    "asansör"/"merdiven" (or "elevator"/"stairs"): *"sağ girişe"* no
    longer offers "Zemin kat sağ giriş merdiveni" or the elevator.
  - On a tie, the place whose name was said in full wins ("sağ girişe" →
    "Sağ giriş", 2 of 2 words).
- **Pick the location from a list.** The destination list starts with
  **"Konumumu listeden seç"**. It lists places with a bound card. The chosen
  place becomes an **estimated** location (*"Konumunuz: … İlk okuttuğunuz
  kart konumu doğrular."*), and a running trip re-routes from it. If a
  destination is picked from the list before any card is read, the location
  list opens next (*"Önce bulunduğunuz yeri seçin."*).
- **Screen description is a debug option** (**Ekran tanıtımı**, saved as
  the `screen_description` setting):
  - **Normal** (default): the full step-screen intro on the first trip,
    then *"Adım ekranı açıldı."*; the lists explain how to pick.
  - **Kısa**: always one sentence: *"Adım ekranı açıldı."*, *"Hedef
    listesi, N yer."*, *"Konum listesi, N kartlı yer."*
  - **Tanıtma**: no description; a trip starts with the step count and
    step 1, and the lists open silently.
- Waiting for the new map: room-name and map fixes (feedback 5 and 7) come
  with the new map and its UIDs. TalkBack reading (feedback 9) needs a phone
  test.

## 7. Prototype v11 updates

- **Trip intro no longer repeats step 1.** A floor-change trip starts with
  *"P214 1. katta. Toplam yol 37,7 metre (yaklaşık 58 adım); arada
  merdivenle kat değiştireceksiniz."*, then the step-screen intro, the
  instruction count and step 1. The distance to the stairs/elevator is said
  only in step 1. The screen summary line is unchanged.
- **No "yaklaşık" before meters** anywhere ("7 metre (yaklaşık 11 adım)");
  it stays only before the footstep count.
- **Step-screen intro is full only on the first trip** after the app opens;
  later trips say *"Adım ekranı açıldı."*.
- **TalkBack no longer announces the screen name** when the step screen
  opens (it overlapped with the app's own speech).
- **New step-screen layout** (five large buttons in fixed places):
  top row **Kapat** | **Neredeyim** (combines "Kayboldum": last card, current
  step, nearest cards); middle **Konuş** (mic opens only when tapped) with a
  small step-text line for a sighted helper; bottom **Önceki adım** |
  **Sonraki adım**. TalkBack order: Sonraki, Önceki, Konuş, Neredeyim,
  Kapat, text.
- **"Kayboldum" wording:** *"… Durun ve en yakın NFC kartını bulup okutun;
  kartlar kapıların yanındaki duvarlarda…"*.
- **"Adım bul" (step-length test).** Two test cards, **Test-1** and
  **Test-2**, a known distance apart (default **10 m**; 2/5/10/15 m in the
  debug menu). The user says "adım bul" (or just scans Test-1), walks
  straight counting steps, scans Test-2 and answers *"Kaç adım attınız?"*
  (e.g. "on beş"). 10 m ÷ 15 = 67 cm is saved as the step length. Results
  outside 30–120 cm are not saved; an unclear answer is asked once more.
  The test cards are **not graph nodes** (they would otherwise become
  destinations and appear in the place list): their UIDs (placeholders
  `TEST-1`/`TEST-2`) and the distance are settings. Until real cards
  exist, the debug menu section "Adım bul (deneme kartları)" simulates the
  reads; "Son kartı Test-1/Test-2 yap" binds the last scanned real card.
  Why 10 m: at 2 m (≈3 steps) one miscounted step changes the result by
  ~30 %; at 10 m (≈15 steps) by ~7 %. *"Test iptal"* stops the test at any
  point.
- **"Neredeyim" is the same everywhere.** During a trip the voice command,
  the layout C button and the step-screen button all give the long answer
  (last card, current step, nearest cards, find-a-card request); without a
  trip they give the short location answer.
- **Languages: Turkish and English.** Every spoken and on-screen text lives
  in `lib/l10n/`: `app_strings.dart` (the list of texts), `strings_tr.dart`
  (Turkish), `strings_en.dart` (English). Code reads them through `l10n`
  (`l10n.arrived(name)`). The app follows the phone language (Turkish if
  the phone is Turkish, otherwise English); the debug menu's **Uygulama
  dili** fixes it to Turkish or English (saved as the `app_language`
  setting). TTS and STT switch language with it. Place names, stairs
  guidance and the debug menu stay as they are (Turkish data).
- **Shared code:** one `MicButton` for layouts B/C and the step screen, one
  graph loader (`_graph()`), one mic-stop helper (`_stopListening`).

## 8. Prototype v10 updates

- **Screen stays on during a trip** (`ScreenAwake`, `wakelock_plus`): on
  Android NFC cards are read only while the screen is on. Released on
  arrival, cancel or any non-navigating result. `wakelock_plus` also
  supports iOS.
- **Vibration per step button:** "Sonraki adım" one short buzz, "Önceki
  adım" two short buzzes, reaching the last step three strong buzzes,
  "Kayboldum" two strong buzzes (`HapticCue`, Flutter `HapticFeedback`,
  works on Android and iOS; Android follows the system touch-vibration
  setting).
- **"Kayboldum" button** in the top-right of the step screen (top-left is
  "Kapat"), so the user never needs the mic while navigating. It says the
  last card read (or the estimated location), the current step, the two
  nearest carded points on the same floor with walking distance from there,
  and asks the user to stop and find a card. The route is kept; the next
  card read re-routes as usual. Also a voice command outside the step screen.
- **Manual destination is clearer:** in layout C (and B) the button is now
  **"Listeden hedef seç"**. With TalkBack off the list speaks: on open
  *"Hedef seçme listesi açıldı, N yer var. Bir yere dokununca adı okunur;
  seçmek için aynı yere yeniden dokunun…"*; the first tap on a place reads
  its name and floor, a second tap on the same place selects it. With
  TalkBack on, TalkBack reads the item and a double tap selects directly.
  The classic layout kept the "Manuel Konum Seç" card name from the
  requirements document until the accessibility work (section 4), which
  renamed it "Listeden hedef seç".
- **iOS compatibility:** new code only uses packages that support iOS.
  Still open: NFC UID on iOS and the Info.plist usage texts (section 11).

## 9. Prototype v9 updates

- **Step screen:** large "Önceki adım" (left half) / "Sonraki adım" (right
  half) buttons and a "Kapat" button on top; opens at trip start and is
  described by voice. "Sonraki adım" = "tamam".
- **No titles** in any spoken name.
- **Floor change:** only the nearest stairs and nearest elevator are offered;
  "merdiven" / "asansör" is enough. One usable kind → chosen automatically.
- **Total distance once:** the whole trip (both floors) at the start; never
  repeated after a card read or a floor change ("Ne kadar kaldı?" still
  answers on request).
- **Trip starts like "Talimat":** "Toplam N adım" + step 1.
- **Stairs/elevator steps stand alone:** never merged with a short step; the
  stairs instruction is its own step with its own "tamam".
- **Three trial home layouts** (debug menu → "Ana ekran düzeni", saved):
  A classic scrolling screen; B single page with a big mic and a fixed bottom
  area for choices (Evet/Hayır, Merdiven/Asansör); C single page with four big
  buttons (Konuş, Tekrar et, Neredeyim, Listeden hedef seç / Adım ekranı) and
  choices in a full-screen popup with "Vazgeç". B and C hide technical
  details (card UID, scan state) and only warn when NFC is off.

## 10. Earlier updates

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

## 11. Known limitations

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

## 12. Suggested next steps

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
