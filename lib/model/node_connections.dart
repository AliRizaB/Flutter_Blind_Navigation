import 'package:flutter_blind_navigation/service/database_service.dart';

enum TurnDirection {
  left('left', 'Sola dönün', 'Sol'),
  right('right', 'Sağa dönün', 'Sağ'),
  forward('forward', 'Düz ilerleyin', 'İleri'),
  backward('backward', 'Geri dönün', 'Geri'),
  upStairs('up_stairs', 'Merdivenden yukarı çıkın', 'Merdiven Yukarı'),
  downStairs('down_stairs', 'Merdivenden aşağı inin', 'Merdiven Aşağı'),
  upElevator('up_elevator', 'Asansörle yukarı çıkın', 'Asansör Yukarı'),
  downElevator('down_elevator', 'Asansörle aşağı inin', 'Asansör Aşağı');

  final String dbValue;
  final String ttsPhrase;
  final String shortLabel;

  const TurnDirection(this.dbValue, this.ttsPhrase, this.shortLabel);

  String toDb() => dbValue;

  static TurnDirection fromDb(String value) {
    return TurnDirection.values.firstWhere(
      (e) => e.dbValue == value,
      orElse: () => TurnDirection.forward,
    );
  }
}

/// Bağlantının sonunda (hedef düğüme varınca) hedefin kapısı nerede?
///
/// NFC etiketi yalnızca kimlik verir; kullanıcının hangi yönden geldiğini
/// bilemez. Bu yüzden kapı tarafı düğüme değil, o düğüme varılan
/// bağlantıya yazılır: A → C ile gelince sağda olan kapı, öbür uçtan
/// gelince solda kalır.
enum DoorSide {
  left('left', 'solunuzdaki kapı'),
  right('right', 'sağınızdaki kapı'),
  front('front', 'karşınızdaki kapı');

  final String dbValue;
  final String phrase;

  const DoorSide(this.dbValue, this.phrase);

  /// Bilinmeyen veya boş değer `null` döner (kapı tarafı söylenmez).
  static DoorSide? fromDb(String? value) =>
      DoorSide.values.where((e) => e.dbValue == value).firstOrNull;
}

class NodeConnections {
  final int? id;
  final int startNodeId;
  final int destinationNodeId;
  final double distance;

  /// Başlangıç noktasında yapılacak hareket. [heading] verilmiş yatay
  /// bağlantılarda kullanılmaz (dönüş, ardışık yönlerden hesaplanır);
  /// geriye dönük uyum için `forward` saklanır.
  final TurnDirection direction;

  /// Bağlantı boyunca yürüme yönü, plan derecesi: 0 planın üstü, 90 sağı,
  /// 180 altı, 270 solu. Eski verilerde `null`.
  final int? heading;

  /// Hedefe bu bağlantıyla varınca kapının tarafı; bilinmiyorsa `null`.
  final DoorSide? doorSide;

  /// Bu yolda okunacak uyarı ("Dikkat: eşik var"); yoksa `null`.
  final String? note;

  NodeConnections({
    this.id,
    required this.startNodeId,
    required this.destinationNodeId,
    required this.distance,
    required this.direction,
    this.heading,
    this.doorSide,
    this.note,
  });

  factory NodeConnections.fromMap(Map<String, dynamic> map) {
    return NodeConnections(
      id: map[DBConstants.connectionId] as int?,
      startNodeId: map[DBConstants.startNodeId] as int,
      destinationNodeId: map[DBConstants.destinationNodeId] as int,
      distance: (map[DBConstants.distanceMeters] as num).toDouble(),
      direction: TurnDirection.fromDb(map[DBConstants.direction] as String),
      heading: map[DBConstants.heading] as int?,
      doorSide: DoorSide.fromDb(map[DBConstants.doorSide] as String?),
      note: switch ((map[DBConstants.connectionNote] as String?)?.trim()) {
        null || '' => null,
        final n => n,
      },
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) DBConstants.connectionId: id,
      DBConstants.startNodeId: startNodeId,
      DBConstants.destinationNodeId: destinationNodeId,
      DBConstants.distanceMeters: distance,
      DBConstants.direction: direction.toDb(),
      if (heading != null) DBConstants.heading: heading,
      if (doorSide != null) DBConstants.doorSide: doorSide!.dbValue,
      if (note != null) DBConstants.connectionNote: note,
    };
  }
}
