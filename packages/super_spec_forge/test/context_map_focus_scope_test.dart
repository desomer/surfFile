import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/ai/spec_ai_service.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/company_glossary.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/enterprise_rate_card.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_forge_stage.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/services/adr_catalog_store.dart';
import 'package:super_spec_forge/services/company_glossary_store.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/enterprise_rate_card_store.dart';
import 'package:super_spec_forge/services/model_dictionary_store.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/collab/workshop_collab_launcher_bar.dart';
import 'package:super_spec_forge/widgets/design/context_map/architecture_context_map_view.dart';
import 'package:super_spec_forge/widgets/design/context_map/context_map_wizard_stepper.dart';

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
  _MemDomainStore(this._catalog, super.rootDirectory);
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

class _CapturingAiService implements SpecAiService {
  final List<String> prompts = <String>[];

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
    prompts.add(prompt);
    const payload = '{"message":"OK.","askUser":null,"specPatch":null}';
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
    'Wizard Urbanisation & Context Map : sélection multi-étapes (1→5), bandeau Focus IA supprimable et injection prompt',
    (tester) async {
      tester.view.physicalSize = const Size(1560, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final tempDir = Directory.systemTemp.createTempSync('cm_focus_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      const dom = FunctionalDomain(
        id: 'dom_sales',
        domainCode: 'sales',
        name: 'Ventes',
      );
      final catalog = DomainCatalog(
        domains: const [dom],
        microservices: const [
          Microservice(
            id: 'svc_orders',
            domainId: 'dom_sales',
            serviceCode: 'orders-api',
            name: 'Orders API',
          ),
        ],
        enterpriseCapabilities: [
          EnterpriseCapability(
            id: 'ecap_orders',
            code: 'order-management',
            name: 'Gestion des commandes',
            linkedDomainIds: const ['dom_sales'],
            linkedBoundedContextIds: const ['bc_orders'],
          ),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc_orders',
            domainId: 'dom_sales',
            code: 'orders',
            name: 'Commandes',
            systemIds: const ['svc_orders'],
            capabilityIds: const ['ecap_orders'],
          ),
          BoundedContext(
            id: 'bc_billing',
            domainId: 'dom_sales',
            code: 'billing',
            name: 'Facturation',
          ),
        ],
        contextMapRelations: [
          ContextMapRelation(
            id: 'rel_1',
            upstreamContextId: 'bc_orders',
            downstreamContextId: 'bc_billing',
            relationType: DddRelationType.customerSupplier,
          ),
        ],
        c4Architecture: C4ArchitectureSpec(
          containers: const [
            C4ContainerNode(
              id: 'c4_orders_api',
              boundedContextId: 'bc_orders',
              name: 'Container Orders API',
              technology: 'NestJS',
              kind: C4ContainerKind.apiService,
            ),
          ],
        ),
      );

      final ai = _CapturingAiService();
      final controller = SpecForgeController(
        store: _MemProjectStore(tempDir),
        domainCatalogStore: _MemDomainStore(catalog, tempDir),
        glossaryStore: _MemGlossaryStore(tempDir),
        modelDictionaryStore: _MemModelDictStore(tempDir),
        enterpriseRateCardStore: _MemRateCardStore(tempDir),
        adrCatalogStore: _MemAdrStore(tempDir),
        aiService: ai,
      );
      await controller.initialize();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ArchitectureContextMapView(
              controller: controller,
              initialStage: ContextMapWizardStage.capabilityMap,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Étape 1 : clique directement sur la carte capability (ajoute puis retire puis rajoute).
      final capCard = find.byKey(const ValueKey('enterprise-cap-ecap_orders'));
      await tester.tap(capCard);
      await tester.pumpAndSettle();
      expect(find.text('Focus IA (1)'), findsOneWidget);
      await tester.tap(capCard);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-chat-focus-bar')),
        findsNothing,
      );
      await tester.tap(capCard);
      await tester.pumpAndSettle();
      expect(find.text('Focus IA (1)'), findsOneWidget);

      // Étape 2 : clique directement sur la carte Bounded Context bc_orders.
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-boundedContexts')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bc-list-item-bc_orders')));
      await tester.pumpAndSettle();
      expect(find.text('Focus IA (2)'), findsOneWidget);

      // Étape 3 : clique directement sur la carte relation DDD rel_1.
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-contextMap')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('ddd-relation-rel_1')));
      await tester.pumpAndSettle();
      expect(find.text('Focus IA (3)'), findsOneWidget);

      // Étape 4 : clique directement sur la carte applicatif svc_orders.
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-applications')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('app-mapping-card-svc_orders')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Focus IA (4)'), findsOneWidget);

      // Étape 5 : clique directement sur la carte conteneur C4 c4_orders_api.
      await tester.tap(
        find.byKey(const ValueKey('context-map-step-tile-c4Model')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('c4-container-c4_orders_api')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Focus IA (5)'), findsOneWidget);

      // Envoie un prompt via une action rapide : les 5 éléments sont injectés.
      await tester.tap(find.byKey(const ValueKey('cm-qa-c4-coherence')));
      await tester.pumpAndSettle();

      expect(ai.prompts, hasLength(1));
      final sentPrompt = ai.prompts.single;
      expect(
        sentPrompt,
        contains(
          '=== FOCUS PRIORITAIRE (SCOPE SÉLECTIONNÉ PAR L’UTILISATEUR — 5 élément(s)) ===',
        ),
      );
      expect(sentPrompt, contains('ecap_orders'));
      expect(sentPrompt, contains('bc_orders'));
      expect(sentPrompt, contains('rel_1'));
      expect(sentPrompt, contains('svc_orders'));
      expect(sentPrompt, contains('c4_orders_api'));

      final launcher = find.byType(WorkshopCollabLauncherBar);
      final target = tester.widget<WorkshopCollabLauncherBar>(launcher).config.target;
      final preview = target.contextInspectionBuilder()!.preview.prompt;
      final focusHeading = RegExp(r'5 élément\(s\)\) ===');
      expect(preview, contains(focusHeading));
      expect(target.scopeKey, contains(':focus:'));
      expect(target.scopeKey, contains('capability%3Aecap_orders'));

      // Retire une puce depuis le bandeau du chat.
      final capChip = tester.widget<InputChip>(
        find.byKey(
          const ValueKey('context-map-chat-focus-chip-capability:ecap_orders'),
        ),
      );
      capChip.onDeleted!();
      await tester.pumpAndSettle();
      expect(find.text('Focus IA (4)'), findsOneWidget);

      // Retire tout en 1 clic.
      await tester.tap(
        find.byKey(const ValueKey('context-map-chat-focus-clear')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('context-map-chat-focus-bar')),
        findsNothing,
      );
      expect(
        tester.widget<WorkshopCollabLauncherBar>(launcher).config.target.scopeKey,
        isNot(contains(':focus:')),
      );
    },
  );
}
