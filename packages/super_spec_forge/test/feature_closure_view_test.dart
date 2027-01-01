import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

SpecForgeProject _project() => SpecForgeProject(
  id: 'proj_ui',
  name: 'Ventes en ligne',
  initialIdea: 'Idée',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  activeFeatureId: 'f1',
  initiatives: [
    SpecInitiative(
      id: 'i1',
      name: 'Commandes',
      features: [
        SpecFeatureSpec(
          id: 'f1',
          code: 'FEAT-01',
          name: 'Passer commande',
          status: SpecPortfolioStatus.validated,
          cahierDesCharges: SpecCahierDesCharges(
            functionalRequirements: [
              FunctionalRequirement(
                id: 'exf1',
                code: 'EXF-001',
                title: 'Saisir une commande',
              ),
            ],
          ),
          businessObjects: [
            BusinessObjectSpec(id: 'o1', name: 'Vente', technicalName: 'Sale'),
          ],
          businessRules: [
            BusinessRuleSpec(id: 'r1', code: 'RG-001', title: 'Stock positif'),
            BusinessRuleSpec(id: 'r2', code: 'RG-002', title: 'Remise bornée'),
          ],
          qaSpec: QaForgeSpec(
            features: [
              GherkinFeatureSpec(
                id: 'bdd',
                title: 'Règles',
                scenarios: [
                  GherkinScenarioSpec(
                    id: 's1',
                    title: 'Refus',
                    businessRuleIds: const ['RG-001'],
                  ),
                  GherkinScenarioSpec(
                    id: 's2',
                    title: 'Remise',
                    businessRuleIds: const ['RG-002'],
                  ),
                ],
              ),
            ],
            testRuns: {
              's1': QaTestRun(
                status: QaTestStatus.passed,
                ranAt: DateTime.utc(2026),
              ),
              's2': QaTestRun(
                status: QaTestStatus.failed,
                ranAt: DateTime.utc(2026),
              ),
            },
          ),
        ),
        SpecFeatureSpec(id: 'f2', code: 'FEAT-02', name: 'Annuler'),
      ],
    ),
  ],
);

void main() {
  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    dir = await Directory.systemTemp.createTemp('ssf_closure_ui_');
  });
  tearDown(() async {
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // Sous Windows, un fichier peut rester ouvert à la fin du test.
    }
  });

  Finder key(String value) => find.byKey(ValueKey(value));

  Future<SpecForgeController> open(
    WidgetTester tester, {
    SpecForgeMenuMode mode = SpecForgeMenuMode.lifecycle,
    Size size = const Size(1500, 1100),
    bool promoted = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late final SpecForgeController controller;
    await tester.runAsync(() async {
      // Créé en temps réel : la file d'écriture des stockages y est liée.
      controller = SpecForgeController(
        store: SpecProjectStore(dir),
        enableAutoSearchIndex: false,
      );
      final project = _project();
      await controller.store.saveProject(project);
      await controller.openProject(project.id);
      final catalog = DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom_sales',
            domainCode: 'sales',
            name: 'Ventes',
          ),
        ],
      );
      await controller.updateDomainCatalog(
        promoted
            ? SpecDesignPromoter.promote(
                project: project,
                catalog: catalog,
                choices: const [
                  ObjectPromotionChoice(
                    objectId: 'o1',
                    domainId: 'dom_sales',
                    contractType: 'model',
                  ),
                ],
              ).updatedCatalog
            : catalog,
      );
      await controller.upsertRunRequest(
        RunRequest(
          id: 'story',
          code: 'REQ-007',
          title: 'Livrer la commande',
          status: RunRequestStatus.inProgress,
          links: RunRequestLinks(projectId: project.id, featureId: 'f1'),
        ),
        scope: RequestsBacklogScope.build,
      );
    });
    addTearDown(controller.dispose);
    final menu = SpecForgeMenuModeController(initialMode: mode, persist: false);
    addTearDown(menu.dispose);
    await tester.pumpWidget(
      SuperSpecForgeApp(
        controller: controller,
        menuModeController: menu,
        restoreLastProject: false,
        persistPrism: false,
        persistPageVisibility: false,
      ),
    );
    await tester.pumpAndSettle();
    return controller;
  }

  Future<void> tap(WidgetTester tester, String value) async {
    await tester.ensureVisible(key(value));
    await tester.pumpAndSettle();
    await tester.tap(key(value));
    await tester.pumpAndSettle();
  }

  /// Touche [value] puis laisse aboutir les écritures disque.
  Future<void> tapAndSave(
    WidgetTester tester,
    String value,
    bool Function() until,
  ) async {
    await tester.ensureVisible(key(value));
    await tester.pumpAndSettle();
    await tester.tap(key(value));
    for (var i = 0; i < 400 && !until(); i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    expect(until(), isTrue, reason: 'écriture inachevée');
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> openPage(WidgetTester tester) async {
    await tap(tester, 'nav-section-deliver');
    await tap(tester, 'nav-link-feature_closure');
    expect(key('feature-closure-view'), findsOneWidget);
  }

  Future<void> choose(WidgetTester tester, String item, String verdict) async {
    final target = find.descendant(
      of: key('closure-item-$item'),
      matching: find.text(verdict),
    );
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String value) =>
      tester.widget<ButtonStyleButton>(key(value)).enabled;

  testWidgets('clore, relire puis rouvrir une feature', (tester) async {
    final controller = await open(tester);
    await openPage(tester);
    SpecFeatureSpec feature() => controller.project!.featureById('f1')!;

    // 1. Constater : la règle testée est proposée livrée, le reste non.
    expect(find.text('4 éléments, 3 à confirmer'), findsOneWidget);
    expect(find.text('Tests réussis · 1 test réussi'), findsOneWidget);
    expect(find.text('1 test en échec'), findsOneWidget);
    expect(enabled(tester, 'closure-next'), isFalse);
    // Le test en échec n'est pas confirmé en bloc.
    await tap(tester, 'closure-confirm-all');
    expect(find.text('4 éléments, 1 à confirmer'), findsOneWidget);
    await choose(tester, 'businessRule-r2', 'Reporté');
    expect(find.text('4 éléments, 0 à confirmer'), findsOneWidget);
    await tap(tester, 'closure-next');

    // 2. Domaines.
    expect(find.textContaining('Domaines concernés : Ventes'), findsOneWidget);
    expect(find.textContaining('Aucun écart'), findsOneWidget);
    await tap(tester, 'closure-next');

    // 3. Restes.
    expect(find.text('RG-002 · Remise bornée'), findsOneWidget);
    await tap(tester, 'closure-request-story');
    await tap(tester, 'closure-next');

    // 4. Confirmer.
    expect(find.text('3 livrés'), findsOneWidget);
    expect(find.text('1 reporté'), findsOneWidget);
    expect(find.textContaining('abandonné'), findsNothing);
    expect(find.textContaining('1 demande créée'), findsOneWidget);
    expect(find.text('Tout le domaine est livré'), findsOneWidget);
    expect(
      find.text('Comparer les prochaines évolutions à ce jalon'),
      findsOneWidget,
    );
    expect(find.textContaining('Déconseillé'), findsNothing);
    await tester.enterText(key('closure-note'), 'Version 1');
    await tester.pumpAndSettle();
    expect(feature().status, SpecPortfolioStatus.validated);
    await tapAndSave(
      tester,
      'closure-confirm',
      () => feature().status.isClosed && !controller.isClosingFeature,
    );

    // Constat relu à l'écran.
    expect(key('feature-closure-record'), findsOneWidget);
    expect(
      find.textContaining('Livrée le ${formatClosureDate(DateTime.now())}'),
      findsWidgets,
    );
    expect(find.text('Version 1'), findsOneWidget);
    expect(find.text('Reporté (1)'), findsOneWidget);
    expect(find.textContaining('Jalon figé : Ventes'), findsOneWidget);
    expect(
      controller
          .requestsCatalogFor(RequestsBacklogScope.build)
          .requestById('story')!
          .status,
      RunRequestStatus.resolved,
    );

    // Bandeau sur les pages de la feature.
    await tap(tester, 'nav-section-specify');
    await tap(tester, 'nav-link-wizard');
    expect(key('closed-feature-banner'), findsOneWidget);
    await tap(tester, 'closed-feature-open-record');
    expect(key('feature-closure-record'), findsOneWidget);

    // Rouvrir : annuler ne fait rien, confirmer remet en cours.
    await tap(tester, 'closure-reopen');
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(feature().status, SpecPortfolioStatus.delivered);
    await tap(tester, 'closure-reopen');
    await tapAndSave(
      tester,
      'closure-reopen-confirm',
      () => !feature().status.isClosed && !controller.isClosingFeature,
    );
    expect(feature().closures.single.isInForce, isFalse);
    expect(key('feature-closure-view'), findsOneWidget);
    // La saisie repart à zéro ; seul l'objet garde la preuve de sa livraison.
    expect(find.text('4 éléments, 2 à confirmer'), findsOneWidget);
  });

  testWidgets('les groupes se replient, se filtrent et gardent leur état', (
    tester,
  ) async {
    await open(tester);
    await openPage(tester);
    final proven = key('closure-item-businessRule-r1');
    final failing = key('closure-item-businessRule-r2');
    expect(proven, findsOneWidget);

    // Replié, un groupe dit encore ce qui reste à confirmer.
    await tap(tester, 'closure-group-businessRule');
    expect(failing, findsNothing);
    expect(
      find.descendant(
        of: key('closure-group-businessRule'),
        matching: find.text('1 à confirmer'),
      ),
      findsOneWidget,
    );

    // Le filtre déplie ce qu'il retient, et rien d'autre.
    await tap(tester, 'closure-only-unconfirmed');
    expect(failing, findsOneWidget);
    expect(proven, findsNothing);
    await tap(tester, 'closure-only-unconfirmed');
    expect(proven, findsOneWidget);

    // Traiter le dernier élément ne referme pas le groupe sous la souris.
    await choose(tester, 'businessRule-r2', 'Reporté');
    expect(failing, findsOneWidget);
    expect(
      find.descendant(
        of: key('closure-group-businessRule'),
        matching: find.text('Rien à confirmer'),
      ),
      findsOneWidget,
    );

    expect(find.text('Tout replier'), findsOneWidget);
    await tap(tester, 'closure-toggle-all');
    expect(failing, findsNothing);
    expect(key('closure-item-requirement-exf1'), findsNothing);
    await tap(tester, 'closure-toggle-all');
    expect(failing, findsOneWidget);
    expect(key('closure-item-requirement-exf1'), findsOneWidget);
  });

  testWidgets('une alerte se corrige ou s’accepte sans perdre la saisie', (
    tester,
  ) async {
    await open(tester, promoted: false);
    await openPage(tester);
    await tap(tester, 'closure-confirm-all');
    await choose(tester, 'businessRule-r2', 'Livré');
    await tap(tester, 'closure-next');
    expect(find.textContaining('ne figure dans aucun domaine'), findsOneWidget);
    expect(find.text('1 alerte à traiter'), findsOneWidget);
    expect(enabled(tester, 'closure-next'), isFalse);

    await tester.tap(find.text('Dispatcher l’objet'));
    await tester.pumpAndSettle();
    expect(find.byType(PromoteBusinessObjectsView), findsOneWidget);
    await tester.tap(find.byTooltip('Retour à la clôture'));
    await tester.pumpAndSettle();
    expect(find.text('1 alerte à traiter'), findsOneWidget);

    await tap(tester, 'closure-accept-0');
    expect(enabled(tester, 'closure-next'), isTrue);
  });

  testWidgets('abandonner exige un motif et rejette les demandes cochées', (
    tester,
  ) async {
    final controller = await open(tester);
    await openPage(tester);
    await tap(tester, 'closure-toggle-abandon');
    expect(find.text('Le motif est obligatoire'), findsOneWidget);
    await tester.enterText(key('closure-note'), 'Budget retiré');
    await tester.pumpAndSettle();
    expect(find.text('1 alerte à traiter'), findsOneWidget);
    expect(enabled(tester, 'closure-confirm'), isFalse);
    await tap(tester, 'closure-accept-0');
    await tap(tester, 'closure-request-story');
    await tapAndSave(
      tester,
      'closure-confirm',
      () =>
          controller.project!.activeFeature.status.isClosed &&
          !controller.isClosingFeature,
    );
    expect(
      controller.project!.activeFeature.status,
      SpecPortfolioStatus.abandoned,
    );
    expect(
      controller
          .requestsCatalogFor(RequestsBacklogScope.build)
          .requestById('story')!
          .status,
      RunRequestStatus.rejected,
    );
    expect(find.textContaining('Abandonnée le'), findsWidgets);
    expect(find.text('Budget retiré'), findsOneWidget);
  });

  testWidgets('l’avancement du projet mène aux features restantes', (
    tester,
  ) async {
    final controller = await open(tester);
    await openPage(tester);
    // La FEAT en cours est dans la barre du haut, et non répétée dans la page.
    expect(key('spec-appbar-feature-switcher'), findsOneWidget);
    expect(key('nav-feature-switcher'), findsNothing);
    expect(find.text('Projet : 0 feature close sur 2'), findsOneWidget);
    expect(key('closure-remaining-f1'), findsNothing);
    await tap(tester, 'closure-confirm-all');

    // Aller voir l'autre feature et revenir ne perd pas la saisie.
    Future<void> goTo(String id) => tapAndSave(
      tester,
      'closure-remaining-$id',
      () => controller.project!.activeFeatureId == id && !controller.isSaving,
    );
    await goTo('f2');
    // FEAT-02 est vide : elle ne peut pas être livrée.
    expect(
      find.text('Une feature vide ne peut pas être livrée'),
      findsOneWidget,
    );
    expect(enabled(tester, 'closure-next'), isFalse);
    await goTo('f1');
    expect(find.text('4 éléments, 1 à confirmer'), findsOneWidget);

    Future<void> setStatus(String id, SpecPortfolioStatus status) async {
      await tester.runAsync(
        () => controller.updateFeatureMetadata(featureId: id, status: status),
      );
      await tester.pumpAndSettle();
    }

    await setStatus('f2', SpecPortfolioStatus.abandoned);
    expect(find.text('Projet : 1 feature close sur 2'), findsOneWidget);
    expect(find.text('Il sera clos avec cette feature.'), findsOneWidget);
    expect(key('closure-remaining-f2'), findsNothing);
    await setStatus('f1', SpecPortfolioStatus.delivered);
    expect(find.text('Projet clos'), findsOneWidget);
  });

  testWidgets('accessible depuis le menu historique', (tester) async {
    await open(tester, mode: SpecForgeMenuMode.classic);
    await tap(tester, 'spec-link-feature_closure');
    expect(key('spec-appbar-feature-switcher'), findsOneWidget);
    expect(key('feature-closure-view'), findsOneWidget);
  });

  testWidgets('accessible depuis la recherche', (tester) async {
    await open(tester);
    await tap(tester, 'spec-forge-search-btn');
    await tester.enterText(key('spec-forge-command-input'), 'cloturer');
    await tester.pump();
    expect(key('command-page-feature_closure'), findsOneWidget);
  });

  testWidgets('l’accueil mène à la clôture puis au projet clos', (
    tester,
  ) async {
    final controller = await open(tester);
    String title() => tester.widget<Text>(key('home-hero-title')).data!;
    Future<void> goHome() => tap(tester, 'nav-section-home');

    await goHome();
    expect(title(), isNot('Clôturer la feature'));
    await tester.runAsync(
      () => controller.updateRunRequestStatus(
        'story',
        RunRequestStatus.resolved,
        scope: RequestsBacklogScope.build,
      ),
    );
    await tester.pumpAndSettle();
    expect(title(), 'Clôturer la feature');
    await tap(tester, 'home-hero-btn');
    expect(key('feature-closure-view'), findsOneWidget);

    // Partiellement livré : l'accueil propose l'autre feature et l'active.
    Future<void> setStatus(String id, SpecPortfolioStatus status) async {
      await tester.runAsync(
        () => controller.updateFeatureMetadata(featureId: id, status: status),
      );
      await tester.pumpAndSettle();
    }

    await setStatus('f1', SpecPortfolioStatus.delivered);
    await goHome();
    expect(title(), 'Passer à FEAT-02 · Annuler');
    expect(key('handoff-next-btn'), findsNothing);
    await tapAndSave(
      tester,
      'home-hero-btn',
      () => controller.project!.activeFeatureId == 'f2' && !controller.isSaving,
    );
    await tester.pumpAndSettle();
    expect(title(), 'Décrire le besoin');

    await setStatus('f2', SpecPortfolioStatus.abandoned);
    expect(title(), 'Projet clos');
    expect(find.text('Parcours terminé'), findsOneWidget);
    expect(find.text('Voir le constat'), findsOneWidget);

    // Rangé à part dans Mes projets, y compris relu depuis le disque.
    final listed = await tester.runAsync(
      () => SpecProjectStore(dir).listProjects(),
    );
    expect(listed!.single.isClosed, isTrue);
    await tap(tester, 'home-page-projects');
    expect(find.text('Projets clos (1)'), findsOneWidget);
    expect(key('idea-launcher-rename-proj_ui'), findsNothing);
    await tap(tester, 'idea-launcher-closed-projects');
    expect(key('idea-launcher-rename-proj_ui'), findsOneWidget);
    expect(find.text('Consulter'), findsOneWidget);
  });

  testWidgets('le domaine liste la feature livrée et ouvre son constat', (
    tester,
  ) async {
    final controller = await open(tester);
    await tester.runAsync(() async {
      final preparation = controller.prepareFeatureClosure('f1');
      final verdicts = {
        for (final item in preparation.items)
          item.key: ClosureVerdict.delivered,
      };
      await controller.closeFeature(
        'f1',
        FeatureClosureDecision(
          outcome: FeatureClosureOutcome.delivered,
          verdicts: verdicts,
          acceptedAlerts: preparation.alertsFor(verdicts),
          note: 'Version 1',
        ),
      );
      // Un autre projet est ouvert : le domaine garde la trace du premier.
      final other = SpecForgeProject.fromIdea(
        id: 'proj_other',
        name: 'Autre',
        idea: 'Idée',
      );
      await controller.store.saveProject(other);
      await controller.refreshRecentProjects();
      await controller.openProject('proj_other');
    });
    await tester.pumpAndSettle();

    await tap(tester, 'nav-section-architecture');
    await tap(tester, 'nav-link-domain_management');
    await tap(tester, 'domain-item-dom_sales');
    await tap(tester, 'domain-tab-delivered');
    expect(find.text('FEAT-01 · Passer commande'), findsOneWidget);
    expect(
      find.text(
        'Ventes en ligne, livrée le ${formatClosureDate(DateTime.now())}',
      ),
      findsOneWidget,
    );
    expect(find.text('Contrats : Sale'), findsOneWidget);
    expect(find.text('Version 1'), findsOneWidget);

    await tapAndSave(
      tester,
      'domain-delivered-open-proj_ui-f1',
      () => find.byKey(const ValueKey('feature-closure-record')).evaluate().isNotEmpty,
    );
    expect(controller.project!.id, 'proj_ui');
    expect(controller.project!.activeFeatureId, 'f1');

    // Les trois wizards s'ouvrent aussi, et Retour ramène à la liste.
    Future<void> backToDomain() async {
      await tester.tap(find.byTooltip('Retour au domaine'));
      await tester.pumpAndSettle();
      expect(find.text('FEAT-01 · Passer commande'), findsOneWidget);
    }

    await backToDomain();
    for (final (pageId, view) in [
      ('wizard', SpecWizardStepper),
      ('ux_wizard', UxWizardStepper),
      ('qa_wizard', QaWizardStepper),
    ]) {
      await tester.runAsync(() => controller.openProject('proj_other'));
      await tester.pumpAndSettle();
      await tapAndSave(
        tester,
        'domain-delivered-$pageId-proj_ui-f1',
        () => find.byType(view).evaluate().isNotEmpty,
      );
      expect(controller.project!.id, 'proj_ui');
      expect(controller.project!.activeFeatureId, 'f1');
      expect(key('closed-feature-banner'), findsOneWidget, reason: pageId);
      expect(find.textContaining('Lecture seule'), findsOneWidget);
      expect(key('closed-feature-chat-notice'), findsOneWidget);
      expect(find.byType(SpecChatComposer), findsNothing);
      expect(
        SpecForgePrismScope.of(tester.element(find.byType(view))).canEdit,
        isFalse,
      );
      await tester.pumpAndSettle();
      await backToDomain();
    }

    // Une écriture qui passerait quand même est refusée et signalée.
    await tester.runAsync(
      () => controller.updateFeatureMetadata(featureId: 'f1', name: 'Autre'),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Modification non enregistrée'), findsOneWidget);
    expect(controller.project!.activeFeature.name, 'Passer commande');

    // Projet supprimé : la trace reste, sans lien mort.
    await tester.runAsync(() => controller.deleteProject('proj_ui'));
    await tester.pumpAndSettle();
    await tap(tester, 'nav-section-architecture');
    await tap(tester, 'nav-link-domain_management');
    await tap(tester, 'domain-item-dom_sales');
    await tap(tester, 'domain-tab-delivered');
    expect(find.text('FEAT-01 · Passer commande'), findsOneWidget);
    expect(find.text('Projet supprimé'), findsOneWidget);
    expect(key('domain-delivered-open-proj_ui-f1'), findsNothing);
  });

  testWidgets('tient sur une fenêtre étroite', (tester) async {
    await open(tester, size: const Size(760, 900));
    await openPage(tester);
    await tap(tester, 'closure-confirm-all');
    await choose(tester, 'businessRule-r2', 'Reporté');
    for (var i = 0; i < 3; i++) {
      await tap(tester, 'closure-next');
      expect(tester.takeException(), isNull, reason: 'étape ${i + 2}');
    }
  });
}
