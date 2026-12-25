import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';

import '../support/pilot_fixture.dart';

/// Pilot verisinde oda sahibi adı veya oda koduyla arama. Adlar çizimdeki
/// gibi "P122 Mustafa Koç ve Bahadır Aktaş'ın odası" biçimindedir.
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

  // Yeni harita (batı/doğu): odaların anahtarı artık oda kodu (Z_P122 →
  // P122). Adlarda unvan yok (yalnızca P104'te var).
  const singles = {
    'Mustafa Koç': 'P122',
    'Mustafa': 'P122',
    "Mustafa Koç'un odasına gitmek istiyorum": 'P122',
    'Bahadır Aktaş': 'P122',
    'P122': 'P122',
    '122': 'P122',
    'pe 122': 'P122',
    'Metin Dinçer': 'P101',
    'Oğuzhan Arı': 'P104',
    'Burak Arslan': 'P104',
    'Faruk Dursun': 'P114',
    'Emre Erol': 'P111',
    'Emrullah Tan': 'P111',
    'Samet Güner': 'P112',
    'Kazım Mert': 'P115',
    'Ahmet Karakiraz': 'P118',
    'Rasheed': 'P110',
    'Rasheed Jahangir': 'P110',
    'Yunus Emre Turan': 'P102',
    'Gökçen Turan': 'P118',
    'P202': 'P202',
    'Doğu giriş': 'Z_DOGU_GIRIS',
    // Oda kodu + kişi adı birlikte.
    'P114 Faruk Dursun': 'P114',
    // Kodu benzer odalar (P101/P104, P110/P111/P114/P118) karışmaz:
    // rakamlı sözcükler birebir eşleşir.
    'P104': 'P104',
    '104': 'P104',
    'P114': 'P114',
    'P111': 'P111',
  };
  for (final MapEntry(key: spoken, value: key) in singles.entries) {
    test('"$spoken" → $key', () => expect(single(spoken), key));
  }

  // Bütün oda kodları (zemin 21, 1. kat 5) yalnızca kendi odasını bulur.
  const roomCodes = [
    'P101',
    'P102',
    'P103',
    'P104',
    'P106',
    'P107',
    'P108',
    'P109',
    'P110',
    'P111',
    'P112',
    'P113',
    'P114',
    'P115',
    'P116',
    'P117',
    'P118',
    'P119',
    'P120',
    'P121',
    'P122',
    'P202',
    'P209',
    'P213',
    'P220',
    'P222',
  ];
  test('her oda kodu birebir kendi odası (26 kod)', () {
    for (final code in roomCodes) {
      final found = matchDestination(code, nodes);
      expect(found, isA<DestinationFound>(), reason: code);
      found as DestinationFound;
      expect((found.node.key, found.exact), (code, true), reason: code);
    }
  });

  test('P105 (elektrik odası) ve kaldırılan P204/P214 bulunmaz', () {
    for (final spoken in ['P105', 'Elektrik', 'P204', 'P214']) {
      expect(
        matchDestination(spoken, nodes),
        isA<DestinationNotFound>(),
        reason: spoken,
      );
    }
  });

  test('oda kodu tek başına söylenince onay sorulmaz; kişi adıyla sorulur', () {
    for (final spoken in ['P122', '122', 'pe 122', 'P104', '104']) {
      final found = matchDestination(spoken, nodes) as DestinationFound;
      expect(found.exact, isTrue, reason: spoken);
    }
    final byName = matchDestination('Mustafa Koç', nodes) as DestinationFound;
    expect(byName.exact, isFalse);
  });

  test('ortak soyadları belirsizdir', () {
    expect(candidates('Koç'), {'P119', 'P120', 'P122'});
    expect(candidates('Turan'), {'P102', 'P109', 'P118'});
    // "Burçin" ortak kökle "Burak"a da (P104) benzer: görev belgesindeki
    // gibi P104 ve P108 sorulur. Tam ad tek sonuç verir.
    expect(candidates('Burçin'), {'P104', 'P108'});
    expect(single('Burçin Çetin'), 'P108');
  });

  // v12 (saha geri bildirimi): "sağ girişe" denince sağ giriş merdiveni ve
  // asansör de soruluyordu. Asansör/merdiven yalnızca adıyla anılınca aday;
  // eşit puanda adının bütün sözcükleri söylenen yer seçilir. Yeni haritada
  // girişler "batı/doğu giriş".
  for (final spoken in [
    'Batı giriş',
    'batı girişe',
    'batı girişe gitmek istiyorum',
  ]) {
    test('"$spoken" → Z_BATI_GIRIS (merdiven ve asansör sorulmaz)', () {
      expect(single(spoken), 'Z_BATI_GIRIS');
    });
  }

  test('"doğu girişe" → Z_DOGU_GIRIS', () {
    expect(single('doğu girişe'), 'Z_DOGU_GIRIS');
  });

  test('"asansör" denince yalnızca dört asansör aday', () {
    expect(candidates('asansör'), {
      'Z_BATI_ASANSOR',
      'Z_DOGU_ASANSOR',
      'K1_BATI_ASANSOR',
      'K1_DOGU_ASANSOR',
    });
  });

  test('"merdiven" dört merdiven noktasıyla belirsizdir', () {
    expect(candidates('merdiven'), {
      'Z_BATI_MERDIVEN',
      'Z_DOGU_MERDIVEN',
      'K1_BATI_MERDIVEN',
      'K1_DOGU_MERDIVEN',
    });
  });

  test('"batı merdiven" bugün yedi adayla belirsiz (bkz. rapor)', () {
    // Eski "sol merdiven" testinin yeni karşılığı: bütün sözcükler ortak
    // ("batı", "merdiven"); ayırt edici sözcük yok. Daha iyi kural önerildi
    // ama uygulanmadı; davranış sabitlensin.
    expect(candidates('batı merdiven'), {
      'Z_BATI_GIRIS',
      'Z_BATI_ASANSOR',
      'Z_BATI_MERDIVEN',
      'Z_DOGU_MERDIVEN',
      'K1_BATI_ASANSOR',
      'K1_BATI_MERDIVEN',
      'K1_DOGU_MERDIVEN',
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
        for (final key in ['P104', 'P111'])
          nodes.singleWhere((n) => n.key == key).name,
      ];
      expect(
        l10n.ambiguousSpoken('Emre', names),
        '"Emre" için 2 yer bulundu: P104 (Oğuzhan Arı ve Burak '
        'Arslan); P111 (Emre Erol ve Emrullah Tan). Oda kodunu ya da '
        'kişinin adını söyleyin.',
      );
      expect(
        l10n.ambiguous('Emre', names),
        contains('P104 Arş. Gör. Oğuzhan Arı odası'),
      );
    });
  });
}
