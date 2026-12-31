/// Service pur de suivi et de rapprochement de modération (IA, Reverse Spec)
/// pour les 4 wizards projet : **Spec** (9 étapes), **UX** (6 étapes),
/// **QA** (4 étapes) et **FinOps / Coût** (4 étapes)
/// ([ProjectWizardModerationTracker]).
library;

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/cost/cost_forge_spec.dart';
import '../models/cost/cost_forge_stage.dart';
import '../models/cost/cost_risk_item_spec.dart';
import '../models/cost/cost_run_item_spec.dart';
import '../models/cost/cost_wbs_item_spec.dart';
import '../models/enterprise_rate_card.dart';
import '../models/event_storming_spec.dart';
import '../models/example_mapping_spec.dart';
import '../models/impact_analysis_spec.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_fixture_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_lexicon.dart';
import '../models/spec_vision.dart';
import '../models/ux/ux_document_spec.dart';
import '../models/ux/ux_forge_spec.dart';
import '../models/ux/ux_forge_stage.dart';
import '../models/ux/ux_journey_spec.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import '../models/ux/ux_shell_spec.dart';

/// Calcule les différences entre deux versions de [SpecForgeProject] sur tous
/// les artefacts des wizards Spec, UX, QA et FinOps/Coût afin d'enregistrer
/// les ajouts, modifications et suppressions IA en attente de validation
/// (`pendingReview`). Les suppressions conservent un instantané restaurable
/// ([restoreDeleted]) ; les autres entrées pointant vers des éléments
/// supprimés sont purgées.
abstract final class ProjectWizardModerationTracker {
  // ---------------------------------------------------------------------------
  // Groupes de catégories par étape
  // ---------------------------------------------------------------------------

  /// Catégories suivies à l'étape Spec 1 (Cadrage & Personas).
  static const Set<ReverseSpecArtifactKind> visionKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.persona};

  /// Catégories suivies à l'étape Spec 2 (Lexique métier — niveau projet).
  static const Set<ReverseSpecArtifactKind> lexiconKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.lexiconTerm};

  /// Catégories suivies à l'étape Spec 3 (Cahier d'exigence).
  static const Set<ReverseSpecArtifactKind> specificationsKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.requirement,
        ReverseSpecArtifactKind.useCase,
        ReverseSpecArtifactKind.nfr,
      };

  /// Catégories suivies à l'étape Spec 4 (Event Storming).
  static const Set<ReverseSpecArtifactKind> eventStormingKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.eventStorm};

  /// Catégories suivies à l'étape Spec 5 (Analyse d'impact).
  static const Set<ReverseSpecArtifactKind> impactAnalysisKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.impactFinding,
        ReverseSpecArtifactKind.impactSimilarity,
      };

  /// Catégories suivies à l'étape Spec 6 (Objets métiers).
  static const Set<ReverseSpecArtifactKind> businessObjectsKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.businessObject};

  /// Catégories suivies à l'étape Spec 7 (Example Mapping).
  static const Set<ReverseSpecArtifactKind> exampleMappingKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.exampleMapping,
        ReverseSpecArtifactKind.exampleMapRule,
        ReverseSpecArtifactKind.exampleMapQuestion,
      };

  /// Catégories suivies à l'étape Spec 8 (Règles de gestion).
  static const Set<ReverseSpecArtifactKind> businessRulesKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.businessRule};

  /// Toutes les catégories du wizard Spec.
  static const Set<ReverseSpecArtifactKind> allSpecKinds =
      <ReverseSpecArtifactKind>{
        ...visionKinds,
        ...lexiconKinds,
        ...specificationsKinds,
        ...eventStormingKinds,
        ...impactAnalysisKinds,
        ...businessObjectsKinds,
        ...exampleMappingKinds,
        ...businessRulesKinds,
      };

  /// Catégories suivies à chaque étape UX.
  static const Set<ReverseSpecArtifactKind> uxJourneysKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.uxJourney};
  static const Set<ReverseSpecArtifactKind> uxNavigationKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.uxRoute};
  static const Set<ReverseSpecArtifactKind> uxShellKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.uxShell};
  static const Set<ReverseSpecArtifactKind> uxScreensKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.uxScreen};
  static const Set<ReverseSpecArtifactKind> uxDocumentsKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.uxDocument};

  /// Toutes les catégories du wizard UX.
  static const Set<ReverseSpecArtifactKind> allUxKinds =
      <ReverseSpecArtifactKind>{
        ...uxJourneysKinds,
        ...uxNavigationKinds,
        ...uxShellKinds,
        ...uxScreensKinds,
        ...uxDocumentsKinds,
      };

  /// Catégories suivies à chaque étape QA.
  static const Set<ReverseSpecArtifactKind> qaFixturesKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.qaFixture};
  static const Set<ReverseSpecArtifactKind> qaGherkinKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.gherkinFeature,
        ReverseSpecArtifactKind.gherkinScenario,
      };
  static const Set<ReverseSpecArtifactKind> qaTddKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.tddSuite};

  /// Toutes les catégories du wizard QA.
  static const Set<ReverseSpecArtifactKind> allQaKinds =
      <ReverseSpecArtifactKind>{
        ...qaFixturesKinds,
        ...qaGherkinKinds,
        ...qaTddKinds,
      };

  /// Catégories suivies à chaque étape FinOps / Coût.
  static const Set<ReverseSpecArtifactKind> costProfilesKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.costProfile};
  static const Set<ReverseSpecArtifactKind> costWbsKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.costWbsItem};
  static const Set<ReverseSpecArtifactKind> costRunKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.costRunItem};
  static const Set<ReverseSpecArtifactKind> costRiskKinds =
      <ReverseSpecArtifactKind>{ReverseSpecArtifactKind.costRiskItem};

  /// Toutes les catégories du wizard FinOps / Coût.
  static const Set<ReverseSpecArtifactKind> allCostKinds =
      <ReverseSpecArtifactKind>{
        ...costProfilesKinds,
        ...costWbsKinds,
        ...costRunKinds,
        ...costRiskKinds,
      };

  /// Retourne les catégories modérables pour une étape du wizard Spec.
  static Set<ReverseSpecArtifactKind> specKindsForStage(
    SpecForgeStage stage,
  ) => switch (stage) {
    SpecForgeStage.vision => visionKinds,
    SpecForgeStage.lexicon => lexiconKinds,
    SpecForgeStage.specifications => specificationsKinds,
    SpecForgeStage.eventStorming => eventStormingKinds,
    SpecForgeStage.impactAnalysis => impactAnalysisKinds,
    SpecForgeStage.businessObjects => businessObjectsKinds,
    SpecForgeStage.exampleMapping => exampleMappingKinds,
    SpecForgeStage.businessRules => businessRulesKinds,
    SpecForgeStage.reviewExport => const <ReverseSpecArtifactKind>{},
  };

  /// Retourne les catégories modérables pour une étape du wizard UX.
  static Set<ReverseSpecArtifactKind> uxKindsForStage(
    UxForgeStage stage,
  ) => switch (stage) {
    UxForgeStage.userJourneys => uxJourneysKinds,
    UxForgeStage.iaNavigation => uxNavigationKinds,
    UxForgeStage.appShell => uxShellKinds,
    UxForgeStage.screenBlueprints => uxScreensKinds,
    UxForgeStage.documentBlueprints => uxDocumentsKinds,
    UxForgeStage.uxReviewExport => const <ReverseSpecArtifactKind>{},
  };

  /// Retourne les catégories modérables pour une étape du wizard QA.
  static Set<ReverseSpecArtifactKind> qaKindsForStage(
    QaForgeStage stage,
  ) => switch (stage) {
    QaForgeStage.testFixtures => qaFixturesKinds,
    QaForgeStage.gherkinFeatures => qaGherkinKinds,
    QaForgeStage.tddSuites => qaTddKinds,
    QaForgeStage.qaReviewExport => const <ReverseSpecArtifactKind>{},
  };

  /// Retourne les catégories modérables pour une étape du wizard FinOps / Coût.
  static Set<ReverseSpecArtifactKind> costKindsForStage(
    CostForgeStage stage,
  ) => switch (stage) {
    CostForgeStage.rateCardAssumptions => costProfilesKinds,
    CostForgeStage.buildWbs => costWbsKinds,
    CostForgeStage.runOpex => costRunKinds,
    CostForgeStage.tcoReviewExport => costRiskKinds,
  };

  // ---------------------------------------------------------------------------
  // Compteurs purgés par étape (pour les steppers)
  // ---------------------------------------------------------------------------

  /// Nombre d'éléments en attente de modération pour l'étape Spec [stage].
  static int pendingCountForSpecStage(
    SpecForgeProject project,
    SpecForgeStage stage, {
    ReverseSpecModerationRegistry? prunedCombinedRegistry,
  }) {
    final kinds = specKindsForStage(stage);
    if (kinds.isEmpty) return 0;
    final reg = prunedCombinedRegistry ?? prunedCombined(project);
    return reg.pendingCountForKinds(kinds);
  }

  /// Nombre d'éléments en attente de modération pour l'étape UX [stage].
  static int pendingCountForUxStage(
    SpecForgeProject project,
    UxForgeStage stage, {
    ReverseSpecModerationRegistry? prunedCombinedRegistry,
  }) {
    final kinds = uxKindsForStage(stage);
    if (kinds.isEmpty) return 0;
    final reg = prunedCombinedRegistry ?? prunedCombined(project);
    return reg.pendingCountForKinds(kinds);
  }

  /// Nombre d'éléments en attente de modération pour l'étape QA [stage].
  static int pendingCountForQaStage(
    SpecForgeProject project,
    QaForgeStage stage, {
    ReverseSpecModerationRegistry? prunedCombinedRegistry,
  }) {
    final kinds = qaKindsForStage(stage);
    if (kinds.isEmpty) return 0;
    final reg = prunedCombinedRegistry ?? prunedCombined(project);
    return reg.pendingCountForKinds(kinds);
  }

  /// Nombre d'éléments en attente de modération pour l'étape FinOps [stage].
  static int pendingCountForCostStage(
    SpecForgeProject project,
    CostForgeStage stage, {
    ReverseSpecModerationRegistry? prunedCombinedRegistry,
  }) {
    final kinds = costKindsForStage(stage);
    if (kinds.isEmpty) return 0;
    final reg = prunedCombinedRegistry ?? prunedCombined(project);
    return reg.pendingCountForKinds(kinds);
  }

  // ---------------------------------------------------------------------------
  // Enregistrement des diffs par wizard
  // ---------------------------------------------------------------------------

  /// Compare [before] et [after] sur tous les artefacts du wizard Spec
  /// (lexique au niveau projet + vision, cahier d'exigence, Event Storming,
  /// analyse d'impact, objets métiers, Example Mapping et règles de gestion au
  /// niveau feature active) et enrichit les registres de modération.
  static SpecForgeProject recordSpecChanges({
    required SpecForgeProject before,
    required SpecForgeProject after,
    required ReverseSpecModerationOrigin origin,
    String sourceContext = '',
    ReverseSpecAssessment? assessment,
  }) {
    final effAssessment = _defaultAssessment(origin, assessment);
    final projectEntries = <ReverseSpecModerationEntry>[];
    final featureEntries = <ReverseSpecModerationEntry>[];

    // Lexique (niveau projet)
    _collectListDiff<LexiconTerm>(
      prevList: before.lexicon.terms,
      nextList: after.lexicon.terms,
      idOf: (t) => t.id,
      snapshotOf: (t) => t.toJson(),
      kind: ReverseSpecArtifactKind.lexiconTerm,
      origin: origin,
      assessment: effAssessment,
      sourceContext: sourceContext.isNotEmpty ? sourceContext : 'Lexique',
      out: projectEntries,
    );

    // Vision : Personas
    _collectListDiff<SpecPersona>(
      prevList: before.vision.personas,
      nextList: after.vision.personas,
      idOf: (p) => p.id,
      snapshotOf: (p) => p.toJson(),
      kind: ReverseSpecArtifactKind.persona,
      origin: origin,
      assessment: effAssessment,
      sourceContext: sourceContext.isNotEmpty ? sourceContext : 'Cadrage',
      out: featureEntries,
    );

    // Cahier d'exigence : EXF, capacités fonctionnelles, ENF
    _collectListDiff<FunctionalRequirement>(
      prevList: before.cahierDesCharges.functionalRequirements,
      nextList: after.cahierDesCharges.functionalRequirements,
      idOf: (r) => r.id,
      snapshotOf: (r) => r.toJson(),
      kind: ReverseSpecArtifactKind.requirement,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Cahier d’exigence',
      out: featureEntries,
    );
    _collectListDiff<UseCaseSpec>(
      prevList: before.cahierDesCharges.useCases,
      nextList: after.cahierDesCharges.useCases,
      idOf: (u) => u.id,
      snapshotOf: (u) => u.toJson(),
      kind: ReverseSpecArtifactKind.useCase,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Cahier d’exigence',
      out: featureEntries,
    );
    _collectListDiff<NonFunctionalRequirement>(
      prevList: before.cahierDesCharges.nonFunctionalRequirements,
      nextList: after.cahierDesCharges.nonFunctionalRequirements,
      idOf: (n) => n.id,
      snapshotOf: (n) => n.toJson(),
      kind: ReverseSpecArtifactKind.nfr,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Cahier d’exigence',
      out: featureEntries,
    );

    // Event Storming
    _collectListDiff<EventStormDocument>(
      prevList: before.eventStorming.documents,
      nextList: after.eventStorming.documents,
      idOf: (d) => d.id,
      snapshotOf: (d) => d.toJson(),
      kind: ReverseSpecArtifactKind.eventStorm,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Event Storming',
      out: featureEntries,
    );

    // Analyse d'impact
    _collectListDiff<ImpactFindingSpec>(
      prevList: before.impactAnalysis.findings,
      nextList: after.impactAnalysis.findings,
      idOf: (f) => f.id,
      snapshotOf: (f) => f.toJson(),
      kind: ReverseSpecArtifactKind.impactFinding,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Analyse d’impact',
      out: featureEntries,
    );
    _collectListDiff<ArchitectureSimilaritySpec>(
      prevList: before.impactAnalysis.similarities,
      nextList: after.impactAnalysis.similarities,
      idOf: (s) => s.id,
      snapshotOf: (s) => s.toJson(),
      kind: ReverseSpecArtifactKind.impactSimilarity,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Analyse d’impact',
      out: featureEntries,
    );

    // Objets métiers
    _collectListDiff<BusinessObjectSpec>(
      prevList: before.businessObjects,
      nextList: after.businessObjects,
      idOf: (o) => o.id,
      snapshotOf: (o) => o.toJson(),
      kind: ReverseSpecArtifactKind.businessObject,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Objets métiers',
      out: featureEntries,
    );

    // Example Mapping (stories + règles bleues + questions rouges)
    _collectListDiff<ExampleMapStory>(
      prevList: before.exampleMappings,
      nextList: after.exampleMappings,
      idOf: (s) => s.id,
      snapshotOf: (s) => s.toJson(),
      kind: ReverseSpecArtifactKind.exampleMapping,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Example Mapping',
      out: featureEntries,
    );
    final prevEmRules = <ExampleMapRule>[
      for (final s in before.exampleMappings) ...s.rules,
    ];
    final nextEmRules = <ExampleMapRule>[
      for (final s in after.exampleMappings) ...s.rules,
    ];
    final survivingStoryIds = <String>{
      for (final s in after.exampleMappings) s.id,
    };
    final prevRuleParents = <String, ({String parentId, int index})>{
      for (final s in before.exampleMappings)
        for (var i = 0; i < s.rules.length; i++)
          s.rules[i].id: (parentId: s.id, index: i),
    };
    final prevQuestionParents = <String, ({String parentId, int index})>{
      for (final s in before.exampleMappings)
        for (var i = 0; i < s.questions.length; i++)
          s.questions[i].id: (parentId: s.id, index: i),
    };
    _collectListDiff<ExampleMapRule>(
      prevList: prevEmRules,
      nextList: nextEmRules,
      idOf: (r) => r.id,
      snapshotOf: (r) => r.toJson(),
      parentIdOf: (r) => prevRuleParents[r.id]?.parentId ?? '',
      indexOf: (r) => prevRuleParents[r.id]?.index ?? 0,
      survivingParentIds: survivingStoryIds,
      kind: ReverseSpecArtifactKind.exampleMapRule,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Example Mapping',
      out: featureEntries,
    );
    final prevEmQuestions = <ExampleMapQuestion>[
      for (final s in before.exampleMappings) ...s.questions,
    ];
    final nextEmQuestions = <ExampleMapQuestion>[
      for (final s in after.exampleMappings) ...s.questions,
    ];
    _collectListDiff<ExampleMapQuestion>(
      prevList: prevEmQuestions,
      nextList: nextEmQuestions,
      idOf: (q) => q.id,
      snapshotOf: (q) => q.toJson(),
      parentIdOf: (q) => prevQuestionParents[q.id]?.parentId ?? '',
      indexOf: (q) => prevQuestionParents[q.id]?.index ?? 0,
      survivingParentIds: survivingStoryIds,
      kind: ReverseSpecArtifactKind.exampleMapQuestion,
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Example Mapping',
      out: featureEntries,
    );

    // Règles de gestion
    _collectListDiff<BusinessRuleSpec>(
      prevList: before.businessRules,
      nextList: after.businessRules,
      idOf: (r) => r.id,
      snapshotOf: (r) => r.toJson(),
      kind: ReverseSpecArtifactKind.businessRule,
      sameSemantics: (a, b) =>
          a.copyWith(detailChatMessages: const []) ==
          b.copyWith(detailChatMessages: const []),
      origin: origin,
      assessment: effAssessment,
      sourceContext:
          sourceContext.isNotEmpty ? sourceContext : 'Règles de gestion',
      out: featureEntries,
    );

    return _applyRecordedEntries(
      after: after,
      projectEntries: projectEntries,
      featureEntries: featureEntries,
    );
  }

  /// Compare [before] et [after] sur tous les artefacts du wizard UX
  /// (parcours, routes, shells, écrans, documents).
  static SpecForgeProject recordUxChanges({
    required SpecForgeProject before,
    required SpecForgeProject after,
    required ReverseSpecModerationOrigin origin,
    String sourceContext = '',
    ReverseSpecAssessment? assessment,
  }) {
    final effAssessment = _defaultAssessment(origin, assessment);
    final featureEntries = <ReverseSpecModerationEntry>[];
    _collectUxSpecDiff(
      before: before.uxSpec,
      after: after.uxSpec,
      origin: origin,
      assessment: effAssessment,
      sourceContext: sourceContext.isNotEmpty ? sourceContext : 'Wizard UX',
      out: featureEntries,
    );
    return _applyRecordedEntries(
      after: after,
      projectEntries: const <ReverseSpecModerationEntry>[],
      featureEntries: featureEntries,
    );
  }

  /// Compare [before] et [after] sur tous les artefacts du wizard QA
  /// (fixtures, features Gherkin, scénarios Gherkin, suites TDD).
  static SpecForgeProject recordQaChanges({
    required SpecForgeProject before,
    required SpecForgeProject after,
    required ReverseSpecModerationOrigin origin,
    String sourceContext = '',
    ReverseSpecAssessment? assessment,
  }) {
    final effAssessment = _defaultAssessment(origin, assessment);
    final featureEntries = <ReverseSpecModerationEntry>[];

    _collectListDiff<QaFixtureSpec>(
      prevList: before.qaSpec.fixtures,
      nextList: after.qaSpec.fixtures,
      idOf: (f) => f.id,
      snapshotOf: (f) => f.toJson(),
      kind: ReverseSpecArtifactKind.qaFixture,
      origin: origin,
      assessment: effAssessment,
      sourceContext: sourceContext.isNotEmpty ? sourceContext : 'QA Fixtures',
      out: featureEntries,
    );
    _collectListDiff<GherkinFeatureSpec>(
      prevList: before.qaSpec.features,
      nextList: after.qaSpec.features,
      idOf: (f) => f.id,
      snapshotOf: (f) => f.toJson(),
      kind: ReverseSpecArtifactKind.gherkinFeature,
      origin: origin,
      assessment: effAssessment,
      sourceContext: sourceContext.isNotEmpty ? sourceContext : 'QA Gherkin',
      out: featureEntries,
    );
    final prevScenarios = <GherkinScenarioSpec>[
      for (final f in before.qaSpec.features) ...f.scenarios,
    ];
    final nextScenarios = <GherkinScenarioSpec>[
      for (final f in after.qaSpec.features) ...f.scenarios,
    ];
    final prevScenarioParents = <String, ({String parentId, int index})>{
      for (final f in before.qaSpec.features)
        for (var i = 0; i < f.scenarios.length; i++)
          f.scenarios[i].id: (parentId: f.id, index: i),
    };
    _collectListDiff<GherkinScenarioSpec>(
      prevList: prevScenarios,
      nextList: nextScenarios,
      idOf: (s) => s.id,
      snapshotOf: (s) => s.toJson(),
      parentIdOf: (s) => prevScenarioParents[s.id]?.parentId ?? '',
      indexOf: (s) => prevScenarioParents[s.id]?.index ?? 0,
      survivingParentIds: <String>{
        for (final f in after.qaSpec.features) f.id,
      },
      kind: ReverseSpecArtifactKind.gherkinScenario,
      origin: origin,
      assessment: effAssessment,
      sourceContext: sourceContext.isNotEmpty ? sourceContext : 'QA Gherkin',
      out: featureEntries,
    );
    _collectListDiff<TddTestSuiteSpec>(
      prevList: before.qaSpec.tddSuites,
      nextList: after.qaSpec.tddSuites,
      idOf: (s) => s.id,
      snapshotOf: (s) => s.toJson(),
      kind: ReverseSpecArtifactKind.tddSuite,
      origin: origin,
      assessment: effAssessment,
      sourceContext: sourceContext.isNotEmpty ? sourceContext : 'QA TDD',
      out: featureEntries,
    );

    return _applyRecordedEntries(
      after: after,
      projectEntries: const <ReverseSpecModerationEntry>[],
      featureEntries: featureEntries,
    );
  }

  /// Compare [before] et [after] sur tous les artefacts du wizard FinOps / Coût
  /// (profils TJM, lots WBS, postes Run, risques TCO), en ciblant soit la
  /// portée projet (`projectWide: true` → `projectCostSpec` /
  /// `project.reverseSpecModeration`), soit la feature active.
  static SpecForgeProject recordCostChanges({
    required SpecForgeProject before,
    required SpecForgeProject after,
    required ReverseSpecModerationOrigin origin,
    bool projectWide = false,
    String sourceContext = '',
    ReverseSpecAssessment? assessment,
  }) {
    final effAssessment = _defaultAssessment(origin, assessment);
    final beforeCost = projectWide ? before.projectCostSpec : before.costSpec;
    final afterCost = projectWide ? after.projectCostSpec : after.costSpec;
    final entries = <ReverseSpecModerationEntry>[];

    _collectCostSpecDiff(
      before: beforeCost,
      after: afterCost,
      origin: origin,
      assessment: effAssessment,
      sourceContext: sourceContext.isNotEmpty ? sourceContext : 'FinOps / Coût',
      out: entries,
    );

    return _applyRecordedEntries(
      after: after,
      projectEntries: projectWide
          ? entries
          : const <ReverseSpecModerationEntry>[],
      featureEntries: projectWide
          ? const <ReverseSpecModerationEntry>[]
          : entries,
    );
  }

  // ---------------------------------------------------------------------------
  // Purge des entrées orphelines
  // ---------------------------------------------------------------------------

  /// Retourne le registre combiné (niveau projet + feature active) purgé des
  /// entrées pointant vers des artefacts supprimés dans [project].
  static ReverseSpecModerationRegistry prunedCombined(
    SpecForgeProject project,
  ) => pruneRegistry(
    project: project,
    registry: project.reverseSpecModeration.merge(
      project.activeFeature.reverseSpecModeration,
    ),
  );

  /// Purge un [registry] donné contre tous les identifiants actuellement
  /// existants dans [project] (niveau projet et feature active).
  static ReverseSpecModerationRegistry pruneRegistry({
    required SpecForgeProject project,
    required ReverseSpecModerationRegistry registry,
  }) {
    if (registry.isEmpty) return registry;
    final validByKind = _existingIdsByKind(project);
    final kept = <String, ReverseSpecModerationEntry>{};
    var changed = false;
    for (final entry in registry.entries.entries) {
      final valid = validByKind[entry.value.artifactKind];
      final exists = valid == null || valid.contains(entry.value.artifactId);
      // Une suppression reste suivie tant que l'élément est absent ; elle
      // disparaît s'il réapparaît (restauration, undo ou recréation).
      final keep = entry.value.isDeletion ? valid == null || !exists : exists;
      if (keep) {
        kept[entry.key] = entry.value;
      } else {
        changed = true;
      }
    }
    return changed ? ReverseSpecModerationRegistry(entries: kept) : registry;
  }

  // ---------------------------------------------------------------------------
  // Restauration des suppressions
  // ---------------------------------------------------------------------------

  /// Réinsère dans [project] l'artefact supprimé décrit par [entry] (à sa
  /// position d'origine) à partir de son instantané JSON. [projectLevel]
  /// cible la portée projet pour les artefacts FinOps (`projectCostSpec`).
  ///
  /// Retourne [project] inchangé si l'artefact existe déjà ; lève une
  /// [StateError] si l'entrée n'est pas restaurable ou si le parent d'un
  /// artefact imbriqué a disparu.
  static SpecForgeProject restoreDeleted(
    SpecForgeProject project,
    ReverseSpecModerationEntry entry, {
    bool projectLevel = false,
  }) {
    final snapshot = entry.deletedSnapshot;
    if (!entry.isDeletion || snapshot == null) {
      throw StateError(
        'L’entrée ${entry.compositeKey} ne décrit pas une suppression restaurable.',
      );
    }
    final existing = _existingIdsByKind(project)[entry.artifactKind];
    if (existing != null && existing.contains(entry.artifactId)) return project;

    List<T> insert<T>(List<T> list, T item) {
      final index = (entry.deletedIndex ?? list.length).clamp(0, list.length);
      return [...list.take(index), item, ...list.skip(index)];
    }

    CostForgeSpec cost(
      CostForgeSpec Function(CostForgeSpec spec) update,
    ) => update(projectLevel ? project.projectCostSpec : project.costSpec);

    SpecForgeProject withCost(CostForgeSpec spec) => projectLevel
        ? project.copyWith(projectCostSpec: spec)
        : project.copyWith(costSpec: spec);

    final ux = project.uxSpec;
    final qa = project.qaSpec;
    final cdc = project.cahierDesCharges;
    return switch (entry.artifactKind) {
      ReverseSpecArtifactKind.lexiconTerm => project.copyWith(
        lexicon: project.lexicon.copyWith(
          terms: insert(project.lexicon.terms, LexiconTerm.fromJson(snapshot)),
        ),
      ),
      ReverseSpecArtifactKind.persona => project.copyWith(
        vision: project.vision.copyWith(
          personas: insert(
            project.vision.personas,
            SpecPersona.fromJson(snapshot),
          ),
        ),
      ),
      ReverseSpecArtifactKind.requirement => project.copyWith(
        cahierDesCharges: cdc.copyWith(
          functionalRequirements: insert(
            cdc.functionalRequirements,
            FunctionalRequirement.fromJson(snapshot),
          ),
        ),
      ),
      ReverseSpecArtifactKind.useCase => project.copyWith(
        cahierDesCharges: cdc.copyWith(
          useCases: insert(cdc.useCases, UseCaseSpec.fromJson(snapshot)),
        ),
      ),
      ReverseSpecArtifactKind.nfr => project.copyWith(
        cahierDesCharges: cdc.copyWith(
          nonFunctionalRequirements: insert(
            cdc.nonFunctionalRequirements,
            NonFunctionalRequirement.fromJson(snapshot),
          ),
        ),
      ),
      ReverseSpecArtifactKind.eventStorm => project.copyWith(
        eventStorming: project.eventStorming.copyWith(
          documents: insert(
            project.eventStorming.documents,
            EventStormDocument.fromJson(snapshot, idHint: entry.artifactId),
          ),
        ),
      ),
      ReverseSpecArtifactKind.impactFinding => project.copyWith(
        impactAnalysis: project.impactAnalysis.copyWith(
          findings: insert(
            project.impactAnalysis.findings,
            ImpactFindingSpec.fromJson(snapshot),
          ),
        ),
      ),
      ReverseSpecArtifactKind.impactSimilarity => project.copyWith(
        impactAnalysis: project.impactAnalysis.copyWith(
          similarities: insert(
            project.impactAnalysis.similarities,
            ArchitectureSimilaritySpec.fromJson(snapshot),
          ),
        ),
      ),
      ReverseSpecArtifactKind.businessObject => project.copyWith(
        businessObjects: insert(
          project.businessObjects,
          BusinessObjectSpec.fromJson(snapshot),
        ),
      ),
      ReverseSpecArtifactKind.exampleMapping => project.copyWith(
        exampleMappings: insert(
          project.exampleMappings,
          ExampleMapStory.fromJson(snapshot),
        ),
      ),
      ReverseSpecArtifactKind.exampleMapRule => project.copyWith(
        exampleMappings: _updateParent(
          project.exampleMappings,
          entry,
          idOf: (s) => s.id,
          update: (s) => s.copyWith(
            rules: insert(s.rules, ExampleMapRule.fromJson(snapshot)),
          ),
        ),
      ),
      ReverseSpecArtifactKind.exampleMapQuestion => project.copyWith(
        exampleMappings: _updateParent(
          project.exampleMappings,
          entry,
          idOf: (s) => s.id,
          update: (s) => s.copyWith(
            questions: insert(
              s.questions,
              ExampleMapQuestion.fromJson(snapshot),
            ),
          ),
        ),
      ),
      ReverseSpecArtifactKind.businessRule => project.copyWith(
        businessRules: insert(
          project.businessRules,
          BusinessRuleSpec.fromJson(snapshot),
        ),
      ),
      ReverseSpecArtifactKind.uxJourney => project.copyWith(
        uxSpec: ux.copyWith(
          journeys: insert(ux.journeys, UxJourneySpec.fromJson(snapshot)),
        ),
      ),
      ReverseSpecArtifactKind.uxRoute => project.copyWith(
        uxSpec: ux.copyWith(
          navigation: ux.navigation.copyWith(
            routes: insert(
              ux.navigation.routes,
              UxRouteNode.fromJson(snapshot),
            ),
          ),
        ),
      ),
      ReverseSpecArtifactKind.uxShell => project.copyWith(
        uxSpec: ux.copyWith(
          navigation: ux.navigation.copyWith(
            shells: insert(
              ux.navigation.shells,
              UxShellSpec.fromJson(snapshot),
            ),
          ),
        ),
      ),
      ReverseSpecArtifactKind.uxScreen => project.copyWith(
        uxSpec: ux.copyWith(
          screens: insert(ux.screens, UxScreenSpec.fromJson(snapshot)),
        ),
      ),
      ReverseSpecArtifactKind.uxDocument => project.copyWith(
        uxSpec: ux.copyWith(
          documents: insert(ux.documents, UxDocumentSpec.fromJson(snapshot)),
        ),
      ),
      ReverseSpecArtifactKind.qaFixture => project.copyWith(
        qaSpec: qa.copyWith(
          fixtures: insert(qa.fixtures, QaFixtureSpec.fromJson(snapshot)),
        ),
      ),
      ReverseSpecArtifactKind.gherkinFeature => project.copyWith(
        qaSpec: qa.copyWith(
          features: insert(qa.features, GherkinFeatureSpec.fromJson(snapshot)),
        ),
      ),
      ReverseSpecArtifactKind.gherkinScenario => project.copyWith(
        qaSpec: qa.copyWith(
          features: _updateParent(
            qa.features,
            entry,
            idOf: (f) => f.id,
            update: (f) => f.copyWith(
              scenarios: insert(
                f.scenarios,
                GherkinScenarioSpec.fromJson(snapshot),
              ),
            ),
          ),
        ),
      ),
      ReverseSpecArtifactKind.tddSuite => project.copyWith(
        qaSpec: qa.copyWith(
          tddSuites: insert(qa.tddSuites, TddTestSuiteSpec.fromJson(snapshot)),
        ),
      ),
      ReverseSpecArtifactKind.costProfile => withCost(
        cost(
          (c) => c.copyWith(
            profiles: insert(c.profiles, CostProfileRate.fromJson(snapshot)),
          ),
        ),
      ),
      ReverseSpecArtifactKind.costWbsItem => withCost(
        cost(
          (c) => c.copyWith(
            wbsItems: insert(c.wbsItems, CostWbsItemSpec.fromJson(snapshot)),
          ),
        ),
      ),
      ReverseSpecArtifactKind.costRunItem => withCost(
        cost(
          (c) => c.copyWith(
            runItems: insert(c.runItems, CostRunItemSpec.fromJson(snapshot)),
          ),
        ),
      ),
      ReverseSpecArtifactKind.costRiskItem => withCost(
        cost(
          (c) => c.copyWith(
            riskItems: insert(
              c.riskItems,
              CostRiskItemSpec.fromJson(snapshot),
            ),
          ),
        ),
      ),
      _ => throw StateError(
        'Restauration non prise en charge pour ${entry.artifactKind.label}.',
      ),
    };
  }

  static List<P> _updateParent<P>(
    List<P> parents,
    ReverseSpecModerationEntry entry, {
    required String Function(P parent) idOf,
    required P Function(P parent) update,
  }) {
    final index = parents.indexWhere((p) => idOf(p) == entry.deletedParentId);
    if (index < 0) {
      throw StateError(
        'Parent « ${entry.deletedParentId} » introuvable : restaurez-le d’abord.',
      );
    }
    return [
      for (var i = 0; i < parents.length; i++)
        i == index ? update(parents[i]) : parents[i],
    ];
  }

  // ---------------------------------------------------------------------------
  // Helpers internes
  // ---------------------------------------------------------------------------

  static ReverseSpecAssessment _defaultAssessment(
    ReverseSpecModerationOrigin origin,
    ReverseSpecAssessment? assessment,
  ) =>
      assessment ??
      (origin == ReverseSpecModerationOrigin.ai
          ? ReverseSpecAssessment.inferred
          : ReverseSpecAssessment.observed);

  static void _collectUxSpecDiff({
    required UxForgeSpec before,
    required UxForgeSpec after,
    required ReverseSpecModerationOrigin origin,
    required ReverseSpecAssessment assessment,
    required String sourceContext,
    required List<ReverseSpecModerationEntry> out,
  }) {
    _collectListDiff<UxJourneySpec>(
      prevList: before.journeys,
      nextList: after.journeys,
      idOf: (j) => j.id,
      snapshotOf: (j) => j.toJson(),
      kind: ReverseSpecArtifactKind.uxJourney,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
    _collectListDiff<UxRouteNode>(
      prevList: before.navigation.routes,
      nextList: after.navigation.routes,
      idOf: (r) => r.id,
      snapshotOf: (r) => r.toJson(),
      kind: ReverseSpecArtifactKind.uxRoute,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
    _collectListDiff<UxShellSpec>(
      prevList: before.navigation.shells,
      nextList: after.navigation.shells,
      idOf: (s) => s.id,
      snapshotOf: (s) => s.toJson(),
      kind: ReverseSpecArtifactKind.uxShell,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
    _collectListDiff<UxScreenSpec>(
      prevList: before.screens,
      nextList: after.screens,
      idOf: (s) => s.id,
      snapshotOf: (s) => s.toJson(),
      kind: ReverseSpecArtifactKind.uxScreen,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
    _collectListDiff<UxDocumentSpec>(
      prevList: before.documents,
      nextList: after.documents,
      idOf: (d) => d.id,
      snapshotOf: (d) => d.toJson(),
      kind: ReverseSpecArtifactKind.uxDocument,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
  }

  static void _collectCostSpecDiff({
    required CostForgeSpec before,
    required CostForgeSpec after,
    required ReverseSpecModerationOrigin origin,
    required ReverseSpecAssessment assessment,
    required String sourceContext,
    required List<ReverseSpecModerationEntry> out,
  }) {
    _collectListDiff<CostProfileRate>(
      prevList: before.profiles,
      nextList: after.profiles,
      idOf: (p) => p.id,
      snapshotOf: (p) => p.toJson(),
      kind: ReverseSpecArtifactKind.costProfile,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
    _collectListDiff<CostWbsItemSpec>(
      prevList: before.wbsItems,
      nextList: after.wbsItems,
      idOf: (w) => w.id,
      snapshotOf: (w) => w.toJson(),
      kind: ReverseSpecArtifactKind.costWbsItem,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
    _collectListDiff<CostRunItemSpec>(
      prevList: before.runItems,
      nextList: after.runItems,
      idOf: (r) => r.id,
      snapshotOf: (r) => r.toJson(),
      kind: ReverseSpecArtifactKind.costRunItem,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
    _collectListDiff<CostRiskItemSpec>(
      prevList: before.riskItems,
      nextList: after.riskItems,
      idOf: (r) => r.id,
      snapshotOf: (r) => r.toJson(),
      kind: ReverseSpecArtifactKind.costRiskItem,
      origin: origin,
      assessment: assessment,
      sourceContext: sourceContext,
      out: out,
    );
  }

  static void _collectListDiff<T>({
    required List<T> prevList,
    required List<T> nextList,
    required String Function(T item) idOf,
    required Map<String, Object?> Function(T item) snapshotOf,
    required ReverseSpecArtifactKind kind,
    required ReverseSpecModerationOrigin origin,
    required ReverseSpecAssessment assessment,
    required String sourceContext,
    required List<ReverseSpecModerationEntry> out,
    bool Function(T a, T b)? sameSemantics,
    String Function(T item)? parentIdOf,
    int Function(T item)? indexOf,
    Set<String>? survivingParentIds,
  }) {
    final prevById = <String, T>{for (final item in prevList) idOf(item): item};
    final nextIds = <String>{};
    for (final nextItem in nextList) {
      final id = idOf(nextItem).trim();
      if (id.isEmpty) continue;
      nextIds.add(id);
      final prevItem = prevById[id];
      if (prevItem == null) {
        out.add(
          ReverseSpecModerationEntry(
            artifactKind: kind,
            artifactId: id,
            status: ReverseSpecModerationStatus.pendingReview,
            origin: origin,
            changeKind: ReverseSpecChangeKind.added,
            assessment: assessment,
            sourceContext: sourceContext,
          ),
        );
      } else {
        final unchanged = sameSemantics != null
            ? sameSemantics(prevItem, nextItem)
            : prevItem == nextItem;
        if (!unchanged) {
          out.add(
            ReverseSpecModerationEntry(
              artifactKind: kind,
              artifactId: id,
              status: ReverseSpecModerationStatus.pendingReview,
              origin: origin,
              changeKind: ReverseSpecChangeKind.modified,
              assessment: assessment,
              sourceContext: sourceContext,
            ),
          );
        }
      }
    }
    for (var i = 0; i < prevList.length; i++) {
      final prevItem = prevList[i];
      final id = idOf(prevItem).trim();
      if (id.isEmpty || nextIds.contains(id)) continue;
      final parentId = parentIdOf?.call(prevItem) ?? '';
      // Un enfant dont le parent a aussi disparu est restauré avec son parent.
      if (survivingParentIds != null && !survivingParentIds.contains(parentId)) {
        continue;
      }
      final snapshot = snapshotOf(prevItem);
      out.add(
        ReverseSpecModerationEntry(
          artifactKind: kind,
          artifactId: id,
          status: ReverseSpecModerationStatus.pendingReview,
          origin: origin,
          changeKind: ReverseSpecChangeKind.deleted,
          assessment: assessment,
          sourceContext: sourceContext,
          deletedSnapshot: snapshot,
          deletedLabel: deletedLabelFromSnapshot(snapshot, fallback: id),
          deletedParentId: parentId,
          deletedIndex: indexOf?.call(prevItem) ?? i,
        ),
      );
    }
  }

  /// Construit un libellé lisible (`code · titre`) à partir de l'instantané
  /// JSON d'un artefact supprimé.
  static String deletedLabelFromSnapshot(
    Map<String, Object?> snapshot, {
    String fallback = '',
  }) {
    String read(String key) {
      final value = snapshot[key];
      return value is String ? value.trim() : '';
    }

    final code = read('code');
    var title = '';
    for (final key in const [
      'title',
      'name',
      'term',
      'businessName',
      'technicalName',
      'label',
      'question',
      'path',
    ]) {
      title = read(key);
      if (title.isNotEmpty) break;
    }
    if (code.isNotEmpty && title.isNotEmpty) return '$code · $title';
    if (code.isNotEmpty) return code;
    if (title.isNotEmpty) return title;
    return fallback;
  }

  static SpecForgeProject _applyRecordedEntries({
    required SpecForgeProject after,
    required List<ReverseSpecModerationEntry> projectEntries,
    required List<ReverseSpecModerationEntry> featureEntries,
  }) {
    final prunedProj = pruneRegistry(
      project: after,
      registry: after.reverseSpecModeration,
    );
    final prunedFeat = pruneRegistry(
      project: after,
      registry: after.activeFeature.reverseSpecModeration,
    );
    final nextProj = projectEntries.isEmpty
        ? prunedProj
        : prunedProj.mergeOverwriting(
            ReverseSpecModerationRegistry.fromEntries(projectEntries),
          );
    final nextFeat = featureEntries.isEmpty
        ? prunedFeat
        : prunedFeat.mergeOverwriting(
            ReverseSpecModerationRegistry.fromEntries(featureEntries),
          );
    if (nextProj == after.reverseSpecModeration &&
        nextFeat == after.activeFeature.reverseSpecModeration) {
      return after;
    }
    return after.copyWith(
      reverseSpecModeration: nextProj,
      activeFeatureReverseSpecModeration: nextFeat,
    );
  }

  static Map<ReverseSpecArtifactKind, Set<String>> _existingIdsByKind(
    SpecForgeProject project,
  ) {
    final allCostProfiles = <String>{
      for (final p in project.costSpec.profiles) p.id,
      for (final p in project.projectCostSpec.profiles) p.id,
    };
    final allCostWbs = <String>{
      for (final w in project.costSpec.wbsItems) w.id,
      for (final w in project.projectCostSpec.wbsItems) w.id,
    };
    final allCostRun = <String>{
      for (final r in project.costSpec.runItems) r.id,
      for (final r in project.projectCostSpec.runItems) r.id,
    };
    final allCostRisks = <String>{
      for (final r in project.costSpec.riskItems) r.id,
      for (final r in project.projectCostSpec.riskItems) r.id,
    };
    return <ReverseSpecArtifactKind, Set<String>>{
      ReverseSpecArtifactKind.lexiconTerm: {
        for (final t in project.lexicon.terms) t.id,
      },
      ReverseSpecArtifactKind.persona: {
        for (final p in project.vision.personas) p.id,
      },
      ReverseSpecArtifactKind.requirement: {
        for (final r in project.cahierDesCharges.functionalRequirements) r.id,
      },
      ReverseSpecArtifactKind.useCase: {
        for (final u in project.cahierDesCharges.useCases) u.id,
      },
      ReverseSpecArtifactKind.nfr: {
        for (final n in project.cahierDesCharges.nonFunctionalRequirements)
          n.id,
      },
      ReverseSpecArtifactKind.eventStorm: {
        for (final d in project.eventStorming.documents) d.id,
      },
      ReverseSpecArtifactKind.impactFinding: {
        for (final f in project.impactAnalysis.findings) f.id,
      },
      ReverseSpecArtifactKind.impactSimilarity: {
        for (final s in project.impactAnalysis.similarities) s.id,
      },
      ReverseSpecArtifactKind.businessObject: {
        for (final o in project.businessObjects) o.id,
      },
      ReverseSpecArtifactKind.exampleMapping: {
        for (final s in project.exampleMappings) s.id,
      },
      ReverseSpecArtifactKind.exampleMapRule: {
        for (final s in project.exampleMappings)
          for (final r in s.rules) r.id,
      },
      ReverseSpecArtifactKind.exampleMapQuestion: {
        for (final s in project.exampleMappings)
          for (final q in s.questions) q.id,
      },
      ReverseSpecArtifactKind.businessRule: {
        for (final r in project.businessRules) r.id,
      },
      ReverseSpecArtifactKind.uxJourney: {
        for (final j in project.uxSpec.journeys) j.id,
      },
      ReverseSpecArtifactKind.uxRoute: {
        for (final r in project.uxSpec.navigation.routes) r.id,
      },
      ReverseSpecArtifactKind.uxShell: {
        for (final s in project.uxSpec.navigation.shells) s.id,
      },
      ReverseSpecArtifactKind.uxScreen: {
        for (final s in project.uxSpec.screens) s.id,
      },
      ReverseSpecArtifactKind.uxDocument: {
        for (final d in project.uxSpec.documents) d.id,
      },
      ReverseSpecArtifactKind.qaFixture: {
        for (final f in project.qaSpec.fixtures) f.id,
      },
      ReverseSpecArtifactKind.gherkinFeature: {
        for (final f in project.qaSpec.features) f.id,
      },
      ReverseSpecArtifactKind.gherkinScenario: {
        for (final f in project.qaSpec.features)
          for (final s in f.scenarios) s.id,
      },
      ReverseSpecArtifactKind.tddSuite: {
        for (final t in project.qaSpec.tddSuites) t.id,
      },
      ReverseSpecArtifactKind.costProfile: allCostProfiles,
      ReverseSpecArtifactKind.costWbsItem: allCostWbs,
      ReverseSpecArtifactKind.costRunItem: allCostRun,
      ReverseSpecArtifactKind.costRiskItem: allCostRisks,
    };
  }
}
