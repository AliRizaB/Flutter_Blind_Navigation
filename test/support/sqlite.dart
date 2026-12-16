import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_blind_navigation/service/database_service.dart';

/// Testte gerçek SQLite (ffi) kullanır. Her test için geçici bir klasör
/// açar ve test bitince siler.
String tempDatabasePath() {
  sqfliteFfiInit();
  final dir = Directory.systemTemp.createTempSync('nodes_db_test_');
  addTearDown(() => dir.deleteSync(recursive: true));
  return p.join(dir.path, 'nodes_db.db');
}

/// Uygulamanın kullandığı ayarlarla (sürüm, onCreate, onUpgrade) açar.
Future<Database> openAppDatabase(String path) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: DatabaseService.openOptions(),
  );
  addTearDown(db.close);
  return db;
}

/// Şema sürüm 1 ile oluşturulmuş eski bir kurulumu taklit eder.
///
/// [withArrivalNote] `false` ise sürüm 1'in ilk dağıtımı (commit ace78d4),
/// `true` ise `arrival_note` eklenmiş hâli (commit 6f10d0a) kullanılır.
/// Tablo tanımları o sürümlerden birebir alınmıştır.
Future<void> createV1Database(
  String path, {
  required bool withArrivalNote,
  Future<void> Function(Database db)? populate,
}) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE nodes (
            node_id INTEGER PRIMARY KEY AUTOINCREMENT,
            node_name TEXT NOT NULL,
            node_nfc_id TEXT UNIQUE NOT NULL${withArrivalNote ? ',\n            arrival_note TEXT' : ''}
          )''');
        await db.execute('''CREATE TABLE node_connections (
            connection_id INTEGER PRIMARY KEY AUTOINCREMENT,
            start_node_id INTEGER NOT NULL,
            destination_node_id INTEGER NOT NULL,
            distance_meters REAL NOT NULL CHECK (distance_meters > 0),
            direction TEXT NOT NULL CHECK (direction in (
              'left', 'right', 'forward', 'backward',
              'up_stairs', 'down_stairs', 'up_elevator', 'down_elevator'
            )),
            FOREIGN KEY(start_node_id) REFERENCES nodes (node_id) ON DELETE CASCADE,
            FOREIGN KEY(destination_node_id) REFERENCES nodes (node_id) ON DELETE CASCADE
          )''');
        await db.execute('CREATE INDEX idx_nodes_nfc ON nodes (node_nfc_id)');
        await db.execute(
          'CREATE INDEX idx_conn_start ON node_connections (start_node_id)',
        );
      },
    ),
  );
  if (populate != null) await populate(db);
  await db.close();
}

/// Şema sürüm 2 ile (commit 1de7c9b) oluşturulmuş bir kurulumu taklit
/// eder. Tablo tanımları o sürümden birebir alınmıştır; o sürüm yabancı
/// anahtarları `onConfigure`'da açıyordu.
Future<void> createV2Database(
  String path, {
  Future<void> Function(Database db)? populate,
}) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 2,
      onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
      onCreate: (db, _) async {
        await db.execute('''CREATE TABLE nodes (
            node_id INTEGER PRIMARY KEY AUTOINCREMENT,
            node_name TEXT NOT NULL,
            node_nfc_id TEXT UNIQUE NOT NULL,
            arrival_note TEXT,
            floor INTEGER,
            door_number TEXT
          )''');
        await db.execute('''CREATE TABLE node_connections (
            connection_id INTEGER PRIMARY KEY AUTOINCREMENT,
            start_node_id INTEGER NOT NULL,
            destination_node_id INTEGER NOT NULL,
            distance_meters REAL NOT NULL CHECK (distance_meters > 0),
            direction TEXT NOT NULL CHECK (direction in (
              'left', 'right', 'forward', 'backward',
              'up_stairs', 'down_stairs', 'up_elevator', 'down_elevator'
            )),
            FOREIGN KEY(start_node_id) REFERENCES nodes (node_id) ON DELETE CASCADE,
            FOREIGN KEY(destination_node_id) REFERENCES nodes (node_id) ON DELETE CASCADE
          )''');
        await db.execute('CREATE INDEX idx_nodes_nfc ON nodes (node_nfc_id)');
        await db.execute(
          'CREATE INDEX idx_conn_start ON node_connections (start_node_id)',
        );
      },
    ),
  );
  if (populate != null) await populate(db);
  await db.close();
}

Future<Set<String>> nodeColumns(Database db) async => {
  for (final row in await db.rawQuery('PRAGMA table_info(nodes)'))
    row['name'] as String,
};
