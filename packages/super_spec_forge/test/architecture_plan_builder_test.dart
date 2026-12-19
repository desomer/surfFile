import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/architecture_plan_graph.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_contracts.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/models/usecase_orchestration_spec.dart';
import 'package:super_spec_forge/models/value_object_spec.dart';
import 'package:super_spec_forge/services/architecture_plan_builder.dart';
import 'package:super_spec_forge/services/exporters/context_map_markdown_exporter.dart';

DomainCatalog _buildSampleCatalog() {
  final contracts = DomainContracts.parse('''
models:
  Order: model
  OrderLine: part
''');
  final orderEntry = contracts.groups
      .firstWhere((g) => g.name == 'models')
      .children
      .firstWhere((e) => e.name == 'Order');
  final lineEntry = contracts.groups
      .firstWhere((g) => g.name == 'models')
      .children
      .firstWhere((e) => e.name == 'OrderLine');

  var enrichedContracts = contracts
      .patch(contracts.source, <String, ContractDetails>{
        orderEntry.id: ContractDetails(
          title: 'Commande',
          serviceId: 'svc_orders_api',
        ),
        lineEntry.id: ContractDetails(
          title: 'Ligne de commande',
          serviceId: 'svc_orders_api',
        ),
      })
      .withModel(
        orderEntry.id,
        object: BusinessObjectSpec(
          id: orderEntry.id,
          name: 'Commande',
          technicalName: 'Order',
          aggregateRoot: true,
          attributes: [
            BusinessAttribute(
              id: 'attr_total',
              name: 'totalAmount',
              type: BusinessAttributeType.number,
            ),
          ],
        ),
      )
      .withModel(
        lineEntry.id,
        object: BusinessObjectSpec(
          id: lineEntry.id,
          name: 'Ligne de commande',
          technicalName: 'OrderLine',
          aggregateRoot: false,
        ),
      );

  return DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_sales',
        domainCode: 'sales',
        name: 'Ventes',
        contracts: enrichedContracts,
        valueObjects: [
          ValueObjectSpec(
            id: 'vo_money',
            technicalName: 'MoneyAmount',
            name: 'Montant',
            fields: [
              BusinessAttribute(
                id: 'f_cur',
                name: 'currency',
                type: BusinessAttributeType.string,
              ),
            ],
          ),
        ],
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: [
            ApplicationUseCaseSpec(
              id: 'uc_submit',
              code: 'UC-001',
              name: 'SubmitOrder',
              title: 'Soumettre une commande',
              boundedContext: 'Commandes',
              targetAggregate: 'Order',
              emittedEvents: ['OrderSubmitted'],
            ),
          ],
          sagas: [
            OrchestrationSagaSpec(
              id: 'saga_checkout',
              code: 'SAGA-01',
              name: 'CheckoutSaga',
              title: 'Parcours Checkout',
              boundedContexts: ['Commandes', 'Facturation'],
              compensationMatrix: [
                SagaCompensationRow(
                  id: 'step_1',
                  step: 'Validation panier',
                  nominalAction: 'Créer commande',
                  compensationAction: 'Annuler commande',
                ),
                SagaCompensationRow(
                  id: 'step_2',
                  step: 'Émission facture',
                  nominalAction: 'Facturer',
                  compensationAction: 'Avoir',
                ),
              ],
            ),
          ],
        ),
        frontendDesign: FrontendDesignSpec(
          components: [
            FrontendUiComponentSpec(
              id: 'comp_btn',
              technicalName: 'CheckoutButton',
              name: 'Bouton Valider',
            ),
          ],
        ),
      ),
      const FunctionalDomain(
        id: 'dom_billing',
        domainCode: 'billing',
        name: 'Facturation',
      ),
    ],
    microservices: [
      Microservice(
        id: 'svc_orders_api',
        domainId: 'dom_sales',
        serviceCode: 'orders-api',
        name: 'Orders API',
        kind: DomainSystemKind.microservice,
        capabilities: [
          SystemCapability(
            id: 'scap_1',
            code: 'order-lifecycle',
            name: 'Cycle de vie commande',
          ),
        ],
      ),
      const Microservice(
        id: 'svc_web',
        domainId: 'dom_sales',
        serviceCode: 'shop-web',
        name: 'Boutique Web',
        kind: DomainSystemKind.webFront,
      ),
      const Microservice(
        id: 'svc_billing_api',
        domainId: 'dom_billing',
        serviceCode: 'billing-api',
        name: 'Billing API',
        kind: DomainSystemKind.microservice,
      ),
    ],
    enterpriseCapabilities: [
      EnterpriseCapability(
        id: 'cap_commerce',
        code: 'commerce',
        name: 'Commerce Omnicanal',
        strategicType: CapabilityStrategicType.core,
        linkedDomainIds: ['dom_sales'],
      ),
      EnterpriseCapability(
        id: 'cap_orders',
        code: 'order-management',
        name: 'Gestion des Commandes',
        parentCapabilityId: 'cap_commerce',
        strategicType: CapabilityStrategicType.core,
        linkedDomainIds: ['dom_sales'],
        linkedBoundedContextIds: ['bc_orders'],
      ),
    ],
    boundedContexts: [
      BoundedContext(
        id: 'bc_orders',
        domainId: 'dom_sales',
        code: 'orders',
        name: 'Commandes',
        ownerTeam: 'Squad Checkout',
        strategicType: CapabilityStrategicType.core,
        systemIds: ['svc_orders_api', 'svc_web'],
        capabilityIds: ['cap_orders'],
        exposedApis: [
          const ExposedApiSpec(
            id: 'api_orders',
            name: 'POST /orders',
            protocol: 'REST',
            endpoint: '/api/v1/orders',
            ownerServiceId: 'svc_orders_api',
          ),
        ],
      ),
      BoundedContext(
        id: 'bc_billing',
        domainId: 'dom_billing',
        code: 'billing',
        name: 'Facturation',
        ownerTeam: 'Squad Finance',
        strategicType: CapabilityStrategicType.supporting,
        systemIds: ['svc_billing_api'],
      ),
    ],
    contextMapRelations: [
      ContextMapRelation(
        id: 'rel_1',
        upstreamContextId: 'bc_orders',
        downstreamContextId: 'bc_billing',
        relationType: DddRelationType.customerSupplier,
        dependencyMode: ContextDependencyMode.asyncEvent,
      ),
    ],
    c4Architecture: C4ArchitectureSpec(
      actors: [
        const C4Actor(id: 'act_client', name: 'Acheteur', isExternal: true),
      ],
      containers: [
        const C4ContainerNode(
          id: 'c4_orders',
          name: 'Orders API',
          technology: 'NestJS',
          kind: C4ContainerKind.apiService,
          boundedContextId: 'bc_orders',
          linkedMicroserviceId: 'svc_orders_api',
        ),
      ],
      relations: [
        const C4Relation(
          id: 'c4rel_1',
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
  group('ArchitecturePlanBuilder', () {
    test('construit la hiérarchie en poupées russes en mode Par Domaine', () {
      final catalog = _buildSampleCatalog();

      final graph = ArchitecturePlanBuilder.build(
        catalog,
        groupingMode: PlanGroupingMode.byDomain,
      );

      expect(graph.root.title, 'Entreprise · Architecture SI');
      expect(graph.root.kind, PlanNodeKind.enterprise);

      final salesDomain = graph.root.children.firstWhere(
        (n) => n.kind == PlanNodeKind.domain && n.code == 'sales',
      );
      final bcOrders = salesDomain.children.firstWhere(
        (n) => n.kind == PlanNodeKind.boundedContext && n.code == 'orders',
      );
      final ordersApp = bcOrders.children.firstWhere(
        (n) => n.kind == PlanNodeKind.application && n.code == 'orders-api',
      );
      final webApp = bcOrders.children.firstWhere(
        (n) => n.kind == PlanNodeKind.application && n.code == 'shop-web',
      );

      // L'app backend porte sa capability système, son API exposée, son agrégat et son entité
      expect(
        ordersApp.children.any((n) => n.kind == PlanNodeKind.subCapability),
        isTrue,
      );
      expect(
        ordersApp.children.any(
          (n) => n.kind == PlanNodeKind.serviceApi && n.title == 'POST /orders',
        ),
        isTrue,
      );
      expect(
        ordersApp.children.any(
          (n) => n.kind == PlanNodeKind.aggregate && n.code == 'Order',
        ),
        isTrue,
      );
      expect(
        ordersApp.children.any(
          (n) => n.kind == PlanNodeKind.entity && n.code == 'OrderLine',
        ),
        isTrue,
      );
      // L'app front porte les composants UI
      expect(
        webApp.children.any(
          (n) => n.kind == PlanNodeKind.uiComponent && n.code == 'CheckoutButton',
        ),
        isTrue,
      );

      // Arêtes DDD + C4 résolues et remontables sur ancêtres visibles
      expect(graph.edges.length, 2);
      final visibleAtL1 = <String>{
        for (final c in graph.root.children) c.id,
      };
      final dddEdge = graph.edges.firstWhere(
        (e) => e.kind == PlanEdgeKind.dddRelation,
      );
      expect(
        graph.resolveVisibleEndpoint(dddEdge.sourceNodeId, visibleAtL1),
        salesDomain.id,
      );

      // Parcours Saga + Use Case générés
      expect(
        graph.flows.any(
          (f) => f.kindLabel == 'Saga' && f.steps.length == 2,
        ),
        isTrue,
      );
      expect(
        graph.flows.any(
          (f) => f.title == 'Soumettre une commande' && f.steps.length == 2,
        ),
        isTrue,
      );
    });

    test('construit la hiérarchie en mode Par Capability Map et filtre par recherche', () {
      final catalog = _buildSampleCatalog();
      final graph = ArchitecturePlanBuilder.build(
        catalog,
        groupingMode: PlanGroupingMode.byCapability,
        searchQuery: 'OrderLine',
      );

      final rootCap = graph.root.children.firstWhere(
        (n) => n.kind == PlanNodeKind.capability && n.code == 'commerce',
      );
      final subCap = rootCap.children.firstWhere(
        (n) =>
            n.kind == PlanNodeKind.subCapability &&
            n.code == 'order-management',
      );
      final bcOrders = subCap.children.firstWhere(
        (n) => n.kind == PlanNodeKind.boundedContext && n.code == 'orders',
      );
      final crumbs = graph.breadcrumbsTo(bcOrders.id);
      expect(
        crumbs.map((n) => n.title).toList(),
        <String>[
          'Entreprise · Architecture SI',
          'Commerce Omnicanal',
          'Gestion des Commandes',
          'Commandes',
        ],
      );
      // Le domaine Facturation ne contenant pas 'OrderLine' est filtré
      expect(
        graph.root.children.any((n) => n.title.contains('Facturation')),
        isFalse,
      );
    });

    test(
      'intègre BusinessFunction, Product, ValueStream, BusinessProcess et C4ComponentNode (L3) avec persistance & export',
      () {
        final base = _buildSampleCatalog();
        final enriched = base.copyWith(
          businessFunctions: [
            BusinessFunctionSpec(
              id: 'fn_sales',
              code: 'sales-ops',
              name: 'Opérations Commerciales',
              capabilityId: 'cap_commerce',
              linkedDomainIds: ['dom_sales'],
              linkedBoundedContextIds: ['bc_orders'],
            ),
          ],
          products: [
            ProductSpec(
              id: 'prod_b2b',
              code: 'portail-b2b',
              name: 'Portail B2B',
              businessFunctionId: 'fn_sales',
              linkedCapabilityIds: ['cap_orders'],
              linkedDomainIds: ['dom_sales'],
              linkedBoundedContextIds: ['bc_orders'],
              linkedSystemIds: ['svc_orders_api', 'svc_web'],
            ),
          ],
          valueStreams: [
            ValueStreamSpec(
              id: 'vs_o2c',
              code: 'order-to-cash',
              name: 'Order-to-Cash',
              steps: const [
                ValueStreamStepSpec(
                  id: 'vstep_1',
                  name: 'Prise de commande',
                  boundedContextId: 'bc_orders',
                ),
                ValueStreamStepSpec(
                  id: 'vstep_2',
                  name: 'Facturation',
                  boundedContextId: 'bc_billing',
                ),
              ],
              linkedBoundedContextIds: ['bc_orders', 'bc_billing'],
            ),
          ],
          businessProcesses: [
            BusinessProcessSpec(
              id: 'proc_checkout',
              code: 'checkout-validation',
              name: 'Validation Checkout',
              valueStreamId: 'vs_o2c',
              steps: const [
                BusinessProcessStepSpec(
                  id: 'pstep_1',
                  name: 'Soumission commande',
                  serviceId: 'svc_orders_api',
                  boundedContextId: 'bc_orders',
                ),
              ],
              linkedBoundedContextIds: ['bc_orders'],
            ),
          ],
          c4Architecture: base.c4Architecture.copyWith(
            components: [
              C4ComponentNode(
                id: 'c4comp_order_ctrl',
                containerId: 'c4_orders',
                name: 'OrderController',
                technology: 'NestJS Controller',
                kind: C4ComponentKind.controller,
                responsibilities: const ['createOrder', 'getOrder'],
              ),
            ],
          ),
        );

        // Aller-retour JSON complet
        final roundTrip = DomainCatalog.fromJson(enriched.toJson());
        expect(roundTrip.businessFunctions, hasLength(1));
        expect(roundTrip.products, hasLength(1));
        expect(roundTrip.valueStreams.single.steps, hasLength(2));
        expect(roundTrip.businessProcesses.single.steps, hasLength(1));
        expect(roundTrip.c4Architecture.components, hasLength(1));

        // Projection Plan en mode Par Fonction & Produit
        final graph = ArchitecturePlanBuilder.build(
          roundTrip,
          groupingMode: PlanGroupingMode.byProduct,
        );
        final fnNode = graph.root.children.firstWhere(
          (n) => n.kind == PlanNodeKind.businessFunction && n.code == 'sales-ops',
        );
        final prodNode = fnNode.children.firstWhere(
          (n) => n.kind == PlanNodeKind.product && n.code == 'portail-b2b',
        );
        final bcOrders = prodNode.children.firstWhere(
          (n) => n.kind == PlanNodeKind.boundedContext && n.code == 'orders',
        );
        final ordersApp = bcOrders.children.firstWhere(
          (n) => n.kind == PlanNodeKind.application && n.code == 'orders-api',
        );
        expect(
          ordersApp.children.any(
            (n) =>
                n.kind == PlanNodeKind.c4Component &&
                n.title == 'OrderController',
          ),
          isTrue,
        );

        // Parcours Value Stream & Processus générés
        expect(
          graph.flows.any(
            (f) => f.kindLabel == 'Value Stream' && f.steps.length == 2,
          ),
          isTrue,
        );
        expect(
          graph.flows.any(
            (f) => f.kindLabel == 'Processus' && f.steps.length == 1,
          ),
          isTrue,
        );

        // Export Markdown & Mermaid C4 L3
        final md = ContextMapMarkdownExporter.exportFullDossier(roundTrip);
        expect(md, contains('C4Component'));
        expect(md, contains('OrderController'));
        expect(md, contains('Portail B2B'));
        expect(md, contains('Order-to-Cash'));

        // Nettoyage en cascade
        final cleanedC4 = roundTrip.c4Architecture.withoutContainerReference(
          'c4_orders',
        );
        expect(cleanedC4.components, isEmpty);
      },
    );

    test(
      'filtre par Bounded Context, Équipe, Type d’applicatif, Type C4, Pattern DDD, Mode d’échange, Type d’élément et Non rattachés',
      () {
        final base = _buildSampleCatalog();
        final catalog = base.copyWith(
          enterpriseCapabilities: [
            ...base.enterpriseCapabilities,
            EnterpriseCapability(
              id: 'cap_orphan',
              code: 'orphan-cap',
              name: 'Capability Orpheline',
              strategicType: CapabilityStrategicType.generic,
              maturity: CapabilityMaturity.decommissioning,
              ownerTeam: 'Squad Innovation',
            ),
          ],
          contextMapRelations: [
            ...base.contextMapRelations,
            ContextMapRelation(
              id: 'rel_sync_high',
              upstreamContextId: 'bc_billing',
              downstreamContextId: 'bc_orders',
              relationType: DddRelationType.antiCorruptionLayer,
              dependencyMode: ContextDependencyMode.syncApi,
              criticality: ContextDependencyCriticality.high,
            ),
          ],
        );

        bool hasNodeTitle(PlanNode root, String title) {
          if (root.title == title) return true;
          return root.children.any((c) => hasNodeTitle(c, title));
        }

        // 1. Filtre Bounded Context (conserve les enfants de Commandes et exclut Facturation)
        final byBc = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            boundedContextIds: <String>{'bc_orders'},
          ),
        );
        expect(hasNodeTitle(byBc.root, 'Commandes'), isTrue);
        expect(hasNodeTitle(byBc.root, 'Orders API'), isTrue);
        expect(hasNodeTitle(byBc.root, 'Facturation'), isFalse);

        // 2. Filtre Équipe (héritage vers les applicatifs du BC)
        final byTeam = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            ownerTeams: <String>{'Squad Finance'},
          ),
        );
        expect(hasNodeTitle(byTeam.root, 'Facturation'), isTrue);
        expect(hasNodeTitle(byTeam.root, 'Billing API'), isTrue);
        expect(hasNodeTitle(byTeam.root, 'Commandes'), isFalse);

        // 3. Filtre Maturité
        final byMaturity = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byCapability,
          filter: const ArchitecturePlanFilter(
            maturities: <CapabilityMaturity>{
              CapabilityMaturity.decommissioning,
            },
          ),
        );
        expect(hasNodeTitle(byMaturity.root, 'Capability Orpheline'), isTrue);
        expect(hasNodeTitle(byMaturity.root, 'Commerce Omnicanal'), isFalse);

        // 4. Filtre Type d'applicatif + Classification DDD combinés
        final byKind = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            strategicTypes: <CapabilityStrategicType>{
              CapabilityStrategicType.core,
            },
            systemKinds: <DomainSystemKind>{DomainSystemKind.webFront},
          ),
        );
        expect(hasNodeTitle(byKind.root, 'Boutique Web'), isTrue);
        expect(hasNodeTitle(byKind.root, 'Orders API'), isFalse);
        expect(hasNodeTitle(byKind.root, 'Billing API'), isFalse);

        // 5. Filtre Type C4
        final byC4 = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            c4ContainerKinds: <C4ContainerKind>{C4ContainerKind.apiService},
          ),
        );
        expect(hasNodeTitle(byC4.root, 'Orders API'), isTrue);
        expect(hasNodeTitle(byC4.root, 'Boutique Web'), isFalse);

        // 6. Filtre Pattern DDD + Criticité sur les arêtes
        final byEdge = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            relationTypes: <DddRelationType>{
              DddRelationType.antiCorruptionLayer,
            },
            criticalities: <ContextDependencyCriticality>{
              ContextDependencyCriticality.high,
            },
          ),
        );
        expect(byEdge.edges, hasLength(1));
        expect(byEdge.edges.single.id, 'edge_ddd_rel_sync_high');
        expect(hasNodeTitle(byEdge.root, 'Commandes'), isTrue);
        expect(hasNodeTitle(byEdge.root, 'Facturation'), isTrue);

        // 7. Filtre Type d'élément (Agrégat uniquement)
        final byNodeKind = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            nodeKinds: <PlanNodeKind>{PlanNodeKind.aggregate},
          ),
        );
        expect(hasNodeTitle(byNodeKind.root, 'Commande'), isTrue);
        expect(hasNodeTitle(byNodeKind.root, 'Ligne de commande'), isFalse);
        expect(hasNodeTitle(byNodeKind.root, 'Facturation'), isFalse);

        // 8. Filtre Non rattachés
        final byUnlinked = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byCapability,
          filter: const ArchitecturePlanFilter(unlinkedOnly: true),
        );
        expect(hasNodeTitle(byUnlinked.root, 'Capability Orpheline'), isTrue);
        expect(hasNodeTitle(byUnlinked.root, 'Commandes'), isFalse);

        // 9. Choix multiples (OU intra-filtre, ET inter-filtres)
        final multiStrategic = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byCapability,
          filter: const ArchitecturePlanFilter(
            strategicTypes: <CapabilityStrategicType>{
              CapabilityStrategicType.core,
              CapabilityStrategicType.supporting,
            },
          ),
        );
        expect(hasNodeTitle(multiStrategic.root, 'Commerce Omnicanal'), isTrue);
        expect(hasNodeTitle(multiStrategic.root, 'Facturation'), isTrue);
        expect(
          hasNodeTitle(multiStrategic.root, 'Capability Orpheline'),
          isFalse,
        );

        final multiDomainsAndTeams = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            domainIds: <String>{'dom_sales', 'dom_billing'},
            ownerTeams: <String>{'Squad Checkout', 'Squad Finance'},
            systemKinds: <DomainSystemKind>{
              DomainSystemKind.webFront,
              DomainSystemKind.microservice,
            },
          ),
        );
        expect(hasNodeTitle(multiDomainsAndTeams.root, 'Boutique Web'), isTrue);
        expect(hasNodeTitle(multiDomainsAndTeams.root, 'Orders API'), isTrue);
        expect(hasNodeTitle(multiDomainsAndTeams.root, 'Billing API'), isTrue);

        final multiRelations = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            relationTypes: <DddRelationType>{
              DddRelationType.customerSupplier,
              DddRelationType.antiCorruptionLayer,
            },
          ),
        );
        expect(multiRelations.edges, hasLength(2));

        final multiNodeKinds = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            nodeKinds: <PlanNodeKind>{
              PlanNodeKind.aggregate,
              PlanNodeKind.entity,
            },
          ),
        );
        expect(hasNodeTitle(multiNodeKinds.root, 'Commande'), isTrue);
        expect(hasNodeTitle(multiNodeKinds.root, 'Ligne de commande'), isTrue);
        expect(hasNodeTitle(multiNodeKinds.root, 'Facturation'), isFalse);

        // 10. Sanitization multi-choix : conserve les BC compatibles et retire les incompatibles
        final sanitized = const ArchitecturePlanFilter(
          domainIds: <String>{'dom_sales', 'dom_unknown'},
          boundedContextIds: <String>{'bc_orders', 'bc_billing'},
          ownerTeams: <String>{'squad finance', 'inconnue'},
        ).sanitizedFor(catalog);
        expect(sanitized.domainIds, <String>{'dom_sales'});
        expect(sanitized.boundedContextIds, <String>{'bc_orders'});
        expect(sanitized.ownerTeams, <String>{'Squad Finance'});
      },
    );
  });
}
