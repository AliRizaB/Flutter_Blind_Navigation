import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Bir dinleme oturumunun nihai (kısmi olmayan) tanıma sonucu.
@immutable
class SttFinalResult {
  /// Her dinleme oturumunda artan numara; aynı oturumun sonucunu iki kez
  /// işlememek için kullanılır.
  final int sessionId;
  final String text;

  const SttFinalResult(this.sessionId, this.text);
}

class SttService extends GetxService {
  final SpeechToText _speech = SpeechToText();

  final RxBool isAvaliable = false.obs;
  final RxBool isListening = false.obs;

  /// Kısmi sonuçlar dahil, ekranda gösterilecek anlık metin.
  final RxString recognizedText = ''.obs;

  /// Yalnızca nihai sonuçlar. Her oturumda en fazla bir kez yazılır;
  /// kısmi sonuçlar bu alanı değiştirmez.
  final Rxn<SttFinalResult> finalResult = Rxn<SttFinalResult>();
  final RxString statusMessage = 'Başlatılamadı'.obs;

  String _turkishLocaleId = 'tr_TR';
  int _sessionId = 0;
  bool _finalDelivered = false;

  Future<SttService> init() async {
    isAvaliable.value = await _speech.initialize(
      onStatus: (status) {
        statusMessage.value = status;
        isListening.value = _speech.isListening;
      },
      onError: (error) {
        statusMessage.value = "Hata: ${error.errorMsg}";
        isListening.value = false;
      },
    );

    if (isAvaliable.value) {
      final locales = await _speech.locales();
      final trLocale = locales.firstWhereOrNull(
        (l) => l.localeId.toLowerCase().startsWith('tr'),
      );

      if (trLocale != null) {
        _turkishLocaleId = trLocale.localeId;
      }
      statusMessage.value = 'Hazır ($_turkishLocaleId)';
    } else {
      statusMessage.value = "STT kullanılamıyor";
    }

    return this;
  }

  Future<void> toggleListening() async {
    if (!isAvaliable.value) return;

    if (_speech.isListening) {
      await stopListening();
      return;
    }

    beginSession();
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        listenMode: ListenMode.confirmation,
        cancelOnError: true,
        partialResults: true,
        autoPunctuation: true,
        enableHapticFeedback: true,
        localeId: _turkishLocaleId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
      ),
      onResult: (result) =>
          handleResult(result.recognizedWords, isFinal: result.finalResult),
    );
    isListening.value = true;
  }

  /// Yeni bir dinleme oturumu açar: metni temizler, nihai sonuç hakkını
  /// sıfırlar.
  @visibleForTesting
  void beginSession() {
    _sessionId++;
    _finalDelivered = false;
    recognizedText.value = '';
  }

  /// Tanıma sonucunu işler. Kısmi sonuç yalnızca [recognizedText]'i
  /// günceller; nihai sonuç oturum başına bir kez [finalResult]'a yazılır
  /// (eklenti aynı nihai sonucu iki kez bildirse bile).
  @visibleForTesting
  void handleResult(String words, {required bool isFinal}) {
    recognizedText.value = words;
    if (!isFinal || _finalDelivered) return;
    _finalDelivered = true;
    finalResult.value = SttFinalResult(_sessionId, words);
  }

  Future<void> stopListening() async {
    if (_speech.isListening) {
      await _speech.stop();
      isListening.value = false;
    }
  }

  @override
  void onClose() {
    _speech.cancel();
    super.onClose();
  }
}
