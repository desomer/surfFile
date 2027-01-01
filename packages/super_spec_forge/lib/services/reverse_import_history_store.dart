/// Persistance locale machine (hors Git) des chemins sur disque des dossiers
/// d'import Reverse Spec et Reverse Design Backend mémorisés pour rejeu sans
/// ré-exécution IA et synchronisation disque ([ReverseImportHistoryStore],
/// [ReverseImportHistory], [SavedReverseImportEntry], [ReverseImportKind]).
///
/// Fichier cible : `<workspaceRoot>/.local/reverse_import_paths.json`
/// (aucune copie des fichiers JSON d'audit n'est stockée dans le workspace).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/run/codebase_source_root.dart' show normalizeCodebasePathKey;
import 'spec_store_load_guard.dart';
import 'spec_workspace_store.dart';

/// Catégorie d'import Reverse mémorisée pour rejeu sur disque.
enum ReverseImportKind {
  /// Dossier d'audit Reverse Spec (`reverse-spec/`).
  reverseSpec('Reverse Spec', 'reverse-spec'),

  /// Dossier d'audit Reverse Design — API Backend (`reverse-design-backend/`).
  reverseDesignBackend('Reverse Design Backend', 'reverse-design-backend'),

  /// Dossier d'audit Reverse Design Front (`reverse-design-front/`).
  reverseDesignFront('Reverse Design Front', 'reverse-design-front');

  /// Construit une catégorie d'import Reverse.
  const ReverseImportKind(this.label, this.shortKey);

  /// Libellé lisible.
  final String label;

  /// Clé technique courte.
  final String shortKey;

  /// Désérialise depuis JSON (`reverseSpec` par défaut si inconnu).
  static ReverseImportKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final kind in values) {
        if (kind.name.toLowerCase() == norm ||
            kind.shortKey.toLowerCase() == norm) {
          return kind;
        }
      }
      if (norm.contains('front')) return ReverseImportKind.reverseDesignFront;
      if (norm.contains('backend') || norm.contains('design')) {
        return ReverseImportKind.reverseDesignBackend;
      }
    }
    return ReverseImportKind.reverseSpec;
  }
}

/// Entrée immuable mémorisant le chemin disque et les dernières options d'un
/// import Reverse Spec ou Reverse Design Backend.
@immutable
class SavedReverseImportEntry {
  /// Crée une entrée mémorisée d'import Reverse.
  SavedReverseImportEntry({
    required this.id,
    required this.kind,
    required this.directoryPath,
    this.label = '',
    required this.lastImportedAt,
    this.projectId,
    this.projectName,
    this.domainId,
    this.domainName,
    this.serviceId,
    Map<String, Object?> lastOptions = const <String, Object?>{},
  }) : lastOptions = Map<String, Object?>.unmodifiable(lastOptions) {
    validate();
  }

  /// Identifiant stable dérivé du type et du chemin normalisé.
  final String id;

  /// Type d'import (`reverseSpec` ou `reverseDesignBackend`).
  final ReverseImportKind kind;

  /// Chemin absolu/normalisé vers le dossier (ou `index.json`) sur disque.
  final String directoryPath;

  /// Libellé lisible pour l'affichage.
  final String label;

  /// Horodatage UTC du dernier import ou synchronisation.
  final DateTime lastImportedAt;

  /// Identifiant du projet SpecForge cible (optionnel).
  final String? projectId;

  /// Nom du projet SpecForge cible (optionnel).
  final String? projectName;

  /// Identifiant du domaine Design cible (optionnel).
  final String? domainId;

  /// Nom du domaine Design cible (optionnel).
  final String? domainName;

  /// Identifiant du service backend cible (optionnel).
  final String? serviceId;

  /// Dernières options d'import utilisées (pour rejeu déterministe sans IA).
  final Map<String, Object?> lastOptions;

  /// Indique si le chemin mémorisé existe actuellement sur le disque.
  bool get existsOnDisk {
    final trimmed = directoryPath.trim();
    if (trimmed.isEmpty) return false;
    return Directory(trimmed).existsSync() || File(trimmed).existsSync();
  }

  /// Retourne le chemin du dossier racine contenant les JSON d'audit.
  String get effectiveDirectoryPath {
    final trimmed = directoryPath.trim();
    if (trimmed.isEmpty) return '';
    final file = File(trimmed);
    if (file.existsSync()) {
      return file.parent.path;
    }
    return trimmed;
  }

  /// Construit un identifiant déterministe à partir de [kind] et [path].
  static String buildStableId(ReverseImportKind kind, String path) {
    final key = '${kind.shortKey}:${normalizeCodebasePathKey(path)}';
    var hash = 0x811c9dc5;
    for (final unit in key.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xffffffff;
    }
    return '${kind.shortKey}_${hash.toRadixString(16).padLeft(8, '0')}';
  }

  /// Construit une entrée si [sourceLocation] pointe vers un dossier ou fichier
  /// existant sur disque (retourne `null` pour les imports en mémoire).
  static SavedReverseImportEntry? tryBuildFromDisk({
    required ReverseImportKind kind,
    required String sourceLocation,
    String label = '',
    String? projectId,
    String? projectName,
    String? domainId,
    String? domainName,
    String? serviceId,
    Map<String, Object?> lastOptions = const <String, Object?>{},
  }) {
    final trimmed = sourceLocation.trim();
    if (trimmed.isEmpty || trimmed == 'mémoire') return null;
    final dirExists = Directory(trimmed).existsSync();
    final fileExists = !dirExists && File(trimmed).existsSync();
    if (!dirExists && !fileExists) return null;
    final effectiveDir = fileExists ? File(trimmed).parent.path : trimmed;
    final effectiveLabel = label.trim().isNotEmpty
        ? label.trim()
        : effectiveDir.split(RegExp(r'[/\\]+')).where((s) => s.isNotEmpty).lastOrNull ??
            kind.label;
    return SavedReverseImportEntry(
      id: buildStableId(kind, effectiveDir),
      kind: kind,
      directoryPath: effectiveDir,
      label: effectiveLabel,
      lastImportedAt: DateTime.now().toUtc(),
      projectId: projectId,
      projectName: projectName,
      domainId: domainId,
      domainName: domainName,
      serviceId: serviceId,
      lastOptions: lastOptions,
    );
  }

  /// Vérifie les invariants de l'entrée.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('SavedReverseImportEntry.id requis.');
    }
    if (directoryPath.trim().isEmpty) {
      throw const FormatException(
        'SavedReverseImportEntry.directoryPath requis.',
      );
    }
  }

  /// Copie modifiée.
  SavedReverseImportEntry copyWith({
    String? id,
    ReverseImportKind? kind,
    String? directoryPath,
    String? label,
    DateTime? lastImportedAt,
    String? projectId,
    bool clearProjectId = false,
    String? projectName,
    bool clearProjectName = false,
    String? domainId,
    bool clearDomainId = false,
    String? domainName,
    bool clearDomainName = false,
    String? serviceId,
    bool clearServiceId = false,
    Map<String, Object?>? lastOptions,
  }) => SavedReverseImportEntry(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    directoryPath: directoryPath ?? this.directoryPath,
    label: label ?? this.label,
    lastImportedAt: lastImportedAt ?? this.lastImportedAt,
    projectId: clearProjectId ? null : (projectId ?? this.projectId),
    projectName: clearProjectName ? null : (projectName ?? this.projectName),
    domainId: clearDomainId ? null : (domainId ?? this.domainId),
    domainName: clearDomainName ? null : (domainName ?? this.domainName),
    serviceId: clearServiceId ? null : (serviceId ?? this.serviceId),
    lastOptions: lastOptions ?? this.lastOptions,
  );

  /// Sérialise l'entrée en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'kind': kind.name,
    'directoryPath': directoryPath,
    if (label.trim().isNotEmpty) 'label': label.trim(),
    'lastImportedAt': lastImportedAt.toUtc().toIso8601String(),
    if (projectId != null && projectId!.trim().isNotEmpty)
      'projectId': projectId!.trim(),
    if (projectName != null && projectName!.trim().isNotEmpty)
      'projectName': projectName!.trim(),
    if (domainId != null && domainId!.trim().isNotEmpty)
      'domainId': domainId!.trim(),
    if (domainName != null && domainName!.trim().isNotEmpty)
      'domainName': domainName!.trim(),
    if (serviceId != null && serviceId!.trim().isNotEmpty)
      'serviceId': serviceId!.trim(),
    if (lastOptions.isNotEmpty) 'lastOptions': lastOptions,
  };

  /// Désérialise une entrée depuis JSON.
  factory SavedReverseImportEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('SavedReverseImportEntry invalide.');
    }
    final map = Map<String, Object?>.from(
      raw.map((k, v) => MapEntry(k.toString(), v)),
    );
    final kind = ReverseImportKind.fromJson(map['kind']);
    final dirPath = (map['directoryPath'] as String?)?.trim() ?? '';
    if (dirPath.isEmpty) {
      throw const FormatException('directoryPath manquant.');
    }
    final rawId = (map['id'] as String?)?.trim() ?? '';
    final id = rawId.isEmpty ? buildStableId(kind, dirPath) : rawId;
    final parsedDate =
        DateTime.tryParse((map['lastImportedAt'] as String?) ?? '')?.toUtc() ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    final rawOpts = map['lastOptions'];
    final opts = rawOpts is Map
        ? Map<String, Object?>.from(
            rawOpts.map((k, v) => MapEntry(k.toString(), v)),
          )
        : const <String, Object?>{};
    return SavedReverseImportEntry(
      id: id,
      kind: kind,
      directoryPath: dirPath,
      label: (map['label'] as String?)?.trim() ?? '',
      lastImportedAt: parsedDate,
      projectId: _cleanNullable(map['projectId']),
      projectName: _cleanNullable(map['projectName']),
      domainId: _cleanNullable(map['domainId']),
      domainName: _cleanNullable(map['domainName']),
      serviceId: _cleanNullable(map['serviceId']),
      lastOptions: opts,
    );
  }

  static String? _cleanNullable(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SavedReverseImportEntry &&
          other.id == id &&
          other.kind == kind &&
          other.directoryPath == directoryPath &&
          other.label == label &&
          other.lastImportedAt == lastImportedAt &&
          other.projectId == projectId &&
          other.projectName == projectName &&
          other.domainId == domainId &&
          other.domainName == domainName &&
          other.serviceId == serviceId &&
          mapEquals(other.lastOptions, lastOptions);

  @override
  int get hashCode => Object.hash(
    id,
    kind,
    directoryPath,
    label,
    lastImportedAt,
    projectId,
    projectName,
    domainId,
    domainName,
    serviceId,
    Object.hashAllUnordered([
      for (final e in lastOptions.entries) Object.hash(e.key, e.value),
    ]),
  );
}

/// Collection immuable des chemins d'imports Reverse mémorisés dans le workspace.
@immutable
class ReverseImportHistory {
  /// Crée un historique immuable des chemins d'import Reverse.
  ReverseImportHistory({
    List<SavedReverseImportEntry> entries = const <SavedReverseImportEntry>[],
  }) : entries = List<SavedReverseImportEntry>.unmodifiable(entries);

  /// Historique vide.
  static final ReverseImportHistory empty = ReverseImportHistory();

  /// Entrées mémorisées (de la plus récente à la plus ancienne).
  final List<SavedReverseImportEntry> entries;

  /// Filtre les entrées par [kind].
  List<SavedReverseImportEntry> entriesForKind(ReverseImportKind kind) =>
      List<SavedReverseImportEntry>.unmodifiable(
        entries.where((e) => e.kind == kind),
      );

  /// Filtre les entrées rattachées au domaine [domainId].
  List<SavedReverseImportEntry> entriesForDomain(String domainId) =>
      List<SavedReverseImportEntry>.unmodifiable(
        entries.where((e) => e.domainId == domainId),
      );

  /// Filtre les entrées rattachées au projet [projectId].
  List<SavedReverseImportEntry> entriesForProject(String projectId) =>
      List<SavedReverseImportEntry>.unmodifiable(
        entries.where((e) => e.projectId == projectId),
      );

  /// Recherche une entrée par identifiant exact ou par chemin normalisé.
  SavedReverseImportEntry? findByIdOrPath(
    String idOrPath, {
    ReverseImportKind? kind,
  }) {
    final trimmed = idOrPath.trim();
    if (trimmed.isEmpty) return null;
    final pathKey = normalizeCodebasePathKey(trimmed);
    for (final entry in entries) {
      if (kind != null && entry.kind != kind) continue;
      if (entry.id == trimmed ||
          normalizeCodebasePathKey(entry.directoryPath) == pathKey ||
          normalizeCodebasePathKey(entry.effectiveDirectoryPath) == pathKey) {
        return entry;
      }
    }
    return null;
  }

  /// Enregistre ou met à jour [entry] (déduplication par `kind` + chemin normalisé).
  ReverseImportHistory recordImport(SavedReverseImportEntry entry) {
    final key = normalizeCodebasePathKey(entry.directoryPath);
    final next = <SavedReverseImportEntry>[
      entry,
      for (final existing in entries)
        if (!(existing.kind == entry.kind &&
            (existing.id == entry.id ||
                normalizeCodebasePathKey(existing.directoryPath) == key)))
          existing,
    ];
    return ReverseImportHistory(entries: next);
  }

  /// Supprime l'entrée portant l'identifiant [id].
  ReverseImportHistory removeById(String id) => ReverseImportHistory(
    entries: [
      for (final entry in entries)
        if (entry.id != id) entry,
    ],
  );

  /// Sérialise l'historique en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'version': 1,
    'entries': [for (final entry in entries) entry.toJson()],
  };

  /// Désérialise l'historique depuis JSON.
  factory ReverseImportHistory.fromJson(Object? raw) {
    if (raw is! Map) return ReverseImportHistory.empty;
    final rawEntries = raw['entries'];
    if (rawEntries is! List) return ReverseImportHistory.empty;
    final parsed = <SavedReverseImportEntry>[];
    for (final item in rawEntries) {
      try {
        parsed.add(SavedReverseImportEntry.fromJson(item));
      } catch (_) {
        // Ignore les entrées corrompues individuellement.
      }
    }
    return ReverseImportHistory(entries: parsed);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ReverseImportHistory && listEquals(other.entries, entries);

  @override
  int get hashCode => Object.hashAll(entries);
}

/// Store disque lisant et enregistrant [ReverseImportHistory] dans
/// `<workspaceRoot>/.local/reverse_import_paths.json`.
class ReverseImportHistoryStore with SpecStoreLoadGuard {
  /// Crée un store rattaché au dossier workspace [rootDirectory].
  ReverseImportHistoryStore([Directory? rootDirectory])
    : rootDirectory =
          rootDirectory ?? SpecWorkspaceStore.defaultRootDirectory();

  /// Dossier racine du workspace `super_spec_forge`.
  @override
  final Directory rootDirectory;

  @override
  String get storageLabel => 'Imports Reverse mémorisés';

  Directory get _localDir =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}.local');

  /// Fichier JSON local non versionné contenant uniquement les chemins et options.
  File get historyFile => File(
    '${_localDir.path}${Platform.pathSeparator}reverse_import_paths.json',
  );

  /// Charge l'historique des chemins depuis le disque. Un fichier illisible
  /// verrouille les écritures.
  Future<ReverseImportHistory> load() => guardLoad(() async {
    final raw = await SpecStorageReader.readOptionalMap(historyFile);
    if (raw == null) return ReverseImportHistory.empty;
    return SpecStorageReader.parse(
      historyFile,
      () => ReverseImportHistory.fromJson(raw),
    );
  });

  /// Sauvegarde [history] de manière atomique dans `.local/reverse_import_paths.json`.
  Future<void> save(ReverseImportHistory history) async {
    ensureWritable();
    _localDir.createSync(recursive: true);
    final payload = const JsonEncoder.withIndent('  ').convert(
      history.toJson(),
    );
    final tmp = File(
      '${historyFile.path}.tmp.${DateTime.now().microsecondsSinceEpoch}',
    );
    tmp.writeAsStringSync('$payload\n');
    try {
      tmp.renameSync(historyFile.path);
    } catch (_) {
      historyFile.writeAsStringSync('$payload\n');
      if (tmp.existsSync()) {
        tmp.deleteSync();
      }
    }
  }
}
