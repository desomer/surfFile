import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_adr_store'));

  SpecForgeProject? activeProject;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    activeProject = project;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      activeProject?.id == projectId ? activeProject : null;

  @override
  Future<void> deleteProject(String projectId) async {
    if (activeProject?.id == projectId) activeProject = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => activeProject?.id;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_adr_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_adr_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_adr_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_adr_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore([AdrCatalog? initial])
    : _catalog = initial ?? AdrCatalog.empty,
      super(Directory('memory_adr_store'));

  AdrCatalog _catalog;
  List<SpecChatMessage> _chat = const [];

  @override
  Future<AdrCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => _chat;

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {
    _chat = List<SpecChatMessage>.unmodifiable(messages);
  }
}

class _FakeAdrAiService implements SpecAiService {
  String? lastPrompt;
  List<VibeToolDeclaration> lastTools = const [];
  VibeToolCall? toolCallOnFirstRound;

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
    lastTools = tools;
    if (toolCallOnFirstRound != null &&
        (conversationContents == null || conversationContents.length <= 1)) {
      yield GeminiStreamEvent(
        deltaText: '',
        accumulatedText: '',
        isDone: true,
        usedContextCache: false,
        functionCalls: [toolCallOnFirstRound!],
      );
      return;
    }
    final payload = jsonEncode(<String, Object?>{
      'message': 'ADR-0001 proposé pour l’authentification SSO.',
      'askUser': null,
      'specPatch': <String, Object?>{
        'records': <Object?>[
          <String, Object?>{
            'title': 'Authentification centralisée OIDC avec Keycloak',
            'status': 'accepted',
            'scope': 'workspace',
            'category': 'security',
            'context': 'Unifier l’authentification entre tous les domaines.',
            'decision':
                'Adopter OIDC via Keycloak avec jetons JWT courte durée.',
            'optionsConsidered': [
              {
                'title': 'Sessions locales par service',
                'pros': ['Autonomie'],
                'cons': ['Duplication sécurité'],
                'isChosen': false,
              },
              {
                'title': 'Keycloak OIDC centralisé',
                'pros': ['SSO natif'],
                'cons': ['Dépendance IAM'],
                'isChosen': true,
              },
            ],
            'positiveConsequences': ['SSO transverse'],
            'negativeConsequences': ['Validation JWKS dans chaque gateway'],
          },
        ],
      },
    });
    yield GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

void main() {
  group('AdrArchitectAiAgent & injection Design IA', () {
    test(
      'applyPatch crée, met à jour et gère supersedesIds automatiquement',
      () {
        final domainCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'orders',
              name: 'Commandes',
            ),
          ],
        );

        final initial = AdrArchitectAiAgent.applyPatch(
          AdrCatalog.empty,
          domainCatalog: domainCatalog,
          patch: <String, Object?>{
            'records': [
              {
                'title': 'REST synchrone entre Commandes et Stock',
                'status': 'accepted',
                'scope': 'domain',
                'domainId': 'orders', // résolu via domainCode
                'category': 'integration',
                'decision': 'Appels HTTP synchrone.',
              },
            ],
          },
        );

        expect(initial.addedCount, 1);
        final adr1 = initial.catalog.records.single;
        expect(adr1.number, 1);
        expect(adr1.domainId, 'dom_orders');
        expect(adr1.status, AdrStatus.accepted);

        // Remplacement de ADR-0001 par un nouvel ADR
        final next = AdrArchitectAiAgent.applyPatch(
          initial.catalog,
          domainCatalog: domainCatalog,
          patch: <String, Object?>{
            'records': [
              {
                'title': 'Passer aux événements asynchrones avec Saga',
                'status': 'accepted',
                'scope': 'domain',
                'domainId': 'dom_orders',
                'category': 'integration',
                'decision':
                    'Remplacer les appels synchrones par des événements.',
                'supersedesIds': ['ADR-0001'],
                'systemImpacts': [
                  {
                    'systemId': 'orders-api',
                    'impactType': 'migration',
                    'severity': 'high',
                    'breakingChange': true,
                    'summary': 'Passage à la publication asynchrone.',
                    'requiredActions': ['Publier OrderCreated'],
                  },
                ],
                'enforcementRules': [
                  'Pas d’appel HTTP synchrone inter-domaines',
                ],
              },
            ],
          },
        );

        expect(next.addedCount, 1);
        expect(next.supersededCount, 1);
        final updatedAdr1 = next.catalog.recordById(adr1.id)!;
        final adr2 = next.catalog.records.last;
        expect(updatedAdr1.status, AdrStatus.superseded);
        expect(updatedAdr1.supersededById, adr2.id);
        expect(adr2.systemImpacts, hasLength(1));
        expect(adr2.enforcementRules, hasLength(1));
      },
    );

    test('les prompts des 4 agents Design IA reçoivent les ADR Acceptés applicables', () {
      final domain = const FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
      );
      final catalog = DomainCatalog(domains: [domain]);
      final adrCatalog = AdrCatalog(
        records: [
          ArchitectureDecisionRecord(
            id: 'adr_1',
            number: 1,
            title: 'Bus événementiel Kafka obligatoire',
            status: AdrStatus.accepted,
            scope: AdrScope.workspace,
            decision: 'Utiliser Kafka pour toute communication inter-domaines.',
          ),
          ArchitectureDecisionRecord(
            id: 'adr_2',
            number: 2,
            title: 'Brouillon non validé',
            status: AdrStatus.proposed,
            scope: AdrScope.domain,
            domainId: 'dom_orders',
            decision: 'Ignoré tant que proposed.',
          ),
          ArchitectureDecisionRecord(
            id: 'adr_3',
            number: 3,
            title: 'Prisma ORM pour Persistance NestJS',
            status: AdrStatus.accepted,
            scope: AdrScope.workspace,
            kind: AdrKind.build,
            techStackId: BuildTechStackProfile.defaultTsNestJsId,
            buildLayers: const [BuildTechStackSection.persistence],
            decision: 'Exclu des prompts Design car réservé au Build.',
          ),
        ],
      );

      final sysPrompt = SystemsServicesAiAgent.buildTurnPrompt(
        domain: domain,
        catalog: catalog,
        activeFilterKind: null,
        history: const [],
        userInput: 'Propose les services',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        adrCatalog: adrCatalog,
      );
      expect(sysPrompt, contains('ADR-0001'));
      expect(sysPrompt, contains('Kafka'));
      expect(sysPrompt, isNot(contains('ADR-0002')));
      expect(sysPrompt, isNot(contains('ADR-0003')));

      final ucPrompt = UseCaseOrchestrationAiAgent.buildTurnPrompt(
        domain: domain,
        catalog: catalog,
        activeTab: UseCaseOrchestrationTab.cartography,
        history: const [],
        userInput: 'Propose les UC',
        modelPreferences: BusinessObjectModelPreferences.defaults,
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        adrCatalog: adrCatalog,
      );
      expect(ucPrompt, contains('ADR-0001'));
      expect(ucPrompt, isNot(contains('ADR-0003')));

      final contracts = DomainContracts.parse('models:\n  Order: model\n');
      final entry = contracts.groups.first.children.first;
      final dmPrompt = DomainModelAiAgent.buildTurnPrompt(
        domainName: domain.name,
        domainId: domain.id,
        contracts: contracts,
        entry: entry,
        history: const [],
        userInput: 'Ajoute les attributs',
        modelPreferences: BusinessObjectModelPreferences.defaults,
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        adrCatalog: adrCatalog,
        domainCatalog: catalog,
      );
      expect(dmPrompt, contains('ADR-0001'));
      expect(dmPrompt, isNot(contains('ADR-0003')));

      final dlPrompt = DomainLayerAiAgent.buildTurnPrompt(
        domainName: domain.name,
        domainId: domain.id,
        contracts: contracts,
        entry: entry,
        activeTab: DomainLayerTab.invariants,
        history: const [],
        userInput: 'Ajoute les invariants',
        modelPreferences: BusinessObjectModelPreferences.defaults,
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        adrCatalog: adrCatalog,
        domainCatalog: catalog,
      );
      expect(dlPrompt, contains('ADR-0001'));
      expect(dlPrompt, isNot(contains('ADR-0003')));
    });

    test(
      'applyPatch gère la nature Build, la stack résolue et les buildLayers',
      () {
        final catalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_orders',
              domainCode: 'orders',
              name: 'Commandes',
            ),
          ],
          techStacks: const [BuildTechStackProfile.tsNestJsPreset],
        );

        final result = AdrArchitectAiAgent.applyPatch(
          AdrCatalog.empty,
          domainCatalog: catalog,
          patch: <String, Object?>{
            'records': [
              {
                'title': 'Adapter Prisma en Persistance NestJS',
                'status': 'accepted',
                'scope': 'workspace',
                'kind': 'build',
                'techStackId': 'ts-nestjs',
                'buildLayers': ['persistence', 'outbound'],
                'decision': 'Utiliser Prisma ORM pour les repositories.',
              },
            ],
          },
        );

        final adr = result.catalog.records.single;
        expect(adr.kind, AdrKind.build);
        expect(adr.techStackId, BuildTechStackProfile.defaultTsNestJsId);
        expect(adr.buildLayers, const [
          BuildTechStackSection.outbound,
          BuildTechStackSection.persistence,
        ]);
      },
    );

    test('buildTurnPrompt injecte le scope privilégié complet de l’ADR sélectionné et développe le périmètre de son domaine', () {
      const stackBff = BuildTechStackProfile.bffTsNestJsPreset;
      final domainOrders = FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: [
            ApplicationUseCaseSpec(
              id: 'uc_place_order',
              code: 'UC-ORD-01',
              name: 'Passer une commande',
            ),
          ],
          sagas: [
            OrchestrationSagaSpec(
              id: 'saga_checkout',
              code: 'SAGA-ORD-01',
              name: 'Orchestration Checkout',
            ),
          ],
        ),
      );
      const domainBilling = FunctionalDomain(
        id: 'dom_billing',
        domainCode: 'billing',
        name: 'Facturation',
      );
      const bffSvc = Microservice(
        id: 'svc_bff_web',
        domainId: 'dom_orders',
        serviceCode: 'orders-bff',
        name: 'BFF Commandes Web',
        kind: DomainSystemKind.bff,
      );
      final domainCatalog = DomainCatalog(
        domains: [domainOrders, domainBilling],
        microservices: const [bffSvc],
        techStacks: const [stackBff],
      );

      final adrWorkspace = ArchitectureDecisionRecord(
        id: 'adr_ws',
        number: 1,
        title: 'Observabilité OpenTelemetry transverse',
        status: AdrStatus.accepted,
        scope: AdrScope.workspace,
        category: AdrCategory.infrastructure,
        context: 'Contexte très détaillé non dupliqué hors sélection.',
        decision: 'Exporter traces et métriques OTLP.',
      );
      final adrSelected = ArchitectureDecisionRecord(
        id: 'adr_bff_cache',
        number: 2,
        title: 'Cache Redis de session et rate-limiting sur le BFF Commandes',
        status: AdrStatus.proposed,
        scope: AdrScope.domain,
        domainId: 'dom_orders',
        kind: AdrKind.build,
        techStackId: stackBff.id,
        buildLayers: const [
          BuildTechStackSection.bffOrchestration,
          BuildTechStackSection.bffAuthSession,
        ],
        category: AdrCategory.security,
        linkedServiceIds: const ['svc_bff_web'],
        linkedUseCaseIds: const ['uc_place_order'],
        context: 'Protéger les endpoints publics du BFF Commandes.',
        decision: 'Stocker les sessions BFF et quotas dans Redis.',
      );
      final adrCatalog = AdrCatalog(records: [adrWorkspace, adrSelected]);

      final prompt = AdrArchitectAiAgent.buildTurnPrompt(
        adrCatalog: adrCatalog,
        domainCatalog: domainCatalog,
        history: const [],
        userInput: 'Complète les risques et passe-le en accepté',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
        focusedAdrId: 'ADR-0002',
        activeScopeFilter: null,
        activeKindFilter: AdrKind.build,
      );

      expect(
        prompt,
        contains(
          'FOCUS COURANT DANS L’ATELIER ADR (SCOPE DE SÉLECTION PRIVILÉGIÉ) :',
        ),
      );
      expect(
        prompt,
        contains('Filtre de portée actif dans l’atelier : Tous les scopes'),
      );
      expect(prompt, contains('Filtres secondaires actifs : nature="build"'));
      expect(
        prompt,
        contains(
          'ADR-0002 — « Cache Redis de session et rate-limiting sur le BFF Commandes »',
        ),
      );
      expect(
        prompt,
        contains(
          'Portée de l’ADR sélectionné (`scope`) : "domain" — Domaine applicatif « Commandes » (code: "orders", id: "dom_orders")',
        ),
      );
      expect(prompt, contains(stackBff.name));
      expect(prompt, contains('bffOrchestration (Agrégation)'));
      expect(prompt, contains('bffAuthSession (Auth & Cache)'));
      expect(prompt, contains('BFF Commandes Web (code: "orders-bff"'));
      expect(prompt, contains('UC-ORD-01'));
      expect(prompt, contains('SAGA-ORD-01'));
      expect(prompt, contains('[SCOPE PRIVILÉGIÉ]'));
      expect(prompt, contains('"isSelectedInFocusBlock": true'));
      expect(
        prompt,
        isNot(contains('Contexte très détaillé non dupliqué hors sélection.')),
      );
    });

    test('Outils IA inspect_adr et focus_adr fonctionnent même sans projet Spec actif', () async {
      const domainOrders = FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
      );
      final adr1 = ArchitectureDecisionRecord(
        id: 'adr_1',
        number: 1,
        title: 'SSO OIDC global',
        status: AdrStatus.accepted,
        scope: AdrScope.workspace,
        decision: 'Keycloak OIDC.',
      );
      final adr2 = ArchitectureDecisionRecord(
        id: 'adr_2',
        number: 2,
        title: 'Outbox PostgreSQL Commandes',
        status: AdrStatus.proposed,
        scope: AdrScope.domain,
        domainId: 'dom_orders',
        context: 'Éviter la double écriture SQL + Kafka.',
        decision: 'Table outbox transactionnelle.',
      );
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(
          DomainCatalog(domains: const [domainOrders]),
        ),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(
          AdrCatalog(records: [adr1, adr2]),
        ),
        aiService: _FakeAdrAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      await controller.initialize();
      expect(controller.project, isNull);

      controller.focusAdr(
        adrId: 'adr_2',
        scope: AdrScope.domain,
        updateScope: true,
        domainId: 'dom_orders',
        updateDomainId: true,
      );

      final inspection = controller.inspectAdrAiContext();
      expect(
        inspection.preview.tools.map((t) => t.name).toSet(),
        equals(AdrArchitectAiAgent.adrWorkspaceToolNames),
      );
      expect(
        inspection.preview.tools.map((t) => t.name).toSet(),
        containsAll(<String>{
          'inspect_adr',
          'focus_adr',
          'list_business_capabilities',
          'get_context_map_overview',
        }),
      );
      expect(inspection.preview.prompt, contains('ADR-0002'));
      expect(
        inspection.preview.prompt,
        contains(
          'Domaine applicatif « Commandes » (code: "orders", id: "dom_orders")',
        ),
      );

      final registry = SpecForgeToolRegistry.build(
        readProject: () => controller.project,
        readDomainCatalog: () => controller.domainCatalog,
        readAdrCatalog: () => controller.adrCatalog,
        readAdrFocus: () => controller.adrFocusSnapshot,
        onFocusAdr:
            ({
              adrId,
              scope,
              updateScope = false,
              domainId,
              updateDomainId = false,
              kind,
              updateKind = false,
              status,
              updateStatus = false,
              category,
              updateCategory = false,
            }) {
              controller.focusAdr(
                adrId: adrId,
                scope: scope,
                updateScope: updateScope,
                domainId: domainId,
                updateDomainId: updateDomainId,
                kind: kind,
                updateKind: updateKind,
                status: status,
                updateStatus: updateStatus,
                category: category,
                updateCategory: updateCategory,
                fromAiTool: true,
              );
            },
        toolNames: AdrArchitectAiAgent.adrWorkspaceToolNames,
      );

      final inspectDetail = await registry.execute(
        VibeToolCall(
          id: 'c1',
          name: 'inspect_adr',
          arguments: const {'idOrCode': 'ADR-0002'},
        ),
      );
      expect(inspectDetail.isError, isFalse);
      final resolvedScope =
          inspectDetail.data['resolvedScope'] as Map<String, Object?>;
      expect(resolvedScope['scope'], 'domain');
      expect((resolvedScope['domain'] as Map)['name'], 'Commandes');

      final focusRes = await registry.execute(
        VibeToolCall(
          id: 'c2',
          name: 'focus_adr',
          arguments: const {'idOrCode': 'ADR-0001', 'scope': 'workspace'},
        ),
      );
      expect(focusRes.isError, isFalse);
      expect(controller.focusedAdrId, 'adr_1');
      expect(controller.focusedAdrScope, AdrScope.workspace);
      expect(controller.adrFocusRevision, 1);
    });
  });

  group('Widgets ADR (AdrManagementView, Shell, DomainManagementView)', () {
    testWidgets(
      'Navigation Design -> ADR, génération IA, édition manuelle et onglet ADR dans Gestion des domaines',
      (tester) async {
        tester.view.physicalSize = const Size(1560, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final ai = _FakeAdrAiService();
        final domain = const FunctionalDomain(
          id: 'dom_orders',
          domainCode: 'orders',
          name: 'Commandes',
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(
            DomainCatalog(domains: [domain]),
          ),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          aiService: ai,
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
        );
        await tester.pumpAndSettle();

        // Onglet Design du NavigationRail
        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        // Carte Décisions d'architecture (ADR)
        expect(find.text('Décisions d’architecture (ADR)'), findsOneWidget);
        await tester.tap(find.text('Décisions d’architecture (ADR)'));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('adr-management-view')),
          findsOneWidget,
        );

        // Chat IA Architecte ADR : clic sur un prompt rapide
        await tester.tap(find.byKey(const ValueKey('adr-chat-quick-0')));
        await tester.pumpAndSettle();

        expect(controller.adrCatalog.records.length, 1);
        expect(
          controller.adrCatalog.records.single.title,
          'Authentification centralisée OIDC avec Keycloak',
        );
        expect(find.text('ADR-0001'), findsWidgets);

        // Création manuelle d'un second ADR via le dialogue
        await tester.tap(find.byKey(const ValueKey('adr-add-btn')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('adr-title-field')),
          'Base PostgreSQL dédiée au domaine Commandes',
        );
        await tester.enterText(
          find.byKey(const ValueKey('adr-decision-field')),
          'Chaque service Commandes possède son schéma PostgreSQL.',
        );
        await tester.tap(find.byKey(const ValueKey('adr-save-btn')));
        await tester.pumpAndSettle();

        expect(controller.adrCatalog.records.length, 2);

        // Retour au menu Design puis ouverture de Gestion des domaines -> onglet ADR
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Gestion des domaines applicatifs'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('domain-item-dom_orders')));
        await tester.pumpAndSettle();

        await tester.ensureVisible(
          find.byKey(const ValueKey('domain-tab-adr')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('domain-tab-adr')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('domain-adr-list')), findsOneWidget);
        // L'ADR transverse accepté apparaît dans la section des ADR transverses applicables
        expect(
          find.textContaining(
            'Authentification centralisée OIDC avec Keycloak',
          ),
          findsOneWidget,
        );

        // Ajout d'un ADR propre au domaine depuis le 4e onglet
        await tester.tap(find.byKey(const ValueKey('domain-add-adr-btn')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('adr-title-field')),
          'Event Sourcing sur le cycle de vie commande',
        );
        await tester.tap(find.byKey(const ValueKey('adr-save-btn')));
        await tester.pumpAndSettle();

        expect(controller.adrCatalog.forDomain('dom_orders').length, 1);
        expect(
          find.textContaining('Event Sourcing sur le cycle de vie commande'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Impacts ADR sur systèmes & services existants : édition dans ADR et badge/dialogue croisé dans Systèmes & Services',
      (tester) async {
        tester.view.physicalSize = const Size(1560, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const domain = FunctionalDomain(
          id: 'dom_orders',
          domainCode: 'orders',
          name: 'Commandes',
        );
        const ordersSvc = Microservice(
          id: 'svc_orders',
          domainId: 'dom_orders',
          serviceCode: 'orders-service',
          name: 'Service Commandes',
          kind: DomainSystemKind.microservice,
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(
            DomainCatalog(
              domains: const [domain],
              microservices: const [ordersSvc],
            ),
          ),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          aiService: _FakeAdrAiService(),
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
        );
        await tester.pumpAndSettle();

        // 1. Ouvre l'atelier ADR et crée un ADR avec impact système existant
        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Décisions d’architecture (ADR)'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('adr-add-btn')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('adr-title-field')),
          'Passer les webhooks Commandes en async v2',
        );
        final addImpactBtn = find.byKey(
          const ValueKey('adr-add-system-impact-btn'),
        );
        final dialogScroll = find.descendant(
          of: find.byKey(const ValueKey('adr-edit-dialog')),
          matching: find.byType(SingleChildScrollView),
        );
        await tester.drag(dialogScroll, const Offset(0, -350));
        await tester.pumpAndSettle();
        await tester.ensureVisible(addImpactBtn);
        await tester.pumpAndSettle();
        await tester.tap(addImpactBtn);
        await tester.pumpAndSettle();

        await tester.drag(dialogScroll, const Offset(0, -300));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('adr-impact-breaking-0')));
        await tester.enterText(
          find.byKey(const ValueKey('adr-impact-summary-0')),
          'Changement du payload webhook v2',
        );
        await tester.enterText(
          find.byKey(const ValueKey('adr-impact-actions-0')),
          'Déployer le routeur v2',
        );
        await tester.tap(find.byKey(const ValueKey('adr-save-btn')));
        await tester.pumpAndSettle();

        expect(
          controller
              .adrCatalog
              .records
              .single
              .systemImpacts
              .single
              .breakingChange,
          isTrue,
        );
        expect(
          find.byKey(const ValueKey('adr-system-impact-svc_orders')),
          findsOneWidget,
        );
        expect(find.text('Breaking / Indispo'), findsOneWidget);

        // 2. Retour Design -> Systèmes & Services : vérifie le badge ADR et le dialogue d'impact
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('design-link-systems_services')),
        );
        await tester.pumpAndSettle();

        final badge = find.byKey(
          const ValueKey('systems-services-adr-badge-svc_orders'),
        );
        expect(badge, findsOneWidget);
        expect(find.text('1 ADR · Breaking'), findsOneWidget);

        await tester.tap(badge);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('systems-services-adr-dialog-svc_orders')),
          findsOneWidget,
        );
        expect(find.text('Changement du payload webhook v2'), findsOneWidget);
        expect(find.textContaining('Déployer le routeur v2'), findsOneWidget);

        // 3. Raccourci "Ouvrir dans l'atelier ADR" depuis le dialogue
        final adrId = controller.adrCatalog.records.single.id;
        await tester.tap(
          find.byKey(ValueKey('systems-services-open-adr-$adrId')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('adr-management-view')),
          findsOneWidget,
        );
        expect(find.byKey(ValueKey('adr-detail-$adrId')), findsOneWidget);
      },
    );

    testWidgets(
      'Formulaire ADR : sélection Nature Fonctionnel vs Build avec stack et couches hexagonales',
      (tester) async {
        tester.view.physicalSize = const Size(1560, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const stackNest = BuildTechStackProfile.tsNestJsPreset;
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(
            DomainCatalog(
              domains: const [
                FunctionalDomain(
                  id: 'dom_orders',
                  domainCode: 'orders',
                  name: 'Commandes',
                  techStackId: BuildTechStackProfile.defaultTsNestJsId,
                ),
              ],
              techStacks: const [stackNest],
            ),
          ),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          aiService: _FakeAdrAiService(),
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: AdrManagementView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('adr-add-btn')));
        await tester.pumpAndSettle();

        // Par défaut : Fonctionnel -> pas de sélecteur stack ni couches Build
        expect(
          find.byKey(const ValueKey('adr-tech-stack-field')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('adr-build-layer-persistence')),
          findsNothing,
        );

        await tester.enterText(
          find.byKey(const ValueKey('adr-title-field')),
          'Repositories Prisma en Persistance NestJS',
        );

        // Bascule vers Build -> affiche stack + couches hexagonales
        await tester.tap(
          find.descendant(
            of: find.byKey(const ValueKey('adr-kind-field')),
            matching: find.text('Build'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('adr-tech-stack-field')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('adr-build-layer-persistence')),
          findsOneWidget,
        );

        // Sélectionne la stack TypeScript / NestJS
        await tester.tap(find.byKey(const ValueKey('adr-tech-stack-field')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('${stackNest.name} (${stackNest.code})').last,
        );
        await tester.pumpAndSettle();

        // Sélectionne les couches Persistance et Outbound
        await tester.tap(
          find.byKey(const ValueKey('adr-build-layer-persistence')),
        );
        await tester.tap(
          find.byKey(const ValueKey('adr-build-layer-outbound')),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('adr-save-btn')));
        await tester.pumpAndSettle();

        final saved = controller.adrCatalog.records.single;
        expect(saved.kind, AdrKind.build);
        expect(saved.techStackId, stackNest.id);
        expect(saved.buildLayers, const [
          BuildTechStackSection.outbound,
          BuildTechStackSection.persistence,
        ]);
      },
    );

    testWidgets(
      'Tri par défaut du plus récent en premier et pagination à 50 ADR par page',
      (tester) async {
        tester.view.physicalSize = const Size(1560, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        expect(AdrManagementView.pageSize, 50);

        final baseDate = DateTime.utc(2026, 1, 1);
        final records = List<ArchitectureDecisionRecord>.generate(120, (i) {
          final num = i + 1;
          return ArchitectureDecisionRecord(
            id: 'adr_$num',
            number: num,
            title: 'Décision architecture numéro $num',
            status: num == 1 ? AdrStatus.superseded : AdrStatus.accepted,
            supersededById: num == 1 ? 'adr_120' : null,
            supersedesIds: num == 120 ? const ['adr_1'] : const [],
            scope: AdrScope.workspace,
            createdAt: baseDate.add(Duration(days: i)),
            updatedAt: baseDate.add(Duration(days: i)),
          );
        });

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(AdrCatalog(records: records)),
          aiService: _FakeAdrAiService(),
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: AdrManagementView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        // Page 1 / 3 : les plus récents d'abord -> ADR-0120 en tête et sélectionné
        expect(
          find.byKey(const ValueKey('adr-pagination-bar')),
          findsOneWidget,
        );
        expect(find.text('1–50 sur 120'), findsOneWidget);
        expect(find.text('1 / 3'), findsOneWidget);
        expect(find.byKey(const ValueKey('adr-item-adr_120')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('adr-detail-adr_120')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('adr-item-adr_70')), findsNothing);
        expect(find.byKey(const ValueKey('adr-item-adr_1')), findsNothing);

        // Page suivante -> Page 2 / 3 (éléments 51 à 100 : ADR-0070 .. ADR-0021)
        await tester.tap(find.byKey(const ValueKey('adr-page-next-btn')));
        await tester.pumpAndSettle();

        expect(find.text('51–100 sur 120'), findsOneWidget);
        expect(find.text('2 / 3'), findsOneWidget);
        expect(find.byKey(const ValueKey('adr-item-adr_70')), findsOneWidget);
        expect(find.byKey(const ValueKey('adr-item-adr_120')), findsNothing);

        // Dernière page -> Page 3 / 3 (éléments 101 à 120 : ADR-0020 .. ADR-0001)
        await tester.tap(find.byKey(const ValueKey('adr-page-last-btn')));
        await tester.pumpAndSettle();

        expect(find.text('101–120 sur 120'), findsOneWidget);
        expect(find.text('3 / 3'), findsOneWidget);

        // Retour en première page via le bouton Première page
        await tester.tap(find.byKey(const ValueKey('adr-page-first-btn')));
        await tester.pumpAndSettle();
        expect(find.text('1 / 3'), findsOneWidget);

        // Clic sur le lien « Remplace ADR-0001 » depuis le détail d'ADR-0120 :
        // synchronise automatiquement la pagination vers la page 3 contenant ADR-0001
        await tester.tap(find.text('Remplace ADR-0001'));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('adr-detail-adr_1')), findsOneWidget);
        expect(find.text('3 / 3'), findsOneWidget);

        // Changement du tri vers « Plus anciens d’abord » -> revient en page 1 avec ADR-0001 en tête
        await tester.tap(find.byKey(const ValueKey('adr-sort-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Plus anciens d’abord').last);
        await tester.pumpAndSettle();

        expect(find.text('1 / 3'), findsOneWidget);
        expect(find.byKey(const ValueKey('adr-item-adr_1')), findsOneWidget);
        expect(find.byKey(const ValueKey('adr-item-adr_120')), findsNothing);

        // Aller en page 2 puis saisir une recherche ramène automatiquement en page 1
        await tester.tap(find.byKey(const ValueKey('adr-page-next-btn')));
        await tester.pumpAndSettle();
        expect(find.text('2 / 3'), findsOneWidget);

        await tester.enterText(
          find.byKey(const ValueKey('adr-search-field')),
          'ADR-0120',
        );
        await tester.pumpAndSettle();

        expect(find.text('1–1 sur 1'), findsOneWidget);
        expect(find.text('1 / 1'), findsOneWidget);
        expect(find.byKey(const ValueKey('adr-item-adr_120')), findsOneWidget);
      },
    );

    testWidgets(
      'Sélection UI ADR synchronisée avec le chat IA et pilotage par focus_adr',
      (tester) async {
        tester.view.physicalSize = const Size(1560, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        const domainOrders = FunctionalDomain(
          id: 'dom_orders',
          domainCode: 'orders',
          name: 'Commandes',
        );
        final adr1 = ArchitectureDecisionRecord(
          id: 'adr_1',
          number: 1,
          title: 'SSO OIDC global',
          status: AdrStatus.accepted,
          scope: AdrScope.workspace,
          createdAt: DateTime.utc(2026, 1, 1),
        );
        final adr2 = ArchitectureDecisionRecord(
          id: 'adr_2',
          number: 2,
          title: 'Saga chorégraphiée Commandes',
          status: AdrStatus.proposed,
          scope: AdrScope.domain,
          domainId: 'dom_orders',
          createdAt: DateTime.utc(2026, 1, 2),
        );
        final ai = _FakeAdrAiService()
          ..toolCallOnFirstRound = VibeToolCall(
            id: 'focus_call_1',
            name: 'focus_adr',
            arguments: const {'idOrCode': 'ADR-0001'},
          );

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(
            DomainCatalog(domains: const [domainOrders]),
          ),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(
            AdrCatalog(records: [adr1, adr2]),
          ),
          aiService: ai,
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: AdrManagementView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        // ADR-0002 (plus récent) est sélectionné par défaut avec son scope Domaine applicatif Commandes
        expect(find.byKey(const ValueKey('adr-detail-adr_2')), findsOneWidget);
        expect(
          find.text('ADR-0002 (Domaine applicatif Commandes)'),
          findsOneWidget,
        );

        // Envoi d'un message IA : le prompt reçoit ADR-0002 + Domaine applicatif Commandes,
        // et l'appel d'outil focus_adr('ADR-0001') bascule l'UI sur ADR-0001.
        await tester.tap(find.byKey(const ValueKey('adr-chat-quick-0')));
        await tester.pumpAndSettle();

        expect(
          ai.lastPrompt,
          contains('ADR-0002 — « Saga chorégraphiée Commandes »'),
        );
        expect(
          ai.lastPrompt,
          contains(
            'Domaine applicatif « Commandes » (code: "orders", id: "dom_orders")',
          ),
        );
        expect(
          ai.lastTools.map((t) => t.name).toSet(),
          equals(AdrArchitectAiAgent.adrWorkspaceToolNames),
        );
        expect(find.byKey(const ValueKey('adr-detail-adr_1')), findsOneWidget);

        final focusButton = find.descendant(
          of: find.byKey(const ValueKey('adr-item-adr_2')),
          matching: find.byIcon(Icons.center_focus_weak_outlined),
        );
        await tester.tap(focusButton);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('adr-detail-adr_1')), findsOneWidget);
        expect(
          find.text('Focus IA (1)'),
          findsOneWidget,
        );

        ai.toolCallOnFirstRound = null;
        await tester.tap(find.byKey(const ValueKey('adr-qa-audit-focus')));
        await tester.pumpAndSettle();
        expect(
          ai.lastPrompt,
          contains(
            'prioritaire sur la fiche affichée) :\n'
            '- ADR-0002 — Saga chorégraphiée Commandes (id: adr_2)\n'
            'Limite le travail',
          ),
        );
      },
    );

    testWidgets(
      'Poignée split maître-détail ADR redimensionne la liste et réinitialise sur double-clic',
      (tester) async {
        tester.view.physicalSize = const Size(1560, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final adr1 = ArchitectureDecisionRecord(
          id: 'adr_1',
          number: 1,
          title: 'SSO OIDC global',
          status: AdrStatus.accepted,
          scope: AdrScope.workspace,
          createdAt: DateTime.utc(2026, 1, 1),
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(
            AdrCatalog(records: [adr1]),
          ),
          aiService: _FakeAdrAiService(),
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: AdrManagementView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        final masterPane = find.byKey(const ValueKey('adr-master-pane'));
        final splitHandle = find.byKey(
          const ValueKey('adr-master-split-handle'),
        );
        expect(masterPane, findsOneWidget);
        expect(splitHandle, findsOneWidget);

        final initialWidth = tester.getSize(masterPane).width;
        expect(initialWidth, closeTo(340.0, 0.5));

        await tester.drag(splitHandle, const Offset(80, 0));
        await tester.pumpAndSettle();

        final expandedWidth = tester.getSize(masterPane).width;
        expect(expandedWidth, greaterThan(initialWidth + 40));
        expect(
          controller.panelWidth(SpecForgeController.adrMasterPanelKey),
          closeTo(expandedWidth, 0.5),
        );

        // Réduction jusqu'à la largeur minimale sans débordement.
        await tester.drag(splitHandle, const Offset(-300, 0));
        await tester.pumpAndSettle();
        final shrunkWidth = tester.getSize(masterPane).width;
        expect(shrunkWidth, closeTo(230.0, 0.5));

        // Double-clic : réinitialise la largeur par défaut et supprime la préférence.
        await tester.tap(splitHandle);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(splitHandle);
        await tester.pumpAndSettle();

        expect(
          tester.getSize(masterPane).width,
          closeTo(initialWidth, 0.5),
        );
        expect(
          controller.panelWidth(SpecForgeController.adrMasterPanelKey),
          isNull,
        );
      },
    );
  });
}
