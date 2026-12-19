/// Vue principale du menu « Plan » de l'espace Design : visualiseur interactif
/// façon IcePanel en poupées russes avec zoom progressif, fil d'Ariane de
/// drill-down, calque de parcours transverses et inspecteur lié aux ateliers
/// Design ([ArchitecturePlanView]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../../models/domain_catalog.dart';
import '../../../services/architecture_plan_builder.dart';
import '../../../services/spec_forge_controller.dart';
import 'plan_filter_bar.dart';
import 'plan_inspector_panel.dart';
import 'plan_nested_canvas.dart';
import 'plan_view_profiles_control.dart';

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
  PlanZoomDepth _zoomDepth = PlanZoomDepth.l1DomainsCapabilities;
  String? _focusNodeId;
  String? _selectedNodeId;
  String? _selectedEdgeId;
  String? _activeFlowId;
  ArchitecturePlanFilter _filters = ArchitecturePlanFilter.empty;
  bool _showEdges = true;
  bool _hideEmptyContainers = false;
  bool _inspectorVisible = true;
  double _zoomScale = 1.0;
  String? _activeProfileId;
  Size? _canvasViewportSize;

  @override
  void initState() {
    super.initState();
    final catalog = widget.controller.domainCatalog;
    if (widget.initialDomainId != null && widget.initialDomainId!.isNotEmpty) {
      _filters = ArchitecturePlanFilter(
        domainIds: <String>{widget.initialDomainId!},
      );
    } else {
      final defaultProfile = catalog.planViewProfiles
          .where((p) => p.isDefault)
          .firstOrNull;
      if (defaultProfile != null) {
        _applyProfileFields(defaultProfile, catalog);
      }
    }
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
    _transformCtrl.value =
        Matrix4.diagonal3Values(nextScale, nextScale, nextScale)
          ..setTranslationRaw(newTx, newTy, 0.0);
  }

  void _resetZoom() {
    _transformCtrl.value = Matrix4.identity();
  }

  void _applyProfileFields(PlanViewProfile profile, DomainCatalog catalog) {
    final sanitized = profile.filters.sanitizedFor(catalog);
    _groupingMode = profile.groupingMode;
    _zoomDepth = profile.zoomDepth;
    _filters = sanitized;
    _searchCtrl.text = sanitized.searchQuery;
    _activeFlowId = profile.activeFlowId;
    _focusNodeId = profile.focusNodeId;
    _selectedNodeId = null;
    _selectedEdgeId = null;
    _showEdges = profile.showEdges;
    _hideEmptyContainers = profile.hideEmptyContainers;
    _inspectorVisible = profile.inspectorVisible;
    _activeProfileId = profile.id;
    final targetScale = profile.zoomScale.clamp(
      PlanViewProfile.minZoomScale,
      PlanViewProfile.maxZoomScale,
    );
    _zoomScale = targetScale;
    _transformCtrl.value = (targetScale - 1.0).abs() < 0.001
        ? Matrix4.identity()
        : Matrix4.diagonal3Values(targetScale, targetScale, targetScale);
  }

  void _applyProfile(PlanViewProfile profile) {
    setState(() {
      _applyProfileFields(profile, widget.controller.domainCatalog);
    });
  }

  void _resetViewToStandard() {
    setState(() {
      _groupingMode = PlanGroupingMode.byCapability;
      _zoomDepth = PlanZoomDepth.l1DomainsCapabilities;
      _filters = ArchitecturePlanFilter.empty;
      _searchCtrl.clear();
      _activeFlowId = null;
      _focusNodeId = null;
      _selectedNodeId = null;
      _selectedEdgeId = null;
      _showEdges = true;
      _hideEmptyContainers = false;
      _inspectorVisible = true;
      _activeProfileId = null;
      _zoomScale = 1.0;
    });
    _resetZoom();
  }

  PlanViewProfile _buildProfileSnapshot({
    required String id,
    required String name,
    required String description,
    required bool isDefault,
    required PlanZoomDepth effectiveZoomDepth,
    required ArchitecturePlanFilter activeFilters,
    required String? effectiveFlowId,
    required String? effectiveFocusNodeId,
  }) => PlanViewProfile(
    id: id,
    name: name,
    description: description,
    groupingMode: _groupingMode,
    zoomDepth: effectiveZoomDepth,
    filters: activeFilters,
    activeFlowId: effectiveFlowId,
    focusNodeId: effectiveFocusNodeId,
    showEdges: _showEdges,
    hideEmptyContainers: _hideEmptyContainers,
    inspectorVisible: _inspectorVisible,
    zoomScale: _zoomScale.clamp(
      PlanViewProfile.minZoomScale,
      PlanViewProfile.maxZoomScale,
    ),
    isDefault: isDefault,
    updatedAt: DateTime.now().toUtc(),
  );

  String _suggestProfileName(
    DomainCatalog catalog,
    PlanZoomDepth effectiveZoomDepth,
    ArchitecturePlanFilter activeFilters,
  ) {
    final parts = <String>[];
    if (activeFilters.domainIds.length == 1) {
      final dom = catalog.domains
          .where((d) => d.id == activeFilters.domainIds.first)
          .firstOrNull;
      if (dom != null && dom.name.trim().isNotEmpty) {
        parts.add(dom.name.trim());
      }
    } else if (activeFilters.strategicTypes.length == 1) {
      parts.add(activeFilters.strategicTypes.first.label);
    } else {
      parts.add(switch (_groupingMode) {
        PlanGroupingMode.byCapability => 'Capability Map',
        PlanGroupingMode.byProduct => 'Produits',
        PlanGroupingMode.byDomain => 'Domaines',
      });
    }
    parts.add(effectiveZoomDepth.shortLabel);
    final base = parts.join(' · ');
    final existingLower = {
      for (final p in catalog.planViewProfiles) p.name.trim().toLowerCase(),
    };
    if (!existingLower.contains(base.toLowerCase())) return base;
    for (var i = 2; i < 100; i++) {
      final candidate = '$base ($i)';
      if (!existingLower.contains(candidate.toLowerCase())) return candidate;
    }
    return base;
  }

  void _showFeedback(String message) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _persistProfiles(
    List<PlanViewProfile> nextProfiles, {
    String? nextActiveProfileId,
    bool updateActiveProfileId = false,
    String? feedbackMessage,
  }) async {
    final catalog = widget.controller.domainCatalog;
    await widget.controller.updateDomainCatalog(
      catalog.copyWith(planViewProfiles: nextProfiles),
    );
    if (!mounted) return;
    if (updateActiveProfileId) {
      setState(() => _activeProfileId = nextActiveProfileId);
    }
    if (feedbackMessage != null) {
      _showFeedback(feedbackMessage);
    }
  }

  Future<void> _saveNewProfile(
    PlanViewProfileFormResult form, {
    required PlanZoomDepth effectiveZoomDepth,
    required ArchitecturePlanFilter activeFilters,
    required String? effectiveFlowId,
    required String? effectiveFocusNodeId,
  }) async {
    final catalog = widget.controller.domainCatalog;
    final newProfile = _buildProfileSnapshot(
      id: 'plan_profile_${shortid.generate()}',
      name: form.name,
      description: form.description,
      isDefault: form.isDefault,
      effectiveZoomDepth: effectiveZoomDepth,
      activeFilters: activeFilters,
      effectiveFlowId: effectiveFlowId,
      effectiveFocusNodeId: effectiveFocusNodeId,
    );
    final nextProfiles = <PlanViewProfile>[
      for (final existing in catalog.planViewProfiles)
        form.isDefault && existing.isDefault
            ? existing.copyWith(isDefault: false)
            : existing,
      newProfile,
    ];
    await _persistProfiles(
      nextProfiles,
      nextActiveProfileId: newProfile.id,
      updateActiveProfileId: true,
      feedbackMessage: 'Profil « ${newProfile.name} » enregistré.',
    );
  }

  Future<void> _overwriteProfile(
    PlanViewProfile target, {
    required PlanZoomDepth effectiveZoomDepth,
    required ArchitecturePlanFilter activeFilters,
    required String? effectiveFlowId,
    required String? effectiveFocusNodeId,
  }) async {
    final catalog = widget.controller.domainCatalog;
    final updated = _buildProfileSnapshot(
      id: target.id,
      name: target.name,
      description: target.description,
      isDefault: target.isDefault,
      effectiveZoomDepth: effectiveZoomDepth,
      activeFilters: activeFilters,
      effectiveFlowId: effectiveFlowId,
      effectiveFocusNodeId: effectiveFocusNodeId,
    );
    final nextProfiles = <PlanViewProfile>[
      for (final existing in catalog.planViewProfiles)
        existing.id == target.id ? updated : existing,
    ];
    await _persistProfiles(
      nextProfiles,
      nextActiveProfileId: updated.id,
      updateActiveProfileId: true,
      feedbackMessage: 'Profil « ${updated.name} » mis à jour.',
    );
  }

  Future<void> _updateProfileMetadata(
    PlanViewProfile target,
    PlanViewProfileFormResult form,
  ) async {
    final catalog = widget.controller.domainCatalog;
    final now = DateTime.now().toUtc();
    final nextProfiles = <PlanViewProfile>[
      for (final existing in catalog.planViewProfiles)
        if (existing.id == target.id)
          existing.copyWith(
            name: form.name,
            description: form.description,
            isDefault: form.isDefault,
            updatedAt: now,
          )
        else if (form.isDefault && existing.isDefault)
          existing.copyWith(isDefault: false)
        else
          existing,
    ];
    await _persistProfiles(
      nextProfiles,
      feedbackMessage: 'Profil « ${form.name} » renommé.',
    );
  }

  Future<void> _toggleDefaultProfile(PlanViewProfile target) async {
    final catalog = widget.controller.domainCatalog;
    final nextDefault = !target.isDefault;
    final nextProfiles = <PlanViewProfile>[
      for (final existing in catalog.planViewProfiles)
        if (existing.id == target.id)
          existing.copyWith(isDefault: nextDefault)
        else if (nextDefault && existing.isDefault)
          existing.copyWith(isDefault: false)
        else
          existing,
    ];
    await _persistProfiles(
      nextProfiles,
      feedbackMessage: nextDefault
          ? '« ${target.name} » défini comme profil par défaut.'
          : 'Profil par défaut retiré.',
    );
  }

  Future<void> _deleteProfile(PlanViewProfile target) async {
    final catalog = widget.controller.domainCatalog;
    final nextProfiles = <PlanViewProfile>[
      for (final existing in catalog.planViewProfiles)
        if (existing.id != target.id) existing,
    ];
    await _persistProfiles(
      nextProfiles,
      nextActiveProfileId: _activeProfileId == target.id
          ? null
          : _activeProfileId,
      updateActiveProfileId: _activeProfileId == target.id,
      feedbackMessage: 'Profil « ${target.name} » supprimé.',
    );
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
        final activeFilters = _filters.sanitizedFor(catalog);

        final graph = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: _groupingMode,
          filter: activeFilters,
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
        final effectiveFocusNodeId =
            focusNode.id == ArchitecturePlanBuilder.enterpriseRootId
            ? null
            : focusNode.id;
        final savedProfiles = catalog.planViewProfiles;
        final activeProfile = _activeProfileId == null
            ? null
            : savedProfiles
                  .where((p) => p.id == _activeProfileId)
                  .firstOrNull;
        final isActiveProfileDirty =
            activeProfile != null &&
            !activeProfile.matchesState(
              groupingMode: _groupingMode,
              zoomDepth: effectiveZoomDepth,
              filters: activeFilters,
              activeFlowId: activeFlow?.id,
              focusNodeId: effectiveFocusNodeId,
              showEdges: _showEdges,
              hideEmptyContainers: _hideEmptyContainers,
              inspectorVisible: _inspectorVisible,
              zoomScale: _zoomScale,
              catalog: catalog,
            );
        final currentSnapshot = _buildProfileSnapshot(
          id: activeProfile?.id ?? '_current',
          name: activeProfile?.name ?? 'Vue actuelle',
          description: '',
          isDefault: false,
          effectiveZoomDepth: effectiveZoomDepth,
          activeFilters: activeFilters,
          effectiveFlowId: activeFlow?.id,
          effectiveFocusNodeId: effectiveFocusNodeId,
        );
        final canResetView =
            _groupingMode != PlanGroupingMode.byCapability ||
            effectiveZoomDepth != PlanZoomDepth.l1DomainsCapabilities ||
            activeFilters.hasAnyFilter ||
            activeFlow != null ||
            effectiveFocusNodeId != null ||
            !_showEdges ||
            _hideEmptyContainers ||
            (_zoomScale - 1.0).abs() >= 0.015;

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
                      PlanViewProfilesControl(
                        profiles: savedProfiles,
                        activeProfile: activeProfile,
                        isDirty: isActiveProfileDirty,
                        canResetView: canResetView,
                        currentSummary: currentSnapshot.summaryLine,
                        suggestedProfileName: _suggestProfileName(
                          catalog,
                          effectiveZoomDepth,
                          activeFilters,
                        ),
                        onApplyProfile: _applyProfile,
                        onSaveNewProfile: (form) => _saveNewProfile(
                          form,
                          effectiveZoomDepth: effectiveZoomDepth,
                          activeFilters: activeFilters,
                          effectiveFlowId: activeFlow?.id,
                          effectiveFocusNodeId: effectiveFocusNodeId,
                        ),
                        onOverwriteProfile: (profile) => _overwriteProfile(
                          profile,
                          effectiveZoomDepth: effectiveZoomDepth,
                          activeFilters: activeFilters,
                          effectiveFlowId: activeFlow?.id,
                          effectiveFocusNodeId: effectiveFocusNodeId,
                        ),
                        onUpdateProfileMetadata: _updateProfileMetadata,
                        onToggleDefaultProfile: _toggleDefaultProfile,
                        onDeleteProfile: _deleteProfile,
                        onResetView: _resetViewToStandard,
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

            // Barre de filtres dédiée, placée au-dessus du fil d'Ariane
            PlanFilterBar(
              catalog: catalog,
              filters: activeFilters,
              searchController: _searchCtrl,
              onFiltersChanged: (next) => setState(() {
                final scopeChanged =
                    next.copyWith(searchQuery: _filters.searchQuery) !=
                    _filters;
                _filters = next;
                if (scopeChanged) {
                  _focusNodeId = null;
                }
              }),
            ),

            // Fil d'Ariane (drill-down hiérarchique)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surface,
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant),
                ),
              ),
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
                        onTap: () => _navigateToBreadcrumb(breadcrumbs[i]),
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
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: i == breadcrumbs.length - 1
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
