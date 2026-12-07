/// Atelier structuré de l'étape UX 3 : Cadres applicatifs partagés (Shells
/// compatibles SuperDesigner) et identité visuelle Material 3 ([UxShellEditorView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/spec_forge_project.dart';
import '../../models/ux/ux_navigation_spec.dart';
import '../../models/ux/ux_shell_spec.dart';
import '../../services/spec_forge_controller.dart';
import 'ux_super_designer_preview_dialog.dart';

/// Vue d'édition des cadres applicatifs partagés ([UxShellSpec]) et de la
/// graine visuelle ([UxVisualThemeSeed]), compatible avec `EditorShellConfig`
/// et `ScaffoldPageConfig` de `SuperDesigner`.
class UxShellEditorView extends StatefulWidget {
  /// Crée l'atelier Cadre applicatif & Thème connecté au [controller].
  const UxShellEditorView({required this.controller, super.key});

  /// Contrôleur principal orchestrant l'état du projet et l'historique Undo/Redo.
  final SpecForgeController controller;

  @override
  State<UxShellEditorView> createState() => _UxShellEditorViewState();
}

class _UxShellEditorViewState extends State<UxShellEditorView> {
  String? _selectedShellId;

  static const List<({String hex, String label})> _accentPresets = [
    (hex: '#2563EB', label: 'Bleu'),
    (hex: '#3F51B5', label: 'Indigo'),
    (hex: '#0D9488', label: 'Sarcelle'),
    (hex: '#16A34A', label: 'Émeraude'),
    (hex: '#D97706', label: 'Ambre'),
    (hex: '#DC2626', label: 'Carmin'),
    (hex: '#7C3AED', label: 'Violet'),
    (hex: '#334155', label: 'Ardoise'),
  ];

  static const List<String> _fontPresets = [
    'Inter',
    'Plus Jakarta Sans',
    'Geist',
    'Rubik',
    'Nunito',
    'Roboto',
  ];

  String _generateShellId(String name, List<UxShellSpec> existing) {
    final slug = name
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäå]'), 'a')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[òóôõö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final base = slug.isEmpty
        ? 'shell_${shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9_]'), '')}'
        : (slug.startsWith('shell_') ? slug : 'shell_$slug');
    final used = <String>{for (final s in existing) s.id.toLowerCase()};
    if (!used.contains(base.toLowerCase())) return base;
    var suffix = 2;
    while (used.contains('${base}_$suffix'.toLowerCase())) {
      suffix++;
    }
    return '${base}_$suffix';
  }

  Future<void> _updateNavigation(
    SpecForgeProject project,
    UxNavigationSpec nextNav,
  ) => widget.controller.updateConsolidatedUxSpec(
    project.uxSpec.copyWith(navigation: nextNav),
  );

  UxNavigationSpec _syncLegacyShellFields(UxNavigationSpec nav) {
    if (nav.shells.isEmpty) return nav;
    final primary =
        nav.shells
            .where((s) => nav.rootShellId.isNotEmpty && s.id == nav.rootShellId)
            .firstOrNull ??
        nav.shells.first;
    return nav.copyWith(
      shellPattern: primary.pattern,
      hasAppBar: primary.hasAppBar,
      hasBreadcrumbs: primary.hasBreadcrumbs,
      hasGlobalSearch: primary.hasGlobalSearch,
    );
  }

  Future<void> _seedDefaultShell(SpecForgeProject project) async {
    final nav = project.uxSpec.navigation;
    final id = _generateShellId('principal', nav.shells);
    final shell = UxShellSpec.fromPattern(
      id: id,
      name: 'Cadre principal',
      description:
          'Cadre partagé principal SuperDesigner regroupant la navigation et les écrans métiers.',
      pattern: nav.shellPattern,
      hasAppBar: nav.hasAppBar,
      hasBreadcrumbs: nav.hasBreadcrumbs,
      hasGlobalSearch: nav.hasGlobalSearch,
    );
    final nextRoutes = <UxRouteNode>[
      for (final route in nav.routes)
        if (!route.pageType.isModal && route.shellId.isEmpty)
          route.copyWith(shellId: shell.id)
        else
          route,
    ];
    final nextNav = _syncLegacyShellFields(
      nav.copyWith(
        shells: <UxShellSpec>[...nav.shells, shell],
        rootShellId: nav.rootShellId.isEmpty ? shell.id : nav.rootShellId,
        routes: nextRoutes,
      ),
    );
    await _updateNavigation(project, nextNav);
    if (mounted) {
      setState(() => _selectedShellId = shell.id);
    }
  }

  Future<void> _openShellDialog(
    BuildContext context,
    SpecForgeProject project, {
    UxShellSpec? existing,
  }) async {
    final nav = project.uxSpec.navigation;
    final result = await showDialog<UxShellSpec>(
      context: context,
      builder: (_) => _ShellIdentityDialog(
        existing: existing,
        existingShells: nav.shells,
        suggestedId:
            existing?.id ??
            _generateShellId(
              nav.shells.isEmpty ? 'principal' : 'secondaire',
              nav.shells,
            ),
      ),
    );
    if (result == null) return;
    final fresh = widget.controller.consolidatedUxProject ?? project;
    final freshNav = fresh.uxSpec.navigation;
    final nextShells = List<UxShellSpec>.from(freshNav.shells);
    final idx = existing == null
        ? -1
        : nextShells.indexWhere((s) => s.id == existing.id);
    var nextRoutes = freshNav.routes;
    var nextRootId = freshNav.rootShellId;

    if (idx >= 0) {
      final oldId = existing!.id;
      nextShells[idx] = result;
      if (oldId != result.id) {
        nextRoutes = [
          for (final r in freshNav.routes)
            r.shellId == oldId ? r.copyWith(shellId: result.id) : r,
        ];
        if (nextRootId == oldId) nextRootId = result.id;
      }
    } else {
      nextShells.add(result);
      if (nextShells.length == 1 && nextRootId.isEmpty) {
        nextRootId = result.id;
        nextRoutes = [
          for (final r in freshNav.routes)
            if (!r.pageType.isModal && r.shellId.isEmpty)
              r.copyWith(shellId: result.id)
            else
              r,
        ];
      }
    }

    await _updateNavigation(
      fresh,
      _syncLegacyShellFields(
        freshNav.copyWith(
          shells: nextShells,
          rootShellId: nextRootId,
          routes: nextRoutes,
        ),
      ),
    );
    if (mounted) {
      setState(() => _selectedShellId = result.id);
    }
  }

  Future<void> _replaceShell(
    SpecForgeProject project,
    UxShellSpec updated,
  ) async {
    final nav = project.uxSpec.navigation;
    final nextShells = <UxShellSpec>[
      for (final s in nav.shells)
        if (s.id == updated.id) updated else s,
    ];
    await _updateNavigation(
      project,
      _syncLegacyShellFields(nav.copyWith(shells: nextShells)),
    );
  }

  Future<void> _deleteShell(
    BuildContext context,
    SpecForgeProject project,
    UxShellSpec target,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer ce cadre applicatif ?'),
        content: Text(
          'Voulez-vous supprimer le cadre « ${target.name} » (${target.id}) ? '
          'Les routes qui lui étaient rattachées deviendront autonomes.',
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
    if (confirmed != true) return;
    final fresh = widget.controller.consolidatedUxProject ?? project;
    final nav = fresh.uxSpec.navigation;
    final nextShells = nav.shells.where((s) => s.id != target.id).toList();
    final nextRoutes = [
      for (final r in nav.routes)
        r.shellId == target.id ? r.copyWith(shellId: '') : r,
    ];
    final nextRootId = nav.rootShellId == target.id
        ? (nextShells.firstOrNull?.id ?? '')
        : nav.rootShellId;
    await _updateNavigation(
      fresh,
      _syncLegacyShellFields(
        nav.copyWith(
          shells: nextShells,
          routes: nextRoutes,
          rootShellId: nextRootId,
        ),
      ),
    );
    if (mounted && _selectedShellId == target.id) {
      setState(() => _selectedShellId = nextShells.firstOrNull?.id);
    }
  }

  Future<void> _toggleRootShell(
    SpecForgeProject project,
    UxShellSpec shell,
  ) async {
    final nav = project.uxSpec.navigation;
    final nextRoot = nav.rootShellId == shell.id ? '' : shell.id;
    await _updateNavigation(
      project,
      _syncLegacyShellFields(nav.copyWith(rootShellId: nextRoot)),
    );
  }

  Future<void> _toggleRouteShell(
    SpecForgeProject project,
    UxRouteNode route,
    String shellId,
  ) async {
    if (route.pageType.isModal) return;
    final nav = project.uxSpec.navigation;
    final nextShellId = route.shellId == shellId ? '' : shellId;
    final nextRoutes = <UxRouteNode>[
      for (final r in nav.routes)
        r.id == route.id ? r.copyWith(shellId: nextShellId) : r,
    ];
    await _updateNavigation(project, nav.copyWith(routes: nextRoutes));
  }

  Future<void> _assignAllNonModalRoutes(
    SpecForgeProject project,
    String shellId,
  ) async {
    final nav = project.uxSpec.navigation;
    final nextRoutes = <UxRouteNode>[
      for (final r in nav.routes)
        r.pageType.isModal ? r : r.copyWith(shellId: shellId),
    ];
    await _updateNavigation(project, nav.copyWith(routes: nextRoutes));
  }

  Future<void> _openSuperDesignerPreview(
    BuildContext context,
    SpecForgeProject project,
    UxShellSpec? shell,
  ) => showUxShellSuperDesignerPreviewDialog(
    context,
    workspaceRoot: widget.controller.store.rootDirectory,
    project: widget.controller.project ?? project,
    shell: shell,
    wholeProject: true,
    modelPreferences: widget.controller.modelPreferences,
  );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      key: const ValueKey('ux-shell-editor-view'),
      listenable: widget.controller,
      builder: (context, _) {
        final rawProject = widget.controller.project;
        final project = widget.controller.consolidatedUxProject;
        if (rawProject == null || project == null) {
          return const SizedBox.shrink();
        }

        final nav = project.uxSpec.navigation;
        final shells = nav.shells;
        final selectedShell = shells.isEmpty
            ? null
            : (shells
                      .where((s) => s.id == _selectedShellId)
                      .firstOrNull ??
                  shells
                      .where((s) => s.id == nav.rootShellId)
                      .firstOrNull ??
                  shells.first);

        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        return SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 8,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.web_outlined, size: 22, color: colors.primary),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cadre applicatif & Thème',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Compatible SuperDesigner · EditorShellConfig, SuperScaffold & scaffold:outlet',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (shells.isEmpty)
                        OutlinedButton.icon(
                          key: const ValueKey('ux-seed-shell-btn'),
                          onPressed: () => _seedDefaultShell(project),
                          icon: const Icon(
                            Icons.auto_fix_high_outlined,
                            size: 17,
                          ),
                          label: const Text('Initialiser depuis la navigation'),
                        ),
                      OutlinedButton.icon(
                        key: const ValueKey('ux-shell-preview-sd-btn'),
                        onPressed: () => _openSuperDesignerPreview(
                          context,
                          project,
                          selectedShell,
                        ),
                        icon: const Icon(Icons.preview_rounded, size: 17),
                        label: const Text('Aperçu SuperDesigner'),
                      ),
                      FilledButton.icon(
                        key: const ValueKey('ux-add-shell-btn'),
                        onPressed: () => _openShellDialog(context, project),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('+ Nouveau cadre'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildShellsCatalogCard(
                context,
                project: project,
                nav: nav,
                selectedShell: selectedShell,
              ),
              if (selectedShell != null) ...[
                const SizedBox(height: 16),
                _buildShellInspectorCard(
                  context,
                  project: project,
                  nav: nav,
                  shell: selectedShell,
                ),
              ],
              const SizedBox(height: 16),
              _buildVisualThemeCard(
                context,
                project: project,
                nav: nav,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildShellsCatalogCard(
    BuildContext context, {
    required SpecForgeProject project,
    required UxNavigationSpec nav,
    required UxShellSpec? selectedShell,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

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
            Row(
              children: [
                Icon(Icons.layers_outlined, size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cadres partagés SuperDesigner (${nav.shells.length})',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (nav.shells.isEmpty)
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
                      Icons.web_asset_outlined,
                      size: 32,
                      color: colors.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Aucun cadre applicatif partagé défini',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Créez un cadre partagé (NavigationRail, barre latérale ou barre supérieure) '
                      'pour mutualiser votre navigation entre les pages dans SuperDesigner sans dupliquer les Scaffold.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final shell in nav.shells)
                    _buildShellCardItem(
                      context,
                      project: project,
                      nav: nav,
                      shell: shell,
                      isSelected: selectedShell?.id == shell.id,
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildShellCardItem(
    BuildContext context, {
    required SpecForgeProject project,
    required UxNavigationSpec nav,
    required UxShellSpec shell,
    required bool isSelected,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isRoot = nav.rootShellId == shell.id;
    final attachedCount = nav.routes
        .where((r) => !r.pageType.isModal && r.shellId == shell.id)
        .length;

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 260, maxWidth: 380),
      child: Material(
        key: ValueKey('ux-shell-card-${shell.id}'),
        color: isSelected
            ? colors.primaryContainer.withValues(alpha: 0.42)
            : colors.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isSelected ? colors.primary : colors.outlineVariant,
            width: isSelected ? 1.5 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => setState(() => _selectedShellId = shell.id),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.web_outlined, size: 18, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        shell.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Tooltip(
                      message: isRoot
                          ? 'Retirer comme cadre racine (/)'
                          : 'Définir comme cadre racine (/)',
                      child: IconButton(
                        key: ValueKey('ux-shell-root-btn-${shell.id}'),
                        iconSize: 18,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _toggleRootShell(project, shell),
                        icon: Icon(
                          isRoot
                              ? Icons.star_rounded
                              : Icons.star_border_rounded,
                          color: isRoot
                              ? Colors.amber.shade700
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Tooltip(
                      message: 'Modifier l’identité du cadre',
                      child: IconButton(
                        key: ValueKey('ux-shell-edit-btn-${shell.id}'),
                        iconSize: 18,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _openShellDialog(
                          context,
                          project,
                          existing: shell,
                        ),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                    ),
                    Tooltip(
                      message: 'Supprimer ce cadre',
                      child: IconButton(
                        key: ValueKey('ux-shell-delete-btn-${shell.id}'),
                        iconSize: 18,
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _deleteShell(context, project, shell),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          color: colors.error,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _ShellTag(
                      label: shell.id,
                      mono: true,
                      bg: colors.secondaryContainer,
                      fg: colors.onSecondaryContainer,
                    ),
                    _ShellTag(
                      label: shell.pattern.label,
                      bg: colors.surface,
                      fg: colors.onSurface,
                    ),
                    if (isRoot)
                      _ShellTag(
                        label: 'Cadre racine /',
                        bg: colors.tertiaryContainer,
                        fg: colors.onTertiaryContainer,
                      ),
                    _ShellTag(
                      label: '$attachedCount route(s)',
                      bg: colors.surfaceContainerHighest,
                      fg: colors.onSurfaceVariant,
                    ),
                  ],
                ),
                if (shell.description.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    shell.description.trim(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildShellInspectorCard(
    BuildContext context, {
    required SpecForgeProject project,
    required UxNavigationSpec nav,
    required UxShellSpec shell,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final nonModalRoutes = nav.routes.where((r) => !r.pageType.isModal).toList();
    final modalCount = nav.routes.length - nonModalRoutes.length;

    return Card(
      key: ValueKey('ux-shell-inspector-${shell.id}'),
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
                    Icon(Icons.tune_rounded, size: 20, color: colors.primary),
                    const SizedBox(width: 8),
                    Text(
                      'Configuration SuperScaffold — ${shell.name}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                _ShellTag(
                  label: 'body → scaffold:outlet',
                  mono: true,
                  bg: colors.primaryContainer,
                  fg: colors.onPrimaryContainer,
                ),
              ],
            ),
            const SizedBox(height: 14),
            _ShellWireframePreview(
              shell: shell,
              accentHex: nav.visualTheme.accentHex,
            ),
            const SizedBox(height: 16),
            Text(
              'Pattern de navigation',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final pattern in UxShellPattern.values)
                  ChoiceChip(
                    key: ValueKey('ux-shell-pattern-${pattern.name}'),
                    label: Text(pattern.label),
                    selected: shell.pattern == pattern,
                    onSelected: (_) {
                      final preset = UxShellSpec.fromPattern(
                        id: shell.id,
                        name: shell.name,
                        description: shell.description,
                        pattern: pattern,
                        hasBreadcrumbs: shell.hasBreadcrumbs,
                        hasGlobalSearch: shell.hasGlobalSearch,
                      );
                      _replaceShell(
                        project,
                        preset.copyWith(
                          hasSidebarEnd: shell.hasSidebarEnd,
                          sidebarEndWidth: shell.sidebarEndWidth,
                          hasDrawer: shell.hasDrawer,
                          hasEndDrawer: shell.hasEndDrawer,
                          hasFloatingActionButton:
                              shell.hasFloatingActionButton,
                          hasBottomSheet: shell.hasBottomSheet,
                          bodyMode: shell.bodyMode,
                          extendBody: shell.extendBody,
                          extendBodyBehindAppBar: shell.extendBodyBehindAppBar,
                        ),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Régions actives du SuperScaffold',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilterChip(
                  key: const ValueKey('ux-shell-region-appBar'),
                  label: const Text('Barre supérieure (appBar)'),
                  selected: shell.hasAppBar,
                  onSelected: (v) =>
                      _replaceShell(project, shell.copyWith(hasAppBar: v)),
                ),
                FilterChip(
                  key: const ValueKey('ux-shell-region-sidebarStart'),
                  label: const Text('Menu gauche fixe (sidebarStart)'),
                  selected: shell.hasSidebarStart,
                  onSelected: (v) => _replaceShell(
                    project,
                    shell.copyWith(
                      hasSidebarStart: v,
                      sidebarStartWidth: v
                          ? (shell.sidebarStartWidth ??
                                (shell.pattern == UxShellPattern.sidebar
                                    ? 240.0
                                    : 80.0))
                          : null,
                      clearSidebarStartWidth: !v,
                    ),
                  ),
                ),
                FilterChip(
                  key: const ValueKey('ux-shell-region-sidebarEnd'),
                  label: const Text('Panneau droit fixe (sidebarEnd)'),
                  selected: shell.hasSidebarEnd,
                  onSelected: (v) => _replaceShell(
                    project,
                    shell.copyWith(
                      hasSidebarEnd: v,
                      sidebarEndWidth: v
                          ? (shell.sidebarEndWidth ?? 280.0)
                          : null,
                      clearSidebarEndWidth: !v,
                    ),
                  ),
                ),
                FilterChip(
                  key: const ValueKey('ux-shell-region-drawer'),
                  label: const Text('Tiroir gauche (drawer)'),
                  selected: shell.hasDrawer,
                  onSelected: (v) =>
                      _replaceShell(project, shell.copyWith(hasDrawer: v)),
                ),
                FilterChip(
                  key: const ValueKey('ux-shell-region-endDrawer'),
                  label: const Text('Tiroir droit (endDrawer)'),
                  selected: shell.hasEndDrawer,
                  onSelected: (v) =>
                      _replaceShell(project, shell.copyWith(hasEndDrawer: v)),
                ),
                FilterChip(
                  key: const ValueKey('ux-shell-region-bottomNavigationBar'),
                  label: const Text('Barre basse (bottomNavigationBar)'),
                  selected: shell.hasBottomNavigationBar,
                  onSelected: (v) => _replaceShell(
                    project,
                    shell.copyWith(hasBottomNavigationBar: v),
                  ),
                ),
                FilterChip(
                  key: const ValueKey('ux-shell-region-fab'),
                  label: const Text('Bouton flottant (FAB)'),
                  selected: shell.hasFloatingActionButton,
                  onSelected: (v) => _replaceShell(
                    project,
                    shell.copyWith(hasFloatingActionButton: v),
                  ),
                ),
                FilterChip(
                  key: const ValueKey('ux-shell-region-bottomSheet'),
                  label: const Text('Panneau bas (bottomSheet)'),
                  selected: shell.hasBottomSheet,
                  onSelected: (v) =>
                      _replaceShell(project, shell.copyWith(hasBottomSheet: v)),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (shell.hasAppBar) ...[
                  _CompactToggle(
                    label: 'Fil d’Ariane',
                    value: shell.hasBreadcrumbs,
                    onChanged: (v) => _replaceShell(
                      project,
                      shell.copyWith(hasBreadcrumbs: v),
                    ),
                  ),
                  _CompactToggle(
                    label: 'Recherche globale',
                    value: shell.hasGlobalSearch,
                    onChanged: (v) => _replaceShell(
                      project,
                      shell.copyWith(hasGlobalSearch: v),
                    ),
                  ),
                ],
                if (shell.hasSidebarStart)
                  _CompactToggle(
                    label: 'Repli responsive en tiroir',
                    value: shell.responsiveSidebarToDrawer,
                    onChanged: (v) => _replaceShell(
                      project,
                      shell.copyWith(responsiveSidebarToDrawer: v),
                    ),
                  ),
                _CompactToggle(
                  label: 'Étendre le corps sous la barre basse',
                  value: shell.extendBody,
                  onChanged: (v) =>
                      _replaceShell(project, shell.copyWith(extendBody: v)),
                ),
                _CompactToggle(
                  label: 'Étendre le corps sous l’en-tête',
                  value: shell.extendBodyBehindAppBar,
                  onChanged: (v) => _replaceShell(
                    project,
                    shell.copyWith(extendBodyBehindAppBar: v),
                  ),
                ),
              ],
            ),
            if (shell.hasSidebarStart) ...[
              const SizedBox(height: 12),
              _WidthSliderRow(
                label: 'Largeur du menu gauche (sidebarStartWidth)',
                value: (shell.sidebarStartWidth ?? 80.0).clamp(56.0, 420.0),
                min: 56,
                max: 420,
                onChanged: (v) => _replaceShell(
                  project,
                  shell.copyWith(sidebarStartWidth: v.roundToDouble()),
                ),
              ),
            ],
            if (shell.hasSidebarEnd) ...[
              const SizedBox(height: 8),
              _WidthSliderRow(
                label: 'Largeur du panneau droit (sidebarEndWidth)',
                value: (shell.sidebarEndWidth ?? 280.0).clamp(160.0, 480.0),
                min: 160,
                max: 480,
                onChanged: (v) => _replaceShell(
                  project,
                  shell.copyWith(sidebarEndWidth: v.roundToDouble()),
                ),
              ),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                if (shell.hasAppBar &&
                    (shell.hasSidebarStart || shell.hasSidebarEnd))
                  SizedBox(
                    width: 300,
                    child: DropdownButtonFormField<ScaffoldHeaderSpan>(
                      key: ValueKey('header-span-${shell.id}-${shell.headerSpan.name}'),
                      initialValue: shell.headerSpan,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Portée de l’en-tête (headerSpan)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(
                          value: ScaffoldHeaderSpan.fullWidth,
                          child: Text(
                            'Pleine largeur (au-dessus des panneaux)',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        DropdownMenuItem(
                          value: ScaffoldHeaderSpan.contentOnly,
                          child: Text(
                            'Zone centrale uniquement',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          _replaceShell(project, shell.copyWith(headerSpan: v));
                        }
                      },
                    ),
                  ),
                SizedBox(
                  width: 280,
                  child: DropdownButtonFormField<ScaffoldBodyMode>(
                    key: ValueKey('body-mode-${shell.id}-${shell.bodyMode.name}'),
                    initialValue: shell.bodyMode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Mode du corps (bodyMode)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: ScaffoldBodyMode.standard,
                        child: Text(
                          'Standard (fixe plein espace)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: ScaffoldBodyMode.singleChildScrollView,
                        child: Text(
                          'Défilement vertical simple',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      DropdownMenuItem(
                        value: ScaffoldBodyMode.customScrollView,
                        child: Text(
                          'Défilement Slivers (CustomScrollView)',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        _replaceShell(project, shell.copyWith(bodyMode: v));
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: colors.outlineVariant),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 6,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Routes rattachées à ce cadre (${nonModalRoutes.where((r) => r.shellId == shell.id).length}/${nonModalRoutes.length})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (nonModalRoutes.isNotEmpty)
                  TextButton.icon(
                    key: const ValueKey('ux-shell-attach-all-routes-btn'),
                    onPressed: () =>
                        _assignAllNonModalRoutes(project, shell.id),
                    icon: const Icon(Icons.done_all_rounded, size: 16),
                    label: const Text('Rattacher toutes les pages'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (nonModalRoutes.isEmpty)
              Text(
                'Aucune route non modale définie à l’étape Navigation pour le moment.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final route in nonModalRoutes)
                    FilterChip(
                      key: ValueKey('ux-shell-route-chip-${route.id}'),
                      selected: route.shellId == shell.id,
                      label: Text('${route.path} · ${route.title}'),
                      avatar: Icon(route.pageType.icon, size: 16),
                      tooltip:
                          route.shellId.isNotEmpty && route.shellId != shell.id
                          ? 'Actuellement rattachée à ${route.shellId}'
                          : null,
                      onSelected: (_) =>
                          _toggleRouteShell(project, route, shell.id),
                    ),
                ],
              ),
            if (modalCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                '$modalCount route(s) modale(s) (Dialogue / Panneau) exclue(s) : dans SuperDesigner, les pages modales ne sont jamais rattachées à un cadre.',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVisualThemeCard(
    BuildContext context, {
    required SpecForgeProject project,
    required UxNavigationSpec nav,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final seed = nav.visualTheme;

    void updateTheme(UxVisualThemeSeed nextSeed) {
      _updateNavigation(project, nav.copyWith(visualTheme: nextSeed));
    }

    return Card(
      key: const ValueKey('ux-shell-visual-theme-card'),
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
            Row(
              children: [
                Icon(Icons.palette_outlined, size: 20, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Identité visuelle Material 3 & DESIGN.md',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'Couleur d’accentuation (${seed.accentHex})',
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final preset in _accentPresets)
                  ChoiceChip(
                    key: ValueKey('ux-theme-accent-${preset.hex}'),
                    selected:
                        seed.accentHex.toUpperCase() ==
                        preset.hex.toUpperCase(),
                    avatar: CircleAvatar(
                      radius: 8,
                      backgroundColor: _parseColor(preset.hex),
                    ),
                    label: Text(preset.label),
                    onSelected: (_) =>
                        updateTheme(seed.copyWith(accentHex: preset.hex)),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 14,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('ux-theme-mode-${seed.themeMode}'),
                    initialValue: seed.themeMode,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Mode lumineux',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'system', child: Text('Système')),
                      DropdownMenuItem(value: 'light', child: Text('Clair')),
                      DropdownMenuItem(value: 'dark', child: Text('Sombre')),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        updateTheme(seed.copyWith(themeMode: v));
                      }
                    },
                  ),
                ),
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('ux-theme-surface-${seed.surfaceSystem}'),
                    initialValue: seed.surfaceSystem,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Système de surface',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'material',
                        child: Text('Material 3'),
                      ),
                      DropdownMenuItem(
                        value: 'liquidGlass',
                        child: Text('Liquid Glass'),
                      ),
                      DropdownMenuItem(
                        value: 'neumorphism',
                        child: Text('Neumorphism'),
                      ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        updateTheme(seed.copyWith(surfaceSystem: v));
                      }
                    },
                  ),
                ),
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<UxDensityProfile>(
                    key: ValueKey('ux-theme-density-${seed.density.name}'),
                    initialValue: seed.density,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Densité spatiale',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final d in UxDensityProfile.values)
                        DropdownMenuItem(
                          value: d,
                          child: Text(d.label, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        updateTheme(seed.copyWith(density: v));
                      }
                    },
                  ),
                ),
                SizedBox(
                  width: 210,
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('ux-theme-font-${seed.fontFamily}'),
                    initialValue: _fontPresets.contains(seed.fontFamily)
                        ? seed.fontFamily
                        : _fontPresets.first,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Police typographique',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final f in _fontPresets)
                        DropdownMenuItem(
                          value: f,
                          child: Text(f, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) {
                        updateTheme(seed.copyWith(fontFamily: v));
                      }
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _WidthSliderRow(
              label: 'Rayon des cartes principales (cardRadius)',
              value: seed.cardRadius.clamp(0.0, 32.0),
              min: 0,
              max: 32,
              onChanged: (v) =>
                  updateTheme(seed.copyWith(cardRadius: v.roundToDouble())),
            ),
          ],
        ),
      ),
    );
  }

  static Color _parseColor(String hex) {
    final cleaned = hex.replaceFirst('#', '');
    final value = int.tryParse('FF$cleaned', radix: 16);
    return value == null ? Colors.indigo : Color(value);
  }
}

class _ShellWireframePreview extends StatelessWidget {
  const _ShellWireframePreview({
    required this.shell,
    required this.accentHex,
  });

  final UxShellSpec shell;
  final String accentHex;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cleanedHex = accentHex.replaceFirst('#', '');
    final accentColor = Color(
      int.tryParse('FF$cleanedHex', radix: 16) ?? colors.primary.toARGB32(),
    );

    Widget buildAppBarBox() => Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: accentColor.withValues(alpha: 0.16),
        border: Border.all(color: accentColor.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        children: [
          if (shell.hasDrawer) ...[
            Icon(Icons.menu_rounded, size: 14, color: colors.onSurface),
            const SizedBox(width: 6),
          ],
          Text(
            'appBar${shell.hasBreadcrumbs ? ' · Fil d’Ariane' : ''}',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          if (shell.hasGlobalSearch)
            Icon(Icons.search_rounded, size: 14, color: colors.onSurfaceVariant),
          if (shell.hasEndDrawer) ...[
            const SizedBox(width: 6),
            Icon(Icons.menu_open_rounded, size: 14, color: colors.onSurface),
          ],
        ],
      ),
    );

    Widget buildSidebarBox(String label, double widthPx) => Container(
      width: (widthPx / 2.2).clamp(52.0, 128.0),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: colors.secondaryContainer.withValues(alpha: 0.55),
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Center(
        child: Text(
          '$label\n${widthPx.toInt()}px',
          textAlign: TextAlign.center,
          style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
        ),
      ),
    );

    final bodyOutlet = Expanded(
      child: Stack(
        children: [
          Container(
            decoration: BoxDecoration(
              color: colors.surface,
              border: Border.all(color: colors.primary.withValues(alpha: 0.45)),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Text(
                'body · scaffold:outlet\n(contenu dynamique des pages)',
                textAlign: TextAlign.center,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ),
          if (shell.hasFloatingActionButton)
            Positioned(
              right: 8,
              bottom: 8,
              child: CircleAvatar(
                radius: 12,
                backgroundColor: accentColor,
                child: const Icon(Icons.add, size: 14, color: Colors.white),
              ),
            ),
        ],
      ),
    );

    final centerArea = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shell.hasAppBar &&
              shell.headerSpan == ScaffoldHeaderSpan.contentOnly) ...[
            buildAppBarBox(),
            const SizedBox(height: 6),
          ],
          bodyOutlet,
          if (shell.hasBottomSheet) ...[
            const SizedBox(height: 6),
            Container(
              height: 20,
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(5),
              ),
              child: Center(
                child: Text(
                  'bottomSheet',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                ),
              ),
            ),
          ],
          if (shell.hasBottomNavigationBar) ...[
            const SizedBox(height: 6),
            Container(
              height: 24,
              decoration: BoxDecoration(
                color: colors.secondaryContainer.withValues(alpha: 0.55),
                border: Border.all(color: colors.outlineVariant),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Center(
                child: Text(
                  'bottomNavigationBar',
                  style: theme.textTheme.labelSmall?.copyWith(fontSize: 10),
                ),
              ),
            ),
          ],
        ],
      ),
    );

    return Container(
      height: 170,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shell.hasAppBar &&
              shell.headerSpan == ScaffoldHeaderSpan.fullWidth) ...[
            buildAppBarBox(),
            const SizedBox(height: 6),
          ],
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (shell.hasSidebarStart) ...[
                  buildSidebarBox(
                    shell.pattern == UxShellPattern.navigationRail
                        ? 'NavigationRail'
                        : 'sidebarStart',
                    shell.sidebarStartWidth ?? 80,
                  ),
                  const SizedBox(width: 6),
                ],
                centerArea,
                if (shell.hasSidebarEnd) ...[
                  const SizedBox(width: 6),
                  buildSidebarBox('sidebarEnd', shell.sidebarEndWidth ?? 280),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactToggle extends StatelessWidget {
  const _CompactToggle({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Switch(
          value: value,
          onChanged: onChanged,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
        const SizedBox(width: 4),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}

class _WidthSliderRow extends StatelessWidget {
  const _WidthSliderRow({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Text(
            '$label : ${value.round()} px',
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          flex: 3,
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            divisions: ((max - min) / 4).round().clamp(1, 200),
            label: '${value.round()} px',
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _ShellTag extends StatelessWidget {
  const _ShellTag({
    required this.label,
    required this.bg,
    required this.fg,
    this.mono = false,
  });

  final String label;
  final Color bg;
  final Color fg;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontFamily: mono ? 'JetBrains Mono' : null,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

class _ShellIdentityDialog extends StatefulWidget {
  const _ShellIdentityDialog({
    required this.existing,
    required this.existingShells,
    required this.suggestedId,
  });

  final UxShellSpec? existing;
  final List<UxShellSpec> existingShells;
  final String suggestedId;

  @override
  State<_ShellIdentityDialog> createState() => _ShellIdentityDialogState();
}

class _ShellIdentityDialogState extends State<_ShellIdentityDialog> {
  late final TextEditingController _nameController = TextEditingController(
    text: widget.existing?.name ?? '',
  );
  late final TextEditingController _idController = TextEditingController(
    text: widget.existing?.id ?? widget.suggestedId,
  );
  late final TextEditingController _descController = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late UxShellPattern _pattern =
      widget.existing?.pattern ?? UxShellPattern.navigationRail;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    _idController.dispose();
    _descController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final id = _idController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Le nom du cadre applicatif est obligatoire.');
      return;
    }
    if (id.isEmpty) {
      setState(() => _error = 'L’identifiant technique du cadre est obligatoire.');
      return;
    }
    final duplicate = widget.existingShells.any(
      (s) =>
          s.id.toLowerCase() == id.toLowerCase() &&
          s.id != widget.existing?.id,
    );
    if (duplicate) {
      setState(() => _error = 'Un cadre utilise déjà l’identifiant « $id ».');
      return;
    }
    final result = widget.existing == null
        ? UxShellSpec.fromPattern(
            id: id,
            name: name,
            description: _descController.text.trim(),
            pattern: _pattern,
          )
        : widget.existing!.copyWith(
            id: id,
            name: name,
            description: _descController.text.trim(),
            pattern: _pattern,
          );
    Navigator.of(context).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        widget.existing == null
            ? 'Nouveau cadre applicatif (Shell)'
            : 'Modifier le cadre applicatif',
      ),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('ux-shell-dialog-name-field'),
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Nom du cadre',
                hintText: 'Ex. Cadre principal, Espace Administration…',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('ux-shell-dialog-id-field'),
              controller: _idController,
              decoration: const InputDecoration(
                labelText: 'Identifiant technique (EditorShellConfig.id)',
                hintText: 'Ex. shell_principal',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<UxShellPattern>(
              initialValue: _pattern,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pattern de navigation initial',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final p in UxShellPattern.values)
                  DropdownMenuItem(value: p, child: Text(p.label)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _pattern = v);
              },
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('ux-shell-dialog-desc-field'),
              controller: _descController,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Description / rôle UX (optionnel)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('ux-shell-dialog-save-btn'),
          onPressed: _submit,
          child: Text(widget.existing == null ? 'Créer' : 'Enregistrer'),
        ),
      ],
    );
  }
}
