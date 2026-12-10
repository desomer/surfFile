import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/ai/spec_ai_service.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/company_glossary.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/enterprise_rate_card.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_forge_stage.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/services/adr_catalog_store.dart';
import 'package:super_spec_forge/services/company_glossary_store.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/enterprise_rate_card_store.dart';
import 'package:super_spec_forge/services/model_dictionary_store.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/design/context_map/architecture_context_map_view.dart';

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

      // Synchronisation 1-clic
      await tester.tap(find.byKey(const ValueKey('context-map-sync-btn')));
      await tester.pumpAndSettle();
      expect(controller.domainCatalog.boundedContexts, hasLength(1));
      expect(controller.domainCatalog.enterpriseCapabilities, hasLength(1));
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
      expect(
        find.byKey(const ValueKey('context-map-interactive-viewer')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('context-map-chat-contextMap-quick-actions')),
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
}
