import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/repository/settings_repository.dart';
import 'package:flutter_blind_navigation/routing/step_calibration.dart';
import 'package:flutter_blind_navigation/routing/voice_commands.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

import '../support/fakes.dart';
import '../support/pilot_fixture.dart';

// v11: "Adım bul" (deneme kartlarıyla adım uzunluğu), kısa adım ekranı
// tanıtımı, "Kayboldum" cümlesi. Pilot verisi; NFC okumaları simüle edilir.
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

  Future<void> tag(String uid) async {
    now = now.add(const Duration(seconds: 3));
    nfc.reportTag(uid);
    await settle();
  }

  Future<void> scan(String key) => tag(testUids[key]!);

  Future<void> say(String text) async {
    stt.say(text);
    await settle();
  }

  Future<double?> savedStepLength() =>
      SettingsRepository(db).getDouble(SettingKeys.stepLength);

  group('Adım bul', () {
    test(
      'Test-1 → yürü → Test-2 → "on beş" → 10 m / 15 = 67 cm kaydedilir',
      () async {
        await say('adım bul');
        expect(controller.calibration.value, CalibrationState.waitingStart);
        expect(tts.spoken.last, l10n.calibrationIntro(10));

        await tag(StepCalibration.defaultStartUid);
        expect(controller.calibration.value, CalibrationState.walking);
        expect(tts.spoken.last, l10n.calibrationStarted);
        // Deneme kartı konum değildir.
        expect(controller.currentNode.value, isNull);

        await tag(StepCalibration.defaultEndUid);
        expect(controller.calibration.value, CalibrationState.askingSteps);
        expect(tts.spoken.last, l10n.calibrationAsk);
        expect(stt.isListening.value, isTrue, reason: 'soru sorulunca dinler');

        await say('galiba on beş adım');
        expect(controller.calibration.value, CalibrationState.idle);
        expect(controller.stepLength, closeTo(10 / 15, 1e-9));
        expect(await savedStepLength(), closeTo(10 / 15, 1e-9));
        expect(
          tts.spoken.last,
          '10 metrede 15 adım. Adım uzunluğunuz yaklaşık 67 santim olarak '
          'kaydedildi.',
        );
      },
    );

    test(
      '"adım bul" demeden Test-1 okutulursa da başlar; mesafe seçilebilir',
      () async {
        await controller.setCalibrationMeters(2);
        await tag(StepCalibration.defaultStartUid);
        await tag(StepCalibration.defaultEndUid);
        await say('3');
        expect(controller.stepLength, closeTo(2 / 3, 1e-9));
      },
    );

    test('önce bitiş kartı okunursa başlangıç istenir', () async {
      await tag(StepCalibration.defaultEndUid);
      expect(tts.spoken.last, l10n.calibrationNeedStart);
      expect(controller.calibration.value, CalibrationState.idle);
    });

    test('sayı anlaşılmazsa bir kez daha sorulur, sonra bırakılır', () async {
      final before = controller.stepLength;
      await tag(StepCalibration.defaultStartUid);
      await tag(StepCalibration.defaultEndUid);
      await say('bilmiyorum ki');
      expect(tts.spoken.last, l10n.calibrationAskAgain);
      expect(controller.calibration.value, CalibrationState.askingSteps);
      await say('hmm');
      expect(tts.spoken.last, l10n.calibrationCancelled);
      expect(controller.calibration.value, CalibrationState.idle);
      expect(controller.stepLength, before);
    });

    test('alışılmadık sonuç (10 m / 100 adım = 10 cm) kaydedilmez', () async {
      final before = controller.stepLength;
      await tag(StepCalibration.defaultStartUid);
      await tag(StepCalibration.defaultEndUid);
      await say('yüz');
      expect(tts.spoken.last, l10n.calibrationOdd(10, 100));
      expect(controller.stepLength, before);
    });

    test('son okunan gerçek kart deneme kartı yapılabilir', () async {
      nfc.reportTag('04:AA:BB:CC');
      await settle();
      await controller.bindCalibrationCard(start: true);
      expect(controller.calibrationStartUid.value, '04:AA:BB:CC');
      expect(
        await SettingsRepository(db).getString(SettingKeys.calibrationStartUid),
        '04:AA:BB:CC',
      );
      await tag('04:AA:BB:CC');
      expect(controller.calibration.value, CalibrationState.walking);
    });

    test('ayrıştırma', () {
      for (final s in ['Adım bul', 'adımımı ölç', 'adım testi']) {
        expect(parseVoiceCommand(s), isA<StepCalibrationCommand>(), reason: s);
      }
      expect(parseVoiceCommand('adımım 65 santim'), isA<StepLengthCommand>());
      expect(parseStepCount('on beş'), 15);
      expect(parseStepCount('yaklaşık 12 adım'), 12);
      expect(parseStepCount('bilmiyorum'), isNull);
      expect(calibratedStepLength(10, 15), closeTo(0.667, 0.001));
      expect(calibratedStepLength(2, 10), isNull, reason: '20 cm');
    });
  });

  group('"Test iptal"', () {
    test('yürürken ve adım sayısı sorusunda ölçmeyi bırakır', () async {
      await say('adım bul');
      await tag(StepCalibration.defaultStartUid);
      expect(controller.calibration.value, CalibrationState.walking);
      await say('test iptal');
      expect(controller.calibration.value, CalibrationState.idle);
      expect(tts.spoken.last, l10n.calibrationCancelled);

      await tag(StepCalibration.defaultStartUid);
      await tag(StepCalibration.defaultEndUid);
      expect(controller.calibration.value, CalibrationState.askingSteps);
      await say('testi bırak');
      expect(controller.calibration.value, CalibrationState.idle);
      expect(tts.spoken.last, l10n.calibrationCancelled);
      expect(await savedStepLength(), isNull);
    });

    test('ölçme yokken söylenirse söylenir', () async {
      await say('test iptal');
      expect(tts.spoken.last, l10n.calibrationNotRunning);
    });

    test('ayrıştırma', () {
      for (final t in ['test iptal', 'Testi bırak', 'cancel test']) {
        expect(parseVoiceCommand(t), isA<CancelTestCommand>(), reason: t);
      }
      expect(parseVoiceCommand('adım testi'), isA<StepCalibrationCommand>());
    });
  });

  test('"Neredeyim" düğmesi yolculukta uzun cevabı verir', () async {
    await scan('Z_BATI_GIRIS');
    await controller.whereAmI();
    await settle();
    expect(tts.spoken.last, startsWith('Konumunuz:'));

    await say('P104');
    await say('evet');
    await controller.whereAmI();
    await settle();
    expect(tts.spoken.last, startsWith('Son okunan kart:'));
    expect(tts.spoken.last, contains('Bulunduğunuz adım: Giriş kapısına'));
    expect(tts.spoken.last, endsWith(l10n.lostSearch));
  });

  test('adım ekranı yalnızca ilk yolculukta uzun tanıtılır', () async {
    await scan('Z_BATI_GIRIS');
    await say('P104');
    await say('evet');
    expect(tts.spoken.last, contains(l10n.stepPanelIntro));

    await scan('P104'); // varış
    await say('P114');
    await say('evet');
    expect(tts.spoken.last, isNot(contains(l10n.stepPanelIntro)));
    expect(tts.spoken.last, contains(l10n.stepPanelIntroShort));
  });

  test('"Kayboldum" NFC kartını kapı yanlarında aramayı söyler', () async {
    await scan('Z_BATI_GIRIS');
    await controller.lost();
    await settle();
    expect(tts.spoken.last, contains('en yakın NFC kartını'));
    expect(tts.spoken.last, contains('kapıların yanındaki duvarlarda'));
  });
}
