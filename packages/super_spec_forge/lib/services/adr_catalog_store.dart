/// Persistance locale des Architecture Decision Records ([AdrCatalogStore]).
///
/// Stocke le catalogue d'ADR dans `<rootDirectory>/adrs/` selon un découpage
/// adapté à Git :
/// - `<rootDirectory>/adrs/catalog.json` (métadonnées et date de mise à jour) ;
/// - `<rootDirectory>/adrs/records/<slug>.json` (1 fichier par ADR + `_order.json`) ;
/// - `<rootDirectory>/adrs/chat.json` (historique du chat IA Architecte ADR).
library;

import 'dart:async';
import 'dart:io';

import '../models/architecture_decision_record.dart';
import '../models/spec_stage_chat.dart';
import 'spec_project_store.dart';
import 'spec_storage_slug.dart';
import 'spec_store_load_guard.dart';

/// Magasin disque persistant l'[AdrCatalog] et l'historique du chat IA ADR.
class AdrCatalogStore with SpecStoreLoadGuard {
  /// Crée un store ancré sur [rootDirectory] (ou `~/.super_spec_forge` par défaut).
  AdrCatalogStore([Directory? rootDirectory])
    : rootDirectory = rootDirectory ?? SpecProjectStore.defaultRootDirectory();

  /// Identifiant de format du fichier principal `adrs/catalog.json`.
  static const String catalogFormat = 'super_spec_forge.adr_catalog';

  /// Identifiant de format d'un fichier ADR unitaire.
  static const String recordFormat = 'super_spec_forge.adr_record';

  /// Identifiant de format du fichier d'ordre `_order.json`.
  static const String orderFormat = 'super_spec_forge.order';

  /// Identifiant de format du fichier chat ADR.
  static const String chatFormat = 'super_spec_forge.adr_chat';

  /// Version courante du format persisté.
  static const int storageVersion = 1;

  /// Dossier racine du workspace.
  @override
  final Directory rootDirectory;

  @override
  String get storageLabel => 'Décisions d’architecture';

  Future<void> _opQueue = Future<void>.value();
  int _tmpCounter = 0;

  /// Sous-dossier `adrs/`.
  Directory get adrsDirectory =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}adrs');

  /// Sous-dossier `adrs/records/`.
  Directory get recordsDirectory =>
      Directory('${adrsDirectory.path}${Platform.pathSeparator}records');

  /// Fichier principal `adrs/catalog.json`.
  File get catalogFile =>
      File('${adrsDirectory.path}${Platform.pathSeparator}catalog.json');

  /// Fichier `adrs/records/_order.json`.
  File get recordsOrderFile =>
      File('${recordsDirectory.path}${Platform.pathSeparator}_order.json');

  /// Fichier `adrs/chat.json`.
  File get chatFile =>
      File('${adrsDirectory.path}${Platform.pathSeparator}chat.json');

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

  /// Charge le catalogue ADR depuis le disque (retourne [AdrCatalog.empty] si absent).
  Future<AdrCatalog> loadCatalog() {
    if (!adrsDirectory.existsSync()) {
      return Future<AdrCatalog>.value(AdrCatalog.empty);
    }
    return _enqueueLoad(() async {
    final hasMain = await catalogFile.exists();
    final hasRecordsDir = await recordsDirectory.exists();
    if (!hasMain && !hasRecordsDir) {
      return AdrCatalog.empty;
    }

    DateTime? updatedAt;
    if (hasMain) {
      final raw = await SpecStorageReader.readJson(catalogFile);
      if (raw is! Map) {
        throw const FormatException('adrs/catalog.json doit être un objet JSON.');
      }
      final payload = raw['data'] is Map ? raw['data'] as Map : raw;
      final rawUpdatedAt = payload['updatedAt'];
      if (rawUpdatedAt is String && rawUpdatedAt.trim().isNotEmpty) {
        updatedAt = DateTime.tryParse(rawUpdatedAt)?.toUtc();
      }
    }

    final records = await _loadRecords();
    return AdrCatalog(records: records, updatedAt: updatedAt);
    });
  }

  Future<List<ArchitectureDecisionRecord>> _loadRecords() async {
    if (!await recordsDirectory.exists()) {
      return const <ArchitectureDecisionRecord>[];
    }
    final files = <File>[];
    await for (final entity in recordsDirectory.list(followLinks: false)) {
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

    final parsed = await Future.wait<ArchitectureDecisionRecord>(
      files.map((file) async {
        final decoded = await SpecStorageReader.readJson(file);
        final payload = (decoded is Map && decoded['data'] is Map)
            ? decoded['data']
            : decoded;
        return SpecStorageReader.parse(file, () => ArchitectureDecisionRecord.fromJson(payload));
      }),
    );

    if (!await recordsOrderFile.exists()) return parsed;
    try {
      final rawOrder = await SpecStorageReader.readJson(recordsOrderFile);
      final ids = rawOrder is Map ? rawOrder['ids'] : null;
      if (ids is! List) return parsed;
      final byId = <String, ArchitectureDecisionRecord>{
        for (final record in parsed) record.id: record,
      };
      final ordered = <ArchitectureDecisionRecord>[];
      final placed = <String>{};
      for (final rawId in ids) {
        if (rawId is! String) continue;
        final item = byId[rawId];
        if (item != null && placed.add(rawId)) {
          ordered.add(item);
        }
      }
      for (final record in parsed) {
        if (placed.add(record.id)) {
          ordered.add(record);
        }
      }
      return ordered;
    } catch (_) {
      return parsed;
    }
  }

  /// Sauvegarde incrémentalement et atomiquement [catalog] sur disque.
  Future<void> saveCatalog(AdrCatalog catalog) {
    catalog.validate();
    return _enqueueSave(() async {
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

      final fileMap =
          SpecStorageSlug.assignUniqueJsonFiles<ArchitectureDecisionRecord>(
            catalog.records,
            labelFor: (r) => '${r.code}-${r.title}',
            idFor: (r) => r.id,
            fallback: 'adr',
            separator: '-',
          );

      final keepFiles = <String>{...fileMap.keys};
      final writes = <Future<bool>>[];
      if (catalog.records.isNotEmpty) {
        keepFiles.add('_order.json');
        writes.add(
          SpecStorageIo.writeJsonAtomicallyIfChanged(
            recordsOrderFile,
            <String, Object?>{
              'format': orderFormat,
              'version': storageVersion,
              'ids': [for (final r in catalog.records) r.id],
            },
            nextTmpId: () => _tmpCounter++,
          ),
        );
      }

      for (final entry in fileMap.entries) {
        writes.add(
          SpecStorageIo.writeJsonAtomicallyIfChanged(
            File(
              '${recordsDirectory.path}${Platform.pathSeparator}${entry.key}',
            ),
            <String, Object?>{
              'format': recordFormat,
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
      await SpecStorageIo.pruneUnexpectedFiles(recordsDirectory, keepFiles);
    });
  }

  /// Charge l'historique du chat IA Architecte ADR.
  Future<List<SpecChatMessage>> loadChatMessages() {
    if (!chatFile.existsSync()) {
      return Future<List<SpecChatMessage>>.value(const <SpecChatMessage>[]);
    }
    return _enqueueLoad(() async {
    if (!await chatFile.exists()) {
      return const <SpecChatMessage>[];
    }
    final raw = await SpecStorageReader.readJson(chatFile);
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

  /// Sauvegarde atomiquement l'historique [messages] du chat IA ADR.
  Future<void> saveChatMessages(List<SpecChatMessage> messages) => _enqueueSave(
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
