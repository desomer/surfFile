/// Boîte de dialogue de chargement, d'analyse de diff et de résolution de conflits
/// d'un dossier de specs SuperSpecForge dans `super_designer`
/// ([SpecBridgeSyncDialog]).
library;

import 'package:super_container_layout/services/platform/platform_io.dart';

import 'package:material_ui/material_ui.dart';

import '../../../services/appearance/appearance_codec.dart';
import '../../../services/pages/editor_page_router.dart';
import '../../../services/repositories/json_repository_store.dart';
import '../../../services/spec_bridge/spec_bridge_diff_analyzer.dart';
import '../../../services/spec_bridge/spec_bridge_folder_store.dart';
import '../../../services/spec_bridge/spec_bridge_session_controller.dart';
import '../../../services/spec_bridge/spec_bridge_sync_service.dart';
import '../../../theme/appearance.dart';
import '../../appearance/application_selector_dialog.dart';
import '../dialogs/editor_dialog.dart';
import '../dialogs/editor_dialog_header.dart';

/// Dialogue permettant de choisir (ou recharger) un dossier de specs par page
/// généré par `super_spec_forge`, d'examiner le diff repos/schémas/pages et
/// de résoudre explicitement tout conflit avant synchronisation.
class SpecBridgeSyncDialog extends StatefulWidget {
  /// Crée le dialogue de chargement / synchronisation SpecBridge.
  const SpecBridgeSyncDialog({
    required this.appearance,
    required this.repositoryStore,
    required this.sessionController,
    this.pageRouting,
    this.initialDirectory,
    this.autoAnalyzeInitial = false,
    this.pickDirectory,
    this.codec = const AppearanceCodec(),
    super.key,
  });

  /// Contrôleur d'apparence actif.
  final ValueNotifier<Appearance> appearance;

  /// Store de repositories JSON actif.
  final JsonRepositoryStore repositoryStore;

  /// Contrôleur de session SpecBridge à mettre à jour après synchronisation.
  final SpecBridgeSessionController sessionController;

  /// Routeur de pages à synchroniser après création de nouvelles pages.
  final EditorPageRouter? pageRouting;

  /// Dossier pré-rempli (par exemple le dossier déjà lié pour resynchronisation).
  final Directory? initialDirectory;

  /// Lance automatiquement l'analyse de diff à l'ouverture si [initialDirectory] existe.
  final bool autoAnalyzeInitial;

  /// Sélecteur de dossier injectable (natif Windows par défaut).
  final DirectoryPickerCallback? pickDirectory;

  /// Codec d'apparence utilisé pour décoder les squelettes initiaux.
  final AppearanceCodec codec;

  /// Ouvre le dialogue et retourne le [SpecBridgeSyncResult] si appliqué, ou `null`.
  static Future<SpecBridgeSyncResult?> show(
    BuildContext context, {
    required ValueNotifier<Appearance> appearance,
    required JsonRepositoryStore repositoryStore,
    required SpecBridgeSessionController sessionController,
    EditorPageRouter? pageRouting,
    Directory? initialDirectory,
    bool autoAnalyzeInitial = false,
    DirectoryPickerCallback? pickDirectory,
    AppearanceCodec codec = const AppearanceCodec(),
  }) => showEditorDialog<SpecBridgeSyncResult>(
    context: context,
    preferredWidth: const AlwaysStoppedAnimation<double>(860),
    barrierDismissible: false,
    builder: (_) => SpecBridgeSyncDialog(
      appearance: appearance,
      repositoryStore: repositoryStore,
      sessionController: sessionController,
      pageRouting: pageRouting,
      initialDirectory: initialDirectory,
      autoAnalyzeInitial: autoAnalyzeInitial,
      pickDirectory: pickDirectory,
      codec: codec,
    ),
  );

  @override
  State<SpecBridgeSyncDialog> createState() => _SpecBridgeSyncDialogState();
}

class _SpecBridgeSyncDialogState extends State<SpecBridgeSyncDialog> {
  late final TextEditingController _pathController;
  late final SpecBridgeFolderStore _folderStore;

  SpecBridgeSyncPlan? _plan;
  bool _loading = false;
  bool _applying = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _folderStore = SpecBridgeFolderStore(codec: widget.codec);
    _pathController = TextEditingController(
      text:
          widget.initialDirectory?.path ??
          widget.sessionController.directory?.path ??
          '',
    );
    if (widget.autoAnalyzeInitial && _pathController.text.trim().isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _analyzeDirectory();
      });
    }
  }

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    final picker =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final current = _pathController.text.trim();
    final chosen = await picker(current.isEmpty ? null : current);
    if (chosen == null || chosen.trim().isEmpty || !mounted) return;
    _pathController.text = chosen.trim();
    await _analyzeDirectory();
  }

  Future<void> _analyzeDirectory() async {
    final raw = _pathController.text.trim();
    if (raw.isEmpty) {
      setState(() {
        _error = 'Indique le chemin du dossier de specs généré par SuperSpecForge.';
        _plan = null;
      });
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
      _plan = null;
    });

    try {
      final dir = Directory(raw);
      final bundle = await _folderStore.loadBundle(dir);
      final plan = await SpecBridgeDiffAnalyzer.analyze(
        bundle: bundle,
        appearance: widget.appearance.value,
        repositoryStore: widget.repositoryStore,
      );
      if (!mounted) return;
      setState(() {
        _plan = plan;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = error is FormatException ? error.message : '$error';
      });
    }
  }

  Future<void> _applyPlan() async {
    final plan = _plan;
    if (plan == null || _applying) return;
    setState(() {
      _applying = true;
      _error = null;
    });
    try {
      final result = await SpecBridgeSyncService.apply(
        plan: plan,
        repositoryStore: widget.repositoryStore,
        appearanceController: widget.appearance,
        pageRouting: widget.pageRouting,
        codec: widget.codec,
      );
      final dir = Directory(_pathController.text.trim());
      await widget.sessionController.setLoadedBundle(
        directory: dir,
        bundle: plan.bundle,
        aliasToRepositoryId: result.aliasToRepositoryId,
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        _error = 'Erreur lors de la synchronisation : $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final plan = _plan;

    return AlertDialog(
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
      contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      title: EditorDialogHeader(
        label: 'Charger un dossier de specs SuperSpecForge',
        actions: [
          IconButton(
            tooltip: 'Fermer',
            icon: const Icon(Icons.close, size: 18),
            onPressed: _applying ? null : () => Navigator.of(context).pop(),
          ),
        ],
      ),
      content: SizedBox(
        width: 820,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('spec-bridge-sync-path-field'),
                    controller: _pathController,
                    enabled: !_applying,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Dossier contenant spec_bridge.manifest.json',
                      hintText: r'C:\...\front_nocode\<domaine>',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _analyzeDirectory(),
                  ),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  key: const ValueKey('spec-bridge-sync-browse-btn'),
                  onPressed: _loading || _applying ? null : _browse,
                  icon: const Icon(Icons.folder_open_rounded, size: 16),
                  label: const Text('Parcourir…'),
                ),
                const SizedBox(width: 8),
                FilledButton.tonalIcon(
                  key: const ValueKey('spec-bridge-sync-analyze-btn'),
                  onPressed: _loading || _applying ? null : _analyzeDirectory,
                  icon: _loading
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.search_rounded, size: 16),
                  label: const Text('Analyser'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onErrorContainer,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Expanded(
              child: plan == null
                  ? _buildEmptyPreview(theme, colors)
                  : _buildPlanDiffTabs(context, plan, theme, colors),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _applying ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          key: const ValueKey('spec-bridge-sync-apply-btn'),
          onPressed: plan == null || _applying ? null : _applyPlan,
          icon: _applying
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.sync_rounded, size: 16),
          label: const Text('Appliquer la synchronisation'),
        ),
      ],
    );
  }

  Widget _buildEmptyPreview(ThemeData theme, ColorScheme colors) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.folder_copy_outlined,
                size: 40,
                color: colors.onSurfaceVariant,
              ),
              const SizedBox(height: 10),
              Text(
                'Sélectionne un dossier initié dans SuperSpecForge › Build › Front NoCode puis clique sur « Analyser ».',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlanDiffTabs(
    BuildContext context,
    SpecBridgeSyncPlan plan,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final manifest = plan.bundle.manifest;
    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(Icons.domain_rounded, size: 16, color: colors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Domaine : ${manifest.domainName}'
                    '${manifest.applicationName != null ? ' · Front : ${manifest.applicationName}' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${plan.repositories.length} repo(s) · ${plan.pages.length} page(s) · ${plan.shells.length} shell(s)',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Repositories & Schémas (${plan.repositories.length})'),
              Tab(text: 'Pages & Squelettes (${plan.pages.length})'),
              Tab(text: 'Shells (${plan.shells.length})'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildReposTab(plan, theme, colors),
                _buildPagesTab(plan, theme, colors),
                _buildShellsTab(plan, theme, colors),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReposTab(
    SpecBridgeSyncPlan plan,
    ThemeData theme,
    ColorScheme colors,
  ) {
    if (plan.repositories.isEmpty) {
      return const Center(child: Text('Aucun repository déclaré dans ce dossier.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.only(top: 10),
      itemCount: plan.repositories.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final entry = plan.repositories[index];
        final actions = switch (entry.kind) {
          SpecBridgeRepoDiffKind.added => const [
            SpecBridgeRepoAction.create,
            SpecBridgeRepoAction.skip,
          ],
          SpecBridgeRepoDiffKind.unchanged => const [
            SpecBridgeRepoAction.skip,
            SpecBridgeRepoAction.resetDataAndSchema,
          ],
          SpecBridgeRepoDiffKind.schemaChanged => const [
            SpecBridgeRepoAction.updateSchemaOnly,
            SpecBridgeRepoAction.resetDataAndSchema,
            SpecBridgeRepoAction.skip,
          ],
        };

        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: entry.hasDataIncompatibility
                  ? colors.error
                  : colors.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${entry.spec.alias} (${entry.spec.title})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _DiffBadge(
                              label: entry.kind.label,
                              isWarning:
                                  entry.kind ==
                                  SpecBridgeRepoDiffKind.schemaChanged,
                              isNew: entry.kind == SpecBridgeRepoDiffKind.added,
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Collection : ${entry.spec.collectionBinding} · v${entry.spec.version}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  DropdownButton<SpecBridgeRepoAction>(
                    key: ValueKey('spec-bridge-repo-action-${entry.spec.alias}'),
                    value: actions.contains(entry.action)
                        ? entry.action
                        : actions.first,
                    isDense: true,
                    items: [
                      for (final action in actions)
                        DropdownMenuItem(
                          value: action,
                          child: Text(
                            action.label,
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                    ],
                    onChanged: (next) {
                      if (next == null) return;
                      setState(() {
                        _plan = plan.withRepositoryAction(
                          entry.spec.alias,
                          next,
                        );
                      });
                    },
                  ),
                ],
              ),
              if (entry.hasDataIncompatibility) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: colors.errorContainer.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Conflit détecté : les données existantes violent le nouveau JSON Schema. Choisis « Réinitialiser données + schéma » ou « Ignorer ».',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.onErrorContainer,
                        ),
                      ),
                      for (final issue in entry.existingDataValidationIssues)
                        Text(
                          '• $issue',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildPagesTab(
    SpecBridgeSyncPlan plan,
    ThemeData theme,
    ColorScheme colors,
  ) {
    if (plan.pages.isEmpty) {
      return const Center(child: Text('Aucune page déclarée dans ce dossier.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.only(top: 10),
      itemCount: plan.pages.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final entry = plan.pages[index];
        final actions = switch (entry.kind) {
          SpecBridgePageDiffKind.added => <SpecBridgePageAction>[
            if (entry.hasInitialLayout) SpecBridgePageAction.createWithLayout,
            if (!entry.isRootRoute) SpecBridgePageAction.createEmpty,
            SpecBridgePageAction.updateSpecOnly,
            SpecBridgePageAction.skip,
          ],
          SpecBridgePageDiffKind.existing => <SpecBridgePageAction>[
            SpecBridgePageAction.updateSpecOnly,
            if (entry.hasInitialLayout) SpecBridgePageAction.regenerateLayout,
            SpecBridgePageAction.skip,
          ],
        };

        return Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.spec.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _DiffBadge(
                          label: entry.kind.label,
                          isNew: entry.kind == SpecBridgePageDiffKind.added,
                          isWarning: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.spec.routePath} · dossier pages/${entry.spec.slug} · ${entry.spec.linkedRepositories.length} repo(s) lié(s)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              DropdownButton<SpecBridgePageAction>(
                key: ValueKey('spec-bridge-page-action-${entry.spec.pageId}'),
                value: actions.contains(entry.action)
                    ? entry.action
                    : actions.first,
                isDense: true,
                items: [
                  for (final action in actions)
                    DropdownMenuItem(
                      value: action,
                      child: Text(
                        action.label,
                        style: theme.textTheme.labelMedium,
                      ),
                    ),
                ],
                onChanged: (next) {
                  if (next == null) return;
                  setState(() {
                    _plan = plan.withPageAction(entry.spec.pageId, next);
                  });
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildShellsTab(
    SpecBridgeSyncPlan plan,
    ThemeData theme,
    ColorScheme colors,
  ) {
    if (plan.shells.isEmpty) {
      return const Center(child: Text('Aucun shell partagé dans ce dossier.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.only(top: 10),
      itemCount: plan.shells.length,
      separatorBuilder: (_, _) => const SizedBox(height: 6),
      itemBuilder: (context, index) {
        final entry = plan.shells[index];
        return CheckboxListTile(
          value: entry.exists ? true : entry.createIfMissing,
          onChanged: entry.exists
              ? null
              : (checked) {
                  setState(() {
                    _plan = plan.withShellCreate(
                      entry.shell.id,
                      checked ?? true,
                    );
                  });
                },
          title: Text('${entry.shell.name} (${entry.shell.id})'),
          subtitle: Text(
            entry.exists
                ? 'Déjà présent dans le catalogue'
                : 'Nouveau shell à créer (pattern: ${entry.shell.pattern})',
          ),
        );
      },
    );
  }
}

class _DiffBadge extends StatelessWidget {
  const _DiffBadge({
    required this.label,
    required this.isNew,
    required this.isWarning,
  });

  final String label;
  final bool isNew;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final bg = isWarning
        ? colors.tertiaryContainer
        : (isNew ? colors.primaryContainer : colors.surfaceContainerHighest);
    final fg = isWarning
        ? colors.onTertiaryContainer
        : (isNew ? colors.onPrimaryContainer : colors.onSurfaceVariant);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
