/// Tests du suivi des audits Reverse : cohérence Spec / Backend, cycle de vie
/// Backend, éléments disparus, arbitrage des règles et changements du code.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

Map<String, Object?> _rule(
  String code,
  String title, {
  String condition = '',
  String effect = '',
}) => {
  'id': code.toLowerCase(),
  'code': code,
  'title': title,
  'condition': condition,
  'effect': effect,
  'featureIds': ['feat-order'],
  'targetObjectIds': ['obj-order'],
};

ReverseSpecBundle _spec({
  List<Map<String, Object?>> rules = const [],
  Map<String, Object?> order = const {},
  List<Map<String, Object?>> objects = const [],
  List<Map<String, Object?>> questions = const [],
  String status = 'complete',
  ReverseDesignBackendBundle? backend,
}) => ReverseSpecBundleLoader.loadFromInMemoryFiles({
  'index.json': jsonEncode({
    'audit': {'repository': 'shop', 'status': status},
    'domains': [
      {'id': 'dom-shop', 'name': 'Boutique'},
    ],
    'initiatives': [
      {'id': 'init-shop', 'name': 'Vendre'},
    ],
    'boundedContexts': [
      {
        'id': 'bc-order',
        'slug': 'order',
        'name': 'Commandes',
        'domainIds': ['dom-shop'],
        'contextFilePath': 'bounded-contexts/order.json',
        'status': 'complete',
      },
    ],
  }),
  'bounded-contexts/order.json': jsonEncode({
    'audit': {'boundedContextId': 'bc-order', 'slug': 'order'},
    'features': [
      {'id': 'feat-order', 'name': 'Commander', 'initiativeId': 'init-shop'},
    ],
    'businessObjects': [
      {
        'id': 'obj-order',
        'name': 'Commande',
        'technicalNames': ['Order'],
        'kind': 'aggregateRoot',
        'attributes': ['id'],
        ...order,
      },
      ...objects,
    ],
    'businessRules': rules,
    'openQuestions': questions,
  }),
}, backend: backend);

ReverseDesignBackendBundle _backend({
  List<Map<String, Object?>> rules = const [],
  Map<String, Object?> order = const {},
  List<Map<String, Object?>> valueObjects = const [],
}) => ReverseDesignBackendBundleLoader.loadFromInMemoryFiles({
  'index.json': jsonEncode({
    'format': 'super_spec_forge.reverse_design_backend.index',
    'audit': {'repository': 'shop', 'status': 'complete'},
  }),
  'value-objects.json': jsonEncode({
    'format': 'super_spec_forge.reverse_design_backend.value_objects',
    'valueObjects': valueObjects,
  }),
  'models-contracts.json': jsonEncode({
    'format': 'super_spec_forge.reverse_design_backend.models_contracts',
    'contracts': [
      {
        'group': 'models',
        'contractType': 'model',
        'technicalName': 'Order',
        'title': 'Commande',
        'attributes': [
          {'name': 'id', 'type': 'uuid'},
          {
            'name': 'channel',
            'type': 'enum',
            'enumValues': ['WEB', 'STORE'],
          },
        ],
        'businessRules': rules,
        ...order,
      },
    ],
  }),
});

ReverseSpecImportResult _import(
  ReverseSpecBundle bundle, {
  SpecForgeProject? into,
  Set<String> accepted = const {},
}) => ReverseSpecProjectImporter.buildProject(
  bundle: bundle,
  plan: ReverseSpecProjectImporter.buildDefaultPlan(
    bundle,
    selectedBoundedContextIds: const {'bc-order'},
  ),
  options: ReverseSpecImportOptions(
    createNewProject: into == null,
    acceptedAuditRuleKeys: accepted,
  ),
  existingProject: into,
);

void main() {
  group('Cohérence Spec / Backend', () {
    List<(ReverseInconsistencyKind, String)> compare(
      ReverseSpecBundle spec,
      ReverseDesignBackendBundle backend,
    ) => [
      for (final i in ReverseConsistencyAnalyzer.compare(spec, backend))
        (i.kind, i.subject),
    ];

    test('des audits concordants ne signalent rien', () {
      expect(
        compare(
          _spec(
            rules: [
              _rule('RG-1', 'Refuser une remise trop forte', condition: 'Remise > 20 %'),
            ],
            order: {
              'lifecycleStates': ['#DRAFT', '#SENT'],
            },
          ),
          _backend(
            rules: [
              _rule('RG-1', 'Refus des remises trop fortes', condition: 'Une remise de plus de 20 %'),
            ],
            order: {
              'lifecycleStates': ['#DRAFT', '#SENT'],
            },
          ),
        ),
        isEmpty,
      );
    });

    test('règles, états et énumérations contradictoires sont relevés', () {
      final found = compare(
        _spec(
          rules: [
            _rule('RG-1', 'Refuser une remise trop forte', condition: 'Remise > 20 %'),
            _rule('RG-2', 'Présente dans le Spec uniquement'),
          ],
          order: {
            'attributes': [
              {
                'name': 'channel',
                'type': 'enum',
                'enumValues': ['WEB', 'PHONE'],
              },
            ],
            'lifecycleStates': ['DRAFT', 'SENT'],
          },
        ),
        _backend(
          rules: [
            _rule('RG-1', 'Refuser une remise trop forte', condition: 'Remise > 30 %'),
            _rule('RG-3', 'Présente dans le Backend uniquement'),
          ],
          order: {
            'lifecycleStates': ['DRAFT', 'CLOSED'],
          },
          valueObjects: [
            {
              'technicalName': 'OrderStatus',
              'name': 'Statut',
              'kind': 'enumeration',
              'enumValues': ['DRAFT', 'SENT', 'ABANDONED'],
            },
          ],
        ),
      );
      expect(
        found,
        unorderedEquals([
          (ReverseInconsistencyKind.ruleDifferent, 'RG-1'),
          (ReverseInconsistencyKind.ruleMissing, 'RG-2'),
          (ReverseInconsistencyKind.ruleMissing, 'RG-3'),
          (ReverseInconsistencyKind.statesDifferent, 'Commande'),
          (ReverseInconsistencyKind.enumDifferent, 'Commande.channel'),
          (ReverseInconsistencyKind.statesIncomplete, 'Commande'),
        ]),
      );
    });
  });

  group('Cycle de vie Backend', () {
    const lifecycle = {
      'lifecycleStates': [
        {'name': '#DRAFT', 'label': 'Brouillon', 'isInitial': true},
        {
          'name': '#CANCELED',
          'label': 'Annulée',
          'description': 'Plus modifiable.',
          'isTerminal': true,
        },
      ],
      'lifecycleTransitions': [
        {'fromState': '#DRAFT', 'toState': '#CANCELED', 'trigger': 'Annuler'},
        {'fromState': '#DRAFT', 'toState': '#GHOST'},
      ],
    };

    test('est lu, et une transition inconnue est signalée', () {
      final backend = _backend(order: lifecycle);
      expect(
        backend.validationReport.errors
            .map((e) => e.format())
            .where((e) => e.contains('lifecycle')),
        isEmpty,
      );
      final order = backend.contracts.single.object;
      expect(order.lifecycleStates.map((s) => s.isInitial), [true, false]);
      expect(order.lifecycleStates.last.isTerminal, isTrue);
      expect(order.lifecycleTransitions.single.trigger, 'Annuler');
      expect(backend.warnings.join(), contains('#GHOST'));
    });

    test('complète le Spec sans écraser son contenu', () {
      BusinessObjectSpec order(Map<String, Object?> spec) => _import(
        _spec(order: spec, backend: _backend(order: lifecycle)),
      ).project.allFeatures.single.businessObjects.single;

      final fromNames = order({
        'lifecycleStates': ['#DRAFT', '#CANCELED'],
      });
      expect(fromNames.lifecycleStates.map((s) => s.label), [
        'Brouillon',
        'Annulée',
      ]);
      expect(fromNames.lifecycleStates.last.isTerminal, isTrue);
      expect(fromNames.lifecycleTransitions.single.toState, 'canceled');

      expect(order(const {}).lifecycleStates, hasLength(2));

      final detailed = order({
        'lifecycleStates': [
          {'name': '#DRAFT', 'label': 'À saisir', 'isInitial': true},
          {'name': '#CANCELED', 'label': 'Abandonnée'},
        ],
        'lifecycleTransitions': [
          {'fromState': '#DRAFT', 'toState': '#CANCELED', 'trigger': 'Mien'},
        ],
      });
      expect(detailed.lifecycleStates.first.label, 'À saisir');
      expect(detailed.lifecycleTransitions.single.trigger, 'Mien');
    });

    test('un état sans sortie non justifié est signalé une seule fois', () {
      List<String> warnings({bool asked = false}) => [
        for (final w
            in ReverseSpecBundleValidator.validate(
              _spec(
                order: {
                  'lifecycleStates': [
                    {'name': 'DRAFT', 'isInitial': true},
                    {'name': 'CANCELED'},
                  ],
                  'lifecycleTransitions': [
                    {'fromState': 'DRAFT', 'toState': 'CANCELED'},
                  ],
                },
                questions: [
                  if (asked)
                    {
                      'id': 'q-1',
                      'question': 'Une commande annulée peut-elle changer ?',
                      'relatedIds': ['obj-order'],
                    },
                ],
              ),
              selectedBoundedContextIds: const {'bc-order'},
            ).warnings)
          if (w.message.contains('sans sortie')) w.message,
      ];
      expect(warnings().single, contains('CANCELED'));
      expect(warnings(asked: true), isEmpty);
    });
  });

  group('Éléments disparus', () {
    final before = _spec(
      rules: [
        _rule('RG-1', 'Règle conservée dans le nouvel audit'),
        _rule('RG-2', 'Règle retirée du code depuis'),
      ],
      objects: [
        {
          'id': 'obj-coupon',
          'name': 'Coupon',
          'technicalNames': ['Coupon'],
          'kind': 'entity',
          'attributes': ['id'],
        },
      ],
    );
    final keep = [_rule('RG-1', 'Règle conservée dans le nouvel audit')];

    test('sont signalés, jamais supprimés', () {
      final project = _import(before).project;
      final next = _import(_spec(rules: keep), into: project);
      expect(next.stats.absentFromAudit, {
        'objects': ['Coupon (Coupon)'],
        'rules': ['RG-2 : Règle retirée du code depuis'],
      });
      final feature = next.project.allFeatures.single;
      expect(feature.businessRules, hasLength(2));
      expect(feature.businessObjects.map((o) => o.name), contains('Coupon'));
    });

    test('un audit partiel ou une saisie manuelle ne signalent rien', () {
      final project = _import(before).project;
      expect(
        _import(
          _spec(rules: keep, status: 'partial'),
          into: project,
        ).stats.absentFromAudit,
        isEmpty,
      );
      final manual = _import(_spec(rules: keep)).project;
      final edited = manual.copyWith(
        initiatives: [
          for (final i in manual.initiatives)
            i.copyWith(
              features: [
                for (final f in i.features)
                  f.copyWith(
                    businessObjects: [
                      ...f.businessObjects,
                      BusinessObjectSpec(id: 'obj_mine', name: 'Mon objet'),
                    ],
                  ),
              ],
            ),
        ],
      );
      expect(
        _import(_spec(rules: keep), into: edited).stats.absentFromAudit,
        isEmpty,
      );
    });
  });

  group('Arbitrage des règles', () {
    final old = _spec(
      rules: [_rule('RG-1', 'Limiter la remise', condition: 'Remise > 20 %')],
    );
    final changed = _spec(
      rules: [_rule('RG-1', 'Limiter la remise', condition: 'Remise > 30 %')],
    );

    test('garde le projet par défaut, prend l’audit sur demande', () {
      final project = _import(old).project;
      final kept = _import(changed, into: project);
      final divergence = kept.stats.ruleDivergences.single;
      expect(divergence.accepted, isFalse);
      expect(
        kept.project.allFeatures.single.businessRules.single.condition,
        'Remise > 20 %',
      );
      final taken = _import(
        changed,
        into: project,
        accepted: {divergence.key},
      );
      final rule = taken.project.allFeatures.single.businessRules.single;
      expect(rule.condition, 'Remise > 30 %');
      expect(rule.id, divergence.current.id);
      expect(taken.stats.divergentRuleCodes, isEmpty);
      expect(taken.stats.ruleDivergences.single.accepted, isTrue);
      expect(
        const ReverseSpecImportOptions(
          acceptedAuditRuleKeys: {'x'},
        ).toReplayOptions().keys,
        isNot(contains('acceptedAuditRuleKeys')),
      );
    });

    testWidgets('se fait depuis le panneau de contrôle', (tester) async {
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final project = _import(old).project;
      var options = const ReverseSpecImportOptions(createNewProject: false);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StatefulBuilder(
                builder: (context, setState) => ReverseSpecImportReportPanel(
                  bundle: changed,
                  plan: ReverseSpecProjectImporter.buildDefaultPlan(
                    changed,
                    selectedBoundedContextIds: const {'bc-order'},
                  ),
                  options: options,
                  existingProject: project,
                  onOptionsChanged: (next) => setState(() => options = next),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      await tester.tap(
        find.byKey(const ValueKey('reverse-spec-report-arbitrate')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Remise > 20 %'), findsOneWidget);
      expect(find.textContaining('Remise > 30 %'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('reverse-rule-audit-RG-1')));
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('reverse-rule-arbitration-apply')),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 600));
      expect(options.acceptedAuditRuleKeys, hasLength(1));
      expect(find.textContaining('1 remplacée(s)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Changements depuis l’audit', () {
    late Directory repo;
    setUp(() => repo = Directory.systemTemp.createTempSync('reverse_changes_'));
    tearDown(() => repo.deleteSync(recursive: true));

    File write(String path, [String text = 'x']) =>
        File('${repo.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(text);
    final citations = ReverseEvidenceCitations(
      evidence: const [
        ReverseSpecEvidence(id: 'a', path: 'src/a.ts'),
        ReverseSpecEvidence(id: 'b', path: 'src/b.ts'),
        ReverseSpecEvidence(id: 'c', path: 'src/c.ts'),
      ],
      usedBy: const {
        'a': {'RG-A'},
        'b': {'RG-B'},
        'c': {'RG-C'},
      },
    );
    Future<ReverseChangeReport> detect({
      String revision = '',
      String generatedAt = '',
    }) => ReverseChangeDetector.detect(
      citations: citations,
      sourceLocation: '${repo.path}/reverse-spec',
      revision: revision,
      generatedAt: generatedAt,
    );

    test('par dates, sans Git', () async {
      final old = DateTime.now().subtract(const Duration(days: 3));
      write('src/a.ts').setLastModifiedSync(old);
      write('src/b.ts');
      write('src/new.ts');
      write('node_modules/x/index.js');
      write('reverse-spec/index.json', '{}').setLastModifiedSync(
        old.add(const Duration(days: 1)),
      );
      final report = await detect();
      expect(report.method, 'dates');
      expect(report.changedFiles, ['src/b.ts', 'src/new.ts']);
      expect(report.deletedFiles, ['src/c.ts']);
      expect(report.impacted.map((i) => i.label), ['RG-B', 'RG-C']);
      // Une date copiée d'un exemple ou future est ignorée.
      expect((await detect(generatedAt: '2020-01-01T00:00:00Z')).changedFiles, [
        'src/b.ts',
        'src/new.ts',
      ]);
    });

    test('par révision Git, y compris les fichiers non suivis', () async {
      String git(List<String> arguments) {
        final result = Process.runSync('git', [
          '-C',
          repo.path,
          '-c',
          'user.name=t',
          '-c',
          'user.email=t@example.com',
          '-c',
          'commit.gpgsign=false',
          ...arguments,
        ]);
        expect(result.exitCode, 0, reason: '${result.stderr}');
        return (result.stdout as String).trim();
      }

      git(['init', '-q']);
      write('src/a.ts');
      write('src/b.ts');
      write('src/c.ts');
      git(['add', '.']);
      git(['commit', '-q', '-m', 'init']);
      final revision = git(['rev-parse', 'HEAD']);
      write('reverse-spec/index.json', '{}');
      expect((await detect(revision: 'main@$revision')).isUpToDate, isTrue);
      write('src/b.ts', 'modifié');
      File('${repo.path}/src/c.ts').deleteSync();
      write('src/nouveau é.ts');
      final report = await detect(revision: revision);
      expect(report.method, 'git');
      expect(report.changedFiles, ['src/b.ts', 'src/nouveau é.ts']);
      expect(report.deletedFiles, ['src/c.ts']);
      expect(report.impacted.map((i) => i.label), ['RG-B', 'RG-C']);
    });

    test('le prompt incrémental existe pour les deux audits', () {
      for (final mode in ReverseMcpPromptMode.values) {
        final text = buildReverseMcpPromptTemplates(
          mode: mode,
          outputDirectory: '',
          pauseAfterPreviews: false,
        ).singleWhere((t) => t.id == 'incremental_audit').promptText;
        expect(text, contains('list_changes_since_reverse_audit'));
        expect(text, contains('attends ma confirmation'));
      }
    });
  });
}
