# Saha verisi yükleme (debug)

Debug sürümünde, cihazdaki veritabanına nokta (NFC etiketi) ve yönlü bağlantı
verisi yüklemek için kullanılır. Release sürümünde hiçbir şey yapmaz.

İki yöntem vardır; aynı anda yalnızca biri verilebilir:

| Yöntem | Ne zaman | Girdi |
|---|---|---|
| Çok noktalı dosya (önerilen) | Bir katın tamamı, birden fazla nokta | `nodes` + `connections` içeren tek JSON dosyası |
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
| `key` | evet | Yalnızca bu dosyada, bağlantılarda kullanılan sabit anahtar. Dosyada tekil olmalı. |
| `name` | evet | Kullanıcının sesle söyleyeceği ad. Dosyada ve veritabanındaki diğer noktalarda tekil olmalı. |
| `nfc_uid` | evet | Etiketin UID'si; uygulamanın debug günlüğündeki `[NFC] ... Eşleştirme UID: ...` satırından **birebir** kopyalanmalı. Dosyada tekil olmalı. |
| `floor` | evet | Kat, tam sayı. Zemin kat `0`. |
| `door_number` | hayır | Kapı numarası, **metin** olarak (tırnak içinde): `"0102"`, `"B-12"`. |
| `arrival_note` | hayır | Hedefe varınca ad ile birlikte okunan ek not. |

**Bağlantı (`connections`)**: yönlüdür. `A → B` yazmak `B → A` oluşturmaz;
iki yönlü bir koridor için iki ayrı satır yazın.

| Alan | Açıklama |
|---|---|
| `from`, `to` | Dosyadaki nokta anahtarları. Bir nokta kendisine bağlanamaz. |
| `distance_meters` | Metre, 0'dan büyük sayı (tırnaksız): `12.5`. |
| `direction` | `from` noktasında yapılacak hareket: `forward`, `left`, `right`, `backward`, `up_stairs`, `down_stairs`, `up_elevator`, `down_elevator`. |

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

## Neden ara adım (`field_seed_define.dart`)?

Flutter, `--dart-define-from-file` dosyasındaki her değeri `anahtar=değer`
metnine çevirir; iç içe listeler geçerli JSON olarak kalmaz. Betik seed
dosyasını tek bir `FIELD_SEED_JSON` metin değerine koyar. Çıktı `build/`
altına yazılır ve git'e girmez.

Değer derleme komutuyla taşındığı için çok büyük dosyalar Windows komut satırı
sınırına (~32 000 karakter) takılabilir; bir kat için sorun olmaz.

## Yükleme kuralları

- Tüm yükleme tek bir transaction içindedir; bir adım başarısız olursa hiçbir
  değişiklik kalmaz.
- Nokta NFC UID ile tanınır. Aynı dosyayı tekrar yüklemek kayıt çoğaltmaz;
  değişen alanlar (ad, kat, kapı numarası, varış notu, mesafe, yön) güncellenir.
- Dosyada olmayan kayıtlara dokunulmaz, hiçbir kayıt silinmez.
- Reddedilen veriler: tekrarlanan anahtar, NFC UID veya ad; boş alanlar; dosyada
  olmayan noktaya bağlantı; sıfır/negatif/metin mesafe; geçersiz yön; tam sayı
  olmayan kat; sayı olarak yazılmış kapı numarası; bilinmeyen alan adı;
  `<...>` yer tutucuları; veritabanında başka UID'ye kayıtlı aynı ad.
- Eski iki noktalı yöntem yalnızca adı yönetir; çok noktalı dosyadan gelen kat
  ve kapı numarasını silmez.

## Veritabanı sürümü

Şema sürümü 2'dir (`DatabaseService.schemaVersion`). Sürüm 1 kurulumlar ilk
açılışta veri silinmeden taşınır: `nodes` tablosuna `floor` ve `door_number`,
eski kurulumlarda eksikse `arrival_note` eklenir. Eski satırlarda bu sütunlar
boş (`NULL`) kalır.
