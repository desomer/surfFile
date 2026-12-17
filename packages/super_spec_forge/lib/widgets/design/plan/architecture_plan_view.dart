/// Vue principale du menu « Plan » de l'espace Design : visualiseur interactif
/// façon IcePanel en poupées russes avec zoom progressif, fil d'Ariane de
/// drill-down, calque de parcours transverses et inspecteur lié aux ateliers
/// Design ([ArchitecturePlanView]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../../models/system_capability.dart';
import '../../../services/architecture_plan_builder.dart';
import '../../../services/spec_forge_controller.dart';
import 'plan_inspector_panel.dart';
import 'plan_nested_canvas.dart';

/// Atelier visuel « Plan » permettant d'explorer progressivement l'architecture
/// du workspace de l'Entreprise jusqu'aux Agrégats, Entités et Composants UI.
class ArchitecturePlanView extends StatefulWidget {
  /// Crée la vue Plan connectée au [controller].
  const ArchitecturePlanView({
    required this.controller,
    this.initialDomainId,
    this.onBack,
    this.onOpenDesignTarget,
    super.key,
  });

  /// Contrôleur principal portant le `DomainCatalog` et le projet actif.
  final SpecForgeController controller;

  /// Identifiant optionnel du domaine pré-filtré à l'ouverture.
  final String? initialDomainId;

  /// Callback de retour au menu Design.
  final VoidCallback? onBack;

  /// Callback d'ouverture d'un atelier Design cible depuis l'inspecteur.
  final void Function(PlanDesignTarget target, String? domainId)?
  onOpenDesignTarget;

  @override
  State<ArchitecturePlanView> createState() => _ArchitecturePlanViewState();
}

class _ArchitecturePlanViewState extends State<ArchitecturePlanView> {
  final GlobalKey<PlanNestedCanvasState> _canvasKey =
      GlobalKey<PlanNestedCanvasState>();
  final TransformationController _transformCtrl = TransformationController();
  final TextEditingController _searchCtrl = TextEditingController();

  PlanGroupingMode _groupingMode = PlanGroupingMode.byCapability;
  PlanZoomDepth _zoomDepth = PlanZoomDepth.l3Applications;
  String? _focusNodeId;
  String? _selectedNodeId;
  String? _selectedEdgeId;
  String? _activeFlowId;
  String? _filterDomainId;
  CapabilityStrategicType? _filterStrategicType;
  String _searchQuery = '';
  bool _showEdges = true;
  bool _hideEmptyContainers = false;
  bool _inspectorVisible = true;
  double _zoomScale = 1.0;
  Size? _canvasViewportSize;

  @override
  void initState() {
    super.initState();
    _filterDomainId = widget.initialDomainId;
    _transformCtrl.addListener(_onTransformChanged);
  }

  @override
  void dispose() {
    _transformCtrl.removeListener(_onTransformChanged);
    _transformCtrl.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onTransformChanged() {
    final nextScale = _transformCtrl.value.getMaxScaleOnAxis();
    if ((nextScale - _zoomScale).abs() >= 0.005) {
      setState(() => _zoomScale = nextScale);
    }
  }

  void _setSemanticZoom(PlanZoomDepth nextDepth, {bool anchor = true}) {
    if (nextDepth == _zoomDepth) return;
    if (anchor) {
      _canvasKey.currentState?.anchorTranslationForZoom(
        nextDepth,
        preferredNodeId: _selectedNodeId,
        viewportSize: _canvasViewportSize,
      );
    }
    setState(() => _zoomDepth = nextDepth);
  }

  void _stepVisualZoom(double delta) {
    final matrix = _transformCtrl.value;
    final currentScale = matrix.getMaxScaleOnAxis();
    final nextScale = (currentScale + delta).clamp(0.25, 2.80);
    if ((nextScale - currentScale).abs() < 0.0001) return;

    final focalViewport = _canvasViewportSize != null
        ? Offset(
            _canvasViewportSize!.width / 2,
            _canvasViewportSize!.height / 2,
          )
        : Offset.zero;
    final focalScene = _transformCtrl.toScene(focalViewport);
    final newTx = focalViewport.dx - focalScene.dx * nextScale;
    final newTy = focalViewport.dy - focalScene.dy * nextScale;
    _transformCtrl.value = Matrix4.diagonal3Values(nextScale, nextScale, 1.0)
      ..setTranslationRaw(newTx, newTy, 0.0);
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  void _drillDownTo(PlanNode node) {
    setState(() {
      _focusNodeId = node.id;
      _selectedNodeId = node.id;
      _selectedEdgeId = null;
      _inspectorVisible = true;
      final desiredDepth = math.min(
        PlanZoomDepth.values.length,
        math.max(_zoomDepth.depth, node.depth + 2),
      );
      _zoomDepth = PlanZoomDepth.fromDepth(desiredDepth);
    });
    _resetZoom();
  }

  void _navigateToBreadcrumb(PlanNode node) {
    setState(() {
      _focusNodeId = node.id == ArchitecturePlanBuilder.enterpriseRootId
          ? null
          : node.id;
      _selectedNodeId = node.id;
      _selectedEdgeId = null;
    });
    _resetZoom();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      key: const ValueKey('architecture-plan-view'),
      listenable: widget.controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final catalog = widget.controller.domainCatalog;

        final graph = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: _groupingMode,
          filterDomainId: _filterDomainId,
          filterStrategicType: _filterStrategicType,
          searchQuery: _searchQuery,
          hideEmptyContainers: _hideEmptyContainers,
        );

        final focusNode = graph.nodeById(_focusNodeId) ?? graph.root;
        final breadcrumbs = graph.breadcrumbsTo(focusNode.id);
        final selectedNode = graph.nodeById(_selectedNodeId);
        final selectedEdge = _selectedEdgeId == null
            ? null
            : graph.edges.where((e) => e.id == _selectedEdgeId).firstOrNull;
        final activeFlow = _activeFlowId == null
            ? null
            : graph.flows.where((f) => f.id == _activeFlowId).firstOrNull;

        final minZoomDepth = math.min(
          PlanZoomDepth.values.length,
          focusNode.depth + 1,
        );
        final effectiveZoomDepth = PlanZoomDepth.fromDepth(
          math.max(_zoomDepth.depth, minZoomDepth),
        );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Barre d'outils principale (Mode, Profondeur, Parcours, Zoom)
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Wrap(
                spacing: 10,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<PlanGroupingMode>(
                        key: const ValueKey('plan-grouping-toggle'),
                        style: SegmentedButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        segments: [
                          for (final mode in PlanGroupingMode.values)
                            ButtonSegment<PlanGroupingMode>(
                              value: mode,
                              label: Text(mode.label),
                              tooltip: mode.description,
                            ),
                        ],
                        selected: {_groupingMode},
                        onSelectionChanged: (s) => setState(() {
                          _groupingMode = s.first;
                          _focusNodeId = null;
                          _selectedNodeId = null;
                          _selectedEdgeId = null;
                        }),
                      ),
                      Tooltip(
                        message:
                            'Niveau de détail sémantique (raccourci : Ctrl + molette)',
                        child: DropdownButtonHideUnderline(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: colors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: colors.outlineVariant),
                            ),
                            child: DropdownButton<PlanZoomDepth>(
                              key: const ValueKey('plan-depth-dropdown'),
                              value: effectiveZoomDepth,
                              isDense: true,
                              items: [
                                for (final d in PlanZoomDepth.values)
                                  if (d.depth >= minZoomDepth)
                                    DropdownMenuItem<PlanZoomDepth>(
                                      value: d,
                                      child: Text(
                                        d.label,
                                        style: theme.textTheme.labelMedium,
                                      ),
                                    ),
                              ],
                              onChanged: (d) {
                                if (d == null) return;
                                _setSemanticZoom(d);
                              },
                            ),
                          ),
                        ),
                      ),
                      if (graph.flows.isNotEmpty)
                        DropdownButtonHideUnderline(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: activeFlow != null
                                  ? colors.tertiaryContainer.withValues(
                                      alpha: 0.65,
                                    )
                                  : colors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: activeFlow != null
                                    ? colors.tertiary
                                    : colors.outlineVariant,
                              ),
                            ),
                            child: DropdownButton<String?>(
                              key: const ValueKey('plan-flow-dropdown'),
                              value: activeFlow?.id,
                              isDense: true,
                              hint: Text(
                                'Parcours (Flows)',
                                style: theme.textTheme.labelMedium,
                              ),
                              items: [
                                DropdownMenuItem<String?>(
                                  value: null,
                                  child: Text(
                                    'Aucun parcours',
                                    style: theme.textTheme.labelMedium,
                                  ),
                                ),
                                for (final flow in graph.flows)
                                  DropdownMenuItem<String?>(
                                    value: flow.id,
                                    child: Text(
                                      '${flow.kindLabel} · ${flow.title}',
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                              ],
                              onChanged: (id) => setState(() {
                                _activeFlowId = id;
                                if (id != null) {
                                  _selectedNodeId = null;
                                  _selectedEdgeId = null;
                                  _inspectorVisible = true;
                                }
                              }),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      FilterChip(
                        key: const ValueKey('plan-edges-toggle'),
                        label: const Text('Flux & Relations'),
                        selected: _showEdges,
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) => setState(() => _showEdges = v),
                      ),
                      FilterChip(
                        key: const ValueKey('plan-hide-empty-toggle'),
                        label: const Text('Masquer vides'),
                        selected: _hideEmptyContainers,
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) =>
                            setState(() => _hideEmptyContainers = v),
                      ),
                      const SizedBox(width: 4),
                      IconButton(
                        key: const ValueKey('plan-zoom-out-btn'),
                        tooltip: 'Dézoomer (-10 %)',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () => _stepVisualZoom(-0.10),
                        icon: const Icon(Icons.remove_rounded),
                      ),
                      Text(
                        '${(_zoomScale * 100).round()}%',
                        key: const ValueKey('plan-zoom-scale-label'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                      IconButton(
                        key: const ValueKey('plan-zoom-in-btn'),
                        tooltip: 'Zoomer (+10 %)',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () => _stepVisualZoom(0.10),
                        icon: const Icon(Icons.add_rounded),
                      ),
                      IconButton(
                        key: const ValueKey('plan-zoom-reset-btn'),
                        tooltip: 'Réinitialiser le zoom',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: _resetZoom,
                        icon: const Icon(Icons.center_focus_strong_outlined),
                      ),
                      IconButton(
                        key: const ValueKey('plan-toggle-inspector-btn'),
                        tooltip: _inspectorVisible
                            ? 'Masquer l’inspecteur'
                            : 'Afficher l’inspecteur',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () => setState(
                          () => _inspectorVisible = !_inspectorVisible,
                        ),
                        icon: Icon(
                          _inspectorVisible
                              ? Icons.dock_rounded
                              : Icons.info_outline_rounded,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Barre secondaire : Fil d'Ariane + Filtres rapides
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        key: const ValueKey('plan-breadcrumb-bar'),
                        children: [
                          for (var i = 0; i < breadcrumbs.length; i++) ...[
                            if (i > 0)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Icon(
                                  Icons.chevron_right_rounded,
                                  size: 16,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            InkWell(
                              key: ValueKey(
                                'plan-breadcrumb-${breadcrumbs[i].id}',
                              ),
                              borderRadius: BorderRadius.circular(6),
                              onTap: () =>
                                  _navigateToBreadcrumb(breadcrumbs[i]),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 3,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      planNodeIcon(breadcrumbs[i].kind),
                                      size: 14,
                                      color: i == breadcrumbs.length - 1
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      breadcrumbs[i].title,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            fontWeight:
                                                i == breadcrumbs.length - 1
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: i == breadcrumbs.length - 1
                                                ? colors.primary
                                                : colors.onSurface,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (catalog.domains.isNotEmpty)
                    SizedBox(
                      height: 30,
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String?>(
                          key: const ValueKey('plan-domain-filter'),
                          value: catalog.domains.any(
                            (d) => d.id == _filterDomainId,
                          )
                              ? _filterDomainId
                              : null,
                          isDense: true,
                          hint: Text(
                            'Tous domaines',
                            style: theme.textTheme.labelSmall,
                          ),
                          items: [
                            DropdownMenuItem<String?>(
                              value: null,
                              child: Text(
                                'Tous domaines',
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                            for (final d in catalog.domains)
                              DropdownMenuItem<String?>(
                                value: d.id,
                                child: Text(
                                  d.name,
                                  style: theme.textTheme.labelSmall,
                                ),
                              ),
                          ],
                          onChanged: (id) => setState(() {
                            _filterDomainId = id;
                            _focusNodeId = null;
                          }),
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  SizedBox(
                    height: 30,
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<CapabilityStrategicType?>(
                        key: const ValueKey('plan-strategic-filter'),
                        value: _filterStrategicType,
                        isDense: true,
                        hint: Text(
                          'Stratégie',
                          style: theme.textTheme.labelSmall,
                        ),
                        items: [
                          DropdownMenuItem<CapabilityStrategicType?>(
                            value: null,
                            child: Text(
                              'Tout type DDD',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                          for (final t in CapabilityStrategicType.values)
                            DropdownMenuItem<CapabilityStrategicType?>(
                              value: t,
                              child: Text(
                                t.label,
                                style: theme.textTheme.labelSmall,
                              ),
                            ),
                        ],
                        onChanged: (t) => setState(() {
                          _filterStrategicType = t;
                          _focusNodeId = null;
                        }),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 190,
                    height: 30,
                    child: TextField(
                      key: const ValueKey('plan-search-field'),
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      style: theme.textTheme.bodySmall,
                      decoration: InputDecoration(
                        hintText: 'Filtrer...',
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, size: 15),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                iconSize: 14,
                                padding: EdgeInsets.zero,
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _searchQuery = '');
                                },
                                icon: const Icon(Icons.clear_rounded),
                              )
                            : null,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Corps principal : Canevas poupées russes + Inspecteur latéral
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        _canvasViewportSize = constraints.biggest;
                        return PlanNestedCanvas(
                          key: _canvasKey,
                          graph: graph,
                          focusNode: focusNode,
                          zoomDepth: effectiveZoomDepth,
                          minZoomDepth: minZoomDepth,
                          transformationController: _transformCtrl,
                          selectedNodeId: selectedNode?.id,
                          selectedEdgeId: selectedEdge?.id,
                          activeFlow: activeFlow,
                          showEdges: _showEdges,
                          zoomScale: _zoomScale,
                          onZoomDepthChanged: (nextDepth) =>
                              setState(() => _zoomDepth = nextDepth),
                          onSelectNode: (node) => setState(() {
                            _selectedNodeId = node.id;
                            _selectedEdgeId = null;
                            _inspectorVisible = true;
                          }),
                          onSelectEdge: (edge) => setState(() {
                            _selectedEdgeId = edge.id;
                            _selectedNodeId = null;
                            _inspectorVisible = true;
                          }),
                          onDrillDownNode: _drillDownTo,
                        );
                      },
                    ),
                  ),
                  if (_inspectorVisible)
                    PlanInspectorPanel(
                      graph: graph,
                      focusNodeId: focusNode.id,
                      selectedNode: selectedNode,
                      selectedEdge: selectedEdge,
                      activeFlow: activeFlow,
                      onSelectNode: (node) => setState(() {
                        _selectedNodeId = node.id;
                        _selectedEdgeId = null;
                      }),
                      onDrillDownNode: _drillDownTo,
                      onOpenDesignTarget: (node) {
                        final target = node.designTarget;
                        if (target == null) return;
                        widget.onOpenDesignTarget?.call(target, node.domainId);
                      },
                      onClose: () => setState(() => _inspectorVisible = false),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
