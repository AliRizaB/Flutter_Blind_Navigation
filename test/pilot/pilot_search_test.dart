import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';

import '../support/pilot_fixture.dart';

/// Pilot verisinde oda sahibi adı veya oda koduyla arama. Adlar çizimdeki
/// gibi "P122 Dr. Öğr. Üyesi Mustafa Koç'un odası" biçimindedir.
void main() {
  late List<NavigationNode> nodes;

  setUp(() async {
    nodes = await NodeRepository(await openPilotDatabase()).findAll();
  });

  String? single(String spoken) => switch (matchDestination(spoken, nodes)) {
    DestinationFound(:final node) => node.key,
    _ => null,
  };

  Set<String?> candidates(String spoken) =>
      switch (matchDestination(spoken, nodes)) {
        DestinationAmbiguous(:final candidates) => {
          for (final c in candidates) c.key,
        },
        _ => const {},
      };

  const singles = {
    'Mustafa Koç': 'Z_P122',
    'Mustafa': 'Z_P122',
    "Mustafa Koç'un odasına gitmek istiyorum": 'Z_P122',
    'P122': 'Z_P122',
    '122': 'Z_P122',
    'pe 122': 'Z_P122',
    'Metin Dinçer': 'Z_P101',
    'Oğuzhan Arı': 'P104',
    'Burak Arslan': 'P104',
    'Faruk Dursun': 'P114',
    'Emrullah Tan': 'Z_P111',
    'Ahmet Karakiraz': 'Z_P118',
    'Rasheed': 'Z_P110',
    'P204': 'P204',
    'Sol giriş': 'Z_SOL_GIRIS',
    // Oda kodu + kişi adı birlikte.
    'P114 Faruk Dursun': 'P114',
    // Kodu benzer odalar (P101/P104, P110/P111/P114/P118) karışmaz:
    // rakamlı sözcükler birebir eşleşir.
    'P104': 'P104',
    '104': 'P104',
    'P114': 'P114',
    'P111': 'Z_P111',
  };
  for (final MapEntry(key: spoken, value: key) in singles.entries) {
    test('"$spoken" → $key', () => expect(single(spoken), key));
  }

  test('oda kodu tek başına söylenince onay sorulmaz; kişi adıyla sorulur', () {
    for (final spoken in ['P122', '122', 'pe 122', 'P104', '104']) {
      final found = matchDestination(spoken, nodes) as DestinationFound;
      expect(found.exact, isTrue, reason: spoken);
    }
    final byName = matchDestination('Mustafa Koç', nodes) as DestinationFound;
    expect(byName.exact, isFalse);
  });

  test('ortak unvanlar belirsizdir', () {
    expect(candidates('Arş. Gör.'), {'P104', 'Z_P111'});
    expect(candidates('Dr. Öğr. Üyesi').length, greaterThan(2));
    expect(candidates('Doç. Dr.').length, greaterThan(2));
  });

  // v12 (saha geri bildirimi): "sağ girişe" denince sağ giriş merdiveni ve
  // asansör de soruluyordu. Asansör/merdiven yalnızca adıyla anılınca aday;
  // eşit puanda adının bütün sözcükleri söylenen yer seçilir.
  for (final spoken in [
    'Sağ giriş',
    'sağ girişe',
    'sağ girişe gitmek istiyorum',
  ]) {
    test('"$spoken" → Z_SAG_GIRIS (merdiven ve asansör sorulmaz)', () {
      expect(single(spoken), 'Z_SAG_GIRIS');
    });
  }

  test('"sol girişe" → Z_SOL_GIRIS', () {
    expect(single('sol girişe'), 'Z_SOL_GIRIS');
  });

  test('"asansör" denince yalnızca asansörler aday', () {
    expect(candidates('asansör'), {'Z_SAG_ASANSOR', 'K1_SAG_ASANSOR'});
  });

  test('"merdiven" dört merdiven noktasıyla belirsizdir', () {
    expect(candidates('merdiven'), {
      'Z_SAG_ORTA_MERDIVEN',
      'Z_SOL_GIRIS_MERDIVEN',
      'K1_SAG_ORTA_MERDIVEN',
      'K1_SOL_GIRIS_MERDIVEN',
    });
  });

  test('"sol merdiven" bugün beş adayla belirsiz (bkz. rapor)', () {
    // Bütün sözcükler ortak ("sol", "merdiven"): ayırt edici sözcük yok.
    // Daha iyi bir kural önerildi ama uygulanmadı; davranış sabitlensin.
    expect(candidates('sol merdiven'), {
      'Z_SOL_GIRIS',
      'Z_SAG_ORTA_MERDIVEN',
      'Z_SOL_GIRIS_MERDIVEN',
      'K1_SAG_ORTA_MERDIVEN',
      'K1_SOL_GIRIS_MERDIVEN',
    });
  });

  group('kısa okunuş (belirsizlikte)', () {
    test('oda kodu ve kişi adları, unvansız', () {
      expect(
        shortPlaceName(
          'P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak Arslan odası',
        ),
        'P104 (Oğuzhan Arı ve Burak Arslan)',
      );
      expect(
        shortPlaceName("P122 Dr. Öğr. Üyesi Mustafa Koç'un odası"),
        'P122 (Mustafa Koç)',
      );
      expect(
        shortPlaceName('P110 Dr. Öğr. Üyesi S.M. Rasheed Jahangir odası'),
        'P110 (S.M. Rasheed Jahangir)',
      );
    });

    test('kişi adı veya oda kodu olmayan adlar değişmez', () {
      expect(shortPlaceName('P204'), 'P204');
      expect(shortPlaceName('P211 kapısı'), 'P211 kapısı');
      expect(shortPlaceName('P101 köşesi'), 'P101 köşesi');
      expect(shortPlaceName('Sol giriş'), 'Sol giriş');
      expect(
        shortPlaceName('Kat 1 sağ giriş merdiveni'),
        'Kat 1 sağ giriş merdiveni',
      );
    });

    test('belirsizlik okunuşu kısa adları kullanır; ekranda tam ad', () {
      final names = [
        for (final key in ['P104', 'Z_P111'])
          nodes.singleWhere((n) => n.key == key).name,
      ];
      expect(
        l10n.ambiguousSpoken('Arş. Gör.', names),
        '"Arş. Gör." için 2 yer bulundu: P104 (Oğuzhan Arı ve Burak '
        'Arslan); P111 (Emre Erol ve Emrullah Tan). Oda kodunu ya da '
        'kişinin adını söyleyin.',
      );
      expect(
        l10n.ambiguous('Arş. Gör.', names),
        contains('P104 Arş. Gör. Oğuzhan Arı odası'),
      );
    });
  });
}
