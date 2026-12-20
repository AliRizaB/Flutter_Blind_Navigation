import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:get/get.dart';

class TtsService extends GetxService {
  final FlutterTts _flutterTts;
  final RxBool isSpeaking = false.obs;

  /// Testlerde sahte bir motor verilebilir.
  TtsService({@visibleForTesting FlutterTts? engine})
    : _flutterTts = engine ?? FlutterTts();

  /// Motorun bildirdiği konuşma başlangıçları ve bitişleri (tamamlandı,
  /// iptal, hata). Bitiş sayısı başlangıcı geçmez. [speakAndWait],
  /// "isSpeaking" yerine bunlara bakar: bir önceki konuşmanın geç gelen
  /// iptal bildirimi yeni konuşmayı bitmiş göstermesin.
  int _started = 0;
  int _finished = 0;

  /// Varsayılan konuşma hızı (flutter_tts ölçeği 0.0–1.0).
  static const defaultRate = 0.5;
  static const minRate = 0.25;
  static const maxRate = 0.8;

  double _rate = defaultRate;
  double get rate => _rate;

  Future<TtsService> init() async {
    await setLanguage(L10n.language);

    await _flutterTts.setSpeechRate(_rate);
    await _flutterTts.setVolume(1.0);
    await _flutterTts.setPitch(1.0);

    // Wait until speech is finished default is false
    await _flutterTts.awaitSpeakCompletion(true);

    attachHandlers();
    return this;
  }

  /// Konuşma dilini değiştirir (geliştirici menüsündeki dil seçimi).
  Future<void> setLanguage(AppLanguage language) async {
    await _flutterTts.setLanguage(language.ttsLocale);
  }

  /// Konuşmanın başlama/bitiş bildirimlerini dinler.
  @visibleForTesting
  void attachHandlers() {
    _flutterTts.setStartHandler(() {
      _started++;
      isSpeaking.value = true;
    });
    _flutterTts.setCompletionHandler(_onFinished);
    _flutterTts.setCancelHandler(_onFinished);
    _flutterTts.setErrorHandler((_) => _onFinished());
  }

  void _onFinished() {
    _finished = math.min(_finished + 1, _started);
    isSpeaking.value = false;
  }

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    await _flutterTts.stop();
    _markAllFinished();
    await _flutterTts.speak(text);
  }

  /// Durdurulan konuşmalar bitmiş sayılır; bazı motorlar yarıda kesilen
  /// konuşma için iptal bildirimi göndermez.
  void _markAllFinished() => _finished = _started;

  /// Hoparlörün son hecesi ve yankısı mikrofona girmesin diye konuşma
  /// bittikten sonra beklenen süre.
  static const echoTail = Duration(milliseconds: 500);

  /// `speak` konuşma başlamadan döndüyse başlama bildiriminin beklendiği
  /// en uzun süre. Bildirim hiç gelmeyen motorlarda akış bu kadar gecikir.
  static const startGrace = Duration(milliseconds: 1500);

  /// [text]'i seslendirir ve ses gerçekten bitene kadar bekler; ardından
  /// [echoTail] kadar daha bekler. Sonrasında mikrofon açılacaksa kullanılır:
  /// uygulama kendi sesini komut olarak duymasın.
  ///
  /// Uzun metinler (asansör/merdiven seçimi, yavaş konuşma) eski sabit
  /// 8 sn sınırını aşıyordu ve mikrofon konuşma sürerken açılıyordu. Sınır
  /// artık metnin uzunluğuna ve konuşma hızına göre hesaplanır.
  ///
  /// Bazı TTS motorları `speak`'ten konuşma daha başlamadan döner. O anda
  /// "konuşmuyor" görünür; eskiden bekleme hemen bitiyor, mikrofon sorunun
  /// başında açılıyor ve uygulama kendi sesini ("Asansör: …") seçim
  /// sanıyordu. Artık önce konuşmanın başlaması ([startGrace] kadar), sonra
  /// bitmesi beklenir.
  Future<void> speakAndWait(String text) async {
    if (text.trim().isEmpty) return;
    final limit = speechTimeLimit(text, _rate);
    final clock = Stopwatch()..start();
    final startedBefore = _started;
    try {
      await speak(text).timeout(limit);
    } catch (_) {
      // Süre aşıldı veya TTS hatası: aşağıda yine durum beklenir.
    }
    const poll = Duration(milliseconds: 50);
    while (_started == startedBefore && clock.elapsed < startGrace) {
      await Future<void>.delayed(poll);
    }
    while (_finished < _started && clock.elapsed < limit) {
      await Future<void>.delayed(poll);
    }
    await Future<void>.delayed(echoTail);
  }

  /// Konuşma hızını [minRate]–[maxRate] arasına sınırlayıp uygular.
  Future<void> setRate(double rate) async {
    _rate = rate.clamp(minRate, maxRate).toDouble();
    await _flutterTts.setSpeechRate(_rate);
  }

  Future<void> stop() async {
    await _flutterTts.stop();
    _markAllFinished();
    isSpeaking.value = false;
  }
}

/// [text]'in [rate] hızında en fazla ne kadar süreceği (cömert tahmin).
/// Türkçe TTS normal hızda (0.5) saniyede ~12 karakter okur; hız yarıya
/// inince süre iki katına çıkar.
Duration speechTimeLimit(String text, double rate) {
  final charsPerSecond = 10 * (rate / TtsService.defaultRate);
  final seconds = 3 + text.length / charsPerSecond;
  return Duration(milliseconds: (seconds * 1000).ceil());
}
