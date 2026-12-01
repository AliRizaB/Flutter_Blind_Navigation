import 'package:flutter_blind_navigation/model/navigation_node.dart';



const _genericWords = {'oda', 'odası', 'numaralı', 'numara', 'kat', 'blok'};

final _punctuation = RegExp(r'[.,!?;:"“”]');
final _whitespace = RegExp(r'\s+');
final _apostrophes = RegExp(r"['’`´]");
final _digitGap = RegExp(r'(\d) (?=\d)');
final _leadingNumber = RegExp(r'^(\d+)\D*$');
final _onlyDigits = RegExp(r'^\d+$');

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
      .replaceAllMapped(_digitGap, (m) => m[1]!);
  return [
    for (final t in cleaned.split(' '))
      if (t.isNotEmpty)
        query ? (_leadingNumber.firstMatch(t)?.group(1) ?? t) : t,
  ];
}

/// Düğüm adındaki kaç kelimenin cümlede geçtiği.
/// Sayılar birebir, kelimeler ekli hâliyle ("hocanın" ↔ "hoca") eşleşir.
int _score(List<String> nodeTokens, List<String> queryTokens) {
  var score = 0;
  for (final t in nodeTokens) {
    if (_genericWords.contains(t)) continue;
    if (_onlyDigits.hasMatch(t)) {
      if (queryTokens.contains(t)) score++;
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
DestinationMatch matchDestination(
  String spoken,
  Iterable<NavigationNode> nodes,
) {
  final query = normalizePlaceName(spoken);
  if (query.isEmpty) return const DestinationEmpty();

  final nodeList = nodes.toList();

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
