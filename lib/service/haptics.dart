import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Kullanıcıya ekrana bakmadan geri bildirim veren titreşim desenleri.
enum HapticCue {
  /// Kayıtlı bir etiket okundu: tek titreşim.
  tagKnown,

  /// Kayıtlı olmayan etiket okundu: iki kısa titreşim.
  tagUnknown,

  /// Mikrofon açıldı, konuşabilirsiniz.
  listening,
}

/// Titreşim çalıcı. Testlerde [play] değiştirilerek hangi desenin
/// çalındığı kaydedilir.
///
/// Not: Flutter'ın [HapticFeedback] çağrıları Android'de sistemin
/// "Dokunma geri bildirimi / titreşim" ayarına uyar; ayar kapalıysa
/// titreşim hissedilmez.
abstract class Haptics {
  static Future<void> Function(HapticCue cue) play = _playDefault;

  @visibleForTesting
  static void reset() => play = _playDefault;

  static Future<void> _playDefault(HapticCue cue) async {
    try {
      switch (cue) {
        case HapticCue.tagKnown:
          await HapticFeedback.heavyImpact();
        case HapticCue.tagUnknown:
          await HapticFeedback.heavyImpact();
          await Future<void>.delayed(const Duration(milliseconds: 180));
          await HapticFeedback.heavyImpact();
        case HapticCue.listening:
          await HapticFeedback.mediumImpact();
      }
    } catch (_) {
      // Titreşim desteklenmiyorsa sessizce geçilir.
    }
  }
}
