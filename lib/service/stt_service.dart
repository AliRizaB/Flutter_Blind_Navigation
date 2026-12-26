import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:get/get.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Bir dinleme oturumunun nihai (kısmi olmayan) tanıma sonucu.
@immutable
class SttFinalResult {
  /// Her dinleme oturumunda artan numara; aynı oturumun sonucunu iki kez
  /// işlememek için kullanılır.
  final int sessionId;
  final String text;

  /// Tanıyıcının diğer tahminleri (en olasıdan başlayarak; [text] hariç).
  /// En iyi tahmin bir komut veya yer adı değilse bunlar denenir.
  final List<String> alternatives;

  const SttFinalResult(
    this.sessionId,
    this.text, [
    this.alternatives = const [],
  ]);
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

  /// Bir dinleme oturumu hiçbir söz tanınmadan bittiğinde artar (sessizlik,
  /// eşleşme yok, tanıma hatası veya boş nihai sonuç). Uygulamanın kendisi
  /// mikrofonu kapattıysa artmaz. Kullanıcıya "duyamadım" demek için.
  final RxInt noSpeechCount = 0.obs;

  /// Tanıma dili; [setLanguage] cihazdaki yerellerden seçer.
  String _localeId = 'tr_TR';
  List<LocaleName> _locales = const [];
  int _sessionId = 0;
  bool _finalDelivered = false;

  /// Oturum sürüyor mu (sonuç, hata veya kapatma ile biter)?
  bool _sessionOpen = false;

  /// Sonuçsuz "done"/hata geldikten sonra nihai sonucun gecikerek gelmesi
  /// için beklenen süre. Eklenti Android'de konuşma bittikten sonra bir
  /// zamanlayıcıyla "done" gönderir; nihai metin bundan sonra gelebilir.
  @visibleForTesting
  Duration noSpeechGrace = const Duration(seconds: 2);
  Timer? _noSpeechTimer;

  /// Oturumdaki son boş olmayan kısmi sonuç; nihai sonuç eksik gelirse
  /// yerine kullanılır (bkz. [pickFinalText]).
  String _lastPartial = '';

  Future<SttService> init() async {
    isAvaliable.value = await _speech.initialize(
      onStatus: (status) {
        statusMessage.value = status;
        isListening.value = _speech.isListening;
        handleStatus(status);
      },
      onError: (error) {
        statusMessage.value = "Hata: ${error.errorMsg}";
        isListening.value = false;
        handleError(error.errorMsg);
      },
    );

    if (isAvaliable.value) {
      _locales = await _speech.locales();
      await setLanguage(L10n.language);
      statusMessage.value = 'Hazır ($_localeId)';
    } else {
      statusMessage.value = "STT kullanılamıyor";
    }

    return this;
  }

  /// Şu anki tanıma yereli (ör. `tr_TR`).
  String get localeId => _localeId;

  /// Son [setLanguage]'de dil cihazın tanıma listesinde var mıydı? Liste
  /// boşsa ya da dil yoksa `false`; yine de dilin yereli denenir (bazı
  /// telefonlar listeyi eksik verir).
  final RxBool languageListed = true.obs;

  /// Testlerde cihazın tanıma dili listesi.
  @visibleForTesting
  set deviceLocales(List<LocaleName> locales) => _locales = locales;

  /// Tanıma dilini uygulama diliyle eşler: önce tam yerel ([AppLanguage
  /// .sttLocale], ör. tr_TR), sonra aynı dilin başka bir yereli (ör. en_GB).
  /// Cihaz listesinde yoksa yine dilin kendi yereli kullanılır; önceden eski
  /// yerel kalıyordu ve İngilizceye geçince tanıma Türkçe sürüyordu.
  Future<void> setLanguage(AppLanguage language) async {
    String norm(String id) => id.toLowerCase().replaceAll('-', '_');
    final exact = _locales.firstWhereOrNull(
      (l) => norm(l.localeId) == norm(language.sttLocale),
    );
    final sameLanguage = _locales.firstWhereOrNull(
      (l) => norm(l.localeId).split('_').first == language.code,
    );
    final match = exact ?? sameLanguage;
    languageListed.value = match != null;
    _localeId = match?.localeId ?? language.sttLocale;
    if (match == null) {
      debugPrint(
        '[STT] ${language.sttLocale} cihazın tanıma listesinde yok; '
        'yine de deneniyor.',
      );
    }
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
        localeId: _localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
      ),
      onResult: (result) => handleResult(
        result.recognizedWords,
        isFinal: result.finalResult,
        alternatives: [for (final a in result.alternates) a.recognizedWords],
      ),
    );
    isListening.value = true;
  }

  /// Yeni bir dinleme oturumu açar: metni temizler, nihai sonuç hakkını
  /// sıfırlar.
  @visibleForTesting
  void beginSession() {
    _sessionId++;
    _noSpeechTimer?.cancel();
    _noSpeechTimer = null;
    _finalDelivered = false;
    _sessionOpen = true;
    _lastPartial = '';
    recognizedText.value = '';
  }

  /// Tanıma sonucunu işler. Kısmi sonuç yalnızca [recognizedText]'i
  /// günceller; nihai sonuç oturum başına bir kez [finalResult]'a yazılır
  /// (eklenti aynı nihai sonucu iki kez bildirse bile).
  @visibleForTesting
  void handleResult(
    String words, {
    required bool isFinal,
    List<String> alternatives = const [],
  }) {
    if (!isFinal) {
      recognizedText.value = words;
      if (words.trim().isNotEmpty) _lastPartial = words;
      if (kDebugMode) debugPrint('[STT] Kısmi: "$words"');
      return;
    }
    if (_finalDelivered) {
      recognizedText.value = words;
      return;
    }
    _finalDelivered = true;
    _noSpeechTimer?.cancel();
    _noSpeechTimer = null;
    final open = _sessionOpen;
    _sessionOpen = false;
    final text = pickFinalText(words, _lastPartial);
    if (!hasWords(text)) {
      recognizedText.value = '';
      // Uygulama mikrofonu kendisi kapattıysa "duyamadım" denmez.
      if (open) _reportNoSpeech('boş sonuç');
      return;
    }
    if (kDebugMode && text != words) {
      debugPrint('[STT] Nihai eksik geldi: "$words" → kısmi kullanıldı');
    }
    recognizedText.value = text;
    final others = <String>[];
    for (final a in alternatives) {
      final t = a.trim();
      if (hasWords(t) &&
          t.toLowerCase() != text.trim().toLowerCase() &&
          !others.any((o) => o.toLowerCase() == t.toLowerCase())) {
        others.add(t);
      }
    }
    if (kDebugMode && others.isNotEmpty) {
      debugPrint('[STT] Diğer tahminler: $others');
    }
    finalResult.value = SttFinalResult(_sessionId, text, others);
  }

  /// Eklentinin durum bildirimi. Sonuç gelmeden `done` geldiyse oturum
  /// sonuçsuz bitmiş olabilir; kısa bir süre geç gelen sonuç beklenir.
  @visibleForTesting
  void handleStatus(String status) {
    if (status == SpeechToText.doneStatus) _maybeNoSpeech('oturum bitti');
  }

  /// Tanıma hatası (ör. `error_no_match`, `error_speech_timeout`). Bazı
  /// cihazlar sonuçtan hemen önce/sonra da hata bildirir; bu yüzden karar
  /// için kısa bir süre beklenir.
  @visibleForTesting
  void handleError(String message) => _maybeNoSpeech(message);

  void _maybeNoSpeech(String reason) {
    if (!_sessionOpen || _finalDelivered || _noSpeechTimer != null) return;
    final session = _sessionId;
    _noSpeechTimer = Timer(noSpeechGrace, () {
      _noSpeechTimer = null;
      if (session != _sessionId || !_sessionOpen || _finalDelivered) return;
      if (hasWords(_lastPartial)) {
        // Nihai sonuç hiç gelmedi ama konuşma duyulmuştu: kısmi sonuç
        // kullanılır.
        if (kDebugMode) debugPrint('[STT] Nihai gelmedi; kısmi kullanıldı');
        handleResult(_lastPartial, isFinal: true);
        return;
      }
      _sessionOpen = false;
      _reportNoSpeech(reason);
    });
  }

  void _reportNoSpeech(String reason) {
    if (kDebugMode) debugPrint('[STT] Hiçbir şey anlaşılmadı ($reason)');
    noSpeechCount.value++;
  }

  /// Mikrofonu kapatır. Uygulama kapattığı için oturum "duyulamadı"
  /// sayılmaz.
  Future<void> stopListening() async {
    _sessionOpen = false;
    _noSpeechTimer?.cancel();
    _noSpeechTimer = null;
    if (_speech.isListening) {
      await _speech.stop();
      isListening.value = false;
    }
  }

  @override
  void onClose() {
    _noSpeechTimer?.cancel();
    _speech.cancel();
    super.onClose();
  }
}

/// Metinde harf veya rakam var mı (yalnızca boşluk/noktalama değil)?
bool hasWords(String text) =>
    RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(text);

/// Nihai sonucu seçer. Bazı Android cihazlarda Google tanıma, cümle
/// ortasında kısa bir duraksama olunca nihai sonuçta yalnızca son parçayı
/// ("lütfen") veya boş metin gönderir; ekranda görünen kısmi sonuç ise
/// cümlenin tamamıdır. Bu durumda kısmi sonuç kullanılır.
@visibleForTesting
String pickFinalText(String finalText, String lastPartial) {
  String norm(String t) =>
      t.toLowerCase().replaceAll(RegExp(r'[.,!?;:]'), '').trim();
  final f = norm(finalText);
  final p = norm(lastPartial);
  if (p.isEmpty) return finalText;
  if (f.isEmpty) return lastPartial;
  if (p.length > f.length && p.endsWith(f)) return lastPartial;
  return finalText;
}
