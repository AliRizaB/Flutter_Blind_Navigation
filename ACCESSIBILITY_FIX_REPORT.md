# Erişilebilirlik düzeltme raporu: Aşama 1 (Android TalkBack)

**Kapsam:** [ACCESSIBILITY_AUDIT.md](ACCESSIBILITY_AUDIT.md) bulguları, v13 (`6ad6df7`) üzerinde, `feature/yeni-is` dalında, yerel değişiklik (commit/push yok).
**iOS/VoiceOver (C1):** sonraki aşama.

## Özet

| Kod | Bulgu (kısa) | Durum |
|---|---|---|
| H2 | B/C düzeninde ilk odak durum şeridine düşüyor, geliştirici düğmesi önce okunuyor | **Düzeltildi** (cihazda teyit edilecek) |
| H3 | Klasik düzende okuma sırası bozuk; 2× yazıda mikrofon semantik ağaçta yok | **Düzeltildi** (cihazda teyit edilecek) |
| H4 | Büyük düğme yazıları küçülüyor, yazı boyutu ayarına uymuyor | **Düzeltildi** |
| M1 | "Listeden hedef seç" ipucu yanlış etkileşimi anlatıyor | **Düzeltildi** |
| M2 | "Manuel Konum Seç" aslında hedef seçtiriyor | **Düzeltildi** |
| M3 | Bazı hatalar sessiz | **Düzeltildi** |
| M4 | Arka arkaya mesajlar birbirini kesiyor | **Kısmen düzeltildi** (TalkBack çakışması H1'de) |
| M6 | TalkBack kapalıyken uygulama sessiz açılıyor | **Düzeltildi** |
| M7 | Erişilebilirlik testleri dar | **Düzeltildi** |
| L1, L2, L4, L5, L6, L8 | Kenar kontrastı, sabit Türkçe metin, `shortPlaceName`, uzun ipuçları, eski yorum, tahmini konum simgesi | **Düzeltildi** |
| H1 | Uygulamanın sesi ile TalkBack çakışıyor | **Ertelendi: cihaz testi bekliyor** (seçenekler §3) |
| M5 | Açılır pencerelerde TalkBack odak yönetimi yok | **Ertelendi: cihaz testi bekliyor** (seçenekler §3) |
| L3 | `MaterialApp` dil (`locale`) tanımı yok: Türkçe metinler İngilizce aksanla okunuyor | **Düzeltildi** (cihazda teyit edilecek; §1a) |
| L7 | Geliştirici ekranı etiketleri | Ertelendi (yalnızca geliştiriciler) |
| C1 | iOS'ta NFC UID ve Info.plist metinleri yok | Ertelendi (iOS aşaması) |

**Otomatik test sonucu (son çalıştırma):** `flutter test`: **598 geçti, 1 atlandı** (atlanan önceden de atlanıyordu), 0 başarısız. Başlangıç: 572 geçti, 1 atlandı. Eklenenler: 24 yeni erişilebilirlik testi ve 2 yeni başlangıç testi. `flutter analyze`: 0 hata, 0 uyarı, 15 bilgi (başlangıçta 14; yeni test dosyası, her dosyada görülen `material.dart` kullanımdan kalkma bilgisini taşıyor).

**L3 ek çalışması sonrası:** `flutter test`: **614 geçti, 1 atlandı**, 0 başarısız (16 yeni dil testi). `flutter analyze`: 0 hata, 0 uyarı, 17 bilgi. Yeni iki bilgi de aynı `material.dart` / `GlobalMaterialLocalizations` → `material_ui` kullanımdan kalkma notu.

Testlerin gerçekten yakaladığı da denendi. Geliştirici düğmesinin sıra anahtarı geçici olarak kaldırıldığında B düzeni sıra testi başarısız oldu. `fitWords` yazı ölçeğini yok sayacak biçimde geçici olarak bozulduğunda büyük yazı testleri başarısız oldu. İki değişiklik de geri alındı. L3 için `MaterialApp` dil satırları geçici olarak kaldırıldığında dil testi eski hatayı yakaladı (TalkBack'e `en_US` gidiyordu); dosya geri yüklendi.

---

## 1. Bulgu bulgu değişiklikler

### H2: B/C düzeninde okuma sırası
- **Değişiklik:** Geliştirici düğmesi (`Positioned`, sağ üst) `Semantics(sortKey: OrdinalSortKey(100))` ile sarıldı. Artık sıra anahtarı olmayan bir kardeş sıralamayı bölmüyor; TalkBack önce mikrofonu, en son geliştirici düğmesini okuyor.
- **Ölçülen sıra (360×640 dp, 1.0/1.3/2.0):**
  - B: Hedefi söyle → Listeden hedef seç → Tekrar et → durum → geliştirici.
  - B, onay: Hedefi söyle → Hayır → Evet → durum (soru) → geliştirici.
  - C: Hedefi söyle → Tekrar et → Neredeyim → Listeden hedef seç → durum → geliştirici.
  - C, onay/seçim penceresi: Seçim ekranı → Vazgeç → soru → Hayır/Merdiven → Evet/Asansör. Geliştirici düğmesi okunmuyor (`BlockSemantics`).
- **Dosyalar:** [lib/modules/home/home_page.dart:82-91](lib/modules/home/home_page.dart#L82-L91), [home_page.dart:106](lib/modules/home/home_page.dart#L106)
- **Test:** `accessibility_test.dart`, "bigMic/quadrants, yazı ×1.0/1.3/2.0" (6 test, dört ekran durumu).
- **Kalan risk:** B düzeninin onay ekranında soru metni düğmelerden sonra okunuyor. Soru uygulamanın sesiyle zaten söylendiği için bırakıldı; kullanıcı geri bildirimine göre değiştirilebilir. TalkBack'in gerçek sırası cihazda doğrulanmalı.

### H3: Klasik düzen okuma sırası, büyük yazıda mikrofon
- **Değişiklik:** `ListView` yerine `SingleChildScrollView` + `Column` kullanıldı. `ListView` her öğeyi ayrı bir semantik kaba koyduğu için `_Ordered` sıra anahtarları işlemiyordu ve ekran dışındaki öğeler (2× yazıda mikrofon) hiç kurulmuyordu. Çift dokunma ile dinleme (`GestureDetector`) korundu. Sıra: **mikrofon → rota → NFC → başlık → Listeden hedef seç → Konumumu listeden seç → geliştirici**. Başlıktaki geliştirici düğmesi de `_Ordered(100)` ile sona alındı.
- **Dosyalar:** [home_page.dart:109-150](lib/modules/home/home_page.dart#L109-L150), [home_page.dart:200-220](lib/modules/home/home_page.dart#L200-L220)
- **Test:** "classic, yazı ×…" (3 test); "klasik: … 2× yazıda da mikrofon okunur".
- **Kalan risk:** Ekran çok uzun içerikte (uzun rota metni) tek sütunda kalıyor; kaydırma TalkBack'in iki/üç parmak hareketiyle cihazda denenmeli.

### H4: Büyük düğme yazıları
- **Değişiklik:** `BigButton` ve adım ekranının üst düğmeleri (`_TopBarButton`) artık içeriği sabit kutuda küçülten `FittedBox` kullanmıyor. Yazı telefonun yazı boyutuyla büyüyor ve gerekirse birden çok satıra kırılıyor. Yeni `fitWords` yardımcısı yalnızca tek satıra sığmayan bir **kelimeyi** küçültüyor. Dokunma alanları değişmedi (üst düğmelerde en az 72 dp yükseklik).
- **Ölçüm (gerçek Roboto, 360×640 dp):**

  | Yazı | ×1.0 önce → sonra | ×2.0 sonra |
  |---|---|---|
  | Adım ekranı "Neredeyim" | 8,1 → 24 dp | 27 dp |
  | "Kapat" | 14,6 → 24 dp | 48 dp |
  | "Konuş" / "Sonraki adım" | → 28 dp | 56 / 36 dp |
  | B/C "Listeden hedef seç" | ~16 → 28 dp | 34 dp |
  | B "Tekrar et" | → 28 dp | 45 dp |

  "Neredeyim" tek kelime ve yarım ekran genişliğiyle sınırlı; 2× yazıda 27 dp'de kalıyor, ama 1×'ten küçük olmuyor.
- **Dosyalar:** [lib/modules/home/home_layouts.dart:56-84](lib/modules/home/home_layouts.dart#L56-L84) (`fitWords`), [home_layouts.dart:95-197](lib/modules/home/home_layouts.dart#L95-L197) (`BigButton`), [home_layouts.dart:204-271](lib/modules/home/home_layouts.dart#L204-L271) (`_TopBarButton`)
- **Test:** "büyük yazı (Roboto ile ölçülür)" grubu (4 test). Bunlar: en küçük boyutlar, büyük yazıda küçülmeme, "Tekrar et" 2×'te 1,3 kattan fazla büyüyor. Roboto bulunamazsa bu testler atlanır. Ayrıca 9 düzen testi her yazı boyutunda taşma olmadığını doğruluyor.
- **Kalan risk:** Telefonların "en büyük yazı + en büyük ekran boyutu" bileşimi (ör. 2× üstü, Android 14'ün 200 % ölçeği) cihazda denenmeli.

### M1: Yanlış ipuçları
- **Değişiklik:** İpuçları çift dokunmanın yaptığı işi anlatıyor; "Dokunun." ile başlamıyor (TalkBack'te tek dokunuş odaklar, iki kez dokunuş etkinleştirir). `pickFromListHint`: "Konuşmadan hedef seçmek için gidilecek yerlerin listesini açar." Diğer ipuçları: mikrofon, adım ekranı, Neredeyim, Sonraki, Konuş. TR ve EN birlikte güncellendi.
- **Dosyalar:** [lib/l10n/strings_tr.dart](lib/l10n/strings_tr.dart), [lib/l10n/strings_en.dart](lib/l10n/strings_en.dart)
- **Test:** [test/modules/home_page_test.dart](test/modules/home_page_test.dart) ipucunu `l10n.micHintClassic` ve yeni metinle doğruluyor.
- **Kalan risk:** Klasik ekrandaki görünen alt yazı "Dokunun ve gitmek istediğiniz yeri söyleyin." hâlâ "Dokunun" diyor. Bu görsel kullanıcı için yazılmış bir metin olarak bırakıldı; TalkBack onu ayrı bir öğe olarak okur. Kullanıcı testine göre değerlendirilmeli.

### M2: "Manuel Konum Seç" → "Listeden hedef seç"; konum seçimi ayrı
- **Değişiklik:** Klasik ekrandaki kart artık **"Listeden hedef seç"** adını taşıyor (hedef listesi). Altına ayrı bir **"Konumumu listeden seç"** kartı eklendi (simge `my_location`, alt yazı "Kart okutamıyorsanız bulunduğunuz yeri seçin"). Bu kart konum listesini açar ve seçilen yer **tahmini** konum olur. B/C düzenlerinde konum seçimi önceden olduğu gibi hedef listesinin ilk satırından yapılıyor. TR/EN birlikte.
- **Not:** [docs/PROJECT_OVERVIEW.md](docs/PROJECT_OVERVIEW.md) eski adın **gereksinim belgesinden** geldiğini yazıyordu. Ad isteğe göre değiştirildi; gereksinim belgesinin de güncellenmesi önerilir.
- **Dosyalar:** [home_page.dart:226-308](lib/modules/home/home_page.dart#L226-L308) (`_ListCard.destination/.location`), [home_layouts.dart:22-55](lib/modules/home/home_layouts.dart#L22-L55) (`openPlacePicker`, `openLocationPicker`)
- **Test:** home_page_test (yeni ad, iki kart); manual_destination_test (yeni adla dokunma); `accessibility_test` "listeden seçilen konum doğrulanmış sayılmaz (tahmini); ilk kart okuması doğrular".
- **Kalan risk:** Saha ekibi ve kullanıcı yönergeleri eski adı anıyorsa güncellenmeli.

### M3: Sessiz hatalar
- **Değişiklik:**
  - **NFC:** Kart okunup konum veritabanından yüklenemezse "Kart okundu ama konum bilgisi okunamadı. Kartı yeniden okutun." söyleniyor ve "bilinmeyen kart" titreşimi çalıyor. Konum `error` durumunda ve `currentNode` boş kalıyor, yani **doğrulanmamış konum doğrulanmış gösterilmiyor**. Yeniden okutunca normal akış sürüyor.
  - **Listeler:** Yer listesi okunamazsa "placesError", liste boşsa "noPlaces" artık ekranda yazmakla kalmıyor, sesle de söyleniyor.
- **Dosyalar:** [lib/modules/home/home_controller.dart:574-585](lib/modules/home/home_controller.dart#L574-L585), [lib/modules/home/place_picker_page.dart:50-77](lib/modules/home/place_picker_page.dart#L50-L77)
- **Test:** "kart okunup konum yüklenemezse sesle ve titreşimle söylenir; konum doğrulanmış gösterilmez"; "liste okunamazsa ya da boşsa sesle söylenir".
- **Kalan risk:** Yok (mantık testle sabit). Titreşim, Android'in "dokunma titreşimi" ayarına bağlı (bilinen sınır).

### M4: Birbirini kesen mesajlar
- **Değişiklik:** Konum bilinmeden hedef seçilince "Önce bulunduğunuz yeri seçin." ayrı söyleniyordu ve hemen ardından gelen liste tanıtımı onu kesiyordu. Artık ikisi **tek cümle**. TalkBack açıkken yalnızca "Önce bulunduğunuz yeri seçin." söyleniyor (eski davranış korundu); liste tanıtımı okunmuyor, çünkü TalkBack sayfayı kendisi okur.
- **Dosyalar:** [place_picker_page.dart:58-71](lib/modules/home/place_picker_page.dart#L58-L71), [home_layouts.dart:22-45](lib/modules/home/home_layouts.dart#L22-L45)
- **Test:** "konum bilinmeden hedef seçilince … tek cümlede söylenir"; "TalkBack açıkken liste tanıtımı okunmaz; konumun neden sorulduğu yine söylenir". [test/modules/v12_test.dart](test/modules/v12_test.dart) beklentisi gerekçesiyle `contains` → `anyElement(startsWith(...))` yapıldı.
- **Kalan risk:** Uygulamanın sesi ile TalkBack'in sesinin çakışması (H1) bu düzeltmenin dışında.

### M6: Sessiz açılış
- **Değişiklik:** Ayarlar yüklendikten sonra yalnızca şu durumların hepsi doğruysa bir kez "Uygulama hazır. Konum kartını okutun ya da hedefi söyleyin." söyleniyor: TalkBack kapalı, NFC açık, ekran tanıtımı "tanıtma" değil, mikrofon kapalı, rota yok, hiç kart okunmamış ve henüz hiçbir şey söylenmemiş. Böylece açılışta okutulan bir kartın konumunu ya da başlayan bir yolculuğun talimatını **kesmiyor**. NFC kapalı/yok uyarıları zaten söyleniyordu.
- **Dosyalar:** [home_controller.dart:438](lib/modules/home/home_controller.dart#L438), [home_controller.dart:446-466](lib/modules/home/home_controller.dart#L446-L466); metinler `appReady` (TR/EN).
- **Test:** "TalkBack kapalıyken açılışta uygulamanın hazır olduğu söylenir", "TalkBack açıkken açılışta bir şey söylenmez", "açılışta hemen kart okunursa hazır mesajı konumu kesmez", "hazır mesajı … yolculuğun talimatlarını kesmez"; real_cards_flow_test'te "ekran tanıtımı kapalıysa hazır mesajı söylenmez".
- **Güncellenen beklentiler (gerekçeli):**
  - [real_cards_flow_test.dart](test/modules/real_cards_flow_test.dart) "NFC açıksa … bir şey söylenmez" testi artık `[appReady]` bekliyor. Davranış bilerek değiştirildi (M6); TalkBack açık durumu için ayrı test eklendi.
  - [home_route_flow_test.dart](test/modules/home_route_flow_test.dart) "hiçbir şey duyulmazsa…" testi önce açılışın bitmesini bekleyip konuşma kaydını temizliyor. Hazır mesajı bu senaryonun konusu değil.
- **Kalan risk:** `screenReaderOn()` Android'in `accessibleNavigation` bayrağına bakıyor. Bazı ekran okuyucular (Select to Speak, Samsung Voice Assistant) bu bayrağı açmayabilir; cihazda denenmeli.

### M7: Test kapsamı
- **Değişiklik:** Yeni dosya [test/accessibility/accessibility_test.dart](test/accessibility/accessibility_test.dart), 24 test:
  - **3 düzen × 3 yazı boyutu × 4 ekran** (ana ekran, onay, merdiven/asansör seçimi, adım ekranı). Her birinde Android ve iOS dokunma alanı, etiketli dokunma alanı, yazı kontrastı, taşma ve **TalkBack okuma sırası** denetleniyor.
  - Okuma sırası, TalkBack'in izlediği semantik ağaçtan (`traversalOrder`) alınıyor.
  - **Büyük yazı** ölçümleri (Roboto).
  - **Hedef ve konum listeleri** (1× ve 2×), tahmini konum, birleşik tanıtım, TalkBack açık liste, liste hatası/boş liste.
  - **Geri bildirim:** NFC hatası (ses, titreşim, doğrulanmamış konum), TalkBack açık/kapalı açılış, hazır mesajının kart ve rota talimatlarını kesmemesi.
- [CLAUDE.md](CLAUDE.md) ve [docs/PROJECT_OVERVIEW.md](docs/PROJECT_OVERVIEW.md) §4'e kural ve özet eklendi.
- **Kalan risk:** Widget testleri TalkBack'in kendisini çalıştırmaz (odak hareketi, konuşma kuyruğu, jestler). Bunlar §4'teki cihaz senaryolarıyla doğrulanmalı.

### Düşük öncelikliler
| Kod | Değişiklik | Dosya | Test |
|---|---|---|---|
| L1 | Beyaz büyük düğmelere ve üst düğmelere 2 dp petrol rengi kenar eklendi. Yazı rengiyle aynı renk olduğu için kontrast ≥5,3:1 (WCAG 1.4.11 için 3:1 yeterli). | [home_layouts.dart:128-135](lib/modules/home/home_layouts.dart#L128-L135), [home_layouts.dart:232-237](lib/modules/home/home_layouts.dart#L232-L237) | düzen testleri (kontrast) |
| L2 | "NFC kapalı: Ayarlar'dan açın" metni `l10n.nfcOffShort` (TR/EN) oldu. | [home_page.dart:589](lib/modules/home/home_page.dart#L589), [home_layouts.dart:573](lib/modules/home/home_layouts.dart#L573) | analiz |
| L4 | Merdiven/asansör düğmesinin ipucu `shortPlaceName` kullanıyor. | [home_page.dart:551](lib/modules/home/home_page.dart#L551) | düzen testleri |
| L5 | İpuçları kısaltıldı (M1 ile birlikte). | l10n | home_page_test |
| L6 | Klasik ekranın yorumu gerçek sırayı ve teste bağlantıyı anlatıyor. | [home_page.dart:1-40](lib/modules/home/home_page.dart#L1-L40) | — |
| L8 | Tahmini konum simgesi `Icons.location_searching`. | [home_page.dart:629](lib/modules/home/home_page.dart#L629) | — |

**Korunan davranışlar:** NFC kart bağlamaları, harita ve mesafeler, rota algoritması, merdiven/asansör geçişleri, oda eşleştirme, sesli komutlar ve güvenli konum doğrulaması değişmedi. İlgili mevcut testlerin hepsi (pilot, gerçek kartlar, v10–v13 akışları) değiştirilmeden geçiyor. Yeni bağımlılık eklenmedi.

---

### 1a. L3: Türkçe metinlerin İngilizce aksanla okunması

**Kök nedenler (yerel Flutter 3.50.3 ve eklenti kaynaklarından doğrulandı):**
1. **TalkBack:** `MaterialApp`te `locale`, `supportedLocales` ve `localizationsDelegates` yoktu. Varsayılan desteklenen dil yalnızca `en_US` olduğu için uygulama, telefon Türkçe olsa bile Android'e dil olarak **en-US** bildiriyordu (`Localizations` → `platformDispatcher.setApplicationLocale`). Android motorunun `AccessibilityBridge`'i bu dili etiketlere `LocaleSpan` olarak ekliyor. TalkBack de Türkçe etiketleri İngilizce sesle okuyordu.
2. **TTS:** `flutter_tts` Android'de `setLanguage` dil yoksa `0` dönüyor ve motor önceki dilde (çoğu zaman telefonun dili) konuşmayı sürdürüyor. Sonuç kontrol edilmiyordu.
3. **STT:** Cihaz listesinde dil bulunamazsa eski yerel kalıyordu. Ayrıca ilk "en…" yereli seçiliyordu (ör. en_GB), tam yerel değil.

**Değişiklikler:**
- **Arayüz ve TalkBack dili:** `locale: language.locale` (tr-TR / en-US), iki dil `supportedLocales` içinde ve `GlobalMaterialLocalizations.delegates` (Flutter SDK'nın `flutter_localizations` paketi; harici paket değil, iOS'u destekler). Dil telefonun değil uygulamanın dili. Dil değişince `MainApp` yeniden çizilir ve yeni dil Android'e bildirilir. Flutter'ın kendi metinleri de (ör. geri düğmesi "Geri") Türkçe oldu. Dosyalar: [lib/main.dart:58-70](lib/main.dart#L58-L70), [lib/l10n/l10n.dart](lib/l10n/l10n.dart) (`locale`, `ttsLocale`, `sttLocale`), [pubspec.yaml](pubspec.yaml).
- **TTS:** `setLanguage` sonucu `voiceStatus`'a yazılıyor (`ready` / `notInstalled` / `unavailable`). Motor dili reddederse, dile uyan, ağ gerektirmeyen ve indirilmiş bir ses `getVoices` ile bulunup `setVoice` ile seçiliyor; başka dilde bir sese düşülmüyor. Android'de `isLanguageInstalled` "ses verisi indirilmemiş" durumunu gösteriyor. Yöntem yoksa (iOS) ses hazır sayılıyor (yanlış alarm yok). Dosya: [lib/service/tts_service.dart:52-125](lib/service/tts_service.dart#L52-L125).
- **Hata yönetimi:** Ses hazır değilse açılışta ve dil değişince *"Bu telefonda Türkçe konuşma sesi yüklü değil; sözler yanlış okunabilir. Ayarlar'da Metin okuma çıkışı bölümünden Türkçe sesi indirin."* söyleniyor (İngilizcesi `ttsVoiceMissing`). TalkBack açıkken de söyleniyor, çünkü TalkBack aynı motoru kullanır. Bir şey söylendiyse ya da yolculuk başladıysa açılışta söylenmiyor. Geliştirici menüsü "Uygulama dili" altında ses durumunu ve STT yerelini gösteriyor. Dosyalar: [home_controller.dart:446-480](lib/modules/home/home_controller.dart#L446-L480), [home_controller.dart:1110-1125](lib/modules/home/home_controller.dart#L1110-L1125), [basic_test_page.dart](lib/modules/test_page/basic_test_page.dart).
- **STT:** Önce tam yerel (tr_TR / en_US), sonra aynı dilin başka bir yereli; listede yoksa yine dilin kendi yereli kullanılıyor, eskisi kalmıyor. Dosya: [lib/service/stt_service.dart:88-125](lib/service/stt_service.dart#L88-L125).
- **Birlikte değişim:** `HomeController.setLanguage` önce `L10n.use` (arayüz ve TalkBack dili), sonra TTS ve STT dilini değiştiriyor; sıra önceden de buydu, artık testle sabit.

**Testler:**
- [test/service/speech_language_test.dart](test/service/speech_language_test.dart): yerel kodları; TTS hazır / indirilmemiş / iOS / ses yedeği / ses yok; STT tam yerel, tire yazımı, aynı dil, listede yok.
- [test/l10n/language_test.dart](test/l10n/language_test.dart):
  - telefon en-US + uygulama Türkçe → arayüz ve Android'e bildirilen dil **tr-TR**, geri düğmesi "Geri";
  - İngilizceye geçince en-US, "Back"; TTS ve STT de değişiyor;
  - ses yoksa açılış uyarısı (TalkBack açıkken de), indirilmemiş ses, ses hazırken uyarı yok, İngilizceye geçişte İngilizce uyarı.

**Kalan riskler (cihazda doğrulanmalı):**
- TalkBack'in `LocaleSpan`'e göre ses değiştirmesi TalkBack sürümüne ve TalkBack'in kullandığı TTS motoruna bağlı. Türkçe ses o motorda yüklü değilse TalkBack yine yanlış okur. Uygulama bu durumda uyarıyı söyler, ama sesi kendisi yükleyemez. "Ayarlar'ı aç" düğmesi için Android'e özel bir çağrı gerekir; kapsam dışı bırakıldı.
- `isLanguageInstalled` Android'de yalnızca ağ gerektirmeyen sese bakıyor. Yalnızca çevrimiçi Türkçe sesi olan telefonda "indirilmemiş" uyarısı çıkar; bu doğru, ama internet varken ses yine çalışabilir.
- Ses uyarısı NFC kapalı uyarısıyla aynı anda gerekiyorsa yalnızca NFC uyarısı söylenir (biri ötekini kesmesin diye). Ses durumu geliştirici menüsünde görünür.
- Uygulama çalışırken telefonun dili değişirse "Telefonun dili" ayarı bir sonraki açılışta uygulanır.

## 2. Değişen dosyalar

- **Kod:** `lib/l10n/app_strings.dart`, `strings_tr.dart`, `strings_en.dart`, `l10n.dart`, `lib/main.dart`, `lib/modules/home/home_controller.dart`, `home_layouts.dart`, `home_page.dart`, `place_picker_page.dart`, `lib/modules/test_page/basic_test_page.dart`, `lib/service/tts_service.dart`, `stt_service.dart`, `pubspec.yaml`/`pubspec.lock` (`flutter_localizations`, SDK)
- **Testler:**
  - Yeni: `test/accessibility/accessibility_test.dart`, `test/service/speech_language_test.dart`.
  - Güncellenen: `test/l10n/language_test.dart` (yeni testler), `test/support/fakes.dart` (`FakeTts.voiceFor`), `test/modules/home_page_test.dart`, `home_route_flow_test.dart`, `manual_destination_test.dart`, `real_cards_flow_test.dart`, `v12_test.dart`.
- **Belgeler:** `CLAUDE.md`, `docs/PROJECT_OVERVIEW.md`, bu rapor.

---

## 3. H1 ve M5: çözüm seçenekleri (Aşama 2, cihaz testinden sonra)

Bu iki bulgu **çözülmüş sayılmıyor**. Kod değişikliği yapılmadı. API'ler yerel kaynaklardan doğrulandı: Flutter 3.50.3 `semantics_service.dart` ve `flutter_tts` 4.2.5.

### Doğrulanan platform bilgileri
- `SemanticsService.announce` kullanımdan kalktı; yerine `sendAnnouncement(view, message, textDirection)` geldi. Flutter'ın kendi notuna göre Android duyuru olaylarını **kullanımdan kaldırdı**, çünkü TalkBack duyuruyu okumak için kendi konuşma kuyruğunu siliyor.
- TalkBack'in o an konuşup konuşmadığını bildiren genel bir Flutter/Android API'si **yok**. Uygulama yalnızca "erişilebilir gezinti açık mı" (`accessibleNavigation`) bilgisini alabiliyor. Bu yüzden çözüm, TalkBack'in sesini tespit etmeye dayanamaz.
- `flutter_tts` 4.2.5'te `setAudioAttributesForNavigation()` var (Android: `USAGE_ASSISTANCE_NAVIGATION_GUIDANCE`, `CONTENT_TYPE_SPEECH`). Bu, uygulamanın sesini "navigasyon yönlendirmesi" olarak işaretler. TalkBack'le önceliği/ses kanalını nasıl etkilediği cihaza ve Android sürümüne göre değişir; **cihazda ölçülmeli**. Uygulama şu an bunu çağırmıyor ([tts_service.dart](lib/service/tts_service.dart)).
- Ekran okuyucu odağı Flutter'ın klavye odağı (`FocusNode.requestFocus`) değildir. Klavye odağını taşımak TalkBack imlecini taşımaz.

### H1 seçenekleri (uygulamanın sesi ve TalkBack)
| # | Seçenek | Artı | Eksi / risk |
|---|---|---|---|
| A | **TalkBack açıkken ipuçlarını kısaltmak ve dinleme gecikmesini ipucu uzunluğuna göre ayarlamak** (şu an sabit 800 ms, `screenReaderListenDelay`) | Mimari değişmez; düşük risk | TalkBack'in ne zaman bittiğini yine bilmeyiz; tahmin |
| B | `setAudioAttributesForNavigation()` ile uygulama sesini navigasyon kanalına almak | Tek satır; navigasyon uygulamalarının standart yolu | Etkisi cihaza göre değişir; kulaklık ve Bluetooth davranışı denenmeli |
| C | Kullanıcı ayarı "TalkBack açıkken uygulama sesi: tam / yalnızca talimatlar / kapalı" | Kullanıcı karar verir; talimatlar kaybolmaz | Ayar menüsü (şu an yalnızca geliştirici menüsü) |
| D | Talimatları TalkBack'e duyuru olarak vermek (`sendAnnouncement`) | Tek ses | Android'de önerilmiyor; TalkBack kuyruğunu siler; kritik talimat kaybolabilir. **Önerilmez.** |

**Öneri:** Önce A + B. Cihazda 10.x senaryolarıyla ölçün, gerekirse C'yi ekleyin. D kullanılmamalı.

### M5 seçenekleri (açılan pencerede TalkBack odağı)
| # | Seçenek | Not |
|---|---|---|
| A | Açılan pencerenin ilk öğesine `Semantics(focused: true)` / `SemanticsService.sendAnnouncement` yerine **sayfa geçişi** (`Navigator.push` + başlıkta `namesRoute`) | TalkBack yeni sayfa başlığını kendisi okur; Android'in önerdiği yol |
| B | Mevcut kaplamalar (`BlockSemantics`) kalsın, başlık `Semantics(header: true, namesRoute: true, liveRegion: false)` | Küçük değişiklik; TalkBack'in odağı taşıyıp taşımadığı cihazda görülmeli |
| C | `sendAnnouncement` ile "Seçim ekranı açıldı" demek | Android'de önerilmiyor (yukarıda) |

**Öneri:** Önce B'yi cihazda deneyin. Odak taşınmıyorsa C düzeninin seçim penceresini A'daki gibi ayrı sayfaya alın.

### H1/M5 için cihaz test planı
Ayrıntılı adımlar §4'te: 3, 4, 5 ve 6. senaryolar. Her senaryoda şunları not edin:
1. Uygulama sesi ile TalkBack aynı anda konuştu mu?
2. Kritik talimat (adım, "evet ya da hayır", merdiven/asansör sorusu) tam duyuldu mu?
3. Pencere açılınca TalkBack odağı nereye gitti?
4. Telefon modeli, Android ve TalkBack sürümü, kulaklık/hoparlör.

---

## 4. Release sürümünde harita yüklenmemesi: inceleme ve plan

**Bu aşamada altyapıda değişiklik yapılmadı.**

### Neden yüklenmiyor
1. **Tasarım gereği:** Harita (seed) yalnızca derleme sırasında `--dart-define` olarak gömülüyor ve `runFieldSeedInDebug` release'te çalışmıyor ([lib/debug/field_seed.dart:1185-1196](lib/debug/field_seed.dart#L1185-L1196)). Release'te çalışması için **iki şart birlikte** gerekiyor: `--dart-define-from-file=build/field_seed.define.json` ve `--dart-define=FIELD_SEED_RELEASE=true`. Biri eksikse uygulama boş veritabanıyla açılıyor ("Kayıtlı yer yok").
2. **Belgedeki komut bozuk:** [docs/field_seed.md:111-112](docs/field_seed.md#L111-L112) ve [docs/PROJECT_OVERVIEW.md](docs/PROJECT_OVERVIEW.md) §3'teki komutlarda `tool\field_seed…` yolundaki `\f` bir **form-feed karakterine** dönüşmüş (`tool␌ield_seed_define.dart`). Kopyalanan komut dosyayı bulamaz ve define hiç verilmemiş olur.
3. **Belgeler çelişiyor:** PROJECT_OVERVIEW §11 "release sürümü haritayı alamaz" diyor; field_seed.md ve kod ise `FIELD_SEED_RELEASE` ile alabildiğini söylüyor. Ekip release'te denemiyor olabilir.
4. **Boyut sınırı yaklaşıyor:** v13 haritası (64 nokta, 28 UID) gzip + Base64 ile yaklaşık **4 300 karakter**. Sınır 6 000 (`maxFlutterDefineLength`, Windows komut satırı 8 191). Bir kat daha eklenirse aşılır.
5. **Release'te geliştirici menüsü yok** (`kDebugMode`): düzen, ekran tanıtımı ve dil release'te değiştirilemez. Kaydedilen ayarlar kalır.
6. **v12 verisi olan telefon** uygulama verisi temizlenmeden yeni anahtarları yüklemez (bilinen; yükleyici açık hata verir, yalnızca debug günlüğünde görünür).

### Plan
| Adım | Ne | Risk |
|---|---|---|
| 1 (hemen, kod yok) | Belgelerdeki bozuk komutu düzeltmek (`tool\field_seed_define.dart`, `build\field_seed.define.json`), PROJECT_OVERVIEW §11'i field_seed.md ile uyumlu yazmak, release APK için tek bir hazır komut/betik vermek | Yok |
| 2 (Aşama 2) | Haritayı **paketlenmiş JSON varlığı** (`assets/maps/a_blok.json`) olarak sürüm numarasıyla taşımak. Açılışta `rootBundle` ile okuyup sürüm yeniyse mevcut `applyFieldSeed` ile tek transaction'da yüklemek. Yükleyiciyi `lib/debug/` dışına almak. | Orta: UID'ler APK'ya girer (bugün de giriyor). Migration testleri (v12/v13 verisi) ve tekrar yükleme (aynı sürüm → değişiklik yok) testleri gerekir. |
| 3 (sonra) | Yönetici içe aktarma ekranı ya da sunucudan indirme | Yeni bağımlılık ve kapsam; şimdilik önerilmez |

**Öneri:** Saha testleri için 1. adım hemen yapılsın. Release'e geçişte 2. adım; define boyut sınırını ve Windows komut satırı sorununu da ortadan kaldırır.

---

## 5. Gerçek Android cihazda TalkBack test senaryoları

Hazırlık: TalkBack açık, telefonun yazı boyutu varsayılan; pilot haritalı debug APK; Batı giriş kartı yanınızda. Her senaryoda "beklenen" ile "olan"ı yazın.

1. **Açılış (TalkBack kapalı):** Uygulamayı açın. *Beklenen:* bir kez "Uygulama hazır. Konum kartını okutun ya da hedefi söyleyin." Hemen kart okutursanız bu cümle konumu kesmez.
2. **Açılış (TalkBack açık):** Uygulamayı açın, sağa kaydırarak ilerleyin. *Beklenen:* uygulama kendisi konuşmaz. Klasik düzende sıra: Hedefi söyle → NFC → başlık → Listeden hedef seç → Konumumu listeden seç → geliştirici düğmesi en son. B ve C düzenlerini geliştirici menüsünden seçip tekrarlayın: ilk öğe "Hedefi söyle", son öğe geliştirici düğmesi.
3. **Konuşma çakışması (H1):** "Hedefi söyle"ye iki kez dokunun, "P220" deyin. *Not edin:* TalkBack'in ipucu ile uygulamanın "Dinliyorum"/onay sorusu üst üste bindi mi, soru tam duyuldu mu?
4. **Onay ve seçim penceresi (M5):** "evet" deyin; merdiven/asansör sorusu gelsin. *Not edin:* TalkBack odağı nereye gitti (C düzeninde "Seçim ekranı" başlığına mı)? Geliştirici düğmesine ulaşılabiliyor mu (C'de ulaşılmamalı)?
5. **Adım ekranı:** "Merdiven ile git"e iki kez dokunun. *Beklenen sıra:* Adım ekranı → Sonraki adım → Önceki adım → Konuş → Neredeyim → Adım ekranını kapat → adım metni. "Sonraki adım" ile ilerleyin; mikrofon kendiliğinden açılmamalı.
6. **Merdiven sonrası:** Merdiven adımında "Sonraki"ye iki kez dokunun. *Beklenen:* konum "tahmini" olur. 1. kattaki ilk kartı okutunca doğrulanır. Talimatlar TalkBack'le çakışıp kayboldu mu?
7. **Büyük yazı:** Ayarlar → Ekran → Yazı boyutu en büyük (ve "Ekran boyutu" büyük). 2., 4. ve 5. senaryoları tekrarlayın. *Beklenen:* yazılar büyür, kesilmez. Klasik düzende "Hedefi söyle" TalkBack'le bulunabilir.
8. **Listeler:** Kart okutmadan "Listeden hedef seç" → bir oda seçin. *Beklenen:* "Önce bulunduğunuz yeri seçin" söylenir, konum listesi açılır. Bir yer seçince rota oradan başlar ve konum "tahmini" görünür. Sonra "Konumumu listeden seç" kartını ayrı deneyin.
9. **Hata geri bildirimi:** NFC'yi Ayarlar'dan kapatıp açılışı deneyin. *Beklenen:* "NFC kapalı…" söylenir. Kartı çok hızlı geçirip okuma hatası arayın: konum doğrulanmış görünmemeli.
10. **Dil (L3):** Telefonun dilini İngilizce yapın, uygulamayı Türkçe seçin. 2. ve 5. senaryoları tekrarlayın. *Beklenen:* TalkBack ve uygulama sesi Türkçe etiketleri **Türkçe telaffuzla** okur ("Hedefi söyle", "Neredeyim"); STT "P220", "evet", "merdiven"i anlar. Sonra geliştirici menüsünden İngilizce seçin: etiketler, uygulama sesi ve tanıma İngilizceye geçer.
11. **Ses paketi yok (L3):** Ayarlar → Metin okuma çıkışı'nda Türkçe ses verisini kaldırın (ya da Türkçe sesi olmayan bir motor seçin), uygulamayı açın. *Beklenen:* açılışta "Bu telefonda Türkçe konuşma sesi yüklü değil…" söylenir. Geliştirici menüsünde "Konuşma sesi (tr-TR): bu dilde ses yok" ya da "ses verisi indirilmemiş" görünür. Sesi yükleyip uygulamayı yeniden açınca uyarı kalkar. Samsung TTS ile Google TTS'i ayrı ayrı deneyin.
