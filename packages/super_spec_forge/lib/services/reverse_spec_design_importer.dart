/// Importeur non destructif du volet Urbanisme & Architecture d'un
/// [ReverseSpecBundle] dans le [DomainCatalog] (Domaines fonctionnels,
/// Capability Map, Bounded Contexts + APIs/Events, Context Map DDD,
/// Dépendances, Applicatifs/Systèmes et Modèle C4) avec marquage de modération
/// Reverse Spec ([ReverseSpecDesignImporter], [ReverseSpecDesignImportStats]).
library;

import 'package:flutter/foundation.dart';

import '../models/c4_architecture_spec.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/reverse_spec_bundle.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/system_capability.dart';

/// Statistiques des nouveaux actifs ajoutés au [DomainCatalog].
@immutable
class ReverseSpecDesignImportStats {
  /// Construit un récapitulatif d'import urbanisme.
  const ReverseSpecDesignImportStats({
    this.domainsAdded = 0,
    this.capabilitiesAdded = 0,
    this.boundedContextsAdded = 0,
    this.contextMapRelationsAdded = 0,
    this.dependenciesAdded = 0,
    this.systemsAdded = 0,
    this.c4ContainersAdded = 0,
  });

  /// Domaines fonctionnels ajoutés.
  final int domainsAdded;

  /// Capacités d'entreprise ajoutées.
  final int capabilitiesAdded;

  /// Bounded Contexts ajoutés.
  final int boundedContextsAdded;

  /// Relations Context Map DDD ajoutées.
  final int contextMapRelationsAdded;

  /// Dépendances techniques ajoutées.
  final int dependenciesAdded;

  /// Applicatifs / systèmes ajoutés.
  final int systemsAdded;

  /// Conteneurs C4 ajoutés.
  final int c4ContainersAdded;

  /// Nombre total d'actifs d'urbanisme ajoutés.
  int get totalAdded =>
      domainsAdded +
      capabilitiesAdded +
      boundedContextsAdded +
      contextMapRelationsAdded +
      dependenciesAdded +
      systemsAdded +
      c4ContainersAdded;
}

/// Résultat d'une fusion non destructive dans [DomainCatalog].
@immutable
class ReverseSpecDesignImportResult {
  /// Construit le résultat de fusion Design.
  const ReverseSpecDesignImportResult({
    required this.catalog,
    required this.stats,
  });

  /// Catalogue Design enrichi et validé.
  final DomainCatalog catalog;

  /// Compteurs des éléments ajoutés.
  final ReverseSpecDesignImportStats stats;
}

/// Fusionne de manière strictement non destructive les actifs d'urbanisme
/// (Domaines, Capabilities, Bounded Contexts, Context Map, Dépendances,
/// Applicatifs et Modèle C4) d'un [ReverseSpecBundle] dans un [DomainCatalog].
abstract final class ReverseSpecDesignImporter {
  /// Fusionne les Bounded Contexts sélectionnés de [bundle] dans [existing].
  static ReverseSpecDesignImportResult mergeIntoCatalog({
    required DomainCatalog existing,
    required ReverseSpecBundle bundle,
    required Set<String> selectedBoundedContextIds,
  }) {
    final selectedBcs = bundle.boundedContexts
        .where((bc) => selectedBoundedContextIds.contains(bc.id))
        .toList(growable: false);
    if (selectedBcs.isEmpty) {
      return ReverseSpecDesignImportResult(
        catalog: existing,
        stats: const ReverseSpecDesignImportStats(),
      );
    }

    final selectedBcIdSet = {for (final bc in selectedBcs) bc.id};
    final moderationEntries = <ReverseSpecModerationEntry>[];

    // 1. Domaines fonctionnels
    final domains = List<FunctionalDomain>.from(existing.domains);
    final domainIdMap = <String, String>{};
    final usedDomainCodes = {
      for (final d in domains) d.domainCode.toLowerCase(),
    };
    var domainsAdded = 0;

    final referencedDomainIds = <String>{
      for (final bc in selectedBcs) ...bc.domainIds,
    };
    final sourceDomains = bundle.domains
        .where((d) => referencedDomainIds.isEmpty || referencedDomainIds.contains(d.id))
        .toList(growable: false);
    if (sourceDomains.isEmpty) {
      // Garantir au moins 1 domaine parent pour les BC sélectionnés
      final fallbackName = selectedBcs.first.name;
      final existingFallback = domains.firstOrNull;
      if (existingFallback != null) {
        domainIdMap['__default__'] = existingFallback.id;
      } else {
        final code = _uniqueKebabCode(fallbackName, usedDomainCodes, fallback: 'domaine');
        final created = FunctionalDomain(
          id: 'dom_$code',
          domainCode: code,
          name: _clampLen(fallbackName, 255),
          description: _clampLen(bundle.audit.summary, 2000),
        );
        domains.add(created);
        domainIdMap['__default__'] = created.id;
        domainsAdded++;
      }
    } else {
      for (final srcDom in sourceDomains) {
        final match = domains
            .where(
              (d) =>
                  d.id == srcDom.id ||
                  d.name.trim().toLowerCase() == srcDom.name.trim().toLowerCase(),
            )
            .firstOrNull;
        if (match != null) {
          domainIdMap[srcDom.id] = match.id;
          continue;
        }
        final code = _uniqueKebabCode(
          srcDom.name,
          usedDomainCodes,
          fallback: 'domaine',
        );
        final created = FunctionalDomain(
          id: srcDom.id,
          domainCode: code,
          name: _clampLen(srcDom.name, 255),
          description: _clampLen(srcDom.description, 2000),
        );
        domains.add(created);
        domainIdMap[srcDom.id] = created.id;
        domainsAdded++;
      }
    }

    String resolveDomainId(List<String> candidateDomainIds) {
      for (final rawId in candidateDomainIds) {
        if (domainIdMap[rawId] case final mapped?) return mapped;
      }
      return domains.first.id;
    }

    // 2. Applicatifs / Systèmes (Microservice)
    final microservices = List<Microservice>.from(existing.microservices);
    final systemIdMap = <String, String>{};
    final usedServiceCodesByDomain = <String, Set<String>>{};
    for (final s in microservices) {
      usedServiceCodesByDomain
          .putIfAbsent(s.domainId, () => <String>{})
          .add(s.serviceCode.toLowerCase());
    }
    var systemsAdded = 0;

    final referencedSystemIds = <String>{
      for (final bc in selectedBcs) ...bc.systemIds,
      for (final dep in bundle.dependencies)
        if (selectedBcIdSet.contains(dep.sourceContextId) ||
            selectedBcIdSet.contains(dep.targetContextId)) ...[
          if (dep.sourceSystemId.isNotEmpty) dep.sourceSystemId,
          if (dep.targetSystemId.isNotEmpty) dep.targetSystemId,
        ],
    };
    final sourceSystems = <String, ReverseSpecSystem>{
      for (final s in bundle.systems) s.id: s,
      for (final bcId in selectedBcIdSet)
        if (bundle.contextFilesByBcId[bcId] case final ctx?)
          for (final s in ctx.systems) s.id: s,
    };

    for (final sys in sourceSystems.values) {
      if (referencedSystemIds.isNotEmpty && !referencedSystemIds.contains(sys.id)) {
        continue;
      }
      final match = microservices
          .where(
            (m) =>
                m.id == sys.id ||
                m.name.trim().toLowerCase() == sys.name.trim().toLowerCase(),
          )
          .firstOrNull;
      if (match != null) {
        systemIdMap[sys.id] = match.id;
        continue;
      }
      final parentBc = selectedBcs
          .where((bc) => bc.systemIds.contains(sys.id))
          .firstOrNull;
      final domId = resolveDomainId(parentBc?.domainIds ?? const <String>[]);
      final usedCodes = usedServiceCodesByDomain.putIfAbsent(
        domId,
        () => <String>{},
      );
      final code = _uniqueKebabCode(sys.name, usedCodes, fallback: 'service');
      final created = Microservice(
        id: sys.id,
        domainId: domId,
        serviceCode: code,
        name: _clampLen(sys.name, 255),
        kind: DomainSystemKind.fromJson(sys.kind),
        description: _clampLen(sys.description, 2000),
      );
      microservices.add(created);
      systemIdMap[sys.id] = created.id;
      systemsAdded++;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.system,
          artifactId: created.id,
          sourceContext: parentBc?.name ?? 'Index global',
        ),
      );
    }

    // 3. Enterprise Capabilities (Capability Map)
    final capabilities = List<EnterpriseCapability>.from(
      existing.enterpriseCapabilities,
    );
    final capIdMap = <String, String>{};
    final usedCapCodes = {
      for (final c in capabilities) c.code.toLowerCase(),
    };
    var capabilitiesAdded = 0;

    final referencedCapIds = <String>{
      for (final bc in selectedBcs) ...bc.capabilityIds,
    };
    final sourceCaps = <String, ReverseSpecCapability>{
      for (final c in bundle.capabilities) c.id: c,
      for (final bcId in selectedBcIdSet)
        if (bundle.contextFilesByBcId[bcId] case final ctx?)
          for (final c in ctx.capabilities) c.id: c,
    };

    for (final cap in sourceCaps.values) {
      final matchesBc =
          referencedCapIds.contains(cap.id) ||
          cap.boundedContextIds.any(selectedBcIdSet.contains);
      if (!matchesBc) continue;
      final match = capabilities
          .where(
            (c) =>
                c.id == cap.id ||
                c.name.trim().toLowerCase() == cap.name.trim().toLowerCase(),
          )
          .firstOrNull;
      if (match != null) {
        capIdMap[cap.id] = match.id;
        continue;
      }
      final code = _uniqueKebabCode(cap.name, usedCapCodes, fallback: 'cap');
      final created = EnterpriseCapability(
        id: cap.id,
        code: code,
        name: _clampLen(cap.name, 255),
        description: _clampLen(cap.description, 2000),
        linkedDomainIds: [
          for (final dId in cap.domainIds) ?domainIdMap[dId],
        ],
        linkedBoundedContextIds: [
          for (final bcId in cap.boundedContextIds)
            if (selectedBcIdSet.contains(bcId)) bcId,
        ],
      );
      capabilities.add(created);
      capIdMap[cap.id] = created.id;
      capabilitiesAdded++;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.capability,
          artifactId: created.id,
          sourceContext: 'Capability Map',
        ),
      );
    }

    // 4. Bounded Contexts (+ exposedApis + publishedEvents)
    final boundedContexts = List<BoundedContext>.from(existing.boundedContexts);
    final bcIdMap = <String, String>{};
    final usedBcCodes = {for (final b in boundedContexts) b.code.toLowerCase()};
    var boundedContextsAdded = 0;

    for (final bc in selectedBcs) {
      final match = boundedContexts
          .where(
            (b) =>
                b.id == bc.id ||
                b.code.toLowerCase() == bc.slug.toLowerCase() ||
                b.name.trim().toLowerCase() == bc.name.trim().toLowerCase(),
          )
          .firstOrNull;
      if (match != null) {
        bcIdMap[bc.id] = match.id;
        continue;
      }

      final ctxFile = bundle.contextFilesByBcId[bc.id];
      final eventsById = <String, ReverseSpecDomainEvent>{
        if (ctxFile != null)
          for (final e in ctxFile.domainEvents) e.id: e,
      };
      final exposedApis = <ExposedApiSpec>[];
      final seenApiIds = <String>{};
      for (final api in bc.exposedApis) {
        if (!seenApiIds.add(api.id)) continue;
        final safeName = _clampLen(api.name, 255);
        if (safeName.length < 2) continue;
        exposedApis.add(
          ExposedApiSpec(
            id: api.id,
            name: safeName,
            protocol: _clampLen(
              api.protocol.isEmpty ? 'REST' : api.protocol,
              64,
            ),
            endpoint: _clampLen(api.endpoint, 255),
            description: _clampLen(api.description, 2000),
            ownerServiceId: systemIdMap[api.systemId],
          ),
        );
      }

      final publishedEvents = <PublishedEventSpec>[];
      final seenEvIds = <String>{};
      for (final evId in bc.publishedEventIds) {
        if (!seenEvIds.add(evId)) continue;
        final ev = eventsById[evId];
        final evName = _clampLen(ev?.name ?? evId, 255);
        if (evName.length < 2) continue;
        publishedEvents.add(
          PublishedEventSpec(
            id: evId,
            name: evName,
            description: _clampLen(ev?.description ?? '', 2000),
            payloadSummary: ev?.data ?? const <String>[],
          ),
        );
      }

      final code = _uniqueKebabCode(bc.slug, usedBcCodes, fallback: 'contexte');
      final created = BoundedContext(
        id: bc.id,
        domainId: resolveDomainId(bc.domainIds),
        code: code,
        name: _clampLen(bc.name, 255),
        description: _clampLen(bc.description, 2000),
        ownerTeam: _clampLen(bc.ownerTeam, 255),
        strategicType: CapabilityStrategicType.fromJson(
          bc.strategicType,
          defaultValue: CapabilityStrategicType.core,
        ),
        systemIds: [for (final sId in bc.systemIds) ?systemIdMap[sId]],
        capabilityIds: [for (final cId in bc.capabilityIds) ?capIdMap[cId]],
        exposedApis: exposedApis,
        publishedEvents: publishedEvents,
      );
      boundedContexts.add(created);
      bcIdMap[bc.id] = created.id;
      boundedContextsAdded++;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.boundedContext,
          artifactId: created.id,
          assessment: ReverseSpecAssessment.fromJson(bc.assessment),
          sourceContext: bc.name,
          evidenceRefs: bundle.resolveEvidenceRefs(bc.evidenceIds),
        ),
      );
    }

    // 5. Relations Context Map DDD
    final relations = List<ContextMapRelation>.from(
      existing.contextMapRelations,
    );
    final existingRelIds = {for (final r in relations) r.id};
    var relationsAdded = 0;

    for (final rel in bundle.contextMapRelations) {
      final up = bcIdMap[rel.upstreamContextId];
      final down = bcIdMap[rel.downstreamContextId];
      if (up == null || down == null || up == down) continue;
      if (existingRelIds.contains(rel.id)) continue;
      final alreadyPair = relations.any(
        (r) =>
            r.upstreamContextId == up &&
            r.downstreamContextId == down &&
            r.relationType.name == rel.relationType,
      );
      if (alreadyPair) continue;
      final created = ContextMapRelation(
        id: rel.id,
        upstreamContextId: up,
        downstreamContextId: down,
        relationType: _parseDddRelationType(rel.relationType),
        dependencyMode: _parseDependencyMode(rel.dependencyMode),
        description: _clampLen(rel.description, 2000),
        consumedApis: rel.consumedApiIds,
        consumedEvents: rel.consumedEventIds,
      );
      relations.add(created);
      existingRelIds.add(created.id);
      relationsAdded++;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.contextMapRelation,
          artifactId: created.id,
          assessment: ReverseSpecAssessment.fromJson(rel.assessment),
          sourceContext: 'Context Map DDD',
          evidenceRefs: bundle.resolveEvidenceRefs(rel.evidenceIds),
        ),
      );
    }

    // 6. Dépendances techniques
    final dependencies = List<ContextDependency>.from(
      existing.contextDependencies,
    );
    final existingDepIds = {for (final d in dependencies) d.id};
    var dependenciesAdded = 0;

    for (final dep in bundle.dependencies) {
      final srcBc = bcIdMap[dep.sourceContextId];
      if (srcBc == null) continue;
      final tgtBc = bcIdMap[dep.targetContextId];
      final tgtSys = systemIdMap[dep.targetSystemId];
      if (tgtBc == null && tgtSys == null) continue;
      if (tgtBc == srcBc && tgtSys == null) continue;
      if (existingDepIds.contains(dep.id)) continue;
      final created = ContextDependency(
        id: dep.id,
        sourceContextId: srcBc,
        sourceServiceId: systemIdMap[dep.sourceSystemId],
        targetContextId: tgtBc,
        targetSystemId: tgtSys,
        mode: _parseDependencyMode(dep.mode),
        criticality: _parseCriticality(dep.criticality),
        protocol: _clampLen(dep.protocol, 120),
        contractOrEvent: _clampLen(dep.contractOrEvent, 255),
        description: _clampLen(dep.description, 2000),
      );
      dependencies.add(created);
      existingDepIds.add(created.id);
      dependenciesAdded++;
    }

    // 7. Modèle C4 (actors, containers, relations)
    final c4Actors = List<C4Actor>.from(existing.c4Architecture.actors);
    final existingActorIds = {for (final a in c4Actors) a.id};
    for (final actor in bundle.c4Model.actors) {
      if (existingActorIds.contains(actor.id)) continue;
      final safeName = _clampLen(actor.name, 255);
      if (safeName.length < 2) continue;
      c4Actors.add(
        C4Actor(
          id: actor.id,
          name: safeName,
          description: _clampLen(actor.description, 2000),
          isExternal: actor.isExternal,
        ),
      );
      existingActorIds.add(actor.id);
    }

    final c4Containers = List<C4ContainerNode>.from(
      existing.c4Architecture.containers,
    );
    final existingContainerIds = {for (final c in c4Containers) c.id};
    var c4ContainersAdded = 0;
    for (final container in bundle.c4Model.containers) {
      if (existingContainerIds.contains(container.id)) continue;
      final mappedBc = bcIdMap[container.boundedContextId];
      final mappedSys = systemIdMap[container.systemId];
      if (container.boundedContextId.isNotEmpty &&
          mappedBc == null &&
          mappedSys == null) {
        continue;
      }
      final safeName = _clampLen(container.name, 255);
      if (safeName.length < 2) continue;
      final created = C4ContainerNode(
        id: container.id,
        name: safeName,
        technology: _clampLen(container.technology, 255),
        kind: _parseC4ContainerKind(container.kind),
        description: _clampLen(container.description, 2000),
        boundedContextId: mappedBc,
        linkedMicroserviceId: mappedSys,
      );
      c4Containers.add(created);
      existingContainerIds.add(created.id);
      c4ContainersAdded++;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.c4Container,
          artifactId: created.id,
          assessment: ReverseSpecAssessment.fromJson(container.assessment),
          sourceContext: 'Modèle C4',
          evidenceRefs: bundle.resolveEvidenceRefs(container.evidenceIds),
        ),
      );
    }

    final validC4NodeIds = <String>{
      ...existingActorIds,
      ...existingContainerIds,
      for (final bc in boundedContexts) bc.id,
    };
    final c4Relations = List<C4Relation>.from(
      existing.c4Architecture.relations,
    );
    final existingC4RelIds = {for (final r in c4Relations) r.id};
    for (final rel in bundle.c4Model.relations) {
      if (existingC4RelIds.contains(rel.id)) continue;
      if (rel.sourceId == rel.targetId) continue;
      if (!validC4NodeIds.contains(rel.sourceId) ||
          !validC4NodeIds.contains(rel.targetId)) {
        continue;
      }
      final safeLabel = _clampLen(rel.label, 255);
      if (safeLabel.isEmpty) continue;
      c4Relations.add(
        C4Relation(
          id: rel.id,
          sourceId: rel.sourceId,
          targetId: rel.targetId,
          label: safeLabel,
          technology: _clampLen(rel.technology, 255),
          isAsync: rel.isAsync,
        ),
      );
      existingC4RelIds.add(rel.id);
    }

    final nextModeration = existing.reverseSpecModeration.merge(
      ReverseSpecModerationRegistry.fromEntries(moderationEntries),
    );

    final nextCatalog = existing.copyWith(
      domains: domains,
      microservices: microservices,
      enterpriseCapabilities: capabilities,
      boundedContexts: boundedContexts,
      contextMapRelations: relations,
      contextDependencies: dependencies,
      c4Architecture: existing.c4Architecture.copyWith(
        actors: c4Actors,
        containers: c4Containers,
        relations: c4Relations,
      ),
      reverseSpecModeration: nextModeration,
      updatedAt: DateTime.now().toUtc(),
    );
    nextCatalog.validate();

    return ReverseSpecDesignImportResult(
      catalog: nextCatalog,
      stats: ReverseSpecDesignImportStats(
        domainsAdded: domainsAdded,
        capabilitiesAdded: capabilitiesAdded,
        boundedContextsAdded: boundedContextsAdded,
        contextMapRelationsAdded: relationsAdded,
        dependenciesAdded: dependenciesAdded,
        systemsAdded: systemsAdded,
        c4ContainersAdded: c4ContainersAdded,
      ),
    );
  }

  static DddRelationType _parseDddRelationType(String raw) {
    try {
      return DddRelationType.fromJson(raw);
    } on FormatException {
      return DddRelationType.customerSupplier;
    }
  }

  static ContextDependencyMode _parseDependencyMode(String raw) {
    try {
      return ContextDependencyMode.fromJson(raw);
    } on FormatException {
      return ContextDependencyMode.syncApi;
    }
  }

  static ContextDependencyCriticality _parseCriticality(String raw) {
    try {
      return ContextDependencyCriticality.fromJson(raw);
    } on FormatException {
      return ContextDependencyCriticality.medium;
    }
  }

  static C4ContainerKind _parseC4ContainerKind(String raw) {
    try {
      return C4ContainerKind.fromJson(raw);
    } on FormatException {
      return C4ContainerKind.apiService;
    }
  }

  static String _clampLen(String raw, int max) {
    final trimmed = raw.trim();
    if (trimmed.length <= max) return trimmed;
    return '${trimmed.substring(0, max - 1).trimRight()}…';
  }

  static String _uniqueKebabCode(
    String raw,
    Set<String> usedLower, {
    required String fallback,
  }) {
    var base = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäå]'), 'a')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[ñ]'), 'n')
        .replaceAll(RegExp(r'[òóôõö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (base.length < 2) base = fallback;
    if (base.length > 56) {
      base = base.substring(0, 56).replaceAll(RegExp(r'-+$'), '');
    }
    var candidate = base;
    var suffix = 2;
    while (!usedLower.add(candidate.toLowerCase())) {
      candidate = '$base-$suffix';
      suffix++;
    }
    return candidate;
  }
}
