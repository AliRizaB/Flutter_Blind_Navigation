import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'package:flutter_blind_navigation/service/tts_service.dart';

/// Platform kanalına gitmeyen sahte TTS motoru. [onSpeak], `speak`
/// çağrılınca başlama/bitiş bildirimlerini zamanlar; `speak`'in ne zaman
/// döneceğini de o belirler (gerçek cihazdaki farklı motorlar gibi).
class _Engine extends FlutterTts {
  Future<void> Function(_Engine engine)? onSpeak;

  @override
  Future<dynamic> speak(String text, {bool focus = false}) async {
    await onSpeak?.call(this);
    return 1;
  }

  @override
  Future<dynamic> stop() async => 1;

  void started() => startHandler?.call();
  void completed() => completionHandler?.call();
  void cancelled() => cancelHandler?.call();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Engine engine;
  late TtsService tts;
  final events = <String>[];

  setUp(() {
    events.clear();
    engine = _Engine();
    tts = TtsService(engine: engine)..attachHandlers();
  });

  void at(int ms, void Function() action, String name) {
    unawaited(
      Future<void>.delayed(Duration(milliseconds: ms), () {
        events.add(name);
        action();
      }),
    );
  }

  Future<Duration> timed(Future<void> Function() body) async {
    final clock = Stopwatch()..start();
    await body();
    return clock.elapsed;
  }

  test('speak konuşma başlamadan dönse de bitişi beklenir (telefondaki '
      'asansör sorusu hatası)', () async {
    engine.onSpeak = (e) async {
      at(200, e.started, 'başladı');
      at(900, e.completed, 'bitti');
    };

    final elapsed = await timed(() async {
      await tts.speakAndWait('Asansör: Zemin kat sağ asansör.');
      events.add('mikrofon açılabilir');
    });

    expect(events, ['başladı', 'bitti', 'mikrofon açılabilir']);
    expect(
      elapsed,
      greaterThanOrEqualTo(
        const Duration(milliseconds: 900) + TtsService.echoTail,
      ),
    );
  });

  test('speak bitene kadar bekleyen motorda gereksiz gecikme olmaz', () async {
    engine.onSpeak = (e) async {
      e.started();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      e.completed();
    };

    final elapsed = await timed(() => tts.speakAndWait('Dinliyorum.'));

    expect(elapsed, lessThan(TtsService.startGrace));
  });

  test(
    'başlama bildirimi hiç gelmezse en çok başlama payı kadar beklenir',
    () async {
      final elapsed = await timed(() => tts.speakAndWait('Dinliyorum.'));

      expect(elapsed, greaterThanOrEqualTo(TtsService.startGrace));
      expect(
        elapsed,
        lessThan(
          TtsService.startGrace +
              TtsService.echoTail +
              const Duration(milliseconds: 700),
        ),
      );
    },
  );

  test('önceki konuşmanın iptal bildirimi hiç gelmese de sonraki soru '
      'takılmaz', () async {
    // İlk konuşma başladı ama yarıda kesildi; motor iptal bildirmedi.
    engine.onSpeak = (e) async => e.started();
    await tts.speak('Konumunuz: Sağ giriş.');

    engine.onSpeak = (e) async {
      at(100, e.started, 'başladı');
      at(500, e.completed, 'bitti');
    };
    final elapsed = await timed(() => tts.speakAndWait('Doğru mu?'));

    expect(events, ['başladı', 'bitti']);
    expect(elapsed, lessThan(const Duration(milliseconds: 2000)));
  });

  test('önceki konuşmanın geç gelen iptali yeni konuşmayı bitmiş '
      'göstermez', () async {
    engine.onSpeak = (e) async => e.started();
    await tts.speak('Konumunuz: Sağ giriş.');

    engine.onSpeak = (e) async {
      at(50, e.cancelled, 'eski iptal');
      at(200, e.started, 'başladı');
      at(800, e.completed, 'bitti');
    };
    await tts.speakAndWait('Kat değiştirmek için 2 seçenek var.');
    events.add('mikrofon açılabilir');

    expect(events, ['eski iptal', 'başladı', 'bitti', 'mikrofon açılabilir']);
  });
}
