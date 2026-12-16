import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';
import 'package:flutter_blind_navigation/service/nfc_service.dart';

import '../support/real_cards.dart';

void main() {
  group('NFC UID biçimi (gerçek kartlar)', () {
    test('7 baytlık kartlar veritabanındaki biçimle aynı yazılır', () {
      expect(formatNfcUid(cardABytes), cardAUid);
      expect(formatNfcUid(cardBBytes), cardBUid);
    });

    test('4 baytlık kart da aynı biçimde yazılır', () {
      expect(formatNfcUid(cardCBytes), cardCUid);
    });

    test('tek haneli baytlar sıfırla doldurulur, harfler büyük olur', () {
      expect(formatNfcUid([0x04, 0x0a, 0x00, 0xff]), '04:0A:00:FF');
    });

    test('boş UID boş metin verir', () {
      expect(formatNfcUid([]), '');
    });
  });

  // tool/field_seed.json git'e eklenmez (yerel saha verisi); dosyası
  // olmayan makinede bu grup atlanır.
  final seedFile = File('tool/field_seed.json');
  group(
    'tool/field_seed.json test haritasıyla aynı',
    skip: !seedFile.existsSync()
        ? "tool/field_seed.json yok (yerel dosya, git'e eklenmez)"
        : false,
    () {
      late FieldSeed seed;

      setUpAll(() {
        final raw = jsonDecode(File('tool/field_seed.json').readAsStringSync());
        seed = FieldSeed.fromValues(Map<String, String>.from(raw as Map))!;
      });

      test('üç kart, adları ve UID\'leri birebir', () {
        expect(
          [for (final n in seed.nodes) (n.uid, n.name)],
          [(cardAUid, roomAName), (cardBUid, roomBName), (cardCUid, roomCName)],
        );
      });

      test('bağlantılar iki yönlü ve test verisiyle aynı', () {
        final fixture = realCardTables()[DBConstants.connectionTable]!;
        expect(
          [
            for (final e in seed.edges)
              (
                e.from + 1,
                e.to + 1,
                e.distanceMeters,
                e.direction.dbValue,
                e.doorSide?.dbValue,
              ),
          ],
          [
            for (final r in fixture)
              (
                r[DBConstants.startNodeId],
                r[DBConstants.destinationNodeId],
                r[DBConstants.distanceMeters],
                r[DBConstants.direction],
                r[DBConstants.doorSide],
              ),
          ],
        );
      });
    },
  );
}
