// A Blok pilot konumlarına NFC etiketi bağlar.
//
// Gerçek UID'ler git dışındaki tool/pilot_uids.json dosyasında tutulur; her
// komut bu dosyayı günceller ve uygulamanın açılışta yüklediği define
// dosyasını (build/field_seed.define.json) yeniden üretir.
//
// Kullanım (proje klasöründe):
//   dart run tool/pilot_uid.dart liste
//   dart run tool/pilot_uid.dart bagla P104 04:A1:2B:9C
//   dart run tool/pilot_uid.dart degistir P104 04:A1:2B:9D
//   dart run tool/pilot_uid.dart kaldir P104
//   dart run tool/pilot_uid.dart hazirla
//
// Ayrıntılar: docs/pilot_a_blok.md

import 'dart:io';

import 'field_seed_define.dart' as define_tool;
import 'src/pilot_bindings.dart';

const seedPath = 'tool/pilot_a_blok.json';
const bindingsPath = 'tool/pilot_uids.json';
const _usage = '''
Kullanım:
  dart run tool/pilot_uid.dart liste
  dart run tool/pilot_uid.dart bagla KONUM UID
  dart run tool/pilot_uid.dart degistir KONUM UID
  dart run tool/pilot_uid.dart kaldir KONUM
  dart run tool/pilot_uid.dart hazirla''';

void main(List<String> args) {
  try {
    exitCode = _run(args);
  } on BindingException catch (e) {
    stderr.writeln('HATA: ${e.message}');
    exitCode = 1;
  } on FileSystemException catch (e) {
    stderr.writeln(
      'Dosya okunamadı/yazılamadı: ${e.path} '
      '(${e.osError?.message ?? e.message})',
    );
    exitCode = 1;
  } on FormatException catch (e) {
    stderr.writeln('Seed dosyası geçersiz: ${e.message}');
    exitCode = 1;
  }
}

int _run(List<String> args) {
  final command = args.isEmpty ? '' : args.first;
  final expected = switch (command) {
    'liste' || 'hazirla' => 1,
    'kaldir' => 2,
    'bagla' || 'degistir' => 3,
    _ => -1,
  };
  if (expected != args.length) {
    stderr.writeln(_usage);
    return 64;
  }

  final seedSource = File(seedPath).readAsStringSync();
  final locations = taggableLocations(seedSource);
  final bindingsFile = File(bindingsPath);
  final bindings = bindingsFile.existsSync()
      ? parseBindings(bindingsFile.readAsStringSync(), locations)
      : <String, String>{};

  if (command == 'liste') {
    for (final l in locations) {
      stdout.writeln('${l.describe}: ${bindings[l.key] ?? 'BEKLİYOR'}');
    }
    stdout.writeln(
      '${bindings.length}/${locations.length} konumun etiketi bağlı.',
    );
    return 0;
  }

  final updated = switch (command) {
    'bagla' => bind(bindings, locations, args[1], args[2]),
    'degistir' => bind(bindings, locations, args[1], args[2], replace: true),
    'kaldir' => unbind(bindings, locations, args[1]),
    _ => bindings,
  };
  if (command != 'hazirla') {
    bindingsFile.writeAsStringSync(encodeBindings(updated));
    stdout.writeln(
      command == 'kaldir'
          ? 'Kaldırıldı: ${args[1]}.'
          : 'Bağlandı: ${args[1]} → ${updated[args[1]]}.',
    );
  }

  final merged = mergeBindings(seedSource, updated);
  final define = define_tool.buildDefineFile(merged);
  File(define_tool.defaultOutput)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(define);
  stdout.writeln(
    'Yazıldı: ${define_tool.defaultOutput} '
    '(${updated.length}/${locations.length} etiket bağlı).\n'
    '${define_tool.describeDefineSize(merged, define)}\n'
    'Şimdi uygulamayı yeniden başlatın (hot reload yetmez):\n'
    '  flutter run --debug -d CIHAZ_ID '
    '--dart-define-from-file=${define_tool.defaultOutput}',
  );
  return 0;
}
