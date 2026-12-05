/// Client REST haute performance pour l'API OpenAI Chat Completions
/// (`v1/chat/completions`) et ses serveurs compatibles (`llama.cpp`, Ollama,
/// LM Studio, vLLM, OpenRouter, Groq, etc.) ([OpenAiRestClient]).
///
/// Fournit une connexion Keep-Alive réutilisable, le streaming SSE incrémental
/// compatible avec [GeminiStreamEvent], le support natif `tools`/`tool_calls`,
/// la séparation silencieuse de `reasoning_content` (Qwen3, DeepSeek-R1,
/// `llama.cpp`), la découverte de modèles (`GET /models`), les replis
/// automatiques de compatibilité HTTP 400 et le fonctionnement sans clé API
/// sur les serveurs locaux.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, immutable, listEquals;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'call_openai.dart'
    show resolveOpenAiApiKey, resolveOpenAiFallbackApiKey;
import 'gemini_rest_client.dart';
import 'vibe_app_tools.dart';
import 'vibe_chat_attachment.dart';

/// Alias sémantique du transport HTTP injectable utilisé par [OpenAiRestClient].
typedef OpenAiHttpTransport = GeminiHttpTransport;

/// Implémentation `dart:io` Keep-Alive du transport HTTP pour [OpenAiRestClient].
typedef DartIoOpenAiHttpTransport = DartIoGeminiHttpTransport;

/// Résultat immuable du test de connexion et de découverte des modèles d'un
/// endpoint OpenAI ou compatible (`llama.cpp`, Ollama, LM Studio, vLLM…).
@immutable
class OpenAiConnectionStatus {
  /// Crée un résultat de diagnostic de connexion OpenAI / compatible.
  OpenAiConnectionStatus({
    required this.isAvailable,
    required this.baseUrl,
    List<String> models = const <String>[],
    this.latencyMs = 0,
    this.errorMessage = '',
  }) : models = List<String>.unmodifiable(models);

  /// Indique si le serveur a répondu favorablement à `/models`.
  final bool isAvailable;

  /// URL de base normalisée interrogée (ex. `http://127.0.0.1:8080/v1`).
  final String baseUrl;

  /// Identifiants de modèles découverts via `GET /models`.
  final List<String> models;

  /// Latence aller-retour mesurée en millisecondes.
  final int latencyMs;

  /// Message d'erreur lisible en cas d'échec.
  final String errorMessage;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OpenAiConnectionStatus &&
          other.isAvailable == isAvailable &&
          other.baseUrl == baseUrl &&
          listEquals(other.models, models) &&
          other.latencyMs == latencyMs &&
          other.errorMessage == errorMessage;

  @override
  int get hashCode => Object.hash(
    isAvailable,
    baseUrl,
    Object.hashAll(models),
    latencyMs,
    errorMessage,
  );
}

Future<T> _raceWithCancellation<T>(
  Future<T> future,
  VibeCancellationToken? cancellationToken,
) {
  if (cancellationToken == null) return future;
  cancellationToken.throwIfCancelled();
  final completer = Completer<T>();
  final removeListener = cancellationToken.addListener(() {
    if (!completer.isCompleted) {
      completer.completeError(const VibeCancelledException());
    }
  });
  future.then(
    (value) {
      removeListener();
      if (!completer.isCompleted) {
        completer.complete(value);
      }
    },
    onError: (Object error, StackTrace stackTrace) {
      removeListener();
      if (!completer.isCompleted) {
        completer.completeError(
          cancellationToken.isCancelled
              ? const VibeCancelledException()
              : error,
          stackTrace,
        );
      }
    },
  );
  return completer.future;
}

class _InProgressOpenAiToolCall {
  _InProgressOpenAiToolCall({required this.index});

  final int index;
  String id = '';
  final StringBuffer nameBuffer = StringBuffer();
  final StringBuffer argumentsBuffer = StringBuffer();
}

/// Client REST OpenAI Chat Completions (`v1/chat/completions`) compatible avec
/// OpenAI officiel et ses dérivés (`llama.cpp`, Ollama, LM Studio, vLLM,
/// OpenRouter, Groq, Mistral…).
class OpenAiRestClient {
  /// Crée une instance configurable de [OpenAiRestClient] (injectable pour les tests).
  OpenAiRestClient({
    OpenAiHttpTransport? transport,
    this.baseUrlOverride,
    this.modelOverride,
    this.maxTokens,
    Future<String> Function()? apiKeyResolver,
    Future<String> Function()? fallbackApiKeyResolver,
  }) : _transport = transport ?? DartIoOpenAiHttpTransport(),
       _apiKeyResolver = apiKeyResolver ?? resolveOpenAiApiKey,
       _fallbackApiKeyResolver =
           fallbackApiKeyResolver ?? resolveOpenAiFallbackApiKey;

  /// Instance singleton partagée par défaut dans l'application.
  static final OpenAiRestClient instance = OpenAiRestClient();

  /// URL de base officielle de l'API OpenAI.
  static const String defaultBaseUrl = 'https://api.openai.com/v1';

  /// URL de base locale par défaut d'un serveur `llama.cpp` (`llama-server`).
  static const String defaultLlamaCppBaseUrl = 'http://127.0.0.1:8080/v1';

  /// URL de base locale par défaut d'Ollama en mode compatible OpenAI.
  static const String defaultOllamaBaseUrl = 'http://127.0.0.1:11434/v1';

  /// URL de base locale par défaut de LM Studio.
  static const String defaultLmStudioBaseUrl = 'http://127.0.0.1:1234/v1';

  /// Nom de modèle de secours envoyé aux serveurs locaux mono-modèle (`llama.cpp`)
  /// lorsqu'aucun modèle explicite n'est configuré ni découvert via `/models`.
  static const String defaultLocalFallbackModel = 'local-model';

  static String? _configuredBaseUrl;
  static String? _configuredModel;

  /// URL de base actuellement configurée globalement (vide ou `null` = défaut).
  static String? get configuredBaseUrl => _configuredBaseUrl;

  /// Définit globalement l'URL de base OpenAI / compatible (ex. `http://127.0.0.1:8080/v1`).
  static void setConfiguredBaseUrl(String? rawUrl) {
    final trimmed = rawUrl?.trim();
    _configuredBaseUrl = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Modèle actuellement configuré globalement (vide ou `null` = sélection auto).
  static String? get configuredModel => _configuredModel;

  /// Définit globalement l'identifiant de modèle OpenAI / compatible à utiliser.
  static void setConfiguredModel(String? rawModel) {
    final trimmed = rawModel?.trim();
    _configuredModel = (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Normalise une URL d'endpoint OpenAI / compatible vers sa racine `.../v1`
  /// sans slash final.
  ///
  /// Exemples :
  /// - `""` → `https://api.openai.com/v1`
  /// - `http://127.0.0.1:8080` → `http://127.0.0.1:8080/v1`
  /// - `http://127.0.0.1:8080/v1/` → `http://127.0.0.1:8080/v1`
  /// - `http://127.0.0.1:8080/v1/chat/completions` → `http://127.0.0.1:8080/v1`
  /// - `https://openrouter.ai/api/v1` → `https://openrouter.ai/api/v1`
  static String normalizeBaseUrl(String? raw) {
    var trimmed = (raw ?? '').trim();
    if (trimmed.isEmpty) return defaultBaseUrl;
    if (!trimmed.contains('://')) {
      final isLocal =
          trimmed.startsWith('localhost') ||
          trimmed.startsWith('127.') ||
          trimmed.startsWith('0.0.0.0') ||
          trimmed.startsWith('192.168.') ||
          trimmed.startsWith('10.') ||
          trimmed.startsWith('[::1]');
      trimmed = '${isLocal ? 'http' : 'https'}://$trimmed';
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    if (trimmed.endsWith('/chat/completions')) {
      trimmed = trimmed.substring(
        0,
        trimmed.length - '/chat/completions'.length,
      );
    } else if (trimmed.endsWith('/models')) {
      trimmed = trimmed.substring(0, trimmed.length - '/models'.length);
    }
    while (trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    final parsed = Uri.tryParse(trimmed);
    if (parsed != null && (parsed.path.isEmpty || parsed.path == '/')) {
      return '$trimmed/v1';
    }
    return trimmed;
  }

  /// Indique si [baseUrl] cible l'API officielle OpenAI (`api.openai.com`).
  static bool isOfficialOpenAiEndpoint(String baseUrl) {
    final uri = Uri.tryParse(normalizeBaseUrl(baseUrl));
    if (uri == null) return true;
    return uri.host.toLowerCase() == 'api.openai.com';
  }

  /// URL de base fixe optionnelle propre à cette instance.
  final String? baseUrlOverride;

  /// Modèle fixe optionnel propre à cette instance.
  final String? modelOverride;

  /// Plafond optionnel `max_tokens` / `max_completion_tokens` (omis par défaut
  /// pour éviter de dépasser `n_ctx` sur les serveurs `llama.cpp` locaux).
  final int? maxTokens;

  final OpenAiHttpTransport _transport;
  final Future<String> Function() _apiKeyResolver;
  final Future<String> Function() _fallbackApiKeyResolver;

  final Set<String> _unavailableModels = <String>{};
  final Set<String> _unsupportedTemperatureModels = <String>{};
  final Set<String> _unsupportedReasoningEffortModels = <String>{};
  final Set<String> _failedApiKeys = <String>{};
  final Set<String> _streamOptionsUnsupportedEndpoints = <String>{};
  final Set<String> _responseFormatUnsupportedEndpoints = <String>{};
  final Set<String> _nativeToolsUnsupportedEndpoints = <String>{};
  final Map<String, String> _discoveredModelByBaseUrl = <String, String>{};

  /// Indique si [apiKey] a été marquée comme défaillante durant cette session.
  bool isApiKeyMarkedFailed(String apiKey) {
    final trimmed = apiKey.trim();
    return trimmed.isNotEmpty && _failedApiKeys.contains(trimmed);
  }

  /// Efface la mémorisation d'échec pour [apiKey].
  void clearFailedApiKey(String apiKey) {
    final trimmed = apiKey.trim();
    if (trimmed.isNotEmpty) {
      _failedApiKeys.remove(trimmed);
    }
  }

  /// Efface toutes les clés API marquées comme défaillantes durant la session.
  void clearFailedApiKeys() {
    _failedApiKeys.clear();
  }

  /// Vide les mémorisations de repli et modèles découverts en mémoire.
  void clearCaches() {
    _unavailableModels.clear();
    _unsupportedTemperatureModels.clear();
    _unsupportedReasoningEffortModels.clear();
    _failedApiKeys.clear();
    _streamOptionsUnsupportedEndpoints.clear();
    _responseFormatUnsupportedEndpoints.clear();
    _nativeToolsUnsupportedEndpoints.clear();
    _discoveredModelByBaseUrl.clear();
  }

  /// Ferme le transport HTTP sous-jacent et réinitialise l'état en mémoire.
  void close({bool force = false}) {
    clearCaches();
    _transport.close(force: force);
  }

  /// Résout l'URL de base effective (override instance > config globale > env > défaut).
  String resolveBaseUrl({String? baseUrlOverride}) {
    final direct = baseUrlOverride?.trim();
    if (direct != null && direct.isNotEmpty) {
      return normalizeBaseUrl(direct);
    }
    final instanceOverride = this.baseUrlOverride?.trim();
    if (instanceOverride != null && instanceOverride.isNotEmpty) {
      return normalizeBaseUrl(instanceOverride);
    }
    final configured = _configuredBaseUrl?.trim();
    if (configured != null && configured.isNotEmpty) {
      return normalizeBaseUrl(configured);
    }
    if (dotenv.isInitialized) {
      final envBase = dotenv.env['OPENAI_BASE_URL']?.trim();
      if (envBase != null && envBase.isNotEmpty) {
        return normalizeBaseUrl(envBase);
      }
    }
    return defaultBaseUrl;
  }

  Uri _chatCompletionsUri(String baseUrl) =>
      Uri.parse('${normalizeBaseUrl(baseUrl)}/chat/completions');

  Uri _modelsUri(String baseUrl) =>
      Uri.parse('${normalizeBaseUrl(baseUrl)}/models');

  /// Retourne la liste ordonnée des modèles candidats pour [speedMode] et [baseUrl].
  List<String> resolveModelCandidates(
    VibeAiSpeedMode speedMode, {
    String? baseUrl,
    String? modelOverride,
  }) {
    final effectiveBaseUrl = normalizeBaseUrl(baseUrl ?? resolveBaseUrl());
    final candidates = <String>[];

    void addCandidate(String? raw) {
      if (raw == null) return;
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && !candidates.contains(trimmed)) {
        candidates.add(trimmed);
      }
    }

    addCandidate(modelOverride);
    addCandidate(this.modelOverride);
    addCandidate(_configuredModel);

    final isOfficial = isOfficialOpenAiEndpoint(effectiveBaseUrl);

    if (candidates.isEmpty && dotenv.isInitialized) {
      final envModel = dotenv.env['OPENAI_MODEL']?.trim();
      final envBase = dotenv.env['OPENAI_BASE_URL']?.trim() ?? '';
      final envTargetsThisEndpoint =
          isOfficial ||
          (envBase.isNotEmpty &&
              normalizeBaseUrl(envBase) == effectiveBaseUrl);
      if (envTargetsThisEndpoint) {
        addCandidate(envModel);
      }
    }

    if (candidates.isEmpty) {
      if (isOfficial) {
        switch (speedMode) {
          case VibeAiSpeedMode.ultraFast:
            addCandidate('gpt-4.1-mini');
            addCandidate('gpt-4o-mini');
          case VibeAiSpeedMode.fast:
            addCandidate('gpt-4.1');
            addCandidate('gpt-4o');
          case VibeAiSpeedMode.reasoning:
            addCandidate('o4-mini');
            addCandidate('gpt-4.1');
            addCandidate('gpt-4o');
        }
      } else {
        addCandidate(_discoveredModelByBaseUrl[effectiveBaseUrl]);
        addCandidate(defaultLocalFallbackModel);
      }
    }

    final available = candidates
        .where((m) => !_unavailableModels.contains('$effectiveBaseUrl::$m'))
        .toList();
    return available.isNotEmpty ? available : <String>[candidates.last];
  }

  /// Retourne le modèle actif pour [speedMode].
  String resolveModel(
    VibeAiSpeedMode speedMode, {
    String? baseUrl,
    String? modelOverride,
  }) => resolveModelCandidates(
    speedMode,
    baseUrl: baseUrl,
    modelOverride: modelOverride,
  ).first;

  /// Indique si la réponse HTTP correspond à une clé API invalide, refusée ou
  /// dont le quota est dépassé.
  static bool isApiKeyFailureResponse(int statusCode, String errorBody) {
    if (statusCode == 401 || statusCode == 403 || statusCode == 429) {
      return true;
    }
    if (statusCode == 400) {
      final lower = errorBody.toLowerCase();
      return lower.contains('invalid_api_key') ||
          lower.contains('incorrect api key') ||
          lower.contains('authentication');
    }
    return false;
  }

  static bool _isReasoningOnlyModel(String model) {
    final normalized = model.trim().toLowerCase();
    return RegExp(r'^o[134](-|$)').hasMatch(normalized) ||
        normalized.startsWith('gpt-5');
  }

  Future<({String key, bool isFallback})> _resolveEffectiveApiKey({
    required String baseUrl,
    String? explicitApiKey,
  }) async {
    if (explicitApiKey != null) {
      return (key: explicitApiKey.trim(), isFallback: false);
    }
    final isOfficial = isOfficialOpenAiEndpoint(baseUrl);
    if (!isOfficial) {
      final stored = (await _fallbackApiKeyResolver()).trim();
      if (stored.isNotEmpty && !_failedApiKeys.contains(stored)) {
        return (key: stored, isFallback: true);
      }
      if (dotenv.isInitialized) {
        final envBase = dotenv.env['OPENAI_BASE_URL']?.trim() ?? '';
        if (envBase.isNotEmpty && normalizeBaseUrl(envBase) == baseUrl) {
          final envKey = (await _apiKeyResolver()).trim();
          if (envKey.isNotEmpty) {
            return (key: envKey, isFallback: false);
          }
        }
      }
      return (key: stored, isFallback: stored.isNotEmpty);
    }

    final primary = (await _apiKeyResolver()).trim();
    if (primary.isEmpty) {
      final fallback = (await _fallbackApiKeyResolver()).trim();
      if (fallback.isNotEmpty) {
        return (key: fallback, isFallback: true);
      }
      return (key: '', isFallback: false);
    }
    if (_failedApiKeys.contains(primary)) {
      final fallback = (await _fallbackApiKeyResolver()).trim();
      if (fallback.isNotEmpty &&
          fallback != primary &&
          !_failedApiKeys.contains(fallback)) {
        return (key: fallback, isFallback: true);
      }
    }
    return (key: primary, isFallback: false);
  }

  Future<String?> _resolveFallbackAfterFailure(
    String failedKey, {
    required String baseUrl,
  }) async {
    final trimmedFailed = failedKey.trim();
    if (trimmedFailed.isNotEmpty) {
      _failedApiKeys.add(trimmedFailed);
    }
    if (!isOfficialOpenAiEndpoint(baseUrl)) {
      return null;
    }
    final fallback = (await _fallbackApiKeyResolver()).trim();
    if (fallback.isEmpty ||
        fallback == trimmedFailed ||
        _failedApiKeys.contains(fallback)) {
      return null;
    }
    return fallback;
  }

  /// Interroge `GET {baseUrl}/models` pour vérifier l'accessibilité du serveur
  /// et récupérer la liste des modèles exposés (OpenAI, `llama.cpp`, Ollama, LM Studio…).
  Future<OpenAiConnectionStatus> testConnection({
    String? baseUrlOverride,
    String? apiKey,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final baseUrl = resolveBaseUrl(baseUrlOverride: baseUrlOverride);
    final sw = Stopwatch()..start();
    try {
      final keyInfo = await _resolveEffectiveApiKey(
        baseUrl: baseUrl,
        explicitApiKey: apiKey,
      );
      if (isOfficialOpenAiEndpoint(baseUrl) && keyInfo.key.isEmpty) {
        sw.stop();
        return OpenAiConnectionStatus(
          isAvailable: false,
          baseUrl: baseUrl,
          latencyMs: sw.elapsedMilliseconds,
          errorMessage: 'Clé OPENAI_API_KEY manquante pour api.openai.com.',
        );
      }

      final response = await _transport.getJson(
        _modelsUri(baseUrl),
        headers: _jsonHeaders(keyInfo.key),
        timeout: timeout,
      );
      sw.stop();
      if (!response.isSuccess) {
        final msg =
            _extractApiErrorMessage(response.body) ??
            'HTTP ${response.statusCode}';
        return OpenAiConnectionStatus(
          isAvailable: false,
          baseUrl: baseUrl,
          latencyMs: sw.elapsedMilliseconds,
          errorMessage: msg,
        );
      }

      final models = parseModelIdsFromResponseBody(response.body);
      if (models.isNotEmpty && !isOfficialOpenAiEndpoint(baseUrl)) {
        _discoveredModelByBaseUrl[baseUrl] = models.first;
      }
      return OpenAiConnectionStatus(
        isAvailable: true,
        baseUrl: baseUrl,
        models: models,
        latencyMs: sw.elapsedMilliseconds,
      );
    } catch (error) {
      sw.stop();
      return OpenAiConnectionStatus(
        isAvailable: false,
        baseUrl: baseUrl,
        latencyMs: sw.elapsedMilliseconds,
        errorMessage: '$error',
      );
    }
  }

  /// Extrait la liste des identifiants de modèles d'une réponse JSON `/models`
  /// (format standard OpenAI `{"data": [{"id": ...}]}` et variante `llama.cpp`
  /// `{"models": [{"name": ...}]}`).
  static List<String> parseModelIdsFromResponseBody(String body) {
    if (body.trim().isEmpty) return const <String>[];
    try {
      final decoded = jsonDecode(body);
      final ids = <String>[];
      void collect(Object? list) {
        if (list is! List) return;
        for (final item in list) {
          if (item is Map) {
            final id = (item['id'] ?? item['model'] ?? item['name'])
                ?.toString()
                .trim();
            if (id != null && id.isNotEmpty && !ids.contains(id)) {
              ids.add(id);
            }
          } else if (item is String && item.trim().isNotEmpty) {
            final id = item.trim();
            if (!ids.contains(id)) ids.add(id);
          }
        }
      }

      if (decoded is Map) {
        collect(decoded['data']);
        collect(decoded['models']);
      } else if (decoded is List) {
        collect(decoded);
      }
      return List<String>.unmodifiable(ids);
    } catch (_) {
      return const <String>[];
    }
  }

  /// Préchauffe silencieusement la connexion Keep-Alive vers l'endpoint actif.
  Future<void> warmUp({
    String? apiKey,
    String? baseUrlOverride,
    String? systemInstruction,
    String? staticGuide,
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {
    try {
      final baseUrl = resolveBaseUrl(baseUrlOverride: baseUrlOverride);
      final keyInfo = await _resolveEffectiveApiKey(
        baseUrl: baseUrl,
        explicitApiKey: apiKey,
      );
      if (isOfficialOpenAiEndpoint(baseUrl) && keyInfo.key.isEmpty) {
        debugPrint(
          '[Vibe IA][OpenAI REST] warmUp ignoré : clé OPENAI_API_KEY absente.',
        );
        return;
      }
      await _transport.warmUp(_chatCompletionsUri(baseUrl));
    } catch (error) {
      debugPrint('[Vibe IA][OpenAI REST] warmUp ignoré après erreur : $error');
    }
  }

  /// Diffuse en flux SSE ([GeminiStreamEvent]) la génération OpenAI / compatible
  /// pour [prompt].
  Stream<GeminiStreamEvent> streamGenerate(
    String prompt, {
    String? apiKey,
    String? baseUrlOverride,
    String? modelOverride,
    String? systemInstruction,
    String? staticGuide,
    List<VibeChatAttachment> attachments = const [],
    List<VibeChatAttachment> cachedAttachments = const [],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<Map<String, Object?>>? conversationContents,
    bool enforceJsonResponse = true,
    VibeCancellationToken? cancellationToken,
  }) {
    late final StreamController<GeminiStreamEvent> controller;
    StreamSubscription<String>? activeLineSub;
    void Function()? removeCancelListener;
    var consumerCancelled = false;

    void abortWithCancellation() {
      if (controller.isClosed) return;
      final sub = activeLineSub;
      activeLineSub = null;
      if (sub != null) {
        unawaited(sub.cancel());
      }
      if (!consumerCancelled) {
        controller.addError(const VibeCancelledException());
      }
      unawaited(controller.close());
    }

    Future<void> drive() async {
      try {
        cancellationToken?.throwIfCancelled();
        final baseUrl = resolveBaseUrl(baseUrlOverride: baseUrlOverride);
        final isOfficial = isOfficialOpenAiEndpoint(baseUrl);
        final keyInfo = await _raceWithCancellation(
          _resolveEffectiveApiKey(
            baseUrl: baseUrl,
            explicitApiKey: apiKey,
          ),
          cancellationToken,
        );
        var resolvedKey = keyInfo.key;
        var usingFallbackKey = keyInfo.isFallback;
        cancellationToken?.throwIfCancelled();
        if (isOfficial && resolvedKey.isEmpty) {
          throw Exception('OPENAI_API_KEY is not defined');
        }

        // Sur un serveur local/custom sans modèle configuré, tente une découverte
        // rapide via `/models` une seule fois afin d'utiliser l'ID exact exposé.
        final hasExplicitModel =
            (modelOverride?.trim().isNotEmpty ?? false) ||
            (this.modelOverride?.trim().isNotEmpty ?? false) ||
            (_configuredModel?.trim().isNotEmpty ?? false);
        if (!isOfficial &&
            !hasExplicitModel &&
            !_discoveredModelByBaseUrl.containsKey(baseUrl)) {
          try {
            final probe = await _raceWithCancellation(
              _transport.getJson(
                _modelsUri(baseUrl),
                headers: _jsonHeaders(resolvedKey),
                timeout: const Duration(seconds: 3),
              ),
              cancellationToken,
            );
            if (probe.isSuccess) {
              final detected = parseModelIdsFromResponseBody(probe.body);
              if (detected.isNotEmpty) {
                _discoveredModelByBaseUrl[baseUrl] = detected.first;
              }
            }
          } catch (_) {
            // Repli silencieux sur `defaultLocalFallbackModel`.
          }
        }
        cancellationToken?.throwIfCancelled();

        var model = resolveModel(
          speedMode,
          baseUrl: baseUrl,
          modelOverride: modelOverride,
        );
        final triedModels = <String>{model};
        final totalStopwatch = Stopwatch()..start();
        final endpointUri = _chatCompletionsUri(baseUrl);

        final allAttachments = <VibeChatAttachment>[
          ...attachments,
          ...cachedAttachments,
        ];
        final conversationMessages =
            conversationContents != null && conversationContents.isNotEmpty
            ? convertGeminiContentsToOpenAiMessages(conversationContents)
            : <Map<String, Object?>>[
                <String, Object?>{
                  'role': 'user',
                  'content': buildUserContent(prompt, allAttachments),
                },
              ];

        var retriedWithoutStreamOptions = false;
        var retriedWithoutResponseFormat = false;
        var retriedWithoutTemperature = false;
        var retriedWithoutReasoningEffort = false;
        var retriedWithoutTools = false;
        late GeminiHttpStreamResponse streamResponse;

        while (true) {
          cancellationToken?.throwIfCancelled();
          if (consumerCancelled || controller.isClosed) return;

          final includeTools =
              tools.isNotEmpty &&
              !retriedWithoutTools &&
              !_nativeToolsUnsupportedEndpoints.contains(baseUrl);
          final includeStreamOptions =
              !retriedWithoutStreamOptions &&
              !_streamOptionsUnsupportedEndpoints.contains(baseUrl);
          final includeResponseFormat =
              enforceJsonResponse &&
              !includeTools &&
              !retriedWithoutResponseFormat &&
              !_responseFormatUnsupportedEndpoints.contains(baseUrl);
          final modelKey = '$baseUrl::$model';
          final isReasoningModel = _isReasoningOnlyModel(model);
          final includeTemperature =
              !isReasoningModel &&
              !retriedWithoutTemperature &&
              !_unsupportedTemperatureModels.contains(modelKey);
          final includeReasoningEffort =
              speedMode == VibeAiSpeedMode.reasoning &&
              isReasoningModel &&
              !retriedWithoutReasoningEffort &&
              !_unsupportedReasoningEffortModels.contains(modelKey);

          final requestBody = _buildChatCompletionsRequestBody(
            model: model,
            conversationMessages: conversationMessages,
            systemInstruction: systemInstruction,
            staticGuide: staticGuide,
            tools: includeTools ? tools : const <VibeToolDeclaration>[],
            enforceJsonDirective: enforceJsonResponse && !includeTools,
            includeStreamOptions: includeStreamOptions,
            includeResponseFormat: includeResponseFormat,
            includeTemperature: includeTemperature,
            includeReasoningEffort: includeReasoningEffort,
            useMaxCompletionTokens: isReasoningModel,
          );

          streamResponse = await _transport.postSseStreamCancellable(
            endpointUri,
            headers: _sseHeaders(resolvedKey),
            body: requestBody,
            cancellationToken: cancellationToken,
          );
          cancellationToken?.throwIfCancelled();
          if (consumerCancelled || controller.isClosed) return;

          if (streamResponse.isSuccess) {
            break;
          }

          final errorBody = await _raceWithCancellation(
            streamResponse.readBodyAsString(),
            cancellationToken,
          );
          cancellationToken?.throwIfCancelled();
          final status = streamResponse.statusCode;

          if (apiKey == null &&
              !usingFallbackKey &&
              isApiKeyFailureResponse(status, errorBody)) {
            final fallback = await _raceWithCancellation(
              _resolveFallbackAfterFailure(resolvedKey, baseUrl: baseUrl),
              cancellationToken,
            );
            cancellationToken?.throwIfCancelled();
            if (fallback != null) {
              debugPrint(
                '[Vibe IA][OpenAI REST] Clé API en échec (HTTP $status), '
                'bascule automatique sur la clé de repli.',
              );
              resolvedKey = fallback;
              usingFallbackKey = true;
              continue;
            }
          }

          if ((status == 404 || status == 400) &&
              _isModelNotFoundError(errorBody)) {
            _unavailableModels.add(modelKey);
            final nextModel = resolveModelCandidates(
              speedMode,
              baseUrl: baseUrl,
              modelOverride: modelOverride,
            ).where((m) => !triedModels.contains(m)).firstOrNull;
            if (nextModel != null) {
              debugPrint(
                '[Vibe IA][OpenAI REST] Modèle $model indisponible (HTTP $status), '
                'bascule vers $nextModel.',
              );
              model = nextModel;
              triedModels.add(model);
              retriedWithoutTemperature = false;
              retriedWithoutReasoningEffort = false;
              continue;
            }
          }

          if (status == 400 || status == 422) {
            if (includeStreamOptions &&
                !retriedWithoutStreamOptions &&
                _mentionsStreamOptionsError(errorBody)) {
              _streamOptionsUnsupportedEndpoints.add(baseUrl);
              retriedWithoutStreamOptions = true;
              continue;
            }
            if (includeResponseFormat &&
                !retriedWithoutResponseFormat &&
                _mentionsResponseFormatError(errorBody)) {
              _responseFormatUnsupportedEndpoints.add(baseUrl);
              retriedWithoutResponseFormat = true;
              continue;
            }
            if (includeTemperature &&
                !retriedWithoutTemperature &&
                _mentionsTemperatureError(errorBody)) {
              _unsupportedTemperatureModels.add(modelKey);
              retriedWithoutTemperature = true;
              continue;
            }
            if (includeReasoningEffort &&
                !retriedWithoutReasoningEffort &&
                _mentionsReasoningEffortError(errorBody)) {
              _unsupportedReasoningEffortModels.add(modelKey);
              retriedWithoutReasoningEffort = true;
              continue;
            }
            if (includeTools &&
                !retriedWithoutTools &&
                _mentionsToolsUnsupportedError(errorBody)) {
              _nativeToolsUnsupportedEndpoints.add(baseUrl);
              retriedWithoutTools = true;
              continue;
            }
          }

          totalStopwatch.stop();
          throw GeminiApiException(
            statusCode: status,
            message: _extractApiErrorMessage(errorBody) ?? 'HTTP $status',
            responseBody: errorBody,
          );
        }

        final accumulatedBuffer = StringBuffer();
        final accumulatedCalls = <VibeToolCall>[];
        final accumulatedModelParts = <Map<String, Object?>>[];
        final inProgressToolCalls = <int, _InProgressOpenAiToolCall>{};
        final nonSseFallbackBuffer = StringBuffer();
        var sawSseDataLine = false;
        var usedCache = false;
        int? ttftMs;
        var resolvedModel = model;
        var inputTokens = 0;
        var cachedInputTokens = 0;
        var outputTokens = 0;
        var thinkingTokens = 0;
        var hasUsageData = false;

        void emitTextDelta(String text) {
          if (text.isEmpty) return;
          accumulatedBuffer.write(text);
          ttftMs ??= totalStopwatch.elapsedMilliseconds;
          controller.add(
            GeminiStreamEvent(
              deltaText: text,
              accumulatedText: accumulatedBuffer.toString(),
              isDone: false,
              usedContextCache: usedCache,
              functionCalls: List<VibeToolCall>.unmodifiable(accumulatedCalls),
              rawModelParts: List<Map<String, Object?>>.unmodifiable(
                accumulatedModelParts,
              ),
              liveUsage: hasUsageData
                  ? AiUsageMetrics(
                      model: resolvedModel,
                      inputTokens: inputTokens,
                      cachedInputTokens: cachedInputTokens,
                      outputTokens: outputTokens,
                      thinkingTokens: thinkingTokens,
                      durationMs: totalStopwatch.elapsedMilliseconds,
                      ttftMs: ttftMs,
                    )
                  : null,
            ),
          );
        }

        void consumeUsageAndTimings(Map<String, dynamic> decoded) {
          final rawModel = decoded['model']?.toString().trim() ?? '';
          if (rawModel.isNotEmpty) {
            resolvedModel = rawModel;
          }

          final usage = decoded['usage'];
          if (usage is Map) {
            hasUsageData = true;
            final promptTokens = (usage['prompt_tokens'] as num?)?.toInt();
            final completionTokens = (usage['completion_tokens'] as num?)
                ?.toInt();

            final promptDetails = usage['prompt_tokens_details'];
            if (promptDetails is Map) {
              final cached = (promptDetails['cached_tokens'] as num?)?.toInt();
              if (cached != null && cached > 0) {
                cachedInputTokens = cached;
                usedCache = true;
              }
            }
            if (promptTokens != null && promptTokens >= 0) {
              inputTokens = (promptTokens - cachedInputTokens).clamp(
                0,
                promptTokens,
              );
            }

            final completionDetails = usage['completion_tokens_details'];
            if (completionDetails is Map) {
              final reasoning = (completionDetails['reasoning_tokens'] as num?)
                  ?.toInt();
              if (reasoning != null && reasoning >= 0) {
                thinkingTokens = reasoning;
              }
            }
            if (completionTokens != null && completionTokens >= 0) {
              outputTokens = (completionTokens - thinkingTokens).clamp(
                0,
                completionTokens,
              );
            }
          }

          // Fallback métriques spécifique `llama.cpp` (`timings`).
          final timings = decoded['timings'];
          if (!hasUsageData && timings is Map) {
            final promptN = (timings['prompt_n'] as num?)?.toInt() ?? 0;
            final cacheN = (timings['cache_n'] as num?)?.toInt() ?? 0;
            final predictedN = (timings['predicted_n'] as num?)?.toInt() ?? 0;
            if (promptN > 0 || cacheN > 0 || predictedN > 0) {
              hasUsageData = true;
              inputTokens = promptN;
              cachedInputTokens = cacheN;
              if (cacheN > 0) usedCache = true;
              outputTokens = predictedN;
            }
          }
        }

        void consumeToolCallDelta(Object? rawToolCalls) {
          if (rawToolCalls is! List) return;
          for (var i = 0; i < rawToolCalls.length; i++) {
            final item = rawToolCalls[i];
            if (item is! Map) continue;
            final idx = (item['index'] as num?)?.toInt() ?? i;
            final pending =
                inProgressToolCalls[idx] ??= _InProgressOpenAiToolCall(
                  index: idx,
                );
            final id = item['id']?.toString().trim() ?? '';
            if (id.isNotEmpty) {
              pending.id = id;
            }
            final fn = item['function'];
            if (fn is Map) {
              final namePart = fn['name']?.toString() ?? '';
              if (namePart.isNotEmpty) {
                pending.nameBuffer.write(namePart);
              }
              final argsPart = fn['arguments']?.toString() ?? '';
              if (argsPart.isNotEmpty) {
                pending.argumentsBuffer.write(argsPart);
              }
            }
          }
        }

        void consumeChunkMap(Map<String, dynamic> decoded) {
          consumeUsageAndTimings(decoded);
          final choices = decoded['choices'];
          if (choices is! List || choices.isEmpty) return;
          final first = choices.first;
          if (first is! Map) return;

          final delta = first['delta'];
          if (delta is Map) {
            final content = delta['content'];
            if (content is String && content.isNotEmpty) {
              emitTextDelta(content);
            }
            // Note : `reasoning_content` / `reasoning` (Qwen3, DeepSeek-R1,
            // llama.cpp --reasoning-format) est volontairement ignoré afin de
            // ne pas corrompre le flux JSON structuré de `accumulatedText`.
            consumeToolCallDelta(delta['tool_calls']);
            return;
          }

          // Repli non-streaming (serveur ayant renvoyé `choices[0].message`).
          final message = first['message'];
          if (message is Map) {
            final content = message['content'];
            if (content is String && content.isNotEmpty) {
              emitTextDelta(content);
            }
            consumeToolCallDelta(message['tool_calls']);
          }
        }

        final lineStream = utf8.decoder
            .bind(streamResponse.byteStream)
            .transform(const LineSplitter());
        final lineDone = Completer<void>();

        activeLineSub = lineStream.listen(
          (rawLine) {
            if (cancellationToken?.isCancelled == true ||
                consumerCancelled ||
                controller.isClosed) {
              return;
            }
            final line = rawLine.trim();
            if (line.isEmpty ||
                line.startsWith(':') ||
                line.startsWith('event:')) {
              return;
            }
            if (!line.startsWith('data:')) {
              if (!sawSseDataLine) {
                nonSseFallbackBuffer.writeln(rawLine);
              }
              return;
            }
            sawSseDataLine = true;
            final payload = line.substring(5).trim();
            if (payload.isEmpty || payload == '[DONE]') {
              return;
            }

            final Object? decoded;
            try {
              decoded = jsonDecode(payload);
            } on FormatException {
              return;
            }
            if (decoded is! Map<String, dynamic>) {
              return;
            }

            if (decoded['error'] case final Object err) {
              final msg = err is Map
                  ? (err['message']?.toString() ?? 'Erreur SSE OpenAI')
                  : '$err';
              if (!lineDone.isCompleted) {
                lineDone.completeError(
                  GeminiApiException(
                    statusCode: 500,
                    message: msg,
                    responseBody: payload,
                  ),
                );
              }
              return;
            }

            consumeChunkMap(decoded);
          },
          onError: (Object error, StackTrace stackTrace) {
            if (!lineDone.isCompleted) {
              lineDone.completeError(
                cancellationToken?.isCancelled == true
                    ? const VibeCancelledException()
                    : error,
                stackTrace,
              );
            }
          },
          onDone: () {
            if (!lineDone.isCompleted) {
              lineDone.complete();
            }
          },
          cancelOnError: true,
        );

        await _raceWithCancellation(lineDone.future, cancellationToken);
        activeLineSub = null;
        cancellationToken?.throwIfCancelled();
        if (consumerCancelled || controller.isClosed) return;

        // Repli si un serveur OpenAI-compatible a ignoré `stream: true` et
        // renvoyé un objet JSON unique.
        if (!sawSseDataLine && nonSseFallbackBuffer.isNotEmpty) {
          try {
            final decoded = jsonDecode(nonSseFallbackBuffer.toString().trim());
            if (decoded is Map<String, dynamic>) {
              if (decoded['error'] case final Object err) {
                final msg = err is Map
                    ? (err['message']?.toString() ?? 'Erreur OpenAI')
                    : '$err';
                throw GeminiApiException(
                  statusCode: 500,
                  message: msg,
                  responseBody: nonSseFallbackBuffer.toString(),
                );
              }
              consumeChunkMap(decoded);
            }
          } on FormatException {
            // Ignore si non JSON.
          }
        }

        // Finalise les `tool_calls` reçus en flux.
        final accumulatedText = accumulatedBuffer.toString();
        if (accumulatedText.isNotEmpty) {
          accumulatedModelParts.add(<String, Object?>{
            'type': 'text',
            'text': accumulatedText,
          });
        }
        final sortedToolIndices = inProgressToolCalls.keys.toList()..sort();
        for (final idx in sortedToolIndices) {
          final pending = inProgressToolCalls[idx]!;
          final toolName = pending.nameBuffer.toString().trim();
          if (toolName.isEmpty) continue;
          final callId = pending.id.isNotEmpty
              ? pending.id
              : 'call_openai_$idx';
          var args = <String, Object?>{};
          final rawArgs = pending.argumentsBuffer.toString().trim();
          if (rawArgs.isNotEmpty) {
            try {
              final parsed = jsonDecode(rawArgs);
              if (parsed is Map) {
                args = <String, Object?>{
                  for (final entry in parsed.entries)
                    '${entry.key}': entry.value,
                };
              }
            } on FormatException {
              // Conserve une map vide si le JSON d'arguments est incomplet.
            }
          }
          accumulatedCalls.add(
            VibeToolCall(id: callId, name: toolName, arguments: args),
          );
          accumulatedModelParts.add(<String, Object?>{
            'type': 'openai_tool_call',
            'id': callId,
            'name': toolName,
            'arguments': args,
          });
        }

        totalStopwatch.stop();
        debugPrint(
          '[Vibe IA][OpenAI REST] $resolvedModel @ $baseUrl (${speedMode.name}) terminé — '
          'TTFT: ${ttftMs ?? totalStopwatch.elapsedMilliseconds} ms, '
          'total: ${totalStopwatch.elapsedMilliseconds} ms, '
          'cache: ${usedCache ? "HIT" : "MISS"}'
          '${accumulatedCalls.isNotEmpty ? ", tools=${accumulatedCalls.length}" : ""}.',
        );

        final usageMetrics = hasUsageData
            ? AiUsageMetrics(
                model: resolvedModel,
                inputTokens: inputTokens,
                cachedInputTokens: cachedInputTokens,
                outputTokens: outputTokens,
                thinkingTokens: thinkingTokens,
                durationMs: totalStopwatch.elapsedMilliseconds,
                ttftMs: ttftMs,
              )
            : null;

        controller.add(
          GeminiStreamEvent(
            deltaText: '',
            accumulatedText: accumulatedText,
            isDone: true,
            usedContextCache: usedCache,
            functionCalls: List<VibeToolCall>.unmodifiable(accumulatedCalls),
            rawModelParts: List<Map<String, Object?>>.unmodifiable(
              accumulatedModelParts,
            ),
            usage: usageMetrics,
          ),
        );
        await controller.close();
      } on VibeCancelledException {
        abortWithCancellation();
      } catch (error, stackTrace) {
        if (cancellationToken?.isCancelled == true) {
          abortWithCancellation();
          return;
        }
        if (!consumerCancelled && !controller.isClosed) {
          controller.addError(error, stackTrace);
          await controller.close();
        }
      } finally {
        removeCancelListener?.call();
        removeCancelListener = null;
      }
    }

    controller = StreamController<GeminiStreamEvent>(
      onListen: () {
        if (cancellationToken?.isCancelled == true) {
          abortWithCancellation();
          return;
        }
        if (cancellationToken != null) {
          removeCancelListener = cancellationToken.addListener(
            abortWithCancellation,
          );
        }
        unawaited(drive());
      },
      onCancel: () async {
        consumerCancelled = true;
        removeCancelListener?.call();
        removeCancelListener = null;
        final sub = activeLineSub;
        activeLineSub = null;
        if (sub != null) {
          await sub.cancel();
        }
      },
    );

    return controller.stream;
  }

  /// Génère la réponse complète en consommant [streamGenerate].
  Future<String> generate(
    String prompt, {
    String? apiKey,
    String? baseUrlOverride,
    String? modelOverride,
    List<VibeChatAttachment> attachments = const [],
    String? systemInstruction,
    String? staticGuide,
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    VibeCancellationToken? cancellationToken,
  }) async {
    var result = '';
    await for (final event in streamGenerate(
      prompt,
      apiKey: apiKey,
      baseUrlOverride: baseUrlOverride,
      modelOverride: modelOverride,
      systemInstruction: systemInstruction,
      staticGuide: staticGuide,
      attachments: attachments,
      speedMode: speedMode,
      cancellationToken: cancellationToken,
    )) {
      result = event.accumulatedText;
    }
    return result;
  }

  /// Construit le contenu `content` d'un message utilisateur OpenAI à partir de
  /// [prompt] et [attachments].
  ///
  /// Retourne une simple [String] lorsqu'aucune image n'est jointe (compatibilité
  /// maximale avec les templates Jinja de `llama.cpp` et dérivés), ou une liste
  /// multimodale OpenAI (`text` + `image_url`) dès qu'une image est présente.
  static Object buildUserContent(
    String prompt,
    List<VibeChatAttachment> attachments,
  ) {
    final hasImages = attachments.any((a) => a.isImage);
    if (!hasImages) {
      final buffer = StringBuffer(prompt);
      for (final a in attachments) {
        if (a.isText && !prompt.contains(a.textContent!)) {
          buffer.write(
            '\n\nFichier texte joint "${a.name}" (${a.mimeType}) :\n'
            '${a.textContent}',
          );
        }
      }
      return buffer.toString();
    }

    final blocks = <Map<String, Object?>>[
      <String, Object?>{'type': 'text', 'text': prompt},
    ];
    for (final a in attachments) {
      if (a.isImage) {
        blocks.add(<String, Object?>{
          'type': 'text',
          'text': 'Fichier image joint : "${a.name}" (${a.mimeType})',
        });
        blocks.add(<String, Object?>{
          'type': 'image_url',
          'image_url': <String, Object?>{
            'url': 'data:${a.mimeType};base64,${base64Encode(a.bytes)}',
          },
        });
      } else if (a.isText && !prompt.contains(a.textContent!)) {
        blocks.add(<String, Object?>{
          'type': 'text',
          'text':
              'Fichier texte joint "${a.name}" (${a.mimeType}) :\n'
              '${a.textContent}',
        });
      }
    }
    return blocks;
  }

  /// Convertit un historique `conversationContents` (format neutre/Gemini de
  /// `SpecForgeController`) vers le tableau `messages` attendu par OpenAI Chat
  /// Completions (`user`, `assistant` + `tool_calls`, et messages `tool`).
  static List<Map<String, Object?>> convertGeminiContentsToOpenAiMessages(
    List<Map<String, Object?>> contents,
  ) {
    final messages = <Map<String, Object?>>[];
    var pendingToolCallIds = <String>[];
    var fallbackIdCounter = 0;

    for (final entry in contents) {
      final rawRole = entry['role']?.toString() ?? 'user';
      final isAssistant = rawRole == 'model' || rawRole == 'assistant';
      final parts = entry['parts'];
      if (parts is! List) continue;

      if (isAssistant) {
        pendingToolCallIds = <String>[];
        final textParts = <String>[];
        final toolCalls = <Map<String, Object?>>[];

        for (final part in parts) {
          if (part is! Map) continue;
          final partType = part['type']?.toString();

          if (partType == 'openai_tool_call' || partType == 'tool_use') {
            final id =
                part['id']?.toString() ?? 'call_auto_${fallbackIdCounter++}';
            pendingToolCallIds.add(id);
            final rawArgs = part['arguments'] ?? part['input'];
            final encodedArgs = rawArgs is String
                ? rawArgs
                : jsonEncode(rawArgs is Map ? rawArgs : const <String, Object?>{});
            toolCalls.add(<String, Object?>{
              'id': id,
              'type': 'function',
              'function': <String, Object?>{
                'name': part['name']?.toString() ?? '',
                'arguments': encodedArgs,
              },
            });
            continue;
          }

          if (part['functionCall'] case final Map fc) {
            final id = 'call_auto_${fallbackIdCounter++}';
            pendingToolCallIds.add(id);
            final rawArgs = fc['args'];
            toolCalls.add(<String, Object?>{
              'id': id,
              'type': 'function',
              'function': <String, Object?>{
                'name': fc['name']?.toString() ?? '',
                'arguments': jsonEncode(
                  rawArgs is Map ? rawArgs : const <String, Object?>{},
                ),
              },
            });
            continue;
          }

          if (partType == 'thinking') {
            continue;
          }

          if (part['text'] case final String text when text.isNotEmpty) {
            textParts.add(text);
          }
        }

        if (textParts.isNotEmpty || toolCalls.isNotEmpty) {
          final combinedText = textParts.join('\n');
          messages.add(<String, Object?>{
            'role': 'assistant',
            'content': combinedText.isEmpty && toolCalls.isNotEmpty
                ? null
                : combinedText,
            if (toolCalls.isNotEmpty) 'tool_calls': toolCalls,
          });
        }
        continue;
      }

      // Tour utilisateur : sépare les `functionResponse` en messages `role: tool`
      // conformes à la spécification OpenAI Chat Completions.
      final userTextParts = <String>[];
      final userContentBlocks = <Map<String, Object?>>[];
      var hasImageBlocks = false;
      var toolResultIndex = 0;

      for (final part in parts) {
        if (part is! Map) continue;
        if (part['functionResponse'] case final Map fr) {
          final callId = toolResultIndex < pendingToolCallIds.length
              ? pendingToolCallIds[toolResultIndex]
              : 'call_auto_${fallbackIdCounter++}';
          toolResultIndex++;
          final response = fr['response'];
          messages.add(<String, Object?>{
            'role': 'tool',
            'tool_call_id': callId,
            'content': jsonEncode(response ?? const <String, Object?>{}),
          });
          continue;
        }
        if (part['text'] case final String text when text.isNotEmpty) {
          userTextParts.add(text);
          userContentBlocks.add(<String, Object?>{'type': 'text', 'text': text});
          continue;
        }
        if (part['inlineData'] case final Map inlineData) {
          final mimeType = inlineData['mimeType']?.toString() ?? 'image/png';
          final data = inlineData['data']?.toString() ?? '';
          if (data.isNotEmpty) {
            hasImageBlocks = true;
            userContentBlocks.add(<String, Object?>{
              'type': 'image_url',
              'image_url': <String, Object?>{
                'url': 'data:$mimeType;base64,$data',
              },
            });
          }
        }
      }

      if (userContentBlocks.isNotEmpty) {
        messages.add(<String, Object?>{
          'role': 'user',
          'content': hasImageBlocks
              ? userContentBlocks
              : userTextParts.join('\n\n'),
        });
      }
    }

    return messages;
  }

  Map<String, Object?> _buildChatCompletionsRequestBody({
    required String model,
    required List<Map<String, Object?>> conversationMessages,
    required String? systemInstruction,
    required String? staticGuide,
    required List<VibeToolDeclaration> tools,
    required bool enforceJsonDirective,
    required bool includeStreamOptions,
    required bool includeResponseFormat,
    required bool includeTemperature,
    required bool includeReasoningEffort,
    required bool useMaxCompletionTokens,
  }) {
    final systemParts = <String>[];
    final trimmedSystem = systemInstruction?.trim() ?? '';
    final trimmedGuide = staticGuide?.trim() ?? '';
    if (trimmedSystem.isNotEmpty) {
      systemParts.add(trimmedSystem);
    }
    if (trimmedGuide.isNotEmpty) {
      systemParts.add('GUIDE DE MODÉLISATION DE RÉFÉRENCE :\n$trimmedGuide');
    }
    if (enforceJsonDirective) {
      systemParts.add(
        'FORMAT DE SORTIE OBLIGATOIRE : réponds exclusivement par un objet JSON valide, sans texte hors JSON ni bloc Markdown.',
      );
    }

    final messages = <Map<String, Object?>>[
      if (systemParts.isNotEmpty)
        <String, Object?>{
          'role': 'system',
          'content': systemParts.join('\n\n'),
        },
      ...conversationMessages,
    ];

    final openAiTools = <Map<String, Object?>>[
      for (final tool in tools) tool.toOpenAiTool(),
    ];

    return <String, Object?>{
      'model': model,
      'stream': true,
      if (includeStreamOptions)
        'stream_options': const <String, Object?>{'include_usage': true},
      if (maxTokens != null && maxTokens! > 0)
        (useMaxCompletionTokens ? 'max_completion_tokens' : 'max_tokens'):
            maxTokens,
      if (includeTemperature) 'temperature': 0.15,
      if (includeReasoningEffort) 'reasoning_effort': 'medium',
      if (includeResponseFormat)
        'response_format': const <String, Object?>{'type': 'json_object'},
      if (openAiTools.isNotEmpty) 'tools': openAiTools,
      'messages': messages,
    };
  }

  static Map<String, String> _sseHeaders(String apiKey) => <String, String>{
    if (apiKey.trim().isNotEmpty) 'authorization': 'Bearer ${apiKey.trim()}',
    'content-type': 'application/json; charset=utf-8',
    'accept': 'text/event-stream',
  };

  static Map<String, String> _jsonHeaders(String apiKey) => <String, String>{
    if (apiKey.trim().isNotEmpty) 'authorization': 'Bearer ${apiKey.trim()}',
    'accept': 'application/json',
  };

  static bool _isModelNotFoundError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('model_not_found') ||
        lower.contains('model not found') ||
        lower.contains('does not exist') ||
        lower.contains('unknown model');
  }

  static bool _mentionsStreamOptionsError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('stream_options') || lower.contains('include_usage');
  }

  static bool _mentionsResponseFormatError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('response_format') || lower.contains('json_object');
  }

  static bool _mentionsTemperatureError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('temperature');
  }

  static bool _mentionsReasoningEffortError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('reasoning_effort');
  }

  static bool _mentionsToolsUnsupportedError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('--jinja') ||
        lower.contains('tools are not supported') ||
        lower.contains('does not support tools') ||
        lower.contains('tool use is not supported') ||
        (lower.contains('tools') && lower.contains('unsupported'));
  }

  static String? _extractApiErrorMessage(String errorBody) {
    if (errorBody.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(errorBody);
      if (decoded is Map) {
        final err = decoded['error'];
        if (err is Map) {
          final message = err['message'];
          if (message is String && message.trim().isNotEmpty) {
            return message.trim();
          }
        } else if (err is String && err.trim().isNotEmpty) {
          return err.trim();
        }
        final topMessage = decoded['message'];
        if (topMessage is String && topMessage.trim().isNotEmpty) {
          return topMessage.trim();
        }
      }
    } catch (_) {}
    return null;
  }
}
