import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

enum TurnDirection {
  left('left', 'Sol'),
  right('right', 'Sağ'),
  forward('forward', 'İleri'),
  backward('backward', 'Geri'),
  upStairs('up_stairs', 'Merdiven Yukarı'),
  downStairs('down_stairs', 'Merdiven Aşağı'),
  upElevator('up_elevator', 'Asansör Yukarı'),
  downElevator('down_elevator', 'Asansör Aşağı');

  final String dbValue;

  /// Hata ayıklama ekranlarındaki kısa Türkçe ad.
  final String shortLabel;

  const TurnDirection(this.dbValue, this.shortLabel);

  /// Seçili dildeki konuşma cümlesi ("Sola dönün").
  String get ttsPhrase => l10n.turn(this);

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
  left('left'),
  right('right'),
  front('front');

  final String dbValue;

  const DoorSide(this.dbValue);

  /// Seçili dildeki ifade ("solunuzdaki kapı").
  String get phrase => l10n.door(this);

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
