/// Modèles immuables de gestion des demandes d'exploitation et d'évolution Run
/// ([RunRequest], [RunRequestType], [RunRequestImpact], [RunImpactLevel],
/// [RunRequestLevel], [RunRequestStatus], [RunRequestLinks]).
library;

import 'package:flutter/foundation.dart';

import 'run_recurring_task.dart';
import 'three_amigos_session.dart';

/// Typologie métier et technique d'une demande gérée dans le Run.
enum RunRequestType {
  /// Interruption ou dégradation d'un service en exploitation.
  incident(
    'Incident',
    'INC',
    'Interruption ou dégradation de service nécessitant une intervention rapide.',
  ),

  /// Anomalie fonctionnelle ou technique non conforme aux spécifications.
  defect(
    'Defect',
    'DEF',
    'Anomalie ou régression comportementale constatée sur une fonctionnalité.',
  ),

  /// Nouvelle fonctionnalité ou évolution fonctionnelle / métier.
  productEnhancement(
    'Product Enhancement',
    'PROD',
    'Évolution fonctionnelle, amélioration UX ou nouvelle capacité produit.',
  ),

  /// Amélioration technique (performance, résilience, observabilité, outillage).
  technicalEnhancement(
    'Technical Enhancement',
    'TECH',
    'Amélioration technique, performance, sécurité, outillage ou observabilité.',
  ),

  /// Résorption de dette technique, refactoring ou montée de version.
  technicalDebt(
    'Technical Debt',
    'DEBT',
    'Refactoring, simplification, nettoyage ou montée de version structurée.',
  ),

  /// Décision ou évolution structurante d'architecture SI / contrats.
  architecture(
    'Architecture',
    'ARCH',
    'Évolution structurante d’architecture, urbanisme, découpage ou contrats.',
  ),

  /// Initiative, cas d'usage ou industrialisation IA / agents.
  aiInitiative(
    'AI Initiative',
    'AI',
    'Cas d’usage IA, automatisation intelligente, copilote ou agent métier.',
  );

  /// Construit un type de demande.
  const RunRequestType(this.label, this.shortCode, this.description);

  /// Libellé principal affiché dans l'UI et l'export YAML.
  final String label;

  /// Code court pour badges compacts.
  final String shortCode;

  /// Description explicative en français.
  final String description;

  /// Désérialise un type de demande depuis JSON (tolérant aux variantes).
  static RunRequestType fromJson(Object? raw) {
    if (raw is String) {
      final norm = _normalizeToken(raw);
      for (final value in values) {
        if (_normalizeToken(value.name) == norm ||
            _normalizeToken(value.label) == norm ||
            _normalizeToken(value.shortCode) == norm) {
          return value;
        }
      }
      if (norm == 'bug' || norm == 'anomalie') return RunRequestType.defect;
      if (norm == 'product' || norm == 'feature' || norm == 'evolutionproduit') {
        return RunRequestType.productEnhancement;
      }
      if (norm == 'technical' || norm == 'evolutiontechnique') {
        return RunRequestType.technicalEnhancement;
      }
      if (norm == 'debt' || norm == 'dettetechnique') {
        return RunRequestType.technicalDebt;
      }
      if (norm == 'arch' || norm == 'archi') {
        return RunRequestType.architecture;
      }
      if (norm == 'ai' || norm == 'ia' || norm == 'initiativeia') {
        return RunRequestType.aiInitiative;
      }
    }
    return RunRequestType.productEnhancement;
  }
}

/// Niveau d'impact (métier ou technique) sur 4 niveaux.
enum RunImpactLevel {
  /// Impact faible.
  low('Low', 'Faible', 1),

  /// Impact moyen.
  medium('Medium', 'Moyen', 2),

  /// Impact élevé.
  high('High', 'Élevé', 3),

  /// Impact critique (notamment sur incidents majeurs).
  critical('Critical', 'Critique', 4);

  /// Construit un niveau d'impact.
  const RunImpactLevel(this.yamlLabel, this.labelFr, this.weight);

  /// Libellé canonique utilisé en YAML (`Low`, `Medium`, `High`, `Critical`).
  final String yamlLabel;

  /// Libellé français affiché en infobulle ou légende.
  final String labelFr;

  /// Poids numérique ordonné (`1..4`).
  final int weight;

  /// Désérialise depuis JSON ou YAML.
  static RunImpactLevel fromJson(Object? raw) {
    if (raw is String) {
      final norm = _normalizeToken(raw);
      for (final value in values) {
        if (_normalizeToken(value.name) == norm ||
            _normalizeToken(value.yamlLabel) == norm ||
            _normalizeToken(value.labelFr) == norm) {
          return value;
        }
      }
      if (norm == 'bas' || norm == 'basse') return RunImpactLevel.low;
      if (norm == 'moyenne' || norm == 'modere' || norm == 'moderee') {
        return RunImpactLevel.medium;
      }
      if (norm == 'eleve' || norm == 'elevee' || norm == 'haut' || norm == 'haute') {
        return RunImpactLevel.high;
      }
      if (norm == 'critique' || norm == 'majeur' || norm == 'p1') {
        return RunImpactLevel.critical;
      }
    }
    return RunImpactLevel.medium;
  }
}

/// Niveau d'évaluation sur 3 niveaux (utilisé pour `complexity` et `risk`).
enum RunRequestLevel {
  /// Niveau faible.
  low('low', 'Low', 'Faible', 1),

  /// Niveau moyen.
  medium('medium', 'Medium', 'Moyen', 2),

  /// Niveau élevé.
  high('high', 'High', 'Élevé', 3);

  /// Construit un niveau 3 échelons.
  const RunRequestLevel(this.yamlValue, this.label, this.labelFr, this.weight);

  /// Valeur YAML minuscule (`low`, `medium`, `high`).
  final String yamlValue;

  /// Libellé court affiché (`Low`, `Medium`, `High`).
  final String label;

  /// Libellé français (`Faible`, `Moyen`, `Élevé`).
  final String labelFr;

  /// Poids numérique (`1..3`).
  final int weight;

  /// Désérialise depuis JSON ou YAML.
  static RunRequestLevel fromJson(Object? raw) {
    if (raw is String) {
      final norm = _normalizeToken(raw);
      for (final value in values) {
        if (_normalizeToken(value.name) == norm ||
            _normalizeToken(value.yamlValue) == norm ||
            _normalizeToken(value.labelFr) == norm) {
          return value;
        }
      }
      if (norm == 'bas' || norm == 'basse' || norm == 'simple') {
        return RunRequestLevel.low;
      }
      if (norm == 'moyenne' || norm == 'modere' || norm == 'moderee') {
        return RunRequestLevel.medium;
      }
      if (norm == 'eleve' ||
          norm == 'elevee' ||
          norm == 'haut' ||
          norm == 'haute' ||
          norm == 'critical' ||
          norm == 'critique') {
        return RunRequestLevel.high;
      }
    }
    return RunRequestLevel.medium;
  }
}

/// Évaluation croisée de l'impact métier (`business`) et technique (`technical`).
@immutable
class RunRequestImpact {
  /// Crée une évaluation d'impact.
  const RunRequestImpact({
    this.business = RunImpactLevel.medium,
    this.technical = RunImpactLevel.medium,
  });

  /// Impact par défaut (Moyen / Moyen).
  static const RunRequestImpact defaultImpact = RunRequestImpact();

  /// Impact métier / business (`Low` → `Critical`).
  final RunImpactLevel business;

  /// Impact technique / SI (`Low` → `Critical`).
  final RunImpactLevel technical;

  /// Plus haut niveau d'impact entre business et technique.
  RunImpactLevel get maxLevel =>
      business.weight >= technical.weight ? business : technical;

  /// Score combiné (`2..8`).
  int get combinedScore => business.weight + technical.weight;

  /// Copie modifiée.
  RunRequestImpact copyWith({
    RunImpactLevel? business,
    RunImpactLevel? technical,
  }) => RunRequestImpact(
    business: business ?? this.business,
    technical: technical ?? this.technical,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'business': business.name,
    'technical': technical.name,
  };

  /// Désérialise depuis JSON.
  factory RunRequestImpact.fromJson(Object? raw) {
    if (raw is! Map) return RunRequestImpact.defaultImpact;
    return RunRequestImpact(
      business: RunImpactLevel.fromJson(raw['business']),
      technical: RunImpactLevel.fromJson(raw['technical']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRequestImpact &&
      other.business == business &&
      other.technical == technical;

  @override
  int get hashCode => Object.hash(business, technical);
}

/// Statut de cycle de vie complet d'une demande Run.
enum RunRequestStatus {
  /// Demande nouvellement soumise, non encore triée.
  newRequest('Nouvelle', 'Nouvelle'),

  /// En cours d'analyse et de qualification.
  triage('Triage', 'Triage'),

  /// Impact, complexité, risque et périmètre validés.
  qualified('Qualifiée', 'Qualifiée'),

  /// Priorisée et planifiée pour traitement ou passage en Spec/Design.
  planned('Planifiée', 'Planifiée'),

  /// Prise en charge active par l'équipe.
  inProgress('En cours', 'En cours'),

  /// Traitée et clôturée avec succès.
  resolved('Résolue', 'Résolue'),

  /// Écartée ou clôturée sans suite.
  rejected('Rejetée', 'Rejetée');

  /// Construit un statut de demande.
  const RunRequestStatus(this.label, this.shortLabel);

  /// Libellé complet affiché en français.
  final String label;

  /// Libellé compact (colonne Kanban / badge).
  final String shortLabel;

  /// Vrai si le statut est final (`resolved` ou `rejected`).
  bool get isTerminal => this == resolved || this == rejected;

  /// Vrai si la demande est toujours active/ouverte.
  bool get isOpen => !isTerminal;

  /// Désérialise depuis JSON (tolérant aux variantes).
  static RunRequestStatus fromJson(Object? raw) {
    if (raw is String) {
      final norm = _normalizeToken(raw);
      for (final value in values) {
        if (_normalizeToken(value.name) == norm ||
            _normalizeToken(value.label) == norm) {
          return value;
        }
      }
      if (norm == 'new' || norm == 'open' || norm == 'ouverte') {
        return RunRequestStatus.newRequest;
      }
      if (norm == 'inprogress' || norm == 'active') {
        return RunRequestStatus.inProgress;
      }
      if (norm == 'done' || norm == 'closed' || norm == 'fermee') {
        return RunRequestStatus.resolved;
      }
      if (norm == 'declined' || norm == 'cancelled' || norm == 'annulee') {
        return RunRequestStatus.rejected;
      }
    }
    return RunRequestStatus.newRequest;
  }
}

/// Nature sémantique d'un lien typé entre deux demandes Run.
enum RunRequestLinkKind {
  /// Cette demande bloque la demande cible.
  blocks('Bloque', 'Est bloquée par'),

  /// Cette demande est bloquée par la demande cible.
  isBlockedBy('Est bloquée par', 'Bloque'),

  /// Cette demande provoque la demande cible (ex. dette → anomalie).
  causes('Provoque', 'Est provoquée par'),

  /// Cette demande est provoquée par la demande cible.
  causedBy('Est provoquée par', 'Provoque'),

  /// Cette demande duplique la demande cible.
  duplicates('Duplique', 'Est dupliquée par'),

  /// Relation générique entre deux demandes.
  relatesTo('Liée à', 'Liée à');

  /// Construit un type de lien entre demandes.
  const RunRequestLinkKind(this.label, this.inverseLabel);

  /// Libellé orienté (source → cible).
  final String label;

  /// Libellé inverse vu depuis la demande cible.
  final String inverseLabel;

  /// Retourne le type de lien symétrique/inverse.
  RunRequestLinkKind get inverse => switch (this) {
    RunRequestLinkKind.blocks => RunRequestLinkKind.isBlockedBy,
    RunRequestLinkKind.isBlockedBy => RunRequestLinkKind.blocks,
    RunRequestLinkKind.causes => RunRequestLinkKind.causedBy,
    RunRequestLinkKind.causedBy => RunRequestLinkKind.causes,
    RunRequestLinkKind.duplicates => RunRequestLinkKind.duplicates,
    RunRequestLinkKind.relatesTo => RunRequestLinkKind.relatesTo,
  };

  /// Désérialise depuis JSON.
  static RunRequestLinkKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = _normalizeToken(raw);
      for (final value in values) {
        if (_normalizeToken(value.name) == norm ||
            _normalizeToken(value.label) == norm) {
          return value;
        }
      }
      if (norm == 'blockedby') return RunRequestLinkKind.isBlockedBy;
      if (norm == 'duplicate') return RunRequestLinkKind.duplicates;
      if (norm == 'relates' || norm == 'related') {
        return RunRequestLinkKind.relatesTo;
      }
    }
    return RunRequestLinkKind.relatesTo;
  }
}

/// Lien typé orienté d'une demande Run vers une autre demande [targetRequestId].
@immutable
class RunRequestRelation {
  /// Crée une relation typée entre demandes.
  const RunRequestRelation({
    required this.targetRequestId,
    this.kind = RunRequestLinkKind.relatesTo,
  });

  /// Identifiant de la demande Run cible.
  final String targetRequestId;

  /// Nature du lien (`blocks`, `isBlockedBy`, `causes`, `causedBy`, `duplicates`, `relatesTo`).
  final RunRequestLinkKind kind;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'targetRequestId': targetRequestId,
    'kind': kind.name,
  };

  /// Désérialise depuis JSON.
  factory RunRequestRelation.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Relation de demande Run JSON invalide.');
    }
    return RunRequestRelation(
      targetRequestId: (raw['targetRequestId'] as String? ?? '').trim(),
      kind: RunRequestLinkKind.fromJson(raw['kind']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRequestRelation &&
      other.targetRequestId == targetRequestId &&
      other.kind == kind;

  @override
  int get hashCode => Object.hash(targetRequestId, kind);
}

/// Sous-tâche / élément de checklist de résolution d'une demande Run.
@immutable
class RunRequestSubtask {
  /// Crée une sous-tâche.
  const RunRequestSubtask({
    required this.id,
    required this.title,
    this.done = false,
    this.owner = '',
    this.wizardTarget,
  });

  /// Identifiant unique de la sous-tâche.
  final String id;

  /// Libellé de l'action à réaliser.
  final String title;

  /// Indique si la sous-tâche est achevée.
  final bool done;

  /// Responsable optionnel.
  final String owner;

  /// Atelier / wizard `super_spec_forge` explicitement associé à cette sous-tâche.
  final SpecForgeTaskTarget? wizardTarget;

  /// Retourne l'atelier explicitement lié s'il existe, sinon les ateliers
  /// suggérés automatiquement à partir du libellé, du rôle et du ticket parent.
  List<SpecForgeTaskTarget> effectiveWizardTargets([
    RunRequest? parentRequest,
  ]) {
    if (wizardTarget != null) {
      return <SpecForgeTaskTarget>[wizardTarget!];
    }
    return SpecForgeTaskTarget.suggestForSubtask(
      title: title,
      owner: owner,
      parentRequest: parentRequest,
    );
  }

  /// Valide les invariants de la sous-tâche.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de sous-tâche requis.');
    }
    if (title.trim().isEmpty) {
      throw const FormatException('Titre de sous-tâche requis.');
    }
  }

  /// Copie modifiée.
  RunRequestSubtask copyWith({
    String? id,
    String? title,
    bool? done,
    String? owner,
    SpecForgeTaskTarget? wizardTarget,
    bool clearWizardTarget = false,
  }) => RunRequestSubtask(
    id: id ?? this.id,
    title: title ?? this.title,
    done: done ?? this.done,
    owner: owner ?? this.owner,
    wizardTarget: clearWizardTarget ? null : (wizardTarget ?? this.wizardTarget),
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'done': done,
    if (owner.trim().isNotEmpty) 'owner': owner.trim(),
    if (wizardTarget != null) 'wizardTarget': wizardTarget!.name,
  };

  /// Désérialise depuis JSON.
  factory RunRequestSubtask.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Sous-tâche JSON invalide.');
    }
    return RunRequestSubtask(
      id: (raw['id'] as String? ?? '').trim(),
      title: (raw['title'] as String? ?? '').trim(),
      done: raw['done'] == true,
      owner: (raw['owner'] as String? ?? '').trim(),
      wizardTarget: SpecForgeTaskTarget.fromJson(raw['wizardTarget']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRequestSubtask &&
      other.id == id &&
      other.title == title &&
      other.done == done &&
      other.owner == owner &&
      other.wizardTarget == wizardTarget;

  @override
  int get hashCode => Object.hash(id, title, done, owner, wizardTarget);
}

/// Nature d'une entrée dans le journal d'activité & commentaires d'une demande.
enum RunRequestActivityKind {
  /// Création initiale de la demande.
  created('Création'),

  /// Commentaire libre de triage ou suivi.
  comment('Commentaire'),

  /// Transition de statut de cycle de vie.
  statusChange('Statut'),

  /// Modification de qualification (type, impact, complexité, risque).
  qualificationChange('Qualification'),

  /// Ajout, validation ou suppression d'une sous-tâche.
  subtaskChange('Sous-tâche'),

  /// Lien typé ou passerelle Spec / ADR / Run.
  linkChange('Lien / Passerelle'),

  /// Session ou synthèse d'atelier Three Amigos appliquée au brief.
  threeAmigos('Three Amigos');

  /// Construit un type d'activité.
  const RunRequestActivityKind(this.label);

  /// Libellé français.
  final String label;

  /// Désérialise depuis JSON.
  static RunRequestActivityKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = _normalizeToken(raw);
      for (final value in values) {
        if (_normalizeToken(value.name) == norm) return value;
      }
    }
    return RunRequestActivityKind.comment;
  }
}

/// Entrée horodatée du fil d'activité et commentaires de triage d'une demande.
@immutable
class RunRequestActivityEntry {
  /// Crée une entrée d'activité.
  RunRequestActivityEntry({
    required this.id,
    required this.kind,
    required this.message,
    this.author = 'Équipe Run',
    DateTime? timestamp,
  }) : timestamp = (timestamp ?? DateTime.now()).toUtc();

  /// Identifiant unique de l'entrée.
  final String id;

  /// Nature de l'événement ou commentaire.
  final RunRequestActivityKind kind;

  /// Auteur ou rôle ayant déclenché l'action.
  final String author;

  /// Message lisible en français.
  final String message;

  /// Horodatage UTC.
  final DateTime timestamp;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
    'author': author,
    'message': message,
    'timestamp': timestamp.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory RunRequestActivityEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Entrée d’activité JSON invalide.');
    }
    final rawTs = raw['timestamp'];
    return RunRequestActivityEntry(
      id: (raw['id'] as String? ?? '').trim(),
      kind: RunRequestActivityKind.fromJson(raw['kind']),
      author: (raw['author'] as String? ?? 'Équipe Run').trim(),
      message: (raw['message'] as String? ?? '').trim(),
      timestamp: rawTs is String && rawTs.trim().isNotEmpty
          ? (DateTime.tryParse(rawTs)?.toUtc() ?? DateTime.now().toUtc())
          : DateTime.now().toUtc(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRequestActivityEntry &&
      other.id == id &&
      other.kind == kind &&
      other.author == author &&
      other.message == message &&
      other.timestamp == timestamp;

  @override
  int get hashCode => Object.hash(id, kind, author, message, timestamp);
}

/// Champs contextuels adaptés à la typologie [RunRequestType] de la demande.
@immutable
class RunRequestTypeDetails {
  /// Crée un bloc de détails contextuels typés.
  const RunRequestTypeDetails({
    this.incidentSeverity = '',
    this.incidentStartedAt,
    this.affectedUsers = '',
    this.workaround = '',
    this.rootCause = '',
    this.reproductionSteps = '',
    this.expectedBehavior = '',
    this.actualBehavior = '',
    this.affectedVersion = '',
    this.businessValue = '',
    this.targetUsers = '',
    this.successMetrics = '',
    this.currentPainPoint = '',
    this.targetApproach = '',
    this.estimatedEffortDays,
    this.architecturalDrivers = '',
    this.impactedContracts = '',
    this.migrationStrategy = '',
    this.aiUseCase = '',
    this.dataPrivacyPii = '',
    this.humanInTheLoop = true,
    this.evaluationMetrics = '',
  });

  /// Détails vides.
  static const RunRequestTypeDetails empty = RunRequestTypeDetails();

  // --- Incident ---
  /// Sévérité opérationnelle (`SEV1`, `SEV2`, `SEV3`, `SEV4`).
  final String incidentSeverity;

  /// Horodatage UTC de début d'incident (pour le calcul du MTTR).
  final DateTime? incidentStartedAt;

  /// Population ou volume d'utilisateurs impactés.
  final String affectedUsers;

  /// Contournement immédiat mis en place.
  final String workaround;

  /// Cause racine identifiée ou suspectée.
  final String rootCause;

  // --- Defect ---
  /// Étapes de reproduction de l'anomalie.
  final String reproductionSteps;

  /// Comportement attendu.
  final String expectedBehavior;

  /// Comportement observé.
  final String actualBehavior;

  /// Version / release impactée.
  final String affectedVersion;

  // --- Product Enhancement ---
  /// Valeur métier attendue (CA, rétention, efficacité).
  final String businessValue;

  /// Personas ou utilisateurs cibles.
  final String targetUsers;

  /// Indicateurs de succès produit (KPI).
  final String successMetrics;

  // --- Technical Enhancement & Technical Debt ---
  /// Irritant ou limitation technique actuelle.
  final String currentPainPoint;

  /// Approche technique ou plan de refactoring cible.
  final String targetApproach;

  /// Effort estimé en jours-homme (optionnel).
  final double? estimatedEffortDays;

  // --- Architecture ---
  /// Drivers architecturaux (scalabilité, résilience, découplage…).
  final String architecturalDrivers;

  /// Contrats API, événements ou schémas impactés.
  final String impactedContracts;

  /// Stratégie de migration / coexistence.
  final String migrationStrategy;

  // --- AI Initiative ---
  /// Cas d'usage IA / agent visé.
  final String aiUseCase;

  /// Contraintes de confidentialité, PII, sécurité et conformité IA.
  final String dataPrivacyPii;

  /// Validation humaine obligatoire dans la boucle (Human-in-the-loop).
  final bool humanInTheLoop;

  /// Métriques d'évaluation qualité/précision/latence du modèle.
  final String evaluationMetrics;

  /// Indique si aucun champ contextuel n'est renseigné pour [type].
  bool isEmptyFor(RunRequestType type) => switch (type) {
    RunRequestType.incident =>
      incidentSeverity.isEmpty &&
          incidentStartedAt == null &&
          affectedUsers.isEmpty &&
          workaround.isEmpty &&
          rootCause.isEmpty,
    RunRequestType.defect =>
      reproductionSteps.isEmpty &&
          expectedBehavior.isEmpty &&
          actualBehavior.isEmpty &&
          affectedVersion.isEmpty,
    RunRequestType.productEnhancement =>
      businessValue.isEmpty && targetUsers.isEmpty && successMetrics.isEmpty,
    RunRequestType.technicalEnhancement || RunRequestType.technicalDebt =>
      currentPainPoint.isEmpty &&
          targetApproach.isEmpty &&
          estimatedEffortDays == null,
    RunRequestType.architecture =>
      architecturalDrivers.isEmpty &&
          impactedContracts.isEmpty &&
          migrationStrategy.isEmpty,
    RunRequestType.aiInitiative =>
      aiUseCase.isEmpty &&
          dataPrivacyPii.isEmpty &&
          evaluationMetrics.isEmpty,
  };

  /// Retourne les couples (libellé, valeur) renseignés pour [type].
  List<({String label, String value})> entriesFor(RunRequestType type) {
    final raw = switch (type) {
      RunRequestType.incident => <({String label, String value})>[
        (label: 'Sévérité', value: incidentSeverity),
        (
          label: 'Début d’incident (UTC)',
          value: incidentStartedAt?.toUtc().toIso8601String() ?? '',
        ),
        (label: 'Utilisateurs impactés', value: affectedUsers),
        (label: 'Contournement', value: workaround),
        (label: 'Cause racine', value: rootCause),
      ],
      RunRequestType.defect => <({String label, String value})>[
        (label: 'Version affectée', value: affectedVersion),
        (label: 'Étapes de reproduction', value: reproductionSteps),
        (label: 'Comportement attendu', value: expectedBehavior),
        (label: 'Comportement observé', value: actualBehavior),
      ],
      RunRequestType.productEnhancement => <({String label, String value})>[
        (label: 'Valeur métier', value: businessValue),
        (label: 'Utilisateurs cibles', value: targetUsers),
        (label: 'Métriques de succès', value: successMetrics),
      ],
      RunRequestType.technicalEnhancement ||
      RunRequestType.technicalDebt => <({String label, String value})>[
        (label: 'Irritant / dette actuelle', value: currentPainPoint),
        (label: 'Approche / refactoring cible', value: targetApproach),
        (
          label: 'Effort estimé (j/h)',
          value: estimatedEffortDays == null
              ? ''
              : (estimatedEffortDays == estimatedEffortDays!.roundToDouble()
                    ? '${estimatedEffortDays!.round()} j'
                    : '${estimatedEffortDays!.toStringAsFixed(1)} j'),
        ),
      ],
      RunRequestType.architecture => <({String label, String value})>[
        (label: 'Drivers architecturaux', value: architecturalDrivers),
        (label: 'Contrats / API impactés', value: impactedContracts),
        (label: 'Stratégie de migration', value: migrationStrategy),
      ],
      RunRequestType.aiInitiative => <({String label, String value})>[
        (label: 'Cas d’usage IA', value: aiUseCase),
        (label: 'Gouvernance / Données PII', value: dataPrivacyPii),
        (
          label: 'Validation humaine (HITL)',
          value: humanInTheLoop ? 'Obligatoire' : 'Optionnelle / autonome',
        ),
        (label: 'Métriques d’évaluation', value: evaluationMetrics),
      ],
    };
    return [
      for (final e in raw)
        if (e.value.trim().isNotEmpty) e,
    ];
  }

  /// Copie modifiée.
  RunRequestTypeDetails copyWith({
    String? incidentSeverity,
    DateTime? incidentStartedAt,
    bool clearIncidentStartedAt = false,
    String? affectedUsers,
    String? workaround,
    String? rootCause,
    String? reproductionSteps,
    String? expectedBehavior,
    String? actualBehavior,
    String? affectedVersion,
    String? businessValue,
    String? targetUsers,
    String? successMetrics,
    String? currentPainPoint,
    String? targetApproach,
    double? estimatedEffortDays,
    bool clearEstimatedEffortDays = false,
    String? architecturalDrivers,
    String? impactedContracts,
    String? migrationStrategy,
    String? aiUseCase,
    String? dataPrivacyPii,
    bool? humanInTheLoop,
    String? evaluationMetrics,
  }) => RunRequestTypeDetails(
    incidentSeverity: incidentSeverity ?? this.incidentSeverity,
    incidentStartedAt: clearIncidentStartedAt
        ? null
        : (incidentStartedAt ?? this.incidentStartedAt),
    affectedUsers: affectedUsers ?? this.affectedUsers,
    workaround: workaround ?? this.workaround,
    rootCause: rootCause ?? this.rootCause,
    reproductionSteps: reproductionSteps ?? this.reproductionSteps,
    expectedBehavior: expectedBehavior ?? this.expectedBehavior,
    actualBehavior: actualBehavior ?? this.actualBehavior,
    affectedVersion: affectedVersion ?? this.affectedVersion,
    businessValue: businessValue ?? this.businessValue,
    targetUsers: targetUsers ?? this.targetUsers,
    successMetrics: successMetrics ?? this.successMetrics,
    currentPainPoint: currentPainPoint ?? this.currentPainPoint,
    targetApproach: targetApproach ?? this.targetApproach,
    estimatedEffortDays: clearEstimatedEffortDays
        ? null
        : (estimatedEffortDays ?? this.estimatedEffortDays),
    architecturalDrivers: architecturalDrivers ?? this.architecturalDrivers,
    impactedContracts: impactedContracts ?? this.impactedContracts,
    migrationStrategy: migrationStrategy ?? this.migrationStrategy,
    aiUseCase: aiUseCase ?? this.aiUseCase,
    dataPrivacyPii: dataPrivacyPii ?? this.dataPrivacyPii,
    humanInTheLoop: humanInTheLoop ?? this.humanInTheLoop,
    evaluationMetrics: evaluationMetrics ?? this.evaluationMetrics,
  );

  /// Sérialise uniquement les champs non vides en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (incidentSeverity.isNotEmpty) 'incidentSeverity': incidentSeverity,
    if (incidentStartedAt != null)
      'incidentStartedAt': incidentStartedAt!.toUtc().toIso8601String(),
    if (affectedUsers.isNotEmpty) 'affectedUsers': affectedUsers,
    if (workaround.isNotEmpty) 'workaround': workaround,
    if (rootCause.isNotEmpty) 'rootCause': rootCause,
    if (reproductionSteps.isNotEmpty) 'reproductionSteps': reproductionSteps,
    if (expectedBehavior.isNotEmpty) 'expectedBehavior': expectedBehavior,
    if (actualBehavior.isNotEmpty) 'actualBehavior': actualBehavior,
    if (affectedVersion.isNotEmpty) 'affectedVersion': affectedVersion,
    if (businessValue.isNotEmpty) 'businessValue': businessValue,
    if (targetUsers.isNotEmpty) 'targetUsers': targetUsers,
    if (successMetrics.isNotEmpty) 'successMetrics': successMetrics,
    if (currentPainPoint.isNotEmpty) 'currentPainPoint': currentPainPoint,
    if (targetApproach.isNotEmpty) 'targetApproach': targetApproach,
    if (estimatedEffortDays != null) 'estimatedEffortDays': estimatedEffortDays,
    if (architecturalDrivers.isNotEmpty)
      'architecturalDrivers': architecturalDrivers,
    if (impactedContracts.isNotEmpty) 'impactedContracts': impactedContracts,
    if (migrationStrategy.isNotEmpty) 'migrationStrategy': migrationStrategy,
    if (aiUseCase.isNotEmpty) 'aiUseCase': aiUseCase,
    if (dataPrivacyPii.isNotEmpty) 'dataPrivacyPii': dataPrivacyPii,
    if (!humanInTheLoop) 'humanInTheLoop': humanInTheLoop,
    if (evaluationMetrics.isNotEmpty) 'evaluationMetrics': evaluationMetrics,
  };

  /// Désérialise depuis JSON.
  factory RunRequestTypeDetails.fromJson(Object? raw) {
    if (raw is! Map) return RunRequestTypeDetails.empty;
    String s(String key) => (raw[key] as String? ?? '').trim();
    final rawStart = raw['incidentStartedAt'];
    final rawEffort = raw['estimatedEffortDays'];
    final effort = rawEffort is num
        ? rawEffort.toDouble()
        : (rawEffort is String ? double.tryParse(rawEffort.trim()) : null);
    return RunRequestTypeDetails(
      incidentSeverity: s('incidentSeverity'),
      incidentStartedAt: rawStart is String && rawStart.trim().isNotEmpty
          ? DateTime.tryParse(rawStart)?.toUtc()
          : null,
      affectedUsers: s('affectedUsers'),
      workaround: s('workaround'),
      rootCause: s('rootCause'),
      reproductionSteps: s('reproductionSteps'),
      expectedBehavior: s('expectedBehavior'),
      actualBehavior: s('actualBehavior'),
      affectedVersion: s('affectedVersion'),
      businessValue: s('businessValue'),
      targetUsers: s('targetUsers'),
      successMetrics: s('successMetrics'),
      currentPainPoint: s('currentPainPoint'),
      targetApproach: s('targetApproach'),
      estimatedEffortDays: effort != null && effort >= 0 ? effort : null,
      architecturalDrivers: s('architecturalDrivers'),
      impactedContracts: s('impactedContracts'),
      migrationStrategy: s('migrationStrategy'),
      aiUseCase: s('aiUseCase'),
      dataPrivacyPii: s('dataPrivacyPii'),
      humanInTheLoop: raw['humanInTheLoop'] != false,
      evaluationMetrics: s('evaluationMetrics'),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRequestTypeDetails &&
      other.incidentSeverity == incidentSeverity &&
      other.incidentStartedAt == incidentStartedAt &&
      other.affectedUsers == affectedUsers &&
      other.workaround == workaround &&
      other.rootCause == rootCause &&
      other.reproductionSteps == reproductionSteps &&
      other.expectedBehavior == expectedBehavior &&
      other.actualBehavior == actualBehavior &&
      other.affectedVersion == affectedVersion &&
      other.businessValue == businessValue &&
      other.targetUsers == targetUsers &&
      other.successMetrics == successMetrics &&
      other.currentPainPoint == currentPainPoint &&
      other.targetApproach == targetApproach &&
      other.estimatedEffortDays == estimatedEffortDays &&
      other.architecturalDrivers == architecturalDrivers &&
      other.impactedContracts == impactedContracts &&
      other.migrationStrategy == migrationStrategy &&
      other.aiUseCase == aiUseCase &&
      other.dataPrivacyPii == dataPrivacyPii &&
      other.humanInTheLoop == humanInTheLoop &&
      other.evaluationMetrics == evaluationMetrics;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    incidentSeverity,
    incidentStartedAt,
    affectedUsers,
    workaround,
    rootCause,
    reproductionSteps,
    expectedBehavior,
    actualBehavior,
    affectedVersion,
    businessValue,
    targetUsers,
    successMetrics,
    currentPainPoint,
    targetApproach,
    estimatedEffortDays,
    architecturalDrivers,
    impactedContracts,
    migrationStrategy,
    aiUseCase,
    dataPrivacyPii,
    humanInTheLoop,
    evaluationMetrics,
  ]);
}

/// Vue rapide / filtre sauvegardé réutilisable dans l'atelier Demandes Run.
@immutable
class RunRequestSavedView {
  /// Crée une vue de filtre sauvegardée.
  const RunRequestSavedView({
    required this.id,
    required this.name,
    this.query = '',
    this.type,
    this.status,
    this.onlyOpen = false,
    this.businessImpact,
    this.technicalImpact,
    this.complexity,
    this.risk,
    this.onlyBlocked = false,
    this.onlySlaBreached = false,
    this.onlyMissingAdr = false,
    this.minStagnantDays,
  });

  /// Identifiant stable de la vue.
  final String id;

  /// Nom affiché sur la puce de filtre rapide.
  final String name;

  /// Recherche texte optionnelle.
  final String query;

  /// Filtre par type.
  final RunRequestType? type;

  /// Filtre par statut.
  final RunRequestStatus? status;

  /// Limiter aux demandes ouvertes.
  final bool onlyOpen;

  /// Filtre par impact business.
  final RunImpactLevel? businessImpact;

  /// Filtre par impact technique.
  final RunImpactLevel? technicalImpact;

  /// Filtre par complexité.
  final RunRequestLevel? complexity;

  /// Filtre par risque.
  final RunRequestLevel? risk;

  /// Limiter aux demandes bloquées.
  final bool onlyBlocked;

  /// Limiter aux demandes hors SLA.
  final bool onlySlaBreached;

  /// Limiter aux demandes nécessitant un ADR non encore lié.
  final bool onlyMissingAdr;

  /// Seuil minimal de stagnation en jours dans le statut courant.
  final int? minStagnantDays;

  /// Valide la vue sauvegardée.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de vue sauvegardée requis.');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('Nom de vue sauvegardée requis.');
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (query.isNotEmpty) 'query': query,
    if (type != null) 'type': type!.name,
    if (status != null) 'status': status!.name,
    if (onlyOpen) 'onlyOpen': onlyOpen,
    if (businessImpact != null) 'businessImpact': businessImpact!.name,
    if (technicalImpact != null) 'technicalImpact': technicalImpact!.name,
    if (complexity != null) 'complexity': complexity!.name,
    if (risk != null) 'risk': risk!.name,
    if (onlyBlocked) 'onlyBlocked': onlyBlocked,
    if (onlySlaBreached) 'onlySlaBreached': onlySlaBreached,
    if (onlyMissingAdr) 'onlyMissingAdr': onlyMissingAdr,
    if (minStagnantDays != null) 'minStagnantDays': minStagnantDays,
  };

  /// Désérialise depuis JSON.
  factory RunRequestSavedView.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Vue sauvegardée JSON invalide.');
    }
    final rawDays = raw['minStagnantDays'];
    return RunRequestSavedView(
      id: (raw['id'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      query: (raw['query'] as String? ?? '').trim(),
      type: raw['type'] is String ? RunRequestType.fromJson(raw['type']) : null,
      status: raw['status'] is String
          ? RunRequestStatus.fromJson(raw['status'])
          : null,
      onlyOpen: raw['onlyOpen'] == true,
      businessImpact: raw['businessImpact'] is String
          ? RunImpactLevel.fromJson(raw['businessImpact'])
          : null,
      technicalImpact: raw['technicalImpact'] is String
          ? RunImpactLevel.fromJson(raw['technicalImpact'])
          : null,
      complexity: raw['complexity'] is String
          ? RunRequestLevel.fromJson(raw['complexity'])
          : null,
      risk: raw['risk'] is String ? RunRequestLevel.fromJson(raw['risk']) : null,
      onlyBlocked: raw['onlyBlocked'] == true,
      onlySlaBreached: raw['onlySlaBreached'] == true,
      onlyMissingAdr: raw['onlyMissingAdr'] == true,
      minStagnantDays: rawDays is int && rawDays > 0 ? rawDays : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRequestSavedView &&
      other.id == id &&
      other.name == name &&
      other.query == query &&
      other.type == type &&
      other.status == status &&
      other.onlyOpen == onlyOpen &&
      other.businessImpact == businessImpact &&
      other.technicalImpact == technicalImpact &&
      other.complexity == complexity &&
      other.risk == risk &&
      other.onlyBlocked == onlyBlocked &&
      other.onlySlaBreached == onlySlaBreached &&
      other.onlyMissingAdr == onlyMissingAdr &&
      other.minStagnantDays == minStagnantDays;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    query,
    type,
    status,
    onlyOpen,
    businessImpact,
    technicalImpact,
    complexity,
    risk,
    onlyBlocked,
    onlySlaBreached,
    onlyMissingAdr,
    minStagnantDays,
  );
}

/// Espace fonctionnel de `super_spec_forge` auquel appartient un wizard ou une page.
enum SpecForgeTaskSpace {
  /// Ateliers et référentiels Spec.
  spec('Spec'),

  /// Modélisation et architecture Design.
  design('Design'),

  /// Réalisation, stacks et prompts Build.
  build('Build'),

  /// Exploitation et remédiation Run.
  run('Run'),

  /// Assistant transverse IA.
  ai('IA');

  /// Construit un espace.
  const SpecForgeTaskSpace(this.label);

  /// Libellé court affiché en badge.
  final String label;
}

/// Wizard ou page de `super_spec_forge` permettant de réaliser ou instruire
/// une demande (`RunRequest`).
enum SpecForgeTaskTarget {
  /// Wizard Spec : cadrage, Event Storming, objets métiers & règles RG-xxx.
  specWizard(
    label: 'Wizard Spec (Règles & Objets)',
    shortLabel: 'Wizard Spec',
    space: SpecForgeTaskSpace.spec,
    description:
        'Cadrer la vision, les exigences, l’Event Storming, les objets métiers et les règles de gestion RG-xxx.',
    requiresProject: true,
  ),

  /// Wizard UX : parcours utilisateurs, navigation, shell et écrans.
  specUxWizard(
    label: 'Wizard UX & Parcours',
    shortLabel: 'Wizard UX',
    space: SpecForgeTaskSpace.spec,
    description:
        'Concevoir les parcours utilisateurs, l’arborescence de navigation, le shell et les écrans.',
    requiresProject: true,
  ),

  /// Wizard QA : fixtures aux bornes, scénarios BDD Gherkin & suites TDD.
  specQaWizard(
    label: 'Wizard BDD / Gherkin & TDD',
    shortLabel: 'BDD & TDD',
    space: SpecForgeTaskSpace.spec,
    description:
        'Définir les jeux de fixtures, les scénarios d’acceptation Gherkin et les matrices de tests TDD.',
    requiresProject: true,
  ),

  /// Revue & Audit projet 360° (cohérence, dérive & décision Go / No-Go).
  specProjectAudit(
    label: 'Revue & Audit projet 360°',
    shortLabel: 'Audit 360°',
    space: SpecForgeTaskSpace.spec,
    description:
        'Auditer la cohérence inter-features, détecter la dérive Spec ↔ Design et valider le Go / No-Go.',
    requiresProject: true,
  ),

  /// Estimation de coût IT (WBS PERT, Run/OPEX & TCO).
  specCostWizard(
    label: 'Estimation de coût IT (PERT & TCO)',
    shortLabel: 'Coûts & TCO',
    space: SpecForgeTaskSpace.spec,
    description:
        'Chiffrer l’effort en jours-homme (PERT), le gain IA, les coûts Run/LLM et le TCO.',
    requiresProject: true,
  ),

  /// Portefeuille Initiatives & découpage en Features (FEAT).
  specInitiatives(
    label: 'Initiatives & Features (FEAT)',
    shortLabel: 'Initiatives',
    space: SpecForgeTaskSpace.spec,
    description:
        'Organiser le portefeuille d’initiatives et découper l’évolution en Features pilotables.',
    requiresProject: true,
  ),

  /// Rétro-spécification métier en lecture seule sur le code source existant.
  specReverseSpec(
    label: 'Reverse Spec (code source)',
    shortLabel: 'Reverse Spec',
    space: SpecForgeTaskSpace.spec,
    description:
        'Extraire les règles de gestion, objets et parcours existants depuis le code source.',
  ),

  /// Glossaire terminologique d'entreprise.
  specCompanyGlossary(
    label: 'Glossaire d’entreprise',
    shortLabel: 'Glossaire',
    space: SpecForgeTaskSpace.spec,
    description:
        'Unifier les définitions métiers partagées entre tous les projets et équipes.',
  ),

  /// Dictionnaire technique & conventions de modélisation.
  specModelingDictionary(
    label: 'Dictionnaire technique & Modèle',
    shortLabel: 'Dico. tech.',
    space: SpecForgeTaskSpace.design,
    description:
        'Définir les conventions techniques globales (Id, Ref, Code, dates, booléens).',
  ),

  /// Gestion des domaines applicatifs, environnements et secrets.
  designDomainManagement(
    label: 'Domaines, Env. & Secrets',
    shortLabel: 'Domaines & Env.',
    space: SpecForgeTaskSpace.design,
    description:
        'Configurer les domaines applicatifs, les environnements logiques et les secrets chiffrés.',
  ),

  /// Catalogue des applicatifs, BFF, services et capabilities.
  designSystemsServices(
    label: 'Applicatifs & Services',
    shortLabel: 'Applicatifs',
    space: SpecForgeTaskSpace.design,
    description:
        'Cartographier les fronts, BFF, microservices et capabilities métier.',
  ),

  /// Urbanisme & Cartographie SI (Capability Map, Bounded Contexts, Context Map, C4).
  designContextMap(
    label: 'Urbanisme & Context Map DDD / C4',
    shortLabel: 'Context Map / C4',
    space: SpecForgeTaskSpace.design,
    description:
        'Cartographier les Bounded Contexts, relations DDD (ACL/OHS) et diagrammes C4.',
  ),

  /// Vue Plan d'architecture en poupées russes (IcePanel).
  designArchitecturePlan(
    label: 'Plan d’architecture (IcePanel)',
    shortLabel: 'Plan Archi',
    space: SpecForgeTaskSpace.design,
    description:
        'Explorer visuellement l’architecture du SI par zoom progressif en poupées russes.',
  ),

  /// Registre des décisions d'architecture (ADR MADR).
  designAdr(
    label: 'Décisions d’architecture (ADR)',
    shortLabel: 'ADR',
    space: SpecForgeTaskSpace.design,
    description:
        'Rédiger, arbitrer avec l’IA et tracer les ADR exécutables (MADR).',
  ),

  /// Modèles & Contrats DDD (entités, agrégats, couche Domain, DTO & DSL).
  designModelsContracts(
    label: 'Modèles & Contrats DDD',
    shortLabel: 'Modèles DDD',
    space: SpecForgeTaskSpace.design,
    description:
        'Spécifier les agrégats, entités, couche Domain à 7 volets, DTO et contrats DSL.',
  ),

  /// Catalogue des Value Objects (Shared Kernel & par domaine).
  designValueObjects(
    label: 'Catalogue des Value Objects',
    shortLabel: 'Value Objects',
    space: SpecForgeTaskSpace.design,
    description:
        'Définir les Value Objects immuables partagés ou propres à un domaine.',
  ),

  /// Gouvernance Glossaire anti-synonymes toxiques.
  designGlossaryGovernance(
    label: 'Gouvernance Glossaire (anti-synonymes)',
    shortLabel: 'Gouv. Glossaire',
    space: SpecForgeTaskSpace.design,
    description:
        'Détecter et prévenir les synonymes toxiques dans les modèles et contrats.',
  ),

  /// Cas d'usage, commandes, queries, Sagas & Design Patterns GoF.
  designUsecaseOrchestration(
    label: 'Cas d’usage & Orchestration (Sagas)',
    shortLabel: 'Use Cases',
    space: SpecForgeTaskSpace.design,
    description:
        'Modéliser les use cases, Sagas distribuées avec compensation et Patterns GoF.',
  ),

  /// Points d'entrée entrants (OpenAPI REST & AsyncAPI).
  designInboundEntryPoints(
    label: 'Points d’entrée API / Events',
    shortLabel: 'API / Events',
    space: SpecForgeTaskSpace.design,
    description:
        'Spécifier les endpoints REST (OpenAPI) et abonnements événementiels (AsyncAPI).',
  ),

  /// Mapping sortant (Anti-Corruption Layer / ACL).
  designOutboundMapping(
    label: 'Mapping sortant (ACL)',
    shortLabel: 'Mapping ACL',
    space: SpecForgeTaskSpace.design,
    description:
        'Concevoir les adaptateurs et traductions de contrats vers les systèmes externes.',
  ),

  /// Design System, tokens WCAG & Figma.
  designFrontDesignSystem(
    label: 'Design System & Figma',
    shortLabel: 'Design System',
    space: SpecForgeTaskSpace.design,
    description:
        'Gérer les tokens DESIGN.md/TOKENS.json, composants UI et références Figma.',
  ),

  /// Écrans, vues & formulaires Frontend (4 états).
  designFrontPresentation(
    label: 'Écrans & Vues Frontend',
    shortLabel: 'Écrans Front',
    space: SpecForgeTaskSpace.design,
    description:
        'Concevoir les écrans, formulaires typés et états loading/empty/error/data.',
  ),

  /// Navigation Frontend & guards RBAC.
  designFrontNavigation(
    label: 'Navigation & Guards RBAC',
    shortLabel: 'Routes & Guards',
    space: SpecForgeTaskSpace.design,
    description:
        'Définir les routes typées, redirections et contrôles d’accès RBAC côté front.',
  ),

  /// Dossier technique figé & export OpenSpec (specs/).
  designOpenSpec(
    label: 'Dossier technique & OpenSpec',
    shortLabel: 'OpenSpec',
    space: SpecForgeTaskSpace.design,
    description:
        'Exporter le dossier technique, les specs OpenSpec et le prompt Codebase.',
  ),

  /// Stacks techniques (arborescences 9 couches & règles Markdown).
  buildTechStacks(
    label: 'Stacks techniques (9 couches)',
    shortLabel: 'Stacks tech.',
    space: SpecForgeTaskSpace.build,
    description:
        'Configurer les profils de stack, arborescences cibles et règles de génération.',
  ),

  /// Prompts agentiques Hexagonaux (implémentation & tests en Initial/Delta).
  buildAgenticPrompts(
    label: 'Prompts agentiques Hexagonaux',
    shortLabel: 'Prompts IA',
    space: SpecForgeTaskSpace.build,
    description:
        'Générer les prompts chirurgicaux d’implémentation et de TU (Initial ou Delta).',
  ),

  /// Pont Front NoCode (maquettes interactives & repositories SuperDesigner).
  buildFrontNoCode(
    label: 'Front NoCode (SuperDesigner)',
    shortLabel: 'Front NoCode',
    space: SpecForgeTaskSpace.build,
    description:
        'Relier écrans et objets métiers pour produire les maquettes interactives.',
  ),

  /// Tâches récurrentes Run & diagrammes d'Ishikawa IT.
  runRecurringTasks(
    label: 'Tâches Run & Ishikawa IT',
    shortLabel: 'Ishikawa / Run',
    space: SpecForgeTaskSpace.run,
    description:
        'Piloter les tâches récurrentes SRE et analyser les causes racines (Ishikawa IT).',
  ),

  /// Question IA transverse sur le SI.
  globalQuestion(
    label: 'Question IA transverse',
    shortLabel: 'Question IA',
    space: SpecForgeTaskSpace.ai,
    description:
        'Interroger l’assistant IA global sur l’ensemble des projets, domaines et ADR.',
  );

  /// Construit une cible de wizard / page `super_spec_forge`.
  const SpecForgeTaskTarget({
    required this.label,
    required this.shortLabel,
    required this.space,
    required this.description,
    this.requiresProject = false,
  });

  /// Libellé lisible affiché dans les fiches, éditeurs et boutons.
  final String label;

  /// Libellé compact affiché sur les puces de sous-tâches.
  final String shortLabel;

  /// Espace du rail principal hébergeant cette page.
  final SpecForgeTaskSpace space;

  /// Explication courte de l'usage pour accomplir une tâche.
  final String description;

  /// Indique si cette page nécessite un projet Spec actif (ou lié).
  final bool requiresProject;

  /// Désérialise un identifiant de cible depuis JSON (tolérant aux variantes).
  static SpecForgeTaskTarget? fromJson(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    final norm = _normalizeToken(raw);
    for (final value in values) {
      if (_normalizeToken(value.name) == norm ||
          _normalizeToken(value.label) == norm) {
        return value;
      }
    }
    return null;
  }

  /// Retourne les wizards/pages recommandés en priorité pour réaliser une tâche
  /// de type [type] touchant éventuellement les couches [itLayers].
  static List<SpecForgeTaskTarget> recommendedFor({
    required RunRequestType type,
    Iterable<ItScopeLayer> itLayers = const <ItScopeLayer>[],
  }) {
    final ordered = <SpecForgeTaskTarget>[];
    final seen = <SpecForgeTaskTarget>{};
    void add(SpecForgeTaskTarget t) {
      if (seen.add(t)) ordered.add(t);
    }

    switch (type) {
      case RunRequestType.incident:
        add(SpecForgeTaskTarget.runRecurringTasks);
        add(SpecForgeTaskTarget.designDomainManagement);
        add(SpecForgeTaskTarget.specQaWizard);
        add(SpecForgeTaskTarget.designAdr);
      case RunRequestType.defect:
        add(SpecForgeTaskTarget.specQaWizard);
        add(SpecForgeTaskTarget.buildAgenticPrompts);
        add(SpecForgeTaskTarget.specReverseSpec);
        add(SpecForgeTaskTarget.runRecurringTasks);
      case RunRequestType.productEnhancement:
        add(SpecForgeTaskTarget.specWizard);
        add(SpecForgeTaskTarget.specUxWizard);
        add(SpecForgeTaskTarget.specQaWizard);
        add(SpecForgeTaskTarget.designModelsContracts);
        add(SpecForgeTaskTarget.buildAgenticPrompts);
      case RunRequestType.technicalEnhancement:
        add(SpecForgeTaskTarget.designAdr);
        add(SpecForgeTaskTarget.designUsecaseOrchestration);
        add(SpecForgeTaskTarget.buildTechStacks);
        add(SpecForgeTaskTarget.buildAgenticPrompts);
      case RunRequestType.technicalDebt:
        add(SpecForgeTaskTarget.specReverseSpec);
        add(SpecForgeTaskTarget.designAdr);
        add(SpecForgeTaskTarget.designModelsContracts);
        add(SpecForgeTaskTarget.buildAgenticPrompts);
        add(SpecForgeTaskTarget.specQaWizard);
      case RunRequestType.architecture:
        add(SpecForgeTaskTarget.designAdr);
        add(SpecForgeTaskTarget.designContextMap);
        add(SpecForgeTaskTarget.designArchitecturePlan);
        add(SpecForgeTaskTarget.designUsecaseOrchestration);
        add(SpecForgeTaskTarget.designInboundEntryPoints);
      case RunRequestType.aiInitiative:
        add(SpecForgeTaskTarget.specWizard);
        add(SpecForgeTaskTarget.designAdr);
        add(SpecForgeTaskTarget.specCostWizard);
        add(SpecForgeTaskTarget.buildAgenticPrompts);
        add(SpecForgeTaskTarget.globalQuestion);
    }

    for (final layer in itLayers) {
      switch (layer) {
        case ItScopeLayer.frontend:
          add(SpecForgeTaskTarget.specUxWizard);
          add(SpecForgeTaskTarget.designFrontPresentation);
          add(SpecForgeTaskTarget.designFrontDesignSystem);
          add(SpecForgeTaskTarget.buildFrontNoCode);
        case ItScopeLayer.backend:
          add(SpecForgeTaskTarget.designModelsContracts);
          add(SpecForgeTaskTarget.designUsecaseOrchestration);
          add(SpecForgeTaskTarget.designInboundEntryPoints);
          add(SpecForgeTaskTarget.buildAgenticPrompts);
        case ItScopeLayer.database:
          add(SpecForgeTaskTarget.designModelsContracts);
          add(SpecForgeTaskTarget.designValueObjects);
        case ItScopeLayer.messaging:
          add(SpecForgeTaskTarget.designInboundEntryPoints);
          add(SpecForgeTaskTarget.designOutboundMapping);
        case ItScopeLayer.security:
          add(SpecForgeTaskTarget.designAdr);
          add(SpecForgeTaskTarget.designFrontNavigation);
        case ItScopeLayer.infrastructure:
        case ItScopeLayer.network:
        case ItScopeLayer.observability:
          add(SpecForgeTaskTarget.runRecurringTasks);
          add(SpecForgeTaskTarget.designDomainManagement);
      }
    }

    return List<SpecForgeTaskTarget>.unmodifiable(ordered.take(6));
  }

  /// Suggère jusqu'à 2 ateliers/pages pertinents pour réaliser une sous-tâche
  /// précise à partir de son libellé [title], du rôle [owner] et éventuellement
  /// du ticket parent [parentRequest].
  static List<SpecForgeTaskTarget> suggestForSubtask({
    required String title,
    String owner = '',
    RunRequest? parentRequest,
  }) {
    final text = _normalizeSpace(title);
    final role = _normalizeSpace(owner);
    final ordered = <SpecForgeTaskTarget>[];
    final seen = <SpecForgeTaskTarget>{};
    void add(SpecForgeTaskTarget t) {
      if (seen.add(t)) ordered.add(t);
    }

    bool hasAny(List<String> keywords) =>
        keywords.any((k) => text.contains(k));

    // 1. Correspondances explicites par mots-clés métier/technique du libellé
    if (hasAny([
      'openapi',
      'asyncapi',
      'graphql',
      'swagger',
      'endpoint',
      'route rest',
      'pub/sub',
      'pubsub',
      'kafka',
      'rabbitmq',
      'webhook',
      'event',
      'evenement',
      'consommateur',
      'contrat entrant',
      'api ',
    ]) || text.endsWith(' api')) {
      add(SpecForgeTaskTarget.designInboundEntryPoints);
    }
    if (hasAny(['c4', 'context map', 'bounded context', 'capability', 'urbanis'])) {
      add(SpecForgeTaskTarget.designContextMap);
    }
    if (hasAny(['icepanel', 'plan d\'architecture', 'plan architecture'])) {
      add(SpecForgeTaskTarget.designArchitecturePlan);
    }
    if (hasAny(['adr', 'arbitrage', 'decision d\'architecture'])) {
      add(SpecForgeTaskTarget.designAdr);
    }
    if (hasAny(['environnement', 'recette', 'staging', 'secret', 'vault', 'coffre'])) {
      add(SpecForgeTaskTarget.designDomainManagement);
    }
    if (hasAny([
      'seed',
      'fixture',
      'jeu d\'essai',
      'jeux d\'essai',
      'gherkin',
      'bdd',
      'tdd',
      'playwright',
      'vitest',
      'jest',
      'e2e',
      'non-regression',
      'non regression',
      'test',
    ])) {
      add(SpecForgeTaskTarget.specQaWizard);
    }
    if (hasAny([
      'schema',
      'mongoose',
      'prisma',
      'entite',
      'entity',
      'agregat',
      'aggregate',
      'readmodel',
      'modele',
      'objet metier',
      'zod',
      'dto',
      'index unique',
    ])) {
      add(SpecForgeTaskTarget.designModelsContracts);
    }
    if (hasAny(['value object', 'valueobject'])) {
      add(SpecForgeTaskTarget.designValueObjects);
    }
    if (hasAny([
      'use case',
      'usecase',
      'saga',
      'orchestrat',
      'neverthrow',
      'regle',
      'rg-',
      'invalidation',
      'verrou',
    ])) {
      if (hasAny(['rg-', 'example mapping', 'event storming'])) {
        add(SpecForgeTaskTarget.specWizard);
      } else {
        add(SpecForgeTaskTarget.designUsecaseOrchestration);
      }
    }
    if (hasAny([
      'guard',
      'authguard',
      'scopeguard',
      'rbac',
      'idor',
      'route',
      'navigation',
      'deep link',
    ])) {
      add(SpecForgeTaskTarget.designFrontNavigation);
    }
    if (hasAny([
      'bouton',
      'modale',
      'modal',
      'formulaire',
      'ecran',
      'vue',
      '.vue',
      'composant',
      'pinia',
      'nuxt',
      'flutter',
      'widget',
      'ui ',
      'bandeau',
      'affichage',
      'frontend',
    ])) {
      add(SpecForgeTaskTarget.designFrontPresentation);
    }
    if (hasAny(['ux', 'parcours', 'maquette', 'wireframe', 'figma'])) {
      add(hasAny(['figma', 'design system', 'token'])
          ? SpecForgeTaskTarget.designFrontDesignSystem
          : SpecForgeTaskTarget.specUxWizard);
    }
    if (hasAny(['superdesigner', 'nocode', 'no-code'])) {
      add(SpecForgeTaskTarget.buildFrontNoCode);
    }
    if (hasAny(['mapping sortant', 'acl', 'anti-corruption', 'connecteur externe'])) {
      add(SpecForgeTaskTarget.designOutboundMapping);
    }
    if (hasAny(['openspec', 'dossier technique'])) {
      add(SpecForgeTaskTarget.designOpenSpec);
    }
    if (hasAny(['stack', '9 couches'])) {
      add(SpecForgeTaskTarget.buildTechStacks);
    }
    if (hasAny(['ishikawa', 'incident', 'monitoring', 'slo', 'alerte', 'runbook'])) {
      add(SpecForgeTaskTarget.runRecurringTasks);
    }
    if (hasAny(['reverse', 'retro-spec'])) {
      add(SpecForgeTaskTarget.specReverseSpec);
    }
    if (hasAny(['glossaire', 'synonyme'])) {
      add(SpecForgeTaskTarget.designGlossaryGovernance);
    }
    if (hasAny(['chiffrage', 'pert', 'tco', 'finops'])) {
      add(SpecForgeTaskTarget.specCostWizard);
    }

    // 2. Complément via le rôle propriétaire de la sous-tâche
    if (role.contains('qa') || role.contains('test')) {
      add(SpecForgeTaskTarget.specQaWizard);
    } else if (role.contains('front')) {
      add(SpecForgeTaskTarget.designFrontPresentation);
      add(SpecForgeTaskTarget.specUxWizard);
    } else if (role.contains('ux') || role.contains('ui')) {
      add(SpecForgeTaskTarget.specUxWizard);
      add(SpecForgeTaskTarget.designFrontDesignSystem);
    } else if (role.contains('back')) {
      add(SpecForgeTaskTarget.designUsecaseOrchestration);
      add(SpecForgeTaskTarget.designInboundEntryPoints);
    } else if (role.contains('archi')) {
      add(SpecForgeTaskTarget.designContextMap);
      add(SpecForgeTaskTarget.designAdr);
    } else if (role.contains('sre') || role.contains('ops') || role.contains('infra')) {
      add(SpecForgeTaskTarget.designDomainManagement);
      add(SpecForgeTaskTarget.runRecurringTasks);
    } else if (role.contains('sec')) {
      add(SpecForgeTaskTarget.designFrontNavigation);
      add(SpecForgeTaskTarget.designAdr);
    } else if (role.contains('po') || role.contains('pm') || role.contains('ba') || role.contains('product')) {
      add(SpecForgeTaskTarget.specWizard);
    } else if (role.contains('dev')) {
      add(SpecForgeTaskTarget.buildAgenticPrompts);
    }

    // 3. Si le libellé évoque une implémentation ou du code et qu'on n'a qu'un ou aucun atelier,
    // proposer également les Prompts agentiques Hexagonaux.
    if (ordered.length < 2 &&
        hasAny(['implementer', 'developper', 'coder', 'prompt', 'creer le composant'])) {
      add(SpecForgeTaskTarget.buildAgenticPrompts);
    }

    // 4. Repli sur les cibles du ticket parent ou la recommandation générale
    if (ordered.isEmpty && parentRequest != null) {
      if (parentRequest.links.wizardTargets.isNotEmpty) {
        for (final t in parentRequest.links.wizardTargets) {
          add(t);
        }
      } else {
        for (final t in recommendedFor(
          type: parentRequest.type,
          itLayers: parentRequest.scope.itLayers,
        )) {
          add(t);
        }
      }
    }
    if (ordered.isEmpty) {
      add(SpecForgeTaskTarget.buildAgenticPrompts);
    }

    return List<SpecForgeTaskTarget>.unmodifiable(ordered.take(2));
  }
}

String _normalizeSpace(String input) => input
    .trim()
    .toLowerCase()
    .replaceAll('é', 'e')
    .replaceAll('è', 'e')
    .replaceAll('ê', 'e')
    .replaceAll('ë', 'e')
    .replaceAll('à', 'a')
    .replaceAll('â', 'a')
    .replaceAll('î', 'i')
    .replaceAll('ï', 'i')
    .replaceAll('ô', 'o')
    .replaceAll('ù', 'u')
    .replaceAll('û', 'u')
    .replaceAll('ç', 'c')
    .replaceAll(RegExp(r'\s+'), ' ');

/// Liens transverses d'une demande Run vers les autres artefacts `super_spec_forge`.
@immutable
class RunRequestLinks {
  /// Crée les liens transverses d'une demande Run.
  RunRequestLinks({
    List<String> runTaskIds = const <String>[],
    this.projectId,
    this.initiativeId,
    this.featureId,
    List<String> requirementIds = const <String>[],
    List<String> businessRuleIds = const <String>[],
    List<String> screenIds = const <String>[],
    List<String> gherkinScenarioIds = const <String>[],
    List<String> adrIds = const <String>[],
    List<RunRequestRelation> relations = const <RunRequestRelation>[],
    List<SpecForgeTaskTarget> wizardTargets = const <SpecForgeTaskTarget>[],
    this.externalRef = '',
  }) : runTaskIds = List<String>.unmodifiable(runTaskIds),
       requirementIds = List<String>.unmodifiable(requirementIds),
       businessRuleIds = List<String>.unmodifiable(businessRuleIds),
       screenIds = List<String>.unmodifiable(screenIds),
       gherkinScenarioIds = List<String>.unmodifiable(gherkinScenarioIds),
       adrIds = List<String>.unmodifiable(adrIds),
       relations = List<RunRequestRelation>.unmodifiable(relations),
       wizardTargets = List<SpecForgeTaskTarget>.unmodifiable(wizardTargets);

  /// Liens vides.
  static final RunRequestLinks empty = RunRequestLinks();

  /// Identifiants des tâches récurrentes Run (`RunRecurringTask.id`) associées.
  final List<String> runTaskIds;

  /// Identifiant du projet Spec (`SpecForgeProject.id`) lié ou créé par promotion.
  final String? projectId;

  /// Identifiant de l'initiative Spec (`SpecInitiative.id`) liée ou créée.
  final String? initiativeId;

  /// Identifiant de la feature Spec (`SpecFeatureSpec.id`) source de la User Story.
  final String? featureId;

  /// Identifiants ou codes des exigences fonctionnelles (`EXF-xxx`) couvertes.
  final List<String> requirementIds;

  /// Identifiants ou codes des règles de gestion (`RG-xxx`) couvertes.
  final List<String> businessRuleIds;

  /// Identifiants ou codes des écrans UX (`SCR-xxx`) couverts.
  final List<String> screenIds;

  /// Identifiants ou codes des scénarios Gherkin BDD (`SCN-xxx`) couverts.
  final List<String> gherkinScenarioIds;

  /// Identifiants d'ADR Design (`ArchitectureDecisionRecord.id`) liés ou créés.
  final List<String> adrIds;

  /// Liens typés orientés vers d'autres demandes Run (`blocks`, `causes`, `duplicates`, etc.).
  final List<RunRequestRelation> relations;

  /// Wizards ou pages `super_spec_forge` associés pour instruire ou réaliser la tâche.
  final List<SpecForgeTaskTarget> wizardTargets;

  /// Référence externe libre (ex. `JIRA-1234`, `INC-987`, `#42`).
  final String externalRef;

  /// Indique si cette demande porte une traçabilité vers une Feature Spec / UX / BDD.
  bool get hasFeatureTraceability =>
      (featureId != null && featureId!.trim().isNotEmpty) ||
      requirementIds.isNotEmpty ||
      businessRuleIds.isNotEmpty ||
      screenIds.isNotEmpty ||
      gherkinScenarioIds.isNotEmpty;

  /// Nombre total d'artefacts Spec/UX/BDD rattachés.
  int get tracedArtifactsCount =>
      requirementIds.length +
      businessRuleIds.length +
      screenIds.length +
      gherkinScenarioIds.length;

  /// Indique si aucun lien n'est renseigné.
  bool get isEmpty =>
      runTaskIds.isEmpty &&
      (projectId == null || projectId!.trim().isEmpty) &&
      (initiativeId == null || initiativeId!.trim().isEmpty) &&
      !hasFeatureTraceability &&
      adrIds.isEmpty &&
      relations.isEmpty &&
      wizardTargets.isEmpty &&
      externalRef.trim().isEmpty;

  /// Nombre total de liens internes (tâches Run + projet/initiative/feature + ADR + relations + wizards).
  int get internalLinksCount =>
      runTaskIds.length +
      adrIds.length +
      relations.length +
      wizardTargets.length +
      ((projectId != null && projectId!.trim().isNotEmpty) ? 1 : 0) +
      ((featureId != null && featureId!.trim().isNotEmpty) ? 1 : 0);

  /// Copie modifiée.
  RunRequestLinks copyWith({
    List<String>? runTaskIds,
    String? projectId,
    bool clearProjectId = false,
    String? initiativeId,
    bool clearInitiativeId = false,
    String? featureId,
    bool clearFeatureId = false,
    List<String>? requirementIds,
    List<String>? businessRuleIds,
    List<String>? screenIds,
    List<String>? gherkinScenarioIds,
    List<String>? adrIds,
    List<RunRequestRelation>? relations,
    List<SpecForgeTaskTarget>? wizardTargets,
    String? externalRef,
  }) => RunRequestLinks(
    runTaskIds: runTaskIds ?? this.runTaskIds,
    projectId: clearProjectId ? null : (projectId ?? this.projectId),
    initiativeId: clearInitiativeId
        ? null
        : (initiativeId ?? this.initiativeId),
    featureId: clearFeatureId ? null : (featureId ?? this.featureId),
    requirementIds: requirementIds ?? this.requirementIds,
    businessRuleIds: businessRuleIds ?? this.businessRuleIds,
    screenIds: screenIds ?? this.screenIds,
    gherkinScenarioIds: gherkinScenarioIds ?? this.gherkinScenarioIds,
    adrIds: adrIds ?? this.adrIds,
    relations: relations ?? this.relations,
    wizardTargets: wizardTargets ?? this.wizardTargets,
    externalRef: externalRef ?? this.externalRef,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'runTaskIds': runTaskIds,
    if (projectId != null && projectId!.trim().isNotEmpty)
      'projectId': projectId!.trim(),
    if (initiativeId != null && initiativeId!.trim().isNotEmpty)
      'initiativeId': initiativeId!.trim(),
    if (featureId != null && featureId!.trim().isNotEmpty)
      'featureId': featureId!.trim(),
    if (requirementIds.isNotEmpty) 'requirementIds': requirementIds,
    if (businessRuleIds.isNotEmpty) 'businessRuleIds': businessRuleIds,
    if (screenIds.isNotEmpty) 'screenIds': screenIds,
    if (gherkinScenarioIds.isNotEmpty) 'gherkinScenarioIds': gherkinScenarioIds,
    'adrIds': adrIds,
    if (relations.isNotEmpty)
      'relations': [for (final r in relations) r.toJson()],
    if (wizardTargets.isNotEmpty)
      'wizardTargets': [for (final w in wizardTargets) w.name],
    'externalRef': externalRef,
  };

  /// Désérialise depuis JSON.
  factory RunRequestLinks.fromJson(Object? raw) {
    if (raw is! Map) return RunRequestLinks.empty;
    String? nullableString(Object? v) {
      if (v is! String) return null;
      final trimmed = v.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    final rawRelations = raw['relations'] as List? ?? const <Object?>[];
    final rawWizards = raw['wizardTargets'] as List? ?? const <Object?>[];
    final parsedWizards = <SpecForgeTaskTarget>[];
    final seenWizards = <SpecForgeTaskTarget>{};
    for (final item in rawWizards) {
      final target = SpecForgeTaskTarget.fromJson(item);
      if (target != null && seenWizards.add(target)) {
        parsedWizards.add(target);
      }
    }
    return RunRequestLinks(
      runTaskIds: _requestStringList(raw['runTaskIds']),
      projectId: nullableString(raw['projectId']),
      initiativeId: nullableString(raw['initiativeId']),
      featureId: nullableString(raw['featureId']),
      requirementIds: _requestStringList(raw['requirementIds']),
      businessRuleIds: _requestStringList(raw['businessRuleIds']),
      screenIds: _requestStringList(raw['screenIds']),
      gherkinScenarioIds: _requestStringList(raw['gherkinScenarioIds']),
      adrIds: _requestStringList(raw['adrIds']),
      relations: [
        for (final item in rawRelations)
          if (item is Map &&
              (item['targetRequestId'] as String? ?? '').trim().isNotEmpty)
            RunRequestRelation.fromJson(item),
      ],
      wizardTargets: parsedWizards,
      externalRef: (raw['externalRef'] as String? ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRequestLinks &&
      listEquals(other.runTaskIds, runTaskIds) &&
      other.projectId == projectId &&
      other.initiativeId == initiativeId &&
      other.featureId == featureId &&
      listEquals(other.requirementIds, requirementIds) &&
      listEquals(other.businessRuleIds, businessRuleIds) &&
      listEquals(other.screenIds, screenIds) &&
      listEquals(other.gherkinScenarioIds, gherkinScenarioIds) &&
      listEquals(other.adrIds, adrIds) &&
      listEquals(other.relations, relations) &&
      listEquals(other.wizardTargets, wizardTargets) &&
      other.externalRef == externalRef;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(runTaskIds),
    projectId,
    initiativeId,
    featureId,
    Object.hashAll(requirementIds),
    Object.hashAll(businessRuleIds),
    Object.hashAll(screenIds),
    Object.hashAll(gherkinScenarioIds),
    Object.hashAll(adrIds),
    Object.hashAll(relations),
    Object.hashAll(wizardTargets),
    externalRef,
  );
}

/// Demande qualifiée gérée dans le Run de `super_spec_forge`.
@immutable
class RunRequest {
  /// Crée une demande Run.
  RunRequest({
    required this.id,
    required this.code,
    required this.title,
    this.description = '',
    this.type = RunRequestType.productEnhancement,
    this.status = RunRequestStatus.newRequest,
    this.impact = RunRequestImpact.defaultImpact,
    this.complexity = RunRequestLevel.medium,
    this.risk = RunRequestLevel.medium,
    this.requester = '',
    this.ownerRole = 'Product / SRE',
    this.acceptanceCriteria = '',
    this.triageNotes = '',
    List<String> tags = const <String>[],
    RunTaskScope? scope,
    RunRequestLinks? links,
    List<RunRequestSubtask> subtasks = const <RunRequestSubtask>[],
    List<RunRequestActivityEntry> activities = const <RunRequestActivityEntry>[],
    List<ThreeAmigosSession> threeAmigosSessions = const <ThreeAmigosSession>[],
    this.typeDetails = RunRequestTypeDetails.empty,
    this.slaTargetHours,
    DateTime? statusChangedAt,
    DateTime? resolvedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : tags = List<String>.unmodifiable(tags),
       scope = scope ?? RunTaskScope.empty,
       links = links ?? RunRequestLinks.empty,
       subtasks = List<RunRequestSubtask>.unmodifiable(subtasks),
       activities = List<RunRequestActivityEntry>.unmodifiable(activities),
       threeAmigosSessions = List<ThreeAmigosSession>.unmodifiable(
         threeAmigosSessions,
       ),
       createdAt = (createdAt ?? DateTime.now()).toUtc(),
       updatedAt = (updatedAt ?? DateTime.now()).toUtc(),
       statusChangedAt =
           (statusChangedAt ?? updatedAt ?? createdAt ?? DateTime.now()).toUtc(),
       resolvedAt = resolvedAt?.toUtc();

  /// Identifiant technique unique (ex. `runreq_...`).
  final String id;

  /// Code lisible auto-incrémenté (ex. `REQ-001`).
  final String code;

  /// Titre synthétique de la demande.
  final String title;

  /// Description détaillée du besoin, symptôme ou contexte.
  final String description;

  /// Typologie parmi les 7 catégories (`Incident`, `Defect`, `Product Enhancement`, etc.).
  final RunRequestType type;

  /// Statut dans le workflow de triage et résolution.
  final RunRequestStatus status;

  /// Impact métier (`business`) et technique (`technical`).
  final RunRequestImpact impact;

  /// Complexité estimée (`low`, `medium`, `high`).
  final RunRequestLevel complexity;

  /// Niveau de risque (`low`, `medium`, `high`).
  final RunRequestLevel risk;

  /// Demandeur, sponsor ou source de signalement.
  final String requester;

  /// Équipe ou rôle responsable du traitement.
  final String ownerRole;

  /// Critères de résolution ou résultat attendu.
  final String acceptanceCriteria;

  /// Notes de triage, analyse d'impact ou décision.
  final String triageNotes;

  /// Étiquettes libres de regroupement.
  final List<String> tags;

  /// Périmètre SI concerné (domaines, environnements, services, couches IT).
  final RunTaskScope scope;

  /// Liens vers les tâches Run, projets/initiatives Spec, ADR, relations et tickets externes.
  final RunRequestLinks links;

  /// Sous-tâches / checklist de résolution de la demande.
  final List<RunRequestSubtask> subtasks;

  /// Journal d'activité horodaté (transitions, requalifications, commentaires).
  final List<RunRequestActivityEntry> activities;

  /// Sessions d'ateliers collaboratifs multi-agents « Three Amigos » persistées.
  final List<ThreeAmigosSession> threeAmigosSessions;

  /// Retourne la session Three Amigos identifiée par [sessionId], ou `null`.
  ThreeAmigosSession? threeAmigosSessionById(String? sessionId) {
    if (sessionId == null || sessionId.trim().isEmpty) return null;
    for (final session in threeAmigosSessions) {
      if (session.id == sessionId) return session;
    }
    return null;
  }

  /// Champs contextuels adaptés à [type] (Incident, Defect, AI Initiative, etc.).
  final RunRequestTypeDetails typeDetails;

  /// Cible SLA personnalisée en heures (sinon calculée par défaut pour Incident/Defect).
  final int? slaTargetHours;

  /// Date UTC d'entrée dans le [status] actuel (sert au calcul de l'âge et de la stagnation).
  final DateTime statusChangedAt;

  /// Date UTC de résolution (renseignée lorsque [status] passe à `resolved`).
  final DateTime? resolvedAt;

  /// Date de création UTC.
  final DateTime createdAt;

  /// Date de dernière modification UTC.
  final DateTime updatedAt;

  /// Libellé combiné `[code] · [title]`.
  String get displayLabel =>
      code.trim().isEmpty ? title : '${code.trim()} · $title';

  /// Nombre de sous-tâches terminées.
  int get completedSubtasksCount => subtasks.where((s) => s.done).length;

  /// Progression des sous-tâches (`0.0` à `1.0`).
  double get subtasksProgress =>
      subtasks.isEmpty ? 0.0 : completedSubtasksCount / subtasks.length;

  /// Cible SLA effective en heures (explicite ou par défaut pour Incident/Defect).
  int? get effectiveSlaTargetHours {
    if (slaTargetHours != null && slaTargetHours! > 0) return slaTargetHours;
    final maxImpact = impact.maxLevel;
    return switch (type) {
      RunRequestType.incident => switch (maxImpact) {
        RunImpactLevel.critical => 4,
        RunImpactLevel.high => 8,
        RunImpactLevel.medium => 24,
        RunImpactLevel.low => 72,
      },
      RunRequestType.defect => switch (maxImpact) {
        RunImpactLevel.critical => 24,
        RunImpactLevel.high => 48,
        RunImpactLevel.medium => 120,
        RunImpactLevel.low => null,
      },
      _ => null,
    };
  }

  /// Temps écoulé dans le statut courant par rapport à [now].
  Duration ageInCurrentStatus([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toUtc();
    final diff = ref.difference(statusChangedAt);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Temps total de cycle (de la création à la résolution ou à [now]).
  Duration cycleTime([DateTime? now]) {
    final end = (resolvedAt ?? now ?? DateTime.now()).toUtc();
    final diff = end.difference(createdAt);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Temps écoulé vis-à-vis du SLA (depuis `incidentStartedAt` si renseigné, sinon `createdAt`).
  Duration slaElapsed([DateTime? now]) {
    final start = (type == RunRequestType.incident &&
            typeDetails.incidentStartedAt != null)
        ? typeDetails.incidentStartedAt!.toUtc()
        : createdAt;
    final end = (resolvedAt ?? now ?? DateTime.now()).toUtc();
    final diff = end.difference(start);
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Temps restant avant dépassement SLA (négatif si dépassé), ou `null` si pas de SLA.
  Duration? slaRemaining([DateTime? now]) {
    final targetHours = effectiveSlaTargetHours;
    if (targetHours == null) return null;
    return Duration(hours: targetHours) - slaElapsed(now);
  }

  /// Vrai si la demande ouverte a dépassé sa cible SLA.
  bool isSlaBreached([DateTime? now]) {
    if (!status.isOpen) return false;
    final remaining = slaRemaining(now);
    return remaining != null && remaining.isNegative;
  }

  /// Vrai si la demande ouverte stagne dans son statut courant depuis au moins [thresholdDays] jours.
  bool isStagnant({int thresholdDays = 7, DateTime? now}) =>
      status.isOpen && ageInCurrentStatus(now).inDays >= thresholdDays;

  /// Vrai si la demande mérite un ADR Design (`Architecture`, `AI Initiative` ou `Risque High`) sans ADR lié.
  bool get needsAdrArbitration =>
      status.isOpen &&
      links.adrIds.isEmpty &&
      (type == RunRequestType.architecture ||
          type == RunRequestType.aiInitiative ||
          risk == RunRequestLevel.high);

  /// Score composite de priorisation (plus élevé = plus prioritaire).
  ///
  /// Pondère fortement l'impact métier et technique, intègre le risque
  /// et favorise à impact égal les sujets moins complexes (« quick wins »),
  /// avec un bonus d'urgence pour les `Incident` et `Defect`.
  int get priorityScore {
    final typeBonus = switch (type) {
      RunRequestType.incident => 6,
      RunRequestType.defect => 3,
      _ => 0,
    };
    return typeBonus +
        impact.business.weight * 4 +
        impact.technical.weight * 3 +
        risk.weight * 2 +
        (4 - complexity.weight);
  }

  /// Formate une durée courte lisible (`45m`, `6h`, `3j`).
  static String formatShortDuration(Duration duration) {
    final abs = duration.isNegative ? -duration : duration;
    if (abs.inDays >= 1) return '${abs.inDays}j';
    if (abs.inHours >= 1) return '${abs.inHours}h';
    final mins = abs.inMinutes;
    return '${mins < 1 ? 1 : mins}m';
  }

  /// Copie modifiée.
  RunRequest copyWith({
    String? id,
    String? code,
    String? title,
    String? description,
    RunRequestType? type,
    RunRequestStatus? status,
    RunRequestImpact? impact,
    RunRequestLevel? complexity,
    RunRequestLevel? risk,
    String? requester,
    String? ownerRole,
    String? acceptanceCriteria,
    String? triageNotes,
    List<String>? tags,
    RunTaskScope? scope,
    RunRequestLinks? links,
    List<RunRequestSubtask>? subtasks,
    List<RunRequestActivityEntry>? activities,
    List<ThreeAmigosSession>? threeAmigosSessions,
    RunRequestTypeDetails? typeDetails,
    int? slaTargetHours,
    bool clearSlaTargetHours = false,
    DateTime? statusChangedAt,
    DateTime? resolvedAt,
    bool clearResolvedAt = false,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => RunRequest(
    id: id ?? this.id,
    code: code ?? this.code,
    title: title ?? this.title,
    description: description ?? this.description,
    type: type ?? this.type,
    status: status ?? this.status,
    impact: impact ?? this.impact,
    complexity: complexity ?? this.complexity,
    risk: risk ?? this.risk,
    requester: requester ?? this.requester,
    ownerRole: ownerRole ?? this.ownerRole,
    acceptanceCriteria: acceptanceCriteria ?? this.acceptanceCriteria,
    triageNotes: triageNotes ?? this.triageNotes,
    tags: tags ?? this.tags,
    scope: scope ?? this.scope,
    links: links ?? this.links,
    subtasks: subtasks ?? this.subtasks,
    activities: activities ?? this.activities,
    threeAmigosSessions: threeAmigosSessions ?? this.threeAmigosSessions,
    typeDetails: typeDetails ?? this.typeDetails,
    slaTargetHours: clearSlaTargetHours
        ? null
        : (slaTargetHours ?? this.slaTargetHours),
    statusChangedAt: statusChangedAt ?? this.statusChangedAt,
    resolvedAt: clearResolvedAt ? null : (resolvedAt ?? this.resolvedAt),
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Valide les invariants métier.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de demande Run requis.');
    }
    if (title.trim().isEmpty) {
      throw const FormatException('Le titre de la demande Run est requis.');
    }
    if (slaTargetHours != null && slaTargetHours! < 0) {
      throw const FormatException('La cible SLA ne peut pas être négative.');
    }
    final subIds = <String>{};
    for (final sub in subtasks) {
      sub.validate();
      if (!subIds.add(sub.id)) {
        throw FormatException('Doublon d’identifiant de sous-tâche : ${sub.id}');
      }
    }
    final sessionIds = <String>{};
    for (final session in threeAmigosSessions) {
      session.validate();
      if (!sessionIds.add(session.id)) {
        throw FormatException(
          'Doublon d’identifiant de session Three Amigos : ${session.id}',
        );
      }
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'code': code,
    'title': title,
    'description': description,
    'type': type.name,
    'status': status.name,
    'impact': impact.toJson(),
    'complexity': complexity.name,
    'risk': risk.name,
    'requester': requester,
    'ownerRole': ownerRole,
    'acceptanceCriteria': acceptanceCriteria,
    'triageNotes': triageNotes,
    'tags': tags,
    'scope': scope.toJson(),
    'links': links.toJson(),
    if (subtasks.isNotEmpty)
      'subtasks': [for (final s in subtasks) s.toJson()],
    if (activities.isNotEmpty)
      'activities': [for (final a in activities) a.toJson()],
    if (threeAmigosSessions.isNotEmpty)
      'threeAmigosSessions': [
        for (final s in threeAmigosSessions) s.toJson(),
      ],
    if (typeDetails != RunRequestTypeDetails.empty)
      'typeDetails': typeDetails.toJson(),
    if (slaTargetHours != null) 'slaTargetHours': slaTargetHours,
    'statusChangedAt': statusChangedAt.toUtc().toIso8601String(),
    if (resolvedAt != null) 'resolvedAt': resolvedAt!.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory RunRequest.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Demande Run JSON invalide.');
    }
    final now = DateTime.now().toUtc();
    DateTime parseDate(Object? v, DateTime fallback) =>
        v is String && v.trim().isNotEmpty
            ? (DateTime.tryParse(v)?.toUtc() ?? fallback)
            : fallback;
    DateTime? parseNullableDate(Object? v) =>
        v is String && v.trim().isNotEmpty ? DateTime.tryParse(v)?.toUtc() : null;

    final createdAt = parseDate(raw['createdAt'], now);
    final updatedAt = parseDate(raw['updatedAt'], createdAt);
    final statusChangedAt = parseDate(raw['statusChangedAt'], updatedAt);
    final rawSla = raw['slaTargetHours'];
    final rawSubtasks = raw['subtasks'] as List? ?? const <Object?>[];
    final rawActivities = raw['activities'] as List? ?? const <Object?>[];
    final rawThreeAmigos =
        raw['threeAmigosSessions'] as List? ?? const <Object?>[];

    return RunRequest(
      id: (raw['id'] as String? ?? '').trim(),
      code: (raw['code'] as String? ?? '').trim(),
      title: (raw['title'] as String? ?? '').trim(),
      description: (raw['description'] as String? ?? '').trim(),
      type: RunRequestType.fromJson(raw['type']),
      status: RunRequestStatus.fromJson(raw['status']),
      impact: RunRequestImpact.fromJson(raw['impact']),
      complexity: RunRequestLevel.fromJson(raw['complexity']),
      risk: RunRequestLevel.fromJson(raw['risk']),
      requester: (raw['requester'] as String? ?? '').trim(),
      ownerRole: (raw['ownerRole'] as String? ?? 'Product / SRE').trim(),
      acceptanceCriteria:
          (raw['acceptanceCriteria'] as String? ?? '').trim(),
      triageNotes: (raw['triageNotes'] as String? ?? '').trim(),
      tags: _requestStringList(raw['tags']),
      scope: RunTaskScope.fromJson(raw['scope']),
      links: RunRequestLinks.fromJson(raw['links']),
      subtasks: [
        for (final item in rawSubtasks)
          if (item is Map) RunRequestSubtask.fromJson(item),
      ],
      activities: [
        for (final item in rawActivities)
          if (item is Map) RunRequestActivityEntry.fromJson(item),
      ],
      threeAmigosSessions: [
        for (final item in rawThreeAmigos)
          if (item is Map) ThreeAmigosSession.fromJson(item),
      ],
      typeDetails: RunRequestTypeDetails.fromJson(raw['typeDetails']),
      slaTargetHours: rawSla is int && rawSla > 0 ? rawSla : null,
      statusChangedAt: statusChangedAt,
      resolvedAt: parseNullableDate(raw['resolvedAt']),
      createdAt: createdAt,
      updatedAt: updatedAt,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RunRequest &&
      other.id == id &&
      other.code == code &&
      other.title == title &&
      other.description == description &&
      other.type == type &&
      other.status == status &&
      other.impact == impact &&
      other.complexity == complexity &&
      other.risk == risk &&
      other.requester == requester &&
      other.ownerRole == ownerRole &&
      other.acceptanceCriteria == acceptanceCriteria &&
      other.triageNotes == triageNotes &&
      listEquals(other.tags, tags) &&
      other.scope == scope &&
      other.links == links &&
      listEquals(other.subtasks, subtasks) &&
      listEquals(other.activities, activities) &&
      listEquals(other.threeAmigosSessions, threeAmigosSessions) &&
      other.typeDetails == typeDetails &&
      other.slaTargetHours == slaTargetHours &&
      other.statusChangedAt == statusChangedAt &&
      other.resolvedAt == resolvedAt &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    code,
    title,
    description,
    type,
    status,
    impact,
    complexity,
    risk,
    requester,
    ownerRole,
    acceptanceCriteria,
    triageNotes,
    Object.hashAll(tags),
    scope,
    links,
    Object.hashAll(subtasks),
    Object.hashAll(activities),
    Object.hashAll(threeAmigosSessions),
    typeDetails,
    slaTargetHours,
    statusChangedAt,
    resolvedAt,
    createdAt,
    updatedAt,
  ]);
}

String _normalizeToken(String input) => input
    .trim()
    .toLowerCase()
    .replaceAll('é', 'e')
    .replaceAll('è', 'e')
    .replaceAll('ê', 'e')
    .replaceAll('à', 'a')
    .replaceAll('î', 'i')
    .replaceAll('ô', 'o')
    .replaceAll('ù', 'u')
    .replaceAll(RegExp(r'[\s_\-]+'), '');

List<String> _requestStringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return [
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item.trim(),
  ];
}
