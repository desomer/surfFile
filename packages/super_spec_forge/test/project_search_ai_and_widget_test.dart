import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryProjectStore extends SpecProjectStore {
  _MemoryProjectStore() : super(Directory('memory_project_search_store'));

  final Map<String, SpecForgeProject> projects = <String, SpecForgeProject>{};
  SpecForgeProject? activeProject;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    projects[project.id] = project;
    if (activeProject?.id == project.id) {
      activeProject = project;
    }
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    projects.remove(projectId);
    if (activeProject?.id == projectId) activeProject = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async {
    return [
      for (final p in projects.values)
        SpecProjectSummary(
          id: p.id,
          name: p.name,
          initialIdea: p.initialIdea,
          currentStage: p.currentStage,
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
          objectCount: p.businessObjects.length,
          ruleCount: p.businessRules.length,
          exampleMapCount: p.exampleMappings.length,
          journeyCount: p.uxSpec.journeys.length,
          screenCount: p.uxSpec.screens.length,
          featureCount: p.qaSpec.features.length,
          tddCaseCount: p.qaSpec.totalTddCaseCount,
          wbsItemCount: p.costSpec.wbsItems.length,
          runItemCount: p.costSpec.runItems.length,
          initiativeCount: p.initiatives.length,
          specFeatureCount: p.allFeatures.length,
          activeFeatureName: p.activeFeature.name,
          impactedDomainIds: {
            for (final f in p.allFeatures)
              for (final b in f.objectSyncBaselines.values)
                if (b.sourceDomainId.isNotEmpty) b.sourceDomainId,
          }.toList(),
        ),
    ];
  }

  @override
  Future<String?> getLastActiveProjectId() async => activeProject?.id;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryDomainStore extends DomainCatalogStore {
  _MemoryDomainStore(this._catalog)
    : super(Directory('memory_project_search_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async => _catalog = catalog;
}

class _MemoryGlossaryStore extends CompanyGlossaryStore {
  _MemoryGlossaryStore() : super(Directory('memory_project_search_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryModelDictStore extends ModelDictionaryStore {
  _MemoryModelDictStore() : super(Directory('memory_project_search_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryRateCardStore extends EnterpriseRateCardStore {
  _MemoryRateCardStore() : super(Directory('memory_project_search_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrStore extends AdrCatalogStore {
  _MemoryAdrStore([AdrCatalog? initial])
    : _catalog = initial ?? AdrCatalog.empty,
      super(Directory('memory_project_search_store'));

  AdrCatalog _catalog;

  @override
  Future<AdrCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async => _catalog = catalog;

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _ScriptedProjectSearchAiService implements SpecAiService {
  _ScriptedProjectSearchAiService(this.rounds);

  final List<({List<VibeToolCall> calls, String? message})> rounds;
  int _roundIndex = 0;
  List<VibeToolDeclaration> lastTools = const [];
  String? lastPrompt;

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
    lastPrompt = prompt;
    if (tools.isNotEmpty) {
      lastTools = tools;
    }
    final step = rounds[_roundIndex.clamp(0, rounds.length - 1)];
    _roundIndex++;
    if (step.calls.isNotEmpty) {
      yield GeminiStreamEvent(
        deltaText: '',
        accumulatedText: '',
        isDone: true,
        usedContextCache: false,
        functionCalls: step.calls,
      );
      return;
    }
    final payload = jsonEncode(<String, Object?>{
      'message': step.message ?? 'Recherche terminée.',
      'askUser': null,
    });
    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

({
  DateTime now,
  SpecForgeProject atlas,
  SpecForgeProject crm,
  SpecForgeProject rh,
  DomainCatalog domainCatalog,
  AdrCatalog adrCatalog,
})
_buildFixtureWorkspace() {
  final now = DateTime.utc(2026, 6, 15, 10);

  final atlas = SpecForgeProject(
    id: 'proj_atlas',
    name: 'Atlas Facturation',
    initialIdea: 'Automatiser la facturation B2B et les prélèvements bancaires',
    createdAt: now.subtract(const Duration(days: 20)),
    updatedAt: now.subtract(const Duration(days: 2)),
    currentStage: SpecForgeStage.businessRules,
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_facture',
        name: 'Facture',
        technicalName: 'Invoice',
        description: 'Document comptable émis au client',
        attributes: [
          BusinessAttribute(
            id: 'attr_iban',
            name: 'ibanDebiteur',
            type: BusinessAttributeType.string,
            description: 'IBAN du mandat de prélèvement',
          ),
        ],
      ),
    ],
    businessRules: [
      BusinessRuleSpec(
        id: 'rg_1',
        code: 'RG-001',
        title: 'Paiement par virement SEPA obligatoire au-delà de 5000 EUR',
        description: 'Tout règlement supérieur à 5000 EUR exige un mandat SEPA.',
      ),
    ],
    uxSpec: UxForgeSpec(
      screens: [
        UxScreenSpec(
          id: 'scr_1',
          code: 'SCR-001',
          name: 'Tableau de bord Factures',
          purpose: 'Suivi des impayés et relances',
        ),
      ],
    ),
    projectAudit: ProjectAuditSpec(
      decision: ProjectAuditDecision.goWithReserves,
      decisionSummary: 'Vérifier la conformité RGPD sur le stockage IBAN.',
    ),
  );

  final crm = SpecForgeProject(
    id: 'proj_crm',
    name: 'Orion CRM',
    initialIdea: 'Portail commercial de suivi des prospects et devis',
    createdAt: now.subtract(const Duration(days: 60)),
    updatedAt: now.subtract(const Duration(days: 45)),
    currentStage: SpecForgeStage.businessObjects,
    objectSyncBaselines: {
      'obj_lead': FeatureObjectSyncBaseline(
        objectId: 'obj_lead',
        sourceKind: ObjectSyncSourceKind.designDomain,
        sourceDomainId: 'dom_sales',
        sourceDomainName: 'Ventes',
        sourceEntryId: 'c_lead',
        syncedAt: now.subtract(const Duration(days: 45)),
        baseObject: BusinessObjectSpec(
          id: 'obj_lead',
          name: 'Prospect',
          technicalName: 'Lead',
        ),
      ),
    },
    businessObjects: [
      BusinessObjectSpec(
        id: 'obj_lead',
        name: 'Prospect',
        technicalName: 'Lead',
        description: 'Contact commercial entrant',
      ),
    ],
    qaSpec: QaForgeSpec(
      features: [
        GherkinFeatureSpec(
          id: 'gf_1',
          code: 'BDD-001',
          title: 'Qualification d’un prospect',
        ),
      ],
    ),
    costSpec: CostForgeSpec(
      wbsItems: [
        CostWbsItemSpec(
          id: 'wbs_1',
          code: 'WBS-001',
          title: 'API de synchronisation CRM',
        ),
      ],
    ),
  );

  final rh = SpecForgeProject(
    id: 'proj_rh',
    name: 'Onboarding RH',
    initialIdea: 'Parcours d’intégration des nouveaux collaborateurs',
    createdAt: now.subtract(const Duration(days: 5)),
    updatedAt: now.subtract(const Duration(days: 1)),
    currentStage: SpecForgeStage.vision,
  );

  final billingContracts = DomainContracts.parse('models:\n  Facture: model\n');
  final factureNode = billingContracts.groups.first.children.single;
  final promotedBilling = billingContracts.edit(
    factureNode,
    'model',
    ContractDetails(
      title: 'Facture',
      specOrigin: SpecOriginBaseline(
        projectId: atlas.id,
        projectName: atlas.name,
        specObjectId: 'obj_facture',
        promotedAt: now,
        baseSpecObject: atlas.businessObjects.first,
      ),
    ),
  );

  final domainCatalog = DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_billing',
        domainCode: 'billing',
        name: 'Facturation',
        contracts: promotedBilling,
      ),
      const FunctionalDomain(
        id: 'dom_sales',
        domainCode: 'sales',
        name: 'Ventes',
      ),
    ],
    microservices: [
      Microservice(
        id: 'svc_billing',
        domainId: 'dom_billing',
        serviceCode: 'billing-api',
        name: 'Billing Engine',
        capabilities: [
          SystemCapability(
            id: 'cap_sepa',
            code: 'CAP-01',
            name: 'Prélèvement SEPA',
          ),
        ],
      ),
    ],
  );

  final adrCatalog = AdrCatalog(
    records: [
      ArchitectureDecisionRecord(
        id: 'adr_1',
        number: 1,
        title: 'Stockage chiffré des mandats SEPA',
        status: AdrStatus.accepted,
        scope: AdrScope.domain,
        domainId: 'dom_billing',
        context: 'Conformité bancaire',
        decision: 'Chiffrer les IBAN au repos avec KMS.',
        createdAt: now,
        updatedAt: now,
      ),
    ],
  );

  return (
    now: now,
    atlas: atlas,
    crm: crm,
    rh: rh,
    domainCatalog: domainCatalog,
    adrCatalog: adrCatalog,
  );
}

void main() {
  test(
    'ProjectSearchAiAgent expose tous les outils requis (y compris sans projet ouvert)',
    () async {
      final fixture = _buildFixtureWorkspace();
      final projectStore = _MemoryProjectStore()
        ..projects[fixture.atlas.id] = fixture.atlas
        ..projects[fixture.crm.id] = fixture.crm
        ..projects[fixture.rh.id] = fixture.rh;
      final summaries = await projectStore.listProjects();

      var appliedFilters = ProjectSearchFilterState.initial;
      String? openedProjectId;
      String? openedDestination;

      final registry = SpecForgeToolRegistry.build(
        readProject: () => null, // Aucun projet ouvert !
        readDomainCatalog: () => fixture.domainCatalog,
        readAdrCatalog: () => fixture.adrCatalog,
        readWorkspaceProjects: () => summaries,
        onLoadWorkspaceProject: projectStore.loadProject,
        readProjectSearchFilters: () => appliedFilters,
        onApplyProjectSearchFilters: (next) => appliedFilters = next,
        onOpenWorkspaceProject: (projectId, {destination = 'activate'}) async {
          openedProjectId = projectId;
          openedDestination = destination;
          return true;
        },
        readNow: () => fixture.now,
        toolNames: ProjectSearchAiAgent.toolNames,
      );

      final declaredNames = {for (final d in registry.declarations) d.name};
      expect(
        declaredNames,
        containsAll(<String>{
          'list_workspace_projects',
          'search_across_projects',
          'inspect_workspace_project',
          'apply_project_search_filters',
          'open_workspace_project',
          'rename_workspace_project',
          'semantic_search_workspace',
          'find_similar_workspace_items',
          'list_design_domain_models',
          'list_domain_systems_and_capabilities',
          'inspect_system_capabilities',
          'inspect_adr',
        }),
      );

      // 1. list_workspace_projects résout les domaines impactés et filtre
      final listRes = await registry.execute(
        VibeToolCall(
          id: 'c1',
          name: 'list_workspace_projects',
          arguments: const <String, Object?>{
            'domainIds': ['Facturation'],
          },
        ),
      );
      expect(listRes.isError, isFalse);
      expect(listRes.data['totalCount'], 3);
      expect(listRes.data['matchedCount'], 1);
      final listed = (listRes.data['projects'] as List).cast<Map>();
      expect(listed.single['id'], 'proj_atlas');

      // 2. search_across_projects : recherche multi-mots répartis sur objet + règle RG
      final deepRes = await registry.execute(
        VibeToolCall(
          id: 'c2',
          name: 'search_across_projects',
          arguments: const <String, Object?>{'query': 'facture sepa'},
        ),
      );
      expect(deepRes.isError, isFalse);
      expect(deepRes.data['fallbackTokenizedMatch'], isTrue);
      expect(deepRes.data['matchedProjectIds'], ['proj_atlas']);

      // 3. search_across_projects : recherche dans l'audit projet (RGPD)
      final auditRes = await registry.execute(
        VibeToolCall(
          id: 'c3',
          name: 'search_across_projects',
          arguments: const <String, Object?>{
            'query': 'RGPD',
            'scopes': ['audit'],
          },
        ),
      );
      expect(auditRes.isError, isFalse);
      expect(auditRes.data['matchedProjectIds'], ['proj_atlas']);

      // 4. inspect_workspace_project lit un projet précis sans projet actif
      final inspectRes = await registry.execute(
        VibeToolCall(
          id: 'c4',
          name: 'inspect_workspace_project',
          arguments: const <String, Object?>{'projectIdOrName': 'Orion CRM'},
        ),
      );
      expect(inspectRes.isError, isFalse);
      final projMap = inspectRes.data['project'] as Map;
      expect(projMap['id'], 'proj_crm');
      expect(projMap['qaFeatureCount'], 1);
      expect(projMap['costWbsItemCount'], 1);

      // 5. apply_project_search_filters applique filtres + sélection IA
      final filterRes = await registry.execute(
        VibeToolCall(
          id: 'c5',
          name: 'apply_project_search_filters',
          arguments: const <String, Object?>{
            'datePreset': 'last7Days',
            'matchedProjectIds': ['proj_atlas'],
            'shortlistLabel': 'SEPA & Facturation',
          },
        ),
      );
      expect(filterRes.isError, isFalse);
      expect(filterRes.data['visibleCount'], 1);
      expect(appliedFilters.datePreset, ProjectSearchDatePreset.last7Days);
      expect(appliedFilters.aiMatchedProjectIds, {'proj_atlas'});
      expect(appliedFilters.aiShortlistLabel, 'SEPA & Facturation');

      // 6. open_workspace_project ouvre un projet dans le Wizard
      final openRes = await registry.execute(
        VibeToolCall(
          id: 'c6',
          name: 'open_workspace_project',
          arguments: const <String, Object?>{
            'projectIdOrName': 'Atlas Facturation',
            'destination': 'wizard',
          },
        ),
      );
      expect(openRes.isError, isFalse);
      expect(openedProjectId, 'proj_atlas');
      expect(openedDestination, 'wizard');

      // 7. Outils Design & ADR transverses fonctionnent sans projet actif
      final sysRes = await registry.execute(
        VibeToolCall(
          id: 'c7',
          name: 'list_domain_systems_and_capabilities',
          arguments: const <String, Object?>{'query': 'SEPA'},
        ),
      );
      expect(sysRes.isError, isFalse);
      expect(sysRes.data['systemCount'], 1);

      final adrRes = await registry.execute(
        VibeToolCall(
          id: 'c8',
          name: 'inspect_adr',
          arguments: const <String, Object?>{'query': 'SEPA'},
        ),
      );
      expect(adrRes.isError, isFalse);
      expect(adrRes.data['recordCount'], 1);
    },
  );

  testWidgets(
    'ProjectSearchView : chat IA intégré recherche en profondeur, filtre la liste et ouvre un projet',
    (tester) async {
      tester.view.physicalSize = const Size(1560, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final fixture = _buildFixtureWorkspace();
      final projectStore = _MemoryProjectStore()
        ..projects[fixture.atlas.id] = fixture.atlas
        ..projects[fixture.crm.id] = fixture.crm
        ..projects[fixture.rh.id] = fixture.rh
        ..activeProject = fixture.rh;

      final aiService = _ScriptedProjectSearchAiService([
        // Tour 1, round 1 : fouille tous les projets pour "SEPA"
        (
          calls: [
            VibeToolCall(
              id: 't1',
              name: 'search_across_projects',
              arguments: const <String, Object?>{'query': 'SEPA'},
            ),
          ],
          message: null,
        ),
        // Tour 1, round 2 : applique la sélection IA sur le projet trouvé
        (
          calls: [
            VibeToolCall(
              id: 't2',
              name: 'apply_project_search_filters',
              arguments: const <String, Object?>{
                'matchedProjectIds': ['proj_atlas'],
                'shortlistLabel': 'SEPA',
              },
            ),
          ],
          message: null,
        ),
        // Tour 1, round 3 : réponse finale
        (
          calls: const [],
          message:
              'J’ai trouvé 1 projet correspondant : Atlas Facturation (règle RG-001 sur le virement SEPA).',
        ),
        // Tour 2, round 1 : ouvre Atlas Facturation dans le Wizard
        (
          calls: [
            VibeToolCall(
              id: 't3',
              name: 'open_workspace_project',
              arguments: const <String, Object?>{
                'projectIdOrName': 'Atlas Facturation',
                'destination': 'wizard',
              },
            ),
          ],
          message: null,
        ),
        // Tour 2, round 2 : confirmation
        (
          calls: const [],
          message: 'Ouverture d’Atlas Facturation dans le Wizard Spec.',
        ),
      ]);

      final controller = SpecForgeController(
        store: projectStore,
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictStore(),
        domainCatalogStore: _MemoryDomainStore(fixture.domainCatalog),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        adrCatalogStore: _MemoryAdrStore(fixture.adrCatalog),
        aiService: aiService,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      await controller.initialize();

      var wizardOpened = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectSearchView(
              controller: controller,
              nowProvider: () => fixture.now,
              onOpenWizard: () => wizardOpened = true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Le panneau de chat IA est affiché à gauche avec les 3 cartes à droite
      expect(
        find.byKey(const ValueKey('project-search-chat-pane')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_atlas')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_crm')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_rh')),
        findsOneWidget,
      );

      // Repli puis réouverture du chat IA
      await tester.tap(
        find.byKey(const ValueKey('project-search-chat-collapse')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('project-search-chat-pane')),
        findsNothing,
      );
      await tester.tap(
        find.byKey(const ValueKey('project-search-chat-expand')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('project-search-chat-pane')),
        findsOneWidget,
      );

      // Envoie une question dans le chat IA
      await tester.enterText(
        find.byKey(const ValueKey('project-search-chat-input')),
        'Quel projet traite du paiement SEPA ?',
      );
      await tester.tap(find.byKey(const ValueKey('project-search-chat-send')));
      await tester.pumpAndSettle();

      // Vérifie que tous les 9 outils ont été transmis au modèle
      expect(aiService.lastTools.map((t) => t.name).toSet(), equals(ProjectSearchAiAgent.toolNames));

      // Seul Atlas Facturation reste affiché, avec la puce Sélection IA
      expect(
        find.byKey(const ValueKey('project-search-card-proj_atlas')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_crm')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('project-search-card-proj_rh')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('project-search-ai-shortlist-chip')),
        findsOneWidget,
      );
      expect(find.textContaining('RG-001'), findsOneWidget);

      // L'inspection du contexte IA inclut tous les outils et le résumé du workspace
      final inspection = controller.inspectProjectSearchAiContext(
        nowProvider: () => fixture.now,
      );
      expect(
        inspection.preview.tools.map((t) => t.name).toSet(),
        equals(ProjectSearchAiAgent.toolNames),
      );
      expect(inspection.preview.prompt, contains('Atlas Facturation'));

      // Demande à l'IA d'ouvrir Atlas Facturation dans le Wizard
      await tester.enterText(
        find.byKey(const ValueKey('project-search-chat-input')),
        'Ouvre Atlas Facturation dans le wizard',
      );
      await tester.tap(find.byKey(const ValueKey('project-search-chat-send')));
      await tester.pumpAndSettle();

      expect(controller.project?.id, 'proj_atlas');
      expect(wizardOpened, isTrue);
    },
  );

  testWidgets(
    'ProjectSearchView & rename_workspace_project : renommage via dialogue IHM et via tool IA',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final fixture = _buildFixtureWorkspace();
      final memStore = _MemoryProjectStore()
        ..projects['proj_atlas'] = fixture.atlas
        ..projects['proj_crm'] = fixture.crm;

      final aiService = _ScriptedProjectSearchAiService([
        (
          calls: [
            VibeToolCall(
              id: 'call_rename_1',
              name: 'rename_workspace_project',
              arguments: const <String, Object?>{
                'projectIdOrName': 'proj_crm',
                'newName': 'CRM Commercial V2',
              },
            ),
          ],
          message: null,
        ),
        (
          calls: const [],
          message:
              'Le projet **CRM Terrain B2B** a bien été renommé en **CRM Commercial V2**.',
        ),
      ]);

      final controller = SpecForgeController(
        store: memStore,
        domainCatalogStore: _MemoryDomainStore(fixture.domainCatalog),
        glossaryStore: _MemoryGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictStore(),
        enterpriseRateCardStore: _MemoryRateCardStore(),
        adrCatalogStore: _MemoryAdrStore(fixture.adrCatalog),
        aiService: aiService,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize();

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ProjectSearchView(
              controller: controller,
              nowProvider: () => fixture.now,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Renommage IHM sur la carte Atlas Facturation.
      final renameBtn = find.byKey(
        const ValueKey('project-search-rename-proj_atlas'),
      );
      expect(renameBtn, findsOneWidget);
      await tester.tap(renameBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('project-search-rename-dialog')),
        findsOneWidget,
      );
      await tester.enterText(
        find.byKey(const ValueKey('project-search-rename-field')),
        'Atlas Facturation Pro',
      );
      await tester.pump();
      await tester.tap(
        find.byKey(const ValueKey('project-search-rename-confirm-btn')),
      );
      await tester.pumpAndSettle();

      expect(memStore.projects['proj_atlas']?.name, 'Atlas Facturation Pro');
      expect(find.text('Atlas Facturation Pro'), findsOneWidget);

      // 2. Renommage via le tool IA `rename_workspace_project`.
      await tester.enterText(
        find.byKey(const ValueKey('project-search-chat-input')),
        'Renomme le projet CRM Terrain B2B en CRM Commercial V2',
      );
      await tester.tap(find.byKey(const ValueKey('project-search-chat-send')));
      await tester.pumpAndSettle();

      expect(memStore.projects['proj_crm']?.name, 'CRM Commercial V2');
      expect(find.text('CRM Commercial V2'), findsOneWidget);
    },
  );
}
