import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

import '../../tool/src/pilot_bindings.dart';
import '../support/pilot_fixture.dart';
import '../support/sqlite.dart';

// Telefondaki eski pilot verisinin güncellenmesi.
//
// İlk üç test v12'ye kadarki geçişleri belgeler; hedef dosya v12 sürümüdür
// (test/fixtures/pilot_a_blok_v12.json). Bu testler önceden güncel
// tool/pilot_a_blok.json'u hedefliyordu; yeni harita (batı/doğu) anahtarları
// değiştirdiği için o dosyaya kopyalandılar. v12'den farkı: asansörler artık
// kartsız, eski asansör UID'leri de merdivenlerinki gibi silinir.
//
// Son grup v12 telefonun yeni haritaya geçişini belgeler: anahtarlar
// değiştiği için yükleme çakışma verir; uygulama verisi temizlenmelidir.

/// Eski sürümlerde kartlı olan, bugün kartsız noktalar.
const legacyCards = {...legacyStairsUids, ...legacyElevatorUids};

void main() {
  late Map<String, NavigationNode> nodes;
  late List<NodeConnections> edges;

  setUp(() async {
    // Hedef: v12 dosyası, temiz telefona yüklenmiş hâli.
    final db = await openAppDatabase(tempDatabasePath());
    await loadFieldSeed(
      db,
      FieldSeed.fromJson(mergeBindings(v12SeedSource(), v12TestUids)),
    );
    nodes = await pilotNodesByKey(db);
    edges = await NodeRepository(db).findAllConnections();
  });

  test('telefondaki önceki pilot grafiği güncellenir: UID ve node_id '
      'korunur, eski zemin kat kısayolları silinir', () async {
    final phone = await openAppDatabase(tempDatabasePath());
    // Eski sürümde merdivenler kartlıydı: eski merdiven UID'leri de yazılır.
    await seedLegacyPhone(phone, 'test/fixtures/pilot_a_blok_onceki.json');
    Future<Map<String, NavigationNode>> keyed() => pilotNodesByKey(phone);
    final before = await keyed();
    // Eski grafikte P114 sağ uçta, girişe 14 m idi.
    expect(before['Z_MERDIVEN_ONU'], isNotNull);

    final report = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(v12SeedSource(), v12TestUids)),
    );

    // Güncel dosya 58 nokta: eski 9 konumdan 5'i aynı; 4'ü güncellendi (P104
    // ve P114 adlarına kişi adları eklendi; iki sağ merdiven yeniden adlandı,
    // kartı kaldırıldı ve merdiven talimatı aldı). 49 eklendi (sol merdiven
    // ve sarı odalar dahil); eski 5 zemin + 5 1. kat ara noktası silindi. 118
    // yönlü kenardan yalnızca sağ giriş ↔ asansör (2) aynı kaldı. (Merdiven
    // kartsız olmadan önce: 48 eklendi, 0 güncellendi, 9 aynı; 114 eklendi.)
    expect(
      report.summary,
      // Asansörler kartsız olduktan sonra iki asansör de güncellenir (kart
      // kaldırıldı): 4 → 6 güncellendi, 5 → 3 aynı.
      'Noktalar: 49 eklendi, 6 güncellendi, 3 aynı, 10 silindi. '
      'Bağlantılar: 116 eklendi, 0 güncellendi, 2 aynı, 34 silindi.',
    );
    expect(
      report.lines,
      contains(startsWith('Ara nokta silindi: "Zemin kat merdiven önü"')),
    );
    final after = await keyed();
    for (final key in legacyTestUids.keys) {
      expect(
        (after[key]!.id, after[key]!.nfcId),
        (before[key]!.id, v12TestUids[key]),
        reason: key,
      );
    }
    expect(after['Z_SOL_GIRIS']!.nfcId, v12TestUids['Z_SOL_GIRIS']);
    // Eski merdiven UID'leri silinir; node_id ve geçiş grubu korunur.
    for (final key in legacyCards.keys) {
      expect(before[key]!.nfcId, legacyCards[key], reason: key);
      expect(
        (after[key]!.id, after[key]!.nfcId, after[key]!.transitionGroup),
        (before[key]!.id, null, before[key]!.transitionGroup),
        reason: key,
      );
    }
    expect(after.keys.toSet(), nodes.keys.toSet());
    expect(
      await phone.query(DBConstants.connectionTable),
      hasLength(edges.length),
    );

    final phonePlanner = RoutePlanner(
      nodeIds: after.values.map((n) => n.id!),
      connections: await NodeRepository(phone).findAllConnections(),
    );
    expect(
      phonePlanner
          .findRoute(after['Z_SAG_GIRIS']!.id!, after['P114']!.id!)!
          .totalDistanceMeters,
      closeTo(35.5, 1e-9),
    );

    final again = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(v12SeedSource(), v12TestUids)),
    );
    expect(again.unchanged, isTrue);
  });

  test('telefondaki çizim öncesi pilot (sahadaki sürüm) yeni çizimlere '
      'güncellenir: P110 ↔ kavşak ve eski 1. kat ara noktaları silinir, yeni '
      'ara noktalar eklenir, UID, node_id ve geçiş grupları korunur; pm clear '
      'gerekmez', () async {
    final phone = await openAppDatabase(tempDatabasePath());
    // Sahadaki sürümde merdivenler kartlıydı: eski merdiven UID'leri de
    // yazılır.
    await seedLegacyPhone(
      phone,
      'test/fixtures/pilot_a_blok_cizim_oncesi.json',
    );
    final before = await pilotNodesByKey(phone);
    expect(before, hasLength(29));
    expect(before['Z_SOL_GIRIS'], isNull);

    // Sahadaki gibi: Z_SOL_GIRIS'in kartı henüz bağlanmadı.
    final report = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(v12SeedSource(), legacyTestUids)),
    );

    // Noktalar: 29'dan 13'ü aynı, eski 5 1. kat ara noktası silindi, 34 yeni
    // (zemin 10, 1. kat 24). 11 güncellendi: P104/P114 adları, iki sağ
    // merdiven (ad, kart kaldırıldı, talimat), ara nokta olan 4 sarı oda
    // artık oda (ad, kapı no, tür, yön) ve 3 ara noktanın adı. Bağlantılar:
    // zemindeki 38 eski kenardan 36'sı aynı, P110 ↔ kavşak (2) silindi, 26
    // yeni (sol merdiven dahil); 1. kattaki 16 eski kenarın hepsi silindi, 56
    // yeni. (Merdiven kartsız olmadan önce: 33 eklendi, 0 güncellendi, 24
    // aynı; 80 eklendi.)
    expect(
      report.summary,
      // Asansörler kartsız: iki asansörün kartı kaldırıldı (11 → 13
      // güncellendi, 13 → 11 aynı).
      'Noktalar: 34 eklendi, 13 güncellendi, 11 aynı, 5 silindi. '
      'Bağlantılar: 82 eklendi, 0 güncellendi, 36 aynı, 18 silindi.',
    );
    expect(
      report.lines,
      // Aynı iki kenar; satırlar noktaların yeni adlarıyla yazılır (P110
      // artık oda, kavşak "Sol girişin 4,1 metre ilerisi" oldu).
      containsAll([
        'Bağlantı silindi: P110 Dr. Öğr. Üyesi S.M. Rasheed Jahangir odası → '
            'Sol girişin 4,1 metre ilerisi, 3.0 m (dosyada yok).',
        'Bağlantı silindi: Sol girişin 4,1 metre ilerisi → P110 Dr. Öğr. '
            'Üyesi S.M. Rasheed Jahangir odası, 3.0 m (dosyada yok).',
      ]),
    );
    // Sarı odalar artık kart bekleyen konum (eskiden yalnızca Z_SOL_GIRIS).
    expect(report.untaggedNodes, [
      'Z_SOL_GIRIS',
      'Z_P101',
      'Z_P110',
      'Z_P111',
      'Z_P118',
      'Z_P122',
    ]);

    final after = await pilotNodesByKey(phone);
    expect(after.keys.toSet(), nodes.keys.toSet());
    expect(before.keys.toSet().difference(after.keys.toSet()), {
      'K1_MERDIVEN_ONU',
      'K1_P204_KORIDOR_UCU',
      'K1_P214_KORIDOR_UCU',
      'K1_P204_HIZASI',
      'K1_P214_HIZASI',
    });
    expect(
      after.keys
          .toSet()
          .difference(before.keys.toSet())
          .where((k) => after[k]!.floor == 0)
          .toSet(),
      {
        'Z_SOL_GIRIS',
        // Yeni dosyada eklenen sol giriş merdiveni.
        'Z_SOL_GIRIS_MERDIVEN',
        'Z_P110_KOSESI',
        'Z_P115',
        'Z_P116',
        'Z_P117',
        'Z_P118',
        'Z_P119',
        'Z_P120',
        'Z_P121',
      },
    );
    for (final key in before.keys.where(after.containsKey)) {
      // Merdivenlerin eski UID'si silinir (kartsız tasarım); diğerleri aynı.
      final uid = legacyCards.containsKey(key) ? null : before[key]!.nfcId;
      expect(
        (after[key]!.id, after[key]!.nfcId, after[key]!.transitionGroup),
        (before[key]!.id, uid, before[key]!.transitionGroup),
        reason: key,
      );
    }
    for (final key in legacyCards.keys) {
      expect(before[key]!.nfcId, legacyCards[key], reason: key);
    }
    expect(after['Z_SOL_GIRIS']!.nfcId, isNull);
    expect(
      await phone.query(DBConstants.connectionTable),
      hasLength(edges.length),
    );

    final phonePlanner = RoutePlanner(
      nodeIds: after.values.map((n) => n.id!),
      connections: await NodeRepository(phone).findAllConnections(),
    );
    double meters(String a, String b) => phonePlanner
        .findRoute(after[a]!.id!, after[b]!.id!)!
        .totalDistanceMeters;
    expect(meters('P104', 'P114'), closeTo(21.0, 1e-9));
    expect(meters('P204', 'P214'), closeTo(38.4, 1e-9));

    final again = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(v12SeedSource(), legacyTestUids)),
    );
    expect(again.unchanged, isTrue);
  });

  // Sahadaki telefonlarda bugün v7 derlemesinin iki katlı dosyası yüklü
  // (merdivenler kartlı, sarı noktalar ara nokta, sol merdiven yalnızca 1.
  // katta kavşak). Bu sürüme geçiş pm clear gerektirmez.
  test('telefondaki iki katlı önceki sürüm (v7) güncellenir: merdiven '
      'kartları kalkar, sarı noktalar oda olur, sol merdiven eklenir; '
      'node_id ve kart bağları korunur', () async {
    final phone = await openAppDatabase(tempDatabasePath());
    await seedLegacyPhone(phone, 'test/fixtures/pilot_a_blok_iki_kat.json');
    final before = await pilotNodesByKey(phone);
    expect(before, hasLength(57));
    expect(before['K1_SOL_GIRIS_MERDIVEN']!.kind, NodeKind.waypoint);

    final report = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(v12SeedSource(), v12FieldTestUids)),
    );

    // 14 güncelleme: P104, P114 (ad); beş sarı nokta (ara noktadan oda);
    // dört merdiven (iki sağ: ad, kart kaldırıldı, talimat; 1. kat sol:
    // ara noktadan merdiven); dört ara noktanın adı. Eklenen tek nokta zemin
    // kat sol giriş merdiveni ve onun iki yönlü bağlantısı.
    expect(
      report.summary,
      // Asansörler kartsız: iki asansörün kartı kaldırıldı (14 → 16).
      'Noktalar: 1 eklendi, 16 güncellendi, 41 aynı. '
      'Bağlantılar: 2 eklendi, 0 güncellendi, 116 aynı.',
    );
    expect(
      report.tagSummary,
      // Asansörler artık kart alabilen noktalardan sayılmaz (7/13 → 5/11).
      'Etiketi bağlı: 5/11. Bekleyen: Z_SOL_GIRIS, '
      'Z_P101, Z_P110, Z_P111, Z_P118, Z_P122.',
    );

    final after = await pilotNodesByKey(phone);
    expect(after.keys.toSet(), nodes.keys.toSet());
    for (final key in before.keys) {
      final uid = legacyCards.containsKey(key) ? null : before[key]!.nfcId;
      expect(
        (after[key]!.id, after[key]!.nfcId),
        (before[key]!.id, uid),
        reason: key,
      );
    }
    expect(after['K1_SOL_GIRIS_MERDIVEN']!.kind, NodeKind.stairs);
    expect(after['Z_P118']!.kind, NodeKind.room);
    expect(
      await phone.query(DBConstants.connectionTable),
      hasLength(edges.length),
    );

    final again = await loadFieldSeed(
      phone,
      FieldSeed.fromJson(mergeBindings(v12SeedSource(), v12FieldTestUids)),
    );
    expect(again.unchanged, isTrue);
  });

  group('v12 telefon → yeni harita (batı/doğu)', () {
    test('anahtarlar değiştiği için yükleme durur ve veri temizliği '
        'istenir; telefondaki veri değişmez', () async {
      final phone = await openAppDatabase(tempDatabasePath());
      await seedLegacyPhone(
        phone,
        v12SeedPath,
        uids: v12FieldTestUids,
        stairsCards: false,
      );
      final before = await phone.query(DBConstants.nodeTable);

      // Sahadaki gibi: eski Z_SAG_GIRIS'in kartı artık Z_BATI_GIRIS'te.
      expect(testUids['Z_BATI_GIRIS'], v12FieldTestUids['Z_SAG_GIRIS']);
      await expectLater(
        loadFieldSeed(
          phone,
          FieldSeed.fromJson(mergeBindings(pilotSeedSource(), testUids)),
        ),
        throwsA(
          isA<FieldSeedException>().having(
            (e) => e.errors,
            'errors',
            contains(
              allOf(
                contains(
                  '"${testUids['Z_BATI_GIRIS']}" etiketi zaten '
                  'dosyada olmayan',
                ),
                contains('uygulama verisini temizleyin'),
              ),
            ),
          ),
        ),
      );
      expect(await phone.query(DBConstants.nodeTable), before);
    });

    test('veri temizlendikten sonra yeni harita yüklenir; ikinci yükleme '
        'değişiklik yapmaz', () async {
      final phone = await openAppDatabase(tempDatabasePath());
      final report = await loadFieldSeed(
        phone,
        FieldSeed.fromJson(mergeBindings(pilotSeedSource(), testUids)),
      );
      expect(
        report.summary,
        'Noktalar: 64 eklendi, 0 güncellendi, 0 aynı. '
        'Bağlantılar: 144 eklendi, 0 güncellendi, 0 aynı.',
      );
      final again = await loadFieldSeed(
        phone,
        FieldSeed.fromJson(mergeBindings(pilotSeedSource(), testUids)),
      );
      expect(again.unchanged, isTrue);
    });
  });
}
