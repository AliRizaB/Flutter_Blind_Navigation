import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/l10n/strings_en.dart';
import 'package:flutter_blind_navigation/main.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/home/home_page.dart';
import 'package:flutter_blind_navigation/repository/settings_repository.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/routing/step_calibration.dart';
import 'package:flutter_blind_navigation/routing/voice_commands.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

import '../support/fakes.dart';
import '../support/pilot_fixture.dart';

// Dil seçimi: telefonun dili ya da sabit dil; İngilizce metinler ve
// komutlar. Testlerden sonra dil Türkçeye döner (diğer testler Türkçe).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => L10n.use(AppLanguage.tr));

  group('LanguageSetting', () {
    test('"sistem": telefon Türkçeyse Türkçe, değilse İngilizce', () {
      expect(LanguageSetting.system.resolve('tr'), AppLanguage.tr);
      expect(LanguageSetting.system.resolve('TR'), AppLanguage.tr);
      expect(LanguageSetting.system.resolve('en'), AppLanguage.en);
      expect(LanguageSetting.system.resolve('de'), AppLanguage.en);
    });

    test('sabit dil telefonun dilinden bağımsızdır', () {
      expect(LanguageSetting.tr.resolve('en'), AppLanguage.tr);
      expect(LanguageSetting.en.resolve('tr'), AppLanguage.en);
    });

    test('kayıtlı ad okunur; bilinmeyen ad "sistem" sayılır', () {
      expect(LanguageSetting.fromName('en'), LanguageSetting.en);
      expect(LanguageSetting.fromName(null), LanguageSetting.system);
      expect(LanguageSetting.fromName('fr'), LanguageSetting.system);
    });
  });

  group('İngilizce metinler', () {
    setUp(() => L10n.use(AppLanguage.en));

    test('mesafe, yön ve sayı biçimi', () {
      expect(formatMeters(12.5), '12.5');
      expect(formatDistance(10, 0.65), '10 meters (about 15 steps)');
      expect(TurnDirection.left.ttsPhrase, 'Turn left');
      expect(l10n.floorName(0), 'ground floor');
    });

    test('Türkçe dosyaya dönünce Türkçe metinler gelir', () {
      L10n.use(AppLanguage.tr);
      expect(formatMeters(12.5), '12,5');
      expect(TurnDirection.left.ttsPhrase, 'Sola dönün');
    });
  });

  group('İngilizce komutlar (her dilde tanınır)', () {
    test('komutlar', () {
      expect(parseVoiceCommand('Where am I'), isA<WhereAmICommand>());
      expect(parseVoiceCommand('I am lost'), isA<LostCommand>());
      expect(parseVoiceCommand('How far is it'), isA<RemainingCommand>());
      expect(parseVoiceCommand('Next'), isA<NextStepCommand>());
      expect(parseVoiceCommand('OK'), isA<NextStepCommand>());
      expect(parseVoiceCommand('Previous step'), isA<PreviousStepCommand>());
      expect(parseVoiceCommand('Repeat'), isA<RepeatCommand>());
      expect(parseVoiceCommand('Instructions'), isA<StepByStepCommand>());
      expect(parseVoiceCommand('Find my step'), isA<StepCalibrationCommand>());
      expect(parseVoiceCommand('Cancel test'), isA<CancelTestCommand>());
    });

    test('evet/hayır ve adım sayısı', () {
      expect(parseYesNo('Yes'), isTrue);
      expect(parseYesNo('No thanks'), isFalse);
      expect(parseStepCount('fifteen steps'), 15);
      expect(parseStepCount('twenty-five'), 25);
      expect(parseStepCount('twenty two'), 22);
    });
  });

  group('uygulamada dil değişimi', () {
    late FakeDatabase db;
    late List<String> log;
    late FakeTts tts;
    late FakeStt stt;
    late FakeNfc nfc;
    late HomeController controller;
    var now = DateTime(2026);

    setUp(() async {
      log = <String>[];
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
    });

    tearDown(Get.reset);

    Future<void> scan(String key) async {
      now = now.add(const Duration(seconds: 3));
      nfc.reportTag(testUids[key]!);
      await settle();
    }

    test('seçim kaydedilir; TTS ve STT dili değişir', () async {
      await controller.setLanguage(LanguageSetting.en);
      expect(L10n.language, AppLanguage.en);
      expect(log, containsAll(['tts.language.en', 'stt.language.en']));
      expect(
        await SettingsRepository(db).getString(SettingKeys.language),
        'en',
      );
      expect(controller.languageSetting.value, LanguageSetting.en);

      await controller.setLanguage(LanguageSetting.tr);
      expect(L10n.language, AppLanguage.tr);
    });

    test('İngilizce yolculuk: onay, rota ve "Where am I"', () async {
      L10n.use(AppLanguage.en);
      await scan('Z_BATI_GIRIS');
      expect(tts.spoken.last, startsWith('Your location:'));

      stt.say('P104');
      await settle();
      expect(
        tts.spoken.last,
        'Go to P104 (Oğuzhan Arı and Burak Arslan)? Say yes or no.',
      );

      stt.say('yes');
      await settle();
      expect(tts.spoken.last, contains('Total'));
      expect(tts.spoken.last, isNot(contains('adım')));

      stt.say('Where am I');
      await settle();
      expect(tts.spoken.last, startsWith('Last card scanned:'));
    });

    test('"Find my step" İngilizce sayıyla biter', () async {
      L10n.use(AppLanguage.en);
      stt.say('find my step');
      await settle();
      nfc.reportTag(StepCalibration.defaultStartUid);
      await settle();
      now = now.add(const Duration(seconds: 3));
      nfc.reportTag(StepCalibration.defaultEndUid);
      await settle();
      stt.say('fifteen');
      await settle();
      expect(controller.stepLength, closeTo(10 / 15, 1e-9));
    });
  });

  // L3: arayüz, TalkBack, TTS ve STT aynı dili kullanır; telefonun dili
  // İngilizce olsa da Türkçe uygulama Türkçe okunur.
  group('arayüz dili ve konuşma sesi', () {
    late List<String> log;
    late FakeTts tts;
    late FakeStt stt;
    late HomeController controller;

    Future<void> start({
      bool talkBack = false,
      TtsVoiceStatus Function(AppLanguage)? voiceFor,
    }) async {
      log = <String>[];
      stt = FakeStt(log);
      tts = FakeTts(log)..voiceFor = voiceFor;
      if (voiceFor != null) tts.voiceStatus.value = voiceFor(L10n.language);
      Get.put<DatabaseService>(
        FakeDatabaseService(
          FakeDatabase(await pilotTables(uids: fieldTestUids)),
        ),
      );
      Get.put<TtsService>(tts);
      Get.put<SttService>(stt);
      Get.put<NfcService>(FakeNfc());
      controller = Get.put(HomeController())..screenReaderOn = () => talkBack;
      await settle();
    }

    tearDown(Get.reset);

    testWidgets('telefon İngilizce, uygulama Türkçe: arayüz ve TalkBack dili '
        'tr-TR; dil değişince en-US olur', (tester) async {
      tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
      tester.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
      addTearDown(tester.platformDispatcher.clearLocaleTestValue);
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      await tester.runAsync(start);
      await tester.pumpWidget(const MainApp());
      await tester.pumpAndSettle();

      BuildContext home() => tester.element(find.byType(HomePage));
      expect(Localizations.localeOf(home()), const Locale('tr', 'TR'));
      // Android bu dili TalkBack'e etiketlerin dili olarak verir.
      expect(
        tester.platformDispatcher.applicationLocale,
        const Locale('tr', 'TR'),
      );
      // Flutter'ın kendi metinleri de Türkçe (ör. geri düğmesi).
      expect(MaterialLocalizations.of(home()).backButtonTooltip, 'Geri');

      await tester.runAsync(() => controller.setLanguage(LanguageSetting.en));
      await tester.pumpAndSettle();
      expect(Localizations.localeOf(home()), const Locale('en', 'US'));
      expect(
        tester.platformDispatcher.applicationLocale,
        const Locale('en', 'US'),
      );
      expect(MaterialLocalizations.of(home()).backButtonTooltip, 'Back');
      // Arayüz, konuşma ve tanıma birlikte değişti.
      expect(log, containsAll(['tts.language.en', 'stt.language.en']));
      expect(find.text(l10n.manualSelect), findsOneWidget);
    });

    test('Türkçe ses yoksa açılışta söylenir; TalkBack açıkken de', () async {
      await start(talkBack: true, voiceFor: (_) => TtsVoiceStatus.unavailable);
      expect(tts.spoken, [l10n.ttsVoiceMissing]);
    });

    test('ses verisi indirilmemişse de söylenir; "hazır" yerine', () async {
      await start(voiceFor: (_) => TtsVoiceStatus.notInstalled);
      expect(tts.spoken, [l10n.ttsVoiceMissing]);
      expect(tts.spoken, isNot(contains(l10n.appReady)));
    });

    test('ses hazırsa uyarı yok', () async {
      await start();
      expect(tts.spoken, [l10n.appReady]);
    });

    test('İngilizceye geçince İngilizce ses yoksa İngilizce uyarı', () async {
      await start(
        voiceFor: (l) => l == AppLanguage.en
            ? TtsVoiceStatus.unavailable
            : TtsVoiceStatus.ready,
      );
      tts.spoken.clear();
      await controller.setLanguage(LanguageSetting.en);
      expect(tts.spoken, [const EnStrings().ttsVoiceMissing]);
    });
  });
}
