/// Modèles immuables d'une session collaborative transverse (Party Mode ou
/// Advanced Elicitation) ([WorkshopCollabMode], [CollabActionPriority],
/// [CollabActionCategory], [CollabFindingSeverity], [CollabActionItem],
/// [CollabFinding], [WorkshopCollabSynthesis], [WorkshopCollabSession],
/// [WorkshopCollabSessionIndexEntry], [WorkshopCollabCustomPresets]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show AiUsageMetrics;

import '../run/three_amigos_session.dart';
import 'elicitation_lens.dart';
import 'workshop_collab_target.dart';

/// Mode d'exécution d'une session collaborative d'atelier.
enum WorkshopCollabMode {
  /// Table ronde multi-personas (2..N) + synthèse Facilitateur.
  partyMode('party_mode', 'Party Mode', 'Table ronde multi-agents'),

  /// Challenge ciblé via une ou plusieurs lentilles d'Advanced Elicitation.
  elicitation('elicitation', 'Élicitation avancée', 'Challenge par lentilles');

  /// Construit un mode collaboratif.
  const WorkshopCollabMode(this.id, this.label, this.subtitle);

  /// Identifiant JSON stable.
  final String id;

  /// Libellé court.
  final String label;

  /// Description concise.
  final String subtitle;

  /// Désérialise depuis JSON.
  static WorkshopCollabMode fromJson(Object? raw) {
    if (raw is String && raw.trim().toLowerCase() == 'elicitation') {
      return WorkshopCollabMode.elicitation;
    }
    return WorkshopCollabMode.partyMode;
  }
}

/// Priorité d'un point actionnable issu d'une session collaborative.
enum CollabActionPriority {
  /// Indispensable / bloquant à intégrer.
  must('must', 'Must', 'Indispensable'),

  /// Recommandé à intégrer.
  should('should', 'Should', 'Recommandé'),

  /// Amélioration optionnelle.
  could('could', 'Could', 'Optionnel');

  /// Construit une priorité d'action.
  const CollabActionPriority(this.id, this.shortLabel, this.labelFr);

  /// Identifiant JSON.
  final String id;

  /// Badge court.
  final String shortLabel;

  /// Libellé français.
  final String labelFr;

  /// Désérialise depuis JSON.
  static CollabActionPriority fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'must' || norm == 'critical' || norm == 'high') {
        return CollabActionPriority.must;
      }
      if (norm == 'could' || norm == 'low' || norm == 'optional') {
        return CollabActionPriority.could;
      }
    }
    return CollabActionPriority.should;
  }
}

/// Nature d'une modification proposée pour le handoff vers l'agent natif.
enum CollabActionCategory {
  /// Ajout d'un nouvel élément (règle, exigence, attribut, garde-fou, test…).
  add('add', 'Ajouter'),

  /// Modification / précision d'un élément existant.
  modify('modify', 'Modifier'),

  /// Simplification ou suppression d'un élément superflu.
  remove('remove', 'Simplifier'),

  /// Clarification d'une ambiguïté ou décision explicite.
  clarify('clarify', 'Clarifier'),

  /// Mitigation d'un risque (sécurité, Jour 2, conformité, coût).
  riskMitigation('risk_mitigation', 'Mitiger un risque');

  /// Construit une catégorie d'action.
  const CollabActionCategory(this.id, this.label);

  /// Identifiant JSON.
  final String id;

  /// Libellé affiché en puce.
  final String label;

  /// Désérialise depuis JSON.
  static CollabActionCategory fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.id == norm || value.name.toLowerCase() == norm) {
          return value;
        }
      }
      if (norm.contains('risk') || norm.contains('mitig')) {
        return CollabActionCategory.riskMitigation;
      }
      if (norm.contains('rem') || norm.contains('del') || norm.contains('simpl')) {
        return CollabActionCategory.remove;
      }
      if (norm.contains('clarif')) return CollabActionCategory.clarify;
      if (norm.contains('add') || norm.contains('creat')) {
        return CollabActionCategory.add;
      }
    }
    return CollabActionCategory.modify;
  }
}

/// Sévérité d'un constat d'Advanced Elicitation.
enum CollabFindingSeverity {
  /// Risque majeur ou faille bloquante.
  critical('critical', 'Critique', 4),

  /// Risque important ou angle mort significatif.
  high('high', 'Élevé', 3),

  /// Point d'amélioration structurant.
  medium('medium', 'Moyen', 2),

  /// Observation ou piste d'optimisation.
  info('info', 'Info', 1);

  /// Construit une sévérité.
  const CollabFindingSeverity(this.id, this.label, this.weight);

  /// Identifiant JSON.
  final String id;

  /// Libellé français.
  final String label;

  /// Poids numérique pour tri décroissant.
  final int weight;

  /// Désérialise depuis JSON.
  static CollabFindingSeverity fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.id == norm || value.label.toLowerCase() == norm) {
          return value;
        }
      }
      if (norm == 'blocker' || norm == 'major') {
        return CollabFindingSeverity.critical;
      }
      if (norm == 'low') return CollabFindingSeverity.info;
    }
    return CollabFindingSeverity.medium;
  }
}

/// Point actionnable cochable destiné au handoff vers l'agent natif de l'atelier.
@immutable
class CollabActionItem {
  /// Crée un item actionnable.
  const CollabActionItem({
    required this.id,
    required this.title,
    required this.concreteChange,
    this.rationale = '',
    this.targetRef = '',
    this.priority = CollabActionPriority.should,
    this.category = CollabActionCategory.modify,
    this.sourceLabel = '',
    this.selectedByDefault = true,
  });

  /// Identifiant stable de l'action dans la session.
  final String id;

  /// Titre court et lisible de la décision ou amélioration.
  final String title;

  /// Instruction concrète à appliquer par l'agent natif de l'atelier.
  final String concreteChange;

  /// Justification métier ou technique issue du débat / de la lentille.
  final String rationale;

  /// Référence optionnelle d'artefact (`EXF-004`, `RG-012`, `ADR-0003`, `SCR-02`…).
  final String targetRef;

  /// Priorité (`must`, `should`, `could`).
  final CollabActionPriority priority;

  /// Catégorie d'action (`add`, `modify`, `remove`, `clarify`, `riskMitigation`).
  final CollabActionCategory category;

  /// Intervenant ou lentille à l'origine du point.
  final String sourceLabel;

  /// Indique si l'item est pré-coché pour le handoff.
  final bool selectedByDefault;

  /// Valide les invariants.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant CollabActionItem requis.');
    }
    if (title.trim().isEmpty) {
      throw const FormatException('Titre CollabActionItem requis.');
    }
  }

  /// Retourne une copie modifiée.
  CollabActionItem copyWith({
    String? id,
    String? title,
    String? concreteChange,
    String? rationale,
    String? targetRef,
    CollabActionPriority? priority,
    CollabActionCategory? category,
    String? sourceLabel,
    bool? selectedByDefault,
  }) => CollabActionItem(
    id: id ?? this.id,
    title: title ?? this.title,
    concreteChange: concreteChange ?? this.concreteChange,
    rationale: rationale ?? this.rationale,
    targetRef: targetRef ?? this.targetRef,
    priority: priority ?? this.priority,
    category: category ?? this.category,
    sourceLabel: sourceLabel ?? this.sourceLabel,
    selectedByDefault: selectedByDefault ?? this.selectedByDefault,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'title': title,
    'concreteChange': concreteChange,
    if (rationale.isNotEmpty) 'rationale': rationale,
    if (targetRef.isNotEmpty) 'targetRef': targetRef,
    'priority': priority.id,
    'category': category.id,
    if (sourceLabel.isNotEmpty) 'sourceLabel': sourceLabel,
    if (!selectedByDefault) 'selectedByDefault': false,
  };

  /// Désérialise depuis JSON.
  factory CollabActionItem.fromJson(Object? raw, {int fallbackIndex = 1}) {
    if (raw is! Map) {
      throw const FormatException('CollabActionItem JSON invalide.');
    }
    final title = (raw['title'] as String? ?? '').trim();
    final change =
        (raw['concreteChange'] as String? ??
                raw['change'] as String? ??
                raw['description'] as String? ??
                title)
            .trim();
    final rawId = (raw['id'] as String? ?? '').trim();
    return CollabActionItem(
      id: rawId.isEmpty ? 'act_$fallbackIndex' : rawId,
      title: title.isEmpty ? change : title,
      concreteChange: change,
      rationale: (raw['rationale'] as String? ?? raw['why'] as String? ?? '')
          .trim(),
      targetRef: (raw['targetRef'] as String? ?? raw['target'] as String? ?? '')
          .trim(),
      priority: CollabActionPriority.fromJson(raw['priority']),
      category: CollabActionCategory.fromJson(raw['category']),
      sourceLabel: (raw['sourceLabel'] as String? ?? raw['source'] as String? ?? '')
          .trim(),
      selectedByDefault: raw['selectedByDefault'] != false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CollabActionItem &&
          other.id == id &&
          other.title == title &&
          other.concreteChange == concreteChange &&
          other.rationale == rationale &&
          other.targetRef == targetRef &&
          other.priority == priority &&
          other.category == category &&
          other.sourceLabel == sourceLabel &&
          other.selectedByDefault == selectedByDefault;

  @override
  int get hashCode => Object.hash(
    id,
    title,
    concreteChange,
    rationale,
    targetRef,
    priority,
    category,
    sourceLabel,
    selectedByDefault,
  );
}

/// Constat structuré produit lors d'une séance d'Advanced Elicitation.
@immutable
class CollabFinding {
  /// Crée un constat d'élicitation.
  const CollabFinding({
    required this.id,
    required this.lensId,
    required this.lensName,
    required this.severity,
    required this.title,
    required this.evidence,
    this.impact = '',
    this.recommendation = '',
    this.targetRef = '',
    this.linkedActionId = '',
  });

  /// Identifiant unique du constat.
  final String id;

  /// Identifiant de la lentille qui a détecté le constat.
  final String lensId;

  /// Libellé de la lentille.
  final String lensName;

  /// Niveau de sévérité.
  final CollabFindingSeverity severity;

  /// Titre synthétique du constat.
  final String title;

  /// Preuve ou observation ancrée dans l'artefact de l'atelier.
  final String evidence;

  /// Conséquence métier, technique ou sécurité si non traité.
  final String impact;

  /// Recommandation concrète.
  final String recommendation;

  /// Référence optionnelle d'artefact (`EXF-004`, `RG-003`, `ADR-0002`…).
  final String targetRef;

  /// Identifiant éventuel du [CollabActionItem] associé dans la synthèse.
  final String linkedActionId;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'lensId': lensId,
    'lensName': lensName,
    'severity': severity.id,
    'title': title,
    'evidence': evidence,
    if (impact.isNotEmpty) 'impact': impact,
    if (recommendation.isNotEmpty) 'recommendation': recommendation,
    if (targetRef.isNotEmpty) 'targetRef': targetRef,
    if (linkedActionId.isNotEmpty) 'linkedActionId': linkedActionId,
  };

  /// Désérialise depuis JSON.
  factory CollabFinding.fromJson(Object? raw, {int fallbackIndex = 1}) {
    if (raw is! Map) {
      throw const FormatException('CollabFinding JSON invalide.');
    }
    final rawId = (raw['id'] as String? ?? '').trim();
    return CollabFinding(
      id: rawId.isEmpty ? 'fnd_$fallbackIndex' : rawId,
      lensId: (raw['lensId'] as String? ?? '').trim(),
      lensName: (raw['lensName'] as String? ?? '').trim(),
      severity: CollabFindingSeverity.fromJson(raw['severity']),
      title: (raw['title'] as String? ?? '').trim(),
      evidence: (raw['evidence'] as String? ?? raw['observation'] as String? ?? '')
          .trim(),
      impact: (raw['impact'] as String? ?? '').trim(),
      recommendation: (raw['recommendation'] as String? ?? '').trim(),
      targetRef: (raw['targetRef'] as String? ?? raw['target'] as String? ?? '')
          .trim(),
      linkedActionId: (raw['linkedActionId'] as String? ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CollabFinding &&
          other.id == id &&
          other.lensId == lensId &&
          other.lensName == lensName &&
          other.severity == severity &&
          other.title == title &&
          other.evidence == evidence &&
          other.impact == impact &&
          other.recommendation == recommendation &&
          other.targetRef == targetRef &&
          other.linkedActionId == linkedActionId;

  @override
  int get hashCode => Object.hash(
    id,
    lensId,
    lensName,
    severity,
    title,
    evidence,
    impact,
    recommendation,
    targetRef,
    linkedActionId,
  );
}

/// Synthèse structurée d'une session Party Mode ou Advanced Elicitation.
@immutable
class WorkshopCollabSynthesis {
  /// Crée une synthèse structurée.
  WorkshopCollabSynthesis({
    this.executiveSummary = '',
    List<String> decisions = const <String>[],
    List<CollabActionItem> actionItems = const <CollabActionItem>[],
    List<CollabFinding> findings = const <CollabFinding>[],
    List<String> risks = const <String>[],
    List<String> openQuestions = const <String>[],
  }) : decisions = List<String>.unmodifiable(decisions),
       actionItems = List<CollabActionItem>.unmodifiable(actionItems),
       findings = List<CollabFinding>.unmodifiable(findings),
       risks = List<String>.unmodifiable(risks),
       openQuestions = List<String>.unmodifiable(openQuestions);

  /// Synthèse vide par défaut.
  static final WorkshopCollabSynthesis empty = WorkshopCollabSynthesis();

  /// Résumé exécutif des échanges / constats.
  final String executiveSummary;

  /// Arbitrages et décisions clés formulés.
  final List<String> decisions;

  /// Liste ordonnée des points actionnables cochables pour le handoff.
  final List<CollabActionItem> actionItems;

  /// Constats détaillés (principalement issus de l'Advanced Elicitation).
  final List<CollabFinding> findings;

  /// Risques et angles morts consolidés.
  final List<String> risks;

  /// Questions ouvertes restant à trancher.
  final List<String> openQuestions;

  /// Vrai si la synthèse contient au moins un contenu exploitable.
  bool get hasContent =>
      executiveSummary.trim().isNotEmpty ||
      decisions.isNotEmpty ||
      actionItems.isNotEmpty ||
      findings.isNotEmpty ||
      risks.isNotEmpty ||
      openQuestions.isNotEmpty;

  /// Retourne une copie modifiée.
  WorkshopCollabSynthesis copyWith({
    String? executiveSummary,
    List<String>? decisions,
    List<CollabActionItem>? actionItems,
    List<CollabFinding>? findings,
    List<String>? risks,
    List<String>? openQuestions,
  }) => WorkshopCollabSynthesis(
    executiveSummary: executiveSummary ?? this.executiveSummary,
    decisions: decisions ?? this.decisions,
    actionItems: actionItems ?? this.actionItems,
    findings: findings ?? this.findings,
    risks: risks ?? this.risks,
    openQuestions: openQuestions ?? this.openQuestions,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'executiveSummary': executiveSummary,
    if (decisions.isNotEmpty) 'decisions': decisions,
    if (actionItems.isNotEmpty)
      'actionItems': <Object?>[for (final a in actionItems) a.toJson()],
    if (findings.isNotEmpty)
      'findings': <Object?>[for (final f in findings) f.toJson()],
    if (risks.isNotEmpty) 'risks': risks,
    if (openQuestions.isNotEmpty) 'openQuestions': openQuestions,
  };

  /// Désérialise depuis JSON.
  factory WorkshopCollabSynthesis.fromJson(Object? raw) {
    if (raw is! Map) return WorkshopCollabSynthesis.empty;
    final rawActions = raw['actionItems'];
    final actions = <CollabActionItem>[];
    if (rawActions is List) {
      for (var i = 0; i < rawActions.length; i++) {
        try {
          final item = CollabActionItem.fromJson(
            rawActions[i],
            fallbackIndex: i + 1,
          );
          if (item.title.isNotEmpty || item.concreteChange.isNotEmpty) {
            actions.add(item);
          }
        } catch (_) {}
      }
    }
    final rawFindings = raw['findings'];
    final findings = <CollabFinding>[];
    if (rawFindings is List) {
      for (var i = 0; i < rawFindings.length; i++) {
        try {
          final finding = CollabFinding.fromJson(
            rawFindings[i],
            fallbackIndex: i + 1,
          );
          if (finding.title.isNotEmpty || finding.evidence.isNotEmpty) {
            findings.add(finding);
          }
        } catch (_) {}
      }
    }
    return WorkshopCollabSynthesis(
      executiveSummary: (raw['executiveSummary'] as String? ?? '').trim(),
      decisions: _readStringList(raw['decisions']),
      actionItems: actions,
      findings: findings,
      risks: _readStringList(raw['risks']),
      openQuestions: _readStringList(raw['openQuestions']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkshopCollabSynthesis &&
          other.executiveSummary == executiveSummary &&
          listEquals(other.decisions, decisions) &&
          listEquals(other.actionItems, actionItems) &&
          listEquals(other.findings, findings) &&
          listEquals(other.risks, risks) &&
          listEquals(other.openQuestions, openQuestions);

  @override
  int get hashCode => Object.hash(
    executiveSummary,
    Object.hashAll(decisions),
    Object.hashAll(actionItems),
    Object.hashAll(findings),
    Object.hashAll(risks),
    Object.hashAll(openQuestions),
  );
}

/// Session complète de Party Mode ou d'Advanced Elicitation attachée à un
/// atelier via son [scopeKey] et persistée localement sous `.local/`.
@immutable
class WorkshopCollabSession {
  /// Crée une session collaborative immuable.
  WorkshopCollabSession({
    required this.id,
    required this.scopeKey,
    required this.workshopKind,
    required this.workshopTitle,
    required this.mode,
    List<ThreeAmigosParticipant> participants = const <ThreeAmigosParticipant>[],
    List<ElicitationLens> lenses = const <ElicitationLens>[],
    this.roundsCount = 1,
    this.goalNotes = '',
    this.allowInteractiveQuestions = true,
    List<String> codebaseLabels = const <String>[],
    List<ThreeAmigosTurn> turns = const <ThreeAmigosTurn>[],
    this.synthesis,
    this.pausedAtRound,
    this.pausedAtParticipantIndex,
    Set<String> appliedActionIds = const <String>{},
    Map<String, String> dismissedActionReasons = const <String, String>{},
    this.lastAppliedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : participants = List<ThreeAmigosParticipant>.unmodifiable(participants),
       lenses = List<ElicitationLens>.unmodifiable(lenses),
       codebaseLabels = List<String>.unmodifiable(codebaseLabels),
       turns = List<ThreeAmigosTurn>.unmodifiable(turns),
       appliedActionIds = Set<String>.unmodifiable(appliedActionIds),
       dismissedActionReasons = Map<String, String>.unmodifiable(
         dismissedActionReasons,
       ),
       createdAt = (createdAt ?? DateTime.now()).toUtc(),
       updatedAt = (updatedAt ?? createdAt ?? DateTime.now()).toUtc();

  /// Identifiant unique de la session (`collab_...`).
  final String id;

  /// Clé d'atelier permettant de retrouver les sessions locales de cet écran.
  final String scopeKey;

  /// Famille d'atelier.
  final SpecWorkshopKind workshopKind;

  /// Titre lisible de l'atelier au moment de la session.
  final String workshopTitle;

  /// Mode de la session (`partyMode` ou `elicitation`).
  final WorkshopCollabMode mode;

  /// Personas sélectionnés (pour `partyMode`).
  final List<ThreeAmigosParticipant> participants;

  /// Lentilles d'élicitation appliquées (pour `elicitation` ou en cadre d'un `partyMode`).
  final List<ElicitationLens> lenses;

  /// Nombre de tours de table demandés (`1..3`).
  final int roundsCount;

  /// Consigne libre ou focus initial fourni par l'utilisateur.
  final String goalNotes;

  /// Autorise les agents à poser un questionnaire interactif `VibeAskUserCard`.
  final bool allowInteractiveQuestions;

  /// Libellés des dépôts locaux consultés en lecture seule durant la session.
  final List<String> codebaseLabels;

  /// Fil chronologique des interventions (personas, lentilles, notes humaines, synthèse).
  final List<ThreeAmigosTurn> turns;

  /// Synthèse structurée et actions cochables.
  final WorkshopCollabSynthesis? synthesis;

  /// Tour en pause lorsqu'un questionnaire interactif attend une réponse.
  final int? pausedAtRound;

  /// Index d'intervenant en pause.
  final int? pausedAtParticipantIndex;

  /// Identifiants d'actions déjà transmises à l'agent natif.
  final Set<String> appliedActionIds;

  /// Justifications saisies pour les actions explicitement écartées.
  final Map<String, String> dismissedActionReasons;

  /// Date du dernier handoff vers l'agent natif.
  final DateTime? lastAppliedAt;

  /// Date UTC de création.
  final DateTime createdAt;

  /// Date UTC de dernière mise à jour.
  final DateTime updatedAt;

  /// Dernier numéro de tour observé.
  int get latestRoundNumber {
    var maxRound = 0;
    for (final turn in turns) {
      if (turn.roundNumber > maxRound) maxRound = turn.roundNumber;
    }
    return maxRound;
  }

  /// Tour contenant un questionnaire interactif encore en attente, le cas échéant.
  ThreeAmigosTurn? get pendingAskUserTurn {
    for (var i = turns.length - 1; i >= 0; i--) {
      if (turns[i].hasPendingAskUser) return turns[i];
    }
    return null;
  }

  /// Nombre d'actions proposées non encore appliquées.
  int get pendingActionsCount {
    final items = synthesis?.actionItems ?? const <CollabActionItem>[];
    return items.where((a) => !appliedActionIds.contains(a.id)).length;
  }

  /// Métriques d'usage IA cumulées de tous les tours de la session.
  Iterable<AiUsageMetrics?> get turnUsages => turns.map((t) => t.usage);

  /// Résumé léger pour `index.json`.
  WorkshopCollabSessionIndexEntry toIndexEntry() =>
      WorkshopCollabSessionIndexEntry(
        id: id,
        scopeKey: scopeKey,
        workshopKind: workshopKind,
        workshopTitle: workshopTitle,
        mode: mode,
        label: _buildIndexLabel(),
        turnsCount: turns.length,
        actionsCount: synthesis?.actionItems.length ?? 0,
        appliedActionsCount: appliedActionIds.length,
        findingsCount: synthesis?.findings.length ?? 0,
        createdAt: createdAt,
        updatedAt: updatedAt,
      );

  String _buildIndexLabel() {
    if (mode == WorkshopCollabMode.elicitation) {
      if (lenses.isEmpty) return 'Élicitation avancée';
      return lenses.map((l) => l.shortLabel).join(' + ');
    }
    if (participants.isEmpty) return 'Party Mode';
    final names = participants.take(3).map((p) => p.name).join(', ');
    final extra = participants.length > 3 ? ' +${participants.length - 3}' : '';
    final lensSuffix = lenses.isEmpty
        ? ''
        : ' · ${lenses.first.shortLabel}';
    return '$names$extra$lensSuffix';
  }

  /// Valide les invariants.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de session collaboratif requis.');
    }
    if (scopeKey.trim().isEmpty) {
      throw const FormatException('scopeKey de session collaboratif requis.');
    }
  }

  /// Copie modifiée.
  WorkshopCollabSession copyWith({
    String? id,
    String? scopeKey,
    SpecWorkshopKind? workshopKind,
    String? workshopTitle,
    WorkshopCollabMode? mode,
    List<ThreeAmigosParticipant>? participants,
    List<ElicitationLens>? lenses,
    int? roundsCount,
    String? goalNotes,
    bool? allowInteractiveQuestions,
    List<String>? codebaseLabels,
    List<ThreeAmigosTurn>? turns,
    WorkshopCollabSynthesis? synthesis,
    bool clearSynthesis = false,
    int? pausedAtRound,
    int? pausedAtParticipantIndex,
    bool clearPause = false,
    Set<String>? appliedActionIds,
    Map<String, String>? dismissedActionReasons,
    DateTime? lastAppliedAt,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => WorkshopCollabSession(
    id: id ?? this.id,
    scopeKey: scopeKey ?? this.scopeKey,
    workshopKind: workshopKind ?? this.workshopKind,
    workshopTitle: workshopTitle ?? this.workshopTitle,
    mode: mode ?? this.mode,
    participants: participants ?? this.participants,
    lenses: lenses ?? this.lenses,
    roundsCount: roundsCount ?? this.roundsCount,
    goalNotes: goalNotes ?? this.goalNotes,
    allowInteractiveQuestions:
        allowInteractiveQuestions ?? this.allowInteractiveQuestions,
    codebaseLabels: codebaseLabels ?? this.codebaseLabels,
    turns: turns ?? this.turns,
    synthesis: clearSynthesis ? null : (synthesis ?? this.synthesis),
    pausedAtRound: clearPause ? null : (pausedAtRound ?? this.pausedAtRound),
    pausedAtParticipantIndex: clearPause
        ? null
        : (pausedAtParticipantIndex ?? this.pausedAtParticipantIndex),
    appliedActionIds: appliedActionIds ?? this.appliedActionIds,
    dismissedActionReasons:
        dismissedActionReasons ?? this.dismissedActionReasons,
    lastAppliedAt: lastAppliedAt ?? this.lastAppliedAt,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'format': 'super_spec_forge.workshop_collab_session',
    'version': 1,
    'id': id,
    'scopeKey': scopeKey,
    'workshopKind': workshopKind.id,
    'workshopTitle': workshopTitle,
    'mode': mode.id,
    if (participants.isNotEmpty)
      'participants': <Object?>[for (final p in participants) p.toJson()],
    if (lenses.isNotEmpty)
      'lenses': <Object?>[for (final l in lenses) l.toJson()],
    'roundsCount': roundsCount,
    if (goalNotes.isNotEmpty) 'goalNotes': goalNotes,
    'allowInteractiveQuestions': allowInteractiveQuestions,
    if (codebaseLabels.isNotEmpty) 'codebaseLabels': codebaseLabels,
    if (turns.isNotEmpty) 'turns': <Object?>[for (final t in turns) t.toJson()],
    if (synthesis != null) 'synthesis': synthesis!.toJson(),
    if (pausedAtRound != null) 'pausedAtRound': pausedAtRound,
    if (pausedAtParticipantIndex != null)
      'pausedAtParticipantIndex': pausedAtParticipantIndex,
    if (appliedActionIds.isNotEmpty)
      'appliedActionIds': (appliedActionIds.toList()..sort()),
    if (dismissedActionReasons.isNotEmpty)
      'dismissedActionReasons': dismissedActionReasons,
    if (lastAppliedAt != null)
      'lastAppliedAt': lastAppliedAt!.toUtc().toIso8601String(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory WorkshopCollabSession.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('WorkshopCollabSession JSON invalide.');
    }
    final rawParticipants = raw['participants'];
    final participants = <ThreeAmigosParticipant>[];
    if (rawParticipants is List) {
      for (final item in rawParticipants) {
        try {
          participants.add(ThreeAmigosParticipant.fromJson(item));
        } catch (_) {}
      }
    }
    final rawLenses = raw['lenses'];
    final lenses = <ElicitationLens>[];
    if (rawLenses is List) {
      for (final item in rawLenses) {
        try {
          lenses.add(ElicitationLens.fromJson(item));
        } catch (_) {}
      }
    }
    final rawTurns = raw['turns'];
    final turns = <ThreeAmigosTurn>[];
    if (rawTurns is List) {
      for (final item in rawTurns) {
        try {
          turns.add(ThreeAmigosTurn.fromJson(item));
        } catch (_) {}
      }
    }
    final dismissed = <String, String>{};
    final rawDismissed = raw['dismissedActionReasons'];
    if (rawDismissed is Map) {
      for (final entry in rawDismissed.entries) {
        final k = '${entry.key}'.trim();
        final v = '${entry.value ?? ''}'.trim();
        if (k.isNotEmpty && v.isNotEmpty) dismissed[k] = v;
      }
    }
    return WorkshopCollabSession(
      id: (raw['id'] as String? ?? '').trim(),
      scopeKey: (raw['scopeKey'] as String? ?? '').trim(),
      workshopKind: SpecWorkshopKind.fromId(raw['workshopKind']),
      workshopTitle: (raw['workshopTitle'] as String? ?? '').trim(),
      mode: WorkshopCollabMode.fromJson(raw['mode']),
      participants: participants,
      lenses: lenses,
      roundsCount: (raw['roundsCount'] is num)
          ? (raw['roundsCount'] as num).toInt().clamp(1, 5)
          : 1,
      goalNotes: (raw['goalNotes'] as String? ?? '').trim(),
      allowInteractiveQuestions: raw['allowInteractiveQuestions'] != false,
      codebaseLabels: _readStringList(raw['codebaseLabels']),
      turns: turns,
      synthesis: raw['synthesis'] is Map
          ? WorkshopCollabSynthesis.fromJson(raw['synthesis'])
          : null,
      pausedAtRound: raw['pausedAtRound'] is num
          ? (raw['pausedAtRound'] as num).toInt()
          : null,
      pausedAtParticipantIndex: raw['pausedAtParticipantIndex'] is num
          ? (raw['pausedAtParticipantIndex'] as num).toInt()
          : null,
      appliedActionIds: _readStringList(raw['appliedActionIds']).toSet(),
      dismissedActionReasons: dismissed,
      lastAppliedAt: _parseDate(raw['lastAppliedAt']),
      createdAt: _parseDate(raw['createdAt']),
      updatedAt: _parseDate(raw['updatedAt']),
    );
  }
}

/// Entrée légère de l'index `.local/workshop_collab/index.json`.
@immutable
class WorkshopCollabSessionIndexEntry {
  /// Crée une entrée d'index.
  WorkshopCollabSessionIndexEntry({
    required this.id,
    required this.scopeKey,
    required this.workshopKind,
    required this.workshopTitle,
    required this.mode,
    required this.label,
    this.turnsCount = 0,
    this.actionsCount = 0,
    this.appliedActionsCount = 0,
    this.findingsCount = 0,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) : createdAt = (createdAt ?? DateTime.now()).toUtc(),
       updatedAt = (updatedAt ?? createdAt ?? DateTime.now()).toUtc();

  /// Identifiant de session.
  final String id;

  /// Clé d'atelier.
  final String scopeKey;

  /// Famille d'atelier.
  final SpecWorkshopKind workshopKind;

  /// Titre d'atelier.
  final String workshopTitle;

  /// Mode (`partyMode` ou `elicitation`).
  final WorkshopCollabMode mode;

  /// Libellé synthétique (ex. `PO, Architecte, QA` ou `Red Team + Cas limites`).
  final String label;

  /// Nombre total de tours.
  final int turnsCount;

  /// Nombre d'actions proposées.
  final int actionsCount;

  /// Nombre d'actions appliquées.
  final int appliedActionsCount;

  /// Nombre de constats d'élicitation.
  final int findingsCount;

  /// Date UTC de création.
  final DateTime createdAt;

  /// Date UTC de dernière mise à jour.
  final DateTime updatedAt;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'scopeKey': scopeKey,
    'workshopKind': workshopKind.id,
    'workshopTitle': workshopTitle,
    'mode': mode.id,
    'label': label,
    'turnsCount': turnsCount,
    'actionsCount': actionsCount,
    'appliedActionsCount': appliedActionsCount,
    'findingsCount': findingsCount,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory WorkshopCollabSessionIndexEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('WorkshopCollabSessionIndexEntry invalide.');
    }
    return WorkshopCollabSessionIndexEntry(
      id: (raw['id'] as String? ?? '').trim(),
      scopeKey: (raw['scopeKey'] as String? ?? '').trim(),
      workshopKind: SpecWorkshopKind.fromId(raw['workshopKind']),
      workshopTitle: (raw['workshopTitle'] as String? ?? '').trim(),
      mode: WorkshopCollabMode.fromJson(raw['mode']),
      label: (raw['label'] as String? ?? '').trim(),
      turnsCount: (raw['turnsCount'] is num)
          ? (raw['turnsCount'] as num).toInt()
          : 0,
      actionsCount: (raw['actionsCount'] is num)
          ? (raw['actionsCount'] as num).toInt()
          : 0,
      appliedActionsCount: (raw['appliedActionsCount'] is num)
          ? (raw['appliedActionsCount'] as num).toInt()
          : 0,
      findingsCount: (raw['findingsCount'] is num)
          ? (raw['findingsCount'] as num).toInt()
          : 0,
      createdAt: _parseDate(raw['createdAt']),
      updatedAt: _parseDate(raw['updatedAt']),
    );
  }
}

/// Presets personnalisés locaux (personas & lentilles custom) persistés sous
/// `.local/workshop_collab/custom_presets.json`.
@immutable
class WorkshopCollabCustomPresets {
  /// Crée un conteneur de presets personnalisés.
  WorkshopCollabCustomPresets({
    List<ThreeAmigosParticipant> customParticipants =
        const <ThreeAmigosParticipant>[],
    List<ElicitationLens> customLenses = const <ElicitationLens>[],
  }) : customParticipants = List<ThreeAmigosParticipant>.unmodifiable(
         customParticipants,
       ),
       customLenses = List<ElicitationLens>.unmodifiable(customLenses);

  /// Presets vides par défaut.
  static final WorkshopCollabCustomPresets empty = WorkshopCollabCustomPresets();

  /// Personas ajoutés par l'utilisateur, réutilisables partout (Party Mode + Three Amigos).
  final List<ThreeAmigosParticipant> customParticipants;

  /// Lentilles d'élicitation personnalisées.
  final List<ElicitationLens> customLenses;

  /// Retourne une copie modifiée.
  WorkshopCollabCustomPresets copyWith({
    List<ThreeAmigosParticipant>? customParticipants,
    List<ElicitationLens>? customLenses,
  }) => WorkshopCollabCustomPresets(
    customParticipants: customParticipants ?? this.customParticipants,
    customLenses: customLenses ?? this.customLenses,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'format': 'super_spec_forge.workshop_collab_presets',
    'version': 1,
    'customParticipants': <Object?>[
      for (final p in customParticipants) p.toJson(),
    ],
    'customLenses': <Object?>[for (final l in customLenses) l.toJson()],
  };

  /// Désérialise depuis JSON.
  factory WorkshopCollabCustomPresets.fromJson(Object? raw) {
    if (raw is! Map) return WorkshopCollabCustomPresets.empty;
    final participants = <ThreeAmigosParticipant>[];
    final rawP = raw['customParticipants'];
    if (rawP is List) {
      for (final item in rawP) {
        try {
          participants.add(
            ThreeAmigosParticipant.fromJson(item).copyWith(isCustom: true),
          );
        } catch (_) {}
      }
    }
    final lenses = <ElicitationLens>[];
    final rawL = raw['customLenses'];
    if (rawL is List) {
      for (final item in rawL) {
        try {
          lenses.add(ElicitationLens.fromJson(item).copyWith(isCustom: true));
        } catch (_) {}
      }
    }
    return WorkshopCollabCustomPresets(
      customParticipants: participants,
      customLenses: lenses,
    );
  }
}

List<String> _readStringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return <String>[
    for (final item in raw)
      if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
  ];
}

DateTime? _parseDate(Object? raw) {
  if (raw is! String || raw.trim().isEmpty) return null;
  return DateTime.tryParse(raw.trim())?.toUtc();
}
