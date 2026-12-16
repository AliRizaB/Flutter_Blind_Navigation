import 'package:flutter_blind_navigation/service/database_service.dart';

// Elimizdeki gerçek NFC kartları. UID'ler telefonun okuduğu hâliyle
// (büyük harf, iki nokta ile ayrılmış hex) yazılmıştır.
//
// Adlar ve bağlantılar tool/field_seed.json ile aynıdır (bkz.
// nfc_uid_format_test.dart). Mesafeler test verisidir, ölçülmüş değildir.
//
//   A  Profesör Ali Veli'nin Odası
//   |  5 m düz, kapı solda (geri: 5 m geri dönün, kapı sağda)
//   B  Toplantı Odası 1
//   |  3 m sağa, kapı sağda (geri: 3 m geri dönün, kapı solda)
//   C  103 ("103 numaralı oda")
//
// "Kapı" = o noktaya o yoldan varınca hedefin kapısının tarafı.

const cardAUid = '04:95:C2:51:CC:2A:81';
const cardBUid = '04:AB:EC:50:CC:2A:81';
const cardCUid = 'E4:BC:A8:D2';

const roomAName = "Profesör Ali Veli'nin Odası";
const roomBName = 'Toplantı Odası 1';
const roomCName = '103';

/// Kartların ham UID baytları (7 baytlık NTAG ve 4 baytlık MIFARE).
const cardABytes = [0x04, 0x95, 0xC2, 0x51, 0xCC, 0x2A, 0x81];
const cardBBytes = [0x04, 0xAB, 0xEC, 0x50, 0xCC, 0x2A, 0x81];
const cardCBytes = [0xE4, 0xBC, 0xA8, 0xD2];

const roomAId = 1;
const roomBId = 2;
const roomCId = 3;

Map<String, Object?> _edge(
  int id,
  int from,
  int to,
  double m,
  String dir,
  String door,
) => {
  DBConstants.connectionId: id,
  DBConstants.startNodeId: from,
  DBConstants.destinationNodeId: to,
  DBConstants.distanceMeters: m,
  DBConstants.direction: dir,
  DBConstants.doorSide: door,
};

Map<String, List<Map<String, Object?>>> realCardTables() => {
  DBConstants.nodeTable: [
    for (final (id, name, uid) in [
      (roomAId, roomAName, cardAUid),
      (roomBId, roomBName, cardBUid),
      (roomCId, roomCName, cardCUid),
    ])
      {
        DBConstants.nodeId: id,
        DBConstants.nodeName: name,
        DBConstants.nodeNfcId: uid,
      },
  ],
  DBConstants.connectionTable: [
    _edge(1, roomAId, roomBId, 5, 'forward', 'left'),
    _edge(2, roomBId, roomAId, 5, 'backward', 'right'),
    _edge(3, roomBId, roomCId, 3, 'right', 'right'),
    _edge(4, roomCId, roomBId, 3, 'backward', 'left'),
  ],
};
