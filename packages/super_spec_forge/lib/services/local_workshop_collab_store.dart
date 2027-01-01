/// Persistance locale machine (hors Git) des sessions collaboratives
/// Party Mode et Advanced Elicitation ainsi que des presets personnalisés
/// ([LocalWorkshopCollabStore]).
///
/// Arborescence cible (ignorée par `.gitignore`) :
/// - `<workspaceRoot>/.local/workshop_collab/index.json`
/// - `<workspaceRoot>/.local/workshop_collab/sessions/<session-id>.json`
/// - `<workspaceRoot>/.local/workshop_collab/custom_presets.json`
library;

import 'dart:convert';
import 'dart:io';

import '../models/collab/workshop_collab_session.dart';
import 'spec_storage_slug.dart';
import 'spec_store_load_guard.dart';
import 'spec_workspace_store.dart';

/// Store disque lisant et enregistrant les sessions Party Mode / Élicitation
/// avancée sous `<workspaceRoot>/.local/workshop_collab/`.
class LocalWorkshopCollabStore with SpecStoreLoadGuard {
  /// Crée un store rattaché au dossier workspace [rootDirectory].
  LocalWorkshopCollabStore([Directory? rootDirectory])
    : rootDirectory =
          rootDirectory ?? SpecWorkspaceStore.defaultRootDirectory();

  /// Dossier racine du workspace `super_spec_forge`.
  @override
  final Directory rootDirectory;

  /// Seuls les participants et lentilles sont verrouillés : l'index des
  /// sessions, lui, se reconstruit.
  @override
  String get storageLabel => 'Participants et lentilles personnalisés';

  Directory get _collabDir => Directory(
    '${rootDirectory.path}${Platform.pathSeparator}.local'
    '${Platform.pathSeparator}workshop_collab',
  );

  Directory get _sessionsDir =>
      Directory('${_collabDir.path}${Platform.pathSeparator}sessions');

  /// Fichier d'index léger des sessions locales.
  File get indexFile =>
      File('${_collabDir.path}${Platform.pathSeparator}index.json');

  /// Fichier des personas et lentilles personnalisés locaux.
  File get customPresetsFile =>
      File('${_collabDir.path}${Platform.pathSeparator}custom_presets.json');

  /// Retourne le fichier JSON correspondant à [sessionId].
  File sessionFileFor(String sessionId) {
    final safeName = SpecStorageSlug.slugify(sessionId, fallback: 'session');
    return File('${_sessionsDir.path}${Platform.pathSeparator}$safeName.json');
  }

  /// Charge la liste triée (plus récent d'abord) des entrées d'index locales.
  ///
  /// Un index illisible est reconstruit depuis les fichiers de session : le
  /// croire vide ferait perdre de vue toutes les sessions à la sauvegarde.
  Future<List<WorkshopCollabSessionIndexEntry>> loadIndex() async {
    if (!indexFile.existsSync()) {
      return const <WorkshopCollabSessionIndexEntry>[];
    }
    final entries = _readIndex() ?? await _rebuildIndex();
    entries.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List<WorkshopCollabSessionIndexEntry>.unmodifiable(entries);
  }

  /// Entrées de l'index, ou `null` si une partie est illisible.
  List<WorkshopCollabSessionIndexEntry>? _readIndex() {
    try {
      final decoded = jsonDecode(indexFile.readAsStringSync());
      final rawList = decoded is Map ? decoded['sessions'] : decoded;
      if (rawList is! List) return null;
      return <WorkshopCollabSessionIndexEntry>[
        for (final item in rawList)
          if (WorkshopCollabSessionIndexEntry.fromJson(item) case final entry
              when entry.id.isNotEmpty && entry.scopeKey.isNotEmpty)
            entry,
      ];
    } catch (_) {
      return null;
    }
  }

  Future<List<WorkshopCollabSessionIndexEntry>> _rebuildIndex() async {
    final entries = <WorkshopCollabSessionIndexEntry>[];
    if (!_sessionsDir.existsSync()) return entries;
    for (final file in _sessionsDir.listSync().whereType<File>()) {
      if (!file.path.endsWith('.json')) continue;
      final session = _readSession(file);
      if (session != null) entries.add(session.toIndexEntry());
    }
    return entries;
  }

  /// Retourne les entrées d'index locales filtrées pour [scopeKey].
  Future<List<WorkshopCollabSessionIndexEntry>> listSessionsForScope(
    String scopeKey,
  ) async {
    final all = await loadIndex();
    return List<WorkshopCollabSessionIndexEntry>.unmodifiable(
      all.where((e) => e.scopeKey == scopeKey),
    );
  }

  /// Charge une session complète par son identifiant [sessionId], ou `null`.
  Future<WorkshopCollabSession?> loadSession(String sessionId) async =>
      _readSession(sessionFileFor(sessionId));

  WorkshopCollabSession? _readSession(File file) {
    try {
      if (!file.existsSync()) return null;
      final session = WorkshopCollabSession.fromJson(
        jsonDecode(file.readAsStringSync()),
      );
      return session.id.isEmpty ? null : session;
    } catch (_) {
      // Le fichier est conservé : aucune écriture ne le remplace.
      return null;
    }
  }

  /// Enregistre [session] de façon atomique et met à jour `index.json`.
  Future<List<WorkshopCollabSessionIndexEntry>> saveSession(
    WorkshopCollabSession session,
  ) async {
    session.validate();
    _sessionsDir.createSync(recursive: true);
    _writeJsonAtomically(sessionFileFor(session.id), session.toJson());

    final existing = await loadIndex();
    final updatedEntry = session.toIndexEntry();
    final next = <WorkshopCollabSessionIndexEntry>[
      updatedEntry,
      for (final item in existing)
        if (item.id != session.id) item,
    ]..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));

    await _saveIndex(next);
    return List<WorkshopCollabSessionIndexEntry>.unmodifiable(next);
  }

  /// Supprime une session par son [sessionId] et met à jour `index.json`.
  Future<List<WorkshopCollabSessionIndexEntry>> deleteSession(
    String sessionId,
  ) async {
    final file = sessionFileFor(sessionId);
    if (file.existsSync()) {
      try {
        file.deleteSync();
      } catch (_) {}
    }
    final existing = await loadIndex();
    final next = <WorkshopCollabSessionIndexEntry>[
      for (final item in existing)
        if (item.id != sessionId) item,
    ];
    await _saveIndex(next);
    return List<WorkshopCollabSessionIndexEntry>.unmodifiable(next);
  }

  /// Supprime toutes les sessions associées à [scopeKey].
  Future<List<WorkshopCollabSessionIndexEntry>> clearScope(
    String scopeKey,
  ) async {
    final existing = await loadIndex();
    final next = <WorkshopCollabSessionIndexEntry>[];
    for (final item in existing) {
      if (item.scopeKey == scopeKey) {
        final file = sessionFileFor(item.id);
        if (file.existsSync()) {
          try {
            file.deleteSync();
          } catch (_) {}
        }
      } else {
        next.add(item);
      }
    }
    await _saveIndex(next);
    return List<WorkshopCollabSessionIndexEntry>.unmodifiable(next);
  }

  /// Charge les personas et lentilles personnalisés locaux. Un fichier
  /// illisible verrouille leur écriture.
  Future<WorkshopCollabCustomPresets> loadCustomPresets() =>
      guardLoad(() async {
        final raw = await SpecStorageReader.readOptionalMap(customPresetsFile);
        if (raw == null) return WorkshopCollabCustomPresets.empty;
        return SpecStorageReader.parse(
          customPresetsFile,
          () => WorkshopCollabCustomPresets.fromJson(raw),
        );
      });

  /// Sauvegarde les personas et lentilles personnalisés locaux.
  Future<void> saveCustomPresets(WorkshopCollabCustomPresets presets) async {
    ensureWritable();
    _collabDir.createSync(recursive: true);
    _writeJsonAtomically(customPresetsFile, presets.toJson());
  }

  Future<void> _saveIndex(List<WorkshopCollabSessionIndexEntry> entries) async {
    _collabDir.createSync(recursive: true);
    _writeJsonAtomically(indexFile, <String, Object?>{
      'format': 'super_spec_forge.workshop_collab_index',
      'version': 1,
      'updatedAt': DateTime.now().toUtc().toIso8601String(),
      'sessions': <Object?>[for (final e in entries) e.toJson()],
    });
  }

  void _writeJsonAtomically(File target, Map<String, Object?> jsonMap) {
    final payload = const JsonEncoder.withIndent('  ').convert(jsonMap);
    final tmp = File(
      '${target.path}.tmp.${DateTime.now().microsecondsSinceEpoch}',
    );
    tmp.writeAsStringSync('$payload\n');
    try {
      tmp.renameSync(target.path);
    } catch (_) {
      target.writeAsStringSync('$payload\n');
      if (tmp.existsSync()) {
        try {
          tmp.deleteSync();
        } catch (_) {}
      }
    }
  }
}
