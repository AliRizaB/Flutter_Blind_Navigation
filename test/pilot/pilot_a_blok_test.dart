import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/guidance.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

import '../../tool/src/pilot_bindings.dart';
import '../support/pilot_fixture.dart';
import '../support/sqlite.dart';

/// Zemin kat: yol-tarifi.pdf ölçümlerinden gelen toplamlar. Grafik bunları
/// tam olarak verir.
const _documentTotals = [
  // 4,50 düz + sağa 2,50 + sola 3,25 (P101) + 3,60 + 3,70 + 3,20
  ('Z_SAG_GIRIS', 'P104', 20.75),
  // P104 → 1 numaralı giriş kavşağı 24,10 + kavşak → P114 13,80
  ('P104', 'P114', 37.90),
];

/// Plandan hesaplanan toplamlar (kullanıcının verdiği değerler). Zemin katta
/// yalnızca girişten asansöre ve merdivene giden ikisi yeni tarifle
/// çelişmediği için kaldı. 1. kat grafiği değişmedi.
const _planTotals = [
  // (başlangıç, hedef, plan, grafik)
  ('Z_SAG_GIRIS', 'Z_SAG_ASANSOR', 7.0, 7.0),
  ('Z_SAG_GIRIS', 'Z_SAG_ORTA_MERDIVEN', 7.0, 7.0),
  ('P204', 'K1_SAG_ASANSOR', 39.0, 38.0),
  ('P204', 'K1_SAG_ORTA_MERDIVEN', 29.0, 29.0),
  ('P214', 'K1_SAG_ASANSOR', 11.0, 11.0),
  ('P214', 'K1_SAG_ORTA_MERDIVEN', 8.0, 8.0),
  ('K1_SAG_ASANSOR', 'K1_SAG_ORTA_MERDIVEN', 10.0, 10.0),
  ('P204', 'P214', 36.0, 36.0),
];

/// Yeni tarifin sonucu olan zemin kat toplamları. Eski plan değerleri (giriş
/// → P114 13 m, P114 → asansör 11 m, P114 → merdiven 8 m, asansör ↔ merdiven
/// 10 m) P114'ü sağ uçta varsayıyordu; belgeye göre P114 1 numaralı giriş
/// tarafında. P121–P122 ölçülmediği için alt koridor sağ uçtan bağlı değil.
const _derivedTotals = [
  ('Z_SAG_GIRIS', 'P114', 58.65),
  ('P104', 'Z_SAG_ORTA_MERDIVEN', 18.75),
  ('P104', 'Z_SAG_ASANSOR', 27.75),
  ('P114', 'Z_SAG_ORTA_MERDIVEN', 56.65),
  ('P114', 'Z_SAG_ASANSOR', 65.65),
  ('Z_SAG_ASANSOR', 'Z_SAG_ORTA_MERDIVEN', 14.0),
];

const _topRow = [
  'Z_P101_KOSESI',
  'Z_P101',
  'Z_P102',
  'Z_P103',
  'P104',
  'Z_P106',
  'Z_P107',
  'Z_P108',
  'Z_P109',
  'Z_P110',
];
const _bottomRow = ['Z_P111', 'Z_P112', 'Z_P113', 'P114', 'Z_P122'];

void main() {
  late Database db;
  late Map<String, NavigationNode> nodes;
  late Map<int, NavigationNode> byId;
  late RoutePlanner planner;
  late List<NodeConnections> edges;

  setUp(() async {
    db = await openPilotDatabase();
    nodes = await pilotNodesByKey(db);
    byId = {for (final n in nodes.values) n.id!: n};
    edges = await NodeRepository(db).findAllConnections();
    planner = RoutePlanner(
      nodeIds: nodes.values.map((n) => n.id!),
      connections: edges,
    );
  });

  RouteResult route(String from, String to) =>
      planner.findRoute(nodes[from]!.id!, nodes[to]!.id!)!;

  List<String> passed(RouteResult r) => [
    for (final c in r.connections) byId[c.destinationNodeId]!.key!,
  ];

  List<String> guided(String from, String to) => buildGuidedInstructions(
    route: route(from, to),
    nodesById: byId,
    start: nodes[from]!,
    summary: (m, s) =>
        '$to için rota hazır. Toplam yaklaşık $m metre, $s adım.',
    arrivalHint: arrivalHintFor(nodes[to]!),
  );

  test('9 etiketli konum, 20 etiketsiz ara nokta; plan kodları saklanır', () {
    final tagged = nodes.values.where((n) => !n.isWaypoint);
    expect(tagged, hasLength(9));
    expect(nodes.values.where((n) => n.isWaypoint), hasLength(20));
    expect(
      tagged.every((n) => n.nfcId != null && n.facingHeading != null),
      isTrue,
    );
    expect(
      nodes.values.where((n) => n.isWaypoint).map((n) => n.nfcId),
      everyElement(isNull),
    );
    expect(
      {
        for (final k in ['P104', 'P114', 'P204', 'P214']) k: nodes[k]!.planCode,
      },
      {
        'P104': 'MA-Z-4',
        'P114': 'MA-Z-14',
        'P204': 'MA-K1-4',
        'P214': 'MA-K1-14',
      },
    );
    expect(nodes['P104']!.name, 'P104');
    expect(
      nodes.values.where((n) => n.transitionGroup != null).map((n) => n.key),
      [
        'Z_SAG_ASANSOR',
        'Z_SAG_ORTA_MERDIVEN',
        'K1_SAG_ASANSOR',
        'K1_SAG_ORTA_MERDIVEN',
      ],
    );
  });

  test('katlar arasında grafik kenarı yok; merdiven/asansör mesafesi '
      'tahmin edilmez', () {
    final floorOf = {for (final n in nodes.values) n.id: n.floor};
    expect(
      edges.where(
        (e) => floorOf[e.startNodeId] != floorOf[e.destinationNodeId],
      ),
      isEmpty,
    );
    expect(planner.findRoute(nodes['P104']!.id!, nodes['P204']!.id!), isNull);
    expect(edges.every((e) => e.heading != null), isTrue);
  });

  for (final (from, to, meters) in _documentTotals) {
    test('$from → $to: yol tarifi belgesindeki $meters m', () {
      expect(route(from, to).totalDistanceMeters, closeTo(meters, 1e-9));
      expect(route(to, from).totalDistanceMeters, closeTo(meters, 1e-9));
    });
  }

  for (final (from, to, plan, graph) in _planTotals) {
    test('$from → $to: grafik $graph m (plan $plan m)', () {
      expect(route(from, to).totalDistanceMeters, graph);
      expect(route(to, from).totalDistanceMeters, graph);
      expect((graph - plan).abs(), lessThanOrEqualTo(1));
    });
  }

  for (final (from, to, meters) in _derivedTotals) {
    test('$from → $to: yeni tarifle $meters m', () {
      expect(route(from, to).totalDistanceMeters, closeTo(meters, 1e-9));
      expect(route(to, from).totalDistanceMeters, closeTo(meters, 1e-9));
    });
  }

  test('Sağ giriş → P104: P101–P103 etiketsiz kapılardan geçer', () {
    expect(passed(route('Z_SAG_GIRIS', 'P104')), [
      'Z_GIRIS2_KAVSAK',
      'Z_P101_KOSESI',
      'Z_P101',
      'Z_P102',
      'Z_P103',
      'P104',
    ]);
    expect(
      ['Z_P101', 'Z_P102', 'Z_P103'].map((k) => nodes[k]!.kind),
      everyElement(NodeKind.waypoint),
    );
  });

  test('P104 → P114 1 numaralı giriş kavşağından geçer: 24,10 + 13,80 m', () {
    final r = route('P104', 'P114');
    expect(passed(r), [
      'Z_P106',
      'Z_P107',
      'Z_P108',
      'Z_P109',
      'Z_P110',
      'Z_GIRIS1_KAVSAK',
      'Z_P111',
      'Z_P112',
      'Z_P113',
      'P114',
    ]);
    expect(
      route('P104', 'Z_GIRIS1_KAVSAK').totalDistanceMeters,
      closeTo(24.10, 1e-9),
    );
    expect(
      route('Z_GIRIS1_KAVSAK', 'P114').totalDistanceMeters,
      closeTo(13.80, 1e-9),
    );
    expect(nodes['Z_GIRIS1_KAVSAK']!.nfcId, isNull);
  });

  test('üst ve alt koridor arasında doğrudan (6 m) geçiş yok; P122 çıkmaz '
      'uç, P121 bağlantısı yok', () {
    final top = {for (final k in _topRow) nodes[k]!.id};
    final bottom = {for (final k in _bottomRow) nodes[k]!.id};
    expect(
      edges.where(
        (e) =>
            (top.contains(e.startNodeId) &&
                bottom.contains(e.destinationNodeId)) ||
            (bottom.contains(e.startNodeId) &&
                top.contains(e.destinationNodeId)),
      ),
      isEmpty,
    );

    final p122 = nodes['Z_P122']!.id;
    final p122Edges = edges.where(
      (e) => e.startNodeId == p122 || e.destinationNodeId == p122,
    );
    expect(
      {
        for (final e in p122Edges)
          byId[e.startNodeId == p122 ? e.destinationNodeId : e.startNodeId]!
              .key,
      },
      {'Z_GIRIS2_KAVSAK'},
    );
    expect(passed(route('Z_SAG_GIRIS', 'P114')), contains('P104'));
  });

  test('turnBetween: dönüş yürüme yönüne göredir', () {
    // Güneye bakarken doğu solda, batı sağdadır.
    expect(turnBetween(180, 90), TurnDirection.left);
    expect(turnBetween(180, 270), TurnDirection.right);
    expect(turnBetween(270, 180), TurnDirection.left);
    expect(turnBetween(90, 0), TurnDirection.left);
    expect(turnBetween(0, 90), TurnDirection.right);
    expect(turnBetween(90, 90), TurnDirection.forward);
    expect(turnBetween(0, 180), TurnDirection.backward);
    expect(turnBetween(350, 10), TurnDirection.forward);
  });

  test('Sağ giriş → P104: düz, sağa ve sola dönüş ayrı adımlar', () {
    expect(guided('Z_SAG_GIRIS', 'P104'), [
      'P104 için rota hazır. Toplam yaklaşık 20,8 metre, 3 adım.',
      '1. Giriş kapısına sırtınızı verin. Yaklaşık 4,5 metre düz ilerleyin. '
          'Sonraki nokta: 2 numaralı giriş kavşağı.',
      '2. Sağa dönün ve yaklaşık 2,5 metre ilerleyin. '
          'Sonraki nokta: P101 koridoru köşesi.',
      '3. Sola dönün ve yaklaşık 13,8 metre ilerleyin. Varış noktası: P104. '
          'Kapıdaki etiketi okutun.',
    ]);
  });

  test('P104 → P114: koridor, kavşaktan karşıya geçiş ve alt koridor ayrı '
      'adımlar', () {
    expect(guided('P104', 'P114'), [
      'P114 için rota hazır. Toplam yaklaşık 37,9 metre, 3 adım.',
      '1. Kapıya sırtınızı verin. Sağa dönün ve yaklaşık 21,1 metre ilerleyin. '
          'Sonraki nokta: P110 kapısı.',
      '2. Sola dönün ve yaklaşık 6 metre ilerleyin. Sonraki nokta: P111 '
          'kapısı.',
      '3. Sola dönün ve yaklaşık 10,8 metre ilerleyin. Varış noktası: P114. '
          'Kapıdaki etiketi okutun.',
    ]);
    expect(guided('P114', 'P104'), [
      'P104 için rota hazır. Toplam yaklaşık 37,9 metre, 3 adım.',
      '1. Kapıya sırtınızı verin. Sola dönün ve yaklaşık 10,8 metre ilerleyin. '
          'Sonraki nokta: P111 kapısı.',
      '2. Sağa dönün ve yaklaşık 6 metre ilerleyin. Sonraki nokta: P110 '
          'kapısı.',
      '3. Sağa dönün ve yaklaşık 21,1 metre ilerleyin. Varış noktası: P104. '
          'Kapıdaki etiketi okutun.',
    ]);
  });

  test(
    'kat değişimi seçenekleri: yalnızca bu kattaki etiketi bağlı geçişler',
    () async {
      final all = nodes.values.toList();
      final both = findTransitionOptions(
        start: nodes['Z_SAG_GIRIS']!,
        toFloor: 1,
        nodes: all,
        planner: planner,
      );
      expect(
        both.available.map(
          (o) =>
              (o.label, o.here.key, o.there.key, o.route.totalDistanceMeters),
        ),
        [
          ('Asansör', 'Z_SAG_ASANSOR', 'K1_SAG_ASANSOR', 7.0),
          ('Merdiven', 'Z_SAG_ORTA_MERDIVEN', 'K1_SAG_ORTA_MERDIVEN', 7.0),
        ],
      );
      expect(
        matchTransitionChoice('Asansörle', both.available)!.group,
        'SAG_ASANSOR',
      );
      expect(
        matchTransitionChoice('merdivenden çıkacağım', both.available)!.group,
        'SAG_ORTA_MERDIVEN',
      );
      expect(matchTransitionChoice('P214', both.available), isNull);
      expect(
        matchTransitionChoice('asansör ya da merdiven', both.available),
        isNull,
      );

      final partial = await openPilotDatabase(
        uids: {...testUids}..remove('Z_SAG_ASANSOR'),
      );
      final pNodes = (await NodeRepository(partial).findAll()).toList();
      final pPlanner = RoutePlanner(
        nodeIds: pNodes.map((n) => n.id!),
        connections: await NodeRepository(partial).findAllConnections(),
      );
      final one = findTransitionOptions(
        start: pNodes.firstWhere((n) => n.key == 'Z_SAG_GIRIS'),
        toFloor: 1,
        nodes: pNodes,
        planner: pPlanner,
      );
      expect(one.available.map((o) => o.label), ['Merdiven']);
      expect(one.unboundHere.map((n) => n.key), ['Z_SAG_ASANSOR']);
    },
  );

  test('telefondaki önceki pilot grafiği güncellenir: UID ve node_id '
      'korunur, eski zemin kat kısayolları silinir', () async {
    final phone = await openAppDatabase(tempDatabasePath());
    final previous = File(
      'test/fixtures/pilot_a_blok_onceki.json',
    ).readAsStringSync();
    await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(previous, testUids)),
    );
    Future<Map<String, NavigationNode>> keyed() => pilotNodesByKey(phone);
    final before = await keyed();
    // Eski grafikte P114 sağ uçta, girişe 14 m idi.
    expect(before['Z_MERDIVEN_ONU'], isNotNull);

    final report = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(pilotSeedSource(), testUids)),
    );

    expect(
      report.summary,
      'Noktalar: 15 eklendi, 0 güncellendi, 14 aynı, 5 silindi. '
      'Bağlantılar: 36 eklendi, 0 güncellendi, 18 aynı, 18 silindi.',
    );
    expect(
      report.lines,
      contains(startsWith('Ara nokta silindi: "Zemin kat merdiven önü"')),
    );
    final after = await keyed();
    for (final key in testUids.keys) {
      expect(
        (after[key]!.id, after[key]!.nfcId),
        (before[key]!.id, testUids[key]),
        reason: key,
      );
    }
    expect(after.keys.toSet(), nodes.keys.toSet());
    expect(
      await phone.query(DBConstants.connectionTable),
      hasLength(edges.length),
    );

    final phonePlanner = RoutePlanner(
      nodeIds: after.values.map((n) => n.id!),
      connections: await NodeRepository(phone).findAllConnections(),
    );
    expect(
      phonePlanner
          .findRoute(after['Z_SAG_GIRIS']!.id!, after['P114']!.id!)!
          .totalDistanceMeters,
      closeTo(58.65, 1e-9),
    );

    final again = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(pilotSeedSource(), testUids)),
    );
    expect(again.unchanged, isTrue);
  });
}
