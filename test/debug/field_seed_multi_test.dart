import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

import '../../tool/field_seed_define.dart' as define_tool;
import '../support/sqlite.dart';

const _syntheticPath = 'tool/field_seed.synthetic.json';

String _synthetic() => File(_syntheticPath).readAsStringSync();

/// Sentetik örneği JSON olarak değiştirip metne çevirir.
String _edited(void Function(Map<String, dynamic> seed) edit) {
  final seed = jsonDecode(_synthetic()) as Map<String, dynamic>;
  edit(seed);
  return jsonEncode(seed);
}

List<dynamic> _nodes(Map<String, dynamic> s) => s['nodes'] as List;
List<dynamic> _connections(Map<String, dynamic> s) => s['connections'] as List;

List<String> _errorsOf(String source) {
  try {
    FieldSeed.fromJson(source);
  } on FieldSeedException catch (e) {
    return e.errors;
  }
  fail('FieldSeedException bekleniyordu');
}

Future<List<Map<String, Object?>>> _rows(Database db, String table) async => [
  for (final r in await db.query(table)) Map.of(r),
];

void main() {
  group('FieldSeed.fromJson', () {
    test('sentetik A → B → C örneği okunur', () {
      final seed = FieldSeed.fromJson(_synthetic());

      expect(seed.nodes.map((n) => n.key), ['A', 'B', 'C']);
      expect(seed.nodes.map((n) => n.floor), [0, 0, 0]);
      expect(seed.nodes.map((n) => n.doorNumber), [null, 'S-002', null]);
      expect(seed.nodes.last.arrivalNote, 'Sentetik varış notu');
      expect(seed.nodes, everyElement(isA<SeedNode>()));
      expect(seed.connections.map((c) => (c.fromKey, c.toKey)), [
        ('A', 'B'),
        ('B', 'C'),
      ]);
      expect(seed.connections.map((c) => c.direction), [
        TurnDirection.forward,
        TurnDirection.left,
      ]);
    });

    test('tekrarlanan nokta anahtarı reddedilir', () {
      final errors = _errorsOf(
        _edited((s) => (_nodes(s)[2] as Map)['key'] = 'B'),
      );
      expect(errors, contains('Nokta anahtarı tekrarlanıyor: "B".'));
    });

    test('tekrarlanan NFC UID reddedilir', () {
      final errors = _errorsOf(
        _edited((s) => (_nodes(s)[1] as Map)['nfc_uid'] = 'SENTETIK-UID-A'),
      );
      expect(errors, [
        'Aynı NFC UID iki noktaya verilmiş: "SENTETIK-UID-A" ("A" ve "B").',
      ]);
    });

    test('boş NFC UID reddedilir', () {
      final errors = _errorsOf(
        _edited((s) => (_nodes(s)[0] as Map)['nfc_uid'] = '  '),
      );
      expect(
        errors.first,
        'nodes[0] ("A"): "nfc_uid" boş olamaz (metin olmalı).',
      );
    });

    test('var olmayan noktaya bağlantı reddedilir', () {
      final errors = _errorsOf(
        _edited((s) => (_connections(s)[1] as Map)['to'] = 'Z'),
      );
      expect(errors, ['connections[1] (B → Z): "Z" adlı nokta dosyada yok.']);
    });

    for (final bad in [0, -2, '5']) {
      test('geçersiz mesafe ($bad) reddedilir', () {
        final errors = _errorsOf(
          _edited((s) => (_connections(s)[0] as Map)['distance_meters'] = bad),
        );
        expect(
          errors.single,
          startsWith(
            'connections[0] (A → B): geçersiz '
            'mesafe: $bad.',
          ),
        );
      });
    }

    test('kat tam sayı olmalı, eksik kat reddedilir', () {
      final errors = _errorsOf(
        _edited((s) {
          (_nodes(s)[0] as Map).remove('floor');
          (_nodes(s)[1] as Map)['floor'] = '0';
        }),
      );
      expect(errors, [
        'nodes[0] ("A"): "floor" tam sayı olmalı (zemin kat 0). Verilen: yok.',
        'nodes[1] ("B"): "floor" tam sayı olmalı (zemin kat 0). Verilen: 0.',
      ]);
    });

    test('kapı numarası metin olmalı (sayı reddedilir)', () {
      final errors = _errorsOf(
        _edited((s) => (_nodes(s)[1] as Map)['door_number'] = 102),
      );
      expect(errors.single, contains('"door_number" metin olmalı'));
    });

    test('geçersiz yön, kendine bağlantı ve tekrarlanan bağlantı', () {
      final errors = _errorsOf(
        _edited((s) {
          _connections(s).addAll([
            {'from': 'C', 'to': 'C', 'distance_meters': 1, 'direction': 'up'},
            {
              'from': 'A',
              'to': 'B',
              'distance_meters': 9,
              'direction': 'forward',
            },
          ]);
        }),
      );
      expect(errors, hasLength(3));
      expect(errors[0], contains('kendisine bağlanamaz'));
      expect(errors[1], contains('Geçersiz yön: "up"'));
      expect(errors[2], contains('birden fazla kez var'));
    });

    test('bilinmeyen alan ve bozuk JSON anlaşılır hata verir', () {
      expect(
        _errorsOf(_edited((s) => (_nodes(s)[0] as Map)['flor'] = 0)).single,
        startsWith('nodes[0] ("A"): bilinmeyen alan "flor".'),
      );
      expect(_errorsOf('{"nodes": [').single, startsWith('JSON okunamadı'));
      expect(_errorsOf('{"nodes": []}').single, contains('en az bir nokta'));
    });

    test('JSON ve eski A/B anahtarları birlikte verilemez', () {
      expect(
        () => FieldSeed.fromSources(
          json: _synthetic(),
          legacy: {FieldSeedKeys.aName: 'X'},
        ),
        throwsA(isA<FieldSeedException>()),
      );
      expect(FieldSeed.fromSources(json: '', legacy: {}), isNull);
      expect(
        FieldSeed.fromSources(json: _synthetic(), legacy: {})!.nodes,
        hasLength(3),
      );
    });
  });

  group('tool/field_seed_define.dart', () {
    test('seed dosyasını tek anahtarlı, sıkıştırılmış define dosyasına '
        'çevirir', () {
      final define =
          jsonDecode(define_tool.buildDefineFile(_synthetic()))
              as Map<String, dynamic>;

      expect(define.keys, [FieldSeedKeys.jsonGzip]);
      final value = define[FieldSeedKeys.jsonGzip] as String;
      expect(value, isNot(contains('\n')));
      expect(
        FieldSeed.fromSources(json: '', jsonGzip: value, legacy: {})!.nodes,
        hasLength(3),
      );
    });

    test('nodes listesi olmayan dosya reddedilir', () {
      expect(
        () => define_tool.buildDefineFile('{"A": 1}'),
        throwsFormatException,
      );
    });

    test(
      '--dart-define-from-file ile verildiyse uygulama değeri okur',
      () {
        // `flutter test --dart-define-from-file=build/field_seed.define.json`
        // ile çalıştırıldığında Flutter aracının taşıma yolunu doğrular.
        const value =
            String.fromEnvironment(FieldSeedKeys.json) +
            String.fromEnvironment(FieldSeedKeys.jsonGzip);
        final seed = FieldSeed.fromEnvironment()!;
        expect(value, isNotEmpty);
        expect(seed.nodes.map((n) => n.name), [
          'Sentetik Nokta A',
          'Sentetik Nokta B',
          'Sentetik Nokta C',
        ]);
      },
      skip:
          const String.fromEnvironment(FieldSeedKeys.json).isEmpty &&
              const String.fromEnvironment(FieldSeedKeys.jsonGzip).isEmpty
          ? 'FIELD_SEED_JSON / FIELD_SEED_JSON_GZ verilmedi'
          : false,
    );
  });

  group('loadFieldSeed (gerçek SQLite)', () {
    late Database db;
    late FieldSeed seed;

    setUp(() async {
      db = await openAppDatabase(tempDatabasePath());
      seed = FieldSeed.fromJson(_synthetic());
    });

    test('üç nokta ve yalnızca dosyadaki yönlü bağlantılar yüklenir', () async {
      final report = await loadFieldSeed(db, seed);

      expect(report.nodesInserted, 3);
      expect(report.connectionsInserted, 2);
      final nodes = await NodeRepository(db).findAll();
      expect(nodes.map((n) => (n.name, n.nfcId, n.floor, n.doorNumber)), [
        ('Sentetik Nokta A', 'SENTETIK-UID-A', 0, null),
        ('Sentetik Nokta B', 'SENTETIK-UID-B', 0, 'S-002'),
        ('Sentetik Nokta C', 'SENTETIK-UID-C', 0, null),
      ]);
      expect(nodes.last.arrivalNote, 'Sentetik varış notu');

      final ids = {for (final n in nodes) n.name.split(' ').last: n.id!};
      final edges = await NodeRepository(db).findAllConnections();
      expect(
        edges.map(
          (e) => (e.startNodeId, e.destinationNodeId, e.distance, e.direction),
        ),
        [
          (ids['A'], ids['B'], 1.0, TurnDirection.forward),
          (ids['B'], ids['C'], 2.0, TurnDirection.left),
        ],
      );

      final planner = RoutePlanner(nodeIds: ids.values, connections: edges);
      expect(planner.findRoute(ids['A']!, ids['C']!)!.totalDistanceMeters, 3);
      expect(planner.findRoute(ids['C']!, ids['A']!), isNull);
      expect(planner.findRoute(ids['B']!, ids['A']!), isNull);
    });

    test('aynı dosyayı tekrar yüklemek kayıt çoğaltmaz', () async {
      await loadFieldSeed(db, seed);
      final nodes = await _rows(db, DBConstants.nodeTable);
      final edges = await _rows(db, DBConstants.connectionTable);

      final second = await loadFieldSeed(db, seed);

      expect(second.unchanged, isTrue);
      expect(second.nodesUnchanged, 3);
      expect(second.connectionsUnchanged, 2);
      expect(second.lines, isEmpty);
      expect(await _rows(db, DBConstants.nodeTable), nodes);
      expect(await _rows(db, DBConstants.connectionTable), edges);
    });

    test(
      'düzeltilen dosya aynı kayıtları günceller, yenisini eklemez',
      () async {
        await loadFieldSeed(db, seed);
        final corrected = FieldSeed.fromJson(
          _edited((s) {
            (_nodes(s)[1] as Map)['door_number'] = 'S-002A';
            (_connections(s)[0] as Map)['distance_meters'] = 1.5;
          }),
        );

        final report = await loadFieldSeed(db, corrected);

        expect(report.nodesUpdated, 1);
        expect(report.connectionsUpdated, 1);
        expect(await _rows(db, DBConstants.nodeTable), hasLength(3));
        expect(await _rows(db, DBConstants.connectionTable), hasLength(2));
        final b = (await NodeRepository(db).findByNfcId('SENTETIK-UID-B'))!;
        expect(b.doorNumber, 'S-002A');
      },
    );

    test('ilgisiz kayıtlar değişmez, hiçbir kayıt silinmez', () async {
      await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'İlgisiz',
        DBConstants.nodeNfcId: 'ILGISIZ-UID',
        DBConstants.nodeFloor: 1,
      });
      final before = await _rows(db, DBConstants.nodeTable);

      await loadFieldSeed(db, seed);

      final after = await _rows(db, DBConstants.nodeTable);
      expect(after.first, before.single);
      expect(after, hasLength(4));
    });

    test('bir adım başarısız olursa transaction hiçbir şey bırakmaz', () async {
      // Bağlantı eklenirken SQLite hatası: noktalar yazıldıktan sonra.
      await db.execute(
        "CREATE TRIGGER block_edges BEFORE INSERT ON node_connections "
        "BEGIN SELECT RAISE(ABORT, 'test: bağlantı engellendi'); END",
      );

      await expectLater(loadFieldSeed(db, seed), throwsA(isA<Exception>()));

      expect(await db.query(DBConstants.nodeTable), isEmpty);
      expect(await db.query(DBConstants.connectionTable), isEmpty);
    });

    test('eski iki noktalı yöntem çok noktalı verinin katını silmez', () async {
      await loadFieldSeed(db, seed);
      final legacy = FieldSeed.fromValues({
        FieldSeedKeys.aName: 'Sentetik Nokta A',
        FieldSeedKeys.aUid: 'SENTETIK-UID-A',
        FieldSeedKeys.bName: 'Sentetik Nokta B',
        FieldSeedKeys.bUid: 'SENTETIK-UID-B',
        FieldSeedKeys.distanceMeters: '1',
        FieldSeedKeys.direction: 'forward',
      })!;

      final report = await loadFieldSeed(db, legacy);

      expect(report.unchanged, isTrue);
      final b = (await NodeRepository(db).findByNfcId('SENTETIK-UID-B'))!;
      expect((b.floor, b.doorNumber), (0, 'S-002'));
    });

    test('eski sürüm 1 veritabanı taşındıktan sonra yükleme çalışır', () async {
      final path = tempDatabasePath();
      await createV1Database(path, withArrivalNote: false);
      final migrated = await openAppDatabase(path);

      final report = await loadFieldSeed(migrated, seed);

      expect(report.nodesInserted, 3);
      final c = (await NodeRepository(migrated).findByNfcId('SENTETIK-UID-C'))!;
      expect((c.floor, c.arrivalNote), (0, 'Sentetik varış notu'));
    });
  });
}
