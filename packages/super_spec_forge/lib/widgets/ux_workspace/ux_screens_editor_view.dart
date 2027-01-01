/// Atelier structuré de l'étape UX 3 : schémas directeurs d'écrans, blueprint interactif des zones, actions RG et états UX ([UxScreensEditorView]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/business_object_spec.dart';
import '../../models/business_rule_spec.dart';
import '../../models/event_storming_spec.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_forge_stage.dart';
import '../../models/spec_vision.dart';
import '../../models/ux/ux_forge_stage.dart';
import '../../models/ux/ux_navigation_spec.dart';
import '../../models/ux/ux_screen_spec.dart';
import '../../models/ux/ux_shell_spec.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_prism_scope.dart';
import '../../services/ux_project_aggregator.dart';
import '../implementation_state_widgets.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_chat_focus.dart';
import '../spec_focus_highlight.dart';
import '../spec_split_handle.dart';
import 'ux_feature_scope_widgets.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import 'ux_screen_repositories_tab.dart';
import 'ux_super_designer_preview_dialog.dart';

/// Atelier interactif de conception des écrans applicatifs (`SCR-xxx`), de leur
/// découpage spatial cardinal (`north`, `west`, `center`, `east`, `south`), de leurs
/// liaisons aux objets métiers/attributs et de leurs actions rattachées aux règles `RG-xxx`.
class UxScreensEditorView extends StatefulWidget {
  /// Construit l'atelier d'édition des écrans UX connecté au [controller].
  const UxScreensEditorView({
    required this.controller,
    this.onJumpToSpecStage,
    this.onBeforeIntraUxNavigation,
    super.key,
  });

  /// Contrôleur principal de la forge de spécifications et du volet UX.
  final SpecForgeController controller;

  /// Callback optionnel de saut contextuel vers une étape du wizard métier ([SpecForgeStage]).
  final void Function(SpecForgeStage stage, {String? objectId})?
  onJumpToSpecStage;

  /// Callback optionnel appelé juste avant un saut contextuel interne au Wizard UX
  /// (route, écran cible) afin d'enregistrer un point de retour dans l'AppBar.
  final VoidCallback? onBeforeIntraUxNavigation;

  @override
  State<UxScreensEditorView> createState() => _UxScreensEditorViewState();
}

class _UxScreensEditorViewState extends State<UxScreensEditorView>
    with SingleTickerProviderStateMixin {
  static const double _defaultMasterWidth = 260.0;
  static const double _minMasterWidth = 180.0;
  static const double _minDetailWidth = 280.0;

  final GlobalKey _splitRowKey = GlobalKey();
  bool _onlyPendingModeration = false;
  double _masterDragOffset = SpecSplitHandle.width / 2;
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      initialIndex: widget.controller.focusedScreenTabIndex.clamp(0, 3),
      vsync: this,
    )..addListener(_onTabChanged);
  }

  void _onTabChanged() {
    widget.controller.setFocusedScreenTabIndex(_tabController.index);
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    super.dispose();
  }

  List<UxScreenSpec> _visibleScreens(
    SpecForgeProject rawProject,
    SpecForgeProject consolidatedProject,
  ) {
    final all = consolidatedProject.uxSpec.screens;
    if (widget.controller.uxScopeMode == UxWorkspaceScopeMode.wholeProject ||
        rawProject.totalFeatureCount <= 1) {
      return all;
    }
    final ownership = widget.controller.consolidatedUxOwnershipMap;
    return <UxScreenSpec>[
      for (final s in all)
        if (ownership.ownerOfScreen(s.id)?.featureId ==
            rawProject.activeFeatureId)
          s,
    ];
  }

  UxScreenSpec? _resolveSelectedScreen(List<UxScreenSpec> visibleScreens) {
    if (visibleScreens.isEmpty) return null;
    final focusedId = widget.controller.focusedScreenId;
    if (focusedId != null && focusedId.trim().isNotEmpty) {
      for (final s in visibleScreens) {
        if (s.id == focusedId) return s;
      }
      final needle = focusedId.trim().toLowerCase();
      for (final s in visibleScreens) {
        if (s.code.toLowerCase() == needle) return s;
      }
    }
    return visibleScreens.first;
  }

  UxLayoutZoneName _resolveSelectedZone(UxScreenSpec? screen) {
    final focused = widget.controller.focusedScreenZone;
    if (focused != null) return focused;
    if (screen == null) return UxLayoutZoneName.center;
    for (final z in screen.zones) {
      if (z.enabled) return z.zone;
    }
    if (screen.zones.isNotEmpty) return screen.zones.first.zone;
    return UxLayoutZoneName.center;
  }

  UxLayoutZoneName _defaultInitialZoneFor(UxScreenSpec screen) {
    for (final z in screen.zones) {
      if (z.enabled) return z.zone;
    }
    if (screen.zones.isNotEmpty) return screen.zones.first.zone;
    return UxLayoutZoneName.center;
  }

  Future<void> _replaceScreen(
    SpecForgeProject project,
    UxScreenSpec updatedScreen,
  ) async {
    final nextScreens = <UxScreenSpec>[
      for (final s in project.uxSpec.screens)
        if (s.id == updatedScreen.id) updatedScreen else s,
    ];
    await widget.controller.updateConsolidatedUxSpec(
      project.uxSpec.copyWith(screens: nextScreens),
    );
  }

  Future<void> _updateRouteShell(
    SpecForgeProject project,
    UxRouteNode route,
    String nextShellId,
  ) async {
    if (route.pageType.isModal) return;
    final nav = project.uxSpec.navigation;
    final nextRoutes = <UxRouteNode>[
      for (final r in nav.routes)
        r.id == route.id ? r.copyWith(shellId: nextShellId) : r,
    ];
    await widget.controller.updateConsolidatedUxSpec(
      project.uxSpec.copyWith(navigation: nav.copyWith(routes: nextRoutes)),
    );
  }

  void _jumpToSpecBusinessObject(String objectId) {
    final cb = widget.onJumpToSpecStage;
    if (cb == null || objectId.trim().isEmpty) return;
    final cleanId = objectId.trim();
    widget.controller.triggerFocusHighlight('object:$cleanId');
    cb(SpecForgeStage.businessObjects, objectId: cleanId);
  }

  void _jumpToSpecBusinessRule(String ruleId) {
    final cb = widget.onJumpToSpecStage;
    if (cb == null || ruleId.trim().isEmpty) return;
    final cleanId = ruleId.trim();
    widget.controller.focusBusinessRule(cleanId);
    widget.controller.triggerFocusHighlight('rule:$cleanId');
    cb(SpecForgeStage.businessRules);
  }

  void _jumpToSpecEventStormStep(String documentId, int stepNumber) {
    final cb = widget.onJumpToSpecStage;
    if (cb == null || documentId.trim().isEmpty) return;
    final cleanDocId = documentId.trim();
    widget.controller.focusEventStormSelection(
      flowId: cleanDocId,
      nodeId: '$stepNumber',
    );
    widget.controller.triggerFocusHighlight('es:$cleanDocId#$stepNumber');
    cb(SpecForgeStage.eventStorming);
  }

  void _jumpToSpecStage(SpecForgeStage stage) {
    final cb = widget.onJumpToSpecStage;
    if (cb == null) return;
    cb(stage);
  }

  void _jumpToUxRoute(
    SpecForgeProject project,
    UxRouteNode route, {
    bool preferScreen = false,
  }) {
    widget.onBeforeIntraUxNavigation?.call();
    if (preferScreen) {
      final matchedScreen = project.uxSpec.screens
          .where((s) => _screenMatchesRoute(s, route))
          .firstOrNull;
      if (matchedScreen != null) {
        widget.controller.focusUxItem(
          journeyId: widget.controller.focusedJourneyId,
          routeId: route.id,
          screenId: matchedScreen.id,
          zone: _defaultInitialZoneFor(matchedScreen),
        );
        widget.controller.triggerFocusHighlight('screen:${matchedScreen.id}');
        return;
      }
    }
    widget.controller.focusUxItem(
      journeyId: widget.controller.focusedJourneyId,
      routeId: route.id,
      screenId: widget.controller.focusedScreenId,
      zone: widget.controller.focusedScreenZone,
    );
    widget.controller.triggerFocusHighlight('route:${route.id}');
    widget.controller.goToUxStage(UxForgeStage.iaNavigation);
  }

  Future<void> _openSuperDesignerPreview(
    BuildContext context,
    SpecForgeProject project,
    UxScreenSpec screen,
  ) => showUxSuperDesignerPreviewDialog(
    context,
    workspaceRoot: widget.controller.store.rootDirectory,
    project: widget.controller.project ?? project,
    screen: screen,
    wholeProject: true,
    modelPreferences: widget.controller.modelPreferences,
  );

  Future<void> _deleteScreen(
    BuildContext context,
    SpecForgeProject project,
    UxScreenSpec target,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer l’écran ?'),
        content: Text(
          'Voulez-vous supprimer le schéma d’écran « ${target.code} — ${target.name} » ?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final nextScreens = project.uxSpec.screens
        .where((s) => s.id != target.id)
        .toList();
    await widget.controller.updateConsolidatedUxSpec(
      project.uxSpec.copyWith(screens: nextScreens),
    );
    if (!mounted) return;
    final raw = widget.controller.project;
    final consolidated = widget.controller.consolidatedUxProject;
    final remainingVisible = (raw != null && consolidated != null)
        ? _visibleScreens(raw, consolidated)
        : nextScreens;
    final fallback = remainingVisible.firstOrNull;
    widget.controller.focusUxItem(
      journeyId: widget.controller.focusedJourneyId,
      routeId: fallback != null && fallback.routeId.isNotEmpty
          ? fallback.routeId
          : widget.controller.focusedRouteId,
      screenId: fallback?.id,
      zone: fallback != null ? _defaultInitialZoneFor(fallback) : null,
    );
  }

  List<UxRouteNode> _candidateRoutesForSeeding(
    SpecForgeProject rawProject,
    SpecForgeProject consolidatedProject,
  ) {
    final allRoutes = consolidatedProject.uxSpec.navigation.routes;
    if (widget.controller.uxScopeMode == UxWorkspaceScopeMode.wholeProject ||
        rawProject.totalFeatureCount <= 1) {
      return allRoutes;
    }
    final ownership = widget.controller.consolidatedUxOwnershipMap;
    return <UxRouteNode>[
      for (final r in allRoutes)
        if (ownership.ownerOfRoute(r.id)?.featureId ==
            rawProject.activeFeatureId)
          r,
    ];
  }

  Future<void> _seedScreensFromRoutes(
    BuildContext context,
    SpecForgeProject project,
  ) async {
    final ux = project.uxSpec;
    final raw = widget.controller.project ?? project;
    final routes = _candidateRoutesForSeeding(raw, project);
    if (routes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Aucune route n’est définie à l’étape Architecture & Navigation.',
          ),
        ),
      );
      return;
    }

    final orphanRoutes = routes
        .where((r) => !ux.screens.any((s) => _screenMatchesRoute(s, r)))
        .toList();
    if (orphanRoutes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Toutes les routes disposent déjà d’un écran associé.'),
        ),
      );
      return;
    }

    final allExistingScreens = <UxScreenSpec>[
      for (final f in raw.allFeatures) ...f.uxSpec.screens,
      ...ux.screens,
    ];
    final nextScreens = List<UxScreenSpec>.from(ux.screens);
    final usedIds = <String>{for (final s in allExistingScreens) s.id};
    UxScreenSpec? firstCreated;

    for (final route in orphanRoutes) {
      final code = _nextScreenCode(<UxScreenSpec>[
        ...allExistingScreens,
        ...nextScreens,
      ]);
      final pattern = _inferPatternForRoute(route, ux.navigation);
      final slug = _slugifyIdentifier(route.title, fallback: 'screen');
      final screenId = _uniqueId('scr_$slug', usedIds);
      usedIds.add(screenId);

      final created = UxScreenSpec(
        id: screenId,
        code: code,
        name: route.title,
        routeId: route.id,
        pattern: pattern,
        purpose: 'Écran associé à la route ${route.path} (${route.title}).',
        personaIds: route.allowedPersonaIds,
        zones: UxScreenSpec.defaultZonesForPattern(pattern),
        states: UxScreenStatesSpec(
          emptyStateTitle: 'Aucune donnée à afficher sur ${route.title}',
        ),
      );
      firstCreated ??= created;
      nextScreens.add(created);
    }

    await widget.controller.updateConsolidatedUxSpec(
      ux.copyWith(screens: nextScreens),
    );
    if (!mounted || firstCreated == null) return;

    widget.controller.focusUxItem(
      journeyId: widget.controller.focusedJourneyId,
      routeId: firstCreated.routeId,
      screenId: firstCreated.id,
      zone: _defaultInitialZoneFor(firstCreated),
    );
  }

  Future<void> _openCreateScreenDialog(
    BuildContext context,
    SpecForgeProject project,
  ) async {
    final raw = widget.controller.project ?? project;
    final result = await showDialog<_ScreenMetaDialogResult>(
      context: context,
      builder: (ctx) => _ScreenMetaDialog(
        project: project,
        suggestedCode: raw.totalFeatureCount > 1
            ? UxProjectAggregator.nextScreenCode(raw)
            : null,
      ),
    );
    if (result == null || !mounted) return;
    final created = result.screen;

    final currentProject = widget.controller.consolidatedUxProject ?? project;
    final nextScreens = <UxScreenSpec>[
      ...currentProject.uxSpec.screens,
      created,
    ];
    var nextUx = currentProject.uxSpec.copyWith(screens: nextScreens);
    if (result.routeShellId != null && created.routeId.isNotEmpty) {
      final nav = nextUx.navigation;
      nextUx = nextUx.copyWith(
        navigation: nav.copyWith(
          routes: <UxRouteNode>[
            for (final r in nav.routes)
              if (r.id == created.routeId && !r.pageType.isModal)
                r.copyWith(shellId: result.routeShellId!)
              else
                r,
          ],
        ),
      );
    }
    await widget.controller.updateConsolidatedUxSpec(nextUx);
    if (!mounted) return;
    widget.controller.focusUxItem(
      journeyId: widget.controller.focusedJourneyId,
      routeId: created.routeId.isNotEmpty
          ? created.routeId
          : widget.controller.focusedRouteId,
      screenId: created.id,
      zone: _defaultInitialZoneFor(created),
    );
  }

  Future<void> _openEditScreenMetaDialog(
    BuildContext context,
    SpecForgeProject project,
    UxScreenSpec screen,
  ) async {
    final result = await showDialog<_ScreenMetaDialogResult>(
      context: context,
      builder: (ctx) => _ScreenMetaDialog(project: project, existing: screen),
    );
    if (result == null || !mounted) return;
    final updated = result.screen;

    final currentProject = widget.controller.consolidatedUxProject ?? project;
    var nextUx = currentProject.uxSpec.copyWith(
      screens: <UxScreenSpec>[
        for (final s in currentProject.uxSpec.screens)
          if (s.id == updated.id) updated else s,
      ],
    );
    if (result.routeShellId != null && updated.routeId.isNotEmpty) {
      final nav = nextUx.navigation;
      nextUx = nextUx.copyWith(
        navigation: nav.copyWith(
          routes: <UxRouteNode>[
            for (final r in nav.routes)
              if (r.id == updated.routeId && !r.pageType.isModal)
                r.copyWith(shellId: result.routeShellId!)
              else
                r,
          ],
        ),
      );
    }
    await widget.controller.updateConsolidatedUxSpec(nextUx);
    if (!mounted) return;
    widget.controller.focusUxItem(
      journeyId: widget.controller.focusedJourneyId,
      routeId: updated.routeId.isNotEmpty
          ? updated.routeId
          : widget.controller.focusedRouteId,
      screenId: updated.id,
      zone:
          widget.controller.focusedScreenZone ??
          _defaultInitialZoneFor(updated),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final rawProject = widget.controller.project;
        final project = widget.controller.consolidatedUxProject;
        if (rawProject == null || project == null) {
          return const SizedBox.shrink(key: ValueKey('ux-screens-editor-view'));
        }
        final controllerTabIndex = widget.controller.focusedScreenTabIndex
            .clamp(0, 3);
        if (_tabController.index != controllerTabIndex &&
            !_tabController.indexIsChanging) {
          _tabController.index = controllerTabIndex;
        }

        final allVisibleScreens = _visibleScreens(rawProject, project);
        final moderation = projectPrunedModeration(rawProject);
        final effectiveOnlyPending =
            _onlyPendingModeration &&
            moderation.pendingCountForKinds(
                  ProjectWizardModerationTracker.uxScreensKinds,
                ) >
                0;
        final visibleScreens = effectiveOnlyPending
            ? allVisibleScreens
                  .where(
                    (s) => moderation.hasPendingFor(
                      ReverseSpecArtifactKind.uxScreen,
                      s.id,
                    ),
                  )
                  .toList()
            : allVisibleScreens;
        final selectedScreen = _resolveSelectedScreen(visibleScreens);
        final selectedZone = _resolveSelectedZone(selectedScreen);
        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        return Container(
          key: const ValueKey('ux-screens-editor-view'),
          color: colors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildTopToolbar(
                context,
                rawProject,
                project,
                visibleScreens,
                selectedScreen,
                theme,
                colors,
              ),
              ProjectModerationBanner(
                bannerKey: const ValueKey('ux-screens-moderation-banner'),
                controller: widget.controller,
                kinds: ProjectWizardModerationTracker.uxScreensKinds,
                onlyPendingFilter: effectiveOnlyPending,
                onToggleOnlyPending: (v) =>
                    setState(() => _onlyPendingModeration = v),
              ),
              const Divider(height: 1),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final masterPane = _buildMasterList(
                      context,
                      project,
                      visibleScreens,
                      selectedScreen,
                      theme,
                      colors,
                    );
                    final detailPane = selectedScreen == null
                        ? _buildEmptyWorkspace(context, project, theme, colors)
                        : _buildDetailWorkspace(
                            context,
                            project,
                            selectedScreen,
                            selectedZone,
                            theme,
                            colors,
                          );
                    if (constraints.maxWidth >= 560) {
                      const dividerWidth = SpecSplitHandle.width;
                      final availableWidth =
                          (constraints.maxWidth - dividerWidth).clamp(
                            0.0,
                            double.infinity,
                          );
                      final maxMasterWidth = math.max(
                        _minMasterWidth,
                        availableWidth - _minDetailWidth,
                      );
                      final storedWidth =
                          widget.controller.panelWidth(
                            SpecForgeController.uxScreensMasterPanelKey,
                          ) ??
                          _defaultMasterWidth;
                      final masterWidth = storedWidth.clamp(
                        _minMasterWidth,
                        maxMasterWidth,
                      );
                      return Row(
                        key: _splitRowKey,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            key: const ValueKey('ux-screens-master-pane'),
                            width: masterWidth,
                            child: masterPane,
                          ),
                          SpecSplitHandle(
                            key: const ValueKey(
                              'ux-screens-master-split-handle',
                            ),
                            onDoubleTap: () => setState(() {
                              unawaited(
                                widget.controller.clearPanelWidth(
                                  SpecForgeController.uxScreensMasterPanelKey,
                                ),
                              );
                            }),
                            onHorizontalDragDown: (details) {
                              final box =
                                  _splitRowKey.currentContext
                                          ?.findRenderObject()
                                      as RenderBox?;
                              if (box != null) {
                                final localX = box
                                    .globalToLocal(details.globalPosition)
                                    .dx;
                                _masterDragOffset = (localX - masterWidth)
                                    .clamp(0.0, SpecSplitHandle.width);
                              } else {
                                _masterDragOffset = SpecSplitHandle.width / 2;
                              }
                            },
                            onHorizontalDragUpdate: (details) {
                              final box =
                                  _splitRowKey.currentContext
                                          ?.findRenderObject()
                                      as RenderBox?;
                              if (box == null || availableWidth <= 0) return;
                              final localX = box
                                  .globalToLocal(details.globalPosition)
                                  .dx;
                              final nextWidth = localX - _masterDragOffset;
                              final clamped = nextWidth
                                  .clamp(_minMasterWidth, maxMasterWidth)
                                  .toDouble();
                              setState(() {
                                widget.controller.setPanelWidth(
                                  SpecForgeController.uxScreensMasterPanelKey,
                                  clamped,
                                );
                              });
                            },
                            onHorizontalDragEnd: (_) => unawaited(
                              widget.controller.persistPanelWidths(),
                            ),
                          ),
                          Expanded(child: detailPane),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: math.min(160, constraints.maxHeight * 0.3),
                          child: masterPane,
                        ),
                        const Divider(height: 1),
                        Expanded(child: detailPane),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopToolbar(
    BuildContext context,
    SpecForgeProject rawProject,
    SpecForgeProject project,
    List<UxScreenSpec> visibleScreens,
    UxScreenSpec? selectedScreen,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final candidateRoutes = _candidateRoutesForSeeding(rawProject, project);
    final orphanCount = candidateRoutes
        .where(
          (r) => !project.uxSpec.screens.any((s) => _screenMatchesRoute(s, r)),
        )
        .length;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.dashboard_customize_outlined,
                    size: 20,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Écrans, Zones & Interactions',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  _CompactBadge(
                    label: visibleScreens.length == project.uxSpec.screens.length
                        ? '${visibleScreens.length}'
                        : '${visibleScreens.length}/${project.uxSpec.screens.length}',
                    backgroundColor: colors.primaryContainer,
                    foregroundColor: colors.onPrimaryContainer,
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Tooltip(
                    message: orphanCount > 0
                        ? 'Générer $orphanCount écran(s) depuis les routes non couvertes'
                        : 'Générer un écran par défaut pour chaque route sans écran',
                    child: OutlinedButton.icon(
                      key: const ValueKey('ux-seed-screens-from-routes-btn'),
                      onPressed: SpecForgePrismScope.of(context).canEdit
                          ? () => _seedScreensFromRoutes(context, project)
                          : null,
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: const Text('Créer depuis les routes'),
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('ux-add-screen-btn'),
                    onPressed: SpecForgePrismScope.of(context).canEdit
                        ? () => _openCreateScreenDialog(context, project)
                        : null,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('+ Nouvel écran'),
                  ),
                ],
              ),
            ],
          ),
          if (widget.onJumpToSpecStage != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Pont Métier :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('ux-jump-to-business-objects-btn'),
                  onPressed: () {
                    final rawObjId = selectedScreen?.primaryObjectId.trim();
                    final resolvedObjId = (rawObjId == null || rawObjId.isEmpty)
                        ? null
                        : (project.findBusinessObject(rawObjId)?.id ??
                              rawObjId);
                    widget.onJumpToSpecStage!(
                      SpecForgeStage.businessObjects,
                      objectId: resolvedObjId,
                    );
                  },
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('Objets métiers ↗'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                TextButton.icon(
                  key: const ValueKey('ux-jump-to-business-rules-btn'),
                  onPressed: () =>
                      widget.onJumpToSpecStage!(SpecForgeStage.businessRules),
                  icon: const Icon(Icons.open_in_new_rounded, size: 15),
                  label: const Text('Règles RG ↗'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                if (project.isStageEnabled(SpecForgeStage.eventStorming) ||
                    project.eventStorming.hasContent)
                  TextButton.icon(
                    key: const ValueKey('ux-jump-to-event-storming-btn'),
                    onPressed: () =>
                        widget.onJumpToSpecStage!(SpecForgeStage.eventStorming),
                    icon: const Icon(Icons.bolt_rounded, size: 15),
                    label: const Text('Event Storming ↗'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMasterList(
    BuildContext context,
    SpecForgeProject project,
    List<UxScreenSpec> screens,
    UxScreenSpec? selectedScreen,
    ThemeData theme,
    ColorScheme colors,
  ) {
    if (screens.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Text(
            'Aucun écran défini.\nCliquez sur « Créer depuis les routes » ou « + Nouvel écran ».',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final screen in screens)
            Builder(
              builder: (context) {
                final isSelected = selectedScreen?.id == screen.id;
                final route = screen.routeId.trim().isNotEmpty
                    ? project.uxSpec.navigation.findRoute(screen.routeId)
                    : null;
                final routeBadge =
                    route?.path ??
                    (screen.routeId.trim().isNotEmpty
                        ? screen.routeId
                        : 'Sans route');
                final primaryObj = screen.primaryObjectId.trim().isNotEmpty
                    ? project.findBusinessObject(screen.primaryObjectId)
                    : null;
                final primaryObjLabel =
                    primaryObj?.name ??
                    (screen.primaryObjectId.trim().isNotEmpty
                        ? screen.primaryObjectId
                        : null);
                final rawProject = widget.controller.project;
                final owner =
                    widget.controller.uxScopeMode ==
                            UxWorkspaceScopeMode.wholeProject &&
                        rawProject != null &&
                        rawProject.totalFeatureCount > 1
                    ? widget.controller.consolidatedUxOwnershipMap
                          .ownerOfScreen(screen.id)
                    : null;

                final moderation = rawProject == null
                    ? ReverseSpecModerationRegistry.empty
                    : projectPrunedModeration(rawProject);
                final modStyle = moderationCardDecoration(
                  moderation.entryFor(
                    ReverseSpecArtifactKind.uxScreen,
                    screen.id,
                  ),
                  colors,
                );

                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SpecFocusHighlight(
                    key: ValueKey('spec-focus-highlight-screen-${screen.id}'),
                    active:
                        widget.controller.focusHighlightTargetKey ==
                        'screen:${screen.id}',
                    revision: widget.controller.focusHighlightRevision,
                    borderRadius: 10,
                    child: Card(
                      elevation: 0,
                      margin: EdgeInsets.zero,
          color:
              modStyle.cardBg ??
              (isSelected
                  ? colors.primaryContainer.withValues(alpha: 0.45)
                  : colors.surfaceContainerLow),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color:
                  modStyle.cardBorder ??
                  (isSelected ? colors.primary : colors.outlineVariant),
              width: modStyle.cardBorder != null
                  ? modStyle.borderWidth
                  : (isSelected ? 1.5 : 1.0),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: ValueKey('ux-screen-master-card-${screen.id}'),
            onTap: () {
              final nextZone =
                  widget.controller.focusedScreenId == screen.id &&
                      widget.controller.focusedScreenZone != null
                  ? widget.controller.focusedScreenZone
                  : _defaultInitialZoneFor(screen);
              widget.controller.focusUxItem(
                journeyId: widget.controller.focusedJourneyId,
                routeId: screen.routeId.isNotEmpty
                    ? screen.routeId
                    : widget.controller.focusedRouteId,
                screenId: screen.id,
                zone: nextZone,
              );
            },
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (moderation.entryFor(
                        ReverseSpecArtifactKind.uxScreen,
                        screen.id,
                      ) !=
                      null) ...[
                    ProjectModerationBadge(
                      controller: widget.controller,
                      kind: ReverseSpecArtifactKind.uxScreen,
                      artifactId: screen.id,
                      registry: moderation,
                    ),
                    const SizedBox(height: 6),
                  ],
                  Row(
                    children: [
                      _CompactBadge(
                        label: screen.code,
                        backgroundColor: isSelected
                            ? colors.primary
                            : colors.secondaryContainer,
                        foregroundColor: isSelected
                            ? colors.onPrimary
                            : colors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          routeBadge,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                      IconButton(
                        key: ValueKey('ux-screen-preview-icon-${screen.id}'),
                        tooltip: 'Aperçu SuperDesigner (${screen.code})',
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 26,
                          minHeight: 26,
                        ),
                        icon: Icon(
                          Icons.preview_rounded,
                          size: 16,
                          color: colors.primary,
                        ),
                        onPressed: !SpecForgePrismScope.of(context).canEdit ? null : () {
                          widget.controller.focusUxItem(
                            journeyId: widget.controller.focusedJourneyId,
                            routeId: screen.routeId.isNotEmpty
                                ? screen.routeId
                                : widget.controller.focusedRouteId,
                            screenId: screen.id,
                            zone: _defaultInitialZoneFor(screen),
                          );
                          _openSuperDesignerPreview(context, project, screen);
                        },
                      ),
                      SpecChatFocusToggle(itemId: screen.id),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    screen.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (owner != null && rawProject != null)
                        UxFeatureOwnerBadge(
                          key: ValueKey('ux-screen-feat-badge-${screen.id}'),
                          owner: owner,
                          activeFeatureId: rawProject.activeFeatureId,
                          onTapFeature: () => unawaited(
                            widget.controller.selectActiveFeature(
                              owner.featureId,
                            ),
                          ),
                        ),
                      _CompactBadge(
                        label: screen.pattern.label,
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurfaceVariant,
                      ),
                      if (route != null &&
                          !route.pageType.isModal &&
                          route.shellId.isNotEmpty)
                        _CompactBadge(
                          icon: Icons.web_outlined,
                          label:
                              project.uxSpec.navigation
                                  .findShell(route.shellId)
                                  ?.name ??
                              route.shellId,
                          backgroundColor: colors.secondaryContainer.withValues(
                            alpha: 0.75,
                          ),
                          foregroundColor: colors.onSecondaryContainer,
                        ),
                      if (primaryObjLabel != null)
                        _CompactBadge(
                          icon: Icons.hub_outlined,
                          label: primaryObjLabel,
                          backgroundColor: colors.tertiaryContainer.withValues(
                            alpha: 0.65,
                          ),
                          foregroundColor: colors.onTertiaryContainer,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildEmptyWorkspace(
    BuildContext context,
    SpecForgeProject project,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.space_dashboard_outlined,
                size: 48,
                color: colors.primary.withValues(alpha: 0.75),
              ),
              const SizedBox(height: 12),
              Text(
                'Aucun schéma directeur d’écran',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'Initialisez automatiquement vos écrans depuis les routes de navigation ou créez un premier écran manuellement.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: SpecForgePrismScope.of(context).canEdit
                        ? () => _seedScreensFromRoutes(context, project)
                        : null,
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                    label: const Text('Créer depuis les routes'),
                  ),
                  FilledButton.icon(
                    onPressed: SpecForgePrismScope.of(context).canEdit
                        ? () => _openCreateScreenDialog(context, project)
                        : null,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('+ Nouvel écran'),
                  ),
                ],
              ),
              if (widget.controller.uxScopeMode ==
                      UxWorkspaceScopeMode.activeFeature &&
                  widget.controller.project != null)
                UxSiblingItemsHintBanner(
                  activeFeatureLabel:
                      widget.controller.project!.activeFeature.displayLabel,
                  siblingItemCount: UxProjectAggregator.countSiblingUxItems(
                    widget.controller.project!,
                  ).screenCount,
                  itemNounPlural: 'écran(s)',
                  onShowWholeProject: () => widget.controller.setUxScopeMode(
                    UxWorkspaceScopeMode.wholeProject,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailWorkspace(
    BuildContext context,
    SpecForgeProject project,
    UxScreenSpec screen,
    UxLayoutZoneName selectedZone,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final route = screen.routeId.trim().isNotEmpty
        ? project.uxSpec.navigation.findRoute(screen.routeId)
        : null;
    final primaryObj = screen.primaryObjectId.trim().isNotEmpty
        ? project.findBusinessObject(screen.primaryObjectId)
        : null;
    final repoSummary = UxScreenRepositoriesSummary.collect(project, screen);

    return LayoutBuilder(
      builder: (context, outerConstraints) {
        final maxHeaderHeight = (outerConstraints.maxHeight - 120).clamp(
          56.0,
          260.0,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // En-tête de métadonnées de l'écran sélectionné
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeaderHeight),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final metaColumn = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _CompactBadge(
                              label: screen.code,
                              backgroundColor: colors.primaryContainer,
                              foregroundColor: colors.onPrimaryContainer,
                            ),
                            Text(
                              screen.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (widget
                                    .controller
                                    .project
                                    ?.implementationStates[screen.id]
                                case final state?)
                              ImplementationStateChip(
                                key: ValueKey('spec-state-${screen.id}'),
                                controller: widget.controller,
                                artifactIds: [screen.id],
                                state: state,
                                enabled: SpecForgePrismScope.of(context).canEdit,
                              ),
                            _CompactBadge(
                              icon: Icons.grid_view_rounded,
                              label: screen.pattern.label,
                              backgroundColor: colors.secondaryContainer,
                              foregroundColor: colors.onSecondaryContainer,
                            ),
                            if (route != null) ...[
                              Tooltip(
                                message:
                                    'Ouvrir la route « ${route.path} » dans Navigation UX ↗',
                                child: _CompactBadge(
                                  key: ValueKey(
                                    'ux-screen-header-route-badge-${screen.id}',
                                  ),
                                  icon: Icons.route_outlined,
                                  label: '${route.path} · ${route.title}',
                                  backgroundColor:
                                      colors.surfaceContainerHighest,
                                  foregroundColor: colors.onSurfaceVariant,
                                  onTap: () => _jumpToUxRoute(project, route),
                                ),
                              ),
                              if (route.pageType.isModal)
                                _CompactBadge(
                                  icon: Icons.web_asset_off_outlined,
                                  label: 'Hors cadre (modal)',
                                  backgroundColor:
                                      colors.surfaceContainerHighest,
                                  foregroundColor: colors.onSurfaceVariant,
                                )
                              else if (project
                                  .uxSpec
                                  .navigation
                                  .shells
                                  .isNotEmpty)
                                _ScreenShellSelectorChip(
                                  key: ValueKey(
                                    'ux-screen-shell-selector-${screen.id}',
                                  ),
                                  shells: project.uxSpec.navigation.shells,
                                  currentShellId: route.shellId,
                                  onSelected: (nextShellId) => unawaited(
                                    _updateRouteShell(
                                      project,
                                      route,
                                      nextShellId,
                                    ),
                                  ),
                                ),
                            ] else if (screen.routeId.trim().isNotEmpty)
                              _CompactBadge(
                                key: ValueKey(
                                  'ux-screen-broken-route-badge-${screen.id}',
                                ),
                                icon: Icons.link_off_rounded,
                                label: screen.routeId,
                                backgroundColor: colors.errorContainer,
                                foregroundColor: colors.onErrorContainer,
                                onTap: () => showSpecAnomalyDialog(
                                  context,
                                  title:
                                      'Route UX introuvable — ${screen.name}',
                                  subtitle: screen.code,
                                  items: <SpecAnomalyCauseItem>[
                                    SpecAnomalyCauseItem(
                                      code: screen.routeId,
                                      title:
                                          'La route « ${screen.routeId} » n’existe plus dans la navigation UX',
                                      description:
                                          'L’écran « ${screen.name} » (${screen.code}) référence la route « ${screen.routeId} », '
                                          'qui est absente de l’arborescence de routes de l’étape Navigation UX.',
                                      suggestion: 'Modifiez l’écran pour sélectionner une route existante ou créez la route correspondante dans Navigation UX.',
                                    ),
                                  ],
                                ),
                              ),
                            if (primaryObj != null)
                              Tooltip(
                                message: widget.onJumpToSpecStage != null
                                    ? 'Ouvrir « ${primaryObj.name} » dans Objets métiers ↗'
                                    : '${primaryObj.name} (${primaryObj.technicalName})',
                                child: _CompactBadge(
                                  key: ValueKey(
                                    'ux-screen-header-object-badge-${primaryObj.id}',
                                  ),
                                  icon: Icons.hub_outlined,
                                  label:
                                      '${primaryObj.name} (${primaryObj.technicalName})',
                                  backgroundColor: colors.tertiaryContainer,
                                  foregroundColor: colors.onTertiaryContainer,
                                  onTap: widget.onJumpToSpecStage == null
                                      ? null
                                      : () => _jumpToSpecBusinessObject(
                                          primaryObj.id,
                                        ),
                                ),
                              )
                            else if (screen.primaryObjectId.trim().isNotEmpty)
                              _CompactBadge(
                                key: ValueKey(
                                  'ux-screen-broken-object-badge-${screen.id}',
                                ),
                                icon: Icons.hub_outlined,
                                label: screen.primaryObjectId,
                                backgroundColor: colors.errorContainer,
                                foregroundColor: colors.onErrorContainer,
                                onTap: () => showSpecAnomalyDialog(
                                  context,
                                  title:
                                      'Objet métier principal introuvable — ${screen.name}',
                                  subtitle: screen.code,
                                  items: <SpecAnomalyCauseItem>[
                                    SpecAnomalyCauseItem(
                                      code: screen.primaryObjectId,
                                      title:
                                          'L’objet métier « ${screen.primaryObjectId} » est introuvable',
                                      description:
                                          'L’écran « ${screen.name} » (${screen.code}) pointe vers l’identifiant d’objet métier « ${screen.primaryObjectId} », '
                                          'qui n’existe pas (ou a été supprimé) dans les Objets métiers de la feature.',
                                      suggestion: 'Rattachez l’écran à un objet métier existant ou recréez l’objet dans le Wizard de spécification.',
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                        if (screen.purpose.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            screen.purpose,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (screen.personaIds.isNotEmpty ||
                            screen.useCaseIds.isNotEmpty ||
                            screen.requirementIds.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              for (final pid in screen.personaIds)
                                Tooltip(
                                  message: widget.onJumpToSpecStage != null
                                      ? 'Ouvrir les Personas dans Cadrage / Vision ↗'
                                      : (_resolvePersonaLabel(project, pid) ??
                                            pid),
                                  child: _CompactBadge(
                                    key: ValueKey(
                                      'ux-screen-header-persona-badge-$pid',
                                    ),
                                    icon: Icons.person_outline_rounded,
                                    label:
                                        _resolvePersonaLabel(project, pid) ??
                                        pid,
                                    backgroundColor:
                                        colors.surfaceContainerHighest,
                                    foregroundColor: colors.onSurfaceVariant,
                                    onTap: widget.onJumpToSpecStage == null
                                        ? null
                                        : () => _jumpToSpecStage(
                                            SpecForgeStage.vision,
                                          ),
                                  ),
                                ),
                              for (final ucid in screen.useCaseIds)
                                Tooltip(
                                  message: widget.onJumpToSpecStage != null
                                      ? 'Ouvrir les Capacités fonctionnelles dans Cahier d’exigence ↗'
                                      : (_resolveUseCaseLabel(project, ucid) ??
                                            ucid),
                                  child: _CompactBadge(
                                    key: ValueKey(
                                      'ux-screen-header-uc-badge-$ucid',
                                    ),
                                    icon: Icons.play_circle_outline_rounded,
                                    label:
                                        _resolveUseCaseLabel(project, ucid) ??
                                        ucid,
                                    backgroundColor:
                                        colors.surfaceContainerHighest,
                                    foregroundColor: colors.onSurfaceVariant,
                                    onTap: widget.onJumpToSpecStage == null
                                        ? null
                                        : () => _jumpToSpecStage(
                                            SpecForgeStage.specifications,
                                          ),
                                  ),
                                ),
                              for (final reqId in screen.requirementIds)
                                Tooltip(
                                  message: widget.onJumpToSpecStage != null
                                      ? 'Ouvrir l’exigence « ${_resolveRequirementCode(project, reqId) ?? reqId} » dans Cahier d’exigence ↗'
                                      : (_resolveRequirementCode(
                                              project,
                                              reqId,
                                            ) ??
                                            reqId),
                                  child: _CompactBadge(
                                    key: ValueKey(
                                      'ux-screen-header-req-badge-$reqId',
                                    ),
                                    icon: Icons.check_circle_outline_rounded,
                                    label:
                                        _resolveRequirementCode(
                                          project,
                                          reqId,
                                        ) ??
                                        reqId,
                                    backgroundColor:
                                        colors.surfaceContainerHighest,
                                    foregroundColor: colors.onSurfaceVariant,
                                    onTap: widget.onJumpToSpecStage == null
                                        ? null
                                        : () => _jumpToSpecStage(
                                            SpecForgeStage.specifications,
                                          ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    );
                    final actionButtons = Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Tooltip(
                          message:
                              'Prévisualiser et éditer cet écran dans SuperDesigner (navigation UX complète)',
                          child: FilledButton.tonalIcon(
                            key: const ValueKey('ux-preview-super-designer-btn'),
                            onPressed: SpecForgePrismScope.of(context).canEdit
                                ? () => _openSuperDesignerPreview(context, project, screen)
                                : null,
                            icon: const Icon(Icons.preview_rounded, size: 16),
                            label: const Text('Maquette'),
                            style: FilledButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('ux-edit-screen-meta-btn'),
                          onPressed: SpecForgePrismScope.of(context).canEdit
                              ? () => _openEditScreenMetaDialog(context, project, screen)
                              : null,
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Métadonnées'),
                          style: OutlinedButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Supprimer cet écran',
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                          ),
                          visualDensity: VisualDensity.compact,
                          onPressed: SpecForgePrismScope.of(context).canEdit
                              ? () => _deleteScreen(context, project, screen)
                              : null,
                        ),
                      ],
                    );
                    if (constraints.maxWidth >= 680) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: metaColumn),
                          const SizedBox(width: 8),
                          actionButtons,
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        metaColumn,
                        const SizedBox(height: 8),
                        actionButtons,
                      ],
                    );
                  },
                ),
              ),
            ),
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                const Tab(text: 'Zones & Blueprint'),
                Tab(text: 'Actions & RG (${screen.actions.length})'),
                const Tab(text: 'États UX'),
                Tab(
                  key: const ValueKey('ux-screen-repositories-tab'),
                  text: 'Repositories (${repoSummary.totalCount})',
                ),
              ],
            ),
            const Divider(height: 1),
            Expanded(
              child: switch (_tabController.index) {
                0 => _ZonesBlueprintTab(
                  project: project,
                  screen: screen,
                  selectedZone: selectedZone,
                  onSelectZone: (zone) => widget.controller.focusUxItem(
                    journeyId: widget.controller.focusedJourneyId,
                    routeId: screen.routeId.isNotEmpty
                        ? screen.routeId
                        : widget.controller.focusedRouteId,
                    screenId: screen.id,
                    zone: zone,
                  ),
                  onUpdateScreen: (updated) => _replaceScreen(project, updated),
                  onJumpToBusinessObject: widget.onJumpToSpecStage == null
                      ? null
                      : _jumpToSpecBusinessObject,
                ),
                1 => _ScreenActionsTab(
                  project: project,
                  screen: screen,
                  onUpdateScreen: (updated) => _replaceScreen(project, updated),
                  onJumpToEventStormStep: widget.onJumpToSpecStage == null
                      ? null
                      : _jumpToSpecEventStormStep,
                  onJumpToBusinessRule: widget.onJumpToSpecStage == null
                      ? null
                      : _jumpToSpecBusinessRule,
                  onJumpToBusinessObject: widget.onJumpToSpecStage == null
                      ? null
                      : _jumpToSpecBusinessObject,
                  onJumpToRoute: (route) =>
                      _jumpToUxRoute(project, route, preferScreen: true),
                ),
                2 => _ScreenStatesTab(
                  project: project,
                  screen: screen,
                  onUpdateScreen: (updated) => _replaceScreen(project, updated),
                  onJumpToBusinessRule: widget.onJumpToSpecStage == null
                      ? null
                      : _jumpToSpecBusinessRule,
                ),
                _ => UxScreenRepositoriesTab(
                  project: project,
                  screen: screen,
                  summary: repoSummary,
                  modelPreferences: widget.controller.modelPreferences,
                  onSelectZone: (zone) {
                    _tabController.animateTo(0);
                    widget.controller.focusUxItem(
                      journeyId: widget.controller.focusedJourneyId,
                      routeId: screen.routeId.isNotEmpty
                          ? screen.routeId
                          : widget.controller.focusedRouteId,
                      screenId: screen.id,
                      zone: zone,
                    );
                  },
                  onOpenScreenMeta: () =>
                      _openEditScreenMetaDialog(context, project, screen),
                  onJumpToBusinessObject: widget.onJumpToSpecStage == null
                      ? null
                      : _jumpToSpecBusinessObject,
                  onJumpToBusinessRule: widget.onJumpToSpecStage == null
                      ? null
                      : _jumpToSpecBusinessRule,
                ),
              },
            ),
          ],
        );
      },
    );
  }
}

// =============================================================================
// TAB 1 — ZONES & BLUEPRINT INTERACTIF
// =============================================================================

class _ZonesBlueprintTab extends StatelessWidget {
  const _ZonesBlueprintTab({
    required this.project,
    required this.screen,
    required this.selectedZone,
    required this.onSelectZone,
    required this.onUpdateScreen,
    this.onJumpToBusinessObject,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final UxLayoutZoneName selectedZone;
  final ValueChanged<UxLayoutZoneName> onSelectZone;
  final Future<void> Function(UxScreenSpec updated) onUpdateScreen;
  final ValueChanged<String>? onJumpToBusinessObject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // Schéma spatial interactif (~230px)
        Container(
          key: const ValueKey('ux-screen-zone-blueprint'),
          height: 232,
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                child: _BlueprintZoneBox(
                  zone: UxLayoutZoneName.north,
                  zoneSpec: screen.zoneFor(UxLayoutZoneName.north),
                  isSelected: selectedZone == UxLayoutZoneName.north,
                  compactHorizontal: true,
                  onTap: () => onSelectZone(UxLayoutZoneName.north),
                ),
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 3,
                      child: _BlueprintZoneBox(
                        zone: UxLayoutZoneName.west,
                        zoneSpec: screen.zoneFor(UxLayoutZoneName.west),
                        isSelected: selectedZone == UxLayoutZoneName.west,
                        compactHorizontal: false,
                        onTap: () => onSelectZone(UxLayoutZoneName.west),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 5,
                      child: _BlueprintZoneBox(
                        zone: UxLayoutZoneName.center,
                        zoneSpec: screen.zoneFor(UxLayoutZoneName.center),
                        isSelected: selectedZone == UxLayoutZoneName.center,
                        compactHorizontal: false,
                        onTap: () => onSelectZone(UxLayoutZoneName.center),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      flex: 3,
                      child: _BlueprintZoneBox(
                        zone: UxLayoutZoneName.east,
                        zoneSpec: screen.zoneFor(UxLayoutZoneName.east),
                        isSelected: selectedZone == UxLayoutZoneName.east,
                        compactHorizontal: false,
                        onTap: () => onSelectZone(UxLayoutZoneName.east),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 48,
                child: _BlueprintZoneBox(
                  zone: UxLayoutZoneName.south,
                  zoneSpec: screen.zoneFor(UxLayoutZoneName.south),
                  isSelected: selectedZone == UxLayoutZoneName.south,
                  compactHorizontal: true,
                  onTap: () => onSelectZone(UxLayoutZoneName.south),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _ZoneInspectorCard(
          project: project,
          screen: screen,
          zone: selectedZone,
          zoneSpec: screen.zoneFor(selectedZone),
          onUpdateScreen: onUpdateScreen,
          onJumpToBusinessObject: onJumpToBusinessObject,
        ),
      ],
    );
  }
}

class _BlueprintZoneBox extends StatelessWidget {
  const _BlueprintZoneBox({
    required this.zone,
    required this.zoneSpec,
    required this.isSelected,
    required this.compactHorizontal,
    required this.onTap,
  });

  final UxLayoutZoneName zone;
  final UxScreenZoneSpec? zoneSpec;
  final bool isSelected;
  final bool compactHorizontal;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isEnabled = zoneSpec != null && zoneSpec!.enabled;
    final slots = zoneSpec?.slots ?? const <UxZoneWidgetSlot>[];

    final bgColor = isEnabled
        ? colors.primaryContainer.withValues(alpha: isSelected ? 0.55 : 0.25)
        : colors.surfaceContainerHighest.withValues(
            alpha: isSelected ? 0.42 : 0.16,
          );
    final solidBorderColor = isSelected
        ? colors.primary
        : colors.primary.withValues(alpha: 0.48);

    final badges = <String>[
      if (zoneSpec?.sizePx != null) '${_formatNum(zoneSpec!.sizePx!)}px',
      if (zoneSpec != null) (zoneSpec!.axis == 'row' ? 'row' : 'col'),
      if (zoneSpec?.scrollable == true) 'scroll',
    ];

    Widget content;
    if (compactHorizontal) {
      content = Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          children: [
            Icon(
              isEnabled
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 13,
              color: isEnabled ? colors.primary : colors.outline,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                zone.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: isEnabled
                      ? colors.onSurface
                      : colors.onSurfaceVariant.withValues(alpha: 0.75),
                ),
              ),
            ),
            if (badges.isNotEmpty) ...[
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  badges.join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 8),
            Expanded(
              child: slots.isEmpty
                  ? Text(
                      isEnabled ? 'Aucun bloc' : 'Inactive',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontStyle: FontStyle.italic,
                        color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                      ),
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const ClampingScrollPhysics(),
                      child: Row(
                        children: [
                          for (var i = 0; i < slots.length; i++) ...[
                            if (i > 0) const SizedBox(width: 4),
                            _MiniSlotPill(slot: slots[i], colors: colors),
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      );
    } else {
      content = Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  isEnabled
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 13,
                  color: isEnabled ? colors.primary : colors.outline,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    zone.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isEnabled
                          ? colors.onSurface
                          : colors.onSurfaceVariant.withValues(alpha: 0.75),
                    ),
                  ),
                ),
                if (badges.isNotEmpty)
                  Flexible(
                    child: Text(
                      badges.join('·'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            Expanded(
              child: slots.isEmpty
                  ? Align(
                      alignment: Alignment.topLeft,
                      child: Text(
                        isEnabled ? 'Aucun bloc configuré' : 'Zone inactive',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontStyle: FontStyle.italic,
                          color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: Wrap(
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          for (final slot in slots)
                            _MiniSlotPill(slot: slot, colors: colors),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      );
    }

    final borderRadius = BorderRadius.circular(9);
    final tappable = Material(
      key: ValueKey('ux-blueprint-zone-${zone.name}'),
      color: bgColor,
      borderRadius: borderRadius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, borderRadius: borderRadius, child: content),
    );

    if (isEnabled) {
      return DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          border: Border.all(
            color: solidBorderColor,
            width: isSelected ? 2.0 : 1.2,
          ),
        ),
        child: tappable,
      );
    }

    return CustomPaint(
      foregroundPainter: _DashedRoundedBorderPainter(
        color: isSelected
            ? colors.primary
            : colors.outline.withValues(alpha: 0.65),
        strokeWidth: isSelected ? 1.8 : 1.1,
        radius: 9,
      ),
      child: tappable,
    );
  }
}

class _MiniSlotPill extends StatelessWidget {
  const _MiniSlotPill({required this.slot, required this.colors});

  final UxZoneWidgetSlot slot;
  final ColorScheme colors;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surface.withValues(alpha: 0.88),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Text(
        slot.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: colors.onSurface,
        ),
      ),
    );
  }
}

class _DashedRoundedBorderPainter extends CustomPainter {
  const _DashedRoundedBorderPainter({
    required this.color,
    required this.strokeWidth,
    required this.radius,
  });

  final Color color;
  final double strokeWidth;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    final rrect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(radius),
    ).deflate(strokeWidth / 2);

    final path = Path()..addRRect(rrect);
    const dashLength = 5.0;
    const gapLength = 3.5;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedRoundedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth ||
      oldDelegate.radius != radius;
}

class _ZoneInspectorCard extends StatefulWidget {
  const _ZoneInspectorCard({
    required this.project,
    required this.screen,
    required this.zone,
    required this.zoneSpec,
    required this.onUpdateScreen,
    this.onJumpToBusinessObject,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final UxLayoutZoneName zone;
  final UxScreenZoneSpec? zoneSpec;
  final Future<void> Function(UxScreenSpec updated) onUpdateScreen;
  final ValueChanged<String>? onJumpToBusinessObject;

  @override
  State<_ZoneInspectorCard> createState() => _ZoneInspectorCardState();
}

class _ZoneInspectorCardState extends State<_ZoneInspectorCard> {
  late final TextEditingController _sizeCtrl;
  late final FocusNode _sizeFocus;

  @override
  void initState() {
    super.initState();
    _sizeCtrl = TextEditingController(text: _initialSizeText(widget.zoneSpec));
    _sizeFocus = FocusNode()
      ..addListener(() {
        if (!_sizeFocus.hasFocus) {
          _commitSizePx();
        }
      });
  }

  @override
  void didUpdateWidget(covariant _ZoneInspectorCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.screen.id != widget.screen.id ||
        oldWidget.zone != widget.zone ||
        oldWidget.zoneSpec?.sizePx != widget.zoneSpec?.sizePx) {
      final nextText = _initialSizeText(widget.zoneSpec);
      if (_sizeCtrl.text != nextText) {
        _sizeCtrl.text = nextText;
      }
    }
  }

  @override
  void dispose() {
    _sizeFocus.dispose();
    _sizeCtrl.dispose();
    super.dispose();
  }

  String _initialSizeText(UxScreenZoneSpec? spec) =>
      spec?.sizePx != null ? _formatNum(spec!.sizePx!) : '';

  UxScreenZoneSpec _effectiveZoneSpec() =>
      widget.zoneSpec ??
      UxScreenZoneSpec(
        zone: widget.zone,
        enabled: false,
        sizePx: _defaultSizeForZone(widget.zone),
        axis:
            (widget.zone == UxLayoutZoneName.north ||
                widget.zone == UxLayoutZoneName.south)
            ? 'row'
            : 'column',
      );

  Future<void> _saveZoneSpec(UxScreenZoneSpec updatedZone) async {
    final ordered = <UxScreenZoneSpec>[];
    var replaced = false;
    for (final existing in widget.screen.zones) {
      if (existing.zone == widget.zone) {
        ordered.add(updatedZone);
        replaced = true;
      } else {
        ordered.add(existing);
      }
    }
    if (!replaced) {
      ordered.add(updatedZone);
    }
    await widget.onUpdateScreen(widget.screen.copyWith(zones: ordered));
  }

  Future<void> _commitSizePx() async {
    if (!SpecForgePrismScope.of(context).canEdit) return;
    if (widget.zone == UxLayoutZoneName.center) return;
    final raw = _sizeCtrl.text.trim();
    final base = _effectiveZoneSpec();
    if (raw.isEmpty) {
      if (widget.zoneSpec != null && widget.zoneSpec!.sizePx != null) {
        await _saveZoneSpec(base.copyWith(clearSizePx: true));
      }
      return;
    }
    final parsed = double.tryParse(raw);
    if (parsed == null || !parsed.isFinite || parsed <= 0) {
      _sizeCtrl.text = _initialSizeText(widget.zoneSpec);
      return;
    }
    if (widget.zoneSpec?.sizePx == parsed) return;
    await _saveZoneSpec(
      base.copyWith(enabled: widget.zoneSpec?.enabled ?? true, sizePx: parsed),
    );
  }

  Future<void> _openSlotDialog({UxZoneWidgetSlot? existing}) async {
    final currentZone = _effectiveZoneSpec();
    final usedSlotIds = <String>{for (final s in currentZone.slots) s.id};
    final edited = await showDialog<UxZoneWidgetSlot>(
      context: context,
      builder: (ctx) => _ZoneSlotDialog(
        project: widget.project,
        screen: widget.screen,
        usedSlotIds: usedSlotIds,
        existing: existing,
      ),
    );
    if (edited == null || !mounted) return;

    final nextSlots = List<UxZoneWidgetSlot>.from(currentZone.slots);
    if (existing == null) {
      nextSlots.add(edited);
    } else {
      final idx = nextSlots.indexWhere((s) => s.id == existing.id);
      if (idx >= 0) {
        nextSlots[idx] = edited;
      } else {
        nextSlots.add(edited);
      }
    }

    await _saveZoneSpec(currentZone.copyWith(enabled: true, slots: nextSlots));
  }

  Future<void> _deleteSlot(UxZoneWidgetSlot slot) async {
    final currentZone = _effectiveZoneSpec();
    final nextSlots = currentZone.slots.where((s) => s.id != slot.id).toList();
    await _saveZoneSpec(currentZone.copyWith(slots: nextSlots));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final spec = _effectiveZoneSpec();
    final isEnabled = widget.zoneSpec != null && widget.zoneSpec!.enabled;
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    final isHorizontalEdge =
        widget.zone == UxLayoutZoneName.north ||
        widget.zone == UxLayoutZoneName.south;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête de l'inspecteur de zone
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.layers_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Inspecteur — Zone ${widget.zone.label} (${widget.zone.name})',
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _CompactBadge(
                      label: isEnabled ? 'Active' : 'Inactive',
                      backgroundColor: isEnabled
                          ? colors.primaryContainer
                          : colors.surfaceContainerHighest,
                      foregroundColor: isEnabled
                          ? colors.onPrimaryContainer
                          : colors.onSurfaceVariant,
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Zone active', style: theme.textTheme.labelMedium),
                    const SizedBox(width: 6),
                    Switch(
                      key: const ValueKey('ux-zone-enabled-switch'),
                      value: isEnabled,
                      onChanged: canEdit
                          ? (val) => _saveZoneSpec(
                              spec.copyWith(
                                enabled: val,
                                sizePx: spec.sizePx ?? _defaultSizeForZone(widget.zone),
                              ),
                            )
                          : null,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Paramètres spatiaux de la zone
            Wrap(
              spacing: 14,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment<String>(
                      value: 'column',
                      icon: Icon(Icons.view_agenda_outlined, size: 15),
                      label: Text('Colonne'),
                    ),
                    ButtonSegment<String>(
                      value: 'row',
                      icon: Icon(Icons.view_week_outlined, size: 15),
                      label: Text('Ligne'),
                    ),
                  ],
                  selected: <String>{spec.axis},
                  onSelectionChanged: !canEdit ? null : (sel) {
                    final nextAxis = sel.first;
                    _saveZoneSpec(
                      spec.copyWith(
                        enabled: widget.zoneSpec?.enabled ?? true,
                        axis: nextAxis,
                      ),
                    );
                  },
                ),
                FilterChip(
                  label: const Text('Défilement (scrollable)'),
                  selected: spec.scrollable,
                  onSelected: canEdit
                      ? (val) => _saveZoneSpec(
                          spec.copyWith(
                            enabled: widget.zoneSpec?.enabled ?? true,
                            scrollable: val,
                          ),
                        )
                      : null,
                ),
                if (widget.zone != UxLayoutZoneName.center)
                  SizedBox(
                    width: 155,
                    child: TextField(
                      key: const ValueKey('ux-zone-size-px-field'),
                      controller: _sizeCtrl,
                      focusNode: _sizeFocus,
                      readOnly: !canEdit,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      onSubmitted: canEdit ? (_) => _commitSizePx() : null,
                      decoration: InputDecoration(
                        isDense: true,
                        labelText: isHorizontalEdge
                            ? 'Hauteur (px)'
                            : 'Largeur (px)',
                        hintText: 'Auto',
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: 'Appliquer la dimension',
                          icon: const Icon(Icons.check_rounded, size: 16),
                          onPressed: canEdit ? _commitSizePx : null,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const Divider(height: 24),
            // Liste des slots de la zone
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Blocs fonctionnels (${spec.slots.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('ux-add-zone-slot-btn'),
                  onPressed: canEdit ? () => _openSlotDialog() : null,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('+ Ajouter un bloc'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (spec.slots.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Aucun bloc fonctionnel dans la zone ${widget.zone.label}. Ajoutez un bloc pour projeter vos objets et attributs métiers.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              Column(
                children: [
                  for (final slot in spec.slots)
                    _ZoneSlotTile(
                      project: widget.project,
                      screen: widget.screen,
                      slot: slot,
                      onEdit: () => _openSlotDialog(existing: slot),
                      onDelete: () => _deleteSlot(slot),
                      onJumpToBusinessObject: widget.onJumpToBusinessObject,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _ZoneSlotTile extends StatelessWidget {
  const _ZoneSlotTile({
    required this.project,
    required this.screen,
    required this.slot,
    required this.onEdit,
    required this.onDelete,
    this.onJumpToBusinessObject,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final UxZoneWidgetSlot slot;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<String>? onJumpToBusinessObject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final explicitObj = slot.businessObjectId.trim().isNotEmpty
        ? project.findBusinessObject(slot.businessObjectId)
        : null;
    final inheritedObj =
        slot.businessObjectId.trim().isEmpty &&
            screen.primaryObjectId.trim().isNotEmpty
        ? project.findBusinessObject(screen.primaryObjectId)
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _CompactBadge(
                      label: slot.kind.label,
                      backgroundColor: colors.secondaryContainer,
                      foregroundColor: colors.onSecondaryContainer,
                    ),
                    Text(
                      slot.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (explicitObj != null)
                      Tooltip(
                        message: onJumpToBusinessObject != null
                            ? 'Ouvrir « ${explicitObj.name} » dans Objets métiers ↗'
                            : explicitObj.name,
                        child: _CompactBadge(
                          key: ValueKey(
                            'ux-slot-object-badge-${slot.id}-${explicitObj.id}',
                          ),
                          icon: Icons.hub_outlined,
                          label: explicitObj.name,
                          backgroundColor: colors.tertiaryContainer,
                          foregroundColor: colors.onTertiaryContainer,
                          onTap: onJumpToBusinessObject == null
                              ? null
                              : () => onJumpToBusinessObject!(explicitObj.id),
                        ),
                      )
                    else if (slot.businessObjectId.trim().isNotEmpty)
                      _CompactBadge(
                        key: ValueKey('ux-slot-broken-object-badge-${slot.id}'),
                        icon: Icons.hub_outlined,
                        label: slot.businessObjectId,
                        backgroundColor: colors.errorContainer,
                        foregroundColor: colors.onErrorContainer,
                        onTap: () => showSpecAnomalyDialog(
                          context,
                          title:
                              'Objet métier introuvable sur le bloc « ${slot.title} »',
                          subtitle: '${screen.code} · ${screen.name}',
                          items: <SpecAnomalyCauseItem>[
                            SpecAnomalyCauseItem(
                              code: slot.businessObjectId,
                              title:
                                  'Référence d’objet « ${slot.businessObjectId} » cassée',
                              description:
                                  'Le bloc UI « ${slot.title} » référence l’objet métier « ${slot.businessObjectId} », '
                                  'qui est absent des Objets métiers de la feature.',
                              suggestion: 'Modifiez ce bloc pour lier un objet métier valide ou laissez-le hériter de l’objet principal de l’écran.',
                            ),
                          ],
                        ),
                      )
                    else if (inheritedObj != null)
                      Tooltip(
                        message: onJumpToBusinessObject != null
                            ? 'Ouvrir « ${inheritedObj.name} » dans Objets métiers ↗'
                            : '${inheritedObj.name} (écran)',
                        child: _CompactBadge(
                          key: ValueKey(
                            'ux-slot-inherited-object-badge-${slot.id}-${inheritedObj.id}',
                          ),
                          icon: Icons.hub_outlined,
                          label: '${inheritedObj.name} (écran)',
                          backgroundColor: colors.surfaceContainerHighest,
                          foregroundColor: colors.onSurfaceVariant,
                          onTap: onJumpToBusinessObject == null
                              ? null
                              : () => onJumpToBusinessObject!(inheritedObj.id),
                        ),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Modifier ce bloc',
                icon: const Icon(Icons.edit_outlined, size: 17),
                visualDensity: VisualDensity.compact,
                onPressed: SpecForgePrismScope.of(context).canEdit ? onEdit : null,
              ),
              IconButton(
                tooltip: 'Supprimer ce bloc',
                icon: const Icon(Icons.delete_outline_rounded, size: 17),
                visualDensity: VisualDensity.compact,
                onPressed: SpecForgePrismScope.of(context).canEdit ? onDelete : null,
              ),
            ],
          ),
          if (slot.attributeNames.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                for (final attr in slot.attributeNames)
                  _CompactBadge(
                    label: attr,
                    backgroundColor: colors.surface,
                    foregroundColor: colors.onSurface,
                  ),
              ],
            ),
          ],
          if (slot.summary.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              slot.summary,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// =============================================================================
// TAB 2 — ACTIONS & RÈGLES DE GESTION (RG-xxx)
// =============================================================================

class _ScreenActionsTab extends StatelessWidget {
  const _ScreenActionsTab({
    required this.project,
    required this.screen,
    required this.onUpdateScreen,
    this.onJumpToEventStormStep,
    this.onJumpToBusinessRule,
    this.onJumpToBusinessObject,
    this.onJumpToRoute,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final Future<void> Function(UxScreenSpec updated) onUpdateScreen;
  final void Function(String documentId, int stepNumber)?
  onJumpToEventStormStep;
  final ValueChanged<String>? onJumpToBusinessRule;
  final ValueChanged<String>? onJumpToBusinessObject;
  final ValueChanged<UxRouteNode>? onJumpToRoute;

  Future<void> _openActionDialog(
    BuildContext context, {
    UxScreenAction? existing,
  }) async {
    final usedIds = <String>{for (final a in screen.actions) a.id};
    final edited = await showDialog<UxScreenAction>(
      context: context,
      builder: (ctx) => _ScreenActionDialog(
        project: project,
        usedActionIds: usedIds,
        existing: existing,
      ),
    );
    if (edited == null || !context.mounted) return;

    final nextActions = List<UxScreenAction>.from(screen.actions);
    if (existing == null) {
      nextActions.add(edited);
    } else {
      final idx = nextActions.indexWhere((a) => a.id == existing.id);
      if (idx >= 0) {
        nextActions[idx] = edited;
      } else {
        nextActions.add(edited);
      }
    }
    await onUpdateScreen(screen.copyWith(actions: nextActions));
  }

  Future<void> _deleteAction(UxScreenAction action) async {
    final nextActions = screen.actions.where((a) => a.id != action.id).toList();
    await onUpdateScreen(screen.copyWith(actions: nextActions));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final primaryActions = screen.actions
        .where((a) => a.hierarchy == UxActionHierarchy.primary)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Actions exposées & Règles RG (${screen.actions.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('ux-add-screen-action-btn'),
              onPressed: SpecForgePrismScope.of(context).canEdit
                  ? () => _openActionDialog(context)
                  : null,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('+ Ajouter une action'),
            ),
          ],
        ),
        if (primaryActions.length > 1) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('ux-multiple-primary-actions-warning'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.errorContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.error.withValues(alpha: 0.5)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: colors.onErrorContainer,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Attention : ${primaryActions.length} actions « Primaire » sont définies (${primaryActions.map((a) => a.label).join(', ')}). Limitez-vous à une seule action primaire (CTA principal) par écran.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        if (screen.actions.isEmpty)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                'Aucune action définie sur cet écran.\nAjoutez des actions métier (validation, création, suppression, navigation) et reliez-les aux règles de gestion RG-xxx.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          )
        else
          for (final action in screen.actions)
            _ActionCard(
              project: project,
              screen: screen,
              action: action,
              onEdit: () => _openActionDialog(context, existing: action),
              onDelete: () => _deleteAction(action),
              onJumpToEventStormStep: onJumpToEventStormStep,
              onJumpToBusinessRule: onJumpToBusinessRule,
              onJumpToBusinessObject: onJumpToBusinessObject,
              onJumpToRoute: onJumpToRoute,
            ),
      ],
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.project,
    required this.screen,
    required this.action,
    required this.onEdit,
    required this.onDelete,
    this.onJumpToEventStormStep,
    this.onJumpToBusinessRule,
    this.onJumpToBusinessObject,
    this.onJumpToRoute,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final UxScreenAction action;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final void Function(String documentId, int stepNumber)?
  onJumpToEventStormStep;
  final ValueChanged<String>? onJumpToBusinessRule;
  final ValueChanged<String>? onJumpToBusinessObject;
  final ValueChanged<UxRouteNode>? onJumpToRoute;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final (badgeBg, badgeFg, badgeLabel) = switch (action.hierarchy) {
      UxActionHierarchy.primary => (
        colors.primary,
        colors.onPrimary,
        'Primaire',
      ),
      UxActionHierarchy.secondary => (
        colors.secondaryContainer,
        colors.onSecondaryContainer,
        'Secondaire',
      ),
      UxActionHierarchy.destructive => (
        colors.errorContainer,
        colors.onErrorContainer,
        'Destructrice',
      ),
      UxActionHierarchy.inline => (
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
        'En ligne',
      ),
    };

    final targetRoute = action.targetRouteId.trim().isNotEmpty
        ? project.uxSpec.navigation.findRoute(action.targetRouteId)
        : null;
    final esResolved = action.eventStormStepRef.trim().isNotEmpty
        ? project.eventStorming.resolveStepRef(action.eventStormStepRef)
        : null;

    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _CompactBadge(
                        label: badgeLabel,
                        backgroundColor: badgeBg,
                        foregroundColor: badgeFg,
                      ),
                      Text(
                        action.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (action.targetRouteId.trim().isNotEmpty)
                        Tooltip(
                          message: targetRoute != null
                              ? 'Ouvrir l’écran / la route « ${targetRoute.path} » ↗'
                              : 'Route cible introuvable : ${action.targetRouteId} (cliquer pour détails)',
                          child: _CompactBadge(
                            key: targetRoute == null
                                ? ValueKey(
                                    'ux-action-broken-route-badge-${action.id}',
                                  )
                                : ValueKey(
                                    'ux-action-route-badge-${action.id}',
                                  ),
                            icon: Icons.arrow_forward_rounded,
                            label: targetRoute != null
                                ? '${targetRoute.path} (${targetRoute.title})'
                                : action.targetRouteId,
                            backgroundColor: targetRoute != null
                                ? colors.tertiaryContainer
                                : colors.errorContainer,
                            foregroundColor: targetRoute != null
                                ? colors.onTertiaryContainer
                                : colors.onErrorContainer,
                            onTap: targetRoute == null
                                ? () => showSpecAnomalyDialog(
                                    context,
                                    title:
                                        'Route cible introuvable — Action « ${action.label} »',
                                    subtitle: '${screen.code} · ${screen.name}',
                                    items: <SpecAnomalyCauseItem>[
                                      SpecAnomalyCauseItem(
                                        code: action.targetRouteId,
                                        title:
                                            'La route cible « ${action.targetRouteId} » n’existe pas',
                                        description:
                                            'L’action « ${action.label} » redirige vers la route « ${action.targetRouteId} », '
                                            'qui est introuvable dans la Navigation UX.',
                                        suggestion:
                                            'Éditez l’action pour sélectionner une route cible existante ou retirez la redirection.',
                                      ),
                                    ],
                                  )
                                : (onJumpToRoute == null
                                      ? null
                                      : () => onJumpToRoute!(targetRoute)),
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Modifier l’action',
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: SpecForgePrismScope.of(context).canEdit ? onEdit : null,
                ),
                IconButton(
                  tooltip: 'Supprimer l’action',
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: SpecForgePrismScope.of(context).canEdit ? onDelete : null,
                ),
              ],
            ),
            if (action.description.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                action.description.trim(),
                key: ValueKey('ux-action-description-${action.id}'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            if (esResolved != null) ...[
              const SizedBox(height: 8),
              _ActionEventStormBridgeBox(
                project: project,
                actionId: action.id,
                document: esResolved.document,
                step: esResolved.step,
                onJumpToEventStormStep: onJumpToEventStormStep == null
                    ? null
                    : () => onJumpToEventStormStep!(
                        esResolved.document.id,
                        esResolved.step.step,
                      ),
                onJumpToBusinessObject: onJumpToBusinessObject,
              ),
            ] else if (action.eventStormStepRef.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              _CompactBadge(
                key: ValueKey('ux-action-broken-es-badge-${action.id}'),
                icon: Icons.link_off_rounded,
                label: 'Event Storming : ${action.eventStormStepRef.trim()}',
                backgroundColor: colors.errorContainer,
                foregroundColor: colors.onErrorContainer,
                onTap: () => showSpecAnomalyDialog(
                  context,
                  title:
                      'Étape Event Storming introuvable — Action « ${action.label} »',
                  subtitle: '${screen.code} · ${screen.name}',
                  items: <SpecAnomalyCauseItem>[
                    SpecAnomalyCauseItem(
                      code: action.eventStormStepRef.trim(),
                      title:
                          'L’étape « ${action.eventStormStepRef.trim()} » n’existe pas dans Event Storming',
                      description:
                          'L’action « ${action.label} » référence la commande/étape Event Storming « ${action.eventStormStepRef.trim()} », '
                          'qui est introuvable dans les documents Event Storming du projet.',
                      suggestion:
                          'Éditez l’action pour sélectionner une étape Event Storming existante ou retirez le lien.',
                    ),
                  ],
                ),
              ),
            ],
            if (action.businessRuleIds.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final ruleRef in action.businessRuleIds)
                    Builder(
                      builder: (context) {
                        final rule = _resolveRule(project, ruleRef);
                        return Tooltip(
                          message: rule != null
                              ? '${rule.code} — ${rule.title}${onJumpToBusinessRule != null ? '\nCliquer pour ouvrir dans Règles de gestion ↗' : ''}'
                              : 'Règle introuvable : $ruleRef (cliquer pour détails)',
                          child: _CompactBadge(
                            key: rule == null
                                ? ValueKey(
                                    'ux-action-broken-rule-badge-${action.id}-$ruleRef',
                                  )
                                : ValueKey(
                                    'ux-action-rule-badge-${action.id}-${rule.id}',
                                  ),
                            icon: Icons.gavel_rounded,
                            label: rule != null ? rule.code : ruleRef,
                            backgroundColor: rule != null
                                ? colors.surfaceContainerHighest
                                : colors.errorContainer,
                            foregroundColor: rule != null
                                ? colors.onSurface
                                : colors.onErrorContainer,
                            onTap: rule == null
                                ? () => showSpecAnomalyDialog(
                                    context,
                                    title:
                                        'Règle de gestion introuvable — Action « ${action.label} »',
                                    subtitle: '${screen.code} · ${screen.name}',
                                    items: <SpecAnomalyCauseItem>[
                                      SpecAnomalyCauseItem(
                                        code: ruleRef,
                                        title:
                                            'La règle « $ruleRef » est absente des Règles de gestion',
                                        description:
                                            'L’action UX « ${action.label} » référence la règle de gestion « $ruleRef », '
                                            'qui n’existe pas (ou a été supprimée) dans l’étape Règles de gestion.',
                                        suggestion:
                                            'Mettez à jour les règles associées à cette action ou créez la règle « $ruleRef ».',
                                      ),
                                    ],
                                  )
                                : (onJumpToBusinessRule == null
                                      ? null
                                      : () => onJumpToBusinessRule!(rule.id)),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
            if (action.confirmationMessage.trim().isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.help_outline_rounded,
                    size: 15,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Confirmation : « ${action.confirmationMessage} »',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionEventStormBridgeBox extends StatelessWidget {
  const _ActionEventStormBridgeBox({
    required this.actionId,
    required this.document,
    required this.step,
    this.project,
    this.onJumpToEventStormStep,
    this.onJumpToBusinessObject,
  });

  final String actionId;
  final EventStormDocument document;
  final EventStormStep step;
  final SpecForgeProject? project;
  final VoidCallback? onJumpToEventStormStep;
  final ValueChanged<String>? onJumpToBusinessObject;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final aggregateLabel = step.aggregate.trim().isNotEmpty
        ? (document.catalog.findAggregate(step.aggregate)?.name ??
              step.aggregate.trim())
        : null;
    final matchedAggregateObj = aggregateLabel != null && project != null
        ? (project!.findBusinessObject(aggregateLabel) ??
              project!.findBusinessObject(step.aggregate.trim()))
        : null;
    final extSystemLabel = step.externalSystem.trim().isNotEmpty
        ? (document.catalog.findExternalSystem(step.externalSystem)?.name ??
              step.externalSystem.trim())
        : null;
    final esJumpTooltip =
        'Ouvrir l’étape #${step.step} dans Event Storming (${document.meta.boundedContext}) ↗';

    return Container(
      key: ValueKey('ux-action-event-storm-box-$actionId'),
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tooltip(
                      message: onJumpToEventStormStep != null
                          ? esJumpTooltip
                          : step.command.name,
                      child: _CompactBadge(
                        key: ValueKey('ux-action-es-cmd-badge-$actionId'),
                        icon: Icons.bolt_rounded,
                        label: 'CMD · ${step.command.name}',
                        backgroundColor: colors.primaryContainer,
                        foregroundColor: colors.onPrimaryContainer,
                        onTap: onJumpToEventStormStep,
                      ),
                    ),
                    Tooltip(
                      message: onJumpToEventStormStep != null
                          ? esJumpTooltip
                          : '${document.meta.boundedContext} · #${step.step}',
                      child: _CompactBadge(
                        label: '${document.meta.boundedContext} · #${step.step}',
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurfaceVariant,
                        onTap: onJumpToEventStormStep,
                      ),
                    ),
                    if (aggregateLabel != null)
                      Tooltip(
                        message: matchedAggregateObj != null &&
                                onJumpToBusinessObject != null
                            ? 'Ouvrir « ${matchedAggregateObj.name} » dans Objets métiers ↗'
                            : (onJumpToEventStormStep != null
                                  ? esJumpTooltip
                                  : aggregateLabel),
                        child: _CompactBadge(
                          key: ValueKey('ux-action-es-agg-badge-$actionId'),
                          icon: Icons.hub_outlined,
                          label: aggregateLabel,
                          backgroundColor: colors.tertiaryContainer.withValues(
                            alpha: 0.75,
                          ),
                          foregroundColor: colors.onTertiaryContainer,
                          onTap: matchedAggregateObj != null &&
                                  onJumpToBusinessObject != null
                              ? () => onJumpToBusinessObject!(
                                  matchedAggregateObj.id,
                                )
                              : onJumpToEventStormStep,
                        ),
                      ),
                    if (extSystemLabel != null)
                      Tooltip(
                        message: onJumpToEventStormStep != null
                            ? esJumpTooltip
                            : extSystemLabel,
                        child: _CompactBadge(
                          icon: Icons.cloud_outlined,
                          label: extSystemLabel,
                          backgroundColor: colors.secondaryContainer.withValues(
                            alpha: 0.75,
                          ),
                          foregroundColor: colors.onSecondaryContainer,
                          onTap: onJumpToEventStormStep,
                        ),
                      ),
                  ],
                ),
              ),
              if (onJumpToEventStormStep != null)
                Tooltip(
                  message: esJumpTooltip,
                  child: IconButton(
                    key: ValueKey('ux-action-jump-es-btn-$actionId'),
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    visualDensity: VisualDensity.compact,
                    onPressed: onJumpToEventStormStep,
                  ),
                ),
            ],
          ),
          if (step.command.payload.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Entrées :',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                for (final field in step.command.payload)
                  _CompactBadge(
                    label: field,
                    backgroundColor: colors.surface,
                    foregroundColor: colors.onSurface,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          if (step.hasOutcomes)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final outcome in step.outcomes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Tooltip(
                          message: [
                            if (outcome.domainEvent.data.isNotEmpty)
                              'Données émises : ${outcome.domainEvent.data.join(', ')}',
                            if (onJumpToEventStormStep != null) esJumpTooltip,
                          ].join('\n'),
                          child: _CompactBadge(
                            key: ValueKey(
                              'ux-action-es-evt-badge-$actionId-${outcome.domainEvent.id}',
                            ),
                            icon: outcome.isError
                                ? Icons.error_outline_rounded
                                : Icons.check_circle_outline_rounded,
                            label:
                                '${outcome.domainEvent.id} · ${outcome.domainEvent.name}',
                            backgroundColor: outcome.isError
                                ? colors.errorContainer
                                : colors.tertiaryContainer,
                            foregroundColor: outcome.isError
                                ? colors.onErrorContainer
                                : colors.onTertiaryContainer,
                            onTap: onJumpToEventStormStep,
                          ),
                        ),
                        Text(
                          outcome.condition,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            )
          else if (step.domainEvent != null)
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Produit :',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Tooltip(
                  message: [
                    if (step.domainEvent!.data.isNotEmpty)
                      'Données émises : ${step.domainEvent!.data.join(', ')}'
                    else
                      step.domainEvent!.name,
                    if (onJumpToEventStormStep != null) esJumpTooltip,
                  ].join('\n'),
                  child: _CompactBadge(
                    key: ValueKey(
                      'ux-action-es-evt-badge-$actionId-${step.domainEvent!.id}',
                    ),
                    icon: Icons.flag_outlined,
                    label:
                        '${step.domainEvent!.id} · ${step.domainEvent!.name}',
                    backgroundColor: colors.tertiaryContainer,
                    foregroundColor: colors.onTertiaryContainer,
                    onTap: onJumpToEventStormStep,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// =============================================================================
// TAB 3 — ÉTATS UX (VIDE, CHARGEMENT, ERREURS, LECTURE SEULE)
// =============================================================================

class _ScreenStatesTab extends StatefulWidget {
  const _ScreenStatesTab({
    required this.project,
    required this.screen,
    required this.onUpdateScreen,
    this.onJumpToBusinessRule,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final Future<void> Function(UxScreenSpec updated) onUpdateScreen;
  final ValueChanged<String>? onJumpToBusinessRule;

  @override
  State<_ScreenStatesTab> createState() => _ScreenStatesTabState();
}

class _ScreenStatesTabState extends State<_ScreenStatesTab> {
  static const List<(String, String)> _standardLoadingPatterns = [
    ('skeleton', 'Squelette structurel (skeleton)'),
    ('spinner', 'Indicateur circulaire (spinner)'),
    ('progressive', 'Chargement progressif par blocs (progressive)'),
    ('optimistic', 'Mise à jour optimiste instantanée (optimistic)'),
  ];

  late final TextEditingController _emptyTitleCtrl;
  late final TextEditingController _emptyCtaCtrl;
  late final TextEditingController _errorHandlingCtrl;
  late final FocusNode _emptyTitleFocus;
  late final FocusNode _emptyCtaFocus;
  late final FocusNode _errorFocus;
  late String _loadingPattern;
  late List<String> _readOnlyRuleIds;

  @override
  void initState() {
    super.initState();
    final states = widget.screen.states;
    _emptyTitleCtrl = TextEditingController(text: states.emptyStateTitle);
    _emptyCtaCtrl = TextEditingController(text: states.emptyStateCta);
    _errorHandlingCtrl = TextEditingController(text: states.errorHandling);
    _loadingPattern = states.loadingPattern.trim().isEmpty
        ? 'skeleton'
        : states.loadingPattern.trim();
    _readOnlyRuleIds = List<String>.from(states.readOnlyRuleIds);

    _emptyTitleFocus = FocusNode()..addListener(_onFieldBlur);
    _emptyCtaFocus = FocusNode()..addListener(_onFieldBlur);
    _errorFocus = FocusNode()..addListener(_onFieldBlur);
  }

  void _onFieldBlur() {
    if (!_emptyTitleFocus.hasFocus &&
        !_emptyCtaFocus.hasFocus &&
        !_errorFocus.hasFocus) {
      _commitStatesIfChanged();
    }
  }

  @override
  void didUpdateWidget(covariant _ScreenStatesTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.screen.id != widget.screen.id ||
        oldWidget.screen.states != widget.screen.states) {
      final s = widget.screen.states;
      if (_emptyTitleCtrl.text != s.emptyStateTitle) {
        _emptyTitleCtrl.text = s.emptyStateTitle;
      }
      if (_emptyCtaCtrl.text != s.emptyStateCta) {
        _emptyCtaCtrl.text = s.emptyStateCta;
      }
      if (_errorHandlingCtrl.text != s.errorHandling) {
        _errorHandlingCtrl.text = s.errorHandling;
      }
      _loadingPattern = s.loadingPattern.trim().isEmpty
          ? 'skeleton'
          : s.loadingPattern.trim();
      _readOnlyRuleIds = List<String>.from(s.readOnlyRuleIds);
    }
  }

  @override
  void dispose() {
    _emptyTitleFocus.dispose();
    _emptyCtaFocus.dispose();
    _errorFocus.dispose();
    _emptyTitleCtrl.dispose();
    _emptyCtaCtrl.dispose();
    _errorHandlingCtrl.dispose();
    super.dispose();
  }

  UxScreenStatesSpec _buildDraftStates() => UxScreenStatesSpec(
    emptyStateTitle: _emptyTitleCtrl.text.trim(),
    emptyStateCta: _emptyCtaCtrl.text.trim(),
    loadingPattern: _loadingPattern.trim().isEmpty
        ? 'skeleton'
        : _loadingPattern.trim(),
    errorHandling: _errorHandlingCtrl.text.trim(),
    readOnlyRuleIds: _readOnlyRuleIds,
  );

  Future<void> _commitStatesIfChanged() async {
    if (!SpecForgePrismScope.of(context).canEdit) return;
    final nextStates = _buildDraftStates();
    if (nextStates == widget.screen.states) return;
    await widget.onUpdateScreen(widget.screen.copyWith(states: nextStates));
  }

  Future<void> _openAddReadOnlyRuleDialog() async {
    final selected = await showDialog<List<String>>(
      context: context,
      builder: (ctx) => _ReadOnlyRulePickerDialog(
        rules: widget.project.businessRules,
        existingRuleRefs: _readOnlyRuleIds,
      ),
    );
    if (selected == null || selected.isEmpty || !mounted) return;

    var next = List<String>.from(_readOnlyRuleIds);
    for (final ref in selected) {
      final resolved = _resolveRule(widget.project, ref);
      if (resolved != null) {
        next = _toggleRuleRef(next, resolved, selected: true);
      } else if (!next.any((r) => r.toLowerCase() == ref.toLowerCase())) {
        next.add(ref);
      }
    }
    setState(() => _readOnlyRuleIds = next);
    await _commitStatesIfChanged();
  }

  Future<void> _removeReadOnlyRuleRef(String ruleRef) async {
    final resolved = _resolveRule(widget.project, ruleRef);
    final next = resolved != null
        ? _toggleRuleRef(_readOnlyRuleIds, resolved, selected: false)
        : _readOnlyRuleIds
              .where(
                (r) =>
                    r.trim().toLowerCase() != ruleRef.trim().toLowerCase(),
              )
              .toList();
    setState(() => _readOnlyRuleIds = next);
    await _commitStatesIfChanged();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final loadingOptions = <(String, String)>[
      ..._standardLoadingPatterns,
      if (!_standardLoadingPatterns.any((p) => p.$1 == _loadingPattern))
        (_loadingPattern, _loadingPattern),
    ];
    final canEdit = SpecForgePrismScope.of(context).canEdit;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'États transitoires, vides & lecture seule',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const ValueKey('ux-states-empty-title-field'),
                  controller: _emptyTitleCtrl,
                  focusNode: _emptyTitleFocus,
                  readOnly: !canEdit,
                  onSubmitted: canEdit ? (_) => _commitStatesIfChanged() : null,
                  decoration: const InputDecoration(
                    labelText: 'Titre de l’état vide (emptyStateTitle)',
                    hintText: 'Ex. Aucune commande enregistrée pour le moment',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const ValueKey('ux-states-empty-cta-field'),
                  controller: _emptyCtaCtrl,
                  focusNode: _emptyCtaFocus,
                  readOnly: !canEdit,
                  onSubmitted: canEdit ? (_) => _commitStatesIfChanged() : null,
                  decoration: const InputDecoration(
                    labelText:
                        'Appel à l’action de l’état vide (emptyStateCta)',
                    hintText: 'Ex. Créer une première commande',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Pattern de chargement (loadingPattern)',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final (value, tooltip) in loadingOptions)
                      Tooltip(
                        message: tooltip,
                        child: ChoiceChip(
                          key: ValueKey('ux-loading-pattern-$value'),
                          label: Text(value),
                          selected: _loadingPattern == value,
                          onSelected: canEdit
                              ? (selected) {
                                  if (!selected) return;
                                  setState(() => _loadingPattern = value);
                                  _commitStatesIfChanged();
                                }
                              : null,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  key: const ValueKey('ux-states-error-handling-field'),
                  controller: _errorHandlingCtrl,
                  focusNode: _errorFocus,
                  readOnly: !canEdit,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Gestion des erreurs & reprise (errorHandling)',
                    hintText: 'Ex. Bandeau non bloquant avec bouton Réessayer et conservation de la saisie locale',
                    border: OutlineInputBorder(),
                  ),
                ),
                const Divider(height: 28),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Règles de lecture seule (${_readOnlyRuleIds.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Tooltip(
                      message: widget.project.businessRules.isEmpty
                          ? 'Aucune règle RG définie dans le projet / évolution'
                          : 'Associer une ou plusieurs règles RG verrouillant cet écran en lecture seule',
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('ux-add-readonly-rule-btn'),
                        onPressed: canEdit && widget.project.businessRules.isNotEmpty
                            ? _openAddReadOnlyRuleDialog
                            : null,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('+ Ajouter une règle'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_readOnlyRuleIds.isEmpty)
                  Container(
                    key: const ValueKey('ux-readonly-rules-empty-box'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Text(
                      widget.project.businessRules.isEmpty
                          ? 'Aucune règle de gestion définie dans le projet / évolution. Utilisez « Règles RG ↗ » dans la barre supérieure pour gérer les règles métier.'
                          : 'Aucune règle de lecture seule définie sur cet écran.\nCliquez sur « + Ajouter une règle » pour rattacher les règles RG-xxx qui verrouillent l’édition.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  )
                else
                  Column(
                    children: [
                      for (final ruleRef in _readOnlyRuleIds)
                        _ReadOnlyRuleTile(
                          project: widget.project,
                          screen: widget.screen,
                          ruleRef: ruleRef,
                          onDelete: () => _removeReadOnlyRuleRef(ruleRef),
                          onJumpToBusinessRule: widget.onJumpToBusinessRule,
                        ),
                    ],
                  ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.icon(
                    key: const ValueKey('ux-save-screen-states-btn'),
                    onPressed: SpecForgePrismScope.of(context).canEdit
                        ? _commitStatesIfChanged
                        : null,
                    icon: const Icon(Icons.save_outlined, size: 16),
                    label: const Text('Enregistrer les états UX'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ReadOnlyRuleTile extends StatelessWidget {
  const _ReadOnlyRuleTile({
    required this.project,
    required this.screen,
    required this.ruleRef,
    required this.onDelete,
    this.onJumpToBusinessRule,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final String ruleRef;
  final VoidCallback onDelete;
  final ValueChanged<String>? onJumpToBusinessRule;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rule = _resolveRule(project, ruleRef);

    final summaryParts = <String>[
      if (rule != null && rule.condition.trim().isNotEmpty)
        'Si ${rule.condition.trim()}',
      if (rule != null && rule.effect.trim().isNotEmpty)
        'Alors ${rule.effect.trim()}',
    ];
    final subtitle = rule == null
        ? 'Règle absente des Règles de gestion (cliquer sur le badge pour détails).'
        : (summaryParts.isNotEmpty
              ? summaryParts.join(' → ')
              : rule.description.trim());

    return Container(
      key: ValueKey('ux-readonly-rule-tile-${rule?.id ?? ruleRef}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: rule == null
              ? colors.error.withValues(alpha: 0.5)
              : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tooltip(
                      message: rule != null
                          ? '${rule.code} — ${rule.title}${onJumpToBusinessRule != null ? '\nCliquer pour ouvrir dans Règles de gestion ↗' : ''}'
                          : 'Règle introuvable : $ruleRef (cliquer pour détails)',
                      child: _CompactBadge(
                        key: rule == null
                            ? ValueKey('ux-readonly-broken-rule-badge-$ruleRef')
                            : ValueKey('ux-readonly-rule-badge-${rule.id}'),
                        icon: rule != null
                            ? Icons.gavel_rounded
                            : Icons.link_off_rounded,
                        label: rule != null
                            ? (rule.code.trim().isNotEmpty
                                  ? rule.code.trim()
                                  : rule.id)
                            : ruleRef,
                        backgroundColor: rule != null
                            ? colors.secondaryContainer
                            : colors.errorContainer,
                        foregroundColor: rule != null
                            ? colors.onSecondaryContainer
                            : colors.onErrorContainer,
                        onTap: rule == null
                            ? () => showSpecAnomalyDialog(
                                context,
                                title:
                                    'Règle de lecture seule introuvable — $ruleRef',
                                subtitle: '${screen.code} · ${screen.name}',
                                items: <SpecAnomalyCauseItem>[
                                  SpecAnomalyCauseItem(
                                    code: ruleRef,
                                    title:
                                        'La règle « $ruleRef » est absente des Règles de gestion',
                                    description:
                                        'L’état UX de l’écran « ${screen.name} » (${screen.code}) référence la règle de lecture seule « $ruleRef », '
                                        'qui n’existe pas (ou a été supprimée) dans l’étape Règles de gestion.',
                                    suggestion:
                                        'Retirez cette règle de l’écran ou recréez la règle « $ruleRef » dans le Wizard Métier.',
                                  ),
                                ],
                              )
                            : (onJumpToBusinessRule == null
                                  ? null
                                  : () => onJumpToBusinessRule!(rule.id)),
                      ),
                    ),
                    Text(
                      rule?.title ?? 'Règle introuvable',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: rule == null ? colors.error : null,
                      ),
                    ),
                    if (rule != null)
                      _CompactBadge(
                        label: rule.category.label,
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurfaceVariant,
                      ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('ux-readonly-rule-delete-${rule?.id ?? ruleRef}'),
                tooltip: 'Retirer cette règle de lecture seule',
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                visualDensity: VisualDensity.compact,
                onPressed: SpecForgePrismScope.of(context).canEdit
                    ? onDelete
                    : null,
              ),
            ],
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ReadOnlyRulePickerDialog extends StatefulWidget {
  const _ReadOnlyRulePickerDialog({
    required this.rules,
    required this.existingRuleRefs,
  });

  final List<BusinessRuleSpec> rules;
  final List<String> existingRuleRefs;

  @override
  State<_ReadOnlyRulePickerDialog> createState() =>
      _ReadOnlyRulePickerDialogState();
}

class _ReadOnlyRulePickerDialogState extends State<_ReadOnlyRulePickerDialog> {
  final TextEditingController _searchCtrl = TextEditingController();
  final Set<String> _selectedRuleIds = <String>{};

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final availableRules = <BusinessRuleSpec>[
      for (final rule in widget.rules)
        if (!_containsRuleRef(widget.existingRuleRefs, rule)) rule,
    ];
    final query = _searchCtrl.text.trim().toLowerCase();
    final filtered = query.isEmpty
        ? availableRules
        : availableRules.where((rule) {
            return rule.code.toLowerCase().contains(query) ||
                rule.title.toLowerCase().contains(query) ||
                rule.category.label.toLowerCase().contains(query) ||
                rule.condition.toLowerCase().contains(query) ||
                rule.effect.toLowerCase().contains(query);
          }).toList();

    return AlertDialog(
      title: const Text('Ajouter des règles de lecture seule'),
      content: SizedBox(
        width: 560,
        height: 420,
        child: availableRules.isEmpty
            ? Center(
                child: Text(
                  'Toutes les règles de gestion du projet sont déjà associées en lecture seule sur cet écran.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    key: const ValueKey('ux-readonly-rule-search-field'),
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      isDense: true,
                      prefixIcon: const Icon(Icons.search_rounded, size: 18),
                      hintText: 'Filtrer par code RG, intitulé ou condition…',
                      border: const OutlineInputBorder(),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Effacer le filtre',
                              icon: const Icon(Icons.clear_rounded, size: 16),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              'Aucune règle ne correspond à « ${_searchCtrl.text.trim()} ».',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          )
                        : ListView.separated(
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final rule = filtered[index];
                              final isSelected = _selectedRuleIds.contains(
                                rule.id,
                              );
                              final codeLabel = rule.code.trim().isNotEmpty
                                  ? rule.code.trim()
                                  : rule.id;
                              final details = <String>[
                                if (rule.condition.trim().isNotEmpty)
                                  'Si ${rule.condition.trim()}',
                                if (rule.effect.trim().isNotEmpty)
                                  'Alors ${rule.effect.trim()}',
                              ].join(' → ');
                              return CheckboxListTile(
                                key: ValueKey(
                                  'ux-readonly-picker-rule-${rule.id}',
                                ),
                                dense: true,
                                controlAffinity:
                                    ListTileControlAffinity.leading,
                                value: isSelected,
                                onChanged: (checked) => setState(() {
                                  if (checked == true) {
                                    _selectedRuleIds.add(rule.id);
                                  } else {
                                    _selectedRuleIds.remove(rule.id);
                                  }
                                }),
                                title: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    _CompactBadge(
                                      icon: Icons.gavel_rounded,
                                      label: codeLabel,
                                      backgroundColor:
                                          colors.secondaryContainer,
                                      foregroundColor:
                                          colors.onSecondaryContainer,
                                    ),
                                    Text(
                                      rule.title,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ],
                                ),
                                subtitle: details.isEmpty
                                    ? null
                                    : Text(
                                        details,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ux-readonly-rule-dialog-add-btn'),
          onPressed: _selectedRuleIds.isEmpty
              ? null
              : () {
                  final canonicalRefs = <String>[
                    for (final rule in availableRules)
                      if (_selectedRuleIds.contains(rule.id))
                        rule.code.trim().isNotEmpty
                            ? rule.code.trim()
                            : rule.id,
                  ];
                  Navigator.of(context).pop(canonicalRefs);
                },
          child: Text(
            _selectedRuleIds.isEmpty
                ? 'Ajouter'
                : 'Ajouter (${_selectedRuleIds.length})',
          ),
        ),
      ],
    );
  }
}

// =============================================================================
// DIALOGUES — CRÉATION / ÉDITION D'ÉCRAN, SLOT, ACTION & ENRICHISSEMENT MÉTIER
// =============================================================================

class _ScreenShellSelectorChip extends StatelessWidget {
  const _ScreenShellSelectorChip({
    required this.shells,
    required this.currentShellId,
    required this.onSelected,
    super.key,
  });

  final List<UxShellSpec> shells;
  final String currentShellId;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final matched = currentShellId.isEmpty
        ? null
        : shells.where((s) => s.id == currentShellId).firstOrNull;
    final hasShell = matched != null;
    final label = hasShell
        ? 'Cadre : ${matched.name}'
        : (currentShellId.isNotEmpty
              ? 'Cadre inconnu : $currentShellId'
              : 'Sans cadre (autonome)');

    return Tooltip(
      message: 'Choisir le cadre applicatif (Shell SuperDesigner) de cette route',
      child: PopupMenuButton<String>(
        enabled: SpecForgePrismScope.of(context).canEdit,
        onSelected: onSelected,
        itemBuilder: (_) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: '',
            child: Row(
              children: [
                Icon(
                  currentShellId.isEmpty
                      ? Icons.check_rounded
                      : Icons.web_asset_off_outlined,
                  size: 16,
                ),
                const SizedBox(width: 8),
                const Flexible(
                  child: Text(
                    'Sans cadre (page autonome)',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const PopupMenuDivider(),
          for (final shell in shells)
            PopupMenuItem<String>(
              value: shell.id,
              child: Row(
                children: [
                  Icon(
                    shell.id == currentShellId
                        ? Icons.check_rounded
                        : Icons.web_outlined,
                    size: 16,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      '${shell.name} (${shell.pattern.label})',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: hasShell
                ? colors.secondaryContainer
                : colors.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: hasShell
                  ? colors.secondary.withValues(alpha: 0.45)
                  : colors.outlineVariant,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.web_outlined,
                size: 13,
                color: hasShell
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: hasShell
                      ? colors.onSecondaryContainer
                      : colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Icons.arrow_drop_down_rounded,
                size: 16,
                color: hasShell
                    ? colors.onSecondaryContainer
                    : colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScreenMetaDialogResult {
  const _ScreenMetaDialogResult({required this.screen, this.routeShellId});

  final UxScreenSpec screen;
  final String? routeShellId;
}

class _ScreenMetaDialog extends StatefulWidget {
  const _ScreenMetaDialog({
    required this.project,
    this.existing,
    this.suggestedCode,
  });

  final SpecForgeProject project;
  final UxScreenSpec? existing;
  final String? suggestedCode;

  @override
  State<_ScreenMetaDialog> createState() => _ScreenMetaDialogState();
}

class _ScreenMetaDialogState extends State<_ScreenMetaDialog> {
  late final TextEditingController _codeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _purposeCtrl;
  late String _routeId;
  late String _routeShellId;
  bool _routeShellEdited = false;
  late UxScreenPattern _pattern;
  late String _primaryObjectId;
  late List<String> _personaIds;
  late List<String> _useCaseIds;
  late List<String> _requirementIds;
  bool _resetZonesToPattern = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    final ux = widget.project.uxSpec;

    _codeCtrl = TextEditingController(
      text:
          existing?.code ??
          widget.suggestedCode ??
          _nextScreenCode(ux.screens),
    );
    _nameCtrl = TextEditingController(text: existing?.name ?? '');
    _purposeCtrl = TextEditingController(text: existing?.purpose ?? '');

    final rawRouteId = existing?.routeId.trim() ?? '';
    _routeId = rawRouteId.isEmpty
        ? ''
        : (ux.navigation.findRoute(rawRouteId)?.id ?? rawRouteId);
    final initialRoute = _routeId.isEmpty
        ? null
        : ux.navigation.findRoute(_routeId);
    _routeShellId =
        initialRoute != null &&
            !initialRoute.pageType.isModal &&
            ux.navigation.shells.any((s) => s.id == initialRoute.shellId)
        ? initialRoute.shellId
        : '';

    _pattern = existing?.pattern ?? UxScreenPattern.masterDetail;

    final rawObjId = existing?.primaryObjectId.trim() ?? '';
    _primaryObjectId = rawObjId.isEmpty
        ? ''
        : (widget.project.findBusinessObject(rawObjId)?.id ?? rawObjId);

    _personaIds = List<String>.from(existing?.personaIds ?? const <String>[]);
    _useCaseIds = List<String>.from(existing?.useCaseIds ?? const <String>[]);
    _requirementIds = List<String>.from(
      existing?.requirementIds ?? const <String>[],
    );
  }

  @override
  void dispose() {
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _purposeCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      setState(() => _errorText = 'Le nom de l’écran est obligatoire.');
      return;
    }
    final code = _codeCtrl.text.trim().isEmpty
        ? _nextScreenCode(widget.project.uxSpec.screens)
        : _codeCtrl.text.trim();

    final existing = widget.existing;
    final usedIds = <String>{
      for (final s in widget.project.uxSpec.screens) s.id,
    };
    final id =
        existing?.id ??
        _uniqueId(
          'scr_${_slugifyIdentifier(name, fallback: 'screen')}',
          usedIds,
        );

    List<UxScreenZoneSpec> zones;
    if (existing == null || _resetZonesToPattern) {
      final defaults = UxScreenSpec.defaultZonesForPattern(_pattern);
      zones = _primaryObjectId.isEmpty
          ? defaults
          : [
              for (final z in defaults)
                z.copyWith(
                  slots: [
                    for (final slot in z.slots)
                      if (_slotSupportsObjectBinding(slot.kind))
                        slot.copyWith(businessObjectId: _primaryObjectId)
                      else
                        slot,
                  ],
                ),
            ];
    } else {
      zones = existing.zones;
    }

    final result = UxScreenSpec(
      id: id,
      code: code,
      name: name,
      routeId: _routeId,
      pattern: _pattern,
      purpose: _purposeCtrl.text.trim(),
      personaIds: _personaIds,
      useCaseIds: _useCaseIds,
      requirementIds: _requirementIds,
      primaryObjectId: _primaryObjectId,
      zones: zones,
      actions: existing?.actions ?? const <UxScreenAction>[],
      states:
          existing?.states ??
          UxScreenStatesSpec(
            emptyStateTitle: 'Aucun élément à afficher sur $name',
          ),
    );

    Navigator.of(context).pop(
      _ScreenMetaDialogResult(
        screen: result,
        routeShellId: _routeShellEdited ? _routeShellId : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existing != null;
    final routes = widget.project.uxSpec.navigation.routes;
    final objects = widget.project.businessObjects;
    final personas = widget.project.vision.personas;
    final useCases = widget.project.cahierDesCharges.useCases;
    final requirements = widget.project.cahierDesCharges.functionalRequirements;

    final routeItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(
        value: '',
        child: Text('Aucune route associée', overflow: TextOverflow.ellipsis),
      ),
      for (final r in routes)
        DropdownMenuItem<String>(
          value: r.id,
          child: Text(
            '${r.path} — ${r.title}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (_routeId.isNotEmpty && !routes.any((r) => r.id == _routeId))
        DropdownMenuItem<String>(
          value: _routeId,
          child: Text(
            '$_routeId (introuvable)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    final objectItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(
        value: '',
        child: Text(
          'Aucun objet métier principal',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      for (final o in objects)
        DropdownMenuItem<String>(
          value: o.id,
          child: Text(
            '${o.name} (${o.technicalName})',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (_primaryObjectId.isNotEmpty &&
          !objects.any((o) => o.id == _primaryObjectId))
        DropdownMenuItem<String>(
          value: _primaryObjectId,
          child: Text(
            '$_primaryObjectId (introuvable)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    return AlertDialog(
      title: Text(
        isEditing
            ? 'Métadonnées de ${widget.existing!.code}'
            : 'Nouvel écran UX',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 130,
                    child: TextField(
                      key: const ValueKey('ux-screen-code-field'),
                      controller: _codeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const ValueKey('ux-screen-name-field'),
                      controller: _nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Nom de l’écran *',
                        errorText: _errorText,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('ux-screen-route-dropdown'),
                initialValue: _routeId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Route associée (routeId)',
                  border: OutlineInputBorder(),
                ),
                items: routeItems,
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    _routeId = val;
                    final matched = val.isEmpty
                        ? null
                        : routes.where((r) => r.id == val).firstOrNull;
                    if (matched != null) {
                      if (_nameCtrl.text.trim().isEmpty) {
                        _nameCtrl.text = matched.title;
                      }
                      _routeShellId =
                          !matched.pageType.isModal &&
                              widget.project.uxSpec.navigation.shells.any(
                                (s) => s.id == matched.shellId,
                              )
                          ? matched.shellId
                          : '';
                      _routeShellEdited = false;
                    } else {
                      _routeShellId = '';
                      _routeShellEdited = false;
                    }
                  });
                },
              ),
              if (widget.project.uxSpec.navigation.shells.isNotEmpty &&
                  _routeId.isNotEmpty) ...[
                () {
                  final selectedRoute = routes
                      .where((r) => r.id == _routeId)
                      .firstOrNull;
                  if (selectedRoute == null) return const SizedBox.shrink();
                  if (selectedRoute.pageType.isModal) {
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Route modale (${selectedRoute.pageType.label}) : aucun cadre applicatif attaché dans SuperDesigner.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    );
                  }
                  return Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('ux-screen-shell-dropdown-$_routeShellId'),
                      initialValue: _routeShellId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Cadre applicatif de la route (Shell)',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String>(
                          value: '',
                          child: Text(
                            'Sans cadre (page autonome)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final shell
                            in widget.project.uxSpec.navigation.shells)
                          DropdownMenuItem<String>(
                            value: shell.id,
                            child: Text(
                              '${shell.name} (${shell.pattern.label})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() {
                          _routeShellId = val;
                          _routeShellEdited = true;
                        });
                      },
                    ),
                  );
                }(),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<UxScreenPattern>(
                key: const ValueKey('ux-screen-pattern-dropdown'),
                initialValue: _pattern,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Pattern spatial',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final p in UxScreenPattern.values)
                    DropdownMenuItem<UxScreenPattern>(
                      value: p,
                      child: Text(p.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _pattern = val);
                },
              ),
              if (isEditing) ...[
                const SizedBox(height: 6),
                CheckboxListTile(
                  key: const ValueKey('ux-screen-reset-zones-checkbox'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: _resetZonesToPattern,
                  title: const Text(
                    'Réinitialiser les zones selon le pattern sélectionné',
                  ),
                  onChanged: (val) =>
                      setState(() => _resetZonesToPattern = val ?? false),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('ux-screen-primary-object-dropdown'),
                initialValue: _primaryObjectId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Objet métier principal (primaryObjectId)',
                  border: OutlineInputBorder(),
                ),
                items: objectItems,
                onChanged: (val) {
                  if (val != null) setState(() => _primaryObjectId = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('ux-screen-purpose-field'),
                controller: _purposeCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Intention fonctionnelle (purpose)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (personas.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Personas cibles',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final p in personas)
                      FilterChip(
                        label: Text(p.name),
                        selected: _containsAlias(_personaIds, [p.id, p.name]),
                        onSelected: (sel) => setState(() {
                          _personaIds = _toggleAlias(_personaIds, p.id, [
                            p.id,
                            p.name,
                          ], selected: sel);
                        }),
                      ),
                  ],
                ),
              ],
              if (useCases.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Capacités fonctionnelles couvertes',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final uc in useCases)
                      FilterChip(
                        label: Text(uc.title),
                        selected: _containsAlias(_useCaseIds, [
                          uc.id,
                          uc.title,
                        ]),
                        onSelected: (sel) => setState(() {
                          _useCaseIds = _toggleAlias(_useCaseIds, uc.id, [
                            uc.id,
                            uc.title,
                          ], selected: sel);
                        }),
                      ),
                  ],
                ),
              ],
              if (requirements.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Exigences fonctionnelles (EXF-xxx)',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final req in requirements)
                      FilterChip(
                        label: Text('${req.code} · ${req.title}'),
                        selected: _containsAlias(_requirementIds, [
                          req.id,
                          req.code,
                        ]),
                        onSelected: (sel) => setState(() {
                          final canonical = req.code.trim().isNotEmpty
                              ? req.code.trim()
                              : req.id;
                          _requirementIds = _toggleAlias(
                            _requirementIds,
                            canonical,
                            [req.id, req.code],
                            selected: sel,
                          );
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ux-screen-meta-save-btn'),
          onPressed: _submit,
          child: Text(isEditing ? 'Enregistrer' : 'Créer'),
        ),
      ],
    );
  }
}

class _ZoneSlotDialog extends StatefulWidget {
  const _ZoneSlotDialog({
    required this.project,
    required this.screen,
    required this.usedSlotIds,
    this.existing,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final Set<String> usedSlotIds;
  final UxZoneWidgetSlot? existing;

  @override
  State<_ZoneSlotDialog> createState() => _ZoneSlotDialogState();
}

class _ZoneSlotDialogState extends State<_ZoneSlotDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _summaryCtrl;
  late UxWidgetKind _kind;
  late String _businessObjectId;
  late List<String> _attributeNames;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _kind = existing?.kind ?? UxWidgetKind.detailCard;
    _titleCtrl = TextEditingController(text: existing?.title ?? _kind.label);
    _summaryCtrl = TextEditingController(text: existing?.summary ?? '');

    final rawObj = existing != null
        ? existing.businessObjectId.trim()
        : widget.screen.primaryObjectId.trim();
    _businessObjectId = rawObj.isEmpty
        ? ''
        : (widget.project.findBusinessObject(rawObj)?.id ?? rawObj);

    _attributeNames = List<String>.from(
      existing?.attributeNames ?? const <String>[],
    );
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _summaryCtrl.dispose();
    super.dispose();
  }

  List<BusinessAttribute> _availableAttributes() {
    if (_businessObjectId.isEmpty) return const <BusinessAttribute>[];
    final obj = widget.project.findBusinessObject(_businessObjectId);
    return obj?.attributes ?? const <BusinessAttribute>[];
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      setState(() => _errorText = 'Le titre du bloc est obligatoire.');
      return;
    }
    final id =
        widget.existing?.id ??
        _uniqueId(
          'slot_${_slugifyIdentifier(title, fallback: 'bloc')}',
          widget.usedSlotIds,
        );

    Navigator.of(context).pop(
      UxZoneWidgetSlot(
        id: id,
        title: title,
        kind: _kind,
        businessObjectId: _businessObjectId,
        attributeNames: _attributeNames,
        summary: _summaryCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final objects = widget.project.businessObjects;
    final availableAttrs = _availableAttributes();
    final availableAttrNames = <String>{for (final a in availableAttrs) a.name};

    final objectItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(
        value: '',
        child: Text('Aucun objet métier lié', overflow: TextOverflow.ellipsis),
      ),
      for (final o in objects)
        DropdownMenuItem<String>(
          value: o.id,
          child: Text(
            '${o.name} (${o.technicalName})',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (_businessObjectId.isNotEmpty &&
          !objects.any((o) => o.id == _businessObjectId))
        DropdownMenuItem<String>(
          value: _businessObjectId,
          child: Text(
            '$_businessObjectId (introuvable)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Ajouter un bloc dans la zone'
            : 'Modifier « ${widget.existing!.title} »',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('ux-slot-title-field'),
                controller: _titleCtrl,
                decoration: InputDecoration(
                  labelText: 'Titre du bloc *',
                  errorText: _errorText,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<UxWidgetKind>(
                key: const ValueKey('ux-slot-kind-dropdown'),
                initialValue: _kind,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Famille de composant (UxWidgetKind)',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final k in UxWidgetKind.values)
                    DropdownMenuItem<UxWidgetKind>(
                      value: k,
                      child: Text(k.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (val) {
                  if (val == null) return;
                  final previousDefault = _kind.label;
                  setState(() {
                    if (_titleCtrl.text.trim().isEmpty ||
                        _titleCtrl.text.trim() == previousDefault) {
                      _titleCtrl.text = val.label;
                    }
                    _kind = val;
                  });
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('ux-slot-object-dropdown'),
                initialValue: _businessObjectId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Objet métier lié (businessObjectId)',
                  border: OutlineInputBorder(),
                ),
                items: objectItems,
                onChanged: (val) {
                  if (val == null) return;
                  setState(() {
                    _businessObjectId = val;
                    final nextObj = val.isEmpty
                        ? null
                        : widget.project.findBusinessObject(val);
                    final validNames = <String>{
                      if (nextObj != null)
                        for (final a in nextObj.attributes) a.name,
                    };
                    _attributeNames = _attributeNames
                        .where(validNames.contains)
                        .toList();
                  });
                },
              ),
              const SizedBox(height: 14),
              Text(
                'Attributs métiers projetés (attributeNames)',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              if (availableAttrs.isEmpty)
                Text(
                  _businessObjectId.isEmpty
                      ? 'Sélectionnez un objet métier pour choisir ses attributs.'
                      : 'Cet objet métier ne possède pas encore d’attributs.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final attr in availableAttrs)
                      Tooltip(
                        message:
                            '${attr.type.label}${attr.required ? ' (requis)' : ''}${attr.description.isNotEmpty ? ' — ${attr.description}' : ''}',
                        child: FilterChip(
                          key: ValueKey('ux-slot-attr-chip-${attr.name}'),
                          label: Text(attr.name),
                          selected: _attributeNames.contains(attr.name),
                          onSelected: (sel) => setState(() {
                            if (sel) {
                              if (!_attributeNames.contains(attr.name)) {
                                _attributeNames = [
                                  ..._attributeNames,
                                  attr.name,
                                ];
                              }
                            } else {
                              _attributeNames = _attributeNames
                                  .where((n) => n != attr.name)
                                  .toList();
                            }
                          }),
                        ),
                      ),
                    for (final extra in _attributeNames.where(
                      (n) => !availableAttrNames.contains(n),
                    ))
                      FilterChip(
                        label: Text(extra),
                        selected: true,
                        onSelected: (_) => setState(() {
                          _attributeNames = _attributeNames
                              .where((n) => n != extra)
                              .toList();
                        }),
                      ),
                  ],
                ),
              const SizedBox(height: 14),
              TextField(
                key: const ValueKey('ux-slot-summary-field'),
                controller: _summaryCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Résumé / consignes d’agencement',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ux-slot-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _ScreenActionDialog extends StatefulWidget {
  const _ScreenActionDialog({
    required this.project,
    required this.usedActionIds,
    this.existing,
  });

  final SpecForgeProject project;
  final Set<String> usedActionIds;
  final UxScreenAction? existing;

  @override
  State<_ScreenActionDialog> createState() => _ScreenActionDialogState();
}

class _ScreenActionDialogState extends State<_ScreenActionDialog> {
  late final TextEditingController _labelCtrl;
  late final TextEditingController _descriptionCtrl;
  late final TextEditingController _confirmCtrl;
  late UxActionHierarchy _hierarchy;
  late String _targetRouteId;
  late String _eventStormStepRef;
  late List<String> _businessRuleIds;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _labelCtrl = TextEditingController(text: existing?.label ?? '');
    _descriptionCtrl = TextEditingController(text: existing?.description ?? '');
    _confirmCtrl = TextEditingController(
      text: existing?.confirmationMessage ?? '',
    );
    _hierarchy = existing?.hierarchy ?? UxActionHierarchy.secondary;

    final rawRoute = existing?.targetRouteId.trim() ?? '';
    _targetRouteId = rawRoute.isEmpty
        ? ''
        : (widget.project.uxSpec.navigation.findRoute(rawRoute)?.id ??
              rawRoute);

    final rawEsRef = existing?.eventStormStepRef.trim() ?? '';
    if (rawEsRef.isEmpty) {
      _eventStormStepRef = '';
    } else {
      final resolved = widget.project.eventStorming.resolveStepRef(rawEsRef);
      _eventStormStepRef = resolved != null
          ? EventStormingSpec.stepRefFor(
              resolved.document.id,
              resolved.step.step,
            )
          : rawEsRef;
    }

    _businessRuleIds = List<String>.from(
      existing?.businessRuleIds ?? const <String>[],
    );
  }

  @override
  void dispose() {
    _labelCtrl.dispose();
    _descriptionCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final label = _labelCtrl.text.trim();
    if (label.isEmpty) {
      setState(() => _errorText = 'Le libellé de l’action est obligatoire.');
      return;
    }
    final id =
        widget.existing?.id ??
        _uniqueId(
          'act_${_slugifyIdentifier(label, fallback: 'action')}',
          widget.usedActionIds,
        );

    Navigator.of(context).pop(
      UxScreenAction(
        id: id,
        label: label,
        hierarchy: _hierarchy,
        description: _descriptionCtrl.text.trim(),
        eventStormStepRef: _eventStormStepRef,
        businessRuleIds: _businessRuleIds,
        targetRouteId: _targetRouteId,
        confirmationMessage: _confirmCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final routes = widget.project.uxSpec.navigation.routes;
    final rules = widget.project.businessRules;
    final esDocs = widget.project.eventStorming.documents;
    final esStepOptions = <({String ref, EventStormDocument doc, EventStormStep step})>[
      for (final doc in esDocs)
        for (final step in doc.sortedSteps)
          (
            ref: EventStormingSpec.stepRefFor(doc.id, step.step),
            doc: doc,
            step: step,
          ),
    ];
    final selectedEsOption = _eventStormStepRef.isEmpty
        ? null
        : esStepOptions
              .where((o) => o.ref == _eventStormStepRef)
              .firstOrNull;

    final routeItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(
        value: '',
        child: Text('Aucune navigation', overflow: TextOverflow.ellipsis),
      ),
      for (final r in routes)
        DropdownMenuItem<String>(
          value: r.id,
          child: Text(
            '${r.path} — ${r.title}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (_targetRouteId.isNotEmpty &&
          !routes.any((r) => r.id == _targetRouteId))
        DropdownMenuItem<String>(
          value: _targetRouteId,
          child: Text(
            '$_targetRouteId (introuvable)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    final eventStormItems = <DropdownMenuItem<String>>[
      const DropdownMenuItem<String>(
        value: '',
        child: Text(
          'Aucune commande Event Storming liée',
          overflow: TextOverflow.ellipsis,
        ),
      ),
      for (final opt in esStepOptions)
        DropdownMenuItem<String>(
          value: opt.ref,
          child: Text(
            '[${opt.doc.meta.boundedContext}] #${opt.step.step} · ${opt.step.command.name} → ${opt.step.emittedEvents.map((e) => e.id).join(' / ')}',
            overflow: TextOverflow.ellipsis,
          ),
        ),
      if (_eventStormStepRef.isNotEmpty &&
          !esStepOptions.any((o) => o.ref == _eventStormStepRef))
        DropdownMenuItem<String>(
          value: _eventStormStepRef,
          child: Text(
            '$_eventStormStepRef (introuvable)',
            overflow: TextOverflow.ellipsis,
          ),
        ),
    ];

    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle action d’écran'
            : 'Modifier « ${widget.existing!.label} »',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('ux-action-label-field'),
                controller: _labelCtrl,
                decoration: InputDecoration(
                  labelText: 'Libellé du bouton / action *',
                  errorText: _errorText,
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('ux-action-description-field'),
                controller: _descriptionCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Effet attendu / ce que l’action produit',
                  hintText:
                      'Ex. Vérifie les identifiants ReachFive, bloque après 5 échecs ou ouvre la session 30 jours.',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<UxActionHierarchy>(
                key: const ValueKey('ux-action-hierarchy-dropdown'),
                initialValue: _hierarchy,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Hiérarchie visuelle',
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final h in UxActionHierarchy.values)
                    DropdownMenuItem<UxActionHierarchy>(
                      value: h,
                      child: Text(h.label, overflow: TextOverflow.ellipsis),
                    ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _hierarchy = val);
                },
              ),
              if (esStepOptions.isNotEmpty || _eventStormStepRef.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: const ValueKey('ux-action-event-storm-dropdown'),
                  initialValue: _eventStormStepRef,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Commande Event Storming liée (eventStormStepRef)',
                    border: OutlineInputBorder(),
                  ),
                  items: eventStormItems,
                  onChanged: (val) {
                    if (val == null) return;
                    setState(() {
                      _eventStormStepRef = val;
                      final picked = esStepOptions
                          .where((o) => o.ref == val)
                          .firstOrNull;
                      if (picked != null && _labelCtrl.text.trim().isEmpty) {
                        _labelCtrl.text = picked.step.command.name;
                      }
                    });
                  },
                ),
                if (selectedEsOption != null) ...[
                  const SizedBox(height: 8),
                  _ActionEventStormBridgeBox(
                    actionId: 'dialog_preview',
                    document: selectedEsOption.doc,
                    step: selectedEsOption.step,
                  ),
                ],
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('ux-action-route-dropdown'),
                initialValue: _targetRouteId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Route ou modale cible (targetRouteId)',
                  border: OutlineInputBorder(),
                ),
                items: routeItems,
                onChanged: (val) {
                  if (val != null) setState(() => _targetRouteId = val);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('ux-action-confirm-field'),
                controller: _confirmCtrl,
                decoration: const InputDecoration(
                  labelText:
                      'Message de confirmation (si sensible/destructrice)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Règles de gestion liées (RG-xxx)',
                style: Theme.of(context).textTheme.labelLarge,
              ),
              const SizedBox(height: 6),
              if (rules.isEmpty)
                Text(
                  'Aucune règle RG définie dans le projet / évolution.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final rule in rules)
                      FilterChip(
                        key: ValueKey('ux-action-rule-chip-${rule.id}'),
                        label: Text('${rule.code} · ${rule.title}'),
                        selected: _containsRuleRef(_businessRuleIds, rule),
                        onSelected: (sel) => setState(() {
                          _businessRuleIds = _toggleRuleRef(
                            _businessRuleIds,
                            rule,
                            selected: sel,
                          );
                        }),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ux-action-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

// =============================================================================
// COMPOSANTS PARTAGÉS & UTILITAIRES INTERNES
// =============================================================================

class _CompactBadge extends StatelessWidget {
  const _CompactBadge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
    this.onTap,
    super.key,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: pill,
      ),
    );
  }
}

bool _screenMatchesRoute(UxScreenSpec screen, UxRouteNode route) {
  final raw = screen.routeId.trim();
  if (raw.isEmpty) return false;
  final lower = raw.toLowerCase();
  if (route.id.toLowerCase() == lower) return true;
  final normalized = UxRouteNode.normalizePath(raw).toLowerCase();
  return route.path.toLowerCase() == lower ||
      route.path.toLowerCase() == normalized;
}

UxScreenPattern _inferPatternForRoute(
  UxRouteNode route,
  UxNavigationSpec navigation,
) {
  if (route.pageType == EditorPageType.a4Document) {
    return UxScreenPattern.documentA4;
  }
  if (route.pageType.isModal) {
    return UxScreenPattern.form;
  }
  final lowerTitle = route.title.toLowerCase();
  final lowerPath = route.path.toLowerCase();
  if (lowerTitle.contains('dashboard') ||
      lowerTitle.contains('tableau de bord') ||
      lowerPath == '/dashboard') {
    return UxScreenPattern.dashboard;
  }
  if (navigation.homeRouteId == route.id &&
      route.path == '/' &&
      (lowerTitle.contains('accueil') || lowerTitle.contains('pilotage'))) {
    return UxScreenPattern.dashboard;
  }
  return UxScreenPattern.masterDetail;
}

String _nextScreenCode(Iterable<UxScreenSpec> existing) {
  var maxIndex = 0;
  final pattern = RegExp(r'^SCR-(\d+)$', caseSensitive: false);
  final seenCodes = <String>{};
  for (final screen in existing) {
    seenCodes.add(screen.code.trim().toUpperCase());
    final match = pattern.firstMatch(screen.code.trim());
    if (match != null) {
      final parsed = int.tryParse(match.group(1)!) ?? 0;
      if (parsed > maxIndex) maxIndex = parsed;
    }
  }
  var next = math.max(maxIndex + 1, existing.length + 1);
  while (seenCodes.contains('SCR-${next.toString().padLeft(3, '0')}')) {
    next++;
  }
  return 'SCR-${next.toString().padLeft(3, '0')}';
}

double? _defaultSizeForZone(UxLayoutZoneName zone) => switch (zone) {
  UxLayoutZoneName.north => 64,
  UxLayoutZoneName.south => 56,
  UxLayoutZoneName.west => 320,
  UxLayoutZoneName.east => 300,
  UxLayoutZoneName.center => null,
};

bool _slotSupportsObjectBinding(UxWidgetKind kind) => switch (kind) {
  UxWidgetKind.kpiRow ||
  UxWidgetKind.dataTable ||
  UxWidgetKind.masterList ||
  UxWidgetKind.treeView ||
  UxWidgetKind.detailCard ||
  UxWidgetKind.formSection ||
  UxWidgetKind.chart => true,
  UxWidgetKind.tabGroup ||
  UxWidgetKind.toolbar ||
  UxWidgetKind.searchFilterBar ||
  UxWidgetKind.statusBanner => false,
};

String _formatNum(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toString();

String _shortToken() =>
    shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');

String _slugifyIdentifier(String raw, {required String fallback}) {
  final normalized = BusinessAttribute.normalizeDslIdentifier(
    raw,
    fallback: fallback,
  ).toLowerCase();
  return normalized.isEmpty ? fallback : normalized;
}

String _uniqueId(String base, Set<String> existingIds) {
  if (!existingIds.contains(base)) return base;
  final withToken = '${base}_${_shortToken()}';
  if (!existingIds.contains(withToken)) return withToken;
  var suffix = 2;
  while (existingIds.contains('${base}_$suffix')) {
    suffix++;
  }
  return '${base}_$suffix';
}

BusinessRuleSpec? _resolveRule(SpecForgeProject project, String ref) {
  final needle = ref.trim().toLowerCase();
  if (needle.isEmpty) return null;
  for (final rule in project.businessRules) {
    if (rule.id.toLowerCase() == needle ||
        (rule.code.trim().isNotEmpty &&
            rule.code.trim().toLowerCase() == needle)) {
      return rule;
    }
  }
  return null;
}

bool _containsRuleRef(List<String> refs, BusinessRuleSpec rule) =>
    _containsAlias(refs, <String>[
      rule.id,
      if (rule.code.trim().isNotEmpty) rule.code.trim(),
    ]);

List<String> _toggleRuleRef(
  List<String> refs,
  BusinessRuleSpec rule, {
  required bool selected,
}) {
  final canonical = rule.code.trim().isNotEmpty ? rule.code.trim() : rule.id;
  return _toggleAlias(refs, canonical, <String>[
    rule.id,
    rule.code,
  ], selected: selected);
}

bool _containsAlias(List<String> refs, Iterable<String> aliases) {
  final lowered = <String>{
    for (final a in aliases)
      if (a.trim().isNotEmpty) a.trim().toLowerCase(),
  };
  return refs.any((r) => lowered.contains(r.trim().toLowerCase()));
}

List<String> _toggleAlias(
  List<String> refs,
  String canonical,
  Iterable<String> aliases, {
  required bool selected,
}) {
  final lowered = <String>{
    for (final a in aliases)
      if (a.trim().isNotEmpty) a.trim().toLowerCase(),
  };
  final filtered = refs
      .where((r) => !lowered.contains(r.trim().toLowerCase()))
      .toList();
  if (selected) {
    filtered.add(canonical);
  }
  return filtered;
}

String? _resolvePersonaLabel(SpecForgeProject project, String ref) {
  final needle = ref.trim().toLowerCase();
  for (final SpecPersona p in project.vision.personas) {
    if (p.id.toLowerCase() == needle || p.name.toLowerCase() == needle) {
      return p.name;
    }
  }
  return null;
}

String? _resolveUseCaseLabel(SpecForgeProject project, String ref) {
  final needle = ref.trim().toLowerCase();
  for (final UseCaseSpec uc in project.cahierDesCharges.useCases) {
    if (uc.id.toLowerCase() == needle || uc.title.toLowerCase() == needle) {
      return uc.title;
    }
  }
  return null;
}

String? _resolveRequirementCode(SpecForgeProject project, String ref) {
  final needle = ref.trim().toLowerCase();
  for (final FunctionalRequirement r
      in project.cahierDesCharges.functionalRequirements) {
    if (r.id.toLowerCase() == needle ||
        (r.code.trim().isNotEmpty && r.code.trim().toLowerCase() == needle)) {
      return r.code.trim().isNotEmpty ? r.code.trim() : r.id;
    }
  }
  return null;
}
