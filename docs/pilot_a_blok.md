# İşletme Fakültesi A Blok pilot rotaları

Pilot verisi: [tool/pilot_a_blok.json](../tool/pilot_a_blok.json). Bu dosya
konumları, etiketsiz ara noktaları ve koridor bölümlerini içerir. **NFC UID'leri
bu dosyada yoktur.** Gerçek UID'ler ayrı bir dosyada, `tool/pilot_uids.json`
dosyasında tutulur ve [tool/pilot_uid.dart](../tool/pilot_uid.dart) ile bağlanır.

Kaynaklar:

- **Zemin kat:** `zemin_kat_updated.drawio` çizimi (oklardaki ölçüler).
  Çizimde olmayan ya da "unknown" olan bölümler önceki pilottan veya kullanıcı
  ölçüsünden gelir (bkz. [varsayımlar](#sahada-doğrulanacak-varsayımlar)).
- **1. kat:** `kat_1_harita.drawio` çizimi (oklardaki ölçüler).
- **Zemin kat asansörleri:** çizimde yok; test ekibine göre ikisi de girişin
  2 m ilerisinden 7 m uzakta (doğu asansörü batının yansıması).

Yönler plana göredir: **0 = planın üstü, 90 = sağı, 180 = altı, 270 = solu.**
Sağ/sol talimatları bu yönlerden, rotadaki yürüyüş yönüne göre hesaplanır.
Çizim "sağ/sol" yerine **batı/doğu** der: `Z_BATI_GIRIS` (eski `Z_SAG_GIRIS`,
"2 numaralı giriş") ve `Z_DOGU_GIRIS` (eski `Z_SOL_GIRIS`, "1 numaralı giriş").

Çizimin renk kuralı:

| Çizimdeki renk | Anlamı | Dosyada |
|---|---|---|
| Yeşil | NFC kartı olan nokta | `kind` giriş ya da oda, `facing` var, UID `tool/pilot_uids.json`'da |
| Kırmızı-pembe | Kartsız hayalet nokta | `kind: waypoint` |
| Sarı | P105 elektrik odası (giriş yasak, önünde engel) | `kind: waypoint` (`Z_P105`), hedef olamaz |
| Mavi | Merdiven ve asansör | `kind: stairs` / `elevator`, **kart konmaz** (tasarım); merdivende `stairs_guidance` |
| Açık mavi ok | Kat geçişi | Kenar değil; `transition` grubu |

Uygulamadaki geliştirici haritası aynı ayrımı üç renkle gösterir (bkz.
[Geliştirici haritası](#geliştirici-haritası-ve-kartsız-deneme)): **yeşil**
kartı bağlı, **sarı** kart bekliyor, **kırmızı** kart konmayacak (merdiven,
asansör ve ara noktalar).

Yükleyici noktaları `node_key` ile tanır. Bu sürümde anahtarlar
yeniden adlandırıldı (aşağıdaki tablo). Bu yüzden v12 ve önceki sürümlerin
verisi yüklü telefonlarda **uygulama verisi temizlenmelidir** (bkz.
[Önceki sürümden geçiş](#önceki-sürümden-geçiş-veri-temizliği-gerekir)).

| Eski anahtar | Yeni anahtar |
|---|---|
| `Z_SAG_GIRIS` / `Z_SOL_GIRIS` | `Z_BATI_GIRIS` / `Z_DOGU_GIRIS` |
| `Z_SAG_ASANSOR` / `K1_SAG_ASANSOR` | `Z_BATI_ASANSOR` / `K1_BATI_ASANSOR` |
| `Z_SAG_ORTA_MERDIVEN` / `K1_SAG_ORTA_MERDIVEN` | `Z_BATI_MERDIVEN` / `K1_BATI_MERDIVEN` |
| `Z_SOL_GIRIS_MERDIVEN` / `K1_SOL_GIRIS_MERDIVEN` | `Z_DOGU_MERDIVEN` / `K1_DOGU_MERDIVEN` |
| `Z_GIRIS2_KAVSAK` / `Z_GIRIS1_KAVSAK` | `Z_BATI_GIRIS_ILERISI` / `Z_DOGU_GIRIS_ILERISI` |
| `Z_P101`, `Z_P110`, `Z_P111`, `Z_P118`, `Z_P122` | `P101`, `P110`, `P111`, `P118`, `P122` (oda, kartlı) |
| `P204`, `P214` (kartlıydı) | `K1_P204`, `K1_P214` (yalnızca ara nokta) |

Geçiş grupları: `BATI_ASANSOR`, `DOGU_ASANSOR`, `BATI_MERDIVEN`,
`DOGU_MERDIVEN` (eskiden `SAG_ASANSOR`, `SAG_ORTA_MERDIVEN`,
`SOL_GIRIS_MERDIVEN`).

## Konumlar (36: 28 kartlı, 8 kartsız merdiven/asansör)

28 kartlı konumun hepsi `tool/pilot_uids.json`'da bağlıdır: iki giriş, zemin
katın 21 odası (P101–P122, P105 hariç) ve 1. katın 5 odası. Dört merdivene ve
dört asansöre kart konmaz.

| Anahtar | Dosyadaki ad | Kat | Kart | Duruş (`facing`) |
|---|---|---|---|---|
| `Z_BATI_GIRIS` | Batı giriş | 0 | bağlı | 270 (binanın içine) |
| `Z_DOGU_GIRIS` | Doğu giriş | 0 | bağlı | 90 (binanın içine) |
| `P101`–`P110` (P105 hariç, 9 oda) | "P101 Muhammed Farukh Moin ve Metin Dinçer'in odası" gibi | 0 | bağlı | 180 (üst sıra) |
| `P111`–`P122` (12 oda) | "P122 Mustafa Koç ve Bahadır Aktaş'ın odası" gibi | 0 | bağlı | 0 (alt sıra) |
| `Z_BATI_ASANSOR` / `Z_DOGU_ASANSOR` | Zemin kat batı / doğu asansör | 0 | **yok** | 0 |
| `Z_BATI_MERDIVEN` / `Z_DOGU_MERDIVEN` | Zemin kat batı / doğu merdiveni | 0 | **yok** | 90 / 270 |
| `P202`, `P209` | P202, P209 | 1 | bağlı | 180 |
| `P213`, `P220`, `P222` | P213, P220, P222 | 1 | bağlı | 0 |
| `K1_BATI_ASANSOR` / `K1_DOGU_ASANSOR` | Kat 1 batı / doğu asansör | 1 | **yok** | 0 |
| `K1_BATI_MERDIVEN` / `K1_DOGU_MERDIVEN` | Kat 1 batı / doğu merdiveni | 1 | **yok** | 90 / 270 |

Plan kodu yalnızca `P104` (MA-Z-4) ve `P114` (MA-Z-14) için vardır; rotayı
ve söylenen adı etkilemez. Bu iki kod önceki sürümden kaldı; yol tarifi
belgesine göre P104 = MA-Z-8, P114 = MA-Z-21 olabilir (sahada kapı
tabelasıyla karşılaştırın).

Telefon kullanıcının hangi yöne baktığını bilmez. Bu yüzden rotanın ilk adımı
etiketteki fiziksel bir referansla başlar ("kapıya sırtınızı verin"). Sonraki
dönüşler yürüyüş yönüne göre söylenir. Asansör ve merdivenin her katta ayrı
konum kimliği vardır; aynı geçişin iki katı `transition` grubuyla eşlenir.

**Okunan adlar.** Uygulamanın söylediği her ad (rota metni, onay sorusu,
"Konumunuz", varış cümlesi, yer listesi) kısa adı kullanır: oda kodu ve
unvansız kişi adları, ör. "P122 (Mustafa Koç ve Bahadır Aktaş)". Unvanlar
hiç okunmaz (yeni adlarda yalnızca P104'te var). Kişi adı olmayan adlar
("P202", "Batı giriş") değişmez.

**Arama.** Kullanıcı hedefi oda koduyla ("P122", "122", "pe 122"), kişinin
adıyla ("Mustafa Koç", "Bahadır Aktaş") ya da ikisiyle söyleyebilir. Oda
kodları birebir eşleşir (P121 ile P122 karışmaz). Birden fazla yere uyan söz
kısa adlarla seçenek olarak okunur: "Koç" → P119, P120, P122; "Turan" → P102,
P109, P118; "Burçin" → P104 ve P108 ("Burak" ile ortak kök; "Burçin Çetin"
tek sonuç verir). "merdiven" yalnızca dört merdiveni, "asansör" yalnızca
dört asansörü bulur; merdiven ve asansörler adları söylenmeden aday olmaz
("batı girişe" → yalnızca Batı giriş). P105 ve "Elektrik" bulunmaz (ara
nokta). Bu tablo
[test/pilot/pilot_search_test.dart](../test/pilot/pilot_search_test.dart)
içinde doğrulanır.

## Grafik

Etiketsiz ara noktalar (`kind: waypoint`) koridor dönüşleri, kavşaklar ve
yol üzerindeki kapılar içindir. Sesli hedef olarak seçilemezler ve NFC
istemezler. Zemin katta 7 ara nokta vardır: iki giriş ilerisi ("Batı girişin
4,5 metre ilerisi", "Doğu girişin 4,1 metre ilerisi"), iki asansör yolu
noktası ("Batı girişin 2 metre ilerisi (yalnızca asansör yolu)"), P101 ve
P110 köşeleri ve `Z_P105`. 1. katta 21 ara nokta vardır: 5 köşe
(`K1_P201_KOSESI`, `K1_P210_KOSESI`, `K1_P211_KOSESI`,
`K1_BATI_ASANSOR_KOSESI`, `K1_DOGU_ASANSOR_KOSESI`) ve 16 kapı ("P201
kapısı" gibi; `K1_P204` ve `K1_P214` dahil). Konum yalnızca gerçek bir NFC
okumasıyla doğrulanır (merdiven ve asansörden sonra tahmini konum için bkz.
kat değiştirme).

Dosya: **64 nokta** (zemin kat 34, 1. kat 30; 36 konum ve 28 ara nokta), 72
bağlantı satırı (`two_way` ile 144 yönlü kenar).

Zemin kat bölümleri (metre, yürüme yönü):

| Bölüm | Mesafe | Yön (plan) |
|---|---|---|
| Batı giriş → batı giriş ilerisi | 4,50 | 270 |
| Batı giriş ilerisi → batı merdiveni | 2,50 | 270 |
| Batı giriş → batı asansör yolu → batı asansör | 2 + 7 | 270, 180 |
| Batı giriş ilerisi → P101 köşesi → P101 | 2,50 + 3,25 | 0, 270 |
| P101 → P102 → P103 → P104 | 3,60 + 3,70 + 3,20 | 270 |
| P104 → `Z_P105` → P106 | 3,45 + 3,45 | 270 |
| P106 → P107 → P108 → P109 → P110 | 3,85 + 3,15 + 3,60 + 3,60 | 270 |
| Doğu giriş → doğu asansör yolu → doğu asansör | 2 + 7 | 90, 180 |
| Doğu giriş → doğu giriş ilerisi | 4,10 | 90 |
| Doğu giriş ilerisi → doğu merdiveni | 0,50 | 90 |
| Doğu giriş ilerisi → P110 köşesi → P110 | 2,50 + 4,50 | 0, 90 |
| Doğu giriş ilerisi → P111 | 3 | 180 |
| P111 → P112 → P113 → P114 | 3,40 + 3,70 + 3,70 | 90 |
| P114 → P115 → … → P122 | 3,70 + 3,30 + 3,60 + 3,90 + 3,20 + 3,50 + 3,40 + 3,40 | 90 |
| Batı giriş ilerisi → P122 | 3 | 180 |
| Sekiz geçit: P104–P118, P103–P119, P102–P120, P106–P116, P107–P115, P108–P114, P109–P113, `Z_P105`–P117 | 6,50 | 180 |

1. kat bölümleri:

| Bölüm | Mesafe | Yön (plan) |
|---|---|---|
| Batı merdiveni → P201 köşesi → P201 kapısı → P202 | 2,25 + 3,25 + 3 | 0, 270 |
| P202 → P203 … P208 → P209 (kapılar) | 3,70 + 3,20 + 3,70 + 3,70 + 3,45 + 3,15 + 3,60 | 270 |
| P209 → P210 kapısı | 2,75 | 270 |
| Doğu merdiveni → P210 köşesi → P210 kapısı | 2 + 3,25 | 0, 90 |
| Doğu merdiveni → P211 köşesi | 3,50 | 180 |
| Doğu asansör → doğu asansör köşesi → P211 köşesi | 3 + 4 | 0, 90 |
| P211 köşesi → P212 kapısı → P213 | 3 + 3 | 90 |
| P213 → P214 … P219 (kapılar) → P220 | 3,20 + 3,70 + 3,30 + 3,60 + 3,60 + 3,20 + 3,50 | 90 |
| P220 → P221 kapısı → P222 | 3 + 3 | 90 |
| Batı merdiveni → P222 | 3,50 | 180 |
| Batı asansör → batı asansör köşesi → P222 | 3 + 3,50 | 0, 270 |

Grafik döngülüdür: zemin katta iki koridor sekiz geçitle bağlıdır; rota
planlayıcı en kısa yolu seçer. Katlar arasında grafik kenarı yoktur:
merdiven basamak mesafesi ya da asansör süresi tahmin edilmez.

### Toplamlar

| Güzergâh | Değer | Not |
|---|---|---|
| Batı giriş → P104 | 20,75 | P101 köşesinden üst koridor |
| P104 ↔ P114 | 20,4 | `Z_P105`, P106–P108 ve P108–P114 geçidi |
| P106 ↔ P116 | 6,5 | doğrudan geçit |
| P104 → P117 | 9,95 | `Z_P105` üzerinden |
| Batı giriş → P114 / P122 | 35,5 / 7,5 | alt koridorun batı ucundan |
| Doğu giriş → P110 / P114 / P104 | 11,1 / 17,9 / 32,2 | |
| Batı giriş → batı merdiveni / batı asansör | 7 / 9 | |
| Doğu giriş → doğu merdiveni / doğu asansör | 4,6 / 9 | |
| Batı giriş → doğu merdiveni / doğu asansör | 49,35 / 61,95 | |
| P104 → batı merdiveni / batı asansör | 18,75 / 29,75 | asansöre giriş üzerinden (bkz. varsayım 6) |
| P114 → doğu merdiveni / doğu asansör | 14,3 / 26,9 | |
| P202 → P222 / P213 | 12 / 42 | P213'e doğu merdiveninin önünden |
| P202 → batı merdiveni / batı asansör | 8,5 / 18,5 | |
| P222 → batı asansör / batı merdiveni | 6,5 / 3,5 | |
| P220 → batı merdiveni | 9,5 | |
| P213 → doğu merdiveni / doğu asansör | 9,5 / 13 | |
| P202 → doğu merdiveni | 32,5 | |
| Batı merdiveni ↔ doğu merdiveni (1. kat) | 41 | |

Sesli yönlendirmede mesafeler bir ondalıkla söylenir (20,75 → "20,8
metre"); "yaklaşık" yalnızca adım sayısının önündedir. Bu tablo
[test/pilot/pilot_a_blok_test.dart](../test/pilot/pilot_a_blok_test.dart)
içinde de doğrulanır.

### Sahada doğrulanacak varsayımlar

Aşağıdakileri sahada kontrol edin ve gerekirse `tool/pilot_a_blok.json`
dosyasında `facing`/`heading`/`distance_meters` değerlerini düzeltin:

1. **Kart atamaları:** yalnızca üç eşleşme eski pilottan gerçektir
   (`Z_BATI_GIRIS`, `P104`, `P114`). Kalan 25 eşleşme sıralı bir öneridir;
   kartlar fiziksel olarak buna göre yapıştırılır ya da `degistir` ile
   düzeltilir. 30 kart, 28 nokta: 2 kart yedek.
2. **Merdiven talimatları:** dört merdivenin `stairs_guidance` metni aynı
   örnek cümleden ("Önünüzde 10 basamak var. Çıktıktan sonra sağa dönüp 1
   adım ilerleyin, tekrar sağa dönüp 10 basamak daha çıkın."; 1. katta iniş
   için "sola"). Basamak sayısı ve dönüş yönü sahada sayılmalı; doğu
   merdiveni batının aynası olabilir.
3. **Ölçülmemiş bölümler:** batı merdiveni (2,5 m), P101 köşesi → P101
   (3,25 m), P104 → `Z_P105` → P106 (eski 6,9 m eşit bölündü: 3,45 + 3,45)
   çizimde "unknown"; eski pilottan alındı. Doğu merdiveni 0,5 m kullanıcı
   ölçüsü. Sekiz 6,5 m geçit ve P110 (2,5 + 4,5 m) çizimden, sahada
   doğrulanmadı. Geçitlerin görme engelli bir kullanıcı için açık ve güvenli
   olduğu kontrol edilmeli.
4. **1. kat adları:** çizimde yer tutucu ("K1_213"); yalnızca oda kodu
   kullanıldı. Oda sahipleri gelince eklenir.
5. **Çizim yazım hataları:** `K1_asansor_kosesi → K1_P222` oku
   `K1_bati_asansor_kosesi` olarak okundu; zemin çiziminde eski adlı bir ok
   (`Z_sag_giris → Z_sag_giris_ilerisi`) yok sayıldı.
6. **Zemin asansörleri:** çizimde yok; 2 m + 7 m test ekibinden (doğu için
   yansıma), sahada ölçülmeli. Asansör yolu noktası yalnızca girişe bağlı.
   Bu yüzden binanın içinden asansöre giden rota giriş kapısına kadar gidip
   geri döner: "Sonraki nokta: Batı giriş." ardından "Geri dönün ve 2 metre
   ilerleyin. Sola dönün ve 7 metre ilerleyin." (asansör yolu noktası
   girişin ilerisine giden çizginin üstünde, ilerisine 2,5 m). Asansörün
   giriş ilerisinden doğrudan ölçüsü yoktur. Ölçülürse bir bağlantıyla
   düzeltilir.
7. **Duruş yönleri:** odaların `facing` değeri üst sırada 180, alt sırada 0
   (P104/P114'ten türetildi; köşelerdeki P110/P111/P122 doğrulanmadı).
   Asansörler `facing: 0`; merdivenler batıda 90, doğuda 270. Merdiven ve
   asansörden sonra kullanıcı bu yöne bakıyor sayılır; yanlışsa sonraki ilk
   dönüş yanlış söylenir.

## Yönlendirme akışı

**Aynı kat.** Koridor yürüyüşü, karşıya geçiş ve dönüşler ayrı adımlar olarak
okunur. Aynı yönde devam eden bölümler, geçilen kapı kartlı olsa da tek adımda
birleşir (yeni haritada her kapı kartlı; önceden kartlı bir kapı düz yürüyüşü
bölüyordu). 5 adımı (3 m) geçmeyen kısa adım rota kurulurken sonraki adımla
birleşir. Örnekler (ekrandaki metin):

Batı giriş → P104 (20,8 m, 2 adım):

1. Giriş kapısına sırtınızı verin. 4,5 metre düz ilerleyin.
2. Sağa dönün ve 2,5 metre ilerleyin. Sola dönün ve 13,8 metre ilerleyin.
   Varış noktası: P104 (Oğuzhan Arı ve Burak Arslan). Kapıdaki etiketi
   okutun.

P104 → P114 (20,4 m, 2 adım; P108 geçidinden):

1. Kapıya sırtınızı verin. Sağa dönün ve 13,9 metre ilerleyin. Sonraki
   nokta: P108 (Burçin Çetin Karabat ve Sevgi Dönmez Maç).
2. Sola dönün ve 6,5 metre ilerleyin. Varış noktası: P114 (Alpaslan Kibar
   ve Faruk Dursun). Kapıdaki etiketi okutun.

Batı giriş → P114 (35,5 m, 3 adım):

1. Giriş kapısına sırtınızı verin. 4,5 metre düz ilerleyin.
2. Sola dönün ve 3 metre ilerleyin. Sonraki nokta: P122 (Mustafa Koç ve
   Bahadır Aktaş).
3. Sağa dönün ve 28 metre ilerleyin. Varış noktası: P114. Kapıdaki etiketi
   okutun.

P202 → P213 (1. kat, 42 m, 3 adım; doğu merdiveninin önünden):

1. Kapıya sırtınızı verin. Sağa dönün ve 30,5 metre ilerleyin.
2. Sola dönün ve 5,5 metre ilerleyin.
3. Sola dönün ve 6 metre ilerleyin. Varış noktası: P213. Kapıdaki etiketi
   okutun.

"Sonraki nokta" yalnızca kartlı bir noktada durulacaksa söylenir (o kartı
okutmak konumu doğrular). Varış, hedef kapının etiketi okununca doğrulanır.
Yoldaki ya da yol dışındaki başka bir etiket okunursa hedef korunur ve rota o
noktadan yeniden hesaplanır.

**Kat değiştirme.**

1. Hedef başka kattaysa uygulama yalnızca **en yakın merdiveni ve en yakın
   asansörü** sunar; adlarını okumaz: "Merdivenle mi, asansörle mi gitmek
   istersiniz? Merdiven: 7 metre uzakta. Asansör: 9 metre uzakta.".
   Kullanıcı "merdiven" ya da "asansör" der veya iki düğmeden birine dokunur.
   Merdiven ve asansör kart beklemediği için her zaman sunulur. Tek tür
   kalırsa soru sorulmadan en yakını seçilir. Batı girişten batıdakiler,
   doğu girişten ve P213'ten doğudakiler en yakındır. Yolculuğun başında iki
   kattaki toplam yürüyüş bir kez söylenir; kart okunduğunda ya da kat
   değiştiğinde toplam yeniden söylenmez.
2. **Asansör (kartsız):** rota asansörün önüne kadar mesafeyle okunur
   ("Burada kart yok; asansörün önüne geldiniz."). Ardından iki ayrı adım:
   "Asansörü çağırın, binin ve 1. kat düğmesine basın." ve "Asansör 1. katta
   durup kapı açılınca inin.". Son adımda "Sonraki" / "tamam" denince konum
   diğer kattaki aynı asansör olarak **tahmini** kabul edilir ("Asansörle 1.
   kata geldiniz.") ve rota oradan okunur. Hedef kattaki bir kart okunursa
   konum doğrulanır ve rota oradan devam eder.
3. **Merdiven (kartsız):** rota merdivenin önüne kadar mesafeyle okunur;
   merdivene varan adım kısa da olsa ayrı okunur. Sonraki adım merdivenin
   talimatıdır (`stairs_guidance`). Merdiveni bitirince "Sonraki" / "tamam"
   denir; konum diğer kattaki aynı merdiven olarak **tahmini** kabul edilir
   ("Merdivenle 1. kata geldiniz.") ve rota oradan okunur. İlk kart
   okumasıyla konum doğrulanır.

## Etiket eşleştirme (sahada)

Komutlar Windows CMD içindir; proje klasöründe çalıştırılır. Etiketler
birbirini beklemez: eşleştirilen her etiket hemen çalışır, diğerleri
"BEKLİYOR" olarak kalır.

### Önceki sürümden geçiş (veri temizliği gerekir)

Bu sürümde anahtarlar değişti (`Z_SAG_GIRIS` → `Z_BATI_GIRIS` ...). v12 ya da
önceki pilot verisi yüklü bir telefonda eski kayıtlar silinmez ve kartları
yeni anahtarlara verilmiş olduğundan yükleme durur:

```
[SAHA] Veri yüklenmedi.
[SAHA] HATA: "04:…" etiketi zaten dosyada olmayan "Sağ giriş" noktasına kayıtlı (node_id: …). Aynı etiket iki noktaya bağlanamaz; "Z_BATI_GIRIS" yüklenmedi. Eski kaydı silmek için uygulama verisini temizleyin (docs/pilot_a_blok.md).
```

Telefondaki veri değişmez. Uygulama verisini temizleyip yeniden başlatın.
**Bu komut telefondaki tüm uygulama verisini siler** (ayarlar dahil):

```cmd
adb shell pm clear com.example.flutter_blind_navigation
```

Aynı komut, telefonda eski test odaları (Giriş, Laboratuvar gibi) kayıtlıysa
da gerekir. Bu sürümden sonraki grafik değişikliklerinde (anahtarlar aynı
kaldıkça) `pm clear` gerekmez: yükleyici konumları anahtarla tanır, UID'ler ve
node_id korunur, dosyadan çıkarılan ara noktalar silinir.

**1. Pilot grafiğini yükle:**

```cmd
cd /d c:\tbitak\Flutter_Blind_Navigation
flutter devices
dart run tool\pilot_uid.dart hazirla
flutter run --debug -d CIHAZ_ID --dart-define-from-file=build\field_seed.define.json
```

`hazirla`, `build\field_seed.define.json` dosyasını pilot verisiyle yeniden
yazar ve boyutunu yazar: `Gradle komut satırında 5828 karakter (sınır
6000)`. Sınıra yakındır: dosyaya uzun metin eklenirse (`description`, not
alanları) `hazirla` durur. Temiz telefonda açılışta şu görünür:

```
[SAHA] Noktalar: 64 eklendi, 0 güncellendi, 0 aynı. Bağlantılar: 144 eklendi, 0 güncellendi, 0 aynı.
```

28 kartın hepsi bağlı olduğu için "Etiketi bağlı" satırı çıkmaz. Bağlama
dosyası boşsa: `Etiketi bağlı: 0/28. Bekleyen: ...` (merdiven ve asansörler
bu sayıma girmez).

**2. Etiketi okut, UID'yi gör.** Uygulamada NFC taramasını başlatın ve
etiketi okutun. Etiket bağlı değilse `flutter run` penceresinde şu satırlar
çıkar:

```
[NFC] Kayıtlı olmayan etiket. Eşleştirme UID: 04:A1:2B:9C:...
[NFC] Pilot konuma bağlamak için: dart run tool/pilot_uid.dart bagla KONUM 04:A1:2B:9C:...
```

**3. UID'yi konuma bağla.** İkinci bir CMD penceresinde UID'yi günlükten
birebir kopyalayın:

```cmd
dart run tool\pilot_uid.dart bagla P104 04:A1:2B:9C:...
```

Komut `tool\pilot_uids.json` dosyasını günceller ve define dosyasını yeniden
üretir.

**4. Uygulamayı yeniden başlat.** Değerler derlemeye gömüldüğü için hot reload
veya hot restart yetmez. `flutter run` penceresinde `q` ile çıkın ve aynı
komutu yeniden çalıştırın. Açılışta `[SAHA] Nokta güncellendi: "P104 ..."
(UID: ...)` görünür.

**5. Doğrula.** Etiketi yeniden okutun. Günlükte
`[NFC] Etiket UID: ... → P104 ... (node_id: ...)`, ekranda konum görünür.

Diğer komutlar:

```cmd
dart run tool\pilot_uid.dart liste
dart run tool\pilot_uid.dart degistir P104 YENI_UID
dart run tool\pilot_uid.dart kaldir P104
```

- `liste`: 36 konumu ve bağlı UID'leri (ya da BEKLİYOR; merdiven ve
  asansörler KARTSIZ) gösterir. Özet: `28/28 kartlı konumun etiketi bağlı, 0
  kart bekliyor; 8 merdiven/asansör kartsız.`
- `degistir`: etiket değiştiyse konumu yeni UID'ye bağlar.
- `kaldir`: yanlış bağlanan etiketin bağını kaldırır.

Aynı UID ikinci bir konuma bağlanamaz. Araç, bağlı olduğu konumu söyleyerek
reddeder. Ara noktalara, merdivenlere, asansörlere ve bilinmeyen anahtarlara
UID verilemez ("Merdivenlere ve asansörlere NFC kartı konmaz"); bağlama
dosyasında merdiven ya da asansör kaydı kalmışsa `hazirla` durur ve `kaldir`
komutunu önerir. Yükleyici de aynı UID'nin iki noktada olmasına ve dosya
dışındaki eski bir kayda bağlı UID'nin kullanılmasına izin vermez.
Veritabanında `node_nfc_id` ayrıca UNIQUE'tir.

## Geliştirici haritası ve kartsız deneme

Ana ekrandaki geliştirici menüsünde (yalnızca debug) **Kartsız rota denemesi**
bölümü vardır:

- **Neredesiniz? (konum)** ve **Nereye gitmek istiyorsunuz? (hedef)**
  listelerinden birer konum seçip **Rotayı hesapla**: kart okutmadan konum
  ayarlanır ve rota ana ekranda olduğu gibi hesaplanır (onay sorulmaz).
  **Yalnızca konumu ayarla** konumu değiştirir; hedef varsa rota oradan
  yeniden hesaplanır.
- **Düğüm haritasını aç**: veritabanındaki grafiği kat kat çizer. Noktalar
  kart durumuna göre renklidir: **yeşil** kartı bağlı, **sarı** kart
  bekliyor, **kırmızı** kart konmayacak (merdiven, asansör ve ara noktalar;
  ara noktalar küçük çizilir). Harf türü gösterir (O oda, G giriş, A asansör,
  M merdiven); kısa ok kapıya sırt verilince bakılan yöndür. Oklar yönlü
  bağlantılardır, üzerinde mesafe yazar; tek yönlü bağlantı turuncudur.
  Geçerli rota mavi kalın, konum mavi halka, hedef mor halkayla işaretlenir.
  Bir noktaya dokunmak ayrıntıyı (ad, anahtar, kat, kart, talimat, giden
  bağlantılar) ve **Buradayım (kartsız)** / **Buraya git** düğmelerini açar.
  Alttaki panel rota satırlarını, kat seçimi düğmelerini ve Tamam / Önceki /
  Tekrar et komutlarını gösterir; merdiven ve asansörden sonra "Tamam" kat
  değişimini tamamlar.

Harita yerleşimi verideki yön ve mesafelerden hesaplanır (koordinat yoktur);
ölçü hatası olan döngülerde çizim kayabilir, rota hesabı etkilenmez.
