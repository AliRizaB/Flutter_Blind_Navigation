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
      'Dekanlık için rota hazır. Toplam 20 metre, 3 adım.',
      '1. Sola dönün ve 4 metre ilerleyin. Sonraki nokta: Merdiven.',
      '2. Merdivenden yukarı çıkın (6 metre). Sonraki nokta: Kat 2 Koridor.',
      '3. 10 metre düz ilerleyin. Varış noktası: Dekanlık.',
    ]);
  });
}
