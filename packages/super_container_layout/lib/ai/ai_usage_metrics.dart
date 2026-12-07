/// Métriques de consommation IA (tokens, vitesse `tok/s`, coût estimé en €)
/// et grille tarifaire par famille de modèles Gemini, Claude et OpenAI.
///
/// Utilisé par [GeminiStreamEvent], [GeminiRestClient], [ClaudeRestClient],
/// [ClaudeCliClient], [OpenAiRestClient] et les différents chats IA
/// (`VibeChatDialog`, `super_spec_forge`, `super_backend_editor`).
library;

import 'package:flutter/foundation.dart' show immutable;

/// Grille tarifaire unitaire d'un modèle IA exprimée en USD par million de tokens.
@immutable
class AiModelPriceTier {
  /// Crée une grille tarifaire unitaire en USD / 1 M tokens.
  const AiModelPriceTier({
    required this.inputPerMillionUsd,
    required this.cachedInputPerMillionUsd,
    required this.outputPerMillionUsd,
    double? cacheWritePerMillionUsd,
    double? thinkingPerMillionUsd,
  }) : cacheWritePerMillionUsd = cacheWritePerMillionUsd ?? inputPerMillionUsd,
       thinkingPerMillionUsd = thinkingPerMillionUsd ?? outputPerMillionUsd;

  /// Tarif USD par million de tokens d'entrée non mis en cache.
  final double inputPerMillionUsd;

  /// Tarif USD par million de tokens d'entrée servis depuis le cache.
  final double cachedInputPerMillionUsd;

  /// Tarif USD par million de tokens écrits dans le cache de prompt (ex. Anthropic).
  final double cacheWritePerMillionUsd;

  /// Tarif USD par million de tokens générés en sortie.
  final double outputPerMillionUsd;

  /// Tarif USD par million de tokens de raisonnement (`thoughts` / `thinking`).
  final double thinkingPerMillionUsd;

  /// Calcule le coût estimé en USD pour [usage].
  double computeUsd(AiUsageMetrics usage) {
    const million = 1000000.0;
    return (usage.inputTokens * inputPerMillionUsd +
            usage.cachedInputTokens * cachedInputPerMillionUsd +
            usage.cacheWriteTokens * cacheWritePerMillionUsd +
            usage.outputTokens * outputPerMillionUsd +
            usage.thinkingTokens * thinkingPerMillionUsd) /
        million;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiModelPriceTier &&
          other.inputPerMillionUsd == inputPerMillionUsd &&
          other.cachedInputPerMillionUsd == cachedInputPerMillionUsd &&
          other.cacheWritePerMillionUsd == cacheWritePerMillionUsd &&
          other.outputPerMillionUsd == outputPerMillionUsd &&
          other.thinkingPerMillionUsd == thinkingPerMillionUsd;

  @override
  int get hashCode => Object.hash(
    inputPerMillionUsd,
    cachedInputPerMillionUsd,
    cacheWritePerMillionUsd,
    outputPerMillionUsd,
    thinkingPerMillionUsd,
  );
}

/// Résolution tarifaire, conversion USD → EUR et formatage court des métriques IA.
abstract final class AiModelPricing {
  /// Taux de conversion indicatif USD → EUR utilisé pour l'affichage en euros.
  static double usdToEurRate = 0.92;

  static const AiModelPriceTier _geminiFlashLiteTier = AiModelPriceTier(
    inputPerMillionUsd: 0.10,
    cachedInputPerMillionUsd: 0.025,
    outputPerMillionUsd: 0.40,
  );

  static const AiModelPriceTier _gemini20FlashTier = AiModelPriceTier(
    inputPerMillionUsd: 0.10,
    cachedInputPerMillionUsd: 0.025,
    outputPerMillionUsd: 0.40,
  );

  static const AiModelPriceTier _geminiFlashTier = AiModelPriceTier(
    inputPerMillionUsd: 0.30,
    cachedInputPerMillionUsd: 0.075,
    outputPerMillionUsd: 2.50,
  );

  static const AiModelPriceTier _geminiProTier = AiModelPriceTier(
    inputPerMillionUsd: 1.25,
    cachedInputPerMillionUsd: 0.3125,
    outputPerMillionUsd: 10.00,
  );

  static const AiModelPriceTier _gemini4HydrogenTier = AiModelPriceTier(
    inputPerMillionUsd: 1.50,
    cachedInputPerMillionUsd: 0.075,
    outputPerMillionUsd: 7.50,
  );

  static const AiModelPriceTier _gemini4NeonTier = AiModelPriceTier(
    inputPerMillionUsd: 3.00,
    cachedInputPerMillionUsd: 0.15,
    outputPerMillionUsd: 15.00,
  );

  static const AiModelPriceTier _gemini4CarbonTier = AiModelPriceTier(
    inputPerMillionUsd: 4.00,
    cachedInputPerMillionUsd: 0.20,
    outputPerMillionUsd: 20.00,
  );

  static const AiModelPriceTier _claudeHaikuTier = AiModelPriceTier(
    inputPerMillionUsd: 1.00,
    cachedInputPerMillionUsd: 0.10,
    cacheWritePerMillionUsd: 1.25,
    outputPerMillionUsd: 5.00,
  );

  static const AiModelPriceTier _claudeSonnetTier = AiModelPriceTier(
    inputPerMillionUsd: 3.00,
    cachedInputPerMillionUsd: 0.30,
    cacheWritePerMillionUsd: 3.75,
    outputPerMillionUsd: 15.00,
  );

  static const AiModelPriceTier _claudeOpus45Tier = AiModelPriceTier(
    inputPerMillionUsd: 5.00,
    cachedInputPerMillionUsd: 0.50,
    cacheWritePerMillionUsd: 6.25,
    outputPerMillionUsd: 25.00,
  );

  static const AiModelPriceTier _claudeOpusLegacyTier = AiModelPriceTier(
    inputPerMillionUsd: 15.00,
    cachedInputPerMillionUsd: 1.50,
    cacheWritePerMillionUsd: 18.75,
    outputPerMillionUsd: 75.00,
  );

  static const AiModelPriceTier _openAiGpt41NanoTier = AiModelPriceTier(
    inputPerMillionUsd: 0.10,
    cachedInputPerMillionUsd: 0.025,
    outputPerMillionUsd: 0.40,
  );

  static const AiModelPriceTier _openAiGpt41MiniTier = AiModelPriceTier(
    inputPerMillionUsd: 0.40,
    cachedInputPerMillionUsd: 0.10,
    outputPerMillionUsd: 1.60,
  );

  static const AiModelPriceTier _openAiGpt41Tier = AiModelPriceTier(
    inputPerMillionUsd: 2.00,
    cachedInputPerMillionUsd: 0.50,
    outputPerMillionUsd: 8.00,
  );

  static const AiModelPriceTier _openAiGpt4oMiniTier = AiModelPriceTier(
    inputPerMillionUsd: 0.15,
    cachedInputPerMillionUsd: 0.075,
    outputPerMillionUsd: 0.60,
  );

  static const AiModelPriceTier _openAiGpt4oTier = AiModelPriceTier(
    inputPerMillionUsd: 2.50,
    cachedInputPerMillionUsd: 1.25,
    outputPerMillionUsd: 10.00,
  );

  static const AiModelPriceTier _openAiGpt5NanoTier = AiModelPriceTier(
    inputPerMillionUsd: 0.05,
    cachedInputPerMillionUsd: 0.005,
    outputPerMillionUsd: 0.40,
  );

  static const AiModelPriceTier _openAiGpt5MiniTier = AiModelPriceTier(
    inputPerMillionUsd: 0.25,
    cachedInputPerMillionUsd: 0.025,
    outputPerMillionUsd: 2.00,
  );

  static const AiModelPriceTier _openAiGpt5Tier = AiModelPriceTier(
    inputPerMillionUsd: 1.25,
    cachedInputPerMillionUsd: 0.125,
    outputPerMillionUsd: 10.00,
  );

  static const AiModelPriceTier _openAiOSeriesMiniTier = AiModelPriceTier(
    inputPerMillionUsd: 1.10,
    cachedInputPerMillionUsd: 0.275,
    outputPerMillionUsd: 4.40,
  );

  static const AiModelPriceTier _openAiOSeriesTier = AiModelPriceTier(
    inputPerMillionUsd: 2.00,
    cachedInputPerMillionUsd: 0.50,
    outputPerMillionUsd: 8.00,
  );

  /// Retourne la grille tarifaire associée à [model], ou `null` si inconnue.
  static AiModelPriceTier? tierForModel(String model) {
    var normalized = model.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    if (normalized.startsWith('models/')) {
      normalized = normalized.substring('models/'.length);
    }

    if (normalized.contains('gemini')) {
      if (normalized.contains('carbon') || normalized.contains('argon')) {
        return _gemini4CarbonTier;
      }
      if (normalized.contains('neon')) {
        return _gemini4NeonTier;
      }
      if (normalized.contains('hydrogen')) {
        return _gemini4HydrogenTier;
      }
      if (normalized.contains('flash-lite') ||
          normalized.contains('flash_lite')) {
        return _geminiFlashLiteTier;
      }
      if (normalized.contains('2.0-flash')) {
        return _gemini20FlashTier;
      }
      if (normalized.contains('flash')) {
        return _geminiFlashTier;
      }
      if (normalized.contains('pro')) {
        return _geminiProTier;
      }
      return _geminiFlashTier;
    }

    if (normalized.contains('claude')) {
      if (normalized.contains('haiku')) {
        return _claudeHaikuTier;
      }
      if (normalized.contains('sonnet')) {
        return _claudeSonnetTier;
      }
      if (normalized.contains('opus')) {
        if (normalized.contains('4-5') ||
            normalized.contains('4.5') ||
            normalized.contains('4-6') ||
            normalized.contains('4.6')) {
          return _claudeOpus45Tier;
        }
        return _claudeOpusLegacyTier;
      }
      return _claudeSonnetTier;
    }

    if (normalized.startsWith('gpt-5')) {
      if (normalized.contains('nano')) return _openAiGpt5NanoTier;
      if (normalized.contains('mini')) return _openAiGpt5MiniTier;
      return _openAiGpt5Tier;
    }
    if (normalized.startsWith('gpt-4.1') || normalized.startsWith('gpt-4_1')) {
      if (normalized.contains('nano')) return _openAiGpt41NanoTier;
      if (normalized.contains('mini')) return _openAiGpt41MiniTier;
      return _openAiGpt41Tier;
    }
    if (normalized.startsWith('gpt-4o')) {
      if (normalized.contains('mini')) return _openAiGpt4oMiniTier;
      return _openAiGpt4oTier;
    }
    if (RegExp(r'^o[134](-|$)').hasMatch(normalized)) {
      if (normalized.contains('mini')) return _openAiOSeriesMiniTier;
      return _openAiOSeriesTier;
    }

    return null;
  }

  /// Estime le coût total en USD de [usage], ou `null` si indisponible.
  static double? estimateCostUsd(AiUsageMetrics usage) {
    final reported = usage.reportedCostUsd;
    if (reported != null && reported.isFinite && reported >= 0) {
      return reported;
    }
    if (usage.totalTokens <= 0) return null;
    final tier = tierForModel(usage.model);
    if (tier == null) return null;
    return tier.computeUsd(usage);
  }

  /// Estime le coût total en EUR de [usage], ou `null` si indisponible.
  static double? estimateCostEur(AiUsageMetrics usage) {
    final usd = estimateCostUsd(usage);
    if (usd == null) return null;
    return usd * usdToEurRate;
  }

  /// Formate un débit de génération (ex. `74 tok/s` ou `8,4 tok/s`).
  static String formatTokensPerSecond(double tokPerSec) {
    if (!tokPerSec.isFinite || tokPerSec <= 0) return '0 tok/s';
    if (tokPerSec < 10) {
      return '${tokPerSec.toStringAsFixed(1).replaceAll('.', ',')} tok/s';
    }
    return '${tokPerSec.round()} tok/s';
  }

  /// Formate un coût en euros avec précision adaptée aux petits montants.
  static String formatCostEur(double eur, {bool approximate = true}) {
    if (!eur.isFinite || eur <= 0) {
      return '0,00 €';
    }
    final prefix = approximate ? '~' : '';
    if (eur < 0.0001) {
      return '<0,0001 €';
    }
    final decimals = eur < 0.01 ? 4 : (eur < 0.10 ? 3 : 2);
    final formatted = eur.toStringAsFixed(decimals).replaceAll('.', ',');
    return '$prefix$formatted €';
  }

  /// Formate un compteur de tokens de façon compacte (ex. `1,4 k`, `2,10 M`).
  static String formatTokenCount(int count) {
    if (count >= 1000000) {
      return '${(count / 1000000).toStringAsFixed(2).replaceAll('.', ',')} M';
    }
    if (count >= 1000) {
      return '${(count / 1000).toStringAsFixed(1).replaceAll('.', ',')} k';
    }
    return '$count';
  }

  /// Formate une durée de réponse en secondes ou en minutes/secondes
  /// (ex. `<0,1 s`, `0,8 s`, `4,0 s`, `1m 15s`).
  static String formatResponseDuration(int durationMs) {
    if (durationMs <= 0) return '0 s';
    if (durationMs < 100) return '<0,1 s';
    if (durationMs < 59950) {
      return '${(durationMs / 1000.0).toStringAsFixed(1).replaceAll('.', ',')} s';
    }
    final totalSeconds = (durationMs / 1000.0).round();
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    return '${minutes}m ${seconds.toString().padLeft(2, '0')}s';
  }

  /// Formate une durée en millisecondes de façon lisible (ex. `840 ms`, `3,2 s`, `1m 15s`).
  static String formatDurationMs(int durationMs) {
    final safeMs = durationMs < 0 ? 0 : durationMs;
    if (safeMs < 1000) return '$safeMs ms';
    return formatResponseDuration(safeMs);
  }

  /// Construit le texte d'info-bulle détaillé d'un message ou d'une conversation.
  static String buildTooltip(
    AiUsageMetrics usage, {
    bool isConversationSummary = false,
  }) {
    final lines = <String>[];
    if (isConversationSummary) {
      final calls = usage.callCount;
      lines.add(
        calls > 1
            ? 'Total conversation ($calls appels IA)'
            : 'Total conversation (1 appel IA)',
      );
    } else if (usage.model.trim().isNotEmpty) {
      lines.add(
        usage.callCount > 1
            ? 'Modèle : ${usage.model} (${usage.callCount} appels)'
            : 'Modèle : ${usage.model}',
      );
    }

    final tps = usage.tokensPerSecond;
    if (tps != null) {
      final speedLabel = isConversationSummary ? 'Débit moyen' : 'Débit';
      final durationPart = usage.durationMs > 0
          ? ' (${formatDurationMs(usage.durationMs)}'
                '${!isConversationSummary && usage.ttftMs != null ? ', 1er token ${formatDurationMs(usage.ttftMs!)}' : ''})'
          : '';
      lines.add('$speedLabel : ${formatTokensPerSecond(tps)}$durationPart');
    } else if (usage.durationMs > 0) {
      final ttftPart = !isConversationSummary && usage.ttftMs != null
          ? ' (1er token ${formatDurationMs(usage.ttftMs!)})'
          : '';
      lines.add('Durée : ${formatDurationMs(usage.durationMs)}$ttftPart');
    }

    if (usage.totalTokens > 0) {
      final tokenParts = <String>[
        'entrée ${formatTokenCount(usage.inputTokens)}',
        if (usage.cachedInputTokens > 0)
          'cache ${formatTokenCount(usage.cachedInputTokens)}',
        if (usage.cacheWriteTokens > 0)
          'écr. cache ${formatTokenCount(usage.cacheWriteTokens)}',
        'sortie ${formatTokenCount(usage.outputTokens)}',
        if (usage.thinkingTokens > 0)
          'réflexion ${formatTokenCount(usage.thinkingTokens)}',
      ];
      lines.add('Tokens : ${tokenParts.join(' · ')}');
    }

    final eur = usage.estimatedCostEur;
    if (eur != null) {
      lines.add('Coût estimé : ${formatCostEur(eur)}');
    }

    return lines.join('\n');
  }
}

/// Métriques immuables de consommation d'un appel ou d'un tour IA.
@immutable
class AiUsageMetrics {
  /// Crée une mesure immuable de consommation IA.
  const AiUsageMetrics({
    this.model = '',
    this.inputTokens = 0,
    this.cachedInputTokens = 0,
    this.cacheWriteTokens = 0,
    this.outputTokens = 0,
    this.thinkingTokens = 0,
    this.durationMs = 0,
    this.ttftMs,
    this.reportedCostUsd,
    this.callCount = 1,
  });

  /// Identifiant du modèle résolu (ex. `gemini-flash-latest`, `claude-sonnet-4-6`).
  final String model;

  /// Tokens d'entrée facturés hors cache.
  final int inputTokens;

  /// Tokens d'entrée lus depuis le cache de contexte/prompt.
  final int cachedInputTokens;

  /// Tokens écrits dans le cache de prompt (notamment Anthropic).
  final int cacheWriteTokens;

  /// Tokens générés en sortie texte/outils.
  final int outputTokens;

  /// Tokens de réflexion interne (`thoughtsTokenCount` / `thinking`).
  final int thinkingTokens;

  /// Durée totale de génération en millisecondes.
  final int durationMs;

  /// Temps jusqu'au premier token reçu (TTFT) en millisecondes, si mesuré.
  final int? ttftMs;

  /// Coût en USD rapporté directement par le fournisseur (ex. Claude CLI) ou
  /// pré-cumulé lors d'une fusion entre modèles hétérogènes.
  final double? reportedCostUsd;

  /// Nombre d'appels LLM cumulés dans cette mesure.
  final int callCount;

  /// Nombre total de tokens d'entrée (hors cache + cache lu + cache écrit).
  int get totalInputTokens =>
      inputTokens + cachedInputTokens + cacheWriteTokens;

  /// Nombre total de tokens produits par le modèle (sortie + réflexion).
  int get totalGeneratedTokens => outputTokens + thinkingTokens;

  /// Nombre total de tokens (entrée + sortie + réflexion).
  int get totalTokens => totalInputTokens + totalGeneratedTokens;

  /// Débit de génération en tokens/seconde, ou `null` si non calculable.
  double? get tokensPerSecond {
    if (totalGeneratedTokens <= 0 || durationMs <= 0) return null;
    return totalGeneratedTokens / (durationMs / 1000.0);
  }

  /// Coût estimé en USD, ou `null` si le modèle est inconnu et aucun coût n'est rapporté.
  double? get estimatedCostUsd => AiModelPricing.estimateCostUsd(this);

  /// Coût estimé en EUR, ou `null` si indisponible.
  double? get estimatedCostEur => AiModelPricing.estimateCostEur(this);

  /// Vrai si au moins une donnée exploitable (vitesse, durée, coût ou tokens) est présente.
  bool get hasDisplayData =>
      tokensPerSecond != null ||
      durationMs > 0 ||
      estimatedCostEur != null ||
      totalTokens > 0;

  /// Vérifie les invariants de cette instance.
  void validate() {
    if (inputTokens < 0 ||
        cachedInputTokens < 0 ||
        cacheWriteTokens < 0 ||
        outputTokens < 0 ||
        thinkingTokens < 0 ||
        durationMs < 0 ||
        callCount < 0) {
      throw const FormatException(
        'Les compteurs et durées AiUsageMetrics doivent être positifs ou nuls.',
      );
    }
    if (ttftMs != null && ttftMs! < 0) {
      throw const FormatException(
        'AiUsageMetrics.ttftMs doit être positif ou nul.',
      );
    }
    if (reportedCostUsd != null &&
        (!reportedCostUsd!.isFinite || reportedCostUsd! < 0)) {
      throw const FormatException(
        'AiUsageMetrics.reportedCostUsd doit être un nombre fini positif ou nul.',
      );
    }
  }

  /// Fusionne cette mesure avec [other] (cumul de sous-appels d'outils ou de tours).
  AiUsageMetrics merge(AiUsageMetrics other) {
    final sameModel =
        model.isNotEmpty &&
        other.model.isNotEmpty &&
        model.toLowerCase() == other.model.toLowerCase();
    final double? mergedCostUsd;
    if (sameModel &&
        reportedCostUsd == null &&
        other.reportedCostUsd == null) {
      mergedCostUsd = null;
    } else {
      final firstUsd = estimatedCostUsd;
      final secondUsd = other.estimatedCostUsd;
      if (firstUsd != null || secondUsd != null) {
        mergedCostUsd = (firstUsd ?? 0.0) + (secondUsd ?? 0.0);
      } else {
        mergedCostUsd = null;
      }
    }

    return AiUsageMetrics(
      model: other.model.isNotEmpty ? other.model : model,
      inputTokens: inputTokens + other.inputTokens,
      cachedInputTokens: cachedInputTokens + other.cachedInputTokens,
      cacheWriteTokens: cacheWriteTokens + other.cacheWriteTokens,
      outputTokens: outputTokens + other.outputTokens,
      thinkingTokens: thinkingTokens + other.thinkingTokens,
      durationMs: durationMs + other.durationMs,
      ttftMs: ttftMs ?? other.ttftMs,
      reportedCostUsd: mergedCostUsd,
      callCount: callCount + other.callCount,
    );
  }

  /// Somme une collection de métriques (ignore les entrées `null`).
  static AiUsageMetrics? sum(Iterable<AiUsageMetrics?> items) {
    AiUsageMetrics? total;
    for (final item in items) {
      if (item == null) continue;
      total = total == null ? item : total.merge(item);
    }
    return total;
  }

  /// Copie cette instance en remplaçant uniquement les champs fournis.
  AiUsageMetrics copyWith({
    String? model,
    int? inputTokens,
    int? cachedInputTokens,
    int? cacheWriteTokens,
    int? outputTokens,
    int? thinkingTokens,
    int? durationMs,
    int? ttftMs,
    double? reportedCostUsd,
    int? callCount,
  }) => AiUsageMetrics(
    model: model ?? this.model,
    inputTokens: inputTokens ?? this.inputTokens,
    cachedInputTokens: cachedInputTokens ?? this.cachedInputTokens,
    cacheWriteTokens: cacheWriteTokens ?? this.cacheWriteTokens,
    outputTokens: outputTokens ?? this.outputTokens,
    thinkingTokens: thinkingTokens ?? this.thinkingTokens,
    durationMs: durationMs ?? this.durationMs,
    ttftMs: ttftMs ?? this.ttftMs,
    reportedCostUsd: reportedCostUsd ?? this.reportedCostUsd,
    callCount: callCount ?? this.callCount,
  );

  /// Sérialise les métriques en JSON complet.
  Map<String, Object?> toJson() => <String, Object?>{
    if (model.isNotEmpty) 'model': model,
    if (inputTokens > 0) 'inputTokens': inputTokens,
    if (cachedInputTokens > 0) 'cachedInputTokens': cachedInputTokens,
    if (cacheWriteTokens > 0) 'cacheWriteTokens': cacheWriteTokens,
    if (outputTokens > 0) 'outputTokens': outputTokens,
    if (thinkingTokens > 0) 'thinkingTokens': thinkingTokens,
    if (durationMs > 0) 'durationMs': durationMs,
    if (ttftMs != null) 'ttftMs': ttftMs,
    if (reportedCostUsd != null) 'reportedCostUsd': reportedCostUsd,
    if (callCount != 1) 'callCount': callCount,
  };

  /// Sérialise les métriques en format JSON compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise une instance depuis [raw] (lève [FormatException] si invalide).
  factory AiUsageMetrics.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('AiUsageMetrics attend un objet JSON.');
    }
    final metrics = AiUsageMetrics(
      model: raw['model']?.toString() ?? '',
      inputTokens: _parseInt(raw['inputTokens']),
      cachedInputTokens: _parseInt(raw['cachedInputTokens']),
      cacheWriteTokens: _parseInt(raw['cacheWriteTokens']),
      outputTokens: _parseInt(raw['outputTokens']),
      thinkingTokens: _parseInt(raw['thinkingTokens']),
      durationMs: _parseInt(raw['durationMs']),
      ttftMs: raw['ttftMs'] is num ? (raw['ttftMs'] as num).toInt() : null,
      reportedCostUsd: raw['reportedCostUsd'] is num
          ? (raw['reportedCostUsd'] as num).toDouble()
          : null,
      callCount: raw['callCount'] is num
          ? (raw['callCount'] as num).toInt()
          : 1,
    );
    metrics.validate();
    return metrics;
  }

  /// Tente de désérialiser [raw] en [AiUsageMetrics], ou retourne `null`.
  static AiUsageMetrics? tryFromJson(Object? raw) {
    if (raw is! Map) return null;
    try {
      return AiUsageMetrics.fromJson(raw);
    } on FormatException {
      return null;
    }
  }

  static int _parseInt(Object? raw) => raw is num ? raw.toInt() : 0;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AiUsageMetrics &&
          other.model == model &&
          other.inputTokens == inputTokens &&
          other.cachedInputTokens == cachedInputTokens &&
          other.cacheWriteTokens == cacheWriteTokens &&
          other.outputTokens == outputTokens &&
          other.thinkingTokens == thinkingTokens &&
          other.durationMs == durationMs &&
          other.ttftMs == ttftMs &&
          other.reportedCostUsd == reportedCostUsd &&
          other.callCount == callCount;

  @override
  int get hashCode => Object.hash(
    model,
    inputTokens,
    cachedInputTokens,
    cacheWriteTokens,
    outputTokens,
    thinkingTokens,
    durationMs,
    ttftMs,
    reportedCostUsd,
    callCount,
  );

  @override
  String toString() =>
      'AiUsageMetrics(model: $model, in: $inputTokens, cached: $cachedInputTokens, '
      'out: $outputTokens, think: $thinkingTokens, durationMs: $durationMs, '
      'calls: $callCount)';
}
