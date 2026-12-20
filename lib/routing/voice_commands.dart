import 'package:flutter_blind_navigation/routing/destination_matcher.dart';

/// Hedef dışında söylenebilen sesli komutlar.
sealed class VoiceCommand {
  const VoiceCommand();
}

/// "Tekrar et", "anlamadım bir daha söyler misin": son anonsu tekrarla.
class RepeatCommand extends VoiceCommand {
  const RepeatCommand();
}

/// "Neredeyim?", "Burası neresi?": konum ve sıradaki adım.
class WhereAmICommand extends VoiceCommand {
  const WhereAmICommand();
}

/// "Ne kadar kaldı?", "Kaç metre kaldı?": hedefe kalan mesafe.
class RemainingCommand extends VoiceCommand {
  const RemainingCommand();
}

/// "Hangi odalar var?", "Nereler var?": kayıtlı yerleri say.
class ListPlacesCommand extends VoiceCommand {
  const ListPlacesCommand();
}

/// "Kayboldum", "Yolumu kaybettim": son bilinen konum, bulunulan adım ve
/// en yakın kartlı noktalar.
class LostCommand extends VoiceCommand {
  const LostCommand();
}

/// "Adım bul", "Adımımı ölç": iki deneme kartı arasında adım uzunluğu
/// ölçümü.
class StepCalibrationCommand extends VoiceCommand {
  const StepCalibrationCommand();
}

/// "Test iptal", "Testi bırak", "Cancel test": süren adım ölçmesini bırakır.
class CancelTestCommand extends VoiceCommand {
  const CancelTestCommand();
}

/// "Tüm yolu söyle", "Yolun tamamını oku": rotanın bütün adımları.
class FullRouteCommand extends VoiceCommand {
  const FullRouteCommand();
}

/// "Talimat", "Talimatı baştan söyle": rotanın talimatlarını baştan, her
/// seferinde tek adım okur.
class StepByStepCommand extends VoiceCommand {
  const StepByStepCommand();
}

/// "Tamam", "Sonraki", "Devam et": bir sonraki talimat.
class NextStepCommand extends VoiceCommand {
  const NextStepCommand();
}

/// "Önceki adım": bir önceki talimat.
class PreviousStepCommand extends VoiceCommand {
  const PreviousStepCommand();
}

/// Konuşma hızı: -1 yavaş, 0 normal, +1 hızlı.
class SpeechRateCommand extends VoiceCommand {
  final int change;

  const SpeechRateCommand(this.change);
}

/// "Adımım 65 santim": adım uzunluğu (metre). Sayı anlaşılmadıysa `null`.
class StepLengthCommand extends VoiceCommand {
  final double? meters;

  const StepLengthCommand(this.meters);
}

List<String> _words(String text) => joinNumberWords(
  normalizePlaceName(text)
      .split(' ')
      .where((w) => w.isNotEmpty)
      // Türkçe küçültme İngilizce "I"yı "ı" yapar ("Where am I",
      // "Instructions"). Türkçe komut sözcüklerinin hiçbiri "ı" ile
      // başlamaz; baştaki "ı" "i" sayılır.
      .map((w) => w.startsWith('ı') ? 'i${w.substring(1)}' : w)
      .toList(),
);

bool _any(List<String> words, bool Function(String) test) => words.any(test);

/// [text] bir komutsa onu döndürür; hedef cümlesiyse `null`.
///
/// Komutlar hedeften önce denenir. "Tekrar" içeren cümle aynı zamanda bir
/// yer adı söylüyorsa çağıran taraf hedefe öncelik verir.
///
/// Türkçe ve İngilizce komutlar her dilde tanınır ("where am i", "next",
/// "repeat"...): uygulama dili değişince kullanıcı komutları yeniden
/// öğrenmek zorunda kalmaz.
VoiceCommand? parseVoiceCommand(String text) {
  final w = _words(text);
  if (w.isEmpty) return null;

  // "Test iptal": adım ölçmesinden önce denenir ("adım testi" ölçmeyi
  // başlatır, "test iptal" bırakır).
  if (_any(w, (x) => x == 'test' || x == 'testi' || x.startsWith('ölçme')) &&
      _any(
        w,
        (x) =>
            x == 'iptal' ||
            x.startsWith('bırak') ||
            x.startsWith('vazgeç') ||
            x == 'cancel' ||
            x == 'stop',
      )) {
    return const CancelTestCommand();
  }
  if (_any(w, (x) => x.startsWith('neredeyim')) ||
      (w.contains('burası') && _any(w, (x) => x.startsWith('neresi'))) ||
      _any(w, (x) => x == 'konumum' || x == 'konumumu') ||
      _has(w, 'where am i')) {
    return const WhereAmICommand();
  }
  if (_any(w, (x) => x.startsWith('kayboldu') || x.startsWith('kaybett')) ||
      w.contains('lost')) {
    return const LostCommand();
  }
  if (_any(w, (x) => x == 'kaldı' || x == 'kalan' || x == 'kaldı mı') ||
      _has(w, 'how far') ||
      w.contains('remaining')) {
    return const RemainingCommand();
  }
  if (_any(
        w,
        (x) => const {
          'odalar',
          'yerler',
          'hedefler',
          'nereler',
          'places',
          'rooms',
          'destinations',
        }.contains(x),
      ) ||
      (w.contains('hangi') &&
          _any(w, (x) => x.startsWith('oda') || x.startsWith('yer')))) {
    return const ListPlacesCommand();
  }
  // "Sonraki adım" içinde "adım" geçer; adım uzunluğundan ve "tüm
  // yolu"ndan önce denenir.
  if (_any(w, (x) => x.startsWith('talimat') || x == 'instructions')) {
    return const StepByStepCommand();
  }
  if (_any(w, (x) => x.startsWith('sonraki') || x == 'next') ||
      (w.length <= 3 &&
          _any(
            w,
            (x) =>
                const {'tamam', 'devam', 'okay', 'ok', 'continue'}.contains(x),
          ))) {
    return const NextStepCommand();
  }
  if (_any(w, (x) => x.startsWith('önceki') || x == 'previous')) {
    return const PreviousStepCommand();
  }
  if ((_any(
            w,
            (x) => const {'tüm', 'bütün', 'tamamı', 'tamamını'}.contains(x),
          ) &&
          _any(w, (x) => x.startsWith('yol') || x.startsWith('rota'))) ||
      _has(w, 'whole route') ||
      _has(w, 'full route')) {
    return const FullRouteCommand();
  }
  if (_any(w, (x) => x.startsWith('yavaş') || x == 'slower')) {
    return const SpeechRateCommand(-1);
  }
  if (_any(
    w,
    (x) => x.startsWith('hızlı') || x.startsWith('hızlan') || x == 'faster',
  )) {
    return const SpeechRateCommand(1);
  }
  if (w.contains('normal') &&
      _any(
        w,
        (x) =>
            x.startsWith('konuş') ||
            x.startsWith('hız') ||
            x == 'speed' ||
            x == 'speech',
      )) {
    return const SpeechRateCommand(0);
  }
  final stepWord = _any(w, (x) => x.startsWith('adım') || x.startsWith('step'));
  if (stepWord &&
      _any(
        w,
        (x) =>
            x.startsWith('bul') ||
            x.startsWith('ölç') ||
            x.startsWith('hesapla') ||
            x == 'testi' ||
            x == 'test' ||
            x == 'find' ||
            x == 'measure',
      )) {
    return const StepCalibrationCommand();
  }
  if (stepWord) {
    final number = w.map(int.tryParse).whereType<int>().firstOrNull;
    // Santim olarak söylenir (65 → 0,65 m); makul aralık 30–120 cm.
    final meters = number != null && number >= 30 && number <= 120
        ? number / 100
        : null;
    return StepLengthCommand(meters);
  }
  if (isRepeatCommand(text) || _any(w, (x) => x == 'repeat' || x == 'again')) {
    return const RepeatCommand();
  }
  return null;
}

/// [w] art arda [phrase] sözcüklerini içeriyor mu ("where am i")?
bool _has(List<String> w, String phrase) =>
    ' ${w.join(' ')} '.contains(' $phrase ');

/// Onay sorusuna verilen cevap: `true` evet, `false` hayır, `null` ikisi
/// de değil (yeni bir istek olarak işlenir).
bool? parseYesNo(String text) {
  final w = _words(text);
  const yes = {
    'evet',
    'tamam',
    'doğru',
    'olur',
    'aynen',
    'onaylıyorum',
    'he',
    'yes',
    'yeah',
    'yep',
    'okay',
    'ok',
    'correct',
    'right',
  };
  const no = {
    'hayır',
    'yok',
    'iptal',
    'yanlış',
    'değil',
    'istemiyorum',
    'vazgeç',
    'no',
    'nope',
    'not',
    'cancel',
    'wrong',
  };
  final saysNo = w.any(no.contains);
  final saysYes = w.any(yes.contains);
  if (saysNo) return false;
  if (saysYes) return true;
  return null;
}
