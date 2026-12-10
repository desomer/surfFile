import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/architecture_plan_graph.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_contracts.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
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
      final project = SpecForgeProject.fromIdea(
        idea: 'Plateforme e-commerce B2B',
        name: 'Atlas Commerce',
      );

      final graph = ArchitecturePlanBuilder.build(
        catalog,
        project: project,
        groupingMode: PlanGroupingMode.byDomain,
      );

      expect(graph.root.title, 'Atlas Commerce');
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
  });
}
