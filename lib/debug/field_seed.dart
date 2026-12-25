import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';

import 'package:flutter_blind_navigation/debug/field_seed_payload.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/service/database_service.dart';

/// Saha verisinin `--dart-define-from-file` anahtarları.
///
/// Yöntemler, aynı anda yalnızca biri kullanılabilir:
/// - [jsonGzip]: çok noktalı dosya, gzip + Base64 ile sıkıştırılmış.
///   `tool/field_seed_define.dart` ve `tool/pilot_uid.dart` bu değeri üretir.
///   Windows'ta Gradle komut satırı sınırına takılmamak için kullanılır.
/// - [json]: çok noktalı dosya (`nodes` + `connections`), düz JSON metni
///   olarak. Eski define dosyaları için desteklenir.
/// - `FIELD_SEED_A_*` / `FIELD_SEED_B_*`: eski iki noktalı yöntem.
abstract class FieldSeedKeys {
  static const json = 'FIELD_SEED_JSON';
  static const jsonGzip = fieldSeedGzipKey;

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

/// Dosyadaki bir nokta.
///
/// Çok noktalı dosyada [key] noktanın sabit kimliğidir ve veritabanına
/// (`node_key`) yazılır: UID sonradan bağlansa veya değişse de nokta aynı
/// kalır. Eski iki noktalı yöntemde nokta NFC UID'si ile tanınır.
class SeedNode {
  final String key;
  final String name;

  /// Etiket UID'si; etiketi henüz eşleştirilmemiş noktada ve etiketsiz ara
  /// noktada `null`.
  final String? nfcUid;

  /// Kat; zemin kat 0. Eski iki noktalı yöntemde bilinmez (`null`).
  final int? floor;

  /// Kapı numarası, metin olarak ("0102", "B-12" gibi değerler korunur).
  final String? doorNumber;
  final String? arrivalNote;

  /// Kat planındaki kod (ör. `MA-Z-4`); yalnızca referans.
  final String? planCode;
  final NodeKind? kind;

  /// Kullanıcı başlangıç duruşundayken baktığı plan yönü (derece).
  final int? facing;

  /// Aynı asansörün/merdivenin katlardaki noktalarını bağlayan grup.
  final String? transition;

  /// Yalnızca merdivende: çıkış/iniş talimatı.
  final String? stairsGuidance;

  /// `true` ise kat, kapı numarası, varış notu ve yönlendirme alanları da
  /// dosyadan gelir ve veritabanına yazılır. Eski yöntemde yalnızca ad
  /// yönetilir.
  final bool hasDetails;

  const SeedNode({
    required this.key,
    required this.name,
    required this.nfcUid,
    this.floor,
    this.doorNumber,
    this.arrivalNote,
    this.planCode,
    this.kind,
    this.facing,
    this.transition,
    this.stairsGuidance,
    this.hasDetails = true,
  });
}

/// Dosyadaki yönlü bir bağlantı: [fromKey] → [toKey]. Ters yön ayrıca
/// yazılmadıkça (veya `two_way` verilmedikçe) oluşturulmaz.
class SeedConnection {
  final String fromKey;
  final String toKey;
  final double distanceMeters;
  final TurnDirection direction;

  /// Yürüme yönü, plan derecesi. Verilirse dönüşler bundan hesaplanır ve
  /// [direction] `forward` olarak saklanır.
  final int? heading;

  /// Hedefe bu bağlantıyla varınca kapının tarafı (`door_side`).
  final DoorSide? doorSide;

  /// Bu yolda okunacak uyarı (`note`, ör. "Dikkat: eşik var").
  final String? note;

  const SeedConnection({
    required this.fromKey,
    required this.toKey,
    required this.distanceMeters,
    required this.direction,
    this.heading,
    this.doorSide,
    this.note,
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
  ///     {"key": "A", "name": "...", "nfc_uid": "isteğe bağlı", "floor": 0,
  ///      "door_number": "isteğe bağlı, metin", "arrival_note": "isteğe bağlı",
  ///      "plan_code": "...", "kind": "room", "facing": 180,
  ///      "transition": "yalnızca asansör/merdiven"}
  ///   ],
  ///   "connections": [
  ///     {"from": "A", "to": "B", "distance_meters": 5, "direction": "forward"},
  ///     {"from": "B", "to": "C", "distance_meters": 3, "heading": 90,
  ///      "two_way": true}
  ///   ]
  /// }
  /// ```
  ///
  /// Kurallar ve alanlar: `docs/field_seed.md`.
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
    final headed = <bool>{};
    for (final (i, raw) in (rawConnections as List).indexed) {
      final parsed = _parseConnection(raw, 'connections[$i]', keys, errors);
      for (final c in parsed) {
        headed.add(c.heading != null);
        if (!pairs.add((c.fromKey, c.toKey))) {
          errors.add(
            'connections[$i]: "${c.fromKey}" → "${c.toKey}" bağlantısı '
            'dosyada birden fazla kez var.',
          );
          continue;
        }
        connections.add(c);
      }
    }
    if (headed.length > 1) {
      errors.add(
        'Bağlantıların bir kısmı "heading", bir kısmı "direction" kullanıyor. '
        'Karışık rotada dönüşler yanlış söylenir; dosyada tek yöntem kullanın.',
      );
    }
    if (headed.contains(true)) _requireFacing(nodes, connections, errors);
    _checkTransitions(nodes, errors);

    if (errors.isNotEmpty) throw FieldSeedException(errors);
    return FieldSeed(nodes: nodes, connections: connections);
  }

  /// [jsonGzip] (sıkıştırılmış) ya da [json] doluysa çok noktalı yöntem,
  /// değilse eski [legacy] anahtarları kullanılır. Hiçbiri verilmediyse
  /// `null` döner.
  static FieldSeed? fromSources({
    required String json,
    String jsonGzip = '',
    required Map<String, String> legacy,
  }) {
    final hasLegacy = legacy.values.any((v) => v.trim().isNotEmpty);
    final hasJson = json.trim().isNotEmpty;
    final hasGzip = jsonGzip.trim().isNotEmpty;
    if (!hasJson && !hasGzip) return fromValues(legacy);
    if (hasJson && hasGzip) {
      throw FieldSeedException([
        '${FieldSeedKeys.json} ile ${FieldSeedKeys.jsonGzip} birlikte '
            'verilmiş. Define dosyasını yeniden üretin (dart run '
            'tool/pilot_uid.dart hazirla).',
      ]);
    }
    if (hasLegacy) {
      throw FieldSeedException([
        '${hasGzip ? FieldSeedKeys.jsonGzip : FieldSeedKeys.json} ile '
            'FIELD_SEED_A_*/B_* anahtarları birlikte verilmiş. Tek bir '
            'yöntem kullanın.',
      ]);
    }
    if (!hasGzip) return fromJson(json);
    final String decoded;
    try {
      decoded = decodeSeedPayload(jsonGzip);
    } on FormatException catch (e) {
      throw FieldSeedException([
        '${FieldSeedKeys.jsonGzip} açılamadı: ${e.message} Define dosyasını '
            'yeniden üretin (dart run tool/pilot_uid.dart hazirla).',
      ]);
    }
    return fromJson(decoded);
  }

  /// Derleme zamanında verilen `--dart-define` değerleri.
  static FieldSeed? fromEnvironment() => fromSources(
    json: const String.fromEnvironment(FieldSeedKeys.json),
    jsonGzip: const String.fromEnvironment(FieldSeedKeys.jsonGzip),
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
  'plan_code',
  'kind',
  'facing',
  'transition',
  'stairs_guidance',
};
const _connectionFields = {
  'from',
  'to',
  'distance_meters',
  'direction',
  'heading',
  'two_way',
  'door_side',
  'note',
};

bool _isPlaceholder(String value) => value.contains('<') || value.contains('>');

TurnDirection? _directionOf(String value) =>
    TurnDirection.values.where((d) => d.dbValue == value).firstOrNull;

String _invalidDirection(String value) =>
    'Geçersiz yön: "$value". İzin verilenler: '
    '${TurnDirection.values.map((d) => d.dbValue).join(', ')}.';

/// 0–359 arası tam sayı plan yönü; yoksa `null`, geçersizse hata.
int? _optionalHeading(
  Map<String, dynamic> map,
  String field,
  String where,
  List<String> errors,
) {
  final value = map[field];
  if (value == null) return null;
  if (value is! int || value < 0 || value > 359) {
    errors.add(
      '$where: "$field" 0–359 arası tam sayı (derece) olmalı: 0 planın üstü, '
      '90 sağı, 180 altı, 270 solu. Verilen: $value.',
    );
    return null;
  }
  return value;
}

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
  // UID isteğe bağlıdır (etiket sonra bağlanır) ama verildiyse boş olamaz.
  final uid = raw['nfc_uid'] == null
      ? null
      : _requiredText(raw, 'nfc_uid', label, errors);
  final floor = raw['floor'];
  if (floor is! int) {
    errors.add(
      '$label: "floor" tam sayı olmalı (zemin kat 0). '
      'Verilen: ${floor ?? 'yok'}.',
    );
  }
  final door = _optionalText(raw, 'door_number', label, errors);
  final note = _optionalText(raw, 'arrival_note', label, errors);
  final planCode = _optionalText(raw, 'plan_code', label, errors);
  final rawKind = raw['kind'];
  final kind = rawKind is String ? NodeKind.fromDb(rawKind) : null;
  if (rawKind != null && kind == null) {
    errors.add(
      '$label: geçersiz tür "$rawKind". İzin verilenler: '
      '${NodeKind.values.map((k) => k.dbValue).join(', ')}.',
    );
  }
  final facing = _optionalHeading(raw, 'facing', label, errors);
  final transition = _optionalText(raw, 'transition', label, errors);
  if (kind == NodeKind.waypoint) {
    for (final field in ['nfc_uid', 'facing', 'transition']) {
      if (raw[field] != null) {
        errors.add('$label: etiketsiz ara noktada (waypoint) "$field" olamaz.');
      }
    }
  }
  if (transition != null && !(kind?.isTransition ?? false)) {
    errors.add(
      '$label: "transition" yalnızca "elevator" veya "stairs" türünde '
      'kullanılabilir.',
    );
  }
  final stairsGuidance = raw.containsKey('stairs_guidance')
      ? _requiredText(raw, 'stairs_guidance', label, errors)
      : null;
  if (raw.containsKey('stairs_guidance') && kind != NodeKind.stairs) {
    errors.add(
      '$label: "stairs_guidance" yalnızca "stairs" türünde kullanılabilir.',
    );
  }
  if (kind == NodeKind.stairs && raw['nfc_uid'] != null) {
    errors.add('$label: merdivenlere NFC kartı konmaz; "nfc_uid" olamaz.');
  }
  if (kind == NodeKind.elevator && raw['nfc_uid'] != null) {
    errors.add('$label: asansörlere NFC kartı konmaz; "nfc_uid" olamaz.');
  }
  if (errors.length != before) return null;
  return SeedNode(
    key: key!,
    name: name!,
    nfcUid: uid,
    floor: floor as int,
    doorNumber: door,
    arrivalNote: note,
    planCode: planCode,
    kind: kind,
    facing: facing,
    transition: transition,
    stairsGuidance: stairsGuidance,
  );
}

/// `heading` kullanan dosyada rotanın başlayabileceği her etiketli nokta
/// için kullanıcının duruşu (`kind` ve `facing`) bilinmeli; yoksa ilk
/// dönüş söylenemez.
void _requireFacing(
  List<SeedNode> nodes,
  List<SeedConnection> connections,
  List<String> errors,
) {
  final starts = {for (final c in connections) c.fromKey};
  for (final n in nodes) {
    if (!starts.contains(n.key) || n.kind == NodeKind.waypoint) continue;
    if (n.kind == null || n.facing == null) {
      errors.add(
        '"${n.key}": "heading" kullanan dosyada etiketli noktaya "kind" ve '
        '"facing" gerekli (ilk dönüş bunlara göre söylenir). Etiketsizse '
        '"kind": "waypoint" yazın.',
      );
    }
  }
}

/// Aynı geçiş grubundaki noktalar aynı türde olmalı ve her katta en çok
/// bir tane bulunmalı.
void _checkTransitions(List<SeedNode> nodes, List<String> errors) {
  final byGroup = <String, List<SeedNode>>{};
  for (final n in nodes) {
    final group = n.transition;
    if (group != null) byGroup.putIfAbsent(group, () => []).add(n);
  }
  for (final MapEntry(key: group, value: members) in byGroup.entries) {
    if (members.map((n) => n.kind).toSet().length > 1) {
      errors.add('"$group" geçişindeki noktaların türü farklı.');
    }
    final floors = members.map((n) => n.floor).toList();
    if (floors.toSet().length != floors.length) {
      errors.add('"$group" geçişinin aynı katta birden fazla noktası var.');
    }
  }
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
    final uid = n.nfcUid == null ? null : byUid[n.nfcUid];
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
    if (n.nfcUid != null) byUid.putIfAbsent(n.nfcUid!, () => n);
    byName.putIfAbsent(normalizePlaceName(n.name), () => n);
  }
}

/// Bağlantıyı okur. `two_way` ise ters yönü de (yön + 180°) döndürür.
List<SeedConnection> _parseConnection(
  Object? raw,
  String where,
  Set<String> keys,
  List<String> errors,
) {
  if (raw is! Map<String, dynamic>) {
    errors.add('$where: bağlantı bir JSON nesnesi olmalı.');
    return const [];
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
  final heading = _optionalHeading(raw, 'heading', label, errors);
  TurnDirection? direction;
  if (rawDirection != null && raw['heading'] != null) {
    errors.add(
      '$label: "direction" ve "heading" birlikte verilemez; plan yönlü '
      'dosyada yalnızca "heading" kullanın.',
    );
  } else if (rawDirection != null) {
    direction = rawDirection is String ? _directionOf(rawDirection) : null;
    if (direction == null) {
      errors.add('$label: ${_invalidDirection('$rawDirection')}');
    }
  } else if (raw['heading'] == null) {
    errors.add(
      '$label: yön yok. "direction" (${TurnDirection.values.map((d) => d.dbValue).join(', ')}) '
      'ya da "heading" (0–359) verin.',
    );
  }
  final twoWay = raw['two_way'];
  if (twoWay != null && twoWay is! bool) {
    errors.add('$label: "two_way" true veya false olmalı.');
  } else if (twoWay == true && raw['heading'] == null) {
    errors.add(
      '$label: "two_way" yalnızca "heading" ile kullanılabilir (ters yönün '
      'dönüşü "direction" ile hesaplanamaz).',
    );
  }
  final rawDoor = raw['door_side'];
  final door = rawDoor is String ? DoorSide.fromDb(rawDoor) : null;
  if (rawDoor != null && door == null) {
    errors.add(
      '$label: geçersiz kapı tarafı "$rawDoor". "door_side" şunlardan biri '
      'olmalı: ${DoorSide.values.map((d) => d.dbValue).join(', ')}.',
    );
  }
  final rawNote = raw['note'];
  if (rawNote != null && rawNote is! String) {
    errors.add('$label: "note" metin olmalı.');
  }
  final note = rawNote is String && rawNote.trim().isNotEmpty
      ? rawNote.trim()
      : null;
  if (note != null && _isPlaceholder(note)) {
    errors.add('$label: "note" yer tutucu olarak kalmış: "$note".');
  }
  if (errors.length != before) return const [];
  final meters = (distance as num).toDouble();
  final forward = SeedConnection(
    fromKey: from!,
    toKey: to!,
    distanceMeters: meters,
    direction: direction ?? TurnDirection.forward,
    heading: heading,
    doorSide: door,
    note: note,
  );
  if (twoWay != true) return [forward];
  return [
    forward,
    SeedConnection(
      fromKey: to,
      toKey: from,
      distanceMeters: meters,
      direction: TurnDirection.forward,
      heading: (heading! + 180) % 360,
      // Uyarı iki yönde de geçerlidir; kapı tarafı yalnızca yazılan yönde
      // bilinir.
      note: note,
    ),
  ];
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

  /// Dosyanın önceki sürümünden kalıp silinen etiketsiz ara noktalar.
  final int nodesDeleted;

  /// Dosyadaki noktalara bağlı olup dosyada artık bulunmayan bağlantılar.
  final int connectionsDeleted;

  /// Etiket konulacak (ara nokta olmayan) ve UID'si bağlı nokta sayısı.
  final int taggedNodes;

  /// Etiket konulacak ama UID'si henüz bağlanmamış noktalar: "P114 (MA-Z-14)".
  final List<String> untaggedNodes;

  const FieldSeedReport({
    required this.lines,
    required this.nodesInserted,
    required this.nodesUpdated,
    required this.nodesUnchanged,
    required this.connectionsInserted,
    required this.connectionsUpdated,
    required this.connectionsUnchanged,
    this.nodesDeleted = 0,
    this.connectionsDeleted = 0,
    this.taggedNodes = 0,
    this.untaggedNodes = const [],
  });

  /// Veritabanında hiçbir şey değişmediyse `true`.
  bool get unchanged =>
      nodesInserted +
          nodesUpdated +
          nodesDeleted +
          connectionsInserted +
          connectionsUpdated +
          connectionsDeleted ==
      0;

  String get summary =>
      'Noktalar: $nodesInserted eklendi, $nodesUpdated güncellendi, '
      '$nodesUnchanged aynı${nodesDeleted > 0 ? ', $nodesDeleted silindi' : ''}. '
      'Bağlantılar: $connectionsInserted eklendi, '
      '$connectionsUpdated güncellendi, $connectionsUnchanged aynı'
      '${connectionsDeleted > 0 ? ', $connectionsDeleted silindi' : ''}.';

  /// Etiket eşleştirme durumu; bekleyen yoksa `null`.
  String? get tagSummary => untaggedNodes.isEmpty
      ? null
      : 'Etiketi bağlı: $taggedNodes/${taggedNodes + untaggedNodes.length}. '
            'Bekleyen: ${untaggedNodes.join(', ')}.';
}

String _tagLabel(SeedNode n) => n.nfcUid != null
    ? 'UID: ${n.nfcUid}'
    : n.kind == NodeKind.waypoint
    ? 'etiketsiz ara nokta'
    : n.kind == NodeKind.stairs
    ? 'kartsız merdiven'
    : n.kind == NodeKind.elevator
    ? 'kartsız asansör'
    : 'etiket bağlı değil';

/// [seed]'i veritabanına yazar; aynı veriyi tekrar yazmak kayıt çoğaltmaz.
///
/// - Çok noktalı dosyada nokta `key` ile (`node_key`) tanınır. Anahtarı
///   olmayan eski bir kayıt aynı UID'yi taşıyorsa o kayıt benimsenir.
///   Dosya doğrudur: kat, tür, yön ve UID dahil tüm alanlar dosyadaki
///   değere çekilir; dosyada UID yoksa bağ kaldırılır.
/// - Çok noktalı dosya, kendi noktalarına dokunan bağlantıların da tek
///   kaynağıdır: dosyadan çıkarılan bağlantılar ve dosyanın önceki
///   sürümünden kalan etiketsiz ara noktalar silinir (grafik değişince eski
///   kısayollar telefonda kalmaz). Etiketli noktalar ve UID bağları silinmez.
/// - Eski iki noktalı yöntemde nokta UID ile tanınır ve yalnızca ad yönetilir.
/// - Bir UID, dosyadaki noktalar arasında yer değiştirebilir (önce eski
///   bağlar boşaltılır). Dosyada olmayan bir kayda bağlı UID'yi başka
///   noktaya vermek hatadır; aynı etiket iki noktayı göstermez.
/// - Dosyada olmayan bir nokta aynı adı taşıyorsa hata verilir (sesli
///   hedef belirsiz kalırdı); o kayda dokunulmaz.
/// - Yalnızca dosyada yazan yönlü bağlantılar eklenir/güncellenir.
/// - İlgisiz nokta ve bağlantılar değiştirilmez, hiçbir kayıt silinmez.
///
/// Atomik olması için [loadFieldSeed] üzerinden (transaction içinde)
/// çağrılmalıdır.
Future<FieldSeedReport> applyFieldSeed(
  DatabaseExecutor db,
  FieldSeed seed,
) async {
  final rows = await db.query(DBConstants.nodeTable);

  // 1) Dosyadaki noktaları var olan kayıtlarla eşleştir.
  final matched = <String, Map<String, Object?>>{};
  for (final node in seed.nodes) {
    final Map<String, Object?>? row;
    if (node.hasDetails) {
      row =
          rows.where((r) => r[DBConstants.nodeKey] == node.key).firstOrNull ??
          (node.nfcUid == null
              ? null
              : rows
                    .where(
                      (r) =>
                          r[DBConstants.nodeKey] == null &&
                          r[DBConstants.nodeNfcId] == node.nfcUid,
                    )
                    .firstOrNull);
    } else {
      row = rows
          .where((r) => r[DBConstants.nodeNfcId] == node.nfcUid)
          .firstOrNull;
    }
    if (row != null) matched[node.key] = row;
  }

  // 1b) Dosyanın önceki sürümünden kalan ara noktalar: anahtarlı, dosyada
  // olmayan ve yalnızca dosyadaki noktalara (doğrudan ya da başka eski ara
  // noktalar üzerinden) bağlı ya da hiç bağlantısı olmayan waypoint'ler.
  final fileNodeIds = {
    for (final node in seed.nodes.where((n) => n.hasDetails))
      if (matched[node.key] case final row?) row[DBConstants.nodeId] as int,
  };
  final stale = seed.nodes.any((n) => n.hasDetails)
      ? _staleWaypoints(
          rows: rows,
          fileKeys: {for (final n in seed.nodes) n.key},
          fileNodeIds: fileNodeIds,
          connections: await db.query(DBConstants.connectionTable),
        )
      : const <int, Map<String, Object?>>{};

  // 2) Dosya dışındaki kayıtlarla ad ve UID çakışması.
  final matchedIds = {for (final r in matched.values) r[DBConstants.nodeId]};
  final others = rows.where(
    (r) =>
        !matchedIds.contains(r[DBConstants.nodeId]) &&
        !stale.containsKey(r[DBConstants.nodeId]),
  );
  final conflicts = <String>[];
  for (final node in seed.nodes) {
    for (final row in others) {
      final otherUid = row[DBConstants.nodeNfcId] as String?;
      final otherName = row[DBConstants.nodeName] as String;
      final otherId = row[DBConstants.nodeId];
      if (normalizePlaceName(otherName) == normalizePlaceName(node.name)) {
        conflicts.add(
          otherUid != null
              ? '"${node.name}" adı zaten başka bir etikete kayıtlı '
                    '(UID: $otherUid, node_id: $otherId).'
              : '"${node.name}" adı zaten başka bir noktaya kayıtlı '
                    '(anahtar: ${row[DBConstants.nodeKey]}, node_id: $otherId).',
        );
      }
      if (node.nfcUid != null && otherUid == node.nfcUid) {
        conflicts.add(
          '"${node.nfcUid}" etiketi zaten dosyada olmayan "$otherName" '
          'noktasına kayıtlı (node_id: $otherId). Aynı etiket iki noktaya '
          'bağlanamaz; "${node.key}" yüklenmedi. Eski kaydı silmek için '
          'uygulama verisini temizleyin (docs/pilot_a_blok.md).',
        );
      }
    }
  }
  if (conflicts.isNotEmpty) throw FieldSeedException(conflicts);

  final lines = <String>[];
  var connectionsDeleted = 0;
  for (final MapEntry(key: id, value: row) in stale.entries) {
    connectionsDeleted += await db.delete(
      DBConstants.connectionTable,
      where:
          '${DBConstants.startNodeId} = ? OR '
          '${DBConstants.destinationNodeId} = ?',
      whereArgs: [id, id],
    );
    await db.delete(
      DBConstants.nodeTable,
      where: '${DBConstants.nodeId} = ?',
      whereArgs: [id],
    );
    lines.add(
      'Ara nokta silindi: "${row[DBConstants.nodeName]}" '
      '(anahtar: ${row[DBConstants.nodeKey]}, dosyada yok).',
    );
  }

  // 3) Yer değiştiren UID'leri önce boşalt; UNIQUE kısıtı ara adımda
  // iki kaydın aynı UID'yi taşımasına izin vermez.
  for (final node in seed.nodes.where((n) => n.hasDetails)) {
    final row = matched[node.key];
    final old = row?[DBConstants.nodeNfcId];
    if (row == null || old == null || old == node.nfcUid) continue;
    await db.update(
      DBConstants.nodeTable,
      {DBConstants.nodeNfcId: null},
      where: '${DBConstants.nodeId} = ?',
      whereArgs: [row[DBConstants.nodeId]],
    );
  }

  // 4) Noktaları ekle/güncelle.
  var nodesInserted = 0, nodesUpdated = 0, nodesUnchanged = 0;
  final idsByKey = <String, int>{};
  final namesByKey = {for (final n in seed.nodes) n.key: n.name};

  for (final node in seed.nodes) {
    final values = <String, Object?>{
      DBConstants.nodeName: node.name,
      if (node.hasDetails) ...{
        DBConstants.nodeNfcId: node.nfcUid,
        DBConstants.nodeFloor: node.floor,
        DBConstants.nodeDoorNumber: node.doorNumber,
        DBConstants.nodeArrivalNote: node.arrivalNote,
        DBConstants.nodeKey: node.key,
        DBConstants.nodePlanCode: node.planCode,
        DBConstants.nodeKind: node.kind?.dbValue,
        DBConstants.nodeFacingHeading: node.facing,
        DBConstants.nodeTransitionGroup: node.transition,
        DBConstants.nodeStairsGuidance: node.stairsGuidance,
      },
    };
    final existing = matched[node.key];
    if (existing == null) {
      final id = await db.insert(DBConstants.nodeTable, {
        ...values,
        if (!node.hasDetails) DBConstants.nodeNfcId: node.nfcUid,
      });
      idsByKey[node.key] = id;
      nodesInserted++;
      lines.add(
        'Nokta eklendi: "${node.name}" (${_tagLabel(node)}, node_id: $id).',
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
      'Nokta güncellendi: "${node.name}" (${_tagLabel(node)}, '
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
        '${c.distanceMeters} m, '
        '${c.heading != null ? 'yön ${c.heading}°' : c.direction.dbValue}';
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
          heading: c.heading,
          doorSide: c.doorSide,
          note: c.note,
        ).toMap(),
      );
      connectionsInserted++;
      lines.add('Bağlantı eklendi: $describe.');
    } else if ((existing[DBConstants.distanceMeters] as num).toDouble() ==
            c.distanceMeters &&
        existing[DBConstants.direction] == c.direction.dbValue &&
        existing[DBConstants.heading] == c.heading &&
        existing[DBConstants.doorSide] == c.doorSide?.dbValue &&
        existing[DBConstants.connectionNote] == c.note) {
      connectionsUnchanged++;
    } else {
      await db.update(
        DBConstants.connectionTable,
        {
          DBConstants.distanceMeters: c.distanceMeters,
          DBConstants.direction: c.direction.dbValue,
          if (c.heading != null || existing[DBConstants.heading] != null)
            DBConstants.heading: c.heading,
          if (c.doorSide != null || existing[DBConstants.doorSide] != null)
            DBConstants.doorSide: c.doorSide?.dbValue,
          if (c.note != null || existing[DBConstants.connectionNote] != null)
            DBConstants.connectionNote: c.note,
        },
        where: '${DBConstants.connectionId} = ?',
        whereArgs: [existing[DBConstants.connectionId]],
      );
      connectionsUpdated++;
      lines.add('Bağlantı güncellendi: $describe.');
    }
  }

  // 5) Dosya, kendi noktalarının bağlantılarının da tek kaynağıdır: bu
  // noktalara dokunan ama dosyada olmayan bağlantılar (ör. eski kısayollar)
  // silinir. Eski iki noktalı yöntemde bağlantılar silinmez.
  final ownIds = {
    for (final n in seed.nodes.where((n) => n.hasDetails)) idsByKey[n.key]!,
  };
  final wanted = {
    for (final c in seed.connections)
      (idsByKey[c.fromKey]!, idsByKey[c.toKey]!),
  };
  for (final row in await db.query(DBConstants.connectionTable)) {
    final from = row[DBConstants.startNodeId] as int;
    final to = row[DBConstants.destinationNodeId] as int;
    if (!(ownIds.contains(from) || ownIds.contains(to))) continue;
    if (wanted.contains((from, to))) continue;
    await db.delete(
      DBConstants.connectionTable,
      where: '${DBConstants.connectionId} = ?',
      whereArgs: [row[DBConstants.connectionId]],
    );
    connectionsDeleted++;
    lines.add(
      'Bağlantı silindi: ${await _nodeName(db, from)} → '
      '${await _nodeName(db, to)}, ${row[DBConstants.distanceMeters]} m '
      '(dosyada yok).',
    );
  }

  // Ara noktalar, merdivenler ve asansörler kartsızdır (tasarım); bekleyen
  // sayılmaz.
  final taggable = seed.nodes.where(
    (n) =>
        n.hasDetails &&
        n.kind != null &&
        n.kind != NodeKind.waypoint &&
        !n.kind!.isTransition,
  );
  return FieldSeedReport(
    lines: lines,
    nodesInserted: nodesInserted,
    nodesUpdated: nodesUpdated,
    nodesUnchanged: nodesUnchanged,
    connectionsInserted: connectionsInserted,
    connectionsUpdated: connectionsUpdated,
    connectionsUnchanged: connectionsUnchanged,
    nodesDeleted: stale.length,
    connectionsDeleted: connectionsDeleted,
    taggedNodes: taggable.where((n) => n.nfcUid != null).length,
    untaggedNodes: [
      for (final n in taggable)
        if (n.nfcUid == null)
          n.planCode == null ? n.key : '${n.key} (${n.planCode})',
    ],
  );
}

/// Dosyanın önceki bir sürümünden kalan etiketsiz ara noktaları bulur
/// (node_id → satır).
///
/// Aday: anahtarı olan, anahtarı dosyada bulunmayan `waypoint`. Birbirine
/// bağlı adaylar bir grup oluşturur. Grubun dışarıdaki bütün komşuları
/// dosyadaki noktalarsa (ya da hiç komşusu yoksa) grup eskidir. Dosya dışındaki
/// başka bir noktaya bağlı grup başka bir veriye ait olabilir; korunur.
Map<int, Map<String, Object?>> _staleWaypoints({
  required List<Map<String, Object?>> rows,
  required Set<String> fileKeys,
  required Set<int> fileNodeIds,
  required List<Map<String, Object?>> connections,
}) {
  final candidates = {
    for (final r in rows)
      if (r[DBConstants.nodeKind] == NodeKind.waypoint.dbValue &&
          r[DBConstants.nodeKey] != null &&
          !fileKeys.contains(r[DBConstants.nodeKey]))
        r[DBConstants.nodeId] as int: r,
  };
  final neighbors = <int, Set<int>>{};
  for (final c in connections) {
    final a = c[DBConstants.startNodeId] as int;
    final b = c[DBConstants.destinationNodeId] as int;
    (neighbors[a] ??= {}).add(b);
    (neighbors[b] ??= {}).add(a);
  }

  final stale = <int, Map<String, Object?>>{};
  final seen = <int>{};
  for (final start in candidates.keys) {
    if (!seen.add(start)) continue;
    final group = <int>{start};
    final pending = [start];
    var foreign = false;
    while (pending.isNotEmpty) {
      for (final n in neighbors[pending.removeLast()] ?? const <int>{}) {
        if (candidates.containsKey(n)) {
          if (group.add(n)) {
            seen.add(n);
            pending.add(n);
          }
        } else if (!fileNodeIds.contains(n)) {
          foreign = true;
        }
      }
    }
    if (!foreign) {
      for (final id in group) {
        stale[id] = candidates[id]!;
      }
    }
  }
  return stale;
}

Future<String> _nodeName(DatabaseExecutor db, int id) async {
  final rows = await db.query(
    DBConstants.nodeTable,
    columns: [DBConstants.nodeName],
    where: '${DBConstants.nodeId} = ?',
    whereArgs: [id],
  );
  return rows.isEmpty
      ? 'node_id $id'
      : rows.single[DBConstants.nodeName]! as String;
}

/// [seed]'i tek bir transaction içinde yükler: herhangi bir adım başarısız
/// olursa hiçbir değişiklik kalmaz.
Future<FieldSeedReport> loadFieldSeed(Database db, FieldSeed seed) =>
    db.transaction((txn) => applyFieldSeed(txn, seed));

/// Release derlemesinde saha verisini yüklemek için açık izin:
/// `--dart-define=FIELD_SEED_RELEASE=true`. Verilmezse release sürümü seed
/// define'ı olsa bile hiçbir şey yüklemez (test verisi kazara dağıtılmasın).
const fieldSeedInRelease = bool.fromEnvironment('FIELD_SEED_RELEASE');

/// Debug sürümünde (veya release'te [fieldSeedInRelease] ile):
/// `--dart-define-from-file` ile saha verisi verildiyse veritabanına yükler
/// ve sonucu `[SAHA]` önekiyle günlüğe yazar. Hata uygulamayı durdurmaz.
Future<void> runFieldSeedInDebug(Database db) async {
  if (!kDebugMode && !fieldSeedInRelease) return;
  try {
    final seed = FieldSeed.fromEnvironment();
    if (seed == null) return;
    final report = await loadFieldSeed(db, seed);
    for (final line in report.lines) {
      debugPrint('[SAHA] $line');
    }
    debugPrint('[SAHA] ${report.summary}');
    final tags = report.tagSummary;
    if (tags != null) debugPrint('[SAHA] $tags');
  } on FieldSeedException catch (e) {
    debugPrint('[SAHA] Veri yüklenmedi.');
    for (final error in e.errors) {
      debugPrint('[SAHA] HATA: $error');
    }
  } catch (e) {
    debugPrint('[SAHA] Veri yüklenirken beklenmeyen hata: $e');
  }
}
