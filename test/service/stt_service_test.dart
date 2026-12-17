import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/service/stt_service.dart';

import '../support/real_cards.dart';

/// Gerçek mikrofon açılmaz: speech_to_text eklentisinin vereceği sonuçlar
/// [SttService.handleResult] ile doğrudan verilir.
void main() {
  late SttService stt;

  setUp(() => stt = SttService());

  group('Ses tanıma sonuç işleme', () {
    test('kısmi sonuçlar ekrana yazılır ama nihai sonuç üretmez', () {
      stt.beginSession();
      stt.handleResult('yüz', isFinal: false);
      expect(stt.recognizedText.value, 'yüz');
      stt.handleResult('yüz bir', isFinal: false);
      expect(stt.recognizedText.value, 'yüz bir');
      expect(stt.finalResult.value, isNull);
    });

    test('nihai sonuç oturum numarasıyla bir kez yazılır', () {
      stt.beginSession();
      stt.handleResult('101', isFinal: false);
      stt.handleResult('101', isFinal: true);

      final first = stt.finalResult.value!;
      expect(first.text, '101');

      // Eklenti aynı nihai sonucu ikinci kez bildirse bile değişmez.
      stt.handleResult('102', isFinal: true);
      expect(stt.finalResult.value, same(first));
      expect(stt.recognizedText.value, '102');
    });

    test('yeni oturum metni temizler ve yeni numara verir', () {
      stt.beginSession();
      stt.handleResult('101', isFinal: true);
      final firstSession = stt.finalResult.value!.sessionId;

      stt.beginSession();
      expect(stt.recognizedText.value, isEmpty);
      stt.handleResult('102', isFinal: true);

      expect(stt.finalResult.value!.text, '102');
      expect(stt.finalResult.value!.sessionId, greaterThan(firstSession));
    });

    test(
      'nihai sonuç yalnızca son parça gelirse tam kısmi sonuç kullanılır',
      () {
        stt.beginSession();
        stt.handleResult("Ali Veli'nin odasına", isFinal: false);
        stt.handleResult(
          "Ali Veli'nin odasına gitmek istiyorum lütfen",
          isFinal: false,
        );
        stt.handleResult(' lütfen', isFinal: true);

        expect(
          stt.finalResult.value!.text,
          "Ali Veli'nin odasına gitmek istiyorum lütfen",
        );
        expect(stt.recognizedText.value, stt.finalResult.value!.text);
      },
    );

    test('nihai sonuç boş gelirse son kısmi sonuç kullanılır', () {
      stt.beginSession();
      stt.handleResult('toplantı odasına', isFinal: false);
      stt.handleResult('', isFinal: true);
      expect(stt.finalResult.value!.text, 'toplantı odasına');
    });

    group('hiçbir şey anlaşılmadı', () {
      const grace = Duration(milliseconds: 20);
      Future<void> waitGrace() =>
          Future<void>.delayed(grace + const Duration(milliseconds: 20));

      setUp(() => stt.noSpeechGrace = grace);

      test('boş veya yalnızca noktalama nihai sonuç: sonuç yok, bildirim '
          'var', () {
        stt.beginSession();
        stt.handleResult(' . ', isFinal: true);
        expect(stt.finalResult.value, isNull);
        expect(stt.noSpeechCount.value, 1);
      });

      test('sonuç gelmeden "done" veya hata: bekleme sonunda bir kez '
          'bildirilir', () async {
        stt.beginSession();
        stt.handleError('error_no_match');
        stt.handleStatus('done');
        expect(stt.noSpeechCount.value, 0, reason: 'önce geç sonuç beklenir');
        await waitGrace();
        expect(stt.noSpeechCount.value, 1);

        stt.beginSession();
        stt.handleStatus('done');
        await waitGrace();
        expect(stt.noSpeechCount.value, 2);
      });

      test('telefonda görülen: "done" nihai sonuçtan ÖNCE gelir; sonuç '
          'işlenir, "duyamadım" denmez', () async {
        stt.beginSession();
        stt.handleStatus('done'); // Eklentinin "doneNoResult"u.
        stt.handleResult('kütüphane', isFinal: true);
        await waitGrace();
        expect(stt.finalResult.value!.text, 'kütüphane');
        expect(stt.noSpeechCount.value, 0);
      });

      test('nihai hiç gelmez ama kısmi duyulduysa kısmi kullanılır', () async {
        stt.beginSession();
        stt.handleResult('kütüp', isFinal: false);
        stt.handleError('error_client');
        await waitGrace();
        expect(stt.finalResult.value!.text, 'kütüp');
        expect(stt.noSpeechCount.value, 0);
      });

      test('sonuç geldiyse "done" bildirim yapmaz', () async {
        stt.beginSession();
        stt.handleResult('kütüphane', isFinal: true);
        stt.handleStatus('done');
        stt.handleError('error_client'); // Sonuçtan sonra gelen hata.
        await waitGrace();
        expect(stt.noSpeechCount.value, 0);
      });

      test('mikrofonu uygulama kapattıysa bildirim yok', () async {
        stt.beginSession();
        stt.handleStatus('done');
        await stt.stopListening();
        stt.handleResult('', isFinal: true);
        await waitGrace();
        expect(stt.noSpeechCount.value, 0);
      });

      test('yeni oturum eski oturumun beklemesini iptal eder', () async {
        stt.beginSession();
        stt.handleStatus('done');
        stt.beginSession();
        await waitGrace();
        expect(stt.noSpeechCount.value, 0);
      });

      test('diğer tahminler: boşlar ve tekrarlar atılır', () {
        stt.beginSession();
        stt.handleResult(
          'Kütüphane',
          isFinal: true,
          alternatives: ['kütüphane', ' . ', 'kötü hane', 'Kötü hane'],
        );
        expect(stt.finalResult.value!.alternatives, ['kötü hane']);
      });
    });

    group('pickFinalText', () {
      for (final (fin, partial, expected) in [
        ('Kütüphane.', 'kütüp', 'Kütüphane.'), // normal: nihai daha tam
        ('toplantı odası', 'toplantı odası', 'toplantı odası'),
        (' lütfen', 'odaya gidelim lütfen', 'odaya gidelim lütfen'),
        ('103', 'yüz üç', '103'), // farklı yazım: nihaiye güvenilir
        ('', '', ''),
      ]) {
        test('"$fin" + kısmi "$partial" → "$expected"', () {
          expect(pickFinalText(fin, partial), expected);
        });
      }
    });

    test('mikrofon izni/servis yoksa dinleme başlamaz', () async {
      stt.isAvaliable.value = false;
      await stt.toggleListening();
      expect(stt.isListening.value, isFalse);
      expect(stt.finalResult.value, isNull);
    });
  });

  group('Tanınan metin → kart adı eşleştirme', () {
    final rooms = [
      NavigationNode(id: roomAId, name: roomAName, nfcId: cardAUid),
      NavigationNode(id: roomBId, name: roomBName, nfcId: cardBUid),
      NavigationNode(id: roomCId, name: roomCName, nfcId: cardCUid),
    ];

    // Google Türkçe tanımanın yazabileceği biçimler: tam ad, adın bir
    // kısmı, ekli hâl, cümle içinde, sayı rakamla ya da yazıyla.
    for (final (spoken, id) in [
      ("Profesör Ali Veli'nin Odası", roomAId),
      ('Ali Veli', roomAId),
      ('ali veli.', roomAId),
      ("Ali Veli'nin odası", roomAId),
      ('Ali Veliye gitmek istiyorum', roomAId),
      ('profesör', roomAId),
      ('Toplantı Odası 1', roomBId),
      ('toplantı odası bir', roomBId),
      ('toplantı odasına', roomBId),
      ('Beni toplantı odasına götür', roomBId),
      ('toplantı', roomBId),
      ('103', roomCId),
      ('103.', roomCId),
      ('yüz üç', roomCId),
      ('103 numaralı oda', roomCId),
      ('103 nolu oda', roomCId),
      ("103'e gitmek istiyorum", roomCId),
      // Cümle içinde: adla ilgisiz sözcükler yok sayılır.
      ("Ali Veli'nin odasına gitmek istiyorum", roomAId),
      ('Ali Velinin odasına gitmek istiyorum.', roomAId),
      ("Ali Veli nin odasına gitmek istiyorum", roomAId),
      ('Ben Ali Veli hocanın odasına gitmek istiyorum', roomAId),
      ('Profesörün odası nerede acaba', roomAId),
      ('Toplantı odasına gitmek istiyorum', roomBId),
      ('Ben toplantı odasına gitmek istiyorum', roomBId),
      ('Toplantı odasına nasıl giderim?', roomBId),
      ('Acaba toplantı odası nerede', roomBId),
      ('Toplantı odası bire gitmek istiyorum', roomBId),
      ('103 numaralı odaya gitmek istiyorum', roomCId),
      ('Yüz üç numaralı odaya götürür müsün', roomCId),
      // Telefonda gerçekten duyulan (Google "toplantı"yı ikiye böldü).
      ('top bulantı odasına gitmek istiyorum lütfen', roomBId),
      ('toplantımız gitmek istiyorum', roomBId),
    ]) {
      test('"$spoken" → ${rooms[id - 1].name}', () {
        final match = matchDestination(spoken, rooms);
        expect(match, isA<DestinationFound>());
        expect((match as DestinationFound).node.id, id);
      });
    }

    test('yalnızca "oda" denirse tüm odalar adaydır (belirsiz)', () {
      final match = matchDestination('oda', rooms);
      expect(match, isA<DestinationAmbiguous>());
      expect((match as DestinationAmbiguous).candidates, hasLength(3));
    });

    test('"bir daha" sayı 1 sayılmaz (Toplantı Odası 1 seçilmez)', () {
      expect(
        matchDestination('anlamadım bir daha tekrar eder misin', rooms),
        isA<DestinationNotFound>(),
      );
    });

    test('yalnızca ortak sözcükle tek oda seçilmez ("odaya gitmek '
        'istiyorum" → belirsiz)', () {
      expect(
        matchDestination('odaya gitmek istiyorum', rooms),
        isA<DestinationAmbiguous>(),
      );
    });

    test('iki hoca "Ali" ile belirsiz, tam adla bulunur', () {
      final more = [
        ...rooms,
        NavigationNode(id: 9, name: "Doçent Ali Kaya'nın Odası", nfcId: 'x'),
      ];
      expect(
        matchDestination('Ali hocaya gitmek istiyorum', more),
        isA<DestinationAmbiguous>(),
      );
      final match = matchDestination('Ali Kaya odasına gitmek istiyorum', more);
      expect((match as DestinationFound).node.id, 9);
    });

    for (final spoken in [
      'Toplantı Odası 2',
      'Toplantı odası ikiye gitmek istiyorum',
      '10',
      'Mehmet Hoca',
      'kantin',
      'Kantine gitmek istiyorum',
    ]) {
      test('"$spoken" eşleşmez', () {
        expect(matchDestination(spoken, rooms), isA<DestinationNotFound>());
      });
    }

    test('yalnızca noktalama veya dolgu sözcüğü gelirse hedef boş', () {
      expect(matchDestination(' . ', rooms), isA<DestinationEmpty>());
      expect(
        matchDestination('gitmek istiyorum', rooms),
        isA<DestinationEmpty>(),
      );
    });
  });

  group('"Tekrar et" komutu', () {
    for (final spoken in [
      'Tekrar et',
      'tekrar et.',
      'Tekrarla',
      'Yolu tekrar et',
      'Tekrar',
      'Bir daha söyle',
      'Lütfen tekrar söyle',
      // Telefonda gerçekten duyulan:
      'anlamadım bir daha tekrar eder misin',
      'Tekrar eder misin',
      'Bir daha söyler misin?',
      'Anlamadım',
      'Duyamadım, lütfen',
    ]) {
      test('"$spoken" komuttur', () => expect(isRepeatCommand(spoken), isTrue));
    }

    for (final spoken in [
      'Toplantı odası',
      'bir',
      'yolu',
      '103',
      '',
      'Bir odaya gitmek istiyorum',
    ]) {
      test('"$spoken" komut değildir', () {
        expect(isRepeatCommand(spoken), isFalse);
      });
    }
  });
}
