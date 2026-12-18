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
  String get label => kind == NodeKind.elevator ? 'Asansör' : 'Merdiven';

  /// Noktanın adındaki taraf ("sağ"/"sol"); aynı türden iki seçenek
  /// olduğunda ("sağ merdiven", "sol merdiven") ayırt etmek için.
  String? get side {
    final words = normalizePlaceName(here.name).split(' ');
    if (words.contains('sağ')) return 'sağ';
    if (words.contains('sol')) return 'sol';
    return null;
  }

  /// [all] içinde aynı türden başka seçenek varsa taraflı ad ("Sol
  /// merdiven"), yoksa [label].
  String choiceLabel(List<TransitionOption> all) {
    final s = side;
    final twin = all.any((o) => o != this && o.kind == kind);
    if (!twin || s == null) return label;
    return '${_cap(s)} ${label.toLowerCase()}';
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
/// asansör/merdivendir. Bu kattaki etiketi bağlanmamış asansörler
/// sunulmaz: kat değiştirme talimatı ancak o etiket okununca verilir.
/// Merdivenlerde kart yoktur ([NavigationNode.isCardless]); kartsızlıkları
/// eksik sayılmaz, her zaman sunulur.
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
  final kinds = {
    if (words.any((w) => w.startsWith('asansör'))) NodeKind.elevator,
    if (words.any((w) => w.startsWith('merdiven'))) NodeKind.stairs,
  };
  if (kinds.length != 1) return null;
  final matching = options.where((o) => o.kind == kinds.single).toList();
  if (matching.length <= 1) return matching.firstOrNull;
  final sides = {
    if (words.contains('sağ')) 'sağ',
    if (words.contains('sol')) 'sol',
  };
  if (sides.isEmpty) return matching.first;
  final bySide = matching.where((o) => sides.contains(o.side)).toList();
  return bySide.length == 1 ? bySide.single : null;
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

/// "merdivenle" / "asansörle".
String _byKind(NodeKind kind) =>
    kind == NodeKind.elevator ? 'asansörle' : 'merdivenle';

/// Seçim istemi: hedefin katı ve her türün en yakını ([nearestPerKind]
/// ile süzülmüş [options]): "Merdivenle mi, asansörle mi gitmek
/// istersiniz?". Merdiven ve asansör adları okunmaz; yalnızca uzaklık.
List<String> buildTransitionPrompt(
  NavigationNode destination,
  List<TransitionOption> options,
) {
  final question = options.map((o) => '${_byKind(o.kind)} mi').join(', ');
  final words = options.map((o) => '"${o.label.toLowerCase()}"').toSet();
  return [
    '${shortPlaceName(destination.name)} ${floorName(destination.floor!)}ta. '
        '${_cap(question)} gitmek istersiniz?',
    for (final o in options)
      o.route.isEmpty
          ? '${o.label}: bulunduğunuz yerde.'
          : '${o.label}: yaklaşık '
                '${formatMeters(o.route.totalDistanceMeters)} metre uzakta.',
    'Seçmek için ${words.join(' ya da ')} deyin veya ekrandaki düğmeye '
        'dokunun.',
  ];
}

/// Seçilen geçişe yürüyüşün özeti (rota satırlarının ilki).
/// [legDistance] bu kattaki yürüyüşün okunacak hâlidir: "yaklaşık 7 metre
/// (yaklaşık 11 adım)". [tripDistance] verilirse (yolculuğun başında) iki
/// kattaki yürüyüşün toplamı da söylenir; yolculuk boyunca bir daha
/// söylenmez.
String transitionRouteSummary(
  NavigationNode destination,
  TransitionOption option,
  String legDistance, {
  String? tripDistance,
}) =>
    '${shortPlaceName(destination.name)} ${floorName(destination.floor!)}ta. '
    '${tripDistance == null ? '' : 'Toplam yol $tripDistance; arada '
              '${_byKind(option.kind)} kat değiştireceksiniz. '}'
    'Önce ${option.here.name} noktasına gidin: '
    '${tripDistance == null ? 'toplam ' : ''}$legDistance.';

/// Kartsız merdivende okunan talimat: veride [NavigationNode.stairsGuidance]
/// varsa olduğu gibi (basamak sayısı ve dönüşler veridedir), yoksa genel
/// "merdivenle yukarı çıkın ve 1. kata gelin" cümlesi.
String stairsInstruction(TransitionOption option) {
  final guidance = option.here.stairsGuidance;
  if (guidance != null && guidance.trim().isNotEmpty) return guidance.trim();
  return '${floorChangeDirection(option).ttsPhrase} ve '
      '${floorName(option.there.floor!)}a gelin.';
}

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
  // Merdiven talimatı varsa (veride) genel cümlenin yerine okunur.
  final hasGuidance =
      option.here.kind == NodeKind.stairs &&
      (option.here.stairsGuidance?.trim().isNotEmpty ?? false);
  return [
    repeat
        ? 'Hâlâ ${floorName(option.here.floor!)}tasınız; kat değişmedi.'
        : '${option.here.name} doğrulandı.',
    hasGuidance ? stairsInstruction(option) : '$move ve ${targetFloor}a gelin.',
    option.there.nfcId == null
        ? '${_cap(targetFloor)}taki ${option.there.name} etiketi henüz '
              'eşleştirilmedi; ${targetFloor}ta eşleştirilmiş bir etiketi '
              'okutun. ${shortPlaceName(destination.name)} rotası oradan devam edecek.'
        : '${_cap(targetFloor)}ta ${option.there.name} etiketini okutun. '
              '${shortPlaceName(destination.name)} rotası oradan devam edecek.',
  ];
}
