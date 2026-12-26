import 'dart:ui' show Locale;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';
import 'package:flutter_blind_navigation/service/tts_service.dart';

/// Platform kanalına gitmeyen TTS motoru: Android eklentisinin dil ve ses
/// yanıtlarını taklit eder (`setLanguage` 1/0, `isLanguageInstalled`,
/// `getVoices`, `setVoice`).
class _Engine extends FlutterTts {
  int setLanguageResult = 1;

  /// `null`: yöntem yok (iOS'ta `isLanguageInstalled` gibi).
  bool? installed = true;
  List<Map<String, String>> voices = [];
  final calls = <String>[];

  @override
  Future<dynamic> setLanguage(String language) async {
    calls.add('setLanguage $language');
    return setLanguageResult;
  }

  @override
  Future<dynamic> isLanguageInstalled(String language) async {
    calls.add('isLanguageInstalled $language');
    if (installed == null) throw MissingPluginException();
    return installed;
  }

  @override
  Future<dynamic> get getVoices async => voices;

  @override
  Future<dynamic> setVoice(Map<String, String> voice) async {
    calls.add('setVoice ${voice['name']} ${voice['locale']}');
    return 1;
  }
}

Map<String, String> _voice(
  String name,
  String locale, {
  bool network = false,
  String features = '',
}) => {
  'name': name,
  'locale': locale,
  'network_required': network ? '1' : '0',
  'features': features,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppLanguage yerelleri', () {
    test('Türkçe tr-TR, İngilizce en-US', () {
      expect(AppLanguage.tr.locale, const Locale('tr', 'TR'));
      expect(AppLanguage.tr.ttsLocale, 'tr-TR');
      expect(AppLanguage.tr.sttLocale, 'tr_TR');
      expect(AppLanguage.en.locale, const Locale('en', 'US'));
      expect(AppLanguage.en.ttsLocale, 'en-US');
      expect(AppLanguage.en.sttLocale, 'en_US');
    });
  });

  group('TTS dili ve ses', () {
    late _Engine engine;
    late TtsService tts;

    setUp(() {
      engine = _Engine();
      tts = TtsService(engine: engine);
    });

    test('dil ayarlanır ve ses yüklüyse hazır', () async {
      await tts.setLanguage(AppLanguage.tr);
      expect(engine.calls.first, 'setLanguage tr-TR');
      expect(tts.voiceStatus.value, TtsVoiceStatus.ready);

      await tts.setLanguage(AppLanguage.en);
      expect(engine.calls, contains('setLanguage en-US'));
      expect(tts.voiceStatus.value, TtsVoiceStatus.ready);
    });

    test(
      'motor dili tanıyor ama ses verisi indirilmemişse bildirilir',
      () async {
        engine.installed = false;
        await tts.setLanguage(AppLanguage.tr);
        expect(tts.voiceStatus.value, TtsVoiceStatus.notInstalled);
      },
    );

    test('yükleme bilgisi verilmeyen platformda (iOS) hazır sayılır', () async {
      engine.installed = null;
      await tts.setLanguage(AppLanguage.tr);
      expect(tts.voiceStatus.value, TtsVoiceStatus.ready);
    });

    test('motor dili reddederse cihazdaki Türkçe ses doğrudan seçilir; '
        'ağ isteyen ve indirilmemiş sesler atlanır', () async {
      engine
        ..setLanguageResult = 0
        ..voices = [
          _voice('en-us-x-sfg-local', 'en-US'),
          _voice('tr-tr-x-network', 'tr-TR', network: true),
          _voice('tr-tr-x-missing', 'tr-TR', features: 'notInstalled'),
          _voice('tr-tr-x-mfm-local', 'tr-TR'),
        ];
      await tts.setLanguage(AppLanguage.tr);
      expect(engine.calls, contains('setVoice tr-tr-x-mfm-local tr-TR'));
      expect(tts.voiceStatus.value, TtsVoiceStatus.ready);
    });

    test('yalnızca dili tutan ses de kabul edilir (tr_TR yazımı)', () async {
      engine
        ..setLanguageResult = 0
        ..voices = [_voice('samsung-tr', 'tr_TR')];
      await tts.setLanguage(AppLanguage.tr);
      expect(engine.calls, contains('setVoice samsung-tr tr_TR'));
      expect(tts.voiceStatus.value, TtsVoiceStatus.ready);
    });

    test(
      'bu dilde hiç ses yoksa "yok" olur ve İngilizce ses seçilmez',
      () async {
        engine
          ..setLanguageResult = 0
          ..voices = [_voice('en-us-x-sfg-local', 'en-US')];
        await tts.setLanguage(AppLanguage.tr);
        expect(engine.calls.where((c) => c.startsWith('setVoice')), isEmpty);
        expect(tts.voiceStatus.value, TtsVoiceStatus.unavailable);
      },
    );
  });

  group('STT dili', () {
    late SttService stt;

    setUp(() => stt = SttService());

    LocaleName l(String id) => LocaleName(id, id);

    test('tam yerel tercih edilir (en_GB önce gelse de en_US)', () async {
      stt.deviceLocales = [l('en_GB'), l('en_US'), l('tr_TR')];
      await stt.setLanguage(AppLanguage.en);
      expect(stt.localeId, 'en_US');
      await stt.setLanguage(AppLanguage.tr);
      expect(stt.localeId, 'tr_TR');
      expect(stt.languageListed.value, isTrue);
    });

    test('tire ile yazılan yerel de eşleşir', () async {
      stt.deviceLocales = [l('tr-TR')];
      await stt.setLanguage(AppLanguage.tr);
      expect(stt.localeId, 'tr-TR');
    });

    test('tam yerel yoksa aynı dilin başka yereli', () async {
      stt.deviceLocales = [l('en_GB'), l('tr_TR')];
      await stt.setLanguage(AppLanguage.en);
      expect(stt.localeId, 'en_GB');
    });

    test(
      'dil listede yoksa eski dil kalmaz; dilin kendi yereli denenir',
      () async {
        stt.deviceLocales = [l('tr_TR')];
        await stt.setLanguage(AppLanguage.tr);
        await stt.setLanguage(AppLanguage.en);
        expect(stt.localeId, 'en_US');
        expect(stt.languageListed.value, isFalse);

        stt.deviceLocales = [];
        await stt.setLanguage(AppLanguage.tr);
        expect(stt.localeId, 'tr_TR');
        expect(stt.languageListed.value, isFalse);
      },
    );
  });
}
