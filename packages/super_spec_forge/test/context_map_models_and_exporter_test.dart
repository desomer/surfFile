import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_inbound_endpoints.dart';
import 'package:super_spec_forge/models/domain_outbound_mappings.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_vision.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/services/context_map_sync_service.dart';
import 'package:super_spec_forge/services/exporters/context_map_markdown_exporter.dart';

void main() {
  DomainCatalog buildSampleCatalog() {
    final domainSales = FunctionalDomain(
      id: 'dom_sales',
      domainCode: 'sales',
      name: 'Ventes & Facturation',
      inboundEndpoints: DomainInboundEndpoints.parse(
        'POST /api/v1/orders:\n  body: OrderRequest\n',
        externalTypes: const {'OrderRequest'},
      ),
      outboundMappings: DomainOutboundMappings.parse(
        'PUBLISH orders.submitted.v1:\n  body: OrderSubmitted\n',
        externalTypes: const {'OrderSubmitted'},
      ),
    );
    final ordersSvc = Microservice(
      id: 'svc_orders',
      domainId: 'dom_sales',
      serviceCode: 'orders-api',
      name: 'Orders API',
      kind: DomainSystemKind.microservice,
      capabilities: [
        SystemCapability(
          id: 'cap_orders',
          code: 'order-lifecycle',
          name: 'Cycle de vie commande',
          strategicType: CapabilityStrategicType.core,
          owner: 'Squad Checkout',
        ),
      ],
    );
    final stripeExt = const Microservice(
      id: 'svc_stripe',
      domainId: 'dom_sales',
      serviceCode: 'stripe-psp',
      name: 'Stripe',
      kind: DomainSystemKind.externalApp,
      vendor: 'Stripe',
    );
    final kafkaOss = const Microservice(
      id: 'svc_kafka',
      domainId: 'dom_sales',
      serviceCode: 'kafka-bus',
      name: 'Kafka Cluster',
      kind: DomainSystemKind.openSourceTool,
      description: 'Message broker principal',
    );
    return DomainCatalog(
      domains: [domainSales],
      microservices: [ordersSvc, stripeExt, kafkaOss],
    );
  }

  group('Context Map, Capability Map & C4 models', () {
    test('DomainCatalog sérialise/désérialise 1 Domaine -> N Bounded Contexts et reste rétrocompatible', () {
      final base = buildSampleCatalog();
      // Rétrocompatibilité d'un ancien JSON sans les nouveaux champs
      final legacyJson = base.toJson();
      expect(legacyJson.containsKey('boundedContexts'), isFalse);
      expect(legacyJson.containsKey('c4Architecture'), isFalse);
      final reloadedLegacy = DomainCatalog.fromJson(legacyJson);
      expect(reloadedLegacy.boundedContexts, isEmpty);
      expect(reloadedLegacy.c4Architecture.isEmpty, isTrue);

      final bcOrdering = BoundedContext(
        id: 'bc_ordering',
        domainId: 'dom_sales',
        code: 'ordering',
        name: 'Gestion des commandes',
        ownerTeam: 'Squad Checkout',
        strategicType: CapabilityStrategicType.core,
        systemIds: const ['svc_orders'],
        exposedApis: const [
          ExposedApiSpec(
            id: 'api_1',
            name: 'Orders API',
            protocol: 'REST',
            endpoint: 'POST /api/v1/orders',
            ownerServiceId: 'svc_orders',
            sla: '99.9%',
          ),
        ],
        publishedEvents: [
          PublishedEventSpec(
            id: 'evt_1',
            name: 'OrderSubmitted',
            channel: 'orders.events.v1',
            payloadSummary: const ['orderId', 'amount'],
            ownerServiceId: 'svc_orders',
          ),
        ],
      );
      final bcBilling = BoundedContext(
        id: 'bc_billing',
        domainId: 'dom_sales',
        code: 'billing',
        name: 'Facturation',
        ownerTeam: 'Squad Finance',
        strategicType: CapabilityStrategicType.supporting,
      );
      final relation = ContextMapRelation(
        id: 'rel_1',
        upstreamContextId: 'bc_ordering',
        downstreamContextId: 'bc_billing',
        relationType: DddRelationType.ohsPublishedLanguage,
        dependencyMode: ContextDependencyMode.asyncEvent,
        criticality: ContextDependencyCriticality.high,
        protocol: 'Kafka / AsyncAPI',
        consumedEvents: const ['OrderSubmitted'],
      );
      final dep = const ContextDependency(
        id: 'dep_1',
        sourceContextId: 'bc_billing',
        targetSystemId: 'svc_stripe',
        mode: ContextDependencyMode.syncApi,
        criticality: ContextDependencyCriticality.critical,
        protocol: 'REST / HTTPS',
        contractOrEvent: 'PaymentIntents API',
      );
      final cap = EnterpriseCapability(
        id: 'ecap_1',
        code: 'commerce',
        name: 'Commerce digital',
        strategicType: CapabilityStrategicType.core,
        ownerTeam: 'Direction E-Commerce',
        linkedDomainIds: const ['dom_sales'],
        linkedBoundedContextIds: const ['bc_ordering'],
      );
      final c4 = C4ArchitectureSpec(
        systemTitle: 'Plateforme Ventes',
        actors: const [
          C4Actor(id: 'actor_1', name: 'Client', isExternal: true),
        ],
        containers: const [
          C4ContainerNode(
            id: 'c4_orders',
            name: 'Orders API',
            technology: 'Spring Boot',
            kind: C4ContainerKind.apiService,
            boundedContextId: 'bc_ordering',
            linkedMicroserviceId: 'svc_orders',
          ),
          C4ContainerNode(
            id: 'c4_stripe',
            name: 'Stripe',
            kind: C4ContainerKind.externalSystem,
            linkedMicroserviceId: 'svc_stripe',
          ),
        ],
        relations: const [
          C4Relation(
            id: 'c4rel_1',
            sourceId: 'actor_1',
            targetId: 'c4_orders',
            label: 'Passe une commande',
            technology: 'HTTPS / JSON',
          ),
        ],
      );

      final enriched = base.copyWith(
        boundedContexts: [bcOrdering, bcBilling],
        contextMapRelations: [relation],
        contextDependencies: [dep],
        enterpriseCapabilities: [cap],
        c4Architecture: c4,
      );
      enriched.validate();

      final roundTrip = DomainCatalog.fromJson(enriched.toJson());
      expect(roundTrip.boundedContexts, hasLength(2));
      expect(roundTrip.boundedContextsForDomain('dom_sales'), hasLength(2));
      expect(roundTrip.contextMapRelations.single, relation);
      expect(roundTrip.contextDependencies.single, dep);
      expect(roundTrip.enterpriseCapabilities.single, cap);
      expect(roundTrip.c4Architecture, c4);

      // Nettoyage en cascade lors de la suppression d'un service et d'un BC
      final afterRemoveStripe = roundTrip.withoutService('svc_stripe');
      afterRemoveStripe.validate();
      expect(afterRemoveStripe.contextDependencies, isEmpty);

      final afterRemoveBc = afterRemoveStripe.withoutBoundedContext('bc_ordering');
      afterRemoveBc.validate();
      expect(afterRemoveBc.contextMapRelations, isEmpty);
      expect(
        afterRemoveBc.enterpriseCapabilities.single.linkedBoundedContextIds,
        isEmpty,
      );
    });

    test('rejette une relation DDD cyclique (auto-référence) ou un cycle Capability Map', () {
      expect(
        () => ContextMapRelation(
          id: 'rel_self',
          upstreamContextId: 'bc_a',
          downstreamContextId: 'bc_a',
          relationType: DddRelationType.antiCorruptionLayer,
        ).validate(),
        throwsFormatException,
      );
      expect(
        () => EnterpriseCapability.validateNoCycles([
          EnterpriseCapability(
            id: 'c1',
            code: 'cap-one',
            name: 'Cap 1',
            parentCapabilityId: 'c2',
          ),
          EnterpriseCapability(
            id: 'c2',
            code: 'cap-two',
            name: 'Cap 2',
            parentCapabilityId: 'c1',
          ),
        ]),
        throwsFormatException,
      );
    });
  });

  group('ContextMapSyncService & ContextMapMarkdownExporter', () {
    test('synchronise idempotemment Domaines, Capabilities, APIs, Events et C4 puis exporte Mermaid', () {
      final base = buildSampleCatalog();
      final project = SpecForgeProject.fromIdea(
        id: 'proj_1',
        name: 'Shop',
        idea: 'Boutique en ligne',
      ).copyWith(
        vision: SpecVision(
          personas: [
            SpecPersona(id: 'p_buyer', name: 'Acheteur', role: 'Client final'),
          ],
        ),
      );

      final first = ContextMapSyncService.syncFromCatalog(
        base,
        activeProject: project,
      );
      expect(first.summary.addedBoundedContexts, 1);
      // ArchiMate strict : les Application Functions d'un applicatif ne sont
      // jamais promues automatiquement en Business Capabilities (Strategy).
      expect(first.summary.addedCapabilities, 0);
      expect(first.catalog.enterpriseCapabilities, isEmpty);
      expect(first.summary.addedApis, 1);
      expect(first.summary.addedEvents, 1);
      expect(first.summary.addedC4Actors, 1);
      expect(first.summary.addedC4Containers, 3);
      expect(
        first.catalog.c4Architecture.containers
            .where((c) => c.linkedMicroserviceId == 'svc_kafka')
            .single
            .kind,
        C4ContainerKind.messageBroker,
      );

      // Deuxième passe idempotente
      final second = ContextMapSyncService.syncFromCatalog(
        first.catalog,
        activeProject: project,
      );
      expect(second.summary.hasChanges, isFalse);

      // Si une Business Capability référence déjà explicitement une Application Function
      // (relation ArchiMate Realization), sync maintient ses liens Domaine / BC sans doublon.
      final withExistingCap = first.catalog.copyWith(
        enterpriseCapabilities: <EnterpriseCapability>[
          EnterpriseCapability(
            id: 'ecap_checkout',
            code: 'order-checkout',
            name: 'Gestion des commandes',
            linkedSystemCapabilityIds: const <String>['cap_orders'],
          ),
        ],
      );
      final syncedLinks = ContextMapSyncService.syncFromCatalog(withExistingCap);
      expect(syncedLinks.summary.addedCapabilities, 0);
      expect(syncedLinks.catalog.enterpriseCapabilities, hasLength(1));
      final linkedCap = syncedLinks.catalog.enterpriseCapabilities.single;
      expect(linkedCap.linkedDomainIds, contains('dom_sales'));
      expect(linkedCap.linkedBoundedContextIds, hasLength(1));

      final md = ContextMapMarkdownExporter.exportFullDossier(
        first.catalog,
        workspaceTitle: 'Shop',
      );
      expect(md, contains('## 1. Capability Map'));
      expect(md, contains('## 2. Bounded Contexts'));
      expect(md, contains('## 3. Context Map (Relations DDD & Dépendances)'));
      expect(md, contains('flowchart LR'));
      expect(md, contains('C4Context'));
      expect(md, contains('C4Container'));
      expect(md, contains('ContainerQueue'));
      expect(md, contains('System_Ext'));
    });
  });
}
