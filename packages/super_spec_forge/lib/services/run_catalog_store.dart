/// Persistance locale des tâches récurrentes et backlogs de demandes Run / Build
/// ([RunCatalogStore]).
///
/// Stocke le catalogue dans `<rootDirectory>/<folderName>/` (`run/` par défaut,
/// ou `build_backlog/` via [RunCatalogStore.forBuildBacklog]) selon un découpage
/// adapté à Git :
/// - `<rootDirectory>/<folderName>/catalog.json` (métadonnées et date de mise à jour) ;
/// - `<rootDirectory>/<folderName>/tasks/<slug>.json` (1 fichier par tâche + `_order.json`, Run uniquement) ;
/// - `<rootDirectory>/<folderName>/requests/<slug>.json` (1 fichier par demande + `_order.json`).
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show immutable;

import '../models/run/requests_backlog.dart';
import '../models/run/run_recurring_task.dart';
import '../models/run/run_request.dart';
import '../models/run/run_requests_ui_state.dart';
import '../models/spec_stage_chat.dart';
import 'spec_project_store.dart';
import 'spec_storage_slug.dart';
import 'spec_store_load_guard.dart';

/// Résultat d'enregistrement d'une pièce jointe Markdown (image ou document)
/// dans le dossier versionné Git `attachments/` d'un backlog.
@immutable
class BacklogStoredAttachment {
  /// Crée un descripteur de pièce jointe persistée.
  const BacklogStoredAttachment({
    required this.relativePath,
    required this.fileName,
    required this.displayLabel,
    required this.file,
    required this.sizeBytes,
    required this.isImage,
    required this.deduplicated,
    required this.isLargeForGit,
  });

  /// Chemin relatif portable stocké dans le Markdown (ex. `attachments/schema-a1b2c3d4.png`).
  final String relativePath;

  /// Nom final du fichier sur disque (`<slug>-<hash>.<ext>`).
  final String fileName;

  /// Libellé lisible inséré comme texte alternatif ou texte de lien.
  final String displayLabel;

  /// Fichier local résolu sur disque.
  final File file;

  /// Taille du fichier en octets.
  final int sizeBytes;

  /// Vrai s'il s'agit d'une image affichable en preview.
  final bool isImage;

  /// Vrai si un fichier identique (même contenu) existait déjà et a été réutilisé.
  final bool deduplicated;

  /// Vrai si la taille dépasse le seuil d'avertissement Git (`3 Mo`).
  final bool isLargeForGit;

  /// Retourne le snippet Markdown portable correspondant (`![alt](path)` ou `[label](path)`).
  String toMarkdownSnippet() {
    final safeLabel = displayLabel
        .replaceAll('[', '(')
        .replaceAll(']', ')')
        .replaceAll('\n', ' ')
        .trim();
    final label = safeLabel.isEmpty ? fileName : safeLabel;
    return isImage ? '![$label]($relativePath)' : '[$label]($relativePath)';
  }
}

/// Magasin disque persistant un [RunCatalog] (tâches récurrentes & demandes)
/// et ses historiques de chat IA dans un sous-dossier dédié du workspace.
class RunCatalogStore with SpecStoreLoadGuard {
  /// Crée un store ancré sur [rootDirectory] (ou `~/.super_spec_forge` par défaut)
  /// et le sous-dossier [folderName] (`run` par défaut).
  RunCatalogStore([Directory? rootDirectory, this.folderName = runFolderName])
    : rootDirectory = rootDirectory ?? SpecProjectStore.defaultRootDirectory();

  /// Crée un store dédié à la persistance du backlog de build
  /// (`<rootDirectory>/build_backlog/`).
  factory RunCatalogStore.forBuildBacklog([Directory? rootDirectory]) =>
      RunCatalogStore(rootDirectory, buildBacklogFolderName);

  /// Nom du sous-dossier par défaut pour le catalogue Run.
  static const String runFolderName = 'run';

  /// Nom du sous-dossier dédié au backlog de build.
  static const String buildBacklogFolderName = 'build_backlog';

  /// Identifiant de format du fichier principal `run/catalog.json`.
  static const String catalogFormat = 'super_spec_forge.run_catalog';

  /// Identifiant de format d'un fichier tâche unitaire.
  static const String taskFormat = 'super_spec_forge.run_task';

  /// Identifiant de format d'un fichier demande unitaire.
  static const String requestFormat = 'super_spec_forge.run_request';

  /// Identifiant de format du fichier d'ordre `_order.json`.
  static const String orderFormat = 'super_spec_forge.order';

  /// Identifiant de format du fichier chat Tâches Run.
  static const String chatFormat = 'super_spec_forge.run_chat';

  /// Identifiant de format du fichier chat Demandes Run.
  static const String requestsChatFormat = 'super_spec_forge.run_requests_chat';

  /// Version courante du format persisté.
  static const int storageVersion = 1;

  /// Taille maximale autorisée par pièce jointe Markdown persistée dans Git (15 Mo).
  static const int maxAttachmentBytes = 15 * 1024 * 1024;

  /// Seuil d'avertissement pour les fichiers binaires volumineux dans Git (3 Mo).
  static const int largeAttachmentWarningBytes = 3 * 1024 * 1024;

  /// Extensions d'images affichées directement dans la preview Markdown.
  static const Set<String> imageExtensions = <String>{
    'png',
    'jpg',
    'jpeg',
    'gif',
    'webp',
    'bmp',
  };

  /// Dossier racine du workspace.
  @override
  final Directory rootDirectory;

  @override
  String get storageLabel => folderName == buildBacklogFolderName
      ? 'Backlog de build'
      : 'Demandes et tâches d’exploitation';

  /// Nom du sous-dossier de persistance (`run` ou `build_backlog`).
  final String folderName;

  Future<void> _opQueue = Future<void>.value();
  int _tmpCounter = 0;

  String get _effectiveCatalogFormat => folderName == runFolderName
      ? catalogFormat
      : 'super_spec_forge.${folderName}_catalog';

  String get _effectiveRequestFormat => folderName == runFolderName
      ? requestFormat
      : 'super_spec_forge.${folderName}_request';

  String get _effectiveRequestsChatFormat => folderName == runFolderName
      ? requestsChatFormat
      : 'super_spec_forge.${folderName}_requests_chat';

  /// Sous-dossier de stockage (`<rootDirectory>/<folderName>/`).
  Directory get runDirectory =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}$folderName');

  /// Sous-dossier `run/tasks/`.
  Directory get tasksDirectory =>
      Directory('${runDirectory.path}${Platform.pathSeparator}tasks');

  /// Sous-dossier `run/requests/`.
  Directory get requestsDirectory =>
      Directory('${runDirectory.path}${Platform.pathSeparator}requests');

  /// Sous-dossier `<folder>/backlogs/` accueillant les backlogs additionnels.
  Directory get backlogsDirectory =>
      Directory('${runDirectory.path}${Platform.pathSeparator}backlogs');

  /// Retourne le répertoire racine d'un [descriptor] (`runDirectory` pour le
  /// backlog racine, ou `<folder>/backlogs/<folderSlug>/` sinon).
  Directory directoryForBacklog(RequestsBacklogDescriptor descriptor) =>
      descriptor.usesRootStorage
      ? runDirectory
      : Directory(
          '${backlogsDirectory.path}${Platform.pathSeparator}${descriptor.folderSlug!.trim()}',
        );

  /// Retourne le fichier `catalog.json` d'un [descriptor].
  File catalogFileForBacklog(RequestsBacklogDescriptor descriptor) => File(
    '${directoryForBacklog(descriptor).path}${Platform.pathSeparator}catalog.json',
  );

  /// Retourne le répertoire `requests/` d'un [descriptor].
  Directory requestsDirectoryForBacklog(RequestsBacklogDescriptor descriptor) =>
      Directory(
        '${directoryForBacklog(descriptor).path}${Platform.pathSeparator}requests',
      );

  /// Retourne le fichier `requests/_order.json` d'un [descriptor].
  File requestsOrderFileForBacklog(RequestsBacklogDescriptor descriptor) =>
      File(
        '${requestsDirectoryForBacklog(descriptor).path}${Platform.pathSeparator}_order.json',
      );

  /// Retourne le fichier `requests_chat.json` d'un [descriptor].
  File requestsChatFileForBacklog(RequestsBacklogDescriptor descriptor) => File(
    '${directoryForBacklog(descriptor).path}${Platform.pathSeparator}requests_chat.json',
  );

  /// Retourne le répertoire `attachments/` versionné Git d'un [descriptor].
  Directory attachmentsDirectoryForBacklog(
    RequestsBacklogDescriptor descriptor,
  ) => Directory(
    '${directoryForBacklog(descriptor).path}${Platform.pathSeparator}attachments',
  );

  /// Sauvegarde atomiquement et de façon dédupliquée (empreinte FNV-1a 64-bit)
  /// une image ou un document dans `<backlog>/attachments/<slug>-<hash>.<ext>`.
  ///
  /// Rejette les fichiers vides ou dépassant [maxAttachmentBytes] (15 Mo).
  Future<BacklogStoredAttachment> saveAttachmentForBacklog(
    RequestsBacklogDescriptor descriptor, {
    required Uint8List bytes,
    required String fileName,
    String mimeType = '',
  }) {
    if (bytes.isEmpty) {
      throw const FormatException('La pièce jointe sélectionnée est vide.');
    }
    if (bytes.length > maxAttachmentBytes) {
      final sizeMb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);
      final maxMb = (maxAttachmentBytes / (1024 * 1024)).toStringAsFixed(0);
      throw FormatException(
        'Fichier trop volumineux ($sizeMb Mo). La limite Git est fixée à $maxMb Mo.',
      );
    }

    final normalizedMime = mimeType.trim().toLowerCase();
    final (:stem, :extension) = _splitAttachmentFileName(
      fileName,
      mimeType: normalizedMime,
    );
    final isImage =
        normalizedMime.startsWith('image/') ||
        imageExtensions.contains(extension);
    final slug = SpecStorageSlug.slugify(
      stem,
      fallback: isImage ? 'image' : 'document',
      separator: '-',
      maxLength: 48,
    );
    final digest = _fnv1a64Hex(bytes);
    final storedFileName = '$slug-$digest.$extension';
    final relativePath = 'attachments/$storedFileName';
    final displayLabel = isImage
        ? (stem.trim().isNotEmpty ? stem.trim() : storedFileName)
        : (fileName.trim().isNotEmpty ? fileName.trim() : storedFileName);

    return _enqueue(() async {
      final dir = attachmentsDirectoryForBacklog(descriptor);
      final targetFile = File(
        '${dir.path}${Platform.pathSeparator}$storedFileName',
      );
      final deduplicated =
          await targetFile.exists() && await targetFile.length() == bytes.length;
      if (!deduplicated) {
        await SpecStorageIo.writeBytesAtomically(
          targetFile,
          bytes,
          nextTmpId: () => _tmpCounter++,
        );
      }
      return BacklogStoredAttachment(
        relativePath: relativePath,
        fileName: storedFileName,
        displayLabel: displayLabel,
        file: targetFile,
        sizeBytes: bytes.length,
        isImage: isImage,
        deduplicated: deduplicated,
        isLargeForGit: bytes.length >= largeAttachmentWarningBytes,
      );
    });
  }

  /// Résout de façon sécurisée un chemin relatif `attachments/...` d'un
  /// [descriptor] vers son [File] local, en rejetant tout chemin absolu,
  /// schéma externe ou traversée `..`.
  File? resolveAttachmentForBacklog(
    RequestsBacklogDescriptor descriptor,
    String rawHref,
  ) {
    var trimmed = rawHref.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('<') && trimmed.endsWith('>') && trimmed.length > 2) {
      trimmed = trimmed.substring(1, trimmed.length - 1).trim();
    }
    try {
      trimmed = Uri.decodeFull(trimmed);
    } catch (_) {}
    final normalized = trimmed.replaceAll('\\', '/');
    if (normalized.contains('://') ||
        normalized.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
      return null;
    }
    var rel = normalized;
    while (rel.startsWith('./')) {
      rel = rel.substring(2);
    }
    final segments = rel.split('/');
    if (segments.length < 2 || segments.first.toLowerCase() != 'attachments') {
      return null;
    }
    for (final seg in segments) {
      if (seg.isEmpty ||
          seg == '.' ||
          seg == '..' ||
          seg.contains(':') ||
          seg.contains('\u0000')) {
        return null;
      }
    }
    final basePath = directoryForBacklog(descriptor).path;
    return File(
      '$basePath${Platform.pathSeparator}${segments.join(Platform.pathSeparator)}',
    );
  }

  /// Génère un slug de dossier unique pour un nouveau backlog nommé [name].
  static String allocateFolderSlug(String name, Set<String> existingSlugs) {
    final base = SpecStorageSlug.slugify(name, fallback: 'backlog');
    final lowerExisting = {for (final s in existingSlugs) s.toLowerCase()};
    if (!lowerExisting.contains(base.toLowerCase())) return base;
    var index = 2;
    while (lowerExisting.contains('$base-$index'.toLowerCase())) {
      index++;
    }
    return '$base-$index';
  }

  /// Fichier principal `run/catalog.json`.
  File get catalogFile =>
      File('${runDirectory.path}${Platform.pathSeparator}catalog.json');

  /// Fichier `run/tasks/_order.json`.
  File get tasksOrderFile =>
      File('${tasksDirectory.path}${Platform.pathSeparator}_order.json');

  /// Fichier `run/requests/_order.json`.
  File get requestsOrderFile =>
      File('${requestsDirectory.path}${Platform.pathSeparator}_order.json');

  /// Fichier `run/chat.json`.
  File get chatFile =>
      File('${runDirectory.path}${Platform.pathSeparator}chat.json');

  /// Fichier `run/requests_chat.json`.
  File get requestsChatFile =>
      File('${runDirectory.path}${Platform.pathSeparator}requests_chat.json');

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final prev = _opQueue;
    final completer = Completer<void>();
    final next = prev.catchError((_) {}).then((_) => action());
    _opQueue = completer.future;
    return next.whenComplete(() {
      if (!completer.isCompleted) {
        completer.complete();
      }
    });
  }

  Future<T> _enqueueLoad<T>(Future<T> Function() action) =>
      _enqueue(() => guardLoad(action));

  Future<T> _enqueueSave<T>(Future<T> Function() action) => _enqueue(() {
    ensureWritable();
    return action();
  });

  /// Charge le catalogue Run depuis le disque (retourne [RunCatalog.empty] si absent).
  Future<RunCatalog> loadCatalog() {
    if (!runDirectory.existsSync()) {
      return Future<RunCatalog>.value(RunCatalog.empty);
    }
    return _enqueueLoad(() async {
      final hasMain = await catalogFile.exists();
      final hasTasksDir = await tasksDirectory.exists();
      final hasRequestsDir = await requestsDirectory.exists();
      if (!hasMain && !hasTasksDir && !hasRequestsDir) {
        return RunCatalog.empty;
      }

      DateTime? updatedAt;
      Map<RunRequestStatus, int>? wipLimits;
      var savedViews = const <RunRequestSavedView>[];
      if (hasMain) {
        final raw = await SpecStorageReader.readJson(catalogFile);
        if (raw is! Map) {
          throw const FormatException(
            'run/catalog.json doit être un objet JSON.',
          );
        }
        final payload = raw['data'] is Map ? raw['data'] as Map : raw;
        final rawUpdatedAt = payload['updatedAt'];
        if (rawUpdatedAt is String && rawUpdatedAt.trim().isNotEmpty) {
          updatedAt = DateTime.tryParse(rawUpdatedAt)?.toUtc();
        }
        wipLimits = RunCatalog.parseWipLimits(payload['kanbanWipLimits']);
        final rawViews = payload['savedViews'];
        if (rawViews is List) {
          savedViews = [
            for (final item in rawViews)
              if (item is Map) RunRequestSavedView.fromJson(item),
          ];
        }
      }

      final tasks = await _loadTasks();
      final requests = await _loadRequestsFrom(
        requestsDirectory,
        requestsOrderFile,
      );
      return RunCatalog(
        tasks: tasks,
        requests: requests,
        kanbanWipLimits: wipLimits,
        savedViews: savedViews,
        updatedAt: updatedAt,
      );
    });
  }

  /// Charge le registre multi-backlogs persisté dans `catalog.json` (retourne
  /// un registre par défaut rétrocompatible contenant uniquement le backlog
  /// racine si la clé `backlogs` est absente).
  Future<RequestsBacklogRegistry> loadBacklogRegistry({
    required RequestsBacklogScope scope,
  }) {
    if (!catalogFile.existsSync()) {
      return Future<RequestsBacklogRegistry>.value(
        RequestsBacklogRegistry.defaultForScope(scope),
      );
    }
    return _enqueueLoad(() async {
      if (!await catalogFile.exists()) {
        return RequestsBacklogRegistry.defaultForScope(scope);
      }
      final raw = await SpecStorageReader.readJson(catalogFile);
      if (raw is! Map) {
        return RequestsBacklogRegistry.defaultForScope(scope);
      }
      final payload = raw['data'] is Map ? raw['data'] as Map : raw;
      final rawBacklogs = payload['backlogs'];
      if (rawBacklogs is! List || rawBacklogs.isEmpty) {
        return RequestsBacklogRegistry.defaultForScope(scope);
      }
      final parsed = <RequestsBacklogDescriptor>[
        for (final item in rawBacklogs)
          if (item is Map) RequestsBacklogDescriptor.fromJson(item),
      ];
      if (parsed.isEmpty) {
        return RequestsBacklogRegistry.defaultForScope(scope);
      }
      final rawActive = (payload['activeBacklogId'] as String?)?.trim() ?? '';
      final activeId = parsed.any((b) => b.id == rawActive)
          ? rawActive
          : (parsed.where((b) => b.isActive).firstOrNull ?? parsed.first).id;
      return RequestsBacklogRegistry(
        backlogs: parsed,
        activeBacklogId: activeId,
      );
    });
  }

  /// Persiste le registre multi-backlogs [registry] dans `catalog.json` tout en
  /// préservant les autres champs déjà enregistrés (limites WIP, vues, date).
  Future<void> saveBacklogRegistry(RequestsBacklogRegistry registry) {
    registry.validate();
    return _enqueueSave(() async {
      final existingData = await _readRootCatalogDataMap();
      existingData['backlogs'] = [
        for (final b in registry.backlogs) b.toJson(),
      ];
      existingData['activeBacklogId'] = registry.activeBacklogId;
      await SpecStorageIo.writeJsonAtomicallyIfChanged(
        catalogFile,
        <String, Object?>{
          'format': _effectiveCatalogFormat,
          'version': storageVersion,
          'data': existingData,
        },
        nextTmpId: () => _tmpCounter++,
      );
    });
  }

  /// Charge le [RunCatalog] (demandes, limites WIP, vues) d'un [descriptor].
  Future<RunCatalog> loadCatalogForBacklog(
    RequestsBacklogDescriptor descriptor,
  ) {
    if (descriptor.usesRootStorage) {
      return loadCatalog();
    }
    final dir = directoryForBacklog(descriptor);
    if (!dir.existsSync()) {
      return Future<RunCatalog>.value(RunCatalog.empty);
    }
    return _enqueueLoad(() async {
      final catFile = catalogFileForBacklog(descriptor);
      final reqDir = requestsDirectoryForBacklog(descriptor);
      final orderFile = requestsOrderFileForBacklog(descriptor);
      final hasMain = await catFile.exists();
      final hasReqDir = await reqDir.exists();
      if (!hasMain && !hasReqDir) return RunCatalog.empty;

      DateTime? updatedAt;
      Map<RunRequestStatus, int>? wipLimits;
      var savedViews = const <RunRequestSavedView>[];
      if (hasMain) {
        final raw = await SpecStorageReader.readJson(catFile);
        if (raw is Map) {
          final payload = raw['data'] is Map ? raw['data'] as Map : raw;
          final rawUpdatedAt = payload['updatedAt'];
          if (rawUpdatedAt is String && rawUpdatedAt.trim().isNotEmpty) {
            updatedAt = DateTime.tryParse(rawUpdatedAt)?.toUtc();
          }
          wipLimits = RunCatalog.parseWipLimits(payload['kanbanWipLimits']);
          final rawViews = payload['savedViews'];
          if (rawViews is List) {
            savedViews = [
              for (final item in rawViews)
                if (item is Map) RunRequestSavedView.fromJson(item),
            ];
          }
        }
      }
      final requests = await _loadRequestsFrom(reqDir, orderFile);
      return RunCatalog(
        requests: requests,
        kanbanWipLimits: wipLimits,
        savedViews: savedViews,
        updatedAt: updatedAt,
      );
    });
  }

  /// Sauvegarde atomiquement le [RunCatalog] d'un [descriptor].
  Future<void> saveCatalogForBacklog(
    RequestsBacklogDescriptor descriptor,
    RunCatalog catalog,
  ) {
    if (descriptor.usesRootStorage) {
      return saveCatalog(catalog);
    }
    catalog.validate();
    return _enqueueSave(() async {
      final catFile = catalogFileForBacklog(descriptor);
      final reqDir = requestsDirectoryForBacklog(descriptor);
      final orderFile = requestsOrderFileForBacklog(descriptor);

      await SpecStorageIo.writeJsonAtomicallyIfChanged(
        catFile,
        <String, Object?>{
          'format': _effectiveCatalogFormat,
          'version': storageVersion,
          'data': <String, Object?>{
            'kanbanWipLimits': <String, int>{
              for (final e in catalog.kanbanWipLimits.entries)
                e.key.name: e.value,
            },
            if (catalog.savedViews.isNotEmpty)
              'savedViews': [for (final v in catalog.savedViews) v.toJson()],
            if (catalog.updatedAt != null)
              'updatedAt': catalog.updatedAt!.toUtc().toIso8601String(),
          },
        },
        nextTmpId: () => _tmpCounter++,
      );
      await _writeRequestsTo(reqDir, orderFile, catalog.requests);
    });
  }

  /// Charge l'historique du chat IA d'un backlog [descriptor].
  Future<List<SpecChatMessage>> loadRequestsChatMessagesForBacklog(
    RequestsBacklogDescriptor descriptor,
  ) => descriptor.usesRootStorage
      ? loadRequestsChatMessages()
      : _loadChatMessagesFrom(requestsChatFileForBacklog(descriptor));

  /// Sauvegarde l'historique du chat IA d'un backlog [descriptor].
  Future<void> saveRequestsChatMessagesForBacklog(
    RequestsBacklogDescriptor descriptor,
    List<SpecChatMessage> messages,
  ) => descriptor.usesRootStorage
      ? saveRequestsChatMessages(messages)
      : _saveChatMessagesTo(
          requestsChatFileForBacklog(descriptor),
          _effectiveRequestsChatFormat,
          messages,
        );

  /// Supprime les fichiers disque propres au backlog [descriptor] (sans toucher
  /// aux tâches récurrentes `tasks/` ni aux autres backlogs).
  Future<void> deleteBacklogStorage(RequestsBacklogDescriptor descriptor) =>
      _enqueueSave(() async {
        if (descriptor.usesRootStorage) {
          await SpecStorageIo.pruneUnexpectedFiles(
            requestsDirectory,
            const <String>{},
          );
          final attDir = attachmentsDirectoryForBacklog(descriptor);
          if (await attDir.exists()) {
            try {
              await attDir.delete(recursive: true);
            } catch (_) {}
          }
          if (await requestsChatFile.exists()) {
            try {
              await requestsChatFile.delete();
            } catch (_) {}
          }
          return;
        }
        final dir = directoryForBacklog(descriptor);
        if (await dir.exists()) {
          try {
            await dir.delete(recursive: true);
          } catch (_) {}
        }
      });

  Future<Map<String, Object?>> _readRootCatalogDataMap() async {
    if (!await catalogFile.exists()) return <String, Object?>{};
    // Une lecture échouée interrompt la sauvegarde : l'ignorer effacerait la
    // liste des backlogs.
    final raw = await SpecStorageReader.readJson(catalogFile);
    if (raw is! Map) {
      throw SpecStorageReadException(catalogFile.path, 'objet JSON attendu');
    }
    final payload = raw['data'] is Map ? raw['data'] as Map : raw;
    return <String, Object?>{
      for (final e in payload.entries) e.key.toString(): e.value,
    };
  }

  Future<List<RunRecurringTask>> _loadTasks() async {
    if (!await tasksDirectory.exists()) {
      return const <RunRecurringTask>[];
    }
    final files = <File>[];
    await for (final entity in tasksDirectory.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = SpecStorageIo.fileNameOf(entity.path);
      if (name.contains('.tmp.') ||
          name == '_order.json' ||
          !name.toLowerCase().endsWith('.json')) {
        continue;
      }
      files.add(entity);
    }
    files.sort(
      (a, b) => SpecStorageIo.fileNameOf(a.path)
          .toLowerCase()
          .compareTo(SpecStorageIo.fileNameOf(b.path).toLowerCase()),
    );

    final parsed = await Future.wait<RunRecurringTask>(
      files.map((file) async {
        final decoded = await SpecStorageReader.readJson(file);
        final payload = (decoded is Map && decoded['data'] is Map)
            ? decoded['data']
            : decoded;
        return SpecStorageReader.parse(file, () => RunRecurringTask.fromJson(payload));
      }),
    );

    if (!await tasksOrderFile.exists()) return parsed;
    try {
      final rawOrder = await SpecStorageReader.readJson(tasksOrderFile);
      final ids = rawOrder is Map ? rawOrder['ids'] : null;
      if (ids is! List) return parsed;
      final byId = <String, RunRecurringTask>{
        for (final task in parsed) task.id: task,
      };
      final ordered = <RunRecurringTask>[];
      final placed = <String>{};
      for (final rawId in ids) {
        if (rawId is! String) continue;
        final item = byId[rawId];
        if (item != null && placed.add(rawId)) {
          ordered.add(item);
        }
      }
      for (final task in parsed) {
        if (placed.add(task.id)) {
          ordered.add(task);
        }
      }
      return ordered;
    } catch (_) {
      return parsed;
    }
  }

  Future<List<RunRequest>> _loadRequestsFrom(
    Directory targetDir,
    File orderFile,
  ) async {
    if (!await targetDir.exists()) {
      return const <RunRequest>[];
    }
    final files = <File>[];
    await for (final entity in targetDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = SpecStorageIo.fileNameOf(entity.path);
      if (name.contains('.tmp.') ||
          name == '_order.json' ||
          !name.toLowerCase().endsWith('.json')) {
        continue;
      }
      files.add(entity);
    }
    files.sort(
      (a, b) => SpecStorageIo.fileNameOf(a.path)
          .toLowerCase()
          .compareTo(SpecStorageIo.fileNameOf(b.path).toLowerCase()),
    );

    final parsed = await Future.wait<RunRequest>(
      files.map((file) async {
        final decoded = await SpecStorageReader.readJson(file);
        final payload = (decoded is Map && decoded['data'] is Map)
            ? decoded['data']
            : decoded;
        return SpecStorageReader.parse(file, () => RunRequest.fromJson(payload));
      }),
    );

    if (!await orderFile.exists()) return parsed;
    try {
      final rawOrder = await SpecStorageReader.readJson(orderFile);
      final ids = rawOrder is Map ? rawOrder['ids'] : null;
      if (ids is! List) return parsed;
      final byId = <String, RunRequest>{
        for (final req in parsed) req.id: req,
      };
      final ordered = <RunRequest>[];
      final placed = <String>{};
      for (final rawId in ids) {
        if (rawId is! String) continue;
        final item = byId[rawId];
        if (item != null && placed.add(rawId)) {
          ordered.add(item);
        }
      }
      for (final req in parsed) {
        if (placed.add(req.id)) {
          ordered.add(req);
        }
      }
      return ordered;
    } catch (_) {
      return parsed;
    }
  }

  Future<void> _writeRequestsTo(
    Directory targetDir,
    File orderFile,
    List<RunRequest> requests,
  ) async {
    final requestFileMap = SpecStorageSlug.assignUniqueJsonFiles<RunRequest>(
      requests,
      labelFor: (r) => '${r.code}-${r.title}',
      idFor: (r) => r.id,
      fallback: 'run-request',
      separator: '-',
    );

    final keepRequestFiles = <String>{...requestFileMap.keys};
    final writes = <Future<bool>>[];
    if (requests.isNotEmpty) {
      keepRequestFiles.add('_order.json');
      writes.add(
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          orderFile,
          <String, Object?>{
            'format': orderFormat,
            'version': storageVersion,
            'ids': [for (final r in requests) r.id],
          },
          nextTmpId: () => _tmpCounter++,
        ),
      );
    }

    for (final entry in requestFileMap.entries) {
      writes.add(
        SpecStorageIo.writeJsonAtomicallyIfChanged(
          File('${targetDir.path}${Platform.pathSeparator}${entry.key}'),
          <String, Object?>{
            'format': _effectiveRequestFormat,
            'version': storageVersion,
            'data': entry.value.toJson(),
          },
          nextTmpId: () => _tmpCounter++,
        ),
      );
    }

    if (writes.isNotEmpty) {
      await Future.wait(writes);
    }
    await SpecStorageIo.pruneUnexpectedFiles(targetDir, keepRequestFiles);
  }

  /// Sauvegarde incrémentalement et atomiquement [catalog] sur disque.
  Future<void> saveCatalog(RunCatalog catalog) {
    catalog.validate();
    return _enqueueSave(() async {
      final existingData = await _readRootCatalogDataMap();
      final nextData = <String, Object?>{
        if (existingData['backlogs'] != null)
          'backlogs': existingData['backlogs'],
        if (existingData['activeBacklogId'] != null)
          'activeBacklogId': existingData['activeBacklogId'],
        'kanbanWipLimits': <String, int>{
          for (final e in catalog.kanbanWipLimits.entries) e.key.name: e.value,
        },
        if (catalog.savedViews.isNotEmpty)
          'savedViews': [for (final v in catalog.savedViews) v.toJson()],
        if (catalog.updatedAt != null)
          'updatedAt': catalog.updatedAt!.toUtc().toIso8601String(),
      };
      await SpecStorageIo.writeJsonAtomicallyIfChanged(
        catalogFile,
        <String, Object?>{
          'format': _effectiveCatalogFormat,
          'version': storageVersion,
          'data': nextData,
        },
        nextTmpId: () => _tmpCounter++,
      );

      final taskFileMap = SpecStorageSlug.assignUniqueJsonFiles<RunRecurringTask>(
        catalog.tasks,
        labelFor: (t) => '${t.code}-${t.title}',
        idFor: (t) => t.id,
        fallback: 'run-task',
        separator: '-',
      );

      final keepTaskFiles = <String>{...taskFileMap.keys};
      final writes = <Future<bool>>[];
      if (catalog.tasks.isNotEmpty) {
        keepTaskFiles.add('_order.json');
        writes.add(
          SpecStorageIo.writeJsonAtomicallyIfChanged(
            tasksOrderFile,
            <String, Object?>{
              'format': orderFormat,
              'version': storageVersion,
              'ids': [for (final t in catalog.tasks) t.id],
            },
            nextTmpId: () => _tmpCounter++,
          ),
        );
      }

      for (final entry in taskFileMap.entries) {
        writes.add(
          SpecStorageIo.writeJsonAtomicallyIfChanged(
            File('${tasksDirectory.path}${Platform.pathSeparator}${entry.key}'),
            <String, Object?>{
              'format': taskFormat,
              'version': storageVersion,
              'data': entry.value.toJson(),
            },
            nextTmpId: () => _tmpCounter++,
          ),
        );
      }

      if (writes.isNotEmpty) {
        await Future.wait(writes);
      }
      await SpecStorageIo.pruneUnexpectedFiles(tasksDirectory, keepTaskFiles);
      await _writeRequestsTo(
        requestsDirectory,
        requestsOrderFile,
        catalog.requests,
      );
    });
  }

  /// Charge l'historique du chat IA Tâches Run.
  Future<List<SpecChatMessage>> loadChatMessages() =>
      _loadChatMessagesFrom(chatFile);

  /// Sauvegarde atomiquement l'historique [messages] du chat IA Tâches Run.
  Future<void> saveChatMessages(List<SpecChatMessage> messages) =>
      _saveChatMessagesTo(chatFile, chatFormat, messages);

  /// Charge l'historique du chat IA Demandes Run.
  Future<List<SpecChatMessage>> loadRequestsChatMessages() =>
      _loadChatMessagesFrom(requestsChatFile);

  /// Sauvegarde atomiquement l'historique [messages] du chat IA Demandes.
  Future<void> saveRequestsChatMessages(List<SpecChatMessage> messages) =>
      _saveChatMessagesTo(
        requestsChatFile,
        _effectiveRequestsChatFormat,
        messages,
      );

  Future<List<SpecChatMessage>> _loadChatMessagesFrom(File file) {
    if (!file.existsSync()) {
      return Future<List<SpecChatMessage>>.value(const <SpecChatMessage>[]);
    }
    return _enqueueLoad(() async {
      if (!await file.exists()) {
        return const <SpecChatMessage>[];
      }
      final raw = await SpecStorageReader.readJson(file);
      if (raw is! Map) {
        return const <SpecChatMessage>[];
      }
      final rawItems = raw['items'];
      if (rawItems is! List) {
        return const <SpecChatMessage>[];
      }
      return List<SpecChatMessage>.unmodifiable([
        for (final item in rawItems) SpecChatMessage.fromJson(item),
      ]);
    });
  }

  Future<void> _saveChatMessagesTo(
    File file,
    String format,
    List<SpecChatMessage> messages,
  ) => _enqueueSave(() async {
    await SpecStorageIo.writeJsonAtomicallyIfChanged(
      file,
      <String, Object?>{
        'format': format,
        'version': storageVersion,
        'items': [for (final m in messages) m.toJson()],
      },
      nextTmpId: () => _tmpCounter++,
    );
  });

  static ({String stem, String extension}) _splitAttachmentFileName(
    String rawName, {
    required String mimeType,
  }) {
    final baseName = SpecStorageIo.fileNameOf(rawName.trim());
    final dot = baseName.lastIndexOf('.');
    String stem;
    String ext = '';
    if (dot > 0 && dot < baseName.length - 1) {
      stem = baseName.substring(0, dot);
      ext = baseName
          .substring(dot + 1)
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]'), '');
    } else {
      stem = baseName;
    }
    if (ext.isEmpty) {
      ext = switch (mimeType) {
        'image/png' => 'png',
        'image/jpeg' || 'image/jpg' => 'jpg',
        'image/gif' => 'gif',
        'image/webp' => 'webp',
        'image/bmp' => 'bmp',
        'application/pdf' => 'pdf',
        'text/plain' => 'txt',
        'text/markdown' => 'md',
        'text/csv' => 'csv',
        'application/json' => 'json',
        'application/zip' => 'zip',
        _ => 'bin',
      };
    }
    return (stem: stem, extension: ext);
  }

  static String _fnv1a64Hex(Uint8List bytes) {
    final prime = BigInt.parse('1099511628211');
    final mask = BigInt.parse('ffffffffffffffff', radix: 16);
    var hash = BigInt.parse('cbf29ce484222325', radix: 16);
    for (final byte in bytes) {
      hash = ((hash ^ BigInt.from(byte)) * prime) & mask;
    }
    return hash.toRadixString(16).padLeft(16, '0').substring(0, 12);
  }
}
