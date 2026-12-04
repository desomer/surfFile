/// Indicateurs visuels très discrets de vitesse (`tok/s`) par message et de coût
/// estimé en euros (`€`) pour l'ensemble d'une conversation IA.
///
/// Partagés entre `VibeChatDialog`, `super_spec_forge` et `super_backend_editor`.
library;

import 'package:material_ui/material_ui.dart';

import '../../../ai/ai_usage_metrics.dart';

/// Libellé très discret sous une bulle assistant affichant `tok/s` et coût du tour.
class AiMessageUsageBadge extends StatelessWidget {
  /// Crée l'indicateur discret pour [usage].
  const AiMessageUsageBadge({
    required this.usage,
    this.showMessageCost = true,
    this.color,
    this.padding = const EdgeInsets.only(top: 3, left: 4),
    super.key,
  });

  /// Métriques du message assistant (rien n'est affiché si `null` ou vide).
  final AiUsageMetrics? usage;

  /// Indique si le coût unitaire du message est affiché à côté du débit `tok/s`.
  final bool showMessageCost;

  /// Couleur personnalisée du texte (par défaut `onSurfaceVariant` atténué).
  final Color? color;

  /// Marge extérieure autour de l'indicateur.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final metrics = usage;
    if (metrics == null || !metrics.hasDisplayData) {
      return const SizedBox.shrink();
    }

    final parts = <String>[];
    final tps = metrics.tokensPerSecond;
    if (tps != null) {
      parts.add(AiModelPricing.formatTokensPerSecond(tps));
    }
    if (showMessageCost) {
      final eur = metrics.estimatedCostEur;
      if (eur != null) {
        parts.add(AiModelPricing.formatCostEur(eur));
      }
    }
    if (parts.isEmpty) {
      if (metrics.totalTokens > 0) {
        parts.add('${AiModelPricing.formatTokenCount(metrics.totalTokens)} tok');
      } else {
        return const SizedBox.shrink();
      }
    }

    final effectiveColor =
        color ??
        Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.68);
    final tooltip = AiModelPricing.buildTooltip(metrics);

    return Padding(
      padding: padding,
      child: Tooltip(
        message: tooltip,
        waitDuration: const Duration(milliseconds: 350),
        child: Text(
          parts.join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            height: 1.15,
            color: effectiveColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// Indicateur très discret du coût cumulé en € (et tokens en infobulle) d'une conversation.
class AiConversationCostBadge extends StatelessWidget {
  /// Crée l'indicateur de cumul à partir de la collection [usages] de la conversation.
  const AiConversationCostBadge({
    required this.usages,
    this.prefix = 'Conv.',
    this.color,
    this.padding = const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    super.key,
  });

  /// Métriques des messages de la conversation (les valeurs `null` sont ignorées).
  final Iterable<AiUsageMetrics?> usages;

  /// Préfixe court affiché devant le montant (ex. `Conv.`).
  final String prefix;

  /// Couleur personnalisée du texte (par défaut `onSurfaceVariant` atténué).
  final Color? color;

  /// Marge intérieure du badge discret.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final total = AiUsageMetrics.sum(usages);
    if (total == null || !total.hasDisplayData) {
      return const SizedBox.shrink();
    }

    final eur = total.estimatedCostEur;
    final labelValue = eur != null
        ? AiModelPricing.formatCostEur(eur)
        : '${AiModelPricing.formatTokenCount(total.totalTokens)} tok';
    final label = prefix.isEmpty ? labelValue : '$prefix $labelValue';
    final effectiveColor =
        color ??
        Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.72);
    final tooltip = AiModelPricing.buildTooltip(
      total,
      isConversationSummary: true,
    );

    return Tooltip(
      message: tooltip,
      waitDuration: const Duration(milliseconds: 350),
      child: Padding(
        padding: padding,
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 10,
            height: 1.15,
            color: effectiveColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}
