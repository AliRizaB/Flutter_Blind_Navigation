// Pilot konumlarına NFC UID bağlama kuralları. Saf Dart: `dart run` ile
// komut satırından ve testlerden kullanılır (Flutter içe aktarmaz).

import 'dart:convert';

/// Kurala aykırı bağlama; [message] Türkçe ve kullanıcıya gösterilebilir.
class BindingException implements Exception {
  final String message;

  BindingException(this.message);

  @override
  String toString() => message;
}

/// Seed dosyasında etiketsiz ara nokta olmayan bir konum. Merdivenler ve
/// asansörler ([cardless]) listede görünür ama kart almaz.
class PilotLocation {
  final String key;
  final String name;
  final String? planCode;
  final int floor;

  /// Merdiven ya da asansör: NFC kartı konmaz (tasarım). Bekleyen
  /// sayılmaz, UID bağlanmaz.
  final bool cardless;

  /// Kartsızsa türü: "merdiven" ya da "asansör".
  final String? cardlessKind;

  const PilotLocation(
    this.key,
    this.name,
    this.planCode,
    this.floor, {
    this.cardless = false,
    this.cardlessKind,
  });

  String get describe =>
      '$key — $name${planCode == null ? '' : ' ($planCode)'}, '
      '${floor == 0 ? 'zemin kat' : '$floor. kat'}';
}

/// NFC servisinin ürettiği UID biçimi: büyük harfli, iki nokta ile ayrılmış
/// 4–10 bayt hex (ör. `04:A1:2B:9C`).
final _uidPattern = RegExp(r'^[0-9A-F]{2}(:[0-9A-F]{2}){3,9}$');

/// Boşlukları atar ve büyük harfe çevirir; biçim yanlışsa hata.
String normalizeUid(String raw) {
  final uid = raw.trim().toUpperCase();
  if (!_uidPattern.hasMatch(uid)) {
    throw BindingException(
      'Geçersiz UID: "$raw". Uygulama günlüğündeki "Eşleştirme UID" '
      'satırından birebir kopyalayın (ör. 04:A1:2B:9C).',
    );
  }
  return uid;
}

/// Seed dosyasındaki ara nokta olmayan konumlar (kartsız merdivenler ve
/// asansörler dahil), dosyadaki sırayla.
List<PilotLocation> taggableLocations(String seedSource) {
  final seed = jsonDecode(seedSource) as Map<String, dynamic>;
  return [
    for (final raw in (seed['nodes'] as List).cast<Map<String, dynamic>>())
      if (raw['kind'] != 'waypoint')
        PilotLocation(
          raw['key'] as String,
          raw['name'] as String,
          raw['plan_code'] as String?,
          raw['floor'] as int,
          cardless: _cardlessKind(raw['kind']) != null,
          cardlessKind: _cardlessKind(raw['kind']),
        ),
  ];
}

/// Kart konmayan türün Türkçe adı; kart alabilen türde `null`.
String? _cardlessKind(Object? kind) => switch (kind) {
  'stairs' => 'merdiven',
  'elevator' => 'asansör',
  _ => null,
};

/// Merdivene ya da asansöre UID bağlanmaya çalışılınca verilen hata.
BindingException _cardlessError(String key, String kind) => BindingException(
  '"$key" bir $kind. Merdivenlere ve asansörlere NFC kartı konmaz; UID '
  'bağlanamaz. Kullanıcı oraya mesafeyle yönlendirilir.',
);

PilotLocation _location(List<PilotLocation> locations, String key) {
  final found = locations.where((l) => l.key == key).firstOrNull;
  if (found == null) {
    throw BindingException(
      'Bilinmeyen konum: "$key". Etiket konulacak konumlar: '
      '${[for (final l in locations)
        if (l.cardlessKind == null) l.key].join(', ')}.',
    );
  }
  return found;
}

/// Bağlama dosyasını (`{"P104": "04:A1:...", ...}`) okur ve doğrular:
/// konum seed'de olmalı, UID geçerli biçimde olmalı, bir UID iki konuma
/// bağlanmamalı (dosya elle düzenlenmiş olabilir).
Map<String, String> parseBindings(
  String source,
  List<PilotLocation> locations,
) {
  final Object? decoded;
  try {
    decoded = jsonDecode(source);
  } on FormatException catch (e) {
    throw BindingException('Bağlama dosyası okunamadı: ${e.message}');
  }
  if (decoded is! Map<String, dynamic>) {
    throw BindingException(
      'Bağlama dosyası {"KONUM": "UID"} biçiminde bir JSON nesnesi olmalı.',
    );
  }
  final bindings = <String, String>{};
  final owners = <String, String>{};
  for (final MapEntry(:key, :value) in decoded.entries) {
    _location(locations, key);
    if (value is! String) {
      throw BindingException('"$key" için UID metin olmalı.');
    }
    final uid = normalizeUid(value);
    final owner = owners[uid];
    if (owner != null) {
      throw BindingException(
        'Aynı UID iki konuma bağlı: $uid ("$owner" ve "$key").',
      );
    }
    owners[uid] = key;
    bindings[key] = uid;
  }
  return bindings;
}

/// [uid]'yi [key] konumuna bağlar ve yeni bağlama tablosunu döndürür.
///
/// - UID başka bir konuma bağlıysa reddedilir (aynı etiket iki konumu
///   göstermez).
/// - Konum zaten başka bir UID'ye bağlıysa yalnızca [replace] ile değişir.
/// - Aynı bağ zaten varsa tablo değişmeden döner.
Map<String, String> bind(
  Map<String, String> bindings,
  List<PilotLocation> locations,
  String key,
  String rawUid, {
  bool replace = false,
}) {
  final location = _location(locations, key);
  if (location.cardless) throw _cardlessError(key, location.cardlessKind!);
  final uid = normalizeUid(rawUid);
  for (final MapEntry(key: other, value: otherUid) in bindings.entries) {
    if (otherUid == uid && other != key) {
      throw BindingException(
        'Bu UID zaten "$other" konumuna bağlı: $uid. Aynı etiket iki konuma '
        'bağlanamaz. Etiket yanlış yere bağlandıysa önce: '
        'dart run tool/pilot_uid.dart kaldir $other',
      );
    }
  }
  final current = bindings[key];
  if (current != null && current != uid && !replace) {
    throw BindingException(
      '"${location.key}" zaten $current UID\'sine bağlı. Etiketi '
      'değiştirdiyseniz: dart run tool/pilot_uid.dart degistir $key $uid',
    );
  }
  return _ordered({...bindings, key: uid}, locations);
}

/// [key] konumunun bağını kaldırır.
Map<String, String> unbind(
  Map<String, String> bindings,
  List<PilotLocation> locations,
  String key,
) {
  _location(locations, key);
  if (!bindings.containsKey(key)) {
    throw BindingException('"$key" konumuna bağlı bir UID yok.');
  }
  return _ordered({...bindings}..remove(key), locations);
}

/// Seed dosyasındaki sıraya göre dizer (dosya farkları okunaklı kalsın).
Map<String, String> _ordered(
  Map<String, String> bindings,
  List<PilotLocation> locations,
) => {
  for (final l in locations)
    if (bindings[l.key] != null) l.key: bindings[l.key]!,
};

/// Bağlama tablosunu dosyaya yazılacak JSON metnine çevirir.
String encodeBindings(Map<String, String> bindings) =>
    '${const JsonEncoder.withIndent('  ').convert(bindings)}\n';

/// UID'leri seed'deki noktalara `nfc_uid` olarak yazar. Seed'de zaten UID
/// varsa karışıklık olmasın diye hata verir.
String mergeBindings(String seedSource, Map<String, String> bindings) {
  final seed = jsonDecode(seedSource) as Map<String, dynamic>;
  final nodes = (seed['nodes'] as List).cast<Map<String, dynamic>>();
  for (final node in nodes) {
    final uid = bindings[node['key']];
    if (uid == null) continue;
    final cardless = _cardlessKind(node['kind']);
    if (cardless != null) {
      throw BindingException(
        '"${node['key']}" bir $cardless ama bağlama dosyasında UID kaydı '
        'var. Merdivenlere ve asansörlere kart konmaz; kaldırın: '
        'dart run tool/pilot_uid.dart kaldir ${node['key']}',
      );
    }
    if (node['nfc_uid'] != null) {
      throw BindingException(
        '"${node['key']}" için seed dosyasında da nfc_uid var. UID\'yi '
        'yalnızca bağlama dosyasında tutun.',
      );
    }
    node['nfc_uid'] = uid;
  }
  return jsonEncode(seed);
}
