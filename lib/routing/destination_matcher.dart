import 'package:flutter_blind_navigation/model/navigation_node.dart';

final _punctuation = RegExp(r'[.,!?;:"“”]');
final _whitespace = RegExp(r'\s+');
final _digitsOnly = RegExp(r'^\d+$');

/// Kesme işaretinden sonraki ek: "Veli'nin" → "Veli", "103'e" → "103".
final _apostropheSuffix = RegExp(r"['’]\S*");

/// Yer adını karşılaştırma için sadeleştirir.
///
/// Türkçe büyük/küçük harf kuralını uygular (`I` → `ı`, `İ` → `i`),
/// STT'nin eklediği noktalamayı (`autoPunctuation`) atar, tekrarlanan
/// boşlukları teke indirir ve baştaki/sondaki boşlukları siler.
String normalizePlaceName(String input) {
  final lowered = input.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();
  return lowered
      .replaceAll(_punctuation, ' ')
      .replaceAll(_whitespace, ' ')
      .trim();
}

/// Yer adının seslendirilen hâli: yalnızca sayıdan oluşan adlar
/// "103 numaralı oda" olarak okunur, diğerleri olduğu gibi kalır.
String spokenPlaceName(String name) {
  final trimmed = name.trim();
  return _digitsOnly.hasMatch(trimmed) ? '$trimmed numaralı oda' : trimmed;
}

const _numberWords = {
  'sıfır': 0,
  'bir': 1,
  'iki': 2,
  'üç': 3,
  'dört': 4,
  'beş': 5,
  'altı': 6,
  'yedi': 7,
  'sekiz': 8,
  'dokuz': 9,
  'on': 10,
  'yirmi': 20,
  'otuz': 30,
  'kırk': 40,
  'elli': 50,
  'altmış': 60,
  'yetmiş': 70,
  'seksen': 80,
  'doksan': 90,
  'yüz': 100,
  'bin': 1000,
};

/// Sayı sözcüklerine gelebilen ekler, uzundan kısaya ("ikiye", "bire",
/// "üçe", "dörde", "ona", "yüzüncü" değil).
const _numberSuffixes = [
  'den', 'dan', 'ten', 'tan', 'nin', 'nın', 'nun', 'nün', //
  'ye', 'ya', 'ne', 'na', 'de', 'da', 'te', 'ta', 'in', 'ın', 'un', 'ün',
  'yi', 'yı', 'yu', 'yü', //
  'e', 'a', 'i', 'ı', 'u', 'ü',
];

/// Sözcüğün sayı değeri; ekli hâlleri de tanır ("ikiye" → 2,
/// "dörde" → 4). Sayı değilse `null`.
int? _numberValue(String word) {
  final direct = _numberWords[word];
  if (direct != null) return direct;
  for (final suffix in _numberSuffixes) {
    if (word.length <= suffix.length + 1 || !word.endsWith(suffix)) continue;
    final stem = word.substring(0, word.length - suffix.length);
    final value =
        _numberWords[stem] ??
        // Ünsüz yumuşaması: dörd-e → dört.
        (stem.endsWith('d')
            ? _numberWords['${stem.substring(0, stem.length - 1)}t']
            : null);
    if (value != null) return value;
  }
  return null;
}

/// Ardışık Türkçe sayı sözcüklerini rakama çevirir:
/// `["yüz", "üç"]` → `["103"]`, `["toplantı", "odası", "bir"]` →
/// `["toplantı", "odası", "1"]`.
List<String> joinNumberWords(List<String> words) {
  final out = <String>[];
  var total = 0;
  var current = 0;
  var inNumber = false;

  void flush() {
    if (!inNumber) return;
    out.add('${total + current}');
    total = 0;
    current = 0;
    inNumber = false;
  }

  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    final next = i + 1 < words.length ? words[i + 1] : null;
    // Tek başına "bir", ardından yer adına ait bir sözcük geliyorsa sayı
    // değil, belirteçtir: "bir daha", "bir odaya". Sonda veya dolgu
    // sözcüğünden önce ise sayıdır: "toplantı odası bir (gitmek ...)".
    final isArticle =
        word == 'bir' &&
        !inNumber &&
        next != null &&
        _numberValue(next) == null &&
        !_fillerWords.contains(next);
    final value = isArticle ? null : _numberValue(word);
    if (value == null) {
      flush();
      out.add(word);
      continue;
    }
    inNumber = true;
    if (value == 1000) {
      total += (current == 0 ? 1 : current) * 1000;
      current = 0;
    } else if (value == 100) {
      current = (current == 0 ? 1 : current) * 100;
    } else {
      current += value;
    }
  }
  flush();
  return out;
}

/// Hedef cümlesinde yer adına ait olmayan sözcükler ("... gitmek
/// istiyorum", "beni ... götür", "103 nolu oda").
const _fillerWords = {
  'gitmek',
  'istiyorum',
  'istiyoruz',
  'git',
  'gidelim',
  'gideyim',
  'götür',
  'götürür',
  'müsün',
  'misin',
  'beni',
  'bana',
  'lütfen',
  'nerede',
  'nasıl',
  'giderim',
  'yol',
  'yolu',
  'için',
  'hedef',
  'hedefim',
  'nolu',
  'numara',
};

/// Metni karşılaştırılabilir sözcüklere ayırır: sadeleştirir, kesme
/// işaretli ekleri atar ve sayı sözcüklerini rakama çevirir.
List<String> _words(String text) {
  final normalized = normalizePlaceName(text).replaceAll(_apostropheSuffix, '');
  if (normalized.isEmpty) return const [];
  return joinNumberWords(
    normalized.split(' ').where((w) => w.isNotEmpty).toList(),
  );
}

/// Söylenen sözcük, adın bir sözcüğüyle eşleşiyor mu? Türkçe ekler için
/// ortak kök yeterlidir ("odasına" ↔ "odası", "toplantıya" ↔ "toplantı");
/// sayılar ise birebir eşleşmelidir ("10" ≠ "103").
bool _wordMatches(String spoken, String nameWord) {
  if (spoken == nameWord) return true;
  if (_digitsOnly.hasMatch(spoken) || _digitsOnly.hasMatch(nameWord)) {
    return false;
  }
  final shorter = spoken.length < nameWord.length ? spoken : nameWord;
  var prefix = 0;
  while (prefix < shorter.length && spoken[prefix] == nameWord[prefix]) {
    prefix++;
  }
  if (prefix == shorter.length) return shorter.length >= 3;
  // Ortak kök + en fazla iki harflik farklı ek: "odaya" ↔ "odası".
  return prefix >= 3 && prefix >= shorter.length - 2;
}

/// Söylenen hedefin kayıtlı düğümlerle eşleşme sonucu.
sealed class DestinationMatch {
  const DestinationMatch();
}

/// Söylenen metin sadeleştirildikten sonra boş kaldı.
class DestinationEmpty extends DestinationMatch {
  const DestinationEmpty();
}

/// Tek bir düğüm eşleşti.
class DestinationFound extends DestinationMatch {
  final NavigationNode node;

  /// Adın tamamı söylendiyse `true`; cümle içinden/kısmi eşleştiyse
  /// `false` (yanlış duyma olabilir; kullanıcıya onaylatılır).
  final bool exact;

  const DestinationFound(this.node, {this.exact = true});
}

/// Hiçbir düğüm adı eşleşmedi.
class DestinationNotFound extends DestinationMatch {
  const DestinationNotFound();
}

/// Birden çok düğüm eşleşti; hiçbiri otomatik seçilmez.
class DestinationAmbiguous extends DestinationMatch {
  final List<NavigationNode> candidates;

  DestinationAmbiguous(List<NavigationNode> candidates)
    : candidates = List.unmodifiable(candidates);
}

/// [spoken] metnini [nodes] içindeki düğüm adlarıyla eşleştirir.
///
/// 1. Adın tamamı söylendiyse ("Kütüphane" ↔ "kütüphane.") o düğüm(ler).
/// 2. Değilse ad, cümlenin içinde aranır; adla ilgisiz sözcükler ("ben",
///    "gitmek istiyorum", "acaba ... nerede") yok sayılır:
///    "Ali Veli'nin odasına gitmek istiyorum" → "Profesör Ali Veli'nin
///    Odası", "Toplantı odasına nasıl giderim" → "Toplantı Odası 1",
///    "yüz üçe gitmek istiyorum" → "103" ("103 numaralı oda").
///
/// Puanlama: her düğüm için adının kaç sözcüğünün cümlede geçtiği sayılır
/// (Türkçe ekler ortak kökle eşleşir). En yüksek puanlı düğüm seçilir;
/// eşitlik belirsizliktir. Kurallar:
/// - Birden çok adda geçen sözcükler ("oda", "odası") tek başına bir
///   düğümü seçtirmez; yalnızca bunlar eşleşirse ve birden çok aday varsa
///   sonuç belirsizdir (seçenekler okunur).
/// - Cümlede sayı varsa ve düğüm adında farklı bir sayı varsa o düğüm
///   elenir ("Toplantı Odası 2" → "Toplantı Odası 1" seçilmez).
DestinationMatch matchDestination(
  String spoken,
  Iterable<NavigationNode> nodes,
) {
  final query = normalizePlaceName(spoken);
  if (query.isEmpty) return const DestinationEmpty();

  final exact = [
    for (final node in nodes)
      if (normalizePlaceName(node.name) == query) node,
  ];
  if (exact.isNotEmpty) return _result(exact, exact: true);

  final words = _words(spoken).where((w) => !_fillerWords.contains(w)).toList();
  if (words.isEmpty) return const DestinationEmpty();
  final spokenNumbers = words.where(_digitsOnly.hasMatch).toSet();

  final names = {
    for (final node in nodes) node: _words(spokenPlaceName(node.name)),
  };

  /// Bir ad sözcüğü başka bir düğümün adında da geçiyorsa ortaktır.
  bool isShared(NavigationNode owner, String nameWord) => names.entries.any(
    (e) => e.key != owner && e.value.any((w) => _wordMatches(nameWord, w)),
  );

  final scored = <(NavigationNode, int, bool)>[];
  for (final MapEntry(key: node, value: nameWords) in names.entries) {
    final nameNumbers = nameWords.where(_digitsOnly.hasMatch).toSet();
    if (spokenNumbers.isNotEmpty &&
        nameNumbers.isNotEmpty &&
        spokenNumbers.intersection(nameNumbers).isEmpty) {
      continue;
    }
    final hits = nameWords
        .where((n) => words.any((w) => _wordMatches(w, n)))
        .toList();
    if (hits.isEmpty) continue;
    scored.add((node, hits.length, hits.any((h) => !isShared(node, h))));
  }

  final distinctive = scored.where((s) => s.$3).toList();
  if (distinctive.isEmpty) {
    // Yalnızca ortak sözcükler ("oda"): tek aday seçilmez, birden çoksa
    // seçenekler okunur.
    return scored.length < 2
        ? const DestinationNotFound()
        : DestinationAmbiguous([for (final s in scored) s.$1]);
  }
  final best = distinctive.map((s) => s.$2).reduce((a, b) => a > b ? a : b);
  return _result([
    for (final s in distinctive)
      if (s.$2 == best) s.$1,
  ], exact: false);
}

DestinationMatch _result(List<NavigationNode> matches, {required bool exact}) =>
    switch (matches.length) {
      0 => const DestinationNotFound(),
      1 => DestinationFound(matches.single, exact: exact),
      _ => DestinationAmbiguous(matches),
    };

/// Yolu yeniden okutma isteği mi? "Tekrar et", "yolu tekrarla", "bir daha
/// söyler misin", "anlamadım, tekrar eder misin" gibi; cümlenin geri kalanı
/// serbesttir. (Cümle aynı zamanda bir yer adı içeriyorsa çağıran taraf
/// hedefe öncelik verir.)
bool isRepeatCommand(String spoken) {
  final words = normalizePlaceName(
    spoken,
  ).split(' ').where((w) => w.isNotEmpty).toList();
  for (var i = 0; i < words.length; i++) {
    final w = words[i];
    if (w.startsWith('tekrar') ||
        w.startsWith('anlamad') ||
        w.startsWith('anlayamad') ||
        w.startsWith('duyamad') ||
        w.startsWith('duymad')) {
      return true;
    }
    if (w == 'bir' && i + 1 < words.length && words[i + 1] == 'daha') {
      return true;
    }
  }
  return false;
}
