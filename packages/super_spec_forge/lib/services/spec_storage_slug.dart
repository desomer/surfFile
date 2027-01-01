/// Utilitaires de nommage lisible (slugs sûrs Windows/Git) et d'écriture
/// atomique déterministe en fins de ligne LF ([SpecStorageSlug], [SpecStorageIo]).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'spec_store_load_guard.dart';

/// Générateur de slugs lisibles, déterministes et compatibles Windows/Git.
abstract final class SpecStorageSlug {
  static final RegExp _windowsReservedRegex = RegExp(
    r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])$',
    caseSensitive: false,
  );

  static const Map<String, String> _accentMap = <String, String>{
    'à': 'a',
    'á': 'a',
    'â': 'a',
    'ã': 'a',
    'ä': 'a',
    'å': 'a',
    'æ': 'ae',
    'ç': 'c',
    'è': 'e',
    'é': 'e',
    'ê': 'e',
    'ë': 'e',
    'ì': 'i',
    'í': 'i',
    'î': 'i',
    'ï': 'i',
    'ñ': 'n',
    'ò': 'o',
    'ó': 'o',
    'ô': 'o',
    'õ': 'o',
    'ö': 'o',
    'ø': 'o',
    'œ': 'oe',
    'ù': 'u',
    'ú': 'u',
    'û': 'u',
    'ü': 'u',
    'ý': 'y',
    'ÿ': 'y',
    'ß': 'ss',
  };

  /// Transforme [raw] en slug ASCII propre (sans accents, camelCase découpé,
  /// protégé contre les noms réservés Windows).
  static String slugify(
    String raw, {
    String fallback = 'item',
    String separator = '-',
    int maxLength = 64,
  }) {
    final splitCamel = raw
        .trim()
        .replaceAllMapped(
          RegExp(r'([a-z])([A-Z])'),
          (m) => '${m[1]} ${m[2]}',
        )
        .replaceAllMapped(
          RegExp(r'([a-z][0-9]+)([A-Z])'),
          (m) => '${m[1]} ${m[2]}',
        )
        .replaceAllMapped(
          RegExp(r'([A-Z0-9]+)([A-Z][a-z])'),
          (m) => '${m[1]} ${m[2]}',
        );

    final folded = StringBuffer();
    for (final rune in splitCamel.toLowerCase().runes) {
      final ch = String.fromCharCode(rune);
      folded.write(_accentMap[ch] ?? ch);
    }

    final escapedSep = RegExp.escape(separator);
    var clean = folded
        .toString()
        .replaceAll(RegExp(r'[^a-z0-9]+'), separator)
        .replaceAll(RegExp('$escapedSep+'), separator)
        .replaceAll(RegExp('^$escapedSep+|$escapedSep+\$'), '');

    if (clean.length > maxLength) {
      clean = clean
          .substring(0, maxLength)
          .replaceAll(RegExp('$escapedSep+\$'), '');
    }

    if (clean.isEmpty) {
      clean = fallback;
    }

    if (_windowsReservedRegex.hasMatch(clean)) {
      clean = '$fallback$separator$clean';
    }
    return clean;
  }

  /// Assainit un identifiant technique (ex. `project.id`) en nom de dossier
  /// sûr pour Windows/Git tout en préservant sa casse et ses séparateurs (`_`, `-`, `.`).
  static String safeTechnicalFolderName(
    String raw, {
    String fallback = 'project',
  }) {
    var clean = raw
        .trim()
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');

    if (clean.isEmpty) {
      clean = fallback;
    }

    if (_windowsReservedRegex.hasMatch(clean)) {
      clean = '${fallback}_$clean';
    }
    return clean;
  }

  /// Extrait un suffixe court déterministe depuis [id] pour lever les collisions.
  static String shortSuffixFromId(String id) {
    final clean = id
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '');
    if (clean.length >= 4) {
      return clean.length <= 8
          ? clean
          : clean.substring(clean.length - 8);
    }
    var hash = 0x811c9dc5;
    for (final unit in id.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash.toRadixString(16).padLeft(8, '0');
  }

  /// Assigne des noms de fichiers `.json` uniques et déterministes à [items].
  ///
  /// Retourne une map ordonnée `fileName -> item`.
  static Map<String, T> assignUniqueJsonFiles<T>(
    Iterable<T> items, {
    required String Function(T item) labelFor,
    required String Function(T item) idFor,
    String fallback = 'item',
    String separator = '-',
  }) {
    final result = <String, T>{};
    final usedLower = <String>{};

    for (final item in items) {
      final base = slugify(
        labelFor(item),
        fallback: fallback,
        separator: separator,
      );
      var candidate = '$base.json';
      if (!usedLower.add(candidate.toLowerCase())) {
        final suffix = shortSuffixFromId(idFor(item));
        candidate = '${base}__$suffix.json';
        var index = 2;
        while (!usedLower.add(candidate.toLowerCase())) {
          candidate = '${base}__${suffix}_$index.json';
          index++;
        }
      }
      result[candidate] = item;
    }
    return result;
  }
}

/// Résout les chemins d'une collection à partir de ses identifiants persistés.
final class SpecStoragePaths {
  SpecStoragePaths._(this.directory);

  /// Dossier qui contient les entrées résolues.
  final Directory directory;
  final Map<String, FileSystemEntity> _byId = {};
  final Set<String> _occupied = {};

  /// Lit les identités des fichiers gérés et réserve les noms déjà occupés.
  static Future<SpecStoragePaths> files(
    Directory directory, {
    String extension = '.json',
    Set<String> reserved = const {'_order.json'},
    Set<String> formats = const {},
    String Function(String text, String fileName)? readId,
    bool assumeNew = false,
  }) async {
    final paths = SpecStoragePaths._(directory);
    paths._occupied.addAll(reserved.map((name) => name.toLowerCase()));
    if (assumeNew || !await directory.exists()) return paths;
    await for (final entity in directory.list(followLinks: false)) {
      final name = SpecStorageIo.fileNameOf(entity.path);
      final lower = name.toLowerCase();
      if (reserved.contains(lower)) continue;
      paths._reserveExisting(entity);
      if (entity is! File ||
          lower.contains('.tmp.') ||
          !lower.endsWith(extension)) {
        continue;
      }
      final text = await entity.readAsString();
      try {
        final id = readId == null ? _jsonId(text, formats) : readId(text, name);
        paths._recordId(entity, id);
      } on FormatException catch (error) {
        throw FormatException('${entity.path} : ${error.message}');
      }
    }
    return paths;
  }

  /// Lit l'identité dans le manifeste de chaque sous-dossier géré.
  ///
  /// Un manifeste illisible interrompt la lecture, sauf si [canIgnoreUnreadable]
  /// l'accepte : son dossier reste alors réservé, sans identité connue.
  static Future<SpecStoragePaths> folders(
    Directory directory,
    String manifestName, {
    Set<String> formats = const {},
    bool Function(Directory folder, String content)? canIgnoreUnreadable,
  }) async {
    final paths = SpecStoragePaths._(directory);
    if (!await directory.exists()) return paths;
    await for (final entity in directory.list(followLinks: false)) {
      paths._reserveExisting(entity);
      if (entity is! Directory) continue;
      final manifest = File(
        '${entity.path}${Platform.pathSeparator}$manifestName',
      );
      if (!await manifest.exists()) continue;
      final text = await manifest.readAsString();
      final String id;
      try {
        id = _jsonId(text, formats);
      } on FormatException catch (error) {
        if (canIgnoreUnreadable?.call(entity, text) ?? false) continue;
        throw SpecStorageReadException(
          manifest.path,
          SpecStorageReader.hasGitConflict(text)
              ? 'conflit Git non résolu'
              : error.message,
        );
      }
      paths._recordId(entity, id);
    }
    return paths;
  }

  static String _jsonId(String text, Set<String> formats) {
    final wrapper = jsonDecode(text);
    if (wrapper is Map &&
        wrapper.containsKey('format') &&
        formats.isNotEmpty &&
        !formats.contains(wrapper['format'])) {
      throw FormatException(
        'Format de stockage inattendu : ${wrapper['format']}.',
      );
    }
    final data = wrapper is Map && wrapper['data'] is Map
        ? wrapper['data']
        : wrapper;
    final id = data is Map ? data['id'] : null;
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Identifiant de stockage manquant.');
    }
    return id.trim();
  }

  void _reserveExisting(FileSystemEntity entity) {
    final name = SpecStorageIo.fileNameOf(entity.path);
    if (!_occupied.add(name.toLowerCase())) {
      throw FormatException(
        'Chemins ambigus (casse) dans ${directory.path} : $name',
      );
    }
  }

  void _recordId(FileSystemEntity entity, String id) {
    final previous = _byId[id];
    if (previous != null) {
      throw FormatException(
        'Identifiant $id présent dans ${previous.path} et ${entity.path}.',
      );
    }
    _byId[id] = entity;
  }

  /// Entrées gérées présentes sur disque avant écriture.
  Iterable<MapEntry<String, FileSystemEntity>> get entries => _byId.entries;

  /// Nom déjà attribué à [id] dans cette collection.
  String? existingName(String id) {
    final entity = _byId[id];
    return entity == null ? null : SpecStorageIo.fileNameOf(entity.path);
  }

  /// Alloue dans l'ordre fourni, sans réutiliser un nom occupé par un autre ID.
  Map<String, T> assign<T>(
    Iterable<T> items, {
    required String Function(T) idFor,
    required String Function(T) baseFor,
    String extension = '',
    Iterable<String> reserved = const [],
  }) {
    _occupied.addAll(reserved.map((name) => name.toLowerCase()));
    final seen = <String>{};
    final result = <String, T>{};
    for (final item in items) {
      final id = idFor(item);
      if (!seen.add(id)) {
        throw FormatException(
          'Identifiant $id dupliqué dans ${directory.path}.',
        );
      }
      result[existingName(id) ?? _allocate(baseFor(item), id, extension)] =
          item;
    }
    return result;
  }

  String _allocate(String base, String id, String extension) {
    var candidate = '$base$extension';
    if (!_occupied.add(candidate.toLowerCase())) {
      final stem = '${base}__${SpecStorageSlug.shortSuffixFromId(id)}';
      candidate = '$stem$extension';
      var index = 2;
      while (!_occupied.add(candidate.toLowerCase())) {
        candidate = '${stem}_${index++}$extension';
      }
    }
    return candidate;
  }

  /// Supprime uniquement les entrées déjà identifiées et réellement retirées.
  Future<void> prune(Set<String> keepNames) async {
    for (final entity in _byId.values) {
      if (!keepNames.contains(SpecStorageIo.fileNameOf(entity.path))) {
        await entity.delete(recursive: entity is Directory);
      }
    }
  }
}

/// Utilitaires d'E/S atomiques et déterministes (LF + saut de ligne final).
abstract final class SpecStorageIo {
  static const JsonEncoder _prettyEncoder = JsonEncoder.withIndent('  ');

  /// Sérialise [value] en JSON indenté (2 espaces), fins de ligne LF et
  /// exactement un `\n` final pour limiter les diffs Git.
  static String encodePrettyJson(Object? value) {
    final raw = _prettyEncoder.convert(value).replaceAll('\r\n', '\n');
    return raw.endsWith('\n') ? raw : '$raw\n';
  }

  /// Normalise une chaîne en fins de ligne LF avec saut de ligne final optionnel.
  static String normalizeLf(String text, {bool trailingNewline = true}) {
    final lf = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (!trailingNewline) return lf;
    return lf.endsWith('\n') ? lf : '$lf\n';
  }

  /// Écrit atomiquement [content] dans [target] uniquement si le contenu diffère.
  ///
  /// Retourne `true` si une écriture disque a effectivement eu lieu.
  /// - [flush] : force un `FlushFileBuffers`/`fsync` par fichier (`true` par
  ///   défaut ; mettre `false` pour les sauvegardes en lot afin d'éviter la
  ///   contention disque sur Windows/NTFS).
  /// - [skipExistsCheck] : évite la lecture préalable lorsque [target] est créé
  ///   dans un répertoire neuf.
  /// - [createParentDir] : met à `false` si le dossier parent est déjà garanti.
  /// - [directWrite] : écrit directement dans [target] sans fichier `.tmp` ni
  ///   `rename` (réservé à la création initiale en lot dans un dossier neuf,
  ///   le manifeste `project.json` étant écrit atomiquement en dernier).
  static Future<bool> writeTextAtomicallyIfChanged(
    File target,
    String content, {
    required int Function() nextTmpId,
    bool flush = true,
    bool skipExistsCheck = false,
    bool createParentDir = true,
    bool directWrite = false,
  }) async {
    if (!skipExistsCheck && await target.exists()) {
      try {
        final existing = await target.readAsString();
        if (existing == content) return false;
      } catch (_) {}
    }
    if (createParentDir) {
      await target.parent.create(recursive: true);
    }
    if (directWrite) {
      await target.writeAsString(content, flush: flush);
      return true;
    }
    final tmp = File('${target.path}.tmp.${nextTmpId()}');
    await tmp.writeAsString(content, flush: flush);
    await replaceFile(tmp, target);
    return true;
  }

  /// Écrit atomiquement [payload] en JSON formaté dans [target] si modifié.
  static Future<bool> writeJsonAtomicallyIfChanged(
    File target,
    Object? payload, {
    required int Function() nextTmpId,
    bool flush = true,
    bool skipExistsCheck = false,
    bool createParentDir = true,
    bool directWrite = false,
  }) => writeTextAtomicallyIfChanged(
    target,
    encodePrettyJson(payload),
    nextTmpId: nextTmpId,
    flush: flush,
    skipExistsCheck: skipExistsCheck,
    createParentDir: createParentDir,
    directWrite: directWrite,
  );

  /// Écrit atomiquement des octets bruts dans [target].
  static Future<void> writeBytesAtomically(
    File target,
    Uint8List bytes, {
    required int Function() nextTmpId,
    bool flush = true,
    bool createParentDir = true,
  }) async {
    if (createParentDir) {
      await target.parent.create(recursive: true);
    }
    final tmp = File('${target.path}.tmp.${nextTmpId()}');
    await tmp.writeAsBytes(bytes, flush: flush);
    await replaceFile(tmp, target);
  }

  static const List<Duration> _busyRetryDelays = <Duration>[
    Duration(milliseconds: 50),
    Duration(milliseconds: 200),
  ];

  /// Exécute [action], retentée si un antivirus ou Git tient le fichier un
  /// court instant ; un échec durable est levé.
  static Future<void> _retryWhileBusy(Future<void> Function() action) async {
    for (var attempt = 0; ; attempt++) {
      try {
        return await action();
      } on PathNotFoundException {
        rethrow;
      } on FileSystemException {
        if (attempt == _busyRetryDelays.length) rethrow;
        await Future<void>.delayed(_busyRetryDelays[attempt]);
      }
    }
  }

  /// Remplace [target] par [tmp], entièrement écrit.
  static Future<void> replaceFile(File tmp, File target) =>
      _retryWhileBusy(() => tmp.rename(target.path));

  /// Supprime [entity] (un dossier avec son contenu) s'il existe.
  ///
  /// Un échec durable est levé : l'ignorer ferait réapparaître au prochain
  /// chargement un contenu supprimé.
  static Future<void> deleteIfExists(FileSystemEntity entity) async {
    try {
      await _retryWhileBusy(
        () => entity.delete(recursive: entity is Directory),
      );
    } on PathNotFoundException {
      // Déjà absent.
    }
  }

  /// Supprime dans [directory] les fichiers [extension] absents de [keepFileNames].
  static Future<void> pruneUnexpectedFiles(
    Directory directory,
    Set<String> keepFileNames, {
    String extension = '.json',
  }) async {
    if (!await directory.exists()) return;
    final lowerKeep = {for (final name in keepFileNames) name.toLowerCase()};
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File) continue;
      final fileName = fileNameOf(entity.path);
      if (fileName.contains('.tmp.')) continue;
      if (!fileName.toLowerCase().endsWith(extension.toLowerCase())) continue;
      if (!lowerKeep.contains(fileName.toLowerCase())) {
        await SpecStorageIo.deleteIfExists(entity);
      }
    }
  }

  /// Extrait le nom de fichier depuis un chemin.
  static String fileNameOf(String path) {
    final idx = path.lastIndexOf(Platform.pathSeparator);
    final altIdx = path.lastIndexOf('/');
    final cut = idx > altIdx ? idx : altIdx;
    return cut < 0 ? path : path.substring(cut + 1);
  }
}
