import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/debug/field_seed_payload.dart';

import '../../tool/field_seed_define.dart' as define_tool;
import '../../tool/src/pilot_bindings.dart';
import '../support/pilot_fixture.dart';

// Pilot grafiği + sentetik test UID'leri (gerçek UID'ler kullanılmaz).
String _pilotWithUids() => mergeBindings(pilotSeedSource(), testUids);

List<Object?> _shape(FieldSeed seed) => [
  for (final n in seed.nodes)
    (
      n.key,
      n.name,
      n.nfcUid,
      n.floor,
      n.kind,
      n.facing,
      n.transition,
      n.planCode,
      n.doorNumber,
    ),
  for (final c in seed.connections)
    (c.fromKey, c.toKey, c.distanceMeters, c.heading, c.direction),
];

void main() {
  group('gzip + Base64 saha verisi', () {
    test('pilot verisi eksiksiz geri açılır (bayt bayt ve alan alan)', () {
      final source = _pilotWithUids();
      final payload = encodeSeedPayload(source);

      expect(decodeSeedPayload(payload), jsonEncode(jsonDecode(source)));
      final unpacked = FieldSeed.fromSources(
        json: '',
        jsonGzip: payload,
        legacy: {},
      )!;
      final direct = FieldSeed.fromJson(source);
      expect(_shape(unpacked), _shape(direct));
      // Zemin ve 1. kat çizimleri: 57 nokta, 58 çift yönlü satır = 116 yönlü
      // kenar.
      expect(unpacked.nodes, hasLength(58));
      expect(unpacked.connections, hasLength(118));
      expect({
        for (final n in unpacked.nodes)
          if (n.nfcUid != null) n.key: n.nfcUid,
      }, testUids);
    });

    test('define dosyası yalnızca sıkıştırılmış anahtarı içerir ve Gradle '
        'sınırının altında kalır', () {
      final source = _pilotWithUids();
      final file = define_tool.buildDefineFile(source);
      final define = jsonDecode(file) as Map<String, dynamic>;

      expect(define.keys, [FieldSeedKeys.jsonGzip]);
      // Sıkıştırılmamış yük ikinci kez yazılmaz.
      expect(file, isNot(contains('nodes')));
      for (final uid in testUids.values) {
        expect(file, isNot(contains(uid)));
      }

      final payload = define[FieldSeedKeys.jsonGzip] as String;
      final plain = jsonEncode(jsonDecode(source));
      final compressed = flutterDefineLength(FieldSeedKeys.jsonGzip, payload);
      expect(compressed, lessThanOrEqualTo(maxFlutterDefineLength));
      expect(
        compressed,
        lessThan(flutterDefineLength(FieldSeedKeys.json, plain) ~/ 2),
      );
      expect(
        define_tool.describeDefineSize(source, file),
        allOf(contains('$compressed karakter'), isNot(contains('04:'))),
      );
    });

    test('sınırı sıkıştırıldıktan sonra da aşan veri yazılmaz', () {
      final seed = jsonDecode(pilotSeedSource()) as Map<String, dynamic>;
      // Sıkıştırılamayan (rastgele) uzun bir alan.
      final random = Random(1);
      final noise = base64.encode(
        List<int>.generate(9000, (_) => random.nextInt(256)),
      );
      seed['description'] = noise;
      expect(
        () => define_tool.buildDefineFile(jsonEncode(seed)),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'mesaj',
            contains('Sıkıştırılmış saha verisi de çok büyük'),
          ),
        ),
      );
    });

    test('eski FIELD_SEED_JSON hâlâ okunur', () {
      final source = _pilotWithUids();
      final legacy = FieldSeed.fromSources(json: source, legacy: {})!;
      expect(_shape(legacy), _shape(FieldSeed.fromJson(source)));
    });

    test('iki anahtar birlikte ya da bozuk sıkıştırılmış veri reddedilir', () {
      final source = _pilotWithUids();
      expect(
        () => FieldSeed.fromSources(
          json: source,
          jsonGzip: encodeSeedPayload(source),
          legacy: {},
        ),
        throwsA(
          isA<FieldSeedException>().having(
            (e) => e.errors.single,
            'hata',
            startsWith('FIELD_SEED_JSON ile FIELD_SEED_JSON_GZ birlikte'),
          ),
        ),
      );
      for (final bad in [
        'bu base64 değil!',
        base64.encode(utf8.encode('{}')),
      ]) {
        expect(
          () => FieldSeed.fromSources(json: '', jsonGzip: bad, legacy: {}),
          throwsA(
            isA<FieldSeedException>().having(
              (e) => e.errors.single,
              'hata',
              startsWith('FIELD_SEED_JSON_GZ açılamadı:'),
            ),
          ),
          reason: bad,
        );
      }
      // Kesilmiş (eksik kopyalanmış) veri de açılmaz.
      final payload = encodeSeedPayload(source);
      expect(
        () => FieldSeed.fromSources(
          json: '',
          jsonGzip: payload.substring(0, payload.length ~/ 2),
          legacy: {},
        ),
        throwsA(isA<FieldSeedException>()),
      );
    });
  });
}
