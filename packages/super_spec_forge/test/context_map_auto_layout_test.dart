import 'dart:ui' show Offset, Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/services/context_map_auto_layout.dart';

BoundedContext _bc(
  String id,
  CapabilityStrategicType type,
) => BoundedContext(
  id: id,
  domainId: 'dom_1',
  code: id.replaceAll('_', '-'),
  name: id,
  strategicType: type,
);

ContextMapRelation _rel(String id, String up, String down) =>
    ContextMapRelation(
      id: id,
      upstreamContextId: up,
      downstreamContextId: down,
      relationType: DddRelationType.customerSupplier,
    );

void _expectNoOverlaps(
  ContextMapLayoutResult layout, {
  double bcWidth = 230,
  double bcHeight = 112,
  double extWidth = 190,
  double extHeight = 76,
}) {
  final rects = <String, Rect>{
    for (final e in layout.bcPositions.entries)
      'bc:${e.key}': Rect.fromLTWH(e.value.dx, e.value.dy, bcWidth, bcHeight),
    for (final e in layout.extPositions.entries)
      'ext:${e.key}': Rect.fromLTWH(
        e.value.dx,
        e.value.dy,
        extWidth,
        extHeight,
      ),
  };
  final entries = rects.entries.toList();
  for (var i = 0; i < entries.length; i++) {
    for (var j = i + 1; j < entries.length; j++) {
      expect(
        entries[i].value.overlaps(entries[j].value),
        isFalse,
        reason:
            'Chevauchement détecté entre ${entries[i].key} (${entries[i].value}) '
            'et ${entries[j].key} (${entries[j].value})',
      );
    }
  }
}

void main() {
  group('ContextMapAutoLayout', () {
    test(
      'démêle complètement un graphe 3 couches (Core / Supporting / Externe) en ordre inversé jusqu’à 0 croisement',
      () {
        final bcs = [
          _bc('c0', CapabilityStrategicType.core),
          _bc('c1', CapabilityStrategicType.core),
          _bc('c2', CapabilityStrategicType.core),
          _bc('c3', CapabilityStrategicType.core),
          _bc('s0', CapabilityStrategicType.supporting),
          _bc('s1', CapabilityStrategicType.supporting),
          _bc('s2', CapabilityStrategicType.supporting),
          _bc('s3', CapabilityStrategicType.supporting),
        ];
        final exts = ['e0', 'e1', 'e2', 'e3'];
        // Permutations fortement croisées en ordre d'insertion :
        // c0 -> s3 -> e2, c1 -> s2 -> e0, c2 -> s0 -> e3, c3 -> s1 -> e1
        final relations = [
          _rel('r0', 'c0', 's3'),
          _rel('r1', 'c1', 's2'),
          _rel('r2', 'c2', 's0'),
          _rel('r3', 'c3', 's1'),
        ];
        final dependencies = const [
          ContextDependency(
            id: 'd0',
            sourceContextId: 's3',
            targetSystemId: 'e2',
          ),
          ContextDependency(
            id: 'd1',
            sourceContextId: 's2',
            targetSystemId: 'e0',
          ),
          ContextDependency(
            id: 'd2',
            sourceContextId: 's0',
            targetSystemId: 'e3',
          ),
          ContextDependency(
            id: 'd3',
            sourceContextId: 's1',
            targetSystemId: 'e1',
          ),
        ];

        final layout = ContextMapAutoLayout.compute(
          boundedContexts: bcs,
          externalSystemIds: exts,
          relations: relations,
          dependencies: dependencies,
        );

        expect(layout.crossingCount, 0);
        _expectNoOverlaps(layout);
      },
    );

    test(
      'place les applications exclusivement Core au-dessus de la bande Core pour éviter de traverser Supporting',
      () {
        final bcs = [
          _bc('c0', CapabilityStrategicType.core),
          _bc('c1', CapabilityStrategicType.core),
          _bc('s0', CapabilityStrategicType.supporting),
          _bc('s1', CapabilityStrategicType.supporting),
        ];
        final exts = ['ext_core', 'ext_supp', 'ext_shared'];
        final relations = [
          _rel('r0', 'c0', 's0'),
          _rel('r1', 'c1', 's1'),
        ];
        final dependencies = const [
          ContextDependency(
            id: 'd_core',
            sourceContextId: 'c0',
            targetSystemId: 'ext_core',
          ),
          ContextDependency(
            id: 'd_supp',
            sourceContextId: 's0',
            targetSystemId: 'ext_supp',
          ),
          ContextDependency(
            id: 'd_sh_c',
            sourceContextId: 'c1',
            targetSystemId: 'ext_shared',
          ),
          ContextDependency(
            id: 'd_sh_s',
            sourceContextId: 's1',
            targetSystemId: 'ext_shared',
          ),
        ];

        final layout = ContextMapAutoLayout.compute(
          boundedContexts: bcs,
          externalSystemIds: exts,
          relations: relations,
          dependencies: dependencies,
        );

        expect(layout.crossingCount, 0);
        expect(
          layout.extPositions['ext_core']!.dy,
          lessThan(layout.bcPositions['c0']!.dy),
        );
        expect(
          layout.bcPositions['c0']!.dy,
          lessThan(layout.bcPositions['s0']!.dy),
        );
        expect(
          layout.bcPositions['s0']!.dy,
          lessThan(layout.extPositions['ext_supp']!.dy),
        );
        expect(
          layout.bcPositions['s1']!.dy,
          lessThan(layout.extPositions['ext_shared']!.dy),
        );
        _expectNoOverlaps(layout);
      },
    );

    test(
      'centre symétriquement les applications externes sous leur Bounded Context via PAVA',
      () {
        final bcs = [_bc('bc_oms', CapabilityStrategicType.core)];
        final exts = ['e0', 'e1', 'e2'];
        final dependencies = const [
          ContextDependency(
            id: 'd0',
            sourceContextId: 'bc_oms',
            targetSystemId: 'e0',
          ),
          ContextDependency(
            id: 'd1',
            sourceContextId: 'bc_oms',
            targetSystemId: 'e1',
          ),
          ContextDependency(
            id: 'd2',
            sourceContextId: 'bc_oms',
            targetSystemId: 'e2',
          ),
        ];

        final layout = ContextMapAutoLayout.compute(
          boundedContexts: bcs,
          externalSystemIds: exts,
          relations: const [],
          dependencies: dependencies,
        );

        final bcCenterX = layout.bcPositions['bc_oms']!.dx + 230 / 2;
        final extCentersX = [
          for (final id in exts) layout.extPositions[id]!.dx + 190 / 2,
        ]..sort();

        expect(layout.crossingCount, 0);
        expect(extCentersX[1], closeTo(bcCenterX, 2.0));
        expect(
          (extCentersX[1] - extCentersX[0]),
          closeTo(extCentersX[2] - extCentersX[1], 2.0),
        );
        _expectNoOverlaps(layout);
      },
    );

    test(
      'réduit fortement les croisements sur un graphe dense réaliste (8 Core, 5 Supporting, 10 externes)',
      () {
        final bcs = [
          for (var i = 0; i < 8; i++) _bc('c$i', CapabilityStrategicType.core),
          for (var i = 0; i < 5; i++)
            _bc('s$i', CapabilityStrategicType.supporting),
        ];
        final exts = [for (var i = 0; i < 10; i++) 'ext$i'];

        final relations = [
          _rel('r1', 'c0', 's4'),
          _rel('r2', 'c1', 's3'),
          _rel('r3', 'c2', 's0'),
          _rel('r4', 'c3', 's1'),
          _rel('r5', 'c5', 's2'),
          _rel('r6', 'c6', 'c7'),
          _rel('r7', 'c5', 'c6'),
          _rel('r8', 'c2', 'c3'),
          _rel('r9', 'c3', 'c5'),
          _rel('r10', 'c4', 's1'),
          _rel('r11', 'c7', 's2'),
        ];

        final dependencies = const [
          ContextDependency(
            id: 'd1',
            sourceContextId: 'c5',
            targetSystemId: 'ext0',
          ),
          ContextDependency(
            id: 'd2',
            sourceContextId: 'c5',
            targetSystemId: 'ext7',
          ),
          ContextDependency(
            id: 'd3',
            sourceContextId: 'c6',
            targetSystemId: 'ext8',
          ),
          ContextDependency(
            id: 'd4',
            sourceContextId: 'c0',
            targetSystemId: 'ext9',
          ),
          ContextDependency(
            id: 'd5',
            sourceContextId: 'c1',
            targetSystemId: 'ext6',
          ),
          ContextDependency(
            id: 'd6',
            sourceContextId: 's0',
            targetSystemId: 'ext5',
          ),
          ContextDependency(
            id: 'd7',
            sourceContextId: 's1',
            targetSystemId: 'ext4',
          ),
          ContextDependency(
            id: 'd8',
            sourceContextId: 's2',
            targetSystemId: 'ext1',
          ),
          ContextDependency(
            id: 'd9',
            sourceContextId: 's3',
            targetSystemId: 'ext2',
          ),
          ContextDependency(
            id: 'd10',
            sourceContextId: 's4',
            targetSystemId: 'ext3',
          ),
          ContextDependency(
            id: 'd11',
            sourceContextId: 's2',
            targetSystemId: 'ext0',
          ),
          ContextDependency(
            id: 'd12',
            sourceContextId: 'c3',
            targetSystemId: 'ext4',
          ),
        ];

        // Calcul des croisements sur l'ancienne disposition naïve par ordre d'insertion
        final naiveCenters = <String, Offset>{
          for (var i = 0; i < 8; i++)
            'bc:c$i': Offset(60.0 + i * 320.0 + 115.0, 48.0 + 56.0),
          for (var i = 0; i < 5; i++)
            'bc:s$i': Offset(60.0 + i * 320.0 + 115.0, 248.0 + 56.0),
          for (var i = 0; i < 10; i++)
            'ext:ext$i': Offset(60.0 + i * 240.0 + 95.0, 450.0 + 38.0),
        };
        final naiveEdges = <(String, String)>[
          for (final r in relations)
            ('bc:${r.upstreamContextId}', 'bc:${r.downstreamContextId}'),
          for (final d in dependencies)
            ('bc:${d.sourceContextId}', 'ext:${d.targetSystemId!}'),
        ];
        var naiveCrossings = 0;
        double cross(Offset o, Offset p, Offset q) =>
            (p.dx - o.dx) * (q.dy - o.dy) - (p.dy - o.dy) * (q.dx - o.dx);
        for (var i = 0; i < naiveEdges.length; i++) {
          final (u1, v1) = naiveEdges[i];
          final a = naiveCenters[u1]!;
          final b = naiveCenters[v1]!;
          for (var j = i + 1; j < naiveEdges.length; j++) {
            final (u2, v2) = naiveEdges[j];
            if (u1 == u2 || u1 == v2 || v1 == u2 || v1 == v2) continue;
            final c = naiveCenters[u2]!;
            final d = naiveCenters[v2]!;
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

        final optimized = ContextMapAutoLayout.compute(
          boundedContexts: bcs,
          externalSystemIds: exts,
          relations: relations,
          dependencies: dependencies,
        );

        expect(naiveCrossings, greaterThan(20));
        expect(
          optimized.crossingCount,
          lessThan(naiveCrossings ~/ 3),
          reason:
              'Attendu une forte réduction des croisements (naïf: $naiveCrossings, optimisé: ${optimized.crossingCount})',
        );
        _expectNoOverlaps(optimized);
      },
    );
  });
}
