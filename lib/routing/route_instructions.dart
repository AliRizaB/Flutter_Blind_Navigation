import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';

/// Metreyi okunacak biçimde yazar: `5`, `2,5` (İngilizcede `2.5`). Ondalığa yuvarlar;
/// küçük pay, toplamlardaki kayan nokta hatasının (13,75 → 13,7499…)
/// yuvarlamayı değiştirmesini önler.
String formatMeters(double meters) {
  final rounded = (meters * 10 + 1e-6).round() / 10;
  if (rounded == rounded.roundToDouble()) return rounded.toInt().toString();
  return rounded.toStringAsFixed(1).replaceAll('.', l10n.decimalSeparator);
}

/// Metreyi yaklaşık adıma çevirir (en az 1 adım).
int approxSteps(double meters, double stepLengthMeters) =>
    (meters / stepLengthMeters).round().clamp(1, 1 << 30);

/// "5 metre" ya da adım uzunluğu verildiyse "5 metre (yaklaşık 8 adım)".
/// Metrenin önünde "yaklaşık" yoktur; yalnızca adım sayısı yaklaşıktır.
String formatDistance(double meters, [double? stepLengthMeters]) =>
    l10n.distance(
      formatMeters(meters),
      stepLengthMeters == null || stepLengthMeters <= 0
          ? null
          : approxSteps(meters, stepLengthMeters),
    );

/// Rotayı ekranda satır satır gösterilecek ve aynı sırayla seslendirilecek
/// kısa Türkçe talimatlara çevirir.
///
/// İlk satır özet, sonraki her satır bir bağlantıdır. Birden çok adım varsa
/// adımlar "İlk önce", "Sonra" ve "Son olarak" ile başlar. Bir bağlantının
/// [TurnDirection] değeri o bağlantının başladığı noktada yapılacak hareketi,
/// `distance` ise bağlantının hedef düğümüne kadar olan mesafeyi verir.
/// Yer adları [spokenPlaceName] ile okunur ("103" → "103 numaralı oda").
/// [stepLengthMeters] verilirse mesafelere yaklaşık adım sayısı eklenir.
/// Bağlantının uyarı notu ("Dikkat: eşik var") o adımın sonuna eklenir.
/// Son bağlantıda kapı tarafı kayıtlıysa varış noktasına eklenir
/// ("..., sağınızdaki kapı").
///
/// [route] boş olmamalıdır (başlangıç = hedef durumu ayrıca ele alınır).
List<String> buildRouteInstructions({
  required RouteResult route,
  required Map<int, NavigationNode> nodesById,
  required NavigationNode destination,
  double? stepLengthMeters,
}) {
  assert(!route.isEmpty, 'Boş rota için talimat üretilmez.');
  final steps = route.connections;
  final lines = <String>[
    l10n.routeReady(
      shortPlaceName(destination.name),
      formatDistance(route.totalDistanceMeters, stepLengthMeters),
    ),
  ];
  for (var i = 0; i < steps.length; i++) {
    final step = steps[i];
    final node = nodesById[step.destinationNodeId];
    final next = node == null
        ? l10n.pointNumber(step.destinationNodeId)
        : shortPlaceName(node.name);
    final isLast = i == steps.length - 1;
    final movement = _movement(
      step.direction,
      formatDistance(step.distance, stepLengthMeters),
      formatMeters(step.distance),
    );
    final prefix = steps.length == 1
        ? ''
        : i == 0
        ? l10n.firstPrefix
        : isLast
        ? l10n.lastPrefix
        : l10n.thenPrefix;
    final door = isLast ? step.doorSide : null;
    lines.add(
      '$prefix${prefix.isEmpty ? movement : _lowerFirst(movement)} '
      '${isLast ? l10n.arrivalPoint(next) : l10n.nextPoint(next)}'
      '${door == null ? '' : ', ${l10n.door(door)}'}.'
      '${step.note == null ? '' : ' ${_sentence(step.note!)}'}',
    );
  }
  return lines;
}

/// İlk harfi Türkçe kurala göre küçültür ("İleri" → "ileri").
String _lowerFirst(String text) {
  if (text.isEmpty) return text;
  final first = switch (text[0]) {
    'I' => 'ı',
    'İ' => 'i',
    final c => c.toLowerCase(),
  };
  return '$first${text.substring(1)}';
}

/// Not metnini cümle olarak bitirir ("Dikkat: eşik var" → "...var.").
String _sentence(String note) {
  final t = note.trim();
  return RegExp(r'[.!?]$').hasMatch(t) ? t : '$t.';
}

/// [distance]: "5 metre (yaklaşık 8 adım)"; merdiven ve asansörde adım
/// anlamsız olduğundan yalnızca [meters] kullanılır.
String _movement(TurnDirection direction, String distance, String meters) {
  return switch (direction) {
    TurnDirection.forward => l10n.moveForward(distance),
    TurnDirection.left ||
    TurnDirection.right ||
    TurnDirection.backward => l10n.moveTurn(direction, distance),
    TurnDirection.upStairs ||
    TurnDirection.downStairs ||
    TurnDirection.upElevator ||
    TurnDirection.downElevator => l10n.moveFloor(direction, meters),
  };
}

/// Hedefin NFC etiketi okununca ekranda gösterilecek ve seslendirilecek mesaj.
String buildArrivalMessage(NavigationNode destination) {
  final base = l10n.arrivedFull(destination.name);
  final note = destination.arrivalNote?.trim() ?? '';
  if (note.isEmpty) return base;
  final sentence = RegExp(r'[.!?]$').hasMatch(note) ? note : '$note.';
  return '$base $sentence';
}
