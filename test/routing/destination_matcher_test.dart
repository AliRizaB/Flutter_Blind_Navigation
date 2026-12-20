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

    group('oda kodu (pilot: P104, P204)', () {
      final rooms = [
        NavigationNode(id: 10, name: 'P104', kind: NodeKind.room),
        NavigationNode(id: 11, name: 'P204', kind: NodeKind.room),
        NavigationNode(
          id: 12,
          name: 'P104 kapısı hizası',
          kind: NodeKind.waypoint,
        ),
      ];

      for (final spoken in [
        'P104',
        'p 104',
        'pe 104',
        "P104'e",
        "P 104'e gitmek istiyorum",
        '104',
        '104 numaralı oda',
      ]) {
        test('"$spoken" → P104 (ara nokta seçilmez)', () {
          final match = matchDestination(spoken, rooms);
          expect((match as DestinationFound).node.id, 10);
        });
      }

      test('"P114 kapısı hizası" gibi ara nokta adları hedef olamaz', () {
        expect(
          matchDestination('P104 kapısı hizası', [rooms.last]),
          isA<DestinationNotFound>(),
        );
      });

      test('"de 104" harf adı sayılmaz ama sayı yine eşleşir', () {
        final match = matchDestination('de 204', rooms);
        expect((match as DestinationFound).node.id, 11);
      });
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

  // v9: uygulamanın söylediği adlarda unvanlar okunmaz.
  group('unvansız ad', () {
    test('oda kodu olmayan adlarda unvanlar atlanır', () {
      expect(
        shortPlaceName("Profesör Ali Veli'nin Odası"),
        "Ali Veli'nin Odası",
      );
      expect(
        shortPlaceName('Prof. Dr. Ayşe Yılmaz Laboratuvarı'),
        'Ayşe Yılmaz Laboratuvarı',
      );
      expect(withoutTitles('Doç. Dr. Öğr. Üyesi Can Ak'), 'Can Ak');
    });

    test('oda kodlu adlar kısa adla okunur (değişmedi)', () {
      expect(
        shortPlaceName(
          'P114 Dr. Öğr. Üyesi Alpaslan Kibar odası, Doç. Dr. Faruk '
          'Dursun odası',
        ),
        'P114 (Alpaslan Kibar ve Faruk Dursun)',
      );
    });

    test('unvansız adlar ve son sözcük değişmez', () {
      expect(shortPlaceName('Toplantı Odası 1'), 'Toplantı Odası 1');
      expect(shortPlaceName('103'), '103 numaralı oda');
      expect(withoutTitles('Nöbetçi Doktor'), 'Nöbetçi Doktor');
    });

    test('eşleştirme unvanla da çalışır (veri değişmez)', () {
      final nodes = [_node(1, "Profesör Ali Veli'nin Odası")];
      expect(
        matchDestination('profesörün odası', nodes),
        isA<DestinationFound>(),
      );
      expect(matchDestination('Ali Veli', nodes), isA<DestinationFound>());
    });
  });
}
