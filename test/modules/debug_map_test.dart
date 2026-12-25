import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/debug/graph_layout.dart';
import 'package:flutter_blind_navigation/debug/graph_listing.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_controller.dart';
import 'package:flutter_blind_navigation/modules/test_page/graph_map_page.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

import '../support/fakes.dart';
import '../support/pilot_fixture.dart';

/// Geliştirici menüsündeki düğüm haritası ve kartsız rota denemesi.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('layoutFloor', () {
    NavigationNode node(int id) =>
        NavigationNode(id: id, name: 'N$id', floor: 0, kind: NodeKind.room);
    NodeConnections edge(int from, int to, double d, int? heading) =>
        NodeConnections(
          startNodeId: from,
          destinationNodeId: to,
          distance: d,
          direction: TurnDirection.forward,
          heading: heading,
        );

    test('konumlar plan yönü ve mesafeden çıkar; yönsüz/bağlantısız nokta '
        'alta dizilir', () {
      final layout = layoutFloor(
        [node(1), node(2), node(3), node(4)],
        [
          edge(1, 2, 3, 90), // sağa 3 m
          edge(2, 3, 2, 180), // aşağı 2 m
          edge(3, 4, 5, null), // yönsüz (eski veri): kullanılmaz
        ],
      );
      void at(int id, double x, double y) {
        expect(layout[id]!.x, closeTo(x, 1e-9), reason: 'x $id');
        expect(layout[id]!.y, closeTo(y, 1e-9), reason: 'y $id');
      }

      at(1, 0, 0);
      at(2, 3, 0);
      at(3, 3, 2);
      // Alttaki sıra: en alt noktanın 6 m altı.
      at(4, 0, 8);
    });

    test('pilot verisinde her kattaki bütün noktalar yerleşir; ölçüler '
        'çizimle uyuşur', () async {
      final db = await openPilotDatabase(uids: fieldTestUids);
      final nodes = await pilotNodesByKey(db);
      final connections = await NodeRepository(db).findAllConnections();
      for (final floor in [0, 1]) {
        final floorNodes = [
          for (final n in nodes.values)
            if (n.floor == floor) n,
        ];
        final layout = layoutFloor(floorNodes, connections);
        expect(layout.keys.toSet(), {for (final n in floorNodes) n.id});
      }
      final ground = layoutFloor([
        for (final n in nodes.values)
          if (n.floor == 0) n,
      ], connections);
      double dist(String a, String b) {
        final p = ground[nodes[a]!.id]!;
        final q = ground[nodes[b]!.id]!;
        return math.sqrt(math.pow(p.x - q.x, 2) + math.pow(p.y - q.y, 2));
      }

      // Batı giriş → asansör: 2 m ilerisi, sonra dik 7 m.
      expect(dist('Z_BATI_ASANSOR_YOLU', 'Z_BATI_ASANSOR'), closeTo(7, 1e-9));
      expect(dist('Z_BATI_GIRIS', 'Z_BATI_GIRIS_ILERISI'), closeTo(4.5, 1e-9));
      // Asansör yolu noktası çizimde giriş ile girişin ilerisi arasında
      // (2,5 m) kalır, ama grafikte ilerisine bağlı değil (bkz. rapor).
      expect(
        dist('Z_BATI_ASANSOR_YOLU', 'Z_BATI_GIRIS_ILERISI'),
        closeTo(2.5, 1e-9),
      );
    });
  });

  group('kartsız rota denemesi ve harita', () {
    late HomeController home;
    late BasicTestController debug;
    late Map<String, NavigationNode> byKey;

    setUp(() async {
      final log = <String>[];
      // Sahada bütün kartlar bağlı; kart bekleyen rengini göstermek için
      // P101'in bağı çıkarılır.
      Get.put<DatabaseService>(
        FakeDatabaseService(
          FakeDatabase(
            await pilotTables(uids: {...fieldTestUids}..remove('P101')),
          ),
        ),
      );
      Get.put<TtsService>(FakeTts(log));
      Get.put<SttService>(FakeStt(log));
      Get.put<NfcService>(FakeNfc());
      home = Get.put(HomeController())..screenReaderOn = () => false;
      debug = Get.put(BasicTestController());
      await settle();
      await debug.loadGraph();
      byKey = {for (final n in debug.mapNodes) n.key!: n};
    });
    tearDown(Get.reset);

    test('seçilebilen yerler: 36 konum, ara noktalar yok; kart durumu '
        'renkleri', () {
      expect(debug.places, hasLength(36));
      expect(debug.places.where((n) => n.isWaypoint), isEmpty);
      expect(cardStateOf(byKey['P104']!), CardState.ready);
      expect(cardStateOf(byKey['P101']!), CardState.needsCard);
      expect(cardStateOf(byKey['Z_BATI_MERDIVEN']!), CardState.noCard);
      // Asansörler de kartsız (kırmızı).
      expect(cardStateOf(byKey['K1_DOGU_ASANSOR']!), CardState.noCard);
    });

    test('"Neredesiniz?" + "Nereye?": kart okutmadan rota; harita konum, '
        'hedef ve rotayı işaretler', () async {
      debug.simStart.value = byKey['Z_BATI_GIRIS'];
      debug.simTarget.value = byKey['P104'];
      await debug.runSimulation();
      await settle();

      expect(home.currentNode.value!.key, 'Z_BATI_GIRIS');
      expect(home.locationStatus.value, LocationStatus.verified);
      expect(home.routeStatus.value, RouteStatus.found);
      expect(home.routeLines.first, contains('için rota hazır'));
      debug.refreshStepData();
      expect(debug.hereId.value, byKey['Z_BATI_GIRIS']!.id);
      expect(debug.targetId.value, byKey['P104']!.id);
      expect(
        debug.routeIds,
        containsAll([byKey['Z_BATI_GIRIS']!.id, byKey['P104']!.id]),
      );
    });

    test('kat değişen deneme: merdiven seçilir, "tamam" ile 1. kattan '
        'devam edilir', () async {
      await debug.debugLocate(byKey['Z_BATI_GIRIS']!);
      await debug.debugGoTo(byKey['P220']!);
      await settle();
      expect(home.routeStatus.value, RouteStatus.chooseTransition);

      final stairs = home.transitionOptions.firstWhere(
        (o) => o.here.key == 'Z_BATI_MERDIVEN',
      );
      await home.chooseTransition(stairs);
      await settle();
      debug.refreshStepData();
      expect(debug.routeIds, contains(byKey['Z_BATI_MERDIVEN']!.id));

      // v9: merdivenin başında bir "tamam" (merdiven talimatı okunur),
      // merdiveni bitirince bir "tamam" daha.
      await home.handleSpeech('tamam');
      await settle();
      expect(home.currentNode.value!.key, 'Z_BATI_GIRIS');
      await home.handleSpeech('tamam');
      await settle();
      expect(home.currentNode.value!.key, 'K1_BATI_MERDIVEN');
      expect(home.locationStatus.value, LocationStatus.estimated);
      debug.refreshStepData();
      expect(debug.hereId.value, byKey['K1_BATI_MERDIVEN']!.id);
    });

    testWidgets('harita sayfası açılır: katlar, renk açıklaması, rota '
        'paneli', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: GraphMapPage()));
      await tester.pumpAndSettle();

      expect(find.text('Düğüm haritası'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, 'Zemin kat'), findsOneWidget);
      expect(find.widgetWithText(ChoiceChip, '1. kat'), findsOneWidget);
      for (final s in CardState.values) {
        expect(find.text(s.label), findsOneWidget);
      }

      await tester.tap(find.widgetWithText(ChoiceChip, '1. kat'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsLabel(RegExp(r'^Geliştirici haritası: 30 nokta\.')),
        findsOneWidget,
      );
    });
  });
}
