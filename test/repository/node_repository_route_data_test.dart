import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

import '../support/fakes.dart';
import '../support/route_fixture.dart';

void main() {
  late FakeDatabase db;
  late NodeRepository repo;

  setUp(() {
    db = FakeDatabase(routeFixtureTables());
    repo = NodeRepository(db);
  });

  test('findAll tüm düğümleri node_id sırasıyla döndürür', () async {
    db.tables[DBConstants.nodeTable] = db
        .tables[DBConstants.nodeTable]!
        .reversed
        .toList();

    final nodes = await repo.findAll();

    expect(nodes.map((n) => n.id), [1, 2, 3, 4, 5, 6]);
    expect(nodes.first.name, 'Giriş');
    expect(nodes.first.nfcId, girisUid);
  });

  test('findAllConnections satırları yön, mesafe ve yönüyle aktarır', () async {
    final connections = await repo.findAllConnections();

    expect(db.queriedTables, [DBConstants.connectionTable]);
    expect(connections, hasLength(5));
    final ab = connections.first;
    expect(ab.startNodeId, girisId);
    expect(ab.destinationNodeId, koridorId);
    expect(ab.distance, 5.0);
    expect(ab.direction, TurnDirection.forward);
    expect(connections[1].direction, TurnDirection.right);
    expect(connections[1].distance, 7.5);
    expect(connections[4].direction, TurnDirection.upStairs);
  });

  test(
    'SQLite satırları planlayıcıya ters bağlantı eklenmeden geçer',
    () async {
      final nodes = await repo.findAll();
      final planner = RoutePlanner(
        nodeIds: nodes.map((n) => n.id!),
        connections: await repo.findAllConnections(),
      );

      final forward = planner.findRoute(girisId, kutuphaneId)!;
      expect(
        forward.connections.map((c) => (c.startNodeId, c.destinationNodeId)),
        [(girisId, koridorId), (koridorId, kutuphaneId)],
      );
      expect(forward.connections.map((c) => c.direction), [
        TurnDirection.forward,
        TurnDirection.right,
      ]);
      expect(forward.totalDistanceMeters, 12.5);

      // Veritabanında yalnızca Kantin → Giriş var.
      expect(planner.findRoute(kantinId, girisId), isNotNull);
      expect(planner.findRoute(girisId, kantinId), isNull);
      expect(planner.findRoute(kutuphaneId, girisId), isNull);
    },
  );
}
