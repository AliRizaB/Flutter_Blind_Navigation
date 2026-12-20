import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// Kısa talimatların (≤ 5 adım) onay beklenmeden sonrakiyle birlikte
/// okunması.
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

    test('"önceki" ayrı talimatları ayrı grup sayar', () {
      // Gruplar: [0], [1], [2]
      expect(
        previousStepGroupStart(3, 2, meters: [9, 2, 0], standalone: {2}),
        1,
      );
    });
  });

  group('previousStepGroupStart', () {
    test('bir önceki grubun ilk talimatına döner', () {
      // Gruplar: [0], [1, 2], [3]
      const m = [9.0, 2.0, 9.0, 9.0];
      expect(previousStepGroupStart(4, 3, meters: m), 1);
      expect(previousStepGroupStart(4, 1, meters: m), 0);
    });
  });

  group('stepSpeech', () {
    const steps = ['1. A.', '2. B.', '3. C.', '4. D.'];

    test('kısa talimat sonrakiyle birlikte okunur ve onay beklenir', () {
      final s = stepSpeech(steps, 1, meters: [9, 2, 9, 9]);
      expect(s.text, '2. adım: B. 3. adım: C.');
      expect(s.end, 2);
      expect(s.waitsOk, isTrue);
    });

    test('ilk grup "tamam" ipucuyla, son grup "son adım" ile biter', () {
      final first = stepSpeech(steps, 0, meters: [2, 9, 9, 2]);
      expect(first.text, '1. adım: A. 2. adım: B. ${l10n.stepByStepHint}');
      final last = stepSpeech(steps, 2, meters: [2, 9, 2, 9]);
      expect(last.text, '3. adım: C. 4. adım: D. ${l10n.lastStep}');
      expect(last.waitsOk, isFalse);
    });

    test('adım ekranı açıkken "tamam" ipucu okunmaz', () {
      final first = stepSpeech(steps, 0, meters: [2, 9, 9, 2], panel: true);
      expect(first.text, '1. adım: A. 2. adım: B.');
      expect(first.waitsOk, isTrue, reason: 'düğmeyle ilerlenir');
    });

    test('kart noktasında durulur ve onay beklenmez', () {
      final s = stepSpeech(steps, 0, cardStep: 1, meters: [2, 2, 9, 9]);
      expect(s.text, '1. adım: A. 2. adım: B. ${l10n.continueHint}');
      expect(s.waitsOk, isFalse);
    });
  });
}
