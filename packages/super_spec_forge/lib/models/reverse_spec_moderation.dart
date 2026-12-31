/// Modèles immuables de provenance et de modération des éléments générés ou
/// modifiés par un import Reverse Spec, un import Reverse Design ou l'IA
/// ([ReverseSpecModerationRegistry], [ReverseSpecModerationEntry],
/// [ReverseSpecModerationStatus], [ReverseSpecModerationOrigin],
/// [ReverseSpecChangeKind], [ReverseSpecAssessment], [ReverseSpecArtifactKind]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

/// Origine d'un ajout ou d'une modification suivi en modération.
enum ReverseSpecModerationOrigin {
  /// Artefact importé ou enrichi depuis un audit Reverse Spec.
  reverseSpec('Reverse Spec', 'Reverse'),

  /// Artefact importé ou enrichi depuis un import Reverse Design.
  reverseDesign('Reverse Design', 'Reverse Design'),

  /// Artefact ajouté ou modifié par un assistant IA.
  ai('IA', 'IA');

  /// Construit une origine de modération.
  const ReverseSpecModerationOrigin(this.label, this.shortLabel);

  /// Libellé complet (ex. `Reverse Spec`, `Reverse Design`, `IA`).
  final String label;

  /// Préfixe court affiché dans les badges compacts.
  final String shortLabel;

  /// Désérialise depuis JSON avec repli sur [reverseSpec] (rétrocompatibilité).
  static ReverseSpecModerationOrigin fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.name.toLowerCase() == norm) return value;
      }
      if (norm == 'reverse_design' || norm == 'reversedesign') {
        return ReverseSpecModerationOrigin.reverseDesign;
      }
      if (norm == 'ia' || norm == 'ai') {
        return ReverseSpecModerationOrigin.ai;
      }
    }
    return ReverseSpecModerationOrigin.reverseSpec;
  }
}

/// Nature du changement ayant placé l'artefact en attente de validation.
enum ReverseSpecChangeKind {
  /// Nouvel artefact créé.
  added('Ajouté', 'Ajouté'),

  /// Artefact existant modifié / enrichi.
  modified('Modifié', 'Modifié'),

  /// Artefact supprimé, conservé en instantané jusqu'à confirmation ou
  /// restauration par le modérateur.
  deleted('Supprimé', 'Supprimé');

  /// Construit une nature de changement.
  const ReverseSpecChangeKind(this.label, this.shortLabel);

  /// Libellé lisible.
  final String label;

  /// Libellé court pour badge.
  final String shortLabel;

  /// Désérialise depuis JSON avec repli sur [added] (rétrocompatibilité).
  static ReverseSpecChangeKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'modified' || norm == 'modifie' || norm == 'updated') {
        return ReverseSpecChangeKind.modified;
      }
      if (norm == 'deleted' || norm == 'supprime' || norm == 'removed') {
        return ReverseSpecChangeKind.deleted;
      }
    }
    return ReverseSpecChangeKind.added;
  }
}

/// Statut de revue / modération humaine d'un artefact importé ou généré par IA.
enum ReverseSpecModerationStatus {
  /// Artefact fraîchement ajouté ou modifié en attente de revue métier/technique.
  pendingReview('À modérer', 'À vérifier et valider'),

  /// Artefact validé après relecture.
  approved('Validé', 'Vérifié et confirmé'),

  /// Artefact signalé comme inexact ou à reprendre/supprimer.
  rejected('Rejeté', 'Écarté ou à corriger');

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

  /// Business Capability d'entreprise dans `DomainCatalog` (ArchiMate Strategy).
  capability('Business Capability'),

  /// Fonction métier dans `DomainCatalog` (`BusinessFunctionSpec`).
  businessFunction('Fonction métier'),

  /// Produit métier dans `DomainCatalog` (`ProductSpec`).
  product('Produit'),

  /// Chaîne de valeur dans `DomainCatalog` (`ValueStreamSpec`).
  valueStream('Chaîne de valeur'),

  /// Processus métier dans `DomainCatalog` (`BusinessProcessSpec`).
  businessProcess('Processus métier'),

  /// Fonction applicative portée par un applicatif (`Microservice.capabilities`, ArchiMate Application Function).
  applicationFunction('Fonction applicative'),

  /// Relation Context Map DDD dans `DomainCatalog`.
  contextMapRelation('Relation DDD'),

  /// Dépendance technique ou externe dans `DomainCatalog` (`ContextDependency`).
  contextDependency('Dépendance technique'),

  /// Acteur C4 dans `DomainCatalog` (`C4Actor`).
  c4Actor('Acteur C4'),

  /// Conteneur C4 dans `DomainCatalog`.
  c4Container('Conteneur C4'),

  /// Composant C4 L3 dans `DomainCatalog` (`C4ComponentNode`).
  c4Component('Composant C4'),

  /// Flux / interaction C4 dans `DomainCatalog` (`C4Relation`).
  c4Relation('Flux C4'),

  /// API exposée d'un Bounded Context (`BoundedContext.exposedApis`).
  exposedApi('API exposée'),

  /// Événement métier publié d'un Bounded Context (`BoundedContext.publishedEvents`).
  publishedEvent('Événement publié'),

  /// Endpoint entrant pré-rempli dans `DomainInboundEndpoints`.
  inboundEndpoint('Endpoint entrant'),

  /// Value Object du catalogue (`DomainCatalog.sharedValueObjects` ou `FunctionalDomain.valueObjects`).
  valueObject('Value Object'),

  /// Modèle, DTO, composant ou message dans `DomainContracts`.
  domainContract('Modèle / Contrat'),

  /// Appel REST / GraphQL / publication AsyncAPI dans `DomainOutboundMappings`.
  outboundCall('Appel sortant'),

  /// Cas d'usage applicatif CQRS dans `UseCaseOrchestrationSpec.useCases`.
  useCaseOrchestration('Use Case CQRS'),

  /// Saga d'orchestration / chorégraphie dans `UseCaseOrchestrationSpec.sagas`.
  orchestrationSaga('Saga'),

  /// Exigence non fonctionnelle (`NonFunctionalRequirement`).
  nfr('ENF'),

  /// Similitude d'architecture dans l'analyse d'impact (`ArchitectureSimilaritySpec`).
  impactSimilarity('Similitude'),

  /// Règle bleue d'Example Mapping (`ExampleMapRule`).
  exampleMapRule('Règle Example Map'),

  /// Question rouge d'Example Mapping (`ExampleMapQuestion`).
  exampleMapQuestion('Question Example Map'),

  /// Parcours utilisateur UX (`UxJourneySpec`).
  uxJourney('Parcours UX'),

  /// Route / nœud d'arborescence UX (`UxRouteNode`).
  uxRoute('Route UX'),

  /// Shell applicatif UX (`UxShellSpec`).
  uxShell('Shell UX'),

  /// Écran UX (`UxScreenSpec`).
  uxScreen('Écran UX'),

  /// Document / export UX (`UxDocumentSpec`).
  uxDocument('Document UX'),

  /// Suite de tests TDD (`TddTestSuiteSpec`).
  tddSuite('Suite TDD'),

  /// Profil TJM FinOps (`CostProfileRate`).
  costProfile('Profil TJM'),

  /// Lot Build WBS (`CostWbsItemSpec`).
  costWbsItem('Lot WBS'),

  /// Poste Run / Cloud OPEX (`CostRunItemSpec`).
  costRunItem('Poste Run'),

  /// Risque budgétaire TCO (`CostRiskItemSpec`).
  costRiskItem('Risque TCO');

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

/// Fiche immuable de provenance et de modération d'un artefact importé (Reverse
/// Spec / Reverse Design) ou modifié par l'IA.
@immutable
class ReverseSpecModerationEntry {
  /// Construit une entrée de modération.
  ReverseSpecModerationEntry({
    required this.artifactKind,
    required this.artifactId,
    this.status = ReverseSpecModerationStatus.pendingReview,
    this.origin = ReverseSpecModerationOrigin.reverseSpec,
    this.changeKind = ReverseSpecChangeKind.added,
    this.assessment = ReverseSpecAssessment.observed,
    this.sourceContext = '',
    List<String> evidenceRefs = const <String>[],
    this.reviewerNote = '',
    this.moderatedAt,
    Map<String, Object?>? deletedSnapshot,
    this.deletedLabel = '',
    this.deletedParentId = '',
    this.deletedIndex,
  }) : evidenceRefs = List<String>.unmodifiable(evidenceRefs),
       deletedSnapshot = deletedSnapshot == null
           ? null
           : _freezeJson(deletedSnapshot) as Map<String, Object?>;

  /// Catégorie d'artefact suivi.
  final ReverseSpecArtifactKind artifactKind;

  /// Identifiant de l'artefact dans le projet ou le catalogue Design.
  final String artifactId;

  /// Statut courant de modération.
  final ReverseSpecModerationStatus status;

  /// Origine de l'ajout ou de la modification (`reverseSpec`, `reverseDesign`, `ai`).
  final ReverseSpecModerationOrigin origin;

  /// Nature du changement (`added`, `modified` ou `deleted`).
  final ReverseSpecChangeKind changeKind;

  /// Niveau de certitude de l'audit source.
  final ReverseSpecAssessment assessment;

  /// Bounded Context d'origine (nom ou slug) ou étape IA source.
  final String sourceContext;

  /// Références concises aux preuves source (`fichier:lignes (symbole)`).
  final List<String> evidenceRefs;

  /// Note de relecture saisie par le modérateur.
  final String reviewerNote;

  /// Horodatage UTC de la dernière décision de modération.
  final DateTime? moderatedAt;

  /// Instantané JSON (`toJson()`) de l'artefact supprimé, permettant sa
  /// restauration tant que la suppression n'est pas confirmée.
  final Map<String, Object?>? deletedSnapshot;

  /// Libellé lisible de l'artefact supprimé (code · titre/nom).
  final String deletedLabel;

  /// Identifiant du parent pour un artefact imbriqué supprimé (story Example
  /// Mapping d'une règle/question, feature Gherkin d'un scénario).
  final String deletedParentId;

  /// Position d'origine de l'artefact supprimé dans sa liste.
  final int? deletedIndex;

  /// Vrai si l'entrée décrit une suppression restaurable.
  bool get isDeletion =>
      changeKind == ReverseSpecChangeKind.deleted && deletedSnapshot != null;

  /// Clé composite unique dans [ReverseSpecModerationRegistry].
  String get compositeKey =>
      ReverseSpecModerationRegistry.keyFor(artifactKind, artifactId);

  static Object? _freezeJson(Object? value) => switch (value) {
    Map() => Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final e in value.entries) '${e.key}': _freezeJson(e.value),
    }),
    List() => List<Object?>.unmodifiable(value.map(_freezeJson)),
    _ => value,
  };

  /// Retourne une copie modifiée.
  ReverseSpecModerationEntry copyWith({
    ReverseSpecModerationStatus? status,
    ReverseSpecModerationOrigin? origin,
    ReverseSpecChangeKind? changeKind,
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
    origin: origin ?? this.origin,
    changeKind: changeKind ?? this.changeKind,
    assessment: assessment ?? this.assessment,
    sourceContext: sourceContext ?? this.sourceContext,
    evidenceRefs: evidenceRefs ?? this.evidenceRefs,
    reviewerNote: reviewerNote ?? this.reviewerNote,
    moderatedAt: clearModeratedAt ? null : (moderatedAt ?? this.moderatedAt),
    deletedSnapshot: deletedSnapshot,
    deletedLabel: deletedLabel,
    deletedParentId: deletedParentId,
    deletedIndex: deletedIndex,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'artifactKind': artifactKind.name,
    'artifactId': artifactId,
    'status': status.name,
    if (origin != ReverseSpecModerationOrigin.reverseSpec)
      'origin': origin.name,
    if (changeKind != ReverseSpecChangeKind.added)
      'changeKind': changeKind.name,
    'assessment': assessment.name,
    if (sourceContext.isNotEmpty) 'sourceContext': sourceContext,
    if (evidenceRefs.isNotEmpty) 'evidenceRefs': evidenceRefs,
    if (reviewerNote.isNotEmpty) 'reviewerNote': reviewerNote,
    if (moderatedAt != null)
      'moderatedAt': moderatedAt!.toUtc().toIso8601String(),
    if (deletedSnapshot != null) 'deletedSnapshot': deletedSnapshot,
    if (deletedLabel.isNotEmpty) 'deletedLabel': deletedLabel,
    if (deletedParentId.isNotEmpty) 'deletedParentId': deletedParentId,
    if (deletedIndex != null) 'deletedIndex': deletedIndex,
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
      origin: ReverseSpecModerationOrigin.fromJson(raw['origin']),
      changeKind: ReverseSpecChangeKind.fromJson(raw['changeKind']),
      assessment: ReverseSpecAssessment.fromJson(raw['assessment']),
      sourceContext: (raw['sourceContext'] as String?)?.trim() ?? '',
      evidenceRefs: [
        if (raw['evidenceRefs'] is List)
          for (final item in raw['evidenceRefs'] as List)
            if (item is String && item.trim().isNotEmpty) item.trim(),
      ],
      reviewerNote: (raw['reviewerNote'] as String?)?.trim() ?? '',
      moderatedAt: rawDate is String ? DateTime.tryParse(rawDate) : null,
      deletedSnapshot: raw['deletedSnapshot'] is Map
          ? <String, Object?>{
              for (final e in (raw['deletedSnapshot'] as Map).entries)
                '${e.key}': e.value,
            }
          : null,
      deletedLabel: (raw['deletedLabel'] as String?)?.trim() ?? '',
      deletedParentId: (raw['deletedParentId'] as String?)?.trim() ?? '',
      deletedIndex: raw['deletedIndex'] is num
          ? (raw['deletedIndex'] as num).toInt()
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReverseSpecModerationEntry &&
          other.artifactKind == artifactKind &&
          other.artifactId == artifactId &&
          other.status == status &&
          other.origin == origin &&
          other.changeKind == changeKind &&
          other.assessment == assessment &&
          other.sourceContext == sourceContext &&
          listEquals(other.evidenceRefs, evidenceRefs) &&
          other.reviewerNote == reviewerNote &&
          other.moderatedAt == moderatedAt &&
          other.deletedLabel == deletedLabel &&
          other.deletedParentId == deletedParentId &&
          other.deletedIndex == deletedIndex &&
          _snapshotKey(other.deletedSnapshot) == _snapshotKey(deletedSnapshot);

  @override
  int get hashCode => Object.hash(
    artifactKind,
    artifactId,
    status,
    origin,
    changeKind,
    assessment,
    sourceContext,
    Object.hashAll(evidenceRefs),
    reviewerNote,
    moderatedAt,
    deletedLabel,
    deletedParentId,
    deletedIndex,
    _snapshotKey(deletedSnapshot),
  );

  static String? _snapshotKey(Map<String, Object?>? snapshot) =>
      snapshot == null ? null : jsonEncode(snapshot);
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

  /// Indique si ([kind], [artifactId]) possède une entrée en attente de modération.
  bool hasPendingFor(ReverseSpecArtifactKind kind, String artifactId) =>
      entryFor(kind, artifactId)?.status ==
      ReverseSpecModerationStatus.pendingReview;

  /// Retourne les suppressions restaurables encore en attente de modération
  /// pour [kinds].
  List<ReverseSpecModerationEntry> pendingDeletionsForKinds(
    Set<ReverseSpecArtifactKind> kinds,
  ) => [
    for (final e in entries.values)
      if (kinds.contains(e.artifactKind) &&
          e.isDeletion &&
          e.status == ReverseSpecModerationStatus.pendingReview)
        e,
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

  /// Supprime l'entrée associée à ([kind], [artifactId]), le cas échéant.
  ReverseSpecModerationRegistry withoutEntry(
    ReverseSpecArtifactKind kind,
    String artifactId,
  ) {
    final key = keyFor(kind, artifactId);
    if (!entries.containsKey(key)) return this;
    final next = Map<String, ReverseSpecModerationEntry>.from(entries)
      ..remove(key);
    return ReverseSpecModerationRegistry(entries: next);
  }

  /// Retourne une copie filtrée ne conservant que les entrées satisfaisant [test].
  ReverseSpecModerationRegistry whereEntries(
    bool Function(ReverseSpecModerationEntry entry) test,
  ) {
    var removed = false;
    final next = <String, ReverseSpecModerationEntry>{};
    for (final item in entries.entries) {
      if (test(item.value)) {
        next[item.key] = item.value;
      } else {
        removed = true;
      }
    }
    return removed ? ReverseSpecModerationRegistry(entries: next) : this;
  }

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

  /// Supprime du registre toutes les entrées déjà validées (`approved`)
  /// appartenant à [kinds] afin de désencombrer les ateliers après relecture.
  ReverseSpecModerationRegistry clearApprovedForKinds(
    Set<ReverseSpecArtifactKind> kinds,
  ) {
    if (kinds.isEmpty) return this;
    return whereEntries(
      (entry) =>
          !kinds.contains(entry.artifactKind) ||
          entry.status != ReverseSpecModerationStatus.approved,
    );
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

  /// Fusionne [other] en remplaçant systématiquement les entrées présentes dans
  /// [other] (réouvre donc en `pendingReview` un élément déjà validé lorsqu'il
  /// est modifié par l'IA ou par un nouvel import Reverse).
  ReverseSpecModerationRegistry mergeOverwriting(
    ReverseSpecModerationRegistry other,
  ) {
    if (other.isEmpty) return this;
    if (isEmpty) return other;
    return ReverseSpecModerationRegistry(
      entries: <String, ReverseSpecModerationEntry>{
        ...entries,
        ...other.entries,
      },
    );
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

/// Entrée de couverture persistée dans un [ReverseSpecAuditReport].
@immutable
class ReverseSpecAuditCoverageItem {
  /// Construit une entrée de couverture d'audit.
  const ReverseSpecAuditCoverageItem({
    required this.path,
    this.status = 'inspected',
    this.reason = '',
    this.boundedContextId = '',
  });

  /// Chemin relatif inspecté, partiellement inspecté, non inspecté ou exclu.
  final String path;

  /// Statut (`inspected`, `partial`, `notInspected`, `excluded`).
  final String status;

  /// Justification ou périmètre inspecté.
  final String reason;

  /// Bounded Context associé (si connu).
  final String boundedContextId;

  /// Sérialise l'entrée en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'status': status,
    if (reason.isNotEmpty) 'reason': reason,
    if (boundedContextId.isNotEmpty) 'boundedContextId': boundedContextId,
  };

  /// Désérialise depuis JSON.
  factory ReverseSpecAuditCoverageItem.fromJson(Object? raw) {
    final map = raw is Map ? raw : const <Object?, Object?>{};
    final rawStatus = (map['status'] as String?)?.trim() ?? '';
    final lowerStatus = rawStatus.toLowerCase();
    final normalizedStatus = rawStatus.isEmpty
        ? 'inspected'
        : (lowerStatus == 'partiallyinspected' ||
                  lowerStatus == 'partially_inspected'
              ? 'partial'
              : (lowerStatus == 'not_inspected' || lowerStatus == 'notinspected'
                    ? 'notInspected'
                    : rawStatus));
    return ReverseSpecAuditCoverageItem(
      path: (map['path'] as String?)?.trim() ?? '',
      status: normalizedStatus,
      reason: (map['reason'] as String?)?.trim() ?? '',
      boundedContextId: (map['boundedContextId'] as String?)?.trim() ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReverseSpecAuditCoverageItem &&
          other.path == path &&
          other.status == status &&
          other.reason == reason &&
          other.boundedContextId == boundedContextId;

  @override
  int get hashCode => Object.hash(path, status, reason, boundedContextId);
}

/// Rapport d'audit Reverse Spec persisté au niveau du projet (couverture
/// d'inspection, suites recommandées et compteurs de synthèse).
@immutable
class ReverseSpecAuditReport {
  /// Construit un rapport d'audit Reverse Spec immuable.
  ReverseSpecAuditReport({
    this.repository = '',
    this.revision = '',
    this.status = 'complete',
    this.executionMode = 'multiAgent',
    this.summary = '',
    this.importedAt,
    List<ReverseSpecAuditCoverageItem> coverage =
        const <ReverseSpecAuditCoverageItem>[],
    List<String> nextSteps = const <String>[],
    this.crossContextFlowsCount = 0,
    this.exposedApisCount = 0,
  }) : coverage = List<ReverseSpecAuditCoverageItem>.unmodifiable(coverage),
       nextSteps = List<String>.unmodifiable(nextSteps);

  /// Dépôt audité.
  final String repository;

  /// Branche ou commit inspecté (si connu).
  final String revision;

  /// Statut d'audit (`complete`, `partial`, `blocked`).
  final String status;

  /// Mode d'exécution (`multiAgent`, `sequential`).
  final String executionMode;

  /// Synthèse métier globale de l'audit.
  final String summary;

  /// Date UTC d'import dans SuperSpecForge.
  final DateTime? importedAt;

  /// Zones inspectées / non inspectées / exclues issues de `index.json`.
  final List<ReverseSpecAuditCoverageItem> coverage;

  /// Prochaines étapes recommandées par l'audit (`audit.nextSteps`).
  final List<String> nextSteps;

  /// Nombre de flux inter-contextes recensés lors de l'import.
  final int crossContextFlowsCount;

  /// Nombre de routes / APIs exposées recensées sur les contextes importés.
  final int exposedApisCount;

  /// Nombre de zones entièrement inspectées.
  int get inspectedCount =>
      coverage.where((c) => c.status == 'inspected').length;

  /// Nombre de zones partiellement inspectées.
  int get partialCount => coverage.where((c) => c.status == 'partial').length;

  /// Nombre de zones non inspectées.
  int get notInspectedCount => coverage
      .where((c) => c.status == 'notInspected' || c.status == 'not_inspected')
      .length;

  /// Nombre de zones exclues.
  int get excludedCount => coverage.where((c) => c.status == 'excluded').length;

  /// Indique si le rapport porte des informations utiles à afficher.
  bool get hasContent =>
      summary.trim().isNotEmpty ||
      coverage.isNotEmpty ||
      nextSteps.isNotEmpty ||
      repository.trim().isNotEmpty;

  /// Fusionne un nouvel import [other] dans ce rapport sans perdre la couverture
  /// ou les suites précédentes.
  ReverseSpecAuditReport merge(ReverseSpecAuditReport other) {
    final coverageByPath = <String, ReverseSpecAuditCoverageItem>{
      for (final c in coverage) '${c.path}::${c.boundedContextId}': c,
      for (final c in other.coverage) '${c.path}::${c.boundedContextId}': c,
    };
    final mergedNextSteps = <String>[
      ...nextSteps,
      for (final step in other.nextSteps)
        if (!nextSteps.contains(step)) step,
    ];
    return ReverseSpecAuditReport(
      repository: other.repository.isNotEmpty ? other.repository : repository,
      revision: other.revision.isNotEmpty ? other.revision : revision,
      status: other.status.isNotEmpty ? other.status : status,
      executionMode: other.executionMode.isNotEmpty
          ? other.executionMode
          : executionMode,
      summary: other.summary.isNotEmpty ? other.summary : summary,
      importedAt: other.importedAt ?? importedAt,
      coverage: coverageByPath.values.toList(growable: false),
      nextSteps: mergedNextSteps,
      crossContextFlowsCount: other.crossContextFlowsCount > 0
          ? other.crossContextFlowsCount
          : crossContextFlowsCount,
      exposedApisCount: other.exposedApisCount > 0
          ? other.exposedApisCount
          : exposedApisCount,
    );
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (repository.isNotEmpty) 'repository': repository,
    if (revision.isNotEmpty) 'revision': revision,
    'status': status,
    if (executionMode.isNotEmpty) 'executionMode': executionMode,
    if (summary.isNotEmpty) 'summary': summary,
    if (importedAt != null) 'importedAt': importedAt!.toUtc().toIso8601String(),
    if (coverage.isNotEmpty)
      'coverage': [for (final c in coverage) c.toJson()],
    if (nextSteps.isNotEmpty) 'nextSteps': nextSteps,
    if (crossContextFlowsCount > 0)
      'crossContextFlowsCount': crossContextFlowsCount,
    if (exposedApisCount > 0) 'exposedApisCount': exposedApisCount,
  };

  /// Désérialise depuis JSON (`null` si absent ou invalide).
  static ReverseSpecAuditReport? fromJsonOrNull(Object? raw) {
    if (raw is! Map) return null;
    final rawCoverage = raw['coverage'];
    final rawNextSteps = raw['nextSteps'];
    final importedAtRaw = raw['importedAt'] as String?;
    final report = ReverseSpecAuditReport(
      repository: (raw['repository'] as String?)?.trim() ?? '',
      revision: (raw['revision'] as String?)?.trim() ?? '',
      status: ((raw['status'] as String?)?.trim() ?? '').isEmpty
          ? 'complete'
          : (raw['status'] as String).trim(),
      executionMode: (raw['executionMode'] as String?)?.trim() ?? '',
      summary: (raw['summary'] as String?)?.trim() ?? '',
      importedAt: importedAtRaw == null
          ? null
          : DateTime.tryParse(importedAtRaw)?.toUtc(),
      coverage: [
        if (rawCoverage is List)
          for (final item in rawCoverage)
            ReverseSpecAuditCoverageItem.fromJson(item),
      ],
      nextSteps: [
        if (rawNextSteps is List)
          for (final item in rawNextSteps)
            if (item is String && item.trim().isNotEmpty) item.trim(),
      ],
      crossContextFlowsCount:
          (raw['crossContextFlowsCount'] as num?)?.toInt() ?? 0,
      exposedApisCount: (raw['exposedApisCount'] as num?)?.toInt() ?? 0,
    );
    return report.hasContent ? report : null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReverseSpecAuditReport &&
          other.repository == repository &&
          other.revision == revision &&
          other.status == status &&
          other.executionMode == executionMode &&
          other.summary == summary &&
          other.importedAt == importedAt &&
          listEquals(other.coverage, coverage) &&
          listEquals(other.nextSteps, nextSteps) &&
          other.crossContextFlowsCount == crossContextFlowsCount &&
          other.exposedApisCount == exposedApisCount;

  @override
  int get hashCode => Object.hash(
    repository,
    revision,
    status,
    executionMode,
    summary,
    importedAt,
    Object.hashAll(coverage),
    Object.hashAll(nextSteps),
    crossContextFlowsCount,
    exposedApisCount,
  );
}
