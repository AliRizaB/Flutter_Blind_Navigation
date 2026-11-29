import 'package:flutter_blind_navigation/service/database_service.dart';

// UYARI: Bu düğümler, UID'ler ve mesafeler yalnızca test verisidir.
// Gerçek binaya, gerçek etiketlere veya ölçülmüş koridorlara ait değildir.

const girisUid = '04:00:00:00:00:00:01';
const koridorUid = '04:00:00:00:00:00:02';
const kutuphaneUid = '04:00:00:00:00:00:03';

const girisId = 1;
const koridorId = 2;
const kutuphaneId = 3;
const tuvalet1Id = 4;
const tuvalet2Id = 5;
const kantinId = 6;

Map<String, Object?> _node(int id, String name, String uid) => {
  DBConstants.nodeId: id,
  DBConstants.nodeName: name,
  DBConstants.nodeNfcId: uid,
};

Map<String, Object?> _edge(
  int id,
  int from,
  int to,
  double meters,
  String direction,
) => {
  DBConstants.connectionId: id,
  DBConstants.startNodeId: from,
  DBConstants.destinationNodeId: to,
  DBConstants.distanceMeters: meters,
  DBConstants.direction: direction,
};

/// Giriş → Koridor A → Kütüphane yönlü yolu; iki aynı adlı "Tuvalet";
/// Kantin'den Giriş'e tek yönlü bağlantı (Giriş'ten Kantin'e yol yok).
Map<String, List<Map<String, Object?>>> routeFixtureTables() => {
  DBConstants.nodeTable: [
    _node(girisId, 'Giriş', girisUid),
    _node(koridorId, 'Koridor A', koridorUid),
    _node(kutuphaneId, 'Kütüphane', kutuphaneUid),
    _node(tuvalet1Id, 'Tuvalet', '04:00:00:00:00:00:04'),
    _node(tuvalet2Id, 'Tuvalet', '04:00:00:00:00:00:05'),
    _node(kantinId, 'Kantin', '04:00:00:00:00:00:06'),
  ],
  DBConstants.connectionTable: [
    _edge(1, girisId, koridorId, 5, 'forward'),
    _edge(2, koridorId, kutuphaneId, 7.5, 'right'),
    _edge(3, kantinId, girisId, 10, 'left'),
    _edge(4, koridorId, tuvalet1Id, 3, 'left'),
    _edge(5, koridorId, tuvalet2Id, 4, 'up_stairs'),
  ],
};
