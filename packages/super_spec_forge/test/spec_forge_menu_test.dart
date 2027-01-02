import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('ssf_menu_test_');
  });

  tearDown(() async {
    // Sous Windows, une écriture interrompue par la fin du test peut garder un
    // fichier ouvert : le dossier temporaire est alors laissé au système.
    try {
      await tempDir.delete(recursive: true);
    } on FileSystemException {
      // Sans effet sur le résultat du test.
    }
  });

  List<DesignLinkSection> legacySections() => <DesignLinkSection>[
    ...const SpecLinksView().buildSections(),
    ...DesignLinksView.defaultSections,
    ...const BuildLinksView().buildSections(),
    ...const TestLinksView().buildSections(),
    ...const RunLinksView().buildSections(),
  ];

  test('chaque carte active du menu historique est dans le nouveau menu', () {
    final pages = <SpecForgeNavPage>[
      for (final section in SpecForgeNavSection.values) ...section.pages,
    ];
    final ids = pages.map((page) => page.id).toList();
    expect(ids.toSet().length, ids.length, reason: 'identifiants uniques');

    final items = legacySections().expand((section) => section.items);
    final active = items.where((i) => !i.isComingSoon).map((i) => i.id).toSet();
    final fromCards = pages
        .where(
          (page) => const <SpecForgeNavArea>{
            SpecForgeNavArea.spec,
            SpecForgeNavArea.design,
            SpecForgeNavArea.build,
            SpecForgeNavArea.run,
          }.contains(page.area),
        )
        .map((page) => page.id)
        .toSet();
    expect(fromCards, active);
  });

  test('les pages récentes sont mémorisées, la dernière en tête', () async {
    final writer = SpecForgeRecentPagesController();
    addTearDown(writer.dispose);
    for (final id in ['a', 'b', 'c', 'd', 'e', 'c']) {
      writer.record(id);
    }
    await Future<void>.delayed(const Duration(milliseconds: 20));

    final reader = SpecForgeRecentPagesController();
    addTearDown(reader.dispose);
    await reader.load();
    expect(reader.value, ['c', 'e', 'd', 'b']);
  });

  Future<({SpecForgeController controller, SpecForgeRecentPagesController recentPages})>
  pumpApp(
    WidgetTester tester, {
    bool withProject = true,
    SpecForgeProject? project,
    Size size = const Size(1600, 1000),
    SpecGitService? gitService,
    SpecForgePrismController? prism,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final store = SpecProjectStore(tempDir);
    final controller = SpecForgeController(store: store);
    addTearDown(controller.dispose);
    if (withProject) {
      final now = DateTime(2026);
      final opened =
          project ??
          SpecForgeProject(
            id: 'menu-project',
            name: 'Projet menu',
            initialIdea: 'Idée',
            createdAt: now,
            updatedAt: now,
          );
      await tester.runAsync(() async {
        await store.saveProject(opened);
        await controller.openProject(opened.id);
      });
    }
    final recentPages = SpecForgeRecentPagesController(persist: false);
    addTearDown(recentPages.dispose);
    await tester.pumpWidget(
      SuperSpecForgeApp(
        controller: controller,
        gitService: gitService,
        recentPagesController: recentPages,
        prismController: prism,
        restoreLastProject: false,
        persistPrism: false,
        persistPageVisibility: false,
      ),
    );
    await tester.pumpAndSettle();
    return (controller: controller, recentPages: recentPages);
  }

  /// Laisse aboutir les écritures disque réelles déclenchées par l'interface.
  Future<void> settleWithDisk(WidgetTester tester) async {
    // Chaque lecture ou écriture enchaînée consomme un tour.
    for (var i = 0; i < 80; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    // Pas de pumpAndSettle : l'indicateur d'enregistrement peut encore tourner.
    await tester.pump(const Duration(milliseconds: 500));
  }

  final lifecycleMenu = find.byKey(const ValueKey('spec-forge-lifecycle-menu'));
  Finder key(String value) => find.byKey(ValueKey(value));

  testWidgets('Reste à faire vient juste après Scénarios de test', (
    tester,
  ) async {
    await pumpApp(tester);
    await tester.tap(key('nav-section-specify'));
    await tester.pumpAndSettle();

    final scenarios = tester.getRect(key('nav-page-qa_wizard'));
    final remainingWork = tester.getRect(key('nav-page-remaining_work'));
    final evaluate = tester.getRect(key('nav-section-evaluate'));
    expect(remainingWork.top, greaterThanOrEqualTo(scenarios.bottom));
    expect(remainingWork.bottom, lessThanOrEqualTo(evaluate.top));
  });

  testWidgets('chaque rubrique s’ouvre et présente ses pages', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1800));
    for (final section in SpecForgeNavSection.values) {
      if (section == SpecForgeNavSection.home) continue;
      await tester.ensureVisible(key('nav-section-${section.name}'));
      await tester.pumpAndSettle();
      await tester.tap(key('nav-section-${section.name}'));
      await tester.pumpAndSettle();
      expect(tester.widget<Text>(key('nav-section-title')).data, section.label);
      for (final page in section.pages) {
        expect(key('nav-link-${page.id}'), findsOneWidget, reason: page.id);
      }
      expect(tester.takeException(), isNull, reason: section.name);
    }
  });

  test('seules les étapes du projet ont une teinte, toutes distinctes', () {
    for (final brightness in Brightness.values) {
      final tinted = <SpecForgeNavSection>[
        for (final section in SpecForgeNavSection.values)
          if (section.accentFor(brightness) != null) section,
      ];
      expect(tinted, SpecForgeJourney.trackedSections);
      expect(
        tinted.map((section) => section.accentFor(brightness)).toSet(),
        hasLength(tinted.length),
      );
    }
  });

  testWidgets('la teinte de l’étape suit la rubrique ouverte', (tester) async {
    await pumpApp(tester);
    ShapeBorder? barShape() =>
        tester.widget<AppBar>(find.byType(AppBar).first).shape;
    final pill = find.byKey(const ValueKey('nav-crumb-stage'));
    final accentBar = find.byKey(const ValueKey('nav-section-accent-bar'));

    for (final section in <SpecForgeNavSection>[
      ...SpecForgeJourney.trackedSections,
      SpecForgeNavSection.deliver,
    ]) {
      await tester.tap(find.byKey(ValueKey('nav-section-${section.name}')));
      await tester.pumpAndSettle();
      final brightness = Theme.of(tester.element(find.byType(AppBar).first))
          .brightness;
      final accent = section.accentFor(brightness);
      if (accent == null) {
        expect(barShape(), isNull);
        expect(pill, findsNothing);
        expect(accentBar, findsNothing);
      } else {
        expect((barShape()! as Border).bottom.color, accent);
        expect(
          find.descendant(of: pill, matching: find.text(section.label)),
          findsOneWidget,
        );
        expect(accentBar, findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('la citation de Brandolini apparaît dans Cadrer, pas Spécifier', (
    tester,
  ) async {
    await pumpApp(tester);
    final quote = find.text(SpecLinksView.quoteText);
    final author = find.text('— ${SpecLinksView.quoteAuthor}');

    await tester.tap(key('nav-section-frame'));
    await tester.pumpAndSettle();
    expect(quote, findsOneWidget);
    expect(author, findsOneWidget);

    await tester.tap(key('nav-section-specify'));
    await tester.pumpAndSettle();
    expect(quote, findsNothing);
    expect(author, findsNothing);
  });

  testWidgets('Concevoir sépare les entrées API et Front', (tester) async {
    await pumpApp(tester, size: const Size(1600, 1200));
    await tester.tap(key('nav-section-design'));
    await tester.pumpAndSettle();

    Finder heading(String label) =>
        find.descendant(of: lifecycleMenu, matching: find.text(label));
    final rows = <Finder>[
      heading('API'),
      key('nav-page-promote_to_design'),
      key('nav-page-models_contracts'),
      key('nav-page-value_objects'),
      key('nav-page-usecase_orchestration'),
      key('nav-page-inbound_entry_points'),
      key('nav-page-outbound_mapping'),
      heading('Front'),
      key('nav-page-front_presentation'),
      key('nav-page-front_navigation'),
      key('nav-page-bff_screens'),
      key('nav-page-front_design_system'),
    ];
    for (final row in rows) {
      expect(row, findsOneWidget);
    }
    final positions = rows.map((row) => tester.getTopLeft(row).dy).toList();
    expect(positions, orderedEquals([...positions]..sort()));

    for (final label in ['API', 'Front']) {
      expect(
        find.descendant(
          of: key('nav-cards-design-false'),
          matching: find.text(label),
        ),
        findsOneWidget,
      );
    }

    await tester.tap(key('nav-page-front_presentation'));
    await tester.pumpAndSettle();
    expect(find.byType(FrontendScreensViewsView), findsOneWidget);
    expect(heading('Front'), findsOneWidget);
  });

  testWidgets('les pages hors rôle restent consultables, sans édition', (
    tester,
  ) async {
    final prism = SpecForgePrismController(
      initialPrism: const SpecForgePrism(
        role: SpecForgeRole.product,
        infoLevel: SpecForgeInfoLevel.light,
      ),
      persist: false,
    );
    addTearDown(prism.dispose);
    final app = await pumpApp(tester, prism: prism, size: const Size(1660, 1100));

    await tester.tap(key('nav-section-design'));
    await tester.pumpAndSettle();
    final contracts = key('nav-page-models_contracts');
    expect(tester.widget<InkWell>(contracts).onTap, isNotNull);
    expect(
      find.descendant(
        of: contracts,
        matching: find.byTooltip('Lecture seule pour ce rôle'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: key('nav-link-models_contracts'),
        matching: find.byTooltip('Lecture seule pour ce rôle'),
      ),
      findsOneWidget,
    );
    expect(key('nav-read-only-front_presentation'), findsNothing);
    await tester.tap(contracts);
    await tester.pumpAndSettle();
    expect(find.byType(ModelsContractsView), findsOneWidget);
    expect(key('spec-forge-page-read-only'), findsOneWidget);
    final before = app.controller.project!;
    await expectLater(
      app.controller.updateProject(before.copyWith(name: 'Modification refusée')),
      throwsStateError,
    );
    expect(app.controller.project!.name, before.name);
    expect(prism.value.canEdit, isTrue);

    prism.setInfoLevel(SpecForgeInfoLevel.expert);
    await tester.pumpAndSettle();
    expect(key('spec-forge-page-read-only'), findsOneWidget);
    prism.setRole(SpecForgeRole.architect);
    await tester.pumpAndSettle();
    expect(key('spec-forge-page-read-only'), findsNothing);
    expect(
      app.controller.isActivePageReadOnlyForRole?.call(),
      isFalse,
    );
    await tester.runAsync(
      () => app.controller.updateProject(
        before.copyWith(name: 'Modification autorisée'),
      ),
    );
    expect(app.controller.project!.name, 'Modification autorisée');
  });

  testWidgets('FinOps reste consultable par Dev sans modifier les hypothèses', (
    tester,
  ) async {
    final prism = SpecForgePrismController(
      initialPrism: const SpecForgePrism(
        role: SpecForgeRole.dev,
        showAiChat: false,
      ),
      persist: false,
    );
    addTearDown(prism.dispose);
    final app = await pumpApp(tester, prism: prism, size: const Size(1660, 1100));
    await tester.tap(key('nav-section-evaluate'));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-page-cost_wizard'));
    await tester.pumpAndSettle();
    expect(key('cost-assumptions-editor-view'), findsOneWidget);
    expect(key('spec-forge-page-read-only'), findsOneWidget);
    final currency = key('cost-currency-dropdown');
    expect(tester.widget<DropdownButtonFormField<CostCurrency>>(currency).onChanged,
        isNull);
    expect(key('cost-import-enterprise-rates-btn'), findsNothing);

    final before = app.controller.effectiveCostProject!.costSpec;
    await app.controller.kickoffCostStageIfEmpty(before.currentStage);
    expect(app.controller.readOnlyPageRefusals.value, 1);
    expect(app.controller.effectiveCostProject!.costSpec, before);
    await tester.runAsync(
      () => app.controller.goToCostStage(
        CostForgeStage.buildWbs,
        validateCurrent: true,
        autoKickoffIfEmpty: true,
      ),
    );
    final consulted = app.controller.effectiveCostProject!.costSpec;
    expect(consulted.currentStage, CostForgeStage.buildWbs);
    for (final stage in CostForgeStage.values) {
      expect(consulted.stageStateFor(stage), before.stageStateFor(stage));
    }
    expect(app.controller.isSending, isFalse);
    await tester.runAsync(
      () => app.controller.goToCostStage(before.currentStage),
    );

    prism.setRole(SpecForgeRole.product);
    prism.setInfoLevel(SpecForgeInfoLevel.light);
    await tester.pumpAndSettle();
    expect(key('spec-forge-page-read-only'), findsNothing);
    expect(tester.widget<DropdownButtonFormField<CostCurrency>>(currency).onChanged,
        isNotNull);
    expect(key('cost-import-enterprise-rates-btn'), findsOneWidget);
  });

  testWidgets('le wizard UX reste consultable par Dev sans créer de parcours', (
    tester,
  ) async {
    final prism = SpecForgePrismController(
      initialPrism: const SpecForgePrism(role: SpecForgeRole.dev),
      persist: false,
    );
    addTearDown(prism.dispose);
    await pumpApp(tester, prism: prism, size: const Size(1660, 1100));
    await tester.tap(key('nav-section-specify'));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-page-ux_wizard'));
    await tester.pumpAndSettle();
    expect(key('spec-forge-ux-wizard-view'), findsOneWidget);
    expect(key('spec-forge-page-read-only'), findsOneWidget);
    final createJourney = key('ux-empty-create-journey-btn');
    expect(tester.widget<FilledButton>(createJourney).onPressed, isNull);

    prism.setRole(SpecForgeRole.product);
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(createJourney).onPressed, isNotNull);
  });

  testWidgets('Dispatcher les objets métier permet de changer de FEAT', (
    tester,
  ) async {
    final now = DateTime(2026);
    final app = await pumpApp(
      tester,
      project: SpecForgeProject(
        id: 'menu-project',
        name: 'Projet menu',
        initialIdea: 'Idée',
        createdAt: now,
        updatedAt: now,
        activeFeatureId: 'empty',
        initiatives: [
          SpecInitiative(
            id: 'orders',
            code: 'INIT-01',
            name: 'Commandes',
            features: [
              SpecFeatureSpec(id: 'empty', code: 'FEAT-01', name: 'À cadrer'),
              SpecFeatureSpec(
                id: 'sales',
                code: 'FEAT-02',
                name: 'Ventes',
                businessObjects: [
                  BusinessObjectSpec(
                    id: 'sale',
                    name: 'Vente',
                    technicalName: 'Sale',
                  ),
                ],
                businessRules: [
                  BusinessRuleSpec(
                    id: 'stock',
                    code: 'RG-01',
                    title: 'Vérifier le stock',
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
    await tester.tap(key('nav-section-design'));
    await tester.pumpAndSettle();

    final entry = key('nav-page-promote_to_design');
    final label = find.text('Dispatcher les objets métier');
    expect(find.descendant(of: entry, matching: label), findsOneWidget);

    await tester.tap(entry);
    await tester.pumpAndSettle();
    final breadcrumb = key('spec-forge-breadcrumb');
    expect(
      find.descendant(of: breadcrumb, matching: label),
      findsOneWidget,
    );
    final switcher = find.descendant(
      of: breadcrumb,
      matching: key('spec-appbar-feature-switcher'),
    );
    expect(switcher, findsOneWidget);
    expect(find.text('Aucun objet métier dans la FEAT active.'), findsOneWidget);

    await tester.tap(switcher);
    await tester.pumpAndSettle();
    await tester.tap(key('spec-appbar-feature-item-sales'));
    await settleWithDisk(tester);

    expect(app.controller.project!.activeFeatureId, 'sales');
    expect(key('promote-row-sale'), findsOneWidget);
    expect(find.text('Vérifier le stock'), findsOneWidget);
    expect(find.descendant(of: breadcrumb, matching: label), findsOneWidget);
    expect(
      find.descendant(of: switcher, matching: find.textContaining('FEAT-02')),
      findsOneWidget,
    );
  });

  testWidgets('Objets métier non dispatchés ouvre la FEAT et son objet', (
    tester,
  ) async {
    final now = DateTime(2026);
    final sale = BusinessObjectSpec(
      id: 'sale',
      name: 'Vente',
      technicalName: 'Sale',
    );
    final project = SpecForgeProject(
      id: 'dispatch',
      name: 'Boutique',
      initialIdea: 'Gérer les commandes et les retours',
      createdAt: now,
      updatedAt: now,
      activeFeatureId: 'sales',
      initiatives: [
        SpecInitiative(
          id: 'orders',
          code: 'INIT-01',
          name: 'Commandes',
          features: [
            SpecFeatureSpec(
              id: 'sales',
              code: 'FEAT-01',
              name: 'Ventes',
              businessObjects: [
                sale,
                BusinessObjectSpec(
                  id: 'invoice',
                  name: 'Facture',
                  technicalName: 'Invoice',
                ),
              ],
            ),
            SpecFeatureSpec(
              id: 'returns',
              code: 'FEAT-02',
              name: 'Retours',
              businessObjects: [
                sale,
                BusinessObjectSpec(
                  id: 'return',
                  name: 'Retour',
                  technicalName: 'Return',
                ),
              ],
            ),
          ],
        ),
      ],
    );
    final catalog = SpecDesignPromoter.promote(
      project: project,
      catalog: DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'sales',
            domainCode: 'sales',
            name: 'Ventes',
            contracts: DomainContracts.parse('models:\n  Invoice: model\n'),
          ),
        ],
      ),
      choices: const [
        ObjectPromotionChoice(
          objectId: 'sale',
          domainId: 'sales',
          contractType: 'model',
        ),
      ],
    ).updatedCatalog;
    final app = await pumpApp(tester, project: project);
    await tester.runAsync(() => app.controller.updateDomainCatalog(catalog));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-section-design'));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-page-promote_to_design'));
    await tester.pumpAndSettle();

    await tester.tap(key('spec-appbar-feature-switcher'));
    await tester.pumpAndSettle();
    final projectScope = key('spec-appbar-whole-project-scope-item');
    expect(
      find.descendant(
        of: projectScope,
        matching: find.text('Objets métier non dispatchés'),
      ),
      findsOneWidget,
    );
    await tester.tap(projectScope);
    await tester.pumpAndSettle();

    expect(app.controller.project!.activeFeatureId, 'sales');
    expect(find.text('FEAT-01 · Ventes'), findsOneWidget);
    expect(find.text('FEAT-02 · Retours'), findsOneWidget);
    expect(key('unpromoted-sales-sale'), findsNothing);
    expect(key('unpromoted-sales-invoice'), findsOneWidget);
    expect(key('unpromoted-returns-sale'), findsOneWidget);

    await tester.tap(key('unpromoted-returns-return'));
    await settleWithDisk(tester);

    expect(app.controller.project!.activeFeatureId, 'returns');
    expect(key('promote-detail-pane-return'), findsOneWidget);
    expect(
      tester.widget<Checkbox>(key('promote-check-return')).value,
      isFalse,
    );
    expect(find.text('Objets métier non dispatchés'), findsNothing);
    final reloaded = await tester.runAsync(
      () => SpecProjectStore(tempDir).loadProject(project.id),
    );
    expect(reloaded!.activeFeatureId, 'returns');
  });

  testWidgets('le Retour d’une page ramène à sa rubrique', (tester) async {
    await pumpApp(tester);
    await tester.tap(key('nav-section-specify'));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-link-wizard'));
    await tester.pumpAndSettle();
    expect(find.byType(SpecWizardStepper), findsOneWidget);
    expect(key('nav-section-title'), findsNothing);
    expect(key('spec-forge-appbar-menu-btn'), findsNothing);

    await tester.tap(key('spec-forge-appbar-back-btn'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<Text>(key('nav-section-title')).data,
      SpecForgeNavSection.specify.label,
    );
  });

  testWidgets('sans projet, une page de projet laisse l’écran en place', (
    tester,
  ) async {
    await pumpApp(tester, withProject: false);
    await tester.tap(key('nav-section-language'));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-page-company_glossary'));
    await tester.pumpAndSettle();
    expect(find.byType(CompanyGlossaryView), findsOneWidget);

    await tester.tap(key('nav-section-specify'));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-page-wizard'));
    await tester.pumpAndSettle();
    expect(find.byType(SpecWizardStepper), findsNothing);
    expect(key('nav-section-title'), findsOneWidget);
  });

  testWidgets('la feuille de route liste les fonctionnalités à venir', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(1600, 3000));
    await tester.tap(key('nav-section-tools'));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-page-roadmap'));
    await tester.pumpAndSettle();
    for (final item in legacySections().expand((s) => s.items)) {
      expect(
        key('nav-link-${item.id}'),
        item.isComingSoon ? findsOneWidget : findsNothing,
        reason: item.id,
      );
    }
  });

  testWidgets('le menu se réduit sur une fenêtre étroite', (tester) async {
    await pumpApp(tester, size: const Size(960, 700));
    expect(tester.getSize(lifecycleMenu).width, 64);
    await tester.tap(key('nav-collapse-btn'));
    await tester.pumpAndSettle();
    expect(tester.getSize(lifecycleMenu).width, 256);
    expect(tester.takeException(), isNull);
  });

  group('Recherche Ctrl+K', () {
    Future<void> pressCtrlK(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyK);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    final palette = key('spec-forge-command-palette');

    test('trouve une page par son ancien nom, sans accents', () {
      SpecForgeCommand command(String id, String label, String detail) =>
          SpecForgeCommand(
            id: id,
            label: label,
            detail: detail,
            kind: 'Page',
            icon: Icons.abc,
            onSelected: () {},
          );
      final commands = [
        command('a', 'Demandes', 'Exploitation'),
        command('b', 'Impact sur le SI', 'Évaluer'),
        command('c', 'Évaluer', 'Est-ce prêt ?'),
      ];
      expect(filterSpecForgeCommands(commands, 'EVALUER').map((c) => c.id), [
        'c',
        'b',
      ]);
      expect(filterSpecForgeCommands(commands, 'impact demandes'), isEmpty);
      expect(filterSpecForgeCommands(commands, '  '), commands);
    });

    testWidgets('s’ouvre une seule fois avec Ctrl+K', (tester) async {
      await pumpApp(tester);
      await pressCtrlK(tester);
      expect(palette, findsOneWidget);
      // Une boîte de dialogue ouverte garde l'usage de Ctrl+K.
      await pressCtrlK(tester);
      expect(palette, findsOneWidget);
    });

    testWidgets('ouvre une page par son ancien nom au clavier', (tester) async {
      await pumpApp(tester);
      await pressCtrlK(tester);
      await tester.enterText(key('spec-forge-command-input'), 'tjm abaques');
      await tester.pump();
      expect(key('command-page-enterprise_rates'), findsOneWidget);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      expect(palette, findsNothing);
      expect(find.byType(EnterpriseRateCardView), findsOneWidget);
    });

    testWidgets('ouvre l’étape choisie du wizard', (tester) async {
      final app = await pumpApp(tester);
      await tester.tap(key('spec-forge-search-btn'));
      await tester.pumpAndSettle();
      await tester.enterText(
        key('spec-forge-command-input'),
        'regles de gestion',
      );
      await tester.pump();
      await tester.tap(key('command-stage-wizard-businessRules'));
      await settleWithDisk(tester);
      expect(
        app.controller.project!.currentStage,
        SpecForgeStage.businessRules,
      );
      expect(find.byType(SpecWizardStepper), findsOneWidget);
    });
  });

  group('Accueil', () {
    SpecForgeProject project({
      Set<SpecForgeStage> validated = const <SpecForgeStage>{},
      List<BusinessRuleSpec> rules = const <BusinessRuleSpec>[],
    }) => SpecForgeProject(
      id: 'p',
      name: 'P',
      initialIdea: 'Idée',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      vision: SpecVision(
        ideaSummary: 'Un vrai besoin',
        problemStatement: 'Un problème',
      ),
      businessRules: rules,
      disabledSpecStages: SpecForgeStage.optionalStages.toSet(),
      stageStates: <SpecForgeStage, SpecStageState>{
        for (final stage in validated)
          stage: SpecStageState(
            stage: stage,
            status: SpecStageStatus.validated,
          ),
      },
    );

    test('l’étape actuelle suit la prochaine action puis le relais', () {
      SpecForgeNavSection? sectionOf(SpecForgeProject value) =>
          SpecForgeJourney(value).currentSection;
      expect(sectionOf(project()), SpecForgeNavSection.frame);
      final framed = project(validated: {SpecForgeStage.vision});
      expect(sectionOf(framed), SpecForgeNavSection.specify);

      SpecForgeProject handedTo(SpecFeatureHandoffStep step) =>
          framed.updateFeature(
            framed.activeFeature.copyWith(
              handoff: SpecFeatureHandoff(step: step),
            ),
          );
      expect(
        sectionOf(handedTo(SpecFeatureHandoffStep.architect)),
        SpecForgeNavSection.design,
      );
      expect(
        sectionOf(handedTo(SpecFeatureHandoffStep.taken)),
        SpecForgeNavSection.build,
      );
    });

    testWidgets('l’étape actuelle reste signalée depuis une autre étape', (
      tester,
    ) async {
      await pumpApp(tester);
      expect(find.byKey(const ValueKey('home-current-stage')), findsOneWidget);
      expect(find.text('Étape actuelle : Cadrer'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('nav-section-design')));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('nav-section-frame')),
          matching: find.text('Étape actuelle'),
        ),
        findsOneWidget,
      );
      expect(find.text('Étape actuelle'), findsOneWidget);
    });

    test('la prochaine action suit les étapes validées', () {
      final start = SpecForgeJourney(project()).nextAction;
      expect(start.stage, SpecForgeStage.vision);

      final framed = SpecForgeJourney(
        project(validated: {SpecForgeStage.vision}),
      );
      expect(framed.nextAction.stage, SpecForgeStage.specifications);
      expect(
        framed.progressOf(SpecForgeNavSection.frame),
        SpecForgeSectionProgress.done,
      );
      expect(
        framed.progressOf(SpecForgeNavSection.specify),
        SpecForgeSectionProgress.todo,
      );
      expect(
        framed.progressOf(SpecForgeNavSection.design),
        SpecForgeSectionProgress.todo,
      );
    });

    test('compte les règles actives sans condition ou sans effet', () {
      BusinessRuleSpec rule(String code, {String effect = '', bool? active}) =>
          BusinessRuleSpec(
            id: code,
            code: code,
            title: code,
            condition: 'Si',
            effect: effect,
            active: active ?? true,
          );
      final feature = project(
        rules: [
          rule('RG-1', effect: 'Alors'),
          rule('RG-2'),
          rule('RG-3', active: false),
        ],
      ).activeFeature;
      expect(SpecForgeJourney.incompleteRulesCount(feature), 1);
    });

    testWidgets('première visite sans projet, puis prochaine action', (
      tester,
    ) async {
      await pumpApp(tester, withProject: false);
      expect(
        tester.widget<Text>(key('home-hero-title')).data,
        'Découvrir SpecForge',
      );
      await tester.tap(key('home-hero-btn'));
      await tester.pumpAndSettle();
      expect(find.byType(SuperSpecForgeLandingView), findsOneWidget);
    });

    testWidgets('propose la prochaine action et mémorise les pages', (
      tester,
    ) async {
      final app = await pumpApp(tester);
      expect(
        tester.widget<Text>(key('home-hero-title')).data,
        'Décrire le besoin',
      );
      await tester.tap(key('home-hero-btn'));
      await settleWithDisk(tester);
      expect(find.byType(SpecWizardStepper), findsOneWidget);
      expect(app.recentPages.value, ['wizard']);

      await tester.tap(key('nav-section-home'));
      await tester.pumpAndSettle();
      expect(key('home-recent-wizard'), findsOneWidget);
    });

    testWidgets('chaque aide s’ouvre', (tester) async {
      await pumpApp(tester, size: const Size(1600, 1400));
      await tester.tap(key('nav-section-help'));
      await tester.pumpAndSettle();
      for (final id in const [
        'help_notions',
        'archimate_help',
        'help_context_map',
        'help_bdd_tdd',
        'help_costs',
      ]) {
        await tester.tap(key('nav-page-$id'));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget, reason: id);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsNothing, reason: id);
      }
    });
  });

  group('Assistant et Affichage', () {
    final assistant = key('spec-forge-assistant-btn');
    final panel = key('spec-forge-assistant-panel');

    testWidgets('l’assistant ouvre le chat de la page ou les questions', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(assistant);
      await tester.pumpAndSettle();
      expect(panel, findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(key('nav-section-specify'));
      await tester.pumpAndSettle();
      await tester.tap(key('nav-page-wizard'));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
      expect(find.byType(StageAiChatPane), findsOneWidget);
      await tester.tap(assistant);
      await tester.pumpAndSettle();
      expect(find.byType(StageAiChatPane), findsNothing);
      expect(panel, findsNothing);
      await tester.tap(assistant);
      await tester.pumpAndSettle();
      expect(find.byType(StageAiChatPane), findsOneWidget);
    });

    testWidgets('Affichage conserve tous les réglages du prisme', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(key('nav-section-specify'));
      await tester.pumpAndSettle();
      await tester.tap(key('nav-page-wizard'));
      await tester.pumpAndSettle();
      await tester.tap(key('spec-forge-prism-btn'));
      await tester.pumpAndSettle();
      expect(find.text('Affichage'), findsOneWidget);
      expect(key('spec-forge-prism-role-level-expert'), findsNothing);

      Future<void> tap(String id) async {
        await tester.ensureVisible(key(id));
        await tester.pumpAndSettle();
        await tester.tap(key(id));
        await tester.pumpAndSettle();
      }

      await tap('spec-forge-prism-role-dev');
      await tap('spec-forge-prism-level-expert');
      await tap('spec-forge-display-read-only');
      await tap('spec-forge-display-zoom-in');
      await tap('spec-forge-display-advanced');
      await tap('spec-forge-prism-role-level-expert');
      expect(find.text('Dev (Exp.) · Expert · Lecteur'), findsOneWidget);
      expect(find.text('102 %'), findsOneWidget);
      expect(key('spec-forge-prism-chat-ai-toggle'), findsOneWidget);

      await tap('spec-forge-display-page');
      expect(find.byType(SpecForgePageVisibilityTab), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Relais', () {
    SpecForgeProject projectWithIncompleteRule() => SpecForgeProject(
      id: 'relay',
      name: 'Relais',
      initialIdea: 'Idée',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      businessRules: [
        BusinessRuleSpec(
          id: 'r1',
          code: 'RG-1',
          title: 'Règle',
          condition: 'Si',
        ),
      ],
    );

    test('une donnée absente ou inconnue laisse la main à Produit', () {
      for (final raw in <Object?>[
        null,
        'dev',
        {'step': 'inconnu'},
      ]) {
        expect(SpecFeatureHandoff.fromJson(raw), SpecFeatureHandoff.initial);
      }
      final feature = SpecFeatureSpec.createDefault();
      expect(feature.toMetadataJson().containsKey('handoff'), isFalse);
      expect(feature.isDefaultMetadata, isTrue);
    });

    test(
      'survit au disque pour la feature initiale et les suivantes',
      () async {
        final store = SpecProjectStore(tempDir);
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        final project = projectWithIncompleteRule();
        await store.saveProject(project);
        await controller.openProject(project.id);
        final initial = controller.project!.activeFeature;
        final second = await controller.addFeature(
          initiativeId: controller.project!.initiatives.first.id,
          name: 'Retours',
        );
        final date = DateTime.utc(2026, 5, 4);
        const steps = SpecFeatureHandoffStep.values;
        for (final (id, step) in [
          (initial.id, steps[1]),
          (second!.id, steps[2]),
        ]) {
          await controller.updateFeatureMetadata(
            featureId: id,
            handoff: SpecFeatureHandoff(step: step, updatedAt: date),
          );
        }

        final reloaded = (await SpecProjectStore(tempDir)
            .loadProject(project.id))!;
        final first = reloaded.featureById(initial.id)!;
        expect(first.handoff.step, SpecFeatureHandoffStep.architect);
        expect(first.handoff.updatedAt, date);
        expect(first.status, initial.status);
        expect(
          reloaded.featureById(second.id)!.handoff.step,
          SpecFeatureHandoffStep.dev,
        );
      },
    );

    test('un projet à une seule feature conserve aussi son relais', () async {
      final store = SpecProjectStore(tempDir);
      final base = projectWithIncompleteRule();
      final initiative = base.initiatives.single;
      final moved = base.copyWith(
        initiatives: [
          initiative.copyWith(
            features: [
              initiative.features.single.copyWith(
                handoff: const SpecFeatureHandoff(
                  step: SpecFeatureHandoffStep.taken,
                ),
              ),
            ],
          ),
        ],
      );
      await store.saveProject(base);
      await store.saveProject(moved);
      final reloaded = await SpecProjectStore(tempDir).loadProject(base.id);
      expect(
        reloaded!.activeFeature.handoff.step,
        SpecFeatureHandoffStep.taken,
      );
    });

    testWidgets('avertit, transmet, change de rôle et renvoie', (tester) async {
      final app = await pumpApp(
        tester,
        project: projectWithIncompleteRule(),
        size: const Size(1600, 1400),
      );
      SpecFeatureHandoffStep step() =>
          app.controller.project!.activeFeature.handoff.step;
      Finder hero(String text) => find.descendant(
        of: find.byType(SpecForgeHomeView),
        matching: find.textContaining(text),
      );

      await tester.tap(key('handoff-next-btn'));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 règle incomplète'), findsOneWidget);
      await tester.tap(find.text('Compléter d’abord'));
      await tester.pumpAndSettle();
      expect(step(), SpecFeatureHandoffStep.product);

      await tester.tap(key('handoff-next-btn'));
      await tester.pumpAndSettle();
      await tester.tap(key('handoff-confirm-btn'));
      await settleWithDisk(tester);
      expect(step(), SpecFeatureHandoffStep.architect);
      // Le rôle par défaut est Architect : la feature lui revient.
      expect(hero('Transmise par Produit, avec 1 règle'), findsOneWidget);

      await tester.tap(key('handoff-next-btn'));
      await settleWithDisk(tester);
      expect(step(), SpecFeatureHandoffStep.dev);
      expect(hero('La main est au Dev'), findsOneWidget);
      await tester.tap(key('handoff-role-btn'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(hero('Transmise par Architecte'), findsOneWidget);

      await tester.tap(key('handoff-previous-btn'));
      await settleWithDisk(tester);
      expect(step(), SpecFeatureHandoffStep.architect);
    });

    testWidgets('en lecture seule, le relais ne peut pas être déplacé', (
      tester,
    ) async {
      await pumpApp(tester);
      await tester.tap(key('spec-forge-prism-btn'));
      await tester.pumpAndSettle();
      await tester.tap(key('spec-forge-display-read-only'));
      await tester.pumpAndSettle();
      expect(key('handoff-next-btn'), findsNothing);
      expect(key('home-hero-title'), findsOneWidget);
    });
  });

  testWidgets('la barre et le wizard tiennent à 1100 pixels', (tester) async {
    await pumpApp(tester, size: const Size(1100, 900));
    await tester.tap(key('nav-section-specify'));
    await tester.pumpAndSettle();
    await tester.tap(key('nav-link-wizard'));
    await tester.pumpAndSettle();
    expect(find.byType(SpecWizardStepper), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('l’accueil reste en haut d’une grande fenêtre', (tester) async {
    await pumpApp(tester, size: const Size(2000, 1800));
    final body = tester.getTopLeft(lifecycleMenu).dy;
    expect(tester.getTopLeft(key('spec-forge-home-view')).dy, body);
    expect(
      tester.getTopLeft(key('nav-feature-switcher')).dy,
      lessThan(body + 100),
    );
  });

  testWidgets('le compteur Git ne recouvre pas « Outils »', (tester) async {
    Future<void> pumpMenu(double width) async {
      tester.view.physicalSize = Size(width, 1200);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final prism = SpecForgePrismController(persist: false);
      addTearDown(prism.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: SpecForgePrismScope(
            controller: prism,
            child: Row(
              children: [
                SpecForgeLifecycleMenu(
                  activeSection: SpecForgeNavSection.home,
                  activePageId: null,
                  onOpenSection: (_) {},
                  onOpenPage: (_) {},
                  gitChangesCount: 1500,
                  isMcpRunning: true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await pumpMenu(1600);
    final count = tester.getRect(key('nav-git-count'));
    expect(count.left, greaterThan(tester.getRect(find.text('Outils')).right));
    expect(count.right, lessThanOrEqualTo(256));
    expect(find.text('MCP actif'), findsOneWidget);

    await pumpMenu(900);
    expect(key('nav-git-count'), findsNothing);
    expect(
      find.byTooltip(
        'Outils · 1500 fichiers avec des changements Git · MCP actif',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('le menu réduit s’ouvre au survol, par-dessus la page', (
    tester,
  ) async {
    await pumpApp(tester, size: const Size(1100, 900));
    final panel = key('spec-forge-lifecycle-menu-hover');
    Finder inPanel(String id) => find.descendant(of: panel, matching: key(id));
    final home = tester.getRect(key('spec-forge-home-view'));
    final rail = tester.getRect(lifecycleMenu);
    expect(rail.width, 64);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: const Offset(900, 500));
    addTearDown(mouse.removePointer);

    // L'ouverture commence aussitôt et s'anime, sans déplacer la page.
    final specify = tester.getCenter(key('nav-section-specify'));
    await mouse.moveTo(specify);
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.getSize(panel).width, allOf(greaterThan(64), lessThan(256)));
    expect(tester.getRect(key('spec-forge-home-view')), home);

    // Un clic pendant l'animation va à l'icône visée.
    await mouse.down(specify);
    await mouse.up();
    await tester.pumpAndSettle();
    expect(tester.getRect(panel).topLeft, rail.topLeft);
    expect(tester.getSize(panel), Size(256, rail.height));
    expect(inPanel('nav-page-wizard'), findsOneWidget);

    // Il reste ouvert sous une souris immobile.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(panel, findsOneWidget);

    // Il reste ouvert dans sa partie débordante et ses entrées agissent.
    await mouse.moveTo(tester.getCenter(inPanel('nav-section-home')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(inPanel('nav-section-home'));
    await tester.pumpAndSettle();
    expect(inPanel('nav-page-wizard'), findsNothing);
    expect(key('spec-forge-home-view'), findsOneWidget);

    await mouse.moveTo(const Offset(900, 500));
    await tester.pump(SpecForgeLifecycleMenu.hoverCloseDelay);
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(tester.getSize(lifecycleMenu).width, 64);

    // Le bouton du menu survolé le déplie pour de bon.
    await mouse.moveTo(rail.center);
    await tester.pumpAndSettle();
    await tester.tap(inPanel('nav-collapse-btn'));
    await tester.pumpAndSettle();
    expect(panel, findsNothing);
    expect(tester.getSize(lifecycleMenu).width, 256);
    expect(tester.takeException(), isNull);
  });

  testWidgets('le menu signale les commits à pousser et à récupérer', (
    tester,
  ) async {
    final service = SpecGitService(
      runner: (args, {required workingDirectory, environment}) async =>
          switch (args.first) {
            'rev-parse' => GitCommandResult(
              exitCode: 0,
              stdout: '$workingDirectory\n',
              stderr: '',
            ),
            'status' => const GitCommandResult(
              exitCode: 0,
              stdout: '## main...origin/main [ahead 2, behind 3]\n',
              stderr: '',
            ),
            _ => const GitCommandResult(exitCode: 0, stdout: '', stderr: ''),
          },
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpApp(tester, withProject: false, gitService: service);

    final sync = key('nav-git-sync');
    expect(find.descendant(of: sync, matching: find.text('↑2 ↓3')), findsOne);
    expect(key('nav-git-count'), findsNothing);
    expect(
      find.byTooltip(
        '2 commits à pousser (Push) · 3 commits à récupérer (Pull) · '
        'Ouvrir Versions',
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('le badge Git ne se rafraîchit que fenêtre visible', (tester) async {
    final commands = <List<String>>[];
    var status = const GitCommandResult(
      exitCode: 0,
      stdout: ' M project.json\n',
      stderr: '',
    );
    final service = SpecGitService(
      runner: (args, {required workingDirectory, environment}) async {
        commands.add(args);
        return switch (args.first) {
          'rev-parse' => GitCommandResult(
            exitCode: 0,
            stdout: '$workingDirectory\n',
            stderr: '',
          ),
          'status' => status,
          _ => const GitCommandResult(exitCode: 0, stdout: '', stderr: ''),
        };
      },
    );
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await pumpApp(tester, withProject: false, gitService: service);

    final badge = key('nav-git-count');
    final error = key('nav-git-status-error');
    Finder badgeText(String text) =>
        find.descendant(of: badge, matching: find.text(text));
    const poll = Duration(seconds: 10);
    expect(badgeText('1'), findsOneWidget);
    expect(commands, [
      ['rev-parse', '--show-toplevel'],
      ['status', '--porcelain=v1', '-b', '-uall'],
    ]);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    status = const GitCommandResult(
      exitCode: 0,
      stdout: 'MM project.json\n?? new.json\n',
      stderr: '',
    );
    await tester.pump(const Duration(seconds: 9));
    expect(badgeText('1'), findsOneWidget);
    expect(commands, hasLength(2));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(badgeText('2'), findsOneWidget);

    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    final commandsBeforeHide = commands.length;
    status = const GitCommandResult(
      exitCode: 128,
      stdout: '',
      stderr: 'fatal: status unavailable',
    );
    await tester.pump(poll * 3);
    expect(commands, hasLength(commandsBeforeHide));

    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pumpAndSettle();
    expect(commands, hasLength(commandsBeforeHide + 2));
    expect(badge, findsNothing);
    expect(error, findsOneWidget);

    status = const GitCommandResult(exitCode: 0, stdout: '', stderr: '');
    await tester.pump(poll);
    await tester.pump();
    expect(badge, findsNothing);
    expect(error, findsNothing);

    status = const GitCommandResult(
      exitCode: 0,
      stdout: ' M project.json\n',
      stderr: '',
    );
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(badgeText('1'), findsOneWidget);
    await tester.tap(badge);
    await tester.pumpAndSettle();
    expect(key('git-workspace-view'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    final commandsBeforeDispose = commands.length;
    await tester.pump(poll * 3);
    expect(commands, hasLength(commandsBeforeDispose));
  });

  testWidgets('le badge ignore le statut Git de l’ancien workspace', (
    tester,
  ) async {
    final firstStatus = Completer<GitCommandResult>();
    final secondStatus = Completer<GitCommandResult>();
    final inspectedWorkspaces = <String>[];
    final service = SpecGitService(
      runner: (args, {required workingDirectory, environment}) async {
        if (args.first == 'rev-parse') {
          return GitCommandResult(
            exitCode: 0,
            stdout: '$workingDirectory\n',
            stderr: '',
          );
        }
        inspectedWorkspaces.add(workingDirectory);
        return workingDirectory == tempDir.path
            ? firstStatus.future
            : secondStatus.future;
      },
    );
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    final app = await pumpApp(tester, withProject: false, gitService: service);
    final secondWorkspace = Directory(
      '${tempDir.path}${Platform.pathSeparator}b',
    );
    await tester.runAsync(() async {
      await app.controller.createWorkspace(secondWorkspace, name: 'Repo B');
    });
    await tester.pumpAndSettle();
    expect(app.controller.workspaceDirectory.path, secondWorkspace.path);
    expect(inspectedWorkspaces, [tempDir.path]);

    firstStatus.complete(
      const GitCommandResult(
        exitCode: 0,
        stdout: ' M old.json\n?? old2.json\n',
        stderr: '',
      ),
    );
    await tester.pumpAndSettle();
    final badge = key('nav-git-count');
    expect(badge, findsNothing);
    expect(inspectedWorkspaces, [tempDir.path, secondWorkspace.path]);
    secondStatus.complete(
      const GitCommandResult(exitCode: 0, stdout: '?? new.json\n', stderr: ''),
    );
    await tester.pumpAndSettle();
    expect(find.descendant(of: badge, matching: find.text('1')), findsOneWidget);
  });

  group('Sélecteur de feature', () {
    const longName = 'Création et qualification des commandes clients';
    SpecForgeProject manyFeatures() => SpecForgeProject(
      id: 'feats',
      name: 'Boutique',
      initialIdea: 'Idée',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      activeFeatureId: 'f1',
      initiatives: [
        SpecInitiative(
          id: 'i1',
          code: 'INIT-01',
          name: 'Commandes',
          features: [
            SpecFeatureSpec(id: 'f1', code: 'FEAT-01', name: longName),
            for (var i = 2; i <= 5; i++)
              SpecFeatureSpec(id: 'f$i', code: 'FEAT-0$i', name: 'Lot $i'),
          ],
        ),
        SpecInitiative(
          id: 'i2',
          code: 'INIT-02',
          name: 'Après-vente',
          features: [
            SpecFeatureSpec(id: 'f6', code: 'FEAT-06', name: 'Échanges'),
          ],
        ),
      ],
    );

    testWidgets('montre le nom complet, filtre et change de feature', (
      tester,
    ) async {
      final app = await pumpApp(tester, project: manyFeatures());
      final trigger = key('nav-feature-switcher');
      expect(
        find.descendant(of: trigger, matching: find.text(longName)),
        findsOneWidget,
      );
      expect(find.text('Feature en cours'), findsOneWidget);
      await tester.tap(key('nav-section-specify'));
      await tester.pumpAndSettle();
      expect(find.text('La main est à Produit'), findsOneWidget);
      expect(
        find.descendant(of: trigger, matching: find.text(longName)),
        findsOneWidget,
      );

      await tester.tap(trigger);
      await tester.pumpAndSettle();
      expect(find.text('INIT-01 · Commandes'), findsOneWidget);
      expect(find.textContaining('étapes validées'), findsNWidgets(6));

      await tester.enterText(key('nav-feature-search'), 'apres echanges');
      await tester.pumpAndSettle();
      expect(key('nav-feature-f1'), findsNothing);
      await tester.tap(key('nav-feature-f6'));
      await settleWithDisk(tester);
      expect(app.controller.project!.activeFeatureId, 'f6');
      expect(key('nav-feature-panel'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tient sur une fenêtre étroite', (tester) async {
      await pumpApp(
        tester,
        project: manyFeatures(),
        size: const Size(720, 600),
      );
      await tester.tap(key('nav-section-specify'));
      await tester.pumpAndSettle();
      await tester.tap(key('nav-feature-switcher'));
      await tester.pumpAndSettle();
      expect(key('nav-feature-panel'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(key('nav-feature-manage'));
      await tester.pumpAndSettle();
      expect(key('nav-feature-panel'), findsNothing);
      expect(find.byType(ProjectInitiativesView), findsOneWidget);
      // Cette page déborde déjà avec la police de test à cette largeur.
      tester.takeException();
    });

    testWidgets('remplace la feature du fil d’Ariane, libellé si la place', (
      tester,
    ) async {
      Future<String> labelAt(double width) async {
        await pumpApp(tester, project: manyFeatures(), size: Size(width, 900));
        await tester.tap(key('nav-section-specify'));
        await tester.pumpAndSettle();
        await tester.tap(key('nav-link-wizard'));
        await tester.pumpAndSettle();
        final switcher = key('spec-appbar-feature-switcher');
        expect(
          find.descendant(
            of: key('spec-forge-breadcrumb'),
            matching: switcher,
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: key('nav-crumb-1'),
            matching: find.textContaining('FEAT-01'),
          ),
          findsNothing,
        );
        return tester
            .widget<Text>(key('spec-appbar-feature-switcher-label'))
            .data!;
      }

      // La police de test est large : il faut une fenêtre très large.
      expect(await labelAt(2400), 'FEAT-01 · $longName');
      expect(await labelAt(1100), 'FEAT-01');
      expect(tester.takeException(), isNull);
    });
  });

  group('Reste à faire', () {
    ExampleMapStory story(String id, List<ExampleMapQuestion> questions) =>
        ExampleMapStory(
          id: id,
          code: id.toUpperCase(),
          title: id,
          questions: questions,
        );
    ImpactFindingSpec impact(
      String id, {
      ImpactLevel level = ImpactLevel.high,
    }) => ImpactFindingSpec(
      id: id,
      code: id.toUpperCase(),
      targetKind: ImpactTargetKind.service,
      targetId: 'billing',
      targetName: 'Facturation',
      impactLevel: level,
      rationale: 'Doit recevoir les annulations',
    );
    SpecFeatureSpec feature(
      String id, {
      List<ExampleMapQuestion> questions = const [],
      List<ImpactFindingSpec> impacts = const [],
      SpecPortfolioStatus status = SpecPortfolioStatus.draft,
    }) => SpecFeatureSpec(
      id: id,
      code: id.toUpperCase(),
      name: 'Feature $id',
      status: status,
      vision: SpecVision(ideaSummary: 'Besoin', problemStatement: 'Problème'),
      exampleMappings: [if (questions.isNotEmpty) story('em-$id', questions)],
      impactAnalysis: ImpactAnalysisSpec(findings: impacts),
      stageStates: {
        SpecForgeStage.vision: SpecStageState(
          stage: SpecForgeStage.vision,
          status: SpecStageStatus.validated,
        ),
      },
    );
    SpecForgeProject project() => SpecForgeProject(
      id: 'reste',
      name: 'Reste',
      initialIdea: 'Idée',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      activeFeatureId: 'f1',
      initiatives: [
        SpecInitiative(
          id: 'i1',
          code: 'INIT-01',
          name: 'Commandes',
          features: [
            feature(
              'f1',
              questions: const [
                ExampleMapQuestion(id: 'q0', question: 'Propre à F1 ?'),
                ExampleMapQuestion(id: 'q1', question: 'Qui est responsable ?'),
                ExampleMapQuestion(
                  id: 'q2',
                  question: 'Déjà tranchée ?',
                  resolved: true,
                ),
              ],
              impacts: [
                impact('imp1'),
                impact('imp2', level: ImpactLevel.low),
              ],
            ),
            feature(
              'f2',
              questions: const [
                ExampleMapQuestion(id: 'x', question: 'Qui est  responsable'),
              ],
            ),
            feature(
              'f3',
              status: SpecPortfolioStatus.archived,
              questions: const [
                ExampleMapQuestion(id: 'y', question: 'Archivée ?'),
              ],
            ),
          ],
        ),
      ],
    );
    ProjectAuditFinding finding(
      String id,
      ProjectAuditCategory category, {
      String code = 'X',
      String? title,
      CoherenceSeverity severity = CoherenceSeverity.warning,
    }) => ProjectAuditFinding(
      id: id,
      severity: severity,
      category: category,
      code: code,
      title: title ?? 'Constat : $id',
      description: '',
      featureId: 'f1',
    );

    test('regroupe une question commune et ignore ce qui est clos', () {
      final decisions = SpecPendingDecisions.of(project());
      expect(decisions.all, hasLength(3));
      expect(decisions.all.first.title, 'Qui est responsable ?');
      expect(decisions.all.first.featureIds, ['f1', 'f2']);
      expect(decisions.forFeature('f2'), hasLength(1));
      expect(decisions.all.whereType<SpecPendingImpact>(), hasLength(1));
    });

    test('trie les constats et tient compte du périmètre des écrans', () {
      final findings = [
        finding('a', ProjectAuditCategory.qa, title: 'Règle non testée : RG-1'),
        finding('b', ProjectAuditCategory.qa, title: 'Règle non testée : RG-2'),
        finding('c', ProjectAuditCategory.spec, code: 'COH-EM-001'),
        finding('d', ProjectAuditCategory.ux),
        finding(
          'e',
          ProjectAuditCategory.spec,
          severity: CoherenceSeverity.info,
        ),
      ];
      final base = project();
      final undecided = SpecRemainingWork.from(base, findings);
      expect(undecided.toComplete.single.label, 'Règle non testée');
      expect(undecided.toComplete.single.findings, hasLength(2));
      expect(SpecRemainingWork.countOf(undecided.remarks), 1);
      expect(undecided.undecidedScreenFindings, hasLength(1));

      final withScreens = SpecRemainingWork.from(
        base.copyWith(
          projectAudit: ProjectAuditSpec(
            screensScope: SpecScreensScope.inScope,
          ),
        ),
        findings,
      );
      expect(SpecRemainingWork.countOf(withScreens.toComplete), 3);
    });

    test('nomme la nature d’un constat sans son élément', () {
      expect(
        SpecRemainingWork.natureOf('Règle active non testée : RG-1'),
        'Règle active non testée',
      );
      expect(
        SpecRemainingWork.natureOf('3 hotspot(s) ouvert(s) dans Ventes'),
        'Hotspot(s) ouvert(s)',
      );
      expect(
        SpecRemainingWork.natureOf('2 hotspot(s) ouvert(s) dans « Ventes »'),
        'Hotspot(s) ouvert(s)',
      );
      expect(
        SpecRemainingWork.natureOf('[Cartes] GRAM-ES-EVT : trop court'),
        'Contrôle GRAM-ES-EVT',
      );
      expect(SpecRemainingWork.natureOf('Lexique vide'), 'Lexique vide');
    });

    test('réponses, arbitrages et périmètre sont enregistrés', () async {
      final store = SpecProjectStore(tempDir);
      final controller = SpecForgeController(store: store);
      addTearDown(controller.dispose);
      await store.saveProject(project());
      await controller.openProject('reste');
      final decisions = SpecPendingDecisions.of(controller.project!).all;
      await controller.answerPendingQuestion(
        decisions.first as SpecPendingQuestion,
        'L’équipe Ventes',
      );
      await controller.decidePendingImpact(
        decisions.whereType<SpecPendingImpact>().single,
        accepted: false,
      );
      await controller.setProjectScreensScope(SpecScreensScope.outOfScope);

      final reloaded = (await SpecProjectStore(tempDir).loadProject('reste'))!;
      expect(
        SpecPendingDecisions.of(reloaded).all.single.title,
        'Propre à F1 ?',
      );
      for (final id in ['f1', 'f2']) {
        expect(
          reloaded
              .featureById(id)!
              .exampleMappings
              .single
              .questions
              .where((q) => q.answer == 'L’équipe Ventes'),
          hasLength(1),
          reason: id,
        );
      }
      final findings = reloaded.featureById('f1')!.impactAnalysis.findings;
      expect(findings.first.status, ImpactDecisionStatus.rejected);
      expect(findings.last.status, ImpactDecisionStatus.proposed);
      expect(reloaded.projectAudit.screensScope, SpecScreensScope.outOfScope);
      // Le reste de l'audit partage la même sauvegarde.
      await controller.acknowledgeProjectAuditFindings(['c1', 'c2']);
      await controller.updateProjectAuditDecision(
        decision: ProjectAuditDecision.go,
      );
      final audit = (await SpecProjectStore(tempDir).loadProject('reste'))!
          .projectAudit;
      expect(audit.acknowledgedFindingIds, {'c1', 'c2'});
      expect(audit.decision, ProjectAuditDecision.go);
      await controller.undo();
      await controller.undo();

      // Une réponse commune s'annule en une seule fois.
      await controller.undo();
      await controller.undo();
      await controller.undo();
      expect(SpecPendingDecisions.of(controller.project!).all, hasLength(3));
    });

    testWidgets('se répond depuis la vue et met l’accueil à jour', (
      tester,
    ) async {
      final app = await pumpApp(
        tester,
        project: project(),
        size: const Size(1600, 1600),
      );
      expect(
        tester.widget<Text>(key('home-hero-title')).data,
        '3 décisions à prendre sur cette feature',
      );
      await tester.tap(key('home-hero-btn'));
      await tester.pumpAndSettle();
      expect(find.byType(SpecRemainingWorkView), findsOneWidget);
      expect(
        find.descendant(
          of: key('nav-decisions-count'),
          matching: find.text('3'),
        ),
        findsOneWidget,
      );

      final shared = SpecPendingDecisions.questionKey('Qui est responsable ?');
      await tester.tap(key('answer-$shared'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(key('remaining-work-save-answer'))
            .onPressed,
        isNull,
      );
      await tester.enterText(key('remaining-work-answer'), 'Ventes');
      await tester.pump();
      await tester.tap(key('remaining-work-save-answer'));
      await settleWithDisk(tester);
      expect(key('decision-$shared'), findsNothing);
      expect(
        SpecPendingDecisions.of(app.controller.project!).all,
        hasLength(2),
      );

      await tester.tap(key('remaining-work-tab-complete'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(key('remaining-work-tab-clean'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    });

    testWidgets('chaque constat s’ignore séparément', (tester) async {
      final ignored = <String>[];
      Future<void> pumpView({required bool canEdit}) => tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpecRemainingWorkView(
              project: project(),
              work: SpecRemainingWork.from(project(), [
                finding('a', ProjectAuditCategory.spec, title: 'Écart : a'),
                finding('b', ProjectAuditCategory.spec, title: 'Écart : b'),
              ]),
              onOpenFinding: (_) => fail('Ignorer ne doit pas ouvrir'),
              onIgnore: canEdit
                  ? (findings) => ignored.addAll(findings.map((f) => f.id))
                  : null,
            ),
          ),
        ),
      );
      await pumpView(canEdit: true);
      await tester.tap(key('remaining-work-tab-complete'));
      await tester.pumpAndSettle();
      await tester.tap(key('work-group-Écart'));
      await tester.pumpAndSettle();
      await tester.tap(key('ignore-finding-b'));
      expect(ignored, ['b']);

      await pumpView(canEdit: false);
      expect(
        tester.widget<ButtonStyleButton>(key('ignore-finding-b')).onPressed,
        isNull,
      );
    });

    testWidgets('en lecture seule, aucune décision n’est modifiable', (
      tester,
    ) async {
      await pumpApp(tester, project: project(), size: const Size(1100, 900));
      await tester.tap(key('spec-forge-prism-btn'));
      await tester.pumpAndSettle();
      await tester.tap(key('spec-forge-display-read-only'));
      await tester.pumpAndSettle();
      await tester.tap(key('spec-forge-prism-close-btn'));
      await tester.pumpAndSettle();
      await tester.tap(key('home-hero-btn'));
      await tester.pumpAndSettle();
      final shared = SpecPendingDecisions.questionKey('Qui est responsable ?');
      expect(
        tester.widget<ButtonStyleButton>(key('answer-$shared')).onPressed,
        isNull,
      );
      expect(tester.takeException(), isNull);
    });
  });

  group('Écrans et partages par feature', () {
    SpecForgeProject project() => SpecForgeProject(
      id: 'ecrans',
      name: 'Écrans',
      initialIdea: 'Idée',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
      activeFeatureId: 'f1',
      initiatives: [
        SpecInitiative(
          id: 'i1',
          code: 'INIT-01',
          name: 'Commandes',
          features: [
            for (final id in ['f1', 'f2', 'f3'])
              SpecFeatureSpec(
                id: id,
                code: id.toUpperCase(),
                name: 'Feature $id',
                businessObjects: [
                  BusinessObjectSpec(
                    id: 'vente',
                    name: 'Vente',
                    technicalName: 'Sale',
                  ),
                  if (id == 'f3')
                    BusinessObjectSpec(
                      id: 'seul',
                      name: 'Propre',
                      technicalName: 'Own',
                    ),
                ],
              ),
          ],
        ),
      ],
    );

    test('un objet commun à trois features ne forme qu’un partage', () {
      final value = project();
      final groups = SharedObjectGroup.fromSummary(
        value,
        CrossFeatureObjectAnalyzer.analyzePortfolio(value),
      );
      expect(groups.single.name, 'Vente');
      expect(groups.single.featureIds, ['f1', 'f2', 'f3']);
      expect(groups.single.needsReview, isFalse);
    });

    test('le choix de la feature prime sur celui du projet', () {
      final base = project().copyWith(
        projectAudit: ProjectAuditSpec(
          screensScope: SpecScreensScope.outOfScope,
        ),
      );
      final own = base.activeFeature.copyWith(
        screensScope: SpecScreensScope.inScope,
      );
      expect(base.screensScopeOf(own), SpecScreensScope.inScope);
      expect(
        base.screensScopeOf(base.featureById('f2')!),
        SpecScreensScope.outOfScope,
      );

      final findings = [
        for (final id in ['f1', 'f2'])
          ProjectAuditFinding(
            id: id,
            severity: CoherenceSeverity.warning,
            category: ProjectAuditCategory.ux,
            code: 'UX',
            title: 'Écran manquant',
            description: '',
            featureId: id,
          ),
      ];
      final work = SpecRemainingWork.from(base.updateFeature(own), findings);
      expect(work.toComplete.single.findings.single.featureId, 'f1');
      expect(work.excludedScreenFindings.single.featureId, 'f2');
    });

    testWidgets('se déclare sur la fiche et survit au disque', (tester) async {
      final app = await pumpApp(
        tester,
        project: project(),
        size: const Size(1700, 1300),
      );
      await tester.tap(key('nav-section-frame'));
      await tester.pumpAndSettle();
      await tester.tap(key('nav-page-initiatives'));
      await tester.pumpAndSettle();
      expect(key('portfolio-open-wizard-cost'), findsNothing);
      expect(key('portfolio-feature-screens-f1'), findsNothing);

      await tester.tap(find.text('Sans écran'));
      await settleWithDisk(tester);
      expect(
        app.controller.project!.activeFeature.screensScope,
        SpecScreensScope.outOfScope,
      );
      expect(key('portfolio-feature-screens-f1'), findsOneWidget);
      expect(find.textContaining('déclarée sans écran'), findsOneWidget);
      final reloaded = await tester.runAsync(
        () => SpecProjectStore(tempDir).loadProject('ecrans'),
      );
      expect(reloaded!.activeFeature.screensScope, SpecScreensScope.outOfScope);

      await tester.tap(key('portfolio-wizard-step-sharing'));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(PortfolioSharingView), findsOneWidget);
      expect(find.text('1 objet partagé'), findsOneWidget);

      await tester.tap(key('nav-section-specify'));
      await tester.pumpAndSettle();
      InkWell entry(String id) => tester.widget<InkWell>(key('nav-page-$id'));
      expect(entry('ux_wizard').onTap, isNull);
      expect(find.byTooltip('Sans objet pour F1'), findsOneWidget);
      expect(entry('qa_wizard').onTap, isNotNull);
      expect(tester.takeException(), isNull);
    });
  });

  group('Statut d’une feature importée', () {
    SpecFeatureSpec feature({
      SpecPortfolioStatus status = SpecPortfolioStatus.inProgress,
      bool resolved = true,
      Set<SpecForgeStage> disabled = const {},
      Set<SpecForgeStage> open = const {},
    }) => SpecFeatureSpec(
      id: 'f',
      code: 'FEAT-01',
      name: 'Commandes',
      status: status,
      disabledSpecStages: {
        SpecForgeStage.eventStorming,
        SpecForgeStage.impactAnalysis,
        ...disabled,
      },
      vision: SpecVision(ideaSummary: 'Besoin', problemStatement: 'Problème'),
      cahierDesCharges: SpecCahierDesCharges(
        functionalRequirements: [
          FunctionalRequirement(id: 'e', code: 'EXF-1', title: 'Exigence'),
        ],
      ),
      businessObjects: [
        BusinessObjectSpec(id: 'o', name: 'Vente', technicalName: 'Sale'),
      ],
      businessRules: [BusinessRuleSpec(id: 'r', code: 'RG-1', title: 'Règle')],
      exampleMappings: [
        ExampleMapStory(
          id: 'em',
          code: 'EM-1',
          title: 'Atelier',
          questions: [
            ExampleMapQuestion(id: 'q', question: 'Qui ?', resolved: resolved),
          ],
        ),
      ],
      stageStates: {
        for (final stage in SpecFeatureSpec.featureScopedStages)
          if (!open.contains(stage))
            stage: SpecStageState(
              stage: stage,
              status: SpecStageStatus.validated,
            ),
      },
    );

    test('« En cours » devient « Validée » quand tout est fait', () {
      expect(feature().effectiveStatus, SpecPortfolioStatus.validated);
      expect(feature().blockingReason, isNull);
      final initiative = SpecInitiative(
        id: 'i',
        code: 'INIT-01',
        name: 'I',
        status: SpecPortfolioStatus.inProgress,
        features: [feature()],
      );
      expect(initiative.effectiveStatus, SpecPortfolioStatus.validated);
    });

    test('une question ouverte ou une étape restante la retient', () {
      final waiting = feature(
        resolved: false,
        open: {SpecForgeStage.reviewExport},
      );
      expect(waiting.effectiveStatus, SpecPortfolioStatus.inProgress);
      expect(
        waiting.blockingReason,
        '1 étape à valider, 1 question à trancher',
      );
      // Une étape désactivée n'attend plus de réponse.
      expect(
        feature(
          resolved: false,
          disabled: {SpecForgeStage.exampleMapping},
        ).effectiveStatus,
        SpecPortfolioStatus.validated,
      );
    });

    test('un statut choisi à la main est respecté', () {
      for (final status in [
        SpecPortfolioStatus.validated,
        SpecPortfolioStatus.archived,
      ]) {
        final value = feature(status: status, resolved: false);
        expect(value.effectiveStatus, status);
        expect(value.blockingReason, isNull);
      }
    });
  });
}
