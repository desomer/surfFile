/// Onglet « Context Map » de l'atelier d'urbanisme : graphe interactif Flutter
/// déplaçable/zoomable (Bounded Contexts colorés Core/Supporting/Generic,
/// Owner Team, compteurs APIs/Events, flèches courbes annotées des patterns DDD
/// et dépendances externes) + vues dédiées Relations DDD & Dépendances CRUD
/// ([ContextMapCanvasTab]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../ai/context_map_ai.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../../services/context_map_auto_layout.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_glass.dart';
import '../../spec_forge_prism_scope.dart';
import 'capability_map_tab.dart' show strategicTypeColor;
import 'context_map_filter_bar.dart';
import 'context_map_wizard_stepper.dart' show ContextMapFocusToggleButton;

enum _ContextMapViewMode { relations, dependencies, canvas }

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
    this.onOpenInPlan,
    this.filters,
    this.filterDomainId,
    this.filterStrategicType,
    this.searchQuery = '',
    this.focusedKeys = const <String>{},
    this.onToggleFocusItem,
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

  /// Raccourci vers la vue « Plan » pré-filtrée sur le périmètre courant.
  final void Function({
    String? domainId,
    String? boundedContextId,
    String? searchQuery,
  })?
  onOpenInPlan;

  /// Filtres transverses globaux.
  final ContextMapFilterState? filters;

  /// Clés (`focusKey`) des éléments ciblés dans le focus prioritaire IA.
  final Set<String> focusedKeys;

  /// Callback basculant l'inclusion d'un élément dans le focus prioritaire IA.
  final ValueChanged<ContextMapFocusItem>? onToggleFocusItem;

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

  _ContextMapViewMode _mode = _ContextMapViewMode.relations;
  final TransformationController _transformCtrl = TransformationController();
  final Map<String, Offset> _dragOffsets = <String, Offset>{};
  final Map<String, Offset> _extDragOffsets = <String, Offset>{};
  ContextMapLayoutResult? _transientLayout;

  @override
  void initState() {
    super.initState();
    if (_mode == _ContextMapViewMode.canvas) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _triggerAutoLayoutOnDisplay(
          canEdit: SpecForgePrismScope.of(context).canEdit,
        );
      });
    }
  }

  @override
  void didUpdateWidget(covariant ContextMapCanvasTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.catalog != oldWidget.catalog &&
        _mode == _ContextMapViewMode.canvas &&
        _transientLayout != null &&
        !SpecForgePrismScope.of(context).canEdit) {
      _transientLayout = _computeAutoLayoutResult();
    }
  }

  @override
  void dispose() {
    _transformCtrl.dispose();
    super.dispose();
  }

  ContextMapFilterState get _effectiveFilters =>
      widget.filters ??
      ContextMapFilterState(
        searchQuery: widget.searchQuery,
        domainIds:
            widget.filterDomainId != null && widget.filterDomainId!.isNotEmpty
            ? <String>{widget.filterDomainId!}
            : const <String>{},
        strategicTypes: widget.filterStrategicType != null
            ? <CapabilityStrategicType>{widget.filterStrategicType!}
            : const <CapabilityStrategicType>{},
      );

  bool _matchesBcScope(BoundedContext bc, ContextMapFilterState f) {
    if (f.domainIds.isNotEmpty && !f.domainIds.contains(bc.domainId)) {
      return false;
    }
    if (f.boundedContextIds.isNotEmpty &&
        !f.boundedContextIds.contains(bc.id)) {
      return false;
    }
    if (f.strategicTypes.isNotEmpty &&
        !f.strategicTypes.contains(bc.strategicType)) {
      return false;
    }
    if (!f.matchesOwnerTeam(bc.ownerTeam)) {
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
      if (f.relationTypes.isNotEmpty &&
          !f.relationTypes.contains(r.relationType)) {
        return false;
      }
      if (f.dependencyModes.isNotEmpty &&
          !f.dependencyModes.contains(r.dependencyMode)) {
        return false;
      }
      if (f.criticalities.isNotEmpty &&
          !f.criticalities.contains(r.criticality)) {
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
      if (f.dependencyModes.isNotEmpty && !f.dependencyModes.contains(d.mode)) {
        return false;
      }
      if (f.criticalities.isNotEmpty &&
          !f.criticalities.contains(d.criticality)) {
        return false;
      }
      if (f.onlyPendingModeration &&
          !widget.catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.contextDependency,
            d.id,
          )) {
        return false;
      }
      if (f.systemKinds.isNotEmpty) {
        final svc = d.targetSystemId != null
            ? widget.catalog.serviceById(d.targetSystemId)
            : null;
        if (svc == null || !f.systemKinds.contains(svc.kind)) return false;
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
    final transient = _transientLayout?.bcPositions[bc.id];
    if (transient != null) return transient;
    if (bc.canvasX != null && bc.canvasY != null) {
      return Offset(bc.canvasX!, bc.canvasY!);
    }
    const cols = 3;
    final col = index % cols;
    final row = index ~/ cols;
    return Offset(60 + col * 320.0, 56 + row * 190.0);
  }

  Offset _positionForExt(String extId, int index, double defaultY) {
    final live = _extDragOffsets[extId];
    if (live != null) return live;
    final transient = _transientLayout?.extPositions[extId];
    if (transient != null) return transient;
    final svc = widget.catalog.serviceById(extId);
    if (svc != null && svc.canvasX != null && svc.canvasY != null) {
      return Offset(svc.canvasX!, svc.canvasY!);
    }
    return Offset(60.0 + index * 240.0, defaultY);
  }

  ContextMapLayoutResult _computeAutoLayoutResult() {
    final bcs = widget.catalog.boundedContexts;
    final extIds = <String>{
      for (final dep in widget.catalog.contextDependencies)
        if (dep.targetSystemId != null && dep.targetContextId == null)
          dep.targetSystemId!,
    }.toList();

    return ContextMapAutoLayout.compute(
      boundedContexts: bcs,
      externalSystemIds: extIds,
      relations: widget.catalog.contextMapRelations,
      dependencies: widget.catalog.contextDependencies,
      bcWidth: _nodeWidth,
      bcHeight: _nodeHeight,
      extWidth: _extNodeWidth,
      extHeight: _extNodeHeight,
    );
  }

  void _triggerAutoLayoutOnDisplay({required bool canEdit}) {
    if (widget.catalog.boundedContexts.isEmpty) return;
    if (canEdit) {
      _autoLayout();
    } else {
      final layout = _computeAutoLayoutResult();
      setState(() {
        _dragOffsets.clear();
        _extDragOffsets.clear();
        _transientLayout = layout;
        _transformCtrl.value = Matrix4.identity();
      });
    }
  }

  Future<void> _autoLayout() async {
    final bcs = widget.catalog.boundedContexts;
    if (bcs.isEmpty) return;
    final layout = _computeAutoLayoutResult();

    _dragOffsets.clear();
    _extDragOffsets.clear();
    _transientLayout = layout;
    _transformCtrl.value = Matrix4.identity();

    final changed =
        bcs.any((bc) {
          final target = layout.bcPositions[bc.id];
          return target != null &&
              (bc.canvasX != target.dx || bc.canvasY != target.dy);
        }) ||
        widget.catalog.microservices.any((svc) {
          final target = layout.extPositions[svc.id];
          if (target != null) {
            return svc.canvasX != target.dx || svc.canvasY != target.dy;
          }
          return svc.canvasX != null || svc.canvasY != null;
        });

    if (!changed) {
      if (mounted) {
        setState(() => _transientLayout = null);
      }
      return;
    }

    try {
      await widget.onCatalogChanged(
        widget.catalog.copyWith(
          boundedContexts: [
            for (final bc in bcs)
              bc.copyWith(
                canvasX: layout.bcPositions[bc.id]?.dx,
                canvasY: layout.bcPositions[bc.id]?.dy,
              ),
          ],
          microservices: [
            for (final svc in widget.catalog.microservices)
              if (layout.extPositions.containsKey(svc.id))
                svc.copyWith(
                  canvasX: layout.extPositions[svc.id]!.dx,
                  canvasY: layout.extPositions[svc.id]!.dy,
                )
              else if (svc.canvasX != null || svc.canvasY != null)
                svc.copyWith(clearCanvasPosition: true)
              else
                svc,
          ],
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    } finally {
      if (_transientLayout == layout) {
        if (mounted) {
          setState(() => _transientLayout = null);
        } else {
          _transientLayout = null;
        }
      }
    }
  }

  Future<void> _commitDragPosition(BoundedContext bc, Offset pos) async {
    final clamped = Offset(
      pos.dx.clamp(16.0, 10000.0),
      pos.dy.clamp(16.0, 6000.0),
    );
    try {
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
    } finally {
      if (_dragOffsets[bc.id] == pos) {
        if (mounted) {
          setState(() => _dragOffsets.remove(bc.id));
        } else {
          _dragOffsets.remove(bc.id);
        }
      }
    }
  }

  Future<void> _commitExtDragPosition(String extId, Offset pos) async {
    final clamped = Offset(
      pos.dx.clamp(16.0, 10000.0),
      pos.dy.clamp(16.0, 6000.0),
    );
    final hasSvc = widget.catalog.microservices.any((m) => m.id == extId);
    if (!hasSvc) {
      if (mounted) {
        setState(() => _extDragOffsets[extId] = clamped);
      } else {
        _extDragOffsets[extId] = clamped;
      }
      return;
    }
    try {
      await widget.onCatalogChanged(
        widget.catalog.copyWith(
          microservices: [
            for (final item in widget.catalog.microservices)
              if (item.id == extId)
                item.copyWith(canvasX: clamped.dx, canvasY: clamped.dy)
              else
                item,
          ],
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    } finally {
      if (_extDragOffsets[extId] == pos) {
        if (mounted) {
          setState(() => _extDragOffsets.remove(extId));
        } else {
          _extDragOffsets.remove(extId);
        }
      }
    }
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
    final activeMode =
        (!showDependencies && _mode == _ContextMapViewMode.dependencies)
        ? _ContextMapViewMode.relations
        : _mode;
    final bcs = _filteredBcs;
    final scopedIds = _scopedBcs.map((b) => b.id).toSet();
    final rels = _filteredRelations(scopedIds);
    final deps = _filteredDependencies(scopedIds);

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
                segments: [
                  ButtonSegment(
                    value: _ContextMapViewMode.relations,
                    icon: const Icon(Icons.table_rows_outlined, size: 16),
                    label: Text(
                      'Relations DDD (${rels.length})',
                      key: const ValueKey('context-map-mode-relations-label'),
                    ),
                  ),
                  if (showDependencies)
                    ButtonSegment(
                      value: _ContextMapViewMode.dependencies,
                      icon: const Icon(Icons.link_rounded, size: 16),
                      label: Text(
                        'Dépendances (${deps.length})',
                        key: const ValueKey(
                          'context-map-mode-dependencies-label',
                        ),
                      ),
                    ),
                  const ButtonSegment(
                    value: _ContextMapViewMode.canvas,
                    icon: Icon(Icons.hub_outlined, size: 16),
                    label: Text(
                      'Graphe interactif',
                      key: ValueKey('context-map-mode-canvas-label'),
                    ),
                  ),
                ],
                selected: {activeMode},
                onSelectionChanged: (s) {
                  final nextMode = s.first;
                  if (nextMode == _mode) return;
                  setState(() {
                    _mode = nextMode;
                    if (nextMode != _ContextMapViewMode.canvas) {
                      _transientLayout = null;
                    }
                  });
                  if (nextMode == _ContextMapViewMode.canvas) {
                    _triggerAutoLayoutOnDisplay(canEdit: canEdit);
                  }
                },
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (widget.onOpenInPlan != null)
                    OutlinedButton.icon(
                      key: const ValueKey('context-map-open-plan-btn'),
                      onPressed: () {
                        final f = _effectiveFilters;
                        widget.onOpenInPlan!(
                          domainId: f.singleDomainId,
                          boundedContextId:
                              widget.selectedBoundedContextId ??
                              f.singleBoundedContextId,
                        );
                      },
                      icon: const Icon(Icons.layers_outlined, size: 16),
                      label: const Text('Explorer dans le Plan SI'),
                    ),
                  if (activeMode == _ContextMapViewMode.canvas) ...[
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
                    activeMode == _ContextMapViewMode.dependencies
                        ? FilledButton.icon(
                            key: const ValueKey('context-map-add-dependency-btn'),
                            onPressed: () => _editDependency(),
                            icon: const Icon(Icons.link_rounded, size: 16),
                            label: const Text('Dépendance'),
                          )
                        : FilledButton.tonalIcon(
                            key: const ValueKey('context-map-add-dependency-btn'),
                            onPressed: () => _editDependency(),
                            icon: const Icon(Icons.link_rounded, size: 16),
                            label: const Text('Dépendance'),
                          ),
                  if (canEdit)
                    activeMode == _ContextMapViewMode.dependencies
                        ? FilledButton.tonalIcon(
                            key: const ValueKey('context-map-add-relation-btn'),
                            onPressed: () => _editRelation(),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('Relation DDD'),
                          )
                        : FilledButton.icon(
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
          child: switch (activeMode) {
            _ContextMapViewMode.canvas => _buildInteractiveCanvas(
              context,
              bcs,
              colors,
            ),
            _ContextMapViewMode.dependencies => _buildDependenciesView(
              context,
              colors,
              deps,
            ),
            _ContextMapViewMode.relations => _buildRelationsView(
              context,
              colors,
              rels,
            ),
          },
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
        f.relationTypes.isNotEmpty ||
        f.dependencyModes.isNotEmpty ||
        f.criticalities.isNotEmpty ||
        f.systemKinds.isNotEmpty;

    // Inclut les voisins reliés aux BC focalisés et filtre par arêtes actives si demandé
    final List<BoundedContext> canvasBcs;
    if (f.boundedContextIds.isNotEmpty) {
      final neighborIds = <String>{
        ...f.boundedContextIds,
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
    final defaultExtY = maxBcY + 90.0;
    final extPositions = <String, Offset>{
      for (var i = 0; i < extIds.length; i++)
        extIds[i]: _positionForExt(extIds[i], i, defaultExtY),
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

    final rawEdges = <({String pairKey, _CanvasEdge edge})>[];
    String pairKeyFor(String a, String b) =>
        a.compareTo(b) <= 0 ? '$a|$b' : '$b|$a';

    for (final rel in rels) {
      final from = bcPositions[rel.upstreamContextId];
      final to = bcPositions[rel.downstreamContextId];
      if (from == null || to == null) continue;
      rawEdges.add((
        pairKey: pairKeyFor(
          'bc:${rel.upstreamContextId}',
          'bc:${rel.downstreamContextId}',
        ),
        edge: _CanvasEdge(
          start: Offset(from.dx + _nodeWidth / 2, from.dy + _nodeHeight / 2),
          end: Offset(to.dx + _nodeWidth / 2, to.dy + _nodeHeight / 2),
          label:
              '${rel.relationType.shortCode} · ${rel.dependencyMode.shortLabel}',
          color: criticalityColor(rel.criticality, colors),
          isDashed: rel.dependencyMode == ContextDependencyMode.asyncEvent,
          isSymmetric: rel.relationType.isSymmetric,
        ),
      ));
    }
    for (final dep in deps) {
      final from = bcPositions[dep.sourceContextId];
      if (from == null) continue;
      Offset? to;
      String? targetKey;
      if (dep.targetContextId != null &&
          bcPositions.containsKey(dep.targetContextId)) {
        final p = bcPositions[dep.targetContextId]!;
        to = Offset(p.dx + _nodeWidth / 2, p.dy + _nodeHeight / 2);
        targetKey = 'bc:${dep.targetContextId!}';
      } else if (dep.targetSystemId != null &&
          extPositions.containsKey(dep.targetSystemId)) {
        final p = extPositions[dep.targetSystemId]!;
        to = Offset(p.dx + _extNodeWidth / 2, p.dy + _extNodeHeight / 2);
        targetKey = 'ext:${dep.targetSystemId!}';
      }
      if (to == null || targetKey == null) continue;
      rawEdges.add((
        pairKey: pairKeyFor('bc:${dep.sourceContextId}', targetKey),
        edge: _CanvasEdge(
          start: Offset(from.dx + _nodeWidth / 2, from.dy + _nodeHeight / 2),
          end: to,
          label: dep.contractOrEvent.isNotEmpty
              ? '${dep.mode.shortLabel} · ${dep.contractOrEvent}'
              : dep.mode.label,
          color: colors.secondary,
          isDashed: dep.mode == ContextDependencyMode.asyncEvent,
          isSymmetric: false,
        ),
      ));
    }

    // Sépare visuellement les arêtes parallèles partageant les mêmes extrémités
    final pairTotals = <String, int>{};
    for (final item in rawEdges) {
      pairTotals[item.pairKey] = (pairTotals[item.pairKey] ?? 0) + 1;
    }
    final pairSeen = <String, int>{};
    final edges = <_CanvasEdge>[
      for (final item in rawEdges)
        () {
          final total = pairTotals[item.pairKey]!;
          final index = pairSeen[item.pairKey] ?? 0;
          pairSeen[item.pairKey] = index + 1;
          final spread = total <= 1
              ? 0.0
              : (index - (total - 1) / 2.0) * 34.0;
          return item.edge.withParallelOffset(spread);
        }(),
    ];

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
          child: Card(color: colors.surfaceContainerLow,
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
    final isDragging = _dragOffsets.containsKey(bc.id);
    return Positioned(
      left: pos.dx,
      top: pos.dy,
      width: _nodeWidth,
      height: _nodeHeight,
      child: MouseRegion(
        cursor: canEdit
            ? (isDragging
                  ? SystemMouseCursors.grabbing
                  : SystemMouseCursors.grab)
            : SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () => widget.onSelectBoundedContext?.call(bc.id),
          onPanUpdate: canEdit
              ? (details) {
                  final current = _dragOffsets[bc.id] ?? pos;
                  setState(() {
                    _dragOffsets[bc.id] = Offset(
                      (current.dx + details.delta.dx).clamp(16.0, 10000.0),
                      (current.dy + details.delta.dy).clamp(16.0, 6000.0),
                    );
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
          onPanCancel: canEdit
              ? () {
                  final finalPos = _dragOffsets[bc.id];
                  if (finalPos != null) {
                    _commitDragPosition(bc, finalPos);
                  }
                }
              : null,
          child: Material(
            key: ValueKey('context-map-node-${bc.id}'),
            elevation: selected || isDragging ? 4 : 1,
            color: bcModStyle.cardBg ?? colors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: selected
                    ? accent
                    : (bcModStyle.cardBorder ?? accent.withValues(alpha: 0.65)),
                width: selected
                    ? 2.5
                    : (bcModStyle.cardBorder != null ? 2.0 : 1.5),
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
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    final svc = widget.catalog.serviceById(extId);
    final isDragging = _extDragOffsets.containsKey(extId);
    return Positioned(
      left: pos.dx,
      top: pos.dy,
      width: _extNodeWidth,
      height: _extNodeHeight,
      child: MouseRegion(
        cursor: canEdit
            ? (isDragging
                  ? SystemMouseCursors.grabbing
                  : SystemMouseCursors.grab)
            : SystemMouseCursors.basic,
        child: GestureDetector(
          onPanUpdate: canEdit
              ? (details) {
                  final current = _extDragOffsets[extId] ?? pos;
                  setState(() {
                    _extDragOffsets[extId] = Offset(
                      (current.dx + details.delta.dx).clamp(16.0, 10000.0),
                      (current.dy + details.delta.dy).clamp(16.0, 6000.0),
                    );
                  });
                }
              : null,
          onPanEnd: canEdit
              ? (_) {
                  final finalPos = _extDragOffsets[extId];
                  if (finalPos != null) {
                    _commitExtDragPosition(extId, finalPos);
                  }
                }
              : null,
          onPanCancel: canEdit
              ? () {
                  final finalPos = _extDragOffsets[extId];
                  if (finalPos != null) {
                    _commitExtDragPosition(extId, finalPos);
                  }
                }
              : null,
          child: Material(
            key: ValueKey('context-map-ext-node-$extId'),
            elevation: isDragging ? 4 : 1,
            color: colors.errorContainer.withValues(alpha: 0.35),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: BorderSide(
                color: colors.error.withValues(alpha: isDragging ? 0.95 : 0.6),
                width: isDragging ? 2.0 : 1.0,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    svc?.kind.shortLabel ?? 'Système externe',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
        ),
      ),
    );
  }

  Widget _buildRelationsView(
    BuildContext context,
    ColorScheme colors,
    List<ContextMapRelation> rels,
  ) {
    final theme = Theme.of(context);
    final prism = SpecForgePrismScope.of(context);
    final trailingWidth =
        (widget.onToggleFocusItem != null ? 32.0 : 0.0) +
        (prism.isArchitectExpert ? 0.0 : 32.0) +
        (prism.canEdit ? 72.0 : 0.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 680;
        return SingleChildScrollView(
          key: const ValueKey('context-map-matrix-view'),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                children: [
                  Text(
                    'Relations DDD (${rels.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (rels.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    prism.canEdit
                        ? 'Aucune relation DDD déclarée. Cliquez sur « + Relation DDD » pour modéliser OHS/PL, ACL, Customer-Supplier, Shared Kernel…'
                        : 'Aucune relation DDD déclarée.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              else ...[
                if (isWide)
                  _ContextMapLinkColumnHeader(
                    badgeLabel: 'PATTERN',
                    badgeWidth: 110,
                    sourceLabel: 'SOURCE · UPSTREAM',
                    targetLabel: 'DESTINATION · DOWNSTREAM',
                    sourceAccent: colors.primary,
                    targetAccent: colors.tertiary,
                    trailingWidth: trailingWidth,
                  ),
                Column(
                  spacing: 10,
                  children: [
                    for (final rel in rels)
                      PrismCardExpertScope(
                        toggleKey: ValueKey('prism-card-expert-rel-${rel.id}'),
                        builder: (cardCtx, expertToggle, isLocalExpert) {
                          final cardPrism = SpecForgePrismScope.of(cardCtx);
                          final cardIsLight = cardPrism.infoLevel.isLight;
                          final cardIsExpert = cardPrism.infoLevel.isExpert;
                          final cardCanEdit = cardPrism.canEdit;

                          final upstreamBc = widget.catalog.boundedContextById(
                            rel.upstreamContextId,
                          );
                          final downstreamBc = widget.catalog
                              .boundedContextById(rel.downstreamContextId);
                          final upstreamName =
                              upstreamBc?.name ?? rel.upstreamContextId;
                          final downstreamName =
                              downstreamBc?.name ?? rel.downstreamContextId;
                          final isSymmetric = rel.relationType.isSymmetric;

                          final relMod = widget.catalog.reverseSpecModeration
                              .entryFor(
                                ReverseSpecArtifactKind.contextMapRelation,
                                rel.id,
                              );
                          final relModStyle = moderationCardDecoration(
                            relMod,
                            colors,
                          );

                          final extraDetails = cardIsLight
                              ? const <String>[]
                              : <String>[
                                  if (cardIsExpert) 'id: ${rel.id}',
                                  'Criticité : ${rel.criticality.label}',
                                  if (rel.protocol.isNotEmpty) rel.protocol,
                                  if (rel.consumedApis.isNotEmpty)
                                    'APIs : ${rel.consumedApis.join(', ')}',
                                  if (rel.consumedEvents.isNotEmpty)
                                    'Events : ${rel.consumedEvents.join(', ')}',
                                  if (rel.description.isNotEmpty)
                                    rel.description,
                                ];

                          final relFocusItem = ContextMapFocusItem(
                            kind: ContextMapFocusKind.relation,
                            id: rel.id,
                            label: '$upstreamName → $downstreamName',
                            subtitle: rel.relationType.shortCode,
                          );
                          final isRelFocused = widget.focusedKeys.contains(
                            relFocusItem.focusKey,
                          );

                          return _ContextMapLinkCard(
                            cardKey: ValueKey('ddd-relation-${rel.id}'),
                            isWide: isWide,
                            badgeWidth: 110,
                            trailingWidth: trailingWidth,
                            isFocused: isRelFocused,
                            onTap: widget.onToggleFocusItem == null
                                ? null
                                : () => widget.onToggleFocusItem!(relFocusItem),
                            cardBg: relModStyle.cardBg,
                            cardBorder: relModStyle.cardBorder,
                            borderWidth: relModStyle.borderWidth,
                            badgeWidget: Tooltip(
                              key: ValueKey(
                                'ddd-relation-badge-tooltip-${rel.id}',
                              ),
                              waitDuration: const Duration(milliseconds: 250),
                              constraints: const BoxConstraints(maxWidth: 440),
                              message: _relationBadgeTooltip(
                                rel,
                                upstreamName: upstreamName,
                                downstreamName: downstreamName,
                              ),
                              child: _LinkPatternBadge(
                                label: rel.relationType.shortCode,
                                accent: _relationTypeBadgeAccent(
                                  rel.relationType,
                                  colors,
                                ),
                              ),
                            ),
                            sourceTileKey: ValueKey(
                              'ddd-relation-source-${rel.id}',
                            ),
                            targetTileKey: ValueKey(
                              'ddd-relation-target-${rel.id}',
                            ),
                            sourceRoleLabel: isSymmetric ? 'PAIR' : 'U',
                            targetRoleLabel: isSymmetric ? 'PAIR' : 'D',
                            sourceName: upstreamName,
                            targetName: downstreamName,
                            sourceTooltip: _endpointTooltip(
                              role: isSymmetric
                                  ? 'Contexte pair'
                                  : 'Source (Upstream / fournisseur)',
                              name: upstreamName,
                              bc: upstreamBc,
                            ),
                            targetTooltip: _endpointTooltip(
                              role: isSymmetric
                                  ? 'Contexte pair'
                                  : 'Destination (Downstream / consommateur)',
                              name: downstreamName,
                              bc: downstreamBc,
                            ),
                            sourceAccent: colors.primary,
                            targetAccent: isSymmetric
                                ? colors.secondary
                                : colors.tertiary,
                            sourceStrategicDotColor: upstreamBc != null
                                ? strategicTypeColor(
                                    upstreamBc.strategicType,
                                    colors,
                                  )
                                : null,
                            targetStrategicDotColor: downstreamBc != null
                                ? strategicTypeColor(
                                    downstreamBc.strategicType,
                                    colors,
                                  )
                                : null,
                            isSymmetric: isSymmetric,
                            isAsync:
                                rel.dependencyMode ==
                                ContextDependencyMode.asyncEvent,
                            metadataChildren: [
                              Text(
                                rel.relationType.label,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              _LinkMetaPill(
                                label: cardIsLight
                                    ? rel.dependencyMode.shortLabel
                                    : rel.dependencyMode.label,
                                icon:
                                    rel.dependencyMode ==
                                        ContextDependencyMode.asyncEvent
                                    ? Icons.waves_rounded
                                    : Icons.bolt_rounded,
                                accent:
                                    rel.dependencyMode ==
                                        ContextDependencyMode.asyncEvent
                                    ? colors.tertiary
                                    : colors.primary,
                              ),
                              if (extraDetails.isNotEmpty)
                                Text(
                                  extraDetails.join(' · '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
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
                            trailingActions: [
                              if (widget.onToggleFocusItem != null)
                                () {
                                  final upLabel =
                                      widget.catalog
                                          .boundedContextById(
                                            rel.upstreamContextId,
                                          )
                                          ?.name ??
                                      rel.upstreamContextId;
                                  final downLabel =
                                      widget.catalog
                                          .boundedContextById(
                                            rel.downstreamContextId,
                                          )
                                          ?.name ??
                                      rel.downstreamContextId;
                                  final item = ContextMapFocusItem(
                                    kind: ContextMapFocusKind.relation,
                                    id: rel.id,
                                    label: '$upLabel → $downLabel',
                                    subtitle: rel.relationType.shortCode,
                                  );
                                  return ContextMapFocusToggleButton(
                                    item: item,
                                    isFocused: widget.focusedKeys.contains(
                                      item.focusKey,
                                    ),
                                    onToggle: () =>
                                        widget.onToggleFocusItem!(item),
                                  );
                                }(),
                              expertToggle,
                              if (cardCanEdit) ...[
                                IconButton(
                                  tooltip: 'Modifier la relation',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  padding: const EdgeInsets.all(6),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 17,
                                  ),
                                  onPressed: () =>
                                      _editRelation(existing: rel),
                                ),
                                IconButton(
                                  tooltip: 'Supprimer la relation',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  padding: const EdgeInsets.all(6),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 17,
                                  ),
                                  onPressed: () => _deleteRelation(rel),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildDependenciesView(
    BuildContext context,
    ColorScheme colors,
    List<ContextDependency> deps,
  ) {
    final theme = Theme.of(context);
    final prism = SpecForgePrismScope.of(context);
    final trailingWidth =
        (widget.onToggleFocusItem != null ? 32.0 : 0.0) +
        (prism.isArchitectExpert ? 0.0 : 32.0) +
        (prism.canEdit ? 72.0 : 0.0);

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 680;
        return SingleChildScrollView(
          key: const ValueKey('context-map-dependencies-view'),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                children: [
                  Text(
                    'Dépendances techniques & externes (${deps.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              if (deps.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    prism.canEdit
                        ? 'Aucune dépendance technique déclarée. Cliquez sur « Dépendance » pour modéliser un appel API, un flux événementiel, un batch ou un couplage SDK.'
                        : 'Aucune dépendance technique déclarée.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              else ...[
                if (isWide)
                  _ContextMapLinkColumnHeader(
                    badgeLabel: 'MODE',
                    badgeWidth: 76,
                    sourceLabel: 'SOURCE',
                    targetLabel: 'DESTINATION / SYSTÈME CIBLE',
                    sourceAccent: colors.primary,
                    targetAccent: colors.tertiary,
                    trailingWidth: trailingWidth,
                  ),
                Column(
                  spacing: 10,
                  children: [
                    for (final dep in deps)
                      PrismCardExpertScope(
                        toggleKey: ValueKey('prism-card-expert-dep-${dep.id}'),
                        builder: (cardCtx, expertToggle, isLocalExpert) {
                          final cardPrism = SpecForgePrismScope.of(cardCtx);
                          final cardIsLight = cardPrism.infoLevel.isLight;
                          final cardIsExpert = cardPrism.infoLevel.isExpert;
                          final cardCanEdit = cardPrism.canEdit;

                          final sourceBc = widget.catalog.boundedContextById(
                            dep.sourceContextId,
                          );
                          final targetBc = dep.targetContextId != null
                              ? widget.catalog.boundedContextById(
                                  dep.targetContextId,
                                )
                              : null;
                          final targetSvc = dep.targetSystemId != null
                              ? widget.catalog.serviceById(dep.targetSystemId)
                              : null;
                          final isExternalTarget =
                              dep.targetSystemId != null &&
                              dep.targetContextId == null;

                          final sourceName =
                              sourceBc?.name ?? dep.sourceContextId;
                          final targetName = dep.targetSystemId != null
                              ? (targetSvc?.name ?? dep.targetSystemId!)
                              : (targetBc?.name ?? dep.targetContextId ?? '');

                          final depMod = widget.catalog.reverseSpecModeration
                              .entryFor(
                                ReverseSpecArtifactKind.contextDependency,
                                dep.id,
                              );
                          final depModStyle = moderationCardDecoration(
                            depMod,
                            colors,
                          );
                          final critAccent = criticalityColor(
                            dep.criticality,
                            colors,
                          );

                          final extraDetails = cardIsLight
                              ? const <String>[]
                              : <String>[
                                  if (cardIsExpert) 'id: ${dep.id}',
                                  if (dep.protocol.isNotEmpty) dep.protocol,
                                  if (dep.contractOrEvent.isNotEmpty)
                                    dep.contractOrEvent,
                                  if (dep.description.isNotEmpty)
                                    dep.description,
                                ];

                          final depBaseTitle = '$sourceName → $targetName';
                          final depFocusItem = ContextMapFocusItem(
                            kind: ContextMapFocusKind.dependency,
                            id: dep.id,
                            label: dep.contractOrEvent.trim().isNotEmpty
                                ? '$depBaseTitle (${dep.contractOrEvent.trim()})'
                                : depBaseTitle,
                            subtitle: dep.mode.label,
                          );
                          final isDepFocused = widget.focusedKeys.contains(
                            depFocusItem.focusKey,
                          );

                          return _ContextMapLinkCard(
                            cardKey: ValueKey('context-dep-${dep.id}'),
                            isWide: isWide,
                            badgeWidth: 76,
                            trailingWidth: trailingWidth,
                            isFocused: isDepFocused,
                            onTap: widget.onToggleFocusItem == null
                                ? null
                                : () => widget.onToggleFocusItem!(depFocusItem),
                            cardBg: depModStyle.cardBg,
                            cardBorder: depModStyle.cardBorder,
                            borderWidth: depModStyle.borderWidth,
                            badgeWidget: Tooltip(
                              key: ValueKey(
                                'context-dep-badge-tooltip-${dep.id}',
                              ),
                              waitDuration: const Duration(milliseconds: 250),
                              constraints: const BoxConstraints(maxWidth: 440),
                              message: _dependencyBadgeTooltip(
                                dep,
                                sourceName: sourceName,
                                targetName: targetName,
                              ),
                              child: _LinkPatternBadge(
                                label: dep.mode.shortLabel,
                                accent: critAccent,
                              ),
                            ),
                            sourceTileKey: ValueKey(
                              'context-dep-source-${dep.id}',
                            ),
                            targetTileKey: ValueKey(
                              'context-dep-target-${dep.id}',
                            ),
                            sourceRoleLabel: 'SRC',
                            targetRoleLabel: isExternalTarget ? 'EXT' : 'DST',
                            targetLeadingIcon: isExternalTarget
                                ? Icons.cloud_outlined
                                : null,
                            sourceName: sourceName,
                            targetName: targetName,
                            sourceTooltip: _endpointTooltip(
                              role: 'Contexte source',
                              name: sourceName,
                              bc: sourceBc,
                            ),
                            targetTooltip: isExternalTarget
                                ? 'Système cible (${targetSvc?.kind.shortLabel ?? 'Externe'}) : $targetName'
                                : _endpointTooltip(
                                    role: 'Contexte destination',
                                    name: targetName,
                                    bc: targetBc,
                                  ),
                            sourceAccent: colors.primary,
                            targetAccent: isExternalTarget
                                ? colors.error
                                : colors.tertiary,
                            sourceStrategicDotColor: sourceBc != null
                                ? strategicTypeColor(
                                    sourceBc.strategicType,
                                    colors,
                                  )
                                : null,
                            targetStrategicDotColor: targetBc != null
                                ? strategicTypeColor(
                                    targetBc.strategicType,
                                    colors,
                                  )
                                : null,
                            isSymmetric: false,
                            isAsync:
                                dep.mode == ContextDependencyMode.asyncEvent,
                            metadataChildren: [
                              _LinkMetaPill(
                                label: 'Criticité : ${dep.criticality.label}',
                                accent: critAccent,
                              ),
                              if (isExternalTarget && targetSvc != null)
                                _LinkMetaPill(
                                  label: targetSvc.kind.shortLabel,
                                  icon: Icons.dns_outlined,
                                  accent: colors.error,
                                ),
                              if (extraDetails.isNotEmpty)
                                Text(
                                  extraDetails.join(' · '),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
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
                            trailingActions: [
                              if (widget.onToggleFocusItem != null)
                                () {
                                  final dstLabel =
                                      targetBc?.name ??
                                      targetSvc?.name ??
                                      dep.targetContextId ??
                                      dep.targetSystemId ??
                                      '';
                                  final baseTitle =
                                      '${sourceBc?.name ?? dep.sourceContextId} → $dstLabel';
                                  final depTitle =
                                      dep.contractOrEvent.trim().isNotEmpty
                                      ? '$baseTitle (${dep.contractOrEvent.trim()})'
                                      : baseTitle;
                                  final item = ContextMapFocusItem(
                                    kind: ContextMapFocusKind.dependency,
                                    id: dep.id,
                                    label: depTitle,
                                    subtitle: dep.mode.label,
                                  );
                                  return ContextMapFocusToggleButton(
                                    item: item,
                                    isFocused: widget.focusedKeys.contains(
                                      item.focusKey,
                                    ),
                                    onToggle: () =>
                                        widget.onToggleFocusItem!(item),
                                  );
                                }(),
                              expertToggle,
                              if (cardCanEdit) ...[
                                IconButton(
                                  tooltip: 'Modifier la dépendance',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  padding: const EdgeInsets.all(6),
                                  icon: const Icon(
                                    Icons.edit_outlined,
                                    size: 17,
                                  ),
                                  onPressed: () =>
                                      _editDependency(existing: dep),
                                ),
                                IconButton(
                                  tooltip: 'Supprimer la dépendance',
                                  visualDensity: VisualDensity.compact,
                                  style: IconButton.styleFrom(
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  padding: const EdgeInsets.all(6),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    size: 17,
                                  ),
                                  onPressed: () => _deleteDependency(dep),
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Color _relationTypeBadgeAccent(DddRelationType type, ColorScheme colors) =>
      switch (type) {
        DddRelationType.ohsPublishedLanguage ||
        DddRelationType.openHostService ||
        DddRelationType.publishedLanguage => colors.primary,
        DddRelationType.antiCorruptionLayer => Colors.deepOrange.shade600,
        DddRelationType.bigBallOfMud => colors.error,
        DddRelationType.partnership ||
        DddRelationType.sharedKernel ||
        DddRelationType.separateWays => colors.secondary,
        DddRelationType.customerSupplier ||
        DddRelationType.conformist => colors.tertiary,
      };

  String _endpointTooltip({
    required String role,
    required String name,
    BoundedContext? bc,
  }) {
    final parts = <String>[
      '$role : $name',
      if (bc != null) 'Classification : ${bc.strategicType.label}',
      if (bc != null && bc.ownerTeam.trim().isNotEmpty)
        'Équipe : ${bc.ownerTeam.trim()}',
    ];
    return parts.join('\n');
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
    this.parallelOffset = 0.0,
  });

  final Offset start;
  final Offset end;
  final String label;
  final Color color;
  final bool isDashed;
  final bool isSymmetric;
  final double parallelOffset;

  _CanvasEdge withParallelOffset(double offset) => _CanvasEdge(
    start: start,
    end: end,
    label: label,
    color: color,
    isDashed: isDashed,
    isSymmetric: isSymmetric,
    parallelOffset: offset,
  );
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

      final dx = edge.end.dx - edge.start.dx;
      final dy = edge.end.dy - edge.start.dy;
      final dist = math.sqrt(dx * dx + dy * dy);
      final center = Offset(
        (edge.start.dx + edge.end.dx) / 2,
        (edge.start.dy + edge.end.dy) / 2,
      );

      // Sur une même rangée, les liens qui enjambent d'autres cartes s'arquent au-dessus
      final isSameRow = dy.abs() < 24.0;
      Offset mid;
      if (isSameRow && dx.abs() > 360.0) {
        final archLift =
            72.0 + ((dx.abs() - 360.0) * 0.14).clamp(0.0, 96.0);
        mid = Offset(center.dx, center.dy - archLift - edge.parallelOffset);
      } else if (dist > 1e-3 && edge.parallelOffset != 0.0) {
        // Normale unitaire stable (indépendante du sens start/end) pour séparer les arêtes parallèles
        final flip =
            (edge.start.dx < edge.end.dx ||
                (edge.start.dx == edge.end.dx && edge.start.dy <= edge.end.dy))
            ? 1.0
            : -1.0;
        final nx = (-dy / dist) * flip;
        final ny = (dx / dist) * flip;
        mid = Offset(
          center.dx + nx * edge.parallelOffset,
          center.dy + ny * edge.parallelOffset - 16.0,
        );
      } else {
        mid = Offset(center.dx, center.dy - 24.0);
      }

      final path = Path()
        ..moveTo(edge.start.dx, edge.start.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, edge.end.dx, edge.end.dy);

      if (edge.isDashed) {
        _drawDashedPath(canvas, path, paint);
      } else {
        canvas.drawPath(path, paint);
      }

      // Flèche au point milieu
      final angle = math.atan2(dy, dx);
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

      // Pastille de libellé compacte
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
        maxLines: 2,
        ellipsis: '…',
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
                  isExpanded: true,
                  initialValue: _sourceContextId,
                  decoration: const InputDecoration(
                    labelText: 'Bounded Context source *',
                  ),
                  items: [
                    for (final bc in bcs)
                      DropdownMenuItem(
                        value: bc.id,
                        child: Text(
                          bc.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _sourceContextId = v);
                  },
                ),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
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
                          child: Text(
                            bc.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                  ],
                  onChanged: (v) => setState(() => _targetContextId = v),
                ),
                DropdownButtonFormField<String?>(
                  isExpanded: true,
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
                        child: Text(
                          '${s.name} (${s.kind.shortLabel})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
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

class _ContextMapLinkColumnHeader extends StatelessWidget {
  const _ContextMapLinkColumnHeader({
    required this.badgeLabel,
    required this.badgeWidth,
    required this.sourceLabel,
    required this.targetLabel,
    required this.sourceAccent,
    required this.targetAccent,
    required this.trailingWidth,
  });

  final String badgeLabel;
  final double badgeWidth;
  final String sourceLabel;
  final String targetLabel;
  final Color sourceAccent;
  final Color targetAccent;
  final double trailingWidth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final headerStyle = theme.textTheme.labelSmall?.copyWith(
      fontSize: 10.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.7,
      color: colors.onSurfaceVariant,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: badgeWidth,
            child: Text(badgeLabel, style: headerStyle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Row(
              spacing: 6,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: sourceAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                Flexible(
                  child: Text(
                    sourceLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: headerStyle,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: _FlowDirectionConnector.horizontalWidth),
          Expanded(
            child: Row(
              spacing: 6,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: targetAccent,
                    shape: BoxShape.circle,
                  ),
                ),
                Flexible(
                  child: Text(
                    targetLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: headerStyle,
                  ),
                ),
              ],
            ),
          ),
          if (trailingWidth > 0) ...[
            const SizedBox(width: 10),
            SizedBox(width: trailingWidth),
          ],
        ],
      ),
    );
  }
}

class _ContextMapLinkCard extends StatelessWidget {
  const _ContextMapLinkCard({
    required this.cardKey,
    required this.isWide,
    required this.badgeWidth,
    required this.trailingWidth,
    required this.badgeWidget,
    required this.sourceTileKey,
    required this.targetTileKey,
    required this.sourceRoleLabel,
    required this.targetRoleLabel,
    required this.sourceName,
    required this.targetName,
    required this.sourceTooltip,
    required this.targetTooltip,
    required this.sourceAccent,
    required this.targetAccent,
    required this.isSymmetric,
    required this.isAsync,
    required this.metadataChildren,
    required this.trailingActions,
    this.cardBg,
    this.cardBorder,
    this.borderWidth = 1.0,
    this.isFocused = false,
    this.onTap,
    this.targetLeadingIcon,
    this.sourceStrategicDotColor,
    this.targetStrategicDotColor,
  });

  final Key cardKey;
  final bool isWide;
  final double badgeWidth;
  final double trailingWidth;
  final Widget badgeWidget;
  final Key sourceTileKey;
  final Key targetTileKey;
  final String sourceRoleLabel;
  final String targetRoleLabel;
  final String sourceName;
  final String targetName;
  final String sourceTooltip;
  final String targetTooltip;
  final Color sourceAccent;
  final Color targetAccent;
  final bool isSymmetric;
  final bool isAsync;
  final List<Widget> metadataChildren;
  final List<Widget> trailingActions;
  final Color? cardBg;
  final Color? cardBorder;
  final double borderWidth;
  final bool isFocused;
  final VoidCallback? onTap;
  final IconData? targetLeadingIcon;
  final Color? sourceStrategicDotColor;
  final Color? targetStrategicDotColor;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    final sourceTile = _EndpointReliefTile(
      key: sourceTileKey,
      roleLabel: sourceRoleLabel,
      name: sourceName,
      tooltip: sourceTooltip,
      accent: sourceAccent,
      isTarget: false,
      strategicDotColor: sourceStrategicDotColor,
    );

    final targetTile = _EndpointReliefTile(
      key: targetTileKey,
      roleLabel: targetRoleLabel,
      name: targetName,
      tooltip: targetTooltip,
      accent: targetAccent,
      isTarget: true,
      leadingIcon: targetLeadingIcon,
      strategicDotColor: targetStrategicDotColor,
    );

    return Card(
      key: cardKey,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      color: isFocused
          ? colors.primaryContainer.withValues(alpha: 0.22)
          : (cardBg ?? SpecForgeGlass.fill(colors)),
      shape: RoundedRectangleBorder(
        borderRadius: SpecForgeGlass.borderRadius,
        side: BorderSide(
          color: isFocused
              ? colors.primary
              : (cardBorder ?? colors.outlineVariant.withValues(alpha: 0.65)),
          width: isFocused ? 1.8 : borderWidth,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: isWide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    width: badgeWidth,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: badgeWidget,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 7,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(child: sourceTile),
                            _FlowDirectionConnector(
                              sourceAccent: sourceAccent,
                              targetAccent: targetAccent,
                              isSymmetric: isSymmetric,
                              isAsync: isAsync,
                            ),
                            Expanded(child: targetTile),
                          ],
                        ),
                        if (metadataChildren.isNotEmpty)
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: metadataChildren,
                          ),
                      ],
                    ),
                  ),
                  if (trailingWidth > 0) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      width: trailingWidth,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: trailingActions,
                        ),
                      ),
                    ),
                  ],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Row(
                    children: [
                      badgeWidget,
                      const Spacer(),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: trailingActions,
                      ),
                    ],
                  ),
                  sourceTile,
                  _FlowDirectionConnector(
                    sourceAccent: sourceAccent,
                    targetAccent: targetAccent,
                    isSymmetric: isSymmetric,
                    isAsync: isAsync,
                    vertical: true,
                  ),
                  targetTile,
                  if (metadataChildren.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: metadataChildren,
                    ),
                ],
              ),
        ),
      ),
    );
  }
}

class _EndpointReliefTile extends StatelessWidget {
  const _EndpointReliefTile({
    required this.roleLabel,
    required this.name,
    required this.tooltip,
    required this.accent,
    required this.isTarget,
    this.leadingIcon,
    this.strategicDotColor,
    super.key,
  });

  final String roleLabel;
  final String name;
  final String tooltip;
  final Color accent;
  final bool isTarget;
  final IconData? leadingIcon;
  final Color? strategicDotColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final baseSurface = isTarget
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerHigh;
    final fillColor = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.13 : 0.07),
      baseSurface,
    );

    return Tooltip(
      waitDuration: const Duration(milliseconds: 350),
      message: tooltip,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: fillColor,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: accent.withValues(alpha: isDark ? 0.42 : 0.30),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.30 : 0.07),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8.5),
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 3.5,
                child: ColoredBox(color: accent),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(11, 8, 10, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
                        borderRadius: BorderRadius.circular(5),
                        border: Border.all(
                          color: accent.withValues(alpha: isDark ? 0.45 : 0.32),
                          width: 0.8,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          if (leadingIcon != null)
                            Icon(leadingIcon, size: 11, color: accent),
                          Text(
                            roleLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.35,
                              color: accent,
                              height: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          height: 1.25,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                    if (strategicDotColor != null) ...[
                      const SizedBox(width: 6),
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: strategicDotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FlowDirectionConnector extends StatelessWidget {
  const _FlowDirectionConnector({
    required this.sourceAccent,
    required this.targetAccent,
    required this.isSymmetric,
    required this.isAsync,
    this.vertical = false,
  });

  static const double horizontalWidth = 58.0;

  final Color sourceAccent;
  final Color targetAccent;
  final bool isSymmetric;
  final bool isAsync;
  final bool vertical;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final midColor =
        Color.lerp(sourceAccent, targetAccent, 0.55) ?? targetAccent;

    final badge = Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.surfaceContainerHighest,
        border: Border.all(
          color: midColor.withValues(alpha: isDark ? 0.78 : 0.62),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.12),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Icon(
        vertical
            ? (isSymmetric
                  ? Icons.swap_vert_rounded
                  : Icons.arrow_downward_rounded)
            : (isSymmetric
                  ? Icons.sync_alt_rounded
                  : Icons.arrow_forward_rounded),
        size: 14,
        color: midColor,
      ),
    );

    if (vertical) {
      return SizedBox(height: 26, child: Center(child: badge));
    }

    return SizedBox(
      width: horizontalWidth,
      height: 28,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _FlowConnectorLinePainter(
                sourceColor: sourceAccent,
                targetColor: targetAccent,
                isDashed: isAsync,
                isSymmetric: isSymmetric,
              ),
            ),
          ),
          badge,
        ],
      ),
    );
  }
}

class _FlowConnectorLinePainter extends CustomPainter {
  const _FlowConnectorLinePainter({
    required this.sourceColor,
    required this.targetColor,
    required this.isDashed,
    required this.isSymmetric,
  });

  final Color sourceColor;
  final Color targetColor;
  final bool isDashed;
  final bool isSymmetric;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final startX = isSymmetric ? 5.0 : 2.0;
    final endX = size.width - 5.0;
    if (endX <= startX) return;

    final linePaint = Paint()
      ..shader = LinearGradient(
        colors: [
          sourceColor.withValues(alpha: 0.75),
          targetColor.withValues(alpha: 0.90),
        ],
      ).createShader(Rect.fromLTWH(startX, y - 1, endX - startX, 2))
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    if (isDashed) {
      const dash = 4.0;
      const gap = 3.5;
      var x = startX;
      while (x < endX) {
        final next = math.min(x + dash, endX);
        canvas.drawLine(Offset(x, y), Offset(next, y), linePaint);
        x += dash + gap;
      }
    } else {
      canvas.drawLine(Offset(startX, y), Offset(endX, y), linePaint);
    }

    final rightArrow = Path()
      ..moveTo(size.width - 1.5, y)
      ..lineTo(size.width - 7.0, y - 3.6)
      ..lineTo(size.width - 7.0, y + 3.6)
      ..close();
    canvas.drawPath(
      rightArrow,
      Paint()..color = targetColor.withValues(alpha: 0.92),
    );

    if (isSymmetric) {
      final leftArrow = Path()
        ..moveTo(1.5, y)
        ..lineTo(7.0, y - 3.6)
        ..lineTo(7.0, y + 3.6)
        ..close();
      canvas.drawPath(
        leftArrow,
        Paint()..color = sourceColor.withValues(alpha: 0.92),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FlowConnectorLinePainter oldDelegate) =>
      oldDelegate.sourceColor != sourceColor ||
      oldDelegate.targetColor != targetColor ||
      oldDelegate.isDashed != isDashed ||
      oldDelegate.isSymmetric != isSymmetric;
}

class _LinkPatternBadge extends StatelessWidget {
  const _LinkPatternBadge({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final bg = Color.alphaBlend(
      accent.withValues(alpha: isDark ? 0.16 : 0.10),
      colors.surfaceContainerHighest,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.45 : 0.34),
          width: 1,
        ),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.labelSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: colors.onSurface,
        ),
      ),
    );
  }
}

class _LinkMetaPill extends StatelessWidget {
  const _LinkMetaPill({
    required this.label,
    required this.accent,
    this.icon,
  });

  final String label;
  final Color accent;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.34 : 0.24),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 11.5, color: accent),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: isDark ? accent : theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}
