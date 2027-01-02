/// Composants d'interface dédiés à la portée **Tout le projet ↔ FEAT en cours**
/// et à la mutualisation des objets métiers dans le Wizard Coûts IT
/// ([CostScopeModeSelector], [CostMutualizationBanner], [CostWbsScopeBadges]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/cost/cost_wbs_item_spec.dart';
import '../../models/spec_forge_project.dart';
import '../../services/cost_project_aggregator.dart';
import '../spec_forge_glass.dart';

/// Sélecteur compact permettant de basculer entre **Tout le projet** et la **FEAT en cours**
/// dans le Wizard Coûts IT.
class CostScopeModeSelector extends StatelessWidget {
  /// Construit le commutateur de portée Coûts IT.
  const CostScopeModeSelector({
    required this.rawProject,
    required this.scopeMode,
    required this.onChanged,
    this.compact = false,
    super.key,
  });

  /// Projet brut (pour lire `activeFeature` et `totalFeatureCount`).
  final SpecForgeProject rawProject;

  /// Portée actuellement sélectionnée.
  final CostWorkspaceScopeMode scopeMode;

  /// Callback de changement de portée.
  final ValueChanged<CostWorkspaceScopeMode>? onChanged;

  /// Force un rendu compact pour les barres étroites.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final activeFeat = rawProject.activeFeature;
    final featCode = activeFeat.code.trim().isNotEmpty
        ? activeFeat.code.trim()
        : (activeFeat.name.length > 14
              ? '${activeFeat.name.substring(0, 14)}…'
              : activeFeat.name);
    final totalFeatures = CostProjectAggregator.scopedFeatures(
      rawProject,
    ).length;

    return Container(
      key: const ValueKey('cost-scope-mode-selector'),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CostScopeOptionChip(
            buttonKey: const ValueKey('cost-scope-mode-whole-project-btn'),
            selected: scopeMode == CostWorkspaceScopeMode.wholeProject,
            icon: Icons.layers_outlined,
            label: compact
                ? 'Projet ($totalFeatures)'
                : 'Tout le projet ($totalFeatures)',
            tooltip:
                'Chiffrage consolidé de tout le projet ($totalFeatures feature(s)) : objets métiers mutualisés chiffrés une seule fois, socle Run/Cloud unique et ventilation par FEAT',
            onTap: onChanged == null
                ? null
                : () => onChanged!(CostWorkspaceScopeMode.wholeProject),
          ),
          const SizedBox(width: 2),
          _CostScopeOptionChip(
            buttonKey: const ValueKey('cost-scope-mode-active-feature-btn'),
            selected: scopeMode == CostWorkspaceScopeMode.activeFeature,
            icon: Icons.filter_center_focus_rounded,
            label: compact ? featCode : 'FEAT : $featCode',
            tooltip:
                'Chiffrage isolé de la feature active uniquement (${activeFeat.displayLabel})',
            onTap: onChanged == null
                ? null
                : () => onChanged!(CostWorkspaceScopeMode.activeFeature),
          ),
        ],
      ),
    );
  }
}

class _CostScopeOptionChip extends StatelessWidget {
  const _CostScopeOptionChip({
    required this.buttonKey,
    required this.selected,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });

  final Key buttonKey;
  final bool selected;
  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = selected ? colors.primaryContainer : Colors.transparent;
    final fg = selected ? colors.onPrimaryContainer : colors.onSurfaceVariant;

    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: buttonKey,
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bannière compacte affichée en portée **Tout le projet** pour résumer la
/// mutualisation des objets métiers entre FEAT et proposer la consolidation des
/// chiffrages FEAT existants.
class CostMutualizationBanner extends StatelessWidget {
  /// Crée la bannière de mutualisation et de consolidation projet.
  const CostMutualizationBanner({
    required this.report,
    required this.projectCostHasItems,
    this.onConsolidateFromFeatures,
    super.key,
  });

  /// Rapport de mutualisation calculé sur le projet.
  final CostMutualizationReport report;

  /// Indique si le chiffrage projet contient déjà des éléments.
  final bool projectCostHasItems;

  /// Callback déclenchant la consolidation dédupliquée depuis les FEAT.
  final VoidCallback? onConsolidateFromFeatures;

  @override
  Widget build(BuildContext context) {
    final mutualCount = report.mutualizedObjects.length;
    final showConsolidate =
        report.hasPerFeatureCosts && onConsolidateFromFeatures != null;
    if (mutualCount == 0 && !showConsolidate) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sampleNames = report.mutualizedObjects
        .take(4)
        .map((o) => o.canonicalObject.name)
        .join(', ');
    final moreSuffix = mutualCount > 4 ? ' (+${mutualCount - 4})' : '';

    return Container(
      key: const ValueKey('cost-mutualization-banner'),
      margin: const EdgeInsets.fromLTRB(20, 4, 20, 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.tertiary.withValues(alpha: 0.35)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 520;
          final textBlock = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(Icons.hub_outlined, size: 16, color: colors.tertiary),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (mutualCount > 0)
                      Text(
                        'Chiffrage Projet mutualisé (${report.totalScopedFeatures} FEAT) : '
                        '$mutualCount objet(s) métier(s) partagé(s) dédupliqué(s) '
                        '(${report.rawBusinessObjectDeclarations} déclarations → ${report.canonicalObjects.length} objets uniques : $sampleNames$moreSuffix).',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      )
                    else
                      Text(
                        'Chiffrage consolidé sur ${report.totalScopedFeatures} features du projet.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    if (showConsolidate)
                      Text(
                        projectCostHasItems
                            ? '${report.featuresWithCostCount} FEAT possède(nt) un chiffrage unitaire (${report.totalPerFeatureWbsCount} WBS, ${report.totalPerFeatureRunCount} Run) : vous pouvez importer les lots manquants en dédupliquant les objets mutualisés.'
                            : '${report.featuresWithCostCount} FEAT possède(nt) déjà un chiffrage unitaire (${report.totalPerFeatureWbsCount} WBS, ${report.totalPerFeatureRunCount} Run) : consolidez-les au niveau projet avec déduplication automatique.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );

          final actionButton = showConsolidate
              ? OutlinedButton.icon(
                  key: const ValueKey('cost-consolidate-from-features-btn'),
                  onPressed: onConsolidateFromFeatures,
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.merge_type_rounded, size: 16),
                  label: const Text('Consolider depuis les FEAT'),
                )
              : null;

          if (actionButton == null) return textBlock;
          if (isNarrow) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                textBlock,
                const SizedBox(height: 8),
                actionButton,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: textBlock),
              const SizedBox(width: 12),
              actionButton,
            ],
          );
        },
      ),
    );
  }
}

/// Pastilles compactes indiquant le rattachement d'un lot WBS au **Socle mutualisé**
/// et/ou aux features (`FEAT-xx`) concernées.
class CostWbsScopeBadges extends StatelessWidget {
  /// Construit les badges de portée d'un lot WBS en mode projet.
  const CostWbsScopeBadges({
    required this.item,
    required this.project,
    super.key,
  });

  /// Lot WBS concerné.
  final CostWbsItemSpec item;

  /// Projet parent permettant de résoudre les codes courts `FEAT-xx`.
  final SpecForgeProject project;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final showShared = item.isSharedCore || item.featureIds.length > 1;
    final resolvedCodes = <String>[];
    for (final ref in item.featureIds) {
      final feat = project.featureById(ref);
      final code = feat != null
          ? (feat.code.trim().isNotEmpty ? feat.code.trim() : feat.name.trim())
          : ref.trim();
      if (code.isNotEmpty && !resolvedCodes.contains(code)) {
        resolvedCodes.add(code);
      }
    }
    if (!showShared && resolvedCodes.isEmpty) {
      return const SizedBox.shrink();
    }

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        if (showShared)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.tertiaryContainer.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.hub_outlined,
                  size: 11,
                  color: colors.onTertiaryContainer,
                ),
                const SizedBox(width: 3),
                Text(
                  'Socle mutualisé',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: colors.onTertiaryContainer,
                  ),
                ),
              ],
            ),
          ),
        for (final code in resolvedCodes.take(4))
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: colors.secondaryContainer.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              code,
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: colors.onSecondaryContainer,
              ),
            ),
          ),
        if (resolvedCodes.length > 4)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              '+${resolvedCodes.length - 4}',
              style: theme.textTheme.labelSmall?.copyWith(
                fontSize: 10.5,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
