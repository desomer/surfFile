/// Composants d'interface dédiés à la portée **FEAT en cours ↔ Tout le projet**
/// dans le Wizard UX ([UxScopeModeSelector], [UxFeatureOwnerBadge],
/// [UxSiblingItemsHintBanner]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_project.dart';
import '../../services/ux_project_aggregator.dart';
import '../spec_forge_glass.dart';

/// Sélecteur compact permettant de basculer entre la **FEAT en cours** et **Tout le projet**.
class UxScopeModeSelector extends StatelessWidget {
  /// Construit le commutateur de portée UX.
  const UxScopeModeSelector({
    required this.rawProject,
    required this.scopeMode,
    required this.onChanged,
    this.compact = false,
    super.key,
  });

  /// Projet brut (pour lire `activeFeature` et `totalFeatureCount`).
  final SpecForgeProject rawProject;

  /// Portée actuellement sélectionnée.
  final UxWorkspaceScopeMode scopeMode;

  /// Callback de changement de portée.
  final ValueChanged<UxWorkspaceScopeMode>? onChanged;

  /// Force un rendu ultra-compact pour les barres étroites.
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
    final totalFeatures = rawProject.totalFeatureCount;

    return Container(
      key: const ValueKey('ux-scope-mode-selector'),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      padding: const EdgeInsets.all(2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ScopeOptionChip(
            buttonKey: const ValueKey('ux-scope-mode-active-feature-btn'),
            selected: scopeMode == UxWorkspaceScopeMode.activeFeature,
            icon: Icons.filter_center_focus_rounded,
            label: compact ? featCode : 'FEAT : $featCode',
            tooltip:
                'Filtrer la liste affichée sur ${activeFeat.displayLabel} (SuperDesigner et les références métier restent partagés sur tout le projet)',
            onTap: onChanged == null
                ? null
                : () => onChanged!(UxWorkspaceScopeMode.activeFeature),
          ),
          const SizedBox(width: 2),
          _ScopeOptionChip(
            buttonKey: const ValueKey('ux-scope-mode-whole-project-btn'),
            selected: scopeMode == UxWorkspaceScopeMode.wholeProject,
            icon: Icons.layers_outlined,
            label: compact
                ? 'Projet ($totalFeatures)'
                : 'Tout le projet ($totalFeatures)',
            tooltip:
                'Afficher dans la liste les parcours, routes, écrans et documents des $totalFeatures feature(s) du projet',
            onTap: onChanged == null
                ? null
                : () => onChanged!(UxWorkspaceScopeMode.wholeProject),
          ),
        ],
      ),
    );
  }
}

class _ScopeOptionChip extends StatelessWidget {
  const _ScopeOptionChip({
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

/// Pastille compacte indiquant la feature propriétaire (`FEAT-xx`) d'un élément UX
/// lorsqu'on consulte la vue consolidée **Tout le projet**.
class UxFeatureOwnerBadge extends StatelessWidget {
  /// Crée le badge d'appartenance d'un élément UX.
  const UxFeatureOwnerBadge({
    required this.owner,
    required this.activeFeatureId,
    this.onTapFeature,
    super.key,
  });

  /// Métadonnées de la feature propriétaire.
  final UxFeatureOwnerInfo owner;

  /// Identifiant de la feature active dans l'AppBar.
  final String activeFeatureId;

  /// Action optionnelle au clic (ex. sélectionner cette feature comme feature active).
  final VoidCallback? onTapFeature;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isActiveOwner = owner.featureId == activeFeatureId;
    final bg = isActiveOwner
        ? colors.primaryContainer.withValues(alpha: 0.85)
        : colors.tertiaryContainer.withValues(alpha: 0.75);
    final fg = isActiveOwner
        ? colors.onPrimaryContainer
        : colors.onTertiaryContainer;

    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        owner.badgeLabel,
        style: theme.textTheme.labelSmall?.copyWith(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );

    return Tooltip(
      message: isActiveOwner
          ? 'Feature active : ${owner.displayLabel}'
          : (onTapFeature != null
                ? 'Appartient à ${owner.displayLabel} (cliquer pour cibler cette FEAT)'
                : 'Appartient à ${owner.displayLabel}'),
      child: onTapFeature == null || isActiveOwner
          ? pill
          : InkWell(
              onTap: onTapFeature,
              borderRadius: BorderRadius.circular(5),
              child: pill,
            ),
    );
  }
}

/// Encart informatif affiché dans un état vide de la `FEAT` en cours lorsque
/// d'autres features du projet possèdent déjà des livrables UX de cette étape.
class UxSiblingItemsHintBanner extends StatelessWidget {
  /// Crée l'encart d'indication des livrables présents dans les features sœurs.
  const UxSiblingItemsHintBanner({
    required this.activeFeatureLabel,
    required this.siblingItemCount,
    required this.itemNounPlural,
    required this.onShowWholeProject,
    super.key,
  });

  /// Libellé de la feature active (ex. `FEAT-02 — Facturation`).
  final String activeFeatureLabel;

  /// Nombre d'éléments existants dans les autres features du projet.
  final int siblingItemCount;

  /// Nom pluriel de l'élément (ex. `parcours`, `route(s)`, `écran(s)`, `document(s)`).
  final String itemNounPlural;

  /// Callback basculant en mode [UxWorkspaceScopeMode.wholeProject].
  final VoidCallback onShowWholeProject;

  @override
  Widget build(BuildContext context) {
    if (siblingItemCount <= 0) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      key: const ValueKey('ux-sibling-items-hint-banner'),
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: colors.secondaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.secondary.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.layers_outlined, size: 17, color: colors.secondary),
          Text(
            'Filtre actif sur « $activeFeatureLabel » — '
            '$siblingItemCount $itemNounPlural existe(nt) déjà dans les autres features du projet.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSecondaryContainer,
              fontWeight: FontWeight.w500,
            ),
          ),
          OutlinedButton.icon(
            key: const ValueKey('ux-empty-switch-to-whole-project-btn'),
            onPressed: onShowWholeProject,
            icon: const Icon(Icons.layers_outlined, size: 15),
            label: const Text('Voir tout le projet'),
            style: OutlinedButton.styleFrom(
              visualDensity: VisualDensity.compact,
            ),
          ),
        ],
      ),
    );
  }
}
