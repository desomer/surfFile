import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:super_spec_forge/ai/design_backend_crud_tools.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/qa_workspace/qa_agent_prompt_dialog.dart';
import 'package:super_spec_forge/widgets/qa_workspace/qa_test_run_badge.dart';

final _now = DateTime.utc(2026);

TddTestCaseSpec _case(
  String id,
  String code, {
  List<String> rules = const [],
  TddTestPresence? presence,
  String testRef = '',
}) => TddTestCaseSpec(
  id: id,
  code: code,
  title: 'Cas $id',
  arrange: 'Préparation $id',
  act: 'Action $id',
  assertExpected: 'Résultat $id',
  businessRuleIds: rules,
  presence: presence,
  testRef: testRef,
);

SpecFeatureSpec _feature(
  String code, {
  required String ruleTitle,
  required List<TddTestSuiteSpec> suites,
  List<BusinessObjectSpec> objects = const [],
}) => SpecFeatureSpec(
  id: 'f_$code',
  code: code,
  name: 'Feature $code',
  businessObjects: objects,
  businessRules: [
    BusinessRuleSpec(id: 'rule_$code', code: 'RG-001', title: ruleTitle),
  ],
  qaSpec: QaForgeSpec(
    features: [
      GherkinFeatureSpec(
        id: 'bdd_$code',
        code: 'BDD-001',
        title: 'Parcours $code',
        scenarios: [
          GherkinScenarioSpec(
            id: 'scn_$code',
            code: 'SCN-001',
            title: 'Scénario $code',
            businessRuleIds: const ['RG-001'],
            steps: [
              GherkinStep(
                id: 's1',
                keyword: GherkinStepKeyword.given,
                text: 'un panier $code',
              ),
            ],
          ),
        ],
      ),
    ],
    tddSuites: suites,
  ),
);

final _order = BusinessObjectSpec(
  id: 'obj_order',
  name: 'Commande',
  technicalName: 'Order',
);

SpecForgeProject _project() => SpecForgeProject(
  id: 'p1',
  name: 'Projet',
  initialIdea: 'Idée',
  createdAt: _now,
  updatedAt: _now,
  initiatives: [
    SpecInitiative(
      id: 'i1',
      code: 'INIT-01',
      name: 'Initiative',
      features: [
        _feature(
          'FEAT-01',
          ruleTitle: 'Une ligne au moins',
          objects: [_order],
          suites: [
            TddTestSuiteSpec(
              id: 'suite_a',
              code: 'TDD-001',
              name: 'Commande',
              targetObjectId: 'obj_order',
              cases: [
                _case(
                  'done',
                  'TC-001',
                  presence: TddTestPresence.existing,
                  testRef: 'src/order.spec.ts (accepte)',
                ),
                _case('todo', 'TC-002', presence: TddTestPresence.missing),
              ],
            ),
            TddTestSuiteSpec(
              id: 'suite_b',
              code: 'TDD-002',
              name: 'Règles',
              cases: [
                _case('rule', 'TC-001', rules: ['RG-001']),
                _case('other', 'TC-003', rules: ['RG-999']),
              ],
            ),
          ],
        ),
        _feature(
          'FEAT-02',
          ruleTitle: 'Tout autre règle',
          suites: [
            TddTestSuiteSpec(
              id: 'suite_c',
              code: 'TDD-001',
              name: 'Autre',
              cases: [
                _case('elsewhere', 'TC-001', rules: ['RG-001']),
              ],
            ),
          ],
        ),
      ],
    ),
  ],
  activeFeatureId: 'f_FEAT-01',
);

FunctionalDomain _domain() {
  var contracts = DomainContracts.parse(
    'models:\n  Order: model\n  Other: model\n',
  );
  final JsonNode order = contracts.groups.first.children.first;
  contracts = contracts
      .patch(contracts.source, {
        order.id: ContractDetails(
          title: 'Commande',
          specOrigin: SpecOriginBaseline(
            projectId: 'p1',
            featureId: 'f_FEAT-01',
            specObjectId: 'obj_order',
            promotedAt: _now,
            baseSpecObject: _order,
          ),
        ),
      })
      .withBusinessRules(order.id, [
        BusinessRuleSpec(
          id: 'design_copy',
          code: 'RG-001',
          title: 'Une ligne au moins',
        ),
      ]);
  return FunctionalDomain(
    id: 'd1',
    domainCode: 'orders',
    name: 'Commandes',
    contracts: contracts,
    useCaseOrchestration: UseCaseOrchestrationSpec.empty.copyWith(
      useCases: [
        ApplicationUseCaseSpec(
          id: 'uc1',
          code: 'UC-001',
          name: 'CreateOrder',
          businessRules: const ['RG-001 : Une ligne au moins'],
        ),
      ],
    ),
  );
}

List<String> _ids(LinkedTests tests) => [
  for (final s in tests.scenarios) s.scenario.id,
  for (final s in tests.suites)
    for (final c in s.cases) c.id,
];

void main() {
  late SpecForgeProject project;
  late Map<String, VibeToolHandler> write;
  setUp(() {
    project = _project();
    write = {};
    DesignBackendCrudToolExecutor.register(
      write,
      readProject: () => project,
      onUpdateProject: (next) async => project = next,
      readDomainCatalog: () => DomainCatalog.empty,
    );
  });

  Future<VibeToolResult> update(
    List<Map<String, Object?>> tests, {
    String? feature,
  }) => Future.sync(
    () => write['update_qa_test_presence']!(
      VibeToolCall(
        id: '1',
        name: 'update_qa_test_presence',
        arguments: {'tests': tests, 'featureIdOrCode': ?feature},
      ),
    ),
  );
  TddTestCaseSpec caseOf(String id) => project.allFeatures
      .expand((f) => f.qaSpec.tddSuites)
      .expand((s) => s.cases)
      .firstWhere((c) => c.id == id);

  group('update_qa_test_presence', () {
    test('déclare un test écrit et ne change rien d’autre', () async {
      final before = project;
      final result = await update([
        {'caseIdOrCode': 'TC-002', 'testRef': 'src/order.spec.ts (refuse)'},
      ]);
      expect(result.isError, isFalse, reason: '${result.data}');
      expect(result.data['tddMissingCaseCount'], 0);
      final done = caseOf('todo');
      expect(done.presence, TddTestPresence.existing);
      expect(done.testRef, 'src/order.spec.ts (refuse)');
      expect(done.presenceSetAt, isNotNull);
      expect(TddTestCaseSpec.fromJson(done.toJson()), done);
      expect(project.allFeatures.last, before.allFeatures.last);
    });

    test('atteint une autre feature que la feature active', () async {
      await update([
        {'caseIdOrCode': 'TC-001', 'presence': 'missing'},
      ], feature: 'FEAT-02');
      expect(caseOf('elsewhere').presence, TddTestPresence.missing);
      expect(project.activeFeatureId, 'f_FEAT-01');
    });

    test('ne modifie rien si un cas est ambigu, inconnu ou sans '
        'emplacement', () async {
      final before = project;
      final result = await update([
        {'caseIdOrCode': 'TC-002', 'testRef': 'a.ts (b)'},
        {'caseIdOrCode': 'TC-001', 'testRef': 'a.ts (b)'},
        {'caseIdOrCode': 'TC-404', 'testRef': 'a.ts (b)'},
        {'caseIdOrCode': 'TC-003'},
      ]);
      expect(result.isError, isTrue);
      expect(
        result.data['error'],
        allOf(
          contains('TDD-001, TDD-002'),
          contains('"TC-404" introuvable'),
          contains('testRef obligatoire'),
        ),
      );
      expect(project, before);
      final precise = await update([
        {
          'caseIdOrCode': 'TC-001',
          'suiteIdOrCode': 'TDD-002',
          'testRef': 'a.ts (b)',
        },
      ]);
      expect(precise.isError, isFalse);
      expect(caseOf('rule').presence, TddTestPresence.existing);
    });
  });

  test('get_qa_overview donne l’état des tests, feature par feature', () async {
    final registry = SpecForgeToolRegistry.build(
      readProject: () => project,
      readDomainCatalog: () => DomainCatalog.empty,
      toolNames: SpecForgeToolRegistry.qaToolNames,
    );
    Future<VibeToolResult> read(
      String tool, [
      Map<String, Object?> arguments = const {},
    ]) => registry.execute(
      VibeToolCall(id: '1', name: tool, arguments: arguments),
    );
    final all = (await read('get_qa_overview')).data;
    expect(all['featureCode'], 'FEAT-01');
    expect(
      [
        all['tddExistingCaseCount'],
        all['tddMissingCaseCount'],
        all['tddUnknownCaseCount'],
      ],
      [1, 1, 2],
    );
    final todo = (await read('get_qa_overview', {'presence': 'missing'})).data;
    final suite = (todo['tddSuites']! as List).single as Map;
    final testCase = (suite['cases'] as List).single as Map;
    expect(testCase['id'], 'todo');
    expect(testCase['presence'], 'missing');

    final other = (await read('get_qa_overview', {
      'featureIdOrCode': 'FEAT-02',
    })).data;
    expect(other['featureCode'], 'FEAT-02');
    final detail = (await read('inspect_qa_artifact', {
      'featureIdOrCode': 'FEAT-02',
      'idOrCode': 'elsewhere',
    })).data;
    expect((detail['matchedCase']! as Map)['id'], 'elsewhere');
    expect(
      (await read('get_qa_overview', {'featureIdOrCode': 'X'})).isError,
      isTrue,
    );
  });

  test('un audit antérieur ne rend pas « à écrire » un test déclaré', () {
    SpecFeatureSpec merged(DateTime? auditedAt) {
      final feature = project.allFeatures.first;
      final declared = feature.copyWith(
        qaSpec: feature.qaSpec.copyWith(
          tddSuites: [
            for (final s in feature.qaSpec.tddSuites)
              s.copyWith(
                cases: [
                  for (final c in s.cases)
                    c.id == 'todo'
                        ? c.copyWith(
                            presence: TddTestPresence.existing,
                            testRef: 'a.ts (b)',
                            presenceSetAt: DateTime.utc(2026, 6),
                          )
                        : c,
                ],
              ),
          ],
        ),
      );
      return ReverseSpecFeatureMerger.merge(
        existing: declared,
        imported: feature,
        auditedAt: auditedAt,
      ).feature;
    }

    TddTestCaseSpec todo(SpecFeatureSpec f) =>
        f.qaSpec.tddSuites.first.cases.last;
    for (final date in [null, DateTime.utc(2026, 5)]) {
      expect(todo(merged(date)).presence, TddTestPresence.existing);
      expect(todo(merged(date)).testRef, 'a.ts (b)');
    }
    final newer = todo(merged(DateTime.utc(2026, 7)));
    expect(newer.presence, TddTestPresence.missing);
    expect(newer.testRef, isEmpty);
    expect(newer.presenceSetAt, isNull);
  });

  group('Prompts de Construire', () {
    test('relie par objet et par règle, sans confondre les codes', () {
      final domain = _domain();
      final entries = domain.contracts!.groups.first.children;
      expect(
        _ids(
          LinkedTestsResolver.forModel(
            project: project,
            domain: domain,
            entryId: entries.first.id,
          ),
        ),
        ['scn_FEAT-01', 'done', 'todo', 'rule'],
      );
      expect(
        LinkedTestsResolver.forModel(
          project: project,
          domain: domain,
          entryId: entries.last.id,
        ).isEmpty,
        isTrue,
      );
      final useCase = domain.useCaseOrchestration!.useCases.single;
      expect(
        _ids(
          LinkedTestsResolver.forUseCase(
            project: project,
            domain: domain,
            useCase: useCase,
          ),
        ),
        ['scn_FEAT-01', 'rule'],
      );
      // Un code porté par deux règles différentes ne désigne personne.
      expect(
        LinkedTestsResolver.forUseCase(
          project: project,
          domain: domain,
          useCase: useCase.copyWith(businessRules: ['RG-001']),
        ).isEmpty,
        isTrue,
      );
    });

    test('citent les cas et les scénarios selon le rôle du prompt', () {
      final domain = _domain();
      final items = BuildDomainDesignItems.fromDomain(domain);
      List<BuildHexaPromptSpec> prompts(
        BuildDesignItemKind kind,
        String name,
        SpecForgeProject? spec,
      ) => BuildHexaPromptGenerator.generateGroups(
        domain: domain,
        selectedItems: [
          items.allItems.firstWhere((i) => i.kind == kind && i.name == name),
        ],
        specProject: spec,
      ).first.prompts;
      String text(List<BuildHexaPromptSpec> list, BuildHexaPromptRole role) =>
          list.firstWhere((p) => p.role == role).promptMarkdown;

      final model = prompts(BuildDesignItemKind.model, 'Order', project);
      final unit = text(model, BuildHexaPromptRole.unitTest);
      expect(unit, contains('## Tests de la Spécification (BDD & TDD)'));
      expect(
        unit,
        contains(
          '`TC-001` Cas done — déjà présent : `src/order.spec.ts (accepte)`',
        ),
      );
      expect(unit, contains('`TC-002` Cas todo — à écrire'));
      expect(unit, contains('Préparer : Préparation todo'));
      expect(unit, isNot(contains('Préparation done')));
      expect(unit, contains('un panier FEAT-01'));
      expect(unit, isNot(contains('FEAT-02')));
      final code = text(model, BuildHexaPromptRole.implementation);
      expect(code, contains('Garde verts les tests déjà présents'));
      expect(code, isNot(contains('Préparer :')));

      for (final prompt in prompts(
        BuildDesignItemKind.useCase,
        'CreateOrder',
        project,
      )) {
        expect(prompt.promptMarkdown, contains('Cas rule'));
      }
      for (final prompt in prompts(BuildDesignItemKind.model, 'Order', null)) {
        expect(prompt.promptMarkdown, isNot(contains('BDD & TDD')));
      }
    });
  });

  group('Prompt de la page Couverture & Export', () {
    test('s’adapte aux tests de la feature et à l’état du code', () {
      final existing = QaAgentPromptBuilder.build(
        project,
        QaAgentPromptMode.existingCode,
      );
      expect(existing, contains('4 cas TDD dont 3 à écrire'));
      expect(existing, contains('`featureIdOrCode: "FEAT-01"`'));
      expect(existing, contains('`import_qa_test_report`'));
      expect(existing, contains('`[FEAT-01/TDD-001/TC-001]`'));
      expect(existing, contains('ne modifie ni le code ni l’attendu'));
      expect(
        QaAgentPromptBuilder.build(project, QaAgentPromptMode.newCode),
        contains('vérifie qu’il échoue pour la bonne raison'),
      );

      // Sans suite TDD, il n'y a aucun cas à déclarer.
      final feature = project.activeFeature;
      final bddOnly = QaAgentPromptBuilder.build(
        project.copyWith(
          initiatives: [
            project.initiatives.single.copyWith(
              features: [
                feature.copyWith(
                  qaSpec: feature.qaSpec.copyWith(tddSuites: const []),
                ),
              ],
            ),
          ],
        ),
        QaAgentPromptMode.existingCode,
      );
      expect(bddOnly, contains('1 scénario(s) BDD, aucune suite TDD'));
      expect(bddOnly, contains('attends mon accord'));
      expect(bddOnly, isNot(contains('update_qa_test_presence')));
    });

    testWidgets('se copie, change de mode et mène à l’export', (tester) async {
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      bool? wantsFiles;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => wantsFiles = await showQaAgentPromptDialog(
                context,
                project: project,
              ),
              child: const Text('ouvrir'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('ouvrir'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Code existant'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('qa-agent-prompt-copy')));
      await tester.pumpAndSettle();
      expect(
        copied,
        QaAgentPromptBuilder.build(project, QaAgentPromptMode.existingCode),
      );
      expect(find.text('Prompt copié'), findsOneWidget);
      await tester.tap(
        find.byKey(const ValueKey('qa-agent-prompt-export-files')),
      );
      await tester.pumpAndSettle();
      expect(wantsFiles, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('Suivi des résultats', () {
    // Forme écrite par jest-junit : dates sans fuseau, échec en texte.
    const report = """<?xml version="1.0" encoding="UTF-8"?>
<testsuites name="jest tests" tests="9" failures="2" errors="0" time="4.2">
  <testsuite name="Order" errors="0" failures="1" timestamp="2026-03-01T10:00:00" tests="6">
    <testcase classname="Order [FEAT-01/TDD-001/TC-002] refuse un panier vide" name="Order [FEAT-01/TDD-001/TC-002] refuse un panier vide" time="0.01">
    </testcase>
    <testcase classname="Order accepte" name="Order accepte" time="0.01"/>
    <testcase classname="Order [TDD-002/TC-001][RG-001] cas a" name="Order [TDD-002/TC-001][RG-001] cas a" time="0.01"/>
    <testcase classname="Order [TDD-002/TC-001][RG-001] cas b" name="Order [TDD-002/TC-001][RG-001] cas b" time="0.01">
      <failure>Error: expected &quot;a&quot; &lt; 3
    at src/order.spec.ts:12</failure>
    </testcase>
    <testcase classname="Order [TC-001] trop vague" name="Order [TC-001] trop vague" time="0"/>
    <testcase classname="Order [FEAT-09/TC-001] inconnu" name="Order [FEAT-09/TC-001] inconnu" time="0"/>
  </testsuite>
  <!-- <testcase name="[FEAT-02/SCN-001] commenté"/> -->
  <testsuite name="Parcours" timestamp="2026-03-01T11:00:00" tests="3">
    <testcase classname="" name="[FEAT-01/SCN-001] parcours" time="1"><skipped/></testcase>
    <testcase classname="" name="[FEAT-02/SCN-001] autre parcours" time="1">
      <error message="panne"><![CDATA[<testcase name="piège">]]></error>
    </testcase>
    <testcase classname="util" name="sans lien" time="1"/>
  </testsuite>
</testsuites>""";
    final later = DateTime.utc(2026, 4);
    QaTestRun? runOf(SpecForgeProject p, String feature, String key) =>
        p.featureById(feature)!.qaSpec.testRuns[key];

    test('relie les tests par étiquette, puis par emplacement', () {
      final result = QaTestReportImporter.apply(
        project,
        report,
        source: 'junit.xml',
        now: later,
      );
      expect(result.testCount, 9);
      expect(result.linkedTestCount, 6);
      expect(
        [result.passed, result.failed, result.skipped, result.outdated],
        [2, 2, 1, 0],
      );
      expect(result.failures, ['FEAT-01/TDD-002/TC-001', 'FEAT-02/SCN-001']);
      expect(result.unknownTags, [
        contains('[TC-001] : présent 3 fois'),
        contains('[FEAT-09/TC-001] : introuvable'),
      ]);

      final next = result.project;
      final todo = runOf(next, 'f_FEAT-01', 'suite_a/todo')!;
      expect(todo.status, QaTestStatus.passed);
      expect(todo.ranAt, DateTime.utc(2026, 3, 1, 10));
      expect(todo.source, 'junit.xml');
      expect(
        runOf(next, 'f_FEAT-01', 'suite_a/done')!.testName,
        'Order accepte',
      );
      final rule = runOf(next, 'f_FEAT-01', 'suite_b/rule')!;
      expect(rule.status, QaTestStatus.failed);
      expect(rule.message, startsWith('Error: expected "a" < 3'));
      expect(
        runOf(next, 'f_FEAT-01', 'scn_FEAT-01')!.status,
        QaTestStatus.skipped,
      );
      expect(runOf(next, 'f_FEAT-02', 'scn_FEAT-02')!.message, 'panne');
      expect(runOf(next, 'f_FEAT-02', 'suite_c/elsewhere'), isNull);

      // Un test lancé existe, même s'il échoue.
      TddTestCaseSpec find(String id) => next.allFeatures
          .expand((f) => f.qaSpec.tddSuites)
          .expand((s) => s.cases)
          .firstWhere((c) => c.id == id);
      expect(find('todo').presence, TddTestPresence.existing);
      expect(find('todo').presenceSetAt, todo.ranAt);
      expect(find('rule').presence, TddTestPresence.existing);
      expect(find('done'), caseOf('done'));
      expect(SpecForgeProject.fromJson(next.toJson()), next);
      // Le nouvel emplacement suffit à reconnaître le test ensuite.
      expect(
        QaTestReportImporter.apply(next, report, now: later).linkedTestCount,
        6,
      );
    });

    test('un rapport ancien ou partiel n’efface pas un résultat', () {
      final known = QaTestReportImporter.apply(
        project,
        report,
        now: later,
      ).project;
      final old = QaTestReportImporter.apply(
        known,
        report.replaceAll('2026-03', '2026-01').replaceAll('<failure>', '<x>'),
        now: later,
      );
      expect(old.updatedCount, 0);
      expect(old.outdated, 5);
      expect(old.project, known);
      final partial = QaTestReportImporter.apply(
        known,
        '<testsuite timestamp="2026-03-02T00:00:00Z">'
        '<testcase name="[FEAT-02/SCN-001] ok"/></testsuite>',
        now: later,
      ).project;
      expect(
        runOf(partial, 'f_FEAT-02', 'scn_FEAT-02')!.status,
        QaTestStatus.passed,
      );
      expect(
        runOf(partial, 'f_FEAT-01', 'suite_b/rule')!.status,
        QaTestStatus.failed,
      );
    });

    test('refuse un fichier qui n’est pas un rapport', () async {
      expect(
        () => QaTestReportImporter.apply(project, '<html></html>'),
        throwsFormatException,
      );
      for (final path in ['rapport.json', 'C:/absent/junit.xml']) {
        await expectLater(
          QaTestReportImporter.importFile(project, path),
          throwsFormatException,
        );
      }
    });

    test('l’outil MCP enregistre, et le résultat survit au disque', () async {
      final dir = Directory.systemTemp.createTempSync('qa_report');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/junit.xml')..writeAsStringSync(report);
      final result = await Future.sync(
        () => write['import_qa_test_report']!(
          VibeToolCall(
            id: '1',
            name: 'import_qa_test_report',
            arguments: {'reportPath': file.path},
          ),
        ),
      );
      expect(result.isError, isFalse, reason: '${result.data}');
      expect(result.data['failed'], 2);

      final store = SpecProjectStore(Directory('${dir.path}/store'));
      await store.saveProject(project);
      final loaded = (await store.loadProject(project.id))!;
      expect(
        [for (final f in loaded.allFeatures) f.qaSpec.testRuns],
        [for (final f in project.allFeatures) f.qaSpec.testRuns],
      );
      expect(loaded.allFeatures.first.qaSpec.testRuns, hasLength(4));

      final registry = SpecForgeToolRegistry.build(
        readProject: () => project,
        readDomainCatalog: () => DomainCatalog.empty,
        toolNames: SpecForgeToolRegistry.qaToolNames,
      );
      final overview = (await registry.execute(
        VibeToolCall(id: '1', name: 'get_qa_overview'),
      )).data;
      final suite = (overview['tddSuites']! as List).last as Map;
      expect(
        (((suite['cases'] as List).first as Map)['lastRun'] as Map)['status'],
        'failed',
      );
    });

    testWidgets('le badge dit l’issue du test', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Column(
            children: [
              const QaTestRunBadge(run: null),
              for (final status in QaTestStatus.values)
                QaTestRunBadge(
                  run: QaTestRun(status: status, ranAt: later),
                ),
            ],
          ),
        ),
      );
      for (final label in ['Jamais lancé', 'Réussi', 'En échec', 'Ignoré']) {
        expect(find.text(label), findsOneWidget);
      }
    });
  });
}
