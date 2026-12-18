import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_blind_navigation/model/navigation_node.dart';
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

    test('kat değiştirme talimatı merdiven talimatını kullanır; hedef kısa '
        'adla okunur', () {
      final withGuidance = buildFloorChangeInstructions(
        destination,
        _option(
          _stairs(1, 0, guidance: 'Önünüzde 10 basamak var.'),
          _stairs(2, 1),
        ),
        repeat: false,
      );
      expect(withGuidance[1], 'Önünüzde 10 basamak var.');
      expect(withGuidance.last, contains('P204 (Sentetik Kişi) rotası'));

      final without = buildFloorChangeInstructions(
        destination,
        _option(_stairs(1, 0), _stairs(2, 1)),
        repeat: false,
      );
      expect(without[1], 'Merdivenden yukarı çıkın ve 1. kata gelin.');
    });
  });
}
