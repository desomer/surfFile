/// Service pur de projection de l'architecture d'un [DomainCatalog] vers un
/// graphe hiérarchique en poupées russes façon IcePanel
/// ([ArchitecturePlanBuilder]).
library;

import 'dart:collection';
import 'dart:math' as math;

import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/architecture_plan_graph.dart';
import '../models/c4_architecture_spec.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/frontend_design_spec.dart';
import '../models/system_capability.dart';
import '../models/usecase_orchestration_spec.dart';
import '../models/value_object_spec.dart';

/// Construit un [ArchitecturePlanGraph] en lecture seule à partir des modèles
/// existants du workspace, sans altérer la persistance.
class ArchitecturePlanBuilder {
  const ArchitecturePlanBuilder._();

  /// Id stable du nœud racine entreprise.
  static const String enterpriseRootId = 'plan_enterprise_root';

  /// Libellé fixe du nœud racine entreprise.
  static const String enterpriseRootTitle = 'Entreprise · Architecture SI';

  /// Clé canonique d'un domaine applicatif.
  static String domainKey(String id) => 'dom:$id';

  /// Clé canonique d'une Business Capability.
  static String capabilityKey(String id) => 'cap:$id';

  /// Clé canonique d'une fonction métier.
  static String businessFunctionKey(String id) => 'fn:$id';

  /// Clé canonique d'un produit.
  static String productKey(String id) => 'prod:$id';

  /// Clé canonique d'un Bounded Context.
  static String boundedContextKey(String id) => 'bc:$id';

  /// Clé canonique d'une application / microservice.
  static String serviceKey(String id) => 'app:$id';

  /// Clé canonique d'un conteneur C4 autonome.
  static String c4ContainerKey(String id) => 'c4:$id';

  /// Clé canonique d'un acteur C4.
  static String actorKey(String id) => 'actor:$id';

  /// Construit le graphe hiérarchique complet pour [catalog].
  static ArchitecturePlanGraph build(
    DomainCatalog catalog, {
    PlanGroupingMode groupingMode = PlanGroupingMode.byCapability,
    ArchitecturePlanFilter? filter,
    String? filterDomainId,
    CapabilityStrategicType? filterStrategicType,
    String searchQuery = '',
    bool hideEmptyContainers = false,
    String? activeFlowId,
    Set<String> projectImpactedKeys = const <String>{},
  }) {
    final baseFilter = filter ?? ArchitecturePlanFilter.empty;
    final effectiveFilter = baseFilter.copyWith(
      domainIds: filterDomainId != null && filterDomainId.isNotEmpty
          ? <String>{...baseFilter.domainIds, filterDomainId}
          : null,
      strategicTypes: filterStrategicType != null
          ? <CapabilityStrategicType>{
              ...baseFilter.strategicTypes,
              filterStrategicType,
            }
          : null,
      searchQuery: searchQuery.isNotEmpty ? searchQuery : null,
    );
    final effectiveDomainIds = <String>{
      for (final id in effectiveFilter.domainIds)
        if (id.isNotEmpty) id,
    };

    // Ne coupe pas les domaines au stade de construction si on a besoin du contexte
    // global (mode Surligner, Ego-Graph, Chemin A->B, voisins externes, épinglés, exclusion).
    final deferScopeToPostFilter =
        effectiveFilter.displayMode == PlanFilterDisplayMode.highlight ||
        effectiveFilter.hasPivotScope ||
        effectiveFilter.hasPathScope ||
        effectiveFilter.includeDirectNeighbors ||
        effectiveFilter.pinnedEntityKeys.isNotEmpty ||
        effectiveFilter.expandedNeighborKeys.isNotEmpty ||
        effectiveFilter.excludeDomainIds ||
        effectiveFilter.excludeBoundedContextIds;

    final buildDomainFilter = deferScopeToPostFilter
        ? const <String>{}
        : effectiveDomainIds;
    final hasBuildScopeRestriction =
        !deferScopeToPostFilter &&
        (effectiveDomainIds.isNotEmpty ||
            effectiveFilter.boundedContextIds.any((id) => id.isNotEmpty));

    final deduplicate =
        groupingMode == PlanGroupingMode.byApplication ||
        effectiveFilter.deduplicationMode ==
            PlanDeduplicationMode.uniqueCanonical;

    final registry = _PlanBuildRegistry(
      catalog: catalog,
      deduplicate: deduplicate,
    );

    final children = <PlanNode>[];
    switch (groupingMode) {
      case PlanGroupingMode.byDomain:
        children.addAll(
          _buildByDomain(registry, filterDomainIds: buildDomainFilter),
        );
      case PlanGroupingMode.byCapability:
        children.addAll(
          _buildByCapability(registry, filterDomainIds: buildDomainFilter),
        );
      case PlanGroupingMode.byCapabilityApps:
        children.addAll(
          _buildByCapabilityApps(registry, filterDomainIds: buildDomainFilter),
        );
      case PlanGroupingMode.byProduct:
        children.addAll(
          _buildByProduct(registry, filterDomainIds: buildDomainFilter),
        );
      case PlanGroupingMode.byApplication:
        children.addAll(
          _buildByApplication(registry, filterDomainIds: buildDomainFilter),
        );
    }

    // Shared Kernel (Value Objects transverses)
    if (groupingMode != PlanGroupingMode.byApplication &&
        groupingMode != PlanGroupingMode.byCapabilityApps &&
        catalog.sharedValueObjects.isNotEmpty &&
        !hasBuildScopeRestriction) {
      final voNodes = <PlanNode>[
        for (final vo in catalog.sharedValueObjects)
          _buildValueObjectNode(
            vo: vo,
            idPrefix: 'plan_shared',
            depth: 2,
          ),
      ];
      children.add(
        PlanNode(
          id: 'plan_shared_kernel',
          kind: PlanNodeKind.domain,
          title: 'Shared Kernel',
          subtitle: '${voNodes.length} Value Object(s) partagé(s)',
          code: 'shared-kernel',
          description:
              'Value Objects immuables partagés entre tous les domaines du workspace.',
          depth: 1,
          strategicType: CapabilityStrategicType.generic,
          badges: const <String>['Shared Kernel'],
          designTarget: PlanDesignTarget.valueObjects,
          isVirtual: true,
          children: voNodes,
        ),
      );
    }

    // Acteurs C4 (au niveau Entreprise ; filtrés si portée domaine/BC restreinte)
    for (final actor in catalog.c4Architecture.actors) {
      if (hasBuildScopeRestriction) {
        final touchesPlaced = catalog.c4Architecture.relations.any((rel) {
          final otherId = rel.sourceId == actor.id
              ? rel.targetId
              : (rel.targetId == actor.id ? rel.sourceId : null);
          if (otherId == null) return false;
          return registry.c4NodeIds.containsKey(otherId) ||
              registry.c4ComponentNodeIds.containsKey(otherId) ||
              registry.bcNodeIds.containsKey(otherId);
        });
        if (!touchesPlaced) continue;
      }
      final actorId = 'plan_actor_${actor.id}';
      registry.actorNodeIds[actor.id] = actorId;
      children.add(
        PlanNode(
          id: actorId,
          kind: PlanNodeKind.actor,
          title: actor.name,
          subtitle: actor.isExternal ? 'Acteur externe' : 'Acteur interne',
          description: actor.description,
          depth: 1,
          canonicalEntityKey: actorKey(actor.id),
          badges: <String>[
            actor.isExternal ? 'Externe' : 'Interne',
            if (actor.linkedPersonaName.isNotEmpty) actor.linkedPersonaName,
          ],
          designTarget: PlanDesignTarget.contextMap,
        ),
      );
    }

    // Conteneurs C4 sans domaine ni BC identifié
    if (groupingMode != PlanGroupingMode.byApplication &&
        !hasBuildScopeRestriction) {
      final orphanC4 = catalog.c4Architecture.containers
          .where((c) => !registry.placedC4ContainerIds.contains(c.id))
          .toList();
      if (orphanC4.isNotEmpty) {
        children.add(
          PlanNode(
            id: 'plan_c4_transverse',
            kind: PlanNodeKind.domain,
            title: 'Infrastructure & C4 transverse',
            subtitle: '${orphanC4.length} conteneur(s) C4',
            depth: 1,
            isVirtual: true,
            designTarget: PlanDesignTarget.contextMap,
            children: [
              for (final c4 in orphanC4)
                _buildC4ContainerNode(
                  registry: registry,
                  c4: c4,
                  idPrefix: 'plan_c4_transverse',
                  depth: 2,
                ),
            ],
          ),
        );
      }
    }

    var root = PlanNode(
      id: enterpriseRootId,
      kind: PlanNodeKind.enterprise,
      title: enterpriseRootTitle,
      subtitle:
          '${catalog.domains.length} domaine(s) · '
          '${catalog.boundedContexts.length} BC · '
          '${catalog.microservices.length} app.',
      description: 'Vue d’ensemble hiérarchique du système d’information.',
      depth: 0,
      designTarget: PlanDesignTarget.contextMap,
      children: children,
    );

    root = _withSemanticDepth(root);

    final allEdges = _spreadOverDuplicates(
      _buildEdges(registry, groupingMode: groupingMode),
      registry,
    );
    final allFlows = _buildFlows(registry);

    // Statistiques avant filtrage (calculées directement sur le catalogue complet
    // pour rester exactes même lorsqu'un filtre Domaine est actif).
    final linkedC4Ids = <String>{
      for (final c4 in catalog.c4Architecture.containers)
        if (c4.linkedMicroserviceId != null &&
            catalog.serviceById(c4.linkedMicroserviceId!) != null)
          c4.id,
    };
    final totalCatalogApps =
        catalog.microservices.length +
        catalog.c4Architecture.containers
            .where((c) => !linkedC4Ids.contains(c.id))
            .length;
    final totalCatalogBcs = catalog.boundedContexts.length;

    final rawParentOf = <String, String>{};
    final rawCanonicalOf = <String, String>{};
    _indexTreeMetadata(root, null, rawParentOf, rawCanonicalOf);

    // Adjacence canonique complète (sur toutes les arêtes du catalogue)
    final fullOutAdj = <String, Set<String>>{};
    final fullInAdj = <String, Set<String>>{};
    _populateCanonicalAdjacency(
      allEdges,
      rawCanonicalOf,
      rawParentOf,
      fullOutAdj,
      fullInAdj,
    );

    var edges = _filterEdges(
      allEdges,
      effectiveFilter,
      parentOf: rawParentOf,
    );

    final matchingEdgeEndpoints = effectiveFilter.hasEdgeFilter
        ? <String>{
            for (final e in edges) ...<String>[e.sourceNodeId, e.targetNodeId],
          }
        : const <String>{};

    // Adjacence canonique filtrée (pour Ego-Graph, Chemin A->B et + Voisins directs)
    final filteredOutAdj = <String, Set<String>>{};
    final filteredInAdj = <String, Set<String>>{};
    _populateCanonicalAdjacency(
      edges,
      rawCanonicalOf,
      rawParentOf,
      filteredOutAdj,
      filteredInAdj,
    );

    // Calcul Ego-Graph (pivots ±N sauts + colonnes orientées Amont ← Pivot → Aval)
    Map<String, int>? egoDistances;
    Map<String, int>? egoSignedColumns;
    if (effectiveFilter.hasPivotScope) {
      final ego = _computeEgoGraphDistances(
        pivots: effectiveFilter.pivotEntityKeys,
        maxHops: effectiveFilter.neighborhoodHops,
        direction: effectiveFilter.neighborhoodDirection,
        outAdj: filteredOutAdj,
        inAdj: filteredInAdj,
        catalog: catalog,
      );
      egoDistances = ego.distances;
      egoSignedColumns = ego.signedColumns;
    }

    // Calcul Chemin A -> B (corridor + indicateur pathFound)
    Map<String, int>? pathDistances;
    Map<String, int>? pathSignedColumns;
    Set<String>? pathIncludedKeys;
    bool? pathFound;
    if (effectiveFilter.hasPathScope) {
      final pathRes = _computePathCorridorDistances(
        sourceKey: effectiveFilter.pathSourceEntityKey!.trim(),
        targetKey: effectiveFilter.pathTargetEntityKey!.trim(),
        maxHops: effectiveFilter.pathMaxHops,
        outAdj: filteredOutAdj,
        inAdj: filteredInAdj,
        catalog: catalog,
      );
      pathDistances = pathRes.distances;
      pathSignedColumns = pathRes.signedColumns;
      pathIncludedKeys = pathRes.includedKeys;
      pathFound = pathRes.found;
    }

    // Parcours actif isolé
    Set<String>? isolatedFlowNodeIds;
    if (effectiveFilter.isolateActiveFlow &&
        activeFlowId != null &&
        activeFlowId.trim().isNotEmpty) {
      final matchedFlow = allFlows
          .where((f) => f.id == activeFlowId)
          .firstOrNull;
      if (matchedFlow != null) {
        isolatedFlowNodeIds = matchedFlow.involvedNodeIds;
      }
    }

    // Voisins dépliés incrémentalement depuis les cartes (+N voisins)
    final expandedResolvedKeys = <String>{};
    for (final expKey in effectiveFilter.expandedNeighborKeys) {
      expandedResolvedKeys.add(expKey);
      expandedResolvedKeys.addAll(fullOutAdj[expKey] ?? const <String>{});
      expandedResolvedKeys.addAll(fullInAdj[expKey] ?? const <String>{});
    }

    final needsTreeFilter =
        effectiveFilter.hasAnyFilter ||
        hideEmptyContainers ||
        isolatedFlowNodeIds != null ||
        projectImpactedKeys.isNotEmpty;

    if (needsTreeFilter) {
      root = _applyFullFilterPipeline(
        root: root,
        filter: effectiveFilter,
        edges: edges,
        matchingEdgeEndpoints: matchingEdgeEndpoints,
        egoDistances: egoDistances,
        egoSignedColumns: egoSignedColumns,
        pathDistances: pathDistances,
        pathSignedColumns: pathSignedColumns,
        pathIncludedKeys: pathIncludedKeys,
        isolatedFlowNodeIds: isolatedFlowNodeIds,
        expandedResolvedKeys: expandedResolvedKeys,
        projectImpactedKeys: projectImpactedKeys,
        filteredOutAdj: filteredOutAdj,
        filteredInAdj: filteredInAdj,
        hideEmptyContainers: hideEmptyContainers,
        applyDomainFilterInTree: deferScopeToPostFilter,
      );
    }

    final survivingIds = _collectNodeIds(root);
    edges = edges
        .where(
          (e) =>
              survivingIds.contains(e.sourceNodeId) &&
              survivingIds.contains(e.targetNodeId),
        )
        .toList();

    var flows = allFlows;
    if (effectiveFilter.hasAnyFilter || hideEmptyContainers) {
      flows = flows
          .where((f) => f.steps.any((s) => survivingIds.contains(s.nodeId)))
          .toList();
    }

    // Statistiques finales et voisins masqués par entité visible
    final visibleAppKeys = <String>{};
    final visibleBcKeys = <String>{};
    final visibleCanonicalKeys = <String>{};
    _collectCanonicalCounts(
      root,
      visibleAppKeys,
      visibleBcKeys,
      allVisibleKeys: visibleCanonicalKeys,
    );

    final hiddenNeighborCounts = <String, PlanNeighborCounts>{};
    for (final key in visibleCanonicalKeys) {
      final hiddenIn = (fullInAdj[key] ?? const <String>{})
          .where((k) => k != key && !visibleCanonicalKeys.contains(k))
          .length;
      final hiddenOut = (fullOutAdj[key] ?? const <String>{})
          .where((k) => k != key && !visibleCanonicalKeys.contains(k))
          .length;
      if (hiddenIn > 0 || hiddenOut > 0) {
        hiddenNeighborCounts[key] = PlanNeighborCounts(
          incoming: hiddenIn,
          outgoing: hiddenOut,
        );
      }
    }

    final stats = PlanGraphStats(
      totalApplications: math.max(totalCatalogApps, visibleAppKeys.length),
      visibleApplications: visibleAppKeys.length,
      totalBoundedContexts: math.max(totalCatalogBcs, visibleBcKeys.length),
      visibleBoundedContexts: visibleBcKeys.length,
      totalEdges: allEdges.length,
      visibleEdges: edges.length,
      pathFound: pathFound,
      hiddenNeighborCounts: hiddenNeighborCounts,
    );

    return ArchitecturePlanGraph(
      root: root,
      edges: edges,
      flows: flows,
      stats: stats,
    );
  }

  static List<PlanNode> _buildByApplication(
    _PlanBuildRegistry registry, {
    Set<String> filterDomainIds = const <String>{},
  }) {
    final catalog = registry.catalog;
    final out = <PlanNode>[];
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };

    // Index des Bounded Contexts portant chaque applicatif
    final bcsByServiceId = <String, List<BoundedContext>>{};
    for (final bc in catalog.boundedContexts) {
      for (final sysId in bc.systemIds) {
        bcsByServiceId.putIfAbsent(sysId, () => <BoundedContext>[]).add(bc);
      }
    }

    for (final svc in catalog.microservices) {
      if (filterDomainIds.isNotEmpty &&
          !filterDomainIds.contains(svc.domainId)) {
        continue;
      }
      final domain = domainById[svc.domainId];
      if (domain == null) continue;
      final ownerBcs = bcsByServiceId[svc.id] ?? const <BoundedContext>[];
      final primaryBc = ownerBcs.isNotEmpty ? ownerBcs.first : null;
      final appNode = _buildApplicationNode(
        registry: registry,
        domain: domain,
        service: svc,
        parentBc: primaryBc,
        idPrefix: 'plan_apps',
        depth: 3,
        extraContextLabels: <String>[
          domain.name,
          for (final bc in ownerBcs) bc.name,
        ],
      );
      if (appNode != null) {
        out.add(appNode);
      }
    }

    // Conteneurs C4 autonomes (non liés à un Microservice déjà placé)
    for (final c4 in catalog.c4Architecture.containers) {
      if (registry.placedC4ContainerIds.contains(c4.id)) continue;
      final bc = c4.boundedContextId != null
          ? catalog.boundedContextById(c4.boundedContextId!)
          : null;
      if (filterDomainIds.isNotEmpty &&
          bc != null &&
          !filterDomainIds.contains(bc.domainId)) {
        continue;
      }
      out.add(
        _buildC4ContainerNode(
          registry: registry,
          c4: c4,
          idPrefix: 'plan_apps',
          depth: 3,
          domainId: bc?.domainId,
          boundedContextId: bc?.id,
        ),
      );
    }

    return out;
  }

  static List<PlanNode> _buildByDomain(
    _PlanBuildRegistry registry, {
    Set<String> filterDomainIds = const <String>{},
  }) {
    final catalog = registry.catalog;
    final out = <PlanNode>[];
    for (final domain in catalog.domains) {
      if (filterDomainIds.isNotEmpty &&
          !filterDomainIds.contains(domain.id)) {
        continue;
      }
      final domainNodeId = 'plan_dom_${domain.id}';
      final domainChildren = <PlanNode>[];

      final bcs = catalog.boundedContextsForDomain(domain.id);
      final services = catalog.microservices
          .where((s) => s.domainId == domain.id)
          .toList();
      final placedServiceIds = <String>{};

      for (final bc in bcs) {
        final bcNode = _buildBoundedContextNode(
          registry: registry,
          domain: domain,
          bc: bc,
          idPrefix: domainNodeId,
          depth: 2,
          placedServiceIds: placedServiceIds,
        );
        if (bcNode != null) {
          domainChildren.add(bcNode);
        }
      }

      // Applicatifs du domaine non rattachés à un Bounded Context
      final unattachedServices = services
          .where((s) => !placedServiceIds.contains(s.id))
          .toList();
      for (final svc in unattachedServices) {
        final appNode = _buildApplicationNode(
          registry: registry,
          domain: domain,
          service: svc,
          parentBc: null,
          idPrefix: domainNodeId,
          depth: 2,
        );
        if (appNode != null) {
          domainChildren.add(appNode);
        }
      }

      // Capabilities d'entreprise associées au domaine (résumé ou conteneur si sans BC)
      final domainCaps = catalog.enterpriseCapabilities
          .where(
            (c) =>
                c.isRoot &&
                c.linkedDomainIds.contains(domain.id) &&
                c.linkedBoundedContextIds.isEmpty,
          )
          .toList();
      for (final cap in domainCaps) {
        domainChildren.add(
          _buildCapabilityLeafNode(
            registry: registry,
            catalog: catalog,
            cap: cap,
            idPrefix: domainNodeId,
            depth: 2,
          ),
        );
      }

      // Artefacts de domaine non rattachés à un service précis (portée domaine global)
      domainChildren.addAll(
        _buildDomainGlobalArtifacts(
          registry: registry,
          domain: domain,
          idPrefix: domainNodeId,
          baseDepth: 2,
        ),
      );

      out.add(
        PlanNode(
          id: domainNodeId,
          kind: PlanNodeKind.domain,
          title: domain.name,
          subtitle:
              '${bcs.length} BC · ${services.length} app.'
              '${domain.contracts != null ? ' · ${domain.contracts!.groups.fold<int>(0, (s, g) => s + g.children.length)} mod.' : ''}',
          code: domain.domainCode,
          description: domain.description,
          depth: 1,
          domainId: domain.id,
          canonicalEntityKey: domainKey(domain.id),
          badges: <String>[
            if (!domain.isActive) 'Inactif',
            if (domain.techStackId != null) domain.techStackId!,
          ],
          designTarget: PlanDesignTarget.domainManagement,
          children: domainChildren,
        ),
      );
    }
    return out;
  }

  static List<PlanNode> _buildByCapability(
    _PlanBuildRegistry registry, {
    Set<String> filterDomainIds = const <String>{},
  }) {
    final catalog = registry.catalog;
    final out = <PlanNode>[];
    final placedBcIds = <String>{};

    final roots = catalog.enterpriseCapabilities.where((c) => c.isRoot).toList();
    final childrenByParent = <String, List<EnterpriseCapability>>{};
    for (final cap in catalog.enterpriseCapabilities) {
      if (!cap.isRoot && cap.parentCapabilityId != null) {
        childrenByParent
            .putIfAbsent(cap.parentCapabilityId!, () => <EnterpriseCapability>[])
            .add(cap);
      }
    }

    PlanNode buildCapNode(EnterpriseCapability cap, String idPrefix, int depth) {
      final nodeId = '${idPrefix}_cap_${cap.id}';
      registry.capNodeIds.putIfAbsent(cap.id, () => nodeId);
      final capChildren = <PlanNode>[];

      for (final sub in childrenByParent[cap.id] ?? const <EnterpriseCapability>[]) {
        capChildren.add(buildCapNode(sub, nodeId, depth + 1));
      }

      // Fonctions métier rattachées à cette capability
      final capFunctions = catalog.businessFunctions
          .where((fn) => fn.capabilityId == cap.id)
          .toList();
      for (final fn in capFunctions) {
        capChildren.add(
          _buildBusinessFunctionNode(
            registry: registry,
            fn: fn,
            idPrefix: nodeId,
            depth: depth + 1,
            filterDomainIds: filterDomainIds,
            placedBcIds: placedBcIds,
          ),
        );
      }

      // Produits directement liés à cette capability sans fonction métier parente
      final directProducts = catalog.products
          .where(
            (p) =>
                p.businessFunctionId == null &&
                p.linkedCapabilityIds.contains(cap.id),
          )
          .toList();
      for (final prod in directProducts) {
        capChildren.add(
          _buildProductNode(
            registry: registry,
            prod: prod,
            idPrefix: nodeId,
            depth: depth + 1,
            filterDomainIds: filterDomainIds,
            placedBcIds: placedBcIds,
          ),
        );
      }

      for (final bcId in cap.linkedBoundedContextIds) {
        if (placedBcIds.contains(bcId)) continue;
        final bc = catalog.boundedContextById(bcId);
        if (bc == null) continue;
        if (filterDomainIds.isNotEmpty &&
            !filterDomainIds.contains(bc.domainId)) {
          continue;
        }
        final domain = catalog.domains
            .where((d) => d.id == bc.domainId)
            .firstOrNull;
        if (domain == null) continue;
        placedBcIds.add(bc.id);
        final bcNode = _buildBoundedContextNode(
          registry: registry,
          domain: domain,
          bc: bc,
          idPrefix: nodeId,
          depth: depth + 1,
          parentContextLabel: cap.name,
        );
        if (bcNode != null) {
          capChildren.add(bcNode);
        }
      }

      return PlanNode(
        id: nodeId,
        kind: cap.isRoot
            ? PlanNodeKind.capability
            : PlanNodeKind.subCapability,
        title: cap.name,
        subtitle:
            '${cap.strategicType.label} · ${cap.maturity.shortLabel}'
            '${cap.ownerTeam.isNotEmpty ? ' · ${cap.ownerTeam}' : ''}',
        code: cap.code,
        description: cap.description,
        depth: depth,
        strategicType: cap.strategicType,
        maturity: cap.maturity,
        ownerTeam: cap.ownerTeam,
        domainId: cap.linkedDomainIds.firstOrNull,
        capabilityId: cap.id,
        canonicalEntityKey: capabilityKey(cap.id),
        badges: <String>[cap.strategicType.label, cap.maturity.shortLabel],
        designTarget: PlanDesignTarget.contextMap,
        isUnlinked: capChildren.isEmpty && cap.linkedBoundedContextIds.isEmpty,
        children: capChildren,
      );
    }

    bool capMatchesDomains(EnterpriseCapability cap, Set<String> domainIds) {
      if (cap.linkedDomainIds.any(domainIds.contains)) return true;
      if (cap.linkedBoundedContextIds.any(
        (id) => domainIds.contains(catalog.boundedContextById(id)?.domainId),
      )) {
        return true;
      }
      for (final sub in childrenByParent[cap.id] ?? const <EnterpriseCapability>[]) {
        if (capMatchesDomains(sub, domainIds)) return true;
      }
      for (final fn in catalog.businessFunctions) {
        if (fn.capabilityId == cap.id &&
            (fn.linkedDomainIds.any(domainIds.contains) ||
                fn.linkedBoundedContextIds.any(
                  (id) => domainIds.contains(
                    catalog.boundedContextById(id)?.domainId,
                  ),
                ))) {
          return true;
        }
      }
      return false;
    }

    for (final rootCap in roots) {
      if (filterDomainIds.isNotEmpty &&
          !capMatchesDomains(rootCap, filterDomainIds)) {
        continue;
      }
      out.add(buildCapNode(rootCap, 'plan_capmap', 1));
    }

    // Bounded Contexts non rattachés à une EnterpriseCapability
    final unmappedBcs = catalog.boundedContexts
        .where(
          (bc) =>
              !placedBcIds.contains(bc.id) &&
              (filterDomainIds.isEmpty ||
                  filterDomainIds.contains(bc.domainId)),
        )
        .toList();
    if (unmappedBcs.isNotEmpty) {
      final unmappedChildren = <PlanNode>[];
      for (final bc in unmappedBcs) {
        final domain = catalog.domains
            .where((d) => d.id == bc.domainId)
            .firstOrNull;
        if (domain == null) continue;
        final bcNode = _buildBoundedContextNode(
          registry: registry,
          domain: domain,
          bc: bc,
          idPrefix: 'plan_unmapped_bcs',
          depth: 2,
        );
        if (bcNode != null) {
          unmappedChildren.add(bcNode);
        }
      }
      if (unmappedChildren.isNotEmpty) {
        out.add(
          PlanNode(
            id: 'plan_unmapped_bcs',
            kind: PlanNodeKind.capability,
            title: 'Autres Bounded Contexts',
            subtitle: '${unmappedChildren.length} BC sans capability parente',
            depth: 1,
            isVirtual: true,
            designTarget: PlanDesignTarget.contextMap,
            children: unmappedChildren,
          ),
        );
      }
    }

    // Fallback si aucune capability ni BC : basculer sur les domaines pour ne rien masquer
    if (out.isEmpty && catalog.domains.isNotEmpty) {
      return _buildByDomain(registry, filterDomainIds: filterDomainIds);
    }

    return out;
  }

  /// Une boîte par capability L1 contenant les applications qui la réalisent,
  /// elle ou ses sous-capabilities. À défaut de fonction applicative déclarée,
  /// les applications de ses Bounded Contexts sont reprises.
  static List<PlanNode> _buildByCapabilityApps(
    _PlanBuildRegistry registry, {
    Set<String> filterDomainIds = const <String>{},
  }) {
    final catalog = registry.catalog;
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final childrenByParent = <String, List<EnterpriseCapability>>{};
    for (final cap in catalog.enterpriseCapabilities) {
      if (cap.parentCapabilityId case final parent? when !cap.isRoot) {
        childrenByParent
            .putIfAbsent(parent, () => <EnterpriseCapability>[])
            .add(cap);
      }
    }
    bool isInScope(Microservice s) =>
        domainById.containsKey(s.domainId) &&
        (filterDomainIds.isEmpty || filterDomainIds.contains(s.domainId));

    final out = <PlanNode>[];
    final placedServiceIds = <String>{};
    final placedBcIds = <String>{};

    PlanNode? placeApp(
      Microservice service,
      String groupId, {
      BoundedContext? bc,
      String? contextLabel,
    }) {
      final node = _buildApplicationNode(
        registry: registry,
        domain: domainById[service.domainId]!,
        service: service,
        parentBc: bc,
        idPrefix: groupId,
        depth: 2,
        parentContextLabel: contextLabel,
      );
      if (node == null) return null;
      placedServiceIds.add(service.id);
      registry.appCopies.putIfAbsent(
        registry.serviceNodeIds[service.id]!,
        () => <String, String>{},
      )[groupId] = node.id;
      return node;
    }

    for (final root in catalog.enterpriseCapabilities.where((c) => c.isRoot)) {
      final family = <EnterpriseCapability>[root];
      final seen = <String>{root.id};
      for (var i = 0; i < family.length; i++) {
        for (final sub
            in childrenByParent[family[i].id] ??
                const <EnterpriseCapability>[]) {
          if (seen.add(sub.id)) family.add(sub);
        }
      }
      final bcs = <BoundedContext>[
        for (final id in {for (final c in family) ...c.linkedBoundedContextIds})
          ?catalog.boundedContextById(id),
      ];
      final realizing = <Microservice>{
        for (final c in family)
          for (final id in c.linkedSystemCapabilityIds)
            ?catalog.systemCapabilityById(id)?.service,
      };
      final apps = <String, Microservice>{
        for (final s
            in realizing.isNotEmpty
                ? realizing
                : {
                    for (final bc in bcs)
                      for (final id in bc.systemIds) ?catalog.serviceById(id),
                  })
          if (isInScope(s)) s.id: s,
      };
      if (filterDomainIds.isNotEmpty && apps.isEmpty) continue;

      final nodeId = 'plan_capapps_${root.id}';
      for (final c in family) {
        registry.capNodeIds.putIfAbsent(c.id, () => nodeId);
      }
      final appNodes = <PlanNode>[
        for (final s in apps.values)
          ?placeApp(
            s,
            nodeId,
            bc: bcs.where((b) => b.systemIds.contains(s.id)).firstOrNull,
            contextLabel: root.name,
          ),
        // Conteneurs C4 des mêmes contextes, sans applicatif déclaré
        if (realizing.isEmpty)
          for (final bc in bcs)
            if ((filterDomainIds.isEmpty ||
                    filterDomainIds.contains(bc.domainId)) &&
                placedBcIds.add(bc.id))
              for (final c4 in catalog.c4Architecture.containers)
                if (c4.boundedContextId == bc.id &&
                    c4.linkedMicroserviceId == null)
                  _buildC4ContainerNode(
                    registry: registry,
                    c4: c4,
                    idPrefix: nodeId,
                    depth: 2,
                    domainId: bc.domainId,
                    boundedContextId: bc.id,
                  ),
      ];
      out.add(
        PlanNode(
          id: nodeId,
          kind: PlanNodeKind.capability,
          title: root.name,
          subtitle:
              '${root.strategicType.label} · ${appNodes.length} app.'
              '${root.ownerTeam.isNotEmpty ? ' · ${root.ownerTeam}' : ''}',
          code: root.code,
          description: root.description,
          depth: 1,
          strategicType: root.strategicType,
          maturity: root.maturity,
          ownerTeam: root.ownerTeam,
          domainId: root.linkedDomainIds.firstOrNull,
          capabilityId: root.id,
          canonicalEntityKey: capabilityKey(root.id),
          badges: <String>[
            root.strategicType.label,
            if (family.length > 1) '${family.length - 1} sous-cap.',
          ],
          designTarget: PlanDesignTarget.contextMap,
          isUnlinked: appNodes.isEmpty,
          children: appNodes,
        ),
      );
    }

    const orphanId = 'plan_capapps_orphans';
    final orphans = <PlanNode>[
      for (final s in catalog.microservices)
        if (isInScope(s) && !placedServiceIds.contains(s.id))
          ?placeApp(
            s,
            orphanId,
            bc: catalog.boundedContexts
                .where((b) => b.systemIds.contains(s.id))
                .firstOrNull,
          ),
    ];
    if (orphans.isNotEmpty) {
      out.add(
        PlanNode(
          id: orphanId,
          kind: PlanNodeKind.capability,
          title: 'Applications sans capability',
          subtitle: '${orphans.length} app. non reliée(s) à une capability',
          depth: 1,
          isVirtual: true,
          designTarget: PlanDesignTarget.contextMap,
          children: orphans,
        ),
      );
    }
    return out;
  }

  static List<PlanNode> _buildByProduct(
    _PlanBuildRegistry registry, {
    Set<String> filterDomainIds = const <String>{},
  }) {
    final catalog = registry.catalog;
    final out = <PlanNode>[];
    final placedBcIds = <String>{};
    final placedProductIds = <String>{};

    for (final fn in catalog.businessFunctions) {
      if (filterDomainIds.isNotEmpty &&
          fn.linkedDomainIds.isNotEmpty &&
          !fn.linkedDomainIds.any(filterDomainIds.contains)) {
        continue;
      }
      final fnNode = _buildBusinessFunctionNode(
        registry: registry,
        fn: fn,
        idPrefix: 'plan_prodview',
        depth: 1,
        filterDomainIds: filterDomainIds,
        placedBcIds: placedBcIds,
        placedProductIds: placedProductIds,
      );
      out.add(fnNode);
    }

    // Produits sans fonction métier parente
    for (final prod in catalog.products) {
      if (placedProductIds.contains(prod.id)) continue;
      if (filterDomainIds.isNotEmpty &&
          prod.linkedDomainIds.isNotEmpty &&
          !prod.linkedDomainIds.any(filterDomainIds.contains)) {
        continue;
      }
      placedProductIds.add(prod.id);
      out.add(
        _buildProductNode(
          registry: registry,
          prod: prod,
          idPrefix: 'plan_prodview',
          depth: 1,
          filterDomainIds: filterDomainIds,
          placedBcIds: placedBcIds,
        ),
      );
    }

    // Bounded Contexts hors produit
    final unmappedBcs = catalog.boundedContexts
        .where(
          (bc) =>
              !placedBcIds.contains(bc.id) &&
              (filterDomainIds.isEmpty ||
                  filterDomainIds.contains(bc.domainId)),
        )
        .toList();
    if (unmappedBcs.isNotEmpty) {
      final unmappedChildren = <PlanNode>[];
      for (final bc in unmappedBcs) {
        final domain = catalog.domains
            .where((d) => d.id == bc.domainId)
            .firstOrNull;
        if (domain == null) continue;
        final bcNode = _buildBoundedContextNode(
          registry: registry,
          domain: domain,
          bc: bc,
          idPrefix: 'plan_unmapped_prod_bcs',
          depth: 2,
        );
        if (bcNode != null) {
          unmappedChildren.add(bcNode);
        }
      }
      if (unmappedChildren.isNotEmpty) {
        out.add(
          PlanNode(
            id: 'plan_unmapped_prod_bcs',
            kind: PlanNodeKind.product,
            title: 'Socle & Contextes hors produit',
            subtitle: '${unmappedChildren.length} BC sans produit',
            depth: 1,
            isVirtual: true,
            designTarget: PlanDesignTarget.contextMap,
            children: unmappedChildren,
          ),
        );
      }
    }

    if (out.isEmpty && catalog.domains.isNotEmpty) {
      return _buildByDomain(registry, filterDomainIds: filterDomainIds);
    }

    return out;
  }

  static PlanNode _buildBusinessFunctionNode({
    required _PlanBuildRegistry registry,
    required BusinessFunctionSpec fn,
    required String idPrefix,
    required int depth,
    required Set<String> filterDomainIds,
    required Set<String> placedBcIds,
    Set<String>? placedProductIds,
  }) {
    final catalog = registry.catalog;
    final fnNodeId = '${idPrefix}_fn_${fn.id}';
    final children = <PlanNode>[];
    final localBcIds = <String>{};

    final fnProducts = catalog.products
        .where((p) => p.businessFunctionId == fn.id)
        .toList();
    for (final prod in fnProducts) {
      placedProductIds?.add(prod.id);
      children.add(
        _buildProductNode(
          registry: registry,
          prod: prod,
          idPrefix: fnNodeId,
          depth: depth + 1,
          filterDomainIds: filterDomainIds,
          placedBcIds: placedBcIds,
          localBcIds: localBcIds,
        ),
      );
    }

    for (final bcId in fn.linkedBoundedContextIds) {
      if (localBcIds.contains(bcId)) continue;
      final bc = catalog.boundedContextById(bcId);
      if (bc == null) continue;
      if (filterDomainIds.isNotEmpty &&
          !filterDomainIds.contains(bc.domainId)) {
        continue;
      }
      final domain = catalog.domains
          .where((d) => d.id == bc.domainId)
          .firstOrNull;
      if (domain == null) continue;
      placedBcIds.add(bc.id);
      localBcIds.add(bc.id);
      final bcNode = _buildBoundedContextNode(
        registry: registry,
        domain: domain,
        bc: bc,
        idPrefix: fnNodeId,
        depth: depth + 1,
        parentContextLabel: fn.name,
      );
      if (bcNode != null) {
        children.add(bcNode);
      }
    }

    return PlanNode(
      id: fnNodeId,
      kind: PlanNodeKind.businessFunction,
      title: fn.name,
      subtitle: [
        if (fn.ownerTeam.isNotEmpty) fn.ownerTeam,
        if (fnProducts.isNotEmpty) '${fnProducts.length} produit(s)',
      ].join(' · '),
      code: fn.code,
      description: fn.description,
      depth: depth,
      ownerTeam: fn.ownerTeam,
      domainId: fn.linkedDomainIds.firstOrNull,
      businessFunctionId: fn.id,
      canonicalEntityKey: businessFunctionKey(fn.id),
      badges: <String>[
        'Fonction',
        if (fnProducts.isNotEmpty) '${fnProducts.length} prod.',
      ],
      designTarget: PlanDesignTarget.contextMap,
      isUnlinked: children.isEmpty && fn.linkedBoundedContextIds.isEmpty,
      children: children,
    );
  }

  static PlanNode _buildProductNode({
    required _PlanBuildRegistry registry,
    required ProductSpec prod,
    required String idPrefix,
    required int depth,
    required Set<String> filterDomainIds,
    required Set<String> placedBcIds,
    Set<String>? localBcIds,
  }) {
    final catalog = registry.catalog;
    final prodNodeId = '${idPrefix}_prod_${prod.id}';
    final children = <PlanNode>[];
    final placedSysInProd = <String>{};

    for (final bcId in prod.linkedBoundedContextIds) {
      final bc = catalog.boundedContextById(bcId);
      if (bc == null) continue;
      if (filterDomainIds.isNotEmpty &&
          !filterDomainIds.contains(bc.domainId)) {
        continue;
      }
      final domain = catalog.domains
          .where((d) => d.id == bc.domainId)
          .firstOrNull;
      if (domain == null) continue;
      placedBcIds.add(bc.id);
      localBcIds?.add(bc.id);
      placedSysInProd.addAll(bc.systemIds);
      final bcNode = _buildBoundedContextNode(
        registry: registry,
        domain: domain,
        bc: bc,
        idPrefix: prodNodeId,
        depth: depth + 1,
        parentContextLabel: prod.name,
      );
      if (bcNode != null) {
        children.add(bcNode);
      }
    }

    // Applicatifs directement rattachés au produit sans être déjà placés via un BC du produit
    for (final sysId in prod.linkedSystemIds) {
      if (placedSysInProd.contains(sysId)) continue;
      final svc = catalog.serviceById(sysId);
      if (svc == null) continue;
      if (filterDomainIds.isNotEmpty &&
          !filterDomainIds.contains(svc.domainId)) {
        continue;
      }
      final domain = catalog.domains
          .where((d) => d.id == svc.domainId)
          .firstOrNull;
      if (domain == null) continue;
      final appNode = _buildApplicationNode(
        registry: registry,
        domain: domain,
        service: svc,
        parentBc: null,
        idPrefix: prodNodeId,
        depth: depth + 1,
        parentContextLabel: prod.name,
      );
      if (appNode != null) {
        children.add(appNode);
      }
    }

    return PlanNode(
      id: prodNodeId,
      kind: PlanNodeKind.product,
      title: prod.name,
      subtitle: [
        prod.strategicType.label,
        prod.maturity.shortLabel,
        if (prod.productOwner.isNotEmpty) prod.productOwner,
      ].join(' · '),
      code: prod.code,
      description: prod.description,
      depth: depth,
      strategicType: prod.strategicType,
      maturity: prod.maturity,
      ownerTeam: prod.productOwner,
      domainId: prod.linkedDomainIds.firstOrNull,
      productId: prod.id,
      canonicalEntityKey: productKey(prod.id),
      badges: <String>[
        'Produit',
        prod.strategicType.label,
        prod.maturity.shortLabel,
      ],
      designTarget: PlanDesignTarget.contextMap,
      isUnlinked:
          children.isEmpty &&
          prod.linkedBoundedContextIds.isEmpty &&
          prod.linkedSystemIds.isEmpty,
      children: children,
    );
  }

  static PlanNode _buildCapabilityLeafNode({
    required _PlanBuildRegistry registry,
    required DomainCatalog catalog,
    required EnterpriseCapability cap,
    required String idPrefix,
    required int depth,
  }) {
    final nodeId = '${idPrefix}_cap_${cap.id}';
    registry.capNodeIds.putIfAbsent(cap.id, () => nodeId);
    final subs = catalog.enterpriseCapabilities
        .where((c) => c.parentCapabilityId == cap.id)
        .toList();
    return PlanNode(
      id: nodeId,
      kind: PlanNodeKind.capability,
      title: cap.name,
      subtitle: '${cap.strategicType.label} · ${cap.maturity.shortLabel}',
      code: cap.code,
      description: cap.description,
      depth: depth,
      strategicType: cap.strategicType,
      maturity: cap.maturity,
      ownerTeam: cap.ownerTeam,
      domainId: cap.linkedDomainIds.firstOrNull,
      capabilityId: cap.id,
      canonicalEntityKey: capabilityKey(cap.id),
      badges: <String>[cap.strategicType.label, cap.maturity.shortLabel],
      designTarget: PlanDesignTarget.contextMap,
      isUnlinked: subs.isEmpty && cap.linkedBoundedContextIds.isEmpty,
      children: [
        for (final sub in subs)
          PlanNode(
            id: '${idPrefix}_cap_${cap.id}_sub_${sub.id}',
            kind: PlanNodeKind.subCapability,
            title: sub.name,
            subtitle: sub.maturity.shortLabel,
            code: sub.code,
            description: sub.description,
            depth: depth + 1,
            strategicType: sub.strategicType,
            maturity: sub.maturity,
            ownerTeam: sub.ownerTeam,
            capabilityId: sub.id,
            canonicalEntityKey: capabilityKey(sub.id),
            designTarget: PlanDesignTarget.contextMap,
            isUnlinked: sub.linkedBoundedContextIds.isEmpty,
          ),
      ],
    );
  }

  static PlanNode? _buildBoundedContextNode({
    required _PlanBuildRegistry registry,
    required FunctionalDomain domain,
    required BoundedContext bc,
    required String idPrefix,
    required int depth,
    Set<String>? placedServiceIds,
    String? parentContextLabel,
  }) {
    if (registry.deduplicate && !registry.placedCanonicalBcIds.add(bc.id)) {
      return null;
    }
    final catalog = registry.catalog;
    final bcNodeId = '${idPrefix}_bc_${bc.id}';
    registry.bcNodeIds.putIfAbsent(bc.id, () => bcNodeId);

    final bcChildren = <PlanNode>[];
    final linkedServices = <Microservice>[];
    for (final sysId in bc.systemIds) {
      final svc = catalog.serviceById(sysId);
      if (svc != null) {
        linkedServices.add(svc);
        placedServiceIds?.add(svc.id);
      }
    }

    // Applications rattachées au Bounded Context
    for (final svc in linkedServices) {
      final appNode = _buildApplicationNode(
        registry: registry,
        domain: domain,
        service: svc,
        parentBc: bc,
        idPrefix: bcNodeId,
        depth: depth + 1,
        parentContextLabel: bc.name,
      );
      if (appNode != null) {
        bcChildren.add(appNode);
      }
    }

    // Conteneurs C4 rattachés directement à ce BC sans Microservice lié
    final bcC4Containers = catalog.c4Architecture.containers.where(
      (c) =>
          c.boundedContextId == bc.id &&
          (c.linkedMicroserviceId == null ||
              !bc.systemIds.contains(c.linkedMicroserviceId)),
    );
    for (final c4 in bcC4Containers) {
      bcChildren.add(
        _buildC4ContainerNode(
          registry: registry,
          c4: c4,
          idPrefix: bcNodeId,
          depth: depth + 1,
          domainId: domain.id,
          boundedContextId: bc.id,
        ),
      );
    }

    // APIs exposées sans service propriétaire explicite
    for (final api in bc.exposedApis) {
      if (api.ownerServiceId == null ||
          !bc.systemIds.contains(api.ownerServiceId)) {
        final apiNodeId = '${bcNodeId}_api_${api.id}';
        bcChildren.add(
          PlanNode(
            id: apiNodeId,
            kind: PlanNodeKind.serviceApi,
            title: api.name,
            subtitle: '${api.protocol} ${api.endpoint}'.trim(),
            description: api.description,
            depth: depth + 1,
            protocolOrTech: api.protocol,
            domainId: domain.id,
            boundedContextId: bc.id,
            badges: <String>[api.protocol, if (api.isPublic) 'Public'],
            designTarget: PlanDesignTarget.contextMap,
          ),
        );
      }
    }

    // Événements publiés sans service émetteur explicite
    for (final ev in bc.publishedEvents) {
      if (ev.ownerServiceId == null ||
          !bc.systemIds.contains(ev.ownerServiceId)) {
        final evNodeId = '${bcNodeId}_evt_${ev.id}';
        bcChildren.add(
          PlanNode(
            id: evNodeId,
            kind: PlanNodeKind.serviceApi,
            title: ev.name,
            subtitle: ev.channel.isNotEmpty
                ? 'Événement · ${ev.channel}'
                : 'Événement publié',
            description: ev.description,
            depth: depth + 1,
            protocolOrTech: 'Event',
            domainId: domain.id,
            boundedContextId: bc.id,
            attributes: ev.payloadSummary,
            badges: const <String>['Event'],
            designTarget: PlanDesignTarget.contextMap,
          ),
        );
      }
    }

    // Use Cases de la couche applicative correspondant à ce Bounded Context
    final orchestration = domain.useCaseOrchestration;
    if (orchestration != null) {
      final bcNorm = bc.name.trim().toLowerCase();
      final bcCodeNorm = bc.code.trim().toLowerCase();
      for (final uc in orchestration.useCases) {
        final ucBcNorm = uc.boundedContext.trim().toLowerCase();
        if (ucBcNorm.isNotEmpty &&
            (ucBcNorm == bcNorm || ucBcNorm == bcCodeNorm)) {
          registry.placedUseCaseIds.add('${domain.id}::${uc.id}');
          final ucNode = _buildUseCaseNode(
            registry: registry,
            domain: domain,
            uc: uc,
            boundedContextId: bc.id,
            idPrefix: bcNodeId,
            depth: depth + 1,
          );
          bcChildren.add(ucNode);
        }
      }
    }

    final capabilityNames = <String>[
      for (final capId in bc.capabilityIds)
        if (catalog.enterpriseCapabilities
                .where((c) => c.id == capId)
                .firstOrNull
            case final cap?)
          cap.name,
    ];

    final sharedBcContexts = registry.sharedContextsForBc(
      bc.id,
      excluding: parentContextLabel,
    );

    return PlanNode(
      id: bcNodeId,
      kind: PlanNodeKind.boundedContext,
      title: bc.name,
      subtitle: [
        bc.strategicType.label,
        if (bc.ownerTeam.isNotEmpty) bc.ownerTeam,
        if (linkedServices.isNotEmpty) '${linkedServices.length} app.',
      ].join(' · '),
      code: bc.code,
      description: bc.description.isNotEmpty
          ? bc.description
          : bc.ubiquitousLanguageSummary,
      depth: depth,
      strategicType: bc.strategicType,
      ownerTeam: bc.ownerTeam,
      domainId: domain.id,
      boundedContextId: bc.id,
      associatedCapabilityIds: registry.capIdsForBc(bc.id),
      associatedProductIds: registry.prodIdsForBc(bc.id),
      associatedBusinessFunctionIds: registry.fnIdsForBc(bc.id),
      canonicalEntityKey: boundedContextKey(bc.id),
      sharedInContexts: registry.deduplicate ? sharedBcContexts : const [],
      badges: <String>[
        bc.strategicType.label,
        if (bc.exposedApis.isNotEmpty) '${bc.exposedApis.length} API',
        if (bc.publishedEvents.isNotEmpty) '${bc.publishedEvents.length} Evt',
        if (registry.deduplicate && sharedBcContexts.isNotEmpty)
          'Partagé · ${sharedBcContexts.length + 1} ctx',
      ],
      attributes: capabilityNames.isEmpty
          ? const <String>[]
          : <String>[for (final name in capabilityNames) 'Capability : $name'],
      designTarget: PlanDesignTarget.contextMap,
      isUnlinked: bc.systemIds.isEmpty,
      children: bcChildren,
    );
  }

  static PlanNode? _buildApplicationNode({
    required _PlanBuildRegistry registry,
    required FunctionalDomain domain,
    required Microservice service,
    required BoundedContext? parentBc,
    required String idPrefix,
    required int depth,
    String? parentContextLabel,
    List<String> extraContextLabels = const <String>[],
  }) {
    if (registry.deduplicate &&
        !registry.placedCanonicalServiceIds.add(service.id)) {
      return null;
    }
    final appNodeId = '${idPrefix}_app_${service.id}';
    registry.serviceNodeIds.putIfAbsent(service.id, () => appNodeId);

    // Conteneur C4 éventuellement lié à cet applicatif
    final linkedC4 = registry.catalog.c4Architecture.containers
        .where((c) => c.linkedMicroserviceId == service.id)
        .firstOrNull;
    if (linkedC4 != null) {
      registry.placedC4ContainerIds.add(linkedC4.id);
      registry.c4NodeIds.putIfAbsent(linkedC4.id, () => appNodeId);
    }

    final appChildren = <PlanNode>[];

    // 1. Capabilities système portées par cet applicatif
    for (final cap in service.capabilities) {
      appChildren.add(
        PlanNode(
          id: '${appNodeId}_scap_${cap.id}',
          kind: PlanNodeKind.subCapability,
          title: cap.name,
          subtitle: '${cap.strategicType.label} · ${cap.maturity.shortLabel}',
          code: cap.code,
          description: cap.description,
          depth: depth + 1,
          strategicType: cap.strategicType,
          maturity: cap.maturity,
          ownerTeam: cap.owner,
          domainId: domain.id,
          boundedContextId: parentBc?.id,
          serviceId: service.id,
          badges: <String>[
            'Cap. App',
            if (cap.subCapabilities.isNotEmpty)
              '${cap.subCapabilities.length} sous-cap.',
          ],
          attributes: [
            for (final sub in cap.subCapabilities) sub.name,
          ],
          designTarget: PlanDesignTarget.systemsServices,
        ),
      );
    }

    // 2. APIs exposées & événements publiés du BC appartenant à ce service
    if (parentBc != null) {
      for (final api in parentBc.exposedApis) {
        if (api.ownerServiceId == service.id) {
          appChildren.add(
            PlanNode(
              id: '${appNodeId}_api_${api.id}',
              kind: PlanNodeKind.serviceApi,
              title: api.name,
              subtitle: '${api.protocol} ${api.endpoint}'.trim(),
              description: api.description,
              depth: depth + 1,
              protocolOrTech: api.protocol,
              domainId: domain.id,
              boundedContextId: parentBc.id,
              serviceId: service.id,
              badges: <String>[api.protocol, if (api.isPublic) 'Public'],
              designTarget: PlanDesignTarget.contextMap,
            ),
          );
        }
      }
      for (final ev in parentBc.publishedEvents) {
        if (ev.ownerServiceId == service.id) {
          appChildren.add(
            PlanNode(
              id: '${appNodeId}_evt_${ev.id}',
              kind: PlanNodeKind.serviceApi,
              title: ev.name,
              subtitle: ev.channel.isNotEmpty
                  ? 'Événement · ${ev.channel}'
                  : 'Événement publié',
              description: ev.description,
              depth: depth + 1,
              protocolOrTech: 'Event',
              domainId: domain.id,
              boundedContextId: parentBc.id,
              serviceId: service.id,
              attributes: ev.payloadSummary,
              badges: const <String>['Event'],
              designTarget: PlanDesignTarget.contextMap,
            ),
          );
        }
      }
    }

    // 3. Points d'entrée entrants rattachés à ce service
    final inbound = domain.inboundEndpoints;
    if (inbound != null) {
      for (final ep in inbound.endpoints) {
        final details = inbound.detailsFor(ep.id);
        if (details.serviceId == service.id) {
          registry.placedInboundIds.add('${domain.id}::${ep.id}');
          appChildren.add(
            _buildInboundNode(
              domain: domain,
              endpoint: ep,
              details: details,
              idPrefix: appNodeId,
              depth: depth + 1,
              boundedContextId: parentBc?.id,
              serviceId: service.id,
            ),
          );
        }
      }
    }

    // 4. Appels sortants ACL rattachés à ce service
    final outbound = domain.outboundMappings;
    if (outbound != null) {
      for (final call in outbound.calls) {
        final details = outbound.detailsFor(call.id);
        if (details.serviceId == service.id) {
          registry.placedOutboundIds.add('${domain.id}::${call.id}');
          appChildren.add(
            _buildOutboundNode(
              domain: domain,
              callNode: call,
              details: details,
              idPrefix: appNodeId,
              depth: depth + 1,
              boundedContextId: parentBc?.id,
              serviceId: service.id,
            ),
          );
        }
      }
    }

    // 5. Modèles, Agrégats & Entités rattachés à ce service
    final contracts = domain.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          final details = contracts.details[entry.id];
          if (details?.serviceId == service.id) {
            registry.placedContractIds.add('${domain.id}::${entry.id}');
            appChildren.add(
              _buildContractNode(
                registry: registry,
                domain: domain,
                contracts: contracts,
                groupName: group.name,
                entry: entry,
                idPrefix: appNodeId,
                depth: depth + 1,
                boundedContextId: parentBc?.id,
                serviceId: service.id,
              ),
            );
          }
        }
      }
    }

    // 6. Composants UI & écrans pour les applications Front (Web / Mobile)
    final frontend = domain.frontendDesign;
    if (frontend != null && service.kind.isFrontend) {
      appChildren.addAll(
        _buildFrontendNodes(
          frontend: frontend,
          domainId: domain.id,
          boundedContextId: parentBc?.id,
          serviceId: service.id,
          idPrefix: appNodeId,
          depth: depth + 1,
        ),
      );
    }

    // 7. Composants C4 Niveau 3 rattachés au conteneur C4 lié à cet applicatif
    if (linkedC4 != null) {
      appChildren.addAll(
        _buildC4ComponentNodes(
          registry: registry,
          containerId: linkedC4.id,
          idPrefix: appNodeId,
          depth: depth + 1,
          domainId: domain.id,
          boundedContextId: parentBc?.id,
          serviceId: service.id,
        ),
      );
    }

    final tech = linkedC4?.technology.trim().isNotEmpty == true
        ? linkedC4!.technology.trim()
        : (service.vendor.trim().isNotEmpty
              ? service.vendor.trim()
              : service.kind.shortLabel);

    final sharedAppContexts = extraContextLabels.isNotEmpty
        ? extraContextLabels
        : registry.sharedContextsForService(
            service.id,
            excluding: parentContextLabel,
          );

    return PlanNode(
      id: appNodeId,
      kind: PlanNodeKind.application,
      title: service.name,
      subtitle: '${service.kind.shortLabel}${tech != service.kind.shortLabel ? ' · $tech' : ''}',
      code: service.serviceCode,
      description: service.description.isNotEmpty
          ? service.description
          : (linkedC4?.description ?? ''),
      depth: depth,
      strategicType: extraContextLabels.isNotEmpty
          ? parentBc?.strategicType
          : null,
      ownerTeam: extraContextLabels.isNotEmpty
          ? (parentBc?.ownerTeam ?? '')
          : '',
      protocolOrTech: tech,
      systemKind: service.kind,
      c4ContainerKind: linkedC4?.kind,
      domainId: domain.id,
      boundedContextId: parentBc?.id,
      serviceId: service.id,
      associatedBoundedContextIds: registry.bcIdsForService(service.id),
      associatedCapabilityIds: registry.capIdsForService(service.id),
      associatedProductIds: registry.prodIdsForService(service.id),
      associatedBusinessFunctionIds: registry.fnIdsForService(service.id),
      canonicalEntityKey: serviceKey(service.id),
      sharedInContexts: registry.deduplicate ? sharedAppContexts : const [],
      badges: <String>[
        service.kind.shortLabel,
        if (linkedC4 != null) 'C4',
        if (service.vendor.isNotEmpty) service.vendor,
        if (extraContextLabels.isNotEmpty)
          extraContextLabels.first
        else if (registry.deduplicate && sharedAppContexts.isNotEmpty)
          'Partagé · ${sharedAppContexts.length + 1} ctx',
      ],
      designTarget: PlanDesignTarget.systemsServices,
      isUnlinked: parentBc == null && !service.kind.isExternal,
      children: appChildren,
    );
  }

  static PlanNode _buildC4ContainerNode({
    required _PlanBuildRegistry registry,
    required C4ContainerNode c4,
    required String idPrefix,
    required int depth,
    String? domainId,
    String? boundedContextId,
  }) {
    final nodeId = '${idPrefix}_c4_${c4.id}';
    registry.placedC4ContainerIds.add(c4.id);
    registry.c4NodeIds.putIfAbsent(c4.id, () => nodeId);
    final compChildren = _buildC4ComponentNodes(
      registry: registry,
      containerId: c4.id,
      idPrefix: nodeId,
      depth: depth + 1,
      domainId: domainId,
      boundedContextId: boundedContextId,
    );
    return PlanNode(
      id: nodeId,
      kind: PlanNodeKind.application,
      title: c4.name,
      subtitle: c4.technology.isNotEmpty
          ? '${c4.kind.shortLabel} · ${c4.technology}'
          : c4.kind.shortLabel,
      description: c4.description,
      depth: depth,
      protocolOrTech: c4.technology,
      c4ContainerKind: c4.kind,
      domainId: domainId,
      boundedContextId: boundedContextId,
      canonicalEntityKey: c4ContainerKey(c4.id),
      badges: <String>[c4.kind.shortLabel, 'C4'],
      designTarget: PlanDesignTarget.contextMap,
      isUnlinked:
          (c4.boundedContextId == null || c4.boundedContextId!.isEmpty) &&
          !c4.kind.isExternal,
      children: compChildren,
    );
  }

  static List<PlanNode> _buildC4ComponentNodes({
    required _PlanBuildRegistry registry,
    required String containerId,
    required String idPrefix,
    required int depth,
    String? domainId,
    String? boundedContextId,
    String? serviceId,
  }) {
    final components = registry.catalog.c4Architecture.components
        .where((c) => c.containerId == containerId)
        .toList();
    return [
      for (final comp in components)
        () {
          final compNodeId = '${idPrefix}_c4comp_${comp.id}';
          registry.c4ComponentNodeIds.putIfAbsent(comp.id, () => compNodeId);
          return PlanNode(
            id: compNodeId,
            kind: PlanNodeKind.c4Component,
            title: comp.name,
            subtitle: comp.technology.isNotEmpty
                ? '${comp.kind.shortLabel} · ${comp.technology}'
                : comp.kind.label,
            description: comp.description,
            depth: depth,
            protocolOrTech: comp.technology,
            domainId: domainId,
            boundedContextId: boundedContextId,
            serviceId: serviceId,
            badges: <String>[comp.kind.shortLabel, 'C4 L3'],
            attributes: comp.responsibilities,
            designTarget: PlanDesignTarget.contextMap,
          );
        }(),
    ];
  }

  static List<PlanNode> _buildDomainGlobalArtifacts({
    required _PlanBuildRegistry registry,
    required FunctionalDomain domain,
    required String idPrefix,
    required int baseDepth,
  }) {
    final out = <PlanNode>[];

    // Endpoints entrants non rattachés à un service spécifique
    final inbound = domain.inboundEndpoints;
    if (inbound != null) {
      for (final ep in inbound.endpoints) {
        if (registry.placedInboundIds.contains('${domain.id}::${ep.id}')) {
          continue;
        }
        out.add(
          _buildInboundNode(
            domain: domain,
            endpoint: ep,
            details: inbound.detailsFor(ep.id),
            idPrefix: idPrefix,
            depth: baseDepth,
          ),
        );
      }
    }

    // Appels sortants non rattachés à un service spécifique
    final outbound = domain.outboundMappings;
    if (outbound != null) {
      for (final call in outbound.calls) {
        if (registry.placedOutboundIds.contains('${domain.id}::${call.id}')) {
          continue;
        }
        out.add(
          _buildOutboundNode(
            domain: domain,
            callNode: call,
            details: outbound.detailsFor(call.id),
            idPrefix: idPrefix,
            depth: baseDepth,
          ),
        );
      }
    }

    // Use cases non rattachés à un BC
    final orchestration = domain.useCaseOrchestration;
    if (orchestration != null) {
      for (final uc in orchestration.useCases) {
        if (registry.placedUseCaseIds.contains('${domain.id}::${uc.id}')) {
          continue;
        }
        out.add(
          _buildUseCaseNode(
            registry: registry,
            domain: domain,
            uc: uc,
            idPrefix: idPrefix,
            depth: baseDepth,
          ),
        );
      }
    }

    // Modèles / Agrégats / Entités partagés sur le domaine
    final contracts = domain.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          if (registry.placedContractIds.contains('${domain.id}::${entry.id}')) {
            continue;
          }
          out.add(
            _buildContractNode(
              registry: registry,
              domain: domain,
              contracts: contracts,
              groupName: group.name,
              entry: entry,
              idPrefix: idPrefix,
              depth: baseDepth,
            ),
          );
        }
      }
    }

    // Value Objects propres au domaine
    for (final vo in domain.valueObjects) {
      out.add(
        _buildValueObjectNode(
          vo: vo,
          idPrefix: idPrefix,
          depth: baseDepth,
          domainId: domain.id,
        ),
      );
    }

    return out;
  }

  static PlanNode _buildInboundNode({
    required FunctionalDomain domain,
    required JsonNode endpoint,
    required EndpointDetails details,
    required String idPrefix,
    required int depth,
    String? boundedContextId,
    String? serviceId,
  }) {
    final isAsync = DomainInboundEndpoints.isAsyncEndpoint(endpoint);
    final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(endpoint);
    final proto = isAsync
        ? (details.asyncProtocol.isNotEmpty ? details.asyncProtocol : 'AsyncAPI')
        : (isGraphQl ? 'GraphQL' : 'REST');
    return PlanNode(
      id: '${idPrefix}_in_${endpoint.id}',
      kind: PlanNodeKind.serviceApi,
      title: details.title.isNotEmpty ? details.title : endpoint.name,
      subtitle: '$proto · ${endpoint.name}',
      code: details.operationId,
      description: details.description,
      depth: depth,
      protocolOrTech: proto,
      domainId: domain.id,
      boundedContextId: boundedContextId,
      serviceId: serviceId,
      badges: <String>[
        'Entrant',
        proto,
        if (details.deprecated) 'Déprécié',
      ],
      designTarget: PlanDesignTarget.inboundEntryPoints,
    );
  }

  static PlanNode _buildOutboundNode({
    required FunctionalDomain domain,
    required JsonNode callNode,
    required OutboundCallDetails details,
    required String idPrefix,
    required int depth,
    String? boundedContextId,
    String? serviceId,
  }) {
    final isAsync = DomainOutboundMappings.isAsyncCall(callNode);
    final isGraphQl = DomainOutboundMappings.isGraphQlCall(callNode);
    final proto = isAsync
        ? (details.asyncProtocol.isNotEmpty ? details.asyncProtocol : 'Async')
        : (isGraphQl ? 'GraphQL' : 'Outbound');
    return PlanNode(
      id: '${idPrefix}_out_${callNode.id}',
      kind: PlanNodeKind.serviceApi,
      title: details.title.isNotEmpty ? details.title : callNode.name,
      subtitle: details.outboundPortName.isNotEmpty
          ? 'Port ${details.outboundPortName}'
          : callNode.name,
      code: details.operationId,
      description: details.description,
      depth: depth,
      protocolOrTech: proto,
      domainId: domain.id,
      boundedContextId: boundedContextId,
      serviceId: serviceId,
      badges: <String>[
        'Sortant ACL',
        if (details.totalMappingsCount > 0)
          '${details.totalMappingsCount} map.',
      ],
      designTarget: PlanDesignTarget.outboundMapping,
    );
  }

  static PlanNode _buildUseCaseNode({
    required _PlanBuildRegistry registry,
    required FunctionalDomain domain,
    required ApplicationUseCaseSpec uc,
    required String idPrefix,
    required int depth,
    String? boundedContextId,
  }) {
    final nodeId = '${idPrefix}_uc_${uc.id}';
    registry.useCaseNodeIds['${domain.id}::${uc.id}'] = nodeId;
    return PlanNode(
      id: nodeId,
      kind: PlanNodeKind.useCase,
      title: uc.title.isNotEmpty ? uc.title : uc.name,
      subtitle:
          '${uc.cqrsType.label}'
          '${uc.targetAggregate.isNotEmpty ? ' → ${uc.targetAggregate}' : ''}',
      code: uc.code,
      description: uc.businessGoal,
      depth: depth,
      domainId: domain.id,
      boundedContextId: boundedContextId,
      badges: <String>[
        uc.cqrsType.label,
        if (uc.emittedEvents.isNotEmpty) '${uc.emittedEvents.length} evt',
      ],
      attributes: <String>[
        if (uc.inboundPort.isNotEmpty) 'Entrée : ${uc.inboundPort}',
        if (uc.targetAggregate.isNotEmpty) 'Agrégat : ${uc.targetAggregate}',
        ...uc.emittedEvents.take(4).map((e) => 'Événement : $e'),
      ],
      designTarget: PlanDesignTarget.useCaseOrchestration,
    );
  }

  static PlanNode _buildContractNode({
    required _PlanBuildRegistry registry,
    required FunctionalDomain domain,
    required DomainContracts contracts,
    required String groupName,
    required JsonNode entry,
    required String idPrefix,
    required int depth,
    String? boundedContextId,
    String? serviceId,
  }) {
    final obj = contracts.objectFor(entry);
    final layer = contracts.domainLayerFor(entry);
    final isAggregate =
        groupName == 'models' &&
        (obj.aggregateRoot ||
            layer.persistencePolicy.aggregateBoundary.trim().isNotEmpty);

    final nodeId = '${idPrefix}_mod_${entry.id}';
    registry.contractNodeIds['${domain.id}::${entry.name.toLowerCase()}'] =
        nodeId;
    registry.contractNodeIds[obj.technicalName.toLowerCase()] = nodeId;
    registry.contractNodeIds[obj.name.toLowerCase()] = nodeId;

    final attrPreview = <String>[
      for (final attr in obj.attributes.take(6))
        '${attr.name}: ${attr.type.dslKeyword}${attr.isArray ? '[]' : ''}',
      for (final inv in layer.invariants.take(2)) 'Invariant : ${inv.title}',
    ];

    return PlanNode(
      id: nodeId,
      kind: isAggregate ? PlanNodeKind.aggregate : PlanNodeKind.entity,
      title: obj.name,
      subtitle: isAggregate
          ? 'Agrégat racine · ${obj.attributes.length} attr.'
          : '$groupName · ${obj.attributes.length} attr.',
      code: obj.technicalName,
      description: obj.description.isNotEmpty
          ? obj.description
          : layer.persistencePolicy.aggregateBoundary,
      depth: depth,
      domainId: domain.id,
      boundedContextId: boundedContextId,
      serviceId: serviceId,
      badges: <String>[
        if (isAggregate) 'Agrégat' else groupName,
        if (layer.invariants.isNotEmpty) '${layer.invariants.length} inv.',
        if (layer.domainEvents.isNotEmpty)
          '${layer.domainEvents.length} evt',
      ],
      attributes: attrPreview,
      designTarget: PlanDesignTarget.modelsContracts,
    );
  }

  static PlanNode _buildValueObjectNode({
    required ValueObjectSpec vo,
    required String idPrefix,
    required int depth,
    String? domainId,
  }) {
    return PlanNode(
      id: '${idPrefix}_vo_${vo.id}',
      kind: PlanNodeKind.valueObject,
      title: vo.name,
      subtitle: 'Value Object · ${vo.technicalName}',
      code: vo.technicalName,
      description: vo.description,
      depth: depth,
      domainId: domainId,
      badges: <String>[
        'VO',
        if (vo.fields.isNotEmpty) '${vo.fields.length} champ(s)',
      ],
      attributes: [
        for (final field in vo.fields.take(5))
          '${field.name}: ${field.type.dslKeyword}',
      ],
      designTarget: PlanDesignTarget.valueObjects,
    );
  }

  static List<PlanNode> _buildFrontendNodes({
    required FrontendDesignSpec frontend,
    required String domainId,
    required String? boundedContextId,
    required String serviceId,
    required String idPrefix,
    required int depth,
  }) {
    final out = <PlanNode>[];
    for (final screen in frontend.screens) {
      out.add(
        PlanNode(
          id: '${idPrefix}_scr_${screen.id}',
          kind: PlanNodeKind.uiComponent,
          title: screen.name,
          subtitle: screen.routePath.isNotEmpty
              ? 'Écran · ${screen.routePath}'
              : 'Écran UI',
          code: screen.code,
          description: screen.responsiveNotes,
          depth: depth,
          domainId: domainId,
          boundedContextId: boundedContextId,
          serviceId: serviceId,
          badges: <String>[
            'Écran',
            if (screen.formFields.isNotEmpty)
              '${screen.formFields.length} champ(s)',
          ],
          attributes: [
            for (final slot in screen.slots.take(4)) slot.title,
          ],
          designTarget: PlanDesignTarget.frontDesignSystem,
        ),
      );
    }
    for (final comp in frontend.components) {
      out.add(
        PlanNode(
          id: '${idPrefix}_uicomp_${comp.id}',
          kind: PlanNodeKind.uiComponent,
          title: comp.name,
          subtitle: 'Composant UI · ${comp.technicalName}',
          code: comp.technicalName,
          description: comp.description,
          depth: depth,
          domainId: domainId,
          boundedContextId: boundedContextId,
          serviceId: serviceId,
          badges: <String>[
            'UI',
            if (comp.props.isNotEmpty) '${comp.props.length} props',
          ],
          attributes: [
            for (final prop in comp.props.take(4))
              '${prop.name}: ${prop.type}',
          ],
          designTarget: PlanDesignTarget.frontDesignSystem,
        ),
      );
    }
    return out;
  }

  /// Répartit les liens entre applications dupliquées : chaque capability qui
  /// contient les deux extrémités montre le lien chez elle. Si aucune ne les
  /// réunit, un seul lien relie leurs premiers exemplaires.
  static List<PlanEdge> _spreadOverDuplicates(
    List<PlanEdge> edges,
    _PlanBuildRegistry registry,
  ) {
    if (registry.appCopies.isEmpty) return edges;
    final out = <PlanEdge>[];
    for (final edge in edges) {
      final src = registry.appCopies[edge.sourceNodeId];
      final dst = registry.appCopies[edge.targetNodeId];
      final shared = <String>[
        if (src != null && dst != null)
          for (final group in src.keys)
            if (dst.containsKey(group)) group,
      ];
      if (shared.isEmpty) {
        out.add(edge);
        continue;
      }
      for (final (k, group) in shared.indexed) {
        out.add(
          PlanEdge(
            id: k == 0 ? edge.id : '${edge.id}@$group',
            sourceNodeId: src![group]!,
            targetNodeId: dst![group]!,
            kind: edge.kind,
            label: edge.label,
            protocol: edge.protocol,
            relationType: edge.relationType,
            dependencyMode: edge.dependencyMode,
            isAsync: edge.isAsync,
            isSymmetric: edge.isSymmetric,
            criticality: edge.criticality,
            description: edge.description,
          ),
        );
      }
    }
    return out;
  }

  static List<PlanEdge> _buildEdges(
    _PlanBuildRegistry registry, {
    required PlanGroupingMode groupingMode,
  }) {
    final catalog = registry.catalog;
    final edges = <PlanEdge>[];
    // Vues sans boîtes de Bounded Context : leurs liens portent sur les apps
    final linksApps =
        groupingMode == PlanGroupingMode.byApplication ||
        groupingMode == PlanGroupingMode.byCapabilityApps;

    String? primaryServiceNodeForBc(String? bcId) {
      if (bcId == null || bcId.isEmpty) return null;
      final bc = catalog.boundedContextById(bcId);
      if (bc == null) return null;
      // Préférer un service backend/API non-front comme représentant principal du BC
      String? fallback;
      for (final sysId in bc.systemIds) {
        final nodeId = registry.serviceNodeIds[sysId];
        if (nodeId == null) continue;
        fallback ??= nodeId;
        final svc = catalog.serviceById(sysId);
        if (svc != null && !svc.kind.isFrontend) return nodeId;
      }
      if (fallback != null) return fallback;
      for (final c4 in catalog.c4Architecture.containers) {
        if (c4.boundedContextId == bcId &&
            registry.c4NodeIds.containsKey(c4.id)) {
          return registry.c4NodeIds[c4.id];
        }
      }
      return null;
    }

    final directAppPairs = <String>{};

    for (final dep in catalog.contextDependencies) {
      final src =
          (dep.sourceServiceId != null
              ? registry.serviceNodeIds[dep.sourceServiceId]
              : null) ??
          registry.bcNodeIds[dep.sourceContextId] ??
          (linksApps
              ? primaryServiceNodeForBc(dep.sourceContextId)
              : null);
      final dst =
          (dep.targetSystemId != null
              ? registry.serviceNodeIds[dep.targetSystemId]
              : null) ??
          (dep.targetContextId != null
              ? registry.bcNodeIds[dep.targetContextId]
              : null) ??
          (linksApps
              ? primaryServiceNodeForBc(dep.targetContextId)
              : null);
      if (src == null || dst == null || src == dst) continue;
      directAppPairs.add('$src->$dst');
      edges.add(
        PlanEdge(
          id: 'edge_dep_${dep.id}',
          sourceNodeId: src,
          targetNodeId: dst,
          kind: PlanEdgeKind.dependency,
          label: dep.contractOrEvent.isNotEmpty
              ? dep.contractOrEvent
              : dep.mode.shortLabel,
          protocol: dep.protocol,
          dependencyMode: dep.mode,
          isAsync: dep.mode == ContextDependencyMode.asyncEvent,
          criticality: dep.criticality,
          description: dep.description,
        ),
      );
    }

    for (final rel in catalog.contextMapRelations) {
      final src =
          registry.bcNodeIds[rel.upstreamContextId] ??
          (linksApps
              ? primaryServiceNodeForBc(rel.upstreamContextId)
              : null);
      final dst =
          registry.bcNodeIds[rel.downstreamContextId] ??
          (linksApps
              ? primaryServiceNodeForBc(rel.downstreamContextId)
              : null);
      if (src == null || dst == null || src == dst) continue;
      if (linksApps &&
          directAppPairs.contains('$src->$dst')) {
        continue;
      }
      edges.add(
        PlanEdge(
          id: 'edge_ddd_${rel.id}',
          sourceNodeId: src,
          targetNodeId: dst,
          kind: PlanEdgeKind.dddRelation,
          label: '${rel.relationType.shortCode} · ${rel.dependencyMode.shortLabel}',
          protocol: rel.protocol,
          relationType: rel.relationType,
          dependencyMode: rel.dependencyMode,
          isAsync: rel.dependencyMode == ContextDependencyMode.asyncEvent,
          isSymmetric: rel.relationType.isSymmetric,
          criticality: rel.criticality,
          description: rel.description,
        ),
      );
    }

    for (final rel in catalog.c4Architecture.relations) {
      final src =
          registry.actorNodeIds[rel.sourceId] ??
          registry.c4NodeIds[rel.sourceId] ??
          registry.c4ComponentNodeIds[rel.sourceId] ??
          registry.bcNodeIds[rel.sourceId] ??
          (linksApps
              ? primaryServiceNodeForBc(rel.sourceId)
              : null);
      final dst =
          registry.actorNodeIds[rel.targetId] ??
          registry.c4NodeIds[rel.targetId] ??
          registry.c4ComponentNodeIds[rel.targetId] ??
          registry.bcNodeIds[rel.targetId] ??
          (linksApps
              ? primaryServiceNodeForBc(rel.targetId)
              : null);
      if (src == null || dst == null || src == dst) continue;
      edges.add(
        PlanEdge(
          id: 'edge_c4_${rel.id}',
          sourceNodeId: src,
          targetNodeId: dst,
          kind: PlanEdgeKind.c4Flow,
          label: rel.label,
          protocol: rel.technology,
          dependencyMode: rel.isAsync
              ? ContextDependencyMode.asyncEvent
              : ContextDependencyMode.syncApi,
          isAsync: rel.isAsync,
        ),
      );
    }

    // L'application est déjà dessinée dans les capabilities qu'elle réalise
    if (groupingMode == PlanGroupingMode.byCapabilityApps) return edges;

    // Liaisons ArchiMate « Realization » : Application Component / Function → Business Capability
    final emittedRealizations = <String>{};
    for (final cap in catalog.enterpriseCapabilities) {
      final capNodeId = registry.capNodeIds[cap.id];
      if (capNodeId == null) continue;
      for (final sysCapId in cap.linkedSystemCapabilityIds) {
        final match = catalog.systemCapabilityById(sysCapId);
        if (match == null) continue;
        final svcNodeId = registry.serviceNodeIds[match.service.id];
        if (svcNodeId == null || svcNodeId == capNodeId) continue;
        final dedupeKey = '$svcNodeId->$capNodeId';
        if (!emittedRealizations.add(dedupeKey)) continue;
        edges.add(
          PlanEdge(
            id: 'edge_real_${match.service.id}_${cap.id}',
            sourceNodeId: svcNodeId,
            targetNodeId: capNodeId,
            kind: PlanEdgeKind.realization,
            label: 'Réalise · ${match.capability.name}',
            protocol: 'ArchiMate Realization',
            isAsync: true,
            description:
                'La fonction applicative « ${match.capability.name} » (${match.service.name}) réalise la Business Capability « ${cap.name} ».',
          ),
        );
      }
    }

    return edges;
  }

  static List<PlanFlowOverlay> _buildFlows(_PlanBuildRegistry registry) {
    final catalog = registry.catalog;
    final flows = <PlanFlowOverlay>[];

    // 0. Value Streams d'entreprise
    for (final vs in catalog.valueStreams) {
      final steps = <PlanFlowStep>[];
      for (final step in vs.steps) {
        final nodeId =
            (step.boundedContextId != null
                ? registry.bcNodeIds[step.boundedContextId]
                : null) ??
            (step.capabilityId != null
                ? registry.capNodeIds[step.capabilityId]
                : null);
        if (nodeId != null) {
          steps.add(
            PlanFlowStep(
              stepNumber: steps.length + 1,
              nodeId: nodeId,
              label: step.name,
              detail: step.outcome.isNotEmpty ? step.outcome : step.description,
            ),
          );
        }
      }
      if (steps.isEmpty) {
        for (final bcId in vs.linkedBoundedContextIds) {
          final nodeId = registry.bcNodeIds[bcId];
          if (nodeId == null) continue;
          final bc = catalog.boundedContextById(bcId);
          steps.add(
            PlanFlowStep(
              stepNumber: steps.length + 1,
              nodeId: nodeId,
              label: bc?.name ?? bcId,
              detail: 'Bounded Context traversé',
            ),
          );
        }
      }
      if (steps.isNotEmpty) {
        flows.add(
          PlanFlowOverlay(
            id: 'flow_vs_${vs.id}',
            title: vs.name,
            kindLabel: 'Value Stream',
            description: vs.description.isNotEmpty
                ? vs.description
                : vs.customerSegment,
            steps: steps,
          ),
        );
      }
    }

    // 0b. Processus métier
    for (final proc in catalog.businessProcesses) {
      final steps = <PlanFlowStep>[];
      for (final step in proc.steps) {
        final nodeId =
            (step.serviceId != null
                ? registry.serviceNodeIds[step.serviceId]
                : null) ??
            (step.boundedContextId != null
                ? registry.bcNodeIds[step.boundedContextId]
                : null);
        if (nodeId != null) {
          steps.add(
            PlanFlowStep(
              stepNumber: steps.length + 1,
              nodeId: nodeId,
              label: step.name,
              detail: [
                if (step.actorOrRole.isNotEmpty) step.actorOrRole,
                if (step.eventOrOutput.isNotEmpty) step.eventOrOutput,
              ].join(' · '),
            ),
          );
        }
      }
      if (steps.isEmpty) {
        for (final bcId in proc.linkedBoundedContextIds) {
          final nodeId = registry.bcNodeIds[bcId];
          if (nodeId == null) continue;
          final bc = catalog.boundedContextById(bcId);
          steps.add(
            PlanFlowStep(
              stepNumber: steps.length + 1,
              nodeId: nodeId,
              label: bc?.name ?? bcId,
              detail: 'Bounded Context impliqué',
            ),
          );
        }
      }
      if (steps.isNotEmpty) {
        flows.add(
          PlanFlowOverlay(
            id: 'flow_proc_${proc.id}',
            title: proc.name,
            kindLabel: 'Processus',
            description: proc.description.isNotEmpty
                ? proc.description
                : proc.trigger,
            steps: steps,
          ),
        );
      }
    }

    for (final domain in catalog.domains) {
      final orch = domain.useCaseOrchestration;
      if (orch == null) continue;

      // 1. Sagas transverses
      for (final saga in orch.sagas) {
        final steps = <PlanFlowStep>[];
        for (var i = 0; i < saga.boundedContexts.length; i++) {
          final bcName = saga.boundedContexts[i].trim().toLowerCase();
          final matchedBc = catalog.boundedContexts
              .where(
                (bc) =>
                    bc.name.trim().toLowerCase() == bcName ||
                    bc.code.trim().toLowerCase() == bcName,
              )
              .firstOrNull;
          final nodeId = matchedBc != null
              ? registry.bcNodeIds[matchedBc.id]
              : null;
          if (nodeId != null) {
            final row = i < saga.compensationMatrix.length
                ? saga.compensationMatrix[i]
                : null;
            steps.add(
              PlanFlowStep(
                stepNumber: steps.length + 1,
                nodeId: nodeId,
                label: row?.step.isNotEmpty == true
                    ? row!.step
                    : saga.boundedContexts[i],
                detail: row?.nominalAction ?? '',
              ),
            );
          }
        }
        if (steps.isNotEmpty) {
          flows.add(
            PlanFlowOverlay(
              id: 'flow_saga_${domain.id}_${saga.id}',
              title: saga.title.isNotEmpty ? saga.title : saga.name,
              kindLabel: 'Saga',
              domainId: domain.id,
              description:
                  '${saga.coordinationMode.label}'
                  '${saga.triggerEventOrCommand.isNotEmpty ? ' · Déclencheur : ${saga.triggerEventOrCommand}' : ''}',
              steps: steps,
            ),
          );
        }
      }

      // 2. Use Cases applicatifs
      for (final uc in orch.useCases) {
        final steps = <PlanFlowStep>[];
        final ucNodeId = registry.useCaseNodeIds['${domain.id}::${uc.id}'];
        if (ucNodeId != null) {
          steps.add(
            PlanFlowStep(
              stepNumber: 1,
              nodeId: ucNodeId,
              label: uc.title.isNotEmpty ? uc.title : uc.name,
              detail: uc.cqrsType.label,
            ),
          );
        }
        final aggNorm = uc.targetAggregate.trim().toLowerCase();
        if (aggNorm.isNotEmpty) {
          final aggNodeId =
              registry.contractNodeIds['${domain.id}::$aggNorm'] ??
              registry.contractNodeIds[aggNorm];
          if (aggNodeId != null && aggNodeId != ucNodeId) {
            steps.add(
              PlanFlowStep(
                stepNumber: steps.length + 1,
                nodeId: aggNodeId,
                label: uc.targetAggregate,
                detail: 'Agrégat cible',
              ),
            );
          }
        }
        if (steps.isNotEmpty) {
          flows.add(
            PlanFlowOverlay(
              id: 'flow_uc_${domain.id}_${uc.id}',
              title: uc.title.isNotEmpty ? uc.title : uc.name,
              kindLabel: uc.cqrsType.label,
              domainId: domain.id,
              description: uc.businessGoal,
              steps: steps,
            ),
          );
        }
      }
    }

    return flows;
  }

  static List<PlanEdge> _filterEdges(
    List<PlanEdge> edges,
    ArchitecturePlanFilter filter, {
    Map<String, String> parentOf = const <String, String>{},
  }) {
    if (!filter.hasEdgeFilter) return edges;
    return edges.where((edge) {
      if (filter.edgeKinds.isNotEmpty) {
        final inSet = filter.edgeKinds.contains(edge.kind);
        if (filter.excludeEdgeKinds ? inSet : !inSet) {
          return false;
        }
      }
      if (filter.relationTypes.isNotEmpty &&
          (edge.relationType == null ||
              !filter.relationTypes.contains(edge.relationType))) {
        return false;
      }
      if (filter.dependencyModes.isNotEmpty &&
          (edge.dependencyMode == null ||
              !filter.dependencyModes.contains(edge.dependencyMode))) {
        return false;
      }
      if (filter.criticalities.isNotEmpty &&
          (edge.kind == PlanEdgeKind.c4Flow ||
              edge.kind == PlanEdgeKind.realization ||
              !filter.criticalities.contains(edge.criticality))) {
        return false;
      }
      if (filter.interContainerEdgesOnly) {
        final srcParent = parentOf[edge.sourceNodeId];
        final dstParent = parentOf[edge.targetNodeId];
        if (srcParent != null &&
            srcParent == dstParent &&
            srcParent != enterpriseRootId) {
          return false;
        }
      }
      return true;
    }).toList();
  }

  static void _collectCanonicalCounts(
    PlanNode root,
    Set<String> appKeys,
    Set<String> bcKeys, {
    Set<String>? allVisibleKeys,
  }) {
    void visit(PlanNode node) {
      final key = node.canonicalEntityKey;
      if (key != null && key.isNotEmpty) {
        allVisibleKeys?.add(key);
        if (node.kind == PlanNodeKind.application) {
          appKeys.add(key);
        } else if (node.kind == PlanNodeKind.boundedContext) {
          bcKeys.add(key);
        }
      }
      for (final child in node.children) {
        visit(child);
      }
    }

    visit(root);
  }

  static void _indexTreeMetadata(
    PlanNode node,
    String? parentId,
    Map<String, String> parentOf,
    Map<String, String> canonicalOf,
  ) {
    if (parentId != null) {
      parentOf[node.id] = parentId;
    }
    final key = node.canonicalEntityKey;
    if (key != null && key.isNotEmpty) {
      canonicalOf[node.id] = key;
    }
    for (final child in node.children) {
      _indexTreeMetadata(child, node.id, parentOf, canonicalOf);
    }
  }

  static String? _resolveCanonicalKeyForNode(
    String nodeId,
    Map<String, String> canonicalOf,
    Map<String, String> parentOf,
  ) {
    String? cursor = nodeId;
    while (cursor != null) {
      final key = canonicalOf[cursor];
      if (key != null && key.isNotEmpty) return key;
      cursor = parentOf[cursor];
    }
    return null;
  }

  static void _populateCanonicalAdjacency(
    List<PlanEdge> edges,
    Map<String, String> canonicalOf,
    Map<String, String> parentOf,
    Map<String, Set<String>> outAdj,
    Map<String, Set<String>> inAdj,
  ) {
    for (final edge in edges) {
      final srcKey = _resolveCanonicalKeyForNode(
        edge.sourceNodeId,
        canonicalOf,
        parentOf,
      );
      final dstKey = _resolveCanonicalKeyForNode(
        edge.targetNodeId,
        canonicalOf,
        parentOf,
      );
      if (srcKey == null || dstKey == null || srcKey == dstKey) continue;
      outAdj.putIfAbsent(srcKey, () => <String>{}).add(dstKey);
      inAdj.putIfAbsent(dstKey, () => <String>{}).add(srcKey);
      if (edge.isSymmetric) {
        outAdj.putIfAbsent(dstKey, () => <String>{}).add(srcKey);
        inAdj.putIfAbsent(srcKey, () => <String>{}).add(dstKey);
      }
    }
  }

  /// Retourne les clés parentes / associées (BC d'une app) si un pivot applicatif
  /// ne possède aucune arête directe au niveau applicatif.
  static List<String> _fallbackParentKeysForEntity(
    String key,
    DomainCatalog catalog,
  ) {
    if (!key.startsWith('app:')) return const <String>[];
    final svcId = key.substring(4);
    return <String>[
      for (final bc in catalog.boundedContexts)
        if (bc.systemIds.contains(svcId)) boundedContextKey(bc.id),
    ];
  }

  static ({Map<String, int> distances, Map<String, int> signedColumns})
  _computeEgoGraphDistances({
    required Set<String> pivots,
    required int maxHops,
    required PlanNeighborhoodDirection direction,
    required Map<String, Set<String>> outAdj,
    required Map<String, Set<String>> inAdj,
    required DomainCatalog catalog,
  }) {
    final seedKeys = <String>{};
    for (final raw in pivots) {
      final key = raw.trim();
      if (key.isEmpty) continue;
      seedKeys.add(key);
      final hasDirect =
          (outAdj[key]?.isNotEmpty ?? false) ||
          (inAdj[key]?.isNotEmpty ?? false);
      if (!hasDirect && maxHops > 0) {
        seedKeys.addAll(_fallbackParentKeysForEntity(key, catalog));
      }
    }

    Map<String, int> bfs(Map<String, Set<String>> adj) {
      final dist = <String, int>{};
      final q = Queue<String>();
      for (final s in seedKeys) {
        dist[s] = 0;
        q.add(s);
      }
      while (q.isNotEmpty) {
        final cur = q.removeFirst();
        final d = dist[cur]!;
        if (d >= maxHops) continue;
        for (final nxt in adj[cur] ?? const <String>{}) {
          if (!dist.containsKey(nxt)) {
            dist[nxt] = d + 1;
            q.add(nxt);
          }
        }
      }
      return dist;
    }

    final outDist =
        (direction == PlanNeighborhoodDirection.both ||
            direction == PlanNeighborhoodDirection.outgoing)
        ? bfs(outAdj)
        : <String, int>{for (final s in seedKeys) s: 0};
    final inDist =
        (direction == PlanNeighborhoodDirection.both ||
            direction == PlanNeighborhoodDirection.incoming)
        ? bfs(inAdj)
        : <String, int>{for (final s in seedKeys) s: 0};

    final allKeys = <String>{...outDist.keys, ...inDist.keys};
    final distances = <String, int>{};
    final signedColumns = <String, int>{};

    for (final key in allKeys) {
      final dOut = outDist[key];
      final dIn = inDist[key];
      if (dOut == 0 || dIn == 0) {
        distances[key] = 0;
        signedColumns[key] = 0;
      } else if (dOut != null && dIn != null) {
        if (dIn < dOut) {
          distances[key] = dIn;
          signedColumns[key] = -dIn;
        } else {
          distances[key] = dOut;
          signedColumns[key] = dOut;
        }
      } else if (dIn != null) {
        distances[key] = dIn;
        signedColumns[key] = -dIn;
      } else if (dOut != null) {
        distances[key] = dOut;
        signedColumns[key] = dOut;
      }
    }
    return (distances: distances, signedColumns: signedColumns);
  }

  static ({
    Map<String, int> distances,
    Map<String, int> signedColumns,
    Set<String> includedKeys,
    bool found,
  })
  _computePathCorridorDistances({
    required String sourceKey,
    required String targetKey,
    required int maxHops,
    required Map<String, Set<String>> outAdj,
    required Map<String, Set<String>> inAdj,
    required DomainCatalog catalog,
  }) {
    if (sourceKey == targetKey) {
      return (
        distances: <String, int>{sourceKey: 0},
        signedColumns: <String, int>{sourceKey: 0},
        includedKeys: <String>{sourceKey},
        found: true,
      );
    }

    Map<String, int>? runSearch({required bool undirected}) {
      Iterable<String> neighborsOf(String u) {
        final out = outAdj[u] ?? const <String>{};
        if (!undirected) return out;
        final inc = inAdj[u] ?? const <String>{};
        if (inc.isEmpty) return out;
        return <String>{...out, ...inc};
      }

      // BFS avant depuis sourceKey
      final distFromSrc = <String, int>{sourceKey: 0};
      final qFwd = Queue<String>()..add(sourceKey);
      while (qFwd.isNotEmpty) {
        final u = qFwd.removeFirst();
        final du = distFromSrc[u]!;
        if (du >= maxHops) continue;
        for (final v in neighborsOf(u)) {
          if (!distFromSrc.containsKey(v)) {
            distFromSrc[v] = du + 1;
            qFwd.add(v);
          }
        }
      }

      final shortest = distFromSrc[targetKey];
      if (shortest == null) return null;

      // BFS arrière depuis targetKey
      final distToDst = <String, int>{targetKey: 0};
      final qBwd = Queue<String>()..add(targetKey);
      while (qBwd.isNotEmpty) {
        final u = qBwd.removeFirst();
        final du = distToDst[u]!;
        if (du >= maxHops) continue;
        final revNeighbors = undirected
            ? <String>{
                ...(outAdj[u] ?? const <String>{}),
                ...(inAdj[u] ?? const <String>{}),
              }
            : (inAdj[u] ?? const <String>{});
        for (final v in revNeighbors) {
          if (!distToDst.containsKey(v)) {
            distToDst[v] = du + 1;
            qBwd.add(v);
          }
        }
      }

      final allowedLen = math.min(maxHops, shortest + 1);
      final result = <String, int>{};
      for (final entry in distFromSrc.entries) {
        final toEnd = distToDst[entry.key];
        if (toEnd != null && entry.value + toEnd <= allowedLen) {
          result[entry.key] = entry.value;
        }
      }
      return result;
    }

    // 1. Essayer en orienté, sinon non-orienté
    final directed = runSearch(undirected: false);
    if (directed != null && directed.isNotEmpty) {
      return (
        distances: directed,
        signedColumns: directed,
        includedKeys: directed.keys.toSet(),
        found: true,
      );
    }
    final undirected = runSearch(undirected: true);
    if (undirected != null && undirected.isNotEmpty) {
      return (
        distances: undirected,
        signedColumns: undirected,
        includedKeys: undirected.keys.toSet(),
        found: true,
      );
    }

    // Aucun chemin trouvé : afficher source (Pivot) et cible (sans badge N+1
    // trompeur) avec `found: false` pour afficher l'alerte explicite.
    return (
      distances: <String, int>{sourceKey: 0},
      signedColumns: <String, int>{sourceKey: 0, targetKey: 1},
      includedKeys: <String>{sourceKey, targetKey},
      found: false,
    );
  }

  static bool _matchesMultiSet<T>(
    Set<T> selected,
    Set<T> nodeValues, {
    required bool exclude,
    required bool inherited,
  }) {
    if (selected.isEmpty) return true;
    if (nodeValues.isNotEmpty) {
      final anyHit = nodeValues.any(selected.contains);
      return exclude ? !anyHit : anyHit;
    }
    return exclude ? true : inherited;
  }

  static bool _matchesSet<T>(
    Set<T> selected,
    T? value, {
    required bool exclude,
    required bool inherited,
  }) {
    if (selected.isEmpty) return true;
    if (value != null) {
      final contains = selected.contains(value);
      return exclude ? !contains : contains;
    }
    return exclude ? true : inherited;
  }

  static bool _matchesTechs(
    Set<String> selectedNorms,
    String rawTech, {
    required bool exclude,
    required bool inherited,
  }) {
    if (selectedNorms.isEmpty) return true;
    final trimmed = rawTech.trim().toLowerCase();
    if (trimmed.isEmpty) {
      return exclude ? true : inherited;
    }
    final hit = selectedNorms.any(
      (tech) => trimmed == tech || trimmed.contains(tech),
    );
    return exclude ? !hit : hit;
  }

  static PlanNode _applyFullFilterPipeline({
    required PlanNode root,
    required ArchitecturePlanFilter filter,
    required List<PlanEdge> edges,
    required Set<String> matchingEdgeEndpoints,
    required Map<String, int>? egoDistances,
    required Map<String, int>? egoSignedColumns,
    required Map<String, int>? pathDistances,
    required Map<String, int>? pathSignedColumns,
    required Set<String>? pathIncludedKeys,
    required Set<String>? isolatedFlowNodeIds,
    required Set<String> expandedResolvedKeys,
    required Set<String> projectImpactedKeys,
    required Map<String, Set<String>> filteredOutAdj,
    required Map<String, Set<String>> filteredInAdj,
    required bool hideEmptyContainers,
    required bool applyDomainFilterInTree,
  }) {
    final query = filter.searchQuery.trim().toLowerCase();
    final domainIdsFilter = applyDomainFilterInTree
        ? <String>{
            for (final id in filter.domainIds)
              if (id.isNotEmpty) id,
          }
        : const <String>{};
    final bcIdsFilter = <String>{
      for (final id in filter.boundedContextIds)
        if (id.isNotEmpty) id,
    };
    final svcIdsFilter = <String>{
      for (final id in filter.serviceIds)
        if (id.isNotEmpty) id,
    };
    final capIdsFilter = <String>{
      for (final id in filter.capabilityIds)
        if (id.isNotEmpty) id,
    };
    final prodIdsFilter = <String>{
      for (final id in filter.productIds)
        if (id.isNotEmpty) id,
    };
    final fnIdsFilter = <String>{
      for (final id in filter.businessFunctionIds)
        if (id.isNotEmpty) id,
    };
    final teamNorms = <String>{
      for (final t in filter.ownerTeams)
        if (t.trim().isNotEmpty) t.trim().toLowerCase(),
    };
    final techNorms = <String>{
      for (final t in filter.technologies)
        if (t.trim().isNotEmpty) t.trim().toLowerCase(),
    };

    // Passe 1 : évaluer quels nœuds correspondent aux filtres attributaires & scope
    final matchedNodeIds = <String>{};
    final matchedCanonicalKeys = <String>{};

    bool evaluateNode(
      PlanNode node, {
      required bool inheritedDomainMatch,
      required bool inheritedBcMatch,
      required bool inheritedSvcMatch,
      required bool inheritedCapMatch,
      required bool inheritedProdMatch,
      required bool inheritedFnMatch,
      required bool inheritedStrategicMatch,
      required bool inheritedTeamMatch,
      required bool inheritedMaturityMatch,
      required bool inheritedTechMatch,
      required bool inheritedSystemKindMatch,
      required bool inheritedC4KindMatch,
      required bool inheritedEdgeMatch,
      required bool inheritedQueryMatch,
      required bool inheritedScopeMatch,
    }) {
      final cKey = node.canonicalEntityKey;
      final isPinned = cKey != null && filter.pinnedEntityKeys.contains(cKey);
      final isExpanded = cKey != null && expandedResolvedKeys.contains(cKey);
      final isHidden =
          !isPinned && cKey != null && filter.hiddenEntityKeys.contains(cKey);
      if (isHidden) return false;

      final nodeBcIds = <String>{
        if (node.boundedContextId != null && node.boundedContextId!.isNotEmpty)
          node.boundedContextId!,
        ...node.associatedBoundedContextIds,
      };
      final nodeCapIds = <String>{
        if (node.capabilityId != null && node.capabilityId!.isNotEmpty)
          node.capabilityId!,
        ...node.associatedCapabilityIds,
      };
      final nodeProdIds = <String>{
        if (node.productId != null && node.productId!.isNotEmpty)
          node.productId!,
        ...node.associatedProductIds,
      };
      final nodeFnIds = <String>{
        if (node.businessFunctionId != null &&
            node.businessFunctionId!.isNotEmpty)
          node.businessFunctionId!,
        ...node.associatedBusinessFunctionIds,
      };

      final explicitlyExcluded =
          !isPinned &&
          ((domainIdsFilter.isNotEmpty &&
                  filter.excludeDomainIds &&
                  node.domainId != null &&
                  domainIdsFilter.contains(node.domainId)) ||
              (bcIdsFilter.isNotEmpty &&
                  filter.excludeBoundedContextIds &&
                  nodeBcIds.any(bcIdsFilter.contains)) ||
              (svcIdsFilter.isNotEmpty &&
                  filter.excludeServiceIds &&
                  node.serviceId != null &&
                  svcIdsFilter.contains(node.serviceId)) ||
              (capIdsFilter.isNotEmpty &&
                  filter.excludeCapabilityIds &&
                  nodeCapIds.any(capIdsFilter.contains)) ||
              (prodIdsFilter.isNotEmpty &&
                  filter.excludeProductIds &&
                  nodeProdIds.any(prodIdsFilter.contains)) ||
              (fnIdsFilter.isNotEmpty &&
                  filter.excludeBusinessFunctionIds &&
                  nodeFnIds.any(fnIdsFilter.contains)) ||
              (filter.strategicTypes.isNotEmpty &&
                  filter.excludeStrategicTypes &&
                  node.strategicType != null &&
                  filter.strategicTypes.contains(node.strategicType)) ||
              (teamNorms.isNotEmpty &&
                  filter.excludeOwnerTeams &&
                  node.ownerTeam.trim().isNotEmpty &&
                  teamNorms.contains(node.ownerTeam.trim().toLowerCase())) ||
              (filter.maturities.isNotEmpty &&
                  filter.excludeMaturities &&
                  node.maturity != null &&
                  filter.maturities.contains(node.maturity)) ||
              (techNorms.isNotEmpty &&
                  filter.excludeTechnologies &&
                  node.protocolOrTech.trim().isNotEmpty &&
                  techNorms.any(
                    (t) => node.protocolOrTech.toLowerCase().contains(t),
                  )) ||
              (filter.systemKinds.isNotEmpty &&
                  filter.excludeSystemKinds &&
                  node.systemKind != null &&
                  filter.systemKinds.contains(node.systemKind)) ||
              (filter.c4ContainerKinds.isNotEmpty &&
                  filter.excludeC4ContainerKinds &&
                  node.c4ContainerKind != null &&
                  filter.c4ContainerKinds.contains(node.c4ContainerKind)) ||
              (filter.nodeKinds.isNotEmpty &&
                  filter.excludeNodeKinds &&
                  filter.nodeKinds.contains(node.kind)));
      if (explicitlyExcluded) return false;

      final domainMatch = _matchesSet(
        domainIdsFilter,
        (node.domainId != null && node.domainId!.isNotEmpty)
            ? node.domainId
            : null,
        exclude: filter.excludeDomainIds,
        inherited: inheritedDomainMatch,
      );

      final bcMatch = _matchesMultiSet(
        bcIdsFilter,
        nodeBcIds,
        exclude: filter.excludeBoundedContextIds,
        inherited: inheritedBcMatch,
      );

      final svcMatch = _matchesSet(
        svcIdsFilter,
        (node.serviceId != null && node.serviceId!.isNotEmpty)
            ? node.serviceId
            : null,
        exclude: filter.excludeServiceIds,
        inherited: inheritedSvcMatch,
      );

      final capMatch = _matchesMultiSet(
        capIdsFilter,
        nodeCapIds,
        exclude: filter.excludeCapabilityIds,
        inherited: inheritedCapMatch,
      );

      final prodMatch = _matchesMultiSet(
        prodIdsFilter,
        nodeProdIds,
        exclude: filter.excludeProductIds,
        inherited: inheritedProdMatch,
      );

      final fnMatch = _matchesMultiSet(
        fnIdsFilter,
        nodeFnIds,
        exclude: filter.excludeBusinessFunctionIds,
        inherited: inheritedFnMatch,
      );

      final strategicMatch = _matchesSet(
        filter.strategicTypes,
        node.strategicType,
        exclude: filter.excludeStrategicTypes,
        inherited: inheritedStrategicMatch,
      );

      final teamMatch = _matchesSet(
        teamNorms,
        node.ownerTeam.trim().isNotEmpty
            ? node.ownerTeam.trim().toLowerCase()
            : null,
        exclude: filter.excludeOwnerTeams,
        inherited: inheritedTeamMatch,
      );

      final maturityMatch = _matchesSet(
        filter.maturities,
        node.maturity,
        exclude: filter.excludeMaturities,
        inherited: inheritedMaturityMatch,
      );

      final techMatch = _matchesTechs(
        techNorms,
        node.protocolOrTech,
        exclude: filter.excludeTechnologies,
        inherited: inheritedTechMatch,
      );

      final systemKindMatch = _matchesSet(
        filter.systemKinds,
        node.systemKind,
        exclude: filter.excludeSystemKinds,
        inherited: inheritedSystemKindMatch,
      );

      final c4KindMatch = _matchesSet(
        filter.c4ContainerKinds,
        node.c4ContainerKind,
        exclude: filter.excludeC4ContainerKinds,
        inherited: inheritedC4KindMatch,
      );

      // Chaque nœud possède toujours son propre PlanNodeKind : ne jamais
      // hériter du match parent (sinon décocher Service/API laisse visibles les
      // APIs enfantes d'une Application cochée).
      final nodeKindMatch = filter.nodeKinds.isEmpty
          ? true
          : (filter.excludeNodeKinds
                ? !filter.nodeKinds.contains(node.kind)
                : filter.nodeKinds.contains(node.kind));

      final unlinkedMatch = !filter.unlinkedOnly || node.isUnlinked;

      final edgeMatch = !filter.hasEdgeFilter
          ? true
          : (matchingEdgeEndpoints.contains(node.id) || inheritedEdgeMatch);

      final ownQueryMatch =
          query.isEmpty ||
          node.title.toLowerCase().contains(query) ||
          node.code.toLowerCase().contains(query) ||
          node.subtitle.toLowerCase().contains(query) ||
          node.description.toLowerCase().contains(query) ||
          node.ownerTeam.toLowerCase().contains(query) ||
          node.protocolOrTech.toLowerCase().contains(query) ||
          node.badges.any((b) => b.toLowerCase().contains(query));
      final queryMatch = ownQueryMatch || inheritedQueryMatch;

      // Portée Ego-Graph / Chemin A->B / Parcours isolé / Impact Projet
      bool nodeIsImpactedByProject(PlanNode n) {
        if (projectImpactedKeys.isEmpty) return false;
        if (n.canonicalEntityKey != null &&
            projectImpactedKeys.contains(n.canonicalEntityKey)) {
          return true;
        }
        if (n.serviceId != null &&
            projectImpactedKeys.contains(serviceKey(n.serviceId!))) {
          return true;
        }
        if (n.capabilityId != null &&
            projectImpactedKeys.contains(capabilityKey(n.capabilityId!))) {
          return true;
        }
        if (n.associatedCapabilityIds.any(
          (id) => projectImpactedKeys.contains(capabilityKey(id)),
        )) {
          return true;
        }
        if (n.domainId != null &&
            projectImpactedKeys.contains(domainKey(n.domainId!))) {
          return true;
        }
        return false;
      }

      final projectImpactMatch =
          !filter.projectImpactOnly ||
          projectImpactedKeys.isEmpty ||
          nodeIsImpactedByProject(node);

      final hasGraphScope =
          egoDistances != null ||
          pathIncludedKeys != null ||
          isolatedFlowNodeIds != null;
      var ownScopeMatch = !hasGraphScope;
      if (hasGraphScope) {
        final inEgo =
            egoDistances == null ||
            (cKey != null && egoDistances.containsKey(cKey));
        final inPath =
            pathIncludedKeys == null ||
            (cKey != null && pathIncludedKeys.contains(cKey));
        final inFlow =
            isolatedFlowNodeIds == null ||
            isolatedFlowNodeIds.contains(node.id);
        ownScopeMatch = inEgo && inPath && inFlow;
      }
      final scopeMatch = ownScopeMatch || inheritedScopeMatch;

      final isSelfMatch =
          isPinned ||
          isExpanded ||
          (domainMatch &&
              bcMatch &&
              svcMatch &&
              capMatch &&
              prodMatch &&
              fnMatch &&
              strategicMatch &&
              teamMatch &&
              maturityMatch &&
              techMatch &&
              systemKindMatch &&
              c4KindMatch &&
              nodeKindMatch &&
              unlinkedMatch &&
              edgeMatch &&
              queryMatch &&
              projectImpactMatch &&
              scopeMatch);

      var anyChildMatched = false;
      for (final child in node.children) {
        final childHit = evaluateNode(
          child,
          inheritedDomainMatch:
              domainIdsFilter.isNotEmpty &&
              !filter.excludeDomainIds &&
              domainMatch,
          inheritedBcMatch:
              bcIdsFilter.isNotEmpty &&
              !filter.excludeBoundedContextIds &&
              bcMatch,
          inheritedSvcMatch:
              svcIdsFilter.isNotEmpty && !filter.excludeServiceIds && svcMatch,
          inheritedCapMatch:
              capIdsFilter.isNotEmpty &&
              !filter.excludeCapabilityIds &&
              capMatch,
          inheritedProdMatch:
              prodIdsFilter.isNotEmpty &&
              !filter.excludeProductIds &&
              prodMatch,
          inheritedFnMatch:
              fnIdsFilter.isNotEmpty &&
              !filter.excludeBusinessFunctionIds &&
              fnMatch,
          inheritedStrategicMatch:
              filter.strategicTypes.isNotEmpty &&
              !filter.excludeStrategicTypes &&
              strategicMatch,
          inheritedTeamMatch:
              teamNorms.isNotEmpty && !filter.excludeOwnerTeams && teamMatch,
          inheritedMaturityMatch:
              filter.maturities.isNotEmpty &&
              !filter.excludeMaturities &&
              maturityMatch,
          inheritedTechMatch:
              techNorms.isNotEmpty && !filter.excludeTechnologies && techMatch,
          inheritedSystemKindMatch:
              filter.systemKinds.isNotEmpty &&
              !filter.excludeSystemKinds &&
              systemKindMatch,
          inheritedC4KindMatch:
              filter.c4ContainerKinds.isNotEmpty &&
              !filter.excludeC4ContainerKinds &&
              c4KindMatch,
          inheritedEdgeMatch: filter.hasEdgeFilter && edgeMatch,
          inheritedQueryMatch: query.isNotEmpty && queryMatch,
          inheritedScopeMatch: hasGraphScope && scopeMatch,
        );
        if (childHit) anyChildMatched = true;
      }

      if (isSelfMatch) {
        matchedNodeIds.add(node.id);
        if (cKey != null && cKey.isNotEmpty) {
          matchedCanonicalKeys.add(cKey);
        }
      }
      return isSelfMatch || anyChildMatched;
    }

    for (final child in root.children) {
      evaluateNode(
        child,
        inheritedDomainMatch: false,
        inheritedBcMatch: false,
        inheritedSvcMatch: false,
        inheritedCapMatch: false,
        inheritedProdMatch: false,
        inheritedFnMatch: false,
        inheritedStrategicMatch: false,
        inheritedTeamMatch: false,
        inheritedMaturityMatch: false,
        inheritedTechMatch: false,
        inheritedSystemKindMatch: false,
        inheritedC4KindMatch: false,
        inheritedEdgeMatch: false,
        inheritedQueryMatch: false,
        inheritedScopeMatch: false,
      );
    }

    // Passe 2 : + Voisins directs (contexte externe grisé)
    final contextNeighborKeys = <String>{};
    if (filter.includeDirectNeighbors && matchedCanonicalKeys.isNotEmpty) {
      for (final key in matchedCanonicalKeys) {
        for (final nb in filteredOutAdj[key] ?? const <String>{}) {
          if (!matchedCanonicalKeys.contains(nb) &&
              !filter.hiddenEntityKeys.contains(nb)) {
            contextNeighborKeys.add(nb);
          }
        }
        for (final nb in filteredInAdj[key] ?? const <String>{}) {
          if (!matchedCanonicalKeys.contains(nb) &&
              !filter.hiddenEntityKeys.contains(nb)) {
            contextNeighborKeys.add(nb);
          }
        }
      }
    }

    // Passe 3 : Filtres topologiques (masquer isolées / hubs >= N)
    final degreeThreshold = filter.minConnections > 0
        ? filter.minConnections
        : (filter.hideIsolatedNodes ? 1 : 0);
    Set<String>? topologyDroppedKeys;
    if (degreeThreshold > 0) {
      final activeKeys = <String>{
        ...matchedCanonicalKeys,
        ...contextNeighborKeys,
      };
      final degreeByKey = <String, int>{};
      for (final key in activeKeys) {
        final neighbors = <String>{
          ...(filteredOutAdj[key] ?? const <String>{}),
          ...(filteredInAdj[key] ?? const <String>{}),
        };
        neighbors.remove(key);
        // Compter les voisins également actifs
        final activeNeighbors = neighbors.where(activeKeys.contains).length;
        degreeByKey[key] = activeNeighbors;
      }
      topologyDroppedKeys = <String>{};
      for (final key in activeKeys) {
        if (filter.pivotEntityKeys.contains(key) ||
            filter.pinnedEntityKeys.contains(key)) {
          continue;
        }
        if ((degreeByKey[key] ?? 0) < degreeThreshold) {
          topologyDroppedKeys.add(key);
        }
      }
    }

    // Passe 4 : Reconstruction de l'arbre (Isoler vs Surligner) + annotations
    final isHighlightMode =
        filter.displayMode == PlanFilterDisplayMode.highlight &&
        !filter.hasPivotScope &&
        !filter.hasPathScope &&
        isolatedFlowNodeIds == null;

    int? hopFor(String? cKey, bool isContextNb) {
      if (isContextNb) return -1;
      if (cKey == null) return null;
      if (egoDistances != null && egoDistances.containsKey(cKey)) {
        return egoDistances[cKey];
      }
      if (pathDistances != null && pathDistances.containsKey(cKey)) {
        return pathDistances[cKey];
      }
      return null;
    }

    int? signedColFor(String? cKey) {
      if (cKey == null) return null;
      if (egoSignedColumns != null && egoSignedColumns.containsKey(cKey)) {
        return egoSignedColumns[cKey];
      }
      if (pathSignedColumns != null && pathSignedColumns.containsKey(cKey)) {
        return pathSignedColumns[cKey];
      }
      return null;
    }

    bool isImpactedNode(PlanNode n) {
      if (projectImpactedKeys.isEmpty) return false;
      if (n.canonicalEntityKey != null &&
          projectImpactedKeys.contains(n.canonicalEntityKey)) {
        return true;
      }
      if (n.serviceId != null &&
          projectImpactedKeys.contains(serviceKey(n.serviceId!))) {
        return true;
      }
      if (n.capabilityId != null &&
          projectImpactedKeys.contains(capabilityKey(n.capabilityId!))) {
        return true;
      }
      if (n.domainId != null &&
          projectImpactedKeys.contains(domainKey(n.domainId!))) {
        return true;
      }
      return false;
    }

    PlanNode? rebuild(PlanNode node) {
      final cKey = node.canonicalEntityKey;
      final isPinned = cKey != null && filter.pinnedEntityKeys.contains(cKey);
      if (!isPinned && cKey != null && filter.hiddenEntityKeys.contains(cKey)) {
        return null;
      }

      final isDroppedByTopo =
          topologyDroppedKeys != null &&
          cKey != null &&
          topologyDroppedKeys.contains(cKey);

      final isContextNb =
          !isDroppedByTopo &&
          cKey != null &&
          contextNeighborKeys.contains(cKey);
      final isDirectMatch =
          !isDroppedByTopo &&
          (matchedNodeIds.contains(node.id) ||
              isPinned ||
              (cKey != null && expandedResolvedKeys.contains(cKey)));

      final rebuiltChildren = <PlanNode>[];
      for (final child in node.children) {
        final kept = rebuild(child);
        if (kept != null) rebuiltChildren.add(kept);
      }

      final hasMatchingDescendant = rebuiltChildren.any(
        (c) => c.isFilterMatch || c.isContextNeighbor,
      );

      if (hideEmptyContainers &&
          (node.kind == PlanNodeKind.domain ||
              node.kind == PlanNodeKind.capability ||
              node.kind == PlanNodeKind.businessFunction ||
              node.kind == PlanNodeKind.product ||
              node.kind == PlanNodeKind.boundedContext) &&
          rebuiltChildren.isEmpty &&
          node.attributes.isEmpty) {
        if (query.isEmpty || !isDirectMatch) {
          return null;
        }
      }

      final impacted = isImpactedNode(node);

      if (isHighlightMode) {
        return _copyNodeWithChildren(
          node,
          rebuiltChildren,
          hopDistance: hopFor(cKey, isContextNb),
          hopSignedColumn: signedColFor(cKey),
          isContextNeighbor: isContextNb,
          isFilterMatch:
              isDirectMatch || isContextNb || hasMatchingDescendant,
          isProjectImpacted: impacted,
        );
      }

      if (!isDirectMatch && !isContextNb && rebuiltChildren.isEmpty) {
        return null;
      }

      return _copyNodeWithChildren(
        node,
        rebuiltChildren,
        hopDistance: hopFor(cKey, isContextNb),
        hopSignedColumn: signedColFor(cKey),
        isContextNeighbor: isContextNb && !isDirectMatch,
        isFilterMatch: isDirectMatch || hasMatchingDescendant,
        isProjectImpacted: impacted,
      );
    }

    final filteredRootChildren = <PlanNode>[];
    for (final child in root.children) {
      final kept = rebuild(child);
      if (kept != null) filteredRootChildren.add(kept);
    }
    return _copyNodeWithChildren(root, filteredRootChildren);
  }

  static Set<String> _collectNodeIds(PlanNode root) {
    final ids = <String>{};
    void visit(PlanNode node) {
      ids.add(node.id);
      for (final child in node.children) {
        visit(child);
      }
    }

    visit(root);
    return ids;
  }

  /// Aligne la profondeur des nœuds sur les paliers L1 à L6 : elle suit leur
  /// nature et non le nombre de boîtes qui les entourent. Un événement rangé
  /// directement dans un Bounded Context reste ainsi un détail de niveau L4,
  /// et une application est au niveau L3 où qu'elle soit.
  static PlanNode _withSemanticDepth(PlanNode node, [int? parentDepth]) {
    final int depth;
    if (parentDepth == null) {
      depth = 0;
    } else if (parentDepth == 0 && node.kind != PlanNodeKind.application) {
      depth = 1;
    } else {
      final level = switch (node.kind) {
        PlanNodeKind.enterprise ||
        PlanNodeKind.domain ||
        PlanNodeKind.capability ||
        PlanNodeKind.businessFunction ||
        PlanNodeKind.product ||
        PlanNodeKind.boundedContext ||
        PlanNodeKind.actor => 2,
        // Sous-capability métier, ou fonction portée par une application
        PlanNodeKind.subCapability => parentDepth >= 3 ? 4 : 2,
        PlanNodeKind.application => 3,
        PlanNodeKind.serviceApi || PlanNodeKind.useCase => 4,
        PlanNodeKind.c4Component ||
        PlanNodeKind.aggregate ||
        PlanNodeKind.entity ||
        PlanNodeKind.valueObject ||
        PlanNodeKind.uiComponent => 5,
      };
      depth = math.max(level, parentDepth);
    }
    return _copyNodeWithChildren(
      node,
      <PlanNode>[for (final c in node.children) _withSemanticDepth(c, depth)],
      depth: depth,
    );
  }

  static PlanNode _copyNodeWithChildren(
    PlanNode node,
    List<PlanNode> children, {
    int? depth,
    int? hopDistance,
    int? hopSignedColumn,
    bool? isContextNeighbor,
    bool? isFilterMatch,
    bool? isProjectImpacted,
  }) => PlanNode(
    id: node.id,
    kind: node.kind,
    title: node.title,
    subtitle: node.subtitle,
    code: node.code,
    description: node.description,
    depth: depth ?? node.depth,
    strategicType: node.strategicType,
    maturity: node.maturity,
    ownerTeam: node.ownerTeam,
    protocolOrTech: node.protocolOrTech,
    systemKind: node.systemKind,
    c4ContainerKind: node.c4ContainerKind,
    badges: node.badges,
    attributes: node.attributes,
    domainId: node.domainId,
    boundedContextId: node.boundedContextId,
    serviceId: node.serviceId,
    capabilityId: node.capabilityId,
    productId: node.productId,
    businessFunctionId: node.businessFunctionId,
    associatedBoundedContextIds: node.associatedBoundedContextIds,
    associatedCapabilityIds: node.associatedCapabilityIds,
    associatedProductIds: node.associatedProductIds,
    associatedBusinessFunctionIds: node.associatedBusinessFunctionIds,
    canonicalEntityKey: node.canonicalEntityKey,
    sharedInContexts: node.sharedInContexts,
    hopDistance: hopDistance ?? node.hopDistance,
    hopSignedColumn: hopSignedColumn ?? node.hopSignedColumn,
    isContextNeighbor: isContextNeighbor ?? node.isContextNeighbor,
    isFilterMatch: isFilterMatch ?? node.isFilterMatch,
    isProjectImpacted: isProjectImpacted ?? node.isProjectImpacted,
    designTarget: node.designTarget,
    isVirtual: node.isVirtual,
    isUnlinked: node.isUnlinked,
    children: children,
  );
}

class _PlanBuildRegistry {
  _PlanBuildRegistry({required this.catalog, this.deduplicate = false}) {
    // Pré-calcule les contextes parents et associations multi-axes pour chaque applicatif et BC
    for (final bc in catalog.boundedContexts) {
      for (final capId in bc.capabilityIds) {
        _capIdsByBcId.putIfAbsent(bc.id, () => <String>{}).add(capId);
      }
      for (final sysId in bc.systemIds) {
        _contextsByServiceId
            .putIfAbsent(sysId, () => <String>[])
            .add(bc.name);
        _bcIdsByServiceId.putIfAbsent(sysId, () => <String>{}).add(bc.id);
        for (final capId in bc.capabilityIds) {
          _capIdsByServiceId.putIfAbsent(sysId, () => <String>{}).add(capId);
        }
      }
    }
    for (final prod in catalog.products) {
      for (final sysId in prod.linkedSystemIds) {
        final list = _contextsByServiceId.putIfAbsent(sysId, () => <String>[]);
        if (!list.contains(prod.name)) list.add(prod.name);
        _prodIdsByServiceId.putIfAbsent(sysId, () => <String>{}).add(prod.id);
        if (prod.businessFunctionId != null) {
          _fnIdsByServiceId
              .putIfAbsent(sysId, () => <String>{})
              .add(prod.businessFunctionId!);
        }
      }
      for (final bcId in prod.linkedBoundedContextIds) {
        final list = _contextsByBcId.putIfAbsent(bcId, () => <String>[]);
        if (!list.contains(prod.name)) list.add(prod.name);
        _prodIdsByBcId.putIfAbsent(bcId, () => <String>{}).add(prod.id);
        if (prod.businessFunctionId != null) {
          _fnIdsByBcId
              .putIfAbsent(bcId, () => <String>{})
              .add(prod.businessFunctionId!);
        }
        final bc = catalog.boundedContextById(bcId);
        if (bc != null) {
          for (final sysId in bc.systemIds) {
            _prodIdsByServiceId
                .putIfAbsent(sysId, () => <String>{})
                .add(prod.id);
            if (prod.businessFunctionId != null) {
              _fnIdsByServiceId
                  .putIfAbsent(sysId, () => <String>{})
                  .add(prod.businessFunctionId!);
            }
          }
        }
      }
    }
    for (final fn in catalog.businessFunctions) {
      for (final bcId in fn.linkedBoundedContextIds) {
        final list = _contextsByBcId.putIfAbsent(bcId, () => <String>[]);
        if (!list.contains(fn.name)) list.add(fn.name);
        _fnIdsByBcId.putIfAbsent(bcId, () => <String>{}).add(fn.id);
        final bc = catalog.boundedContextById(bcId);
        if (bc != null) {
          for (final sysId in bc.systemIds) {
            _fnIdsByServiceId.putIfAbsent(sysId, () => <String>{}).add(fn.id);
          }
        }
      }
    }
    for (final cap in catalog.enterpriseCapabilities) {
      for (final bcId in cap.linkedBoundedContextIds) {
        final list = _contextsByBcId.putIfAbsent(bcId, () => <String>[]);
        if (!list.contains(cap.name)) list.add(cap.name);
        _capIdsByBcId.putIfAbsent(bcId, () => <String>{}).add(cap.id);
        final bc = catalog.boundedContextById(bcId);
        if (bc != null) {
          for (final sysId in bc.systemIds) {
            _capIdsByServiceId.putIfAbsent(sysId, () => <String>{}).add(cap.id);
          }
        }
      }
      for (final sysCapId in cap.linkedSystemCapabilityIds) {
        final match = catalog.systemCapabilityById(sysCapId);
        if (match != null) {
          _capIdsByServiceId
              .putIfAbsent(match.service.id, () => <String>{})
              .add(cap.id);
        }
      }
    }
  }

  final DomainCatalog catalog;
  final bool deduplicate;

  final Map<String, List<String>> _contextsByServiceId =
      <String, List<String>>{};
  final Map<String, List<String>> _contextsByBcId = <String, List<String>>{};
  final Map<String, Set<String>> _bcIdsByServiceId = <String, Set<String>>{};
  final Map<String, Set<String>> _capIdsByServiceId = <String, Set<String>>{};
  final Map<String, Set<String>> _prodIdsByServiceId = <String, Set<String>>{};
  final Map<String, Set<String>> _fnIdsByServiceId = <String, Set<String>>{};
  final Map<String, Set<String>> _capIdsByBcId = <String, Set<String>>{};
  final Map<String, Set<String>> _prodIdsByBcId = <String, Set<String>>{};
  final Map<String, Set<String>> _fnIdsByBcId = <String, Set<String>>{};

  /// Exemplaires d'une application affichée dans plusieurs boîtes : nœud du
  /// premier exemplaire → boîte parente → nœud de l'exemplaire.
  final Map<String, Map<String, String>> appCopies =
      <String, Map<String, String>>{};

  final Set<String> placedCanonicalServiceIds = <String>{};
  final Set<String> placedCanonicalBcIds = <String>{};

  final Map<String, String> capNodeIds = <String, String>{};
  final Map<String, String> bcNodeIds = <String, String>{};
  final Map<String, String> serviceNodeIds = <String, String>{};
  final Map<String, String> actorNodeIds = <String, String>{};
  final Map<String, String> c4NodeIds = <String, String>{};
  final Map<String, String> c4ComponentNodeIds = <String, String>{};
  final Map<String, String> useCaseNodeIds = <String, String>{};
  final Map<String, String> contractNodeIds = <String, String>{};

  final Set<String> placedC4ContainerIds = <String>{};
  final Set<String> placedInboundIds = <String>{};
  final Set<String> placedOutboundIds = <String>{};
  final Set<String> placedUseCaseIds = <String>{};
  final Set<String> placedContractIds = <String>{};

  Set<String> bcIdsForService(String serviceId) =>
      _bcIdsByServiceId[serviceId] ?? const <String>{};
  Set<String> capIdsForService(String serviceId) =>
      _capIdsByServiceId[serviceId] ?? const <String>{};
  Set<String> prodIdsForService(String serviceId) =>
      _prodIdsByServiceId[serviceId] ?? const <String>{};
  Set<String> fnIdsForService(String serviceId) =>
      _fnIdsByServiceId[serviceId] ?? const <String>{};
  Set<String> capIdsForBc(String bcId) =>
      _capIdsByBcId[bcId] ?? const <String>{};
  Set<String> prodIdsForBc(String bcId) =>
      _prodIdsByBcId[bcId] ?? const <String>{};
  Set<String> fnIdsForBc(String bcId) => _fnIdsByBcId[bcId] ?? const <String>{};

  List<String> sharedContextsForService(String serviceId, {String? excluding}) {
    final all = _contextsByServiceId[serviceId];
    if (all == null || all.length <= 1) return const <String>[];
    return <String>[
      for (final ctx in all)
        if (excluding == null || ctx != excluding) ctx,
    ];
  }

  List<String> sharedContextsForBc(String bcId, {String? excluding}) {
    final all = _contextsByBcId[bcId];
    if (all == null || all.length <= 1) return const <String>[];
    return <String>[
      for (final ctx in all)
        if (excluding == null || ctx != excluding) ctx,
    ];
  }
}
