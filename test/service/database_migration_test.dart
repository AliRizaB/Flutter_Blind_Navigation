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
  test('yeni kurulum sürüm 2 şemasıyla oluşur', () async {
    final db = await openAppDatabase(tempDatabasePath());

    expect(await db.getVersion(), DatabaseService.schemaVersion);
    expect(await nodeColumns(db), {
      DBConstants.nodeId,
      DBConstants.nodeName,
      DBConstants.nodeNfcId,
      DBConstants.nodeArrivalNote,
      DBConstants.nodeFloor,
      DBConstants.nodeDoorNumber,
    });
  });

  test('arrival_note olmayan ilk sürüm 1 veri silinmeden taşınır', () async {
    final path = tempDatabasePath();
    await createV1Database(
      path,
      withArrivalNote: false,
      populate: (db) => _insertLegacyRows(db),
    );

    final db = await openAppDatabase(path);

    expect(await db.getVersion(), 2);
    expect(
      await nodeColumns(db),
      containsAll([
        DBConstants.nodeArrivalNote,
        DBConstants.nodeFloor,
        DBConstants.nodeDoorNumber,
      ]),
    );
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
    expect(await nodeColumns(db), hasLength(6));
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

  test('sürüm 2 veritabanını yeniden açmak hiçbir şeyi değiştirmez', () async {
    final path = tempDatabasePath();
    final first = await openAppDatabase(path);
    await first.insert(DBConstants.nodeTable, {
      DBConstants.nodeName: 'Sentetik',
      DBConstants.nodeNfcId: 'SENTETIK-UID',
      DBConstants.nodeFloor: 0,
    });
    await first.close();

    final db = await openAppDatabase(path);
    expect(await db.getVersion(), 2);
    expect(await db.query(DBConstants.nodeTable), hasLength(1));
  });
}
