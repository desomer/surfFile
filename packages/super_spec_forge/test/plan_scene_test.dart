import 'dart:ui' show Offset, Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/architecture_plan_graph.dart';
import 'package:super_spec_forge/services/plan_card_metrics.dart';
import 'package:super_spec_forge/services/plan_channel_router.dart';
import 'package:super_spec_forge/services/plan_edge_geometry.dart';
import 'package:super_spec_forge/services/plan_scene.dart';

PlanNode _node(
  String id,
  int depth, [
  List<PlanNode> children = const <PlanNode>[],
]) => PlanNode(
  id: id,
  kind: PlanNodeKind.boundedContext,
  title: id,
  depth: depth,
  children: children,
);

PlanEdge _edge(String src, String dst) => PlanEdge(
  id: '$src-$dst',
  sourceNodeId: src,
  targetNodeId: dst,
  kind: PlanEdgeKind.dependency,
  label: '',
);

void main() {
  test('un lien contourne les boîtes même quand elles sont très rapprochées', () {
    for (final gap in [12.0, 18.0, 30.0]) {
      // Grille 3 x 3 ; du centre-haut vers la case opposée
      final boxes = <String, Rect>{
        for (var r = 0; r < 3; r++)
          for (var c = 0; c < 3; c++)
            '$r$c': Rect.fromLTWH(c * (300 + gap), r * (160 + gap), 300, 160),
      };
      final src = boxes['00']!;
      final dst = boxes['22']!;
      final route = PlanChannelRouter.routeAll(
        inputs: [
          PlanChannelRouteInput(
            key: 'l',
            srcNodeId: '00',
            dstNodeId: '22',
            srcRect: src,
            dstRect: dst,
            srcSide: PlanPortSide.bottom,
            dstSide: PlanPortSide.top,
            start: src.bottomCenter,
            end: dst.topCenter,
          ),
        ],
        obstacleRectsById: boxes,
      ).single.waypoints;
      for (var i = 0; i < route.length - 1; i++) {
        for (final e in boxes.entries) {
          expect(
            PlanEdgeGeometry.segmentHitsRect(
              route[i],
              route[i + 1],
              e.value.deflate(1),
            ),
            isFalse,
            reason: 'écart $gap : le lien traverse ${e.key} ($route)',
          );
        }
      }
    }
  });

  group('scène à conteneurs dépliés', () {
    final root = _node('root', 0, [
      _node('a', 1, [for (var i = 0; i < 4; i++) _node('a$i', 2)]),
      _node('b', 1, [for (var i = 0; i < 4; i++) _node('b$i', 2)]),
    ]);
    final graph = ArchitecturePlanGraph(
      root: root,
      edges: [for (var i = 0; i < 4; i++) _edge('a$i', 'b${3 - i}')],
    );
    final profile = PlanCardProfile.from(
      zoomDepth: PlanZoomDepth.l2BoundedContexts,
      focusDepth: 0,
    );
    PlanScene scene(PlanLayoutPlan plan) => PlanSceneBuilder.compute(
      root: root,
      maxDisplayDepth: 2,
      profile: profile,
      edges: graph.edges,
      layoutPlan: plan,
    );

    test('la mesure porte sur les liens entre boîtes imbriquées', () {
      final plan = PlanLayoutPlan(edgeCurveStyle: PlanEdgeCurveStyle.orthogonal);
      final s = scene(plan);
      final nested = s.measure(graph: graph, focusId: 'root', plan: plan);
      final lifted = s.measure(
        graph: graph,
        focusId: 'root',
        plan: plan,
        rollup: PlanEdgeRollupLevel.topContainer,
      );
      // Quatre liens distincts, contre un seul entre les deux conteneurs
      expect(nested.totalLength, greaterThan(lifted.totalLength * 2));
      expect(nested.boxOverlaps, 0);
    });

    test('déplacer un conteneur ne réordonne pas son contenu', () {
      final plan = PlanLayoutPlan(algorithm: PlanLayoutAlgorithm.forceOrganic);
      final before = scene(plan).nodeRects;
      final after = scene(
        plan.copyWith(manualOffsets: const {'b': PlanLayoutOffset(900, 700)}),
      ).nodeRects;
      for (var i = 0; i < 4; i++) {
        final Offset was = before['b$i']!.topLeft - before['b']!.topLeft;
        expect(after['b$i']!.topLeft - after['b']!.topLeft, was);
      }
    });
  });

  group('ancrage des liens', () {
    const left = Rect.fromLTWH(0, 0, 320, 170);
    const right = Rect.fromLTWH(900, 10, 320, 170);

    test('deux boîtes alignées se relient en direct, sauf obstacle', () {
      final direct = PlanEdgeGeometry.selectSides(left, right);
      expect(direct.srcSide, PlanPortSide.right);
      expect(direct.dstSide, PlanPortSide.left);

      final over = PlanEdgeGeometry.selectSides(
        left,
        right,
        obstacles: const [Rect.fromLTWH(450, 0, 320, 170)],
      );
      expect(over.srcSide, PlanPortSide.top);
      expect(over.spansOtherCards, isTrue);
    });

    test('un bord encombré déleste ses liens les plus décalés', () {
      const hub = Rect.fromLTWH(1000, 600, 320, 170);
      final ends = <PlanEdgeEnds>[
        for (var i = 0; i < 8; i++)
          () {
            final target = Rect.fromLTWH(i * 290.0, 0, 200, 60);
            return (
              srcId: 't$i',
              dstId: 'hub',
              srcRect: target,
              dstRect: hub,
              sides: (
                srcSide: PlanPortSide.bottom,
                dstSide: PlanPortSide.top,
                spansOtherCards: false,
              ),
              waypoints: const <Offset>[],
            );
          }(),
      ];
      final relieved = PlanEdgeGeometry.relieveCrowdedSides(ends);
      int on(PlanPortSide side) =>
          relieved.where((e) => e.sides.dstSide == side).length;
      expect(on(PlanPortSide.top), lessThan(8));
      expect(on(PlanPortSide.left), greaterThan(0));
      expect(on(PlanPortSide.right), greaterThan(0));
      // Les plus éloignés partent en premier
      expect(relieved.first.sides.dstSide, PlanPortSide.left);
      expect(relieved.last.sides.dstSide, PlanPortSide.right);
    });
  });

  test('les croisements entre liens d’une même boîte sont comptés', () {
    PlanLayoutMetrics measure(List<List<Offset>> lines) =>
        PlanEdgeGeometry.measure(
          titles: const ['a', 'b', 'c'],
          rects: const [
            Rect.fromLTWH(0, 0, 10, 10),
            Rect.fromLTWH(200, 0, 10, 10),
            Rect.fromLTWH(200, 200, 10, 10),
          ],
          links: [PlanLayoutLink(u: 0, v: 1), PlanLayoutLink(u: 0, v: 2)],
          polylines: lines,
        );
    expect(
      measure(const [
        [Offset(10, 8), Offset(100, 100), Offset(200, 5)],
        [Offset(10, 2), Offset(60, 20), Offset(60, 190), Offset(200, 190)],
      ]).crossings,
      1,
    );
    // Tronc commun puis embranchement : pas un croisement
    expect(
      measure(const [
        [Offset(10, 5), Offset(100, 5), Offset(100, -40), Offset(200, -40)],
        [Offset(10, 5), Offset(100, 5), Offset(100, 190), Offset(200, 190)],
      ]).crossings,
      0,
    );
  });

  test('la carte d’un acteur est plus petite, sauf taille imposée', () {
    PlanNode card(PlanNodeKind kind) => PlanNode(
      id: 'x',
      kind: kind,
      title: 'Expert-comptable',
      subtitle: 'Acteur externe',
      depth: 1,
      badges: const ['Externe'],
      canonicalEntityKey: 'x',
    );
    PlanCardProfile profile([Map<String, PlanCardSizeMode> sizes = const {}]) =>
        PlanCardProfile.from(
          zoomDepth: PlanZoomDepth.l1DomainsCapabilities,
          focusDepth: 0,
          nodeCardSizes: sizes,
        );
    final actor = profile().leafSizeFor(card(PlanNodeKind.actor));
    final other = profile().leafSizeFor(card(PlanNodeKind.capability));
    expect(actor.width * actor.height, lessThan(other.width * other.height * 0.6));
    expect(profile().badgesFor(card(PlanNodeKind.actor)), isEmpty);
    expect(
      profile(const {
        'x': PlanCardSizeMode.wide,
      }).leafSizeFor(card(PlanNodeKind.actor)).width,
      PlanCardSizeMode.wide.baseWidth,
    );
  });

  test('deux liens d’une même boîte échangent leurs bords au lieu de se croiser', () {
    // Relevé sur une vue réelle : la boîte du haut visait la plus proche par le
    // bas et la plus lointaine par la gauche, d'où un croisement inutile
    final ids = ['api', 'crm', 'mongo'];
    final rects = [
      const Rect.fromLTWH(379, 64, 250, 147),
      const Rect.fromLTWH(52, 321, 257, 100),
      const Rect.fromLTWH(75, 530, 257, 100),
    ];
    final links = [PlanLayoutLink(u: 0, v: 1), PlanLayoutLink(u: 0, v: 2)];
    final plan = PlanLayoutPlan.empty;
    PlanEdgeEnds end(int v, PlanPortSide src, PlanPortSide dst) => (
      srcId: ids[0],
      dstId: ids[v],
      srcRect: rects[0],
      dstRect: rects[v],
      sides: (srcSide: src, dstSide: dst, spansOtherCards: false),
      waypoints: const <Offset>[],
    );
    final crossed = [
      end(1, PlanPortSide.bottom, PlanPortSide.top),
      end(2, PlanPortSide.left, PlanPortSide.right),
    ];
    final fixed = PlanEdgeGeometry.uncrossSharedSides(
      crossed,
      plan: plan,
      isRouted: (_) => false,
      obstaclesOf: (i) => [rects[i == 0 ? 2 : 1]],
    );
    expect(fixed, isNot(crossed));
    final metrics = PlanEdgeGeometry.measure(
      titles: ids,
      rects: rects,
      links: links,
      polylines: PlanEdgeGeometry.polylinesFor(
        ids: ids,
        rects: rects,
        links: links,
        plan: plan,
      ),
    );
    expect(metrics.crossings, 0);
    expect(metrics.boxOverlaps, 0);

    // Sans croisement, rien ne bouge
    final again = PlanEdgeGeometry.uncrossSharedSides(
      fixed,
      plan: plan,
      isRouted: (_) => false,
      obstaclesOf: (i) => [rects[i == 0 ? 2 : 1]],
    );
    expect(again, fixed);
  });

  group('liens vers un rail', () {
    // Un rail en haut, une grille de boîtes, des sources sous la grille
    final ids = <String>['rail'];
    final rects = <Rect>[const Rect.fromLTWH(0, 0, 1400, 40)];
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 5; c++) {
        ids.add('$r$c');
        rects.add(Rect.fromLTWH(c * 290, 120 + r * 160, 220, 90));
      }
    }
    final links = [
      for (var i = 1; i < ids.length; i++) PlanLayoutLink(u: i, v: 0),
    ];
    List<List<Offset>> draw(PlanEdgeCurveStyle style) =>
        PlanEdgeGeometry.polylinesFor(
          ids: ids,
          rects: rects,
          links: links,
          plan: PlanLayoutPlan(edgeCurveStyle: style),
          hubSidesById: const {'rail': PlanHubRailSide.top},
        );
    bool isSquare(List<Offset> line) => [
      for (var i = 0; i < line.length - 1; i++) line[i + 1] - line[i],
    ].every((d) => d.dx.abs() < 0.5 || d.dy.abs() < 0.5);

    test('gardent le style de courbe choisi', () {
      final square = draw(PlanEdgeCurveStyle.orthogonal);
      expect(square.every(isSquare), isTrue);
      final bent = [
        for (var i = 0; i < square.length; i++)
          if (square[i].any((p) => (p.dx - square[i].first.dx).abs() > 1)) i,
      ];
      expect(bent, isNotEmpty);
      for (final style in [
        PlanEdgeCurveStyle.cubic,
        PlanEdgeCurveStyle.quadratic,
        PlanEdgeCurveStyle.straight,
      ]) {
        final lines = draw(style);
        for (var i = 0; i < lines.length; i++) {
          expect((lines[i].first - square[i].first).distance, lessThan(1));
          expect((lines[i].last - square[i].last).distance, lessThan(1));
        }
        if (style != PlanEdgeCurveStyle.straight) {
          for (final i in bent) {
            expect(isSquare(lines[i]), isFalse, reason: '$style ${ids[i + 1]}');
          }
        }
      }
    });

    test('ne passent sur aucune boîte, quel que soit le style', () {
      for (final style in PlanEdgeCurveStyle.values) {
        final metrics = PlanEdgeGeometry.measure(
          titles: ids,
          rects: rects,
          links: links,
          polylines: draw(style),
        );
        expect(metrics.boxOverlaps, 0, reason: '$style');
      }
    });
  });
}
