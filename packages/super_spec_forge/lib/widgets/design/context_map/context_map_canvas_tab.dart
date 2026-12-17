/// Onglet « Context Map » de l'atelier d'urbanisme : graphe interactif Flutter
/// déplaçable/zoomable (Bounded Contexts colorés Core/Supporting/Generic,
/// Owner Team, compteurs APIs/Events, flèches courbes annotées des patterns DDD
/// et dépendances externes) + vue Matrice/Liste CRUD ([ContextMapCanvasTab]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_prism_scope.dart';
import 'capability_map_tab.dart' show strategicTypeColor;
import 'context_map_filter_bar.dart';

enum _ContextMapViewMode { matrix, canvas }

/// Couleur d'accent pour un niveau de criticité.
Color criticalityColor(
  ContextDependencyCriticality criticality,
  ColorScheme colors,
) => switch (criticality) {
  ContextDependencyCriticality.low => colors.outline,
  ContextDependencyCriticality.medium => colors.primary,
  ContextDependencyCriticality.high => Colors.deepOrange.shade700,
  ContextDependencyCriticality.critical => colors.error,
};

/// Onglet interactif Context Map (Graphe + Matrice Relations DDD & Dépendances).
class ContextMapCanvasTab extends StatefulWidget {
  /// Crée l'onglet Context Map.
  const ContextMapCanvasTab({
    required this.catalog,
    required this.onCatalogChanged,
    this.selectedBoundedContextId,
    this.onSelectBoundedContext,
    this.filters,
    this.filterDomainId,
    this.filterStrategicType,
    this.searchQuery = '',
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de persistance du catalogue mis à jour.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Bounded Context sélectionné.
  final String? selectedBoundedContextId;

  /// Callback lors d'une sélection sur le graphe.
  final ValueChanged<String?>? onSelectBoundedContext;

  /// Filtres transverses globaux.
  final ContextMapFilterState? filters;

  /// Filtre domaine optionnel.
  final String? filterDomainId;

  /// Filtre stratégique optionnel.
  final CapabilityStrategicType? filterStrategicType;

  /// Filtre texte.
  final String searchQuery;

  @override
  State<ContextMapCanvasTab> createState() => _ContextMapCanvasTabState();
}

class _ContextMapCanvasTabState extends State<ContextMapCanvasTab> {
  static const double _nodeWidth = 230;
  static const double _nodeHeight = 112;
  static const double _extNodeWidth = 190;
  static const double _extNodeHeight = 76;

  _ContextMapViewMode _mode = _ContextMapViewMode.matrix;
  final TransformationController _transformCtrl = TransformationController();
  final Map<String, Offset> _dragOffsets = <String, Offset>{};

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  ContextMapFilterState get _effectiveFilters =>
      widget.filters ??
      ContextMapFilterState(
        searchQuery: widget.searchQuery,
        domainId: widget.filterDomainId,
        strategicType: widget.filterStrategicType,
      );

  bool _matchesBcScope(BoundedContext bc, ContextMapFilterState f) {
    if (f.domainId != null &&
        f.domainId!.isNotEmpty &&
        bc.domainId != f.domainId) {
      return false;
    }
    if (f.boundedContextId != null &&
        f.boundedContextId!.isNotEmpty &&
        bc.id != f.boundedContextId) {
      return false;
    }
    if (f.strategicType != null && bc.strategicType != f.strategicType) {
      return false;
    }
    if (f.ownerTeam != null &&
        f.ownerTeam!.isNotEmpty &&
        bc.ownerTeam.trim().toLowerCase() !=
            f.ownerTeam!.trim().toLowerCase()) {
      return false;
    }
    return true;
  }

  List<BoundedContext> get _scopedBcs {
    final f = _effectiveFilters;
    return widget.catalog.boundedContexts
        .where((bc) => _matchesBcScope(bc, f))
        .toList();
  }

  List<BoundedContext> get _filteredBcs {
    final f = _effectiveFilters;
    final q = f.searchQuery.trim().toLowerCase();
    return _scopedBcs.where((bc) {
      if (q.isEmpty) return true;
      return bc.name.toLowerCase().contains(q) ||
          bc.code.toLowerCase().contains(q) ||
          bc.ownerTeam.toLowerCase().contains(q) ||
          bc.description.toLowerCase().contains(q);
    }).toList();
  }

  List<ContextMapRelation> _filteredRelations(Set<String> scopedBcIds) {
    final f = _effectiveFilters;
    final q = f.searchQuery.trim().toLowerCase();
    return widget.catalog.contextMapRelations.where((r) {
      if (f.relationType != null && r.relationType != f.relationType) {
        return false;
      }
      if (f.dependencyMode != null && r.dependencyMode != f.dependencyMode) {
        return false;
      }
      if (f.criticality != null && r.criticality != f.criticality) {
        return false;
      }
      if (f.onlyPendingModeration &&
          !widget.catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.contextMapRelation,
            r.id,
          )) {
        return false;
      }
      if (f.hasBoundedContextScopeFilter &&
          !scopedBcIds.contains(r.upstreamContextId) &&
          !scopedBcIds.contains(r.downstreamContextId)) {
        return false;
      }
      if (q.isEmpty) return true;
      final up = widget.catalog.boundedContextById(r.upstreamContextId);
      final down = widget.catalog.boundedContextById(r.downstreamContextId);
      bool matchesBc(BoundedContext? bc) =>
          bc != null &&
          (bc.name.toLowerCase().contains(q) ||
              bc.code.toLowerCase().contains(q) ||
              bc.ownerTeam.toLowerCase().contains(q));
      return matchesBc(up) ||
          matchesBc(down) ||
          r.relationType.label.toLowerCase().contains(q) ||
          r.relationType.shortCode.toLowerCase().contains(q) ||
          r.dependencyMode.label.toLowerCase().contains(q) ||
          r.protocol.toLowerCase().contains(q) ||
          r.description.toLowerCase().contains(q) ||
          r.consumedApis.any((a) => a.toLowerCase().contains(q)) ||
          r.consumedEvents.any((e) => e.toLowerCase().contains(q));
    }).toList();
  }

  List<ContextDependency> _filteredDependencies(Set<String> scopedBcIds) {
    final f = _effectiveFilters;
    final q = f.searchQuery.trim().toLowerCase();
    return widget.catalog.contextDependencies.where((d) {
      if (f.dependencyMode != null && d.mode != f.dependencyMode) {
        return false;
      }
      if (f.criticality != null && d.criticality != f.criticality) {
        return false;
      }
      if (f.onlyPendingModeration &&
          !widget.catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.contextDependency,
            d.id,
          )) {
        return false;
      }
      if (f.systemKind != null) {
        final svc = d.targetSystemId != null
            ? widget.catalog.serviceById(d.targetSystemId)
            : null;
        if (svc == null || svc.kind != f.systemKind) return false;
      }
      if (f.hasBoundedContextScopeFilter &&
          !scopedBcIds.contains(d.sourceContextId) &&
          (d.targetContextId == null ||
              !scopedBcIds.contains(d.targetContextId))) {
        return false;
      }
      if (q.isEmpty) return true;
      final src = widget.catalog.boundedContextById(d.sourceContextId);
      final targetBc = d.targetContextId != null
          ? widget.catalog.boundedContextById(d.targetContextId)
          : null;
      final targetSvc = d.targetSystemId != null
          ? widget.catalog.serviceById(d.targetSystemId)
          : null;
      return (src != null &&
              (src.name.toLowerCase().contains(q) ||
                  src.code.toLowerCase().contains(q) ||
                  src.ownerTeam.toLowerCase().contains(q))) ||
          (targetBc != null &&
              (targetBc.name.toLowerCase().contains(q) ||
                  targetBc.code.toLowerCase().contains(q))) ||
          (targetSvc != null &&
              (targetSvc.name.toLowerCase().contains(q) ||
                  targetSvc.serviceCode.toLowerCase().contains(q))) ||
          d.mode.label.toLowerCase().contains(q) ||
          d.protocol.toLowerCase().contains(q) ||
          d.contractOrEvent.toLowerCase().contains(q) ||
          d.description.toLowerCase().contains(q);
    }).toList();
  }

  Offset _positionForBc(BoundedContext bc, int index) {
    final live = _dragOffsets[bc.id];
    if (live != null) return live;
    if (bc.canvasX != null && bc.canvasY != null) {
      return Offset(bc.canvasX!, bc.canvasY!);
    }
    const cols = 3;
    final col = index % cols;
    final row = index ~/ cols;
    return Offset(60 + col * 320.0, 56 + row * 190.0);
  }

  Future<void> _autoLayout() async {
    final bcs = widget.catalog.boundedContexts;
    if (bcs.isEmpty) return;
    // Regrouper par classification stratégique (Core en haut, Supporting au milieu, Generic en bas)
    final bands = <CapabilityStrategicType, List<BoundedContext>>{
      CapabilityStrategicType.core: [],
      CapabilityStrategicType.supporting: [],
      CapabilityStrategicType.generic: [],
    };
    for (final bc in bcs) {
      bands[bc.strategicType]!.add(bc);
    }
    final positions = <String, Offset>{};
    var y = 48.0;
    for (final type in CapabilityStrategicType.values) {
      final list = bands[type]!;
      if (list.isEmpty) continue;
      for (var i = 0; i < list.length; i++) {
        positions[list[i].id] = Offset(60.0 + i * 320.0, y);
      }
      y += 200.0;
    }
    _dragOffsets.clear();
    _transformCtrl.value = Matrix4.identity();
    await widget.onCatalogChanged(
      widget.catalog.copyWith(
        boundedContexts: [
          for (final bc in bcs)
            bc.copyWith(
              canvasX: positions[bc.id]?.dx,
              canvasY: positions[bc.id]?.dy,
            ),
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _commitDragPosition(BoundedContext bc, Offset pos) async {
    final clamped = Offset(
      pos.dx.clamp(16.0, 2400.0),
      pos.dy.clamp(16.0, 1800.0),
    );
    _dragOffsets.remove(bc.id);
    await widget.onCatalogChanged(
      widget.catalog.copyWith(
        boundedContexts: [
          for (final item in widget.catalog.boundedContexts)
            if (item.id == bc.id)
              item.copyWith(canvasX: clamped.dx, canvasY: clamped.dy)
            else
              item,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _editRelation({ContextMapRelation? existing}) async {
    if (widget.catalog.boundedContexts.length < 2) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Déclarez au moins 2 Bounded Contexts pour créer une relation DDD.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    final result = await showDialog<ContextMapRelation>(
      context: context,
      builder: (_) => _DddRelationDialog(
        catalog: widget.catalog,
        existing: existing,
      ),
    );
    if (result == null) return;
    final list = List<ContextMapRelation>.from(
      widget.catalog.contextMapRelations,
    );
    final idx = list.indexWhere((r) => r.id == result.id);
    if (idx >= 0) {
      list[idx] = result;
    } else {
      list.add(result);
    }
    await widget.onCatalogChanged(
      widget.catalog.copyWith(
        contextMapRelations: list,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _deleteRelation(ContextMapRelation rel) async {
    await widget.onCatalogChanged(
      widget.catalog.copyWith(
        contextMapRelations: widget.catalog.contextMapRelations
            .where((r) => r.id != rel.id)
            .toList(),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _editDependency({ContextDependency? existing}) async {
    if (widget.catalog.boundedContexts.isEmpty) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Créez au moins un Bounded Context avant d’ajouter une dépendance.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }
    final result = await showDialog<ContextDependency>(
      context: context,
      builder: (_) => _ContextDependencyDialog(
        catalog: widget.catalog,
        existing: existing,
      ),
    );
    if (result == null) return;
    final list = List<ContextDependency>.from(
      widget.catalog.contextDependencies,
    );
    final idx = list.indexWhere((d) => d.id == result.id);
    if (idx >= 0) {
      list[idx] = result;
    } else {
      list.add(result);
    }
    await widget.onCatalogChanged(
      widget.catalog.copyWith(
        contextDependencies: list,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _deleteDependency(ContextDependency dep) async {
    await widget.onCatalogChanged(
      widget.catalog.copyWith(
        contextDependencies: widget.catalog.contextDependencies
            .where((d) => d.id != dep.id)
            .toList(),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final canEdit = prism.canEdit;
    final showDependencies =
        prism.infoLevel.isExpert ||
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
          notionId: ContextMapWizardNotions.contextMapDependencies,
        );
    final bcs = _filteredBcs;

    return Column(
      key: const ValueKey('context-map-canvas-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<_ContextMapViewMode>(
                key: const ValueKey('context-map-mode-toggle'),
                segments: const [
                  ButtonSegment(
                    value: _ContextMapViewMode.matrix,
                    icon: Icon(Icons.table_rows_outlined, size: 16),
                    label: Text('Relations & Dépendances'),
                  ),
                  ButtonSegment(
                    value: _ContextMapViewMode.canvas,
                    icon: Icon(Icons.hub_outlined, size: 16),
                    label: Text('Graphe interactif'),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (s) => setState(() => _mode = s.first),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (_mode == _ContextMapViewMode.canvas) ...[
                    if (canEdit)
                      OutlinedButton.icon(
                        key: const ValueKey('context-map-auto-layout-btn'),
                        onPressed: bcs.isEmpty ? null : _autoLayout,
                        icon: const Icon(
                          Icons.auto_fix_high_outlined,
                          size: 16,
                        ),
                        label: const Text('Auto-disposition'),
                      ),
                    IconButton(
                      tooltip: 'Réinitialiser le zoom',
                      onPressed: () =>
                          _transformCtrl.value = Matrix4.identity(),
                      icon: const Icon(
                        Icons.center_focus_strong_outlined,
                        size: 18,
                      ),
                    ),
                  ],
                  if (canEdit && showDependencies)
                    FilledButton.tonalIcon(
                      key: const ValueKey('context-map-add-dependency-btn'),
                      onPressed: () => _editDependency(),
                      icon: const Icon(Icons.link_rounded, size: 16),
                      label: const Text('Dépendance'),
                    ),
                  if (canEdit)
                    FilledButton.icon(
                      key: const ValueKey('context-map-add-relation-btn'),
                      onPressed: () => _editRelation(),
                      icon: const Icon(Icons.add_rounded, size: 17),
                      label: const Text('Relation DDD'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: _mode == _ContextMapViewMode.canvas
              ? _buildInteractiveCanvas(context, bcs, colors)
              : _buildMatrixView(context, bcs, colors),
        ),
      ],
    );
  }

  Widget _buildInteractiveCanvas(
    BuildContext context,
    List<BoundedContext> bcs,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final f = _effectiveFilters;
    final scopedIds = _scopedBcs.map((b) => b.id).toSet();
    final rels = _filteredRelations(scopedIds);
    final deps = _filteredDependencies(scopedIds);

    final hasEdgeFilter =
        f.relationType != null ||
        f.dependencyMode != null ||
        f.criticality != null ||
        f.systemKind != null;

    // Inclut les voisins reliés au BC focalisé et filtre par arêtes actives si demandé
    final List<BoundedContext> canvasBcs;
    if (f.boundedContextId != null && f.boundedContextId!.isNotEmpty) {
      final neighborIds = <String>{
        f.boundedContextId!,
        for (final r in rels) ...[r.upstreamContextId, r.downstreamContextId],
        for (final d in deps) ...[
          d.sourceContextId,
          if (d.targetContextId != null) d.targetContextId!,
        ],
      };
      canvasBcs = widget.catalog.boundedContexts
          .where((bc) => neighborIds.contains(bc.id))
          .toList();
    } else if (hasEdgeFilter) {
      final participatingIds = <String>{
        for (final r in rels) ...[r.upstreamContextId, r.downstreamContextId],
        for (final d in deps) ...[
          d.sourceContextId,
          if (d.targetContextId != null) d.targetContextId!,
        ],
      };
      canvasBcs = widget.catalog.boundedContexts
          .where((bc) => participatingIds.contains(bc.id))
          .toList();
    } else {
      canvasBcs = bcs;
    }

    if (canvasBcs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              Icon(Icons.account_tree_outlined, size: 42, color: colors.outline),
              Text(
                'Aucun Bounded Context à cartographier.',
                style: theme.textTheme.titleSmall,
              ),
              Text(
                'Créez des Bounded Contexts dans l’onglet dédié ou lancez « Synchroniser ».',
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

    final bcPositions = <String, Offset>{
      for (var i = 0; i < canvasBcs.length; i++)
        canvasBcs[i].id: _positionForBc(canvasBcs[i], i),
    };
    final visibleBcIds = bcPositions.keys.toSet();

    // Systèmes externes référencés par des dépendances filtrées
    final extIds = <String>{
      for (final dep in deps)
        if (visibleBcIds.contains(dep.sourceContextId) &&
            dep.targetSystemId != null &&
            dep.targetContextId == null)
          dep.targetSystemId!,
    }.toList();

    final maxBcY = bcPositions.values.fold<double>(
      160,
      (m, p) => math.max(m, p.dy + _nodeHeight),
    );
    final extPositions = <String, Offset>{
      for (var i = 0; i < extIds.length; i++)
        extIds[i]: Offset(60.0 + i * 240.0, maxBcY + 90.0),
    };

    final canvasWidth = math.max(
      1100.0,
      [
        ...bcPositions.values.map((p) => p.dx + _nodeWidth + 120),
        ...extPositions.values.map((p) => p.dx + _extNodeWidth + 120),
      ].fold<double>(1100.0, math.max),
    );
    final canvasHeight = math.max(
      680.0,
      [
        ...bcPositions.values.map((p) => p.dy + _nodeHeight + 120),
        ...extPositions.values.map((p) => p.dy + _extNodeHeight + 120),
      ].fold<double>(680.0, math.max),
    );

    final edges = <_CanvasEdge>[];
    for (final rel in rels) {
      final from = bcPositions[rel.upstreamContextId];
      final to = bcPositions[rel.downstreamContextId];
      if (from == null || to == null) continue;
      edges.add(
        _CanvasEdge(
          start: Offset(from.dx + _nodeWidth / 2, from.dy + _nodeHeight / 2),
          end: Offset(to.dx + _nodeWidth / 2, to.dy + _nodeHeight / 2),
          label:
              '${rel.relationType.shortCode} · ${rel.dependencyMode.shortLabel}',
          color: criticalityColor(rel.criticality, colors),
          isDashed: rel.dependencyMode == ContextDependencyMode.asyncEvent,
          isSymmetric: rel.relationType.isSymmetric,
        ),
      );
    }
    for (final dep in deps) {
      final from = bcPositions[dep.sourceContextId];
      if (from == null) continue;
      Offset? to;
      if (dep.targetContextId != null &&
          bcPositions.containsKey(dep.targetContextId)) {
        final p = bcPositions[dep.targetContextId]!;
        to = Offset(p.dx + _nodeWidth / 2, p.dy + _nodeHeight / 2);
      } else if (dep.targetSystemId != null &&
          extPositions.containsKey(dep.targetSystemId)) {
        final p = extPositions[dep.targetSystemId]!;
        to = Offset(p.dx + _extNodeWidth / 2, p.dy + _extNodeHeight / 2);
      }
      if (to == null) continue;
      edges.add(
        _CanvasEdge(
          start: Offset(from.dx + _nodeWidth / 2, from.dy + _nodeHeight / 2),
          end: to,
          label: dep.contractOrEvent.isNotEmpty
              ? '${dep.mode.shortLabel} · ${dep.contractOrEvent}'
              : dep.mode.label,
          color: colors.secondary,
          isDashed: dep.mode == ContextDependencyMode.asyncEvent,
          isSymmetric: false,
        ),
      );
    }

    return Stack(
      children: [
        InteractiveViewer(
          key: const ValueKey('context-map-interactive-viewer'),
          transformationController: _transformCtrl,
          constrained: false,
          minScale: 0.4,
          maxScale: 2.0,
          boundaryMargin: const EdgeInsets.all(160),
          child: SizedBox(
            width: canvasWidth,
            height: canvasHeight,
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _ContextMapEdgePainter(
                      edges: edges,
                      gridColor: colors.outlineVariant.withValues(alpha: 0.28),
                      labelBgColor: colors.surface,
                      labelTextColor: colors.onSurface,
                    ),
                  ),
                ),
                for (final bc in canvasBcs)
                  _buildDraggableBcNode(
                    context,
                    bc,
                    bcPositions[bc.id]!,
                    colors,
                  ),
                for (final extId in extIds)
                  _buildExternalNode(
                    context,
                    extId,
                    extPositions[extId]!,
                    colors,
                  ),
              ],
            ),
          ),
        ),
        // Légende flottante
        Positioned(
          left: 12,
          bottom: 12,
          child: Card(
            elevation: 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  for (final type in CapabilityStrategicType.values)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: strategicTypeColor(type, colors),
                            shape: BoxShape.circle,
                          ),
                        ),
                        Text(type.label, style: theme.textTheme.labelSmall),
                      ],
                    ),
                  Text(
                    SpecForgePrismScope.of(context).canEdit
                        ? 'Glisser les cartes pour disposer · Molette pour zoomer'
                        : 'Mode Lecteur · Molette pour zoomer',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDraggableBcNode(
    BuildContext context,
    BoundedContext bc,
    Offset pos,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final isExpert = prism.infoLevel.isExpert;
    final canEdit = prism.canEdit;
    final showTechCodes =
        !isLight &&
        (isExpert ||
            SpecForgePageVisibilityScope.isNotionVisible(
              context,
              descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
              notionId: ContextMapWizardNotions.technicalCodesAndIds,
            ));
    final accent = strategicTypeColor(bc.strategicType, colors);
    final selected = widget.selectedBoundedContextId == bc.id;
    final bcMod = widget.catalog.reverseSpecModeration.entryFor(
      ReverseSpecArtifactKind.boundedContext,
      bc.id,
    );
    final bcModStyle = moderationCardDecoration(bcMod, colors);
    return Positioned(
      left: pos.dx,
      top: pos.dy,
      width: _nodeWidth,
      height: _nodeHeight,
      child: GestureDetector(
        onTap: () => widget.onSelectBoundedContext?.call(bc.id),
        onPanUpdate: canEdit
            ? (details) {
                final current = _dragOffsets[bc.id] ?? pos;
                setState(() {
                  _dragOffsets[bc.id] = current + details.delta;
                });
              }
            : null,
        onPanEnd: canEdit
            ? (_) {
                final finalPos = _dragOffsets[bc.id];
                if (finalPos != null) {
                  _commitDragPosition(bc, finalPos);
                }
              }
            : null,
        child: Material(
          key: ValueKey('context-map-node-${bc.id}'),
          elevation: selected ? 4 : 1,
          color: bcModStyle.cardBg ?? colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: selected
                  ? accent
                  : (bcModStyle.cardBorder ?? accent.withValues(alpha: 0.65)),
              width: selected ? 2.5 : (bcModStyle.cardBorder != null ? 2.0 : 1.5),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        bc.strategicType.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (showTechCodes)
                      Expanded(
                        child: Tooltip(
                          message: bc.code,
                          child: Text(
                            bc.code,
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                Text(
                  bc.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Row(
                  children: [
                    Icon(
                      Icons.groups_outlined,
                      size: 13,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        bc.ownerTeam.isEmpty ? 'Sans équipe' : bc.ownerTeam,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                if (!isLight)
                  Text(
                    isExpert
                        ? '${bc.exposedApis.length} API · ${bc.publishedEvents.length} Ev. · (${pos.dx.round()},${pos.dy.round()})'
                        : '${bc.exposedApis.length} API · ${bc.publishedEvents.length} Event(s) · ${bc.systemIds.length} App.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildExternalNode(
    BuildContext context,
    String extId,
    Offset pos,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final svc = widget.catalog.serviceById(extId);
    return Positioned(
      left: pos.dx,
      top: pos.dy,
      width: _extNodeWidth,
      height: _extNodeHeight,
      child: Material(
        elevation: 1,
        color: colors.errorContainer.withValues(alpha: 0.35),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: colors.error.withValues(alpha: 0.6)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                svc?.kind.shortLabel ?? 'Système externe',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                svc?.name ?? extId,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMatrixView(
    BuildContext context,
    List<BoundedContext> bcs,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final prism = SpecForgePrismScope.of(context);
    final showDependencies =
        prism.infoLevel.isExpert ||
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.contextMapWizard,
          notionId: ContextMapWizardNotions.contextMapDependencies,
        );
    final scopedIds = _scopedBcs.map((b) => b.id).toSet();
    final rels = _filteredRelations(scopedIds);
    final deps = _filteredDependencies(scopedIds);

    return SingleChildScrollView(
      key: const ValueKey('context-map-matrix-view'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          Text(
            'Relations DDD (${rels.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          if (rels.isEmpty)
            Text(
              prism.canEdit
                  ? 'Aucune relation DDD déclarée. Cliquez sur « + Relation DDD » pour modéliser OHS/PL, ACL, Customer-Supplier, Shared Kernel…'
                  : 'Aucune relation DDD déclarée.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Column(
              spacing: 8,
              children: [
                for (final rel in rels)
                  PrismCardExpertScope(
                    toggleKey: ValueKey('prism-card-expert-rel-${rel.id}'),
                    builder: (cardCtx, expertToggle, isLocalExpert) {
                      final cardPrism = SpecForgePrismScope.of(cardCtx);
                      final cardIsLight = cardPrism.infoLevel.isLight;
                      final cardIsExpert = cardPrism.infoLevel.isExpert;
                      final cardCanEdit = cardPrism.canEdit;
                      final subtitleText = cardIsLight
                          ? '${rel.relationType.label} · ${rel.dependencyMode.shortLabel}'
                          : [
                              if (cardIsExpert) 'id: ${rel.id}',
                              rel.relationType.label,
                              rel.dependencyMode.label,
                              'Criticité : ${rel.criticality.label}',
                              if (rel.protocol.isNotEmpty) rel.protocol,
                              if (rel.consumedApis.isNotEmpty)
                                'APIs : ${rel.consumedApis.join(', ')}',
                              if (rel.consumedEvents.isNotEmpty)
                                'Events : ${rel.consumedEvents.join(', ')}',
                              if (rel.description.isNotEmpty) rel.description,
                            ].join(' · ');

                      final upstreamName =
                          widget.catalog
                              .boundedContextById(rel.upstreamContextId)
                              ?.name ??
                          rel.upstreamContextId;
                      final downstreamName =
                          widget.catalog
                              .boundedContextById(rel.downstreamContextId)
                              ?.name ??
                          rel.downstreamContextId;

                      final relMod = widget.catalog.reverseSpecModeration
                          .entryFor(
                            ReverseSpecArtifactKind.contextMapRelation,
                            rel.id,
                          );
                      final relModStyle = moderationCardDecoration(
                        relMod,
                        colors,
                      );

                      return Card(
                        key: ValueKey('ddd-relation-${rel.id}'),
                        elevation: 0,
                        margin: EdgeInsets.zero,
                        color: relModStyle.cardBg,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(
                            color:
                                relModStyle.cardBorder ?? colors.outlineVariant,
                            width: relModStyle.borderWidth,
                          ),
                        ),
                        child: ListTile(
                          leading: Tooltip(
                            key: ValueKey('ddd-relation-badge-tooltip-${rel.id}'),
                            waitDuration: const Duration(milliseconds: 250),
                            constraints: const BoxConstraints(maxWidth: 440),
                            message: _relationBadgeTooltip(
                              rel,
                              upstreamName: upstreamName,
                              downstreamName: downstreamName,
                            ),
                            child: Chip(
                              visualDensity: VisualDensity.compact,
                              label: Text(
                                rel.relationType.shortCode,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                          title: Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '$upstreamName '
                                '${rel.relationType.isSymmetric ? '↔' : '→'} '
                                '$downstreamName',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (relMod != null)
                                ReverseSpecModerationBadge(
                                  entry: relMod,
                                  showQuickApprove: cardCanEdit,
                                  onModerate: cardCanEdit
                                      ? (status, {reviewerNote}) async {
                                          final nextReg = widget
                                              .catalog
                                              .reverseSpecModeration
                                              .withStatus(
                                                kind: ReverseSpecArtifactKind
                                                    .contextMapRelation,
                                                artifactId: rel.id,
                                                status: status,
                                                reviewerNote: reviewerNote,
                                              );
                                          await widget.onCatalogChanged(
                                            widget.catalog.copyWith(
                                              reverseSpecModeration: nextReg,
                                              updatedAt: DateTime.now().toUtc(),
                                            ),
                                          );
                                        }
                                      : null,
                                ),
                            ],
                          ),
                          subtitle: Text(subtitleText),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              expertToggle,
                              if (cardCanEdit) ...[
                                IconButton(
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 18,
                                  ),
                                  onPressed: () =>
                                      _editRelation(existing: rel),
                                ),
                                IconButton(
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 18,
                                  ),
                                  onPressed: () => _deleteRelation(rel),
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          if (showDependencies) ...[
            const Divider(),
            Text(
              'Dépendances techniques & externes (${deps.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (deps.isEmpty)
              Text(
                'Aucune dépendance technique déclarée.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              Column(
                spacing: 8,
                children: [
                  for (final dep in deps)
                    PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-dep-${dep.id}'),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final cardIsLight = cardPrism.infoLevel.isLight;
                        final cardIsExpert = cardPrism.infoLevel.isExpert;
                        final cardCanEdit = cardPrism.canEdit;
                        final subtitleText = cardIsLight
                            ? 'Criticité : ${dep.criticality.label}'
                            : [
                                if (cardIsExpert) 'id: ${dep.id}',
                                'Criticité : ${dep.criticality.label}',
                                if (dep.protocol.isNotEmpty) dep.protocol,
                                if (dep.contractOrEvent.isNotEmpty)
                                  dep.contractOrEvent,
                                if (dep.description.isNotEmpty) dep.description,
                              ].join(' · ');

                        final sourceName =
                            widget.catalog
                                .boundedContextById(dep.sourceContextId)
                                ?.name ??
                            dep.sourceContextId;
                        final targetName = dep.targetSystemId != null
                            ? (widget.catalog
                                      .serviceById(dep.targetSystemId)
                                      ?.name ??
                                  dep.targetSystemId!)
                            : (widget.catalog
                                      .boundedContextById(dep.targetContextId)
                                      ?.name ??
                                  dep.targetContextId ??
                                  '');

                        final depMod = widget.catalog.reverseSpecModeration
                            .entryFor(
                              ReverseSpecArtifactKind.contextDependency,
                              dep.id,
                            );
                        final depModStyle = moderationCardDecoration(
                          depMod,
                          colors,
                        );

                        return Card(
                          key: ValueKey('context-dep-${dep.id}'),
                          elevation: 0,
                          margin: EdgeInsets.zero,
                          color: depModStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                            side: BorderSide(
                              color:
                                  depModStyle.cardBorder ??
                                  colors.outlineVariant,
                              width: depModStyle.borderWidth,
                            ),
                          ),
                          child: ListTile(
                            leading: Tooltip(
                              key: ValueKey('context-dep-badge-tooltip-${dep.id}'),
                              waitDuration: const Duration(milliseconds: 250),
                              constraints: const BoxConstraints(maxWidth: 440),
                              message: _dependencyBadgeTooltip(
                                dep,
                                sourceName: sourceName,
                                targetName: targetName,
                              ),
                              child: Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(dep.mode.shortLabel),
                              ),
                            ),
                            title: Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  '$sourceName → $targetName',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (depMod != null)
                                  ReverseSpecModerationBadge(
                                    entry: depMod,
                                    showQuickApprove: cardCanEdit,
                                    onModerate: cardCanEdit
                                        ? (status, {reviewerNote}) async {
                                            final nextReg = widget
                                                .catalog
                                                .reverseSpecModeration
                                                .withStatus(
                                                  kind: ReverseSpecArtifactKind
                                                      .contextDependency,
                                                  artifactId: dep.id,
                                                  status: status,
                                                  reviewerNote: reviewerNote,
                                                );
                                            await widget.onCatalogChanged(
                                              widget.catalog.copyWith(
                                                reverseSpecModeration: nextReg,
                                                updatedAt:
                                                    DateTime.now().toUtc(),
                                              ),
                                            );
                                          }
                                        : null,
                                  ),
                              ],
                            ),
                            subtitle: Text(subtitleText),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                expertToggle,
                                if (cardCanEdit) ...[
                                  IconButton(
                                    icon: const Icon(
                                      Icons.edit_outlined,
                                      size: 18,
                                    ),
                                    onPressed: () =>
                                        _editDependency(existing: dep),
                                  ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 18,
                                    ),
                                    onPressed: () => _deleteDependency(dep),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  String _relationBadgeTooltip(
    ContextMapRelation rel, {
    required String upstreamName,
    required String downstreamName,
  }) {
    final type = rel.relationType;
    final directionHint = type.isSymmetric
        ? 'Relation symétrique (↔) entre « $upstreamName » et « $downstreamName ».'
        : 'U (Upstream / fournisseur) : « $upstreamName » → D (Downstream / consommateur) : « $downstreamName ».';
    return '${type.shortCode} — ${type.label}\n${type.description}\n$directionHint';
  }

  String _dependencyBadgeTooltip(
    ContextDependency dep, {
    required String sourceName,
    required String targetName,
  }) {
    final modeHint = switch (dep.mode) {
      ContextDependencyMode.syncApi =>
        'Appel API synchrone en temps réel (REST, GraphQL, gRPC ou SOAP).',
      ContextDependencyMode.asyncEvent =>
        'Échange asynchrone découplé par événements ou messages (Kafka, RabbitMQ, Pub/Sub…).',
      ContextDependencyMode.sharedDatabase =>
        'Couplage fort par accès direct à une base de données partagée.',
      ContextDependencyMode.batchFile =>
        'Échange différé par traitement batch, fichier plat ou flux ETL.',
      ContextDependencyMode.librarySdk =>
        'Couplage à la compilation via une bibliothèque, un package ou un SDK partagé.',
    };
    return '${dep.mode.shortLabel} — ${dep.mode.label}\n$modeHint\nDe « $sourceName » vers « $targetName » (criticité : ${dep.criticality.label}).';
  }
}

class _CanvasEdge {
  const _CanvasEdge({
    required this.start,
    required this.end,
    required this.label,
    required this.color,
    required this.isDashed,
    required this.isSymmetric,
  });

  final Offset start;
  final Offset end;
  final String label;
  final Color color;
  final bool isDashed;
  final bool isSymmetric;
}

class _ContextMapEdgePainter extends CustomPainter {
  const _ContextMapEdgePainter({
    required this.edges,
    required this.gridColor,
    required this.labelBgColor,
    required this.labelTextColor,
  });

  final List<_CanvasEdge> edges;
  final Color gridColor;
  final Color labelBgColor;
  final Color labelTextColor;

  @override
  void paint(Canvas canvas, Size size) {
    // Grille légère
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    const step = 32.0;
    for (var x = 0.0; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (var y = 0.0; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    for (final edge in edges) {
      final paint = Paint()
        ..color = edge.color
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke;

      final mid = Offset(
        (edge.start.dx + edge.end.dx) / 2,
        (edge.start.dy + edge.end.dy) / 2 - 24,
      );
      final path = Path()
        ..moveTo(edge.start.dx, edge.start.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, edge.end.dx, edge.end.dy);

      if (edge.isDashed) {
        _drawDashedPath(canvas, path, paint);
      } else {
        canvas.drawPath(path, paint);
      }

      // Flèche au point milieu
      final angle = math.atan2(
        edge.end.dy - edge.start.dy,
        edge.end.dx - edge.start.dx,
      );
      final labelCenter = Offset(
        0.25 * edge.start.dx + 0.5 * mid.dx + 0.25 * edge.end.dx,
        0.25 * edge.start.dy + 0.5 * mid.dy + 0.25 * edge.end.dy,
      );
      if (!edge.isSymmetric) {
        final arrowTip = Offset(
          labelCenter.dx + math.cos(angle) * 24,
          labelCenter.dy + math.sin(angle) * 24,
        );
        _drawArrowHead(canvas, arrowTip, angle, edge.color);
      }

      // Pastille de libellé
      final tp = TextPainter(
        text: TextSpan(
          text: edge.label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: labelTextColor,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 180);

      final rect = Rect.fromCenter(
        center: labelCenter,
        width: tp.width + 12,
        height: tp.height + 6,
      );
      final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(6));
      canvas.drawRRect(rrect, Paint()..color = labelBgColor);
      canvas.drawRRect(
        rrect,
        Paint()
          ..color = edge.color.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1,
      );
      tp.paint(canvas, Offset(rect.left + 6, rect.top + 3));
    }
  }

  void _drawArrowHead(Canvas canvas, Offset tip, double angle, Color color) {
    const len = 9.0;
    const spread = 0.45;
    final p1 = Offset(
      tip.dx - len * math.cos(angle - spread),
      tip.dy - len * math.sin(angle - spread),
    );
    final p2 = Offset(
      tip.dx - len * math.cos(angle + spread),
      tip.dy - len * math.sin(angle + spread),
    );
    final path = Path()
      ..moveTo(tip.dx, tip.dy)
      ..lineTo(p1.dx, p1.dy)
      ..lineTo(p2.dx, p2.dy)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint) {
    for (final metric in path.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = math.min(dist + 8.0, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += 14.0;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _ContextMapEdgePainter oldDelegate) =>
      oldDelegate.edges != edges ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.labelBgColor != labelBgColor;
}

class _DddRelationDialog extends StatefulWidget {
  const _DddRelationDialog({required this.catalog, this.existing});

  final DomainCatalog catalog;
  final ContextMapRelation? existing;

  @override
  State<_DddRelationDialog> createState() => _DddRelationDialogState();
}

class _DddRelationDialogState extends State<_DddRelationDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _upstreamId;
  late String _downstreamId;
  late DddRelationType _relationType;
  late ContextDependencyMode _mode;
  late ContextDependencyCriticality _criticality;
  late final TextEditingController _protocolCtrl;
  late final TextEditingController _apisCtrl;
  late final TextEditingController _eventsCtrl;
  late final TextEditingController _descCtrl;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    final bcs = widget.catalog.boundedContexts;
    _upstreamId = ex?.upstreamContextId ?? bcs.first.id;
    _downstreamId =
        ex?.downstreamContextId ?? (bcs.length > 1 ? bcs[1].id : bcs.first.id);
    _relationType = ex?.relationType ?? DddRelationType.ohsPublishedLanguage;
    _mode = ex?.dependencyMode ?? ContextDependencyMode.syncApi;
    _criticality = ex?.criticality ?? ContextDependencyCriticality.medium;
    _protocolCtrl = TextEditingController(text: ex?.protocol ?? '');
    _apisCtrl = TextEditingController(text: ex?.consumedApis.join(', ') ?? '');
    _eventsCtrl = TextEditingController(
      text: ex?.consumedEvents.join(', ') ?? '',
    );
    _descCtrl = TextEditingController(text: ex?.description ?? '');
  }

  @override
  void dispose() {
    _protocolCtrl.dispose();
    _apisCtrl.dispose();
    _eventsCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bcs = widget.catalog.boundedContexts;
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle relation DDD'
            : 'Modifier la relation DDD',
      ),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                DropdownButtonFormField<String>(
                  key: const ValueKey('ddd-rel-upstream-field'),
                  isExpanded: true,
                  initialValue: _upstreamId,
                  decoration: const InputDecoration(
                    labelText: 'Bounded Context Upstream (Fournisseur) *',
                  ),
                  items: [
                    for (final bc in bcs)
                      DropdownMenuItem(value: bc.id, child: Text(bc.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _upstreamId = v);
                  },
                ),
                DropdownButtonFormField<String>(
                  key: const ValueKey('ddd-rel-downstream-field'),
                  isExpanded: true,
                  initialValue: _downstreamId,
                  decoration: const InputDecoration(
                    labelText: 'Bounded Context Downstream (Consommateur) *',
                  ),
                  items: [
                    for (final bc in bcs)
                      DropdownMenuItem(value: bc.id, child: Text(bc.name)),
                  ],
                  validator: (v) => v == _upstreamId
                      ? 'Choisissez un contexte distinct de l’Upstream.'
                      : null,
                  onChanged: (v) {
                    if (v != null) setState(() => _downstreamId = v);
                  },
                ),
                DropdownButtonFormField<DddRelationType>(
                  key: const ValueKey('ddd-rel-type-field'),
                  isExpanded: true,
                  initialValue: _relationType,
                  decoration: const InputDecoration(
                    labelText: 'Pattern stratégique DDD *',
                  ),
                  items: [
                    for (final t in DddRelationType.values)
                      DropdownMenuItem(
                        value: t,
                        child: Text('${t.shortCode} — ${t.label}'),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _relationType = v);
                  },
                ),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<ContextDependencyMode>(
                        isExpanded: true,
                        initialValue: _mode,
                        decoration: const InputDecoration(labelText: 'Mode'),
                        items: [
                          for (final m in ContextDependencyMode.values)
                            DropdownMenuItem(value: m, child: Text(m.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _mode = v);
                        },
                      ),
                    ),
                    Expanded(
                      child:
                          DropdownButtonFormField<ContextDependencyCriticality>(
                            isExpanded: true,
                            initialValue: _criticality,
                            decoration: const InputDecoration(
                              labelText: 'Criticité',
                            ),
                            items: [
                              for (final c
                                  in ContextDependencyCriticality.values)
                                DropdownMenuItem(
                                  value: c,
                                  child: Text(c.label),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _criticality = v);
                            },
                          ),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _protocolCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Protocole / Transport',
                    hintText: 'Ex. REST / HTTPS, Kafka / AsyncAPI',
                  ),
                ),
                TextFormField(
                  controller: _apisCtrl,
                  decoration: const InputDecoration(
                    labelText: 'APIs consommées (séparées par virgule)',
                  ),
                ),
                TextFormField(
                  controller: _eventsCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Events consommés (séparés par virgule)',
                  ),
                ),
                TextFormField(
                  controller: _descCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ddd-rel-save-btn'),
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              ContextMapRelation(
                id: widget.existing?.id ?? 'rel_${shortid.generate()}',
                upstreamContextId: _upstreamId,
                downstreamContextId: _downstreamId,
                relationType: _relationType,
                dependencyMode: _mode,
                criticality: _criticality,
                protocol: _protocolCtrl.text.trim(),
                description: _descCtrl.text.trim(),
                consumedApis: _apisCtrl.text
                    .split(',')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList(),
                consumedEvents: _eventsCtrl.text
                    .split(',')
                    .map((s) => s.trim())
                    .where((s) => s.isNotEmpty)
                    .toList(),
                notes: widget.existing?.notes ?? '',
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _ContextDependencyDialog extends StatefulWidget {
  const _ContextDependencyDialog({required this.catalog, this.existing});

  final DomainCatalog catalog;
  final ContextDependency? existing;

  @override
  State<_ContextDependencyDialog> createState() =>
      _ContextDependencyDialogState();
}

class _ContextDependencyDialogState extends State<_ContextDependencyDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _sourceContextId;
  String? _targetContextId;
  String? _targetSystemId;
  late ContextDependencyMode _mode;
  late ContextDependencyCriticality _criticality;
  late final TextEditingController _protocolCtrl;
  late final TextEditingController _contractCtrl;
  late final TextEditingController _descCtrl;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _sourceContextId =
        ex?.sourceContextId ?? widget.catalog.boundedContexts.first.id;
    _targetContextId = ex?.targetContextId;
    _targetSystemId = ex?.targetSystemId;
    _mode = ex?.mode ?? ContextDependencyMode.syncApi;
    _criticality = ex?.criticality ?? ContextDependencyCriticality.medium;
    _protocolCtrl = TextEditingController(text: ex?.protocol ?? '');
    _contractCtrl = TextEditingController(text: ex?.contractOrEvent ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
  }

  @override
  void dispose() {
    _protocolCtrl.dispose();
    _contractCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bcs = widget.catalog.boundedContexts;
    final services = widget.catalog.microservices;
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle dépendance'
            : 'Modifier la dépendance',
      ),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 12,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: _sourceContextId,
                  decoration: const InputDecoration(
                    labelText: 'Bounded Context source *',
                  ),
                  items: [
                    for (final bc in bcs)
                      DropdownMenuItem(value: bc.id, child: Text(bc.name)),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _sourceContextId = v);
                  },
                ),
                DropdownButtonFormField<String?>(
                  initialValue: bcs.any((b) => b.id == _targetContextId)
                      ? _targetContextId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Bounded Context cible (optionnel)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Aucun'),
                    ),
                    for (final bc in bcs)
                      if (bc.id != _sourceContextId)
                        DropdownMenuItem<String?>(
                          value: bc.id,
                          child: Text(bc.name),
                        ),
                  ],
                  onChanged: (v) => setState(() => _targetContextId = v),
                ),
                DropdownButtonFormField<String?>(
                  initialValue: services.any((s) => s.id == _targetSystemId)
                      ? _targetSystemId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Applicatif / Système externe cible (optionnel)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Aucun'),
                    ),
                    for (final s in services)
                      DropdownMenuItem<String?>(
                        value: s.id,
                        child: Text('${s.name} (${s.kind.shortLabel})'),
                      ),
                  ],
                  validator: (_) =>
                      (_targetContextId == null && _targetSystemId == null)
                          ? 'Sélectionnez un Bounded Context ou un système cible.'
                          : null,
                  onChanged: (v) => setState(() => _targetSystemId = v),
                ),
                Row(
                  spacing: 12,
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<ContextDependencyMode>(
                        isExpanded: true,
                        initialValue: _mode,
                        decoration: const InputDecoration(labelText: 'Mode'),
                        items: [
                          for (final m in ContextDependencyMode.values)
                            DropdownMenuItem(value: m, child: Text(m.label)),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _mode = v);
                        },
                      ),
                    ),
                    Expanded(
                      child:
                          DropdownButtonFormField<ContextDependencyCriticality>(
                            isExpanded: true,
                            initialValue: _criticality,
                            decoration: const InputDecoration(
                              labelText: 'Criticité',
                            ),
                            items: [
                              for (final c
                                  in ContextDependencyCriticality.values)
                                DropdownMenuItem(
                                  value: c,
                                  child: Text(c.label),
                                ),
                            ],
                            onChanged: (v) {
                              if (v != null) setState(() => _criticality = v);
                            },
                          ),
                    ),
                  ],
                ),
                TextFormField(
                  controller: _protocolCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Protocole',
                    hintText: 'Ex. REST / HTTPS, Kafka, SQL',
                  ),
                ),
                TextFormField(
                  controller: _contractCtrl,
                  decoration: const InputDecoration(
                    labelText: 'API / Event / Contrat échangé',
                    hintText: 'Ex. Stripe PaymentIntents API',
                  ),
                ),
                TextFormField(
                  controller: _descCtrl,
                  minLines: 2,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.of(context).pop(
              ContextDependency(
                id: widget.existing?.id ?? 'dep_${shortid.generate()}',
                sourceContextId: _sourceContextId,
                targetContextId: _targetContextId,
                targetSystemId: _targetSystemId,
                mode: _mode,
                criticality: _criticality,
                protocol: _protocolCtrl.text.trim(),
                contractOrEvent: _contractCtrl.text.trim(),
                description: _descCtrl.text.trim(),
                linkedOutboundCallId: widget.existing?.linkedOutboundCallId,
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
