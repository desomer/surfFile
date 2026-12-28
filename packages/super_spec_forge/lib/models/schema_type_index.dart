/// Index de résolution et d'expansion récursive des types de schéma
/// (modèles & contrats [DomainContracts], [ValueObjectSpec] composites et types
/// SDL partagés GraphQL) avec protection contre les cycles et plafond de
/// profondeur ([SchemaTypeIndex], [SchemaTreeItem], [SchemaTreeBuilder]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import 'business_object_spec.dart';
import 'domain_contracts.dart';
import 'value_object_spec.dart';

/// Modèle résolu depuis [DomainContracts] avec clé canonique pour la détection
/// des cycles récursifs.
@immutable
class ResolvedContractModel {
  /// Construit un modèle de contrat résolu.
  const ResolvedContractModel({
    required this.canonicalKey,
    required this.technicalName,
    required this.object,
  });

  /// Clé canonique unique (ex. `contract:<entryId>`).
  final String canonicalKey;

  /// Nom technique DSL du modèle ou DTO (ex. `SaleIdentifiers`).
  final String technicalName;

  /// Spécification effective de l'objet (attributs propres + hérités).
  final BusinessObjectSpec object;
}

/// Nœud enrichi d'un arbre de schéma (issu d'un [JsonNode] DSL ou déplié depuis
/// un [BusinessAttribute] d'un modèle, VO composite ou type SDL partagé).
@immutable
class SchemaTreeItem {
  /// Construit une entrée d'arbre de schéma.
  const SchemaTreeItem({
    required this.name,
    required this.rawType,
    required this.displayType,
    this.fieldPath = '',
    this.dslNode,
    this.isExpandedMember = false,
    this.isRecursiveRef = false,
    this.isDepthCapped = false,
    this.recursiveTargetName,
    this.required = false,
    this.nullable = false,
    this.isArray = false,
    this.isRef = false,
    this.hasChildren = false,
    this.childCount = 0,
    this.description = '',
    this.defaultValue,
    this.enumValues = const <String>[],
    this.constraints = '',
  });

  /// Nœud DSL source lorsque la ligne provient directement d'un schéma YAML.
  final JsonNode? dslNode;

  /// Chemin logique pointé complet (ex. `identifiers.orderId`, `arguments.data.name`).
  final String fieldPath;

  /// Nom du champ ou de la section.
  final String name;

  /// Nom technique brut du type résolu (ex. `SaleIdentifiers`, `string`).
  final String rawType;

  /// Libellé de type affiché avec modificateurs `[]` / `?`.
  final String displayType;

  /// `true` lorsque le champ provient du dépliage d'un type référencé.
  final bool isExpandedMember;

  /// `true` lorsqu'une boucle récursive a interrompu l'expansion.
  final bool isRecursiveRef;

  /// `true` lorsque le plafond de profondeur a interrompu l'expansion.
  final bool isDepthCapped;

  /// Nom du type cible lorsqu'une récursion ou limite de profondeur s'applique.
  final String? recursiveTargetName;

  /// Indique si le champ est obligatoire.
  final bool required;

  /// Indique si le champ accepte `null`.
  final bool nullable;

  /// Indique si le champ est une liste.
  final bool isArray;

  /// Indique si le type est une référence externe / modèle / VO.
  final bool isRef;

  /// Indique si ce nœud possède des enfants dans l'arbre.
  final bool hasChildren;

  /// Nombre d'enfants directs affichés sous ce nœud.
  final int childCount;

  /// Description fonctionnelle ou documentation du champ.
  final String description;

  /// Valeur par défaut éventuelle.
  final String? defaultValue;

  /// Valeurs d'énumération éventuelles.
  final List<String> enumValues;

  /// Contraintes complémentaires en texte libre.
  final String constraints;
}

/// Index unifié permettant de résoudre un nom ou identifiant de type vers son
/// modèle [DomainContracts], son [ValueObjectSpec] ou un type SDL partagé.
class SchemaTypeIndex {
  /// Construit l'index à partir des contrats du domaine, des Value Objects
  /// résolus et des éventuels types SDL partagés (ex. `input` / `type` GraphQL).
  SchemaTypeIndex({
    required DomainContracts? contracts,
    required List<ValueObjectSpec> valueObjects,
    List<JsonNode> sharedSchemaTypes = const <JsonNode>[],
    Iterable<DomainContracts> fallbackContracts = const <DomainContracts>[],
  }) {
    if (contracts != null) {
      _indexContracts(contracts, overwrite: true);
    }
    for (final other in fallbackContracts) {
      if (identical(other, contracts)) continue;
      _indexContracts(other, overwrite: false);
    }
    for (final vo in valueObjects) {
      _voById[vo.id] = vo;
      _voByExactName[vo.technicalName] = vo;
      _voByExactName.putIfAbsent(vo.name, () => vo);
      _voByLowerName[vo.technicalName.toLowerCase()] = vo;
      _voByLowerName.putIfAbsent(vo.name.toLowerCase(), () => vo);
    }
    for (final shared in sharedSchemaTypes) {
      final name = shared.name.trim();
      if (name.isEmpty) continue;
      _sharedByExactName.putIfAbsent(name, () => shared);
      _sharedByLowerName.putIfAbsent(name.toLowerCase(), () => shared);
    }
  }

  final Map<String, ResolvedContractModel> _contractById = {};
  final Map<String, ResolvedContractModel> _contractByExactName = {};
  final Map<String, ResolvedContractModel> _contractByLowerName = {};
  final Map<String, ValueObjectSpec> _voById = {};
  final Map<String, ValueObjectSpec> _voByExactName = {};
  final Map<String, ValueObjectSpec> _voByLowerName = {};
  final Map<String, JsonNode> _sharedByExactName = {};
  final Map<String, JsonNode> _sharedByLowerName = {};

  void _indexContracts(DomainContracts contracts, {required bool overwrite}) {
    void put(
      Map<String, ResolvedContractModel> map,
      String key,
      ResolvedContractModel value,
    ) {
      if (key.isEmpty) return;
      if (overwrite) {
        map[key] = value;
      } else {
        map.putIfAbsent(key, () => value);
      }
    }

    for (final group in contracts.groups) {
      for (final entry in group.children) {
        final techName = DomainContracts.technicalNameOf(entry);
        final object = contracts.effectiveObjectFor(entry);
        final resolved = ResolvedContractModel(
          canonicalKey: 'contract:${entry.id}',
          technicalName: techName,
          object: object,
        );
        put(_contractById, entry.id, resolved);
        if (object.id != entry.id) {
          put(_contractById, object.id, resolved);
        }
        put(_contractByExactName, techName, resolved);
        _contractByExactName.putIfAbsent(entry.name, () => resolved);
        _contractByExactName.putIfAbsent(object.technicalName, () => resolved);
        _contractByExactName.putIfAbsent(object.name, () => resolved);

        final techLower = techName.toLowerCase();
        put(_contractByLowerName, techLower, resolved);
        _contractByLowerName.putIfAbsent('obj_$techLower', () => resolved);
        _contractByLowerName.putIfAbsent(
          entry.name.toLowerCase(),
          () => resolved,
        );
        _contractByLowerName.putIfAbsent(
          object.technicalName.toLowerCase(),
          () => resolved,
        );
        _contractByLowerName.putIfAbsent(
          object.name.toLowerCase(),
          () => resolved,
        );
      }
    }
  }

  /// Indique si [type] représente un type complexe/externe (ni primitif, ni
  /// conteneur générique `object`/`enum`/`union`/composition).
  static bool isExternalReferenceType(String type) =>
      type.isNotEmpty &&
      type != 'null' &&
      !Yaml2JsonSchemasParser.primitives.contains(type) &&
      type != Yaml2JsonSchemasParser.objectType &&
      type != Yaml2JsonSchemasParser.enumType &&
      type != Yaml2JsonSchemasParser.unionType &&
      !Yaml2JsonSchemasParser.compositions.contains(type);

  /// Recherche un modèle de contrat par ID ou nom technique/métier.
  ResolvedContractModel? contractFor(String idOrName) {
    final trimmed = idOrName.trim();
    if (trimmed.isEmpty) return null;
    return _contractById[trimmed] ??
        _contractByExactName[trimmed] ??
        _contractByLowerName[trimmed.toLowerCase()];
  }

  /// Recherche un [ValueObjectSpec] par ID ou nom technique/métier.
  ValueObjectSpec? valueObjectFor(String idOrName) {
    final trimmed = idOrName.trim();
    if (trimmed.isEmpty) return null;
    return _voById[trimmed] ??
        _voByExactName[trimmed] ??
        _voByLowerName[trimmed.toLowerCase()];
  }

  /// Recherche un type SDL partagé (`input`, `type`, `interface`) par nom.
  JsonNode? sharedSchemaTypeFor(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    return _sharedByExactName[trimmed] ??
        _sharedByLowerName[trimmed.toLowerCase()];
  }
}

/// Constructeur d'arbres de schémas compatibles `SuperTreeView` avec dépliage
/// récursif des contrats, Value Objects composites et types SDL partagés.
abstract final class SchemaTreeBuilder {
  /// Profondeur maximale par défaut de dépliage des sous-objets imbriqués.
  static const int defaultMaxExpansionDepth = 8;

  /// Construit les lignes d'arbre pour un [BusinessObjectSpec] (colonne Modèle
  /// Domaine) et remplit [byNodePath] avec les [SchemaTreeItem] correspondants.
  static List<Map<String, Object?>> buildBusinessObjectRows({
    required BusinessObjectSpec object,
    required SchemaTypeIndex typeIndex,
    required Map<String, SchemaTreeItem> byNodePath,
    String? rootCanonicalKey,
    String query = '',
    int maxExpansionDepth = defaultMaxExpansionDepth,
  }) {
    byNodePath.clear();
    final normQuery = query.trim().toLowerCase();
    final initialVisited = <String>{
      if (rootCanonicalKey != null && rootCanonicalKey.isNotEmpty)
        rootCanonicalKey,
    };

    bool matches(SchemaTreeItem item) {
      if (normQuery.isEmpty) return true;
      return item.name.toLowerCase().contains(normQuery) ||
          item.fieldPath.toLowerCase().contains(normQuery) ||
          item.rawType.toLowerCase().contains(normQuery) ||
          item.displayType.toLowerCase().contains(normQuery) ||
          item.description.toLowerCase().contains(normQuery);
    }

    final rows = <Map<String, Object?>>[];
    var ri = 0;
    for (final attr in object.attributes) {
      final row = _buildAttributeRow(
        attr: attr,
        nodePath: 'nodes[$ri]',
        fieldPrefix: '',
        typeIndex: typeIndex,
        byNodePath: byNodePath,
        visitedKeys: initialVisited,
        depth: 0,
        maxExpansionDepth: maxExpansionDepth,
        isExpandedMember: false,
        ancestorMatched: false,
        matchesItem: matches,
      );
      if (row != null) {
        rows.add(row);
        ri++;
      }
    }
    return rows;
  }

  /// Construit les lignes d'arbre pour des sections DSL YAML ([JsonNode])
  /// (Request / Responses) et remplit [byNodePath].
  static List<Map<String, Object?>> buildDslSectionRows({
    required List<JsonNode> sections,
    required SchemaTypeIndex typeIndex,
    required Map<String, SchemaTreeItem> byNodePath,
    String query = '',
    bool Function(SchemaTreeItem item)? extraMatcher,
    int maxExpansionDepth = defaultMaxExpansionDepth,
  }) {
    byNodePath.clear();
    final normQuery = query.trim().toLowerCase();

    bool matches(SchemaTreeItem item) {
      if (normQuery.isEmpty) return true;
      if (item.name.toLowerCase().contains(normQuery) ||
          item.fieldPath.toLowerCase().contains(normQuery) ||
          item.rawType.toLowerCase().contains(normQuery) ||
          item.displayType.toLowerCase().contains(normQuery) ||
          item.description.toLowerCase().contains(normQuery)) {
        return true;
      }
      return extraMatcher?.call(item) ?? false;
    }

    Map<String, Object?>? buildDslRow(
      JsonNode node,
      String nodePath, {
      required bool ancestorMatched,
    }) {
      List<BusinessAttribute> expandedAttrs = const <BusinessAttribute>[];
      List<JsonNode> expandedSharedChildren = const <JsonNode>[];
      var expandedVisited = const <String>{};

      if (node.children.isEmpty &&
          SchemaTypeIndex.isExternalReferenceType(node.type)) {
        final contract = typeIndex.contractFor(node.type);
        if (contract != null && contract.object.attributes.isNotEmpty) {
          expandedAttrs = contract.object.attributes;
          expandedVisited = <String>{contract.canonicalKey};
        } else {
          final vo = typeIndex.valueObjectFor(node.type);
          if (vo != null && vo.isComposite && vo.fields.isNotEmpty) {
            expandedAttrs = vo.fields;
            expandedVisited = <String>{'vo:${vo.id}'};
          } else {
            final shared = typeIndex.sharedSchemaTypeFor(node.type);
            if (shared != null && shared.children.isNotEmpty) {
              expandedSharedChildren = shared.children;
              expandedVisited = <String>{'sdl:${shared.name.toLowerCase()}'};
            }
          }
        }
      }

      final req = node.properties['required'] == true;
      final nul = node.properties['nullable'] == true;
      final arr = node.properties['array'] == true;
      final rawChildrenCount = node.children.isNotEmpty
          ? node.children.length
          : (expandedAttrs.isNotEmpty
                ? expandedAttrs.length
                : expandedSharedChildren.length);

      final preliminary = SchemaTreeItem(
        dslNode: node,
        fieldPath: node.path,
        name: node.name,
        rawType: node.type,
        displayType: '${node.type}${arr ? '[]' : ''}${nul ? '?' : ''}',
        required: req,
        nullable: nul,
        isArray: arr,
        isRef: SchemaTypeIndex.isExternalReferenceType(node.type),
        hasChildren: rawChildrenCount > 0,
        childCount: rawChildrenCount,
      );
      final selfMatches = ancestorMatched || matches(preliminary);

      final childRows = <Map<String, Object?>>[];
      var ci = 0;
      if (node.children.isNotEmpty) {
        for (final child in node.children) {
          final childRow = buildDslRow(
            child,
            '$nodePath.children[$ci]',
            ancestorMatched: selfMatches,
          );
          if (childRow != null) {
            childRows.add(childRow);
            ci++;
          }
        }
      } else if (expandedAttrs.isNotEmpty) {
        for (final attr in expandedAttrs) {
          final childRow = _buildAttributeRow(
            attr: attr,
            nodePath: '$nodePath.children[$ci]',
            fieldPrefix: node.path,
            typeIndex: typeIndex,
            byNodePath: byNodePath,
            visitedKeys: expandedVisited,
            depth: 1,
            maxExpansionDepth: maxExpansionDepth,
            isExpandedMember: true,
            ancestorMatched: selfMatches,
            matchesItem: matches,
          );
          if (childRow != null) {
            childRows.add(childRow);
            ci++;
          }
        }
      } else if (expandedSharedChildren.isNotEmpty) {
        for (final childNode in expandedSharedChildren) {
          final childRow = _buildSharedDslMemberRow(
            node: childNode,
            nodePath: '$nodePath.children[$ci]',
            fieldPrefix: node.path,
            typeIndex: typeIndex,
            byNodePath: byNodePath,
            visitedKeys: expandedVisited,
            depth: 1,
            maxExpansionDepth: maxExpansionDepth,
            ancestorMatched: selfMatches,
            matchesItem: matches,
          );
          if (childRow != null) {
            childRows.add(childRow);
            ci++;
          }
        }
      }

      if (!selfMatches && childRows.isEmpty) return null;
      byNodePath[nodePath] = preliminary;
      return {
        'name': node.name,
        'type': node.type,
        'children': childRows,
      };
    }

    final rows = <Map<String, Object?>>[];
    var ri = 0;
    for (final section in sections) {
      final row = buildDslRow(section, 'nodes[$ri]', ancestorMatched: false);
      if (row != null) {
        rows.add(row);
        ri++;
      }
    }
    return rows;
  }

  static Map<String, Object?>? _buildAttributeRow({
    required BusinessAttribute attr,
    required String nodePath,
    required String fieldPrefix,
    required SchemaTypeIndex typeIndex,
    required Map<String, SchemaTreeItem> byNodePath,
    required Set<String> visitedKeys,
    required int depth,
    required int maxExpansionDepth,
    required bool isExpandedMember,
    required bool ancestorMatched,
    required bool Function(SchemaTreeItem item) matchesItem,
  }) {
    final fieldPath = fieldPrefix.isEmpty
        ? attr.name
        : '$fieldPrefix.${attr.name}';
    ResolvedContractModel? targetContract;
    ValueObjectSpec? targetVo;
    JsonNode? targetShared;
    late final String rawType;
    var isRef = false;

    switch (attr.type) {
      case BusinessAttributeType.reference:
        targetContract = typeIndex.contractFor(attr.referenceObjectId);
        if (targetContract == null) {
          targetVo = typeIndex.valueObjectFor(attr.referenceObjectId);
        }
        if (targetContract == null && targetVo == null) {
          targetShared = typeIndex.sharedSchemaTypeFor(attr.referenceObjectId);
        }
        rawType =
            targetContract?.technicalName ??
            targetVo?.technicalName ??
            targetShared?.name ??
            (attr.referenceObjectId.trim().isNotEmpty
                ? attr.referenceObjectId.trim()
                : 'ref');
        isRef = true;
      case BusinessAttributeType.valueObject:
        targetVo = typeIndex.valueObjectFor(attr.valueObjectId);
        rawType =
            targetVo?.technicalName ??
            (attr.valueObjectId.trim().isNotEmpty
                ? attr.valueObjectId.trim()
                : 'vo');
        isRef = true;
      case BusinessAttributeType.object:
        rawType = 'object';
      case BusinessAttributeType.enumeration:
        rawType = 'enum';
      case BusinessAttributeType.string:
      case BusinessAttributeType.integer:
      case BusinessAttributeType.number:
      case BusinessAttributeType.boolean:
      case BusinessAttributeType.date:
      case BusinessAttributeType.datetime:
      case BusinessAttributeType.uuid:
      case BusinessAttributeType.email:
      case BusinessAttributeType.url:
      case BusinessAttributeType.json:
        rawType = attr.type.dslKeyword;
    }

    final displayType =
        '$rawType${attr.isArray ? '[]' : ''}${attr.nullable ? '?' : ''}';
    final effectiveDescription = attr.description.trim().isNotEmpty
        ? attr.description.trim()
        : (targetVo != null && targetVo.description.trim().isNotEmpty
              ? targetVo.description.trim()
              : '');

    var isRecursiveRef = false;
    var isDepthCapped = false;
    String? recursiveTargetName;
    List<BusinessAttribute> nestedAttrs = const <BusinessAttribute>[];
    List<JsonNode> nestedSharedChildren = const <JsonNode>[];
    var nextVisited = visitedKeys;

    if (targetContract != null && targetContract.object.attributes.isNotEmpty) {
      if (visitedKeys.contains(targetContract.canonicalKey)) {
        isRecursiveRef = true;
        recursiveTargetName = targetContract.technicalName;
      } else if (depth >= maxExpansionDepth) {
        isDepthCapped = true;
        recursiveTargetName = targetContract.technicalName;
      } else {
        nestedAttrs = targetContract.object.attributes;
        nextVisited = <String>{...visitedKeys, targetContract.canonicalKey};
      }
    } else if (targetVo != null &&
        targetVo.isComposite &&
        targetVo.fields.isNotEmpty) {
      final voKey = 'vo:${targetVo.id}';
      if (visitedKeys.contains(voKey)) {
        isRecursiveRef = true;
        recursiveTargetName = targetVo.technicalName;
      } else if (depth >= maxExpansionDepth) {
        isDepthCapped = true;
        recursiveTargetName = targetVo.technicalName;
      } else {
        nestedAttrs = targetVo.fields;
        nextVisited = <String>{...visitedKeys, voKey};
      }
    } else if (targetShared != null && targetShared.children.isNotEmpty) {
      final sdlKey = 'sdl:${targetShared.name.toLowerCase()}';
      if (visitedKeys.contains(sdlKey)) {
        isRecursiveRef = true;
        recursiveTargetName = targetShared.name;
      } else if (depth >= maxExpansionDepth) {
        isDepthCapped = true;
        recursiveTargetName = targetShared.name;
      } else {
        nestedSharedChildren = targetShared.children;
        nextVisited = <String>{...visitedKeys, sdlKey};
      }
    } else if (attr.children.isNotEmpty) {
      if (depth >= maxExpansionDepth) {
        isDepthCapped = true;
      } else {
        nestedAttrs = attr.children;
      }
    }

    final totalChildren = nestedAttrs.isNotEmpty
        ? nestedAttrs.length
        : nestedSharedChildren.length;

    final preliminary = SchemaTreeItem(
      fieldPath: fieldPath,
      name: attr.name,
      rawType: rawType,
      displayType: displayType,
      isExpandedMember: isExpandedMember,
      isRecursiveRef: isRecursiveRef,
      isDepthCapped: isDepthCapped,
      recursiveTargetName: recursiveTargetName,
      required: attr.required,
      nullable: attr.nullable,
      isArray: attr.isArray,
      isRef: isRef,
      hasChildren: totalChildren > 0,
      childCount: totalChildren,
      description: effectiveDescription,
      defaultValue: attr.defaultValue,
      enumValues: attr.enumValues,
      constraints: attr.constraints,
    );
    final selfMatches = ancestorMatched || matchesItem(preliminary);

    final childRows = <Map<String, Object?>>[];
    var ci = 0;
    if (nestedAttrs.isNotEmpty) {
      for (final childAttr in nestedAttrs) {
        final row = _buildAttributeRow(
          attr: childAttr,
          nodePath: '$nodePath.children[$ci]',
          fieldPrefix: fieldPath,
          typeIndex: typeIndex,
          byNodePath: byNodePath,
          visitedKeys: nextVisited,
          depth: depth + 1,
          maxExpansionDepth: maxExpansionDepth,
          isExpandedMember: true,
          ancestorMatched: selfMatches,
          matchesItem: matchesItem,
        );
        if (row != null) {
          childRows.add(row);
          ci++;
        }
      }
    } else if (nestedSharedChildren.isNotEmpty) {
      for (final childNode in nestedSharedChildren) {
        final row = _buildSharedDslMemberRow(
          node: childNode,
          nodePath: '$nodePath.children[$ci]',
          fieldPrefix: fieldPath,
          typeIndex: typeIndex,
          byNodePath: byNodePath,
          visitedKeys: nextVisited,
          depth: depth + 1,
          maxExpansionDepth: maxExpansionDepth,
          ancestorMatched: selfMatches,
          matchesItem: matchesItem,
        );
        if (row != null) {
          childRows.add(row);
          ci++;
        }
      }
    }

    if (!selfMatches && childRows.isEmpty) return null;
    byNodePath[nodePath] = preliminary;
    return {
      'name': attr.name,
      'type': rawType,
      'children': childRows,
    };
  }

  static Map<String, Object?>? _buildSharedDslMemberRow({
    required JsonNode node,
    required String nodePath,
    required String fieldPrefix,
    required SchemaTypeIndex typeIndex,
    required Map<String, SchemaTreeItem> byNodePath,
    required Set<String> visitedKeys,
    required int depth,
    required int maxExpansionDepth,
    required bool ancestorMatched,
    required bool Function(SchemaTreeItem item) matchesItem,
  }) {
    final fieldPath = fieldPrefix.isEmpty
        ? node.name
        : '$fieldPrefix.${node.name}';
    final req = node.properties['required'] == true;
    final nul = node.properties['nullable'] == true;
    final arr = node.properties['array'] == true;
    final isRef = SchemaTypeIndex.isExternalReferenceType(node.type);
    final displayType = '${node.type}${arr ? '[]' : ''}${nul ? '?' : ''}';

    var isRecursiveRef = false;
    var isDepthCapped = false;
    String? recursiveTargetName;
    List<BusinessAttribute> nestedAttrs = const <BusinessAttribute>[];
    List<JsonNode> nestedDslChildren = const <JsonNode>[];
    var nextVisited = visitedKeys;

    if (node.children.isNotEmpty) {
      if (depth >= maxExpansionDepth) {
        isDepthCapped = true;
      } else {
        nestedDslChildren = node.children;
      }
    } else if (isRef) {
      final contract = typeIndex.contractFor(node.type);
      if (contract != null && contract.object.attributes.isNotEmpty) {
        if (visitedKeys.contains(contract.canonicalKey)) {
          isRecursiveRef = true;
          recursiveTargetName = contract.technicalName;
        } else if (depth >= maxExpansionDepth) {
          isDepthCapped = true;
          recursiveTargetName = contract.technicalName;
        } else {
          nestedAttrs = contract.object.attributes;
          nextVisited = <String>{...visitedKeys, contract.canonicalKey};
        }
      } else {
        final vo = typeIndex.valueObjectFor(node.type);
        if (vo != null && vo.isComposite && vo.fields.isNotEmpty) {
          final voKey = 'vo:${vo.id}';
          if (visitedKeys.contains(voKey)) {
            isRecursiveRef = true;
            recursiveTargetName = vo.technicalName;
          } else if (depth >= maxExpansionDepth) {
            isDepthCapped = true;
            recursiveTargetName = vo.technicalName;
          } else {
            nestedAttrs = vo.fields;
            nextVisited = <String>{...visitedKeys, voKey};
          }
        } else {
          final shared = typeIndex.sharedSchemaTypeFor(node.type);
          if (shared != null && shared.children.isNotEmpty) {
            final sdlKey = 'sdl:${shared.name.toLowerCase()}';
            if (visitedKeys.contains(sdlKey)) {
              isRecursiveRef = true;
              recursiveTargetName = shared.name;
            } else if (depth >= maxExpansionDepth) {
              isDepthCapped = true;
              recursiveTargetName = shared.name;
            } else {
              nestedDslChildren = shared.children;
              nextVisited = <String>{...visitedKeys, sdlKey};
            }
          }
        }
      }
    }

    final rawDefault = node.properties['default'];
    final rawEnum = node.properties['enum'];
    final enumValues = rawEnum is List
        ? [for (final item in rawEnum) '$item']
        : const <String>[];
    final totalChildren = nestedAttrs.isNotEmpty
        ? nestedAttrs.length
        : nestedDslChildren.length;

    final preliminary = SchemaTreeItem(
      fieldPath: fieldPath,
      name: node.name,
      rawType: node.type,
      displayType: displayType,
      isExpandedMember: true,
      isRecursiveRef: isRecursiveRef,
      isDepthCapped: isDepthCapped,
      recursiveTargetName: recursiveTargetName,
      required: req,
      nullable: nul,
      isArray: arr,
      isRef: isRef,
      hasChildren: totalChildren > 0,
      childCount: totalChildren,
      defaultValue: rawDefault == null ? null : '$rawDefault',
      enumValues: enumValues,
    );
    final selfMatches = ancestorMatched || matchesItem(preliminary);

    final childRows = <Map<String, Object?>>[];
    var ci = 0;
    if (nestedAttrs.isNotEmpty) {
      for (final attr in nestedAttrs) {
        final row = _buildAttributeRow(
          attr: attr,
          nodePath: '$nodePath.children[$ci]',
          fieldPrefix: fieldPath,
          typeIndex: typeIndex,
          byNodePath: byNodePath,
          visitedKeys: nextVisited,
          depth: depth + 1,
          maxExpansionDepth: maxExpansionDepth,
          isExpandedMember: true,
          ancestorMatched: selfMatches,
          matchesItem: matchesItem,
        );
        if (row != null) {
          childRows.add(row);
          ci++;
        }
      }
    } else if (nestedDslChildren.isNotEmpty) {
      for (final child in nestedDslChildren) {
        final row = _buildSharedDslMemberRow(
          node: child,
          nodePath: '$nodePath.children[$ci]',
          fieldPrefix: fieldPath,
          typeIndex: typeIndex,
          byNodePath: byNodePath,
          visitedKeys: nextVisited,
          depth: depth + 1,
          maxExpansionDepth: maxExpansionDepth,
          ancestorMatched: selfMatches,
          matchesItem: matchesItem,
        );
        if (row != null) {
          childRows.add(row);
          ci++;
        }
      }
    }

    if (!selfMatches && childRows.isEmpty) return null;
    byNodePath[nodePath] = preliminary;
    return {
      'name': node.name,
      'type': node.type,
      'children': childRows,
    };
  }
}
