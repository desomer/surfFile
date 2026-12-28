/// Chargeur multi-fichiers d'un bundle d'audit de reverse engineering
/// (`index.json`, `bounded-contexts/*.json`, `bdd/glossary.json`,
/// `bdd/step-catalog.json`, `bdd/*.bdd.json`) depuis le disque ou la mémoire
/// ([ReverseSpecBundleLoader]).
library;

import 'dart:convert';
import 'dart:io';

import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_spec_bundle.dart';
import 'reverse_design_backend_bundle_loader.dart';

/// Charge et résout un [ReverseSpecBundle] à partir d'un dossier d'audit ou
/// d'une collection de fichiers JSON en mémoire.
abstract final class ReverseSpecBundleLoader {
  /// Charge un bundle d'audit depuis [directoryOrIndexPath] (dossier contenant
  /// `index.json` ou chemin direct vers `index.json` / export v1).
  ///
  /// Les attributs sont complétés depuis l'audit Backend de [backendDirectory],
  /// à défaut depuis le dossier voisin `reverse-design-backend/` s'il existe.
  /// [useBackend] à `false` désactive ce complément.
  static Future<ReverseSpecBundle> loadFromPath(
    String directoryOrIndexPath, {
    String backendDirectory = '',
    bool useBackend = true,
  }) async {
    final trimmed = directoryOrIndexPath.trim();
    if (trimmed.isEmpty) {
      throw const FormatException(
        'Indiquez le chemin du dossier d’audit (ex. reverse-spec) ou du fichier index.json.',
      );
    }
    final entityType = await FileSystemEntity.type(trimmed);
    if (entityType == FileSystemEntityType.notFound) {
      throw FormatException('Chemin introuvable : $trimmed');
    }

    Directory rootDir;
    File indexFile;
    if (entityType == FileSystemEntityType.file) {
      indexFile = File(trimmed);
      rootDir = indexFile.parent;
    } else {
      rootDir = Directory(trimmed);
      indexFile = File('${rootDir.path}${Platform.pathSeparator}index.json');
      if (!await indexFile.exists()) {
        // Fallback : chercher un fichier *.json unique à la racine si index.json est absent.
        final rootJsonFiles = await rootDir
            .list(followLinks: false)
            .where(
              (e) =>
                  e is File && e.path.toLowerCase().endsWith('.json'),
            )
            .cast<File>()
            .toList();
        if (rootJsonFiles.length == 1) {
          indexFile = rootJsonFiles.first;
        } else {
          throw FormatException(
            'Fichier index.json introuvable dans « ${rootDir.path} ».',
          );
        }
      }
    }

    final filesByRelPath = <String, String>{};
    filesByRelPath['index.json'] = await indexFile.readAsString();

    final rawIndex = _decodeJsonMap(
      filesByRelPath['index.json']!,
      label: indexFile.path,
    );
    final referencedPaths = _collectReferencedRelativePaths(rawIndex);

    // Découverte complémentaire dans bounded-contexts/ et bdd/ si présents sur disque.
    for (final subDirName in const <String>['bounded-contexts', 'bdd']) {
      final subDir = Directory(
        '${rootDir.path}${Platform.pathSeparator}$subDirName',
      );
      if (await subDir.exists()) {
        await for (final entity in subDir.list(followLinks: false)) {
          if (entity is File && entity.path.toLowerCase().endsWith('.json')) {
            final fileName = entity.uri.pathSegments.isNotEmpty
                ? entity.uri.pathSegments.last
                : entity.path.split(Platform.pathSeparator).last;
            referencedPaths.add('$subDirName/$fileName');
          }
        }
      }
    }

    final missingWarnings = <String>[];
    for (final relPath in referencedPaths) {
      final normalized = _normalizeRelPath(relPath);
      if (normalized.isEmpty || normalized == 'index.json') continue;
      final file = File(
        '${rootDir.path}${Platform.pathSeparator}${normalized.replaceAll('/', Platform.pathSeparator)}',
      );
      if (await file.exists()) {
        filesByRelPath[normalized] = await file.readAsString();
      } else {
        missingWarnings.add('Fichier référencé absent : $normalized');
      }
    }

    final backend = useBackend
        ? await loadBackend(
            backendDirectory,
            siblingOf: rootDir,
          )
        : (bundle: null, note: '');
    return loadFromInMemoryFiles(
      filesByRelPath,
      sourceLocation: rootDir.path,
      extraWarnings: missingWarnings,
      backend: backend.bundle,
      backendNote: backend.note,
    );
  }

  /// Charge l'audit Backend [directory] ou, si ce chemin est vide, celui voisin
  /// de [siblingOf].
  ///
  /// Un dossier explicite illisible lève une erreur ; un dossier voisin
  /// illisible est seulement signalé.
  static Future<({ReverseDesignBackendBundle? bundle, String note})>
  loadBackend(String directory, {Directory? siblingOf}) async {
    if (directory.trim().isNotEmpty) {
      return (
        bundle: await ReverseDesignBackendBundleLoader.loadFromPath(directory),
        note: '',
      );
    }
    if (siblingOf == null) return (bundle: null, note: '');
    final sibling = Directory(
      '${siblingOf.absolute.parent.path}${Platform.pathSeparator}reverse-design-backend',
    );
    if (!await sibling.exists()) return (bundle: null, note: '');
    try {
      return (
        bundle: await ReverseDesignBackendBundleLoader.loadFromPath(
          sibling.path,
        ),
        note: '',
      );
    } on Object catch (error) {
      return (
        bundle: null,
        note: 'Audit Backend voisin ignoré (${sibling.path}) : $error',
      );
    }
  }

  /// Charge un [ReverseSpecBundle] depuis une map `chemin relatif -> contenu JSON`
  /// (format v2 multi-fichiers ou v1 monolithique avec `contextFiles[]`).
  static ReverseSpecBundle loadFromInMemoryFiles(
    Map<String, String> filesByRelativePath, {
    String sourceLocation = 'mémoire',
    List<String> extraWarnings = const <String>[],
    ReverseDesignBackendBundle? backend,
    String backendNote = '',
  }) {
    if (filesByRelativePath.isEmpty) {
      throw const FormatException('Aucun fichier JSON d’audit fourni.');
    }
    final normalizedFiles = <String, String>{
      for (final entry in filesByRelativePath.entries)
        _normalizeRelPath(entry.key): entry.value,
    };

    final indexKey = normalizedFiles.containsKey('index.json')
        ? 'index.json'
        : normalizedFiles.keys.first;
    final indexMap = _decodeJsonMap(
      normalizedFiles[indexKey]!,
      label: indexKey,
    );

    final warnings = <String>[...extraWarnings];
    final audit = ReverseSpecAuditMeta.fromJson(
      indexMap['audit'],
      // Seule la date racine est celle de l'audit : `audit.generatedAt` est
      // réécrite par chaque synchronisation.
      generatedAt: indexMap['generatedAt'] is String
          ? indexMap['generatedAt']! as String
          : '',
    );
    final domains = _parseList(indexMap['domains'], ReverseSpecDomain.fromJson);
    final systems = _parseList(indexMap['systems'], ReverseSpecSystem.fromJson);
    final initiatives = _parseList(
      indexMap['initiatives'],
      ReverseSpecInitiative.fromJson,
    );
    final capabilities = _parseList(
      indexMap['capabilities'],
      ReverseSpecCapability.fromJson,
    );
    final personas = _parseList(
      indexMap['personas'],
      ReverseSpecPersona.fromJson,
    );
    final roles = _parseList(indexMap['roles'], ReverseSpecRole.fromJson);
    final macroRules = _parseList(
      indexMap['macroBusinessRules'] ?? indexMap['businessRules'],
      ReverseSpecBusinessRule.fromJson,
    );
    final indexOpenQuestions = _parseList(
      indexMap['openQuestions'],
      ReverseSpecOpenQuestion.fromJson,
    );
    final indexEvidence = _parseList(
      indexMap['evidence'],
      ReverseSpecEvidence.fromJson,
    );
    final indexCoverage = _parseList(
      indexMap['coverage'],
      ReverseSpecCoverageEntry.fromJson,
    );
    final contextMapRelations = _parseList(
      indexMap['contextMapRelations'],
      ReverseSpecContextMapRelation.fromJson,
    );
    final dependencies = _parseList(
      indexMap['dependencies'],
      ReverseSpecDependency.fromJson,
    );
    final crossContextFlows = _parseList(
      indexMap['crossContextFlows'],
      ReverseSpecCrossContextFlow.fromJson,
    );
    final c4Model = ReverseSpecC4Model.fromJson(indexMap['c4Model']);

    // Lecture du manifeste v2 s'il existe.
    final manifest = indexMap['manifest'] is Map
        ? indexMap['manifest'] as Map
        : const <Object?, Object?>{};
    final manifestBcById = <String, Map<Object?, Object?>>{};
    if (manifest['boundedContextFiles'] is List) {
      for (final raw in manifest['boundedContextFiles'] as List) {
        if (raw is Map) {
          final id = _str(raw['boundedContextId']);
          if (id.isNotEmpty) manifestBcById[id] = raw;
        }
      }
    }

    final boundedContexts = <ReverseSpecBoundedContext>[];
    final seenBcIds = <String>{};
    if (indexMap['boundedContexts'] is List) {
      for (final raw in indexMap['boundedContexts'] as List) {
        if (raw is! Map) continue;
        final id = _str(raw['id']);
        final m = manifestBcById[id];
        final bc = ReverseSpecBoundedContext.fromJson(
          raw,
          fallbackPath: m == null ? '' : _str(m['path']),
          fallbackBddPath: m == null ? '' : _str(m['bddPath']),
          fallbackStatus: m == null ? 'partial' : _str(m['status']),
        );
        if (seenBcIds.add(bc.id)) {
          boundedContexts.add(bc);
        }
      }
    }

    // Chargement des fichiers détaillés par Bounded Context (v2 fichiers séparés + v1 inline contextFiles).
    final contextFilesByBcId = <String, ReverseSpecContextFile>{};

    // 1) Support v1 inline `contextFiles[].content`
    if (indexMap['contextFiles'] is List) {
      for (final rawEntry in indexMap['contextFiles'] as List) {
        if (rawEntry is! Map) continue;
        final relPath = _normalizeRelPath(_str(rawEntry['path']));
        final content = rawEntry['content'];
        if (content is Map) {
          final parsed = ReverseSpecContextFile.fromJson(
            Map<String, dynamic>.from(content),
            sourcePath: relPath.isEmpty ? 'inline' : relPath,
          );
          if (parsed.boundedContextId.isNotEmpty) {
            contextFilesByBcId[parsed.boundedContextId] = parsed;
          }
        }
      }
    }

    // 2) Fichiers v2 `bounded-contexts/<slug>.json` référencés ou découverts
    for (final bc in boundedContexts) {
      final candidatePaths = <String>{
        if (bc.contextFilePath.isNotEmpty) _normalizeRelPath(bc.contextFilePath),
        'bounded-contexts/${bc.slug}.json',
      };
      for (final path in candidatePaths) {
        final rawText = normalizedFiles[path];
        if (rawText == null) continue;
        try {
          final map = _decodeJsonMap(rawText, label: path);
          final parsed = ReverseSpecContextFile.fromJson(
            map,
            sourcePath: path,
            fallbackBcId: bc.id,
            fallbackSlug: bc.slug,
          );
          contextFilesByBcId[bc.id] = parsed;
          break;
        } on FormatException catch (error) {
          warnings.add('Fichier contexte invalide ($path) : ${error.message}');
        }
      }
    }

    // 3) Fichiers `bounded-contexts/*.json` supplémentaires non présents dans index.json
    for (final entry in normalizedFiles.entries) {
      if (!entry.key.startsWith('bounded-contexts/') ||
          !entry.key.endsWith('.json')) {
        continue;
      }
      final alreadyLoaded = contextFilesByBcId.values.any(
        (c) => _normalizeRelPath(c.sourcePath) == entry.key,
      );
      if (alreadyLoaded) continue;
      try {
        final map = _decodeJsonMap(entry.value, label: entry.key);
        final parsed = ReverseSpecContextFile.fromJson(
          map,
          sourcePath: entry.key,
        );
        if (parsed.boundedContextId.isNotEmpty) {
          contextFilesByBcId[parsed.boundedContextId] = parsed;
          if (seenBcIds.add(parsed.boundedContextId)) {
            final bcsInFile = map['boundedContexts'];
            if (bcsInFile is List && bcsInFile.isNotEmpty && bcsInFile.first is Map) {
              boundedContexts.add(
                ReverseSpecBoundedContext.fromJson(
                  bcsInFile.first,
                  fallbackPath: entry.key,
                  fallbackStatus: parsed.status,
                ),
              );
            } else {
              boundedContexts.add(
                ReverseSpecBoundedContext(
                  id: parsed.boundedContextId,
                  slug: parsed.slug,
                  name: parsed.slug,
                  contextFilePath: entry.key,
                  status: parsed.status,
                ),
              );
            }
          }
        }
      } on FormatException catch (error) {
        warnings.add('Fichier contexte ignoré (${entry.key}) : ${error.message}');
      }
    }

    // 4) Glossaire BDD & catalogue d'étapes BDD
    final manifestBdd = manifest['bddFiles'] is Map
        ? manifest['bddFiles'] as Map
        : const <Object?, Object?>{};
    final glossaryPath = _normalizeRelPath(
      _str(manifestBdd['glossaryPath']).isEmpty
          ? 'bdd/glossary.json'
          : _str(manifestBdd['glossaryPath']),
    );
    var glossaryTerms = <ReverseSpecGlossaryTerm>[];
    var glossaryOpenQuestions = <ReverseSpecOpenQuestion>[];
    var glossaryEvidence = <ReverseSpecEvidence>[];
    if (normalizedFiles.containsKey(glossaryPath)) {
      try {
        final glossaryMap = _decodeJsonMap(
          normalizedFiles[glossaryPath]!,
          label: glossaryPath,
        );
        glossaryTerms = _parseList(
          glossaryMap['terms'],
          ReverseSpecGlossaryTerm.fromJson,
        );
        glossaryOpenQuestions = _parseList(
          glossaryMap['openQuestions'],
          ReverseSpecOpenQuestion.fromJson,
        );
        glossaryEvidence = _parseList(
          glossaryMap['evidence'],
          ReverseSpecEvidence.fromJson,
        );
      } on FormatException catch (error) {
        warnings.add('Glossaire BDD invalide ($glossaryPath) : ${error.message}');
      }
    }

    final stepCatalogPath = _normalizeRelPath(
      _str(manifestBdd['stepCatalogPath']).isEmpty
          ? 'bdd/step-catalog.json'
          : _str(manifestBdd['stepCatalogPath']),
    );
    var stepCatalogEntries = <ReverseSpecStepCatalogEntry>[];
    if (normalizedFiles.containsKey(stepCatalogPath)) {
      try {
        final stepMap = _decodeJsonMap(
          normalizedFiles[stepCatalogPath]!,
          label: stepCatalogPath,
        );
        stepCatalogEntries = _parseList(
          stepMap['steps'],
          ReverseSpecStepCatalogEntry.fromJson,
        );
      } on FormatException catch (error) {
        warnings.add(
          'Catalogue d’étapes BDD invalide ($stepCatalogPath) : ${error.message}',
        );
      }
    }

    // 5) Fichiers BDD par Bounded Context (`bdd/<slug>.bdd.json`)
    final bddFilesByBcId = <String, ReverseSpecBddFile>{};
    for (final bc in boundedContexts) {
      final candidatePaths = <String>{
        if (bc.bddFilePath.isNotEmpty) _normalizeRelPath(bc.bddFilePath),
        'bdd/${bc.slug}.bdd.json',
      };
      for (final path in candidatePaths) {
        final rawText = normalizedFiles[path];
        if (rawText == null) continue;
        try {
          final map = _decodeJsonMap(rawText, label: path);
          final parsed = ReverseSpecBddFile.fromJson(
            map,
            sourcePath: path,
            fallbackBcId: bc.id,
            fallbackSlug: bc.slug,
          );
          bddFilesByBcId[bc.id] = parsed;
          break;
        } on FormatException catch (error) {
          warnings.add('Fichier BDD invalide ($path) : ${error.message}');
        }
      }
    }

    if (boundedContexts.isEmpty) {
      throw const FormatException(
        'Aucun Bounded Context détecté dans les fichiers JSON fournis.',
      );
    }

    final evidenceById = <String, ReverseSpecEvidence>{
      for (final ev in indexEvidence) ev.id: ev,
      for (final ev in glossaryEvidence) ev.id: ev,
      for (final ctx in contextFilesByBcId.values)
        for (final ev in ctx.evidence) ev.id: ev,
      for (final bdd in bddFilesByBcId.values)
        for (final ev in bdd.evidence) ev.id: ev,
    };

    return ReverseSpecBundle(
      sourceLocation: sourceLocation,
      audit: audit,
      domains: domains,
      boundedContexts: boundedContexts,
      systems: systems,
      initiatives: initiatives,
      capabilities: capabilities,
      personas: personas,
      roles: roles,
      macroBusinessRules: macroRules,
      contextFilesByBcId: contextFilesByBcId,
      bddFilesByBcId: bddFilesByBcId,
      glossaryTerms: glossaryTerms,
      glossaryOpenQuestions: glossaryOpenQuestions,
      openQuestions: indexOpenQuestions,
      stepCatalogEntries: stepCatalogEntries,
      evidenceById: evidenceById,
      coverage: indexCoverage,
      contextMapRelations: contextMapRelations,
      dependencies: dependencies,
      crossContextFlows: crossContextFlows,
      c4Model: c4Model,
      backend: backend,
      backendNote: backendNote,
      objectExclusions: _parseList(
        indexMap['businessObjectExclusions'],
        ReverseSpecObjectExclusion.fromJson,
      ),
      warnings: warnings,
    );
  }

  static Set<String> _collectReferencedRelativePaths(
    Map<String, dynamic> indexMap,
  ) {
    final paths = <String>{};
    final manifest = indexMap['manifest'];
    if (manifest is Map) {
      if (manifest['boundedContextFiles'] is List) {
        for (final item in manifest['boundedContextFiles'] as List) {
          if (item is Map) {
            final p = _str(item['path']);
            final b = _str(item['bddPath']);
            if (p.isNotEmpty) paths.add(p);
            if (b.isNotEmpty) paths.add(b);
          }
        }
      }
      final bdd = manifest['bddFiles'];
      if (bdd is Map) {
        final g = _str(bdd['glossaryPath']);
        final s = _str(bdd['stepCatalogPath']);
        if (g.isNotEmpty) paths.add(g);
        if (s.isNotEmpty) paths.add(s);
        if (bdd['contextFiles'] is List) {
          for (final item in bdd['contextFiles'] as List) {
            if (item is Map) {
              final p = _str(item['path']);
              if (p.isNotEmpty) paths.add(p);
            }
          }
        }
      }
    }
    if (indexMap['boundedContexts'] is List) {
      for (final item in indexMap['boundedContexts'] as List) {
        if (item is Map) {
          final p = _str(item['contextFilePath']);
          final b = _str(item['bddFilePath']);
          if (p.isNotEmpty) paths.add(p);
          if (b.isNotEmpty) paths.add(b);
        }
      }
    }
    return paths;
  }

  static Map<String, dynamic> _decodeJsonMap(
    String rawText, {
    required String label,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(rawText);
    } on FormatException catch (error) {
      throw FormatException('JSON invalide dans « $label » : ${error.message}');
    }
    if (decoded is! Map) {
      throw FormatException(
        'Le fichier « $label » doit contenir un objet JSON racine.',
      );
    }
    return Map<String, dynamic>.from(decoded);
  }

  static String _normalizeRelPath(String raw) {
    var normalized = raw.trim().replaceAll(r'\', '/');
    while (normalized.startsWith('./')) {
      normalized = normalized.substring(2);
    }
    return normalized.replaceAll(RegExp(r'^/+'), '');
  }

  static String _str(Object? raw) => raw is String ? raw.trim() : '';

  static List<T> _parseList<T>(Object? raw, T Function(Object? item) parser) {
    if (raw is! List) return <T>[];
    return [for (final item in raw) parser(item)];
  }
}
