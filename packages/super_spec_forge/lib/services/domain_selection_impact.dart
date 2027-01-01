/// Ce que touche la reprise d'objets d'un domaine ([DomainSelectionImpact]) :
/// autres projets en cours, cas d'usage, points d'entrée et objets dépendants.
library;

import 'package:flutter/foundation.dart';

import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/implementation_state.dart';
import '../models/spec_forge_project.dart';
import 'contract_usage_resolver.dart';
import 'domain_project_builder.dart';

/// Feature en cours qui fait évoluer les mêmes objets.
typedef ConcurrentFeature = ({
  String projectName,
  String featureLabel,
  List<String> objectNames,
});

/// Élément du SI qui dépend d'objets choisis.
typedef DependentItem = ({String name, List<String> objectNames});

/// Éléments des domaines qui dépendent d'une sélection.
@immutable
class DomainSelectionImpact {
  const DomainSelectionImpact._({
    required this.useCases,
    required this.endpoints,
    required this.objects,
  });

  /// Calcule les dépendances de [selection] dans [catalog].
  factory DomainSelectionImpact.of(
    DomainCatalog catalog,
    Set<DomainEntryKey> selection,
  ) {
    final useCases = <(String, String), Set<String>>{};
    final endpoints = <(String, String), Set<String>>{};
    final objects = <(String, String), Set<String>>{};
    for (final domain in catalog.domains) {
      final contracts = domain.contracts;
      if (contracts == null) continue;
      for (final key in selection) {
        if (key.domainId != domain.id) continue;
        final entry = contracts.entryById(key.entryId);
        if (entry == null) continue;
        final name = contracts.objectFor(entry).name;
        void add(
          Map<(String, String), Set<String>> target,
          String item,
        ) => target.putIfAbsent((domain.id, item), () => {}).add(name);

        final usage = ContractUsageResolver.resolve(
          document: contracts,
          entry: entry,
          orchestration: domain.useCaseOrchestration,
          inboundEndpoints: domain.inboundEndpoints,
        );
        final useCaseIds = <String>{};
        for (final item in usage.useCases) {
          add(useCases, item.useCase.name);
          if (item.isDirect) useCaseIds.add(item.useCase.id);
        }
        for (final item in [...usage.parents, ...usage.linkedObjects]) {
          final depends = switch (item.kind) {
            ContractObjectLinkKind.parent ||
            ContractObjectLinkKind.incomingRelation ||
            ContractObjectLinkKind.subType => true,
            _ => false,
          };
          if (!depends ||
              selection.contains((
                domainId: domain.id,
                entryId: item.entry.id,
              ))) {
            continue;
          }
          add(objects, contracts.objectFor(item.entry).name);
        }
        final technicalName = DomainContracts.technicalNameOf(entry);
        final citation = RegExp(
          '(?<![A-Za-z0-9_])${RegExp.escape(technicalName)}(?![A-Za-z0-9_])',
        );
        final inbound = domain.inboundEndpoints;
        for (final root in inbound?.roots ?? const []) {
          for (final node in root.children) {
            final details = inbound!.details[node.id];
            if (details == null) continue;
            if (details.linkedUseCaseIds.any(useCaseIds.contains) ||
                citation.hasMatch(details.requestSource) ||
                citation.hasMatch(details.responsesSource)) {
              add(
                endpoints,
                '${DomainInboundEndpoints.methodOf(node)} '
                '${DomainInboundEndpoints.openApiPathOf(node)}',
              );
            }
          }
        }
      }
    }
    List<DependentItem> list(Map<(String, String), Set<String>> source) => [
      for (final MapEntry(key: (_, name), value: names) in source.entries)
        (name: name, objectNames: names.toList()),
    ];
    return DomainSelectionImpact._(
      useCases: list(useCases),
      endpoints: list(endpoints),
      objects: list(objects),
    );
  }

  /// Cas d'usage qui manipulent ces objets, directement ou par un parent.
  final List<DependentItem> useCases;

  /// Points d'entrée qui exposent ces objets ou leurs cas d'usage.
  final List<DependentItem> endpoints;

  /// Objets non choisis qui les contiennent, les référencent ou en héritent.
  final List<DependentItem> objects;

  /// Vrai si rien ne dépend de la sélection.
  bool get isEmpty => useCases.isEmpty && endpoints.isEmpty && objects.isEmpty;

  /// Features en cours de [projects] qui créent ou modifient les mêmes objets.
  /// Une feature qui les cite sans les changer n'en fait pas partie.
  static List<ConcurrentFeature> concurrentFeatures(
    DomainCatalog catalog,
    Set<DomainEntryKey> selection,
    Iterable<SpecForgeProject> projects,
  ) {
    final sources = [
      for (final source in DomainProjectBuilder.sourcesOf(catalog))
        if (selection.contains(source.key))
          (
            source: source,
            origin: catalog.domains
                .firstWhere((d) => d.id == source.key.domainId)
                .contracts!
                .details[source.key.entryId]
                ?.specOrigin,
          ),
    ];
    final result = <ConcurrentFeature>[];
    for (final project in projects) {
      for (final feature in project.allFeatures) {
        if (!feature.status.isOpen) continue;
        final names = <String>{};
        for (final object in feature.businessObjects) {
          if (feature.implementationStateOf(object.id) ==
              ImplementationState.existing) {
            continue;
          }
          final baseline = feature.syncBaselineFor(object.id);
          for (final (:source, :origin) in sources) {
            // L'origine connue prime : un homonyme d'un autre domaine n'est pas
            // le même objet.
            final isSame =
                baseline != null &&
                    baseline.sourceKind == ObjectSyncSourceKind.designDomain
                ? baseline.sourceDomainId == source.key.domainId &&
                      baseline.sourceEntryId == source.key.entryId
                : (origin?.projectId == project.id &&
                          origin?.specObjectId == object.id) ||
                      object.technicalName.toLowerCase() ==
                          source.technicalName.toLowerCase();
            if (isSame) names.add(source.name);
          }
        }
        if (names.isNotEmpty) {
          result.add((
            projectName: project.name,
            featureLabel: feature.displayLabel,
            objectNames: names.toList(),
          ));
        }
      }
    }
    return result;
  }
}
