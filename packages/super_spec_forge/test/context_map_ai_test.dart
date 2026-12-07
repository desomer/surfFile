import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/ai/context_map_ai.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';

void main() {
  test('ContextMapAiAgent.applyPatch applique un patch complet multi-couches et valide les invariants', () {
    final base = DomainCatalog(
      domains: const [
        FunctionalDomain(
          id: 'dom_commerce',
          domainCode: 'commerce',
          name: 'Commerce',
        ),
      ],
      microservices: const [
        Microservice(
          id: 'svc_orders',
          domainId: 'dom_commerce',
          serviceCode: 'orders-api',
          name: 'Orders API',
        ),
        Microservice(
          id: 'svc_stripe',
          domainId: 'dom_commerce',
          serviceCode: 'stripe',
          name: 'Stripe',
          kind: DomainSystemKind.externalApp,
        ),
      ],
    );

    final patch = <String, Object?>{
      'upsertBoundedContexts': [
        {
          'id': 'bc_orders',
          'domainId': 'dom_commerce',
          'code': 'orders',
          'name': 'Commandes',
          'ownerTeam': 'Squad Checkout',
          'strategicType': 'core',
          'systemIds': ['svc_orders'],
          'exposedApis': [
            {
              'id': 'api_orders',
              'name': 'Orders REST API',
              'protocol': 'REST',
              'endpoint': '/api/v1/orders',
              'ownerServiceId': 'svc_orders',
            },
          ],
          'publishedEvents': [
            {
              'id': 'evt_order_created',
              'name': 'OrderCreated',
              'channel': 'orders.events',
              'payloadSummary': ['orderId', 'total'],
            },
          ],
        },
        {
          'id': 'bc_payment',
          'domainId': 'commerce', // résolution par domainCode
          'code': 'payment',
          'name': 'Paiement',
          'ownerTeam': 'Squad Payment',
          'strategicType': 'supporting',
        },
      ],
      'upsertCapabilities': [
        {
          'id': 'ecap_checkout',
          'code': 'checkout',
          'name': 'Passage de commande',
          'strategicType': 'core',
          'ownerTeam': 'Squad Checkout',
          'linkedDomainIds': ['dom_commerce'],
          'linkedBoundedContextIds': ['bc_orders', 'bc_payment'],
        },
      ],
      'upsertRelations': [
        {
          'id': 'rel_orders_payment',
          'upstreamContextId': 'bc_orders',
          'downstreamContextId': 'bc_payment',
          'relationType': 'antiCorruptionLayer',
          'dependencyMode': 'asyncEvent',
          'criticality': 'high',
          'protocol': 'Kafka',
          'consumedEvents': ['OrderCreated'],
        },
      ],
      'upsertDependencies': [
        {
          'id': 'dep_payment_stripe',
          'sourceContextId': 'bc_payment',
          'targetSystemId': 'svc_stripe',
          'mode': 'syncApi',
          'criticality': 'critical',
          'protocol': 'REST / HTTPS',
          'contractOrEvent': 'PaymentIntents API',
        },
      ],
      'c4Architecture': {
        'systemTitle': 'SI Commerce',
        'upsertActors': [
          {'id': 'actor_buyer', 'name': 'Acheteur', 'isExternal': true},
        ],
        'upsertContainers': [
          {
            'id': 'c4_orders_api',
            'name': 'Orders API',
            'technology': 'NestJS',
            'kind': 'apiService',
            'boundedContextId': 'bc_orders',
            'linkedMicroserviceId': 'svc_orders',
          },
          {
            'id': 'c4_orders_db',
            'name': 'Orders DB',
            'technology': 'PostgreSQL',
            'kind': 'database',
            'boundedContextId': 'bc_orders',
          },
        ],
        'upsertRelations': [
          {
            'id': 'c4rel_1',
            'sourceId': 'actor_buyer',
            'targetId': 'c4_orders_api',
            'label': 'Passe commande',
            'technology': 'HTTPS',
          },
        ],
      },
    };

    final result = ContextMapAiAgent.applyPatch(base, patch: patch);
    expect(result.hasChanges, isTrue);
    expect(result.boundedContextsChanged, 2);
    expect(result.capabilitiesChanged, 1);
    expect(result.relationsChanged, 1);
    expect(result.dependenciesChanged, 1);
    expect(result.c4Changed, greaterThanOrEqualTo(4));
    expect(result.catalog.boundedContexts, hasLength(2));
    expect(
      result.catalog.contextMapRelations.single.relationType,
      DddRelationType.antiCorruptionLayer,
    );
    expect(result.catalog.contextDependencies.single.targetSystemId, 'svc_stripe');
    expect(result.catalog.c4Architecture.containers, hasLength(2));
    expect(result.summary, contains('2 Bounded Context(s)'));

    // Suppression propre d'un Bounded Context par patch (cascade relations & dépendances)
    final removed = ContextMapAiAgent.applyPatch(
      result.catalog,
      patch: const {
        'removeBoundedContextIds': ['bc_payment'],
      },
    );
    expect(removed.catalog.boundedContexts, hasLength(1));
    expect(removed.catalog.contextMapRelations, isEmpty);
    expect(removed.catalog.contextDependencies, isEmpty);
  });
}
