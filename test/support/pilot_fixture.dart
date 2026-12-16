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
// değildir. Gerçek UID'ler git dışındaki tool/pilot_uids.json dosyasındadır.
const testUids = {
  'Z_SAG_GIRIS': '04:00:00:00:00:A0:01',
  'P104': '04:00:00:00:00:A0:02',
  'P114': '04:00:00:00:00:A0:03',
  'Z_SAG_ASANSOR': '04:00:00:00:00:A0:04',
  'Z_SAG_ORTA_MERDIVEN': '04:00:00:00:00:A0:05',
  'P204': '04:00:00:00:00:A1:01',
  'P214': '04:00:00:00:00:A1:02',
  'K1_SAG_ASANSOR': '04:00:00:00:00:A1:03',
  'K1_SAG_ORTA_MERDIVEN': '04:00:00:00:00:A1:04',
};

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
