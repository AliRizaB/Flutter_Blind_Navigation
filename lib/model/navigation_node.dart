import 'package:flutter_blind_navigation/service/database_service.dart';

class NavigationNode {
  int? id;
  final String name;
  final String nfcId;

  final String? arrivalNote;

  /// Kat numarası; zemin kat 0. Eski kayıtlarda bilinmiyorsa `null`.
  final int? floor;

  /// Kapı numarası; baştaki sıfırlar ve harfler korunsun diye metindir.
  final String? doorNumber;

  NavigationNode({
    required this.id,
    required this.name,
    required this.nfcId,
    this.arrivalNote,
    this.floor,
    this.doorNumber,
  });

  factory NavigationNode.fromMap(Map<String, dynamic> map) {
    return NavigationNode(
      id: map[DBConstants.nodeId] as int?,
      name: map[DBConstants.nodeName] as String,
      nfcId: map[DBConstants.nodeNfcId] as String,
      arrivalNote: map[DBConstants.nodeArrivalNote] as String?,
      floor: map[DBConstants.nodeFloor] as int?,
      doorNumber: map[DBConstants.nodeDoorNumber] as String?,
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
    };
  }
}
