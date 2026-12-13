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
    this.initiallyExpanded = false,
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

  /// Indique si la carte est dépliée par défaut (réduite par défaut).
  final bool initiallyExpanded;

  /// Préfixe utilisé pour les [ValueKey] de test.
  final String keyPrefix;

  @override
  State<LexiconUsageSummaryCard> createState() =>
      _LexiconUsageSummaryCardState();
}

class _LexiconUsageSummaryCardState extends State<LexiconUsageSummaryCard> {
  late bool _isExpanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final summary = widget.summary;
    final expanded = _isExpanded && !summary.isEmpty;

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
                : () => setState(() => _isExpanded = !expanded),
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
///
/// Lorsque l'arbre d'usage dépasse les seuils de compacité
/// ([autoCollapseFeatureThreshold] / [autoCollapseRuleThreshold]), le détail
/// est replié par défaut afin de préserver la fluidité d'affichage.
class LexiconTermUsageSection extends StatefulWidget {
  /// Crée une section d'utilisation pour un terme.
  const LexiconTermUsageSection({
    required this.usage,
    this.isLight = false,
    this.isExpert = false,
    this.initiallyExpanded,
    this.keyPrefix = 'lexicon-term',
    super.key,
  });

  /// Nombre maximal de features au-delà duquel le détail est replié par défaut.
  static const int autoCollapseFeatureThreshold = 3;

  /// Nombre maximal de RG au-delà duquel le détail est replié par défaut.
  static const int autoCollapseRuleThreshold = 8;

  /// Rapport d'utilisation du terme.
  final LexiconTermUsage usage;

  /// Mode Light : n'affiche que la ligne synthétique de compteurs.
  final bool isLight;

  /// Mode Expert : affiche les sources exactes sur chaque RG.
  final bool isExpert;

  /// Force l'état initial déplié/replié (si `null`, replié automatiquement au-delà des seuils).
  final bool? initiallyExpanded;

  /// Préfixe utilisé pour les [ValueKey].
  final String keyPrefix;

  @override
  State<LexiconTermUsageSection> createState() =>
      _LexiconTermUsageSectionState();
}

class _LexiconTermUsageSectionState extends State<LexiconTermUsageSection> {
  late bool _isExpanded = _defaultExpandedFor(widget);

  static bool _defaultExpandedFor(LexiconTermUsageSection w) {
    if (w.initiallyExpanded != null) return w.initiallyExpanded!;
    return w.usage.featuresCount <=
            LexiconTermUsageSection.autoCollapseFeatureThreshold &&
        w.usage.rulesCount <= LexiconTermUsageSection.autoCollapseRuleThreshold;
  }

  @override
  void didUpdateWidget(LexiconTermUsageSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.usage.termId != widget.usage.termId) {
      _isExpanded = _defaultExpandedFor(widget);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final usage = widget.usage;
    final hasDetailedTree =
        usage.projects.any((p) => p.features.isNotEmpty) ||
        usage.projectsCount > 1;
    final showTreeToggle = !widget.isLight && hasDetailedTree;

    return Container(
      key: ValueKey('${widget.keyPrefix}-usage-${usage.termId}'),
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
                if (showTreeToggle)
                  InkWell(
                    key: ValueKey(
                      '${widget.keyPrefix}-usage-toggle-${usage.termId}',
                    ),
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => _isExpanded = !_isExpanded),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _isExpanded ? 'Masquer' : 'Voir le détail',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            _isExpanded
                                ? Icons.expand_less_rounded
                                : Icons.expand_more_rounded,
                            size: 14,
                            color: colors.primary,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ],
          ),
          if (showTreeToggle && _isExpanded) ...[
            const SizedBox(height: 8),
            _ProjectsUsageTree(
              projects: usage.projects,
              keyPrefix: '${widget.keyPrefix}-${usage.termId}',
              isExpert: widget.isExpert,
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < projects.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _ProjectUsageBlock(
            project: projects[i],
            keyPrefix: keyPrefix,
            isExpert: isExpert,
          ),
        ],
      ],
    );
  }
}

class _ProjectUsageBlock extends StatefulWidget {
  const _ProjectUsageBlock({
    required this.project,
    required this.keyPrefix,
    required this.isExpert,
  });

  static const int _initialFeatureLimit = 5;
  static const int _initialRuleLimit = 8;

  final LexiconProjectUsage project;
  final String keyPrefix;
  final bool isExpert;

  @override
  State<_ProjectUsageBlock> createState() => _ProjectUsageBlockState();
}

class _ProjectUsageBlockState extends State<_ProjectUsageBlock> {
  bool _showAllFeatures = false;
  final Set<String> _expandedRuleFeatureIds = <String>{};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = widget.project;
    final keyPrefix = widget.keyPrefix;
    final isExpert = widget.isExpert;

    final lexiconBadgeLabel = switch (project.lexiconMatchKind) {
      CompanyGlossaryMatchKind.forbidden => 'Terme proscrit dans le lexique',
      CompanyGlossaryMatchKind.synonym => 'Synonyme dans le lexique',
      CompanyGlossaryMatchKind.exact || null => 'Dans le lexique',
    };
    final isForbidden =
        project.lexiconMatchKind == CompanyGlossaryMatchKind.forbidden;

    final totalFeatures = project.features.length;
    final visibleFeatures =
        _showAllFeatures ||
            totalFeatures <= _ProjectUsageBlock._initialFeatureLimit
        ? project.features
        : project.features
              .take(_ProjectUsageBlock._initialFeatureLimit)
              .toList();
    final hiddenFeaturesCount = totalFeatures - visibleFeatures.length;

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
        for (final feature in visibleFeatures) ...[
          _buildFeatureItem(
            theme: theme,
            colors: colors,
            project: project,
            feature: feature,
            keyPrefix: keyPrefix,
            isExpert: isExpert,
          ),
        ],
        if (hiddenFeaturesCount > 0)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 6),
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => setState(() => _showAllFeatures = true),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: Text(
                  '+ $hiddenFeaturesCount autre${hiddenFeaturesCount > 1 ? 's' : ''} feature${hiddenFeaturesCount > 1 ? 's' : ''}…',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildFeatureItem({
    required ThemeData theme,
    required ColorScheme colors,
    required LexiconProjectUsage project,
    required LexiconFeatureUsage feature,
    required String keyPrefix,
    required bool isExpert,
  }) {
    final rulesExpanded = _expandedRuleFeatureIds.contains(feature.featureId);
    final totalRules = feature.rules.length;
    final visibleRules =
        rulesExpanded || totalRules <= _ProjectUsageBlock._initialRuleLimit
        ? feature.rules
        : feature.rules.take(_ProjectUsageBlock._initialRuleLimit).toList();
    final hiddenRulesCount = totalRules - visibleRules.length;

    return Padding(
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
                  for (final rule in visibleRules)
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
                              ? colors.tertiaryContainer.withValues(alpha: 0.65)
                              : colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: 0.6),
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
                                style: theme.textTheme.labelSmall?.copyWith(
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
                  if (hiddenRulesCount > 0)
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () => setState(
                        () => _expandedRuleFeatureIds.add(feature.featureId),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: colors.primaryContainer.withValues(alpha: 0.5),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '+$hiddenRulesCount RG…',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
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
