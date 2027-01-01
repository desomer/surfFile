import 'dart:convert';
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
import 'package:super_spec_forge/models/run/run_recurring_task.dart';
import 'package:super_spec_forge/models/spec_forge_stage.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/services/adr_catalog_store.dart';
import 'package:super_spec_forge/services/company_glossary_store.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/enterprise_rate_card_store.dart';
import 'package:super_spec_forge/services/model_dictionary_store.dart';
import 'package:super_spec_forge/services/run_catalog_store.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/design_links_view.dart';
import 'package:super_spec_forge/widgets/run/run_links_view.dart';
import 'package:super_spec_forge/widgets/run/run_recurring_tasks_view.dart';

class _FakeRunAiService implements SpecAiService {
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
          'Tâche récurrente de vérification des sauvegardes créée avec son diagramme d’Ishikawa IT.',
      'askUser': null,
      'specPatch': <String, Object?>{
        'tasks': [
          <String, Object?>{
            'title': 'Test de restauration sauvegardes PostgreSQL',
            'description':
                'Exécuter une restauration hebdomadaire isolée pour valider le RPO/RTO.',
            'cadence': 'weekly',
            'scheduleExpression': 'Mercredi 06:00 UTC',
            'priority': 'critical',
            'usage': <String, Object?>{
              'kind': 'backupRecovery',
              'purposeSummary': 'Valider le PRA base de données.',
              'expectedOutcome': 'Restauration en moins de 20 min.',
              'executionMode': 'semiAutomated',
              'estimatedDurationMinutes': 25,
              'ownerRole': 'DBA / SRE',
            },
            'scope': <String, Object?>{
              'level': 'service',
              'domainIds': ['payments'],
              'environmentIds': ['prod'],
              'serviceIds': ['checkout-api'],
              'itLayers': ['database', 'infrastructure'],
              'scopeNotes': 'Instance PostgreSQL principale',
            },
            'ishikawa': <String, Object?>{
              'problemEffect': 'Restauration impossible lors d’un sinistre',
              'nodes': [
                <String, Object?>{
                  'category': 'data',
                  'cause': 'Archive WAL corrompue ou manquante',
                  'actionTitle': 'Vérifier la continuité WAL via pgbackrest',
                  'actionKind': 'diagnostic',
                  'risk': 'safe',
                  'commandOrProcedure': 'pgbackrest --stanza=main check',
                  'automated': true,
                },
                <String, Object?>{
                  'category': 'dependenciesSecurity',
                  'cause': 'Clé KMS de chiffrement expirée',
                  'actionTitle': 'Tester le déchiffrement avec le rôle PRA',
                  'actionKind': 'prevention',
                  'risk': 'safe',
                },
              ],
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
  _MemorySpecProjectStore() : super(Directory('memory_run_store'));

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => null;
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_run_store'));

  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_run_store'));

  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore() : super(Directory('memory_run_store'));

  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_run_store'));

  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore(this._catalog)
    : super(Directory('memory_run_store'));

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
  _MemoryRunCatalogStore() : super(Directory('memory_run_store'));

  RunCatalog _catalog = RunCatalog.empty;
  List<SpecChatMessage> _chat = const <SpecChatMessage>[];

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
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ssf_run_tasks_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('RunCatalog & RunCatalogStore : sérialisation, validation et persistance atomique', () async {
    final store = RunCatalogStore(tempDir);
    expect((await store.loadCatalog()).isEmpty, isTrue);

    final task = RunRecurringTask(
      id: 't1',
      code: 'RUN-001',
      title: 'Audit TLS & certificats',
      description: 'Vérifier l’expiration des certificats Ingress.',
      cadence: RunTaskCadence.weekly,
      scheduleExpression: 'Lundi 08:00 UTC',
      priority: RunTaskPriority.critical,
      usage: const RunTaskUsage(
        kind: RunTaskUsageKind.securityCompliance,
        purposeSummary: 'Prévenir les pannes HTTPS',
        expectedOutcome: 'Validité > 21j',
        executionMode: RunTaskExecutionMode.semiAutomated,
        estimatedDurationMinutes: 15,
        ownerRole: 'SRE',
        executionCount: 2,
      ),
      scope: RunTaskScope(
        level: RunTaskScopeLevel.environment,
        domainIds: const ['dom_core'],
        environmentIds: const ['env_prod'],
        serviceIds: const ['svc_api'],
        itLayers: const [ItScopeLayer.network, ItScopeLayer.security],
        scopeNotes: 'Cluster prod-eu-west',
      ),
      ishikawa: ItIshikawaDiagram(
        problemEffect: 'Erreur TLS 503',
        nodes: const [
          ItIshikawaActionNode(
            id: 'n1',
            category: ItIshikawaCategory.infrastructure,
            cause: 'Port 80 bloqué pour ACME',
            actionTitle: 'Vérifier règles firewall & DNS',
            actionKind: ItIshikawaActionKind.diagnostic,
            risk: ItIshikawaActionRisk.safe,
            commandOrProcedure: 'kubectl describe certificate -A',
          ),
          ItIshikawaActionNode(
            id: 'n2',
            category: ItIshikawaCategory.configuration,
            cause: 'Secret TLS non rechargé',
            actionTitle: 'Redémarrer ingress-nginx',
            actionKind: ItIshikawaActionKind.remediation,
            risk: ItIshikawaActionRisk.moderate,
            automated: true,
          ),
        ],
      ),
    );

    final catalog = RunCatalog(
      tasks: [task],
      updatedAt: DateTime.utc(2026, 11, 30, 10, 0),
    );
    await store.saveCatalog(catalog);

    final reloaded = await store.loadCatalog();
    expect(reloaded.tasks, hasLength(1));
    final loadedTask = reloaded.tasks.single;
    expect(loadedTask.code, 'RUN-001');
    expect(loadedTask.usage.kind, RunTaskUsageKind.securityCompliance);
    expect(loadedTask.usage.executionCount, 2);
    expect(loadedTask.scope.level, RunTaskScopeLevel.environment);
    expect(loadedTask.scope.itLayers, [
      ItScopeLayer.network,
      ItScopeLayer.security,
    ]);
    expect(loadedTask.ishikawa.problemEffect, 'Erreur TLS 503');
    expect(loadedTask.ishikawa.nodes, hasLength(2));
    expect(reloaded.nextCode(), 'RUN-002');

    // Persistance du chat Run
    final messages = [
      SpecChatMessage(id: 'm1', isUser: true, text: 'Ajoute une tâche TLS'),
      SpecChatMessage(
        id: 'm2',
        isUser: false,
        text: 'Tâche créée',
        appliedPatchSummary: '1 tâche(s) ajoutée(s)',
      ),
    ];
    await store.saveChatMessages(messages);
    final loadedChat = await store.loadChatMessages();
    expect(loadedChat, hasLength(2));
    expect(loadedChat.last.appliedPatchSummary, '1 tâche(s) ajoutée(s)');
  });

  testWidgets(
    'RunRecurringTasksView : modèles SRE, création, usage, scope et diagramme Ishikawa IT',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 920));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final domainStore = _MemoryDomainCatalogStore(
        DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_pay',
              domainCode: 'payments',
              name: 'Paiements',
              description: 'Domaine paiements',
            ),
          ],
          environments: [
            LogicalEnvironment(
              id: 'env_prod',
              domainId: 'dom_pay',
              environmentCode: 'prod',
              name: 'Production',
            ),
          ],
          microservices: [
            Microservice(
              id: 'svc_checkout',
              domainId: 'dom_pay',
              serviceCode: 'checkout-api',
              name: 'Checkout API',
            ),
          ],
        ),
      );

      final fakeAi = _FakeRunAiService();
      final controller = SpecForgeController(
        store: _MemorySpecProjectStore(),
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        enterpriseRateCardStore: _MemoryEnterpriseRateCardStore(),
        adrCatalogStore: _MemoryAdrCatalogStore(),
        domainCatalogStore: domainStore,
        runCatalogStore: _MemoryRunCatalogStore(),
        aiService: fakeAi,
      );
      addTearDown(controller.dispose);
      await controller.initialize(restoreLastProject: false);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: RunRecurringTasksView(controller: controller)),
        ),
      );
      await tester.pumpAndSettle();

      // État vide initial + chat IA présent à gauche
      expect(
        find.byKey(const ValueKey('run-tasks-empty-state')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('run-chat-pane')), findsOneWidget);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('run-chat-pane'))).dx,
        lessThan(
          tester
              .getTopLeft(find.byKey(const ValueKey('run-tasks-master-pane')))
              .dx,
        ),
      );

      // Ajouter une tâche récurrente via le chat IA à gauche
      await tester.enterText(
        find.byKey(const ValueKey('run-chat-input')),
        'Ajoute une tâche hebdomadaire de test de restauration PostgreSQL',
      );
      await tester.tap(find.byKey(const ValueKey('run-chat-send')));
      await tester.pumpAndSettle();

      expect(controller.runCatalog.tasks, hasLength(1));
      final aiTask = controller.runCatalog.tasks.single;
      expect(aiTask.code, 'RUN-001');
      expect(aiTask.title, 'Test de restauration sauvegardes PostgreSQL');
      expect(aiTask.usage.kind, RunTaskUsageKind.backupRecovery);
      expect(aiTask.scope.level, RunTaskScopeLevel.service);
      expect(aiTask.scope.domainIds, ['dom_pay']);
      expect(aiTask.scope.environmentIds, ['env_prod']);
      expect(aiTask.scope.serviceIds, ['svc_checkout']);
      expect(aiTask.ishikawa.nodes, hasLength(2));
      expect(
        find.text('Test de restauration sauvegardes PostgreSQL'),
        findsWidgets,
      );
      expect(controller.runChatMessages, hasLength(2));

      // Repli puis réouverture du chat IA
      await tester.tap(find.byKey(const ValueKey('run-chat-collapse')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('run-chat-pane')), findsNothing);
      expect(find.byKey(const ValueKey('run-chat-expand')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('run-chat-expand')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('run-chat-pane')), findsOneWidget);

      // Chargement des 3 modèles SRE types en plus de la tâche IA
      await tester.tap(find.byKey(const ValueKey('run-seed-defaults-btn')));
      await tester.pumpAndSettle();

      expect(controller.runCatalog.tasks, hasLength(4));
      expect(
        find.byKey(const ValueKey('ishikawa-fishbone-canvas')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('ishikawa-head-card')), findsOneWidget);

      // Les 6 axes IT d'Ishikawa sont affichés sur le diagramme
      for (final category in ItIshikawaCategory.values) {
        expect(
          find.byKey(ValueKey('ishikawa-branch-${category.name}')),
          findsOneWidget,
        );
      }

      // Ajout d'une nouvelle action sur la branche Logiciel & Code
      await tester.ensureVisible(
        find.byKey(const ValueKey('ishikawa-branch-add-software')),
      );
      await tester.tap(
        find.byKey(const ValueKey('ishikawa-branch-add-software')),
      );
      await tester.pumpAndSettle();

      await tester.enterText(
        find.byKey(const ValueKey('ishikawa-action-cause-field')),
        'Fuite mémoire dans le worker TLS',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ishikawa-action-title-field')),
        'Capturer un heapdump et analyser les allocations',
      );
      await tester.enterText(
        find.byKey(const ValueKey('ishikawa-action-command-field')),
        'jcmd 1 GC.heap_dump /tmp/heap.hprof',
      );
      await tester.tap(find.byKey(const ValueKey('ishikawa-action-save-btn')));
      await tester.pumpAndSettle();

      expect(
        find.text('Capturer un heapdump et analyser les allocations'),
        findsWidgets,
      );

      // Passage en vue Matrice d'actions
      await tester.tap(find.text('Matrice d’actions'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ishikawa-matrix-list')),
        findsOneWidget,
      );

      // Consigner une exécution (suivi d'usage)
      await tester.tap(find.byKey(const ValueKey('run-record-execution-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('run-execution-notes-field')),
        'Certificats valides > 60j',
      );
      await tester.tap(find.byKey(const ValueKey('run-execution-confirm-btn')));
      await tester.pumpAndSettle();

      expect(find.text('Exécutée (1)'), findsOneWidget);

      // Onglet Usage & Suivi
      await tester.tap(find.text('Usage & Suivi'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('run-usage-tab-view')), findsOneWidget);
      expect(find.textContaining('Certificats valides > 60j'), findsOneWidget);

      // Onglet Scope & Périmètre
      await tester.tap(find.text('Scope & Périmètre'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('run-scope-tab-view')), findsOneWidget);
      expect(find.text('Production'), findsOneWidget);

      // Création d'une tâche récurrente personnalisée avec scope explicite
      await tester.tap(find.byKey(const ValueKey('run-add-task-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('run-dialog-title-field')),
        'Vérification latence Checkout',
      );
      await tester.enterText(
        find.byKey(const ValueKey('run-dialog-purpose-field')),
        'Éviter la dégradation du tunnel de paiement',
      );
      await tester.enterText(
        find.byKey(const ValueKey('run-dialog-problem-field')),
        'Latence p99 > 2s sur Checkout API',
      );
      final dialogPayments = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Paiements'),
      );
      await tester.ensureVisible(dialogPayments);
      await tester.tap(dialogPayments);
      final dialogCheckout = find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Checkout API'),
      );
      await tester.ensureVisible(dialogCheckout);
      await tester.tap(dialogCheckout);
      await tester.tap(find.byKey(const ValueKey('run-dialog-save-btn')));
      await tester.pumpAndSettle();

      expect(controller.runCatalog.tasks, hasLength(5));
      expect(find.text('Vérification latence Checkout'), findsWidgets);

      final custom = controller.runCatalog.tasks.firstWhere(
        (task) => task.title == 'Vérification latence Checkout',
      );
      final aiTaskRow = find.byKey(ValueKey('run-task-card-${aiTask.id}'));
      final aiTaskFocus = find.descendant(
        of: aiTaskRow,
        matching: find.byIcon(Icons.center_focus_weak_outlined),
      );
      await tester.ensureVisible(aiTaskFocus);
      await tester.tap(aiTaskFocus);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('run-detail-${custom.id}')), findsOneWidget);
      expect(find.text('Focus IA (1)'), findsOneWidget);

      final secondTask = controller.runCatalog.tasks.firstWhere(
        (task) => task.id != aiTask.id && task.id != custom.id,
      );
      final secondFocus = find.descendant(
        of: find.byKey(ValueKey('run-task-card-${secondTask.id}')),
        matching: find.byIcon(Icons.center_focus_weak_outlined),
      );
      await tester.ensureVisible(secondFocus);
      await tester.tap(secondFocus);
      await tester.pumpAndSettle();
      expect(find.textContaining('Focus IA (2)'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('run-chat-input')),
        'Propose des améliorations.',
      );
      await tester.tap(find.byKey(const ValueKey('run-chat-send')));
      await tester.pumpAndSettle();
      expect(fakeAi.lastPrompt, contains('PÉRIMÈTRE ACTUEL DU FOCUS IA'));
      expect(fakeAi.lastPrompt, contains('(id: ${aiTask.id})'));
      expect(fakeAi.lastPrompt, contains('(id: ${secondTask.id})'));
      expect(fakeAi.lastPrompt, isNot(contains('(id: ${custom.id})')));
    },
  );

  testWidgets(
    'RunLinksView affiche la carte Tâches récurrentes & Ishikawa IT',
    (WidgetTester tester) async {
      String? tappedId;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DesignLinksView(
              keyPrefix: 'run',
              sections: const RunLinksView(
                recurringTasksCount: 3,
                environmentsCount: 2,
                servicesCount: 5,
              ).buildSections(),
              onLinkTap: (item) => tappedId = item.id,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('run-link-run_recurring_tasks')),
        findsOneWidget,
      );
      expect(
        find.text('3 tâche(s) · Usage, scope & Ishikawa IT'),
        findsOneWidget,
      );

      final activeRunLabel = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('run-link-run_recurring_tasks')),
          matching: find.text(RunLinksView.recurringTasksLabel),
        ),
      );
      final comingSoonRunLabel = tester.widget<Text>(
        find.descendant(
          of: find.byKey(const ValueKey('run-link-run_environments')),
          matching: find.text(RunLinksView.environmentsDeployLabel),
        ),
      );
      expect(
        comingSoonRunLabel.style?.color?.a,
        lessThan(activeRunLabel.style!.color!.a),
      );

      await tester.tap(
        find.byKey(const ValueKey('run-link-run_recurring_tasks')),
      );
      await tester.pumpAndSettle();
      expect(tappedId, 'run_recurring_tasks');
    },
  );
}
