import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/architecture_plan_graph.dart';
import 'package:super_spec_forge/services/architecture_plan_auto_layout.dart';
import 'package:super_spec_forge/services/plan_edge_geometry.dart';

/// Topologie anonymisée d'un SI réel : 17 capabilities, 82 relations, 26 paires
/// reliées, dont une boîte (15) sans aucun lien.
/// `(source, cible, nombre, nature, symétrique)`.
const _relations = <(int, int, int, PlanEdgeKind, bool)>[
  (0, 1, 4, PlanEdgeKind.realization, false),
  (0, 2, 4, PlanEdgeKind.realization, false),
  (0, 4, 2, PlanEdgeKind.dddRelation, false),
  (0, 9, 1, PlanEdgeKind.c4Flow, false),
  (0, 9, 1, PlanEdgeKind.dependency, false),
  (0, 9, 3, PlanEdgeKind.realization, false),
  (0, 10, 1, PlanEdgeKind.dddRelation, false),
  (0, 12, 1, PlanEdgeKind.dddRelation, false),
  (1, 4, 1, PlanEdgeKind.c4Flow, false),
  (1, 4, 1, PlanEdgeKind.dddRelation, false),
  (1, 4, 1, PlanEdgeKind.dependency, false),
  (1, 4, 1, PlanEdgeKind.realization, false),
  (1, 5, 2, PlanEdgeKind.c4Flow, false),
  (1, 5, 1, PlanEdgeKind.dddRelation, false),
  (1, 5, 2, PlanEdgeKind.dependency, false),
  (1, 5, 1, PlanEdgeKind.realization, false),
  (1, 6, 1, PlanEdgeKind.realization, false),
  (1, 7, 2, PlanEdgeKind.realization, false),
  (1, 8, 2, PlanEdgeKind.realization, false),
  (3, 1, 1, PlanEdgeKind.c4Flow, false),
  (3, 4, 1, PlanEdgeKind.dddRelation, false),
  (3, 5, 1, PlanEdgeKind.dddRelation, false),
  (4, 1, 1, PlanEdgeKind.dddRelation, false),
  (4, 5, 1, PlanEdgeKind.dddRelation, false),
  (5, 1, 1, PlanEdgeKind.dddRelation, false),
  (9, 0, 1, PlanEdgeKind.dddRelation, false),
  (9, 4, 1, PlanEdgeKind.dddRelation, false),
  (10, 0, 15, PlanEdgeKind.dependency, false),
  (10, 11, 1, PlanEdgeKind.dddRelation, false),
  (10, 11, 5, PlanEdgeKind.dependency, false),
  (10, 12, 1, PlanEdgeKind.c4Flow, false),
  (10, 12, 1, PlanEdgeKind.dddRelation, false),
  (10, 12, 2, PlanEdgeKind.dependency, false),
  (10, 13, 2, PlanEdgeKind.c4Flow, false),
  (10, 13, 1, PlanEdgeKind.dddRelation, false),
  (10, 13, 2, PlanEdgeKind.dependency, false),
  (10, 16, 1, PlanEdgeKind.c4Flow, false),
  (11, 10, 1, PlanEdgeKind.dddRelation, false),
  (11, 12, 1, PlanEdgeKind.dddRelation, false),
  (11, 14, 1, PlanEdgeKind.dddRelation, false),
  (12, 10, 1, PlanEdgeKind.dddRelation, false),
  (12, 13, 1, PlanEdgeKind.dddRelation, false),
  (12, 14, 1, PlanEdgeKind.dddRelation, false),
  (13, 10, 1, PlanEdgeKind.dddRelation, false),
  (14, 12, 1, PlanEdgeKind.dddRelation, false),
  (16, 0, 2, PlanEdgeKind.c4Flow, false),
  (16, 13, 1, PlanEdgeKind.c4Flow, false),
];

/// Vue « Par Application » d'un SI réel, anonymisée : 32 applications et
/// 16 acteurs, dont trois hubs (0, 9 et 12).
const _applicationRelations = <(int, int, int, PlanEdgeKind, bool)>[
  (0, 2, 1, PlanEdgeKind.c4Flow, false),
  (0, 2, 2, PlanEdgeKind.dependency, false),
  (0, 3, 1, PlanEdgeKind.c4Flow, false),
  (0, 3, 1, PlanEdgeKind.dependency, false),
  (0, 4, 1, PlanEdgeKind.c4Flow, false),
  (0, 4, 3, PlanEdgeKind.dependency, false),
  (0, 5, 1, PlanEdgeKind.c4Flow, false),
  (0, 5, 1, PlanEdgeKind.dependency, false),
  (0, 6, 1, PlanEdgeKind.c4Flow, false),
  (0, 6, 1, PlanEdgeKind.dependency, false),
  (0, 9, 2, PlanEdgeKind.dddRelation, false),
  (0, 14, 1, PlanEdgeKind.dddRelation, false),
  (0, 19, 1, PlanEdgeKind.c4Flow, false),
  (0, 19, 1, PlanEdgeKind.dependency, false),
  (0, 20, 1, PlanEdgeKind.c4Flow, false),
  (0, 20, 3, PlanEdgeKind.dependency, false),
  (1, 2, 1, PlanEdgeKind.c4Flow, false),
  (1, 4, 1, PlanEdgeKind.c4Flow, false),
  (1, 27, 1, PlanEdgeKind.c4Flow, false),
  (1, 27, 1, PlanEdgeKind.dependency, false),
  (2, 0, 1, PlanEdgeKind.c4Flow, false),
  (2, 0, 1, PlanEdgeKind.dddRelation, false),
  (2, 14, 1, PlanEdgeKind.dddRelation, false),
  (6, 0, 1, PlanEdgeKind.dddRelation, false),
  (6, 7, 1, PlanEdgeKind.c4Flow, false),
  (6, 7, 1, PlanEdgeKind.dependency, false),
  (6, 14, 1, PlanEdgeKind.dddRelation, false),
  (9, 0, 2, PlanEdgeKind.dependency, false),
  (9, 4, 5, PlanEdgeKind.dependency, false),
  (9, 5, 2, PlanEdgeKind.dependency, false),
  (9, 8, 1, PlanEdgeKind.c4Flow, false),
  (9, 8, 2, PlanEdgeKind.dependency, false),
  (9, 10, 1, PlanEdgeKind.dependency, false),
  (9, 19, 2, PlanEdgeKind.dependency, false),
  (9, 20, 4, PlanEdgeKind.dependency, false),
  (9, 21, 1, PlanEdgeKind.dependency, false),
  (9, 22, 1, PlanEdgeKind.c4Flow, false),
  (9, 22, 1, PlanEdgeKind.dependency, false),
  (9, 23, 1, PlanEdgeKind.c4Flow, false),
  (9, 23, 1, PlanEdgeKind.dependency, false),
  (9, 24, 2, PlanEdgeKind.dependency, false),
  (9, 25, 4, PlanEdgeKind.dependency, false),
  (9, 26, 2, PlanEdgeKind.dependency, false),
  (9, 29, 1, PlanEdgeKind.dependency, false),
  (9, 31, 1, PlanEdgeKind.c4Flow, false),
  (11, 12, 1, PlanEdgeKind.c4Flow, false),
  (11, 13, 1, PlanEdgeKind.dddRelation, false),
  (11, 14, 1, PlanEdgeKind.dddRelation, false),
  (12, 13, 1, PlanEdgeKind.c4Flow, false),
  (12, 13, 1, PlanEdgeKind.dependency, false),
  (12, 14, 1, PlanEdgeKind.c4Flow, false),
  (12, 14, 1, PlanEdgeKind.dependency, false),
  (12, 15, 1, PlanEdgeKind.c4Flow, false),
  (12, 15, 1, PlanEdgeKind.dependency, false),
  (12, 17, 1, PlanEdgeKind.dependency, false),
  (12, 18, 1, PlanEdgeKind.c4Flow, false),
  (12, 18, 1, PlanEdgeKind.dependency, false),
  (12, 28, 1, PlanEdgeKind.c4Flow, false),
  (12, 28, 2, PlanEdgeKind.dependency, false),
  (13, 18, 1, PlanEdgeKind.dddRelation, false),
  (14, 13, 1, PlanEdgeKind.dddRelation, false),
  (14, 18, 1, PlanEdgeKind.dddRelation, false),
  (16, 12, 1, PlanEdgeKind.c4Flow, false),
  (16, 12, 1, PlanEdgeKind.dependency, false),
  (18, 13, 1, PlanEdgeKind.dddRelation, false),
  (18, 14, 1, PlanEdgeKind.dddRelation, false),
  (18, 17, 1, PlanEdgeKind.c4Flow, false),
  (20, 34, 1, PlanEdgeKind.c4Flow, false),
  (30, 5, 1, PlanEdgeKind.c4Flow, false),
  (30, 20, 1, PlanEdgeKind.c4Flow, false),
  (30, 22, 1, PlanEdgeKind.c4Flow, false),
  (30, 31, 1, PlanEdgeKind.c4Flow, false),
  (32, 0, 1, PlanEdgeKind.c4Flow, false),
  (32, 2, 1, PlanEdgeKind.c4Flow, false),
  (33, 0, 1, PlanEdgeKind.c4Flow, false),
  (33, 1, 1, PlanEdgeKind.c4Flow, false),
  (34, 0, 1, PlanEdgeKind.c4Flow, false),
  (35, 0, 1, PlanEdgeKind.c4Flow, false),
  (36, 11, 1, PlanEdgeKind.c4Flow, false),
  (36, 12, 1, PlanEdgeKind.c4Flow, false),
  (37, 11, 1, PlanEdgeKind.c4Flow, false),
  (38, 17, 1, PlanEdgeKind.c4Flow, false),
  (39, 16, 1, PlanEdgeKind.c4Flow, false),
  (40, 6, 1, PlanEdgeKind.c4Flow, false),
  (41, 6, 1, PlanEdgeKind.c4Flow, false),
  (42, 9, 1, PlanEdgeKind.c4Flow, false),
  (44, 9, 1, PlanEdgeKind.c4Flow, false),
  (45, 9, 1, PlanEdgeKind.c4Flow, false),
  (46, 9, 1, PlanEdgeKind.c4Flow, false),
];

const _size = Size(320, 174);

List<PlanLayoutChildSpec> _boxes({Set<int> without = const {}}) => [
  for (var i = 0; i < 17; i++)
    if (!without.contains(i))
      PlanLayoutChildSpec(
        node: PlanNode(
          id: 'n$i',
          kind: PlanNodeKind.capability,
          title: 'N$i',
          depth: 1,
        ),
        size: _size,
      ),
];

List<PlanEdge> _edges() => [
  for (final (a, b, count, kind, symmetric) in _relations)
    for (var k = 0; k < count; k++)
      PlanEdge(
        id: 'e$a-$b-${kind.name}-$k',
        sourceNodeId: 'n$a',
        targetNodeId: 'n$b',
        kind: kind,
        label: '$k',
        isSymmetric: symmetric,
      ),
];

List<Rect> _rects(
  List<PlanLayoutChildSpec> boxes,
  PlanContainerLayoutResult laid,
) => [
  for (var i = 0; i < boxes.length; i++)
    laid.childOffsets[i] & (laid.childSizeOverrides[i] ?? boxes[i].size),
];

void _expectNoCollision(List<Rect> rects, String reason) {
  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      expect(rects[i].overlaps(rects[j]), isFalse, reason: '$reason : $i/$j');
    }
  }
}

void main() {
  final boxes = _boxes();
  final edges = _edges();

  PlanContainerLayoutResult lay(
    PlanLayoutPlan plan, {
    List<PlanLayoutChildSpec>? on,
    Map<String, Offset>? previous,
  }) => ArchitecturePlanAutoLayout.layoutWithPlan(
    children: on ?? boxes,
    edges: edges,
    plan: plan,
    previousCenters: previous,
  );

  test('reste lisible sur un SI réel, quel que soit l’algorithme', () {
    // Plafonds (croisements, survols) sur les courbes dessinées, avec une petite
    // marge. Les croisements entre liens d'une même boîte sont compris.
    const limits = <PlanLayoutAlgorithm, (int, int)>{
      PlanLayoutAlgorithm.elkTala: (11, 3),
      PlanLayoutAlgorithm.radial: (4, 2),
      PlanLayoutAlgorithm.forceOrganic: (5, 1),
      PlanLayoutAlgorithm.bentoPos: (3, 7),
      PlanLayoutAlgorithm.orthogonalPlanar: (7, 3),
    };
    limits.forEach((algorithm, limit) {
      final laid = lay(PlanLayoutPlan(algorithm: algorithm));
      expect(
        laid.crossingCount,
        lessThanOrEqualTo(limit.$1),
        reason: '$algorithm',
      );
      expect(
        laid.boxOverlapCount,
        lessThanOrEqualTo(limit.$2),
        reason: '$algorithm',
      );
      _expectNoCollision(_rects(boxes, laid), '$algorithm');
    });
  });

  test('une boîte sans lien ne crée plus de grand vide', () {
    for (final algorithm in PlanLayoutAlgorithm.values) {
      for (final rails in [false, true]) {
        final laid = lay(
          PlanLayoutPlan(algorithm: algorithm, autoDetectHubRail: rails),
        );
        expect(laid.contentSize.width, lessThan(4500), reason: '$algorithm');
        expect(laid.contentSize.height, lessThan(3000), reason: '$algorithm');
        _expectNoCollision(_rects(boxes, laid), '$algorithm rails=$rails');
      }
    }
  });

  test(
    'ELK respecte les espacements et réserve un passage aux liens longs',
    () {
      final normal = lay(PlanLayoutPlan());
      final airy = lay(PlanLayoutPlan(colGap: 120, rowGap: 200));
      expect(airy.contentSize.height, greaterThan(normal.contentSize.height));
      expect(airy.contentSize.width, greaterThan(normal.contentSize.width));

      expect(normal.dummyWaypointsByPair, isNotEmpty);
      for (final e in normal.dummyWaypointsByPair.entries) {
        final ends = e.key.split('->');
        expect(
          normal.dummyWaypointsByPair['${ends[1]}->${ends[0]}'],
          e.value.reversed.toList(),
        );
        for (final r in _rects(boxes, normal)) {
          expect(e.value.any(r.deflate(1).contains), isFalse, reason: e.key);
        }
      }
    },
  );

  test(
    'le benchmark ignore les décalages manuels et compte tous les liens',
    () {
      final moved = PlanLayoutPlan(
        algorithm: PlanLayoutAlgorithm.forceOrganic,
        manualOffsets: const {'n0': PlanLayoutOffset(4000, 2500)},
      );
      List<Object?> bench(PlanLayoutPlan plan) => [
        for (final b in ArchitecturePlanAutoLayout.benchmarkAlgorithms(
          children: boxes,
          edges: edges,
          basePlan: plan,
        ))
          b.toJson(),
      ];
      expect(
        bench(moved),
        bench(PlanLayoutPlan(algorithm: PlanLayoutAlgorithm.forceOrganic)),
      );

      // Chaque ligne annonce exactement ce qu'on obtient en la sélectionnant
      for (final b in ArchitecturePlanAutoLayout.benchmarkAlgorithms(
        children: boxes,
        edges: edges,
        basePlan: moved,
      )) {
        final chosen = lay(
          moved
              .withLayout(algorithm: b.algorithm)
              .copyWith(
                autoDetectHubRail: b.autoDetectHubRail,
                manualOffsets: const {},
              ),
        );
        expect(chosen.crossingCount, b.crossingCount);
        expect(chosen.boxOverlapCount, b.boxOverlapCount);
      }
    },
  );

  test('chaque disposition garde ses propres ajustements manuels', () {
    final organic = PlanLayoutPlan(
      algorithm: PlanLayoutAlgorithm.forceOrganic,
      manualOffsets: const {'n0': PlanLayoutOffset(40, 10)},
      manualEdgeHandles: const {'e': PlanLayoutOffset(5, 5)},
    );
    final radial = organic.withLayout(algorithm: PlanLayoutAlgorithm.radial);
    expect(organic.copyWith(algorithm: PlanLayoutAlgorithm.radial), radial);
    expect(radial.manualOffsets, isEmpty);
    expect(radial.manualEdgeHandles, isEmpty);
    expect(PlanLayoutPlan.fromJson(radial.toJson()), radial);
    expect(
      radial.withLayout(algorithm: PlanLayoutAlgorithm.forceOrganic),
      organic,
    );
  });

  test('retirer une boîte déplace peu les autres', () {
    for (final algorithm in [
      PlanLayoutAlgorithm.forceOrganic,
      PlanLayoutAlgorithm.elkTala,
    ]) {
      final plan = PlanLayoutPlan(algorithm: algorithm);
      final before = lay(plan).baseCentersByKey;
      final fewer = _boxes(without: {2});
      double drift(PlanContainerLayoutResult after) {
        // Écart hors translation d'ensemble
        final moves = [
          for (final e in after.baseCentersByKey.entries)
            if (e.key != 'n15') e.value - before[e.key]!,
        ];
        final mean = moves.reduce((a, b) => a + b) / moves.length.toDouble();
        return moves.fold<double>(0, (s, m) => s + (m - mean).distance) /
            moves.length;
      }

      final cold = drift(lay(plan, on: fewer));
      final warm = drift(lay(plan, on: fewer, previous: before));
      expect(warm, lessThanOrEqualTo(cold), reason: '$algorithm');
      expect(warm, lessThan(250), reason: '$algorithm');
    }
  });

  test('un déplacement à la souris réutilise la disposition de base', () {
    final plan = PlanLayoutPlan(algorithm: PlanLayoutAlgorithm.forceOrganic);
    final base = lay(plan);
    final moved = lay(
      plan.copyWith(manualOffsets: const {'n5': PlanLayoutOffset(30, 20)}),
    );
    expect(identical(moved.baseCentersByKey, base.baseCentersByKey), isTrue);
    expect(moved.childOffsets[5], base.childOffsets[5] + const Offset(30, 20));
  });

  test('Organique remplit l’espace et les rails de hubs y nuisent', () {
    // Les 24 boîtes que le canvas affiche avant « +N autres »
    const shown = {
      0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 11, 12, //
      13, 14, 15, 16, 17, 18, 19, 20, 22, 25, 28, 30,
    };
    final apps = [
      for (final i in shown)
        PlanLayoutChildSpec(
          node: PlanNode(
            id: 'n$i',
            kind: PlanNodeKind.application,
            title: 'N$i',
            depth: 1,
          ),
          size: _size,
        ),
    ];
    final flows = [
      for (final (a, b, count, kind, symmetric) in _applicationRelations)
        for (var k = 0; k < count; k++)
          PlanEdge(
            id: 'e$a-$b-${kind.name}-$k',
            sourceNodeId: 'n$a',
            targetNodeId: 'n$b',
            kind: kind,
            label: '$k',
            isSymmetric: symmetric,
          ),
    ];
    PlanContainerLayoutResult organic(Map<String, PlanHubRailSide> rails) =>
        ArchitecturePlanAutoLayout.layoutWithPlan(
          children: apps,
          edges: flows,
          plan: PlanLayoutPlan(
            algorithm: PlanLayoutAlgorithm.forceOrganic,
            hubRailSides: rails,
          ),
        );
    final laid = organic(const {});
    expect(laid.crossingCount, lessThanOrEqualTo(4));
    expect(laid.boxOverlapCount, lessThanOrEqualTo(2));
    final used =
        apps.length *
        _size.width *
        _size.height /
        (laid.contentSize.width * laid.contentSize.height);
    expect(used, greaterThan(0.18));
    _expectNoCollision(_rects(apps, laid), 'organique');

    final railed = organic(const {
      'n9': PlanHubRailSide.left,
      'n0': PlanHubRailSide.bottom,
      'n12': PlanHubRailSide.top,
    });
    expect(railed.crossingCount, greaterThan(laid.crossingCount + 10));
  });

  test('ELK : les liens longs ne zigzaguent pas d’une couche à l’autre', () {
    final plan = PlanLayoutPlan(orientation: PlanLayoutOrientation.topToBottom);
    final apps = [
      for (var i = 0; i < 24; i++)
        PlanLayoutChildSpec(
          node: PlanNode(
            id: 'n$i',
            kind: PlanNodeKind.application,
            title: 'N$i',
            depth: 1,
          ),
          size: const Size(340, 200),
        ),
    ];
    final relations = [
      for (final r in _applicationRelations)
        if (r.$1 < 24 && r.$2 < 24) r,
    ];
    final laid = ArchitecturePlanAutoLayout.layoutWithPlan(
      children: apps,
      edges: [
        for (final (a, b, _, kind, _) in relations)
          PlanEdge(
            id: 'e$a-$b-${kind.name}',
            sourceNodeId: 'n$a',
            targetNodeId: 'n$b',
            kind: kind,
            label: '',
          ),
      ],
      plan: plan,
    );
    final pairs = {
      for (final (a, b, _, _, _) in relations) a < b ? (a, b) : (b, a),
    };
    final long = [
      for (final (u, v) in pairs)
        if (laid.dummyWaypointsByPair.containsKey('n$u->n$v'))
          PlanLayoutLink(u: u, v: v),
    ];
    expect(long, isNotEmpty);
    final lines = PlanEdgeGeometry.polylinesFor(
      ids: [for (final a in apps) a.node.id],
      rects: _rects(apps, laid),
      links: long,
      plan: plan,
      waypointsByPair: laid.dummyWaypointsByPair,
    );
    // Allers-retours de plus de 6 px en travers du sens du flux
    var zigzags = 0;
    for (final line in lines) {
      var direction = 0;
      var extreme = line.first.dx;
      for (final p in line) {
        final d = p.dx - extreme;
        if (d * direction > 0) {
          extreme = p.dx;
        } else if (d.abs() > 6) {
          if (direction != 0) zigzags++;
          direction = d > 0 ? 1 : -1;
          extreme = p.dx;
        }
      }
    }
    // Un aller-retour reste normal pour contourner une boîte
    expect(zigzags, lessThanOrEqualTo(long.length));
  });
}
