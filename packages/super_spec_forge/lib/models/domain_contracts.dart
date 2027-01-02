/// Catalogue DSL d'un domaine et métadonnées des entrées éditées dans l'arbre.
library;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:yaml/yaml.dart';

import 'business_object_spec.dart';
import 'business_rule_spec.dart';
import 'contract_stage.dart';
import 'domain_layer_spec.dart';
import 'spec_origin_baseline.dart';
import 'spec_stage_chat.dart';

export 'contract_stage.dart';

/// Propriétés qui ne font pas partie de la syntaxe compacte `nom: type`.
@immutable
class ContractDetails {
  /// Crée les métadonnées associées à une entrée de contrat.
  ContractDetails({
    this.title = '',
    this.version = '0.0.1',
    Map<ContractStage, ContractStatus> states = const {},
    this.specOrigin,
    this.serviceId,
    this.auditName = '',
    this.deliveredFingerprint = '',
  }) : states = Map.unmodifiable(states) {
    validate();
  }

  /// Motif de version sémantique `x.y.z`.
  static final versionPattern = RegExp(
    r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
  );

  /// Métadonnées par défaut d'une nouvelle entrée.
  static final defaults = ContractDetails();

  /// Libellé métier de l'entrée.
  final String title;

  /// Version sémantique (`x.y.z`).
  final String version;

  /// Avancement par étape ([ContractStage]) de l'entrée.
  final Map<ContractStage, ContractStatus> states;

  /// Photographie d'origine Spec optionnelle lorsque l'entrée provient d'une promotion.
  final SpecOriginBaseline? specOrigin;

  /// Identifiant optionnel du service backend propriétaire (`null` = partagé sur tout le domaine).
  final String? serviceId;

  /// Nom lu dans le code par le Reverse, gardé quand l'entrée est renommée pour
  /// la reconnaître au réimport (vide si l'entrée n'a jamais changé de nom).
  final String auditName;

  /// Empreinte du contrat à sa dernière livraison, tenue par
  /// `ContractDeliveryTracker` (vide s'il n'a jamais été livré, ou l'a été avant
  /// l'apparition des empreintes).
  final String deliveredFingerprint;

  /// Indique si cette entrée est visible pour le service [targetServiceId].
  ///
  /// Retourne `true` lorsque [targetServiceId] est `null` (« Domaine global »),
  /// lorsque [serviceId] est `null` (entrée partagée), ou lorsqu'ils sont égaux.
  bool matchesService(String? targetServiceId) =>
      targetServiceId == null ||
      serviceId == null ||
      serviceId == targetServiceId;

  /// Vérifie les invariants des métadonnées du contrat.
  void validate() {
    if (!versionPattern.hasMatch(version)) {
      throw const FormatException('La version doit être au format x.y.z.');
    }
    if (serviceId != null && serviceId!.trim().isEmpty) {
      throw const FormatException(
        'ContractDetails.serviceId ne peut pas être une chaîne vide.',
      );
    }
    specOrigin?.validate();
  }

  /// Copie modifiée des métadonnées du contrat.
  ContractDetails copyWith({
    String? title,
    String? version,
    Map<ContractStage, ContractStatus>? states,
    SpecOriginBaseline? specOrigin,
    bool clearSpecOrigin = false,
    String? serviceId,
    bool clearServiceId = false,
    String? auditName,
    String? deliveredFingerprint,
  }) => ContractDetails(
    title: title ?? this.title,
    version: version ?? this.version,
    states: states ?? this.states,
    specOrigin: clearSpecOrigin ? null : (specOrigin ?? this.specOrigin),
    serviceId: clearServiceId ? null : (serviceId ?? this.serviceId),
    auditName: auditName ?? this.auditName,
    deliveredFingerprint: deliveredFingerprint ?? this.deliveredFingerprint,
  );

  /// Sérialise les métadonnées du contrat en JSON.
  Map<String, Object?> toJson() => {
    'title': title,
    'version': version,
    'states': contractStatesToJson(states),
    if (specOrigin != null) 'specOrigin': specOrigin!.toJson(),
    if (serviceId != null) 'serviceId': serviceId,
    if (auditName.isNotEmpty) 'auditName': auditName,
    if (deliveredFingerprint.isNotEmpty)
      'deliveredFingerprint': deliveredFingerprint,
  };

  /// Désérialise les métadonnées du contrat depuis JSON.
  factory ContractDetails.fromJson(Object? raw) {
    if (raw case {
      'title': String title,
      'version': String version,
      'states': Map states,
    }) {
      final parsed = parseContractStatesJson(states, strict: true);
      final rawSpecOrigin = raw['specOrigin'];
      final rawServiceId = (raw['serviceId'] as String?)?.trim();
      return ContractDetails(
        title: title,
        version: version,
        states: parsed,
        specOrigin: rawSpecOrigin != null
            ? SpecOriginBaseline.fromJson(rawSpecOrigin)
            : null,
        serviceId: (rawServiceId == null || rawServiceId.isEmpty)
            ? null
            : rawServiceId,
        auditName: (raw['auditName'] as String?)?.trim() ?? '',
        deliveredFingerprint:
            (raw['deliveredFingerprint'] as String?)?.trim() ?? '',
      );
    }
    throw const FormatException('Métadonnées du contrat invalides.');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContractDetails &&
          other.title == title &&
          other.version == version &&
          mapEquals(other.states, states) &&
          other.specOrigin == specOrigin &&
          other.serviceId == serviceId &&
          other.auditName == auditName &&
          other.deliveredFingerprint == deliveredFingerprint;

  @override
  int get hashCode => Object.hash(
    title,
    version,
    Object.hashAllUnordered([
      for (final e in states.entries) Object.hash(e.key, e.value),
    ]),
    specOrigin,
    serviceId,
    auditName,
    deliveredFingerprint,
  );
}

/// Source YAML, arbre aux ID stables et métadonnées indexées par ID d'entrée.
@immutable
class DomainContracts {
  const DomainContracts._(
    this.source,
    this.groups,
    this.removed,
    this.details, {
    this.objects = const {},
    this.chats = const {},
    this.domainLayers = const {},
    this.domainLayerChats = const {},
    this.businessRules = const {},
    this.catalogChatMessages = const <SpecChatMessage>[],
  });

  static const types = {
    'model',
    'part',
    'component',
    'createxdto',
    'updatexdto',
    'xresponsedto',
    'xlistitemdto',
    'xquerydto',
    'eventxpayloaddto',
    'eventxenvelopedto',
    'flatfile',
  };
  static final empty = parse('models:\n\ncomponents:\n\ndto:\n\nmessage:\n');
  final String source;

  /// Rubriques du DSL ; [patch] conserve l'ID des entrées déplacées.
  final List<JsonNode> groups;

  /// Sous-arbres supprimés ([JsonModel.removedNodes]) : un bloc coupé puis
  /// recollé retrouve son ID, donc ses métadonnées.
  final List<JsonNode> removed;

  /// Titre, version et états indexés par [JsonNode.id].
  final Map<String, ContractDetails> details;

  /// Détail (attributs) de chaque modèle, indexé par [JsonNode.id] : il suit
  /// l'entrée déplacée, renommée ou recollée comme [details].
  final Map<String, BusinessObjectSpec> objects;

  /// Historique du chat IA de chaque modèle, indexé par [JsonNode.id].
  final Map<String, List<SpecChatMessage>> chats;

  /// Spécification de la couche Domain (Architecture Hexagonale) de chaque entrée,
  /// indexée par [JsonNode.id].
  final Map<String, HexagonalDomainLayerSpec> domainLayers;

  /// Historique du chat IA de la couche Domain de chaque entrée, indexé par [JsonNode.id].
  final Map<String, List<SpecChatMessage>> domainLayerChats;

  /// Règles de gestion (`RG-xxx`) propres au Design rattachées à chaque entrée,
  /// indexées par [JsonNode.id].
  final Map<String, List<BusinessRuleSpec>> businessRules;

  /// Historique du chat IA global du catalogue « Modèles & Contrats » du domaine.
  final List<SpecChatMessage> catalogChatMessages;

  static Yaml2JsonSchemasParser get _parser =>
      Yaml2JsonSchemasParser(externalTypes: types);

  /// Nouveau catalogue sans métadonnées : chaque entrée reçoit un nouvel ID.
  static DomainContracts parse(String source) {
    final model = _parser.model('contracts', source);
    return _publish(source, model.nodes, model.removedNodes, const {});
  }

  /// Nom technique DSL d'une entrée (son nom s'il est déjà un identifiant valide).
  static String technicalNameOf(JsonNode entry) =>
      BusinessAttribute.isValidDslIdentifier(entry.name)
      ? entry.name
      : BusinessAttribute.toPascalCaseDslIdentifier(entry.name);

  /// Autres entrées du domaine que [entry] peut référencer, indexées par ID,
  /// avec un nom technique unique (préfixé par la rubrique en cas d'homonyme).
  Map<String, String> referenceTargetsOf(JsonNode entry) {
    final used = {technicalNameOf(entry)};
    final targets = <String, String>{};
    for (final group in groups) {
      for (final other in group.children) {
        if (other.id == entry.id) continue;
        var name = technicalNameOf(other);
        if (!used.add(name)) {
          final base = BusinessAttribute.normalizeDslIdentifier(
            '${group.name}_$name',
          );
          name = base;
          for (var i = 2; !used.add(name); i++) {
            name = '$base$i';
          }
        }
        targets[other.id] = name;
      }
    }
    return targets;
  }

  static final RegExp _legacyExtendsHintRegex = RegExp(
    r'^Hérite de\s*:\s*([A-Za-z_][A-Za-z0-9_-]*)',
    multiLine: true,
  );

  /// Détail de [entry] : l'objet stocké, ou un objet vide de même ID. Le nom
  /// technique suit le nom DSL et le nom métier le titre de l'entrée.
  BusinessObjectSpec objectFor(JsonNode entry) {
    final title = details[entry.id]?.title.trim() ?? '';
    final name = title.isEmpty ? entry.name : title;
    final technicalName = technicalNameOf(entry);
    return objects[entry.id]?.copyWith(
          name: name,
          technicalName: technicalName,
        ) ??
        BusinessObjectSpec(
          id: entry.id,
          name: name,
          technicalName: technicalName,
        );
  }

  /// Entrée parente directement héritée par [entry] via `extendsObjectId`
  /// (ou l'indication historique `Hérite de : <Parent>` dans sa description),
  /// ou `null` si aucun parent résolu n'existe dans ce document.
  JsonNode? parentEntryOf(JsonNode entry) {
    final obj = objectFor(entry);
    var ref = obj.extendsObjectId?.trim() ?? '';
    if (ref.isEmpty && obj.description.isNotEmpty) {
      final match = _legacyExtendsHintRegex.firstMatch(obj.description);
      if (match != null) {
        ref = match.group(1) ?? '';
      }
    }
    if (ref.isEmpty) return null;
    final byId = entryById(ref);
    if (byId != null && byId.id != entry.id) return byId;
    final needle = ref.toLowerCase();
    final strippedNeedle =
        needle.startsWith('obj_') && needle.length > 4
            ? needle.substring(4)
            : needle;
    for (final group in groups) {
      for (final candidate in group.children) {
        if (candidate.id == entry.id) continue;
        final techLower = technicalNameOf(candidate).toLowerCase();
        final nameLower = candidate.name.trim().toLowerCase();
        if (techLower == needle ||
            nameLower == needle ||
            techLower == strippedNeedle ||
            nameLower == strippedNeedle) {
          return candidate;
        }
      }
    }
    return null;
  }

  /// Chaîne d'héritage ordonnée de l'ancêtre racine jusqu'à [entry] inclus.
  /// Protégée contre les cycles d'héritage.
  List<JsonNode> inheritanceChainOf(JsonNode entry) {
    final reverseChain = <JsonNode>[entry];
    final visited = <String>{entry.id};
    var current = entry;
    while (true) {
      final parent = parentEntryOf(current);
      if (parent == null || !visited.add(parent.id)) break;
      reverseChain.add(parent);
      current = parent;
    }
    return List<JsonNode>.unmodifiable(reverseChain.reversed);
  }

  /// Liste détaillée des attributs effectifs de [entry] (ancêtre → enfant),
  /// précisant pour chacun son entrée d'origine, s'il est hérité et s'il
  /// redéfinit un attribut parent.
  List<
    ({
      BusinessAttribute attribute,
      JsonNode sourceEntry,
      bool isInherited,
      bool isOverridden,
    })
  >
  resolvedAttributesOf(JsonNode entry) {
    final chain = inheritanceChainOf(entry);
    final byName =
        <
          String,
          ({
            BusinessAttribute attribute,
            JsonNode sourceEntry,
            bool isInherited,
            bool isOverridden,
          })
        >{};
    for (final level in chain) {
      final levelObj = objectFor(level);
      final isSelf = level.id == entry.id;
      for (final attr in levelObj.attributes) {
        final key = attr.name.toLowerCase();
        final hadAncestor = byName.containsKey(key);
        byName[key] = (
          attribute: attr,
          sourceEntry: level,
          isInherited: !isSelf,
          isOverridden: isSelf && hadAncestor,
        );
      }
    }
    return List.unmodifiable(byName.values);
  }

  /// Liste fusionnée des attributs effectifs de [entry] en incluant les champs
  /// hérités via `extendsObjectId` (du parent le plus haut vers l'enfant).
  /// En cas de redéfinition de même nom, l'enfant l'emporte.
  List<BusinessAttribute> effectiveAttributesOf(JsonNode entry) =>
      List<BusinessAttribute>.unmodifiable([
        for (final item in resolvedAttributesOf(entry)) item.attribute,
      ]);

  /// Liste fusionnée des relations effectives de [entry], en excluant les
  /// collisions de nom avec les attributs effectifs ainsi que les relations
  /// techniques d'héritage (`extends`).
  List<BusinessRelation> effectiveRelationsOf(
    JsonNode entry, {
    Set<String>? excludedAttributeNames,
  }) {
    final excluded =
        excludedAttributeNames ??
        {for (final a in effectiveAttributesOf(entry)) a.name.toLowerCase()};
    final chain = inheritanceChainOf(entry);
    final byName = <String, BusinessRelation>{};
    for (final level in chain) {
      final levelObj = objectFor(level);
      for (final rel in levelObj.relations) {
        final key = rel.name.toLowerCase();
        if (excluded.contains(key)) continue;
        if (levelObj.extendsObjectId != null && key == 'extends') continue;
        byName[key] = rel;
      }
    }
    return List<BusinessRelation>.unmodifiable(byName.values);
  }

  /// Retourne le [BusinessObjectSpec] de [entry] enrichi avec ses attributs
  /// et relations effectifs (propres + hérités via `extendsObjectId`).
  BusinessObjectSpec effectiveObjectFor(JsonNode entry) {
    final base = objectFor(entry);
    if (parentEntryOf(entry) == null) return base;
    final attrs = effectiveAttributesOf(entry);
    final rels = effectiveRelationsOf(
      entry,
      excludedAttributeNames: {for (final a in attrs) a.name.toLowerCase()},
    );
    return base.copyWith(attributes: attrs, relations: rels);
  }

  /// Couche Domain (Architecture Hexagonale) de [entry], ou [HexagonalDomainLayerSpec.empty].
  HexagonalDomainLayerSpec domainLayerFor(JsonNode entry) =>
      domainLayers[entry.id] ?? HexagonalDomainLayerSpec.empty;

  /// Règles de gestion rattachées à [entry] côté Design.
  List<BusinessRuleSpec> businessRulesFor(JsonNode entry) =>
      businessRules[entry.id] ?? const <BusinessRuleSpec>[];

  /// Remplace le détail et/ou l'historique du chat de l'entrée [id].
  DomainContracts withModel(
    String id, {
    BusinessObjectSpec? object,
    List<SpecChatMessage>? chat,
  }) {
    if (entryById(id) == null) {
      throw FormatException('Entrée introuvable : $id.');
    }
    if (object != null) {
      if (object.id != id) {
        throw FormatException('Le détail ${object.id} n’appartient pas à $id.');
      }
      object.validate();
    }
    return DomainContracts._(
      source,
      groups,
      removed,
      details,
      objects: Map.unmodifiable({...objects, id: ?(object ?? objects[id])}),
      chats: Map.unmodifiable({
        ...chats,
        id: ?(chat == null
            ? chats[id]
            : List<SpecChatMessage>.unmodifiable(chat)),
      }),
      domainLayers: domainLayers,
      domainLayerChats: domainLayerChats,
      businessRules: businessRules,
      catalogChatMessages: catalogChatMessages,
    );
  }

  /// Remplace la couche Domain et/ou son historique de chat IA pour l'entrée [id].
  DomainContracts withDomainLayer(
    String id, {
    HexagonalDomainLayerSpec? layer,
    List<SpecChatMessage>? chat,
  }) {
    if (entryById(id) == null) {
      throw FormatException('Entrée introuvable : $id.');
    }
    layer?.validate();
    final nextLayers = <String, HexagonalDomainLayerSpec>{...domainLayers};
    if (layer != null) {
      if (layer.isEmpty) {
        nextLayers.remove(id);
      } else {
        nextLayers[id] = layer;
      }
    }
    return DomainContracts._(
      source,
      groups,
      removed,
      details,
      objects: objects,
      chats: chats,
      domainLayers: Map.unmodifiable(nextLayers),
      domainLayerChats: Map.unmodifiable({
        ...domainLayerChats,
        id: ?(chat == null
            ? domainLayerChats[id]
            : List<SpecChatMessage>.unmodifiable(chat)),
      }),
      businessRules: businessRules,
      catalogChatMessages: catalogChatMessages,
    );
  }

  /// Remplace la liste des règles de gestion associées à l'entrée [id].
  DomainContracts withBusinessRules(
    String id,
    List<BusinessRuleSpec> rules,
  ) {
    if (entryById(id) == null) {
      throw FormatException('Entrée introuvable : $id.');
    }
    for (final rule in rules) {
      rule.validate();
    }
    final nextRules = <String, List<BusinessRuleSpec>>{...businessRules};
    if (rules.isEmpty) {
      nextRules.remove(id);
    } else {
      nextRules[id] = List<BusinessRuleSpec>.unmodifiable(rules);
    }
    return DomainContracts._(
      source,
      groups,
      removed,
      details,
      objects: objects,
      chats: chats,
      domainLayers: domainLayers,
      domainLayerChats: domainLayerChats,
      businessRules: Map.unmodifiable(nextRules),
      catalogChatMessages: catalogChatMessages,
    );
  }

  /// Remplace l'historique du chat IA global du catalogue « Modèles & Contrats ».
  DomainContracts withCatalogChatMessages(List<SpecChatMessage> messages) =>
      DomainContracts._(
        source,
        groups,
        removed,
        details,
        objects: objects,
        chats: chats,
        domainLayers: domainLayers,
        domainLayerChats: domainLayerChats,
        businessRules: businessRules,
        catalogChatMessages: List<SpecChatMessage>.unmodifiable(messages),
      );

  /// Retourne une copie conservant la structure de ce document mais en
  /// reprenant les historiques de chat IA depuis [other].
  DomainContracts withAllChatsFrom(DomainContracts other) {
    final entryIds = <String>{
      for (final group in groups)
        for (final child in group.children) child.id,
    };
    final nextChats = <String, List<SpecChatMessage>>{};
    for (final id in entryIds) {
      final msgs = other.chats[id] ?? chats[id];
      if (msgs != null && msgs.isNotEmpty) {
        nextChats[id] = msgs;
      }
    }
    final nextLayerChats = <String, List<SpecChatMessage>>{};
    for (final id in entryIds) {
      final msgs = other.domainLayerChats[id] ?? domainLayerChats[id];
      if (msgs != null && msgs.isNotEmpty) {
        nextLayerChats[id] = msgs;
      }
    }
    return DomainContracts._(
      source,
      groups,
      removed,
      details,
      objects: objects,
      chats: Map.unmodifiable(nextChats),
      domainLayers: domainLayers,
      domainLayerChats: Map.unmodifiable(nextLayerChats),
      businessRules: businessRules,
      catalogChatMessages: other.catalogChatMessages,
    );
  }

  /// Applique [next] avec l'algorithme de [JsonModel] : une entrée déplacée
  /// dans une autre rubrique, renommée, retypée ou recollée garde son ID et
  /// ses métadonnées. Parse entièrement avant de publier : une saisie
  /// invalide lève une [FormatException] sans modifier ce document.
  DomainContracts patch(
    String next, [
    Map<String, ContractDetails>? details,
    String? defaultServiceId,
  ]) {
    final previousIds = <String>{
      for (final group in groups)
        for (final child in group.children) child.id,
    };
    final model = JsonModel(
      name: 'contracts',
      json: null,
      nodes: groups,
      removedNodes: removed,
    );
    _parser.patch(model, next);
    final baseDetails = details ?? this.details;
    final trimmedDefaultService = defaultServiceId?.trim();
    Map<String, ContractDetails> effectiveDetails = baseDetails;
    if (trimmedDefaultService != null && trimmedDefaultService.isNotEmpty) {
      final enriched = Map<String, ContractDetails>.of(baseDetails);
      for (final group in model.nodes) {
        for (final child in group.children) {
          if (!previousIds.contains(child.id) && !enriched.containsKey(child.id)) {
            enriched[child.id] = ContractDetails(
              serviceId: trimmedDefaultService,
            );
          }
        }
      }
      effectiveDetails = enriched;
    }
    return _publish(
      next,
      model.nodes,
      model.removedNodes,
      effectiveDetails,
      objects,
      chats,
      domainLayers,
      domainLayerChats,
      businessRules,
      catalogChatMessages,
    );
  }

  static DomainContracts _publish(
    String source,
    List<JsonNode> groups,
    List<JsonNode> removed,
    Map<String, ContractDetails> details, [
    Map<String, BusinessObjectSpec> objects = const {},
    Map<String, List<SpecChatMessage>> chats = const {},
    Map<String, HexagonalDomainLayerSpec> domainLayers = const {},
    Map<String, List<SpecChatMessage>> domainLayerChats = const {},
    Map<String, List<BusinessRuleSpec>> businessRules = const {},
    List<SpecChatMessage> catalogChatMessages = const <SpecChatMessage>[],
  ]) {
    for (final group in groups) {
      if ((group.type != 'object' && group.type != 'null') ||
          group.properties.isNotEmpty) {
        throw FormatException('${group.name} : rubrique attendue.');
      }
      for (final node in group.children) {
        if (!types.contains(node.type) ||
            node.properties.isNotEmpty ||
            node.children.isNotEmpty) {
          throw FormatException(
            '${node.path} : type attendu parmi ${types.join(', ')}.',
          );
        }
      }
    }
    final ids = {
      for (final node in _walk([...groups, ...removed])) node.id,
    };
    Map<String, V> alive<V>(Map<String, V> byId) => Map.unmodifiable({
      for (final entry in byId.entries)
        if (ids.contains(entry.key)) entry.key: entry.value,
    });
    return DomainContracts._(
      source,
      List.unmodifiable(groups),
      List.unmodifiable(removed),
      alive(details),
      objects: alive(objects),
      chats: alive(chats),
      domainLayers: alive(domainLayers),
      domainLayerChats: alive(domainLayerChats),
      businessRules: alive(businessRules),
      catalogChatMessages: List<SpecChatMessage>.unmodifiable(
        catalogChatMessages,
      ),
    );
  }

  static Iterable<JsonNode> _walk(List<JsonNode> nodes) sync* {
    for (final node in nodes) {
      yield node;
      yield* _walk(node.children);
    }
  }

  /// Entrée courante d'ID [id], ou `null` si elle n'existe plus.
  JsonNode? entryById(String? id) => groups
      .expand((group) => group.children)
      .where((node) => node.id == id)
      .firstOrNull;

  /// Ne remplace que le scalaire concerné, sans reformater commentaires ou rubriques.
  DomainContracts edit(JsonNode node, String type, ContractDetails detail) {
    if (entryById(node.id) == null) {
      throw FormatException('Entrée introuvable : ${node.path}.');
    }
    var next = source;
    if (type != node.type) {
      final yaml = loadYamlNode(source);
      final group = yaml is YamlMap ? yaml.nodes[node.parent?.name] : null;
      final value = group is YamlMap ? group.nodes[node.name] : null;
      if (value is! YamlScalar || value.value != node.type) {
        throw FormatException('Modifiez le type de ${node.path} dans le DSL.');
      }
      final span = value.span;
      next = source.replaceRange(span.start.offset, span.end.offset, type);
    }
    return patch(next, {...details, node.id: detail});
  }

  Map<String, Object?> toJson() => {
    'source': source,
    'nodes': [for (final node in groups) _nodeToJson(node)],
    if (removed.isNotEmpty)
      'removed': [for (final node in removed) _nodeToJson(node)],
    'details': {for (final e in details.entries) e.key: e.value.toJson()},
    if (objects.isNotEmpty)
      'objects': {for (final e in objects.entries) e.key: e.value.toJson()},
    if (chats.isNotEmpty)
      'chats': {
        for (final e in chats.entries)
          e.key: [for (final message in e.value) _messageToJson(message)],
      },
    if (domainLayers.isNotEmpty)
      'domainLayers': {
        for (final e in domainLayers.entries)
          if (e.value.isNotEmpty) e.key: e.value.toJson(),
      },
    if (domainLayerChats.isNotEmpty)
      'domainLayerChats': {
        for (final e in domainLayerChats.entries)
          if (e.value.isNotEmpty)
            e.key: [for (final message in e.value) _messageToJson(message)],
      },
    if (businessRules.isNotEmpty)
      'businessRules': {
        for (final e in businessRules.entries)
          if (e.value.isNotEmpty)
            e.key: [for (final rule in e.value) rule.toJson()],
      },
    if (catalogChatMessages.isNotEmpty)
      'catalogChatMessages': [
        for (final message in catalogChatMessages) _messageToJson(message),
      ],
  };

  /// Le catalogue est réécrit à chaque saisie : seuls le nom et le type des
  /// pièces jointes sont conservés, pas leur contenu.
  static Map<String, Object?> _messageToJson(SpecChatMessage message) => message
      .copyWith(
        attachments: [
          for (final a in message.attachments)
            VibeChatAttachment(
              name: a.name,
              mimeType: a.mimeType,
              bytes: Uint8List(0),
            ),
        ],
      )
      .toJson();

  static Map<String, Object?> _nodeToJson(JsonNode node) => {
    'id': node.id,
    'name': node.name,
    'type': node.type,
    'value': node.value,
    if (node.children.isNotEmpty)
      'children': [for (final child in node.children) _nodeToJson(child)],
  };

  /// [ids] impose l'unicité ; les sous-arbres supprimés peuvent partager l'ID
  /// d'un nœud sorti avant leur suppression, comme dans [JsonModel].
  static List<JsonNode> _restore(
    Object? raw,
    JsonNode? parent,
    Set<String>? ids,
  ) {
    if (raw is! List) {
      throw const FormatException('Arbre de contrats invalide.');
    }
    final nodes = <JsonNode>[];
    for (final item in raw) {
      if (item case {'id': String id, 'name': String name, 'type': String type}
          when ids?.add(id) ?? true) {
        final node = JsonNode(
          id: id,
          name: name,
          type: type,
          value: item['value'],
          parent: parent,
        );
        node.children.addAll(_restore(item['children'] ?? const [], node, ids));
        nodes.add(node);
      } else {
        throw const FormatException('Nœud de contrat invalide.');
      }
    }
    return nodes;
  }

  // Seuls les scalaires de type des anciens catalogues changent de casse.
  static String _upgradeStoredSource(String source) {
    const legacy = {'XResponseDto', 'eventXEnvelopeDto'};
    if (!legacy.any(source.contains)) return source;
    final YamlNode root;
    try {
      root = loadYamlNode(source);
    } on YamlException catch (error) {
      throw FormatException(error.toString());
    }
    if (root is! YamlMap) return source;
    final edits = <int, YamlScalar>{};
    for (final group in root.nodes.values.whereType<YamlMap>()) {
      for (final scalar in group.nodes.values.whereType<YamlScalar>()) {
        if (legacy.contains(scalar.value)) {
          edits[scalar.span.start.offset] = scalar;
        }
      }
    }
    for (final start in edits.keys.toList()..sort((a, b) => b.compareTo(a))) {
      final scalar = edits[start]!;
      source = source.replaceRange(
        start,
        scalar.span.end.offset,
        (scalar.value as String).toLowerCase(),
      );
    }
    return source;
  }

  factory DomainContracts.fromJson(Object? raw) {
    if (raw case {
      'source': String stored,
      'details': Map<String, dynamic> rawDetails,
    }) {
      final source = _upgradeStoredSource(stored);
      final details = rawDetails.map(
        (key, value) => MapEntry(key, ContractDetails.fromJson(value)),
      );
      final nodes = raw['nodes'];
      if (nodes == null) {
        // Ancien format : métadonnées indexées par chemin `rubrique.nom`.
        final fresh = parse(source);
        return _publish(source, fresh.groups, fresh.removed, {
          for (final node in _walk(fresh.groups)) node.id: ?details[node.path],
        });
      }
      final rawObjects = raw['objects'] ?? const <String, Object?>{};
      final rawChats = raw['chats'] ?? const <String, Object?>{};
      final rawDomainLayers = raw['domainLayers'] ?? const <String, Object?>{};
      final rawDomainLayerChats =
          raw['domainLayerChats'] ?? const <String, Object?>{};
      final rawBusinessRules =
          raw['businessRules'] ?? const <String, Object?>{};
      final rawCatalogChat = raw['catalogChatMessages'];
      if (rawObjects is! Map ||
          rawChats is! Map ||
          rawDomainLayers is! Map ||
          rawDomainLayerChats is! Map ||
          rawBusinessRules is! Map) {
        throw const FormatException('Détails des modèles invalides.');
      }
      final parsedCatalogChat = rawCatalogChat is List
          ? List<SpecChatMessage>.unmodifiable(<SpecChatMessage>[
              for (final message in rawCatalogChat)
                SpecChatMessage.fromJson(message),
            ])
          : const <SpecChatMessage>[];
      final restoredGroups = _restore(nodes, null, {});
      final techLowerByTarget = <String, String>{};
      for (final group in restoredGroups) {
        for (final child in group.children) {
          final techLower = technicalNameOf(child).toLowerCase();
          techLowerByTarget[child.id.toLowerCase()] = techLower;
          techLowerByTarget[techLower] = techLower;
          techLowerByTarget['obj_$techLower'] = techLower;
        }
      }
      String resolveTarget(String rawTarget) {
        final key = rawTarget.trim().toLowerCase();
        return techLowerByTarget[key] ?? key;
      }

      return DomainContracts._(
        source,
        restoredGroups,
        _restore(raw['removed'] ?? const [], null, null),
        details,
        objects: {
          for (final MapEntry(:key, :value) in rawObjects.entries)
            '$key': BusinessObjectSpec.fromJson(value).normalizedRelations(
              resolveTarget: resolveTarget,
            ),
        },
        chats: {
          for (final MapEntry(:key, :value) in rawChats.entries)
            '$key': switch (value) {
              List messages => List<SpecChatMessage>.unmodifiable([
                for (final message in messages)
                  SpecChatMessage.fromJson(message),
              ]),
              _ => throw const FormatException(
                'Historique de modèle invalide.',
              ),
            },
        },
        domainLayers: {
          for (final MapEntry(:key, :value) in rawDomainLayers.entries)
            '$key': HexagonalDomainLayerSpec.fromJson(value),
        },
        domainLayerChats: {
          for (final MapEntry(:key, :value) in rawDomainLayerChats.entries)
            '$key': switch (value) {
              List messages => List<SpecChatMessage>.unmodifiable([
                for (final message in messages)
                  SpecChatMessage.fromJson(message),
              ]),
              _ => throw const FormatException(
                'Historique de couche Domain invalide.',
              ),
            },
        },
        businessRules: {
          for (final MapEntry(:key, :value) in rawBusinessRules.entries)
            '$key': switch (value) {
              List rules => List<BusinessRuleSpec>.unmodifiable([
                for (final rule in rules) BusinessRuleSpec.fromJson(rule),
              ]),
              _ => throw const FormatException(
                'Règles de gestion du modèle invalides.',
              ),
            },
        },
        catalogChatMessages: parsedCatalogChat,
      ).patch(source);
    }
    throw const FormatException('Catalogue de contrats invalide.');
  }
}
