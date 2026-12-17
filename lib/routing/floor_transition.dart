import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';

/// Kat değiştirmek için seçilebilen bir asansör veya merdiven.
///
/// Aynı [group]'u taşıyan iki nokta aynı asansörün/merdivenin farklı
/// katlardaki etiketleridir. Katlar arasında grafik bağlantısı yoktur:
/// merdiven basamak mesafesi veya asansör süresi tahmin edilmez; kullanıcı
/// diğer kattaki bir etiketi okutunca rota oradan yeniden hesaplanır.
class TransitionOption {
  final String group;
  final NodeKind kind;

  /// Bulunulan kattaki etiket noktası (kat değiştirme talimatı burada verilir).
  final NavigationNode here;

  /// Hedef kattaki karşılığı.
  final NavigationNode there;

  /// Başlangıçtan [here]'e yürüyüş rotası; başlangıç [here] ise boş.
  final RouteResult route;

  const TransitionOption({
    required this.group,
    required this.kind,
    required this.here,
    required this.there,
    required this.route,
  });

  /// Seçim düğmesinde ve sesli komutta kullanılan ad.
  String get label => kind == NodeKind.elevator ? 'Asansör' : 'Merdiven';
}

/// Kat değişimi seçeneklerinin hesaplanma sonucu.
class TransitionOptions {
  /// Kullanılabilir seçenekler, kısa yürüyüş önce.
  final List<TransitionOption> available;

  /// Bulunulan kattaki etiketi henüz eşleştirilmediği için sunulmayanlar.
  final List<NavigationNode> unboundHere;

  const TransitionOptions(this.available, this.unboundHere);
}

/// Veride kat geçiş grubu tanımlı mı? Tanımlı değilse (eski veri) kat
/// değişimi akışı kullanılmaz; rota tek grafik üzerinde hesaplanır.
bool hasTransitions(Iterable<NavigationNode> nodes) =>
    nodes.any((n) => n.transitionGroup != null && n.floor != null);

/// [start]'tan [destination]'a gitmek için kat değiştirmek gerekiyor mu?
bool needsFloorChange(
  NavigationNode start,
  NavigationNode destination,
  Iterable<NavigationNode> nodes,
) =>
    start.floor != null &&
    destination.floor != null &&
    start.floor != destination.floor &&
    hasTransitions(nodes);

/// [start]'ın katından [toFloor]'a geçiş seçenekleri. Bir grup, her iki
/// katta da noktası olan ve [start]'tan bu kattaki noktasına yürünebilen
/// asansör/merdivendir. Bu kattaki etiketi bağlanmamış geçişler
/// sunulmaz: kat değiştirme talimatı ancak o etiket okununca verilir.
TransitionOptions findTransitionOptions({
  required NavigationNode start,
  required int toFloor,
  required Iterable<NavigationNode> nodes,
  required RoutePlanner planner,
}) {
  final available = <TransitionOption>[];
  final unbound = <NavigationNode>[];
  final all = nodes.toList();
  for (final here in all) {
    final group = here.transitionGroup;
    final kind = here.kind;
    if (group == null || kind == null || !kind.isTransition) continue;
    if (here.floor != start.floor) continue;
    final there = all
        .where((n) => n.transitionGroup == group && n.floor == toFloor)
        .firstOrNull;
    if (there == null) continue;
    if (here.nfcId == null) {
      unbound.add(here);
      continue;
    }
    final route = planner.findRoute(start.id!, here.id!);
    if (route == null) continue;
    available.add(
      TransitionOption(
        group: group,
        kind: kind,
        here: here,
        there: there,
        route: route,
      ),
    );
  }
  // Eşit mesafede sıra kayıt sırasıyla sabitlenir (sesli istem değişmesin).
  available.sort((a, b) {
    final byDistance = a.route.totalDistanceMeters.compareTo(
      b.route.totalDistanceMeters,
    );
    return byDistance != 0 ? byDistance : a.here.id!.compareTo(b.here.id!);
  });
  return TransitionOptions(available, unbound);
}

/// Söylenen cümleden seçeneği bulur: "asansör(le)" veya "merdiven(den)".
/// Tek bir türe ve o türde tek bir seçeneğe karşılık gelmiyorsa `null`
/// (cümle yeni bir hedef olarak ele alınır).
TransitionOption? matchTransitionChoice(
  String spoken,
  List<TransitionOption> options,
) {
  final words = normalizePlaceName(spoken).split(' ');
  final kinds = {
    if (words.any((w) => w.startsWith('asansör'))) NodeKind.elevator,
    if (words.any((w) => w.startsWith('merdiven'))) NodeKind.stairs,
  };
  if (kinds.length != 1) return null;
  final matching = options.where((o) => o.kind == kinds.single).toList();
  return matching.length == 1 ? matching.single : null;
}

/// "zemin kat", "1. kat".
String floorName(int floor) => floor == 0 ? 'zemin kat' : '$floor. kat';

String _cap(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

/// Asansör/merdiven ile kat değiştirme hareketi (yukarı/aşağı).
TurnDirection floorChangeDirection(TransitionOption option) {
  final up = option.there.floor! > option.here.floor!;
  return switch ((option.kind, up)) {
    (NodeKind.elevator, true) => TurnDirection.upElevator,
    (NodeKind.elevator, false) => TurnDirection.downElevator,
    (_, true) => TurnDirection.upStairs,
    (_, false) => TurnDirection.downStairs,
  };
}

/// Seçim istemi: hedefin katı, her seçenek ve yaklaşık yürüyüş mesafesi.
List<String> buildTransitionPrompt(
  NavigationNode destination,
  List<TransitionOption> options,
) {
  final kinds = options.map((o) => '"${o.label.toLowerCase()}"').toSet();
  return [
    '${destination.name} ${floorName(destination.floor!)}ta. '
        'Kat değiştirmek için ${options.length} seçenek var.',
    for (final o in options)
      o.route.isEmpty
          ? '${o.label}: ${o.here.name}, bulunduğunuz yer.'
          : '${o.label}: ${o.here.name}, yaklaşık '
                '${formatMeters(o.route.totalDistanceMeters)} metre.',
    'Seçmek için ${kinds.join(' ya da ')} deyin veya ekrandaki düğmeye '
        'dokunun.',
  ];
}

/// Seçilen geçişe yürüyüşün özeti (rota satırlarının ilki). [totalDistance]
/// okunacak hâlidir: "yaklaşık 7 metre (yaklaşık 11 adım)".
String transitionRouteSummary(
  NavigationNode destination,
  TransitionOption option,
  String totalDistance,
) =>
    '${destination.name} ${floorName(destination.floor!)}ta. '
    'Önce ${option.here.name} noktasına gidin: toplam $totalDistance.';

/// Seçilen geçişe yürüyüşün son adımına eklenen cümle.
const transitionArrivalHint =
    'Etiketi okutun; kat değiştirme talimatı verilecek.';

/// Geçiş etiketi okununca verilen talimat. [repeat] ise aynı kattaki etiket
/// yeniden okutulmuştur: kat değişmemiştir.
List<String> buildFloorChangeInstructions(
  NavigationNode destination,
  TransitionOption option, {
  required bool repeat,
}) {
  final targetFloor = floorName(option.there.floor!);
  final move = floorChangeDirection(option).ttsPhrase;
  return [
    repeat
        ? 'Hâlâ ${floorName(option.here.floor!)}tasınız; kat değişmedi.'
        : '${option.here.name} doğrulandı.',
    '$move ve ${targetFloor}a gelin.',
    option.there.nfcId == null
        ? '${_cap(targetFloor)}taki ${option.there.name} etiketi henüz '
              'eşleştirilmedi; ${targetFloor}ta eşleştirilmiş bir etiketi '
              'okutun. ${destination.name} rotası oradan devam edecek.'
        : '${_cap(targetFloor)}ta ${option.there.name} etiketini okutun. '
              '${destination.name} rotası oradan devam edecek.',
  ];
}
