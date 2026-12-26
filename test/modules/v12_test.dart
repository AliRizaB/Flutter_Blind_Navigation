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

// v12 (saha geri bildirimi): adım numaraları okunmaz, asansör merdiven gibi
// adım adım ilerler (birleşmez), konum listeden seçilebilir. Pilot verisi;
// NFC okumaları simüle edilir.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeDatabase db;
  late FakeStt stt;
  late FakeTts tts;
  late FakeNfc nfc;
  late HomeController controller;
  var now = DateTime(2026);

  setUp(() async {
    final log = <String>[];
    db = FakeDatabase(await pilotTables(uids: fieldTestUids));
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
  });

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

  group('asansör adımları', () {
    test('yürüyüş kısa olsa da asansöre varış, binme ve iniş ayrı '
        'adımlardır', () async {
      // Bütün yürüyüş adımları "kısa" sayılsın: birleşme en geniş hâliyle.
      controller.shortStepLimit = 1000;
      await scan('Z_BATI_GIRIS');
      await goTo('P220');
      await say('asansör');

      expect(controller.routeStatus.value, RouteStatus.found);
      // Yeni haritada asansöre iki yürüyüş var (girişin 2 m ilerisi, sola
      // 7 m). Asansöre varan adım tek başınadır: 2 m'lik adım ona eklenmez
      // (önceki haritada tek 7 m yürüyüştü: 3 adım).
      expect(controller.stepPanelTitle.value, '1. adım / 4');
      expect(controller.stepPanelText.value, contains('2 metre'));
      expect(controller.stepPanelText.value, isNot(contains('asansör')));

      await controller.nextStep();
      await settle();
      expect(controller.stepPanelTitle.value, '2. adım / 4');
      expect(
        controller.stepPanelText.value,
        contains('Zemin kat batı asansör'),
      );
      expect(controller.stepPanelText.value, isNot(contains('Asansörü')));

      await controller.nextStep();
      await settle();
      expect(controller.stepPanelTitle.value, '3. adım / 4');
      expect(controller.stepPanelText.value, startsWith('Asansörü çağırın'));

      await controller.nextStep();
      await settle();
      expect(controller.stepPanelTitle.value, '4. adım / 4');
      expect(controller.stepPanelText.value, contains('kapı açılınca inin'));
      // Konum, "Sonraki" denene kadar zemin katta kalır.
      expect(controller.currentNode.value!.floor, 0);
    });
  });

  group('ekran tanıtımı (geliştirici seçeneği)', () {
    Future<String> startTrip() async {
      await scan('Z_BATI_GIRIS');
      await goTo('P104');
      return tts.spoken.last;
    }

    test('normal: ilk yolculukta tam, sonra kısa tanıtım', () async {
      expect(controller.screenDescription.value, ScreenDescription.normal);
      expect(await startTrip(), contains(l10n.stepPanelIntro));
      await goTo('P114');
      expect(tts.spoken.last, contains(l10n.stepPanelIntroShort));
      expect(tts.spoken.last, isNot(contains(l10n.stepPanelIntro)));
      expect(controller.listIntro(5, forLocation: false), l10n.pickerIntro(5));
    });

    test('kısa: her zaman tek cümle; seçim kaydedilir', () async {
      await controller.setScreenDescription(ScreenDescription.short);
      final spoken = await startTrip();
      expect(spoken, contains(l10n.stepPanelIntroShort));
      expect(spoken, isNot(contains(l10n.stepPanelIntro)));
      expect(
        controller.listIntro(5, forLocation: false),
        'Hedef listesi, 5 yer.',
      );
      expect(
        controller.listIntro(3, forLocation: true),
        'Konum listesi, 3 kartlı yer.',
      );
      expect(
        await SettingsRepository(db).getString(SettingKeys.screenDescription),
        'short',
      );
    });

    test('tanıtma: adım sayısı ve 1. adım; listeler sessiz', () async {
      await controller.setScreenDescription(ScreenDescription.off);
      final spoken = await startTrip();
      expect(spoken, isNot(contains('Adım ekranı')));
      expect(spoken, contains('${l10n.stepCount(2)} Giriş kapısına'));
      expect(controller.stepPanelOpen.value, isTrue);
      expect(controller.listIntro(5, forLocation: false), isNull);
    });

    test('bilinmeyen kayıt normale döner', () {
      expect(ScreenDescription.fromName('yok'), ScreenDescription.normal);
      expect(ScreenDescription.fromName(null), ScreenDescription.normal);
    });
  });

  group('konumu listeden seçme', () {
    test('konum listesinde yalnızca kartı bağlı yerler var', () async {
      final locations = await controller.selectableLocations();
      expect(locations, isNotEmpty);
      expect(locations.every((n) => n.nfcId != null), isTrue);
      expect(
        locations.map((n) => n.key),
        containsAll(['Z_BATI_GIRIS', 'P104']),
      );
    });

    test('seçilen yer tahmini konum olur; ilk okunan kart doğrular', () async {
      final here = (await controller.selectableLocations()).firstWhere(
        (n) => n.key == 'Z_BATI_GIRIS',
      );
      await controller.selectLocation(here);
      await settle();

      expect(controller.currentNode.value!.key, 'Z_BATI_GIRIS');
      expect(controller.locationStatus.value, LocationStatus.estimated);
      expect(tts.spoken.last, l10n.locationSelected(here.name));

      // Kart okutmadan hedef söylenebilir.
      await goTo('P104');
      expect(controller.routeStatus.value, RouteStatus.found);

      await scan('P104');
      expect(controller.routeStatus.value, RouteStatus.arrived);
      expect(controller.locationStatus.value, LocationStatus.verified);
    });

    test('yolculuk sürerken konum seçilirse rota oradan yeniden '
        'hesaplanır', () async {
      await scan('Z_BATI_GIRIS');
      await goTo('P114');
      final here = (await controller.selectableLocations()).firstWhere(
        (n) => n.key == 'P104',
      );
      await controller.selectLocation(here);
      await settle();

      expect(controller.routeStatus.value, RouteStatus.found);
      expect(controller.destination.value?.key, 'P114');
      expect(controller.locationStatus.value, LocationStatus.estimated);
      expect(controller.routeLines.first, l10n.locationSelected(here.name));
    });

    testWidgets('kart okutmadan listeden hedef seçilince konum listesi '
        'açılır; rota seçilen konumdan başlar', (tester) async {
      tester.view.physicalSize = const Size(1080, 1920);
      tester.view.devicePixelRatio = 3.0;
      addTearDown(tester.view.reset);
      controller.layout.value = HomeLayout.bigMic;
      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const HomePage()),
      );
      await tester.pumpAndSettle();

      Future<void> pick(String text) async {
        // Yeni haritada liste uzun (36 yer): öğe kaydırılınca kurulur.
        await tester.scrollUntilVisible(find.textContaining(text), 200);
        final tile = find.textContaining(text).first;
        // TalkBack kapalı: ilk dokunuş adı okur, ikincisi seçer.
        await tester.tap(tile);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
      }

      await tester.tap(find.text('Listeden hedef seç'));
      await tester.pumpAndSettle();
      expect(find.text(l10n.pickerTitle), findsOneWidget);
      expect(find.text(l10n.pickLocation), findsOneWidget);

      await pick('P104');
      expect(find.text(l10n.locationPickerTitle), findsOneWidget);
      // "Önce konumu seçin" artık liste tanıtımıyla tek cümlede söylenir;
      // ayrı söylenince liste tanıtımı onu hemen kesiyordu (M4).
      expect(tts.spoken, anyElement(startsWith(l10n.pickLocationFirst)));

      await pick('Batı giriş');
      expect(controller.currentNode.value?.key, 'Z_BATI_GIRIS');
      expect(controller.locationStatus.value, LocationStatus.estimated);
      expect(controller.destination.value?.key, 'P104');
      expect(controller.routeStatus.value, RouteStatus.found);
    });
  });
}
