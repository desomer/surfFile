/// Moteur déterministe de transformation d'une Feature validée (Spec + UX +
/// Gherkin BDD) en User Stories traçables (`UserStoryDraft` → `RunRequest`),
/// d'analyse de couverture 100 % / qualité INVEST et de resynchronisation
/// ([UserStorySlicingEngine]).
library;

import 'package:shortid/shortid.dart';

import '../models/business_rule_spec.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_fixture_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/run/run_recurring_task.dart';
import '../models/run/run_request.dart';
import '../models/run/user_story_wizard_models.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/ux/ux_forge_stage.dart';
import '../models/ux/ux_journey_spec.dart';
import '../models/ux/ux_screen_spec.dart';

/// Services déterministes du Wizard de création de User Stories depuis une Feature.
abstract final class UserStorySlicingEngine {
  /// Évalue la maturité (Readiness Gate) de [feature] dans [project] sur les 3
  /// piliers : Spec métier, UX & Parcours, Gherkin BDD & QA.
  static FeatureReadinessReport evaluateReadiness(
    SpecForgeProject project,
    SpecFeatureSpec feature,
  ) {
    final specStages = feature.enabledFeatureScopedStages;
    final specValidatedCount = feature.validatedFeatureStagesCountFor(
      projectInitialIdea: project.initialIdea,
    );
    final hasSpecContent =
        feature.cahierDesCharges.hasContent ||
        feature.businessRules.isNotEmpty ||
        feature.businessObjects.isNotEmpty ||
        feature.vision.personas.isNotEmpty;

    final specStatus =
        (specStages.isNotEmpty && specValidatedCount == specStages.length) ||
            feature.status == SpecPortfolioStatus.validated && hasSpecContent
        ? FeaturePillarStatus.validated
        : (hasSpecContent
              ? FeaturePillarStatus.partial
              : FeaturePillarStatus.missing);

    const uxStages = UxForgeStage.values;
    final uxValidatedCount = uxStages
        .where((s) => feature.uxSpec.isStageValidated(s))
        .length;
    final hasUxContent =
        feature.uxSpec.journeys.isNotEmpty ||
        feature.uxSpec.screens.isNotEmpty ||
        feature.uxSpec.documents.isNotEmpty;
    final uxStatus =
        (uxValidatedCount == uxStages.length ||
                feature.uxSpec.isStageValidated(UxForgeStage.uxReviewExport)) &&
            hasUxContent
        ? FeaturePillarStatus.validated
        : (hasUxContent
              ? FeaturePillarStatus.partial
              : FeaturePillarStatus.missing);

    const qaStages = QaForgeStage.values;
    final qaValidatedCount = qaStages
        .where((s) => feature.qaSpec.isStageValidated(s))
        .length;
    final hasQaContent =
        feature.qaSpec.features.isNotEmpty ||
        feature.qaSpec.fixtures.isNotEmpty ||
        feature.qaSpec.tddSuites.isNotEmpty;
    final qaStatus =
        (qaValidatedCount == qaStages.length ||
                feature.qaSpec.isStageValidated(QaForgeStage.qaReviewExport)) &&
            hasQaContent
        ? FeaturePillarStatus.validated
        : (hasQaContent
              ? FeaturePillarStatus.partial
              : FeaturePillarStatus.missing);

    final warnings = <String>[];
    if (specStatus != FeaturePillarStatus.validated) {
      warnings.add(
        specStatus == FeaturePillarStatus.missing
            ? 'Pilier Spec métier absent : aucune exigence EXF, règle RG ni persona défini.'
            : 'Pilier Spec métier partiel ($specValidatedCount/${specStages.length} étapes validées).',
      );
    }
    if (uxStatus != FeaturePillarStatus.validated) {
      warnings.add(
        uxStatus == FeaturePillarStatus.missing
            ? 'Pilier UX absent : aucun parcours JRN ni écran SCR défini (les stories seront purement métier/API).'
            : 'Pilier UX partiel ($uxValidatedCount/${uxStages.length} étapes validées).',
      );
    }
    if (qaStatus != FeaturePillarStatus.validated) {
      warnings.add(
        qaStatus == FeaturePillarStatus.missing
            ? 'Pilier Gherkin BDD absent : aucun scénario Given/When/Then à injecter automatiquement.'
            : 'Pilier Gherkin BDD partiel ($qaValidatedCount/${qaStages.length} étapes validées).',
      );
    }

    return FeatureReadinessReport(
      specStatus: specStatus,
      uxStatus: uxStatus,
      qaStatus: qaStatus,
      requirementsCount: feature.cahierDesCharges.functionalRequirements.length,
      useCasesCount: feature.cahierDesCharges.useCases.length,
      businessRulesCount: feature.businessRules.length,
      businessObjectsCount: feature.businessObjects.length,
      journeysCount: feature.uxSpec.journeys.length,
      screensCount: feature.uxSpec.screens.length,
      documentsCount: feature.uxSpec.documents.length,
      gherkinFeaturesCount: feature.qaSpec.features.length,
      gherkinScenariosCount: feature.qaSpec.totalScenarioCount,
      fixturesCount: feature.qaSpec.fixtures.length,
      tddSuitesCount: feature.qaSpec.tddSuites.length,
      specValidatedStages: specValidatedCount,
      specTotalStages: specStages.length,
      uxValidatedStages: uxValidatedCount,
      uxTotalStages: uxStages.length,
      qaValidatedStages: qaValidatedCount,
      qaTotalStages: qaStages.length,
      warnings: warnings,
    );
  }

  /// Génère instantanément un lot déterministe de [UserStoryDraft] à partir de
  /// [feature] selon [config], en exploitant tous les liens croisés entre
  /// Spec, UX et Gherkin BDD.
  static List<UserStoryDraft> generateDeterministicDrafts({
    required SpecForgeProject project,
    required SpecFeatureSpec feature,
    required UserStorySlicingConfig config,
    List<RunRequest> existingBacklogRequests = const <RunRequest>[],
  }) {
    final index = _FeatureArtifactIndex(feature);
    final filteredReqs = feature.cahierDesCharges.functionalRequirements
        .where((r) => config.includedPriorities.contains(r.priority))
        .toList();
    final allowedReqIds = <String>{for (final r in filteredReqs) r.id};

    final drafts = <UserStoryDraft>[];

    switch (config.strategy) {
      case UserStorySlicingStrategy.byGherkinFeature:
        _sliceByGherkinFeatures(
          feature: feature,
          index: index,
          config: config,
          allowedReqIds: allowedReqIds,
          drafts: drafts,
        );
      case UserStorySlicingStrategy.byRequirementOrUseCase:
        _sliceByRequirements(
          feature: feature,
          index: index,
          config: config,
          filteredReqs: filteredReqs,
          drafts: drafts,
        );
      case UserStorySlicingStrategy.byUxScreen:
        _sliceByUxScreens(
          feature: feature,
          index: index,
          config: config,
          allowedReqIds: allowedReqIds,
          drafts: drafts,
        );
      case UserStorySlicingStrategy.verticalSpidr:
        _sliceVerticalSpidr(
          feature: feature,
          index: index,
          config: config,
          filteredReqs: filteredReqs,
          allowedReqIds: allowedReqIds,
          drafts: drafts,
        );
    }

    // Repli si la Feature ne contient ni BDD, ni EXF, ni SCR (ex. vision seule)
    if (drafts.isEmpty) {
      final defaultPersona = feature.vision.personas.isNotEmpty
          ? feature.vision.personas.first.name
          : 'Utilisateur métier';
      drafts.add(
        _finalizeDraft(
          id: 'us_1',
          order: 1,
          title: 'Implémenter ${feature.name}',
          asA: defaultPersona,
          iWant: 'disposer de la fonctionnalité « ${feature.name} »',
          soThat: feature.vision.valueProposition.trim().isNotEmpty
              ? feature.vision.valueProposition.trim()
              : (feature.description.trim().isNotEmpty
                    ? feature.description.trim()
                    : 'atteindre l’objectif métier de ${feature.displayLabel}'),
          contextNotes: feature.description,
          feature: feature,
          index: index,
          config: config,
          requirementIds: [for (final r in filteredReqs) r.id],
          businessRuleIds: [for (final r in feature.businessRules) r.id],
          journeyIds: [for (final j in feature.uxSpec.journeys) j.id],
          screenIds: [for (final s in feature.uxSpec.screens) s.id],
          scenarioIds: [for (final s in index.allScenarios) s.id],
          fixtureIds: [for (final f in feature.qaSpec.fixtures) f.id],
        ),
      );
    }

    // Option : Enabler technique / socle en premier si demandé
    if (config.includeTechnicalEnabler) {
      final hasModelsOrScreens =
          feature.businessObjects.isNotEmpty ||
          feature.uxSpec.navigation.hasContent ||
          feature.cahierDesCharges.nonFunctionalRequirements.isNotEmpty;
      if (hasModelsOrScreens) {
        final enablerId = 'us_enabler';
        final existingFirstIds = <String>[
          for (final d in drafts) d.id,
        ];
        final enablerSubtasks = <RunRequestSubtask>[
          if (feature.businessObjects.isNotEmpty)
            RunRequestSubtask(
              id: 'sub_${shortid.generate()}',
              title:
                  'Modéliser les objets métier & schémas (${feature.businessObjects.map((o) => o.name).take(4).join(', ')})',
              owner: 'Backend',
              wizardTarget: SpecForgeTaskTarget.designModelsContracts,
            ),
          if (feature.uxSpec.navigation.hasContent)
            RunRequestSubtask(
              id: 'sub_${shortid.generate()}',
              title: 'Configurer les routes, guards et shell applicatif UX',
              owner: 'Frontend',
              wizardTarget: SpecForgeTaskTarget.designFrontNavigation,
            ),
          if (feature.qaSpec.fixtures.isNotEmpty)
            RunRequestSubtask(
              id: 'sub_${shortid.generate()}',
              title:
                  'Initialiser les jeux de données / fixtures (${feature.qaSpec.fixtures.length})',
              owner: 'QA',
              wizardTarget: SpecForgeTaskTarget.specQaWizard,
            ),
        ];
        final enabler = UserStoryDraft(
          id: enablerId,
          order: 1,
          title: 'Socle technique & contrats · ${feature.name}',
          asA: 'Équipe d’ingénierie',
          iWant:
              'mettre en place le socle de données, contrats API, routes et fixtures de ${feature.displayLabel}',
          soThat:
              'les User Stories fonctionnelles puissent être livrées en parallèle sans blocage d’infrastructure',
          contextNotes: _buildEnablerContext(feature),
          type: RunRequestType.technicalEnhancement,
          businessImpact: RunImpactLevel.medium,
          technicalImpact: RunImpactLevel.high,
          complexity: RunRequestLevel.medium,
          risk: RunRequestLevel.medium,
          estimatedEffortDays: 2.0,
          ownerRole: 'Tech Lead / Architecte',
          tags: <String>[
            _slugTag(feature.code.isNotEmpty ? feature.code : feature.name),
            'enabler',
            'socle',
          ],
          fixtureIds: [for (final f in feature.qaSpec.fixtures) f.id],
          subtasks: enablerSubtasks,
          wizardTargets: const <SpecForgeTaskTarget>[
            SpecForgeTaskTarget.designModelsContracts,
            SpecForgeTaskTarget.designInboundEntryPoints,
          ],
          itLayers: const <ItScopeLayer>[
            ItScopeLayer.backend,
            ItScopeLayer.database,
            ItScopeLayer.frontend,
          ],
        );

        final shifted = <UserStoryDraft>[enabler];
        for (var i = 0; i < drafts.length; i++) {
          final d = drafts[i];
          final deps = <String>{...d.dependsOnDraftIds};
          if (i == 0 && existingFirstIds.isNotEmpty) {
            deps.add(enablerId);
          }
          shifted.add(
            d.copyWith(
              order: i + 2,
              dependsOnDraftIds: deps.toList(),
            ),
          );
        }
        drafts
          ..clear()
          ..addAll(shifted);
      }
    }

    final ordered = <UserStoryDraft>[
      for (var i = 0; i < drafts.length; i++) drafts[i].copyWith(order: i + 1),
    ];

    // Rapprochement bijectif (1-pour-1) avec les tickets déjà présents dans le
    // backlog pour cette Feature.
    return reconcileExistingRequests(
      drafts: ordered,
      featureId: feature.id,
      existingBacklogRequests: existingBacklogRequests,
    );
  }

  /// Rapproche de manière bijective (1-pour-1) chaque brouillon de [drafts]
  /// avec au plus un ticket existant de [existingBacklogRequests] appartenant à
  /// [featureId].
  ///
  /// - Les tickets dont l'ID figure dans [pinnedRequestIds] (ex. créés ou
  ///   ouverts via l'atelier Three Amigos durant la session) restent attachés en
  ///   priorité à leur brouillon d'origine.
  /// - Les brouillons listés dans [unlinkedDraftIds] (détachés manuellement par
  ///   l'utilisateur pour forcer la création d'un nouveau ticket) conservent
  ///   `existingRequestId == null`.
  /// - Pour les autres brouillons, les paires `(brouillon, ticket)` sont
  ///   classées par score décroissant (titre exact, puis similarité de Jaccard
  ///   sur scénarios Gherkin, exigences et écrans) et assignées 1-pour-1 afin
  ///   d'empêcher toute collision N → 1.
  static List<UserStoryDraft> reconcileExistingRequests({
    required List<UserStoryDraft> drafts,
    required String featureId,
    required List<RunRequest> existingBacklogRequests,
    Set<String> pinnedRequestIds = const <String>{},
    Set<String> unlinkedDraftIds = const <String>{},
  }) {
    if (drafts.isEmpty) return drafts;

    final existingForFeature = <RunRequest>[
      for (final r in existingBacklogRequests)
        if (r.links.featureId == featureId || pinnedRequestIds.contains(r.id))
          r,
    ];
    if (existingForFeature.isEmpty) {
      return <UserStoryDraft>[
        for (final d in drafts)
          d.existingRequestId != null
              ? d.copyWith(clearExistingRequestId: true)
              : d,
      ];
    }

    final existingById = <String, RunRequest>{
      for (final r in existingForFeature) r.id: r,
    };
    final assignedByDraftIndex = <int, String>{};
    final usedRequestIds = <String>{};

    // 1. Préserve en priorité les liaisons épinglées (ex. Three Amigos).
    for (var i = 0; i < drafts.length; i++) {
      final d = drafts[i];
      if (unlinkedDraftIds.contains(d.id)) continue;
      final existingId = d.existingRequestId;
      if (existingId != null &&
          pinnedRequestIds.contains(existingId) &&
          existingById.containsKey(existingId) &&
          usedRequestIds.add(existingId)) {
        assignedByDraftIndex[i] = existingId;
      }
    }

    // 2. Calcule toutes les correspondances candidates restantes et assigne
    //    gloutonnement par meilleur score (1 ticket max par brouillon et
    //    1 brouillon max par ticket).
    final candidates = <({int draftIndex, String requestId, String code, double score})>[];
    for (var i = 0; i < drafts.length; i++) {
      if (assignedByDraftIndex.containsKey(i)) continue;
      final d = drafts[i];
      if (unlinkedDraftIds.contains(d.id)) continue;
      for (final req in existingForFeature) {
        if (usedRequestIds.contains(req.id)) continue;
        final score = _scoreExistingRequestMatch(d, req);
        if (score > 0) {
          candidates.add((
            draftIndex: i,
            requestId: req.id,
            code: req.code,
            score: score,
          ));
        }
      }
    }

    candidates.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      if (byScore != 0) return byScore;
      final byDraft = a.draftIndex.compareTo(b.draftIndex);
      if (byDraft != 0) return byDraft;
      return a.code.compareTo(b.code);
    });

    for (final c in candidates) {
      if (assignedByDraftIndex.containsKey(c.draftIndex)) continue;
      if (usedRequestIds.add(c.requestId)) {
        assignedByDraftIndex[c.draftIndex] = c.requestId;
      }
    }

    return <UserStoryDraft>[
      for (var i = 0; i < drafts.length; i++)
        if (assignedByDraftIndex[i] != null)
          drafts[i].copyWith(existingRequestId: assignedByDraftIndex[i])
        else if (drafts[i].existingRequestId != null)
          drafts[i].copyWith(clearExistingRequestId: true)
        else
          drafts[i],
    ];
  }

  static void _sliceByGherkinFeatures({
    required SpecFeatureSpec feature,
    required _FeatureArtifactIndex index,
    required UserStorySlicingConfig config,
    required Set<String> allowedReqIds,
    required List<UserStoryDraft> drafts,
  }) {
    final coveredReqIds = <String>{};
    final coveredScreenIds = <String>{};
    var seq = 1;

    for (final bdd in feature.qaSpec.features) {
      final parsed = parseNarrative(
        bdd.narrative,
        fallbackPersona: index.personaName(bdd.personaId),
        fallbackTitle: bdd.title,
      );

      final reqIds = <String>{};
      final ruleIds = <String>{};
      final journeyIds = <String>{};
      final screenIds = <String>{};
      final scenarioIds = <String>{};
      final fixtureIds = <String>{};

      for (final scn in bdd.scenarios) {
        scenarioIds.add(scn.id);
        for (final ref in scn.requirementIds) {
          final id = index.resolveRequirementId(ref);
          if (id != null &&
              (allowedReqIds.isEmpty || allowedReqIds.contains(id))) {
            reqIds.add(id);
          }
        }
        for (final ref in scn.businessRuleIds) {
          final id = index.resolveRuleId(ref);
          if (id != null) ruleIds.add(id);
        }
        for (final ref in scn.journeyIds) {
          final id = index.resolveJourneyId(ref);
          if (id != null) journeyIds.add(id);
        }
        for (final ref in scn.screenIds) {
          final id = index.resolveScreenId(ref);
          if (id != null) screenIds.add(id);
        }
        for (final ref in scn.fixtureIds) {
          final id = index.resolveFixtureId(ref);
          if (id != null) fixtureIds.add(id);
        }
      }

      // Complète avec les écrans qui référencent ces exigences
      for (final scr in feature.uxSpec.screens) {
        final linksReq = scr.requirementIds.any(
          (ref) => reqIds.contains(index.resolveRequirementId(ref)),
        );
        if (linksReq) {
          screenIds.add(scr.id);
          for (final act in scr.actions) {
            for (final rRef in act.businessRuleIds) {
              final rId = index.resolveRuleId(rRef);
              if (rId != null) ruleIds.add(rId);
            }
          }
        }
      }

      coveredReqIds.addAll(reqIds);
      coveredScreenIds.addAll(screenIds);

      drafts.add(
        _finalizeDraft(
          id: 'us_${seq++}',
          order: drafts.length + 1,
          title: bdd.title,
          asA: parsed.asA,
          iWant: parsed.iWant,
          soThat: parsed.soThat,
          feature: feature,
          index: index,
          config: config,
          requirementIds: reqIds.toList(),
          businessRuleIds: ruleIds.toList(),
          journeyIds: journeyIds.toList(),
          screenIds: screenIds.toList(),
          scenarioIds: scenarioIds.toList(),
          fixtureIds: fixtureIds.toList(),
        ),
      );
    }

    // Si des exigences filtrées ne sont couvertes par aucune Feature Gherkin, créer des stories dédiées
    for (final req in feature.cahierDesCharges.functionalRequirements) {
      if (!allowedReqIds.contains(req.id) || coveredReqIds.contains(req.id)) {
        continue;
      }
      final rel = index.collectForRequirement(req);
      coveredScreenIds.addAll(rel.screenIds);
      drafts.add(
        _finalizeDraft(
          id: 'us_${seq++}',
          order: drafts.length + 1,
          title: req.title,
          asA: index.firstActorName(req.actorIds),
          iWant: req.title,
          soThat: req.description.isNotEmpty
              ? req.description
              : 'répondre à l’exigence ${req.code}',
          feature: feature,
          index: index,
          config: config,
          requirementIds: <String>[req.id],
          businessRuleIds: rel.ruleIds,
          journeyIds: rel.journeyIds,
          screenIds: rel.screenIds,
          scenarioIds: rel.scenarioIds,
          fixtureIds: rel.fixtureIds,
        ),
      );
    }
  }

  static void _sliceByRequirements({
    required SpecFeatureSpec feature,
    required _FeatureArtifactIndex index,
    required UserStorySlicingConfig config,
    required List<FunctionalRequirement> filteredReqs,
    required List<UserStoryDraft> drafts,
  }) {
    var seq = 1;
    final coveredScenarioIds = <String>{};

    for (final req in filteredReqs) {
      final rel = index.collectForRequirement(req);
      coveredScenarioIds.addAll(rel.scenarioIds);
      drafts.add(
        _finalizeDraft(
          id: 'us_${seq++}',
          order: drafts.length + 1,
          title: req.title,
          asA: index.firstActorName(req.actorIds),
          iWant: req.title,
          soThat: req.description.isNotEmpty
              ? req.description
              : 'satisfaire l’exigence ${req.code}',
          feature: feature,
          index: index,
          config: config,
          requirementIds: <String>[req.id],
          businessRuleIds: rel.ruleIds,
          journeyIds: rel.journeyIds,
          screenIds: rel.screenIds,
          scenarioIds: rel.scenarioIds,
          fixtureIds: rel.fixtureIds,
        ),
      );
    }

    // Complète avec les Use Cases si aucune EXF n'a été définie
    if (drafts.isEmpty) {
      for (final uc in feature.cahierDesCharges.useCases) {
        final rel = index.collectForUseCase(uc);
        coveredScenarioIds.addAll(rel.scenarioIds);
        drafts.add(
          _finalizeDraft(
            id: 'us_${seq++}',
            order: drafts.length + 1,
            title: uc.title,
            asA: index.personaName(uc.actorId),
            iWant: uc.title,
            soThat: uc.postconditions.isNotEmpty
                ? uc.postconditions.join(' ; ')
                : 'réaliser le cas d’usage « ${uc.title} »',
            feature: feature,
            index: index,
            config: config,
            requirementIds: rel.requirementIds,
            businessRuleIds: rel.ruleIds,
            journeyIds: rel.journeyIds,
            screenIds: rel.screenIds,
            scenarioIds: rel.scenarioIds,
            fixtureIds: rel.fixtureIds,
          ),
        );
      }
    }

    // Scénarios Gherkin non rattachés à une EXF
    final orphanScenarios = index.allScenarios
        .where((s) => !coveredScenarioIds.contains(s.id))
        .toList();
    if (orphanScenarios.isNotEmpty) {
      final ruleIds = <String>{};
      final screenIds = <String>{};
      final fixtureIds = <String>{};
      for (final s in orphanScenarios) {
        for (final ref in s.businessRuleIds) {
          final id = index.resolveRuleId(ref);
          if (id != null) ruleIds.add(id);
        }
        for (final ref in s.screenIds) {
          final id = index.resolveScreenId(ref);
          if (id != null) screenIds.add(id);
        }
        for (final ref in s.fixtureIds) {
          final id = index.resolveFixtureId(ref);
          if (id != null) fixtureIds.add(id);
        }
      }
      drafts.add(
        _finalizeDraft(
          id: 'us_${seq++}',
          order: drafts.length + 1,
          title: 'Scénarios BDD complémentaires · ${feature.name}',
          asA: index.defaultPersonaName,
          iWant: 'couvrir les scénarios d’acceptation complémentaires',
          soThat: 'garantir une couverture BDD complète sur ${feature.displayLabel}',
          feature: feature,
          index: index,
          config: config,
          requirementIds: const <String>[],
          businessRuleIds: ruleIds.toList(),
          journeyIds: const <String>[],
          screenIds: screenIds.toList(),
          scenarioIds: [for (final s in orphanScenarios) s.id],
          fixtureIds: fixtureIds.toList(),
        ),
      );
    }
  }

  static void _sliceByUxScreens({
    required SpecFeatureSpec feature,
    required _FeatureArtifactIndex index,
    required UserStorySlicingConfig config,
    required Set<String> allowedReqIds,
    required List<UserStoryDraft> drafts,
  }) {
    var seq = 1;
    final coveredReqIds = <String>{};
    final coveredScenarioIds = <String>{};

    for (final screen in feature.uxSpec.screens) {
      final rel = index.collectForScreen(screen, allowedReqIds: allowedReqIds);
      coveredReqIds.addAll(rel.requirementIds);
      coveredScenarioIds.addAll(rel.scenarioIds);

      drafts.add(
        _finalizeDraft(
          id: 'us_${seq++}',
          order: drafts.length + 1,
          title: 'Écran ${screen.name}',
          asA: index.firstActorName(screen.personaIds),
          iWant: 'utiliser l’écran « ${screen.name} » (${screen.pattern.label})',
          soThat: screen.purpose.isNotEmpty
              ? screen.purpose
              : 'accomplir les actions de la vue ${screen.code}',
          feature: feature,
          index: index,
          config: config,
          requirementIds: rel.requirementIds,
          businessRuleIds: rel.ruleIds,
          journeyIds: rel.journeyIds,
          screenIds: <String>[screen.id],
          scenarioIds: rel.scenarioIds,
          fixtureIds: rel.fixtureIds,
        ),
      );
    }

    // Complément pour exigences non couvertes par un écran (API / règles back)
    final remainingReqs = feature.cahierDesCharges.functionalRequirements
        .where(
          (r) => allowedReqIds.contains(r.id) && !coveredReqIds.contains(r.id),
        )
        .toList();
    for (final req in remainingReqs) {
      final rel = index.collectForRequirement(req);
      coveredScenarioIds.addAll(rel.scenarioIds);
      drafts.add(
        _finalizeDraft(
          id: 'us_${seq++}',
          order: drafts.length + 1,
          title: req.title,
          asA: index.firstActorName(req.actorIds),
          iWant: req.title,
          soThat: req.description.isNotEmpty
              ? req.description
              : 'couvrir le traitement métier ${req.code}',
          feature: feature,
          index: index,
          config: config,
          requirementIds: <String>[req.id],
          businessRuleIds: rel.ruleIds,
          journeyIds: rel.journeyIds,
          screenIds: rel.screenIds,
          scenarioIds: rel.scenarioIds,
          fixtureIds: rel.fixtureIds,
        ),
      );
    }
  }

  static void _sliceVerticalSpidr({
    required SpecFeatureSpec feature,
    required _FeatureArtifactIndex index,
    required UserStorySlicingConfig config,
    required List<FunctionalRequirement> filteredReqs,
    required Set<String> allowedReqIds,
    required List<UserStoryDraft> drafts,
  }) {
    // En mode SPIDR vertical :
    // 1. Si des GherkinFeatures existent, elles forment la colonne vertébrale
    //    et on découpe en sous-tranches si une BDD dépasse la granularité cible.
    // 2. Sinon on s'appuie sur les exigences filtrées (EXF), sinon sur les écrans UX.
    if (feature.qaSpec.features.isNotEmpty) {
      final rawBddDrafts = <UserStoryDraft>[];
      _sliceByGherkinFeatures(
        feature: feature,
        index: index,
        config: config,
        allowedReqIds: allowedReqIds,
        drafts: rawBddDrafts,
      );
      var seq = 1;
      final maxScn = config.granularity.maxScenariosPerStory;
      for (final d in rawBddDrafts) {
        if (d.gherkinScenarioIds.length > maxScn && maxScn >= 2) {
          // Découpage automatique par tranches de scénarios (nominal puis limites/erreurs)
          final chunks = _chunkList(d.gherkinScenarioIds, maxScn);
          String? prevChunkId;
          for (var c = 0; c < chunks.length; c++) {
            final chunkScenarioIds = chunks[c];
            final chunkRules = <String>{};
            final chunkScreens = <String>{};
            final chunkReqs = <String>{};
            final chunkFixtures = <String>{};
            for (final sid in chunkScenarioIds) {
              final scn = index.scenarioById[sid];
              if (scn == null) continue;
              for (final ref in scn.businessRuleIds) {
                final id = index.resolveRuleId(ref);
                if (id != null) chunkRules.add(id);
              }
              for (final ref in scn.screenIds) {
                final id = index.resolveScreenId(ref);
                if (id != null) chunkScreens.add(id);
              }
              for (final ref in scn.requirementIds) {
                final id = index.resolveRequirementId(ref);
                if (id != null) chunkReqs.add(id);
              }
              for (final ref in scn.fixtureIds) {
                final id = index.resolveFixtureId(ref);
                if (id != null) chunkFixtures.add(id);
              }
            }
            final suffix = c == 0 ? 'Parcours nominal' : 'Cas avancés (${c + 1})';
            final chunkId = 'us_${seq++}';
            drafts.add(
              _finalizeDraft(
                id: chunkId,
                order: drafts.length + 1,
                title: '${d.title} — $suffix',
                asA: d.asA,
                iWant: d.iWant,
                soThat: d.soThat,
                feature: feature,
                index: index,
                config: config,
                requirementIds: chunkReqs.isNotEmpty
                    ? chunkReqs.toList()
                    : (c == 0 ? d.requirementIds : const <String>[]),
                businessRuleIds: chunkRules.isNotEmpty
                    ? chunkRules.toList()
                    : (c == 0 ? d.businessRuleIds : const <String>[]),
                journeyIds: c == 0 ? d.journeyIds : const <String>[],
                screenIds: chunkScreens.isNotEmpty
                    ? chunkScreens.toList()
                    : d.screenIds,
                scenarioIds: chunkScenarioIds,
                fixtureIds: chunkFixtures.toList(),
                dependsOnDraftIds: prevChunkId != null
                    ? <String>[prevChunkId]
                    : const <String>[],
              ),
            );
            prevChunkId = chunkId;
          }
        } else {
          drafts.add(d.copyWith(id: 'us_${seq++}', order: drafts.length + 1));
        }
      }
      return;
    }

    if (filteredReqs.isNotEmpty || feature.cahierDesCharges.useCases.isNotEmpty) {
      _sliceByRequirements(
        feature: feature,
        index: index,
        config: config,
        filteredReqs: filteredReqs,
        drafts: drafts,
      );
      return;
    }

    if (feature.uxSpec.screens.isNotEmpty) {
      _sliceByUxScreens(
        feature: feature,
        index: index,
        config: config,
        allowedReqIds: allowedReqIds,
        drafts: drafts,
      );
    }
  }

  static UserStoryDraft _finalizeDraft({
    required String id,
    required int order,
    required String title,
    required String asA,
    required String iWant,
    required String soThat,
    String contextNotes = '',
    required SpecFeatureSpec feature,
    required _FeatureArtifactIndex index,
    required UserStorySlicingConfig config,
    required List<String> requirementIds,
    required List<String> businessRuleIds,
    required List<String> journeyIds,
    required List<String> screenIds,
    required List<String> scenarioIds,
    required List<String> fixtureIds,
    List<String> dependsOnDraftIds = const <String>[],
  }) {
    final reqIds = _dedupe(requirementIds);
    final ruleIds = _dedupe(businessRuleIds);
    final jrnIds = _dedupe(journeyIds);
    final scrIds = _dedupe(screenIds);
    final scnIds = _dedupe(scenarioIds);
    final fixIds = _dedupe(fixtureIds);

    final itLayers = <ItScopeLayer>{
      ItScopeLayer.backend,
      if (scrIds.isNotEmpty || jrnIds.isNotEmpty) ItScopeLayer.frontend,
      if (feature.businessObjects.isNotEmpty) ItScopeLayer.database,
      if (ruleIds.any(
        (id) => index.ruleById[id]?.category == BusinessRuleCategory.permission,
      ))
        ItScopeLayer.security,
    };

    final subtasks = <RunRequestSubtask>[
      if (ruleIds.isNotEmpty || reqIds.isNotEmpty)
        RunRequestSubtask(
          id: 'sub_${shortid.generate()}',
          title:
              'Implémenter la logique métier & règles (${ruleIds.isNotEmpty ? ruleIds.map(index.ruleCode).take(4).join(', ') : reqIds.map(index.reqCode).take(3).join(', ')})',
          owner: 'Backend',
          wizardTarget: SpecForgeTaskTarget.designUsecaseOrchestration,
        ),
      if (scrIds.isNotEmpty)
        RunRequestSubtask(
          id: 'sub_${shortid.generate()}',
          title:
              'Développer l’interface utilisateur (${scrIds.map(index.screenLabel).take(3).join(', ')})',
          owner: 'Frontend',
          wizardTarget: SpecForgeTaskTarget.designFrontPresentation,
        ),
      if (scnIds.isNotEmpty)
        RunRequestSubtask(
          id: 'sub_${shortid.generate()}',
          title:
              'Automatiser les tests d’acceptation BDD (${scnIds.length} scénario(s) Gherkin)',
          owner: 'QA',
          wizardTarget: SpecForgeTaskTarget.specQaWizard,
        ),
    ];

    final wizardTargets = <SpecForgeTaskTarget>[
      if (scrIds.isNotEmpty) SpecForgeTaskTarget.specUxWizard,
      if (scnIds.isNotEmpty) SpecForgeTaskTarget.specQaWizard,
      if (ruleIds.isNotEmpty) SpecForgeTaskTarget.designUsecaseOrchestration,
      SpecForgeTaskTarget.buildAgenticPrompts,
    ];

    final hasMust = reqIds.any(
      (id) => index.reqById[id]?.priority == RequirementPriority.must,
    );
    final businessImpact = hasMust || feature.priority == RequirementPriority.must
        ? RunImpactLevel.high
        : RunImpactLevel.medium;

    final weight =
        reqIds.length + ruleIds.length + scrIds.length + (scnIds.length ~/ 2);
    final complexity = weight >= 8
        ? RunRequestLevel.high
        : (weight >= 4 ? RunRequestLevel.medium : RunRequestLevel.low);
    final risk = itLayers.contains(ItScopeLayer.security) || ruleIds.length >= 4
        ? RunRequestLevel.medium
        : RunRequestLevel.low;

    final effort = switch (complexity) {
      RunRequestLevel.low => (config.granularity.defaultEffortDays * 0.6)
          .clamp(0.5, 3.0),
      RunRequestLevel.medium => config.granularity.defaultEffortDays,
      RunRequestLevel.high => (config.granularity.defaultEffortDays * 1.5)
          .clamp(2.0, 8.0),
    };

    final tags = <String>{
      'user-story',
      if (feature.code.trim().isNotEmpty) _slugTag(feature.code),
      if (feature.targetRelease.trim().isNotEmpty)
        _slugTag(feature.targetRelease),
      if (scrIds.isNotEmpty) 'ux',
      if (scnIds.isNotEmpty) 'bdd',
    }.where((t) => t.isNotEmpty).toList();

    return UserStoryDraft(
      id: id,
      order: order,
      title: title.trim().isEmpty ? 'User Story $order' : title.trim(),
      asA: asA.trim().isNotEmpty ? asA.trim() : index.defaultPersonaName,
      iWant: iWant.trim().isNotEmpty ? iWant.trim() : title.trim(),
      soThat: soThat.trim().isNotEmpty
          ? soThat.trim()
          : (feature.vision.valueProposition.trim().isNotEmpty
                ? feature.vision.valueProposition.trim()
                : 'délivrer la valeur de ${feature.displayLabel}'),
      contextNotes: contextNotes.trim(),
      outOfScope: feature.vision.outOfScope.take(3).join(' ; '),
      type: RunRequestType.productEnhancement,
      businessImpact: businessImpact,
      technicalImpact: scrIds.isNotEmpty && ruleIds.isNotEmpty
          ? RunImpactLevel.medium
          : RunImpactLevel.low,
      complexity: complexity,
      risk: risk,
      estimatedEffortDays: double.parse(effort.toStringAsFixed(1)),
      ownerRole: scrIds.isNotEmpty ? 'Fullstack / PO' : 'Backend / PO',
      tags: tags,
      requirementIds: reqIds,
      businessRuleIds: ruleIds,
      journeyIds: jrnIds,
      screenIds: scrIds,
      gherkinScenarioIds: scnIds,
      fixtureIds: fixIds,
      dependsOnDraftIds: dependsOnDraftIds,
      subtasks: subtasks,
      wizardTargets: wizardTargets,
      itLayers: itLayers.toList(),
    );
  }

  /// Analyse la couverture 100 % des artefacts de [feature] par les brouillons
  /// sélectionnés dans [drafts] et calcule les diagnostics INVEST + cycles.
  static FeatureCoverageReport analyzeCoverageAndInvest({
    required SpecFeatureSpec feature,
    required List<UserStoryDraft> drafts,
    UserStoryGranularity granularity = UserStoryGranularity.standard,
  }) {
    final index = _FeatureArtifactIndex(feature);
    final selectedDrafts = drafts.where((d) => d.selected).toList();

    final coveredReqs = <String>{};
    final coveredRules = <String>{};
    final coveredScreens = <String>{};
    final coveredScenarios = <String>{};

    for (final d in selectedDrafts) {
      for (final ref in d.requirementIds) {
        final id = index.resolveRequirementId(ref);
        if (id != null) coveredReqs.add(id);
      }
      for (final ref in d.businessRuleIds) {
        final id = index.resolveRuleId(ref);
        if (id != null) coveredRules.add(id);
      }
      for (final ref in d.screenIds) {
        final id = index.resolveScreenId(ref);
        if (id != null) coveredScreens.add(id);
      }
      for (final ref in d.gherkinScenarioIds) {
        final id = index.resolveScenarioId(ref);
        if (id != null) coveredScenarios.add(id);
      }
    }

    final allReqIds = [
      for (final r in feature.cahierDesCharges.functionalRequirements) r.id,
    ];
    final allRuleIds = [for (final r in feature.businessRules) r.id];
    final allScreenIds = [for (final s in feature.uxSpec.screens) s.id];
    final allScenarioIds = [for (final s in index.allScenarios) s.id];

    final issues = <UserStoryInvestIssue>[];
    final scores = <String, int>{};

    final hasCycle = _detectDependencyCycle(selectedDrafts);
    if (hasCycle) {
      issues.add(
        const UserStoryInvestIssue(
          draftId: '',
          criterion: 'DEP',
          severity: UserStoryIssueSeverity.error,
          message:
              'Un cycle de dépendances existe entre plusieurs User Stories sélectionnées.',
        ),
      );
    }

    for (final d in selectedDrafts) {
      var score = 100;
      if (d.title.trim().isEmpty) {
        score -= 40;
        issues.add(
          UserStoryInvestIssue(
            draftId: d.id,
            criterion: 'V',
            severity: UserStoryIssueSeverity.error,
            message: 'Le titre de la User Story est obligatoire.',
          ),
        );
      }
      if (!d.hasCompleteNarrative) {
        score -= 20;
        issues.add(
          UserStoryInvestIssue(
            draftId: d.id,
            criterion: 'V',
            severity: UserStoryIssueSeverity.warning,
            message:
                'Récit utilisateur incomplet : renseignez « En tant que », « Je veux » et « Afin de ».',
          ),
        );
      }
      final hasCriteria =
          d.gherkinScenarioIds.isNotEmpty ||
          d.acceptanceCriteriaOverride.trim().isNotEmpty ||
          d.requirementIds.any(
            (id) => (index.reqById[id]?.acceptanceCriteria.isNotEmpty ?? false),
          );
      if (!hasCriteria) {
        score -= 25;
        issues.add(
          UserStoryInvestIssue(
            draftId: d.id,
            criterion: 'T',
            severity: UserStoryIssueSeverity.warning,
            message:
                'Story non testable : rattachez au moins un scénario Gherkin ou saisissez des critères d’acceptation.',
          ),
        );
      }
      if (d.gherkinScenarioIds.length > granularity.maxScenariosPerStory) {
        score -= 15;
        issues.add(
          UserStoryInvestIssue(
            draftId: d.id,
            criterion: 'S',
            severity: UserStoryIssueSeverity.warning,
            message:
                'Story volumineuse (${d.gherkinScenarioIds.length} scénarios > seuil ${granularity.maxScenariosPerStory}) : envisagez de la scinder.',
          ),
        );
      }
      if (d.complexity == RunRequestLevel.high &&
          (d.estimatedEffortDays ?? 0) > 5) {
        score -= 15;
        issues.add(
          UserStoryInvestIssue(
            draftId: d.id,
            criterion: 'S',
            severity: UserStoryIssueSeverity.warning,
            message:
                'Complexité élevée et effort > 5 j/h : découpage recommandé pour tenir dans un sprint.',
          ),
        );
      }
      if (d.dependsOnDraftIds.length >= 3) {
        score -= 10;
        issues.add(
          UserStoryInvestIssue(
            draftId: d.id,
            criterion: 'I',
            severity: UserStoryIssueSeverity.info,
            message:
                'Dépend de ${d.dependsOnDraftIds.length} autres stories : vérifiez l’indépendance de livraison.',
          ),
        );
      }
      if (d.estimatedEffortDays == null) {
        score -= 5;
        issues.add(
          UserStoryInvestIssue(
            draftId: d.id,
            criterion: 'E',
            severity: UserStoryIssueSeverity.info,
            message: 'Effort indicatif non renseigné.',
          ),
        );
      }
      scores[d.id] = score.clamp(0, 100);
    }

    return FeatureCoverageReport(
      totalRequirements: allReqIds.length,
      coveredRequirementIds: [
        for (final id in allReqIds)
          if (coveredReqs.contains(id)) id,
      ],
      uncoveredRequirementIds: [
        for (final id in allReqIds)
          if (!coveredReqs.contains(id)) id,
      ],
      totalRules: allRuleIds.length,
      coveredRuleIds: [
        for (final id in allRuleIds)
          if (coveredRules.contains(id)) id,
      ],
      uncoveredRuleIds: [
        for (final id in allRuleIds)
          if (!coveredRules.contains(id)) id,
      ],
      totalScreens: allScreenIds.length,
      coveredScreenIds: [
        for (final id in allScreenIds)
          if (coveredScreens.contains(id)) id,
      ],
      uncoveredScreenIds: [
        for (final id in allScreenIds)
          if (!coveredScreens.contains(id)) id,
      ],
      totalScenarios: allScenarioIds.length,
      coveredScenarioIds: [
        for (final id in allScenarioIds)
          if (coveredScenarios.contains(id)) id,
      ],
      uncoveredScenarioIds: [
        for (final id in allScenarioIds)
          if (!coveredScenarios.contains(id)) id,
      ],
      investIssues: issues,
      investScoresByDraftId: scores,
      hasDependencyCycle: hasCycle,
    );
  }

  /// Génère le Markdown structuré de la section `description` d'une User Story.
  static String renderStoryDescriptionMarkdown({
    required UserStoryDraft draft,
    required SpecForgeProject project,
    required SpecFeatureSpec feature,
  }) {
    final index = _FeatureArtifactIndex(feature);
    final buf = StringBuffer();

    buf.writeln('### User Story');
    if (draft.asA.trim().isNotEmpty) {
      buf.writeln('- **En tant que** ${draft.asA.trim()}');
    }
    if (draft.iWant.trim().isNotEmpty) {
      buf.writeln('- **Je veux** ${draft.iWant.trim()}');
    }
    if (draft.soThat.trim().isNotEmpty) {
      buf.writeln('- **Afin de** ${draft.soThat.trim()}');
    }
    buf.writeln();

    if (draft.contextNotes.trim().isNotEmpty) {
      buf.writeln('### Contexte & Précisions');
      buf.writeln(draft.contextNotes.trim());
      buf.writeln();
    }

    // Périmètre Spec / UX / Règles rattachées
    final hasLinkedDetails =
        draft.requirementIds.isNotEmpty ||
        draft.screenIds.isNotEmpty ||
        draft.businessRuleIds.isNotEmpty;
    if (hasLinkedDetails) {
      buf.writeln('### Périmètre fonctionnel & UX couvert');
      if (draft.requirementIds.isNotEmpty) {
        buf.writeln('**Exigences (Spec)** :');
        for (final ref in draft.requirementIds) {
          final id = index.resolveRequirementId(ref);
          final req = id != null ? index.reqById[id] : null;
          if (req != null) {
            buf.writeln(
              '- `${req.code}` **${req.title}** _(${req.priority.code})_${req.description.trim().isNotEmpty ? ' — ${req.description.trim()}' : ''}',
            );
          } else {
            buf.writeln('- `$ref`');
          }
        }
        buf.writeln();
      }
      if (draft.screenIds.isNotEmpty) {
        buf.writeln('**Écrans UX concernés** :');
        for (final ref in draft.screenIds) {
          final id = index.resolveScreenId(ref);
          final scr = id != null ? index.screenById[id] : null;
          if (scr != null) {
            final route = scr.routeId.isNotEmpty ? ' · route `${scr.routeId}`' : '';
            buf.writeln(
              '- `${scr.code}` **${scr.name}** _(${scr.pattern.label}$route)_${scr.purpose.trim().isNotEmpty ? ' — ${scr.purpose.trim()}' : ''}',
            );
          } else {
            buf.writeln('- `$ref`');
          }
        }
        buf.writeln();
      }
      if (draft.businessRuleIds.isNotEmpty) {
        buf.writeln('**Règles de gestion applicables** :');
        for (final ref in draft.businessRuleIds) {
          final id = index.resolveRuleId(ref);
          final rule = id != null ? index.ruleById[id] : null;
          if (rule != null) {
            final cond = rule.condition.trim().isNotEmpty
                ? ' | Condition : ${rule.condition.trim()}'
                : '';
            final eff = rule.effect.trim().isNotEmpty
                ? ' | Effet : ${rule.effect.trim()}'
                : '';
            buf.writeln('- `${rule.code}` **${rule.title}**$cond$eff');
          } else {
            buf.writeln('- `$ref`');
          }
        }
        buf.writeln();
      }
    }

    if (draft.outOfScope.trim().isNotEmpty) {
      buf.writeln('### Hors périmètre');
      buf.writeln('- ${draft.outOfScope.trim()}');
      buf.writeln();
    }

    buf.writeln(
      '_Source : Projet « ${project.name} » · Feature `${feature.displayLabel}`._',
    );
    return buf.toString().trim();
  }

  /// Génère le Markdown des critères d'acceptation (`acceptanceCriteria`) à
  /// partir des scénarios Gherkin rattachés, des critères EXF et d'un éventuel
  /// complément personnalisé.
  static String renderAcceptanceCriteriaMarkdown({
    required UserStoryDraft draft,
    required SpecFeatureSpec feature,
  }) {
    final index = _FeatureArtifactIndex(feature);
    final lang = feature.qaSpec.gherkinLanguage;
    final buf = StringBuffer();

    if (draft.gherkinScenarioIds.isNotEmpty) {
      buf.writeln('### Scénarios d’acceptation Gherkin (BDD)');
      buf.writeln();
      var num = 1;
      for (final ref in draft.gherkinScenarioIds) {
        final id = index.resolveScenarioId(ref);
        final scn = id != null ? index.scenarioById[id] : null;
        if (scn == null) continue;
        final kind = scn.isOutline ? 'Plan du Scénario' : 'Scénario';
        final codePrefix = scn.code.trim().isNotEmpty ? '`${scn.code}` ' : '';
        buf.writeln('${num++}. $codePrefix**$kind — ${scn.title}**');
        if (scn.tags.isNotEmpty) {
          buf.writeln('   _Tags : ${scn.tags.join(' ')}_');
        }
        for (final step in scn.steps) {
          final kw = step.keyword.keywordFor(lang);
          buf.writeln('   - **$kw** ${step.text}');
        }
        if (scn.isOutline &&
            scn.examples.headers.isNotEmpty &&
            scn.examples.rows.isNotEmpty) {
          buf.writeln();
          buf.writeln('   | ${scn.examples.headers.join(' | ')} |');
          buf.writeln(
            '   | ${scn.examples.headers.map((_) => '---').join(' | ')} |',
          );
          for (final row in scn.examples.rows) {
            buf.writeln('   | ${row.join(' | ')} |');
          }
        }
        buf.writeln();
      }
    }

    // Critères d'acceptation textuels issus des EXF rattachées
    final exfCriteria = <String>[];
    for (final ref in draft.requirementIds) {
      final id = index.resolveRequirementId(ref);
      final req = id != null ? index.reqById[id] : null;
      if (req == null) continue;
      for (final c in req.acceptanceCriteria) {
        if (c.trim().isNotEmpty) {
          exfCriteria.add('`${req.code}` ${c.trim()}');
        }
      }
    }
    if (exfCriteria.isNotEmpty) {
      buf.writeln('### Critères vérifiables (Cahier des charges)');
      for (final c in exfCriteria) {
        buf.writeln('- [ ] $c');
      }
      buf.writeln();
    }

    if (draft.acceptanceCriteriaOverride.trim().isNotEmpty) {
      if (buf.isNotEmpty) {
        buf.writeln('### Compléments d’acceptation');
      }
      buf.writeln(draft.acceptanceCriteriaOverride.trim());
    }

    return buf.toString().trim();
  }

  /// Génère le Markdown des notes de triage et de traçabilité (`triageNotes`).
  static String renderTriageNotesMarkdown({
    required UserStoryDraft draft,
    required SpecForgeProject project,
    required SpecFeatureSpec feature,
  }) {
    final index = _FeatureArtifactIndex(feature);
    final buf = StringBuffer();
    buf.writeln('### Traçabilité Feature validée');
    buf.writeln('- **Projet** : ${project.name} (`${project.id}`)');
    buf.writeln('- **Feature** : ${feature.displayLabel} (`${feature.id}`)');
    if (feature.targetRelease.trim().isNotEmpty) {
      buf.writeln('- **Jalon cible** : ${feature.targetRelease}');
    }
    if (draft.fixtureIds.isNotEmpty) {
      final labels = [
        for (final ref in draft.fixtureIds)
          index.fixtureById[index.resolveFixtureId(ref) ?? '']?.code ?? ref,
      ];
      buf.writeln('- **Fixtures QA** : ${labels.map((l) => '`$l`').join(', ')}');
    }
    if (draft.journeyIds.isNotEmpty) {
      final labels = [
        for (final ref in draft.journeyIds)
          index.journeyById[index.resolveJourneyId(ref) ?? '']?.code ?? ref,
      ];
      buf.writeln('- **Parcours UX** : ${labels.map((l) => '`$l`').join(', ')}');
    }
    return buf.toString().trim();
  }

  /// Convertit les brouillons sélectionnés en [RunRequest] prêtes à persister,
  /// avec numérotation séquentielle et relations inter-stories (`blocks` /
  /// `isBlockedBy`) résolues sur les identifiants finaux.
  static List<RunRequest> buildRunRequestsFromDrafts({
    required List<UserStoryDraft> drafts,
    required SpecForgeProject project,
    required SpecInitiative initiative,
    required SpecFeatureSpec feature,
    required RunCatalog targetCatalog,
  }) {
    final selected = drafts.where((d) => d.selected).toList()
      ..sort((a, b) => a.order.compareTo(b.order));
    if (selected.isEmpty) return const <RunRequest>[];

    final now = DateTime.now().toUtc();
    // 1. Alloue un ID stable et un code séquentiel à chaque draft (ou réutilise
    //    le ticket déjà créé, ex. via l'atelier Three Amigos du wizard).
    final idByDraftId = <String, String>{};
    final codeByDraftId = <String, String>{};
    final existingByDraftId = <String, RunRequest>{};
    final claimedExistingIds = <String>{};
    var workingCatalog = targetCatalog;
    for (final d in selected) {
      final candidate = d.existingRequestId != null
          ? targetCatalog.requestById(d.existingRequestId)
          : null;
      final existing =
          candidate != null && claimedExistingIds.add(candidate.id)
          ? candidate
          : null;
      if (existing != null) {
        idByDraftId[d.id] = existing.id;
        codeByDraftId[d.id] = existing.code;
        existingByDraftId[d.id] = existing;
      } else {
        final reqId = 'runreq_${shortid.generate()}';
        final code = workingCatalog.nextRequestCode();
        idByDraftId[d.id] = reqId;
        codeByDraftId[d.id] = code;
        workingCatalog = workingCatalog.upsertRequest(
          RunRequest(id: reqId, code: code, title: d.title),
        );
      }
    }

    // 2. Construit chaque RunRequest avec ses relations typées
    final requests = <RunRequest>[];
    for (final d in selected) {
      final reqId = idByDraftId[d.id]!;
      final code = codeByDraftId[d.id]!;
      final existing = existingByDraftId[d.id];
      final relations = <RunRequestRelation>[];
      for (final depDraftId in d.dependsOnDraftIds) {
        final targetReqId = idByDraftId[depDraftId];
        if (targetReqId != null && targetReqId != reqId) {
          relations.add(
            RunRequestRelation(
              targetRequestId: targetReqId,
              kind: RunRequestLinkKind.isBlockedBy,
            ),
          );
        }
      }

      final description = renderStoryDescriptionMarkdown(
        draft: d,
        project: project,
        feature: feature,
      );
      final criteria = renderAcceptanceCriteriaMarkdown(
        draft: d,
        feature: feature,
      );
      final triageNotes = renderTriageNotesMarkdown(
        draft: d,
        project: project,
        feature: feature,
      );

      final successMetrics = feature.vision.objectives
          .take(2)
          .map((o) => o.trim())
          .where((o) => o.isNotEmpty)
          .join(' · ');

      requests.add(
        RunRequest(
          id: reqId,
          code: code,
          title: d.title.trim(),
          description: description,
          type: d.type,
          status: existing?.status ?? RunRequestStatus.qualified,
          impact: RunRequestImpact(
            business: d.businessImpact,
            technical: d.technicalImpact,
          ),
          complexity: d.complexity,
          risk: d.risk,
          requester: d.asA.trim(),
          ownerRole: d.ownerRole.trim(),
          acceptanceCriteria: criteria,
          triageNotes: triageNotes,
          tags: d.tags,
          scope: RunTaskScope(
            level: RunTaskScopeLevel.global,
            itLayers: d.itLayers,
            scopeNotes: 'Feature ${feature.displayLabel}',
          ),
          links: RunRequestLinks(
            projectId: project.id,
            initiativeId: initiative.id,
            featureId: feature.id,
            requirementIds: d.requirementIds,
            businessRuleIds: d.businessRuleIds,
            screenIds: d.screenIds,
            gherkinScenarioIds: d.gherkinScenarioIds,
            relations: relations,
            wizardTargets: d.wizardTargets,
          ),
          subtasks: d.subtasks,
          activities: existing?.activities ?? const <RunRequestActivityEntry>[],
          threeAmigosSessions: existing?.threeAmigosSessions ?? const [],
          typeDetails: RunRequestTypeDetails(
            businessValue: d.soThat.trim(),
            targetUsers: d.asA.trim(),
            successMetrics: successMetrics,
            estimatedEffortDays: d.estimatedEffortDays,
          ),
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
        ),
      );
    }

    return requests;
  }

  /// Prépare une prévisualisation de resynchronisation d'une [request] existante
  /// depuis les artefacts liés dans [feature] (utilisé par `RunRequestEditorView`).
  static UserStoryResyncPreview buildResyncPreview({
    required RunRequest request,
    required SpecForgeProject project,
    required SpecFeatureSpec feature,
  }) {
    final index = _FeatureArtifactIndex(feature);
    final parsed = parseNarrative(
      request.description,
      fallbackPersona: request.typeDetails.targetUsers.isNotEmpty
          ? request.typeDetails.targetUsers
          : (request.requester.isNotEmpty
                ? request.requester
                : index.defaultPersonaName),
      fallbackTitle: request.title,
    );

    final draft = UserStoryDraft(
      id: request.id,
      title: request.title,
      asA: parsed.asA,
      iWant: parsed.iWant,
      soThat: request.typeDetails.businessValue.isNotEmpty
          ? request.typeDetails.businessValue
          : parsed.soThat,
      requirementIds: request.links.requirementIds,
      businessRuleIds: request.links.businessRuleIds,
      screenIds: request.links.screenIds,
      gherkinScenarioIds: request.links.gherkinScenarioIds,
    );

    final proposedDesc = renderStoryDescriptionMarkdown(
      draft: draft,
      project: project,
      feature: feature,
    );
    final proposedCriteria = renderAcceptanceCriteriaMarkdown(
      draft: draft,
      feature: feature,
    );
    final proposedTriage = renderTriageNotesMarkdown(
      draft: draft,
      project: project,
      feature: feature,
    );

    // Propose d'ajouter les sous-tâches manquantes sans jamais supprimer celles existantes
    final suggested = _finalizeDraft(
      id: request.id,
      order: 1,
      title: request.title,
      asA: draft.asA,
      iWant: draft.iWant,
      soThat: draft.soThat,
      feature: feature,
      index: index,
      config: UserStorySlicingConfig(),
      requirementIds: request.links.requirementIds,
      businessRuleIds: request.links.businessRuleIds,
      journeyIds: const <String>[],
      screenIds: request.links.screenIds,
      scenarioIds: request.links.gherkinScenarioIds,
      fixtureIds: const <String>[],
    ).subtasks;

    final existingTitles = {
      for (final s in request.subtasks) s.title.trim().toLowerCase(),
    };
    final mergedSubtasks = List<RunRequestSubtask>.from(request.subtasks);
    var addedSubtasks = 0;
    for (final s in suggested) {
      if (!existingTitles.contains(s.title.trim().toLowerCase())) {
        mergedSubtasks.add(s);
        addedSubtasks++;
      }
    }

    return UserStoryResyncPreview(
      featureLabel: feature.displayLabel,
      proposedDescription: proposedDesc,
      proposedAcceptanceCriteria: proposedCriteria.isNotEmpty
          ? proposedCriteria
          : request.acceptanceCriteria,
      proposedTriageNotes: proposedTriage,
      proposedSubtasks: mergedSubtasks,
      descriptionChanged: proposedDesc.trim() != request.description.trim(),
      acceptanceCriteriaChanged:
          proposedCriteria.isNotEmpty &&
          proposedCriteria.trim() != request.acceptanceCriteria.trim(),
      triageNotesChanged: proposedTriage.trim() != request.triageNotes.trim(),
      newSubtasksCount: addedSubtasks,
    );
  }

  /// Extrait les 3 volets d'un récit « En tant que / Je veux / Afin de » (ou
  /// « As a / I want / So that ») depuis un bloc texte ou Markdown.
  static ({String asA, String iWant, String soThat}) parseNarrative(
    String raw, {
    String fallbackPersona = 'Utilisateur métier',
    String fallbackTitle = '',
  }) {
    String asA = '';
    String iWant = '';
    String soThat = '';

    for (final rawLine in raw.split('\n')) {
      final line = rawLine
          .trim()
          .replaceFirst(RegExp(r'^[-*•]\s*'), '')
          .replaceAll('**', '')
          .trim();
      final lower = line.toLowerCase();
      if (lower.startsWith('en tant que ')) {
        asA = line.substring('en tant que '.length).replaceFirst(RegExp(r'^:\s*'), '').trim();
      } else if (lower.startsWith('en tant qu’') || lower.startsWith("en tant qu'")) {
        asA = line.substring(11).replaceFirst(RegExp(r'^:\s*'), '').trim();
      } else if (lower.startsWith('as a ')) {
        asA = line.substring(5).trim();
      } else if (lower.startsWith('je veux ')) {
        iWant = line.substring('je veux '.length).replaceFirst(RegExp(r'^:\s*'), '').trim();
      } else if (lower.startsWith('je souhaite ')) {
        iWant = line.substring('je souhaite '.length).replaceFirst(RegExp(r'^:\s*'), '').trim();
      } else if (lower.startsWith('i want ')) {
        iWant = line.substring(7).trim();
      } else if (lower.startsWith('afin de ')) {
        soThat = line.substring('afin de '.length).replaceFirst(RegExp(r'^:\s*'), '').trim();
      } else if (lower.startsWith('afin d’') || lower.startsWith("afin d'")) {
        soThat = line.substring(7).replaceFirst(RegExp(r'^:\s*'), '').trim();
      } else if (lower.startsWith('pour ')) {
        soThat = line.substring(5).trim();
      } else if (lower.startsWith('so that ')) {
        soThat = line.substring(8).trim();
      }
    }

    return (
      asA: asA.isNotEmpty ? asA : fallbackPersona,
      iWant: iWant.isNotEmpty ? iWant : fallbackTitle,
      soThat: soThat,
    );
  }

  /// Fusionne deux [UserStoryDraft] en un seul brouillon consolidé.
  static UserStoryDraft mergeDrafts(UserStoryDraft first, UserStoryDraft second) {
    final deps = <String>{
      ...first.dependsOnDraftIds,
      ...second.dependsOnDraftIds,
    }..remove(first.id)..remove(second.id);

    final subtasks = <RunRequestSubtask>[...first.subtasks];
    final seenSub = {for (final s in subtasks) s.title.trim().toLowerCase()};
    for (final s in second.subtasks) {
      if (seenSub.add(s.title.trim().toLowerCase())) {
        subtasks.add(s);
      }
    }

    final effort =
        (first.estimatedEffortDays ?? 0) + (second.estimatedEffortDays ?? 0);

    return first.copyWith(
      title: '${first.title} + ${second.title}',
      iWant: first.iWant == second.iWant
          ? first.iWant
          : '${first.iWant} et ${second.iWant}',
      contextNotes: [
        if (first.contextNotes.trim().isNotEmpty) first.contextNotes.trim(),
        if (second.contextNotes.trim().isNotEmpty) second.contextNotes.trim(),
      ].join('\n\n'),
      businessImpact: first.businessImpact.weight >= second.businessImpact.weight
          ? first.businessImpact
          : second.businessImpact,
      technicalImpact:
          first.technicalImpact.weight >= second.technicalImpact.weight
          ? first.technicalImpact
          : second.technicalImpact,
      complexity: first.complexity.weight >= second.complexity.weight
          ? first.complexity
          : second.complexity,
      risk: first.risk.weight >= second.risk.weight ? first.risk : second.risk,
      estimatedEffortDays: effort > 0
          ? double.parse(effort.toStringAsFixed(1))
          : null,
      tags: _dedupe([...first.tags, ...second.tags]),
      requirementIds: _dedupe([
        ...first.requirementIds,
        ...second.requirementIds,
      ]),
      businessRuleIds: _dedupe([
        ...first.businessRuleIds,
        ...second.businessRuleIds,
      ]),
      journeyIds: _dedupe([...first.journeyIds, ...second.journeyIds]),
      screenIds: _dedupe([...first.screenIds, ...second.screenIds]),
      gherkinScenarioIds: _dedupe([
        ...first.gherkinScenarioIds,
        ...second.gherkinScenarioIds,
      ]),
      fixtureIds: _dedupe([...first.fixtureIds, ...second.fixtureIds]),
      dependsOnDraftIds: deps.toList(),
      subtasks: subtasks,
      wizardTargets: <SpecForgeTaskTarget>{
        ...first.wizardTargets,
        ...second.wizardTargets,
      }.toList(),
      itLayers: <ItScopeLayer>{...first.itLayers, ...second.itLayers}.toList(),
    );
  }

  /// Scinde un [UserStoryDraft] en deux brouillons équilibrés (les scénarios et
  /// exigences sont répartis en deux moitiés, la seconde dépendant de la première).
  static (UserStoryDraft, UserStoryDraft) splitDraft(UserStoryDraft source) {
    final scnMid = (source.gherkinScenarioIds.length / 2).ceil();
    final reqMid = (source.requirementIds.length / 2).ceil();
    final ruleMid = (source.businessRuleIds.length / 2).ceil();

    final secondId = 'us_${shortid.generate()}';
    final halfEffort = source.estimatedEffortDays != null
        ? double.parse(
            (source.estimatedEffortDays! / 2).clamp(0.5, 10.0).toStringAsFixed(1),
          )
        : null;

    final part1 = source.copyWith(
      title: '${source.title} (Partie 1)',
      estimatedEffortDays: halfEffort,
      requirementIds: source.requirementIds.take(reqMid).toList(),
      businessRuleIds: source.businessRuleIds.take(ruleMid).toList(),
      gherkinScenarioIds: source.gherkinScenarioIds.take(scnMid).toList(),
    );

    final part2 = source.copyWith(
      id: secondId,
      order: source.order + 1,
      title: '${source.title} (Partie 2)',
      estimatedEffortDays: halfEffort,
      requirementIds: source.requirementIds.skip(reqMid).toList(),
      businessRuleIds: source.businessRuleIds.skip(ruleMid).toList(),
      gherkinScenarioIds: source.gherkinScenarioIds.skip(scnMid).toList(),
      dependsOnDraftIds: _dedupe([...source.dependsOnDraftIds, source.id]),
      clearExistingRequestId: true,
    );

    return (part1, part2);
  }

  static bool _detectDependencyCycle(List<UserStoryDraft> drafts) {
    final byId = {for (final d in drafts) d.id: d};
    final state = <String, int>{}; // 0=unvisited, 1=visiting, 2=done

    bool dfs(String id) {
      final st = state[id] ?? 0;
      if (st == 1) return true;
      if (st == 2) return false;
      state[id] = 1;
      final draft = byId[id];
      if (draft != null) {
        for (final dep in draft.dependsOnDraftIds) {
          if (byId.containsKey(dep) && dfs(dep)) return true;
        }
      }
      state[id] = 2;
      return false;
    }

    for (final d in drafts) {
      if ((state[d.id] ?? 0) == 0 && dfs(d.id)) {
        return true;
      }
    }
    return false;
  }

  static double _scoreExistingRequestMatch(
    UserStoryDraft draft,
    RunRequest req,
  ) {
    final draftTitle = draft.title.trim().toLowerCase();
    final reqTitle = req.title.trim().toLowerCase();
    final titleMatch = draftTitle.isNotEmpty && draftTitle == reqTitle;

    final scnJaccard = _jaccard(
      draft.gherkinScenarioIds.toSet(),
      req.links.gherkinScenarioIds.toSet(),
    );
    final reqJaccard = _jaccard(
      draft.requirementIds.toSet(),
      req.links.requirementIds.toSet(),
    );
    final scrJaccard = _jaccard(
      draft.screenIds.toSet(),
      req.links.screenIds.toSet(),
    );

    final hasStrongArtifactMatch =
        scnJaccard >= 0.5 || reqJaccard >= 0.5 || scrJaccard >= 0.5;
    if (!titleMatch && !hasStrongArtifactMatch) {
      return 0.0;
    }

    return (titleMatch ? 1000.0 : 0.0) +
        scnJaccard * 500.0 +
        reqJaccard * 300.0 +
        scrJaccard * 150.0;
  }

  static double _jaccard(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final intersection = a.intersection(b).length;
    if (intersection == 0) return 0.0;
    final union = a.length + b.length - intersection;
    return union == 0 ? 0.0 : intersection / union;
  }

  static String _buildEnablerContext(SpecFeatureSpec feature) {
    final lines = <String>[];
    if (feature.businessObjects.isNotEmpty) {
      lines.add(
        '- **Objets métiers** : ${feature.businessObjects.map((o) => o.name).join(', ')}',
      );
    }
    if (feature.cahierDesCharges.nonFunctionalRequirements.isNotEmpty) {
      lines.add(
        '- **Exigences non fonctionnelles** : ${feature.cahierDesCharges.nonFunctionalRequirements.map((e) => '${e.code} ${e.title}').join(' ; ')}',
      );
    }
    if (feature.uxSpec.navigation.hasContent) {
      lines.add(
        '- **Navigation & Shell UX** : ${feature.uxSpec.navigation.routes.length} route(s), ${feature.uxSpec.navigation.shells.length} shell(s).',
      );
    }
    return lines.join('\n');
  }

  static List<List<T>> _chunkList<T>(List<T> items, int chunkSize) {
    final result = <List<T>>[];
    for (var i = 0; i < items.length; i += chunkSize) {
      final end = (i + chunkSize).clamp(0, items.length);
      result.add(items.sublist(i, end));
    }
    return result;
  }

  static List<String> _dedupe(Iterable<String> values) {
    final seen = <String>{};
    final out = <String>[];
    for (final v in values) {
      final trimmed = v.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        out.add(trimmed);
      }
    }
    return out;
  }

  static String _slugTag(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9_-]+'), '-')
      .replaceAll(RegExp(r'-+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');
}

class _FeatureArtifactIndex {
  _FeatureArtifactIndex(this.feature) {
    for (final p in feature.vision.personas) {
      personaById[p.id] = p.name;
      personaByKey[p.id.toLowerCase()] = p.name;
      personaByKey[p.name.toLowerCase()] = p.name;
    }
    for (final r in feature.cahierDesCharges.functionalRequirements) {
      reqById[r.id] = r;
      reqIdByRef[r.id.toLowerCase()] = r.id;
      if (r.code.trim().isNotEmpty) {
        reqIdByRef[r.code.trim().toLowerCase()] = r.id;
      }
    }
    for (final r in feature.businessRules) {
      ruleById[r.id] = r;
      ruleIdByRef[r.id.toLowerCase()] = r.id;
      if (r.code.trim().isNotEmpty) {
        ruleIdByRef[r.code.trim().toLowerCase()] = r.id;
      }
    }
    for (final j in feature.uxSpec.journeys) {
      journeyById[j.id] = j;
      journeyIdByRef[j.id.toLowerCase()] = j.id;
      if (j.code.trim().isNotEmpty) {
        journeyIdByRef[j.code.trim().toLowerCase()] = j.id;
      }
    }
    for (final s in feature.uxSpec.screens) {
      screenById[s.id] = s;
      screenIdByRef[s.id.toLowerCase()] = s.id;
      if (s.code.trim().isNotEmpty) {
        screenIdByRef[s.code.trim().toLowerCase()] = s.id;
      }
      if (s.routeId.trim().isNotEmpty) {
        screenIdByRef[s.routeId.trim().toLowerCase()] = s.id;
      }
    }
    for (final f in feature.qaSpec.fixtures) {
      fixtureById[f.id] = f;
      fixtureIdByRef[f.id.toLowerCase()] = f.id;
      if (f.code.trim().isNotEmpty) {
        fixtureIdByRef[f.code.trim().toLowerCase()] = f.id;
      }
    }
    for (final bdd in feature.qaSpec.features) {
      for (final scn in bdd.scenarios) {
        allScenarios.add(scn);
        scenarioById[scn.id] = scn;
        scenarioIdByRef[scn.id.toLowerCase()] = scn.id;
        if (scn.code.trim().isNotEmpty) {
          scenarioIdByRef[scn.code.trim().toLowerCase()] = scn.id;
        }
      }
    }
  }

  final SpecFeatureSpec feature;
  final Map<String, String> personaById = <String, String>{};
  final Map<String, String> personaByKey = <String, String>{};
  final Map<String, FunctionalRequirement> reqById =
      <String, FunctionalRequirement>{};
  final Map<String, String> reqIdByRef = <String, String>{};
  final Map<String, BusinessRuleSpec> ruleById = <String, BusinessRuleSpec>{};
  final Map<String, String> ruleIdByRef = <String, String>{};
  final Map<String, UxJourneySpec> journeyById = <String, UxJourneySpec>{};
  final Map<String, String> journeyIdByRef = <String, String>{};
  final Map<String, UxScreenSpec> screenById = <String, UxScreenSpec>{};
  final Map<String, String> screenIdByRef = <String, String>{};
  final Map<String, QaFixtureSpec> fixtureById = <String, QaFixtureSpec>{};
  final Map<String, String> fixtureIdByRef = <String, String>{};
  final List<GherkinScenarioSpec> allScenarios = <GherkinScenarioSpec>[];
  final Map<String, GherkinScenarioSpec> scenarioById =
      <String, GherkinScenarioSpec>{};
  final Map<String, String> scenarioIdByRef = <String, String>{};

  String get defaultPersonaName => feature.vision.personas.isNotEmpty
      ? feature.vision.personas.first.name
      : 'Utilisateur métier';

  String personaName(String ref) {
    final trimmed = ref.trim();
    if (trimmed.isEmpty) return defaultPersonaName;
    return personaByKey[trimmed.toLowerCase()] ?? trimmed;
  }

  String firstActorName(List<String> actorIds) {
    for (final a in actorIds) {
      if (a.trim().isNotEmpty) return personaName(a);
    }
    return defaultPersonaName;
  }

  String? resolveRequirementId(String ref) =>
      reqIdByRef[ref.trim().toLowerCase()];

  String? resolveRuleId(String ref) => ruleIdByRef[ref.trim().toLowerCase()];

  String? resolveJourneyId(String ref) =>
      journeyIdByRef[ref.trim().toLowerCase()];

  String? resolveScreenId(String ref) =>
      screenIdByRef[ref.trim().toLowerCase()];

  String? resolveScenarioId(String ref) =>
      scenarioIdByRef[ref.trim().toLowerCase()];

  String? resolveFixtureId(String ref) =>
      fixtureIdByRef[ref.trim().toLowerCase()];

  String reqCode(String id) => reqById[id]?.code ?? id;

  String ruleCode(String id) => ruleById[id]?.code ?? id;

  String screenLabel(String id) {
    final s = screenById[id];
    if (s == null) return id;
    return s.code.isNotEmpty ? '${s.code} ${s.name}' : s.name;
  }

  ({
    List<String> requirementIds,
    List<String> ruleIds,
    List<String> journeyIds,
    List<String> screenIds,
    List<String> scenarioIds,
    List<String> fixtureIds,
  })
  collectForRequirement(FunctionalRequirement req) {
    final ruleIds = <String>{};
    final journeyIds = <String>{};
    final screenIds = <String>{};
    final scenarioIds = <String>{};
    final fixtureIds = <String>{};

    for (final j in feature.uxSpec.journeys) {
      if (j.requirementIds.any((r) => resolveRequirementId(r) == req.id)) {
        journeyIds.add(j.id);
      }
    }
    for (final s in feature.uxSpec.screens) {
      if (s.requirementIds.any((r) => resolveRequirementId(r) == req.id)) {
        screenIds.add(s.id);
        for (final act in s.actions) {
          for (final rRef in act.businessRuleIds) {
            final rId = resolveRuleId(rRef);
            if (rId != null) ruleIds.add(rId);
          }
        }
      }
    }
    for (final scn in allScenarios) {
      if (scn.requirementIds.any((r) => resolveRequirementId(r) == req.id)) {
        scenarioIds.add(scn.id);
        for (final rRef in scn.businessRuleIds) {
          final rId = resolveRuleId(rRef);
          if (rId != null) ruleIds.add(rId);
        }
        for (final sRef in scn.screenIds) {
          final sId = resolveScreenId(sRef);
          if (sId != null) screenIds.add(sId);
        }
        for (final jRef in scn.journeyIds) {
          final jId = resolveJourneyId(jRef);
          if (jId != null) journeyIds.add(jId);
        }
        for (final fRef in scn.fixtureIds) {
          final fId = resolveFixtureId(fRef);
          if (fId != null) fixtureIds.add(fId);
        }
      }
    }

    return (
      requirementIds: <String>[req.id],
      ruleIds: ruleIds.toList(),
      journeyIds: journeyIds.toList(),
      screenIds: screenIds.toList(),
      scenarioIds: scenarioIds.toList(),
      fixtureIds: fixtureIds.toList(),
    );
  }

  ({
    List<String> requirementIds,
    List<String> ruleIds,
    List<String> journeyIds,
    List<String> screenIds,
    List<String> scenarioIds,
    List<String> fixtureIds,
  })
  collectForUseCase(UseCaseSpec uc) {
    final reqIds = <String>{};
    final ruleIds = <String>{};
    final journeyIds = <String>{};
    final screenIds = <String>{};
    final scenarioIds = <String>{};
    final fixtureIds = <String>{};

    for (final j in feature.uxSpec.journeys) {
      if (j.useCaseIds.contains(uc.id)) {
        journeyIds.add(j.id);
        for (final ref in j.requirementIds) {
          final id = resolveRequirementId(ref);
          if (id != null) reqIds.add(id);
        }
      }
    }
    for (final s in feature.uxSpec.screens) {
      if (s.useCaseIds.contains(uc.id)) {
        screenIds.add(s.id);
        for (final ref in s.requirementIds) {
          final id = resolveRequirementId(ref);
          if (id != null) reqIds.add(id);
        }
      }
    }
    for (final scn in allScenarios) {
      if (scn.useCaseIds.contains(uc.id)) {
        scenarioIds.add(scn.id);
        for (final ref in scn.requirementIds) {
          final id = resolveRequirementId(ref);
          if (id != null) reqIds.add(id);
        }
        for (final ref in scn.businessRuleIds) {
          final id = resolveRuleId(ref);
          if (id != null) ruleIds.add(id);
        }
        for (final ref in scn.screenIds) {
          final id = resolveScreenId(ref);
          if (id != null) screenIds.add(id);
        }
        for (final ref in scn.fixtureIds) {
          final id = resolveFixtureId(ref);
          if (id != null) fixtureIds.add(id);
        }
      }
    }

    return (
      requirementIds: reqIds.toList(),
      ruleIds: ruleIds.toList(),
      journeyIds: journeyIds.toList(),
      screenIds: screenIds.toList(),
      scenarioIds: scenarioIds.toList(),
      fixtureIds: fixtureIds.toList(),
    );
  }

  ({
    List<String> requirementIds,
    List<String> ruleIds,
    List<String> journeyIds,
    List<String> screenIds,
    List<String> scenarioIds,
    List<String> fixtureIds,
  })
  collectForScreen(
    UxScreenSpec screen, {
    required Set<String> allowedReqIds,
  }) {
    final reqIds = <String>{};
    final ruleIds = <String>{};
    final journeyIds = <String>{};
    final scenarioIds = <String>{};
    final fixtureIds = <String>{};

    for (final ref in screen.requirementIds) {
      final id = resolveRequirementId(ref);
      if (id != null &&
          (allowedReqIds.isEmpty || allowedReqIds.contains(id))) {
        reqIds.add(id);
      }
    }
    for (final act in screen.actions) {
      for (final ref in act.businessRuleIds) {
        final id = resolveRuleId(ref);
        if (id != null) ruleIds.add(id);
      }
    }
    for (final scn in allScenarios) {
      final matchesScreen = scn.screenIds.any(
        (sRef) => resolveScreenId(sRef) == screen.id,
      );
      final matchesReq = scn.requirementIds.any(
        (rRef) => reqIds.contains(resolveRequirementId(rRef)),
      );
      if (matchesScreen || matchesReq) {
        scenarioIds.add(scn.id);
        for (final ref in scn.businessRuleIds) {
          final id = resolveRuleId(ref);
          if (id != null) ruleIds.add(id);
        }
        for (final ref in scn.journeyIds) {
          final id = resolveJourneyId(ref);
          if (id != null) journeyIds.add(id);
        }
        for (final ref in scn.fixtureIds) {
          final id = resolveFixtureId(ref);
          if (id != null) fixtureIds.add(id);
        }
      }
    }

    return (
      requirementIds: reqIds.toList(),
      ruleIds: ruleIds.toList(),
      journeyIds: journeyIds.toList(),
      screenIds: <String>[screen.id],
      scenarioIds: scenarioIds.toList(),
      fixtureIds: fixtureIds.toList(),
    );
  }
}
