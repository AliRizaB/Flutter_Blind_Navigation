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
