// Saha verisinin `--dart-define` içinde sıkıştırılmış taşınması.
//
// Saf Dart: hem uygulama (lib/debug/field_seed.dart) hem de `dart run` ile
// çalışan araçlar (tool/field_seed_define.dart) bu dosyayı kullanır; Flutter'a
// bağımlı bir şey içe aktarmamalıdır.

import 'dart:convert';
import 'dart:io' show gzip;

/// Sıkıştırılmış saha verisinin define anahtarı: gzip + Base64, tek satır.
const fieldSeedGzipKey = 'FIELD_SEED_JSON_GZ';

/// Flutter'ın bir define'ı Gradle'a geçirirken ürettiği metnin uzunluğu
/// (`base64("ANAHTAR=DEĞER")`). Windows'ta `gradlew.bat`, cmd.exe'nin 8191
/// karakterlik komut satırı sınırına takılır; Flutter'ın kendi argümanlarına
/// yer kalması için tek bir define bu sınırın altında tutulur.
int flutterDefineLength(String key, String value) =>
    base64.encode(utf8.encode('$key=$value')).length;

/// [flutterDefineLength] için izin verilen en büyük değer.
const maxFlutterDefineLength = 6000;

/// Seed JSON metnini boşluksuz JSON'a çevirip gzip ile sıkıştırır ve Base64
/// olarak döndürür. [seedJson] geçerli JSON olmalıdır.
String encodeSeedPayload(String seedJson) {
  final compact = jsonEncode(jsonDecode(seedJson));
  return base64.encode(gzip.encode(utf8.encode(compact)));
}

/// [encodeSeedPayload] çıktısını JSON metnine geri açar. Bozuk Base64 veya
/// gzip verisi [FormatException] fırlatır.
String decodeSeedPayload(String payload) {
  final List<int> compressed;
  try {
    compressed = base64.decode(payload.trim());
  } on FormatException catch (e) {
    throw FormatException('Base64 çözülemedi (${e.message}).');
  }
  try {
    return utf8.decode(gzip.decode(compressed));
  } on FormatException catch (e) {
    throw FormatException('gzip verisi açılamadı (${e.message}).');
  } catch (e) {
    throw FormatException('gzip verisi açılamadı ($e).');
  }
}
