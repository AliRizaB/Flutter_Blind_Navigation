// Çok noktalı saha seed dosyasını `flutter run --dart-define-from-file`
// ile verilebilecek tek anahtarlı bir dosyaya çevirir.
//
// Neden gerekli: Flutter, define dosyasındaki her değeri `anahtar=değer`
// metnine çevirir. İç içe bir liste Dart'ın `toString()` biçimine dönüşür
// ve JSON olarak okunamaz. Bu betik seed'i tek bir JSON metni yapar, gzip ile
// sıkıştırıp Base64 olarak `FIELD_SEED_JSON_GZ` anahtarına koyar; uygulama
// onu debug açılışında açar. Sıkıştırma, Windows'ta Gradle'ın "The command
// line is too long" hatasını önler (pilot büyüdükçe düz JSON sınırı aştı).
// Sıkıştırılmamış veri dosyaya ayrıca yazılmaz. Eski `FIELD_SEED_JSON`
// dosyalarını uygulama hâlâ okur.
//
// Kullanım:
//   dart run tool/field_seed_define.dart <seed.json> [çıktı.json]
//
// Çıktı varsayılan olarak build/field_seed.define.json dosyasıdır. Ayrıntılı
// doğrulama uygulama açılırken yapılır ve `[SAHA]` satırlarıyla raporlanır.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_blind_navigation/debug/field_seed_payload.dart';

const defineKey = fieldSeedGzipKey;
const defaultOutput = 'build/field_seed.define.json';

/// [seedSource] JSON'unu `{"FIELD_SEED_JSON_GZ": "<gzip + Base64>"}`
/// biçimine çevirir. Bozuk JSON veya `nodes` listesi olmayan dosya
/// [FormatException] fırlatır. Sıkıştırıldıktan sonra da Flutter'ın Gradle'a
/// geçireceği metin [maxFlutterDefineLength] karakteri aşarsa
/// [FormatException] fırlatır; dosya yazılmaz.
String buildDefineFile(String seedSource) {
  final decoded = jsonDecode(seedSource);
  if (decoded is! Map<String, dynamic> || decoded['nodes'] is! List) {
    throw const FormatException(
      'Seed dosyası {"nodes": [...], "connections": [...]} biçiminde olmalı.',
    );
  }
  final payload = encodeSeedPayload(seedSource);
  final length = flutterDefineLength(defineKey, payload);
  if (length > maxFlutterDefineLength) {
    throw FormatException(
      'Sıkıştırılmış saha verisi de çok büyük: Gradle komut satırında $length '
      'karakter (sınır $maxFlutterDefineLength). Seed dosyasını bölün.',
    );
  }
  return '${const JsonEncoder.withIndent('  ').convert({defineKey: payload})}\n';
}

/// Define dosyasının boyut özeti; UID veya seed içeriği yazmaz.
String describeDefineSize(String seedSource, String defineFile) {
  final plain = jsonEncode(jsonDecode(seedSource));
  final payload =
      (jsonDecode(defineFile) as Map<String, dynamic>)[defineKey] as String;
  return 'Saha verisi: ${utf8.encode(plain).length} bayt JSON, '
      'gzip + Base64 ${payload.length} karakter; Gradle komut satırında '
      '${flutterDefineLength(defineKey, payload)} karakter '
      '(sıkıştırmadan ${flutterDefineLength('FIELD_SEED_JSON', plain)}, sınır '
      '$maxFlutterDefineLength).';
}

void main(List<String> args) {
  if (args.isEmpty || args.length > 2) {
    stderr.writeln(
      'Kullanım: dart run tool/field_seed_define.dart <seed.json> [çıktı.json]',
    );
    exitCode = 64;
    return;
  }
  final inputPath = args[0];
  final outputPath = args.length == 2 ? args[1] : defaultOutput;
  try {
    final source = File(inputPath).readAsStringSync();
    final define = buildDefineFile(source);
    final seed = jsonDecode(source) as Map;
    final output = File(outputPath)..parent.createSync(recursive: true);
    output.writeAsStringSync(define);
    final nodes = (seed['nodes'] as List).length;
    final connections = (seed['connections'] as List?)?.length ?? 0;
    stdout.writeln(
      'Yazıldı: $outputPath ($nodes nokta, $connections bağlantı).\n'
      '${describeDefineSize(source, define)}\n'
      'Şimdi: flutter run --debug -d CIHAZ_ID '
      '--dart-define-from-file=$outputPath',
    );
  } on FileSystemException catch (e) {
    stderr.writeln(
      'Dosya okunamadı/yazılamadı: ${e.path ?? inputPath} '
      '(${e.osError?.message ?? e.message})',
    );
    exitCode = 1;
  } on FormatException catch (e) {
    stderr.writeln('Seed dosyası geçersiz: ${e.message}');
    exitCode = 1;
  }
}
