import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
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

  /// Hedef kattaki [there]'den hedefe yürüyüş; hedef verilmediyse veya
  /// o katta yol yoksa `null`. Yolculuğun başında toplam mesafe için.
  final RouteResult? onward;

  const TransitionOption({
    required this.group,
    required this.kind,
    required this.here,
    required this.there,
    required this.route,
    this.onward,
  });

  /// İki kattaki yürüyüşün toplamı (kat değişimi hariç); [onward]
  /// bilinmiyorsa `null`.
  double? get tripMeters => onward == null
      ? null
      : route.totalDistanceMeters + onward!.totalDistanceMeters;

  /// Seçim düğmesinde ve sesli komutta kullanılan ad.
  String get label => l10n.transitionLabel(kind);

  /// Noktanın adındaki taraf ("batı"/"doğu" ya da eski adlarda
  /// "sağ"/"sol"); aynı türden iki seçenek olduğunda ("batı merdiven",
  /// "doğu merdiven") ayırt etmek için.
  String? get side {
    final words = normalizePlaceName(here.name).split(' ');
    for (final s in _sides) {
      if (words.contains(s)) return s;
    }
    return null;
  }

  /// [all] içinde aynı türden başka seçenek varsa taraflı ad ("Sol
  /// merdiven"), yoksa [label].
  String choiceLabel(List<TransitionOption> all) {
    final s = side;
    final twin = all.any((o) => o != this && o.kind == kind);
    if (!twin || s == null) return label;
    return l10n.sideLabel(s, label);
  }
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
/// asansör/merdivendir. Merdivenlerde ve asansörlerde kart yoktur
/// ([NavigationNode.isCardless]); kartsızlıkları eksik sayılmaz, her zaman
/// sunulur.
///
/// [destination] verilirse her seçeneğin diğer kattaki yürüyüşü de
/// hesaplanır ([TransitionOption.onward]).
TransitionOptions findTransitionOptions({
  required NavigationNode start,
  required int toFloor,
  required Iterable<NavigationNode> nodes,
  required RoutePlanner planner,
  NavigationNode? destination,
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
    if (here.nfcId == null && !here.isCardless) {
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
        onward: destination == null || destination.floor != toFloor
            ? null
            : planner.findRoute(there.id!, destination.id!),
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

/// Her türden (asansör, merdiven) yalnızca en yakını; sıra korunur. Kullanıcı
/// "merdiven" ya da "asansör" der, hangi merdiven olduğunu söylemez.
List<TransitionOption> nearestPerKind(List<TransitionOption> sorted) {
  final seen = <NodeKind>{};
  return [
    for (final o in sorted)
      if (seen.add(o.kind)) o,
  ];
}

/// Söylenen cümleden seçeneği bulur: "asansör(le)" veya "merdiven(den)".
/// Aynı türden birden çok seçenek varsa (sağ ve sol merdiven) cümledeki
/// "sağ"/"sol" ile seçilir; taraf söylenmezse en yakını (seçenekler kısa
/// yürüyüş önce sıralıdır). Tek bir türe karşılık gelmiyorsa ya da söylenen
/// taraf bir seçeneğe uymuyorsa `null` (cümle yeni bir hedef olarak ele
/// alınır).
TransitionOption? matchTransitionChoice(
  String spoken,
  List<TransitionOption> options,
) {
  final words = normalizePlaceName(spoken).split(' ');
  // Türkçe ve İngilizce sözcükler her dilde tanınır.
  final kinds = {
    if (words.any(
      (w) => w.startsWith('asansör') || w.startsWith('elevator') || w == 'lift',
    ))
      NodeKind.elevator,
    if (words.any((w) => w.startsWith('merdiven') || w.startsWith('stair')))
      NodeKind.stairs,
  };
  if (kinds.length != 1) return null;
  final matching = options.where((o) => o.kind == kinds.single).toList();
  if (matching.length <= 1) return matching.firstOrNull;
  // "batıdaki", "doğudan" gibi ekli söylenişler de tanınır.
  final sides = {
    for (final MapEntry(key: side, value: english) in _sideWords.entries)
      if (words.any((w) => w == english || _sideStem(w, side))) side,
  };
  if (sides.isEmpty) return matching.first;
  final bySide = matching.where((o) => sides.contains(o.side)).toList();
  return bySide.length == 1 ? bySide.single : null;
}

/// Taraf sözcükleri ve İngilizce karşılıkları; her dilde tanınır.
const _sideWords = {
  'batı': 'west',
  'doğu': 'east',
  'sağ': 'right',
  'sol': 'left',
};
final _sides = _sideWords.keys.toList();

/// [word] tarafın kendisi ya da ekli hâli mi ("batıdaki", "doğudan",
/// "sağdaki"). "sol" yalnızca birebir: "solunuzdaki" gibi yön sözcükleri
/// karışmasın diye ek kabul edilmez.
bool _sideStem(String word, String side) =>
    word == side ||
    (side != 'sol' && word.startsWith(side) && word.length <= side.length + 4);

/// "zemin kat", "1. kat" ("ground floor", "floor 1").
String floorName(int floor) => l10n.floorName(floor);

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

/// Seçim istemi: hedefin katı ve her türün en yakını ([nearestPerKind]
/// ile süzülmüş [options]): "Merdivenle mi, asansörle mi gitmek
/// istersiniz?". Merdiven ve asansör adları okunmaz; yalnızca uzaklık.
List<String> buildTransitionPrompt(
  NavigationNode destination,
  List<TransitionOption> options,
) => l10n.transitionPrompt(destination, options);

/// Seçilen geçişe yürüyüşün özeti (rota satırlarının ilki).
/// [legDistance] bu kattaki yürüyüşün okunacak hâlidir: "7 metre (yaklaşık
/// 11 adım)". [tripDistance] verilirse (yolculuğun başında) iki kattaki
/// yürüyüşün toplamı da söylenir; yolculuk boyunca bir daha söylenmez.
String transitionRouteSummary(
  NavigationNode destination,
  TransitionOption option,
  String legDistance, {
  String? tripDistance,
}) => l10n.transitionRouteSummary(
  destination,
  option,
  legDistance,
  tripDistance: tripDistance,
);

/// Yolculuğun başında okunan tanıtım: hedef, iki kattaki toplam yol ve
/// kat değiştirme şekli. İlk noktaya (merdiven/asansör) mesafe söylenmez;
/// onu 1. adım söyler.
String transitionTripIntro(
  NavigationNode destination,
  TransitionOption option,
  String tripDistance,
) => l10n.transitionTripIntro(destination, option, tripDistance);

/// Kartsız merdivende okunan talimat: veride [NavigationNode.stairsGuidance]
/// varsa olduğu gibi (basamak sayısı ve dönüşler veridedir), yoksa genel
/// "merdivenle yukarı çıkın ve 1. kata gelin" cümlesi.
String stairsInstruction(TransitionOption option) {
  final guidance = option.here.stairsGuidance;
  if (guidance != null && guidance.trim().isNotEmpty) return guidance.trim();
  return l10n.stairsFallback(option);
}

/// Asansöre/merdivene varınca okunan kat değiştirme adımları; her biri
/// ayrı bir adımdır ve "Sonraki adım" bekler. Merdiven: tek adım
/// ([stairsInstruction]). Asansör: binip kat düğmesine basma, sonra kapı
/// açılınca inme. Kart istenmez; hedef kattaki kart okunursa konumu
/// doğrular.
List<String> transitionSteps(TransitionOption option) =>
    option.kind == NodeKind.elevator
    ? l10n.elevatorSteps(option)
    : [stairsInstruction(option)];
