import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

import '../support/sqlite.dart';

// Sentetik test verisi; gerçek oda, etiket veya ölçü değildir.
Future<void> _insertLegacyRows(Database db, {String? arrivalNote}) async {
  await db.insert('nodes', {
    'node_name': 'Eski Nokta 1',
    'node_nfc_id': 'ESKI-UID-1',
    'arrival_note': ?arrivalNote,
  });
  await db.insert('nodes', {
    'node_name': 'Eski Nokta 2',
    'node_nfc_id': 'ESKI-UID-2',
  });
  await db.insert('node_connections', {
    'start_node_id': 1,
    'destination_node_id': 2,
    'distance_meters': 3.5,
    'direction': 'right',
  });
}

void main() {
  const v3Columns = {
    DBConstants.nodeId,
    DBConstants.nodeName,
    DBConstants.nodeNfcId,
    DBConstants.nodeArrivalNote,
    DBConstants.nodeFloor,
    DBConstants.nodeDoorNumber,
    DBConstants.nodeKey,
    DBConstants.nodePlanCode,
    DBConstants.nodeKind,
    DBConstants.nodeFacingHeading,
    DBConstants.nodeTransitionGroup,
  };

  /// Güncel `nodes` sütunları: sürüm 5 merdiven talimatını ekledi.
  const currentColumns = {...v3Columns, DBConstants.nodeStairsGuidance};

  Future<Set<String>> connectionColumns(Database db) async => {
    for (final row in await db.rawQuery('PRAGMA table_info(node_connections)'))
      row['name'] as String,
  };

  test('yeni kurulum sürüm 5 şemasıyla oluşur', () async {
    final db = await openAppDatabase(tempDatabasePath());

    expect(DatabaseService.schemaVersion, 5);
    expect(await db.getVersion(), DatabaseService.schemaVersion);
    expect(await nodeColumns(db), currentColumns);
    expect(
      await connectionColumns(db),
      containsAll([
        DBConstants.heading,
        DBConstants.doorSide,
        DBConstants.connectionNote,
      ]),
    );
    expect(await db.query(DBConstants.settingsTable), isEmpty);
    expect((await db.rawQuery('PRAGMA foreign_keys')).single.values.single, 1);
  });

  test('arrival_note olmayan ilk sürüm 1 veri silinmeden taşınır', () async {
    final path = tempDatabasePath();
    await createV1Database(
      path,
      withArrivalNote: false,
      populate: (db) => _insertLegacyRows(db),
    );

    final db = await openAppDatabase(path);

    expect(await db.getVersion(), DatabaseService.schemaVersion);
    expect(await nodeColumns(db), currentColumns);
    final repo = NodeRepository(db);
    final nodes = await repo.findAll();
    expect(nodes.map((n) => (n.id, n.name, n.nfcId)), [
      (1, 'Eski Nokta 1', 'ESKI-UID-1'),
      (2, 'Eski Nokta 2', 'ESKI-UID-2'),
    ]);
    expect(nodes.map((n) => (n.arrivalNote, n.floor, n.doorNumber)), [
      (null, null, null),
      (null, null, null),
    ]);
    final edges = await repo.findAllConnections();
    expect(edges.single.startNodeId, 1);
    expect(edges.single.destinationNodeId, 2);
    expect(edges.single.distance, 3.5);
  });

  test('arrival_note içeren sürüm 1 notu koruyarak taşınır', () async {
    final path = tempDatabasePath();
    await createV1Database(
      path,
      withArrivalNote: true,
      populate: (db) => _insertLegacyRows(db, arrivalNote: 'Sentetik not'),
    );

    final db = await openAppDatabase(path);

    final node = (await NodeRepository(db).findByNfcId('ESKI-UID-1'))!;
    expect(node.arrivalNote, 'Sentetik not');
    expect(node.floor, isNull);
    expect(await nodeColumns(db), hasLength(currentColumns.length));
  });

  test('taşınan veritabanında yeni sütunlar yazılabilir, yabancı anahtar '
      'zinciri çalışır', () async {
    final path = tempDatabasePath();
    await createV1Database(
      path,
      withArrivalNote: false,
      populate: (db) => _insertLegacyRows(db),
    );
    final db = await openAppDatabase(path);

    await db.update(
      DBConstants.nodeTable,
      NavigationNode(
        id: 1,
        name: 'Eski Nokta 1',
        nfcId: 'ESKI-UID-1',
        floor: 0,
        doorNumber: '0101',
      ).toMap(),
      where: '${DBConstants.nodeId} = ?',
      whereArgs: [1],
    );
    final node = (await NodeRepository(db).findByNfcId('ESKI-UID-1'))!;
    expect(node.floor, 0);
    expect(node.doorNumber, '0101');

    await db.delete(DBConstants.nodeTable, where: 'node_id = 1');
    expect(await db.query(DBConstants.connectionTable), isEmpty);
  });

  test('sürüm 3 veritabanını yeniden açmak hiçbir şeyi değiştirmez', () async {
    final path = tempDatabasePath();
    final first = await openAppDatabase(path);
    await first.insert(DBConstants.nodeTable, {
      DBConstants.nodeName: 'Sentetik',
      DBConstants.nodeNfcId: 'SENTETIK-UID',
      DBConstants.nodeFloor: 0,
    });
    await first.close();

    final db = await openAppDatabase(path);
    expect(await db.getVersion(), DatabaseService.schemaVersion);
    expect(await db.query(DBConstants.nodeTable), hasLength(1));
  });

  group('sürüm 2 → 3', () {
    Future<void> populateV2(Database db) async {
      await db.insert('nodes', {
        'node_name': 'Eski Oda',
        'node_nfc_id': 'ESKI-UID-1',
        'arrival_note': 'Sentetik not',
        'floor': 0,
        'door_number': '0101',
      });
      await db.insert('nodes', {
        'node_name': 'Eski Koridor',
        'node_nfc_id': 'ESKI-UID-2',
        'floor': 0,
      });
      await db.insert('nodes', {
        'node_name': 'Eski Üst Kat',
        'node_nfc_id': 'ESKI-UID-3',
        'floor': 1,
      });
      for (final (from, to, m, dir) in [
        (1, 2, 4.0, 'left'),
        (2, 1, 4.0, 'right'),
        (2, 3, 9.0, 'up_stairs'),
      ]) {
        await db.insert('node_connections', {
          'start_node_id': from,
          'destination_node_id': to,
          'distance_meters': m,
          'direction': dir,
        });
      }
    }

    test('noktalar aynı kimlikle, bağlantılar eksiksiz taşınır', () async {
      final path = tempDatabasePath();
      await createV2Database(path, populate: populateV2);

      final db = await openAppDatabase(path);

      expect(await db.getVersion(), DatabaseService.schemaVersion);
      expect(await nodeColumns(db), currentColumns);
      final repo = NodeRepository(db);
      final nodes = await repo.findAll();
      expect(
        nodes.map(
          (n) => (n.id, n.name, n.nfcId, n.floor, n.doorNumber, n.arrivalNote),
        ),
        [
          (1, 'Eski Oda', 'ESKI-UID-1', 0, '0101', 'Sentetik not'),
          (2, 'Eski Koridor', 'ESKI-UID-2', 0, null, null),
          (3, 'Eski Üst Kat', 'ESKI-UID-3', 1, null, null),
        ],
      );
      expect(nodes.map((n) => (n.key, n.kind, n.facingHeading)), [
        (null, null, null),
        (null, null, null),
        (null, null, null),
      ]);
      final edges = await repo.findAllConnections();
      expect(
        edges.map(
          (e) => (e.startNodeId, e.destinationNodeId, e.distance, e.heading),
        ),
        [(1, 2, 4.0, null), (2, 1, 4.0, null), (2, 3, 9.0, null)],
      );
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      expect((await repo.findByNfcId('ESKI-UID-3'))!.id, 3);
    });

    test('taşınan tabloda UID boş olabilir, ara noktaya UID verilemez, '
        'silme bağlantıları siler', () async {
      final path = tempDatabasePath();
      await createV2Database(path, populate: populateV2);
      final db = await openAppDatabase(path);

      await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'Etiketsiz Ara Nokta',
        DBConstants.nodeKind: 'waypoint',
        DBConstants.nodeKey: 'ARA',
      });
      await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'Etiketi Bekleyen Oda',
        DBConstants.nodeKind: 'room',
        DBConstants.nodeKey: 'BEKLEYEN',
      });
      await expectLater(
        db.insert(DBConstants.nodeTable, {
          DBConstants.nodeName: 'Hatalı Ara Nokta',
          DBConstants.nodeKind: 'waypoint',
          DBConstants.nodeNfcId: 'ARA-UID',
        }),
        throwsA(isA<DatabaseException>()),
      );
      await expectLater(
        db.insert(DBConstants.nodeTable, {
          DBConstants.nodeName: 'Aynı Anahtar',
          DBConstants.nodeKey: 'ARA',
        }),
        throwsA(isA<DatabaseException>()),
      );
      await db.insert(DBConstants.connectionTable, {
        DBConstants.startNodeId: 1,
        DBConstants.destinationNodeId: 4,
        DBConstants.distanceMeters: 2.0,
        DBConstants.direction: 'forward',
        DBConstants.heading: 270,
      });
      await expectLater(
        db.insert(DBConstants.connectionTable, {
          DBConstants.startNodeId: 1,
          DBConstants.destinationNodeId: 4,
          DBConstants.distanceMeters: 2.0,
          DBConstants.direction: 'forward',
          DBConstants.heading: 360,
        }),
        throwsA(isA<DatabaseException>()),
      );

      await db.delete(DBConstants.nodeTable, where: 'node_id = 2');
      final edges = await NodeRepository(db).findAllConnections();
      expect(edges.map((e) => (e.startNodeId, e.destinationNodeId)), [(1, 4)]);
    });
  });

  group('sürüm 3 → 4', () {
    // Sentetik test verisi; gerçek oda, etiket veya ölçü değildir.

    test('zemin kat dalının sürüm 3\'ü: kapı tarafı, yol notu ve ayarlar '
        'eklenir, veri korunur', () async {
      final path = tempDatabasePath();
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) async {
            await db.execute('''CREATE TABLE nodes (
                node_id INTEGER PRIMARY KEY AUTOINCREMENT,
                node_name TEXT NOT NULL,
                node_nfc_id TEXT UNIQUE,
                arrival_note TEXT,
                floor INTEGER,
                door_number TEXT,
                node_key TEXT UNIQUE,
                plan_code TEXT,
                node_kind TEXT,
                facing_heading INTEGER,
                transition_group TEXT
              )''');
            await db.execute('''CREATE TABLE node_connections (
                connection_id INTEGER PRIMARY KEY AUTOINCREMENT,
                start_node_id INTEGER NOT NULL,
                destination_node_id INTEGER NOT NULL,
                distance_meters REAL NOT NULL,
                direction TEXT NOT NULL,
                heading INTEGER
              )''');
            await db.insert('nodes', {
              'node_name': 'Oda A',
              'node_nfc_id': 'UID-A',
              'node_key': 'A',
              'floor': 0,
              'node_kind': 'room',
              'facing_heading': 90,
            });
            await db.insert('nodes', {
              'node_name': 'Ara',
              'node_key': 'ARA',
              'floor': 0,
              'node_kind': 'waypoint',
            });
            await db.insert('node_connections', {
              'start_node_id': 1,
              'destination_node_id': 2,
              'distance_meters': 4.0,
              'direction': 'forward',
              'heading': 270,
            });
          },
        ),
      );
      await old.close();

      final db = await openAppDatabase(path);
      // Sürüm 4'e taşınan veritabanı aynı açılışta sürüm 5'e de geçer.
      expect(await db.getVersion(), DatabaseService.schemaVersion);
      expect(await nodeColumns(db), currentColumns);
      final repo = NodeRepository(db);
      final nodes = await repo.findAll();
      expect(nodes.map((n) => (n.key, n.nfcId, n.kind, n.facingHeading)), [
        ('A', 'UID-A', NodeKind.room, 90),
        ('ARA', null, NodeKind.waypoint, null),
      ]);
      final edge = (await repo.findAllConnections()).single;
      expect((edge.heading, edge.doorSide, edge.note), (270, null, null));
      expect(await db.query(DBConstants.settingsTable), isEmpty);
    });

    test('sesli navigasyon dalının sürüm 3\'ü: node_note varış notuna '
        'taşınır, kapı tarafı ve ayarlar korunur, UID boş olabilir', () async {
      final path = tempDatabasePath();
      final old = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 3,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, _) async {
            await db.execute('''CREATE TABLE nodes (
                node_id INTEGER PRIMARY KEY AUTOINCREMENT,
                node_name TEXT NOT NULL,
                node_nfc_id TEXT UNIQUE NOT NULL,
                node_note TEXT
              )''');
            await db.execute('''CREATE TABLE node_connections (
                connection_id INTEGER PRIMARY KEY AUTOINCREMENT,
                start_node_id INTEGER NOT NULL,
                destination_node_id INTEGER NOT NULL,
                distance_meters REAL NOT NULL CHECK (distance_meters > 0),
                direction TEXT NOT NULL,
                door_side TEXT CHECK (door_side IN ('left', 'right', 'front')),
                connection_note TEXT,
                FOREIGN KEY(start_node_id) REFERENCES nodes (node_id) ON DELETE CASCADE,
                FOREIGN KEY(destination_node_id) REFERENCES nodes (node_id) ON DELETE CASCADE
              )''');
            await db.execute(
              'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)',
            );
            await db.insert('nodes', {
              'node_name': 'Oda A',
              'node_nfc_id': 'UID-A',
              'node_note': 'Dikkat: kapı ağır',
            });
            await db.insert('nodes', {
              'node_name': 'Oda B',
              'node_nfc_id': 'UID-B',
              'node_note': '  ',
            });
            await db.insert('node_connections', {
              'start_node_id': 1,
              'destination_node_id': 2,
              'distance_meters': 5.0,
              'direction': 'forward',
              'door_side': 'left',
              'connection_note': 'Dikkat: eşik var',
            });
            await db.insert('settings', {'key': 'speech_rate', 'value': '0.4'});
          },
        ),
      );
      await old.close();

      final db = await openAppDatabase(path);
      // Sürüm 4'e taşınan veritabanı aynı açılışta sürüm 5'e de geçer.
      expect(await db.getVersion(), DatabaseService.schemaVersion);
      expect(await nodeColumns(db), currentColumns);
      final repo = NodeRepository(db);
      final nodes = await repo.findAll();
      expect(nodes.map((n) => (n.id, n.name, n.nfcId, n.arrivalNote)), [
        (1, 'Oda A', 'UID-A', 'Dikkat: kapı ağır'),
        (2, 'Oda B', 'UID-B', null),
      ]);
      final edge = (await repo.findAllConnections()).single;
      expect(
        (edge.startNodeId, edge.destinationNodeId, edge.doorSide, edge.note),
        (1, 2, DoorSide.left, 'Dikkat: eşik var'),
      );
      expect(await db.query(DBConstants.settingsTable), [
        {'key': 'speech_rate', 'value': '0.4'},
      ]);
      expect(await db.rawQuery('PRAGMA foreign_key_check'), isEmpty);
      // Artık etiketsiz nokta eklenebilir.
      await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'Etiketsiz',
        DBConstants.nodeKind: 'waypoint',
      });
    });
  });

  group('sürüm 4 → 5', () {
    test('merdiven talimatı sütunu eklenir; veri ve UID korunur', () async {
      final path = tempDatabasePath();
      // Sürüm 4: güncel şemadan merdiven talimatı sütunu çıkarılmış hâli.
      final old = await openAppDatabase(path);
      await old.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: 'Zemin kat sağ orta merdiven',
        DBConstants.nodeNfcId: 'UID-M',
        DBConstants.nodeKey: 'Z_SAG_ORTA_MERDIVEN',
        DBConstants.nodeKind: 'stairs',
        DBConstants.nodeFloor: 0,
        DBConstants.nodeTransitionGroup: 'SAG_ORTA_MERDIVEN',
      });
      await old.execute(
        'ALTER TABLE ${DBConstants.nodeTable} '
        'DROP COLUMN ${DBConstants.nodeStairsGuidance}',
      );
      await old.setVersion(4);
      await old.close();

      final db = await openAppDatabase(path);
      expect(await db.getVersion(), 5);
      expect(await nodeColumns(db), currentColumns);
      final node = (await NodeRepository(db).findAll()).single;
      expect(
        (node.key, node.nfcId, node.transitionGroup, node.stairsGuidance),
        ('Z_SAG_ORTA_MERDIVEN', 'UID-M', 'SAG_ORTA_MERDIVEN', null),
      );
      await db.update(DBConstants.nodeTable, {
        DBConstants.nodeStairsGuidance: 'Önünüzde 10 basamak var.',
      });
      final updated = (await NodeRepository(db).findAll()).single;
      expect(updated.stairsGuidance, 'Önünüzde 10 basamak var.');
    });
  });
}
