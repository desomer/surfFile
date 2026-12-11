/// Modèles immuables du Wizard de création de User Stories à partir d'une
/// Feature validée (Spec + UX + Gherkin BDD) ([UserStorySlicingStrategy],
/// [UserStoryGranularity], [FeatureReadinessReport], [UserStoryDraft],
/// [UserStoryInvestIssue], [FeatureCoverageReport], [UserStoryResyncPreview]).
library;

import 'package:flutter/foundation.dart';

import '../spec_cahier_des_charges.dart';
import 'run_recurring_task.dart';
import 'run_request.dart';

/// Stratégie de découpage vertical d'une Feature en User Stories.
enum UserStorySlicingStrategy {
  /// Découpage vertical orienté valeur utilisateur (méthode SPIDR).
  verticalSpidr(
    label: 'Tranches verticales (SPIDR)',
    shortLabel: 'SPIDR Vertical',
    description:
        'Regroupe chaque incrément livrable de bout en bout (récit métier + écran(s) UX + règles + scénarios Gherkin). Recommandé.',
  ),

  /// Une User Story par Feature Gherkin (`BDD-xxx`).
  byGherkinFeature(
    label: 'Par Feature Gherkin (BDD)',
    shortLabel: 'Par BDD',
    description:
        'Exploite directement le récit « En tant que / Je veux / Afin de » et les scénarios de chaque GherkinFeatureSpec.',
  ),

  /// Une User Story par exigence fonctionnelle (`EXF-xxx`) ou Use Case.
  byRequirementOrUseCase(
    label: 'Par Exigence / Use Case (EXF)',
    shortLabel: 'Par EXF / UC',
    description:
        'Découpe une story par exigence fonctionnelle (ou cas d’usage) en y rattachant les écrans, règles et scénarios associés.',
  ),

  /// Une User Story par écran UX (`SCR-xxx`).
  byUxScreen(
    label: 'Par Écran UX (SCR)',
    shortLabel: 'Par Écran UX',
    description:
        'Structure le backlog par écran utilisateur en agrégeant ses actions, règles de gestion et scénarios Gherkin.',
  );

  /// Construit une stratégie de découpage.
  const UserStorySlicingStrategy({
    required this.label,
    required this.shortLabel,
    required this.description,
  });

  /// Libellé complet affiché dans le wizard.
  final String label;

  /// Libellé court pour badges ou chips.
  final String shortLabel;

  /// Explication métier en français.
  final String description;
}

/// Granularité cible souhaitée pour chaque User Story générée.
enum UserStoryGranularity {
  /// Petites stories fines livrables en 1 à 2 jours-homme.
  small(
    label: 'Fine (1–2 j/h)',
    maxScenariosPerStory: 3,
    defaultEffortDays: 1.5,
    description: 'Découpage fin orienté flux continu et revue rapide.',
  ),

  /// Granularité standard d'un sprint (2 à 4 jours-homme).
  standard(
    label: 'Standard (2–4 j/h)',
    maxScenariosPerStory: 6,
    defaultEffortDays: 3.0,
    description: 'Équilibre idéal entre valeur métier livrée et testabilité.',
  ),

  /// Stories plus larges regroupant un parcours complet (4 à 6 jours-homme).
  coarse(
    label: 'Large (4–6 j/h)',
    maxScenariosPerStory: 10,
    defaultEffortDays: 5.0,
    description: 'Regroupe les scénarios connexes d’un même module ou écran.',
  );

  /// Construit une granularité cible.
  const UserStoryGranularity({
    required this.label,
    required this.maxScenariosPerStory,
    required this.defaultEffortDays,
    required this.description,
  });

  /// Libellé court affiché.
  final String label;

  /// Seuil indicatif de scénarios Gherkin avant alerte de taille INVEST.
  final int maxScenariosPerStory;

  /// Effort indicatif par défaut en jours-homme.
  final double defaultEffortDays;

  /// Description explicative.
  final String description;
}

/// Configuration de génération et de cadrage choisie à l'étape 2 du wizard.
@immutable
class UserStorySlicingConfig {
  /// Crée une configuration de découpage.
  UserStorySlicingConfig({
    this.strategy = UserStorySlicingStrategy.verticalSpidr,
    this.granularity = UserStoryGranularity.standard,
    Set<RequirementPriority> includedPriorities = const <RequirementPriority>{
      RequirementPriority.must,
      RequirementPriority.should,
    },
    this.includeTechnicalEnabler = false,
    this.customGuidance = '',
  }) : includedPriorities = Set<RequirementPriority>.unmodifiable(
         includedPriorities,
       );

  /// Stratégie de découpage sélectionnée.
  final UserStorySlicingStrategy strategy;

  /// Granularité cible des stories.
  final UserStoryGranularity granularity;

  /// Priorités MoSCoW incluses dans le découpage.
  final Set<RequirementPriority> includedPriorities;

  /// Ajoute un ticket technique/architecture socle (Enabler) si pertinent.
  final bool includeTechnicalEnabler;

  /// Consignes libres transmises au moteur/IA (ex. découper Lot 1 / Lot 2).
  final String customGuidance;

  /// Copie modifiée.
  UserStorySlicingConfig copyWith({
    UserStorySlicingStrategy? strategy,
    UserStoryGranularity? granularity,
    Set<RequirementPriority>? includedPriorities,
    bool? includeTechnicalEnabler,
    String? customGuidance,
  }) => UserStorySlicingConfig(
    strategy: strategy ?? this.strategy,
    granularity: granularity ?? this.granularity,
    includedPriorities: includedPriorities ?? this.includedPriorities,
    includeTechnicalEnabler:
        includeTechnicalEnabler ?? this.includeTechnicalEnabler,
    customGuidance: customGuidance ?? this.customGuidance,
  );
}

/// État de maturité d'un des 3 piliers (Spec, UX, Gherkin BDD) d'une Feature.
enum FeaturePillarStatus {
  /// Pilier entièrement validé avec contenu réel.
  validated('Validé'),

  /// Pilier partiellement renseigné ou non encore validé formellement.
  partial('Partiel'),

  /// Aucun contenu renseigné sur ce pilier.
  missing('Absent');

  const FeaturePillarStatus(this.label);

  /// Libellé affiché en français.
  final String label;
}

/// Bilan de maturité (Readiness Gate) d'une `SpecFeatureSpec` avant slicing.
@immutable
class FeatureReadinessReport {
  /// Construit un rapport de maturité.
  FeatureReadinessReport({
    required this.specStatus,
    required this.uxStatus,
    required this.qaStatus,
    required this.requirementsCount,
    required this.useCasesCount,
    required this.businessRulesCount,
    required this.businessObjectsCount,
    required this.journeysCount,
    required this.screensCount,
    required this.documentsCount,
    required this.gherkinFeaturesCount,
    required this.gherkinScenariosCount,
    required this.fixturesCount,
    required this.tddSuitesCount,
    required this.specValidatedStages,
    required this.specTotalStages,
    required this.uxValidatedStages,
    required this.uxTotalStages,
    required this.qaValidatedStages,
    required this.qaTotalStages,
    List<String> warnings = const <String>[],
  }) : warnings = List<String>.unmodifiable(warnings);

  /// Statut du pilier Spécification métier.
  final FeaturePillarStatus specStatus;

  /// Statut du pilier UX & Parcours.
  final FeaturePillarStatus uxStatus;

  /// Statut du pilier BDD Gherkin & QA.
  final FeaturePillarStatus qaStatus;

  /// Compteurs Spec métier.
  final int requirementsCount;
  final int useCasesCount;
  final int businessRulesCount;
  final int businessObjectsCount;

  /// Compteurs UX.
  final int journeysCount;
  final int screensCount;
  final int documentsCount;

  /// Compteurs QA / Gherkin BDD.
  final int gherkinFeaturesCount;
  final int gherkinScenariosCount;
  final int fixturesCount;
  final int tddSuitesCount;

  /// Progression par étapes validées.
  final int specValidatedStages;
  final int specTotalStages;
  final int uxValidatedStages;
  final int uxTotalStages;
  final int qaValidatedStages;
  final int qaTotalStages;

  /// Avertissements souples affichés si un pilier est incomplet.
  final List<String> warnings;

  /// Vrai si les 3 piliers sont validés.
  bool get isFullyValidated =>
      specStatus == FeaturePillarStatus.validated &&
      uxStatus == FeaturePillarStatus.validated &&
      qaStatus == FeaturePillarStatus.validated;

  /// Vrai si la Feature contient au moins un artefact exploitable pour le slicing.
  bool get hasAnyActionableArtifact =>
      requirementsCount > 0 ||
      useCasesCount > 0 ||
      businessRulesCount > 0 ||
      screensCount > 0 ||
      journeysCount > 0 ||
      gherkinFeaturesCount > 0 ||
      gherkinScenariosCount > 0;

  /// Score synthétique de préparation sur 100.
  int get readinessPercent {
    int scoreFor(FeaturePillarStatus st) => switch (st) {
      FeaturePillarStatus.validated => 100,
      FeaturePillarStatus.partial => 55,
      FeaturePillarStatus.missing => 0,
    };
    return ((scoreFor(specStatus) + scoreFor(uxStatus) + scoreFor(qaStatus)) /
            3)
        .round();
  }
}

/// Brouillon éditable d'une User Story candidate dans le wizard avant création
/// dans le backlog (`RunRequest`).
@immutable
class UserStoryDraft {
  /// Construit un brouillon de User Story immuable.
  UserStoryDraft({
    required this.id,
    this.selected = true,
    this.order = 1,
    required this.title,
    this.asA = '',
    this.iWant = '',
    this.soThat = '',
    this.contextNotes = '',
    this.outOfScope = '',
    this.type = RunRequestType.productEnhancement,
    this.businessImpact = RunImpactLevel.medium,
    this.technicalImpact = RunImpactLevel.medium,
    this.complexity = RunRequestLevel.medium,
    this.risk = RunRequestLevel.low,
    this.estimatedEffortDays,
    this.ownerRole = 'Équipe Build',
    List<String> tags = const <String>[],
    List<String> requirementIds = const <String>[],
    List<String> businessRuleIds = const <String>[],
    List<String> journeyIds = const <String>[],
    List<String> screenIds = const <String>[],
    List<String> gherkinScenarioIds = const <String>[],
    List<String> fixtureIds = const <String>[],
    List<String> dependsOnDraftIds = const <String>[],
    List<RunRequestSubtask> subtasks = const <RunRequestSubtask>[],
    List<SpecForgeTaskTarget> wizardTargets = const <SpecForgeTaskTarget>[],
    List<ItScopeLayer> itLayers = const <ItScopeLayer>[],
    this.acceptanceCriteriaOverride = '',
    this.existingRequestId,
  }) : tags = List<String>.unmodifiable(tags),
       requirementIds = List<String>.unmodifiable(requirementIds),
       businessRuleIds = List<String>.unmodifiable(businessRuleIds),
       journeyIds = List<String>.unmodifiable(journeyIds),
       screenIds = List<String>.unmodifiable(screenIds),
       gherkinScenarioIds = List<String>.unmodifiable(gherkinScenarioIds),
       fixtureIds = List<String>.unmodifiable(fixtureIds),
       dependsOnDraftIds = List<String>.unmodifiable(dependsOnDraftIds),
       subtasks = List<RunRequestSubtask>.unmodifiable(subtasks),
       wizardTargets = List<SpecForgeTaskTarget>.unmodifiable(wizardTargets),
       itLayers = List<ItScopeLayer>.unmodifiable(itLayers);

  /// Identifiant temporaire du brouillon dans la session wizard (ex. `us_1`).
  final String id;

  /// Indique si cette User Story est sélectionnée pour création.
  final bool selected;

  /// Ordre séquentiel recommandé de réalisation (1-based).
  final int order;

  /// Titre court et orienté action de la User Story.
  final String title;

  /// Persona cible (« En tant que … »).
  final String asA;

  /// Capacité attendue (« Je veux … »).
  final String iWant;

  /// Valeur métier attendue (« Afin de … »).
  final String soThat;

  /// Contexte complémentaire, règles clés ou notes techniques.
  final String contextNotes;

  /// Éléments explicitement exclus de cette tranche.
  final String outOfScope;

  /// Typologie `RunRequestType` cible (par défaut `productEnhancement`).
  final RunRequestType type;

  /// Impact business évalué.
  final RunImpactLevel businessImpact;

  /// Impact technique évalué.
  final RunImpactLevel technicalImpact;

  /// Complexité évaluée.
  final RunRequestLevel complexity;

  /// Risque évalué.
  final RunRequestLevel risk;

  /// Effort indicatif en jours-homme.
  final double? estimatedEffortDays;

  /// Rôle responsable cible.
  final String ownerRole;

  /// Étiquettes de classification.
  final List<String> tags;

  /// Identifiants des exigences fonctionnelles (`FunctionalRequirement.id`) couvertes.
  final List<String> requirementIds;

  /// Identifiants des règles de gestion (`BusinessRuleSpec.id`) couvertes.
  final List<String> businessRuleIds;

  /// Identifiants des parcours UX (`UxJourneySpec.id`) couverts.
  final List<String> journeyIds;

  /// Identifiants des écrans UX (`UxScreenSpec.id`) couverts.
  final List<String> screenIds;

  /// Identifiants des scénarios Gherkin (`GherkinScenarioSpec.id`) couverts.
  final List<String> gherkinScenarioIds;

  /// Identifiants des fixtures QA (`QaFixtureSpec.id`) mobilisées.
  final List<String> fixtureIds;

  /// Identifiants des brouillons [UserStoryDraft.id] prérequis (`isBlockedBy`).
  final List<String> dependsOnDraftIds;

  /// Sous-tâches initiales de réalisation.
  final List<RunRequestSubtask> subtasks;

  /// Ateliers SpecForge recommandés pour réaliser cette story.
  final List<SpecForgeTaskTarget> wizardTargets;

  /// Couches IT impactées (`frontend`, `backend`, `database`, etc.).
  final List<ItScopeLayer> itLayers;

  /// Critères d'acceptation personnalisés additionnels ou de remplacement (optionnel).
  final String acceptanceCriteriaOverride;

  /// Identifiant d'une `RunRequest` déjà existante dans le backlog si correspondance détectée.
  final String? existingRequestId;

  /// Indique si le récit canonique (En tant que / Je veux / Afin de) est complet.
  bool get hasCompleteNarrative =>
      asA.trim().isNotEmpty &&
      iWant.trim().isNotEmpty &&
      soThat.trim().isNotEmpty;

  /// Nombre total d'artefacts Spec / UX / BDD rattachés.
  int get totalLinkedArtifacts =>
      requirementIds.length +
      businessRuleIds.length +
      screenIds.length +
      gherkinScenarioIds.length;

  /// Copie modifiée.
  UserStoryDraft copyWith({
    String? id,
    bool? selected,
    int? order,
    String? title,
    String? asA,
    String? iWant,
    String? soThat,
    String? contextNotes,
    String? outOfScope,
    RunRequestType? type,
    RunImpactLevel? businessImpact,
    RunImpactLevel? technicalImpact,
    RunRequestLevel? complexity,
    RunRequestLevel? risk,
    double? estimatedEffortDays,
    bool clearEstimatedEffortDays = false,
    String? ownerRole,
    List<String>? tags,
    List<String>? requirementIds,
    List<String>? businessRuleIds,
    List<String>? journeyIds,
    List<String>? screenIds,
    List<String>? gherkinScenarioIds,
    List<String>? fixtureIds,
    List<String>? dependsOnDraftIds,
    List<RunRequestSubtask>? subtasks,
    List<SpecForgeTaskTarget>? wizardTargets,
    List<ItScopeLayer>? itLayers,
    String? acceptanceCriteriaOverride,
    String? existingRequestId,
    bool clearExistingRequestId = false,
  }) => UserStoryDraft(
    id: id ?? this.id,
    selected: selected ?? this.selected,
    order: order ?? this.order,
    title: title ?? this.title,
    asA: asA ?? this.asA,
    iWant: iWant ?? this.iWant,
    soThat: soThat ?? this.soThat,
    contextNotes: contextNotes ?? this.contextNotes,
    outOfScope: outOfScope ?? this.outOfScope,
    type: type ?? this.type,
    businessImpact: businessImpact ?? this.businessImpact,
    technicalImpact: technicalImpact ?? this.technicalImpact,
    complexity: complexity ?? this.complexity,
    risk: risk ?? this.risk,
    estimatedEffortDays: clearEstimatedEffortDays
        ? null
        : (estimatedEffortDays ?? this.estimatedEffortDays),
    ownerRole: ownerRole ?? this.ownerRole,
    tags: tags ?? this.tags,
    requirementIds: requirementIds ?? this.requirementIds,
    businessRuleIds: businessRuleIds ?? this.businessRuleIds,
    journeyIds: journeyIds ?? this.journeyIds,
    screenIds: screenIds ?? this.screenIds,
    gherkinScenarioIds: gherkinScenarioIds ?? this.gherkinScenarioIds,
    fixtureIds: fixtureIds ?? this.fixtureIds,
    dependsOnDraftIds: dependsOnDraftIds ?? this.dependsOnDraftIds,
    subtasks: subtasks ?? this.subtasks,
    wizardTargets: wizardTargets ?? this.wizardTargets,
    itLayers: itLayers ?? this.itLayers,
    acceptanceCriteriaOverride:
        acceptanceCriteriaOverride ?? this.acceptanceCriteriaOverride,
    existingRequestId: clearExistingRequestId
        ? null
        : (existingRequestId ?? this.existingRequestId),
  );

  @override
  bool operator ==(Object other) =>
      other is UserStoryDraft &&
      other.id == id &&
      other.selected == selected &&
      other.order == order &&
      other.title == title &&
      other.asA == asA &&
      other.iWant == iWant &&
      other.soThat == soThat &&
      other.contextNotes == contextNotes &&
      other.outOfScope == outOfScope &&
      other.type == type &&
      other.businessImpact == businessImpact &&
      other.technicalImpact == technicalImpact &&
      other.complexity == complexity &&
      other.risk == risk &&
      other.estimatedEffortDays == estimatedEffortDays &&
      other.ownerRole == ownerRole &&
      listEquals(other.tags, tags) &&
      listEquals(other.requirementIds, requirementIds) &&
      listEquals(other.businessRuleIds, businessRuleIds) &&
      listEquals(other.journeyIds, journeyIds) &&
      listEquals(other.screenIds, screenIds) &&
      listEquals(other.gherkinScenarioIds, gherkinScenarioIds) &&
      listEquals(other.fixtureIds, fixtureIds) &&
      listEquals(other.dependsOnDraftIds, dependsOnDraftIds) &&
      listEquals(other.subtasks, subtasks) &&
      listEquals(other.wizardTargets, wizardTargets) &&
      listEquals(other.itLayers, itLayers) &&
      other.acceptanceCriteriaOverride == acceptanceCriteriaOverride &&
      other.existingRequestId == existingRequestId;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    selected,
    order,
    title,
    asA,
    iWant,
    soThat,
    contextNotes,
    outOfScope,
    type,
    businessImpact,
    technicalImpact,
    complexity,
    risk,
    estimatedEffortDays,
    ownerRole,
    Object.hashAll(tags),
    Object.hashAll(requirementIds),
    Object.hashAll(businessRuleIds),
    Object.hashAll(journeyIds),
    Object.hashAll(screenIds),
    Object.hashAll(gherkinScenarioIds),
    Object.hashAll(fixtureIds),
    Object.hashAll(dependsOnDraftIds),
    Object.hashAll(subtasks),
    Object.hashAll(wizardTargets),
    Object.hashAll(itLayers),
    acceptanceCriteriaOverride,
    existingRequestId,
  ]);
}

/// Gravité d'un diagnostic INVEST ou de couverture.
enum UserStoryIssueSeverity {
  /// Blocage ou défaut majeur (ex. titre vide ou cycle de dépendances).
  error('Bloquant'),

  /// Point d'attention INVEST (ex. story trop large ou sans cas d'erreur).
  warning('Attention'),

  /// Conseil d'amélioration.
  info('Conseil');

  const UserStoryIssueSeverity(this.label);

  /// Libellé affiché.
  final String label;
}

/// Constat INVEST relevé sur un [UserStoryDraft].
@immutable
class UserStoryInvestIssue {
  /// Crée un constat INVEST.
  const UserStoryInvestIssue({
    required this.draftId,
    required this.criterion,
    required this.severity,
    required this.message,
  });

  /// Identifiant du brouillon concerné (ou vide si diagnostic global).
  final String draftId;

  /// Critère INVEST (`I`, `N`, `V`, `E`, `S`, `T` ou `DEP`).
  final String criterion;

  /// Niveau de gravité.
  final UserStoryIssueSeverity severity;

  /// Explication en français.
  final String message;

  @override
  bool operator ==(Object other) =>
      other is UserStoryInvestIssue &&
      other.draftId == draftId &&
      other.criterion == criterion &&
      other.severity == severity &&
      other.message == message;

  @override
  int get hashCode => Object.hash(draftId, criterion, severity, message);
}

/// Rapport complet de couverture Spec/UX/BDD et d'audit INVEST sur un lot de drafts.
@immutable
class FeatureCoverageReport {
  /// Construit un rapport de couverture et d'audit INVEST.
  FeatureCoverageReport({
    required this.totalRequirements,
    required List<String> coveredRequirementIds,
    required List<String> uncoveredRequirementIds,
    required this.totalRules,
    required List<String> coveredRuleIds,
    required List<String> uncoveredRuleIds,
    required this.totalScreens,
    required List<String> coveredScreenIds,
    required List<String> uncoveredScreenIds,
    required this.totalScenarios,
    required List<String> coveredScenarioIds,
    required List<String> uncoveredScenarioIds,
    required List<UserStoryInvestIssue> investIssues,
    required Map<String, int> investScoresByDraftId,
    required this.hasDependencyCycle,
  }) : coveredRequirementIds = List<String>.unmodifiable(coveredRequirementIds),
       uncoveredRequirementIds = List<String>.unmodifiable(
         uncoveredRequirementIds,
       ),
       coveredRuleIds = List<String>.unmodifiable(coveredRuleIds),
       uncoveredRuleIds = List<String>.unmodifiable(uncoveredRuleIds),
       coveredScreenIds = List<String>.unmodifiable(coveredScreenIds),
       uncoveredScreenIds = List<String>.unmodifiable(uncoveredScreenIds),
       coveredScenarioIds = List<String>.unmodifiable(coveredScenarioIds),
       uncoveredScenarioIds = List<String>.unmodifiable(uncoveredScenarioIds),
       investIssues = List<UserStoryInvestIssue>.unmodifiable(investIssues),
       investScoresByDraftId = Map<String, int>.unmodifiable(
         investScoresByDraftId,
       );

  final int totalRequirements;
  final List<String> coveredRequirementIds;
  final List<String> uncoveredRequirementIds;

  final int totalRules;
  final List<String> coveredRuleIds;
  final List<String> uncoveredRuleIds;

  final int totalScreens;
  final List<String> coveredScreenIds;
  final List<String> uncoveredScreenIds;

  final int totalScenarios;
  final List<String> coveredScenarioIds;
  final List<String> uncoveredScenarioIds;

  /// Liste consolidée des alertes INVEST et dépendances.
  final List<UserStoryInvestIssue> investIssues;

  /// Score INVEST sur 100 pour chaque `UserStoryDraft.id`.
  final Map<String, int> investScoresByDraftId;

  /// Vrai si un cycle existe dans `dependsOnDraftIds`.
  final bool hasDependencyCycle;

  /// Nombre total d'artefacts orphelins tous piliers confondus.
  int get totalUncoveredCount =>
      uncoveredRequirementIds.length +
      uncoveredRuleIds.length +
      uncoveredScreenIds.length +
      uncoveredScenarioIds.length;

  /// Pourcentage global de couverture (0..100).
  int get overallCoveragePercent {
    final total =
        totalRequirements + totalRules + totalScreens + totalScenarios;
    if (total == 0) return 100;
    final covered =
        coveredRequirementIds.length +
        coveredRuleIds.length +
        coveredScreenIds.length +
        coveredScenarioIds.length;
    return ((covered / total) * 100).round();
  }

  /// Vrai s'il existe au moins un blocage critique empêchant une création propre.
  bool get hasBlockingErrors =>
      hasDependencyCycle ||
      investIssues.any((i) => i.severity == UserStoryIssueSeverity.error);
}

/// Prévisualisation de resynchronisation d'une `RunRequest` existante depuis
/// sa Feature validée (Spec + UX + Gherkin BDD).
@immutable
class UserStoryResyncPreview {
  /// Construit une prévisualisation de resynchronisation.
  const UserStoryResyncPreview({
    required this.featureLabel,
    required this.proposedDescription,
    required this.proposedAcceptanceCriteria,
    required this.proposedTriageNotes,
    required this.proposedSubtasks,
    required this.descriptionChanged,
    required this.acceptanceCriteriaChanged,
    required this.triageNotesChanged,
    required this.newSubtasksCount,
  });

  /// Libellé de la Feature source (ex. `FEAT-01 · Paiement CB`).
  final String featureLabel;

  /// Description Markdown recalculée depuis les artefacts liés.
  final String proposedDescription;

  /// Critères d'acceptation Gherkin / EXF recalculés.
  final String proposedAcceptanceCriteria;

  /// Notes de traçabilité recalculées.
  final String proposedTriageNotes;

  /// Sous-tâches fusionnées (existantes conservées + nouvelles suggérées).
  final List<RunRequestSubtask> proposedSubtasks;

  /// Indicateurs de différence par rapport au ticket actuel.
  final bool descriptionChanged;
  final bool acceptanceCriteriaChanged;
  final bool triageNotesChanged;
  final int newSubtasksCount;

  /// Indique si au moins une section diffère de l'état courant du ticket.
  bool get hasAnyChange =>
      descriptionChanged ||
      acceptanceCriteriaChanged ||
      triageNotesChanged ||
      newSubtasksCount > 0;
}

/// Nature d'un artefact Spec / UX / Gherkin BDD cliquable dans une User Story.
enum SpecForgeArtifactLinkKind {
  /// Exigence fonctionnelle (`EXF-xxx`) → Wizard Spec · Cahier des charges.
  requirement('Wizard Spécification › Cahier des charges'),

  /// Règle de gestion (`RG-xxx`) → Wizard Spec · Règles de gestion.
  businessRule('Wizard Spécification › Règles de gestion'),

  /// Écran UX (`SCR-xxx`) → Wizard UX & Parcours · Écrans.
  screen('Wizard UX & Parcours › Écrans'),

  /// Parcours UX (`JRN-xxx`) → Wizard UX & Parcours · Parcours.
  journey('Wizard UX & Parcours › Parcours'),

  /// Scénario ou Feature Gherkin (`SCN-xxx` / `BDD-xxx`) → Wizard BDD / Gherkin.
  gherkin('Wizard BDD / Gherkin › Features Gherkin'),

  /// Jeu d'essai / fixture QA (`FIX-xxx`) → Wizard BDD / Gherkin › Fixtures.
  fixture('Wizard BDD / Gherkin › Jeux d’essais'),

  /// Feature Spec (`FEAT-xx` / `feat_...`) → Wizard Spec sur la Feature.
  feature('Wizard Spécification › Feature');

  const SpecForgeArtifactLinkKind(this.destinationLabel);

  /// Libellé lisible de la destination affichée en infobulle.
  final String destinationLabel;

  /// Résout une nature depuis son nom de segment URL (`specforge://<kind>/...`).
  static SpecForgeArtifactLinkKind? fromSegment(String segment) {
    final norm = segment.trim().toLowerCase();
    for (final value in values) {
      if (value.name.toLowerCase() == norm) return value;
    }
    return null;
  }
}

/// Cible de navigation résolue lorsqu'un utilisateur clique sur une référence
/// d'artefact (`EXF-004`, `RG-003`, `SCR-001`, `JRN-001`, `SCN-001`, `FIX-001`,
/// `FEAT-01`, `feat_...`) dans le Wizard User Stories ou dans un backlog.
@immutable
class SpecForgeArtifactNavigationTarget {
  /// Crée une cible de navigation vers un artefact Spec / UX / Gherkin.
  const SpecForgeArtifactNavigationTarget({
    required this.kind,
    required this.reference,
    this.projectId,
    this.featureId,
  });

  /// Schéma d'URI interne utilisé dans le rendu Markdown cliquable.
  static const String scheme = 'specforge';

  static final RegExp _exfRe = RegExp(r'^EXF-[A-Za-z0-9_-]+$', caseSensitive: false);
  static final RegExp _rgRe = RegExp(r'^RG-[A-Za-z0-9_-]+$', caseSensitive: false);
  static final RegExp _scrRe = RegExp(r'^SCR-[A-Za-z0-9_-]+$', caseSensitive: false);
  static final RegExp _jrnRe = RegExp(r'^JRN-[A-Za-z0-9_-]+$', caseSensitive: false);
  static final RegExp _scnRe = RegExp(r'^(SCN|BDD)-[A-Za-z0-9_-]+$', caseSensitive: false);
  static final RegExp _fixRe = RegExp(r'^FIX-[A-Za-z0-9_-]+$', caseSensitive: false);
  static final RegExp _featRe = RegExp(r'^(FEAT-[A-Za-z0-9_-]+|feat_[A-Za-z0-9_-]+)$', caseSensitive: false);

  /// Nature de l'artefact ciblé.
  final SpecForgeArtifactLinkKind kind;

  /// Code ou identifiant de l'artefact (ex. `EXF-004`, `RG-003`, `feat_...`).
  final String reference;

  /// Identifiant optionnel du projet Spec parent.
  final String? projectId;

  /// Identifiant optionnel de la Feature Spec parente.
  final String? featureId;

  /// Infère la nature d'un code/identifiant brut (ex. `EXF-004`, `RG-003`, `SCR-001`).
  static SpecForgeArtifactLinkKind? detectKindFromToken(String rawToken) {
    final token = rawToken.trim();
    if (token.isEmpty) return null;
    if (_exfRe.hasMatch(token)) return SpecForgeArtifactLinkKind.requirement;
    if (_rgRe.hasMatch(token)) return SpecForgeArtifactLinkKind.businessRule;
    if (_scrRe.hasMatch(token)) return SpecForgeArtifactLinkKind.screen;
    if (_jrnRe.hasMatch(token)) return SpecForgeArtifactLinkKind.journey;
    if (_scnRe.hasMatch(token)) return SpecForgeArtifactLinkKind.gherkin;
    if (_fixRe.hasMatch(token)) return SpecForgeArtifactLinkKind.fixture;
    if (_featRe.hasMatch(token)) return SpecForgeArtifactLinkKind.feature;
    // Accepte aussi « FEAT-01 · Nom de la feature »
    final firstWord = token.split(RegExp(r'\s+')).first;
    if (firstWord != token && _featRe.hasMatch(firstWord)) {
      return SpecForgeArtifactLinkKind.feature;
    }
    return null;
  }

  /// Construit un href `specforge://<kind>/<token>` si [rawToken] est un code
  /// d'artefact Spec / UX / Gherkin reconnu, sinon retourne `null`.
  static String? tryBuildHrefFromToken(String rawToken) {
    final token = rawToken.trim();
    final kind = detectKindFromToken(token);
    if (kind == null) return null;
    final ref = kind == SpecForgeArtifactLinkKind.feature
        ? token.split(RegExp(r'\s+')).first
        : token;
    return '$scheme://${kind.name}/${Uri.encodeComponent(ref)}';
  }

  /// Parse un lien `specforge://<kind>/<ref>?projectId=...&featureId=...`.
  static SpecForgeArtifactNavigationTarget? tryParseHref(
    String href, {
    String? fallbackProjectId,
    String? fallbackFeatureId,
  }) {
    final trimmed = href.trim();
    if (!trimmed.toLowerCase().startsWith('$scheme://')) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != scheme) return null;
    final kind = SpecForgeArtifactLinkKind.fromSegment(uri.host);
    if (kind == null) return null;
    final rawRef = uri.pathSegments.isNotEmpty
        ? Uri.decodeComponent(uri.pathSegments.first)
        : '';
    final qProj = uri.queryParameters['projectId']?.trim();
    final qFeat = uri.queryParameters['featureId']?.trim();
    final resolvedFeatureId = (qFeat != null && qFeat.isNotEmpty)
        ? qFeat
        : (kind == SpecForgeArtifactLinkKind.feature && rawRef.isNotEmpty
              ? rawRef
              : fallbackFeatureId);
    return SpecForgeArtifactNavigationTarget(
      kind: kind,
      reference: rawRef,
      projectId: (qProj != null && qProj.isNotEmpty)
          ? qProj
          : fallbackProjectId,
      featureId: resolvedFeatureId,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is SpecForgeArtifactNavigationTarget &&
      other.kind == kind &&
      other.reference == reference &&
      other.projectId == projectId &&
      other.featureId == featureId;

  @override
  int get hashCode => Object.hash(kind, reference, projectId, featureId);
}
