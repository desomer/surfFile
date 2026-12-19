/// Service pur de projection de l'architecture d'un [DomainCatalog] vers un
/// graphe hiérarchique en poupées russes façon IcePanel
/// ([ArchitecturePlanBuilder]).
library;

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

  /// Construit le graphe hiérarchique complet pour [catalog].
  static ArchitecturePlanGraph build(
    DomainCatalog catalog, {
    PlanGroupingMode groupingMode = PlanGroupingMode.byCapability,
    ArchitecturePlanFilter? filter,
    String? filterDomainId,
    CapabilityStrategicType? filterStrategicType,
    String searchQuery = '',
    bool hideEmptyContainers = false,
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
    final hasScopeRestriction =
        effectiveDomainIds.isNotEmpty ||
        effectiveFilter.boundedContextIds.any((id) => id.isNotEmpty);

    final registry = _PlanBuildRegistry(catalog: catalog);

    final children = <PlanNode>[];
    switch (groupingMode) {
      case PlanGroupingMode.byDomain:
        children.addAll(
          _buildByDomain(registry, filterDomainIds: effectiveDomainIds),
        );
      case PlanGroupingMode.byCapability:
        children.addAll(
          _buildByCapability(registry, filterDomainIds: effectiveDomainIds),
        );
      case PlanGroupingMode.byProduct:
        children.addAll(
          _buildByProduct(registry, filterDomainIds: effectiveDomainIds),
        );
    }

    // Shared Kernel (Value Objects transverses)
    if (catalog.sharedValueObjects.isNotEmpty && !hasScopeRestriction) {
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
      if (hasScopeRestriction) {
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
          badges: <String>[
            actor.isExternal ? 'Externe' : 'Interne',
            if (actor.linkedPersonaName.isNotEmpty) actor.linkedPersonaName,
          ],
          designTarget: PlanDesignTarget.contextMap,
        ),
      );
    }

    // Conteneurs C4 sans domaine ni BC identifié
    if (!hasScopeRestriction) {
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

    final allEdges = _buildEdges(registry);
    var edges = _filterEdges(allEdges, effectiveFilter);
    final matchingEdgeEndpoints = effectiveFilter.hasEdgeFilter
        ? <String>{
            for (final e in edges) ...<String>[e.sourceNodeId, e.targetNodeId],
          }
        : const <String>{};

    final needsTreeFilter =
        effectiveFilter.hasSearch ||
        effectiveFilter.boundedContextIds.any((id) => id.isNotEmpty) ||
        effectiveFilter.strategicTypes.isNotEmpty ||
        effectiveFilter.ownerTeams.any((t) => t.trim().isNotEmpty) ||
        effectiveFilter.maturities.isNotEmpty ||
        effectiveFilter.systemKinds.isNotEmpty ||
        effectiveFilter.c4ContainerKinds.isNotEmpty ||
        effectiveFilter.nodeKinds.isNotEmpty ||
        effectiveFilter.unlinkedOnly ||
        effectiveFilter.hasEdgeFilter ||
        hideEmptyContainers;

    if (needsTreeFilter) {
      root = _filterTree(
        root,
        filter: effectiveFilter,
        matchingEdgeEndpoints: matchingEdgeEndpoints,
        hideEmptyContainers: hideEmptyContainers,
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

    var flows = _buildFlows(registry);
    if (effectiveFilter.hasAnyFilter || hideEmptyContainers) {
      flows = flows
          .where((f) => f.steps.any((s) => survivingIds.contains(s.nodeId)))
          .toList();
    }

    return ArchitecturePlanGraph(root: root, edges: edges, flows: flows);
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
        domainChildren.add(bcNode);
      }

      // Applicatifs du domaine non rattachés à un Bounded Context
      final unattachedServices = services
          .where((s) => !placedServiceIds.contains(s.id))
          .toList();
      for (final svc in unattachedServices) {
        domainChildren.add(
          _buildApplicationNode(
            registry: registry,
            domain: domain,
            service: svc,
            parentBc: null,
            idPrefix: domainNodeId,
            depth: 2,
          ),
        );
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
        capChildren.add(
          _buildBoundedContextNode(
            registry: registry,
            domain: domain,
            bc: bc,
            idPrefix: nodeId,
            depth: depth + 1,
          ),
        );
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
        unmappedChildren.add(
          _buildBoundedContextNode(
            registry: registry,
            domain: domain,
            bc: bc,
            idPrefix: 'plan_unmapped_bcs',
            depth: 2,
          ),
        );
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
        unmappedChildren.add(
          _buildBoundedContextNode(
            registry: registry,
            domain: domain,
            bc: bc,
            idPrefix: 'plan_unmapped_prod_bcs',
            depth: 2,
          ),
        );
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
      children.add(
        _buildBoundedContextNode(
          registry: registry,
          domain: domain,
          bc: bc,
          idPrefix: fnNodeId,
          depth: depth + 1,
        ),
      );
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
      children.add(
        _buildBoundedContextNode(
          registry: registry,
          domain: domain,
          bc: bc,
          idPrefix: prodNodeId,
          depth: depth + 1,
        ),
      );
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
      children.add(
        _buildApplicationNode(
          registry: registry,
          domain: domain,
          service: svc,
          parentBc: null,
          idPrefix: prodNodeId,
          depth: depth + 1,
        ),
      );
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
    required DomainCatalog catalog,
    required EnterpriseCapability cap,
    required String idPrefix,
    required int depth,
  }) {
    final subs = catalog.enterpriseCapabilities
        .where((c) => c.parentCapabilityId == cap.id)
        .toList();
    return PlanNode(
      id: '${idPrefix}_cap_${cap.id}',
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
            designTarget: PlanDesignTarget.contextMap,
            isUnlinked: sub.linkedBoundedContextIds.isEmpty,
          ),
      ],
    );
  }

  static PlanNode _buildBoundedContextNode({
    required _PlanBuildRegistry registry,
    required FunctionalDomain domain,
    required BoundedContext bc,
    required String idPrefix,
    required int depth,
    Set<String>? placedServiceIds,
  }) {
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
      bcChildren.add(
        _buildApplicationNode(
          registry: registry,
          domain: domain,
          service: svc,
          parentBc: bc,
          idPrefix: bcNodeId,
          depth: depth + 1,
        ),
      );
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
      badges: <String>[
        bc.strategicType.label,
        if (bc.exposedApis.isNotEmpty) '${bc.exposedApis.length} API',
        if (bc.publishedEvents.isNotEmpty) '${bc.publishedEvents.length} Evt',
      ],
      attributes: capabilityNames.isEmpty
          ? const <String>[]
          : <String>[for (final name in capabilityNames) 'Capability : $name'],
      designTarget: PlanDesignTarget.contextMap,
      isUnlinked: bc.systemIds.isEmpty,
      children: bcChildren,
    );
  }

  static PlanNode _buildApplicationNode({
    required _PlanBuildRegistry registry,
    required FunctionalDomain domain,
    required Microservice service,
    required BoundedContext? parentBc,
    required String idPrefix,
    required int depth,
  }) {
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
      protocolOrTech: tech,
      systemKind: service.kind,
      c4ContainerKind: linkedC4?.kind,
      domainId: domain.id,
      boundedContextId: parentBc?.id,
      serviceId: service.id,
      badges: <String>[
        service.kind.shortLabel,
        if (linkedC4 != null) 'C4',
        if (service.vendor.isNotEmpty) service.vendor,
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

  static List<PlanEdge> _buildEdges(_PlanBuildRegistry registry) {
    final catalog = registry.catalog;
    final edges = <PlanEdge>[];

    for (final rel in catalog.contextMapRelations) {
      final src = registry.bcNodeIds[rel.upstreamContextId];
      final dst = registry.bcNodeIds[rel.downstreamContextId];
      if (src == null || dst == null || src == dst) continue;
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

    for (final dep in catalog.contextDependencies) {
      final src =
          (dep.sourceServiceId != null
              ? registry.serviceNodeIds[dep.sourceServiceId]
              : null) ??
          registry.bcNodeIds[dep.sourceContextId];
      final dst =
          (dep.targetSystemId != null
              ? registry.serviceNodeIds[dep.targetSystemId]
              : null) ??
          (dep.targetContextId != null
              ? registry.bcNodeIds[dep.targetContextId]
              : null);
      if (src == null || dst == null || src == dst) continue;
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

    for (final rel in catalog.c4Architecture.relations) {
      final src =
          registry.actorNodeIds[rel.sourceId] ??
          registry.c4NodeIds[rel.sourceId] ??
          registry.c4ComponentNodeIds[rel.sourceId] ??
          registry.bcNodeIds[rel.sourceId];
      final dst =
          registry.actorNodeIds[rel.targetId] ??
          registry.c4NodeIds[rel.targetId] ??
          registry.c4ComponentNodeIds[rel.targetId] ??
          registry.bcNodeIds[rel.targetId];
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
    ArchitecturePlanFilter filter,
  ) {
    if (!filter.hasEdgeFilter) return edges;
    return edges.where((edge) {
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
              !filter.criticalities.contains(edge.criticality))) {
        return false;
      }
      return true;
    }).toList();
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

  static PlanNode _filterTree(
    PlanNode node, {
    required ArchitecturePlanFilter filter,
    required Set<String> matchingEdgeEndpoints,
    required bool hideEmptyContainers,
  }) {
    final query = filter.searchQuery.trim().toLowerCase();
    final bcIdsFilter = <String>{
      for (final id in filter.boundedContextIds)
        if (id.isNotEmpty) id,
    };
    final teamNorms = <String>{
      for (final t in filter.ownerTeams)
        if (t.trim().isNotEmpty) t.trim().toLowerCase(),
    };
    final filteredChildren = <PlanNode>[];
    for (final child in node.children) {
      final filtered = _filterTreeOrNull(
        child,
        filter: filter,
        query: query,
        bcIdsFilter: bcIdsFilter,
        teamNorms: teamNorms,
        matchingEdgeEndpoints: matchingEdgeEndpoints,
        hideEmptyContainers: hideEmptyContainers,
        inheritedBcMatch: false,
        inheritedStrategicMatch: false,
        inheritedTeamMatch: false,
        inheritedMaturityMatch: false,
        inheritedSystemKindMatch: false,
        inheritedC4KindMatch: false,
        inheritedNodeKindMatch: false,
        inheritedEdgeMatch: false,
        inheritedQueryMatch: false,
      );
      if (filtered != null) {
        filteredChildren.add(filtered);
      }
    }
    return _copyNodeWithChildren(node, filteredChildren);
  }

  static PlanNode? _filterTreeOrNull(
    PlanNode node, {
    required ArchitecturePlanFilter filter,
    required String query,
    required Set<String> bcIdsFilter,
    required Set<String> teamNorms,
    required Set<String> matchingEdgeEndpoints,
    required bool hideEmptyContainers,
    required bool inheritedBcMatch,
    required bool inheritedStrategicMatch,
    required bool inheritedTeamMatch,
    required bool inheritedMaturityMatch,
    required bool inheritedSystemKindMatch,
    required bool inheritedC4KindMatch,
    required bool inheritedNodeKindMatch,
    required bool inheritedEdgeMatch,
    required bool inheritedQueryMatch,
  }) {
    final hasBcFilter = bcIdsFilter.isNotEmpty;
    final bcMatch = !hasBcFilter
        ? true
        : (node.boundedContextId != null && node.boundedContextId!.isNotEmpty
              ? bcIdsFilter.contains(node.boundedContextId)
              : inheritedBcMatch);

    final strategicMatch = filter.strategicTypes.isEmpty
        ? true
        : (node.strategicType != null
              ? filter.strategicTypes.contains(node.strategicType)
              : inheritedStrategicMatch);

    final teamMatch = teamNorms.isEmpty
        ? true
        : (node.ownerTeam.trim().isNotEmpty
              ? teamNorms.contains(node.ownerTeam.trim().toLowerCase())
              : inheritedTeamMatch);

    final maturityMatch = filter.maturities.isEmpty
        ? true
        : (node.maturity != null
              ? filter.maturities.contains(node.maturity)
              : inheritedMaturityMatch);

    final systemKindMatch = filter.systemKinds.isEmpty
        ? true
        : (node.systemKind != null
              ? filter.systemKinds.contains(node.systemKind)
              : inheritedSystemKindMatch);

    final c4KindMatch = filter.c4ContainerKinds.isEmpty
        ? true
        : (node.c4ContainerKind != null
              ? filter.c4ContainerKinds.contains(node.c4ContainerKind)
              : inheritedC4KindMatch);

    final nodeKindMatch = filter.nodeKinds.isEmpty
        ? true
        : (filter.nodeKinds.contains(node.kind) || inheritedNodeKindMatch);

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

    final filteredChildren = <PlanNode>[];
    for (final child in node.children) {
      final kept = _filterTreeOrNull(
        child,
        filter: filter,
        query: query,
        bcIdsFilter: bcIdsFilter,
        teamNorms: teamNorms,
        matchingEdgeEndpoints: matchingEdgeEndpoints,
        hideEmptyContainers: hideEmptyContainers,
        inheritedBcMatch: hasBcFilter && bcMatch,
        inheritedStrategicMatch:
            filter.strategicTypes.isNotEmpty && strategicMatch,
        inheritedTeamMatch: teamNorms.isNotEmpty && teamMatch,
        inheritedMaturityMatch: filter.maturities.isNotEmpty && maturityMatch,
        inheritedSystemKindMatch:
            filter.systemKinds.isNotEmpty && systemKindMatch,
        inheritedC4KindMatch:
            filter.c4ContainerKinds.isNotEmpty && c4KindMatch,
        inheritedNodeKindMatch: filter.nodeKinds.isNotEmpty && nodeKindMatch,
        inheritedEdgeMatch: filter.hasEdgeFilter && edgeMatch,
        inheritedQueryMatch: query.isNotEmpty && queryMatch,
      );
      if (kept != null) {
        filteredChildren.add(kept);
      }
    }

    final isSelfMatch =
        bcMatch &&
        strategicMatch &&
        teamMatch &&
        maturityMatch &&
        systemKindMatch &&
        c4KindMatch &&
        nodeKindMatch &&
        unlinkedMatch &&
        edgeMatch &&
        queryMatch;

    if (hideEmptyContainers &&
        (node.kind == PlanNodeKind.domain ||
            node.kind == PlanNodeKind.capability ||
            node.kind == PlanNodeKind.businessFunction ||
            node.kind == PlanNodeKind.product ||
            node.kind == PlanNodeKind.boundedContext) &&
        filteredChildren.isEmpty &&
        node.attributes.isEmpty) {
      if (query.isEmpty || !isSelfMatch) {
        return null;
      }
    }

    if (!isSelfMatch && filteredChildren.isEmpty) {
      return null;
    }

    return _copyNodeWithChildren(node, filteredChildren);
  }

  static PlanNode _copyNodeWithChildren(
    PlanNode node,
    List<PlanNode> children,
  ) => PlanNode(
    id: node.id,
    kind: node.kind,
    title: node.title,
    subtitle: node.subtitle,
    code: node.code,
    description: node.description,
    depth: node.depth,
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
    designTarget: node.designTarget,
    isVirtual: node.isVirtual,
    isUnlinked: node.isUnlinked,
    children: children,
  );
}

class _PlanBuildRegistry {
  _PlanBuildRegistry({required this.catalog});

  final DomainCatalog catalog;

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
}
