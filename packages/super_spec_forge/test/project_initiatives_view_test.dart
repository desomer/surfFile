import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_portfolio_store'));

  final Map<String, SpecForgeProject> _projects = {};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
    if (_lastActiveId == projectId) _lastActiveId = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in _projects.values)
      SpecProjectSummary(
        id: p.id,
        name: p.name,
        initialIdea: p.initialIdea,
        currentStage: p.currentStage,
        updatedAt: p.updatedAt,
        objectCount: p.allFeatures.fold<int>(
          0,
          (s, f) => s + f.businessObjects.length,
        ),
        ruleCount: p.allFeatures.fold<int>(
          0,
          (s, f) => s + f.businessRules.length,
        ),
        initiativeCount: p.initiatives.length,
        specFeatureCount: p.totalFeatureCount,
        activeFeatureName: p.activeFeature.name,
      ),
  ];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryGlossaryStore extends CompanyGlossaryStore {
  _MemoryGlossaryStore() : super(Directory('memory_portfolio_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryDictStore extends ModelDictionaryStore {
  _MemoryDictStore() : super(Directory('memory_portfolio_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryDomainStore extends DomainCatalogStore {
  _MemoryDomainStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_portfolio_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryRateCardStore extends EnterpriseRateCardStore {
  _MemoryRateCardStore() : super(Directory('memory_portfolio_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _FakePortfolioAiService implements SpecAiService {
  final List<String> receivedPrompts = <String>[];
  final List<SpecForgeStage> receivedStages = <SpecForgeStage>[];

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}

  @override
  Stream<GeminiStreamEvent> streamTurn({
    required SpecForgeStage stage,
    required String prompt,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<Map<String, Object?>>? conversationContents,
    bool enforceJsonResponse = true,
    String? systemInstructionOverride,
    String? staticGuideOverride,
  }) async* {
    receivedStages.add(stage);
    receivedPrompts.add(prompt);
    final Map<String, Object?> payload;
    if (systemInstructionOverride ==
        PortfolioSlicingAiAgent.systemInstruction) {
      payload = <String, Object?>{
        'message':
            'Voici un découpage en 2 initiatives et 3 features verticales.',
        'askUser': null,
        'specPatch': <String, Object?>{
          'replaceDefaultPlaceholder': true,
          'activeFeatureId': 'feat_reservations',
          'initiatives': [
            {
              'id': 'init_flotte',
              'code': 'INIT-01',
              'name': 'Socle Flotte & Réservations',
              'priority': 'must',
              'features': [
                {
                  'id': 'feat_parc',
                  'code': 'FEAT-01',
                  'name': 'Parc véhicules',
                  'description': 'Inventaire et cartes grises.',
                  'targetRelease': 'MVP',
                  'priority': 'must',
                },
                {
                  'id': 'feat_reservations',
                  'code': 'FEAT-02',
                  'name': 'Réservations collaborateurs',
                  'description': 'Prêt de véhicule et check-in/out.',
                  'targetRelease': 'MVP',
                  'priority': 'must',
                },
              ],
            },
            {
              'id': 'init_finances',
              'code': 'INIT-02',
              'name': 'Refacturation analytique',
              'priority': 'should',
              'features': [
                {
                  'id': 'feat_refact',
                  'code': 'FEAT-03',
                  'name': 'Ventilation par centre de coût',
                  'targetRelease': 'Lot 2',
                  'priority': 'should',
                },
              ],
            },
          ],
        },
      };
    } else {
      payload = <String, Object?>{
        'message': 'Complément de lexique ajouté pour la feature active.',
        'askUser': null,
        'specPatch': <String, Object?>{
          'lexicon': <String, Object?>{
            'terms': [
              {
                'id': 'term_carte_grise',
                'term': 'Carte grise',
                'definition': 'Certificat d’immatriculation associé à un véhicule du parc.',
                'domain': 'Parc véhicules',
              },
            ],
          },
        },
      };
    }
    final encoded = jsonEncode(payload);
    yield GeminiStreamEvent(
      deltaText: encoded,
      accumulatedText: encoded,
      isDone: true,
      usedContextCache: false,
    );
  }
}

Finder _appBarText(String title) =>
    find.descendant(of: find.byType(AppBar), matching: find.text(title));

void main() {
  testWidgets(
    'Parcours complet : Menu Spec -> Projets -> Initiatives & Features (découpage IA + CRUD) -> ouverture des 4 Wizards -> Retour hiérarchique & sélecteur AppBar',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fakeAi = _FakePortfolioAiService();
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        aiService: fakeAi,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      // 1. La carte « Initiatives & Features » est présente dans le menu Spec juste après « Projets ».
      expect(
        find.byKey(const ValueKey('spec-link-initiatives')),
        findsOneWidget,
      );
      expect(find.text(SpecLinksView.initiativesLabel), findsOneWidget);

      // 2. Création d'un projet depuis Projets via « Créer & découper en Initiatives / Features ».
      await tester.tap(find.byKey(const ValueKey('spec-link-projects')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).at(0), 'AutoFleet');
      await tester.enterText(
        find.byType(TextField).at(1),
        'Suivi d’une flotte automobile et réservations collaborateurs',
      );
      await tester.pump();

      final openInitiativesBtn = find.byKey(
        const ValueKey('idea-launcher-open-initiatives-btn'),
      );
      await tester.ensureVisible(openInitiativesBtn);
      await tester.pumpAndSettle();
      await tester.tap(openInitiativesBtn);
      await tester.pumpAndSettle();

      // 3. On arrive sur la page intermédiaire ProjectInitiativesView.
      expect(
        find.byKey(const ValueKey('spec-project-initiatives-view')),
        findsOneWidget,
      );
      expect(
        _appBarText('Spec › AutoFleet › Initiatives & Features'),
        findsOneWidget,
      );

      // 4. Lancement du découpage produit via le Chat IA depuis l'étape 1 (Brief).
      expect(
        find.byKey(const ValueKey('portfolio-wizard-stepper')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('portfolio-chat-kickoff-btn')),
      );
      await tester.pumpAndSettle();

      expect(controller.project!.initiatives.length, 2);
      expect(controller.project!.totalFeatureCount, 3);
      expect(controller.project!.activeFeatureId, 'feat_reservations');

      // Le chargement du découpage par l'IA force automatiquement le passage à l'étape 2 (Initiatives & Features).
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('portfolio-feature-tile-feat_reservations')),
        findsOneWidget,
      );

      // 5. Ajout manuel d'une feature via le bouton « + Feature ».
      await tester.tap(find.byKey(const ValueKey('portfolio-add-feature-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('portfolio-feature-name-field')),
        'Alertes contrôle technique',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('portfolio-feature-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(controller.project!.totalFeatureCount, 4);
      expect(
        controller.project!.activeFeature.name,
        'Alertes contrôle technique',
      );

      // Resélectionner FEAT-02 dans l'arbre.
      await tester.tap(
        find.byKey(const ValueKey('portfolio-feature-tile-feat_reservations')),
      );
      await tester.pumpAndSettle();
      expect(controller.project!.activeFeatureId, 'feat_reservations');

      // 6. Ouverture du Wizard Spec depuis la carte de la feature active.
      final specCard = find.byKey(const ValueKey('portfolio-open-wizard-spec'));
      await tester.ensureVisible(specCard);
      await tester.pumpAndSettle();
      await tester.tap(specCard);
      await tester.pumpAndSettle();

      expect(
        _appBarText(
          'Cadrage & Acteurs — FEAT-02 · Réservations collaborateurs (AutoFleet)',
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('spec-appbar-feature-switcher')),
        findsOneWidget,
      );

      // 7. Changement rapide de feature active directement depuis le menu de l'AppBar.
      await tester.tap(
        find.byKey(const ValueKey('spec-appbar-feature-switcher')),
      );
      await tester.pumpAndSettle();
      final featureMenuItem = find.byKey(
        const ValueKey('spec-appbar-feature-item-feat_parc'),
      );
      expect(tester.getSize(featureMenuItem).width, greaterThanOrEqualTo(420));
      await tester.tap(featureMenuItem);
      await tester.pumpAndSettle();

      expect(controller.project!.activeFeatureId, 'feat_parc');
      expect(
        _appBarText('Cadrage & Acteurs — FEAT-01 · Parc véhicules (AutoFleet)'),
        findsOneWidget,
      );

      // 7b. Passage à l'étape 2 (Lexique métier) et action rapide dans le chat pour rechercher un complément de lexique.
      await controller.goToStage(SpecForgeStage.lexicon);
      await tester.pumpAndSettle();
      expect(
        _appBarText('Lexique métier — FEAT-01 · Parc véhicules (AutoFleet)'),
        findsOneWidget,
      );
      final complementChip = find.byKey(
        const ValueKey('spec-chat-lexicon-complement-action'),
      );
      expect(complementChip, findsOneWidget);
      expect(find.text('Compléter le lexique (FEAT-01)'), findsOneWidget);
      await tester.tap(complementChip);
      await tester.pumpAndSettle();

      expect(fakeAi.receivedStages.last, SpecForgeStage.lexicon);
      expect(fakeAi.receivedPrompts.last, contains('FEAT-01 · Parc véhicules'));
      expect(
        controller.project!.lexicon.terms.any((t) => t.term == 'Carte grise'),
        isTrue,
      );
      expect(
        find.byKey(const ValueKey('spec-chat-lexicon-audit-action')),
        findsOneWidget,
      );

      // 8. Le bouton Retour de l'AppBar ramène à la page intermédiaire Initiatives & Features.
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-project-initiatives-view')),
        findsOneWidget,
      );

      // 8b. Le chip « Lexique partagé » ouvre le référentiel transverse de niveau Projet hors stepper,
      // sans modifier l'étape active de la feature, et Retour ramène aux Initiatives & Features.
      await controller.goToStage(SpecForgeStage.businessObjects);
      await tester.pumpAndSettle();
      expect(controller.project!.currentStage, SpecForgeStage.businessObjects);

      await tester.tap(
        find.byKey(const ValueKey('portfolio-shared-lexicon-chip')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-project-lexicon-view')),
        findsOneWidget,
      );
      expect(find.byType(SpecWizardStepper), findsNothing);
      expect(
        _appBarText('Spec › AutoFleet › Lexique du projet / évolution'),
        findsOneWidget,
      );
      expect(controller.project!.currentStage, SpecForgeStage.businessObjects);

      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-project-initiatives-view')),
        findsOneWidget,
      );

      // 9. Ouverture du Wizard UX puis retour à Initiatives & Features.
      final uxCard = find.byKey(const ValueKey('portfolio-open-wizard-ux'));
      await tester.ensureVisible(uxCard);
      await tester.pumpAndSettle();
      await tester.tap(uxCard);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-forge-ux-wizard-view')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('spec-project-initiatives-view')),
        findsOneWidget,
      );

      // 10. Le panneau gauche des initiatives/features (à droite du chat IA) est redimensionnable.
      final treePaneFinder = find.byKey(const ValueKey('portfolio-tree-pane'));
      final treeHandleFinder = find.byKey(
        const ValueKey('portfolio-tree-split-handle'),
      );
      expect(treePaneFinder, findsOneWidget);
      expect(treeHandleFinder, findsOneWidget);

      final initialTreeWidth = tester.getSize(treePaneFinder).width;
      expect(initialTreeWidth, 370.0);

      await tester.drag(treeHandleFinder, const Offset(90, 0));
      await tester.pumpAndSettle();
      final widenedTreeWidth = tester.getSize(treePaneFinder).width;
      expect(widenedTreeWidth, greaterThan(initialTreeWidth));

      // Navigation vers un wizard puis retour : la taille du panneau gauche reste conservée.
      final specCardAfterResize = find.byKey(
        const ValueKey('portfolio-open-wizard-spec'),
      );
      await tester.ensureVisible(specCardAfterResize);
      await tester.pumpAndSettle();
      await tester.tap(specCardAfterResize);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(treePaneFinder).width, widenedTreeWidth);

      await tester.tap(treeHandleFinder);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(treeHandleFinder);
      await tester.pumpAndSettle();
      expect(tester.getSize(treePaneFinder).width, initialTreeWidth);
    },
  );

  testWidgets(
    'ProjectInitiativesView : la largeur redimensionnée du panneau gauche persiste après redémarrage du contrôleur',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final store = _MemorySpecProjectStore();
      final project = SpecForgeProject.fromIdea(
        id: 'proj_persist',
        name: 'AutoFleet',
        idea: 'Gestion de flotte',
      );
      await store.saveProject(project);

      SpecForgeController makeController() => SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );

      final controller1 = makeController();
      addTearDown(controller1.dispose);
      await controller1.initialize();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectInitiativesView(
              controller: controller1,
              initialStep: SpecPortfolioWizardStep.initiatives,
              onOpenWizard: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final treePaneFinder = find.byKey(const ValueKey('portfolio-tree-pane'));
      final treeHandleFinder = find.byKey(
        const ValueKey('portfolio-tree-split-handle'),
      );
      final initialWidth = tester.getSize(treePaneFinder).width;
      expect(initialWidth, 370.0);

      await tester.drag(treeHandleFinder, const Offset(90, 0));
      await tester.pumpAndSettle();
      final widenedWidth = tester.getSize(treePaneFinder).width;
      expect(widenedWidth, greaterThan(initialWidth));

      // Nouveau contrôleur rechargé depuis SharedPreferences.
      final controller2 = makeController();
      addTearDown(controller2.dispose);
      await controller2.initialize();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectInitiativesView(
              controller: controller2,
              initialStep: SpecPortfolioWizardStep.initiatives,
              onOpenWizard: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(treePaneFinder).width, widenedWidth);

      // Double-clic réinitialise et efface la préférence persistée.
      await tester.tap(treeHandleFinder);
      await tester.pump(const Duration(milliseconds: 50));
      await tester.tap(treeHandleFinder);
      await tester.pumpAndSettle();
      expect(tester.getSize(treePaneFinder).width, initialWidth);

      final controller3 = makeController();
      addTearDown(controller3.dispose);
      await controller3.initialize();
      expect(
        controller3.panelWidth(SpecForgeController.portfolioTreePanelKey),
        isNull,
      );
    },
  );

  testWidgets(
    'Initiatives & Features : le statut d’une feature livrée ne se change pas à la main',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final now = DateTime.utc(2026, 6, 1);
      final store = _MemorySpecProjectStore();
      await store.saveProject(
        SpecForgeProject(
          id: 'proj_closed_ui',
          name: 'FleetClosed',
          initialIdea: 'Gestion de flotte',
          createdAt: now,
          updatedAt: now,
          activeFeatureId: 'feat_a',
          initiatives: [
            SpecInitiative(
              id: 'init_1',
              code: 'INIT-01',
              name: 'Socle',
              features: [
                SpecFeatureSpec.create(
                  id: 'feat_a',
                  code: 'FEAT-01',
                  name: 'Réserver',
                  description: 'En production.',
                ).copyWith(status: SpecPortfolioStatus.delivered),
                SpecFeatureSpec.create(
                  id: 'feat_b',
                  code: 'FEAT-02',
                  name: 'Libérer',
                  description: 'En cours.',
                ),
              ],
            ),
          ],
        ),
      );
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await tester.pumpWidget(SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SpecLinksView.initiativesLabel));
      await tester.pumpAndSettle();
      expect(find.text('Livrée'), findsWidgets);

      DropdownButton<SpecPortfolioStatus> statusField() => tester.widget(
        find.byType(DropdownButton<SpecPortfolioStatus>),
      );
      Future<void> openEditor() async {
        final edit = find.byKey(const ValueKey('portfolio-edit-feature-btn'));
        await tester.ensureVisible(edit);
        await tester.pumpAndSettle();
        await tester.tap(edit);
        await tester.pumpAndSettle();
      }

      await openEditor();
      expect(statusField().onChanged, isNull);
      expect(statusField().items!.map((i) => i.value), [
        SpecPortfolioStatus.delivered,
      ]);
      await tester.tap(find.text('Annuler').last);
      await tester.pumpAndSettle();

      await controller.selectActiveFeature('feat_b');
      await tester.pumpAndSettle();
      await openEditor();
      expect(statusField().onChanged, isNotNull);
      expect(
        statusField().items!.map((i) => i.value),
        SpecPortfolioStatus.assignableValues,
      );
    },
  );

  testWidgets(
    'Initiatives & Features : choix par feature des étapes optionnelles (Event Storming & Example Mapping) répercuté dans le Wizard Spec',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final store = _MemorySpecProjectStore();
      final now = DateTime.utc(2026, 6, 1);
      final seeded = SpecForgeProject(
        id: 'proj_stages_ui',
        name: 'FleetStages',
        initialIdea: 'Gestion de flotte',
        createdAt: now,
        updatedAt: now,
        initiatives: [
          SpecInitiative(
            id: 'init_1',
            code: 'INIT-01',
            name: 'Socle',
            features: [
              SpecFeatureSpec.create(
                id: 'feat_a',
                code: 'FEAT-01',
                name: 'Feature rapide',
                description: 'Sans Event Storming ni Example Mapping.',
              ),
              SpecFeatureSpec.create(
                id: 'feat_b',
                code: 'FEAT-02',
                name: 'Feature complète',
                description: 'Conserve toutes les étapes.',
              ),
            ],
          ),
        ],
        activeFeatureId: 'feat_a',
      );
      await store.saveProject(seeded);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await tester.pumpWidget(SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller));
      await tester.pumpAndSettle();

      // 1. Ouvre la page Initiatives & Features.
      await tester.tap(find.text(SpecLinksView.initiativesLabel));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portfolio-feature-spec-stages-card')),
        findsOneWidget,
      );
      expect(
        find.text('Étapes de spécification (9/9 actives)'),
        findsOneWidget,
      );

      // 2. Désactive Event Storming, Recherche d'impact puis Example Mapping sur feat_a.
      final eventStormingToggle = find.byKey(
        const ValueKey('portfolio-feature-stage-toggle-eventStorming'),
      );
      await tester.ensureVisible(eventStormingToggle);
      await tester.pumpAndSettle();
      await tester.tap(eventStormingToggle);
      await tester.pumpAndSettle();
      expect(
        find.text('Étapes de spécification (8/9 actives)'),
        findsOneWidget,
      );

      final impactAnalysisToggle = find.byKey(
        const ValueKey('portfolio-feature-stage-toggle-impactAnalysis'),
      );
      await tester.ensureVisible(impactAnalysisToggle);
      await tester.pumpAndSettle();
      await tester.tap(impactAnalysisToggle);
      await tester.pumpAndSettle();
      expect(
        find.text('Étapes de spécification (7/9 actives)'),
        findsOneWidget,
      );

      final exampleMappingToggle = find.byKey(
        const ValueKey('portfolio-feature-stage-toggle-exampleMapping'),
      );
      await tester.ensureVisible(exampleMappingToggle);
      await tester.pumpAndSettle();
      await tester.tap(exampleMappingToggle);
      await tester.pumpAndSettle();
      expect(
        find.text('Étapes de spécification (6/9 actives)'),
        findsOneWidget,
      );
      expect(
        controller.project!.featureById('feat_a')!.disabledSpecStages,
        const {
          SpecForgeStage.eventStorming,
          SpecForgeStage.impactAnalysis,
          SpecForgeStage.exampleMapping,
        },
      );
      expect(
        controller.project!.featureById('feat_b')!.disabledSpecStages,
        isEmpty,
      );

      // 3. Crée une 3e feature via le dialogue en décochant Event Storming.
      await tester.tap(find.byKey(const ValueKey('portfolio-add-feature-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('portfolio-feature-name-field')),
        'Feature sans ES',
      );
      await tester.pump();
      final esCheckbox = find.byKey(
        const ValueKey('portfolio-feature-dialog-stage-eventStorming'),
      );
      await tester.ensureVisible(esCheckbox);
      await tester.pumpAndSettle();
      await tester.tap(esCheckbox);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('portfolio-feature-save-btn')),
      );
      await tester.pumpAndSettle();
      expect(controller.project!.activeFeature.disabledSpecStages, const {
        SpecForgeStage.eventStorming,
      });
      expect(
        find.text('Étapes de spécification (8/9 actives)'),
        findsOneWidget,
      );

      // 4. Revient sur feat_a (6 étapes actives) et ouvre le Wizard Spec.
      await tester.tap(
        find.byKey(const ValueKey('portfolio-feature-tile-feat_a')),
      );
      await tester.pumpAndSettle();
      final openSpecCard = find.byKey(
        const ValueKey('portfolio-open-wizard-spec'),
      );
      await tester.ensureVisible(openSpecCard);
      await tester.pumpAndSettle();
      await tester.tap(openSpecCard);
      await tester.pumpAndSettle();

      // Le stepper masque Event Storming et Example Map.
      final stepper = find.byType(SpecWizardStepper);
      expect(stepper, findsOneWidget);
      expect(
        find.descendant(of: stepper, matching: find.text('Event Storming')),
        findsNothing,
      );
      expect(
        find.descendant(of: stepper, matching: find.text('Example Map')),
        findsNothing,
      );
      expect(
        find.descendant(of: stepper, matching: find.text('Objets métiers')),
        findsOneWidget,
      );

      // Avance depuis Cahier des charges -> saute directement à Objets métiers,
      // puis depuis Objets métiers -> saute directement à Règles de gestion.
      await controller.goToStage(SpecForgeStage.specifications);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Valider & Suivant'));
      await tester.pumpAndSettle();
      expect(controller.project!.currentStage, SpecForgeStage.businessObjects);

      await tester.tap(find.text('Valider & Suivant'));
      await tester.pumpAndSettle();
      expect(controller.project!.currentStage, SpecForgeStage.businessRules);

      // 5. Bascule sur feat_b (8 étapes actives) via le sélecteur AppBar :
      // Event Storming et Example Map réapparaissent dans le stepper.
      await tester.tap(
        find.byKey(const ValueKey('spec-appbar-feature-switcher')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('spec-appbar-feature-item-feat_b')),
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: stepper, matching: find.text('Event Storming')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: stepper, matching: find.text('Example Map')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ProjectInitiativesView : carte Objets métiers & Partage inter-features (extension additive puis alerte de divergence cassante sur feature Validée)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final now = DateTime.utc(2026, 8, 1);
      final feat1 = SpecFeatureSpec(
        id: 'feat_01',
        code: 'FEAT-01',
        name: 'Parc véhicules',
        status: SpecPortfolioStatus.validated,
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_vehicule_1',
            name: 'Véhicule',
            technicalName: 'Vehicule',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_immat_1',
                name: 'immatriculation',
                type: BusinessAttributeType.string,
                required: true,
              ),
            ],
          ),
        ],
        businessRules: [
          BusinessRuleSpec(
            id: 'rule_immat',
            code: 'RG-001',
            title: 'Format plaque SIV',
            description: 'Toute immatriculation respecte le format SIV.',
            targetObjectIds: const ['obj_vehicule_1'],
            targetAttributes: const ['immatriculation'],
          ),
        ],
      );

      final feat2Additive = SpecFeatureSpec(
        id: 'feat_02',
        code: 'FEAT-02',
        name: 'Réservations collaborateurs',
        status: SpecPortfolioStatus.inProgress,
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_vehicule_2',
            name: 'Véhicule',
            technicalName: 'Vehicule',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_immat_2',
                name: 'immatriculation',
                type: BusinessAttributeType.string,
                required: true,
              ),
              BusinessAttribute(
                id: 'attr_km_2',
                name: 'kilometrage',
                type: BusinessAttributeType.integer,
              ),
            ],
          ),
          BusinessObjectSpec(
            id: 'obj_resa_2',
            name: 'Réservation',
            technicalName: 'Reservation',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_resa_id',
                name: 'id',
                type: BusinessAttributeType.uuid,
                required: true,
              ),
            ],
          ),
        ],
      );

      final store = _MemorySpecProjectStore();
      final initialProject = SpecForgeProject(
        id: 'proj_shared_objs',
        name: 'AutoFleet',
        initialIdea: 'Gestion de flotte et réservations',
        createdAt: now,
        updatedAt: now,
        initiatives: [
          SpecInitiative(
            id: 'init_fleet',
            code: 'INIT-01',
            name: 'Flotte',
            features: [feat1, feat2Additive],
          ),
        ],
        activeFeatureId: feat2Additive.id,
      );
      await store.saveProject(initialProject);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => ProjectInitiativesView(
                controller: controller,
                onOpenWizard: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. État additif sain : l'objet commun n'apparaît qu'une fois, sans alerte.
      expect(
        find.byKey(const ValueKey('portfolio-feature-shared-objects-card')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('portfolio-feature-open-sharing')),
      );
      await tester.pumpAndSettle();
      final sharing = find.byKey(const ValueKey('portfolio-sharing-view'));
      Finder inSharing(String text) =>
          find.descendant(of: sharing, matching: find.text(text));
      expect(inSharing('1 objet partagé'), findsOneWidget);
      expect(inSharing('Versions différentes'), findsOneWidget);
      expect(inSharing('FEAT-01, FEAT-02'), findsOneWidget);
      expect(inSharing('Réservation'), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('portfolio-wizard-step-initiatives')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(ValueKey('portfolio-feature-obj-warning-${feat1.id}')),
        findsNothing,
      );
      expect(
        find.byKey(
          ValueKey('portfolio-feature-obj-warning-${feat2Additive.id}'),
        ),
        findsNothing,
      );
      expect(find.textContaining('alerte(s) Validée'), findsNothing);

      // 2. Changement de type cassant sur immatriculation dans FEAT-02 face à FEAT-01 Validée.
      final feat2Breaking = feat2Additive.copyWith(
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_vehicule_2',
            name: 'Véhicule',
            technicalName: 'Vehicule',
            aggregateRoot: true,
            attributes: [
              BusinessAttribute(
                id: 'attr_immat_2',
                name: 'immatriculation',
                type: BusinessAttributeType.integer,
                required: true,
              ),
            ],
          ),
          feat2Additive.businessObjects[1],
        ],
      );
      await controller.updateProject(
        controller.project!.copyWith(
          initiatives: [
            SpecInitiative(
              id: 'init_fleet',
              code: 'INIT-01',
              name: 'Flotte',
              features: [feat1, feat2Breaking],
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(
          ValueKey('portfolio-feature-obj-warning-${feat2Breaking.id}'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('portfolio-wizard-step-sharing')),
      );
      await tester.pumpAndSettle();
      expect(inSharing('Divergence cassante'), findsOneWidget);
      expect(inSharing('1 impact'), findsOneWidget);
      await tester.tap(inSharing('Divergence cassante'));
      await tester.pumpAndSettle();
      expect(inSharing('Impacts signalés'), findsOneWidget);
      expect(inSharing('Ouvrir ses objets'), findsNWidgets(2));
    },
  );

  testWidgets(
    'ContractEntryView : affiche toutes les contributingFeatures dans le badge d’origine Spec',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final now = DateTime.utc(2026, 8, 15);
      final vehiculeObj = BusinessObjectSpec(
        id: 'spec_obj_vehicule',
        name: 'Véhicule',
        technicalName: 'Vehicule',
        aggregateRoot: true,
        attributes: [
          BusinessAttribute(
            id: 'attr_immat',
            name: 'immatriculation',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      );

      var contracts = DomainContracts.parse('models:\n  Vehicule: model\n');
      final entry = contracts.groups.first.children.single;
      final specOrigin = SpecOriginBaseline(
        projectId: 'proj_autofleet',
        projectName: 'AutoFleet',
        featureId: 'feat_02',
        featureCode: 'FEAT-02',
        specObjectId: vehiculeObj.id,
        promotedAt: now,
        baseSpecObject: vehiculeObj,
        contributingFeatures: [
          SpecFeatureContribution(
            featureId: 'feat_01',
            featureCode: 'FEAT-01',
            featureName: 'Parc véhicules',
            promotedAt: now.subtract(const Duration(days: 2)),
          ),
          SpecFeatureContribution(
            featureId: 'feat_02',
            featureCode: 'FEAT-02',
            featureName: 'Réservations collaborateurs',
            promotedAt: now,
          ),
        ],
      );
      contracts = contracts
          .patch(contracts.source, {
            entry.id: ContractDetails(specOrigin: specOrigin),
          })
          .withModel(entry.id, object: vehiculeObj.copyWith(id: entry.id));

      final domain = FunctionalDomain(
        id: 'dom_fleet',
        domainCode: 'fleet',
        name: 'Flotte',
        contracts: contracts,
      );
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(
          DomainCatalog(domains: [domain]),
        ),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ContractEntryView(
              controller: controller,
              domainId: domain.id,
              document: contracts,
              entry: contracts.entryById(entry.id)!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final badgeFinder = find.byKey(
        ValueKey('contract-spec-origin-badge-${entry.id}'),
      );
      expect(badgeFinder, findsOneWidget);
      expect(
        find.descendant(
          of: badgeFinder,
          matching: find.textContaining('(FEAT-01, FEAT-02)'),
        ),
        findsOneWidget,
      );

      final tooltipFinder = find.ancestor(
        of: badgeFinder,
        matching: find.byType(Tooltip),
      );
      final tooltip = tester.widget<Tooltip>(tooltipFinder.first);
      expect(tooltip.message, contains('FEAT-01 · Parc véhicules'));
      expect(
        tooltip.message,
        contains('FEAT-02 · Réservations collaborateurs'),
      );
    },
  );

  testWidgets(
    'ProjectInitiativesView : bordure verte et icône Check lorsque Revue & Export / la feature sont clôturées',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final now = DateTime.utc(2026, 9, 1);
      final featValidated = SpecFeatureSpec(
        id: 'feat_done',
        code: 'FEAT-01',
        name: 'Facturation automatisée',
        status: SpecPortfolioStatus.validated,
        stageStates: <SpecForgeStage, SpecStageState>{
          SpecForgeStage.reviewExport: SpecStageState(
            stage: SpecForgeStage.reviewExport,
            status: SpecStageStatus.validated,
          ),
        },
      );
      final project = SpecForgeProject(
        id: 'proj_green',
        name: 'GreenSpec',
        initialIdea: 'Test bordure verte',
        createdAt: now,
        updatedAt: now,
        activeFeatureId: featValidated.id,
        initiatives: [
          SpecInitiative(
            id: 'init_1',
            code: 'INIT-01',
            name: 'Socle Finance',
            features: [featValidated],
          ),
        ],
      );

      final store = _MemorySpecProjectStore();
      await store.saveProject(project);
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.openProject(project.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectInitiativesView(
              controller: controller,
              onOpenWizard: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Carte d'initiative dans l'arbre -> bordure verte
      final initCard = tester.widget<Card>(
        find.byKey(const ValueKey('portfolio-initiative-card-init_1')),
      );
      final initShape = initCard.shape! as RoundedRectangleBorder;
      expect(initShape.side.color, Colors.green.shade600);

      // 2. Carte d'en-tête de la feature validée -> bordure verte
      final featHeaderCard = tester.widget<Card>(
        find.byKey(const ValueKey('portfolio-feature-header-card')),
      );
      final featHeaderShape = featHeaderCard.shape! as RoundedRectangleBorder;
      expect(featHeaderShape.side.color, Colors.green.shade600);

      // 3. Pastille de l'étape Revue & Export -> bordure verte + icône Check
      final reviewStageFinder = find.byKey(
        const ValueKey('portfolio-feature-stage-required-reviewExport'),
      );
      expect(reviewStageFinder, findsOneWidget);
      final reviewStageDeco =
          tester.widget<Container>(reviewStageFinder).decoration!
              as BoxDecoration;
      expect(
        reviewStageDeco.border,
        Border.all(color: Colors.green.shade600, width: 1.5),
      );
      expect(
        find.descendant(
          of: reviewStageFinder,
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );

      // 4. Carte de lancement du Wizard Spec -> bordure verte + icône check_circle_rounded
      final specCardFinder = find.byKey(
        const ValueKey('portfolio-open-wizard-spec'),
      );
      final specCard = tester.widget<Card>(specCardFinder);
      final specShape = specCard.shape! as RoundedRectangleBorder;
      expect(specShape.side.color, Colors.green.shade600);
      expect(specShape.side.width, 1.6);
      expect(
        find.descendant(
          of: specCardFinder,
          matching: find.byIcon(Icons.check_circle_rounded),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'SpecLinksView : l’en-tête Spécifications affiche la feature active à côté du projet sélectionné et suit le changement de feature',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _MemorySpecProjectStore();
      final project = SpecForgeProject(
        id: 'proj_spec_hdr',
        name: 'MobilityHub',
        initialIdea: 'Plateforme mobilité interne',
        createdAt: DateTime.utc(2026, 12, 1),
        updatedAt: DateTime.utc(2026, 12, 1),
        initiatives: [
          SpecInitiative(
            id: 'init_core',
            code: 'INIT-01',
            name: 'Mobilité',
            features: [
              SpecFeatureSpec.create(
                id: 'feat_fleet',
                code: 'FEAT-01',
                name: 'Parc véhicules',
              ),
              SpecFeatureSpec.create(
                id: 'feat_booking',
                code: 'FEAT-02',
                name: 'Réservation bornes',
              ),
            ],
          ),
        ],
        activeFeatureId: 'feat_fleet',
      );
      await store.saveProject(project);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openProject(project.id);

      await tester.pumpWidget(
        SuperSpecForgeApp(menuModeController: classicMenu(), controller: controller, restoreLastProject: false),
      );
      await tester.pumpAndSettle();

      final headerFinder = find.byKey(
        const ValueKey('spec-section-header-spec_specification'),
      );
      final featSelectorFinder = find.byKey(
        const ValueKey('spec-section-feature-selector-spec_specification'),
      );
      expect(headerFinder, findsOneWidget);
      expect(featSelectorFinder, findsOneWidget);
      expect(
        find.descendant(
          of: headerFinder,
          matching: find.text('Spécifications — MobilityHub'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: featSelectorFinder,
          matching: find.text('FEAT-01 · Parc véhicules'),
        ),
        findsOneWidget,
      );

      await controller.selectActiveFeature('feat_booking');
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: featSelectorFinder,
          matching: find.text('FEAT-02 · Réservation bornes'),
        ),
        findsOneWidget,
      );

      // Changement de FEAT directement depuis la pilule déroulante de l'en-tête.
      await tester.tap(featSelectorFinder);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          ValueKey(
            'spec-section-feature-option-spec_specification-${project.initiatives.single.features.first.id}',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        controller.project!.activeFeatureId,
        project.initiatives.single.features.first.id,
      );
      expect(
        find.descendant(
          of: featSelectorFinder,
          matching: find.text('FEAT-01 · Parc véhicules'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('spec-link-wizard')),
          matching: find.text('MobilityHub › FEAT-01 · Parc véhicules'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Wizard Initiatives & Features : étape 1 Brief (import de documents, questions via Chat) puis étape 2 Initiatives & Features',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _MemorySpecProjectStore();
      final now = DateTime.utc(2026, 3, 1);
      final project = SpecForgeProject(
        id: 'proj_brief_wizard',
        name: 'BriefDemo',
        initialIdea: 'Portail client B2B',
        createdAt: now,
        updatedAt: now,
      );
      await store.saveProject(project);

      final fakeAi = _FakePortfolioAiService();
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: fakeAi,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openProject(project.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (context, _) => ProjectInitiativesView(
                controller: controller,
                onOpenWizard: (_) {},
                pickAttachments: () async => [
                  VibeChatAttachment.text(
                    name: 'brief_metier.md',
                    content: '# Brief\nObjectif : digitaliser les commandes.',
                    mimeType: 'text/markdown',
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Étape 1 (Brief) active par défaut pour un projet non découpé.
      expect(
        find.byKey(const ValueKey('portfolio-wizard-stepper')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('portfolio-brief-docs-empty')),
        findsOneWidget,
      );

      // Import d'un document de brief.
      await tester.tap(
        find.byKey(const ValueKey('portfolio-brief-import-btn')),
      );
      await tester.pumpAndSettle();

      expect(controller.project!.briefDocuments.length, 1);
      expect(controller.project!.briefDocuments.single.name, 'brief_metier.md');
      expect(find.text('brief_metier.md'), findsOneWidget);

      // Vérifie la sérialisation JSON de briefDocuments.
      final roundTrip = SpecForgeProject.fromJson(controller.project!.toJson());
      expect(roundTrip.briefDocuments.length, 1);
      expect(roundTrip.briefDocuments.single.name, 'brief_metier.md');

      // Déclenchement des questions via Chat depuis l'étape Brief.
      final askBtn = find.byKey(
        const ValueKey('portfolio-brief-ask-questions-btn'),
      );
      await tester.ensureVisible(askBtn);
      await tester.pumpAndSettle();
      await tester.tap(askBtn);
      await tester.pumpAndSettle();

      expect(controller.project!.portfolioChatMessages.isNotEmpty, isTrue);

      // Passage à l'étape 2 : Initiatives & Features.
      await tester.tap(
        find.byKey(const ValueKey('portfolio-wizard-step-initiatives')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('portfolio-tree-pane')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsNothing,
      );

      // Retour à l'étape 1 et suppression du document de brief.
      await tester.tap(
        find.byKey(const ValueKey('portfolio-wizard-step-brief')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('portfolio-brief-doc-remove-0')),
      );
      await tester.pumpAndSettle();

      expect(controller.project!.briefDocuments, isEmpty);
      expect(
        find.byKey(const ValueKey('portfolio-brief-docs-empty')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'Molette Paramètres : « Configuration Page en cours » sur Initiatives & Features limite prisme et IA selon métier / niveau',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _MemorySpecProjectStore();
      final now = DateTime.utc(2026, 3, 1);
      final project = SpecForgeProject(
        id: 'proj_visibility_test',
        name: 'PrismDemo',
        initialIdea: 'Application CRM',
        createdAt: now,
        updatedAt: now,
      );
      await store.saveProject(project);

      final prismController = SpecForgePrismController(
        initialPrism: const SpecForgePrism(
          role: SpecForgeRole.product,
          roleLevel: SpecForgeRoleLevel.intermediate,
        ),
        persist: false,
      );
      addTearDown(prismController.dispose);

      final visibilityController = SpecForgePageVisibilityController(
        persist: false,
      );
      addTearDown(visibilityController.dispose);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openProject(project.id);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          prismController: prismController,
          persistPrism: false,
          pageVisibilityController: visibilityController,
          persistPageVisibility: false,
        ),
      );
      await tester.pumpAndSettle();

      // Ouvre Spec > Initiatives & Features.
      await tester.tap(find.byKey(const ValueKey('spec-link-initiatives')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-project-initiatives-view')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('portfolio-chat-pane')), findsOneWidget);

      // Ouvre la molette Paramètres et vérifie la présence de l'onglet « Configuration Page en cours ».
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();

      final pageConfigTab = find.byKey(
        const ValueKey('spec-forge-settings-tab-page-config'),
      );
      expect(pageConfigTab, findsOneWidget);
      await tester.tap(pageConfigTab);
      await tester.pumpAndSettle();
      expect(find.text('Spec · Initiatives & Features'), findsOneWidget);

      // Ferme le dialogue Paramètres.
      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();

      // Masque le panneau Chat IA pour le profil Product · Intermédiaire.
      visibilityController.setNotionVisible(
        descriptor: SpecForgePageVisibilityCatalog.initiatives,
        profile: SpecForgeProfileKey.fromPrism(prismController.value),
        notionId: InitiativesPageNotions.aiChatPane,
        visible: false,
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('portfolio-chat-pane')), findsNothing);
      expect(
        find.byKey(const ValueKey('portfolio-brief-ask-questions-btn')),
        findsNothing,
      );

      // Vérifie que le prompt IA intègre bien le profil métier / niveau actif.
      final prompt = PortfolioSlicingAiAgent.buildTurnPrompt(
        project: project,
        history: const [],
        userInput: 'Découpe le brief',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        prism: prismController.value,
      );
      expect(
        prompt,
        contains('PROFIL UTILISATEUR ACTIF (Product · Intermédiaire)'),
      );
    },
  );

  testWidgets(
    'ProjectInitiativesView : prisme Métier/niveau, stats individuelles (obj, RG, écr., BDD), mode Lecteur et Expert local',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 960));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _MemorySpecProjectStore();
      final now = DateTime.utc(2026, 4, 1);
      final feat1 = SpecFeatureSpec(
        id: 'feat_orders',
        code: 'FEAT-01',
        name: 'Commandes clients',
        businessObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_cmd',
            name: 'Commande',
            technicalName: 'Order',
          ),
        ],
        businessRules: <BusinessRuleSpec>[
          BusinessRuleSpec(
            id: 'rg_1',
            code: 'RG-001',
            title: 'Montant positif',
          ),
        ],
        uxSpec: UxForgeSpec(
          screens: <UxScreenSpec>[
            UxScreenSpec(
              id: 'scr_1',
              code: 'ECR-01',
              name: 'Liste commandes',
            ),
          ],
        ),
        qaSpec: QaForgeSpec(
          features: <GherkinFeatureSpec>[
            GherkinFeatureSpec(
              id: 'bdd_1',
              title: 'Création commande',
            ),
          ],
        ),
      );
      final feat2 = SpecFeatureSpec(
        id: 'feat_billing',
        code: 'FEAT-02',
        name: 'Facturation',
      );
      final project = SpecForgeProject(
        id: 'proj_init_prism',
        name: 'PrismInit',
        initialIdea: 'Test prisme initiatives',
        createdAt: now,
        updatedAt: now,
        activeFeatureId: feat1.id,
        initiatives: <SpecInitiative>[
          SpecInitiative(
            id: 'init_core',
            code: 'INIT-01',
            name: 'Socle Ventes',
            features: <SpecFeatureSpec>[feat1, feat2],
          ),
        ],
      );
      await store.saveProject(project);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openProject(project.id);

      final prismController = SpecForgePrismController(
        initialPrism: const SpecForgePrism(
          role: SpecForgeRole.product,
          roleLevel: SpecForgeRoleLevel.intermediate,
          infoLevel: SpecForgeInfoLevel.normal,
        ),
        persist: false,
      );
      addTearDown(prismController.dispose);

      final visibilityController = SpecForgePageVisibilityController(
        persist: false,
      );
      addTearDown(visibilityController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: SpecForgePrismScope(
            controller: prismController,
            child: SpecForgePageVisibilityScope(
              controller: visibilityController,
              child: Scaffold(
                body: ProjectInitiativesView(
                  controller: controller,
                  initialStep: SpecPortfolioWizardStep.initiatives,
                  onOpenWizard: (_) {},
                  onOpenSharedLexicon: () {},
                  onOpenProjectAudit: () {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Product · Intermédiaire · Normal : stats obj/RG/écr./BDD masquées par défaut, carte QA/Gherkin visible.
      expect(
        find.byKey(const ValueKey('portfolio-feature-stats-feat_orders')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('portfolio-open-wizard-qa')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('portfolio-open-wizard-cost')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('portfolio-project-audit-chip')), findsNothing);
      expect(
        find.byKey(const ValueKey('portfolio-feature-expert-meta-feat_orders')),
        findsNothing,
      );

      // Bascule locale Expert sur la fiche feature -> révèle l'id technique.
      await tester.tap(
        find.byKey(const ValueKey('prism-card-expert-feature-feat_orders')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portfolio-feature-expert-meta-feat_orders')),
        findsOneWidget,
      );

      // 2. Product · Expert · Normal : les 4 stats (obj, RG, écr., BDD) et la carte QA apparaissent.
      prismController.setRoleLevel(SpecForgeRoleLevel.expert);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portfolio-feature-stats-feat_orders')),
        findsOneWidget,
      );
      expect(find.text('1 obj · 1 RG · 1 écr. · 1 BDD'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('portfolio-open-wizard-qa')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('portfolio-open-wizard-cost')),
        findsNothing,
      );

      // 3. Architect · Intermédiaire · Normal : les 4 stats (obj, RG, écr., BDD) et la carte QA sont affichées.
      prismController.setPrism(
        const SpecForgePrism(
          role: SpecForgeRole.architect,
          roleLevel: SpecForgeRoleLevel.intermediate,
          infoLevel: SpecForgeInfoLevel.normal,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('1 obj · 1 RG · 1 écr. · 1 BDD'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('portfolio-open-wizard-qa')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('portfolio-open-wizard-cost')),
        findsNothing,
      );

      // Surcharges individuelles : masquer RG et écr. sur Architect · Intermédiaire.
      const archiInter = SpecForgeProfileKey(
        role: SpecForgeRole.architect,
        roleLevel: SpecForgeRoleLevel.intermediate,
      );
      visibilityController.setNotionVisible(
        descriptor: SpecForgePageVisibilityCatalog.initiatives,
        profile: archiInter,
        notionId: InitiativesPageNotions.featureStatsRules,
        visible: false,
      );
      visibilityController.setNotionVisible(
        descriptor: SpecForgePageVisibilityCatalog.initiatives,
        profile: archiInter,
        notionId: InitiativesPageNotions.featureStatsScreens,
        visible: false,
      );
      await tester.pumpAndSettle();
      expect(find.text('1 obj · 1 BDD'), findsOneWidget);

      // 4. Architect · Light : toutes les stats et les cartes techniques disparaissent.
      prismController.setInfoLevel(SpecForgeInfoLevel.light);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portfolio-feature-stats-feat_orders')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('portfolio-feature-spec-stages-card')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('portfolio-project-audit-chip')), findsNothing);

      // 5. Mode Lecteur : masque les boutons de création / édition / suppression.
      prismController.setPrism(
        const SpecForgePrism(
          role: SpecForgeRole.architect,
          roleLevel: SpecForgeRoleLevel.intermediate,
          infoLevel: SpecForgeInfoLevel.normal,
          interactionMode: SpecForgeInteractionMode.reader,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('portfolio-add-initiative-btn')), findsNothing);
      expect(find.byKey(const ValueKey('portfolio-add-feature-btn')), findsNothing);
      expect(find.byKey(const ValueKey('portfolio-edit-feature-btn')), findsNothing);
      expect(find.byKey(const ValueKey('portfolio-delete-feature-btn')), findsNothing);
    },
  );

  testWidgets(
    'ProjectInitiativesView : force le passage vers l’étape Initiatives & Features dès que l’IA charge ou modifie le portefeuille',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final scriptedAi = _ScriptedPortfolioAiService([
        // Tour 1 : simple question (specPatch null) -> reste sur l'étape 1 (Brief).
        <String, Object?>{
          'message': 'Quel est le périmètre MVP prioritaire ?',
          'askUser': <String, Object?>{
            'questions': [
              <String, Object?>{
                'id': 'mvp_scope',
                'title': 'Quel lot prioriser en MVP ?',
                'type': 'single',
                'options': ['Parc véhicules', 'Facturation'],
                'default': 'Parc véhicules',
              },
            ],
          },
          'specPatch': null,
        },
        // Tour 2 : l'IA charge les initiatives & features -> bascule forcée vers l'étape 2.
        <String, Object?>{
          'message': 'Découpage initial chargé.',
          'askUser': null,
          'specPatch': <String, Object?>{
            'replaceDefaultPlaceholder': true,
            'activeFeatureId': 'feat_parc',
            'initiatives': [
              <String, Object?>{
                'id': 'init_flotte',
                'code': 'INIT-01',
                'name': 'Socle Flotte',
                'features': [
                  <String, Object?>{
                    'id': 'feat_parc',
                    'code': 'FEAT-01',
                    'name': 'Parc véhicules',
                    'targetRelease': 'MVP',
                    'priority': 'must',
                  },
                ],
              },
            ],
          },
        },
        // Tour 3 : modification par l'IA depuis l'étape 1 -> re-bascule forcée vers l'étape 2.
        <String, Object?>{
          'message': 'Ajout de la feature Réservations.',
          'askUser': null,
          'specPatch': <String, Object?>{
            'initiatives': [
              <String, Object?>{
                'id': 'init_flotte',
                'code': 'INIT-01',
                'name': 'Socle Flotte',
                'features': [
                  <String, Object?>{
                    'id': 'feat_resa',
                    'code': 'FEAT-02',
                    'name': 'Réservations collaborateurs',
                    'targetRelease': 'MVP',
                    'priority': 'must',
                  },
                ],
              },
            ],
          },
        },
      ]);

      final store = _MemorySpecProjectStore();
      final now = DateTime.utc(2026, 12, 5);
      final project = SpecForgeProject(
        id: 'proj_ai_step_switch',
        name: 'AutoFleet',
        initialIdea: 'Gestion de flotte interne',
        createdAt: now,
        updatedAt: now,
      );
      await store.saveProject(project);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: scriptedAi,
        initialQuestioningLevel: VibeQuestioningLevel.balanced,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openProject(project.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectInitiativesView(
              controller: controller,
              onOpenWizard: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Départ sur l'étape 1 (Brief).
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('portfolio-tree-pane')), findsNothing);

      // Tour 1 : questionnement sans specPatch -> reste sur l'étape Brief.
      await controller.sendPortfolioMessage('Pose-moi des questions de cadrage');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('portfolio-tree-pane')), findsNothing);

      // Tour 2 : l'IA charge les initiatives & features -> bascule forcée sur l'étape 2.
      await controller.sendPortfolioMessage('Génère les initiatives');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('portfolio-tree-pane')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('portfolio-feature-tile-feat_parc')),
        findsOneWidget,
      );

      // Retour manuel sur l'étape 1 (Brief).
      await tester.tap(
        find.byKey(const ValueKey('portfolio-wizard-step-brief')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsOneWidget,
      );

      // Tour 3 : l'IA modifie la notion Initiatives & Features -> re-bascule forcée sur l'étape 2.
      await controller.sendPortfolioMessage('Ajoute une feature Réservations');
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('portfolio-brief-workspace')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('portfolio-tree-pane')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('portfolio-feature-tile-feat_resa')),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'ProjectInitiativesView : lien .md ouvre la preview du dossier de spécification depuis la fiche feature et la fiche initiative (sans pastille .md dans l’arbre)',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final now = DateTime.utc(2026, 12, 5);
      final featOrders = SpecFeatureSpec(
        id: 'feat_orders',
        code: 'FEAT-01',
        name: 'Commandes clients',
        cahierDesCharges: SpecCahierDesCharges(
          functionalRequirements: <FunctionalRequirement>[
            FunctionalRequirement(
              id: 'req_orders_1',
              code: 'EF-001',
              title: 'Validation panier multi-devises',
              description: 'Le panier convertit automatiquement en EUR.',
            ),
          ],
        ),
      );
      final featBilling = SpecFeatureSpec(
        id: 'feat_billing',
        code: 'FEAT-02',
        name: 'Facturation PDF',
        cahierDesCharges: SpecCahierDesCharges(
          functionalRequirements: <FunctionalRequirement>[
            FunctionalRequirement(
              id: 'req_billing_1',
              code: 'EF-002',
              title: 'Génération facture Factur-X',
              description: 'Émission automatique d’un PDF signé.',
            ),
          ],
        ),
      );
      final project = SpecForgeProject(
        id: 'proj_cdc_preview',
        name: 'ShopCore',
        initialIdea: 'Plateforme e-commerce B2B',
        createdAt: now,
        updatedAt: now,
        activeFeatureId: featOrders.id,
        initiatives: <SpecInitiative>[
          SpecInitiative(
            id: 'init_sales',
            code: 'INIT-01',
            name: 'Socle Ventes',
            features: <SpecFeatureSpec>[featOrders, featBilling],
          ),
        ],
      );

      final store = _MemorySpecProjectStore();
      await store.saveProject(project);
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.openProject(project.id);

      File? renderedHtmlFile;
      Future<void> waitForMockSurface() async {
        await tester.pump();
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 25));
          if (find
              .byKey(const ValueKey('portfolio-cdc-md-mock-surface'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
        }
        await tester.pumpAndSettle();
      }

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          persistPrism: false,
          persistPageVisibility: false,
          markdownViewerSurfaceBuilder: (context, htmlFile, registerJs) {
            renderedHtmlFile = htmlFile;
            registerJs((js) async {});
            return Center(
              key: const ValueKey('portfolio-cdc-md-mock-surface'),
              child: Text(htmlFile.path),
            );
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('spec-link-initiatives')));
      await tester.pumpAndSettle();

      // 1. Ouverture depuis la fiche détail de la feature active (FEAT-01).
      final featureHeaderBtn = find.byKey(
        const ValueKey('portfolio-feature-preview-cdc-md-btn'),
      );
      expect(featureHeaderBtn, findsOneWidget);
      expect(
        find.descendant(
          of: featureHeaderBtn,
          matching: find.text('Dossier de spécification (.md)'),
        ),
        findsOneWidget,
      );
      await tester.tap(featureHeaderBtn);
      await waitForMockSurface();

      expect(
        find.byKey(const ValueKey('spec-md-viewer-dialog')),
        findsOneWidget,
      );
      expect(
        find.text(
          'Dossier de spécification — ShopCore › FEAT-01 · Commandes clients',
        ),
        findsOneWidget,
      );
      expect(renderedHtmlFile, isNotNull);
      final htmlOrders = await tester.runAsync(
        () => renderedHtmlFile!.readAsString(),
      );
      expect(htmlOrders, contains('Validation panier multi-devises'));
      expect(htmlOrders, isNot(contains('Génération facture Factur-X')));

      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();

      // 2. Aucune pastille .md ne doit encombrer les tuiles de l'arbre.
      expect(
        find.byKey(
          const ValueKey('portfolio-feature-tile-preview-cdc-md-feat_orders'),
        ),
        findsNothing,
      );
      expect(
        find.byKey(
          const ValueKey('portfolio-feature-tile-preview-cdc-md-feat_billing'),
        ),
        findsNothing,
      );

      // 3. Inspection de l'initiative puis ouverture depuis le lien .md d'une feature de la liste.
      await tester.tap(
        find.byKey(const ValueKey('portfolio-initiative-header-init_sales')),
      );
      await tester.pumpAndSettle();

      renderedHtmlFile = null;
      final initFeatureBtn = find.byKey(
        const ValueKey(
          'portfolio-initiative-feature-preview-cdc-md-feat_billing',
        ),
      );
      expect(initFeatureBtn, findsOneWidget);
      await tester.ensureVisible(initFeatureBtn);
      await tester.pumpAndSettle();
      await tester.tap(initFeatureBtn);
      await waitForMockSurface();

      expect(
        find.byKey(const ValueKey('spec-md-viewer-dialog')),
        findsOneWidget,
      );
      final htmlBillingInit = await tester.runAsync(
        () => renderedHtmlFile!.readAsString(),
      );
      expect(htmlBillingInit, contains('Génération facture Factur-X'));

      await tester.tap(find.byTooltip('Fermer'));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'ProjectInitiativesView : hiérarchie des tuiles INIT-/FEAT- et focus IA indépendant de la navigation',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final now = DateTime.utc(2026, 12, 6);
      final project = SpecForgeProject(
        id: 'proj_hierarchy',
        name: 'BudgetCore',
        initialIdea: 'Pilotage budgétaire',
        createdAt: now,
        updatedAt: now,
        initiatives: [
          SpecInitiative(
            id: 'init_budget',
            code: 'INIT-01',
            name: 'Cadrage Budgétaire & Enveloppes',
            targetTimeframe: 'MVP - Q1',
            features: [
              SpecFeatureSpec.create(
                id: 'feat_tree',
                code: 'FEAT-01',
                name: 'Arborescence analytique',
              ),
              SpecFeatureSpec.create(
                id: 'feat_nocode',
                code: '',
                name: 'Ajustements sans code',
              ),
            ],
          ),
          SpecInitiative(
            id: 'init_nocode',
            code: '',
            name: 'Initiative sans code',
            features: [
              SpecFeatureSpec.create(
                id: 'feat_other',
                code: 'FEAT-02',
                name: 'Contrôle des engagements',
              ),
            ],
          ),
        ],
        activeFeatureId: 'feat_tree',
      );

      final store = _MemorySpecProjectStore();
      await store.saveProject(project);
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.openProject(project.id);

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(useMaterial3: true),
          home: Scaffold(
            body: ProjectInitiativesView(
              controller: controller,
              initialStep: SpecPortfolioWizardStep.initiatives,
              onOpenWizard: (_) {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final initHeaderFinder = find.byKey(
        const ValueKey('portfolio-initiative-header-init_budget'),
      );
      final featTileFinder = find.byKey(
        const ValueKey('portfolio-feature-tile-feat_tree'),
      );
      expect(initHeaderFinder, findsOneWidget);
      expect(featTileFinder, findsOneWidget);
      final activeFeatureId = controller.project!.activeFeatureId;
      for (final tile in [initHeaderFinder, featTileFinder]) {
        await tester.tap(
          find.descendant(
            of: tile,
            matching: find.byIcon(Icons.center_focus_weak_outlined),
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('Focus IA (2)'), findsOneWidget);
      expect(controller.project!.activeFeatureId, activeFeatureId);

      // Le titre de l'initiative est séparé du badge INIT-01 et typographiquement plus grand que celui de la feature.
      final initTitleText = tester.widget<Text>(
        find.descendant(
          of: initHeaderFinder,
          matching: find.text('Cadrage Budgétaire & Enveloppes'),
        ),
      );
      final featTitleText = tester.widget<Text>(
        find.descendant(
          of: featTileFinder,
          matching: find.text('Arborescence analytique'),
        ),
      );
      expect(
        initTitleText.style!.fontSize!,
        greaterThan(featTitleText.style!.fontSize!),
      );
      expect(initTitleText.style!.fontWeight, FontWeight.w700);

      // Le code INIT-01 est affiché dans son badge dédié, distinct de l'étiquette FEAT-01.
      expect(
        find.descendant(of: initHeaderFinder, matching: find.text('INIT-01')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: featTileFinder, matching: find.text('FEAT-01')),
        findsOneWidget,
      );

      // Repli sans code : icône fallback présente sur l'initiative sans code.
      final noCodeHeaderFinder = find.byKey(
        const ValueKey('portfolio-initiative-header-init_nocode'),
      );
      expect(
        find.descendant(
          of: noCodeHeaderFinder,
          matching: find.byIcon(Icons.layers_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: noCodeHeaderFinder,
          matching: find.text('Initiative sans code'),
        ),
        findsOneWidget,
      );

      // Pas de bordure gauche sur l'en-tête d'initiative, et la sélection de feat_tree
      // met en avant sa carte parente init_budget exactement comme lors de la sélection directe de l'initiative.
      final activeTheme = Theme.of(
        tester.element(find.byKey(const ValueKey('portfolio-tree-pane'))),
      );
      final initCardActive = tester.widget<Card>(
        find.byKey(const ValueKey('portfolio-initiative-card-init_budget')),
      );
      final initCardInactive = tester.widget<Card>(
        find.byKey(const ValueKey('portfolio-initiative-card-init_nocode')),
      );
      expect(
        (initCardActive.shape! as RoundedRectangleBorder).side.color,
        activeTheme.colorScheme.primary,
      );
      expect(
        (initCardActive.shape! as RoundedRectangleBorder).side.width,
        1.5,
      );
      expect(
        (initCardInactive.shape! as RoundedRectangleBorder).side.color,
        activeTheme.colorScheme.outlineVariant,
      );

      final headerContainer = tester.widget<Container>(
        find
            .descendant(
              of: initHeaderFinder,
              matching: find.byType(Container),
            )
            .first,
      );
      final headerDeco = headerContainer.decoration! as BoxDecoration;
      expect((headerDeco.border! as Border).left, BorderSide.none);
      expect(
        headerDeco.color,
        isNot(activeTheme.colorScheme.primaryContainer.withValues(alpha: 0.65)),
      );

      // En sélectionnant directement l'initiative, le fond de l'en-tête passe bien en surbrillance.
      await tester.tap(initHeaderFinder);
      await tester.pumpAndSettle();
      final selectedHeaderContainer = tester.widget<Container>(
        find
            .descendant(
              of: initHeaderFinder,
              matching: find.byType(Container),
            )
            .first,
      );
      expect(
        (selectedHeaderContainer.decoration! as BoxDecoration).color,
        activeTheme.colorScheme.primaryContainer.withValues(alpha: 0.65),
      );

      // Replier INIT-01 masque ses features sans erreur.
      await tester.tap(
        find.descendant(
          of: initHeaderFinder,
          matching: find.byIcon(Icons.expand_more_rounded),
        ),
      );
      await tester.pumpAndSettle();
      expect(featTileFinder, findsNothing);
    },
  );

  testWidgets(
    'AppBar feature switcher : élargit le menu déroulant pour les libellés longs de FEAT',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});

      final now = DateTime.utc(2026, 12, 12);
      final longFeat = SpecFeatureSpec.create(
        id: 'feat_auth_mfa',
        code: 'FEAT-01',
        name:
            'Authentification multi-canaux, sécurité anti-fraude & MFA navigateur',
      );
      final project = SpecForgeProject(
        id: 'proj_wide_menu',
        name: 'OpenCE',
        initialIdea: 'Plateforme CSE',
        createdAt: now,
        updatedAt: now,
        activeFeatureId: longFeat.id,
        initiatives: [
          SpecInitiative(
            id: 'init_sec',
            code: 'INIT-01',
            name: 'Socle Identité, Accès Multi-Canaux & Sécurité',
            features: [longFeat],
          ),
        ],
      );

      final store = _MemorySpecProjectStore();
      await store.saveProject(project);
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.openProject(project.id);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          persistPrism: false,
          persistPageVisibility: false,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('spec-link-initiatives')));
      await tester.pumpAndSettle();

      final specCard = find.byKey(const ValueKey('portfolio-open-wizard-spec'));
      await tester.ensureVisible(specCard);
      await tester.pumpAndSettle();
      await tester.tap(specCard);
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('spec-appbar-feature-switcher')),
      );
      await tester.pumpAndSettle();

      final longItem = find.byKey(
        ValueKey('spec-appbar-feature-item-${longFeat.id}'),
      );
      expect(longItem, findsOneWidget);
      final itemWidth = tester.getSize(longItem).width;
      expect(itemWidth, greaterThan(500));
      expect(itemWidth, lessThanOrEqualTo(640));
    },
  );

  testWidgets(
    'ProjectInitiativesView : calcule analyzePortfolio en Isolate au-delà du seuil puis change de FEAT instantanément via le cache',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      SharedPreferences.setMockInitialValues(<String, Object>{});
      CrossFeatureObjectAnalyzer.clearPortfolioCache();

      final store = _MemorySpecProjectStore();
      final now = DateTime.utc(2026, 6, 1);

      SpecFeatureSpec buildFeat(int idx, {bool breaking = false}) =>
          SpecFeatureSpec(
            id: 'feat_iso_$idx',
            code: 'FEAT-0$idx',
            name: 'Feature Isolate $idx',
            status: idx == 1
                ? SpecPortfolioStatus.validated
                : SpecPortfolioStatus.inProgress,
            businessObjects: <BusinessObjectSpec>[
              BusinessObjectSpec(
                id: 'obj_profile',
                name: 'CustomerProfileData',
                technicalName: 'CustomerProfileData',
                aggregateRoot: true,
                attributes: <BusinessAttribute>[
                  BusinessAttribute(
                    id: 'attr_cid',
                    name: 'customerId',
                    type: breaking
                        ? BusinessAttributeType.integer
                        : BusinessAttributeType.string,
                    required: true,
                  ),
                ],
              ),
            ],
            businessRules: idx == 1
                ? <BusinessRuleSpec>[
                    BusinessRuleSpec(
                      id: 'rg_iso_1',
                      code: 'RG-001',
                      title: 'Format customerId',
                      targetObjectIds: const <String>['obj_profile'],
                      targetAttributes: const <String>['customerId'],
                      condition: 'customerId != ""',
                      effect: 'Profil valide',
                    ),
                  ]
                : const <BusinessRuleSpec>[],
          );

      final features = <SpecFeatureSpec>[
        buildFeat(1),
        buildFeat(2),
        buildFeat(3, breaking: true),
        buildFeat(4),
        buildFeat(5),
      ];

      final seeded = SpecForgeProject(
        id: 'proj_isolate_portfolio',
        name: 'BigRCU',
        initialIdea: 'Référentiel client',
        createdAt: now,
        updatedAt: now,
        initiatives: <SpecInitiative>[
          SpecInitiative(
            id: 'init_iso',
            code: 'INIT-01',
            name: 'Référentiel',
            features: features,
          ),
        ],
        activeFeatureId: 'feat_iso_2',
      );
      await store.saveProject(seeded);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        workspaceStore: SpecWorkspaceStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => ProjectInitiativesView(
                controller: controller,
                onOpenWizard: (_) {},
              ),
            ),
          ),
        ),
      );

      // Laisse l'Isolate réel terminer son exécution puis pompe le résultat.
      await tester.runAsync(() async {
        for (var attempt = 0; attempt < 50; attempt++) {
          if (CrossFeatureObjectAnalyzer.cachedPortfolioFor(
                controller.project!,
              ) !=
              null) {
            break;
          }
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();

      // Le badge d'alerte de FEAT-03 est bien affiché dans l'arbre.
      expect(
        find.byKey(const ValueKey('portfolio-feature-obj-warning-feat_iso_3')),
        findsOneWidget,
      );

      // Le clic sur FEAT-03 réutilise le cache sans relancer d'Isolate.
      final cachedBeforeSwitch = CrossFeatureObjectAnalyzer.cachedPortfolioFor(
        controller.project!,
      );
      expect(cachedBeforeSwitch, isNotNull);

      await tester.tap(
        find.byKey(const ValueKey('portfolio-feature-tile-feat_iso_3')),
      );
      await tester.pump();

      expect(controller.project!.activeFeatureId, 'feat_iso_3');
      expect(
        CrossFeatureObjectAnalyzer.cachedPortfolioFor(controller.project!),
        same(cachedBeforeSwitch),
      );
      expect(find.text('Analyse inter-features…'), findsNothing);
      await tester.tap(
        find.byKey(const ValueKey('portfolio-feature-open-sharing')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Analyse des partages en cours…'), findsNothing);
      expect(find.text('Divergence cassante'), findsOneWidget);
      expect(find.text('1 impact'), findsOneWidget);
    },
  );

  testWidgets(
    'ProjectInitiativesView & PortfolioSlicingAiAgent : renomme le projet via le bouton d’en-tête et via specPatch.projectName',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final store = _MemorySpecProjectStore();
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        aiService: _ScriptedPortfolioAiService(const []),
      );
      addTearDown(controller.dispose);

      await controller.createProjectFromIdea(
        idea: 'Gestion de flotte automobile',
        name: 'Flotte Initiale',
        autoKickoff: false,
      );

      // 1. Renommage via PortfolioSlicingAiAgent.applyPatch (specPatch.projectName).
      final patched = PortfolioSlicingAiAgent.applyPatch(
        controller.project!,
        const <String, Object?>{'projectName': 'Flotte Entreprise'},
      );
      expect(patched.project.name, 'Flotte Entreprise');
      expect(patched.summary, contains('Flotte Entreprise'));

      // 2. Renommage via le bouton IHM de ProjectInitiativesView.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => ProjectInitiativesView(
                controller: controller,
                onOpenWizard: (_) {},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Flotte Initiale — Initiatives & Features'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('portfolio-rename-project-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('portfolio-rename-project-dialog')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('portfolio-rename-project-field')),
        'Flotte Groupe 2026',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('portfolio-rename-project-confirm-btn')),
      );
      await tester.pumpAndSettle();

      expect(controller.project?.name, 'Flotte Groupe 2026');
      expect(
        find.text('Flotte Groupe 2026 — Initiatives & Features'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'PortfolioBriefWorkspace : le bouton Importer un dossier importe récursivement les fichiers compatibles, ignore les binaires et déduplique au ré-import',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final tempRoot = Directory.systemTemp.createTempSync('brief_folder_');
      addTearDown(() {
        if (tempRoot.existsSync()) {
          tempRoot.deleteSync(recursive: true);
        }
      });
      final briefDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}dossier-brief',
      )..createSync(recursive: true);
      File(
        '${briefDir.path}${Platform.pathSeparator}prd_cadre.md',
      ).writeAsStringSync('# PRD Cadre\nPérimètre initial.');
      Directory(
        '${briefDir.path}${Platform.pathSeparator}epics',
      ).createSync(recursive: true);
      File(
        '${briefDir.path}${Platform.pathSeparator}epics${Platform.pathSeparator}E03.toml',
      ).writeAsStringSync('id = "E03"\n');
      File(
        '${briefDir.path}${Platform.pathSeparator}binaire.bin',
      ).writeAsBytesSync([0x00, 0x01, 0x02]);

      final store = _MemorySpecProjectStore();
      final now = DateTime.utc(2026, 12, 16);
      final project = SpecForgeProject(
        id: 'proj_brief_folder',
        name: 'BriefFolderDemo',
        initialIdea: 'Import de dossier de brief',
        createdAt: now,
        updatedAt: now,
      );
      await store.saveProject(project);

      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryDictStore(),
        domainCatalogStore: _MemoryDomainStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        aiService: _FakePortfolioAiService(),
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.openProject(project.id);

      String? nextPickedPath;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListenableBuilder(
              listenable: controller,
              builder: (_, _) => ProjectInitiativesView(
                controller: controller,
                onOpenWizard: (_) {},
                pickDirectory: (_) async => nextPickedPath,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final folderBtn = find.byKey(
        const ValueKey('portfolio-brief-import-folder-btn'),
      );
      expect(folderBtn, findsOneWidget);

      // 1. Annulation du sélecteur -> aucun document ni erreur.
      nextPickedPath = null;
      await tester.tap(folderBtn);
      await tester.pumpAndSettle();
      expect(controller.project!.briefDocuments, isEmpty);
      expect(
        find.byKey(const ValueKey('portfolio-brief-import-notice')),
        findsNothing,
      );

      Future<void> pumpIoUntil(bool Function() condition) async {
        await tester.pump();
        for (var i = 0; i < 40; i++) {
          if (condition()) break;
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)),
          );
          await tester.pump(const Duration(milliseconds: 25));
        }
        await tester.pumpAndSettle();
      }

      // 2. Import du dossier -> 2 fichiers compatibles chargés, 1 binaire ignoré.
      nextPickedPath = briefDir.path;
      await tester.tap(folderBtn);
      await pumpIoUntil(() => controller.project!.briefDocuments.length == 2);

      expect(
        controller.project!.briefDocuments.map((d) => d.name).toList(),
        ['dossier-brief/epics/E03.toml', 'dossier-brief/prd_cadre.md'],
      );
      expect(find.text('dossier-brief/prd_cadre.md'), findsOneWidget);
      expect(find.text('dossier-brief/epics/E03.toml'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('portfolio-brief-import-notice')),
        findsOneWidget,
      );
      expect(
        find.textContaining('2 fichiers importés depuis « dossier-brief »'),
        findsOneWidget,
      );
      expect(find.textContaining('1 ignoré'), findsOneWidget);

      // 3. Ré-import du même dossier -> déduplication propre sans ajout en double.
      await tester.tap(folderBtn);
      await pumpIoUntil(
        () => find
            .textContaining(
              'Tous les fichiers compatibles de « dossier-brief » sont déjà présents',
            )
            .evaluate()
            .isNotEmpty,
      );

      expect(controller.project!.briefDocuments.length, 2);
      expect(
        find.textContaining(
          'Tous les fichiers compatibles de « dossier-brief » sont déjà présents',
        ),
        findsOneWidget,
      );
    },
  );
}

class _ScriptedPortfolioAiService implements SpecAiService {
  _ScriptedPortfolioAiService(this._responses);

  final List<Map<String, Object?>> _responses;
  int _cursor = 0;

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}

  @override
  Stream<GeminiStreamEvent> streamTurn({
    required SpecForgeStage stage,
    required String prompt,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<Map<String, Object?>>? conversationContents,
    bool enforceJsonResponse = true,
    String? systemInstructionOverride,
    String? staticGuideOverride,
  }) async* {
    final payload = _responses[_cursor < _responses.length
        ? _cursor++
        : _responses.length - 1];
    final encoded = jsonEncode(payload);
    yield GeminiStreamEvent(
      deltaText: encoded,
      accumulatedText: encoded,
      isDone: true,
      usedContextCache: false,
    );
  }
}
