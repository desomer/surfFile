/// Service d'amorçage et de synchronisation non destructive de la Capability Map,
/// des Bounded Contexts, des APIs exposées, des événements publiés, des
/// dépendances et du Modèle C4 à partir du [DomainCatalog] et du projet Spec
/// actif ([ContextMapSyncService]).
library;

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';

import '../models/c4_architecture_spec.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_forge_project.dart';
import 'context_map_moderation_tracker.dart';

/// Résumé chiffré des éléments ajoutés ou enrichis lors d'une synchronisation.
@immutable
class ContextMapSyncSummary {
  /// Crée un résumé de synchronisation.
  const ContextMapSyncSummary({
    this.addedBoundedContexts = 0,
    this.addedCapabilities = 0,
    this.addedApis = 0,
    this.addedEvents = 0,
    this.addedDependencies = 0,
    this.addedC4Actors = 0,
    this.addedC4Containers = 0,
    this.addedC4Relations = 0,
  });

  /// Nombre de Bounded Contexts créés.
  final int addedBoundedContexts;

  /// Nombre de capabilities d'entreprise ajoutées.
  final int addedCapabilities;

  /// Nombre d'APIs exposées synchronisées.
  final int addedApis;

  /// Nombre d'événements publiés synchronisés.
  final int addedEvents;

  /// Nombre de dépendances créées depuis les appels sortants.
  final int addedDependencies;

  /// Nombre d'acteurs C4 ajoutés depuis les personas.
  final int addedC4Actors;

  /// Nombre de conteneurs C4 ajoutés depuis les applicatifs.
  final int addedC4Containers;

  /// Nombre de relations C4 ajoutées.
  final int addedC4Relations;

  /// Nombre total d'ajouts.
  int get totalAdded =>
      addedBoundedContexts +
      addedCapabilities +
      addedApis +
      addedEvents +
      addedDependencies +
      addedC4Actors +
      addedC4Containers +
      addedC4Relations;

  /// Indique si au moins un élément a été ajouté ou mis à jour.
  bool get hasChanges => totalAdded > 0;

  /// Résumé lisible en français pour la barre de notification.
  String describe() {
    if (!hasChanges) {
      return 'Cartographie déjà à jour par rapport au catalogue et au projet.';
    }
    final parts = <String>[
      if (addedBoundedContexts > 0) '$addedBoundedContexts Bounded Context(s)',
      if (addedCapabilities > 0) '$addedCapabilities capability(s)',
      if (addedApis > 0) '$addedApis API(s)',
      if (addedEvents > 0) '$addedEvents event(s)',
      if (addedDependencies > 0) '$addedDependencies dépendance(s)',
      if (addedC4Actors > 0) '$addedC4Actors acteur(s) C4',
      if (addedC4Containers > 0) '$addedC4Containers conteneur(s) C4',
      if (addedC4Relations > 0) '$addedC4Relations flux C4',
    ];
    return 'Synchronisation terminée : +${parts.join(', ')}.';
  }
}

/// Résultat complet d'une synchronisation de cartographie.
@immutable
class ContextMapSyncResult {
  /// Crée un résultat de synchronisation.
  const ContextMapSyncResult({
    required this.catalog,
    required this.summary,
  });

  /// Catalogue mis à jour et validé.
  final DomainCatalog catalog;

  /// Détail des éléments créés.
  final ContextMapSyncSummary summary;
}

/// Synchronise de façon idempotente les 5 couches (Capability Map →
/// Bounded Contexts → Context Map → Applicatifs → Modèle C4) sans jamais
/// supprimer les saisies manuelles de l'architecte.
abstract final class ContextMapSyncService {
  /// Exécute une synchronisation complète sur [catalog] en exploitant
  /// optionnellement [activeProject] (Event Storming et Personas).
  static ContextMapSyncResult syncFromCatalog(
    DomainCatalog catalog, {
    SpecForgeProject? activeProject,
  }) {
    var addedBcs = 0;
    const addedCaps = 0;
    var addedApis = 0;
    var addedEvents = 0;
    var addedDeps = 0;
    var addedActors = 0;
    var addedContainers = 0;
    var addedC4Rels = 0;

    final bcs = List<BoundedContext>.from(catalog.boundedContexts);
    final caps = List<EnterpriseCapability>.from(catalog.enterpriseCapabilities);
    final deps = List<ContextDependency>.from(catalog.contextDependencies);
    final c4Actors = List<C4Actor>.from(catalog.c4Architecture.actors);
    final c4Containers = List<C4ContainerNode>.from(
      catalog.c4Architecture.containers,
    );
    final c4Relations = List<C4Relation>.from(catalog.c4Architecture.relations);

    // 1. Créer un Bounded Context initial pour chaque domaine qui n'en possède pas encore.
    for (final domain in catalog.domains) {
      final hasBc = bcs.any((bc) => bc.domainId == domain.id);
      if (hasBc) continue;
      final internalSystems = catalog.microservices
          .where((s) => s.domainId == domain.id && !s.kind.isExternal)
          .map((s) => s.id)
          .toList();
      final bcId = _uniqueId(
        'bc_${domain.domainCode}',
        bcs.map((e) => e.id).toSet(),
      );
      bcs.add(
        BoundedContext(
          id: bcId,
          domainId: domain.id,
          code: domain.domainCode,
          name: domain.name,
          description: domain.description,
          systemIds: internalSystems,
          isActive: domain.isActive,
        ),
      );
      addedBcs++;
    }

    BoundedContext? primaryBcForDomain(String domainId, {String? serviceId}) {
      if (serviceId != null && serviceId.isNotEmpty) {
        final byService = bcs
            .where((bc) => bc.systemIds.contains(serviceId))
            .firstOrNull;
        if (byService != null) return byService;
      }
      return bcs.where((bc) => bc.domainId == domainId).firstOrNull;
    }

    void replaceBc(BoundedContext updated) {
      final index = bcs.indexWhere((bc) => bc.id == updated.id);
      if (index >= 0) bcs[index] = updated;
    }

    // 2. Maintenir les liens ArchiMate « Realization » existants entre
    // Business Capabilities (Strategy) et Application Functions (Application)
    // sans jamais promouvoir une fonction applicative en Business Capability.
    for (final service in catalog.microservices) {
      final targetBc = primaryBcForDomain(
        service.domainId,
        serviceId: service.id,
      );
      for (final sysCap in service.capabilities) {
        for (var i = 0; i < caps.length; i++) {
          final existing = caps[i];
          if (!existing.linkedSystemCapabilityIds.contains(sysCap.id)) continue;
          final nextLinkedDomains = <String>{
            ...existing.linkedDomainIds,
            service.domainId,
          };
          final nextLinkedBcs = <String>{
            ...existing.linkedBoundedContextIds,
            if (targetBc != null) targetBc.id,
          };
          if (nextLinkedDomains.length != existing.linkedDomainIds.length ||
              nextLinkedBcs.length != existing.linkedBoundedContextIds.length) {
            caps[i] = existing.copyWith(
              linkedDomainIds: nextLinkedDomains.toList(),
              linkedBoundedContextIds: nextLinkedBcs.toList(),
            );
          }
        }
      }
    }

    // Rattacher aussi les capabilityIds sur chaque BoundedContext.
    for (var i = 0; i < bcs.length; i++) {
      final bc = bcs[i];
      final linkedCapIds = <String>{
        ...bc.capabilityIds,
        for (final cap in caps)
          if (cap.linkedBoundedContextIds.contains(bc.id)) cap.id,
      };
      if (linkedCapIds.length != bc.capabilityIds.length) {
        bcs[i] = bc.copyWith(capabilityIds: linkedCapIds.toList());
      }
    }

    // 3. Synchroniser les APIs exposées et événements publiés depuis inboundEndpoints.
    for (final domain in catalog.domains) {
      final inbound = domain.inboundEndpoints;
      if (inbound == null || inbound.endpoints.isEmpty) continue;
      for (final ep in inbound.endpoints) {
        final details = inbound.detailsFor(ep.id);
        final targetBc = primaryBcForDomain(
          domain.id,
          serviceId: details.serviceId,
        );
        if (targetBc == null) continue;
        final method = DomainInboundEndpoints.methodOf(ep);
        final path = DomainInboundEndpoints.pathOf(ep);
        final isAsync = DomainInboundEndpoints.isAsyncEndpoint(ep);
        if (isAsync) {
          final sourceRef = 'inbound:${domain.id}:${ep.id}';
          final exists = targetBc.publishedEvents.any(
            (e) =>
                e.linkedSourceRef == sourceRef ||
                e.name.toLowerCase() ==
                    (details.messageName.isNotEmpty ? details.messageName : path)
                        .toLowerCase(),
          );
          if (exists) continue;
          final eventName = details.messageName.trim().length >= 2
              ? details.messageName.trim()
              : (details.title.trim().length >= 2 ? details.title.trim() : path);
          if (eventName.trim().length < 2) continue;
          replaceBc(
            targetBc.copyWith(
              publishedEvents: [
                ...targetBc.publishedEvents,
                PublishedEventSpec(
                  id: 'evt_${shortid.generate()}',
                  name: eventName.trim(),
                  channel: path,
                  description: details.description,
                  ownerServiceId: details.serviceId,
                  linkedSourceRef: sourceRef,
                ),
              ],
            ),
          );
          addedEvents++;
        } else {
          final isGraphQl = DomainInboundEndpoints.isGraphQlEndpoint(ep);
          final protoLabel = isGraphQl ? 'GraphQL' : 'REST';
          final key = '$method $path';
          final exists = targetBc.exposedApis.any(
            (a) =>
                a.linkedInboundEndpointName == ep.id ||
                '${a.protocol} ${a.endpoint}'.toLowerCase() ==
                    '${protoLabel.toLowerCase()} $path'.toLowerCase() ||
                a.name.toLowerCase() == key.toLowerCase(),
          );
          if (exists) continue;
          final apiName = details.title.trim().length >= 2
              ? details.title.trim()
              : key;
          replaceBc(
            targetBc.copyWith(
              exposedApis: [
                ...targetBc.exposedApis,
                ExposedApiSpec(
                  id: 'api_${shortid.generate()}',
                  name: apiName,
                  protocol: protoLabel,
                  endpoint: isGraphQl
                      ? '${details.effectiveGraphQlEndpoint} ($method $path)'
                      : '$method $path',
                  description: details.description,
                  ownerServiceId: details.serviceId,
                  linkedInboundEndpointName: ep.id,
                ),
              ],
            ),
          );
          addedApis++;
        }
      }
    }

    // 4. Synchroniser événements publiés et dépendances depuis outboundMappings.
    for (final domain in catalog.domains) {
      final outbound = domain.outboundMappings;
      if (outbound == null || outbound.calls.isEmpty) continue;
      for (final call in outbound.calls) {
        final details = outbound.detailsFor(call.id);
        final sourceBc = primaryBcForDomain(
          domain.id,
          serviceId: details.serviceId,
        );
        if (sourceBc == null) continue;
        final isAsync = DomainOutboundMappings.isAsyncCall(call);
        final isGraphQl = DomainOutboundMappings.isGraphQlCall(call);
        final path = DomainOutboundMappings.pathOf(call);
        final method = DomainOutboundMappings.methodOf(call);

        if (isAsync) {
          final sourceRef = 'outbound:${domain.id}:${call.id}';
          final eventName = details.messageName.trim().length >= 2
              ? details.messageName.trim()
              : (details.title.trim().length >= 2 ? details.title.trim() : path);
          if (eventName.trim().length >= 2) {
            final exists = sourceBc.publishedEvents.any(
              (e) =>
                  e.linkedSourceRef == sourceRef ||
                  e.name.toLowerCase() == eventName.trim().toLowerCase(),
            );
            if (!exists) {
              replaceBc(
                sourceBc.copyWith(
                  publishedEvents: [
                    ...sourceBc.publishedEvents,
                    PublishedEventSpec(
                      id: 'evt_${shortid.generate()}',
                      name: eventName.trim(),
                      channel: path,
                      description: details.description,
                      ownerServiceId: details.serviceId,
                      linkedSourceRef: sourceRef,
                    ),
                  ],
                ),
              );
              addedEvents++;
            }
          }
        }

        final targetServiceId = details.targetServiceId?.trim();
        if (targetServiceId != null &&
            targetServiceId.isNotEmpty &&
            catalog.serviceById(targetServiceId) != null) {
          final depExists = deps.any(
            (d) =>
                d.linkedOutboundCallId == '${domain.id}:${call.id}' ||
                (d.sourceContextId == sourceBc.id &&
                    d.targetSystemId == targetServiceId &&
                    d.contractOrEvent.toLowerCase() ==
                        '$method $path'.toLowerCase()),
          );
          if (!depExists) {
            final targetBc = bcs
                .where(
                  (bc) =>
                      bc.id != sourceBc.id &&
                      bc.systemIds.contains(targetServiceId),
                )
                .firstOrNull;
            deps.add(
              ContextDependency(
                id: 'dep_${shortid.generate()}',
                sourceContextId: sourceBc.id,
                sourceServiceId: details.serviceId,
                targetContextId: targetBc?.id,
                targetSystemId: targetServiceId,
                mode: isAsync
                    ? ContextDependencyMode.asyncEvent
                    : ContextDependencyMode.syncApi,
                protocol: isAsync
                    ? (details.asyncProtocol.isNotEmpty
                          ? details.asyncProtocol
                          : 'AsyncAPI')
                    : (isGraphQl ? 'GraphQL' : 'REST / HTTP'),
                contractOrEvent: details.title.trim().isNotEmpty
                    ? details.title.trim()
                    : '$method $path',
                description: details.description,
                linkedOutboundCallId: '${domain.id}:${call.id}',
              ),
            );
            addedDeps++;
          }
        }
      }
    }

    // 5. Enrichir Events publiés & Acteurs C4 depuis le projet Spec actif.
    if (activeProject != null) {
      for (final persona in activeProject.vision.personas) {
        final trimmed = persona.name.trim();
        if (trimmed.length < 2) continue;
        final exists = c4Actors.any(
          (a) =>
              a.linkedPersonaName.toLowerCase() == trimmed.toLowerCase() ||
              a.name.toLowerCase() == trimmed.toLowerCase(),
        );
        if (!exists) {
          c4Actors.add(
            C4Actor(
              id: _uniqueId(
                'actor_${_slugify(trimmed)}',
                c4Actors.map((e) => e.id).toSet(),
              ),
              name: trimmed,
              description: persona.goals.isNotEmpty
                  ? persona.goals.join(' · ')
                  : persona.role,
              linkedPersonaName: trimmed,
            ),
          );
          addedActors++;
        }
      }

      for (final feature in activeProject.allFeatures) {
        for (final doc in feature.eventStorming.documents) {
          final bcNameNorm = doc.meta.boundedContext.trim().toLowerCase();
          final domNorm = doc.meta.domain.trim().toLowerCase();
          final targetBc = bcs.where((bc) {
            if (bcNameNorm.isNotEmpty &&
                (bc.name.toLowerCase() == bcNameNorm ||
                    bc.code.toLowerCase() == bcNameNorm)) {
              return true;
            }
            if (domNorm.isNotEmpty) {
              final domain = catalog.domains
                  .where((d) => d.id == bc.domainId)
                  .firstOrNull;
              if (domain != null &&
                  (domain.name.toLowerCase() == domNorm ||
                      domain.domainCode.toLowerCase() == domNorm)) {
                return true;
              }
            }
            return false;
          }).firstOrNull;
          if (targetBc == null) continue;
          var currentBc = targetBc;
          for (final step in doc.flow) {
            final ev = step.domainEvent;
            if (ev == null || ev.name.trim().length < 2) continue;
            final exists = currentBc.publishedEvents.any(
              (existing) =>
                  existing.name.toLowerCase() == ev.name.trim().toLowerCase(),
            );
            if (exists) continue;
            currentBc = currentBc.copyWith(
              publishedEvents: [
                ...currentBc.publishedEvents,
                PublishedEventSpec(
                  id: 'evt_${shortid.generate()}',
                  name: ev.name.trim(),
                  payloadSummary: ev.data,
                  linkedSourceRef: 'event_storming:${doc.id}:${ev.id}',
                ),
              ],
            );
            replaceBc(currentBc);
            addedEvents++;
          }
        }
      }
    }

    // 6. Synchroniser les conteneurs C4 depuis les Applicatifs (Microservice).
    final usedC4Ids = <String>{
      for (final a in c4Actors) a.id,
      for (final c in c4Containers) c.id,
      for (final bc in bcs) bc.id,
    };
    for (final service in catalog.microservices) {
      final exists = c4Containers.any(
        (c) => c.linkedMicroserviceId == service.id,
      );
      if (exists) continue;
      final owningBc = bcs
          .where((bc) => bc.systemIds.contains(service.id))
          .firstOrNull ??
          (service.kind.isExternal
              ? null
              : bcs.where((bc) => bc.domainId == service.domainId).firstOrNull);
      final techStack = catalog.techStackForService(service);
      final technology = techStack?.name ??
          (service.vendor.trim().isNotEmpty
              ? service.vendor.trim()
              : service.kind.label);
      final containerId = _uniqueId('c4_${service.serviceCode}', usedC4Ids);
      usedC4Ids.add(containerId);
      c4Containers.add(
        C4ContainerNode(
          id: containerId,
          name: service.name,
          technology: technology,
          kind: _inferC4ContainerKind(service),
          description: service.description,
          boundedContextId: owningBc?.id,
          linkedMicroserviceId: service.id,
        ),
      );
      addedContainers++;
    }

    // 7. Synchroniser des flux C4 de base depuis les relations Context Map & Dépendances.
    String? primaryContainerForBc(String bcId) {
      final inBc = c4Containers
          .where((c) => c.boundedContextId == bcId && !c.kind.isExternal)
          .toList();
      if (inBc.isEmpty) return null;
      return inBc
              .where((c) => c.kind == C4ContainerKind.apiService)
              .firstOrNull
              ?.id ??
          inBc.first.id;
    }

    for (final rel in catalog.contextMapRelations) {
      final src = primaryContainerForBc(rel.downstreamContextId) ??
          rel.downstreamContextId;
      final dst = primaryContainerForBc(rel.upstreamContextId) ??
          rel.upstreamContextId;
      if (src == dst) continue;
      final exists = c4Relations.any(
        (r) => r.sourceId == src && r.targetId == dst,
      );
      if (exists) continue;
      c4Relations.add(
        C4Relation(
          id: 'c4rel_${shortid.generate()}',
          sourceId: src,
          targetId: dst,
          label: rel.description.trim().isNotEmpty
              ? rel.description.trim()
              : 'Consomme (${rel.relationType.shortCode})',
          technology: rel.protocol.trim().isNotEmpty
              ? rel.protocol.trim()
              : rel.dependencyMode.label,
          isAsync: rel.dependencyMode == ContextDependencyMode.asyncEvent,
        ),
      );
      addedC4Rels++;
    }

    for (final dep in deps) {
      final src = (dep.sourceServiceId != null
              ? c4Containers
                    .where((c) => c.linkedMicroserviceId == dep.sourceServiceId)
                    .firstOrNull
                    ?.id
              : null) ??
          primaryContainerForBc(dep.sourceContextId) ??
          dep.sourceContextId;
      final dst = (dep.targetSystemId != null
              ? c4Containers
                    .where((c) => c.linkedMicroserviceId == dep.targetSystemId)
                    .firstOrNull
                    ?.id
              : null) ??
          (dep.targetContextId != null
              ? primaryContainerForBc(dep.targetContextId!) ??
                    dep.targetContextId
              : null);
      if (dst == null || src == dst) continue;
      final exists = c4Relations.any(
        (r) => r.sourceId == src && r.targetId == dst,
      );
      if (exists) continue;
      c4Relations.add(
        C4Relation(
          id: 'c4rel_${shortid.generate()}',
          sourceId: src,
          targetId: dst,
          label: dep.contractOrEvent.trim().isNotEmpty
              ? dep.contractOrEvent.trim()
              : (dep.description.trim().isNotEmpty
                    ? dep.description.trim()
                    : 'Dépend de'),
          technology: dep.protocol.trim().isNotEmpty
              ? dep.protocol.trim()
              : dep.mode.label,
          isAsync: dep.mode == ContextDependencyMode.asyncEvent,
        ),
      );
      addedC4Rels++;
    }

    final nextC4 = catalog.c4Architecture.copyWith(
      systemTitle: catalog.c4Architecture.systemTitle.trim().isEmpty
          ? (activeProject?.name ?? 'Système d’Information')
          : catalog.c4Architecture.systemTitle,
      actors: c4Actors,
      containers: c4Containers,
      relations: c4Relations,
    );

    final rawNextCatalog = catalog.copyWith(
      boundedContexts: bcs,
      contextDependencies: deps,
      enterpriseCapabilities: caps,
      c4Architecture: nextC4,
      updatedAt: DateTime.now().toUtc(),
    );

    // Si des domaines ou endpoints entrants proviennent d'un import Reverse
    // Design Backend (ou Reverse Spec), propager automatiquement le marquage
    // de modération sur les éléments nouvellement créés par la synchronisation.
    final reverseDesignDomainIds = <String>{
      for (final log in catalog.auditLog)
        if (log.actorUsername == 'reverse-design-backend' &&
            log.domainId.isNotEmpty)
          log.domainId,
    };
    final hasReverseDesignEndpoints = catalog.reverseSpecModeration.entries.values
        .any((e) => e.origin == ReverseSpecModerationOrigin.reverseDesign);
    final nextCatalog =
        (reverseDesignDomainIds.isNotEmpty || hasReverseDesignEndpoints)
        ? ContextMapModerationTracker.recordCatalogChanges(
            before: catalog,
            after: rawNextCatalog,
            origin: ReverseSpecModerationOrigin.reverseDesign,
            sourceContext: 'Synchronisation Reverse Design',
            assessment: ReverseSpecAssessment.observed,
          )
        : rawNextCatalog;
    nextCatalog.validate();

    return ContextMapSyncResult(
      catalog: nextCatalog,
      summary: ContextMapSyncSummary(
        addedBoundedContexts: addedBcs,
        addedCapabilities: addedCaps,
        addedApis: addedApis,
        addedEvents: addedEvents,
        addedDependencies: addedDeps,
        addedC4Actors: addedActors,
        addedC4Containers: addedContainers,
        addedC4Relations: addedC4Rels,
      ),
    );
  }

  static C4ContainerKind _inferC4ContainerKind(Microservice service) {
    switch (service.kind) {
      case DomainSystemKind.webFront:
        return C4ContainerKind.webApp;
      case DomainSystemKind.mobileApp:
        return C4ContainerKind.mobileApp;
      case DomainSystemKind.bff:
        return C4ContainerKind.bff;
      case DomainSystemKind.microservice:
      case DomainSystemKind.monolith:
        return C4ContainerKind.apiService;
      case DomainSystemKind.worker:
        return C4ContainerKind.worker;
      case DomainSystemKind.dataStore:
        final haystack =
            '${service.name} ${service.serviceCode} ${service.description} ${service.vendor}'
                .toLowerCase();
        if (haystack.contains('redis') ||
            haystack.contains('memcached') ||
            haystack.contains('valkey') ||
            haystack.contains('cache')) {
          return C4ContainerKind.cache;
        }
        return C4ContainerKind.database;
      case DomainSystemKind.messaging:
        return C4ContainerKind.messageBroker;
      case DomainSystemKind.externalApp:
        return C4ContainerKind.externalSystem;
      case DomainSystemKind.openSourceTool:
        final haystack =
            '${service.name} ${service.serviceCode} ${service.description} ${service.vendor}'
                .toLowerCase();
        if (haystack.contains('kafka') ||
            haystack.contains('rabbit') ||
            haystack.contains('nats') ||
            haystack.contains('pulsar') ||
            haystack.contains('broker') ||
            haystack.contains('queue')) {
          return C4ContainerKind.messageBroker;
        }
        if (haystack.contains('redis') ||
            haystack.contains('memcached') ||
            haystack.contains('cache')) {
          return C4ContainerKind.cache;
        }
        if (haystack.contains('postgres') ||
            haystack.contains('mysql') ||
            haystack.contains('mongo') ||
            haystack.contains('elastic') ||
            haystack.contains('minio') ||
            haystack.contains('database') ||
            haystack.contains('bdd') ||
            haystack.contains('sql')) {
          return C4ContainerKind.database;
        }
        return C4ContainerKind.apiService;
    }
  }

  static String _slugify(String raw) {
    final lower = raw
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (lower.length >= 2) {
      return lower.length > 48 ? lower.substring(0, 48) : lower;
    }
    return 'item-${shortid.generate().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}';
  }

  static String _uniqueId(String base, Set<String> taken) {
    final cleaned = base.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    if (!taken.contains(cleaned)) return cleaned;
    var index = 2;
    while (taken.contains('${cleaned}_$index')) {
      index++;
    }
    return '${cleaned}_$index';
  }
}
