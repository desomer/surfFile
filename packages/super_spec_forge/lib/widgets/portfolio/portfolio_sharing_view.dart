/// Étape 3 « Partages » de la page Initiatives & Features : objets métiers
/// communs à plusieurs features ([PortfolioSharingView]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_project.dart';
import '../../models/spec_initiative.dart';
import '../../services/cross_feature_object_analyzer.dart';

/// Liste les objets partagés du projet, ceux à réconcilier en premier.
class PortfolioSharingView extends StatefulWidget {
  /// Crée la vue ; [summary] est `null` pendant l'analyse.
  const PortfolioSharingView({
    required this.project,
    required this.summary,
    required this.featureId,
    required this.onFeatureChanged,
    required this.onOpenObjects,
    super.key,
  });

  /// Projet affiché.
  final SpecForgeProject project;

  /// Analyse des objets entre features.
  final PortfolioCrossObjectSummary? summary;

  /// Feature filtrée, ou `null` pour tout le projet.
  final String? featureId;

  /// Change la feature filtrée.
  final ValueChanged<String?> onFeatureChanged;

  /// Ouvre les objets métiers d'une feature ; `null` pendant une réponse IA.
  final ValueChanged<SpecFeatureSpec>? onOpenObjects;

  @override
  State<PortfolioSharingView> createState() => _PortfolioSharingViewState();
}

class _PortfolioSharingViewState extends State<PortfolioSharingView> {
  final _expanded = <String>{};
  bool _onlyToReconcile = false;

  @override
  Widget build(BuildContext context) {
    if (widget.project.totalFeatureCount <= 1) {
      return const Center(
        key: ValueKey('portfolio-sharing-view'),
        child: Text('Il faut au moins deux features pour partager des objets.'),
      );
    }
    final summary = widget.summary;
    if (summary == null) {
      return const Center(
        key: ValueKey('portfolio-sharing-view'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Analyse des partages en cours…'),
          ],
        ),
      );
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final featureId = widget.featureId;
    final groups = SharedObjectGroup.fromSummary(widget.project, summary)
        .where(
          (group) => featureId == null || group.featureIds.contains(featureId),
        )
        .toList(growable: false);
    final toReconcile = groups.where((group) => group.needsReview).length;
    final shown = _onlyToReconcile
        ? groups.where((group) => group.needsReview)
        : groups;

    return SingleChildScrollView(
      key: const ValueKey('portfolio-sharing-view'),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 24,
            runSpacing: 16,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    groups.length == 1
                        ? '1 objet partagé'
                        : '${groups.length} objets partagés',
                    key: const ValueKey('portfolio-sharing-title'),
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    toReconcile == 0
                        ? 'Toutes les versions sont identiques, sans impact signalé.'
                        : '$toReconcile à vérifier',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (toReconcile > 0 || _onlyToReconcile)
                    FilterChip(
                      key: const ValueKey('portfolio-sharing-only-review'),
                      label: const Text('À vérifier'),
                      selected: _onlyToReconcile,
                      onSelected: (value) =>
                          setState(() => _onlyToReconcile = value),
                    ),
                  SizedBox(
                    width: 340,
                    child: DropdownButtonFormField<String?>(
                      key: ValueKey('portfolio-sharing-feature-$featureId'),
                      initialValue: featureId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Feature',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          child: Text('Toutes les features'),
                        ),
                        for (final feature in widget.project.allFeatures)
                          DropdownMenuItem<String?>(
                            value: feature.id,
                            child: Text(
                              feature.displayLabel,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: widget.onFeatureChanged,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (shown.isEmpty)
            Text(
              _onlyToReconcile
                  ? 'Aucun objet à vérifier.'
                  : 'Aucun objet partagé sur cette portée.',
            ),
          for (final group in shown) _buildGroup(theme, group),
        ],
      ),
    );
  }

  Widget _buildGroup(ThemeData theme, SharedObjectGroup group) {
    final colors = theme.colorScheme;
    final isExpanded = _expanded.contains(group.key);
    final features = group.featureIds
        .map(widget.project.featureById)
        .nonNulls
        .toList(growable: false);
    final (label, background, foreground) = switch (group.divergence) {
      CrossFeatureDivergenceKind.identical => (
        'Identique',
        colors.surfaceContainerHighest,
        colors.onSurfaceVariant,
      ),
      CrossFeatureDivergenceKind.additive ||
      CrossFeatureDivergenceKind.behindSibling => (
        'Versions différentes',
        colors.tertiaryContainer,
        colors.onTertiaryContainer,
      ),
      CrossFeatureDivergenceKind.breaking => (
        'Divergence cassante',
        colors.errorContainer,
        colors.onErrorContainer,
      ),
    };
    final technicalName = group.technicalName;
    return Card(
      key: ValueKey('shared-object-${group.key}'),
      margin: const EdgeInsets.only(bottom: 10),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() {
          if (!_expanded.remove(group.key)) _expanded.add(group.key);
        }),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              group.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (technicalName.isNotEmpty &&
                                technicalName != group.name)
                              Text(
                                technicalName,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          features.map(_shortLabel).join(', '),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (group.impacts.isNotEmpty) ...[
                    _Pill(
                      label: group.impacts.length == 1
                          ? '1 impact'
                          : '${group.impacts.length} impacts',
                      background: colors.errorContainer,
                      foreground: colors.onErrorContainer,
                    ),
                    const SizedBox(width: 6),
                  ],
                  _Pill(
                    label: label,
                    background: background,
                    foreground: foreground,
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    isExpanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
              if (isExpanded) ..._buildDetails(theme, group, features),
            ],
          ),
        ),
      ),
    );
  }

  static String _shortLabel(SpecFeatureSpec feature) =>
      feature.code.trim().isEmpty ? feature.name : feature.code.trim();

  List<Widget> _buildDetails(
    ThemeData theme,
    SharedObjectGroup group,
    List<SpecFeatureSpec> features,
  ) {
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final open = widget.onOpenObjects;
    return <Widget>[
      const Divider(height: 24),
      for (final (index, feature) in features.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(feature.displayLabel),
                    Text(
                      index == 0
                          ? 'Version de référence pour cette comparaison'
                          : _differences(group, features.first, feature),
                      style: muted,
                    ),
                  ],
                ),
              ),
              TextButton(
                key: ValueKey('shared-open-${group.key}-${feature.id}'),
                onPressed: open == null ? null : () => open(feature),
                child: const Text('Ouvrir ses objets'),
              ),
            ],
          ),
        ),
      if (group.impacts.isNotEmpty) ...[
        Text(
          'Impacts signalés',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 4),
        for (final impact in group.impacts)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              '${impact.featureCode} · ${impact.artifactRef} : ${impact.summary}',
              style: muted,
            ),
          ),
      ],
    ];
  }

  static String _differences(
    SharedObjectGroup group,
    SpecFeatureSpec reference,
    SpecFeatureSpec feature,
  ) {
    final links = group.linksBetween(feature.id, reference.id);
    final differences = <String>[
      for (final link in links) ...link.differenceSummaries,
    ];
    if (differences.isNotEmpty) return differences.join('\n');
    return links.isEmpty
        ? 'Rapproché par une autre feature'
        : 'Identique à ${_shortLabel(reference)}';
  }
}

class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: foreground, fontWeight: FontWeight.w700),
    ),
  );
}
