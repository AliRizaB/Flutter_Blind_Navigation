import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

/// Saha denemesi verisinin anahtarları (`--dart-define-from-file` ile verilir).
abstract class FieldSeedKeys {
  static const aName = 'FIELD_SEED_A_NAME';
  static const aUid = 'FIELD_SEED_A_UID';
  static const bName = 'FIELD_SEED_B_NAME';
  static const bUid = 'FIELD_SEED_B_UID';
  static const distanceMeters = 'FIELD_SEED_DISTANCE_METERS';
  static const direction = 'FIELD_SEED_DIRECTION';

  static const all = [aName, aUid, bName, bUid, distanceMeters, direction];
}

/// Saha verisi geçersiz; [errors] Türkçe ve kullanıcıya gösterilebilir.
class FieldSeedException implements Exception {
  final List<String> errors;

  FieldSeedException(this.errors);

  @override
  String toString() => 'Saha verisi geçersiz:\n- ${errors.join('\n- ')}';
}

/// İki kontrol noktası (A, B) ve aralarındaki tek yönlü A → B bağlantısı.
class FieldSeed {
  final String aName;
  final String aUid;
  final String bName;
  final String bUid;
  final double distanceMeters;
  final TurnDirection direction;

  const FieldSeed({
    required this.aName,
    required this.aUid,
    required this.bName,
    required this.bUid,
    required this.distanceMeters,
    required this.direction,
  });

  /// [values] anahtarlarını doğrular. Hiçbir anahtar dolu değilse `null`
  /// döner (saha verisi verilmemiş). Eksik/geçersiz değer varsa tüm hatalar
  /// tek bir [FieldSeedException] içinde fırlatılır.
  ///
  /// UID'ler yalnızca baştaki/sondaki boşluktan arındırılır; biçimleri
  /// değiştirilmez. Uygulama, NFC servisinin ürettiği metni olduğu gibi
  /// (`node_nfc_id = ?`) arar; bu yüzden UID, debug günlüğünde görünen
  /// hâliyle kopyalanmalıdır.
  static FieldSeed? fromValues(Map<String, String> values) {
    String read(String key) => (values[key] ?? '').trim();
    if (FieldSeedKeys.all.every((k) => read(k).isEmpty)) return null;

    final errors = <String>[];
    String required(String key, String label) {
      final value = read(key);
      if (value.isEmpty) {
        errors.add('$label boş ($key).');
      } else if (value.contains('<') || value.contains('>')) {
        errors.add('$label yer tutucu olarak kalmış: "$value" ($key).');
      }
      return value;
    }

    final aName = required(FieldSeedKeys.aName, 'A noktasının adı');
    final aUid = required(FieldSeedKeys.aUid, 'A noktasının UID\'si');
    final bName = required(FieldSeedKeys.bName, 'B noktasının adı');
    final bUid = required(FieldSeedKeys.bUid, 'B noktasının UID\'si');
    final rawDistance = required(FieldSeedKeys.distanceMeters, 'Mesafe');
    final rawDirection = required(FieldSeedKeys.direction, 'Yön');

    if (aUid.isNotEmpty && aUid == bUid) {
      errors.add(
        'Aynı UID iki noktaya verilmiş: "$aUid". '
        'A ve B farklı etiketler olmalı.',
      );
    }
    if (aName.isNotEmpty &&
        normalizePlaceName(aName) == normalizePlaceName(bName)) {
      errors.add(
        'A ve B aynı adı taşıyor: "$aName". Sesli hedef belirsiz kalır.',
      );
    }

    final distance = double.tryParse(rawDistance.replaceAll(',', '.'));
    if (rawDistance.isNotEmpty &&
        !errors.any((e) => e.contains(FieldSeedKeys.distanceMeters)) &&
        (distance == null || !distance.isFinite || distance <= 0)) {
      errors.add(
        'Geçersiz mesafe: "$rawDistance". Metre cinsinden 0\'dan büyük '
        'bir sayı girin (ör. 12.5).',
      );
    }

    final direction = TurnDirection.values
        .where((d) => d.dbValue == rawDirection)
        .firstOrNull;
    if (rawDirection.isNotEmpty &&
        !errors.any((e) => e.contains(FieldSeedKeys.direction)) &&
        direction == null) {
      errors.add(
        'Geçersiz yön: "$rawDirection". İzin verilenler: '
        '${TurnDirection.values.map((d) => d.dbValue).join(', ')}.',
      );
    }

    if (errors.isNotEmpty) throw FieldSeedException(errors);
    return FieldSeed(
      aName: aName,
      aUid: aUid,
      bName: bName,
      bUid: bUid,
      distanceMeters: distance!,
      direction: direction!,
    );
  }

  /// Derleme zamanında verilen `--dart-define` değerleri.
  static FieldSeed? fromEnvironment() => fromValues(const {
    FieldSeedKeys.aName: String.fromEnvironment(FieldSeedKeys.aName),
    FieldSeedKeys.aUid: String.fromEnvironment(FieldSeedKeys.aUid),
    FieldSeedKeys.bName: String.fromEnvironment(FieldSeedKeys.bName),
    FieldSeedKeys.bUid: String.fromEnvironment(FieldSeedKeys.bUid),
    FieldSeedKeys.distanceMeters: String.fromEnvironment(
      FieldSeedKeys.distanceMeters,
    ),
    FieldSeedKeys.direction: String.fromEnvironment(FieldSeedKeys.direction),
  });
}

/// [applyFieldSeed] sonucunda yapılanların Türkçe özeti.
class FieldSeedReport {
  final List<String> lines;

  const FieldSeedReport(this.lines);

  /// Veritabanında hiçbir şey değişmediyse `true`.
  bool get unchanged => lines.every((l) => l.contains('zaten kayıtlı'));
}

/// [seed]'i veritabanına yazar; tekrar çalıştırmak veri çoğaltmaz.
///
/// - Düğüm UID ile aranır. Yoksa eklenir; varsa yalnızca adı güncellenir.
/// - Aynı adı farklı bir UID ile taşıyan başka düğüm varsa hata verilir
///   (sesli hedef belirsiz kalırdı); o kayda dokunulmaz.
/// - Yalnızca A → B bağlantısı eklenir/güncellenir. B → A oluşturulmaz.
/// - İlgisiz düğüm ve bağlantılar değiştirilmez, hiçbir kayıt silinmez.
///
/// Atomik olması için bir `Transaction` içinde çağrılmalıdır.
Future<FieldSeedReport> applyFieldSeed(
  DatabaseExecutor db,
  FieldSeed seed,
) async {
  final nodes = await db.query(DBConstants.nodeTable);

  final conflicts = <String>[];
  for (final (name, uid) in [
    (seed.aName, seed.aUid),
    (seed.bName, seed.bUid),
  ]) {
    for (final row in nodes) {
      final otherUid = row[DBConstants.nodeNfcId] as String;
      final otherName = row[DBConstants.nodeName] as String;
      if (otherUid != uid &&
          normalizePlaceName(otherName) == normalizePlaceName(name)) {
        conflicts.add(
          '"$name" adı zaten başka bir etikete kayıtlı '
          '(UID: $otherUid, node_id: ${row[DBConstants.nodeId]}).',
        );
      }
    }
  }
  if (conflicts.isNotEmpty) throw FieldSeedException(conflicts);

  final lines = <String>[];
  Future<int> upsertNode(String label, String name, String uid) async {
    final existing = nodes
        .where((r) => r[DBConstants.nodeNfcId] == uid)
        .firstOrNull;
    if (existing == null) {
      final id = await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: name,
        DBConstants.nodeNfcId: uid,
      });
      lines.add('$label eklendi: "$name" (UID: $uid, node_id: $id).');
      return id;
    }
    final id = existing[DBConstants.nodeId] as int;
    final oldName = existing[DBConstants.nodeName] as String;
    if (oldName == name) {
      lines.add('$label zaten kayıtlı: "$name" (UID: $uid, node_id: $id).');
    } else {
      await db.update(
        DBConstants.nodeTable,
        {DBConstants.nodeName: name},
        where: '${DBConstants.nodeId} = ?',
        whereArgs: [id],
      );
      lines.add('$label adı güncellendi: "$oldName" → "$name" (UID: $uid).');
    }
    return id;
  }

  final aId = await upsertNode('A noktası', seed.aName, seed.aUid);
  final bId = await upsertNode('B noktası', seed.bName, seed.bUid);

  final edge = NodeConnections(
    startNodeId: aId,
    destinationNodeId: bId,
    distance: seed.distanceMeters,
    direction: seed.direction,
  );
  final describe =
      '${seed.aName} → ${seed.bName}, ${seed.distanceMeters} m, '
      '${seed.direction.dbValue}';
  final fromA = await db.query(
    DBConstants.connectionTable,
    where: '${DBConstants.startNodeId} = ?',
    whereArgs: [aId],
  );
  final existing = fromA
      .where((r) => r[DBConstants.destinationNodeId] == bId)
      .firstOrNull;
  if (existing == null) {
    await db.insert(DBConstants.connectionTable, edge.toMap());
    lines.add('Bağlantı eklendi: $describe.');
  } else if ((existing[DBConstants.distanceMeters] as num).toDouble() ==
          seed.distanceMeters &&
      existing[DBConstants.direction] == seed.direction.dbValue) {
    lines.add('Bağlantı zaten kayıtlı: $describe.');
  } else {
    await db.update(
      DBConstants.connectionTable,
      {
        DBConstants.distanceMeters: seed.distanceMeters,
        DBConstants.direction: seed.direction.dbValue,
      },
      where: '${DBConstants.connectionId} = ?',
      whereArgs: [existing[DBConstants.connectionId]],
    );
    lines.add('Bağlantı güncellendi: $describe.');
  }
  return FieldSeedReport(lines);
}

/// Yalnızca debug sürümünde: `--dart-define-from-file` ile saha verisi
/// verildiyse veritabanına yükler ve sonucu `[SAHA]` önekiyle günlüğe
/// yazar. Hata uygulamayı durdurmaz.
Future<void> runFieldSeedInDebug(Database db) async {
  if (!kDebugMode) return;
  try {
    final seed = FieldSeed.fromEnvironment();
    if (seed == null) return;
    final report = await db.transaction((txn) => applyFieldSeed(txn, seed));
    for (final line in report.lines) {
      debugPrint('[SAHA] $line');
    }
  } on FieldSeedException catch (e) {
    debugPrint('[SAHA] Veri yüklenmedi.');
    for (final error in e.errors) {
      debugPrint('[SAHA] HATA: $error');
    }
  } catch (e) {
    debugPrint('[SAHA] Veri yüklenirken beklenmeyen hata: $e');
  }
}
