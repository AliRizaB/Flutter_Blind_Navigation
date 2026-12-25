import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

import '../support/sqlite.dart';

// Tamamen sentetik: adlar, UID'ler ve mesafeler gerçek değildir.
Map<String, dynamic> _seed() => {
  'nodes': [
    {
      'key': 'ODA',
      'name': 'Sentetik Oda',
      'kind': 'room',
      'floor': 0,
      'facing': 180,
      'plan_code': 'SN-Z-1',
    },
    {
      'key': 'ARA',
      'name': 'Sentetik Ara Nokta',
      'kind': 'waypoint',
      'floor': 0,
    },
    {
      'key': 'ASANSOR',
      'name': 'Sentetik Asansör',
      'kind': 'elevator',
      'floor': 0,
      'facing': 0,
      'transition': 'S_ASANSOR',
    },
  ],
  'connections': [
    {
      'from': 'ODA',
      'to': 'ARA',
      'distance_meters': 1,
      'heading': 180,
      'two_way': true,
    },
    {
      'from': 'ARA',
      'to': 'ASANSOR',
      'distance_meters': 4.5,
      'heading': 90,
      'two_way': true,
    },
  ],
};

String _encode(Map<String, dynamic> seed) => jsonEncode(seed);

String _with(void Function(Map<String, dynamic> s) edit) {
  final seed = _seed();
  edit(seed);
  return _encode(seed);
}

Map<String, dynamic> _node(Map<String, dynamic> s, int i) =>
    (s['nodes'] as List)[i] as Map<String, dynamic>;

Map<String, dynamic> _edge(Map<String, dynamic> s, int i) =>
    (s['connections'] as List)[i] as Map<String, dynamic>;

List<String> _errorsOf(String source) {
  try {
    FieldSeed.fromJson(source);
  } on FieldSeedException catch (e) {
    return e.errors;
  }
  fail('FieldSeedException bekleniyordu');
}

FieldSeed _withUids(Map<String, String> uids, {bool secondRoom = false}) =>
    FieldSeed.fromJson(
      _with((s) {
        if (secondRoom) {
          // Asansörler kartsız: UID'nin yer değiştirmesi için ikinci bir oda.
          (s['nodes'] as List).add({
            'key': 'ODA2',
            'name': 'Sentetik Oda 2',
            'kind': 'room',
            'floor': 0,
            'facing': 0,
          });
          (s['connections'] as List).add({
            'from': 'ARA',
            'to': 'ODA2',
            'distance_meters': 2,
            'heading': 0,
            'two_way': true,
          });
        }
        for (final n in (s['nodes'] as List).cast<Map<String, dynamic>>()) {
          final uid = uids[n['key']];
          if (uid != null) n['nfc_uid'] = uid;
        }
      }),
    );

void main() {
  group('FieldSeed.fromJson: plan yönlü biçim', () {
    test('UID olmadan okunur; two_way ters yönü 180° çevirerek üretir', () {
      final seed = FieldSeed.fromJson(_encode(_seed()));

      expect(seed.nodes.map((n) => n.nfcUid), [null, null, null]);
      expect(seed.nodes.map((n) => n.kind), [
        NodeKind.room,
        NodeKind.waypoint,
        NodeKind.elevator,
      ]);
      expect(seed.nodes.first.planCode, 'SN-Z-1');
      expect(seed.nodes.last.transition, 'S_ASANSOR');
      expect(seed.connections.map((c) => (c.fromKey, c.toKey, c.heading)), [
        ('ODA', 'ARA', 180),
        ('ARA', 'ODA', 0),
        ('ARA', 'ASANSOR', 90),
        ('ASANSOR', 'ARA', 270),
      ]);
      expect(
        seed.connections.map((c) => c.direction),
        everyElement(TurnDirection.forward),
      );
    });

    test('etiketsiz ara noktaya UID verilemez', () {
      final errors = _errorsOf(_with((s) => _node(s, 1)['nfc_uid'] = 'X-1'));
      expect(errors, [
        'nodes[1] ("ARA"): etiketsiz ara noktada (waypoint) "nfc_uid" olamaz.',
      ]);
    });

    test('direction ve heading birlikte, yönsüz bağlantı ve karışık yöntem '
        'reddedilir', () {
      expect(_errorsOf(_with((s) => _edge(s, 0)['direction'] = 'left')), [
        contains('"direction" ve "heading" birlikte verilemez'),
      ]);
      expect(
        _errorsOf(_with((s) => _edge(s, 1).remove('heading'))),
        containsAll([contains('yön yok'), contains('"two_way" yalnızca')]),
      );
      expect(
        _errorsOf(
          _with((s) {
            _edge(s, 1)
              ..remove('heading')
              ..remove('two_way')
              ..['direction'] = 'left';
          }),
        ),
        [contains('bir kısmı "heading", bir kısmı "direction"')],
      );
    });

    test('etiketli noktada duruş yönü (facing) zorunlu, yön 0–359', () {
      expect(_errorsOf(_with((s) => _node(s, 0).remove('facing'))), [
        contains('"ODA": "heading" kullanan dosyada etiketli noktaya'),
      ]);
      expect(
        _errorsOf(_with((s) => _edge(s, 0)['heading'] = 360)).single,
        contains('"heading" 0–359 arası tam sayı'),
      );
    });

    test(
      'geçiş grubu yalnızca asansör/merdivende; aynı katta iki kez olmaz',
      () {
        expect(
          _errorsOf(_with((s) => _node(s, 0)['transition'] = 'S_ASANSOR')),
          contains(contains('"transition" yalnızca "elevator" veya "stairs"')),
        );
        expect(
          _errorsOf(
            _with(
              (s) => (s['nodes'] as List).add({
                'key': 'ASANSOR2',
                'name': 'Sentetik Asansör 2',
                'kind': 'elevator',
                'floor': 0,
                'transition': 'S_ASANSOR',
              }),
            ),
          ),
          ['"S_ASANSOR" geçişinin aynı katta birden fazla noktası var.'],
        );
      },
    );

    group('merdiven talimatı (stairs_guidance) ve kartsız merdiven', () {
      void addStairs(Map<String, dynamic> s, Map<String, Object> extra) {
        (s['nodes'] as List).add(<String, Object>{
          'key': 'MERDIVEN',
          'name': 'Sentetik Merdiven',
          'kind': 'stairs',
          'floor': 0,
          'facing': 90,
          'transition': 'S_MERDIVEN',
          ...extra,
        });
        (s['connections'] as List).add(<String, Object>{
          'from': 'ARA',
          'to': 'MERDIVEN',
          'distance_meters': 2,
          'heading': 270,
          'two_way': true,
        });
      }

      test('merdivende okunur; baştaki/sondaki boşluk atılır', () {
        final seed = FieldSeed.fromJson(
          _with(
            (s) => addStairs(s, {
              'stairs_guidance': '  Önünüzde 10 basamak var.  ',
            }),
          ),
        );
        final stairs = seed.nodes.singleWhere((n) => n.key == 'MERDIVEN');
        expect(stairs.stairsGuidance, 'Önünüzde 10 basamak var.');
        expect(stairs.nfcUid, isNull);
        // Talimatsız merdiven de geçerlidir (genel cümle okunur).
        final plain = FieldSeed.fromJson(_with((s) => addStairs(s, {})));
        expect(
          plain.nodes.singleWhere((n) => n.key == 'MERDIVEN').stairsGuidance,
          isNull,
        );
      });

      test('boş talimat reddedilir', () {
        expect(
          _errorsOf(_with((s) => addStairs(s, {'stairs_guidance': '   '}))),
          [
            'nodes[3] ("MERDIVEN"): "stairs_guidance" boş olamaz (metin olmalı).',
          ],
        );
      });

      test('merdiven dışındaki noktada talimat reddedilir', () {
        expect(
          _errorsOf(
            _with((s) => _node(s, 2)['stairs_guidance'] = 'Basamak yok.'),
          ),
          [
            'nodes[2] ("ASANSOR"): "stairs_guidance" yalnızca "stairs" '
                'türünde kullanılabilir.',
          ],
        );
      });

      test('merdivene UID verilemez', () {
        expect(_errorsOf(_with((s) => addStairs(s, {'nfc_uid': 'X-9'}))), [
          'nodes[3] ("MERDIVEN"): merdivenlere NFC kartı konmaz; "nfc_uid" '
              'olamaz.',
        ]);
      });

      test('yüklenince veritabanına yazılır; merdiven kart beklemez', () async {
        final db = await openAppDatabase(tempDatabasePath());
        final report = await loadFieldSeed(
          db,
          FieldSeed.fromJson(
            _with(
              (s) =>
                  addStairs(s, {'stairs_guidance': 'Önünüzde 10 basamak var.'}),
            ),
          ),
        );
        final stairs = (await NodeRepository(
          db,
        ).findAll()).singleWhere((n) => n.key == 'MERDIVEN');
        expect(stairs.stairsGuidance, 'Önünüzde 10 basamak var.');
        expect(stairs.isCardless, isTrue);
        expect(report.untaggedNodes, isNot(contains('MERDIVEN')));
      });
    });
  });

  group('loadFieldSeed: anahtar kimliği ve sonradan bağlanan UID', () {
    late Database db;

    setUp(() async {
      db = await openAppDatabase(tempDatabasePath());
    });

    Future<Map<String, NavigationNode>> byKey() async => {
      for (final n in await NodeRepository(db).findAll()) n.key!: n,
    };

    test('UID olmadan yüklenir; bekleyen etiketler raporlanır', () async {
      final report = await loadFieldSeed(db, _withUids({}));

      expect(report.nodesInserted, 3);
      expect(report.connectionsInserted, 4);
      expect(
        report.tagSummary,
        // Asansör kartsız (kart beklemez); önceden "0/2 ... ASANSOR".
        'Etiketi bağlı: 0/1. Bekleyen: ODA (SN-Z-1).',
      );
      expect(
        report.lines.first,
        'Nokta eklendi: "Sentetik Oda" (etiket bağlı değil, node_id: 1).',
      );
      expect(report.lines[1], contains('etiketsiz ara nokta'));
      final nodes = await byKey();
      expect(nodes['ODA']!.nfcId, isNull);
      expect(nodes['ODA']!.facingHeading, 180);
      expect(nodes['ASANSOR']!.transitionGroup, 'S_ASANSOR');
      final edges = await NodeRepository(db).findAllConnections();
      expect(edges.map((e) => e.heading), [180, 0, 90, 270]);
    });

    test(
      'UID sonradan bağlanınca aynı kayıt güncellenir, kayıt çoğalmaz',
      () async {
        await loadFieldSeed(db, _withUids({}));
        final before = await byKey();

        final report = await loadFieldSeed(
          db,
          _withUids({'ODA': 'TEST-UID-1'}),
        );

        expect(report.nodesInserted, 0);
        expect(report.nodesUpdated, 1);
        expect(
          report.lines.single,
          'Nokta güncellendi: "Sentetik Oda" (UID: TEST-UID-1, node_id: 1; '
          'node_nfc_id).',
        );
        // Kart alabilen tek nokta bağlandı: bekleyen yok (asansör kartsız).
        expect(report.tagSummary, isNull);
        final after = await byKey();
        expect(after['ODA']!.id, before['ODA']!.id);
        expect(
          (await NodeRepository(db).findByNfcId('TEST-UID-1'))!.key,
          'ODA',
        );
        expect(await db.query(DBConstants.nodeTable), hasLength(3));

        final again = await loadFieldSeed(db, _withUids({'ODA': 'TEST-UID-1'}));
        expect(again.unchanged, isTrue);
      },
    );

    test('UID dosyadaki iki nokta arasında yer değiştirebilir', () async {
      await loadFieldSeed(
        db,
        _withUids({
          'ODA': 'TEST-UID-1',
          'ODA2': 'TEST-UID-2',
        }, secondRoom: true),
      );

      await loadFieldSeed(
        db,
        _withUids({
          'ODA': 'TEST-UID-2',
          'ODA2': 'TEST-UID-1',
        }, secondRoom: true),
      );

      final nodes = await byKey();
      expect(nodes['ODA']!.nfcId, 'TEST-UID-2');
      expect(nodes['ODA2']!.nfcId, 'TEST-UID-1');
    });

    test('dosyada UID yoksa bağ kaldırılır', () async {
      await loadFieldSeed(db, _withUids({'ODA': 'TEST-UID-1'}));
      await loadFieldSeed(db, _withUids({}));

      expect((await byKey())['ODA']!.nfcId, isNull);
      expect(await NodeRepository(db).findByNfcId('TEST-UID-1'), isNull);
    });

    test('dosyada olmayan kayda bağlı UID başka noktaya verilemez, hiçbir şey '
        'yazılmaz', () async {
      await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'Eski Test Odası',
        DBConstants.nodeNfcId: 'TEST-UID-ESKI',
      });
      await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'Eski Anahtarlı Nokta',
        DBConstants.nodeKey: 'BASKA',
        DBConstants.nodeNfcId: 'TEST-UID-BASKA',
      });

      for (final uid in ['TEST-UID-BASKA']) {
        await expectLater(
          loadFieldSeed(db, _withUids({'ODA': uid})),
          throwsA(
            isA<FieldSeedException>().having(
              (e) => e.errors.single,
              'hata',
              startsWith(
                '"$uid" etiketi zaten dosyada olmayan "Eski Anahtarlı Nokta" '
                'noktasına kayıtlı',
              ),
            ),
          ),
        );
      }
      expect(await db.query(DBConstants.nodeTable), hasLength(2));

      // Anahtarı olmayan eski kayıt aynı UID'yi taşıyorsa benimsenir.
      await loadFieldSeed(db, _withUids({'ODA': 'TEST-UID-ESKI'}));
      final oda = (await byKey())['ODA']!;
      expect((oda.id, oda.name), (1, 'Sentetik Oda'));
    });
  });

  group('loadFieldSeed: grafik değişince eski parçalar silinir', () {
    late Database db;

    setUp(() async {
      db = await openAppDatabase(tempDatabasePath());
    });

    // ARA yerine ARA_YENI (varsayılan: aynı ad; farklı anahtar ve mesafeler).
    FieldSeed revised({String? name}) => FieldSeed.fromJson(
      _with((s) {
        _node(s, 0)['nfc_uid'] = 'TEST-UID-1';
        _node(s, 1)['key'] = 'ARA_YENI';
        if (name != null) _node(s, 1)['name'] = name;
        _edge(s, 0)
          ..['to'] = 'ARA_YENI'
          ..['distance_meters'] = 2;
        _edge(s, 1)
          ..['from'] = 'ARA_YENI'
          ..['distance_meters'] = 5;
      }),
    );

    Future<Set<(String, String, double)>> edgeSet() async {
      final names = {
        for (final n in await NodeRepository(db).findAll())
          n.id: n.key ?? n.name,
      };
      return {
        for (final e in await NodeRepository(db).findAllConnections())
          (names[e.startNodeId]!, names[e.destinationNodeId]!, e.distance),
      };
    }

    test('dosyadan çıkan ara nokta ve kısayol silinir; etiketli nokta, UID '
        've node_id korunur', () async {
      await loadFieldSeed(db, _withUids({'ODA': 'TEST-UID-1'}));
      final before = (await NodeRepository(db).findByNfcId('TEST-UID-1'))!;
      final ids = {
        for (final n in await NodeRepository(db).findAll()) n.key: n.id,
      };
      // Eski sürümde kalmış dosyadaki iki nokta arasındaki kısayol.
      await db.insert(
        DBConstants.connectionTable,
        NodeConnections(
          startNodeId: ids['ODA']!,
          destinationNodeId: ids['ASANSOR']!,
          distance: 1,
          direction: TurnDirection.forward,
          heading: 90,
        ).toMap(),
      );

      final report = await loadFieldSeed(db, revised());

      expect(report.nodesDeleted, 1);
      expect(report.nodesInserted, 1);
      expect(report.connectionsDeleted, 5);
      expect(
        report.lines.first,
        'Ara nokta silindi: "Sentetik Ara Nokta" (anahtar: ARA, dosyada yok).',
      );
      expect(
        report.lines,
        contains(
          'Bağlantı silindi: Sentetik Oda → Sentetik Asansör, 1.0 m '
          '(dosyada yok).',
        ),
      );
      expect(report.summary, contains('aynı, 1 silindi.'));
      expect(await edgeSet(), {
        ('ODA', 'ARA_YENI', 2.0),
        ('ARA_YENI', 'ODA', 2.0),
        ('ARA_YENI', 'ASANSOR', 5.0),
        ('ASANSOR', 'ARA_YENI', 5.0),
      });
      final after = (await NodeRepository(db).findByNfcId('TEST-UID-1'))!;
      expect((after.id, after.key), (before.id, 'ODA'));
      expect(await db.query(DBConstants.nodeTable), hasLength(3));

      expect((await loadFieldSeed(db, revised())).unchanged, isTrue);
    });

    test('dosya dışındaki bir noktaya da bağlı ara nokta ve ilgisiz '
        'bağlantılar korunur', () async {
      await loadFieldSeed(db, _withUids({}));
      final eski = await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'Eski Test Odası',
        DBConstants.nodeNfcId: 'TEST-UID-ESKI',
      });
      final baska = await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'Başka Verinin Ara Noktası',
        DBConstants.nodeKey: 'BASKA_ARA',
        DBConstants.nodeKind: NodeKind.waypoint.dbValue,
      });
      final ara = (await NodeRepository(
        db,
      ).findAll()).firstWhere((n) => n.key == 'ARA').id!;
      for (final (a, b) in [(baska, eski), (eski, baska), (ara, baska)]) {
        await db.insert(
          DBConstants.connectionTable,
          NodeConnections(
            startNodeId: a,
            destinationNodeId: b,
            distance: 3,
            direction: TurnDirection.forward,
            heading: 0,
          ).toMap(),
        );
      }

      final report = await loadFieldSeed(
        db,
        revised(name: 'Sentetik Yeni Ara Nokta'),
      );

      // ARA, dosya dışındaki BASKA_ARA'ya bağlı olduğu için silinmez;
      // yalnızca dosyadaki noktalara dokunan bağlantıları kaldırılır.
      expect(report.nodesDeleted, 0);
      final edges = await edgeSet();
      expect(
        edges,
        containsAll([
          ('BASKA_ARA', 'Eski Test Odası', 3.0),
          ('Eski Test Odası', 'BASKA_ARA', 3.0),
          ('ARA', 'BASKA_ARA', 3.0),
        ]),
      );
      expect(edges.where((e) => e.$1 == 'ODA' || e.$2 == 'ODA'), {
        ('ODA', 'ARA_YENI', 2.0),
        ('ARA_YENI', 'ODA', 2.0),
      });
    });
  });
}
