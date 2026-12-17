import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/service/tts_service.dart';

void main() {
  group('speechTimeLimit', () {
    test('uzun metin eski 8 sn sınırını aşar', () {
      final long = 'a' * 150;
      expect(
        speechTimeLimit(long, TtsService.defaultRate),
        greaterThan(const Duration(seconds: 8)),
      );
    });

    test('yavaş konuşmada süre uzar', () {
      const text = 'Hedef: Toplantı Odası 1. Doğru mu? Evet veya hayır deyin.';
      expect(
        speechTimeLimit(text, TtsService.minRate),
        greaterThan(speechTimeLimit(text, TtsService.defaultRate)),
      );
    });
  });
}
