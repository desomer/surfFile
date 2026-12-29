/// Résolution des usages d'un modèle ou contrat du catalogue Design : cas
/// d'usage qui le manipulent, objets qui le contiennent et objets liés
/// ([ContractUsageResolver]), affichés par l'onglet « Utilisé par ».
library;

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/business_object_spec.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_layer_spec.dart';
import '../models/usecase_orchestration_spec.dart';

/// Nature du lien entre l'objet consulté et un autre objet du domaine.
enum ContractObjectLinkKind {
  /// L'autre objet porte un attribut du type de l'objet consulté.
  parent('Contient cet objet'),

  /// L'objet consulté porte un attribut du type de l'autre objet.
  child('Contenu par cet objet'),

  /// Relation déclarée par l'objet consulté.
  relation('Relation vers'),

  /// Relation déclarée par l'autre objet.
  incomingRelation('Relation depuis'),

  /// L'objet consulté hérite de l'autre objet.
  baseType('Hérite de'),

  /// L'autre objet hérite de l'objet consulté.
  subType('Sous-type');

  const ContractObjectLinkKind(this.label);

  /// Libellé français du lien.
  final String label;
}

/// Lien entre l'objet consulté et une autre entrée du catalogue.
@immutable
class ContractObjectUsage {
  /// Crée un lien vers [entry].
  ContractObjectUsage({
    required this.entry,
    required this.title,
    required this.kind,
    List<String> paths = const <String>[],
  }) : paths = List<String>.unmodifiable(paths);

  /// Entrée liée.
  final JsonNode entry;

  /// Titre métier de l'entrée liée (vide si absent).
  final String title;

  /// Nature du lien.
  final ContractObjectLinkKind kind;

  /// Attributs ou relations qui portent le lien (ex. `deliverySites[]`).
  final List<String> paths;
}

/// Cas d'usage qui manipule l'objet consulté.
@immutable
class ContractUseCaseUsage {
  /// Crée l'usage de l'objet par [useCase].
  ContractUseCaseUsage({
    required this.useCase,
    List<String> reasons = const <String>[],
    List<String> viaObjects = const <String>[],
  }) : reasons = List<String>.unmodifiable(reasons),
       viaObjects = List<String>.unmodifiable(viaObjects);

  /// Cas d'usage concerné.
  final ApplicationUseCaseSpec useCase;

  /// Raisons du lien direct (ex. `Agrégat cible`, `Écriture`).
  final List<String> reasons;

  /// Objets parents par lesquels passe un usage indirect, du plus proche au
  /// plus éloigné.
  final List<String> viaObjects;

  /// Vrai si le cas d'usage manipule l'objet sans passer par un parent.
  bool get isDirect => reasons.isNotEmpty;
}

/// Ensemble des usages d'un objet.
@immutable
class ContractUsageSummary {
  /// Crée la synthèse des usages.
  ContractUsageSummary({
    List<ContractUseCaseUsage> useCases = const <ContractUseCaseUsage>[],
    List<ContractObjectUsage> parents = const <ContractObjectUsage>[],
    List<ContractObjectUsage> linkedObjects = const <ContractObjectUsage>[],
  }) : useCases = List<ContractUseCaseUsage>.unmodifiable(useCases),
       parents = List<ContractObjectUsage>.unmodifiable(parents),
       linkedObjects = List<ContractObjectUsage>.unmodifiable(linkedObjects);

  /// Cas d'usage, directs d'abord puis via un objet parent.
  final List<ContractUseCaseUsage> useCases;

  /// Objets qui contiennent l'objet consulté.
  final List<ContractObjectUsage> parents;

  /// Autres objets liés (contenus, relations, héritage).
  final List<ContractObjectUsage> linkedObjects;
}

/// Calcule les usages d'une entrée à partir du seul contenu du domaine.
abstract final class ContractUsageResolver {
  static final RegExp _identifierRegex = RegExp('[A-Za-z_][A-Za-z0-9_-]*');
  static final RegExp _ruleCodeRegex = RegExp(
    '[A-Z]+(?:-[A-Z0-9]+)*-[0-9]+',
  );
  static final RegExp _objectSuffixRegex = RegExp(
    r'(?:Data|Entity|Model|Aggregate|Document|Schema)$',
  );
  static final RegExp _portSuffixRegex = RegExp(
    r'(?:Repository|Dal|Dao|Store)(?:Interface|Port|Adapter)*$',
  );

  /// Résout les usages de [entry] dans [document].
  static ContractUsageSummary resolve({
    required DomainContracts document,
    required JsonNode entry,
    UseCaseOrchestrationSpec? orchestration,
    DomainInboundEndpoints? inboundEndpoints,
  }) {
    final graph = _ObjectGraph(document);
    final parents = <ContractObjectUsage>[];
    final linked = <ContractObjectUsage>[];

    void add(
      List<ContractObjectUsage> target,
      ContractObjectLinkKind kind,
      Map<String, List<String>> pathsByEntryId,
    ) {
      for (final MapEntry(key: id, value: paths) in pathsByEntryId.entries) {
        final other = graph.entries[id];
        if (other == null || id == entry.id) continue;
        target.add(
          ContractObjectUsage(
            entry: other,
            title: document.details[id]?.title.trim() ?? '',
            kind: kind,
            paths: paths,
          ),
        );
      }
    }

    add(parents, ContractObjectLinkKind.parent, graph.parentsOf(entry.id));
    add(linked, ContractObjectLinkKind.child, graph.childrenOf(entry.id));
    add(linked, ContractObjectLinkKind.relation, graph.relationsOf(entry.id));
    add(
      linked,
      ContractObjectLinkKind.incomingRelation,
      graph.incomingRelationsOf(entry.id),
    );
    final base = graph.baseTypes[entry.id];
    if (base != null) {
      add(linked, ContractObjectLinkKind.baseType, {base: const <String>[]});
    }
    add(linked, ContractObjectLinkKind.subType, {
      for (final id in graph.subTypesOf(entry.id)) id: const <String>[],
    });

    return ContractUsageSummary(
      parents: parents,
      linkedObjects: linked,
      useCases: _useCases(graph, entry, orchestration, inboundEndpoints),
    );
  }

  static List<ContractUseCaseUsage> _useCases(
    _ObjectGraph graph,
    JsonNode entry,
    UseCaseOrchestrationSpec? orchestration,
    DomainInboundEndpoints? inboundEndpoints,
  ) {
    if (orchestration == null || orchestration.useCases.isEmpty) {
      return const <ContractUseCaseUsage>[];
    }
    final endpoints = _endpointTypes(inboundEndpoints);
    final direct = <ContractUseCaseUsage>[];
    final indirect = <ContractUseCaseUsage>[];
    final containers = graph.containersOf(entry.id);
    for (final useCase in orchestration.useCases) {
      final facts = _UseCaseFacts(useCase, endpoints);
      final reasons = _reasons(graph, entry, facts);
      if (reasons.isNotEmpty) {
        direct.add(ContractUseCaseUsage(useCase: useCase, reasons: reasons));
        continue;
      }
      final via = <String>[
        for (final container in containers)
          if (_reasons(graph, container, facts).isNotEmpty)
            DomainContracts.technicalNameOf(container),
      ];
      if (via.isNotEmpty) {
        indirect.add(ContractUseCaseUsage(useCase: useCase, viaObjects: via));
      }
    }
    return <ContractUseCaseUsage>[...direct, ...indirect];
  }

  /// Types cités par chaque route, indexés par signature `MÉTHODE chemin`.
  static List<({String label, Set<String> types, List<String> useCaseIds})>
  _endpointTypes(DomainInboundEndpoints? inbound) => [
    if (inbound != null)
      for (final root in inbound.roots)
        for (final node in root.children)
          if (inbound.details[node.id] case final EndpointDetails details)
            if (details.linkedUseCaseIds.isNotEmpty)
              (
                label:
                    '${DomainInboundEndpoints.methodOf(node)} '
                    '${DomainInboundEndpoints.openApiPathOf(node)}',
                types: _identifiers(
                  '${details.requestSource}\n${details.responsesSource}',
                ),
                useCaseIds: details.linkedUseCaseIds,
              ),
  ];

  static Set<String> _identifiers(String text) => {
    for (final match in _identifierRegex.allMatches(text)) match.group(0)!,
  };

  static List<String> _reasons(
    _ObjectGraph graph,
    JsonNode entry,
    _UseCaseFacts facts,
  ) {
    final name = DomainContracts.technicalNameOf(entry);
    final lower = name.toLowerCase();
    final useCase = facts.useCase;
    final reasons = <String>{};

    for (final usage in useCase.usedObjects) {
      if (usage.object.toLowerCase() != lower) continue;
      reasons.addAll(
        usage.access.isEmpty
            ? const <String>['Objet utilisé']
            : usage.access.map((a) => a.label),
      );
    }
    if (useCase.targetAggregate.trim().toLowerCase() == lower) {
      reasons.add('Agrégat cible');
    }
    if (facts.inputTypes.contains(name)) {
      reasons.add(UseCaseObjectAccess.input.label);
    }
    if (facts.outputTypes.contains(name)) {
      reasons.add(UseCaseObjectAccess.output.label);
    }
    for (final endpoint in facts.endpoints) {
      if (endpoint.types.contains(name)) reasons.add(endpoint.label);
    }
    if (HexagonalDomainLayerSpec.isEligibleType(entry.type)) {
      final declaredPort = graph.document
          .domainLayerFor(entry)
          .persistencePolicy
          .repositoryPortName
          .trim()
          .toLowerCase();
      final stem = name.replaceFirst(_objectSuffixRegex, '').toLowerCase();
      for (final rawPort in useCase.outboundPorts) {
        final port = rawPort.split('.').first.trim();
        if (port.isEmpty) continue;
        final portStem = port
            .replaceFirst(_portSuffixRegex, '')
            .replaceFirst(RegExp('^I(?=[A-Z][a-z])'), '');
        if (port.toLowerCase() == declaredPort ||
            (_portSuffixRegex.hasMatch(port) &&
                portStem.toLowerCase() == stem)) {
          reasons.add('Port $port');
        }
      }
    }
    for (final rule in graph.document.businessRulesFor(entry)) {
      final code = rule.code.trim().toUpperCase();
      if (facts.ruleRefs.contains(code) || facts.ruleRefs.contains(rule.id)) {
        reasons.add('Applique ${rule.code.trim()}');
      }
    }
    return reasons.toList();
  }
}

/// Données d'un cas d'usage préparées une fois pour tous les objets comparés.
class _UseCaseFacts {
  _UseCaseFacts(
    this.useCase,
    List<({String label, Set<String> types, List<String> useCaseIds})> all,
  ) : inputTypes = _types(useCase.triggerInputs),
      outputTypes = _types(useCase.outputs),
      endpoints = [
        for (final endpoint in all)
          if (endpoint.useCaseIds.contains(useCase.id)) endpoint,
      ],
      ruleRefs = {
        ...useCase.linkedSpecRefs,
        for (final text in [
          ...useCase.linkedSpecRefs,
          ...useCase.businessRules,
        ])
          for (final match in ContractUsageResolver._ruleCodeRegex.allMatches(
            text.toUpperCase(),
          ))
            match.group(0)!,
      };

  final ApplicationUseCaseSpec useCase;
  final Set<String> inputTypes;
  final Set<String> outputTypes;
  final List<({String label, Set<String> types, List<String> useCaseIds})>
  endpoints;
  final Set<String> ruleRefs;

  static Set<String> _types(List<UseCaseFieldSpec> fields) => {
    for (final field in fields) ...{
      ...ContractUsageResolver._identifiers(field.type),
      ..._types(field.children),
    },
  };
}

/// Références entre les objets d'un catalogue, dans les deux sens.
class _ObjectGraph {
  _ObjectGraph(this.document) {
    for (final group in document.groups) {
      for (final entry in group.children) {
        entries[entry.id] = entry;
        _idByName.putIfAbsent(
          DomainContracts.technicalNameOf(entry).toLowerCase(),
          () => entry.id,
        );
      }
    }
    for (final entry in entries.values) {
      final object = document.objects[entry.id];
      if (object == null) continue;
      _visitAttributes(entry.id, object.attributes, '');
      final base = document.parentEntryOf(entry);
      if (base != null) baseTypes[entry.id] = base.id;
      for (final relation in object.relations) {
        final target = _resolve(relation.targetObjectId);
        // L'héritage est déjà porté par `extendsObjectId`.
        if (target == null || target == base?.id) continue;
        _add(_relations, entry.id, target, relation.name);
      }
    }
  }

  final DomainContracts document;
  final Map<String, JsonNode> entries = <String, JsonNode>{};
  final Map<String, String> baseTypes = <String, String>{};
  final Map<String, String> _idByName = <String, String>{};

  /// Source → cible → chemins.
  final Map<String, Map<String, List<String>>> _children = {};
  final Map<String, Map<String, List<String>>> _relations = {};

  String? _resolve(String rawReference) {
    final reference = rawReference.trim();
    if (reference.isEmpty) return null;
    if (entries.containsKey(reference)) return reference;
    return _idByName[reference.toLowerCase()];
  }

  static void _add(
    Map<String, Map<String, List<String>>> edges,
    String source,
    String target,
    String path,
  ) => edges
      .putIfAbsent(source, () => {})
      .putIfAbsent(target, () => <String>[])
      .add(path);

  void _visitAttributes(
    String ownerId,
    List<BusinessAttribute> attributes,
    String prefix,
  ) {
    for (final attribute in attributes) {
      final path = '$prefix${attribute.name}${attribute.isArray ? '[]' : ''}';
      final target = _resolve(attribute.referenceObjectId);
      if (target != null) _add(_children, ownerId, target, path);
      _visitAttributes(ownerId, attribute.children, '$path.');
    }
  }

  static Map<String, List<String>> _incoming(
    Map<String, Map<String, List<String>>> edges,
    String id,
  ) => {
    for (final MapEntry(key: source, value: targets) in edges.entries)
      source: ?targets[id],
  };

  Map<String, List<String>> childrenOf(String id) => _children[id] ?? const {};
  Map<String, List<String>> parentsOf(String id) => _incoming(_children, id);
  Map<String, List<String>> relationsOf(String id) =>
      _relations[id] ?? const {};
  Map<String, List<String>> incomingRelationsOf(String id) =>
      _incoming(_relations, id);

  Iterable<String> subTypesOf(String id) => [
    for (final MapEntry(key: child, value: base) in baseTypes.entries)
      if (base == id) child,
  ];

  /// Objets qui embarquent [id], directement ou non, du plus proche au plus
  /// éloigné ; un sous-type embarque aussi les champs de son type de base.
  List<JsonNode> containersOf(String id) {
    final seen = <String>{id};
    final queue = <String>[id];
    for (var i = 0; i < queue.length; i++) {
      for (final next in [...parentsOf(queue[i]).keys, ...subTypesOf(queue[i])]) {
        if (seen.add(next)) queue.add(next);
      }
    }
    return [for (final container in queue.skip(1)) entries[container]!];
  }
}
