/// Service pur de suivi et de rapprochement de modération (IA, Reverse Spec,
/// Reverse Design) pour les 5 étapes du wizard « Urbanisation & Context Map »
/// ([ContextMapModerationTracker]).
library;

import '../models/c4_architecture_spec.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/system_capability.dart';

/// Calcule les différences entre deux versions de [DomainCatalog] sur tous les
/// artefacts du wizard « Urbanisation & Context Map » afin d'enregistrer les
/// ajouts et modifications en attente de validation (`pendingReview`), et
/// nettoie les entrées de modération pointant vers des éléments supprimés.
abstract final class ContextMapModerationTracker {
  /// Catégories suivies à l'étape 1 (Capability Map & Architecture Métier).
  static const Set<ReverseSpecArtifactKind> capabilityMapKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.capability,
        ReverseSpecArtifactKind.businessFunction,
        ReverseSpecArtifactKind.product,
        ReverseSpecArtifactKind.valueStream,
        ReverseSpecArtifactKind.businessProcess,
      };

  /// Catégories suivies à l'étape 2 (Bounded Contexts, APIs & Events).
  static const Set<ReverseSpecArtifactKind> boundedContextsKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.boundedContext,
        ReverseSpecArtifactKind.exposedApi,
        ReverseSpecArtifactKind.publishedEvent,
      };

  /// Catégories suivies à l'étape 3 (Context Map DDD & Dépendances).
  static const Set<ReverseSpecArtifactKind> contextMapKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.contextMapRelation,
        ReverseSpecArtifactKind.contextDependency,
      };

  /// Catégories suivies à l'étape 4 (Applicatifs & Fonctions applicatives).
  static const Set<ReverseSpecArtifactKind> applicationsKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.system,
        ReverseSpecArtifactKind.applicationFunction,
      };

  /// Catégories suivies à l'étape 5 (Modèle C4).
  static const Set<ReverseSpecArtifactKind> c4ModelKinds =
      <ReverseSpecArtifactKind>{
        ReverseSpecArtifactKind.c4Actor,
        ReverseSpecArtifactKind.c4Container,
        ReverseSpecArtifactKind.c4Component,
        ReverseSpecArtifactKind.c4Relation,
      };

  /// Ensemble de toutes les catégories couvertes par les 5 étapes du wizard.
  static const Set<ReverseSpecArtifactKind> allWizardKinds =
      <ReverseSpecArtifactKind>{
        ...capabilityMapKinds,
        ...boundedContextsKinds,
        ...contextMapKinds,
        ...applicationsKinds,
        ...c4ModelKinds,
      };

  /// Compare [before] et [after] sur l'ensemble des actifs du wizard
  /// « Urbanisation & Context Map » et retourne [after] enrichi des entrées de
  /// modération (`pendingReview`, `added`/`modified`) pour chaque élément ajouté
  /// ou modifié, tout en purgeant les entrées d'éléments supprimés.
  static DomainCatalog recordCatalogChanges({
    required DomainCatalog before,
    required DomainCatalog after,
    required ReverseSpecModerationOrigin origin,
    String sourceContext = '',
    ReverseSpecAssessment? assessment,
  }) {
    final effectiveAssessment =
        assessment ??
        (origin == ReverseSpecModerationOrigin.ai
            ? ReverseSpecAssessment.inferred
            : ReverseSpecAssessment.observed);
    final createdEntries = <ReverseSpecModerationEntry>[];

    void collect<T>({
      required List<T> prevList,
      required List<T> nextList,
      required String Function(T item) idOf,
      required ReverseSpecArtifactKind kind,
      bool Function(T a, T b)? sameSemantics,
      String Function(T item)? contextOf,
    }) {
      final prevById = <String, T>{for (final item in prevList) idOf(item): item};
      for (final nextItem in nextList) {
        final id = idOf(nextItem).trim();
        if (id.isEmpty) continue;
        final prevItem = prevById[id];
        if (prevItem == null) {
          createdEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: kind,
              artifactId: id,
              status: ReverseSpecModerationStatus.pendingReview,
              origin: origin,
              changeKind: ReverseSpecChangeKind.added,
              assessment: effectiveAssessment,
              sourceContext: contextOf?.call(nextItem) ?? sourceContext,
            ),
          );
        } else {
          final unchanged = sameSemantics != null
              ? sameSemantics(prevItem, nextItem)
              : prevItem == nextItem;
          if (!unchanged) {
            createdEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: kind,
                artifactId: id,
                status: ReverseSpecModerationStatus.pendingReview,
                origin: origin,
                changeKind: ReverseSpecChangeKind.modified,
                assessment: effectiveAssessment,
                sourceContext: contextOf?.call(nextItem) ?? sourceContext,
              ),
            );
          }
        }
      }
    }

    // Étape 1 : Capability Map & Architecture Métier
    collect<EnterpriseCapability>(
      prevList: before.enterpriseCapabilities,
      nextList: after.enterpriseCapabilities,
      idOf: (c) => c.id,
      kind: ReverseSpecArtifactKind.capability,
    );
    collect<BusinessFunctionSpec>(
      prevList: before.businessFunctions,
      nextList: after.businessFunctions,
      idOf: (f) => f.id,
      kind: ReverseSpecArtifactKind.businessFunction,
    );
    collect<ProductSpec>(
      prevList: before.products,
      nextList: after.products,
      idOf: (p) => p.id,
      kind: ReverseSpecArtifactKind.product,
    );
    collect<ValueStreamSpec>(
      prevList: before.valueStreams,
      nextList: after.valueStreams,
      idOf: (v) => v.id,
      kind: ReverseSpecArtifactKind.valueStream,
    );
    collect<BusinessProcessSpec>(
      prevList: before.businessProcesses,
      nextList: after.businessProcesses,
      idOf: (p) => p.id,
      kind: ReverseSpecArtifactKind.businessProcess,
    );

    // Étape 2 : Bounded Contexts, APIs exposées & Événements publiés
    collect<BoundedContext>(
      prevList: before.boundedContexts,
      nextList: after.boundedContexts,
      idOf: (bc) => bc.id,
      kind: ReverseSpecArtifactKind.boundedContext,
      sameSemantics: (a, b) =>
          a.copyWith(clearCanvasPosition: true) ==
          b.copyWith(clearCanvasPosition: true),
      contextOf: (bc) => sourceContext.isNotEmpty ? sourceContext : bc.name,
    );
    final prevApisById = <String, ExposedApiSpec>{
      for (final bc in before.boundedContexts)
        for (final api in bc.exposedApis) api.id: api,
    };
    final prevEventsById = <String, PublishedEventSpec>{
      for (final bc in before.boundedContexts)
        for (final ev in bc.publishedEvents) ev.id: ev,
    };
    for (final bc in after.boundedContexts) {
      for (final api in bc.exposedApis) {
        final prev = prevApisById[api.id];
        if (prev == null || prev != api) {
          createdEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.exposedApi,
              artifactId: api.id,
              status: ReverseSpecModerationStatus.pendingReview,
              origin: origin,
              changeKind: prev == null
                  ? ReverseSpecChangeKind.added
                  : ReverseSpecChangeKind.modified,
              assessment: effectiveAssessment,
              sourceContext: sourceContext.isNotEmpty ? sourceContext : bc.name,
            ),
          );
        }
      }
      for (final ev in bc.publishedEvents) {
        final prev = prevEventsById[ev.id];
        if (prev == null || prev != ev) {
          createdEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.publishedEvent,
              artifactId: ev.id,
              status: ReverseSpecModerationStatus.pendingReview,
              origin: origin,
              changeKind: prev == null
                  ? ReverseSpecChangeKind.added
                  : ReverseSpecChangeKind.modified,
              assessment: effectiveAssessment,
              sourceContext: sourceContext.isNotEmpty ? sourceContext : bc.name,
            ),
          );
        }
      }
    }

    // Étape 3 : Context Map (Relations DDD & Dépendances)
    collect<ContextMapRelation>(
      prevList: before.contextMapRelations,
      nextList: after.contextMapRelations,
      idOf: (r) => r.id,
      kind: ReverseSpecArtifactKind.contextMapRelation,
    );
    collect<ContextDependency>(
      prevList: before.contextDependencies,
      nextList: after.contextDependencies,
      idOf: (d) => d.id,
      kind: ReverseSpecArtifactKind.contextDependency,
    );

    // Étape 4 : Applicatifs & Fonctions applicatives
    collect<Microservice>(
      prevList: before.microservices,
      nextList: after.microservices,
      idOf: (s) => s.id,
      kind: ReverseSpecArtifactKind.system,
      sameSemantics: (a, b) =>
          a.copyWith(capabilitiesChat: const [], clearCanvasPosition: true) ==
          b.copyWith(capabilitiesChat: const [], clearCanvasPosition: true),
      contextOf: (s) => sourceContext.isNotEmpty ? sourceContext : s.name,
    );
    final prevFnById = <String, SystemCapability>{
      for (final svc in before.microservices)
        for (final fn in svc.capabilities) fn.id: fn,
    };
    for (final svc in after.microservices) {
      for (final fn in svc.capabilities) {
        final prev = prevFnById[fn.id];
        if (prev == null || prev != fn) {
          createdEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.applicationFunction,
              artifactId: fn.id,
              status: ReverseSpecModerationStatus.pendingReview,
              origin: origin,
              changeKind: prev == null
                  ? ReverseSpecChangeKind.added
                  : ReverseSpecChangeKind.modified,
              assessment: effectiveAssessment,
              sourceContext: sourceContext.isNotEmpty ? sourceContext : svc.name,
            ),
          );
        }
      }
    }

    // Étape 5 : Modèle C4 (Acteurs, Conteneurs, Composants, Flux)
    collect<C4Actor>(
      prevList: before.c4Architecture.actors,
      nextList: after.c4Architecture.actors,
      idOf: (a) => a.id,
      kind: ReverseSpecArtifactKind.c4Actor,
    );
    collect<C4ContainerNode>(
      prevList: before.c4Architecture.containers,
      nextList: after.c4Architecture.containers,
      idOf: (c) => c.id,
      kind: ReverseSpecArtifactKind.c4Container,
    );
    collect<C4ComponentNode>(
      prevList: before.c4Architecture.components,
      nextList: after.c4Architecture.components,
      idOf: (c) => c.id,
      kind: ReverseSpecArtifactKind.c4Component,
    );
    collect<C4Relation>(
      prevList: before.c4Architecture.relations,
      nextList: after.c4Architecture.relations,
      idOf: (r) => r.id,
      kind: ReverseSpecArtifactKind.c4Relation,
    );

    final pruned = pruneToExisting(after);
    if (createdEntries.isEmpty) {
      return pruned == after.reverseSpecModeration
          ? after
          : after.copyWith(reverseSpecModeration: pruned);
    }

    final merged = pruned.mergeOverwriting(
      ReverseSpecModerationRegistry.fromEntries(createdEntries),
    );
    return merged == after.reverseSpecModeration
        ? after
        : after.copyWith(reverseSpecModeration: merged);
  }

  /// Retourne le registre de modération de [catalog] expurgé des entrées du
  /// wizard pointant vers des artefacts supprimés.
  static ReverseSpecModerationRegistry pruneToExisting(DomainCatalog catalog) {
    final reg = catalog.reverseSpecModeration;
    if (reg.isEmpty) return reg;

    final capIds = {for (final c in catalog.enterpriseCapabilities) c.id};
    final bfIds = {for (final f in catalog.businessFunctions) f.id};
    final prodIds = {for (final p in catalog.products) p.id};
    final vsIds = {for (final v in catalog.valueStreams) v.id};
    final procIds = {for (final p in catalog.businessProcesses) p.id};
    final bcIds = {for (final bc in catalog.boundedContexts) bc.id};
    final apiIds = {
      for (final bc in catalog.boundedContexts)
        for (final api in bc.exposedApis) api.id,
    };
    final eventIds = {
      for (final bc in catalog.boundedContexts)
        for (final ev in bc.publishedEvents) ev.id,
    };
    final relIds = {for (final r in catalog.contextMapRelations) r.id};
    final depIds = {for (final d in catalog.contextDependencies) d.id};
    final sysIds = {for (final s in catalog.microservices) s.id};
    final fnIds = {
      for (final s in catalog.microservices)
        for (final fn in s.capabilities) fn.id,
    };
    final actorIds = {for (final a in catalog.c4Architecture.actors) a.id};
    final containerIds = {
      for (final c in catalog.c4Architecture.containers) c.id,
    };
    final componentIds = {
      for (final c in catalog.c4Architecture.components) c.id,
    };
    final c4RelIds = {for (final r in catalog.c4Architecture.relations) r.id};

    return reg.whereEntries((entry) {
      if (!allWizardKinds.contains(entry.artifactKind)) return true;
      return switch (entry.artifactKind) {
        ReverseSpecArtifactKind.capability => capIds.contains(entry.artifactId),
        ReverseSpecArtifactKind.businessFunction => bfIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.product => prodIds.contains(entry.artifactId),
        ReverseSpecArtifactKind.valueStream => vsIds.contains(entry.artifactId),
        ReverseSpecArtifactKind.businessProcess => procIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.boundedContext => bcIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.exposedApi => apiIds.contains(entry.artifactId),
        ReverseSpecArtifactKind.publishedEvent => eventIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.contextMapRelation => relIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.contextDependency => depIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.system => sysIds.contains(entry.artifactId),
        ReverseSpecArtifactKind.applicationFunction => fnIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.c4Actor => actorIds.contains(entry.artifactId),
        ReverseSpecArtifactKind.c4Container => containerIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.c4Component => componentIds.contains(
          entry.artifactId,
        ),
        ReverseSpecArtifactKind.c4Relation => c4RelIds.contains(
          entry.artifactId,
        ),
        _ => true,
      };
    });
  }

  /// Indique si le [BoundedContext] [bc] (ou l'une de ses APIs exposées /
  /// événements publiés) attend une modération dans [registry].
  static bool isBoundedContextOrNestedPending(
    ReverseSpecModerationRegistry registry,
    BoundedContext bc,
  ) {
    if (registry.hasPendingFor(ReverseSpecArtifactKind.boundedContext, bc.id)) {
      return true;
    }
    for (final api in bc.exposedApis) {
      if (registry.hasPendingFor(ReverseSpecArtifactKind.exposedApi, api.id)) {
        return true;
      }
    }
    for (final ev in bc.publishedEvents) {
      if (registry.hasPendingFor(
        ReverseSpecArtifactKind.publishedEvent,
        ev.id,
      )) {
        return true;
      }
    }
    return false;
  }

  /// Compte le nombre d'éléments en attente de modération portés par [bc]
  /// (le BC lui-même, ses APIs exposées et ses événements publiés).
  static int pendingCountForBoundedContext(
    ReverseSpecModerationRegistry registry,
    BoundedContext bc,
  ) {
    var count = 0;
    if (registry.hasPendingFor(ReverseSpecArtifactKind.boundedContext, bc.id)) {
      count++;
    }
    for (final api in bc.exposedApis) {
      if (registry.hasPendingFor(ReverseSpecArtifactKind.exposedApi, api.id)) {
        count++;
      }
    }
    for (final ev in bc.publishedEvents) {
      if (registry.hasPendingFor(
        ReverseSpecArtifactKind.publishedEvent,
        ev.id,
      )) {
        count++;
      }
    }
    return count;
  }

  /// Compte les fonctions applicatives (`SystemCapability`) en attente de
  /// modération portées par [service].
  static int pendingFunctionsCountForService(
    ReverseSpecModerationRegistry registry,
    Microservice service,
  ) {
    var count = 0;
    for (final fn in service.capabilities) {
      if (registry.hasPendingFor(
        ReverseSpecArtifactKind.applicationFunction,
        fn.id,
      )) {
        count++;
      }
    }
    return count;
  }
}
