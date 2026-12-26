import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/ai/spec_ai_service.dart';
import 'package:super_spec_forge/ai/systems_services_ai.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/company_glossary.dart';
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
import 'package:super_spec_forge/widgets/design/systems_services_view.dart';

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
    const payload =
        '{"message":"Analyse terminée.","askUser":null,"specPatch":null}';
    yield const GeminiStreamEvent(
      deltaText: payload,
      accumulatedText: payload,
      isDone: true,
      usedContextCache: false,
    );
  }
}

DomainCatalog _buildTwoDomainsCatalog() {
  const domClients = FunctionalDomain(
    id: 'dom_clients',
    domainCode: 'clients',
    name: 'Référentiel Clients',
  );
  const domSocle = FunctionalDomain(
    id: 'dom_socle',
    domainCode: 'socle',
    name: 'Socle Technique',
  );
  return DomainCatalog(
    domains: const [domClients, domSocle],
    microservices: const [
      Microservice(
        id: 'svc_rcu',
        domainId: 'dom_clients',
        serviceCode: 'api-rest-rcu',
        name: 'API REST RCU v2',
        kind: DomainSystemKind.microservice,
      ),
      Microservice(
        id: 'svc_cli',
        domainId: 'dom_clients',
        serviceCode: 'cli-batch-rcu',
        name: 'CLI Batch RCU v2',
        kind: DomainSystemKind.worker,
      ),
      Microservice(
        id: 'svc_pubsub',
        domainId: 'dom_socle',
        serviceCode: 'google-pub-sub',
        name: 'Google Pub/Sub',
        kind: DomainSystemKind.externalApp,
        vendor: 'Google Cloud Platform',
      ),
    ],
  );
}

void main() {
  test(
    'SystemsServicesAiAgent : buildTurnPrompt injecte le focus multi-applicatifs et applyPatch supporte Tous les domaines',
    () {
      final catalog = _buildTwoDomainsCatalog();

      final prompt = SystemsServicesAiAgent.buildTurnPrompt(
        domain: null,
        catalog: catalog,
        focusedServiceIds: const ['svc_rcu', 'svc_pubsub'],
        history: const [],
        userInput: 'Reclassifie Pub/Sub en messaging et décris RCU',
        questioningLevel: VibeQuestioningLevel.none,
        afterAskUserReply: false,
      );

      expect(
        prompt,
        contains('PORTÉE : TOUS LES DOMAINES APPLICATIFS DU WORKSPACE'),
      );
      expect(
        prompt,
        contains(
          'FOCUS PRIORITAIRE (SCOPE MULTI-APPLICATIFS SÉLECTIONNÉS PAR L’UTILISATEUR — 2 applicatif(s))',
        ),
      );
      expect(prompt, contains('API REST RCU v2'));
      expect(prompt, contains('Google Pub/Sub'));

      final applied = SystemsServicesAiAgent.applyPatch(
        catalog,
        domainId: SystemsServicesAiAgent.allDomainsScopeId,
        patch: const {
          'systems': [
            {
              'id': 'svc_pubsub',
              'kind': 'messaging',
              'description': 'Bus asynchrone GCP.',
            },
            {
              'domainId': 'socle',
              'serviceCode': 'google-cloud-storage',
              'name': 'Google Cloud Storage',
              'kind': 'dataStore',
              'vendor': 'Google Cloud Platform',
            },
          ],
        },
      );

      expect(applied.updatedCount, 1);
      expect(applied.addedCount, 1);
      final pubsub = applied.catalog.microservices.firstWhere(
        (s) => s.id == 'svc_pubsub',
      );
      expect(pubsub.domainId, 'dom_socle');
      expect(pubsub.kind, DomainSystemKind.messaging);
      final gcs = applied.catalog.microservices.firstWhere(
        (s) => s.serviceCode == 'google-cloud-storage',
      );
      expect(gcs.domainId, 'dom_socle');
      expect(gcs.kind, DomainSystemKind.dataStore);
    },
  );

  testWidgets(
    'SystemsServicesView : mode Tous les domaines + focus multi-applicatifs visible, supprimable et injecté au chat IA',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final tempDir = Directory.systemTemp.createTempSync('sys_focus_test_');
      addTearDown(() => tempDir.deleteSync(recursive: true));

      final ai = _CapturingAiService();
      final catalog = _buildTwoDomainsCatalog();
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
            body: SystemsServicesView(
              controller: controller,
              initialDomainId: 'dom_clients',
              onBack: () {},
              onManageDomains: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Au départ, seul le domaine Clients est affiché (Pub/Sub absent).
      expect(
        find.byKey(const ValueKey('systems-services-card-svc_rcu')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('systems-services-card-svc_pubsub')),
        findsNothing,
      );

      // Bascule en mode « Tous les domaines ».
      await tester.tap(
        find.byKey(const ValueKey('systems-services-all-domains-toggle')),
      );
      await tester.pumpAndSettle();

      // Les applicatifs de tous les domaines sont visibles avec leur badge domaine.
      expect(
        find.byKey(const ValueKey('systems-services-card-svc_rcu')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('systems-services-card-svc_pubsub')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('systems-services-domain-badge-svc_pubsub')),
        findsOneWidget,
      );

      // Sélectionne 2 applicatifs de 2 domaines différents dans le focus IA.
      await tester.tap(
        find.byKey(const ValueKey('systems-services-focus-btn-svc_rcu')),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('systems-services-focus-btn-svc_pubsub')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('systems-services-chat-focus-bar')),
        findsOneWidget,
      );
      expect(find.text('Focus IA (2)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('systems-services-chat-focus-chip-svc_rcu')),
        findsOneWidget,
      );
      expect(
        find.byKey(
          const ValueKey('systems-services-chat-focus-chip-svc_pubsub'),
        ),
        findsOneWidget,
      );

      // Déclenche une action rapide : le prompt reçu par l'IA inclut le focus prioritaire.
      await tester.tap(find.byKey(const ValueKey('ss-qa-discover')));
      await tester.pumpAndSettle();

      expect(ai.prompts, hasLength(1));
      expect(ai.prompts.single, contains('FOCUS PRIORITAIRE'));
      expect(ai.prompts.single, contains('API REST RCU v2'));
      expect(ai.prompts.single, contains('Google Pub/Sub'));

      // Supprime une puce depuis le bandeau du chat.
      final rcuChip = tester.widget<InputChip>(
        find.byKey(const ValueKey('systems-services-chat-focus-chip-svc_rcu')),
      );
      rcuChip.onDeleted!();
      await tester.pumpAndSettle();

      expect(find.text('Focus IA (1)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('systems-services-chat-focus-chip-svc_rcu')),
        findsNothing,
      );

      // Clic sur « Tout retirer » : le bandeau disparaît.
      await tester.tap(
        find.byKey(const ValueKey('systems-services-chat-focus-clear')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('systems-services-chat-focus-bar')),
        findsNothing,
      );
    },
  );
}
