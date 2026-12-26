/// Analyseur déterministe de cohérence et d'urbanisme pour la Capability Map,
/// les Bounded Contexts, le Context Map DDD et le Modèle C4
/// ([ContextMapCoherenceAnalyzer], [ContextMapCoherenceIssue]).
library;

import 'package:flutter/foundation.dart';

import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/system_capability.dart';

/// Niveau de gravité d'un constat d'audit Context Map / C4.
enum ContextMapIssueSeverity {
  /// Incohérence structurelle bloquante (référence cassée, cycle de parenté).
  error('Erreur'),

  /// Risque d'urbanisme ou d'architecture à traiter (couplage fort, absence d'owner/BC/ACL).
  warning('Avertissement'),

  /// Piste de complétude ou d'alignement (applicatif non représenté en C4, etc.).
  info('Info');

  /// Construit un niveau de gravité.
  const ContextMapIssueSeverity(this.label);

  /// Libellé français.
  final String label;
}

/// Périmètre fonctionnel d'un constat d'audit Context Map / C4.
enum ContextMapIssueScope {
  /// Capability Map d'entreprise (Business Capabilities L1/L2).
  capabilityMap('Capability Map'),

  /// Bounded Contexts DDD.
  boundedContexts('Bounded Contexts'),

  /// Context Map (relations DDD et dépendances techniques).
  contextMap('Context Map'),

  /// Modèle C4 (Acteurs, Conteneurs L2, Flux).
  c4Model('Modèle C4');

  /// Construit un périmètre d'audit.
  const ContextMapIssueScope(this.label);

  /// Libellé français.
  final String label;
}

/// Constat unitaire immuable issu de [ContextMapCoherenceAnalyzer.analyze].
@immutable
class ContextMapCoherenceIssue {
  /// Crée un constat de cohérence immuable.
  const ContextMapCoherenceIssue({
    required this.code,
    required this.severity,
    required this.scope,
    required this.message,
    this.targetId = '',
    this.suggestion = '',
  });

  /// Code machine stable du constat (ex. `capability_without_bounded_context`).
  final String code;

  /// Gravité du constat.
  final ContextMapIssueSeverity severity;

  /// Couche d'architecture concernée.
  final ContextMapIssueScope scope;

  /// Description claire en français.
  final String message;

  /// Identifiant de l'élément cible (capability, BC, relation, dépendance, C4).
  final String targetId;

  /// Piste de remédiation concise.
  final String suggestion;

  /// Sérialise le constat en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'code': code,
    'severity': severity.name,
    'scope': scope.name,
    'message': message,
    if (targetId.isNotEmpty) 'targetId': targetId,
    if (suggestion.isNotEmpty) 'suggestion': suggestion,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContextMapCoherenceIssue &&
          other.code == code &&
          other.severity == severity &&
          other.scope == scope &&
          other.message == message &&
          other.targetId == targetId &&
          other.suggestion == suggestion;

  @override
  int get hashCode =>
      Object.hash(code, severity, scope, message, targetId, suggestion);
}

/// Moteur pur d'audit de cohérence des 5 niveaux d'architecture du [DomainCatalog] :
/// Capability Map → Bounded Contexts → Context Map (DDD) → Applicatifs → Modèle C4.
abstract final class ContextMapCoherenceAnalyzer {
  /// Analyse l'ensemble de la cartographie de [catalog] et retourne la liste
  /// des constats triés par gravité (`error` → `warning` → `info`).
  static List<ContextMapCoherenceIssue> analyze(DomainCatalog catalog) {
    final issues = <ContextMapCoherenceIssue>[];

    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final serviceById = <String, Microservice>{
      for (final s in catalog.microservices) s.id: s,
    };
    final bcById = <String, BoundedContext>{
      for (final bc in catalog.boundedContexts) bc.id: bc,
    };
    final capById = <String, EnterpriseCapability>{
      for (final cap in catalog.enterpriseCapabilities) cap.id: cap,
    };
    final bcLinkedCapIds = <String>{
      for (final bc in catalog.boundedContexts) ...bc.capabilityIds,
    };
    final sysCapById = <String, ({Microservice service, SystemCapability cap})>{
      for (final svc in catalog.microservices)
        for (final sc in svc.capabilities) sc.id: (service: svc, cap: sc),
    };
    final activeParentCapIds = <String>{
      for (final cap in catalog.enterpriseCapabilities)
        if (cap.isActive &&
            cap.parentCapabilityId != null &&
            cap.parentCapabilityId!.trim().isNotEmpty)
          cap.parentCapabilityId!.trim(),
    };
    final linkedSysCapIdsAcrossEnterprise = <String>{
      for (final cap in catalog.enterpriseCapabilities)
        if (cap.isActive) ...cap.linkedSystemCapabilityIds,
    };

    // 1. Business Capabilities (Capability Map)
    for (final cap in catalog.enterpriseCapabilities) {
      if (!cap.isActive) continue;
      if (cap.parentCapabilityId != null &&
          cap.parentCapabilityId!.isNotEmpty &&
          !capById.containsKey(cap.parentCapabilityId)) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'capability_missing_parent',
            severity: ContextMapIssueSeverity.error,
            scope: ContextMapIssueScope.capabilityMap,
            targetId: cap.id,
            message:
                'Business Capability « ${cap.name} » (${cap.code}) : capability parente « ${cap.parentCapabilityId} » introuvable.',
            suggestion:
                'Rattacher cette capability à une capability L1 existante ou la passer en L1 (parentCapabilityId: null).',
          ),
        );
      }
      for (final domId in cap.linkedDomainIds) {
        if (!domainById.containsKey(domId)) {
          issues.add(
            ContextMapCoherenceIssue(
              code: 'capability_missing_domain',
              severity: ContextMapIssueSeverity.error,
              scope: ContextMapIssueScope.capabilityMap,
              targetId: cap.id,
              message:
                  'Business Capability « ${cap.name} » : domaine lié « $domId » introuvable.',
            ),
          );
        }
      }
      for (final bcId in cap.linkedBoundedContextIds) {
        if (!bcById.containsKey(bcId)) {
          issues.add(
            ContextMapCoherenceIssue(
              code: 'capability_missing_bounded_context',
              severity: ContextMapIssueSeverity.error,
              scope: ContextMapIssueScope.capabilityMap,
              targetId: cap.id,
              message:
                  'Business Capability « ${cap.name} » : Bounded Context lié « $bcId » introuvable.',
            ),
          );
        }
      }
      for (final sysCapId in cap.linkedSystemCapabilityIds) {
        if (!sysCapById.containsKey(sysCapId)) {
          issues.add(
            ContextMapCoherenceIssue(
              code: 'capability_missing_system_capability',
              severity: ContextMapIssueSeverity.error,
              scope: ContextMapIssueScope.capabilityMap,
              targetId: cap.id,
              message:
                  'Business Capability « ${cap.name} » (${cap.code}) : fonction applicative liée « $sysCapId » introuvable.',
              suggestion:
                  'Retirer cette référence cassée ou associer une fonction applicative existante (ArchiMate Realization).',
            ),
          );
        }
      }
      final hasBcLink =
          cap.linkedBoundedContextIds.any(bcById.containsKey) ||
          bcLinkedCapIds.contains(cap.id);
      if (!hasBcLink) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'capability_without_bounded_context',
            severity: ContextMapIssueSeverity.warning,
            scope: ContextMapIssueScope.capabilityMap,
            targetId: cap.id,
            message:
                'Business Capability « ${cap.name} » (${cap.code}) n’est portée par aucun Bounded Context.',
            suggestion:
                'Associer cette capability à un ou plusieurs Bounded Contexts pour assurer l’alignement métier ↔ architecture.',
          ),
        );
      }
      if (cap.ownerTeam.trim().isEmpty) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'capability_without_owner_team',
            severity: ContextMapIssueSeverity.info,
            scope: ContextMapIssueScope.capabilityMap,
            targetId: cap.id,
            message:
                'Business Capability « ${cap.name} » (${cap.code}) n’a pas d’équipe propriétaire (`ownerTeam`).',
          ),
        );
      }

      // Applicatifs actifs réalisant cette Business Capability (via BC ou Realization directe)
      final realizingServices = <String, Microservice>{};
      final linkedBcIds = <String>{
        ...cap.linkedBoundedContextIds,
        for (final bc in catalog.boundedContexts)
          if (bc.isActive && bc.capabilityIds.contains(cap.id)) bc.id,
      };
      for (final bcId in linkedBcIds) {
        final bc = bcById[bcId];
        if (bc == null || !bc.isActive) continue;
        for (final svcId in bc.systemIds) {
          final svc = serviceById[svcId];
          if (svc != null && svc.isActive) {
            realizingServices[svc.id] = svc;
          }
        }
      }
      for (final sysCapId in cap.linkedSystemCapabilityIds) {
        final match = sysCapById[sysCapId];
        if (match != null && match.service.isActive) {
          realizingServices[match.service.id] = match.service;
        }
      }

      if (realizingServices.isNotEmpty) {
        final servicesList = realizingServices.values.toList();
        if (cap.strategicType == CapabilityStrategicType.core &&
            servicesList.every((s) => s.kind.isOffTheShelf)) {
          issues.add(
            ContextMapCoherenceIssue(
              code: 'core_capability_only_external',
              severity: ContextMapIssueSeverity.warning,
              scope: ContextMapIssueScope.capabilityMap,
              targetId: cap.id,
              message:
                  'Business Capability Core « ${cap.name} » (${cap.code}) réalisée uniquement par des solutions externes / sur étagère (${servicesList.map((s) => s.name).join(', ')}).',
              suggestion:
                  'Vérifier la classification stratégique (Core vs Generic/Supporting) ou sécuriser la différenciation interne.',
            ),
          );
        }
        if (cap.strategicType == CapabilityStrategicType.generic) {
          final customBackends = servicesList
              .where(
                (s) =>
                    s.kind == DomainSystemKind.microservice ||
                    s.kind == DomainSystemKind.monolith ||
                    s.kind == DomainSystemKind.worker,
              )
              .toList();
          if (customBackends.isNotEmpty) {
            issues.add(
              ContextMapCoherenceIssue(
                code: 'generic_capability_custom_build',
                severity: ContextMapIssueSeverity.info,
                scope: ContextMapIssueScope.capabilityMap,
                targetId: cap.id,
                message:
                    'Business Capability Generic « ${cap.name} » (${cap.code}) portée par du spécifique interne (${customBackends.map((s) => s.name).join(', ')}).',
                suggestion:
                    'Évaluer une stratégie Buy over Build (progiciel / outil open-source / SaaS) pour libérer la capacité sur le Core.',
              ),
            );
          }
        }

        // Redondance applicative sur une capability feuille (sans sous-capability active)
        final isLeafCap = !activeParentCapIds.contains(cap.id);
        if (isLeafCap) {
          final internalByKind = <DomainSystemKind, List<Microservice>>{};
          for (final svc in servicesList) {
            if (svc.kind.isOffTheShelf) continue;
            (internalByKind[svc.kind] ??= <Microservice>[]).add(svc);
          }
          for (final entry in internalByKind.entries) {
            if (entry.value.length >= 2) {
              issues.add(
                ContextMapCoherenceIssue(
                  code: 'capability_application_overlap',
                  severity: ContextMapIssueSeverity.warning,
                  scope: ContextMapIssueScope.capabilityMap,
                  targetId: cap.id,
                  message:
                      'Doublon potentiel sur « ${cap.name} » (${cap.code}) : ${entry.value.length} applicatifs de type ${entry.key.shortLabel} (${entry.value.map((s) => s.name).join(', ')}).',
                  suggestion:
                      'Découper la capability en sous-capabilities L2, clarifier la frontière de responsabilité ou rationaliser les applicatifs.',
                ),
              );
            }
          }
        }
      }
    }

    // Fonctions applicatives actives non reliées à une Business Capability (si Capability Map peuplée)
    if (catalog.enterpriseCapabilities.any((c) => c.isActive)) {
      for (final svc in catalog.microservices) {
        if (!svc.isActive || svc.kind.isExternal) continue;
        for (final sc in svc.capabilities) {
          if (!sc.isActive) continue;
          if (!linkedSysCapIdsAcrossEnterprise.contains(sc.id)) {
            issues.add(
              ContextMapCoherenceIssue(
                code: 'system_capability_unlinked_to_business',
                severity: ContextMapIssueSeverity.info,
                scope: ContextMapIssueScope.capabilityMap,
                targetId: svc.id,
                message:
                    'Fonction applicative « ${sc.name} » (${svc.name}) non reliée à une Business Capability.',
                suggestion:
                    'Associer cette fonction applicative à la Business Capability qu’elle réalise (ArchiMate Realization).',
              ),
            );
          }
        }
      }
    }

    // 2. Bounded Contexts
    final activeBcs = catalog.boundedContexts.where((bc) => bc.isActive).toList();
    final capLinkedBcIds = <String>{
      for (final cap in catalog.enterpriseCapabilities)
        ...cap.linkedBoundedContextIds,
    };

    for (final bc in activeBcs) {
      if (!domainById.containsKey(bc.domainId)) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'bounded_context_missing_domain',
            severity: ContextMapIssueSeverity.error,
            scope: ContextMapIssueScope.boundedContexts,
            targetId: bc.id,
            message:
                'Bounded Context « ${bc.name} » (${bc.code}) : domaine applicatif « ${bc.domainId} » introuvable.',
          ),
        );
      }
      for (final sysId in bc.systemIds) {
        if (!serviceById.containsKey(sysId)) {
          issues.add(
            ContextMapCoherenceIssue(
              code: 'bounded_context_missing_system',
              severity: ContextMapIssueSeverity.error,
              scope: ContextMapIssueScope.boundedContexts,
              targetId: bc.id,
              message:
                  'Bounded Context « ${bc.name} » : applicatif lié « $sysId » introuvable.',
            ),
          );
        }
      }
      if (bc.ownerTeam.trim().isEmpty) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'bounded_context_without_owner_team',
            severity: ContextMapIssueSeverity.warning,
            scope: ContextMapIssueScope.boundedContexts,
            targetId: bc.id,
            message:
                'Bounded Context « ${bc.name} » (${bc.code}) n’a pas d’équipe propriétaire (`ownerTeam`).',
            suggestion:
                'Renseigner une équipe produit/engineering alignée sur la frontière du contexte (Team Topologies).',
          ),
        );
      }
      if (bc.systemIds.isEmpty) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'bounded_context_without_systems',
            severity: ContextMapIssueSeverity.warning,
            scope: ContextMapIssueScope.boundedContexts,
            targetId: bc.id,
            message:
                'Bounded Context « ${bc.name} » (${bc.code}) n’est implémenté par aucun applicatif (`systemIds` vide).',
            suggestion:
                'Relier les microservices, BFF, monolithes ou fronts qui réalisent ce contexte.',
          ),
        );
      }
      if (bc.capabilityIds.isEmpty && !capLinkedBcIds.contains(bc.id)) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'bounded_context_without_capabilities',
            severity: ContextMapIssueSeverity.info,
            scope: ContextMapIssueScope.boundedContexts,
            targetId: bc.id,
            message:
                'Bounded Context « ${bc.name} » (${bc.code}) n’est rattaché à aucune Business Capability.',
          ),
        );
      }
      if (bc.strategicType == CapabilityStrategicType.core &&
          bc.exposedApis.isEmpty &&
          bc.publishedEvents.isEmpty) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'core_context_without_interfaces',
            severity: ContextMapIssueSeverity.info,
            scope: ContextMapIssueScope.boundedContexts,
            targetId: bc.id,
            message:
                'Bounded Context Core « ${bc.name} » (${bc.code}) ne déclare ni API exposée ni événement publié.',
            suggestion:
                'Exécuter la synchronisation depuis le catalogue ou documenter ses interfaces clés.',
          ),
        );
      }
    }

    // 3. Relations DDD & Dépendances (Context Map)
    for (final rel in catalog.contextMapRelations) {
      final up = bcById[rel.upstreamContextId];
      final down = bcById[rel.downstreamContextId];
      if (up == null || down == null) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'relation_missing_bounded_context',
            severity: ContextMapIssueSeverity.error,
            scope: ContextMapIssueScope.contextMap,
            targetId: rel.id,
            message:
                'Relation DDD « ${rel.id} » (${rel.relationType.shortCode}) : contexte manquant (${rel.upstreamContextId} → ${rel.downstreamContextId}).',
          ),
        );
        continue;
      }
      if (rel.dependencyMode == ContextDependencyMode.sharedDatabase) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'relation_shared_database_coupling',
            severity: ContextMapIssueSeverity.warning,
            scope: ContextMapIssueScope.contextMap,
            targetId: rel.id,
            message:
                'Relation « ${up.name} → ${down.name} » : couplage fort par base de données partagée (`sharedDatabase`).',
            suggestion:
                'Privilégier une API contractuelle (OHS/PL) ou des événements asynchrones pour découpler les contextes.',
          ),
        );
      }
      if (rel.relationType == DddRelationType.bigBallOfMud) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'relation_big_ball_of_mud_risk',
            severity: ContextMapIssueSeverity.warning,
            scope: ContextMapIssueScope.contextMap,
            targetId: rel.id,
            message:
                'Relation « ${up.name} → ${down.name} » marquée `bigBallOfMud` : risque élevé de corruption du modèle.',
            suggestion:
                'Introduire une Anti-Corruption Layer (ACL) en aval pour isoler le domaine cible.',
          ),
        );
      }
      if (rel.relationType == DddRelationType.conformist &&
          down.strategicType == CapabilityStrategicType.core &&
          (rel.criticality == ContextDependencyCriticality.high ||
              rel.criticality == ContextDependencyCriticality.critical)) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'core_context_critical_conformist',
            severity: ContextMapIssueSeverity.warning,
            scope: ContextMapIssueScope.contextMap,
            targetId: rel.id,
            message:
                'Le Bounded Context Core « ${down.name} » est en relation Conformist (${rel.criticality.label}) envers « ${up.name} ».',
            suggestion:
                'Protéger le domaine Core par une Anti-Corruption Layer (ACL) afin d’éviter la fuite du modèle amont.',
          ),
        );
      }
    }

    // Détection de dépendances problématiques et cycles entre Bounded Contexts
    final depGraph = <String, Set<String>>{};
    for (final dep in catalog.contextDependencies) {
      final src = bcById[dep.sourceContextId];
      if (src == null) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'dependency_missing_source',
            severity: ContextMapIssueSeverity.error,
            scope: ContextMapIssueScope.contextMap,
            targetId: dep.id,
            message:
                'Dépendance « ${dep.id} » : Bounded Context source « ${dep.sourceContextId} » introuvable.',
          ),
        );
        continue;
      }
      if (dep.targetContextId != null &&
          dep.targetContextId!.isNotEmpty &&
          !bcById.containsKey(dep.targetContextId)) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'dependency_missing_target_context',
            severity: ContextMapIssueSeverity.error,
            scope: ContextMapIssueScope.contextMap,
            targetId: dep.id,
            message:
                'Dépendance « ${dep.id} » depuis « ${src.name} » : Bounded Context cible « ${dep.targetContextId} » introuvable.',
          ),
        );
      }
      if (dep.targetSystemId != null &&
          dep.targetSystemId!.isNotEmpty &&
          !serviceById.containsKey(dep.targetSystemId)) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'dependency_missing_target_system',
            severity: ContextMapIssueSeverity.error,
            scope: ContextMapIssueScope.contextMap,
            targetId: dep.id,
            message:
                'Dépendance « ${dep.id} » depuis « ${src.name} » : applicatif cible « ${dep.targetSystemId} » introuvable.',
          ),
        );
      }
      if (dep.mode == ContextDependencyMode.sharedDatabase) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'dependency_shared_database',
            severity: ContextMapIssueSeverity.warning,
            scope: ContextMapIssueScope.contextMap,
            targetId: dep.id,
            message:
                'Dépendance « ${dep.id} » depuis « ${src.name} » : accès direct en base partagée (`sharedDatabase`).',
            suggestion:
                'Remplacer par un contrat API ou un flux d’événements asynchrone.',
          ),
        );
      }
      if (dep.mode == ContextDependencyMode.syncApi &&
          dep.criticality == ContextDependencyCriticality.critical) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'critical_sync_dependency',
            severity: ContextMapIssueSeverity.info,
            scope: ContextMapIssueScope.contextMap,
            targetId: dep.id,
            message:
                'Dépendance synchrone critique depuis « ${src.name} » (${dep.contractOrEvent.isNotEmpty ? dep.contractOrEvent : dep.protocol}) : vérifier circuit-breaker, timeout et fallback.',
          ),
        );
      }
      if (dep.targetContextId != null &&
          dep.targetContextId!.isNotEmpty &&
          dep.targetContextId != dep.sourceContextId &&
          bcById.containsKey(dep.targetContextId)) {
        (depGraph[dep.sourceContextId] ??= <String>{}).add(
          dep.targetContextId!,
        );
      }
    }

    // Détection simple de cycles (A → ... → A) dans le graphe de dépendances inter-BC
    final reportedCycles = <String>{};
    for (final start in depGraph.keys) {
      final path = <String>[start];
      final visited = <String>{start};
      void dfs(String current) {
        for (final next in depGraph[current] ?? const <String>{}) {
          if (next == start && path.length >= 2) {
            final canonical = ([...path]..sort()).join('|');
            if (reportedCycles.add(canonical)) {
              final labels = [...path, start]
                  .map((id) => bcById[id]?.name ?? id)
                  .join(' → ');
              issues.add(
                ContextMapCoherenceIssue(
                  code: 'dependency_cycle_detected',
                  severity: ContextMapIssueSeverity.warning,
                  scope: ContextMapIssueScope.contextMap,
                  targetId: start,
                  message: 'Cycle de dépendances détecté : $labels.',
                  suggestion:
                      'Casser la dépendance circulaire via événements asynchrones, inversion de dépendance ou révision des frontières de contextes.',
                ),
              );
            }
          } else if (visited.add(next)) {
            path.add(next);
            dfs(next);
            path.removeLast();
            visited.remove(next);
          }
        }
      }

      dfs(start);
    }

    // 4. Modèle C4
    final c4 = catalog.c4Architecture;
    final c4NodeIds = <String>{
      for (final a in c4.actors) a.id,
      for (final c in c4.containers) c.id,
      for (final bc in catalog.boundedContexts) bc.id,
    };
    final representedServiceIds = <String>{};
    for (final container in c4.containers) {
      if (container.boundedContextId != null &&
          container.boundedContextId!.isNotEmpty &&
          !bcById.containsKey(container.boundedContextId)) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'c4_container_missing_bounded_context',
            severity: ContextMapIssueSeverity.error,
            scope: ContextMapIssueScope.c4Model,
            targetId: container.id,
            message:
                'Conteneur C4 « ${container.name} » : Bounded Context « ${container.boundedContextId} » introuvable.',
          ),
        );
      }
      if (container.linkedMicroserviceId != null &&
          container.linkedMicroserviceId!.isNotEmpty) {
        if (!serviceById.containsKey(container.linkedMicroserviceId)) {
          issues.add(
            ContextMapCoherenceIssue(
              code: 'c4_container_missing_service',
              severity: ContextMapIssueSeverity.error,
              scope: ContextMapIssueScope.c4Model,
              targetId: container.id,
              message:
                  'Conteneur C4 « ${container.name} » : applicatif lié « ${container.linkedMicroserviceId} » introuvable.',
            ),
          );
        } else {
          representedServiceIds.add(container.linkedMicroserviceId!);
        }
      }
    }

    for (final rel in c4.relations) {
      if (!c4NodeIds.contains(rel.sourceId) ||
          !c4NodeIds.contains(rel.targetId)) {
        issues.add(
          ContextMapCoherenceIssue(
            code: 'c4_relation_broken_endpoint',
            severity: ContextMapIssueSeverity.error,
            scope: ContextMapIssueScope.c4Model,
            targetId: rel.id,
            message:
                'Flux C4 « ${rel.label} » (${rel.id}) : nœud source ou cible introuvable (${rel.sourceId} → ${rel.targetId}).',
          ),
        );
      }
    }

    // Applicatifs actifs non représentés dans le Modèle C4
    if (c4.containers.isNotEmpty || activeBcs.isNotEmpty) {
      for (final svc in catalog.microservices) {
        if (!svc.isActive) continue;
        if (!representedServiceIds.contains(svc.id)) {
          issues.add(
            ContextMapCoherenceIssue(
              code: 'service_missing_in_c4',
              severity: ContextMapIssueSeverity.info,
              scope: ContextMapIssueScope.c4Model,
              targetId: svc.id,
              message:
                  'L’applicatif « ${svc.name} » (${svc.serviceCode}) n’est pas encore représenté comme conteneur dans le Modèle C4.',
              suggestion:
                  'Exécuter `sync_context_map_from_catalog` pour matérialiser automatiquement les applicatifs en conteneurs C4.',
            ),
          );
        }
      }
    }

    // Tri stable par gravité (error -> warning -> info) puis par périmètre.
    issues.sort((a, b) {
      final sev = a.severity.index.compareTo(b.severity.index);
      if (sev != 0) return sev;
      return a.scope.index.compareTo(b.scope.index);
    });

    return List<ContextMapCoherenceIssue>.unmodifiable(issues);
  }
}
