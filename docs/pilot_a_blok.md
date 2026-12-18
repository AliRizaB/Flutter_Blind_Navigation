# İşletme Fakültesi A Blok pilot rotaları

Pilot verisi: [tool/pilot_a_blok.json](../tool/pilot_a_blok.json). Bu dosya
konumları, etiketsiz ara noktaları ve koridor bölümlerini içerir. **NFC UID'leri
bu dosyada yoktur.** Gerçek UID'ler ayrı bir dosyada, `tool/pilot_uids.json`
dosyasında tutulur ve [tool/pilot_uid.dart](../tool/pilot_uid.dart) ile bağlanır.

Kaynaklar:

- **Zemin kat:** `harita_zemin_kat_son.drawio` çizimi (oklardaki ölçüler).
  Çizimde olmayan bölümler `yol-tarifi.pdf` belgesinden (sahada ölçülmüş giriş
  ve kapı arası mesafeler) ve önceki pilottan gelir.
- **1. kat:** `kat_1_harita.drawio` çizimi (oklardaki ölçüler). Çizimde
  olmayan asansör bağı önceki pilottan gelir.
- **Giriş → asansör / merdiven (zemin):** plan
  `İŞLETME FAKÜLTESİ/A BLOK/1249028022Zemin_Kat.pdf`.

Yönler plana göredir: **0 = planın üstü, 90 = sağı, 180 = altı, 270 = solu.**
Sağ/sol talimatları bu yönlerden, rotadaki yürüyüş yönüne göre hesaplanır.
"2 numaralı giriş" plandaki sağ giriştir (`Z_SAG_GIRIS`), "1 numaralı giriş"
sol giriştir (`Z_SOL_GIRIS`; konum tanımlı, kartı henüz bağlanmadı).

Çizimin renk kuralı:

| Çizimdeki renk | Anlamı | Dosyada |
|---|---|---|
| Yeşil | NFC kartı olan nokta | `kind` ≠ `waypoint`, `facing` var, UID `tool/pilot_uids.json`'da |
| Kırmızı-pembe | Kartsız hayalet nokta | `kind: waypoint` |
| Kahverengi-sarı | Kart konacak; henüz takılmadı | `kind: room` (`Z_P101`, `Z_P110`, `Z_P111`, `Z_P118`, `Z_P122`); UID bağlanınca yeşil olur |
| Mavi | Merdiven | `kind: stairs`, **kart konmaz** (tasarım); `stairs_guidance` ile basamak talimatı |
| Açık mavi ok | Kat geçişi | Kenar değil; `transition` grubu |

Uygulamadaki geliştirici haritası aynı ayrımı üç renkle gösterir (bkz.
[Geliştirici haritası](#geliştirici-haritası-ve-kartsız-deneme)): **yeşil**
kartı bağlı, **sarı** kart bekliyor, **kırmızı** kart konmayacak (merdiven ve ara noktalar).

Anahtarlar değiştirilmez: yükleyici noktaları `node_key` ile tanır; anahtar
değişirse aynı UID iki kayıtta çakışır. Bu yüzden `P104` ve `P114` düz
anahtardır, diğer zemin kat noktaları `Z_` ile başlar.

## Konumlar (17: 13 kartlı, 4 kartsız merdiven)

13 kartlı konumdan 7'sinin kartı takılı ve bağlı (`tool/pilot_uids.json`);
6'sı kart bekliyor. Dört merdivene kart konmaz.

| Anahtar | Dosyadaki ad | Plan kodu | Kat | Kart | Duruş (`facing`) |
|---|---|---|---|---|---|
| `Z_SAG_GIRIS` | Sağ giriş | — (2 numaralı giriş, iç kapı tarafı) | 0 | bağlı | 270 (binanın içine) |
| `Z_SOL_GIRIS` | Sol giriş | — (1 numaralı giriş) | 0 | bekliyor | 90 (çizimdeki yönden türetildi) |
| `P104` | P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan odası | MA-Z-4 (bkz. not) | 0 | bağlı | 180 |
| `P114` | P114 Dr. Öğr. Üyesi Alpaslan Kibar odası, Doç. Dr. Faruk Dursun odası | MA-Z-14 (bkz. not) | 0 | bağlı | 0 |
| `Z_SAG_ASANSOR` | Zemin kat sağ asansör | — | 0 | bağlı | 0 |
| `Z_SAG_ORTA_MERDIVEN` | Zemin kat sağ giriş merdiveni | — | 0 | **yok** | 90 |
| `Z_SOL_GIRIS_MERDIVEN` | Zemin kat sol giriş merdiveni | — | 0 | **yok** | 270 |
| `Z_P101` | P101 Doç. Dr. Metin Dinçer odası | — | 0 | bekliyor | 180 |
| `Z_P110` | P110 Dr. Öğr. Üyesi S.M. Rasheed Jahangir odası | — | 0 | bekliyor | 180 |
| `Z_P111` | P111 Arş. Gör. Dr. Emre Erol odası, Dr. Öğr. Üyesi Emrullah Tan odası | — | 0 | bekliyor | 0 |
| `Z_P118` | P118 Doç. Dr. Gökçen Turan odası, Dr. Öğr. Üyesi Ahmet Karakiraz odası | — | 0 | bekliyor | 0 |
| `Z_P122` | P122 Dr. Öğr. Üyesi Mustafa Koç'un odası | — | 0 | bekliyor | 0 |
| `P204` | P204 | MA-K1-4 | 1 | bağlı | 180 |
| `P214` | P214 | MA-K1-14 | 1 | bağlı | 0 |
| `K1_SAG_ASANSOR` | 1. kat sağ asansör | — | 1 | bağlı | 0 |
| `K1_SAG_ORTA_MERDIVEN` | Kat 1 sağ giriş merdiveni | — | 1 | **yok** | 90 |
| `K1_SOL_GIRIS_MERDIVEN` | Kat 1 sol giriş merdiveni | — | 1 | **yok** | 270 |

Telefon kullanıcının hangi yöne baktığını bilmez. Bu yüzden rotanın ilk adımı
etiketteki fiziksel bir referansla başlar ("kapıya sırtınızı verin"). Sonraki
dönüşler yürüyüş yönüne göre söylenir. Asansör ve merdivenin her katta ayrı
konum kimliği vardır; aynı geçişin iki katı `transition` grubuyla
(`SAG_ASANSOR`, `SAG_ORTA_MERDIVEN`, `SOL_GIRIS_MERDIVEN`) eşlenir.

**Okunan adlar.** Uygulamanın söylediği her ad (rota metni, onay sorusu,
"Konumunuz", varış cümlesi, yer listesi) kısa adı kullanır: oda kodu ve
unvansız kişi adları, ör. "P104 (Oğuzhan Arı ve Burak Arslan)". Unvanlar
("Prof. Dr.", "Doç. Dr.", "Dr. Öğr. Üyesi", "Arş. Gör.") hiç okunmaz; dosyadaki
tam ad değişmez ve unvanla söylenen hedef de eşleşir. Kişi adı olmayan adlar ("P211
kapısı", "Sağ giriş") değişmez. Kullanıcı hedefi oda koduyla ("P104", "104",
"pe 104"), kişinin adıyla ("Oğuzhan Arı", "Faruk Dursun") ya da ikisiyle
söyleyebilir. Birden fazla yere uyan bir söz (ör. iki odada geçen bir
soyadı) kısa adlarla seçenek olarak okunur: "Oda kodunu ya da kişinin adını
söyleyin." 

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
istemezler (zemin katta 18: P102, P103, P106–P109, P112, P113, P115–P117,
P119–P121 kapıları, iki kavşak ve P101 / P110 köşeleri). Telefon onlara
ulaşıldığını varsaymaz. Talimat yalnızca sırayı ve yaklaşık mesafeyi söyler.
Konum yalnızca gerçek bir NFC okumasıyla doğrulanır (merdivenden sonra
tahmini konum için bkz. kat değiştirme). 1. katta 23 ara nokta vardır
(P201–P203, P205–P213, P215–P222 kapıları ve P201 / P210 / P211 köşeleri).

Ara noktaların okunan adları dosyadan gelir: 2 numaralı giriş kavşağı "Sağ
girişin 4,5 metre ilerisi", 1 numaralı giriş kavşağı "Sol girişin 4,1 metre
ilerisi", köşeler "P101 köşesi", "P110 köşesi", "Kat 1 P201 köşesi" gibi.

Dosya: 58 nokta (17 konum ve 41 ara nokta; zemin kat 30, 1. kat 28), 59
bağlantı satırı (`two_way` ile 118 yönlü kenar).

Zemin kat bölümleri (metre, yürüme yönü):

| Bölüm | Mesafe | Yön (plan) | Kaynak |
|---|---|---|---|
| Sağ giriş → 2 numaralı giriş kavşağı | 4,50 | 270 (binanın içine) | belge |
| Kavşak → P101 koridoru köşesi | 2,50 | 0 (sağa) | belge |
| Köşe → P101 kapısı | 3,25 | 270 (sola) | belge (çizimde bu ok yanlış yerde; bkz. açık noktalar) |
| P101 → P102 → P103 → P104 | 3,60 + 3,70 + 3,20 | 270 | belge |
| P104 → P106 (P105 elektrik odası, önünde engel; atlanır) | 6,90 | 270 | belge |
| P106 → P107 → P108 → P109 → P110 | 3,85 + 3,15 + 3,60 + 3,60 | 270 | belge |
| P110 → P110 koridoru köşesi | 4,50 | 270 | çizim |
| P110 koridoru köşesi → 1 numaralı giriş kavşağı | 2,50 | 180 | çizim |
| Sol giriş → 1 numaralı giriş kavşağı | 4,10 | 90 (binanın içine) | çizim |
| 1 numaralı giriş kavşağı → P111 | 3 | 180 | belge |
| P111 → P112 → P113 → P114 | 3,40 + 3,70 + 3,70 | 90 | belge |
| P114 → P115 → … → P122 | 3,70 + 3,30 + 3,60 + 3,90 + 3,20 + 3,50 + 3,40 + 3,40 | 90 | çizim |
| 2 numaralı giriş kavşağı → P122 kapısı | 3 | 180 (sola) | belge |
| P104 → P118 kapısı (üst/alt koridor geçidi) | 6,50 | 180 | çizim |
| 2 numaralı giriş kavşağı → sağ giriş merdiveni | 2,50 | 270 | plan toplamı 7 − 4,50 |
| 1 numaralı giriş kavşağı → sol giriş merdiveni | 0,50 | 90 | çizim (yeni) |
| Sağ giriş → sağ asansör | 7 | 180 | plan |

Grafik artık döngülüdür: üst koridor, P104 ↔ P118 geçidi, alt koridor ve 2
numaralı giriş kavşağı bir halka oluşturur. Rota planlayıcı en kısa yolu
seçer; P104 → P114 geçitten (6,50 + 14,50 = **21 m**), sağ girişten P114'e
alt koridorun sağ ucundan (**35,50 m**) gidilir. 1 numaralı giriş kavşağı
üzerinden P104 → P114 artık 28,10 + 13,80 = 41,90 m'dir (P110 köşe
modeliyle eski 37,90 m'den 4 m uzun) ve en kısa yol değildir.

Bilerek eklenmeyenler:

- **Orta geçit (1. kat):** çizimde yok; eklenmedi.
- **P105:** P104 → P105 → P106 mesafeleri çizimde "unknown". P105 atlanıp
  belgedeki tek 6,90 m bölüm korundu.
- **1. kat oda sahipleri:** 1. kat çiziminde adlar henüz doldurulmamış; P204
  ve P214 yalnızca kodla okunur.
- Eski plana dayalı zemin kat kısayolları kaldırıldı: merdiven önünden alt
  koridora 3 m, alt koridor ucundan asansöre 6,5 m, P104 koridorunda 25 m ve
  kapıya 1 m yaklaşma bölümleri.

Önceki sürümle farklar: P121–P122 artık ölçülü (3,40 m), P122 çıkmaz uç
değil; belgedeki "karşı karşıya 6 m" önceki sürümde kullanılmamıştı, çizimde
P104 ↔ P118 geçidi (6,50 m) olarak var; P110 → kavşak 3 m yerine köşe üzerinden
4,50 + 2,50 = 7 m.

Bu sürümde (iki katlı önceki dosyaya göre): sol giriş merdiveni iki katta da
`stairs` oldu (`SOL_GIRIS_MERDIVEN` grubu; zeminde 1 numaralı kavşaktan 0,50
m, 1. katta eski sol merdiven kavşağının yerinde); beş sarı nokta ara
noktadan odaya (`room`) döndü; P104, P114 ve sarı odaların adlarına kişi
adları, dört merdivene `stairs_guidance` eklendi; merdivenler kartsız oldu.
Koridor ölçüleri değişmedi.

Bütün bölümler iki yönlüdür (`two_way`): ters yön, yön + 180° ile otomatik
üretilir. Katlar arasında grafik kenarı yoktur: merdiven basamak mesafesi ya
da asansör süresi tahmin edilmez.

1. kat bölümleri (`kat_1_harita.drawio`; yapı zemin katın aynası: üst koridor
P201–P210, alt koridor P211–P222, iki uçta merdiven kavşağı):

| Bölüm | Mesafe | Yön (plan) | Kaynak |
|---|---|---|---|
| Sağ giriş merdiveni → P201 köşesi | 2,50 | 0 | çizim |
| P201 köşesi → P201 | 3,25 | 270 | çizim |
| P201 → P202 → P203 → P204 | 3,60 + 3,70 + 3,20 | 270 | çizim |
| P204 → P205 → P206 → P207 → P208 → P209 | 3,20 + 3,20 + 3,20 + 3,15 + 3,60 | 270 | çizim |
| P209 → P210 | 2,50 | 270 | çizim |
| P210 → P210 köşesi | 3,25 | 270 | çizim (çizimde `K1_P10`; bkz. varsayımlar) |
| P210 köşesi → sol giriş merdiveni | 2,50 | 180 | çizim |
| Sol giriş merdiveni → P211 | 3 | 180 | çizim |
| P211 köşesi → P211 (bağlantısız uç) | 2,50 | 90 | çizim |
| P211 → P212 → P213 → P214 | 3,40 + 3,70 + 3,70 | 90 | çizim |
| P214 → P215 → … → P222 | 3,70 + 3,30 + 3,60 + 3,60 + 3,20 + 3,50 + 3,40 + 3,40 | 90 | çizim |
| Sağ giriş merdiveni → P222 | 3 | 180 | çizim |
| P222 → 1. kat sağ asansör | 6,50 | 90 | önceki pilot (çizimde yok) |

Önceki 1. kat grafiğindeki ara noktalar (`K1_MERDIVEN_ONU`,
`K1_P204_KORIDOR_UCU`, `K1_P214_KORIDOR_UCU`, `K1_P204_HIZASI`,
`K1_P214_HIZASI`) ve 25 m'lik koridor / 1 m'lik kapıya yaklaşma bölümleri
kaldırıldı. 1. katta P204 üst, P214 alt koridordadır; aralarındaki en kısa yol
sol giriş merdiveninin önünden geçer. Orta geçit 1. katta yine yoktur.

### Toplamlar

| Güzergâh | Değer | Kaynak / not |
|---|---|---|
| Sağ giriş → P104 | 20,75 | belge |
| P104 ↔ P114 | 21 | P118 geçidinden (önceki sürüm: 37,90, 1 numaralı giriş kavşağından) |
| Sağ giriş → asansör / sağ merdiven | 7 / 7 | plan |
| Sağ giriş → sol merdiven | 49,35 | üst koridor ve 1 numaralı kavşak üzerinden |
| Sağ giriş → P114 | 35,50 | sağ kavşak → P122 → alt koridor (önceki: 58,65) |
| Sol giriş → P114 / P104 | 17,90 / 32,20 | çizim |
| P104 → merdiven / asansör | 18,75 / 27,75 | |
| P114 → merdiven / asansör | 33,50 / 42,50 | alt koridorun sağ ucundan (önceki: 56,65 / 65,65) |
| Asansör ↔ merdiven | 14 | Sağ giriş üzerinden (eski plan değeri 10 m) |
| P204 → asansör / merdiven | 25,75 / 16,25 | 1. kat çizimi (önceki: 38 / 29) |
| P204 → sol merdiven | 24,60 | P210 köşesi üzerinden |
| P214 → asansör / merdiven | 34,20 / 30,70 | 1. kat çizimi, alt koridorun sağ ucundan (önceki: 11 / 8) |
| 1. kat asansör ↔ merdiven | 9,50 | P222 üzerinden (önceki: 10) |
| P204 ↔ P214 | 38,40 | sol giriş merdiveninin önünden (önceki: 36, sağ uçtan) |

Sesli yönlendirmede mesafeler "yaklaşık" diye ve bir ondalıkla söylenir
(20,75 → "yaklaşık 20,8 metre"). Bu tablo
[test/pilot/pilot_a_blok_test.dart](../test/pilot/pilot_a_blok_test.dart)
içinde de doğrulanır.

### Sahada doğrulanacak varsayımlar

Aşağıdakileri sahada kontrol edin ve gerekirse `tool/pilot_a_blok.json`
dosyasında `facing`/`heading`/`distance_meters` değerlerini düzeltin:

1. **Sağ merdiven:** çizimdeki "Z_sag_giris_merdiven" oku (2 numaralı giriş
   kavşağından batıya, mesafe "unknown") mevcut `Z_SAG_ORTA_MERDIVEN` sayıldı.
   Kavşaktan 2,5 m ölçülmedi; plandaki 7 m toplamdan çıkarıldı. Merdiven
   başının sağ uçtaki hole baktığı varsayıldı (`facing: 90`). Farklı bir
   merdivense ayrı nokta gerekir.
2. **P104 ↔ P118 geçidi (6,50 m):** P104 ↔ P114 yolunu 37,90 m'den 21 m'ye
   indirir. Geçidin görme engelli bir kullanıcı için açık ve güvenli olduğu
   sahada doğrulanmalı. Değilse bu bağlantı kaldırılır.
3. **P110 mesafesi:** önceki pilot P110 → kavşak 3 m; çizim köşe üzerinden 7 m
   (4,50 + 2,50). Çizim esas alındı.
4. **P101 köşesi → P101 (3,25 m):** çizimde `Z_sag_giris → Z_sag_giris_ilerisi`
   oku iki kez var; ikincisi bu bölümün yerinde duruyor. Önceki pilottaki 3,25
   m kullanıldı.
5. **Sol giriş duruşu:** `facing: 90` çizimdeki yönden türetildi (girişe sırt
   verince binanın içine, planın sağına bakılır). Kartı okutup ilk talimatı
   sahada deneyin.
6. **Asansör:** yalnızca sağ giriş etiketinden 7 m (planın altına doğru)
   bağlı. Kavşaktan ya da P122 tarafından doğrudan yol ölçülmediği için
   asansöre giden rotalar sağ girişten geçer. Asansör kapısının hole, yani
   planın üstüne baktığı varsayıldı (`facing: 0`).
7. **Kapılar:** P104 kapısı üst koridorda, P114 kapısı alt koridorda. Ölçüler
   kapıya kadar olduğu için ayrı kapıya yaklaşma adımı yok.
8. **Plan kodları:** yukarıdaki nota bakın (P104 = MA-Z-8?, P114 = MA-Z-21?).
9. **`K1_P211_KOSESI`:** çizimde yalnızca köşe → P211 (2,50 m) oku var;
   köşe başka bir yere bağlı değil, sol merdiven oku doğrudan P211'e (3 m)
   gidiyor. Bağlantısız uç olarak eklendi; rotayı etkilemez. Ok aslında sol
   merdivenden köşeye gidiyorsa P211 bölümü 2,50 m uzar.
10. **Yazım hatası:** çizimde `K1_P210_kosesi → K1_P10` (3,25 m) var;
    `K1_P210` olarak okundu.
11. **1. kat asansörü:** çizimde yok; önceki pilottaki 6,50 m bağ P222'ye
    taşındı (planın sağına, 90). Asansör kapısının yönü önceki pilottaki gibi
    `facing: 0` kaldı. Ancak asansöre P222'den doğuya yürünerek varılıyorsa
    kapı batıya (270) bakıyor olabilir; o durumda asansörden başlayan
    rotaların ilk dönüşü ("Sola dönün" yerine "düz") değişir. Sahada kontrol
    edin.
12. **1. kat sağ merdiven:** çizimdeki `K1_sag_giris_merdiven` mevcut
    `K1_SAG_ORTA_MERDIVEN` sayıldı (aynı `SAG_ORTA_MERDIVEN` grubu; node_id
    korunur, eski kart bağı kaldırıldı).
13. **Merdiven talimatları:** dört merdivenin `stairs_guidance` metni veriden
    okunur ("Önünüzde 10 basamak var. Çıktıktan sonra sağa dönüp 1 adım
    ilerleyin, tekrar sağa dönüp 10 basamak daha çıkın."; 1. katta iniş için
    "sola"). Sağ ve sol merdivenin metni aynı; iki merdivenin basamak sayısı
    ve dönüş yönü sahada sayılmalı (sol merdiven aynası olabilir).
14. **Sol giriş merdiveni:** 1 numaralı kavşaktan 0,50 m doğuya (90) ve
    `facing: 270` çizimden. Sağ girişten 49,35 m uzakta olduğu için ancak
    sol taraftan gelinirken en yakın merdiven olur.
15. **Merdiven sonrası tahmini konum:** "tamam" denince kullanıcı diğer
    kattaki aynı merdivenin önünde sayılır ve rota oradan okunur. Merdivenin
    sahanlığından çıkış yönü (`facing`) sahada kontrol edilmeli; yanlışsa
    merdivenden sonraki ilk dönüş yanlış söylenir.
16. **Sarı odalar:** `facing` değerleri (P101, P110: 180; P111, P118, P122:
    0) koridor tarafından türetildi; kartlar takılınca ilk talimatla
    doğrulayın.

## Yönlendirme akışı

**Aynı kat.** Koridor yürüyüşü, karşıya geçiş ve dönüşler ayrı adımlar olarak
okunur. Aynı yönde devam eden ve kartı bağlı olmayan bir noktadan (ara nokta,
kart bekleyen oda, merdiven) geçen bölümler tek adımda birleşir. 5 adımı
(yaklaşık 3 m) geçmeyen kısa adım "tamam" beklenmeden sonrakiyle birlikte
okunur. Örnekler (ekrandaki metin):

Sağ giriş → P104 (yaklaşık 20,8 m, 3 adım):

1. Giriş kapısına sırtınızı verin. Yaklaşık 4,5 metre düz ilerleyin. Sonraki
   nokta: Sağ girişin 4,5 metre ilerisi.
2. Sağa dönün ve yaklaşık 2,5 metre ilerleyin. Sonraki nokta: P101 köşesi.
3. Sola dönün ve yaklaşık 13,8 metre ilerleyin (P101, P102, P103 kapılarını
   geçerek). Varış noktası: P104 (Oğuzhan Arı ve Burak Arslan). Kapıdaki
   etiketi okutun.

P104 → P114 (yaklaşık 21 m, 2 adım; geçitten):

1. Kapıya sırtınızı verin. Yaklaşık 6,5 metre düz ilerleyin. Sonraki nokta:
   P118 (Gökçen Turan ve Ahmet Karakiraz).
2. Sağa dönün ve yaklaşık 14,5 metre ilerleyin (P117, P116, P115 kapılarını
   geçerek). Varış noktası: P114 (Alpaslan Kibar ve Faruk Dursun).

Sağ giriş → P114 (yaklaşık 35,5 m, 3 adım):

1. Giriş kapısına sırtınızı verin. Yaklaşık 4,5 metre düz ilerleyin.
2. Sola dönün ve yaklaşık 3 metre ilerleyin (P122 kapısı).
3. Sağa dönün ve yaklaşık 28 metre ilerleyin. Kapıdaki etiketi okutun.

Sol giriş → P104 (yaklaşık 32,2 m, 3 adım):

1. Giriş kapısına sırtınızı verin. Yaklaşık 4,1 metre düz ilerleyin.
2. Sola dönün ve yaklaşık 2,5 metre ilerleyin (P110 köşesi).
3. Sağa dönün ve yaklaşık 25,6 metre ilerleyin (P110 ve P109–P106 kapılarını
   geçerek). Kapıdaki etiketi okutun.

P204 → P214 (1. kat, yaklaşık 38,4 m, 3 adım; sol giriş merdiveninin önünden):

1. Kapıya sırtınızı verin. Sağa dönün ve yaklaşık 22,1 metre ilerleyin (P205–
   P210 kapılarını geçerek P210 köşesine).
2. Sola dönün ve yaklaşık 5,5 metre ilerleyin (sol merdivenin önünden P211
   kapısına).
3. Sola dönün ve yaklaşık 10,8 metre ilerleyin. Kapıdaki etiketi okutun.

P204 → Kat 1 sağ giriş merdiveni (yaklaşık 16,3 m, 2 adım):

1. Kapıya sırtınızı verin. Sola dönün ve yaklaşık 13,8 metre ilerleyin (P201
   köşesine).
2. Sağa dönün ve yaklaşık 2,5 metre ilerleyin. Varış noktası: Kat 1 sağ
   giriş merdiveni. Ardından merdiven talimatı okunur (kart yok).

Varış, hedef kapının etiketi okununca doğrulanır. Yoldaki ya da yol dışındaki
başka bir etiket okunursa hedef korunur ve rota o noktadan yeniden hesaplanır.

**Kat değiştirme.**

1. Hedef başka kattaysa uygulama yalnızca **en yakın merdiveni ve en yakın
   asansörü** sunar; adlarını okumaz: "Merdivenle mi, asansörle mi gitmek
   istersiniz? Merdiven: yaklaşık 7 metre uzakta. Asansör: …". Kullanıcı
   "merdiven" ya da "asansör" der veya iki düğmeden birine dokunur. Asansör
   kartı bağlı değilse asansör sunulmaz; merdivenler kart beklemediği için
   her zaman sunulur. Tek tür kalırsa soru sorulmadan en yakını seçilir.
   Yolculuğun başında iki kattaki toplam yürüyüş bir kez söylenir ("Toplam
   yol yaklaşık 37,7 metre; arada merdivenle kat değiştireceksiniz."); kart
   okunduğunda ya da kat değiştiğinde toplam yeniden söylenmez.
2. **Asansör (kartlı):** rota asansör etiketine kadar okunur. Etiket okununca
   "Asansörle yukarı çıkın ve 1. kata gelin." denir ve diğer kattaki etiket
   beklenir. Aynı kattaki etiketi tekrar okutmak katı değiştirmez ("Hâlâ zemin
   kattasınız; kat değişmedi."). Hedef kattaki herhangi bir eşleştirilmiş
   etiket okununca konum doğrulanır ve rota oradan devam eder.
3. **Merdiven (kartsız):** rota merdivenin önüne kadar mesafeyle okunur;
   merdivene varan adım kısa da olsa ayrı okunur ve "Merdivenin başına gelince
   "tamam" deyin" ile biter. "Tamam" denince merdivenin talimatı
   (`stairs_guidance`) **ayrı bir adım** olarak okunur ve "Merdiveni bitirip
   1. kata gelince "tamam" deyin." söylenir; mikrofon açılır. (Adım ekranı
   açıkken "tamam" istenmez ve mikrofon açılmaz: "Sonraki adımda merdiven
   talimatı var." / "… gelince sonraki adıma geçin." denir, kullanıcı
   "Sonraki adım" düğmesine dokunur.) Kullanıcı "tamam"
   deyince konum, diğer kattaki aynı merdiven olarak **tahmini** kabul edilir
   ("Merdivenle 1. kata geldiniz. Tahmini konumunuz: Kat 1 sağ giriş
   merdiveni.") ve rota oradan okunur. Ekranda "Tahmini konum (merdivenle)"
   görünür; ilk kart okumasıyla konum doğrulanır. Kullanıcı zaten merdivenin
   önündeyse talimat hemen okunur ve "tamam" beklenir.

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

**1. Pilot grafiğini yükle:**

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
[SAHA] Noktalar: 58 eklendi, 0 güncellendi, 0 aynı. Bağlantılar: 118 eklendi, 0 güncellendi, 0 aynı.
[SAHA] Etiketi bağlı: 7/13. Bekleyen: Z_SOL_GIRIS, Z_P101, Z_P110, Z_P111, Z_P118, Z_P122.
```

(Depodaki `tool/pilot_uids.json` ile. Bağlama dosyası boşsa: `Etiketi bağlı:
0/13.` Merdivenler bu sayıma girmez.)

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
noktalar ve kısayollar telefondan silinir; merdivenlerdeki eski kart bağları
kaldırılır. İki katlı önceki sürümü (v7 derlemesi) yüklü telefonda bu sürüme
geçişte açılışta şunlar beklenir (UID'ler kısaltıldı):

```
[SAHA] Nokta güncellendi: "P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan odası" (UID: …, node_id: …; node_name).
[SAHA] Nokta güncellendi: "P114 Dr. Öğr. Üyesi Alpaslan Kibar odası, Doç. Dr. Faruk Dursun odası" (UID: …, node_id: …; node_name).
[SAHA] Nokta güncellendi: "Zemin kat sağ giriş merdiveni" (kartsız merdiven, node_id: …; node_name, node_nfc_id, stairs_guidance).
[SAHA] Nokta eklendi: "Zemin kat sol giriş merdiveni" (kartsız merdiven, node_id: …).
[SAHA] Nokta güncellendi: "P101 Doç. Dr. Metin Dinçer odası" (etiket bağlı değil, node_id: …; node_name, door_number, node_kind, facing_heading).
...
[SAHA] Nokta güncellendi: "Kat 1 sağ giriş merdiveni" (kartsız merdiven, node_id: …; node_name, node_nfc_id, stairs_guidance).
[SAHA] Nokta güncellendi: "Kat 1 sol giriş merdiveni" (kartsız merdiven, node_id: …; node_kind, facing_heading, transition_group, stairs_guidance).
[SAHA] Bağlantı eklendi: Sol girişin 4,1 metre ilerisi → Zemin kat sol giriş merdiveni, 0.5 m, yön 90°.
[SAHA] Bağlantı eklendi: Zemin kat sol giriş merdiveni → Sol girişin 4,1 metre ilerisi, 0.5 m, yön 270°.
[SAHA] Noktalar: 1 eklendi, 14 güncellendi, 43 aynı. Bağlantılar: 2 eklendi, 0 güncellendi, 116 aynı.
[SAHA] Etiketi bağlı: 7/13. Bekleyen: Z_SOL_GIRIS, Z_P101, Z_P110, Z_P111, Z_P118, Z_P122.
```

14 güncelleme: P104, P114, beş sarı oda (ara noktadan odaya), dört merdiven
ve dört ara noktanın adı. Çizim öncesi pilot grafiğinden (daha eski sürüm)
geçişte özet: `Noktalar: 34 eklendi, 11 güncellendi, 13 aynı, 5 silindi.
Bağlantılar: 82 eklendi, 0 güncellendi, 36 aynı, 18 silindi.`

Sol giriş ve sarı oda kartları takılınca: `dart run tool\pilot_uid.dart bagla
Z_SOL_GIRIS UID` (sarı odalar için `Z_P101`, `Z_P110`, `Z_P111`, `Z_P118`,
`Z_P122`).

Diğer komutlar:

```cmd
dart run tool\pilot_uid.dart liste
dart run tool\pilot_uid.dart degistir P104 YENI_UID
dart run tool\pilot_uid.dart kaldir P104
```

- `liste`: 17 konumu ve bağlı UID'leri (ya da BEKLİYOR; merdivenler
  KARTSIZ) gösterir. Özet: `7/13 kartlı konumun etiketi bağlı, 6 kart
  bekliyor; 4 merdiven kartsız.`
- `degistir`: etiket değiştiyse konumu yeni UID'ye bağlar.
- `kaldir`: yanlış bağlanan etiketin bağını kaldırır.

Aynı UID ikinci bir konuma bağlanamaz. Araç, bağlı olduğu konumu söyleyerek
reddeder. Ara noktalara, merdivenlere ve bilinmeyen anahtarlara UID
verilemez; bağlama dosyasında merdiven kaydı kalmışsa `hazirla` durur ve
`kaldir` komutunu önerir. Yükleyici
de aynı UID'nin iki noktada olmasına ve dosya dışındaki eski bir kayda bağlı
UID'nin kullanılmasına izin vermez. Veritabanında `node_nfc_id` ayrıca
UNIQUE'tir.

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
  bekliyor, **kırmızı** kart konmayacak (merdiven ve ara noktalar; ara
  noktalar küçük çizilir). Harf türü gösterir (O oda, G giriş, A asansör, M merdiven); kısa
  ok kapıya sırt verilince bakılan yöndür. Oklar yönlü bağlantılardır,
  üzerinde mesafe yazar; tek yönlü bağlantı turuncudur. Geçerli rota mavi
  kalın, konum mavi halka, hedef mor halkayla işaretlenir. Bir noktaya
  dokunmak ayrıntıyı (ad, anahtar, kat, kart, talimat, giden bağlantılar)
  ve **Buradayım (kartsız)** / **Buraya git** düğmelerini açar. Alttaki
  panel rota satırlarını, kat seçimi düğmelerini ve Tamam / Önceki / Tekrar
  et komutlarını gösterir; merdivenden sonra "Tamam" kat değişimini
  tamamlar.

Harita yerleşimi verideki yön ve mesafelerden hesaplanır (koordinat yoktur);
ölçü hatası olan döngülerde çizim kayabilir, rota hesabı etkilenmez.

