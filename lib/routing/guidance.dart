import 'package:flutter_blind_navigation/l10n/l10n.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/destination_matcher.dart';
import 'package:flutter_blind_navigation/routing/route_instructions.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';

/// Yürüme yönünün [from]'dan [to]'ya değişimini dönüşe çevirir. Yönler plan
/// derecesidir (0 planın üstü, saat yönünde artar). 45°'den küçük fark düz,
/// 45–135° sağ, 135–225° geri, 225–315° sol sayılır.
TurnDirection turnBetween(int from, int to) {
  final diff = ((to - from) % 360 + 360) % 360;
  if (diff < 45 || diff > 315) return TurnDirection.forward;
  if (diff < 135) return TurnDirection.right;
  if (diff <= 225) return TurnDirection.backward;
  return TurnDirection.left;
}

/// Kullanıcıya tek seferde söylenen bir yürüyüş adımı: önce [turn], sonra
/// [meters] metre yürüyüp [target] noktasına varış.
class GuidedLeg {
  final TurnDirection turn;
  final int heading;
  final double meters;
  final NavigationNode target;

  const GuidedLeg({
    required this.turn,
    required this.heading,
    required this.meters,
    required this.target,
  });
}

/// Rota plan yönleriyle anlatılabilir mi: başlangıçta kullanıcının duruşu
/// ([NavigationNode.facingHeading]) ve her bağlantının yönü bilinmeli.
bool canGuide(RouteResult route, NavigationNode start) =>
    start.facingHeading != null &&
    start.kind != null &&
    l10n.facing(start.kind!) != null &&
    route.connections.every((c) => c.heading != null);

/// Rotayı adımlara böler. Aynı yönde devam eden bağlantılar, aradaki
/// noktada okutulabilecek bir kart yoksa tek adımda birleşir: etiketsiz ara
/// nokta, kartsız merdiven ya da kartı henüz bağlanmamış oda. Kartı bağlı
/// bir noktadan geçiş ayrı adım olarak kalır (orada kart okutulup konum
/// doğrulanabilir).
///
/// Telefon kullanıcının yönünü bilmez: ilk dönüş, başlangıç etiketindeki
/// tarif edilen duruşa ([NodeKind.facingPhrase]) göre hesaplanır.
List<GuidedLeg> buildLegs({
  required RouteResult route,
  required Map<int, NavigationNode> nodesById,
  required NavigationNode start,
}) {
  assert(canGuide(route, start));
  final legs = <GuidedLeg>[];
  var facing = start.facingHeading!;
  for (final c in route.connections) {
    final heading = c.heading!;
    final target = nodesById[c.destinationNodeId]!;
    final last = legs.lastOrNull;
    if (last != null && last.heading == heading && last.target.nfcId == null) {
      legs[legs.length - 1] = GuidedLeg(
        turn: last.turn,
        heading: heading,
        meters: last.meters + c.distance,
        target: target,
      );
    } else {
      legs.add(
        GuidedLeg(
          turn: turnBetween(facing, heading),
          heading: heading,
          meters: c.distance,
          target: target,
        ),
      );
    }
    facing = heading;
  }
  return legs;
}

/// Plan yönlü rotayı ekranda gösterilen ve aynı sırayla seslendirilen
/// satırlara çevirir. İlk satır [summary]'nin döndürdüğü özettir; son adıma
/// [arrivalHint] (ör. "Kapıdaki etiketi okutun.") eklenir.
///
/// [summary] toplam mesafeyi okunacak hâliyle alır: "20,8 metre" ya da
/// [stepLengthMeters] verildiyse "20,8 metre (yaklaşık 32 adım)"; metrenin
/// önünde "yaklaşık" söylenmez. "Adım" yalnızca ayak adımı anlamında kullanılır; talimat sayısı
/// söylenmez (iki anlam karışıyordu).
List<String> buildGuidedInstructions({
  required RouteResult route,
  required Map<int, NavigationNode> nodesById,
  required NavigationNode start,
  required String Function(String totalDistance) summary,
  required String arrivalHint,
  double? stepLengthMeters,
}) {
  final legs = buildLegs(route: route, nodesById: nodesById, start: start);
  String distance(double m) => formatDistance(m, stepLengthMeters);
  final lines = [summary(distance(route.totalDistanceMeters))];
  for (final (i, leg) in legs.indexed) {
    final meters = distance(leg.meters);
    final move = leg.turn == TurnDirection.forward
        ? l10n.moveForward(meters)
        : l10n.moveTurn(leg.turn, meters);
    final step = i == 0
        ? '${l10n.facing(start.kind!)}. ${_capitalize(move)}'
        : _capitalize(move);
    final place = shortPlaceName(leg.target.name);
    // Etiketsiz ara noktanın adı ("Sağ girişin 4,5 metre ilerisi")
    // kullanıcıya bir şey söylemez; okunmaz.
    final String tail;
    if (i == legs.length - 1) {
      tail =
          ' ${l10n.arrivalPoint(place)}.'
          '${arrivalHint.isEmpty ? '' : ' $arrivalHint'}';
    } else if (leg.target.isWaypoint) {
      tail = '';
    } else {
      tail = ' ${l10n.nextPoint(place)}.';
    }
    lines.add('${i + 1}. $step$tail');
  }
  return lines;
}

/// Hedefe varışın nasıl doğrulanacağını söyleyen cümle.
String arrivalHintFor(NavigationNode target) {
  if (target.isCardless) {
    // Merdivende kart yok: varış kartla doğrulanmaz, talimat okunur.
    final guidance = target.stairsGuidance?.trim();
    return guidance == null || guidance.isEmpty
        ? l10n.arrivalHintStairs
        : guidance;
  }
  if (target.nfcId == null) {
    return l10n.arrivalHintUnbound;
  }
  return target.kind == NodeKind.room
      ? l10n.arrivalHintRoom
      : l10n.arrivalHintPoint;
}

String _capitalize(String s) =>
    s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';
