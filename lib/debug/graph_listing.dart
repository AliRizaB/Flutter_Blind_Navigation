import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';

/// Geliştirici ekranı için veritabanındaki noktaların ve bağlantıların
/// okunabilir dökümü. Saf Dart; kullanıcıya okunmaz.

/// Noktanın kart durumu; geliştirici haritasında renkle gösterilir.
enum CardState {
  /// Kartı bağlı (yeşil).
  ready('Kart hazır'),

  /// Kart konacak ama UID henüz bağlanmadı (sarı).
  needsCard('Kart bekliyor'),

  /// Kart konmayacak: ara nokta veya merdiven (kırmızı).
  noCard('Kart yok (tasarım)');

  final String label;

  const CardState(this.label);
}

CardState cardStateOf(NavigationNode n) {
  if (n.nfcId != null) return CardState.ready;
  if (n.kind == NodeKind.waypoint || n.isCardless) return CardState.noCard;
  return CardState.needsCard;
}

/// Özet: nokta sayısı (kartlı / kart bekleyen / ara nokta / kartsız
/// merdiven ve asansör) ve bağlantı sayısı.
String describeGraphSummary(
  List<NavigationNode> nodes,
  List<NodeConnections> connections,
) {
  final waypoints = nodes.where((n) => n.kind == NodeKind.waypoint).length;
  final stairs = nodes.where((n) => n.isCardless && n.nfcId == null).length;
  final tagged = nodes.where((n) => n.nfcId != null).length;
  final unbound = nodes.length - waypoints - stairs - tagged;
  return 'Noktalar: ${nodes.length} ($tagged kartlı, $unbound kart '
      'bekliyor, $stairs kartsız merdiven/asansör, $waypoints ara nokta). '
      'Bağlantılar: ${connections.length}.';
}

/// Bir noktanın tek satırlık özeti. Kart noktalarında UID, ara noktalarda
/// "ara nokta" yazar; kartı bağlanmamışsa açıkça belirtilir.
String describeNode(NavigationNode n) {
  final isWaypoint = n.kind == NodeKind.waypoint;
  return [
    '#${n.id} ${n.name}',
    n.kind?.dbValue ?? 'tür yok',
    'kat ${n.floor ?? '-'}',
    if (n.key != null) 'key ${n.key}',
    if (isWaypoint)
      'ara nokta (kartsız)'
    else if (n.nfcId != null)
      'UID ${n.nfcId}'
    else if (n.isCardless)
      n.kind == NodeKind.elevator ? 'kartsız asansör' : 'kartsız merdiven'
    else
      'KART BAĞLANMAMIŞ',
    if (n.doorNumber != null) 'kapı ${n.doorNumber}',
    if (n.facingHeading != null) 'bakış ${n.facingHeading}°',
    if (n.transitionGroup != null) 'geçiş ${n.transitionGroup}',
    if (n.planCode != null) 'plan ${n.planCode}',
    if (n.arrivalNote != null) 'not: ${n.arrivalNote}',
    if (n.stairsGuidance != null) 'talimat: ${n.stairsGuidance}',
  ].join(' · ');
}

/// Bir yönlü bağlantının tek satırlık özeti: "A → B · 4.5 m · yön 270°".
/// Plan yönü yoksa sabit hareket ([TurnDirection]) yazılır.
String describeConnection(
  NodeConnections c,
  Map<int, NavigationNode> nodesById,
) {
  String name(int id) => nodesById[id]?.name ?? '#$id';
  return [
    '${name(c.startNodeId)} → ${name(c.destinationNodeId)}',
    '${_meters(c.distance)} m',
    c.heading != null
        ? 'yön ${c.heading}°'
        : 'hareket ${c.direction.shortLabel}',
    if (c.doorSide != null) 'kapı ${c.doorSide!.dbValue}',
    if (c.note != null) 'not: ${c.note}',
  ].join(' · ');
}

/// Noktalar kata göre gruplanır (kat sırasıyla), grup içinde `node_id`
/// sırası korunur.
Map<int?, List<NavigationNode>> nodesByFloor(List<NavigationNode> nodes) {
  final floors = {for (final n in nodes) n.floor}.toList()
    ..sort((a, b) => (a ?? -999).compareTo(b ?? -999));
  return {
    for (final f in floors)
      f: [
        for (final n in nodes)
          if (n.floor == f) n,
      ],
  };
}

String _meters(double m) =>
    m == m.roundToDouble() ? m.toStringAsFixed(0) : m.toStringAsFixed(2);
