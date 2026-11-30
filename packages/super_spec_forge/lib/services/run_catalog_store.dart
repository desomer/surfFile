/// Persistance locale des tâches récurrentes Run ([RunCatalogStore]).
///
/// Stocke le catalogue Run dans `<rootDirectory>/run/` selon un découpage
/// adapté à Git :
/// - `<rootDirectory>/run/catalog.json` (métadonnées et date de mise à jour) ;
/// - `<rootDirectory>/run/tasks/<slug>.json` (1 fichier par tâche + `_order.json`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../models/run/run_recurring_task.dart';
import '../models/spec_stage_chat.dart';
import 'spec_project_store.dart';
import 'spec_storage_slug.dart';

/// Magasin disque persistant le [RunCatalog] des tâches récurrentes et son chat IA.
class RunCatalogStore {
  /// Crée un store ancré sur [rootDirectory] (ou `~/.super_spec_forge` par défaut).
  RunCatalogStore([Directory? rootDirectory])
    : rootDirectory = rootDirectory ?? SpecProjectStore.defaultRootDirectory();

  /// Identifiant de format du fichier principal `run/catalog.json`.
  static const String catalogFormat = 'super_spec_forge.run_catalog';

  /// Identifiant de format d'un fichier tâche unitaire.
  static const String taskFormat = 'super_spec_forge.run_task';

  /// Identifiant de format du fichier d'ordre `_order.json`.
  static const String orderFormat = 'super_spec_forge.order';

  /// Identifiant de format du fichier chat Run.
  static const String chatFormat = 'super_spec_forge.run_chat';

  /// Version courante du format persisté.
  static const int storageVersion = 1;

  /// Dossier racine du workspace.
  final Directory rootDirectory;

  Future<void> _opQueue = Future<void>.value();
  int _tmpCounter = 0;

  /// Sous-dossier `run/`.
  Directory get runDirectory =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}run');

  /// Sous-dossier `run/tasks/`.
  Directory get tasksDirectory =>
      Directory('${runDirectory.path}${Platform.pathSeparator}tasks');

  /// Fichier principal `run/catalog.json`.
  File get catalogFile =>
      File('${runDirectory.path}${Platform.pathSeparator}catalog.json');

  /// Fichier `run/tasks/_order.json`.
  File get tasksOrderFile =>
      File('${tasksDirectory.path}${Platform.pathSeparator}_order.json');

  /// Fichier `run/chat.json`.
  File get chatFile =>
      File('${runDirectory.path}${Platform.pathSeparator}chat.json');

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

  /// Charge le catalogue Run depuis le disque (retourne [RunCatalog.empty] si absent).
  Future<RunCatalog> loadCatalog() {
    if (!runDirectory.existsSync()) {
      return Future<RunCatalog>.value(RunCatalog.empty);
    }
    return _enqueue(() async {
      final hasMain = await catalogFile.exists();
      final hasTasksDir = await tasksDirectory.exists();
      if (!hasMain && !hasTasksDir) {
        return RunCatalog.empty;
      }

      DateTime? updatedAt;
      if (hasMain) {
        final raw = jsonDecode(await catalogFile.readAsString());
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
      }

      final tasks = await _loadTasks();
      return RunCatalog(tasks: tasks, updatedAt: updatedAt);
    });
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
        final decoded = jsonDecode(await file.readAsString());
        final payload = (decoded is Map && decoded['data'] is Map)
            ? decoded['data']
            : decoded;
        return RunRecurringTask.fromJson(payload);
      }),
    );

    if (!await tasksOrderFile.exists()) return parsed;
    try {
      final rawOrder = jsonDecode(await tasksOrderFile.readAsString());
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

  /// Sauvegarde incrémentalement et atomiquement [catalog] sur disque.
  Future<void> saveCatalog(RunCatalog catalog) {
    catalog.validate();
    return _enqueue(() async {
      await SpecStorageIo.writeJsonAtomicallyIfChanged(
        catalogFile,
        <String, Object?>{
          'format': catalogFormat,
          'version': storageVersion,
          'data': <String, Object?>{
            if (catalog.updatedAt != null)
              'updatedAt': catalog.updatedAt!.toUtc().toIso8601String(),
          },
        },
        nextTmpId: () => _tmpCounter++,
      );

      final fileMap = SpecStorageSlug.assignUniqueJsonFiles<RunRecurringTask>(
        catalog.tasks,
        labelFor: (t) => '${t.code}-${t.title}',
        idFor: (t) => t.id,
        fallback: 'run-task',
        separator: '-',
      );

      final keepFiles = <String>{...fileMap.keys};
      final writes = <Future<bool>>[];
      if (catalog.tasks.isNotEmpty) {
        keepFiles.add('_order.json');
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

      for (final entry in fileMap.entries) {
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
      await SpecStorageIo.pruneUnexpectedFiles(tasksDirectory, keepFiles);
    });
  }

  /// Charge l'historique du chat IA Run.
  Future<List<SpecChatMessage>> loadChatMessages() {
    if (!chatFile.existsSync()) {
      return Future<List<SpecChatMessage>>.value(const <SpecChatMessage>[]);
    }
    return _enqueue(() async {
      if (!await chatFile.exists()) {
        return const <SpecChatMessage>[];
      }
      final raw = jsonDecode(await chatFile.readAsString());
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

  /// Sauvegarde atomiquement l'historique [messages] du chat IA Run.
  Future<void> saveChatMessages(List<SpecChatMessage> messages) => _enqueue(
    () async {
      await SpecStorageIo.writeJsonAtomicallyIfChanged(
        chatFile,
        <String, Object?>{
          'format': chatFormat,
          'version': storageVersion,
          'items': [for (final m in messages) m.toJson()],
        },
        nextTmpId: () => _tmpCounter++,
      );
    },
  );
}
