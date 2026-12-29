/// Opérations métier pures sur les [BusinessObjectSpec] ([BusinessObjectOperations]).
///
/// Regroupe les transformations immuables (extraction de tableaux > 200 lignes,
/// normalisation d'identifiants DSL, navigation/édition par chemin d'attributs,
/// filtrage d'arbre et application d'une source YAML Light) sans dépendance UI,
/// testables directement en Dart pur.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:shortid/shortid.dart';

import '../models/business_object_spec.dart';
import '../models/domain_catalog.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import 'feature_object_sync_engine.dart';
import 'spec_schema_dsl_bridge.dart';

/// Résultat immuable de la correction automatique des identifiants DSL et de
/// la récupération des objets référencés manquants depuis les autres features.
@immutable
class BusinessObjectAutoFixResult {
  /// Construit un résultat de correction automatique.
  BusinessObjectAutoFixResult({
    required this.project,
    List<String> importedObjectNames = const <String>[],
    this.rewiredReferenceCount = 0,
    List<String> unresolvedReferences = const <String>[],
    required this.hasChanges,
  }) : importedObjectNames = List<String>.unmodifiable(importedObjectNames),
       unresolvedReferences = List<String>.unmodifiable(unresolvedReferences);

  /// Projet mis à jour après normalisation et éventuels imports inter-features.
  final SpecForgeProject project;

  /// Noms des objets métiers récupérés depuis les autres features du projet.
  final List<String> importedObjectNames;

  /// Nombre de références ou cibles de relations recâblées vers un ID canonique.
  final int rewiredReferenceCount;

  /// Références restées introuvables dans la feature active et les features sœurs.
  final List<String> unresolvedReferences;

  /// Vrai si au moins une modification a été appliquée à la feature active.
  final bool hasChanges;
}

/// Services et transformations pures sur une collection d'objets métiers.
abstract final class BusinessObjectOperations {
  /// Transforme [raw] (ex. `lignes`, `order_items`) en nom technique PascalCase singulier.
  static String singularizePascal(String raw) {
    final cleaned = raw
        .trim()
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m[1]} ${m[2]}',
        );
    final words = cleaned
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'SousEntite';
    final last = words.last;
    if (last.endsWith('s') && last.length > 2) {
      words[words.length - 1] = last.substring(0, last.length - 1);
    }
    final candidate = words
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join();
    return BusinessAttribute.isValidDslIdentifier(candidate)
        ? candidate
        : BusinessAttribute.toPascalCaseDslIdentifier(candidate);
  }

  /// Convertit un identifiant PascalCase en camelCase (repli sur `'parent'`).
  static String toCamel(String pascal) {
    if (pascal.isEmpty) return 'parent';
    return '${pascal[0].toLowerCase()}${pascal.substring(1)}';
  }

  /// Recherche récursivement un [BusinessAttribute] via son chemin [pathIds].
  static BusinessAttribute? findAttributeByPath(
    List<BusinessAttribute> attrs,
    List<String> pathIds,
  ) {
    if (pathIds.isEmpty) return null;
    final head = pathIds.first;
    for (final attr in attrs) {
      if (attr.id == head) {
        if (pathIds.length == 1) return attr;
        return findAttributeByPath(attr.children, pathIds.sublist(1));
      }
    }
    return null;
  }

  /// Résout les noms d'attributs correspondant à [pathIds] pour les fils d'Ariane.
  static List<String> resolveAttributePathNames(
    List<BusinessAttribute> attrs,
    List<String> pathIds,
  ) {
    final names = <String>[];
    var current = attrs;
    for (final id in pathIds) {
      final found = current.where((a) => a.id == id).firstOrNull;
      if (found == null) break;
      names.add(found.name);
      current = found.children;
    }
    return names;
  }

  /// Insère ou met à jour [attribute] dans [object] au chemin parent [parentAttrPath].
  static BusinessObjectSpec upsertAttributeAtPath(
    BusinessObjectSpec object, {
    required List<String> parentAttrPath,
    required BusinessAttribute attribute,
  }) {
    List<BusinessAttribute> upsertRec(
      List<BusinessAttribute> list,
      List<String> remainingParentPath,
    ) {
      if (remainingParentPath.isEmpty) {
        final next = List<BusinessAttribute>.from(list);
        final idx = next.indexWhere((a) => a.id == attribute.id);
        if (idx >= 0) {
          next[idx] = attribute;
        } else {
          next.add(attribute);
        }
        return next;
      }
      final head = remainingParentPath.first;
      return [
        for (final item in list)
          if (item.id == head)
            item.copyWith(
              children: upsertRec(
                item.children,
                remainingParentPath.sublist(1),
              ),
            )
          else
            item,
      ];
    }

    return object.copyWith(
      attributes: upsertRec(object.attributes, parentAttrPath),
    );
  }

  /// Supprime l'attribut identifié par [pathIds] dans [object].
  static BusinessObjectSpec deleteAttributeAtPath(
    BusinessObjectSpec object,
    List<String> pathIds,
  ) {
    if (pathIds.isEmpty) return object;
    return object.copyWith(
      attributes: _removeAttrRec(object.attributes, pathIds),
    );
  }

  /// Remplace un objet existant par [updated] (selon `id`).
  static List<BusinessObjectSpec> replaceObject(
    List<BusinessObjectSpec> objects,
    BusinessObjectSpec updated,
  ) => [
    for (final obj in objects)
      if (obj.id == updated.id) updated else obj,
  ];

  /// Insère ou met à jour [object] dans [objects].
  static List<BusinessObjectSpec> upsertObject(
    List<BusinessObjectSpec> objects,
    BusinessObjectSpec object,
  ) {
    final next = List<BusinessObjectSpec>.from(objects);
    final idx = next.indexWhere((o) => o.id == object.id);
    if (idx >= 0) {
      next[idx] = object;
    } else {
      next.add(object);
    }
    return next;
  }

  /// Supprime l'objet [objectId] de [objects].
  static List<BusinessObjectSpec> removeObject(
    List<BusinessObjectSpec> objects,
    String objectId,
  ) => [
    for (final obj in objects)
      if (obj.id != objectId) obj,
  ];

  /// Extrait un attribut tableau [arrayAttr] (situé à [attrPath] dans [parentObject])
  /// vers un nouvel objet métier dédié relié au parent par une relation `1:N`.
  static List<BusinessObjectSpec> extractArrayToSeparateObject(
    List<BusinessObjectSpec> objects, {
    required BusinessObjectSpec parentObject,
    required List<String> attrPath,
    required BusinessAttribute arrayAttr,
  }) {
    final baseTech = singularizePascal(arrayAttr.name);
    final existingTechs = {
      for (final o in objects) o.technicalName.toLowerCase(),
    };
    var newObjTech = baseTech;
    var suffix = 2;
    while (existingTechs.contains(newObjTech.toLowerCase())) {
      newObjTech = '$baseTech$suffix';
      suffix++;
    }

    final newObjId = 'obj_${shortid.generate()}';
    final parentFkName = '${toCamel(parentObject.technicalName)}Id';
    final extractedAttributes = arrayAttr.children.isNotEmpty
        ? [
            ...arrayAttr.children,
            BusinessAttribute(
              id: 'attr_${shortid.generate()}',
              name: parentFkName,
              type: BusinessAttributeType.reference,
              required: true,
              referenceObjectId: parentObject.id,
              description: 'Référence vers ${parentObject.name}',
            ),
          ]
        : [
            BusinessAttribute(
              id: 'attr_${shortid.generate()}',
              name: 'libelle',
              type: BusinessAttributeType.string,
              required: true,
            ),
            BusinessAttribute(
              id: 'attr_${shortid.generate()}',
              name: parentFkName,
              type: BusinessAttributeType.reference,
              required: true,
              referenceObjectId: parentObject.id,
            ),
          ];

    final extractedObject = BusinessObjectSpec(
      id: newObjId,
      name: newObjTech,
      technicalName: newObjTech,
      description:
          'Objet métier dédié extrait du tableau ${parentObject.technicalName}.${arrayAttr.name} (> 200 lignes).',
      aggregateRoot: true,
      attributes: extractedAttributes,
    );

    final updatedParent = parentObject.copyWith(
      attributes: _removeAttrRec(parentObject.attributes, attrPath),
      relations: [
        ...parentObject.relations,
        BusinessRelation(
          id: 'rel_${shortid.generate()}',
          name: arrayAttr.name,
          targetObjectId: newObjId,
          cardinality: BusinessRelationCardinality.oneToMany,
          required: arrayAttr.required,
          description: arrayAttr.description,
        ),
      ],
    );

    return [
      for (final obj in objects)
        if (obj.id == updatedParent.id) updatedParent else obj,
      extractedObject,
    ];
  }

  /// Normalise tous les identifiants DSL (noms techniques, attributs, sous-attributs
  /// et relations) en assurant leur unicité dans chaque portée.
  static List<BusinessObjectSpec> normalizeAllIdentifiers(
    List<BusinessObjectSpec> objects,
  ) {
    List<BusinessAttribute> normAttrs(List<BusinessAttribute> list) {
      final used = <String>{};
      return [
        for (final attr in list)
          () {
            final base = BusinessAttribute.isValidDslIdentifier(attr.name)
                ? attr.name
                : BusinessAttribute.normalizeDslIdentifier(attr.name);
            var candidate = base;
            var suffix = 2;
            while (!used.add(candidate)) {
              candidate = '${base}_$suffix';
              suffix++;
            }
            return attr.copyWith(
              name: candidate,
              children: attr.children.isEmpty
                  ? const []
                  : normAttrs(attr.children),
            );
          }(),
      ];
    }

    return [
      for (final obj in objects)
        obj.copyWith(
          technicalName:
              BusinessAttribute.isValidDslIdentifier(obj.technicalName)
              ? obj.technicalName
              : BusinessAttribute.toPascalCaseDslIdentifier(obj.technicalName),
          attributes: normAttrs(obj.attributes),
          relations: [
            for (final rel in obj.relations)
              rel.copyWith(
                name: BusinessAttribute.isValidDslIdentifier(rel.name)
                    ? rel.name
                    : BusinessAttribute.normalizeDslIdentifier(
                        rel.name,
                        fallback: 'relation',
                      ),
              ),
          ],
        ),
    ];
  }

  /// Normalise tous les identifiants DSL de la feature active et récupère
  /// automatiquement depuis les autres features non archivées du même [project]
  /// les objets métiers référencés manquants (`referenceObjectId` / `targetObjectId`).
  static BusinessObjectAutoFixResult autoFixIdentifiersAndMissingReferences(
    SpecForgeProject project, {
    DomainCatalog? catalog,
    DateTime? now,
  }) {
    var workingProject = project;
    var hasChanges = false;

    final normalizedLocal = normalizeAllIdentifiers(
      workingProject.businessObjects,
    );
    if (!listEquals(normalizedLocal, workingProject.businessObjects)) {
      workingProject = workingProject.copyWith(
        businessObjects: normalizedLocal,
      );
      hasChanges = true;
    }

    // 1. Recherche des références et relations manquantes dans la feature active.
    final missingRefs = _collectUnresolvedReferences(
      workingProject.businessObjects,
    );
    final orderedSiblings = <SpecFeatureSpec>[
      for (final f in workingProject.allFeatures)
        if (f.id != workingProject.activeFeatureId &&
            f.effectiveStatus == SpecPortfolioStatus.validated)
          f,
      for (final f in workingProject.allFeatures)
        if (f.id != workingProject.activeFeatureId &&
            f.effectiveStatus != SpecPortfolioStatus.archived &&
            f.effectiveStatus != SpecPortfolioStatus.validated)
          f,
    ];

    final choices = <FeatureObjectSyncChoice>[];
    final queuedCandidateKeys = <String>{};
    final matchedSiblingByRefLower = <String, BusinessObjectSpec>{};

    for (final rawRef in missingRefs) {
      final refLower = rawRef.toLowerCase();
      if (matchedSiblingByRefLower.containsKey(refLower)) continue;

      // D'abord vérifier si un objet local correspond déjà via un alias (ex. ObjContact -> Contact).
      final localMatch = _findObjectMatchingRef(
        workingProject.businessObjects,
        rawRef,
      );
      if (localMatch != null) {
        matchedSiblingByRefLower[refLower] = localMatch;
        continue;
      }

      // Sinon rechercher dans les autres features non archivées du projet.
      for (final sibling in orderedSiblings) {
        final siblingMatch = _findObjectMatchingRef(
          sibling.businessObjects,
          rawRef,
        );
        if (siblingMatch == null) continue;
        matchedSiblingByRefLower[refLower] = siblingMatch;
        final dedupKey =
            '${sibling.id}::${siblingMatch.id}'.toLowerCase();
        final techDedupKey =
            'tech::${siblingMatch.technicalName.toLowerCase()}';
        if (queuedCandidateKeys.add(dedupKey) &&
            queuedCandidateKeys.add(techDedupKey)) {
          choices.add(
            FeatureObjectSyncChoice(
              sourceObjectKey: siblingMatch.id,
              sourceKind: ObjectSyncSourceKind.feature,
              sourceFeatureId: sibling.id,
              resolution: FeatureObjectSyncResolution.smartMerge,
            ),
          );
        }
        break;
      }
    }

    // 2. Importation canonique via FeatureObjectSyncEngine (préserve les baselines).
    final importedNames = <String>[];
    if (choices.isNotEmpty) {
      final syncResult = FeatureObjectSyncEngine.executeSync(
        project: workingProject,
        catalog: catalog,
        modelPreferences: workingProject.businessObjectModelPreferences,
        choices: choices,
        now: now,
      );
      if (syncResult.hasChanges) {
        workingProject = syncResult.updatedProject;
        hasChanges = true;
        final importedSet = syncResult.importedObjectIds.toSet();
        for (final obj in workingProject.businessObjects) {
          if (importedSet.contains(obj.id)) {
            importedNames.add(obj.name);
          }
        }
      }
    }

    // 3. Recâblage des références / relations vers l'ID canonique présent dans la feature active.
    var rewiredCount = 0;
    final currentObjects = workingProject.businessObjects;
    final exactIds = {for (final o in currentObjects) o.id};

    BusinessAttribute rewireAttr(BusinessAttribute attr) {
      final nextChildren = attr.children.isEmpty
          ? const <BusinessAttribute>[]
          : [for (final c in attr.children) rewireAttr(c)];
      var nextRef = attr.referenceObjectId;
      if (attr.type == BusinessAttributeType.reference &&
          nextRef.trim().isNotEmpty &&
          !exactIds.contains(nextRef.trim())) {
        final target = _resolveLocalTargetForRef(
          currentObjects,
          nextRef.trim(),
          matchedSiblingByRefLower,
        );
        if (target != null && target.id != nextRef) {
          nextRef = target.id;
          rewiredCount++;
        }
      }
      if (nextRef == attr.referenceObjectId &&
          listEquals(nextChildren, attr.children)) {
        return attr;
      }
      return attr.copyWith(
        referenceObjectId: nextRef,
        children: nextChildren,
      );
    }

    final rewiredObjects = <BusinessObjectSpec>[
      for (final obj in currentObjects)
        () {
          final nextAttrs = [for (final a in obj.attributes) rewireAttr(a)];
          final nextRels = <BusinessRelation>[
            for (final rel in obj.relations)
              () {
                final rawTarget = rel.targetObjectId.trim();
                if (rawTarget.isNotEmpty && !exactIds.contains(rawTarget)) {
                  final target = _resolveLocalTargetForRef(
                    currentObjects,
                    rawTarget,
                    matchedSiblingByRefLower,
                  );
                  if (target != null && target.id != rel.targetObjectId) {
                    rewiredCount++;
                    return rel.copyWith(targetObjectId: target.id);
                  }
                }
                return rel;
              }(),
          ];
          if (listEquals(nextAttrs, obj.attributes) &&
              listEquals(nextRels, obj.relations)) {
            return obj;
          }
          return obj.copyWith(attributes: nextAttrs, relations: nextRels);
        }(),
    ];

    if (!listEquals(rewiredObjects, workingProject.businessObjects)) {
      workingProject = workingProject.copyWith(
        businessObjects: rewiredObjects,
      );
      hasChanges = true;
    }

    // 4. S'assure que d'éventuels objets fraîchement importés ont aussi des identifiants valides.
    final finalNormalized = normalizeAllIdentifiers(
      workingProject.businessObjects,
    );
    if (!listEquals(finalNormalized, workingProject.businessObjects)) {
      workingProject = workingProject.copyWith(
        businessObjects: finalNormalized,
      );
      hasChanges = true;
    }

    // 5. Inventaire des références toujours introuvables (absentes de toutes les features).
    final unresolvedAfter = <String>[];
    void collectRemaining(
      String objTech,
      List<BusinessAttribute> attrs,
    ) {
      for (final attr in attrs) {
        if (attr.type == BusinessAttributeType.reference &&
            attr.referenceObjectId.trim().isNotEmpty &&
            workingProject.findBusinessObject(attr.referenceObjectId) == null) {
          unresolvedAfter.add(
            '$objTech.${attr.name} → ${attr.referenceObjectId}',
          );
        }
        if (attr.children.isNotEmpty) {
          collectRemaining('$objTech.${attr.name}', attr.children);
        }
      }
    }

    for (final obj in workingProject.businessObjects) {
      collectRemaining(obj.technicalName, obj.attributes);
      for (final rel in obj.relations) {
        if (rel.targetObjectId.trim().isNotEmpty &&
            workingProject.findBusinessObject(rel.targetObjectId) == null) {
          unresolvedAfter.add(
            '${obj.technicalName}.${rel.name} → ${rel.targetObjectId}',
          );
        }
      }
    }

    return BusinessObjectAutoFixResult(
      project: workingProject,
      importedObjectNames: importedNames,
      rewiredReferenceCount: rewiredCount,
      unresolvedReferences: unresolvedAfter,
      hasChanges: hasChanges,
    );
  }

  static List<String> _collectUnresolvedReferences(
    List<BusinessObjectSpec> objects,
  ) {
    final localKeysLower = <String>{};
    for (final obj in objects) {
      localKeysLower
        ..add(obj.id.toLowerCase())
        ..add(obj.technicalName.toLowerCase())
        ..add(obj.name.toLowerCase());
    }

    final unresolved = <String>[];
    final seenLower = <String>{};

    void addIfUnresolved(String rawRef) {
      final clean = rawRef.trim();
      if (clean.isEmpty) return;
      final lower = clean.toLowerCase();
      if (localKeysLower.contains(lower)) return;
      if (seenLower.add(lower)) {
        unresolved.add(clean);
      }
    }

    void walkAttrs(List<BusinessAttribute> attrs) {
      for (final attr in attrs) {
        if (attr.type == BusinessAttributeType.reference) {
          addIfUnresolved(attr.referenceObjectId);
        }
        if (attr.children.isNotEmpty) {
          walkAttrs(attr.children);
        }
      }
    }

    for (final obj in objects) {
      walkAttrs(obj.attributes);
      for (final rel in obj.relations) {
        addIfUnresolved(rel.targetObjectId);
      }
    }
    return unresolved;
  }

  static BusinessObjectSpec? _resolveLocalTargetForRef(
    List<BusinessObjectSpec> localObjects,
    String rawRef,
    Map<String, BusinessObjectSpec> matchedSiblingByRefLower,
  ) {
    final direct = _findObjectMatchingRef(localObjects, rawRef);
    if (direct != null) return direct;
    final siblingObj = matchedSiblingByRefLower[rawRef.toLowerCase()];
    if (siblingObj == null) return null;
    for (final obj in localObjects) {
      if (obj.id == siblingObj.id) return obj;
    }
    for (final obj in localObjects) {
      if (obj.technicalName.toLowerCase() ==
          siblingObj.technicalName.toLowerCase()) {
        return obj;
      }
    }
    return null;
  }

  static BusinessObjectSpec? _findObjectMatchingRef(
    List<BusinessObjectSpec> objects,
    String rawRef,
  ) {
    final clean = rawRef.trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();

    for (final obj in objects) {
      if (obj.id.toLowerCase() == lower) return obj;
    }
    for (final obj in objects) {
      if (obj.technicalName.toLowerCase() == lower ||
          obj.name.toLowerCase() == lower) {
        return obj;
      }
    }

    // Gère les références normalisées en PascalCase issues d'un ID (`obj_contact` -> `ObjContact`).
    final stripped = _stripObjPrefix(clean);
    final strippedPascal = _pascalKey(stripped);
    final fullPascal = _pascalKey(clean);
    for (final obj in objects) {
      if (_pascalKey(obj.id) == fullPascal) {
        return obj;
      }
      if (strippedPascal.isNotEmpty &&
          (_pascalKey(obj.technicalName) == strippedPascal ||
              _pascalKey(obj.name) == strippedPascal)) {
        return obj;
      }
    }
    return null;
  }

  static String _stripObjPrefix(String raw) {
    final snakePrefix = RegExp(r'^obj_(.+)$', caseSensitive: false)
        .firstMatch(raw);
    if (snakePrefix != null) {
      return snakePrefix.group(1)!;
    }
    final pascalPrefix = RegExp(r'^Obj([A-Z].*)$').firstMatch(raw);
    if (pascalPrefix != null) {
      return pascalPrefix.group(1)!;
    }
    return raw;
  }

  static String _pascalKey(String input) {
    final words = input
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((w) => w.isNotEmpty);
    return words.map((w) => w.toLowerCase()).join();
  }

  /// Filtre récursivement les nœuds d'arbre `SuperTreeView` selon [query].
  static List<Map<String, Object?>> filterTreeNodes(
    List<Map<String, Object?>> nodes,
    String query,
  ) {
    final lowerQuery = query.trim().toLowerCase();
    if (lowerQuery.isEmpty) return nodes;
    final result = <Map<String, Object?>>[];
    for (final node in nodes) {
      final name = ((node['displayName'] as String?) ?? '').toLowerCase();
      final type = ((node['displayType'] as String?) ?? '').toLowerCase();
      final attrType = ((node['attrType'] as String?) ?? '').toLowerCase();
      final selfMatches =
          name.contains(lowerQuery) ||
          type.contains(lowerQuery) ||
          attrType.contains(lowerQuery);
      final rawChildren = node['children'];
      final children = rawChildren is List
          ? [
              for (final c in rawChildren)
                if (c is Map<String, Object?>) c,
            ]
          : const <Map<String, Object?>>[];
      final filteredChildren = filterTreeNodes(children, lowerQuery);
      if (selfMatches) {
        result.add(node);
      } else if (filteredChildren.isNotEmpty) {
        result.add(<String, Object?>{
          ...node,
          'children': filteredChildren,
        });
      }
    }
    return result;
  }

  /// Déplie dans [nodes] les objets référencés : chaque nœud de référence ou de
  /// relation reçoit pour enfants les attributs de l'objet visé, pris dans
  /// [rootNodes] (toutes les racines de `buildTreeNodes`).
  ///
  /// Un objet déjà ouvert plus haut ([openObjectIds]) n'est pas redéplié : une
  /// référence circulaire s'arrête là.
  static List<Map<String, Object?>> expandReferencedNodes(
    List<Map<String, Object?>> nodes, {
    required List<Map<String, Object?>> rootNodes,
    required Set<String> openObjectIds,
  }) {
    final rootsByName = <Object?, Map<String, Object?>>{
      for (final root in rootNodes) root['name']: root,
    };
    List<Map<String, Object?>> childrenOf(Map<String, Object?>? node) => [
      if (node?['children'] case final List<Object?> children)
        ...children.whereType<Map<String, Object?>>(),
    ];

    List<Map<String, Object?>> expand(
      List<Map<String, Object?>> level,
      Set<String> open,
      String idPrefix,
    ) => [
      for (final node in level)
        () {
          final id = '$idPrefix${node['id']}';
          var children = childrenOf(node);
          var nextOpen = open;
          final isLink =
              node['attrType'] == BusinessAttributeType.reference.name ||
              '${node['relationId'] ?? ''}'.isNotEmpty;
          if (isLink) {
            final target = rootsByName[node['type']];
            final targetId = '${target?['objectId'] ?? ''}';
            if (target != null && !open.contains(targetId)) {
              children = [
                for (final child in childrenOf(target))
                  // Un objet vide porte un champ `id` fictif, sans identifiant.
                  if ('${child['attributeId'] ?? ''}'.isNotEmpty ||
                      '${child['relationId'] ?? ''}'.isNotEmpty)
                    child,
              ];
              nextOpen = {...open, targetId};
            }
          }
          return <String, Object?>{
            ...node,
            'id': id,
            if (children.isNotEmpty)
              'children': expand(children, nextOpen, isLink ? '$id/' : idPrefix),
          };
        }(),
    ];

    return expand(nodes, openObjectIds, '');
  }

  /// Parse une source YAML « JSON Schemas Light » vers une liste d'objets métiers
  /// en conservant les métadonnées des objets [existing].
  static List<BusinessObjectSpec> applyYamlSource(
    String yamlSource, {
    List<BusinessObjectSpec> existing = const <BusinessObjectSpec>[],
  }) => SpecSchemaDslBridge.fromYamlLight(yamlSource, existing: existing);

  static List<BusinessAttribute> _removeAttrRec(
    List<BusinessAttribute> list,
    List<String> remaining,
  ) {
    if (remaining.length == 1) {
      return list.where((a) => a.id != remaining.first).toList();
    }
    final head = remaining.first;
    return [
      for (final attr in list)
        if (attr.id == head)
          attr.copyWith(
            children: _removeAttrRec(attr.children, remaining.sublist(1)),
          )
        else
          attr,
    ];
  }
}
