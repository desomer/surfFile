/// Widgets réutilisables affichant la traçabilité d'utilisation d'un lexique
/// ou d'un terme dans les projets, features et règles de gestion (`RG`)
/// ([LexiconUsageSummaryCard], [LexiconTermUsageSection]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/company_glossary.dart';
import '../../services/lexicon_usage_analyzer.dart';

/// Carte synthétique et dépliable listant les projets, features et règles de
/// gestion (`RG`) qui utilisent le lexique courant.
class LexiconUsageSummaryCard extends StatefulWidget {
  /// Crée une carte de synthèse d'utilisation du lexique.
  const LexiconUsageSummaryCard({
    required this.summary,
    required this.title,
    required this.emptyMessage,
    this.isLoading = false,
    this.isExpert = false,
    this.keyPrefix = 'lexicon',
    super.key,
  });

  /// Synthèse consolidée calculée par [LexiconUsageAnalyzer].
  final LexiconUsageSummary summary;

  /// Titre affiché dans l'en-tête de la carte.
  final String title;

  /// Message affiché lorsqu'aucune utilisation n'est recensée.
  final String emptyMessage;

  /// Indique si les autres projets du workspace sont en cours de chargement.
  final bool isLoading;

  /// Active les détails complémentaires (sources exactes sur chaque RG).
  final bool isExpert;

  /// Préfixe utilisé pour les [ValueKey] de test.
  final String keyPrefix;

  @override
  State<LexiconUsageSummaryCard> createState() =>
      _LexiconUsageSummaryCardState();
}

class _LexiconUsageSummaryCardState extends State<LexiconUsageSummaryCard> {
  bool? _userExpanded;

  bool get _isExpanded {
    if (_userExpanded != null) return _userExpanded!;
    return !widget.summary.isEmpty &&
        widget.summary.projectsCount <= 4 &&
        widget.summary.featuresCount <= 10;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final summary = widget.summary;
    final expanded = _isExpanded;

    return Card(
      key: ValueKey('${widget.keyPrefix}-usage-summary'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('${widget.keyPrefix}-usage-summary-toggle'),
            borderRadius: BorderRadius.circular(12),
            onTap: summary.isEmpty
                ? null
                : () => setState(() => _userExpanded = !expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.account_tree_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          widget.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        _UsageCountBadge(
                          icon: Icons.folder_outlined,
                          label:
                              '${summary.projectsCount} projet${summary.projectsCount > 1 ? 's' : ''} / évolution${summary.projectsCount > 1 ? 's' : ''}',
                        ),
                        _UsageCountBadge(
                          icon: Icons.extension_outlined,
                          label:
                              '${summary.featuresCount} feature${summary.featuresCount > 1 ? 's' : ''}',
                        ),
                        _UsageCountBadge(
                          icon: Icons.rule_rounded,
                          label: '${summary.rulesCount} RG',
                        ),
                        if (widget.isLoading)
                          _InlineTag(
                            label: 'Chargement…',
                            backgroundColor: colors.surfaceContainerHighest,
                            foregroundColor: colors.onSurfaceVariant,
                          ),
                      ],
                    ),
                  ),
                  if (!summary.isEmpty)
                    Icon(
                      expanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                ],
              ),
            ),
          ),
          if (summary.isEmpty && !widget.isLoading)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Text(
                widget.emptyMessage,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else if (expanded && !summary.isEmpty) ...[
            Divider(height: 1, color: colors.outlineVariant),
            Padding(
              padding: const EdgeInsets.all(12),
              child: _ProjectsUsageTree(
                projects: summary.projects,
                keyPrefix: '${widget.keyPrefix}-summary',
                isExpert: widget.isExpert,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Section affichée sur la carte d'un terme pour lister les projets, features
/// et règles de gestion (`RG`) qui utilisent ce terme.
class LexiconTermUsageSection extends StatelessWidget {
  /// Crée une section d'utilisation pour un terme.
  const LexiconTermUsageSection({
    required this.usage,
    this.isLight = false,
    this.isExpert = false,
    this.keyPrefix = 'lexicon-term',
    super.key,
  });

  /// Rapport d'utilisation du terme.
  final LexiconTermUsage usage;

  /// Mode Light : n'affiche que la ligne synthétique de compteurs.
  final bool isLight;

  /// Mode Expert : affiche les sources exactes sur chaque RG.
  final bool isExpert;

  /// Préfixe utilisé pour les [ValueKey].
  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasDetailedTree =
        usage.projects.any((p) => p.features.isNotEmpty) ||
        usage.projectsCount > 1;

    return Container(
      key: ValueKey('$keyPrefix-usage-${usage.termId}'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.link_rounded,
                    size: 14,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Utilisé par :',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              if (usage.isEmpty)
                Text(
                  'Aucun projet / évolution, feature ou RG identifié',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else ...[
                _UsageCountBadge(
                  icon: Icons.folder_outlined,
                  label:
                      '${usage.projectsCount} projet${usage.projectsCount > 1 ? 's' : ''} / évolution${usage.projectsCount > 1 ? 's' : ''}',
                ),
                _UsageCountBadge(
                  icon: Icons.extension_outlined,
                  label:
                      '${usage.featuresCount} feature${usage.featuresCount > 1 ? 's' : ''}',
                ),
                _UsageCountBadge(
                  icon: Icons.rule_rounded,
                  label: '${usage.rulesCount} RG',
                ),
                if (!hasDetailedTree && usage.projects.length == 1)
                  _InlineTag(
                    label: usage.projects.first.projectName,
                    backgroundColor: colors.secondaryContainer,
                    foregroundColor: colors.onSecondaryContainer,
                  ),
              ],
            ],
          ),
          if (!isLight && hasDetailedTree) ...[
            const SizedBox(height: 8),
            _ProjectsUsageTree(
              projects: usage.projects,
              keyPrefix: '$keyPrefix-${usage.termId}',
              isExpert: isExpert,
            ),
          ],
        ],
      ),
    );
  }
}

class _ProjectsUsageTree extends StatelessWidget {
  const _ProjectsUsageTree({
    required this.projects,
    required this.keyPrefix,
    required this.isExpert,
  });

  final List<LexiconProjectUsage> projects;
  final String keyPrefix;
  final bool isExpert;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < projects.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _buildProjectBlock(context, theme, colors, projects[i]),
        ],
      ],
    );
  }

  Widget _buildProjectBlock(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    LexiconProjectUsage project,
  ) {
    final lexiconBadgeLabel = switch (project.lexiconMatchKind) {
      CompanyGlossaryMatchKind.forbidden => 'Terme proscrit dans le lexique',
      CompanyGlossaryMatchKind.synonym => 'Synonyme dans le lexique',
      CompanyGlossaryMatchKind.exact || null => 'Dans le lexique',
    };
    final isForbidden =
        project.lexiconMatchKind == CompanyGlossaryMatchKind.forbidden;

    return Column(
      key: ValueKey('$keyPrefix-project-${project.projectId}'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.folder_outlined, size: 15, color: colors.primary),
            Text(
              project.projectName,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (project.isActiveProject)
              _InlineTag(
                label: 'Projet / Évolution actif',
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
              ),
            if (project.inProjectLexicon)
              _InlineTag(
                label: lexiconBadgeLabel,
                backgroundColor: isForbidden
                    ? colors.errorContainer
                    : colors.secondaryContainer,
                foregroundColor: isForbidden
                    ? colors.onErrorContainer
                    : colors.onSecondaryContainer,
              ),
          ],
        ),
        if (project.features.isEmpty && project.inProjectLexicon)
          Padding(
            padding: const EdgeInsets.only(left: 20, top: 3),
            child: Text(
              'Présent dans le lexique du projet / évolution (aucune feature ni RG détectée).',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        for (final feature in project.features) ...[
          Padding(
            key: ValueKey(
              '$keyPrefix-project-${project.projectId}-feature-${feature.featureId}',
            ),
            padding: const EdgeInsets.only(left: 16, top: 5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      Icons.extension_outlined,
                      size: 14,
                      color: colors.onSurfaceVariant,
                    ),
                    Text(
                      feature.displayLabel,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (feature.isArchived)
                      _InlineTag(
                        label: 'Archivée',
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurfaceVariant,
                      ),
                    if (feature.artifactSources.isNotEmpty)
                      Text(
                        '(${feature.artifactSources.join(', ')})',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                if (feature.rules.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 20, top: 4),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final rule in feature.rules)
                          Tooltip(
                            message: rule.matchSources.isEmpty
                                ? rule.displayLabel
                                : '${rule.displayLabel}\nDétecté dans : ${rule.matchSources.join(', ')}',
                            child: Container(
                              key: ValueKey(
                                '$keyPrefix-project-${project.projectId}-feature-${feature.featureId}-rg-${rule.ruleId}',
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: rule.active
                                    ? colors.tertiaryContainer.withValues(
                                        alpha: 0.65,
                                      )
                                    : colors.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: colors.outlineVariant.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.rule_rounded,
                                    size: 12,
                                    color: rule.active
                                        ? colors.onTertiaryContainer
                                        : colors.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      isExpert && rule.matchSources.isNotEmpty
                                          ? '${rule.displayLabel} [${rule.matchSources.join(', ')}]'
                                          : rule.displayLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: rule.active
                                                ? colors.onTertiaryContainer
                                                : colors.onSurfaceVariant,
                                            fontWeight: FontWeight.w600,
                                            decoration: rule.active
                                                ? null
                                                : TextDecoration.lineThrough,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _UsageCountBadge extends StatelessWidget {
  const _UsageCountBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: colors.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineTag extends StatelessWidget {
  const _InlineTag({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foregroundColor,
          fontWeight: FontWeight.w600,
          fontSize: 10.5,
        ),
      ),
    );
  }
}
