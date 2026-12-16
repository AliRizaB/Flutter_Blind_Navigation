import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';

NavigationNode _node(int id, String name) =>
    NavigationNode(id: id, name: name, nfcId: 'test-$id');

void main() {
  group('normalizePlaceName', () {
    for (final (input, expected) in [
      ('  Kütüphane  ', 'kütüphane'),
      ('Koridor    A', 'koridor a'),
      ('IŞIK LABORATUVARI', 'ışık laboratuvarı'),
      ('İDARİ OFİS', 'idari ofis'),
      ('ÇAY OCAĞI', 'çay ocağı'),
      ('kütüphane.', 'kütüphane'),
      ('Kantin?!', 'kantin'),
      ('\tGiriş\n', 'giriş'),
    ]) {
      test('"$input" → "$expected"', () {
        expect(normalizePlaceName(input), expected);
      });
    }
  });

  group('matchDestination', () {
    final nodes = [
      _node(1, 'Giriş'),
      _node(2, 'Işık Laboratuvarı'),
      _node(3, 'Tuvalet'),
      _node(4, 'tuvalet '),
    ];

    test('Türkçe büyük/küçük harf ve boşluk farkıyla tek eşleşme', () {
      final match = matchDestination('  ışık   LABORATUVARI. ', nodes);

      expect(match, isA<DestinationFound>());
      expect((match as DestinationFound).node.id, 2);
    });

    test('İ/i dönüşümü: "GİRİŞ" → Giriş', () {
      final match = matchDestination('GİRİŞ', nodes);
      expect((match as DestinationFound).node.id, 1);
    });

    test('aynı ada sahip düğümler belirsizdir, hiçbiri seçilmez', () {
      final match = matchDestination('TUVALET', nodes);

      expect(match, isA<DestinationAmbiguous>());
      expect((match as DestinationAmbiguous).candidates.map((n) => n.id), [
        3,
        4,
      ]);
    });

    test('tam ad eşleşmesi "exact", cümle içinden eşleşme değil', () {
      expect(
        (matchDestination('Giriş', nodes) as DestinationFound).exact,
        isTrue,
      );
      expect(
        (matchDestination('girişe gitmek istiyorum', nodes) as DestinationFound)
            .exact,
        isFalse,
      );
    });

    test('kayıtlı olmayan ad bulunamaz', () {
      expect(matchDestination('Kantin', nodes), isA<DestinationNotFound>());
    });

    test('cümle içinde ekli geçen ad eşleşir', () {
      final match = matchDestination('girişe gitmek istiyorum', nodes);
      expect((match as DestinationFound).node.id, 1);
    });

    test('adın bir kısmı yeterli: "laboratuvar" → Işık Laboratuvarı', () {
      final match = matchDestination('laboratuvara', nodes);
      expect((match as DestinationFound).node.id, 2);
    });

    test('tam ad eşleşmesi kısmi eşleşmeden önce gelir', () {
      final rooms = [_node(1, 'Toplantı Odası'), _node(2, 'Toplantı Odası 2')];
      final match = matchDestination('toplantı odası', rooms);
      expect((match as DestinationFound).node.id, 1);
    });

    test('kısa sözcükler yanlış eşleşmez ("ka" ≠ Kantin)', () {
      expect(
        matchDestination('ka', [_node(1, 'Kantin')]),
        isA<DestinationNotFound>(),
      );
    });

    test('boş veya yalnızca noktalama içeren metin', () {
      expect(matchDestination('   ', nodes), isA<DestinationEmpty>());
      expect(matchDestination(' . ', nodes), isA<DestinationEmpty>());
    });
  });

  group('joinNumberWords', () {
    for (final (words, expected) in [
      (['yüz', 'üç'], ['103']),
      (['iki', 'yüz', 'on', 'bir'], ['211']),
      (['bin', 'iki'], ['1002']),
      (['oda', 'bir'], ['oda', '1']),
      (['kat', 'iki', 'oda', 'beş'], ['kat', '2', 'oda', '5']),
      (['kütüphane'], ['kütüphane']),
      // Ekli sayılar
      (['toplantı', 'odası', 'ikiye'], ['toplantı', 'odası', '2']),
      (['yüz', 'üçe'], ['103']),
      (['dörde'], ['4']),
      (['bire'], ['1']),
      // Belirteç "bir" sayı değildir; sonda veya dolgudan önce sayıdır.
      (['bir', 'daha'], ['bir', 'daha']),
      (['bir', 'odaya'], ['bir', 'odaya']),
      (['odası', 'bir', 'gitmek'], ['odası', '1', 'gitmek']),
      (['yüz', 'bir', 'odası'], ['101', 'odası']),
    ]) {
      test('$words → $expected', () {
        expect(joinNumberWords(words), expected);
      });
    }
  });

  group('spokenPlaceName', () {
    test('yalnızca sayı olan ad "numaralı oda" olur', () {
      expect(spokenPlaceName('103'), '103 numaralı oda');
      expect(spokenPlaceName(' 7 '), '7 numaralı oda');
    });

    test('diğer adlar değişmez', () {
      expect(spokenPlaceName('Toplantı Odası 1'), 'Toplantı Odası 1');
      expect(spokenPlaceName('B-103'), 'B-103');
    });
  });
}
