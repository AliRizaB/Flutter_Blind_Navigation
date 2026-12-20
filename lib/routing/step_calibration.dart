import 'package:flutter_blind_navigation/routing/destination_matcher.dart';

/// "Adım bul": kullanıcı iki deneme kartı arasındaki bilinen mesafeyi
/// yürüyüp adımlarını sayar; adım uzunluğu = mesafe / adım sayısı.
///
/// Deneme kartları gezinme grafiğinde değildir (hedef olarak söylenmesinler,
/// yer listesinde çıkmasınlar diye); UID'leri ve aralarındaki mesafe ayar
/// tablosunda tutulur. Gerçek kartlar yokken geliştirici menüsündeki
/// düğmeler okumayı taklit eder.
abstract final class StepCalibration {
  /// Gerçek kart eşleştirilene kadar kullanılan yer tutucu UID'ler.
  static const defaultStartUid = 'TEST-1';
  static const defaultEndUid = 'TEST-2';

  /// Varsayılan mesafe. 2 m'de (≈3 adım) bir adımlık sayma hatası sonucu
  /// %30 değiştirir; 10 m'de (≈15 adım) yaklaşık %7.
  static const defaultDistanceMeters = 10.0;

  /// Geliştirici menüsünde seçilebilen mesafeler.
  static const distanceChoices = [2.0, 5.0, 10.0, 15.0];

  /// Kabul edilen adım uzunluğu (santim); "adımım 65 santim" komutuyla aynı.
  static const minCm = 30;
  static const maxCm = 120;
}

/// "On beş", "15 adım", "galiba 10", "fifteen steps" → sayı. Sayı yoksa
/// `null`.
int? parseStepCount(String text) {
  final words = joinNumberWords(
    normalizePlaceName(text).split(' ').where((w) => w.isNotEmpty).toList(),
  );
  for (final w in words) {
    final n = int.tryParse(w);
    if (n != null && n > 0) return n;
  }
  return _englishNumber(words);
}

const _englishOnes = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, //
  'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, 'eleven': 11, 'twelve': 12,
  'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16,
  'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
};
const _englishTens = {
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, //
  'seventy': 70, 'eighty': 80, 'ninety': 90,
};

/// İngilizce sayı sözcükleri ("twenty five", "twenty-five" → 25). Ses
/// tanıma çoğunlukla rakam verir; bu yalnızca yedektir.
int? _englishNumber(List<String> words) {
  final parts = words.expand((w) => w.split('-')).toList();
  for (var i = 0; i < parts.length; i++) {
    final tens = _englishTens[parts[i]];
    if (tens != null) {
      final next = i + 1 < parts.length ? _englishOnes[parts[i + 1]] : null;
      return tens + (next != null && next < 10 ? next : 0);
    }
    final ones = _englishOnes[parts[i]];
    if (ones != null) return ones;
  }
  return null;
}

/// [meters] mesafede [steps] adım → adım uzunluğu (metre). Makul aralığın
/// (30–120 cm) dışındaysa `null`.
double? calibratedStepLength(double meters, int steps) {
  if (steps <= 0) return null;
  final length = meters / steps;
  final cm = (length * 100).round();
  if (cm < StepCalibration.minCm || cm > StepCalibration.maxCm) return null;
  return length;
}
