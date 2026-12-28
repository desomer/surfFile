/// Liste les fichiers de code modifiés depuis un audit de reverse engineering et
/// les constats à revoir ([ReverseChangeDetector]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'reverse_evidence_verifier.dart';

/// Constat d'audit qui s'appuie sur un fichier modifié ou supprimé.
@immutable
class ReverseImpactedFinding {
  /// Construit un constat touché.
  ReverseImpactedFinding({required this.label, required List<String> files})
    : files = List<String>.unmodifiable(files);

  /// Code de règle, nom d'objet, de feature ou de contrat.
  final String label;

  /// Fichiers modifiés ou supprimés qui le prouvaient.
  final List<String> files;

  /// Sérialise le constat en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'finding': label,
    'files': files,
  };
}

/// Changements du code depuis un audit.
@immutable
class ReverseChangeReport {
  /// Construit un rapport immuable.
  ReverseChangeReport({
    required this.repositoryDirectory,
    required this.method,
    required this.since,
    List<String> changedFiles = const <String>[],
    List<String> deletedFiles = const <String>[],
    List<ReverseImpactedFinding> impacted = const <ReverseImpactedFinding>[],
  }) : changedFiles = List<String>.unmodifiable(changedFiles),
       deletedFiles = List<String>.unmodifiable(deletedFiles),
       impacted = List<ReverseImpactedFinding>.unmodifiable(impacted);

  /// Dossier du code comparé.
  final String repositoryDirectory;

  /// `git` (comparaison à la révision auditée) ou `dates` (date des fichiers).
  final String method;

  /// Révision ou date de référence.
  final String since;

  /// Fichiers ajoutés ou modifiés, relatifs au dépôt.
  final List<String> changedFiles;

  /// Fichiers supprimés. Par dates, seuls ceux cités par l'audit sont connus.
  final List<String> deletedFiles;

  /// Constats dont une preuve se trouve dans un fichier touché.
  final List<ReverseImpactedFinding> impacted;

  /// Vrai si l'audit est à jour.
  bool get isUpToDate => changedFiles.isEmpty && deletedFiles.isEmpty;

  /// Sérialise le rapport en JSON, limité à [maxItems] entrées par liste.
  Map<String, Object?> toJson({int maxItems = 500}) => <String, Object?>{
    'upToDate': isUpToDate,
    'method': method,
    'since': since,
    'repositoryDirectory': repositoryDirectory,
    'changedFilesCount': changedFiles.length,
    'changedFiles': changedFiles.take(maxItems).toList(),
    'deletedFilesCount': deletedFiles.length,
    'deletedFiles': deletedFiles.take(maxItems).toList(),
    'impactedCount': impacted.length,
    'impacted': [for (final i in impacted.take(maxItems)) i.toJson()],
  };
}

/// Compare le code à un audit, en lecture seule.
abstract final class ReverseChangeDetector {
  static const Set<String> _ignoredDirectories = <String>{
    '.git',
    '.dart_tool',
    '.idea',
    '.vscode',
    'node_modules',
    'vendor',
    'build',
    'dist',
    'coverage',
    'target',
    'reverse-spec',
    'reverse-design-backend',
  };

  /// Nombre maximal de fichiers parcourus par dates.
  static const int _maxFiles = 50000;

  /// Cherche ce qui a changé depuis un audit de [revision] et [generatedAt].
  ///
  /// La révision Git est préférée ; à défaut, la date des fichiers est comparée
  /// à celle de l'audit.
  static Future<ReverseChangeReport> detect({
    required ReverseEvidenceCitations citations,
    required String sourceLocation,
    String repositoryDirectory = '',
    String revision = '',
    String generatedAt = '',
  }) async {
    final root = await ReverseEvidenceVerifier.resolveRepository(
      citations,
      sourceLocation: sourceLocation,
      repositoryDirectory: repositoryDirectory,
    );
    if (root == null) {
      throw const FormatException(
        'Code source introuvable près de l’audit : indiquez `repositoryDirectory`.',
      );
    }
    final git = await _gitChanges(root, revision);
    final String method;
    final String since;
    final Set<String> changed;
    final Set<String> deleted;
    if (git != null) {
      method = 'git';
      since = git.revision;
      changed = git.changed;
      deleted = git.deleted;
    } else {
      final reference = await _auditDate(sourceLocation, generatedAt);
      method = 'dates';
      since = reference.toIso8601String();
      changed = await _changedSince(root, reference);
      deleted = {
        for (final evidence in citations.evidence)
          if (ReverseEvidenceVerifier.relativePath(evidence.path, root: root)
              case final path?
              when FileSystemEntity.typeSync('$root/$path') ==
                  FileSystemEntityType.notFound)
            path,
      };
    }

    final touched = {
      for (final path in [...changed, ...deleted]) path.toLowerCase(): path,
    };
    final filesByFinding = <String, Set<String>>{};
    for (final evidence in citations.evidence) {
      final path = ReverseEvidenceVerifier.relativePath(
        evidence.path,
        root: root,
      );
      final file = touched[path?.toLowerCase()];
      if (file == null) continue;
      for (final label in citations.usedBy[evidence.id] ?? const <String>{}) {
        filesByFinding.putIfAbsent(label, () => <String>{}).add(file);
      }
    }
    return ReverseChangeReport(
      repositoryDirectory: root,
      method: method,
      since: since,
      changedFiles: changed.toList()..sort(),
      deletedFiles: deleted.toList()..sort(),
      impacted: [
        for (final entry in filesByFinding.entries)
          ReverseImpactedFinding(
            label: entry.key,
            files: entry.value.toList()..sort(),
          ),
      ],
    );
  }

  static bool _isIgnored(String path) =>
      path.split('/').any(_ignoredDirectories.contains);

  static Future<({String revision, Set<String> changed, Set<String> deleted})?>
  _gitChanges(String root, String rawRevision) async {
    // `main@abc1234` ou `abc1234` : seule une empreinte est transmise à Git.
    final revision = RegExp(r'(?<![0-9a-fA-F])[0-9a-fA-F]{7,40}(?![0-9a-zA-Z])')
        .allMatches(rawRevision)
        .lastOrNull?[0];
    if (revision == null) return null;
    Future<String?> git(List<String> arguments) async {
      try {
        final result = await Process.run(
          'git',
          ['-c', 'core.fsmonitor=false', '-C', root, ...arguments],
          stdoutEncoding: utf8,
          stderrEncoding: utf8,
        ).timeout(const Duration(seconds: 30));
        return result.exitCode == 0 ? result.stdout as String : null;
      } on Object {
        return null;
      }
    }

    final diff = await git([
      'diff',
      '--name-status',
      '--no-renames',
      '--no-ext-diff',
      '--relative',
      '-z',
      revision,
      '--',
    ]);
    if (diff == null) return null;
    final changed = <String>{};
    final deleted = <String>{};
    final fields = diff.split('\x00');
    for (var i = 0; i + 1 < fields.length; i += 2) {
      final path = fields[i + 1];
      if (_isIgnored(path)) continue;
      (fields[i].startsWith('D') ? deleted : changed).add(path);
    }
    final untracked = await git([
      'ls-files',
      '--others',
      '--exclude-standard',
      '-z',
    ]);
    for (final path in (untracked ?? '').split('\x00')) {
      if (path.isNotEmpty && !_isIgnored(path)) changed.add(path);
    }
    return (revision: revision, changed: changed, deleted: deleted);
  }

  /// Date déclarée par l'audit, ou celle de son plus ancien fichier : une
  /// synchronisation peut avoir réécrit les autres.
  static Future<DateTime> _auditDate(
    String sourceLocation,
    String generatedAt,
  ) async {
    DateTime? oldest;
    await for (final entity in Directory(
      sourceLocation,
    ).list(recursive: true, followLinks: false)) {
      if (entity is! File || !entity.path.toLowerCase().endsWith('.json')) {
        continue;
      }
      final modified = await entity.lastModified();
      if (oldest == null || modified.isBefore(oldest)) oldest = modified;
    }
    final declared = DateTime.tryParse(generatedAt.trim())?.toLocal();
    final now = DateTime.now();
    // Une IA peut recopier la date d'un exemple ou se tromper de fuseau.
    final plausible =
        declared != null &&
        declared.isBefore(now) &&
        (oldest == null ||
            declared.isAfter(oldest.subtract(const Duration(days: 1))));
    return plausible ? declared : (oldest ?? now);
  }

  static Future<Set<String>> _changedSince(String root, DateTime date) async {
    final changed = <String>{};
    final pending = <Directory>[Directory(root)];
    var seen = 0;
    while (pending.isNotEmpty && seen < _maxFiles) {
      final directory = pending.removeLast();
      try {
        await for (final entity in directory.list(followLinks: false)) {
          final name = entity.uri.pathSegments.lastWhere(
            (s) => s.isNotEmpty,
            orElse: () => '',
          );
          if (entity is Directory) {
            if (!_ignoredDirectories.contains(name)) pending.add(entity);
          } else if (entity is File) {
            seen++;
            if ((await entity.lastModified()).isAfter(date)) {
              changed.add(
                entity.path
                    .substring(root.length)
                    .replaceAll(r'\', '/')
                    .replaceFirst(RegExp('^/+'), ''),
              );
            }
          }
        }
      } on FileSystemException {
        continue;
      }
    }
    return changed;
  }
}
