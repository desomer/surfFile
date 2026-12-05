/// Indicateurs visuels très discrets de vitesse (`tok/s`) par message et de coût
/// estimé en euros (`€`) pour l'ensemble d'une conversation IA.
///
/// Partagés entre `VibeChatDialog`, `super_spec_forge` et `super_backend_editor`.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../ai/ai_usage_metrics.dart';

/// Libellé très discret sous une bulle assistant affichant `tok/s`, durée de
/// réponse (ou rédaction de questions) et coût du tour.
class AiMessageUsageBadge extends StatelessWidget {
  /// Crée l'indicateur discret pour [usage].
  const AiMessageUsageBadge({
    required this.usage,
    this.showMessageCost = true,
    this.showDuration = true,
    this.fallbackDurationMs,
    this.color,
    this.padding = const EdgeInsets.only(top: 3, left: 4),
    super.key,
  });

  /// Métriques du message assistant (rien n'est affiché si `null` ou vide,
  /// sauf si [fallbackDurationMs] est renseigné).
  final AiUsageMetrics? usage;

  /// Indique si le coût unitaire du message est affiché à côté du débit `tok/s`.
  final bool showMessageCost;

  /// Indique si la durée de réponse (ou de rédaction des questions) est affichée.
  final bool showDuration;

  /// Durée de repli en millisecondes lorsque [usage] ne fournit pas de durée.
  final int? fallbackDurationMs;

  /// Couleur personnalisée du texte (par défaut `onSurfaceVariant` atténué).
  final Color? color;

  /// Marge extérieure autour de l'indicateur.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final metrics = usage;
    final effectiveDurationMs = (metrics != null && metrics.durationMs > 0)
        ? metrics.durationMs
        : (fallbackDurationMs != null && fallbackDurationMs! > 0
              ? fallbackDurationMs!
              : 0);
    final hasMetricsData = metrics != null && metrics.hasDisplayData;
    if (!hasMetricsData && (!showDuration || effectiveDurationMs <= 0)) {
      return const SizedBox.shrink();
    }

    final parts = <String>[];
    final tps = metrics?.tokensPerSecond;
    if (tps != null) {
      parts.add(AiModelPricing.formatTokensPerSecond(tps));
    }
    if (showDuration && effectiveDurationMs > 0) {
      parts.add(AiModelPricing.formatResponseDuration(effectiveDurationMs));
    }
    if (showMessageCost && metrics != null) {
      final eur = metrics.estimatedCostEur;
      if (eur != null) {
        parts.add(AiModelPricing.formatCostEur(eur));
      }
    }
    if (parts.isEmpty) {
      if (metrics != null && metrics.totalTokens > 0) {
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
    final tooltip = hasMetricsData
        ? AiModelPricing.buildTooltip(metrics)
        : 'Durée : ${AiModelPricing.formatResponseDuration(effectiveDurationMs)}';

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
    if (total == null) {
      return const SizedBox.shrink();
    }

    final eur = total.estimatedCostEur;
    if (eur == null && total.totalTokens <= 0) {
      return const SizedBox.shrink();
    }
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

/// Indicateur discret et réactif affichant en temps réel l'évolution des métriques
/// d'un tour IA en cours (débit `tok/s` exact ou estimé, durée écoulée, coût `~€`).
///
/// Rafraîchit localement la durée et le débit via un [Timer.periodic] autonome,
/// sans reconstruire le reste du panneau de chat. En environnement de test
/// (`TestWidgetsFlutterBinding`), le ticker est désactivé par défaut afin de ne
/// pas bloquer `pumpAndSettle` (surchargeable via [enableLiveTicker]).
class AiLiveUsageBadge extends StatefulWidget {
  /// Crée l'indicateur temps réel pour une génération IA en cours.
  const AiLiveUsageBadge({
    this.startedAt,
    this.usage,
    this.streamedCharCount = 0,
    this.showMessageCost = true,
    this.tickInterval = const Duration(milliseconds: 200),
    this.enableLiveTicker,
    this.clock,
    this.color,
    this.padding = const EdgeInsets.only(top: 3, left: 4),
    super.key,
  });

  /// Horodatage de démarrage du tour IA (si omis, initialisé au montage du widget).
  final DateTime? startedAt;

  /// Dernier instantané de métriques reçu du fournisseur (ou cumul des sous-appels).
  final AiUsageMetrics? usage;

  /// Nombre de caractères bruts déjà reçus sur l'appel courant (sert à estimer
  /// `~tok/s` lorsque le fournisseur ne renvoie les tokens qu'en fin de flux).
  final int streamedCharCount;

  /// Indique si le coût estimé `~€` est affiché dès qu'il est calculable.
  final bool showMessageCost;

  /// Cadence de rafraîchissement local du chronomètre et du débit.
  final Duration tickInterval;

  /// Force l'activation ou la désactivation du [Timer.periodic] local.
  final bool? enableLiveTicker;

  /// Horloge injectable pour les tests unitaires/widgets.
  final DateTime Function()? clock;

  /// Couleur personnalisée du texte (par défaut `onSurfaceVariant` atténué).
  final Color? color;

  /// Marge extérieure autour de l'indicateur.
  final EdgeInsetsGeometry padding;

  @override
  State<AiLiveUsageBadge> createState() => _AiLiveUsageBadgeState();
}

class _AiLiveUsageBadgeState extends State<AiLiveUsageBadge> {
  late DateTime _fallbackStartedAt;
  Timer? _timer;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  bool get _shouldTick {
    if (widget.enableLiveTicker != null) return widget.enableLiveTicker!;
    final bindingName = WidgetsBinding.instance.runtimeType.toString();
    return !bindingName.contains('TestWidgetsFlutterBinding');
  }

  @override
  void initState() {
    super.initState();
    _fallbackStartedAt = _now();
    _syncTimer();
  }

  @override
  void didUpdateWidget(covariant AiLiveUsageBadge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enableLiveTicker != widget.enableLiveTicker ||
        oldWidget.tickInterval != widget.tickInterval) {
      _syncTimer();
    }
  }

  void _syncTimer() {
    _timer?.cancel();
    _timer = null;
    if (!_shouldTick || widget.tickInterval <= Duration.zero) return;
    _timer = Timer.periodic(widget.tickInterval, (_) {
      if (!mounted) return;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.startedAt ?? _fallbackStartedAt;
    var elapsedMs = _now().difference(start).inMilliseconds;
    if (elapsedMs < 0) elapsedMs = 0;

    final baseUsage = widget.usage;
    if (baseUsage != null && baseUsage.durationMs > elapsedMs) {
      elapsedMs = baseUsage.durationMs;
    }

    final estimatedFromChars = widget.streamedCharCount > 0
        ? (widget.streamedCharCount / 4.0).round()
        : 0;
    final providerGenerated = baseUsage?.totalGeneratedTokens ?? 0;

    int generatedTokens = 0;
    bool isEstimatedSpeed = false;
    AiUsageMetrics? effectiveMetrics;

    if (providerGenerated > 1 && providerGenerated >= estimatedFromChars) {
      generatedTokens = providerGenerated;
      effectiveMetrics = baseUsage!.copyWith(durationMs: elapsedMs);
    } else if (estimatedFromChars > 0) {
      isEstimatedSpeed = true;
      if (baseUsage != null) {
        final liveOutput = math.max(baseUsage.outputTokens, estimatedFromChars);
        effectiveMetrics = baseUsage.copyWith(
          outputTokens: liveOutput,
          durationMs: elapsedMs,
        );
        generatedTokens = effectiveMetrics.totalGeneratedTokens;
      } else {
        generatedTokens = estimatedFromChars;
      }
    } else if (baseUsage != null) {
      effectiveMetrics = baseUsage.copyWith(durationMs: elapsedMs);
      generatedTokens = providerGenerated;
    }

    final parts = <String>[];
    if (generatedTokens >= 2 && elapsedMs >= 250) {
      final tps = generatedTokens / (elapsedMs / 1000.0);
      final formattedSpeed = AiModelPricing.formatTokensPerSecond(tps);
      parts.add(isEstimatedSpeed ? '~$formattedSpeed' : formattedSpeed);
    }

    parts.add(AiModelPricing.formatResponseDuration(elapsedMs));

    if (widget.showMessageCost && effectiveMetrics != null) {
      final eur = effectiveMetrics.estimatedCostEur;
      if (eur != null) {
        parts.add(AiModelPricing.formatCostEur(eur));
      }
    }

    final effectiveColor =
        widget.color ??
        Theme.of(
          context,
        ).colorScheme.onSurfaceVariant.withValues(alpha: 0.68);
    final tooltip = effectiveMetrics != null && effectiveMetrics.hasDisplayData
        ? 'En cours…\n${AiModelPricing.buildTooltip(effectiveMetrics)}'
        : 'En cours…\nDurée : ${AiModelPricing.formatResponseDuration(elapsedMs)}';

    return Padding(
      padding: widget.padding,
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
