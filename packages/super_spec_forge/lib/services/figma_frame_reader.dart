/// Lecture en PNG d'une frame via l'API REST Figma.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show IOException;
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../models/frontend_design_spec.dart';

/// Échec de lecture affichable sans exposer le jeton ni l'URL signée.
class FigmaReadException implements Exception {
  /// Crée une erreur et indique si une nouvelle autorisation est requise.
  const FigmaReadException(this.message, {this.tokenRejected = false});

  /// Raison de l'échec présentable dans l'interface.
  final String message;

  /// Le jeton lui-même a été rejeté, et pas seulement l'accès au fichier.
  final bool tokenRejected;

  @override
  String toString() => message;
}

/// Récupère l'export PNG d'un seul nœud Figma, sans écrire dans le fichier.
class FigmaFrameReader {
  /// Crée un lecteur. Si fourni, [client] reste sous la responsabilité de l'appelant.
  const FigmaFrameReader({this._client});

  static const _timeout = Duration(seconds: 30);
  static final _fileKeyPattern = RegExp(r'^[A-Za-z0-9]+$');
  static final _nodeIdPattern = RegExp(r'^I?\d+:\d+(?:;\d+:\d+)*$');
  static final _tokenPattern = RegExp(r'^[!-~]+$');
  static final _rejectedTokenMessage = RegExp(
    r'\b(?:(?:invalid|expired|revoked) (?:access |personal access )?token'
    r'|token (?:is |has been |has )?(?:invalid|expired|revoked))\b',
    caseSensitive: false,
  );
  static final _figmaS3Host = RegExp(
    r'^figma-alpha-api\.s3(?:[.-][a-z0-9-]+)?\.amazonaws\.com$',
  );
  static const _pngSignature = <int>[137, 80, 78, 71, 13, 10, 26, 10];

  final http.Client? _client;

  /// Indique si la référence désigne un nœud exportable, pas seulement un fichier.
  static bool hasNode(FigmaNodeReference reference) =>
      _fileKeyPattern.hasMatch(reference.fileKey) &&
      _nodeIdPattern.hasMatch(reference.nodeId);

  /// Demande l'export au moyen d'un jeton personnel `file_content:read`.
  Future<Uint8List> read(
    FigmaNodeReference reference, {
    required String token,
  }) async {
    if (!hasNode(reference)) {
      throw const FigmaReadException(
        'Sélectionnez une frame dans Figma et copiez son lien avec node-id.',
      );
    }
    if (!_tokenPattern.hasMatch(token)) {
      throw const FigmaReadException('Le jeton Figma saisi est invalide.');
    }
    final apiUri = Uri.https(
      'api.figma.com',
      '/v1/images/${reference.fileKey}',
      {'ids': reference.nodeId, 'format': 'png'},
    );
    final client = _client ?? http.Client();
    try {
      final metadata = await _get(
        client,
        apiUri,
        limit: 64 * 1024,
        token: token,
      ).timeout(_timeout);
      final imageUri = _readImageUri(metadata, reference.nodeId);
      final png = await _get(
        client,
        imageUri,
        limit: VibeChatAttachment.maxFileSizeBytes,
      ).timeout(_timeout);
      if (png.length <= _pngSignature.length ||
          _pngSignature.indexed.any((entry) => png[entry.$1] != entry.$2)) {
        throw const FigmaReadException('Figma n’a pas fourni une image PNG.');
      }
      return png;
    } on TimeoutException {
      throw const FigmaReadException(
        'Figma n’a pas répondu à temps. Réessayez.',
      );
    } on http.ClientException {
      throw const FigmaReadException('Connexion à Figma impossible.');
    } on IOException {
      throw const FigmaReadException('Connexion à Figma impossible.');
    } finally {
      if (_client == null) client.close();
    }
  }

  static Uri _readImageUri(Uint8List metadata, String nodeId) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(metadata));
    } on FormatException {
      throw const FigmaReadException('Réponse d’export Figma illisible.');
    }
    if (decoded case {'images': final Map<String, dynamic> images}
        when images.containsKey(nodeId)) {
      final url = images[nodeId];
      if (url == null) {
        throw const FigmaReadException(
          'Figma ne peut pas rendre ce nœud. Vérifiez le lien et choisissez une frame visible.',
        );
      }
      final uri = url is String ? Uri.tryParse(url) : null;
      if (uri != null &&
          uri.scheme == 'https' &&
          uri.port == 443 &&
          uri.userInfo.isEmpty &&
          (uri.host.endsWith('.figma.com') ||
              _figmaS3Host.hasMatch(uri.host))) {
        return uri;
      }
      throw const FigmaReadException(
        'Adresse de téléchargement Figma inattendue.',
      );
    }
    throw const FigmaReadException(
      'Réponse d’export Figma sans la frame demandée.',
    );
  }

  static Future<Uint8List> _get(
    http.Client client,
    Uri uri, {
    required int limit,
    String? token,
  }) async {
    final request = http.Request('GET', uri)..followRedirects = false;
    // Le jeton autorise l'export, jamais le téléchargement de l'URL signée.
    if (token != null) request.headers['X-Figma-Token'] = token;
    final response = await client.send(request);
    switch (response.statusCode) {
      case 200:
        break;
      case 401 when token != null:
        throw _rejectedToken;
      case 403 when token != null:
        // Figma utilise 403 à la fois pour les jetons invalides et les droits insuffisants.
        final errorBody = await _readBytes(response, limit);
        final detail = utf8.decode(errorBody, allowMalformed: true);
        if (_rejectedTokenMessage.hasMatch(detail)) throw _rejectedToken;
        throw const FigmaReadException(
          'Accès Figma refusé. Vérifiez le droit file_content:read et l’accès au fichier, ou remplacez le jeton.',
        );
      case 404 when token != null:
        throw const FigmaReadException(
          'Fichier Figma introuvable ou inaccessible.',
        );
      case 429:
        throw const FigmaReadException(
          'Limite de requêtes Figma atteinte. Réessayez plus tard.',
        );
      case final statusCode:
        throw FigmaReadException(
          'Lecture Figma impossible (HTTP $statusCode).',
        );
    }
    return _readBytes(response, limit);
  }

  static const _rejectedToken = FigmaReadException(
    'Jeton Figma expiré, révoqué ou invalide. Saisissez un nouveau jeton.',
    tokenRejected: true,
  );

  static Future<Uint8List> _readBytes(
    http.StreamedResponse response,
    int limit,
  ) async {
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream) {
      if (chunk.length > limit - bytes.length) {
        throw const FigmaReadException('Réponse Figma trop volumineuse.');
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }
}
