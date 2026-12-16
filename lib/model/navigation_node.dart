import 'package:flutter_blind_navigation/service/database_service.dart';

class NavigationNode {
  int? id;
  final String name;
  final String nfcId;

  /// Bu noktada okunacak uyarı ("Dikkat: merdiven başı"); yoksa `null`.
  final String? note;

  NavigationNode({
    required this.id,
    required this.name,
    required this.nfcId,
    this.note,
  });

  factory NavigationNode.fromMap(Map<String, dynamic> map) {
    return NavigationNode(
      id: map[DBConstants.nodeId] as int?,
      name: map[DBConstants.nodeName] as String,
      nfcId: map[DBConstants.nodeNfcId] as String,
      note: _nonEmpty(map[DBConstants.nodeNote] as String?),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      if (id != null) DBConstants.nodeId: id,
      DBConstants.nodeName: name,
      DBConstants.nodeNfcId: nfcId,
      if (note != null) DBConstants.nodeNote: note,
    };
  }

  static String? _nonEmpty(String? s) =>
      (s == null || s.trim().isEmpty) ? null : s.trim();
}
