import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _NoOpAiService implements SpecAiService {
  _NoOpAiService({this.cannedJsonResponse, this.cannedUsage});

  final String? cannedJsonResponse;
  final AiUsageMetrics? cannedUsage;
  final List<String> prompts = <String>[];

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
  }) {
    prompts.add(prompt);
    final payload = cannedJsonResponse;
    if (payload == null) return const Stream<GeminiStreamEvent>.empty();
    return Stream<GeminiStreamEvent>.fromIterable(<GeminiStreamEvent>[
      GeminiStreamEvent(
        deltaText: payload,
        accumulatedText: payload,
        isDone: true,
        usedContextCache: false,
        usage: cannedUsage,
      ),
    ]);
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

class _MemoryProjectStore extends SpecProjectStore {
  _MemoryProjectStore() : super(Directory('memory_us_wizard_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastId;

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in _projects.values)
      SpecProjectSummary(
        id: p.id,
        name: p.name,
        initialIdea: p.initialIdea,
        currentStage: p.currentStage,
        updatedAt: p.updatedAt,
        objectCount: p.businessObjects.length,
        ruleCount: p.businessRules.length,
      ),
  ];

  @override
  Future<SpecForgeProject?> loadProject(String id) async => _projects[id];

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    _projects[project.id] = project;
    _lastId = project.id;
  }

  @override
  Future<void> deleteProject(String id) async {
    _projects.remove(id);
  }

  @override
  Future<String?> getLastActiveProjectId() async => _lastId;

  @override
  Future<void> setLastActiveProjectId(String? id) async {
    _lastId = id;
  }
}

class _MemoryRunStore extends RunCatalogStore {
  _MemoryRunStore() : super(Directory('memory_us_wizard_store'));

  RunCatalog _catalog = RunCatalog.empty;
  List<SpecChatMessage> _chat = const <SpecChatMessage>[];
  List<SpecChatMessage> _reqChat = const <SpecChatMessage>[];

  @override
  Future<RunCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(RunCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => _chat;

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {
    _chat = List<SpecChatMessage>.unmodifiable(messages);
  }

  @override
  Future<List<SpecChatMessage>> loadRequestsChatMessages() async => _reqChat;

  @override
  Future<void> saveRequestsChatMessages(List<SpecChatMessage> messages) async {
    _reqChat = List<SpecChatMessage>.unmodifiable(messages);
  }
}

class _MemoryGlossaryStore extends CompanyGlossaryStore {
  _MemoryGlossaryStore() : super(Directory('memory_us_wizard_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryModelDictStore extends ModelDictionaryStore {
  _MemoryModelDictStore() : super(Directory('memory_us_wizard_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;
}

class _MemoryRateCardStore extends EnterpriseRateCardStore {
  _MemoryRateCardStore() : super(Directory('memory_us_wizard_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;
}

class _MemoryAdrStore extends AdrCatalogStore {
  _MemoryAdrStore() : super(Directory('memory_us_wizard_store'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryDomainStore extends DomainCatalogStore {
  _MemoryDomainStore() : super(Directory('memory_us_wizard_store'));

  @override
  Future<DomainCatalog> load() async => DomainCatalog.empty;

  @override
  Future<void> save(DomainCatalog catalog) async {}
}

SpecForgeProject _createTestProject() {
  final now = DateTime.utc(2026, 6, 1);
  final feature = SpecFeatureSpec(
    id: 'feat_orders',
    code: 'FEAT-01',
    name: 'Gestion des commandes',
    description: 'Créer et suivre une commande client.',
    status: SpecPortfolioStatus.validated,
    vision: SpecVision(
      valueProposition: 'Fluidifier la prise de commande',
      personas: [SpecPersona(id: 'p1', name: 'Commercial', role: 'Ventes')],
    ),
    cahierDesCharges: SpecCahierDesCharges(
      functionalRequirements: [
        FunctionalRequirement(
          id: 'req_1',
          code: 'EXF-001',
          title: 'Créer une commande',
          priority: RequirementPriority.must,
          actorIds: const ['p1'],
        ),
        FunctionalRequirement(
          id: 'req_orphan',
          code: 'EXF-002',
          title: 'Archiver une commande annulée',
          priority: RequirementPriority.could,
          actorIds: const ['p1'],
        ),
      ],
    ),
    businessRules: [
      BusinessRuleSpec(
        id: 'rg_1',
        code: 'RG-001',
        title: 'Client actif requis',
      ),
    ],
    uxSpec: UxForgeSpec(
      screens: [
        UxScreenSpec(
          id: 'scr_1',
          code: 'SCR-001',
          name: 'Écran commande',
          requirementIds: const ['req_1'],
        ),
      ],
    ),
    qaSpec: QaForgeSpec(
      features: [
        GherkinFeatureSpec(
          id: 'bdd_1',
          code: 'BDD-001',
          title: 'Création commande client',
          narrative:
              'En tant que Commercial\nJe veux créer une commande\nAfin de lancer la préparation',
          scenarios: [
            GherkinScenarioSpec(
              id: 'scn_1',
              code: 'SCN-001',
              title: 'Création commande nominale',
              requirementIds: const ['EXF-001'],
              businessRuleIds: const ['RG-001'],
              screenIds: const ['SCR-001'],
              steps: [
                GherkinStep(
                  id: 'st_1',
                  keyword: GherkinStepKeyword.given,
                  text: 'un client actif',
                ),
                GherkinStep(
                  id: 'st_2',
                  keyword: GherkinStepKeyword.when,
                  text: 'le commercial valide la commande',
                ),
                GherkinStep(
                  id: 'st_3',
                  keyword: GherkinStepKeyword.then,
                  text: 'la commande est enregistrée',
                ),
              ],
            ),
          ],
        ),
      ],
    ),
  );

  return SpecForgeProject(
    id: 'proj_orders',
    name: 'CRM Commandes',
    initialIdea: 'Prise de commande',
    createdAt: now,
    updatedAt: now,
    initiatives: [
      SpecInitiative(
        id: 'init_1',
        code: 'INIT-01',
        name: 'Ventes',
        features: [feature],
      ),
    ],
    activeFeatureId: feature.id,
  );
}

void main() {
  Future<SpecForgeController> createControllerWithProject(
    SpecForgeProject project, {
    SpecAiService? aiService,
  }) async {
    final store = _MemoryProjectStore();
    await store.saveProject(project);
    final controller = SpecForgeController(
      store: store,
      aiService: aiService ?? _NoOpAiService(),
      glossaryStore: _MemoryGlossaryStore(),
      modelDictionaryStore: _MemoryModelDictStore(),
      enterpriseRateCardStore: _MemoryRateCardStore(),
      adrCatalogStore: _MemoryAdrStore(),
      domainCatalogStore: _MemoryDomainStore(),
      runCatalogStore: _MemoryRunStore(),
      buildBacklogStore: _MemoryRunStore(),
    );
    addTearDown(controller.dispose);
    await controller.initialize(restoreLastProject: false);
    await controller.openProject(project.id);
    return controller;
  }

  testWidgets(
    'SpecLinksView place Wizard User Stories avant Promouvoir vers Design, l’ouvre dans SpecForgeShell et déroule les 5 étapes',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final controller = await createControllerWithProject(project);

      await tester.pumpWidget(
        MaterialApp(
          home: SpecForgeShell(menuModeController: classicMenu(), controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      final usTile = find.byKey(const ValueKey('spec-link-user_story_wizard'));
      final promoteTile = find.byKey(
        const ValueKey('spec-link-promote_to_design'),
      );
      expect(usTile, findsOneWidget);
      expect(promoteTile, findsOneWidget);
      expect(
        tester.getTopLeft(usTile).dx,
        lessThan(tester.getTopLeft(promoteTile).dx),
      );

      // Ouvre le Wizard User Stories depuis la tuile SpecLinksView
      await tester.ensureVisible(usTile);
      await tester.tap(usTile);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('user-story-wizard-page')), findsOneWidget);
      // Bouton « Backlog » supprimé ; Chat IA absent sur les étapes 1 et 2
      expect(find.byKey(const ValueKey('us-wizard-close-button')), findsNothing);
      expect(find.byKey(const ValueKey('us-wizard-ai-chat-pane')), findsNothing);
      // Feature partielle sur UX/QA (étapes non marquées validated) -> bandeau souple affiché
      expect(
        find.byKey(const ValueKey('us-wizard-readiness-warning-banner')),
        findsOneWidget,
      );

      // Étape 1 -> Étape 2 (Stratégie)
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('us-wizard-step2-body')), findsOneWidget);
      expect(find.byKey(const ValueKey('us-wizard-ai-chat-pane')), findsNothing);

      // Génération déterministe -> Étape 3 (Atelier 3 colonnes split + Chat IA + actions rapides + Markdown par défaut)
      final genBtn = find.byKey(
        const ValueKey('us-wizard-generate-deterministic-btn'),
      );
      await tester.ensureVisible(genBtn);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('us-wizard-ai-chat-pane')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('us-wizard-chat-quick-actions')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('us-wizard-chat-split-handle')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('us-wizard-step3-body')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('us-wizard-workshop-split-handle')),
        findsOneWidget,
      );
      expect(find.text('Création commande client'), findsWidgets);
      expect(find.textContaining('Optimiser SPIDR'), findsOneWidget);
      // Aperçu Markdown en 1er (gauche) et actif par défaut
      final previewSeg = find.text('Aperçu Markdown');
      final editSeg = find.text('Édition structurée');
      expect(
        tester.getTopLeft(previewSeg).dx,
        lessThan(tester.getTopLeft(editSeg).dx),
      );
      expect(find.textContaining('User Story'), findsWidgets);
      expect(find.byKey(const ValueKey('us-wizard-draft-title-field')), findsNothing);

      // Étape 3 -> Étape 4 (Couverture & INVEST) : Chat IA + actions rapides dédiées, EXF-002 (Could) est signalé orphelin
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('us-wizard-ai-chat-pane')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('us-wizard-chat-quick-actions')),
        findsOneWidget,
      );
      expect(find.text('Actions rapides (Couverture & INVEST)'), findsOneWidget);
      expect(find.byKey(const ValueKey('us-wizard-step4-body')), findsOneWidget);
      expect(find.byKey(const ValueKey('orphan-req-req_orphan')), findsOneWidget);

      // Créer une US dédiée pour l'artefact orphelin EXF-002
      final createOrphanBtn = find.descendant(
        of: find.byKey(const ValueKey('orphan-req-req_orphan')),
        matching: find.text('Créer US'),
      );
      await tester.ensureVisible(createOrphanBtn);
      await tester.tap(createOrphanBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('orphan-req-req_orphan')), findsNothing);

      // Étape 4 -> Étape 5 (Confirmation & Création)
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('us-wizard-step5-body')), findsOneWidget);

      // Valide la création des 2 User Stories dans le Backlog de Build
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();

      final created = controller
          .requestsCatalogFor(RequestsBacklogScope.build)
          .requests;
      expect(created.length, 2);
      expect(created.first.links.featureId, 'feat_orders');
      expect(created.first.links.gherkinScenarioIds, contains('scn_1'));
      expect(created.first.acceptanceCriteria, contains('SCN-001'));
    },
  );

  testWidgets(
    'les barres d’en-tête des backlogs Run et Build n’affichent pas de bouton Wizard User Stories',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final controller = await createControllerWithProject(project);

      for (final scope in RequestsBacklogScope.values) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RunRequestsView(
                controller: controller,
                backlogScope: scope,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Wizard User Stories'), findsNothing);
      }
    },
  );

  testWidgets(
    'ProjectInitiativesView expose le bouton Générer User Stories sur la Feature',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final controller = await createControllerWithProject(project);

      SpecInitiative? capturedInit;
      SpecFeatureSpec? capturedFeat;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectInitiativesView(
              controller: controller,
              initialStep: SpecPortfolioWizardStep.initiatives,
              onOpenWizard: (_) {},
              onGenerateUserStories: (init, feat) {
                capturedInit = init;
                capturedFeat = feat;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final btn = find.byKey(
        const ValueKey('portfolio-feature-generate-user-stories-btn'),
      );
      expect(btn, findsOneWidget);
      await tester.tap(btn);
      await tester.pumpAndSettle();

      expect(capturedInit?.id, 'init_1');
      expect(capturedFeat?.id, 'feat_orders');
    },
  );

  testWidgets(
    'RunRequestEditorView affiche la carte Traçabilité Feature et resynchronise depuis la Feature',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final controller = await createControllerWithProject(project);

      final request = RunRequest(
        id: 'runreq_us1',
        code: 'REQ-001',
        title: 'Création commande client',
        description: 'Ancienne description',
        acceptanceCriteria: '',
        links: RunRequestLinks(
          projectId: project.id,
          initiativeId: project.activeInitiative.id,
          featureId: project.activeFeature.id,
          requirementIds: const ['req_1'],
          businessRuleIds: const ['rg_1'],
          screenIds: const ['scr_1'],
          gherkinScenarioIds: const ['scn_1'],
        ),
      );

      RunRequest? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RunRequestEditorView(
              request: request,
              runCatalog: RunCatalog.empty,
              domainCatalog: DomainCatalog.empty,
              adrCatalog: AdrCatalog.empty,
              backlogScope: RequestsBacklogScope.build,
              controller: controller,
              onSave: (updated) async => saved = updated,
              onCancel: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // La carte de traçabilité Feature est visible
      final traceCard = find.byKey(
        const ValueKey('request-editor-feature-traceability-card'),
      );
      expect(traceCard, findsOneWidget);

      final resyncBtn = find.byKey(
        const ValueKey('request-editor-resync-feature-btn'),
      );
      await tester.ensureVisible(resyncBtn);
      await tester.tap(resyncBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('request-editor-resync-dialog')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('request-editor-resync-confirm-btn')),
      );
      await tester.pumpAndSettle();

      // Enregistre et vérifie que la description et les critères Gherkin ont été resynchronisés
      await tester.tap(
        find.byKey(const ValueKey('request-editor-save-button')),
      );
      await tester.pumpAndSettle();

      expect(saved, isNotNull);
      expect(saved!.description, contains('EXF-001'));
      expect(saved!.acceptanceCriteria, contains('SCN-001'));
      expect(saved!.links.featureId, 'feat_orders');
    },
  );

  testWidgets(
    'les codes EXF, RG, SCR et SCN sont cliquables dans le Wizard US et dans les backlogs et redirigent vers Spec, UX ou Gherkin',
    (tester) async {
      tester.view.physicalSize = const Size(2200, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final controller = await createControllerWithProject(project);

      // 1. Crée une US dans le Backlog de Build avec EXF-001, RG-001, SCR-001, SCN-001 en Markdown
      final builtReq = UserStorySlicingEngine.buildRunRequestsFromDrafts(
        drafts: UserStorySlicingEngine.generateDeterministicDrafts(
          project: project,
          feature: project.activeFeature,
          config: UserStorySlicingConfig(),
        ),
        project: project,
        initiative: project.activeInitiative,
        feature: project.activeFeature,
        targetCatalog: RunCatalog.empty,
      ).first;
      await controller.createUserStoriesBatch(
        [builtReq],
        scope: RequestsBacklogScope.build,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: SpecForgeShell(menuModeController: classicMenu(), controller: controller),
        ),
      );
      await tester.pumpAndSettle();

      // 2. Test dans le Wizard US : clic sur `EXF-001` -> Wizard Spécification (specifications)
      final usTile = find.byKey(const ValueKey('spec-link-user_story_wizard'));
      await tester.ensureVisible(usTile);
      await tester.tap(usTile);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      final genBtn = find.byKey(
        const ValueKey('us-wizard-generate-deterministic-btn'),
      );
      await tester.ensureVisible(genBtn);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();

      final wizardExfLink = find.byKey(const ValueKey('md-artifact-EXF-001')).first;
      await tester.ensureVisible(wizardExfLink);
      await tester.tap(wizardExfLink);
      await tester.pumpAndSettle();
      expect(controller.project!.currentStage, SpecForgeStage.specifications);

      // 3. Test dans le Backlog de Build : clic sur `RG-001`, `SCR-001`, `SCN-001`
      Future<void> openBuildBacklog() async {
        await tester.tap(find.text('Build').first);
        await tester.pumpAndSettle();
        final backlogTile = find.text('Backlog de build').first;
        await tester.ensureVisible(backlogTile);
        await tester.tap(backlogTile);
        await tester.pumpAndSettle();
      }

      await openBuildBacklog();
      final rgLink = find.byKey(const ValueKey('md-artifact-RG-001')).first;
      await tester.ensureVisible(rgLink);
      await tester.tap(rgLink);
      await tester.pumpAndSettle();
      expect(controller.project!.currentStage, SpecForgeStage.businessRules);

      await openBuildBacklog();
      final scrLink = find.byKey(const ValueKey('md-artifact-SCR-001')).first;
      await tester.ensureVisible(scrLink);
      await tester.tap(scrLink);
      await tester.pumpAndSettle();
      expect(
        controller.project!.uxSpec.currentStage,
        UxForgeStage.screenBlueprints,
      );

      await openBuildBacklog();
      final scnLink = find.byKey(const ValueKey('md-artifact-SCN-001')).first;
      await tester.ensureVisible(scnLink);
      await tester.tap(scnLink);
      await tester.pumpAndSettle();
      expect(
        controller.project!.qaSpec.currentStage,
        QaForgeStage.gherkinFeatures,
      );
    },
  );

  testWidgets(
    'le bouton Three Amigos dans l’étape 3 du Wizard US ouvre ThreeAmigosView, revient au wizard et évite tout doublon à l’étape 5',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final controller = await createControllerWithProject(project);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UserStoryWizardView(
              controller: controller,
              backlogScope: RequestsBacklogScope.build,
              initialProjectId: project.id,
              initialInitiativeId: project.activeInitiative.id,
              initialFeatureId: project.activeFeature.id,
              onCancel: () {},
              onCreated: (_, {openEditorRequestId}) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Étape 1 -> Étape 2 -> Génération -> Étape 3
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      final genBtn = find.byKey(
        const ValueKey('us-wizard-generate-deterministic-btn'),
      );
      await tester.ensureVisible(genBtn);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();

      // Clic sur le bouton Three Amigos
      final threeAmigosBtn = find.byKey(
        const ValueKey('us-wizard-three-amigos-button'),
      );
      expect(threeAmigosBtn, findsOneWidget);
      await tester.ensureVisible(threeAmigosBtn);
      await tester.tap(threeAmigosBtn);
      await tester.pumpAndSettle();

      // ThreeAmigosView est ouverte sur le ticket créé
      expect(find.byType(ThreeAmigosView), findsOneWidget);
      final afterOpen = controller
          .requestsCatalogFor(RequestsBacklogScope.build)
          .requests;
      expect(afterOpen.length, 1);

      // Retour depuis ThreeAmigosView vers l'étape 3 du wizard
      final backBtn = find.byIcon(Icons.arrow_back_rounded).first;
      await tester.tap(backBtn);
      await tester.pumpAndSettle();
      expect(find.byType(ThreeAmigosView), findsNothing);
      expect(find.byKey(const ValueKey('us-wizard-step3-body')), findsOneWidget);

      // Étape 3 -> Étape 4 -> Étape 5 -> Création finale : toujours 1 ticket (aucun doublon)
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();

      final finalCatalog = controller
          .requestsCatalogFor(RequestsBacklogScope.build)
          .requests;
      expect(finalCatalog.length, 1);
      expect(finalCatalog.single.id, afterOpen.single.id);
    },
  );

  testWidgets(
    'le chat IA de l’étape 3 expose le bouton Context et affiche les métriques IA (temps, tokens, coût)',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final fakeAi = _NoOpAiService(
        cannedJsonResponse: jsonEncode(<String, Object?>{
          'message': 'Découpage affiné selon la stratégie SPIDR.',
          'askUser': null,
          'specPatch': null,
        }),
        cannedUsage: const AiUsageMetrics(
          model: 'gemini-2.5-flash',
          inputTokens: 1200,
          outputTokens: 350,
          durationMs: 1450,
          reportedCostUsd: 0.0025,
        ),
      );
      final controller = await createControllerWithProject(
        project,
        aiService: fakeAi,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UserStoryWizardView(
              controller: controller,
              backlogScope: RequestsBacklogScope.build,
              initialProjectId: project.id,
              initialInitiativeId: project.activeInitiative.id,
              initialFeatureId: project.activeFeature.id,
              onCancel: () {},
              onCreated: (_, {openEditorRequestId}) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Étape 1 -> Étape 2 -> Génération -> Étape 3
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      final genBtn = find.byKey(
        const ValueKey('us-wizard-generate-deterministic-btn'),
      );
      await tester.ensureVisible(genBtn);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();

      // 1. Bouton « Context » présent et ouvre la modale d'inspection du contexte IA
      final contextBtn = find.byKey(
        const ValueKey('us-wizard-chat-context-btn'),
      );
      expect(contextBtn, findsOneWidget);
      await tester.tap(contextBtn);
      await tester.pumpAndSettle();
      expect(find.textContaining('Assistant User Stories'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('spec-ai-context-close-btn')));
      await tester.pumpAndSettle();

      // 2. Exécute une action rapide et vérifie l'affichage des métriques IA (temps & coût)
      await tester.tap(find.byKey(const ValueKey('us-wizard-quick-action-0')));
      await tester.pumpAndSettle();

      expect(
        find.text('Découpage affiné selon la stratégie SPIDR.'),
        findsOneWidget,
      );
      expect(find.textContaining('€'), findsWidgets);
      expect(find.textContaining('tok'), findsWidgets);
    },
  );

  testWidgets(
    'affiche le code du ticket existant (REQ-xxx), permet de le détacher pour créer un nouveau ticket et distingue créations/MàJ à l’étape 5',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final controller = await createControllerWithProject(project);
      await controller.upsertRunRequest(
        RunRequest(
          id: 'req_existing_1',
          code: 'REQ-001',
          title: 'Création commande client',
          links: RunRequestLinks(
            projectId: project.id,
            initiativeId: project.activeInitiative.id,
            featureId: project.activeFeature.id,
            requirementIds: const ['req_1'],
            gherkinScenarioIds: const ['scn_1'],
          ),
        ),
        scope: RequestsBacklogScope.build,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UserStoryWizardView(
              controller: controller,
              backlogScope: RequestsBacklogScope.build,
              initialProjectId: project.id,
              initialInitiativeId: project.activeInitiative.id,
              initialFeatureId: project.activeFeature.id,
              onCancel: () {},
              onCreated: (_, {openEditorRequestId}) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Étape 1 -> Étape 2 -> Génération -> Étape 3
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      final genBtn = find.byKey(
        const ValueKey('us-wizard-generate-deterministic-btn'),
      );
      await tester.ensureVisible(genBtn);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();

      // Badge avec code ticket + bandeau de détachement dans le détail
      expect(find.text('Déjà dans backlog · REQ-001'), findsOneWidget);
      expect(find.text('Créer un nouveau ticket'), findsOneWidget);

      // Étape 3 -> Étape 4 -> Étape 5 : affiche « MàJ REQ-001 » et le libellé de MàJ
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();

      expect(find.text('MàJ REQ-001'), findsOneWidget);
      expect(find.text('Mettre à jour 1 User Story(ies)'), findsOneWidget);

      // Détache depuis l'étape 5 -> passe en mode « Nouveau » et crée un 2e ticket
      await tester.tap(find.byIcon(Icons.link_off_rounded));
      await tester.pumpAndSettle();

      expect(find.text('MàJ REQ-001'), findsNothing);
      expect(find.text('Nouveau'), findsOneWidget);
      expect(find.text('Créer 1 User Story(ies)'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();

      final catalog = controller
          .requestsCatalogFor(RequestsBacklogScope.build)
          .requests;
      expect(catalog, hasLength(2));
      expect(catalog.map((r) => r.code), containsAll(<String>['REQ-001', 'REQ-002']));
    },
  );

  testWidgets(
    'l’étape 4 (Couverture & INVEST) affiche le chat IA avec actions rapides dédiées, reste sur l’étape 4 et résorbe les orphelins en direct',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final fakeAi = _NoOpAiService(
        cannedJsonResponse: jsonEncode(<String, Object?>{
          'message': 'EXF-002 rattachée pour atteindre 100 % de couverture.',
          'askUser': null,
          'specPatch': <String, Object?>{
            'replaceAll': true,
            'stories': [
              <String, Object?>{
                'id': 'us_1',
                'order': 1,
                'title': 'Créer et archiver une commande client',
                'asA': 'Commercial',
                'iWant': 'créer et archiver une commande',
                'soThat': 'piloter le cycle complet sans perte de données',
                'complexity': 'medium',
                'estimatedEffortDays': 3.0,
                'requirementIds': ['req_1', 'req_orphan'],
                'businessRuleIds': ['rg_1'],
                'screenIds': ['scr_1'],
                'gherkinScenarioIds': ['scn_1'],
              },
            ],
          },
        }),
      );
      final controller = await createControllerWithProject(
        project,
        aiService: fakeAi,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UserStoryWizardView(
              controller: controller,
              backlogScope: RequestsBacklogScope.build,
              initialProjectId: project.id,
              initialInitiativeId: project.activeInitiative.id,
              initialFeatureId: project.activeFeature.id,
              onCancel: () {},
              onCreated: (_, {openEditorRequestId}) async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Étape 1 -> Étape 2 -> Génération -> Étape 3 -> Étape 4 (Couverture & INVEST)
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      final genBtn = find.byKey(
        const ValueKey('us-wizard-generate-deterministic-btn'),
      );
      await tester.ensureVisible(genBtn);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();

      // Chat IA visible à gauche + actions rapides Couverture & INVEST
      expect(find.byKey(const ValueKey('us-wizard-ai-chat-pane')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('us-wizard-chat-split-handle')),
        findsOneWidget,
      );
      expect(find.text('Actions rapides (Couverture & INVEST)'), findsOneWidget);
      expect(find.text('Rattacher 1 orphelin(s)'), findsOneWidget);
      expect(find.text('Créer US pour orphelins'), findsOneWidget);
      expect(find.text('Arbitrer orphelins (askUser)'), findsOneWidget);
      expect(find.byKey(const ValueKey('orphan-req-req_orphan')), findsOneWidget);

      // Clic sur l'action rapide « Rattacher 1 orphelin(s) »
      await tester.tap(find.text('Rattacher 1 orphelin(s)'));
      await tester.pumpAndSettle();

      // L'utilisateur reste bien sur l'étape 4, le prompt contient le diagnostic coverageAndInvest
      expect(find.byKey(const ValueKey('us-wizard-step4-body')), findsOneWidget);
      expect(fakeAi.prompts, hasLength(1));
      expect(fakeAi.prompts.single, contains('"coverageAndInvest"'));
      expect(fakeAi.prompts.single, contains('req_orphan'));

      // La couverture se met à jour en direct : 0 orphelin et nouvelles actions rapides 100 %
      expect(find.byKey(const ValueKey('orphan-req-req_orphan')), findsNothing);
      expect(
        find.text('EXF-002 rattachée pour atteindre 100 % de couverture.'),
        findsOneWidget,
      );
      expect(find.text('Audit final Couverture & INVEST'), findsOneWidget);
      expect(find.text('Optimiser ordre & dépendances'), findsOneWidget);
    },
  );
}
