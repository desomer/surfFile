/// Boîte de dialogue partagée affichant le détail et la cause d'une ou plusieurs
/// anomalies signalées par un badge d'erreur dans `super_spec_forge`
/// ([SpecAnomalyCauseItem], [SpecAnomalyDialog], [showSpecAnomalyDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_coherence_issue.dart';

/// Élément décrivant la cause précise d'une anomalie affichée dans [SpecAnomalyDialog].
@immutable
class SpecAnomalyCauseItem {
  /// Construit une entrée d'explication d'anomalie.
  const SpecAnomalyCauseItem({
    required this.title,
    required this.description,
    this.code = '',
    this.suggestion = '',
    this.severity = CoherenceSeverity.error,
  });

  /// Code technique, identifiant de règle ou chemin concerné (optionnel).
  final String code;

  /// Titre synthétique de l'anomalie.
  final String title;

  /// Explication détaillée de la cause de l'anomalie.
  final String description;

  /// Piste corrective recommandée (optionnelle).
  final String suggestion;

  /// Niveau de gravité associé à cette anomalie.
  final CoherenceSeverity severity;
}

/// Ouvre une [SpecAnomalyDialog] présentant la ou les causes d'un badge d'erreur.
Future<void> showSpecAnomalyDialog(
  BuildContext context, {
  required String title,
  String? subtitle,
  String? summary,
  required List<SpecAnomalyCauseItem> items,
  String? primaryActionLabel,
  VoidCallback? onPrimaryAction,
  Key? dialogKey,
}) {
  if (items.isEmpty) return Future<void>.value();
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => SpecAnomalyDialog(
      key: dialogKey ?? const ValueKey('spec-anomaly-dialog'),
      title: title,
      subtitle: subtitle,
      summary: summary,
      items: items,
      primaryActionLabel: primaryActionLabel,
      onPrimaryAction: onPrimaryAction,
    ),
  );
}

/// Boîte de dialogue Material 3 détaillant les causes d'une anomalie détectée.
class SpecAnomalyDialog extends StatelessWidget {
  /// Crée la boîte de dialogue d'explication d'anomalie.
  const SpecAnomalyDialog({
    required this.title,
    required this.items,
    this.subtitle,
    this.summary,
    this.primaryActionLabel,
    this.onPrimaryAction,
    super.key,
  });

  /// Titre principal du dialogue.
  final String title;

  /// Sous-titre contextuel optionnel (ex. objet, écran, étape ou domaine).
  final String? subtitle;

  /// Synthèse globale optionnelle affichée en tête du corps.
  final String? summary;

  /// Liste des anomalies et de leurs causes détaillées.
  final List<SpecAnomalyCauseItem> items;

  /// Libellé du bouton d'action contextuelle optionnel.
  final String? primaryActionLabel;

  /// Callback exécuté après fermeture lorsque l'utilisateur clique sur [primaryActionLabel].
  final VoidCallback? onPrimaryAction;

  static (IconData, Color, Color) _severityPalette(
    CoherenceSeverity severity,
    ColorScheme colors,
  ) => switch (severity) {
    CoherenceSeverity.error => (
      Icons.error_outline_rounded,
      colors.error,
      colors.errorContainer,
    ),
    CoherenceSeverity.warning => (
      Icons.warning_amber_rounded,
      colors.tertiary,
      colors.tertiaryContainer,
    ),
    CoherenceSeverity.info => (
      Icons.info_outline_rounded,
      colors.primary,
      colors.primaryContainer,
    ),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasError = items.any((i) => i.severity == CoherenceSeverity.error);
    final hasWarning = items.any(
      (i) => i.severity == CoherenceSeverity.warning,
    );
    final headerSeverity = hasError
        ? CoherenceSeverity.error
        : (hasWarning ? CoherenceSeverity.warning : CoherenceSeverity.info);
    final (headerIcon, headerTint, headerContainer) = _severityPalette(
      headerSeverity,
      colors,
    );
    final screen = MediaQuery.sizeOf(context);
    final dialogWidth = (screen.width * 0.62).clamp(380.0, 660.0);
    final maxContentHeight = (screen.height * 0.65).clamp(240.0, 520.0);

    return AlertDialog(
      insetPadding: const EdgeInsets.all(20),
      title: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: headerContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(headerIcon, size: 20, color: headerTint),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (subtitle != null && subtitle!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!.trim(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      content: ConstrainedBox(
        constraints: BoxConstraints(
          minWidth: 320,
          maxWidth: dialogWidth,
          maxHeight: maxContentHeight,
        ),
        child: SizedBox(
          width: dialogWidth,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (summary != null && summary!.trim().isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: SelectableText(
                      summary!.trim(),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _AnomalyItemCard(item: items[i]),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        if (primaryActionLabel != null && onPrimaryAction != null)
          FilledButton.tonalIcon(
            key: const ValueKey('spec-anomaly-dialog-action-btn'),
            onPressed: () {
              Navigator.of(context).pop();
              onPrimaryAction!();
            },
            icon: const Icon(Icons.open_in_new_rounded, size: 16),
            label: Text(primaryActionLabel!),
          ),
        FilledButton(
          key: const ValueKey('spec-anomaly-dialog-close-btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}

class _AnomalyItemCard extends StatelessWidget {
  const _AnomalyItemCard({required this.item});

  final SpecAnomalyCauseItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, tint, containerColor) = SpecAnomalyDialog._severityPalette(
      item.severity,
      colors,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: containerColor.withValues(alpha: 0.28),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: tint.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 17, color: tint),
              const SizedBox(width: 8),
              Expanded(
                child: Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (item.code.trim().isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: containerColor,
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Text(
                          item.code.trim(),
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                            color: tint,
                          ),
                        ),
                      ),
                    Text(
                      item.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (item.description.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            SelectableText(
              item.description.trim(),
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (item.suggestion.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            SelectableText(
              'Piste corrective : ${item.suggestion.trim()}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
