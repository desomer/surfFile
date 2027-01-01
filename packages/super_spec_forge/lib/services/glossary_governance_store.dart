/// Persistance locale de la Gouvernance Glossaire Design ([GlossaryGovernanceStore]).
///
/// Stocke le référentiel global dans un découpage adapté à Git :
/// - `<rootDirectory>/glossary_governance/governance.json` (politique, morphologie, exceptions, date) ;
/// - `<rootDirectory>/glossary_governance/rules/<slug>.json` (1 fichier par règle anti-synonyme + `_order.json`) ;
/// - `<rootDirectory>/glossary_governance/chat.json` (historique du chat IA dédié).
library;

import 'dart:async';
import 'dart:io';

import '../models/glossary_governance.dart';
import '../models/spec_stage_chat.dart';
import 'spec_project_store.dart';
import 'spec_storage_slug.dart';
import 'spec_store_load_guard.dart';

/// Magasin disque persistant le [GlossaryGovernanceCatalog] et son historique IA.
class GlossaryGovernanceStore with SpecStoreLoadGuard {
  /// Crée un store ancré sur [rootDirectory] (ou `~/.super_spec_forge` par défaut).
  GlossaryGovernanceStore([Directory? rootDirectory])
    : rootDirectory = rootDirectory ?? SpecProjectStore.defaultRootDirectory();

  /// Identifiant de format du fichier principal `governance.json`.
  static const String governanceFormat = 'super_spec_forge.glossary_governance';

  /// Identifiant de format d'un fichier règle unitaire.
  static const String ruleFormat = 'super_spec_forge.glossary_governance_rule';

  /// Identifiant de format du fichier d'ordre `_order.json`.
  static const String orderFormat = 'super_spec_forge.order';

  /// Identifiant de format du fichier chat IA dédié.
  static const String chatFormat = 'super_spec_forge.glossary_governance_chat';

  /// Version courante du format persisté.
  static const int storageVersion = 1;

  /// Dossier racine du workspace.
  @override
  final Directory rootDirectory;

  @override
  String get storageLabel => 'Gouvernance du glossaire';

  Future<void> _opQueue = Future<void>.value();
  int _tmpCounter = 0;

  /// Sous-dossier `glossary_governance/`.
  Directory get governanceDirectory => Directory(
    '${rootDirectory.path}${Platform.pathSeparator}glossary_governance',
  );

  /// Sous-dossier `glossary_governance/rules/`.
  Directory get rulesDirectory =>
      Directory('${governanceDirectory.path}${Platform.pathSeparator}rules');

  /// Fichier principal `glossary_governance/governance.json`.
  File get governanceFile => File(
    '${governanceDirectory.path}${Platform.pathSeparator}governance.json',
  );

  /// Fichier d'ordre `glossary_governance/rules/_order.json`.
  File get rulesOrderFile =>
      File('${rulesDirectory.path}${Platform.pathSeparator}_order.json');

  /// Fichier `glossary_governance/chat.json`.
  File get chatFile =>
      File('${governanceDirectory.path}${Platform.pathSeparator}chat.json');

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

  /// Charge le catalogue depuis le disque (retourne [GlossaryGovernanceCatalog.empty] si absent).
  Future<GlossaryGovernanceCatalog> loadCatalog() {
    if (!governanceDirectory.existsSync()) {
      return Future<GlossaryGovernanceCatalog>.value(
        GlossaryGovernanceCatalog.empty,
      );
    }
    return _enqueueLoad(() async {
    final hasMain = await governanceFile.exists();
    final hasRulesDir = await rulesDirectory.exists();
    if (!hasMain && !hasRulesDir) {
      return GlossaryGovernanceCatalog.empty;
    }

    var policy = GlossaryGovernancePolicy.defaults;
    var exceptions = const <GlossaryContextException>[];
    var dismissedViolationIds = const <String>[];
    DateTime? updatedAt;

    if (hasMain) {
      final raw = await SpecStorageReader.readJson(governanceFile);
      if (raw is! Map) {
        throw const FormatException(
          'glossary_governance/governance.json doit être un objet JSON.',
        );
      }
      final payload = raw['data'] is Map ? raw['data'] as Map : raw;
      policy = GlossaryGovernancePolicy.fromJson(payload['policy']);
      exceptions = <GlossaryContextException>[
        if (payload['exceptions'] is List)
          for (final item in payload['exceptions'] as List)
            GlossaryContextException.fromJson(item),
      ];
      dismissedViolationIds = <String>[
        if (payload['dismissedViolationIds'] is List)
          for (final item in payload['dismissedViolationIds'] as List)
            if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
      final rawUpdatedAt = payload['updatedAt'];
      if (rawUpdatedAt is String && rawUpdatedAt.trim().isNotEmpty) {
        updatedAt = DateTime.tryParse(rawUpdatedAt)?.toUtc();
      }
    }

    final rules = await _loadRules();
    return GlossaryGovernanceCatalog(
      policy: policy,
      rules: rules,
      exceptions: exceptions,
      dismissedViolationIds: dismissedViolationIds,
      updatedAt: updatedAt,
    );
    });
  }

  Future<List<GlossaryToxicSynonymRule>> _loadRules() async {
    if (!await rulesDirectory.exists()) {
      return const <GlossaryToxicSynonymRule>[];
    }
    final files = <File>[];
    await for (final entity in rulesDirectory.list(followLinks: false)) {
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

    final parsed = await Future.wait<GlossaryToxicSynonymRule>(
      files.map((file) async {
        final decoded = await SpecStorageReader.readJson(file);
        final payload = (decoded is Map && decoded['data'] is Map)
            ? decoded['data']
            : decoded;
        return SpecStorageReader.parse(file, () => GlossaryToxicSynonymRule.fromJson(payload));
      }),
    );

    if (!await rulesOrderFile.exists()) return parsed;
    try {
      final rawOrder = await SpecStorageReader.readJson(rulesOrderFile);
      final ids = rawOrder is Map ? rawOrder['ids'] : null;
      if (ids is! List) return parsed;
      final byId = <String, GlossaryToxicSynonymRule>{
        for (final rule in parsed) rule.id: rule,
      };
      final ordered = <GlossaryToxicSynonymRule>[];
      final placed = <String>{};
      for (final rawId in ids) {
        if (rawId is! String) continue;
        final item = byId[rawId];
        if (item != null && placed.add(rawId)) {
          ordered.add(item);
        }
      }
      for (final rule in parsed) {
        if (placed.add(rule.id)) {
          ordered.add(rule);
        }
      }
      return ordered;
    } catch (_) {
      return parsed;
    }
  }

  /// Sauvegarde incrémentalement et atomiquement [catalog] sur disque.
  Future<void> saveCatalog(GlossaryGovernanceCatalog catalog) {
    catalog.validate();
    return _enqueueSave(() async {
      await SpecStorageIo.writeJsonAtomicallyIfChanged(
        governanceFile,
        <String, Object?>{
          'format': governanceFormat,
          'version': storageVersion,
          'data': <String, Object?>{
            'policy': catalog.policy.toJson(),
            'exceptions': <Map<String, Object?>>[
              for (final ex in catalog.exceptions) ex.toJson(),
            ],
            if (catalog.dismissedViolationIds.isNotEmpty)
              'dismissedViolationIds': catalog.dismissedViolationIds,
            if (catalog.updatedAt != null)
              'updatedAt': catalog.updatedAt!.toUtc().toIso8601String(),
          },
        },
        nextTmpId: () => _tmpCounter++,
      );

      final fileMap =
          SpecStorageSlug.assignUniqueJsonFiles<GlossaryToxicSynonymRule>(
            catalog.rules,
            labelFor: (r) => r.canonicalTerm,
            idFor: (r) => r.id,
            fallback: 'rule',
            separator: '-',
          );

      final keepFiles = <String>{...fileMap.keys};
      final writes = <Future<bool>>[];
      if (catalog.rules.isNotEmpty) {
        keepFiles.add('_order.json');
        writes.add(
          SpecStorageIo.writeJsonAtomicallyIfChanged(
            rulesOrderFile,
            <String, Object?>{
              'format': orderFormat,
              'version': storageVersion,
              'ids': <String>[for (final r in catalog.rules) r.id],
            },
            nextTmpId: () => _tmpCounter++,
          ),
        );
      }

      for (final entry in fileMap.entries) {
        writes.add(
          SpecStorageIo.writeJsonAtomicallyIfChanged(
            File('${rulesDirectory.path}${Platform.pathSeparator}${entry.key}'),
            <String, Object?>{
              'format': ruleFormat,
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
      await SpecStorageIo.pruneUnexpectedFiles(rulesDirectory, keepFiles);
    });
  }

  /// Charge l'historique du chat IA dédié à la Gouvernance Glossaire.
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
      return List<SpecChatMessage>.unmodifiable(<SpecChatMessage>[
        for (final item in rawItems) SpecChatMessage.fromJson(item),
      ]);
    });
  }

  /// Sauvegarde atomiquement l'historique [messages] du chat IA dédié.
  Future<void> saveChatMessages(List<SpecChatMessage> messages) => _enqueueSave(
    () async {
      await SpecStorageIo.writeJsonAtomicallyIfChanged(
        chatFile,
        <String, Object?>{
          'format': chatFormat,
          'version': storageVersion,
          'items': <Map<String, Object?>>[for (final m in messages) m.toJson()],
        },
        nextTmpId: () => _tmpCounter++,
      );
    },
  );
}
