# Erişilebilirlik ve Semantics Denetimi

**Proje:** Flutter_Blind_Navigation (Dijital Kampüs Asistanı)
**Denetlenen sürüm:** `feature/yeni-is`, commit `6ad6df7` (Prototip v13)
**Tarih:** 26 Aralık 2026
**Araçlar:** Flutter 3.50.3 / Dart 3.14.3, `flutter analyze`, `flutter test`, Flutter Accessibility Guideline API

> **Bu rapor yalnızca denetimdir.** Kaynak kodda hiçbir değişiklik yapılmadı.
> Ölçüm için geçici bir test dosyası (`test/_audit_tmp/`) yazıldı, çalıştırıldı
> ve silindi. Önerilen düzeltmeler onay bekliyor.

---

## İçindekiler

1. [Yöntem ve kanıt türleri](#1-yöntem-ve-kanıt-türleri)
2. [Özet](#2-özet)
3. [Ölçüm sonuçları](#3-ölçüm-sonuçları)
4. [Bulgular](#4-bulgular)
5. [Doğru yapılanlar](#5-doğru-yapılanlar)
6. [Senaryo değerlendirmesi (TalkBack / VoiceOver)](#6-senaryo-değerlendirmesi-talkback--voiceover)
7. [Ekran bazlı uyumluluk tablosu](#7-ekran-bazlı-uyumluluk-tablosu)
8. [Test altyapısının durumu](#8-test-altyapısının-durumu)
9. [Önceliklendirilmiş iyileştirme planı](#9-önceliklendirilmiş-iyileştirme-planı)
10. [Gerçek cihaz test checklist'i](#10-gerçek-cihaz-test-checklisti)
11. [Üretime hazır olma değerlendirmesi](#11-üretime-hazır-olma-değerlendirmesi)

---

## 1. Yöntem ve kanıt türleri

Her bulgunun yanında hangi tür kanıta dayandığı yazılıdır:

| Etiket | Anlamı |
|---|---|
| **[Ölçüldü]** | Flutter test ortamında çalıştırılarak ölçüldü (semantics ağacı, Guideline API, yazı boyutu). |
| **[Kod]** | Kaynak kod okunarak tespit edildi; çalıştırılmadı. |
| **[Cihazda doğrulanmalı]** | Davranış TalkBack/VoiceOver'ın kendisine veya ses donanımına bağlı; test ortamı bunu gösteremez. Gerçek cihazda doğrulanana kadar **çalışıyor sayılmamalı**. |

**Gerçek cihazda hiçbir test yapılmadı.** `docs/TEST_CHECKLIST.md` içindeki 93
maddenin hiçbiri işaretli değil. TalkBack maddeleri (6.13, 8.4, 9.9, 10.4,
11.11) de dahil.

**Ölçüm ortamı:** 360 × 640 dp telefon (küçük bir Android telefon),
`devicePixelRatio` 3,0, yazı ölçeği 1,0 ve 2,0 (Android'in en büyük yazı
ayarı %200). Pilot verisi (`tool/pilot_a_blok.json`, 64 nokta) ve sahte
TTS/STT/NFC kullanıldı. Yazı boyutu ölçümünde, test yazı tipi her harfi 1em
genişliğinde çizdiği için Flutter SDK'daki **Roboto** yüklendi. Böylece
değerler telefondakine yakın.

**Ölçülen akış:** Her düzende (A klasik, B büyük mikrofon, C dört düğme) ve
iki yazı boyutunda: ana ekran → kart okundu (Batı giriş) → "P220" (onay
sorusu) → "evet" (merdiven/asansör sorusu) → "merdiven" (adım ekranı). Ayrıca
hedef listesi ve konum listesi. Toplam **34 ekran durumu**.

**Önem seviyeleri:**

| Seviye | Ölçüt |
|---|---|
| **Critical** | Kullanıcının fiziksel güvenliğini etkileyebilir ya da ekran okuyucu kullanıcısının temel görevi (konum → hedef → yol tarifi) tamamen engellenir. |
| **High** | Temel görev yapılabilir ama ciddi zorlaşır, yanlış yönlendirir veya bir kullanıcı grubunu (ör. az gören) dışarıda bırakır. |
| **Medium** | Kafa karıştırır, zaman kaybettirir veya bağımsız devam etmeyi zorlaştırır. |
| **Low** | Küçük tutarsızlık, iyileştirme ya da yalnızca geliştirici ekranını etkiler. |

---

## 2. Özet

**Uygulamanın erişilebilirlik temeli güçlü.** Ölçülen 34 ekran durumunun
hepsi dört Flutter yönergesinden de geçti: Android 48 dp, iOS 44 pt, etiketli
dokunma hedefi ve WCAG AA metin kontrastı. 2 kat yazı boyutunda hiçbir ekran
taşmıyor. Her düğmenin Türkçe etiketi ve ipucu var. Mikrofonun TalkBack
etiketi dinlerken değişmiyor. Açılır pencereler arka planı ekran okuyucudan
gizliyor. Durumlar yalnızca renkle değil, simge ve metinle de veriliyor. Ses,
düğme ve titreşim birlikte alternatif etkileşim yolları sunuyor.

**Ancak üretime hazır değil.** Ana nedenler:

1. **iOS'ta uygulamanın çekirdek işlevi yok** (NFC kimliği okunmuyor, izin
   metinleri eksik). VoiceOver uyumluluğu bu yüzden şu an test bile
   edilemiyor. **(Critical, iOS)**
2. **Uygulamanın kendi sesi (TTS) ile TalkBack'in sesi arasında hiçbir
   eşgüdüm yok.** İkisi üst üste konuşabilir. Merdiven/asansör talimatı
   duyulmayabilir, mikrofon da TalkBack'i duyabilir. Cihazda hiç denenmedi.
   **(High; cihazda doğrulanırsa Critical)**
3. **TalkBack okuma sırası üç düzende de tasarlandığı gibi değil.** Kodun
   amacı odağın önce mikrofona gitmesi, ama klasik düzende mikrofon 4. sırada,
   B/C düzenlerinde ise ilk odak sürekli değişen durum şeridine düşüyor.
   **(High)**
4. **Büyük düğmelerdeki yazılar telefonun yazı boyutu ayarını yok sayıyor ve
   çok küçülüyor.** Adım ekranındaki "Neredeyim" yazısı 8 dp. **(High, az
   gören kullanıcılar)**

| Seviye | Sayı |
|---|---|
| Critical | 1 |
| High | 4 |
| Medium | 7 |
| Low | 8 |

---

## 3. Ölçüm sonuçları

### 3.1 Flutter Accessibility Guideline API [Ölçüldü]

| Yönerge | Denetlenen ekran durumu | Geçti | Kaldı |
|---|---|---|---|
| `androidTapTargetGuideline` (48 × 48 dp) | 34 | 34 | 0 |
| `iOSTapTargetGuideline` (44 × 44 pt) | 34 | 34 | 0 |
| `labeledTapTargetGuideline` (etiketsiz dokunulabilir öğe yok) | 34 | 34 | 0 |
| `textContrastGuideline` (WCAG AA, 4,5:1 / 3:1) | 34 | 34 | 0 |
| Taşma / yerleşim hatası (yazı 1x ve 2x) | 34 | 34 | 0 |

> Guideline API yalnızca **ekranda çizilmiş** öğeleri denetler. Klasik
> düzende 2x yazıda ekran dışında kalan öğeler hiç kurulmadığı için
> denetlenmedi (bkz. H3).

### 3.2 Renk kontrastı (tema renklerinden hesaplandı) [Ölçüldü]

| Çift | Oran | WCAG |
|---|---|---|
| Ana metin (`0F2027`) / zemin (`E3F6F7`) | 14,96 | AA ✓ AAA ✓ |
| İkincil metin (`41545A`) / zemin | 7,12 | AA ✓ AAA ✓ |
| Beyaz / petrol (`0B5566`), mavi düğmeler | 8,38 | AA ✓ AAA ✓ |
| Uyarı (`8A5A00`) / zemin, "Neredeyim" | 5,30 | AA ✓ |
| Hata (`B3261E`) / beyaz, "Hayır" | 6,54 | AA ✓ |
| Beyaz / başarı (`1B6E3A`), "Evet" | 6,29 | AA ✓ |
| Dinleme halkası (petrol) / açık halka (`BFE7EB`) | 6,32 | 1.4.11 ✓ |
| **Beyaz büyük düğme / zemin (`E3F6F7`)**, düğme kenarı | **1,12** | 1.4.11 ✗ (bkz. L1) |

### 3.3 Büyük düğmelerde görünen yazı boyutu (dp, Roboto, 360 × 640 dp) [Ölçüldü]

Asıl boyut: `BigButton` 28, `_TopBarButton` 24.

| Ekran | Yazı 1,0x | Yazı 1,3x | Yazı 2,0x |
|---|---|---|---|
| B: "Hedefi söyle" | 28,0 | 36,4 | 54,8 |
| B: "Tekrar et" | 28,0 | 33,2 | 33,4 |
| B: **"Listeden hedef seç"** | **15,9** | **15,9** | **16,0** |
| C: "Hedefi söyle" | 24,0 | 24,1 | 24,2 |
| C: **"Listeden hedef seç"** | **15,9** | **15,9** | **16,0** |
| Adım ekranı: "Önceki adım" / "Sonraki adım" | 22,7 / 21,4 | – | 22,9 / 21,6 |
| Adım ekranı: **"Kapat"** | **14,6** | – | 18,8 |
| Adım ekranı: **"Neredeyim"** | **8,1** | – | **10,4** |

### 3.4 Ölçülen TalkBack okuma sırası (sağa kaydırma) [Ölçüldü]

Ölçüm **debug derlemesiyle** yapıldı. Bina haritası şu an yalnızca debug
derlemesine yüklenebildiği için (`docs/PROJECT_OVERVIEW.md`, "The seed only
works in debug builds") sahada kullanılan derleme de budur.

| Ekran | Tasarlanan sıra (koddaki yorum) | Ölçülen sıra |
|---|---|---|
| A ana ekran, 1x | mikrofon → rota → NFC → başlık → liste | başlık → **debug düğmesi** → Manuel Konum Seç → **mikrofon (4.)** → duyulan metin → NFC kartı |
| A ana ekran, 2x | aynı | başlık → debug düğmesi → Manuel Konum Seç. **Mikrofon, NFC ve rota kartı semantics ağacında yok** |
| A onay sorusu, 1x | rota (soru) mikrofondan hemen sonra | başlık → … → mikrofon → NFC. **Soruyu içeren rota kartı ağaçta yok** (ekran dışı) |
| B ana ekran | mikrofon → düğmeler → durum şeridi | **durum şeridi** → **debug düğmesi** → mikrofon → Listeden hedef seç → Tekrar et |
| C ana ekran | mikrofon → Tekrar et → Neredeyim → liste → şerit | **durum şeridi** → **debug düğmesi** → mikrofon → Tekrar et → Neredeyim → liste |
| C seçim penceresi | – | Seçim ekranı → Vazgeç → soru → Hayır → Evet ✓ |
| Adım ekranı (3 düzen) | Sonraki → Önceki → Konuş → Neredeyim → Kapat → metin | Adım ekranı → **Sonraki → Önceki → Konuş → Neredeyim → Kapat → metin** ✓ |
| Hedef listesi | – | Geri → başlık → Konumumu listeden seç → Zemin kat → yerler ✓ |
| Konum listesi | – | Geri → başlık → Zemin kat → yerler ✓ |

Bu sıranın gerçek TalkBack'te aynı olduğu **cihazda doğrulanmalı**. Flutter'ın
gönderdiği gezinme sırası ile TalkBack'in uyguladığı sıra genelde aynıdır,
ama kaydırılabilir alanlarda farklılık olabilir.

### 3.5 Otomatik testler ve analiz [Ölçüldü]

- `flutter test`: **572 test geçti, 1 atlandı, 0 başarısız.**
- `flutter analyze`: 0 hata, 0 uyarı, 14 bilgi notu (Flutter 3.47'den beri
  `package:flutter/material.dart` kullanımdan kaldırılmış sayılıyor;
  erişilebilirlikle ilgisi yok).

---

## 4. Bulgular

### Critical

#### C1. iOS'ta çekirdek işlev yok; VoiceOver kullanıcısı uygulamayı kullanamaz

| | |
|---|---|
| **Kanıt** | [Kod] |
| **Dosya** | [lib/service/nfc_service.dart:189](lib/service/nfc_service.dart#L189) (`NfcTagAndroid.from(tag)`), [ios/Runner/Info.plist](ios/Runner/Info.plist) |
| **Etkilenen** | Tüm uygulama, iOS |
| **Açıklama** | NFC kart kimliği yalnızca `NfcTagAndroid` ile okunuyor; iOS'ta kimlik boş dönüyor, yani konum hiç bulunamaz. `Info.plist` içinde `NSMicrophoneUsageDescription`, `NSSpeechRecognitionUsageDescription` ve `NFCReaderUsageDescription` yok, NFC yeteneği (entitlement) de tanımlı değil. iOS, açıklaması olmayan bir izin istendiğinde uygulamayı kapatır. Bu durum `CLAUDE.md` ve `PROJECT_OVERVIEW.md` içinde "bilinen" olarak not edilmiş. |
| **Kullanıcıya etkisi** | iPhone kullanan görme engelli biri konumunu öğrenemez ve sesle hedef söyleyemez. VoiceOver ile denenecek bir akış yok. |
| **Önerilen çözüm** | iOS'ta `NfcTagIos`/`MiFare` kimliğini okuyan dal (platform kontrolü arkasında), `Info.plist` izin metinleri (Türkçe), Runner'a NFC Tag Reading yeteneği. iOS'ta NFC okuma kullanıcı başlatmalı bir oturumdur (sistem penceresi açılır), bu yüzden "kart okut" akışı iOS için ayrıca tasarlanmalı. |
| **Doğrulama** | Gerçek iPhone'da VoiceOver açıkken: izin istekleri, kart okutma, sesli hedef. Bölüm 10.3. |

> Not: iOS sürümü "daha sonra" hedefi olduğu için bu madde yalnızca **iOS için
> engelleyici**. Android sürümünü engellemez.

### High

#### H1. Uygulamanın sesi (TTS) ile TalkBack'in sesi arasında eşgüdüm yok

| | |
|---|---|
| **Kanıt** | [Kod] + [Cihazda doğrulanmalı] |
| **Dosya** | [lib/modules/home/home_controller.dart:222-228](lib/modules/home/home_controller.dart#L222-L228), [home_controller.dart:491-494](lib/modules/home/home_controller.dart#L491-L494), [home_controller.dart:2023-2045](lib/modules/home/home_controller.dart#L2023-L2045), [lib/service/tts_service.dart:67-72](lib/service/tts_service.dart#L67-L72) |
| **Etkilenen** | Tüm sesli yönlendirme, özellikle adım ekranı ve kat değişimi |
| **Açıklama** | Uygulama talimatları `flutter_tts` ile kendi sesinden okuyor. TalkBack açıkken de aynı şekilde devam ediyor (`PROJECT_OVERVIEW.md`: "The app speaks with its own voice even when TalkBack is on. This needs feedback from real TalkBack users."). Uygulamanın TalkBack'in konuşup konuşmadığını bilme yolu yok. Tek önlem, mikrofonun TalkBack açıkken **sabit 0,8 sn** gecikmeyle açılması. Kullanıcı adım ekranında bir talimat sürerken parmağını kaydırırsa, TalkBack yeni öğeyi (etiket + uzun ipucu, bkz. L5) aynı anda okur. Android'de TalkBack'in "ses kısma" (audio ducking) özelliği açıksa uygulamanın sesi TalkBack konuşurken kısılabilir. Uygulama `SemanticsService.announce` kullanmıyor. |
| **Kullanıcıya etkisi** | İki ses üst üste gelince talimat anlaşılmayabilir. **Merdiven veya asansör talimatı kaçarsa fiziksel risk oluşur.** Mikrofon açıkken TalkBack konuşursa uygulama TalkBack'in sözlerini komut ya da hedef sanabilir. |
| **Önerilen çözüm** | 1) Önce cihaz testi (Bölüm 10.2-C): ne zaman çakıştığı ölçülmeli. 2) Seçenekler (birlikte değerlendirilmeli): (a) TalkBack açıkken kritik talimatları (kat değişimi, merdiven) TalkBack'in kuyruğuna `SemanticsService.announce` ile vermek. Not: Android 16, `announceForAccessibility`'yi kullanımdan kaldırdı, bu yol uzun vadeli değil. (b) Uygulama sesini koruyup TalkBack ipuçlarını kısaltmak (L5) ve adım ekranında odak değiştirmeyi gerektirmeyen tasarımı sürdürmek. (c) `flutter_tts` ses kanalını (Android `AudioAttributes`) erişilebilirlik ya da navigasyon kullanımına ayarlamayı incelemek; TalkBack'in ses kısma davranışı bu ayara bağlıdır. (d) Kullanıcı ayarı: "Talimatları TalkBack okusun / uygulama okusun". 3) Sabit 0,8 sn yerine en azından ipucu uzunluğuna göre bekleme. |
| **Doğrulama** | Bölüm 10.2-C. Cihazda çakışma görülürse önem seviyesi **Critical**'a yükseltilmeli. |

#### H2. B ve C düzenlerinde ilk TalkBack odağı, sürekli değişen durum şeridine düşüyor

| | |
|---|---|
| **Kanıt** | [Ölçüldü] (sıra) + [Cihazda doğrulanmalı] (yeniden okuma) |
| **Dosya** | [lib/modules/home/home_page.dart:79-80](lib/modules/home/home_page.dart#L79-L80), [lib/modules/home/home_layouts.dart:568-586](lib/modules/home/home_layouts.dart#L568-L586), [home_layouts.dart:628-631](lib/modules/home/home_layouts.dart#L628-L631), [home_layouts.dart:471-475](lib/modules/home/home_layouts.dart#L471-L475) |
| **Etkilenen** | `BigMicLayout`, `QuadrantLayout`, `StatusStrip` |
| **Açıklama** | Kod sırayı mikrofon (0) → düğmeler (1…) → durum şeridi (son) olarak tanımlıyor. Ama sağ üstteki debug düğmesinin (`_DebugButton`) okuma sırası anahtarı (`sortKey`) yok. Flutter, sıra anahtarı olmayan bir kardeşte sıralama grubunu bölüyor: ekrandaki yer sırasına göre şerit tek başına bir gruba düşüyor ve en başa geçiyor. Ölçülen sıra: **şerit → debug düğmesi → mikrofon**. Debug düğmesi yalnızca debug derlemesinde var, ama bina haritası da şu an yalnızca debug derlemesine yüklenebiliyor. Yani sahadaki derleme budur. Ekip `PROJECT_OVERVIEW.md` içinde "TalkBack odaktaki öğenin etiketi değişince onu yeniden okur" diye not etmiş. Şeridin etiketi her konum, rota ve dinleme değişiminde değişiyor. |
| **Kullanıcıya etkisi** | TalkBack odağı şeritte dururken uygulama her durumu kendi sesiyle söylerken TalkBack de aynı metni okuyabilir (H1'i ağırlaştırır). Kullanıcı mikrofona ulaşmak için önce şeridi ve "Paket test ekranı (geliştirici)" düğmesini geçmek zorunda. |
| **Önerilen çözüm** | Debug düğmesine en sonda okunacak bir sıra anahtarı vermek (`Semantics(sortKey: OrdinalSortKey(100), child: _DebugButton())`) ya da debug düğmesini saha derlemesinden kaldırmak (ör. uzun basma ile açılan gizli giriş). Sıra için kalıcı bir test eklemek (Bölüm 8). |
| **Doğrulama** | Otomatik: semantics gezinme sırası testi. Cihazda: Bölüm 10.2-A. |

#### H3. Klasik düzende (varsayılan) okuma sırası çalışmıyor; büyük yazıda mikrofon ekran okuyucuya görünmüyor

| | |
|---|---|
| **Kanıt** | [Ölçüldü] |
| **Dosya** | [lib/modules/home/home_page.dart:105-117](lib/modules/home/home_page.dart#L105-L117), [home_page.dart:139-152](lib/modules/home/home_page.dart#L139-L152) |
| **Etkilenen** | `_ClassicBody` (varsayılan düzen, `HomeLayout.classic`) |
| **Açıklama** | `_Ordered` ile verilen sıra anahtarları etkisiz kalıyor. `ListView` her öğeyi kendi anlamsal düğümüne sarıyor, bu yüzden sıra anahtarı kardeşi olmayan bir düğümün içinde kalıyor (semantics ağacı dökülerek doğrulandı). Sıra her zaman yukarıdan aşağıya. Ayrıca `ListView` ekran dışındaki öğeleri kurmuyor: 2x yazıda mikrofon, NFC kartı ve rota kartı semantics ağacında hiç yok. Onay sorusu sırasında soruyu içeren rota kartı 1x yazıda bile ağaçta yok. |
| **Kullanıcıya etkisi** | Uygulama açılınca TalkBack odağı mikrofonda değil, başlıkta. Kullanıcı mikrofona ulaşmak için 3 öğe geçmek zorunda. Büyük yazı kullanan biri ekranı kaydırmadan mikrofona ve soruya ulaşamaz. Sesli akış (uygulamanın soruyu kendisi okuması) bunu kısmen telafi ediyor. |
| **Önerilen çözüm** | `ListView` yerine `SingleChildScrollView` + `Column` (içerik kısa; tüm öğeler her zaman kurulur ve sıra anahtarları aynı düzeyde kardeş olur). Ya da `ListView(addSemanticIndexes: false)` ile birlikte sıra anahtarlarının öğe düzeyine taşınması. `home_page.dart:20-25` içindeki yorum da güncellenmeli. |
| **Doğrulama** | Otomatik: 1x ve 2x yazıda ilk öğenin "Hedefi söyle" olduğunu doğrulayan semantics testi. Cihazda: Bölüm 10.2-A. |

#### H4. Büyük düğme yazıları küçülüyor ve telefonun yazı boyutu ayarına uymuyor

| | |
|---|---|
| **Kanıt** | [Ölçüldü] (Bölüm 3.3) |
| **Dosya** | [lib/modules/home/home_layouts.dart:83-108](lib/modules/home/home_layouts.dart#L83-L108) (`BigButton`), [home_layouts.dart:157](lib/modules/home/home_layouts.dart#L157) (`_TopBarButton`) |
| **Etkilenen** | Adım ekranı (Kapat, Neredeyim, Önceki, Sonraki), B/C düzenleri, seçim düğmeleri |
| **Açıklama** | `FittedBox(fit: BoxFit.scaleDown)` simgeyi ve yazıyı tek parça halinde düğmeye sığdırıyor. Yazı satıra sarılmadığı için uzun etiketler küçülüyor. Telefonun yazı boyutunu artırmak da etkisiz kalıyor, çünkü büyüyen yazı yine geri küçültülüyor. Adım ekranındaki "Neredeyim" 1x'te **8,1 dp**, "Kapat" 14,6 dp, "Listeden hedef seç" her ölçekte ~16 dp. WCAG 1.4.4 (Metni yeniden boyutlandırma) bu düğmeler için karşılanmıyor. |
| **Kullanıcıya etkisi** | Tamamen görmeyen TalkBack kullanıcısı etkilenmez. **Az gören kullanıcı** adım ekranındaki "Neredeyim" düğmesinin ne olduğunu okuyamaz, yazı büyütmek de işe yaramaz. Gören yardımcı da zorlanır. |
| **Önerilen çözüm** | Yazının kelime bölmeden satıra sarılması (düğme genişliğine sabitlenmiş bir `SizedBox` içinde), yazının yalnızca en uzun kelime sığmıyorsa küçültülmesi, alan darsa önce simgenin küçültülmesi. `FittedBox` en son çare olarak kalabilir. Üst sıradaki "Neredeyim" için simgenin metnin üstüne alınması ya da kısaltılması. |
| **Doğrulama** | Otomatik: Roboto yüklenerek görünen yazı boyutu testi (1x'te ≥ 20 dp, 2x'te küçülmüyor). Cihazda: Bölüm 10.2-F. |

### Medium

#### M1. "Listeden hedef seç" ipucu TalkBack kullanıcısına yanlış etkileşimi anlatıyor

| | |
|---|---|
| **Kanıt** | [Kod] |
| **Dosya** | [lib/l10n/strings_tr.dart:611-613](lib/l10n/strings_tr.dart#L611-L613), [lib/l10n/strings_en.dart:625-627](lib/l10n/strings_en.dart#L625-L627), davranış: [lib/modules/home/place_picker_page.dart:136-144](lib/modules/home/place_picker_page.dart#L136-L144) |
| **Etkilenen** | B/C düzenlerindeki "Listeden hedef seç" düğmesi |
| **Açıklama** | İpucu "bir yere dokununca adı okunur, seçmek için ona yeniden dokunun" diyor. TalkBack ipucunu yalnızca TalkBack kullanıcısına okur. Oysa TalkBack açıkken (`screenReaderOn()`) çift dokunuş yeri **doğrudan seçiyor**. İki dokunuş davranışı yalnızca TalkBack kapalıyken geçerli. |
| **Kullanıcıya etkisi** | TalkBack kullanıcısı "yeniden dokunmayı" bekleyerek bir yeri yanlışlıkla seçebilir ya da listede ikinci kez çift dokunarak tekrar seçim yapmaya çalışabilir. |
| **Önerilen çözüm** | İpucunu TalkBack açıkken yalnızca "Gidilecek yerlerin listesini açar." olacak şekilde ayırmak (`screenReaderOn()` durumuna göre iki metin). |
| **Doğrulama** | Birim testi: `screenReaderOn = () => true` iken ipucu metni. Cihazda: Bölüm 10.2-B. |

#### M2. Klasik düzendeki "Manuel Konum Seç" düğmesi aslında hedef seçtiriyor

| | |
|---|---|
| **Kanıt** | [Ölçüldü] (etiket) + [Kod] (davranış) |
| **Dosya** | [lib/l10n/strings_tr.dart:451](lib/l10n/strings_tr.dart#L451), [lib/modules/home/home_page.dart:195-212](lib/modules/home/home_page.dart#L195-L212) |
| **Etkilenen** | Klasik ana ekran |
| **Açıklama** | TalkBack "Manuel Konum Seç" okuyor, ipucu ise "gitmek istediğiniz yeri seçin" diyor. v12'den beri gerçek konum seçimi listenin içindeki "Konumumu listeden seç" satırında. Ad gereksinim belgesinden kalma (`PROJECT_OVERVIEW.md`). İngilizce karşılığı "Choose a place manually" daha doğru. |
| **Kullanıcıya etkisi** | Kullanıcı bu düğmeyle konumunu seçtiğini sanabilir. Seçtiği yer başlangıç noktası değil hedef olur ve yanlış yöne gönderilir. |
| **Önerilen çözüm** | Etiketi "Listeden hedef seç" yapmak (B/C ile aynı) ya da gereksinim belgesi değişmeyecekse ipucunu başa alıp "Hedef listesi" demek. Ekip kararı gerektirir. |
| **Doğrulama** | Cihazda: Bölüm 10.2-B. |

#### M3. Bazı hatalar sessiz: kullanıcı sonuç alamadığını anlamaz

| | |
|---|---|
| **Kanıt** | [Kod] |
| **Dosya** | [lib/modules/home/home_controller.dart:556-562](lib/modules/home/home_controller.dart#L556-L562), [lib/modules/home/place_picker_page.dart:94-99](lib/modules/home/place_picker_page.dart#L94-L99) |
| **Etkilenen** | NFC okuma, hedef ve konum listesi |
| **Açıklama** | (a) Kart okunduktan sonra veritabanı sorgusu hata verirse durum `LocationStatus.error` olur ama **ne konuşma ne titreşim** var. Üstelik `currentNode` önceden `null` yapıldığı için yolculuk sırasında bilinen konum da kaybolur. (b) Liste yüklenemezse ya da boşsa mesaj yalnızca ekranda gösteriliyor, seslendirilmiyor. |
| **Kullanıcıya etkisi** | TalkBack kullanmayan, yalnızca sese güvenen kullanıcı kart okuttuğunda ya da listeyi açtığında sessizlikle karşılaşır ve beklemeye devam eder. |
| **Önerilen çözüm** | Hata durumlarında `l10n.locDbError` / `placesError` / `noPlaces` metinlerini `_say` ile söylemek ve `HapticCue.tagUnknown` benzeri bir titreşim vermek. TalkBack açıkken liste hatasını odaklanabilir ilk öğe yapmak. |
| **Doğrulama** | Birim testi: sahte veritabanı hata attığında `tts.spoken` içinde hata metni. |

#### M4. Arka arkaya gelen mesajlar birbirini kesebilir ya da TalkBack'le çakışabilir

| | |
|---|---|
| **Kanıt** | [Kod] + [Cihazda doğrulanmalı] |
| **Dosya** | [lib/modules/home/home_layouts.dart:27-33](lib/modules/home/home_layouts.dart#L27-L33), [lib/modules/home/place_picker_page.dart:42-51](lib/modules/home/place_picker_page.dart#L42-L51), [lib/service/tts_service.dart:67-72](lib/service/tts_service.dart#L67-L72) |
| **Etkilenen** | Hedef seçildikten sonra açılan konum listesi |
| **Açıklama** | Konum bilinmiyorsa `openPlacePicker` "Önce bulunduğunuz yeri seçin." der ve hemen konum listesini açar. TalkBack kapalıysa listenin tanıtımı (`listIntro`) gelir. Her `speak` önce `stop` çağırdığı için ilk cümle yarıda kesilebilir. TalkBack açıksa tanıtım okunmaz, ama ilk cümle TalkBack'in yeni sayfayı ve ilk öğeyi okumasıyla üst üste gelir. Genel kural olarak her yeni mesaj öncekini keser. Bu bilinçli bir tasarım (en yeni bilgi önemli), ama kritik talimatın yerini önemsiz bir mesajın almadığı doğrulanmalı. |
| **Kullanıcıya etkisi** | Kullanıcı neden ikinci bir liste açıldığını duymayabilir. |
| **Önerilen çözüm** | "Önce bulunduğunuz yeri seçin" cümlesini konum listesinin tanıtımına eklemek (tek konuşma). TalkBack açıkken bunu sayfa başlığında vermek ("Bulunduğunuz yeri seçin" zaten başlık). |
| **Doğrulama** | Cihazda: Bölüm 10.2-B ve C. |

#### M5. Açılır pencerelerde odak yönetimi yok

| | |
|---|---|
| **Kanıt** | [Kod] + [Cihazda doğrulanmalı] |
| **Dosya** | [lib/modules/home/home_page.dart:79-83](lib/modules/home/home_page.dart#L79-L83), [lib/modules/home/home_layouts.dart:165-195](lib/modules/home/home_layouts.dart#L165-L195) |
| **Etkilenen** | `StepPanel`, `ChoicePanel` |
| **Açıklama** | Adım ekranı ve seçim penceresi, kullanıcı bir şeye dokunmadan (ör. "evet" dendikten sonra) `Stack` içinde açılıp kapanıyor. Kodda `FocusNode`, `autofocus` ya da `SemanticsService` yok. TalkBack'in o anda odakta olan öğe kaybolunca odağı nereye taşıdığı Flutter'ın ve TalkBack'in varsayılan davranışına kalmış. Adım ekranı kapanınca odağın "Adım ekranını aç" düğmesine dönüp dönmediği bilinmiyor. `BlockSemantics` arka planı doğru şekilde gizliyor ([Ölçüldü]: pencere açıkken arka plandaki öğeler sırada yok). |
| **Kullanıcıya etkisi** | Odak beklenmedik bir yere giderse kullanıcı "Sonraki adım"ı bulmak için ekranı taramak zorunda kalır. Kayıp hissi oluşur. |
| **Önerilen çözüm** | Önce cihazda gözlemlemek. Sorun varsa pencere açılınca "Sonraki adım"a (seçim penceresinde soruya) erişilebilirlik odağı vermek (`Semantics` + `FocusNode`/`requestFocus` ya da `SemanticsService.sendAnnouncement`). |
| **Doğrulama** | Cihazda: Bölüm 10.2-D. |

#### M6. TalkBack kullanılmadığında uygulama sessiz açılıyor

| | |
|---|---|
| **Kanıt** | [Kod] |
| **Dosya** | [lib/modules/home/home_controller.dart:430-437](lib/modules/home/home_controller.dart#L430-L437) |
| **Etkilenen** | Uygulama açılışı |
| **Açıklama** | NFC açıksa açılışta hiçbir şey söylenmiyor. Yalnızca NFC kapalıysa ya da yoksa uyarı veriliyor. TalkBack açıkken TalkBack ilk öğeyi okuyor (B/C'de durum şeridi "Konum bilinmiyor: en yakın kartı okutun…", ki bu iyi bir yönlendirme). TalkBack'siz kullanıcı uygulamanın hazır olduğunu ve ne yapacağını duymuyor. |
| **Kullanıcıya etkisi** | Yalnızca sese güvenen kullanıcı uygulamanın açılıp açılmadığını bilemez. |
| **Önerilen çözüm** | TalkBack kapalıyken kısa bir hazır mesajı ("Hazır. Kart okutun ya da hedefi söyleyin."). `ScreenDescription` ayarına bağlanabilir. |
| **Doğrulama** | Birim testi: açılışta `tts.spoken`. Cihazda: Bölüm 10.2-A. |

#### M7. Erişilebilirlik için otomatik test kapsamı dar

| | |
|---|---|
| **Kanıt** | [Ölçüldü] |
| **Dosya** | [test/modules/home_page_test.dart:100-101](test/modules/home_page_test.dart#L100-L101), [test/modules/manual_destination_test.dart:215-216](test/modules/manual_destination_test.dart#L215-L216) |
| **Etkilenen** | Test altyapısı |
| **Açıklama** | Guideline API yalnızca iki ekranda (klasik ana ekran ve hedef listesi) ve iki yönergeyle (Android dokunma alanı, etiket) çalışıyor. `textContrastGuideline`, `iOSTapTargetGuideline`, B/C düzenleri, adım ekranı, seçim penceresi, konum listesi ve büyük yazı denetlenmiyor. Okuma sırasını doğrulayan test yok. H2 ve H3 bu yüzden fark edilmedi. |
| **Kullanıcıya etkisi** | Dolaylı: gelecekteki değişiklikler erişilebilirliği fark edilmeden bozabilir. |
| **Önerilen çözüm** | Bölüm 8'deki denetim testi. Bu raporun ölçümleri hazır bir şablon. |
| **Doğrulama** | CI'da `flutter test`. |

### Low

| # | Sorun | Dosya | Etki | Öneri | Kanıt |
|---|---|---|---|---|---|
| **L1** | Beyaz büyük düğmelerin ("Önceki adım", "Tekrar et", "Neredeyim", "Hayır") açık zemin üzerindeki kenar kontrastı **1,12:1** (WCAG 1.4.11 3:1 ister). Düğmeyi içindeki yazı ve simge tanıtıyor, kenar görünmüyor. | [home_layouts.dart:74-76](lib/modules/home/home_layouts.dart#L74-L76) | Az gören kullanıcı dokunulacak alanın sınırını göremez. | Beyaz düğmelere petrol renginde 2 dp kenarlık. | [Ölçüldü] |
| **L2** | "NFC kapalı: Ayarlar'dan açın" metni koda Türkçe olarak yazılmış; İngilizce modda da Türkçe görünür (CLAUDE.md kuralına aykırı). | [home_page.dart:549](lib/modules/home/home_page.dart#L549), [home_layouts.dart:463](lib/modules/home/home_layouts.dart#L463) | İngilizce kullanıcı ve İngilizce TalkBack sesi bu satırı yanlış okur. | `l10n` içine taşımak. | [Kod] |
| **L3** | `MaterialApp` için `locale` / `supportedLocales` / `flutter_localizations` tanımlı değil. | [main.dart:55-62](lib/main.dart#L55-L62) | Uygulama dili geliştirici menüsünden telefon dilinden farklı seçilirse TalkBack etiketleri telefonun dilindeki sesle okuyabilir. Flutter'ın kendi metinleri İngilizce kalır. | `locale: L10n.language.locale` ve `flutter_localizations` delegeleri. | [Kod] + [Cihazda doğrulanmalı] |
| **L4** | Merdiven/asansör düğmesinin ipucu noktanın adını `shortPlaceName` kullanmadan okuyor (CLAUDE.md: her seslendirilen ad `shortPlaceName`'den geçmeli). | [home_page.dart:511](lib/modules/home/home_page.dart#L511) | Tutarsız ya da uzun ad okunabilir. | `shortPlaceName(option.here.name)`. | [Kod] |
| **L5** | İpuçları uzun ve "Dokunun." diye başlıyor ("Konuş" ipucu ~150 karakter). TalkBack her odakta ipucunu okur ve kendi "etkinleştirmek için iki kez dokunun" cümlesini de ekler. | [strings_tr.dart:470-476](lib/l10n/strings_tr.dart#L470-L476), [strings_tr.dart:567-570](lib/l10n/strings_tr.dart#L567-L570) | Uzun konuşma H1'deki çakışma süresini uzatır. "Dokunun" TalkBack'te tek dokunuşla karışır. | İpuçlarını kısaltmak, "Dokunun." yerine eylemi anlatmak ("Mikrofonu açar."). | [Kod] |
| **L6** | Klasik ekranın yorumu (`home_page.dart:20-25`) gerçek davranışla uyuşmuyor (bkz. H3). | [home_page.dart:20-25](lib/modules/home/home_page.dart#L20-L25) | Geliştiriciyi yanıltır. | H3 düzeltilince güncellemek. | [Kod] |
| **L7** | Geliştirici ekranı: bir `TextField` yalnızca `hintText` taşıyor (yazınca etiket kaybolur). Graf haritası (`CustomPaint`) noktaları ekran okuyucuya kapalı; yalnızca genel bir etiket var. | [basic_test_page.dart:33-38](lib/modules/test_page/basic_test_page.dart#L33-L38), [graph_map_page.dart:145-161](lib/modules/test_page/graph_map_page.dart#L145-L161) | Yalnızca geliştiriciler. Görme engelli kullanıcı bu ekranlara ulaşmaz. | `labelText`; harita için nokta listesi zaten var (`graph_listing`). | [Kod] |
| **L8** | Tahmini konum (merdivenle ya da listeden seçilmiş) klasik ekranda merdiven simgesiyle gösteriliyor. | [home_page.dart:587-591](lib/modules/home/home_page.dart#L587-L591) | Yalnızca görsel. Metin doğru ("Tahmini konum… İlk kart okununca doğrulanır."). | Nötr bir simge (`Icons.location_searching`). | [Kod] |

---

## 5. Doğru yapılanlar

Bunlar korunmalı; düzeltmeler bunları bozmamalı.

- **Her etkileşimli öğe etiketli** ([Ölçüldü], `labeledTapTargetGuideline` 34/34): `BigButton`, `_TopBarButton`, `MicButton`, liste satırları, geri düğmesi (`tooltip: l10n.back`), yükleme göstergesi (`semanticsLabel: l10n.loadingPlaces`).
- **Mikrofonun TalkBack etiketi dinlerken değişmiyor** ([home_page.dart:282-290](lib/modules/home/home_page.dart#L282-L290)): odaktaki öğenin yeniden okunup mikrofona girmesini önlüyor.
- **`excludeSemantics: true`** ile simge ve iç metinler tekrar okunmuyor. Her düğme tek bir anlamlı düğüm.
- **Açılır pencereler `BlockSemantics` kullanıyor** ([home_layouts.dart:172](lib/modules/home/home_layouts.dart#L172)): pencere açıkken arka plana ulaşılamıyor ([Ölçüldü]).
- **Adım ekranının okuma sırası doğru** ([Ölçüldü]): Sonraki → Önceki → Konuş → Neredeyim → Kapat → metin.
- **Bilinçli olarak canlı bölge (liveRegion) kullanılmıyor** ([home_page.dart:30-32](lib/modules/home/home_page.dart#L30-L32)): uygulamanın sesiyle TalkBack'in çakışmasını azaltıyor.
- **Durum yalnızca renkle verilmiyor** (`_StatusRow`: simge + metin).
- **Metin kontrastı AAA düzeyine yakın** (en düşüğü 5,30:1).
- **Dokunma alanları çok büyük**: adım ekranındaki düğmeler ekranın yarısı.
- **Alternatif etkileşim yolları**: ses komutu, büyük düğmeler, klasik ekranda boş yere çift dokunma, titreşim kodları (`HapticCue`), "Tekrar et", "Neredeyim".
- **Hedef listesi TalkBack'e göre davranıyor**: TalkBack kapalıyken iki dokunuş (önce adı okur), açıkken çift dokunuş doğrudan seçer. Liste tanıtımı TalkBack açıkken okunmuyor.
- **Mikrofon kendi sesini duymasın diye önlemler**: `speakAndWait` konuşmanın başlamasını ve bitmesini bekliyor, ardından 0,5 sn yankı payı bırakıyor.
- **Başlıklar `header: true`** (ekran başlığı, "Rota", "NFC ile konum", kat başlıkları): TalkBack'in başlıklar arasında gezinme özelliği çalışır.
- **Ekran açık kalıyor** (`ScreenAwake`): Android'de NFC yalnızca ekran açıkken okunduğu için önemli.
- **Türkçe seslendirme**: TTS/STT dil ayarı uygulama diliyle birlikte değişiyor; adlar `shortPlaceName` ile unvansız okunuyor.

---

## 6. Senaryo değerlendirmesi (TalkBack / VoiceOver)

"Kod" sütunu kaynak koda göre beklenen durumu gösterir. "Cihaz" sütunu
gerçek cihazda **denenmediği** için hepsi boştur.

| Senaryo | Kod / ölçüm (Android, TalkBack) | Cihaz (TalkBack) | iOS (VoiceOver) |
|---|---|---|---|
| Ekranı görmeden uygulamaya girmek | Giriş ekranı yok. Uygulama açılınca NFC taraması kendiliğinden başlar. TalkBack'siz açılış sessiz (M6). | ☐ Denenmedi | ✗ Çekirdek işlev yok (C1) |
| Tüm öğelere ekran okuyucu hareketleriyle ulaşmak | Her öğe etiketli ve ulaşılabilir. Sıra tasarlanandan farklı (H2, H3). Klasik düzende 2x yazıda kaydırma gerekli. | ☐ | ✗ |
| Hedef oda seçmek | Sesle (onaylı) ya da listeden (onaysız). İpucu yanlış (M1), "Manuel Konum Seç" adı yanıltıcı (M2). | ☐ | ✗ |
| NFC etiketini okutmak | Tarama otomatik. Okununca titreşim ve konum sesle söyleniyor. Veritabanı hatası sessiz (M3). | ☐ | ✗ (kimlik okunmuyor) |
| Navigasyonu başlatmak / durdurmak / iptal etmek | Başlat: onay "evet". Durdur: "Kapat" (yolculuk sürer). İptal: sesli komut ya da C'de "Vazgeç". Adım ekranında iptal için özel bir düğme yok; "Konuş" ile komut gerekiyor. | ☐ | ✗ |
| Merdiven / asansör seçeneklerini anlamak | Soru sesle soruluyor, büyük "Merdiven"/"Asansör" düğmeleri ve mesafe var ([Ölçüldü] sıra doğru). | ☐ | ✗ |
| Kat değişikliğini algılamak | Kartsız: "Sonraki adım"/"tamam" ile tahmini konum. Talimatın TalkBack'le çakışmadan duyulması kritik (H1). | ☐ | ✗ |
| Hatadan sonra bağımsız devam etmek | "Neredeyim" (son kart, adım, en yakın kartlar), "Tekrar et", yeni kart okutma. Sessiz hatalar (M3). | ☐ | ✗ |
| Tüm temel işlevleri görsel yardım almadan kullanmak | Tasarım buna uygun. Doğrulama gerçek bir görme engelli kullanıcıyla yapılmalı. | ☐ | ✗ |

**TalkBack uyumluluk durumu:** Statik ve test ortamı ölçümlerine göre
**kısmen uyumlu**. Etiketler, rol bilgileri, dokunma alanları ve kontrast
iyi. Okuma sırası ve ses çakışması sorunlu. **Gerçek cihazda doğrulanmadı.**

**VoiceOver uyumluluk durumu:** **Değerlendirilemiyor.** iOS'ta NFC kimliği
okunmuyor ve izin metinleri eksik (C1). Semantics kodu platformdan bağımsız
olduğu için etiketlerin VoiceOver'da da okunması beklenir. VoiceOver'ın kendine
özgü hareketleri (rotor, iki parmakla ovma = geri, sihirli dokunuş) ve
`accessibleNavigation` bayrağının VoiceOver'daki davranışı ise denenmedi.

---

## 7. Ekran bazlı uyumluluk tablosu

✓ uyumlu (ölçüldü) · ⚠ sorunlu · ✗ uyumsuz · ? cihazda doğrulanmalı

| Ekran / bileşen | Etiketler | Dokunma alanı | Kontrast | Okuma sırası | Büyük yazı | Odak yönetimi | Ses çakışması | Bulgular |
|---|---|---|---|---|---|---|---|---|
| A: Klasik ana ekran (varsayılan) | ✓ | ✓ | ✓ | ✗ | ⚠ (kaydırma gerekli) | ? | ? | H3, M2, M6, L2, L6 |
| B: Büyük mikrofon | ✓ | ✓ | ✓ | ⚠ (debug derleme) | ⚠ | ? | ⚠ | H2, H4, M1 |
| C: Dört düğme | ✓ | ✓ | ✓ | ⚠ (debug derleme) | ⚠ | ? | ⚠ | H2, H4, M1 |
| Durum şeridi (B/C) | ✓ | – | ✓ | ⚠ (ilk odak) | ✓ | – | ⚠ (sık değişen etiket) | H2 |
| Adım ekranı | ✓ | ✓ | ✓ / L1 | ✓ | ✗ ("Neredeyim" 8 dp) | ? | ? | H1, H4, M5, L1 |
| Seçim penceresi (C) | ✓ | ✓ | ✓ | ✓ | ⚠ | ? | ? | M5 |
| Merdiven/asansör düğmeleri | ✓ | ✓ | ✓ | ✓ | ⚠ | – | ? | L4 |
| Hedef listesi | ✓ | ✓ | ✓ | ✓ | ✓ | ? | ⚠ | M1, M3, M4 |
| Konum listesi | ✓ | ✓ | ✓ | ✓ | ✓ | ? | ⚠ | M3, M4 |
| NFC durum kartı (A) | ✓ | ✓ | ✓ | ⚠ | ✓ | – | – | M3, L2, L8 |
| Yükleme göstergesi | ✓ | – | – | ✓ | – | – | – | – |
| Hata/uyarı mesajları | ✓ (metin) | – | ✓ | ✓ | ✓ | – | ⚠ (bazıları sessiz) | M3 |
| Geliştirici ekranları | ⚠ | – | – | – | – | – | – | L7 (kullanıcıya kapalı) |
| iOS (tüm uygulama) | ? | ✓ (44 pt ölçüldü) | ✓ | ? | ? | ? | ? | **C1** |

> Uygulamada iletişim kutusu (`AlertDialog`), `SnackBar` ve kullanıcıya açık
> metin giriş alanı yok. Bottom sheet yalnızca geliştirici haritasında.
> Kullanıcıya gösterilen bir harita bileşeni yok; rota metin ve ses olarak
> veriliyor.

---

## 8. Test altyapısının durumu

| Test türü | Durum | Ayrıntı |
|---|---|---|
| Flutter Semantics testleri | ⚠ Kısmi | 5 dosyada `ensureSemantics` / `bySemanticsLabel` / `matchesSemantics` var: mikrofon etiketi, adım ekranı düğmeleri, sabit etiket. Okuma sırası testi yok. |
| Widget accessibility testleri | ⚠ Kısmi | 2x yazıda taşma yalnızca klasik ekranda test ediliyor. |
| Accessibility Guideline API | ⚠ Dar | 2 ekran × 2 yönerge. Kontrast ve iOS dokunma alanı yok (M7). |
| Uçtan uca erişilebilir navigasyon (otomatik) | ✓ Sesli akış iyi kapsanmış | 572 test: TTS metinleri, onay, kat değişimi, adım düğmeleri, "Neredeyim". TalkBack'in kendisi otomatik test edilemez. |
| Android TalkBack manuel | ✗ Yapılmadı | `TEST_CHECKLIST.md` içinde 6 TalkBack maddesi var, hiçbiri işaretli değil. |
| iOS VoiceOver manuel | ✗ Yapılamaz | C1. Checklist'te VoiceOver maddesi yok. |

**Önerilen kalıcı test** (`test/accessibility/accessibility_audit_test.dart`):
Bu raporun ölçüm testi kalıcı hale getirilebilir. Üç düzen × 1x/2x yazı ×
beş ekran durumu ve iki liste için şunları denetler:

- dört Guideline,
- taşma,
- her ekranın beklenen ilk TalkBack öğeleri (ör. ana ekranda "Hedefi söyle"),
- Roboto ile görünen yazı boyutu.

Ölçüm testinin şu an kodu değiştirmeden geçeceği kontroller: Guideline'lar,
taşma, adım ekranı sırası, listeler. Kalacakları: H2, H3 ve H4 sırası ve yazı
boyutu kontrolleri. Düzeltmelerle birlikte eklenmeli.

---

## 9. Önceliklendirilmiş iyileştirme planı

Mevcut NFC, rota hesaplama, kat geçişi ve TTS algoritmalarına dokunmadan
yapılabilecek sırayla:

| Öncelik | İş | Bulgular | Kod değişikliği | Tahmini boyut |
|---|---|---|---|---|
| **1** | **Gerçek cihazda TalkBack oturumu** (Bölüm 10), mümkünse görme engelli bir kullanıcıyla. H1'in gerçek önemini belirler. | H1, H2, M4, M5 | Yok | 1 oturum |
| **2** | Okuma sırası: debug düğmesine sıra anahtarı; klasik düzende `ListView` → `SingleChildScrollView` + `Column`. Sıra testi ekle. | H2, H3, L6 | Yalnızca arayüz | Küçük |
| **3** | Büyük düğme yazıları: satıra sarma, en uzun kelimeye göre küçültme, simgeyi önce küçültme. Yazı boyutu testi ekle. | H4 | Yalnızca `BigButton`, `_TopBarButton` | Küçük–orta |
| **4** | Metinler: "Listeden hedef seç" ipucunun TalkBack'e göre ayrılması, "Manuel Konum Seç" adının ekip kararıyla değişmesi, Türkçe sabit metnin `l10n`'a taşınması, ipuçlarının kısaltılması, `shortPlaceName`. | M1, M2, L2, L4, L5 | Yalnızca `l10n` ve etiketler | Küçük |
| **5** | Sessiz hataların seslendirilmesi; konum listesinde tek konuşma; TalkBack'siz açılışta hazır mesajı. | M3, M4, M6 | Denetleyicide yalnızca konuşma eklemeleri | Küçük |
| **6** | H1 için cihaz sonucuna göre seçilecek çözüm (announce / ses kanalı / kullanıcı ayarı). | H1 | TTS katmanı; dikkatli tasarım gerekir | Orta |
| **7** | Odak yönetimi (cihazda sorun görülürse). | M5 | Arayüz | Küçük |
| **8** | Kalıcı erişilebilirlik denetim testi; TEST_CHECKLIST'e VoiceOver bölümü. | M7 | Yalnızca test | Küçük |
| **9** | Beyaz düğmelere kenarlık; `MaterialApp` dil ayarı; tahmini konum simgesi. | L1, L3, L8 | Arayüz | Küçük |
| **10** | iOS: NFC kimliği, izin metinleri, NFC yeteneği; ardından VoiceOver oturumu. | C1 | Platform katmanı | Büyük |

---

## 10. Gerçek cihaz test checklist'i

**Hiçbir madde işaretli değil.** Her madde gerçek cihazda denendikten sonra
sonuç ve not ile işaretlenmeli. Bir madde denenmeden ✓ yazılmamalı.

### 10.1 Kayıt bilgileri (her oturumun başında)

| Bilgi | Değer |
|---|---|
| Tarih / deneyen kişi(ler) | |
| Katılımcı (görme durumu, TalkBack deneyimi) | |
| Telefon modeli / Android sürümü | |
| TalkBack sürümü / konuşma hızı / ses kısma (ducking) ayarı | |
| Sistem TTS motoru ve dili (Google / Samsung, tr-TR) | |
| Uygulama derlemesi (debug/release, commit) / düzen (A/B/C) / ekran tanıtımı ayarı | |
| Yazı boyutu ve ekran yakınlaştırma ayarı | |

### 10.2 Android – TalkBack

**A. Açılış ve okuma sırası** (H2, H3, M6)

| # | Adım | Beklenen | Sonuç | Not |
|---|---|---|---|---|
| A1 | TalkBack açık, uygulamayı aç (her düzende ayrı) | TalkBack'in ilk okuduğu öğe "Hedefi söyle" | ☐ | İlk okunan öğeyi yaz |
| A2 | Sağa kaydırarak tüm ekranı gez | Her öğe anlamlı adla ve "düğme" rolüyle okunur. "Paket test ekranı" mikrofondan önce gelmez | ☐ | Tam sırayı yaz |
| A3 | Klasik düzende yazı boyutunu en büyüğe al, A1–A2'yi tekrarla | Mikrofon ve NFC kartı kaydırma ile ulaşılabilir; TalkBack listeyi kendisi kaydırır | ☐ | |
| A4 | TalkBack kapalı, uygulamayı aç | Uygulamanın hazır olduğunu anlayacak bir ses var mı? | ☐ | M6 |
| A5 | TalkBack'in başlık gezinmesi (okuma denetimi → başlıklar) | "Rota", "NFC ile konum", kat başlıkları bulunur | ☐ | |

**B. Hedef ve konum seçimi** (M1, M2, M4)

| # | Adım | Beklenen | Sonuç | Not |
|---|---|---|---|---|
| B1 | "Hedefi söyle"ye çift dokun, "P104" de | "Dinliyorum" sonrası mikrofon açılır, TalkBack'in sesi tanınmaz, onay sorusu gelir | ☐ | Duyulan metni yaz |
| B2 | "evet" de | Adım ekranı açılır, ilk talimat duyulur | ☐ | |
| B3 | "Listeden hedef seç" / "Manuel Konum Seç" ipucunu dinle | İpucu TalkBack davranışına uyuyor mu? (M1) | ☐ | |
| B4 | Listede bir yere bir kez çift dokun | Doğrudan seçilir ve rota başlar | ☐ | |
| B5 | Kart okutmadan hedef seç | "Önce bulunduğunuz yeri seçin" ve konum listesi; iki ses çakışıyor mu? (M4) | ☐ | |
| B6 | "Konumumu listeden seç" ile konum seç, sonra kart okut | Tahmini konum söylenir, kart konumu doğrular | ☐ | |
| B7 | Kullanıcı "Manuel Konum Seç"in ne yaptığını anladı mı? | Hedef seçtirdiğini anlıyor (M2) | ☐ | Kullanıcının yorumu |

**C. Ses çakışması ve mikrofon** (H1, M4) — **güvenlik açısından en önemli bölüm**

| # | Adım | Beklenen | Sonuç | Not |
|---|---|---|---|---|
| C1 | Adım ekranında bir talimat okunurken sağa kaydır | Talimat anlaşılır kalıyor mu? TalkBack ile üst üste geliyor mu? | ☐ | Kaydedilmesi önerilir |
| C2 | TalkBack ses kısma açıkken C1 | Uygulamanın sesi kısılıyor mu? | ☐ | |
| C3 | Kat değişimi: merdiven talimatı okunurken TalkBack'i konuşturan bir hareket yap | Merdiven talimatı kaçıyor mu? | ☐ | Kaçıyorsa H1 → Critical |
| C4 | Onay sorusu sonrası otomatik açılan mikrofon | TalkBack'in sesi ya da sesler hedef/komut olarak algılanmıyor | ☐ | 10 deneme, yanlış algılama sayısı |
| C5 | B/C'de odağı durum şeridinde bırak, kart okut | Aynı metin hem uygulama hem TalkBack tarafından okunuyor mu? (H2) | ☐ | |
| C6 | Aynı mesaj gereksiz yere iki kez okunuyor mu (tüm akış boyunca) | Hayır | ☐ | Görülen yerleri yaz |
| C7 | Kart okutulduğunda | Titreşim + konum sesi, TalkBack'le çakışmadan | ☐ | |

**D. Odak yönetimi** (M5)

| # | Adım | Beklenen | Sonuç | Not |
|---|---|---|---|---|
| D1 | "evet" sonrası adım ekranı açılınca TalkBack odağı | Adım ekranında ("Sonraki adım" ya da pencere) | ☐ | Odağın gittiği yeri yaz |
| D2 | Adım ekranında arka plandaki öğelere kaydırarak ulaşılabiliyor mu | Hayır | ☐ | |
| D3 | "Kapat" sonrası odak | Ana ekranda anlamlı bir öğe ("Adım ekranını aç") | ☐ | |
| D4 | C düzeninde seçim penceresi kendiliğinden açılınca | Odak soruda ya da "Hayır"/"Evet"te | ☐ | |
| D5 | Geri hareketi (TalkBack: aşağı-sol) adım ekranında | Adım ekranı kapanır, uygulama kapanmaz | ☐ | |
| D6 | Herhangi bir ekranda takılıp kalma | Her ekrandan geri dönülebiliyor | ☐ | |

**E. Navigasyonun sonuna kadar** (uçtan uca)

| # | Adım | Beklenen | Sonuç | Not |
|---|---|---|---|---|
| E1 | Aynı katta bir odaya (ör. P104) yalnızca TalkBack ile git | Görsel yardım almadan varış | ☐ | Süre, yardım ihtiyacı |
| E2 | Başka kattaki odaya (ör. P220) merdivenle git | Merdiven talimatı duyulur, "Sonraki adım" kat değiştirir | ☐ | Güvenlik notu |
| E3 | Aynı yolculuk asansörle | Asansör çağırma/binme/inme adımları duyulur | ☐ | |
| E4 | Yolda yanlış kartı okut | "Rotadan çıktınız" ve yeni rota | ☐ | |
| E5 | Yolculukta "Neredeyim" | Son kart, adım, en yakın kartlar | ☐ | |
| E6 | Yolculuğu iptal et (sesle ya da C'de "Vazgeç") | İptal duyulur, ekran açık kalma kapanır | ☐ | |
| E7 | NFC kapalıyken aç, sonra Ayarlar'dan aç ve dön | Uyarı ve "NFC açıldı" duyulur | ☐ | |

**F. Az görenler için** (H4, L1)

| # | Adım | Beklenen | Sonuç | Not |
|---|---|---|---|---|
| F1 | Yazı boyutu en büyük, B/C ve adım ekranı | Düğme yazıları büyür ve okunur | ☐ | En küçük yazıyı yaz |
| F2 | Ekran yakınlaştırma (büyüteç) açık, adım ekranı | Düğmeler bulunur | ☐ | |
| F3 | Beyaz düğmelerin sınırları açık zeminde seçiliyor mu | Evet | ☐ | L1 |
| F4 | Koyu tema / renk tersine çevirme açık | Metinler okunur | ☐ | Uygulamada koyu tema yok |

**G. Dil**

| # | Adım | Beklenen | Sonuç | Not |
|---|---|---|---|---|
| G1 | Telefon Türkçe, TalkBack Türkçe | Etiketler doğru Türkçe telaffuzla okunur ("P104", adlar) | ☐ | |
| G2 | Telefon İngilizce, uygulama dili Türkçe (geliştirici menüsü) | TalkBack etiketleri hangi sesle okuyor? (L3) | ☐ | |
| G3 | Uygulama İngilizce | "NFC kapalı" satırı Türkçe kalıyor mu? (L2) | ☐ | |

### 10.3 iOS – VoiceOver

C1 giderilmeden bu bölüm **çalıştırılamaz**. Giderildikten sonra:

| # | Adım | Beklenen | Sonuç | Not |
|---|---|---|---|---|
| V1 | İlk açılış, izin istekleri VoiceOver ile | İzin pencereleri Türkçe ve okunur | ☐ | |
| V2 | Sağa/sola kaydırma ile tüm ana ekran | 10.2-A ile aynı sıra | ☐ | |
| V3 | NFC okuma (iOS sistem penceresi) VoiceOver ile | Pencere okunur, kart okununca konum söylenir | ☐ | |
| V4 | İki parmakla "Z" (geri) adım ekranında | Adım ekranı kapanır | ☐ | |
| V5 | Sihirli dokunuş (iki parmakla çift dokunma) | Ne yapıyor? Mikrofon açılmalı mı? | ☐ | Tasarım kararı |
| V6 | Rotor → başlıklar | Başlıklar bulunur | ☐ | |
| V7 | VoiceOver ve uygulama TTS çakışması | 10.2-C ile aynı | ☐ | |
| V8 | Uçtan uca yolculuk (E1–E3) | Görsel yardım almadan varış | ☐ | |

---

## 11. Üretime hazır olma değerlendirmesi

| Platform | Durum | Gerekçe |
|---|---|---|
| **Android + TalkBack** | **Hazır değil, pilot denemeye uygun** | Etiket, rol, dokunma alanı ve kontrast temeli üretim kalitesinde ([Ölçüldü]). Ancak okuma sırası (H2, H3) ve az görenler için yazı boyutu (H4) düzeltilmeli. TTS–TalkBack çakışması (H1) gerçek cihazda hiç denenmedi; güvenlik açısından belirsizlik büyük. Bina haritası release derlemesine yüklenemiyor (erişilebilirlik dışı, ama üretimi engeller). |
| **Android, TalkBack'siz (yalnızca ses ve büyük düğmeler)** | **Pilot denemeye uygun** | Sesli akış 572 otomatik testle kapsanmış. Sessiz hatalar (M3) ve sessiz açılış (M6) giderilmeli. |
| **iOS + VoiceOver** | **Hazır değil, test edilemez** | C1. |

**Üretimden önce mutlaka yapılması gerekenler:**

1. Bölüm 10.2'nin tamamının, özellikle **C (ses çakışması)** ve **E2/E3 (kat
   değişimi)** maddelerinin, en az bir görme engelli kullanıcıyla gerçek
   cihazda yapılması.
2. H2, H3, H4'ün düzeltilip kalıcı testlerle korunması.
3. H1 için cihaz sonucuna göre bir çözüm seçilmesi.
4. Release derlemesinde haritanın yüklenebilmesi; ardından debug düğmesinin
   saha derlemesinden çıkması (H2'yi kökten çözer).

---

*Bu rapordaki [Ölçüldü] sonuçlar test ortamında, sahte TTS/STT/NFC ile
alındı. TalkBack ve VoiceOver'ın gerçek davranışı, ses kanalı ve donanım
etkileri test edilmedi; bu konudaki her ifade "beklenen" ya da "doğrulanmalı"
olarak yazıldı.*
