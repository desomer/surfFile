part of '../spec_app_tools.dart';

/// Outils Cost : lecture, simulation et chiffrage de l’atelier Coûts.
const List<VibeToolDeclaration> _costToolDeclarations = <VibeToolDeclaration>[
  VibeToolDeclaration(
    name: 'get_cost_overview',
    description: 'Retourne la synthèse complète du volet FinOps & Chiffrage : hypothèses TJM, totaux Build WBS CAPEX (MVP / V1 / Cible, PERT espéré & P80, Classique vs IA), coûts Run OPEX (mensuel, années 1..3, cumul 3/5 ans), provision risques EMV, TCO 1/3/5 ans et diagnostics de cohérence.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'priority': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel des lots WBS listés par priorité MoSCoW (must, should, could, wont).',
        },
        'discipline': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel des lots WBS par discipline (backend, frontendUx, dataModel, integration, qaTesting, devSecOps, projectManagement).',
        },
        'category': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel des postes Run par catégorie OPEX (cloudInfra, databaseStorage, thirdPartyApi, aiTokensLlm, saasLicenses, supportTma, securityCompliance).',
        },
        'moduleId': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel des lots WBS par identifiant de module fonctionnel.',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'inspect_cost_item',
    description: 'Inspecte le détail complet et les métriques calculées d’un profil TJM (CostProfileRate), d’un lot Build WBS (CostWbsItemSpec), d’un poste Run OPEX (CostRunItemSpec) ou d’un risque budgétaire (CostRiskItemSpec) par identifiant, code (PRF-xxx, WBS-001, RUN-001, RSK-001) ou nom/titre.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'idOrCode': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant, code (PRF-xxx, WBS-001, RUN-001, RSK-001) ou nom/titre de l’élément FinOps à inspecter.',
        },
        'profileId': <String, Object?>{
          'type': 'string',
          'description':
              'Alias optionnel de idOrCode pour cibler un profil TJM.',
        },
        'wbsItemId': <String, Object?>{
          'type': 'string',
          'description':
              'Alias optionnel de idOrCode pour cibler un lot Build WBS.',
        },
        'runItemId': <String, Object?>{
          'type': 'string',
          'description':
              'Alias optionnel de idOrCode pour cibler un poste Run OPEX.',
        },
        'riskItemId': <String, Object?>{
          'type': 'string',
          'description':
              'Alias optionnel de idOrCode pour cibler un risque budgétaire.',
        },
        'kind': <String, Object?>{
          'type': 'string',
          'description':
              'Indice optionnel du type d’élément (profile, wbs, run, risk).',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'run_cost_coherence_audit',
    description: 'Exécute l’audit déterministe FinOps (CostCoherenceAnalyzer) : exigences Must/Should non chiffrées, écrans UX non chiffrés, profils TJM invalides ou nuls, absence de Run Prod/MCO, hotspots Event Storming non provisionnés, plus le bilan des artefacts non couverts.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'stage': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel par étape FinOps (rateCardAssumptions, buildWbs, runOpex, tcoReviewExport).',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'seed_cost_from_project',
    description: 'Amorçage déterministe, idempotent et non destructif (CostAutoSeeder) des lots Build WBS (EXF, objets métiers, écrans UX, features BDD, suites TDD, ENF sécurité/scalabilité/conformité), du socle Run OPEX (si vide) et des risques EMV issus des hotspots Event Storming.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'dryRun': <String, Object?>{
          'type': 'boolean',
          'description': 'Si true, prévisualise les éléments qui seraient ajoutés et le TCO projeté sans modifier le projet (false par défaut).',
        },
        'applyEnterpriseRateCard': <String, Object?>{
          'type': 'boolean',
          'description': 'Si true, réaligne les profils/TJM et abaques sur la grille tarifaire d’entreprise avant l’amorçage (false par défaut : appliquée automatiquement uniquement si le WBS est vide et sans hypothèses personnalisées).',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'simulate_cost_scenario',
    description: 'Simule en lecture seule un scénario FinOps « what-if » via CostCalculator sans modifier le projet et retourne la synthèse baseline, la synthèse simulée et les écarts absolus/relatifs (Build, P80, Run, Risques EMV, TCO 1/3/5 ans).',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'deliveryMode': <String, Object?>{
          'type': 'string',
          'description': 'Mode de delivery simulé (inHouse, timeAndMaterials, fixedPrice, hybrid).',
        },
        'aiEnabled': <String, Object?>{
          'type': 'boolean',
          'description': 'Active ou désactive les gains d’ingénierie assistée par IA dans la simulation.',
        },
        'aiGainMultiplier': <String, Object?>{
          'type': 'number',
          'description': 'Multiplicateur appliqué aux pourcentages de gains IA par discipline (ex. 0.5 pour réduire les gains de moitié, borné dans [0, 2]).',
        },
        'rateMultiplier': <String, Object?>{
          'type': 'number',
          'description': 'Multiplicateur appliqué aux TJM internes et externes de tous les profils (ex. 1.15 pour +15 %, borné dans [0.1, 5]).',
        },
        'projectManagementPct': <String, Object?>{
          'type': 'number',
          'description': 'Ratio transverse Pilotage / PM simulé (0..200 %).',
        },
        'architectureDevOpsPct': <String, Object?>{
          'type': 'number',
          'description':
              'Ratio transverse Architecture / DevSecOps simulé (0..200 %).',
        },
        'transverseQaPct': <String, Object?>{
          'type': 'number',
          'description': 'Ratio transverse QA / Recette simulé (0..200 %).',
        },
        'contingencyPct': <String, Object?>{
          'type': 'number',
          'description': 'Provision pour aléas simulée (0..200 %).',
        },
        'runGrowthDeltaPct': <String, Object?>{
          'type': 'number',
          'description': 'Variation (en points de %) ajoutée au taux de croissance annuelle de chaque poste Run OPEX (ex. 5 ou -5).',
        },
        'excludePriorities': <String, Object?>{
          'type': 'array',
          'items': <String, Object?>{'type': 'string'},
          'description': 'Priorités MoSCoW à exclure des lots WBS simulés (ex. ["could", "wont"]).',
        },
        'includeDisabledRunItems': <String, Object?>{
          'type': 'boolean',
          'description': 'Si true, active temporairement les postes Run OPEX actuellement désactivés (options facultatives) dans la simulation.',
        },
        'useEnterpriseRateCard': <String, Object?>{
          'type': 'boolean',
          'description': 'Si true, simule le chiffrage avec la grille tarifaire d’entreprise (EnterpriseRateCard).',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'get_enterprise_rate_card',
    description: 'Consulte la grille tarifaire d’entreprise de référence (EnterpriseRateCard : devise, TJM internes/externes, abaques T-shirt, ratios transverses, gains IA) et la compare aux hypothèses actives du projet.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'compareWithProject': <String, Object?>{
          'type': 'boolean',
          'description': 'Inclut le différentiel détaillé avec les profils et hypothèses du projet actif (true par défaut).',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'focus_cost_item',
    description: 'Bascule l’atelier FinOps & Chiffrage sur une étape donnée et sélectionne éventuellement un profil TJM (profileId), un lot WBS (wbsItemId), un poste Run OPEX (runItemId) ou un risque budgétaire (riskItemId).',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'stage': <String, Object?>{
          'type': 'string',
          'description': 'Étape Coûts cible (rateCardAssumptions, buildWbs, runOpex, tcoReviewExport).',
        },
        'idOrCode': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code générique (PRF-xxx, WBS-xxx, RUN-xxx, RSK-xxx) de l’élément à sélectionner (optionnel).',
        },
        'profileId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code PRF-xxx du profil TJM à sélectionner (optionnel).',
        },
        'wbsItemId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code WBS-xxx du lot Build WBS à sélectionner (optionnel).',
        },
        'runItemId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code RUN-xxx du poste Run OPEX à sélectionner (optionnel).',
        },
        'riskItemId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code RSK-xxx du risque budgétaire à sélectionner (optionnel).',
        },
      },
    },
  ),
];

/// Exécuteurs des outils déclarés dans [_costToolDeclarations].
Map<String, VibeToolHandler> _costToolHandlers({
  required SpecForgeProject? Function() readProject,
  required Future<void> Function(SpecForgeProject updated)? onUpdateProject,
  required EnterpriseRateCard? Function()? readEnterpriseRateCard,
  required List<CostCoherenceIssue> Function(SpecForgeProject project)?
  onRunCostCoherenceAudit,
  required FocusCostItemCallback? onFocusCostItem,
}) => <String, VibeToolHandler>{
  'get_cost_overview': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final cost = project.costSpec;
    final priorityRaw = (call.arguments['priority'] as String?)?.trim() ?? '';
    final disciplineRaw =
        (call.arguments['discipline'] as String?)?.trim() ?? '';
    final categoryRaw = (call.arguments['category'] as String?)?.trim() ?? '';
    final moduleRaw = (call.arguments['moduleId'] as String?)?.trim() ?? '';

    final priorityFilter = priorityRaw.isEmpty
        ? null
        : RequirementPriority.fromJson(priorityRaw);
    final disciplineFilter = disciplineRaw.isEmpty
        ? null
        : CostDiscipline.fromJson(disciplineRaw);
    final categoryFilter = categoryRaw.isEmpty
        ? null
        : CostRunCategory.fromJson(categoryRaw);

    final filteredWbs = cost.wbsItems.where((w) {
      if (priorityFilter != null && w.priority != priorityFilter) {
        return false;
      }
      if (disciplineFilter != null && w.discipline != disciplineFilter) {
        return false;
      }
      if (moduleRaw.isNotEmpty && w.moduleId != moduleRaw) {
        return false;
      }
      return true;
    }).toList();

    final filteredRuns = cost.runItems.where((r) {
      if (categoryFilter != null && r.category != categoryFilter) {
        return false;
      }
      return true;
    }).toList();

    final issues = onRunCostCoherenceAudit != null
        ? onRunCostCoherenceAudit(project)
        : CostCoherenceAnalyzer.analyze(project);
    final summary = SpecForgeToolRegistry.buildCostSummaryJson(cost);
    final uncovered = CostAutoSeeder.findUncoveredArtifacts(project);
    final isWholeProjectView =
        project.totalFeatureCount > 1 &&
        identical(project.costSpec, project.projectCostSpec);
    final mutualization = isWholeProjectView
        ? CostProjectAggregator.buildMutualizationReport(project)
              .toAiJson(project)
        : null;

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'costScopeMode': isWholeProjectView
            ? CostWorkspaceScopeMode.wholeProject.name
            : CostWorkspaceScopeMode.activeFeature.name,
        'mutualization': ?mutualization,
        'currentCostStage': cost.currentStage.name,
        'currency': cost.currency.code,
        'hoursPerDay': cost.hoursPerDay,
        'deliveryMode': cost.deliveryMode.name,
        'targetUsersCount': cost.targetUsersCount,
        'profileCount': cost.profiles.length,
        'wbsItemCount': filteredWbs.length,
        'totalWbsItemCount': cost.wbsItems.length,
        'runItemCount': filteredRuns.length,
        'totalRunItemCount': cost.runItems.length,
        'riskItemCount': cost.riskItems.length,
        'coherenceIssueCount': issues.length,
        'summary': summary,
        'uncoveredArtifacts': uncovered.toJson(),
        'transverseRatios': cost.transverseRatios.toJson(),
        'aiProductivity': cost.aiProductivity.toJson(),
        if (cost.assumptionsNotes.isNotEmpty)
          'assumptionsNotes': cost.assumptionsNotes,
        'profiles': [
          for (final p in cost.profiles)
            <String, Object?>{
              'id': p.id,
              'code': p.code,
              'name': p.name,
              'seniority': p.seniority,
              'discipline': p.discipline.name,
              'internalDailyRate': p.internalDailyRate,
              'externalDailyRate': p.externalDailyRate,
              'effectiveDailyRate': _round2(
                p.effectiveDailyRate(cost.deliveryMode),
              ),
            },
        ],
        'wbsItems': [
          for (final w in filteredWbs)
            <String, Object?>{
              'id': w.id,
              'code': w.code,
              'title': w.title,
              'discipline': w.discipline.name,
              'priority': w.priority.name,
              'profileId': w.profileId,
              'tshirtSize': w.tshirtSize.name,
              'expectedDays': _round2(w.expectedDays),
              'aiEligible': w.aiEligible,
              if (w.origin.isNotEmpty) 'origin': w.origin,
              if (w.moduleId.isNotEmpty) 'moduleId': w.moduleId,
              if (w.requirementIds.isNotEmpty)
                'requirementIds': w.requirementIds,
              if (w.businessObjectIds.isNotEmpty)
                'businessObjectIds': w.businessObjectIds,
              if (w.uxScreenIds.isNotEmpty) 'uxScreenIds': w.uxScreenIds,
              if (w.qaFeatureIds.isNotEmpty) 'qaFeatureIds': w.qaFeatureIds,
              if (w.tddSuiteIds.isNotEmpty) 'tddSuiteIds': w.tddSuiteIds,
              if (w.impactFindingIds.isNotEmpty)
                'impactFindingIds': w.impactFindingIds,
              if (w.featureIds.isNotEmpty) 'featureIds': w.featureIds,
              if (w.isSharedCore) 'isSharedCore': w.isSharedCore,
            },
        ],
        'runItems': [
          for (final r in filteredRuns)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'name': r.name,
              'category': r.category.name,
              'environment': r.environment.name,
              'billingCycle': r.billingCycle.name,
              'monthlyCost': _round2(r.monthlyCost),
              'yearlyCost': _round2(r.yearlyCost),
              'annualGrowthPct': r.annualGrowthPct,
              'enabled': r.enabled,
            },
        ],
        'riskItems': [
          for (final r in cost.riskItems)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'title': r.title,
              'probabilityPct': r.probabilityPct,
              'expectedDays': _round2(r.expectedDays),
              'expectedFixedCost': _round2(r.expectedFixedCost),
              'profileId': r.profileId,
              if (r.linkedHotspotId.isNotEmpty)
                'linkedHotspotId': r.linkedHotspotId,
            },
        ],
        'coherenceIssues': [for (final i in issues) i.toJson()],
      },
    );
  },
  'inspect_cost_item': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final cost = project.costSpec;

    String readArg(List<String> keys) {
      for (final key in keys) {
        final v = call.arguments[key];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    final needle = readArg(const <String>[
      'idOrCode',
      'wbsItemId',
      'runItemId',
      'riskItemId',
      'profileId',
      'target',
      'id',
      'code',
      'name',
      'title',
    ]);

    if (needle.isEmpty) {
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'currency': cost.currency.code,
          'profileCount': cost.profiles.length,
          'wbsItemCount': cost.wbsItems.length,
          'runItemCount': cost.runItems.length,
          'riskItemCount': cost.riskItems.length,
          'profiles': [
            for (final p in cost.profiles)
              <String, Object?>{
                'id': p.id,
                'code': p.code,
                'name': p.name,
                'discipline': p.discipline.name,
              },
          ],
          'wbsItems': [
            for (final w in cost.wbsItems)
              <String, Object?>{
                'id': w.id,
                'code': w.code,
                'title': w.title,
                'priority': w.priority.name,
              },
          ],
          'runItems': [
            for (final r in cost.runItems)
              <String, Object?>{
                'id': r.id,
                'code': r.code,
                'name': r.name,
                'category': r.category.name,
              },
          ],
          'riskItems': [
            for (final r in cost.riskItems)
              <String, Object?>{'id': r.id, 'code': r.code, 'title': r.title},
          ],
        },
      );
    }

    final kindHint =
        (call.arguments['kind'] as String?)?.trim().toLowerCase() ?? '';
    final preferProfile =
        kindHint == 'profile' ||
        kindHint == 'rate' ||
        (call.arguments['profileId'] is String &&
            (call.arguments['profileId'] as String).trim().isNotEmpty);
    final preferWbs =
        kindHint == 'wbs' ||
        kindHint == 'wbsitem' ||
        kindHint == 'build' ||
        (call.arguments['wbsItemId'] is String &&
            (call.arguments['wbsItemId'] as String).trim().isNotEmpty);
    final preferRun =
        kindHint == 'run' ||
        kindHint == 'runitem' ||
        kindHint == 'opex' ||
        (call.arguments['runItemId'] is String &&
            (call.arguments['runItemId'] as String).trim().isNotEmpty);
    final preferRisk =
        kindHint == 'risk' ||
        kindHint == 'riskitem' ||
        (call.arguments['riskItemId'] is String &&
            (call.arguments['riskItemId'] as String).trim().isNotEmpty);

    VibeToolResult? tryWbs() {
      final wbs = cost.findWbsItem(needle);
      if (wbs == null) return null;
      final profile =
          cost.findProfile(wbs.profileId) ??
          cost.resolveProfileForDiscipline(wbs.discipline);
      final dailyRate = profile.effectiveDailyRate(cost.deliveryMode);
      final gainPct = (cost.aiProductivity.enabled && wbs.aiEligible)
          ? cost.aiProductivity.gainPctFor(wbs.discipline)
          : 0.0;
      final aiExpectedDays = wbs.expectedDays * (1.0 - gainPct / 100.0);
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'kind': 'wbs',
          'currency': cost.currency.code,
          'wbsItem': wbs.toJson(),
          'computed': <String, Object?>{
            'profileName': profile.name,
            'effectiveDailyRate': _round2(dailyRate),
            'expectedDays': _round2(wbs.expectedDays),
            'stdDevDays': _round2(wbs.stdDevDays),
            'classicExpectedCost': _round2(wbs.expectedDays * dailyRate),
            'aiGainPct': gainPct,
            'aiExpectedDays': _round2(aiExpectedDays),
            'aiExpectedCost': _round2(aiExpectedDays * dailyRate),
          },
        },
      );
    }

    VibeToolResult? tryRun() {
      final run = cost.findRunItem(needle);
      if (run == null) return null;
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'kind': 'run',
          'currency': cost.currency.code,
          'runItem': run.toJson(),
          'computed': <String, Object?>{
            'monthlyCostYear1': _round2(run.monthlyCost),
            'yearlyCostYear1': _round2(run.yearlyCostForYear(1)),
            'yearlyCostYear2': _round2(run.yearlyCostForYear(2)),
            'yearlyCostYear3': _round2(run.yearlyCostForYear(3)),
            'cumulative3Years': _round2(
              run.yearlyCostForYear(1) +
                  run.yearlyCostForYear(2) +
                  run.yearlyCostForYear(3),
            ),
            'cumulative5Years': _round2(
              run.yearlyCostForYear(1) +
                  run.yearlyCostForYear(2) +
                  run.yearlyCostForYear(3) +
                  run.yearlyCostForYear(4) +
                  run.yearlyCostForYear(5),
            ),
          },
        },
      );
    }

    VibeToolResult? tryRisk() {
      final risk = cost.findRiskItem(needle);
      if (risk == null) return null;
      final profile =
          cost.findProfile(risk.profileId) ??
          cost.resolveProfileForDiscipline(CostDiscipline.backend);
      final dailyRate = profile.effectiveDailyRate(cost.deliveryMode);
      final emvCost = risk.expectedDays * dailyRate + risk.expectedFixedCost;
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'kind': 'risk',
          'currency': cost.currency.code,
          'riskItem': risk.toJson(),
          'computed': <String, Object?>{
            'profileName': profile.name,
            'effectiveDailyRate': _round2(dailyRate),
            'expectedDays': _round2(risk.expectedDays),
            'expectedFixedCost': _round2(risk.expectedFixedCost),
            'emvTotalCost': _round2(emvCost),
          },
        },
      );
    }

    VibeToolResult? tryProfile() {
      final profile = cost.findProfile(needle);
      if (profile == null) return null;
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'kind': 'profile',
          'currency': cost.currency.code,
          'profile': profile.toJson(),
          'effectiveDailyRate': _round2(
            profile.effectiveDailyRate(cost.deliveryMode),
          ),
        },
      );
    }

    final resolvers = <VibeToolResult? Function()>[
      if (preferWbs) tryWbs,
      if (preferRun) tryRun,
      if (preferRisk) tryRisk,
      if (preferProfile) tryProfile,
      tryWbs,
      tryRun,
      tryRisk,
      tryProfile,
    ];

    for (final resolve in resolvers) {
      final found = resolve();
      if (found != null) return found;
    }

    return VibeToolResult.error(
      callId: call.id,
      name: call.name,
      message: 'Élément FinOps introuvable : $needle',
    );
  },
  'run_cost_coherence_audit': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final allIssues = onRunCostCoherenceAudit != null
        ? onRunCostCoherenceAudit(project)
        : CostCoherenceAnalyzer.analyze(project);
    final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
    final stageFilter = stageRaw.isEmpty
        ? null
        : CostForgeStage.fromJson(stageRaw);
    final issues = stageFilter == null
        ? allIssues
        : allIssues.where((i) => i.stage == stageFilter).toList();
    final errorCount = issues
        .where((i) => i.severity == CoherenceSeverity.error)
        .length;
    final warningCount = issues
        .where((i) => i.severity == CoherenceSeverity.warning)
        .length;
    final infoCount = issues
        .where((i) => i.severity == CoherenceSeverity.info)
        .length;
    final uncovered = CostAutoSeeder.findUncoveredArtifacts(project);
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        if (stageFilter != null) 'stageFilter': stageFilter.name,
        'issueCount': issues.length,
        'errorCount': errorCount,
        'warningCount': warningCount,
        'infoCount': infoCount,
        'issues': [for (final i in issues) i.toJson()],
        'uncoveredArtifacts': uncovered.toJson(),
      },
    );
  },
  'seed_cost_from_project': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final dryRun = call.arguments['dryRun'] == true;
    final applyRateCard = call.arguments['applyEnterpriseRateCard'] == true;
    final enterpriseCard =
        readEnterpriseRateCard?.call() ?? EnterpriseRateCard.defaults;

    var workingProject = project;
    if (applyRateCard) {
      workingProject = workingProject.copyWith(
        costSpec: workingProject.costSpec.applyEnterpriseRateCard(
          enterpriseCard,
        ),
      );
    }

    final beforeWbsCount = workingProject.costSpec.wbsItems.length;
    final beforeRunCount = workingProject.costSpec.runItems.length;
    final beforeRiskCount = workingProject.costSpec.riskItems.length;

    final isWholeProjectView =
        project.totalFeatureCount > 1 &&
        identical(project.costSpec, project.projectCostSpec);
    final mutualReport = isWholeProjectView
        ? CostProjectAggregator.buildMutualizationReport(project)
        : null;
    final seeded = CostAutoSeeder.seedFromProject(
      workingProject,
      enterpriseRateCard: enterpriseCard,
      mutualizationReport: mutualReport,
    );
    final updatedProject = workingProject.copyWith(costSpec: seeded.spec);
    final hasSpecChanges = updatedProject.costSpec != project.costSpec;
    var applied = false;
    if (!dryRun && hasSpecChanges && onUpdateProject != null) {
      seeded.spec.validate();
      await onUpdateProject(updatedProject);
      applied = true;
    }

    final addedWbsItems = seeded.spec.wbsItems.skip(beforeWbsCount).toList();
    final addedRunItems = seeded.spec.runItems.skip(beforeRunCount).toList();
    final addedRiskItems = seeded.spec.riskItems.skip(beforeRiskCount).toList();

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'dryRun': dryRun,
        'applied': applied,
        'enterpriseRateCardApplied': applyRateCard,
        'addedWbsCount': seeded.addedWbsCount,
        'addedRunCount': seeded.addedRunCount,
        'addedRiskCount': seeded.addedRiskCount,
        'totalAdded': seeded.totalAdded,
        'addedWbsItems': [
          for (final w in addedWbsItems)
            <String, Object?>{
              'id': w.id,
              'code': w.code,
              'title': w.title,
              'discipline': w.discipline.name,
              'priority': w.priority.name,
              'tshirtSize': w.tshirtSize.name,
              'expectedDays': _round2(w.expectedDays),
            },
        ],
        'addedRunItems': [
          for (final r in addedRunItems)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'name': r.name,
              'category': r.category.name,
              'environment': r.environment.name,
              'monthlyCost': _round2(r.monthlyCost),
            },
        ],
        'addedRiskItems': [
          for (final r in addedRiskItems)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'title': r.title,
              'probabilityPct': r.probabilityPct,
              'expectedDays': _round2(r.expectedDays),
              if (r.linkedHotspotId.isNotEmpty)
                'linkedHotspotId': r.linkedHotspotId,
            },
        ],
        'summary': SpecForgeToolRegistry.buildCostSummaryJson(seeded.spec),
        'remainingUncoveredArtifacts': CostAutoSeeder.findUncoveredArtifacts(
          updatedProject,
        ).toJson(),
      },
    );
  },
  'simulate_cost_scenario': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final baselineSpec = project.costSpec;
    var simSpec = baselineSpec;
    final appliedOverrides = <String, Object?>{};

    if (call.arguments['useEnterpriseRateCard'] == true) {
      final enterpriseCard =
          readEnterpriseRateCard?.call() ?? EnterpriseRateCard.defaults;
      simSpec = simSpec.applyEnterpriseRateCard(enterpriseCard);
      appliedOverrides['useEnterpriseRateCard'] = true;
    }

    final deliveryModeRaw =
        (call.arguments['deliveryMode'] as String?)?.trim() ?? '';
    if (deliveryModeRaw.isNotEmpty) {
      final mode = CostDeliveryMode.fromJson(deliveryModeRaw);
      simSpec = simSpec.copyWith(deliveryMode: mode);
      appliedOverrides['deliveryMode'] = mode.name;
    }

    final rawRateMult = call.arguments['rateMultiplier'];
    if (rawRateMult is num && rawRateMult.isFinite) {
      final mult = rawRateMult.toDouble().clamp(0.1, 5.0);
      simSpec = simSpec.copyWith(
        profiles: [
          for (final p in simSpec.profiles)
            p.copyWith(
              internalDailyRate: _round2(p.internalDailyRate * mult),
              externalDailyRate: _round2(p.externalDailyRate * mult),
            ),
        ],
      );
      appliedOverrides['rateMultiplier'] = _round2(mult);
    }

    var nextAi = simSpec.aiProductivity;
    var aiModified = false;
    final rawAiEnabled = call.arguments['aiEnabled'];
    if (rawAiEnabled is bool) {
      nextAi = nextAi.copyWith(enabled: rawAiEnabled);
      appliedOverrides['aiEnabled'] = rawAiEnabled;
      aiModified = true;
    }
    final rawAiMult = call.arguments['aiGainMultiplier'];
    if (rawAiMult is num && rawAiMult.isFinite) {
      final mult = rawAiMult.toDouble().clamp(0.0, 2.0);
      double scaledGain(double gain) =>
          (gain * mult).clamp(0.0, AiProductivitySettings.maxGainPct);
      nextAi = nextAi.copyWith(
        backendGainPct: scaledGain(nextAi.backendGainPct),
        frontendUxGainPct: scaledGain(nextAi.frontendUxGainPct),
        dataIntegrationGainPct: scaledGain(nextAi.dataIntegrationGainPct),
        qaTestingGainPct: scaledGain(nextAi.qaTestingGainPct),
        devSecOpsGainPct: scaledGain(nextAi.devSecOpsGainPct),
        pmSpecsGainPct: scaledGain(nextAi.pmSpecsGainPct),
      );
      appliedOverrides['aiGainMultiplier'] = _round2(mult);
      aiModified = true;
    }
    if (aiModified) {
      simSpec = simSpec.copyWith(aiProductivity: nextAi);
    }

    var nextRatios = simSpec.transverseRatios;
    var ratiosModified = false;
    final rawPm = call.arguments['projectManagementPct'];
    if (rawPm is num && rawPm.isFinite) {
      final v = rawPm.toDouble().clamp(0.0, 200.0);
      nextRatios = nextRatios.copyWith(projectManagementPct: v);
      appliedOverrides['projectManagementPct'] = _round2(v);
      ratiosModified = true;
    }
    final rawArch = call.arguments['architectureDevOpsPct'];
    if (rawArch is num && rawArch.isFinite) {
      final v = rawArch.toDouble().clamp(0.0, 200.0);
      nextRatios = nextRatios.copyWith(architectureDevOpsPct: v);
      appliedOverrides['architectureDevOpsPct'] = _round2(v);
      ratiosModified = true;
    }
    final rawQa = call.arguments['transverseQaPct'];
    if (rawQa is num && rawQa.isFinite) {
      final v = rawQa.toDouble().clamp(0.0, 200.0);
      nextRatios = nextRatios.copyWith(transverseQaPct: v);
      appliedOverrides['transverseQaPct'] = _round2(v);
      ratiosModified = true;
    }
    final rawCont = call.arguments['contingencyPct'];
    if (rawCont is num && rawCont.isFinite) {
      final v = rawCont.toDouble().clamp(0.0, 200.0);
      nextRatios = nextRatios.copyWith(contingencyPct: v);
      appliedOverrides['contingencyPct'] = _round2(v);
      ratiosModified = true;
    }
    if (ratiosModified) {
      simSpec = simSpec.copyWith(transverseRatios: nextRatios);
    }

    final rawExclude = call.arguments['excludePriorities'];
    if (rawExclude is List && rawExclude.isNotEmpty) {
      final excluded = <RequirementPriority>{
        for (final entry in rawExclude)
          if (entry is String && entry.trim().isNotEmpty)
            RequirementPriority.fromJson(entry),
      };
      if (excluded.isNotEmpty) {
        simSpec = simSpec.copyWith(
          wbsItems: [
            for (final w in simSpec.wbsItems)
              if (!excluded.contains(w.priority)) w,
          ],
        );
        appliedOverrides['excludePriorities'] = [
          for (final p in excluded) p.name,
        ];
      }
    }

    final includeDisabledRuns =
        call.arguments['includeDisabledRunItems'] == true;
    final rawGrowthDelta = call.arguments['runGrowthDeltaPct'];
    final hasGrowthDelta = rawGrowthDelta is num && rawGrowthDelta.isFinite;
    if (includeDisabledRuns || hasGrowthDelta) {
      final growthDelta = hasGrowthDelta ? rawGrowthDelta.toDouble() : 0.0;
      simSpec = simSpec.copyWith(
        runItems: [
          for (final r in simSpec.runItems)
            r.copyWith(
              enabled: includeDisabledRuns ? true : r.enabled,
              annualGrowthPct: (r.annualGrowthPct + growthDelta).clamp(
                -50.0,
                500.0,
              ),
            ),
        ],
      );
      if (includeDisabledRuns) {
        appliedOverrides['includeDisabledRunItems'] = true;
      }
      if (hasGrowthDelta) {
        appliedOverrides['runGrowthDeltaPct'] = _round2(growthDelta);
      }
    }

    final baseCalc = CostCalculator.compute(baselineSpec);
    final simCalc = CostCalculator.compute(simSpec);

    Map<String, Object?> deltaMetric(double baseVal, double simVal) {
      final diff = simVal - baseVal;
      final pct = baseVal.abs() > 1e-6 ? (diff / baseVal) * 100.0 : 0.0;
      return <String, Object?>{
        'baseline': _round2(baseVal),
        'simulated': _round2(simVal),
        'delta': _round2(diff),
        'deltaPct': _round2(pct),
      };
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'currency': simSpec.currency.code,
        'appliedOverrides': appliedOverrides,
        'baseline': SpecForgeToolRegistry.buildCostSummaryJson(baselineSpec),
        'simulated': SpecForgeToolRegistry.buildCostSummaryJson(simSpec),
        'deltas': <String, Object?>{
          'mvpCost': deltaMetric(
            baseCalc.mvpLot.effectiveTotalCost,
            simCalc.mvpLot.effectiveTotalCost,
          ),
          'v1Cost': deltaMetric(
            baseCalc.v1Lot.effectiveTotalCost,
            simCalc.v1Lot.effectiveTotalCost,
          ),
          'fullBuildDays': deltaMetric(
            baseCalc.fullLot.effectiveTotalDays,
            simCalc.fullLot.effectiveTotalDays,
          ),
          'fullBuildCost': deltaMetric(
            baseCalc.fullLot.effectiveTotalCost,
            simCalc.fullLot.effectiveTotalCost,
          ),
          'fullP80Cost': deltaMetric(
            baseCalc.fullLot.effectiveP80Cost,
            simCalc.fullLot.effectiveP80Cost,
          ),
          'yearlyRunYear1': deltaMetric(
            baseCalc.yearlyRunYear1,
            simCalc.yearlyRunYear1,
          ),
          'cumulativeRun3Years': deltaMetric(
            baseCalc.cumulativeRun3Years,
            simCalc.cumulativeRun3Years,
          ),
          'riskEmvCost': deltaMetric(baseCalc.riskEmvCost, simCalc.riskEmvCost),
          'tco1Year': deltaMetric(baseCalc.tco1Year, simCalc.tco1Year),
          'tco3Years': deltaMetric(baseCalc.tco3Years, simCalc.tco3Years),
          'tco5Years': deltaMetric(baseCalc.tco5Years, simCalc.tco5Years),
        },
      },
    );
  },
  'get_enterprise_rate_card': (call) async {
    final workspaceCard = readEnterpriseRateCard?.call();
    final card = workspaceCard ?? EnterpriseRateCard.defaults;
    final compareWithProject = call.arguments['compareWithProject'] != false;
    final project = readProject();

    Map<String, Object?>? comparison;
    if (compareWithProject && project != null) {
      final cost = project.costSpec;
      final profileDiffs = <Map<String, Object?>>[];
      final missingInProject = <Map<String, Object?>>[];
      final matchedProjectIds = <String>{};

      for (final entProfile in card.profiles) {
        final projProfile =
            cost.findProfile(entProfile.id) ??
            cost.findProfile(entProfile.code);
        if (projProfile == null) {
          missingInProject.add(<String, Object?>{
            'id': entProfile.id,
            'code': entProfile.code,
            'name': entProfile.name,
            'discipline': entProfile.discipline.name,
          });
          continue;
        }
        matchedProjectIds.add(projProfile.id);
        final internalDelta =
            projProfile.internalDailyRate - entProfile.internalDailyRate;
        final externalDelta =
            projProfile.externalDailyRate - entProfile.externalDailyRate;
        if (internalDelta.abs() > 0.01 || externalDelta.abs() > 0.01) {
          profileDiffs.add(<String, Object?>{
            'id': projProfile.id,
            'code': projProfile.code,
            'name': projProfile.name,
            'projectInternalDailyRate': projProfile.internalDailyRate,
            'enterpriseInternalDailyRate': entProfile.internalDailyRate,
            'internalDelta': _round2(internalDelta),
            'projectExternalDailyRate': projProfile.externalDailyRate,
            'enterpriseExternalDailyRate': entProfile.externalDailyRate,
            'externalDelta': _round2(externalDelta),
          });
        }
      }

      final extraInProject = <Map<String, Object?>>[
        for (final p in cost.profiles)
          if (!matchedProjectIds.contains(p.id))
            <String, Object?>{
              'id': p.id,
              'code': p.code,
              'name': p.name,
              'discipline': p.discipline.name,
              'internalDailyRate': p.internalDailyRate,
              'externalDailyRate': p.externalDailyRate,
            },
      ];

      final currencyDiff = cost.currency != card.currency;
      final deliveryModeDiff = cost.deliveryMode != card.defaultDeliveryMode;
      final ratiosDiff = cost.transverseRatios != card.transverseRatios;
      final aiDiff = cost.aiProductivity != card.aiProductivity;
      comparison = <String, Object?>{
        'hasDivergence':
            currencyDiff ||
            deliveryModeDiff ||
            ratiosDiff ||
            aiDiff ||
            profileDiffs.isNotEmpty ||
            missingInProject.isNotEmpty ||
            extraInProject.isNotEmpty,
        'currencyDiff': currencyDiff
            ? <String, Object?>{
                'project': cost.currency.code,
                'enterprise': card.currency.code,
              }
            : null,
        'deliveryModeDiff': deliveryModeDiff
            ? <String, Object?>{
                'project': cost.deliveryMode.name,
                'enterprise': card.defaultDeliveryMode.name,
              }
            : null,
        'transverseRatiosDiffer': ratiosDiff,
        'aiProductivityDiffers': aiDiff,
        'profileRateDiffs': profileDiffs,
        'missingProfilesInProject': missingInProject,
        'extraProfilesInProject': extraInProject,
      };
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'source': workspaceCard != null ? 'workspace' : 'defaults',
        'rateCard': card.toJson(),
        'averageDailyRate': _round2(
          card.averageDailyRate(card.defaultDeliveryMode),
        ),
        'projectComparison': ?comparison,
      },
    );
  },
  'focus_cost_item': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final cost = project.costSpec;
    final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
    final genericRaw = (call.arguments['idOrCode'] as String?)?.trim() ?? '';
    final profileRaw = (call.arguments['profileId'] as String?)?.trim() ?? '';
    final wbsRaw = (call.arguments['wbsItemId'] as String?)?.trim() ?? '';
    final runRaw = (call.arguments['runItemId'] as String?)?.trim() ?? '';
    final riskRaw = (call.arguments['riskItemId'] as String?)?.trim() ?? '';

    CostForgeStage? resolvedStage = stageRaw.isEmpty
        ? null
        : CostForgeStage.fromJson(stageRaw);
    String? resolvedProfileId = profileRaw.isEmpty
        ? null
        : (cost.findProfile(profileRaw)?.id ?? profileRaw);
    String? resolvedWbsItemId = wbsRaw.isEmpty
        ? null
        : (cost.findWbsItem(wbsRaw)?.id ?? wbsRaw);
    String? resolvedRunItemId = runRaw.isEmpty
        ? null
        : (cost.findRunItem(runRaw)?.id ?? runRaw);
    String? resolvedRiskItemId = riskRaw.isEmpty
        ? null
        : (cost.findRiskItem(riskRaw)?.id ?? riskRaw);

    if (genericRaw.isNotEmpty) {
      final matchedWbs = cost.findWbsItem(genericRaw);
      final matchedRun = matchedWbs == null
          ? cost.findRunItem(genericRaw)
          : null;
      final matchedRisk = (matchedWbs == null && matchedRun == null)
          ? cost.findRiskItem(genericRaw)
          : null;
      final matchedProfile =
          (matchedWbs == null && matchedRun == null && matchedRisk == null)
          ? cost.findProfile(genericRaw)
          : null;
      if (matchedWbs != null) {
        resolvedWbsItemId ??= matchedWbs.id;
      } else if (matchedRun != null) {
        resolvedRunItemId ??= matchedRun.id;
      } else if (matchedRisk != null) {
        resolvedRiskItemId ??= matchedRisk.id;
      } else if (matchedProfile != null) {
        resolvedProfileId ??= matchedProfile.id;
      }
    }

    if (resolvedStage == null) {
      if (resolvedRiskItemId != null) {
        resolvedStage = CostForgeStage.tcoReviewExport;
      } else if (resolvedRunItemId != null) {
        resolvedStage = CostForgeStage.runOpex;
      } else if (resolvedWbsItemId != null) {
        resolvedStage = CostForgeStage.buildWbs;
      } else if (resolvedProfileId != null) {
        resolvedStage = CostForgeStage.rateCardAssumptions;
      }
    }

    onFocusCostItem?.call(
      stage: resolvedStage,
      profileId: resolvedProfileId,
      wbsItemId: resolvedWbsItemId,
      runItemId: resolvedRunItemId,
      riskItemId: resolvedRiskItemId,
    );

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        if (resolvedStage != null) 'stage': resolvedStage.name,
        'focusedProfileId': ?resolvedProfileId,
        'focusedWbsItemId': ?resolvedWbsItemId,
        'focusedRunItemId': ?resolvedRunItemId,
        'focusedRiskItemId': ?resolvedRiskItemId,
      },
    );
  },
};
