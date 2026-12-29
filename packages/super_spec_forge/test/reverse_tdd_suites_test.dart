import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

const _bddPath = 'bdd/gestion-commandes.bdd.json';

/// Les fichiers d'exemple donnés à l'auditeur dans les consignes.
Map<String, String> _promptExampleFiles() {
  final prompt = buildReverseEngineeringPrompt();
  String example(String name) {
    final start = '<!-- EXAMPLE:$name -->';
    final from = prompt.indexOf(start) + start.length;
    final block = prompt.substring(
      from,
      prompt.indexOf('<!-- END_EXAMPLE:$name -->'),
    );
    return block.substring(block.indexOf('{'), block.lastIndexOf('}') + 1);
  }

  return {
    'index.json': example('index.json'),
    'bounded-contexts/gestion-commandes.json': example('bounded-context.json'),
    'bdd/glossary.json': example('bdd-glossary.json'),
    'bdd/step-catalog.json': example('bdd-step-catalog.json'),
    _bddPath: example('bdd-context.json'),
  };
}

ReverseSpecBundle _bundle([void Function(List<Map<String, Object?>>)? edit]) {
  final files = _promptExampleFiles();
  final bdd = jsonDecode(files[_bddPath]!) as Map<String, Object?>;
  edit?.call((bdd['tddSuites']! as List).cast<Map<String, Object?>>());
  files[_bddPath] = jsonEncode(bdd);
  return ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
}

List<Map<String, Object?>> _cases(Map<String, Object?> suite) =>
    (suite['cases']! as List).cast<Map<String, Object?>>();

ReverseSpecImportResult _import(
  ReverseSpecBundle bundle, {
  SpecForgeProject? into,
  bool tdd = true,
}) => ReverseSpecProjectImporter.buildProject(
  bundle: bundle,
  plan: ReverseSpecProjectImporter.buildDefaultPlan(
    bundle,
    selectedBoundedContextIds: {for (final bc in bundle.boundedContexts) bc.id},
  ),
  options: ReverseSpecImportOptions(
    createNewProject: into == null,
    importTddSuites: tdd,
  ),
  existingProject: into,
);

List<ReverseSpecValidationIssue> _tddIssues(
  ReverseSpecBundle bundle, {
  bool errors = false,
}) {
  final report = ReverseSpecBundleValidator.validate(
    bundle,
    selectedBoundedContextIds: {for (final bc in bundle.boundedContexts) bc.id},
  );
  return [
    for (final issue in errors ? report.errors : report.warnings)
      if (issue.path.contains('tdd')) issue,
  ];
}

SpecFeatureSpec _featureWithSuites(SpecForgeProject project) =>
    project.allFeatures.firstWhere((f) => f.qaSpec.tddSuites.isNotEmpty);

void main() {
  test('l’exemple des consignes s’importe en suites TDD reliées', () {
    final bundle = _bundle();
    expect(_tddIssues(bundle, errors: true), isEmpty);
    final result = _import(bundle);
    expect(result.stats.tddExistingCasesCount, 1);
    expect(result.stats.tddMissingCasesCount, 1);

    final feature = _featureWithSuites(result.project);
    final suite = feature.qaSpec.tddSuites.single;
    expect(suite.code, 'TDD-001');
    expect(suite.layer, TddTargetLayer.stateMachine);
    expect(
      feature.businessObjects.map((o) => o.id),
      contains(suite.targetObjectId),
    );
    final [existing, missing] = suite.cases;
    expect(existing.presence, TddTestPresence.existing);
    expect(
      existing.testRef,
      'test/orders/submit_order_test.dart (soumet une commande brouillon)',
    );
    expect(missing.presence, TddTestPresence.missing);
    expect(missing.testRef, isEmpty);
    expect(missing.outcomeKind, TddExpectedOutcomeKind.rejectsWithError);
    expect(
      feature.businessRules.map((r) => r.code),
      containsAll([...existing.businessRuleIds, ...missing.businessRuleIds]),
    );
    expect(
      feature.cahierDesCharges.functionalRequirements.map((r) => r.code),
      containsAll([...existing.requirementIds, ...missing.requirementIds]),
    );
    expect(existing.requirementIds, hasLength(1));
    expect(
      feature.qaSpec.stageStateFor(QaForgeStage.tddSuites).status,
      SpecStageStatus.inProgress,
    );
    expect(
      feature.reverseSpecModeration
          .entryFor(ReverseSpecArtifactKind.tddSuite, suite.id)
          ?.status,
      ReverseSpecModerationStatus.pendingReview,
    );
    expect(
      SpecForgeProject.fromJson(result.project.toJson()).allFeatures
          .expand((f) => f.qaSpec.tddSuites)
          .single,
      suite,
    );
  });

  test('l’option importTddSuites désactive l’import', () {
    final result = _import(_bundle(), tdd: false);
    expect(
      result.project.allFeatures.expand((f) => f.qaSpec.tddSuites),
      isEmpty,
    );
  });

  test('le réimport est stable, suit la présence et garde les saisies', () {
    final first = _import(_bundle()).project;
    final again = _import(_bundle(), into: first);
    expect(
      _featureWithSuites(again.project).qaSpec,
      _featureWithSuites(first).qaSpec,
    );
    expect(again.stats.keptDifferences, isEmpty);

    final feature = _featureWithSuites(first);
    final suite = feature.qaSpec.tddSuites.single;
    final edited = first.copyWith(
      initiatives: [
        for (final initiative in first.initiatives)
          initiative.copyWith(
            features: [
              for (final f in initiative.features)
                f.id != feature.id
                    ? f
                    : f.copyWith(
                        qaSpec: f.qaSpec.copyWith(
                          tddSuites: [
                            suite.copyWith(
                              cases: [
                                suite.cases.first,
                                suite.cases.last.copyWith(arrange: 'Ma saisie'),
                              ],
                            ),
                          ],
                        ),
                      ),
            ],
          ),
      ],
    );
    final updated = _import(
      _bundle((suites) {
        final cases = _cases(suites.single);
        cases.last
          ..['status'] = 'existing'
          ..['evidenceIds'] = ['ev-order-submit-test'];
        (suites.single['cases']! as List).add({
          ...cases.first,
          'id': 'tc-new',
          'title': 'Nouveau cas',
          'status': 'missing',
        });
      }),
      into: edited,
    );
    final cases = _featureWithSuites(
      updated.project,
    ).qaSpec.tddSuites.single.cases;
    expect(cases.map((c) => c.code), ['TC-001', 'TC-002', 'TC-003']);
    expect(cases.map((c) => c.order), [1, 2, 3]);
    expect(cases[1].arrange, 'Ma saisie');
    expect(cases[1].presence, TddTestPresence.existing);
    expect(cases[1].testRef, isNotEmpty);
    expect(
      updated.stats.keptDifferences.map((d) => d.field),
      contains(endsWith('.arrange')),
    );
  });

  test('la validation signale liens cassés, fausse preuve et règle oubliée', () {
    final broken = _bundle((suites) {
      _cases(suites.single).first['businessRuleIds'] = ['rg-inconnue'];
      suites.add({
        'id': 'tdd-orpheline',
        'name': 'Orpheline',
        'cases': <Object?>[],
      });
    });
    expect(
      _tddIssues(broken, errors: true).map((i) => i.message).join('\n'),
      allOf(contains('rg-inconnue'), contains('ne serait pas importée')),
    );

    final unproven = _bundle((suites) {
      final cases = _cases(suites.single);
      cases.first['evidenceIds'] = ['ev-order-submit'];
      cases.last['businessRuleIds'] = <String>[];
      cases.first['businessRuleIds'] = <String>[];
    });
    expect(
      _tddIssues(unproven).map((i) => i.message).join('\n'),
      allOf(contains('sans preuve'), contains('sans cas TDD')),
    );
  });

  test('un audit antérieur sans suites reste valide et muet', () {
    final bundle = _bundle((suites) => suites.clear());
    expect(_tddIssues(bundle), isEmpty);
    expect(_tddIssues(bundle, errors: true), isEmpty);
    expect(_import(bundle).stats.tddMissingCasesCount, 0);
  });

  test('l’assistant QA conserve la présence d’un test qu’il modifie', () {
    final project = _import(_bundle()).project;
    final feature = _featureWithSuites(project);
    final active = project.selectFeature(feature.id);
    final suite = active.qaSpec.tddSuites.single;
    final patched = QaPatchApplier.apply(
      active,
      qaPatch: {
        'tddSuites': [
          {
            'id': suite.id,
            'cases': [
              {'id': suite.cases.first.id, 'act': 'Nouvelle action'},
            ],
          },
        ],
      },
    ).project.qaSpec.tddSuites.single.cases.first;
    expect(patched.act, 'Nouvelle action');
    expect(patched.presence, TddTestPresence.existing);
    expect(patched.testRef, suite.cases.first.testRef);
  });

  test('un réimport ne rouvre que les étapes validées où il change un élément', () {
    final bundle = _bundle();
    final first = _import(bundle).project;
    final feature = _featureWithSuites(first);
    SpecForgeProject withFeature(SpecFeatureSpec next) => first.copyWith(
      initiatives: [
        for (final init in first.initiatives)
          init.copyWith(
            features: [
              for (final f in init.features) f.id == next.id ? next : f,
            ],
          ),
      ],
    );
    final validated = feature.copyWith(
      stageStates: {
        for (final stage in SpecFeatureSpec.featureScopedStages)
          stage: feature
              .stageStateFor(stage)
              .copyWith(status: SpecStageStatus.validated),
      },
      qaSpec: feature.qaSpec.copyWith(
        stageStates: {
          for (final stage in QaForgeStage.values)
            stage: feature.qaSpec
                .stageStateFor(stage)
                .copyWith(status: SpecStageStatus.validated),
        },
      ),
    );
    Set<Object> reopened(SpecFeatureSpec start) {
      final next = _import(
        bundle,
        into: withFeature(start),
      ).project.featureById(start.id)!;
      return {
        for (final stage in SpecFeatureSpec.featureScopedStages)
          if (next.stageStateFor(stage).status != SpecStageStatus.validated)
            stage,
        for (final stage in QaForgeStage.values)
          if (next.qaSpec.stageStateFor(stage).status !=
              SpecStageStatus.validated)
            stage,
      };
    }

    expect(reopened(validated), isEmpty);
    expect(validated.businessRules, isNotEmpty);
    expect(
      reopened(
        validated.copyWith(
          businessRules: const [],
          qaSpec: validated.qaSpec.copyWith(tddSuites: const []),
        ),
      ),
      {SpecForgeStage.businessRules, QaForgeStage.tddSuites},
    );
  });
}
