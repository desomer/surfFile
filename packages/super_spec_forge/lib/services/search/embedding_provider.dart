/// Fournisseurs d'embeddings vectoriels pour le moteur de recherche hybride de
/// `super_spec_forge` ([WorkspaceEmbeddingProvider], [GeminiEmbeddingProvider],
/// [OpenAiCompatibleEmbeddingProvider], [NoopEmbeddingProvider],
/// [RoutingEmbeddingProvider]).
///
/// Respecte strictement le routage `auto_with_override` :
/// - suit le fournisseur IA actif (`Gemini` ou `OpenAI / Compatible`) ;
/// - autorise un override explicite dans Paramètres (ex. Ollama/`llama.cpp` ou
///   Gemini Embeddings même lorsque le chat utilise Claude API / Claude CLI) ;
/// - garantit la souveraineté locale : un chat pointant vers un serveur local
///   (`127.0.0.1` / `localhost`) n'envoie jamais de données vers une API cloud ;
/// - se replie silencieusement sur FTS5 seul (`NoopEmbeddingProvider`) si aucun
///   endpoint d'embeddings n'est configuré ou joignable.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/hybrid_search_models.dart';
import '../ai_provider_settings_controller.dart';

/// Réponse HTTP brute retournée par [EmbeddingHttpTransport].
@immutable
class EmbeddingHttpResponse {
  /// Construit une réponse HTTP d'embeddings.
  const EmbeddingHttpResponse({
    required this.statusCode,
    required this.body,
  });

  /// Code HTTP (`200`, `400`, `401`, `404`…).
  final int statusCode;

  /// Corps UTF-8 brut de la réponse.
  final String body;
}

/// Transport HTTP injectable facilitant les tests déterministes sans réseau.
abstract interface class EmbeddingHttpTransport {
  /// Exécute une requête `POST` JSON avec en-têtes personnalisés.
  Future<EmbeddingHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
    Duration timeout = const Duration(seconds: 30),
  });
}

/// Implémentation `dart:io` de [EmbeddingHttpTransport] (instancie le client
/// HTTP paresseusement et libère proprement les connexions après chaque appel).
class DartIoEmbeddingHttpTransport implements EmbeddingHttpTransport {
  /// Crée un transport HTTP `dart:io` optionnellement adossé à [httpClient].
  DartIoEmbeddingHttpTransport({HttpClient? httpClient})
    : _injectedClient = httpClient;

  final HttpClient? _injectedClient;

  @override
  Future<EmbeddingHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
    Duration timeout = const Duration(seconds: 30),
  }) async {
    final owned = _injectedClient == null;
    final client =
        _injectedClient ??
        (HttpClient()..connectionTimeout = const Duration(seconds: 15));
    try {
      final request = await client.postUrl(uri).timeout(timeout);
      request.headers.contentType = ContentType.json;
      headers.forEach(request.headers.set);
      final payload = utf8.encode(jsonEncode(body));
      request.add(payload);
      final response = await request.close().timeout(timeout);
      final raw = await utf8.decodeStream(response).timeout(timeout);
      return EmbeddingHttpResponse(statusCode: response.statusCode, body: raw);
    } finally {
      if (owned) {
        client.close(force: true);
      }
    }
  }
}

/// Résultat du diagnostic de connexion d'un fournisseur d'embeddings.
@immutable
class EmbeddingConnectionStatus {
  /// Construit un résultat de diagnostic.
  const EmbeddingConnectionStatus({
    required this.isAvailable,
    required this.providerLabel,
    required this.modelKey,
    this.dimensions = 0,
    this.latencyMs = 0,
    this.message = '',
  });

  /// Vrai si le provider a produit un vecteur valide.
  final bool isAvailable;

  /// Libellé lisible du provider testé.
  final String providerLabel;

  /// Clé technique du modèle.
  final String modelKey;

  /// Dimension du vecteur retourné (0 si échec).
  final int dimensions;

  /// Latence aller-retour mesurée en millisecondes.
  final int latencyMs;

  /// Message synthétique de succès ou d'erreur.
  final String message;
}

/// Contrat abstrait d'un générateur de vecteurs d'embeddings.
abstract interface class WorkspaceEmbeddingProvider {
  /// Clé stable identifiant fournisseur + endpoint + modèle + dimension.
  /// Une valeur vide signifie que la vectorisation est désactivée (FTS5 seul).
  String get modelKey;

  /// Libellé humain affiché dans l'UI Paramètres et les diagnostics.
  String get displayLabel;

  /// Indique si le fournisseur est activement configuré (hors vérif clé async).
  bool get isConfigured;

  /// Vérifie si le fournisseur peut actuellement vectoriser (clé présente / local).
  Future<bool> isAvailable();

  /// Génère un vecteur `Float32List` par texte d'entrée dans le même ordre.
  Future<List<Float32List>> embedTexts(
    List<String> texts, {
    EmbeddingTaskType taskType = EmbeddingTaskType.document,
  });

  /// Exécute un test léger de vectorisation pour diagnostiquer l'endpoint.
  Future<EmbeddingConnectionStatus> testConnection();
}

/// Retourne `true` si [baseUrl] pointe vers une adresse locale (`localhost`,
/// `127.0.0.1`, `[::1]`, `0.0.0.0`).
bool isLocalEmbeddingEndpoint(String baseUrl) {
  final trimmed = baseUrl.trim();
  if (trimmed.isEmpty) return false;
  final uri = Uri.tryParse(trimmed);
  final host = (uri?.host ?? '').trim().toLowerCase();
  return host == 'localhost' ||
      host == '127.0.0.1' ||
      host == '::1' ||
      host == '0.0.0.0' ||
      host.endsWith('.local');
}

/// Fournisseur inactif utilisé lorsque la recherche fonctionne en FTS5 seul.
class NoopEmbeddingProvider implements WorkspaceEmbeddingProvider {
  /// Construit un fournisseur inactif avec une raison descriptive optionnelle.
  const NoopEmbeddingProvider({this.reason = 'FTS5 seul'});

  /// Libellé court expliquant pourquoi les vecteurs sont inactifs.
  final String reason;

  @override
  String get modelKey => '';

  @override
  String get displayLabel => reason;

  @override
  bool get isConfigured => false;

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<List<Float32List>> embedTexts(
    List<String> texts, {
    EmbeddingTaskType taskType = EmbeddingTaskType.document,
  }) async => const <Float32List>[];

  @override
  Future<EmbeddingConnectionStatus> testConnection() async =>
      EmbeddingConnectionStatus(
        isAvailable: false,
        providerLabel: displayLabel,
        modelKey: '',
        message: 'Recherche vectorielle inactive ($reason). Index FTS5 actif.',
      );
}

/// Fournisseur d'embeddings REST Google Gemini (`v1beta/models/...:batchEmbedContents`).
class GeminiEmbeddingProvider implements WorkspaceEmbeddingProvider {
  /// Crée un fournisseur Gemini Embeddings.
  GeminiEmbeddingProvider({
    String model = EmbeddingSettings.defaultGeminiModel,
    this.outputDimensionality = EmbeddingSettings.defaultOutputDimensionality,
    Future<String> Function()? apiKeyResolver,
    EmbeddingHttpTransport? transport,
  }) : model = _normalizeModel(model),
       _apiKeyResolver = apiKeyResolver ?? _defaultGeminiKeyResolver,
       _transport = transport ?? DartIoEmbeddingHttpTransport();

  /// Identifiant du modèle Gemini (sans préfixe `models/`).
  final String model;

  /// Dimension cible demandée (`outputDimensionality`).
  final int outputDimensionality;

  final Future<String> Function() _apiKeyResolver;
  final EmbeddingHttpTransport _transport;

  static const List<String> _fallbackModels = <String>[
    'text-embedding-004',
    'gemini-embedding-001',
  ];

  static String _normalizeModel(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return EmbeddingSettings.defaultGeminiModel;
    return trimmed.startsWith('models/')
        ? trimmed.substring('models/'.length)
        : trimmed;
  }

  static Future<String> _defaultGeminiKeyResolver() async {
    final envKey = (await resolveGeminiApiKey()).trim();
    if (envKey.isNotEmpty) return envKey;
    return (await resolveGeminiFallbackApiKey()).trim();
  }

  @override
  String get modelKey => 'gemini:$model:$outputDimensionality';

  @override
  String get displayLabel => 'Gemini ($model)';

  @override
  bool get isConfigured => true;

  @override
  Future<bool> isAvailable() async {
    try {
      final key = (await _apiKeyResolver()).trim();
      return key.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<Float32List>> embedTexts(
    List<String> texts, {
    EmbeddingTaskType taskType = EmbeddingTaskType.document,
  }) async {
    if (texts.isEmpty) return const <Float32List>[];
    final apiKey = (await _apiKeyResolver()).trim();
    if (apiKey.isEmpty) {
      throw StateError('Clé API Gemini absente pour la génération d’embeddings.');
    }

    final candidates = <String>[
      model,
      for (final fb in _fallbackModels)
        if (fb != model) fb,
    ];

    Object? lastError;
    for (final candidate in candidates) {
      try {
        return await _callBatchEmbed(
          apiKey: apiKey,
          candidateModel: candidate,
          texts: texts,
          taskType: taskType,
          includeDimensions: true,
        );
      } on _GeminiEmbeddingHttpException catch (e) {
        lastError = e;
        if (e.statusCode == 400) {
          // Certains modèles ou versions API refusent `outputDimensionality` ou `taskType`.
          try {
            return await _callBatchEmbed(
              apiKey: apiKey,
              candidateModel: candidate,
              texts: texts,
              taskType: taskType,
              includeDimensions: false,
            );
          } catch (inner) {
            lastError = inner;
          }
        } else if (e.statusCode != 404) {
          rethrow;
        }
      }
    }
    throw lastError ?? StateError('Échec de génération d’embeddings Gemini.');
  }

  Future<List<Float32List>> _callBatchEmbed({
    required String apiKey,
    required String candidateModel,
    required List<String> texts,
    required EmbeddingTaskType taskType,
    required bool includeDimensions,
  }) async {
    final uri = Uri.parse(
      'https://generativelanguage.googleapis.com/v1beta/models/$candidateModel:batchEmbedContents',
    );
    final taskString = taskType == EmbeddingTaskType.query
        ? 'RETRIEVAL_QUERY'
        : 'RETRIEVAL_DOCUMENT';
    final requests = <Map<String, Object?>>[
      for (final text in texts)
        <String, Object?>{
          'model': 'models/$candidateModel',
          'content': <String, Object?>{
            'parts': <Map<String, Object?>>[
              <String, Object?>{'text': text.trim().isEmpty ? ' ' : text},
            ],
          },
          if (includeDimensions) 'taskType': taskString,
          if (includeDimensions && outputDimensionality > 0)
            'outputDimensionality': outputDimensionality,
        },
    ];

    final response = await _transport.postJson(
      uri,
      headers: <String, String>{'x-goog-api-key': apiKey},
      body: <String, Object?>{'requests': requests},
    );

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _GeminiEmbeddingHttpException(
        response.statusCode,
        'Gemini Embeddings HTTP ${response.statusCode}: ${_truncate(response.body, 220)}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['embeddings'] is! List) {
      throw const FormatException(
        'Réponse Gemini batchEmbedContents invalide (champ embeddings manquant).',
      );
    }
    final rawList = decoded['embeddings'] as List;
    if (rawList.length != texts.length) {
      throw FormatException(
        'Nombre de vecteurs Gemini inattendu (${rawList.length} au lieu de ${texts.length}).',
      );
    }
    return <Float32List>[
      for (final item in rawList) _parseVector((item as Map)['values']),
    ];
  }

  @override
  Future<EmbeddingConnectionStatus> testConnection() async {
    final sw = Stopwatch()..start();
    try {
      final vectors = await embedTexts(
        const <String>['test connexion embedding super spec forge'],
        taskType: EmbeddingTaskType.query,
      );
      sw.stop();
      final dim = vectors.isEmpty ? 0 : vectors.first.length;
      return EmbeddingConnectionStatus(
        isAvailable: dim > 0,
        providerLabel: displayLabel,
        modelKey: modelKey,
        dimensions: dim,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Connexion OK ($dim dimensions, ${sw.elapsedMilliseconds} ms).',
      );
    } catch (e) {
      sw.stop();
      return EmbeddingConnectionStatus(
        isAvailable: false,
        providerLabel: displayLabel,
        modelKey: modelKey,
        latencyMs: sw.elapsedMilliseconds,
        message: '$e',
      );
    }
  }
}

class _GeminiEmbeddingHttpException implements Exception {
  const _GeminiEmbeddingHttpException(this.statusCode, this.message);
  final int statusCode;
  final String message;

  @override
  String toString() => message;
}

/// Fournisseur d'embeddings REST OpenAI ou serveur local compatible
/// (`POST <baseUrl>/embeddings` : OpenAI, Ollama, `llama.cpp`, LM Studio, vLLM…).
class OpenAiCompatibleEmbeddingProvider implements WorkspaceEmbeddingProvider {
  /// Crée un fournisseur OpenAI / compatible.
  OpenAiCompatibleEmbeddingProvider({
    String baseUrl = '',
    String model = '',
    this.outputDimensionality = EmbeddingSettings.defaultOutputDimensionality,
    Future<String> Function()? apiKeyResolver,
    EmbeddingHttpTransport? transport,
  }) : baseUrl = _normalizeBaseUrl(baseUrl),
       model = model.trim().isEmpty
           ? EmbeddingSettings.defaultOpenAiModel
           : model.trim(),
       _apiKeyResolver = apiKeyResolver ?? _defaultOpenAiKeyResolver,
       _transport = transport ?? DartIoEmbeddingHttpTransport();

  /// URL de base normalisée (sans `/` final, ex. `http://127.0.0.1:11434/v1`).
  final String baseUrl;

  /// Identifiant du modèle d'embeddings.
  final String model;

  /// Dimension souhaitée (envoyée uniquement sur les modèles OpenAI `text-embedding-3-*`).
  final int outputDimensionality;

  final Future<String> Function() _apiKeyResolver;
  final EmbeddingHttpTransport _transport;

  static const String defaultOpenAiBaseUrl = 'https://api.openai.com/v1';

  static String _normalizeBaseUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return defaultOpenAiBaseUrl;
    var cleaned = trimmed;
    while (cleaned.endsWith('/')) {
      cleaned = cleaned.substring(0, cleaned.length - 1);
    }
    return cleaned;
  }

  static Future<String> _defaultOpenAiKeyResolver() async {
    final envKey = (await resolveOpenAiApiKey()).trim();
    if (envKey.isNotEmpty) return envKey;
    return (await resolveOpenAiFallbackApiKey()).trim();
  }

  /// Vrai si l'endpoint configuré est un serveur local (pas de clé API requise).
  bool get isLocal => isLocalEmbeddingEndpoint(baseUrl);

  @override
  String get modelKey => 'openai:$baseUrl:$model';

  @override
  String get displayLabel =>
      isLocal ? 'Local ($model)' : 'OpenAI ($model)';

  @override
  bool get isConfigured => model.trim().isNotEmpty;

  @override
  Future<bool> isAvailable() async {
    if (!isConfigured) return false;
    if (isLocal) return true;
    try {
      final key = (await _apiKeyResolver()).trim();
      return key.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<List<Float32List>> embedTexts(
    List<String> texts, {
    EmbeddingTaskType taskType = EmbeddingTaskType.document,
  }) async {
    if (texts.isEmpty) return const <Float32List>[];
    final apiKey = (await _apiKeyResolver()).trim();
    if (!isLocal && apiKey.isEmpty) {
      throw StateError(
        'Clé API OpenAI absente pour la génération d’embeddings sur $baseUrl.',
      );
    }

    final uri = Uri.parse('$baseUrl/embeddings');
    final sendDimensions =
        !isLocal &&
        outputDimensionality > 0 &&
        model.toLowerCase().startsWith('text-embedding-3');
    final body = <String, Object?>{
      'model': model,
      'input': <String>[
        for (final t in texts) t.trim().isEmpty ? ' ' : t,
      ],
      if (sendDimensions) 'dimensions': outputDimensionality,
    };
    final headers = <String, String>{
      if (apiKey.isNotEmpty) 'Authorization': 'Bearer $apiKey',
    };

    final response = await _transport.postJson(
      uri,
      headers: headers,
      body: body,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Embeddings HTTP ${response.statusCode} sur $uri: ${_truncate(response.body, 220)}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map || decoded['data'] is! List) {
      throw const FormatException(
        'Réponse /embeddings invalide (champ data manquant).',
      );
    }
    final data = decoded['data'] as List;
    final indexed = <int, Float32List>{};
    for (var i = 0; i < data.length; i++) {
      final entry = data[i];
      if (entry is! Map) continue;
      final idx = entry['index'] is num ? (entry['index'] as num).toInt() : i;
      indexed[idx] = _parseVector(entry['embedding']);
    }
    if (indexed.length != texts.length) {
      throw FormatException(
        'Nombre de vecteurs retournés inattendu (${indexed.length} au lieu de ${texts.length}).',
      );
    }
    return <Float32List>[
      for (var i = 0; i < texts.length; i++) indexed[i]!,
    ];
  }

  @override
  Future<EmbeddingConnectionStatus> testConnection() async {
    final sw = Stopwatch()..start();
    try {
      final vectors = await embedTexts(
        const <String>['test connexion embedding super spec forge'],
        taskType: EmbeddingTaskType.query,
      );
      sw.stop();
      final dim = vectors.isEmpty ? 0 : vectors.first.length;
      return EmbeddingConnectionStatus(
        isAvailable: dim > 0,
        providerLabel: displayLabel,
        modelKey: modelKey,
        dimensions: dim,
        latencyMs: sw.elapsedMilliseconds,
        message: 'Connexion OK ($dim dimensions, ${sw.elapsedMilliseconds} ms).',
      );
    } catch (e) {
      sw.stop();
      return EmbeddingConnectionStatus(
        isAvailable: false,
        providerLabel: displayLabel,
        modelKey: modelKey,
        latencyMs: sw.elapsedMilliseconds,
        message: '$e',
      );
    }
  }
}

/// Routeur résolvant dynamiquement le [WorkspaceEmbeddingProvider] actif à
/// partir de [SpecAiProviderSettings] (`auto_with_override` + garde locale).
class RoutingEmbeddingProvider implements WorkspaceEmbeddingProvider {
  /// Crée un routeur d'embeddings réactif aux paramètres courants.
  RoutingEmbeddingProvider({
    required this.settingsReader,
    this.geminiApiKeyResolver,
    this.openAiApiKeyResolver,
    EmbeddingHttpTransport? transport,
  }) : _transport = transport ?? DartIoEmbeddingHttpTransport();

  /// Lecteur des paramètres IA/embeddings courants.
  final SpecAiProviderSettings Function() settingsReader;

  /// Résolveur optionnel de clé API Gemini.
  final Future<String> Function()? geminiApiKeyResolver;

  /// Résolveur optionnel de clé API OpenAI / compatible.
  final Future<String> Function()? openAiApiKeyResolver;

  final EmbeddingHttpTransport _transport;

  /// Résout le fournisseur effectif à l'instant courant.
  WorkspaceEmbeddingProvider resolveCurrent() {
    final ai = settingsReader();
    final emb = ai.embeddingSettings;

    switch (emb.mode) {
      case EmbeddingProviderMode.disabled:
        return const NoopEmbeddingProvider(reason: 'FTS5 seul (désactivé)');

      case EmbeddingProviderMode.gemini:
        return GeminiEmbeddingProvider(
          model: emb.geminiModel,
          outputDimensionality: emb.outputDimensionality,
          apiKeyResolver: geminiApiKeyResolver,
          transport: _transport,
        );

      case EmbeddingProviderMode.openAiCompatible:
        final effectiveUrl = emb.openAiBaseUrl.trim().isNotEmpty
            ? emb.openAiBaseUrl.trim()
            : ai.openAiBaseUrl.trim();
        final effectiveModel = emb.openAiModel.trim().isNotEmpty
            ? emb.openAiModel.trim()
            : (isLocalEmbeddingEndpoint(effectiveUrl)
                  ? ai.openAiModel.trim()
                  : EmbeddingSettings.defaultOpenAiModel);
        if (effectiveModel.isEmpty) {
          return const NoopEmbeddingProvider(
            reason: 'FTS5 seul (modèle local non défini)',
          );
        }
        return OpenAiCompatibleEmbeddingProvider(
          baseUrl: effectiveUrl,
          model: effectiveModel,
          outputDimensionality: emb.outputDimensionality,
          apiKeyResolver: openAiApiKeyResolver,
          transport: _transport,
        );

      case EmbeddingProviderMode.auto:
        switch (ai.provider) {
          case SpecAiProvider.gemini:
            return GeminiEmbeddingProvider(
              model: emb.geminiModel,
              outputDimensionality: emb.outputDimensionality,
              apiKeyResolver: geminiApiKeyResolver,
              transport: _transport,
            );

          case SpecAiProvider.openAi:
            final url = emb.openAiBaseUrl.trim().isNotEmpty
                ? emb.openAiBaseUrl.trim()
                : ai.openAiBaseUrl.trim();
            final local = isLocalEmbeddingEndpoint(url);
            // Garde de souveraineté : en mode local, ne jamais basculer sur le cloud.
            if (local) {
              final localModel = emb.openAiModel.trim().isNotEmpty
                  ? emb.openAiModel.trim()
                  : ai.openAiModel.trim();
              if (localModel.isEmpty) {
                return const NoopEmbeddingProvider(
                  reason: 'FTS5 seul (serveur local sans modèle embedding)',
                );
              }
              return OpenAiCompatibleEmbeddingProvider(
                baseUrl: url,
                model: localModel,
                outputDimensionality: emb.outputDimensionality,
                apiKeyResolver: openAiApiKeyResolver,
                transport: _transport,
              );
            }
            return OpenAiCompatibleEmbeddingProvider(
              baseUrl: url,
              model: emb.openAiModel.trim().isNotEmpty
                  ? emb.openAiModel.trim()
                  : EmbeddingSettings.defaultOpenAiModel,
              outputDimensionality: emb.outputDimensionality,
              apiKeyResolver: openAiApiKeyResolver,
              transport: _transport,
            );

          case SpecAiProvider.claudeApi:
          case SpecAiProvider.claudeCli:
            return const NoopEmbeddingProvider(
              reason: 'FTS5 seul (Claude sans override embeddings)',
            );
        }
    }
  }

  @override
  String get modelKey => resolveCurrent().modelKey;

  @override
  String get displayLabel => resolveCurrent().displayLabel;

  @override
  bool get isConfigured => resolveCurrent().isConfigured;

  @override
  Future<bool> isAvailable() => resolveCurrent().isAvailable();

  @override
  Future<List<Float32List>> embedTexts(
    List<String> texts, {
    EmbeddingTaskType taskType = EmbeddingTaskType.document,
  }) => resolveCurrent().embedTexts(texts, taskType: taskType);

  @override
  Future<EmbeddingConnectionStatus> testConnection() =>
      resolveCurrent().testConnection();
}

Float32List _parseVector(Object? raw) {
  if (raw is! List || raw.isEmpty) {
    throw const FormatException('Vecteur d’embedding vide ou invalide.');
  }
  final out = Float32List(raw.length);
  for (var i = 0; i < raw.length; i++) {
    final v = raw[i];
    if (v is! num) {
      throw const FormatException(
        'Composante numérique invalide dans un vecteur d’embedding.',
      );
    }
    out[i] = v.toDouble();
  }
  return out;
}

String _truncate(String input, int maxChars) {
  final trimmed = input.trim();
  if (trimmed.length <= maxChars) return trimmed;
  return '${trimmed.substring(0, maxChars)}…';
}
