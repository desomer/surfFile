/// Magasin disque de lecture et d'écriture des dossiers de specs par page ([SpecBridgeFolderStore]).
///
/// Gère l'arborescence structurée :
/// - `spec_bridge.manifest.json`
/// - `design/DESIGN.md` et `design/tokens.json`
/// - `repositories/<alias>.{schema,seed,meta}.json`
/// - `pages/<slug>/{page_spec.json,page_spec.md,initial_layout.json,mockups/*}`
/// avec écritures atomiques et validation de sécurité des chemins.
library;

import 'dart:convert';
import 'package:super_container_layout/services/platform/platform_io.dart';
import 'dart:math';

import 'package:flutter/foundation.dart' show immutable;

import '../../models/spec_bridge/spec_bridge_models.dart';
import '../../models/state_machines/state_machine_models.dart';
import '../appearance/appearance_codec.dart';
import '../pages/editor_page_graph.dart';

/// Résultat d'inspection rapide d'un dossier candidat au pont Spec ↔ SuperDesigner.
@immutable
class SpecBridgeDirectoryInspection {
  /// Crée un résultat d'inspection.
  const SpecBridgeDirectoryInspection({
    required this.directory,
    required this.exists,
    required this.isValidBridgeFolder,
    this.manifest,
    this.error,
  });

  /// Dossier inspecté.
  final Directory directory;

  /// Indique si le dossier existe sur disque.
  final bool exists;

  /// Indique si `spec_bridge.manifest.json` est présent et valide.
  final bool isValidBridgeFolder;

  /// Manifeste décodé si valide.
  final SpecBridgeManifest? manifest;

  /// Message d'erreur lisible si le manifeste est absent ou invalide.
  final String? error;
}

/// Service de lecture/écriture atomique des bundles [SpecBridgeBundle] sur disque.
class SpecBridgeFolderStore {
  /// Crée un store configuré avec un [codec] d'apparence optionnel.
  const SpecBridgeFolderStore({this.codec = const AppearanceCodec()});

  /// Codec utilisé pour sérialiser/désérialiser `initial_layout.json`.
  final AppearanceCodec codec;

  static const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

  /// Retourne le fichier manifeste à la racine de [directory].
  static File manifestFileFor(Directory directory) => File(
    '${_normalizeDirPath(directory.path)}${Platform.pathSeparator}'
    '${SpecBridgeManifest.fileName}',
  );

  /// Inspecte rapidement [directory] sans charger toutes les pages ni schémas.
  Future<SpecBridgeDirectoryInspection> inspectDirectory(
    Directory directory,
  ) async {
    final normalized = Directory(_normalizeDirPath(directory.path));
    final dirType = await FileSystemEntity.type(
      normalized.path,
      followLinks: false,
    );
    if (dirType != FileSystemEntityType.directory) {
      return SpecBridgeDirectoryInspection(
        directory: normalized,
        exists: dirType != FileSystemEntityType.notFound,
        isValidBridgeFolder: false,
        error: 'Le dossier n’existe pas ou n’est pas un répertoire.',
      );
    }

    final manifestFile = manifestFileFor(normalized);
    if (!await manifestFile.exists()) {
      return SpecBridgeDirectoryInspection(
        directory: normalized,
        exists: true,
        isValidBridgeFolder: false,
        error:
            'Fichier ${SpecBridgeManifest.fileName} introuvable dans ce dossier.',
      );
    }

    try {
      final raw = jsonDecode(await manifestFile.readAsString(encoding: utf8));
      final manifest = SpecBridgeManifest.fromJson(raw);
      return SpecBridgeDirectoryInspection(
        directory: normalized,
        exists: true,
        isValidBridgeFolder: true,
        manifest: manifest,
      );
    } catch (error) {
      return SpecBridgeDirectoryInspection(
        directory: normalized,
        exists: true,
        isValidBridgeFolder: false,
        error: 'Manifeste invalide : $error',
      );
    }
  }

  /// Lit uniquement l'empreinte globale du manifeste sur disque, ou `null` si indisponible.
  Future<String?> readManifestFingerprint(Directory directory) async {
    final inspection = await inspectDirectory(directory);
    return inspection.manifest?.bundleFingerprint;
  }

  /// Écrit [bundle] dans [targetDirectory] en créant un sous-dossier par page
  /// sous `pages/<slug>/` et en nettoyant les anciens dossiers de pages absents du manifeste.
  ///
  /// [mockupFilesByPageSlug] associe `<pageSlug>` à une carte `<relativeMockupPath> -> File`
  /// afin de copier les captures de maquettes dans `pages/<slug>/mockups/`.
  Future<Directory> writeBundle(
    Directory targetDirectory,
    SpecBridgeBundle bundle, {
    Map<String, Map<String, File>> mockupFilesByPageSlug =
        const <String, Map<String, File>>{},
    bool pruneRemovedPages = true,
    bool pruneRemovedRepositories = true,
  }) async {
    bundle.validate();
    final root = Directory(_normalizeDirPath(targetDirectory.path));
    final rootType = await FileSystemEntity.type(root.path, followLinks: false);
    if (rootType == FileSystemEntityType.link) {
      throw FileSystemException(
        'Le dossier cible ne peut pas être un lien symbolique.',
        root.path,
      );
    }
    await root.create(recursive: true);

    final sep = Platform.pathSeparator;

    // 1. Design (DESIGN.md + tokens.json)
    final designDir = Directory('${root.path}${sep}design');
    if ((bundle.designMarkdown != null &&
            bundle.designMarkdown!.trim().isNotEmpty) ||
        (bundle.tokensJson != null && bundle.tokensJson!.isNotEmpty)) {
      await designDir.create(recursive: true);
      if (bundle.designMarkdown != null &&
          bundle.designMarkdown!.trim().isNotEmpty) {
        await _writeAtomically(
          File('${designDir.path}${sep}DESIGN.md'),
          _normalizeLf(bundle.designMarkdown!),
        );
      }
      if (bundle.tokensJson != null && bundle.tokensJson!.isNotEmpty) {
        await _writeAtomically(
          File('${designDir.path}${sep}tokens.json'),
          '${_prettyJson.convert(bundle.tokensJson)}\n',
        );
      }
    }

    // 2. Repositories (schema + seed + meta)
    final reposDir = Directory('${root.path}${sep}repositories');
    await reposDir.create(recursive: true);
    final writtenRepoFiles = <String>{};
    for (final repo in bundle.repositories.values) {
      final schemaName = '${repo.alias}.schema.json';
      final seedName = '${repo.alias}.seed.json';
      final metaName = '${repo.alias}.meta.json';
      writtenRepoFiles
        ..add(schemaName.toLowerCase())
        ..add(seedName.toLowerCase())
        ..add(metaName.toLowerCase());

      await _writeAtomically(
        File('${reposDir.path}$sep$schemaName'),
        '${_prettyJson.convert(repo.jsonSchema)}\n',
      );
      await _writeAtomically(
        File('${reposDir.path}$sep$seedName'),
        '${_prettyJson.convert(repo.seedData)}\n',
      );
      await _writeAtomically(
        File('${reposDir.path}$sep$metaName'),
        '${_prettyJson.convert(repo.toMetaJson())}\n',
      );
    }

    if (pruneRemovedRepositories && await reposDir.exists()) {
      await for (final entity in reposDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = _baseName(entity.path);
        final isManaged =
            name.endsWith('.schema.json') ||
            name.endsWith('.seed.json') ||
            name.endsWith('.meta.json');
        if (isManaged && !writtenRepoFiles.contains(name.toLowerCase())) {
          await entity.delete();
        }
      }
    }

    // 3. Pages (1 sous-dossier par page)
    final pagesDir = Directory('${root.path}${sep}pages');
    await pagesDir.create(recursive: true);
    final activeSlugsLower = <String>{};

    for (final page in bundle.pages) {
      activeSlugsLower.add(page.slug.toLowerCase());
      final pageDir = Directory('${pagesDir.path}$sep${page.slug}');
      await pageDir.create(recursive: true);

      await _writeAtomically(
        File('${pageDir.path}${sep}page_spec.json'),
        '${_prettyJson.convert(page.toJson())}\n',
      );
      await _writeAtomically(
        File('${pageDir.path}${sep}page_spec.md'),
        _normalizeLf(page.specMarkdown),
      );

      final layoutFile = File('${pageDir.path}${sep}initial_layout.json');
      if (page.initialSlice != null && !page.initialSlice!.isEmpty) {
        final encodedSlice = SpecBridgePageSpec.encodeSlice(
          page.initialSlice!,
          codec: codec,
        );
        await _writeAtomically(
          layoutFile,
          '${_prettyJson.convert(encodedSlice)}\n',
        );
      } else if (await layoutFile.exists()) {
        await layoutFile.delete();
      }

      // Copie sécurisée des maquettes locales éventuelles.
      final pageMockups = mockupFilesByPageSlug[page.slug];
      if (pageMockups != null && pageMockups.isNotEmpty) {
        for (final entry in pageMockups.entries) {
          final relPath = entry.key;
          final sourceFile = entry.value;
          if (!await sourceFile.exists()) continue;
          final targetMockup = _resolveSafeChildFile(pageDir, relPath);
          await targetMockup.parent.create(recursive: true);
          final bytes = await sourceFile.readAsBytes();
          await _writeBytesAtomically(targetMockup, bytes);
        }
      }
    }

    if (pruneRemovedPages && await pagesDir.exists()) {
      await for (final entity in pagesDir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final folderName = _baseName(entity.path);
        final pageSpecMarker = File('${entity.path}${sep}page_spec.json');
        if (!activeSlugsLower.contains(folderName.toLowerCase()) &&
            await pageSpecMarker.exists()) {
          await entity.delete(recursive: true);
        }
      }
    }

    // 3 bis. Machines à états & gardes de navigation optionnelles
    final stateMachinesFile = File('${root.path}${sep}state_machines.json');
    if (bundle.stateMachines != null && bundle.stateMachines!.isNotEmpty) {
      await _writeAtomically(
        stateMachinesFile,
        '${_prettyJson.convert(bundle.stateMachines!.toJson())}\n',
      );
    } else if (await stateMachinesFile.exists()) {
      await stateMachinesFile.delete();
    }

    // 4. Manifeste écrit en dernier (commit logique).
    await _writeAtomically(
      manifestFileFor(root),
      '${_prettyJson.convert(bundle.manifest.toJson())}\n',
    );
    return root;
  }

  /// Charge intégralement un [SpecBridgeBundle] depuis [sourceDirectory].
  Future<SpecBridgeBundle> loadBundle(Directory sourceDirectory) async {
    final root = Directory(_normalizeDirPath(sourceDirectory.path));
    final inspection = await inspectDirectory(root);
    if (!inspection.isValidBridgeFolder || inspection.manifest == null) {
      throw FormatException(
        inspection.error ?? 'Dossier de specs SuperSpecForge invalide.',
      );
    }
    final manifest = inspection.manifest!;

    // 1. Design optionnel
    String? designMarkdown;
    if (manifest.designMarkdownPath != null) {
      final designFile = _resolveSafeChildFile(
        root,
        manifest.designMarkdownPath!,
      );
      if (await designFile.exists()) {
        designMarkdown = await designFile.readAsString(encoding: utf8);
      }
    }
    Map<String, Object?>? tokensJson;
    if (manifest.tokensJsonPath != null) {
      final tokensFile = _resolveSafeChildFile(root, manifest.tokensJsonPath!);
      if (await tokensFile.exists()) {
        final decoded = jsonDecode(
          await tokensFile.readAsString(encoding: utf8),
        );
        if (decoded is Map) {
          tokensJson = Map<String, Object?>.from(decoded);
        }
      }
    }

    // 2. Repositories
    final repositories = <String, SpecBridgeRepositorySpec>{};
    for (final repoRef in manifest.repositories) {
      final schemaFile = _resolveSafeChildFile(root, repoRef.schemaPath);
      final seedFile = _resolveSafeChildFile(root, repoRef.seedPath);
      final metaFile = _resolveSafeChildFile(root, repoRef.metaPath);

      if (!await schemaFile.exists()) {
        throw FormatException(
          'JSON Schema introuvable pour le repository "${repoRef.alias}" : ${repoRef.schemaPath}',
        );
      }
      if (!await seedFile.exists()) {
        throw FormatException(
          'Seed JSON introuvable pour le repository "${repoRef.alias}" : ${repoRef.seedPath}',
        );
      }

      final schemaDecoded = jsonDecode(
        await schemaFile.readAsString(encoding: utf8),
      );
      final seedDecoded = jsonDecode(
        await seedFile.readAsString(encoding: utf8),
      );
      if (schemaDecoded is! Map || seedDecoded is! Map) {
        throw FormatException(
          'Le schéma ou le seed du repository "${repoRef.alias}" doit être un objet JSON.',
        );
      }

      Map<String, Object?> metaMap;
      if (await metaFile.exists()) {
        final metaDecoded = jsonDecode(
          await metaFile.readAsString(encoding: utf8),
        );
        if (metaDecoded is! Map) {
          throw FormatException(
            'Métadonnées invalides pour le repository "${repoRef.alias}".',
          );
        }
        metaMap = Map<String, Object?>.from(metaDecoded);
      } else {
        metaMap = <String, Object?>{
          'alias': repoRef.alias,
          'collectionKey': repoRef.collectionKey,
          'title': repoRef.title,
          'technicalName': repoRef.technicalName,
          'contractEntryId': repoRef.contractEntryId,
          'version': repoRef.version,
          'schemaFingerprint': repoRef.schemaFingerprint,
        };
      }

      final repoSpec = SpecBridgeRepositorySpec.fromParts(
        meta: metaMap,
        jsonSchema: Map<String, Object?>.from(schemaDecoded),
        seedData: Map<String, Object?>.from(seedDecoded),
      );
      repositories[repoSpec.alias] = repoSpec;
    }

    // 3. Pages (1 sous-dossier par page)
    final pages = <SpecBridgePageSpec>[];
    final sep = Platform.pathSeparator;
    for (final pageRef in manifest.pages) {
      final pageDir = _resolveSafeChildDirectory(root, pageRef.folderPath);
      final specFile = File('${pageDir.path}${sep}page_spec.json');
      if (!await specFile.exists()) {
        throw FormatException(
          'Fichier page_spec.json introuvable pour la page "${pageRef.name}" (${pageRef.folderPath}).',
        );
      }
      final rawSpec = jsonDecode(await specFile.readAsString(encoding: utf8));

      final mdFile = File('${pageDir.path}${sep}page_spec.md');
      final specMarkdown = await mdFile.exists()
          ? await mdFile.readAsString(encoding: utf8)
          : '';

      EditorPageAppearanceSlice? initialSlice;
      final layoutFile = File('${pageDir.path}${sep}initial_layout.json');
      if (await layoutFile.exists()) {
        final rawLayout = jsonDecode(
          await layoutFile.readAsString(encoding: utf8),
        );
        initialSlice = SpecBridgePageSpec.decodeSlice(rawLayout, codec: codec);
      }

      final pageSpec = SpecBridgePageSpec.fromJson(
        rawSpec,
        specMarkdown: specMarkdown,
        initialSlice: initialSlice,
      );
      pages.add(pageSpec);
    }

    AppStateMachineCatalog? stateMachines;
    if (manifest.stateMachinesPath != null) {
      final smFile = _resolveSafeChildFile(root, manifest.stateMachinesPath!);
      if (await smFile.exists()) {
        final rawSm = jsonDecode(await smFile.readAsString(encoding: utf8));
        stateMachines = AppStateMachineCatalog.fromJson(rawSm);
      }
    }

    final bundle = SpecBridgeBundle(
      manifest: manifest,
      repositories: repositories,
      pages: pages,
      designMarkdown: designMarkdown,
      tokensJson: tokensJson,
      stateMachines: stateMachines,
      rootDirectory: root,
    );
    bundle.validate();
    return bundle;
  }

  static File _resolveSafeChildFile(Directory base, String relativePath) {
    final segments = _parseSafeSegments(relativePath);
    final sep = Platform.pathSeparator;
    return File('${_normalizeDirPath(base.path)}$sep${segments.join(sep)}');
  }

  static Directory _resolveSafeChildDirectory(
    Directory base,
    String relativePath,
  ) {
    final segments = _parseSafeSegments(relativePath);
    final sep = Platform.pathSeparator;
    return Directory(
      '${_normalizeDirPath(base.path)}$sep${segments.join(sep)}',
    );
  }

  static List<String> _parseSafeSegments(String relativePath) {
    final trimmed = relativePath.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('/') ||
        trimmed.startsWith(r'\') ||
        RegExp(r'^[A-Za-z]:').hasMatch(trimmed)) {
      throw FormatException('Chemin relatif interdit : $relativePath');
    }
    final segments = trimmed.split(RegExp(r'[/\\]+'));
    for (final seg in segments) {
      if (seg.isEmpty || seg == '.' || seg == '..') {
        throw FormatException('Traversée de chemin interdite : $relativePath');
      }
    }
    return segments;
  }

  static String _normalizeDirPath(String rawPath) {
    var path = rawPath.trim();
    final sep = Platform.pathSeparator;
    path = path.replaceAll(sep == r'\' ? '/' : r'\', sep);
    while (path.length > 1 && path.endsWith(sep)) {
      if (Platform.isWindows && path.length == 3 && path[1] == ':') {
        break;
      }
      path = path.substring(0, path.length - 1);
    }
    return path;
  }

  static String _baseName(String fullPath) {
    final normalized = _normalizeDirPath(fullPath);
    final idx = normalized.lastIndexOf(Platform.pathSeparator);
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  static String _normalizeLf(String text) =>
      text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');

  static Future<void> _writeAtomically(File target, String content) async {
    await target.parent.create(recursive: true);
    final suffix = List.generate(
      10,
      (_) => Random().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final temp = File('${target.path}.$pid.$suffix.tmp');
    await temp.create(exclusive: true);
    try {
      await temp.writeAsString(content, encoding: utf8, flush: true);
      await temp.rename(target.path);
    } finally {
      if (await FileSystemEntity.type(temp.path, followLinks: false) ==
          FileSystemEntityType.file) {
        await temp.delete();
      }
    }
  }

  static Future<void> _writeBytesAtomically(
    File target,
    List<int> bytes,
  ) async {
    await target.parent.create(recursive: true);
    final suffix = List.generate(
      10,
      (_) => Random().nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final temp = File('${target.path}.$pid.$suffix.tmp');
    await temp.create(exclusive: true);
    try {
      await temp.writeAsBytes(bytes, flush: true);
      await temp.rename(target.path);
    } finally {
      if (await FileSystemEntity.type(temp.path, followLinks: false) ==
          FileSystemEntityType.file) {
        await temp.delete();
      }
    }
  }
}
