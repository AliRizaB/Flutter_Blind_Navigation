import 'package:flutter_blind_navigation/model/navigation_node.dart';



const _genericWords = {'oda', 'odası', 'numaralı', 'numara', 'kat', 'blok'};

/// STT'nin harfi adıyla yazabildiği durumlar ("pe 104" → "p104"). Sık
/// kullanılan kelimelerle karışan harf adları ("de", "ne", "ve") alınmadı.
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

final _punctuation = RegExp(r'[.,!?;:"“”]');
final _whitespace = RegExp(r'\s+');
final _apostrophes = RegExp(r"['’`´]");
final _digitGap = RegExp(r'(\d) (?=\d)');
final _leadingNumber = RegExp(r'^(\d+)\D*$');
final _onlyDigits = RegExp(r'^\d+$');

/// Harf + sayı oda kodu ("p104"); sondaki ek ("p104e") atılır.
final _roomCode = RegExp(r'^([a-zçğıöşü])(\d+)\D*$');

/// Tek harf (veya harf adı) ile ardından gelen sayı: "p 104", "pe 104".
final _letterDigitGap = RegExp(r'(^| )([a-zçğıöşü]{1,2}) (?=\d)');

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

  const DestinationFound(this.node);
}

/// Hiçbir düğüm adı eşleşmedi.
class DestinationNotFound extends DestinationMatch {
  const DestinationNotFound();
}

/// Birden çok düğüm aynı ada sahip; hiçbiri otomatik seçilmez.
class DestinationAmbiguous extends DestinationMatch {
  final List<NavigationNode> candidates;

  DestinationAmbiguous(List<NavigationNode> candidates)
    : candidates = List.unmodifiable(candidates);
}

/// Metni kelimelere ayırır. Rakamlar arasındaki boşluk birleştirilir
/// ("1.102" ve "1 102" → "1102"). [query] doğruysa "1102'ye" → "1102".
List<String> _tokens(String text, {bool query = false}) {
  final cleaned = normalizePlaceName(text.replaceAll(_apostrophes, ''))
      .replaceAllMapped(_digitGap, (m) => m[1]!)
      .replaceAllMapped(_letterDigitGap, (m) {
        final letter = m[2]!;
        final single = letter.length == 1 ? letter : _letterNames[letter];
        return single == null ? m[0]! : '${m[1]}$single';
      });
  return [
    for (final t in cleaned.split(' '))
      if (t.isNotEmpty) query ? _queryToken(t) : t,
  ];
}

/// Sorgu kelimesinden ekleri atar: "104'e" → "104", "p104e" → "p104".
String _queryToken(String t) {
  final number = _leadingNumber.firstMatch(t);
  if (number != null) return number[1]!;
  final code = _roomCode.firstMatch(t);
  if (code != null) return '${code[1]}${code[2]}';
  return t;
}

/// Düğüm adındaki kaç kelimenin cümlede geçtiği.
/// Sayılar birebir, kelimeler ekli hâliyle ("hocanın" ↔ "hoca") eşleşir.
int _score(List<String> nodeTokens, List<String> queryTokens) {
  var score = 0;
  for (final t in nodeTokens) {
    if (_genericWords.contains(t)) continue;
    final code = _roomCode.firstMatch(t);
    if (_onlyDigits.hasMatch(t)) {
      if (queryTokens.contains(t)) score++;
    } else if (code != null && code[0] == t) {
      // "P104" hem "p104" hem yalnızca "104" ile eşleşir.
      if (queryTokens.contains(t) || queryTokens.contains(code[2])) score++;
    } else if (t.length >= 3 && queryTokens.any((q) => q.startsWith(t))) {
      score++;
    }
  }
  return score;
}

/// [spoken] cümlesinden hedef düğümü bulur.
///
/// Önce adın tamamı birebir eşleşir (eski davranış). Olmazsa düğüm adındaki
/// kelimeler cümlede aranır; en çok kelimeyi tutturan düğüm seçilir,
/// beraberlikte [DestinationAmbiguous] döner.
///
/// Etiketsiz ara noktalar ([NodeKind.waypoint]) hedef olarak seçilmez.
DestinationMatch matchDestination(
  String spoken,
  Iterable<NavigationNode> nodes,
) {
  final query = normalizePlaceName(spoken);
  if (query.isEmpty) return const DestinationEmpty();

  final nodeList = nodes.where((n) => !n.isWaypoint).toList();

  final exact = [
    for (final node in nodeList)
      if (normalizePlaceName(node.name) == query) node,
  ];
  if (exact.length == 1) return DestinationFound(exact.single);
  if (exact.length > 1) return DestinationAmbiguous(exact);

  final queryTokens = _tokens(spoken, query: true);
  var best = 0;
  var bestNodes = <NavigationNode>[];
  for (final node in nodeList) {
    final score = _score(_tokens(node.name), queryTokens);
    if (score == 0 || score < best) continue;
    if (score > best) {
      best = score;
      bestNodes = [];
    }
    bestNodes.add(node);
  }

  return switch (bestNodes.length) {
    0 => const DestinationNotFound(),
    1 => DestinationFound(bestNodes.single),
    _ => DestinationAmbiguous(bestNodes),
  };
}
