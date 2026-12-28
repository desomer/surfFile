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
import '../models/spec_forge_project.dart';
import '../models/spec_lexicon.dart';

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
    for (final feat in project.allFeatures) {
      for (final obj in feat.businessObjects) {
        allProjectObjects.add(obj);
      }
      for (final rule in feat.businessRules) {
        final codeLower = rule.code.trim().toLowerCase();
        final dedupKey = codeLower.isNotEmpty
            ? '$codeLower|${rule.title.trim().toLowerCase()}'
            : rule.id;
        if (seenRuleKeys.add(dedupKey)) {
          allProjectRules.add(rule);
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
            diskObjectsList: const <Object?>[],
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
            final nextObj = _mergeObjectIntoReverseJson(objMap, matchedObj);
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
            diskObjectsList: diskObjectsList,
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
            diskObjectsList: diskObjectsList,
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
              'kind': obj.aggregateRoot ? 'aggregateRoot' : 'entity',
              'description': obj.description,
              'attributes': [for (final a in obj.attributes) a.name],
              'lifecycleStates': [
                for (final s in obj.lifecycleStates) s.name,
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

  static Map<String, Object?> _mergeRuleIntoReverseJson({
    required Map<String, Object?> existing,
    required BusinessRuleSpec rule,
    required Map<String, BusinessObjectSpec> projectObjectById,
    required List<Object?> diskObjectsList,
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
    if (resolvedTargets.isNotEmpty) {
      next['targetObjectIds'] = resolvedTargets;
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

  static Map<String, Object?> _mergeObjectIntoReverseJson(
    Map<String, Object?> existing,
    BusinessObjectSpec obj,
  ) {
    final next = Map<String, Object?>.from(existing);
    if (obj.description.trim().isNotEmpty) {
      next['description'] = obj.description.trim();
    }
    if (obj.attributes.isNotEmpty) {
      next['attributes'] = [for (final a in obj.attributes) a.name];
    }
    if (obj.lifecycleStates.isNotEmpty) {
      next['lifecycleStates'] = [for (final s in obj.lifecycleStates) s.name];
    }
    return next;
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
