/// Modèles immuables de provenance et de modération des éléments générés par
/// un import Reverse Spec ([ReverseSpecModerationRegistry],
/// [ReverseSpecModerationEntry], [ReverseSpecModerationStatus],
/// [ReverseSpecAssessment], [ReverseSpecArtifactKind]).
library;

import 'package:flutter/foundation.dart';

/// Statut de revue / modération humaine d'un artefact importé depuis un Reverse Spec.
enum ReverseSpecModerationStatus {
  /// Artefact fraîchement importé en attente de revue métier/technique.
  pendingReview('À modérer', 'Importé depuis Reverse Spec — à vérifier'),

  /// Artefact validé après relecture.
  approved('Validé', 'Vérifié et confirmé après Reverse Spec'),

  /// Artefact signalé comme inexact ou à reprendre/supprimer.
  rejected('Rejeté', 'Écarté ou à corriger après Reverse Spec');

  /// Construit un statut de modération.
  const ReverseSpecModerationStatus(this.label, this.description);

  /// Libellé court affiché sur le badge.
  final String label;

  /// Description explicative affichée en infobulle.
  final String description;

  /// Désérialise depuis JSON avec repli sur [pendingReview].
  static ReverseSpecModerationStatus fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.name.toLowerCase() == norm) return value;
      }
      if (norm == 'approved' || norm == 'validated' || norm == 'valide') {
        return ReverseSpecModerationStatus.approved;
      }
      if (norm == 'rejected' || norm == 'rejete') {
        return ReverseSpecModerationStatus.rejected;
      }
    }
    return ReverseSpecModerationStatus.pendingReview;
  }
}

/// Niveau de certitude issu de l'audit source (`observed`, `inferred`, `documentedOnly`).
enum ReverseSpecAssessment {
  /// Comportement directement observé dans le code source inspecté.
  observed('Observé', 'Code source inspecté'),

  /// Reconstruction métier inférée à confirmer.
  inferred('Inféré', 'Inférence IA à confirmer'),

  /// Documenté dans le dépôt mais non confirmé dans le code.
  documentedOnly('Doc uniquement', 'Intention documentée non confirmée');

  /// Construit un niveau de certitude.
  const ReverseSpecAssessment(this.label, this.description);

  /// Libellé court.
  final String label;

  /// Description explicative.
  final String description;

  /// Désérialise depuis JSON avec repli sur [observed].
  static ReverseSpecAssessment fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'inferred' || norm == 'infere') {
        return ReverseSpecAssessment.inferred;
      }
      if (norm == 'documentedonly' || norm == 'documented_only') {
        return ReverseSpecAssessment.documentedOnly;
      }
    }
    return ReverseSpecAssessment.observed;
  }
}

/// Catégorie d'artefact SuperSpecForge suivi par le registre de modération Reverse Spec.
enum ReverseSpecArtifactKind {
  /// Terme du lexique projet (`SpecLexicon.terms`).
  lexiconTerm('Terme lexique'),

  /// Persona (`SpecVision.personas`).
  persona('Persona'),

  /// Exigence fonctionnelle (`FunctionalRequirement`).
  requirement('Exigence'),

  /// Capacité fonctionnelle (`UseCaseSpec`).
  useCase('Cas d’usage'),

  /// Document Event Storming (`EventStormDocument`).
  eventStorm('Event Storming'),

  /// Constat d'analyse d'impact (`ImpactFindingSpec`).
  impactFinding('Impact'),

  /// Objet métier (`BusinessObjectSpec`).
  businessObject('Objet métier'),

  /// Tableau Example Mapping (`ExampleMapStory`).
  exampleMapping('Example Mapping'),

  /// Règle de gestion (`BusinessRuleSpec`).
  businessRule('Règle de gestion'),

  /// Jeu de données QA (`QaFixtureSpec`).
  qaFixture('Fixture QA'),

  /// Feature Gherkin BDD (`GherkinFeatureSpec`).
  gherkinFeature('Feature BDD'),

  /// Scénario Gherkin BDD (`GherkinScenarioSpec`).
  gherkinScenario('Scénario BDD'),

  /// Bounded Context dans `DomainCatalog`.
  boundedContext('Bounded Context'),

  /// Applicatif / système dans `DomainCatalog`.
  system('Applicatif'),

  /// Capacité d'entreprise dans `DomainCatalog`.
  capability('Capacité'),

  /// Relation Context Map DDD dans `DomainCatalog`.
  contextMapRelation('Relation DDD'),

  /// Conteneur C4 dans `DomainCatalog`.
  c4Container('Conteneur C4');

  /// Construit une catégorie d'artefact.
  const ReverseSpecArtifactKind(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Désérialise depuis JSON (repli sur [businessObject]).
  static ReverseSpecArtifactKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.name.toLowerCase() == norm) return value;
      }
    }
    return ReverseSpecArtifactKind.businessObject;
  }
}

/// Fiche immuable de provenance et de modération d'un artefact importé depuis Reverse Spec.
@immutable
class ReverseSpecModerationEntry {
  /// Construit une entrée de modération.
  ReverseSpecModerationEntry({
    required this.artifactKind,
    required this.artifactId,
    this.status = ReverseSpecModerationStatus.pendingReview,
    this.assessment = ReverseSpecAssessment.observed,
    this.sourceContext = '',
    List<String> evidenceRefs = const <String>[],
    this.reviewerNote = '',
    this.moderatedAt,
  }) : evidenceRefs = List<String>.unmodifiable(evidenceRefs);

  /// Catégorie d'artefact suivi.
  final ReverseSpecArtifactKind artifactKind;

  /// Identifiant de l'artefact dans le projet ou le catalogue Design.
  final String artifactId;

  /// Statut courant de modération.
  final ReverseSpecModerationStatus status;

  /// Niveau de certitude de l'audit source.
  final ReverseSpecAssessment assessment;

  /// Bounded Context d'origine (nom ou slug).
  final String sourceContext;

  /// Références concises aux preuves source (`fichier:lignes (symbole)`).
  final List<String> evidenceRefs;

  /// Note de relecture saisie par le modérateur.
  final String reviewerNote;

  /// Horodatage UTC de la dernière décision de modération.
  final DateTime? moderatedAt;

  /// Clé composite unique dans [ReverseSpecModerationRegistry].
  String get compositeKey =>
      ReverseSpecModerationRegistry.keyFor(artifactKind, artifactId);

  /// Retourne une copie modifiée.
  ReverseSpecModerationEntry copyWith({
    ReverseSpecModerationStatus? status,
    ReverseSpecAssessment? assessment,
    String? sourceContext,
    List<String>? evidenceRefs,
    String? reviewerNote,
    DateTime? moderatedAt,
    bool clearModeratedAt = false,
  }) => ReverseSpecModerationEntry(
    artifactKind: artifactKind,
    artifactId: artifactId,
    status: status ?? this.status,
    assessment: assessment ?? this.assessment,
    sourceContext: sourceContext ?? this.sourceContext,
    evidenceRefs: evidenceRefs ?? this.evidenceRefs,
    reviewerNote: reviewerNote ?? this.reviewerNote,
    moderatedAt: clearModeratedAt ? null : (moderatedAt ?? this.moderatedAt),
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'artifactKind': artifactKind.name,
    'artifactId': artifactId,
    'status': status.name,
    'assessment': assessment.name,
    if (sourceContext.isNotEmpty) 'sourceContext': sourceContext,
    if (evidenceRefs.isNotEmpty) 'evidenceRefs': evidenceRefs,
    if (reviewerNote.isNotEmpty) 'reviewerNote': reviewerNote,
    if (moderatedAt != null)
      'moderatedAt': moderatedAt!.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory ReverseSpecModerationEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'ReverseSpecModerationEntry doit être un objet JSON.',
      );
    }
    final rawDate = raw['moderatedAt'];
    return ReverseSpecModerationEntry(
      artifactKind: ReverseSpecArtifactKind.fromJson(raw['artifactKind']),
      artifactId: (raw['artifactId'] as String?)?.trim() ?? '',
      status: ReverseSpecModerationStatus.fromJson(raw['status']),
      assessment: ReverseSpecAssessment.fromJson(raw['assessment']),
      sourceContext: (raw['sourceContext'] as String?)?.trim() ?? '',
      evidenceRefs: [
        if (raw['evidenceRefs'] is List)
          for (final item in raw['evidenceRefs'] as List)
            if (item is String && item.trim().isNotEmpty) item.trim(),
      ],
      reviewerNote: (raw['reviewerNote'] as String?)?.trim() ?? '',
      moderatedAt: rawDate is String ? DateTime.tryParse(rawDate) : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReverseSpecModerationEntry &&
          other.artifactKind == artifactKind &&
          other.artifactId == artifactId &&
          other.status == status &&
          other.assessment == assessment &&
          other.sourceContext == sourceContext &&
          listEquals(other.evidenceRefs, evidenceRefs) &&
          other.reviewerNote == reviewerNote &&
          other.moderatedAt == moderatedAt;

  @override
  int get hashCode => Object.hash(
    artifactKind,
    artifactId,
    status,
    assessment,
    sourceContext,
    Object.hashAll(evidenceRefs),
    reviewerNote,
    moderatedAt,
  );
}

/// Registre immuable des artefacts générés par un Reverse Spec et de leur état
/// de modération.
@immutable
class ReverseSpecModerationRegistry {
  /// Construit un registre immuable à partir de [entries].
  ReverseSpecModerationRegistry({
    Map<String, ReverseSpecModerationEntry> entries =
        const <String, ReverseSpecModerationEntry>{},
  }) : entries = Map<String, ReverseSpecModerationEntry>.unmodifiable(entries);

  /// Construit un registre à partir d'une liste d'entrées.
  factory ReverseSpecModerationRegistry.fromEntries(
    Iterable<ReverseSpecModerationEntry> list,
  ) => ReverseSpecModerationRegistry(
    entries: <String, ReverseSpecModerationEntry>{
      for (final e in list)
        if (e.artifactId.trim().isNotEmpty) e.compositeKey: e,
    },
  );

  /// Registre vide.
  static final ReverseSpecModerationRegistry empty =
      ReverseSpecModerationRegistry();

  /// Clé composite canonique `kind:artifactId`.
  static String keyFor(ReverseSpecArtifactKind kind, String artifactId) =>
      '${kind.name}:${artifactId.trim()}';

  /// Entrées indexées par [keyFor].
  final Map<String, ReverseSpecModerationEntry> entries;

  /// Vrai si aucune entrée Reverse Spec n'est enregistrée.
  bool get isEmpty => entries.isEmpty;

  /// Vrai si au moins une entrée est présente.
  bool get isNotEmpty => entries.isNotEmpty;

  /// Nombre total d'artefacts suivis.
  int get totalCount => entries.length;

  /// Nombre d'artefacts en attente de modération.
  int get pendingCount => entries.values
      .where((e) => e.status == ReverseSpecModerationStatus.pendingReview)
      .length;

  /// Nombre d'artefacts validés.
  int get approvedCount => entries.values
      .where((e) => e.status == ReverseSpecModerationStatus.approved)
      .length;

  /// Nombre d'artefacts rejetés.
  int get rejectedCount => entries.values
      .where((e) => e.status == ReverseSpecModerationStatus.rejected)
      .length;

  /// Recherche l'entrée associée à ([kind], [artifactId]), ou `null`.
  ReverseSpecModerationEntry? entryFor(
    ReverseSpecArtifactKind kind,
    String artifactId,
  ) => entries[keyFor(kind, artifactId)];

  /// Retourne toutes les entrées dont la catégorie figure dans [kinds].
  List<ReverseSpecModerationEntry> entriesForKinds(
    Set<ReverseSpecArtifactKind> kinds,
  ) => [
    for (final e in entries.values)
      if (kinds.contains(e.artifactKind)) e,
  ];

  /// Compte les entrées en attente de modération pour [kinds].
  int pendingCountForKinds(Set<ReverseSpecArtifactKind> kinds) => entries.values
      .where(
        (e) =>
            kinds.contains(e.artifactKind) &&
            e.status == ReverseSpecModerationStatus.pendingReview,
      )
      .length;

  /// Ajoute ou remplace [entry].
  ReverseSpecModerationRegistry withEntry(ReverseSpecModerationEntry entry) =>
      ReverseSpecModerationRegistry(
        entries: <String, ReverseSpecModerationEntry>{
          ...entries,
          entry.compositeKey: entry,
        },
      );

  /// Met à jour le statut (et optionnellement la note) de ([kind], [artifactId]).
  ReverseSpecModerationRegistry withStatus({
    required ReverseSpecArtifactKind kind,
    required String artifactId,
    required ReverseSpecModerationStatus status,
    String? reviewerNote,
  }) {
    final key = keyFor(kind, artifactId);
    final existing = entries[key];
    if (existing == null) return this;
    final next = existing.copyWith(
      status: status,
      reviewerNote: reviewerNote ?? existing.reviewerNote,
      moderatedAt: DateTime.now().toUtc(),
    );
    return withEntry(next);
  }

  /// Passe au statut [ReverseSpecModerationStatus.approved] toutes les entrées
  /// en attente appartenant à [kinds].
  ReverseSpecModerationRegistry approveAllForKinds(
    Set<ReverseSpecArtifactKind> kinds,
  ) {
    final now = DateTime.now().toUtc();
    var changed = false;
    final next = <String, ReverseSpecModerationEntry>{};
    for (final item in entries.entries) {
      final entry = item.value;
      if (kinds.contains(entry.artifactKind) &&
          entry.status == ReverseSpecModerationStatus.pendingReview) {
        next[item.key] = entry.copyWith(
          status: ReverseSpecModerationStatus.approved,
          moderatedAt: now,
        );
        changed = true;
      } else {
        next[item.key] = entry;
      }
    }
    return changed ? ReverseSpecModerationRegistry(entries: next) : this;
  }

  /// Fusionne [other] dans ce registre (les entrées existantes déjà modérées
  /// sont préservées ; les nouvelles entrées sont ajoutées).
  ReverseSpecModerationRegistry merge(ReverseSpecModerationRegistry other) {
    if (other.isEmpty) return this;
    if (isEmpty) return other;
    final merged = Map<String, ReverseSpecModerationEntry>.from(entries);
    for (final item in other.entries.entries) {
      final existing = merged[item.key];
      if (existing == null ||
          existing.status == ReverseSpecModerationStatus.pendingReview) {
        merged[item.key] = item.value;
      }
    }
    return ReverseSpecModerationRegistry(entries: merged);
  }

  /// Sérialise en JSON (`entries` triées par clé pour des diffs stables).
  Map<String, Object?> toJson() {
    final sortedKeys = entries.keys.toList()..sort();
    return <String, Object?>{
      'entries': [for (final k in sortedKeys) entries[k]!.toJson()],
    };
  }

  /// Désérialise depuis JSON (tolérant si `null`).
  factory ReverseSpecModerationRegistry.fromJson(Object? raw) {
    if (raw == null) return ReverseSpecModerationRegistry.empty;
    if (raw is! Map) return ReverseSpecModerationRegistry.empty;
    final rawList = raw['entries'];
    if (rawList is! List) return ReverseSpecModerationRegistry.empty;
    return ReverseSpecModerationRegistry.fromEntries([
      for (final item in rawList) ReverseSpecModerationEntry.fromJson(item),
    ]);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReverseSpecModerationRegistry && mapEquals(other.entries, entries);

  @override
  int get hashCode => Object.hashAllUnordered(
    entries.entries.map((e) => Object.hash(e.key, e.value)),
  );
}
