import 'package:flutter_blind_navigation/service/database_service.dart';

/// Noktanın türü. Veritabanında `node_kind` sütununda [dbValue] olarak
/// saklanır; izin verilen değerler `DatabaseService._onCreate` içindeki
/// CHECK kısıtında da yazılıdır. **Değer eklenir veya adı değişirse CHECK'i,
/// şema sürümünü ve geçişi (`onUpgrade`) de güncelleyin.**
enum NodeKind {
  room('room', 'Kapıya sırtınızı verin'),
  entrance('entrance', 'Giriş kapısına sırtınızı verin'),
  elevator('elevator', 'Asansör kapısına sırtınızı verin'),
  stairs('stairs', 'Merdivene sırtınızı verin'),

  /// Etiketsiz ara nokta (koridor dönüşü, kapı hizası). Sesli hedef olarak
  /// seçilemez ve başlangıç olamaz.
  waypoint('waypoint', null);

  final String dbValue;

  /// Rotanın ilk adımında kullanıcının duruşunu tarif eden cümle. Bu
  /// duruşta kullanıcının baktığı plan yönü [NavigationNode.facingHeading].
  final String? facingPhrase;

  const NodeKind(this.dbValue, this.facingPhrase);

  /// Kat değiştirmek için kullanılabilen türler.
  bool get isTransition => this == elevator || this == stairs;

  static NodeKind? fromDb(String? value) =>
      NodeKind.values.where((k) => k.dbValue == value).firstOrNull;
}

class NavigationNode {
  int? id;
  final String name;

  /// NFC etiketinin UID'si. Etiketi henüz eşleştirilmemiş noktalarda ve
  /// etiketsiz ara noktalarda `null`.
  final String? nfcId;

  final String? arrivalNote;

  /// Kat numarası; zemin kat 0. Eski kayıtlarda bilinmiyorsa `null`.
  final int? floor;

  /// Kapı numarası; baştaki sıfırlar ve harfler korunsun diye metindir.
  final String? doorNumber;

  /// Saha dosyasındaki sabit konum kimliği (ör. `P104`). UID'den bağımsızdır;
  /// etiket sonradan bağlanınca nokta bununla bulunur.
  final String? key;

  /// Kat planındaki referans kodu (ör. `MA-Z-4`). Kullanıcıya okunmaz.
  final String? planCode;

  final NodeKind? kind;

  /// Kullanıcı [NodeKind.facingPhrase] ile tarif edilen duruştayken baktığı
  /// plan yönü, derece: 0 planın üstü, 90 sağı, 180 altı, 270 solu.
  final int? facingHeading;

  /// Aynı asansörün/merdivenin farklı katlardaki noktaları aynı grubu taşır.
  final String? transitionGroup;

  /// Yalnızca merdivende: bu noktadan merdiveni çıkma/inme talimatı
  /// ("Önünüzde 10 basamak var..."). Olduğu gibi okunur; boşsa genel
  /// "yukarı/aşağı merdiven" cümlesi kullanılır.
  final String? stairsGuidance;

  NavigationNode({
    required this.id,
    required this.name,
    this.nfcId,
    this.arrivalNote,
    this.floor,
    this.doorNumber,
    this.key,
    this.planCode,
    this.kind,
    this.facingHeading,
    this.transitionGroup,
    this.stairsGuidance,
  });

  bool get isWaypoint => kind == NodeKind.waypoint;

  /// Merdivenlere NFC kartı konmaz: kartsızlık bu noktalarda eksik değil,
  /// tasarımdır. Konum merdivende kart okutularak doğrulanamaz.
  bool get isCardless => kind == NodeKind.stairs;

  factory NavigationNode.fromMap(Map<String, dynamic> map) {
    return NavigationNode(
      id: map[DBConstants.nodeId] as int?,
      name: map[DBConstants.nodeName] as String,
      nfcId: map[DBConstants.nodeNfcId] as String?,
      arrivalNote: map[DBConstants.nodeArrivalNote] as String?,
      floor: map[DBConstants.nodeFloor] as int?,
      doorNumber: map[DBConstants.nodeDoorNumber] as String?,
      key: map[DBConstants.nodeKey] as String?,
      planCode: map[DBConstants.nodePlanCode] as String?,
      kind: NodeKind.fromDb(map[DBConstants.nodeKind] as String?),
      facingHeading: map[DBConstants.nodeFacingHeading] as int?,
      transitionGroup: map[DBConstants.nodeTransitionGroup] as String?,
      stairsGuidance: map[DBConstants.nodeStairsGuidance] as String?,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) DBConstants.nodeId: id,
      DBConstants.nodeName: name,
      DBConstants.nodeNfcId: nfcId,
      DBConstants.nodeArrivalNote: arrivalNote,
      DBConstants.nodeFloor: floor,
      DBConstants.nodeDoorNumber: doorNumber,
      DBConstants.nodeKey: key,
      DBConstants.nodePlanCode: planCode,
      DBConstants.nodeKind: kind?.dbValue,
      DBConstants.nodeFacingHeading: facingHeading,
      DBConstants.nodeTransitionGroup: transitionGroup,
      DBConstants.nodeStairsGuidance: stairsGuidance,
    };
  }
}
