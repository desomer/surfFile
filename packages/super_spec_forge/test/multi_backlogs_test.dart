import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_multi_backlogs_store'));
  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];
  @override
  Future<String?> getLastActiveProjectId() async => null;
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore()
    : super(Directory('memory_multi_backlogs_store'));
  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore()
    : super(Directory('memory_multi_backlogs_store'));
  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;
}

class _MemoryEnterpriseRateCardStore extends EnterpriseRateCardStore {
  _MemoryEnterpriseRateCardStore()
    : super(Directory('memory_multi_backlogs_store'));
  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore() : super(Directory('memory_multi_backlogs_store'));
  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore() : super(Directory('memory_multi_backlogs_store'));
  @override
  Future<DomainCatalog> load() async => DomainCatalog.empty;
}

class _MemoryMultiBacklogStore extends RunCatalogStore {
  _MemoryMultiBacklogStore() : super(Directory('memory_multi_backlogs_store'));

  RequestsBacklogRegistry? _registry;
  final Map<String, RunCatalog> _catalogs = <String, RunCatalog>{};
  final Map<String, List<SpecChatMessage>> _reqChats =
      <String, List<SpecChatMessage>>{};
  List<SpecChatMessage> _tasksChat = const <SpecChatMessage>[];

  @override
  Future<RequestsBacklogRegistry> loadBacklogRegistry({
    required RequestsBacklogScope scope,
  }) async => _registry ?? RequestsBacklogRegistry.defaultForScope(scope);

  @override
  Future<void> saveBacklogRegistry(RequestsBacklogRegistry registry) async {
    _registry = registry;
  }

  @override
  Future<RunCatalog> loadCatalog() async =>
      _catalogs[RequestsBacklogDescriptor.defaultId] ?? RunCatalog.empty;

  @override
  Future<void> saveCatalog(RunCatalog catalog) async {
    _catalogs[RequestsBacklogDescriptor.defaultId] = catalog;
  }

  @override
  Future<RunCatalog> loadCatalogForBacklog(
    RequestsBacklogDescriptor descriptor,
  ) async => _catalogs[descriptor.id] ?? RunCatalog.empty;

  @override
  Future<void> saveCatalogForBacklog(
    RequestsBacklogDescriptor descriptor,
    RunCatalog catalog,
  ) async {
    _catalogs[descriptor.id] = catalog;
  }

  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => _tasksChat;

  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {
    _tasksChat = List.unmodifiable(messages);
  }

  @override
  Future<List<SpecChatMessage>> loadRequestsChatMessages() async =>
      _reqChats[RequestsBacklogDescriptor.defaultId] ?? const [];

  @override
  Future<void> saveRequestsChatMessages(List<SpecChatMessage> messages) async {
    _reqChats[RequestsBacklogDescriptor.defaultId] = List.unmodifiable(
      messages,
    );
  }

  @override
  Future<List<SpecChatMessage>> loadRequestsChatMessagesForBacklog(
    RequestsBacklogDescriptor descriptor,
  ) async => _reqChats[descriptor.id] ?? const [];

  @override
  Future<void> saveRequestsChatMessagesForBacklog(
    RequestsBacklogDescriptor descriptor,
    List<SpecChatMessage> messages,
  ) async {
    _reqChats[descriptor.id] = List.unmodifiable(messages);
  }

  @override
  Future<void> deleteBacklogStorage(
    RequestsBacklogDescriptor descriptor,
  ) async {
    _catalogs.remove(descriptor.id);
    _reqChats.remove(descriptor.id);
  }
}

void main() {
  group('Multi-backlogs — Persistance disque, cycle de vie & déplacement', () {
    test(
      'persiste plusieurs backlogs Build & Run séparément, gère le cycle de vie complet et déplace des tickets',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'spec_forge_multi_backlogs_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final controller = SpecForgeController(
          store: SpecProjectStore(tempDir),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        // Ajoute une tâche récurrente Run globale pour vérifier qu'elle reste intacte
        final runTask = await controller.upsertRunTask(
          RunRecurringTask(
            id: 'task_global_1',
            code: 'RUN-001',
            title: 'Vérification certificats TLS',
          ),
        );

        // Ajoute un ticket dans le backlog racine Build
        final rootTicket = await controller.upsertRunRequest(
          RunRequest(
            id: 'req_root_build',
            code: 'REQ-001',
            title: 'Socle authentification OIDC',
            type: RunRequestType.architecture,
          ),
          scope: RequestsBacklogScope.build,
        );

        // Impossible d'archiver ou supprimer le seul backlog actif
        expect(
          await controller.archiveBacklog(
            RequestsBacklogDescriptor.defaultId,
            scope: RequestsBacklogScope.build,
          ),
          isNull,
        );
        expect(
          await controller.deleteBacklog(
            RequestsBacklogDescriptor.defaultId,
            scope: RequestsBacklogScope.build,
          ),
          isFalse,
        );

        // Crée un 2e backlog Build (« Sprint 14 ») et vérifie sa sélection + son dossier dédié
        final sprint14 = await controller.createBacklog(
          name: 'Sprint 14',
          description: 'Livraison lot facturation',
          scope: RequestsBacklogScope.build,
        );
        expect(sprint14.folderSlug, isNotNull);
        expect(
          controller.activeBacklogFor(RequestsBacklogScope.build).id,
          sprint14.id,
        );

        // Ajoute un ticket REQ-001 dans Sprint 14 (même code que dans racine pour tester la collision au move)
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_sprint_1',
            code: 'REQ-001',
            title: 'Endpoint export PDF',
            type: RunRequestType.productEnhancement,
          ),
          scope: RequestsBacklogScope.build,
        );

        // Crée aussi un 2e backlog côté Run pour vérifier l'isolation et la conservation des tasks
        final runIncidents = await controller.createBacklog(
          name: 'Incidents Critiques',
          scope: RequestsBacklogScope.run,
        );
        expect(
          controller.runCatalog.tasks.map((t) => t.id),
          contains(runTask.id),
        );
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_run_inc',
            code: 'REQ-001',
            title: 'Panne gateway paiement',
            type: RunRequestType.incident,
          ),
          scope: RequestsBacklogScope.run,
        );

        // Rebasculer sur le backlog racine Build et déplacer rootTicket vers Sprint 14
        await controller.selectBacklog(
          RequestsBacklogDescriptor.defaultId,
          scope: RequestsBacklogScope.build,
        );
        final moved = await controller.moveRunRequestToBacklog(
          requestId: rootTicket.id,
          targetBacklogId: sprint14.id,
          scope: RequestsBacklogScope.build,
        );
        expect(moved, isNotNull);
        // Collision REQ-001 résolue en REQ-002 dans Sprint 14
        expect(moved!.code, 'REQ-002');
        expect(
          moved.activities.any((a) => a.message.contains('Sprint 14')),
          isTrue,
        );
        expect(
          controller
              .catalogForBacklog(
                RequestsBacklogScope.build,
                RequestsBacklogDescriptor.defaultId,
              )
              .requests,
          isEmpty,
        );
        expect(
          controller
              .catalogForBacklog(RequestsBacklogScope.build, sprint14.id)
              .requests,
          hasLength(2),
        );

        // Renommage + archivage + restauration sur Sprint 14
        final renamed = await controller.updateBacklogMetadata(
          backlogId: sprint14.id,
          name: 'Sprint 14 — Facturation',
          description: 'Périmètre étendu',
          scope: RequestsBacklogScope.build,
        );
        expect(renamed?.name, 'Sprint 14 — Facturation');

        final archived = await controller.archiveBacklog(
          sprint14.id,
          scope: RequestsBacklogScope.build,
        );
        expect(archived?.isArchived, isTrue);

        // Rechargement complet depuis le disque dans un nouveau contrôleur
        final reloaded = SpecForgeController(store: SpecProjectStore(tempDir));
        addTearDown(reloaded.dispose);
        await reloaded.initialize(restoreLastProject: false);

        final buildReg = reloaded.backlogRegistryFor(RequestsBacklogScope.build);
        expect(buildReg.backlogs, hasLength(2));
        expect(buildReg.byId(sprint14.id)?.name, 'Sprint 14 — Facturation');
        expect(buildReg.byId(sprint14.id)?.isArchived, isTrue);
        expect(
          reloaded
              .catalogForBacklog(RequestsBacklogScope.build, sprint14.id)
              .requests,
          hasLength(2),
        );
        expect(
          reloaded.activeBacklogFor(RequestsBacklogScope.run).id,
          runIncidents.id,
        );
        expect(
          reloaded.runCatalog.tasks.map((t) => t.id),
          contains(runTask.id),
        );

        // Restauration puis suppression définitive du backlog additionnel Build
        final restored = await reloaded.restoreBacklog(
          sprint14.id,
          scope: RequestsBacklogScope.build,
        );
        expect(restored?.isActive, isTrue);

        final deletedDir = reloaded.buildBacklogStore.directoryForBacklog(
          restored!,
        );
        expect(deletedDir.existsSync(), isTrue);
        expect(
          await reloaded.deleteBacklog(
            sprint14.id,
            scope: RequestsBacklogScope.build,
          ),
          isTrue,
        );
        expect(deletedDir.existsSync(), isFalse);
        expect(
          reloaded.backlogsFor(RequestsBacklogScope.build),
          hasLength(1),
        );
      },
    );
  });

  group('Multi-backlogs — Fil d’Ariane & dialogues UI', () {
    testWidgets(
      'BacklogBreadcrumbBar crée, sélectionne, gère le cycle de vie et déplace un ticket entre backlogs',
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
          domainCatalogStore: _MemoryDomainCatalogStore(),
          runCatalogStore: _MemoryMultiBacklogStore(),
          buildBacklogStore: _MemoryMultiBacklogStore(),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);
        await controller.upsertRunRequest(
          RunRequest(
            id: 'req_move_ui',
            code: 'REQ-001',
            title: 'Migrer API Facturation',
            type: RunRequestType.technicalDebt,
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

        // Fil d'Ariane affiché avec le backlog par défaut
        expect(
          find.byKey(const ValueKey('backlog-breadcrumb-bar')),
          findsOneWidget,
        );
        expect(find.text('Backlog principal'), findsOneWidget);
        // Un seul backlog actif => bouton Déplacer absent
        expect(
          find.byKey(const ValueKey('run-request-move-backlog-button')),
          findsNothing,
        );

        // 1. Créer un 2e backlog via le bouton « + Nouveau » du fil d'Ariane
        await tester.tap(
          find.byKey(const ValueKey('backlog-quick-add-button')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('backlog-edit-name-field')),
          'Sprint 15',
        );
        await tester.enterText(
          find.byKey(const ValueKey('backlog-edit-description-field')),
          'Chantiers priorité haute',
        );
        await tester.tap(
          find.byKey(const ValueKey('backlog-edit-submit-button')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Sprint 15'), findsOneWidget);
        final sprint15Id =
            controller.activeBacklogFor(RequestsBacklogScope.build).id;
        expect(sprint15Id, isNot(RequestsBacklogDescriptor.defaultId));

        // 2. Revenir sur « Backlog principal » via le menu du fil d'Ariane
        await tester.tap(
          find.byKey(const ValueKey('backlog-breadcrumb-selector')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey(
              'backlog-option-${RequestsBacklogDescriptor.defaultId}',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Migrer API Facturation'), findsWidgets);

        // 3. Déplacer REQ-001 vers « Sprint 15 » depuis la fiche ticket
        final moveBtn = find.byKey(
          const ValueKey('run-request-move-backlog-button'),
        );
        expect(moveBtn, findsOneWidget);
        await tester.tap(moveBtn);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey('move-target-backlog-$sprint15Id')),
        );
        await tester.pumpAndSettle();

        expect(
          controller
              .catalogForBacklog(RequestsBacklogScope.build, sprint15Id)
              .requests,
          hasLength(1),
        );

        // 4. Ouvrir la fenêtre « Gérer les backlogs » : renommer, archiver puis supprimer Sprint 15
        await tester.tap(find.byKey(const ValueKey('backlog-manage-button')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('backlog-management-dialog')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(ValueKey('backlog-edit-$sprint15Id')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('backlog-edit-name-field')),
          'Sprint 15 Core',
        );
        await tester.tap(
          find.byKey(const ValueKey('backlog-edit-submit-button')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sprint 15 Core'), findsOneWidget);

        await tester.tap(find.byKey(ValueKey('backlog-archive-$sprint15Id')));
        await tester.pumpAndSettle();
        expect(
          controller
              .backlogRegistryFor(RequestsBacklogScope.build)
              .byId(sprint15Id)
              ?.isArchived,
          isTrue,
        );

        await tester.tap(find.byKey(ValueKey('backlog-delete-$sprint15Id')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('backlog-delete-confirm-button')),
        );
        await tester.pumpAndSettle();

        expect(
          controller.backlogsFor(RequestsBacklogScope.build),
          hasLength(1),
        );
      },
    );
  });
}
