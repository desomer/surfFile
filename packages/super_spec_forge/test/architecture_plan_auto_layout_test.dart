import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/architecture_plan_graph.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/services/architecture_plan_auto_layout.dart';

PlanNode _node(
  String id, {
  PlanNodeKind kind = PlanNodeKind.capability,
  CapabilityStrategicType? strategicType,
  DomainSystemKind? systemKind,
  C4ContainerKind? c4ContainerKind,
  List<PlanNode> children = const <PlanNode>[],
}) => PlanNode(
  id: id,
  kind: kind,
  title: id,
  depth: 1,
  strategicType: strategicType,
  systemKind: systemKind,
  c4ContainerKind: c4ContainerKind,
  children: children,
);

PlanEdge _edge(
  String id,
  String src,
  String dst, {
  PlanEdgeKind kind = PlanEdgeKind.dddRelation,
}) => PlanEdge(
  id: id,
  sourceNodeId: src,
  targetNodeId: dst,
  kind: kind,
  label: id,
);

void _expectNoOverlaps(
  List<PlanLayoutChildSpec> specs,
  PlanContainerLayoutResult result,
) {
  final rects = <Rect>[
    for (var i = 0; i < specs.length; i++)
      Rect.fromLTWH(
        result.childOffsets[i].dx,
        result.childOffsets[i].dy,
        specs[i].size.width,
        specs[i].size.height,
      ),
  ];
  for (var i = 0; i < rects.length; i++) {
    for (var j = i + 1; j < rects.length; j++) {
      expect(
        rects[i].overlaps(rects[j]),
        isFalse,
        reason:
            'Chevauchement entre ${specs[i].node.id} (${rects[i]}) '
            'et ${specs[j].node.id} (${rects[j]})',
      );
    }
  }
}

void main() {
  group('ArchitecturePlanAutoLayout', () {
    test(
      'place les acteurs en haut, les flux métier au centre, les systèmes externes et isolés en bas avec 0 croisement',
      () {
        const cardSize = Size(248, 120);
        final specs = [
          PlanLayoutChildSpec(
            node: _node('cap_0', strategicType: CapabilityStrategicType.core),
            size: cardSize,
          ),
          PlanLayoutChildSpec(
            node: _node('cap_1', strategicType: CapabilityStrategicType.core),
            size: cardSize,
          ),
          PlanLayoutChildSpec(
            node: _node('cap_2', strategicType: CapabilityStrategicType.core),
            size: cardSize,
          ),
          PlanLayoutChildSpec(
            node: _node('act_0', kind: PlanNodeKind.actor),
            size: cardSize,
          ),
          PlanLayoutChildSpec(
            node: _node('act_1', kind: PlanNodeKind.actor),
            size: cardSize,
          ),
          PlanLayoutChildSpec(
            node: _node('act_2', kind: PlanNodeKind.actor),
            size: cardSize,
          ),
          PlanLayoutChildSpec(
            node: _node(
              'ext_0',
              kind: PlanNodeKind.application,
              systemKind: DomainSystemKind.externalApp,
            ),
            size: cardSize,
          ),
          PlanLayoutChildSpec(
            node: _node(
              'ext_1',
              kind: PlanNodeKind.application,
              c4ContainerKind: C4ContainerKind.externalSystem,
            ),
            size: cardSize,
          ),
          PlanLayoutChildSpec(
            node: _node('iso_0', kind: PlanNodeKind.actor),
            size: cardSize,
          ),
        ];

        // Connexions croisées en ordre d'insertion :
        // act_0 -> cap_2 -> ext_1, act_1 -> cap_0 -> ext_0, act_2 -> cap_1
        final edges = [
          _edge('e1', 'act_0', 'cap_2', kind: PlanEdgeKind.c4Flow),
          _edge('e2', 'act_1', 'cap_0', kind: PlanEdgeKind.c4Flow),
          _edge('e3', 'act_2', 'cap_1', kind: PlanEdgeKind.c4Flow),
          _edge('e4', 'cap_2', 'ext_1', kind: PlanEdgeKind.dependency),
          _edge('e5', 'cap_0', 'ext_0', kind: PlanEdgeKind.dependency),
        ];

        final result = ArchitecturePlanAutoLayout.layoutChildren(
          children: specs,
          edges: edges,
          padLeft: 16,
          headerHeight: 56,
        );

        expect(result.usedSmartLayout, isTrue);
        expect(result.crossingCount, 0);
        _expectNoOverlaps(specs, result);

        Offset posOf(String id) =>
            result.childOffsets[specs.indexWhere((s) => s.node.id == id)];

        // Acteurs connectés au-dessus des capabilities, externes en dessous, isolés tout en bas
        expect(posOf('act_0').dy, lessThan(posOf('cap_2').dy));
        expect(posOf('cap_2').dy, lessThan(posOf('ext_1').dy));
        expect(posOf('ext_1').dy, lessThan(posOf('iso_0').dy));
      },
    );

    test(
      'projette automatiquement les arêtes des descendants vers les boîtes mères (vue L1) et supprime les croisements',
      () {
        const size = Size(248, 112);
        final specs = [
          PlanLayoutChildSpec(
            node: _node(
              'cap_top_0',
              strategicType: CapabilityStrategicType.core,
              children: [_node('bc_top_0', kind: PlanNodeKind.boundedContext)],
            ),
            size: size,
          ),
          PlanLayoutChildSpec(
            node: _node(
              'cap_top_1',
              strategicType: CapabilityStrategicType.core,
              children: [_node('bc_top_1', kind: PlanNodeKind.boundedContext)],
            ),
            size: size,
          ),
          PlanLayoutChildSpec(
            node: _node(
              'cap_top_2',
              strategicType: CapabilityStrategicType.core,
              children: [_node('bc_top_2', kind: PlanNodeKind.boundedContext)],
            ),
            size: size,
          ),
          PlanLayoutChildSpec(
            node: _node(
              'cap_bot_0',
              strategicType: CapabilityStrategicType.supporting,
              children: [_node('bc_bot_0', kind: PlanNodeKind.boundedContext)],
            ),
            size: size,
          ),
          PlanLayoutChildSpec(
            node: _node(
              'cap_bot_1',
              strategicType: CapabilityStrategicType.supporting,
              children: [_node('bc_bot_1', kind: PlanNodeKind.boundedContext)],
            ),
            size: size,
          ),
          PlanLayoutChildSpec(
            node: _node(
              'cap_bot_2',
              strategicType: CapabilityStrategicType.supporting,
              children: [_node('bc_bot_2', kind: PlanNodeKind.boundedContext)],
            ),
            size: size,
          ),
        ];

        // Arêtes déclarées au niveau des Bounded Contexts descendants
        final edges = [
          _edge('r1', 'bc_top_0', 'bc_bot_2'),
          _edge('r2', 'bc_top_1', 'bc_bot_0'),
          _edge('r3', 'bc_top_2', 'bc_bot_1'),
        ];

        final result = ArchitecturePlanAutoLayout.layoutChildren(
          children: specs,
          edges: edges,
          padLeft: 16,
          headerHeight: 56,
        );

        expect(result.usedSmartLayout, isTrue);
        expect(result.crossingCount, 0);
        _expectNoOverlaps(specs, result);
      },
    );

    test(
      'gère des conteneurs imbriqués de dimensions hétérogènes sans aucun chevauchement',
      () {
        final specs = [
          PlanLayoutChildSpec(
            node: _node('big_a', strategicType: CapabilityStrategicType.core),
            size: const Size(540, 260),
          ),
          PlanLayoutChildSpec(
            node: _node('small_b', strategicType: CapabilityStrategicType.core),
            size: const Size(248, 110),
          ),
          PlanLayoutChildSpec(
            node: _node(
              'med_c',
              strategicType: CapabilityStrategicType.supporting,
            ),
            size: const Size(390, 180),
          ),
          PlanLayoutChildSpec(
            node: _node(
              'small_d',
              strategicType: CapabilityStrategicType.supporting,
            ),
            size: const Size(248, 96),
          ),
        ];

        final edges = [
          _edge('e1', 'big_a', 'small_d'),
          _edge('e2', 'small_b', 'med_c'),
        ];

        final result = ArchitecturePlanAutoLayout.layoutChildren(
          children: specs,
          edges: edges,
          padLeft: 16,
          headerHeight: 56,
        );

        expect(result.usedSmartLayout, isTrue);
        expect(result.crossingCount, 0);
        _expectNoOverlaps(specs, result);
      },
    );

    test(
      'réduit fortement les croisements par rapport à une grille fixe 4 colonnes sur un Plan Entreprise dense',
      () {
        const size = Size(248, 120);
        final specs = [
          for (var i = 0; i < 8; i++)
            PlanLayoutChildSpec(
              node: _node(
                'cap_$i',
                strategicType: i < 5
                    ? CapabilityStrategicType.core
                    : CapabilityStrategicType.supporting,
              ),
              size: size,
            ),
          for (var i = 0; i < 5; i++)
            PlanLayoutChildSpec(
              node: _node('act_$i', kind: PlanNodeKind.actor),
              size: size,
            ),
          for (var i = 0; i < 3; i++)
            PlanLayoutChildSpec(
              node: _node(
                'ext_$i',
                kind: PlanNodeKind.application,
                systemKind: DomainSystemKind.externalApp,
              ),
              size: size,
            ),
        ];

        final edges = [
          _edge('f1', 'act_0', 'cap_4', kind: PlanEdgeKind.c4Flow),
          _edge('f2', 'act_1', 'cap_0', kind: PlanEdgeKind.c4Flow),
          _edge('f3', 'act_2', 'cap_2', kind: PlanEdgeKind.c4Flow),
          _edge('f4', 'act_3', 'cap_3', kind: PlanEdgeKind.c4Flow),
          _edge('f5', 'act_4', 'cap_1', kind: PlanEdgeKind.c4Flow),
          _edge('r1', 'cap_0', 'cap_7'),
          _edge('r2', 'cap_1', 'cap_6'),
          _edge('r3', 'cap_2', 'cap_5'),
          _edge('r4', 'cap_3', 'cap_6'),
          _edge('r5', 'cap_4', 'cap_5'),
          _edge('d1', 'cap_5', 'ext_2', kind: PlanEdgeKind.dependency),
          _edge('d2', 'cap_6', 'ext_0', kind: PlanEdgeKind.dependency),
          _edge('d3', 'cap_7', 'ext_1', kind: PlanEdgeKind.dependency),
        ];

        // Croisements sur l'ancienne grille fixe 4 colonnes
        final naiveCenters = <String, Offset>{};
        for (var i = 0; i < specs.length; i++) {
          final col = i % 4;
          final row = i ~/ 4;
          naiveCenters[specs[i].node.id] = Offset(
            16.0 + col * (248.0 + 18.0) + 124.0,
            56.0 + row * (120.0 + 18.0) + 60.0,
          );
        }
        double cross(Offset o, Offset p, Offset q) =>
            (p.dx - o.dx) * (q.dy - o.dy) - (p.dy - o.dy) * (q.dx - o.dx);
        var naiveCrossings = 0;
        for (var i = 0; i < edges.length; i++) {
          final a = naiveCenters[edges[i].sourceNodeId]!;
          final b = naiveCenters[edges[i].targetNodeId]!;
          for (var j = i + 1; j < edges.length; j++) {
            if (edges[i].sourceNodeId == edges[j].sourceNodeId ||
                edges[i].sourceNodeId == edges[j].targetNodeId ||
                edges[i].targetNodeId == edges[j].sourceNodeId ||
                edges[i].targetNodeId == edges[j].targetNodeId) {
              continue;
            }
            final c = naiveCenters[edges[j].sourceNodeId]!;
            final d = naiveCenters[edges[j].targetNodeId]!;
            final d1 = cross(c, d, a);
            final d2 = cross(c, d, b);
            final d3 = cross(a, b, c);
            final d4 = cross(a, b, d);
            if (((d1 > 1e-6 && d2 < -1e-6) || (d1 < -1e-6 && d2 > 1e-6)) &&
                ((d3 > 1e-6 && d4 < -1e-6) || (d3 < -1e-6 && d4 > 1e-6))) {
              naiveCrossings++;
            }
          }
        }

        final optimized = ArchitecturePlanAutoLayout.layoutChildren(
          children: specs,
          edges: edges,
          padLeft: 16,
          headerHeight: 56,
        );

        expect(naiveCrossings, greaterThanOrEqualTo(10));
        expect(
          optimized.crossingCount,
          lessThan(naiveCrossings ~/ 3),
          reason:
              'Attendu une forte réduction des croisements (grille 4 cols: $naiveCrossings, optimisé: ${optimized.crossingCount})',
        );
        _expectNoOverlaps(specs, optimized);
      },
    );

    test(
      'reste rapide et sans chevauchement sur un conteneur dense (50 nœuds connectés, 90 arêtes)',
      () {
        const size = Size(248, 100);
        final specs = [
          for (var i = 0; i < 50; i++)
            PlanLayoutChildSpec(
              node: _node(
                'n_$i',
                kind: i < 8
                    ? PlanNodeKind.actor
                    : PlanNodeKind.capability,
              ),
              size: size,
            ),
        ];
        final edges = [
          for (var i = 0; i < 45; i++)
            _edge('e_a_$i', 'n_$i', 'n_${(i + 5) % 50}'),
          for (var i = 0; i < 45; i++)
            _edge('e_b_$i', 'n_${(i * 3) % 50}', 'n_${(i * 7 + 1) % 50}'),
        ];

        final sw = Stopwatch()..start();
        final result = ArchitecturePlanAutoLayout.layoutChildren(
          children: specs,
          edges: edges,
          padLeft: 16,
          headerHeight: 56,
        );
        sw.stop();

        expect(result.usedSmartLayout, isTrue);
        expect(result.childOffsets.length, 50);
        expect(sw.elapsedMilliseconds, lessThan(1000));
        _expectNoOverlaps(specs, result);
      },
    );
  });
}
