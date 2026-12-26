/// Scène du Plan interactif ([PlanScene], [PlanSceneBuilder]) : quelles boîtes
/// sont affichées, où, et quels liens les relient. Le canvas la dessine et
/// l'audit de lisibilité la mesure : tous deux partent du même calcul.
library;

import 'dart:math' as math;
import 'dart:ui' show Offset, Rect, Size;

import '../models/architecture_plan_graph.dart';
import 'architecture_plan_auto_layout.dart';
import 'plan_card_metrics.dart';
import 'plan_edge_geometry.dart';
import 'plan_layout_optimizer.dart';

/// Boîte placée dans la scène.
class PlanSceneBox {
  const PlanSceneBox({
    required this.node,
    required this.rect,
    required this.isExpandedContainer,
  });

  final PlanNode node;
  final Rect rect;
  final bool isExpandedContainer;
}

/// Scène complète du Plan : boîtes placées, conteneurs dépliés et repères.
class PlanScene {
  const PlanScene({
    required this.canvasSize,
    required this.orderedBoxes,
    required this.nodeRects,
    this.laneBackdrops = const <PlanLaneBackdrop>[],
    this.hubRailNodeIds = const <String>{},
    this.hubRailSidesByNodeId = const <String, PlanHubRailSide>{},
    this.dummyWaypointsByPair = const <String, List<Offset>>{},
    this.rootBaseCenters = const <String, Offset>{},
    this.overflowCardToParentId = const <String, String>{},
    this.totalUnconstrainedNodes = 0,
    this.collapsedByBudgetCount = 0,
    this.truncatedSiblingCount = 0,
  });

  final Size canvasSize;
  final List<PlanSceneBox> orderedBoxes;
  final Map<String, Rect> nodeRects;
  final List<PlanLaneBackdrop> laneBackdrops;
  final Set<String> hubRailNodeIds;
  final Map<String, PlanHubRailSide> hubRailSidesByNodeId;
  final Map<String, List<Offset>> dummyWaypointsByPair;

  /// Centres des boîtes de premier niveau avant décalages manuels.
  final Map<String, Offset> rootBaseCenters;
  final Map<String, String> overflowCardToParentId;
  final int totalUnconstrainedNodes;
  final int collapsedByBudgetCount;
  final int truncatedSiblingCount;

  bool get isBudgetLimited =>
      collapsedByBudgetCount > 0 || truncatedSiblingCount > 0;

  /// Boîte visible à laquelle s'attache un lien partant de [rawNodeId], ou
  /// `null` s'il n'est pas dessiné.
  static String? resolveEndpoint(
    String rawNodeId, {
    required ArchitecturePlanGraph graph,
    required Set<String> visibleNodeIds,
    required String focusId,
    required PlanEdgeRollupLevel rollup,
  }) {
    final resolved = graph.resolveVisibleEndpoint(
      rawNodeId,
      visibleNodeIds,
      stopAtRootId: focusId,
    );
    if (resolved == null ||
        rollup == PlanEdgeRollupLevel.auto ||
        rollup == PlanEdgeRollupLevel.application) {
      return resolved;
    }
    var top = resolved;
    String? cursor = resolved;
    while (cursor != null && cursor != focusId) {
      final node = graph.nodeById(cursor);
      if (node == null) break;
      final isVisible = visibleNodeIds.contains(cursor);
      if (rollup == PlanEdgeRollupLevel.boundedContext &&
          node.kind == PlanNodeKind.boundedContext &&
          isVisible) {
        return cursor;
      }
      if (rollup == PlanEdgeRollupLevel.topContainer &&
          graph.parentIdOf(cursor) == focusId &&
          isVisible) {
        top = cursor;
      }
      cursor = graph.parentIdOf(cursor);
    }
    return top;
  }

  /// Mesure la lisibilité des liens dessinés entre toutes les boîtes visibles,
  /// à raison d'un lien par paire.
  PlanLayoutMetrics measure({
    required ArchitecturePlanGraph graph,
    required String focusId,
    required PlanLayoutPlan plan,
    PlanEdgeRollupLevel rollup = PlanEdgeRollupLevel.auto,
  }) {
    final boxes = [
      for (final b in orderedBoxes)
        if (b.node.id != focusId) b,
    ];
    final indexOf = <String, int>{
      for (var i = 0; i < boxes.length; i++) boxes[i].node.id: i,
    };
    final visible = nodeRects.keys.toSet();
    String? endpoint(String id) => resolveEndpoint(
      id,
      graph: graph,
      visibleNodeIds: visible,
      focusId: focusId,
      rollup: rollup,
    );
    final links = <(int, int), PlanLayoutLink>{};
    for (final e in graph.edges) {
      final srcId = endpoint(e.sourceNodeId);
      final dstId = endpoint(e.targetNodeId);
      final u = indexOf[srcId];
      final v = indexOf[dstId];
      if (u == null ||
          v == null ||
          u == v ||
          graph.isDescendantOrSelf(srcId!, dstId!) ||
          graph.isDescendantOrSelf(dstId, srcId)) {
        continue;
      }
      final key = u < v ? (u, v) : (v, u);
      links.putIfAbsent(key, () => PlanLayoutLink(u: key.$1, v: key.$2));
    }
    if (links.isEmpty) return PlanLayoutMetrics.zero;

    // Un conteneur déplié n'est pas un obstacle : ses boîtes le sont
    bool isObstacle(PlanLayoutLink l, int w) =>
        w != l.u &&
        w != l.v &&
        !boxes[w].isExpandedContainer &&
        !graph.isDescendantOrSelf(boxes[l.u].node.id, boxes[w].node.id) &&
        !graph.isDescendantOrSelf(boxes[l.v].node.id, boxes[w].node.id);
    final rects = [for (final b in boxes) b.rect];
    final list = links.values.toList();
    return PlanEdgeGeometry.measure(
      titles: [for (final b in boxes) b.node.title],
      rects: rects,
      links: list,
      isObstacle: isObstacle,
      polylines: PlanEdgeGeometry.polylinesFor(
        ids: [for (final b in boxes) b.node.id],
        rects: rects,
        links: list,
        plan: plan,
        hubSidesById: hubRailSidesByNodeId,
        waypointsByPair: dummyWaypointsByPair,
        isObstacle: isObstacle,
        containers: {
          for (var i = 0; i < boxes.length; i++)
            if (boxes[i].isExpandedContainer) i,
        },
      ),
    );
  }
}

class _MeasuredSubtree {
  const _MeasuredSubtree({
    required this.node,
    required this.size,
    required this.isExpandedContainer,
    required this.childOffsets,
    required this.children,
    this.laneBackdrops = const <PlanLaneBackdrop>[],
    this.hubRailNodeIds = const <String>{},
    this.hubRailSidesByNodeId = const <String, PlanHubRailSide>{},
    this.dummyWaypointsByPair = const <String, List<Offset>>{},
    this.baseCentersByKey = const <String, Offset>{},
    this.isGrid = false,
  });

  final PlanNode node;
  final Size size;
  final bool isExpandedContainer;
  final List<Offset> childOffsets;
  final List<_MeasuredSubtree> children;
  final List<PlanLaneBackdrop> laneBackdrops;
  final Set<String> hubRailNodeIds;
  final Map<String, PlanHubRailSide> hubRailSidesByNodeId;
  final Map<String, List<Offset>> dummyWaypointsByPair;
  final Map<String, Offset> baseCentersByKey;

  /// Enfants sans lien entre eux, rangés en grille : leur ordre est libre.
  final bool isGrid;
}

/// Mesure et place récursivement les boîtes affichées.
abstract final class PlanSceneBuilder {
  static const double _margin = 36.0;
  static const double _gap = 18.0;
  static const double _headerHeight = 56.0;
  static const double _padSide = 16.0;
  static const double _padBottom = 16.0;
  static const String _overflowPrefix = '__plan_overflow__';

  /// Calcule la scène affichée sous [root].
  static PlanScene compute({
    required PlanNode root,
    required int maxDisplayDepth,
    required PlanCardProfile profile,
    List<PlanEdge> edges = const <PlanEdge>[],
    List<PlanEdge> allEdgesForPriority = const <PlanEdge>[],
    PlanFlowOverlay? activeFlow,
    bool autoLayout = true,
    PlanLayoutPlan? layoutPlan,
    Map<String, Offset>? previousCenters,
    String? selectedNodeId,
    int? maxVisibleNodes,
    int? maxDirectChildren,
    Set<String> expandedOverflowContainers = const <String>{},
  }) {
    final totalUnconstrained = _countUnconstrained(root, maxDisplayDepth);
    final priorityEdges = allEdgesForPriority.isNotEmpty
        ? allEdgesForPriority
        : edges;
    final edgeDegree = <String, int>{};
    for (final e in priorityEdges) {
      edgeDegree[e.sourceNodeId] = (edgeDegree[e.sourceNodeId] ?? 0) + 1;
      edgeDegree[e.targetNodeId] = (edgeDegree[e.targetNodeId] ?? 0) + 1;
    }
    final flowNodeIds = <String>{
      if (activeFlow != null)
        for (final step in activeFlow.steps) step.nodeId,
    };

    // Pré-indexe les ancêtres des nœuds prioritaires (sélection & parcours)
    final priorityAncestorIds = <String>{};
    bool markPriorityAncestors(PlanNode current) {
      var hit =
          current.id == selectedNodeId || flowNodeIds.contains(current.id);
      for (final child in current.children) {
        if (markPriorityAncestors(child)) {
          hit = true;
        }
      }
      if (hit) priorityAncestorIds.add(current.id);
      return hit;
    }

    if (selectedNodeId != null || flowNodeIds.isNotEmpty) {
      markPriorityAncestors(root);
    }

    final effectiveChildrenCache = <String, List<PlanNode>>{};
    final overflowCardToParentId = <String, String>{};
    var truncatedSiblingCount = 0;

    List<PlanNode> effectiveChildrenOf(PlanNode parent) {
      return effectiveChildrenCache.putIfAbsent(parent.id, () {
        final shown = parent.childrenAt(maxDisplayDepth);
        if (maxDirectChildren == null ||
            shown.length <= maxDirectChildren ||
            expandedOverflowContainers.contains(parent.id)) {
          return shown;
        }
        final (:kept, :hidden) = PlanCardProfile.splitByPriority(
          shown,
          max: maxDirectChildren,
          score: (child) =>
              (child.id == selectedNodeId ||
                      priorityAncestorIds.contains(child.id)
                  ? 10000
                  : 0) +
              (flowNodeIds.contains(child.id) ? 5000 : 0) +
              (edgeDegree[child.id] ?? 0) * 10,
        );
        truncatedSiblingCount += hidden.length;

        final overflowId = '$_overflowPrefix${parent.id}';
        overflowCardToParentId[overflowId] = parent.id;
        final previewNames = hidden
            .take(10)
            .map((n) => '• ${n.title}')
            .join('\n');
        final extraSuffix = hidden.length > 10
            ? '\n… (+${hidden.length - 10})'
            : '';
        final overflowNode = PlanNode(
          id: overflowId,
          kind: shown.first.kind,
          title: '+${hidden.length} autre${hidden.length > 1 ? 's' : ''}',
          subtitle: 'Dans « ${parent.title} » · Cliquer pour afficher',
          description: '$previewNames$extraSuffix',
          depth: parent.depth + 1,
          isVirtual: true,
        );
        return <PlanNode>[...kept, overflowNode];
      });
    }

    // Planification d'expansion sous budget maxVisibleNodes (BFS prioritaire)
    Set<String>? allowedExpandedIds;
    var collapsedByBudgetCount = 0;

    if (maxVisibleNodes != null && totalUnconstrained > maxVisibleNodes) {
      allowedExpandedIds = <String>{};
      var visibleCount = 1;
      var currentLayer = <PlanNode>[];
      if (root.isExpandedAt(maxDisplayDepth)) {
        allowedExpandedIds.add(root.id);
        final rootChildren = effectiveChildrenOf(root);
        visibleCount += rootChildren.length;
        for (final c in rootChildren) {
          if (c.isExpandedAt(maxDisplayDepth)) {
            currentLayer.add(c);
          }
        }
      }

      while (currentLayer.isNotEmpty) {
        currentLayer.sort((a, b) {
          final pa = priorityAncestorIds.contains(a.id) ? 0 : 1;
          final pb = priorityAncestorIds.contains(b.id) ? 0 : 1;
          if (pa != pb) return pa.compareTo(pb);
          return a.children.length.compareTo(b.children.length);
        });
        final nextLayer = <PlanNode>[];
        for (final container in currentLayer) {
          final effChildren = effectiveChildrenOf(container);
          if (visibleCount + effChildren.length <= maxVisibleNodes) {
            allowedExpandedIds.add(container.id);
            visibleCount += effChildren.length;
            for (final child in effChildren) {
              if (child.isExpandedAt(maxDisplayDepth)) {
                nextLayer.add(child);
              }
            }
          } else {
            collapsedByBudgetCount +=
                _countUnconstrained(container, maxDisplayDepth) - 1;
          }
        }
        currentLayer = nextLayer;
      }
    }

    final effectivePlan = layoutPlan ?? PlanLayoutPlan.empty;
    final measured = _measure(
      root,
      maxDisplayDepth: maxDisplayDepth,
      profile: profile,
      edges: edges,
      activeFlow: activeFlow,
      autoLayout: autoLayout,
      rootLayoutPlan: effectivePlan,
      rootPreviousCenters: previousCenters,
      isRootCall: true,
      allowedExpandedIds: allowedExpandedIds,
      effectiveChildrenOf: effectiveChildrenOf,
    );

    final orderedBoxes = <PlanSceneBox>[];
    final nodeRects = <String, Rect>{};
    final allBackdrops = <PlanLaneBackdrop>[];
    final allHubRails = <String>{};
    final allHubRailSides = <String, PlanHubRailSide>{};
    final allDummyWps = <String, List<Offset>>{};

    final innerOffsets = autoLayout && edges.isNotEmpty
        ? _orientInnerBoxes(measured, edges)
        : const <String, List<Offset>>{};

    void place(_MeasuredSubtree item, Offset origin) {
      final rect = Rect.fromLTWH(
        origin.dx,
        origin.dy,
        item.size.width,
        item.size.height,
      );
      orderedBoxes.add(
        PlanSceneBox(
          node: item.node,
          rect: rect,
          isExpandedContainer: item.isExpandedContainer,
        ),
      );
      nodeRects[item.node.id] = rect;
      allHubRails.addAll(item.hubRailNodeIds);
      allHubRailSides.addAll(item.hubRailSidesByNodeId);
      for (final b in item.laneBackdrops) {
        allBackdrops.add(
          PlanLaneBackdrop(title: b.title, rect: b.rect.shift(origin)),
        );
      }
      for (final e in item.dummyWaypointsByPair.entries) {
        allDummyWps[e.key] = [for (final p in e.value) p + origin];
      }
      final offsets = innerOffsets[item.node.id] ?? item.childOffsets;
      for (var i = 0; i < item.children.length; i++) {
        place(item.children[i], origin + offsets[i]);
      }
    }

    place(measured, const Offset(_margin, _margin));
    final canvasSize = Size(
      math.max(920, measured.size.width + _margin * 2),
      math.max(620, measured.size.height + _margin * 2),
    );
    return PlanScene(
      canvasSize: canvasSize,
      orderedBoxes: orderedBoxes,
      nodeRects: nodeRects,
      laneBackdrops: allBackdrops,
      hubRailNodeIds: allHubRails,
      hubRailSidesByNodeId: allHubRailSides,
      dummyWaypointsByPair: allDummyWps,
      rootBaseCenters: measured.baseCentersByKey,
      overflowCardToParentId: overflowCardToParentId,
      totalUnconstrainedNodes: totalUnconstrained,
      collapsedByBudgetCount: collapsedByBudgetCount,
      truncatedSiblingCount: truncatedSiblingCount,
    );
  }

  /// Dispositions internes déjà calculées, par disposition de premier niveau :
  /// un glisser-déposer ne les recalcule pas et ne les change pas.
  static final Expando<(List<PlanEdge>, Map<String, List<Offset>>)> _innerMemo =
      Expando<(List<PlanEdge>, Map<String, List<Offset>>)>();

  /// Au sein de chaque grille de conteneur, rapproche les boîtes de celles
  /// auxquelles elles sont liées à l'extérieur. Retourne les nouvelles
  /// positions relatives, par identifiant de conteneur.
  static Map<String, List<Offset>> _orientInnerBoxes(
    _MeasuredSubtree root,
    List<PlanEdge> edges,
  ) {
    final memoKey = root.baseCentersByKey.isEmpty
        ? null
        : root.baseCentersByKey;
    final memo = memoKey == null ? null : _innerMemo[memoKey];
    if (memo != null && identical(memo.$1, edges)) return memo.$2;

    final centers = <int, Offset>{};
    final sizes = <Size>[];
    final ownerOf = <String, int>{};
    final grids = <(_MeasuredSubtree, Offset, List<int>)>[];

    void assignOwner(PlanNode node, int index) {
      ownerOf[node.id] = index;
      for (final c in node.children) {
        assignOwner(c, index);
      }
    }

    int visit(_MeasuredSubtree item, Offset origin) {
      final index = sizes.length;
      // Taille vide : un conteneur déplié est une extrémité, pas un obstacle
      sizes.add(item.isExpandedContainer ? Size.zero : item.size);
      centers[index] = origin + item.size.center(Offset.zero);
      if (!item.isExpandedContainer) {
        assignOwner(item.node, index);
        return index;
      }
      ownerOf[item.node.id] = index;
      final childIndices = <int>[];
      for (var i = 0; i < item.children.length; i++) {
        final child = item.children[i];
        // Position avant déplacement manuel, pour rester stable pendant un drag
        final base =
            item.baseCentersByKey[child.node.canonicalEntityKey ??
                child.node.id];
        childIndices.add(
          visit(
            child,
            origin +
                (base == null
                    ? item.childOffsets[i]
                    : base - child.size.center(Offset.zero)),
          ),
        );
      }
      if (!identical(item, root) &&
          item.isGrid &&
          item.children.length > 1 &&
          item.children.every((c) => !c.isExpandedContainer)) {
        grids.add((item, origin, childIndices));
      }
      return index;
    }

    visit(root, Offset.zero);
    final links = <(int, int), PlanLayoutLink>{};
    if (grids.isNotEmpty) {
      for (final e in edges) {
        final u = ownerOf[e.sourceNodeId];
        final v = ownerOf[e.targetNodeId];
        if (u == null || v == null || u == v) continue;
        final key = u < v ? (u, v) : (v, u);
        links.putIfAbsent(key, () => PlanLayoutLink(u: key.$1, v: key.$2));
      }
    }
    final result = <String, List<Offset>>{};
    if (links.isNotEmpty) {
      PlanLayoutOptimizer.improve(
        centers: centers,
        sizes: sizes,
        links: links.values.toList(),
        groups: [for (final g in grids) g.$3],
        bounds: [for (final g in grids) g.$2 & g.$1.size],
        minGap: 8.0,
        maxOps: PlanLayoutOptimizer.defaultMaxOps ~/ 3,
      );
      for (final (item, origin, indices) in grids) {
        result[item.node.id] = [
          for (var i = 0; i < indices.length; i++)
            centers[indices[i]]! -
                item.children[i].size.center(Offset.zero) -
                origin,
        ];
      }
    }
    if (memoKey != null) _innerMemo[memoKey] = (edges, result);
    return result;
  }

  static int _countUnconstrained(PlanNode node, int maxDisplayDepth) {
    var count = 1;
    for (final child in node.childrenAt(maxDisplayDepth)) {
      count += _countUnconstrained(child, maxDisplayDepth);
    }
    return count;
  }

  static _MeasuredSubtree _measure(
    PlanNode node, {
    required int maxDisplayDepth,
    required PlanCardProfile profile,
    required List<PlanEdge> edges,
    required PlanFlowOverlay? activeFlow,
    required bool autoLayout,
    required PlanLayoutPlan rootLayoutPlan,
    required Map<String, Offset>? rootPreviousCenters,
    required bool isRootCall,
    required Set<String>? allowedExpandedIds,
    required List<PlanNode> Function(PlanNode) effectiveChildrenOf,
  }) {
    final expand =
        node.isExpandedAt(maxDisplayDepth) &&
        (allowedExpandedIds == null || allowedExpandedIds.contains(node.id));
    if (!expand) {
      return _MeasuredSubtree(
        node: node,
        size: profile.leafSizeFor(node),
        isExpandedContainer: false,
        childOffsets: const <Offset>[],
        children: const <_MeasuredSubtree>[],
      );
    }

    final effChildren = effectiveChildrenOf(node);
    final measuredChildren = <_MeasuredSubtree>[
      for (final child in effChildren)
        _measure(
          child,
          maxDisplayDepth: maxDisplayDepth,
          profile: profile,
          edges: edges,
          activeFlow: activeFlow,
          autoLayout: autoLayout,
          rootLayoutPlan: rootLayoutPlan,
          rootPreviousCenters: null,
          isRootCall: false,
          allowedExpandedIds: allowedExpandedIds,
          effectiveChildrenOf: effectiveChildrenOf,
        ),
    ];

    // Plan de mise en page personnalisé (algorithme alternatif, couloirs IA, Rails Hubs, orientation Gauche→Droite ou décalages manuels)
    if (isRootCall && rootLayoutPlan.customizesPlacement) {
      final planned = ArchitecturePlanAutoLayout.layoutWithPlan(
        children: [
          for (final mc in measuredChildren)
            PlanLayoutChildSpec(node: mc.node, size: mc.size),
        ],
        edges: edges,
        plan: rootLayoutPlan,
        activeFlow: activeFlow,
        padLeft: _padSide,
        headerHeight: _headerHeight,
        previousCenters: rootPreviousCenters,
      );
      final adjustedChildren = <_MeasuredSubtree>[
        for (var i = 0; i < measuredChildren.length; i++)
          planned.childSizeOverrides.containsKey(i)
              ? _MeasuredSubtree(
                  node: measuredChildren[i].node,
                  size: planned.childSizeOverrides[i]!,
                  isExpandedContainer: false,
                  childOffsets: const <Offset>[],
                  children: const <_MeasuredSubtree>[],
                )
              : measuredChildren[i],
      ];
      return _MeasuredSubtree(
        node: node,
        size: Size(
          math.max(264.0, planned.contentSize.width + _padSide * 2),
          _headerHeight + planned.contentSize.height + _padBottom,
        ),
        isExpandedContainer: true,
        childOffsets: planned.childOffsets,
        children: adjustedChildren,
        laneBackdrops: planned.laneBackdrops,
        hubRailNodeIds: planned.hubRailNodeIds,
        hubRailSidesByNodeId: planned.hubRailSidesByNodeId,
        dummyWaypointsByPair: planned.dummyWaypointsByPair,
        baseCentersByKey: planned.baseCentersByKey,
      );
    }

    // Disposition orientée 3+ colonnes (Amont ← Pivot(s) → Aval) en mode Ego-Graph ou Chemin A→B
    final specs = [
      for (final mc in measuredChildren)
        PlanLayoutChildSpec(node: mc.node, size: mc.size),
    ];
    if (ArchitecturePlanAutoLayout.hasSignedColumns(specs)) {
      final columns = ArchitecturePlanAutoLayout.layoutSignedColumns(
        children: specs,
        edges: edges,
        plan: rootLayoutPlan,
        padLeft: _padSide,
        headerHeight: _headerHeight,
      );
      return _MeasuredSubtree(
        node: node,
        size: Size(
          math.max(264.0, columns.contentSize.width + _padSide * 2),
          _headerHeight + columns.contentSize.height + _padBottom,
        ),
        isExpandedContainer: true,
        childOffsets: columns.childOffsets,
        children: measuredChildren,
      );
    }

    if (autoLayout && (edges.isNotEmpty || activeFlow != null)) {
      final smart = ArchitecturePlanAutoLayout.layoutChildren(
        children: specs,
        edges: edges,
        activeFlow: activeFlow,
        padLeft: _padSide,
        headerHeight: _headerHeight,
        previousCenters: isRootCall ? rootPreviousCenters : null,
      );
      return _MeasuredSubtree(
        node: node,
        size: Size(
          math.max(264.0, smart.contentSize.width + _padSide * 2),
          _headerHeight + smart.contentSize.height + _padBottom,
        ),
        isExpandedContainer: true,
        childOffsets: smart.childOffsets,
        children: measuredChildren,
        dummyWaypointsByPair: smart.dummyWaypointsByPair,
        baseCentersByKey: smart.baseCentersByKey,
        isGrid: !smart.usedSmartLayout,
      );
    }

    final count = measuredChildren.length;
    final cols = count <= 1 ? 1 : (count <= 4 ? 2 : (count <= 9 ? 3 : 4));

    final rowCount = (count / cols).ceil();
    final colWidths = List<double>.filled(cols, 0);
    final rowHeights = List<double>.filled(rowCount, 0);

    for (var i = 0; i < count; i++) {
      final col = i % cols;
      final row = i ~/ cols;
      colWidths[col] = math.max(colWidths[col], measuredChildren[i].size.width);
      rowHeights[row] = math.max(
        rowHeights[row],
        measuredChildren[i].size.height,
      );
    }

    final colXs = List<double>.filled(cols, _padSide);
    for (var c = 1; c < cols; c++) {
      colXs[c] = colXs[c - 1] + colWidths[c - 1] + _gap;
    }
    final rowYs = List<double>.filled(rowCount, _headerHeight);
    for (var r = 1; r < rowCount; r++) {
      rowYs[r] = rowYs[r - 1] + rowHeights[r - 1] + _gap;
    }

    final childOffsets = <Offset>[
      for (var i = 0; i < count; i++) Offset(colXs[i % cols], rowYs[i ~/ cols]),
    ];

    final contentWidth =
        colWidths.fold<double>(0, (s, w) => s + w) + (cols - 1) * _gap;
    final contentHeight =
        rowHeights.fold<double>(0, (s, h) => s + h) + (rowCount - 1) * _gap;

    return _MeasuredSubtree(
      node: node,
      size: Size(
        math.max(264.0, contentWidth + _padSide * 2),
        _headerHeight + contentHeight + _padBottom,
      ),
      isExpandedContainer: true,
      childOffsets: childOffsets,
      children: measuredChildren,
    );
  }
}
