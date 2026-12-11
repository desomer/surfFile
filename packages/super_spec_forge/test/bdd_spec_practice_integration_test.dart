import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryProjectStore extends SpecProjectStore {
  _MemoryProjectStore() : super(Directory('memory_bdd_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActive;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastActive = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActive;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActive = projectId;
  }
}

class _MemoryDomainStore extends DomainCatalogStore {
  _MemoryDomainStore() : super(Directory('memory_bdd_store'));

  @override
  Future<DomainCatalog> load() async => DomainCatalog.empty;

  @override
  Future<void> save(DomainCatalog catalog) async {}
}

void main() {
  test('BddStepCatalogEntry matches, instantiates, derives patterns and round-trips JSON', () {
    final entry = BddStepCatalogEntry(
      id: 'step-then-order-total',
      keyword: GherkinStepKeyword.then,
      pattern: 'le total de la facture "{invoiceId}" est de {amount} euros',
      glossaryTermIds: const ['term-invoice'],
      notes: 'Vérifie le montant total calculé.',
    );

    expect(entry.parameterNames, ['invoiceId', 'amount']);
    expect(
      entry.matchesStepText('le total de la facture "F-2024-001" est de 120 euros'),
      isTrue,
    );
    expect(
      entry.matchesStepText('le statut de la facture "F-2024-001" est "émise"'),
      isFalse,
    );
    expect(
      entry.instantiate({'invoiceId': 'F-2024-001', 'amount': '120'}),
      'le total de la facture "F-2024-001" est de 120 euros',
    );
    expect(
      BddStepCatalogEntry.derivePatternFromStepText(
        'la facture "F-2024-001" a un total de 120 euros',
      ),
      'la facture "{val1}" a un total de {num1} euros',
    );

    final roundTrip = BddStepCatalogEntry.fromJson(entry.toJson());
    expect(roundTrip, entry);
  });

  test('LexiconTerm preserves kind/codeTerm and stays backwards-compatible', () {
    final legacy = LexiconTerm.fromJson({
      'id': 'term_legacy',
      'term': 'Facture',
      'definition': 'Document de facturation',
    });
    expect(legacy.kind, LexiconTermKind.concept);
    expect(legacy.codeTerm, isEmpty);

    final action = LexiconTerm(
      id: 'term_issue',
      term: 'Émettre',
      kind: LexiconTermKind.action,
      codeTerm: 'Issue',
      definition: 'Action qui fige une facture brouillon.',
    );
    final roundTrip = LexiconTerm.fromJson(action.toJson());
    expect(roundTrip, action);
    expect(roundTrip.kind, LexiconTermKind.action);
    expect(roundTrip.codeTerm, 'Issue');
  });

  test('QaPatchApplier merges stepCatalog and removeStepCatalogIds cleanly', () {
    final base = SpecForgeProject.fromIdea(
      idea: 'Gestion des factures',
      name: 'BillingApp',
    );
    final applied = QaPatchApplier.apply(
      base,
      qaPatch: {
        'stepCatalog': [
          {
            'id': 'step_given_invoice',
            'keyword': 'given',
            'pattern': 'une facture brouillon "{num}"',
            'glossaryTermIds': ['term_invoice'],
          },
          {
            'id': 'step_when_issue',
            'keyword': 'when',
            'pattern': 'le comptable émet la facture "{num}"',
            'glossaryTermIds': ['term_issue'],
          },
        ],
      },
    );
    expect(applied.project.qaSpec.stepCatalog, hasLength(2));

    final updated = QaPatchApplier.apply(
      applied.project,
      qaPatch: {
        'removeStepCatalogIds': ['step_given_invoice'],
        'stepCatalog': [
          {
            'id': 'step_when_issue',
            'keyword': 'when',
            'pattern': 'le comptable émet la facture "{num}"',
            'notes': 'Geste métier mis à jour',
          },
        ],
      },
    );
    expect(updated.project.qaSpec.stepCatalog, hasLength(1));
    expect(
      updated.project.qaSpec.stepCatalog.single.notes,
      'Geste métier mis à jour',
    );
  });

  test('QaCoherenceAnalyzer reports COH-QA-BDD-001..005 diagnostics accurately', () {
    final project = SpecForgeProject.fromIdea(
      idea: 'Facturation',
      name: 'Billing',
    ).copyWith(
      qaSpec: QaForgeSpec(
        stepCatalog: [
          BddStepCatalogEntry(
            id: 'step_valid',
            keyword: GherkinStepKeyword.given,
            pattern: 'une facture "{num}" existe',
          ),
        ],
        features: [
          GherkinFeatureSpec(
            id: 'feat_billing',
            code: 'BDD-001',
            title: 'Émission des factures',
            scenarios: [
              GherkinScenarioSpec(
                id: 'scn_bad',
                code: 'SCN-001',
                title: 'Émission nominale',
                tags: const ['@nominal'],
                steps: [
                  GherkinStep(
                    id: 's1',
                    keyword: GherkinStepKeyword.when,
                    text: 'l’utilisateur clique sur le bouton "Émettre" en haut de l’écran',
                    stepCatalogId: 'step_missing',
                  ),
                  GherkinStep(
                    id: 's2',
                    keyword: GherkinStepKeyword.given,
                    text: 'une facture brouillon "F-1"',
                  ),
                  GherkinStep(
                    id: 's3',
                    keyword: GherkinStepKeyword.then,
                    text: 'la facture est correctement émise',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );

    final issues = QaCoherenceAnalyzer.analyze(project);
    final codes = issues.map((i) => i.code).toSet();
    expect(codes, contains('COH-QA-BDD-001'));
    expect(codes, contains('COH-QA-BDD-002'));
    expect(codes, contains('COH-QA-BDD-003'));
    expect(codes, contains('COH-QA-BDD-004'));
    expect(codes, contains('COH-QA-BDD-005'));
  });

  testWidgets(
    'QaGherkinEditorView exposes coverage bar, step catalog tab, auto-extract and step picker',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = SpecForgeController(
        store: _MemoryProjectStore(),
        domainCatalogStore: _MemoryDomainStore(),
      );
      addTearDown(controller.dispose);

      await controller.createProjectFromIdea(
        idea: 'Facturation',
        name: 'FacturationApp',
        autoKickoff: false,
      );
      await controller.updateProject(
        controller.project!.copyWith(
          lexicon: SpecLexicon(
            terms: [
              LexiconTerm(
                id: 'term_invoice',
                term: 'Facture',
                kind: LexiconTermKind.concept,
                codeTerm: 'Invoice',
              ),
              LexiconTerm(
                id: 'term_issue',
                term: 'Émettre',
                kind: LexiconTermKind.action,
                codeTerm: 'Issue',
              ),
            ],
          ),
          qaSpec: QaForgeSpec(
            features: [
              GherkinFeatureSpec(
                id: 'feat_inv',
                code: 'BDD-001',
                title: 'Émission de facture',
                scenarios: [
                  GherkinScenarioSpec(
                    id: 'scn_1',
                    code: 'SCN-001',
                    title: 'Émission d’un brouillon complet',
                    tags: const ['@nominal'],
                    steps: [
                      GherkinStep(
                        id: 'st_1',
                        keyword: GherkinStepKeyword.given,
                        text: 'une facture brouillon "F-2024-001" de 100 euros',
                      ),
                      GherkinStep(
                        id: 'st_2',
                        keyword: GherkinStepKeyword.when,
                        text: 'le comptable émet la facture "F-2024-001"',
                      ),
                      GherkinStep(
                        id: 'st_3',
                        keyword: GherkinStepKeyword.then,
                        text: 'la facture "F-2024-001" a le statut "émise"',
                      ),
                    ],
                  ),
                  GherkinScenarioSpec(
                    id: 'scn_2',
                    code: 'SCN-002',
                    title: 'Refus d’émission sans montant',
                    tags: const ['@refusal'],
                    steps: [
                      GherkinStep(
                        id: 'st_4',
                        keyword: GherkinStepKeyword.given,
                        text: 'une facture brouillon "F-2024-002" de 0 euros',
                      ),
                      GherkinStep(
                        id: 'st_5',
                        keyword: GherkinStepKeyword.when,
                        text: 'le comptable émet la facture "F-2024-002"',
                      ),
                      GherkinStep(
                        id: 'st_6',
                        keyword: GherkinStepKeyword.then,
                        text: 'la facture "F-2024-002" a le statut "brouillon"',
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: QaGherkinEditorView(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      // Barre de couverture BDD visible
      expect(
        find.byKey(const ValueKey('qa-bdd-coverage-bar-feat_inv')),
        findsOneWidget,
      );
      expect(find.text('Nominal : 1'), findsOneWidget);
      expect(find.text('Refus : 1'), findsOneWidget);

      // Ouvrir l'onglet Catalogue d'étapes et lancer l'extraction auto
      await tester.tap(
        find.byKey(const ValueKey('qa-feature-step-catalog-tab')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('qa-step-catalog-pane')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('qa-step-catalog-extract-btn')),
      );
      await tester.pumpAndSettle();

      // Les 6 étapes concrètes doivent être dédupliquées en 3 patterns réutilisés 2x chacun !
      expect(controller.project!.qaSpec.stepCatalog, hasLength(3));
      expect(find.text('Utilisée 2×'), findsNWidgets(3));
      expect(
        controller.project!.qaSpec.features.single.scenarios.first.steps.every(
          (s) => s.stepCatalogId.isNotEmpty,
        ),
        isTrue,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('LexiconEditorView displays Action badge and codeTerm chip', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = SpecForgeController(
      store: _MemoryProjectStore(),
      domainCatalogStore: _MemoryDomainStore(),
    );
    addTearDown(controller.dispose);

    await controller.createProjectFromIdea(
      idea: 'Facturation',
      name: 'FacturationApp',
      autoKickoff: false,
    );
    await controller.updateProject(
      controller.project!.copyWith(
        lexicon: SpecLexicon(
          terms: [
            LexiconTerm(
              id: 'term_issue',
              term: 'Émettre',
              kind: LexiconTermKind.action,
              codeTerm: 'Issue',
              definition: 'Action qui fige une facture brouillon.',
            ),
          ],
        ),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LexiconEditorView(controller: controller)),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('spec-lexicon-kind-term_issue')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('spec-lexicon-code-term-term_issue')),
      findsOneWidget,
    );
    expect(find.text('Issue'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
