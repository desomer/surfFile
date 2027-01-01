import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

BusinessObjectSpec _object(String id, String name) => BusinessObjectSpec(
  id: id,
  name: name,
  technicalName: name,
  attributes: [
    BusinessAttribute(id: '$id-id', name: 'id', type: BusinessAttributeType.uuid),
  ],
);

FunctionalRequirement _req(String id, String code, String title, String text) =>
    FunctionalRequirement(
      id: id,
      code: code,
      title: title,
      description: text,
      moduleId: 'mod',
      actorIds: const ['vendeur'],
    );

/// Livre Commande et Facture, dont une exigence reportée.
final _first = SpecForgeProject(
  id: 'proj_a',
  name: 'Ventes v1',
  initialIdea: 'Vendre',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  vision: SpecVision(
    personas: [
      SpecPersona(id: 'vendeur', name: 'Vendeur', role: 'Vend'),
      SpecPersona(id: 'auditeur', name: 'Auditeur', role: 'Contrôle'),
    ],
  ),
  lexicon: SpecLexicon(
    terms: [
      LexiconTerm(id: 't1', term: 'Panier', definition: 'Articles choisis'),
      LexiconTerm(id: 't2', term: 'Entrepôt', definition: 'Hors sujet'),
    ],
  ),
  cahierDesCharges: SpecCahierDesCharges(
    modules: [SpecModule(id: 'mod', name: 'Ventes')],
    functionalRequirements: [
      _req('e1', 'EXF-001', 'Commander', 'Valider le panier'),
      _req('e2', 'EXF-002', 'Facturer', 'Émettre la facture'),
      _req('e3', 'EXF-003', 'Annuler', 'Reportée'),
    ],
    useCases: [
      UseCaseSpec(id: 'uc1', title: 'Passer commande', actorId: 'vendeur'),
    ],
  ),
  businessObjects: [_object('o1', 'Commande'), _object('o2', 'Facture')],
  businessRules: [
    BusinessRuleSpec(
      id: 'r1',
      code: 'RG-001',
      title: 'Commande non vide',
      targetObjectIds: const ['o1'],
    ),
    BusinessRuleSpec(
      id: 'r2',
      code: 'RG-002',
      title: 'Facture datée',
      targetObjectIds: const ['o2'],
    ),
    BusinessRuleSpec(id: 'r9', code: 'RG-009', title: 'Journaliser tout'),
  ],
  uxSpec: UxForgeSpec(
    journeys: [
      UxJourneySpec(
        id: 'j1',
        code: 'JRN-001',
        name: 'Achat',
        personaId: 'vendeur',
        requirementIds: const ['EXF-001', 'EXF-002'],
        steps: [
          UxJourneyStep(id: 's1', order: 1, title: 'Choisir', targetRouteId: 'rt1'),
          UxJourneyStep(id: 's2', order: 2, title: 'Payer', targetRouteId: 'rt2'),
        ],
      ),
    ],
    navigation: UxNavigationSpec(
      homeRouteId: 'rt1',
      routes: [
        UxRouteNode(id: 'rt1', path: '/commandes', title: 'Commandes'),
        UxRouteNode(id: 'rt2', path: '/factures', title: 'Factures'),
      ],
    ),
    screens: [
      UxScreenSpec(
        id: 'scr1',
        code: 'SCR-001',
        name: 'Liste des commandes',
        routeId: 'rt1',
        primaryObjectId: 'o1',
        requirementIds: const ['e1', 'e3'],
        purpose: 'Ancienne version',
        actions: [
          UxScreenAction(
            id: 'a1',
            label: 'Facturer',
            targetRouteId: 'rt2',
            businessRuleIds: const ['r1', 'r2'],
          ),
        ],
      ),
      UxScreenSpec(
        id: 'scr2',
        code: 'SCR-002',
        name: 'Factures',
        routeId: 'rt2',
        primaryObjectId: 'o2',
        requirementIds: const ['e2'],
      ),
    ],
  ),
  qaSpec: QaForgeSpec(
    fixtures: [
      QaFixtureSpec(
        id: 'fx1',
        code: 'FIX-001',
        name: 'Commande simple',
        businessObjectId: 'o1',
        payload: const {'routeId': 'laisser', 'note': 'EXF-001'},
      ),
    ],
    features: [
      GherkinFeatureSpec(
        id: 'bdd1',
        code: 'BDD-001',
        title: 'Commandes',
        scenarios: [
          GherkinScenarioSpec(
            id: 'sc1',
            code: 'SCN-001',
            title: 'Refus d’une commande vide',
            businessRuleIds: const ['RG-001'],
            fixtureIds: const ['fx1'],
            steps: [
              GherkinStep(
                id: 'g1',
                keyword: GherkinStepKeyword.when,
                text: 'je valide (EXF-001)',
              ),
            ],
          ),
          GherkinScenarioSpec(
            id: 'sc2',
            code: 'SCN-002',
            title: 'Facture',
            businessRuleIds: const ['RG-002'],
            steps: [
              GherkinStep(
                id: 'g1',
                keyword: GherkinStepKeyword.when,
                text: 'je valide (EXF-001)',
              ),
            ],
          ),
        ],
      ),
    ],
    testRuns: {
      'sc1': QaTestRun(status: QaTestStatus.passed, ranAt: DateTime.utc(2026)),
    },
  ),
);

/// Livre à nouveau Commande, avec les mêmes codes et un écran remanié.
final _second = SpecForgeProject(
  id: 'proj_b',
  name: 'Ventes v2',
  initialIdea: 'Suivre',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  vision: SpecVision(
    personas: [SpecPersona(id: 'p9', name: 'Vendeur', role: 'Vend et suit')],
  ),
  cahierDesCharges: SpecCahierDesCharges(
    functionalRequirements: [
      FunctionalRequirement(
        id: 'e1',
        code: 'EXF-001',
        title: 'Suivre la livraison',
        description: 'Voir EXF-001',
        actorIds: const ['p9'],
      ),
    ],
  ),
  businessObjects: [_object('x1', 'Commande')],
  uxSpec: UxForgeSpec(
    navigation: UxNavigationSpec(
      routes: [UxRouteNode(id: 'n1', path: '/commandes', title: 'Suivi')],
    ),
    screens: [
      UxScreenSpec(
        id: 'n1',
        code: 'SCR-001',
        name: 'Liste des commandes',
        routeId: 'n1',
        primaryObjectId: 'x1',
        requirementIds: const ['e1'],
        purpose: 'Nouvelle version',
      ),
    ],
  ),
);

/// Promeut puis clôt la feature active de [project], sauf [deferred].
({DomainCatalog catalog, SpecForgeProject project}) _deliver(
  DomainCatalog catalog,
  SpecForgeProject project,
  DateTime at, {
  Set<String> deferred = const {},
}) {
  final promoted = SpecDesignPromoter.promote(
    project: project,
    catalog: catalog,
    now: at,
    choices: [
      for (final object in project.businessObjects)
        ObjectPromotionChoice(
          objectId: object.id,
          domainId: 'sales',
          contractType: 'model',
        ),
    ],
  ).updatedCatalog;
  final preparation = FeatureClosureEngine.prepare(
    project: project,
    featureId: project.activeFeatureId,
    catalog: promoted,
  );
  final decision = FeatureClosureDecision(
    outcome: FeatureClosureOutcome.delivered,
    verdicts: {
      for (final item in preparation.items)
        item.key: deferred.contains(item.id)
            ? ClosureVerdict.deferred
            : ClosureVerdict.delivered,
    },
  );
  final applied = FeatureClosureEngine.applyToCatalog(
    promoted,
    preparation,
    decision,
    now: at,
  );
  final record = FeatureClosureEngine.buildRecord(
    preparation,
    decision,
    snapshotIdsByDomain: applied.snapshotIdsByDomain,
    createdRequestIds: const [],
    now: at,
  );
  return (
    catalog: applied.catalog,
    project: project.updateFeature(
      project.activeFeature.copyWith(
        status: SpecPortfolioStatus.delivered,
        closures: [record],
      ),
    ),
  );
}

({DomainCatalog catalog, SpecForgeProject first, SpecForgeProject second})
_world() {
  final empty = DomainCatalog(
    domains: [
      FunctionalDomain(id: 'sales', domainCode: 'sales', name: 'Ventes'),
    ],
  );
  final a = _deliver(empty, _first, DateTime.utc(2026, 3), deferred: {'e3'});
  final b = _deliver(a.catalog, _second, DateTime.utc(2026, 6));
  return (catalog: b.catalog, first: a.project, second: b.project);
}

DomainEntryKey _key(DomainCatalog catalog, String name) => (
  domainId: 'sales',
  entryId: SpecDesignPromoter.findExistingEntry(
    catalog.domains.single.contracts,
    name,
  )!.id,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  List<DeliveredFeatureRef> refs(DomainCatalog catalog, List<String> names) =>
      DeliveredFeatureImporter.refsOf(catalog, {
        'sales': {for (final name in names) _key(catalog, name).entryId},
      });

  SpecForgeProject build(
    DomainCatalog catalog,
    List<String> names,
    List<SpecForgeProject> projects,
  ) => DomainProjectBuilder.build(
    catalog: catalog,
    selection: {for (final name in names) _key(catalog, name)},
    deliveredFeatures: [
      for (final p in projects) (project: p, featureId: p.activeFeatureId),
    ],
  );

  test('retrouve les features qui ont livré les objets choisis', () {
    final world = _world();
    final both = refs(world.catalog, ['Commande']);
    expect(both.map((r) => r.projectName), ['Ventes v2', 'Ventes v1']);
    expect(both.last.objectNames, ['Commande']);
    expect(
      refs(world.catalog, ['Facture']).map((r) => r.projectName),
      ['Ventes v1'],
    );
  });

  test('reprend le contenu livré et lié aux objets choisis, rien d’autre', () {
    final world = _world();
    final project = build(world.catalog, ['Commande'], [world.first]);
    final feature = project.activeFeature;
    final cdc = project.cahierDesCharges;

    // e2 ne concerne que Facture ; e3 a été reportée.
    final requirement = cdc.functionalRequirements.single;
    expect(requirement.title, 'Commander');
    expect(
      feature.implementationStateOf(requirement.id),
      ImplementationState.existing,
    );
    expect(cdc.modules.single.name, 'Ventes');
    expect(requirement.moduleId, cdc.modules.single.id);
    expect(cdc.useCases.single.title, 'Passer commande');
    // L'auditeur n'est cité par rien ; l'entrepôt non plus.
    expect(project.vision.personas.map((p) => p.name), ['Vendeur']);
    expect(project.lexicon.terms.map((t) => t.term), ['Panier']);

    final screen = project.uxSpec.screens.single;
    final order = project.businessObjects.single;
    expect(screen.primaryObjectId, order.id);
    expect(screen.requirementIds, [requirement.id]);
    final orderRule = project.businessRules.firstWhere(
      (r) => r.title == 'Commande non vide',
    );
    expect(screen.actions.single.businessRuleIds, [orderRule.id]);
    // La route des factures n'a plus d'écran : les liens vers elle tombent.
    expect(project.uxSpec.navigation.routes.map((r) => r.path), ['/commandes']);
    expect(screen.actions.single.targetRouteId, isEmpty);
    final journey = project.uxSpec.journeys.single;
    expect(journey.requirementIds, [requirement.id]);
    expect(journey.steps.map((s) => s.targetRouteId), ['rt1', '']);

    // La règle sans objet n'est dans aucun contrat : elle vient de la feature.
    expect(project.businessRules.map((r) => r.title), [
      'Commande non vide',
      'Journaliser tout',
    ]);
    final qa = project.qaSpec;
    expect(qa.features.single.scenarios.single.title, contains('vide'));
    expect(qa.features.single.scenarios.single.businessRuleIds, [orderRule.id]);
    expect(qa.fixtures.single.payload['routeId'], 'laisser');
    expect(qa.testRuns, isEmpty);
  });

  test('à sujet égal la plus récente l’emporte, les codes restent uniques', () {
    final world = _world();
    final project = build(
      world.catalog,
      ['Commande', 'Facture'],
      [world.second, world.first],
    );
    final screens = project.uxSpec.screens;
    expect(screens.map((s) => s.name), ['Liste des commandes', 'Factures']);
    expect(screens.first.purpose, 'Nouvelle version');
    expect(project.uxSpec.navigation.routes, hasLength(2));
    expect(project.vision.personas.single.role, 'Vend et suit');

    final requirements = project.cahierDesCharges.functionalRequirements;
    expect(requirements.map((r) => r.title), [
      'Suivre la livraison',
      'Commander',
      'Facturer',
    ]);
    expect({for (final r in requirements) r.code}, hasLength(3));
    expect({for (final r in requirements) r.id}, hasLength(3));
    expect(requirements.first.code, 'EXF-001');
    expect(requirements.first.description, 'Voir EXF-001');
    // Les références suivent les éléments renommés.
    expect(requirements[1].actorIds, [project.vision.personas.single.id]);
    expect(project.uxSpec.journeys.single.requirementIds, [
      requirements[1].id,
      requirements[2].id,
    ]);
    // Un code renuméroté l'est aussi dans les textes, pas dans les données.
    expect(
      project.qaSpec.features.single.scenarios.first.steps.single.text,
      'je valide (${requirements[1].code})',
    );
    expect(project.qaSpec.fixtures.single.payload['note'], 'EXF-001');
  });

  test('les écrans et tests repris ne laissent aucune référence morte', () {
    final world = _world();
    for (final names in [
      ['Commande'],
      ['Facture'],
      ['Commande', 'Facture'],
    ]) {
      final project = build(world.catalog, names, [world.second, world.first]);
      final codes = [
        for (final issue in UxCoherenceAnalyzer.analyze(project))
          if (issue.severity == CoherenceSeverity.error) issue.title,
        for (final issue in QaCoherenceAnalyzer.analyze(project))
          if (issue.severity == CoherenceSeverity.error) issue.title,
        for (final issue in SpecCoherenceAnalyzer.analyze(project))
          if (issue.severity == CoherenceSeverity.error) issue.title,
      ];
      expect(codes, isEmpty, reason: '$names');
    }
  });

  test('le contenu repris ne coûte rien tant qu’il n’évolue pas', () {
    final world = _world();
    final project = build(world.catalog, ['Commande'], [world.first]);
    expect(
      CostImplementationScope.stateOfScreen(
        project,
        project.uxSpec.screens.single,
      ),
      ImplementationState.existing,
    );
    // Ce scénario ne cite qu'une règle.
    expect(
      CostImplementationScope.stateOfQaFeature(
        project,
        project.qaSpec.features.single,
      ),
      ImplementationState.existing,
    );
  });

  test('ignore une feature rouverte', () {
    final world = _world();
    final feature = world.first.activeFeature;
    final reopened = world.first.updateFeature(
      feature.copyWith(
        status: SpecPortfolioStatus.inProgress,
        closures: [
          feature.closures.single.copyWith(reopenedAt: DateTime.utc(2026, 9)),
        ],
      ),
    );
    final project = build(world.catalog, ['Commande'], [reopened]);
    expect(DeliveredContentCounts.of(project).isEmpty, isTrue);
  });

  group('Compléter un projet ouvert', () {
    SpecForgeProject add(
      SpecForgeProject project,
      DomainCatalog catalog,
      List<String> names,
      List<SpecForgeProject> sources,
    ) => DomainProjectBuilder.addTo(
      project,
      catalog: catalog,
      selection: {for (final name in names) _key(catalog, name)},
      deliveredFeatures: [
        for (final p in sources) (project: p, featureId: p.activeFeatureId),
      ],
    );

    test('ajoute Facture et ses acquis sans toucher à Commande', () {
      final world = _world();
      var project = build(world.catalog, ['Commande'], [world.first]);
      // L'utilisateur a fait évoluer puis élagué ce qu'il avait repris.
      project = ExistingChangeTracker.track(
        project,
        project.copyWith(
          businessObjects: [
            project.businessObjects.single.copyWith(description: 'À moi'),
          ],
          cahierDesCharges: project.cahierDesCharges.copyWith(
            useCases: const [],
          ),
          uxSpec: project.uxSpec.copyWith(
            screens: [
              project.uxSpec.screens.single.copyWith(purpose: 'À moi'),
            ],
          ),
        ),
      );
      final next = add(
        project,
        world.catalog,
        ['Commande', 'Facture'],
        [world.first],
      );
      ImplementationState of(String id) =>
          next.activeFeature.implementationStateOf(id);

      expect(next.id, project.id);
      expect(next.businessObjects.first, project.businessObjects.first);
      expect(next.businessObjects.map((o) => o.technicalName), [
        'Commande',
        'Facture',
      ]);
      expect(of(next.businessObjects.first.id), ImplementationState.toModify);
      expect(of(next.businessObjects.last.id), ImplementationState.existing);

      expect(next.businessRules.map((r) => r.title), [
        'Commande non vide',
        'Journaliser tout',
        'Facture datée',
      ]);
      final requirements = next.cahierDesCharges.functionalRequirements;
      expect(requirements.map((r) => r.title), ['Commander', 'Facturer']);
      expect(next.vision.personas, hasLength(1));
      expect(next.cahierDesCharges.modules, hasLength(1));
      expect(requirements.last.moduleId, next.cahierDesCharges.modules.single.id);

      final screens = next.uxSpec.screens;
      expect(screens.map((s) => s.name), ['Liste des commandes', 'Factures']);
      expect(screens.first.purpose, 'À moi');
      expect(next.uxSpec.navigation.routes.map((r) => r.path), [
        '/commandes',
        '/factures',
      ]);
      final scenarios = [
        for (final f in next.qaSpec.features) ...f.scenarios.map((s) => s.title),
      ];
      expect(scenarios, ['Refus d’une commande vide', 'Facture']);
      expect(next.qaSpec.fixtures, hasLength(1));
      for (final issue in [
        ...UxCoherenceAnalyzer.analyze(next),
        ...QaCoherenceAnalyzer.analyze(next),
      ]) {
        expect(
          (issue as dynamic).severity,
          isNot(CoherenceSeverity.error),
          reason: '${(issue as dynamic).title}',
        );
      }
    });

    test('refuse un ajout qui n’apporte rien', () {
      final world = _world();
      final project = build(world.catalog, ['Commande'], const []);
      expect(DomainProjectBuilder.presentIn(world.catalog, project), {
        _key(world.catalog, 'Commande'),
      });
      expect(
        () => add(project, world.catalog, ['Commande'], const []),
        throwsFormatException,
      );
    });

    test('une règle partagée cite le nouvel objet et reste existante', () {
      var world = _world();
      final entries = world.catalog.domains.single;
      final shared = BusinessRuleSpec(
        id: 'r1',
        code: 'RG-001',
        title: 'Commande non vide',
        targetObjectIds: const ['o1', 'o2'],
      );
      final catalog = world.catalog.copyWith(
        domains: [
          entries.copyWith(
            contracts: entries.contracts!.withBusinessRules(
              _key(world.catalog, 'Facture').entryId,
              [shared],
            ),
          ),
        ],
      );
      final project = build(catalog, ['Commande'], const []);
      final next = ExistingChangeTracker.track(
        project,
        add(project, catalog, ['Facture'], const []),
      );
      final rule = next.businessRules.single;
      expect(
        rule.targetObjectIds,
        next.businessObjects.map((o) => o.id).toList(),
      );
      expect(
        next.activeFeature.implementationStateOf(rule.id),
        ImplementationState.existing,
      );
    });
  });

  group('Parcours', () {
    late Directory root;
    late SpecForgeController controller;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      root = Directory.systemTemp.createTempSync('delivered_feature_');
      controller = SpecForgeController(
        store: SpecProjectStore(root),
        domainCatalogStore: DomainCatalogStore(root),
      );
    });
    tearDown(() {
      controller.dispose();
      try {
        root.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows peut encore tenir l'index de recherche ouvert.
      }
    });

    testWidgets('compléter le projet ouvert, puis annuler', (tester) async {
      Finder key(String value) => find.byKey(ValueKey(value));
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final world = _world();
      final project = build(world.catalog, ['Commande'], [world.first]);
      await tester.runAsync(() async {
        await controller.store.saveProject(world.first);
        await controller.store.saveProject(project);
        await controller.updateDomainCatalog(world.catalog);
        await controller.openProject(project.id);
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BusinessObjectsEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> settle(bool Function() done) async {
        for (var i = 0; i < 300 && !done(); i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(done(), isTrue);
        await tester.pumpAndSettle();
      }

      await tester.ensureVisible(key('spec-objects-add-existing'));
      await tester.tap(key('spec-objects-add-existing'));
      await tester.pumpAndSettle();
      expect(find.text('Déjà dans le projet'), findsOneWidget);
      expect(key('project-from-domains-step-evolution'), findsNothing);
      await tester.tap(key('project-from-domains-check-sales'));
      await tester.pumpAndSettle();
      expect(find.text('1 objet, dont 1 existant'), findsOneWidget);
      await tester.tap(key('project-from-domains-next'));
      await settle(
        () => find.textContaining('Ventes v1').evaluate().isNotEmpty,
      );
      // Seul l'apport de Facture est compté.
      expect(find.text('1 exigence'), findsOneWidget);
      await tester.tap(key('project-from-domains-next'));
      await settle(
        () => find.textContaining('Recherche d’autres').evaluate().isEmpty,
      );
      expect(key('project-from-domains-concurrent'), findsNothing);
      await tester.tap(key('project-from-domains-create'));
      await settle(
        () => key('project-from-domains-dialog').evaluate().isEmpty,
      );
      expect(controller.project!.businessObjects, hasLength(2));
      expect(controller.project!.uxSpec.screens, hasLength(2));
      await tester.runAsync(controller.undo);
      expect(controller.project!.businessObjects, hasLength(1));
      expect(controller.project!.uxSpec.screens, hasLength(1));
    });

    testWidgets('choisir les acquis, créer puis relire', (tester) async {
      Finder key(String value) => find.byKey(ValueKey(value));
      await tester.binding.setSurfaceSize(const Size(1280, 1000));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final world = _world();
      await tester.runAsync(() async {
        // Le projet v2 a disparu du workspace.
        await controller.store.saveProject(world.first);
        await controller.updateDomainCatalog(world.catalog);
      });
      var opened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: IdeaLauncherView(
              controller: controller,
              onProjectActivated: () => opened = true,
            ),
          ),
        ),
      );
      Future<void> waitFor(bool Function() done) async {
        for (var i = 0; i < 400 && !done(); i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 5)),
          );
        }
        expect(done(), isTrue);
        await tester.pumpAndSettle();
      }

      await tester.ensureVisible(key('idea-launcher-from-domains-btn'));
      await tester.tap(key('idea-launcher-from-domains-btn'));
      await tester.pumpAndSettle();
      expect(key('project-from-domains-step-acquired'), findsNothing);
      await tester.tap(find.text('Commande'));
      await tester.pumpAndSettle();
      expect(key('project-from-domains-step-acquired'), findsOneWidget);

      final v1 = key(
        'project-from-domains-feature-proj_a-${world.first.activeFeatureId}',
      );
      await tester.tap(key('project-from-domains-next'));
      await waitFor(() => v1.evaluate().isNotEmpty);
      expect(find.textContaining('Ventes v1'), findsOneWidget);
      expect(find.text('1 exigence'), findsOneWidget);
      expect(find.textContaining('Indisponible'), findsOneWidget);

      // Refuser puis reprendre la feature change l'aperçu.
      await tester.tap(v1);
      await tester.pumpAndSettle();
      await tester.tap(key('project-from-domains-step-review'));
      await tester.pumpAndSettle();
      expect(find.text('Repris des features livrées'), findsNothing);
      await tester.tap(key('project-from-domains-step-acquired'));
      await tester.pumpAndSettle();
      await tester.tap(v1);
      await tester.pumpAndSettle();
      await tester.tap(key('project-from-domains-step-review'));
      await tester.pumpAndSettle();
      expect(find.text('Repris des features livrées'), findsOneWidget);

      await tester.tap(key('project-from-domains-create'));
      await waitFor(() => opened);
      final created = controller.project!;
      final loaded = (await tester.runAsync(
        () => SpecProjectStore(root).loadProject(created.id),
      ))!;
      expect(loaded.cahierDesCharges, created.cahierDesCharges);
      expect(loaded.uxSpec.screens, created.uxSpec.screens);
      expect(loaded.qaSpec.features, created.qaSpec.features);
      expect(loaded.implementationStates, created.implementationStates);
      expect(loaded.uxSpec.screens, hasLength(1));
      // La feature d'origine n'est pas touchée.
      final origin = (await tester.runAsync(
        () => SpecProjectStore(root).loadProject('proj_a'),
      ))!;
      expect(origin.activeFeature.status, SpecPortfolioStatus.delivered);
    });
  });
}
