/// Atelier structuré de l'étape UX 2 : Arborescence des routes et matrice
/// d'accès ([UxNavigationEditorView]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/business_rule_spec.dart';
import '../../models/spec_cahier_des_charges.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_vision.dart';
import '../../models/ux/ux_navigation_spec.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_prism_scope.dart';
import '../../models/reverse_spec_moderation.dart';
import '../../services/project_wizard_moderation_tracker.dart';
import '../../services/ux_project_aggregator.dart';
import '../project_wizard_moderation_widgets.dart';
import '../reverse_spec_moderation_badge.dart';
import '../spec_chat_focus.dart';
import '../spec_focus_highlight.dart';
import 'ux_feature_scope_widgets.dart';

/// Vue d'édition de [UxNavigationSpec] dédiée au catalogue hiérarchique des
/// routes ([UxRouteNode]) et à leur matrice d'accès.
class UxNavigationEditorView extends StatefulWidget {
  /// Crée l'atelier d'architecture et navigation connecté au [controller].
  const UxNavigationEditorView({required this.controller, super.key});

  /// Contrôleur principal orchestrant l'état du projet et l'historique Undo/Redo.
  final SpecForgeController controller;

  @override
  State<UxNavigationEditorView> createState() => _UxNavigationEditorViewState();
}

class _UxNavigationEditorViewState extends State<UxNavigationEditorView> {
  bool _onlyPendingModeration = false;

  SpecForgeController get controller => widget.controller;

  String _generateShortId(String prefix) {
    final raw = shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
    final token = raw.isEmpty
        ? DateTime.now().microsecondsSinceEpoch.toString()
        : raw;
    return '${prefix}_$token';
  }

  static String _slugify(String input) {
    final lower = input
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäå]'), 'a')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[òóôõö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return lower.isEmpty ? 'page' : lower;
  }

  List<UxRouteNode> _visibleRoutes(
    SpecForgeProject rawProject,
    SpecForgeProject consolidatedProject,
  ) {
    final all = consolidatedProject.uxSpec.navigation.routes;
    if (controller.uxScopeMode == UxWorkspaceScopeMode.wholeProject ||
        rawProject.totalFeatureCount <= 1) {
      return all;
    }
    final ownership = controller.consolidatedUxOwnershipMap;
    return <UxRouteNode>[
      for (final r in all)
        if (ownership.ownerOfRoute(r.id)?.featureId ==
            rawProject.activeFeatureId)
          r,
    ];
  }

  Future<void> _updateNavigation(
    SpecForgeProject project,
    UxNavigationSpec nextNav,
  ) => controller.updateConsolidatedUxSpec(
    project.uxSpec.copyWith(navigation: nextNav),
  );

  Future<void> _seedRoutesFromModules(SpecForgeProject project) async {
    final nav = project.uxSpec.navigation;
    final raw = controller.project ?? project;
    final nextRoutes = List<UxRouteNode>.from(nav.routes);
    final usedIds = <String>{for (final r in nextRoutes) r.id};
    final usedNonModalPaths = <String>{
      for (final r in nextRoutes)
        if (!r.pageType.isModal) r.path,
    };

    String uniqueRouteId(String base) {
      if (usedIds.add(base)) return base;
      var suffix = 2;
      while (!usedIds.add('${base}_$suffix')) {
        suffix++;
      }
      return '${base}_$suffix';
    }

    String uniqueNonModalPath(String base) {
      final normalized = UxRouteNode.normalizePath(base);
      if (usedNonModalPaths.add(normalized)) return normalized;
      final stem = normalized == '/' ? '/accueil' : normalized;
      var suffix = 2;
      while (!usedNonModalPaths.add('$stem-$suffix')) {
        suffix++;
      }
      return '$stem-$suffix';
    }

    String? firstCreatedId;
    var homeRouteId = nav.homeRouteId;

    final existingHome = nextRoutes
        .where((r) => !r.pageType.isModal && r.path == '/')
        .firstOrNull;
    if (existingHome == null) {
      final homeNode = UxRouteNode(
        id: uniqueRouteId('route_accueil'),
        path: uniqueNonModalPath('/'),
        title: 'Accueil',
        iconName: 'home_outlined',
        pageType: EditorPageType.standard,
        showInPrimaryNav: true,
      );
      nextRoutes.insert(0, homeNode);
      firstCreatedId ??= homeNode.id;
      if (homeRouteId.trim().isEmpty ||
          !nextRoutes.any((r) => r.id == homeRouteId)) {
        homeRouteId = homeNode.id;
      }
    } else if (homeRouteId.trim().isEmpty ||
        !nextRoutes.any((r) => r.id == homeRouteId)) {
      homeRouteId = existingHome.id;
    }

    final modulesToSeed =
        (controller.uxScopeMode == UxWorkspaceScopeMode.activeFeature &&
            raw.totalFeatureCount > 1)
        ? raw.activeFeature.cahierDesCharges.modules
        : project.cahierDesCharges.modules;

    for (final module in modulesToSeed) {
      final alreadyMapped = nextRoutes.any((r) => r.moduleId == module.id);
      if (alreadyMapped) continue;
      final slug = _slugify(module.name);
      final node = UxRouteNode(
        id: uniqueRouteId('route_$slug'),
        path: uniqueNonModalPath('/$slug'),
        title: module.name,
        iconName: 'widgets_outlined',
        pageType: EditorPageType.standard,
        moduleId: module.id,
        showInPrimaryNav: true,
      );
      nextRoutes.add(node);
      firstCreatedId ??= node.id;
    }

    await _updateNavigation(
      project,
      nav.copyWith(routes: nextRoutes, homeRouteId: homeRouteId),
    );
    if (firstCreatedId != null) {
      controller.focusUxItem(routeId: firstCreatedId);
    }
  }

  Future<void> _openRouteDialog(
    BuildContext context,
    SpecForgeProject project, {
    UxRouteNode? existing,
  }) async {
    final result = await showDialog<UxRouteNode>(
      context: context,
      builder: (_) => _RouteFormDialog(
        project: project,
        existing: existing,
        generatedId: existing?.id ?? _generateShortId('route'),
      ),
    );
    if (result == null) return;
    final freshProject = controller.consolidatedUxProject ?? project;
    final nav = freshProject.uxSpec.navigation;
    final nextRoutes = List<UxRouteNode>.from(nav.routes);
    final idx = nextRoutes.indexWhere((r) => r.id == result.id);
    if (idx >= 0) {
      nextRoutes[idx] = result;
    } else {
      nextRoutes.add(result);
    }
    final nextHomeId =
        nav.homeRouteId.trim().isEmpty &&
            !result.pageType.isModal &&
            (result.path == '/' || nextRoutes.length == 1)
        ? result.id
        : nav.homeRouteId;
    await _updateNavigation(
      freshProject,
      nav.copyWith(routes: nextRoutes, homeRouteId: nextHomeId),
    );
    if (existing == null) {
      controller.focusUxItem(routeId: result.id);
    }
  }

  Future<void> _deleteRoute(
    SpecForgeProject project,
    UxRouteNode route,
  ) async {
    final nav = project.uxSpec.navigation;
    final nextRoutes = [
      for (final item in nav.routes)
        if (item.id != route.id)
          item.parentRouteId == route.id
              ? item.copyWith(parentRouteId: '')
              : item,
    ];
    final nextHomeId = nav.homeRouteId == route.id
        ? (nextRoutes.where((r) => !r.pageType.isModal).firstOrNull?.id ?? '')
        : nav.homeRouteId;
    await _updateNavigation(
      project,
      nav.copyWith(routes: nextRoutes, homeRouteId: nextHomeId),
    );
    if (controller.focusedRouteId == route.id) {
      controller.focusUxItem(routeId: nextRoutes.firstOrNull?.id);
    }
  }

  List<({UxRouteNode route, int depth})> _buildOrderedRouteTree(
    List<UxRouteNode> routes,
  ) {
    final byId = <String, UxRouteNode>{for (final r in routes) r.id: r};
    final childrenByParent = <String, List<UxRouteNode>>{};
    final roots = <UxRouteNode>[];

    for (final route in routes) {
      final parentId = route.parentRouteId.trim();
      if (parentId.isEmpty || parentId == route.id || !byId.containsKey(parentId)) {
        roots.add(route);
      } else {
        (childrenByParent[parentId] ??= <UxRouteNode>[]).add(route);
      }
    }

    final result = <({UxRouteNode route, int depth})>[];
    final visited = <String>{};

    void visit(UxRouteNode node, int depth) {
      if (!visited.add(node.id)) return;
      result.add((route: node, depth: depth));
      final children = childrenByParent[node.id];
      if (children != null) {
        for (final child in children) {
          visit(child, depth + 1);
        }
      }
    }

    for (final root in roots) {
      visit(root, 0);
    }
    for (final route in routes) {
      if (!visited.contains(route.id)) {
        visit(route, 0);
      }
    }
    return result;
  }

  SpecModule? _findModule(SpecForgeProject project, String moduleId) {
    if (moduleId.trim().isEmpty) return null;
    for (final module in project.cahierDesCharges.modules) {
      if (module.id == moduleId) return module;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      key: const ValueKey('ux-navigation-editor-view'),
      listenable: controller,
      builder: (context, _) {
        final rawProject = controller.project;
        final project = controller.consolidatedUxProject;
        if (rawProject == null || project == null) {
          return const SizedBox.shrink();
        }

        final nav = project.uxSpec.navigation;
        final allVisibleRoutes = _visibleRoutes(rawProject, project);
        final moderation = projectPrunedModeration(rawProject);
        final effectiveOnlyPending =
            _onlyPendingModeration &&
            moderation.pendingCountForKinds(
                  ProjectWizardModerationTracker.uxNavigationKinds,
                ) >
                0;
        final visibleRoutes = effectiveOnlyPending
            ? allVisibleRoutes
                  .where(
                    (r) => moderation.hasPendingFor(
                      ReverseSpecArtifactKind.uxRoute,
                      r.id,
                    ),
                  )
                  .toList()
            : allVisibleRoutes;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.account_tree_outlined,
                    size: 22,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Architecture & Navigation',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ProjectModerationBanner(
                bannerKey: const ValueKey('ux-navigation-moderation-banner'),
                controller: controller,
                kinds: ProjectWizardModerationTracker.uxNavigationKinds,
                onlyPendingFilter: effectiveOnlyPending,
                onToggleOnlyPending: (v) =>
                    setState(() => _onlyPendingModeration = v),
                padding: const EdgeInsets.only(bottom: 10),
              ),
              const SizedBox(height: 4),
              _buildRoutesSection(
                context,
                project: project,
                nav: nav,
                visibleRoutes: visibleRoutes,
                moderation: moderation,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRoutesSection(
    BuildContext context, {
    required SpecForgeProject project,
    required UxNavigationSpec nav,
    required List<UxRouteNode> visibleRoutes,
    required ReverseSpecModerationRegistry moderation,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final orderedTree = _buildOrderedRouteTree(visibleRoutes);
    final focusedRouteId = controller.focusedRouteId;
    final selectedRouteId = visibleRoutes.any((r) => r.id == focusedRouteId)
        ? focusedRouteId
        : orderedTree.firstOrNull?.route.id;

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                    Icon(Icons.alt_route_rounded, size: 20, color: colors.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        visibleRoutes.length == nav.routes.length
                            ? 'Arborescence des routes & Matrice d’accès (${visibleRoutes.length})'
                            : 'Arborescence des routes & Matrice d’accès (${visibleRoutes.length}/${nav.routes.length})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    OutlinedButton.icon(
                      key: const ValueKey('ux-seed-routes-from-modules-btn'),
                      onPressed: SpecForgePrismScope.of(context).canEdit
                          ? () => _seedRoutesFromModules(project)
                          : null,
                      icon: const Icon(Icons.auto_fix_high_outlined, size: 17),
                      label: const Text('Générer depuis les modules'),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('ux-add-route-btn'),
                      onPressed: SpecForgePrismScope.of(context).canEdit
                          ? () => _openRouteDialog(context, project)
                          : null,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('+ Nouvelle route'),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (orderedTree.isEmpty)
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.signpost_outlined,
                      size: 30,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Aucune route applicative définie',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Initialisez l’arborescence en un clic avec « Générer depuis les modules » ou ajoutez vos écrans et modales manuellement.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (controller.uxScopeMode ==
                            UxWorkspaceScopeMode.activeFeature &&
                        controller.project != null)
                      UxSiblingItemsHintBanner(
                        activeFeatureLabel:
                            controller.project!.activeFeature.displayLabel,
                        siblingItemCount:
                            UxProjectAggregator.countSiblingUxItems(
                              controller.project!,
                            ).routeCount,
                        itemNounPlural: 'route(s)',
                        onShowWholeProject: () => controller.setUxScopeMode(
                          UxWorkspaceScopeMode.wholeProject,
                        ),
                      ),
                  ],
                ),
              )
            else
              Column(
                children: [
                  for (final entry in orderedTree)
                    SpecFocusHighlight(
                      key: ValueKey(
                        'spec-focus-highlight-route-${entry.route.id}',
                      ),
                      active:
                          controller.focusHighlightTargetKey ==
                          'route:${entry.route.id}',
                      revision: controller.focusHighlightRevision,
                      borderRadius: 10,
                      child: _RouteTreeTile(
                        key: ValueKey('ux-route-tile-${entry.route.id}'),
                        route: entry.route,
                        depth: entry.depth,
                        isSelected: selectedRouteId == entry.route.id,
                        isHome: nav.homeRouteId == entry.route.id,
                        moderationEntry: moderation.entryFor(
                          ReverseSpecArtifactKind.uxRoute,
                          entry.route.id,
                        ),
                        moderationBadge: ProjectModerationBadge(
                          controller: controller,
                          kind: ReverseSpecArtifactKind.uxRoute,
                          artifactId: entry.route.id,
                          registry: moderation,
                        ),
                        shellName: entry.route.shellId.isEmpty
                            ? null
                            : (nav.findShell(entry.route.shellId)?.name ??
                                  entry.route.shellId),
                        moduleName: _findModule(
                          project,
                          entry.route.moduleId,
                        )?.name,
                        personas: project.vision.personas,
                        owner:
                            controller.uxScopeMode ==
                                    UxWorkspaceScopeMode.wholeProject &&
                                (controller.project?.totalFeatureCount ?? 0) > 1
                            ? controller.consolidatedUxOwnershipMap
                                  .ownerOfRoute(entry.route.id)
                            : null,
                        activeFeatureId:
                            controller.project?.activeFeatureId ?? '',
                        onTapOwnerFeature: (featureId) => unawaited(
                          controller.selectActiveFeature(featureId),
                        ),
                        onSelect: () =>
                            controller.focusUxItem(routeId: entry.route.id),
                        onSetHome: entry.route.pageType.isModal
                            ? null
                            : () => _updateNavigation(
                                project,
                                nav.copyWith(homeRouteId: entry.route.id),
                              ),
                        onEdit: () => _openRouteDialog(
                          context,
                          project,
                          existing: entry.route,
                        ),
                        onDelete: () => _deleteRoute(project, entry.route),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _RouteTreeTile extends StatelessWidget {
  const _RouteTreeTile({
    super.key,
    required this.route,
    required this.depth,
    required this.isSelected,
    required this.isHome,
    this.moderationEntry,
    this.moderationBadge,
    this.shellName,
    required this.moduleName,
    required this.personas,
    this.owner,
    this.activeFeatureId = '',
    this.onTapOwnerFeature,
    required this.onSelect,
    required this.onSetHome,
    required this.onEdit,
    required this.onDelete,
  });

  final UxRouteNode route;
  final int depth;
  final bool isSelected;
  final bool isHome;
  final ReverseSpecModerationEntry? moderationEntry;
  final Widget? moderationBadge;
  final String? shellName;
  final String? moduleName;
  final List<SpecPersona> personas;
  final UxFeatureOwnerInfo? owner;
  final String activeFeatureId;
  final ValueChanged<String>? onTapOwnerFeature;
  final VoidCallback onSelect;
  final VoidCallback? onSetHome;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  IconData _resolveIcon(String iconName, EditorPageType fallbackType) =>
      switch (iconName.trim()) {
        'home_outlined' || 'home' => Icons.home_outlined,
        'dashboard_outlined' || 'dashboard' => Icons.dashboard_outlined,
        'widgets_outlined' || 'widgets' => Icons.widgets_outlined,
        'list_alt_outlined' || 'list' => Icons.list_alt_outlined,
        'people_outline' || 'people' => Icons.people_outline,
        'shopping_bag_outlined' || 'cart' => Icons.shopping_bag_outlined,
        'receipt_long_outlined' || 'receipt' => Icons.receipt_long_outlined,
        'analytics_outlined' || 'analytics' => Icons.analytics_outlined,
        'settings_outlined' || 'settings' => Icons.settings_outlined,
        'folder_outlined' || 'folder' => Icons.folder_outlined,
        'description_outlined' => Icons.description_outlined,
        'web_asset_outlined' => Icons.web_asset_outlined,
        _ => fallbackType.icon,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final indent = (depth * 24.0).clamp(0.0, 96.0);
    final allowedCount = route.allowedPersonaIds.length;
    final allowedNames = [
      for (final pid in route.allowedPersonaIds)
        personas.where((p) => p.id == pid).firstOrNull?.name ?? pid,
    ];

    final modStyle = moderationCardDecoration(moderationEntry, colors);

    return Padding(
      padding: EdgeInsets.only(left: indent, bottom: 8),
      child: Material(
        color:
            modStyle.cardBg ??
            (isSelected
                ? colors.primaryContainer.withValues(alpha: 0.42)
                : colors.surfaceContainerLow),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color:
                modStyle.cardBorder ??
                (isSelected ? colors.primary : colors.outlineVariant),
            width: modStyle.cardBorder != null
                ? modStyle.borderWidth
                : (isSelected ? 1.5 : 1),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onSelect,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                if (depth > 0) ...[
                  Icon(
                    Icons.subdirectory_arrow_right_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                ],
                Icon(
                  _resolveIcon(route.iconName, route.pageType),
                  size: 19,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SpecChatFocusToggle(itemId: route.id),
                      ?moderationBadge,
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.secondaryContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          route.path,
                          style: TextStyle(
                            fontFamily: 'JetBrains Mono',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: colors.onSecondaryContainer,
                          ),
                        ),
                      ),
                      Text(
                        route.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (owner != null)
                        UxFeatureOwnerBadge(
                          key: ValueKey('ux-route-feat-badge-${route.id}'),
                          owner: owner!,
                          activeFeatureId: activeFeatureId,
                          onTapFeature: onTapOwnerFeature == null
                              ? null
                              : () => onTapOwnerFeature!(owner!.featureId),
                        ),
                      if (isHome)
                        Tooltip(
                          message: 'Route d’accueil',
                          child: Icon(
                            Icons.star_rounded,
                            size: 18,
                            color: Colors.amber.shade700,
                          ),
                        ),
                      _RouteChip(
                        icon: route.pageType.icon,
                        label: route.pageType.label,
                        bg: colors.surface,
                        fg: colors.onSurface,
                      ),
                      _RouteChip(
                        icon: route.showInPrimaryNav
                            ? Icons.menu_open_rounded
                            : Icons.visibility_off_outlined,
                        label: route.showInPrimaryNav
                            ? 'Nav primaire'
                            : 'Hors nav',
                        bg: route.showInPrimaryNav
                            ? colors.primaryContainer
                            : colors.surfaceContainerHighest,
                        fg: route.showInPrimaryNav
                            ? colors.onPrimaryContainer
                            : colors.onSurfaceVariant,
                      ),
                      if (shellName != null && shellName!.isNotEmpty)
                        _RouteChip(
                          icon: Icons.web_outlined,
                          label: shellName!,
                          bg: colors.secondaryContainer,
                          fg: colors.onSecondaryContainer,
                        ),
                      if (moduleName != null || route.moduleId.isNotEmpty)
                        _RouteChip(
                          icon: Icons.widgets_outlined,
                          label: moduleName ?? route.moduleId,
                          bg: colors.tertiaryContainer,
                          fg: colors.onTertiaryContainer,
                        ),
                      Tooltip(
                        message: allowedCount == 0
                            ? 'Accessible à tous les personas'
                            : 'Personas autorisés : ${allowedNames.join(', ')}',
                        child: _RouteChip(
                          icon: allowedCount == 0
                              ? Icons.public_rounded
                              : Icons.lock_person_outlined,
                          label: allowedCount == 0
                              ? 'Tous personas'
                              : '$allowedCount persona${allowedCount > 1 ? 's' : ''}',
                          bg: colors.surface,
                          fg: colors.onSurfaceVariant,
                        ),
                      ),
                      if (route.permissionRuleIds.isNotEmpty)
                        _RouteChip(
                          icon: Icons.gavel_rounded,
                          label: '${route.permissionRuleIds.length} RG',
                          bg: colors.surfaceContainerHighest,
                          fg: colors.onSurfaceVariant,
                        ),
                    ],
                  ),
                ),
                if (!isHome && onSetHome != null)
                  IconButton(
                    tooltip: 'Définir comme route d’accueil',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.star_border_rounded, size: 18),
                    onPressed: onSetHome,
                  ),
                IconButton(
                  key: ValueKey('ux-edit-route-btn-${route.id}'),
                  tooltip: 'Modifier la route',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  onPressed: SpecForgePrismScope.of(context).canEdit
                      ? onEdit
                      : null,
                ),
                IconButton(
                  key: ValueKey('ux-delete-route-btn-${route.id}'),
                  tooltip: 'Supprimer la route',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    size: 18,
                    color: colors.error,
                  ),
                  onPressed: SpecForgePrismScope.of(context).canEdit
                      ? onDelete
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RouteChip extends StatelessWidget {
  const _RouteChip({
    required this.icon,
    required this.label,
    required this.bg,
    required this.fg,
  });

  final IconData icon;
  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RouteFormDialog extends StatefulWidget {
  const _RouteFormDialog({
    required this.project,
    required this.existing,
    required this.generatedId,
  });

  final SpecForgeProject project;
  final UxRouteNode? existing;
  final String generatedId;

  @override
  State<_RouteFormDialog> createState() => _RouteFormDialogState();
}

class _RouteFormDialogState extends State<_RouteFormDialog> {
  static const List<String> _iconSuggestions = <String>[
    'home_outlined',
    'dashboard_outlined',
    'widgets_outlined',
    'list_alt_outlined',
    'people_outline',
    'shopping_bag_outlined',
    'receipt_long_outlined',
    'analytics_outlined',
    'settings_outlined',
    'web_asset_outlined',
  ];

  late final TextEditingController _pathCtrl;
  late final TextEditingController _titleCtrl;
  late final TextEditingController _iconCtrl;
  late EditorPageType _pageType;
  late String _moduleId;
  late String _parentRouteId;
  late String _shellId;
  late bool _showInPrimaryNav;
  late Set<String> _allowedPersonaIds;
  late Set<String> _permissionRuleIds;
  bool _pathManuallyEdited = false;
  String? _titleError;
  String? _pathError;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _pathCtrl = TextEditingController(text: existing?.path ?? '/');
    _titleCtrl = TextEditingController(text: existing?.title ?? '');
    _iconCtrl = TextEditingController(
      text: existing?.iconName ?? 'web_asset_outlined',
    );
    _pageType = existing?.pageType ?? EditorPageType.standard;
    _moduleId = widget.project.cahierDesCharges.modules.any(
          (m) => m.id == existing?.moduleId,
        )
        ? (existing?.moduleId ?? '')
        : '';
    final candidateParents = _availableParentRoutes();
    _parentRouteId = candidateParents.any((r) => r.id == existing?.parentRouteId)
        ? (existing?.parentRouteId ?? '')
        : '';
    final availableShells = widget.project.uxSpec.navigation.shells;
    _shellId =
        !_pageType.isModal &&
            existing != null &&
            existing.shellId.isNotEmpty &&
            availableShells.any((s) => s.id == existing.shellId)
        ? existing.shellId
        : '';
    _showInPrimaryNav = existing?.showInPrimaryNav ?? !_pageType.isModal;
    _allowedPersonaIds = Set<String>.from(
      existing?.allowedPersonaIds ?? const <String>[],
    );
    _permissionRuleIds = Set<String>.from(
      existing?.permissionRuleIds ?? const <String>[],
    );
    _pathManuallyEdited = existing != null;
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    _titleCtrl.dispose();
    _iconCtrl.dispose();
    super.dispose();
  }

  List<UxRouteNode> _availableParentRoutes() {
    final allRoutes = widget.project.uxSpec.navigation.routes;
    final selfId = widget.existing?.id;
    if (selfId == null) return allRoutes;

    final descendants = <String>{selfId};
    var changed = true;
    while (changed) {
      changed = false;
      for (final route in allRoutes) {
        if (!descendants.contains(route.id) &&
            descendants.contains(route.parentRouteId)) {
          descendants.add(route.id);
          changed = true;
        }
      }
    }
    return allRoutes.where((r) => !descendants.contains(r.id)).toList();
  }

  void _submit() {
    final trimmedTitle = _titleCtrl.text.trim();
    final normalizedPath = UxRouteNode.normalizePath(_pathCtrl.text);

    String? nextTitleError;
    String? nextPathError;
    if (trimmedTitle.isEmpty) {
      nextTitleError = 'L’intitulé de la route est requis.';
    }
    if (normalizedPath.isEmpty || !normalizedPath.startsWith('/')) {
      nextPathError = 'Le chemin doit commencer par « / ».';
    } else if (!_pageType.isModal) {
      final duplicate = widget.project.uxSpec.navigation.routes.any(
        (r) =>
            r.id != widget.generatedId &&
            !r.pageType.isModal &&
            r.path.toLowerCase() == normalizedPath.toLowerCase(),
      );
      if (duplicate) {
        nextPathError =
            'Une autre route non modale utilise déjà « $normalizedPath ».';
      }
    }

    if (nextTitleError != null || nextPathError != null) {
      setState(() {
        _titleError = nextTitleError;
        _pathError = nextPathError;
      });
      return;
    }

    final trimmedIcon = _iconCtrl.text.trim();
    final node = UxRouteNode(
      id: widget.generatedId,
      path: normalizedPath,
      title: trimmedTitle,
      iconName: trimmedIcon.isEmpty ? 'web_asset_outlined' : trimmedIcon,
      pageType: _pageType,
      moduleId: _moduleId,
      parentRouteId: _parentRouteId,
      shellId: _pageType.isModal ? '' : _shellId,
      showInPrimaryNav: _showInPrimaryNav,
      allowedPersonaIds: _allowedPersonaIds.toList(),
      permissionRuleIds: _permissionRuleIds.toList(),
    );
    Navigator.pop(context, node);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modules = widget.project.cahierDesCharges.modules;
    final personas = widget.project.vision.personas;
    final parentChoices = _availableParentRoutes();
    final sortedRules = List<BusinessRuleSpec>.from(
      widget.project.businessRules,
    )..sort((a, b) {
      final aPerm = a.category == BusinessRuleCategory.permission ? 0 : 1;
      final bPerm = b.category == BusinessRuleCategory.permission ? 0 : 1;
      if (aPerm != bPerm) return aPerm.compareTo(bPerm);
      return a.code.compareTo(b.code);
    });

    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouvelle route applicative'
            : 'Modifier ${widget.existing!.path}',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: _titleCtrl,
                      autofocus: widget.existing == null,
                      decoration: InputDecoration(
                        labelText: 'Intitulé *',
                        errorText: _titleError,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (val) {
                        if (_titleError != null) {
                          setState(() => _titleError = null);
                        }
                        if (!_pathManuallyEdited && val.trim().isNotEmpty) {
                          _pathCtrl.text =
                              '/${_UxNavigationEditorViewState._slugify(val)}';
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _pathCtrl,
                      decoration: InputDecoration(
                        labelText: 'Chemin *',
                        hintText: '/commandes',
                        errorText: _pathError,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) {
                        _pathManuallyEdited = true;
                        if (_pathError != null) {
                          setState(() => _pathError = null);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<EditorPageType>(
                      key: ValueKey('route_page_type_${_pageType.name}'),
                      initialValue: _pageType,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Type de page',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final t in EditorPageType.values)
                          DropdownMenuItem(
                            value: t,
                            child: Row(
                              children: [
                                Icon(t.icon, size: 17),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    t.label,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() {
                          final wasModal = _pageType.isModal;
                          _pageType = val;
                          if (val.isModal && !wasModal) {
                            _showInPrimaryNav = false;
                            _shellId = '';
                          } else if (!val.isModal && wasModal) {
                            _showInPrimaryNav = true;
                          }
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _iconCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nom d’icône Material',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final iconName in _iconSuggestions)
                    ActionChip(
                      label: Text(iconName),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => setState(() => _iconCtrl.text = iconName),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('route_mod_$_moduleId'),
                      initialValue: _moduleId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Module fonctionnel',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text(
                            'Aucun module',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final mod in modules)
                          DropdownMenuItem(
                            value: mod.id,
                            child: Text(
                              mod.name,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) =>
                          setState(() => _moduleId = val ?? ''),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      key: ValueKey('route_parent_$_parentRouteId'),
                      initialValue: _parentRouteId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Route parente',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text(
                            'Aucune (racine)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        for (final parent in parentChoices)
                          DropdownMenuItem(
                            value: parent.id,
                            child: Text(
                              '${parent.path} — ${parent.title}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (val) =>
                          setState(() => _parentRouteId = val ?? ''),
                    ),
                  ),
                ],
              ),
              if (widget.project.uxSpec.navigation.shells.isNotEmpty &&
                  !_pageType.isModal) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('ux-route-shell-dropdown-$_shellId'),
                  initialValue: _shellId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Cadre applicatif (Shell SuperDesigner)',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text(
                        'Aucun cadre (page autonome)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final shell in widget.project.uxSpec.navigation.shells)
                      DropdownMenuItem(
                        value: shell.id,
                        child: Text(
                          '${shell.name} (${shell.pattern.label})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (val) => setState(() => _shellId = val ?? ''),
                ),
              ],
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                dense: true,
                title: const Text('Afficher dans la navigation primaire'),
                subtitle: const Text(
                  'Inclut cette entrée dans le rail ou la barre principale du shell.',
                ),
                value: _showInPrimaryNav,
                onChanged: (val) => setState(() => _showInPrimaryNav = val),
              ),
              if (personas.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  'Personas autorisés (vide = accès ouvert à tous)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final persona in personas)
                      FilterChip(
                        label: Text(persona.name),
                        selected: _allowedPersonaIds.contains(persona.id),
                        visualDensity: VisualDensity.compact,
                        onSelected: (selected) => setState(() {
                          if (selected) {
                            _allowedPersonaIds.add(persona.id);
                          } else {
                            _allowedPersonaIds.remove(persona.id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
              if (sortedRules.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Règles d’habilitation & de permission liées',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final rule in sortedRules)
                      FilterChip(
                        avatar: rule.category == BusinessRuleCategory.permission
                            ? const Icon(Icons.verified_user_outlined, size: 15)
                            : null,
                        label: Text('${rule.code} · ${rule.title}'),
                        selected:
                            _permissionRuleIds.contains(rule.id) ||
                            _permissionRuleIds.contains(rule.code),
                        visualDensity: VisualDensity.compact,
                        onSelected: (selected) => setState(() {
                          _permissionRuleIds.remove(rule.code);
                          if (selected) {
                            _permissionRuleIds.add(rule.id);
                          } else {
                            _permissionRuleIds.remove(rule.id);
                          }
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
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}
