/// Onglet dédié « Index SQLite » de [SpecForgeSettingsDialog] affichant les
/// statistiques détaillées, ventilations, actions de maintenance et banc de
/// test en direct de la base hybride `<workspace>/.local/search_index.sqlite`
/// ([SpecForgeSqliteIndexTab]).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/hybrid_search_models.dart';
import '../services/spec_forge_controller.dart';
import 'spec_workspace_selector_dialog.dart' show DirectoryExplorerLauncher;

/// Contenu de l'onglet « Index SQLite » (statistiques, maintenance et test
/// de recherche hybride) dans les Paramètres de `super_spec_forge`.
class SpecForgeSqliteIndexTab extends StatefulWidget {
  /// Crée l'onglet d'administration SQLite connecté au [controller].
  const SpecForgeSqliteIndexTab({
    required this.controller,
    this.openInFileExplorer,
    super.key,
  });

  /// Contrôleur principal exposant l'index SQLite hybride du workspace actif.
  final SpecForgeController controller;

  /// Lanceur optionnel de l'explorateur système sur le dossier `.local/`.
  final DirectoryExplorerLauncher? openInFileExplorer;

  @override
  State<SpecForgeSqliteIndexTab> createState() =>
      _SpecForgeSqliteIndexTabState();
}

class _SpecForgeSqliteIndexTabState extends State<SpecForgeSqliteIndexTab> {
  HybridIndexDiagnostics _diagnostics = HybridIndexDiagnostics.empty;
  bool _busy = false;
  String? _busyLabel;
  String? _feedbackMessage;
  bool _feedbackIsError = false;

  // Banc de test hybride en direct.
  final TextEditingController _testQueryController = TextEditingController();
  HybridSearchMode _testMode = HybridSearchMode.hybrid;
  bool _testingSearch = false;
  HybridSearchResponse? _testResponse;

  @override
  void initState() {
    super.initState();
    _refreshDiagnostics();
  }

  @override
  void dispose() {
    _testQueryController.dispose();
    super.dispose();
  }

  void _refreshDiagnostics() {
    final diag = widget.controller.inspectSearchIndexDiagnostics();
    if (!mounted) {
      _diagnostics = diag;
      return;
    }
    setState(() => _diagnostics = diag);
  }

  Future<void> _runAction({
    required String busyLabel,
    required Future<String> Function() action,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _busyLabel = busyLabel;
      _feedbackMessage = null;
      _feedbackIsError = false;
    });
    try {
      final msg = await action();
      if (!mounted) return;
      final diag = widget.controller.inspectSearchIndexDiagnostics();
      setState(() {
        _diagnostics = diag;
        _feedbackMessage = msg;
        _feedbackIsError = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _feedbackMessage = '$e';
        _feedbackIsError = true;
      });
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = null;
        });
      }
    }
  }

  Future<bool> _confirmDestructiveAction({
    required String title,
    required String content,
    required String confirmLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _runSandboxSearch() async {
    final q = _testQueryController.text.trim();
    if (q.isEmpty || _testingSearch) return;
    setState(() => _testingSearch = true);
    try {
      final res = await widget.controller.hybridSearchWorkspace(
        HybridSearchQuery(
          query: q,
          mode: _testMode,
          limit: 5,
          minScore: 10.0,
        ),
      );
      if (!mounted) return;
      setState(() => _testResponse = res);
    } finally {
      if (mounted) setState(() => _testingSearch = false);
    }
  }

  Future<void> _openLocalFolder() async {
    final launcher = widget.openInFileExplorer;
    final path = _diagnostics.databasePath;
    if (launcher == null || path.isEmpty || path == ':memory:') return;
    final parent = File(path).parent;
    if (!parent.existsSync()) {
      parent.createSync(recursive: true);
    }
    await launcher(parent.path);
  }

  static String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 o';
    if (bytes < 1024) return '$bytes o';
    final kb = bytes / 1024.0;
    if (kb < 1024.0) return '${kb.toStringAsFixed(1)} Ko';
    final mb = kb / 1024.0;
    return '${mb.toStringAsFixed(2)} Mo';
  }

  static String _formatTimestamp(DateTime? utc) {
    if (utc == null) return 'Jamais';
    final local = utc.toLocal();
    String p(int v) => v.toString().padLeft(2, '0');
    return '${p(local.day)}/${p(local.month)}/${local.year} à ${p(local.hour)}:${p(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ValueListenableBuilder<WorkspaceIndexStatus>(
      valueListenable: widget.controller.searchIndexStatus,
      builder: (context, liveStatus, _) {
        final diag = _diagnostics;
        final totalDocs = liveStatus.totalDocs > 0
            ? liveStatus.totalDocs
            : diag.totalDocs;
        final vectorizedDocs = liveStatus.totalDocs > 0
            ? liveStatus.vectorizedDocs
            : diag.vectorizedDocs;
        final pendingDocs = liveStatus.totalDocs > 0
            ? liveStatus.pendingVectorDocs
            : diag.pendingVectorDocs;
        final coverage = totalDocs <= 0
            ? 0.0
            : (vectorizedDocs / totalDocs).clamp(0.0, 1.0);
        final coveragePct = (coverage * 100).round();
        final isDiskDb =
            diag.databasePath.isNotEmpty && diag.databasePath != ':memory:';

        return Column(
          key: const ValueKey('spec-forge-sqlite-index-tab'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // 1. En-tête base SQLite & fichier
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.storage_rounded,
                            size: 18,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Base SQLite hybride (FTS5 + Vecteurs)',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          if (widget.openInFileExplorer != null && isDiskDb)
                            OutlinedButton.icon(
                              key: const ValueKey('sqlite-open-folder-btn'),
                              onPressed: _openLocalFolder,
                              icon: const Icon(
                                Icons.open_in_new_rounded,
                                size: 15,
                              ),
                              label: const Text('Ouvrir .local/'),
                            ),
                          OutlinedButton.icon(
                            key: const ValueKey('sqlite-refresh-stats-btn'),
                            onPressed: _busy ? null : _refreshDiagnostics,
                            icon: const Icon(Icons.refresh_rounded, size: 15),
                            label: const Text('Actualiser'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SelectableText(
                    diag.databasePath.isEmpty
                        ? 'Index non initialisé'
                        : diag.databasePath,
                    key: const ValueKey('sqlite-db-path-text'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _MetaPill(
                        icon: liveStatus.vectorsActive
                            ? Icons.bolt_rounded
                            : Icons.manage_search_rounded,
                        label: '${liveStatus.providerLabel} · ${liveStatus.phase.label}',
                        highlighted: liveStatus.vectorsActive,
                      ),
                      _MetaPill(
                        icon: Icons.layers_outlined,
                        label: 'Schéma v${diag.schemaVersion} · ${diag.journalMode}',
                      ),
                      if (diag.vectorDimension > 0)
                        _MetaPill(
                          icon: Icons.scatter_plot_outlined,
                          label: '${diag.vectorDimension}d',
                        ),
                      _MetaPill(
                        icon: Icons.schedule_rounded,
                        label:
                            'MàJ : ${_formatTimestamp(liveStatus.lastIndexedAt ?? diag.lastUpdatedAt)}',
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // 2. Cartes KPI & couverture vectorielle
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _KpiCard(
                  key: const ValueKey('sqlite-kpi-docs'),
                  label: 'Fragments FTS5',
                  value: '$totalDocs',
                  subtitle: '${diag.distinctSourcesCount} source(s)',
                  icon: Icons.description_outlined,
                ),
                _KpiCard(
                  key: const ValueKey('sqlite-kpi-vectors'),
                  label: 'Vecteurs à jour',
                  value: '$vectorizedDocs',
                  subtitle: '$coveragePct % couverts',
                  icon: Icons.hub_outlined,
                  progress: coverage,
                ),
                _KpiCard(
                  key: const ValueKey('sqlite-kpi-pending'),
                  label: 'En attente',
                  value: '$pendingDocs',
                  subtitle: diag.orphanVectorDocs > 0
                      ? '${diag.orphanVectorDocs} ancien(s) modèle(s)'
                      : 'À vectoriser',
                  icon: Icons.hourglass_bottom_rounded,
                ),
                _KpiCard(
                  key: const ValueKey('sqlite-kpi-size'),
                  label: 'Taille disque',
                  value: isDiskDb
                      ? _formatBytes(diag.fileSizeBytes)
                      : 'Mémoire',
                  subtitle: diag.freelistCount > 0
                      ? '${_formatBytes(diag.reclaimableBytes)} compactables'
                      : '${diag.pageCount} pages (${diag.pageSizeBytes} o)',
                  icon: Icons.sd_storage_outlined,
                ),
              ],
            ),

            const SizedBox(height: 14),

            // 3. Actions courantes & maintenance SQLite
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.build_circle_outlined,
                        size: 17,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Actions sur la base SQLite',
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                      if (_busy && _busyLabel != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _busyLabel!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        key: const ValueKey('sqlite-sync-btn'),
                        onPressed: _busy
                            ? null
                            : () => _runAction(
                                busyLabel: 'Synchronisation…',
                                action: () async {
                                  await widget.controller.rebuildSearchIndex(
                                    forceReembed: false,
                                  );
                                  final after = widget.controller
                                      .inspectSearchIndexDiagnostics();
                                  return 'Synchronisation incrémentale terminée '
                                      '(${after.totalDocs} fragments, ${after.vectorizedDocs} vecteurs).';
                                },
                              ),
                        icon: const Icon(Icons.sync_rounded, size: 16),
                        label: const Text('Synchroniser'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('sqlite-vectorize-btn'),
                        onPressed: (_busy || pendingDocs <= 0)
                            ? null
                            : () => _runAction(
                                busyLabel: 'Vectorisation…',
                                action: () async {
                                  await widget.controller
                                      .runSearchIndexVectorPassNow();
                                  final after = widget.controller
                                      .inspectSearchIndexDiagnostics();
                                  return 'Passe vectorielle terminée '
                                      '(${after.vectorizedDocs}/${after.totalDocs} fragments couverts).';
                                },
                              ),
                        icon: const Icon(Icons.auto_awesome_rounded, size: 16),
                        label: Text(
                          pendingDocs > 0
                              ? 'Vectoriser en attente ($pendingDocs)'
                              : 'Vecteurs à jour',
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('sqlite-vacuum-btn'),
                        onPressed: _busy
                            ? null
                            : () => _runAction(
                                busyLabel: 'Optimisation & VACUUM…',
                                action: () async {
                                  final res = widget.controller
                                      .optimizeSearchIndexDatabase();
                                  return 'FTS5 optimisé + VACUUM terminé en ${res.durationMs} ms '
                                      '(${_formatBytes(res.reclaimedBytes)} récupérés, '
                                      'freelist ${res.freelistBefore} → ${res.freelistAfter}).';
                                },
                              ),
                        icon: const Icon(
                          Icons.cleaning_services_outlined,
                          size: 16,
                        ),
                        label: const Text('Optimiser & Compacter (VACUUM)'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('sqlite-integrity-btn'),
                        onPressed: _busy
                            ? null
                            : () => _runAction(
                                busyLabel: 'Contrôle d’intégrité…',
                                action: () async {
                                  final res = widget.controller
                                      .checkSearchIndexIntegrity();
                                  if (!res.isOk) {
                                    throw StateError(res.summary);
                                  }
                                  return res.summary;
                                },
                              ),
                        icon: const Icon(
                          Icons.verified_user_outlined,
                          size: 16,
                        ),
                        label: const Text('Vérifier l’intégrité'),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('sqlite-test-embedding-btn'),
                        onPressed: _busy
                            ? null
                            : () => _runAction(
                                busyLabel: 'Test embeddings…',
                                action: () async {
                                  final status = await widget.controller
                                      .testEmbeddingConnection();
                                  if (!status.isAvailable) {
                                    throw StateError(status.message);
                                  }
                                  return '${status.providerLabel} — ${status.message}';
                                },
                              ),
                        icon: const Icon(Icons.network_check_rounded, size: 16),
                        label: const Text('Tester les embeddings'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  const Divider(height: 1),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      TextButton.icon(
                        key: const ValueKey('sqlite-purge-vectors-btn'),
                        onPressed: (_busy ||
                                (vectorizedDocs == 0 &&
                                    diag.orphanVectorDocs == 0))
                            ? null
                            : () async {
                                final ok = await _confirmDestructiveAction(
                                  title: 'Purger uniquement les vecteurs ?',
                                  content:
                                      'Tous les vecteurs d’embeddings stockés seront supprimés. '
                                      'L’index plein texte FTS5 restera immédiatement utilisable.',
                                  confirmLabel: 'Purger les vecteurs',
                                );
                                if (!ok || !mounted) return;
                                await _runAction(
                                  busyLabel: 'Purge des vecteurs…',
                                  action: () async {
                                    widget.controller.purgeSearchIndexVectors();
                                    return 'Vecteurs purgés (index FTS5 conservé intact).';
                                  },
                                );
                              },
                        icon: const Icon(
                          Icons.layers_clear_outlined,
                          size: 16,
                        ),
                        label: const Text('Purger les vecteurs'),
                      ),
                      TextButton.icon(
                        key: const ValueKey('sqlite-reembed-btn'),
                        onPressed: _busy
                            ? null
                            : () async {
                                final ok = await _confirmDestructiveAction(
                                  title: 'Reconstruire et tout re-vectoriser ?',
                                  content:
                                      'L’index FTS5 et tous les vecteurs seront vidés puis '
                                      'recalculés depuis les fichiers JSON/YAML du workspace.',
                                  confirmLabel: 'Reconstruire',
                                );
                                if (!ok || !mounted) return;
                                await _runAction(
                                  busyLabel: 'Reconstruction complète…',
                                  action: () async {
                                    await widget.controller.rebuildSearchIndex(
                                      forceReembed: true,
                                    );
                                    return 'Reconstruction complète déclenchée.';
                                  },
                                );
                              },
                        icon: const Icon(Icons.restart_alt_rounded, size: 16),
                        label: const Text('Tout re-vectoriser'),
                      ),
                      TextButton.icon(
                        key: const ValueKey('sqlite-reset-db-btn'),
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.error,
                        ),
                        onPressed: _busy
                            ? null
                            : () async {
                                final ok = await _confirmDestructiveAction(
                                  title: 'Réinitialiser le fichier SQLite ?',
                                  content:
                                      'Le fichier dérivé `.local/search_index.sqlite` sera fermé, '
                                      'supprimé du disque, recréé à neuf et réindexé depuis vos '
                                      'spécifications (aucune donnée métier n’est perdue).',
                                  confirmLabel: 'Réinitialiser',
                                );
                                if (!ok || !mounted) return;
                                await _runAction(
                                  busyLabel: 'Réinitialisation SQLite…',
                                  action: () async {
                                    await widget.controller
                                        .resetSearchIndexDatabase();
                                    return 'Base SQLite réinitialisée et resynchronisée proprement.';
                                  },
                                );
                              },
                        icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                        label: const Text('Réinitialiser la base'),
                      ),
                    ],
                  ),
                  if (_feedbackMessage != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      key: const ValueKey('sqlite-action-feedback'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: _feedbackIsError
                            ? scheme.errorContainer.withValues(alpha: 0.55)
                            : scheme.primaryContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _feedbackMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: _feedbackIsError
                              ? scheme.onErrorContainer
                              : scheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 4. Répartition par type d'artefact et par projet
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.pie_chart_outline_rounded,
                        size: 17,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Répartition des fragments indexés',
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (diag.countByEntityKind.isEmpty)
                    Text(
                      'Aucun fragment indexé pour le moment. Cliquez sur « Synchroniser » pour indexer le workspace.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    )
                  else ...[
                    Wrap(
                      key: const ValueKey('sqlite-kind-breakdown'),
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final entry in diag.countByEntityKind.entries)
                          _MetaPill(
                            label: '${entry.key.label} : ${entry.value}',
                          ),
                      ],
                    ),
                    if (diag.projectSummaries.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Par projet & référentiel (${diag.projectSummaries.length})',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      for (final p in diag.projectSummaries.take(8))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  p.projectName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${p.docCount} frag. · ${p.vectorCount} vec.',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (diag.projectSummaries.length > 8)
                        Text(
                          '+ ${diag.projectSummaries.length - 8} autre(s) projet(s)…',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ],
                ],
              ),
            ),

            const SizedBox(height: 14),

            // 5. Banc de test de recherche hybride en direct
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.science_outlined,
                        size: 17,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Banc de test de requête hybride',
                          style: theme.textTheme.labelLarge,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('sqlite-sandbox-query-field'),
                          controller: _testQueryController,
                          onSubmitted: (_) => _runSandboxSearch(),
                          decoration: const InputDecoration(
                            isDense: true,
                            border: OutlineInputBorder(),
                            hintText:
                                'Ex. facturation récurrente, RG-001, OAuth2…',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        key: const ValueKey('sqlite-sandbox-run-btn'),
                        onPressed: _testingSearch ? null : _runSandboxSearch,
                        icon: _testingSearch
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.search_rounded, size: 16),
                        label: const Text('Tester'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<HybridSearchMode>(
                    key: const ValueKey('sqlite-sandbox-mode-selector'),
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: const <ButtonSegment<HybridSearchMode>>[
                      ButtonSegment<HybridSearchMode>(
                        value: HybridSearchMode.hybrid,
                        label: Text('Hybride'),
                      ),
                      ButtonSegment<HybridSearchMode>(
                        value: HybridSearchMode.lexical,
                        label: Text('FTS5'),
                      ),
                      ButtonSegment<HybridSearchMode>(
                        value: HybridSearchMode.semantic,
                        label: Text('Sémantique'),
                      ),
                    ],
                    selected: <HybridSearchMode>{_testMode},
                    onSelectionChanged: (sel) {
                      if (sel.isEmpty) return;
                      setState(() => _testMode = sel.single);
                    },
                  ),
                  if (_testResponse != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      key: const ValueKey('sqlite-sandbox-summary'),
                      '${_testResponse!.hits.length} résultat(s) en ${_testResponse!.durationMs} ms '
                      '· Mode effectif : ${_testResponse!.effectiveMode.label}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (_testResponse!.hits.isEmpty)
                      Text(
                        'Aucun fragment correspondant.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      )
                    else
                      for (final hit in _testResponse!.hits)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.surface,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: scheme.outlineVariant),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      hit.code.isNotEmpty
                                          ? '${hit.code} · ${hit.title}'
                                          : hit.title,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    _MetaPill(
                                      label:
                                          '${hit.matchKind.label} · ${hit.score.round()}%',
                                      highlighted:
                                          hit.matchKind !=
                                          HybridMatchKind.lexical,
                                    ),
                                    _MetaPill(label: hit.entityKind.label),
                                  ],
                                ),
                                if (hit.snippet.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    hit.snippet,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    this.progress,
    super.key,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 138, maxWidth: 185),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 15, color: scheme.primary),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            if (progress != null) ...[
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 4,
                ),
              ),
            ],
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label,
    this.icon,
    this.highlighted = false,
  });

  final String label;
  final IconData? icon;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlighted
            ? scheme.primaryContainer.withValues(alpha: 0.65)
            : scheme.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(
              icon,
              size: 13,
              color: highlighted
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: highlighted
                  ? scheme.onPrimaryContainer
                  : scheme.onSurfaceVariant,
              fontWeight: highlighted ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
