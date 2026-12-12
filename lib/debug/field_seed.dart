import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

/// Saha verisinin `--dart-define-from-file` anahtarları.
///
/// İki yöntem vardır, aynı anda yalnızca biri kullanılabilir:
/// - [json]: çok noktalı dosya (`nodes` + `connections`), JSON metni olarak.
///   `tool/field_seed_define.dart` bu değeri seed dosyasından üretir.
/// - `FIELD_SEED_A_*` / `FIELD_SEED_B_*`: eski iki noktalı yöntem.
abstract class FieldSeedKeys {
  static const json = 'FIELD_SEED_JSON';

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

/// Dosyadaki bir nokta. [key] yalnızca dosya içinde bağlantılar için
/// kullanılır; veritabanında nokta NFC UID'si ile tanınır.
class SeedNode {
  final String key;
  final String name;
  final String nfcUid;

  /// Kat; zemin kat 0. Eski iki noktalı yöntemde bilinmez (`null`).
  final int? floor;

  /// Kapı numarası, metin olarak ("0102", "B-12" gibi değerler korunur).
  final String? doorNumber;
  final String? arrivalNote;

  /// `true` ise kat, kapı numarası ve varış notu da dosyadan gelir ve
  /// veritabanına yazılır. Eski yöntemde yalnızca ad yönetilir.
  final bool hasDetails;

  const SeedNode({
    required this.key,
    required this.name,
    required this.nfcUid,
    this.floor,
    this.doorNumber,
    this.arrivalNote,
    this.hasDetails = true,
  });
}

/// Dosyadaki yönlü bir bağlantı: [fromKey] → [toKey]. Ters yön ayrıca
/// yazılmadıkça oluşturulmaz.
class SeedConnection {
  final String fromKey;
  final String toKey;
  final double distanceMeters;
  final TurnDirection direction;

  const SeedConnection({
    required this.fromKey,
    required this.toKey,
    required this.distanceMeters,
    required this.direction,
  });
}

/// Yüklenecek noktalar ve yönlü bağlantılar.
class FieldSeed {
  final List<SeedNode> nodes;
  final List<SeedConnection> connections;

  FieldSeed({
    required List<SeedNode> nodes,
    required List<SeedConnection> connections,
  }) : nodes = List.unmodifiable(nodes),
       connections = List.unmodifiable(connections);

  /// Eski iki noktalı yöntem: [values] anahtarlarını doğrular. Hiçbir
  /// anahtar dolu değilse `null` döner (saha verisi verilmemiş). Eksik/
  /// geçersiz değer varsa tüm hatalar tek bir [FieldSeedException] içinde
  /// fırlatılır.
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
      } else if (_isPlaceholder(value)) {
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

    final direction = _directionOf(rawDirection);
    if (rawDirection.isNotEmpty &&
        !errors.any((e) => e.contains(FieldSeedKeys.direction)) &&
        direction == null) {
      errors.add(_invalidDirection(rawDirection));
    }

    if (errors.isNotEmpty) throw FieldSeedException(errors);
    return FieldSeed(
      nodes: [
        SeedNode(key: 'A', name: aName, nfcUid: aUid, hasDetails: false),
        SeedNode(key: 'B', name: bName, nfcUid: bUid, hasDetails: false),
      ],
      connections: [
        SeedConnection(
          fromKey: 'A',
          toKey: 'B',
          distanceMeters: distance!,
          direction: direction!,
        ),
      ],
    );
  }

  /// Çok noktalı dosyayı okur ve doğrular. Biçim:
  ///
  /// ```json
  /// {
  ///   "description": "isteğe bağlı açıklama",
  ///   "nodes": [
  ///     {"key": "A", "name": "...", "nfc_uid": "...", "floor": 0,
  ///      "door_number": "isteğe bağlı, metin", "arrival_note": "isteğe bağlı"}
  ///   ],
  ///   "connections": [
  ///     {"from": "A", "to": "B", "distance_meters": 5, "direction": "forward"}
  ///   ]
  /// }
  /// ```
  ///
  /// Tüm hatalar toplanır ve tek bir [FieldSeedException] ile fırlatılır.
  static FieldSeed fromJson(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on FormatException catch (e) {
      throw FieldSeedException(['JSON okunamadı: ${e.message}']);
    }
    if (decoded is! Map<String, dynamic>) {
      throw FieldSeedException([
        'Dosyanın en üstü {"nodes": [...], "connections": [...]} biçiminde '
            'bir JSON nesnesi olmalı.',
      ]);
    }

    final errors = <String>[];
    _rejectUnknownFields(
      decoded,
      const {'description', 'nodes', 'connections'},
      'Dosya',
      errors,
    );

    final rawNodes = decoded['nodes'];
    final rawConnections = decoded['connections'] ?? const <Object?>[];
    if (rawNodes is! List || rawNodes.isEmpty) {
      errors.add('"nodes" en az bir nokta içeren bir liste olmalı.');
    }
    if (rawConnections is! List) {
      errors.add('"connections" bir liste olmalı.');
    }
    if (errors.isNotEmpty) throw FieldSeedException(errors);

    final nodes = <SeedNode>[];
    for (final (i, raw) in (rawNodes as List).indexed) {
      final node = _parseNode(raw, 'nodes[$i]', errors);
      if (node != null) nodes.add(node);
    }
    _rejectDuplicates(nodes, errors);

    // Geçersiz bir noktanın anahtarı da tanınır; böylece o noktaya giden
    // bağlantılar ek "nokta yok" hatası üretip asıl hatayı gizlemez.
    final keys = {
      for (final raw in rawNodes)
        if (raw is Map && raw['key'] is String) (raw['key'] as String).trim(),
    };
    final connections = <SeedConnection>[];
    final pairs = <(String, String)>{};
    for (final (i, raw) in (rawConnections as List).indexed) {
      final c = _parseConnection(raw, 'connections[$i]', keys, errors);
      if (c == null) continue;
      if (!pairs.add((c.fromKey, c.toKey))) {
        errors.add(
          'connections[$i]: "${c.fromKey}" → "${c.toKey}" bağlantısı '
          'dosyada birden fazla kez var.',
        );
        continue;
      }
      connections.add(c);
    }

    if (errors.isNotEmpty) throw FieldSeedException(errors);
    return FieldSeed(nodes: nodes, connections: connections);
  }

  /// [json] doluysa çok noktalı yöntem, değilse eski [legacy] anahtarları
  /// kullanılır. Hiçbiri verilmediyse `null` döner.
  static FieldSeed? fromSources({
    required String json,
    required Map<String, String> legacy,
  }) {
    final hasLegacy = legacy.values.any((v) => v.trim().isNotEmpty);
    if (json.trim().isEmpty) return fromValues(legacy);
    if (hasLegacy) {
      throw FieldSeedException([
        '${FieldSeedKeys.json} ile FIELD_SEED_A_*/B_* anahtarları birlikte '
            'verilmiş. Tek bir yöntem kullanın.',
      ]);
    }
    return fromJson(json);
  }

  /// Derleme zamanında verilen `--dart-define` değerleri.
  static FieldSeed? fromEnvironment() => fromSources(
    json: const String.fromEnvironment(FieldSeedKeys.json),
    legacy: const {
      FieldSeedKeys.aName: String.fromEnvironment(FieldSeedKeys.aName),
      FieldSeedKeys.aUid: String.fromEnvironment(FieldSeedKeys.aUid),
      FieldSeedKeys.bName: String.fromEnvironment(FieldSeedKeys.bName),
      FieldSeedKeys.bUid: String.fromEnvironment(FieldSeedKeys.bUid),
      FieldSeedKeys.distanceMeters: String.fromEnvironment(
        FieldSeedKeys.distanceMeters,
      ),
      FieldSeedKeys.direction: String.fromEnvironment(FieldSeedKeys.direction),
    },
  );
}

const _nodeFields = {
  'key',
  'name',
  'nfc_uid',
  'floor',
  'door_number',
  'arrival_note',
};
const _connectionFields = {'from', 'to', 'distance_meters', 'direction'};

bool _isPlaceholder(String value) => value.contains('<') || value.contains('>');

TurnDirection? _directionOf(String value) =>
    TurnDirection.values.where((d) => d.dbValue == value).firstOrNull;

String _invalidDirection(String value) =>
    'Geçersiz yön: "$value". İzin verilenler: '
    '${TurnDirection.values.map((d) => d.dbValue).join(', ')}.';

void _rejectUnknownFields(
  Map<String, dynamic> map,
  Set<String> allowed,
  String where,
  List<String> errors,
) {
  for (final field in map.keys) {
    if (!allowed.contains(field)) {
      errors.add(
        '$where: bilinmeyen alan "$field". '
        'Kullanılabilir alanlar: ${allowed.join(', ')}.',
      );
    }
  }
}

/// Zorunlu, boş olmayan, yer tutucu içermeyen metin alanı.
String? _requiredText(
  Map<String, dynamic> map,
  String field,
  String where,
  List<String> errors,
) {
  final value = map[field];
  if (value is! String || value.trim().isEmpty) {
    errors.add('$where: "$field" boş olamaz (metin olmalı).');
    return null;
  }
  final trimmed = value.trim();
  if (_isPlaceholder(trimmed)) {
    errors.add('$where: "$field" yer tutucu olarak kalmış: "$trimmed".');
    return null;
  }
  return trimmed;
}

/// İsteğe bağlı metin alanı; yoksa veya boşsa `null`.
String? _optionalText(
  Map<String, dynamic> map,
  String field,
  String where,
  List<String> errors,
) {
  final value = map[field];
  if (value == null) return null;
  if (value is! String) {
    errors.add(
      '$where: "$field" metin olmalı, tırnak içinde yazın '
      '(ör. "$value").',
    );
    return null;
  }
  final trimmed = value.trim();
  if (_isPlaceholder(trimmed)) {
    errors.add('$where: "$field" yer tutucu olarak kalmış: "$trimmed".');
    return null;
  }
  return trimmed.isEmpty ? null : trimmed;
}

SeedNode? _parseNode(Object? raw, String where, List<String> errors) {
  if (raw is! Map<String, dynamic>) {
    errors.add('$where: nokta bir JSON nesnesi olmalı.');
    return null;
  }
  final before = errors.length;
  final key = _requiredText(raw, 'key', where, errors);
  final label = key == null ? where : '$where ("$key")';
  _rejectUnknownFields(raw, _nodeFields, label, errors);
  final name = _requiredText(raw, 'name', label, errors);
  final uid = _requiredText(raw, 'nfc_uid', label, errors);
  final floor = raw['floor'];
  if (floor is! int) {
    errors.add(
      '$label: "floor" tam sayı olmalı (zemin kat 0). '
      'Verilen: ${floor ?? 'yok'}.',
    );
  }
  final door = _optionalText(raw, 'door_number', label, errors);
  final note = _optionalText(raw, 'arrival_note', label, errors);
  if (errors.length != before) return null;
  return SeedNode(
    key: key!,
    name: name!,
    nfcUid: uid!,
    floor: floor as int,
    doorNumber: door,
    arrivalNote: note,
  );
}

void _rejectDuplicates(List<SeedNode> nodes, List<String> errors) {
  final byKey = <String, SeedNode>{};
  final byUid = <String, SeedNode>{};
  final byName = <String, SeedNode>{};
  for (final n in nodes) {
    final key = byKey[n.key];
    if (key != null) {
      errors.add('Nokta anahtarı tekrarlanıyor: "${n.key}".');
    }
    final uid = byUid[n.nfcUid];
    if (uid != null) {
      errors.add(
        'Aynı NFC UID iki noktaya verilmiş: "${n.nfcUid}" '
        '("${uid.key}" ve "${n.key}").',
      );
    }
    final name = byName[normalizePlaceName(n.name)];
    if (name != null) {
      errors.add(
        'Aynı ad iki noktaya verilmiş: "${n.name}" ("${name.key}" ve '
        '"${n.key}"). Sesli hedef belirsiz kalır.',
      );
    }
    byKey.putIfAbsent(n.key, () => n);
    byUid.putIfAbsent(n.nfcUid, () => n);
    byName.putIfAbsent(normalizePlaceName(n.name), () => n);
  }
}

SeedConnection? _parseConnection(
  Object? raw,
  String where,
  Set<String> keys,
  List<String> errors,
) {
  if (raw is! Map<String, dynamic>) {
    errors.add('$where: bağlantı bir JSON nesnesi olmalı.');
    return null;
  }
  final before = errors.length;
  _rejectUnknownFields(raw, _connectionFields, where, errors);
  final from = _requiredText(raw, 'from', where, errors);
  final to = _requiredText(raw, 'to', where, errors);
  final label = from != null && to != null ? '$where ($from → $to)' : where;
  for (final key in [from, to]) {
    if (key != null && !keys.contains(key)) {
      errors.add('$label: "$key" adlı nokta dosyada yok.');
    }
  }
  if (from != null && from == to) {
    errors.add('$label: bir nokta kendisine bağlanamaz.');
  }

  final distance = raw['distance_meters'];
  if (distance is! num || !distance.isFinite || distance <= 0) {
    errors.add(
      '$label: geçersiz mesafe: ${distance ?? 'yok'}. "distance_meters" '
      'metre cinsinden 0\'dan büyük bir sayı olmalı (ör. 12.5).',
    );
  }
  final rawDirection = raw['direction'];
  final direction = rawDirection is String ? _directionOf(rawDirection) : null;
  if (direction == null) {
    errors.add('$label: ${_invalidDirection('${rawDirection ?? ''}')}');
  }
  if (errors.length != before) return null;
  return SeedConnection(
    fromKey: from!,
    toKey: to!,
    distanceMeters: (distance as num).toDouble(),
    direction: direction!,
  );
}

/// [applyFieldSeed] sonucunun özeti.
class FieldSeedReport {
  /// Yapılan her değişiklik için bir satır (eklenen/güncellenen).
  final List<String> lines;
  final int nodesInserted;
  final int nodesUpdated;
  final int nodesUnchanged;
  final int connectionsInserted;
  final int connectionsUpdated;
  final int connectionsUnchanged;

  const FieldSeedReport({
    required this.lines,
    required this.nodesInserted,
    required this.nodesUpdated,
    required this.nodesUnchanged,
    required this.connectionsInserted,
    required this.connectionsUpdated,
    required this.connectionsUnchanged,
  });

  /// Veritabanında hiçbir şey değişmediyse `true`.
  bool get unchanged =>
      nodesInserted + nodesUpdated + connectionsInserted + connectionsUpdated ==
      0;

  String get summary =>
      'Noktalar: $nodesInserted eklendi, $nodesUpdated güncellendi, '
      '$nodesUnchanged aynı. Bağlantılar: $connectionsInserted eklendi, '
      '$connectionsUpdated güncellendi, $connectionsUnchanged aynı.';
}

/// [seed]'i veritabanına yazar; aynı veriyi tekrar yazmak kayıt çoğaltmaz.
///
/// - Nokta NFC UID ile aranır. Yoksa eklenir; varsa adı (çok noktalı
///   biçimde ayrıca kat, kapı numarası ve varış notu) güncellenir.
/// - Dosyada olmayan bir nokta aynı adı farklı UID ile taşıyorsa hata
///   verilir (sesli hedef belirsiz kalırdı); o kayda dokunulmaz.
/// - Yalnızca dosyada yazan yönlü bağlantılar eklenir/güncellenir; ters
///   yön kendiliğinden oluşturulmaz.
/// - İlgisiz nokta ve bağlantılar değiştirilmez, hiçbir kayıt silinmez.
///
/// Atomik olması için [loadFieldSeed] üzerinden (transaction içinde)
/// çağrılmalıdır.
Future<FieldSeedReport> applyFieldSeed(
  DatabaseExecutor db,
  FieldSeed seed,
) async {
  final rows = await db.query(DBConstants.nodeTable);
  final fileUids = {for (final n in seed.nodes) n.nfcUid};

  final conflicts = <String>[];
  for (final node in seed.nodes) {
    for (final row in rows) {
      final otherUid = row[DBConstants.nodeNfcId] as String;
      final otherName = row[DBConstants.nodeName] as String;
      if (!fileUids.contains(otherUid) &&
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
  var nodesInserted = 0, nodesUpdated = 0, nodesUnchanged = 0;
  final idsByKey = <String, int>{};
  final namesByKey = {for (final n in seed.nodes) n.key: n.name};

  for (final node in seed.nodes) {
    final values = <String, Object?>{
      DBConstants.nodeName: node.name,
      if (node.hasDetails) ...{
        DBConstants.nodeFloor: node.floor,
        DBConstants.nodeDoorNumber: node.doorNumber,
        DBConstants.nodeArrivalNote: node.arrivalNote,
      },
    };
    final existing = rows
        .where((r) => r[DBConstants.nodeNfcId] == node.nfcUid)
        .firstOrNull;
    if (existing == null) {
      final id = await db.insert(DBConstants.nodeTable, {
        ...values,
        DBConstants.nodeNfcId: node.nfcUid,
      });
      idsByKey[node.key] = id;
      nodesInserted++;
      lines.add(
        'Nokta eklendi: "${node.name}" (UID: ${node.nfcUid}, node_id: $id).',
      );
      continue;
    }
    final id = existing[DBConstants.nodeId] as int;
    idsByKey[node.key] = id;
    final changed = {
      for (final MapEntry(:key, :value) in values.entries)
        if (existing[key] != value) key: value,
    };
    if (changed.isEmpty) {
      nodesUnchanged++;
      continue;
    }
    await db.update(
      DBConstants.nodeTable,
      changed,
      where: '${DBConstants.nodeId} = ?',
      whereArgs: [id],
    );
    nodesUpdated++;
    lines.add(
      'Nokta güncellendi: "${node.name}" (UID: ${node.nfcUid}, '
      'node_id: $id; ${changed.keys.join(', ')}).',
    );
  }

  var connectionsInserted = 0, connectionsUpdated = 0;
  var connectionsUnchanged = 0;
  for (final c in seed.connections) {
    final fromId = idsByKey[c.fromKey]!;
    final toId = idsByKey[c.toKey]!;
    final describe =
        '${namesByKey[c.fromKey]} → ${namesByKey[c.toKey]}, '
        '${c.distanceMeters} m, ${c.direction.dbValue}';
    final fromRows = await db.query(
      DBConstants.connectionTable,
      where: '${DBConstants.startNodeId} = ?',
      whereArgs: [fromId],
    );
    final existing = fromRows
        .where((r) => r[DBConstants.destinationNodeId] == toId)
        .firstOrNull;
    if (existing == null) {
      await db.insert(
        DBConstants.connectionTable,
        NodeConnections(
          startNodeId: fromId,
          destinationNodeId: toId,
          distance: c.distanceMeters,
          direction: c.direction,
        ).toMap(),
      );
      connectionsInserted++;
      lines.add('Bağlantı eklendi: $describe.');
    } else if ((existing[DBConstants.distanceMeters] as num).toDouble() ==
            c.distanceMeters &&
        existing[DBConstants.direction] == c.direction.dbValue) {
      connectionsUnchanged++;
    } else {
      await db.update(
        DBConstants.connectionTable,
        {
          DBConstants.distanceMeters: c.distanceMeters,
          DBConstants.direction: c.direction.dbValue,
        },
        where: '${DBConstants.connectionId} = ?',
        whereArgs: [existing[DBConstants.connectionId]],
      );
      connectionsUpdated++;
      lines.add('Bağlantı güncellendi: $describe.');
    }
  }

  return FieldSeedReport(
    lines: lines,
    nodesInserted: nodesInserted,
    nodesUpdated: nodesUpdated,
    nodesUnchanged: nodesUnchanged,
    connectionsInserted: connectionsInserted,
    connectionsUpdated: connectionsUpdated,
    connectionsUnchanged: connectionsUnchanged,
  );
}

/// [seed]'i tek bir transaction içinde yükler: herhangi bir adım başarısız
/// olursa hiçbir değişiklik kalmaz.
Future<FieldSeedReport> loadFieldSeed(Database db, FieldSeed seed) =>
    db.transaction((txn) => applyFieldSeed(txn, seed));

/// Yalnızca debug sürümünde: `--dart-define-from-file` ile saha verisi
/// verildiyse veritabanına yükler ve sonucu `[SAHA]` önekiyle günlüğe
/// yazar. Hata uygulamayı durdurmaz.
Future<void> runFieldSeedInDebug(Database db) async {
  if (!kDebugMode) return;
  try {
    final seed = FieldSeed.fromEnvironment();
    if (seed == null) return;
    final report = await loadFieldSeed(db, seed);
    for (final line in report.lines) {
      debugPrint('[SAHA] $line');
    }
    debugPrint('[SAHA] ${report.summary}');
  } on FieldSeedException catch (e) {
    debugPrint('[SAHA] Veri yüklenmedi.');
    for (final error in e.errors) {
      debugPrint('[SAHA] HATA: $error');
    }
  } catch (e) {
    debugPrint('[SAHA] Veri yüklenirken beklenmeyen hata: $e');
  }
}
