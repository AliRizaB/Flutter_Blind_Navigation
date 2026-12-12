// Çok noktalı saha seed dosyasını `flutter run --dart-define-from-file`
// ile verilebilecek tek anahtarlı bir dosyaya çevirir.
//
// Neden gerekli: Flutter, define dosyasındaki her değeri `anahtar=değer`
// metnine çevirir. İç içe bir liste Dart'ın `toString()` biçimine dönüşür
// ve JSON olarak okunamaz. Bu betik seed'i tek bir JSON metni olarak
// `FIELD_SEED_JSON` anahtarına koyar; uygulama onu debug açılışında okur.
//
// Kullanım:
//   dart run tool/field_seed_define.dart <seed.json> [çıktı.json]
//
// Çıktı varsayılan olarak build/field_seed.define.json dosyasıdır. Ayrıntılı
// doğrulama uygulama açılırken yapılır ve `[SAHA]` satırlarıyla raporlanır.

import 'dart:convert';
import 'dart:io';

const defineKey = 'FIELD_SEED_JSON';
const defaultOutput = 'build/field_seed.define.json';

/// [seedSource] JSON'unu `{"FIELD_SEED_JSON": "<tek satır JSON>"}` biçimine
/// çevirir. Bozuk JSON veya `nodes` listesi olmayan dosya
/// [FormatException] fırlatır.
String buildDefineFile(String seedSource) {
  final decoded = jsonDecode(seedSource);
  if (decoded is! Map<String, dynamic> || decoded['nodes'] is! List) {
    throw const FormatException(
      'Seed dosyası {"nodes": [...], "connections": [...]} biçiminde olmalı.',
    );
  }
  return '${const JsonEncoder.withIndent('  ').convert({defineKey: jsonEncode(decoded)})}\n';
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
    final define = buildDefineFile(File(inputPath).readAsStringSync());
    final seed = jsonDecode(File(inputPath).readAsStringSync()) as Map;
    final output = File(outputPath)..parent.createSync(recursive: true);
    output.writeAsStringSync(define);
    final nodes = (seed['nodes'] as List).length;
    final connections = (seed['connections'] as List?)?.length ?? 0;
    stdout.writeln(
      'Yazıldı: $outputPath ($nodes nokta, $connections bağlantı).\n'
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
