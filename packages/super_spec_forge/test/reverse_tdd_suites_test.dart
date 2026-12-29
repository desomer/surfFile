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

  group('Jeux d’essai', () {
    ReverseSpecBundle withBdd(void Function(Map<String, Object?> bdd) edit) {
      final files = _promptExampleFiles();
      final bdd = jsonDecode(files[_bddPath]!) as Map<String, Object?>;
      edit(bdd);
      files[_bddPath] = jsonEncode(bdd);
      return ReverseSpecBundleLoader.loadFromInMemoryFiles(files);
    }

    Map<String, Object?> firstFixture(Map<String, Object?> bdd) =>
        (bdd['fixtures']! as List).first as Map<String, Object?>;
    List<String> issues(ReverseSpecBundle bundle, {bool errors = false}) {
      final report = ReverseSpecBundleValidator.validate(
        bundle,
        selectedBoundedContextIds: {
          for (final bc in bundle.boundedContexts) bc.id,
        },
      );
      return [
        for (final issue in errors ? report.errors : report.warnings)
          if (issue.path.contains('fix-')) issue.message,
      ];
    }

    List<QaFixtureSpec> fixturesOf(SpecForgeProject project) => [
      for (final f in project.allFeatures) ...f.qaSpec.fixtures,
    ];

    test('les données du dépôt deviennent un jeu complet et sourcé', () {
      final bundle = _bundle();
      expect(issues(bundle), isEmpty);
      expect(issues(bundle, errors: true), isEmpty);
      final project = _import(bundle).project;
      final audited = fixturesOf(project)
          .where((f) => f.completeness == QaFixtureCompleteness.complete)
          .single;
      expect(audited.code, 'FIX-001');
      expect(audited.payload['orderId'], 'CMD-2024-001');
      expect(
        audited.sourceRef,
        'test/orders/submit_order_test.dart (soumet une commande brouillon)',
      );
      expect(
        project.allFeatures
            .expand((f) => f.businessObjects)
            .map((o) => o.id),
        contains(audited.businessObjectId),
      );
      expect(QaFixtureSpec.fromJson(audited.toJson()), audited);
      final others = fixturesOf(project).where((f) => f != audited);
      expect(others, isNotEmpty);
      expect(
        others.map((f) => f.completeness),
        everyElement(QaFixtureCompleteness.partial),
      );
      expect(
        fixturesOf(project).map((f) => f.code).toSet(),
        hasLength(fixturesOf(project).length),
      );
      expect(_import(bundle, into: project).project.allFeatures, project.allFeatures);
    });

    test('signale un faux jeu complet, un secret et un jeu perdu', () {
      final bundle = withBdd((bdd) {
        final fixture = firstFixture(bdd);
        fixture['payload'] = {
          'orderId': 'CMD-2024-001',
          'auth': {'apiKey': 'abc123'},
        };
        fixture['featureIds'] = <String>[];
        fixture['businessRuleIds'] = <String>[];
        fixture['id'] = 'fix-perdu';
      });
      expect(
        issues(bundle),
        containsAll([
          contains('auth.apiKey'),
          allOf(contains('`ownerId`'), contains('`status`')),
        ]),
      );
      expect(issues(bundle, errors: true), [contains('ne serait pas importé')]);
    });

    SpecForgeProject mapQa(
      SpecForgeProject project,
      QaForgeSpec Function(QaForgeSpec) edit,
    ) => project.copyWith(
      initiatives: [
        for (final init in project.initiatives)
          init.copyWith(
            features: [
              for (final f in init.features) f.copyWith(qaSpec: edit(f.qaSpec)),
            ],
          ),
      ],
    );
    Map<String, List<String>> scenarioLinks(SpecForgeProject project) => {
      for (final f in project.allFeatures)
        for (final g in f.qaSpec.features)
          for (final s in g.scenarios)
            s.title: [
              for (final id in s.fixtureIds)
                f.qaSpec.findFixture(id)?.completeness?.name ?? '?$id',
            ],
    };
    QaForgeSpec withLinks(
      QaForgeSpec qa,
      List<String> Function(GherkinScenarioSpec) links,
    ) => qa.copyWith(
      features: [
        for (final g in qa.features)
          g.copyWith(
            scenarios: [
              for (final s in g.scenarios) s.copyWith(fixtureIds: links(s)),
            ],
          ),
      ],
    );

    test('chaque scénario et cas TDD désigne son jeu, même importé avant', () {
      final bundle = _bundle();
      final project = _import(bundle).project;
      final links = scenarioLinks(project);
      expect(links.values, contains(equals(['complete', 'partial'])));
      expect(links.values, contains(equals(['partial'])));
      final qa = project.allFeatures
          .map((f) => f.qaSpec)
          .firstWhere((q) => q.tddSuites.isNotEmpty);
      expect(
        [
          for (final c in qa.tddSuites.first.cases)
            qa.findFixture(c.fixtureId)?.code,
        ],
        ['FIX-001', null],
      );

      // Projet importé avant les liens.
      final bare = mapQa(
        project,
        (qa) => withLinks(qa, (_) => const []).copyWith(
          tddSuites: [
            for (final s in qa.tddSuites)
              s.copyWith(
                cases: [for (final c in s.cases) c.copyWith(fixtureId: '')],
              ),
          ],
        ),
      );
      expect(
        _import(bundle, into: bare).project.allFeatures,
        project.allFeatures,
      );

      // Seul le jeu partiel était lié : le jeu complet passe devant.
      final partialOnly = mapQa(
        project,
        (qa) => withLinks(
          qa,
          (s) => [
            for (final id in s.fixtureIds)
              if (qa.findFixture(id)!.completeness ==
                  QaFixtureCompleteness.partial)
                id,
          ],
        ),
      );
      expect(
        scenarioLinks(_import(bundle, into: partialOnly).project),
        links,
      );
    });

    test('un choix du projet est gardé, un jeu renommé reste relié', () {
      final bundle = _bundle();
      final project = _import(bundle).project;
      final chosen = mapQa(
        project,
        (qa) => withLinks(
          qa.copyWith(
            fixtures: [
              ...qa.fixtures,
              QaFixtureSpec(id: 'mien', code: 'FIX-900', name: 'Mon jeu'),
            ],
          ),
          (_) => const ['FIX-900'],
        ),
      );
      final kept = _import(bundle, into: chosen).project;
      expect([
        for (final f in kept.allFeatures)
          for (final g in f.qaSpec.features)
            for (final s in g.scenarios) ...s.fixtureIds,
      ], everyElement('FIX-900'));

      // Même jeu sous un autre identifiant dans le projet.
      final renumbered = mapQa(
        project,
        (qa) => withLinks(
          qa.copyWith(
            fixtures: [
              for (final f in qa.fixtures) f.copyWith(id: 'ancien_${f.id}'),
            ],
          ),
          (_) => const [],
        ),
      );
      final relinked = _import(bundle, into: renumbered).project;
      expect(scenarioLinks(relinked), scenarioLinks(project));
      expect([
        for (final f in relinked.allFeatures)
          for (final g in f.qaSpec.features)
            for (final s in g.scenarios) ...s.fixtureIds,
      ], everyElement(startsWith('ancien_')));
    });

    test('un jeu cité par un test suit sa feature, un lien faux est refusé', () {
      final cited = withBdd((bdd) {
        firstFixture(bdd)
          ..['featureIds'] = <String>[]
          ..['businessRuleIds'] = <String>[];
      });
      expect(issues(cited, errors: true), isEmpty);
      expect(
        fixturesOf(_import(cited).project).map((f) => f.completeness),
        contains(QaFixtureCompleteness.complete),
      );

      final wrong = withBdd(
        (bdd) => firstFixture(bdd)['id'] = 'fix-autre',
      );
      final report = ReverseSpecBundleValidator.validate(
        wrong,
        selectedBoundedContextIds: {
          for (final bc in wrong.boundedContexts) bc.id,
        },
      );
      expect(
        report.errors.map((e) => e.message).join(' '),
        allOf(contains('fixtureIds'), contains('fixtureId')),
      );
      expect(
        report.warnings.map((e) => e.message),
        contains(contains('fix-autre')),
      );
    });

    test('dit combien de jeux partiels n’ont pas été repris', () {
      final bundle = withBdd((bdd) {
        final requirement =
            (((bdd['capabilities']! as List).first as Map)['requirements']
                        as List)
                    .first
                as Map;
        final scenarios = requirement['scenarios'] as List;
        final model = jsonEncode(scenarios.first);
        for (var i = 0; i < 40; i++) {
          final copy = jsonDecode(model) as Map<String, Object?>;
          copy['id'] = 'scn-extra-$i';
          copy['name'] = 'Extra $i';
          ((copy['steps']! as List).first as Map)['arguments'] = {'n': i};
          scenarios.add(copy);
        }
      });
      final result = _import(bundle);
      final partial = fixturesOf(result.project)
          .where((f) => f.completeness == QaFixtureCompleteness.partial)
          .length;
      expect(partial, ReverseSpecProjectImporter.maxScenarioFixturesPerFeature);
      expect(result.stats.qaFixturesSkippedCount, greaterThanOrEqualTo(15));
      expect(_import(_bundle()).stats.qaFixturesSkippedCount, 0);
    });

    test('un ancien jeu resté tel quel est rattaché au bon objet, un jeu '
        'modifié est gardé', () {
      final bundle = _bundle();
      final project = _import(bundle).project;
      final right = fixturesOf(
        project,
      ).firstWhere((f) => f.completeness == QaFixtureCompleteness.partial);
      expect(right.businessObjectId, isNotEmpty);
      QaFixtureSpec reimported(QaFixtureSpec old) => fixturesOf(
        _import(
          bundle,
          into: project.copyWith(
            initiatives: [
              for (final init in project.initiatives)
                init.copyWith(
                  features: [
                    for (final f in init.features)
                      f.copyWith(
                        qaSpec: f.qaSpec.copyWith(
                          fixtures: [
                            for (final fix in f.qaSpec.fixtures)
                              fix.id == old.id ? old : fix,
                          ],
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ).project,
      ).firstWhere((f) => f.id == right.id);
      final json = right.toJson()
        ..remove('completeness')
        ..['businessObjectId'] = 'obj_autre';
      expect(reimported(QaFixtureSpec.fromJson(json)), right);
      json['description'] = 'Mon texte';
      expect(
        reimported(QaFixtureSpec.fromJson(json)).businessObjectId,
        'obj_autre',
      );
    });

    test('un objet contenu dans un objet couvert ne lève plus d’alerte', () {
      BusinessObjectSpec object(
        String id, {
        bool root = false,
        List<String> refs = const [],
      }) => BusinessObjectSpec(
        id: id,
        name: id,
        technicalName: id,
        aggregateRoot: root,
        attributes: [
          for (final ref in refs)
            BusinessAttribute(
              id: 'a_$ref',
              name: ref.toLowerCase(),
              type: BusinessAttributeType.reference,
              referenceObjectId: ref,
            ),
        ],
      );
      final base = _import(_bundle()).project;
      final feature = base.activeFeature.copyWith(
        businessObjects: [
          object('Sale', root: true, refs: ['Address', 'Invoice']),
          object('Address', refs: ['Country']),
          object('Country'),
          object('Invoice', root: true, refs: ['InvoiceLine']),
          object('InvoiceLine'),
        ],
        businessRules: const [],
        qaSpec: QaForgeSpec(
          fixtures: [
            QaFixtureSpec(id: 'f', name: 'Vente', businessObjectId: 'Sale'),
          ],
        ),
      );
      final project = base.copyWith(
        initiatives: [
          base.initiatives.first.copyWith(features: [feature]),
        ],
        activeFeatureId: feature.id,
      );
      expect(
        [
          for (final issue in QaCoherenceAnalyzer.analyze(project))
            if (issue.title.startsWith('Objet métier sans jeu')) issue.targetRef,
        ],
        ['Invoice', 'InvoiceLine'],
      );
    });
  });
}
