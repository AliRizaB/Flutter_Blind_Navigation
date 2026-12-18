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
///
/// Belgedeki P104 → P114 37,90 m (1 numaralı giriş kavşağı üzerinden) artık
/// en kısa yol değil: harita_zemin_kat_son.drawio çizimindeki P104 ↔ P118
/// geçidi (6,5 m) yolu 21 m'ye indirir. Kavşak üzerinden yol ayrıca test
/// edilir (P110 köşe modeliyle 4 m uzadı).
const _documentTotals = [
  // 4,50 düz + sağa 2,50 + sola 3,25 (P101) + 3,60 + 3,70 + 3,20
  ('Z_SAG_GIRIS', 'P104', 20.75),
];

/// Plandan hesaplanan toplamlar (kullanıcının verdiği değerler). Zemin katta
/// yalnızca girişten asansöre ve merdivene giden ikisi yeni tarifle
/// çelişmediği için kaldı. 1. kat çizimle değişti (bkz. [_floor1Totals]).
const _planTotals = [
  // (başlangıç, hedef, plan, grafik)
  ('Z_SAG_GIRIS', 'Z_SAG_ASANSOR', 7.0, 7.0),
  ('Z_SAG_GIRIS', 'Z_SAG_ORTA_MERDIVEN', 7.0, 7.0),
];

/// 1. kat, kat_1_harita.drawio çiziminden. Kat artık zemin katın aynası:
/// üst koridor P201–P210, alt koridor P211–P222, iki uçta merdiven kavşağı.
/// P204 üst, P214 alt koridorda olduğu için eski plan değerleri geçersiz
/// (parantez içinde): P204 → asansör 38 → 25,75, P204 → merdiven 29 → 16,25,
/// P214 → asansör 11 → 34,20, P214 → merdiven 8 → 30,70, asansör ↔ merdiven
/// 10 → 9,50, P204 ↔ P214 36 → 38,40 (sol merdiven kavşağı üzerinden).
const _floor1Totals = [
  ('P204', 'K1_SAG_ASANSOR', 25.75),
  ('P204', 'K1_SAG_ORTA_MERDIVEN', 16.25),
  ('P214', 'K1_SAG_ASANSOR', 34.2),
  ('P214', 'K1_SAG_ORTA_MERDIVEN', 30.7),
  ('K1_SAG_ASANSOR', 'K1_SAG_ORTA_MERDIVEN', 9.5),
  ('P204', 'P214', 38.4),
];

/// Zemin kat çiziminden (harita_zemin_kat_son.drawio) sonraki toplamlar.
/// Çizimde alt koridor sağ uçta ölçüldü (P114 → P122, P121–P122 3,4 m) ve
/// üst/alt koridor P104 ↔ P118 geçidiyle bağlandı; grafik artık döngülü.
/// Bu yüzden P114'e giden yollar kısaldı (eski değerler parantez içinde):
/// giriş → P114 58,65 → 35,50 (sağ kavşak → P122 → alt koridor), P104 ↔
/// P114 37,90 → 21,00 (geçit), P114 → merdiven 56,65 → 33,50, P114 →
/// asansör 65,65 → 42,50. Sol giriş yeni.
const _derivedTotals = [
  ('P104', 'P114', 21.0),
  ('Z_SAG_GIRIS', 'P114', 35.5),
  ('P104', 'Z_SAG_ORTA_MERDIVEN', 18.75),
  ('P104', 'Z_SAG_ASANSOR', 27.75),
  ('P114', 'Z_SAG_ORTA_MERDIVEN', 33.5),
  ('P114', 'Z_SAG_ASANSOR', 42.5),
  ('Z_SAG_ASANSOR', 'Z_SAG_ORTA_MERDIVEN', 14.0),
  ('Z_SOL_GIRIS', 'P114', 17.9),
  ('Z_SOL_GIRIS', 'P104', 32.2),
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
  'Z_P110_KOSESI',
];
const _bottomRow = [
  'Z_P111',
  'Z_P112',
  'Z_P113',
  'P114',
  'Z_P115',
  'Z_P116',
  'Z_P117',
  'Z_P118',
  'Z_P119',
  'Z_P120',
  'Z_P121',
  'Z_P122',
];

void main() {
  late Database db;
  late Map<String, NavigationNode> nodes;
  late Map<int, NavigationNode> byId;
  late RoutePlanner planner;
  late List<NodeConnections> edges;

  setUp(() async {
    // Sahadaki bugünkü kart durumu (7 bağlı konum).
    db = await openPilotDatabase(uids: fieldTestUids);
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
    summary: (distance) => '$to için rota hazır. Toplam $distance.',
    arrivalHint: arrivalHintFor(nodes[to]!),
  );

  // 10 → 17 konum: sarı odalar (Z_P101, Z_P110, Z_P111, Z_P118, Z_P122)
  // aranabilsin diye artık oda; sol merdiven her iki katta eklendi. Ara
  // noktalar 47 → 41 (sarı odalar 5 ve 1. kat sol merdiven kavşağı artık
  // ara nokta değil). Sahada 7 konumun kartı bağlı; 6 kart bekliyor; 4
  // merdiven kartsız (tasarım).
  test('17 konum (4 kartsız merdiven), 41 etiketsiz ara nokta; plan kodları '
      'saklanır', () {
    final tagged = nodes.values.where((n) => !n.isWaypoint);
    expect(tagged, hasLength(17));
    expect(nodes.values.where((n) => n.isWaypoint), hasLength(41));
    expect(
      nodes.values.where((n) => n.isWaypoint && n.floor == 1),
      hasLength(23),
    );
    expect(nodes['Z_SOL_GIRIS']!.kind, NodeKind.entrance);
    expect(nodes['Z_SOL_GIRIS']!.facingHeading, 90);
    expect(tagged.every((n) => n.facingHeading != null), isTrue);
    expect({
      for (final n in tagged)
        if (n.nfcId != null) n.key,
    }, fieldTestUids.keys.toSet());
    expect(
      [
        for (final n in tagged)
          if (n.kind == NodeKind.stairs) (n.key, n.nfcId),
      ],
      [
        ('Z_SAG_ORTA_MERDIVEN', null),
        ('Z_SOL_GIRIS_MERDIVEN', null),
        ('K1_SAG_ORTA_MERDIVEN', null),
        ('K1_SOL_GIRIS_MERDIVEN', null),
      ],
    );
    for (final key in ['Z_P101', 'Z_P110', 'Z_P111', 'Z_P118', 'Z_P122']) {
      expect(nodes[key]!.kind, NodeKind.room, reason: key);
      expect(nodes[key]!.nfcId, isNull, reason: key);
    }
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
    // Adlar çizimden: oda kodu ve oda sahipleri.
    expect(
      nodes['P104']!.name,
      'P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan odası',
    );
    expect(nodes['P204']!.name, 'P204');
    expect(
      nodes.values.where((n) => n.transitionGroup != null).map((n) => n.key),
      [
        'Z_SAG_ASANSOR',
        'Z_SAG_ORTA_MERDIVEN',
        'Z_SOL_GIRIS_MERDIVEN',
        'K1_SAG_ASANSOR',
        'K1_SAG_ORTA_MERDIVEN',
        'K1_SOL_GIRIS_MERDIVEN',
      ],
    );
    // Merdiven talimatı: zeminde çıkış, 1. katta iniş.
    for (final key in ['Z_SAG_ORTA_MERDIVEN', 'Z_SOL_GIRIS_MERDIVEN']) {
      expect(nodes[key]!.stairsGuidance, contains('Çıktıktan sonra sağa'));
    }
    for (final key in ['K1_SAG_ORTA_MERDIVEN', 'K1_SOL_GIRIS_MERDIVEN']) {
      expect(nodes[key]!.stairsGuidance, contains('İndikten sonra sola'));
    }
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

  for (final (from, to, meters) in _floor1Totals) {
    test('1. kat $from → $to: çizimle $meters m', () {
      expect(route(from, to).totalDistanceMeters, closeTo(meters, 1e-9));
      expect(route(to, from).totalDistanceMeters, closeTo(meters, 1e-9));
    });
  }

  for (final (from, to, meters) in _derivedTotals) {
    test('$from → $to: yeni tarifle $meters m', () {
      expect(route(from, to).totalDistanceMeters, closeTo(meters, 1e-9));
      expect(route(to, from).totalDistanceMeters, closeTo(meters, 1e-9));
    });
  }

  // P101 artık oda (sarı: kart bekliyor); P102–P103 etiketsiz kapı.
  test('Sağ giriş → P104: P101–P103 kapılarından geçer', () {
    expect(passed(route('Z_SAG_GIRIS', 'P104')), [
      'Z_GIRIS2_KAVSAK',
      'Z_P101_KOSESI',
      'Z_P101',
      'Z_P102',
      'Z_P103',
      'P104',
    ]);
    expect(['Z_P101', 'Z_P102', 'Z_P103'].map((k) => nodes[k]!.kind), [
      NodeKind.room,
      NodeKind.waypoint,
      NodeKind.waypoint,
    ]);
    expect(nodes['Z_P101']!.nfcId, isNull);
  });

  test('P104 → P114 P118 geçidinden geçer: 6,5 + 14,5 m', () {
    expect(passed(route('P104', 'P114')), [
      'Z_P118',
      'Z_P117',
      'Z_P116',
      'Z_P115',
      'P114',
    ]);
    expect(route('Z_P118', 'P114').totalDistanceMeters, closeTo(14.5, 1e-9));
    expect(nodes['Z_P118']!.nfcId, isNull);
  });

  test('1 numaralı giriş kavşağı üzerinden eski yol: P110 köşe modeliyle '
      '24,10 yerine 28,10 + 13,80 m', () {
    // Eski pilot: P110 → kavşak 3 m. Çizim: P110 → köşe 4,5 + köşe → kavşak
    // 2,5 = 7 m (sahada doğrulanacak).
    expect(
      route('P104', 'Z_GIRIS1_KAVSAK').totalDistanceMeters,
      closeTo(28.10, 1e-9),
    );
    expect(passed(route('P104', 'Z_GIRIS1_KAVSAK')).sublist(4), [
      'Z_P110',
      'Z_P110_KOSESI',
      'Z_GIRIS1_KAVSAK',
    ]);
    expect(
      route('Z_GIRIS1_KAVSAK', 'P114').totalDistanceMeters,
      closeTo(13.80, 1e-9),
    );
    expect(nodes['Z_GIRIS1_KAVSAK']!.nfcId, isNull);
  });

  test('P110 kavşağa doğrudan değil köşe üzerinden bağlı', () {
    final p110 = nodes['Z_P110']!.id;
    final neighbours = {
      for (final e in edges)
        if (e.startNodeId == p110) byId[e.destinationNodeId]!.key,
    };
    expect(neighbours, {'Z_P109', 'Z_P110_KOSESI'});
    expect(passed(route('Z_SOL_GIRIS', 'Z_P110')), [
      'Z_GIRIS1_KAVSAK',
      'Z_P110_KOSESI',
      'Z_P110',
    ]);
    expect(
      route('Z_GIRIS1_KAVSAK', 'Z_P110').totalDistanceMeters,
      closeTo(7.0, 1e-9),
    );
  });

  test('üst ve alt koridor arasındaki tek doğrudan geçiş P104 ↔ P118 '
      '(6,5 m); P122 artık çıkmaz uç değil, P121 bağlı', () {
    final top = {for (final k in _topRow) nodes[k]!.id};
    final bottom = {for (final k in _bottomRow) nodes[k]!.id};
    final crossing = edges.where(
      (e) =>
          (top.contains(e.startNodeId) &&
              bottom.contains(e.destinationNodeId)) ||
          (bottom.contains(e.startNodeId) && top.contains(e.destinationNodeId)),
    );
    expect(
      {
        for (final e in crossing)
          (
            byId[e.startNodeId]!.key,
            byId[e.destinationNodeId]!.key,
            e.distance,
            e.heading,
          ),
      },
      {('P104', 'Z_P118', 6.5, 180), ('Z_P118', 'P104', 6.5, 0)},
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
      {'Z_GIRIS2_KAVSAK', 'Z_P121'},
    );
    expect(route('Z_P121', 'Z_P122').totalDistanceMeters, closeTo(3.4, 1e-9));
    // Sağ girişten P114'e alt koridorun sağ ucundan gidilir; P104'ten değil.
    expect(passed(route('Z_SAG_GIRIS', 'P114')), [
      'Z_GIRIS2_KAVSAK',
      'Z_P122',
      'Z_P121',
      'Z_P120',
      'Z_P119',
      'Z_P118',
      'Z_P117',
      'Z_P116',
      'Z_P115',
      'P114',
    ]);
  });

  test(
    '1. kat: P204 → P214 sol merdiven kavşağından geçer; orta geçit yok',
    () {
      expect(passed(route('P204', 'P214')), [
        'K1_P205',
        'K1_P206',
        'K1_P207',
        'K1_P208',
        'K1_P209',
        'K1_P210',
        'K1_P210_KOSESI',
        'K1_SOL_GIRIS_MERDIVEN',
        'K1_P211',
        'K1_P212',
        'K1_P213',
        'P214',
      ]);
      // Sol merdiven artık merdiven (kartsız) ve kat geçişi: zemin tarafı
      // 1 numaralı giriş kavşağına 0,5 m.
      expect(nodes['K1_SOL_GIRIS_MERDIVEN']!.kind, NodeKind.stairs);
      expect(
        nodes['K1_SOL_GIRIS_MERDIVEN']!.transitionGroup,
        'SOL_GIRIS_MERDIVEN',
      );
      // Eski 1. kat ara noktaları dosyada yok.
      for (final old in [
        'K1_MERDIVEN_ONU',
        'K1_P204_KORIDOR_UCU',
        'K1_P214_KORIDOR_UCU',
        'K1_P204_HIZASI',
        'K1_P214_HIZASI',
      ]) {
        expect(nodes[old], isNull, reason: old);
      }
    },
  );

  test("1. kat: P211 köşesi çizimdeki gibi yalnızca P211'e bağlı uç", () {
    final corner = nodes['K1_P211_KOSESI']!.id;
    expect(
      {
        for (final e in edges)
          if (e.startNodeId == corner) byId[e.destinationNodeId]!.key,
      },
      {'K1_P211'},
    );
    expect(passed(route('P204', 'P214')), isNot(contains('K1_P211_KOSESI')));
  });

  test('1. kat kavşak ve köşelerde dönüş yönleri', () {
    // P204 kapısına sırt: güney. Batıya sağ; P210 köşesinden güneye sol;
    // P211'den doğuya sol. Aynı yöndeki kapılar ve kavşak tek adımda.
    expect(guided('P204', 'P214'), [
      'P214 için rota hazır. Toplam yaklaşık 38,4 metre.',
      '1. Kapıya sırtınızı verin. Sağa dönün ve yaklaşık 22,1 metre '
          'ilerleyin. Sonraki nokta: Kat 1 P210 köşesi.',
      // Kartsız sol merdivenden düz geçiş tek adım (kart okutulacak yer
      // değil).
      '2. Sola dönün ve yaklaşık 5,5 metre ilerleyin. Sonraki nokta: P211 '
          'kapısı.',
      '3. Sola dönün ve yaklaşık 10,8 metre ilerleyin. Varış noktası: P214. '
          'Kapıdaki etiketi okutun.',
    ]);
    // P204'ten doğuya sol, P201 köşesinden güneye sağ.
    expect(guided('P204', 'K1_SAG_ORTA_MERDIVEN'), [
      'K1_SAG_ORTA_MERDIVEN için rota hazır. Toplam yaklaşık 16,3 metre.',
      '1. Kapıya sırtınızı verin. Sola dönün ve yaklaşık 13,8 metre '
          'ilerleyin. Sonraki nokta: Kat 1 P201 köşesi.',
      // Merdivende kart yok: varışta kart istenmez, merdiven talimatı
      // (iniş) okunur.
      '2. Sağa dönün ve yaklaşık 2,5 metre ilerleyin. Varış noktası: Kat 1 '
          'sağ giriş merdiveni. Şu an merdivenin önündesiniz. Önünüzde 10 '
          'basamak var. İndikten sonra sola dönüp 1 adım ilerleyin, tekrar '
          'sola dönüp 10 basamak daha inin.',
    ]);
    // P214 kapısına sırt: kuzey. Doğuya sağ; P222'den asansöre aynı yön.
    expect(guided('P214', 'K1_SAG_ASANSOR'), [
      'K1_SAG_ASANSOR için rota hazır. Toplam yaklaşık 34,2 metre.',
      '1. Kapıya sırtınızı verin. Sağa dönün ve yaklaşık 34,2 metre '
          'ilerleyin. Varış noktası: 1. kat sağ asansör. Buradaki etiketi '
          'okutun.',
    ]);
  });

  test('her iki katta asansör ve iki merdiven geçişi: grup başına katta bir '
      'nokta; merdivenler kartsız ama sunulur', () {
    final groups = <String, Map<int?, List<String>>>{};
    for (final n in nodes.values.where((n) => n.transitionGroup != null)) {
      ((groups[n.transitionGroup!] ??= {})[n.floor] ??= []).add(n.key!);
    }
    expect(groups, {
      'SAG_ASANSOR': {
        0: ['Z_SAG_ASANSOR'],
        1: ['K1_SAG_ASANSOR'],
      },
      'SAG_ORTA_MERDIVEN': {
        0: ['Z_SAG_ORTA_MERDIVEN'],
        1: ['K1_SAG_ORTA_MERDIVEN'],
      },
      'SOL_GIRIS_MERDIVEN': {
        0: ['Z_SOL_GIRIS_MERDIVEN'],
        1: ['K1_SOL_GIRIS_MERDIVEN'],
      },
    });
    final down = findTransitionOptions(
      start: nodes['P204']!,
      toFloor: 0,
      nodes: nodes.values.toList(),
      planner: planner,
    );
    expect(
      down.available.map(
        (o) => (o.here.key, o.there.key, o.route.totalDistanceMeters),
      ),
      unorderedEquals([
        ('K1_SAG_ORTA_MERDIVEN', 'Z_SAG_ORTA_MERDIVEN', 16.25),
        ('K1_SOL_GIRIS_MERDIVEN', 'Z_SOL_GIRIS_MERDIVEN', 24.6),
        ('K1_SAG_ASANSOR', 'Z_SAG_ASANSOR', 25.75),
      ]),
    );
    expect(down.unboundHere, isEmpty);
    // P214'ten sol merdiven daha yakın.
    expect(
      route('P214', 'K1_SOL_GIRIS_MERDIVEN').totalDistanceMeters,
      closeTo(13.8, 1e-9),
    );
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

  // Adlar çizimden: ara noktalar "Sağ girişin 4,5 metre ilerisi" gibi; oda
  // adları rota metninde kısa okunur (oda kodu ve kişiler, unvansız).
  test('Sağ giriş → P104: düz, sağa ve sola dönüş ayrı adımlar', () {
    expect(guided('Z_SAG_GIRIS', 'P104'), [
      'P104 için rota hazır. Toplam yaklaşık 20,8 metre.',
      '1. Giriş kapısına sırtınızı verin. Yaklaşık 4,5 metre düz ilerleyin. '
          'Sonraki nokta: Sağ girişin 4,5 metre ilerisi.',
      '2. Sağa dönün ve yaklaşık 2,5 metre ilerleyin. '
          'Sonraki nokta: P101 köşesi.',
      // P101 artık oda ama kartı bağlı değil: düz yürüyüşü bölmez.
      '3. Sola dönün ve yaklaşık 13,8 metre ilerleyin. Varış noktası: P104 '
          '(Oğuzhan Arı ve Burak Arslan). Kapıdaki etiketi okutun.',
    ]);
  });

  test('P104 → P114: geçitten düz, sonra alt koridorda tek adım', () {
    // P104'te kapıya sırt (güney); geçit güneye düz. P118'de batıya dönmek
    // güneye bakarken sağdır. P117–P115 aynı yönde tek adımda birleşir.
    expect(guided('P104', 'P114'), [
      'P114 için rota hazır. Toplam yaklaşık 21 metre.',
      '1. Kapıya sırtınızı verin. Yaklaşık 6,5 metre düz ilerleyin. '
          'Sonraki nokta: P118 (Gökçen Turan ve Ahmet Karakiraz).',
      '2. Sağa dönün ve yaklaşık 14,5 metre ilerleyin. Varış noktası: P114 '
          '(Alpaslan Kibar ve Faruk Dursun). Kapıdaki etiketi okutun.',
    ]);
    expect(guided('P114', 'P104'), [
      'P104 için rota hazır. Toplam yaklaşık 21 metre.',
      '1. Kapıya sırtınızı verin. Sağa dönün ve yaklaşık 14,5 metre ilerleyin. '
          'Sonraki nokta: P118 (Gökçen Turan ve Ahmet Karakiraz).',
      '2. Sola dönün ve yaklaşık 6,5 metre ilerleyin. Varış noktası: P104 '
          '(Oğuzhan Arı ve Burak Arslan). Kapıdaki etiketi okutun.',
    ]);
  });

  test("Sağ giriş → P114: sağ kavşaktan sola, P122'den sağa, alt koridor "
      'tek adım', () {
    expect(guided('Z_SAG_GIRIS', 'P114'), [
      'P114 için rota hazır. Toplam yaklaşık 35,5 metre.',
      '1. Giriş kapısına sırtınızı verin. Yaklaşık 4,5 metre düz ilerleyin. '
          'Sonraki nokta: Sağ girişin 4,5 metre ilerisi.',
      '2. Sola dönün ve yaklaşık 3 metre ilerleyin. Sonraki nokta: P122 '
          '(Mustafa Koç).',
      // P122 ve P118 kartsız: alt koridor tek adım.
      '3. Sağa dönün ve yaklaşık 28 metre ilerleyin. Varış noktası: P114 '
          '(Alpaslan Kibar ve Faruk Dursun). Kapıdaki etiketi okutun.',
    ]);
  });

  test('Sol giriş (facing 90) başlangıçlı rotalar', () {
    // Sol girişe sırt verince doğuya bakılır; kavşaktan kuzeye sol, P110
    // köşesinden doğuya sağ. P110 ve P109–P106 kapıları tek adımda.
    expect(guided('Z_SOL_GIRIS', 'P104'), [
      'P104 için rota hazır. Toplam yaklaşık 32,2 metre.',
      '1. Giriş kapısına sırtınızı verin. Yaklaşık 4,1 metre düz ilerleyin. '
          'Sonraki nokta: Sol girişin 4,1 metre ilerisi.',
      '2. Sola dönün ve yaklaşık 2,5 metre ilerleyin. Sonraki nokta: P110 '
          'köşesi.',
      '3. Sağa dönün ve yaklaşık 25,6 metre ilerleyin. Varış noktası: P104 '
          '(Oğuzhan Arı ve Burak Arslan). Kapıdaki etiketi okutun.',
    ]);
    expect(guided('Z_SOL_GIRIS', 'P114'), [
      'P114 için rota hazır. Toplam yaklaşık 17,9 metre.',
      '1. Giriş kapısına sırtınızı verin. Yaklaşık 4,1 metre düz ilerleyin. '
          'Sonraki nokta: Sol girişin 4,1 metre ilerisi.',
      '2. Sağa dönün ve yaklaşık 3 metre ilerleyin. Sonraki nokta: P111 '
          '(Emre Erol ve Emrullah Tan).',
      '3. Sola dönün ve yaklaşık 10,8 metre ilerleyin. Varış noktası: P114 '
          '(Alpaslan Kibar ve Faruk Dursun). Kapıdaki etiketi okutun.',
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
        // Sol merdiven yeni (kartsız merdivenler de sunulur); en uzak.
        [
          ('Asansör', 'Z_SAG_ASANSOR', 'K1_SAG_ASANSOR', 7.0),
          ('Merdiven', 'Z_SAG_ORTA_MERDIVEN', 'K1_SAG_ORTA_MERDIVEN', 7.0),
          ('Merdiven', 'Z_SOL_GIRIS_MERDIVEN', 'K1_SOL_GIRIS_MERDIVEN', 49.35),
        ],
      );
      expect(
        [for (final o in both.available) o.choiceLabel(both.available)],
        ['Asansör', 'Sağ merdiven', 'Sol merdiven'],
      );
      expect(
        matchTransitionChoice('Asansörle', both.available)!.group,
        'SAG_ASANSOR',
      );
      // İki merdiven: taraf söylenmezse en yakını, söylenirse o taraf.
      expect(
        matchTransitionChoice('merdivenden çıkacağım', both.available)!.group,
        'SAG_ORTA_MERDIVEN',
      );
      expect(
        matchTransitionChoice('sol merdiven', both.available)!.group,
        'SOL_GIRIS_MERDIVEN',
      );
      expect(
        matchTransitionChoice('sağ merdivenden', both.available)!.group,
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
      // Merdivenler kartsız olduğu için asansör kartı bağlı değilken bile iki
      // merdiven seçeneği kalır (eskiden tek kartlı merdiven vardı).
      expect(one.available.map((o) => o.choiceLabel(one.available)), [
        'Sağ merdiven',
        'Sol merdiven',
      ]);
      expect(one.unboundHere.map((n) => n.key), ['Z_SAG_ASANSOR']);
    },
  );

  test('telefondaki önceki pilot grafiği güncellenir: UID ve node_id '
      'korunur, eski zemin kat kısayolları silinir', () async {
    final phone = await openAppDatabase(tempDatabasePath());
    // Eski sürümde merdivenler kartlıydı: eski merdiven UID'leri de yazılır.
    await seedLegacyPhone(phone, 'test/fixtures/pilot_a_blok_onceki.json');
    Future<Map<String, NavigationNode>> keyed() => pilotNodesByKey(phone);
    final before = await keyed();
    // Eski grafikte P114 sağ uçta, girişe 14 m idi.
    expect(before['Z_MERDIVEN_ONU'], isNotNull);

    final report = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(pilotSeedSource(), testUids)),
    );

    // Güncel dosya 58 nokta: eski 9 konumdan 5'i aynı; 4'ü güncellendi (P104
    // ve P114 adlarına kişi adları eklendi; iki sağ merdiven yeniden adlandı,
    // kartı kaldırıldı ve merdiven talimatı aldı). 49 eklendi (sol merdiven
    // ve sarı odalar dahil); eski 5 zemin + 5 1. kat ara noktası silindi. 118
    // yönlü kenardan yalnızca sağ giriş ↔ asansör (2) aynı kaldı. (Merdiven
    // kartsız olmadan önce: 48 eklendi, 0 güncellendi, 9 aynı; 114 eklendi.)
    expect(
      report.summary,
      'Noktalar: 49 eklendi, 4 güncellendi, 5 aynı, 10 silindi. '
      'Bağlantılar: 116 eklendi, 0 güncellendi, 2 aynı, 34 silindi.',
    );
    expect(
      report.lines,
      contains(startsWith('Ara nokta silindi: "Zemin kat merdiven önü"')),
    );
    final after = await keyed();
    for (final key in legacyTestUids.keys) {
      expect(
        (after[key]!.id, after[key]!.nfcId),
        (before[key]!.id, testUids[key]),
        reason: key,
      );
    }
    expect(after['Z_SOL_GIRIS']!.nfcId, testUids['Z_SOL_GIRIS']);
    // Eski merdiven UID'leri silinir; node_id ve geçiş grubu korunur.
    for (final key in legacyStairsUids.keys) {
      expect(before[key]!.nfcId, legacyStairsUids[key], reason: key);
      expect(
        (after[key]!.id, after[key]!.nfcId, after[key]!.transitionGroup),
        (before[key]!.id, null, before[key]!.transitionGroup),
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
      closeTo(35.5, 1e-9),
    );

    final again = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(pilotSeedSource(), testUids)),
    );
    expect(again.unchanged, isTrue);
  });

  test('telefondaki çizim öncesi pilot (sahadaki sürüm) yeni çizimlere '
      'güncellenir: P110 ↔ kavşak ve eski 1. kat ara noktaları silinir, yeni '
      'ara noktalar eklenir, UID, node_id ve geçiş grupları korunur; pm clear '
      'gerekmez', () async {
    final phone = await openAppDatabase(tempDatabasePath());
    // Sahadaki sürümde merdivenler kartlıydı: eski merdiven UID'leri de
    // yazılır.
    await seedLegacyPhone(
      phone,
      'test/fixtures/pilot_a_blok_cizim_oncesi.json',
    );
    final before = await pilotNodesByKey(phone);
    expect(before, hasLength(29));
    expect(before['Z_SOL_GIRIS'], isNull);

    // Sahadaki gibi: Z_SOL_GIRIS'in kartı henüz bağlanmadı.
    final report = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(pilotSeedSource(), legacyTestUids)),
    );

    // Noktalar: 29'dan 13'ü aynı, eski 5 1. kat ara noktası silindi, 34 yeni
    // (zemin 10, 1. kat 24). 11 güncellendi: P104/P114 adları, iki sağ
    // merdiven (ad, kart kaldırıldı, talimat), ara nokta olan 4 sarı oda
    // artık oda (ad, kapı no, tür, yön) ve 3 ara noktanın adı. Bağlantılar:
    // zemindeki 38 eski kenardan 36'sı aynı, P110 ↔ kavşak (2) silindi, 26
    // yeni (sol merdiven dahil); 1. kattaki 16 eski kenarın hepsi silindi, 56
    // yeni. (Merdiven kartsız olmadan önce: 33 eklendi, 0 güncellendi, 24
    // aynı; 80 eklendi.)
    expect(
      report.summary,
      'Noktalar: 34 eklendi, 11 güncellendi, 13 aynı, 5 silindi. '
      'Bağlantılar: 82 eklendi, 0 güncellendi, 36 aynı, 18 silindi.',
    );
    expect(
      report.lines,
      // Aynı iki kenar; satırlar noktaların yeni adlarıyla yazılır (P110
      // artık oda, kavşak "Sol girişin 4,1 metre ilerisi" oldu).
      containsAll([
        'Bağlantı silindi: P110 Dr. Öğr. Üyesi S.M. Rasheed Jahangir odası → '
            'Sol girişin 4,1 metre ilerisi, 3.0 m (dosyada yok).',
        'Bağlantı silindi: Sol girişin 4,1 metre ilerisi → P110 Dr. Öğr. '
            'Üyesi S.M. Rasheed Jahangir odası, 3.0 m (dosyada yok).',
      ]),
    );
    // Sarı odalar artık kart bekleyen konum (eskiden yalnızca Z_SOL_GIRIS).
    expect(report.untaggedNodes, [
      'Z_SOL_GIRIS',
      'Z_P101',
      'Z_P110',
      'Z_P111',
      'Z_P118',
      'Z_P122',
    ]);

    final after = await pilotNodesByKey(phone);
    expect(after.keys.toSet(), nodes.keys.toSet());
    expect(before.keys.toSet().difference(after.keys.toSet()), {
      'K1_MERDIVEN_ONU',
      'K1_P204_KORIDOR_UCU',
      'K1_P214_KORIDOR_UCU',
      'K1_P204_HIZASI',
      'K1_P214_HIZASI',
    });
    expect(
      after.keys
          .toSet()
          .difference(before.keys.toSet())
          .where((k) => after[k]!.floor == 0)
          .toSet(),
      {
        'Z_SOL_GIRIS',
        // Yeni dosyada eklenen sol giriş merdiveni.
        'Z_SOL_GIRIS_MERDIVEN',
        'Z_P110_KOSESI',
        'Z_P115',
        'Z_P116',
        'Z_P117',
        'Z_P118',
        'Z_P119',
        'Z_P120',
        'Z_P121',
      },
    );
    for (final key in before.keys.where(after.containsKey)) {
      // Merdivenlerin eski UID'si silinir (kartsız tasarım); diğerleri aynı.
      final uid = legacyStairsUids.containsKey(key) ? null : before[key]!.nfcId;
      expect(
        (after[key]!.id, after[key]!.nfcId, after[key]!.transitionGroup),
        (before[key]!.id, uid, before[key]!.transitionGroup),
        reason: key,
      );
    }
    for (final key in legacyStairsUids.keys) {
      expect(before[key]!.nfcId, legacyStairsUids[key], reason: key);
    }
    expect(after['Z_SOL_GIRIS']!.nfcId, isNull);
    expect(
      await phone.query(DBConstants.connectionTable),
      hasLength(edges.length),
    );

    final phonePlanner = RoutePlanner(
      nodeIds: after.values.map((n) => n.id!),
      connections: await NodeRepository(phone).findAllConnections(),
    );
    double meters(String a, String b) => phonePlanner
        .findRoute(after[a]!.id!, after[b]!.id!)!
        .totalDistanceMeters;
    expect(meters('P104', 'P114'), closeTo(21.0, 1e-9));
    expect(meters('P204', 'P214'), closeTo(38.4, 1e-9));

    final again = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(pilotSeedSource(), legacyTestUids)),
    );
    expect(again.unchanged, isTrue);
  });

  // Sahadaki telefonlarda bugün v7 derlemesinin iki katlı dosyası yüklü
  // (merdivenler kartlı, sarı noktalar ara nokta, sol merdiven yalnızca 1.
  // katta kavşak). Bu sürüme geçiş pm clear gerektirmez.
  test('telefondaki iki katlı önceki sürüm (v7) güncellenir: merdiven '
      'kartları kalkar, sarı noktalar oda olur, sol merdiven eklenir; '
      'node_id ve kart bağları korunur', () async {
    final phone = await openAppDatabase(tempDatabasePath());
    await seedLegacyPhone(phone, 'test/fixtures/pilot_a_blok_iki_kat.json');
    final before = await pilotNodesByKey(phone);
    expect(before, hasLength(57));
    expect(before['K1_SOL_GIRIS_MERDIVEN']!.kind, NodeKind.waypoint);

    final report = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(pilotSeedSource(), fieldTestUids)),
    );

    // 14 güncelleme: P104, P114 (ad); beş sarı nokta (ara noktadan oda);
    // dört merdiven (iki sağ: ad, kart kaldırıldı, talimat; 1. kat sol:
    // ara noktadan merdiven); dört ara noktanın adı. Eklenen tek nokta zemin
    // kat sol giriş merdiveni ve onun iki yönlü bağlantısı.
    expect(
      report.summary,
      'Noktalar: 1 eklendi, 14 güncellendi, 43 aynı. '
      'Bağlantılar: 2 eklendi, 0 güncellendi, 116 aynı.',
    );
    expect(
      report.tagSummary,
      'Etiketi bağlı: 7/13. Bekleyen: Z_SOL_GIRIS, '
      'Z_P101, Z_P110, Z_P111, Z_P118, Z_P122.',
    );

    final after = await pilotNodesByKey(phone);
    expect(after.keys.toSet(), nodes.keys.toSet());
    for (final key in before.keys) {
      final uid = legacyStairsUids.containsKey(key) ? null : before[key]!.nfcId;
      expect(
        (after[key]!.id, after[key]!.nfcId),
        (before[key]!.id, uid),
        reason: key,
      );
    }
    expect(after['K1_SOL_GIRIS_MERDIVEN']!.kind, NodeKind.stairs);
    expect(after['Z_P118']!.kind, NodeKind.room);
    expect(
      await phone.query(DBConstants.connectionTable),
      hasLength(edges.length),
    );

    final again = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(pilotSeedSource(), fieldTestUids)),
    );
    expect(again.unchanged, isTrue);
  });
}
