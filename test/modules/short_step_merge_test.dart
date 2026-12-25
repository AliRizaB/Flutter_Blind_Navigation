import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kısa talimatların (≤ 5 adım) sonrakiyle tek adımda birleşmesi ve adım
/// okunuşu.
void main() {
  const len = HomeController.defaultStepLength; // 0,65 m

  group('isShortStep', () {
    test('söylenen adım sayısı 5 ve altıysa kısadır', () {
      expect(isShortStep(2.5, len), isTrue); // 4 adım
      expect(isShortStep(3.25, len), isTrue); // 5 adım
      expect(isShortStep(3.6, len), isFalse); // 6 adım
      expect(isShortStep(4.5, len), isFalse); // 7 adım
    });

    test('sınır kullanıcının adım uzunluğuna göre değişir', () {
      expect(isShortStep(3.6, 0.8), isTrue); // 5 adım
      expect(isShortStep(3.6, 0.5), isFalse); // 7 adım
    });
  });

  group('stepGroupEnd', () {
    test('uzun talimat tek başına okunur', () {
      expect(stepGroupEnd(3, 0, meters: [4.5, 2.5, 13.8]), 0);
    });

    test('kısa talimat sonrakine eklenir; art arda kısalar zincirlenir', () {
      expect(stepGroupEnd(3, 1, meters: [4.5, 2.5, 13.8]), 2);
      expect(stepGroupEnd(4, 0, meters: [2, 3, 10, 2]), 2);
    });

    test('kart noktasına varan talimat grubu bitirir', () {
      expect(stepGroupEnd(4, 1, cardStep: 1, meters: [9, 2, 9, 9]), 1);
      expect(stepGroupEnd(4, 0, cardStep: 1, meters: [2, 2, 9, 9]), 1);
    });

    test('son talimatta durulur; mesafe yoksa birleştirilmez', () {
      expect(stepGroupEnd(2, 1, meters: [9, 1]), 1);
      expect(stepGroupEnd(3, 0), 0);
    });

    // v9: asansöre/merdivene varan adım ve merdiven talimatı her zaman ayrı
    // onay bekler; önlerindeki kısa adımla birleşmez.
    test('ayrı talimat (asansör/merdiven) birleşmez ve öncekini durdurur', () {
      // Önceden 1. (kısa) talimat asansöre varan 2. ile birlikte okunurdu.
      expect(stepGroupEnd(3, 0, meters: [9, 2, 9]), 0);
      expect(stepGroupEnd(3, 1, meters: [9, 2, 9]), 2);
      expect(stepGroupEnd(3, 1, meters: [9, 2, 9], standalone: {2}), 1);
      // Kısa da olsa merdivene varan adım tek başına okunur.
      expect(stepGroupEnd(3, 1, meters: [9, 2, 0], standalone: {1, 2}), 1);
      expect(stepGroupEnd(3, 2, meters: [9, 2, 0], standalone: {1, 2}), 2);
    });

  });

  // v12: kısa talimatlar rota kurulurken tek adımda birleşir; adım ekranında
  // bir "Sonraki" basışı her zaman bir adımdır.
  group('mergeShortSteps', () {
    test('kısa talimat sonrakiyle tek adım olur; sayılar yeniden sıralanır', () {
      final m = mergeShortSteps(
        ['1. A.', '2. B.', '3. C.', '4. D.'],
        meters: [9, 2, 9, 9],
        cardStep: 2,
      );
      expect(m.lines, ['A.', 'B. C.', 'D.']);
      expect(m.meters, [9, 11, 9]);
      expect(m.cardStep, 1);
    });

    test('asansör/merdiven adımları hiçbir adımla birleşmez', () {
      final m = mergeShortSteps(
        ['A.', 'B.', 'Asansöre binin.', 'İnin.'],
        meters: [9, 2, 0, 0],
        standalone: {1, 2, 3},
      );
      expect(m.lines, ['A.', 'B.', 'Asansöre binin.', 'İnin.']);
      expect(m.standalone, {1, 2, 3});
    });

    test('sınır 0 ise birleştirme kapalıdır', () {
      final m = mergeShortSteps(
        ['A.', 'B.', 'C.'],
        meters: [2, 2, 2],
        maxShortSteps: 0,
      );
      expect(m.lines, hasLength(3));
    });
  });

  group('stepSpeech', () {
    const steps = ['1. A.', '2. B.', '3. C.'];

    test('adım numarasız okunur; ilk adım "tamam" ipucuyla biter', () {
      final s = stepSpeech(steps, 0);
      expect(s.text, 'A. ${l10n.stepByStepHint}');
      expect(s.waitsOk, isTrue);
    });

    test('son adımda "son adım" denmez; kat değiştirmede son söz eklenir', () {
      final last = stepSpeech(steps, 2);
      expect(last.text, 'C.');
      expect(last.waitsOk, isFalse);
      final stairs = stepSpeech(steps, 2, finalPrompt: 'Sonraki adıma geçin.');
      expect(stairs.text, 'C. Sonraki adıma geçin.');
      expect(stairs.waitsOk, isTrue);
    });

    test('adım ekranı açıkken "tamam" ipucu okunmaz', () {
      final first = stepSpeech(steps, 0, panel: true);
      expect(first.text, 'A.');
      expect(first.waitsOk, isTrue, reason: 'düğmeyle ilerlenir');
    });

    test('kart noktasında kart istenir ve onay beklenmez', () {
      final s = stepSpeech(steps, 1, cardStep: 1);
      expect(s.text, 'B. ${l10n.continueHint}');
      expect(s.waitsOk, isFalse);
    });

    test('tek adımlı rotada adım ekranında ipucu okunmaz', () {
      expect(stepSpeech(['1. A.'], 0, panel: true).text, 'A.');
      expect(stepSpeech(['1. A.'], 0).text, 'A. ${l10n.repeatHint}');
    });
  });
}
