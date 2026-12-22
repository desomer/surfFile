/// Tests unitaires et d'intégration couvrant les 3 lots d'outils IA :
/// - Lot 1 : Business Capabilities, Context Map DDD, Bounded Contexts, Modèle C4,
///   audit de cohérence, synchronisation, pilotage UI et exposition `inspect_adr`.
/// - Lot 2 : Outils Run (`list_run_tasks`, `inspect_run_task`) et câblage d'outils
///   sur `ProjectAuditAiAgent`, `PortfolioSlicingAiAgent`, `CompanyGlossaryAiAgent`
///   et `RunRecurringTasksAiAgent`.
/// - Lot 3 : Introspection Design fine (Value Objects, Couche Domain, Use Cases
///   & Sagas, Endpoints entrants, Mappings sortants ACL, Design Frontend,
///   audit navigation Frontend, Stacks & Environnements).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _ScriptedToolAiService implements SpecAiService {
  _ScriptedToolAiService(this.rounds);

  final List<List<GeminiStreamEvent>> rounds;
  final List<List<VibeToolDeclaration>> seenTools = [];
  int _index = 0;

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
    seenTools.add(List<VibeToolDeclaration>.from(tools));
    final current = _index < rounds.length ? rounds[_index++] : const [];
    for (final event in current) {
      yield event;
    }
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

DomainCatalog _buildRichCatalog() {
  final contracts = DomainContracts.parse(
    'models:\n  Order: model\n',
  );
  final orderNode = contracts.groups.first.children.first;
  final enrichedContracts = contracts.withDomainLayer(
    orderNode.id,
    layer: HexagonalDomainLayerSpec(
      invariants: [
        DomainInvariantSpec(
          id: 'inv_1',
          title: 'Montant positif',
          description: 'Le total de commande doit être strictement positif.',
          rules: const ['total > 0'],
          associatedMethods: const ['validatePositiveTotal(total)'],
        ),
      ],
      persistencePolicy: DomainPersistencePolicySpec(
        repositoryPortName: 'OrderRepository',
        portMethods: [
          DomainRepositoryMethodSpec(
            id: 'pm_1',
            name: 'findById',
            title: 'Recherche par ID',
            associatedMethods: const ['findById(id)'],
          ),
        ],
      ),
    ),
  );

  final inbound = DomainInboundEndpoints.parse(
    'orders:\n  POST /api/v1/orders:\n  SUBSCRIBE orders.created:\n',
  );
  final outbound = DomainOutboundMappings.parse(
    'stripe:\n  POST /v1/payment_intents:\n',
  );
  final outCall = outbound.calls.first;
  final enrichedOutbound = outbound.withDetails(
    outCall.id,
    outbound.detailsFor(outCall.id).copyWith(
          title: 'Créer intention Stripe',
          targetServiceId: 'svc_stripe',
          outboundPortName: 'PaymentGatewayPort',
          outboundPortMethod: 'createIntent',
          requestMappings: [
            OutboundFieldMappingRule(
              id: 'rm_1',
              sourcePath: 'totalAmount',
              targetPath: 'body.amount',
            ),
          ],
        ),
  );

  final useCases = UseCaseOrchestrationSpec(
    useCases: [
      ApplicationUseCaseSpec(
        id: 'uc_create_order',
        code: 'UC-001',
        name: 'CreateOrder',
        title: 'Créer une commande',
        boundedContext: 'ordering',
        cqrsType: UseCaseCqrsType.command,
        targetAggregate: 'Order',
        inboundPort: 'CreateOrderUseCase',
        outboundPorts: const ['OrderRepository', 'PaymentGatewayPort'],
        emittedEvents: const ['OrderCreated'],
      ),
    ],
    sagas: [
      OrchestrationSagaSpec(
        id: 'saga_checkout',
        code: 'SAGA-001',
        name: 'OrderCheckoutSaga',
        title: 'Orchestration Checkout',
        boundedContexts: const ['ordering', 'billing'],
        triggerEventOrCommand: 'OrderCreated',
      ),
    ],
  );

  final frontend = FrontendDesignSpec(
    components: [
      FrontendUiComponentSpec(
        id: 'cmp_price',
        technicalName: 'PriceBadge',
        name: 'Badge Prix',
        atomicLevel: FrontendAtomicLevel.atom,
      ),
    ],
    screens: [
      FrontendScreenDesignSpec(
        id: 'fscr_orders',
        code: 'SCR-001',
        technicalName: 'OrdersListScreen',
        name: 'Liste des commandes',
        routePath: '/orders',
      ),
    ],
    navigation: FrontendNavigationSpec(
      routes: [
        FrontendRouteSpec(
          id: 'frt_broken',
          technicalName: 'OrderDetailRoute',
          name: 'Détail commande',
          path: '/orders/:id',
          linkedScreenId: 'missing_screen_id',
        ),
      ],
    ),
  );

  return DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_sales',
        domainCode: 'sales',
        name: 'Ventes',
        contracts: enrichedContracts,
        inboundEndpoints: inbound,
        outboundMappings: enrichedOutbound,
        useCaseOrchestration: useCases,
        frontendDesign: frontend,
        valueObjects: [
          ValueObjectSpec(
            id: 'vo_order_num',
            technicalName: 'OrderNumber',
            name: 'Numéro de commande',
            kind: ValueObjectKind.scalar,
            category: 'Identifiant',
          ),
        ],
      ),
      FunctionalDomain(
        id: 'dom_billing',
        domainCode: 'billing',
        name: 'Facturation',
      ),
    ],
    environments: [
      LogicalEnvironment(
        id: 'env_prod',
        domainId: 'dom_sales',
        environmentCode: 'prod',
        name: 'Production',
        status: LogicalEnvironmentStatus.active,
      ),
    ],
    microservices: [
      Microservice(
        id: 'svc_orders',
        domainId: 'dom_sales',
        serviceCode: 'order-service',
        name: 'Order Service',
        kind: DomainSystemKind.microservice,
      ),
      Microservice(
        id: 'svc_stripe',
        domainId: 'dom_sales',
        serviceCode: 'stripe-psp',
        name: 'Stripe PSP',
        kind: DomainSystemKind.externalApp,
        vendor: 'Stripe',
      ),
    ],
    sharedValueObjects: [
      ValueObjectSpec(
        id: 'vo_money',
        technicalName: 'Money',
        name: 'Montant monétaire',
        kind: ValueObjectKind.composite,
        category: 'Finance',
        fields: [
          BusinessAttribute(
            id: 'f_amount',
            name: 'amount',
            type: BusinessAttributeType.number,
          ),
          BusinessAttribute(
            id: 'f_currency',
            name: 'currency',
            type: BusinessAttributeType.string,
          ),
        ],
      ),
    ],
    enterpriseCapabilities: [
      EnterpriseCapability(
        id: 'ecap_orders',
        code: 'order-management',
        name: 'Gestion des commandes',
        strategicType: CapabilityStrategicType.core,
        maturity: CapabilityMaturity.existing,
        ownerTeam: 'Squad Checkout',
        linkedDomainIds: const ['dom_sales'],
        linkedBoundedContextIds: const ['bc_ordering'],
      ),
      EnterpriseCapability(
        id: 'ecap_returns',
        code: 'returns-management',
        name: 'Gestion des retours',
        parentCapabilityId: 'ecap_orders',
        strategicType: CapabilityStrategicType.supporting,
        maturity: CapabilityMaturity.target,
      ),
    ],
    boundedContexts: [
      BoundedContext(
        id: 'bc_ordering',
        domainId: 'dom_sales',
        code: 'ordering',
        name: 'Commandes',
        ownerTeam: 'Squad Checkout',
        strategicType: CapabilityStrategicType.core,
        systemIds: const ['svc_orders'],
        capabilityIds: const ['ecap_orders'],
        exposedApis: const [
          ExposedApiSpec(
            id: 'api_orders',
            name: 'Orders API',
            endpoint: '/api/v1/orders',
          ),
        ],
        publishedEvents: [
          PublishedEventSpec(
            id: 'ev_order_created',
            name: 'OrderCreated',
            channel: 'orders.created',
          ),
        ],
      ),
      BoundedContext(
        id: 'bc_billing',
        domainId: 'dom_billing',
        code: 'billing',
        name: 'Facturation',
        strategicType: CapabilityStrategicType.supporting,
      ),
    ],
    contextMapRelations: [
      ContextMapRelation(
        id: 'rel_1',
        upstreamContextId: 'bc_billing',
        downstreamContextId: 'bc_ordering',
        relationType: DddRelationType.conformist,
        dependencyMode: ContextDependencyMode.sharedDatabase,
        criticality: ContextDependencyCriticality.high,
      ),
    ],
    contextDependencies: [
      const ContextDependency(
        id: 'dep_ab',
        sourceContextId: 'bc_ordering',
        targetContextId: 'bc_billing',
        mode: ContextDependencyMode.syncApi,
        criticality: ContextDependencyCriticality.critical,
        protocol: 'REST',
      ),
      const ContextDependency(
        id: 'dep_ba',
        sourceContextId: 'bc_billing',
        targetContextId: 'bc_ordering',
        mode: ContextDependencyMode.syncApi,
        criticality: ContextDependencyCriticality.medium,
        protocol: 'REST',
      ),
      const ContextDependency(
        id: 'dep_stripe',
        sourceContextId: 'bc_ordering',
        targetSystemId: 'svc_stripe',
        mode: ContextDependencyMode.syncApi,
        criticality: ContextDependencyCriticality.high,
        protocol: 'HTTPS',
      ),
    ],
    c4Architecture: C4ArchitectureSpec(
      actors: const [
        C4Actor(id: 'act_client', name: 'Client Web', isExternal: true),
      ],
      containers: const [
        C4ContainerNode(
          id: 'c4_orders',
          name: 'Orders API',
          technology: 'NestJS',
          kind: C4ContainerKind.apiService,
          boundedContextId: 'bc_ordering',
          linkedMicroserviceId: 'svc_orders',
        ),
      ],
      relations: const [
        C4Relation(
          id: 'c4r_1',
          sourceId: 'act_client',
          targetId: 'c4_orders',
          label: 'Passe une commande',
          technology: 'HTTPS',
        ),
      ],
    ),
  );
}

void main() {
  group('Lot 1 — Outils Business Capabilities, Context Map & C4', () {
    test('list_business_capabilities, get_context_map_overview, inspect_bounded_context et get_c4_architecture', () async {
      final catalog = _buildRichCatalog();
      final registry = SpecForgeToolRegistry.build(
        readProject: () => null,
        readDomainCatalog: () => catalog,
        readContextMapFocus: () => const ContextMapFocusSnapshot(
          stageName: 'capabilityMap',
          focusedDomainId: 'dom_sales',
        ),
        toolNames: SpecForgeToolRegistry.contextMapWorkshopToolNames,
      );

      final capsRes = await registry.execute(
        VibeToolCall(
          id: 'c1',
          name: 'list_business_capabilities',
          arguments: const {'strategicType': 'core'},
        ),
      );
      expect(capsRes.isError, isFalse);
      expect(capsRes.data['matchedCount'], 1);
      expect(capsRes.data['l1Count'], 1);

      final mapRes = await registry.execute(
        VibeToolCall(
          id: 'c2',
          name: 'get_context_map_overview',
          arguments: const {'domainId': 'sales'},
        ),
      );
      expect(mapRes.isError, isFalse);
      expect((mapRes.data['activeFocus'] as Map)['stage'], 'capabilityMap');
      expect((mapRes.data['boundedContexts'] as List).length, 1);
      expect((mapRes.data['relations'] as List).length, 1);
      expect((mapRes.data['dependencies'] as List).length, 3);

      final bcRes = await registry.execute(
        VibeToolCall(
          id: 'c3',
          name: 'inspect_bounded_context',
          arguments: const {'idOrCode': 'ordering'},
        ),
      );
      expect(bcRes.isError, isFalse);
      expect((bcRes.data['resolvedSystems'] as List).length, 1);
      expect((bcRes.data['resolvedBusinessCapabilities'] as List).length, 1);
      expect((bcRes.data['upstreamRelations'] as List).length, 1);
      expect((bcRes.data['outboundDependencies'] as List).length, 2);
      expect((bcRes.data['c4Containers'] as List).length, 1);

      final c4Res = await registry.execute(
        VibeToolCall(
          id: 'c4',
          name: 'get_c4_architecture',
          arguments: const {'boundedContextId': 'ordering'},
        ),
      );
      expect(c4Res.isError, isFalse);
      expect(c4Res.data['containersCount'], 1);
      expect(c4Res.data['relationsCount'], 1);
    });

    test('run_context_map_coherence_audit détecte orphelins, couplages forts, cycles et écarts C4', () async {
      final catalog = _buildRichCatalog();
      final registry = SpecForgeToolRegistry.build(
        readProject: () => null,
        readDomainCatalog: () => catalog,
        toolNames: SpecForgeToolRegistry.contextMapReadToolNames,
      );

      final res = await registry.execute(
        VibeToolCall(
          id: 'audit1',
          name: 'run_context_map_coherence_audit',
          arguments: const {},
        ),
      );
      expect(res.isError, isFalse);
      final codes = [
        for (final item in res.data['issues'] as List)
          (item as Map)['code'] as String,
      ];
      expect(codes, contains('capability_without_bounded_context'));
      expect(codes, contains('bounded_context_without_owner_team'));
      expect(codes, contains('relation_shared_database_coupling'));
      expect(codes, contains('core_context_critical_conformist'));
      expect(codes, contains('dependency_cycle_detected'));
      expect(codes, contains('service_missing_in_c4'));
    });

    test('sync_context_map_from_catalog (dryRun vs persistant) et focus_context_map_item', () async {
      var catalog = _buildRichCatalog();
      var persistCount = 0;
      String? focusedStage;
      String? focusedBc;

      final registry = SpecForgeToolRegistry.build(
        readProject: () => null,
        readDomainCatalog: () => catalog,
        onUpdateDomainCatalog: (updated) async {
          catalog = updated;
          persistCount++;
        },
        onFocusContextMap: ({
          stageName,
          domainId,
          updateDomainId = false,
          boundedContextId,
          updateBoundedContextId = false,
          strategicType,
          updateStrategicType = false,
          searchQuery,
          updateSearchQuery = false,
        }) {
          focusedStage = stageName;
          if (updateBoundedContextId) focusedBc = boundedContextId;
        },
        toolNames: SpecForgeToolRegistry.contextMapWorkshopToolNames,
      );

      final dryRes = await registry.execute(
        VibeToolCall(
          id: 'sync_dry',
          name: 'sync_context_map_from_catalog',
          arguments: const {'dryRun': true},
        ),
      );
      expect(dryRes.isError, isFalse);
      expect(dryRes.data['dryRun'], isTrue);
      expect(dryRes.data['persisted'], isFalse);
      expect(persistCount, 0);

      final applyRes = await registry.execute(
        VibeToolCall(
          id: 'sync_apply',
          name: 'sync_context_map_from_catalog',
          arguments: const {'dryRun': false},
        ),
      );
      expect(applyRes.isError, isFalse);
      expect(applyRes.data['hasChanges'], isTrue);
      expect(applyRes.data['persisted'], isTrue);
      expect(persistCount, 1);

      final focusRes = await registry.execute(
        VibeToolCall(
          id: 'focus1',
          name: 'focus_context_map_item',
          arguments: const {
            'stage': 'boundedContexts',
            'boundedContextId': 'ordering',
          },
        ),
      );
      expect(focusRes.isError, isFalse);
      expect(focusedStage, 'boundedContexts');
      expect(focusedBc, 'bc_ordering');
    });
  });

  group('Lot 2 — Outils Run & câblage des agents Audit, Portfolio, Glossaire et Run', () {
    test('list_run_tasks et inspect_run_task résolvent scope et branches Ishikawa', () async {
      final domainCatalog = _buildRichCatalog();
      final runCatalog = RunCatalog(
        tasks: [
          RunRecurringTask(
            id: 'rt_1',
            code: 'RUN-001',
            title: 'Vérifier files Kafka',
            cadence: RunTaskCadence.daily,
            priority: RunTaskPriority.critical,
            usage: const RunTaskUsage(
              kind: RunTaskUsageKind.monitoringAudit,
              ownerRole: 'SRE',
            ),
            scope: RunTaskScope(
              level: RunTaskScopeLevel.service,
              domainIds: const ['dom_sales'],
              environmentIds: const ['env_prod'],
              serviceIds: const ['svc_orders'],
              itLayers: const [ItScopeLayer.messaging],
            ),
            ishikawa: ItIshikawaDiagram(
              problemEffect: 'Lag consommateur élevé',
              nodes: const [
                ItIshikawaActionNode(
                  id: 'n1',
                  category: ItIshikawaCategory.data,
                  cause: 'Partition saturée',
                  actionTitle: 'Inspecter consumer groups',
                ),
              ],
            ),
          ),
        ],
      );

      final registry = SpecForgeToolRegistry.build(
        readProject: () => null,
        readDomainCatalog: () => domainCatalog,
        readRunCatalog: () => runCatalog,
        toolNames: SpecForgeToolRegistry.runToolNames,
      );

      final listRes = await registry.execute(
        VibeToolCall(
          id: 'r1',
          name: 'list_run_tasks',
          arguments: const {'priority': 'critical', 'itLayer': 'messaging'},
        ),
      );
      expect(listRes.isError, isFalse);
      expect(listRes.data['matchedCount'], 1);

      final inspectRes = await registry.execute(
        VibeToolCall(
          id: 'r2',
          name: 'inspect_run_task',
          arguments: const {'idOrCode': 'RUN-001'},
        ),
      );
      expect(inspectRes.isError, isFalse);
      final resolved = inspectRes.data['resolvedScope'] as Map;
      expect((resolved['domains'] as List).length, 1);
      expect((resolved['environments'] as List).length, 1);
      expect((resolved['services'] as List).length, 1);
      expect((inspectRes.data['ishikawaByCategory'] as Map).containsKey('data'), isTrue);
    });

    test('SpecForgeController expose les outils aux agents Audit, Portfolio, Glossaire, Run et Context Map', () async {
      final tmp = await Directory.systemTemp.createTemp('ssf_tools_test_');
      addTearDown(() async {
        if (await tmp.exists()) {
          await tmp.delete(recursive: true);
        }
      });

      final finalPayload = jsonEncode({
        'message': 'Audit aligné sur les Business Capabilities.',
        'askUser': null,
        'specPatch': null,
      });
      final ai = _ScriptedToolAiService([
        // Round 1 : appel d'outil `list_business_capabilities` par l'Auditeur Projet
        [
          GeminiStreamEvent(
            deltaText: '',
            accumulatedText: '',
            isDone: true,
            usedContextCache: false,
            functionCalls: [
              VibeToolCall(
                id: 'tc_cap',
                name: 'list_business_capabilities',
                arguments: const {},
              ),
            ],
          ),
        ],
        // Round 2 : réponse finale JSON
        [
          GeminiStreamEvent(
            deltaText: finalPayload,
            accumulatedText: finalPayload,
            isDone: true,
            usedContextCache: false,
          ),
        ],
      ]);

      final controller = SpecForgeController(
        store: SpecProjectStore(tmp),
        aiService: ai,
      );
      addTearDown(controller.dispose);
      await controller.initialize();
      await controller.updateDomainCatalog(_buildRichCatalog());

      // Sans projet actif : Glossaire, Run et Context Map disposent déjà de leurs outils workspace
      expect(
        controller.inspectGlossaryAiContext().preview.tools.map((t) => t.name),
        containsAll(['list_business_capabilities', 'search_across_projects']),
      );
      expect(
        controller.inspectRunAiContext().preview.tools.map((t) => t.name),
        containsAll(['list_run_tasks', 'inspect_run_task', 'get_context_map_overview', 'inspect_adr']),
      );
      expect(
        controller.inspectArchitectureAiContext().preview.tools.map((t) => t.name),
        containsAll([
          'list_business_capabilities',
          'get_context_map_overview',
          'inspect_bounded_context',
          'get_c4_architecture',
          'sync_context_map_from_catalog',
          'run_context_map_coherence_audit',
          'focus_context_map_item',
          'inspect_adr',
        ]),
      );

      // Avec un projet actif : Audit et Portfolio exposent leurs outils et exécutent les appels
      await controller.createProjectFromIdea(
        name: 'Test Tools',
        idea: 'Checkout e-commerce',
      );
      expect(
        controller.inspectPortfolioAiContext()!.preview.tools.map((t) => t.name),
        containsAll(['list_business_capabilities', 'get_context_map_overview', 'inspect_adr']),
      );
      expect(
        controller.inspectProjectAuditAiContext()!.preview.tools.map((t) => t.name),
        containsAll(['list_business_capabilities', 'run_context_map_coherence_audit', 'inspect_adr']),
      );

      await controller.sendProjectAuditMessage('Vérifie l’alignement capacitaire.');
      final messages = controller.project!.projectAudit.chatMessages;
      expect(messages.last.isUser, isFalse);
      expect(messages.last.toolTraces.length, 1);
      expect(messages.last.toolTraces.first.name, 'list_business_capabilities');
      expect(messages.last.toolTraces.first.isError, isFalse);
    });
  });

  group('Lot 3 — Outils d’introspection Design fine', () {
    test('Value Objects, Domain Layer, Use Cases, Endpoints, Outbound ACL, Frontend Design & Audit Nav, Stacks/Envs', () async {
      final catalog = _buildRichCatalog();
      final registry = SpecForgeToolRegistry.build(
        readProject: () => null,
        readDomainCatalog: () => catalog,
        toolNames: SpecForgeToolRegistry.designDeepReadToolNames,
      );

      final voRes = await registry.execute(
        VibeToolCall(
          id: 'd1',
          name: 'list_value_objects',
          arguments: const {'scope': 'all'},
        ),
      );
      expect(voRes.isError, isFalse);
      expect(voRes.data['matchedCount'], 2);

      final layerRes = await registry.execute(
        VibeToolCall(
          id: 'd2',
          name: 'inspect_domain_layer',
          arguments: const {'modelIdOrName': 'Order', 'tab': 'invariants'},
        ),
      );
      expect(layerRes.isError, isFalse);
      expect((layerRes.data['counts'] as Map)['invariants'], 1);
      expect((layerRes.data['counts'] as Map)['persistenceMethods'], 1);

      final ucRes = await registry.execute(
        VibeToolCall(
          id: 'd3',
          name: 'list_design_use_cases',
          arguments: const {'idOrCode': 'UC-001'},
        ),
      );
      expect(ucRes.isError, isFalse);
      expect(ucRes.data['useCasesCount'], 1);

      final epRes = await registry.execute(
        VibeToolCall(
          id: 'd4',
          name: 'list_design_endpoints',
          arguments: const {'domainCodeOrId': 'sales', 'includeSchemas': true},
        ),
      );
      expect(epRes.isError, isFalse);
      expect(epRes.data['count'], 2);

      final outRes = await registry.execute(
        VibeToolCall(
          id: 'd5',
          name: 'list_design_outbound_mappings',
          arguments: const {
            'targetService': 'stripe-psp',
            'includeMappings': true,
          },
        ),
      );
      expect(outRes.isError, isFalse);
      expect(outRes.data['count'], 1);
      expect(
        ((outRes.data['outboundCalls'] as List).first as Map)['requestMappingsCount'],
        1,
      );

      final frontRes = await registry.execute(
        VibeToolCall(
          id: 'd6',
          name: 'get_frontend_design_overview',
          arguments: const {'domainCodeOrId': 'sales'},
        ),
      );
      expect(frontRes.isError, isFalse);
      expect(frontRes.data['domainsCount'], 1);

      final navAuditRes = await registry.execute(
        VibeToolCall(
          id: 'd7',
          name: 'run_frontend_navigation_audit',
          arguments: const {'domainCodeOrId': 'sales'},
        ),
      );
      expect(navAuditRes.isError, isFalse);
      expect(navAuditRes.data['errorCount'], greaterThanOrEqualTo(1));

      final stackEnvRes = await registry.execute(
        VibeToolCall(
          id: 'd8',
          name: 'list_tech_stacks_and_environments',
          arguments: const {'domainCodeOrId': 'sales'},
        ),
      );
      expect(stackEnvRes.isError, isFalse);
      expect(stackEnvRes.data['techStacksCount'], greaterThan(0));
      expect(stackEnvRes.data['environmentsCount'], 1);
    });
  });

  group('Lot 4 — Nouveaux outils de browsing & câblage transversal', () {
    test(
      'list_design_use_cases (kind saga/cartography) + 6 nouveaux outils de browsing lecture seule',
      () async {
        final baseCatalog = _buildRichCatalog();
        final salesDomain = baseCatalog.domains.first;
        final enrichedDomain = salesDomain.copyWith(
          useCaseOrchestration: salesDomain.useCaseOrchestration!.copyWith(
            cartography: [
              BoundedContextUseCaseMap(
                id: 'map_ord',
                boundedContext: 'Ordering',
                description: 'Gestion des commandes',
                useCaseCodes: const ['UC-001'],
                sagaCodes: const ['SAGA-001'],
              ),
            ],
            sagas: [
              OrchestrationSagaSpec(
                id: 'saga_1',
                code: 'SAGA-001',
                name: 'OrderFulfillmentSaga',
                title: 'Orchestration commande et paiement',
                boundedContexts: const ['Ordering', 'Billing'],
                triggerEventOrCommand: 'OrderSubmitted',
              ),
            ],
          ),
          iterationSnapshots: [
            DomainIterationSnapshot(
              id: 'iter_1',
              iterationNumber: 1,
              label: 'MVP v1',
              createdAt: DateTime.utc(2026, 1, 15),
            ),
          ],
        );
        final catalog = baseCatalog.copyWith(
          domains: [enrichedDomain, ...baseCatalog.domains.skip(1)],
        );
        final glossary = CompanyGlossary(
          terms: [
            CompanyGlossaryTerm(
              id: 't1',
              term: 'Commande',
              definition: 'Acte d’achat validé par un client',
              domain: 'Ventes',
              status: CompanyGlossaryStatus.approved,
            ),
          ],
        );
        final governance = GlossaryGovernanceCatalog(
          rules: [
            GlossaryToxicSynonymRule(
              id: 'g1',
              canonicalTerm: 'client',
              toxicSynonyms: const ['user', 'acheteur'],
            ),
          ],
        );
        final now = DateTime.utc(2026, 1, 15);
        final project = SpecForgeProject(
          id: 'proj_browse',
          name: 'Projet Browsing',
          initialIdea: 'Application de gestion de commandes',
          createdAt: now,
          updatedAt: now,
        );
        final buildCatalog = RunCatalog(
          requests: [
            RunRequest(
              id: 'us_1',
              code: 'REQ-001',
              title: 'US Créer une commande',
              type: RunRequestType.productEnhancement,
              tags: const ['user-story'],
              scope: RunTaskScope(domainIds: [enrichedDomain.id]),
            ),
          ],
        );
        final collabIndex = [
          WorkshopCollabSessionIndexEntry(
            id: 'collab_1',
            scopeKey: 'project:proj_browse:vision',
            workshopKind: SpecWorkshopKind.specVision,
            workshopTitle: 'Cadrage',
            mode: WorkshopCollabMode.partyMode,
            label: 'Table ronde Cadrage',
            turnsCount: 3,
          ),
        ];

        // Par défaut, dès que readDomainCatalog est fourni, tous les outils de browsing sont actifs.
        final defaultRegistry = SpecForgeToolRegistry.build(
          readProject: () => project,
          readDomainCatalog: () => catalog,
          readCompanyGlossary: () => glossary,
          readGlossaryGovernance: () => governance,
          readModelPreferences: () => BusinessObjectModelPreferences.defaults,
          readRunCatalog: () => RunCatalog.empty,
          readBuildCatalog: () => buildCatalog,
          readWorkshopCollabIndex: () => collabIndex,
        );
        final defaultNames = {
          for (final d in defaultRegistry.declarations) d.name,
        };
        expect(
          defaultNames,
          containsAll(SpecForgeToolRegistry.appBrowseReadToolNames),
        );
        expect(defaultNames, contains('get_project_audit_report'));

        // Filtre kind: saga et kind: cartography sur list_design_use_cases.
        final sagaRes = await defaultRegistry.execute(
          VibeToolCall(
            id: 'b1',
            name: 'list_design_use_cases',
            arguments: const {'kind': 'saga'},
          ),
        );
        expect(sagaRes.isError, isFalse);
        expect(sagaRes.data['sagasCount'], 1);
        expect(sagaRes.data['useCasesCount'], 0);

        final cartoRes = await defaultRegistry.execute(
          VibeToolCall(
            id: 'b2',
            name: 'list_design_use_cases',
            arguments: const {'kind': 'cartography'},
          ),
        );
        expect(cartoRes.isError, isFalse);
        expect(cartoRes.data['cartographyCount'], 1);

        // Glossaire & Gouvernance.
        final glossRes = await defaultRegistry.execute(
          VibeToolCall(
            id: 'b3',
            name: 'get_company_glossary',
            arguments: const {'query': 'commande'},
          ),
        );
        expect(glossRes.isError, isFalse);
        expect(glossRes.data['matchedTermsCount'], 1);
        expect((glossRes.data['governance'] as Map)['totalRulesCount'], 1);

        // Préférences & règles techniques.
        final prefRes = await defaultRegistry.execute(
          VibeToolCall(
            id: 'b4',
            name: 'get_modeling_preferences_and_rules',
            arguments: const {},
          ),
        );
        expect(prefRes.isError, isFalse);
        expect(prefRes.data['preferences'], isA<Map>());

        // Itérations Design.
        final iterRes = await defaultRegistry.execute(
          VibeToolCall(
            id: 'b5',
            name: 'list_domain_iterations',
            arguments: const {'domainCodeOrId': 'sales'},
          ),
        );
        expect(iterRes.isError, isFalse);
        expect(iterRes.data['iterationsCount'], 1);

        // Items Build & backlog Build.
        final buildRes = await defaultRegistry.execute(
          VibeToolCall(
            id: 'b6',
            name: 'list_build_design_items',
            arguments: const {'domainCodeOrId': 'sales'},
          ),
        );
        expect(buildRes.isError, isFalse);
        expect(buildRes.data['itemsCount'], greaterThan(0));
        expect(buildRes.data['buildBacklogCount'], 1);

        // Audit projet.
        final auditRes = await defaultRegistry.execute(
          VibeToolCall(
            id: 'b7',
            name: 'get_project_audit_report',
            arguments: const {},
          ),
        );
        expect(auditRes.isError, isFalse);
        expect(auditRes.data['projectId'], 'proj_browse');

        // Sessions collaboratives & User Stories.
        final collabRes = await defaultRegistry.execute(
          VibeToolCall(
            id: 'b8',
            name: 'list_collab_sessions_and_stories',
            arguments: const {},
          ),
        );
        expect(collabRes.isError, isFalse);
        expect(collabRes.data['collabSessionsCount'], 1);
        expect(collabRes.data['userStoriesCount'], 1);

        // Vérification du câblage transversal sur les principaux agents IA.
        for (final toolSet in <Set<String>>[
          SpecForgeToolRegistry.specToolNames,
          SpecForgeToolRegistry.uxStageToolNames,
          SpecForgeToolRegistry.qaStageToolNames,
          SpecForgeToolRegistry.costStageToolNames,
          ThreeAmigosAiAgent.toolNames,
          UserStorySlicingAiAgent.toolNames,
          PortfolioSlicingAiAgent.toolNames,
          ProjectAuditAiAgent.toolNames,
          ProjectSearchAiAgent.toolNames,
          DomainModelAiAgent.toolNames,
          RunRequestsAiAgent.toolNames,
          RunRecurringTasksAiAgent.toolNames,
        ]) {
          expect(
            toolSet,
            containsAll(SpecForgeToolRegistry.appBrowseReadToolNames),
          );
        }
      },
    );
  });
}
