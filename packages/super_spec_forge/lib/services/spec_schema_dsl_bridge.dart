/// Pont bidirectionnel entre [BusinessObjectSpec], le DSL YAML « JSON Schemas Light »
/// ([Yaml2JsonSchemasParser]) et l'arbre `nodes` affiché dans `SuperTreeView` ([SpecSchemaDslBridge]).
library;

import 'package:shortid/shortid.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/business_object_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/value_object_spec.dart';
import 'exporters/spec_super_designer_exporter.dart';

/// Convertit les objets métiers structurés vers/depuis `Yaml2JsonSchemasParser` et `SuperTreeView`.
abstract final class SpecSchemaDslBridge {
  /// Génère la source YAML « JSON Schemas Light » à partir des objets métiers du projet.
  static String toYamlLight(
    SpecForgeProject project, {
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) => SpecSuperDesignerExporter.toYamlLightSchema(
    project,
    valueObjects: valueObjects,
  );

  /// Génère la source YAML « JSON Schemas Light » d'un unique [object] en résolvant
  /// ses références via [contextProject].
  static String toSingleObjectYamlLight(
    SpecForgeProject contextProject,
    BusinessObjectSpec object, {
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) => SpecSuperDesignerExporter.toSingleObjectYamlLightSchema(
    contextProject,
    object,
    valueObjects: valueObjects,
  );

  /// Parse [project.businessObjects] via [Yaml2JsonSchemasParser] et retourne
  /// la liste hiérarchique de cartes JSON prêtes pour le `SuperTreeView` (`nodes`).
  static List<Map<String, Object?>> buildTreeNodes(
    SpecForgeProject project, {
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) {
    if (project.businessObjects.isEmpty) {
      return const <Map<String, Object?>>[];
    }
    final yaml = toYamlLight(project, valueObjects: valueObjects);
    final voTypeNames = <String>{
      for (final vo in valueObjects) vo.technicalName,
    };
    final parsedNodes = Yaml2JsonSchemasParser(
      externalTypes: voTypeNames,
    ).parse(yaml);
    final objectsByTech = <String, BusinessObjectSpec>{
      for (final obj in project.businessObjects) obj.technicalName: obj,
    };
    final objectsById = <String, BusinessObjectSpec>{
      for (final obj in project.businessObjects) obj.id: obj,
    };

    return [
      for (final root in parsedNodes)
        _enrichRootNode(
          root,
          objectsByTech[root.name],
          project: project,
          objectsById: objectsById,
          objectsByTech: objectsByTech,
          valueObjects: valueObjects,
        ),
    ];
  }

  /// Convertit une source YAML « JSON Schemas Light » éditée manuellement en
  /// liste de [BusinessObjectSpec], en conservant les métadonnées des objets
  /// [existing] (IDs, descriptions, relations, `estimatedMaxRows`, cycles de vie).
  static List<BusinessObjectSpec> fromYamlLight(
    String yaml, {
    List<BusinessObjectSpec> existing = const <BusinessObjectSpec>[],
    Set<String> externalTypes = const <String>{},
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) {
    final effectiveExternalTypes = <String>{
      ...externalTypes,
      for (final vo in valueObjects) vo.technicalName,
    };
    final parsedNodes = Yaml2JsonSchemasParser(
      externalTypes: effectiveExternalTypes,
    ).parse(yaml);
    final existingByTech = <String, BusinessObjectSpec>{
      for (final obj in existing) obj.technicalName.toLowerCase(): obj,
    };
    final existingByName = <String, BusinessObjectSpec>{
      for (final obj in existing) obj.name.toLowerCase(): obj,
    };
    final knownTypeNames = {
      ...effectiveExternalTypes,
      for (final node in parsedNodes)
        if (node.type != Yaml2JsonSchemasParser.endpointType) node.name,
    };

    final result = <BusinessObjectSpec>[];
    for (final root in parsedNodes) {
      if (root.type == Yaml2JsonSchemasParser.endpointType) continue;
      final prev =
          existingByTech[root.name.toLowerCase()] ??
          existingByName[root.name.toLowerCase()];
      final prevAttrsByName = <String, BusinessAttribute>{
        if (prev != null)
          for (final a in prev.attributes) a.name: a,
      };
      final prevRelsByName = <String, BusinessRelation>{
        if (prev != null)
          for (final r in prev.relations) r.name: r,
      };
      final attrs = <BusinessAttribute>[];
      final rels = <BusinessRelation>[];
      for (final child in root.children) {
        if (child.type == Yaml2JsonSchemasParser.whenType) continue;
        final prevRel = prevRelsByName[child.name];
        if (prevRel != null && knownTypeNames.contains(child.type)) {
          final isList = child.properties['array'] == true;
          final targetPrev =
              existingByTech[child.type.toLowerCase()] ??
              existingByName[child.type.toLowerCase()];
          rels.add(
            prevRel.copyWith(
              targetObjectId: targetPrev?.id ??
                  'obj_${_sanitizeId(child.type).toLowerCase()}',
              cardinality: isList
                  ? BusinessRelationCardinality.oneToMany
                  : BusinessRelationCardinality.oneToOne,
              required: child.properties['required'] == true,
            ),
          );
          continue;
        }
        attrs.add(
          _nodeToAttribute(
            child,
            prev: prevAttrsByName[child.name],
            knownTypeNames: knownTypeNames,
            existingObjects: existing,
            valueObjects: valueObjects,
          ),
        );
      }

      final obj = BusinessObjectSpec(
        id: prev?.id ?? 'obj_${_sanitizeId(root.name).toLowerCase()}',
        name: prev?.name ?? root.name,
        technicalName: root.name,
        repositoryAlias: prev?.repositoryAlias,
        extendsObjectId: prev?.extendsObjectId,
        description: prev?.description ?? '',
        aggregateRoot: prev?.aggregateRoot ?? true,
        valueObject: prev?.valueObject ?? false,
        attributes: attrs,
        relations: rels,
        lifecycleStates: prev?.lifecycleStates ?? const [],
        lifecycleTransitions: prev?.lifecycleTransitions ?? const [],
      );
      obj.validate();
      result.add(obj);
    }
    return result;
  }

  /// Parse et applique une source YAML « JSON Schemas Light » sur un unique modèle
  /// de domaine [current], en résolvant les références vers [referenceTargets]
  /// (`entryId -> technicalName`) et les Value Objects [valueObjects].
  ///
  /// Lorsque [inheritedAttributes] est fourni (attributs hérités d'un parent via
  /// `extends`), les champs strictement identiques à un attribut hérité qui
  /// n'étaient pas déjà propres à [current] ne sont pas recopiés en dur sur
  /// l'enfant.
  static BusinessObjectSpec applySingleObjectYamlSource(
    String yaml, {
    required BusinessObjectSpec current,
    required Map<String, String> referenceTargets,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
    List<BusinessAttribute> inheritedAttributes = const <BusinessAttribute>[],
  }) {
    final externalTypes = <String>{
      ...referenceTargets.values,
      for (final vo in valueObjects) vo.technicalName,
    };
    final parsedNodes = Yaml2JsonSchemasParser(
      externalTypes: externalTypes,
    ).parse(yaml);
    final objectNodes = [
      for (final node in parsedNodes)
        if (node.type != Yaml2JsonSchemasParser.endpointType) node,
    ];
    if (objectNodes.isEmpty) {
      throw FormatException(
        'Le schéma YAML doit contenir la définition « ${current.technicalName} ».',
      );
    }
    if (objectNodes.length > 1) {
      throw FormatException(
        'Ce schéma ne doit décrire qu’un seul modèle (${current.technicalName}).',
      );
    }
    final rootName = objectNodes.single.name;
    if (rootName != current.technicalName) {
      throw FormatException(
        'Le nom racine « $rootName » doit rester « ${current.technicalName} » '
        '(renommez l’entrée depuis la liste du domaine).',
      );
    }
    final stubs = <BusinessObjectSpec>[
      for (final MapEntry(key: id, value: techName)
          in referenceTargets.entries)
        BusinessObjectSpec(
          id: id,
          name: techName,
          technicalName: techName,
        ),
    ];
    final currentWithInherited = inheritedAttributes.isEmpty
        ? current
        : current.copyWith(
            attributes: <BusinessAttribute>[
              for (final attr in inheritedAttributes)
                if (!current.attributes.any(
                  (own) => own.name.toLowerCase() == attr.name.toLowerCase(),
                ))
                  attr,
              ...current.attributes,
            ],
          );
    final parsed = fromYamlLight(
      yaml,
      existing: <BusinessObjectSpec>[currentWithInherited, ...stubs],
      externalTypes: externalTypes,
      valueObjects: valueObjects,
    );
    var nextAttributes = parsed.single.attributes;
    if (inheritedAttributes.isNotEmpty) {
      final ownNames = <String>{
        for (final a in current.attributes) a.name.toLowerCase(),
      };
      final inheritedByName = <String, BusinessAttribute>{
        for (final a in inheritedAttributes) a.name.toLowerCase(): a,
      };
      nextAttributes = [
        for (final attr in nextAttributes)
          if (ownNames.contains(attr.name.toLowerCase()) ||
              !_sameAttributeSignature(
                attr,
                inheritedByName[attr.name.toLowerCase()],
              ))
            attr,
      ];
    }
    final updated = current.copyWith(attributes: nextAttributes);
    updated.validate();
    return updated;
  }

  static bool _sameAttributeSignature(
    BusinessAttribute a,
    BusinessAttribute? b,
  ) {
    if (b == null) return false;
    if (a.name.toLowerCase() != b.name.toLowerCase() ||
        a.type != b.type ||
        a.required != b.required ||
        a.nullable != b.nullable ||
        a.isArray != b.isArray ||
        a.referenceObjectId.toLowerCase() != b.referenceObjectId.toLowerCase() ||
        a.valueObjectId.toLowerCase() != b.valueObjectId.toLowerCase() ||
        a.enumValues.length != b.enumValues.length ||
        a.children.length != b.children.length) {
      return false;
    }
    for (var i = 0; i < a.enumValues.length; i++) {
      if (a.enumValues[i] != b.enumValues[i]) return false;
    }
    for (var i = 0; i < a.children.length; i++) {
      if (!_sameAttributeSignature(a.children[i], b.children[i])) return false;
    }
    return true;
  }

  static Map<String, Object?> _enrichRootNode(
    JsonNode root,
    BusinessObjectSpec? obj, {
    required SpecForgeProject project,
    required Map<String, BusinessObjectSpec> objectsById,
    required Map<String, BusinessObjectSpec> objectsByTech,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) {
    final base = root.toJson();
    final effectiveAttrs = obj != null
        ? SpecSuperDesignerExporter.resolveEffectiveAttributes(project, obj)
        : const <BusinessAttribute>[];
    final effectiveRels = obj != null
        ? SpecSuperDesignerExporter.resolveEffectiveRelations(
            project,
            obj,
            excludedAttributeNames: {for (final a in effectiveAttrs) a.name},
          )
        : const <BusinessRelation>[];
    final ownAttrNames = <String>{
      if (obj != null)
        for (final a in obj.attributes) a.name.toLowerCase(),
    };
    final attrByName = <String, BusinessAttribute>{
      for (final a in effectiveAttrs) a.name: a,
    };
    final relByName = <String, BusinessRelation>{
      for (final r in effectiveRels) r.name: r,
    };
    final totalEffectiveCount = effectiveAttrs.fold<int>(
      0,
      (sum, attr) => sum + attr.totalAttributeCount,
    );

    base['objectId'] = obj?.id ?? '';
    base['isRootObject'] = true;
    base['displayName'] =
        obj != null ? '${obj.name} (${obj.technicalName})' : root.name;
    base['businessName'] = obj?.name ?? root.name;
    base['totalAttributes'] = obj != null
        ? totalEffectiveCount
        : root.children.length;
    base['maxAttributes'] = BusinessObjectSpec.maxAttributesPerObject;
    base['displayType'] = obj != null
        ? '$totalEffectiveCount/${BusinessObjectSpec.maxAttributesPerObject} attr.'
        : 'Objet';
    base['businessType'] = obj != null
        ? '$totalEffectiveCount champ${totalEffectiveCount > 1 ? 's' : ''}'
        : 'Objet';
    base['attributePath'] = const <String>[];
    base['children'] = [
      for (var i = 0; i < root.children.length; i++)
        _enrichChildNode(
          root.children[i],
          objectId: obj?.id ?? '',
          attr: attrByName[root.children[i].name],
          rel: relByName[root.children[i].name],
          pathIds: const <String>[],
          isInherited:
              attrByName.containsKey(root.children[i].name) &&
              !ownAttrNames.contains(root.children[i].name.toLowerCase()),
          objectsById: objectsById,
          objectsByTech: objectsByTech,
          valueObjects: valueObjects,
        ),
    ];
    base['typeIcon'] = 'container';
    return base;
  }

  static Map<String, Object?> _enrichChildNode(
    JsonNode node, {
    required String objectId,
    required BusinessAttribute? attr,
    required BusinessRelation? rel,
    required List<String> pathIds,
    bool isInherited = false,
    required Map<String, BusinessObjectSpec> objectsById,
    required Map<String, BusinessObjectSpec> objectsByTech,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) {
    final map = node.toJson();
    final nextPath = (!isInherited && attr != null)
        ? [...pathIds, attr.id]
        : const <String>[];
    final childByName = <String, BusinessAttribute>{
      if (attr != null)
        for (final c in attr.children) c.name: c,
    };

    final isArray =
        (attr?.isArray ?? false) || (node.properties['array'] == true);
    final isRequired =
        (attr?.required ?? false) || (node.properties['required'] == true);
    final isNullable =
        (attr?.nullable ?? false) || (node.properties['nullable'] == true);

    ValueObjectSpec? matchedVo;
    if (attr?.type == BusinessAttributeType.valueObject) {
      final key = attr!.valueObjectId.trim();
      for (final vo in valueObjects) {
        if (vo.id == key || vo.technicalName.toLowerCase() == key.toLowerCase()) {
          matchedVo = vo;
          break;
        }
      }
    }

    final typeLabel = StringBuffer();
    if (rel != null) {
      typeLabel.write('Relation (${rel.cardinality.symbol}) → ${node.type}');
    } else if (attr?.type == BusinessAttributeType.valueObject) {
      final voName = matchedVo?.technicalName ??
          (attr!.valueObjectId.isNotEmpty ? attr.valueObjectId : node.type);
      typeLabel.write('VO · $voName');
      if (isArray) typeLabel.write('[]');
    } else if (attr?.type == BusinessAttributeType.object ||
        node.type == Yaml2JsonSchemasParser.objectType) {
      typeLabel.write(isArray ? 'Sous-objets[]' : 'Sous-objet');
    } else {
      typeLabel.write(node.type);
      if (isArray) typeLabel.write('[]');
    }
    if (isRequired) typeLabel.write('!');
    if (isNullable) typeLabel.write('?');
    if (isArray && attr?.estimatedMaxRows != null) {
      typeLabel.write(' · max ${attr!.estimatedMaxRows} lignes');
    }
    if (attr != null && attr.enumValues.isNotEmpty) {
      typeLabel.write(' (${attr.enumValues.join(', ')})');
    }
    if (attr != null && attr.schemaConstraints.isNotEmpty) {
      final summary = attr.schemaConstraints.formatSummary();
      if (summary.isNotEmpty) {
        typeLabel.write(' [$summary]');
      }
    }

    if (isInherited) {
      typeLabel.write(' · hérité');
    }

    final businessTypeLabel = _formatBusinessNodeType(
      node: node,
      attr: attr,
      rel: rel,
      isArray: isArray,
      objectsById: objectsById,
      objectsByTech: objectsByTech,
      matchedVo: matchedVo,
    );
    final rawTitle = attr?.schemaConstraints.title?.trim() ?? '';
    final businessName = rawTitle.isNotEmpty ? rawTitle : node.name;

    map['objectId'] = objectId;
    map['attributeId'] = attr?.id ?? '';
    map['relationId'] = rel?.id ?? '';
    map['attrType'] = attr?.type.name ?? '';
    map['isValueObject'] = attr?.type == BusinessAttributeType.valueObject;
    map['valueObjectId'] = matchedVo?.id ?? attr?.valueObjectId ?? '';
    map['hasConstraints'] = attr?.schemaConstraints.isNotEmpty ?? false;
    map['isRootObject'] = false;
    map['isInherited'] = isInherited;
    map['isArray'] = isArray;
    map['isRequired'] = isRequired;
    map['isNullable'] = isNullable;
    map['estimatedMaxRows'] = attr?.estimatedMaxRows;
    map['attributePath'] = nextPath;
    map['displayName'] = node.name;
    map['businessName'] = businessName;
    map['displayType'] = typeLabel.toString();
    map['businessType'] = isInherited
        ? '$businessTypeLabel · hérité'
        : businessTypeLabel;

    if (node.children.isNotEmpty) {
      map['typeIcon'] = 'container';
      map['children'] = [
        for (final child in node.children)
          _enrichChildNode(
            child,
            objectId: objectId,
            attr: childByName[child.name],
            rel: null,
            pathIds: nextPath,
            isInherited: isInherited,
            objectsById: objectsById,
            objectsByTech: objectsByTech,
            valueObjects: valueObjects,
          ),
      ];
    } else {
      map['typeIcon'] = attr?.type == BusinessAttributeType.object
          ? 'container'
          : 'value';
    }
    return map;
  }

  /// Construit le libellé métier simple affiché dans `SuperTreeView` hors mode technique.
  static String _formatBusinessNodeType({
    required JsonNode node,
    required BusinessAttribute? attr,
    required BusinessRelation? rel,
    required bool isArray,
    required Map<String, BusinessObjectSpec> objectsById,
    required Map<String, BusinessObjectSpec> objectsByTech,
    required ValueObjectSpec? matchedVo,
  }) {
    if (rel != null) {
      final target =
          objectsById[rel.targetObjectId] ?? objectsByTech[node.type];
      final targetName = target?.name ?? node.type;
      final prefix = switch (rel.cardinality) {
        BusinessRelationCardinality.oneToOne => 'Lien',
        BusinessRelationCardinality.oneToMany => 'Liste',
        BusinessRelationCardinality.manyToMany => 'Liens',
      };
      return '$prefix → $targetName';
    }
    if (attr?.type == BusinessAttributeType.reference) {
      final target =
          objectsById[attr!.referenceObjectId] ?? objectsByTech[node.type];
      final targetName = target?.name ?? node.type;
      return isArray ? 'Liste → $targetName' : 'Référence → $targetName';
    }
    if (attr?.type == BusinessAttributeType.valueObject) {
      final voLabel =
          (matchedVo != null && matchedVo.name.trim().isNotEmpty)
              ? matchedVo.name.trim()
              : BusinessAttributeType.valueObject.label;
      return isArray ? 'Liste · $voLabel' : voLabel;
    }
    if (attr?.type == BusinessAttributeType.object ||
        node.type == Yaml2JsonSchemasParser.objectType) {
      return isArray ? 'Liste de sous-objets' : 'Sous-objet';
    }
    final resolvedType = attr?.type ?? BusinessAttributeType.fromJson(node.type);
    return isArray ? 'Liste · ${resolvedType.label}' : resolvedType.label;
  }

  static BusinessAttribute _nodeToAttribute(
    JsonNode node, {
    required BusinessAttribute? prev,
    required Set<String> knownTypeNames,
    required List<BusinessObjectSpec> existingObjects,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) {
    final isArray = node.properties['array'] == true;
    final isRequired = node.properties['required'] == true;
    final isNullable = node.properties['nullable'] == true;
    final rawDefault = node.properties['default']?.toString();
    final rawEnum = node.properties['enum'];
    final enumValues = rawEnum is List
        ? [for (final v in rawEnum) '$v']
        : const <String>[];

    final prevChildren = <String, BusinessAttribute>{
      if (prev != null)
        for (final c in prev.children) c.name: c,
    };

    if (node.type == Yaml2JsonSchemasParser.objectType) {
      final children = <BusinessAttribute>[
        for (final child in node.children)
          if (child.type != Yaml2JsonSchemasParser.whenType)
            _nodeToAttribute(
              child,
              prev: prevChildren[child.name],
              knownTypeNames: knownTypeNames,
              existingObjects: existingObjects,
              valueObjects: valueObjects,
            ),
      ];
      return BusinessAttribute(
        id: prev?.id ?? 'attr_${shortid.generate()}',
        name: node.name,
        type: BusinessAttributeType.object,
        required: isRequired,
        nullable: isNullable,
        unique: prev?.unique ?? false,
        isArray: isArray,
        estimatedMaxRows: prev?.estimatedMaxRows,
        defaultValue: rawDefault ?? prev?.defaultValue,
        description: prev?.description ?? '',
        constraints: prev?.constraints ?? '',
        schemaConstraints: prev?.schemaConstraints,
        children: children,
      );
    }

    var refObjectId = '';
    var valueObjectId = '';
    late final BusinessAttributeType type;
    if (enumValues.isNotEmpty || node.type == Yaml2JsonSchemasParser.enumType) {
      type = BusinessAttributeType.enumeration;
    } else {
      final lowerType = node.type.toLowerCase();
      final matchedVo = valueObjects
          .where((vo) => vo.technicalName.toLowerCase() == lowerType)
          .firstOrNull;
      final matchedObj = existingObjects
          .where((o) => o.technicalName.toLowerCase() == lowerType)
          .firstOrNull;
      if (matchedVo != null &&
          (matchedObj == null ||
              prev?.type == BusinessAttributeType.valueObject)) {
        type = BusinessAttributeType.valueObject;
        valueObjectId = matchedVo.id;
      } else if (knownTypeNames.contains(node.type)) {
        type = BusinessAttributeType.reference;
        refObjectId = matchedObj?.id ?? node.type;
      } else {
        type = BusinessAttributeType.fromJson(node.type);
      }
    }

    return BusinessAttribute(
      id: prev?.id ?? 'attr_${shortid.generate()}',
      name: node.name,
      type: type,
      required: isRequired,
      nullable: isNullable,
      unique: prev?.unique ?? false,
      isArray: isArray,
      estimatedMaxRows: prev?.estimatedMaxRows,
      defaultValue: rawDefault ?? prev?.defaultValue,
      enumValues: enumValues.isNotEmpty ? enumValues : (prev?.enumValues ?? const []),
      referenceObjectId: type == BusinessAttributeType.reference
          ? (refObjectId.isNotEmpty
                ? refObjectId
                : (prev?.referenceObjectId ?? ''))
          : '',
      valueObjectId: type == BusinessAttributeType.valueObject
          ? (valueObjectId.isNotEmpty
                ? valueObjectId
                : (prev?.valueObjectId ?? ''))
          : '',
      description: prev?.description ?? '',
      constraints: prev?.constraints ?? '',
      schemaConstraints: prev?.schemaConstraints,
    );
  }

  static String _sanitizeId(String input) {
    final cleaned = input.trim().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
    return cleaned.isEmpty ? 'objet' : cleaned;
  }
}
