import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_blind_navigation/debug/graph_layout.dart';
import 'package:flutter_blind_navigation/debug/graph_listing.dart';
import 'package:flutter_blind_navigation/model/navigation_node.dart';
import 'package:flutter_blind_navigation/model/node_connections.dart';
import 'package:flutter_blind_navigation/modules/home/home_controller.dart';
import 'package:flutter_blind_navigation/modules/test_page/basic_test_controller.dart';
import 'package:flutter_blind_navigation/routing/floor_transition.dart';
import 'package:get/get.dart';

/// Kart durumunun haritadaki rengi: yeşil hazır, sarı bekliyor, kırmızı
/// kart yok (ara nokta / merdiven).
Color cardStateColor(CardState state) => switch (state) {
  CardState.ready => const Color(0xFF2E7D32),
  CardState.needsCard => const Color(0xFFF9A825),
  CardState.noCard => const Color(0xFFC62828),
};

/// Haritada noktanın içine yazılan tür harfi.
String kindLetter(NodeKind? kind) => switch (kind) {
  NodeKind.room => 'O',
  NodeKind.entrance => 'G',
  NodeKind.elevator => 'A',
  NodeKind.stairs => 'M',
  NodeKind.waypoint || null => '',
};

/// Geliştirici haritası: veritabanındaki grafik, kat kat. Noktalar kart
/// durumuna göre renkli; bağlantılar mesafeleriyle, ok uçları yönleriyle
/// çizilir. Noktaya dokununca ayrıntılar ve "Buradayım" / "Buraya git"
/// (kartsız rota denemesi) açılır. Konumlar bağlantı yönlerinden
/// hesaplanır ([layoutFloor]).
class GraphMapPage extends GetView<BasicTestController> {
  const GraphMapPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Düğüm haritası'),
        actions: [
          IconButton(
            tooltip: 'Haritayı yenile',
            icon: const Icon(Icons.refresh),
            onPressed: () async {
              await controller.loadGraph();
              controller.refreshStepData();
            },
          ),
        ],
      ),
      body: Obx(() {
        final nodes = controller.mapNodes.toList();
        if (nodes.isEmpty) {
          return const Center(child: Text('Veritabanında nokta yok.'));
        }
        return _MapBody(nodes: nodes);
      }),
    );
  }
}

class _MapBody extends StatefulWidget {
  final List<NavigationNode> nodes;

  const _MapBody({required this.nodes});

  @override
  State<_MapBody> createState() => _MapBodyState();
}

class _MapBodyState extends State<_MapBody> {
  final _transform = TransformationController();
  int? _floor;
  Size? _fittedFor;

  BasicTestController get _c => Get.find<BasicTestController>();

  List<int?> get _floors {
    final floors = {for (final n in widget.nodes) n.floor}.toList()
      ..sort((a, b) => (a ?? -999).compareTo(b ?? -999));
    return floors;
  }

  @override
  void initState() {
    super.initState();
    final here = widget.nodes.where((n) => n.id == _c.hereId.value);
    _floor = here.isNotEmpty ? here.first.floor : _floors.first;
  }

  @override
  void dispose() {
    _transform.dispose();
    super.dispose();
  }

  void _selectFloor(int? floor) => setState(() {
    _floor = floor;
    _fittedFor = null;
  });

  @override
  Widget build(BuildContext context) {
    final floorNodes = [
      for (final n in widget.nodes)
        if (n.floor == _floor) n,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final f in _floors)
                ChoiceChip(
                  label: Text(f == null ? 'Kat yok' : _cap(floorName(f))),
                  selected: f == _floor,
                  onSelected: (_) => _selectFloor(f),
                ),
            ],
          ),
        ),
        const _Legend(),
        Expanded(
          child: Obx(() {
            final connections = _c.mapConnections.toList();
            final layout = _MapLayout.build(floorNodes, connections);
            final painter = _GraphPainter(
              layout: layout,
              connections: connections,
              hereId: _c.hereId.value,
              targetId: _c.targetId.value,
              routeIds: _c.routeIds.toSet(),
              colors: Theme.of(context).colorScheme,
            );
            return LayoutBuilder(
              builder: (context, constraints) {
                _fitOnce(constraints.biggest, layout.size);
                return Semantics(
                  label:
                      'Geliştirici haritası: ${floorNodes.length} nokta. '
                      'Ayrıntı için noktaya dokunun.',
                  child: InteractiveViewer(
                    transformationController: _transform,
                    constrained: false,
                    minScale: 0.15,
                    maxScale: 8,
                    boundaryMargin: const EdgeInsets.all(400),
                    child: GestureDetector(
                      onTapUp: (d) {
                        final hit = layout.hitTest(d.localPosition);
                        if (hit != null) _showNode(context, hit, connections);
                      },
                      child: CustomPaint(size: layout.size, painter: painter),
                    ),
                  ),
                );
              },
            );
          }),
        ),
        const _RoutePanel(),
      ],
    );
  }

  /// İlk açılışta (ve kat değişince) çizimi ekrana sığdırır.
  void _fitOnce(Size view, Size canvas) {
    if (_fittedFor == view || canvas.isEmpty || view.isEmpty) return;
    _fittedFor = view;
    final scale = math
        .min(view.width / canvas.width, view.height / canvas.height)
        .clamp(0.15, 1.5);
    final dx = (view.width - canvas.width * scale) / 2;
    final dy = (view.height - canvas.height * scale) / 2;
    _transform.value = Matrix4.identity()
      ..translateByDouble(dx, dy, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
  }

  void _showNode(
    BuildContext context,
    NavigationNode node,
    List<NodeConnections> connections,
  ) {
    final byId = {for (final n in widget.nodes) n.id!: n};
    final outgoing = [
      for (final c in connections)
        if (c.startNodeId == node.id) describeConnection(c, byId),
    ];
    final state = cardStateOf(node);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(node.name, style: Theme.of(sheet).textTheme.titleMedium),
              Row(
                children: [
                  _Dot(cardStateColor(state)),
                  const SizedBox(width: 8),
                  Text(state.label),
                ],
              ),
              SelectableText(describeNode(node)),
              Text(
                'Bağlantılar (${outgoing.length})',
                style: Theme.of(sheet).textTheme.titleSmall,
              ),
              for (final line in outgoing) Text('• $line'),
              if (!node.isWaypoint)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.my_location),
                      label: const Text('Buradayım (kartsız)'),
                      onPressed: () async {
                        Navigator.of(sheet).pop();
                        await _c.debugLocate(node);
                        _selectFloorOf(node);
                      },
                    ),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.flag_outlined),
                      label: const Text('Buraya git'),
                      onPressed: () async {
                        Navigator.of(sheet).pop();
                        await _c.debugGoTo(node);
                      },
                    ),
                  ],
                )
              else
                const Text('Ara nokta: konum veya hedef olarak seçilemez.'),
            ],
          ),
        ),
      ),
    );
  }

  void _selectFloorOf(NavigationNode node) {
    if (mounted && node.floor != _floor) _selectFloor(node.floor);
  }
}

String _cap(String s) => '${s[0].toUpperCase()}${s.substring(1)}';

class _Dot extends StatelessWidget {
  final Color color;

  const _Dot(this.color);

  @override
  Widget build(BuildContext context) => Container(
    width: 14,
    height: 14,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.black54),
    ),
  );
}

class _Legend extends StatelessWidget {
  const _Legend();

  @override
  Widget build(BuildContext context) {
    final small = Theme.of(context).textTheme.bodySmall;
    Widget item(Widget mark, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 4),
        Text(text, style: small),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        children: [
          for (final s in CardState.values)
            item(_Dot(cardStateColor(s)), s.label),
          item(
            const Icon(Icons.trip_origin, size: 14, color: Colors.blue),
            'Konum',
          ),
          item(const Icon(Icons.flag, size: 14, color: Colors.purple), 'Hedef'),
          item(Container(width: 16, height: 4, color: Colors.blue), 'Rota'),
          Text(
            'O oda · G giriş · A asansör · M merdiven · kısa ok: bakış yönü',
            style: small,
          ),
        ],
      ),
    );
  }
}

/// Haritanın altındaki rota paneli: ana ekranın son rota satırları ve
/// akışı ilerletmek için komutlar (kat seçimi dahil).
class _RoutePanel extends GetView<BasicTestController> {
  const _RoutePanel();

  @override
  Widget build(BuildContext context) {
    if (!Get.isRegistered<HomeController>()) return const SizedBox.shrink();
    final home = Get.find<HomeController>();
    final small = Theme.of(context).textTheme.bodySmall;
    return Material(
      elevation: 4,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 220),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(8),
          child: Obx(() {
            final here = home.currentNode.value;
            final target = home.destination.value;
            final options = home.transitionOptions.toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Text(
                  'Konum: ${here?.name ?? '-'} '
                  '(${home.locationStatus.value.name}) · '
                  'Hedef: ${target?.name ?? '-'} · '
                  'Durum: ${home.routeStatus.value.name}',
                  style: small?.copyWith(fontWeight: FontWeight.w600),
                ),
                for (final line in home.routeLines) Text(line, style: small),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final o in options)
                      FilledButton.tonal(
                        onPressed: () async {
                          await home.chooseTransition(o);
                          controller.refreshStepData();
                        },
                        child: Text(
                          '${o.choiceLabel(options)}: ${o.here.name}',
                        ),
                      ),
                    for (final (label, text) in const [
                      ('Tamam', 'tamam'),
                      ('Önceki', 'önceki'),
                      ('Tekrar et', 'tekrar et'),
                    ])
                      OutlinedButton(
                        onPressed: () => controller.sendCommand(text),
                        child: Text(label),
                      ),
                  ],
                ),
              ],
            );
          }),
        ),
      ),
    );
  }
}

/// Bir katın çizim ölçüleri: nokta konumları (piksel) ve tuval boyutu.
class _MapLayout {
  static const pixelsPerMeter = 26.0;
  static const margin = 90.0;

  final List<NavigationNode> nodes;
  final Map<int, Offset> positions;
  final Size size;

  _MapLayout(this.nodes, this.positions, this.size);

  factory _MapLayout.build(
    List<NavigationNode> nodes,
    List<NodeConnections> connections,
  ) {
    if (nodes.isEmpty) return _MapLayout(nodes, const {}, Size.zero);
    final meters = layoutFloor(nodes, connections);
    final xs = meters.values.map((p) => p.x);
    final ys = meters.values.map((p) => p.y);
    final minX = xs.reduce(math.min), maxX = xs.reduce(math.max);
    final minY = ys.reduce(math.min), maxY = ys.reduce(math.max);
    return _MapLayout(
      nodes,
      {
        for (final MapEntry(:key, :value) in meters.entries)
          key: Offset(
            margin + (value.x - minX) * pixelsPerMeter,
            margin + (value.y - minY) * pixelsPerMeter,
          ),
      },
      Size(
        (maxX - minX) * pixelsPerMeter + 2 * margin,
        (maxY - minY) * pixelsPerMeter + 2 * margin,
      ),
    );
  }

  /// Dokunulan noktaya en yakın nokta (24 piksel içinde).
  NavigationNode? hitTest(Offset at) {
    NavigationNode? best;
    var bestDistance = 24.0;
    for (final n in nodes) {
      final p = positions[n.id];
      if (p == null) continue;
      final d = (p - at).distance;
      if (d < bestDistance) {
        bestDistance = d;
        best = n;
      }
    }
    return best;
  }
}

class _GraphPainter extends CustomPainter {
  final _MapLayout layout;
  final List<NodeConnections> connections;
  final int? hereId;
  final int? targetId;
  final Set<int> routeIds;
  final ColorScheme colors;

  _GraphPainter({
    required this.layout,
    required this.connections,
    required this.hereId,
    required this.targetId,
    required this.routeIds,
    required this.colors,
  });

  static double radiusOf(NavigationNode n) => n.isWaypoint ? 6 : 10;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = colors.surface);
    final pos = layout.positions;
    final byId = {for (final n in layout.nodes) n.id!: n};

    // Bağlantılar: iki yönlü çift tek çizgi, her yön için ok ucu.
    final pairs = <(int, int), List<NodeConnections>>{};
    for (final c in connections) {
      if (!pos.containsKey(c.startNodeId) ||
          !pos.containsKey(c.destinationNodeId)) {
        continue;
      }
      final a = math.min(c.startNodeId, c.destinationNodeId);
      final b = math.max(c.startNodeId, c.destinationNodeId);
      pairs.putIfAbsent((a, b), () => []).add(c);
    }
    for (final MapEntry(key: (a, b), value: list) in pairs.entries) {
      final pa = pos[a]!, pb = pos[b]!;
      final onRoute = routeIds.contains(a) && routeIds.contains(b);
      final oneWay = list.length == 1;
      final line = Paint()
        ..color = onRoute
            ? Colors.blue
            : oneWay
            ? Colors.deepOrange
            : colors.onSurface.withValues(alpha: 0.45)
        ..strokeWidth = onRoute ? 5 : 2
        ..style = PaintingStyle.stroke;
      canvas.drawLine(pa, pb, line);
      for (final c in list) {
        final from = pos[c.startNodeId]!, to = pos[c.destinationNodeId]!;
        _arrowHead(
          canvas,
          from,
          to,
          radiusOf(byId[c.destinationNodeId]!),
          line,
        );
      }
      final first = list.first;
      final label = [
        '${_meters(first.distance)} m',
        if (oneWay) 'tek yön',
      ].join(' · ');
      _text(
        canvas,
        label,
        Offset.lerp(pa, pb, 0.5)!,
        size: 10,
        color: onRoute ? Colors.blue.shade900 : colors.onSurface,
        background: colors.surface.withValues(alpha: 0.85),
      );
    }

    // Noktalar.
    for (final n in layout.nodes) {
      final p = pos[n.id];
      if (p == null) continue;
      final r = radiusOf(n);
      if (n.id == hereId) {
        canvas.drawCircle(
          p,
          r + 7,
          Paint()
            ..color = Colors.blue
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
      }
      if (n.id == targetId) {
        for (final extra in [6.0, 10.0]) {
          canvas.drawCircle(
            p,
            r + extra,
            Paint()
              ..color = Colors.purple
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          );
        }
      }
      final facing = n.facingHeading;
      if (facing != null) {
        final rad = facing * math.pi / 180;
        final tip = p + Offset(math.sin(rad), -math.cos(rad)) * (r + 16);
        final paint = Paint()
          ..color = colors.onSurface
          ..strokeWidth = 2;
        canvas.drawLine(p, tip, paint);
        _arrowHead(canvas, p, tip, 0, paint, size: 6);
      }
      canvas.drawCircle(p, r, Paint()..color = cardStateColor(cardStateOf(n)));
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..color = Colors.black87
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2,
      );
      final letter = kindLetter(n.kind);
      if (letter.isNotEmpty) {
        _text(canvas, letter, p, size: 11, color: Colors.white, bold: true);
      }
      final lines = [
        if (!n.isWaypoint && n.key != null) n.key!,
        _short(n.name),
        if (n.transitionGroup != null) '⇅ ${n.transitionGroup}',
      ];
      _text(
        canvas,
        lines.join('\n'),
        p + Offset(0, r + 14),
        size: n.isWaypoint ? 9 : 10,
        color: colors.onSurface,
        bold: !n.isWaypoint,
        background: colors.surface.withValues(alpha: 0.8),
      );
    }
  }

  static String _short(String name) =>
      name.length <= 30 ? name : '${name.substring(0, 28)}…';

  static String _meters(double m) => m == m.roundToDouble()
      ? m.toStringAsFixed(0)
      : m.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '').replaceAll('.', ',');

  /// [from] → [to] doğrultusunda, [to]'nun [inset] piksel önünde ok ucu.
  static void _arrowHead(
    Canvas canvas,
    Offset from,
    Offset to,
    double inset,
    Paint paint, {
    double size = 8,
  }) {
    final d = to - from;
    final len = d.distance;
    if (len == 0) return;
    final u = d / len;
    final tip = to - u * inset;
    final n = Offset(-u.dy, u.dx);
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(
        (tip - u * size + n * size * 0.6).dx,
        (tip - u * size + n * size * 0.6).dy,
      )
      ..lineTo(
        (tip - u * size - n * size * 0.6).dx,
        (tip - u * size - n * size * 0.6).dy,
      )
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = paint.color
        ..style = PaintingStyle.fill,
    );
  }

  static void _text(
    Canvas canvas,
    String text,
    Offset center, {
    required double size,
    required Color color,
    bool bold = false,
    Color? background,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          color: color,
          fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
          height: 1.15,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 160);
    final topLeft = center - Offset(painter.width / 2, painter.height / 2);
    if (background != null) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          (topLeft & painter.size).inflate(2),
          const Radius.circular(3),
        ),
        Paint()..color = background,
      );
    }
    painter.paint(canvas, topLeft);
  }

  @override
  bool shouldRepaint(_GraphPainter old) =>
      old.layout != layout ||
      old.hereId != hereId ||
      old.targetId != targetId ||
      old.routeIds.length != routeIds.length ||
      !old.routeIds.containsAll(routeIds) ||
      old.colors != colors;
}
