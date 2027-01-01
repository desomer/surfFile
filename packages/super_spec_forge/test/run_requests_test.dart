import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/ai/design_architecture_tools.dart';
import 'package:super_spec_forge/ai/run_requests_ai.dart';
import 'package:super_spec_forge/ai/run_requests_tools.dart';
import 'package:super_spec_forge/ai/spec_ai_service.dart';
import 'package:super_spec_forge/ai/spec_app_tools.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/company_glossary.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/enterprise_rate_card.dart';
import 'package:super_spec_forge/models/run/run_recurring_task.dart';
import 'package:super_spec_forge/models/run/run_request.dart';
import 'package:super_spec_forge/models/spec_forge_stage.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/services/adr_catalog_store.dart';
import 'package:super_spec_forge/services/company_glossary_store.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/enterprise_rate_card_store.dart';
import 'package:super_spec_forge/services/exporters/run_request_exporter.dart';
import 'package:super_spec_forge/services/model_dictionary_store.dart';
import 'package:super_spec_forge/services/run_catalog_store.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/build/build_links_view.dart';
import 'package:super_spec_forge/widgets/run/run_links_view.dart';
import 'package:super_spec_forge/widgets/run/run_request_editor_view.dart';
import 'package:super_spec_forge/widgets/run/run_requests_view.dart';
import 'package:super_spec_forge/widgets/spec_forge_shell.dart';

import 'classic_menu.dart';

class _FakeRunRequestsAiService implements SpecAiService {
  String? lastPrompt;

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
    lastPrompt = prompt;
    final payload = jsonEncode(<String, Object?>{
      'message':
          'Demande AI Initiative qualifiée avec impact Business High, Technique Medium, complexité medium et risque high.',
      'askUser': null,
      'specPatch': <String, Object?>{
        'requests': [
          <String, Object?>{
            'title': 'Agent IA de corrélation des alertes APM',
            'description':
                'Regrouper automatiquement les alertes redondantes et proposer le diagnostic initial.',
            'type': 'aiInitiative',
            'status': 'qualified',
            'impact': <String, Object?>{
              'business': 'High',
              'technical': 'Medium',
            },
            'complexity': 'medium',
            'risk': 'high',
            'requester': 'Équipe SRE',
            'ownerRole': 'AI / SRE',
            'acceptanceCriteria': 'Réduction de 40 % du bruit d’alerte.',
            'triageNotes': 'Garde-fou validation humaine obligatoire.',
            'tags': ['ia', 'apm', 'triage'],
            'scope': <String, Object?>{
              'level': 'domain',
              'domainIds': ['payments'],
              'itLayers': ['observability', 'backend'],
              'scopeNotes': 'Cluster production',
            },
            'links': <String, Object?>{
              'runTaskIds': ['RUN-001'],
              'adrIds': ['ADR-0001'],
              'externalRef': 'AI-204',
            },
          },
        ],
      },
    });
    return Stream<GeminiStreamEvent>.value(
      GeminiStreamEvent(
        deltaText: payload,
        accumulatedText: payload,
        isDone: true,
        usedContextCache: false,
      ),
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_run_requests_store'));

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => null;
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_run_requests_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_run_requests_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_run_requests_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_run_requests_store'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore(this._catalog)
    : super(Directory('memory_run_requests_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryRunCatalogStore extends RunCatalogStore {
  _MemoryRunCatalogStore() : super(Directory('memory_run_requests_store'));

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

SpecForgeController _buildController(
  Directory root, {
  SpecAiService? aiService,
  RunCatalogStore? runCatalogStore,
}) => SpecForgeController(
  store: SpecProjectStore(root),
  glossaryStore: CompanyGlossaryStore(root),
  modelDictionaryStore: ModelDictionaryStore(root),
  domainCatalogStore: DomainCatalogStore(root),
  enterpriseRateCardStore: EnterpriseRateCardStore(root),
  adrCatalogStore: AdrCatalogStore(root),
  runCatalogStore: runCatalogStore ?? RunCatalogStore(root),
  aiService: aiService,
);

DomainCatalog _sampleDomainCatalog() => DomainCatalog(
  domains: <FunctionalDomain>[
    FunctionalDomain(
      id: 'dom_pay',
      domainCode: 'payments',
      name: 'Paiement',
    ),
  ],
  environments: <LogicalEnvironment>[
    LogicalEnvironment(
      id: 'env_prod',
      domainId: 'dom_pay',
      environmentCode: 'prod',
      name: 'Production',
    ),
  ],
  microservices: <Microservice>[
    Microservice(
      id: 'svc_chk',
      domainId: 'dom_pay',
      serviceCode: 'checkout-api',
      name: 'Checkout API',
    ),
  ],
);

void main() {
  group('RunRequest model & RunCatalog', () {
    test('couvre les 7 types, les échelles impact/complexity/risk et le JSON', () {
      expect(RunRequestType.values.map((t) => t.label).toList(), <String>[
        'Incident',
        'Defect',
        'Product Enhancement',
        'Technical Enhancement',
        'Technical Debt',
        'Architecture',
        'AI Initiative',
      ]);
      expect(RunImpactLevel.values.length, 4);
      expect(RunRequestLevel.values.length, 3);
      expect(RunRequestStatus.values.length, 7);

      expect(RunRequestType.fromJson('AI Initiative'), RunRequestType.aiInitiative);
      expect(RunRequestType.fromJson('technical_debt'), RunRequestType.technicalDebt);
      expect(RunImpactLevel.fromJson('High'), RunImpactLevel.high);
      expect(RunImpactLevel.fromJson('Critical'), RunImpactLevel.critical);
      expect(RunRequestLevel.fromJson('low'), RunRequestLevel.low);
      expect(RunRequestStatus.fromJson('in_progress'), RunRequestStatus.inProgress);

      final incident = RunRequest(
        id: 'req_1',
        code: 'REQ-001',
        title: 'Panne paiement 3DS',
        description: 'Erreurs 504 en pic de charge.',
        type: RunRequestType.incident,
        status: RunRequestStatus.triage,
        impact: const RunRequestImpact(
          business: RunImpactLevel.critical,
          technical: RunImpactLevel.high,
        ),
        complexity: RunRequestLevel.low,
        risk: RunRequestLevel.high,
        requester: 'Support',
        ownerRole: 'SRE',
        tags: const <String>['3ds', 'prod'],
        scope: RunTaskScope(
          level: RunTaskScopeLevel.service,
          domainIds: const <String>['dom_pay'],
          environmentIds: const <String>['env_prod'],
          serviceIds: const <String>['svc_chk'],
          itLayers: const <ItScopeLayer>[ItScopeLayer.backend],
        ),
        links: RunRequestLinks(
          runTaskIds: const <String>['task_1'],
          adrIds: const <String>['adr_1'],
          externalRef: 'INC-42',
        ),
      );
      incident.validate();

      final restored = RunRequest.fromJson(incident.toJson());
      expect(restored, equals(incident));
      expect(restored.impact.maxLevel, RunImpactLevel.critical);

      final lowDebt = RunRequest(
        id: 'req_2',
        code: 'REQ-002',
        title: 'Nettoyage logs',
        type: RunRequestType.technicalDebt,
        impact: const RunRequestImpact(
          business: RunImpactLevel.low,
          technical: RunImpactLevel.low,
        ),
        complexity: RunRequestLevel.high,
        risk: RunRequestLevel.low,
      );
      expect(incident.priorityScore, greaterThan(lowDebt.priorityScore));
    });

    test('RunCatalog préserve tasks et requests mutuellement', () {
      final task = RunRecurringTask(
        id: 'task_1',
        code: 'RUN-001',
        title: 'Check sauvegardes',
      );
      final req = RunRequest(
        id: 'req_1',
        code: 'REQ-001',
        title: 'Migration bus',
        type: RunRequestType.architecture,
      );

      var catalog = RunCatalog.empty.upsertTask(task).upsertRequest(req);
      expect(catalog.tasks, hasLength(1));
      expect(catalog.requests, hasLength(1));
      expect(catalog.nextRequestCode(), 'REQ-002');
      expect(catalog.openRequestsCount, 1);

      // Mutation sur task ne doit pas perdre requests
      catalog = catalog.upsertTask(task.copyWith(title: 'Check sauvegardes v2'));
      expect(catalog.requests, hasLength(1));

      // Suppression de task ne doit pas perdre requests
      catalog = catalog.deleteTask('task_1');
      expect(catalog.tasks, isEmpty);
      expect(catalog.requests, hasLength(1));

      // Suppression de request
      catalog = catalog.deleteRequest('req_1');
      expect(catalog.isEmpty, isTrue);
    });
  });

  group('RunCatalogStore & RunRequestExporter', () {
    test('persiste requests + tasks + requests_chat.json atomiquement', () async {
      final tmp = await Directory.systemTemp.createTemp('run_req_store_');
      addTearDown(() => tmp.delete(recursive: true));

      final store = RunCatalogStore(tmp);
      final task = RunRecurringTask(
        id: 'task_1',
        code: 'RUN-001',
        title: 'Audit TLS',
      );
      final req1 = RunRequest(
        id: 'req_1',
        code: 'REQ-001',
        title: 'Latence API checkout',
        type: RunRequestType.incident,
        impact: const RunRequestImpact(
          business: RunImpactLevel.high,
          technical: RunImpactLevel.medium,
        ),
        complexity: RunRequestLevel.low,
        risk: RunRequestLevel.high,
      );
      final req2 = RunRequest(
        id: 'req_2',
        code: 'REQ-002',
        title: 'Copilote triage IA',
        type: RunRequestType.aiInitiative,
        status: RunRequestStatus.resolved,
      );

      final catalog = RunCatalog(tasks: [task], requests: [req1, req2]);
      await store.saveCatalog(catalog);
      await store.saveRequestsChatMessages(<SpecChatMessage>[
        SpecChatMessage(id: 'm1', isUser: true, text: 'Qualifie ce ticket'),
      ]);

      expect(store.requestsDirectory.existsSync(), isTrue);
      expect(store.requestsOrderFile.existsSync(), isTrue);
      expect(store.requestsChatFile.existsSync(), isTrue);

      final loaded = await store.loadCatalog();
      expect(loaded.tasks.map((t) => t.id), ['task_1']);
      expect(loaded.requests.map((r) => r.id), ['req_1', 'req_2']);
      expect(loaded.openRequestsCount, 1);

      final chat = await store.loadRequestsChatMessages();
      expect(chat, hasLength(1));
      expect(chat.first.text, 'Qualifie ce ticket');
    });

    test('exporte YAML fidèle et Markdown documenté', () {
      final req = RunRequest(
        id: 'req_1',
        code: 'REQ-001',
        title: 'Optimisation requêtes facturation',
        type: RunRequestType.technicalEnhancement,
        status: RunRequestStatus.qualified,
        impact: const RunRequestImpact(
          business: RunImpactLevel.high,
          technical: RunImpactLevel.medium,
        ),
        complexity: RunRequestLevel.medium,
        risk: RunRequestLevel.low,
        scope: RunTaskScope(
          level: RunTaskScopeLevel.domain,
          domainIds: const <String>['dom_pay'],
          itLayers: const <ItScopeLayer>[ItScopeLayer.database],
        ),
      );

      final yaml = RunRequestExporter.toYaml(
        req,
        domainCatalog: _sampleDomainCatalog(),
      );
      expect(yaml, contains('type: Technical Enhancement'));
      expect(yaml, contains('impact:\n    business: High\n    technical: Medium'));
      expect(yaml, contains('complexity: medium'));
      expect(yaml, contains('risk: low'));
      expect(yaml, contains('payments · Paiement'));

      final md = RunRequestExporter.toMarkdown(
        req,
        domainCatalog: _sampleDomainCatalog(),
      );
      expect(md, contains('# REQ-001 · Optimisation requêtes facturation'));
      expect(md, contains('```yaml'));
    });
  });

  group('RunRequestsAiAgent, outils IA et passerelles SpecForgeController', () {
    test('applyPatch résout domaines/tâches/ADR et outils IA filtrent', () {
      final domainCatalog = _sampleDomainCatalog();
      final adrCatalog = AdrCatalog(
        records: <ArchitectureDecisionRecord>[
          ArchitectureDecisionRecord(
            id: 'adr_1',
            number: 1,
            title: 'Pattern Outbox',
          ),
        ],
      );
      final initial = RunCatalog(
        tasks: <RunRecurringTask>[
          RunRecurringTask(
            id: 'task_1',
            code: 'RUN-001',
            title: 'Supervision API',
          ),
        ],
      );

      final applied = RunRequestsAiAgent.applyPatch(
        initial,
        domainCatalog: domainCatalog,
        adrCatalog: adrCatalog,
        patch: <String, Object?>{
          'requests': [
            <String, Object?>{
              'title': 'Incident timeout checkout',
              'type': 'Incident',
              'status': 'triage',
              'impact': <String, Object?>{
                'business': 'Critical',
                'technical': 'High',
              },
              'complexity': 'medium',
              'risk': 'high',
              'scope': <String, Object?>{
                'level': 'service',
                'domainIds': ['payments'],
                'serviceIds': ['checkout-api'],
              },
              'links': <String, Object?>{
                'runTaskIds': ['RUN-001'],
                'adrIds': ['ADR-0001'],
              },
            },
          ],
        },
      );

      expect(applied.addedCount, 1);
      expect(applied.catalog.tasks, hasLength(1));
      final created = applied.catalog.requests.single;
      expect(created.code, 'REQ-001');
      expect(created.type, RunRequestType.incident);
      expect(created.impact.business, RunImpactLevel.critical);
      expect(created.scope.domainIds, ['dom_pay']);
      expect(created.scope.serviceIds, ['svc_chk']);
      expect(created.links.runTaskIds, ['task_1']);
      expect(created.links.adrIds, ['adr_1']);

      final listRes = DesignArchitectureToolExecutor.executeListRunRequests(
        call: VibeToolCall(
          id: 'c1',
          name: 'list_run_requests',
          arguments: const <String, Object?>{
            'type': 'incident',
            'businessImpact': 'critical',
          },
        ),
        runCatalog: applied.catalog,
        domainCatalog: domainCatalog,
      );
      expect(listRes.isError, isFalse);
      expect(listRes.data['matchedCount'], 1);

      final inspectRes = DesignArchitectureToolExecutor.executeInspectRunRequest(
        call: VibeToolCall(
          id: 'c2',
          name: 'inspect_run_request',
          arguments: const <String, Object?>{'idOrCode': 'REQ-001'},
        ),
        runCatalog: applied.catalog,
        domainCatalog: domainCatalog,
        adrCatalog: adrCatalog,
      );
      expect(inspectRes.isError, isFalse);
      final resolvedLinks = inspectRes.data['resolvedLinks'] as Map;
      expect((resolvedLinks['runTasks'] as List), hasLength(1));
      expect((resolvedLinks['adrs'] as List), hasLength(1));
    });

    test('passerelles Spec/ADR et chat IA Demandes fonctionnent', () async {
      final tmp = await Directory.systemTemp.createTemp('run_req_ctrl_');
      addTearDown(() => tmp.delete(recursive: true));

      final fakeAi = _FakeRunRequestsAiService();
      final controller = _buildController(tmp, aiService: fakeAi);
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);
      await controller.updateDomainCatalog(_sampleDomainCatalog());
      await controller.upsertRunTask(
        RunRecurringTask(id: 'task_1', code: 'RUN-001', title: 'Watch APM'),
      );
      await controller.upsertAdr(
        ArchitectureDecisionRecord(
          id: 'adr_1',
          number: 1,
          title: 'Observabilité OpenTelemetry',
        ),
      );

      // Chat IA crée et qualifie une demande
      await controller.sendRunRequestsMessage(
        'Crée une AI Initiative pour corréler nos alertes APM.',
      );
      expect(controller.runCatalog.requests, hasLength(1));
      final aiReq = controller.runCatalog.requests.single;
      expect(aiReq.type, RunRequestType.aiInitiative);
      expect(aiReq.impact.business, RunImpactLevel.high);
      expect(aiReq.impact.technical, RunImpactLevel.medium);
      expect(aiReq.links.runTaskIds, ['task_1']);
      expect(aiReq.links.adrIds, ['adr_1']);
      expect(controller.runRequestsChatMessages.length, 2);

      // Promotion vers ADR Design
      final adr = await controller.promoteRunRequestToAdr(aiReq.id);
      expect(adr, isNotNull);
      expect(
        controller.runCatalog.requestById(aiReq.id)!.links.adrIds,
        contains(adr!.id),
      );

      // Promotion vers Projet Spec puis Initiative Spec
      final proj = await controller.promoteRunRequestToProject(aiReq.id);
      expect(proj, isNotNull);
      expect(
        controller.runCatalog.requestById(aiReq.id)!.links.projectId,
        proj!.id,
      );

      final init = await controller.promoteRunRequestToInitiative(aiReq.id);
      expect(init, isNotNull);
      expect(
        controller.runCatalog.requestById(aiReq.id)!.links.initiativeId,
        init!.id,
      );
    });
  });

  group('Widgets RunLinksView & RunRequestsView', () {
    testWidgets('RunLinksView affiche la carte Demandes & Triage Run', (
      tester,
    ) async {
      String? tappedId;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: RunLinksView(
              requestsCount: 5,
              openRequestsCount: 3,
              recurringTasksCount: 2,
              onLinkTap: (item) => tappedId = item.id,
            ),
          ),
        ),
      );

      expect(find.text(RunLinksView.requestsLabel), findsOneWidget);
      expect(find.textContaining('3 ouverte(s) / 5'), findsOneWidget);
      await tester.tap(find.text(RunLinksView.requestsLabel));
      await tester.pump();
      expect(tappedId, 'run_requests');
    });

    testWidgets(
      'BuildLinksView affiche l’en-tête et la tuile Backlog de build au-dessus d’Atelier Build',
      (tester) async {
        String? tappedId;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: BuildLinksView(
                techStacksCount: 4,
                domainsCount: 1,
                requestsCount: 6,
                openRequestsCount: 5,
                onLinkTap: (item) => tappedId = item.id,
              ),
            ),
          ),
        );

        final backlogHeader = find.byKey(
          const ValueKey('build-section-header-build_backlog_management'),
        );
        final workspaceHeader = find.byKey(
          const ValueKey('build-section-header-build_workspace'),
        );
        expect(backlogHeader, findsOneWidget);
        expect(workspaceHeader, findsOneWidget);
        expect(
          find.text(BuildLinksView.buildBacklogSectionTitle),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(backlogHeader).dy,
          lessThan(tester.getTopLeft(workspaceHeader).dy),
        );
        expect(find.text(BuildLinksView.buildBacklogLabel), findsOneWidget);
        expect(find.textContaining('5 ouverte(s) / 6'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('build-link-build_backlog')));
        await tester.pump();
        expect(tappedId, 'build_backlog');
      },
    );

    test(
      'persistance disque séparée : Run (<workspace>/run/) et Build (<workspace>/build_backlog/) sont totalement indépendants',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'spec_forge_run_vs_build_backlog_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final controller1 = SpecForgeController(
          store: SpecProjectStore(tempDir),
          aiService: _FakeRunRequestsAiService(),
        );
        addTearDown(controller1.dispose);
        await controller1.initialize(restoreLastProject: false);

        final runItem = await controller1.upsertRunRequest(
          RunRequest(
            id: 'req_run_only',
            code: '',
            title: 'Incident production API Paiement',
            type: RunRequestType.incident,
          ),
          scope: RequestsBacklogScope.run,
        );
        final buildItem = await controller1.upsertRunRequest(
          RunRequest(
            id: 'req_build_only',
            code: '',
            title: 'Générer le module Hexagonal Facturation',
            type: RunRequestType.productEnhancement,
          ),
          scope: RequestsBacklogScope.build,
        );
        await controller1.sendRunRequestsMessage(
          'Message chat Build uniquement',
          scope: RequestsBacklogScope.build,
        );

        expect(controller1.runCatalog.requests.map((r) => r.id), ['req_run_only']);
        expect(
          controller1.buildBacklogCatalog.requests.map((r) => r.id),
          contains('req_build_only'),
        );
        expect(controller1.runRequestsChatMessages, isEmpty);
        expect(controller1.buildBacklogChatMessages, isNotEmpty);

        // Vérifie la séparation physique des dossiers sur disque
        expect(
          Directory('${tempDir.path}${Platform.pathSeparator}run${Platform.pathSeparator}requests')
              .existsSync(),
          isTrue,
        );
        expect(
          Directory('${tempDir.path}${Platform.pathSeparator}build_backlog${Platform.pathSeparator}requests')
              .existsSync(),
          isTrue,
        );
        expect(
          File('${tempDir.path}${Platform.pathSeparator}build_backlog${Platform.pathSeparator}requests_chat.json')
              .existsSync(),
          isTrue,
        );
        expect(
          File('${tempDir.path}${Platform.pathSeparator}run${Platform.pathSeparator}requests_chat.json')
              .existsSync(),
          isFalse,
        );

        // Recharge depuis disque dans un nouveau contrôleur
        final controller2 = SpecForgeController(
          store: SpecProjectStore(tempDir),
          aiService: _FakeRunRequestsAiService(),
        );
        addTearDown(controller2.dispose);
        await controller2.initialize(restoreLastProject: false);

        expect(controller2.runCatalog.requestById(runItem.id)?.title, runItem.title);
        expect(controller2.runCatalog.requestById(buildItem.id), isNull);
        expect(
          controller2.buildBacklogCatalog.requestById(buildItem.id)?.title,
          buildItem.title,
        );
        expect(controller2.buildBacklogCatalog.requestById(runItem.id), isNull);
        expect(controller2.runRequestsChatMessages, isEmpty);
        expect(controller2.buildBacklogChatMessages, isNotEmpty);
      },
    );

    testWidgets(
      'SpecForgeShell sépare le Backlog de build et le backlog Run dans l’interface',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_run_ui',
            code: '',
            title: 'Ticket uniquement Run',
            type: RunRequestType.incident,
          ),
          scope: RequestsBacklogScope.run,
        );
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_build_ui',
            code: '',
            title: 'Story uniquement Build',
            type: RunRequestType.productEnhancement,
          ),
          scope: RequestsBacklogScope.build,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgeShell(menuModeController: classicMenu(), controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Build'),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-build-menu-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('build-link-build_backlog')),
          findsOneWidget,
        );
        expect(find.textContaining('1 ouverte(s) / 1'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('build-link-build_backlog')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-build-backlog-view')),
          findsOneWidget,
        );
        expect(find.byType(RunRequestsView), findsOneWidget);
        expect(
          find.text('Build › ${BuildLinksView.buildBacklogLabel}'),
          findsOneWidget,
        );
        expect(find.text(BuildLinksView.buildBacklogLabel), findsOneWidget);
        expect(find.text('Story uniquement Build'), findsWidgets);
        expect(find.text('Ticket uniquement Run'), findsNothing);

        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-build-menu-view')),
          findsOneWidget,
        );

        // Vérifie côté Run que seule la demande Run est affichée
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Run'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('run-link-run_requests')));
        await tester.pumpAndSettle();
        expect(find.text('Ticket uniquement Run'), findsWidgets);
        expect(find.text('Story uniquement Build'), findsNothing);
      },
    );

    testWidgets(
      'RunRequestsView (Backlog de build & Run) redimensionne le chat et la liste maître via SpecSplitHandle en 1920px',
      (tester) async {
        tester.view.physicalSize = const Size(1920, 1080);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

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

        final chatContainerFinder = find.byKey(
          const ValueKey('run-requests-chat-container'),
        );
        final chatHandleFinder = find.byKey(
          const ValueKey('run-requests-chat-split-handle'),
        );
        expect(chatContainerFinder, findsOneWidget);
        expect(chatHandleFinder, findsOneWidget);
        expect(find.textContaining('architecture hexagonale'), findsOneWidget);
        expect(find.textContaining('pipelines de build'), findsOneWidget);
        expect(find.textContaining('incident de production'), findsNothing);
        expect(find.textContaining('tickets support'), findsNothing);

        // 1. Élargissement du chat vers la droite (au-delà de l'ancien plafond 440px)
        final initialChatWidth = tester.getSize(chatContainerFinder).width;
        await tester.drag(chatHandleFinder, const Offset(200, 0));
        await tester.pumpAndSettle();
        final widenedChatWidth = tester.getSize(chatContainerFinder).width;
        expect(widenedChatWidth, greaterThan(initialChatWidth + 150));

        // 2. Réduction du chat vers la gauche
        await tester.drag(chatHandleFinder, const Offset(-320, 0));
        await tester.pumpAndSettle();
        final narrowedChatWidth = tester.getSize(chatContainerFinder).width;
        expect(narrowedChatWidth, lessThan(widenedChatWidth - 250));

        // 3. Double-clic réinitialise la proportion par défaut
        await tester.tap(chatHandleFinder);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(chatHandleFinder);
        await tester.pumpAndSettle();
        expect(
          tester.getSize(chatContainerFinder).width,
          closeTo(initialChatWidth, 1.0),
        );

        // 4. Avec des demandes, le split Liste & Fiche fonctionne également sans plafond à 520px
        await controller.seedDefaultRunRequests(
          scope: RequestsBacklogScope.build,
        );
        await tester.pumpAndSettle();

        final masterContainerFinder = find.byKey(
          const ValueKey('run-requests-master-container'),
        );
        final masterHandleFinder = find.byKey(
          const ValueKey('run-requests-master-split-handle'),
        );
        expect(masterContainerFinder, findsOneWidget);
        expect(masterHandleFinder, findsOneWidget);

        final initialMasterWidth = tester.getSize(masterContainerFinder).width;
        await tester.drag(masterHandleFinder, const Offset(260, 0));
        await tester.pumpAndSettle();
        final widenedMasterWidth = tester.getSize(masterContainerFinder).width;
        expect(widenedMasterWidth, greaterThan(initialMasterWidth + 200));
        expect(widenedMasterWidth, greaterThan(520.0));
      },
    );

    testWidgets(
      'RunRequestsView rend la description, les critères et les notes de triage en Markdown',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_md_1',
            code: 'REQ-001',
            title: 'Consolidation budgétaire',
            description:
                '### Contexte & Objectif\n- **Consolidation** via `ForecastBudget`',
            acceptanceCriteria: '1. **Visibilité** : le bouton `Consolider` est actif.',
            triageNotes: '**Arbitrage** : verrou `TreatmentExecution`.',
            type: RunRequestType.productEnhancement,
          ),
          scope: RequestsBacklogScope.build,
        );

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

        expect(
          find.byKey(const ValueKey('run-request-description-markdown')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('run-request-acceptance-markdown')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('run-request-triage-markdown')),
          findsOneWidget,
        );
        expect(find.textContaining('Contexte & Objectif'), findsOneWidget);
        expect(find.textContaining('ForecastBudget'), findsOneWidget);
        // Les marqueurs Markdown bruts ne doivent plus apparaître tels quels
        expect(find.textContaining('### Contexte'), findsNothing);
        expect(find.textContaining('**Consolidation**'), findsNothing);
        expect(find.textContaining('`ForecastBudget`'), findsNothing);
      },
    );

    testWidgets(
      'Bouton Modifier ouvre la page dédiée RunRequestEditorView avec studio Markdown Split, toolbar, tags et sauvegarde',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_editor_page',
            code: 'REQ-001',
            title: 'Consolidation budgétaire',
            description: '### Contexte\nTexte initial.',
            type: RunRequestType.productEnhancement,
          ),
          scope: RequestsBacklogScope.build,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgeShell(menuModeController: classicMenu(), controller: controller),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Build'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('build-link-build_backlog')));
        await tester.pumpAndSettle();

        // Clique sur le bouton Modifier -> ouvre une vraie page (pas un AlertDialog)
        await tester.tap(find.byKey(const ValueKey('run-request-edit-button')));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(
          find.byKey(const ValueKey('run-request-editor-page')),
          findsOneWidget,
        );
        expect(
          find.text('Build › Backlog de build › REQ-001 · Édition'),
          findsOneWidget,
        );
        // Mode Split actif par défaut : saisie + preview simultanés
        expect(
          find.byKey(const ValueKey('request-editor-md-input-description')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('request-editor-md-preview-description')),
          findsOneWidget,
        );

        // Vérifie que les boutons de la barre Markdown sont compacts et alignés sur la même ligne
        final h2Finder = find.byKey(const ValueKey('md-tool-h2'));
        final boldFinder = find.byKey(const ValueKey('md-tool-bold'));
        expect(tester.getSize(h2Finder).width, lessThan(60));
        expect(tester.getSize(boldFinder).width, lessThan(60));
        expect(
          tester.getTopLeft(h2Finder).dy,
          closeTo(tester.getTopLeft(boldFinder).dy, 2.0),
        );
        expect(
          tester.getTopLeft(boldFinder).dx,
          greaterThan(tester.getTopLeft(h2Finder).dx),
        );

        // Utilise la toolbar Markdown (+ Gabarit Brief) et vérifie le rendu preview en direct
        await tester.tap(find.byKey(const ValueKey('md-tool-template')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('request-editor-dirty-badge')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(
              const ValueKey('request-editor-md-preview-description'),
            ),
            matching: find.textContaining('Périmètre inclus (MVP)'),
          ),
          findsOneWidget,
        );

        // Bascule sur l'onglet Critères d'acceptation et insère un scénario GWT
        await tester.tap(
          find.byKey(
            const ValueKey('request-editor-md-tab-acceptanceCriteria'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('md-tool-template')));
        await tester.pumpAndSettle();

        // Ajoute un tag interactif
        final tagInput = find.byKey(const ValueKey('request-editor-tag-input'));
        await tester.ensureVisible(tagInput);
        await tester.enterText(tagInput, 'consolidation');
        final tagAddBtn = find.byKey(
          const ValueKey('request-editor-tag-add-button'),
        );
        await tester.ensureVisible(tagAddBtn);
        await tester.tap(tagAddBtn);
        await tester.pumpAndSettle();

        // Modifie le titre et enregistre
        await tester.enterText(
          find.byKey(const ValueKey('request-editor-field-title')),
          'Consolidation budgétaire V2',
        );
        await tester.tap(
          find.byKey(const ValueKey('request-editor-save-button')),
        );
        await tester.pumpAndSettle();

        // Retour automatique à la fiche ticket avec les données persistées
        expect(
          find.byKey(const ValueKey('run-request-editor-page')),
          findsNothing,
        );
        final saved = controller.buildBacklogCatalog.requestById(
          'req_editor_page',
        )!;
        expect(saved.title, 'Consolidation budgétaire V2');
        expect(saved.description, contains('Périmètre inclus (MVP)'));
        expect(saved.acceptanceCriteria, contains('Given'));
        expect(saved.tags, contains('consolidation'));
      },
    );

    testWidgets(
      'RunRequestsView bascule entre Liste & Fiche, Kanban et Matrice et crée via dialogue',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: RunRequestsView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        // État vide + seed des exemples
        expect(find.text('Aucune demande Run enregistrée'), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('run-requests-seed-button')));
        await tester.pumpAndSettle();
        expect(controller.runCatalog.requests.length, 6);
        expect(
          find.byKey(const ValueKey('run-requests-master-list')),
          findsOneWidget,
        );

        // Bascule vers Kanban
        await tester.tap(find.text('Kanban'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('run-requests-kanban-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('kanban-column-inProgress')),
          findsOneWidget,
        );

        // Bascule vers Matrice
        await tester.tap(find.text('Matrice'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('run-requests-matrix-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('matrix-type-chip-aiInitiative')),
          findsOneWidget,
        );

        // Création d'une demande via le dialogue
        await tester.tap(find.byKey(const ValueKey('run-requests-add-button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('run-request-edit-dialog')),
          findsOneWidget,
        );

        await tester.enterText(
          find.byKey(const ValueKey('run-request-field-title')),
          'Migration cache Redis Cluster',
        );
        await tester.tap(
          find.byKey(const ValueKey('run-request-type-architecture')),
        );
        await tester.pump();
        await tester.tap(find.byKey(const ValueKey('run-request-dialog-save')));
        await tester.pumpAndSettle();

        expect(controller.runCatalog.requests.length, 7);
        expect(
          controller.runCatalog.requests.any(
            (r) =>
                r.title == 'Migration cache Redis Cluster' &&
                r.type == RunRequestType.architecture,
          ),
          isTrue,
        );
      },
    );

    test(
      '5 fonctionnalités Jira : liens typés, sous-tâches, activité auto, SLA, WIP et vues sauvegardées',
      () async {
        final tmp = await Directory.systemTemp.createTemp('run_req_jira_');
        addTearDown(() => tmp.delete(recursive: true));

        final controller = _buildController(tmp);
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        final oldDate = DateTime.now().toUtc().subtract(const Duration(days: 10));
        final blocker = await controller.upsertRunRequest(
          RunRequest(
            id: 'req_blocker',
            code: 'REQ-001',
            title: 'Incident base de données',
            type: RunRequestType.incident,
            status: RunRequestStatus.inProgress,
            impact: const RunRequestImpact(
              business: RunImpactLevel.critical,
              technical: RunImpactLevel.high,
            ),
            slaTargetHours: 4,
            typeDetails: RunRequestTypeDetails(
              incidentSeverity: 'SEV1',
              incidentStartedAt: oldDate,
              affectedUsers: '100 %',
              workaround: 'Lecture seule',
              rootCause: 'Disque plein',
            ),
            statusChangedAt: oldDate,
            createdAt: oldDate,
          ),
        );

        final blocked = await controller.upsertRunRequest(
          RunRequest(
            id: 'req_blocked',
            code: 'REQ-002',
            title: 'Nouvelle page facturation',
            type: RunRequestType.productEnhancement,
            status: RunRequestStatus.triage,
            typeDetails: const RunRequestTypeDetails(
              businessValue: '+12 % conversion',
              targetUsers: 'Clients B2B',
            ),
          ),
        );

        // 1. Activité création + requalification + statut + commentaire
        expect(blocker.activities.first.kind, RunRequestActivityKind.created);
        expect(blocker.isSlaBreached(), isTrue);
        expect(blocker.isStagnant(thresholdDays: 7), isTrue);

        await controller.upsertRunRequest(
          blocked.copyWith(
            impact: const RunRequestImpact(
              business: RunImpactLevel.high,
              technical: RunImpactLevel.medium,
            ),
            complexity: RunRequestLevel.low,
          ),
        );
        expect(
          controller.runCatalog
              .requestById('req_blocked')!
              .activities
              .any((a) => a.kind == RunRequestActivityKind.qualificationChange),
          isTrue,
        );

        await controller.addRunRequestComment(
          'req_blocked',
          'Validé en comité triage',
          author: 'Lead Product',
        );
        expect(
          controller.runCatalog
              .requestById('req_blocked')!
              .activities
              .any(
                (a) =>
                    a.kind == RunRequestActivityKind.comment &&
                    a.message == 'Validé en comité triage',
              ),
          isTrue,
        );

        // 2. Sous-tâches : ajout, bascule, progression, suppression
        await controller.addRunRequestSubtask(
          'req_blocked',
          'Maquette écran',
          owner: 'UX',
        );
        await controller.addRunRequestSubtask(
          'req_blocked',
          'Endpoint API',
          owner: 'Dev',
        );
        var currentBlocked = controller.runCatalog.requestById('req_blocked')!;
        expect(currentBlocked.subtasks, hasLength(2));
        expect(currentBlocked.subtasksProgress, 0.0);

        await controller.toggleRunRequestSubtask(
          'req_blocked',
          currentBlocked.subtasks.first.id,
        );
        currentBlocked = controller.runCatalog.requestById('req_blocked')!;
        expect(currentBlocked.completedSubtasksCount, 1);
        expect(currentBlocked.subtasksProgress, 0.5);

        await controller.deleteRunRequestSubtask(
          'req_blocked',
          currentBlocked.subtasks.last.id,
        );
        expect(
          controller.runCatalog.requestById('req_blocked')!.subtasks,
          hasLength(1),
        );

        // 3. Liens typés entre demandes (sortants + inverses + blocage)
        await controller.addRunRequestRelation(
          'req_blocker',
          'req_blocked',
          RunRequestLinkKind.blocks,
        );
        expect(
          controller.runCatalog.isRequestBlocked(
            controller.runCatalog.requestById('req_blocked')!,
          ),
          isTrue,
        );
        final inverseRels = controller.runCatalog.resolvedRelationsFor(
          'req_blocked',
        );
        expect(inverseRels, hasLength(1));
        expect(inverseRels.single.kind, RunRequestLinkKind.isBlockedBy);
        expect(inverseRels.single.isIncoming, isTrue);

        // Filtre outil IA `onlyBlocked` et `onlySlaBreached`
        final blockedTool = DesignArchitectureToolExecutor.executeListRunRequests(
          call: VibeToolCall(
            id: 't_blk',
            name: 'list_run_requests',
            arguments: const <String, Object?>{'onlyBlocked': true},
          ),
          runCatalog: controller.runCatalog,
          domainCatalog: DomainCatalog.empty,
        );
        expect(blockedTool.data['matchedCount'], 1);

        final slaTool = DesignArchitectureToolExecutor.executeListRunRequests(
          call: VibeToolCall(
            id: 't_sla',
            name: 'list_run_requests',
            arguments: const <String, Object?>{'onlySlaBreached': true},
          ),
          runCatalog: controller.runCatalog,
          domainCatalog: DomainCatalog.empty,
        );
        expect(slaTool.data['matchedCount'], 1);

        // Passage en résolue de la bloquante débloque la demande cible et fixe resolvedAt
        await controller.updateRunRequestStatus(
          'req_blocker',
          RunRequestStatus.resolved,
        );
        final resolvedBlocker =
            controller.runCatalog.requestById('req_blocker')!;
        expect(resolvedBlocker.resolvedAt, isNotNull);
        expect(resolvedBlocker.isSlaBreached(), isFalse);
        expect(
          controller.runCatalog.isRequestBlocked(
            controller.runCatalog.requestById('req_blocked')!,
          ),
          isFalse,
        );

        // 4. Limites WIP & Vues sauvegardées persistées sur disque
        await controller.updateRunKanbanWipLimits(const <RunRequestStatus, int>{
          RunRequestStatus.triage: 2,
          RunRequestStatus.inProgress: 1,
        });
        final savedView = const RunRequestSavedView(
          id: 'view_custom',
          name: 'Bloquées critiques',
          onlyOpen: true,
          onlyBlocked: true,
          businessImpact: RunImpactLevel.high,
        );
        await controller.upsertRunRequestSavedView(savedView);

        final reloaded = await RunCatalogStore(tmp).loadCatalog();
        expect(reloaded.wipLimitFor(RunRequestStatus.inProgress), 1);
        expect(reloaded.savedViews, hasLength(1));
        expect(reloaded.savedViews.single.name, 'Bloquées critiques');

        // 5. Export YAML / Markdown enrichi
        final yaml = RunRequestExporter.toYaml(
          controller.runCatalog.requestById('req_blocked')!,
          runCatalog: controller.runCatalog,
        );
        expect(yaml, contains('subtasks:'));
        expect(yaml, contains('Maquette écran'));
        expect(yaml, contains('context:'));
        expect(yaml, contains('+12 % conversion'));
      },
    );

    testWidgets(
      'RunRequestsView UI : Quick Views, Sauvegarde de vue, Sous-tâches, Commentaires et WIP Kanban',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.seedDefaultRunRequests();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: RunRequestsView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        // Barre de Vues rapides visible avec presets
        expect(
          find.byKey(const ValueKey('run-requests-quick-views-bar')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('quick-view-preset_blocked')),
        );
        await tester.pumpAndSettle();
        // REQ-003 est bloquée par REQ-005 dans les exemples seed
        expect(find.textContaining('1 affichée(s)'), findsOneWidget);

        // Enregistrer cette vue filtrée
        await tester.tap(
          find.byKey(const ValueKey('run-requests-save-view-button')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('run-requests-save-view-name')),
          'Ma vue bloquée',
        );
        await tester.tap(
          find.byKey(const ValueKey('run-requests-save-view-confirm')),
        );
        await tester.pumpAndSettle();
        expect(controller.runCatalog.savedViews, hasLength(1));
        expect(find.text('Ma vue bloquée'), findsOneWidget);

        // Réinitialiser les filtres pour afficher toutes les fiches
        await tester.tap(
          find.byKey(const ValueKey('run-requests-reset-filters')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('6 affichée(s)'), findsOneWidget);

        // Ajouter une sous-tâche inline sur la fiche courante (REQ-001)
        await tester.ensureVisible(
          find.byKey(const ValueKey('run-request-subtask-add-button')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('run-request-subtask-input')),
          'Déployer le correctif canary',
        );
        await tester.tap(
          find.byKey(const ValueKey('run-request-subtask-add-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Déployer le correctif canary'), findsOneWidget);

        // Ajouter un commentaire de triage inline
        await tester.ensureVisible(
          find.byKey(const ValueKey('run-request-comment-send-button')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('run-request-comment-input')),
          'Revue SRE OK pour déploiement',
        );
        await tester.tap(
          find.byKey(const ValueKey('run-request-comment-send-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Revue SRE OK pour déploiement'), findsOneWidget);

        // Bascule Kanban & vérification du bouton Limites WIP + badge WIP
        await tester.tap(find.text('Kanban'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('kanban-wip-limits-button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('kanban-wip-badge-inProgress')),
          findsOneWidget,
        );
      },
    );

    test(
      'Outils IA Demandes (exclusivement demandes) : CRUD, statut, sous-tâches, relations, commentaires, vues, WIP, export et seed',
      () async {
        final tmp = await Directory.systemTemp.createTemp('run_req_tools_');
        addTearDown(() => tmp.delete(recursive: true));

        final controller = _buildController(tmp);
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.updateDomainCatalog(_sampleDomainCatalog());

        // Vérifie que l'inspection expose tous les 12 outils actions demandes
        // et aucun outil de mutation sur tâches/ADR/projets/domaines
        final inspection = controller.inspectRunRequestsAiContext();
        final declaredNames = {for (final t in inspection.preview.tools) t.name};
        for (final name in RunRequestsToolExecutor.allRequestToolNames) {
          expect(declaredNames, contains(name));
        }
        expect(declaredNames, isNot(contains('apply_spec_patch')));
        expect(declaredNames, isNot(contains('sync_context_map_from_catalog')));
        expect(declaredNames, isNot(contains('focus_context_map_item')));

        final registry = SpecForgeToolRegistry.build(
          readProject: () => controller.project,
          readDomainCatalog: () => controller.domainCatalog,
          readAdrCatalog: () => controller.adrCatalog,
          readRunCatalog: () => controller.runCatalog,
          runRequestsActions: controller.buildRunRequestsToolActions(),
          toolNames: SpecForgeToolRegistry.runRequestAllToolNames,
        );

        Future<VibeToolResult> callTool(
          String name, [
          Map<String, Object?> args = const <String, Object?>{},
        ]) => registry.execute(
          VibeToolCall(id: 'call_$name', name: name, arguments: args),
        );

        // 1. seed_default_run_requests
        final seedRes = await callTool('seed_default_run_requests');
        expect(seedRes.isError, isFalse);
        expect(seedRes.data['addedCount'], 6);
        expect(controller.runCatalog.requests, hasLength(6));

        // 2. create_run_request
        final createRes = await callTool('create_run_request', <String, Object?>{
          'title': 'Mise en place rate-limiter API publique',
          'type': 'technicalEnhancement',
          'status': 'triage',
          'impact': <String, Object?>{
            'business': 'High',
            'technical': 'High',
          },
          'complexity': 'medium',
          'risk': 'low',
          'slaTargetHours': 24,
          'scope': <String, Object?>{
            'level': 'domain',
            'domainIds': ['payments'],
          },
          'typeDetails': <String, Object?>{
            'currentPainPoint': 'Pics de trafic bots non filtrés',
            'estimatedEffortDays': 5,
          },
        });
        expect(createRes.isError, isFalse);
        final createdCode = (createRes.data['request'] as Map)['code'] as String;
        expect(createdCode, 'REQ-007');
        expect(controller.runCatalog.requests, hasLength(7));

        // 3. update_run_request
        final updateRes = await callTool('update_run_request', <String, Object?>{
          'idOrCode': 'REQ-007',
          'risk': 'medium',
          'ownerRole': 'Platform / Security',
        });
        expect(updateRes.isError, isFalse);
        final updatedReq = controller.runCatalog.requests
            .firstWhere((r) => r.code == 'REQ-007');
        expect(updatedReq.risk, RunRequestLevel.medium);
        expect(updatedReq.ownerRole, 'Platform / Security');

        // 4. change_run_request_status
        final statusRes = await callTool(
          'change_run_request_status',
          <String, Object?>{
            'idOrCode': 'REQ-007',
            'status': 'qualified',
            'triageNotes': 'Validé par comité sécurité',
          },
        );
        expect(statusRes.isError, isFalse);
        expect(
          controller.runCatalog.requests
              .firstWhere((r) => r.code == 'REQ-007')
              .status,
          RunRequestStatus.qualified,
        );

        // 5. manage_run_request_subtasks (add, set_done, toggle, delete)
        final addSub = await callTool(
          'manage_run_request_subtasks',
          <String, Object?>{
            'idOrCode': 'REQ-007',
            'action': 'add',
            'title': 'Configurer quota par clé API',
            'owner': 'SRE',
          },
        );
        expect(addSub.isError, isFalse);
        expect(addSub.data['subtasksCount'], 1);

        final doneSub = await callTool(
          'manage_run_request_subtasks',
          <String, Object?>{
            'idOrCode': 'REQ-007',
            'action': 'set_done',
            'title': 'Configurer quota par clé API',
            'done': true,
          },
        );
        expect(doneSub.isError, isFalse);
        expect(doneSub.data['completedCount'], 1);

        final delSub = await callTool(
          'manage_run_request_subtasks',
          <String, Object?>{
            'idOrCode': 'REQ-007',
            'action': 'delete',
            'title': 'Configurer quota par clé API',
          },
        );
        expect(delSub.isError, isFalse);
        expect(delSub.data['subtasksCount'], 0);

        // 6. manage_run_request_relations (add + remove)
        final addRel = await callTool(
          'manage_run_request_relations',
          <String, Object?>{
            'action': 'add',
            'sourceIdOrCode': 'REQ-001',
            'targetIdOrCode': 'REQ-007',
            'kind': 'blocks',
          },
        );
        expect(addRel.isError, isFalse);
        expect(
          controller.runCatalog.isRequestBlocked(
            controller.runCatalog.requests.firstWhere((r) => r.code == 'REQ-007'),
          ),
          isTrue,
        );
        final remRel = await callTool(
          'manage_run_request_relations',
          <String, Object?>{
            'action': 'remove',
            'sourceIdOrCode': 'REQ-001',
            'targetIdOrCode': 'REQ-007',
            'kind': 'blocks',
          },
        );
        expect(remRel.isError, isFalse);

        // 7. add_run_request_comment
        final commentRes = await callTool(
          'add_run_request_comment',
          <String, Object?>{
            'idOrCode': 'REQ-007',
            'comment': 'Note ajoutée par outil IA',
          },
        );
        expect(commentRes.isError, isFalse);
        expect(
          controller.runCatalog.requests
              .firstWhere((r) => r.code == 'REQ-007')
              .activities
              .any((a) => a.message == 'Note ajoutée par outil IA'),
          isTrue,
        );

        // 8. control_run_requests_ui + manage_run_request_saved_views
        final uiRes = await callTool(
          'control_run_requests_ui',
          <String, Object?>{
            'viewMode': 'kanban',
            'type': 'technicalEnhancement',
            'hideClosedKanban': true,
            'sortMode': 'code',
          },
        );
        expect(uiRes.isError, isFalse);
        expect(uiRes.data['matchedCount'], 1);
        expect(controller.runRequestsUiState.viewMode, RunRequestsViewMode.kanban);
        expect(controller.runRequestsUiState.hideClosedKanban, isTrue);

        final saveViewRes = await callTool(
          'manage_run_request_saved_views',
          <String, Object?>{
            'action': 'save_current',
            'name': 'Tech Enhancements',
          },
        );
        expect(saveViewRes.isError, isFalse);
        expect(controller.runCatalog.savedViews, hasLength(1));

        // 9. update_run_request_wip_limits
        final wipRes = await callTool(
          'update_run_request_wip_limits',
          <String, Object?>{
            'limits': <String, Object?>{'inProgress': 2, 'triage': 0},
          },
        );
        expect(wipRes.isError, isFalse);
        expect(controller.runCatalog.wipLimitFor(RunRequestStatus.inProgress), 2);
        expect(controller.runCatalog.wipLimitFor(RunRequestStatus.triage), isNull);

        // 10. export_run_request (yaml + catalog_markdown)
        final yamlRes = await callTool('export_run_request', <String, Object?>{
          'idOrCode': 'REQ-007',
          'format': 'yaml',
        });
        expect(yamlRes.isError, isFalse);
        expect(yamlRes.data['content'], contains('REQ-007'));
        expect(yamlRes.data['content'], contains('Technical Enhancement'));

        final catMdRes = await callTool('export_run_request', <String, Object?>{
          'format': 'catalog_markdown',
        });
        expect(catMdRes.isError, isFalse);
        expect(catMdRes.data['count'], 1);

        // 11. delete_run_request + delete saved view
        final delReqRes = await callTool('delete_run_request', <String, Object?>{
          'idOrCode': 'REQ-007',
        });
        expect(delReqRes.isError, isFalse);
        expect(controller.runCatalog.requests, hasLength(6));

        final delViewRes = await callTool(
          'manage_run_request_saved_views',
          <String, Object?>{
            'action': 'delete',
            'idOrName': 'Tech Enhancements',
          },
        );
        expect(delViewRes.isError, isFalse);
        expect(controller.runCatalog.savedViews, isEmpty);
      },
    );

    testWidgets(
      'control_run_requests_ui pilote en direct les onglets, filtres, axes Matrice et sélection de RunRequestsView',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final ai = _FakeRunRequestsAiService();
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
          aiService: ai,
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.seedDefaultRunRequests();

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: RunRequestsView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        final actions = controller.buildRunRequestsToolActions();

        // L'IA bascule sur l'onglet Kanban et filtre sur les bloquées
        final resKanban = RunRequestsToolExecutor.executeControlUi(
          call: VibeToolCall(
            id: 'ui1',
            name: 'control_run_requests_ui',
            arguments: const <String, Object?>{
              'viewMode': 'kanban',
              'quickView': 'preset_blocked',
              'hideClosedKanban': true,
            },
          ),
          actions: actions,
        );
        expect(resKanban.isError, isFalse);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('run-requests-kanban-view')),
          findsOneWidget,
        );
        expect(find.textContaining('1 affichée(s)'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('kanban-column-resolved')),
          findsNothing,
        );

        final req3 = controller.runCatalog.requests.firstWhere(
          (r) => r.code == 'REQ-003',
        );
        final kanbanFocus = find.descendant(
          of: find.byKey(ValueKey('kanban-card-${req3.id}')),
          matching: find.byIcon(Icons.center_focus_weak_outlined),
        );
        await tester.ensureVisible(kanbanFocus);
        await tester.tap(kanbanFocus);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('run-requests-kanban-view')), findsOneWidget);
        expect(find.text('Focus IA (1)'), findsOneWidget);

        // L'IA réinitialise les filtres et ouvre la Matrice en mode Impact Business × Risque
        final resMatrix = RunRequestsToolExecutor.executeControlUi(
          call: VibeToolCall(
            id: 'ui2',
            name: 'control_run_requests_ui',
            arguments: const <String, Object?>{
              'resetFilters': true,
              'viewMode': 'matrix',
              'matrixImpactAxis': 'business',
              'matrixHorizontalAxis': 'risk',
            },
          ),
          actions: actions,
        );
        expect(resMatrix.isError, isFalse);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('run-requests-matrix-view')),
          findsOneWidget,
        );
        expect(find.textContaining('6 affichée(s)'), findsOneWidget);
        expect(find.text('Risque : High'), findsOneWidget);
        final matrixFocus = find.descendant(
          of: find.byKey(ValueKey('matrix-item-${req3.id}')),
          matching: find.byIcon(Icons.center_focus_strong_rounded),
        );
        expect(matrixFocus, findsOneWidget);

        // L'IA revient en Liste & Fiche et sélectionne REQ-006
        final resDetail = RunRequestsToolExecutor.executeControlUi(
          call: VibeToolCall(
            id: 'ui3',
            name: 'control_run_requests_ui',
            arguments: const <String, Object?>{
              'viewMode': 'masterDetail',
              'selectRequest': 'REQ-006',
              'searchQuery': 'triage',
            },
          ),
          actions: actions,
        );
        expect(resDetail.isError, isFalse);
        await tester.pumpAndSettle();
        final req6 = controller.runCatalog.requests.firstWhere(
          (r) => r.code == 'REQ-006',
        );
        expect(
          find.byKey(ValueKey('run-request-detail-${req6.id}')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('run-requests-chat-quick-0')));
        await tester.pumpAndSettle();
        expect(ai.lastPrompt, contains('PÉRIMÈTRE ACTUEL DU FOCUS IA'));
        expect(
          ai.lastPrompt,
          contains('- ${req3.code} · ${req3.title} (id: ${req3.id})'),
        );
        expect(ai.lastPrompt, isNot(contains('(id: ${req6.id})')));
      },
    );

    test(
      'SpecForgeTaskTarget recommande les bons wizards/pages, sérialise wizardTargets et exporte YAML/MD',
      () {
        final archRec = SpecForgeTaskTarget.recommendedFor(
          type: RunRequestType.architecture,
          itLayers: const [ItScopeLayer.messaging],
        );
        expect(archRec, contains(SpecForgeTaskTarget.designAdr));
        expect(archRec, contains(SpecForgeTaskTarget.designContextMap));
        expect(archRec, contains(SpecForgeTaskTarget.designArchitecturePlan));

        final prodRec = SpecForgeTaskTarget.recommendedFor(
          type: RunRequestType.productEnhancement,
          itLayers: const [ItScopeLayer.frontend],
        );
        expect(prodRec, contains(SpecForgeTaskTarget.specWizard));
        expect(prodRec, contains(SpecForgeTaskTarget.specUxWizard));

        final req = RunRequest(
          id: 'req_wiz_1',
          code: 'REQ-099',
          title: 'Nouvelle règle tarifaire',
          type: RunRequestType.productEnhancement,
          links: RunRequestLinks(
            wizardTargets: const [
              SpecForgeTaskTarget.specWizard,
              SpecForgeTaskTarget.designModelsContracts,
            ],
          ),
        );
        final roundTrip = RunRequest.fromJson(req.toJson());
        expect(roundTrip.links.wizardTargets, const [
          SpecForgeTaskTarget.specWizard,
          SpecForgeTaskTarget.designModelsContracts,
        ]);

        final yaml = RunRequestExporter.toYaml(req);
        expect(yaml, contains('wizardTargets:'));
        expect(yaml, contains('Spec › Wizard Spec (Règles & Objets)'));

        final md = RunRequestExporter.toMarkdown(req);
        expect(md, contains('**Wizards & pages SpecForge**'));
        expect(md, contains('Design › Modèles & Contrats DDD'));
      },
    );

    testWidgets(
      'RunRequestEditorView permet de lier, choisir et ouvrir les wizards/pages SpecForge adaptés',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        RunRequest? savedRequest;
        final openedTargets = <SpecForgeTaskTarget>[];

        final req = RunRequest(
          id: 'req_ed_wiz',
          code: 'REQ-042',
          title: 'Refonte parcours checkout',
          type: RunRequestType.productEnhancement,
          scope: RunTaskScope(
            level: RunTaskScopeLevel.domain,
            itLayers: const [ItScopeLayer.frontend],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RunRequestEditorView(
                request: req,
                runCatalog: RunCatalog.empty,
                domainCatalog: DomainCatalog.empty,
                adrCatalog: AdrCatalog.empty,
                backlogScope: RequestsBacklogScope.build,
                onCancel: () {},
                onSave: (updated) async {
                  savedRequest = updated;
                },
                onOpenWizardTarget: openedTargets.add,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // La carte Wizards & pages SpecForge est affichée avec les recommandations
        expect(
          find.byKey(const ValueKey('request-editor-wizards-card')),
          findsOneWidget,
        );
        final specWizardRec = find.byKey(
          const ValueKey('request-editor-recommended-wizard-specWizard'),
        );
        await tester.ensureVisible(specWizardRec);
        await tester.pumpAndSettle();
        expect(specWizardRec, findsOneWidget);

        // Lier un wizard recommandé via sa case à cocher
        await tester.tap(
          find.byKey(
            const ValueKey('request-editor-toggle-wizard-specWizard'),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('request-editor-linked-wizard-specWizard')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('request-editor-dirty-badge')),
          findsOneWidget,
        );

        // Ouvrir le sélecteur complet pour lier un wizard d'architecture (ex: Context Map)
        await tester.tap(
          find.byKey(const ValueKey('request-editor-wizards-pick-button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('request-editor-wizards-picker-dialog')),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('request-editor-wizards-picker-search')),
          'Context Map',
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Urbanisation & Context Map'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('request-editor-wizards-picker-confirm')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(
            const ValueKey('request-editor-linked-wizard-designContextMap'),
          ),
          findsOneWidget,
        );

        // Cliquer sur Ouvrir lorsque le ticket est modifié propose Enregistrer et ouvrir
        await tester.ensureVisible(
          find.byKey(
            const ValueKey('request-editor-open-wizard-designContextMap'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey('request-editor-open-wizard-designContextMap'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('request-editor-open-wizard-save')),
        );
        await tester.pumpAndSettle();

        expect(savedRequest, isNotNull);
        expect(savedRequest!.links.wizardTargets, const [
          SpecForgeTaskTarget.specWizard,
          SpecForgeTaskTarget.designContextMap,
        ]);
        expect(openedTargets, const [SpecForgeTaskTarget.designContextMap]);
      },
    );

    testWidgets(
      'SpecForgeShell navigue depuis RunRequestEditorView vers la page/wizard SpecForge choisi',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_nav_adr',
            code: 'REQ-101',
            title: 'Découpler le bus événementiel',
            type: RunRequestType.architecture,
          ),
          scope: RequestsBacklogScope.build,
        );

        await tester.pumpWidget(
          MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
        );
        await tester.pumpAndSettle();

        // Aller dans Build › Backlog de build
        await tester.tap(
          find.descendant(
            of: find.byType(NavigationRail),
            matching: find.text('Build'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('build-link-build_backlog')));
        await tester.pumpAndSettle();

        // Ouvrir l'éditeur complet du ticket
        await tester.tap(
          find.byKey(const ValueKey('run-request-edit-button')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('run-request-editor-page')),
          findsOneWidget,
        );

        // Ouvrir directement le Registre des ADR recommandé depuis l'éditeur
        final openAdrBtn = find.byKey(
          const ValueKey('request-editor-open-wizard-designAdr'),
        );
        await tester.ensureVisible(openAdrBtn);
        await tester.pumpAndSettle();
        await tester.tap(openAdrBtn);
        await tester.pumpAndSettle();

        // Le shell a basculé directement sur Design › Décisions d'architecture (ADR)
        expect(find.textContaining('Décisions d’architecture (ADR)'), findsWidgets);
        expect(
          find.byKey(const ValueKey('run-request-editor-page')),
          findsNothing,
        );
      },
    );

    test(
      'RunRequestSubtask suggère les bons ateliers SpecForge et persiste wizardTarget',
      () {
        final apiAndC4 = SpecForgeTaskTarget.suggestForSubtask(
          title:
              'Formaliser le contrat OpenAPI et mettre à jour l’acteur C4 Responsable',
          owner: 'Archi',
        );
        expect(apiAndC4, contains(SpecForgeTaskTarget.designInboundEntryPoints));
        expect(apiAndC4, contains(SpecForgeTaskTarget.designContextMap));

        final qa = SpecForgeTaskTarget.suggestForSubtask(
          title: 'Rédiger et exécuter les tests unitaires Vitest et E2E Playwright',
          owner: 'QA',
        );
        expect(qa.first, SpecForgeTaskTarget.specQaWizard);

        final env = SpecForgeTaskTarget.suggestForSubtask(
          title: 'Créer l’environnement logique recette et le script de seed',
          owner: 'SRE',
        );
        expect(env, contains(SpecForgeTaskTarget.designDomainManagement));

        const sub = RunRequestSubtask(
          id: 'sub_pin_1',
          title: 'Action générique',
          owner: 'Dev',
          wizardTarget: SpecForgeTaskTarget.designAdr,
        );
        expect(sub.effectiveWizardTargets(), const [
          SpecForgeTaskTarget.designAdr,
        ]);
        final roundTrip = RunRequestSubtask.fromJson(sub.toJson());
        expect(roundTrip.wizardTarget, SpecForgeTaskTarget.designAdr);
      },
    );

    testWidgets(
      'RunRequestsView et RunRequestEditorView affichent et ouvrent les liens atelier sur chaque sous-tâche',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          glossaryStore: _MemoryCompanyGlossaryStore(),
          modelDictionaryStore: _MemoryModelDictionaryStore(),
          enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(_sampleDomainCatalog()),
          runCatalogStore: _MemoryRunCatalogStore(),
          buildBacklogStore: _MemoryRunCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_sub_wiz',
            code: 'REQ-202',
            title: 'Consolidation budgétaire',
            type: RunRequestType.productEnhancement,
            subtasks: const [
              RunRequestSubtask(
                id: 'sub_api',
                title: 'Formaliser le contrat OpenAPI et l’acteur C4',
                owner: 'Archi',
              ),
              RunRequestSubtask(
                id: 'sub_qa',
                title: 'Exécuter les tests E2E Playwright',
                owner: 'QA',
              ),
            ],
          ),
          scope: RequestsBacklogScope.build,
        );

        final openedFromSubtask = <(SpecForgeTaskTarget, String)>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RunRequestsView(
                controller: controller,
                backlogScope: RequestsBacklogScope.build,
                onOpenWizardTarget: (target, req) =>
                    openedFromSubtask.add((target, req.code)),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Les liens atelier sont visibles directement dans la checklist
        final openApiChip = find.byKey(
          const ValueKey('subtask-sub_api-wizard-designInboundEntryPoints'),
        );
        final c4Chip = find.byKey(
          const ValueKey('subtask-sub_api-wizard-designContextMap'),
        );
        final qaChip = find.byKey(
          const ValueKey('subtask-sub_qa-wizard-specQaWizard'),
        );
        await tester.ensureVisible(openApiChip);
        await tester.pumpAndSettle();
        expect(openApiChip, findsOneWidget);
        expect(c4Chip, findsOneWidget);
        expect(qaChip, findsOneWidget);

        // Cliquer sur le lien atelier d'une sous-tâche déclenche la navigation
        await tester.tap(c4Chip);
        await tester.pumpAndSettle();
        expect(openedFromSubtask, const [
          (SpecForgeTaskTarget.designContextMap, 'REQ-202'),
        ]);

        // 2. Épingler un atelier explicite sur sub_qa via le menu + sélecteur searchable
        await tester.tap(
          find.byKey(const ValueKey('subtask-sub_qa-wizard-picker')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Choisir un autre atelier…'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('subtask-wizard-picker-search')),
          'Prompts agentiques',
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.text('Build › Prompts agentiques Hexagonaux').last,
        );
        await tester.pumpAndSettle();

        final updatedSubQa = controller
            .requestsCatalogFor(RequestsBacklogScope.build)
            .requestById('req_sub_wiz')!
            .subtasks
            .firstWhere((s) => s.id == 'sub_qa');
        expect(
          updatedSubQa.wizardTarget,
          SpecForgeTaskTarget.buildAgenticPrompts,
        );
        expect(
          find.byKey(
            const ValueKey('subtask-sub_qa-wizard-buildAgenticPrompts'),
          ),
          findsOneWidget,
        );

        // 3. Ouvrir l'éditeur plein écran : les sous-tâches y ont aussi leurs liens atelier
        await tester.ensureVisible(
          find.byKey(const ValueKey('run-request-edit-button')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('run-request-edit-button')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('request-editor-subtasks-card')),
          findsOneWidget,
        );
        final editorSubChip = find.byKey(
          const ValueKey(
            'request-editor-subtask-sub_api-open-designContextMap',
          ),
        );
        await tester.ensureVisible(editorSubChip);
        await tester.pumpAndSettle();
        await tester.tap(editorSubChip);
        await tester.pumpAndSettle();

        expect(openedFromSubtask.last, const (
          SpecForgeTaskTarget.designContextMap,
          'REQ-202',
        ));
      },
    );
  });
}
