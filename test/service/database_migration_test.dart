import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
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

  Future<Set<String>> connectionColumns(Database db) async => {
    for (final row in await db.rawQuery('PRAGMA table_info(node_connections)'))
      row['name'] as String,
  };

  test('yeni kurulum sürüm 3 şemasıyla oluşur', () async {
    final db = await openAppDatabase(tempDatabasePath());

    expect(DatabaseService.schemaVersion, 3);
    expect(await db.getVersion(), DatabaseService.schemaVersion);
    expect(await nodeColumns(db), v3Columns);
    expect(await connectionColumns(db), contains(DBConstants.heading));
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
    expect(await nodeColumns(db), v3Columns);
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
    expect(await nodeColumns(db), hasLength(v3Columns.length));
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

      expect(await db.getVersion(), 3);
      expect(await nodeColumns(db), v3Columns);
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
}
