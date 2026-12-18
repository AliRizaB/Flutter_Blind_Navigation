import 'dart:math' as math;

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';

/// Geliştirici haritası için noktaların plan üzerindeki konumu (metre).
/// Saf Dart; Flutter içe aktarmaz.
///
/// Veride koordinat yoktur. Konumlar bağlantıların plan yönünden
/// (`heading`: 0 üst, 90 sağ, 180 alt, 270 sol) ve mesafesinden çıkarılır:
/// ilk noktadan başlayarak her bağlantı boyunca ilerlenir (genişlik öncelikli).
/// Döngülerdeki küçük ölçü farkları ilk ulaşılan konumu değiştirmez. Yönü
/// olmayan bağlantı (eski veri) veya bağlantısız nokta, çizimin altına sıra
/// hâlinde dizilir.
class MapPoint {
  /// Sağa doğru metre.
  final double x;

  /// Aşağı doğru metre (planın altı).
  final double y;

  const MapPoint(this.x, this.y);

  @override
  String toString() => '(${x.toStringAsFixed(2)}, ${y.toStringAsFixed(2)})';
}

/// [nodes] (tek kat) için konumlar. [connections] bütün grafik olabilir;
/// yalnızca iki ucu [nodes] içinde olanlar kullanılır.
Map<int, MapPoint> layoutFloor(
  List<NavigationNode> nodes,
  List<NodeConnections> connections,
) {
  final ids = {for (final n in nodes) n.id!};
  final edges = <int, List<NodeConnections>>{};
  for (final c in connections) {
    if (c.heading == null) continue;
    if (!ids.contains(c.startNodeId) || !ids.contains(c.destinationNodeId)) {
      continue;
    }
    edges.putIfAbsent(c.startNodeId, () => []).add(c);
  }

  final placed = <int, MapPoint>{};
  final unplaced = <int>[];
  var offsetX = 0.0;
  for (final n in nodes) {
    final root = n.id!;
    if (placed.containsKey(root)) continue;
    if (!edges.containsKey(root)) {
      unplaced.add(root);
      continue;
    }
    // Yeni bir bağlı parça: öncekilerin sağına yerleştirilir.
    final component = <int, MapPoint>{root: const MapPoint(0, 0)};
    final queue = [root];
    while (queue.isNotEmpty) {
      final id = queue.removeAt(0);
      final from = component[id]!;
      for (final c in edges[id] ?? const <NodeConnections>[]) {
        if (component.containsKey(c.destinationNodeId) ||
            placed.containsKey(c.destinationNodeId)) {
          continue;
        }
        final rad = c.heading! * math.pi / 180;
        component[c.destinationNodeId] = MapPoint(
          from.x + c.distance * math.sin(rad),
          from.y - c.distance * math.cos(rad),
        );
        queue.add(c.destinationNodeId);
      }
    }
    final minX = component.values.map((p) => p.x).reduce(math.min);
    final maxX = component.values.map((p) => p.x).reduce(math.max);
    for (final MapEntry(:key, :value) in component.entries) {
      placed[key] = MapPoint(value.x - minX + offsetX, value.y);
    }
    offsetX += maxX - minX + 6;
  }

  // Yönsüz/bağlantısız noktalar: çizimin altına, 4 m aralıkla.
  final bottom = placed.isEmpty
      ? 0.0
      : placed.values.map((p) => p.y).reduce(math.max) + 6;
  final loose = [
    for (final id in unplaced)
      if (!placed.containsKey(id)) id,
  ];
  for (final (i, id) in loose.indexed) {
    placed[id] = MapPoint(i * 4.0, bottom);
  }
  return placed;
}
