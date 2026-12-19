import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/ai/context_map_ai.dart';
import 'package:super_spec_forge/ai/spec_ai_service.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/company_glossary.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_inbound_endpoints.dart';
import 'package:super_spec_forge/models/domain_outbound_mappings.dart';
import 'package:super_spec_forge/models/enterprise_rate_card.dart';
import 'package:super_spec_forge/models/reverse_design_backend_bundle.dart';
import 'package:super_spec_forge/models/reverse_spec_moderation.dart';
import 'package:super_spec_forge/models/spec_forge_page_visibility.dart';
import 'package:super_spec_forge/models/spec_forge_prism.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_forge_stage.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/services/adr_catalog_store.dart';
import 'package:super_spec_forge/services/company_glossary_store.dart';
import 'package:super_spec_forge/services/context_map_moderation_tracker.dart';
import 'package:super_spec_forge/services/context_map_sync_service.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/enterprise_rate_card_store.dart';
import 'package:super_spec_forge/services/model_dictionary_store.dart';
import 'package:super_spec_forge/services/reverse_design_backend_importer.dart';
import 'package:super_spec_forge/services/reverse_spec_bundle_loader.dart';
import 'package:super_spec_forge/services/reverse_spec_design_importer.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_forge_page_visibility_controller.dart';
import 'package:super_spec_forge/services/spec_forge_prism_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/design/context_map/architecture_context_map_chat_pane.dart';
import 'package:super_spec_forge/widgets/design/context_map/architecture_context_map_view.dart';
import 'package:super_spec_forge/widgets/spec_forge_prism_scope.dart';
import 'package:super_spec_forge/widgets/spec_forge_shell.dart';
import 'package:super_spec_forge/widgets/spec_split_handle.dart';

class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore(super.rootDirectory);

  @override
  Future<void> saveProject(SpecForgeProject project) async {}

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async => null;

  @override
  Future<void> deleteProject(String projectId) async {}

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => null;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

class _MemDomainStore extends DomainCatalogStore {
  _MemDomainStore(this._catalog, Directory rootDirectory)
    : super(rootDirectory);

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemGlossaryStore extends CompanyGlossaryStore {
  _MemGlossaryStore(super.rootDirectory);

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemModelDictStore extends ModelDictionaryStore {
  _MemModelDictStore(super.rootDirectory);

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;

  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemRateCardStore extends EnterpriseRateCardStore {
  _MemRateCardStore(super.rootDirectory);

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;

  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemAdrStore extends AdrCatalogStore {
  _MemAdrStore(super.rootDirectory);

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _FakeAiService implements SpecAiService {
  final List<String> sentPrompts = <String>[];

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
    sentPrompts.add(prompt);
    const payload =
        '{"message":"Analyse enregistrée.","askUser":null,"specPatch":null}';
    yield const GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

void main() {
  testWidgets(
    'ArchitectureContextMapView permet la synchronisation, la création de Bounded Context, de relation DDD et le parcours C4/Mermaid',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final initialCatalog = DomainCatalog(
        domains: const [
          FunctionalDomain(
            id: 'dom_sales',
            domainCode: 'sales',
            name: 'Ventes',
          ),
        ],
        microservices: [
          Microservice(
            id: 'svc_orders',
            domainId: 'dom_sales',
            serviceCode: 'orders-api',
            name: 'Orders API',
            capabilities: [
              SystemCapability(
                id: 'cap_1',
                code: 'orders-cap',
                name: 'Prise de commande',
                strategicType: CapabilityStrategicType.core,
              ),
            ],
          ),
        ],
      );

      final tempDir = Directory.systemTemp.createTempSync('ctx_map_widget_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final fakeAi = _FakeAiService();
      final domainStore = _MemDomainStore(initialCatalog, tempDir);
      final controller = SpecForgeController(
        store: _MemProjectStore(tempDir),
        glossaryStore: _MemGlossaryStore(tempDir),
        modelDictionaryStore: _MemModelDictStore(tempDir),
        domainCatalogStore: domainStore,
        enterpriseRateCardStore: _MemRateCardStore(tempDir),
        adrCatalogStore: _MemAdrStore(tempDir),
        aiService: fakeAi,
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      File? renderedFile;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArchitectureContextMapView(
              controller: controller,
              initialTabIndex: 1,
              markdownViewerSurfaceBuilder: (context, htmlFile, registerJs) {
                renderedFile = htmlFile;
                return const SizedBox(key: ValueKey('mock-md-surface'));
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Stepper en haut pleine largeur au-dessus du chat et du workspace
      final stepperFinder = find.byKey(
        const ValueKey('context-map-wizard-stepper'),
      );
      expect(stepperFinder, findsOneWidget);
      expect(
        tester.getTopLeft(stepperFinder).dy,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('context-map-chat-pane')))
              .dy,
        ),
      );
      expect(
        find.byKey(const ValueKey('context-map-step-tile-capabilityMap')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-map-step-tile-boundedContexts')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-map-step-tile-contextMap')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-map-step-tile-applications')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-map-step-tile-c4Model')),
        findsOneWidget,
      );

      // Barre d'actions rapides contextualisées pour l'étape 2 (Bounded Contexts)
      expect(
        find.byKey(
          const ValueKey('context-map-chat-boundedContexts-quick-actions'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('cm-qa-bc-slice')), findsOneWidget);

      // Bandeau d'amorçage visible car 1 domaine sans Bounded Context
      expect(
        find.byKey(const ValueKey('context-map-bootstrap-banner')),
        findsOneWidget,
      );

      // Synchronisation 1-clic (ArchiMate strict : ne promeut plus les fonctions applicatives en Business Capabilities)
      await tester.tap(find.byKey(const ValueKey('context-map-sync-btn')));
      await tester.pumpAndSettle();
      expect(controller.domainCatalog.boundedContexts, hasLength(1));
      expect(controller.domainCatalog.enterpriseCapabilities, isEmpty);
      expect(controller.domainCatalog.c4Architecture.containers, hasLength(1));

      // Création d'un 2e Bounded Context dans le même domaine (1 Domaine -> N BC)
      await tester.tap(find.byKey(const ValueKey('bounded-context-add-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('bc-name-field')),
        'Facturation',
      );
      await tester.enterText(
        find.byKey(const ValueKey('bc-code-field')),
        'billing',
      );
      await tester.enterText(
        find.byKey(const ValueKey('bc-owner-team-field')),
        'Squad Finance',
      );
      await tester.tap(find.byKey(const ValueKey('bc-save-btn')));
      await tester.pumpAndSettle();

      expect(controller.domainCatalog.boundedContexts, hasLength(2));
      expect(find.text('Owner Team : Squad Finance'), findsOneWidget);

      // Action rapide contextualisée sur le BC sélectionné (« billing »)
      expect(find.text('Compléter APIs & Events (billing)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cm-qa-bc-apis-events')));
      await tester.pumpAndSettle();
      expect(fakeAi.sentPrompts, isNotEmpty);
      expect(fakeAi.sentPrompts.last, contains('Facturation'));

      // Basculer sur l'étape 3 (Context Map) via le stepper du haut
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-contextMap')),
      );
      await tester.pumpAndSettle();
      // Vue Relations & Dépendances affichée par défaut et placée avant Graphe interactif
      expect(
        find.byKey(const ValueKey('context-map-matrix-view')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-map-interactive-viewer')),
        findsNothing,
      );
      expect(
        tester.getTopLeft(find.text('Relations & Dépendances')).dx,
        lessThan(tester.getTopLeft(find.text('Graphe interactif')).dx),
      );
      expect(
        find.byKey(const ValueKey('context-map-chat-contextMap-quick-actions')),
        findsOneWidget,
      );

      // Bascule vers le Graphe interactif puis retour sur Relations & Dépendances
      await tester.tap(find.text('Graphe interactif'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-interactive-viewer')),
        findsOneWidget,
      );
      await tester.tap(find.text('Relations & Dépendances'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-matrix-view')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('context-map-add-relation-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ddd-rel-save-btn')));
      await tester.pumpAndSettle();
      expect(controller.domainCatalog.contextMapRelations, hasLength(1));

      // Étape 4 (Applicatifs ↔ Bounded Contexts) via le bouton Étape suivante du chat
      await tester.tap(
        find.byKey(const ValueKey('context-map-chat-next-stage')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-applications-tab')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('context-map-chat-applications-quick-actions'),
        ),
        findsOneWidget,
      );

      // Étape 5 (Modèle C4) via le stepper et bascule L1 / L2
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-c4Model')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('c4-container-board')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('context-map-chat-c4Model-quick-actions')),
        findsOneWidget,
      );
      await tester.tap(find.text('L1 · System Context'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('c4-system-context-board')),
        findsOneWidget,
      );

      // Étape 1 (Capability Map) : actions rapides étendues (Cartographie complète, Fonctions & Produits, Value Streams & Processus)
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-capabilityMap')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('context-map-chat-capabilityMap-quick-actions'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('cm-qa-cap-discover')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('cm-qa-cap-functions-products')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('cm-qa-cap-value-streams')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('cm-qa-cap-discover')));
      await tester.pumpAndSettle();
      expect(fakeAi.sentPrompts.last, contains('Fonctions Métier'));
      expect(fakeAi.sentPrompts.last, contains('Chaînes de Valeur'));
      expect(fakeAi.sentPrompts.last, contains('Processus Métier'));

      // Ouvrir l'aperçu Markdown / Mermaid
      await tester.tap(find.byKey(const ValueKey('context-map-export-md-btn')));
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
        if (find
            .byKey(const ValueKey('mock-md-surface'))
            .evaluate()
            .isNotEmpty) {
          break;
        }
      }
      await tester.pumpAndSettle();
      expect(renderedFile, isNotNull);
      final capturedHtml = await tester.runAsync(
        () => renderedFile!.readAsString(),
      );
      expect(capturedHtml, contains('flowchart LR'));
      expect(capturedHtml, contains('C4Context'));
      expect(capturedHtml, contains('C4Container'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ArchitectureContextMapView expose le bouton Aide pré-positionné sur l’étape active et permet de parcourir le guide',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final tempDir = Directory.systemTemp.createTempSync('ctx_map_help_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final controller = SpecForgeController(
        store: _MemProjectStore(tempDir),
        glossaryStore: _MemGlossaryStore(tempDir),
        modelDictionaryStore: _MemModelDictStore(tempDir),
        domainCatalogStore: _MemDomainStore(DomainCatalog.empty, tempDir),
        enterpriseRateCardStore: _MemRateCardStore(tempDir),
        adrCatalogStore: _MemAdrStore(tempDir),
        aiService: _FakeAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArchitectureContextMapView(
              controller: controller,
              initialTabIndex: 2,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final helpBtn = find.byKey(const ValueKey('context-map-help-btn'));
      expect(helpBtn, findsOneWidget);
      await tester.tap(helpBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('context-map-notions-help-dialog')),
        findsOneWidget,
      );
      // Pré-positionné sur l'étape active (étape 3 : Context Map)
      expect(find.textContaining('Étape 3/5 · Context Map'), findsOneWidget);

      // Navigation vers toutes les autres étapes puis Vue d'ensemble
      await tester.tap(
        find.byKey(const ValueKey('context-map-help-nav-capabilityMap')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Étape 1/5 · Capability Map'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('context-map-help-nav-boundedContexts')),
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Étape 2/5 · Bounded Contexts'),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('context-map-help-nav-applications')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Étape 4/5 · Applicatifs'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('context-map-help-nav-c4Model')),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Étape 5/5 · Modèle C4'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('context-map-help-overview-link-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Comment fonctionne l’atelier Urbanisme & Cartographie SI ?'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('context-map-help-close-btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-notions-help-dialog')),
        findsNothing,
      );

      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'ApplicationsMappingTab expose le lien vers les Fonctions applicatives de chaque applicatif',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final initialCatalog = DomainCatalog(
        domains: const [
          FunctionalDomain(
            id: 'dom_sales',
            domainCode: 'sales',
            name: 'Ventes',
          ),
        ],
        microservices: [
          Microservice(
            id: 'svc_orders',
            domainId: 'dom_sales',
            serviceCode: 'orders-api',
            name: 'Orders API',
            capabilities: [
              SystemCapability(
                id: 'cap_1',
                code: 'orders-cap',
                name: 'Prise de commande',
                strategicType: CapabilityStrategicType.core,
                subCapabilities: [
                  SystemSubCapability(
                    id: 'sub_1',
                    code: 'create-order',
                    name: 'Création',
                  ),
                ],
              ),
            ],
          ),
          const Microservice(
            id: 'svc_mailjet',
            domainId: 'dom_sales',
            serviceCode: 'mailjet',
            name: 'Passerelle Mailjet',
            kind: DomainSystemKind.externalApp,
          ),
        ],
      );

      final tempDir = Directory.systemTemp.createTempSync('ctx_map_caps_link_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final controller = SpecForgeController(
        store: _MemProjectStore(tempDir),
        glossaryStore: _MemGlossaryStore(tempDir),
        modelDictionaryStore: _MemModelDictStore(tempDir),
        domainCatalogStore: _MemDomainStore(initialCatalog, tempDir),
        enterpriseRateCardStore: _MemRateCardStore(tempDir),
        adrCatalogStore: _MemAdrStore(tempDir),
        aiService: _FakeAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      final opened = <(String, String)>[];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArchitectureContextMapView(
              controller: controller,
              initialTabIndex: 3,
              onOpenServiceCapabilities: (domainId, serviceId) =>
                  opened.add((domainId, serviceId)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final ordersCapBtn = find.byKey(
        const ValueKey('app-mapping-capabilities-btn-svc_orders'),
      );
      final mailjetCapBtn = find.byKey(
        const ValueKey('app-mapping-capabilities-btn-svc_mailjet'),
      );
      expect(ordersCapBtn, findsOneWidget);
      expect(mailjetCapBtn, findsOneWidget);
      expect(find.text('1 fn. · 1 sous-fn.'), findsOneWidget);
      expect(find.text('Fonctions applicatives'), findsOneWidget);

      await tester.tap(ordersCapBtn);
      await tester.pumpAndSettle();
      await tester.tap(mailjetCapBtn);
      await tester.pumpAndSettle();

      expect(opened, [
        ('dom_sales', 'svc_orders'),
        ('dom_sales', 'svc_mailjet'),
      ]);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Barre de filtres globale placée au-dessus du stepper et filtres étendus synchronisés sur les 5 étapes',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final initialCatalog = DomainCatalog(
        domains: const [
          FunctionalDomain(
            id: 'dom_sales',
            domainCode: 'sales',
            name: 'Ventes',
          ),
          FunctionalDomain(
            id: 'dom_fin',
            domainCode: 'finance',
            name: 'Finance',
          ),
        ],
        enterpriseCapabilities: [
          EnterpriseCapability(
            id: 'ecap_orders',
            code: 'order-mgmt',
            name: 'Gestion des commandes',
            strategicType: CapabilityStrategicType.core,
            maturity: CapabilityMaturity.existing,
            ownerTeam: 'Squad Orders',
            linkedDomainIds: const ['dom_sales'],
            linkedBoundedContextIds: const ['bc_orders'],
          ),
          EnterpriseCapability(
            id: 'ecap_billing',
            code: 'billing-mgmt',
            name: 'Facturation cible',
            strategicType: CapabilityStrategicType.supporting,
            maturity: CapabilityMaturity.target,
            ownerTeam: 'Squad Finance',
            linkedDomainIds: const ['dom_fin'],
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc_orders',
            domainId: 'dom_sales',
            code: 'orders',
            name: 'Commandes',
            strategicType: CapabilityStrategicType.core,
            ownerTeam: 'Squad Orders',
            systemIds: const ['svc_orders'],
          ),
          BoundedContext(
            id: 'bc_billing',
            domainId: 'dom_fin',
            code: 'billing',
            name: 'Facturation',
            strategicType: CapabilityStrategicType.supporting,
            ownerTeam: 'Squad Finance',
            systemIds: const ['svc_billing'],
          ),
        ],
        contextMapRelations: [
          ContextMapRelation(
            id: 'rel_1',
            upstreamContextId: 'bc_orders',
            downstreamContextId: 'bc_billing',
            relationType: DddRelationType.customerSupplier,
            dependencyMode: ContextDependencyMode.asyncEvent,
            criticality: ContextDependencyCriticality.critical,
          ),
          ContextMapRelation(
            id: 'rel_2',
            upstreamContextId: 'bc_billing',
            downstreamContextId: 'bc_orders',
            relationType: DddRelationType.antiCorruptionLayer,
            dependencyMode: ContextDependencyMode.syncApi,
            criticality: ContextDependencyCriticality.low,
          ),
        ],
        microservices: const [
          Microservice(
            id: 'svc_orders',
            domainId: 'dom_sales',
            serviceCode: 'orders-api',
            name: 'Orders API',
            kind: DomainSystemKind.microservice,
          ),
          Microservice(
            id: 'svc_billing',
            domainId: 'dom_fin',
            serviceCode: 'billing-front',
            name: 'Billing Portal',
            kind: DomainSystemKind.webFront,
          ),
          Microservice(
            id: 'svc_orphan',
            domainId: 'dom_sales',
            serviceCode: 'orphan-svc',
            name: 'Service Orphelin',
            kind: DomainSystemKind.microservice,
          ),
        ],
        c4Architecture: C4ArchitectureSpec(
          containers: const [
            C4ContainerNode(
              id: 'c4_api',
              name: 'Orders API Container',
              technology: 'NestJS',
              kind: C4ContainerKind.apiService,
              boundedContextId: 'bc_orders',
              linkedMicroserviceId: 'svc_orders',
            ),
            C4ContainerNode(
              id: 'c4_db',
              name: 'Billing PostgreSQL',
              technology: 'PostgreSQL',
              kind: C4ContainerKind.database,
              boundedContextId: 'bc_billing',
            ),
          ],
          relations: const [
            C4Relation(
              id: 'c4rel_sync',
              sourceId: 'c4_api',
              targetId: 'c4_db',
              label: 'Lit factures',
              isAsync: false,
            ),
            C4Relation(
              id: 'c4rel_async',
              sourceId: 'c4_api',
              targetId: 'c4_db',
              label: 'Publie event commande',
              isAsync: true,
            ),
          ],
        ),
      );

      final tempDir = Directory.systemTemp.createTempSync('ctx_map_filters_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final controller = SpecForgeController(
        store: _MemProjectStore(tempDir),
        glossaryStore: _MemGlossaryStore(tempDir),
        modelDictionaryStore: _MemModelDictStore(tempDir),
        domainCatalogStore: _MemDomainStore(initialCatalog, tempDir),
        enterpriseRateCardStore: _MemRateCardStore(tempDir),
        adrCatalogStore: _MemAdrStore(tempDir),
        aiService: _FakeAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArchitectureContextMapView(
              controller: controller,
              initialTabIndex: 2,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. La barre de filtres globale est positionnée AU-DESSUS du stepper
      final filterBarFinder = find.byKey(
        const ValueKey('context-map-global-filter-bar'),
      );
      final stepperFinder = find.byKey(
        const ValueKey('context-map-wizard-stepper'),
      );
      expect(filterBarFinder, findsOneWidget);
      expect(
        tester.getTopLeft(filterBarFinder).dy,
        lessThan(tester.getTopLeft(stepperFinder).dy),
      );
      expect(
        find.byKey(const ValueKey('context-map-search-field')),
        findsOneWidget,
      );

      // 2. Déplier les filtres avancés et filtrer par Pattern DDD + Criticité sur Context Map
      expect(find.byKey(const ValueKey('ddd-relation-rel_1')), findsOneWidget);
      final rel1Tooltip = tester.widget<Tooltip>(
        find.byKey(const ValueKey('ddd-relation-badge-tooltip-rel_1')),
      );
      expect(rel1Tooltip.message, contains('U/D · CS — Customer-Supplier'));
      expect(
        rel1Tooltip.message,
        contains('U (Upstream / fournisseur) : « Commandes »'),
      );
      expect(
        rel1Tooltip.message,
        contains('D (Downstream / consommateur) : « Facturation »'),
      );
      expect(find.byKey(const ValueKey('ddd-relation-rel_2')), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('context-map-more-filters-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-advanced-filters-row')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('context-map-filter-criticality-null')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Critique').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('ddd-relation-rel_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('ddd-relation-rel_2')), findsNothing);

      // Replier les filtres avancés : un chip de rappel reste visible
      await tester.tap(
        find.byKey(const ValueKey('context-map-more-filters-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-active-advanced-chips')),
        findsOneWidget,
      );

      // Réinitialiser tout en 1 clic
      await tester.tap(
        find.byKey(const ValueKey('context-map-reset-filters-btn')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('ddd-relation-rel_2')), findsOneWidget);

      // 3. Filtrer par Équipe (Squad Finance) et vérifier la synchronisation sur Capability Map et Modèle C4
      await tester.tap(
        find.byKey(const ValueKey('context-map-filter-team-null')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Squad Finance').last);
      await tester.pumpAndSettle();

      // Étape 1 : Capability Map ne montre que Facturation cible (Squad Finance)
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-capabilityMap')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Facturation cible'), findsOneWidget);
      expect(find.text('Gestion des commandes'), findsNothing);

      // Étape 5 : Modèle C4 ne montre que le conteneur de Squad Finance (Billing PostgreSQL)
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-c4Model')),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('c4-container-c4_db')), findsOneWidget);
      expect(find.byKey(const ValueKey('c4-container-c4_api')), findsNothing);

      // 4. Réinitialiser puis tester « Non rattachés » sur Applicatifs (Étape 4)
      await tester.tap(
        find.byKey(const ValueKey('context-map-reset-filters-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-applications')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('app-mapping-card-svc_orders')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('app-mapping-card-svc_orphan')),
        findsOneWidget,
      );

      await tester.tap(
        find.byKey(const ValueKey('context-map-more-filters-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('context-map-filter-unlinked')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('app-mapping-card-svc_orphan')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('app-mapping-card-svc_orders')),
        findsNothing,
      );

      // 5. Filtrer par Type C4 (Base de données) + Mode d'échange (Async) sur Modèle C4
      await tester.tap(
        find.byKey(const ValueKey('context-map-reset-filters-btn')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-c4Model')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('context-map-filter-c4-kind-null')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Base de données').last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('c4-container-c4_db')), findsOneWidget);
      expect(find.byKey(const ValueKey('c4-container-c4_api')), findsNothing);

      await tester.tap(
        find.byKey(const ValueKey('context-map-filter-dep-mode-null')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Événement Asynchrone').last);
      await tester.pumpAndSettle();
      expect(find.textContaining('Publie event commande'), findsOneWidget);
      expect(find.textContaining('Lit factures'), findsNothing);

      expect(tester.takeException(), isNull);
    },
  );

  group('Prisme d’affichage — Wizard Urbanisme & Cartographie SI', () {
    test('ContextMapWizardNotions default visibility per profile and catalog lookup', () {
      const catalogDesc = SpecForgePageVisibilityCatalog.contextMapWizard;
      expect(
        SpecForgePageVisibilityCatalog.descriptorFor(
          ContextMapWizardNotions.pageId,
        ),
        same(catalogDesc),
      );
      expect(
        ContextMapWizardNotions.forStageName('capabilityMap'),
        ContextMapWizardNotions.stageCapabilityMap,
      );
      expect(
        ContextMapWizardNotions.forStageName('c4Model'),
        ContextMapWizardNotions.stageC4Model,
      );

      final overrides = SpecForgePageVisibilityOverrides.empty;
      const productInter = SpecForgeProfileKey(
        role: SpecForgeRole.product,
        roleLevel: SpecForgeRoleLevel.intermediate,
      );
      const productExp = SpecForgeProfileKey(
        role: SpecForgeRole.product,
        roleLevel: SpecForgeRoleLevel.expert,
      );
      const archInter = SpecForgeProfileKey(
        role: SpecForgeRole.architect,
        roleLevel: SpecForgeRoleLevel.intermediate,
      );
      const archExp = SpecForgeProfileKey(
        role: SpecForgeRole.architect,
        roleLevel: SpecForgeRoleLevel.expert,
      );

      expect(
        overrides.isVisible(
          catalogDesc,
          ContextMapWizardNotions.stageContextMap,
          productInter,
        ),
        isFalse,
      );
      expect(
        overrides.isVisible(
          catalogDesc,
          ContextMapWizardNotions.stageContextMap,
          productExp,
        ),
        isTrue,
      );
      expect(
        overrides.isVisible(
          catalogDesc,
          ContextMapWizardNotions.stageC4Model,
          productExp,
        ),
        isFalse,
      );
      expect(
        overrides.isVisible(
          catalogDesc,
          ContextMapWizardNotions.stageC4Model,
          archInter,
        ),
        isTrue,
      );
      expect(
        overrides.isVisible(
          catalogDesc,
          ContextMapWizardNotions.c4ComponentLevel,
          archInter,
        ),
        isFalse,
      );
      expect(
        overrides.isVisible(
          catalogDesc,
          ContextMapWizardNotions.c4ComponentLevel,
          archExp,
        ),
        isTrue,
      );
    });

    testWidgets(
      'adapte Chat AI, Lecteur/Éditeur, Light/Normal/Expert, Intermédiaire/Expert, Rôle et bascule locale Expert',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final initialCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'dom_sales',
              domainCode: 'sales',
              name: 'Ventes',
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_orders',
              code: 'order-mgmt',
              name: 'Gestion des commandes',
              description: 'Pilotage complet des commandes clients.',
              strategicType: CapabilityStrategicType.core,
              maturity: CapabilityMaturity.existing,
              ownerTeam: 'Squad Orders',
              linkedDomainIds: const ['dom_sales'],
              linkedBoundedContextIds: const ['bc_orders'],
            ),
            EnterpriseCapability(
              id: 'ecap_orphan',
              code: 'orphan-cap',
              name: 'Capacité orpheline',
              strategicType: CapabilityStrategicType.supporting,
              maturity: CapabilityMaturity.target,
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_orders',
              domainId: 'dom_sales',
              code: 'orders',
              name: 'Commandes',
              strategicType: CapabilityStrategicType.core,
              ownerTeam: 'Squad Orders',
              ubiquitousLanguageSummary: 'Commande, Ligne, Expédition',
              systemIds: const ['svc_orders'],
              exposedApis: const [
                ExposedApiSpec(
                  id: 'api_1',
                  name: 'Orders REST API',
                  protocol: 'REST',
                  endpoint: '/api/v1/orders',
                  sla: '99.9%',
                ),
              ],
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_sales',
              serviceCode: 'orders-api',
              name: 'Orders API',
              description: 'Microservice de gestion des commandes.',
              kind: DomainSystemKind.microservice,
            ),
            Microservice(
              id: 'svc_orphan',
              domainId: 'dom_sales',
              serviceCode: 'orphan-svc',
              name: 'Service Orphelin',
              kind: DomainSystemKind.microservice,
            ),
          ],
          c4Architecture: C4ArchitectureSpec(
            actors: const [C4Actor(id: 'act_1', name: 'Client')],
            containers: const [
              C4ContainerNode(
                id: 'c4_api',
                name: 'Orders API Container',
                technology: 'NestJS',
                kind: C4ContainerKind.apiService,
                boundedContextId: 'bc_orders',
                linkedMicroserviceId: 'svc_orders',
              ),
            ],
            relations: const [
              C4Relation(
                id: 'c4rel_1',
                sourceId: 'act_1',
                targetId: 'c4_api',
                label: 'Crée une commande',
                technology: 'HTTPS',
              ),
            ],
          ),
        );

        final tempDir = Directory.systemTemp.createTempSync('ctx_map_prism_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        final controller = SpecForgeController(
          store: _MemProjectStore(tempDir),
          glossaryStore: _MemGlossaryStore(tempDir),
          modelDictionaryStore: _MemModelDictStore(tempDir),
          domainCatalogStore: _MemDomainStore(initialCatalog, tempDir),
          enterpriseRateCardStore: _MemRateCardStore(tempDir),
          adrCatalogStore: _MemAdrStore(tempDir),
          aiService: _FakeAiService(),
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);
        final visibilityController = SpecForgePageVisibilityController(
          persist: false,
        );
        addTearDown(visibilityController.dispose);

        await tester.pumpWidget(
          SpecForgePrismScope(
            controller: prismController,
            child: SpecForgePageVisibilityScope(
              controller: visibilityController,
              child: MaterialApp(
                home: Scaffold(
                  body: ArchitectureContextMapView(
                    controller: controller,
                    initialTabIndex: 0,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Par défaut (Architect · Intermédiaire · Normal · Éditeur · Chat AI ON)
        expect(find.byKey(const ValueKey('context-map-chat-pane')), findsOneWidget);
        expect(find.byType(SpecSplitHandle), findsOneWidget);
        expect(find.byKey(const ValueKey('context-map-sync-btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('capability-map-add-btn')), findsOneWidget);
        expect(find.text('Business Architect'), findsOneWidget);
        expect(find.textContaining('order-mgmt'), findsOneWidget);
        expect(find.byKey(const ValueKey('context-map-expert-coverage-chip')), findsNothing);
        expect(find.byKey(const ValueKey('cap-orphan-badge-ecap_orphan')), findsNothing);

        // 2. Toggle Chat AI OFF -> masque le chat et le séparateur sans perdre l'état
        final chatState = tester.state(
          find.byType(ArchitectureContextMapChatPane),
        );
        prismController.setShowAiChat(false);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('context-map-chat-pane')), findsNothing);
        expect(find.byType(SpecSplitHandle), findsNothing);

        prismController.setShowAiChat(true);
        await tester.pumpAndSettle();
        expect(
          tester.state(find.byType(ArchitectureContextMapChatPane)),
          same(chatState),
        );

        // 3. Niveau d'information IHM : Light -> masque agent stepper, code technique, filtres avancés
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(find.text('Business Architect'), findsNothing);
        expect(find.byKey(const ValueKey('context-map-more-filters-btn')), findsNothing);
        expect(find.textContaining('order-mgmt'), findsNothing);
        expect(find.byKey(const ValueKey('context-map-chat-scope-subtitle')), findsNothing);

        // Bascule locale Expert sur une seule carte en restant globalement en Light
        await tester.tap(
          find.byKey(const ValueKey('prism-card-expert-cap-ecap_orders')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('cap-expert-meta-ecap_orders')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cap-expert-meta-ecap_orphan')),
          findsNothing,
        );

        // 4. Niveau métier Architect : Expert (en gardant Normal) -> gouvernance & badges orphelins + L3 C4
        prismController.setInfoLevel(SpecForgeInfoLevel.normal);
        prismController.setRoleLevel(SpecForgeRoleLevel.expert);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('context-map-expert-coverage-chip')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('cap-orphan-badge-ecap_orphan')),
          findsOneWidget,
        );

        // Sur étape 5 (Modèle C4), L3 Component Diagram est débloqué en Architect Expert
        await tester.tap(
          find.byKey(const ValueKey('context-map-step-tile-c4Model')),
        );
        await tester.pumpAndSettle();
        expect(find.text('L3 · Component Diagram'), findsOneWidget);
        expect(find.byKey(const ValueKey('c4-add-component-btn')), findsOneWidget);

        // Retour en Architect Intermédiaire -> L3 masqué
        prismController.setRoleLevel(SpecForgeRoleLevel.intermediate);
        await tester.pumpAndSettle();
        expect(find.text('L3 · Component Diagram'), findsNothing);
        expect(find.byKey(const ValueKey('c4-add-component-btn')), findsNothing);

        // 5. Mode Lecteur -> masque toutes les actions d'édition sur C4, Chat, Header & Applicatifs
        prismController.setInteractionMode(SpecForgeInteractionMode.reader);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('context-map-sync-btn')), findsNothing);
        expect(find.byKey(const ValueKey('c4-add-actor-btn')), findsNothing);
        expect(find.byKey(const ValueKey('c4-add-container-btn')), findsNothing);
        expect(find.byKey(const ValueKey('c4-add-relation-btn')), findsNothing);
        expect(
          find.byKey(const ValueKey('context-map-chat-readonly-banner')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('context-map-step-tile-applications')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('app-map-toggle-svc_orders-bc_orders')),
          findsNothing,
        );

        // 6. Rôle Product Intermédiaire -> masque Context Map & Modèle C4 du stepper et affiche le bandeau étape masquée si actif
        await tester.tap(
          find.byKey(const ValueKey('context-map-step-tile-c4Model')),
        );
        await tester.pumpAndSettle();
        prismController.setRole(SpecForgeRole.product);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('context-map-step-tile-contextMap')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('context-map-step-tile-c4Model')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('context-map-hidden-stage-banner')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('context-map-jump-visible-stage-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('context-map-capability-tab')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('context-map-hidden-stage-banner')),
          findsNothing,
        );

        expect(tester.takeException(), isNull);
      },
    );
  });

  testWidgets(
    'BoundedContextsTab expose des liens Points d’entrée entrants et Mapping sortant contextualisés sur les applicatifs associés',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final initialCatalog = DomainCatalog(
        domains: const [
          FunctionalDomain(
            id: 'dom_rcu',
            domainCode: 'rcu',
            name: 'Référentiel Clients',
          ),
          FunctionalDomain(
            id: 'dom_partner',
            domainCode: 'partner',
            name: 'Partenaires',
          ),
        ],
        microservices: const [
          Microservice(
            id: 'svc_rcu_api',
            domainId: 'dom_rcu',
            serviceCode: 'api-rcu-v2',
            name: 'API REST RCU v2',
            kind: DomainSystemKind.microservice,
          ),
          Microservice(
            id: 'svc_rcu_cli',
            domainId: 'dom_rcu',
            serviceCode: 'cli-rcu-v2',
            name: 'CLI Batch RCU v2',
            kind: DomainSystemKind.microservice,
          ),
          Microservice(
            id: 'svc_pubsub',
            domainId: 'dom_rcu',
            serviceCode: 'google-pubsub',
            name: 'Google Pub/Sub',
            kind: DomainSystemKind.externalApp,
          ),
          Microservice(
            id: 'svc_mongo',
            domainId: 'dom_rcu',
            serviceCode: 'mongodb',
            name: 'MongoDB',
            kind: DomainSystemKind.openSourceTool,
          ),
          Microservice(
            id: 'svc_partner_api',
            domainId: 'dom_partner',
            serviceCode: 'partner-api',
            name: 'Partner API',
            kind: DomainSystemKind.microservice,
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc_profiles',
            domainId: 'dom_rcu',
            code: 'customer-profiles',
            name: 'Gestion des Profils Clients',
            strategicType: CapabilityStrategicType.core,
            systemIds: const ['svc_rcu_api', 'svc_pubsub', 'svc_mongo'],
            exposedApis: const [
              ExposedApiSpec(
                id: 'api_profiles',
                name: 'CRUD Profils Clients',
                protocol: 'REST',
                endpoint: '/v1/customer-profiles',
              ),
              ExposedApiSpec(
                id: 'api_partner_owned',
                name: 'Sync Partenaires',
                protocol: 'REST',
                endpoint: '/v1/partners/sync',
                ownerServiceId: 'svc_partner_api',
              ),
            ],
            publishedEvents: [
              PublishedEventSpec(
                id: 'evt_profile_created',
                name: 'CustomerProfileCreated',
                channel: 'product.rcu-v2.customer-profile-updated',
              ),
              PublishedEventSpec(
                id: 'evt_inbound_sub',
                name: 'ExternalSignupReceived',
                channel: 'ciam.signup',
                linkedSourceRef: 'inbound:dom_rcu:ep_sub_1',
              ),
            ],
          ),
          BoundedContext(
            id: 'bc_multi_apps',
            domainId: 'dom_rcu',
            code: 'multi-apps',
            name: 'Contexte Multi-Applicatifs',
            strategicType: CapabilityStrategicType.supporting,
            systemIds: const ['svc_rcu_api', 'svc_rcu_cli'],
            exposedApis: const [
              ExposedApiSpec(
                id: 'api_shared',
                name: 'API Partagée',
                protocol: 'REST',
                endpoint: '/v1/shared',
              ),
            ],
            publishedEvents: [
              PublishedEventSpec(
                id: 'evt_shared',
                name: 'SharedEvent',
                channel: 'rcu.shared',
              ),
            ],
          ),
        ],
      );

      final tempDir = Directory.systemTemp.createTempSync('ctx_map_bc_links_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final controller = SpecForgeController(
        store: _MemProjectStore(tempDir),
        glossaryStore: _MemGlossaryStore(tempDir),
        modelDictionaryStore: _MemModelDictStore(tempDir),
        domainCatalogStore: _MemDomainStore(initialCatalog, tempDir),
        enterpriseRateCardStore: _MemRateCardStore(tempDir),
        adrCatalogStore: _MemAdrStore(tempDir),
        aiService: _FakeAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      final prismController = SpecForgePrismController(persist: false);
      addTearDown(prismController.dispose);
      final visibilityController = SpecForgePageVisibilityController(
        persist: false,
      );
      addTearDown(visibilityController.dispose);

      final openedInbound = <(String, String?, String?, String?)>[];
      final openedOutbound = <(String, String?, String?, String?)>[];

      await tester.pumpWidget(
        SpecForgePrismScope(
          controller: prismController,
          child: SpecForgePageVisibilityScope(
            controller: visibilityController,
            child: MaterialApp(
              home: Scaffold(
                body: ArchitectureContextMapView(
                  controller: controller,
                  initialTabIndex: 1,
                  onOpenInboundEntryPoints:
                      (domainId, serviceId, {searchQuery, protocolFilter}) =>
                          openedInbound.add((
                            domainId,
                            serviceId,
                            searchQuery,
                            protocolFilter,
                          )),
                  onOpenOutboundMapping:
                      (domainId, serviceId, {searchQuery, protocolFilter}) =>
                          openedOutbound.add((
                            domainId,
                            serviceId,
                            searchQuery,
                            protocolFilter,
                          )),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Repli sur l'unique applicatif backend associé (ignore App externe et OSS)
      final apiLink = find.byKey(
        const ValueKey('bc-api-inbound-link-api_profiles'),
      );
      expect(apiLink, findsOneWidget);
      await tester.ensureVisible(apiLink);
      await tester.tap(apiLink);
      await tester.pumpAndSettle();

      // 2. ownerServiceId explicite prioritaire (autre domaine)
      final partnerApiLink = find.byKey(
        const ValueKey('bc-api-inbound-link-api_partner_owned'),
      );
      expect(partnerApiLink, findsOneWidget);
      await tester.ensureVisible(partnerApiLink);
      await tester.tap(partnerApiLink);
      await tester.pumpAndSettle();

      // 3. Event publié -> Mapping sortant contextualisé sur API REST RCU v2 + filtre AsyncAPI et canal
      final eventOutboundLink = find.byKey(
        const ValueKey('bc-event-outbound-link-evt_profile_created'),
      );
      expect(eventOutboundLink, findsOneWidget);
      await tester.ensureVisible(eventOutboundLink);
      await tester.tap(eventOutboundLink);
      await tester.pumpAndSettle();

      // 4. Event sourcé inbound: -> Points d'entrée entrants + filtre AsyncAPI et canal
      final eventInboundLink = find.byKey(
        const ValueKey('bc-event-inbound-link-evt_inbound_sub'),
      );
      expect(eventInboundLink, findsOneWidget);
      await tester.ensureVisible(eventInboundLink);
      await tester.tap(eventInboundLink);
      await tester.pumpAndSettle();

      expect(openedInbound, [
        ('dom_rcu', 'svc_rcu_api', '/v1/customer-profiles', 'rest'),
        ('dom_partner', 'svc_partner_api', '/v1/partners/sync', 'rest'),
        ('dom_rcu', 'svc_rcu_api', 'ciam.signup', 'asyncapi'),
      ]);
      expect(openedOutbound, [
        (
          'dom_rcu',
          'svc_rcu_api',
          'product.rcu-v2.customer-profile-updated',
          'asyncapi',
        ),
      ]);

      // 5. En mode Lecteur, les liens de navigation restent accessibles
      prismController.setInteractionMode(SpecForgeInteractionMode.reader);
      await tester.pumpAndSettle();
      expect(apiLink, findsOneWidget);
      expect(eventOutboundLink, findsOneWidget);

      // 6. Multi-applicatifs backend sans ownerServiceId -> menu de sélection
      await tester.tap(find.byKey(const ValueKey('bc-list-item-bc_multi_apps')));
      await tester.pumpAndSettle();

      final multiApiBtn = find.byKey(
        const ValueKey('bc-api-inbound-link-api_shared'),
      );
      expect(multiApiBtn, findsOneWidget);
      await tester.ensureVisible(multiApiBtn);
      await tester.tap(multiApiBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(
          const ValueKey('bc-design-link-option-dom_rcu-svc_rcu_cli'),
        ),
      );
      await tester.pumpAndSettle();

      final multiEventBtn = find.byKey(
        const ValueKey('bc-event-outbound-link-evt_shared'),
      );
      expect(multiEventBtn, findsOneWidget);
      await tester.ensureVisible(multiEventBtn);
      await tester.tap(multiEventBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('bc-design-link-option-dom_rcu-global')),
      );
      await tester.pumpAndSettle();

      expect(openedInbound.last, ('dom_rcu', 'svc_rcu_cli', '/v1/shared', 'rest'));
      expect(openedOutbound.last, ('dom_rcu', null, 'rcu.shared', 'asyncapi'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'SpecForgeShell navigue depuis API exposées / Events publiés vers Points d’entrée entrants et Mapping sortant avec filtres pré-remplis et retour au Bounded Context',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final inboundDoc = DomainInboundEndpoints.parse('''
rest:
  POST /v1/customer-profiles:
  GET /v1/customer-profiles/{referenceNumber:string}:
  POST /v1/run/customer-profiles/{referenceNumber:string}/resendEvent:
events:
  SUBSCRIBE ciam.signup:
''');
      final outboundDoc = DomainOutboundMappings.parse('''
reachfive_ciam:
  POST /oauth/token:
google_pub_sub:
  PUBLISH product.rcu-v2.customer-profile-updated:
  PUBLISH product.rcu-v2.partner-profile-updated:
''');

      final initialCatalog = DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'dom_rcu',
            domainCode: 'rcu',
            name: 'Référentiel Clients',
            inboundEndpoints: inboundDoc,
            outboundMappings: outboundDoc,
          ),
        ],
        microservices: const [
          Microservice(
            id: 'svc_rcu_api',
            domainId: 'dom_rcu',
            serviceCode: 'api-rcu-v2',
            name: 'API REST RCU v2',
            kind: DomainSystemKind.microservice,
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc_first',
            domainId: 'dom_rcu',
            code: 'first-bc',
            name: 'Premier BC',
            strategicType: CapabilityStrategicType.supporting,
          ),
          BoundedContext(
            id: 'bc_profiles',
            domainId: 'dom_rcu',
            code: 'customer-profiles',
            name: 'Gestion des Profils Clients',
            strategicType: CapabilityStrategicType.core,
            systemIds: const ['svc_rcu_api'],
            exposedApis: const [
              ExposedApiSpec(
                id: 'api_profiles',
                name: 'Opérations RUN & réémission',
                protocol: 'REST',
                endpoint:
                    'POST /v1/run/customer-profiles/:referenceNumber/resendEvent',
                ownerServiceId: 'svc_rcu_api',
              ),
            ],
            publishedEvents: [
              PublishedEventSpec(
                id: 'evt_profile_created',
                name: 'CustomerProfileCreated',
                channel: 'product.rcu-v2.customer-profile-updated',
                ownerServiceId: 'svc_rcu_api',
              ),
            ],
          ),
        ],
      );

      final tempDir = Directory.systemTemp.createTempSync('ctx_map_shell_nav_');
      addTearDown(() {
        if (tempDir.existsSync()) {
          tempDir.deleteSync(recursive: true);
        }
      });

      final controller = SpecForgeController(
        store: _MemProjectStore(tempDir),
        glossaryStore: _MemGlossaryStore(tempDir),
        modelDictionaryStore: _MemModelDictStore(tempDir),
        domainCatalogStore: _MemDomainStore(initialCatalog, tempDir),
        enterpriseRateCardStore: _MemRateCardStore(tempDir),
        adrCatalogStore: _MemAdrStore(tempDir),
        aiService: _FakeAiService(),
        initialQuestioningLevel: VibeQuestioningLevel.none,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(home: SpecForgeShell(controller: controller)),
      );
      await tester.pumpAndSettle();

      // Aller dans Design -> Urbanisme & Cartographie SI -> Bounded Contexts -> 2e BC
      await tester.tap(find.text('Design'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('design-link-context_map')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-boundedContexts')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bc-list-item-bc_profiles')));
      await tester.pumpAndSettle();

      // 1. API exposée -> Points d'entrée entrants filtré sur API REST RCU v2 + REST + /resendEvent
      final apiLink = find.byKey(
        const ValueKey('bc-api-inbound-link-api_profiles'),
      );
      await tester.ensureVisible(apiLink);
      await tester.tap(apiLink);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('inbound-list-crumb')), findsOneWidget);
      expect(
        controller.activeDesignBackendServiceIdFor('dom_rcu'),
        'svc_rcu_api',
      );
      final inboundSearch = tester.widget<TextField>(
        find.byKey(const ValueKey('inbound-tree-search')),
      );
      expect(inboundSearch.controller?.text, '/resendEvent');
      final inboundRestChip = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('inbound-filter-protocol-rest')),
      );
      expect(inboundRestChip.selected, isTrue);
      expect(
        find.byKey(const ValueKey('inbound-tree-reset-filters')),
        findsOneWidget,
      );

      // Retour AppBar -> revient sur Bounded Contexts avec bc_profiles toujours sélectionné
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-bounded-contexts-tab')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('bc-event-outbound-link-evt_profile_created')),
        findsOneWidget,
      );

      // 2. Event publié -> Mapping sortant filtré sur API REST RCU v2 + AsyncAPI + canal
      final eventLink = find.byKey(
        const ValueKey('bc-event-outbound-link-evt_profile_created'),
      );
      await tester.ensureVisible(eventLink);
      await tester.tap(eventLink);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('outbound-list-crumb')), findsOneWidget);
      expect(
        controller.activeDesignBackendServiceIdFor('dom_rcu'),
        'svc_rcu_api',
      );
      final outboundSearch = tester.widget<TextField>(
        find.byKey(const ValueKey('outbound-tree-search')),
      );
      expect(
        outboundSearch.controller?.text,
        'product.rcu-v2.customer-profile-updated',
      );
      final outboundAsyncChip = tester.widget<ChoiceChip>(
        find.byKey(const ValueKey('outbound-filter-protocol-asyncapi')),
      );
      expect(outboundAsyncChip.selected, isTrue);
      expect(
        find.byKey(const ValueKey('outbound-tree-reset-filters')),
        findsOneWidget,
      );

      // Retour AppBar -> revient sur Bounded Contexts avec bc_profiles
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-bounded-contexts-tab')),
        findsOneWidget,
      );
      expect(apiLink, findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  group('Modération IA, Reverse Spec & Reverse Design dans le Wizard Context Map', () {
    test(
      'ContextMapModerationTracker détecte ajouts, modifications, réouvre un élément validé modifié et ignore un simple drag canvas',
      () {
        final before = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_1', domainCode: 'sales', name: 'Ventes'),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_1',
              code: 'ordering',
              name: 'Prise de commande',
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_1',
              domainId: 'dom_1',
              code: 'orders',
              name: 'Commandes',
            ),
            BoundedContext(
              id: 'bc_2',
              domainId: 'dom_1',
              code: 'billing',
              name: 'Facturation',
            ),
          ],
          reverseSpecModeration: ReverseSpecModerationRegistry.fromEntries([
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.capability,
              artifactId: 'ecap_1',
              status: ReverseSpecModerationStatus.approved,
              origin: ReverseSpecModerationOrigin.reverseSpec,
            ),
          ]),
        );

        // Simple drag canvasX/canvasY sur bc_1 -> aucun marquage
        final draggedOnly = before.copyWith(
          boundedContexts: [
            before.boundedContexts.first.copyWith(canvasX: 120, canvasY: 240),
            before.boundedContexts[1],
          ],
        );
        final afterDrag = ContextMapModerationTracker.recordCatalogChanges(
          before: before,
          after: draggedOnly,
          origin: ReverseSpecModerationOrigin.ai,
        );
        expect(
          afterDrag.reverseSpecModeration.entryFor(
            ReverseSpecArtifactKind.boundedContext,
            'bc_1',
          ),
          isNull,
        );

        // Modification de ecap_1 (déjà validé) + ajout relation DDD & dépendance
        final modified = before.copyWith(
          enterpriseCapabilities: [
            before.enterpriseCapabilities.first.copyWith(
              description: 'Enrichi par IA',
            ),
          ],
          contextMapRelations: [
            ContextMapRelation(
              id: 'rel_ai_1',
              upstreamContextId: 'bc_1',
              downstreamContextId: 'bc_2',
              relationType: DddRelationType.customerSupplier,
            ),
          ],
          contextDependencies: const [
            ContextDependency(
              id: 'dep_ai_1',
              sourceContextId: 'bc_1',
              targetContextId: 'bc_2',
              mode: ContextDependencyMode.asyncEvent,
            ),
          ],
        );

        final tracked = ContextMapModerationTracker.recordCatalogChanges(
          before: before,
          after: modified,
          origin: ReverseSpecModerationOrigin.ai,
          sourceContext: 'IA · Context Map',
        );

        final capEntry = tracked.reverseSpecModeration.entryFor(
          ReverseSpecArtifactKind.capability,
          'ecap_1',
        );
        expect(capEntry, isNotNull);
        expect(capEntry!.status, ReverseSpecModerationStatus.pendingReview);
        expect(capEntry.origin, ReverseSpecModerationOrigin.ai);
        expect(capEntry.changeKind, ReverseSpecChangeKind.modified);

        final relEntry = tracked.reverseSpecModeration.entryFor(
          ReverseSpecArtifactKind.contextMapRelation,
          'rel_ai_1',
        );
        expect(relEntry, isNotNull);
        expect(relEntry!.status, ReverseSpecModerationStatus.pendingReview);
        expect(relEntry.origin, ReverseSpecModerationOrigin.ai);
        expect(relEntry.changeKind, ReverseSpecChangeKind.added);

        final depEntry = tracked.reverseSpecModeration.entryFor(
          ReverseSpecArtifactKind.contextDependency,
          'dep_ai_1',
        );
        expect(depEntry, isNotNull);
        expect(depEntry!.changeKind, ReverseSpecChangeKind.added);

        // Round-trip JSON conserve origin & changeKind
        final reparsed = ReverseSpecModerationRegistry.fromJson(
          tracked.reverseSpecModeration.toJson(),
        );
        expect(reparsed, tracked.reverseSpecModeration);

        // Rétrocompatibilité JSON legacy (sans origin / changeKind)
        final legacyEntry = ReverseSpecModerationEntry.fromJson(const {
          'artifactKind': 'boundedContext',
          'artifactId': 'bc_1',
          'status': 'pendingReview',
          'assessment': 'observed',
        });
        expect(legacyEntry.origin, ReverseSpecModerationOrigin.reverseSpec);
        expect(legacyEntry.changeKind, ReverseSpecChangeKind.added);
      },
    );

    test(
      'DomainCatalogStore persiste et recharge reverseSpecModeration sur disque (domains/reverse_spec_moderation.json)',
      () async {
        final tempDir = Directory.systemTemp.createTempSync('ctx_map_mod_disk_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final store = DomainCatalogStore(tempDir);
        final catalog = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_1', domainCode: 'sales', name: 'Ventes'),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_1',
              domainId: 'dom_1',
              code: 'orders',
              name: 'Commandes',
            ),
          ],
          reverseSpecModeration: ReverseSpecModerationRegistry.fromEntries([
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.boundedContext,
              artifactId: 'bc_1',
              status: ReverseSpecModerationStatus.pendingReview,
              origin: ReverseSpecModerationOrigin.ai,
              changeKind: ReverseSpecChangeKind.modified,
              assessment: ReverseSpecAssessment.inferred,
              sourceContext: 'IA · Bounded Contexts',
              reviewerNote: 'À vérifier avec le Tech Lead',
            ),
          ]),
        );

        await store.save(catalog);
        expect(store.reverseSpecModerationFile.existsSync(), isTrue);

        final reloaded = await DomainCatalogStore(tempDir).load();
        final entry = reloaded.reverseSpecModeration.entryFor(
          ReverseSpecArtifactKind.boundedContext,
          'bc_1',
        );
        expect(entry, isNotNull);
        expect(entry!.status, ReverseSpecModerationStatus.pendingReview);
        expect(entry.origin, ReverseSpecModerationOrigin.ai);
        expect(entry.changeKind, ReverseSpecChangeKind.modified);
        expect(entry.sourceContext, 'IA · Bounded Contexts');
        expect(entry.reviewerNote, 'À vérifier avec le Tech Lead');

        // Suppression du fichier lorsque le registre redevient vide
        await store.save(
          reloaded.copyWith(
            reverseSpecModeration: ReverseSpecModerationRegistry.empty,
          ),
        );
        expect(store.reverseSpecModerationFile.existsSync(), isFalse);
      },
    );

    test(
      'ReverseSpecDesignImporter marque dépendances/C4/modifications et ReverseDesignBackendImporter + sync propage origin reverseDesign',
      () {
        // 1. Reverse Spec : dépendances, acteurs C4, flux C4 et enrichissement d'un BC existant déjà validé
        final existing = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_c', domainCode: 'commerce', name: 'Commerce'),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_orders',
              domainId: 'dom_c',
              code: 'orders',
              name: 'Commandes',
            ),
          ],
          reverseSpecModeration: ReverseSpecModerationRegistry.fromEntries([
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.boundedContext,
              artifactId: 'bc_orders',
              status: ReverseSpecModerationStatus.approved,
            ),
          ]),
        );

        final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles({
          'index.json': jsonEncode({
            'format': 'super_spec_forge.reverse_engineering.index',
            'schemaVersion': 2,
            'domains': [
              {'id': 'dom_c', 'name': 'Commerce'},
            ],
            'systems': [
              {'id': 'sys_stripe', 'name': 'Stripe', 'kind': 'externalApp'},
            ],
            'boundedContexts': [
              {
                'id': 'bc_orders',
                'slug': 'orders',
                'domainIds': ['dom_c'],
                'name': 'Commandes',
                'exposedApis': [
                  {
                    'id': 'api_new_1',
                    'name': 'Créer commande',
                    'protocol': 'REST',
                    'endpoint': 'POST /orders',
                  },
                ],
                'publishedEventIds': ['evt_new_1'],
              },
            ],
            'dependencies': [
              {
                'id': 'dep_stripe_1',
                'sourceContextId': 'bc_orders',
                'targetSystemId': 'sys_stripe',
                'mode': 'syncApi',
                'protocol': 'HTTPS',
              },
            ],
            'c4Model': {
              'actors': [
                {'id': 'actor_buyer', 'name': 'Acheteur', 'isExternal': true},
              ],
              'containers': [
                {
                  'id': 'c4_stripe',
                  'name': 'Stripe API',
                  'kind': 'externalSystem',
                  'systemId': 'sys_stripe',
                },
              ],
              'relations': [
                {
                  'id': 'c4rel_1',
                  'sourceId': 'actor_buyer',
                  'targetId': 'c4_stripe',
                  'label': 'Paie via Stripe',
                },
              ],
            },
          }),
        });

        final revRes = ReverseSpecDesignImporter.mergeIntoCatalog(
          existing: existing,
          bundle: bundle,
          selectedBoundedContextIds: const {'bc_orders'},
        );
        final revMod = revRes.catalog.reverseSpecModeration;
        expect(
          revMod.entryFor(ReverseSpecArtifactKind.boundedContext, 'bc_orders')
              ?.status,
          ReverseSpecModerationStatus.pendingReview,
        );
        expect(
          revMod.entryFor(ReverseSpecArtifactKind.boundedContext, 'bc_orders')
              ?.changeKind,
          ReverseSpecChangeKind.modified,
        );
        expect(
          revMod.entryFor(ReverseSpecArtifactKind.publishedEvent, 'evt_new_1')
              ?.status,
          ReverseSpecModerationStatus.pendingReview,
        );
        expect(
          revMod.entryFor(ReverseSpecArtifactKind.contextDependency, 'dep_stripe_1')
              ?.status,
          ReverseSpecModerationStatus.pendingReview,
        );
        expect(
          revMod.entryFor(ReverseSpecArtifactKind.c4Actor, 'actor_buyer')?.status,
          ReverseSpecModerationStatus.pendingReview,
        );
        expect(
          revMod.entryFor(ReverseSpecArtifactKind.c4Relation, 'c4rel_1')?.status,
          ReverseSpecModerationStatus.pendingReview,
        );

        // 2. Reverse Design Backend + Synchronisation Context Map -> origin reverseDesign
        final beBundle = ReverseDesignBackendBundle(
          sourceLocation: '/tmp/backend-audit',
          audit: const ReverseDesignBackendAuditMeta(
            suggestedDomainName: 'Billing API',
            suggestedDomainCode: 'billing-api',
          ),
          inboundEndpoints: [
            ReverseDesignBackendInboundEndpointEntry(
              group: 'Invoices',
              method: 'GET',
              path: '/v1/invoices',
              title: 'Lister factures',
              rawPatchItem: const <String, Object?>{
                'group': 'Invoices',
                'method': 'GET',
                'path': '/v1/invoices',
                'title': 'Lister factures',
              },
            ),
          ],
        );
        final beImport = ReverseDesignBackendImporter.mergeIntoCatalog(
          existing: DomainCatalog.empty,
          bundle: beBundle,
          options: const ReverseDesignBackendImportOptions(
            importValueObjects: false,
            importModelsContracts: false,
            importOutboundMappings: false,
            importUseCaseOrchestration: false,
            importInboundEndpoints: true,
          ),
        );
        final synced = ContextMapSyncService.syncFromCatalog(beImport.catalog);
        expect(synced.catalog.boundedContexts, hasLength(1));
        final syncedBc = synced.catalog.boundedContexts.first;
        final bcMod = synced.catalog.reverseSpecModeration.entryFor(
          ReverseSpecArtifactKind.boundedContext,
          syncedBc.id,
        );
        expect(bcMod, isNotNull);
        expect(bcMod!.origin, ReverseSpecModerationOrigin.reverseDesign);
        expect(bcMod.status, ReverseSpecModerationStatus.pendingReview);
        expect(syncedBc.exposedApis, hasLength(1));
        final apiMod = synced.catalog.reverseSpecModeration.entryFor(
          ReverseSpecArtifactKind.exposedApi,
          syncedBc.exposedApis.first.id,
        );
        expect(apiMod?.origin, ReverseSpecModerationOrigin.reverseDesign);
        expect(apiMod?.status, ReverseSpecModerationStatus.pendingReview);
      },
    );

    testWidgets(
      'ArchitectureContextMapView affiche les ajouts/modifications IA et Reverse, permet de filtrer À modérer, valider en 1 clic et Tout valider',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final initialCatalog = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_sales', domainCode: 'sales', name: 'Ventes'),
          ],
          microservices: const [
            Microservice(
              id: 'svc_stripe',
              domainId: 'dom_sales',
              serviceCode: 'stripe',
              name: 'Stripe',
              kind: DomainSystemKind.externalApp,
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'ecap_order',
              code: 'order-mgmt',
              name: 'Gestion commandes',
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_orders',
              domainId: 'dom_sales',
              code: 'orders',
              name: 'Commandes',
            ),
            BoundedContext(
              id: 'bc_billing',
              domainId: 'dom_sales',
              code: 'billing',
              name: 'Facturation',
            ),
            BoundedContext(
              id: 'bc_shipping',
              domainId: 'dom_sales',
              code: 'shipping',
              name: 'Expédition',
            ),
          ],
          contextMapRelations: [
            ContextMapRelation(
              id: 'rel_existing',
              upstreamContextId: 'bc_orders',
              downstreamContextId: 'bc_billing',
              relationType: DddRelationType.sharedKernel,
            ),
          ],
          contextDependencies: const [
            ContextDependency(
              id: 'dep_rev_1',
              sourceContextId: 'bc_billing',
              targetSystemId: 'svc_stripe',
              mode: ContextDependencyMode.syncApi,
              protocol: 'HTTPS',
            ),
          ],
          reverseSpecModeration: ReverseSpecModerationRegistry.fromEntries([
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.contextDependency,
              artifactId: 'dep_rev_1',
              origin: ReverseSpecModerationOrigin.reverseSpec,
              status: ReverseSpecModerationStatus.pendingReview,
            ),
          ]),
        );

        final tempDir = Directory.systemTemp.createTempSync('ctx_map_mod_ui_');
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final aiService = _PatchingFakeAiService(
          patchPayload: jsonEncode({
            'message': 'Relation ajoutée et capability enrichie.',
            'askUser': null,
            'specPatch': {
              'upsertCapabilities': [
                {
                  'id': 'ecap_order',
                  'code': 'order-mgmt',
                  'name': 'Gestion commandes',
                  'description': 'Description enrichie par IA',
                  'strategicType': 'core',
                  'maturity': 'existing',
                },
              ],
              'upsertRelations': [
                {
                  'id': 'rel_ai_new',
                  'upstreamContextId': 'bc_orders',
                  'downstreamContextId': 'bc_shipping',
                  'relationType': 'customerSupplier',
                  'dependencyMode': 'asyncEvent',
                  'description': 'Relation ajoutée par IA',
                },
              ],
            },
          }),
        );

        final controller = SpecForgeController(
          store: _MemProjectStore(tempDir),
          domainCatalogStore: _MemDomainStore(initialCatalog, tempDir),
          glossaryStore: _MemGlossaryStore(tempDir),
          modelDictionaryStore: _MemModelDictStore(tempDir),
          enterpriseRateCardStore: _MemRateCardStore(tempDir),
          adrCatalogStore: _MemAdrStore(tempDir),
          aiService: aiService,
          initialQuestioningLevel: VibeQuestioningLevel.none,
        );
        await controller.initialize(restoreLastProject: false);
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitectureContextMapView(
                controller: controller,
                initialTabIndex: 2, // Étape 3 : Context Map
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Avant le tour IA : 1 dépendance Reverse Spec en attente sur Context Map
        expect(
          find.byKey(const ValueKey('context-map-step-pending-contextMap')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('reverse-mod-badge-contextDependency:dep_rev_1'),
          ),
          findsOneWidget,
        );

        // Tour IA ajoutant rel_ai_new (étape 3) et modifiant ecap_order (étape 1)
        await controller.sendArchitectureChatMessage(
          'Ajoute une relation CS et enrichis la capability',
          activeTabLabel: 'Context Map',
        );
        await tester.pumpAndSettle();

        // Pastilles visibles sur les étapes 1 (Capability Map) et 3 (Context Map)
        expect(
          find.byKey(const ValueKey('context-map-step-pending-capabilityMap')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('context-map-step-pending-contextMap')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('reverse-mod-badge-contextMapRelation:rel_ai_new'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('IA · Ajouté · À modérer'), findsOneWidget);

        // Filtre « À modérer uniquement » masque rel_existing (non modéré)
        expect(
          find.byKey(const ValueKey('ddd-relation-rel_existing')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('reverse-mod-filter-pending')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('ddd-relation-rel_existing')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('ddd-relation-rel_ai_new')),
          findsOneWidget,
        );

        // Validation rapide 1 clic sur rel_ai_new
        await tester.tap(
          find.byKey(
            const ValueKey(
              'reverse-mod-quick-approve-contextMapRelation:rel_ai_new',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          controller.domainCatalog.reverseSpecModeration
              .entryFor(
                ReverseSpecArtifactKind.contextMapRelation,
                'rel_ai_new',
              )
              ?.status,
          ReverseSpecModerationStatus.approved,
        );

        // Validation globale de tout le wizard (valide dep_rev_1 + ecap_order)
        await tester.tap(
          find.byKey(const ValueKey('context-map-approve-all-wizard-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          controller.domainCatalog.reverseSpecModeration.pendingCount,
          0,
        );
        expect(
          find.byKey(const ValueKey('context-map-step-pending-contextMap')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('context-map-step-pending-capabilityMap')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'ContextMapAiAgent.applyPatch supporte mergeSystems, upsertSystems et removeSystemIds avec remapping complet',
      () {
        final initial = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom-oms', domainCode: 'oms', name: 'OMS'),
          ],
          microservices: [
            Microservice(
              id: 'sys-pubsub',
              domainId: 'dom-oms',
              serviceCode: 'google-pubsub',
              name: 'Google Pub/Sub',
              kind: DomainSystemKind.externalApp,
              capabilities: [
                SystemCapability(
                  id: 'cap-1',
                  code: 'publish-events',
                  name: 'Publier des événements',
                ),
              ],
            ),
            Microservice(
              id: 'svc_ext_gcppubsub_dup',
              domainId: 'dom-oms',
              serviceCode: 'gcppubsub',
              name: 'GcpPubSub',
              kind: DomainSystemKind.externalApp,
              capabilities: [
                SystemCapability(
                  id: 'cap-2',
                  code: 'dlq-replay',
                  name: 'Rejouer DLQ',
                ),
              ],
            ),
            const Microservice(
              id: 'svc_orphan',
              domainId: 'dom-oms',
              serviceCode: 'orphan-tool',
              name: 'Orphan Tool',
              kind: DomainSystemKind.openSourceTool,
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_oms',
              domainId: 'dom-oms',
              code: 'oms',
              name: 'Commandes OMS',
              systemIds: ['svc_ext_gcppubsub_dup'],
            ),
          ],
          contextDependencies: const [
            ContextDependency(
              id: 'dep_dup',
              sourceContextId: 'bc_oms',
              targetSystemId: 'svc_ext_gcppubsub_dup',
              mode: ContextDependencyMode.asyncEvent,
              contractOrEvent: 'PUBLISH sales.events',
            ),
          ],
          c4Architecture: C4ArchitectureSpec(
            containers: [
              C4ContainerNode(
                id: 'c4-pubsub',
                name: 'Google Pub/Sub',
                kind: C4ContainerKind.messageBroker,
                linkedMicroserviceId: 'svc_ext_gcppubsub_dup',
              ),
            ],
          ),
        );

        final res = ContextMapAiAgent.applyPatch(
          initial,
          patch: <String, Object?>{
            'mergeSystems': <Object?>[
              <String, Object?>{
                'sourceSystemId': 'svc_ext_gcppubsub_dup',
                'targetSystemId': 'sys-pubsub',
              },
            ],
            'upsertSystems': <Object?>[
              <String, Object?>{
                'id': 'svc_oms_api',
                'domainId': 'dom-oms',
                'serviceCode': 'oms-api',
                'name': 'OMS API',
                'kind': 'monolith',
              },
            ],
            'removeSystemIds': <Object?>['svc_orphan'],
          },
        );

        expect(res.systemsChanged, 3);
        expect(res.catalog.microservices.map((m) => m.id).toSet(), {
          'sys-pubsub',
          'svc_oms_api',
        });
        // Capabilities fusionnées sur le système canonique
        final pubsub = res.catalog.microservices.firstWhere(
          (m) => m.id == 'sys-pubsub',
        );
        expect(pubsub.capabilities.map((c) => c.code), contains('dlq-replay'));
        // Références remappées sur sys-pubsub
        expect(
          res.catalog.boundedContexts.single.systemIds,
          ['sys-pubsub'],
        );
        expect(
          res.catalog.contextDependencies.single.targetSystemId,
          'sys-pubsub',
        );
        expect(
          res.catalog.c4Architecture.containers.single.linkedMicroserviceId,
          'sys-pubsub',
        );
      },
    );
  });
}

class _PatchingFakeAiService implements SpecAiService {
  _PatchingFakeAiService({required this.patchPayload});

  final String patchPayload;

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
    yield GeminiStreamEvent(
      deltaText: patchPayload,
      accumulatedText: patchPayload,
      isDone: true,
      usedContextCache: false,
    );
  }
}
