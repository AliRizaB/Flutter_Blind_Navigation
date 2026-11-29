import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

/// `nodes` ve rota için `node_connections` tablosu sorguları.
///
/// [DatabaseExecutor] alır; böylece hem `Database` hem `Transaction` ile
/// çalışır ve testlerde gerçek veritabanı dosyası açılmadan kullanılabilir.
class NodeRepository {
  final DatabaseExecutor _db;

  NodeRepository(this._db);

  /// NFC UID'sine karşılık gelen düğümü döndürür; kayıt yoksa `null`.
  ///
  /// [nfcId], `NfcService`'in ürettiği biçimde olmalıdır: büyük harfli,
  /// iki nokta ile ayrılmış hex (ör. `04:A1:2B:9C`). Değer SQL'e
  /// parametre (`?`) olarak geçer, metne gömülmez.
  Future<NavigationNode?> findByNfcId(String nfcId) async {
    final rows = await _db.query(
      DBConstants.nodeTable,
      where: '${DBConstants.nodeNfcId} = ?',
      whereArgs: [nfcId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return NavigationNode.fromMap(rows.first);
  }

  /// Tüm düğümler, `node_id` sırasıyla.
  ///
  /// Hedef adı eşleştirmesi Dart tarafında yapılır: SQLite'ın `LOWER()`
  /// fonksiyonu Türkçe harfleri (İ/ı, Ş, Ç…) doğru küçültmez.
  Future<List<NavigationNode>> findAll() async {
    final rows = await _db.query(
      DBConstants.nodeTable,
      orderBy: DBConstants.nodeId,
    );
    return rows.map(NavigationNode.fromMap).toList();
  }

  /// Tüm yönlü bağlantılar (`node_connections`), `connection_id` sırasıyla.
  ///
  /// Satırlar olduğu gibi döner: A → B kaydı B → A üretmez; mesafe (metre)
  /// ve yön değişmeden [NodeConnections]'a aktarılır.
  Future<List<NodeConnections>> findAllConnections() async {
    final rows = await _db.query(
      DBConstants.connectionTable,
      orderBy: DBConstants.connectionId,
    );
    return rows.map(NodeConnections.fromMap).toList();
  }
}
