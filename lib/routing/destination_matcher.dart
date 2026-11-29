import 'package:flutter_blind_navigation/model/navigation_node.dart';

final _punctuation = RegExp(r'[.,!?;:"“”]');
final _whitespace = RegExp(r'\s+');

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

/// [spoken] metnini [nodes] içindeki düğüm adlarıyla doğrudan eşleştirir.
///
/// İlk sürümde yalnızca adın tamamı eşleşir ("Kütüphane" ↔ "kütüphane.");
/// "kütüphaneye gitmek istiyorum" gibi cümleler eşleşmez.
DestinationMatch matchDestination(
  String spoken,
  Iterable<NavigationNode> nodes,
) {
  final query = normalizePlaceName(spoken);
  if (query.isEmpty) return const DestinationEmpty();

  final matches = [
    for (final node in nodes)
      if (normalizePlaceName(node.name) == query) node,
  ];
  return switch (matches.length) {
    0 => const DestinationNotFound(),
    1 => DestinationFound(matches.single),
    _ => DestinationAmbiguous(matches),
  };
}
