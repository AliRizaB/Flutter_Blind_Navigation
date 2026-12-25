import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:flutter_blind_navigation/routing/route_planner.dart';

// Tamamen sentetik noktalar; adlar ve talimatlar gerçek değildir.
NavigationNode _stairs(int id, int floor, {String? guidance}) => NavigationNode(
  id: id,
  name: 'Sentetik merdiven $floor',
  floor: floor,
  kind: NodeKind.stairs,
  transitionGroup: 'S_MERDIVEN',
  stairsGuidance: guidance,
);

TransitionOption _option(NavigationNode here, NavigationNode there) =>
    TransitionOption(
      group: 'S_MERDIVEN',
      kind: NodeKind.stairs,
      here: here,
      there: there,
      route: RouteResult(connections: const []),
    );

void main() {
  final destination = NavigationNode(
    id: 9,
    name: 'P204 Dr. Sentetik Kişi odası',
    floor: 1,
    kind: NodeKind.room,
    nfcId: '04:00:00:00:00:FF:01',
  );

  group('merdiven talimatı', () {
    test('veride talimat varsa olduğu gibi okunur (çıkış ve iniş)', () {
      final up = _option(
        _stairs(1, 0, guidance: ' Önünüzde 10 basamak var. Çıkın. '),
        _stairs(2, 1),
      );
      expect(stairsInstruction(up), 'Önünüzde 10 basamak var. Çıkın.');
      final down = _option(
        _stairs(2, 1, guidance: 'Önünüzde 10 basamak var. İnin.'),
        _stairs(1, 0),
      );
      expect(stairsInstruction(down), 'Önünüzde 10 basamak var. İnin.');
    });

    test('talimatı olmayan eski veride genel cümle okunur', () {
      expect(
        stairsInstruction(_option(_stairs(1, 0), _stairs(2, 1))),
        'Merdivenden yukarı çıkın ve 1. kata gelin.',
      );
      expect(
        stairsInstruction(
          _option(_stairs(2, 1, guidance: '  '), _stairs(1, 0)),
        ),
        'Merdivenden aşağı inin ve zemin kata gelin.',
      );
    });

    test('kat değiştirme adımları: merdiven tek adım, asansör iki adım', () {
      expect(
        transitionSteps(
          _option(
            _stairs(1, 0, guidance: 'Önünüzde 10 basamak var.'),
            _stairs(2, 1),
          ),
        ),
        ['Önünüzde 10 basamak var.'],
      );
      expect(transitionSteps(_option(_stairs(1, 0), _stairs(2, 1))), [
        'Merdivenden yukarı çıkın ve 1. kata gelin.',
      ]);
      final lift = TransitionOption(
        group: 'L',
        kind: NodeKind.elevator,
        here: _stairs(3, 0),
        there: _stairs(4, 1),
        route: _option(_stairs(1, 0), _stairs(2, 1)).route,
      );
      expect(transitionSteps(lift), [
        'Asansörü çağırın, binin ve 1. kat düğmesine basın.',
        'Asansör 1. katta durup kapı açılınca inin.',
      ]);
    });
  });

  group('v9: en yakın asansör ve merdiven', () {
    NavigationNode node(int id, NodeKind kind, String name) =>
        NavigationNode(id: id, name: name, floor: 0, kind: kind);
    TransitionOption opt(NavigationNode here, NodeKind kind, double meters) =>
        TransitionOption(
          group: 'G${here.id}',
          kind: kind,
          here: here,
          there: _stairs(90 + here.id!, 1),
          route: RouteResult(
            connections: [
              NodeConnections(
                startNodeId: 0,
                destinationNodeId: here.id!,
                distance: meters,
                direction: TurnDirection.forward,
              ),
            ],
          ),
        );

    final sagMerdiven = opt(
      node(1, NodeKind.stairs, 'Sağ merdiven'),
      NodeKind.stairs,
      7,
    );
    final asansor = opt(
      node(2, NodeKind.elevator, 'Asansör'),
      NodeKind.elevator,
      12,
    );
    final solMerdiven = opt(
      node(3, NodeKind.stairs, 'Sol merdiven'),
      NodeKind.stairs,
      49.4,
    );

    test('her türün yalnızca en yakını kalır, sıra korunur', () {
      expect(nearestPerKind([sagMerdiven, asansor, solMerdiven]), [
        sagMerdiven,
        asansor,
      ]);
      expect(nearestPerKind([sagMerdiven, solMerdiven]), [sagMerdiven]);
    });

    test('istem ad okumaz: "merdiven" ya da "asansör" sorulur', () {
      expect(buildTransitionPrompt(destination, [sagMerdiven, asansor]), [
        'P204 (Sentetik Kişi) 1. katta. Merdivenle mi, asansörle mi gitmek '
            'istersiniz?',
        'Merdiven: 7 metre uzakta.',
        'Asansör: 12 metre uzakta.',
        'Seçmek için "merdiven" ya da "asansör" deyin.',
      ]);
    });

    test('"sağ merdiven" de, yalnızca "merdiven" de tek merdiveni seçer', () {
      final options = [sagMerdiven, asansor];
      expect(matchTransitionChoice('merdiven', options), sagMerdiven);
      expect(matchTransitionChoice('sağ merdivenden', options), sagMerdiven);
      expect(matchTransitionChoice('asansörle', options), asansor);
    });

    test('yolculuğun başında iki katın toplamı söylenir', () {
      expect(
        transitionRouteSummary(
          destination,
          sagMerdiven,
          '7 metre',
          tripDistance: '37,7 metre',
        ),
        'P204 (Sentetik Kişi) 1. katta. Toplam yol 37,7 metre; '
        'arada merdivenle kat değiştireceksiniz. Önce Sağ merdiven noktasına '
        'gidin: 7 metre.',
      );
      // Diğer kattaki yol bilinmiyorsa eski özet.
      expect(
        transitionRouteSummary(destination, sagMerdiven, '7 metre'),
        'P204 (Sentetik Kişi) 1. katta. Önce Sağ merdiven noktasına gidin: '
        'toplam 7 metre.',
      );
    });

    test('toplam yürüyüş: bu kat + diğer kat', () {
      final withOnward = TransitionOption(
        group: 'G',
        kind: NodeKind.stairs,
        here: sagMerdiven.here,
        there: sagMerdiven.there,
        route: sagMerdiven.route,
        onward: RouteResult(
          connections: [
            NodeConnections(
              startNodeId: 91,
              destinationNodeId: 9,
              distance: 30.7,
              direction: TurnDirection.forward,
            ),
          ],
        ),
      );
      expect(withOnward.tripMeters, closeTo(37.7, 1e-9));
      expect(sagMerdiven.tripMeters, isNull);
    });
  });
}
