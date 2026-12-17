import 'package:flutter_tts/flutter_tts.dart';
import 'package:get/get.dart';

class TtsService extends GetxService {
  final FlutterTts _flutterTts = FlutterTts();
  final RxBool isSpeaking = false.obs;

  /// Varsayılan konuşma hızı (flutter_tts ölçeği 0.0–1.0).
  static const defaultRate = 0.5;
  static const minRate = 0.25;
  static const maxRate = 0.8;

  double _rate = defaultRate;
  double get rate => _rate;

  Future<TtsService> init() async {
    await _flutterTts.setLanguage("tr-TR");

    await _flutterTts.setSpeechRate(_rate);
    await _flutterTts.setVolume(1.0);
    await _flutterTts.setPitch(1.0);

    // Wait until speech is finished default is false
    await _flutterTts.awaitSpeakCompletion(true);

    // tracking Speech Progress
    _flutterTts.setStartHandler(
      () => isSpeaking.value = true,
    ); // If speaking is true
    _flutterTts.setCompletionHandler(
      () => isSpeaking.value = false,
    ); // If completed speaking then it is not speaking
    _flutterTts.setCancelHandler(() => isSpeaking.value = false); // Cancelled
    _flutterTts.setErrorHandler(
      (_) => isSpeaking.value = false,
    ); // When error occurs speaking is false

    return this;
  }

  Future<void> speak(String text) async {
    if (text.trim().isEmpty) return;
    await _flutterTts.stop();
    await _flutterTts.speak(text);
  }

  /// Hoparlörün son hecesi ve yankısı mikrofona girmesin diye konuşma
  /// bittikten sonra beklenen süre.
  static const echoTail = Duration(milliseconds: 500);

  /// [text]'i seslendirir ve ses gerçekten bitene kadar bekler; ardından
  /// [echoTail] kadar daha bekler. Sonrasında mikrofon açılacaksa kullanılır:
  /// uygulama kendi sesini komut olarak duymasın.
  ///
  /// Uzun metinler (asansör/merdiven seçimi, yavaş konuşma) eski sabit
  /// 8 sn sınırını aşıyordu ve mikrofon konuşma sürerken açılıyordu. Sınır
  /// artık metnin uzunluğuna ve konuşma hızına göre hesaplanır; bazı TTS
  /// motorları `speak`'ten erken döndüğü için [isSpeaking] de beklenir.
  Future<void> speakAndWait(String text) async {
    if (text.trim().isEmpty) return;
    final limit = speechTimeLimit(text, _rate);
    final clock = Stopwatch()..start();
    try {
      await speak(text).timeout(limit);
    } catch (_) {
      // Süre aşıldı veya TTS hatası: aşağıda yine durum beklenir.
    }
    while (isSpeaking.value && clock.elapsed < limit) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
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
