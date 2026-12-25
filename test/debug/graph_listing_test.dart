import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/debug/graph_listing.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';

void main() {
  final room = NavigationNode(
    id: 1,
    name: 'P104',
    nfcId: '04:A1:2B:9C',
    floor: 0,
    doorNumber: 'P104',
    key: 'Z_P104',
    kind: NodeKind.room,
    facingHeading: 180,
  );
  // Asansörler artık kartsız; kart bekleyen örnek bir oda.
  final unbound = NavigationNode(
    id: 2,
    name: 'P101',
    floor: 0,
    key: 'P101',
    kind: NodeKind.room,
  );
  final elevator = NavigationNode(
    id: 6,
    name: 'Zemin kat batı asansör',
    floor: 0,
    kind: NodeKind.elevator,
    transitionGroup: 'BATI_ASANSOR',
  );
  final waypoint = NavigationNode(
    id: 3,
    name: 'P101 koridoru köşesi',
    floor: 0,
    kind: NodeKind.waypoint,
  );
  final upstairs = NavigationNode(
    id: 4,
    name: 'P204',
    nfcId: '04:FF',
    floor: 1,
    kind: NodeKind.room,
  );
  final stairs = NavigationNode(
    id: 5,
    name: 'Zemin kat batı merdiveni',
    floor: 0,
    kind: NodeKind.stairs,
    transitionGroup: 'BATI_MERDIVEN',
    stairsGuidance: 'Önünüzde 10 basamak var.',
  );
  final nodes = [upstairs, room, unbound, waypoint];

  // Merdivenler ve asansörler kartsız (tasarım): "kart bekliyor" sayılmaz,
  // ayrı yazılır.
  test('özet: kartlı, kart bekleyen, kartsız merdiven/asansör ve ara nokta '
      'sayıları', () {
    expect(
      describeGraphSummary(nodes, [
        NodeConnections(
          startNodeId: 1,
          destinationNodeId: 3,
          distance: 2,
          direction: TurnDirection.forward,
        ),
      ]),
      'Noktalar: 4 (2 kartlı, 1 kart bekliyor, 0 kartsız merdiven/asansör, 1 '
      'ara nokta). Bağlantılar: 1.',
    );
    expect(
      describeGraphSummary([...nodes, stairs, elevator], const []),
      'Noktalar: 6 (2 kartlı, 1 kart bekliyor, 2 kartsız merdiven/asansör, 1 '
      'ara nokta). Bağlantılar: 0.',
    );
  });

  test('kart durumu: yeşil hazır, sarı bekliyor, kırmızı kart yok', () {
    expect(cardStateOf(room), CardState.ready);
    expect(cardStateOf(unbound), CardState.needsCard);
    expect(cardStateOf(waypoint), CardState.noCard);
    expect(cardStateOf(stairs), CardState.noCard);
    expect(cardStateOf(elevator), CardState.noCard);
    expect(describeNode(elevator), contains('kartsız asansör'));
    expect(describeNode(stairs), contains('kartsız merdiven'));
    expect(describeNode(stairs), contains('talimat: Önünüzde 10 basamak var.'));
  });

  test('nokta satırları', () {
    expect(
      describeNode(room),
      '#1 P104 · room · kat 0 · key Z_P104 · UID 04:A1:2B:9C · kapı P104 · '
      'bakış 180°',
    );
    expect(describeNode(unbound), contains('KART BAĞLANMAMIŞ'));
    expect(describeNode(elevator), contains('geçiş BATI_ASANSOR'));
    expect(describeNode(waypoint), contains('ara nokta (kartsız)'));
  });

  test('bağlantı satırı: plan yönü, yoksa sabit hareket', () {
    final byId = {for (final n in nodes) n.id!: n};
    expect(
      describeConnection(
        NodeConnections(
          startNodeId: 3,
          destinationNodeId: 1,
          distance: 13.8,
          direction: TurnDirection.forward,
          heading: 270,
          doorSide: DoorSide.right,
          note: 'Dikkat: eşik var.',
        ),
        byId,
      ),
      'P101 koridoru köşesi → P104 · 13.80 m · yön 270° · kapı right · '
      'not: Dikkat: eşik var.',
    );
    expect(
      describeConnection(
        NodeConnections(
          startNodeId: 1,
          destinationNodeId: 99,
          distance: 5,
          direction: TurnDirection.left,
        ),
        byId,
      ),
      'P104 → #99 · 5 m · hareket Sol',
    );
  });

  test('kata göre gruplama kat sırasıyla', () {
    final grouped = nodesByFloor(nodes);
    expect(grouped.keys, [0, 1]);
    expect(grouped[0]!.map((n) => n.id), [1, 2, 3]);
  });
}
