# Saha verisi yükleme (debug)

Debug sürümünde, cihazdaki veritabanına nokta (NFC etiketi) ve yönlü bağlantı
verisi yüklemek için kullanılır. Release sürümünde hiçbir şey yapmaz.

İki yöntem vardır; aynı anda yalnızca biri verilebilir:

| Yöntem | Ne zaman | Girdi |
|---|---|---|
| Çok noktalı dosya (önerilen) | Bir katın tamamı, birden fazla nokta | `nodes` + `connections` içeren tek JSON dosyası |
| A Blok pilotu | Gerçek pilot rotaları; UID'ler sonradan bağlanır | [tool/pilot_a_blok.json](../tool/pilot_a_blok.json) + `tool/pilot_uid.dart` ([pilot_a_blok.md](pilot_a_blok.md)) |
| Eski iki noktalı yöntem | Yalnızca A → B denemesi | `FIELD_SEED_A_*` / `FIELD_SEED_B_*` anahtarları ([tool/field_seed.example.json](../tool/field_seed.example.json)) |

## Dosya biçimi

```json
{
  "description": "İsteğe bağlı açıklama",
  "nodes": [
    { "key": "A", "name": "...", "nfc_uid": "...", "floor": 0 },
    { "key": "B", "name": "...", "nfc_uid": "...", "floor": 0, "door_number": "..." },
    { "key": "C", "name": "...", "nfc_uid": "...", "floor": 0, "arrival_note": "..." }
  ],
  "connections": [
    { "from": "A", "to": "B", "distance_meters": 1, "direction": "forward" },
    { "from": "B", "to": "C", "distance_meters": 2, "direction": "left" }
  ]
}
```

**Nokta (`nodes`)**

| Alan | Zorunlu | Açıklama |
|---|---|---|
| `key` | evet | Noktanın sabit kimliği. Veritabanına (`node_key`) yazılır; nokta bununla tanınır, UID değişse de aynı kalır. Dosyada tekil olmalı. |
| `name` | evet | Kullanıcının sesle söyleyeceği ad. Dosyada ve veritabanındaki diğer noktalarda tekil olmalı. |
| `nfc_uid` | hayır | Etiketin UID'si; uygulamanın debug günlüğündeki `[NFC] ... Eşleştirme UID: ...` satırından **birebir** kopyalanmalı. Dosyada tekil olmalı. Yoksa nokta etiketsiz yüklenir (etiket sonra bağlanır). `waypoint`, `stairs` ve `elevator` noktalarında olamaz. |
| `floor` | evet | Kat, tam sayı. Zemin kat `0`. |
| `door_number` | hayır | Kapı numarası, **metin** olarak (tırnak içinde): `"0102"`, `"B-12"`. |
| `arrival_note` | hayır | Etiket okutulunca ("Konumunuz: …") ve hedefe varınca ad ile birlikte okunan ek not veya uyarı ("Dikkat: kapı ağır"). |
| `plan_code` | hayır | Kat planındaki kod (ör. `MA-Z-4`); yalnızca referans, okunmaz. |
| `kind` | hayır* | `room`, `entrance`, `elevator`, `stairs`, `waypoint`. `waypoint` etiketsiz ara noktadır: UID alamaz, sesli hedef olamaz. `stairs` ve `elevator` kartsızdır (tasarım): UID alamaz, kart bekleyen konum sayılmaz; rota merdivenin/asansörün önüne mesafeyle varır ve kullanıcı "tamam" deyince diğer kattan devam eder. |
| `facing` | hayır* | Kullanıcı türün tarif ettiği duruştayken ("kapıya sırtınızı verin") baktığı plan yönü, 0–359. |
| `transition` | hayır | Yalnızca `elevator`/`stairs`: aynı asansörün/merdivenin katlardaki noktalarını bağlayan grup adı (katta bir tane). |
| `stairs_guidance` | hayır | Yalnızca `stairs`: merdivenin önüne varınca okunan talimat (basamak sayısı, sahanlık dönüşü), ör. `"Önünüzde 10 basamak var. Çıktıktan sonra sağa dönüp 1 adım ilerleyin, tekrar sağa dönüp 10 basamak daha çıkın."`. Her katın merdiveni kendi yönünü (çıkış/iniş) taşır. Verildiyse boş olamaz. Yoksa genel cümle okunur: "Merdivenden yukarı çıkın ve 1. kata gelin." |

\* `heading` kullanan dosyada, bağlantısı başlayan her etiketli noktada `kind`
ve `facing` zorunludur.

**Bağlantı (`connections`)**: yönlüdür. `A → B` yazmak `B → A` oluşturmaz;
iki yönlü bir koridor için iki ayrı satır yazın veya (`heading` ile)
`"two_way": true` verin.

| Alan | Açıklama |
|---|---|
| `from`, `to` | Dosyadaki nokta anahtarları. Bir nokta kendisine bağlanamaz. |
| `distance_meters` | Metre, 0'dan büyük sayı (tırnaksız): `12.5`. |
| `direction` | `from` noktasında yapılacak sabit hareket: `forward`, `left`, `right`, `backward`, `up_stairs`, `down_stairs`, `up_elevator`, `down_elevator`. |
| `heading` | `direction` yerine: bağlantı boyunca yürüme yönü, plan derecesi (0 planın üstü, 90 sağı, 180 altı, 270 solu). Sağ/sol, ardışık yönlerden yürüyüş yönüne göre hesaplanır ve metreyle okunur. Bir dosyada ya hep `heading` ya hep `direction` kullanılır. |
| `two_way` | Yalnızca `heading` ile: ters yönü (yön + 180°) de oluşturur. |
| `door_side` | İsteğe bağlı: `to` noktasına bu yoldan varınca kapının tarafı: `left`, `right`, `front`. Varışta söylenir ("sağınızdaki kapı"). `two_way` ile yalnızca yazılan yöne uygulanır. |
| `note` | İsteğe bağlı: bu adımda okunan uyarı ("Dikkat: eşik var"). `two_way` ile iki yöne de uygulanır. |

Kat değişimi `heading` kullanan dosyada bağlantıyla değil `transition`
grubuyla tanımlanır. Merdiven/asansör için mesafe girilmez; kullanıcı diğer
kattaki etiketi okutunca rota oradan devam eder.

## Örneği yükleme (Windows CMD)

[tool/field_seed.synthetic.json](../tool/field_seed.synthetic.json) **tamamen
sentetiktir**: adlar, UID'ler (`SENTETIK-UID-A` gibi) ve mesafeler gerçek
değildir. Bu UID'ler hiçbir gerçek etiketle eşleşmez; örnek yalnızca
yüklemenin çalıştığını görmek içindir.

```cmd
cd /d c:\tbitak\Flutter_Blind_Navigation
flutter devices
dart run tool\field_seed_define.dart tool\field_seed.synthetic.json
flutter run --debug -d CIHAZ_ID --dart-define-from-file=build\field_seed.define.json
```

`CIHAZ_ID`, `flutter devices` çıktısında Android telefonun ikinci sütunudur.
Uygulama açılırken CMD penceresinde şu satırlar görünür:

```
[SAHA] Nokta eklendi: "Sentetik Nokta A" (UID: SENTETIK-UID-A, node_id: ...).
...
[SAHA] Noktalar: 3 eklendi, 0 güncellendi, 0 aynı. Bağlantılar: 2 eklendi, 0 güncellendi, 0 aynı.
```

Hata varsa `[SAHA] HATA: ...` satırları neyin yanlış olduğunu söyler ve hiçbir
şey yazılmaz.

### Gerçek kat verisi için

1. Sentetik dosyayı kopyalayın (ör. `copy tool\field_seed.synthetic.json tool\zemin_kat.json`)
   ve gerçek ad, UID, kat, ölçülmüş mesafe ve yönleri girin. Dosyayı UTF-8
   kaydedin.
2. `dart run tool\field_seed_define.dart tool\zemin_kat.json`
3. `flutter run --debug -d CIHAZ_ID --dart-define-from-file=build\field_seed.define.json`

Değerler derleme sırasında gömülür: dosyayı değiştirdikten sonra 2. ve 3.
adımları yeniden çalıştırın (hot reload/restart yetmez).

## Veriyle release APK

Release sürümü seed'i normalde yok sayar. Veriyi içeren bir APK için açık
izin verin (örn. telefona kurulacak deneme APK'sı):

```cmd
dart run toolield_seed_define.dart toolield_seed.json
flutter build apk --split-per-abi --dart-define-from-file=buildield_seed.define.json --dart-define=FIELD_SEED_RELEASE=true
```

APK ilk açılışta veriyi veritabanına yükler (sonraki açılışlarda değişiklik
yoksa "aynı" sayılır). APK etiket UID'lerini içerir; yalnızca ekip içinde
paylaşın.

## Neden ara adım (`field_seed_define.dart`)?

Flutter, `--dart-define-from-file` dosyasındaki her değeri `anahtar=değer`
metnine çevirir; iç içe listeler geçerli JSON olarak kalmaz. Betik seed
dosyasını boşluksuz JSON'a çevirir, gzip ile sıkıştırır ve Base64 olarak tek
bir `FIELD_SEED_JSON_GZ` değerine koyar. Uygulama açılışta bu değeri açıp
normal saha verisi yükleyicisine verir. Çıktı `build/` altına yazılır ve
git'e girmez. `tool/pilot_uid.dart` (`hazirla`, `bagla`, `degistir`,
`kaldir`) aynı fonksiyonu kullanır.

**Neden sıkıştırma:** Flutter define değerlerini Base64'e çevirip
`gradlew.bat` komut satırına koyar. Windows'ta cmd.exe'nin 8191 karakterlik
sınırı vardır. A Blok pilotu düz JSON olarak yaklaşık 8000 karakter tuttu ve
Gradle "The command line is too long" hatası verdi. Sıkıştırılmış hâli
yaklaşık 2400 karakterdir. Betik her yazımda boyutu yazdırır (UID
yazdırmaz). Sıkıştırıldıktan sonra da 6000 karakteri aşan veri yazılmaz;
seed dosyasını bölün.

Eski, düz `FIELD_SEED_JSON` define dosyaları da okunur. İki anahtar aynı
dosyada verilirse yükleme reddedilir.

## Yükleme kuralları

- Tüm yükleme tek bir transaction içindedir; bir adım başarısız olursa hiçbir
  değişiklik kalmaz.
- Çok noktalı dosyada nokta `key` ile tanınır (anahtarı olmayan eski bir kayıt
  aynı UID'yi taşıyorsa benimsenir). Aynı dosyayı tekrar yüklemek kayıt
  çoğaltmaz; değişen alanlar (ad, UID, kat, kapı numarası, varış notu, tür,
  duruş, geçiş, merdiven talimatı, mesafe, yön) güncellenir. Dosyada UID yoksa
  bağ kaldırılır (merdivenlerin ve asansörlerin eski kart bağları da böyle kalkar).
- Eski iki noktalı yöntemde nokta NFC UID ile tanınır.
- Bir UID dosyadaki noktalar arasında yer değiştirebilir. Dosyada olmayan bir
  kayda bağlı UID'yi başka noktaya vermek reddedilir.
- Çok noktalı dosya, kendi noktalarına dokunan bağlantıların tek kaynağıdır:
  dosyadan çıkarılan bağlantılar (ör. eski kısayollar) silinir. Dosyanın
  önceki sürümünden kalan anahtarlı etiketsiz ara noktalar da silinir; dosya
  dışındaki başka bir noktaya bağlı ara nokta korunur. Silinen her şey
  `[SAHA]` günlüğünde satır satır yazılır.
- Etiketli noktalar ve UID bağları hiçbir zaman silinmez. Dosyada olmayan
  diğer kayıtlara (ör. eski test odaları) ve birbirleri arasındaki
  bağlantılara dokunulmaz.
- Reddedilen veriler: tekrarlanan anahtar, NFC UID veya ad; boş alanlar; dosyada
  olmayan noktaya bağlantı; sıfır/negatif/metin mesafe; geçersiz yön; tam sayı
  olmayan kat; sayı olarak yazılmış kapı numarası; bilinmeyen alan adı;
  `<...>` yer tutucuları; veritabanında başka UID'ye kayıtlı aynı ad; ara
  noktada, merdivende veya asansörde `nfc_uid`; merdiven dışında `stairs_guidance`.
- Eski iki noktalı yöntem yalnızca adı yönetir; çok noktalı dosyadan gelen kat
  ve kapı numarasını silmez.

## Veritabanı sürümü

Şema sürümü 5'tir (`DatabaseService.schemaVersion`). Eski kurulumlar ilk
açılışta veri silinmeden taşınır:

- 1 → 2: `nodes` tablosuna `floor` ve `door_number`, eksikse `arrival_note`.
- 2 → 3: `node_nfc_id` boş olabilir hâle gelir (tablo aynı `node_id`'lerle
  yeniden kurulur; bağlantılar korunur). `nodes` tablosuna `node_key`
  (UNIQUE), `plan_code`, `node_kind`, `facing_heading`, `transition_group`;
  `node_connections` tablosuna `heading` eklenir.
- 3 → 4: `node_connections` tablosuna `door_side` ve `connection_note`,
  `settings` tablosu (konuşma hızı, adım uzunluğu). Sesli navigasyon dalının
  kendi sürüm 3'üyle açılmış bir telefonda (`node_note`, zorunlu UID) önce
  2 → 3 dönüşümü uygulanır ve `node_note` `arrival_note`'a taşınır.
- 4 → 5: `nodes` tablosuna `stairs_guidance` (merdiven talimatı).

Eski satırlarda yeni sütunlar boş (`NULL`) kalır. Yabancı anahtarlar
`onOpen`'da açılır (geçiş sırasında kapalıdır).
