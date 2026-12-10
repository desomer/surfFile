import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _NoOpAiService implements SpecAiService {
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
  }) => const Stream<GeminiStreamEvent>.empty();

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
    SpecForgeProject project,
  ) async {
    final store = _MemoryProjectStore();
    await store.saveProject(project);
    final controller = SpecForgeController(
      store: store,
      aiService: _NoOpAiService(),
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
    'parcours complet 5 étapes depuis RunRequestsView (Build) : avertissement souple, slicing, couverture orphelin & création backlog',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      final project = _createTestProject();
      final controller = await createControllerWithProject(project);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RunRequestsView(
              controller: controller,
              backlogScope: RequestsBacklogScope.build,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Ouvre le Wizard User Stories depuis la toolbar du Backlog de Build
      await tester.tap(
        find.byKey(const ValueKey('run-requests-user-story-wizard-button')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('user-story-wizard-page')), findsOneWidget);
      // Feature partielle sur UX/QA (étapes non marquées validated) -> bandeau souple affiché
      expect(
        find.byKey(const ValueKey('us-wizard-readiness-warning-banner')),
        findsOneWidget,
      );

      // Étape 1 -> Étape 2 (Stratégie)
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('us-wizard-step2-body')), findsOneWidget);

      // Génération déterministe -> Étape 3 (Atelier)
      final genBtn = find.byKey(
        const ValueKey('us-wizard-generate-deterministic-btn'),
      );
      await tester.ensureVisible(genBtn);
      await tester.tap(genBtn);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('us-wizard-step3-body')), findsOneWidget);
      expect(find.text('Création commande client'), findsWidgets);

      // Étape 3 -> Étape 4 (Couverture & INVEST) : EXF-002 (Could) est signalé orphelin
      await tester.tap(find.byKey(const ValueKey('us-wizard-next-button')));
      await tester.pumpAndSettle();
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
}
