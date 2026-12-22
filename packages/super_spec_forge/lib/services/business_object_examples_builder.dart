/// Générateur déterministe de jeux d'exemples JSON multiples, variés et
/// sémantiquement cohérents pour les objets métiers ([BusinessObjectExamplesBuilder]).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/value_object_spec.dart';
import 'exporters/spec_super_designer_exporter.dart';
import 'json_schema_seed_fixer.dart';

/// Jeu d'exemples JSON généré et validé pour un [BusinessObjectSpec].
class BusinessObjectExampleBundle {
  /// Construit le bundle d'exemples pour un objet métier.
  const BusinessObjectExampleBundle({
    required this.object,
    required this.alias,
    required this.collectionKey,
    required this.schema,
    required this.document,
    required this.validation,
  });

  /// Objet métier source.
  final BusinessObjectSpec object;

  /// Alias snake_case du repository.
  final String alias;

  /// Clé de collection plurielle dans le document JSON.
  final String collectionKey;

  /// JSON Schema Draft 2020-12 associé.
  final Map<String, Object?> schema;

  /// Document JSON contenant la collection d'exemples (`{collectionKey: [...]}`).
  final Map<String, Object?> document;

  /// Résultat de validation [JsonSchemaValidator.validate] sur [document].
  final JsonSchemaValidationResult validation;
}

/// Construit des collections d'exemples JSON multi-lignes réalistes, variées
/// (énumérations, booléens, nullables, montants, dates, références croisées)
/// et conformes au JSON Schema Draft 2020-12 de chaque objet métier.
abstract final class BusinessObjectExamplesBuilder {
  /// Nombre d'exemples générés par défaut pour chaque objet métier.
  static const int defaultExampleCount = 5;

  static const List<double> _variedAmounts = <double>[
    120000.0,
    45500.0,
    18900.0,
    240000.0,
    8400.0,
    67250.0,
    310000.0,
    1490.0,
  ];

  static const List<double> _variedRates = <double>[
    15.0,
    35.0,
    50.0,
    75.0,
    90.0,
    20.0,
    60.0,
    10.0,
  ];

  static const List<int> _variedCounts = <int>[1, 3, 5, 12, 24, 2, 8, 15];

  static const List<String> _variedDates = <String>[
    '2026-01-15',
    '2026-03-20',
    '2026-06-15',
    '2026-09-10',
    '2026-11-25',
    '2026-02-05',
    '2026-04-30',
    '2026-12-18',
  ];

  static const List<String> _scenarioSuffixes = <String>[
    'Nominal',
    'Standard',
    'Prioritaire',
    'En revue',
    'Clôturé',
    'Consolidé',
    'Ajusté',
    'Archive',
  ];

  /// Génère les bundles d'exemples pour tous les objets de [project].
  static List<BusinessObjectExampleBundle> buildAll(
    SpecForgeProject project, {
    int exampleCount = defaultExampleCount,
    BusinessObjectModelPreferences? modelPreferencesOverride,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
    Map<String, ValueObjectScope> valueObjectScopes =
        const <String, ValueObjectScope>{},
    Map<String, String>? resolvedAliases,
  }) {
    final count = exampleCount.clamp(1, 20);
    final prefs =
        modelPreferencesOverride ?? project.businessObjectModelPreferences;
    final locale = prefs.localeProfile;
    final aliases =
        resolvedAliases ??
        SpecSuperDesignerExporter.resolveRepositoryAliases(project);

    // Pré-alloue les identifiants par objet pour assurer la cohérence
    // des références croisées (ex. budgetExerciseId, parentNodeId).
    final idsByObjectId = <String, List<String>>{};
    final previewsByObjectId =
        <
          String,
          ({String alias, Map<String, Object?> schema, Map<String, Object?> seed})
        >{};

    for (var objIdx = 0; objIdx < project.businessObjects.length; objIdx++) {
      final obj = project.businessObjects[objIdx];
      final alias = aliases[obj.id] ?? SpecSuperDesignerExporter.repoAliasFor(obj);
      previewsByObjectId[obj.id] =
          SpecSuperDesignerExporter.buildRepositoryPreview(
            project,
            obj,
            modelPreferencesOverride: prefs,
            valueObjects: valueObjects,
            valueObjectScopes: valueObjectScopes,
            aliasOverride: alias,
            resolvedAliases: aliases,
          );
      idsByObjectId[obj.id] = [
        for (var i = 0; i < count; i++)
          _primaryIdSample(obj, objectIndex: objIdx, exampleIndex: i),
      ];
    }

    final bundles = <BusinessObjectExampleBundle>[];
    for (var objIdx = 0; objIdx < project.businessObjects.length; objIdx++) {
      final obj = project.businessObjects[objIdx];
      final preview = previewsByObjectId[obj.id]!;
      final collectionKey = SpecSuperDesignerExporter.collectionKeyFor(
        preview.alias,
      );

      final records = <Map<String, Object?>>[
        for (var i = 0; i < count; i++)
          _buildRecord(
            project,
            obj,
            objectIndex: objIdx,
            exampleIndex: i,
            totalCount: count,
            visited: <String>{obj.id},
            idsByObjectId: idsByObjectId,
            localeProfile: locale,
            valueObjects: valueObjects,
          ),
      ];

      var document = <String, Object?>{collectionKey: records};
      var validation = JsonSchemaValidator.validate(document, preview.schema);
      if (!validation.isValid) {
        final fixed = JsonSchemaSeedFixer.fix(
          jsonEncode(document),
          preview.schema,
        );
        if (fixed.syntaxError == null) {
          final decoded = jsonDecode(fixed.fixedJson);
          if (decoded is Map) {
            document = Map<String, Object?>.from(decoded);
            validation =
                fixed.validation ??
                JsonSchemaValidator.validate(document, preview.schema);
          }
        }
      }

      bundles.add(
        BusinessObjectExampleBundle(
          object: obj,
          alias: preview.alias,
          collectionKey: collectionKey,
          schema: preview.schema,
          document: document,
          validation: validation,
        ),
      );
    }

    return bundles;
  }

  static String _primaryIdSample(
    BusinessObjectSpec obj, {
    required int objectIndex,
    required int exampleIndex,
  }) {
    final idAttr = obj.attributes.where((a) => a.name == 'id').firstOrNull;
    if (idAttr != null) {
      final sc = idAttr.schemaConstraints;
      if (sc.hasConst && sc.constValue != null) {
        return '${sc.constValue}';
      }
      if (sc.examples.isNotEmpty && exampleIndex < sc.examples.length) {
        return '${sc.examples[exampleIndex]}';
      }
      if (idAttr.type == BusinessAttributeType.uuid) {
        return _deterministicUuid(objectIndex: objectIndex, index: exampleIndex);
      }
      if (idAttr.type == BusinessAttributeType.integer) {
        return '${(objectIndex + 1) * 100 + exampleIndex + 1}';
      }
    }
    return _deterministicUuid(objectIndex: objectIndex, index: exampleIndex);
  }

  static String _deterministicUuid({
    required int objectIndex,
    required int index,
  }) {
    final objHex = ((objectIndex + 1) & 0xFFFF)
        .toRadixString(16)
        .padLeft(4, '0');
    final itemHex = ((index + 1) & 0xFFFFFFFFFFFF)
        .toRadixString(16)
        .padLeft(12, '0');
    return '00000000-$objHex-4000-8000-$itemHex';
  }

  static Map<String, Object?> _buildRecord(
    SpecForgeProject project,
    BusinessObjectSpec obj, {
    required int objectIndex,
    required int exampleIndex,
    required int totalCount,
    required Set<String> visited,
    required Map<String, List<String>> idsByObjectId,
    required ModelLocaleProfile localeProfile,
    required List<ValueObjectSpec> valueObjects,
  }) {
    final effectiveAttrs = SpecSuperDesignerExporter.resolveEffectiveAttributes(
      project,
      obj,
    );
    final effectiveRels = SpecSuperDesignerExporter.resolveEffectiveRelations(
      project,
      obj,
      excludedAttributeNames: {for (final a in effectiveAttrs) a.name},
    );
    final record = <String, Object?>{};
    for (var attrIdx = 0; attrIdx < effectiveAttrs.length; attrIdx++) {
      final attr = effectiveAttrs[attrIdx];
      if (attr.isArray) {
        record[attr.name] = _buildArrayValue(
          attr,
          object: obj,
          objectIndex: objectIndex,
          exampleIndex: exampleIndex,
          totalCount: totalCount,
          attrPosition: attrIdx,
          localeProfile: localeProfile,
          valueObjects: valueObjects,
        );
      } else {
        record[attr.name] = _buildScalarOrObjectValue(
          project,
          obj,
          attr,
          objectIndex: objectIndex,
          exampleIndex: exampleIndex,
          totalCount: totalCount,
          attrPosition: attrIdx,
          idsByObjectId: idsByObjectId,
          localeProfile: localeProfile,
          valueObjects: valueObjects,
        );
      }
    }

    for (final rel in effectiveRels) {
      if (record.containsKey(rel.name)) continue;
      final target = project.findBusinessObject(rel.targetObjectId);
      final isList =
          rel.cardinality == BusinessRelationCardinality.oneToMany ||
          rel.cardinality == BusinessRelationCardinality.manyToMany;
      final Object? value;
      if (target != null && target.aggregateRoot) {
        final rawId =
            idsByObjectId[target.id]?[exampleIndex % totalCount] ??
            'ref_${exampleIndex + 1}';
        final targetIdAttr = target.attributes
            .where((a) => a.name == 'id')
            .firstOrNull;
        value = targetIdAttr?.type == BusinessAttributeType.integer
            ? (int.tryParse(rawId) ?? (exampleIndex + 1))
            : rawId;
      } else if (target != null && !visited.contains(target.id)) {
        value = _buildRecord(
          project,
          target,
          objectIndex: project.businessObjects.indexOf(target),
          exampleIndex: exampleIndex,
          totalCount: totalCount,
          visited: {...visited, target.id},
          idsByObjectId: idsByObjectId,
          localeProfile: localeProfile,
          valueObjects: valueObjects,
        );
      } else {
        value =
            idsByObjectId[rel.targetObjectId]?[exampleIndex % totalCount] ??
            'ref_${exampleIndex + 1}';
      }
      record[rel.name] = isList ? [value] : value;
    }

    return record;
  }

  static List<Object?> _buildArrayValue(
    BusinessAttribute attr, {
    required BusinessObjectSpec object,
    required int objectIndex,
    required int exampleIndex,
    required int totalCount,
    required int attrPosition,
    required ModelLocaleProfile localeProfile,
    required List<ValueObjectSpec> valueObjects,
    Set<String>? visitedVoIds,
  }) {
    final explicitMin = attr.schemaConstraints.minItems;
    final maxItems = attr.schemaConstraints.maxItems ?? attr.estimatedMaxRows;
    int count;
    if (explicitMin != null && explicitMin > 0) {
      if (maxItems != null && maxItems <= explicitMin) {
        count = maxItems < 0 ? 0 : maxItems;
      } else {
        // Varie légèrement la taille entre les exemples si la plage le permet.
        final extra = exampleIndex % 3;
        count = explicitMin + extra;
        if (maxItems != null && count > maxItems) {
          count = maxItems;
        }
      }
    } else {
      count = 1 + (exampleIndex % 3);
      if (maxItems != null && count > maxItems) {
        count = maxItems < 0 ? 0 : maxItems;
      }
    }

    return [
      for (var itemIdx = 0; itemIdx < count; itemIdx++)
        _buildNestedItemValue(
          attr,
          object: object,
          objectIndex: objectIndex,
          exampleIndex: exampleIndex,
          itemIndex: itemIdx,
          isArrayItem: true,
          totalCount: totalCount,
          attrPosition: attrPosition,
          localeProfile: localeProfile,
          valueObjects: valueObjects,
          visitedVoIds: visitedVoIds,
        ),
    ];
  }

  static Object? _buildNestedItemValue(
    BusinessAttribute attr, {
    required BusinessObjectSpec object,
    required int objectIndex,
    required int exampleIndex,
    required int itemIndex,
    bool isArrayItem = false,
    required int totalCount,
    required int attrPosition,
    required ModelLocaleProfile localeProfile,
    required List<ValueObjectSpec> valueObjects,
    Set<String>? visitedVoIds,
  }) {
    if (attr.type == BusinessAttributeType.object && attr.children.isNotEmpty) {
      return <String, Object?>{
        for (var cIdx = 0; cIdx < attr.children.length; cIdx++)
          attr.children[cIdx].name: attr.children[cIdx].isArray
              ? _buildArrayValue(
                  attr.children[cIdx],
                  object: object,
                  objectIndex: objectIndex,
                  exampleIndex: exampleIndex,
                  totalCount: totalCount,
                  attrPosition: attrPosition + cIdx,
                  localeProfile: localeProfile,
                  valueObjects: valueObjects,
                  visitedVoIds: visitedVoIds,
                )
              : _buildLeafValue(
                  attr.children[cIdx],
                  object: object,
                  objectIndex: objectIndex,
                  exampleIndex: exampleIndex,
                  itemIndex: itemIndex,
                  isArrayItem: isArrayItem,
                  totalCount: totalCount,
                  attrPosition: attrPosition + cIdx,
                  localeProfile: localeProfile,
                  valueObjects: valueObjects,
                  visitedVoIds: visitedVoIds,
                ),
      };
    }

    return _buildLeafValue(
      attr,
      object: object,
      objectIndex: objectIndex,
      exampleIndex: exampleIndex,
      itemIndex: itemIndex,
      isArrayItem: isArrayItem,
      totalCount: totalCount,
      attrPosition: attrPosition,
      localeProfile: localeProfile,
      valueObjects: valueObjects,
      visitedVoIds: visitedVoIds,
    );
  }

  static Object? _buildScalarOrObjectValue(
    SpecForgeProject project,
    BusinessObjectSpec object,
    BusinessAttribute attr, {
    required int objectIndex,
    required int exampleIndex,
    required int totalCount,
    required int attrPosition,
    required Map<String, List<String>> idsByObjectId,
    required ModelLocaleProfile localeProfile,
    required List<ValueObjectSpec> valueObjects,
  }) {
    // Met en valeur `null` sur un cas (sauf pour les attributs requis ou id).
    if (attr.nullable &&
        !attr.required &&
        attr.name != 'id' &&
        totalCount >= 3 &&
        _shouldShowcaseNull(attr.name, exampleIndex, totalCount)) {
      return null;
    }

    // Référence croisée cohérente vers les IDs d'un autre objet (ou auto-référence).
    final refValue = _resolveCrossReferenceId(
      project,
      object,
      attr,
      exampleIndex: exampleIndex,
      totalCount: totalCount,
      idsByObjectId: idsByObjectId,
    );
    if (refValue != _noCrossRef) {
      return refValue;
    }

    return _buildNestedItemValue(
      attr,
      object: object,
      objectIndex: objectIndex,
      exampleIndex: exampleIndex,
      itemIndex: 0,
      totalCount: totalCount,
      attrPosition: attrPosition,
      localeProfile: localeProfile,
      valueObjects: valueObjects,
    );
  }

  static const Object _noCrossRef = Object();

  static Object? _resolveCrossReferenceId(
    SpecForgeProject project,
    BusinessObjectSpec currentObj,
    BusinessAttribute attr, {
    required int exampleIndex,
    required int totalCount,
    required Map<String, List<String>> idsByObjectId,
  }) {
    if (attr.name == 'id') return _noCrossRef;

    BusinessObjectSpec? target;
    if (attr.referenceObjectId.isNotEmpty) {
      target = project.findBusinessObject(attr.referenceObjectId);
    } else if (attr.type == BusinessAttributeType.reference ||
        attr.name.endsWith('Id')) {
      final low = attr.name.toLowerCase();
      if (low.contains('parent')) {
        target = currentObj;
      } else {
        final stem = low.endsWith('id')
            ? low.substring(0, low.length - 2)
            : low;
        for (final candidate in project.businessObjects) {
          final tech = candidate.technicalName.toLowerCase();
          if (tech == stem ||
              SpecSuperDesignerExporter.repoAliasFor(
                    candidate,
                  ).replaceAll('_', '') ==
                  stem) {
            target = candidate;
            break;
          }
        }
      }
    }

    if (target == null) return _noCrossRef;
    final targetIds = idsByObjectId[target.id];
    if (targetIds == null || targetIds.isEmpty) return _noCrossRef;

    if (target.id == currentObj.id) {
      // Auto-référence hiérarchique : racine nulle (si nullable) puis nœuds enfants.
      if (exampleIndex == 0 && attr.nullable) {
        return null;
      }
      final parentIdx = exampleIndex == 0 ? 0 : (exampleIndex - 1) % targetIds.length;
      return targetIds[parentIdx];
    }

    return targetIds[exampleIndex % targetIds.length];
  }

  static bool _shouldShowcaseNull(
    String attrName,
    int exampleIndex,
    int totalCount,
  ) {
    final low = attrName.toLowerCase();
    if (low.contains('parent')) return exampleIndex == 0;
    return exampleIndex == totalCount - 1;
  }

  static Object? _buildLeafValue(
    BusinessAttribute attr, {
    required BusinessObjectSpec object,
    required int objectIndex,
    required int exampleIndex,
    required int itemIndex,
    bool isArrayItem = false,
    required int totalCount,
    required int attrPosition,
    required ModelLocaleProfile localeProfile,
    required List<ValueObjectSpec> valueObjects,
    Set<String>? visitedVoIds,
  }) {
    final sc = attr.schemaConstraints;
    if (sc.hasConst) {
      return sc.constValue;
    }

    final effectiveIndex = exampleIndex + itemIndex;

    if (sc.examples.isNotEmpty) {
      if (itemIndex == 0 && exampleIndex < sc.examples.length) {
        return sc.examples[exampleIndex];
      }
      if (itemIndex > 0 && itemIndex < sc.examples.length) {
        return sc.examples[itemIndex];
      }
    }

    if (attr.type == BusinessAttributeType.valueObject) {
      final vo = _resolveValueObject(attr.valueObjectId, valueObjects);
      if (vo != null) {
        return _buildValueObjectSample(
          vo,
          object: object,
          objectIndex: objectIndex,
          exampleIndex: exampleIndex,
          itemIndex: itemIndex,
          totalCount: totalCount,
          attrPosition: attrPosition,
          localeProfile: localeProfile,
          valueObjects: valueObjects,
          visitedVoIds: visitedVoIds,
        );
      }
    }

    final emailParts = localeProfile.sampleEmail.split('@');
    final sampleEmail = effectiveIndex == 0
        ? localeProfile.sampleEmail
        : '${emailParts.first}+${effectiveIndex + 1}@${emailParts.last}';

    switch (attr.type) {
      case BusinessAttributeType.uuid:
        if (attr.name == 'id' && itemIndex == 0) {
          return _deterministicUuid(
            objectIndex: objectIndex,
            index: exampleIndex,
          );
        }
        return _deterministicUuid(
          objectIndex: objectIndex + attrPosition + 1,
          index: effectiveIndex,
        );
      case BusinessAttributeType.boolean:
        final low = attr.name.toLowerCase();
        if (low.contains('deleted') || low.contains('archived')) {
          return exampleIndex == totalCount - 1;
        }
        if (low.contains('active') || low.contains('enabled')) {
          return exampleIndex != totalCount - 1;
        }
        return (exampleIndex + itemIndex + attrPosition).isEven;
      case BusinessAttributeType.enumeration:
        if (attr.enumValues.isNotEmpty) {
          return attr.enumValues[effectiveIndex % attr.enumValues.length];
        }
        return 'valeur_${effectiveIndex + 1}';
      case BusinessAttributeType.integer:
        return _variedInt(
          attr,
          exampleIndex: exampleIndex,
          itemIndex: itemIndex,
          isArrayItem: isArrayItem,
        );
      case BusinessAttributeType.number:
        return _variedDouble(
          attr,
          exampleIndex: exampleIndex,
          itemIndex: itemIndex,
        );
      case BusinessAttributeType.date:
        return _variedDates[effectiveIndex % _variedDates.length];
      case BusinessAttributeType.datetime:
        final d = _variedDates[effectiveIndex % _variedDates.length];
        final hour = (8 + ((effectiveIndex * 3) % 11)).toString().padLeft(
          2,
          '0',
        );
        return '${d}T$hour:30:00Z';
      case BusinessAttributeType.email:
        return sampleEmail;
      case BusinessAttributeType.url:
        return effectiveIndex == 0
            ? localeProfile.sampleUrl
            : '${localeProfile.sampleUrl}/cas-${effectiveIndex + 1}';
      case BusinessAttributeType.reference:
        return 'ref_${(effectiveIndex + 1).toString().padLeft(3, '0')}';
      case BusinessAttributeType.valueObject:
        return attr.valueObjectId.isNotEmpty
            ? '${attr.valueObjectId}_${effectiveIndex + 1}'
            : _variedString(
                attr,
                object: object,
                exampleIndex: exampleIndex,
                itemIndex: itemIndex,
              );
      case BusinessAttributeType.object:
      case BusinessAttributeType.json:
        return <String, Object?>{
          'scenario': _scenarioSuffixes[effectiveIndex % _scenarioSuffixes.length],
          'index': effectiveIndex + 1,
        };
      case BusinessAttributeType.string:
        return _variedString(
          attr,
          object: object,
          exampleIndex: exampleIndex,
          itemIndex: itemIndex,
        );
    }
  }

  static Object? _buildValueObjectSample(
    ValueObjectSpec vo, {
    required BusinessObjectSpec object,
    required int objectIndex,
    required int exampleIndex,
    required int itemIndex,
    required int totalCount,
    required int attrPosition,
    required ModelLocaleProfile localeProfile,
    required List<ValueObjectSpec> valueObjects,
    Set<String>? visitedVoIds,
  }) {
    final visited = <String>{...?visitedVoIds};
    if (!visited.add(vo.id)) return vo.technicalName;
    final idx = exampleIndex + itemIndex;
    final valid = vo.validExamples;
    if (valid.isNotEmpty) {
      final raw = valid[idx % valid.length].value.trim();
      if (vo.isComposite) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map) return Map<String, Object?>.from(decoded);
        } on Object {
          // Repli sur génération champ par champ.
        }
      } else {
        return _coerceScalar(raw, vo.primitiveType);
      }
    }
    if (vo.isComposite) {
      return <String, Object?>{
        for (var i = 0; i < vo.fields.length; i++)
          vo.fields[i].name: _buildLeafValue(
            vo.fields[i],
            object: object,
            objectIndex: objectIndex,
            exampleIndex: exampleIndex,
            itemIndex: itemIndex,
            totalCount: totalCount,
            attrPosition: attrPosition + i,
            localeProfile: localeProfile,
            valueObjects: valueObjects,
            visitedVoIds: visited,
          ),
      };
    }
    return _buildLeafValue(
      BusinessAttribute(
        id: vo.id,
        name: vo.technicalName,
        type: vo.primitiveType,
        enumValues: vo.enumValues,
        schemaConstraints: vo.schemaConstraints,
      ),
      object: object,
      objectIndex: objectIndex,
      exampleIndex: exampleIndex,
      itemIndex: itemIndex,
      totalCount: totalCount,
      attrPosition: attrPosition,
      localeProfile: localeProfile,
      valueObjects: valueObjects,
      visitedVoIds: visited,
    );
  }

  static String _variedString(
    BusinessAttribute attr, {
    required BusinessObjectSpec object,
    required int exampleIndex,
    required int itemIndex,
  }) {
    final sc = attr.schemaConstraints;
    final idx = exampleIndex + itemIndex;
    if (sc.xMask != null && sc.xMask!.isNotEmpty) {
      try {
        PatternMask.validatePattern(sc.xMask!);
        final maskModel = PatternMask(sc.xMask!);
        final explicitInclude = sc.extraKeywords['x-maskIncludeLiterals'];
        final includeLiterals = explicitInclude is bool
            ? explicitInclude
            : (JsonSchemaFieldResolver.inferMaskIncludeLiteralsFromSchemaNode(
                    mask: sc.xMask!,
                    node: sc.toSchemaMap(),
                  ) ??
                  true);
        return maskModel.buildSample(
          index: idx,
          includeLiterals: includeLiterals,
        );
      } on FormatException {
        // Repli ci-dessous.
      }
    }

    if (idx == 0 &&
        attr.defaultValue != null &&
        attr.defaultValue!.trim().isNotEmpty) {
      return attr.defaultValue!.trim();
    }

    final low = attr.name.toLowerCase();
    final suffix = _scenarioSuffixes[idx % _scenarioSuffixes.length];
    String base;
    if (low.contains('code') || low == 'sku' || low.contains('ref')) {
      final prefix = _codePrefix(object.technicalName);
      base = '$prefix-2026-${(idx + 1).toString().padLeft(3, '0')}';
    } else if (low.contains('name') ||
        low.contains('nom') ||
        low.contains('title') ||
        low.contains('titre') ||
        low.contains('label') ||
        low.contains('libelle')) {
      base = '${object.name} — $suffix #${idx + 1}';
    } else if (low.contains('desc') ||
        low.contains('comment') ||
        low.contains('note') ||
        low.contains('motif')) {
      base = 'Scénario $suffix pour ${object.name} (jeu #${idx + 1})';
    } else if (low.contains('currency') || low.contains('devise')) {
      const currencies = <String>['EUR', 'USD', 'GBP', 'CHF', 'CAD'];
      base = currencies[idx % currencies.length];
    } else {
      base = '${attr.name} $suffix #${idx + 1}';
    }

    if (sc.pattern != null && sc.pattern!.isNotEmpty) {
      try {
        final regex = RegExp(sc.pattern!);
        if (!regex.hasMatch(base)) {
          final candidates = <String>[
            '${_codePrefix(object.technicalName)}-${(idx + 1).toString().padLeft(3, '0')}',
            '${attr.name.toUpperCase()}-${(idx + 1).toString().padLeft(3, '0')}',
            'CODE-${(idx + 1).toString().padLeft(3, '0')}',
            (idx + 1).toString().padLeft(4, '0'),
          ];
          for (final candidate in candidates) {
            if (regex.hasMatch(candidate)) {
              base = candidate;
              break;
            }
          }
        }
      } on FormatException {
        // Regex invalide ignorée.
      }
    }

    final minLen = sc.minLength ?? 0;
    final maxLen = sc.maxLength;
    if (minLen > base.length) {
      base = base.padRight(minLen, 'x');
    }
    if (maxLen != null && base.length > maxLen) {
      final tag = '${idx + 1}';
      if (maxLen > tag.length) {
        base = '${base.substring(0, maxLen - tag.length)}$tag';
      } else {
        base = base.substring(0, maxLen);
      }
    }
    return base;
  }

  static String _codePrefix(String technicalName) {
    final upper = technicalName.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    if (upper.isEmpty) return 'REF';
    return upper.length >= 3 ? upper.substring(0, 3) : upper;
  }

  static int _variedInt(
    BusinessAttribute attr, {
    required int exampleIndex,
    required int itemIndex,
    bool isArrayItem = false,
  }) {
    final sc = attr.schemaConstraints;
    final lowName = attr.name.toLowerCase();
    final idx = exampleIndex + itemIndex;

    final minBound =
        sc.minimum?.ceil() ??
        (sc.exclusiveMinimum != null ? sc.exclusiveMinimum!.floor() + 1 : 0);
    final maxBound =
        sc.maximum?.floor() ??
        (sc.exclusiveMaximum != null ? sc.exclusiveMaximum!.ceil() - 1 : null);

    int candidate;
    if (lowName.contains('year') || lowName.contains('annee')) {
      candidate = 2025 + (idx % 4);
    } else if (lowName.contains('month') || lowName.contains('mois')) {
      candidate = 1 + ((isArrayItem ? itemIndex : idx) % 12);
    } else if (lowName.contains('amount') ||
        lowName.contains('montant') ||
        lowName.contains('budget') ||
        lowName.contains('price') ||
        lowName.contains('prix') ||
        lowName.contains('cost') ||
        lowName.contains('cout')) {
      candidate = _variedAmounts[idx % _variedAmounts.length].round();
    } else if (lowName.contains('rate') ||
        lowName.contains('taux') ||
        lowName.contains('pct') ||
        lowName.contains('percent')) {
      candidate = _variedRates[idx % _variedRates.length].round();
    } else {
      candidate = _variedCounts[idx % _variedCounts.length];
    }

    if (candidate < minBound) {
      candidate = minBound + (itemIndex > 0 ? itemIndex : exampleIndex);
    }
    if (maxBound != null && candidate > maxBound) {
      final span = (maxBound - minBound + 1).clamp(1, 1000000);
      candidate = minBound + (idx % span);
    }

    final mult = sc.multipleOf?.round();
    if (mult != null && mult > 0) {
      final rem = candidate % mult;
      if (rem != 0) {
        candidate = candidate + (mult - rem);
      }
      if (maxBound != null && candidate > maxBound) {
        candidate = candidate - mult;
      }
      if (candidate < minBound) {
        final remLow = minBound % mult;
        candidate = remLow == 0 ? minBound : minBound + (mult - remLow);
      }
    }
    return candidate;
  }

  static double _variedDouble(
    BusinessAttribute attr, {
    required int exampleIndex,
    required int itemIndex,
  }) {
    final sc = attr.schemaConstraints;
    final lowName = attr.name.toLowerCase();
    final idx = exampleIndex + itemIndex;

    final minBound =
        sc.minimum?.toDouble() ??
        (sc.exclusiveMinimum != null
            ? sc.exclusiveMinimum!.toDouble() + 0.01
            : 0.0);
    final maxBound =
        sc.maximum?.toDouble() ??
        (sc.exclusiveMaximum != null
            ? sc.exclusiveMaximum!.toDouble() - 0.01
            : null);

    double candidate;
    if (lowName.contains('rate') ||
        lowName.contains('taux') ||
        lowName.contains('pct') ||
        lowName.contains('percent') ||
        lowName.contains('ratio')) {
      candidate = _variedRates[idx % _variedRates.length];
    } else {
      candidate = _variedAmounts[idx % _variedAmounts.length];
    }

    if (candidate < minBound) {
      candidate = minBound + (idx * (sc.multipleOf?.toDouble() ?? 10.0));
    }
    if (maxBound != null && candidate > maxBound) {
      candidate = minBound;
    }

    final step = sc.multipleOf?.toDouble();
    if (step != null && step > 0) {
      candidate = (candidate / step).round() * step;
      if (candidate < minBound) {
        candidate = ((minBound / step).ceil()) * step;
      }
      if (maxBound != null && candidate > maxBound) {
        candidate = ((maxBound / step).floor()) * step;
      }
    }
    return candidate;
  }

  static ValueObjectSpec? _resolveValueObject(
    String valueObjectId,
    List<ValueObjectSpec> valueObjects,
  ) {
    final needle = valueObjectId.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final vo in valueObjects) {
      if (vo.id.toLowerCase() == needle ||
          vo.technicalName.toLowerCase() == needle) {
        return vo;
      }
    }
    return null;
  }

  static Object? _coerceScalar(String raw, BusinessAttributeType type) {
    switch (type) {
      case BusinessAttributeType.integer:
        return int.tryParse(raw) ?? 1;
      case BusinessAttributeType.number:
        return double.tryParse(raw.replaceAll(',', '.')) ?? 10.0;
      case BusinessAttributeType.boolean:
        return raw.toLowerCase() == 'true';
      default:
        return raw;
    }
  }
}
