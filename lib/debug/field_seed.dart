import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

/// Saha denemesi verisinin anahtarları (`--dart-define-from-file` ile verilir).
///
/// - [nodes]: `UID = Ad | UID = Ad | ...` (sıra numarası 1'den başlar)
/// - [edges]: `1>2 5 forward | 2>1 5 backward door:left | ...` (tek yönlü;
///   geri yön ayrıca yazılır). Biçim: `başlangıç>hedef metre yön [door:taraf]`.
///   `door:` isteğe bağlıdır: hedefe bu yoldan varınca kapının tarafı
///   (`left`, `right`, `front`).
/// - Her noktanın ve bağlantının sonuna `# uyarı` eklenebilir; o noktada /
///   o adımda okunur: `UID = Toplantı Odası 1 # Dikkat: kapı ağır`,
///   `2>3 3 right # Dikkat: eşik var`.
abstract class FieldSeedKeys {
  static const nodes = 'FIELD_SEED_NODES';
  static const edges = 'FIELD_SEED_EDGES';

  static const all = [nodes, edges];
}

/// Saha verisi geçersiz; [errors] Türkçe ve kullanıcıya gösterilebilir.
class FieldSeedException implements Exception {
  final List<String> errors;

  FieldSeedException(this.errors);

  @override
  String toString() => 'Saha verisi geçersiz:\n- ${errors.join('\n- ')}';
}

/// Bir kontrol noktası: NFC etiketi ve yer adı.
@immutable
class FieldSeedNode {
  final String uid;
  final String name;
  final String? note;

  const FieldSeedNode(this.uid, this.name, [this.note]);
}

/// [from] → [to] tek yönlü bağlantı; indeksler [FieldSeed.nodes] içindedir
/// (0'dan başlar).
@immutable
class FieldSeedEdge {
  final int from;
  final int to;
  final double distanceMeters;
  final TurnDirection direction;
  final DoorSide? doorSide;
  final String? note;

  const FieldSeedEdge(
    this.from,
    this.to,
    this.distanceMeters,
    this.direction, [
    this.doorSide,
    this.note,
  ]);
}

/// "ana kısım # not" → (ana kısım, not); not yoksa veya boşsa `null`.
(String, String?) _splitNote(String entry) {
  final hash = entry.indexOf('#');
  if (hash < 0) return (entry.trim(), null);
  final note = entry.substring(hash + 1).trim();
  return (entry.substring(0, hash).trim(), note.isEmpty ? null : note);
}

final _edgePattern = RegExp(
  r'^(\d+)\s*>\s*(\d+)\s+(\S+)\s+(\S+)(?:\s+door:(\S+))?$',
);

/// Saha denemesi için noktalar ve aralarındaki yönlü bağlantılar.
class FieldSeed {
  final List<FieldSeedNode> nodes;
  final List<FieldSeedEdge> edges;

  FieldSeed({
    required List<FieldSeedNode> nodes,
    required List<FieldSeedEdge> edges,
  }) : nodes = List.unmodifiable(nodes),
       edges = List.unmodifiable(edges);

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
    for (final (key, label) in [
      (FieldSeedKeys.nodes, 'Nokta listesi'),
      (FieldSeedKeys.edges, 'Bağlantı listesi'),
    ]) {
      // Yer tutucular <...> ile yazılır; '>' bağlantılarda (1>2) geçerlidir.
      if (read(key).contains('<')) {
        errors.add('$label yer tutucu olarak kalmış ($key).');
      }
    }
    if (errors.isNotEmpty) throw FieldSeedException(errors);

    List<String> entries(String key) => read(
      key,
    ).split('|').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

    final nodes = <FieldSeedNode>[];
    for (final raw in entries(FieldSeedKeys.nodes)) {
      final (entry, note) = _splitNote(raw);
      final eq = entry.indexOf('=');
      final uid = eq < 0 ? '' : entry.substring(0, eq).trim();
      final name = eq < 0 ? '' : entry.substring(eq + 1).trim();
      if (uid.isEmpty || name.isEmpty) {
        errors.add('Geçersiz nokta: "$entry". Biçim: UID = Ad.');
        continue;
      }
      final sameUid = nodes.where((n) => n.uid == uid).firstOrNull;
      if (sameUid != null) {
        errors.add(
          'Aynı UID iki noktaya verilmiş: "$uid" '
          '("${sameUid.name}" ve "$name"). Her nokta farklı etiket olmalı.',
        );
      }
      final sameName = nodes
          .where((n) => normalizePlaceName(n.name) == normalizePlaceName(name))
          .firstOrNull;
      if (sameName != null) {
        errors.add(
          'İki nokta aynı adı taşıyor: "$name". Sesli hedef belirsiz kalır.',
        );
      }
      nodes.add(FieldSeedNode(uid, name, note));
    }
    if (nodes.isEmpty && errors.isEmpty) {
      errors.add('Hiç nokta yok (${FieldSeedKeys.nodes}).');
    }

    final edges = <FieldSeedEdge>[];
    for (final raw in entries(FieldSeedKeys.edges)) {
      final (entry, note) = _splitNote(raw);
      final m = _edgePattern.firstMatch(entry);
      if (m == null) {
        errors.add(
          'Geçersiz bağlantı: "$entry". Biçim: başlangıç>hedef metre yön '
          '[door:taraf] (ör. 1>2 5 forward door:right).',
        );
        continue;
      }
      final from = int.parse(m[1]!);
      final to = int.parse(m[2]!);
      final distance = double.tryParse(m[3]!.replaceAll(',', '.'));
      final direction = TurnDirection.values
          .where((d) => d.dbValue == m[4])
          .firstOrNull;

      final rawDoor = m[5];
      final door = rawDoor == null ? null : DoorSide.fromDb(rawDoor);

      final before = errors.length;
      for (final n in [from, to]) {
        if (n < 1 || n > nodes.length) {
          errors.add(
            'Bağlantı "$entry": $n numaralı nokta yok '
            '(1–${nodes.length} arası olmalı).',
          );
        }
      }
      if (from == to) {
        errors.add('Bağlantı "$entry": bir nokta kendisine bağlanamaz.');
      }
      if (distance == null || !distance.isFinite || distance <= 0) {
        errors.add(
          'Bağlantı "$entry": geçersiz mesafe "${m[3]}". Metre cinsinden '
          '0\'dan büyük bir sayı girin (ör. 12.5).',
        );
      }
      if (direction == null) {
        errors.add(
          'Bağlantı "$entry": geçersiz yön "${m[4]}". İzin verilenler: '
          '${TurnDirection.values.map((d) => d.dbValue).join(', ')}.',
        );
      }
      if (rawDoor != null && door == null) {
        errors.add(
          'Bağlantı "$entry": geçersiz kapı tarafı "$rawDoor". İzin '
          'verilenler: ${DoorSide.values.map((d) => d.dbValue).join(', ')}.',
        );
      }
      if (edges.any((e) => e.from == from - 1 && e.to == to - 1)) {
        errors.add('Bağlantı "$entry": $from>$to iki kez yazılmış.');
      }
      if (errors.length == before) {
        edges.add(
          FieldSeedEdge(from - 1, to - 1, distance!, direction!, door, note),
        );
      }
    }

    if (errors.isNotEmpty) throw FieldSeedException(errors);
    return FieldSeed(nodes: nodes, edges: edges);
  }

  /// Derleme zamanında verilen `--dart-define` değerleri.
  static FieldSeed? fromEnvironment() => fromValues(const {
    FieldSeedKeys.nodes: String.fromEnvironment(FieldSeedKeys.nodes),
    FieldSeedKeys.edges: String.fromEnvironment(FieldSeedKeys.edges),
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
/// - Aynı adı farklı bir UID ile taşıyan başka (saha verisinde olmayan)
///   düğüm varsa hata verilir (sesli hedef belirsiz kalırdı); hiçbir şey
///   yazılmaz.
/// - Yalnızca yazılan yöndeki bağlantılar eklenir/güncellenir.
/// - İlgisiz düğüm ve bağlantılar değiştirilmez, hiçbir kayıt silinmez.
///
/// Atomik olması için bir `Transaction` içinde çağrılmalıdır.
Future<FieldSeedReport> applyFieldSeed(
  DatabaseExecutor db,
  FieldSeed seed,
) async {
  final rows = await db.query(DBConstants.nodeTable);
  final seedUids = {for (final n in seed.nodes) n.uid};

  final conflicts = <String>[];
  for (final node in seed.nodes) {
    for (final row in rows) {
      final otherUid = row[DBConstants.nodeNfcId] as String;
      final otherName = row[DBConstants.nodeName] as String;
      if (!seedUids.contains(otherUid) &&
          normalizePlaceName(otherName) == normalizePlaceName(node.name)) {
        conflicts.add(
          '"${node.name}" adı zaten başka bir etikete kayıtlı '
          '(UID: $otherUid, node_id: ${row[DBConstants.nodeId]}).',
        );
      }
    }
  }
  if (conflicts.isNotEmpty) throw FieldSeedException(conflicts);

  final lines = <String>[];
  final ids = <int>[];
  for (final node in seed.nodes) {
    final existing = rows
        .where((r) => r[DBConstants.nodeNfcId] == node.uid)
        .firstOrNull;
    if (existing == null) {
      final id = await db.insert(DBConstants.nodeTable, {
        DBConstants.nodeName: node.name,
        DBConstants.nodeNfcId: node.uid,
        DBConstants.nodeNote: node.note,
      });
      lines.add(
        'Nokta eklendi: "${node.name}" (UID: ${node.uid}, node_id: $id).',
      );
      ids.add(id);
      continue;
    }
    final id = existing[DBConstants.nodeId] as int;
    final oldName = existing[DBConstants.nodeName] as String;
    final oldNote = existing[DBConstants.nodeNote] as String?;
    if (oldName == node.name && oldNote == node.note) {
      lines.add(
        'Nokta zaten kayıtlı: "${node.name}" (UID: ${node.uid}, node_id: $id).',
      );
    } else {
      await db.update(
        DBConstants.nodeTable,
        {DBConstants.nodeName: node.name, DBConstants.nodeNote: node.note},
        where: '${DBConstants.nodeId} = ?',
        whereArgs: [id],
      );
      lines.add(
        oldName == node.name
            ? 'Nokta notu güncellendi: "${node.name}" → '
                  '${node.note == null ? 'not yok' : '"${node.note}"'}.'
            : 'Nokta adı güncellendi: "$oldName" → "${node.name}" '
                  '(UID: ${node.uid}).',
      );
    }
    ids.add(id);
  }

  for (final edge in seed.edges) {
    final from = ids[edge.from];
    final to = ids[edge.to];
    final describe =
        '${seed.nodes[edge.from].name} → ${seed.nodes[edge.to].name}, '
        '${edge.distanceMeters} m, ${edge.direction.dbValue}'
        '${edge.doorSide == null ? '' : ', kapı: ${edge.doorSide!.dbValue}'}'
        '${edge.note == null ? '' : ', not: "${edge.note}"'}';
    final fromRows = await db.query(
      DBConstants.connectionTable,
      where: '${DBConstants.startNodeId} = ?',
      whereArgs: [from],
    );
    final existing = fromRows
        .where((r) => r[DBConstants.destinationNodeId] == to)
        .firstOrNull;
    if (existing == null) {
      await db.insert(
        DBConstants.connectionTable,
        NodeConnections(
          startNodeId: from,
          destinationNodeId: to,
          distance: edge.distanceMeters,
          direction: edge.direction,
          doorSide: edge.doorSide,
          note: edge.note,
        ).toMap(),
      );
      lines.add('Bağlantı eklendi: $describe.');
    } else if ((existing[DBConstants.distanceMeters] as num).toDouble() ==
            edge.distanceMeters &&
        existing[DBConstants.direction] == edge.direction.dbValue &&
        existing[DBConstants.doorSide] == edge.doorSide?.dbValue &&
        existing[DBConstants.connectionNote] == edge.note) {
      lines.add('Bağlantı zaten kayıtlı: $describe.');
    } else {
      await db.update(
        DBConstants.connectionTable,
        {
          DBConstants.distanceMeters: edge.distanceMeters,
          DBConstants.direction: edge.direction.dbValue,
          DBConstants.doorSide: edge.doorSide?.dbValue,
          DBConstants.connectionNote: edge.note,
        },
        where: '${DBConstants.connectionId} = ?',
        whereArgs: [existing[DBConstants.connectionId]],
      );
      lines.add('Bağlantı güncellendi: $describe.');
    }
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
