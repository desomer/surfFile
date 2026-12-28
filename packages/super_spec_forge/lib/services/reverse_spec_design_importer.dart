/// Importeur non destructif du volet Urbanisme & Architecture d'un
/// [ReverseSpecBundle] dans le [DomainCatalog] (Domaines fonctionnels,
/// Capability Map, Bounded Contexts + APIs/Events, Context Map DDD,
/// Dépendances, Applicatifs/Systèmes et Modèle C4) avec marquage de modération
/// Reverse Spec ([ReverseSpecDesignImporter], [ReverseSpecDesignImportStats]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart'
    show Yaml2JsonSchemasParser;

import '../ai/inbound_endpoints_ai.dart';
import '../models/c4_architecture_spec.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_inbound_endpoints.dart';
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
    this.applicationFunctionsAdded = 0,
    this.boundedContextsAdded = 0,
    this.exposedApisAdded = 0,
    this.inboundEndpointsAdded = 0,
    this.contextMapRelationsAdded = 0,
    this.dependenciesAdded = 0,
    this.systemsAdded = 0,
    this.c4ContainersAdded = 0,
  });

  /// Domaines fonctionnels ajoutés.
  final int domainsAdded;

  /// Business Capabilities d'entreprise ajoutées (couche Strategy ArchiMate).
  final int capabilitiesAdded;

  /// Fonctions applicatives (Application Functions) ajoutées sur les applicatifs.
  final int applicationFunctionsAdded;

  /// Bounded Contexts ajoutés.
  final int boundedContextsAdded;

  /// APIs exposées ajoutées (nouveaux BC ou fusionnées dans des BC existants).
  final int exposedApisAdded;

  /// Routes REST pré-remplies dans `DomainInboundEndpoints` (opt-in).
  final int inboundEndpointsAdded;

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
      applicationFunctionsAdded +
      boundedContextsAdded +
      exposedApisAdded +
      inboundEndpointsAdded +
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
    this.hasChanges = false,
  });

  /// Catalogue Design enrichi et validé.
  final DomainCatalog catalog;

  /// Compteurs des éléments ajoutés.
  final ReverseSpecDesignImportStats stats;

  /// Vrai si le catalogue a été modifié, y compris par simple enrichissement
  /// d'un actif existant (événement publié, équipe, applicatif rattaché) que
  /// [ReverseSpecDesignImportStats.totalAdded] ne compte pas.
  final bool hasChanges;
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
    bool importInboundEndpoints = false,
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
    final modifiedModerationEntries = <ReverseSpecModerationEntry>[];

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
      final sysCodeLower = sys.code.trim().toLowerCase();
      final match = microservices
          .where(
            (m) =>
                m.id == sys.id ||
                (sysCodeLower.isNotEmpty &&
                    m.serviceCode.trim().toLowerCase() == sysCodeLower) ||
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
      final code = _uniqueKebabCode(
        sys.code.trim().isNotEmpty ? sys.code.trim() : sys.name,
        usedCodes,
        fallback: 'service',
      );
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
          assessment: ReverseSpecAssessment.fromJson(sys.assessment),
          sourceContext: parentBc?.name ?? 'Index global',
          evidenceRefs: bundle.resolveEvidenceRefs(sys.evidenceIds),
        ),
      );
    }

    // 3. Bounded Contexts (+ exposedApis + publishedEvents, y compris fusion sur BC existant)
    // Construits avant les Business Capabilities afin de disposer de `bcIdMap`
    // pour remapper `linkedBoundedContextIds` et hériter `strategicType` / `ownerTeam`.
    final boundedContexts = List<BoundedContext>.from(existing.boundedContexts);
    final bcIdMap = <String, String>{};
    final usedBcCodes = {for (final b in boundedContexts) b.code.toLowerCase()};
    var boundedContextsAdded = 0;
    var exposedApisAdded = 0;

    for (final bc in selectedBcs) {
      final ctxFile = bundle.contextFilesByBcId[bc.id];
      final eventsById = <String, ReverseSpecDomainEvent>{
        if (ctxFile != null)
          for (final e in ctxFile.domainEvents) e.id: e,
      };
      final exposedApis = <ExposedApiSpec>[];
      final apiMetaById = <String, ReverseSpecExposedApi>{};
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
        apiMetaById[api.id] = api;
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

      final matchIdx = boundedContexts.indexWhere(
        (b) =>
            b.id == bc.id ||
            b.code.toLowerCase() == bc.slug.toLowerCase() ||
            b.name.trim().toLowerCase() == bc.name.trim().toLowerCase(),
      );
      if (matchIdx >= 0) {
        final existingBc = boundedContexts[matchIdx];
        bcIdMap[bc.id] = existingBc.id;

        // Fusion non destructive des exposedApis et publishedEvents manquants
        final existingApiIds = {for (final a in existingBc.exposedApis) a.id};
        final existingApiKeys = {
          for (final a in existingBc.exposedApis)
            if (a.endpoint.trim().isNotEmpty)
              '${a.protocol.trim().toLowerCase()}|${a.endpoint.trim().toLowerCase()}',
        };
        final addedApis = <ExposedApiSpec>[];
        for (final api in exposedApis) {
          final key = api.endpoint.trim().isNotEmpty
              ? '${api.protocol.trim().toLowerCase()}|${api.endpoint.trim().toLowerCase()}'
              : '';
          if (existingApiIds.contains(api.id) ||
              (key.isNotEmpty && existingApiKeys.contains(key))) {
            continue;
          }
          addedApis.add(api);
          existingApiIds.add(api.id);
          if (key.isNotEmpty) existingApiKeys.add(key);
          final srcApi = apiMetaById[api.id];
          moderationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.exposedApi,
              artifactId: api.id,
              assessment: ReverseSpecAssessment.fromJson(
                srcApi?.assessment ?? bc.assessment,
              ),
              sourceContext: bc.name,
              evidenceRefs: bundle.resolveEvidenceRefs(
                srcApi?.evidenceIds ?? bc.evidenceIds,
              ),
            ),
          );
        }

        final existingEvIds = {for (final e in existingBc.publishedEvents) e.id};
        final existingEvNames = {
          for (final e in existingBc.publishedEvents)
            e.name.trim().toLowerCase(),
        };
        final addedEvents = <PublishedEventSpec>[];
        for (final ev in publishedEvents) {
          if (existingEvIds.contains(ev.id) ||
              existingEvNames.contains(ev.name.trim().toLowerCase())) {
            continue;
          }
          addedEvents.add(ev);
          existingEvIds.add(ev.id);
          existingEvNames.add(ev.name.trim().toLowerCase());
        }

        final incomingSysIds = <String>[
          for (final sId in bc.systemIds) ?systemIdMap[sId],
        ];
        final nextSystemIds = <String>{
          ...existingBc.systemIds,
          ...incomingSysIds,
        };
        final addedSystemIds = nextSystemIds.length != existingBc.systemIds.length;
        final nextOwnerTeam = existingBc.ownerTeam.trim().isEmpty &&
                bc.ownerTeam.trim().isNotEmpty
            ? _clampLen(bc.ownerTeam, 255)
            : existingBc.ownerTeam;
        final ownerTeamEnriched = nextOwnerTeam != existingBc.ownerTeam;

        if (addedApis.isNotEmpty ||
            addedEvents.isNotEmpty ||
            addedSystemIds ||
            ownerTeamEnriched) {
          boundedContexts[matchIdx] = existingBc.copyWith(
            ownerTeam: nextOwnerTeam,
            systemIds: nextSystemIds.toList(growable: false),
            exposedApis: <ExposedApiSpec>[
              ...existingBc.exposedApis,
              ...addedApis,
            ],
            publishedEvents: <PublishedEventSpec>[
              ...existingBc.publishedEvents,
              ...addedEvents,
            ],
          );
          exposedApisAdded += addedApis.length;
          modifiedModerationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.boundedContext,
              artifactId: existingBc.id,
              origin: ReverseSpecModerationOrigin.reverseSpec,
              changeKind: ReverseSpecChangeKind.modified,
              assessment: ReverseSpecAssessment.fromJson(bc.assessment),
              sourceContext: bc.name,
              evidenceRefs: bundle.resolveEvidenceRefs(bc.evidenceIds),
            ),
          );
          for (final ev in addedEvents) {
            final srcEv = eventsById[ev.id];
            moderationEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: ReverseSpecArtifactKind.publishedEvent,
                artifactId: ev.id,
                origin: ReverseSpecModerationOrigin.reverseSpec,
                assessment: ReverseSpecAssessment.fromJson(
                  srcEv?.assessment ?? bc.assessment,
                ),
                sourceContext: bc.name,
                evidenceRefs: bundle.resolveEvidenceRefs(
                  srcEv?.evidenceIds ?? bc.evidenceIds,
                ),
              ),
            );
          }
        }
        continue;
      }

      final code = _uniqueKebabCode(bc.slug, usedBcCodes, fallback: 'contexte');
      final created = BoundedContext(
        id: bc.id,
        domainId: resolveDomainId(bc.domainIds),
        code: code,
        name: _clampLen(bc.name, 255),
        description: _clampLen(bc.description, 2000),
        ownerTeam: _clampLen(bc.ownerTeam, 255),
        strategicType: _parseStrategicType(
          bc.strategicType,
          defaultValue: CapabilityStrategicType.core,
        ),
        systemIds: [for (final sId in bc.systemIds) ?systemIdMap[sId]],
        exposedApis: exposedApis,
        publishedEvents: publishedEvents,
      );
      boundedContexts.add(created);
      bcIdMap[bc.id] = created.id;
      boundedContextsAdded++;
      exposedApisAdded += exposedApis.length;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.boundedContext,
          artifactId: created.id,
          assessment: ReverseSpecAssessment.fromJson(bc.assessment),
          sourceContext: bc.name,
          evidenceRefs: bundle.resolveEvidenceRefs(bc.evidenceIds),
        ),
      );
      for (final api in exposedApis) {
        final srcApi = apiMetaById[api.id];
        moderationEntries.add(
          ReverseSpecModerationEntry(
            artifactKind: ReverseSpecArtifactKind.exposedApi,
            artifactId: api.id,
            assessment: ReverseSpecAssessment.fromJson(
              srcApi?.assessment ?? bc.assessment,
            ),
            sourceContext: bc.name,
            evidenceRefs: bundle.resolveEvidenceRefs(
              srcApi?.evidenceIds ?? bc.evidenceIds,
            ),
          ),
        );
      }
      for (final ev in publishedEvents) {
        final srcEv = eventsById[ev.id];
        moderationEntries.add(
          ReverseSpecModerationEntry(
            artifactKind: ReverseSpecArtifactKind.publishedEvent,
            artifactId: ev.id,
            assessment: ReverseSpecAssessment.fromJson(
              srcEv?.assessment ?? bc.assessment,
            ),
            sourceContext: bc.name,
            evidenceRefs: bundle.resolveEvidenceRefs(
              srcEv?.evidenceIds ?? bc.evidenceIds,
            ),
          ),
        );
      }
    }

    final bcById = <String, BoundedContext>{
      for (final b in boundedContexts) b.id: b,
    };

    // 4. Business Capabilities (Capability Map — ArchiMate Strategy)
    // Source exclusive : `index.json -> capabilities[]` (jamais les fonctions applicatives).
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
    final capByRawId = <String, ReverseSpecCapability>{
      for (final c in bundle.capabilities) c.id: c,
    };
    final matchedCaps = <ReverseSpecCapability>[];
    final selectedCapIdSet = <String>{};
    for (final cap in bundle.capabilities) {
      final matchesBc =
          referencedCapIds.contains(cap.id) ||
          cap.boundedContextIds.any(selectedBcIdSet.contains);
      if (matchesBc && selectedCapIdSet.add(cap.id)) {
        matchedCaps.add(cap);
      }
    }
    // Inclure aussi les parents L1 des L2 sélectionnées afin de préserver la hiérarchie.
    for (final cap in List<ReverseSpecCapability>.from(matchedCaps)) {
      var parentId = cap.parentCapabilityId;
      while (parentId != null &&
          parentId.isNotEmpty &&
          selectedCapIdSet.add(parentId)) {
        final parent = capByRawId[parentId];
        if (parent == null) break;
        matchedCaps.insert(0, parent);
        parentId = parent.parentCapabilityId;
      }
    }

    final pendingParentByCapId = <String, String>{};
    for (final cap in matchedCaps) {
      final linkedBcIds = <String>{
        for (final rawBcId in cap.boundedContextIds)
          if (selectedBcIdSet.contains(rawBcId)) ?bcIdMap[rawBcId],
        for (final bc in selectedBcs)
          if (bc.capabilityIds.contains(cap.id)) ?bcIdMap[bc.id],
      }.toList(growable: false);
      final primaryBc = linkedBcIds.isNotEmpty
          ? bcById[linkedBcIds.first]
          : null;

      final capCodeLower = cap.code.trim().toLowerCase();
      final matchIdx = capabilities.indexWhere(
        (c) =>
            c.id == cap.id ||
            (capCodeLower.isNotEmpty &&
                c.code.trim().toLowerCase() == capCodeLower) ||
            c.name.trim().toLowerCase() == cap.name.trim().toLowerCase(),
      );
      if (matchIdx >= 0) {
        final existingCap = capabilities[matchIdx];
        capIdMap[cap.id] = existingCap.id;
        final nextBcs = <String>{
          ...existingCap.linkedBoundedContextIds,
          ...linkedBcIds,
        };
        final nextDomains = <String>{
          ...existingCap.linkedDomainIds,
          for (final dId in cap.domainIds) ?domainIdMap[dId],
          if (primaryBc != null) primaryBc.domainId,
        };
        if (nextBcs.length != existingCap.linkedBoundedContextIds.length ||
            nextDomains.length != existingCap.linkedDomainIds.length) {
          capabilities[matchIdx] = existingCap.copyWith(
            linkedBoundedContextIds: nextBcs.toList(growable: false),
            linkedDomainIds: nextDomains.toList(growable: false),
          );
          modifiedModerationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.capability,
              artifactId: existingCap.id,
              origin: ReverseSpecModerationOrigin.reverseSpec,
              changeKind: ReverseSpecChangeKind.modified,
              assessment: ReverseSpecAssessment.fromJson(cap.assessment),
              sourceContext: 'Capability Map',
              evidenceRefs: bundle.resolveEvidenceRefs(cap.evidenceIds),
            ),
          );
        }
        continue;
      }

      final code = _uniqueKebabCode(
        cap.code.trim().isNotEmpty ? cap.code : cap.name,
        usedCapCodes,
        fallback: 'cap',
      );
      final strategicType = _parseStrategicType(
        cap.strategicType,
        defaultValue:
            primaryBc?.strategicType ?? CapabilityStrategicType.supporting,
      );
      final ownerTeam = cap.ownerTeam.trim().isNotEmpty
          ? cap.ownerTeam
          : (primaryBc?.ownerTeam ?? '');
      final linkedDomains = <String>{
        for (final dId in cap.domainIds) ?domainIdMap[dId],
        if (primaryBc != null) primaryBc.domainId,
      }.toList(growable: false);

      final created = EnterpriseCapability(
        id: cap.id,
        code: code,
        name: _clampLen(cap.name, 255),
        description: _clampLen(cap.description, 2000),
        strategicType: strategicType,
        maturity: CapabilityMaturity.existing,
        ownerTeam: _clampLen(ownerTeam, 255),
        linkedDomainIds: linkedDomains,
        linkedBoundedContextIds: linkedBcIds,
      );
      capabilities.add(created);
      capIdMap[cap.id] = created.id;
      if (cap.parentCapabilityId != null &&
          cap.parentCapabilityId!.trim().isNotEmpty) {
        pendingParentByCapId[created.id] = cap.parentCapabilityId!.trim();
      }
      capabilitiesAdded++;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.capability,
          artifactId: created.id,
          assessment: ReverseSpecAssessment.fromJson(cap.assessment),
          sourceContext: 'Capability Map',
          evidenceRefs: bundle.resolveEvidenceRefs(cap.evidenceIds),
        ),
      );
    }

    // Passe 2 : résoudre `parentCapabilityId` (hiérarchie L1/L2) sans cycle.
    if (pendingParentByCapId.isNotEmpty) {
      final validCapIds = {for (final c in capabilities) c.id};
      for (var i = 0; i < capabilities.length; i++) {
        final cap = capabilities[i];
        final rawParentId = pendingParentByCapId[cap.id];
        if (rawParentId == null) continue;
        final resolvedParentId = capIdMap[rawParentId] ?? rawParentId;
        if (resolvedParentId == cap.id ||
            !validCapIds.contains(resolvedParentId)) {
          continue;
        }
        capabilities[i] = cap.copyWith(parentCapabilityId: resolvedParentId);
      }
    }

    // Rattacher `capabilityIds` sur chaque Bounded Context lié.
    for (var i = 0; i < boundedContexts.length; i++) {
      final bc = boundedContexts[i];
      final linkedCapIds = <String>{
        ...bc.capabilityIds,
        for (final cap in capabilities)
          if (cap.linkedBoundedContextIds.contains(bc.id)) cap.id,
      };
      if (linkedCapIds.length != bc.capabilityIds.length) {
        boundedContexts[i] = bc.copyWith(
          capabilityIds: linkedCapIds.toList(growable: false),
        );
      }
    }

    // 4b. Application Functions (`bounded-contexts/*.json -> applicationFunctions[]`)
    // Importées sur chaque `Microservice.capabilities` (`SystemCapability` L1/L2)
    // avec liaison ArchiMate *Realization* vers `EnterpriseCapability.linkedSystemCapabilityIds`.
    var applicationFunctionsAdded = 0;
    final capIndexById = <String, int>{
      for (var i = 0; i < capabilities.length; i++) capabilities[i].id: i,
    };
    final capIndexByCode = <String, int>{
      for (var i = 0; i < capabilities.length; i++)
        capabilities[i].code.trim().toLowerCase(): i,
    };
    final capIndexByName = <String, int>{
      for (var i = 0; i < capabilities.length; i++)
        capabilities[i].name.trim().toLowerCase(): i,
    };

    int? resolveCapabilityIndex(String rawRef) {
      final trimmed = rawRef.trim();
      if (trimmed.isEmpty) return null;
      final mapped = capIdMap[trimmed] ?? trimmed;
      final byId = capIndexById[mapped];
      if (byId != null) return byId;
      final lower = trimmed.toLowerCase();
      return capIndexByCode[lower] ?? capIndexByName[lower];
    }

    void linkRealization(
      String sysCapId,
      List<String> realizedRawCapIds, {
      required String domainId,
      String? bcId,
    }) {
      for (final rawCapId in realizedRawCapIds) {
        final idx = resolveCapabilityIndex(rawCapId);
        if (idx == null) continue;
        final cap = capabilities[idx];
        final nextSysCaps = <String>{
          ...cap.linkedSystemCapabilityIds,
          sysCapId,
        };
        final nextDomains = <String>{
          ...cap.linkedDomainIds,
          if (domainId.isNotEmpty) domainId,
        };
        final nextBcs = <String>{
          ...cap.linkedBoundedContextIds,
          if (bcId != null && bcId.isNotEmpty) bcId,
        };
        if (nextSysCaps.length != cap.linkedSystemCapabilityIds.length ||
            nextDomains.length != cap.linkedDomainIds.length ||
            nextBcs.length != cap.linkedBoundedContextIds.length) {
          capabilities[idx] = cap.copyWith(
            linkedSystemCapabilityIds: nextSysCaps.toList(growable: false),
            linkedDomainIds: nextDomains.toList(growable: false),
            linkedBoundedContextIds: nextBcs.toList(growable: false),
          );
          if (bcId != null && bcId.isNotEmpty) {
            final bcIdx = boundedContexts.indexWhere((b) => b.id == bcId);
            if (bcIdx >= 0 &&
                !boundedContexts[bcIdx].capabilityIds.contains(cap.id)) {
              boundedContexts[bcIdx] = boundedContexts[bcIdx].copyWith(
                capabilityIds: <String>[
                  ...boundedContexts[bcIdx].capabilityIds,
                  cap.id,
                ],
              );
            }
          }
        }
      }
    }

    for (final bc in selectedBcs) {
      final ctxFile = bundle.contextFilesByBcId[bc.id];
      if (ctxFile == null || ctxFile.applicationFunctions.isEmpty) continue;
      final mappedBcId = bcIdMap[bc.id];
      final resolvedBc = mappedBcId != null ? bcById[mappedBcId] : null;
      final bcStrategic =
          resolvedBc?.strategicType ?? CapabilityStrategicType.supporting;
      final bcOwner = resolvedBc?.ownerTeam ?? '';

      // Repli si un seul système interne est rattaché à ce BC et `systemId` est omis.
      final bcMappedSystemIds = <String>[
        for (final sId in bc.systemIds) ?systemIdMap[sId],
      ];
      String? resolveTargetSystemId(String rawSystemId) {
        if (rawSystemId.isNotEmpty && systemIdMap[rawSystemId] != null) {
          return systemIdMap[rawSystemId];
        }
        if (bcMappedSystemIds.length == 1) return bcMappedSystemIds.first;
        return null;
      }

      // Regrouper les fonctions racines (L1) et les enfants déclarés à plat (`parentFunctionId`).
      final flatChildrenByParent =
          <String, List<ReverseSpecApplicationFunction>>{};
      final rootFunctions = <ReverseSpecApplicationFunction>[];
      final allIdsInCtx = {for (final f in ctxFile.applicationFunctions) f.id};
      for (final fn in ctxFile.applicationFunctions) {
        if (fn.parentFunctionId != null &&
            fn.parentFunctionId!.isNotEmpty &&
            fn.parentFunctionId != fn.id &&
            allIdsInCtx.contains(fn.parentFunctionId)) {
          flatChildrenByParent
              .putIfAbsent(
                fn.parentFunctionId!,
                () => <ReverseSpecApplicationFunction>[],
              )
              .add(fn);
        } else {
          rootFunctions.add(fn);
        }
      }

      for (final fn in rootFunctions) {
        final targetSysId = resolveTargetSystemId(fn.systemId);
        if (targetSysId == null) continue;
        final svcIdx = microservices.indexWhere((m) => m.id == targetSysId);
        if (svcIdx < 0) continue;
        final service = microservices[svcIdx];
        final svcCaps = List<SystemCapability>.from(service.capabilities);
        final usedFnCodes = {for (final c in svcCaps) c.code.toLowerCase()};

        // Construire les sous-fonctions L2 (imbriquées + à plat).
        final existingIdx = svcCaps.indexWhere(
          (c) =>
              c.id == fn.id ||
              c.name.trim().toLowerCase() == fn.name.trim().toLowerCase(),
        );
        final existingFn = existingIdx >= 0 ? svcCaps[existingIdx] : null;
        final subs = List<SystemSubCapability>.from(
          existingFn?.subCapabilities ?? const <SystemSubCapability>[],
        );
        final usedSubCodes = {for (final s in subs) s.code.toLowerCase()};
        final seenSubIds = {for (final s in subs) s.id};
        final seenSubNames = {for (final s in subs) s.name.trim().toLowerCase()};

        void addSub({
          required String id,
          required String code,
          required String name,
          required String description,
        }) {
          final safeName = _clampLen(name, 255);
          if (safeName.length < 2) return;
          if (seenSubIds.contains(id) ||
              seenSubNames.contains(safeName.toLowerCase())) {
            return;
          }
          final subCode = _uniqueKebabCode(
            code.trim().isNotEmpty ? code : safeName,
            usedSubCodes,
            fallback: 'sub-fn',
          );
          subs.add(
            SystemSubCapability(
              id: id,
              code: subCode,
              name: safeName,
              description: _clampLen(description, 2000),
              strategicType: bcStrategic,
              maturity: CapabilityMaturity.existing,
              owner: _clampLen(bcOwner, 255),
            ),
          );
          seenSubIds.add(id);
          seenSubNames.add(safeName.toLowerCase());
        }

        for (final sub in fn.subFunctions) {
          addSub(
            id: sub.id,
            code: sub.code,
            name: sub.name,
            description: sub.description,
          );
        }
        for (final child in flatChildrenByParent[fn.id] ??
            const <ReverseSpecApplicationFunction>[]) {
          addSub(
            id: child.id,
            code: child.code,
            name: child.name,
            description: child.description,
          );
        }

        if (existingFn != null) {
          if (subs.length != existingFn.subCapabilities.length) {
            svcCaps[existingIdx] = existingFn.copyWith(subCapabilities: subs);
            microservices[svcIdx] = service.copyWith(capabilities: svcCaps);
          }
          linkRealization(
            existingFn.id,
            fn.realizedCapabilityIds,
            domainId: service.domainId,
            bcId: mappedBcId,
          );
          continue;
        }

        final safeName = _clampLen(fn.name, 255);
        if (safeName.length < 2) continue;
        final fnCode = _uniqueKebabCode(
          fn.code.trim().isNotEmpty ? fn.code : safeName,
          usedFnCodes,
          fallback: 'app-fn',
        );
        final createdFn = SystemCapability(
          id: fn.id,
          code: fnCode,
          name: safeName,
          description: _clampLen(fn.description, 2000),
          strategicType: bcStrategic,
          maturity: CapabilityMaturity.existing,
          owner: _clampLen(bcOwner, 255),
          subCapabilities: subs,
        );
        svcCaps.add(createdFn);
        microservices[svcIdx] = service.copyWith(capabilities: svcCaps);
        applicationFunctionsAdded++;
        linkRealization(
          createdFn.id,
          fn.realizedCapabilityIds,
          domainId: service.domainId,
          bcId: mappedBcId,
        );
        moderationEntries.add(
          ReverseSpecModerationEntry(
            artifactKind: ReverseSpecArtifactKind.applicationFunction,
            artifactId: createdFn.id,
            assessment: ReverseSpecAssessment.fromJson(fn.assessment),
            sourceContext: service.name,
            evidenceRefs: bundle.resolveEvidenceRefs(fn.evidenceIds),
          ),
        );
      }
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

    // 5b. Flux inter-contextes (`crossContextFlows`) → enrichissement Context Map
    for (final flow in bundle.crossContextFlows) {
      final up = bcIdMap[flow.sourceContextId];
      final down = bcIdMap[flow.targetContextId];
      if (up == null || down == null || up == down) continue;
      final summaryLine = [
        'Flux « ${flow.name} »',
        if (flow.targetCommand.isNotEmpty) '→ ${flow.targetCommand}',
        if (flow.policy.isNotEmpty) '(${flow.policy})',
      ].join(' ');
      final existingIdx = relations.indexWhere(
        (r) => r.upstreamContextId == up && r.downstreamContextId == down,
      );
      if (existingIdx >= 0) {
        final prev = relations[existingIdx];
        if (!prev.description.contains(flow.name)) {
          final mergedDesc = prev.description.trim().isEmpty
              ? summaryLine
              : '${prev.description.trim()}\n• $summaryLine';
          relations[existingIdx] = prev.copyWith(
            description: _clampLen(mergedDesc, 2000),
            consumedEvents: flow.triggerEventId.isNotEmpty &&
                    !prev.consumedEvents.contains(flow.triggerEventId)
                ? <String>[...prev.consumedEvents, flow.triggerEventId]
                : prev.consumedEvents,
          );
          modifiedModerationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.contextMapRelation,
              artifactId: prev.id,
              origin: ReverseSpecModerationOrigin.reverseSpec,
              changeKind: ReverseSpecChangeKind.modified,
              assessment: ReverseSpecAssessment.fromJson(flow.assessment),
              sourceContext: 'Flux inter-contextes',
              evidenceRefs: bundle.resolveEvidenceRefs(flow.evidenceIds),
            ),
          );
        }
        continue;
      }
      if (existingRelIds.contains(flow.id)) continue;
      final created = ContextMapRelation(
        id: flow.id,
        upstreamContextId: up,
        downstreamContextId: down,
        relationType: DddRelationType.customerSupplier,
        dependencyMode: flow.triggerEventId.isNotEmpty
            ? ContextDependencyMode.asyncEvent
            : ContextDependencyMode.syncApi,
        description: _clampLen(
          [
            summaryLine,
            if (flow.description.isNotEmpty) flow.description,
          ].join(' — '),
          2000,
        ),
        consumedEvents: flow.triggerEventId.isNotEmpty
            ? <String>[flow.triggerEventId]
            : const <String>[],
      );
      relations.add(created);
      existingRelIds.add(created.id);
      relationsAdded++;
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.contextMapRelation,
          artifactId: created.id,
          assessment: ReverseSpecAssessment.fromJson(flow.assessment),
          sourceContext: 'Flux inter-contextes',
          evidenceRefs: bundle.resolveEvidenceRefs(flow.evidenceIds),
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
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.contextDependency,
          artifactId: created.id,
          assessment: ReverseSpecAssessment.fromJson(dep.assessment),
          sourceContext: 'Dépendances techniques',
          evidenceRefs: bundle.resolveEvidenceRefs(dep.evidenceIds),
        ),
      );
    }

    // 7. Modèle C4 (actors, containers, relations)
    final c4Actors = List<C4Actor>.from(existing.c4Architecture.actors);
    final existingActorIds = {for (final a in c4Actors) a.id};
    for (final actor in bundle.c4Model.actors) {
      if (existingActorIds.contains(actor.id)) continue;
      final safeName = _clampLen(actor.name, 255);
      if (safeName.length < 2) continue;
      final createdActor = C4Actor(
        id: actor.id,
        name: safeName,
        description: _clampLen(actor.description, 2000),
        isExternal: actor.isExternal,
      );
      c4Actors.add(createdActor);
      existingActorIds.add(actor.id);
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.c4Actor,
          artifactId: createdActor.id,
          sourceContext: 'Modèle C4',
        ),
      );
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
      final createdC4Rel = C4Relation(
        id: rel.id,
        sourceId: rel.sourceId,
        targetId: rel.targetId,
        label: safeLabel,
        technology: _clampLen(rel.technology, 255),
        isAsync: rel.isAsync,
      );
      c4Relations.add(createdC4Rel);
      existingC4RelIds.add(rel.id);
      moderationEntries.add(
        ReverseSpecModerationEntry(
          artifactKind: ReverseSpecArtifactKind.c4Relation,
          artifactId: createdC4Rel.id,
          sourceContext: 'Modèle C4',
        ),
      );
    }

    // 8. Pré-remplissage opt-in des Endpoints entrants (`DomainInboundEndpoints`)
    // à partir des routes REST recensées dans `exposedApis`.
    var inboundEndpointsAdded = 0;
    if (importInboundEndpoints) {
      final apisByDomainId =
          <String, List<({ReverseSpecBoundedContext bc, ReverseSpecExposedApi api})>>{};
      for (final bc in selectedBcs) {
        final mappedBcId = bcIdMap[bc.id];
        final resolvedBc = mappedBcId == null
            ? null
            : boundedContexts.where((b) => b.id == mappedBcId).firstOrNull;
        final domId = resolvedBc?.domainId ?? resolveDomainId(bc.domainIds);
        for (final api in bc.exposedApis) {
          apisByDomainId
              .putIfAbsent(
                domId,
                () => <({ReverseSpecBoundedContext bc, ReverseSpecExposedApi api})>[],
              )
              .add((bc: bc, api: api));
        }
      }

      for (var i = 0; i < domains.length; i++) {
        final dom = domains[i];
        final items = apisByDomainId[dom.id];
        if (items == null || items.isEmpty) continue;

        var inboundDoc = dom.inboundEndpoints ?? DomainInboundEndpoints.empty;
        final existingSignatures = <String>{
          for (final ep in inboundDoc.endpoints)
            '${DomainInboundEndpoints.methodOf(ep)} '
            '${DomainInboundEndpoints.openApiPathOf(ep)}',
        };
        var domChanged = false;

        for (final item in items) {
          final parsed = _parseRestRoute(item.api.endpoint);
          if (parsed == null) continue;
          final openApiPath = Yaml2JsonSchemasParser.parseEndpointUrl(
            parsed.path,
          ).openApiPath;
          final sig = '${parsed.method} $openApiPath';
          if (existingSignatures.contains(sig)) continue;
          try {
            final applied = InboundEndpointsAiAgent.applyPatch(
              inboundDoc,
              <String, Object?>{
                'endpoints': <Object?>[
                  <String, Object?>{
                    'group': item.bc.name,
                    'method': parsed.method,
                    'path': parsed.path,
                    'title': item.api.name,
                    'description': item.api.description.isNotEmpty
                        ? item.api.description
                        : 'Route REST extraite du Reverse Spec (${item.bc.name}).',
                    'tags': <String>[item.bc.slug],
                  },
                ],
              },
            );
            inboundDoc = applied.document;
            existingSignatures.add(sig);
            inboundEndpointsAdded++;
            domChanged = true;

            final matchingNode = inboundDoc.endpoints
                .where(
                  (node) =>
                      '${DomainInboundEndpoints.methodOf(node)} '
                          '${DomainInboundEndpoints.openApiPathOf(node)}' ==
                      sig,
                )
                .firstOrNull;
            if (matchingNode != null) {
              final ownerSysId = systemIdMap[item.api.systemId];
              if (ownerSysId != null && ownerSysId.isNotEmpty) {
                final detail = inboundDoc.detailsFor(matchingNode.id);
                inboundDoc = inboundDoc.withDetails(
                  matchingNode.id,
                  detail.copyWith(serviceId: ownerSysId),
                );
              }
              moderationEntries.add(
                ReverseSpecModerationEntry(
                  artifactKind: ReverseSpecArtifactKind.inboundEndpoint,
                  artifactId: matchingNode.id,
                  assessment: ReverseSpecAssessment.fromJson(
                    item.api.assessment,
                  ),
                  sourceContext: item.bc.name,
                  evidenceRefs: bundle.resolveEvidenceRefs(
                    item.api.evidenceIds.isNotEmpty
                        ? item.api.evidenceIds
                        : item.bc.evidenceIds,
                  ),
                ),
              );
            }
          } on Object {
            // Route non compatible OpenAPI (ex. wildcard ou format atypique) : ignorée silencieusement.
          }
        }

        if (domChanged) {
          domains[i] = dom.copyWith(inboundEndpoints: inboundDoc);
        }
      }
    }

    final nextModeration = existing.reverseSpecModeration
        .merge(ReverseSpecModerationRegistry.fromEntries(moderationEntries))
        .mergeOverwriting(
          ReverseSpecModerationRegistry.fromEntries(modifiedModerationEntries),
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

    final hasChanges =
        !listEquals(nextCatalog.domains, existing.domains) ||
        !listEquals(nextCatalog.microservices, existing.microservices) ||
        !listEquals(
          nextCatalog.enterpriseCapabilities,
          existing.enterpriseCapabilities,
        ) ||
        !listEquals(nextCatalog.boundedContexts, existing.boundedContexts) ||
        !listEquals(
          nextCatalog.contextMapRelations,
          existing.contextMapRelations,
        ) ||
        !listEquals(
          nextCatalog.contextDependencies,
          existing.contextDependencies,
        ) ||
        nextCatalog.c4Architecture != existing.c4Architecture;

    return ReverseSpecDesignImportResult(
      catalog: nextCatalog,
      hasChanges: hasChanges,
      stats: ReverseSpecDesignImportStats(
        domainsAdded: domainsAdded,
        capabilitiesAdded: capabilitiesAdded,
        applicationFunctionsAdded: applicationFunctionsAdded,
        boundedContextsAdded: boundedContextsAdded,
        exposedApisAdded: exposedApisAdded,
        inboundEndpointsAdded: inboundEndpointsAdded,
        contextMapRelationsAdded: relationsAdded,
        dependenciesAdded: dependenciesAdded,
        systemsAdded: systemsAdded,
        c4ContainersAdded: c4ContainersAdded,
      ),
    );
  }

  static final RegExp _restRoutePattern = RegExp(
    r'^(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS)\s+(\S+)$',
    caseSensitive: false,
  );
  static final RegExp _expressParamPattern = RegExp(r':([A-Za-z_][A-Za-z0-9_]*)');

  /// Extrait la méthode HTTP et un chemin OpenAPI normalisé (`:id` → `{id}`)
  /// d'une chaîne d'endpoint (`GET /v1/users/:id`), ou `null` hors REST.
  static ({String method, String path})? _parseRestRoute(String rawEndpoint) {
    final trimmed = rawEndpoint.trim();
    final match = _restRoutePattern.firstMatch(trimmed);
    if (match == null) return null;
    final method = match.group(1)!.toUpperCase();
    var path = match.group(2)!.trim();
    if (!path.startsWith('/')) path = '/$path';
    path = path.replaceAllMapped(
      _expressParamPattern,
      (m) => '{${m.group(1)}}',
    );
    return (method: method, path: path);
  }

  static CapabilityStrategicType _parseStrategicType(
    String raw, {
    required CapabilityStrategicType defaultValue,
  }) {
    try {
      return CapabilityStrategicType.fromJson(raw, defaultValue: defaultValue);
    } on FormatException {
      return defaultValue;
    }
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
