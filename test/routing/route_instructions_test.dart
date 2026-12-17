import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';

void main() {
  final nodes = {
    1: NavigationNode(id: 1, name: 'Giriş', nfcId: 'a'),
    2: NavigationNode(id: 2, name: 'Merdiven', nfcId: 'b'),
    3: NavigationNode(id: 3, name: 'Kat 2 Koridor', nfcId: 'c'),
    4: NavigationNode(id: 4, name: 'Dekanlık', nfcId: 'd'),
  };

  NodeConnections edge(int from, int to, double m, TurnDirection d) =>
      NodeConnections(
        startNodeId: from,
        destinationNodeId: to,
        distance: m,
        direction: d,
      );

  test('formatMeters tam sayıyı ve ondalığı Türkçe yazar', () {
    expect(formatMeters(5), '5');
    expect(formatMeters(7.5), '7,5');
    expect(formatMeters(2.25), '2,3');
    expect(formatMeters(12.0), '12');
  });

  test('her bağlantı kendi yönü ve mesafesiyle bir adım olur', () {
    final route = RouteResult(
      connections: [
        edge(1, 2, 4, TurnDirection.left),
        edge(2, 3, 6, TurnDirection.upStairs),
        edge(3, 4, 10, TurnDirection.forward),
      ],
    );

    final lines = buildRouteInstructions(
      route: route,
      nodesById: nodes,
      destination: nodes[4]!,
    );

    expect(lines, [
      'Dekanlık için rota hazır. Toplam 20 metre.',
      'İlk önce sola dönün ve 4 metre ilerleyin. Sonraki nokta: Merdiven.',
      'Sonra merdivenden yukarı çıkın (6 metre). '
          'Sonraki nokta: Kat 2 Koridor.',
      'Son olarak 10 metre düz ilerleyin. Varış noktası: Dekanlık.',
    ]);
  });

  test('tek adımda önek yok; sayı adlı yer "numaralı oda" okunur', () {
    final room = NavigationNode(id: 5, name: '103', nfcId: 'e');
    final lines = buildRouteInstructions(
      route: RouteResult(connections: [edge(1, 5, 3, TurnDirection.right)]),
      nodesById: {...nodes, 5: room},
      destination: room,
    );

    expect(lines, [
      '103 numaralı oda için rota hazır. Toplam 3 metre.',
      'Sağa dönün ve 3 metre ilerleyin. Varış noktası: 103 numaralı oda.',
    ]);
  });

  test('"İ" ile başlayan hareket Türkçe küçültülür', () {
    // ttsPhrase'ler büyük harfle başlar; ön ekten sonra küçülmeli.
    final route = RouteResult(
      connections: [
        edge(1, 2, 4, TurnDirection.downElevator),
        edge(2, 4, 2, TurnDirection.backward),
      ],
    );
    final lines = buildRouteInstructions(
      route: route,
      nodesById: nodes,
      destination: nodes[4]!,
    );
    expect(lines[1], startsWith('İlk önce asansörle aşağı inin'));
    expect(lines[2], startsWith('Son olarak geri dönün'));
  });

  test('kapı tarafı yalnızca son adımda, varış noktasıyla söylenir', () {
    NodeConnections withDoor(int from, int to, DoorSide door) =>
        NodeConnections(
          startNodeId: from,
          destinationNodeId: to,
          distance: 4,
          direction: TurnDirection.forward,
          doorSide: door,
        );
    final lines = buildRouteInstructions(
      route: RouteResult(
        connections: [
          withDoor(1, 2, DoorSide.right),
          withDoor(2, 4, DoorSide.front),
        ],
      ),
      nodesById: nodes,
      destination: nodes[4]!,
    );

    expect(
      lines[1],
      'İlk önce 4 metre düz ilerleyin. Sonraki nokta: Merdiven.',
    );
    expect(
      lines[2],
      'Son olarak 4 metre düz ilerleyin. '
      'Varış noktası: Dekanlık, karşınızdaki kapı.',
    );
  });
}
