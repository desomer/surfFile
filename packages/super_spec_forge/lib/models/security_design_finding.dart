/// Faille de conception relevée par l'IA de revue de sécurité
/// ([SecurityDesignFinding]) : scénario, indice, correction et décision.
library;

import 'package:flutter/foundation.dart';

import 'spec_coherence_issue.dart';

/// Famille de failles de conception.
enum SecurityFlawKind {
  /// Appel critique non idempotent, exécutable plusieurs fois.
  overconsumption(
    'Surconsommation d’API',
    'Peut-on répéter un appel critique et l’exécuter plusieurs fois ?',
  ),

  /// Appel à un partenaire dont on ignore s'il a été exécuté.
  uncertainOutcome(
    'Partenaire sans réponse',
    'Après un timeout, sait-on si l’appel a été exécuté, et quoi faire ?',
  ),

  /// Fonction normale utilisée contre son intention.
  businessAbuse(
    'Détournement d’une fonction',
    'Comment un utilisateur légitime pourrait-il en abuser ?',
  ),

  /// Droits absents ou contournables.
  accessControl(
    'Accès et cloisonnement',
    'Peut-on atteindre les données ou les actions d’un autre ?',
  ),

  /// Donnée visible, conservée ou transmise à tort.
  dataExposure(
    'Exposition de données',
    'Quelles données sortent sans nécessité ?',
  ),

  /// Concurrence ou états incohérents.
  integrity(
    'Intégrité et concurrence',
    'Que produisent deux actions simultanées ou une étape sautée ?',
  ),

  /// Panne qui se propage, ou volume sans borne.
  availability(
    'Disponibilité et volumes',
    'Quelle panne ou quel volume peut bloquer le service ?',
  ),

  /// Confiance excessive dans un tiers.
  dependency(
    'Dépendances externes',
    'Que se passe-t-il si un tiers ment, tombe ou ralentit ?',
  ),

  /// Abus ou incident invisible.
  observability(
    'Détection',
    'Saurait-on qu’un abus ou un incident a eu lieu ?',
  );

  const SecurityFlawKind(this.label, this.question);

  /// Libellé affiché.
  final String label;

  /// Question posée par cette famille.
  final String question;

  /// Lit une famille ; une valeur inconnue devient [businessAbuse].
  static SecurityFlawKind fromJson(Object? raw) =>
      values.where((value) => value.name == raw).firstOrNull ?? businessAbuse;
}

/// Faille de conception à examiner par l'équipe.
@immutable
class SecurityDesignFinding {
  /// Crée une faille.
  const SecurityDesignFinding({
    required this.id,
    required this.kind,
    required this.title,
    required this.scenario,
    this.severity = CoherenceSeverity.warning,
    this.evidence = '',
    this.recommendation = '',
    this.metric = '',
    this.featureId = '',
    this.dismissReason = '',
  });

  /// Lit et valide une faille.
  factory SecurityDesignFinding.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'SecurityDesignFinding doit être un objet JSON.',
      );
    }
    String text(String key) {
      final value = raw[key];
      return value is String ? value.trim() : '';
    }

    return SecurityDesignFinding(
      id: text('id'),
      kind: SecurityFlawKind.fromJson(raw['kind']),
      severity: CoherenceSeverity.fromJson(raw['severity']),
      title: text('title'),
      scenario: text('scenario'),
      evidence: text('evidence'),
      recommendation: text('recommendation'),
      metric: text('metric'),
      featureId: text('featureId'),
      dismissReason: text('dismissReason'),
    )..validate();
  }

  /// Identifiant stable.
  final String id;

  /// Famille de la faille.
  final SecurityFlawKind kind;

  /// Gravité estimée.
  final CoherenceSeverity severity;

  /// Titre court.
  final String title;

  /// Enchaînement concret qui mène au problème, et ses conséquences.
  final String scenario;

  /// Élément de la spécification, ou absence constatée, qui appuie la faille.
  final String evidence;

  /// Exigence proposée pour la corriger.
  final String recommendation;

  /// Seuil ou critère vérifiable de la correction.
  final String metric;

  /// Feature concernée, ou vide si la faille est transverse.
  final String featureId;

  /// Motif de l'équipe pour écarter la faille, ou vide.
  final String dismissReason;

  /// Vrai si l'équipe a écarté la faille.
  bool get isDismissed => dismissReason.isNotEmpty;

  /// Vérifie les invariants de la faille.
  void validate() {
    if (id.trim().isEmpty || title.trim().isEmpty || scenario.trim().isEmpty) {
      throw const FormatException(
        'Une faille de conception doit porter un identifiant, un titre et un '
        'scénario.',
      );
    }
  }

  /// Retourne une copie modifiée.
  SecurityDesignFinding copyWith({
    String? id,
    SecurityFlawKind? kind,
    CoherenceSeverity? severity,
    String? title,
    String? scenario,
    String? evidence,
    String? recommendation,
    String? metric,
    String? featureId,
    String? dismissReason,
  }) => SecurityDesignFinding(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    severity: severity ?? this.severity,
    title: title ?? this.title,
    scenario: scenario ?? this.scenario,
    evidence: evidence ?? this.evidence,
    recommendation: recommendation ?? this.recommendation,
    metric: metric ?? this.metric,
    featureId: featureId ?? this.featureId,
    dismissReason: dismissReason ?? this.dismissReason,
  );

  /// Sérialise la faille.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
    'severity': severity.name,
    'title': title,
    'scenario': scenario,
    if (evidence.isNotEmpty) 'evidence': evidence,
    if (recommendation.isNotEmpty) 'recommendation': recommendation,
    if (metric.isNotEmpty) 'metric': metric,
    if (featureId.isNotEmpty) 'featureId': featureId,
    if (dismissReason.isNotEmpty) 'dismissReason': dismissReason,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SecurityDesignFinding &&
          other.id == id &&
          other.kind == kind &&
          other.severity == severity &&
          other.title == title &&
          other.scenario == scenario &&
          other.evidence == evidence &&
          other.recommendation == recommendation &&
          other.metric == metric &&
          other.featureId == featureId &&
          other.dismissReason == dismissReason;

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    severity,
    title,
    scenario,
    evidence,
    recommendation,
    metric,
    featureId,
    dismissReason,
  );
}
