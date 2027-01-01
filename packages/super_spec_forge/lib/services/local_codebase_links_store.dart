/// Persistance locale machine (hors Git) des liaisons vers les dossiers de code
/// source utilisés en lecture seule par les agents IA ([LocalCodebaseLinksStore]).
///
/// Fichier cible : `<workspaceRoot>/.local/codebase_links.json` (ignoré par
/// `.gitignore`).
library;

import 'dart:convert';
import 'dart:io';

import '../models/domain_catalog.dart';
import '../models/run/codebase_source_root.dart';
import '../models/run/run_request.dart';
import 'spec_store_load_guard.dart';
import 'spec_workspace_store.dart';

/// Store disque lisant et enregistrant [LocalCodebaseLinks] dans `.local/`.
class LocalCodebaseLinksStore with SpecStoreLoadGuard {
  /// Crée un store rattaché au dossier workspace [rootDirectory].
  LocalCodebaseLinksStore([Directory? rootDirectory])
    : rootDirectory =
          rootDirectory ?? SpecWorkspaceStore.defaultRootDirectory();

  /// Dossier racine du workspace `super_spec_forge`.
  @override
  final Directory rootDirectory;

  @override
  String get storageLabel => 'Dossiers de code liés';

  Directory get _localDir =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}.local');

  /// Fichier JSON local non versionné.
  File get linksFile =>
      File('${_localDir.path}${Platform.pathSeparator}codebase_links.json');

  /// Charge les liaisons locales ([LocalCodebaseLinks.empty] si le fichier est
  /// absent). Un fichier illisible verrouille les écritures.
  Future<LocalCodebaseLinks> load() => guardLoad(() async {
    final raw = await SpecStorageReader.readOptionalMap(linksFile);
    if (raw == null) return LocalCodebaseLinks.empty;
    return SpecStorageReader.parse(
      linksFile,
      () => LocalCodebaseLinks.fromJson(raw),
    );
  });

  /// Sauvegarde [links] dans `<workspace>/.local/codebase_links.json`.
  Future<void> save(LocalCodebaseLinks links) async {
    ensureWritable();
    _localDir.createSync(recursive: true);
    final payload = const JsonEncoder.withIndent('  ').convert(links.toJson());
    final tmp = File(
      '${linksFile.path}.tmp.${DateTime.now().microsecondsSinceEpoch}',
    );
    tmp.writeAsStringSync('$payload\n');
    try {
      tmp.renameSync(linksFile.path);
    } catch (_) {
      linksFile.writeAsStringSync('$payload\n');
      if (tmp.existsSync()) {
        tmp.deleteSync();
      }
    }
  }

  /// Résout la liste ordonnée et dédupliquée des [CodebaseSourceRoot] actives
  /// pour le ticket [request] en combinant :
  /// 1. Les dossiers mappés sur les services SI de `request.scope.serviceIds` ;
  /// 2. Les dossiers explicitement rattachés au ticket [request.id].
  static List<CodebaseSourceRoot> resolveRootsForRequest({
    required RunRequest request,
    required LocalCodebaseLinks links,
    required DomainCatalog domainCatalog,
    List<String>? serviceIdsOverride,
  }) {
    final result = <CodebaseSourceRoot>[];
    final seenPathKeys = <String>{};
    final usedRootIds = <String>{};

    final effectiveServiceIds = serviceIdsOverride ?? request.scope.serviceIds;
    for (final serviceId in effectiveServiceIds) {
      final rawPath = links.directoryForService(serviceId);
      if (rawPath == null || rawPath.trim().isEmpty) continue;
      final normalizedKey = normalizeCodebasePathKey(rawPath);
      if (!seenPathKeys.add(normalizedKey)) continue;
      final service = domainCatalog.serviceById(serviceId);
      final folderName = _folderDisplayName(rawPath);
      final label = service != null && service.name.trim().isNotEmpty
          ? '${service.name.trim()} ($folderName)'
          : folderName;
      final rootId = _allocateRootId(
        'svc_${service?.name ?? serviceId}',
        usedRootIds,
      );
      final probe = _probeDirectory(rawPath);
      result.add(
        CodebaseSourceRoot(
          id: rootId,
          label: label,
          path: rawPath.trim(),
          serviceId: serviceId,
          serviceName: service?.name.trim(),
          isFromServiceMapping: true,
          existsOnDisk: probe.exists,
          isGitRepo: probe.isGitRepo,
        ),
      );
    }

    for (final rawPath in links.directoriesForRequest(request.id)) {
      final trimmed = rawPath.trim();
      if (trimmed.isEmpty) continue;
      final normalizedKey = normalizeCodebasePathKey(trimmed);
      if (!seenPathKeys.add(normalizedKey)) continue;
      final folderName = _folderDisplayName(trimmed);
      final rootId = _allocateRootId('dir_$folderName', usedRootIds);
      final probe = _probeDirectory(trimmed);
      result.add(
        CodebaseSourceRoot(
          id: rootId,
          label: folderName,
          path: trimmed,
          isFromServiceMapping: false,
          existsOnDisk: probe.exists,
          isGitRepo: probe.isGitRepo,
        ),
      );
    }

    return List<CodebaseSourceRoot>.unmodifiable(result);
  }

  /// Construit une liste de [CodebaseSourceRoot] depuis une liste brute de chemins
  /// (utile pour les appels directs et les tests).
  static List<CodebaseSourceRoot> fromRawPaths(Iterable<String> rawPaths) {
    final result = <CodebaseSourceRoot>[];
    final seenPathKeys = <String>{};
    final usedRootIds = <String>{};
    for (final raw in rawPaths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      if (!seenPathKeys.add(normalizeCodebasePathKey(trimmed))) continue;
      final folderName = _folderDisplayName(trimmed);
      final rootId = _allocateRootId('dir_$folderName', usedRootIds);
      final probe = _probeDirectory(trimmed);
      result.add(
        CodebaseSourceRoot(
          id: rootId,
          label: folderName,
          path: trimmed,
          existsOnDisk: probe.exists,
          isGitRepo: probe.isGitRepo,
        ),
      );
    }
    return List<CodebaseSourceRoot>.unmodifiable(result);
  }

  static ({bool exists, bool isGitRepo}) _probeDirectory(String rawPath) {
    try {
      final dir = Directory(rawPath.trim());
      if (!dir.existsSync()) return (exists: false, isGitRepo: false);
      final gitPath = '${dir.path}${Platform.pathSeparator}.git';
      final isGit =
          Directory(gitPath).existsSync() || File(gitPath).existsSync();
      return (exists: true, isGitRepo: isGit);
    } catch (_) {
      return (exists: false, isGitRepo: false);
    }
  }

  static String _folderDisplayName(String rawPath) {
    var cleaned = rawPath.trim().replaceAll('/', Platform.pathSeparator);
    while (cleaned.length > 3 && cleaned.endsWith(Platform.pathSeparator)) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    final sep = Platform.pathSeparator;
    final idx = cleaned.lastIndexOf(sep);
    if (idx >= 0 && idx + 1 < cleaned.length) {
      return cleaned.substring(idx + 1);
    }
    return cleaned.isEmpty ? 'codebase' : cleaned;
  }

  static String _allocateRootId(String rawSeed, Set<String> used) {
    final base = rawSeed
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final candidate = base.isEmpty ? 'root' : base;
    if (used.add(candidate)) return candidate;
    var index = 2;
    while (!used.add('${candidate}_$index')) {
      index++;
    }
    return '${candidate}_$index';
  }
}
