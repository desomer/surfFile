/// Protection des catalogues contre l'écrasement après un chargement échoué.
///
/// Un catalogue dont un fichier est illisible (conflit Git non résolu, JSON
/// tronqué…) est affiché vide. L'enregistrer supprimerait alors les fichiers
/// restés valides : [SpecStoreLoadGuard] refuse donc toute écriture jusqu'au
/// prochain chargement complet.
library;

import 'dart:convert';
import 'dart:io';

/// Fichier du workspace illisible, avec son chemin et une raison lisible.
class SpecStorageReadException extends FormatException {
  /// Crée l'erreur pour le fichier [path].
  const SpecStorageReadException(this.path, this.reason)
    : super('$path : $reason');

  /// Chemin du fichier en cause.
  final String path;

  /// Raison affichable.
  final String reason;

  @override
  String toString() => message;
}

/// Chargement échoué d'un catalogue ou d'un projet, à signaler à l'utilisateur.
class SpecStorageLoadFailure {
  /// Crée le constat d'échec de [label].
  const SpecStorageLoadFailure({
    required this.label,
    required this.path,
    required this.reason,
  });

  /// Décrit [error], avec un chemin relatif à [rootDirectory].
  factory SpecStorageLoadFailure.fromError(
    Object error, {
    required String label,
    required Directory rootDirectory,
  }) {
    if (error is! SpecStorageReadException) {
      return SpecStorageLoadFailure(
        label: label,
        path: null,
        reason: error is FormatException ? error.message : '$error',
      );
    }
    final root = '${rootDirectory.path}${Platform.pathSeparator}';
    final path = error.path.startsWith(root)
        ? error.path.substring(root.length)
        : error.path;
    return SpecStorageLoadFailure(
      label: label,
      path: path.replaceAll(r'\', '/'),
      reason: error.reason,
    );
  }

  /// Nom du contenu concerné (ex. « Glossaire d'entreprise »).
  final String label;

  /// Fichier en cause, relatif au workspace, ou `null` s'il est inconnu.
  final String? path;

  /// Raison affichable.
  final String reason;

  /// Description sur une ligne.
  String get description =>
      path == null ? '$label : $reason' : '$label : $path ($reason)';
}

/// Écriture refusée parce que le catalogue n'a pas pu être chargé.
class SpecStorageLockedException extends StateError {
  /// Crée le refus lié à [failure].
  SpecStorageLockedException(this.failure)
    : super(
        'Enregistrement bloqué pour protéger vos fichiers. '
        '${failure.description}. Corrigez le fichier, puis rechargez le '
        'workspace.',
      );

  /// Chargement échoué à l'origine du blocage.
  final SpecStorageLoadFailure failure;

  @override
  String toString() => message;
}

/// Lecture JSON identifiant le fichier fautif.
abstract final class SpecStorageReader {
  /// Lit et décode [file], ou lève une [SpecStorageReadException].
  static Future<Object?> readJson(File file) async {
    String content;
    try {
      content = await file.readAsString();
    } on FileSystemException catch (_) {
      // Un antivirus ou Git peut tenir le fichier un court instant.
      await Future<void>.delayed(const Duration(milliseconds: 50));
      try {
        content = await file.readAsString();
      } on FileSystemException catch (_) {
        throw SpecStorageReadException(file.path, 'lecture impossible');
      }
    }
    try {
      return jsonDecode(content);
    } on FormatException catch (_) {
      throw SpecStorageReadException(
        file.path,
        hasGitConflict(content) ? 'conflit Git non résolu' : 'JSON invalide',
      );
    }
  }

  /// Lit l'objet JSON de [file], ou `null` si le fichier est absent ou vide.
  static Future<Map<Object?, Object?>?> readOptionalMap(File file) async {
    if (!file.existsSync() || file.lengthSync() == 0) return null;
    final raw = await readJson(file);
    if (raw is Map) return raw;
    throw SpecStorageReadException(file.path, 'objet JSON attendu');
  }

  /// Vrai si [content] contient un marqueur de conflit Git.
  static bool hasGitConflict(String content) =>
      RegExp(r'^<{7} ', multiLine: true).hasMatch(content);

  /// Exécute [parse] en rattachant ses erreurs de contenu à [file].
  static T parse<T>(File file, T Function() parse) {
    try {
      return parse();
    } on SpecStorageReadException {
      rethrow;
    } on FormatException catch (error) {
      throw SpecStorageReadException(file.path, error.message);
    } catch (error) {
      throw SpecStorageReadException(file.path, 'contenu invalide : $error');
    }
  }
}

/// Verrouille les écritures d'un store après un chargement échoué.
///
/// Le verrou porte sur tout le store et survit à une relecture partielle
/// réussie : seul [resetLoadFailure], appelé avant un rechargement complet, le
/// lève.
mixin SpecStoreLoadGuard {
  SpecStorageLoadFailure? _loadFailure;

  /// Dossier racine du workspace.
  Directory get rootDirectory;

  /// Nom affiché du contenu persisté.
  String get storageLabel;

  /// Premier chargement échoué, ou `null` si l'écriture est permise.
  SpecStorageLoadFailure? get loadFailure => _loadFailure;

  /// Lève le verrou avant un rechargement complet.
  void resetLoadFailure() => _loadFailure = null;

  /// Lève une [SpecStorageLockedException] si l'écriture est verrouillée.
  void ensureWritable() {
    final failure = _loadFailure;
    if (failure != null) throw SpecStorageLockedException(failure);
  }

  /// Exécute le chargement [action] et verrouille le store s'il échoue.
  Future<T> guardLoad<T>(Future<T> Function() action) async {
    try {
      return await action();
    } catch (error) {
      _loadFailure ??= SpecStorageLoadFailure.fromError(
        error,
        label: storageLabel,
        rootDirectory: rootDirectory,
      );
      rethrow;
    }
  }
}
