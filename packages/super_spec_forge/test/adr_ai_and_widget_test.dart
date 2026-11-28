import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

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
            'decision': 'Adopter OIDC via Keycloak avec jetons JWT courte durée.',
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
    test('applyPatch crée, met à jour et gère supersedesIds automatiquement', () {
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
              'decision': 'Remplacer les appels synchrones par des événements.',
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
              'enforcementRules': ['Pas d’appel HTTP synchrone inter-domaines'],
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
    });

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
          MaterialApp(home: SpecForgeShell(controller: controller)),
        );
        await tester.pumpAndSettle();

        // Onglet Design du NavigationRail
        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        // Carte Décisions d'architecture (ADR)
        expect(find.text('Décisions d’architecture (ADR)'), findsOneWidget);
        await tester.tap(find.text('Décisions d’architecture (ADR)'));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('adr-management-view')), findsOneWidget);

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
        await tester.tap(find.byKey(const ValueKey('spec-forge-appbar-back-btn')));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Gestion des domaines'));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('domain-item-dom_orders')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('domain-tab-adr')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('domain-adr-list')), findsOneWidget);
        // L'ADR transverse accepté apparaît dans la section des ADR transverses applicables
        expect(
          find.textContaining('Authentification centralisée OIDC avec Keycloak'),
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
          MaterialApp(home: SpecForgeShell(controller: controller)),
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
          controller.adrCatalog.records.single.systemImpacts.single.breakingChange,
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
        expect(
          find.byKey(ValueKey('adr-detail-$adrId')),
          findsOneWidget,
        );
      },
    );
  });
}
