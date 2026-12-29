/// Synchroniseur incrémental sur disque d'un dossier d'audit `reverse-spec/`
/// depuis un [SpecForgeProject] et un [DomainCatalog]
/// ([ReverseSpecDiskSyncService], [ReverseSpecDiskSyncResult]).
///
/// Préserve les preuves (`evidence`), la couverture (`coverage`), les questions
/// ouvertes (`openQuestions`) et les flux/BDD existants tout en répercutant
/// les règles de gestion (`RG-xxx`), objets métier et termes de lexique.
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/reverse_spec_bundle.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_lexicon.dart';
import 'reverse_spec_attribute_catalog.dart';
import 'reverse_spec_project_importer.dart';

/// Résultat d'une synchronisation incrémentale sur un dossier `reverse-spec/`.
@immutable
class ReverseSpecDiskSyncResult {
  /// Construit un résultat de synchronisation `reverse-spec/`.
  ReverseSpecDiskSyncResult({
    required this.directoryPath,
    required List<String> updatedFiles,
    this.rulesAdded = 0,
    this.rulesUpdated = 0,
    this.rulesRemoved = 0,
    this.objectsUpdated = 0,
    this.glossaryTermsAdded = 0,
    this.glossaryTermsUpdated = 0,
    List<String> warnings = const <String>[],
  }) : updatedFiles = List<String>.unmodifiable(updatedFiles),
       warnings = List<String>.unmodifiable(warnings);

  /// Chemin du dossier `reverse-spec/` synchronisé.
  final String directoryPath;

  /// Chemins relatifs des fichiers JSON écrits ou modifiés.
  final List<String> updatedFiles;

  /// Nombre de règles ajoutées dans les fichiers JSON.
  final int rulesAdded;

  /// Nombre de règles existantes mises à jour.
  final int rulesUpdated;

  /// Nombre de règles supprimées (ex. après suppression explicite).
  final int rulesRemoved;

  /// Nombre d'objets métier mis à jour.
  final int objectsUpdated;

  /// Nombre de termes ajoutés dans `bdd/glossary.json`.
  final int glossaryTermsAdded;

  /// Nombre de termes mis à jour dans `bdd/glossary.json`.
  final int glossaryTermsUpdated;

  /// Avertissements non bloquants rencontrés pendant la synchronisation.
  final List<String> warnings;
}

/// Synchronise sur disque les fichiers JSON d'un dossier `reverse-spec/`
/// à partir de l'état courant du [SpecForgeProject] (et du [DomainCatalog]).
abstract final class ReverseSpecDiskSyncService {
  /// Met à jour incrémentalement les fichiers JSON du dossier [directoryPath]
  /// depuis [project] (et optionnellement [catalog]).
  ///
  /// - Si [removedRuleCodes] est renseigné, les règles correspondantes sont
  ///   retirées des fichiers `bounded-contexts/*.json` et `index.json`.
  /// - Si [targetRuleCodes] est non vide, seules ces règles sont créées/mises
  ///   à jour (pratique lors d'un `upsert_spec_business_rule` unitaire).
  /// - Lorsque [createIfMissing] vaut `true` et que `index.json` n'existe pas
  ///   encore, initialise une structure `reverse-spec/` valide minimale.
  static Future<ReverseSpecDiskSyncResult> syncDirectory({
    required String directoryPath,
    required SpecForgeProject project,
    DomainCatalog? catalog,
    Set<String> targetRuleCodes = const <String>{},
    Set<String> removedRuleCodes = const <String>{},
    bool syncObjects = true,
    bool syncGlossary = true,
    bool createIfMissing = false,
  }) async {
    final trimmed = directoryPath.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('directoryPath requis pour la synchronisation.');
    }
    var rootDir = Directory(trimmed);
    final asFile = File(trimmed);
    if (asFile.existsSync()) {
      rootDir = asFile.parent;
    }
    if (!rootDir.existsSync()) {
      if (!createIfMissing) {
        throw FormatException('Dossier reverse-spec introuvable : $trimmed');
      }
      rootDir.createSync(recursive: true);
    }

    final sep = Platform.pathSeparator;
    final indexFile = File('${rootDir.path}${sep}index.json');
    if (!indexFile.existsSync() && !createIfMissing) {
      throw FormatException(
        'Fichier index.json introuvable dans « ${rootDir.path} ».',
      );
    }

    final warnings = <String>[];
    final updatedFiles = <String>[];
    var rulesAdded = 0;
    var rulesUpdated = 0;
    var rulesRemoved = 0;
    var objectsUpdated = 0;
    var glossaryTermsAdded = 0;
    var glossaryTermsUpdated = 0;

    // 1) Initialiser si absent et createIfMissing == true
    if (!indexFile.existsSync() && createIfMissing) {
      await _initializeMinimalStructure(
        rootDir: rootDir,
        project: project,
        catalog: catalog,
      );
      updatedFiles.add('index.json');
      updatedFiles.add('bounded-contexts/${_slugify(project.name)}.json');
      updatedFiles.add('bdd/glossary.json');
    }

    // 2) Charger index.json et découvrir les fichiers bounded-contexts/*.json
    final indexJson = _readJsonMap(indexFile) ?? <String, Object?>{};
    final bcDir = Directory('${rootDir.path}${sep}bounded-contexts');
    final bcFiles = <File>[
      if (bcDir.existsSync())
        for (final entity in bcDir.listSync(followLinks: false))
          if (entity is File && entity.path.toLowerCase().endsWith('.json'))
            entity,
    ]..sort((a, b) => a.path.compareTo(b.path));

    final bcMapsByRelPath = <String, Map<String, Object?>>{};
    for (final file in bcFiles) {
      final rel = 'bounded-contexts/${_fileName(file.path)}';
      final parsed = _readJsonMap(file);
      if (parsed != null) {
        bcMapsByRelPath[rel] = parsed;
      } else {
        warnings.add('Fichier JSON illisible ignoré : $rel');
      }
    }

    // Construire l'index de toutes les règles & objets du projet
    final allProjectRules = <BusinessRuleSpec>[];
    final allProjectObjects = <BusinessObjectSpec>[];
    final seenRuleKeys = <String>{};
    // Noms des objets de toutes les features qui portent la règle.
    final objectNamesByRuleKey = <String, Set<String>>{};
    for (final feat in project.allFeatures) {
      for (final obj in feat.businessObjects) {
        allProjectObjects.add(obj);
      }
      for (final rule in feat.businessRules) {
        final dedupKey = _ruleKey(rule);
        objectNamesByRuleKey.putIfAbsent(dedupKey, () => <String>{}).addAll([
          for (final obj in feat.businessObjects) ...[
            obj.technicalName.trim().toLowerCase(),
            obj.name.trim().toLowerCase(),
          ],
        ]);
        if (seenRuleKeys.add(dedupKey)) {
          allProjectRules.add(rule);
        } else {
          // Une règle transverse a, dans chaque feature, ses propres liens.
          final first = allProjectRules.indexWhere(
            (r) => _ruleKey(r) == dedupKey,
          );
          allProjectRules[first] = allProjectRules[first].copyWith(
            targetObjectIds: {
              ...allProjectRules[first].targetObjectIds,
              ...rule.targetObjectIds,
            }.toList(),
          );
        }
      }
    }
    final projectObjectById = <String, BusinessObjectSpec>{
      for (final o in allProjectObjects) o.id: o,
    };

    final targetCodesLower = {
      for (final c in targetRuleCodes)
        if (c.trim().isNotEmpty) c.trim().toLowerCase(),
    };
    final removedCodesLower = {
      for (final c in removedRuleCodes)
        if (c.trim().isNotEmpty) c.trim().toLowerCase(),
    };

    // 3) Suppression explicite de règles dans index.json (macroBusinessRules) et bounded-contexts/*.json
    var indexModified = false;
    if (removedCodesLower.isNotEmpty) {
      final macroRaw = indexJson['macroBusinessRules'];
      if (macroRaw is List) {
        final beforeLen = macroRaw.length;
        final filtered = <Object?>[
          for (final item in macroRaw)
            if (!(item is Map &&
                removedCodesLower.contains(
                  _str(item['code']).toLowerCase(),
                )))
              item,
        ];
        if (filtered.length != beforeLen) {
          indexJson['macroBusinessRules'] = filtered;
          rulesRemoved += beforeLen - filtered.length;
          indexModified = true;
        }
      }
      for (final entry in bcMapsByRelPath.entries) {
        final bcMap = entry.value;
        final rulesRaw = bcMap['businessRules'];
        if (rulesRaw is! List) continue;
        final beforeLen = rulesRaw.length;
        final removedIds = <String>{};
        final filtered = <Object?>[];
        for (final item in rulesRaw) {
          if (item is Map &&
              removedCodesLower.contains(_str(item['code']).toLowerCase())) {
            final rid = _str(item['id']);
            if (rid.isNotEmpty) removedIds.add(rid);
          } else {
            filtered.add(item);
          }
        }
        if (filtered.length != beforeLen) {
          bcMap['businessRules'] = filtered;
          rulesRemoved += beforeLen - filtered.length;
          if (removedIds.isNotEmpty && bcMap['eventStormings'] is List) {
            _pruneRuleIdsFromEventStorming(
              bcMap['eventStormings'] as List,
              removedIds,
            );
          }
          await _writeJsonFile(
            File('${rootDir.path}$sep${entry.key.replaceAll('/', sep)}'),
            bcMap,
          );
          if (!updatedFiles.contains(entry.key)) updatedFiles.add(entry.key);
        }
      }
    }

    // 4) Mise à jour / ajout des règles & objets dans bounded-contexts/*.json et macroBusinessRules
    final rulesToSync = targetCodesLower.isEmpty
        ? allProjectRules
        : allProjectRules
              .where((r) => targetCodesLower.contains(r.code.trim().toLowerCase()))
              .toList(growable: false);

    final allDiskObjects = <Object?>[
      for (final bcMap in bcMapsByRelPath.values)
        if (bcMap['businessObjects'] case final List<Object?> objects)
          ...objects,
    ];
    bool isFeatureObject(BusinessRuleSpec rule, String diskId) {
      final names = objectNamesByRuleKey[_ruleKey(rule)] ?? const <String>{};
      return allDiskObjects.whereType<Map<Object?, Object?>>().any(
        (o) =>
            _str(o['id']) == diskId &&
            (names.contains(_str(o['name']).toLowerCase()) ||
                _strList(
                  o['technicalNames'],
                ).any((t) => names.contains(t.toLowerCase()))),
      );
    }

    // Suivre quelles règles ont trouvé une correspondance existante sur disque
    final matchedRuleKeys = <String>{};
    final macroRaw = indexJson['macroBusinessRules'];
    if (macroRaw is List) {
      for (var i = 0; i < macroRaw.length; i++) {
        final item = macroRaw[i];
        if (item is! Map) continue;
        final itemMap = Map<String, Object?>.from(
          item.map((k, v) => MapEntry(k.toString(), v)),
        );
        final itemCodeLower = _str(itemMap['code']).toLowerCase();
        final match = rulesToSync.where(
          (r) =>
              (itemCodeLower.isNotEmpty &&
                  r.code.trim().toLowerCase() == itemCodeLower) ||
              r.id == _str(itemMap['id']),
        ).firstOrNull;
        if (match != null) {
          matchedRuleKeys.add(match.id);
          final updated = _mergeRuleIntoReverseJson(
            existing: itemMap,
            rule: match,
            projectObjectById: projectObjectById,
            diskObjectsList: allDiskObjects,
            isFeatureObject: isFeatureObject,
          );
          if (!_jsonEquals(itemMap, updated)) {
            macroRaw[i] = updated;
            rulesUpdated++;
            indexModified = true;
          }
        }
      }
    }

    final dirtyBcRelPaths = <String>{};
    final technicalNameById = {
      for (final o in allProjectObjects) o.id: o.technicalName,
    };
    // Identifiant disque de chaque nom : `id`, nom métier ou nom technique.
    final diskIdByName = <String, String>{};
    for (final bcMap in bcMapsByRelPath.values) {
      final objects = bcMap['businessObjects'];
      if (objects is! List) continue;
      for (final raw in objects.whereType<Map<Object?, Object?>>()) {
        final id = _str(raw['id']);
        for (final name in [
          id,
          _str(raw['name']),
          ..._strList(raw['technicalNames']),
        ]) {
          if (name.isNotEmpty) {
            diskIdByName.putIfAbsent(name.toLowerCase(), () => id);
          }
        }
      }
    }
    // Champs des objets que l'import a intégrés à leur parent, par `id` disque.
    final foldedAttributes = <String, List<BusinessAttribute>>{};
    for (final entry in bcMapsByRelPath.entries) {
      final bcMap = entry.value;
      var bcDirty = false;
      final diskObjectsList = bcMap['businessObjects'] is List
          ? bcMap['businessObjects'] as List
          : <Object?>[];

      if (syncObjects) {
        for (var i = 0; i < diskObjectsList.length; i++) {
          final rawObj = diskObjectsList[i];
          if (rawObj is! Map) continue;
          final objMap = Map<String, Object?>.from(
            rawObj.map((k, v) => MapEntry(k.toString(), v)),
          );
          final diskTechs = {
            for (final t in _strList(objMap['technicalNames']))
              t.toLowerCase(),
          };
          final diskName = _str(objMap['name']).toLowerCase();
          final matchedObj = allProjectObjects.where((o) {
            final tech = o.technicalName.trim().toLowerCase();
            final name = o.name.trim().toLowerCase();
            return (tech.isNotEmpty && diskTechs.contains(tech)) ||
                (name.isNotEmpty && name == diskName);
          }).firstOrNull;
          if (matchedObj != null) {
            final nextObj = _mergeObjectIntoReverseJson(
              objMap,
              matchedObj,
              technicalNameById: technicalNameById,
              diskIdByName: diskIdByName,
              foldedAttributes: foldedAttributes,
            );
            if (!_jsonEquals(objMap, nextObj)) {
              diskObjectsList[i] = nextObj;
              objectsUpdated++;
              bcDirty = true;
            }
          }
        }
      }

      final rulesRaw = bcMap['businessRules'] is List
          ? bcMap['businessRules'] as List
          : <Object?>[];
      if (bcMap['businessRules'] is! List && rulesRaw.isNotEmpty) {
        bcMap['businessRules'] = rulesRaw;
      }
      for (var i = 0; i < rulesRaw.length; i++) {
        final rawRule = rulesRaw[i];
        if (rawRule is! Map) continue;
        final ruleMap = Map<String, Object?>.from(
          rawRule.map((k, v) => MapEntry(k.toString(), v)),
        );
        final ruleCodeLower = _str(ruleMap['code']).toLowerCase();
        final match = rulesToSync.where(
          (r) =>
              (ruleCodeLower.isNotEmpty &&
                  r.code.trim().toLowerCase() == ruleCodeLower) ||
              r.id == _str(ruleMap['id']),
        ).firstOrNull;
        if (match != null) {
          matchedRuleKeys.add(match.id);
          final updated = _mergeRuleIntoReverseJson(
            existing: ruleMap,
            rule: match,
            projectObjectById: projectObjectById,
            diskObjectsList: [...diskObjectsList, ...allDiskObjects],
            isFeatureObject: isFeatureObject,
          );
          if (!_jsonEquals(ruleMap, updated)) {
            rulesRaw[i] = updated;
            rulesUpdated++;
            bcDirty = true;
          }
        }
      }

      if (bcDirty) {
        dirtyBcRelPaths.add(entry.key);
      }
    }

    // Un objet intégré à son parent reste décrit par sa propre entrée du
    // dossier : y reporter les champs modifiés dans le projet.
    final writtenFolds = <String>{};
    while (foldedAttributes.keys.any((id) => !writtenFolds.contains(id))) {
      final id = foldedAttributes.keys.firstWhere(
        (id) => !writtenFolds.contains(id),
      );
      writtenFolds.add(id);
      for (final entry in bcMapsByRelPath.entries) {
        final objects = entry.value['businessObjects'];
        if (objects is! List) continue;
        for (var i = 0; i < objects.length; i++) {
          final raw = objects[i];
          if (raw is! Map || _str(raw['id']) != id) continue;
          final names = {
            _str(raw['name']).toLowerCase(),
            for (final t in _strList(raw['technicalNames'])) t.toLowerCase(),
          };
          // Toujours nommé dans une autre feature : cette version fait foi.
          if (allProjectObjects.any(
            (o) =>
                names.contains(o.technicalName.trim().toLowerCase()) ||
                names.contains(o.name.trim().toLowerCase()),
          )) {
            continue;
          }
          final current = Map<String, Object?>.from(
            raw.map((k, v) => MapEntry(k.toString(), v)),
          );
          final next = Map<String, Object?>.from(current)
            ..['attributes'] = _attributesToReverseJson(
              foldedAttributes[id]!,
              technicalNameById: technicalNameById,
              existing: current['attributes'],
              refIdOf: _refIdResolver(current, diskIdByName),
              foldedAttributes: foldedAttributes,
            );
          if (!_jsonEquals(current, next)) {
            objects[i] = next;
            objectsUpdated++;
            dirtyBcRelPaths.add(entry.key);
          }
        }
      }
    }

    // Ajouter les nouvelles règles non encore présentes sur disque dans le BC
    // correspondant (par objet cible ou dans le premier BC disponible).
    final unmatchedRules = rulesToSync
        .where((r) => !matchedRuleKeys.contains(r.id))
        .toList(growable: false);
    if (unmatchedRules.isNotEmpty && bcMapsByRelPath.isNotEmpty) {
      for (final rule in unmatchedRules) {
        final targetEntry = _pickBestContextFileForRule(
          bcMapsByRelPath: bcMapsByRelPath,
          rule: rule,
          projectObjectById: projectObjectById,
        );
        final bcMap = targetEntry.value;
        final rulesList = bcMap['businessRules'] is List
            ? bcMap['businessRules'] as List
            : (bcMap['businessRules'] = <Object?>[]);
        final diskObjectsList = bcMap['businessObjects'] is List
            ? bcMap['businessObjects'] as List
            : const <Object?>[];
        rulesList.add(
          _buildNewRuleReverseJson(
            rule: rule,
            projectObjectById: projectObjectById,
            diskObjectsList: [...diskObjectsList, ...allDiskObjects],
          ),
        );
        rulesAdded++;
        dirtyBcRelPaths.add(targetEntry.key);
      }
    }

    for (final rel in dirtyBcRelPaths) {
      final bcMap = bcMapsByRelPath[rel]!;
      await _writeJsonFile(
        File('${rootDir.path}$sep${rel.replaceAll('/', sep)}'),
        bcMap,
      );
      if (!updatedFiles.contains(rel)) updatedFiles.add(rel);
    }

    // 5) Glossaire BDD (`bdd/glossary.json`)
    if (syncGlossary && project.lexicon.terms.isNotEmpty) {
      final glossaryRel = 'bdd/glossary.json';
      final glossaryFile = File(
        '${rootDir.path}${sep}bdd${sep}glossary.json',
      );
      if (glossaryFile.existsSync()) {
        final glossaryMap = _readJsonMap(glossaryFile) ?? <String, Object?>{};
        final termsRaw = glossaryMap['terms'] is List
            ? glossaryMap['terms'] as List
            : (glossaryMap['terms'] = <Object?>[]);
        var glossaryDirty = false;
        var maxOrder = 0;
        for (final t in termsRaw) {
          if (t is Map && t['discoveryOrder'] is num) {
            final ord = (t['discoveryOrder'] as num).toInt();
            if (ord > maxOrder) maxOrder = ord;
          }
        }
        for (final term in project.lexicon.terms) {
          final termLower = term.term.trim().toLowerCase();
          if (termLower.isEmpty) continue;
          var foundIdx = -1;
          for (var i = 0; i < termsRaw.length; i++) {
            final raw = termsRaw[i];
            if (raw is Map &&
                _str(raw['term']).toLowerCase() == termLower) {
              foundIdx = i;
              break;
            }
          }
          if (foundIdx >= 0) {
            final existingMap = Map<String, Object?>.from(
              (termsRaw[foundIdx] as Map).map((k, v) => MapEntry(k.toString(), v)),
            );
            final nextMap = _mergeGlossaryTermIntoReverseJson(
              existingMap,
              term,
            );
            if (!_jsonEquals(existingMap, nextMap)) {
              termsRaw[foundIdx] = nextMap;
              glossaryTermsUpdated++;
              glossaryDirty = true;
            }
          } else {
            maxOrder++;
            termsRaw.add(
              <String, Object?>{
                'id': 'term-${_slugify(term.term)}',
                'kind': 'concept',
                'term': term.term.trim(),
                if (term.codeTerm.trim().isNotEmpty)
                  'codeTerm': term.codeTerm.trim(),
                'definition': term.definition.trim(),
                'discoveryOrder': maxOrder,
                if (term.synonyms.isNotEmpty)
                  'aliasesFoundInCode': term.synonyms,
                'assessment': 'observed',
              },
            );
            glossaryTermsAdded++;
            glossaryDirty = true;
          }
        }
        if (glossaryDirty) {
          await _writeJsonFile(glossaryFile, glossaryMap);
          if (!updatedFiles.contains(glossaryRel)) {
            updatedFiles.add(glossaryRel);
          }
        }
      }
    }

    // 6) Mettre à jour audit.generatedAt dans index.json si des modifications ont eu lieu
    if (indexModified || updatedFiles.isNotEmpty) {
      final auditMap = indexJson['audit'] is Map
          ? Map<String, Object?>.from(
              (indexJson['audit'] as Map).map((k, v) => MapEntry(k.toString(), v)),
            )
          : <String, Object?>{};
      auditMap['generatedAt'] = DateTime.now().toUtc().toIso8601String();
      indexJson['audit'] = auditMap;
      await _writeJsonFile(indexFile, indexJson);
      if (!updatedFiles.contains('index.json')) updatedFiles.add('index.json');
    }

    return ReverseSpecDiskSyncResult(
      directoryPath: rootDir.path,
      updatedFiles: updatedFiles,
      rulesAdded: rulesAdded,
      rulesUpdated: rulesUpdated,
      rulesRemoved: rulesRemoved,
      objectsUpdated: objectsUpdated,
      glossaryTermsAdded: glossaryTermsAdded,
      glossaryTermsUpdated: glossaryTermsUpdated,
      warnings: warnings,
    );
  }

  static Future<void> _initializeMinimalStructure({
    required Directory rootDir,
    required SpecForgeProject project,
    DomainCatalog? catalog,
  }) async {
    final sep = Platform.pathSeparator;
    final slug = _slugify(project.name);
    final bcId = 'bc-$slug';
    final initId = 'init-$slug';

    Directory('${rootDir.path}${sep}bounded-contexts').createSync(
      recursive: true,
    );
    Directory('${rootDir.path}${sep}bdd').createSync(recursive: true);

    final indexJson = <String, Object?>{
      'format': 'super_spec_forge.reverse_spec.index',
      'schemaVersion': '2.0',
      'audit': <String, Object?>{
        'repository': project.name,
        'revision': 'local',
        'outputDirectory': _fileName(rootDir.path),
        'status': 'complete',
        'executionMode': 'sequential',
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'summary': project.vision.problemStatement.trim().isNotEmpty
            ? project.vision.problemStatement.trim()
            : 'Synchronisé depuis le projet SuperSpecForge « ${project.name} ».',
      },
      'manifest': <String, Object?>{
        'boundedContextFiles': <Map<String, Object?>>[
          <String, Object?>{
            'boundedContextId': bcId,
            'path': 'bounded-contexts/$slug.json',
            'bddPath': 'bdd/$slug.bdd.json',
            'status': 'complete',
          },
        ],
        'bddFiles': <String, Object?>{
          'glossaryPath': 'bdd/glossary.json',
          'stepCatalogPath': 'bdd/step-catalog.json',
        },
      },
      'domains': <Map<String, Object?>>[
        if (catalog != null && catalog.domains.isNotEmpty)
          for (final d in catalog.domains)
            <String, Object?>{
              'id': d.id,
              'name': d.name,
              if (d.description.isNotEmpty) 'description': d.description,
            }
        else
          <String, Object?>{'id': 'dom-$slug', 'name': project.name},
      ],
      'initiatives': <Map<String, Object?>>[
        for (final init in project.initiatives)
          <String, Object?>{
            'id': init.id,
            'name': init.name,
            'description': init.description,
          },
        if (project.initiatives.isEmpty)
          <String, Object?>{'id': initId, 'name': project.name},
      ],
      'boundedContexts': <Map<String, Object?>>[
        <String, Object?>{
          'id': bcId,
          'slug': slug,
          'name': project.name,
          'contextFilePath': 'bounded-contexts/$slug.json',
          'bddFilePath': 'bdd/$slug.bdd.json',
          'status': 'complete',
        },
      ],
      'macroBusinessRules': <Object?>[],
      'openQuestions': <Object?>[],
      'evidence': <Object?>[],
    };

    final contextJson = <String, Object?>{
      'boundedContextId': bcId,
      'slug': slug,
      'status': 'complete',
      'features': <Map<String, Object?>>[
        for (final feat in project.allFeatures)
          <String, Object?>{
            'id': feat.id,
            'name': feat.name,
            'initiativeId': initId,
            'description': feat.description,
          },
      ],
      'businessObjects': <Map<String, Object?>>[
        for (final feat in project.allFeatures)
          for (final obj in feat.businessObjects)
            <String, Object?>{
              'id': obj.id,
              'name': obj.name,
              'technicalNames': <String>[obj.technicalName],
              'kind': obj.aggregateRoot
                  ? 'aggregateRoot'
                  : (obj.valueObject ? 'valueObject' : 'entity'),
              'description': obj.description,
              'attributes': _attributesToReverseJson(
                obj.attributes,
                technicalNameById: {
                  for (final o in feat.businessObjects) o.id: o.technicalName,
                },
              ),
              ..._lifecycleToReverseJson(obj, const <String, Object?>{}),
              if (obj.relations.isNotEmpty)
                'relations': [
                  for (final r in obj.relations)
                    <String, Object?>{
                      'targetObjectId': r.targetObjectId,
                      'name': r.name,
                      'cardinality': r.cardinality.name,
                      'required': r.required,
                      'description': r.description,
                    },
                ],
              'assessment': 'observed',
            },
      ],
      'businessRules': <Object?>[],
      'openQuestions': <Object?>[],
      'evidence': <Object?>[],
    };

    final glossaryJson = <String, Object?>{
      'terms': <Object?>[],
      'openQuestions': <Object?>[],
      'evidence': <Object?>[],
    };

    await _writeJsonFile(File('${rootDir.path}${sep}index.json'), indexJson);
    await _writeJsonFile(
      File('${rootDir.path}${sep}bounded-contexts$sep$slug.json'),
      contextJson,
    );
    await _writeJsonFile(
      File('${rootDir.path}${sep}bdd${sep}glossary.json'),
      glossaryJson,
    );
  }

  static MapEntry<String, Map<String, Object?>> _pickBestContextFileForRule({
    required Map<String, Map<String, Object?>> bcMapsByRelPath,
    required BusinessRuleSpec rule,
    required Map<String, BusinessObjectSpec> projectObjectById,
  }) {
    if (bcMapsByRelPath.length == 1) {
      return bcMapsByRelPath.entries.first;
    }
    final targetTechsLower = <String>{
      for (final ref in rule.targetObjectIds)
        if (projectObjectById[ref] case final obj?)
          obj.technicalName.trim().toLowerCase()
        else
          ref.trim().toLowerCase(),
    };
    for (final entry in bcMapsByRelPath.entries) {
      final objects = entry.value['businessObjects'];
      if (objects is! List) continue;
      for (final o in objects) {
        if (o is! Map) continue;
        final id = _str(o['id']).toLowerCase();
        final name = _str(o['name']).toLowerCase();
        final techs = {for (final t in _strList(o['technicalNames'])) t.toLowerCase()};
        if (targetTechsLower.contains(id) ||
            targetTechsLower.contains(name) ||
            techs.any(targetTechsLower.contains)) {
          return entry;
        }
      }
    }
    return bcMapsByRelPath.entries.first;
  }

  /// Clé d'une règle, commune aux features qui la portent.
  static String _ruleKey(BusinessRuleSpec rule) {
    final code = rule.code.trim().toLowerCase();
    return code.isEmpty ? rule.id : '$code|${rule.title.trim().toLowerCase()}';
  }

  static Map<String, Object?> _mergeRuleIntoReverseJson({
    required Map<String, Object?> existing,
    required BusinessRuleSpec rule,
    required Map<String, BusinessObjectSpec> projectObjectById,
    required List<Object?> diskObjectsList,
    required bool Function(BusinessRuleSpec rule, String diskId)
    isFeatureObject,
  }) {
    final next = Map<String, Object?>.from(existing);
    next['code'] = rule.code.trim().isNotEmpty ? rule.code.trim() : next['code'];
    next['title'] = rule.title.trim();
    next['category'] = rule.category.name;
    next['priority'] = rule.priority.name;
    if (rule.description.trim().isNotEmpty) {
      next['description'] = rule.description.trim();
    }
    if (rule.trigger.trim().isNotEmpty) next['trigger'] = rule.trigger.trim();
    if (rule.condition.trim().isNotEmpty) {
      next['condition'] = rule.condition.trim();
    }
    if (rule.effect.trim().isNotEmpty) next['effect'] = rule.effect.trim();
    if (rule.errorMessage.trim().isNotEmpty) {
      next['errorMessage'] = rule.errorMessage.trim();
    }
    if (rule.targetAttributes.isNotEmpty) {
      next['targetAttributes'] = rule.targetAttributes;
    }
    final resolvedTargets = _resolveTargetObjectIds(
      rule: rule,
      projectObjectById: projectObjectById,
      diskObjectsList: diskObjectsList,
    );
    // La règle ne connaît que les objets de sa feature : un lien du dossier vers
    // un autre objet n'a pas été retiré par l'utilisateur, il est gardé.
    final diskTargets = _strList(existing['targetObjectIds']);
    final targets = <String>[
      for (final id in diskTargets)
        if (resolvedTargets.contains(id) || !isFeatureObject(rule, id)) id,
      for (final id in resolvedTargets)
        if (!diskTargets.contains(id)) id,
    ];
    if (targets.isNotEmpty || diskTargets.isNotEmpty) {
      next['targetObjectIds'] = targets;
    }
    return next;
  }

  static Map<String, Object?> _buildNewRuleReverseJson({
    required BusinessRuleSpec rule,
    required Map<String, BusinessObjectSpec> projectObjectById,
    required List<Object?> diskObjectsList,
  }) {
    final resolvedTargets = _resolveTargetObjectIds(
      rule: rule,
      projectObjectById: projectObjectById,
      diskObjectsList: diskObjectsList,
    );
    return <String, Object?>{
      'id': rule.id.startsWith('rg-') ? rule.id : 'rg-${_slugify(rule.code.isNotEmpty ? rule.code : rule.id)}',
      'code': rule.code.trim(),
      'title': rule.title.trim(),
      'level': 'micro',
      'category': rule.category.name,
      'priority': rule.priority.name,
      if (rule.description.trim().isNotEmpty)
        'description': rule.description.trim(),
      if (rule.trigger.trim().isNotEmpty) 'trigger': rule.trigger.trim(),
      if (rule.condition.trim().isNotEmpty) 'condition': rule.condition.trim(),
      if (rule.effect.trim().isNotEmpty) 'effect': rule.effect.trim(),
      if (rule.errorMessage.trim().isNotEmpty)
        'errorMessage': rule.errorMessage.trim(),
      if (resolvedTargets.isNotEmpty) 'targetObjectIds': resolvedTargets,
      if (rule.targetAttributes.isNotEmpty)
        'targetAttributes': rule.targetAttributes,
      'assessment': 'observed',
    };
  }

  static List<String> _resolveTargetObjectIds({
    required BusinessRuleSpec rule,
    required Map<String, BusinessObjectSpec> projectObjectById,
    required List<Object?> diskObjectsList,
  }) {
    final out = <String>[];
    final seen = <String>{};
    for (final rawRef in rule.targetObjectIds) {
      final projObj = projectObjectById[rawRef];
      final refLower = (projObj?.technicalName ?? rawRef).trim().toLowerCase();
      String? matchedDiskId;
      for (final o in diskObjectsList) {
        if (o is! Map) continue;
        final id = _str(o['id']);
        final nameLower = _str(o['name']).toLowerCase();
        final techs = {for (final t in _strList(o['technicalNames'])) t.toLowerCase()};
        if (id.toLowerCase() == rawRef.toLowerCase() ||
            nameLower == refLower ||
            techs.contains(refLower)) {
          matchedDiskId = id;
          break;
        }
      }
      final finalId = matchedDiskId ?? rawRef;
      if (finalId.isNotEmpty && seen.add(finalId)) {
        out.add(finalId);
      }
    }
    return out;
  }

  /// Convertit des attributs au format `reverse-spec/`, en conservant les clés
  /// déjà présentes dans [existing]. Un attribut sans détail reste un nom.
  static List<Object?> _attributesToReverseJson(
    List<BusinessAttribute> attributes, {
    required Map<String, String> technicalNameById,
    Object? existing,
    String Function(String attribute, Object? known)? refIdOf,
    Map<String, List<BusinessAttribute>>? foldedAttributes,
  }) {
    final known = <String, Object?>{
      if (existing is List)
        for (final item in existing)
          if (item is String)
            item: item
          else if (item is Map)
            _str(item['name']): item,
    };
    // Sous-objet dont le dossier décrit les champs dans un objet à part.
    String foldedId(BusinessAttribute attribute) =>
        attribute.type == BusinessAttributeType.object &&
            foldedAttributes != null
        ? refIdOf?.call(attribute.name, known[attribute.name]) ?? ''
        : '';
    for (final attribute in attributes) {
      final id = foldedId(attribute);
      if (id.isNotEmpty) foldedAttributes![id] = attribute.children;
    }
    return [
      for (final attribute in attributes)
        if (foldedId(attribute).isNotEmpty)
          if (known[attribute.name] case final Map<Object?, Object?> map)
            <String, Object?>{
              for (final entry in map.entries) '${entry.key}': entry.value,
              if (attribute.description.isNotEmpty)
                'description': attribute.description,
              if (attribute.required || map['required'] != null)
                'required': attribute.required,
              if (attribute.isArray || map['isArray'] != null)
                'isArray': attribute.isArray,
            }
          else
            attribute.name
        else if (ReverseSpecAttributeCatalog.isUndetailed(attribute))
          known[attribute.name] ?? attribute.name
        else
          <String, Object?>{
            if (known[attribute.name] case final Map<Object?, Object?> map)
              for (final entry in map.entries) '${entry.key}': entry.value,
            'name': attribute.name,
            'type': attribute.type.dslKeyword,
            if (attribute.description.isNotEmpty)
              'description': attribute.description,
            if (attribute.required) 'required': true,
            if (attribute.nullable) 'nullable': true,
            if (attribute.unique) 'unique': true,
            if (attribute.isArray) 'isArray': true,
            'defaultValue': ?attribute.defaultValue,
            'estimatedMaxRows': ?attribute.estimatedMaxRows,
            if (attribute.enumValues.isNotEmpty)
              'enumValues': attribute.enumValues,
            if (attribute.referenceObjectId.isNotEmpty)
              'referenceObject':
                  technicalNameById[attribute.referenceObjectId] ??
                  attribute.referenceObjectId,
            if (attribute.valueObjectId.isNotEmpty)
              'valueObject': attribute.valueObjectId,
            if (attribute.constraints.isNotEmpty)
              'constraints': attribute.constraints,
            if (attribute.schemaConstraints.isNotEmpty)
              'schemaConstraints': attribute.schemaConstraints.toJson(),
            if (attribute.children.isNotEmpty)
              'children': _attributesToReverseJson(
                attribute.children,
                technicalNameById: technicalNameById,
              ).map((c) => c is String ? <String, Object?>{'name': c} : c).toList(),
          },
    ];
  }

  /// Retrouve l'objet du dossier que désigne un attribut de [object], par sa
  /// référence ou par la relation qui le nomme.
  static String Function(String attribute, Object? known) _refIdResolver(
    Map<String, Object?> object,
    Map<String, String> diskIdByName,
  ) => (attribute, known) {
    if (known is Map) {
      final reference = _str(
        known['referenceObject'] ?? known['referenceObjectId'],
      );
      final id = diskIdByName[reference.toLowerCase()];
      if (id != null) return id;
    }
    final relations = object['relations'];
    if (relations is! List) return '';
    for (final relation in relations.whereType<Map<Object?, Object?>>()) {
      if (_str(relation['attribute']) == attribute) {
        return diskIdByName[_str(relation['targetObjectId']).toLowerCase()] ??
            '';
      }
    }
    return '';
  };

  /// Reporte les relations de [obj] dans celles du dossier. Aucune relation du
  /// dossier n'est supprimée : le projet ne répète pas celles qu'un attribut
  /// porte déjà.
  static List<Object?> _relationsToReverseJson(
    BusinessObjectSpec obj, {
    required Object? existing,
    required Map<String, String> technicalNameById,
    required Map<String, String> diskIdByName,
  }) {
    final result = <Object?>[if (existing is List) ...existing];
    final used = <int>{};
    ReverseSpecObjectRelation parse(Map<Object?, Object?> raw) =>
        ReverseSpecObjectRelation(
          targetObjectId: _str(raw['targetObjectId']),
          type: _str(raw['type']),
          cardinality: _str(raw['cardinality']),
        );
    for (final relation in obj.relations) {
      final target =
          diskIdByName[(technicalNameById[relation.targetObjectId] ??
                  relation.targetObjectId)
              .toLowerCase()];
      if (target == null) continue;
      final candidates = [
        for (var i = 0; i < result.length; i++)
          if (!used.contains(i))
            if (result[i] case final Map<Object?, Object?> raw
                when _str(raw['targetObjectId']) == target &&
                    !obj.attributes.any(
                      (a) => a.name == _str(raw['attribute']),
                    ))
              i,
      ];
      final index =
          candidates
              .where((i) => _str((result[i] as Map)['name']) == relation.name)
              .firstOrNull ??
          candidates.firstOrNull;
      if (index == null) {
        used.add(result.length);
        result.add(<String, Object?>{
          'targetObjectId': target,
          'name': relation.name,
          'cardinality': relation.cardinality.name,
          'required': relation.required,
          'description': relation.description,
        });
        continue;
      }
      used.add(index);
      final raw = result[index] as Map;
      result[index] = <String, Object?>{
        for (final entry in raw.entries) '${entry.key}': entry.value,
        // Un nom absent du dossier a pu être déduit par l'import.
        if (_str(raw['name']).isNotEmpty) 'name': relation.name,
        if (parse(raw).resolvedCardinality != relation.cardinality)
          'cardinality': relation.cardinality.name,
        if (relation.required || raw['required'] != null)
          'required': relation.required,
        if (relation.description.isNotEmpty)
          'description': relation.description,
      };
    }
    // La multiplicité d'un lien porté par un attribut se lit sur l'attribut.
    for (var i = 0; i < result.length; i++) {
      final raw = result[i];
      if (raw is! Map) continue;
      final attribute = obj.attributes
          .where((a) => a.name == _str(raw['attribute']))
          .firstOrNull;
      if (attribute == null ||
          (attribute.type != BusinessAttributeType.reference &&
              attribute.type != BusinessAttributeType.object)) {
        continue;
      }
      final parsed = parse(raw);
      result[i] = <String, Object?>{
        for (final entry in raw.entries) '${entry.key}': entry.value,
        if (parsed.hasCardinality && parsed.isMany != attribute.isArray)
          'cardinality': attribute.isArray ? 'oneToMany' : 'oneToOne',
        if (raw['required'] != null) 'required': attribute.required,
      };
    }
    return result;
  }

  static Map<String, Object?> _mergeObjectIntoReverseJson(
    Map<String, Object?> existing,
    BusinessObjectSpec obj, {
    required Map<String, String> technicalNameById,
    required Map<String, String> diskIdByName,
    required Map<String, List<BusinessAttribute>> foldedAttributes,
  }) {
    final next = Map<String, Object?>.from(existing);
    if (obj.description.trim().isNotEmpty) {
      next['description'] = obj.description.trim();
    }
    if (obj.attributes.isNotEmpty) {
      next['attributes'] = _attributesToReverseJson(
        obj.attributes,
        technicalNameById: technicalNameById,
        existing: existing['attributes'],
        refIdOf: _refIdResolver(existing, diskIdByName),
        foldedAttributes: foldedAttributes,
      );
    }
    if (obj.relations.isNotEmpty || existing['relations'] is List) {
      next['relations'] = _relationsToReverseJson(
        obj,
        existing: existing['relations'],
        technicalNameById: technicalNameById,
        diskIdByName: diskIdByName,
      );
    }
    if (obj.lifecycleStates.isNotEmpty) {
      next.addAll(_lifecycleToReverseJson(obj, existing));
    }
    return next;
  }

  /// États et transitions de [obj] au format `reverse-spec/`. Les noms du code
  /// et les clés inconnues de [existing] sont conservés ; des états sans détail
  /// restent de simples noms.
  static Map<String, Object?> _lifecycleToReverseJson(
    BusinessObjectSpec obj,
    Map<String, Object?> existing,
  ) {
    String nameOf(Object? raw) => raw is Map
        ? _str(raw['name'] ?? raw['label'])
        : (raw is String ? raw.trim() : '');
    final knownStates = <String, Object?>{
      if (existing['lifecycleStates'] case final List<Object?> items)
        for (final item in items)
          ReverseSpecProjectImporter.lifecycleStateCode(nameOf(item)): item,
    };
    final diskNames = <String, String>{
      for (final s in obj.lifecycleStates)
        s.name: knownStates.containsKey(s.name)
            ? nameOf(knownStates[s.name])
            : s.name,
    };
    final plain =
        obj.lifecycleTransitions.isEmpty &&
        !knownStates.values.any((raw) => raw is Map) &&
        obj.lifecycleStates.indexed.every(
          (e) =>
              e.$2.description.isEmpty &&
              !e.$2.isTerminal &&
              e.$2.isInitial == (e.$1 == 0) &&
              ReverseSpecProjectImporter.lifecycleStateCode(
                    e.$2.effectiveLabel,
                  ) ==
                  e.$2.name,
        );
    final knownTransitions = <Map<Object?, Object?>>[
      if (existing['lifecycleTransitions'] case final List<Object?> items)
        ...items.whereType<Map<Object?, Object?>>(),
    ];
    Map<Object?, Object?> knownTransition(LifecycleTransition t) {
      bool same(Object? raw, String state) {
        final value = _str(raw).toLowerCase();
        return value == diskNames[state]?.toLowerCase() ||
            ReverseSpecProjectImporter.lifecycleStateCode(value) == state;
      }

      final candidates = knownTransitions.where(
        (raw) =>
            same(raw['fromState'], t.fromState) &&
            same(raw['toState'], t.toState),
      );
      return candidates
              .where((raw) => _str(raw['trigger']) == t.trigger)
              .firstOrNull ??
          (candidates.length == 1
              ? candidates.single
              : const <Object?, Object?>{});
    }

    return <String, Object?>{
      'lifecycleStates': [
        for (final s in obj.lifecycleStates)
          if (plain)
            diskNames[s.name] == s.name ? s.effectiveLabel : diskNames[s.name]
          else
            <String, Object?>{
              if (knownStates[s.name] case final Map<Object?, Object?> raw)
                for (final entry in raw.entries) '${entry.key}': entry.value,
              'name': diskNames[s.name],
              'label': s.effectiveLabel,
              'isInitial': s.isInitial,
              'isTerminal': s.isTerminal,
              if (s.description.isNotEmpty) 'description': s.description,
            },
      ],
      if (obj.lifecycleTransitions.isNotEmpty)
        'lifecycleTransitions': [
          for (final t in obj.lifecycleTransitions)
            <String, Object?>{
              for (final entry in knownTransition(t).entries)
                '${entry.key}': entry.value,
              'fromState': diskNames[t.fromState] ?? t.fromState,
              'toState': diskNames[t.toState] ?? t.toState,
              if (t.trigger.isNotEmpty) 'trigger': t.trigger,
              if (t.guardSummary.isNotEmpty) 'guardSummary': t.guardSummary,
            },
        ],
    };
  }

  static Map<String, Object?> _mergeGlossaryTermIntoReverseJson(
    Map<String, Object?> existing,
    LexiconTerm term,
  ) {
    final next = Map<String, Object?>.from(existing);
    if (term.definition.trim().isNotEmpty) {
      next['definition'] = term.definition.trim();
    }
    if (term.codeTerm.trim().isNotEmpty && _str(next['codeTerm']).isEmpty) {
      next['codeTerm'] = term.codeTerm.trim();
    }
    if (term.synonyms.isNotEmpty) {
      final merged = <String>{
        ..._strList(next['aliasesFoundInCode']),
        ...term.synonyms,
      };
      next['aliasesFoundInCode'] = merged.toList();
    }
    return next;
  }

  static void _pruneRuleIdsFromEventStorming(
    List<Object?> eventStormings,
    Set<String> removedIds,
  ) {
    for (final es in eventStormings) {
      if (es is! Map) continue;
      final flows = es['flows'];
      if (flows is! List) continue;
      for (final flow in flows) {
        if (flow is! Map) continue;
        final steps = flow['steps'];
        if (steps is! List) continue;
        for (final step in steps) {
          if (step is! Map) continue;
          final ruleIds = step['businessRuleIds'];
          if (ruleIds is List) {
            step['businessRuleIds'] = [
              for (final id in ruleIds)
                if (!removedIds.contains('$id')) id,
            ];
          }
        }
      }
    }
  }

  static Map<String, Object?>? _readJsonMap(File file) {
    try {
      if (!file.existsSync()) return null;
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map) {
        return Map<String, Object?>.from(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
      }
    } catch (_) {}
    return null;
  }

  static Future<void> _writeJsonFile(
    File target,
    Map<String, Object?> json,
  ) async {
    target.parent.createSync(recursive: true);
    final payload = '${const JsonEncoder.withIndent('  ').convert(json)}\n';
    final tmp = File(
      '${target.path}.tmp.${DateTime.now().microsecondsSinceEpoch}',
    );
    await tmp.writeAsString(payload);
    try {
      await tmp.rename(target.path);
    } catch (_) {
      await target.writeAsString(payload);
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }

  static bool _jsonEquals(Object? a, Object? b) =>
      jsonEncode(a) == jsonEncode(b);

  static String _str(Object? v) => v is String ? v.trim() : '';

  static List<String> _strList(Object? raw) {
    if (raw is! List) return const <String>[];
    return [
      for (final item in raw)
        if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }

  static String _fileName(String path) =>
      path.split(RegExp(r'[/\\]+')).where((s) => s.isNotEmpty).lastOrNull ??
      path;

  static String _slugify(String raw) {
    final lower = BusinessAttribute.foldLatinAccents(raw).toLowerCase();
    final slug = lower
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return slug.isEmpty ? 'context' : slug;
  }
}
