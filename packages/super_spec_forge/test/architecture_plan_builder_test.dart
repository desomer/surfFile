import 'dart:ui' show Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/ai/architecture_plan_ai.dart';
import 'package:super_spec_forge/ai/spec_ai_service.dart';
import 'package:super_spec_forge/models/architecture_plan_graph.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_contracts.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/spec_forge_stage.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/models/usecase_orchestration_spec.dart';
import 'package:super_spec_forge/models/value_object_spec.dart';
import 'package:super_spec_forge/services/architecture_plan_auto_layout.dart';
import 'package:super_spec_forge/services/architecture_plan_builder.dart';
import 'package:super_spec_forge/services/exporters/context_map_markdown_exporter.dart';
import 'package:super_spec_forge/services/plan_channel_router.dart';
import 'package:super_spec_forge/widgets/design/plan/plan_export_service.dart';
import 'package:super_spec_forge/widgets/design/plan/plan_nl_lens_dialog.dart';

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
    test('un palier montre la même nature de boîtes dans tous les regroupements', () {
      final catalog = _buildSampleCatalog();
      const finerThanApps = {
        PlanNodeKind.serviceApi,
        PlanNodeKind.useCase,
        PlanNodeKind.aggregate,
        PlanNodeKind.entity,
        PlanNodeKind.valueObject,
        PlanNodeKind.uiComponent,
        PlanNodeKind.c4Component,
      };
      for (final mode in PlanGroupingMode.values) {
        final root = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: mode,
        ).root;
        Set<PlanNodeKind> shownAt(int zoom) {
          final kinds = <PlanNodeKind>{};
          void visit(PlanNode n) {
            kinds.add(n.kind);
            n.childrenAt(zoom).forEach(visit);
          }

          visit(root);
          return kinds;
        }

        int appsAt(int zoom) {
          int count(PlanNode n) =>
              (n.kind == PlanNodeKind.application ? 1 : 0) +
              n.childrenAt(zoom).fold(0, (s, c) => s + count(c));
          return count(root);
        }

        expect(
          shownAt(3).intersection(finerThanApps),
          isEmpty,
          reason: '$mode en L3',
        );
        expect(appsAt(3), greaterThan(0), reason: '$mode en L3');
        expect(appsAt(3), appsAt(6), reason: '$mode : toutes les apps en L3');
        expect(shownAt(4), contains(PlanNodeKind.serviceApi), reason: '$mode');
      }
    });

    test('Par Capability + Apps : applications dans chaque capability, doublons compris', () {
      Microservice app(String id) => Microservice(
        id: id,
        domainId: 'd',
        serviceCode: id,
        name: id,
        kind: DomainSystemKind.microservice,
        capabilities: [
          SystemCapability(id: 'fn1_$id', code: 'fn1_$id', name: 'F1'),
          SystemCapability(id: 'fn2_$id', code: 'fn2_$id', name: 'F2'),
        ],
      );
      EnterpriseCapability cap(
        String id,
        List<String> functions, {
        String? parent,
        List<String> bcs = const [],
      }) => EnterpriseCapability(
        id: id,
        code: id,
        name: id,
        parentCapabilityId: parent,
        linkedSystemCapabilityIds: functions,
        linkedBoundedContextIds: bcs,
      );
      final catalog = DomainCatalog(
        domains: [
          const FunctionalDomain(id: 'd', domainCode: 'd', name: 'Domaine'),
        ],
        microservices: [
          for (final id in ['oms', 'crm', 'mongo', 'seule']) app(id),
        ],
        boundedContexts: [
          BoundedContext(
            id: 'bc',
            domainId: 'd',
            code: 'bc',
            name: 'BC',
            systemIds: ['oms', 'crm', 'mongo'],
          ),
        ],
        enterpriseCapabilities: [
          cap('ventes', ['fn1_oms', 'fn1_crm', 'fn2_crm']),
          cap('sav', ['fn2_oms'], bcs: ['bc']),
          // Une sous-capability apporte ses applications à sa capability L1
          cap('sav_dossiers', ['fn1_crm'], parent: 'sav'),
          // Sans fonction déclarée : applications de ses Bounded Contexts
          cap('stock', const [], bcs: ['bc']),
        ],
        contextDependencies: [
          ContextDependency(
            id: 'dep',
            sourceContextId: 'bc',
            sourceServiceId: 'oms',
            targetSystemId: 'crm',
          ),
          ContextDependency(
            id: 'dep_far',
            sourceContextId: 'bc',
            sourceServiceId: 'crm',
            targetSystemId: 'seule',
          ),
        ],
      );
      final graph = ArchitecturePlanBuilder.build(
        catalog,
        groupingMode: PlanGroupingMode.byCapabilityApps,
      );
      final content = {
        for (final box in graph.root.children)
          box.title: {for (final a in box.children) a.title},
      };
      expect(content, {
        'ventes': {'oms', 'crm'},
        'sav': {'oms', 'crm'},
        'stock': {'oms', 'crm', 'mongo'},
        'Applications sans capability': {'seule'},
      });
      // Visibles en L3, sans identifiant en double
      final apps = [for (final b in graph.root.children) ...b.children];
      expect(apps.every((a) => a.depth == 3), isTrue);
      expect({for (final a in apps) a.id}, hasLength(apps.length));

      // Le lien OMS → CRM figure dans chacune des trois capabilities, le lien
      // vers une application isolée n'est dessiné qu'une fois
      String boxOf(String nodeId) => graph.root.children
          .firstWhere((b) => b.children.any((a) => a.id == nodeId))
          .title;
      final inner = graph.edges.where((e) => e.id.startsWith('edge_dep_dep@') || e.id == 'edge_dep_dep');
      expect(
        {for (final e in inner) boxOf(e.sourceNodeId)},
        {'ventes', 'sav', 'stock'},
      );
      expect(
        inner.every((e) => boxOf(e.sourceNodeId) == boxOf(e.targetNodeId)),
        isTrue,
      );
      expect(
        graph.edges.where((e) => e.id.startsWith('edge_dep_dep_far')),
        hasLength(1),
      );
    });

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

    test(
      'gère Par Application sans doublon, déduplication canonique, Ego-Graph, Chemin A->B, exclusions, mode Surligner, voisins directs, topologie et curation',
      () {
        final base = _buildSampleCatalog();
        // Ajoute une app partagée entre 2 BC + une chaîne de dépendances A -> B -> C + une app isolée
        final catalog = base.copyWith(
          microservices: [
            ...base.microservices,
            const Microservice(
              id: 'svc_shared_bff',
              domainId: 'dom_sales',
              serviceCode: 'shared-bff',
              name: 'Shared BFF',
              kind: DomainSystemKind.bff,
            ),
            const Microservice(
              id: 'svc_isolated',
              domainId: 'dom_billing',
              serviceCode: 'isolated-worker',
              name: 'Worker Isolé',
              kind: DomainSystemKind.worker,
            ),
          ],
          boundedContexts: [
            for (final bc in base.boundedContexts)
              bc.id == 'bc_orders'
                  ? bc.copyWith(systemIds: [...bc.systemIds, 'svc_shared_bff'])
                  : bc.copyWith(
                      systemIds: [
                        ...bc.systemIds,
                        'svc_shared_bff',
                        'svc_isolated',
                      ],
                    ),
          ],
          contextDependencies: [
            const ContextDependency(
              id: 'dep_web_bff',
              sourceContextId: 'bc_orders',
              sourceServiceId: 'svc_web',
              targetContextId: 'bc_orders',
              targetSystemId: 'svc_shared_bff',
              mode: ContextDependencyMode.syncApi,
              contractOrEvent: 'GET /bff',
            ),
            const ContextDependency(
              id: 'dep_bff_orders',
              sourceContextId: 'bc_orders',
              sourceServiceId: 'svc_shared_bff',
              targetContextId: 'bc_orders',
              targetSystemId: 'svc_orders_api',
              mode: ContextDependencyMode.syncApi,
              contractOrEvent: 'POST /orders',
            ),
            const ContextDependency(
              id: 'dep_orders_billing',
              sourceContextId: 'bc_orders',
              sourceServiceId: 'svc_orders_api',
              targetContextId: 'bc_billing',
              targetSystemId: 'svc_billing_api',
              mode: ContextDependencyMode.asyncEvent,
              contractOrEvent: 'OrderSubmitted',
            ),
          ],
        );

        int countNodesByTitle(PlanNode node, String title) {
          var count = node.title == title ? 1 : 0;
          for (final child in node.children) {
            count += countNodesByTitle(child, title);
          }
          return count;
        }

        // 1. Par défaut en mode Domaine, Shared BFF apparaît dans les 2 BC ; en mode uniqueCanonical, 1 seule fois avec sharedInContexts
        final withDup = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
        );
        expect(countNodesByTitle(withDup.root, 'Shared BFF'), 2);

        final dedup = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(
            deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
          ),
        );
        expect(countNodesByTitle(dedup.root, 'Shared BFF'), 1);
        final sharedNode = dedup.firstNodeByCanonicalKey(
          ArchitecturePlanBuilder.serviceKey('svc_shared_bff'),
        );
        expect(sharedNode, isNotNull);
        expect(sharedNode!.sharedInContexts, contains('Facturation'));

        // 2. Mode Par Application : vue à plat sans doublon avec statistiques & flux
        final byApp = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
        );
        expect(countNodesByTitle(byApp.root, 'Shared BFF'), 1);
        expect(countNodesByTitle(byApp.root, 'Orders API'), 1);
        expect(
          byApp
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_orders_api'),
              )
              ?.depth,
          3,
        );
        expect(byApp.stats.totalApplications, 5);
        expect(byApp.stats.visibleApplications, 5);
        expect(byApp.edges.any((e) => e.label == 'POST /orders'), isTrue);

        // 2b. Décocher Service/API dans Type d'élément (en gardant Application coché) retire bien les APIs enfantes
        final appsWithoutApis = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(
            nodeKinds: <PlanNodeKind>{PlanNodeKind.application},
          ),
        );
        expect(countNodesByTitle(appsWithoutApis.root, 'Orders API'), 1);
        expect(countNodesByTitle(appsWithoutApis.root, 'POST /orders'), 0);
        expect(countNodesByTitle(appsWithoutApis.root, 'Commande'), 0);
        expect(
          appsWithoutApis.allNodes.any((n) => n.kind == PlanNodeKind.serviceApi),
          isFalse,
        );

        // 3. Ego-Graph centré sur Shared BFF (±1 saut, amont/aval + colonnes signées Amont ← Pivot → Aval)
        final egoBoth = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: ArchitecturePlanFilter(
            pivotEntityKeys: <String>{
              ArchitecturePlanBuilder.serviceKey('svc_shared_bff'),
            },
            neighborhoodHops: 1,
            deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
          ),
        );
        expect(countNodesByTitle(egoBoth.root, 'Shared BFF'), 1);
        expect(countNodesByTitle(egoBoth.root, 'Boutique Web'), 1);
        expect(countNodesByTitle(egoBoth.root, 'Orders API'), 1);
        expect(countNodesByTitle(egoBoth.root, 'Billing API'), 0);
        expect(countNodesByTitle(egoBoth.root, 'Worker Isolé'), 0);
        expect(
          egoBoth
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_web'),
              )
              ?.hopSignedColumn,
          -1,
        );
        expect(
          egoBoth
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_shared_bff'),
              )
              ?.hopSignedColumn,
          0,
        );
        expect(
          egoBoth
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_orders_api'),
              )
              ?.hopSignedColumn,
          1,
        );
        // Export Mermaid de l'Ego-Graph
        final mermaid = PlanGraphExporter.toMermaid(
          egoBoth,
          zoomDepth: PlanZoomDepth.l3Applications,
        );
        expect(mermaid, startsWith('flowchart LR'));
        expect(mermaid, contains('Shared BFF'));
        expect(mermaid, contains('classDef pivot'));

        // Bug 3 : Filtrer par 2e BC (bc_billing) ou Capability (cap_orders) fonctionne en mode Par Application
        final appBySecondBc = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(
            boundedContextIds: <String>{'bc_billing'},
          ),
        );
        expect(countNodesByTitle(appBySecondBc.root, 'Shared BFF'), 1);

        final appByCap = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(
            capabilityIds: <String>{'cap_orders'},
          ),
        );
        expect(countNodesByTitle(appByCap.root, 'Orders API'), 1);
        expect(countNodesByTitle(appByCap.root, 'Worker Isolé'), 0);

        // Bug 5 : Chemin A -> B introuvable renvoie stats.pathFound == false
        final noPath = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: ArchitecturePlanFilter(
            pathSourceEntityKey: ArchitecturePlanBuilder.serviceKey('svc_web'),
            pathTargetEntityKey: ArchitecturePlanBuilder.serviceKey(
              'svc_isolated',
            ),
          ),
        );
        expect(noPath.stats.pathFound, isFalse);
        expect(
          noPath
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_isolated'),
              )
              ?.hopDistance,
          isNull,
        );

        // Bug 6 : Stats totalApplications reste fidèle au catalogue complet même sous filtre Domaine
        final singleDom = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(
            domainIds: <String>{'dom_sales'},
          ),
        );
        expect(singleDom.stats.totalApplications, 5);
        expect(singleDom.stats.visibleApplications, 3);

        // Feature 8 : Calque d'impact Projet
        final impacted = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(projectImpactOnly: true),
          projectImpactedKeys: <String>{
            ArchitecturePlanBuilder.serviceKey('svc_orders_api'),
          },
        );
        expect(countNodesByTitle(impacted.root, 'Orders API'), 1);
        expect(countNodesByTitle(impacted.root, 'Worker Isolé'), 0);
        expect(
          impacted
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_orders_api'),
              )
              ?.isProjectImpacted,
          isTrue,
        );
        expect(
          egoBoth
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_shared_bff'),
              )
              ?.hopDistance,
          0,
        );
        expect(
          egoBoth
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_orders_api'),
              )
              ?.hopDistance,
          1,
        );
        // Orders API a Billing API + Acheteur comme voisins cachés
        final hiddenForOrders = egoBoth.stats.hiddenNeighborCounts[
            ArchitecturePlanBuilder.serviceKey('svc_orders_api')];
        expect(hiddenForOrders, isNotNull);
        expect(hiddenForOrders!.total, greaterThanOrEqualTo(1));

        // 3b. Ego-Graph direction aval uniquement (outgoing)
        final egoOut = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: ArchitecturePlanFilter(
            pivotEntityKeys: <String>{
              ArchitecturePlanBuilder.serviceKey('svc_shared_bff'),
            },
            neighborhoodHops: 1,
            neighborhoodDirection: PlanNeighborhoodDirection.outgoing,
          ),
        );
        expect(countNodesByTitle(egoOut.root, 'Orders API'), 1);
        expect(countNodesByTitle(egoOut.root, 'Boutique Web'), 0);

        // 4. Chemin A -> B (Boutique Web -> Billing API passe par Shared BFF et Orders API)
        final pathGraph = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: ArchitecturePlanFilter(
            pathSourceEntityKey: ArchitecturePlanBuilder.serviceKey('svc_web'),
            pathTargetEntityKey: ArchitecturePlanBuilder.serviceKey(
              'svc_billing_api',
            ),
            pathMaxHops: 5,
          ),
        );
        expect(countNodesByTitle(pathGraph.root, 'Boutique Web'), 1);
        expect(countNodesByTitle(pathGraph.root, 'Shared BFF'), 1);
        expect(countNodesByTitle(pathGraph.root, 'Orders API'), 1);
        expect(countNodesByTitle(pathGraph.root, 'Billing API'), 1);
        expect(countNodesByTitle(pathGraph.root, 'Worker Isolé'), 0);

        // 5. Exclusion « Sauf… » (exclure worker & webFront)
        final excluded = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(
            systemKinds: <DomainSystemKind>{
              DomainSystemKind.worker,
              DomainSystemKind.webFront,
            },
            excludeSystemKinds: true,
          ),
        );
        expect(countNodesByTitle(excluded.root, 'Worker Isolé'), 0);
        expect(countNodesByTitle(excluded.root, 'Boutique Web'), 0);
        expect(countNodesByTitle(excluded.root, 'Orders API'), 1);
        expect(countNodesByTitle(excluded.root, 'Shared BFF'), 1);

        // 6. Mode Surligner (conserve tout mais marque isFilterMatch = false hors filtre)
        final highlighted = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(
            systemKinds: <DomainSystemKind>{DomainSystemKind.bff},
            displayMode: PlanFilterDisplayMode.highlight,
          ),
        );
        expect(countNodesByTitle(highlighted.root, 'Shared BFF'), 1);
        expect(countNodesByTitle(highlighted.root, 'Worker Isolé'), 1);
        expect(
          highlighted
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_shared_bff'),
              )
              ?.isFilterMatch,
          isTrue,
        );
        expect(
          highlighted
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_isolated'),
              )
              ?.isFilterMatch,
          isFalse,
        );

        // 7. + Voisins directs (contexte grisé) & Sans isolées & Curation (masquer / épingler / déplier)
        final withNeighbors = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(
            serviceIds: <String>{'svc_shared_bff'},
            includeDirectNeighbors: true,
          ),
        );
        expect(countNodesByTitle(withNeighbors.root, 'Shared BFF'), 1);
        expect(countNodesByTitle(withNeighbors.root, 'Orders API'), 1);
        expect(
          withNeighbors
              .firstNodeByCanonicalKey(
                ArchitecturePlanBuilder.serviceKey('svc_orders_api'),
              )
              ?.isContextNeighbor,
          isTrue,
        );

        final noIsolated = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: const ArchitecturePlanFilter(hideIsolatedNodes: true),
        );
        expect(countNodesByTitle(noIsolated.root, 'Worker Isolé'), 0);
        expect(countNodesByTitle(noIsolated.root, 'Orders API'), 1);

        final curated = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: ArchitecturePlanFilter(
            serviceIds: const <String>{'svc_orders_api'},
            pinnedEntityKeys: <String>{
              ArchitecturePlanBuilder.serviceKey('svc_isolated'),
            },
            hiddenEntityKeys: <String>{
              ArchitecturePlanBuilder.serviceKey('svc_billing_api'),
            },
          ),
        );
        expect(countNodesByTitle(curated.root, 'Worker Isolé'), 1);
        expect(countNodesByTitle(curated.root, 'Billing API'), 0);

        // 8. Aller-retour JSON d'ArchitecturePlanFilter avec toutes les nouvelles options
        final richFilter = ArchitecturePlanFilter(
          serviceIds: const <String>{'svc_orders_api'},
          excludeSystemKinds: true,
          systemKinds: const <DomainSystemKind>{DomainSystemKind.worker},
          pivotEntityKeys: <String>{
            ArchitecturePlanBuilder.serviceKey('svc_shared_bff'),
          },
          neighborhoodHops: 2,
          neighborhoodDirection: PlanNeighborhoodDirection.outgoing,
          deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
          displayMode: PlanFilterDisplayMode.highlight,
          includeDirectNeighbors: true,
          hideIsolatedNodes: true,
          minConnections: 2,
          isolateActiveFlow: true,
          interContainerEdgesOnly: true,
          edgeRollupLevel: PlanEdgeRollupLevel.boundedContext,
          pinnedEntityKeys: <String>{
            ArchitecturePlanBuilder.serviceKey('svc_orders_api'),
          },
          hiddenEntityKeys: <String>{
            ArchitecturePlanBuilder.serviceKey('svc_isolated'),
          },
        );
        final roundTripFilter = ArchitecturePlanFilter.fromJson(
          richFilter.toJson(),
        );
        expect(roundTripFilter, richFilter);

        // 9. Analyseur en langage naturel (PlanNlQueryParser)
        final nlCenter = PlanNlQueryParser.parse(
          'Centrer autour de Shared BFF à 2 sauts aval sans doublon',
          catalog,
        );
        expect(nlCenter.groupingMode, PlanGroupingMode.byApplication);
        expect(
          nlCenter.filter.pivotEntityKeys,
          <String>{ArchitecturePlanBuilder.serviceKey('svc_shared_bff')},
        );
        expect(nlCenter.filter.neighborhoodHops, 2);
        expect(
          nlCenter.filter.neighborhoodDirection,
          PlanNeighborhoodDirection.outgoing,
        );
        expect(
          nlCenter.filter.deduplicationMode,
          PlanDeduplicationMode.uniqueCanonical,
        );

        final nlPath = PlanNlQueryParser.parse(
          'Chemin de Boutique Web vers Billing API',
          catalog,
        );
        expect(
          nlPath.filter.pathSourceEntityKey,
          ArchitecturePlanBuilder.serviceKey('svc_web'),
        );
        expect(
          nlPath.filter.pathTargetEntityKey,
          ArchitecturePlanBuilder.serviceKey('svc_billing_api'),
        );

        final nlExcl = PlanNlQueryParser.parse(
          'Par application async sans bdd ni externes',
          catalog,
        );
        expect(nlExcl.groupingMode, PlanGroupingMode.byApplication);
        expect(nlExcl.filter.excludeSystemKinds, isTrue);
        expect(
          nlExcl.filter.systemKinds,
          containsAll(<DomainSystemKind>[
            DomainSystemKind.dataStore,
            DomainSystemKind.externalApp,
          ]),
        );
        expect(
          nlExcl.filter.dependencyModes,
          <ContextDependencyMode>{ContextDependencyMode.asyncEvent},
        );
      },
    );

    test(
      'ArchitecturePlanAiAgent orchestre LLM + Tools multi-rounds (find_plan_entities, analyze_plan_impact, apply_architecture_plan_view)',
      () async {
        final base = _buildSampleCatalog();
        final catalog = base.copyWith(
          microservices: [
            ...base.microservices,
            const Microservice(
              id: 'svc_shared_bff',
              domainId: 'dom_sales',
              serviceCode: 'shared-bff',
              name: 'Shared BFF',
              kind: DomainSystemKind.bff,
            ),
            const Microservice(
              id: 'svc_worker',
              domainId: 'dom_billing',
              serviceCode: 'bg-worker',
              name: 'Worker Factures',
              kind: DomainSystemKind.worker,
            ),
          ],
          contextDependencies: const [
            ContextDependency(
              id: 'dep_web_bff',
              sourceContextId: 'bc_orders',
              sourceServiceId: 'svc_web',
              targetContextId: 'bc_orders',
              targetSystemId: 'svc_shared_bff',
              mode: ContextDependencyMode.syncApi,
              contractOrEvent: 'GET /bff',
            ),
            ContextDependency(
              id: 'dep_bff_orders',
              sourceContextId: 'bc_orders',
              sourceServiceId: 'svc_shared_bff',
              targetContextId: 'bc_orders',
              targetSystemId: 'svc_orders_api',
              mode: ContextDependencyMode.syncApi,
              contractOrEvent: 'POST /orders',
            ),
          ],
        );

        final fakeAi = _FakePlanToolAiService([
          // Round 1 : recherche + analyse d'impact
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'call_1',
                  name: 'find_plan_entities',
                  arguments: const <String, Object?>{'query': 'Shared BFF'},
                ),
                VibeToolCall(
                  id: 'call_2',
                  name: 'analyze_plan_impact',
                  arguments: const <String, Object?>{
                    'analysis': 'blast_radius',
                    'entity': 'Shared BFF',
                    'hops': 1,
                  },
                ),
              ],
            ),
          ],
          // Round 2 : application et simulation de la vue Plan
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'call_3',
                  name: 'apply_architecture_plan_view',
                  arguments: const <String, Object?>{
                    'groupingMode': 'byApplication',
                    'zoomDepth': 'L3',
                    'pivots': <String>['Shared BFF'],
                    'neighborhoodHops': 1,
                    'deduplicate': true,
                    'systemKinds': <String>['worker'],
                    'excludeSystemKinds': true,
                    'explanation': 'Impact direct autour de Shared BFF',
                  },
                ),
              ],
            ),
          ],
          // Round 3 : synthèse finale JSON
          const [
            GeminiStreamEvent(
              deltaText:
                  '{"message": "Vue centrée sur Shared BFF (±1 saut, sans doublon) : 3 apps et 2 flux visibles."}',
              accumulatedText:
                  '{"message": "Vue centrée sur Shared BFF (±1 saut, sans doublon) : 3 apps et 2 flux visibles."}',
              usedContextCache: false,
              isDone: true,
            ),
          ],
        ]);

        final progressStatuses = <String>[];
        final turn = await ArchitecturePlanAiAgent.runTurn(
          aiService: fakeAi,
          catalog: catalog,
          currentGroupingMode: PlanGroupingMode.byCapability,
          currentZoomDepth: PlanZoomDepth.l1DomainsCapabilities,
          currentFilters: ArchitecturePlanFilter.empty,
          showEdges: true,
          hideEmptyContainers: false,
          userPrompt:
              'Quels services sont impactés si Shared BFF tombe ? Sans doublon et sans workers.',
          onProgress: (status, _) => progressStatuses.add(status),
        );

        expect(turn.error, isNull);
        expect(turn.message, contains('Shared BFF'));
        expect(turn.toolTraces.map((t) => t.name).toList(), <String>[
          'find_plan_entities',
          'analyze_plan_impact',
          'apply_architecture_plan_view',
        ]);
        expect(turn.toolTraces.every((t) => !t.isError), isTrue);
        expect(turn.proposal, isNotNull);
        expect(turn.proposal!.groupingMode, PlanGroupingMode.byApplication);
        expect(
          turn.proposal!.filter.pivotEntityKeys,
          <String>{ArchitecturePlanBuilder.serviceKey('svc_shared_bff')},
        );
        expect(
          turn.proposal!.filter.deduplicationMode,
          PlanDeduplicationMode.uniqueCanonical,
        );
        expect(turn.proposal!.filter.excludeSystemKinds, isTrue);
        expect(turn.proposal!.stats.visibleApplications, 3);
        expect(turn.proposal!.stats.visibleEdges, 2);
        expect(progressStatuses, isNotEmpty);
        // Vérifie que le round 3 reçoit bien les statistiques simulées par apply_architecture_plan_view
        expect(fakeAi.seenPrompts.last, contains('visibleApplications'));
      },
    );

    test(
      'ArchitecturePlanAutoLayout.layoutWithPlan & tool LLM propose_plan_layout optimisent les couloirs et les croisements',
      () async {
        // 1. Test géométrique : 2 couloirs avec 1 croisement résolu par polishAdjacentSwaps (1 -> 0)
        final nA = PlanNode(
          id: 'a',
          kind: PlanNodeKind.application,
          title: 'Front A',
          depth: 3,
          canonicalEntityKey: 'app:a',
        );
        final nB = PlanNode(
          id: 'b',
          kind: PlanNodeKind.application,
          title: 'Front B',
          depth: 3,
          canonicalEntityKey: 'app:b',
        );
        final nC = PlanNode(
          id: 'c',
          kind: PlanNodeKind.application,
          title: 'API C',
          depth: 3,
          canonicalEntityKey: 'app:c',
        );
        final nD = PlanNode(
          id: 'd',
          kind: PlanNodeKind.application,
          title: 'API D',
          depth: 3,
          canonicalEntityKey: 'app:d',
        );
        final specs = [
          PlanLayoutChildSpec(node: nA, size: const Size(260, 100)),
          PlanLayoutChildSpec(node: nB, size: const Size(260, 100)),
          PlanLayoutChildSpec(node: nC, size: const Size(260, 100)),
          PlanLayoutChildSpec(node: nD, size: const Size(260, 100)),
        ];
        // A -> D et B -> C se croisent si lane2 est [C, D] ; le polissage doit permuter pour 0 croisement
        const crossingEdges = [
          PlanEdge(
            id: 'e1',
            sourceNodeId: 'a',
            targetNodeId: 'd',
            kind: PlanEdgeKind.c4Flow,
            label: 'A→D',
          ),
          PlanEdge(
            id: 'e2',
            sourceNodeId: 'b',
            targetNodeId: 'c',
            kind: PlanEdgeKind.c4Flow,
            label: 'B→C',
          ),
        ];
        final crossedPlan = PlanLayoutPlan(
          orientation: PlanLayoutOrientation.leftToRight,
          lanes: [
            PlanLayoutLane(title: 'Canaux', entityKeys: const ['app:a', 'app:b']),
            PlanLayoutLane(title: 'Backends', entityKeys: const ['app:c', 'app:d']),
          ],
          nodeCardSizes: const {'app:c': PlanCardSizeMode.wide},
          manualOffsets: const {'app:a': PlanLayoutOffset(20, 10)},
        );

        final unpolished = ArchitecturePlanAutoLayout.layoutWithPlan(
          children: specs,
          edges: crossingEdges,
          plan: crossedPlan.copyWith(manualOffsets: const {}),
          polishAdjacentSwaps: false,
        );
        expect(unpolished.crossingCount, 1);
        expect(unpolished.crossingPairs, hasLength(1));
        expect(unpolished.laneBackdrops.map((b) => b.title).toList(), [
          'Canaux',
          'Backends',
        ]);

        final polished = ArchitecturePlanAutoLayout.layoutWithPlan(
          children: specs,
          edges: crossingEdges,
          plan: crossedPlan.copyWith(manualOffsets: const {}),
          polishAdjacentSwaps: true,
        );
        expect(polished.crossingCount, 0);

        // 1b. Dummy Nodes : une arête sautant de L1 à L3 réserve un couloir vide dans L2 -> 0 survol de bloc !
        final threeLanePlan = PlanLayoutPlan(
          orientation: PlanLayoutOrientation.leftToRight,
          lanes: [
            PlanLayoutLane(title: 'L1', entityKeys: const ['app:a']),
            PlanLayoutLane(title: 'L2', entityKeys: const ['app:b']),
            PlanLayoutLane(title: 'L3', entityKeys: const ['app:d']),
          ],
        );
        final withDummy = ArchitecturePlanAutoLayout.layoutWithPlan(
          children: [specs[0], specs[1], specs[3]],
          edges: const [
            PlanEdge(
              id: 'e_jump',
              sourceNodeId: 'a',
              targetNodeId: 'd',
              kind: PlanEdgeKind.c4Flow,
              label: 'Saut direct',
            ),
          ],
          plan: threeLanePlan,
        );
        expect(withDummy.boxOverlapCount, 0);
        expect(withDummy.dummyWaypointsByPair['a->d'], hasLength(1));

        // 1c. Rail Hub Transverse : barre pleine largeur en bas + routage en tronc commun
        final hubRailPlan = PlanLayoutPlan(
          orientation: PlanLayoutOrientation.leftToRight,
          lanes: [
            PlanLayoutLane(title: 'Canaux', entityKeys: const ['app:a']),
            PlanLayoutLane(title: 'Services', entityKeys: const ['app:b', 'app:c']),
          ],
          hubRailEntityKeys: const {'app:d'},
          trunkBundling: true,
          edgeLabelsOnHoverOnly: true,
        );
        final withRail = ArchitecturePlanAutoLayout.layoutWithPlan(
          children: specs,
          edges: const [
            PlanEdge(
              id: 'e_ab',
              sourceNodeId: 'a',
              targetNodeId: 'b',
              kind: PlanEdgeKind.c4Flow,
              label: 'A→B',
            ),
            PlanEdge(
              id: 'e_ac',
              sourceNodeId: 'a',
              targetNodeId: 'c',
              kind: PlanEdgeKind.c4Flow,
              label: 'A→C',
            ),
            PlanEdge(
              id: 'e_ad',
              sourceNodeId: 'a',
              targetNodeId: 'd',
              kind: PlanEdgeKind.c4Flow,
              label: 'A→Hub',
            ),
          ],
          plan: hubRailPlan,
        );
        expect(withRail.hubRailNodeIds, <String>{'d'});
        expect(withRail.childSizeOverrides[3]!.width, greaterThanOrEqualTo(520));
        expect(withRail.childSizeOverrides[3]!.height, closeTo(58.0, 0.1));

        // 1d. PlanChannelRouter : tronc commun en peigne (points de jonction) & descente verticale sur Hub Rail
        final rectA = Rect.fromLTWH(20, 100, 260, 100);
        final rectB = Rect.fromLTWH(380, 40, 260, 100);
        final rectC = Rect.fromLTWH(380, 200, 260, 100);
        final rectRail = Rect.fromLTWH(20, 380, 620, 58);
        final routed = PlanChannelRouter.routeAll(
          inputs: [
            PlanChannelRouteInput(
              key: 'e_ab',
              srcNodeId: 'a',
              dstNodeId: 'b',
              srcRect: rectA,
              dstRect: rectB,
              srcSide: PlanPortSide.right,
              dstSide: PlanPortSide.left,
              start: Offset(rectA.right, rectA.center.dy),
              end: Offset(rectB.left, rectB.center.dy),
            ),
            PlanChannelRouteInput(
              key: 'e_ac',
              srcNodeId: 'a',
              dstNodeId: 'c',
              srcRect: rectA,
              dstRect: rectC,
              srcSide: PlanPortSide.right,
              dstSide: PlanPortSide.left,
              start: Offset(rectA.right, rectA.center.dy),
              end: Offset(rectC.left, rectC.center.dy),
            ),
            PlanChannelRouteInput(
              key: 'e_ad',
              srcNodeId: 'a',
              dstNodeId: 'd',
              srcRect: rectA,
              dstRect: rectRail,
              srcSide: PlanPortSide.bottom,
              dstSide: PlanPortSide.top,
              start: Offset(rectA.center.dx, rectA.bottom),
              end: Offset(rectA.center.dx, rectRail.top),
              isDstHubRail: true,
            ),
          ],
          obstacleRectsById: {
            'a': rectA,
            'b': rectB,
            'c': rectC,
            'd': rectRail,
          },
          trunkBundling: true,
        );
        expect(routed, hasLength(3));
        // Les 2 branches sortantes de A partagent le même port de sortie et produisent des jonctions
        expect(routed[0].start, routed[1].start);
        expect(routed[0].junctionPoints, isNotEmpty);
        // La branche vers le Hub Rail descend verticalement à x == rectA.center.dx
        expect(routed[2].start.dx, closeTo(rectA.center.dx, 0.5));
        expect(routed[2].end.dx, closeTo(rectA.center.dx, 0.5));
        expect(routed[2].end.dy, closeTo(rectRail.top, 0.5));

        // 1e. Garantie mathématique 0 collision sur grille 3x3 + Hub Rail en bas
        // (un lien Col 1 -> Col 3 ne traverse PAS Col 2 ; un lien Col 1 Row 1 -> Rail Hub
        // ne traverse PAS Col 1 Row 2 ni Col 1 Row 3)
        final gridBoxes = <String, Rect>{
          'c1r1': const Rect.fromLTWH(40, 60, 220, 80),
          'c1r2': const Rect.fromLTWH(40, 180, 220, 80),
          'c1r3': const Rect.fromLTWH(40, 300, 220, 80),
          'c2r1': const Rect.fromLTWH(340, 60, 220, 80),
          'c2r2': const Rect.fromLTWH(340, 180, 220, 80),
          'c3r1': const Rect.fromLTWH(640, 60, 220, 80),
          'rail': const Rect.fromLTWH(40, 440, 820, 56),
        };
        final obstacleRouted = PlanChannelRouter.routeAll(
          inputs: [
            PlanChannelRouteInput(
              key: 'jump_col',
              srcNodeId: 'c1r1',
              dstNodeId: 'c3r1',
              srcRect: gridBoxes['c1r1']!,
              dstRect: gridBoxes['c3r1']!,
              srcSide: PlanPortSide.right,
              dstSide: PlanPortSide.left,
              start: Offset(gridBoxes['c1r1']!.right, gridBoxes['c1r1']!.center.dy),
              end: Offset(gridBoxes['c3r1']!.left, gridBoxes['c3r1']!.center.dy),
            ),
            PlanChannelRouteInput(
              key: 'drop_to_rail',
              srcNodeId: 'c1r1',
              dstNodeId: 'rail',
              srcRect: gridBoxes['c1r1']!,
              dstRect: gridBoxes['rail']!,
              srcSide: PlanPortSide.bottom,
              dstSide: PlanPortSide.top,
              start: Offset(gridBoxes['c1r1']!.center.dx, gridBoxes['c1r1']!.bottom),
              end: Offset(gridBoxes['c1r1']!.center.dx, gridBoxes['rail']!.top),
              isDstHubRail: true,
            ),
          ],
          obstacleRectsById: gridBoxes,
          trunkBundling: true,
        );

        bool segIntersectsRect(Offset p, Offset q, Rect r) {
          if ((p.dx - q.dx).abs() < 0.5) {
            final lo = p.dy < q.dy ? p.dy : q.dy;
            final hi = p.dy > q.dy ? p.dy : q.dy;
            return p.dx > r.left + 1 &&
                p.dx < r.right - 1 &&
                hi > r.top + 1 &&
                lo < r.bottom - 1;
          }
          if ((p.dy - q.dy).abs() < 0.5) {
            final lo = p.dx < q.dx ? p.dx : q.dx;
            final hi = p.dx > q.dx ? p.dx : q.dx;
            return p.dy > r.top + 1 &&
                p.dy < r.bottom - 1 &&
                hi > r.left + 1 &&
                lo < r.right - 1;
          }
          return false;
        }

        // Vérifie que jump_col (c1r1 -> c3r1) ne traverse aucune boîte intermédiaire (notamment c2r1)
        for (var s = 0; s < obstacleRouted[0].waypoints.length - 1; s++) {
          final p = obstacleRouted[0].waypoints[s];
          final q = obstacleRouted[0].waypoints[s + 1];
          for (final entry in gridBoxes.entries) {
            if (entry.key == 'c1r1' || entry.key == 'c3r1') continue;
            expect(
              segIntersectsRect(p, q, entry.value),
              isFalse,
              reason: 'jump_col segment $p->$q traverse ${entry.key}',
            );
          }
        }
        // Vérifie que drop_to_rail (c1r1 -> rail) contourne c1r2 ET c1r3 sans les traverser
        // et entre proprement à 90° (soit verticalement par le haut, soit horizontalement par le flanc)
        final railDrop = obstacleRouted[1];
        for (var s = 0; s < railDrop.waypoints.length - 1; s++) {
          final p = railDrop.waypoints[s];
          final q = railDrop.waypoints[s + 1];
          for (final entry in gridBoxes.entries) {
            if (entry.key == 'c1r1' || entry.key == 'rail') continue;
            expect(
              segIntersectsRect(p, q, entry.value),
              isFalse,
              reason: 'drop_to_rail segment $p->$q traverse ${entry.key}',
            );
          }
        }
        final railRectBox = gridBoxes['rail']!;
        final entersTopPerp =
            (railDrop.end.dy - railRectBox.top).abs() < 0.5 &&
            (railDrop.arrowFrom.dx - railDrop.end.dx).abs() < 0.5;
        final entersSidePerp =
            ((railDrop.end.dx - railRectBox.left).abs() < 0.5 ||
                (railDrop.end.dx - railRectBox.right).abs() < 0.5) &&
            (railDrop.arrowFrom.dy - railDrop.end.dy).abs() < 0.5 &&
            railDrop.end.dy > railRectBox.top + 4.0 &&
            railDrop.end.dy < railRectBox.bottom - 4.0;
        expect(entersTopPerp || entersSidePerp, isTrue);

        // 1f. Vérifie que les entrées/sorties sont strictement perpendiculaires (90°)
        // avec raccord >= 10 px hors bordure (ne longe JAMAIS box.right ni ne traverse src/dst)
        final rightBorderTest = PlanChannelRouter.routeAll(
          inputs: [
            PlanChannelRouteInput(
              key: 'right_to_right',
              srcNodeId: 'c3r1',
              dstNodeId: 'c2r2',
              srcRect: gridBoxes['c3r1']!,
              dstRect: gridBoxes['c2r2']!,
              srcSide: PlanPortSide.bottom,
              dstSide: PlanPortSide.right,
              start: Offset(
                gridBoxes['c3r1']!.center.dx,
                gridBoxes['c3r1']!.bottom,
              ),
              end: Offset(
                gridBoxes['c2r2']!.right,
                gridBoxes['c2r2']!.center.dy,
              ),
            ),
          ],
          obstacleRectsById: gridBoxes,
          trunkBundling: false,
        ).single;
        // L'avant-dernier point (arrowFrom) est horizontalement aligné à >= 10 px à droite du bord droit
        expect(
          (rightBorderTest.arrowFrom.dy - rightBorderTest.end.dy).abs(),
          lessThan(0.5),
        );
        expect(
          rightBorderTest.arrowFrom.dx,
          greaterThanOrEqualTo(gridBoxes['c2r2']!.right + 10.0),
        );
        // Aucun segment (y compris par rapport à srcRect / dstRect) ne traverse l'intérieur d'une boîte
        for (var s = 0; s < rightBorderTest.waypoints.length - 1; s++) {
          final p = rightBorderTest.waypoints[s];
          final q = rightBorderTest.waypoints[s + 1];
          for (final entry in gridBoxes.entries) {
            expect(
              segIntersectsRect(p, q, entry.value),
              isFalse,
              reason: 'right_to_right segment $p->$q traverse ${entry.key}',
            );
          }
        }

        // 1g. Rails Hubs sur les 4 bords (Haut, Bas, Gauche, Droite) :
        // sérialisation JSON, encadrement géométrique 0 chevauchement et routage
        // orthogonal symétrique à 90° sur rails verticaux & horizontaux
        final fourSidedPlan = PlanLayoutPlan.empty
            .withHubRailSide('app:hub_top', PlanHubRailSide.top)
            .withHubRailSide('app:hub_bottom', PlanHubRailSide.bottom)
            .withHubRailSide('app:hub_left', PlanHubRailSide.left)
            .withHubRailSide('app:hub_right', PlanHubRailSide.right)
            .copyWith(orientation: PlanLayoutOrientation.leftToRight);
        final roundTrippedPlan = PlanLayoutPlan.fromJson(
          fourSidedPlan.toJson(),
        );
        expect(roundTrippedPlan, equals(fourSidedPlan));
        expect(
          roundTrippedPlan.hubRailSideFor('app:hub_top'),
          PlanHubRailSide.top,
        );
        expect(
          roundTrippedPlan.hubRailSideFor('app:hub_left'),
          PlanHubRailSide.left,
        );
        expect(
          roundTrippedPlan.hubRailSideFor('app:hub_right'),
          PlanHubRailSide.right,
        );
        expect(
          roundTrippedPlan
              .withHubRailSide('app:hub_left', null)
              .hubRailSideFor('app:hub_left'),
          isNull,
        );

        final fourRailChildren = <PlanLayoutChildSpec>[
          PlanLayoutChildSpec(
            node: PlanNode(
              id: 'n_top',
              kind: PlanNodeKind.application,
              title: 'Hub Haut',
              depth: 1,
              canonicalEntityKey: 'app:hub_top',
            ),
            size: const Size(240, 96),
          ),
          PlanLayoutChildSpec(
            node: PlanNode(
              id: 'n_bot',
              kind: PlanNodeKind.application,
              title: 'Hub Bas',
              depth: 1,
              canonicalEntityKey: 'app:hub_bottom',
            ),
            size: const Size(240, 96),
          ),
          PlanLayoutChildSpec(
            node: PlanNode(
              id: 'n_left',
              kind: PlanNodeKind.application,
              title: 'Hub Gauche',
              depth: 1,
              canonicalEntityKey: 'app:hub_left',
            ),
            size: const Size(240, 96),
          ),
          PlanLayoutChildSpec(
            node: PlanNode(
              id: 'n_right',
              kind: PlanNodeKind.application,
              title: 'Hub Droite',
              depth: 1,
              canonicalEntityKey: 'app:hub_right',
            ),
            size: const Size(240, 96),
          ),
          PlanLayoutChildSpec(
            node: PlanNode(
              id: 'n_core_a',
              kind: PlanNodeKind.application,
              title: 'Service A',
              depth: 1,
              canonicalEntityKey: 'app:core_a',
            ),
            size: const Size(240, 96),
          ),
          PlanLayoutChildSpec(
            node: PlanNode(
              id: 'n_core_b',
              kind: PlanNodeKind.application,
              title: 'Service B',
              depth: 1,
              canonicalEntityKey: 'app:core_b',
            ),
            size: const Size(240, 96),
          ),
        ];
        final fourRailLayout = ArchitecturePlanAutoLayout.layoutWithPlan(
          children: fourRailChildren,
          edges: [
            const PlanEdge(
              id: 'e_l_a',
              sourceNodeId: 'n_left',
              targetNodeId: 'n_core_a',
              kind: PlanEdgeKind.c4Flow,
              label: 'IN',
            ),
            const PlanEdge(
              id: 'e_a_b',
              sourceNodeId: 'n_core_a',
              targetNodeId: 'n_core_b',
              kind: PlanEdgeKind.c4Flow,
              label: 'SYNC',
            ),
            const PlanEdge(
              id: 'e_b_r',
              sourceNodeId: 'n_core_b',
              targetNodeId: 'n_right',
              kind: PlanEdgeKind.c4Flow,
              label: 'OUT',
            ),
            const PlanEdge(
              id: 'e_a_top',
              sourceNodeId: 'n_core_a',
              targetNodeId: 'n_top',
              kind: PlanEdgeKind.c4Flow,
              label: 'OBS',
            ),
            const PlanEdge(
              id: 'e_b_bot',
              sourceNodeId: 'n_core_b',
              targetNodeId: 'n_bot',
              kind: PlanEdgeKind.c4Flow,
              label: 'IAM',
            ),
          ],
          plan: fourSidedPlan.copyWith(
            lanes: [
              PlanLayoutLane(
                title: 'Cœur',
                entityKeys: const ['app:core_a', 'app:core_b'],
              ),
            ],
          ),
        );

        expect(
          fourRailLayout.hubRailSidesByNodeId,
          equals(<String, PlanHubRailSide>{
            'n_top': PlanHubRailSide.top,
            'n_bot': PlanHubRailSide.bottom,
            'n_left': PlanHubRailSide.left,
            'n_right': PlanHubRailSide.right,
          }),
        );

        final placedRects = <String, Rect>{};
        for (var i = 0; i < fourRailChildren.length; i++) {
          final id = fourRailChildren[i].node.id;
          final sz =
              fourRailLayout.childSizeOverrides[i] ?? fourRailChildren[i].size;
          placedRects[id] = fourRailLayout.childOffsets[i] & sz;
        }
        // Haut & Bas horizontaux ; Gauche & Droite verticaux ; position relative exacte
        expect(placedRects['n_top']!.width, greaterThan(placedRects['n_top']!.height));
        expect(placedRects['n_bot']!.width, greaterThan(placedRects['n_bot']!.height));
        expect(placedRects['n_left']!.height, greaterThan(placedRects['n_left']!.width));
        expect(placedRects['n_right']!.height, greaterThan(placedRects['n_right']!.width));
        expect(placedRects['n_top']!.bottom, lessThan(placedRects['n_core_a']!.top));
        expect(placedRects['n_bot']!.top, greaterThan(placedRects['n_core_b']!.bottom));
        expect(placedRects['n_left']!.right, lessThan(placedRects['n_core_a']!.left));
        expect(placedRects['n_right']!.left, greaterThan(placedRects['n_core_a']!.right));

        // 0 chevauchement entre les 6 rectangles (4 rails + 2 services)
        final ids = placedRects.keys.toList();
        for (var a = 0; a < ids.length; a++) {
          for (var b = a + 1; b < ids.length; b++) {
            expect(
              placedRects[ids[a]]!.overlaps(placedRects[ids[b]]!),
              isFalse,
              reason: '${ids[a]} chevauche ${ids[b]}',
            );
          }
        }

        // Routage orthogonal vers les 4 rails (notamment les rails verticaux Gauche & Droite)
        final fourRailRouted = PlanChannelRouter.routeAll(
          inputs: [
            PlanChannelRouteInput(
              key: 'r_left_to_a',
              srcNodeId: 'n_left',
              dstNodeId: 'n_core_a',
              srcRect: placedRects['n_left']!,
              dstRect: placedRects['n_core_a']!,
              srcSide: PlanPortSide.right,
              dstSide: PlanPortSide.left,
              start: Offset(
                placedRects['n_left']!.right,
                placedRects['n_core_a']!.center.dy,
              ),
              end: Offset(
                placedRects['n_core_a']!.left,
                placedRects['n_core_a']!.center.dy,
              ),
              srcHubRailSide: PlanHubRailSide.left,
            ),
            PlanChannelRouteInput(
              key: 'r_b_to_right',
              srcNodeId: 'n_core_b',
              dstNodeId: 'n_right',
              srcRect: placedRects['n_core_b']!,
              dstRect: placedRects['n_right']!,
              srcSide: PlanPortSide.right,
              dstSide: PlanPortSide.left,
              start: Offset(
                placedRects['n_core_b']!.right,
                placedRects['n_core_b']!.center.dy,
              ),
              end: Offset(
                placedRects['n_right']!.left,
                placedRects['n_core_b']!.center.dy,
              ),
              dstHubRailSide: PlanHubRailSide.right,
            ),
            PlanChannelRouteInput(
              key: 'r_a_to_top',
              srcNodeId: 'n_core_a',
              dstNodeId: 'n_top',
              srcRect: placedRects['n_core_a']!,
              dstRect: placedRects['n_top']!,
              srcSide: PlanPortSide.top,
              dstSide: PlanPortSide.bottom,
              start: Offset(
                placedRects['n_core_a']!.center.dx,
                placedRects['n_core_a']!.top,
              ),
              end: Offset(
                placedRects['n_core_a']!.center.dx,
                placedRects['n_top']!.bottom,
              ),
              dstHubRailSide: PlanHubRailSide.top,
            ),
          ],
          obstacleRectsById: placedRects,
          trunkBundling: true,
        );
        // Entrée horizontale 90° sur Rail Droite
        expect(
          (fourRailRouted[1].end.dx - placedRects['n_right']!.left).abs(),
          lessThan(0.5),
        );
        expect(
          (fourRailRouted[1].arrowFrom.dy - fourRailRouted[1].end.dy).abs(),
          lessThan(0.5),
        );
        // Entrée verticale 90° sur le bord bas du Rail Haut
        expect(
          (fourRailRouted[2].end.dy - placedRects['n_top']!.bottom).abs(),
          lessThan(0.5),
        );
        expect(
          (fourRailRouted[2].arrowFrom.dx - fourRailRouted[2].end.dx).abs(),
          lessThan(0.5),
        );

        // 1h. Non-régression coins de Rail Hub (reproduit le cas où la carte Col 1 est décalée
        // de +14 px par rapport au bord gauche du Rail Hub, créant une gouttière dans la zone morte) :
        // aucun segment ne doit pénétrer l'intérieur du Rail ni produire de flèche inversée !
        final cornerBoxes = <String, Rect>{
          'top_rail': const Rect.fromLTWH(16, 56, 780, 58),
          'c1_r1': const Rect.fromLTWH(30, 170, 260, 96),
          'c1_r2': const Rect.fromLTWH(30, 300, 260, 96),
          'c2_r1': const Rect.fromLTWH(380, 170, 260, 96),
          'bot_rail': const Rect.fromLTWH(16, 460, 780, 58),
        };
        final cornerRouted = PlanChannelRouter.routeAll(
          inputs: [
            PlanChannelRouteInput(
              key: 'c1r2_to_top',
              srcNodeId: 'c1_r2',
              dstNodeId: 'top_rail',
              srcRect: cornerBoxes['c1_r2']!,
              dstRect: cornerBoxes['top_rail']!,
              srcSide: PlanPortSide.top,
              dstSide: PlanPortSide.bottom,
              start: Offset(
                cornerBoxes['c1_r2']!.center.dx,
                cornerBoxes['c1_r2']!.top,
              ),
              end: Offset(
                cornerBoxes['c1_r2']!.center.dx,
                cornerBoxes['top_rail']!.bottom,
              ),
              dstHubRailSide: PlanHubRailSide.top,
            ),
            PlanChannelRouteInput(
              key: 'c1r1_to_bot',
              srcNodeId: 'c1_r1',
              dstNodeId: 'bot_rail',
              srcRect: cornerBoxes['c1_r1']!,
              dstRect: cornerBoxes['bot_rail']!,
              srcSide: PlanPortSide.bottom,
              dstSide: PlanPortSide.top,
              start: Offset(
                cornerBoxes['c1_r1']!.center.dx,
                cornerBoxes['c1_r1']!.bottom,
              ),
              end: Offset(
                cornerBoxes['c1_r1']!.center.dx,
                cornerBoxes['bot_rail']!.top,
              ),
              dstHubRailSide: PlanHubRailSide.bottom,
            ),
          ],
          obstacleRectsById: cornerBoxes,
          trunkBundling: true,
        );
        // Les deux liens doivent choisir la gouttière inter-couloirs (entre c1 et c2)
        // et entrer perpendiculairement sur la grande face du rail (jamais dans le coin [16..34]) !
        for (final r in cornerRouted) {
          expect(r.end.dx, greaterThanOrEqualTo(16.0 + 18.0));
          expect(r.end.dx, lessThanOrEqualTo(796.0 - 18.0));
          expect((r.arrowFrom.dx - r.end.dx).abs(), lessThan(0.5));
          // Aucun segment ne traverse l'intérieur des rails ou des autres boîtes
          for (var s = 0; s < r.waypoints.length - 1; s++) {
            for (final entry in cornerBoxes.entries) {
              expect(
                segIntersectsRect(r.waypoints[s], r.waypoints[s + 1], entry.value),
                isFalse,
                reason: 'segment ${r.waypoints[s]}->${r.waypoints[s + 1]} traverse ${entry.key}',
              );
            }
          }
        }

        // 1i. Grille locale façon TALA dans un couloir dense (8 cartes -> 2 sous-colonnes 4x2)
        final denseLaneChildren = <PlanLayoutChildSpec>[
          for (var i = 0; i < 8; i++)
            PlanLayoutChildSpec(
              node: PlanNode(
                id: 'dense_$i',
                kind: PlanNodeKind.application,
                title: 'App $i',
                depth: 1,
                canonicalEntityKey: 'app:dense_$i',
              ),
              size: const Size(240, 90),
            ),
        ];
        final denseLayout = ArchitecturePlanAutoLayout.layoutWithPlan(
          children: denseLaneChildren,
          edges: const <PlanEdge>[],
          plan: PlanLayoutPlan(
            orientation: PlanLayoutOrientation.leftToRight,
            lanes: [
              PlanLayoutLane(
                title: 'Cœur dense',
                entityKeys: [for (var i = 0; i < 8; i++) 'app:dense_$i'],
              ),
            ],
          ),
        );
        final distinctXs = {
          for (final off in denseLayout.childOffsets) off.dx.round(),
        };
        // 8 cartes doivent se répartir en 2 sous-colonnes équilibrées (hauteur < 600 px au lieu de > 1000 px)
        expect(distinctXs.length, 2);
        expect(denseLayout.contentSize.height, lessThan(600.0));
        for (var a = 0; a < 8; a++) {
          final ra = denseLayout.childOffsets[a] & denseLaneChildren[a].size;
          for (var b = a + 1; b < 8; b++) {
            final rb = denseLayout.childOffsets[b] & denseLaneChildren[b].size;
            expect(ra.overlaps(rb), isFalse);
          }
        }

        // 1j. Nudging centré façon libavoid : 3 câbles indépendants traversant le même
        // couloir vertical doivent être séparés sur 3 pistes distinctes centrées (>= 4.5 px d'écart)
        final nudgeBoxes = <String, Rect>{
          'l1': const Rect.fromLTWH(20, 40, 200, 80),
          'l2': const Rect.fromLTWH(20, 150, 200, 80),
          'l3': const Rect.fromLTWH(20, 260, 200, 80),
          'r1': const Rect.fromLTWH(320, 40, 200, 80),
          'r2': const Rect.fromLTWH(320, 150, 200, 80),
          'r3': const Rect.fromLTWH(320, 260, 200, 80),
        };
        final nudged = PlanChannelRouter.routeAll(
          inputs: [
            PlanChannelRouteInput(
              key: 'n_1_3',
              srcNodeId: 'l1',
              dstNodeId: 'r3',
              srcRect: nudgeBoxes['l1']!,
              dstRect: nudgeBoxes['r3']!,
              srcSide: PlanPortSide.right,
              dstSide: PlanPortSide.left,
              start: Offset(nudgeBoxes['l1']!.right, nudgeBoxes['l1']!.center.dy),
              end: Offset(nudgeBoxes['r3']!.left, nudgeBoxes['r3']!.center.dy),
            ),
            PlanChannelRouteInput(
              key: 'n_2_1',
              srcNodeId: 'l2',
              dstNodeId: 'r1',
              srcRect: nudgeBoxes['l2']!,
              dstRect: nudgeBoxes['r1']!,
              srcSide: PlanPortSide.right,
              dstSide: PlanPortSide.left,
              start: Offset(nudgeBoxes['l2']!.right, nudgeBoxes['l2']!.center.dy),
              end: Offset(nudgeBoxes['r1']!.left, nudgeBoxes['r1']!.center.dy),
            ),
            PlanChannelRouteInput(
              key: 'n_3_2',
              srcNodeId: 'l3',
              dstNodeId: 'r2',
              srcRect: nudgeBoxes['l3']!,
              dstRect: nudgeBoxes['r2']!,
              srcSide: PlanPortSide.right,
              dstSide: PlanPortSide.left,
              start: Offset(nudgeBoxes['l3']!.right, nudgeBoxes['l3']!.center.dy),
              end: Offset(nudgeBoxes['r2']!.left, nudgeBoxes['r2']!.center.dy),
            ),
          ],
          obstacleRectsById: nudgeBoxes,
          trunkBundling: false,
        );
        final midTrackXs = <double>[];
        for (final out in nudged) {
          for (var s = 1; s < out.waypoints.length - 2; s++) {
            final p = out.waypoints[s];
            final q = out.waypoints[s + 1];
            if ((p.dx - q.dx).abs() < 0.5 && (p.dy - q.dy).abs() > 10.0) {
              midTrackXs.add(p.dx);
              break;
            }
          }
        }
        expect(midTrackXs.length, 3);
        midTrackXs.sort();
        expect(midTrackXs[1] - midTrackXs[0], greaterThanOrEqualTo(4.5));
        expect(midTrackXs[2] - midTrackXs[1], greaterThanOrEqualTo(4.5));
        // Bien centrés dans le couloir libre [220..320]
        expect(midTrackXs.first, greaterThan(228.0));
        expect(midTrackXs.last, lessThan(312.0));

        // Aller-retour JSON complet via PlanViewProfile (incluant hubRailEntityKeys, trunkBundling, edgeLabelsOnHoverOnly)
        final profile = PlanViewProfile(
          id: 'p_layout',
          name: 'Vue couloirs',
          layoutPlan: hubRailPlan,
        );
        final roundTripProfile = PlanViewProfile.fromJson(profile.toJson());
        expect(roundTripProfile.layoutPlan, hubRailPlan);

        // 2. Test IA-first : audit_plan_readability -> propose_plan_layout v2
        final catalog = _buildSampleCatalog();
        final fakeAi = _FakePlanToolAiService([
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'call_audit',
                  name: 'audit_plan_readability',
                  arguments: const <String, Object?>{},
                ),
              ],
            ),
          ],
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'call_layout',
                  name: 'propose_plan_layout',
                  arguments: const <String, Object?>{
                    'orientation': 'leftToRight',
                    'lanes': <Map<String, Object?>>[
                      <String, Object?>{
                        'title': 'Canaux',
                        'entities': <String>['Boutique Web'],
                      },
                      <String, Object?>{
                        'title': 'Services',
                        'entities': <String>['Orders API'],
                      },
                    ],
                    'hubRails': <String>['Billing API'],
                    'trunkBundling': true,
                    'edgeLabelsOnHoverOnly': true,
                    'cardSizes': <Map<String, Object?>>[
                      <String, Object?>{
                        'entity': 'Orders API',
                        'size': 'wide',
                      },
                    ],
                    'edgeCurveStyle': 'orthogonal',
                    'spacing': 'airy',
                    'explanation': 'Séparation Canaux / Services + Rail Hub Billing API',
                  },
                ),
              ],
            ),
          ],
          const [
            GeminiStreamEvent(
              deltaText:
                  '{"message": "Mise en page ELK appliquée avec Rail Hub Billing API."}',
              accumulatedText:
                  '{"message": "Mise en page ELK appliquée avec Rail Hub Billing API."}',
              usedContextCache: false,
              isDone: true,
            ),
          ],
        ]);

        final turn = await ArchitecturePlanAiAgent.runTurn(
          aiService: fakeAi,
          catalog: catalog,
          currentGroupingMode: PlanGroupingMode.byApplication,
          currentZoomDepth: PlanZoomDepth.l3Applications,
          currentFilters: ArchitecturePlanFilter.empty,
          showEdges: true,
          hideEmptyContainers: false,
          userPrompt: 'Optimise la mise en page',
        );
        expect(turn.error, isNull);
        expect(turn.toolTraces.map((t) => t.name).toList(), [
          'audit_plan_readability',
          'propose_plan_layout',
        ]);
        expect(turn.toolTraces.every((t) => !t.isError), isTrue);
        expect(turn.proposal?.layoutPlan, isNotNull);
        expect(
          turn.proposal!.layoutPlan!.orientation,
          PlanLayoutOrientation.leftToRight,
        );
        expect(turn.proposal!.layoutPlan!.lanes, hasLength(2));
        expect(
          turn.proposal!.layoutPlan!.hubRailEntityKeys,
          <String>{ArchitecturePlanBuilder.serviceKey('svc_billing_api')},
        );
        expect(turn.proposal!.layoutPlan!.trunkBundling, isTrue);
        expect(turn.proposal!.layoutPlan!.edgeLabelsOnHoverOnly, isTrue);
        expect(
          turn.proposal!.layoutPlan!.nodeCardSizes[
              ArchitecturePlanBuilder.serviceKey('svc_orders_api')],
          PlanCardSizeMode.wide,
        );
        expect(
          turn.proposal!.layoutPlan!.edgeCurveStyle,
          PlanEdgeCurveStyle.orthogonal,
        );
        // Vérifie la compatibilité stricte Gemini REST (aucun `additionalProperties`)
        for (final decl in ArchitecturePlanAiTools.declarations) {
          expect(
            decl.parametersSchema.toString(),
            isNot(contains('additionalProperties')),
          );
        }
        expect(fakeAi.seenPrompts.last, contains('baselineCrossings'));
        expect(fakeAi.seenPrompts.last, contains('baselineBoxOverlaps'));
        expect(fakeAi.seenPrompts.last, contains('boxOverlapDetails'));
        expect(fakeAi.seenPrompts.last, contains('hubRailCount'));
      },
    );

    test(
      '5 algorithmes de disposition (ELK+TALA, Radial, Organique, Bento 16:9, Planaire 90°), benchmark et cycle VibeAskUserRequest',
      () async {
        final children = <PlanLayoutChildSpec>[
          PlanLayoutChildSpec(
            node: PlanNode(
              id: 'actor_1',
              kind: PlanNodeKind.actor,
              title: 'Client B2B',
              depth: 1,
              canonicalEntityKey: 'actor:b2b',
              ownerTeam: 'Canaux',
            ),
            size: const Size(240, 96),
          ),
          for (var i = 0; i < 8; i++)
            PlanLayoutChildSpec(
              node: PlanNode(
                id: 'svc_$i',
                kind: PlanNodeKind.application,
                title: 'Service $i',
                depth: 1,
                domainId: 'dom_${i % 3}',
                ownerTeam: 'Squad ${i % 3}',
                canonicalEntityKey: 'app:svc_$i',
              ),
              size: const Size(260, 96),
            ),
        ];
        final edges = <PlanEdge>[
          const PlanEdge(
            id: 'e_act_0',
            sourceNodeId: 'actor_1',
            targetNodeId: 'svc_0',
            kind: PlanEdgeKind.c4Flow,
            label: 'HTTPS',
          ),
          for (var i = 1; i < 6; i++)
            PlanEdge(
              id: 'e_0_$i',
              sourceNodeId: 'svc_0',
              targetNodeId: 'svc_$i',
              kind: PlanEdgeKind.c4Flow,
              label: 'REST',
            ),
          const PlanEdge(
            id: 'e_6_7',
            sourceNodeId: 'svc_6',
            targetNodeId: 'svc_7',
            kind: PlanEdgeKind.c4Flow,
            label: 'ASYNC',
          ),
          const PlanEdge(
            id: 'e_2_6',
            sourceNodeId: 'svc_2',
            targetNodeId: 'svc_6',
            kind: PlanEdgeKind.c4Flow,
            label: 'REST',
          ),
        ];

        // 1. Vérifier 0 chevauchement de boîtes et aller-retour JSON sur les 5 algorithmes
        for (final algo in PlanLayoutAlgorithm.values) {
          final plan = PlanLayoutPlan(
            algorithm: algo,
            orientation: PlanLayoutOrientation.leftToRight,
            radialCenterEntityKeys: algo == PlanLayoutAlgorithm.radial
                ? const {'app:svc_0'}
                : const <String>{},
          );
          expect(PlanLayoutPlan.fromJson(plan.toJson()), equals(plan));

          final laid = ArchitecturePlanAutoLayout.layoutWithPlan(
            children: children,
            edges: edges,
            plan: plan,
          );
          expect(laid.childOffsets, hasLength(children.length));
          expect(laid.contentSize.width, greaterThan(200.0));
          expect(laid.contentSize.height, greaterThan(90.0));

          for (var a = 0; a < children.length; a++) {
            final szA = laid.childSizeOverrides[a] ?? children[a].size;
            final ra = laid.childOffsets[a] & szA;
            for (var b = a + 1; b < children.length; b++) {
              final szB = laid.childSizeOverrides[b] ?? children[b].size;
              final rb = laid.childOffsets[b] & szB;
              expect(
                ra.overlaps(rb),
                isFalse,
                reason:
                    'Algorithme ${algo.name} : ${children[a].node.id} chevauche ${children[b].node.id}',
              );
            }
          }

          if (algo == PlanLayoutAlgorithm.bentoPos) {
            expect(laid.laneBackdrops, isNotEmpty);
          }
          if (algo == PlanLayoutAlgorithm.radial) {
            // svc_0 (index 1, cœur radial) doit être plus proche du centroïde que svc_7 (anneau 2)
            final centers = [
              for (var i = 0; i < children.length; i++)
                laid.childOffsets[i] +
                    Offset(
                      children[i].size.width * 0.5,
                      children[i].size.height * 0.5,
                    ),
            ];
            final centroid =
                centers.reduce((a, b) => a + b) / centers.length.toDouble();
            expect(
              (centers[1] - centroid).distance,
              lessThan((centers[8] - centroid).distance),
            );
          }
        }

        // 2. Benchmark comparatif des 5 algorithmes (favorise Radial quand hasPivotScope=true)
        final benchPivot = ArchitecturePlanAutoLayout.benchmarkAlgorithms(
          children: children,
          edges: edges,
          hasPivotScope: true,
        );
        expect(benchPivot, hasLength(PlanLayoutAlgorithm.values.length));
        expect(benchPivot.first.algorithm, PlanLayoutAlgorithm.radial);

        // 3. Cycle conversationnel IA avec questionnaire interactif (ask_layout_questions -> réponses -> propose_plan_layout)
        final catalog = _buildSampleCatalog();
        final fakeAskAi = _FakePlanToolAiService([
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'c_audit',
                  name: 'audit_plan_readability',
                  arguments: const <String, Object?>{},
                ),
              ],
            ),
          ],
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'c_ask',
                  name: 'ask_layout_questions',
                  arguments: const <String, Object?>{
                    'message':
                        'J’ai comparé les 5 algorithmes sur vos applications.',
                    'questions': <Map<String, Object?>>[
                      <String, Object?>{
                        'id': 'algo',
                        'title': 'Quel algorithme souhaitez-vous appliquer ?',
                        'type': 'single',
                        'options': <String>[
                          'Radial / Concentrique',
                          'Bento / POS 16:9',
                          'ELK + TALA',
                        ],
                        'defaultOption': 'Radial / Concentrique',
                      },
                    ],
                  },
                ),
              ],
            ),
          ],
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'c_apply_radial',
                  name: 'propose_plan_layout',
                  arguments: const <String, Object?>{
                    'algorithm': 'radial',
                    'radialCenters': <String>['Orders API'],
                    'explanation': 'Disposition radiale autour de Orders API.',
                  },
                ),
              ],
            ),
          ],
          const [
            GeminiStreamEvent(
              deltaText:
                  '{"message": "Disposition radiale appliquée autour de Orders API."}',
              accumulatedText:
                  '{"message": "Disposition radiale appliquée autour de Orders API."}',
              usedContextCache: false,
              isDone: true,
            ),
          ],
        ]);

        final turn1 = await ArchitecturePlanAiAgent.runTurn(
          aiService: fakeAskAi,
          catalog: catalog,
          currentGroupingMode: PlanGroupingMode.byApplication,
          currentZoomDepth: PlanZoomDepth.l3Applications,
          currentFilters: ArchitecturePlanFilter.empty,
          showEdges: true,
          hideEmptyContainers: false,
          questioningLevel: VibeQuestioningLevel.balanced,
          userPrompt: 'Aide-moi à choisir le meilleur layout',
        );
        expect(turn1.error, isNull);
        expect(turn1.askUser, isNotNull);
        expect(turn1.askUser!.questions, hasLength(1));
        expect(
          turn1.askUser!.questions.first.effectiveInitialAnswer(),
          'Radial / Concentrique',
        );
        expect(
          turn1.algorithmBenchmarks,
          hasLength(PlanLayoutAlgorithm.values.length),
        );
        expect(turn1.proposal, isNull);

        // Tour 2 : l'utilisateur valide ses réponses -> ask_layout_questions désactivé, layout radial généré
        final replySummary = turn1.askUser!.formatDisplaySummary(
          turn1.askUser!.defaultAnswers(),
        );
        final turn2 = await ArchitecturePlanAiAgent.runTurn(
          aiService: fakeAskAi,
          catalog: catalog,
          currentGroupingMode: PlanGroupingMode.byApplication,
          currentZoomDepth: PlanZoomDepth.l3Applications,
          currentFilters: ArchitecturePlanFilter.empty,
          showEdges: true,
          hideEmptyContainers: false,
          questioningLevel: VibeQuestioningLevel.balanced,
          afterAskUserReply: true,
          userPrompt: replySummary,
        );
        expect(turn2.error, isNull);
        expect(turn2.askUser, isNull);
        expect(turn2.proposal?.layoutPlan?.algorithm, PlanLayoutAlgorithm.radial);
        expect(
          turn2.proposal?.layoutPlan?.radialCenterEntityKeys,
          contains(ArchitecturePlanBuilder.serviceKey('svc_orders_api')),
        );
      },
    );
  });
}

class _FakePlanToolAiService implements SpecAiService {
  _FakePlanToolAiService(this._rounds);

  final List<List<GeminiStreamEvent>> _rounds;
  final List<String> seenPrompts = <String>[];
  int _idx = 0;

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
    seenPrompts.add(prompt);
    final events = _idx < _rounds.length ? _rounds[_idx++] : const [];
    for (final ev in events) {
      yield ev;
    }
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}
