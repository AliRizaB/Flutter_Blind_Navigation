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
const _cUid = 'TEST-UID-C';

Map<String, String> _values({
  String nodes =
      '$_aUid = Test Noktası A | $_bUid = Test Noktası B | '
      '$_cUid = Test Noktası C',
  String edges = '1>2 12.5 right | 2>3 4 forward',
}) => {FieldSeedKeys.nodes: nodes, FieldSeedKeys.edges: edges};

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
      expect(FieldSeed.fromValues(_values(nodes: ' ', edges: ' ')), isNull);
    });

    test('noktalar ve bağlantılar sırayla okunur', () {
      final seed = FieldSeed.fromValues(_values())!;

      expect(seed.nodes.map((n) => n.name), [
        'Test Noktası A',
        'Test Noktası B',
        'Test Noktası C',
      ]);
      expect(seed.nodes.first.uid, _aUid);
      expect(seed.edges, hasLength(2));
      expect(seed.edges.first.from, 0);
      expect(seed.edges.first.to, 1);
      expect(seed.edges.first.distanceMeters, 12.5);
      expect(seed.edges.first.direction, TurnDirection.right);
    });

    test('UID biçimi değiştirilmez; kesme işaretli ad ve virgüllü mesafe', () {
      final seed = FieldSeed.fromValues(
        _values(
          nodes: "  04:a1:2B = Profesör Ali Veli'nin Odası | X = 103 ",
          edges: '1 > 2 7,5 up_stairs',
        ),
      )!;

      expect(seed.nodes.first.uid, '04:a1:2B');
      expect(seed.nodes.first.name, "Profesör Ali Veli'nin Odası");
      expect(seed.edges.single.distanceMeters, 7.5);
      expect(seed.edges.single.direction, TurnDirection.upStairs);
    });

    test('bağlantısız tek nokta geçerlidir', () {
      final seed = FieldSeed.fromValues(_values(nodes: 'X = Tek', edges: ''))!;
      expect(seed.nodes, hasLength(1));
      expect(seed.edges, isEmpty);
    });

    test('"=" olmayan nokta anlaşılır hata verir', () {
      expect(_errorsOf(_values(nodes: 'TEST-UID-A Test', edges: '')), [
        'Geçersiz nokta: "TEST-UID-A Test". Biçim: UID = Ad.',
      ]);
    });

    test('aynı UID iki noktaya verilirse hata', () {
      expect(
        _errorsOf(_values(nodes: '$_aUid = A | $_aUid = B', edges: '')).single,
        startsWith('Aynı UID iki noktaya verilmiş: "$_aUid"'),
      );
    });

    test('iki nokta aynı adı (Türkçe harf farkıyla) taşıyamaz', () {
      expect(
        _errorsOf(_values(nodes: 'X = GİRİŞ | Y = giriş', edges: '')).single,
        contains('aynı adı taşıyor'),
      );
    });

    for (final bad in ['0', '-3', 'abc', 'NaN', 'Infinity', '1e400']) {
      test('geçersiz mesafe "$bad" hata verir', () {
        expect(
          _errorsOf(_values(edges: '1>2 $bad forward')).single,
          contains('geçersiz mesafe "$bad"'),
        );
      });
    }

    test('geçersiz yön izin verilen değerleri listeler', () {
      final error = _errorsOf(_values(edges: '1>2 5 sağ')).single;
      expect(error, contains('geçersiz yön "sağ"'));
      expect(error, contains('left, right, forward, backward'));
    });

    test('olmayan nokta numarası, kendine bağlantı ve tekrar', () {
      final errors = _errorsOf(
        _values(edges: '1>4 5 forward | 2>2 5 left | 1>2 5 left | 1>2 6 left'),
      );
      expect(errors, [
        'Bağlantı "1>4 5 forward": 4 numaralı nokta yok (1–3 arası olmalı).',
        'Bağlantı "2>2 5 left": bir nokta kendisine bağlanamaz.',
        'Bağlantı "1>2 6 left": 1>2 iki kez yazılmış.',
      ]);
    });

    test('"# uyarı" noktaya ve bağlantıya not olarak eklenir', () {
      final seed = FieldSeed.fromValues(
        _values(
          nodes: 'X = Toplantı Odası 1 # Dikkat: kapı ağır | Y = 103',
          edges: '1>2 5 forward door:left # Dikkat: eşik var | 2>1 5 backward',
        ),
      )!;
      expect(seed.nodes.first.name, 'Toplantı Odası 1');
      expect(seed.nodes.first.note, 'Dikkat: kapı ağır');
      expect(seed.nodes.last.note, isNull);
      expect(seed.edges.first.doorSide, DoorSide.left);
      expect(seed.edges.first.note, 'Dikkat: eşik var');
      expect(seed.edges.last.note, isNull);
    });

    test('isteğe bağlı kapı tarafı okunur', () {
      final seed = FieldSeed.fromValues(
        _values(edges: '1>2 5 forward door:left | 2>3 4 right'),
      )!;
      expect(seed.edges.first.doorSide, DoorSide.left);
      expect(seed.edges.last.doorSide, isNull);
    });

    test('geçersiz kapı tarafı izin verilenleri listeler', () {
      expect(
        _errorsOf(_values(edges: '1>2 5 forward door:sol')).single,
        'Bağlantı "1>2 5 forward door:sol": geçersiz kapı tarafı "sol". '
        'İzin verilenler: left, right, front.',
      );
    });

    test('bozuk bağlantı biçimi örnekle açıklanır', () {
      expect(
        _errorsOf(_values(edges: '1-2 5 forward')).single,
        contains('Biçim: başlangıç>hedef metre yön'),
      );
    });

    test('örnek dosya yer tutucularla çalıştırılırsa her alan için hata', () {
      final example =
          (jsonDecode(File('tool/field_seed.example.json').readAsStringSync())
                  as Map<String, dynamic>)
              .cast<String, String>();
      expect(example.keys.toSet(), FieldSeedKeys.all.toSet());

      final errors = _errorsOf(example);
      expect(errors, hasLength(2));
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

    test('noktalar ve yalnızca yazılan bağlantılar eklenir, ilgisiz kayıtlar '
        'değişmez', () async {
      final nodesBefore = rows(DBConstants.nodeTable);
      final edgesBefore = rows(DBConstants.connectionTable);

      final report = await applyFieldSeed(db, seed);

      final nodes = rows(DBConstants.nodeTable);
      final edges = rows(DBConstants.connectionTable);
      expect(nodes.take(nodesBefore.length), nodesBefore);
      expect(edges.take(edgesBefore.length), edgesBefore);
      expect(nodes, hasLength(nodesBefore.length + 3));
      expect(edges, hasLength(edgesBefore.length + 2));

      final a = nodes.firstWhere((r) => r[DBConstants.nodeNfcId] == _aUid);
      final b = nodes.firstWhere((r) => r[DBConstants.nodeNfcId] == _bUid);
      expect(a[DBConstants.nodeName], 'Test Noktası A');
      expect(edges[edgesBefore.length], {
        DBConstants.connectionId: edgesBefore.length + 1,
        DBConstants.startNodeId: a[DBConstants.nodeId],
        DBConstants.destinationNodeId: b[DBConstants.nodeId],
        DBConstants.distanceMeters: 12.5,
        DBConstants.direction: 'right',
      });
      expect(report.lines, hasLength(5));
      expect(report.unchanged, isFalse);
    });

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
        _values(edges: '1>2 14 forward | 2>3 4 forward'),
      )!;
      final report = await applyFieldSeed(db, remeasured);

      final edges = rows(DBConstants.connectionTable);
      expect(edges, hasLength(count));
      expect(edges[count - 2][DBConstants.distanceMeters], 14.0);
      expect(edges[count - 2][DBConstants.direction], 'forward');
      expect(report.lines, contains(startsWith('Bağlantı güncellendi')));
    });

    test(
      'notlar yazılır; not değişince nokta ve bağlantı güncellenir',
      () async {
        await applyFieldSeed(
          db,
          FieldSeed.fromValues(
            _values(
              nodes: '$_aUid = A # Dikkat: merdiven başı | $_bUid = B',
              edges: '1>2 3 forward # Dikkat: eşik var',
            ),
          )!,
        );
        Map<String, Object?> node(String uid) => rows(
          DBConstants.nodeTable,
        ).firstWhere((r) => r[DBConstants.nodeNfcId] == uid);
        expect(node(_aUid)[DBConstants.nodeNote], 'Dikkat: merdiven başı');
        expect(
          rows(DBConstants.connectionTable).last[DBConstants.connectionNote],
          'Dikkat: eşik var',
        );

        final report = await applyFieldSeed(
          db,
          FieldSeed.fromValues(
            _values(nodes: '$_aUid = A | $_bUid = B', edges: '1>2 3 forward'),
          )!,
        );
        expect(node(_aUid)[DBConstants.nodeNote], isNull);
        expect(
          rows(DBConstants.connectionTable).last[DBConstants.connectionNote],
          isNull,
        );
        expect(report.lines.first, 'Nokta notu güncellendi: "A" → not yok.');
      },
    );

    test('kapı tarafı yazılır; değişince bağlantı güncellenir', () async {
      await applyFieldSeed(
        db,
        FieldSeed.fromValues(_values(edges: '1>2 12.5 right door:right'))!,
      );
      final edges = rows(DBConstants.connectionTable);
      expect(edges.last[DBConstants.doorSide], 'right');

      final report = await applyFieldSeed(
        db,
        FieldSeed.fromValues(_values(edges: '1>2 12.5 right door:front'))!,
      );
      expect(rows(DBConstants.connectionTable), hasLength(edges.length));
      expect(
        rows(DBConstants.connectionTable).last[DBConstants.doorSide],
        'front',
      );
      expect(report.lines.last, contains('kapı: front'));
    });

    test('UID zaten kayıtlıysa nokta eklenmez, yalnızca adı güncellenir '
        '(ör. eski "101" → yeni ad)', () async {
      final renamed = FieldSeed.fromValues(
        _values(nodes: '$girisUid = Yeni Giriş Adı | $_bUid = B', edges: ''),
      )!;
      final count = rows(DBConstants.nodeTable).length;

      final report = await applyFieldSeed(db, renamed);

      final nodes = rows(DBConstants.nodeTable);
      expect(nodes, hasLength(count + 1)); // yalnızca B eklendi
      expect(
        nodes.firstWhere(
          (r) => r[DBConstants.nodeId] == girisId,
        )[DBConstants.nodeName],
        'Yeni Giriş Adı',
      );
      expect(report.lines.first, startsWith('Nokta adı güncellendi'));
    });

    test('saha verisindeki noktalar adlarını değiş tokuş edebilir', () async {
      final swapped = FieldSeed.fromValues(
        _values(
          nodes: '$girisUid = Koridor A | $koridorUid = Giriş',
          edges: '',
        ),
      )!;

      await applyFieldSeed(db, swapped);

      final names = {
        for (final r in rows(DBConstants.nodeTable))
          r[DBConstants.nodeNfcId]: r[DBConstants.nodeName],
      };
      expect(names[girisUid], 'Koridor A');
      expect(names[koridorUid], 'Giriş');
    });

    test('ad başka UID ile kayıtlıysa hata verir, hiçbir şey yazmaz', () async {
      final nodesBefore = rows(DBConstants.nodeTable);
      final conflicting = FieldSeed.fromValues(
        _values(nodes: '$_aUid = A | $_bUid = kütüphane', edges: ''),
      )!;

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
      'yüklenen veri rota planlayıcıda yalnızca yazılan yönde çalışır',
      () async {
        await applyFieldSeed(db, seed);
        final repo = NodeRepository(db);
        final nodes = await repo.findAll();
        final a = await repo.findByNfcId(_aUid);
        final c = await repo.findByNfcId(_cUid);
        final planner = RoutePlanner(
          nodeIds: nodes.map((n) => n.id!),
          connections: await repo.findAllConnections(),
        );

        final route = planner.findRoute(a!.id!, c!.id!)!;
        expect(route.totalDistanceMeters, 16.5);
        expect(route.connections.first.direction, TurnDirection.right);
        expect(planner.findRoute(c.id!, a.id!), isNull);
      },
    );
  });
}
