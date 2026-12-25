import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_layout.dart';
import 'package:flutter_blind_navigation/modules/home/home_page.dart';
import 'package:flutter_blind_navigation/repository/settings_repository.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';
import 'package:flutter_blind_navigation/theme/app_theme.dart';

import '../support/fakes.dart';
import '../support/pilot_fixture.dart';

// v9: adım ekranı (büyük Önceki/Sonraki düğmeleri), seçim düğmeleri ve
// denenebilir ana ekran düzenleri. NFC okumaları simüle edilir; pilot
// verisi kullanılır.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeDatabase db;
  late FakeStt stt;
  late FakeTts tts;
  late FakeNfc nfc;
  late HomeController controller;
  var now = DateTime(2026);

  Future<void> register({FakeDatabase? database}) async {
    final log = <String>[];
    db = database ?? FakeDatabase(await pilotTables(uids: fieldTestUids));
    stt = FakeStt(log);
    tts = FakeTts(log);
    nfc = FakeNfc()..clock = () => now;
    Get.put<DatabaseService>(FakeDatabaseService(db));
    Get.put<TtsService>(tts);
    Get.put<SttService>(stt);
    Get.put<NfcService>(nfc);
    controller = Get.put(HomeController())..screenReaderOn = () => false;
    await settle();
    tts.spoken.clear();
  }

  tearDown(Get.reset);

  Future<void> scan(String key) async {
    now = now.add(const Duration(seconds: 3));
    nfc.reportTag(testUids[key]!);
    await settle();
  }

  Future<void> say(String text) async {
    stt.say(text);
    await settle();
  }

  Future<void> goTo(String text) async {
    await say(text);
    expect(controller.routeStatus.value, RouteStatus.confirming);
    await say('evet');
  }

  group('adım ekranı (denetleyici)', () {
    setUp(register);

    test('yolculuğun başında açılır; "Sonraki" ve "Önceki" düğmeleri "tamam" '
        've "önceki" gibidir', () async {
      expect(controller.stepPanelOpen.value, isFalse);
      await scan('Z_BATI_GIRIS');
      await goTo('P104');

      expect(controller.stepPanelOpen.value, isTrue);
      // v12: kısa 2. talimat rota kurulurken 3. ile birleşir: 2 adım.
      expect(controller.stepPanelTitle.value, '1. adım / 2');
      expect(
        controller.stepPanelText.value,
        startsWith('Giriş kapısına sırtınızı verin.'),
      );
      expect(tts.spoken.last, contains(l10n.stepPanelIntro));
      // Düğmeyle ilerlenir: "tamam" istenmez, mikrofon kendiliğinden
      // açılmaz (telefon kendi sesini duymasın).
      expect(tts.spoken.last, isNot(contains(l10n.stepByStepHint)));
      expect(stt.isListening.value, isFalse);

      // "Sonraki adım" sonraki talimatı okur (kısa 2. talimat 3. ile
      // birlikte); mikrofon yine kapalı kalır.
      await controller.nextStep();
      await settle();
      expect(controller.stepPanelTitle.value, '2. adım / 2');
      expect(controller.stepPanelText.value, contains('Sola dönün'));
      // Adım numarası okunmaz.
      expect(tts.spoken.last, startsWith('Sağa dönün'));
      expect(stt.isListening.value, isFalse);

      await controller.previousStep();
      await settle();
      expect(controller.stepPanelTitle.value, '1. adım / 2');
      expect(tts.spoken.last, startsWith('Giriş kapısına'));

      // Hedef kartı: varış; adım ekranı kapanır.
      await scan('P104');
      expect(controller.routeStatus.value, RouteStatus.arrived);
      expect(controller.stepPanelOpen.value, isFalse);
    });

    test('kapatılınca yolculuk sürer; kart okununca kendiliğinden açılmaz, '
        '"Adım ekranı" ile yeniden açılır', () async {
      await scan('Z_BATI_GIRIS');
      await goTo('P114');
      expect(controller.stepPanelOpen.value, isTrue);

      await controller.closeStepPanel();
      await settle();
      expect(controller.stepPanelOpen.value, isFalse);
      expect(tts.spoken.last, l10n.stepPanelClosed);
      expect(controller.routeStatus.value, RouteStatus.found);

      // Yoldaki kart: rota yeniden hesaplanır, ekran kapalı kalır.
      await scan('P104');
      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.stepPanelOpen.value, isFalse);
      expect(controller.stepPanelTitle.value, '1. adım / 2');

      await controller.openStepPanel();
      await settle();
      expect(controller.stepPanelOpen.value, isTrue);
      expect(tts.spoken.last, contains('Kapıya sırtınızı verin.'));
      expect(tts.spoken.last, isNot(contains('1. adım')));
    });

    test(
      'merdivende "Sonraki adım": önce talimat, sonra kat değişimi',
      () async {
        await scan('Z_BATI_GIRIS');
        await goTo('P220');
        await say('merdiven');
        expect(controller.stepPanelOpen.value, isTrue);
        expect(controller.stepPanelTitle.value, '1. adım / 2');

        await controller.nextStep();
        await settle();
        expect(controller.stepPanelTitle.value, '2. adım / 2');
        expect(controller.stepPanelText.value, contains('basamak'));
        expect(controller.currentNode.value!.key, 'Z_BATI_GIRIS');

        await controller.nextStep();
        await settle();
        expect(controller.currentNode.value!.key, 'K1_BATI_MERDIVEN');
        expect(controller.locationStatus.value, LocationStatus.estimated);
        expect(controller.stepPanelOpen.value, isTrue);
      },
    );

    // v12: asansör merdiven gibi kartsız ilerler: binme ve iniş ayrı
    // adımlardır; inişten sonra "Sonraki" üst kattaki adımlara geçer.
    // Önceden asansör kartı okutulup binme adımından başlanıyordu; yeni
    // haritada asansör kartsız: asansöre iki yürüyüş adımıyla varılır.
    test(
      'asansörde binme ve iniş ayrı adımlar; "Sonraki" kat değiştirir',
      () async {
        await scan('Z_BATI_GIRIS');
        await goTo('P220');
        await say('asansör');
        expect(controller.routeStatus.value, RouteStatus.found);
        await controller.nextStep();
        await settle();
        await controller.nextStep();
        await settle();
        expect(controller.stepPanelTitle.value, '3. adım / 4');
        expect(controller.stepPanelText.value, contains('Asansörü çağırın'));

        await controller.nextStep();
        await settle();
        expect(controller.stepPanelText.value, contains('kapı açılınca inin'));
        expect(tts.spoken.last, endsWith('İnince sonraki adıma geçin.'));
        expect(controller.currentNode.value!.key, 'Z_BATI_GIRIS');

        await controller.nextStep();
        await settle();
        expect(controller.currentNode.value!.key, 'K1_BATI_ASANSOR');
        expect(controller.locationStatus.value, LocationStatus.estimated);
        expect(tts.spoken.last, startsWith('Asansörle 1. kata geldiniz.'));
        expect(controller.stepPanelOpen.value, isTrue);
      },
    );

    test('onay düğmeleri ve "Vazgeç"', () async {
      await scan('Z_BATI_GIRIS');
      await say('P104');
      expect(controller.routeStatus.value, RouteStatus.confirming);
      await controller.answerConfirm(false);
      await settle();
      expect(controller.routeStatus.value, RouteStatus.cancelled);

      await say('P220');
      await controller.answerConfirm(true);
      await settle();
      expect(controller.routeStatus.value, RouteStatus.chooseTransition);
      await controller.cancelNavigation();
      await settle();
      expect(controller.routeStatus.value, RouteStatus.cancelled);
      expect(controller.destination.value, isNull);
      expect(controller.transitionOptions, isEmpty);
      expect(tts.spoken.last, l10n.cancelled);
    });
  });

  group('ana ekran düzeni', () {
    test('seçilen düzen kaydedilir ve açılışta yüklenir', () async {
      await register();
      expect(controller.layout.value, HomeLayout.classic);
      await controller.setLayout(HomeLayout.quadrants);
      expect(
        await SettingsRepository(db).getString(SettingKeys.homeLayout),
        'quadrants',
      );

      Get.reset();
      await register(database: db);
      expect(controller.layout.value, HomeLayout.quadrants);
    });

    test('bilinmeyen kayıt klasik düzene döner', () {
      expect(HomeLayout.fromName('yok'), HomeLayout.classic);
      expect(HomeLayout.fromName(null), HomeLayout.classic);
    });
  });

  group('ekranlar (widget)', () {
    // Pilot verisi dosyadan okunur: kayıt sahte saatin dışında (setUp).
    setUp(register);

    // Küçük bir telefon: 360 × 640 dp. Taşma olursa test başarısız olur.
    void smallPhone(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
    }

    Future<void> pumpHome(WidgetTester tester, HomeLayout layout) async {
      controller.layout.value = layout;
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const HomePage()),
      );
      await tester.pumpAndSettle();
    }

    Future<void> startRoute(WidgetTester tester) async {
      nfc.reportTag(testUids['Z_BATI_GIRIS']!);
      await tester.pumpAndSettle();
      stt.say('P104');
      await tester.pumpAndSettle();
      stt.say('evet');
      await tester.pumpAndSettle();
    }

    testWidgets('adım ekranı: büyük düğmeler TalkBack etiketli, dokununca '
        'talimat değişir', (tester) async {
      smallPhone(tester);
      final semantics = tester.ensureSemantics();
      await pumpHome(tester, HomeLayout.classic);
      await startRoute(tester);

      expect(find.bySemanticsLabel('Sonraki adım'), findsOneWidget);
      expect(find.bySemanticsLabel('Önceki adım'), findsOneWidget);
      expect(find.bySemanticsLabel('Adım ekranını kapat'), findsOneWidget);
      // v11: üstte Kapat | Neredeyim (Kayboldum'u da kapsar), ortada Konuş.
      expect(find.bySemanticsLabel('Neredeyim'), findsOneWidget);
      expect(find.bySemanticsLabel('Konuş'), findsOneWidget);
      final close = tester.getCenter(find.text('Kapat'));
      final where = tester.getCenter(find.text('Neredeyim'));
      final talk = tester.getCenter(find.text('Konuş'));
      expect(where.dx, greaterThan(close.dx));
      expect(talk.dy, greaterThan(close.dy));
      expect(
        tester.getCenter(find.text('Sonraki adım')).dy,
        greaterThan(talk.dy),
      );
      // Sonraki adım sağda, önceki solda.
      final next = tester.getCenter(find.text('Sonraki adım'));
      final previous = tester.getCenter(find.text('Önceki adım'));
      expect(next.dx, greaterThan(previous.dx));
      // Düğmeler ekranın büyük kısmını kaplar.
      final size = tester.getSize(find.bySemanticsLabel('Sonraki adım'));
      expect(size.height, greaterThan(200));

      expect(find.textContaining('1. adım / 2: '), findsOneWidget);
      await tester.tap(find.text('Sonraki adım'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2. adım / 2: '), findsOneWidget);

      await tester.tap(find.text('Önceki adım'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1. adım / 2: '), findsOneWidget);

      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Sonraki adım'), findsNothing);
      // Klasik ekranda yeniden açma düğmesi.
      await tester.scrollUntilVisible(
        find.text('Adım ekranını aç'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Adım ekranını aç'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adım ekranını aç'));
      // Klasik ekranda boş yere çift dokunma dinlemeyi başlatır; tek dokunma
      // çift dokunma süresi dolunca işlenir.
      await tester.pump(kDoubleTapTimeout);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Sonraki adım'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('düzen B: kaydırma yok; onay düğmeleri alttaki sabit alanda', (
      tester,
    ) async {
      smallPhone(tester);
      await pumpHome(tester, HomeLayout.bigMic);
      expect(find.byType(Scrollable), findsNothing);
      expect(find.text('Hedefi söyle'), findsOneWidget);
      expect(find.text('Listeden hedef seç'), findsOneWidget);
      expect(find.text('Tekrar et'), findsOneWidget);
      // NFC kimliği gibi ayrıntılar yok.
      expect(find.textContaining('Okunan etiket'), findsNothing);

      nfc.reportTag(testUids['Z_BATI_GIRIS']!);
      await tester.pumpAndSettle();
      stt.say('P220');
      await tester.pumpAndSettle();
      expect(find.text('Evet'), findsOneWidget);
      expect(find.text('Hayır'), findsOneWidget);
      expect(find.text('Listeden hedef seç'), findsNothing);

      await tester.tap(find.text('Evet'));
      await tester.pumpAndSettle();
      // Kat değişimi: en yakın merdiven ve asansör aynı alanda.
      expect(find.text('Asansör'), findsOneWidget);
      expect(find.text('Merdiven'), findsOneWidget);
      await tester.tap(find.text('Merdiven'));
      await tester.pumpAndSettle();
      expect(controller.routeStatus.value, RouteStatus.found);
      expect(find.bySemanticsLabel('Sonraki adım'), findsOneWidget);
    });

    testWidgets('düzen C: dört büyük düğme; seçimler açılır pencerede', (
      tester,
    ) async {
      smallPhone(tester);
      await pumpHome(tester, HomeLayout.quadrants);
      expect(find.byType(Scrollable), findsNothing);
      for (final label in [
        'Hedefi söyle',
        'Tekrar et',
        'Neredeyim',
        'Listeden hedef seç',
      ]) {
        expect(find.text(label), findsOneWidget);
      }

      nfc.reportTag(testUids['Z_BATI_GIRIS']!);
      await tester.pumpAndSettle();
      stt.say('P104');
      await tester.pumpAndSettle();
      expect(find.text('Vazgeç'), findsOneWidget);
      expect(find.text('Evet'), findsOneWidget);
      await tester.tap(find.text('Evet'));
      await tester.pumpAndSettle();
      expect(find.text('Vazgeç'), findsNothing);
      expect(find.bySemanticsLabel('Sonraki adım'), findsOneWidget);

      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      // Yolculuk sürerken dördüncü düğme adım ekranını açar.
      expect(find.text('Adım ekranı'), findsOneWidget);
      expect(find.text('Listeden hedef seç'), findsNothing);
    });
  });
}
