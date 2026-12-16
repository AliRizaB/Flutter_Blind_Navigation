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

    test('kayıtlı olmayan ad bulunamaz', () {
      expect(matchDestination('Kantin', nodes), isA<DestinationNotFound>());
    });

    test('cümle içinde geçen ad ilk sürümde eşleşmez', () {
      expect(
        matchDestination('girişe gitmek istiyorum', nodes),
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
}
