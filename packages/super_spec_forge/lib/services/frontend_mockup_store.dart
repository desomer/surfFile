/// Stockage local atomique et dédupliqué des captures de maquettes Frontend
/// sous `<workspace>/domains/mockups/` ([FrontendMockupStore]).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/domain_catalog.dart';
import '../models/frontend_design_spec.dart';
import 'spec_project_store.dart';
import 'spec_storage_slug.dart';

/// Magasin de fichiers binaires gérant la persistance atomique, la déduplication
/// par empreinte et le nettoyage des maquettes [FrontendMockupSnapshot].
class FrontendMockupStore {
  /// Crée un magasin de maquettes ancré sur [rootDirectory]
  /// (ou [SpecProjectStore.defaultRootDirectory] par défaut).
  FrontendMockupStore([Directory? rootDirectory])
    : rootDirectory = rootDirectory ?? SpecProjectStore.defaultRootDirectory();

  /// Dossier racine du workspace `super_spec_forge`.
  final Directory rootDirectory;

  int _tmpCounter = 0;

  /// Sous-dossier `<rootDirectory>/domains/mockups` hébergeant les fichiers d'images.
  Directory get mockupsDirectory => Directory(
    '${rootDirectory.path}${Platform.pathSeparator}domains${Platform.pathSeparator}mockups',
  );

  /// Résout de manière sécurisée le [File] local pointé par [snapshot] sous [rootDirectory],
  /// en rejetant toute traversée `..` ou chemin absolu.
  File resolveFile(FrontendMockupSnapshot snapshot) {
    snapshot.validate();
    final segments = _parseSafeRelativeSegments(snapshot.relativePath);
    final rootPath = _stripTrailingSeparators(rootDirectory.path);
    return File(
      '$rootPath${Platform.pathSeparator}${segments.join(Platform.pathSeparator)}',
    );
  }

  /// Sauvegarde atomiquement [bytes] sous `domains/mockups/<slug>-<hash>.<ext>`
  /// (avec déduplication déterministe par contenu) et retourne un [FrontendMockupSnapshot] valide.
  Future<FrontendMockupSnapshot> saveFromBytes({
    required Uint8List bytes,
    required String label,
    String fileName = 'mockup.png',
    String mimeType = 'image/png',
    DateTime? now,
  }) async {
    if (bytes.isEmpty) {
      throw const FormatException(
        'Le contenu binaire de la maquette ne peut pas être vide.',
      );
    }

    final normalizedMime = mimeType.trim().isEmpty
        ? 'image/png'
        : mimeType.trim();
    final (:stem, :extension) = _splitFileName(
      fileName,
      fallbackMimeType: normalizedMime,
    );
    final slug = SpecStorageSlug.slugify(
      stem,
      fallback: 'mockup',
      separator: '-',
      maxLength: 48,
    );
    final digest = _fnv1a64Hex(bytes);
    final storedFileName = '$slug-$digest.$extension';
    final relativePath = 'domains/mockups/$storedFileName';

    final targetFile = File(
      '${mockupsDirectory.path}${Platform.pathSeparator}$storedFileName',
    );
    final alreadyStored =
        await targetFile.exists() && await targetFile.length() == bytes.length;
    if (!alreadyStored) {
      await SpecStorageIo.writeBytesAtomically(
        targetFile,
        bytes,
        nextTmpId: () => _tmpCounter++,
      );
    }

    final effectiveLabel = label.trim().isNotEmpty ? label.trim() : stem;
    final generatedToken = shortid.generate().replaceAll(
      RegExp(r'[^A-Za-z0-9_-]'),
      '',
    );
    final idSuffix = generatedToken.isNotEmpty
        ? generatedToken
        : '${digest.substring(0, 8)}_${_tmpCounter++}';

    final snapshot = FrontendMockupSnapshot(
      id: 'mockup_$idSuffix',
      label: effectiveLabel,
      relativePath: relativePath,
      mimeType: _resolveEffectiveMimeType(normalizedMime, extension),
      addedAt: (now ?? DateTime.now()).toUtc(),
    );
    snapshot.validate();
    return snapshot;
  }

  /// Convertit une pièce jointe [VibeChatAttachment] en maquette persistée sur disque
  /// via [saveFromBytes].
  Future<FrontendMockupSnapshot> saveFromAttachment(
    VibeChatAttachment attachment, {
    String? label,
    DateTime? now,
  }) async {
    final resolvedBytes = await _extractAttachmentBytes(attachment);
    final rawName = attachment.name.trim().isNotEmpty
        ? attachment.name.trim()
        : 'mockup.png';
    final (:stem, extension: _) = _splitFileName(
      rawName,
      fallbackMimeType: attachment.mimeType,
    );
    final effectiveLabel = (label != null && label.trim().isNotEmpty)
        ? label.trim()
        : stem;
    final effectiveMimeType = attachment.mimeType.trim().isNotEmpty
        ? attachment.mimeType.trim()
        : 'image/png';

    return saveFromBytes(
      bytes: resolvedBytes,
      label: effectiveLabel,
      fileName: rawName,
      mimeType: effectiveMimeType,
      now: now,
    );
  }

  /// Charge le fichier associé à [snapshot] s'il existe sur disque et le retourne
  /// sous forme de [VibeChatAttachment], ou `null` si le fichier est absent.
  Future<VibeChatAttachment?> toChatAttachment(
    FrontendMockupSnapshot snapshot,
  ) async {
    final file = resolveFile(snapshot);
    if (!await file.exists()) return null;
    final bytes = await file.readAsBytes();
    final fileName = SpecStorageIo.fileNameOf(file.path);
    final effectiveMime = snapshot.mimeType.trim().isNotEmpty
        ? snapshot.mimeType.trim()
        : 'image/png';
    return VibeChatAttachment(
      name: fileName.isNotEmpty ? fileName : 'mockup.png',
      mimeType: effectiveMime,
      bytes: bytes,
      path: file.path,
    );
  }

  /// Supprime le fichier disque de [snapshot] uniquement si aucun composant UI
  /// ni écran à travers `catalog.domains` ne référence encore le même `relativePath`.
  Future<void> deleteSnapshotFileIfUnreferenced(
    FrontendMockupSnapshot snapshot,
    DomainCatalog catalog,
  ) async {
    final file = resolveFile(snapshot);
    final targetKey = _canonicalRelativePathKey(snapshot.relativePath);
    for (final domain in catalog.domains) {
      final frontend = domain.frontendDesign;
      if (frontend == null) continue;
      for (final component in frontend.components) {
        for (final mockup in component.mockups) {
          if (_canonicalRelativePathKey(mockup.relativePath) == targetKey) {
            return;
          }
        }
      }
      for (final screen in frontend.screens) {
        for (final mockup in screen.mockups) {
          if (_canonicalRelativePathKey(mockup.relativePath) == targetKey) {
            return;
          }
        }
      }
    }

    if (await file.exists()) {
      try {
        await file.delete();
      } on FileSystemException {
        // Ignore une suppression concurrente déjà effectuée.
      }
    }
  }

  static List<String> _parseSafeRelativeSegments(String rawPath) {
    final trimmed = rawPath.trim();
    if (trimmed.isEmpty) {
      throw const FormatException(
        'FrontendMockupSnapshot.relativePath ne peut pas être vide.',
      );
    }
    if (trimmed.contains('\x00') || trimmed.contains('..')) {
      throw FormatException(
        'Chemin relatif de maquette invalide : $rawPath',
      );
    }
    if (trimmed.startsWith('/') ||
        trimmed.startsWith(r'\') ||
        RegExp(r'^[A-Za-z]:').hasMatch(trimmed)) {
      throw FormatException(
        'FrontendMockupSnapshot.relativePath doit être relatif : $rawPath',
      );
    }
    final normalized = trimmed.replaceAll(r'\', '/');
    final rawSegments = normalized.split('/');
    final segments = <String>[];
    for (final seg in rawSegments) {
      final clean = seg.trim();
      if (clean.isEmpty) continue;
      if (clean == '.' || clean == '..' || clean.contains(':')) {
        throw FormatException(
          'Segment de chemin de maquette interdit : $rawPath',
        );
      }
      segments.add(clean);
    }
    if (segments.isEmpty) {
      throw FormatException(
        'FrontendMockupSnapshot.relativePath invalide : $rawPath',
      );
    }
    return segments;
  }

  static String _canonicalRelativePathKey(String rawPath) => rawPath
      .trim()
      .replaceAll(r'\', '/')
      .replaceAll(RegExp(r'/+'), '/')
      .replaceAll(RegExp(r'^/+|/+$'), '')
      .toLowerCase();

  static String _stripTrailingSeparators(String path) {
    var result = path;
    while (result.length > 1 &&
        (result.endsWith(Platform.pathSeparator) ||
            result.endsWith('/') ||
            result.endsWith(r'\'))) {
      result = result.substring(0, result.length - 1);
    }
    return result;
  }

  static ({String stem, String extension}) _splitFileName(
    String rawFileName, {
    required String fallbackMimeType,
  }) {
    final baseName = SpecStorageIo.fileNameOf(rawFileName.trim());
    final fallbackExt = _extensionForMimeType(fallbackMimeType);
    if (baseName.isEmpty) {
      return (stem: 'mockup', extension: fallbackExt);
    }
    final dot = baseName.lastIndexOf('.');
    if (dot <= 0 || dot >= baseName.length - 1) {
      return (stem: baseName, extension: fallbackExt);
    }
    final stem = baseName.substring(0, dot).trim();
    final rawExt = baseName
        .substring(dot + 1)
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
    return (
      stem: stem.isEmpty ? 'mockup' : stem,
      extension: rawExt.isEmpty ? fallbackExt : rawExt,
    );
  }

  static String _extensionForMimeType(String mimeType) =>
      switch (mimeType.trim().toLowerCase()) {
        'image/jpeg' || 'image/jpg' => 'jpg',
        'image/webp' => 'webp',
        'image/gif' => 'gif',
        'image/svg+xml' => 'svg',
        'image/bmp' => 'bmp',
        _ => 'png',
      };

  static String _resolveEffectiveMimeType(String rawMimeType, String ext) {
    final trimmed = rawMimeType.trim();
    if (trimmed.isNotEmpty && trimmed != 'application/octet-stream') {
      return trimmed;
    }
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'webp' => 'image/webp',
      'gif' => 'image/gif',
      'svg' => 'image/svg+xml',
      'bmp' => 'image/bmp',
      _ => 'image/png',
    };
  }

  static Future<Uint8List> _extractAttachmentBytes(
    VibeChatAttachment attachment,
  ) async {
    if (attachment.bytes.isNotEmpty) {
      return attachment.bytes;
    }
    final rawText = attachment.textContent?.trim();
    if (rawText != null && rawText.isNotEmpty) {
      final commaIndex = rawText.indexOf(',');
      final candidateBase64 =
          (rawText.startsWith('data:') && commaIndex >= 0)
          ? rawText.substring(commaIndex + 1).trim()
          : rawText;
      try {
        final decoded = base64Decode(candidateBase64);
        if (decoded.isNotEmpty) return decoded;
      } on FormatException {
        return Uint8List.fromList(utf8.encode(rawText));
      }
    }
    final rawPath = attachment.path?.trim();
    if (rawPath != null && rawPath.isNotEmpty) {
      final sourceFile = File(rawPath);
      if (await sourceFile.exists()) {
        return sourceFile.readAsBytes();
      }
    }
    throw const FormatException(
      'La pièce jointe ne contient aucun octet d’image exploitable.',
    );
  }

  /// Calcule l'empreinte FNV-1a 64 bits déterministe (16 caractères hexadécimaux) de [bytes].
  static String _fnv1a64Hex(Uint8List bytes) {
    var a0 = 0x2325;
    var a1 = 0x8422;
    var a2 = 0x9ce4;
    var a3 = 0xcbf2;
    for (var i = 0; i < bytes.length; i++) {
      a0 ^= bytes[i];
      final p0 = a0 * 0x01b3;
      final p1 = a1 * 0x01b3 + (p0 >>> 16);
      final p2 = a2 * 0x01b3 + (a0 << 8) + (p1 >>> 16);
      final p3 = a3 * 0x01b3 + (a1 << 8) + (p2 >>> 16);
      a0 = p0 & 0xffff;
      a1 = p1 & 0xffff;
      a2 = p2 & 0xffff;
      a3 = p3 & 0xffff;
    }
    String hex4(int v) => v.toRadixString(16).padLeft(4, '0');
    return '${hex4(a3)}${hex4(a2)}${hex4(a1)}${hex4(a0)}';
  }
}
