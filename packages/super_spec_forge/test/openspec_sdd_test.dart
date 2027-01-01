import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:yaml/yaml.dart';

import 'classic_menu.dart';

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
    test(
      'génère le prompt Codebase avec arborescence specs/ et ADR acceptés',
      () {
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
      },
    );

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
          resilience: OutboundResiliencePolicy(timeoutMs: 3000, maxRetries: 3),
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
        'specs/domains/analytical-node/schemas.yaml',
        'specs/domains/budget-exercise/spec.md',
        'specs/domains/budget-exercise/schemas.yaml',
        'specs/domains/customer/spec.md',
        'specs/domains/billing/spec.md',
        'specs/use-cases/create-order/spec.md',
        'specs/use-cases/cancel-order/spec.md',
        'specs/use-cases/invoice-order/spec.md',
        'specs/contracts/rest/openapi-order.yaml',
        'specs/contracts/rest/openapi-customer.yaml',
        'specs/contracts/rest/openapi-billing.yaml',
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
      expect(bundle.contractsCount, 4);
      expect(bundle.infrastructureCount, 4);
      expect(bundle.adrCount, 1);

      final openApiOrder = bundle.files
          .firstWhere((f) => f.id == 'contract_rest_order')
          .content;
      expect(openApiOrder, contains('openapi: 3.0.3'));
      expect(openApiOrder, contains("'/orders':"));

      final asyncApiYaml = bundle.files
          .firstWhere((f) => f.id == 'contract_asyncapi')
          .content;
      expect(asyncApiYaml, contains('asyncapi:'));
      expect(asyncApiYaml, contains('3.0.0'));
      expect(asyncApiYaml, isNot(contains('OrderCreated')));
      expect(asyncApiYaml, isNot(contains('OrderCancelled')));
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

    test('exporte dans specs/contracts/events/ uniquement les messages AsyncAPI (entrants et sortants)', () {
      var contracts = DomainContracts.parse(
        'models:\n'
        '  Direction: model\n',
      );
      final dirEntry = contracts.groups.expand((g) => g.children).single;
      contracts = contracts.withDomainLayer(
        dirEntry.id,
        layer: HexagonalDomainLayerSpec(
          domainEvents: <DomainEventSpec>[
            DomainEventSpec(
              id: 'evt_domain_layer',
              name: 'publishDirectionCreated',
              title: 'Publication Direction créée',
            ),
          ],
        ),
      );

      var inboundDoc = DomainInboundEndpoints.parse(
        'events:\n'
        '  SUBSCRIBE budget.direction.archived:\n',
      );
      final inboundAsync = inboundDoc.endpoints.single;
      inboundDoc = inboundDoc.withDetails(
        inboundAsync.id,
        EndpointDetails(
          title: 'Archivage direction reçu',
          description: 'Consomme l’événement d’archivage.',
          asyncProtocol: 'kafka',
          messageName: 'DirectionArchivedEvent',
          requestSource:
              'payload:\n'
              '  directionId: string!\n'
              '  archivedAt: date-time!\n',
        ),
      );

      var outboundDoc = DomainOutboundMappings.parse(
        'events:\n'
        '  PUBLISH budget.direction.created:\n',
      );
      final outboundAsync = outboundDoc.calls.single;
      outboundDoc = outboundDoc.withDetails(
        outboundAsync.id,
        OutboundCallDetails(
          title: 'Direction créée publiée',
          description: 'Publie la création d’une direction.',
          asyncProtocol: 'kafka',
          messageName: 'DirectionCreatedEvent',
          requestSource:
              'payload:\n'
              '  directionId: string!\n'
              '  code: string!\n',
        ),
      );

      final domain = FunctionalDomain(
        id: 'dom_budget',
        domainCode: 'budget',
        name: 'Budget',
        contracts: contracts,
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: <ApplicationUseCaseSpec>[
            ApplicationUseCaseSpec(
              id: 'uc_create_dir',
              code: 'UC-001',
              name: 'CreateDirection',
              emittedEvents: const <String>['DirectionCreated'],
            ),
          ],
        ),
        inboundEndpoints: inboundDoc,
        outboundMappings: outboundDoc,
      );

      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[domain],
        boundedContexts: <BoundedContext>[
          BoundedContext(
            id: 'bc_budget',
            code: 'budget-ref',
            name: 'Référentiel Budget',
            domainId: domain.id,
            publishedEvents: <PublishedEventSpec>[
              PublishedEventSpec(
                id: 'pub_dir',
                name: 'DirectionCreeeContextMap',
                channel: 'budget.referentiel.events.v1',
              ),
            ],
          ),
        ],
      );

      final bundle = OpenSpecSddExporter.buildBundle(
        domain: domain,
        catalog: catalog,
        scope: OpenSpecScope.domain,
        generatedAt: DateTime.utc(2026, 12, 9),
      );

      final eventFiles = bundle.files
          .where((f) => f.folderGroup == 'contracts/events')
          .toList();
      expect(eventFiles.map((f) => f.relativePath).toList(), <String>[
        'specs/contracts/events/direction-archived-event.yaml',
        'specs/contracts/events/direction-created-event.yaml',
      ]);

      final createdYaml = eventFiles
          .firstWhere(
            (f) => f.relativePath.endsWith('direction-created-event.yaml'),
          )
          .content;
      expect(createdYaml, contains('event: DirectionCreatedEvent'));
      expect(createdYaml, contains('channel: budget.direction.created'));
      expect(createdYaml, contains('directionId:'));
      expect(createdYaml, contains('code:'));

      final asyncApiYaml = bundle.files
          .firstWhere((f) => f.id == 'contract_asyncapi')
          .content;
      expect(asyncApiYaml, contains('DirectionArchivedEvent'));
      expect(asyncApiYaml, contains('DirectionCreatedEvent'));
      expect(asyncApiYaml, isNot(contains('publishDirectionCreated')));
      expect(asyncApiYaml, isNot(contains('DirectionCreeeContextMap')));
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

      final repoDir = Directory(
        '${tempRoot.path}${Platform.pathSeparator}repo',
      );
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
        Directory('${directSpecsDir.path}${Platform.pathSeparator}specs')
            .existsSync(),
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
      expect(
        dossier.fullMarkdown,
        contains('## 1. Domaines applicatifs & Environnements'),
      );
      expect(
        dossier.fullMarkdown,
        contains('## 2. Applicatifs & Capabilities'),
      );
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

    test('exporte les attributs, sous-attributs, Value Objects, références et relations des modèles dans OpenSpecSddExporter et TechnicalDossierExporter', () {
      var contracts = DomainContracts.parse(
        'models:\n'
        '  CostCenter: model\n'
        '  Direction: model\n',
      );
      final entries = contracts.groups.expand((g) => g.children).toList();
      final costCenterNode = entries[0];
      final directionNode = entries[1];

      contracts = contracts.withModel(
        costCenterNode.id,
        object: BusinessObjectSpec(
          id: costCenterNode.id,
          name: 'Centre de coûts',
          technicalName: 'CostCenter',
          description: 'Unité analytique de suivi budgétaire.',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_code',
              name: 'code',
              type: BusinessAttributeType.valueObject,
              valueObjectId: 'vo_cc_code',
              required: true,
              unique: true,
              description: 'Identifiant métier du centre',
            ),
            BusinessAttribute(
              id: 'attr_direction',
              name: 'directionId',
              type: BusinessAttributeType.reference,
              referenceObjectId: directionNode.id,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_metadata',
              name: 'metadata',
              type: BusinessAttributeType.object,
              children: <BusinessAttribute>[
                BusinessAttribute(
                  id: 'attr_owner',
                  name: 'ownerEmail',
                  type: BusinessAttributeType.email,
                  nullable: true,
                ),
              ],
            ),
          ],
          relations: <BusinessRelation>[
            BusinessRelation(
              id: 'rel_dir',
              name: 'direction',
              targetObjectId: directionNode.id,
              cardinality: BusinessRelationCardinality.oneToOne,
              required: true,
              description: 'Direction de rattachement',
            ),
          ],
        ),
      );

      final domain = FunctionalDomain(
        id: 'dom_cc',
        domainCode: 'cost-center',
        name: 'Centres de coûts',
        contracts: contracts,
        valueObjects: <ValueObjectSpec>[
          ValueObjectSpec(
            id: 'vo_cc_code',
            technicalName: 'CostCenterCode',
            name: 'Code centre de coûts',
          ),
        ],
      );
      final catalog = DomainCatalog(domains: <FunctionalDomain>[domain]);

      final bundle = OpenSpecSddExporter.buildBundle(
        domain: domain,
        catalog: catalog,
        generatedAt: DateTime.utc(2026, 12, 7),
      );

      final costCenterMd = bundle.files
          .firstWhere(
            (f) => f.relativePath == 'specs/domains/cost-center/spec.md',
          )
          .content;
      expect(costCenterMd, contains('Unité analytique de suivi budgétaire.'));
      expect(
        costCenterMd,
        contains(
          '- `code` : `vo:CostCenterCode` (requis ; unique) — Identifiant métier du centre',
        ),
      );
      expect(
        costCenterMd,
        contains('- `directionId` : `ref:Direction` (requis)'),
      );
      expect(costCenterMd, contains('- `metadata` : `object`'));
      expect(costCenterMd, contains('  - `ownerEmail` : `email` (nullable)'));
      expect(
        costCenterMd,
        contains(
          '- **Relation** `direction` → `Direction` (1:1, requis) — Direction de rattachement',
        ),
      );
      expect(costCenterMd, isNot(contains('Aucun attribut défini')));

      final directionMd = bundle.files
          .firstWhere(
            (f) => f.relativePath == 'specs/domains/direction/spec.md',
          )
          .content;
      expect(directionMd, contains('- Aucun attribut défini dans le modèle.'));

      final costCenterSchemasEntry = bundle.files.firstWhere(
        (f) => f.relativePath == 'specs/domains/cost-center/schemas.yaml',
      );
      expect(costCenterSchemasEntry.kind, OpenSpecFileKind.domainSchemas);
      final parsedYaml = loadYaml(costCenterSchemasEntry.content) as YamlMap;
      expect(
        parsedYaml[r'$schema'],
        'https://json-schema.org/draft/2020-12/schema',
      );
      expect(parsedYaml['title'], 'CostCenter');
      expect(parsedYaml['type'], 'object');
      final yamlProps = parsedYaml['properties'] as YamlMap;
      expect(
        (yamlProps['code'] as YamlMap)['x-value-object'],
        'CostCenterCode',
      );
      expect((yamlProps['directionId'] as YamlMap)['x-reference'], 'Direction');
      final metadataProps =
          (yamlProps['metadata'] as YamlMap)['properties'] as YamlMap;
      expect((metadataProps['ownerEmail'] as YamlMap)['format'], 'email');
      final directionSchema = yamlProps['direction'] as YamlMap;
      expect(directionSchema['type'], 'string');
      expect(directionSchema['x-ref-technical-name'], 'Direction');

      final dossier = TechnicalDossierExporter.buildDossier(
        domain: domain,
        catalog: catalog,
        generatedAt: DateTime.utc(2026, 12, 7),
      );
      expect(
        dossier.fullMarkdown,
        contains(
          '| `code` | `vo:CostCenterCode` | Oui | unique | Identifiant métier du centre |',
        ),
      );
      expect(
        dossier.fullMarkdown,
        contains('| `directionId` | `ref:Direction` | Oui | — | — |'),
      );
      expect(
        dossier.fullMarkdown,
        contains('| `metadata.ownerEmail` | `email` | Non | nullable | — |'),
      );
      expect(
        dossier.fullMarkdown,
        contains(
          '- `direction` → `Direction` (1:1 · requis) — Direction de rattachement',
        ),
      );
    });

    test(
      'émet des puces OpenSpec GIVEN / WHEN / THEN / AND distinctes pour les Use Cases, modèles et infrastructure',
      () {
        var contracts = DomainContracts.parse(
          'models:\n'
          '  ForecastBudget: model\n'
          '  AuditEntry: model\n',
        );
        final entries = contracts.groups.expand((g) => g.children).toList();
        final budgetEntry = entries[0];
        contracts = contracts
            .withBusinessRules(budgetEntry.id, <BusinessRuleSpec>[
              BusinessRuleSpec(
                id: 'rg_return_reason',
                code: 'RG-001',
                title: 'Motif de renvoi obligatoire',
                trigger: 'un renvoi en révision est demandé par la DSI',
                condition: 'le motif de renvoi est vide',
                effect: 'la transition vers revision_requested est refusée',
                errorMessage: 'MissingArbitrationReason',
              ),
            ])
            .withDomainLayer(
              budgetEntry.id,
              layer: HexagonalDomainLayerSpec(
                persistencePolicy: DomainPersistencePolicySpec(
                  repositoryPortName: 'ForecastBudgetRepository',
                  aggregateBoundary: 'ForecastBudget',
                ),
              ),
            );

        final outboundDoc = DomainOutboundMappings.parse(
          'external:\n'
          '  POST /notifications/send:\n',
        );
        final outboundCall = outboundDoc.calls.single;
        final patchedOutbound = outboundDoc.withDetails(
          outboundCall.id,
          OutboundCallDetails(
            outboundPortName: 'NotificationPort',
            resilience: OutboundResiliencePolicy(timeoutMs: 2000, maxRetries: 2),
          ),
        );

        final domain = FunctionalDomain(
          id: 'dom_budget',
          domainCode: 'budget',
          name: 'Budget',
          contracts: contracts,
          useCaseOrchestration: UseCaseOrchestrationSpec(
            useCases: <ApplicationUseCaseSpec>[
              ApplicationUseCaseSpec(
                id: 'uc_return',
                code: 'UC-010',
                name: 'ReturnDirectionForRevision',
                title: 'Renvoyer une direction en révision',
                scenarios: <UseCaseScenarioSpec>[
                  UseCaseScenarioSpec(
                    id: 'scn_nominal',
                    name: 'Scénario nominal : Renvoi pour révision par la DSI',
                    given: const <String>[
                      'le budget prévisionnel de la Direction RH est à l’état submitted_v0',
                      'l’utilisateur authentifié dispose du rôle DSI',
                    ],
                    when: const <String>[
                      'la DSI déclenche le renvoi avec le motif Justification insuffisante',
                      'la commande porte l’identifiant du budget cible',
                    ],
                    then: const <String>[
                      'le budget passe à revision_requested et réouvre la saisie',
                      'l’événement DirectionReturnedForRevision est publié',
                    ],
                  ),
                ],
              ),
              ApplicationUseCaseSpec(
                id: 'uc_freeze',
                code: 'UC-011',
                name: 'FreezeFiscalYearBudget',
                title: 'Geler le budget annuel',
                emittedEvents: const <String>['FiscalYearBudgetFrozen'],
              ),
            ],
          ),
          inboundEndpoints: DomainInboundEndpoints.parse(
            'rest:\n'
            '  POST /budgets/{id}/return:\n',
          ),
          outboundMappings: patchedOutbound,
        );

        final bundle = OpenSpecSddExporter.buildBundle(
          domain: domain,
          generatedAt: DateTime.utc(2026, 12, 9),
        );

        final ucReturnMd = bundle.files
            .firstWhere((f) => f.id == 'uc_return-direction-for-revision')
            .content;
        expect(
          ucReturnMd,
          contains(
            '#### Scenario: Scénario nominal : Renvoi pour révision par la DSI\n'
            '- **GIVEN** le budget prévisionnel de la Direction RH est à l’état submitted_v0\n'
            '- **AND** l’utilisateur authentifié dispose du rôle DSI\n'
            '- **WHEN** la DSI déclenche le renvoi avec le motif Justification insuffisante\n'
            '- **AND** la commande porte l’identifiant du budget cible\n'
            '- **THEN** le budget passe à revision_requested et réouvre la saisie\n'
            '- **AND** l’événement DirectionReturnedForRevision est publié',
          ),
        );
        expect(ucReturnMd, isNot(contains('*(Given:')));
        expect(ucReturnMd, isNot(contains(' saisie AND ')));

        final ucFreezeMd = bundle.files
            .firstWhere((f) => f.id == 'uc_freeze-fiscal-year-budget')
            .content;
        expect(
          ucFreezeMd,
          contains(
            '- **WHEN** valid `FreezeFiscalYearBudget` input is submitted\n'
            '- **THEN** expected `FreezeFiscalYearBudget` output is produced\n'
            '- **AND** domain events `FiscalYearBudgetFrozen` are emitted',
          ),
        );

        final budgetModelMd = bundle.files
            .firstWhere((f) => f.id == 'domain_forecast-budget')
            .content;
        expect(
          budgetModelMd,
          contains(
            '#### Scenario: RG-001 — Motif de renvoi obligatoire\n'
            '- **WHEN** un renvoi en révision est demandé par la DSI\n'
            '- **AND** le motif de renvoi est vide\n'
            '- **THEN** la transition vers revision_requested est refusée\n'
            '- **AND** error message `MissingArbitrationReason` is returned on violation',
          ),
        );

        final auditModelMd = bundle.files
            .firstWhere((f) => f.id == 'domain_audit-entry')
            .content;
        expect(
          auditModelMd,
          contains(
            '- **WHEN** a `AuditEntry` payload is validated\n'
            '- **THEN** schema constraints hold\n'
            '- **AND** domain invariants are satisfied',
          ),
        );

        final inboundMd = bundle.files
            .firstWhere((f) => f.id == 'infra_inbound')
            .content;
        expect(
          inboundMd,
          contains(
            '- **WHEN** a request or message arrives on `POST /budgets/{id}/return`\n'
            '- **THEN** input DTO validation is enforced\n'
            '- **AND** security policy (`default`) is verified\n'
            '- **AND** the request is delegated to the target Use Case',
          ),
        );

        final outboundMd = bundle.files
            .firstWhere((f) => f.id == 'infra_outbound')
            .content;
        expect(
          outboundMd,
          contains(
            '- **WHEN** the domain invokes `NotificationPort`\n'
            '- **THEN** domain DTOs are translated through the Anti-Corruption Layer\n'
            '- **AND** the call is protected by timeout (`2000 ms`), retries (`2`) and circuit-breaker (`on`)',
          ),
        );

        final persistenceMd = bundle.files
            .firstWhere((f) => f.id == 'infra_persistence')
            .content;
        expect(
          persistenceMd,
          contains(
            '- **WHEN** `ForecastBudgetRepository` persists or loads `ForecastBudget`\n'
            '- **THEN** concurrency strategy (`optimisticVersion`) is enforced\n'
            '- **AND** deletion strategy (`softDelete`) is respected',
          ),
        );

        final prompt = buildOpenSpecCodebasePrompt(
          domains: <FunctionalDomain>[domain],
        );
        expect(prompt, contains('- **GIVEN**'));
        expect(prompt, contains('- **AND**'));
      },
    );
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
            menuModeController: classicMenu(),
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
          find.byKey(
            const ValueKey('openspec-dossier-section-models_contracts'),
          ),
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
        final browseBtn = find.byKey(const ValueKey('openspec-browse-dir-btn'));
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
        await tester.tap(
          find.byKey(const ValueKey('api-contract-filter-POST')),
        );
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

        // Rendu GraphQL SDL natif + export OpenSpec contracts/graphql/.
        final gqlDomain = FunctionalDomain(
          id: 'dom_gql',
          domainCode: 'companies',
          name: 'Companies',
          inboundEndpoints: DomainInboundEndpoints.parse('''
rest:
  GET /companies:
graphql:
  QUERY companyById:
  MUTATION createCompany:
'''),
        );
        final gqlBundle = OpenSpecSddExporter.buildBundle(
          domain: gqlDomain,
          generatedAt: DateTime.utc(2026, 12, 17),
        );
        final gqlEntry = gqlBundle.files.firstWhere(
          (f) => f.relativePath == 'specs/contracts/graphql/schema-companies.graphql',
        );
        expect(gqlEntry.kind, OpenSpecFileKind.contractGraphQl);
        expect(gqlEntry.content, contains('type Query {'));
        expect(gqlEntry.content, contains('type Mutation {'));
        expect(gqlEntry.content, contains('companyById'));

        final restEntry = gqlBundle.files.firstWhere(
          (f) => f.relativePath == 'specs/contracts/rest/openapi-companies.yaml',
        );
        expect(restEntry.content, contains('/companies'));
        expect(restEntry.content, isNot(contains('companyById')));

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ApiContractNativeViewer(
                yamlSource: gqlEntry.content,
                fileLabel: gqlEntry.relativePath,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('api-contract-graphql-viewer')),
          findsOneWidget,
        );
        expect(find.textContaining('companyById'), findsWidgets);
        expect(find.textContaining('createCompany'), findsWidgets);
      },
    );

    testWidgets(
      'JsonSchemaNativeViewer rend un JSON Schema 2020-12 YAML (contraintes, VO, filtres, \$ref, exemple JSON et repli)',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const schemaYaml = r'''
$schema: https://json-schema.org/draft/2020-12/schema
title: Direction
type: object
description: Axe organisationnel de l'entreprise (ex. DSI, RH).
additionalProperties: false
required:
  - id
  - directionCode
properties:
  id:
    type: string
    format: uuid
    description: Clé primaire technique
    examples:
      - b2c3d4e5-f6a7-8901-bcde-f01234567890
  directionCode:
    type: string
    description: Code court normalisé de la direction
    minLength: 2
    maxLength: 32
    pattern: '^[A-Z0-9_-]+$'
    examples:
      - DSI
      - RH
    x-searchable: true
    x-database-index: true
    x-value-object: DirectionCode
    x-value-object-scope: domain
  status:
    type: string
    enum:
      - ACTIVE
      - ARCHIVED
    default: ACTIVE
  budgetSummary:
    $ref: '#/$defs/BudgetSummary'
$defs:
  BudgetSummary:
    type: object
    required:
      - amountEur
    properties:
      amountEur:
        type: number
        minimum: 0
''';

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: JsonSchemaNativeViewer(
                yamlSource: schemaYaml,
                fileLabel: 'specs/domains/direction/schemas.yaml',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('json-schema-native-viewer')),
          findsOneWidget,
        );
        expect(find.text('JSON Schema 2020-12'), findsOneWidget);
        expect(find.text('Direction'), findsOneWidget);
        expect(find.text('directionCode'), findsOneWidget);
        expect(find.text('VO: DirectionCode (domain)'), findsOneWidget);
        expect(find.text('longueur: 2..32'), findsOneWidget);
        expect(find.text(r'pattern: ^[A-Z0-9_-]+$'), findsOneWidget);
        expect(find.text('DB index'), findsOneWidget);
        expect(find.text('searchable'), findsOneWidget);
        expect(find.text('DSI'), findsOneWidget);
        expect(find.text('ACTIVE'), findsOneWidget);
        // La propriété imbriquée via $ref est résolue et visible.
        expect(find.text('amountEur'), findsOneWidget);

        // Filtre Value Objects -> masque id et status, conserve directionCode.
        await tester.tap(find.byKey(const ValueKey('json-schema-filter-VO')));
        await tester.pumpAndSettle();
        expect(find.text('directionCode'), findsOneWidget);
        expect(find.text('id'), findsNothing);
        expect(find.text('status'), findsNothing);

        // Retour sur Tous puis recherche sur un sous-champ imbriqué.
        await tester.tap(find.byKey(const ValueKey('json-schema-filter-ALL')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('json-schema-search-field')),
          'amountEur',
        );
        await tester.pumpAndSettle();
        expect(find.text('budgetSummary'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('json-schema-prop-budgetSummary.amountEur')),
          findsOneWidget,
        );
        expect(find.text('directionCode'), findsNothing);

        // Déplier l'exemple JSON synthétisé.
        await tester.enterText(
          find.byKey(const ValueKey('json-schema-search-field')),
          '',
        );
        await tester.pumpAndSettle();
        final exampleToggle = find.byKey(
          const ValueKey('json-schema-example-toggle'),
        );
        await tester.ensureVisible(exampleToggle);
        await tester.pumpAndSettle();
        await tester.tap(exampleToggle);
        await tester.pumpAndSettle();
        final exampleText = tester.widget<SelectableText>(
          find.byKey(const ValueKey('json-schema-example-text')),
        );
        expect(exampleText.data, contains('"directionCode": "DSI"'));
        expect(
          exampleText.data,
          contains('"id": "b2c3d4e5-f6a7-8901-bcde-f01234567890"'),
        );

        // Repli propre sur YAML invalide.
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: JsonSchemaNativeViewer(yamlSource: ': [invalid yaml'),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('json-schema-fallback-viewer')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'OpenSpecSddView affiche le visualiseur natif pour specs/domains/<model>/schemas.yaml',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var contracts = DomainContracts.parse('models:\n  Direction: model\n');
        final dirEntry = contracts.groups.expand((g) => g.children).single;
        contracts = contracts.withModel(
          dirEntry.id,
          object: BusinessObjectSpec(
            id: dirEntry.id,
            name: 'Direction',
            technicalName: 'Direction',
            description: 'Direction organisationnelle.',
            attributes: <BusinessAttribute>[
              BusinessAttribute(
                id: 'attr_code',
                name: 'directionCode',
                type: BusinessAttributeType.string,
                required: true,
                description: 'Code normalisé de la direction',
              ),
            ],
          ),
        );

        final domain = FunctionalDomain(
          id: 'dom_dir',
          domainCode: 'direction',
          name: 'Référentiel',
          contracts: contracts,
        );
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
          adrCatalogStore: _MemoryAdrCatalogStore(),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(
          DomainCatalog(domains: <FunctionalDomain>[domain]),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: OpenSpecSddView(
                controller: controller,
                onBack: () {},
                onManageDomains: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('openspec-tab-tree')));
        await tester.pumpAndSettle();

        final schemasTile = find.byKey(
          const ValueKey('openspec-file-domain_schemas_direction'),
        );
        expect(schemasTile, findsOneWidget);
        await tester.tap(schemasTile);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('json-schema-native-viewer')),
          findsOneWidget,
        );
        expect(find.text('Visualiseur natif'), findsOneWidget);
        expect(find.text('directionCode'), findsOneWidget);

        // Bascule sur la vue YAML brute.
        await tester.tap(find.text('YAML'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('openspec-raw-markdown')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('json-schema-native-viewer')),
          findsNothing,
        );
      },
    );
  });

  group('MarkdownRulesPreview', () {
    testWidgets(
      'rend les tableaux GFM (alignements, pipes échappés, <br>, inline) et les citations',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1200, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const md = '''
## 3. Décisions d'architecture (ADR)

> Généré par **SuperSpecForge** · _Aperçu technique_

| Code | Titre | Statut | Score |
| :--- | :--- | :---: | ---: |
| `ADR-0001` | Utiliser MongoDB Atlas sur GCP | Accepté | 95 |
| [ADR-0002](./ADR-0002.md) | Bus GCP (`Pub\\|Sub`) & `a|b`<br>Région UE | **Validé** | 100 |

##### Sous-section niveau 5

Variable `snake_case_name` et _note italique_ avec ~~obsolète~~.

---
''';

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: MarkdownRulesPreview(
                markdown: md,
                label: '3. Décisions d’architecture (ADR)',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Le tableau GFM est rendu via un widget Table (et non en texte brut `| :--- |`).
        final tableFinder = find.byType(Table);
        expect(tableFinder, findsOneWidget);
        expect(find.textContaining(':---'), findsNothing);
        expect(find.textContaining('#####'), findsNothing);
        expect(find.textContaining('./ADR-0002.md'), findsNothing);

        final table = tester.widget<Table>(tableFinder);
        // 1 ligne d'en-tête + 2 lignes de données.
        expect(table.children.length, 3);
        expect(table.children.first.children.length, 4);

        // Vérifie les alignements de colonnes (:--- left, :---: center, ---: right).
        final headerCells = table.children.first.children
            .map((cell) => (cell as Padding).child! as Text)
            .toList();
        expect(headerCells[0].textAlign, TextAlign.left);
        expect(headerCells[2].textAlign, TextAlign.center);
        expect(headerCells[3].textAlign, TextAlign.right);

        // Vérifie le texte rendu (pipes échappés, <br>, lien Markdown, inline code).
        expect(
          find.textContaining('ADR-0001', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining(
            'Bus GCP (Pub|Sub) & a|b\nRégion UE',
            findRichText: true,
          ),
          findsOneWidget,
        );
        expect(
          find.textContaining('Sous-section niveau 5', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.textContaining('snake_case_name', findRichText: true),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'active le défilement horizontal sur un tableau large sans erreur de débordement',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 600));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const wideTableMd = '''
| Colonne A | Colonne B | Colonne C | Colonne D | Colonne E | Description longue |
| :--- | :--- | :--- | :--- | :--- | :--- |
| VAL-001 | Service Alpha | Production | Actif | Europe | Description détaillée du service applicatif déployé en région UE |
''';

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: MarkdownRulesPreview(
                markdown: wideTableMd,
                label: 'Tableau large',
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byType(Table), findsOneWidget);
        final horizontalScroll = find.byWidgetPredicate(
          (w) =>
              w is SingleChildScrollView &&
              w.scrollDirection == Axis.horizontal,
        );
        expect(horizontalScroll, findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
