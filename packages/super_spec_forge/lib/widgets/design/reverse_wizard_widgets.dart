/// Briques visuelles communes aux assistants manuels Reverse API Backend et
/// Reverse Front : fil d'étapes ([ReverseWizardStepper]), pastilles d'ateliers
/// ([ReverseTargetPill]) et volets à importer ([ReverseImportCheckboxCard]).
library;

import 'package:material_ui/material_ui.dart';

import '../spec_forge_glass.dart';
import '../spec_wizard_stepper.dart' show WizardStepBadge;

/// Pastille nommant un atelier pré-rempli par l'import.
class ReverseTargetPill extends StatelessWidget {
  /// Crée une pastille.
  const ReverseTargetPill({required this.icon, required this.label, super.key});

  /// Icône de l'atelier.
  final IconData icon;

  /// Nom de l'atelier.
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.secondaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colors.onSecondaryContainer),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: colors.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Carte à cocher d'un volet importable, avec un extrait de son contenu.
class ReverseImportCheckboxCard extends StatelessWidget {
  /// Crée une carte de volet.
  const ReverseImportCheckboxCard({
    required this.checkboxKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.previewLabels,
    required this.extraCount,
    required this.enabled,
    required this.value,
    required this.onChanged,
    super.key,
  });

  /// Clé de la case à cocher.
  final Key checkboxKey;
  /// Icône du volet.
  final IconData icon;

  /// Titre du volet.
  final String title;

  /// Compteurs du volet.
  final String subtitle;

  /// Premiers éléments du volet.
  final List<String> previewLabels;

  /// Nombre d'éléments non affichés.
  final int extraCount;

  /// Faux si l'audit ne contient rien pour ce volet.
  final bool enabled;

  /// Vrai si le volet sera importé.
  final bool value;

  /// Appelé au changement de la case.
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: Material(
        color: value
            ? colors.primaryContainer.withValues(alpha: 0.22)
            : SpecForgeGlass.fill(colors),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: value
                ? colors.primary.withValues(alpha: 0.55)
                : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: CheckboxListTile(
          key: checkboxKey,
          value: value,
          onChanged: enabled ? onChanged : null,
          controlAffinity: ListTileControlAffinity.leading,
          secondary: Icon(icon, color: value ? colors.primary : colors.onSurfaceVariant),
          title: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(subtitle),
              if (previewLabels.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final label in previewLabels)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    if (extraCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '+$extraCount autre(s)',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Étape d'un assistant Reverse, telle qu'affichée par [ReverseWizardStepper].
typedef ReverseWizardStep = ({
  String name,
  int stepNumber,
  String shortLabel,
  String subtitle,
  int itemCount,
});

/// Fil des étapes d'un assistant Reverse manuel.
class ReverseWizardStepper extends StatelessWidget {
  /// Crée le fil d'étapes.
  const ReverseWizardStepper({
    required this.keyPrefix,
    required this.steps,
    required this.currentIndex,
    required this.onSelectStep,
    this.disabled = false,
    super.key,
  });

  /// Préfixe des clés stables.
  final String keyPrefix;

  /// Étapes, dans l'ordre.
  final List<ReverseWizardStep> steps;

  /// Position de l'étape active.
  final int currentIndex;

  /// Appelé avec la position de l'étape choisie.
  final ValueChanged<int> onSelectStep;

  /// Bloque la navigation pendant un traitement.
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final populatedBorderColor = isDark
        ? Colors.green.shade400
        : Colors.green.shade600;

    return Container(
      key: ValueKey('$keyPrefix-stepper'),
      decoration: BoxDecoration(
        color: SpecForgeGlass.fill(colors),
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ),
            Expanded(
              child: Builder(
                builder: (context) {
                  final step = steps[i];
                  final itemCount = step.itemCount;
                  final isActive = currentIndex == i;
                  final isPopulated = itemCount > 0;

                  final Color bgColor;
                  final Color borderColor;
                  final Color fgColor;
                  if (isActive) {
                    bgColor = colors.primaryContainer;
                    borderColor = isPopulated
                        ? populatedBorderColor
                        : colors.primary;
                    fgColor = colors.onPrimaryContainer;
                  } else if (isPopulated) {
                    bgColor = colors.secondaryContainer.withValues(alpha: 0.6);
                    borderColor = populatedBorderColor;
                    fgColor = colors.onSecondaryContainer;
                  } else {
                    bgColor = colors.surface;
                    borderColor = colors.outlineVariant;
                    fgColor = colors.onSurfaceVariant;
                  }

                  return WizardStepBadge(
                    badgeKey: ValueKey(
                      '$keyPrefix-step-badge-${step.name}',
                    ),
                    count: itemCount,
                    isActive: isActive,
                    child: InkWell(
                      key: ValueKey(
                        '$keyPrefix-step-tile-${step.name}',
                      ),
                      onTap: disabled ? null : () => onSelectStep(i),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: borderColor,
                            width: isPopulated
                                ? (isActive ? 2.0 : 1.5)
                                : (isActive ? 1.5 : 1.0),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 12,
                              backgroundColor: isActive
                                  ? colors.primary
                                  : (isPopulated
                                        ? colors.secondary
                                        : colors.surfaceContainerHighest),
                              child: isPopulated
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: isActive
                                          ? colors.onPrimary
                                          : colors.onSecondary,
                                    )
                                  : Text(
                                      '${step.stepNumber}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: isActive
                                                ? colors.onPrimary
                                                : colors.onSurfaceVariant,
                                          ),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    step.shortLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontWeight: isActive
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: fgColor,
                                        ),
                                  ),
                                  Text(
                                    step.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 11,
                                      color: fgColor.withValues(alpha: 0.78),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}
