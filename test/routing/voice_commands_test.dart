import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/routing/voice_commands.dart';

void main() {
  group('parseVoiceCommand', () {
    void expectCommand<T extends VoiceCommand>(String text) {
      test('"$text" → $T', () {
        expect(parseVoiceCommand(text), isA<T>());
      });
    }

    for (final t in [
      'Neredeyim?',
      'Ben neredeyim',
      'Burası neresi',
      'Konumum ne',
    ]) {
      expectCommand<WhereAmICommand>(t);
    }
    for (final t in [
      'Ne kadar kaldı?',
      'Kaç metre kaldı',
      'Kalan yol ne kadar',
    ]) {
      expectCommand<RemainingCommand>(t);
    }
    for (final t in [
      'Hangi odalar var?',
      'Nereler var',
      'Hangi yerlere gidebilirim',
    ]) {
      expectCommand<ListPlacesCommand>(t);
    }
    for (final t in [
      'Tüm yolu söyle',
      'Yolun tamamını oku',
      'Bütün rotayı söyle',
    ]) {
      expectCommand<FullRouteCommand>(t);
    }
    for (final t in ['Tekrar et', 'anlamadım bir daha tekrar eder misin']) {
      expectCommand<RepeatCommand>(t);
    }

    for (final t in ['Talimat', 'talimatı baştan söyle', 'Talimatları oku']) {
      expectCommand<StepByStepCommand>(t);
    }
    for (final t in [
      'Tamam',
      'tamam.',
      'Sonraki',
      'Sonraki adım',
      'devam et',
      'sonrakini söyle',
    ]) {
      expectCommand<NextStepCommand>(t);
    }
    for (final t in ['Önceki adım', 'öncekini söyle']) {
      expectCommand<PreviousStepCommand>(t);
    }

    test('"adım" tek başınaysa yine adım uzunluğu', () {
      expect(parseVoiceCommand('adımım 70 santim'), isA<StepLengthCommand>());
    });

    test('konuşma hızı', () {
      expect(
        (parseVoiceCommand('Daha yavaş konuş') as SpeechRateCommand).change,
        -1,
      );
      expect(
        (parseVoiceCommand('Daha hızlı konuş') as SpeechRateCommand).change,
        1,
      );
      expect(
        (parseVoiceCommand('Normal hızda konuş') as SpeechRateCommand).change,
        0,
      );
    });

    test('adım uzunluğu santimden metreye; yazıyla sayı da olur', () {
      expect(
        (parseVoiceCommand('Adımım 65 santim') as StepLengthCommand).meters,
        0.65,
      );
      expect(
        (parseVoiceCommand('adım uzunluğum yetmiş santim') as StepLengthCommand)
            .meters,
        0.7,
      );
      // Makul aralık dışı veya sayı yok → null (nasıl söyleneceği anlatılır).
      expect(
        (parseVoiceCommand('adımım 5') as StepLengthCommand).meters,
        isNull,
      );
      expect(
        (parseVoiceCommand('adım uzunluğum') as StepLengthCommand).meters,
        isNull,
      );
    });

    for (final t in [
      'Toplantı odasına gitmek istiyorum',
      '103',
      'Ali Veli',
      'Acaba toplantı odası nerede',
      '',
    ]) {
      test('"$t" komut değil (hedef)', () {
        expect(parseVoiceCommand(t), isNull);
      });
    }
  });

  group('parseYesNo', () {
    for (final t in ['Evet', 'evet evet', 'Tamam', 'Doğru', 'olur']) {
      test('"$t" → evet', () => expect(parseYesNo(t), isTrue));
    }
    for (final t in ['Hayır', 'yok', 'İptal', 'yanlış', 'hayır istemiyorum']) {
      test('"$t" → hayır', () => expect(parseYesNo(t), isFalse));
    }
    for (final t in ['103', 'Toplantı odası', '']) {
      test('"$t" → ikisi de değil', () => expect(parseYesNo(t), isNull));
    }
  });
}
