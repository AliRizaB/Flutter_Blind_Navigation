import 'dart:io';

import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_blind_navigation/debug/field_seed.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

import '../../tool/src/pilot_bindings.dart';
import 'sqlite.dart';

const pilotSeedPath = 'tool/pilot_a_blok.json';

// UYARI: Bu UID'ler yalnızca test verisidir; sahadaki gerçek etiketlere ait
// değildir. Gerçek UID'ler tool/pilot_uids.json dosyasındadır.
//
// Yeni haritada (batı/doğu adları) kart alabilen 28 noktanın hepsi
// kartlıdır: iki giriş, zemin katın 21 odası ve 1. katın 5 odası.
// Merdivenlerde ve asansörlerde kart yoktur (tasarım).
const testUids = {
  'Z_BATI_GIRIS': '04:00:00:00:00:A0:01',
  'Z_DOGU_GIRIS': '04:00:00:00:00:A0:02',
  'P101': '04:00:00:00:00:A0:03',
  'P102': '04:00:00:00:00:A0:04',
  'P103': '04:00:00:00:00:A0:05',
  'P104': '04:00:00:00:00:A0:06',
  'P106': '04:00:00:00:00:A0:07',
  'P107': '04:00:00:00:00:A0:08',
  'P108': '04:00:00:00:00:A0:09',
  'P109': '04:00:00:00:00:A0:0A',
  'P110': '04:00:00:00:00:A0:0B',
  'P111': '04:00:00:00:00:A0:0C',
  'P112': '04:00:00:00:00:A0:0D',
  'P113': '04:00:00:00:00:A0:0E',
  'P114': '04:00:00:00:00:A0:0F',
  'P115': '04:00:00:00:00:A0:10',
  'P116': '04:00:00:00:00:A0:11',
  'P117': '04:00:00:00:00:A0:12',
  'P118': '04:00:00:00:00:A0:13',
  'P119': '04:00:00:00:00:A0:14',
  'P120': '04:00:00:00:00:A0:15',
  'P121': '04:00:00:00:00:A0:16',
  'P122': '04:00:00:00:00:A0:17',
  'P202': '04:00:00:00:00:A1:01',
  'P209': '04:00:00:00:00:A1:02',
  'P213': '04:00:00:00:00:A1:03',
  'P220': '04:00:00:00:00:A1:04',
  'P222': '04:00:00:00:00:A1:05',
};

/// Sahadaki bugünkü durum: kart alabilen 28 noktanın hepsi bağlı
/// (sentetik değerlerle; gerçek UID'ler tool/pilot_uids.json'da). Önceden
/// yalnızca 7 nokta bağlıydı ve bu ayrı bir listeydi.
const fieldTestUids = testUids;

/// v12 sürümünün pilot dosyası (sağ/sol adları). Güncelleme testleri
/// telefonda bu sürüm yüklüymüş gibi başlar.
const v12SeedPath = 'test/fixtures/pilot_a_blok_v12.json';

/// v12 dosyasının test bağları (eski anahtarlar). Asansörler o sürümde
/// kartlıydı; bugünkü kurallarla seed'e yazılamadığı için ayrı listede
/// ([legacyElevatorUids]) tutulur ve veritabanına doğrudan yazılır.
const v12TestUids = {
  'Z_SAG_GIRIS': '04:00:00:00:00:A0:01',
  'Z_SOL_GIRIS': '04:00:00:00:00:A0:06',
  'P104': '04:00:00:00:00:A0:02',
  'P114': '04:00:00:00:00:A0:03',
  'Z_P101': '04:00:00:00:00:A0:11',
  'Z_P110': '04:00:00:00:00:A0:12',
  'Z_P111': '04:00:00:00:00:A0:13',
  'Z_P118': '04:00:00:00:00:A0:14',
  'Z_P122': '04:00:00:00:00:A0:15',
  'P204': '04:00:00:00:00:A1:01',
  'P214': '04:00:00:00:00:A1:02',
};

/// v12 sürümünde sahada gerçekten bağlı olan konumlar (asansörler hariç;
/// onlar [legacyElevatorUids]).
const v12FieldTestUids = {
  'Z_SAG_GIRIS': '04:00:00:00:00:A0:01',
  'P104': '04:00:00:00:00:A0:02',
  'P114': '04:00:00:00:00:A0:03',
  'P204': '04:00:00:00:00:A1:01',
  'P214': '04:00:00:00:00:A1:02',
};

/// Pilot dosyasının v12'den önceki sürümlerinde kullanılan bağlar:
/// merdivenler ve asansörler kartlıydı; Z_SOL_GIRIS ve sarı odalar yoktu.
/// Eski dosyalar bilinmeyen konuma bağ kabul etmez. Merdiven ve asansör
/// UID'leri bugünkü kurallarla seed'e yazılamadığı için [seedLegacyPhone]
/// veritabanına doğrudan yazar.
const legacyTestUids = {
  'Z_SAG_GIRIS': '04:00:00:00:00:A0:01',
  'P104': '04:00:00:00:00:A0:02',
  'P114': '04:00:00:00:00:A0:03',
  'P204': '04:00:00:00:00:A1:01',
  'P214': '04:00:00:00:00:A1:02',
};

/// Eski sürümlerde asansörlere bağlı olan (sentetik) UID'ler.
const legacyElevatorUids = {
  'Z_SAG_ASANSOR': '04:00:00:00:00:A0:04',
  'K1_SAG_ASANSOR': '04:00:00:00:00:A1:03',
};

/// Eski sürümlerde merdivenlere bağlı olan (sentetik) UID'ler.
const legacyStairsUids = {
  'Z_SAG_ORTA_MERDIVEN': '04:00:00:00:00:A0:05',
  'K1_SAG_ORTA_MERDIVEN': '04:00:00:00:00:A1:04',
};

String v12SeedSource() => File(v12SeedPath).readAsStringSync();

String pilotSeedSource() => File(pilotSeedPath).readAsStringSync();

/// Pilot dosyasını [uids] bağlarıyla gerçek SQLite'a (ffi) yükler. Bir test
/// veya `setUp` içinde çağrılmalıdır (geçici klasör test sonunda silinir).
Future<Database> openPilotDatabase({
  Map<String, String> uids = testUids,
}) async {
  final db = await openAppDatabase(tempDatabasePath());
  await loadFieldSeed(
    db,
    FieldSeed.fromJson(mergeBindings(pilotSeedSource(), uids)),
  );
  return db;
}

/// Gerçek SQLite'a yüklenmiş pilot verisinin satırları; `FakeDatabase` ile
/// controller testlerinde kullanılır.
Future<Map<String, List<Map<String, Object?>>>> pilotTables({
  Map<String, String> uids = testUids,
}) async {
  final db = await openPilotDatabase(uids: uids);
  return {
    for (final table in [DBConstants.nodeTable, DBConstants.connectionTable])
      table: [for (final row in await db.query(table)) Map.of(row)],
  };
}

/// Anahtara göre pilot noktaları.
Future<Map<String, NavigationNode>> pilotNodesByKey(Database db) async => {
  for (final n in await NodeRepository(db).findAll()) n.key!: n,
};

/// Telefonda eski bir pilot dosyası yüklüymüş gibi: [fixturePath] [uids]
/// bağlarıyla yüklenir; eski merdiven ve asansör UID'leri doğrudan
/// veritabanına yazılır (o sürümlerde kartlıydılar).
Future<void> seedLegacyPhone(
  Database db,
  String fixturePath, {
  Map<String, String> uids = legacyTestUids,
  bool stairsCards = true,
}) async {
  await loadFieldSeed(
    db,
    FieldSeed.fromJson(
      mergeBindings(File(fixturePath).readAsStringSync(), uids),
    ),
  );
  for (final MapEntry(:key, :value) in {
    if (stairsCards) ...legacyStairsUids,
    ...legacyElevatorUids,
  }.entries) {
    await db.update(
      DBConstants.nodeTable,
      {DBConstants.nodeNfcId: value},
      where: '${DBConstants.nodeKey} = ?',
      whereArgs: [key],
    );
  }
}
