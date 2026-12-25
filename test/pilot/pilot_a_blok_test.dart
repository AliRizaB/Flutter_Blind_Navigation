import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/guidance.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';

import '../../tool/src/pilot_bindings.dart';
import '../support/pilot_fixture.dart';

// Yeni harita (25 Aralık): zemin_kat_updated.drawio ve kat_1_harita.drawio.
// Çizim "sağ/sol" yerine "batı/doğu" diyor; anahtarlar yeniden adlandırıldı
// (Z_SAG_GIRIS → Z_BATI_GIRIS, Z_SOL_GIRIS → Z_DOGU_GIRIS, ...). Zemin katın
// 21 odası ve 1. katın 5 odası kartlı; merdivenler ve asansörler kartsız.
// Önceki haritanın güncelleme testleri test/pilot/pilot_migration_test.dart
// içinde, o sürümün dosyasıyla (test/fixtures/pilot_a_blok_v12.json).

/// Toplamlar (metre): görev belgesindeki Python Dijkstra sonuçlarıyla aynı.
const _totals = [
  // Batı giriş → P101 köşesi → üst koridor (4,5 + 2,5 + 3,25 + 3,6 + 3,7 +
  // 3,2).
  ('Z_BATI_GIRIS', 'P104', 20.75),
  // Z_P105, P106, P107, P108 ve P108–P114 geçidi üzerinden.
  ('P104', 'P114', 20.4),
  ('P106', 'P116', 6.5),
  ('P104', 'P117', 9.95),
  ('Z_BATI_GIRIS', 'P114', 35.5),
  ('Z_BATI_GIRIS', 'P122', 7.5),
  ('Z_DOGU_GIRIS', 'P110', 11.1),
  ('Z_DOGU_GIRIS', 'P114', 17.9),
  ('Z_BATI_GIRIS', 'Z_BATI_MERDIVEN', 7.0),
  ('Z_DOGU_GIRIS', 'Z_DOGU_MERDIVEN', 4.6),
  // Asansörler: girişin 2 m ilerisinden 7 m (test ekibi; doğu yansıma).
  ('Z_BATI_GIRIS', 'Z_BATI_ASANSOR', 9.0),
  ('Z_DOGU_GIRIS', 'Z_DOGU_ASANSOR', 9.0),
  ('P202', 'P222', 12.0),
  ('P202', 'P213', 42.0),
  ('P222', 'K1_BATI_ASANSOR', 6.5),
  ('P222', 'K1_BATI_MERDIVEN', 3.5),
  ('P220', 'K1_BATI_MERDIVEN', 9.5),
  ('P213', 'K1_DOGU_MERDIVEN', 9.5),
  ('P213', 'K1_DOGU_ASANSOR', 13.0),
  ('P202', 'K1_DOGU_MERDIVEN', 32.5),
  ('K1_BATI_MERDIVEN', 'K1_DOGU_MERDIVEN', 41.0),
];

/// Üst (P101–P110) ve alt (P111–P122) koridor arasındaki sekiz geçit, hepsi
/// 6,5 m.
const _crossings = {
  ('P104', 'P118'),
  ('P103', 'P119'),
  ('P102', 'P120'),
  ('P106', 'P116'),
  ('P107', 'P115'),
  ('P108', 'P114'),
  ('P109', 'P113'),
  ('Z_P105', 'P117'),
};

void main() {
  late Database db;
  late Map<String, NavigationNode> nodes;
  late Map<int, NavigationNode> byId;
  late RoutePlanner planner;
  late List<NodeConnections> edges;

  setUp(() async {
    // Sahadaki bugünkü kart durumu: kart alabilen 28 noktanın hepsi bağlı.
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

  test('64 nokta: 36 konum (28 kartlı, 8 kartsız merdiven/asansör), 28 '
      'etiketsiz ara nokta', () {
    expect(nodes, hasLength(64));
    expect(nodes.values.where((n) => n.floor == 0), hasLength(34));
    expect(nodes.values.where((n) => n.floor == 1), hasLength(30));
    final places = nodes.values.where((n) => !n.isWaypoint).toList();
    expect(places, hasLength(36));
    expect(nodes.values.where((n) => n.isWaypoint), hasLength(28));
    expect(
      nodes.values.where((n) => n.isWaypoint).map((n) => n.nfcId),
      everyElement(isNull),
    );
    // Kartlı 28 nokta: iki giriş, zemin katın 21 odası, 1. katın 5 odası.
    expect({
      for (final n in places)
        if (n.nfcId != null) n.key,
    }, fieldTestUids.keys.toSet());
    expect(
      nodes.values.where((n) => n.kind == NodeKind.room && n.floor == 0),
      hasLength(21),
    );
    expect(
      [
        for (final n in places)
          if (n.floor == 1 && n.kind == NodeKind.room) n.key,
      ],
      ['P202', 'P209', 'P213', 'P220', 'P222'],
    );
    // Merdivenler ve asansörler kartsız (tasarım).
    expect(
      [
        for (final n in places)
          if (n.isCardless) (n.key, n.nfcId),
      ],
      [
        ('Z_BATI_ASANSOR', null),
        ('Z_DOGU_ASANSOR', null),
        ('Z_BATI_MERDIVEN', null),
        ('Z_DOGU_MERDIVEN', null),
        ('K1_BATI_ASANSOR', null),
        ('K1_DOGU_ASANSOR', null),
        ('K1_BATI_MERDIVEN', null),
        ('K1_DOGU_MERDIVEN', null),
      ],
    );
    expect(places.every((n) => n.facingHeading != null), isTrue);
    expect(nodes['Z_BATI_GIRIS']!.facingHeading, 270);
    expect(nodes['Z_DOGU_GIRIS']!.facingHeading, 90);
    // Üst sıra odaları kuzeye, alt sıra güneye bakar (kapıya sırt).
    expect(nodes['P101']!.facingHeading, 180);
    expect(nodes['P122']!.facingHeading, 0);
    // P105 elektrik odası: kartsız ara nokta, hedef olamaz.
    expect(nodes['Z_P105']!.kind, NodeKind.waypoint);
    expect(nodes['P105'], isNull);
    // Eski 1. kat odaları artık yalnızca ara nokta.
    expect(nodes['K1_P204']!.kind, NodeKind.waypoint);
    expect(nodes['K1_P214']!.kind, NodeKind.waypoint);
    expect(nodes['P104']!.planCode, 'MA-Z-4');
    expect(nodes['P114']!.planCode, 'MA-Z-14');
    expect(
      nodes['P122']!.name,
      "P122 Mustafa Koç ve Bahadır Aktaş'ın odası",
    );
    expect(nodes['P202']!.name, 'P202');
    // Merdiven talimatı: zeminde çıkış, 1. katta iniş.
    for (final key in ['Z_BATI_MERDIVEN', 'Z_DOGU_MERDIVEN']) {
      expect(nodes[key]!.stairsGuidance, contains('Çıktıktan sonra sağa'));
    }
    for (final key in ['K1_BATI_MERDIVEN', 'K1_DOGU_MERDIVEN']) {
      expect(nodes[key]!.stairsGuidance, contains('İndikten sonra sola'));
    }
    for (final key in ['Z_BATI_ASANSOR', 'K1_DOGU_ASANSOR']) {
      expect(nodes[key]!.stairsGuidance, isNull);
    }
  });

  test('her kat geçişi grubunda katta bir nokta', () {
    final groups = <String, Map<int?, List<String>>>{};
    for (final n in nodes.values.where((n) => n.transitionGroup != null)) {
      ((groups[n.transitionGroup!] ??= {})[n.floor] ??= []).add(n.key!);
    }
    expect(groups, {
      'BATI_ASANSOR': {
        0: ['Z_BATI_ASANSOR'],
        1: ['K1_BATI_ASANSOR'],
      },
      'DOGU_ASANSOR': {
        0: ['Z_DOGU_ASANSOR'],
        1: ['K1_DOGU_ASANSOR'],
      },
      'BATI_MERDIVEN': {
        0: ['Z_BATI_MERDIVEN'],
        1: ['K1_BATI_MERDIVEN'],
      },
      'DOGU_MERDIVEN': {
        0: ['Z_DOGU_MERDIVEN'],
        1: ['K1_DOGU_MERDIVEN'],
      },
    });
  });

  test('katlar arasında grafik kenarı yok; 72 bağlantı satırı = 144 yönlü '
      'kenar, hepsi plan yönlü', () {
    final floorOf = {for (final n in nodes.values) n.id: n.floor};
    expect(
      edges.where(
        (e) => floorOf[e.startNodeId] != floorOf[e.destinationNodeId],
      ),
      isEmpty,
    );
    expect(edges, hasLength(144));
    expect(edges.every((e) => e.heading != null), isTrue);
    expect(planner.findRoute(nodes['P104']!.id!, nodes['P202']!.id!), isNull);
  });

  for (final (from, to, meters) in _totals) {
    test('$from ↔ $to: $meters m', () {
      expect(route(from, to).totalDistanceMeters, closeTo(meters, 1e-9));
      expect(route(to, from).totalDistanceMeters, closeTo(meters, 1e-9));
    });
  }

  test('koridorlar arasında sekiz geçit, hepsi 6,5 m', () {
    bool corridorPoint(NavigationNode n) =>
        n.floor == 0 && (n.kind == NodeKind.room || n.key == 'Z_P105');
    bool top(NavigationNode n) =>
        n.key == 'Z_P105' || int.parse(n.key!.substring(1)) <= 110;

    final crossing = {
      for (final e in edges)
        if (corridorPoint(byId[e.startNodeId]!) &&
            corridorPoint(byId[e.destinationNodeId]!) &&
            top(byId[e.startNodeId]!) &&
            !top(byId[e.destinationNodeId]!))
          (byId[e.startNodeId]!.key, byId[e.destinationNodeId]!.key),
    };
    expect(crossing, _crossings);
    for (final (a, b) in _crossings) {
      expect(route(a, b).totalDistanceMeters, 6.5, reason: '$a–$b');
    }
  });

  test('asansör yolu noktaları yalnızca giriş ile asansör arasında', () {
    for (final (way, entrance, elevator) in [
      ('Z_BATI_ASANSOR_YOLU', 'Z_BATI_GIRIS', 'Z_BATI_ASANSOR'),
      ('Z_DOGU_ASANSOR_YOLU', 'Z_DOGU_GIRIS', 'Z_DOGU_ASANSOR'),
    ]) {
      final id = nodes[way]!.id;
      expect(
        {
          for (final e in edges)
            if (e.startNodeId == id) byId[e.destinationNodeId]!.key,
        },
        {entrance, elevator},
        reason: way,
      );
      expect(nodes[way]!.isWaypoint, isTrue);
    }
    expect(passed(route('Z_BATI_GIRIS', 'Z_BATI_ASANSOR')), [
      'Z_BATI_ASANSOR_YOLU',
      'Z_BATI_ASANSOR',
    ]);
  });

  test('yollar: P104 → P114 Z_P105 ve P108 geçidinden; batı giriş → P114 '
      "P122'den alt koridora", () {
    expect(passed(route('Z_BATI_GIRIS', 'P104')), [
      'Z_BATI_GIRIS_ILERISI',
      'Z_P101_KOSESI',
      'P101',
      'P102',
      'P103',
      'P104',
    ]);
    expect(passed(route('P104', 'P114')), [
      'Z_P105',
      'P106',
      'P107',
      'P108',
      'P114',
    ]);
    expect(passed(route('Z_BATI_GIRIS', 'P114')), [
      'Z_BATI_GIRIS_ILERISI',
      'P122',
      'P121',
      'P120',
      'P119',
      'P118',
      'P117',
      'P116',
      'P115',
      'P114',
    ]);
    // 1. kat: üst koridordan doğu merdiveni üzerinden alt koridora.
    expect(passed(route('P202', 'P213')), [
      'K1_P203',
      'K1_P204',
      'K1_P205',
      'K1_P206',
      'K1_P207',
      'K1_P208',
      'P209',
      'K1_P210',
      'K1_P210_KOSESI',
      'K1_DOGU_MERDIVEN',
      'K1_P211_KOSESI',
      'K1_P212',
      'P213',
    ]);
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

  group('rota metni', () {
    // Yeni haritada her kapı kartlı. Önceden kartı bağlı bir oda düz
    // yürüyüşü bölüyordu (koridor kapı kapı adımlara ayrılırdı); artık aynı
    // yöndeki yürüyüş, geçilen kartlı kapılarda bölünmez.
    test('batı giriş → P104: kartlı P101–P103 kapıları düz yürüyüşü '
        'bölmez', () {
      expect(guided('Z_BATI_GIRIS', 'P104'), [
        'P104 için rota hazır. Toplam 20,8 metre.',
        '1. Giriş kapısına sırtınızı verin. 4,5 metre düz ilerleyin.',
        '2. Sağa dönün ve 2,5 metre ilerleyin.',
        '3. Sola dönün ve 13,8 metre ilerleyin. Varış noktası: P104 '
            '(Oğuzhan Arı ve Burak Arslan). Kapıdaki etiketi okutun.',
      ]);
      expect([
        for (final n in ['P101', 'P102', 'P103']) nodes[n]!.nfcId,
      ], everyElement(isNotNull));
    });

    test('P104 ↔ P114: elektrik odasından geçip P108 geçidinden', () {
      expect(guided('P104', 'P114'), [
        'P114 için rota hazır. Toplam 20,4 metre.',
        '1. Kapıya sırtınızı verin. Sağa dönün ve 13,9 metre ilerleyin. '
            'Sonraki nokta: P108 (Burçin Çetin Karabat ve Sevgi Dönmez '
            'Maç).',
        '2. Sola dönün ve 6,5 metre ilerleyin. Varış noktası: P114 '
            '(Alpaslan Kibar ve Faruk Dursun). Kapıdaki etiketi okutun.',
      ]);
      // Geri yönde eşit uzunlukta başka bir yol (P116–P106 geçidi).
      expect(guided('P114', 'P104'), [
        'P104 için rota hazır. Toplam 20,4 metre.',
        '1. Kapıya sırtınızı verin. Sağa dönün ve 7 metre ilerleyin. '
            'Sonraki nokta: P116 (Yasin Kerem Gümüş ve Ömer Faruk Seymen).',
        '2. Sola dönün ve 6,5 metre ilerleyin. Sonraki nokta: P106 '
            '(Emrah Aydemir).',
        '3. Sağa dönün ve 6,9 metre ilerleyin. Varış noktası: P104 '
            '(Oğuzhan Arı ve Burak Arslan). Kapıdaki etiketi okutun.',
      ]);
    });

    test('batı giriş → P114: alt koridor tek adım', () {
      expect(guided('Z_BATI_GIRIS', 'P114'), [
        'P114 için rota hazır. Toplam 35,5 metre.',
        '1. Giriş kapısına sırtınızı verin. 4,5 metre düz ilerleyin.',
        '2. Sola dönün ve 3 metre ilerleyin. Sonraki nokta: P122 (Mustafa '
            'Koç ve Bahadır Aktaş).',
        '3. Sağa dönün ve 28 metre ilerleyin. Varış noktası: P114 '
            '(Alpaslan Kibar ve Faruk Dursun). Kapıdaki etiketi okutun.',
      ]);
    });

    test('doğu giriş (facing 90) başlangıçlı rotalar', () {
      expect(guided('Z_DOGU_GIRIS', 'P104'), [
        'P104 için rota hazır. Toplam 32,2 metre.',
        '1. Giriş kapısına sırtınızı verin. 4,1 metre düz ilerleyin.',
        '2. Sola dönün ve 2,5 metre ilerleyin.',
        '3. Sağa dönün ve 25,6 metre ilerleyin. Varış noktası: P104 '
            '(Oğuzhan Arı ve Burak Arslan). Kapıdaki etiketi okutun.',
      ]);
      expect(guided('Z_DOGU_GIRIS', 'P114'), [
        'P114 için rota hazır. Toplam 17,9 metre.',
        '1. Giriş kapısına sırtınızı verin. 4,1 metre düz ilerleyin.',
        '2. Sağa dönün ve 3 metre ilerleyin. Sonraki nokta: P111 (Emre '
            'Erol ve Emrullah Tan).',
        '3. Sola dönün ve 10,8 metre ilerleyin. Varış noktası: P114 '
            '(Alpaslan Kibar ve Faruk Dursun). Kapıdaki etiketi okutun.',
      ]);
    });

    test('1. kat: kartsız doğu merdiveninden düz geçiş tek adım', () {
      expect(guided('P202', 'P213'), [
        'P213 için rota hazır. Toplam 42 metre.',
        '1. Kapıya sırtınızı verin. Sağa dönün ve 30,5 metre ilerleyin.',
        '2. Sola dönün ve 5,5 metre ilerleyin.',
        '3. Sola dönün ve 6 metre ilerleyin. Varış noktası: P213. '
            'Kapıdaki etiketi okutun.',
      ]);
    });

    test('merdivende talimat okunur, asansörde kart istenmez', () {
      expect(guided('P202', 'K1_BATI_MERDIVEN'), [
        'K1_BATI_MERDIVEN için rota hazır. Toplam 8,5 metre.',
        '1. Kapıya sırtınızı verin. Sola dönün ve 6,3 metre ilerleyin.',
        '2. Sağa dönün ve 2,3 metre ilerleyin. Varış noktası: Kat 1 batı '
            'merdiveni. Şu an merdivenin önündesiniz. Önünüzde 10 basamak '
            'var. İndikten sonra sola dönüp 1 adım ilerleyin, tekrar sola '
            'dönüp 10 basamak daha inin.',
      ]);
      expect(guided('Z_BATI_GIRIS', 'Z_BATI_ASANSOR'), [
        'Z_BATI_ASANSOR için rota hazır. Toplam 9 metre.',
        '1. Giriş kapısına sırtınızı verin. 2 metre düz ilerleyin.',
        '2. Sola dönün ve 7 metre ilerleyin. Varış noktası: Zemin kat batı '
            'asansör. Burada kart yok; asansörün önüne geldiniz.',
      ]);
    });
  });

  test('kat değişimi: dört geçiş de kartsız ama sunulur; her türün en '
      'yakını seçilir', () {
    final all = nodes.values.toList();
    TransitionOptions from(String key, int floor) => findTransitionOptions(
      start: nodes[key]!,
      toFloor: floor,
      nodes: all,
      planner: planner,
    );
    final up = from('Z_BATI_GIRIS', 1);
    expect(up.unboundHere, isEmpty);
    expect(
      up.available.map(
        (o) => (o.here.key, o.there.key, o.route.totalDistanceMeters),
      ),
      [
        ('Z_BATI_MERDIVEN', 'K1_BATI_MERDIVEN', 7.0),
        ('Z_BATI_ASANSOR', 'K1_BATI_ASANSOR', 9.0),
        ('Z_DOGU_MERDIVEN', 'K1_DOGU_MERDIVEN', 49.35),
        ('Z_DOGU_ASANSOR', 'K1_DOGU_ASANSOR', 61.95),
      ],
    );
    expect(nearestPerKind(up.available).map((o) => o.here.key), [
      'Z_BATI_MERDIVEN',
      'Z_BATI_ASANSOR',
    ]);
    // Doğu girişten ve P213'ten (1. kat) doğudakiler en yakın.
    expect(
      nearestPerKind(from('Z_DOGU_GIRIS', 1).available).map((o) => o.here.key),
      ['Z_DOGU_MERDIVEN', 'Z_DOGU_ASANSOR'],
    );
    expect(
      nearestPerKind(from('P213', 0).available).map((o) => o.here.key),
      ['K1_DOGU_MERDIVEN', 'K1_DOGU_ASANSOR'],
    );

    // Aynı türden iki seçenek: taraf adla ayırt edilir.
    expect(
      [for (final o in up.available) o.choiceLabel(up.available)],
      ['Batı merdiven', 'Batı asansör', 'Doğu merdiven', 'Doğu asansör'],
    );
    expect(
      matchTransitionChoice('merdivenden çıkacağım', up.available)!.group,
      'BATI_MERDIVEN',
    );
    expect(
      matchTransitionChoice('doğu merdiven', up.available)!.group,
      'DOGU_MERDIVEN',
    );
    expect(
      matchTransitionChoice('doğudaki asansörle', up.available)!.group,
      'DOGU_ASANSOR',
    );
    expect(
      matchTransitionChoice('west stairs', up.available)!.group,
      'BATI_MERDIVEN',
    );
    expect(matchTransitionChoice('P202', up.available), isNull);
  });

  group('kartsız merdiven ve asansör', () {
    test('seed dosyasında asansöre UID yazılamaz', () {
      expect(
        () => mergeBindings(pilotSeedSource(), {
          ...testUids,
          'Z_BATI_ASANSOR': '04:00:00:00:00:B0:01',
        }),
        throwsA(
          isA<BindingException>().having(
            (e) => e.message,
            'message',
            contains('"Z_BATI_ASANSOR" bir asansör'),
          ),
        ),
      );
      expect(
        () => FieldSeed.fromJson('''
{"nodes": [
  {"key": "A", "name": "Asansör", "kind": "elevator", "floor": 0,
   "nfc_uid": "04:00:00:00:00:B0:02"}
], "connections": []}'''),
        throwsA(
          isA<FieldSeedException>().having(
            (e) => e.errors.join(),
            'errors',
            contains('asansörlere NFC kartı konmaz'),
          ),
        ),
      );
    });

    test("kartsız noktalar başlangıç olamaz: hiçbirinin UID'si yok", () {
      expect(
        [
          for (final n in nodes.values)
            if (n.isCardless) n.nfcId,
        ],
        everyElement(isNull),
      );
    });
  });
}
