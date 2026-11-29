import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/repository/node_repository.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

/// Yalnızca `query` çağrısını taklit eden sahte veritabanı.
///
/// `where`/`whereArgs` biçimini (`node_nfc_id = ?`) yorumlar ve bellekteki
/// satırlarda tam eşleşme arar. Gerçek SQLite davranışını değil, sorgunun
/// nasıl kurulduğunu ve sonucun nasıl eşlendiğini doğrular.
class _FakeDb implements DatabaseExecutor {
  final List<Map<String, Object?>> rows;
  final calls = <Map<String, Object?>>[];

  _FakeDb(this.rows);

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async {
    calls.add({
      'table': table,
      'where': where,
      'whereArgs': whereArgs,
      'limit': limit,
    });
    final column = where!.split(' = ').first;
    return rows
        .where((r) => r[column] == whereArgs!.single)
        .take(limit ?? rows.length)
        .toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

void main() {
  // Örnek UID'ler yalnızca test verisidir; gerçek etiket UID'leri değildir.
  const sampleUid = '04:A1:2B:9C:11:00:80';
  const otherUid = '04:FF:EE:DD:CC:BB:AA';

  late _FakeDb db;
  late NodeRepository repo;

  setUp(() {
    db = _FakeDb([
      {
        DBConstants.nodeId: 1,
        DBConstants.nodeName: 'Giriş',
        DBConstants.nodeNfcId: sampleUid,
      },
      {
        DBConstants.nodeId: 2,
        DBConstants.nodeName: 'Asansör',
        DBConstants.nodeNfcId: otherUid,
      },
    ]);
    repo = NodeRepository(db);
  });

  test('eşleşen UID ilgili düğümü döndürür', () async {
    final node = await repo.findByNfcId(sampleUid);

    expect(node, isNotNull);
    expect(node!.id, 1);
    expect(node.name, 'Giriş');
    expect(node.nfcId, sampleUid);
  });

  test('eşleşmeyen UID null döndürür', () async {
    expect(await repo.findByNfcId('04:00:00:00'), isNull);
  });

  test('UID SQL metnine gömülmez, parametre olarak geçer', () async {
    await repo.findByNfcId(sampleUid);

    expect(db.calls.single, {
      'table': DBConstants.nodeTable,
      'where': '${DBConstants.nodeNfcId} = ?',
      'whereArgs': [sampleUid],
      'limit': 1,
    });
  });
}
