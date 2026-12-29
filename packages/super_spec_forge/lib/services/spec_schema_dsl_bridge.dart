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

  static final RegExp _dslIdentifierPattern = RegExp(r'^[A-Za-z_][\w-]*$');

  static const Set<String> _reservedDslNames = <String>{
    Yaml2JsonSchemasParser.objectType,
    Yaml2JsonSchemasParser.unionType,
    Yaml2JsonSchemasParser.enumType,
    Yaml2JsonSchemasParser.whenType,
    Yaml2JsonSchemasParser.endpointType,
  };

  /// Construit directement la liste hiérarchique de cartes JSON prêtes pour
  /// `SuperTreeView` (`nodes`) à partir de [project.businessObjects], sans
  /// sérialisation ni re-parsing YAML intermédiaire, tout en conservant les
  /// mêmes vérifications d'identifiants et de références que le DSL.
  static List<Map<String, Object?>> buildTreeNodes(
    SpecForgeProject project, {
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) {
    if (project.businessObjects.isEmpty) {
      return const <Map<String, Object?>>[];
    }
    final voTypeNames = <String>{
      for (final vo in valueObjects) vo.technicalName,
    };
    final voById = <String, ValueObjectSpec>{
      for (final vo in valueObjects) vo.id: vo,
    };
    final voByTechLower = <String, ValueObjectSpec>{
      for (final vo in valueObjects) vo.technicalName.toLowerCase(): vo,
    };
    final objectsByTech = <String, BusinessObjectSpec>{
      for (final obj in project.businessObjects) obj.technicalName: obj,
    };
    final objectsById = <String, BusinessObjectSpec>{
      for (final obj in project.businessObjects) obj.id: obj,
    };
    final knownDefinitions = <String>{};

    for (final obj in project.businessObjects) {
      final tech = obj.technicalName.trim();
      if (!_dslIdentifierPattern.hasMatch(tech)) {
        throw FormatException(
          '${obj.technicalName} : nom de champ invalide « ${obj.technicalName} ».',
        );
      }
      if (Yaml2JsonSchemasParser.primitives.contains(tech) ||
          Yaml2JsonSchemasParser.compositions.contains(tech) ||
          _reservedDslNames.contains(tech)) {
        throw FormatException(
          '${obj.technicalName} : nom de définition réservé.',
        );
      }
      knownDefinitions.add(tech);
    }

    return <Map<String, Object?>>[
      for (final obj in project.businessObjects)
        _buildDirectRootNode(
          obj,
          project: project,
          objectsById: objectsById,
          objectsByTech: objectsByTech,
          knownDefinitions: knownDefinitions,
          voTypeNames: voTypeNames,
          voById: voById,
          voByTechLower: voByTechLower,
        ),
    ];
  }

  static bool _isKnownDslType(
    String type, {
    required Set<String> knownDefinitions,
    required Set<String> voTypeNames,
  }) =>
      Yaml2JsonSchemasParser.primitives.contains(type) ||
      Yaml2JsonSchemasParser.compositions.contains(type) ||
      _reservedDslNames.contains(type) ||
      voTypeNames.contains(type) ||
      knownDefinitions.contains(type);

  static String _toPascal(String input) {
    final words = input
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((w) => w.isNotEmpty);
    if (words.isEmpty) return 'ObjetMetier';
    return words.map((w) => '${w[0].toUpperCase()}${w.substring(1)}').join();
  }

  static Map<String, Object?> _buildDirectRootNode(
    BusinessObjectSpec obj, {
    required SpecForgeProject project,
    required Map<String, BusinessObjectSpec> objectsById,
    required Map<String, BusinessObjectSpec> objectsByTech,
    required Set<String> knownDefinitions,
    required Set<String> voTypeNames,
    required Map<String, ValueObjectSpec> voById,
    required Map<String, ValueObjectSpec> voByTechLower,
  }) {
    final effectiveAttrs = SpecSuperDesignerExporter.resolveEffectiveAttributes(
      project,
      obj,
    );
    final effectiveRels = SpecSuperDesignerExporter.resolveEffectiveRelations(
      project,
      obj,
      excludedAttributeNames: <String>{for (final a in effectiveAttrs) a.name},
    );
    final ownAttrNames = <String>{
      for (final a in obj.attributes) a.name.toLowerCase(),
    };
    final totalEffectiveCount = effectiveAttrs.fold<int>(
      0,
      (sum, attr) => sum + attr.totalAttributeCount,
    );

    final children = <Map<String, Object?>>[];
    if (effectiveAttrs.isEmpty && effectiveRels.isEmpty) {
      children.add(<String, Object?>{
        'id': 'node_${obj.id}_id',
        'name': 'id',
        'type': 'uuid',
        'properties': <String, Object?>{'required': true},
        'objectId': obj.id,
        'attributeId': '',
        'relationId': '',
        'attrType': '',
        'isValueObject': false,
        'valueObjectId': '',
        'hasConstraints': false,
        'isRootObject': false,
        'isInherited': false,
        'isArray': false,
        'isRequired': true,
        'isNullable': false,
        'estimatedMaxRows': null,
        'attributePath': const <String>[],
        'displayName': 'id',
        'businessName': 'id',
        'displayType': 'uuid!',
        'businessType': BusinessAttributeType.uuid.label,
        'typeIcon': 'value',
      });
    } else {
      for (final attr in effectiveAttrs) {
        final isInherited = !ownAttrNames.contains(attr.name.toLowerCase());
        children.add(
          _buildDirectAttributeNode(
            attr,
            objectId: obj.id,
            dslParentPath: obj.technicalName,
            pathIds: const <String>[],
            isInherited: isInherited,
            objectsById: objectsById,
            objectsByTech: objectsByTech,
            knownDefinitions: knownDefinitions,
            voTypeNames: voTypeNames,
            voById: voById,
            voByTechLower: voByTechLower,
          ),
        );
      }
      for (final rel in effectiveRels) {
        children.add(
          _buildDirectRelationNode(
            rel,
            objectId: obj.id,
            ownerTechName: obj.technicalName,
            objectsById: objectsById,
            objectsByTech: objectsByTech,
            knownDefinitions: knownDefinitions,
            voTypeNames: voTypeNames,
          ),
        );
      }
    }

    return <String, Object?>{
      'id': 'root_${obj.id}',
      'name': obj.technicalName,
      'type': Yaml2JsonSchemasParser.objectType,
      'objectId': obj.id,
      'isRootObject': true,
      'displayName': '${obj.name} (${obj.technicalName})',
      'businessName': obj.name,
      'totalAttributes': totalEffectiveCount,
      'maxAttributes': BusinessObjectSpec.maxAttributesPerObject,
      'displayType':
          '$totalEffectiveCount/${BusinessObjectSpec.maxAttributesPerObject} attr.',
      'businessType':
          '$totalEffectiveCount champ${totalEffectiveCount > 1 ? 's' : ''}',
      'attributePath': const <String>[],
      'children': children,
      'typeIcon': 'container',
    };
  }

  static Map<String, Object?> _buildDirectAttributeNode(
    BusinessAttribute attr, {
    required String objectId,
    required String dslParentPath,
    required List<String> pathIds,
    required bool isInherited,
    required Map<String, BusinessObjectSpec> objectsById,
    required Map<String, BusinessObjectSpec> objectsByTech,
    required Set<String> knownDefinitions,
    required Set<String> voTypeNames,
    required Map<String, ValueObjectSpec> voById,
    required Map<String, ValueObjectSpec> voByTechLower,
  }) {
    final fieldName = attr.name.trim();
    final dslPath = '$dslParentPath.${attr.name}';
    if (!_dslIdentifierPattern.hasMatch(fieldName)) {
      throw FormatException(
        '$dslPath : nom de champ invalide « ${attr.name} ».',
      );
    }

    final nextPath = isInherited ? const <String>[] : <String>[...pathIds, attr.id];
    ValueObjectSpec? matchedVo;
    if (attr.type == BusinessAttributeType.valueObject) {
      final key = attr.valueObjectId.trim();
      matchedVo = voById[key] ?? voByTechLower[key.toLowerCase()];
    }

    final String nodeType;
    switch (attr.type) {
      case BusinessAttributeType.object:
        nodeType = attr.children.isNotEmpty
            ? Yaml2JsonSchemasParser.objectType
            : 'json';
      case BusinessAttributeType.enumeration:
        nodeType = attr.enumValues.isNotEmpty
            ? Yaml2JsonSchemasParser.enumType
            : 'string';
      case BusinessAttributeType.reference:
        final target =
            objectsById[attr.referenceObjectId] ??
            objectsByTech[attr.referenceObjectId];
        nodeType =
            target?.technicalName ??
            (attr.referenceObjectId.isNotEmpty
                ? _toPascal(attr.referenceObjectId)
                : 'string');
      case BusinessAttributeType.valueObject:
        nodeType =
            matchedVo?.technicalName ??
            (attr.valueObjectId.isNotEmpty
                ? (BusinessAttribute.isValidDslIdentifier(attr.valueObjectId)
                      ? attr.valueObjectId
                      : _toPascal(attr.valueObjectId))
                : 'string');
      default:
        nodeType = attr.type.dslKeyword;
    }

    if (!_isKnownDslType(
      nodeType,
      knownDefinitions: knownDefinitions,
      voTypeNames: voTypeNames,
    )) {
      throw FormatException('$dslPath : type inconnu « $nodeType ».');
    }

    final isArray = attr.isArray;
    final isRequired = attr.required;
    final isNullable = attr.nullable;

    final typeLabel = StringBuffer();
    if (attr.type == BusinessAttributeType.valueObject) {
      final voName = matchedVo?.technicalName ??
          (attr.valueObjectId.isNotEmpty ? attr.valueObjectId : nodeType);
      typeLabel.write('VO · $voName');
      if (isArray) typeLabel.write('[]');
    } else if (attr.type == BusinessAttributeType.object ||
        nodeType == Yaml2JsonSchemasParser.objectType) {
      typeLabel.write(isArray ? 'Sous-objets[]' : 'Sous-objet');
    } else {
      typeLabel.write(nodeType);
      if (isArray) typeLabel.write('[]');
    }
    if (isRequired) typeLabel.write('!');
    if (isNullable) typeLabel.write('?');
    if (isArray && attr.estimatedMaxRows != null) {
      typeLabel.write(' · max ${attr.estimatedMaxRows} lignes');
    }
    if (attr.enumValues.isNotEmpty) {
      typeLabel.write(' (${attr.enumValues.join(', ')})');
    }
    if (attr.schemaConstraints.isNotEmpty) {
      final summary = attr.schemaConstraints.formatSummary();
      if (summary.isNotEmpty) {
        typeLabel.write(' [$summary]');
      }
    }
    if (isInherited) {
      typeLabel.write(' · hérité');
    }

    final businessTypeLabel = _formatBusinessNodeTypeDirect(
      nodeType: nodeType,
      attr: attr,
      rel: null,
      isArray: isArray,
      objectsById: objectsById,
      objectsByTech: objectsByTech,
      matchedVo: matchedVo,
    );
    final rawTitle = attr.schemaConstraints.title?.trim() ?? '';
    final businessName = rawTitle.isNotEmpty ? rawTitle : attr.name;

    final properties = <String, Object?>{
      if (isArray) 'array': true,
      if (isRequired) 'required': true,
      if (isNullable) 'nullable': true,
      if (attr.enumValues.isNotEmpty) 'enum': attr.enumValues,
      if (attr.defaultValue != null && attr.defaultValue!.trim().isNotEmpty)
        'default': attr.defaultValue!.trim(),
    };

    final childMaps =
        (attr.type == BusinessAttributeType.object && attr.children.isNotEmpty)
        ? <Map<String, Object?>>[
            for (final child in attr.children)
              _buildDirectAttributeNode(
                child,
                objectId: objectId,
                dslParentPath: dslPath,
                pathIds: nextPath,
                isInherited: isInherited,
                objectsById: objectsById,
                objectsByTech: objectsByTech,
                knownDefinitions: knownDefinitions,
                voTypeNames: voTypeNames,
                voById: voById,
                voByTechLower: voByTechLower,
              ),
          ]
        : null;

    return <String, Object?>{
      'id': 'node_${objectId}_${nextPath.isNotEmpty ? nextPath.join('_') : attr.id}',
      'name': attr.name,
      'type': nodeType,
      if (properties.isNotEmpty) 'properties': properties,
      'objectId': objectId,
      'attributeId': attr.id,
      'relationId': '',
      'attrType': attr.type.name,
      'isValueObject': attr.type == BusinessAttributeType.valueObject,
      'valueObjectId': matchedVo?.id ?? attr.valueObjectId,
      'hasConstraints': attr.schemaConstraints.isNotEmpty,
      'isRootObject': false,
      'isInherited': isInherited,
      'isArray': isArray,
      'isRequired': isRequired,
      'isNullable': isNullable,
      'estimatedMaxRows': attr.estimatedMaxRows,
      'attributePath': nextPath,
      'displayName': attr.name,
      'businessName': businessName,
      'displayType': typeLabel.toString(),
      'businessType': isInherited
          ? '$businessTypeLabel · hérité'
          : businessTypeLabel,
      'children': ?childMaps,
      'typeIcon':
          (childMaps != null || attr.type == BusinessAttributeType.object)
          ? 'container'
          : 'value',
    };
  }

  static Map<String, Object?> _buildDirectRelationNode(
    BusinessRelation rel, {
    required String objectId,
    required String ownerTechName,
    required Map<String, BusinessObjectSpec> objectsById,
    required Map<String, BusinessObjectSpec> objectsByTech,
    required Set<String> knownDefinitions,
    required Set<String> voTypeNames,
  }) {
    final fieldName = rel.name.trim();
    final dslPath = '$ownerTechName.${rel.name}';
    if (!_dslIdentifierPattern.hasMatch(fieldName)) {
      throw FormatException(
        '$dslPath : nom de champ invalide « ${rel.name} ».',
      );
    }
    final target = objectsById[rel.targetObjectId];
    final targetType = target?.technicalName ?? _toPascal(rel.targetObjectId);
    if (!_isKnownDslType(
      targetType,
      knownDefinitions: knownDefinitions,
      voTypeNames: voTypeNames,
    )) {
      throw FormatException('$dslPath : type inconnu « $targetType ».');
    }

    final isArray =
        rel.cardinality == BusinessRelationCardinality.oneToMany ||
        rel.cardinality == BusinessRelationCardinality.manyToMany;
    final isRequired = rel.required;
    final typeLabel = StringBuffer(
      'Relation (${rel.cardinality.symbol}) → $targetType',
    );
    if (isRequired) typeLabel.write('!');

    final businessTypeLabel = _formatBusinessNodeTypeDirect(
      nodeType: targetType,
      attr: null,
      rel: rel,
      isArray: isArray,
      objectsById: objectsById,
      objectsByTech: objectsByTech,
      matchedVo: null,
    );

    final properties = <String, Object?>{
      if (isArray) 'array': true,
      if (isRequired) 'required': true,
    };

    return <String, Object?>{
      'id': 'rel_${objectId}_${rel.id}',
      'name': rel.name,
      'type': targetType,
      if (properties.isNotEmpty) 'properties': properties,
      'objectId': objectId,
      'attributeId': '',
      'relationId': rel.id,
      'attrType': '',
      'isValueObject': false,
      'valueObjectId': '',
      'hasConstraints': false,
      'isRootObject': false,
      'isInherited': false,
      'isArray': isArray,
      'isRequired': isRequired,
      'isNullable': false,
      'estimatedMaxRows': null,
      'attributePath': const <String>[],
      'displayName': rel.name,
      'businessName': rel.name,
      'displayType': typeLabel.toString(),
      'businessType': businessTypeLabel,
      'typeIcon': 'value',
    };
  }

  static String _formatBusinessNodeTypeDirect({
    required String nodeType,
    required BusinessAttribute? attr,
    required BusinessRelation? rel,
    required bool isArray,
    required Map<String, BusinessObjectSpec> objectsById,
    required Map<String, BusinessObjectSpec> objectsByTech,
    required ValueObjectSpec? matchedVo,
  }) {
    if (rel != null) {
      final target =
          objectsById[rel.targetObjectId] ?? objectsByTech[nodeType];
      final targetName = target?.name ?? nodeType;
      final prefix = switch (rel.cardinality) {
        BusinessRelationCardinality.oneToOne => 'Lien',
        BusinessRelationCardinality.oneToMany => 'Liste',
        BusinessRelationCardinality.manyToMany => 'Liens',
      };
      return '$prefix → $targetName';
    }
    if (attr?.type == BusinessAttributeType.reference) {
      final target =
          objectsById[attr!.referenceObjectId] ?? objectsByTech[nodeType];
      final targetName = target?.name ?? nodeType;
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
        nodeType == Yaml2JsonSchemasParser.objectType) {
      return isArray ? 'Liste de sous-objets' : 'Sous-objet';
    }
    final resolvedType = attr?.type ?? BusinessAttributeType.fromJson(nodeType);
    return isArray ? 'Liste · ${resolvedType.label}' : resolvedType.label;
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
