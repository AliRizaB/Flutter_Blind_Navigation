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

    test('boş veya yalnızca noktalama içeren metin', () {
      expect(matchDestination('   ', nodes), isA<DestinationEmpty>());
      expect(matchDestination(' . ', nodes), isA<DestinationEmpty>());
    });
  });
}
