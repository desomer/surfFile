/// Bandeau de garde-fou en temps réel pour la Gouvernance Glossaire
/// ([GlossaryGovernanceGuardBanner]).
///
/// S'intègre sous les champs de nommage des éditeurs (Objets métiers Spec,
/// Attributs, Modèles & Contrats DSL, Value Objects, Promotion) pour afficher
/// immédiatement les synonymes toxiques détectés, bloquer la sauvegarde si la
/// politique est stricte et proposer la substitution canonique en 1 clic.
library;

import 'package:material_ui/material_ui.dart';

import '../../services/glossary_governance_analyzer.dart';

/// Affiche les violations anti-synonymes toxiques détectées pour un identifiant
/// en cours de saisie, avec bouton de remplacement rapide en 1 clic.
class GlossaryGovernanceGuardBanner extends StatelessWidget {
  /// Crée un bandeau de contrôle pour [checkResult].
  const GlossaryGovernanceGuardBanner({
    required this.checkResult,
    this.onApplySuggestion,
    this.compact = false,
    super.key,
  });

  /// Résultat d'analyse retourné par [GlossaryGovernanceAnalyzer.checkIdentifier].
  final GlossaryIdentifierCheckResult checkResult;

  /// Callback appelé lorsque l'utilisateur clique sur « Remplacer par … ».
  final ValueChanged<String>? onApplySuggestion;

  /// Variante compacte (pour dialogues denses ou lignes de liste).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (!checkResult.hasViolations) {
      if (checkResult.exemptedViolations.isEmpty) {
        return const SizedBox.shrink();
      }
      final ex = checkResult.exemptedViolations.first;
      final colors = Theme.of(context).colorScheme;
      return Container(
        key: const ValueKey('glossary-guard-exempted-banner'),
        margin: const EdgeInsets.only(top: 6),
        padding: EdgeInsets.symmetric(
          horizontal: 10,
          vertical: compact ? 6 : 8,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(
              Icons.verified_user_outlined,
              size: 16,
              color: colors.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Exception de contexte autorisée pour « ${ex.identifier} »'
                '${(ex.exemptionJustification ?? '').isNotEmpty ? ' — ${ex.exemptionJustification}' : ''}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isBlocking = checkResult.hasBlockingViolation;
    final bgColor = isBlocking
        ? colors.errorContainer.withValues(alpha: 0.55)
        : colors.tertiaryContainer.withValues(alpha: 0.45);
    final borderColor = isBlocking
        ? colors.error.withValues(alpha: 0.65)
        : colors.tertiary.withValues(alpha: 0.65);
    final accentColor = isBlocking ? colors.error : colors.tertiary;

    return Container(
      key: ValueKey(
        isBlocking
            ? 'glossary-guard-blocking-banner'
            : 'glossary-guard-warning-banner',
      ),
      margin: const EdgeInsets.only(top: 6),
      padding: EdgeInsets.symmetric(
        horizontal: 10,
        vertical: compact ? 6 : 8,
      ),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                isBlocking
                    ? Icons.block_rounded
                    : Icons.warning_amber_rounded,
                size: 16,
                color: accentColor,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  isBlocking
                      ? 'Synonyme toxique bloqué par la Gouvernance Glossaire'
                      : 'Synonyme toxique détecté (Gouvernance Glossaire)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: accentColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          for (final v in checkResult.violations.take(3)) ...[
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    v.explanation,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                  if (v.canAutoRemediate && onApplySuggestion != null)
                    ActionChip(
                      key: ValueKey('glossary-guard-apply-${v.ruleId}'),
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        Icons.auto_fix_high_rounded,
                        size: 14,
                        color: colors.primary,
                      ),
                      label: Text('Remplacer par « ${v.suggestedReplacement} »'),
                      onPressed: () => onApplySuggestion!(v.suggestedReplacement),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
