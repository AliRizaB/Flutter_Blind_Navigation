import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_page.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

import '../support/fakes.dart';
import '../support/pilot_fixture.dart';
import '../support/route_fixture.dart';

// "Listeden hedef seç" (eski adı "Manuel Konum Seç"): mikrofonsuz hedef seçimi. Etiket okumaları
// simüle edilir.

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> log;
  late FakeDatabase db;
  late FakeStt stt;
  late FakeTts tts;
  late FakeNfc nfc;
  late HomeController controller;

  void register(Map<String, List<Map<String, Object?>>> tables) {
    log = [];
    db = FakeDatabase(tables);
    stt = FakeStt(log);
    tts = FakeTts(log);
    nfc = FakeNfc();
    Get.put<DatabaseService>(FakeDatabaseService(db));
    Get.put<TtsService>(tts);
    Get.put<SttService>(stt);
    Get.put<NfcService>(nfc);
    controller = Get.put(HomeController())..screenReaderOn = () => false;
  }

  tearDown(Get.reset);

  /// Ana ekrandaki kartı açar. Ekranın boş yerine çift dokunma algılayıcısı
  /// olduğu için tek dokunuş çift dokunma süresi kadar sonra işlenir.
  Future<void> openPicker(WidgetTester tester) async {
    await tester.tap(find.text('Listeden hedef seç'));
    await tester.pump(kDoubleTapTimeout + const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
  }

  Future<void> scan(String uid) async {
    nfc.reportTag(uid);
    await settle();
  }

  group('selectablePlaces', () {
    test('etiketsiz ara noktalar listelenmez; kat, sonra ad (sayılar sayı '
        'olarak) sırasıyla', () async {
      register(await pilotTables());

      final places = await controller.selectablePlaces();

      // Yeni harita (batı/doğu): 36 yer (önceden 17). Adlar çizimden:
      // odalar sahipleriyle; merdivenler ve asansörler de seçilebilir.
      expect(places.map((p) => p.name), [
        'Batı giriş',
        'Doğu giriş',
        "P101 Muhammed Farukh Moin ve Metin Dinçer'in odası",
        "P102 Gökhan Güven ve Yunus Emre Turan'ın odası",
        "P103 Mehmet Oğuzhan Kalem ve Ediz Tutsal'ın odası",
        'P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan odası',
        "P106 Emrah Aydemir'in odası",
        "P107 Büşra Alma Çallı ve Nurcan Kostak'ın odası",
        "P108 Burçin Çetin Karabat ve Sevgi Dönmez Maç'ın odası",
        "P109 Şule Aydın Turan ve Semih Okutan'ın odası",
        "P110 Rasheed Jahangir'in odası",
        "P111 Emre Erol ve Emrullah Tan'ın odası",
        "P112 Samet Güner'in odası",
        "P113 Filiz Konuk ve Çağla Ediz'in odası",
        "P114 Alpaslan Kibar ve Faruk Dursun'un odası",
        "P115 Kazım Mert'in odası",
        "P116 Yasin Kerem Gümüş ve Ömer Faruk Seymen'in odası",
        "P117 Emre Yıldırım ve Hüseyin Burgazoğlu'nun odası",
        "P118 Gökçen Turan ve Ahmet Karakiraz'ın odası",
        "P119 Hümeyra Koç ve Sena Parlak'ın odası",
        "P120 Abdüsammed Koç ve Ümmügülsüm Zor'un odası",
        "P121 Büşra Garip ve Ayşegül Karataş'ın odası",
        "P122 Mustafa Koç ve Bahadır Aktaş'ın odası",
        'Zemin kat batı asansör',
        'Zemin kat batı merdiveni',
        'Zemin kat doğu asansör',
        'Zemin kat doğu merdiveni',
        'Kat 1 batı asansör',
        'Kat 1 batı merdiveni',
        'Kat 1 doğu asansör',
        'Kat 1 doğu merdiveni',
        'P202',
        'P209',
        'P213',
        'P220',
        'P222',
      ]);
      expect(places.every((p) => !p.isWaypoint), isTrue);
    });

    test('her çağrıda veritabanından okunur: yeni eklenen nokta listeye '
        'girer', () async {
      register(routeFixtureTables());
      final before = await controller.selectablePlaces();
      expect(before.map((p) => p.name), isNot(contains('Laboratuvar')));

      db.tables[DBConstants.nodeTable]!.add({
        DBConstants.nodeId: 50,
        DBConstants.nodeName: 'Laboratuvar',
        DBConstants.nodeNfcId: '04:00:00:00:00:00:50',
      });

      final after = await controller.selectablePlaces();
      expect(after.map((p) => p.name), contains('Laboratuvar'));
      expect(after, hasLength(before.length + 1));
    });
  });

  group('selectDestination', () {
    setUp(() => register(routeFixtureTables()));

    test('listeden seçilen hedefe onay sorulmadan rota verilir', () async {
      await scan(girisUid);
      tts.spoken.clear();
      final kutuphane = (await controller.selectablePlaces()).firstWhere(
        (p) => p.name == 'Kütüphane',
      );

      await controller.selectDestination(kutuphane);
      await settle();

      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.destination.value?.id, kutuphaneId);
      expect(tts.spoken, hasLength(1));
      expect(tts.spoken.single, startsWith('Kütüphane için rota hazır.'));
      expect(tts.spoken.single, isNot(contains('gitmek istiyorsunuz')));
    });

    test(
      'dinleme sürüyorsa durdurulur; bekleyen sesli onay iptal olur',
      () async {
        await scan(girisUid);
        stt.say('Kantin');
        await settle();
        expect(controller.routeStatus.value, RouteStatus.confirming);
        await stt.toggleListening(); // onay için açılan mikrofon
        log.clear();

        final kutuphane = (await controller.selectablePlaces()).firstWhere(
          (p) => p.name == 'Kütüphane',
        );
        await controller.selectDestination(kutuphane);
        await settle();
        expect(log.first, 'stt.stop');
        expect(controller.destination.value?.id, kutuphaneId);

        // Sonradan gelen "evet" eski soruyu (Kantin) onaylamaz.
        stt.say('evet');
        await settle();
        expect(controller.destination.value?.id, isNot(kantinId));
        expect(tts.spoken.join(' '), isNot(contains('Kantin için rota')));
      },
    );

    test('konum doğrulanmadıysa önce kart istenir', () async {
      final places = await controller.selectablePlaces();
      await controller.selectDestination(places.first);
      await settle();
      expect(controller.routeStatus.value, RouteStatus.needsLocation);
      expect(tts.spoken.last, l10n.needsLocation);
    });

    test('bulunulan yer seçilirse "zaten hedeftesiniz" denir', () async {
      await scan(girisUid);
      final giris = (await controller.selectablePlaces()).firstWhere(
        (p) => p.id == girisId,
      );
      await controller.selectDestination(giris);
      await settle();
      expect(controller.routeStatus.value, RouteStatus.alreadyThere);
    });
  });

  testWidgets('ana ekrandan liste açılır; seçilen yere rota başlar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 3.0;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    register(routeFixtureTables());
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const HomePage()),
    );
    nfc.reportTag(girisUid);
    await tester.pumpAndSettle();

    await openPicker(tester);

    expect(find.text('Gidilecek yeri seçin'), findsOneWidget);
    for (final name in ['Giriş', 'Koridor A', 'Kütüphane', 'Kantin']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.text('Tuvalet'), findsNWidgets(2));
    expect(find.text('Buradasınız'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    // TalkBack kapalı: liste açılınca nasıl seçileceği söylenir.
    expect(tts.spoken, contains(l10n.pickerIntro(6)));

    // İlk dokunuş adı okur, seçmez; ikinci dokunuş seçer.
    await tester.tap(find.text('Kütüphane'));
    await tester.pumpAndSettle();
    expect(find.text('Gidilecek yeri seçin'), findsOneWidget);
    expect(tts.spoken.last, startsWith('Kütüphane'));
    expect(tts.spoken.last, endsWith('Seçmek için yeniden dokunun.'));
    expect(find.text('Seçmek için yeniden dokunun'), findsOneWidget);

    await tester.tap(find.text('Kütüphane'));
    await tester.pumpAndSettle();

    expect(find.text('Gidilecek yeri seçin'), findsNothing);
    expect(controller.routeStatus.value, RouteStatus.found);
    expect(controller.destination.value?.name, 'Kütüphane');
    semantics.dispose();
  });

  testWidgets('kayıtlı yer yoksa söylenir; geri düğmesi hedef seçmez', (
    tester,
  ) async {
    register({DBConstants.nodeTable: [], DBConstants.connectionTable: []});
    await tester.pumpWidget(
      MaterialApp(theme: buildAppTheme(), home: const HomePage()),
    );
    await openPicker(tester);
    expect(find.text(l10n.noPlaces), findsOneWidget);

    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    expect(controller.routeStatus.value, RouteStatus.idle);
  });
}
