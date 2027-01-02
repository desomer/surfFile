import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_inbound_endpoints.dart';
import 'package:super_spec_forge/models/domain_outbound_mappings.dart';
import 'package:super_spec_forge/models/hybrid_search_models.dart';
import 'package:super_spec_forge/services/search/workspace_document_extractor.dart';

void main() {
  DomainCatalog buildCatalog() => DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_sales',
        domainCode: 'sales',
        name: 'Ventes',
        inboundEndpoints: DomainInboundEndpoints.parse(
          'POST /api/v1/orders:\n  body: OrderRequest\n',
          externalTypes: const {'OrderRequest'},
        ),
        outboundMappings: DomainOutboundMappings.parse(
          'PUBLISH orders.submitted.v1:\n  body: OrderSubmitted\n',
          externalTypes: const {'OrderSubmitted'},
        ),
      ),
    ],
    microservices: const [
      Microservice(
        id: 'svc_stripe',
        domainId: 'dom_sales',
        serviceCode: 'stripe-psp',
        name: 'Stripe',
        kind: DomainSystemKind.externalApp,
      ),
    ],
    boundedContexts: [
      BoundedContext(
        id: 'bc_ordering',
        domainId: 'dom_sales',
        code: 'ordering',
        name: 'Gestion des commandes',
        ubiquitousLanguageSummary: 'Panier, commande',
      ),
      BoundedContext(
        id: 'bc_billing',
        domainId: 'dom_sales',
        code: 'billing',
        name: 'Facturation',
      ),
      BoundedContext(
        id: 'bc_legacy',
        domainId: 'dom_sales',
        code: 'legacy',
        name: 'Ancien contexte',
        isActive: false,
      ),
    ],
    contextMapRelations: [
      ContextMapRelation(
        id: 'rel_1',
        upstreamContextId: 'bc_ordering',
        downstreamContextId: 'bc_billing',
        relationType: DddRelationType.customerSupplier,
      ),
    ],
    contextDependencies: const [
      ContextDependency(
        id: 'dep_1',
        sourceContextId: 'bc_billing',
        targetSystemId: 'svc_stripe',
        contractOrEvent: 'PaymentIntents API',
      ),
    ],
    enterpriseCapabilities: [
      EnterpriseCapability(id: 'ecap_1', code: 'SELL', name: 'Vendre'),
    ],
    valueStreams: [
      ValueStreamSpec(
        id: 'vs_1',
        code: 'O2C',
        name: 'Order to Cash',
        steps: const [
          ValueStreamStepSpec(id: 's1', name: 'Commander', outcome: 'Commande'),
        ],
      ),
    ],
    c4Architecture: C4ArchitectureSpec(
      actors: const [C4Actor(id: 'a1', name: 'Client', isExternal: true)],
      containers: const [
        C4ContainerNode(id: 'c1', name: 'Orders API', technology: 'Dart'),
      ],
      relations: const [
        C4Relation(id: 'r1', sourceId: 'c1', targetId: 'a1', label: 'Notifie'),
      ],
    ),
  );

  test('indexe les entrées/sorties et l’architecture métier du catalogue', () {
    final chunks = WorkspaceDocumentExtractor.extractDomainCatalog(
      buildCatalog(),
    );
    final byKind = <HybridEntityKind, List<HybridDocumentChunk>>{};
    for (final chunk in chunks) {
      (byKind[chunk.entityKind] ??= []).add(chunk);
      expect(chunk.sourceKey, WorkspaceDocumentExtractor.domainsSourceKey);
    }

    expect(byKind[HybridEntityKind.inboundEndpoint], hasLength(1));
    expect(
      byKind[HybridEntityKind.inboundEndpoint]!.single.domainId,
      'dom_sales',
    );
    expect(byKind[HybridEntityKind.outboundCall], hasLength(1));

    final contexts = byKind[HybridEntityKind.boundedContext]!;
    expect(contexts.map((c) => c.entityId), ['bc_ordering', 'bc_billing']);
    expect(contexts.first.body, contains('Panier, commande'));

    final relations = byKind[HybridEntityKind.contextMapRelation]!;
    expect(relations.map((c) => c.title), [
      'Gestion des commandes → Facturation',
      'Facturation → Stripe',
    ]);
    expect(relations.last.body, contains('PaymentIntents API'));

    expect(byKind[HybridEntityKind.enterpriseCapability], hasLength(1));
    expect(
      byKind[HybridEntityKind.valueStream]!.single.body,
      contains('Commander'),
    );

    final c4 = byKind[HybridEntityKind.c4Element]!;
    expect(c4.map((c) => c.entityId), ['a1', 'c1']);
    expect(c4.last.body, contains('→ Client : Notifie'));

    expect(
      chunks.map((c) => c.docId).toSet(),
      hasLength(chunks.length),
      reason: 'chaque fragment doit avoir un docId unique',
    );
  });
}
