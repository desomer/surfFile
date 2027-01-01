part of '../spec_app_tools.dart';

/// Outils Qa : lecture, audit et navigation de l’atelier QA.
const List<VibeToolDeclaration> _qaToolDeclarations = <VibeToolDeclaration>[
  VibeToolDeclaration(
    name: 'get_qa_overview',
    description: 'Retourne un aperçu synthétique du volet QA BDD/TDD : langue Gherkin active (fr / en), jeux d’essais (FIX-xxx), features et scénarios Gherkin (BDD-xxx / SCN-xxx), et suites/cas TDD (TDD-xxx / TC-xxx) avec leur état : `existing` (déjà dans le code, voir testRef) ou `missing` (à écrire), et le dernier résultat connu (`lastRun`).',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'featureIdOrCode': <String, Object?>{
          'type': 'string',
          'description': 'Feature du projet (id, code FEAT-xxx ou nom) ; feature active si omis.',
        },
        'presence': <String, Object?>{
          'type': 'string',
          'description': 'Ne liste que les cas TDD dans cet état : "existing" ou "missing" (tests à écrire).',
        },
        'objectId': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel par identifiant ou nom technique d’objet métier cible.',
        },
        'moduleId': <String, Object?>{
          'type': 'string',
          'description':
              'Filtre optionnel par identifiant de module fonctionnel.',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'inspect_qa_artifact',
    description: 'Inspecte le détail complet d’une fixture QA (QaFixtureSpec), d’une feature ou d’un scénario Gherkin (GherkinFeatureSpec / GherkinScenarioSpec), ou d’une suite TDD (TddTestSuiteSpec) par identifiant, code (FIX-001, BDD-001, SCN-001, TDD-001) ou nom/titre.',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'featureIdOrCode': <String, Object?>{
          'type': 'string',
          'description': 'Feature du projet (id, code FEAT-xxx ou nom) ; feature active si omis.',
        },
        'idOrCode': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant, code (FIX-001, BDD-001, SCN-001, TDD-001, TC-001) ou nom/titre de l’artefact QA à inspecter.',
        },
        'fixtureId': <String, Object?>{
          'type': 'string',
          'description':
              'Alias optionnel de idOrCode pour cibler une fixture QA.',
        },
        'featureId': <String, Object?>{
          'type': 'string',
          'description':
              'Alias optionnel de idOrCode pour cibler une feature Gherkin.',
        },
        'scenarioId': <String, Object?>{
          'type': 'string',
          'description':
              'Alias optionnel de idOrCode pour cibler un scénario Gherkin.',
        },
        'tddSuiteId': <String, Object?>{
          'type': 'string',
          'description':
              'Alias optionnel de idOrCode pour cibler une suite TDD.',
        },
        'kind': <String, Object?>{
          'type': 'string',
          'description': 'Indice optionnel de type d’artefact (fixture, feature, scenario, tddSuite).',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'run_qa_coherence_audit',
    description: 'Exécute le contrôle de couverture 360° et de cohérence Métier+UX↔QA (couverture EXF/RG, variables <var> des plans de scénarios Gherkin, erreurs attendues TDD et références croisées).',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'stage': <String, Object?>{
          'type': 'string',
          'description': 'Filtre optionnel par étape QA (testFixtures, gherkinFeatures, tddSuites, qaReviewExport).',
        },
      },
    },
  ),
  VibeToolDeclaration(
    name: 'focus_qa_item',
    description: 'Bascule l’atelier QA sur une étape donnée et sélectionne éventuellement une fixture (fixtureId), une feature Gherkin (featureId), un scénario (scenarioId) et/ou une suite TDD (tddSuiteId).',
    parametersSchema: <String, Object?>{
      'type': 'object',
      'properties': <String, Object?>{
        'stage': <String, Object?>{
          'type': 'string',
          'description': 'Étape QA cible (testFixtures, gherkinFeatures, tddSuites, qaReviewExport).',
        },
        'fixtureId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code FIX-xxx de la fixture à sélectionner (optionnel).',
        },
        'featureId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code BDD-xxx de la feature Gherkin à sélectionner (optionnel).',
        },
        'scenarioId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code SCN-xxx du scénario Gherkin à sélectionner (optionnel).',
        },
        'tddSuiteId': <String, Object?>{
          'type': 'string',
          'description': 'Identifiant ou code TDD-xxx de la suite TDD à sélectionner (optionnel).',
        },
      },
    },
  ),
];

/// Exécuteurs des outils déclarés dans [_qaToolDeclarations].
Map<String, VibeToolHandler> _qaToolHandlers({
  required SpecForgeProject? Function() readProject,
  required List<QaCoherenceIssue> Function(SpecForgeProject project)?
  onRunQaCoherenceAudit,
  required FocusQaItemCallback? onFocusQaItem,
}) => <String, VibeToolHandler>{
  'get_qa_overview': (call) async {
    var project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final featureRef =
        (call.arguments['featureIdOrCode'] as String?)?.trim() ?? '';
    if (featureRef.isNotEmpty) {
      final wanted = featureRef.toLowerCase();
      final feature = project.allFeatures
          .where(
            (f) =>
                f.id.toLowerCase() == wanted ||
                f.code.trim().toLowerCase() == wanted ||
                f.name.trim().toLowerCase() == wanted,
          )
          .firstOrNull;
      if (feature == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Feature introuvable : $featureRef',
        );
      }
      project = project.copyWith(activeFeatureId: feature.id);
    }
    final qa = project.qaSpec;
    final objFilter = (call.arguments['objectId'] as String?)?.trim() ?? '';
    final resolvedObj = objFilter.isEmpty
        ? null
        : project.findBusinessObject(objFilter);
    final moduleFilter = (call.arguments['moduleId'] as String?)?.trim() ?? '';

    bool matchesObject(String candidateObjectId) {
      if (objFilter.isEmpty) return true;
      final lower = candidateObjectId.toLowerCase();
      if (lower == objFilter.toLowerCase()) return true;
      if (resolvedObj != null) {
        return lower == resolvedObj.id.toLowerCase() ||
            lower == resolvedObj.technicalName.toLowerCase() ||
            lower == resolvedObj.name.toLowerCase();
      }
      return false;
    }

    final fixtures = objFilter.isEmpty
        ? qa.fixtures
        : qa.fixtures.where((f) => matchesObject(f.businessObjectId)).toList();
    final features = moduleFilter.isEmpty
        ? qa.features
        : qa.features
              .where(
                (f) => f.moduleId.toLowerCase() == moduleFilter.toLowerCase(),
              )
              .toList();
    final presenceFilter = TddTestPresence.tryFromJson(
      call.arguments['presence'],
    );
    List<TddTestCaseSpec> casesOf(TddTestSuiteSpec suite) => [
      for (final c in suite.cases)
        if (presenceFilter == null || c.presence == presenceFilter) c,
    ];
    final suites = qa.tddSuites.where((s) {
      if (presenceFilter != null && casesOf(s).isEmpty) return false;
      if (objFilter.isNotEmpty && !matchesObject(s.targetObjectId)) {
        return false;
      }
      if (moduleFilter.isNotEmpty &&
          s.moduleId.toLowerCase() != moduleFilter.toLowerCase()) {
        return false;
      }
      return true;
    }).toList();

    final scenarioCount = features.fold<int>(
      0,
      (sum, f) => sum + f.scenarios.length,
    );
    final tddCaseCount = suites.fold<int>(
      0,
      (sum, s) => sum + casesOf(s).length,
    );
    int countPresence(TddTestPresence? presence) => suites.fold<int>(
      0,
      (sum, s) => sum + casesOf(s).where((c) => c.presence == presence).length,
    );

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'featureId': project.activeFeature.id,
        'featureCode': project.activeFeature.code,
        'currentQaStage': qa.currentStage.name,
        'gherkinLanguage': qa.gherkinLanguage.name,
        'gherkinHeader': qa.gherkinLanguage.gherkinHeader,
        'hasContent': qa.hasContent,
        'fixtureCount': fixtures.length,
        'fixtures': [
          for (final f in fixtures)
            <String, Object?>{
              'id': f.id,
              'code': f.code,
              'name': f.name,
              'kind': f.kind.name,
              'businessObjectId': f.businessObjectId,
              'personaId': f.personaId,
              'businessRuleIds': f.businessRuleIds,
              'expectedValid': f.expectedValid,
              if (f.completeness != null) 'completeness': f.completeness!.name,
              if (f.sourceRef.isNotEmpty) 'sourceRef': f.sourceRef,
            },
        ],
        'featureCount': features.length,
        'scenarioCount': scenarioCount,
        'features': [
          for (final f in features)
            <String, Object?>{
              'id': f.id,
              'code': f.code,
              'title': f.title,
              'moduleId': f.moduleId,
              'personaId': f.personaId,
              'tags': f.tags,
              'backgroundStepCount': f.backgroundSteps.length,
              'scenarioCount': f.scenarios.length,
              'scenarios': [
                for (final sc in f.scenarios)
                  <String, Object?>{
                    'id': sc.id,
                    'code': sc.code,
                    'title': sc.title,
                    'isOutline': sc.isOutline,
                    'tags': sc.tags,
                    'stepCount': sc.steps.length,
                    'lastRun': ?qa.testRuns[sc.id]?.toJson(),
                    'requirementIds': sc.requirementIds,
                    'useCaseIds': sc.useCaseIds,
                    'businessRuleIds': sc.businessRuleIds,
                    'journeyIds': sc.journeyIds,
                    'screenIds': sc.screenIds,
                    'fixtureIds': sc.fixtureIds,
                  },
              ],
            },
        ],
        'tddSuiteCount': suites.length,
        'tddCaseCount': tddCaseCount,
        'tddExistingCaseCount': countPresence(TddTestPresence.existing),
        'tddMissingCaseCount': countPresence(TddTestPresence.missing),
        'tddUnknownCaseCount': countPresence(null),
        'tddSuites': [
          for (final s in suites)
            <String, Object?>{
              'id': s.id,
              'code': s.code,
              'name': s.name,
              'layer': s.layer.name,
              'targetObjectId': s.targetObjectId,
              'moduleId': s.moduleId,
              'caseCount': casesOf(s).length,
              'cases': [
                for (final c in casesOf(s))
                  <String, Object?>{
                    'id': c.id,
                    'code': c.code,
                    'order': c.order,
                    'title': c.title,
                    'fixtureId': c.fixtureId,
                    'outcomeKind': c.outcomeKind.name,
                    if (c.presence != null) 'presence': c.presence!.name,
                    if (c.testRef.isNotEmpty) 'testRef': c.testRef,
                    'lastRun': ?qa
                        .testRuns[QaTestReportImporter.caseKey(s.id, c.id)]
                        ?.toJson(),
                    'businessRuleIds': c.businessRuleIds,
                    'requirementIds': c.requirementIds,
                    'screenIds': c.screenIds,
                  },
              ],
            },
        ],
        'coherenceIssueCount': qa.coherenceIssues.length,
      },
    );
  },
  'inspect_qa_artifact': (call) async {
    var project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final featureRef =
        (call.arguments['featureIdOrCode'] as String?)?.trim() ?? '';
    if (featureRef.isNotEmpty) {
      final wanted = featureRef.toLowerCase();
      final feature = project.allFeatures
          .where(
            (f) =>
                f.id.toLowerCase() == wanted ||
                f.code.trim().toLowerCase() == wanted ||
                f.name.trim().toLowerCase() == wanted,
          )
          .firstOrNull;
      if (feature == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Feature introuvable : $featureRef',
        );
      }
      project = project.copyWith(activeFeatureId: feature.id);
    }
    final qa = project.qaSpec;
    String readArg(List<String> keys) {
      for (final key in keys) {
        final v = call.arguments[key];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
      return '';
    }

    final needle = readArg(const <String>[
      'idOrCode',
      'fixtureId',
      'featureId',
      'scenarioId',
      'tddSuiteId',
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
          'gherkinLanguage': qa.gherkinLanguage.name,
          'fixtureCount': qa.fixtures.length,
          'featureCount': qa.features.length,
          'scenarioCount': qa.totalScenarioCount,
          'tddSuiteCount': qa.tddSuites.length,
          'tddCaseCount': qa.totalTddCaseCount,
          'fixtures': [
            for (final f in qa.fixtures)
              <String, Object?>{
                'id': f.id,
                'code': f.code,
                'name': f.name,
                'kind': f.kind.name,
              },
          ],
          'features': [
            for (final f in qa.features)
              <String, Object?>{
                'id': f.id,
                'code': f.code,
                'title': f.title,
                'scenarioCount': f.scenarios.length,
              },
          ],
          'tddSuites': [
            for (final s in qa.tddSuites)
              <String, Object?>{
                'id': s.id,
                'code': s.code,
                'name': s.name,
                'layer': s.layer.name,
                'caseCount': s.cases.length,
              },
          ],
        },
      );
    }

    final kindHint =
        (call.arguments['kind'] as String?)?.trim().toLowerCase() ?? '';
    final preferFixture =
        kindHint == 'fixture' ||
        (call.arguments['fixtureId'] is String &&
            (call.arguments['fixtureId'] as String).trim().isNotEmpty);
    final preferFeature =
        kindHint == 'feature' ||
        (call.arguments['featureId'] is String &&
            (call.arguments['featureId'] as String).trim().isNotEmpty);
    final preferScenario =
        kindHint == 'scenario' ||
        (call.arguments['scenarioId'] is String &&
            (call.arguments['scenarioId'] as String).trim().isNotEmpty);
    final preferSuite =
        kindHint == 'tddsuite' ||
        kindHint == 'tdd_suite' ||
        kindHint == 'suite' ||
        kindHint == 'tdd' ||
        (call.arguments['tddSuiteId'] is String &&
            (call.arguments['tddSuiteId'] as String).trim().isNotEmpty);

    VibeToolResult? tryFixture() {
      final fixture = qa.findFixture(needle);
      if (fixture == null) return null;
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{'kind': 'fixture', 'fixture': fixture.toJson()},
      );
    }

    VibeToolResult? tryFeature() {
      final feature = qa.findFeature(needle);
      if (feature == null) return null;
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'kind': 'feature',
          'gherkinLanguage': qa.gherkinLanguage.name,
          'feature': feature.toJson(),
        },
      );
    }

    VibeToolResult? tryScenario() {
      final matched = _findScenarioInQa(qa, needle);
      if (matched == null) return null;
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'kind': 'scenario',
          'gherkinLanguage': qa.gherkinLanguage.name,
          'feature': matched.feature.toJson(),
          'scenario': matched.scenario.toJson(),
        },
      );
    }

    VibeToolResult? tryTddSuite() {
      final suite = qa.findTddSuite(needle);
      if (suite != null) {
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'kind': 'tddSuite',
            'tddSuite': suite.toJson(),
          },
        );
      }
      final matchedCase = _findTddCaseInQa(qa, needle);
      if (matchedCase != null) {
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'kind': 'tddSuite',
            'tddSuite': matchedCase.suite.toJson(),
            'matchedCase': matchedCase.testCase.toJson(),
          },
        );
      }
      return null;
    }

    final resolvers = <VibeToolResult? Function()>[
      if (preferFixture) tryFixture,
      if (preferFeature) tryFeature,
      if (preferScenario) tryScenario,
      if (preferSuite) tryTddSuite,
      tryFixture,
      tryFeature,
      tryScenario,
      tryTddSuite,
    ];

    for (final resolve in resolvers) {
      final found = resolve();
      if (found != null) return found;
    }

    return VibeToolResult.error(
      callId: call.id,
      name: call.name,
      message: 'Artefact QA introuvable : $needle',
    );
  },
  'run_qa_coherence_audit': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final allIssues = onRunQaCoherenceAudit != null
        ? onRunQaCoherenceAudit(project)
        : project.qaSpec.coherenceIssues;
    final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
    final stageFilter = stageRaw.isEmpty
        ? null
        : QaForgeStage.fromJson(stageRaw);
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
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'issueCount': issues.length,
        'errorCount': errorCount,
        'warningCount': warningCount,
        'infoCount': infoCount,
        'issues': [for (final i in issues) i.toJson()],
      },
    );
  },
  'focus_qa_item': (call) async {
    final project = readProject();
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet actif.',
      );
    }
    final qa = project.qaSpec;
    final stageRaw = (call.arguments['stage'] as String?)?.trim() ?? '';
    final fixtureRaw = (call.arguments['fixtureId'] as String?)?.trim() ?? '';
    final featureRaw = (call.arguments['featureId'] as String?)?.trim() ?? '';
    final scenarioRaw = (call.arguments['scenarioId'] as String?)?.trim() ?? '';
    final tddSuiteRaw = (call.arguments['tddSuiteId'] as String?)?.trim() ?? '';

    QaForgeStage? resolvedStage = stageRaw.isEmpty
        ? null
        : QaForgeStage.fromJson(stageRaw);
    final resolvedFixtureId = fixtureRaw.isEmpty
        ? null
        : (qa.findFixture(fixtureRaw)?.id ?? fixtureRaw);
    var resolvedFeatureId = featureRaw.isEmpty
        ? null
        : (qa.findFeature(featureRaw)?.id ?? featureRaw);

    String? resolvedScenarioId;
    if (scenarioRaw.isNotEmpty) {
      final matched = _findScenarioInQa(qa, scenarioRaw);
      if (matched != null) {
        resolvedScenarioId = matched.scenario.id;
        resolvedFeatureId ??= matched.feature.id;
      } else {
        resolvedScenarioId = scenarioRaw;
      }
    }

    final resolvedTddSuiteId = tddSuiteRaw.isEmpty
        ? null
        : (qa.findTddSuite(tddSuiteRaw)?.id ??
              _findTddCaseInQa(qa, tddSuiteRaw)?.suite.id ??
              tddSuiteRaw);

    if (resolvedStage == null) {
      if (resolvedTddSuiteId != null) {
        resolvedStage = QaForgeStage.tddSuites;
      } else if (resolvedFeatureId != null || resolvedScenarioId != null) {
        resolvedStage = QaForgeStage.gherkinFeatures;
      } else if (resolvedFixtureId != null) {
        resolvedStage = QaForgeStage.testFixtures;
      }
    }

    onFocusQaItem?.call(
      stage: resolvedStage,
      fixtureId: resolvedFixtureId,
      featureId: resolvedFeatureId,
      scenarioId: resolvedScenarioId,
      tddSuiteId: resolvedTddSuiteId,
    );

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        if (resolvedStage != null) 'stage': resolvedStage.name,
        'focusedFixtureId': ?resolvedFixtureId,
        'focusedFeatureId': ?resolvedFeatureId,
        'focusedScenarioId': ?resolvedScenarioId,
        'focusedTddSuiteId': ?resolvedTddSuiteId,
      },
    );
  },
};

({GherkinFeatureSpec feature, GherkinScenarioSpec scenario})? _findScenarioInQa(
  QaForgeSpec qa,
  String idOrCodeOrTitle,
) {
  final needle = idOrCodeOrTitle.trim().toLowerCase();
  if (needle.isEmpty) return null;
  for (final feature in qa.features) {
    for (final sc in feature.scenarios) {
      if (sc.id.toLowerCase() == needle ||
          (sc.code.isNotEmpty && sc.code.toLowerCase() == needle)) {
        return (feature: feature, scenario: sc);
      }
    }
  }
  for (final feature in qa.features) {
    for (final sc in feature.scenarios) {
      if (sc.title.toLowerCase() == needle) {
        return (feature: feature, scenario: sc);
      }
    }
  }
  return null;
}

({TddTestSuiteSpec suite, TddTestCaseSpec testCase})? _findTddCaseInQa(
  QaForgeSpec qa,
  String idOrCodeOrTitle,
) {
  final needle = idOrCodeOrTitle.trim().toLowerCase();
  if (needle.isEmpty) return null;
  for (final suite in qa.tddSuites) {
    for (final c in suite.cases) {
      if (c.id.toLowerCase() == needle ||
          (c.code.isNotEmpty && c.code.toLowerCase() == needle)) {
        return (suite: suite, testCase: c);
      }
    }
  }
  for (final suite in qa.tddSuites) {
    for (final c in suite.cases) {
      if (c.title.toLowerCase() == needle) {
        return (suite: suite, testCase: c);
      }
    }
  }
  return null;
}
