import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';

/// Metreyi Türkçe okunacak biçimde yazar: `5`, `2,5`. Ondalığa yuvarlar;
/// küçük pay, toplamlardaki kayan nokta hatasının (13,75 → 13,7499…)
/// yuvarlamayı değiştirmesini önler.
String formatMeters(double meters) {
  final rounded = (meters * 10 + 1e-6).round() / 10;
  if (rounded == rounded.roundToDouble()) return rounded.toInt().toString();
  return rounded.toStringAsFixed(1).replaceAll('.', ',');
}

/// Rotayı ekranda satır satır gösterilecek ve aynı sırayla seslendirilecek
/// kısa Türkçe talimatlara çevirir.
///
/// İlk satır özet, sonraki her satır bir bağlantıdır. Bir bağlantının
/// [TurnDirection] değeri o bağlantının başladığı noktada yapılacak hareketi,
/// `distance` ise bağlantının hedef düğümüne kadar olan mesafeyi verir.
///
/// [route] boş olmamalıdır (başlangıç = hedef durumu ayrıca ele alınır).
List<String> buildRouteInstructions({
  required RouteResult route,
  required Map<int, NavigationNode> nodesById,
  required NavigationNode destination,
}) {
  assert(!route.isEmpty, 'Boş rota için talimat üretilmez.');
  final steps = route.connections;
  final lines = <String>[
    '${destination.name} için rota hazır. '
        'Toplam ${formatMeters(route.totalDistanceMeters)} metre, '
        '${steps.length} adım.',
  ];
  for (var i = 0; i < steps.length; i++) {
    final step = steps[i];
    final next =
        nodesById[step.destinationNodeId]?.name ??
        '${step.destinationNodeId} numaralı nokta';
    final isLast = i == steps.length - 1;
    lines.add(
      '${i + 1}. ${_movement(step.direction, formatMeters(step.distance))} '
      '${isLast ? 'Varış noktası' : 'Sonraki nokta'}: $next.',
    );
  }
  return lines;
}

String _movement(TurnDirection direction, String meters) {
  return switch (direction) {
    TurnDirection.forward => '$meters metre düz ilerleyin.',
    TurnDirection.left || TurnDirection.right || TurnDirection.backward =>
      '${direction.ttsPhrase} ve $meters metre ilerleyin.',
    TurnDirection.upStairs ||
    TurnDirection.downStairs ||
    TurnDirection.upElevator ||
    TurnDirection.downElevator => '${direction.ttsPhrase} ($meters metre).',
  };
}

/// Hedefin NFC etiketi okununca ekranda gösterilecek ve seslendirilecek mesaj.
String buildArrivalMessage(NavigationNode destination) {
  final base = 'Hedefe ulaştınız: ${destination.name}.';
  final note = destination.arrivalNote?.trim() ?? '';
  if (note.isEmpty) return base;
  final sentence = RegExp(r'[.!?]$').hasMatch(note) ? note : '$note.';
  return '$base $sentence';
}
