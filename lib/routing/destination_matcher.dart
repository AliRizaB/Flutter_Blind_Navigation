import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';

final _punctuation = RegExp(r'[.,!?;:"“”]');
final _whitespace = RegExp(r'\s+');
final _digitsOnly = RegExp(r'^\d+$');

/// Kesme işaretinden sonraki ek: "Veli'nin" → "Veli", "103'e" → "103".
final _apostropheSuffix = RegExp(r"['’`´]\S*");

/// Harf + sayı oda kodu ("p104"); sondaki ek ("p104e") atılır.
final _roomCode = RegExp(r'^([a-zçğıöşü])(\d+)\D*$');

/// STT'nin harfi adıyla yazabildiği durumlar ("pe 104" → "p104"). Sık
/// kullanılan sözcüklerle karışan harf adları ("de", "ne", "ve") alınmadı.
const _letterNames = {
  'be': 'b',
  'ce': 'c',
  'fe': 'f',
  'ge': 'g',
  'he': 'h',
  'ke': 'k',
  'le': 'l',
  'me': 'm',
  'pe': 'p',
  're': 'r',
  'se': 's',
  'te': 't',
  'ye': 'y',
  'ze': 'z',
};

/// Sözcüklerin oda kodu hâli: "p 104" / "pe 104" → "p104", "p104e" →
/// "p104"; yazıyla bölünmüş sayılar birleşir ("1 102" → "1102").
List<String> _joinRoomCodes(List<String> words) {
  final out = <String>[];
  for (final word in words) {
    final prev = out.lastOrNull;
    if (prev != null && _digitsOnly.hasMatch(word)) {
      final letter = prev.length == 1 ? prev : _letterNames[prev];
      if (letter != null && RegExp(r'^[a-zçğıöşü]$').hasMatch(letter)) {
        out[out.length - 1] = '$letter$word';
        continue;
      }
      if (_digitsOnly.hasMatch(prev)) {
        out[out.length - 1] = '$prev$word';
        continue;
      }
    }
    final code = _roomCode.firstMatch(word);
    out.add(code == null ? word : '${code[1]}${code[2]}');
  }
  return out;
}

/// Oda kodunun sayı kısmı ("p104" → "104"); oda kodu değilse `null`.
String? _roomCodeNumber(String word) {
  final code = _roomCode.firstMatch(word);
  return code != null && code[0] == word ? code[2] : null;
}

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
/// "103 numaralı oda" ("room 103") olarak okunur, diğerleri olduğu gibi
/// kalır.
String spokenPlaceName(String name) {
  final trimmed = name.trim();
  return _digitsOnly.hasMatch(trimmed) ? l10n.roomNumber(trimmed) : trimmed;
}

/// Ad bir oda kodu mu ("104", "P104", "B 12a")? Onay sorusunda "104
/// numaralı odaya" diye okunur.
bool isRoomCodeName(String name) => _roomCodeName.hasMatch(name.trim());

final _roomCodeName = RegExp(r'^[A-Za-zÇĞİÖŞÜçğıöşü]?\s?\d+[A-Za-z]?$');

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
  return _joinRoomCodes(
    joinNumberWords(normalized.split(' ').where((w) => w.isNotEmpty).toList()),
  );
}

/// Söylenen sözcük, adın bir sözcüğüyle eşleşiyor mu? Türkçe ekler için
/// ortak kök yeterlidir ("odasına" ↔ "odası", "toplantıya" ↔ "toplantı");
/// sayılar ise birebir eşleşmelidir ("10" ≠ "103").
/// Asansör/merdiven sözcüğü mü ("asansöre", "merdivenden", "stairs")?
bool _isTransitionWord(String w) =>
    w.startsWith('asansör') ||
    w.startsWith('merdiven') ||
    w.startsWith('elevator') ||
    w.startsWith('stair') ||
    w == 'lift';

bool _wordMatches(String spoken, String nameWord) {
  if (spoken == nameWord) return true;
  // "P104" yalnızca "104" söylenince de eşleşir.
  if (_roomCodeNumber(nameWord) == spoken) return true;
  // Rakam içeren sözcükler (sayılar, oda kodları) birebir eşleşmeli:
  // "p104" ile "p101" ortak kök sayılmaz.
  if (_hasDigit.hasMatch(spoken) || _hasDigit.hasMatch(nameWord)) {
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

final _hasDigit = RegExp(r'\d');

/// Okunurken atlanan unvan sözcükleri.
const _titleWords = {
  'prof.',
  'doç.',
  'dr.',
  'öğr.',
  'üyesi',
  'arş.',
  'gör.',
  'görevlisi',
};

/// Oda kodu olmayan adlarda atlanan unvanlar (noktasız ve açık yazılmış
/// hâlleriyle): "Profesör Ali Veli'nin Odası" → "Ali Veli'nin Odası".
const _spelledTitles = {
  'prof',
  'profesör',
  'doç',
  'doçent',
  'dr',
  'doktor',
  'öğr',
  'üyesi',
  'arş',
  'gör',
  'görevlisi',
};

/// Addaki unvan sözcüklerini atar. Son sözcük unvan olsa da kalır ("Oda
/// Doktor" gibi bir ad boş kalmasın). Unvan yoksa ad değişmez.
String withoutTitles(String name) {
  final words = name.trim().split(RegExp(r'\s+'));
  final kept = <String>[
    for (final (i, w) in words.indexed)
      if (i == words.length - 1 ||
          !_spelledTitles.contains(normalizePlaceName(w)))
        w,
  ];
  return kept.join(' ');
}

/// Kişi adından sonra gelen iyelik eki ("Koç'un odası" → "Koç").
final _possessive = RegExp(r"['’](n?[ıiuü]n|n[ıiuü]n)$");

/// Uzun oda adının seçenek olarak okunan kısa hâli: oda kodu ve kişilerin
/// adı, unvansız. "P104 Arş. Gör. Oğuzhan Arı odası, Arş. Gör. Burak
/// Arslan odası" → "P104 (Oğuzhan Arı ve Burak Arslan)". Oda kodu veya
/// kişi adı yoksa ad, unvanları atılarak ([withoutTitles]) kalır. Veri
/// değişmez; uygulamanın söylediği her yer adı bu kısa hâldir (onay, konum,
/// varış, rota adımları). Tam ad yalnızca listede ve geliştirici ekranında
/// görünür.
String shortPlaceName(String name) {
  final trimmed = name.trim();
  final space = trimmed.indexOf(' ');
  if (space < 0) return spokenPlaceName(trimmed);
  final code = trimmed.substring(0, space);
  if (!_roomCode.hasMatch(normalizePlaceName(code)) ||
      _roomCodeNumber(normalizePlaceName(code)) == null) {
    return spokenPlaceName(withoutTitles(trimmed));
  }
  final people = <String>[];
  for (final part in trimmed.substring(space + 1).split(',')) {
    final all = part.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final words = [
      for (final w in all)
        if (!_titleWords.contains(normalizePlaceNameKeepDots(w))) w,
    ];
    // Kişi adı ancak unvanla ya da "... odası" ile yazılmışsa tanınır;
    // "P211 kapısı", "P101 köşesi" gibi adlar değişmez.
    var isPerson = words.length != all.length;
    while (words.isNotEmpty &&
        {'odası', 'odasi'}.contains(normalizePlaceName(words.last))) {
      words.removeLast();
      isPerson = true;
    }
    if (!isPerson) return spokenPlaceName(withoutTitles(trimmed));
    if (words.isEmpty) continue;
    words[words.length - 1] = words.last.replaceFirst(_possessive, '');
    people.add(words.join(' '));
  }
  if (people.isEmpty) return code;
  return '$code (${people.join(' ${l10n.and} ')})';
}

/// Unvan karşılaştırması için küçük harf (Türkçe), nokta korunur.
String normalizePlaceNameKeepDots(String word) =>
    word.replaceAll('I', 'ı').replaceAll('İ', 'i').toLowerCase();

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
/// - Cümle içinden bulunan ad, sözcüklerinin hepsi birebir söylendiyse
///   ("P114'e gitmek istiyorum") kesin sayılır; ekli/eksik söylendiyse
///   ("girişe", "toplantı odası") [DestinationFound.exact] `false` olur.
/// - Oda kodları harf adıyla veya boşlukla söylenebilir ("pe 104", "p 104",
///   "P104'e") ve yalnızca sayıyla da eşleşir ("104" → "P104").
/// - Etiketsiz ara noktalar ([NodeKind.waypoint]) hedef olarak seçilmez.
/// - Asansör ve merdivenler cümlede "asansör"/"merdiven" (ya da "elevator",
///   "stairs") geçmiyorsa aday değildir: "sağ giriş" denince "Zemin kat sağ
///   giriş merdiveni" ve "Zemin kat sağ asansör" sorulmaz.
/// - "asansör"/"merdiven" sözcükleri başka adlarla ortak kökten eşleşmez:
///   "merdiven" denince "Kazım Mert'in odası" aday olmaz.
/// - Eşit puanda adının bütün sözcükleri söylenen ad öne geçer: "sağ
///   girişe" → "Sağ giriş" (2/2), "Zemin kat sağ giriş merdiveni" (2/5)
///   değil.
DestinationMatch matchDestination(
  String spoken,
  Iterable<NavigationNode> allNodes,
) {
  final query = normalizePlaceName(spoken);
  if (query.isEmpty) return const DestinationEmpty();
  final nodes = allNodes.where((n) => !n.isWaypoint).toList();

  final exact = [
    for (final node in nodes)
      if (normalizePlaceName(node.name) == query) node,
  ];
  if (exact.isNotEmpty) return _result(exact, exact: true);

  final words = _words(spoken).where((w) => !_fillerWords.contains(w)).toList();
  if (words.isEmpty) return const DestinationEmpty();
  final spokenNumbers = {
    ...words.where(_digitsOnly.hasMatch),
    ...words.map(_roomCodeNumber).nonNulls,
  };

  final mentionsTransition = words.any(_isTransitionWord);
  final names = {
    for (final node in nodes)
      if (mentionsTransition || !(node.kind?.isTransition ?? false))
        node: _words(spokenPlaceName(node.name)),
  };

  /// Bir ad sözcüğü başka bir düğümün adında da geçiyorsa ortaktır.
  bool isShared(NavigationNode owner, String nameWord) => names.entries.any(
    (e) => e.key != owner && e.value.any((w) => _wordMatches(nameWord, w)),
  );

  /// Adın her sözcüğü birebir söylendi mi ("P114'e" → "p114"; oda kodu
  /// yalnızca sayısıyla da olur: "104" → "P104")? Öyleyse yanlış duyma
  /// ihtimali düşüktür; onay sorulmaz.
  bool saidInFull(List<String> nameWords) =>
      nameWords.every(
        (n) => words.any((w) => w == n || _roomCodeNumber(n) == w),
      ) ||
      // Oda kodu tek başına da tam sayılır ("P122" → "P122 Dr. ... odası");
      // kod birebir eşleşmeli olduğu için yanlış duyma riski düşüktür.
      (nameWords.isNotEmpty &&
          _roomCodeNumber(nameWords.first) != null &&
          words.any(
            (w) =>
                w == nameWords.first || _roomCodeNumber(nameWords.first) == w,
          ));

  // (düğüm, eşleşen sözcük sayısı, ayırt edici sözcük var mı, adın bütün
  // sözcükleri söylendi mi)
  final scored = <(NavigationNode, int, bool, bool)>[];
  for (final MapEntry(key: node, value: nameWords) in names.entries) {
    final nameNumbers = {
      ...nameWords.where(_digitsOnly.hasMatch),
      ...nameWords.map(_roomCodeNumber).nonNulls,
    };
    if (spokenNumbers.isNotEmpty &&
        nameNumbers.isNotEmpty &&
        spokenNumbers.intersection(nameNumbers).isEmpty) {
      continue;
    }
    // "merdiven"/"asansör" yalnızca merdiven/asansör adlarında sayılır:
    // ortak kök kuralı "merdiven" ile "Mert"i eşleştiriyordu.
    final transitionNode = node.kind?.isTransition ?? false;
    final hits = nameWords
        .where(
          (n) => words.any(
            (w) =>
                (transitionNode || !_isTransitionWord(w)) && _wordMatches(w, n),
          ),
        )
        .toList();
    if (hits.isEmpty) continue;
    scored.add((
      node,
      hits.length,
      hits.any((h) => !isShared(node, h)),
      hits.length == nameWords.length,
    ));
  }

  final distinctive = scored.where((s) => s.$3).toList();
  if (distinctive.isEmpty) {
    // Yalnızca ortak sözcükler ("oda", "sağ giriş"): adının tamamı
    // söylenen tek aday seçilir; yoksa tek aday seçilmez, birden çoksa
    // seçenekler okunur.
    final full = scored.where((s) => s.$4 && s.$2 > 1).toList();
    if (full.length == 1) {
      final node = full.single.$1;
      return _result([node], exact: saidInFull(names[node]!));
    }
    return scored.length < 2
        ? const DestinationNotFound()
        : DestinationAmbiguous([for (final s in scored) s.$1]);
  }
  final best = distinctive.map((s) => s.$2).reduce((a, b) => a > b ? a : b);
  final top = [
    for (final s in distinctive)
      if (s.$2 == best) s,
  ];
  // Eşitlikte adının tamamı söylenen öne geçer.
  final topFull = [
    for (final s in top)
      if (s.$4) s,
  ];
  final winners = [for (final s in topFull.length == 1 ? topFull : top) s.$1];
  return _result(
    winners,
    exact: winners.length == 1 && saidInFull(names[winners.single]!),
  );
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
