/// Vue principale du menu « Plan » de l'espace Design : visualiseur interactif
/// façon IcePanel en poupées russes avec zoom progressif, fil d'Ariane de
/// drill-down, calque de parcours transverses et inspecteur lié aux ateliers
/// Design ([ArchitecturePlanView]).
library;

import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/architecture_plan_graph.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/impact_analysis_spec.dart';
import '../../../models/spec_forge_project.dart';
import '../../../services/architecture_plan_builder.dart';
import '../../../services/project_si_impact_aggregator.dart';
import '../../../services/spec_forge_controller.dart';
import 'plan_ai_chat_panel.dart';
import 'plan_export_service.dart';
import 'plan_filter_bar.dart';
import 'plan_inspector_panel.dart';
import 'plan_lenses.dart';
import 'plan_nested_canvas.dart';
import 'plan_nl_lens_dialog.dart';
import 'plan_outliner_panel.dart';
import 'plan_view_profiles_control.dart';

/// Atelier visuel « Plan » permettant d'explorer progressivement l'architecture
/// du workspace de l'Entreprise jusqu'aux Agrégats, Entités et Composants UI.
class ArchitecturePlanView extends StatefulWidget {
  /// Crée la vue Plan connectée au [controller].
  const ArchitecturePlanView({
    required this.controller,
    this.initialDomainId,
    this.initialBoundedContextId,
    this.initialSearchQuery,
    this.onBack,
    this.onOpenDesignTarget,
    super.key,
  });

  /// Contrôleur principal portant le `DomainCatalog` et le projet actif.
  final SpecForgeController controller;

  /// Identifiant optionnel du domaine pré-filtré à l'ouverture.
  final String? initialDomainId;

  /// Identifiant optionnel d'un Bounded Context pré-filtré à l'ouverture.
  final String? initialBoundedContextId;

  /// Requête de recherche optionnelle pré-remplie à l'ouverture (ex. nom de capability).
  final String? initialSearchQuery;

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
  final FocusNode _searchFocusNode = FocusNode();
  final FocusNode _viewFocusNode = FocusNode();

  final List<_PlanHistoryEntry> _historyBack = <_PlanHistoryEntry>[];
  final List<_PlanHistoryEntry> _historyForward = <_PlanHistoryEntry>[];
  static const int _maxHistory = 30;

  PlanGroupingMode _groupingMode = PlanGroupingMode.byCapability;
  PlanZoomDepth _zoomDepth = PlanZoomDepth.l1DomainsCapabilities;
  String? _focusNodeId;
  String? _selectedNodeId;
  String? _selectedEdgeId;
  String? _activeFlowId;
  ArchitecturePlanFilter _filters = ArchitecturePlanFilter.empty;
  PlanLayoutPlan _layoutPlan = PlanLayoutPlan.empty;
  bool _showEdges = true;
  bool _autoLayout = true;
  bool _moveBoxesMode = false;
  bool _hideEmptyContainers = false;
  bool _inspectorVisible = true;
  bool _outlinerVisible = false;
  bool _aiChatVisible = false;
  int _aiChatAutoToken = 0;
  String? _aiChatAutoPrompt;
  double _zoomScale = 1.0;
  String? _activeProfileId;
  Size? _canvasViewportSize;

  // Mémoïsation du graphe projeté pour préserver le cache de layout de PlanNestedCanvas
  ArchitecturePlanGraph? _cachedGraph;
  DomainCatalog? _cachedCatalog;
  PlanGroupingMode? _cachedGroupingMode;
  ArchitecturePlanFilter? _cachedFilters;
  bool? _cachedHideEmpty;
  String? _cachedIsolatedFlowId;
  Set<String>? _cachedProjectImpactedKeys;

  Set<String> _resolveProjectImpactedKeys(
    SpecForgeProject? project,
    DomainCatalog catalog,
  ) {
    if (project == null) return const <String>{};
    final keys = <String>{};
    final report = ProjectSiImpactAggregator.build(project);
    for (final asset in report.groupedAssets) {
      final tid = asset.targetId.trim();
      final tdom = asset.targetDomainId.trim();
      final tname = asset.targetName.trim().toLowerCase();
      if (tdom.isNotEmpty) {
        keys.add(ArchitecturePlanBuilder.domainKey(tdom));
      }
      switch (asset.targetKind) {
        case ImpactTargetKind.domain:
          if (tid.isNotEmpty) {
            keys.add(ArchitecturePlanBuilder.domainKey(tid));
          } else if (tname.isNotEmpty) {
            for (final d in catalog.domains) {
              if (d.name.trim().toLowerCase() == tname) {
                keys.add(ArchitecturePlanBuilder.domainKey(d.id));
              }
            }
          }
        case ImpactTargetKind.service:
          if (tid.isNotEmpty) {
            keys.add(ArchitecturePlanBuilder.serviceKey(tid));
          } else if (tname.isNotEmpty) {
            for (final s in catalog.microservices) {
              if (s.name.trim().toLowerCase() == tname) {
                keys.add(ArchitecturePlanBuilder.serviceKey(s.id));
              }
            }
          }
        case ImpactTargetKind.capability:
          if (tid.isNotEmpty) {
            keys.add(ArchitecturePlanBuilder.capabilityKey(tid));
          } else if (tname.isNotEmpty) {
            for (final c in catalog.enterpriseCapabilities) {
              if (c.name.trim().toLowerCase() == tname) {
                keys.add(ArchitecturePlanBuilder.capabilityKey(c.id));
              }
            }
          }
        case ImpactTargetKind.businessObject:
          break;
      }
    }
    return Set<String>.unmodifiable(keys);
  }

  ArchitecturePlanGraph _getOrBuildGraph(
    DomainCatalog catalog,
    ArchitecturePlanFilter activeFilters,
    Set<String> projectImpactedKeys,
  ) {
    final effectiveIsolatedFlowId = activeFilters.isolateActiveFlow
        ? _activeFlowId
        : null;
    final existing = _cachedGraph;
    if (existing != null &&
        identical(_cachedCatalog, catalog) &&
        _cachedGroupingMode == _groupingMode &&
        _cachedFilters == activeFilters &&
        _cachedHideEmpty == _hideEmptyContainers &&
        _cachedIsolatedFlowId == effectiveIsolatedFlowId &&
        _cachedProjectImpactedKeys != null &&
        _cachedProjectImpactedKeys!.length == projectImpactedKeys.length &&
        _cachedProjectImpactedKeys!.containsAll(projectImpactedKeys)) {
      return existing;
    }
    final built = ArchitecturePlanBuilder.build(
      catalog,
      groupingMode: _groupingMode,
      filter: activeFilters,
      hideEmptyContainers: _hideEmptyContainers,
      activeFlowId: effectiveIsolatedFlowId,
      projectImpactedKeys: projectImpactedKeys,
    );
    _cachedGraph = built;
    _cachedCatalog = catalog;
    _cachedGroupingMode = _groupingMode;
    _cachedFilters = activeFilters;
    _cachedHideEmpty = _hideEmptyContainers;
    _cachedIsolatedFlowId = effectiveIsolatedFlowId;
    _cachedProjectImpactedKeys = projectImpactedKeys;
    return built;
  }

  _PlanHistoryEntry _captureHistoryEntry() => _PlanHistoryEntry(
    groupingMode: _groupingMode,
    zoomDepth: _zoomDepth,
    filters: _filters,
    layoutPlan: _layoutPlan,
    focusNodeId: _focusNodeId,
    activeFlowId: _activeFlowId,
    showEdges: _showEdges,
    hideEmptyContainers: _hideEmptyContainers,
  );

  void _pushHistory() {
    final current = _captureHistoryEntry();
    if (_historyBack.isNotEmpty && _historyBack.last == current) return;
    _historyBack.add(current);
    if (_historyBack.length > _maxHistory) {
      _historyBack.removeAt(0);
    }
    _historyForward.clear();
  }

  void _applyHistoryEntry(_PlanHistoryEntry entry) {
    setState(() {
      _groupingMode = entry.groupingMode;
      _zoomDepth = entry.zoomDepth;
      _filters = entry.filters;
      _layoutPlan = entry.layoutPlan;
      _searchCtrl.text = entry.filters.searchQuery;
      _focusNodeId = entry.focusNodeId;
      _activeFlowId = entry.activeFlowId;
      _showEdges = entry.showEdges;
      _hideEmptyContainers = entry.hideEmptyContainers;
      _selectedNodeId = null;
      _selectedEdgeId = null;
    });
    _resetZoom();
  }

  void _goHistoryBack() {
    if (_historyBack.isEmpty) return;
    _historyForward.add(_captureHistoryEntry());
    final prev = _historyBack.removeLast();
    _applyHistoryEntry(prev);
  }

  void _goHistoryForward() {
    if (_historyForward.isEmpty) return;
    _historyBack.add(_captureHistoryEntry());
    final next = _historyForward.removeLast();
    _applyHistoryEntry(next);
  }

  void _fitToScreen() {
    Tooltip.dismissAllToolTips();
    _canvasKey.currentState?.fitContentToViewport(
      viewportSize: _canvasViewportSize,
    );
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final primaryFocus = FocusManager.instance.primaryFocus;
    final isTyping =
        primaryFocus?.context?.widget is EditableText ||
        (primaryFocus?.context?.findAncestorWidgetOfExactType<EditableText>() !=
            null);

    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;

    if (ctrl && key == LogicalKeyboardKey.keyF) {
      _searchFocusNode.requestFocus();
      return KeyEventResult.handled;
    }
    if (alt && key == LogicalKeyboardKey.arrowLeft) {
      _goHistoryBack();
      return KeyEventResult.handled;
    }
    if (alt && key == LogicalKeyboardKey.arrowRight) {
      _goHistoryForward();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      if (_selectedNodeId != null || _selectedEdgeId != null) {
        setState(() {
          _selectedNodeId = null;
          _selectedEdgeId = null;
        });
        return KeyEventResult.handled;
      }
      if (_filters.hasPivotScope || _filters.hasPathScope) {
        _pushHistory();
        setState(() {
          _filters = _filters.copyWith(
            pivotEntityKeys: const <String>{},
            clearPathSourceEntityKey: true,
            clearPathTargetEntityKey: true,
          );
        });
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    if (!isTyping && !ctrl && !alt) {
      if (key == LogicalKeyboardKey.digit0 ||
          key == LogicalKeyboardKey.numpad0) {
        _fitToScreen();
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.digit1 ||
          key == LogicalKeyboardKey.numpad1) {
        _resetZoom(deferToNextFrame: false);
        return KeyEventResult.handled;
      }
      if (key == LogicalKeyboardKey.keyI) {
        setState(() => _outlinerVisible = !_outlinerVisible);
        return KeyEventResult.handled;
      }
    }
    return KeyEventResult.ignored;
  }

  @override
  void initState() {
    super.initState();
    final catalog = widget.controller.domainCatalog;
    final hasExplicitFocus =
        (widget.initialDomainId != null &&
            widget.initialDomainId!.trim().isNotEmpty) ||
        (widget.initialBoundedContextId != null &&
            widget.initialBoundedContextId!.trim().isNotEmpty) ||
        (widget.initialSearchQuery != null &&
            widget.initialSearchQuery!.trim().isNotEmpty);
    if (hasExplicitFocus) {
      final initDom = widget.initialDomainId?.trim();
      final initBc = widget.initialBoundedContextId?.trim();
      final initSearch = widget.initialSearchQuery?.trim() ?? '';
      _filters = ArchitecturePlanFilter(
        domainIds: initDom != null && initDom.isNotEmpty
            ? <String>{initDom}
            : const <String>{},
        boundedContextIds: initBc != null && initBc.isNotEmpty
            ? <String>{initBc}
            : const <String>{},
        searchQuery: initSearch,
      );
      if (initSearch.isNotEmpty) {
        _searchCtrl.text = initSearch;
      }
      if (initBc != null && initBc.isNotEmpty) {
        _zoomDepth = PlanZoomDepth.l3Applications;
      } else if (initSearch.isNotEmpty) {
        _zoomDepth = PlanZoomDepth.l2BoundedContexts;
      }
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
    _searchFocusNode.dispose();
    _viewFocusNode.dispose();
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

    Tooltip.dismissAllToolTips();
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

  void _resetZoom({bool deferToNextFrame = true}) {
    Tooltip.dismissAllToolTips();
    void applyCenter() {
      if (!mounted) return;
      final canvasState = _canvasKey.currentState;
      if (canvasState != null) {
        canvasState.centerContentInViewport(
          targetScale: 1.0,
          viewportSize: _canvasViewportSize,
        );
      } else {
        _transformCtrl.value = Matrix4.identity();
      }
    }

    if (deferToNextFrame) {
      WidgetsBinding.instance.addPostFrameCallback((_) => applyCenter());
    } else {
      applyCenter();
    }
  }

  void _applyProfileFields(PlanViewProfile profile, DomainCatalog catalog) {
    final sanitized = profile.filters.sanitizedFor(catalog);
    _groupingMode = profile.groupingMode;
    _zoomDepth = profile.zoomDepth;
    _filters = sanitized;
    _layoutPlan = profile.layoutPlan;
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
      _layoutPlan = PlanLayoutPlan.empty;
      _moveBoxesMode = false;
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
    layoutPlan: _layoutPlan,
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
        PlanGroupingMode.byApplication => 'Applications',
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

  void _centerOnEntity(String canonicalKey) {
    if (canonicalKey.trim().isEmpty) return;
    _pushHistory();
    final alreadyPivot =
        _filters.pivotEntityKeys.length == 1 &&
        _filters.pivotEntityKeys.contains(canonicalKey);
    setState(() {
      if (alreadyPivot) {
        _filters = _filters.copyWith(pivotEntityKeys: const <String>{});
      } else {
        final isApp =
            canonicalKey.startsWith('app:') || canonicalKey.startsWith('c4:');
        if (isApp) {
          _groupingMode = PlanGroupingMode.byApplication;
          if (_zoomDepth.depth < PlanZoomDepth.l3Applications.depth) {
            _zoomDepth = PlanZoomDepth.l3Applications;
          }
        } else if (_zoomDepth.depth < PlanZoomDepth.l3Applications.depth) {
          _zoomDepth = PlanZoomDepth.l3Applications;
        }
        _filters = _filters.copyWith(
          pivotEntityKeys: <String>{canonicalKey},
          neighborhoodHops: _filters.neighborhoodHops == 0
              ? 1
              : _filters.neighborhoodHops,
          deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
          clearPathSourceEntityKey: true,
          clearPathTargetEntityKey: true,
        );
        _focusNodeId = null;
      }
    });
    _resetZoom();
  }

  void _togglePinEntity(String canonicalKey) {
    if (canonicalKey.trim().isEmpty) return;
    final nextPinned = Set<String>.of(_filters.pinnedEntityKeys);
    final nextHidden = Set<String>.of(_filters.hiddenEntityKeys);
    if (!nextPinned.add(canonicalKey)) {
      nextPinned.remove(canonicalKey);
    } else {
      nextHidden.remove(canonicalKey);
    }
    setState(() {
      _filters = _filters.copyWith(
        pinnedEntityKeys: nextPinned,
        hiddenEntityKeys: nextHidden,
      );
    });
  }

  void _hideEntity(String canonicalKey) {
    if (canonicalKey.trim().isEmpty) return;
    final nextHidden = Set<String>.of(_filters.hiddenEntityKeys)
      ..add(canonicalKey);
    final nextPinned = Set<String>.of(_filters.pinnedEntityKeys)
      ..remove(canonicalKey);
    setState(() {
      _filters = _filters.copyWith(
        hiddenEntityKeys: nextHidden,
        pinnedEntityKeys: nextPinned,
      );
      if (_selectedNodeId != null) {
        _selectedNodeId = null;
      }
    });
  }

  void _expandEntityNeighbors(String canonicalKey) {
    if (canonicalKey.trim().isEmpty) return;
    final nextExpanded = Set<String>.of(_filters.expandedNeighborKeys)
      ..add(canonicalKey);
    setState(() {
      _filters = _filters.copyWith(expandedNeighborKeys: nextExpanded);
    });
  }

  void _setPathSource(String canonicalKey) {
    if (canonicalKey.trim().isEmpty) return;
    setState(() {
      _filters = _filters.copyWith(
        pathSourceEntityKey: canonicalKey,
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
        pivotEntityKeys: const <String>{},
      );
      _focusNodeId = null;
    });
    if (_filters.pathTargetEntityKey == null) {
      _showFeedback(
        'Départ (A) défini. Sélectionnez maintenant une arrivée (→ Chemin B).',
      );
    }
  }

  void _setPathTarget(String canonicalKey) {
    if (canonicalKey.trim().isEmpty) return;
    setState(() {
      _filters = _filters.copyWith(
        pathTargetEntityKey: canonicalKey,
        deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
        pivotEntityKeys: const <String>{},
      );
      _focusNodeId = null;
    });
    if (_filters.pathSourceEntityKey == null) {
      _showFeedback(
        'Arrivée (B) définie. Sélectionnez maintenant un départ (Chemin A →).',
      );
    }
  }

  void _applyLens(PlanLensPreset preset) {
    _pushHistory();
    setState(() {
      _groupingMode = preset.groupingMode;
      _zoomDepth = preset.zoomDepth;
      _filters = preset.filter;
      _searchCtrl.text = preset.filter.searchQuery;
      _showEdges = preset.showEdges;
      _hideEmptyContainers = preset.hideEmptyContainers;
      _focusNodeId = null;
      _selectedNodeId = null;
      _selectedEdgeId = null;
      _activeFlowId = null;
    });
    _resetZoom();
    _showFeedback('Vue rapide appliquée : ${preset.label}');
  }

  void _handleNodeDragged(PlanNode node, Offset sceneDelta) {
    final key = node.canonicalEntityKey ?? node.id;
    final prev = _layoutPlan.manualOffsets[key] ?? const PlanLayoutOffset(0, 0);
    final nextMap = Map<String, PlanLayoutOffset>.of(_layoutPlan.manualOffsets);
    nextMap[key] = PlanLayoutOffset(
      prev.dx + sceneDelta.dx,
      prev.dy + sceneDelta.dy,
    );
    setState(() {
      _layoutPlan = _layoutPlan.copyWith(manualOffsets: nextMap);
    });
  }

  void _handleEdgeHandleDragged(String handleKey, Offset sceneDelta) {
    final prev =
        _layoutPlan.manualEdgeHandles[handleKey] ??
        const PlanLayoutOffset(0, 0);
    final nextMap = Map<String, PlanLayoutOffset>.of(
      _layoutPlan.manualEdgeHandles,
    );
    nextMap[handleKey] = PlanLayoutOffset(
      prev.dx + sceneDelta.dx,
      prev.dy + sceneDelta.dy,
    );
    setState(() {
      _layoutPlan = _layoutPlan.copyWith(manualEdgeHandles: nextMap);
    });
  }

  void _handleEdgeHandleReset(String handleKey) {
    if (!_layoutPlan.manualEdgeHandles.containsKey(handleKey)) return;
    _pushHistory();
    final nextMap = Map<String, PlanLayoutOffset>.of(
      _layoutPlan.manualEdgeHandles,
    )..remove(handleKey);
    setState(() {
      _layoutPlan = _layoutPlan.copyWith(manualEdgeHandles: nextMap);
    });
  }

  void _applyNlOrAiResult(PlanNlQueryResult result) {
    _pushHistory();
    setState(() {
      _groupingMode = result.groupingMode;
      _zoomDepth = result.zoomDepth;
      _filters = result.filter;
      if (result.layoutPlan != null) {
        _layoutPlan = result.layoutPlan!;
      }
      _searchCtrl.text = result.filter.searchQuery;
      if (result.showEdges != null) _showEdges = result.showEdges!;
      if (result.hideEmptyContainers != null) {
        _hideEmptyContainers = result.hideEmptyContainers!;
      }
      if (result.clearActiveFlowId) {
        _activeFlowId = null;
      } else if (result.activeFlowId != null) {
        _activeFlowId = result.activeFlowId;
      }
      _focusNodeId = null;
      _selectedNodeId = null;
      _selectedEdgeId = null;
    });
    _resetZoom();
    if (result.aiMessage != null && result.aiMessage!.trim().isNotEmpty) {
      _showFeedback('Vue IA appliquée.');
    }
  }

  Future<void> _openNlLensDialog(
    PlanZoomDepth effectiveZoomDepth, {
    String? initialPrompt,
    bool autoSubmitAi = false,
  }) async {
    if (_aiChatVisible) {
      setState(() => _aiChatVisible = false);
    }
    final result = await showPlanNlLensDialog(
      context: context,
      catalog: widget.controller.domainCatalog,
      currentGroupingMode: _groupingMode,
      currentZoomDepth: effectiveZoomDepth,
      initialPrompt: initialPrompt,
      autoSubmitAi: autoSubmitAi,
      onAskAi: ({required prompt, required history, required onProgress}) =>
          widget.controller.askArchitecturePlanAi(
            prompt: prompt,
            currentGroupingMode: _groupingMode,
            currentZoomDepth: effectiveZoomDepth,
            currentFilters: _filters,
            showEdges: _showEdges,
            hideEmptyContainers: _hideEmptyContainers,
            activeFlowId: _activeFlowId,
            currentLayoutPlan: _layoutPlan,
            history: history,
            onProgress: onProgress,
          ),
    );
    if (result == null || !mounted) return;
    _applyNlOrAiResult(result);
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
        final activeProject = widget.controller.project;
        final projectImpactedKeys = _resolveProjectImpactedKeys(
          activeProject,
          catalog,
        );
        final activeFilters = _filters.sanitizedFor(catalog);

        final graph = _getOrBuildGraph(
          catalog,
          activeFilters,
          projectImpactedKeys,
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
              layoutPlan: _layoutPlan,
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
        widget.controller.updateArchitecturePlanSnapshot(
          ArchitecturePlanViewSnapshot(
            isLive: true,
            groupingMode: _groupingMode,
            zoomDepth: effectiveZoomDepth,
            filters: activeFilters,
            activeFlowId: activeFlow?.id,
            focusNodeId: effectiveFocusNodeId,
            selectedNodeId: selectedNode?.id,
            selectedEdgeId: selectedEdge?.id,
            showEdges: _showEdges,
            hideEmptyContainers: _hideEmptyContainers,
            inspectorVisible: _inspectorVisible,
            zoomScale: double.parse(_zoomScale.toStringAsFixed(2)),
            activeProfileId: activeProfile?.id,
            activeProfileName: activeProfile?.name,
            isProfileDirty: isActiveProfileDirty,
          ),
          notify: false,
        );
        final canResetView =
            _groupingMode != PlanGroupingMode.byCapability ||
            effectiveZoomDepth != PlanZoomDepth.l1DomainsCapabilities ||
            activeFilters.hasAnyFilter ||
            _layoutPlan.isNotEmpty ||
            activeFlow != null ||
            effectiveFocusNodeId != null ||
            !_showEdges ||
            _hideEmptyContainers ||
            (_zoomScale - 1.0).abs() >= 0.015;

        return Focus(
          focusNode: _viewFocusNode,
          onKeyEvent: _handleKeyEvent,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Barre d'outils principale (Historique, Mode, Profondeur, Parcours, Zoom)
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
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Historique navigation (← / →)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              key: const ValueKey('plan-history-back-btn'),
                              tooltip: 'Vue précédente (Alt+←)',
                              visualDensity: VisualDensity.compact,
                              iconSize: 18,
                              onPressed:
                                  _historyBack.isEmpty ? null : _goHistoryBack,
                              icon: const Icon(Icons.arrow_back_rounded),
                            ),
                            IconButton(
                              key: const ValueKey('plan-history-forward-btn'),
                              tooltip: 'Vue suivante (Alt+→)',
                              visualDensity: VisualDensity.compact,
                              iconSize: 18,
                              onPressed: _historyForward.isEmpty
                                  ? null
                                  : _goHistoryForward,
                              icon: const Icon(Icons.arrow_forward_rounded),
                            ),
                          ],
                        ),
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
                          onSelectionChanged: (s) {
                            _pushHistory();
                            setState(() {
                              _groupingMode = s.first;
                              _focusNodeId = null;
                              _selectedNodeId = null;
                              _selectedEdgeId = null;
                            });
                            _resetZoom();
                          },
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
                                } else if (_filters.isolateActiveFlow) {
                                  _filters = _filters.copyWith(
                                    isolateActiveFlow: false,
                                  );
                                }
                              }),
                            ),
                          ),
                        ),
                      if (activeFlow != null)
                        FilterChip(
                          key: const ValueKey('plan-isolate-flow-toggle'),
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(
                            Icons.filter_center_focus_rounded,
                            size: 14,
                          ),
                          label: const Text('Isoler parcours'),
                          tooltip:
                              'Masquer toutes les boîtes qui ne participent pas au parcours actif',
                          selected: activeFilters.isolateActiveFlow,
                          onSelected: (v) => setState(() {
                            _filters = activeFilters.copyWith(
                              isolateActiveFlow: v,
                            );
                          }),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      PlanLensesButton(
                        onApplyLens: _applyLens,
                        onResetStandard: _resetViewToStandard,
                      ),
                      Tooltip(
                        message: 'Composer une vue en langage naturel',
                        child: OutlinedButton.icon(
                          key: const ValueKey('plan-nl-lens-btn'),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          onPressed: () =>
                              _openNlLensDialog(effectiveZoomDepth),
                          icon: const Icon(
                            Icons.auto_awesome_rounded,
                            size: 15,
                          ),
                          label: const Text('Vue IA'),
                        ),
                      ),
                      Tooltip(
                        message: _outlinerVisible
                            ? 'Masquer l’inventaire de curation'
                            : 'Afficher l’inventaire (cocher / masquer / centrer boîte par boîte)',
                        child: FilterChip(
                          key: const ValueKey('plan-outliner-toggle-btn'),
                          avatar: const Icon(Icons.checklist_rounded, size: 15),
                          label: const Text('Inventaire'),
                          selected: _outlinerVisible,
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) =>
                              setState(() => _outlinerVisible = v),
                        ),
                      ),
                      FilterChip(
                        key: const ValueKey('plan-auto-layout-toggle'),
                        avatar: const Icon(
                          Icons.auto_fix_high_outlined,
                          size: 15,
                        ),
                        label: const Text('Auto-disposition'),
                        tooltip:
                            'Organise automatiquement les boîtes par flux pour limiter les croisements',
                        selected: _autoLayout,
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) {
                          setState(() => _autoLayout = v);
                          _resetZoom();
                        },
                      ),
                      Tooltip(
                        message:
                            'Algorithme géométrique de disposition (${_layoutPlan.algorithm.description})',
                        child: Container(
                          height: 30,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(
                            border: Border.all(color: colors.outlineVariant),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<PlanLayoutAlgorithm>(
                              key: const ValueKey('plan-algorithm-dropdown'),
                              value: _layoutPlan.algorithm,
                              isDense: true,
                              style: theme.textTheme.labelMedium,
                              items: [
                                for (final algo in PlanLayoutAlgorithm.values)
                                  DropdownMenuItem<PlanLayoutAlgorithm>(
                                    value: algo,
                                    child: Text('Algo : ${algo.shortLabel}'),
                                  ),
                              ],
                              onChanged: (nextAlgo) {
                                if (nextAlgo == null ||
                                    nextAlgo == _layoutPlan.algorithm) {
                                  return;
                                }
                                _pushHistory();
                                setState(() {
                                  _layoutPlan = _layoutPlan.copyWith(
                                    algorithm: nextAlgo,
                                  );
                                });
                                _resetZoom();
                              },
                            ),
                          ),
                        ),
                      ),
                      Tooltip(
                        message:
                            'Basculer l’orientation Haut → Bas / Gauche → Droite (${_layoutPlan.orientation.label})',
                        child: OutlinedButton.icon(
                          key: const ValueKey('plan-orientation-toggle-btn'),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 6,
                            ),
                          ),
                          onPressed: () {
                            _pushHistory();
                            final next =
                                _layoutPlan.orientation ==
                                    PlanLayoutOrientation.topToBottom
                                ? PlanLayoutOrientation.leftToRight
                                : PlanLayoutOrientation.topToBottom;
                            setState(() {
                              _layoutPlan = _layoutPlan.copyWith(
                                orientation: next,
                              );
                            });
                            _resetZoom();
                          },
                          icon: Icon(
                            _layoutPlan.orientation ==
                                    PlanLayoutOrientation.leftToRight
                                ? Icons.view_column_outlined
                                : Icons.view_agenda_outlined,
                            size: 15,
                          ),
                          label: Text(_layoutPlan.orientation.label),
                        ),
                      ),
                      Tooltip(
                        message: _aiChatVisible
                            ? 'Masquer le panneau Chat Layout & Vue IA'
                            : 'Ouvre le Chat Layout & Vue IA : audite la vue, compare les 5 algorithmes, pose des questions interactives (VibeAskUserCard) et applique en direct',
                        child: FilledButton.tonalIcon(
                          key: const ValueKey('plan-ai-layout-btn'),
                          style: FilledButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: _aiChatVisible
                                ? colors.primaryContainer
                                : null,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          onPressed: () {
                            setState(() {
                              if (_aiChatVisible) {
                                _aiChatVisible = false;
                              } else {
                                _aiChatVisible = true;
                                _aiChatAutoToken++;
                                _aiChatAutoPrompt =
                                    'Audite la lisibilité de cette vue avec audit_plan_readability, compare les 5 algorithmes de disposition, pose-moi les questions clés si le mode questionnement est actif ou optimise la mise en page avec propose_plan_layout.';
                              }
                            });
                          },
                          icon: const Icon(
                            Icons.auto_fix_high_rounded,
                            size: 15,
                          ),
                          label: const Text('Layout IA'),
                        ),
                      ),
                      Tooltip(
                        message:
                            'Promeut automatiquement les hubs très connectés (≥ 4 liens) en Rails Transverses répartis sur les bords (Haut, Bas, Gauche, Droite)',
                        child: FilterChip(
                          key: const ValueKey('plan-hub-rail-toggle'),
                          avatar: const Icon(Icons.hub_outlined, size: 14),
                          label: const Text('Rail Hubs'),
                          selected:
                              _layoutPlan.autoDetectHubRail ||
                              _layoutPlan.allHubRailEntityKeys.isNotEmpty,
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) {
                            _pushHistory();
                            setState(() {
                              _layoutPlan = _layoutPlan.copyWith(
                                autoDetectHubRail: v,
                                hubRailEntityKeys: v
                                    ? _layoutPlan.hubRailEntityKeys
                                    : const <String>{},
                                hubRailSides: v
                                    ? _layoutPlan.hubRailSides
                                    : const <String, PlanHubRailSide>{},
                                edgeCurveStyle: v
                                    ? PlanEdgeCurveStyle.orthogonal
                                    : _layoutPlan.edgeCurveStyle,
                              );
                            });
                            _resetZoom();
                          },
                        ),
                      ),
                      if (_showEdges)
                        Tooltip(
                          message:
                              'Mode épuré : garde les flèches propres et n’affiche les pastilles d’étiquettes qu’au survol ou à la sélection',
                          child: FilterChip(
                            key: const ValueKey('plan-clean-labels-toggle'),
                            avatar: const Icon(
                              Icons.label_off_outlined,
                              size: 14,
                            ),
                            label: const Text('Épuré'),
                            selected: _layoutPlan.edgeLabelsOnHoverOnly,
                            visualDensity: VisualDensity.compact,
                            onSelected: (v) {
                              _pushHistory();
                              setState(() {
                                _layoutPlan = _layoutPlan.copyWith(
                                  edgeLabelsOnHoverOnly: v,
                                );
                              });
                            },
                          ),
                        ),
                      Tooltip(
                        message: _moveBoxesMode
                            ? 'Désactiver le déplacement manuel des boîtes'
                            : 'Activer le déplacement manuel des boîtes par drag-and-drop',
                        child: FilterChip(
                          key: const ValueKey('plan-move-boxes-toggle'),
                          avatar: const Icon(Icons.open_with_rounded, size: 14),
                          label: const Text('Déplacer'),
                          selected: _moveBoxesMode,
                          visualDensity: VisualDensity.compact,
                          onSelected: (v) =>
                              setState(() => _moveBoxesMode = v),
                        ),
                      ),
                      if (_layoutPlan.isNotEmpty)
                        Tooltip(
                          message:
                              'Réinitialiser les couloirs IA, tailles par boîte et positions manuelles',
                          child: TextButton.icon(
                            key: const ValueKey('plan-reset-layout-btn'),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: () {
                              _pushHistory();
                              setState(() {
                                _layoutPlan = PlanLayoutPlan.empty;
                                _moveBoxesMode = false;
                              });
                              _resetZoom();
                            },
                            icon: const Icon(Icons.restart_alt_rounded, size: 15),
                            label: const Text('Réinit. layout'),
                          ),
                        ),
                      FilterChip(
                        key: const ValueKey('plan-edges-toggle'),
                        label: const Text('Flux & Relations'),
                        selected: _showEdges,
                        visualDensity: VisualDensity.compact,
                        onSelected: (v) => setState(() => _showEdges = v),
                      ),
                      if (_showEdges)
                        Tooltip(
                          message: activeFilters.edgeHoverVisibility.description,
                          child: DropdownButtonHideUnderline(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    activeFilters.edgeHoverVisibility !=
                                        PlanEdgeHoverVisibility.always
                                    ? colors.primaryContainer.withValues(
                                        alpha: 0.45,
                                      )
                                    : colors.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color:
                                      activeFilters.edgeHoverVisibility !=
                                          PlanEdgeHoverVisibility.always
                                      ? colors.primary
                                      : colors.outlineVariant,
                                ),
                              ),
                              child: DropdownButton<PlanEdgeHoverVisibility>(
                                key: const ValueKey(
                                  'plan-edge-hover-mode-dropdown',
                                ),
                                value: activeFilters.edgeHoverVisibility,
                                isDense: true,
                                items: [
                                  for (final m
                                      in PlanEdgeHoverVisibility.values)
                                    DropdownMenuItem<PlanEdgeHoverVisibility>(
                                      value: m,
                                      child: Text(
                                        'Liens : ${m.shortLabel}',
                                        style: theme.textTheme.labelMedium,
                                      ),
                                    ),
                                ],
                                onChanged: (next) {
                                  if (next == null) return;
                                  _pushHistory();
                                  setState(() {
                                    _filters = activeFilters.copyWith(
                                      edgeHoverVisibility: next,
                                    );
                                  });
                                },
                              ),
                            ),
                          ),
                        ),
                      if (_showEdges)
                        Tooltip(
                          message: _layoutPlan.edgeCurveStyle.description,
                          child: DropdownButtonHideUnderline(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    _layoutPlan.edgeCurveStyle !=
                                        PlanEdgeCurveStyle.cubic
                                    ? colors.primaryContainer.withValues(
                                        alpha: 0.45,
                                      )
                                    : colors.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color:
                                      _layoutPlan.edgeCurveStyle !=
                                          PlanEdgeCurveStyle.cubic
                                      ? colors.primary
                                      : colors.outlineVariant,
                                ),
                              ),
                              child: DropdownButton<PlanEdgeCurveStyle>(
                                key: const ValueKey('plan-edge-curve-dropdown'),
                                value: _layoutPlan.edgeCurveStyle,
                                isDense: true,
                                items: [
                                  for (final st in PlanEdgeCurveStyle.values)
                                    DropdownMenuItem<PlanEdgeCurveStyle>(
                                      value: st,
                                      child: Text(
                                        'Courbe : ${st.shortLabel}',
                                        style: theme.textTheme.labelMedium,
                                      ),
                                    ),
                                ],
                                onChanged: (next) {
                                  if (next == null) return;
                                  _pushHistory();
                                  setState(() {
                                    _layoutPlan = _layoutPlan.copyWith(
                                      edgeCurveStyle: next,
                                    );
                                  });
                                },
                              ),
                            ),
                          ),
                        ),
                      if (_showEdges &&
                          (_layoutPlan.edgeCurveStyle ==
                                  PlanEdgeCurveStyle.cubic ||
                              _layoutPlan.edgeCurveStyle ==
                                  PlanEdgeCurveStyle.quadratic))
                        Tooltip(
                          message: 'Amplitude / tension des courbes de Bézier',
                          child: DropdownButtonHideUnderline(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              decoration: BoxDecoration(
                                color:
                                    (_layoutPlan.edgeCurvature - 1.0).abs() >=
                                        0.01
                                    ? colors.primaryContainer.withValues(
                                        alpha: 0.45,
                                      )
                                    : colors.surface,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color:
                                      (_layoutPlan.edgeCurvature - 1.0).abs() >=
                                          0.01
                                      ? colors.primary
                                      : colors.outlineVariant,
                                ),
                              ),
                              child: DropdownButton<double>(
                                key: const ValueKey(
                                  'plan-edge-curvature-dropdown',
                                ),
                                value: _layoutPlan.edgeCurvature <= 0.7
                                    ? 0.5
                                    : (_layoutPlan.edgeCurvature >= 1.3
                                          ? 1.5
                                          : 1.0),
                                isDense: true,
                                items: [
                                  DropdownMenuItem<double>(
                                    value: 0.5,
                                    child: Text(
                                      'Tension : Tendue',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                                  DropdownMenuItem<double>(
                                    value: 1.0,
                                    child: Text(
                                      'Tension : Normale',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                                  DropdownMenuItem<double>(
                                    value: 1.5,
                                    child: Text(
                                      'Tension : Ample',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                                ],
                                onChanged: (next) {
                                  if (next == null) return;
                                  _pushHistory();
                                  setState(() {
                                    _layoutPlan = _layoutPlan.copyWith(
                                      edgeCurvature: next,
                                    );
                                  });
                                },
                              ),
                            ),
                          ),
                        ),
                      Tooltip(
                        message: activeFilters.cardSizeMode.description,
                        child: DropdownButtonHideUnderline(
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color:
                                  activeFilters.cardSizeMode !=
                                      PlanCardSizeMode.comfortable
                                  ? colors.primaryContainer.withValues(
                                      alpha: 0.45,
                                    )
                                  : colors.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color:
                                    activeFilters.cardSizeMode !=
                                        PlanCardSizeMode.comfortable
                                    ? colors.primary
                                    : colors.outlineVariant,
                              ),
                            ),
                            child: DropdownButton<PlanCardSizeMode>(
                              key: const ValueKey('plan-card-size-dropdown'),
                              value: activeFilters.cardSizeMode,
                              isDense: true,
                              items: [
                                for (final sz in PlanCardSizeMode.values)
                                  DropdownMenuItem<PlanCardSizeMode>(
                                    value: sz,
                                    child: Text(
                                      'Cartes : ${sz.shortLabel}',
                                      style: theme.textTheme.labelMedium,
                                    ),
                                  ),
                              ],
                              onChanged: (next) {
                                if (next == null) return;
                                _pushHistory();
                                setState(() {
                                  _filters = activeFilters.copyWith(
                                    cardSizeMode: next,
                                  );
                                });
                              },
                            ),
                          ),
                        ),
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
                        key: const ValueKey('plan-zoom-fit-btn'),
                        tooltip: 'Ajuster à l’écran (touche 0)',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: _fitToScreen,
                        icon: const Icon(Icons.fit_screen_rounded),
                      ),
                      IconButton(
                        key: const ValueKey('plan-zoom-reset-btn'),
                        tooltip: 'Recentrer le graphe à 100 % (touche 1)',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () => _resetZoom(deferToNextFrame: false),
                        icon: const Icon(Icons.center_focus_strong_outlined),
                      ),
                      IconButton(
                        key: const ValueKey('plan-export-btn'),
                        tooltip: 'Exporter la vue courante (Mermaid / PNG HD)',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () => showPlanExportDialog(
                          context: context,
                          graph: graph,
                          focusNode: focusNode,
                          zoomDepth: effectiveZoomDepth,
                          canvasBoundaryKey:
                              _canvasKey.currentState?.exportBoundaryKey,
                        ),
                        icon: const Icon(Icons.ios_share_rounded),
                      ),
                      IconButton(
                        key: const ValueKey('plan-toggle-inspector-btn'),
                        tooltip: (!_aiChatVisible && _inspectorVisible)
                            ? 'Masquer l’inspecteur'
                            : 'Afficher l’inspecteur',
                        visualDensity: VisualDensity.compact,
                        iconSize: 18,
                        onPressed: () => setState(() {
                          if (_aiChatVisible) {
                            _aiChatVisible = false;
                            _inspectorVisible = true;
                          } else {
                            _inspectorVisible = !_inspectorVisible;
                          }
                        }),
                        icon: Icon(
                          (!_aiChatVisible && _inspectorVisible)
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
              searchFocusNode: _searchFocusNode,
              stats: graph.stats,
              activeProjectName: activeProject?.name,
              onSwitchToApplicationView: () {
                _pushHistory();
                setState(() {
                  _groupingMode = PlanGroupingMode.byApplication;
                  if (_zoomDepth.depth < PlanZoomDepth.l3Applications.depth) {
                    _zoomDepth = PlanZoomDepth.l3Applications;
                  }
                  _focusNodeId = null;
                });
                _resetZoom();
              },
              onFiltersChanged: (next) {
                final scopeChanged =
                    next.copyWith(searchQuery: _filters.searchQuery) !=
                    _filters;
                if (scopeChanged) _pushHistory();
                setState(() {
                  _filters = next;
                  if (scopeChanged) {
                    _focusNodeId = null;
                  }
                });
              },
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

            // Corps principal : Outliner (optionnel) + Canevas poupées russes + Inspecteur latéral
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_outlinerVisible)
                    PlanOutlinerPanel(
                      catalog: catalog,
                      filters: activeFilters,
                      selectedNode: selectedNode,
                      onFiltersChanged: (next) => setState(() {
                        _filters = next;
                      }),
                      onCenterOnEntity: _centerOnEntity,
                      onFocusEntityOnCanvas: (cKey) {
                        final target = graph.firstNodeByCanonicalKey(cKey);
                        if (target == null) return;
                        setState(() {
                          _selectedNodeId = target.id;
                          _selectedEdgeId = null;
                          _inspectorVisible = true;
                        });
                      },
                      onClose: () => setState(() => _outlinerVisible = false),
                    ),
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
                          autoLayout: _autoLayout,
                          zoomScale: _zoomScale,
                          edgeRollupLevel: activeFilters.edgeRollupLevel,
                          edgeHoverVisibility:
                              activeFilters.edgeHoverVisibility,
                          cardSizeMode: activeFilters.cardSizeMode,
                          colorMode: activeFilters.colorMode,
                          layoutPlan: _layoutPlan,
                          enableBoxDrag: _moveBoxesMode,
                          onNodeDragged: _handleNodeDragged,
                          onEdgeHandleDragged: _handleEdgeHandleDragged,
                          onEdgeHandleReset: _handleEdgeHandleReset,
                          pinnedEntityKeys: activeFilters.pinnedEntityKeys,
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
                          onCenterOnNode: (node) {
                            final cKey = node.canonicalEntityKey;
                            if (cKey != null) _centerOnEntity(cKey);
                          },
                          onTogglePinNode: (node) {
                            final cKey = node.canonicalEntityKey;
                            if (cKey != null) _togglePinEntity(cKey);
                          },
                          onHideNode: (node) {
                            final cKey = node.canonicalEntityKey;
                            if (cKey != null) _hideEntity(cKey);
                          },
                          onExpandNodeNeighbors: (node) {
                            final cKey = node.canonicalEntityKey;
                            if (cKey != null) _expandEntityNeighbors(cKey);
                          },
                          onSetPathSource: (node) {
                            final cKey = node.canonicalEntityKey;
                            if (cKey != null) _setPathSource(cKey);
                          },
                          onSetPathTarget: (node) {
                            final cKey = node.canonicalEntityKey;
                            if (cKey != null) _setPathTarget(cKey);
                          },
                        );
                      },
                    ),
                  ),
                  if (_aiChatVisible)
                    PlanAiChatPanel(
                      currentAlgorithm: _layoutPlan.algorithm,
                      aiService: widget.controller.aiService,
                      autoStartAuditPrompt: _aiChatAutoPrompt,
                      autoStartToken: _aiChatAutoToken,
                      onRunTurn: ({
                        required prompt,
                        required questioningLevel,
                        required afterAskUserReply,
                        required forceFollowUpQuestions,
                        required history,
                        required onProgress,
                      }) => widget.controller.askArchitecturePlanAi(
                        prompt: prompt,
                        currentGroupingMode: _groupingMode,
                        currentZoomDepth: effectiveZoomDepth,
                        currentFilters: _filters,
                        showEdges: _showEdges,
                        hideEmptyContainers: _hideEmptyContainers,
                        activeFlowId: _activeFlowId,
                        currentLayoutPlan: _layoutPlan,
                        questioningLevel: questioningLevel,
                        afterAskUserReply: afterAskUserReply,
                        forceFollowUpQuestions: forceFollowUpQuestions,
                        history: history,
                        onProgress: onProgress,
                      ),
                      onApplyResult: _applyNlOrAiResult,
                      onSelectAlgorithm: (algo) {
                        if (algo == _layoutPlan.algorithm) return;
                        _pushHistory();
                        setState(() {
                          _layoutPlan = _layoutPlan.copyWith(algorithm: algo);
                        });
                        _resetZoom();
                      },
                      onClose: () => setState(() => _aiChatVisible = false),
                    )
                  else if (_inspectorVisible)
                    PlanInspectorPanel(
                      graph: graph,
                      focusNodeId: focusNode.id,
                      selectedNode: selectedNode,
                      selectedEdge: selectedEdge,
                      activeFlow: activeFlow,
                      filters: activeFilters,
                      layoutPlan: _layoutPlan,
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
                      onCenterOnNode: (node) {
                        final cKey = node.canonicalEntityKey;
                        if (cKey != null) _centerOnEntity(cKey);
                      },
                      onTogglePinNode: (node) {
                        final cKey = node.canonicalEntityKey;
                        if (cKey != null) _togglePinEntity(cKey);
                      },
                      onHideNode: (node) {
                        final cKey = node.canonicalEntityKey;
                        if (cKey != null) _hideEntity(cKey);
                      },
                      onExpandNodeNeighbors: (node) {
                        final cKey = node.canonicalEntityKey;
                        if (cKey != null) _expandEntityNeighbors(cKey);
                      },
                      onSetPathSource: (node) {
                        final cKey = node.canonicalEntityKey;
                        if (cKey != null) _setPathSource(cKey);
                      },
                      onSetHubRailSide: (node, side) {
                        final cKey = node.canonicalEntityKey;
                        if (cKey == null) return;
                        _pushHistory();
                        setState(() {
                          final updated = _layoutPlan.withHubRailSide(
                            cKey,
                            side,
                          );
                          _layoutPlan = side != null
                              ? updated.copyWith(
                                  edgeCurveStyle:
                                      PlanEdgeCurveStyle.orthogonal,
                                )
                              : updated;
                        });
                        _resetZoom();
                      },
                      onSetPathTarget: (node) {
                        final cKey = node.canonicalEntityKey;
                        if (cKey != null) _setPathTarget(cKey);
                      },
                      onClose: () => setState(() => _inspectorVisible = false),
                    ),
                ],
              ),
            ),
          ],
          ),
        );
      },
    );
  }
}

@immutable
class _PlanHistoryEntry {
  const _PlanHistoryEntry({
    required this.groupingMode,
    required this.zoomDepth,
    required this.filters,
    required this.layoutPlan,
    required this.focusNodeId,
    required this.activeFlowId,
    required this.showEdges,
    required this.hideEmptyContainers,
  });

  final PlanGroupingMode groupingMode;
  final PlanZoomDepth zoomDepth;
  final ArchitecturePlanFilter filters;
  final PlanLayoutPlan layoutPlan;
  final String? focusNodeId;
  final String? activeFlowId;
  final bool showEdges;
  final bool hideEmptyContainers;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is _PlanHistoryEntry &&
          other.groupingMode == groupingMode &&
          other.zoomDepth == zoomDepth &&
          other.filters == filters &&
          other.layoutPlan == layoutPlan &&
          other.focusNodeId == focusNodeId &&
          other.activeFlowId == activeFlowId &&
          other.showEdges == showEdges &&
          other.hideEmptyContainers == hideEmptyContainers;

  @override
  int get hashCode => Object.hash(
    groupingMode,
    zoomDepth,
    filters,
    layoutPlan,
    focusNodeId,
    activeFlowId,
    showEdges,
    hideEmptyContainers,
  );
}
