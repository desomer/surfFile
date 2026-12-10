/// Canevas interactif en poupées russes façon IcePanel ([PlanNestedCanvas]) :
/// disposition hiérarchique récursive, zoom/pan libre, niveau de détail
/// adaptatif (LOD), drill-down par double-clic, tracé des relations DDD/C4 et
/// calque de parcours numérotés.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../context_map/capability_map_tab.dart' show strategicTypeColor;
import '../context_map/context_map_canvas_tab.dart' show criticalityColor;

/// Couleur sémantique d'un nœud selon sa nature et sa classification stratégique.
Color planNodeAccentColor(PlanNode node, ColorScheme colors) {
  if (node.strategicType != null) {
    return strategicTypeColor(node.strategicType!, colors);
  }
  return switch (node.kind) {
    PlanNodeKind.enterprise => colors.primary,
    PlanNodeKind.domain => colors.primary,
    PlanNodeKind.capability => colors.primary,
    PlanNodeKind.subCapability => colors.tertiary,
    PlanNodeKind.businessFunction => Colors.deepPurple.shade500,
    PlanNodeKind.product => Colors.blue.shade700,
    PlanNodeKind.boundedContext => colors.secondary,
    PlanNodeKind.application => Colors.indigo.shade600,
    PlanNodeKind.c4Component => Colors.teal.shade600,
    PlanNodeKind.actor => Colors.teal.shade700,
    PlanNodeKind.serviceApi => Colors.cyan.shade700,
    PlanNodeKind.useCase => Colors.deepPurple.shade600,
    PlanNodeKind.aggregate => Colors.deepOrange.shade700,
    PlanNodeKind.entity => Colors.brown.shade600,
    PlanNodeKind.valueObject => Colors.amber.shade800,
    PlanNodeKind.uiComponent => Colors.pink.shade600,
  };
}

/// Icône représentative d'un type de nœud du Plan.
IconData planNodeIcon(PlanNodeKind kind) => switch (kind) {
  PlanNodeKind.enterprise => Icons.corporate_fare_rounded,
  PlanNodeKind.domain => Icons.domain_rounded,
  PlanNodeKind.capability => Icons.grid_view_rounded,
  PlanNodeKind.subCapability => Icons.widgets_outlined,
  PlanNodeKind.businessFunction => Icons.category_outlined,
  PlanNodeKind.product => Icons.inventory_2_outlined,
  PlanNodeKind.boundedContext => Icons.account_tree_rounded,
  PlanNodeKind.application => Icons.apps_rounded,
  PlanNodeKind.c4Component => Icons.extension_outlined,
  PlanNodeKind.actor => Icons.person_outline_rounded,
  PlanNodeKind.serviceApi => Icons.api_rounded,
  PlanNodeKind.useCase => Icons.check_circle_outline_rounded,
  PlanNodeKind.aggregate => Icons.hexagon_outlined,
  PlanNodeKind.entity => Icons.data_object_rounded,
  PlanNodeKind.valueObject => Icons.diamond_outlined,
  PlanNodeKind.uiComponent => Icons.dashboard_customize_outlined,
};

/// Canevas zoomable et déplaçable affichant le sous-arbre [focusNode] sous
/// forme de poupées russes imbriquées jusqu'à [maxDisplayDepth].
class PlanNestedCanvas extends StatefulWidget {
  /// Crée le canevas interactif du Plan.
  const PlanNestedCanvas({
    required this.graph,
    required this.focusNode,
    required this.maxDisplayDepth,
    required this.transformationController,
    required this.selectedNodeId,
    required this.selectedEdgeId,
    required this.activeFlow,
    required this.showEdges,
    required this.onSelectNode,
    required this.onSelectEdge,
    required this.onDrillDownNode,
    this.zoomScale = 1.0,
    super.key,
  });

  /// Graphe complet projeté.
  final ArchitecturePlanGraph graph;

  /// Nœud racine affiché dans le viewport (racine Entreprise ou nœud zoomé).
  final PlanNode focusNode;

  /// Profondeur logique maximale rendue sous forme de boîtes imbriquées.
  final int maxDisplayDepth;

  /// Contrôleur `InteractiveViewer` piloté par la barre d'outils.
  final TransformationController transformationController;

  /// Identifiant du nœud actuellement sélectionné dans l'inspecteur.
  final String? selectedNodeId;

  /// Identifiant de la liaison sélectionnée dans l'inspecteur.
  final String? selectedEdgeId;

  /// Calque de parcours transverse actif, ou `null`.
  final PlanFlowOverlay? activeFlow;

  /// Indique si les flèches de relations DDD / dépendances / C4 sont visibles.
  final bool showEdges;

  /// Facteur de zoom courant (pour adapter le niveau de détail sémantique).
  final double zoomScale;

  /// Callback de sélection d'un nœud.
  final ValueChanged<PlanNode> onSelectNode;

  /// Callback de sélection d'une relation.
  final ValueChanged<PlanEdge> onSelectEdge;

  /// Callback de plongée (drill-down) dans une boîte contenant des enfants.
  final ValueChanged<PlanNode> onDrillDownNode;

  @override
  State<PlanNestedCanvas> createState() => _PlanNestedCanvasState();
}

class _PlanNestedCanvasState extends State<PlanNestedCanvas> {
  String? _lastTappedNodeId;
  DateTime? _lastTapTime;
  String? _hoveredNodeId;

  _LayoutBox? _findHoveredBox(
    Offset viewportPosition,
    _PlanLayoutResult layout,
  ) {
    final scenePoint = widget.transformationController.toScene(
      viewportPosition,
    );
    for (var i = layout.orderedBoxes.length - 1; i >= 0; i--) {
      final box = layout.orderedBoxes[i];
      if (box.node.id == widget.focusNode.id) continue;
      if (box.rect.contains(scenePoint)) {
        return box;
      }
    }
    return null;
  }

  void _updateHoveredNode(Offset viewportPosition, _PlanLayoutResult layout) {
    final nextId = _findHoveredBox(viewportPosition, layout)?.node.id;
    if (nextId != _hoveredNodeId) {
      setState(() => _hoveredNodeId = nextId);
    }
  }

  void _handlePointerSignal(
    PointerSignalEvent event,
    _PlanLayoutResult layout,
  ) {
    if (event is! PointerScrollEvent || event.scrollDelta.dy == 0.0) return;

    // Pas exact de ±10 % par cran standard de molette (120 px).
    final notches = (-event.scrollDelta.dy / 120.0).clamp(-2.0, 2.0);
    final matrix = widget.transformationController.value;
    final currentScale = matrix.getMaxScaleOnAxis();
    final nextScale = (currentScale + notches * 0.10).clamp(0.25, 2.80);
    if ((nextScale - currentScale).abs() < 0.0001) return;

    final hoveredBox = _findHoveredBox(event.localPosition, layout);
    final Offset focalScene;
    final Offset focalViewport;
    if (hoveredBox != null) {
      focalScene = hoveredBox.rect.center;
      focalViewport = MatrixUtils.transformPoint(matrix, focalScene);
      if (_hoveredNodeId != hoveredBox.node.id) {
        setState(() => _hoveredNodeId = hoveredBox.node.id);
      }
    } else {
      focalViewport = event.localPosition;
      focalScene = widget.transformationController.toScene(focalViewport);
    }

    final newTx = focalViewport.dx - focalScene.dx * nextScale;
    final newTy = focalViewport.dy - focalScene.dy * nextScale;
    widget.transformationController.value =
        Matrix4.diagonal3Values(nextScale, nextScale, 1.0)
          ..setTranslationRaw(newTx, newTy, 0.0);
  }

  void _handleNodeTap(PlanNode node) {
    final now = DateTime.now();
    final isDoubleClick =
        _lastTappedNodeId == node.id &&
        _lastTapTime != null &&
        now.difference(_lastTapTime!) < const Duration(milliseconds: 350);
    if (isDoubleClick && node.children.isNotEmpty) {
      _lastTappedNodeId = null;
      _lastTapTime = null;
      widget.onDrillDownNode(node);
      return;
    }
    _lastTappedNodeId = node.id;
    _lastTapTime = now;
    widget.onSelectNode(node);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final focusNode = widget.focusNode;
    final graph = widget.graph;
    final maxDisplayDepth = widget.maxDisplayDepth;
    final zoomScale = widget.zoomScale;
    final activeFlow = widget.activeFlow;
    final showEdges = widget.showEdges;
    final selectedNodeId = widget.selectedNodeId;
    final selectedEdgeId = widget.selectedEdgeId;

    if (focusNode.children.isEmpty && focusNode.depth == 0) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.layers_clear_outlined, size: 44, color: colors.outline),
              const SizedBox(height: 12),
              Text(
                'Aucun élément d’architecture à cartographier',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'Ajoutez des domaines applicatifs, capabilities, Bounded Contexts, applicatifs ou modèles dans l’espace Design pour visualiser les poupées russes.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // Zoom sémantique : à partir de 1.55x, on révèle un niveau de détail supplémentaire.
    final semanticMaxDepth = zoomScale >= 1.55
        ? math.min(5, maxDisplayDepth + 1)
        : maxDisplayDepth;

    bool shouldShowAttributes(PlanNode node) =>
        zoomScale >= 1.15 || node.depth >= 4 || focusNode.depth >= 3;

    final layout = _PlanLayoutEngine.compute(
      root: focusNode,
      maxDisplayDepth: semanticMaxDepth,
      showAttributesFor: shouldShowAttributes,
    );

    final visibleNodeIds = layout.nodeRects.keys.toSet();
    final renderedEdges = _resolveVisibleEdges(
      visibleNodeIds: visibleNodeIds,
      layout: layout,
    );

    final flowStepByNode = <String, List<PlanFlowStep>>{};
    final flowHighlightIds = <String>{};
    if (activeFlow != null) {
      for (final step in activeFlow.steps) {
        final resolved = graph.resolveVisibleEndpoint(
          step.nodeId,
          visibleNodeIds,
          stopAtRootId: focusNode.id,
        );
        if (resolved != null) {
          flowHighlightIds.add(resolved);
          flowStepByNode
              .putIfAbsent(resolved, () => <PlanFlowStep>[])
              .add(step);
        }
      }
    }

    return Container(
      key: const ValueKey('plan-nested-canvas'),
      color: colors.surfaceContainerLowest,
      child: MouseRegion(
        onHover: (event) => _updateHoveredNode(event.localPosition, layout),
        onExit: (_) {
          if (_hoveredNodeId != null) {
            setState(() => _hoveredNodeId = null);
          }
        },
        child: Listener(
          onPointerSignal: (event) => _handlePointerSignal(event, layout),
          child: InteractiveViewer(
            transformationController: widget.transformationController,
            constrained: false,
            boundaryMargin: const EdgeInsets.all(320),
            minScale: 0.25,
            maxScale: 2.8,
            scaleEnabled: false,
            child: SizedBox(
              width: layout.canvasSize.width,
              height: layout.canvasSize.height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Fond subtil en grille pointillée
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _PlanGridBackgroundPainter(
                        dotColor: colors.outlineVariant.withValues(alpha: 0.35),
                      ),
                    ),
                  ),

                  // Boîtes imbriquées (poupées russes) rendues de l'extérieur vers l'intérieur
                  for (final box in layout.orderedBoxes)
                    Positioned(
                      left: box.rect.left,
                      top: box.rect.top,
                      width: box.rect.width,
                      height: box.rect.height,
                      child: _PlanDollCard(
                        node: box.node,
                        isContainer: box.isExpandedContainer,
                        isFocusRoot: box.node.id == focusNode.id,
                        isSelected: box.node.id == selectedNodeId,
                        isHovered: box.node.id == _hoveredNodeId,
                    flowSteps: flowStepByNode[box.node.id] ?? const [],
                    isDimmed:
                        activeFlow != null &&
                        box.node.id != focusNode.id &&
                        !flowHighlightIds.contains(box.node.id) &&
                        !_hasHighlightedDescendant(
                          box.node,
                          flowHighlightIds,
                          layout.nodeRects,
                        ),
                    showAttributes: shouldShowAttributes(box.node),
                    onTap: () => _handleNodeTap(box.node),
                    onDrillDown: box.node.children.isNotEmpty &&
                            box.node.id != focusNode.id
                        ? () => widget.onDrillDownNode(box.node)
                        : null,
                  ),
                ),

              // Flèches de liaisons DDD / Dépendances / Flux C4 + Parcours actif
              if (showEdges || activeFlow != null)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _PlanEdgesPainter(
                        edges: showEdges ? renderedEdges : const [],
                        selectedEdgeId: selectedEdgeId,
                        activeFlow: activeFlow,
                        flowHighlightIds: flowHighlightIds,
                        nodeRects: layout.nodeRects,
                        graph: graph,
                        focusRootId: focusNode.id,
                        colors: colors,
                      ),
                    ),
                  ),
                ),

              // Étiquettes interactives des arêtes visibles
              if (showEdges)
                for (final re in renderedEdges)
                  Positioned(
                    left: re.labelCenter.dx - 54,
                    top: re.labelCenter.dy - 11,
                    width: 108,
                    height: 22,
                    child: Center(
                      child: InkWell(
                        onTap: () => widget.onSelectEdge(re.edge),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: re.edge.id == selectedEdgeId
                                ? colors.primaryContainer
                                : colors.surface.withValues(alpha: 0.94),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: re.edge.id == selectedEdgeId
                                  ? colors.primary
                                  : criticalityColor(
                                      re.edge.criticality,
                                      colors,
                                    ).withValues(alpha: 0.65),
                              width: re.edge.id == selectedEdgeId ? 1.5 : 1,
                            ),
                          ),
                          child: Text(
                            re.edge.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: re.edge.id == selectedEdgeId
                                  ? colors.onPrimaryContainer
                                  : colors.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  bool _hasHighlightedDescendant(
    PlanNode node,
    Set<String> flowHighlightIds,
    Map<String, Rect> visibleRects,
  ) {
    for (final child in node.children) {
      if (visibleRects.containsKey(child.id) &&
          (flowHighlightIds.contains(child.id) ||
              _hasHighlightedDescendant(child, flowHighlightIds, visibleRects))) {
        return true;
      }
    }
    return false;
  }

  List<_RenderedEdge> _resolveVisibleEdges({
    required Set<String> visibleNodeIds,
    required _PlanLayoutResult layout,
  }) {
    final result = <_RenderedEdge>[];
    final seenPairs = <String>{};
    final focusNode = widget.focusNode;
    final graph = widget.graph;

    for (final edge in graph.edges) {
      final src = graph.resolveVisibleEndpoint(
        edge.sourceNodeId,
        visibleNodeIds,
        stopAtRootId: focusNode.id,
      );
      final dst = graph.resolveVisibleEndpoint(
        edge.targetNodeId,
        visibleNodeIds,
        stopAtRootId: focusNode.id,
      );
      if (src == null || dst == null || src == dst) continue;
      if (graph.isDescendantOrSelf(src, dst) ||
          graph.isDescendantOrSelf(dst, src)) {
        continue;
      }
      final srcRect = layout.nodeRects[src];
      final dstRect = layout.nodeRects[dst];
      if (srcRect == null || dstRect == null) continue;

      final pairKey = '$src->$dst::${edge.label}';
      if (!seenPairs.add(pairKey)) continue;

      final start = _planEdgeAnchor(srcRect, dstRect.center);
      final end = _planEdgeAnchor(dstRect, srcRect.center);
      final mid = Offset((start.dx + end.dx) / 2, (start.dy + end.dy) / 2);
      final delta = end - start;
      final dist = delta.distance;
      final normal = dist > 1
          ? Offset(-delta.dy / dist, delta.dx / dist)
          : const Offset(0, -1);
      final curveOffset = math.min(34.0, math.max(14.0, dist * 0.12));
      final control = mid + normal * curveOffset;
      final labelCenter = Offset(
        0.25 * start.dx + 0.5 * control.dx + 0.25 * end.dx,
        0.25 * start.dy + 0.5 * control.dy + 0.25 * end.dy,
      );

      result.add(
        _RenderedEdge(
          edge: edge,
          start: start,
          end: end,
          control: control,
          labelCenter: labelCenter,
        ),
      );
    }
    return result;
  }
}

Offset _planEdgeAnchor(Rect rect, Offset towards) {
  final c = rect.center;
  final dx = towards.dx - c.dx;
  final dy = towards.dy - c.dy;
  if (dx.abs() < 0.001 && dy.abs() < 0.001) return c;
  final sx = dx == 0 ? double.infinity : (rect.width / 2) / dx.abs();
  final sy = dy == 0 ? double.infinity : (rect.height / 2) / dy.abs();
  final t = math.min(sx, sy);
  return Offset(c.dx + dx * t, c.dy + dy * t);
}

class _PlanDollCard extends StatelessWidget {
  const _PlanDollCard({
    required this.node,
    required this.isContainer,
    required this.isFocusRoot,
    required this.isSelected,
    required this.isHovered,
    required this.flowSteps,
    required this.isDimmed,
    required this.showAttributes,
    required this.onTap,
    this.onDrillDown,
  });

  final PlanNode node;
  final bool isContainer;
  final bool isFocusRoot;
  final bool isSelected;
  final bool isHovered;
  final List<PlanFlowStep> flowSteps;
  final bool isDimmed;
  final bool showAttributes;
  final VoidCallback onTap;
  final VoidCallback? onDrillDown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = planNodeAccentColor(node, colors);
    final hasFlowStep = flowSteps.isNotEmpty;

    final borderColor = isSelected
        ? colors.primary
        : (hasFlowStep
              ? colors.tertiary
              : (isHovered
                    ? accent
                    : (isContainer
                          ? accent.withValues(alpha: 0.55)
                          : accent.withValues(alpha: 0.45))));
    final borderWidth = isSelected || hasFlowStep
        ? 2.2
        : (isHovered ? 1.9 : 1.25);

    final bgColor = isContainer
        ? Color.alphaBlend(
            accent.withValues(alpha: isFocusRoot ? 0.03 : 0.06),
            colors.surfaceContainerLow,
          )
        : Color.alphaBlend(
            accent.withValues(alpha: 0.08),
            colors.surface,
          );

    return Opacity(
      opacity: isDimmed ? 0.34 : 1.0,
      child: Material(
        color: bgColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(isContainer ? 14 : 10),
          side: BorderSide(color: borderColor, width: borderWidth),
        ),
        elevation: isSelected ? 4 : (isContainer ? 0 : 1),
        child: InkWell(
          key: ValueKey('plan-node-${node.id}'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(isContainer ? 14 : 10),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              isContainer ? 9 : 10,
              10,
              isContainer ? 8 : 10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Icon(
                        planNodeIcon(node.kind),
                        size: 14,
                        color: accent,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  node.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    fontSize: isContainer ? 13 : 12.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              _MiniTag(
                                text: node.kind.shortLabel,
                                color: accent,
                              ),
                            ],
                          ),
                          if (node.subtitle.isNotEmpty)
                            Text(
                              node.subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (hasFlowStep) ...[
                      const SizedBox(width: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.tertiary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          flowSteps.map((s) => '#${s.stepNumber}').join(' '),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: colors.onTertiary,
                          ),
                        ),
                      ),
                    ],
                    if (onDrillDown != null) ...[
                      const SizedBox(width: 2),
                      Tooltip(
                        message: 'Zoomer dans « ${node.title} »',
                        child: IconButton(
                          key: ValueKey('plan-drill-${node.id}'),
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 26,
                            height: 26,
                          ),
                          iconSize: 16,
                          onPressed: onDrillDown,
                          icon: Icon(
                            Icons.zoom_in_rounded,
                            color: colors.primary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),

                if (!isContainer)
                  Expanded(
                    child: ClipRect(
                      child: SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (node.badges.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 4,
                                runSpacing: 4,
                                children: [
                                  for (final b in node.badges.take(3))
                                    _MiniTag(text: b, color: colors.secondary),
                                ],
                              ),
                            ],
                            if (showAttributes &&
                                node.attributes.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              for (final attr in node.attributes.take(4))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Text(
                                    '• $attr',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 10.5,
                                      fontFamily: 'monospace',
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                            ],
                            if (node.children.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surfaceContainerHighest
                                      .withValues(alpha: 0.75),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.layers_outlined,
                                      size: 12,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        _summarizeChildren(node),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontSize: 10.5,
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _summarizeChildren(PlanNode node) {
    final counts = node.countDescendantsByKind();
    if (counts.isEmpty) return '${node.children.length} élément(s)';
    final parts = <String>[];
    for (final entry in counts.entries.take(3)) {
      parts.add('${entry.value} ${entry.key.shortLabel}');
    }
    return parts.join(' · ');
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

class _LayoutBox {
  const _LayoutBox({
    required this.node,
    required this.rect,
    required this.isExpandedContainer,
  });

  final PlanNode node;
  final Rect rect;
  final bool isExpandedContainer;
}

class _PlanLayoutResult {
  const _PlanLayoutResult({
    required this.canvasSize,
    required this.orderedBoxes,
    required this.nodeRects,
  });

  final Size canvasSize;
  final List<_LayoutBox> orderedBoxes;
  final Map<String, Rect> nodeRects;
}

class _MeasuredSubtree {
  const _MeasuredSubtree({
    required this.node,
    required this.size,
    required this.isExpandedContainer,
    required this.childOffsets,
    required this.children,
  });

  final PlanNode node;
  final Size size;
  final bool isExpandedContainer;
  final List<Offset> childOffsets;
  final List<_MeasuredSubtree> children;
}

class _PlanLayoutEngine {
  static const double _margin = 36.0;
  static const double _leafWidth = 248.0;
  static const double _gap = 18.0;
  static const double _headerHeight = 56.0;
  static const double _padSide = 16.0;
  static const double _padBottom = 16.0;

  static _PlanLayoutResult compute({
    required PlanNode root,
    required int maxDisplayDepth,
    required bool Function(PlanNode node) showAttributesFor,
  }) {
    final measured = _measure(
      root,
      maxDisplayDepth: maxDisplayDepth,
      showAttributesFor: showAttributesFor,
    );

    final orderedBoxes = <_LayoutBox>[];
    final nodeRects = <String, Rect>{};

    void place(_MeasuredSubtree item, Offset origin) {
      final rect = Rect.fromLTWH(
        origin.dx,
        origin.dy,
        item.size.width,
        item.size.height,
      );
      orderedBoxes.add(
        _LayoutBox(
          node: item.node,
          rect: rect,
          isExpandedContainer: item.isExpandedContainer,
        ),
      );
      nodeRects[item.node.id] = rect;
      for (var i = 0; i < item.children.length; i++) {
        place(item.children[i], origin + item.childOffsets[i]);
      }
    }

    place(measured, const Offset(_margin, _margin));
    final canvasSize = Size(
      math.max(920, measured.size.width + _margin * 2),
      math.max(620, measured.size.height + _margin * 2),
    );
    return _PlanLayoutResult(
      canvasSize: canvasSize,
      orderedBoxes: orderedBoxes,
      nodeRects: nodeRects,
    );
  }

  static _MeasuredSubtree _measure(
    PlanNode node, {
    required int maxDisplayDepth,
    required bool Function(PlanNode node) showAttributesFor,
  }) {
    final expand = node.children.isNotEmpty && node.depth < maxDisplayDepth;
    if (!expand) {
      var h = 76.0;
      if (node.badges.isNotEmpty) {
        final badgeChars = node.badges.take(3).fold<int>(0, (s, b) => s + b.length);
        h += badgeChars > 24 ? 50.0 : 28.0;
      }
      if (showAttributesFor(node) && node.attributes.isNotEmpty) {
        h += math.min(4, node.attributes.length) * 18.0 + 10.0;
      }
      if (node.children.isNotEmpty) h += 34.0;
      return _MeasuredSubtree(
        node: node,
        size: Size(_leafWidth, h),
        isExpandedContainer: false,
        childOffsets: const <Offset>[],
        children: const <_MeasuredSubtree>[],
      );
    }

    final measuredChildren = <_MeasuredSubtree>[
      for (final child in node.children)
        _measure(
          child,
          maxDisplayDepth: maxDisplayDepth,
          showAttributesFor: showAttributesFor,
        ),
    ];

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

class _RenderedEdge {
  const _RenderedEdge({
    required this.edge,
    required this.start,
    required this.end,
    required this.control,
    required this.labelCenter,
  });

  final PlanEdge edge;
  final Offset start;
  final Offset end;
  final Offset control;
  final Offset labelCenter;
}

class _PlanGridBackgroundPainter extends CustomPainter {
  const _PlanGridBackgroundPainter({required this.dotColor});

  final Color dotColor;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = dotColor;
    const step = 28.0;
    for (var x = step; x < size.width; x += step) {
      for (var y = step; y < size.height; y += step) {
        canvas.drawCircle(Offset(x, y), 1.1, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PlanGridBackgroundPainter oldDelegate) =>
      oldDelegate.dotColor != dotColor;
}

class _PlanEdgesPainter extends CustomPainter {
  const _PlanEdgesPainter({
    required this.edges,
    required this.selectedEdgeId,
    required this.activeFlow,
    required this.flowHighlightIds,
    required this.nodeRects,
    required this.graph,
    required this.focusRootId,
    required this.colors,
  });

  final List<_RenderedEdge> edges;
  final String? selectedEdgeId;
  final PlanFlowOverlay? activeFlow;
  final Set<String> flowHighlightIds;
  final Map<String, Rect> nodeRects;
  final ArchitecturePlanGraph graph;
  final String focusRootId;
  final ColorScheme colors;

  @override
  void paint(Canvas canvas, Size size) {
    for (final item in edges) {
      final isSelected = item.edge.id == selectedEdgeId;
      final baseColor = isSelected
          ? colors.primary
          : criticalityColor(item.edge.criticality, colors);
      final paint = Paint()
        ..color = baseColor.withValues(alpha: isSelected ? 0.95 : 0.65)
        ..strokeWidth = isSelected ? 2.4 : 1.5
        ..style = PaintingStyle.stroke;

      final path = Path()
        ..moveTo(item.start.dx, item.start.dy)
        ..quadraticBezierTo(
          item.control.dx,
          item.control.dy,
          item.end.dx,
          item.end.dy,
        );

      if (item.edge.isAsync) {
        _drawDashedPath(canvas, path, paint);
      } else {
        canvas.drawPath(path, paint);
      }

      if (!item.edge.isSymmetric) {
        _drawArrowHead(canvas, item.control, item.end, baseColor);
      }
    }

    if (activeFlow != null && activeFlow!.steps.length >= 2) {
      final flowPaint = Paint()
        ..color = colors.tertiary
        ..strokeWidth = 2.6
        ..style = PaintingStyle.stroke;
      final visibleIds = nodeRects.keys.toSet();
      for (var i = 0; i < activeFlow!.steps.length - 1; i++) {
        final aId = graph.resolveVisibleEndpoint(
          activeFlow!.steps[i].nodeId,
          visibleIds,
          stopAtRootId: focusRootId,
        );
        final bId = graph.resolveVisibleEndpoint(
          activeFlow!.steps[i + 1].nodeId,
          visibleIds,
          stopAtRootId: focusRootId,
        );
        if (aId == null || bId == null || aId == bId) continue;
        final rA = nodeRects[aId];
        final rB = nodeRects[bId];
        if (rA == null || rB == null) continue;
        final start = _planEdgeAnchor(rA, rB.center);
        final end = _planEdgeAnchor(rB, rA.center);
        final ctrl = Offset(
          (start.dx + end.dx) / 2,
          (start.dy + end.dy) / 2 - 28,
        );
        final path = Path()
          ..moveTo(start.dx, start.dy)
          ..quadraticBezierTo(ctrl.dx, ctrl.dy, end.dx, end.dy);
        canvas.drawPath(path, flowPaint);
        _drawArrowHead(canvas, ctrl, end, colors.tertiary);
      }
    }
  }

  static void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    const dash = 7.0;
    const gap = 5.0;
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + dash, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += dash + gap;
      }
    }
  }

  static void _drawArrowHead(
    Canvas canvas,
    Offset from,
    Offset tip,
    Color color,
  ) {
    final angle = math.atan2(tip.dy - from.dy, tip.dx - from.dx);
    const arrowLen = 9.0;
    const spread = 0.45;
    final p1 = Offset(
      tip.dx - arrowLen * math.cos(angle - spread),
      tip.dy - arrowLen * math.sin(angle - spread),
    );
    final p2 = Offset(
      tip.dx - arrowLen * math.cos(angle + spread),
      tip.dy - arrowLen * math.sin(angle + spread),
    );
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _PlanEdgesPainter oldDelegate) =>
      oldDelegate.edges != edges ||
      oldDelegate.selectedEdgeId != selectedEdgeId ||
      oldDelegate.activeFlow != activeFlow ||
      oldDelegate.nodeRects != nodeRects;
}
