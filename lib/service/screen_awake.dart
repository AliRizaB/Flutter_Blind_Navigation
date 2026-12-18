import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Yolculuk sürerken ekranın kapanmasını engeller.
///
/// Android'de NFC kartları yalnızca ekran açık (ve kilit açık) iken okunur;
/// ekran kendiliğinden kapanırsa kullanıcı sıradaki kartı okutamaz ve
/// nedenini anlayamaz. `wakelock_plus` Android ve iOS'ta çalışır.
///
/// Testlerde [set] değiştirilerek istenen durum kaydedilir.
abstract class ScreenAwake {
  static Future<void> Function(bool on) set = _setDefault;

  @visibleForTesting
  static void reset() => set = _setDefault;

  static Future<void> _setDefault(bool on) async {
    try {
      await WakelockPlus.toggle(enable: on);
    } catch (_) {
      // Desteklenmiyorsa ekran sistem ayarına göre kapanır.
    }
  }
}
