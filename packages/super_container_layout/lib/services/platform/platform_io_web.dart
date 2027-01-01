/// Substituts compatibles Web/WASM (sans `dart:io`) des types de système de fichiers.
///
/// Permet de partager les modèles et contrôleurs réactifs entre Desktop et Web/WASM
/// tout en garantissant qu'aucune opération disque bloquante n'est importée sur Web.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

/// Exception de base des erreurs d'E/S côté Web (substitut de `dart:io.IOException`).
abstract class IOException implements Exception {}

/// Détail système optionnel d'une erreur E/S côté Web.
class OSError {
  /// Crée un détail d'erreur système.
  const OSError([this.message = '', this.errorCode = 0]);

  /// Message système.
  final String message;

  /// Code d'erreur numérique.
  final int errorCode;

  @override
  String toString() => message;
}

/// Substitut Web de `dart:io.FileSystemException`.
class FileSystemException implements IOException {
  /// Crée une exception de système de fichiers.
  const FileSystemException([
    this.message = '',
    this.path = '',
    this.osError,
  ]);

  /// Message d'erreur.
  final String message;

  /// Chemin concerné.
  final String? path;

  /// Détail système éventuel.
  final OSError? osError;

  @override
  String toString() {
    final p = path;
    if (p == null || p.isEmpty) return 'FileSystemException: $message';
    return "FileSystemException: $message, path = '$p'";
  }
}

/// Substitut Web de `dart:io.SocketException`.
class SocketException implements IOException {
  /// Crée une exception réseau.
  const SocketException(this.message, {this.osError});

  /// Message d'erreur.
  final String message;

  /// Détail système éventuel.
  final OSError? osError;

  @override
  String toString() => 'SocketException: $message';
}

/// Substitut Web de `dart:io.HttpException`.
class HttpException implements IOException {
  /// Crée une exception HTTP.
  const HttpException(this.message, {this.uri});

  /// Message d'erreur.
  final String message;

  /// URI concernée.
  final Uri? uri;

  @override
  String toString() => 'HttpException: $message';
}

/// Substitut Web de `dart:io.TlsException`.
class TlsException implements IOException {
  /// Crée une exception TLS.
  const TlsException([this.message = '']);

  /// Message d'erreur.
  final String message;

  @override
  String toString() => 'TlsException: $message';
}

/// Type d'entité de système de fichiers (substitut Web).
enum FileSystemEntityType {
  /// Fichier régulier.
  file,

  /// Dossier.
  directory,

  /// Lien symbolique.
  link,

  /// Chemin introuvable.
  notFound,
}

/// Métadonnées de fichier (substitut Web de `dart:io.FileStat`).
class FileStat {
  /// Crée des métadonnées par défaut.
  FileStat({
    this.type = FileSystemEntityType.notFound,
    this.size = 0,
    DateTime? modified,
  }) : modified = modified ?? DateTime.fromMillisecondsSinceEpoch(0);

  /// Type d'entité.
  final FileSystemEntityType type;

  /// Taille en octets.
  final int size;

  /// Date de dernière modification.
  final DateTime modified;
}

/// Classe de base substitut Web pour [File] et [Directory].
abstract class FileSystemEntity {
  /// Crée une référence de chemin.
  const FileSystemEntity(this.path);

  /// Chemin brut de l'entité.
  final String path;

  /// URI synthétique associée à [path].
  Uri get uri => Uri.file(path);

  /// Copie absolue de l'entité.
  FileSystemEntity get absolute;

  /// Dossier parent synthétique.
  Directory get parent {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    if (idx <= 0) return const Directory('/');
    return Directory(normalized.substring(0, idx));
  }

  /// Indique que le chemin n'existe pas sur disque sur Web.
  Future<bool> exists() async => false;

  /// Indique de façon synchrone que le chemin n'existe pas sur disque sur Web.
  bool existsSync() => false;

  /// Retourne des métadonnées vides sur Web.
  Future<FileStat> stat() async => FileStat();

  /// Retourne des métadonnées vides de façon synchrone sur Web.
  FileStat statSync() => FileStat();

  /// Suppression synchrone non supportée sur Web.
  void deleteSync({bool recursive = false}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Retourne systématiquement [FileSystemEntityType.notFound] sur Web.
  static Future<FileSystemEntityType> type(
    String path, {
    bool followLinks = true,
  }) async => FileSystemEntityType.notFound;

  /// Retourne systématiquement [FileSystemEntityType.notFound] sur Web.
  static FileSystemEntityType typeSync(
    String path, {
    bool followLinks = true,
  }) => FileSystemEntityType.notFound;
}

/// Substitut Web de `dart:io.Directory` (aucun accès disque).
class Directory extends FileSystemEntity {
  /// Crée une référence logique de dossier.
  const Directory(super.path);

  /// Dossier courant logique sur Web.
  static Directory get current => const Directory('/');

  /// Dossier temporaire logique sur Web.
  static Directory get systemTemp => const Directory('/tmp');

  @override
  Directory get absolute => this;

  /// Création de dossier non supportée sur Web.
  Future<Directory> create({bool recursive = false}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Création d'un sous-dossier temporaire non supportée sur Web.
  Future<Directory> createTemp([String? prefix]) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Résolution de liens non supportée sur Web.
  Future<String> resolveSymbolicLinks() =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Renommage de dossier non supporté sur Web.
  Future<Directory> rename(String newPath) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Création synchrone non supportée sur Web.
  void createSync({bool recursive = false}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Retourne un flux vide sur Web.
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) => const Stream<FileSystemEntity>.empty();

  /// Retourne une liste vide sur Web.
  List<FileSystemEntity> listSync({
    bool recursive = false,
    bool followLinks = true,
  }) => const <FileSystemEntity>[];

  /// Suppression non supportée sur Web.
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');
}

/// Substitut Web de `dart:io.File` (aucun accès disque).
class File extends FileSystemEntity {
  /// Crée une référence logique de fichier.
  const File(super.path);

  @override
  File get absolute => this;

  /// Création non supportée sur Web.
  Future<File> create({bool recursive = false, bool exclusive = false}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Lecture texte non supportée sur Web.
  Future<String> readAsString({Encoding encoding = utf8}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Lecture texte synchrone non supportée sur Web.
  String readAsStringSync({Encoding encoding = utf8}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Lecture binaire non supportée sur Web.
  Future<Uint8List> readAsBytes() =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Lecture binaire synchrone non supportée sur Web.
  Uint8List readAsBytesSync() =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Taille non supportée sur Web.
  Future<int> length() async => 0;

  /// Écriture texte non supportée sur Web.
  Future<File> writeAsString(
    String contents, {
    Encoding encoding = utf8,
    bool flush = false,
  }) => throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Écriture texte synchrone non supportée sur Web.
  void writeAsStringSync(
    String contents, {
    Encoding encoding = utf8,
    bool flush = false,
  }) => throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Écriture binaire non supportée sur Web.
  Future<File> writeAsBytes(List<int> bytes, {bool flush = false}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Écriture binaire synchrone non supportée sur Web.
  void writeAsBytesSync(List<int> bytes, {bool flush = false}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Copie non supportée sur Web.
  Future<File> copy(String newPath) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Renommage non supporté sur Web.
  Future<File> rename(String newPath) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Renommage synchrone non supporté sur Web.
  File renameSync(String newPath) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');

  /// Suppression non supportée sur Web.
  Future<FileSystemEntity> delete({bool recursive = false}) =>
      throw UnsupportedError('Accès disque indisponible sur Web.');
}

/// Substitut Web de `dart:io.Platform`.
abstract final class Platform {
  /// Toujours `false` sur Web.
  static bool get isWindows => false;

  /// Toujours `false` sur Web.
  static bool get isLinux => false;

  /// Toujours `false` sur Web.
  static bool get isMacOS => false;

  /// Séparateur de chemin logique sur Web.
  static String get pathSeparator => '/';

  /// Variables d'environnement vides sur Web.
  static Map<String, String> get environment => const <String, String>{};
}

/// Substitut Web de `dart:io.HttpStatus`.
abstract final class HttpStatus {
  /// Code HTTP 200 OK.
  static const int ok = 200;
}

/// Résultat minimal de processus (substitut Web).
class ProcessResult {
  /// Crée un résultat de processus.
  const ProcessResult(this.pid, this.exitCode, this.stdout, this.stderr);

  /// Identifiant de processus.
  final int pid;

  /// Code de sortie.
  final int exitCode;

  /// Sortie standard.
  final Object? stdout;

  /// Sortie d'erreur.
  final Object? stderr;
}

/// Identifiant de processus factice sur Web (substitut de `dart:io.pid`).
const int pid = 0;

/// Substitut Web de `dart:io.Process`.
abstract final class Process {
  /// Exécution de processus non supportée sur Web.
  static Future<ProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    bool runInShell = false,
  }) => throw UnsupportedError('Exécution de processus indisponible sur Web.');
}
