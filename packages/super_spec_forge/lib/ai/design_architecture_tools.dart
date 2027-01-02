/// Implémentations des outils IA pour :
/// - Lot 1 : Business Capabilities, Context Map DDD, Bounded Contexts & Modèle C4,
/// - Lot 2 : Tâches récurrentes Run & diagrammes d'Ishikawa IT,
/// - Lot 3 : Introspection Design fine (Value Objects, Couche Domain, Use Cases
///   & Sagas, Endpoints entrants, Mappings sortants ACL, Design Frontend,
///   audit de navigation Frontend, Stacks techniques & Environnements)
/// ([ContextMapFocusSnapshot], [DesignArchitectureToolExecutor]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/architecture_decision_record.dart';
import '../models/architecture_plan_graph.dart';
import '../models/build_design_item.dart';
import '../models/build_tech_stack_profile.dart';
import '../models/business_object_model_preferences.dart';
import '../models/c4_architecture_spec.dart';
import '../models/collab/workshop_collab_session.dart';
import '../models/company_glossary.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_layer_spec.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/glossary_governance.dart';
import '../models/project_audit_spec.dart';
import '../models/run/run_recurring_task.dart';
import '../models/run/run_request.dart';
import '../models/spec_forge_project.dart';
import '../models/system_capability.dart';
import '../models/value_object_spec.dart';
import '../services/architecture_plan_builder.dart';
import '../services/context_map_coherence_analyzer.dart';
import '../services/context_map_sync_service.dart';
import '../services/contract_delivery_tracker.dart';
import '../services/frontend_navigation_diagnostics.dart';
import '../services/glossary_governance_analyzer.dart';
import '../services/project_audit_analyzer.dart';
import '../services/spec_design_drift_analyzer.dart';
import 'domain_contracts_ai.dart';

/// Instantané immuable de l'état de navigation et de filtres actifs dans
/// l'atelier « Urbanisation & Context Map ».
@immutable
class ContextMapFocusSnapshot {
  /// Construit un instantané de focus Context Map.
  const ContextMapFocusSnapshot({
    this.stageName = 'contextMap',
    this.focusedDomainId,
    this.selectedBoundedContextId,
    this.strategicTypeFilter,
    this.searchQuery = '',
  });

  /// Nom de l'étape active (`capabilityMap`, `boundedContexts`, `contextMap`,
  /// `applications`, `c4Model`).
  final String stageName;

  /// Identifiant du domaine filtré (`null` = tous les domaines).
  final String? focusedDomainId;

  /// Identifiant du Bounded Context sélectionné, le cas échéant.
  final String? selectedBoundedContextId;

  /// Filtre de classification stratégique actif (`null` = tous).
  final CapabilityStrategicType? strategicTypeFilter;

  /// Requête de recherche texte active dans l'atelier.
  final String searchQuery;

  /// Sérialise l'instantané pour le retour d'outil IA.
  Map<String, Object?> toJson() => <String, Object?>{
    'stage': stageName,
    'domainId': focusedDomainId,
    'boundedContextId': selectedBoundedContextId,
    'strategicType': strategicTypeFilter?.name,
    'searchQuery': searchQuery,
  };
}

/// Exécute les outils IA de cartographie d'architecture (Business Capabilities,
/// Context Map, C4), d'exploitation Run et d'introspection Design fine.
abstract final class DesignArchitectureToolExecutor {
  // ---------------------------------------------------------------------------
  // LOT 1 : Business Capabilities, Context Map DDD & Modèle C4
  // ---------------------------------------------------------------------------

  /// Exécute `list_business_capabilities`.
  static VibeToolResult executeListBusinessCapabilities({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainId'] ??
            call.arguments['domainCodeOrId'])
        ?.toString()
        .trim();
    final bcFilter = (call.arguments['boundedContextId'] ??
            call.arguments['boundedContextIdOrCode'])
        ?.toString()
        .trim();
    final parentFilter = (call.arguments['parentCapabilityId'] as String?)
        ?.trim();
    final strategicFilter = (call.arguments['strategicType'] as String?)
        ?.trim()
        .toLowerCase();
    final maturityFilter = (call.arguments['maturity'] as String?)
        ?.trim()
        .toLowerCase();
    final ownerFilter = _fold((call.arguments['ownerTeam'] as String?) ?? '');
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final includeInactive = call.arguments['includeInactive'] == true;

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final resolvedBc = _resolveBoundedContext(catalog, bcFilter);
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final bcById = <String, BoundedContext>{
      for (final bc in catalog.boundedContexts) bc.id: bc,
    };
    final capById = <String, EnterpriseCapability>{
      for (final c in catalog.enterpriseCapabilities) c.id: c,
    };
    final resolvedParent = (parentFilter == null || parentFilter.isEmpty)
        ? null
        : catalog.enterpriseCapabilities
              .where(
                (c) =>
                    c.id == parentFilter ||
                    c.code.toLowerCase() == parentFilter.toLowerCase() ||
                    _fold(c.name) == _fold(parentFilter),
              )
              .firstOrNull;

    final matched = <EnterpriseCapability>[];
    for (final cap in catalog.enterpriseCapabilities) {
      if (!includeInactive && !cap.isActive) continue;
      if (strategicFilter != null &&
          strategicFilter.isNotEmpty &&
          cap.strategicType.name.toLowerCase() != strategicFilter) {
        continue;
      }
      if (maturityFilter != null &&
          maturityFilter.isNotEmpty &&
          cap.maturity.name.toLowerCase() != maturityFilter) {
        continue;
      }
      if (ownerFilter.isNotEmpty && !_fold(cap.ownerTeam).contains(ownerFilter)) {
        continue;
      }
      if (resolvedParent != null && cap.parentCapabilityId != resolvedParent.id) {
        continue;
      }
      if (domainFilter != null && domainFilter.isNotEmpty) {
        if (resolvedDomain == null) continue;
        final matchesDom =
            cap.linkedDomainIds.contains(resolvedDomain.id) ||
            cap.linkedBoundedContextIds.any(
              (id) => bcById[id]?.domainId == resolvedDomain.id,
            );
        if (!matchesDom) continue;
      }
      if (bcFilter != null && bcFilter.isNotEmpty) {
        if (resolvedBc == null) continue;
        final matchesBc =
            cap.linkedBoundedContextIds.contains(resolvedBc.id) ||
            resolvedBc.capabilityIds.contains(cap.id);
        if (!matchesBc) continue;
      }
      if (query.isNotEmpty) {
        final hay = _fold(
          '${cap.id} ${cap.code} ${cap.name} ${cap.description} ${cap.ownerTeam}',
        );
        if (!hay.contains(query)) continue;
      }
      matched.add(cap);
    }

    Map<String, Object?> serializeCap(EnterpriseCapability cap) {
      final parent = cap.parentCapabilityId != null
          ? capById[cap.parentCapabilityId!]
          : null;
      final children = catalog.enterpriseCapabilities
          .where((c) => c.parentCapabilityId == cap.id)
          .toList();
      final linkedBcIds = <String>{
        ...cap.linkedBoundedContextIds,
        for (final bc in catalog.boundedContexts)
          if (bc.capabilityIds.contains(cap.id)) bc.id,
      };
      return <String, Object?>{
        'id': cap.id,
        'code': cap.code,
        'name': cap.name,
        'level': cap.isRoot ? 'L1' : 'L2',
        if (parent != null)
          'parent': <String, Object?>{
            'id': parent.id,
            'code': parent.code,
            'name': parent.name,
          },
        'strategicType': cap.strategicType.name,
        'maturity': cap.maturity.name,
        'ownerTeam': cap.ownerTeam,
        'description': cap.description,
        'isActive': cap.isActive,
        'linkedDomains': [
          for (final id in cap.linkedDomainIds)
            if (domainById[id] != null)
              <String, Object?>{
                'id': id,
                'code': domainById[id]!.domainCode,
                'name': domainById[id]!.name,
              },
        ],
        'linkedBoundedContexts': [
          for (final id in linkedBcIds)
            if (bcById[id] != null)
              <String, Object?>{
                'id': id,
                'code': bcById[id]!.code,
                'name': bcById[id]!.name,
                'ownerTeam': bcById[id]!.ownerTeam,
                'strategicType': bcById[id]!.strategicType.name,
              },
        ],
        'linkedSystemCapabilityIds': cap.linkedSystemCapabilityIds,
        'childCount': children.length,
        if (children.isNotEmpty)
          'childCodes': [for (final c in children) c.code],
      };
    }

    final l1Count = matched.where((c) => c.isRoot).length;
    final l2Count = matched.length - l1Count;

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'totalInCatalog': catalog.enterpriseCapabilities.length,
        'matchedCount': matched.length,
        'l1Count': l1Count,
        'l2Count': l2Count,
        'byStrategicType': <String, int>{
          for (final t in CapabilityStrategicType.values)
            t.name: matched.where((c) => c.strategicType == t).length,
        },
        'capabilities': [for (final c in matched) serializeCap(c)],
      },
    );
  }

  /// Exécute `get_context_map_overview`.
  static VibeToolResult executeGetContextMapOverview({
    required VibeToolCall call,
    required DomainCatalog catalog,
    ContextMapFocusSnapshot? focus,
  }) {
    final domainFilter = (call.arguments['domainId'] ??
            call.arguments['domainCodeOrId'])
        ?.toString()
        .trim();
    final strategicFilter = (call.arguments['strategicType'] as String?)
        ?.trim()
        .toLowerCase();
    final relationTypeFilter = (call.arguments['relationType'] as String?)
        ?.trim()
        .toLowerCase();
    final modeFilter = (call.arguments['dependencyMode'] as String?)
        ?.trim()
        .toLowerCase();
    final criticalityFilter = (call.arguments['criticality'] as String?)
        ?.trim()
        .toLowerCase();
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final includeInactive = call.arguments['includeInactive'] == true;

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final bcById = <String, BoundedContext>{
      for (final bc in catalog.boundedContexts) bc.id: bc,
    };
    final svcById = <String, Microservice>{
      for (final s in catalog.microservices) s.id: s,
    };

    final bcs = <BoundedContext>[
      for (final bc in catalog.boundedContexts)
        if ((includeInactive || bc.isActive) &&
            (domainFilter == null ||
                domainFilter.isEmpty ||
                (resolvedDomain != null && bc.domainId == resolvedDomain.id)) &&
            (strategicFilter == null ||
                strategicFilter.isEmpty ||
                bc.strategicType.name.toLowerCase() == strategicFilter) &&
            (query.isEmpty ||
                _fold(
                  '${bc.id} ${bc.code} ${bc.name} ${bc.ownerTeam} ${bc.description} ${bc.ubiquitousLanguageSummary}',
                ).contains(query)))
          bc,
    ];
    final bcIds = <String>{for (final bc in bcs) bc.id};

    final relations = <ContextMapRelation>[
      for (final rel in catalog.contextMapRelations)
        if ((domainFilter == null ||
                domainFilter.isEmpty ||
                bcIds.contains(rel.upstreamContextId) ||
                bcIds.contains(rel.downstreamContextId)) &&
            (relationTypeFilter == null ||
                relationTypeFilter.isEmpty ||
                rel.relationType.name.toLowerCase() == relationTypeFilter ||
                rel.relationType.shortCode.toLowerCase().contains(
                  relationTypeFilter,
                )) &&
            (modeFilter == null ||
                modeFilter.isEmpty ||
                rel.dependencyMode.name.toLowerCase() == modeFilter) &&
            (criticalityFilter == null ||
                criticalityFilter.isEmpty ||
                rel.criticality.name.toLowerCase() == criticalityFilter) &&
            (query.isEmpty ||
                _fold(
                  '${rel.id} ${rel.description} ${rel.protocol} ${rel.relationType.label} ${bcById[rel.upstreamContextId]?.name ?? ''} ${bcById[rel.downstreamContextId]?.name ?? ''}',
                ).contains(query)))
          rel,
    ];

    final dependencies = <ContextDependency>[
      for (final dep in catalog.contextDependencies)
        if ((domainFilter == null ||
                domainFilter.isEmpty ||
                bcIds.contains(dep.sourceContextId) ||
                (dep.targetContextId != null &&
                    bcIds.contains(dep.targetContextId))) &&
            (modeFilter == null ||
                modeFilter.isEmpty ||
                dep.mode.name.toLowerCase() == modeFilter) &&
            (criticalityFilter == null ||
                criticalityFilter.isEmpty ||
                dep.criticality.name.toLowerCase() == criticalityFilter) &&
            (query.isEmpty ||
                _fold(
                  '${dep.id} ${dep.protocol} ${dep.contractOrEvent} ${dep.description} ${bcById[dep.sourceContextId]?.name ?? ''} ${bcById[dep.targetContextId]?.name ?? ''} ${svcById[dep.targetSystemId]?.name ?? ''}',
                ).contains(query)))
          dep,
    ];

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        if (focus != null) 'activeFocus': focus.toJson(),
        'counts': <String, int>{
          'domains': catalog.domains.length,
          'enterpriseCapabilities': catalog.enterpriseCapabilities.length,
          'boundedContexts': bcs.length,
          'relations': relations.length,
          'dependencies': dependencies.length,
          'c4Actors': catalog.c4Architecture.actors.length,
          'c4Containers': catalog.c4Architecture.containers.length,
          'c4Relations': catalog.c4Architecture.relations.length,
        },
        'boundedContexts': [
          for (final bc in bcs)
            <String, Object?>{
              'id': bc.id,
              'code': bc.code,
              'name': bc.name,
              'domainId': bc.domainId,
              'domainName': domainById[bc.domainId]?.name ?? '',
              'ownerTeam': bc.ownerTeam,
              'strategicType': bc.strategicType.name,
              'systemsCount': bc.systemIds.length,
              'capabilitiesCount': bc.capabilityIds.length,
              'exposedApisCount': bc.exposedApis.length,
              'publishedEventsCount': bc.publishedEvents.length,
              'isActive': bc.isActive,
            },
        ],
        'relations': [
          for (final r in relations)
            <String, Object?>{
              'id': r.id,
              'upstreamContextId': r.upstreamContextId,
              'upstreamName': bcById[r.upstreamContextId]?.name ?? r.upstreamContextId,
              'downstreamContextId': r.downstreamContextId,
              'downstreamName':
                  bcById[r.downstreamContextId]?.name ?? r.downstreamContextId,
              'relationType': r.relationType.name,
              'shortCode': r.relationType.shortCode,
              'dependencyMode': r.dependencyMode.name,
              'criticality': r.criticality.name,
              if (r.protocol.isNotEmpty) 'protocol': r.protocol,
              if (r.description.isNotEmpty) 'description': r.description,
              if (r.consumedApis.isNotEmpty) 'consumedApis': r.consumedApis,
              if (r.consumedEvents.isNotEmpty)
                'consumedEvents': r.consumedEvents,
            },
        ],
        'dependencies': [
          for (final d in dependencies)
            <String, Object?>{
              'id': d.id,
              'sourceContextId': d.sourceContextId,
              'sourceContextName':
                  bcById[d.sourceContextId]?.name ?? d.sourceContextId,
              if (d.targetContextId != null)
                'targetContextId': d.targetContextId,
              if (d.targetContextId != null)
                'targetContextName':
                    bcById[d.targetContextId!]?.name ?? d.targetContextId!,
              if (d.targetSystemId != null) 'targetSystemId': d.targetSystemId,
              if (d.targetSystemId != null)
                'targetSystemName':
                    svcById[d.targetSystemId!]?.name ?? d.targetSystemId!,
              'mode': d.mode.name,
              'criticality': d.criticality.name,
              if (d.protocol.isNotEmpty) 'protocol': d.protocol,
              if (d.contractOrEvent.isNotEmpty)
                'contractOrEvent': d.contractOrEvent,
              if (d.description.isNotEmpty) 'description': d.description,
            },
        ],
      },
    );
  }

  /// Exécute `inspect_bounded_context`.
  static VibeToolResult executeInspectBoundedContext({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final key = (call.arguments['idOrCode'] ??
            call.arguments['boundedContextId'] ??
            call.arguments['code'])
        ?.toString()
        .trim();
    if (key == null || key.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "idOrCode" requis pour inspecter un Bounded Context.',
      );
    }
    final bc = _resolveBoundedContext(catalog, key);
    if (bc == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Bounded Context introuvable : "$key".',
      );
    }

    final domain = catalog.domains.where((d) => d.id == bc.domainId).firstOrNull;
    final svcById = <String, Microservice>{
      for (final s in catalog.microservices) s.id: s,
    };
    final bcById = <String, BoundedContext>{
      for (final other in catalog.boundedContexts) other.id: other,
    };
    final capById = <String, EnterpriseCapability>{
      for (final c in catalog.enterpriseCapabilities) c.id: c,
    };

    final linkedCapIds = <String>{
      ...bc.capabilityIds,
      for (final c in catalog.enterpriseCapabilities)
        if (c.linkedBoundedContextIds.contains(bc.id)) c.id,
    };

    final upstreamRelations = catalog.contextMapRelations
        .where((r) => r.downstreamContextId == bc.id)
        .toList();
    final downstreamRelations = catalog.contextMapRelations
        .where((r) => r.upstreamContextId == bc.id)
        .toList();
    final outboundDeps = catalog.contextDependencies
        .where((d) => d.sourceContextId == bc.id)
        .toList();
    final inboundDeps = catalog.contextDependencies
        .where((d) => d.targetContextId == bc.id)
        .toList();
    final c4Containers = catalog.c4Architecture.containers
        .where(
          (c) =>
              c.boundedContextId == bc.id ||
              (c.linkedMicroserviceId != null &&
                  bc.systemIds.contains(c.linkedMicroserviceId)),
        )
        .toList();

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'boundedContext': bc.toJson(),
        if (domain != null)
          'domain': <String, Object?>{
            'id': domain.id,
            'code': domain.domainCode,
            'name': domain.name,
          },
        'resolvedSystems': [
          for (final id in bc.systemIds)
            if (svcById[id] != null)
              <String, Object?>{
                'id': id,
                'code': svcById[id]!.serviceCode,
                'name': svcById[id]!.name,
                'kind': svcById[id]!.kind.name,
                if (svcById[id]!.vendor.isNotEmpty)
                  'vendor': svcById[id]!.vendor,
                'capabilitiesCount': svcById[id]!.capabilities.length,
              },
        ],
        'resolvedBusinessCapabilities': [
          for (final id in linkedCapIds)
            if (capById[id] != null)
              <String, Object?>{
                'id': id,
                'code': capById[id]!.code,
                'name': capById[id]!.name,
                'strategicType': capById[id]!.strategicType.name,
                'maturity': capById[id]!.maturity.name,
                'ownerTeam': capById[id]!.ownerTeam,
              },
        ],
        'upstreamRelations': [
          for (final r in upstreamRelations)
            <String, Object?>{
              ...r.toJson(),
              'upstreamName':
                  bcById[r.upstreamContextId]?.name ?? r.upstreamContextId,
            },
        ],
        'downstreamRelations': [
          for (final r in downstreamRelations)
            <String, Object?>{
              ...r.toJson(),
              'downstreamName':
                  bcById[r.downstreamContextId]?.name ?? r.downstreamContextId,
            },
        ],
        'outboundDependencies': [
          for (final d in outboundDeps)
            <String, Object?>{
              ...d.toJson(),
              if (d.targetContextId != null)
                'targetContextName':
                    bcById[d.targetContextId!]?.name ?? d.targetContextId!,
              if (d.targetSystemId != null)
                'targetSystemName':
                    svcById[d.targetSystemId!]?.name ?? d.targetSystemId!,
            },
        ],
        'inboundDependencies': [
          for (final d in inboundDeps)
            <String, Object?>{
              ...d.toJson(),
              'sourceContextName':
                  bcById[d.sourceContextId]?.name ?? d.sourceContextId,
            },
        ],
        'c4Containers': [for (final c in c4Containers) c.toJson()],
      },
    );
  }

  /// Exécute `get_c4_architecture`.
  static VibeToolResult executeGetC4Architecture({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainId'] ??
            call.arguments['domainCodeOrId'])
        ?.toString()
        .trim();
    final bcFilter = (call.arguments['boundedContextId'] ??
            call.arguments['boundedContextIdOrCode'])
        ?.toString()
        .trim();
    final kindFilter = (call.arguments['containerKind'] as String?)
        ?.trim()
        .toLowerCase();
    final query = _fold((call.arguments['query'] as String?) ?? '');

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final resolvedBc = _resolveBoundedContext(catalog, bcFilter);
    final bcById = <String, BoundedContext>{
      for (final bc in catalog.boundedContexts) bc.id: bc,
    };
    final svcById = <String, Microservice>{
      for (final s in catalog.microservices) s.id: s,
    };

    final c4 = catalog.c4Architecture;
    final containers = <C4ContainerNode>[
      for (final c in c4.containers)
        if ((kindFilter == null ||
                kindFilter.isEmpty ||
                c.kind.name.toLowerCase() == kindFilter) &&
            (bcFilter == null ||
                bcFilter.isEmpty ||
                (resolvedBc != null && c.boundedContextId == resolvedBc.id)) &&
            (domainFilter == null ||
                domainFilter.isEmpty ||
                (resolvedDomain != null &&
                    (bcById[c.boundedContextId]?.domainId == resolvedDomain.id ||
                        svcById[c.linkedMicroserviceId]?.domainId ==
                            resolvedDomain.id))) &&
            (query.isEmpty ||
                _fold(
                  '${c.id} ${c.name} ${c.technology} ${c.description}',
                ).contains(query)))
          c,
    ];
    final containerIds = <String>{for (final c in containers) c.id};
    final actors = <C4Actor>[
      for (final a in c4.actors)
        if (query.isEmpty ||
            _fold('${a.id} ${a.name} ${a.description} ${a.linkedPersonaName}')
                .contains(query))
          a,
    ];
    final filteredScope = (domainFilter != null && domainFilter.isNotEmpty) ||
        (bcFilter != null && bcFilter.isNotEmpty) ||
        (kindFilter != null && kindFilter.isNotEmpty);

    final relations = <C4Relation>[
      for (final r in c4.relations)
        if (!filteredScope ||
            containerIds.contains(r.sourceId) ||
            containerIds.contains(r.targetId) ||
            (resolvedBc != null &&
                (r.sourceId == resolvedBc.id || r.targetId == resolvedBc.id)))
          r,
    ];

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'actorsCount': actors.length,
        'containersCount': containers.length,
        'relationsCount': relations.length,
        'actors': [for (final a in actors) a.toJson()],
        'containers': [
          for (final c in containers)
            <String, Object?>{
              ...c.toJson(),
              if (c.boundedContextId != null &&
                  bcById[c.boundedContextId!] != null)
                'boundedContextName': bcById[c.boundedContextId!]!.name,
              if (c.linkedMicroserviceId != null &&
                  svcById[c.linkedMicroserviceId!] != null)
                'linkedServiceCode': svcById[c.linkedMicroserviceId!]!.serviceCode,
            },
        ],
        'relations': [for (final r in relations) r.toJson()],
      },
    );
  }

  /// Exécute `sync_context_map_from_catalog`.
  static Future<VibeToolResult> executeSyncContextMapFromCatalog({
    required VibeToolCall call,
    required DomainCatalog catalog,
    required SpecForgeProject? activeProject,
    Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
  }) async {
    final dryRun = call.arguments['dryRun'] == true;
    final result = ContextMapSyncService.syncFromCatalog(
      catalog,
      activeProject: activeProject,
    );
    var persisted = false;
    if (!dryRun && result.summary.hasChanges && onUpdateDomainCatalog != null) {
      await onUpdateDomainCatalog(result.catalog);
      persisted = true;
    }
    final s = result.summary;
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'dryRun': dryRun,
        'persisted': persisted,
        'hasChanges': s.hasChanges,
        'summary': s.describe(),
        'added': <String, int>{
          'boundedContexts': s.addedBoundedContexts,
          'capabilities': s.addedCapabilities,
          'apis': s.addedApis,
          'events': s.addedEvents,
          'dependencies': s.addedDependencies,
          'c4Actors': s.addedC4Actors,
          'c4Containers': s.addedC4Containers,
          'c4Relations': s.addedC4Relations,
          'total': s.totalAdded,
        },
        'resultingCounts': <String, int>{
          'enterpriseCapabilities':
              result.catalog.enterpriseCapabilities.length,
          'boundedContexts': result.catalog.boundedContexts.length,
          'relations': result.catalog.contextMapRelations.length,
          'dependencies': result.catalog.contextDependencies.length,
          'c4Actors': result.catalog.c4Architecture.actors.length,
          'c4Containers': result.catalog.c4Architecture.containers.length,
          'c4Relations': result.catalog.c4Architecture.relations.length,
        },
      },
    );
  }

  /// Exécute `run_context_map_coherence_audit`.
  static VibeToolResult executeRunContextMapCoherenceAudit({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final scopeFilter = (call.arguments['scope'] as String?)
        ?.trim()
        .toLowerCase();
    final severityFilter = (call.arguments['severity'] as String?)
        ?.trim()
        .toLowerCase();

    final allIssues = ContextMapCoherenceAnalyzer.analyze(catalog);
    final filtered = <ContextMapCoherenceIssue>[
      for (final issue in allIssues)
        if ((scopeFilter == null ||
                scopeFilter.isEmpty ||
                issue.scope.name.toLowerCase() == scopeFilter) &&
            (severityFilter == null ||
                severityFilter.isEmpty ||
                issue.severity.name.toLowerCase() == severityFilter))
          issue,
    ];

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'totalIssues': filtered.length,
        'errorCount': filtered
            .where((i) => i.severity == ContextMapIssueSeverity.error)
            .length,
        'warningCount': filtered
            .where((i) => i.severity == ContextMapIssueSeverity.warning)
            .length,
        'infoCount': filtered
            .where((i) => i.severity == ContextMapIssueSeverity.info)
            .length,
        'issues': [for (final i in filtered) i.toJson()],
      },
    );
  }

  /// Exécute `focus_context_map_item`.
  static VibeToolResult executeFocusContextMapItem({
    required VibeToolCall call,
    required DomainCatalog catalog,
    void Function({
      String? stageName,
      String? domainId,
      bool updateDomainId,
      String? boundedContextId,
      bool updateBoundedContextId,
      CapabilityStrategicType? strategicType,
      bool updateStrategicType,
      String? searchQuery,
      bool updateSearchQuery,
    })?
    onFocusContextMap,
  }) {
    if (onFocusContextMap == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Pilotage de l’atelier Context Map non disponible dans ce contexte.',
      );
    }

    const validStages = <String>{
      'capabilityMap',
      'boundedContexts',
      'contextMap',
      'applications',
      'c4Model',
    };
    final rawStage = (call.arguments['stage'] as String?)?.trim();
    String? stageName;
    if (rawStage != null && rawStage.isNotEmpty) {
      final matched = validStages
          .where((s) => s.toLowerCase() == rawStage.toLowerCase())
          .firstOrNull;
      if (matched == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Étape Context Map inconnue : "$rawStage". Valeurs autorisées : ${validStages.join(', ')}.',
        );
      }
      stageName = matched;
    }

    final hasDomainArg = call.arguments.containsKey('domainId');
    String? resolvedDomainId;
    if (hasDomainArg) {
      final rawDom = (call.arguments['domainId'] as String?)?.trim() ?? '';
      if (rawDom.isNotEmpty && rawDom.toLowerCase() != 'all') {
        final dom = _resolveDomain(catalog, rawDom);
        if (dom == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Domaine applicatif introuvable : "$rawDom".',
          );
        }
        resolvedDomainId = dom.id;
      }
    }

    final hasBcArg = call.arguments.containsKey('boundedContextId');
    String? resolvedBcId;
    if (hasBcArg) {
      final rawBc =
          (call.arguments['boundedContextId'] as String?)?.trim() ?? '';
      if (rawBc.isNotEmpty) {
        final bc = _resolveBoundedContext(catalog, rawBc);
        if (bc == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Bounded Context introuvable : "$rawBc".',
          );
        }
        resolvedBcId = bc.id;
      }
    }

    final hasStrategicArg = call.arguments.containsKey('strategicType');
    CapabilityStrategicType? resolvedStrategic;
    if (hasStrategicArg) {
      final rawType =
          (call.arguments['strategicType'] as String?)?.trim().toLowerCase() ??
          '';
      if (rawType.isNotEmpty && rawType != 'all') {
        resolvedStrategic = CapabilityStrategicType.values
            .where((t) => t.name.toLowerCase() == rawType)
            .firstOrNull;
        if (resolvedStrategic == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'Classification stratégique inconnue : "$rawType" (core, supporting, generic ou all).',
          );
        }
      }
    }

    final hasQueryArg = call.arguments.containsKey('searchQuery');
    final searchQuery = hasQueryArg
        ? ((call.arguments['searchQuery'] as String?) ?? '')
        : null;

    onFocusContextMap(
      stageName: stageName,
      domainId: resolvedDomainId,
      updateDomainId: hasDomainArg,
      boundedContextId: resolvedBcId,
      updateBoundedContextId: hasBcArg,
      strategicType: resolvedStrategic,
      updateStrategicType: hasStrategicArg,
      searchQuery: searchQuery,
      updateSearchQuery: hasQueryArg,
    );

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'applied': true,
        'stage': ?stageName,
        if (hasDomainArg) 'domainId': resolvedDomainId,
        if (hasBcArg) 'boundedContextId': resolvedBcId,
        if (hasStrategicArg) 'strategicType': resolvedStrategic?.name,
        if (hasQueryArg) 'searchQuery': searchQuery,
      },
    );
  }

  /// Exécute `get_interactive_plan_graph` : restitue l'état courant (mode de
  /// regroupement, profondeur L1–L6, filtres multi-sélection résolus, profil
  /// actif, focus de drill-down, sélection et parcours actif) ainsi que le
  /// graphe hiérarchique projeté (nœuds visibles, arêtes remontées façon
  /// IcePanel, parcours et profils sauvegardés) du visualiseur « Plan
  /// interactif du SI ».
  static VibeToolResult executeGetInteractivePlanGraph({
    required VibeToolCall call,
    required DomainCatalog catalog,
    ArchitecturePlanViewSnapshot? snapshot,
  }) {
    final profileArg = (call.arguments['profileIdOrName'] as String?)?.trim();
    final groupingOverrideRaw = (call.arguments['groupingMode'] as String?)
        ?.trim();
    final zoomOverrideRaw = call.arguments['zoomDepth'];
    final focusOverrideRaw = (call.arguments['focusNodeId'] as String?)?.trim();
    final includeAllDescendants =
        call.arguments['includeAllDescendants'] == true;
    final includeEdges = call.arguments['includeEdges'] != false;
    final includeFlows = call.arguments['includeFlows'] != false;
    final rawIncludeAttrs = call.arguments['includeAttributes'];
    final rawMaxNodes = call.arguments['maxNodes'];
    final maxNodes = rawMaxNodes is num
        ? rawMaxNodes.toInt().clamp(1, 1000)
        : 250;

    // 1. Résolution de la source (profil demandé > vue live > profil par défaut > défaut vierge)
    late final String source;
    late final PlanGroupingMode baseGroupingMode;
    late final PlanZoomDepth baseZoomDepth;
    late final ArchitecturePlanFilter baseFilters;
    String? baseActiveFlowId;
    String? baseFocusNodeId;
    String? baseSelectedNodeId;
    String? baseSelectedEdgeId;
    bool showEdges = true;
    bool hideEmptyContainers = false;
    bool inspectorVisible = true;
    double zoomScale = 1.0;
    PlanViewProfile? activeProfile;
    bool isProfileDirty = false;

    if (profileArg != null && profileArg.isNotEmpty) {
      final foldedArg = _fold(profileArg);
      final matchedProfile = catalog.planViewProfiles
          .where(
            (p) =>
                p.id == profileArg || _fold(p.name) == foldedArg,
          )
          .firstOrNull;
      if (matchedProfile == null) {
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          isError: true,
          data: <String, Object?>{
            'error':
                'Profil de vue Plan introuvable : « $profileArg ».',
            'availableProfiles': [
              for (final p in catalog.planViewProfiles)
                <String, Object?>{'id': p.id, 'name': p.name},
            ],
          },
        );
      }
      source = 'profile_override';
      activeProfile = matchedProfile;
      baseGroupingMode = matchedProfile.groupingMode;
      baseZoomDepth = matchedProfile.zoomDepth;
      baseFilters = matchedProfile.filters;
      baseActiveFlowId = matchedProfile.activeFlowId;
      baseFocusNodeId = matchedProfile.focusNodeId;
      showEdges = matchedProfile.showEdges;
      hideEmptyContainers = matchedProfile.hideEmptyContainers;
      inspectorVisible = matchedProfile.inspectorVisible;
      zoomScale = matchedProfile.zoomScale;
    } else if (snapshot != null && snapshot.isLive) {
      source = 'live_view';
      baseGroupingMode = snapshot.groupingMode;
      baseZoomDepth = snapshot.zoomDepth;
      baseFilters = snapshot.filters;
      baseActiveFlowId = snapshot.activeFlowId;
      baseFocusNodeId = snapshot.focusNodeId;
      baseSelectedNodeId = snapshot.selectedNodeId;
      baseSelectedEdgeId = snapshot.selectedEdgeId;
      showEdges = snapshot.showEdges;
      hideEmptyContainers = snapshot.hideEmptyContainers;
      inspectorVisible = snapshot.inspectorVisible;
      zoomScale = snapshot.zoomScale;
      if (snapshot.activeProfileId != null) {
        activeProfile = catalog.planViewProfiles
            .where((p) => p.id == snapshot.activeProfileId)
            .firstOrNull;
      }
      isProfileDirty = snapshot.isProfileDirty;
    } else {
      final defaultProfile = catalog.planViewProfiles
          .where((p) => p.isDefault)
          .firstOrNull;
      if (defaultProfile != null) {
        source = 'default_profile';
        activeProfile = defaultProfile;
        baseGroupingMode = defaultProfile.groupingMode;
        baseZoomDepth = defaultProfile.zoomDepth;
        baseFilters = defaultProfile.filters;
        baseActiveFlowId = defaultProfile.activeFlowId;
        baseFocusNodeId = defaultProfile.focusNodeId;
        showEdges = defaultProfile.showEdges;
        hideEmptyContainers = defaultProfile.hideEmptyContainers;
        inspectorVisible = defaultProfile.inspectorVisible;
        zoomScale = defaultProfile.zoomScale;
      } else {
        source = 'default_empty';
        baseGroupingMode = PlanGroupingMode.byCapability;
        baseZoomDepth = PlanZoomDepth.l1DomainsCapabilities;
        baseFilters = ArchitecturePlanFilter.empty;
      }
    }

    // 2. Surcharges optionnelles passées par l'appelant
    PlanGroupingMode effectiveGroupingMode = baseGroupingMode;
    if (groupingOverrideRaw != null && groupingOverrideRaw.isNotEmpty) {
      final matched = PlanGroupingMode.values
          .where(
            (m) =>
                m.name.toLowerCase() == groupingOverrideRaw.toLowerCase() ||
                _fold(m.label) == _fold(groupingOverrideRaw),
          )
          .firstOrNull;
      if (matched == null) {
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          isError: true,
          data: <String, Object?>{
            'error':
                'Mode de regroupement invalide : « $groupingOverrideRaw ».',
            'allowedValues': [for (final m in PlanGroupingMode.values) m.name],
          },
        );
      }
      effectiveGroupingMode = matched;
    }

    // Demander un regroupement centré sur les applications ouvre au moins L3 et
    // règle les doublons, comme le fait l'assistant IA du Plan.
    final opensOnApps =
        groupingOverrideRaw != null &&
        groupingOverrideRaw.isNotEmpty &&
        (effectiveGroupingMode == PlanGroupingMode.byCapabilityApps ||
            effectiveGroupingMode == PlanGroupingMode.byApplication);
    final requestedZoomDepth = zoomOverrideRaw != null
        ? PlanZoomDepth.fromJson(zoomOverrideRaw)
        : opensOnApps && baseZoomDepth.depth < PlanZoomDepth.l3Applications.depth
        ? PlanZoomDepth.l3Applications
        : baseZoomDepth;
    var effectiveFilters = baseFilters.sanitizedFor(catalog);
    if (opensOnApps) {
      effectiveFilters = effectiveFilters.copyWith(
        deduplicationMode:
            effectiveGroupingMode == PlanGroupingMode.byApplication
            ? PlanDeduplicationMode.uniqueCanonical
            : PlanDeduplicationMode.allowDuplicates,
      );
    }

    // 3. Construction du graphe projeté identique à ArchitecturePlanView
    final graph = ArchitecturePlanBuilder.build(
      catalog,
      groupingMode: effectiveGroupingMode,
      filter: effectiveFilters,
      hideEmptyContainers: hideEmptyContainers,
    );

    final targetFocusId =
        (focusOverrideRaw != null && focusOverrideRaw.isNotEmpty)
        ? focusOverrideRaw
        : baseFocusNodeId;
    final focusNode = graph.nodeById(targetFocusId) ?? graph.root;
    final minDepth = focusNode.minZoomDepthInside.clamp(
      1,
      PlanZoomDepth.values.length,
    );
    final effectiveZoomDepth = PlanZoomDepth.fromDepth(
      requestedZoomDepth.depth < minDepth ? minDepth : requestedZoomDepth.depth,
    );
    final includeAttributes = rawIncludeAttrs is bool
        ? rawIncludeAttrs
        : effectiveZoomDepth.depth >= PlanZoomDepth.l6DetailedSpecs.depth;

    final selectedNode = graph.nodeById(baseSelectedNodeId);
    final selectedEdge = baseSelectedEdgeId == null
        ? null
        : graph.edges.where((e) => e.id == baseSelectedEdgeId).firstOrNull;
    final activeFlow = baseActiveFlowId == null
        ? null
        : graph.flows.where((f) => f.id == baseActiveFlowId).firstOrNull;

    // 4. Sérialisation de la hiérarchie visible (jusqu'à effectiveZoomDepth ou complète)
    final maxVisibleDepth = includeAllDescendants
        ? 99
        : effectiveZoomDepth.depth;
    final visibleNodeIds = <String>{};
    final visibleNodesByKind = <String, int>{};
    var returnedNodesCount = 0;
    var truncated = false;

    int countTotalNodes(PlanNode node) {
      var total = 1;
      for (final child in node.children) {
        total += countTotalNodes(child);
      }
      return total;
    }

    int countVisibleSubtree(PlanNode node) {
      var total = 1;
      for (final child in node.childrenAt(maxVisibleDepth)) {
        total += countVisibleSubtree(child);
      }
      return total;
    }

    Map<String, Object?>? serializeNode(PlanNode node) {
      if (returnedNodesCount >= maxNodes) {
        truncated = true;
        return null;
      }
      returnedNodesCount++;
      visibleNodeIds.add(node.id);
      if (!node.isVirtual && node.kind != PlanNodeKind.enterprise) {
        visibleNodesByKind[node.kind.name] =
            (visibleNodesByKind[node.kind.name] ?? 0) + 1;
      }

      final isCollapsed =
          !includeAllDescendants &&
          node.children.isNotEmpty &&
          !node.isExpandedAt(maxVisibleDepth);
      final serializedChildren = <Map<String, Object?>>[];
      if (!isCollapsed) {
        for (final child in node.childrenAt(maxVisibleDepth)) {
          final entry = serializeNode(child);
          if (entry != null) {
            serializedChildren.add(entry);
          }
        }
      }

      final hiddenByKind = isCollapsed
          ? <String, int>{
              for (final e in node.countDescendantsByKind().entries)
                e.key.name: e.value,
            }
          : const <String, int>{};
      final occurrencesCount = graph
          .nodesByCanonicalKey(node.canonicalEntityKey)
          .length;

      return <String, Object?>{
        'id': node.id,
        if (occurrencesCount > 1) ...<String, Object?>{
          'canonicalKey': node.canonicalEntityKey,
          'occurrencesCount': occurrencesCount,
        },
        'kind': node.kind.name,
        'kindLabel': node.kind.label,
        'title': node.title,
        if (node.subtitle.isNotEmpty) 'subtitle': node.subtitle,
        if (node.code.isNotEmpty) 'code': node.code,
        'depth': node.depth,
        if (node.strategicType != null)
          'strategicType': node.strategicType!.name,
        if (node.maturity != null) 'maturity': node.maturity!.name,
        if (node.ownerTeam.isNotEmpty) 'ownerTeam': node.ownerTeam,
        if (node.protocolOrTech.isNotEmpty)
          'protocolOrTech': node.protocolOrTech,
        if (node.systemKind != null) 'systemKind': node.systemKind!.name,
        if (node.c4ContainerKind != null)
          'c4ContainerKind': node.c4ContainerKind!.name,
        if (node.badges.isNotEmpty) 'badges': node.badges,
        if (node.domainId != null) 'domainId': node.domainId,
        if (node.boundedContextId != null)
          'boundedContextId': node.boundedContextId,
        if (node.serviceId != null) 'serviceId': node.serviceId,
        if (node.isVirtual) 'isVirtual': true,
        if (node.isUnlinked) 'isUnlinked': true,
        if (includeAttributes && node.description.trim().isNotEmpty)
          'description': node.description.trim(),
        if (includeAttributes && node.attributes.isNotEmpty)
          'attributes': node.attributes,
        if (isCollapsed) ...<String, Object?>{
          'collapsed': true,
          'hiddenDescendantsCount': node.totalDescendantsCount,
          if (hiddenByKind.isNotEmpty) 'hiddenDescendantsByKind': hiddenByKind,
        },
        if (serializedChildren.isNotEmpty) 'children': serializedChildren,
      };
    }

    final hierarchyJson = serializeNode(focusNode);
    final totalNodesInFilteredGraph = countTotalNodes(graph.root);
    final visibleNodesCount = countVisibleSubtree(focusNode);

    // 5. Résolution des arêtes visibles (avec remontée IcePanel sur ancêtres visibles)
    final resolvedEdges = <Map<String, Object?>>[];
    if (includeEdges) {
      for (final edge in graph.edges) {
        final visibleSrc = graph.resolveVisibleEndpoint(
          edge.sourceNodeId,
          visibleNodeIds,
          stopAtRootId: focusNode.id,
        );
        final visibleTgt = graph.resolveVisibleEndpoint(
          edge.targetNodeId,
          visibleNodeIds,
          stopAtRootId: focusNode.id,
        );
        if (visibleSrc == null ||
            visibleTgt == null ||
            visibleSrc == visibleTgt) {
          continue;
        }
        // Évite les arêtes remontant toutes deux jusqu'à la racine de focus englobante
        if (visibleSrc == focusNode.id || visibleTgt == focusNode.id) {
          continue;
        }
        final rawSrcNode = graph.nodeById(edge.sourceNodeId);
        final rawTgtNode = graph.nodeById(edge.targetNodeId);
        final visSrcNode = graph.nodeById(visibleSrc);
        final visTgtNode = graph.nodeById(visibleTgt);
        resolvedEdges.add(<String, Object?>{
          'id': edge.id,
          'kind': edge.kind.name,
          'kindLabel': edge.kind.label,
          'label': edge.label,
          'sourceNodeId': edge.sourceNodeId,
          if (rawSrcNode != null) 'sourceTitle': rawSrcNode.title,
          'targetNodeId': edge.targetNodeId,
          if (rawTgtNode != null) 'targetTitle': rawTgtNode.title,
          'visibleSourceNodeId': visibleSrc,
          if (visSrcNode != null) 'visibleSourceTitle': visSrcNode.title,
          'visibleTargetNodeId': visibleTgt,
          if (visTgtNode != null) 'visibleTargetTitle': visTgtNode.title,
          'liftedToAncestor':
              visibleSrc != edge.sourceNodeId ||
              visibleTgt != edge.targetNodeId,
          if (edge.protocol.isNotEmpty) 'protocol': edge.protocol,
          if (edge.relationType != null)
            'relationType': edge.relationType!.name,
          if (edge.dependencyMode != null)
            'dependencyMode': edge.dependencyMode!.name,
          'criticality': edge.criticality.name,
          'isAsync': edge.isAsync,
          'isSymmetric': edge.isSymmetric,
          if (edge.description.trim().isNotEmpty)
            'description': edge.description.trim(),
        });
      }
    }

    // 6. Résolution lisible des filtres actifs
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final bcById = <String, BoundedContext>{
      for (final bc in catalog.boundedContexts) bc.id: bc,
    };

    Map<String, Object?> serializeBriefNode(PlanNode node) => <String, Object?>{
      'id': node.id,
      'kind': node.kind.name,
      'kindLabel': node.kind.label,
      'title': node.title,
      if (node.code.isNotEmpty) 'code': node.code,
      'depth': node.depth,
    };

    Map<String, Object?>? serializeActiveFlow(PlanFlowOverlay? flow) {
      if (flow == null) return null;
      return <String, Object?>{
        'id': flow.id,
        'title': flow.title,
        'kindLabel': flow.kindLabel,
        if (flow.domainId != null) 'domainId': flow.domainId,
        if (flow.description.trim().isNotEmpty)
          'description': flow.description.trim(),
        'steps': [
          for (final step in flow.steps)
            <String, Object?>{
              'stepNumber': step.stepNumber,
              'nodeId': step.nodeId,
              if (graph.nodeById(step.nodeId) != null)
                'nodeTitle': graph.nodeById(step.nodeId)!.title,
              'label': step.label,
              if (step.detail.isNotEmpty) 'detail': step.detail,
            },
        ],
      };
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'source': source,
        'viewState': <String, Object?>{
          'groupingMode': effectiveGroupingMode.name,
          'groupingModeLabel': effectiveGroupingMode.label,
          'zoomDepth': effectiveZoomDepth.shortLabel,
          'zoomDepthName': effectiveZoomDepth.name,
          'zoomDepthLabel': effectiveZoomDepth.label,
          'zoomDepthLevel': effectiveZoomDepth.depth,
          'showEdges': showEdges,
          'hideEmptyContainers': hideEmptyContainers,
          'inspectorVisible': inspectorVisible,
          'zoomScale': double.parse(zoomScale.toStringAsFixed(2)),
          'activeProfile': activeProfile != null
              ? <String, Object?>{
                  'id': activeProfile.id,
                  'name': activeProfile.name,
                  'isDefault': activeProfile.isDefault,
                  'isDirty': isProfileDirty,
                }
              : null,
          'focusNode': serializeBriefNode(focusNode),
          'breadcrumbs': [
            for (final crumb in graph.breadcrumbsTo(focusNode.id))
              serializeBriefNode(crumb),
          ],
          'selectedNode': selectedNode != null
              ? serializeBriefNode(selectedNode)
              : null,
          'selectedEdge': selectedEdge != null
              ? <String, Object?>{
                  'id': selectedEdge.id,
                  'kind': selectedEdge.kind.name,
                  'label': selectedEdge.label,
                  'sourceNodeId': selectedEdge.sourceNodeId,
                  'targetNodeId': selectedEdge.targetNodeId,
                }
              : null,
          'activeFlow': serializeActiveFlow(activeFlow),
        },
        'filters': <String, Object?>{
          'hasAnyFilter': effectiveFilters.hasAnyFilter,
          'activeCount': effectiveFilters.activeCount,
          'raw': effectiveFilters.toJson(),
          'resolved': <String, Object?>{
            if (effectiveFilters.searchQuery.trim().isNotEmpty)
              'searchQuery': effectiveFilters.searchQuery.trim(),
            if (effectiveFilters.domainIds.isNotEmpty)
              'domains': [
                for (final id in effectiveFilters.domainIds)
                  <String, Object?>{
                    'id': id,
                    if (domainById[id] != null)
                      'code': domainById[id]!.domainCode,
                    if (domainById[id] != null) 'name': domainById[id]!.name,
                  },
              ],
            if (effectiveFilters.boundedContextIds.isNotEmpty)
              'boundedContexts': [
                for (final id in effectiveFilters.boundedContextIds)
                  <String, Object?>{
                    'id': id,
                    if (bcById[id] != null) 'code': bcById[id]!.code,
                    if (bcById[id] != null) 'name': bcById[id]!.name,
                  },
              ],
            if (effectiveFilters.strategicTypes.isNotEmpty)
              'strategicTypes': [
                for (final t in CapabilityStrategicType.values)
                  if (effectiveFilters.strategicTypes.contains(t)) t.name,
              ],
            if (effectiveFilters.ownerTeams.isNotEmpty)
              'ownerTeams': effectiveFilters.ownerTeams.toList()..sort(),
            if (effectiveFilters.maturities.isNotEmpty)
              'maturities': [
                for (final m in CapabilityMaturity.values)
                  if (effectiveFilters.maturities.contains(m)) m.name,
              ],
            if (effectiveFilters.relationTypes.isNotEmpty)
              'relationTypes': [
                for (final r in DddRelationType.values)
                  if (effectiveFilters.relationTypes.contains(r)) r.name,
              ],
            if (effectiveFilters.dependencyModes.isNotEmpty)
              'dependencyModes': [
                for (final m in ContextDependencyMode.values)
                  if (effectiveFilters.dependencyModes.contains(m)) m.name,
              ],
            if (effectiveFilters.criticalities.isNotEmpty)
              'criticalities': [
                for (final c in ContextDependencyCriticality.values)
                  if (effectiveFilters.criticalities.contains(c)) c.name,
              ],
            if (effectiveFilters.systemKinds.isNotEmpty)
              'systemKinds': [
                for (final k in DomainSystemKind.values)
                  if (effectiveFilters.systemKinds.contains(k)) k.name,
              ],
            if (effectiveFilters.c4ContainerKinds.isNotEmpty)
              'c4ContainerKinds': [
                for (final k in C4ContainerKind.values)
                  if (effectiveFilters.c4ContainerKinds.contains(k)) k.name,
              ],
            if (effectiveFilters.nodeKinds.isNotEmpty)
              'nodeKinds': [
                for (final k in PlanNodeKind.values)
                  if (effectiveFilters.nodeKinds.contains(k)) k.name,
              ],
            'unlinkedOnly': effectiveFilters.unlinkedOnly,
          },
        },
        'summary': <String, Object?>{
          'totalNodesInFilteredGraph': totalNodesInFilteredGraph,
          'visibleNodesCount': visibleNodesCount,
          'returnedNodesCount': returnedNodesCount,
          'truncated': truncated,
          'visibleNodesByKind': visibleNodesByKind,
          'totalEdgesInFilteredGraph': graph.edges.length,
          'visibleEdgesCount': resolvedEdges.length,
          'availableFlowsCount': graph.flows.length,
          'savedProfilesCount': catalog.planViewProfiles.length,
        },
        'hierarchy': hierarchyJson,
        if (includeEdges) 'edges': resolvedEdges,
        if (includeFlows)
          'availableFlows': [
            for (final flow in graph.flows)
              <String, Object?>{
                'id': flow.id,
                'title': flow.title,
                'kindLabel': flow.kindLabel,
                'stepsCount': flow.steps.length,
                'isActive': activeFlow?.id == flow.id,
              },
          ],
        'savedProfiles': [
          for (final profile in catalog.planViewProfiles)
            <String, Object?>{
              'id': profile.id,
              'name': profile.name,
              if (profile.description.trim().isNotEmpty)
                'description': profile.description.trim(),
              'summary': profile.summaryLine,
              'isDefault': profile.isDefault,
              'isActive': activeProfile?.id == profile.id,
            },
        ],
      },
    );
  }

  // ---------------------------------------------------------------------------
  // LOT 2 : Exploitation Run (tâches récurrentes & Ishikawa IT)
  // ---------------------------------------------------------------------------

  /// Exécute `list_run_tasks`.
  static VibeToolResult executeListRunTasks({
    required VibeToolCall call,
    required RunCatalog runCatalog,
    required DomainCatalog domainCatalog,
  }) {
    final cadenceFilter = (call.arguments['cadence'] as String?)
        ?.trim()
        .toLowerCase();
    final priorityFilter = (call.arguments['priority'] as String?)
        ?.trim()
        .toLowerCase();
    final usageFilter = (call.arguments['usageKind'] as String?)
        ?.trim()
        .toLowerCase();
    final scopeLevelFilter = (call.arguments['scopeLevel'] as String?)
        ?.trim()
        .toLowerCase();
    final domainFilter = (call.arguments['domainId'] as String?)?.trim();
    final serviceFilter = (call.arguments['serviceId'] as String?)?.trim();
    final itLayerFilter = (call.arguments['itLayer'] as String?)
        ?.trim()
        .toLowerCase();
    final enabledOnly = call.arguments['enabled'] as bool?;
    final query = _fold((call.arguments['query'] as String?) ?? '');

    final resolvedDomain = _resolveDomain(domainCatalog, domainFilter);
    final resolvedService = _resolveService(domainCatalog, serviceFilter);

    final matched = <RunRecurringTask>[];
    for (final task in runCatalog.tasks) {
      if (enabledOnly != null && task.enabled != enabledOnly) continue;
      if (cadenceFilter != null &&
          cadenceFilter.isNotEmpty &&
          task.cadence.name.toLowerCase() != cadenceFilter) {
        continue;
      }
      if (priorityFilter != null &&
          priorityFilter.isNotEmpty &&
          task.priority.name.toLowerCase() != priorityFilter) {
        continue;
      }
      if (usageFilter != null &&
          usageFilter.isNotEmpty &&
          task.usage.kind.name.toLowerCase() != usageFilter) {
        continue;
      }
      if (scopeLevelFilter != null &&
          scopeLevelFilter.isNotEmpty &&
          task.scope.level.name.toLowerCase() != scopeLevelFilter) {
        continue;
      }
      if (domainFilter != null && domainFilter.isNotEmpty) {
        if (resolvedDomain == null ||
            !task.scope.domainIds.contains(resolvedDomain.id)) {
          continue;
        }
      }
      if (serviceFilter != null && serviceFilter.isNotEmpty) {
        if (resolvedService == null ||
            !task.scope.serviceIds.contains(resolvedService.id)) {
          continue;
        }
      }
      if (itLayerFilter != null &&
          itLayerFilter.isNotEmpty &&
          !task.scope.itLayers.any(
            (l) => l.name.toLowerCase() == itLayerFilter,
          )) {
        continue;
      }
      if (query.isNotEmpty) {
        final hay = _fold(
          '${task.id} ${task.code} ${task.title} ${task.description} ${task.usage.purposeSummary} ${task.ishikawa.problemEffect}',
        );
        if (!hay.contains(query)) continue;
      }
      matched.add(task);
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'totalCount': runCatalog.tasks.length,
        'matchedCount': matched.length,
        'tasks': [
          for (final t in matched)
            <String, Object?>{
              'id': t.id,
              'code': t.code,
              'title': t.title,
              'cadence': t.cadence.name,
              'scheduleExpression': t.scheduleExpression,
              'priority': t.priority.name,
              'enabled': t.enabled,
              'usageKind': t.usage.kind.name,
              'executionMode': t.usage.executionMode.name,
              'ownerRole': t.usage.ownerRole,
              'scopeLevel': t.scope.level.name,
              'itLayers': [for (final l in t.scope.itLayers) l.name],
              'ishikawaProblemEffect': t.ishikawa.problemEffect,
              'ishikawaActionsCount': t.ishikawa.nodes.length,
            },
        ],
      },
    );
  }

  /// Exécute `inspect_run_task`.
  static VibeToolResult executeInspectRunTask({
    required VibeToolCall call,
    required RunCatalog runCatalog,
    required DomainCatalog domainCatalog,
  }) {
    final key = (call.arguments['idOrCode'] ?? call.arguments['taskId'])
        ?.toString()
        .trim();
    if (key == null || key.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "idOrCode" requis pour inspecter une tâche Run.',
      );
    }
    final folded = _fold(key);
    final task = runCatalog.tasks
        .where(
          (t) =>
              t.id == key ||
              t.code.toLowerCase() == key.toLowerCase() ||
              _fold(t.title) == folded,
        )
        .firstOrNull ??
        runCatalog.tasks
            .where((t) => _fold(t.title).contains(folded))
            .firstOrNull;
    if (task == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Tâche Run introuvable : "$key".',
      );
    }

    final domainById = <String, FunctionalDomain>{
      for (final d in domainCatalog.domains) d.id: d,
    };
    final envById = <String, LogicalEnvironment>{
      for (final e in domainCatalog.environments) e.id: e,
    };
    final svcById = <String, Microservice>{
      for (final s in domainCatalog.microservices) s.id: s,
    };

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'task': task.toJson(),
        'resolvedScope': <String, Object?>{
          'domains': [
            for (final id in task.scope.domainIds)
              if (domainById[id] != null)
                <String, Object?>{
                  'id': id,
                  'code': domainById[id]!.domainCode,
                  'name': domainById[id]!.name,
                },
          ],
          'environments': [
            for (final id in task.scope.environmentIds)
              if (envById[id] != null)
                <String, Object?>{
                  'id': id,
                  'code': envById[id]!.environmentCode,
                  'name': envById[id]!.name,
                  'status': envById[id]!.status.name,
                },
          ],
          'services': [
            for (final id in task.scope.serviceIds)
              if (svcById[id] != null)
                <String, Object?>{
                  'id': id,
                  'code': svcById[id]!.serviceCode,
                  'name': svcById[id]!.name,
                  'kind': svcById[id]!.kind.name,
                },
          ],
        },
        'ishikawaByCategory': <String, Object?>{
          for (final cat in ItIshikawaCategory.values)
            if (task.ishikawa.nodesFor(cat).isNotEmpty)
              cat.name: [
                for (final n in task.ishikawa.nodesFor(cat)) n.toJson(),
              ],
        },
      },
    );
  }

  /// Exécute `list_run_requests`.
  static VibeToolResult executeListRunRequests({
    required VibeToolCall call,
    required RunCatalog runCatalog,
    required DomainCatalog domainCatalog,
  }) {
    final typeFilter = (call.arguments['type'] as String?)?.trim();
    final statusFilter = (call.arguments['status'] as String?)?.trim();
    final businessImpactFilter =
        (call.arguments['businessImpact'] as String?)?.trim();
    final technicalImpactFilter =
        (call.arguments['technicalImpact'] as String?)?.trim();
    final complexityFilter = (call.arguments['complexity'] as String?)?.trim();
    final riskFilter = (call.arguments['risk'] as String?)?.trim();
    final domainFilter = (call.arguments['domainId'] as String?)?.trim();
    final serviceFilter = (call.arguments['serviceId'] as String?)?.trim();
    final onlyBlocked = call.arguments['onlyBlocked'] == true;
    final onlySlaBreached = call.arguments['onlySlaBreached'] == true;
    final minStagnantDays = call.arguments['minStagnantDays'] is int
        ? call.arguments['minStagnantDays'] as int
        : null;
    final query = _fold((call.arguments['query'] as String?) ?? '');

    final resolvedDomain = _resolveDomain(domainCatalog, domainFilter);
    final resolvedService = _resolveService(domainCatalog, serviceFilter);

    final matched = <RunRequest>[];
    for (final req in runCatalog.requests) {
      if (onlyBlocked && !runCatalog.isRequestBlocked(req)) continue;
      if (onlySlaBreached && !req.isSlaBreached()) continue;
      if (minStagnantDays != null &&
          minStagnantDays > 0 &&
          !req.isStagnant(thresholdDays: minStagnantDays)) {
        continue;
      }
      if (typeFilter != null &&
          typeFilter.isNotEmpty &&
          req.type != RunRequestType.fromJson(typeFilter)) {
        continue;
      }
      if (statusFilter != null &&
          statusFilter.isNotEmpty &&
          req.status != RunRequestStatus.fromJson(statusFilter)) {
        continue;
      }
      if (businessImpactFilter != null &&
          businessImpactFilter.isNotEmpty &&
          req.impact.business != RunImpactLevel.fromJson(businessImpactFilter)) {
        continue;
      }
      if (technicalImpactFilter != null &&
          technicalImpactFilter.isNotEmpty &&
          req.impact.technical !=
              RunImpactLevel.fromJson(technicalImpactFilter)) {
        continue;
      }
      if (complexityFilter != null &&
          complexityFilter.isNotEmpty &&
          req.complexity != RunRequestLevel.fromJson(complexityFilter)) {
        continue;
      }
      if (riskFilter != null &&
          riskFilter.isNotEmpty &&
          req.risk != RunRequestLevel.fromJson(riskFilter)) {
        continue;
      }
      if (domainFilter != null && domainFilter.isNotEmpty) {
        if (resolvedDomain == null ||
            !req.scope.domainIds.contains(resolvedDomain.id)) {
          continue;
        }
      }
      if (serviceFilter != null && serviceFilter.isNotEmpty) {
        if (resolvedService == null ||
            !req.scope.serviceIds.contains(resolvedService.id)) {
          continue;
        }
      }
      if (query.isNotEmpty) {
        final hay = _fold(
          '${req.id} ${req.code} ${req.title} ${req.description} '
          '${req.triageNotes} ${req.requester} ${req.tags.join(' ')}',
        );
        if (!hay.contains(query)) continue;
      }
      matched.add(req);
    }

    matched.sort((a, b) => b.priorityScore.compareTo(a.priorityScore));

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'totalCount': runCatalog.requests.length,
        'openCount': runCatalog.openRequestsCount,
        'matchedCount': matched.length,
        'requests': [
          for (final r in matched)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'title': r.title,
              'type': r.type.name,
              'typeLabel': r.type.label,
              'status': r.status.name,
              'impact': r.impact.toJson(),
              'complexity': r.complexity.name,
              'risk': r.risk.name,
              'priorityScore': r.priorityScore,
              'requester': r.requester,
              'ownerRole': r.ownerRole,
              'scopeLevel': r.scope.level.name,
              'isBlocked': runCatalog.isRequestBlocked(r),
              'isSlaBreached': r.isSlaBreached(),
              'slaTargetHours': r.effectiveSlaTargetHours,
              'ageInStatus': RunRequest.formatShortDuration(
                r.ageInCurrentStatus(),
              ),
              'subtasksCompleted': r.completedSubtasksCount,
              'subtasksTotal': r.subtasks.length,
              'linkedRunTasksCount': r.links.runTaskIds.length,
              'linkedAdrsCount': r.links.adrIds.length,
            },
        ],
      },
    );
  }

  /// Exécute `inspect_run_request`.
  static VibeToolResult executeInspectRunRequest({
    required VibeToolCall call,
    required RunCatalog runCatalog,
    required DomainCatalog domainCatalog,
    AdrCatalog? adrCatalog,
  }) {
    final key = (call.arguments['idOrCode'] ?? call.arguments['requestId'])
        ?.toString()
        .trim();
    if (key == null || key.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "idOrCode" requis pour inspecter une demande Run.',
      );
    }
    final folded = _fold(key);
    final req = runCatalog.requests
            .where(
              (r) =>
                  r.id == key ||
                  r.code.toLowerCase() == key.toLowerCase() ||
                  _fold(r.title) == folded,
            )
            .firstOrNull ??
        runCatalog.requests
            .where((r) => _fold(r.title).contains(folded))
            .firstOrNull;
    if (req == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Demande Run introuvable : "$key".',
      );
    }

    final domainById = <String, FunctionalDomain>{
      for (final d in domainCatalog.domains) d.id: d,
    };
    final envById = <String, LogicalEnvironment>{
      for (final e in domainCatalog.environments) e.id: e,
    };
    final svcById = <String, Microservice>{
      for (final s in domainCatalog.microservices) s.id: s,
    };

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'request': req.toJson(),
        'priorityScore': req.priorityScore,
        'isBlocked': runCatalog.isRequestBlocked(req),
        'isSlaBreached': req.isSlaBreached(),
        'effectiveSlaTargetHours': req.effectiveSlaTargetHours,
        'ageInStatus': RunRequest.formatShortDuration(req.ageInCurrentStatus()),
        'resolvedScope': <String, Object?>{
          'domains': [
            for (final id in req.scope.domainIds)
              if (domainById[id] != null)
                <String, Object?>{
                  'id': id,
                  'code': domainById[id]!.domainCode,
                  'name': domainById[id]!.name,
                },
          ],
          'environments': [
            for (final id in req.scope.environmentIds)
              if (envById[id] != null)
                <String, Object?>{
                  'id': id,
                  'code': envById[id]!.environmentCode,
                  'name': envById[id]!.name,
                },
          ],
          'services': [
            for (final id in req.scope.serviceIds)
              if (svcById[id] != null)
                <String, Object?>{
                  'id': id,
                  'code': svcById[id]!.serviceCode,
                  'name': svcById[id]!.name,
                },
          ],
        },
        'resolvedLinks': <String, Object?>{
          'runTasks': [
            for (final id in req.links.runTaskIds)
              if (runCatalog.taskById(id) != null)
                <String, Object?>{
                  'id': id,
                  'code': runCatalog.taskById(id)!.code,
                  'title': runCatalog.taskById(id)!.title,
                },
          ],
          'adrs': [
            for (final id in req.links.adrIds)
              if (adrCatalog?.recordById(id) != null)
                <String, Object?>{
                  'id': id,
                  'code': adrCatalog!.recordById(id)!.code,
                  'title': adrCatalog.recordById(id)!.title,
                },
          ],
          'relations': [
            for (final rel in runCatalog.resolvedRelationsFor(req.id))
              <String, Object?>{
                'kind': rel.kind.name,
                'kindLabel': rel.kind.label,
                'targetId': rel.other.id,
                'targetCode': rel.other.code,
                'targetTitle': rel.other.title,
                'targetStatus': rel.other.status.name,
                'isIncoming': rel.isIncoming,
              },
          ],
          if (req.links.projectId != null) 'projectId': req.links.projectId,
          if (req.links.initiativeId != null)
            'initiativeId': req.links.initiativeId,
          if (req.links.externalRef.isNotEmpty)
            'externalRef': req.links.externalRef,
        },
      },
    );
  }

  // ---------------------------------------------------------------------------
  // LOT 3 : Introspection Design fine
  // ---------------------------------------------------------------------------

  /// Exécute `list_value_objects`.
  static VibeToolResult executeListValueObjects({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final scopeFilter =
        (call.arguments['scope'] as String?)?.trim().toLowerCase() ?? 'all';
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final kindFilter = (call.arguments['kind'] as String?)?.trim().toLowerCase();
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final includeDetails =
        call.arguments['includeDetails'] as bool? ?? query.isNotEmpty;

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final results = <Map<String, Object?>>[];

    void collect(
      List<ValueObjectSpec> items, {
      required String scope,
      FunctionalDomain? domain,
    }) {
      for (final vo in items) {
        if (kindFilter != null &&
            kindFilter.isNotEmpty &&
            vo.kind.name.toLowerCase() != kindFilter) {
          continue;
        }
        if (query.isNotEmpty) {
          final hay = _fold(
            '${vo.id} ${vo.technicalName} ${vo.name} ${vo.category} ${vo.description} ${vo.constraints}',
          );
          if (!hay.contains(query)) continue;
        }
        results.add(<String, Object?>{
          'scope': scope,
          if (domain != null) 'domainId': domain.id,
          if (domain != null) 'domainCode': domain.domainCode,
          if (domain != null) 'domainName': domain.name,
          if (includeDetails) ...vo.toJson() else ...<String, Object?>{
            'id': vo.id,
            'technicalName': vo.technicalName,
            'name': vo.name,
            'kind': vo.kind.name,
            'category': vo.category,
            'version': vo.version,
            if (vo.description.isNotEmpty) 'description': vo.description,
          },
        });
      }
    }

    if (scopeFilter == 'all' || scopeFilter == 'shared') {
      if (domainFilter == null || domainFilter.isEmpty) {
        collect(catalog.sharedValueObjects, scope: 'shared');
      }
    }
    if (scopeFilter == 'all' || scopeFilter == 'domain') {
      for (final domain in catalog.domains) {
        if (domainFilter != null &&
            domainFilter.isNotEmpty &&
            domain.id != resolvedDomain?.id) {
          continue;
        }
        collect(domain.valueObjects, scope: 'domain', domain: domain);
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'sharedCount': catalog.sharedValueObjects.length,
        'matchedCount': results.length,
        'valueObjects': results,
      },
    );
  }

  /// Exécute `inspect_domain_layer`.
  static VibeToolResult executeInspectDomainLayer({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final modelKey = (call.arguments['modelIdOrName'] ??
            call.arguments['objectIdOrName'])
        ?.toString()
        .trim();
    final tabFilter = (call.arguments['tab'] as String?)?.trim().toLowerCase();

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final candidateDomains = <FunctionalDomain>[
      for (final d in catalog.domains)
        if (domainFilter == null ||
            domainFilter.isEmpty ||
            d.id == resolvedDomain?.id)
          d,
    ];

    if (modelKey != null && modelKey.isNotEmpty) {
      final folded = _fold(modelKey);
      for (final domain in candidateDomains) {
        final contracts = domain.contracts;
        if (contracts == null) continue;
        for (final group in contracts.groups) {
          for (final entry in group.children) {
            final detail = contracts.details[entry.id];
            final tech = DomainContracts.technicalNameOf(entry);
            final title = detail?.title ?? '';
            final match =
                entry.id == modelKey ||
                _fold(entry.name) == folded ||
                _fold(tech) == folded ||
                (title.isNotEmpty && _fold(title) == folded);
            if (!match) continue;
            final layer =
                contracts.domainLayers[entry.id] ?? HexagonalDomainLayerSpec.empty;
            final businessRules = contracts.businessRulesFor(entry);
            final fullJson = <String, Object?>{
              if (businessRules.isNotEmpty)
                'businessRules': [
                  for (final r in businessRules) r.toJson(),
                ],
              ...layer.toJson(),
            };
            return VibeToolResult(
              callId: call.id,
              name: call.name,
              data: <String, Object?>{
                'domainId': domain.id,
                'domainCode': domain.domainCode,
                'domainName': domain.name,
                'entryId': entry.id,
                'technicalName': tech,
                'title': title.isNotEmpty ? title : entry.name,
                'type': entry.type,
                'counts': <String, int>{
                  'businessRules': businessRules.length,
                  'invariants': layer.invariants.length,
                  'stateChanges': layer.stateChanges.length,
                  'queries': layer.queries.length,
                  'policyServices': layer.policyServices.length,
                  'factories': layer.factories.length,
                  'domainEvents': layer.domainEvents.length,
                  'persistenceMethods': layer.persistencePolicy.portMethods.length,
                },
                'domainLayer': (tabFilter != null && tabFilter.isNotEmpty)
                    ? _filterDomainLayerTab(fullJson, tabFilter)
                    : fullJson,
              },
            );
          }
        }
      }
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Modèle Design introuvable : "$modelKey".',
      );
    }

    // Synthèse de tous les modèles disposant d'une couche Domain renseignée.
    final summaries = <Map<String, Object?>>[];
    for (final domain in candidateDomains) {
      final contracts = domain.contracts;
      if (contracts == null) continue;
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          final layer = contracts.domainLayers[entry.id];
          if (layer == null || layer.isEmpty) continue;
          final detail = contracts.details[entry.id];
          summaries.add(<String, Object?>{
            'domainId': domain.id,
            'domainCode': domain.domainCode,
            'domainName': domain.name,
            'entryId': entry.id,
            'technicalName': DomainContracts.technicalNameOf(entry),
            'title': (detail?.title.isNotEmpty ?? false)
                ? detail!.title
                : entry.name,
            'type': entry.type,
            'invariants': layer.invariants.length,
            'stateChanges': layer.stateChanges.length,
            'queries': layer.queries.length,
            'policyServices': layer.policyServices.length,
            'factories': layer.factories.length,
            'domainEvents': layer.domainEvents.length,
            'persistenceMethods': layer.persistencePolicy.portMethods.length,
            'repositoryPortName': layer.persistencePolicy.repositoryPortName,
          });
        }
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'count': summaries.length,
        'domainLayers': summaries,
      },
    );
  }

  /// Exécute `list_design_use_cases`.
  static VibeToolResult executeListDesignUseCases({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final idOrCode = (call.arguments['idOrCode'] as String?)?.trim();
    final kindRaw = (call.arguments['kind'] as String?)?.trim().toLowerCase() ?? 'all';
    final kind = switch (kindRaw) {
      'usecase' || 'use_case' || 'usecases' || 'uc' => 'useCase',
      'saga' || 'sagas' => 'saga',
      'cartography' || 'cartographie' || 'map' => 'cartography',
      _ => 'all',
    };
    final cqrsFilter = (call.arguments['cqrsType'] as String?)
        ?.trim()
        .toLowerCase();
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final includeDetails =
        call.arguments['includeDetails'] as bool? ??
        (idOrCode != null && idOrCode.isNotEmpty);

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final useCases = <Map<String, Object?>>[];
    final sagas = <Map<String, Object?>>[];
    final cartography = <Map<String, Object?>>[];

    final includeUseCases = kind == 'all' || kind == 'useCase';
    final includeSagas =
        (kind == 'all' && (cqrsFilter == null || cqrsFilter.isEmpty)) ||
        kind == 'saga';
    final includeCartography =
        (kind == 'all' &&
            (idOrCode == null || idOrCode.isEmpty) &&
            (cqrsFilter == null || cqrsFilter.isEmpty)) ||
        kind == 'cartography';

    for (final domain in catalog.domains) {
      if (domainFilter != null &&
          domainFilter.isNotEmpty &&
          domain.id != resolvedDomain?.id) {
        continue;
      }
      final spec = domain.useCaseOrchestration;
      if (spec == null) continue;

      if (includeUseCases) {
        for (final uc in spec.useCases) {
          if (idOrCode != null && idOrCode.isNotEmpty) {
            final k = _fold(idOrCode);
            if (uc.id != idOrCode &&
                _fold(uc.code) != k &&
                _fold(uc.name) != k &&
                _fold(uc.title) != k) {
              continue;
            }
          }
          if (cqrsFilter != null &&
              cqrsFilter.isNotEmpty &&
              uc.cqrsType.name.toLowerCase() != cqrsFilter) {
            continue;
          }
          if (query.isNotEmpty) {
            final hay = _fold(
              '${uc.id} ${uc.code} ${uc.name} ${uc.title} ${uc.boundedContext} ${uc.targetAggregate} ${uc.businessGoal} ${uc.inboundPort} ${uc.outboundPorts.join(' ')} ${uc.emittedEvents.join(' ')}',
            );
            if (!hay.contains(query)) continue;
          }
          useCases.add(<String, Object?>{
            'domainId': domain.id,
            'domainCode': domain.domainCode,
            'domainName': domain.name,
            if (includeDetails)
              ...uc.toJson()
            else
              ...<String, Object?>{
                'id': uc.id,
                'code': uc.code,
                'name': uc.name,
                'title': uc.title,
                'cqrsType': uc.cqrsType.name,
                'boundedContext': uc.boundedContext,
                'targetAggregate': uc.targetAggregate,
                'inboundPort': uc.inboundPort,
                'outboundPorts': uc.outboundPorts,
                'emittedEvents': uc.emittedEvents,
                'linkedSpecRefs': uc.linkedSpecRefs,
                'usedObjects': [for (final u in uc.usedObjects) u.toJson()],
              },
          });
        }
      }

      if (includeSagas) {
        for (final saga in spec.sagas) {
          if (idOrCode != null && idOrCode.isNotEmpty) {
            final k = _fold(idOrCode);
            if (saga.id != idOrCode &&
                _fold(saga.code) != k &&
                _fold(saga.name) != k &&
                _fold(saga.title) != k) {
              continue;
            }
          }
          if (query.isNotEmpty) {
            final hay = _fold(
              '${saga.id} ${saga.code} ${saga.name} ${saga.title} ${saga.boundedContexts.join(' ')} ${saga.triggerEventOrCommand}',
            );
            if (!hay.contains(query)) continue;
          }
          sagas.add(<String, Object?>{
            'domainId': domain.id,
            'domainCode': domain.domainCode,
            'domainName': domain.name,
            if (includeDetails)
              ...saga.toJson()
            else
              ...<String, Object?>{
                'id': saga.id,
                'code': saga.code,
                'name': saga.name,
                'title': saga.title,
                'coordinationMode': saga.coordinationMode.name,
                'boundedContexts': saga.boundedContexts,
                'triggerEventOrCommand': saga.triggerEventOrCommand,
                'compensationStepsCount': saga.compensationMatrix.length,
              },
          });
        }
      }

      if (includeCartography) {
        for (final entry in spec.cartography) {
          if (query.isNotEmpty) {
            final hay = _fold(
              '${entry.boundedContext} ${entry.description} ${entry.useCaseCodes.join(' ')} ${entry.sagaCodes.join(' ')} ${entry.notes}',
            );
            if (!hay.contains(query)) continue;
          }
          cartography.add(<String, Object?>{
            'domainId': domain.id,
            'domainCode': domain.domainCode,
            'domainName': domain.name,
            ...entry.toJson(),
          });
        }
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'kind': kind,
        'useCasesCount': useCases.length,
        'sagasCount': sagas.length,
        'cartographyCount': cartography.length,
        'useCases': useCases,
        'sagas': sagas,
        if (cartography.isNotEmpty || kind == 'cartography')
          'cartography': cartography,
      },
    );
  }

  /// Exécute `list_design_endpoints`.
  static VibeToolResult executeListDesignEndpoints({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final methodFilter = (call.arguments['method'] as String?)
        ?.trim()
        .toUpperCase();
    final groupFilter = _fold((call.arguments['group'] as String?) ?? '');
    final serviceFilter = (call.arguments['serviceIdOrCode'] as String?)?.trim();
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final includeSchemas = call.arguments['includeSchemas'] == true;

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final resolvedService = _resolveService(catalog, serviceFilter);
    final svcById = <String, Microservice>{
      for (final s in catalog.microservices) s.id: s,
    };

    final items = <Map<String, Object?>>[];
    for (final domain in catalog.domains) {
      if (domainFilter != null &&
          domainFilter.isNotEmpty &&
          domain.id != resolvedDomain?.id) {
        continue;
      }
      final inbound = domain.inboundEndpoints;
      if (inbound == null) continue;

      void visit(JsonNode node, String groupName) {
        final method = DomainInboundEndpoints.methodOf(node);
        final path = DomainInboundEndpoints.pathOf(node);
        final details = inbound.detailsFor(node.id);
        final isAsync = DomainInboundEndpoints.isAsyncEndpoint(node);
        final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(node);

        if (methodFilter != null &&
            methodFilter.isNotEmpty &&
            method.toUpperCase() != methodFilter) {
          return;
        }
        if (groupFilter.isNotEmpty && !_fold(groupName).contains(groupFilter)) {
          return;
        }
        if (serviceFilter != null && serviceFilter.isNotEmpty) {
          if (resolvedService == null ||
              details.serviceId != resolvedService.id) {
            return;
          }
        }
        if (query.isNotEmpty) {
          final hay = _fold(
            '$groupName $method $path ${details.title} ${details.operationId} ${details.description} ${details.messageName}',
          );
          if (!hay.contains(query)) return;
        }
        items.add(<String, Object?>{
          'domainId': domain.id,
          'domainCode': domain.domainCode,
          'domainName': domain.name,
          'id': node.id,
          'group': groupName,
          'kind': isAsync ? 'asyncapi' : (isGraphQl ? 'graphql' : 'rest'),
          'method': method,
          'path': path,
          if (isGraphQl) 'graphqlEndpoint': details.effectiveGraphQlEndpoint,
          'title': details.title,
          'operationId': details.operationId,
          'version': details.version,
          'security': details.security,
          'deprecated': details.deprecated,
          if (details.serviceId != null) 'serviceId': details.serviceId,
          if (details.serviceId != null && svcById[details.serviceId!] != null)
            'serviceCode': svcById[details.serviceId!]!.serviceCode,
          if (isAsync) 'asyncProtocol': details.asyncProtocol,
          if (isAsync && details.messageName.isNotEmpty)
            'messageName': details.messageName,
          if (details.description.isNotEmpty) 'description': details.description,
          if (details.linkedUseCaseIds.isNotEmpty)
            'linkedUseCaseIds': details.linkedUseCaseIds,
          if (details.linkedBusinessRuleIds.isNotEmpty)
            'linkedBusinessRuleIds': details.linkedBusinessRuleIds,
          if (includeSchemas) 'requestSource': details.requestSource,
          if (includeSchemas) 'responsesSource': details.responsesSource,
        });
      }

      for (final root in inbound.roots) {
        if (DomainInboundEndpoints.isEndpoint(root)) {
          visit(root, '');
        } else {
          for (final child in root.children) {
            if (DomainInboundEndpoints.isEndpoint(child)) {
              visit(child, root.name);
            }
          }
        }
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'count': items.length,
        'endpoints': items,
      },
    );
  }

  /// Exécute `list_design_outbound_mappings`.
  static VibeToolResult executeListDesignOutboundMappings({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final targetServiceFilter = (call.arguments['targetService'] as String?)
        ?.trim();
    final methodFilter = (call.arguments['method'] as String?)
        ?.trim()
        .toUpperCase();
    final groupFilter = _fold((call.arguments['group'] as String?) ?? '');
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final includeMappings = call.arguments['includeMappings'] == true;

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final resolvedTarget = _resolveService(catalog, targetServiceFilter);
    final svcById = <String, Microservice>{
      for (final s in catalog.microservices) s.id: s,
    };

    final items = <Map<String, Object?>>[];
    for (final domain in catalog.domains) {
      if (domainFilter != null &&
          domainFilter.isNotEmpty &&
          domain.id != resolvedDomain?.id) {
        continue;
      }
      final outbound = domain.outboundMappings;
      if (outbound == null) continue;

      void visit(JsonNode node, String groupName) {
        final method = DomainOutboundMappings.methodOf(node);
        final path = DomainOutboundMappings.pathOf(node);
        final details = outbound.detailsFor(node.id);
        final isAsync = DomainOutboundMappings.isAsyncCall(node);
        final isGraphQl = DomainOutboundMappings.isGraphQlCall(node);

        if (methodFilter != null &&
            methodFilter.isNotEmpty &&
            method.toUpperCase() != methodFilter) {
          return;
        }
        if (groupFilter.isNotEmpty && !_fold(groupName).contains(groupFilter)) {
          return;
        }
        if (targetServiceFilter != null && targetServiceFilter.isNotEmpty) {
          if (resolvedTarget == null ||
              details.targetServiceId != resolvedTarget.id) {
            return;
          }
        }
        if (query.isNotEmpty) {
          final targetName = svcById[details.targetServiceId]?.name ?? '';
          final hay = _fold(
            '$groupName $method $path ${details.title} ${details.operationId} ${details.outboundPortName} ${details.outboundPortMethod} $targetName ${details.description}',
          );
          if (!hay.contains(query)) return;
        }
        items.add(<String, Object?>{
          'domainId': domain.id,
          'domainCode': domain.domainCode,
          'domainName': domain.name,
          'id': node.id,
          'group': groupName,
          'kind': isAsync ? 'asyncapi' : (isGraphQl ? 'graphql' : 'rest'),
          'method': method,
          'path': path,
          if (isGraphQl) 'graphqlEndpoint': details.effectiveGraphQlEndpoint,
          'title': details.title,
          'operationId': details.operationId,
          'outboundPortName': details.outboundPortName,
          'outboundPortMethod': details.outboundPortMethod,
          if (details.targetServiceId != null)
            'targetServiceId': details.targetServiceId,
          if (details.targetServiceId != null &&
              svcById[details.targetServiceId!] != null)
            'targetServiceName': svcById[details.targetServiceId!]!.name,
          if (isAsync) 'asyncProtocol': details.asyncProtocol,
          'requestMappingsCount': details.requestMappings.length,
          'responseMappingsCount': details.responseMappings.length,
          'errorMappingsCount': details.errorMappings.length,
          if (details.linkedUseCaseIds.isNotEmpty)
            'linkedUseCaseIds': details.linkedUseCaseIds,
          if (details.linkedBusinessRuleIds.isNotEmpty)
            'linkedBusinessRuleIds': details.linkedBusinessRuleIds,
          'resilience': details.resilience.toJson(),
          if (includeMappings)
            'requestMappings': [
              for (final m in details.requestMappings) m.toJson(),
            ],
          if (includeMappings)
            'responseMappings': [
              for (final m in details.responseMappings) m.toJson(),
            ],
          if (includeMappings)
            'errorMappings': [
              for (final e in details.errorMappings) e.toJson(),
            ],
        });
      }

      for (final root in outbound.roots) {
        if (DomainOutboundMappings.isCall(root)) {
          visit(root, '');
        } else {
          for (final child in root.children) {
            if (DomainOutboundMappings.isCall(child)) {
              visit(child, root.name);
            }
          }
        }
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'count': items.length,
        'outboundCalls': items,
      },
    );
  }

  /// Exécute `get_frontend_design_overview`.
  static VibeToolResult executeGetFrontendDesignOverview({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final section =
        (call.arguments['section'] as String?)?.trim().toLowerCase() ?? 'all';
    final appFilter = (call.arguments['applicationId'] as String?)?.trim();
    final idOrName = (call.arguments['idOrName'] as String?)?.trim();
    final query = _fold((call.arguments['query'] as String?) ?? '');

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final resolvedApp = _resolveService(catalog, appFilter);
    final effectiveAppId = resolvedApp?.id ??
        ((appFilter != null && appFilter.isNotEmpty) ? appFilter : null);

    final domainsData = <Map<String, Object?>>[];
    for (final domain in catalog.domains) {
      if (domainFilter != null &&
          domainFilter.isNotEmpty &&
          domain.id != resolvedDomain?.id) {
        continue;
      }
      final spec = domain.frontendDesign;
      if (spec == null) continue;

      final screens = spec.screensForApplication(effectiveAppId).where((s) {
        if (idOrName != null && idOrName.isNotEmpty) {
          final k = _fold(idOrName);
          return s.id == idOrName ||
              _fold(s.code) == k ||
              _fold(s.technicalName) == k ||
              _fold(s.name) == k;
        }
        if (query.isEmpty) return true;
        return _fold('${s.code} ${s.technicalName} ${s.name} ${s.routePath}')
            .contains(query);
      }).toList();

      final components = spec.components
          .where((c) => effectiveAppId == null || c.applicationId == effectiveAppId)
          .where((c) {
            if (idOrName != null && idOrName.isNotEmpty) {
              final k = _fold(idOrName);
              return c.id == idOrName ||
                  _fold(c.technicalName) == k ||
                  _fold(c.name) == k;
            }
            if (query.isEmpty) return true;
            return _fold('${c.technicalName} ${c.name} ${c.description}')
                .contains(query);
          })
          .toList();

      final nav = spec.navigation;
      final shells = nav.shellsForApplication(effectiveAppId);
      final routes = nav.routesForApplication(effectiveAppId);
      final guards = nav.guardsForApplication(effectiveAppId);
      final deepLinks = nav.deepLinksForApplication(effectiveAppId);

      final detailed = idOrName != null && idOrName.isNotEmpty;
      final entry = <String, Object?>{
        'domainId': domain.id,
        'domainCode': domain.domainCode,
        'domainName': domain.name,
        'counts': <String, int>{
          'components': components.length,
          'screens': screens.length,
          'shells': shells.length,
          'routes': routes.length,
          'guards': guards.length,
          'deepLinks': deepLinks.length,
        },
        if (section == 'all' || section == 'tokens')
          'tokens': spec.tokens.toJson(),
        if (section == 'all' || section == 'components')
          'components': [
            for (final c in components)
              if (detailed)
                c.toJson()
              else
                <String, Object?>{
                  'id': c.id,
                  'technicalName': c.technicalName,
                  'name': c.name,
                  'atomicLevel': c.atomicLevel.name,
                  'version': c.version,
                  'propsCount': c.props.length,
                  'variants': c.variants,
                },
          ],
        if (section == 'all' || section == 'screens')
          'screens': [
            for (final s in screens)
              if (detailed)
                s.toJson()
              else
                <String, Object?>{
                  'id': s.id,
                  'code': s.code,
                  'technicalName': s.technicalName,
                  'name': s.name,
                  'routePath': s.routePath,
                  'pattern': s.pattern.name,
                  'slotsCount': s.slots.length,
                  'formFieldsCount': s.formFields.length,
                  'apiCallsCount': s.apiCalls.length,
                  if (s.sourceUxScreenId.isNotEmpty)
                    'sourceUxScreenId': s.sourceUxScreenId,
                },
          ],
        if (section == 'all' || section == 'navigation')
          'navigation': <String, Object?>{
            'shells': [for (final sh in shells) sh.toJson()],
            'routes': [for (final r in routes) r.toJson()],
            'guards': [for (final g in guards) g.toJson()],
            'deepLinks': [for (final dl in deepLinks) dl.toJson()],
            'errorPolicy': nav.errorPolicy.toJson(),
          },
      };
      domainsData.add(entry);
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'domainsCount': domainsData.length,
        'domains': domainsData,
      },
    );
  }

  /// Exécute `run_frontend_navigation_audit`.
  static VibeToolResult executeRunFrontendNavigationAudit({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final appFilter = (call.arguments['applicationId'] as String?)?.trim();
    final severityFilter = (call.arguments['severity'] as String?)
        ?.trim()
        .toLowerCase();

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final resolvedApp = _resolveService(catalog, appFilter);
    final effectiveAppId = resolvedApp?.id ??
        ((appFilter != null && appFilter.isNotEmpty) ? appFilter : null);

    final issues = <Map<String, Object?>>[];
    var errorCount = 0;
    var warningCount = 0;
    var infoCount = 0;

    for (final domain in catalog.domains) {
      if (domainFilter != null &&
          domainFilter.isNotEmpty &&
          domain.id != resolvedDomain?.id) {
        continue;
      }
      final spec = domain.frontendDesign;
      if (spec == null) continue;
      final diags = FrontendNavigationDiagnostics.analyze(
        spec,
        targetApplicationId: effectiveAppId,
      );
      for (final d in diags) {
        if (severityFilter != null &&
            severityFilter.isNotEmpty &&
            d.severity.name.toLowerCase() != severityFilter) {
          continue;
        }
        switch (d.severity) {
          case FrontendNavigationDiagnosticSeverity.error:
            errorCount++;
          case FrontendNavigationDiagnosticSeverity.warning:
            warningCount++;
          case FrontendNavigationDiagnosticSeverity.info:
            infoCount++;
        }
        issues.add(<String, Object?>{
          'domainId': domain.id,
          'domainCode': domain.domainCode,
          'domainName': domain.name,
          'code': d.code,
          'severity': d.severity.name,
          'message': d.message,
          if (d.targetId.isNotEmpty) 'targetId': d.targetId,
          'tabIndex': d.tabIndex,
        });
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'totalIssues': issues.length,
        'errorCount': errorCount,
        'warningCount': warningCount,
        'infoCount': infoCount,
        'issues': issues,
      },
    );
  }

  /// Exécute `list_tech_stacks_and_environments`.
  static VibeToolResult executeListTechStacksAndEnvironments({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final stackTypeFilter = (call.arguments['stackType'] as String?)
        ?.trim()
        .toLowerCase();
    final envStatusFilter = (call.arguments['environmentStatus'] as String?)
        ?.trim()
        .toLowerCase();

    final resolvedDomain = _resolveDomain(catalog, domainFilter);
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };

    final stacks = <BuildTechStackProfile>[
      for (final s in catalog.techStacks)
        if (stackTypeFilter == null ||
            stackTypeFilter.isEmpty ||
            s.stackType.name.toLowerCase() == stackTypeFilter ||
            s.stackType.slug.toLowerCase() == stackTypeFilter)
          s,
    ];

    final envs = <LogicalEnvironment>[
      for (final e in catalog.environments)
        if ((domainFilter == null ||
                domainFilter.isEmpty ||
                (resolvedDomain != null && e.domainId == resolvedDomain.id)) &&
            (envStatusFilter == null ||
                envStatusFilter.isEmpty ||
                e.status.name.toLowerCase() == envStatusFilter))
          e,
    ];

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'techStacksCount': stacks.length,
        'environmentsCount': envs.length,
        'techStacks': [
          for (final s in stacks)
            <String, Object?>{
              'id': s.id,
              'code': s.code,
              'name': s.name,
              'stackType': s.stackType.name,
              'stackTypeLabel': s.stackType.label,
              'description': s.description,
              'technicalStack': s.technicalStack,
              'buildLayers': [
                for (final sec in s.stackType.sections) sec.name,
              ],
            },
        ],
        'environments': [
          for (final e in envs)
            <String, Object?>{
              'id': e.id,
              'domainId': e.domainId,
              'domainCode': domainById[e.domainId]?.domainCode ?? '',
              'domainName': domainById[e.domainId]?.name ?? '',
              'code': e.environmentCode,
              'name': e.name,
              'status': e.status.name,
              if (e.description.isNotEmpty) 'description': e.description,
            },
        ],
      },
    );
  }

  // ---------------------------------------------------------------------------
  // LOT 4 : Catalogue « Modèles & Contrats » (inspection, audit, états)
  // ---------------------------------------------------------------------------

  /// Exécute `inspect_domain_contracts_catalog`.
  static VibeToolResult executeInspectDomainContractsCatalog({
    required VibeToolCall call,
    required DomainCatalog catalog,
    String? activeDomainId,
    SpecForgeProject? activeProject,
  }) {
    final domainKey =
        (call.arguments['domainCodeOrId'] ?? call.arguments['domainId'])
            ?.toString()
            .trim();
    final domain =
        _resolveDomain(catalog, domainKey) ??
        _resolveDomain(catalog, activeDomainId) ??
        catalog.domains.firstOrNull;
    if (domain == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun domaine applicatif disponible dans le catalogue.',
      );
    }

    final contracts = domain.contracts ?? DomainContracts.empty;
    final backendServices = catalog.backendServicesForDomain(domain.id);
    final serviceById = <String, Microservice>{
      for (final s in backendServices) s.id: s,
    };
    final driftReport = activeProject == null
        ? null
        : SpecDesignDriftAnalyzer.analyzeDomain(
            project: activeProject,
            domain: domain,
            catalog: catalog,
          );

    final groupFilter = (call.arguments['group'] as String?)
        ?.trim()
        .toLowerCase();
    final typeFilter = (call.arguments['type'] as String?)
        ?.trim()
        .toLowerCase();
    final serviceFilterRaw =
        (call.arguments['serviceIdOrCode'] ?? call.arguments['service'])
            ?.toString()
            .trim();
    final stageFilter = DomainContractsAiAgent.parseStage(
      call.arguments['stage'],
    );
    final statusFilter = DomainContractsAiAgent.parseStatus(
      call.arguments['status'],
    );
    final onlyMissingDomainLayer =
        call.arguments['onlyMissingDomainLayer'] == true;
    final onlyDrifted = call.arguments['onlyDrifted'] == true;
    final includeAttributesSummary =
        call.arguments['includeAttributesSummary'] == true;
    final query = _fold((call.arguments['query'] as String?) ?? '');

    var filterGlobalOnly = false;
    String? filterServiceId;
    if (serviceFilterRaw != null && serviceFilterRaw.isNotEmpty) {
      final resolved = DomainContractsAiAgent.resolveServiceRef(
        serviceFilterRaw,
        backendServices,
      );
      if (!resolved.matched) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Service backend introuvable dans « ${domain.name} » : "$serviceFilterRaw".',
        );
      }
      if (resolved.serviceId == null) {
        filterGlobalOnly = true;
      } else {
        filterServiceId = resolved.serviceId;
      }
    }

    final matched = <Map<String, Object?>>[];
    final byGroup = <String, int>{};
    final byType = <String, int>{};
    final byStageStatus = <String, Map<String, int>>{
      for (final stage in ContractStage.values)
        stage.name: <String, int>{
          for (final status in ContractStatus.values) status.name: 0,
        },
    };
    var totalContracts = 0;

    for (final group in contracts.groups) {
      for (final entry in group.children) {
        totalContracts++;
        final detail = contracts.details[entry.id] ?? ContractDetails.defaults;
        final obj = contracts.objects[entry.id];
        final domainLayerCount = contracts.domainLayerFor(entry).totalItemsCount;
        final isDomainEligible = HexagonalDomainLayerSpec.isEligibleType(
          entry.type,
        );
        final drift = driftReport?.driftForEntry(entry.id);
        final hasDrift = drift?.hasDrift ?? false;
        final rulesCount = contracts.businessRulesFor(entry).length;

        if (groupFilter != null &&
            groupFilter.isNotEmpty &&
            group.name.toLowerCase() != groupFilter) {
          continue;
        }
        if (typeFilter != null &&
            typeFilter.isNotEmpty &&
            entry.type.toLowerCase() != typeFilter) {
          continue;
        }
        if (filterGlobalOnly && detail.serviceId != null) continue;
        if (filterServiceId != null && detail.serviceId != filterServiceId) {
          continue;
        }
        if (stageFilter != null && statusFilter != null) {
          final currentStatus =
              detail.states[stageFilter] ?? ContractStatus.pending;
          if (currentStatus != statusFilter) continue;
        } else if (statusFilter != null) {
          final anyMatches = ContractStage.values.any(
            (st) => (detail.states[st] ?? ContractStatus.pending) == statusFilter,
          );
          if (!anyMatches) continue;
        }
        if (onlyMissingDomainLayer &&
            (!isDomainEligible || domainLayerCount > 0)) {
          continue;
        }
        if (onlyDrifted && !hasDrift) continue;
        if (query.isNotEmpty) {
          final hay = _fold(
            '${entry.id} ${entry.path} ${entry.name} ${entry.type} '
            '${detail.title} ${obj?.description ?? ''}',
          );
          if (!hay.contains(query)) continue;
        }

        byGroup[group.name] = (byGroup[group.name] ?? 0) + 1;
        byType[entry.type] = (byType[entry.type] ?? 0) + 1;
        for (final stage in ContractStage.values) {
          final st = detail.states[stage] ?? ContractStatus.pending;
          byStageStatus[stage.name]![st.name] =
              (byStageStatus[stage.name]![st.name] ?? 0) + 1;
        }

        final svc = detail.serviceId == null
            ? null
            : serviceById[detail.serviceId];
        matched.add(<String, Object?>{
          'id': entry.id,
          'group': group.name,
          'name': entry.name,
          'path': entry.path,
          'type': entry.type,
          'title': detail.title,
          'version': detail.version,
          'serviceId': detail.serviceId,
          if (svc != null) 'serviceName': svc.name,
          if (svc != null) 'serviceCode': svc.serviceCode,
          'states': <String, String>{
            for (final stage in ContractStage.values)
              stage.name: (detail.states[stage] ?? ContractStatus.pending).name,
          },
          'attributeCount': obj?.totalAttributeCount ?? 0,
          'businessRuleCount': rulesCount,
          'domainLayerEligible': isDomainEligible,
          'domainLayerItemsCount': domainLayerCount,
          'hasSpecOrigin': detail.specOrigin != null,
          'hasSpecDrift': hasDrift,
          if (hasDrift && drift != null) 'specDriftSummary': drift.summary,
          if (includeAttributesSummary && obj != null)
            'attributes': [
              for (final a in obj.attributes.take(40))
                '${a.name}:${a.type.name}${a.required ? '!' : ''}${a.isArray ? '[]' : ''}',
            ],
        });
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'domainId': domain.id,
        'domainCode': domain.domainCode,
        'domainName': domain.name,
        'totalContracts': totalContracts,
        'matchedCount': matched.length,
        'byGroup': byGroup,
        'byType': byType,
        'byStageStatus': byStageStatus,
        'backendServices': [
          for (final s in backendServices)
            <String, Object?>{
              'id': s.id,
              'serviceCode': s.serviceCode,
              'name': s.name,
              'kind': s.kind.name,
            },
        ],
        'contracts': matched,
      },
    );
  }

  /// Exécute `update_domain_contract_states`.
  static Future<VibeToolResult> executeUpdateDomainContractStates({
    required VibeToolCall call,
    required DomainCatalog catalog,
    required Future<void> Function(String domainId, DomainContracts updated)?
    onUpdateDomainContracts,
    Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
    String? activeDomainId,
  }) async {
    if (onUpdateDomainContracts == null && onUpdateDomainCatalog == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Mise à jour des contrats indisponible dans ce contexte (lecture seule).',
      );
    }

    final domainKey =
        (call.arguments['domainCodeOrId'] ?? call.arguments['domainId'])
            ?.toString()
            .trim();
    final domain =
        _resolveDomain(catalog, domainKey) ??
        _resolveDomain(catalog, activeDomainId) ??
        catalog.domains.firstOrNull;
    if (domain == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun domaine applicatif disponible.',
      );
    }

    try {
      final contractsDoc = domain.contracts ?? DomainContracts.empty;
      final backendServices = catalog.backendServicesForDomain(domain.id);
      final refs = <String>[
        if (call.arguments['contract'] is String &&
            (call.arguments['contract'] as String).trim().isNotEmpty)
          (call.arguments['contract'] as String).trim(),
        if (call.arguments['contracts'] is List)
          for (final item in call.arguments['contracts'] as List)
            if (item != null && item.toString().trim().isNotEmpty)
              item.toString().trim(),
      ];
      final states = call.arguments['states'] != null
          ? DomainContractsAiAgent.parsePartialStates(call.arguments['states'])
          : const <ContractStage, ContractStatus>{};
      final version = (call.arguments['version'] as String?)?.trim();
      final hasServiceUpdate =
          call.arguments.containsKey('serviceIdOrCode') ||
          call.arguments.containsKey('service');
      final serviceRef = call.arguments.containsKey('serviceIdOrCode')
          ? call.arguments['serviceIdOrCode']
          : call.arguments['service'];
      final hasMatchService =
          call.arguments.containsKey('matchService') &&
          call.arguments['matchService'] != null &&
          call.arguments['matchService'].toString().trim().isNotEmpty;

      if (states.isEmpty &&
          (version == null || version.isEmpty) &&
          !hasServiceUpdate) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Précisez au moins un changement dans "states", "version" ou "serviceIdOrCode".',
        );
      }

      final result = DomainContractsAiAgent.applyStateUpdates(
        contractsDoc,
        contractRefs: refs,
        matchGroup: (call.arguments['matchGroup'] as String?)?.trim(),
        matchType: (call.arguments['matchType'] as String?)?.trim(),
        matchService: call.arguments['matchService'],
        hasMatchService: hasMatchService,
        applyToAll: call.arguments['applyToAll'] == true,
        states: states,
        version: version,
        serviceRef: serviceRef,
        hasServiceUpdate: hasServiceUpdate,
        backendServices: backendServices,
      );

      if (result.hasChanges) {
        if (onUpdateDomainContracts != null) {
          await onUpdateDomainContracts(domain.id, result.document);
        } else if (onUpdateDomainCatalog != null) {
          await onUpdateDomainCatalog(
            catalog.copyWith(
              domains: [
                for (final d in catalog.domains)
                  if (d.id == domain.id)
                    d.copyWith(contracts: result.document)
                  else
                    d,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
        }
      }

      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'domainId': domain.id,
          'domainName': domain.name,
          'updatedCount': result.updatedCount,
          'updatedContracts': [
            for (final item in result.updatedEntries)
              <String, Object?>{
                'id': item.id,
                'name': item.name,
                'path': item.path,
                'version':
                    (result.document.details[item.id] ??
                            ContractDetails.defaults)
                        .version,
                'states': <String, String>{
                  for (final stage in ContractStage.values)
                    stage.name:
                        ((result.document.details[item.id] ??
                                    ContractDetails.defaults)
                                .states[stage] ??
                            ContractStatus.pending)
                            .name,
                },
              },
          ],
          if (result.notFoundRefs.isNotEmpty) 'notFound': result.notFoundRefs,
        },
      );
    } on FormatException catch (error) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: error.message,
      );
    }
  }

  /// Exécute `audit_domain_contracts_catalog`.
  static VibeToolResult executeAuditDomainContractsCatalog({
    required VibeToolCall call,
    required DomainCatalog catalog,
    String? activeDomainId,
    SpecForgeProject? activeProject,
    GlossaryGovernanceCatalog? glossaryGovernance,
  }) {
    final domainKey =
        (call.arguments['domainCodeOrId'] ?? call.arguments['domainId'])
            ?.toString()
            .trim();
    final domain =
        _resolveDomain(catalog, domainKey) ??
        _resolveDomain(catalog, activeDomainId) ??
        catalog.domains.firstOrNull;
    if (domain == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun domaine applicatif disponible.',
      );
    }

    final contracts = domain.contracts ?? DomainContracts.empty;
    final backendServices = catalog.backendServicesForDomain(domain.id);
    final validServiceIds = <String>{for (final s in backendServices) s.id};
    final serviceFilterRaw =
        (call.arguments['serviceIdOrCode'] ?? call.arguments['service'])
            ?.toString()
            .trim();
    String? filterServiceId;
    if (serviceFilterRaw != null && serviceFilterRaw.isNotEmpty) {
      final resolved = DomainContractsAiAgent.resolveServiceRef(
        serviceFilterRaw,
        backendServices,
      );
      if (resolved.matched) {
        filterServiceId = resolved.serviceId;
      }
    }

    final driftReport = activeProject == null
        ? null
        : SpecDesignDriftAnalyzer.analyzeDomain(
            project: activeProject,
            domain: domain,
            catalog: catalog,
          );

    final missingTitles = <String>[];
    final emptyAttributes = <String>[];
    final missingDomainLayer = <String>[];
    final suspiciousTypes = <Map<String, String>>[];
    final unknownServices = <String>[];
    final inconsistentStates = <Map<String, String>>[];
    final glossaryViolations = <Map<String, String>>[];
    final dtoNamesLower = <String>[];
    final modelNames = <String>[];
    var totalContracts = 0;

    final stageDoneCount = <ContractStage, int>{
      for (final st in ContractStage.values) st: 0,
    };
    final stageInProgressCount = <ContractStage, int>{
      for (final st in ContractStage.values) st: 0,
    };

    for (final group in contracts.groups) {
      for (final entry in group.children) {
        final detail = contracts.details[entry.id] ?? ContractDetails.defaults;
        if (filterServiceId != null && !detail.matchesService(filterServiceId)) {
          continue;
        }
        totalContracts++;

        if (detail.title.trim().isEmpty) {
          missingTitles.add(entry.path);
        }
        final obj = contracts.objects[entry.id];
        if (obj == null || obj.totalAttributeCount == 0) {
          emptyAttributes.add(entry.path);
        }
        if (HexagonalDomainLayerSpec.isEligibleType(entry.type) &&
            contracts.domainLayerFor(entry).totalItemsCount == 0) {
          missingDomainLayer.add(entry.path);
        }
        if (detail.serviceId != null &&
            !validServiceIds.contains(detail.serviceId)) {
          unknownServices.add('${entry.path} (${detail.serviceId})');
        }

        final nameLower = entry.name.toLowerCase();
        final isDtoType = entry.type.contains('dto');
        if (entry.type == 'model') {
          modelNames.add(entry.name);
        }
        if (isDtoType || group.name.toLowerCase() == 'dto') {
          dtoNamesLower.add(nameLower);
        }
        if (nameLower.endsWith('dto') && !isDtoType) {
          suspiciousTypes.add(<String, String>{
            'contract': entry.path,
            'currentType': entry.type,
            'reason': 'Le nom se termine par "Dto" mais le type n’est pas un DTO.',
          });
        } else if (group.name.toLowerCase() == 'dto' && !isDtoType) {
          suspiciousTypes.add(<String, String>{
            'contract': entry.path,
            'currentType': entry.type,
            'reason': 'Classé dans la rubrique "dto" mais typé "${entry.type}".',
          });
        }

        for (final st in ContractStage.values) {
          final status = st == ContractStage.delivery &&
                  contracts.isModifiedSinceDelivery(entry.id)
              ? ContractStatus.inProgress
              : detail.states[st] ?? ContractStatus.pending;
          if (status == ContractStatus.done) {
            stageDoneCount[st] = stageDoneCount[st]! + 1;
          } else if (status == ContractStatus.inProgress) {
            stageInProgressCount[st] = stageInProgressCount[st]! + 1;
          }
        }
        final designSt = detail.states[ContractStage.design] ?? ContractStatus.pending;
        final validationSt =
            detail.states[ContractStage.validation] ?? ContractStatus.pending;
        final codeSt = detail.states[ContractStage.code] ?? ContractStatus.pending;
        final deliverySt =
            detail.states[ContractStage.delivery] ?? ContractStatus.pending;
        if ((codeSt == ContractStatus.done || deliverySt == ContractStatus.done) &&
            designSt == ContractStatus.pending) {
          inconsistentStates.add(<String, String>{
            'contract': entry.path,
            'reason':
                'Code/Livraison marqué Terminé alors que la Conception est encore À faire.',
          });
        } else if (deliverySt == ContractStatus.done &&
            (validationSt == ContractStatus.pending ||
                codeSt == ContractStatus.pending)) {
          inconsistentStates.add(<String, String>{
            'contract': entry.path,
            'reason':
                'Livraison marquée Terminé alors que Validation ou Code est encore À faire.',
          });
        }

        if (glossaryGovernance != null &&
            glossaryGovernance.activeRulesCount > 0 &&
            glossaryGovernance.policy.coversScope(
              GlossaryModelingScope.designContractsModels,
            )) {
          final check = GlossaryGovernanceAnalyzer.checkIdentifier(
            catalog: glossaryGovernance,
            identifier: entry.name,
            scope: GlossaryModelingScope.designContractsModels,
            targetKind: GlossaryTargetKind.designContractEntryName,
            domainId: domain.id,
            domainName: domain.name,
          );
          for (final v in check.violations) {
            glossaryViolations.add(<String, String>{
              'contract': entry.path,
              'severity': v.isBlocking ? 'blocking' : 'warning',
              'explanation': v.explanation,
              if (v.canAutoRemediate) 'suggestion': v.suggestedReplacement,
            });
          }
        }
      }
    }

    final modelsWithoutDtos = <String>[
      for (final model in modelNames)
        if (!dtoNamesLower.any((d) => d.contains(model.toLowerCase()))) model,
    ];

    final issueCount =
        missingTitles.length +
        emptyAttributes.length +
        missingDomainLayer.length +
        suspiciousTypes.length +
        unknownServices.length +
        inconsistentStates.length +
        glossaryViolations.length +
        (driftReport?.driftedContractsCount ?? 0);

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'domainId': domain.id,
        'domainName': domain.name,
        'totalContracts': totalContracts,
        'issueCount': issueCount,
        'stageProgress': <String, Object?>{
          for (final st in ContractStage.values)
            st.name: <String, Object?>{
              'done': stageDoneCount[st],
              'inProgress': stageInProgressCount[st],
              'pending':
                  totalContracts -
                  stageDoneCount[st]! -
                  stageInProgressCount[st]!,
            },
        },
        'missingTitles': missingTitles,
        'emptyAttributes': emptyAttributes,
        'missingDomainLayer': missingDomainLayer,
        'modelsWithoutDtos': modelsWithoutDtos,
        'suspiciousTypes': suspiciousTypes,
        'unknownServices': unknownServices,
        'inconsistentStates': inconsistentStates,
        'glossaryViolations': glossaryViolations,
        if (driftReport != null && driftReport.hasAnyDrift)
          'specDrift': <String, Object?>{
            'driftedContractsCount': driftReport.driftedContractsCount,
            'driftedContracts': [
              for (final d in driftReport.driftedContracts)
                <String, Object?>{
                  'entryName': d.entryName,
                  'status': d.status.name,
                  'summary': d.summary,
                },
            ],
          },
      },
    );
  }

  /// Exécute `get_company_glossary`.
  static VibeToolResult executeGetCompanyGlossary({
    required VibeToolCall call,
    required CompanyGlossary glossary,
    GlossaryGovernanceCatalog? governance,
  }) {
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final domainFilter = _fold((call.arguments['domain'] as String?) ?? '');
    final statusFilter =
        (call.arguments['status'] as String?)?.trim().toLowerCase() ?? '';
    final includeGovernance =
        call.arguments['includeGovernance'] as bool? ?? true;

    final matchedTerms = <Map<String, Object?>>[];
    for (final term in glossary.terms) {
      if (statusFilter.isNotEmpty &&
          term.status.name.toLowerCase() != statusFilter) {
        continue;
      }
      if (domainFilter.isNotEmpty &&
          !_fold(term.domain).contains(domainFilter)) {
        continue;
      }
      if (query.isNotEmpty) {
        final hay = _fold(
          '${term.term} ${term.definition} ${term.domain} ${term.owner} ${term.technicalNameHint} ${term.synonyms.join(' ')} ${term.forbiddenTerms.join(' ')}',
        );
        if (!hay.contains(query)) continue;
      }
      matchedTerms.add(<String, Object?>{
        'id': term.id,
        'term': term.term,
        'definition': term.definition,
        'status': term.status.name,
        if (term.domain.isNotEmpty) 'domain': term.domain,
        if (term.owner.isNotEmpty) 'owner': term.owner,
        if (term.technicalNameHint.isNotEmpty)
          'technicalNameHint': term.technicalNameHint,
        if (term.synonyms.isNotEmpty) 'synonyms': term.synonyms,
        if (term.forbiddenTerms.isNotEmpty)
          'forbiddenTerms': term.forbiddenTerms,
        if (term.examples.isNotEmpty) 'examples': term.examples,
      });
    }

    final matchedRules = <Map<String, Object?>>[];
    if (includeGovernance && governance != null) {
      for (final rule in governance.rules) {
        if (domainFilter.isNotEmpty &&
            !_fold(rule.domainTag).contains(domainFilter)) {
          continue;
        }
        if (query.isNotEmpty) {
          final hay = _fold(
            '${rule.canonicalTerm} ${rule.toxicSynonyms.join(' ')} ${rule.toxicStems.join(' ')} ${rule.rationale} ${rule.domainTag}',
          );
          if (!hay.contains(query)) continue;
        }
        matchedRules.add(<String, Object?>{
          'id': rule.id,
          'canonicalTerm': rule.canonicalTerm,
          'toxicSynonyms': rule.toxicSynonyms,
          if (rule.toxicStems.isNotEmpty) 'toxicStems': rule.toxicStems,
          if (rule.allowedCompounds.isNotEmpty)
            'allowedCompounds': rule.allowedCompounds,
          'enabled': rule.enabled,
          'severity': rule.severity.name,
          if (rule.domainTag.isNotEmpty) 'domainTag': rule.domainTag,
          if (rule.rationale.isNotEmpty) 'rationale': rule.rationale,
        });
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'totalTermsCount': glossary.terms.length,
        'matchedTermsCount': matchedTerms.length,
        'terms': matchedTerms,
        if (glossary.ambiguousTerms.isNotEmpty)
          'ambiguousTerms': glossary.ambiguousTerms,
        if (glossary.conventions.isNotEmpty)
          'conventions': glossary.conventions,
        if (includeGovernance && governance != null)
          'governance': <String, Object?>{
            'enforcementMode': governance.policy.enforcementMode.name,
            'rulesCount': matchedRules.length,
            'totalRulesCount': governance.rules.length,
            'exceptionsCount': governance.exceptions.length,
            'rules': matchedRules,
          },
      },
    );
  }

  /// Exécute `get_modeling_preferences_and_rules`.
  static VibeToolResult executeGetModelingPreferencesAndRules({
    required VibeToolCall call,
    required BusinessObjectModelPreferences preferences,
  }) {
    final onlyActive = call.arguments['onlyActive'] as bool? ?? false;
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final rules = <Map<String, Object?>>[];
    for (final rule in preferences.technicalRules) {
      if (onlyActive && !rule.enabled) continue;
      final ruleJson = rule.toJson();
      if (query.isNotEmpty) {
        final hay = _fold(ruleJson.values.join(' '));
        if (!hay.contains(query)) continue;
      }
      rules.add(ruleJson);
    }
    final prefsJson = Map<String, Object?>.from(preferences.toJson())
      ..remove('technicalRules');
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'preferences': prefsJson,
        'totalRulesCount': preferences.technicalRules.length,
        'matchedRulesCount': rules.length,
        'technicalRules': rules,
      },
    );
  }

  /// Exécute `list_domain_iterations`.
  static VibeToolResult executeListDomainIterations({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final iterationRef =
        (call.arguments['iterationIdOrNumber'] as String?)?.trim() ?? '';
    final includeDetails =
        call.arguments['includeDetails'] as bool? ?? iterationRef.isNotEmpty;
    final resolvedDomain = _resolveDomain(catalog, domainFilter);

    final snapshots = <Map<String, Object?>>[];
    for (final domain in catalog.domains) {
      if (domainFilter != null &&
          domainFilter.isNotEmpty &&
          domain.id != resolvedDomain?.id) {
        continue;
      }
      final activeBaselineId = domain.activeBaselineSnapshot?.id;
      for (final snap in domain.iterationSnapshots) {
        if (iterationRef.isNotEmpty &&
            snap.id != iterationRef &&
            '${snap.iterationNumber}' != iterationRef &&
            _fold(snap.label) != _fold(iterationRef)) {
          continue;
        }
        snapshots.add(<String, Object?>{
          'domainId': domain.id,
          'domainCode': domain.domainCode,
          'domainName': domain.name,
          'id': snap.id,
          'iterationNumber': snap.iterationNumber,
          'label': snap.label,
          if (snap.notes.isNotEmpty) 'notes': snap.notes,
          'createdAt': snap.createdAt.toIso8601String(),
          if (snap.techStackId != null) 'techStackId': snap.techStackId,
          'isActiveBaseline': snap.id == activeBaselineId,
          'modelsCount': snap.models.length,
          'valueObjectsCount': snap.valueObjects.length,
          'useCasesCount': snap.useCases.length,
          'sagasCount': snap.sagas.length,
          if (snap.origin != null) 'origin': snap.origin!.toJson(),
          // Absent d'un jalon antérieur à ce relevé.
          if (snap.undeliveredArtifacts != null)
            'undeliveredCount': snap.undeliveredArtifacts!.length,
          if (includeDetails) ...<String, Object?>{
            'models': [
              for (final m in snap.models.values)
                <String, Object?>{
                  'entryId': m.entryId,
                  'name': m.name,
                  'dslType': m.dslType,
                  'version': m.version,
                  'attributesCount': m.objectSpec.attributes.length,
                  if (m.businessRules != null)
                    'businessRules': [
                      for (final rule in m.businessRules!)
                        <String, Object?>{'code': rule.code, 'title': rule.title},
                    ],
                },
            ],
            if (snap.undeliveredArtifacts != null)
              'undeliveredArtifacts': [
                for (final artifact in snap.undeliveredArtifacts!)
                  artifact.toJson(),
              ],
            'valueObjects': [
              for (final vo in snap.valueObjects.values)
                <String, Object?>{
                  'id': vo.id,
                  'technicalName': vo.spec.technicalName,
                  'name': vo.spec.name,
                  'version': vo.spec.version,
                },
            ],
            'useCases': [
              for (final uc in snap.useCases.values)
                <String, Object?>{
                  'id': uc.id,
                  'code': uc.code,
                  'name': uc.name,
                  'version': uc.version,
                },
            ],
            'sagas': [
              for (final s in snap.sagas.values)
                <String, Object?>{
                  'id': s.id,
                  'code': s.code,
                  'name': s.name,
                  'version': s.version,
                },
            ],
          },
        });
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'iterationsCount': snapshots.length,
        'iterations': snapshots,
      },
    );
  }

  /// Exécute `list_build_design_items`.
  static VibeToolResult executeListBuildDesignItems({
    required VibeToolCall call,
    required DomainCatalog catalog,
    RunCatalog? buildCatalog,
  }) {
    final domainFilter = (call.arguments['domainCodeOrId'] ??
            call.arguments['domainId'])
        ?.toString()
        .trim();
    final kindFilter =
        (call.arguments['kind'] as String?)?.trim().toLowerCase() ?? '';
    final stageFilter =
        (call.arguments['stage'] as String?)?.trim().toLowerCase() ?? '';
    final statusFilter =
        (call.arguments['status'] as String?)?.trim().toLowerCase() ?? '';
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final includeBacklog = call.arguments['includeBacklog'] as bool? ?? true;
    final resolvedDomain = _resolveDomain(catalog, domainFilter);

    ContractStage? parsedStage;
    if (stageFilter.isNotEmpty) {
      parsedStage = ContractStage.values
          .where((s) => s.name.toLowerCase() == stageFilter)
          .firstOrNull;
    }

    final items = <Map<String, Object?>>[];
    for (final domain in catalog.domains) {
      if (domainFilter != null &&
          domainFilter.isNotEmpty &&
          domain.id != resolvedDomain?.id) {
        continue;
      }
      final projection = BuildDomainDesignItems.fromDomain(
        domain,
        catalog: catalog,
      );
      final domainItems = <BuildDesignItem>[
        ...projection.valueObjects,
        ...projection.models,
        ...projection.useCases,
        ...projection.sagas,
        ...projection.uiComponents,
        ...projection.frontScreens,
        ...projection.frontRoutes,
        ...projection.frontGuards,
      ];
      for (final item in domainItems) {
        if (kindFilter.isNotEmpty &&
            item.kind.name.toLowerCase() != kindFilter) {
          continue;
        }
        if (parsedStage != null && statusFilter.isNotEmpty) {
          final current = item.states[parsedStage] ?? ContractStatus.pending;
          final matches = switch (statusFilter) {
            'pending' => current == ContractStatus.pending,
            'inprogress' || 'in_progress' => current == ContractStatus.inProgress,
            'done' => current == ContractStatus.done,
            'notdone' || 'not_done' => current != ContractStatus.done,
            _ => true,
          };
          if (!matches) continue;
        }
        if (query.isNotEmpty) {
          final hay = _fold(
            '${item.id} ${item.name} ${item.subtitle} ${item.primaryBadge} ${item.secondaryBadge} ${item.groupName} ${item.serviceName ?? ''}',
          );
          if (!hay.contains(query)) continue;
        }
        items.add(<String, Object?>{
          'domainId': domain.id,
          'domainCode': domain.domainCode,
          'domainName': domain.name,
          'id': item.id,
          'kind': item.kind.name,
          'name': item.name,
          if (item.subtitle.isNotEmpty) 'subtitle': item.subtitle,
          'version': item.version,
          if (item.serviceId != null) 'serviceId': item.serviceId,
          if (item.serviceName != null) 'serviceName': item.serviceName,
          'states': <String, String>{
            for (final st in ContractStage.values)
              st.name: (item.states[st] ?? ContractStatus.pending).name,
          },
          if (item.evolution != null) 'evolution': item.evolution!.state.name,
        });
      }
    }

    final buildBacklog = <Map<String, Object?>>[];
    if (includeBacklog && buildCatalog != null) {
      for (final req in buildCatalog.requests) {
        if (domainFilter != null &&
            domainFilter.isNotEmpty &&
            resolvedDomain != null &&
            !req.scope.domainIds.contains(resolvedDomain.id)) {
          continue;
        }
        if (query.isNotEmpty) {
          final hay = _fold(
            '${req.id} ${req.code} ${req.title} ${req.description} ${req.tags.join(' ')}',
          );
          if (!hay.contains(query)) continue;
        }
        buildBacklog.add(<String, Object?>{
          'id': req.id,
          'code': req.code,
          'title': req.title,
          'type': req.type.name,
          'status': req.status.name,
          'priorityScore': req.priorityScore,
          if (req.scope.domainIds.isNotEmpty) 'domainIds': req.scope.domainIds,
          if (req.tags.isNotEmpty) 'tags': req.tags,
          if (req.threeAmigosSessions.isNotEmpty)
            'threeAmigosSessionsCount': req.threeAmigosSessions.length,
        });
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'itemsCount': items.length,
        'items': items,
        if (includeBacklog && buildCatalog != null) ...<String, Object?>{
          'buildBacklogCount': buildBacklog.length,
          'buildBacklog': buildBacklog,
        },
      },
    );
  }

  /// Exécute `get_project_audit_report`.
  static VibeToolResult executeGetProjectAuditReport({
    required VibeToolCall call,
    required SpecForgeProject? project,
    CompanyGlossary? companyGlossary,
    BusinessObjectModelPreferences? modelPreferences,
    DomainCatalog? domainCatalog,
  }) {
    if (project == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Aucun projet Spec actif à auditer.',
      );
    }
    final severityFilter =
        (call.arguments['severity'] as String?)?.trim().toLowerCase() ?? '';
    final categoryFilter =
        (call.arguments['category'] as String?)?.trim().toLowerCase() ?? '';
    final onlyOpen = call.arguments['onlyOpen'] as bool? ?? false;

    final report = ProjectAuditAnalyzer.analyze(
      project,
      companyGlossary: companyGlossary,
      modelPreferences: modelPreferences,
      domainCatalog: domainCatalog,
    );

    final findings = <Map<String, Object?>>[];
    for (final f in <ProjectAuditFinding>[
      ...report.findings,
      ...project.projectAudit.aiFindings,
    ]) {
      if (onlyOpen && f.acknowledged) continue;
      if (severityFilter.isNotEmpty &&
          f.severity.name.toLowerCase() != severityFilter) {
        continue;
      }
      if (categoryFilter.isNotEmpty &&
          f.category.name.toLowerCase() != categoryFilter) {
        continue;
      }
      findings.add(<String, Object?>{
        'id': f.id,
        'code': f.code,
        'severity': f.severity.name,
        'category': f.category.name,
        'source': f.source,
        'title': f.title,
        'description': f.description,
        if (f.suggestion.isNotEmpty) 'suggestion': f.suggestion,
        if (f.featureCode.isNotEmpty) 'featureCode': f.featureCode,
        if (f.targetRef.isNotEmpty) 'targetRef': f.targetRef,
        'acknowledged': f.acknowledged,
      });
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'projectId': report.projectId,
        'projectName': report.projectName,
        'readinessScore': report.readinessScore,
        'recommendedDecision': report.recommendedDecision.name,
        'findingsCount': findings.length,
        'findings': findings,
        'featureSummaries': [
          for (final fs in report.featureSummaries)
            <String, Object?>{
              'featureId': fs.featureId,
              'featureCode': fs.featureCode,
              'featureName': fs.featureName,
              'readinessScore': fs.readinessScore,
              'errorCount': fs.errorsCount,
              'warningCount': fs.warningsCount,
            },
        ],
      },
    );
  }

  /// Exécute `list_collab_sessions_and_stories`.
  static VibeToolResult executeListCollabSessionsAndStories({
    required VibeToolCall call,
    List<WorkshopCollabSessionIndexEntry> collabIndex =
        const <WorkshopCollabSessionIndexEntry>[],
    Map<String, WorkshopCollabSession> collabSessionsCache =
        const <String, WorkshopCollabSession>{},
    RunCatalog? runCatalog,
    RunCatalog? buildCatalog,
  }) {
    final kindRaw =
        (call.arguments['kind'] as String?)?.trim().toLowerCase() ?? 'all';
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final sessionId = (call.arguments['sessionId'] as String?)?.trim() ?? '';
    final includeDetails =
        call.arguments['includeDetails'] as bool? ?? sessionId.isNotEmpty;

    final includeCollab =
        kindRaw == 'all' ||
        kindRaw == 'partymode' ||
        kindRaw == 'party_mode' ||
        kindRaw == 'elicitation';
    final includeThreeAmigos =
        kindRaw == 'all' ||
        kindRaw == 'threeamigos' ||
        kindRaw == 'three_amigos';
    final includeUserStories =
        kindRaw == 'all' ||
        kindRaw == 'userstories' ||
        kindRaw == 'user_stories';

    final collabSessions = <Map<String, Object?>>[];
    if (includeCollab) {
      for (final entry in collabIndex) {
        if (kindRaw == 'partymode' || kindRaw == 'party_mode') {
          if (entry.mode != WorkshopCollabMode.partyMode) continue;
        } else if (kindRaw == 'elicitation') {
          if (entry.mode != WorkshopCollabMode.elicitation) continue;
        }
        if (sessionId.isNotEmpty && entry.id != sessionId) continue;
        if (query.isNotEmpty) {
          final hay = _fold(
            '${entry.id} ${entry.label} ${entry.workshopTitle} ${entry.scopeKey}',
          );
          if (!hay.contains(query)) continue;
        }
        final cached = collabSessionsCache[entry.id];
        collabSessions.add(<String, Object?>{
          'id': entry.id,
          'mode': entry.mode.name,
          'workshopKind': entry.workshopKind.name,
          'workshopTitle': entry.workshopTitle,
          'label': entry.label,
          'scopeKey': entry.scopeKey,
          'turnsCount': entry.turnsCount,
          'findingsCount': entry.findingsCount,
          'actionsCount': entry.actionsCount,
          'appliedActionsCount': entry.appliedActionsCount,
          'updatedAt': entry.updatedAt.toIso8601String(),
          if (includeDetails && cached != null) ...<String, Object?>{
            if (cached.goalNotes.isNotEmpty) 'goalNotes': cached.goalNotes,
            if (cached.synthesis != null)
              'synthesis': cached.synthesis!.toJson(),
          },
        });
      }
    }

    final threeAmigosSessions = <Map<String, Object?>>[];
    final userStories = <Map<String, Object?>>[];
    final catalogs = <(String, RunCatalog?)>[
      ('run', runCatalog),
      ('build', buildCatalog),
    ];
    for (final (backlogName, catalog) in catalogs) {
      if (catalog == null) continue;
      for (final req in catalog.requests) {
        if (includeThreeAmigos) {
          for (final session in req.threeAmigosSessions) {
            if (sessionId.isNotEmpty && session.id != sessionId) continue;
            if (query.isNotEmpty) {
              final hay = _fold(
                '${session.id} ${req.code} ${req.title} ${session.goalNotes}',
              );
              if (!hay.contains(query)) continue;
            }
            threeAmigosSessions.add(<String, Object?>{
              'id': session.id,
              'backlog': backlogName,
              'requestId': req.id,
              'requestCode': req.code,
              'requestTitle': req.title,
              'turnsCount': session.turns.length,
              'participants': [for (final p in session.participants) p.name],
              if (session.goalNotes.isNotEmpty) 'goalNotes': session.goalNotes,
              if (includeDetails)
                'turns': [
                  for (final t in session.turns)
                    <String, Object?>{
                      'participant': t.participantName,
                      'role': t.participantRole,
                      'round': t.roundNumber,
                      'message': t.message,
                    },
                ],
            });
          }
        }
        if (includeUserStories) {
          final isStory =
              backlogName == 'build' ||
              req.tags.any((t) => _fold(t).contains('user-story'));
          if (!isStory) continue;
          if (query.isNotEmpty) {
            final hay = _fold(
              '${req.code} ${req.title} ${req.description} ${req.tags.join(' ')}',
            );
            if (!hay.contains(query)) continue;
          }
          userStories.add(<String, Object?>{
            'id': req.id,
            'code': req.code,
            'backlog': backlogName,
            'title': req.title,
            'status': req.status.name,
            'type': req.type.name,
            'priorityScore': req.priorityScore,
            if (req.tags.isNotEmpty) 'tags': req.tags,
            if (includeDetails && req.description.isNotEmpty)
              'description': req.description,
          });
        }
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'collabSessionsCount': collabSessions.length,
        'threeAmigosSessionsCount': threeAmigosSessions.length,
        'userStoriesCount': userStories.length,
        if (includeCollab) 'collabSessions': collabSessions,
        if (includeThreeAmigos) 'threeAmigosSessions': threeAmigosSessions,
        if (includeUserStories) 'userStories': userStories,
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Helpers privés
  // ---------------------------------------------------------------------------

  static FunctionalDomain? _resolveDomain(DomainCatalog catalog, String? key) {
    if (key == null || key.trim().isEmpty) return null;
    final trimmed = key.trim();
    final folded = _fold(trimmed);
    for (final d in catalog.domains) {
      if (d.id == trimmed ||
          d.domainCode.toLowerCase() == trimmed.toLowerCase() ||
          _fold(d.name) == folded) {
        return d;
      }
    }
    return catalog.domains
        .where((d) => _fold(d.name).contains(folded))
        .firstOrNull;
  }

  static BoundedContext? _resolveBoundedContext(
    DomainCatalog catalog,
    String? key,
  ) {
    if (key == null || key.trim().isEmpty) return null;
    final trimmed = key.trim();
    final folded = _fold(trimmed);
    for (final bc in catalog.boundedContexts) {
      if (bc.id == trimmed ||
          bc.code.toLowerCase() == trimmed.toLowerCase() ||
          _fold(bc.name) == folded) {
        return bc;
      }
    }
    return catalog.boundedContexts
        .where((bc) => _fold(bc.name).contains(folded))
        .firstOrNull;
  }

  static Microservice? _resolveService(DomainCatalog catalog, String? key) {
    if (key == null || key.trim().isEmpty) return null;
    final trimmed = key.trim();
    final folded = _fold(trimmed);
    for (final s in catalog.microservices) {
      if (s.id == trimmed ||
          s.serviceCode.toLowerCase() == trimmed.toLowerCase() ||
          _fold(s.name) == folded) {
        return s;
      }
    }
    return catalog.microservices
        .where((s) => _fold(s.name).contains(folded))
        .firstOrNull;
  }

  static Map<String, Object?> _filterDomainLayerTab(
    Map<String, Object?> fullJson,
    String tabFilter,
  ) {
    final keyMap = <String, String>{
      'rg': 'businessRules',
      'businessrules': 'businessRules',
      'reglesdegestion': 'businessRules',
      'invariants': 'invariants',
      'statechanging': 'stateChanges',
      'statechanges': 'stateChanges',
      'query': 'queries',
      'queries': 'queries',
      'policyservices': 'policyServices',
      'policy': 'policyServices',
      'factory': 'factories',
      'factories': 'factories',
      'domainevents': 'domainEvents',
      'events': 'domainEvents',
      'persistencepolicy': 'persistencePolicy',
      'persistence': 'persistencePolicy',
    };
    final normalized = tabFilter.replaceAll(RegExp(r'[\s_-]+'), '');
    final jsonKey = keyMap[normalized];
    if (jsonKey == null || !fullJson.containsKey(jsonKey)) {
      return fullJson;
    }
    return <String, Object?>{jsonKey: fullJson[jsonKey]};
  }

  static String _fold(String input) {
    const map = <String, String>{
      'à': 'a',
      'á': 'a',
      'â': 'a',
      'ä': 'a',
      'ã': 'a',
      'å': 'a',
      'ç': 'c',
      'è': 'e',
      'é': 'e',
      'ê': 'e',
      'ë': 'e',
      'ì': 'i',
      'í': 'i',
      'î': 'i',
      'ï': 'i',
      'ñ': 'n',
      'ò': 'o',
      'ó': 'o',
      'ô': 'o',
      'ö': 'o',
      'õ': 'o',
      'ù': 'u',
      'ú': 'u',
      'û': 'u',
      'ü': 'u',
      'ý': 'y',
      'ÿ': 'y',
      'œ': 'oe',
      'æ': 'ae',
    };
    final lower = input.toLowerCase();
    final buf = StringBuffer();
    for (var i = 0; i < lower.length; i++) {
      final ch = lower[i];
      buf.write(map[ch] ?? ch);
    }
    return buf.toString().trim();
  }
}
