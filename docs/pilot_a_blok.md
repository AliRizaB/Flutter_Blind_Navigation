# İşletme Fakültesi A Blok pilot rotaları

Pilot verisi: [tool/pilot_a_blok.json](../tool/pilot_a_blok.json). Bu dosya
konumları, etiketsiz ara noktaları ve koridor bölümlerini içerir. **NFC UID'leri
bu dosyada yoktur.** Gerçek UID'ler ayrı bir dosyada, `tool/pilot_uids.json`
dosyasında tutulur ve [tool/pilot_uid.dart](../tool/pilot_uid.dart) ile bağlanır.

Kaynaklar:

- **Zemin kat oda rotaları:** `yol-tarifi.pdf` (sahada ölçülmüş giriş ve kapı
  arası mesafeler). Zemin katta bu belge esastır.
- **Giriş → asansör / merdiven ve 1. kat:** planlar
  `İŞLETME FAKÜLTESİ/A BLOK/1249028022Zemin_Kat.pdf` ve `12490280221_Kat.pdf`.

Yönler plana göredir: **0 = planın üstü, 90 = sağı, 180 = altı, 270 = solu.**
Sağ/sol talimatları bu yönlerden, rotadaki yürüyüş yönüne göre hesaplanır.
"2 numaralı giriş" plandaki sağ giriştir (`Z_SAG_GIRIS`), "1 numaralı giriş"
sol giriştir (etiketi yok; grafikte yalnızca kavşağı var).

## Etiketli konumlar (9 fiziksel NFC etiketi)

| Anahtar | Kullanıcıya söylenen ad | Plan kodu | Kat | Rotanın ilk cümlesi (duruş) |
|---|---|---|---|---|
| `Z_SAG_GIRIS` | Sağ giriş | — (2 numaralı giriş, iç kapı tarafı) | 0 | Giriş kapısına sırtınızı verin (binanın içine bakar) |
| `P104` | P104 | MA-Z-4 (bkz. not) | 0 | Kapıya sırtınızı verin (koridora bakar) |
| `P114` | P114 | MA-Z-14 (bkz. not) | 0 | Kapıya sırtınızı verin |
| `Z_SAG_ASANSOR` | Zemin kat sağ asansör | — | 0 | Asansör kapısına sırtınızı verin |
| `Z_SAG_ORTA_MERDIVEN` | Zemin kat sağ orta merdiven | — | 0 | Merdivene sırtınızı verin |
| `P204` | P204 | MA-K1-4 | 1 | Kapıya sırtınızı verin |
| `P214` | P214 | MA-K1-14 | 1 | Kapıya sırtınızı verin |
| `K1_SAG_ASANSOR` | 1. kat sağ asansör | — | 1 | Asansör kapısına sırtınızı verin |
| `K1_SAG_ORTA_MERDIVEN` | 1. kat sağ orta merdiven sahanlığı | — | 1 | Merdivene sırtınızı verin |

Telefon kullanıcının hangi yöne baktığını bilmez. Bu yüzden rotanın ilk adımı
etiketteki fiziksel bir referansla başlar ("kapıya sırtınızı verin"). Sonraki
dönüşler yürüyüş yönüne göre söylenir. Asansör ve merdivenin her katta ayrı
konum kimliği vardır; aynı asansörün iki katı `transition` grubuyla
(`SAG_ASANSOR`, `SAG_ORTA_MERDIVEN`) eşlenir.

**Plan kodu notu.** Yol tarifi belgesi plana yerleştirildiğinde P101 sağ
girişe en yakın üst sıra odası (MP-Z-11), P105 elektrik odası (OC-Z-7), P110
sol uçtaki MA-Z-2, P111 alt sıranın sol ucundaki MA-Z-24, P122 sağ alt köşedeki
MP-Z-13 çıkar. Bu sıralamaya göre P104 = MA-Z-8, P114 = MA-Z-21 olmalıdır.
Dosyada şimdilik önceden verilen MA-Z-4 / MA-Z-14 duruyor. Kapı tabelasıyla
plan kodunu sahada karşılaştırın. Plan kodu yalnızca veri referansıdır;
rotayı ve söylenen adı etkilemez.

## Grafik

Etiketsiz ara noktalar (`kind: waypoint`) koridor dönüşleri, kavşaklar ve
yol üzerindeki kapılar içindir. Sesli hedef olarak seçilemezler ve NFC
istemezler (P101–P103, P106–P113, P122 kapıları ile iki kavşak). Telefon
onlara ulaşıldığını varsaymaz. Talimat yalnızca sırayı ve yaklaşık mesafeyi
söyler. Konum yalnızca gerçek bir NFC okumasıyla doğrulanır.

Zemin kat bölümleri (metre, yürüme yönü):

| Bölüm | Mesafe | Yön (plan) | Kaynak |
|---|---|---|---|
| Sağ giriş → 2 numaralı giriş kavşağı | 4,50 | 270 (binanın içine) | belge |
| Kavşak → P101 koridoru köşesi | 2,50 | 0 (sağa) | belge |
| Köşe → P101 kapısı | 3,25 | 270 (sola) | belge |
| P101 → P102 → P103 → P104 | 3,60 + 3,70 + 3,20 | 270 | belge |
| P104 → P106 (P105 elektrik odası, önünde engel; atlanır) | 6,90 | 270 | belge |
| P106 → P107 → P108 → P109 → P110 | 3,85 + 3,15 + 3,60 + 3,60 | 270 | belge |
| P110 → 1 numaralı giriş kavşağı | 3 | 180 | belge |
| 1 numaralı giriş kavşağı → P111 | 3 | 180 | belge |
| P111 → P112 → P113 → P114 | 3,40 + 3,70 + 3,70 | 90 | belge |
| 2 numaralı giriş kavşağı → P122 kapısı | 3 | 180 (sola) | belge (çıkmaz uç) |
| 2 numaralı giriş kavşağı → sağ orta merdiven | 2,50 | 270 | plan toplamı 7 − 4,50 |
| Sağ giriş → sağ asansör | 7 | 180 | plan |

1 numaralı giriş kavşağı ortaktır. Belgede sol ve sağ kollar aynı noktadan
başlar ("Kapı girişindeki NFC'den itibaren 4,10 metre ilerle", sonra sola 3 m
P110, sağa 3 m P111). Planda da sol uçtaki hol üst ve alt koridoru birleştirir.
Bu yüzden P104 → P114 = 24,10 + 13,80 = **37,90 m**.

Bilerek eklenmeyenler:

- Belgedeki "karşı karşıya 6 m" doğrudan karşıya geçiş olarak kullanılmadı.
  Üst ve alt koridor yalnızca 1 numaralı giriş kavşağında birleşir.
- P121–P122 arası belgede yok. Ölçülene kadar alt koridor sağ uçtan (2
  numaralı giriş tarafından) P114'e bağlanmadı. P122 kapısı çıkmaz uçtur.
- Eski plana dayalı zemin kat kısayolları kaldırıldı: merdiven önünden alt
  koridora 3 m, alt koridor ucundan asansöre 6,5 m, P104 koridorunda 25 m ve
  kapıya 1 m yaklaşma bölümleri.

Bütün bölümler iki yönlüdür (`two_way`): ters yön, yön + 180° ile otomatik
üretilir. Katlar arasında grafik kenarı yoktur: merdiven basamak mesafesi ya
da asansör süresi tahmin edilmez.

1. kat grafiği değişmedi. Plandan okunduğu hâliyle 1. katta merdiven önü,
P204 ve P214 koridor uçları ve kapı hizaları vardır.

### Toplamlar

| Güzergâh | Değer | Kaynak / not |
|---|---|---|
| Sağ giriş → P104 | 20,75 | belge |
| P104 ↔ P114 (1 numaralı giriş kavşağından) | 37,90 | belge |
| Sağ giriş → sağ asansör | 7 | plan |
| Sağ giriş → sağ orta merdiven | 7 | plan |
| Sağ giriş → P114 | 58,65 | P104 ve sol uç üzerinden (eski plan değeri 13 m artık geçerli değil) |
| P104 → merdiven / asansör | 18,75 / 27,75 | |
| P114 → merdiven / asansör | 56,65 / 65,65 | P121–P122 ölçülürse kısalır |
| Asansör ↔ merdiven | 14 | Sağ giriş üzerinden (eski plan değeri 10 m) |
| P204 → asansör / merdiven | 38 / 29 | 1. kat, plan 39 / 29 |
| P214 → asansör / merdiven | 11 / 8 | 1. kat, plan |
| P204 ↔ P214 (sağ uçtan) | 36 | 1. kat; orta geçit (≈29 m) grafikte yok |

Sesli yönlendirmede mesafeler "yaklaşık" diye ve bir ondalıkla söylenir
(20,75 → "yaklaşık 20,8 metre"). Bu tablo
[test/pilot/pilot_a_blok_test.dart](../test/pilot/pilot_a_blok_test.dart)
içinde de doğrulanır.

### Sahada doğrulanacak varsayımlar

Aşağıdakileri sahada kontrol edin ve gerekirse `tool/pilot_a_blok.json`
dosyasında `facing`/`heading`/`distance_meters` değerlerini düzeltin:

1. **Merdiven:** sağ orta merdivenin zemin kat başı, 2 numaralı giriş
   kavşağından düz devam edince yaklaşık 2,5 m ileride ve sağ uçtaki hole
   bakıyor (`facing: 90`). Bu mesafe ölçülmedi; plandaki 7 m toplamdan
   çıkarıldı.
2. **Asansör:** yalnızca sağ giriş etiketinden 7 m (planın altına doğru)
   bağlı. Kavşaktan ya da P122 tarafından doğrudan yol ölçülmediği için P104'ten
   asansöre giden rota önce sağ girişe döner. Asansör kapısının hole, yani
   planın üstüne baktığı varsayıldı (`facing: 0`).
3. **1 numaralı giriş kavşağı:** P110 ve P111 kapılarında koridora dönüş
   olduğu (üst koridordan gelirken sola, kavşaktan sonra alt koridora sola)
   plandan çıkarıldı. Belge bu dönüşleri ayrıca yazmıyor.
4. **Kapılar:** P104 kapısı üst koridorda, P114 kapısı alt koridorda. Belge
   mesafeleri kapıya kadar olduğu için ayrı kapıya yaklaşma adımı yok.
5. **Plan kodları:** yukarıdaki nota bakın (P104 = MA-Z-8?, P114 = MA-Z-21?).
6. **1. kat:** grafik eski plan okumasına dayanıyor. Zemin kattaki
   numaralandırma 1. katta da aynıysa P204 sağ girişe yakın, P214 sol uçta
   olur ve 1. kat bölümleri de değişir. 1. kat için de benzer bir yol tarifi
   ölçümü gerekir. Orta geçit sahada açık ve güvenli bulunursa grafiğe
   eklenebilir (≈29 m).

## Yönlendirme akışı

**Aynı kat.** Koridor yürüyüşü, karşıya geçiş ve dönüşler ayrı adımlar olarak
okunur. Aynı yönde devam eden ve etiketsiz ara noktadan geçen bölümler tek
adımda birleşir. Örnekler:

Sağ giriş → P104 (yaklaşık 20,8 m, 3 adım):

1. Giriş kapısına sırtınızı verin. Yaklaşık 4,5 metre düz ilerleyin.
2. Sağa dönün ve yaklaşık 2,5 metre ilerleyin (P101 koridoru köşesi).
3. Sola dönün ve yaklaşık 13,8 metre ilerleyin (P101, P102, P103 kapılarını
   geçerek). Kapıdaki etiketi okutun.

P104 → P114 (yaklaşık 37,9 m, 3 adım):

1. Kapıya sırtınızı verin. Sağa dönün ve yaklaşık 21,1 metre ilerleyin (P110
   kapısı).
2. Sola dönün ve yaklaşık 6 metre ilerleyin (1 numaralı giriş kavşağından
   P111 kapısına).
3. Sola dönün ve yaklaşık 10,8 metre ilerleyin. Kapıdaki etiketi okutun.

Varış, hedef kapının etiketi okununca doğrulanır. Yoldaki ya da yol dışındaki
başka bir etiket okunursa hedef korunur ve rota o noktadan yeniden hesaplanır.

**Kat değiştirme.**

1. Hedef başka kattaysa uygulama iki seçenek sunar. Her seçenek için o kattaki
   etikete yaklaşık yürüme mesafesi söylenir. Kullanıcı "asansör" ya da
   "merdiven" der veya ekrandaki düğmeye dokunur. Yalnızca bir geçişin
   etiketi bağlıysa o seçilir.
2. Rota seçilen geçişin bu kattaki etiketine kadar okunur.
3. O etiket okununca kat talimatı verilir (ör. "Asansörle yukarı çıkın ve 1.
   kata gelin.") ve diğer kattaki etiket beklenir.
4. Aynı kattaki etiketi tekrar okutmak katı değiştirmez: "Hâlâ zemin
   kattasınız; kat değişmedi."
5. Hedef kattaki herhangi bir eşleştirilmiş etiket okununca konum doğrulanır
   ve rota oradan devam eder. Asansör seçildiği hâlde merdiven sahanlığı
   okutulursa rota sahanlıktan hesaplanır.

## Etiket eşleştirme (sahada)

Komutlar Windows CMD içindir; proje klasöründe çalıştırılır. Etiketler
birbirini beklemez: eşleştirilen her etiket hemen çalışır, diğerleri
"BEKLİYOR" olarak kalır.

**Bir kez, pilot öncesi:** telefonda eski test odaları (Giriş, Laboratuvar
gibi) kayıtlıysa bunlar pilot adlarıyla karışabilir. Aynı fiziksel etiket
yeniden kullanılıyorsa yükleme de reddedilir. Telefondaki uygulama verisini
temizleyin. **Bu komut telefondaki tüm uygulama verisini siler:**

```cmd
adb shell pm clear com.example.flutter_blind_navigation
```

**1. Pilot grafiğini yükle (henüz UID yok):**

```cmd
cd /d c:\tbitak\Flutter_Blind_Navigation
flutter devices
dart run tool\pilot_uid.dart hazirla
flutter run --debug -d CIHAZ_ID --dart-define-from-file=build\field_seed.define.json
```

`hazirla`, `build\field_seed.define.json` dosyasını pilot verisiyle yeniden
yazar; önceki define dosyası (ör. sentetik örnek) gider. Açılışta şunlar
görünür:

```
[SAHA] Noktalar: 29 eklendi, 0 güncellendi, 0 aynı. Bağlantılar: 54 eklendi, 0 güncellendi, 0 aynı.
[SAHA] Etiketi bağlı: 0/9. Bekleyen: Z_SAG_GIRIS, P104 (MA-Z-4), ...
```

**2. Etiketi okut, UID'yi gör.** Uygulamada NFC taramasını başlatın ve P104
kapısına takılan etiketi okutun. `flutter run` penceresinde şu satırlar çıkar:

```
[NFC] Kayıtlı olmayan etiket. Eşleştirme UID: 04:A1:2B:9C:...
[NFC] Pilot konuma bağlamak için: dart run tool/pilot_uid.dart bagla KONUM 04:A1:2B:9C:...
```

**3. UID'yi konuma bağla.** İkinci bir CMD penceresinde UID'yi günlükten
birebir kopyalayın:

```cmd
cd /d c:\tbitak\Flutter_Blind_Navigation
dart run tool\pilot_uid.dart bagla P104 04:A1:2B:9C:...
```

Komut `tool\pilot_uids.json` dosyasını günceller ve define dosyasını yeniden
üretir.

**4. Uygulamayı yeniden başlat.** Değerler derlemeye gömüldüğü için hot reload
veya hot restart yetmez. `flutter run` penceresinde `q` ile çıkın ve aynı
`flutter run ... --dart-define-from-file=build\field_seed.define.json` komutunu
yeniden çalıştırın. Açılışta `[SAHA] Nokta güncellendi: "P104" (UID: ...)`
görünür.

**5. Doğrula.** Etiketi yeniden okutun. Günlükte
`[NFC] Etiket UID: ... → P104 (node_id: ...)`, ekranda
"Konum doğrulandı: P104" görünür.

**Grafik değişince (eşleştirmeler korunur).** `tool\pilot_a_blok.json`
güncellendiğinde `pm clear` gerekmez. `hazirla` ile define dosyasını yeniden
üretip uygulamayı yeniden başlatın. Yükleyici konumları anahtarla tanır;
etiketli konumlar ve UID'ler (node_id dahil) korunur. Dosyadan çıkarılan ara
noktalar ve kısayollar telefondan silinir. Önceki zemin kat grafiğinden bu
sürüme geçişte açılışta şu satır beklenir:

```
[SAHA] Noktalar: 15 eklendi, 0 güncellendi, 14 aynı, 5 silindi. Bağlantılar: 36 eklendi, 0 güncellendi, 18 aynı, 18 silindi.
```

Diğer komutlar:

```cmd
dart run tool\pilot_uid.dart liste
dart run tool\pilot_uid.dart degistir P104 YENI_UID
dart run tool\pilot_uid.dart kaldir P104
```

- `liste`: 9 konumu ve bağlı UID'leri (ya da BEKLİYOR) gösterir.
- `degistir`: etiket değiştiyse konumu yeni UID'ye bağlar.
- `kaldir`: yanlış bağlanan etiketin bağını kaldırır.

Aynı UID ikinci bir konuma bağlanamaz. Araç, bağlı olduğu konumu söyleyerek
reddeder. Ara noktalara ve bilinmeyen anahtarlara UID verilemez. Yükleyici
de aynı UID'nin iki noktada olmasına ve dosya dışındaki eski bir kayda bağlı
UID'nin kullanılmasına izin vermez. Veritabanında `node_nfc_id` ayrıca
UNIQUE'tir.
