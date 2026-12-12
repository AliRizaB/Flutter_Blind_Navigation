import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

import '../support/fakes.dart';
import '../support/route_fixture.dart';

// Yer tutucular: gerçek nokta adı, UID veya ölçüm değildir.
const _aUid = 'TEST-UID-A';
const _bUid = 'TEST-UID-B';

Map<String, String> _values({
  String aName = 'Test Noktası A',
  String aUid = _aUid,
  String bName = 'Test Noktası B',
  String bUid = _bUid,
  String distance = '12.5',
  String direction = 'right',
}) => {
  FieldSeedKeys.aName: aName,
  FieldSeedKeys.aUid: aUid,
  FieldSeedKeys.bName: bName,
  FieldSeedKeys.bUid: bUid,
  FieldSeedKeys.distanceMeters: distance,
  FieldSeedKeys.direction: direction,
};

List<String> _errorsOf(Map<String, String> values) {
  try {
    FieldSeed.fromValues(values);
  } on FieldSeedException catch (e) {
    return e.errors;
  }
  fail('FieldSeedException bekleniyordu');
}

void main() {
  group('FieldSeed.fromValues', () {
    test('hiç değer verilmediyse yükleme kapalıdır (null)', () {
      expect(FieldSeed.fromValues({}), isNull);
      expect(
        FieldSeed.fromValues(_values().map((k, _) => MapEntry(k, ' '))),
        isNull,
      );
    });

    test('geçerli değerler; UID biçimi değiştirilmez, yalnızca kırpılır', () {
      final seed = FieldSeed.fromValues(
        _values(aUid: '  04:a1:2B  ', distance: '7,5', direction: 'up_stairs'),
      )!;

      expect(seed.nodes.first.nfcUid, '04:a1:2B');
      expect(seed.nodes.first.hasDetails, isFalse);
      expect(seed.connections.single.distanceMeters, 7.5);
      expect(seed.connections.single.direction, TurnDirection.upStairs);
    });

    test('boş UID anlaşılır hata verir', () {
      expect(_errorsOf(_values(aUid: '  ')), [
        "A noktasının UID'si boş (FIELD_SEED_A_UID).",
      ]);
    });

    test('aynı UID iki noktaya verilirse hata', () {
      expect(_errorsOf(_values(bUid: _aUid)), [
        'Aynı UID iki noktaya verilmiş: "$_aUid". '
            'A ve B farklı etiketler olmalı.',
      ]);
    });

    for (final bad in ['0', '-3', 'abc', 'NaN', 'Infinity', '1e400']) {
      test('geçersiz mesafe "$bad" hata verir', () {
        expect(_errorsOf(_values(distance: bad)), [
          'Geçersiz mesafe: "$bad". Metre cinsinden 0\'dan büyük bir sayı '
              'girin (ör. 12.5).',
        ]);
      });
    }

    test('geçersiz yön izin verilen değerleri listeler', () {
      final errors = _errorsOf(_values(direction: 'sağ'));
      expect(errors.single, startsWith('Geçersiz yön: "sağ"'));
      expect(errors.single, contains('left, right, forward, backward'));
    });

    test('A ve B aynı ad (Türkçe harf farkıyla) olamaz', () {
      expect(
        _errorsOf(_values(aName: 'GİRİŞ', bName: 'giriş')).single,
        contains('aynı adı taşıyor'),
      );
    });

    test('örnek dosya yer tutucularla çalıştırılırsa her alan için hata', () {
      final example =
          (jsonDecode(File('tool/field_seed.example.json').readAsStringSync())
                  as Map<String, dynamic>)
              .cast<String, String>();
      expect(example.keys.toSet(), FieldSeedKeys.all.toSet());

      final errors = _errorsOf(example);
      expect(errors, hasLength(6));
      expect(errors, everyElement(contains('yer tutucu olarak kalmış')));
    });
  });

  group('applyFieldSeed', () {
    late FakeDatabase db;
    late FieldSeed seed;

    setUp(() {
      db = FakeDatabase(routeFixtureTables());
      seed = FieldSeed.fromValues(_values())!;
    });

    List<Map<String, Object?>> rows(String t) => [
      for (final r in db.tables[t]!) Map.of(r),
    ];

    test(
      'iki düğüm ve yalnızca A → B eklenir, ilgisiz kayıtlar değişmez',
      () async {
        final nodesBefore = rows(DBConstants.nodeTable);
        final edgesBefore = rows(DBConstants.connectionTable);

        final report = await applyFieldSeed(db, seed);

        final nodes = rows(DBConstants.nodeTable);
        final edges = rows(DBConstants.connectionTable);
        expect(nodes.take(nodesBefore.length), nodesBefore);
        expect(edges.take(edgesBefore.length), edgesBefore);
        expect(nodes, hasLength(nodesBefore.length + 2));
        expect(edges, hasLength(edgesBefore.length + 1));

        final a = nodes.firstWhere((r) => r[DBConstants.nodeNfcId] == _aUid);
        final b = nodes.firstWhere((r) => r[DBConstants.nodeNfcId] == _bUid);
        expect(a[DBConstants.nodeName], 'Test Noktası A');
        expect(edges.last, {
          DBConstants.connectionId: edgesBefore.length + 1,
          DBConstants.startNodeId: a[DBConstants.nodeId],
          DBConstants.destinationNodeId: b[DBConstants.nodeId],
          DBConstants.distanceMeters: 12.5,
          DBConstants.direction: 'right',
        });
        expect(report.lines, hasLength(3));
        expect(report.unchanged, isFalse);
      },
    );

    test('tekrar çalıştırmak veri çoğaltmaz', () async {
      await applyFieldSeed(db, seed);
      final nodes = rows(DBConstants.nodeTable);
      final edges = rows(DBConstants.connectionTable);

      final second = await applyFieldSeed(db, seed);

      expect(rows(DBConstants.nodeTable), nodes);
      expect(rows(DBConstants.connectionTable), edges);
      expect(second.unchanged, isTrue);
    });

    test('yeniden ölçülen mesafe/yön aynı bağlantıyı günceller', () async {
      await applyFieldSeed(db, seed);
      final count = rows(DBConstants.connectionTable).length;

      final remeasured = FieldSeed.fromValues(
        _values(distance: '14', direction: 'forward'),
      )!;
      final report = await applyFieldSeed(db, remeasured);

      final edges = rows(DBConstants.connectionTable);
      expect(edges, hasLength(count));
      expect(edges.last[DBConstants.distanceMeters], 14.0);
      expect(edges.last[DBConstants.direction], 'forward');
      expect(report.lines.last, startsWith('Bağlantı güncellendi'));
    });

    test(
      'UID zaten kayıtlıysa düğüm eklenmez, yalnızca adı güncellenir',
      () async {
        final renamed = FieldSeed.fromValues(
          _values(aName: 'Yeni Giriş Adı', aUid: girisUid),
        )!;
        final count = rows(DBConstants.nodeTable).length;

        await applyFieldSeed(db, renamed);

        final nodes = rows(DBConstants.nodeTable);
        expect(nodes, hasLength(count + 1)); // yalnızca B eklendi
        expect(
          nodes.firstWhere(
            (r) => r[DBConstants.nodeId] == girisId,
          )[DBConstants.nodeName],
          'Yeni Giriş Adı',
        );
      },
    );

    test('ad başka UID ile kayıtlıysa hata verir, hiçbir şey yazmaz', () async {
      final nodesBefore = rows(DBConstants.nodeTable);
      final conflicting = FieldSeed.fromValues(_values(bName: 'kütüphane'))!;

      await expectLater(
        applyFieldSeed(db, conflicting),
        throwsA(
          isA<FieldSeedException>().having(
            (e) => e.errors.single,
            'hata',
            contains('"kütüphane" adı zaten başka bir etikete kayıtlı'),
          ),
        ),
      );
      expect(rows(DBConstants.nodeTable), nodesBefore);
    });

    test(
      'yüklenen veri rota planlayıcıda yalnızca A → B yönünde çalışır',
      () async {
        await applyFieldSeed(db, seed);
        final repo = NodeRepository(db);
        final nodes = await repo.findAll();
        final a = await repo.findByNfcId(_aUid);
        final b = await repo.findByNfcId(_bUid);
        final planner = RoutePlanner(
          nodeIds: nodes.map((n) => n.id!),
          connections: await repo.findAllConnections(),
        );

        final route = planner.findRoute(a!.id!, b!.id!)!;
        expect(route.totalDistanceMeters, 12.5);
        expect(route.connections.single.direction, TurnDirection.right);
        expect(planner.findRoute(b.id!, a.id!), isNull);
      },
    );
  });
}
