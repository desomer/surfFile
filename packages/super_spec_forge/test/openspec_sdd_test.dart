import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_openspec_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
    if (_lastActiveId == projectId) _lastActiveId = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async =>
      const <SpecProjectSummary>[];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore([DomainCatalog? initial])
    : _catalog = initial ?? DomainCatalog.empty,
      super(Directory('memory_openspec_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemoryAdrCatalogStore extends AdrCatalogStore {
  _MemoryAdrCatalogStore([AdrCatalog? initial])
    : _catalog = initial ?? AdrCatalog.empty,
      super(Directory('memory_openspec_store'));

  AdrCatalog _catalog;

  @override
  Future<AdrCatalog> loadCatalog() async => _catalog;

  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

void main() {
  group('buildOpenSpecCodebasePrompt & OpenSpecSddExporter', () {
    test('génère le prompt Codebase avec arborescence specs/ et ADR acceptés', () {
      const orderDomain = FunctionalDomain(
        id: 'dom_order',
        domainCode: 'order',
        name: 'Commandes',
      );
      final adrCatalog = AdrCatalog(
        records: <ArchitectureDecisionRecord>[
          ArchitectureDecisionRecord(
            id: 'adr_1',
            number: 1,
            title: 'Architecture Hexagonale stricte',
            scope: AdrScope.workspace,
            status: AdrStatus.accepted,
            decision: 'Séparer Domain, Application et Infrastructure.',
          ),
        ],
      );

      final prompt = buildOpenSpecCodebasePrompt(
        mode: OpenSpecCodebaseMode.syncFromCodebase,
        specsRootPath: 'specs',
        includedPaths: 'lib/\npackages/core/',
        excludedPaths: '.git\nbuild',
        instructions: 'Priorité au module order',
        domains: const <FunctionalDomain>[orderDomain],
        adrCatalog: adrCatalog,
      );

      expect(prompt, contains('specs/'));
      expect(prompt, contains('domains/'));
      expect(prompt, contains('use-cases/'));
      expect(prompt, contains('contracts/'));
      expect(prompt, contains('openapi-'));
      expect(prompt, contains('asyncapi.yaml'));
      expect(prompt, contains('infrastructure/'));
      expect(prompt, contains('architecture/'));
      expect(prompt, contains('context.md'));
      expect(prompt, contains('containers.md'));
      expect(prompt, contains('components.md'));
      expect(prompt, contains('adr/'));
      expect(prompt, contains('ADR-0001'));
      expect(prompt, contains('Priorité au module order'));
    });

    test('génère un dossier par modèle sous specs/domains/<model-slug>/spec.md, specs/use-cases/, specs/infrastructure/ et specs/architecture/', () {
      var orderContracts = DomainContracts.parse(
        'models:\n'
        '  AnalyticalNode: model\n'
        '  BudgetExercise: model\n',
      );
      final entries = orderContracts.groups.expand((g) => g.children).toList();
      orderContracts = orderContracts.patch(
        orderContracts.source,
        <String, ContractDetails>{
          entries[0].id: ContractDetails(
            title: 'Nœud Analytique',
            version: '0.0.1',
            states: const <ContractStage, ContractStatus>{
              ContractStage.code: ContractStatus.done,
            },
          ),
          entries[1].id: ContractDetails(
            title: 'Exercice Budgétaire',
            version: '0.0.1',
          ),
        },
      );
      orderContracts = orderContracts.withDomainLayer(
        entries[0].id,
        layer: HexagonalDomainLayerSpec(
          persistencePolicy: DomainPersistencePolicySpec(
            repositoryPortName: 'AnalyticalNodeRepository',
            aggregateBoundary: 'AnalyticalNode',
            rules: const <String>['Code analytique unique par exercice'],
          ),
        ),
      );

      final outboundDoc = DomainOutboundMappings.parse(
        'external:\n'
        '  POST /erp/sync:\n',
      );
      final outboundCall = outboundDoc.calls.single;
      final patchedOutbound = outboundDoc.withDetails(
        outboundCall.id,
        OutboundCallDetails(
          outboundPortName: 'ErpSyncPort',
          resilience: OutboundResiliencePolicy(
            timeoutMs: 3000,
            maxRetries: 3,
          ),
        ),
      );

      final orderDomain = FunctionalDomain(
        id: 'dom_order',
        domainCode: 'order',
        name: 'Order',
        contracts: orderContracts,
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: <ApplicationUseCaseSpec>[
            ApplicationUseCaseSpec(
              id: 'uc_create',
              code: 'UC-001',
              name: 'CreateOrder',
              title: 'Créer une commande',
              emittedEvents: const <String>['OrderCreated'],
              states: const <ContractStage, ContractStatus>{
                ContractStage.code: ContractStatus.done,
              },
            ),
            ApplicationUseCaseSpec(
              id: 'uc_cancel',
              code: 'UC-002',
              name: 'CancelOrder',
              title: 'Annuler une commande',
              emittedEvents: const <String>['OrderCancelled'],
            ),
          ],
        ),
        inboundEndpoints: DomainInboundEndpoints.parse(
          'rest:\n'
          '  POST /orders:\n',
        ),
        outboundMappings: patchedOutbound,
      );
      const customerDomain = FunctionalDomain(
        id: 'dom_customer',
        domainCode: 'customer',
        name: 'Customer',
      );
      final billingDomain = FunctionalDomain(
        id: 'dom_billing',
        domainCode: 'billing',
        name: 'Billing',
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: <ApplicationUseCaseSpec>[
            ApplicationUseCaseSpec(
              id: 'uc_invoice',
              code: 'UC-003',
              name: 'InvoiceOrder',
              title: 'Facturer une commande',
            ),
          ],
        ),
      );

      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[orderDomain, customerDomain, billingDomain],
        techStacks: const <BuildTechStackProfile>[
          BuildTechStackProfile.tsNestJsPreset,
        ],
        microservices: const <Microservice>[
          Microservice(
            id: 'svc_order',
            domainId: 'dom_order',
            serviceCode: 'order-api',
            name: 'Order API',
            kind: DomainSystemKind.microservice,
          ),
        ],
        environments: const <LogicalEnvironment>[
          LogicalEnvironment(
            id: 'env_prod',
            domainId: 'dom_order',
            environmentCode: 'prod',
            name: 'Production',
          ),
        ],
        configurationEntries: const <ConfigurationEntry>[
          ConfigurationEntry(
            id: 'cfg_url',
            domainId: 'dom_order',
            environmentId: 'env_prod',
            configKey: 'ERP_BASE_URL',
            entryType: ConfigurationEntryType.plainVariable,
            plainValue: 'https://erp.example.com',
          ),
          ConfigurationEntry(
            id: 'cfg_secret',
            domainId: 'dom_order',
            environmentId: 'env_prod',
            configKey: 'ERP_API_TOKEN',
            entryType: ConfigurationEntryType.secret,
            encryptedValue: 'super_secret_ciphertext_never_exported',
          ),
        ],
      );
      final adrCatalog = AdrCatalog(
        records: <ArchitectureDecisionRecord>[
          ArchitectureDecisionRecord(
            id: 'adr_1',
            number: 1,
            title: 'Isolation hexagonale',
            scope: AdrScope.workspace,
            status: AdrStatus.accepted,
          ),
        ],
      );

      final bundle = OpenSpecSddExporter.buildBundle(
        domain: orderDomain,
        catalog: catalog,
        adrCatalog: adrCatalog,
        scope: OpenSpecScope.workspace,
        generatedAt: DateTime.utc(2026, 12, 7),
      );

      final paths = bundle.files.map((f) => f.relativePath).toList();
      expect(paths, <String>[
        'specs/domains/analytical-node/spec.md',
        'specs/domains/budget-exercise/spec.md',
        'specs/domains/customer/spec.md',
        'specs/domains/billing/spec.md',
        'specs/use-cases/create-order/spec.md',
        'specs/use-cases/cancel-order/spec.md',
        'specs/use-cases/invoice-order/spec.md',
        'specs/contracts/rest/openapi-order.yaml',
        'specs/contracts/rest/openapi-customer.yaml',
        'specs/contracts/rest/openapi-billing.yaml',
        'specs/contracts/events/order-created.yaml',
        'specs/contracts/events/order-cancelled.yaml',
        'specs/contracts/asyncapi/asyncapi.yaml',
        'specs/infrastructure/inbound/spec.md',
        'specs/infrastructure/outbound/spec.md',
        'specs/infrastructure/persistence/spec.md',
        'specs/infrastructure/environments/spec.md',
        'specs/architecture/context.md',
        'specs/architecture/containers.md',
        'specs/architecture/components.md',
        'specs/architecture/adr/README.md',
        'specs/architecture/adr/ADR-0001-isolation-hexagonale.md',
      ]);

      expect(bundle.domainsCount, 4);
      expect(bundle.useCasesCount, 3);
      expect(bundle.contractsCount, 6);
      expect(bundle.infrastructureCount, 4);
      expect(bundle.adrCount, 1);

      final openApiOrder = bundle.files
          .firstWhere((f) => f.id == 'contract_rest_order')
          .content;
      expect(openApiOrder, contains('openapi: 3.0.3'));
      expect(openApiOrder, contains("'/orders':"));

      final orderCreatedEvent = bundle.files
          .firstWhere((f) => f.id == 'contract_event_order-created')
          .content;
      expect(orderCreatedEvent, contains('event: OrderCreated'));
      expect(orderCreatedEvent, contains('domain: order'));

      final asyncApiYaml = bundle.files
          .firstWhere((f) => f.id == 'contract_asyncapi')
          .content;
      expect(asyncApiYaml, contains('asyncapi:'));
      expect(asyncApiYaml, contains('3.0.0'));
      expect(asyncApiYaml, contains('OrderCreated'));
      expect(asyncApiYaml, contains('OrderCancelled'));
      // 2 tasks/model (4, 2 done) + 2 tasks/useCase (6, 2 done) + 1 inbound (0 done) + 1 outbound (0 done) + 1 persistence (1 done) = 13 total, 5 done.
      expect(bundle.tasksDone, 5);
      expect(bundle.tasksTotal, 13);

      final modelMd = bundle.files
          .firstWhere((f) => f.id == 'domain_analytical-node')
          .content;
      expect(modelMd, contains('Structure cible (TypeScript / NestJS)'));
      expect(modelMd, contains('order'));

      final ucMd = bundle.files
          .firstWhere((f) => f.id == 'uc_create-order')
          .content;
      expect(ucMd, contains('Structure cible (TypeScript / NestJS)'));

      final inboundMd = bundle.files
          .firstWhere((f) => f.id == 'infra_inbound')
          .content;
      expect(inboundMd, contains('POST /orders'));
      expect(inboundMd, contains('Structure cible (TypeScript / NestJS)'));

      final outboundMd = bundle.files
          .firstWhere((f) => f.id == 'infra_outbound')
          .content;
      expect(outboundMd, contains('ErpSyncPort'));
      expect(outboundMd, contains('timeout `3000 ms`'));
      expect(outboundMd, contains('Structure cible (TypeScript / NestJS)'));

      final persistenceMd = bundle.files
          .firstWhere((f) => f.id == 'infra_persistence')
          .content;
      expect(persistenceMd, contains('AnalyticalNodeRepository'));
      expect(persistenceMd, contains('Structure cible (TypeScript / NestJS)'));

      final envMd = bundle.files
          .firstWhere((f) => f.id == 'infra_environments')
          .content;
      expect(envMd, contains('ERP_BASE_URL'));
      expect(envMd, contains('ERP_API_TOKEN'));
      expect(envMd, contains('[SECRET]'));
      expect(envMd, isNot(contains('super_secret_ciphertext_never_exported')));
      expect(envMd, contains('Structure cible (TypeScript / NestJS)'));

      final containersMd = bundle.files
          .firstWhere((f) => f.id == 'arch_containers')
          .content;
      expect(containersMd, contains('order-api'));

      final componentsMd = bundle.files
          .firstWhere((f) => f.id == 'arch_components')
          .content;
      expect(componentsMd, contains('POST /orders'));
    });

    test('exportToDirectory écrit l’arborescence specs/ et évite specs/specs si le dossier cible se nomme specs', () async {
      final tempRoot = await Directory.systemTemp.createTemp('openspec_specs_');
      addTearDown(() async {
        if (await tempRoot.exists()) {
          await tempRoot.delete(recursive: true);
        }
      });

      const domain = FunctionalDomain(
        id: 'dom_order',
        domainCode: 'order',
        name: 'Order',
      );
      final bundle = OpenSpecSddExporter.buildBundle(domain: domain);

      final repoDir = Directory('${tempRoot.path}${Platform.pathSeparator}repo');
      await OpenSpecSddExporter.exportToDirectory(
        bundle: bundle,
        outputDirectory: repoDir,
      );
      expect(
        File(
          '${repoDir.path}${Platform.pathSeparator}specs${Platform.pathSeparator}domains${Platform.pathSeparator}order${Platform.pathSeparator}spec.md',
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          '${repoDir.path}${Platform.pathSeparator}specs${Platform.pathSeparator}architecture${Platform.pathSeparator}context.md',
        ).existsSync(),
        isTrue,
      );
      expect(
        File(
          '${repoDir.path}${Platform.pathSeparator}specs${Platform.pathSeparator}architecture${Platform.pathSeparator}adr${Platform.pathSeparator}README.md',
        ).existsSync(),
        isTrue,
      );

      final directSpecsDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}specs',
      );
      await OpenSpecSddExporter.exportToDirectory(
        bundle: bundle,
        outputDirectory: directSpecsDir,
      );
      expect(
        File(
          '${directSpecsDir.path}${Platform.pathSeparator}domains${Platform.pathSeparator}order${Platform.pathSeparator}spec.md',
        ).existsSync(),
        isTrue,
      );
      expect(
        Directory(
          '${directSpecsDir.path}${Platform.pathSeparator}specs',
        ).existsSync(),
        isFalse,
      );
    });

    test('TechnicalDossierExporter consolide les 11 étapes de Design dans l’ordre et masque les secrets', () {
      final contracts = DomainContracts.parse(
        'models:\n'
        '  Order: model\n',
      );
      final domain = FunctionalDomain(
        id: 'dom_order',
        domainCode: 'order',
        name: 'Commandes',
        description: 'Gestion des commandes clients.',
        contracts: contracts,
        valueObjects: <ValueObjectSpec>[
          ValueObjectSpec(
            id: 'vo_money',
            technicalName: 'Money',
            name: 'Montant',
          ),
        ],
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: <ApplicationUseCaseSpec>[
            ApplicationUseCaseSpec(
              id: 'uc_create',
              code: 'UC-001',
              name: 'CreateOrder',
              title: 'Créer une commande',
            ),
          ],
        ),
        inboundEndpoints: DomainInboundEndpoints.parse(
          'rest:\n'
          '  POST /orders:\n',
        ),
        outboundMappings: DomainOutboundMappings.parse(
          'external:\n'
          '  POST /erp/orders:\n',
        ),
        frontendDesign: FrontendDesignSpec(
          screens: <FrontendScreenDesignSpec>[
            FrontendScreenDesignSpec(
              id: 'scr_orders',
              code: 'SCR-001',
              technicalName: 'OrdersListScreen',
              name: 'Liste des commandes',
              routePath: '/orders',
            ),
          ],
        ),
      );
      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[domain],
        techStacks: const <BuildTechStackProfile>[
          BuildTechStackProfile.tsNestJsPreset,
        ],
        microservices: const <Microservice>[
          Microservice(
            id: 'svc_order',
            domainId: 'dom_order',
            serviceCode: 'order-api',
            name: 'Order API',
            kind: DomainSystemKind.microservice,
          ),
        ],
        environments: const <LogicalEnvironment>[
          LogicalEnvironment(
            id: 'env_prod',
            domainId: 'dom_order',
            environmentCode: 'prod',
            name: 'Production',
          ),
        ],
        configurationEntries: const <ConfigurationEntry>[
          ConfigurationEntry(
            id: 'cfg_secret',
            domainId: 'dom_order',
            environmentId: 'env_prod',
            configKey: 'DB_PASSWORD',
            entryType: ConfigurationEntryType.secret,
            encryptedValue: 'top_secret_value_never_in_dossier',
          ),
        ],
      );
      final adrCatalog = AdrCatalog(
        records: <ArchitectureDecisionRecord>[
          ArchitectureDecisionRecord(
            id: 'adr_1',
            number: 1,
            title: 'Architecture Hexagonale',
            scope: AdrScope.workspace,
            status: AdrStatus.accepted,
          ),
        ],
      );

      final dossier = TechnicalDossierExporter.buildDossier(
        domain: domain,
        catalog: catalog,
        adrCatalog: adrCatalog,
      );

      expect(dossier.sections.map((s) => s.id).toList(), <String>[
        'domain_management',
        'systems_services',
        'architecture_decisions',
        'context_map',
        'models_contracts',
        'value_objects',
        'outbound_mapping',
        'usecase_orchestration',
        'inbound_entry_points',
        'infra_adapters',
        'frontend_design',
      ]);

      expect(dossier.fullMarkdown, contains('Sommaire des étapes de Design'));
      expect(dossier.fullMarkdown, contains('## 1. Domaines applicatifs & Environnements'));
      expect(dossier.fullMarkdown, contains('## 2. Applicatifs & Capabilities'));
      expect(dossier.fullMarkdown, contains('ADR-0001'));
      expect(dossier.fullMarkdown, contains('## 5. Modèles & Contrats'));
      expect(dossier.fullMarkdown, contains('Money'));
      expect(dossier.fullMarkdown, contains('POST /erp/orders'));
      expect(dossier.fullMarkdown, contains('CreateOrder'));
      expect(dossier.fullMarkdown, contains('POST /orders'));
      expect(dossier.fullMarkdown, contains('OrdersListScreen'));
      expect(dossier.fullMarkdown, contains('DB_PASSWORD'));
      expect(dossier.fullMarkdown, contains('[SECRET]'));
      expect(
        dossier.fullMarkdown,
        isNot(contains('top_secret_value_never_in_dossier')),
      );
    });
  });

  group('OpenSpecSddView & SpecForgeShell', () {
    testWidgets(
      'la tuile OpenSpec ouvre le préparateur Codebase, permet de basculer sur l’arborescence specs/ et d’exporter',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final tempExportRoot = Directory.systemTemp.createTempSync(
          'openspec_widget_export_',
        );
        addTearDown(() {
          if (tempExportRoot.existsSync()) {
            tempExportRoot.deleteSync(recursive: true);
          }
        });

        final domain = FunctionalDomain(
          id: 'dom_order',
          domainCode: 'order',
          name: 'Commandes',
          useCaseOrchestration: UseCaseOrchestrationSpec(
            useCases: <ApplicationUseCaseSpec>[
              ApplicationUseCaseSpec(
                id: 'uc_create',
                code: 'UC-001',
                name: 'CreateOrder',
                title: 'Créer une commande',
                serviceId: 'svc_order',
              ),
              ApplicationUseCaseSpec(
                id: 'uc_worker',
                code: 'UC-002',
                name: 'SyncOrderMetrics',
                title: 'Synchroniser les métriques',
                serviceId: 'svc_worker',
              ),
            ],
          ),
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(
          DomainCatalog(
            domains: <FunctionalDomain>[domain],
            microservices: const <Microservice>[
              Microservice(
                id: 'svc_order',
                domainId: 'dom_order',
                serviceCode: 'order-api',
                name: 'Service Backend Order',
                kind: DomainSystemKind.microservice,
              ),
              Microservice(
                id: 'svc_worker',
                domainId: 'dom_order',
                serviceCode: 'order-worker',
                name: 'Worker Order',
                kind: DomainSystemKind.monolith,
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          SuperSpecForgeApp(
            controller: controller,
            restoreLastProject: false,
            pickDirectory: (_) async => tempExportRoot.path,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        final openSpecCard = find.byKey(const ValueKey('design-link-openspec'));
        expect(openSpecCard, findsOneWidget);
        expect(
          find.descendant(
            of: openSpecCard,
            matching: find.text('Dossier technique & OpenSpec'),
          ),
          findsOneWidget,
        );
        await tester.ensureVisible(openSpecCard);
        await tester.pumpAndSettle();
        await tester.tap(openSpecCard);
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('openspec-sdd-view')), findsOneWidget);
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Design › Dossier technique & OpenSpec'),
          ),
          findsOneWidget,
        );

        // Sélecteur d'applicatif dans le fil d'Ariane (comme Modèles & Contrats).
        final serviceCrumb = find.byKey(const ValueKey('design-service-crumb'));
        expect(serviceCrumb, findsOneWidget);
        await tester.tap(serviceCrumb);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('design-service-option-svc_order')),
        );
        await tester.pumpAndSettle();
        expect(
          controller.activeDesignBackendServiceIdFor('dom_order'),
          'svc_order',
        );

        // Ordre des 3 onglets : Dossier technique < Arborescence specs/ & Export < Codebase · Prompt IA.
        final dossierTabX = tester
            .getTopLeft(find.byKey(const ValueKey('openspec-tab-dossier')))
            .dx;
        final treeTabX = tester
            .getTopLeft(find.byKey(const ValueKey('openspec-tab-tree')))
            .dx;
        final codebaseTabX = tester
            .getTopLeft(find.byKey(const ValueKey('openspec-tab-codebase')))
            .dx;
        expect(dossierTabX, lessThan(treeTabX));
        expect(treeTabX, lessThan(codebaseTabX));

        // Onglet 1 (par défaut) : Dossier technique couvrant les étapes de Design,
        // sans filtre Workspace redondant avec le fil d'Ariane.
        expect(
          find.byKey(const ValueKey('openspec-dossier-scope-toggle')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('openspec-scope-toggle')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('openspec-dossier-section-all')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-dossier-section-models_contracts')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('openspec-dossier-section-usecase_orchestration'),
          ),
          findsOneWidget,
        );
        final ucSectionTile = find.byKey(
          const ValueKey('openspec-dossier-section-usecase_orchestration'),
        );
        await tester.ensureVisible(ucSectionTile);
        await tester.pumpAndSettle();
        await tester.tap(ucSectionTile);
        await tester.pumpAndSettle();
        final activeDossierTitle = tester.widget<Text>(
          find.byKey(const ValueKey('openspec-dossier-active-title')),
        );
        expect(
          activeDossierTitle.data,
          contains('Cas d’usage & Orchestration'),
        );

        // Basculer sur l'onglet 2 : Arborescence specs/ & Export.
        await tester.tap(find.byKey(const ValueKey('openspec-tab-tree')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('openspec-file-domain_order')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-uc_create-order')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-uc_sync-order-metrics')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-contract_rest_order')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-contract_asyncapi')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-infra_inbound')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-infra_outbound')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-infra_persistence')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-infra_environments')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-arch_context')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-arch_containers')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-arch_components')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-file-arch_adr_readme')),
          findsOneWidget,
        );

        // Poignée de split horizontale entre l'arborescence specs/ et l'aperçu.
        final splitHandle = find.byKey(const ValueKey('openspec-split-handle'));
        expect(splitHandle, findsOneWidget);
        final initialTreeWidth = tester
            .getSize(find.byKey(const ValueKey('openspec-tree-pane')))
            .width;
        await tester.drag(splitHandle, const Offset(100, 0));
        await tester.pumpAndSettle();
        final widenedTreeWidth = tester
            .getSize(find.byKey(const ValueKey('openspec-tree-pane')))
            .width;
        expect(widenedTreeWidth, greaterThan(initialTreeWidth));

        // Double-clic sur la poignée : réinitialise la largeur par défaut.
        final handleCenter = tester.getCenter(splitHandle);
        await tester.tapAt(handleCenter);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(handleCenter);
        await tester.pumpAndSettle();
        expect(
          tester
              .getSize(find.byKey(const ValueKey('openspec-tree-pane')))
              .width,
          closeTo(initialTreeWidth, 1.0),
        );

        await tester.tap(
          find.byKey(const ValueKey('openspec-file-contract_rest_order')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('api-contract-openapi-viewer')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('openspec-file-contract_asyncapi')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('api-contract-asyncapi-viewer')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('openspec-file-uc_create-order')),
        );
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('openspec-active-file-path')),
            matching: find.text('specs/use-cases/create-order/spec.md'),
          ),
          findsOneWidget,
        );

        // Choisir le dossier via pickDirectory puis exporter.
        final browseBtn = find.byKey(
          const ValueKey('openspec-browse-dir-btn'),
        );
        await tester.ensureVisible(browseBtn);
        await tester.pumpAndSettle();
        await tester.tap(browseBtn);
        await tester.pumpAndSettle();

        final exportBtn = find.byKey(const ValueKey('openspec-export-btn'));
        await tester.ensureVisible(exportBtn);
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.tap(exportBtn);
          for (var i = 0; i < 60; i++) {
            await tester.pump();
            if (find
                .byKey(const ValueKey('openspec-export-status'))
                .evaluate()
                .isNotEmpty) {
              break;
            }
            await Future<void>.delayed(const Duration(milliseconds: 25));
          }
        });
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('openspec-export-status')),
          findsOneWidget,
        );
        expect(
          File(
            '${tempExportRoot.path}${Platform.pathSeparator}specs${Platform.pathSeparator}domains${Platform.pathSeparator}order${Platform.pathSeparator}spec.md',
          ).existsSync(),
          isTrue,
        );
        expect(
          File(
            '${tempExportRoot.path}${Platform.pathSeparator}specs${Platform.pathSeparator}use-cases${Platform.pathSeparator}create-order${Platform.pathSeparator}spec.md',
          ).existsSync(),
          isTrue,
        );
        expect(
          File(
            '${tempExportRoot.path}${Platform.pathSeparator}specs${Platform.pathSeparator}architecture${Platform.pathSeparator}context.md',
          ).existsSync(),
          isTrue,
        );

        // Basculer sur l'onglet 2 : Codebase · Prompt IA (style ReverseEngineeringView).
        await tester.tap(find.byKey(const ValueKey('openspec-tab-codebase')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('openspec-included-paths')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-excluded-paths')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('openspec-instructions')),
          findsOneWidget,
        );
        await tester.enterText(
          find.byKey(const ValueKey('openspec-instructions')),
          'Consigne test order',
        );
        await tester.pumpAndSettle();

        final previewTile = find.byKey(
          const ValueKey('openspec-prompt-preview'),
        );
        await tester.ensureVisible(previewTile);
        await tester.pumpAndSettle();
        await tester.tap(previewTile);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('openspec-prompt-text')),
            matching: find.textContaining('Consigne test order'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('openspec-prompt-text')),
            matching: find.textContaining('order-api'),
          ),
          findsOneWidget,
        );

        // Retour au menu Design.
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-design-view')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'ApiContractNativeViewer rend interactivement OpenAPI 3.0.3 (filtres HTTP, paramètres, \$ref) et AsyncAPI 3.0.0',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const openApiYaml = '''
openapi: 3.0.3
info:
  title: Order REST API
  version: 2.1.0
  description: API de gestion des commandes
servers:
  - url: https://prod.order.local
    description: Production
paths:
  '/orders/{orderId}':
    get:
      tags:
        - orders
      summary: Consulter une commande
      operationId: getOrderById
      parameters:
        - name: orderId
          in: path
          required: true
          schema:
            type: string
            format: uuid
      responses:
        '200':
          description: Commande trouvée
          content:
            application/json:
              schema:
                \$ref: '#/components/schemas/OrderDto'
  '/orders':
    post:
      tags:
        - orders
      summary: Créer une commande
      operationId: createOrder
      requestBody:
        required: true
        content:
          application/json:
            schema:
              \$ref: '#/components/schemas/OrderDto'
      responses:
        '201':
          description: Commande créée
components:
  schemas:
    OrderDto:
      type: object
      required:
        - id
      properties:
        id:
          type: string
          format: uuid
        totalAmount:
          type: number
''';

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ApiContractNativeViewer(yamlSource: openApiYaml),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('api-contract-openapi-viewer')),
          findsOneWidget,
        );
        expect(find.text('Order REST API'), findsOneWidget);
        expect(find.text('v2.1.0'), findsOneWidget);
        expect(find.text('/orders/{orderId}'), findsOneWidget);
        expect(find.text('/orders'), findsOneWidget);
        expect(find.text('totalAmount'), findsWidgets);

        // Filtrage par méthode POST -> masque GET /orders/{orderId}.
        await tester.tap(find.byKey(const ValueKey('api-contract-filter-POST')));
        await tester.pumpAndSettle();
        expect(find.text('/orders/{orderId}'), findsNothing);
        expect(find.text('/orders'), findsOneWidget);

        // Rendu AsyncAPI 3.0.0 natif.
        const asyncApiYaml = '''
asyncapi: 3.0.0
info:
  title: Order AsyncAPI
  version: 1.0.0
defaultContentType: application/json
servers:
  prod:
    host: prod.order.local:9092
    protocol: kafka
    description: Kafka Prod
channels:
  order_created:
    address: order.created.v1
    messages:
      OrderCreated:
        \$ref: '#/components/messages/OrderCreated'
operations:
  publish_order_created:
    action: send
    channel:
      \$ref: '#/channels/order_created'
    messages:
      - \$ref: '#/channels/order_created/messages/OrderCreated'
components:
  messages:
    OrderCreated:
      name: OrderCreated
      contentType: application/json
      payload:
        type: object
        required:
          - orderId
        properties:
          orderId:
            type: string
            format: uuid
''';

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: ApiContractNativeViewer(yamlSource: asyncApiYaml),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('api-contract-asyncapi-viewer')),
          findsOneWidget,
        );
        expect(find.text('Order AsyncAPI'), findsOneWidget);
        expect(find.text('order.created.v1'), findsOneWidget);
        expect(find.text('OrderCreated'), findsWidgets);
        expect(find.text('orderId'), findsWidgets);
      },
    );
  });
}
