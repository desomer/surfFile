/// Vue d'ensemble du domaine Backend ([DomainOverviewView]) : identité et KPIs,
/// audit de cohérence Design ↔ Backend, gestion des variables d'environnement
/// et secrets locaux `.local/`, et journal chronologique des imports.
library;

import 'package:material_ui/material_ui.dart';

import '../../models/backend_coherence_issue.dart';
import '../../models/backend_domain_project.dart';
import '../../models/domain_design_diff.dart';
import '../../models/domain_design_spec.dart';

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _formatDateTimeLocal(DateTime dateTime) {
  final local = dateTime.toLocal();
  return '${local.year}-${_twoDigits(local.month)}-${_twoDigits(local.day)} '
      '${_twoDigits(local.hour)}:${_twoDigits(local.minute)}';
}

({Color bg, Color fg, Color border, IconData icon}) _paletteForSeverity(
  BackendIssueSeverity severity,
  ColorScheme colors,
) {
  final isDark = colors.brightness == Brightness.dark;
  return switch (severity) {
    BackendIssueSeverity.error => (
      bg: Colors.red.withValues(alpha: isDark ? 0.22 : 0.11),
      fg: isDark ? Colors.red.shade200 : Colors.red.shade900,
      border: Colors.red.withValues(alpha: isDark ? 0.52 : 0.36),
      icon: Icons.error_outline_rounded,
    ),
    BackendIssueSeverity.warning => (
      bg: Colors.orange.withValues(alpha: isDark ? 0.22 : 0.13),
      fg: isDark ? Colors.amber.shade200 : Colors.orange.shade900,
      border: Colors.orange.withValues(alpha: isDark ? 0.50 : 0.38),
      icon: Icons.warning_amber_rounded,
    ),
    BackendIssueSeverity.info => (
      bg: Colors.blue.withValues(alpha: isDark ? 0.22 : 0.11),
      fg: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade900,
      border: Colors.blue.withValues(alpha: isDark ? 0.48 : 0.34),
      icon: Icons.info_outline_rounded,
    ),
  };
}

/// Tableau de bord principal d'un [BackendDomainProject] dans `super_backend_editor`.
class DomainOverviewView extends StatefulWidget {
  /// Crée la vue d'ensemble du domaine Backend.
  const DomainOverviewView({
    required this.project,
    required this.coherenceIssues,
    required this.collectionRowCounts,
    required this.isHttpServerRunning,
    this.httpServerBaseUri,
    this.onReimportRequested,
    this.onSelectActiveEnvironment,
    this.onSavePlainEnvOverride,
    this.onSaveLocalSecret,
    this.onNavigateToIssue,
    super.key,
  });

  /// Projet de domaine complet (spécification Design, overlay Backend, historique et secrets locaux).
  final BackendDomainProject project;

  /// Diagnostics d'alignement entre la couche Design et la surcouche Backend.
  final List<BackendCoherenceIssue> coherenceIssues;

  /// Nombre de lignes SQLite par identifiant ou nom de collection.
  final Map<String, int> collectionRowCounts;

  /// Indique si le serveur HTTP local du domaine est actuellement en écoute.
  final bool isHttpServerRunning;

  /// URI de base effective du serveur HTTP lorsqu'il est démarré.
  final Uri? httpServerBaseUri;

  /// Callback déclenchant l'ouverture du flux de ré-import Design.
  final VoidCallback? onReimportRequested;

  /// Callback de sélection de l'environnement actif dans l'overlay.
  final ValueChanged<String?>? onSelectActiveEnvironment;

  /// Callback enregistrant (`overrideValue != null`) ou supprimant (`null`) une surcharge de variable en clair.
  final void Function(String envId, String key, String? overrideValue)?
      onSavePlainEnvOverride;

  /// Callback enregistrant (`secretTestValue != null`) ou effaçant (`null`) la valeur locale `.local/` d'un secret.
  final void Function(String envId, String key, String? secretTestValue)?
      onSaveLocalSecret;

  /// Callback optionnel permettant de naviguer vers l'artefact concerné par un diagnostic.
  final ValueChanged<BackendCoherenceIssue>? onNavigateToIssue;

  @override
  State<DomainOverviewView> createState() => _DomainOverviewViewState();
}

class _DomainOverviewViewState extends State<DomainOverviewView> {
  BackendIssueSeverity? _severityFilter;
  String? _localSelectedEnvId;
  final Map<String, TextEditingController> _configControllers =
      <String, TextEditingController>{};
  final Set<String> _revealedSecretKeys = <String>{};

  String? get _effectiveEnvId {
    final envs = widget.project.designSpec.environments;
    if (envs.isEmpty) return null;
    final overlayEnv = widget.project.overlay.activeEnvironmentId;
    if (overlayEnv != null && envs.any((e) => e.id == overlayEnv)) {
      return overlayEnv;
    }
    if (_localSelectedEnvId != null &&
        envs.any((e) => e.id == _localSelectedEnvId)) {
      return _localSelectedEnvId;
    }
    return envs.first.id;
  }

  @override
  void initState() {
    super.initState();
    _syncConfigControllers(forceReset: true);
  }

  @override
  void didUpdateWidget(DomainOverviewView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final prevEnv = oldWidget.project.overlay.activeEnvironmentId;
    final nextEnv = widget.project.overlay.activeEnvironmentId;
    final domainChanged =
        oldWidget.project.domainCode != widget.project.domainCode;
    if (domainChanged) {
      _localSelectedEnvId = null;
      _revealedSecretKeys.clear();
    }
    _syncConfigControllers(
      forceReset:
          domainChanged ||
          prevEnv != nextEnv ||
          oldWidget.project.overlay.environmentVariableOverrides !=
              widget.project.overlay.environmentVariableOverrides ||
          oldWidget.project.localSecretValues !=
              widget.project.localSecretValues,
    );
  }

  @override
  void dispose() {
    for (final ctrl in _configControllers.values) {
      ctrl.dispose();
    }
    super.dispose();
  }

  String _controllerKeyFor(String envId, ImportedConfigurationSpec cfg) =>
      '$envId::${cfg.id}::${cfg.configKey}';

  String _effectiveInitialFieldValue(
    String envId,
    ImportedConfigurationSpec cfg,
  ) {
    if (cfg.isSecret) {
      return widget.project.localSecretValues[envId]?[cfg.configKey] ?? '';
    }
    final override =
        widget.project.overlay.environmentVariableOverrides[envId]?[cfg
            .configKey];
    return override ?? cfg.plainValue ?? '';
  }

  void _syncConfigControllers({required bool forceReset}) {
    final envId = _effectiveEnvId;
    if (envId == null) return;
    final activeConfigs = widget.project.designSpec.configurations.where(
      (c) => c.environmentId == envId,
    );
    final activeKeys = <String>{};
    for (final cfg in activeConfigs) {
      final key = _controllerKeyFor(envId, cfg);
      activeKeys.add(key);
      final expectedText = _effectiveInitialFieldValue(envId, cfg);
      final existing = _configControllers[key];
      if (existing == null) {
        _configControllers[key] = TextEditingController(text: expectedText);
      } else if (forceReset && existing.text != expectedText) {
        existing.text = expectedText;
      }
    }
    final staleKeys = _configControllers.keys
        .where((k) => !activeKeys.contains(k))
        .toList(growable: false);
    for (final stale in staleKeys) {
      _configControllers.remove(stale)?.dispose();
    }
  }

  void _selectEnvironment(String envId) {
    setState(() {
      _localSelectedEnvId = envId;
      _syncConfigControllers(forceReset: true);
    });
    widget.onSelectActiveEnvironment?.call(envId);
  }

  List<BackendCoherenceIssue> get _filteredIssues {
    final filter = _severityFilter;
    if (filter == null) return widget.coherenceIssues;
    return widget.coherenceIssues
        .where((i) => i.severity == filter)
        .toList(growable: false);
  }

  int get _totalSqliteRows =>
      widget.collectionRowCounts.values.fold<int>(0, (sum, v) => sum + v);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 960;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            _buildTopSummaryCard(theme, colors, constraints.maxWidth),
            const SizedBox(height: 20),
            if (isWide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 11,
                    child: _buildCoherenceAuditCard(theme, colors),
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 10,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildEnvironmentsCard(theme, colors),
                        const SizedBox(height: 20),
                        _buildImportHistoryCard(theme, colors),
                      ],
                    ),
                  ),
                ],
              )
            else ...[
              _buildCoherenceAuditCard(theme, colors),
              const SizedBox(height: 20),
              _buildEnvironmentsCard(theme, colors),
              const SizedBox(height: 20),
              _buildImportHistoryCard(theme, colors),
            ],
          ],
        );
      },
    );
  }

  Widget _buildTopSummaryCard(
    ThemeData theme,
    ColorScheme colors,
    double availableWidth,
  ) {
    final spec = widget.project.designSpec;
    final overlay = widget.project.overlay;
    final domain = spec.domain;
    final serverUrl =
        widget.httpServerBaseUri?.toString() ?? overlay.server.baseUrl;
    final sharedVoCount = spec.valueObjects.where((v) => v.isShared).length;
    final domainVoCount = spec.valueObjects.length - sharedVoCount;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 12,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: availableWidth > 320 ? availableWidth - 80 : 280,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          Icons.hub_rounded,
                          size: 22,
                          color: colors.primary,
                        ),
                        Text(
                          domain.name,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        _MetaBadge(
                          label: domain.domainCode,
                          backgroundColor: colors.surfaceContainerHighest,
                          foregroundColor: colors.onSurface,
                          monospace: true,
                        ),
                        _MetaBadge(
                          label: spec.sourceKind.label,
                          backgroundColor: colors.primaryContainer,
                          foregroundColor: colors.onPrimaryContainer,
                        ),
                        if (spec.snapshotMeta != null)
                          _MetaBadge(
                            label: spec.snapshotMeta!.label,
                            backgroundColor: colors.tertiaryContainer,
                            foregroundColor: colors.onTertiaryContainer,
                          ),
                        if (domain.techStack != null)
                          _MetaBadge(
                            label: domain.techStack!.name,
                            backgroundColor: colors.secondaryContainer,
                            foregroundColor: colors.onSecondaryContainer,
                          ),
                      ],
                    ),
                    if (domain.description.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        domain.description.trim(),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('overview-reimport-btn'),
                onPressed: widget.onReimportRequested,
                icon: const Icon(Icons.sync_rounded, size: 18),
                label: const Text('Ré-importer la spec Design'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, kpiConstraints) {
              final cols = kpiConstraints.maxWidth >= 900
                  ? 4
                  : (kpiConstraints.maxWidth >= 500 ? 2 : 1);
              final spacing = 12.0;
              final tileWidth =
                  (kpiConstraints.maxWidth - spacing * (cols - 1)) / cols;

              final tiles = <Widget>[
                _KpiStatTile(
                  width: tileWidth,
                  icon: Icons.storage_rounded,
                  title: 'Modèles & Collections',
                  primaryValue:
                      '${spec.models.length} modèles · ${overlay.collections.length} collections',
                  subtitle: '$_totalSqliteRows lignes SQLite persistées',
                  accentColor: colors.primary,
                ),
                _KpiStatTile(
                  width: tileWidth,
                  icon: Icons.diamond_outlined,
                  title: 'Value Objects',
                  primaryValue: '${spec.valueObjects.length} Value Objects',
                  subtitle:
                      '$domainVoCount Domaine · $sharedVoCount Shared Kernel',
                  accentColor: colors.tertiary,
                ),
                _KpiStatTile(
                  width: tileWidth,
                  icon: Icons.bolt_rounded,
                  title: 'Use Cases & Sagas',
                  primaryValue:
                      '${spec.useCases.length} Use Cases · ${spec.sagas.length} Sagas',
                  subtitle:
                      '${overlay.endpoints.length} endpoints HTTP configurés',
                  accentColor: colors.secondary,
                ),
                _KpiStatTile(
                  width: tileWidth,
                  icon: widget.isHttpServerRunning
                      ? Icons.podcasts_rounded
                      : Icons.portable_wifi_off_rounded,
                  title: 'Serveur HTTP local',
                  primaryValue: widget.isHttpServerRunning
                      ? 'En écoute'
                      : 'Arrêté',
                  subtitle: serverUrl,
                  accentColor: widget.isHttpServerRunning
                      ? Colors.teal
                      : colors.outline,
                  monospaceSubtitle: true,
                ),
              ];

              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: tiles,
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCoherenceAuditCard(ThemeData theme, ColorScheme colors) {
    final allIssues = widget.coherenceIssues;
    final errorsCount = allIssues.where((i) => i.isError).length;
    final warningsCount = allIssues.where((i) => i.isWarning).length;
    final infosCount = allIssues.where((i) => i.isInfo).length;
    final visibleIssues = _filteredIssues;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.fact_check_outlined, color: colors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Audit de cohérence Design ↔ Backend',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              _MetaBadge(
                label: '${allIssues.length}',
                backgroundColor: allIssues.isEmpty
                    ? Colors.teal.withValues(alpha: 0.16)
                    : colors.surfaceContainerHighest,
                foregroundColor: allIssues.isEmpty
                    ? Colors.teal
                    : colors.onSurfaceVariant,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              ChoiceChip(
                key: const ValueKey('overview-issue-filter-all'),
                label: Text('Tous (${allIssues.length})'),
                selected: _severityFilter == null,
                onSelected: (_) => setState(() => _severityFilter = null),
              ),
              ChoiceChip(
                key: const ValueKey('overview-issue-filter-error'),
                label: Text('Erreurs ($errorsCount)'),
                selected: _severityFilter == BackendIssueSeverity.error,
                onSelected: (_) => setState(() {
                  _severityFilter = _severityFilter == BackendIssueSeverity.error
                      ? null
                      : BackendIssueSeverity.error;
                }),
              ),
              ChoiceChip(
                key: const ValueKey('overview-issue-filter-warning'),
                label: Text('Avertissements ($warningsCount)'),
                selected: _severityFilter == BackendIssueSeverity.warning,
                onSelected: (_) => setState(() {
                  _severityFilter =
                      _severityFilter == BackendIssueSeverity.warning
                      ? null
                      : BackendIssueSeverity.warning;
                }),
              ),
              ChoiceChip(
                key: const ValueKey('overview-issue-filter-info'),
                label: Text('Infos ($infosCount)'),
                selected: _severityFilter == BackendIssueSeverity.info,
                onSelected: (_) => setState(() {
                  _severityFilter = _severityFilter == BackendIssueSeverity.info
                      ? null
                      : BackendIssueSeverity.info;
                }),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (visibleIssues.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.check_circle_outline_rounded,
                    color: Colors.teal,
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      allIssues.isEmpty
                          ? 'Aucune anomalie détectée — la surcouche Backend est alignée avec le Design.'
                          : 'Aucun diagnostic pour le filtre de gravité sélectionné.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < visibleIssues.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _buildCoherenceIssueTile(theme, colors, visibleIssues[i]),
            ],
        ],
      ),
    );
  }

  Widget _buildCoherenceIssueTile(
    ThemeData theme,
    ColorScheme colors,
    BackendCoherenceIssue issue,
  ) {
    final palette = _paletteForSeverity(issue.severity, colors);

    return Container(
      key: ValueKey('overview-issue-card-${issue.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: palette.bg,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: palette.border),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(palette.icon, size: 14, color: palette.fg),
                    const SizedBox(width: 4),
                    Text(
                      issue.severity.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: palette.fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              _MetaBadge(
                label: issue.category.label,
                backgroundColor: colors.secondaryContainer,
                foregroundColor: colors.onSecondaryContainer,
              ),
              if (issue.targetId != null && issue.targetId!.trim().isNotEmpty)
                _MetaBadge(
                  label: issue.targetId!,
                  backgroundColor: colors.surfaceContainerHighest,
                  foregroundColor: colors.onSurfaceVariant,
                  monospace: true,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            issue.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            issue.message,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (issue.suggestion != null &&
              issue.suggestion!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.lightbulb_outline_rounded,
                    size: 16,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      issue.suggestion!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (widget.onNavigateToIssue != null) ...[
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                key: ValueKey('overview-issue-navigate-${issue.id}'),
                onPressed: () => widget.onNavigateToIssue!(issue),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Inspecter la cible'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEnvironmentsCard(ThemeData theme, ColorScheme colors) {
    final envs = widget.project.designSpec.environments;
    final activeEnvId = _effectiveEnvId;
    final activeConfigs = activeEnvId == null
        ? const <ImportedConfigurationSpec>[]
        : widget.project.designSpec.configurations
              .where((c) => c.environmentId == activeEnvId)
              .toList(growable: false);

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.tune_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Environnements & Variables locales',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Les secrets de test et surcharges locales restent confinés sous .local/ et ne modifient pas la couche Design.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (envs.isEmpty)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Text(
                'Aucun environnement logique déclaré dans la spécification Design.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final env in envs)
                  ChoiceChip(
                    key: ValueKey('overview-env-chip-${env.id}'),
                    label: Text('${env.name} (${env.environmentCode})'),
                    selected: env.id == activeEnvId,
                    onSelected: (_) => _selectEnvironment(env.id),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (activeConfigs.isEmpty)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Text(
                  'Aucune variable ou clé secrète déclarée pour cet environnement.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (var i = 0; i < activeConfigs.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _buildConfigurationRow(
                  theme: theme,
                  colors: colors,
                  envId: activeEnvId!,
                  cfg: activeConfigs[i],
                ),
              ],
          ],
        ],
      ),
    );
  }

  Widget _buildConfigurationRow({
    required ThemeData theme,
    required ColorScheme colors,
    required String envId,
    required ImportedConfigurationSpec cfg,
  }) {
    final ctrlKey = _controllerKeyFor(envId, cfg);
    final controller = _configControllers.putIfAbsent(
      ctrlKey,
      () => TextEditingController(
        text: _effectiveInitialFieldValue(envId, cfg),
      ),
    );

    final plainOverride =
        widget.project.overlay.environmentVariableOverrides[envId]?[cfg
            .configKey];
    final localSecret =
        widget.project.localSecretValues[envId]?[cfg.configKey];
    final hasLocalValue = cfg.isSecret
        ? (localSecret != null && localSecret.isNotEmpty)
        : (plainOverride != null);

    final isDark = colors.brightness == Brightness.dark;
    final localBadgeBg = Colors.teal.withValues(alpha: isDark ? 0.22 : 0.12);
    final localBadgeFg = isDark ? Colors.teal.shade200 : Colors.teal.shade900;
    final isRevealed = _revealedSecretKeys.contains(ctrlKey);

    return Container(
      key: ValueKey('overview-config-row-${cfg.configKey}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(
                cfg.isSecret ? Icons.vpn_key_outlined : Icons.code_rounded,
                size: 16,
                color: cfg.isSecret ? colors.tertiary : colors.primary,
              ),
              Text(
                cfg.configKey,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                ),
              ),
              _MetaBadge(
                label: hasLocalValue ? 'LOCAL (.local)' : 'DESIGN',
                backgroundColor: hasLocalValue
                    ? localBadgeBg
                    : colors.secondaryContainer,
                foregroundColor: hasLocalValue
                    ? localBadgeFg
                    : colors.onSecondaryContainer,
              ),
              if (cfg.isSecret)
                _MetaBadge(
                  label: 'SECRET',
                  backgroundColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                ),
              if (cfg.microserviceId != null)
                _MetaBadge(
                  label: cfg.microserviceId!,
                  backgroundColor: colors.surfaceContainerHighest,
                  foregroundColor: colors.onSurfaceVariant,
                  monospace: true,
                ),
            ],
          ),
          if (cfg.description.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              cfg.description.trim(),
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: ValueKey(
                    cfg.isSecret
                        ? 'overview-secret-input-${cfg.configKey}'
                        : 'overview-plain-input-${cfg.configKey}',
                  ),
                  controller: controller,
                  obscureText: cfg.isSecret && !isRevealed,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    border: const OutlineInputBorder(),
                    hintText: cfg.isSecret
                        ? 'Valeur locale de test (.local/)'
                        : (cfg.plainValue ?? 'Valeur de surcharge locale'),
                    suffixIcon: cfg.isSecret
                        ? IconButton(
                            key: ValueKey(
                              'overview-toggle-secret-${cfg.configKey}',
                            ),
                            tooltip: isRevealed
                                ? 'Masquer le secret'
                                : 'Afficher le secret',
                            icon: Icon(
                              isRevealed
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 18,
                            ),
                            onPressed: () => setState(() {
                              if (isRevealed) {
                                _revealedSecretKeys.remove(ctrlKey);
                              } else {
                                _revealedSecretKeys.add(ctrlKey);
                              }
                            }),
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                key: ValueKey(
                  cfg.isSecret
                      ? 'overview-save-secret-${cfg.configKey}'
                      : 'overview-save-plain-${cfg.configKey}',
                ),
                tooltip: 'Enregistrer la valeur locale',
                onPressed: cfg.isSecret
                    ? (widget.onSaveLocalSecret == null
                          ? null
                          : () {
                              final val = controller.text.trim();
                              widget.onSaveLocalSecret!(
                                envId,
                                cfg.configKey,
                                val.isEmpty ? null : val,
                              );
                            })
                    : (widget.onSavePlainEnvOverride == null
                          ? null
                          : () {
                              final val = controller.text;
                              widget.onSavePlainEnvOverride!(
                                envId,
                                cfg.configKey,
                                val,
                              );
                            }),
                icon: const Icon(Icons.check_rounded, size: 18),
              ),
              if (hasLocalValue) ...[
                const SizedBox(width: 4),
                IconButton(
                  key: ValueKey(
                    cfg.isSecret
                        ? 'overview-clear-secret-${cfg.configKey}'
                        : 'overview-reset-plain-${cfg.configKey}',
                  ),
                  tooltip: cfg.isSecret
                      ? 'Effacer le secret local'
                      : 'Restaurer la valeur Design (${cfg.plainValue ?? ''})',
                  onPressed: cfg.isSecret
                      ? (widget.onSaveLocalSecret == null
                            ? null
                            : () {
                                controller.clear();
                                widget.onSaveLocalSecret!(
                                  envId,
                                  cfg.configKey,
                                  null,
                                );
                              })
                      : (widget.onSavePlainEnvOverride == null
                            ? null
                            : () {
                                controller.text = cfg.plainValue ?? '';
                                widget.onSavePlainEnvOverride!(
                                  envId,
                                  cfg.configKey,
                                  null,
                                );
                              }),
                  icon: const Icon(Icons.restart_alt_rounded, size: 18),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildImportHistoryCard(ThemeData theme, ColorScheme colors) {
    final reversedHistory = List<DomainImportHistoryRecord>.of(
      widget.project.importHistory.reversed,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.history_rounded, color: colors.primary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Historique des imports (${reversedHistory.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (reversedHistory.isEmpty)
            Text(
              'Aucun événement enregistré dans l’historique d’imports.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            for (var i = 0; i < reversedHistory.length; i++) ...[
              if (i > 0) const SizedBox(height: 10),
              _buildHistoryRecordTile(theme, colors, reversedHistory[i]),
            ],
        ],
      ),
    );
  }

  Widget _buildHistoryRecordTile(
    ThemeData theme,
    ColorScheme colors,
    DomainImportHistoryRecord record,
  ) => Container(
    key: ValueKey('overview-history-record-${record.id}'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: colors.surface,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: colors.outlineVariant),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(
              Icons.schedule_rounded,
              size: 15,
              color: colors.onSurfaceVariant,
            ),
            Text(
              _formatDateTimeLocal(record.importedAt),
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            _MetaBadge(
              label: record.sourceKind.label,
              backgroundColor: colors.primaryContainer,
              foregroundColor: colors.onPrimaryContainer,
            ),
            if (record.snapshotIteration != null)
              _MetaBadge(
                label: 'Itération ${record.snapshotIteration}',
                backgroundColor: colors.tertiaryContainer,
                foregroundColor: colors.onTertiaryContainer,
              ),
            _MetaBadge(
              label:
                  '+${record.addedCount} / ~${record.modifiedCount} / -${record.removedCount}',
              backgroundColor: colors.surfaceContainerHighest,
              foregroundColor: colors.onSurface,
              monospace: true,
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          record.sourceLabel,
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily: 'monospace',
            color: colors.onSurfaceVariant,
          ),
        ),
        if (record.notes.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            record.notes.trim(),
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
            ),
          ),
        ],
      ],
    ),
  );
}

class _KpiStatTile extends StatelessWidget {
  const _KpiStatTile({
    required this.width,
    required this.icon,
    required this.title,
    required this.primaryValue,
    required this.subtitle,
    required this.accentColor,
    this.monospaceSubtitle = false,
  });

  final double width;
  final IconData icon;
  final String title;
  final String primaryValue;
  final String subtitle;
  final Color accentColor;
  final bool monospaceSubtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SizedBox(
      width: width,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 18, color: accentColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              primaryValue,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontFamily: monospaceSubtitle ? 'monospace' : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.monospace = false,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool monospace;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: foregroundColor,
        fontWeight: FontWeight.w600,
        fontFamily: monospace ? 'monospace' : null,
      ),
    ),
  );
}
