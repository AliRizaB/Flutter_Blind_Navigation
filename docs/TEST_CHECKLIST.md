# Phone test checklist

A manual test of the merged app on a real Android phone (NFC, microphone and
speaker). Tick each box when the phone says what the **Expected** column says.
The expected sentences were produced by the app itself (debug build,
2026-12-17); small differences in punctuation are fine.

Cards used:

| Card | Part 1 (`tool/field_seed.json`) | Part 2 (`tool/field_seed_kat_testi.json`) |
|---|---|---|
| A (`04:95:…`) | Profesör Ali Veli'nin Odası | Giriş (entrance) |
| B (`04:AB:…`) | Toplantı Odası 1 | Zemin kat asansör |
| C (`E4:BC:…`) | 103 | Zemin kat merdiven |

Part 1 graph: A → 5 m forward → B → 3 m right → C (door on the right).
Part 2 graph: A → 4 m left → elevator (B); A → 6 m right → stairs (C);
"Konferans Salonu" is on floor 1 and has no card.

> Both seed files are in the repo and contain the real card UIDs.

> **Prototype v9 changes the wording of sections 3–6.** Trips now start with
> the step screen and step-by-step speech ("Toplam N adım." + step 1), names
> are read without titles ("Ali Veli'nin Odası", not "Profesör Ali Veli'nin
> Odası"), the floor-change question only asks *"Merdivenle mi, asansörle
> mi…"*, and a card read mid-trip no longer repeats the total distance.
> Check the behaviour in sections 3–6; for the exact v9 sentences use
> section 8.

---

## 0. Setup

```cmd
cd /d <project folder>
flutter devices
dart run tool\field_seed_define.dart tool\field_seed.json
flutter run --debug -d <PHONE_ID> --dart-define-from-file=build\field_seed.define.json
```

- [ ] The console shows `[SAHA] Noktalar: 3 …` (or `0 eklendi … 3 aynı` on a
      second run). No `[SAHA] HATA` line.
- [ ] Allow the microphone permission when asked.

---

## 1. Start-up and NFC

| # | Do | Expected | ✓ |
|---|---|---|---|
| 1.1 | Open the app with NFC **on** | Nothing is said; NFC card shows "NFC taraması açık: etiket bekleniyor" | ☐ |
| 1.2 | Close the app, turn NFC **off**, open the app | *"Telefonunuzun NFC özelliği kapalı. Konum bulmak için Ayarlar'dan NFC'yi açın."* | ☐ |
| 1.3 | Go to Settings, turn NFC **on**, come back | *"NFC açıldı. Konum kartlarını okutabilirsiniz."* and scanning starts | ☐ |
| 1.4 | With the app open, turn NFC off and on from the quick settings panel | Within ~2 s the NFC card on screen follows the change | ☐ |

## 2. Location and repeat filter (Part 1 data)

| # | Do / Say | Expected | ✓ |
|---|---|---|---|
| 2.1 | Say *"Neredeyim"* before scanning anything | *"Konumunuz henüz bilinmiyor. En yakın NFC kartını okutun."* | ☐ |
| 2.2 | Say *"103"* before scanning anything | *"Önce bulunduğunuz yerdeki NFC etiketini okutun. Başlangıç konumu olmadan rota hesaplanamaz."* | ☐ |
| 2.3 | Scan card **A** | One vibration, *"Konumunuz: Profesör Ali Veli'nin Odası."* | ☐ |
| 2.4 | Keep card A on the phone for ~5 s | Said **only once** | ☐ |
| 2.5 | Scan an unregistered card (any other NFC card) | Two short vibrations, *"Bu etiket kayıtlı değil. Lütfen başka bir etiket okutun."* Then scan A again before continuing. | ☐ |

## 3. Route, "Tekrar et", "Neredeyim" (Part 1 data, standing at A)

| # | Do / Say | Expected | ✓ |
|---|---|---|---|
| 3.1 | Tap the mic | *"Dinliyorum."*, a vibration, then the mic opens | ☐ |
| 3.2 | Say *"103"* | *"103 numaralı oda için rota hazır. Toplam 8 metre (yaklaşık 12 adım). İlk önce 5 metre (yaklaşık 8 adım) düz ilerleyin. Sonraki nokta: Toplantı Odası 1. Oradaki kartı okutunca devam edeceğim. Yolu tekrar duymak için "Tekrar et", tamamını duymak için "Tüm yolu söyle" deyin."* The screen shows **both** steps. | ☐ |
| 3.3 | Say *"Tekrar et"* | The same route announcement again | ☐ |
| 3.4 | Say *"Anlamadım, bir daha söyler misin?"* | The same route announcement again | ☐ |
| 3.5 | Say *"Neredeyim ben"* | During a trip the long answer: *"Son okunan kart: Ali Veli'nin Odası. Hedef: 103 numaralı oda. Bulunduğunuz adım: 1. adım: İlk önce 5 metre (yaklaşık 8 adım) düz ilerleyin. … Oradan en yakın kartlı noktalar: … Durun ve en yakın NFC kartını bulup okutun; …"* (without a trip only *"Konumunuz: …"*) | ☐ |
| 3.6 | Say *"Ne kadar kaldı?"* | *"Hedef: 103 numaralı oda. Kalan yol 8 metre (yaklaşık 12 adım)."* | ☐ |
| 3.7 | Say *"Tüm yolu söyle"* | Both steps, ending with *"…Varış noktası: 103 numaralı oda, sağınızdaki kapı."* | ☐ |
| 3.8 | Walk and scan card **B** | *"Konumunuz: Toplantı Odası 1. Doğru yoldasınız. … Sağa dönün ve 3 metre (yaklaşık 5 adım) ilerleyin. Varış noktası: 103 numaralı oda, sağınızdaki kapı. …"* | ☐ |
| 3.9 | Scan card **C** | *"Hedefe ulaştınız: 103 numaralı oda, sağınızdaki kapı."* | ☐ |

## 4. Confirmation and leaving the route (Part 1 data, standing at C)

| # | Do / Say | Expected | ✓ |
|---|---|---|---|
| 4.1 | Say *"Toplantı odasına gitmek istiyorum"* | *"Hedef: Toplantı Odası 1. Doğru mu? Evet veya hayır deyin."* and the mic **opens by itself** | ☐ |
| 4.2 | Say *"Hayır"* | *"Tamam. Gitmek istediğiniz yeri tekrar söyleyin."* and the mic opens | ☐ |
| 4.3 | Repeat 4.1, then say *"Evet"* | *"Toplantı Odası 1 için rota hazır. Toplam 3 metre … Geri dönün ve 3 metre … Varış noktası: Toplantı Odası 1, solunuzdaki kapı. …"* | ☐ |
| 4.4 | Scan card **A** instead (wrong place) | *"Konumunuz: Profesör Ali Veli'nin Odası. Rotadan çıktınız. Yeni rota hesaplandı. Toplantı Odası 1 için rota hazır. Toplam 5 metre …"* | ☐ |
| 4.5 | Say *"Ali Veli'nin odasına gitmek istiyorum"* (after scanning B) | Asks *"Hedef: Profesör Ali Veli'nin Odası. Doğru mu?…"* | ☐ |

## 5. Other voice commands

| # | Say | Expected | ✓ |
|---|---|---|---|
| 5.1 | *"Hangi odalar var?"* | *"Kayıtlı yerler: Profesör Ali Veli'nin Odası, Toplantı Odası 1, 103 numaralı oda."* | ☐ |
| 5.2 | *"Daha yavaş konuş"* | *"Daha yavaş konuşuyorum."*, slower voice | ☐ |
| 5.3 | *"Daha yavaş tekrar eder misin?"* | The last route announcement, slower | ☐ |
| 5.4 | *"Normal hızda konuş"* | *"Normal hızda konuşuyorum."* | ☐ |
| 5.5 | *"Adımım 70 santim"* | *"Adım uzunluğu 70 santim olarak kaydedildi."* Ask a new route: footstep counts change | ☐ |
| 5.6 | Close and reopen the app | Speech rate and step length are kept | ☐ |
| 5.7 | Scan A, say *"Kantin"* | *""Kantin" adında kayıtlı bir hedef bulunamadı."* | ☐ |

---

## 6. Elevator / stairs choice (Part 2 data)

The two seed files use the **same cards for different places**, so the app's
data must be cleared first: Settings → Apps → flutter_blind_navigation →
Storage → **Clear storage** (or
`adb uninstall com.example.flutter_blind_navigation`). Then:

```cmd
dart run tool\field_seed_define.dart tool\field_seed_kat_testi.json
flutter run --debug -d <PHONE_ID> --dart-define-from-file=build\field_seed.define.json
```

| # | Do / Say | Expected | ✓ |
|---|---|---|---|
| 6.1 | Scan card **A** | *"Konumunuz: Giriş."* | ☐ |
| 6.2 | Say *"Konferans salonuna gitmek istiyorum"* | *"Hedef: Konferans Salonu. Doğru mu?…"* | ☐ |
| 6.3 | Say *"Evet"* | *"Konferans Salonu 1. katta. Kat değiştirmek için 2 seçenek var. Asansör: Zemin kat asansör, 4 metre. Merdiven: Zemin kat merdiven, 6 metre. Seçmek için "asansör" ya da "merdiven" deyin veya ekrandaki düğmeye dokunun."* Two buttons appear; the mic opens by itself. | ☐ |
| 6.4 | Say *"Tekrar et"* | The same choice question again | ☐ |
| 6.5 | Say *"Asansör"* | *"Konferans Salonu 1. katta. Önce Zemin kat asansör noktasına gidin: toplam 4 metre (yaklaşık 6 adım). Sola dönün ve 4 metre (yaklaşık 6 adım) ilerleyin. Varış noktası: Zemin kat asansör. Etiketi okutun; kat değiştirme talimatı verilecek. …"* | ☐ |
| 6.6 | Say *"Ne kadar kaldı?"* | *"Hedef: Konferans Salonu. Zemin kat asansör noktasına kalan yol 4 metre (yaklaşık 6 adım); orada kat değiştireceksiniz."* | ☐ |
| 6.7 | Scan card **B** (elevator) | *"Zemin kat asansör doğrulandı. Asansörle yukarı çıkın ve 1. kata gelin. 1. kattaki 1. kat asansör etiketi henüz eşleştirilmedi; …"* (floor 1 has no card in this test) | ☐ |
| 6.8 | Remove the card, scan **B** again | *"Hâlâ zemin kattasınız; kat değişmedi. Asansörle yukarı çıkın …"* | ☐ |
| 6.9 | Still at **B** (elevator), say *"Merdivenden gideyim"* | Switches to the stairs: *"Konferans Salonu 1. katta. Önce Zemin kat merdiven noktasına gidin: …"* | ☐ |
| 6.10 | Walk back, scan **A**, say *"Asansör"* | Switches back to the elevator route (4 m, *"Sola dönün …"*) | ☐ |
| 6.11 | Say *"Konferans salonu"*, *"Evet"*, then **tap the "Merdiven ile git" button** | Route to *"Zemin kat merdiven"*: *"… toplam 6 metre (yaklaşık 9 adım). Sağa dönün ve 6 metre (yaklaşık 9 adım) ilerleyin. …"* | ☐ |
| 6.12 | Scan card **C** (stairs) | *"Zemin kat merdiven doğrulandı. Merdivenden yukarı çıkın ve 1. kata gelin. …"* | ☐ |
| 6.13 | With TalkBack on, focus the two buttons in 6.3 | TalkBack reads *"Asansör ile git"* / *"Merdiven ile git"* and the distance | ☐ |

## 7. Known limits

- **Floor 1 cannot be tested with 3 cards.** Continuing the route on floor 1
  and arriving at "Konferans Salonu" needs a 4th card (e.g. on "1. kat
  asansör"), or the A Blok pilot (`docs/pilot_a_blok.md`).
- **"adım" always means footsteps.** Distances are read as *"X metre
  (yaklaşık N adım)"* everywhere; the number of instructions is no longer
  said. If a footstep count sounds wrong, check the step length (5.5).

## 8. Prototype v9 checks

| # | Do / Say | Expected | ✓ |
|---|---|---|---|
| 8.1 | Start any trip | The summary with the total distance, then *"Adım ekranı açıldı. Ekranın sağ yarısı "Sonraki adım", sol yarısı "Önceki adım" düğmesidir; en üstte "Kapat" düğmesi var."*, *"Toplam N adım."* and step 1. A screen with three big buttons covers the display. | ☐ |
| 8.1b | Wait after step 1 is read | No *"Hazır olunca "tamam" deyin"*; the mic does **not** open by itself | ☐ |
| 8.2 | Tap the right half (**Sonraki adım**) | Same as saying *"tamam"*: the next step is read | ☐ |
| 8.3 | Tap the left half (**Önceki adım**) | The previous step is read again | ☐ |
| 8.4 | With TalkBack on, swipe through the step screen | Reads *"Sonraki adım"*, *"Önceki adım"*, *"Kapat"* with their hints; nothing behind the screen is reachable | ☐ |
| 8.5 | Tap **Kapat** (or the back button) | *"Adım ekranı kapandı. Sesli komutlar çalışmaya devam ediyor."*; the trip continues; "Adım ekranını aç" brings it back | ☐ |
| 8.6 | Scan the next card mid-trip | Location + next step; **no** total distance and no summary | ☐ |
| 8.7 | A blok: ask for a room on the other floor | *"… Merdivenle mi, asansörle mi gitmek istersiniz? Merdiven: … metre uzakta. Asansör: …"*; no stairs names; then the whole-trip total once | ☐ |
| 8.8 | Say *"merdiven"* | The nearest stairs is used | ☐ |
| 8.9 | Walk to the stairs | The step reaching the stairs is read on its own (not merged with a short step) and waits for *"tamam"* | ☐ |
| 8.10 | Tap **Sonraki adım** at the stairs | The stairs instruction is read as its own step, ending *"… gelince sonraki adıma geçin."*; tapping again after climbing continues on the next floor | ☐ |
| 8.11 | Any spoken name with a title (A blok) | Titles (Prof. Dr., Doç. Dr., Dr. Öğr. Üyesi, Arş. Gör.) are not read | ☐ |
| 8.12 | Debug menu → **Ana ekran düzeni** → B, then C | B: one page, big mic, choices in the fixed bottom area. C: four big buttons; choices (Evet/Hayır, Merdiven/Asansör) open as a full-screen popup with "Vazgeç". The choice is kept after restarting the app. | ☐ |

## 9. Prototype v10 checks

| # | Do / Say | Expected | ✓ |
|---|---|---|---|
| 9.1 | Start a trip and don't touch the phone for longer than the screen timeout | The screen stays on; the next card is still read | ☐ |
| 9.2 | Arrive (scan the destination card), wait past the screen timeout | The screen turns off normally again | ☐ |
| 9.3 | Tap **Sonraki adım** / **Önceki adım** | One short buzz / two short buzzes | ☐ |
| 9.4 | Tap **Sonraki adım** until the last step | Three strong buzzes on the last step | ☐ |
| 9.5 | Tap **Kayboldum** (top right of the step screen) | Two strong buzzes; *"Son okunan kart: … Hedef: … Bulunduğunuz adım: … Oradan en yakın kartlı noktalar: …, yaklaşık … metre; … Durun ve yakındaki duvarlarda, kapı kenarlarında bir kart arayın…"*; the mic does **not** open | ☐ |
| 9.6 | Scan any other card after 9.5 | Normal re-route ("Rotadan çıktınız. Yeni rota hesaplandı." or "Doğru yoldasınız") | ☐ |
| 9.7 | Layout C, tap **Listeden hedef seç** (TalkBack off) | *"Hedef seçme listesi açıldı, N yer var…"* | ☐ |
| 9.8 | Tap one place once, then the same place again | First tap reads its name and floor and marks it; second tap starts the route | ☐ |
| 9.9 | Same as 9.7–9.8 with TalkBack on | The app does not talk over TalkBack; a double tap selects at once | ☐ |
| 9.10 | Outside the step screen, say *"Kayboldum"* | Same answer as 9.5 | ☐ |

## 10. Prototype v11 checks

| # | Do / Say | Expected | ✓ |
|---|---|---|---|
| 10.1 | Start a floor-change trip | Intro says the destination, whole-trip total and "merdivenle/asansörle kat değiştireceksiniz"; the distance to the stairs/elevator is said **only** in step 1 | ☐ |
| 10.2 | Listen to any distance | "7 metre (yaklaşık 11 adım)", no "yaklaşık" before meters | ☐ |
| 10.3 | Start a second trip without restarting the app | Only *"Adım ekranı açıldı."* instead of the long description | ☐ |
| 10.4 | TalkBack on, start a trip | TalkBack does not say "Adım ekranı" over the app's speech | ☐ |
| 10.5 | Feel the step screen | Top: Kapat (left), Neredeyim (right); middle: Konuş; bottom: Önceki (left), Sonraki (right) | ☐ |
| 10.6 | Tap **Konuş**, say *"ne kadar kaldı"* | Answers; the mic opened only because of the tap | ☐ |
| 10.7 | Tap **Neredeyim** | Last card, current step, nearest cards, *"…en yakın NFC kartını bulup okutun; kartlar kapıların yanındaki duvarlarda…"* | ☐ |
| 10.8 | Debug menu → Adım bul: choose 10 m, tap **"Adım bul" başlat**, **Test-1 okundu say**, **Test-2 okundu say**, then say *"on beş"* | *"10 metrede 15 adım. Adım uzunluğunuz yaklaşık 67 santim olarak kaydedildi."*; route footstep counts change | ☐ |
| 10.9 | Same, but answer *"yüz"* | *"…alışılmadık bir sonuç; kaydedilmedi…"* | ☐ |
| 10.10 | Scan a spare card, tap **Son kartı Test-1 yap**; scan it again | Starts the step test (*"Başlangıç kartı okundu…"*) and does not change the location | ☐ |
| 10.11 | Start the step test, then say *"test iptal"* (also try it when asked for the step count) | *"Adım ölçme bırakıldı."*; nothing is saved | ☐ |
| 10.12 | During a trip, say *"Neredeyim"* and tap the **Neredeyim** button in layout C | Both give the long answer of 10.7; without a trip only *"Konumunuz: …"* | ☐ |
| 10.13 | Debug menu → **Uygulama dili** → English | Screen text and speech switch to English (debug menu stays Turkish); the choice survives an app restart | ☐ |
| 10.14 | In English, scan a card, say *"P104"*, *"yes"*, then *"where am I"* | English route and long answer; Turkish commands still work | ☐ |
| 10.15 | Debug menu → **Telefonun dili** on a phone set to Turkish / English | Turkish / English | ☐ |

## 11. Prototype v12 checks

| # | Do / Say | Expected | ✓ |
|---|---|---|---|
| 11.1 | Start any trip and tap **Sonraki adım** | No "1. adım", "2. adım" in speech; the screen title still shows "2. adım / N"; no "Bu son adım" | ☐ |
| 11.2 | A blok: Batı giriş → P104 | *"Toplam 2 adım."* (the short 2,5 m turn is joined with the next step); the screen shows 2 numbered steps | ☐ |
| 11.3 | Mid-trip, say *"Tekrar et"* | Only the current step is read again | ☐ |
| 11.4 | Ask for a room on the other floor, say *"asansör"* | Right after the choice: *"Adım ekranı açıldı… Toplam 3 adım."* + step 1; no second intro | ☐ |
| 11.5 | Walk to the elevator, tap **Sonraki adım** | *"Asansörü çağırın, binin ve 1. kat düğmesine basın."* | ☐ |
| 11.6 | Tap **Sonraki adım** in the elevator | *"Asansör 1. katta durup kapı açılınca inin. İnince sonraki adıma geçin."* | ☐ |
| 11.7 | Get out, tap **Sonraki adım** | *"Asansörle 1. kata geldiniz."* + the next walk step; screen shows "Tahmini konum"; the next card confirms it | ☐ |
| 11.8 | Say *"batı girişe gitmek istiyorum"* | Only *"Batı giriş"* is asked; no stairs/elevator | ☐ |
| 11.9 | Without scanning a card, **Listeden hedef seç** → pick a place | *"Önce bulunduğunuz yeri seçin."*; the location list opens (carded places only); after picking, the route starts from there as "Tahmini konum" | ☐ |
| 11.10 | In the destination list, tap **Konumumu listeden seç** | The location list opens; the chosen place becomes the (estimated) location | ☐ |
| 11.12 | Debug menu → **Ekran tanıtımı** → Kısa, then Tanıtma; start a trip and open **Listeden hedef seç** each time | Kısa: *"Adım ekranı açıldı."* / *"Hedef listesi, N yer."*. Tanıtma: no description, the trip starts with *"Toplam N adım."*; the list opens silently. The choice survives an app restart | ☐ |
| 11.11 | TalkBack on: go through 11.5–11.10 | Every button and list item is read; the app does not talk over TalkBack | ☐ |

## Notes

Write down anything that sounded wrong, with the `[STT] Duyulan: "…"` and
`[NFC] …` lines from the console:

| # | What happened | Console line |
|---|---|---|
| | | |
