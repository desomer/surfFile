/// Client REST haute performance pour l'API Messages Anthropic Claude
/// (`ClaudeRestClient`).
///
/// Fournit une connexion TLS persistante (`Keep-Alive`), le prompt caching
/// (`cache_control: {"type": "ephemeral"}`), le streaming SSE incrémental
/// compatible avec [GeminiStreamEvent], le support natif `tool_use`/`tool_result`
/// et le repli automatique sur la clé API secondaire en cas d'échec.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'call_claude.dart'
    show resolveClaudeApiKey, resolveClaudeFallbackApiKey;
import 'gemini_rest_client.dart';
import 'vibe_app_tools.dart';
import 'vibe_chat_attachment.dart';

/// Alias sémantique du transport HTTP injectable utilisé par [ClaudeRestClient].
typedef ClaudeHttpTransport = GeminiHttpTransport;

/// Implémentation `dart:io` Keep-Alive du transport HTTP pour [ClaudeRestClient].
typedef DartIoClaudeHttpTransport = DartIoGeminiHttpTransport;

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

class _InProgressToolBlock {
  _InProgressToolBlock({
    required this.id,
    required this.name,
    required this.initialInput,
  });

  final String id;
  final String name;
  final Map<String, Object?> initialInput;
  final StringBuffer inputJsonBuffer = StringBuffer();
}

/// Client REST Anthropic Messages (`v1/messages`) avec Keep-Alive, prompt
/// caching, streaming SSE et repli automatique de clé API.
class ClaudeRestClient {
  /// Crée une instance configurable de [ClaudeRestClient] (injectable pour les tests).
  ClaudeRestClient({
    ClaudeHttpTransport? transport,
    this.minGuideCharsForPromptCache = defaultMinGuideCharsForPromptCache,
    this.maxTokens = defaultMaxTokens,
    Future<String> Function()? apiKeyResolver,
    Future<String> Function()? fallbackApiKeyResolver,
  }) : _transport = transport ?? DartIoClaudeHttpTransport(),
       _apiKeyResolver = apiKeyResolver ?? resolveClaudeApiKey,
       _fallbackApiKeyResolver =
           fallbackApiKeyResolver ?? resolveClaudeFallbackApiKey;

  /// Instance singleton partagée par défaut dans l'application.
  static final ClaudeRestClient instance = ClaudeRestClient();

  /// Taille minimale (en caractères) du guide statique pour activer `cache_control`.
  static const int defaultMinGuideCharsForPromptCache = 4096;

  /// Nombre maximal de jetons générés par réponse (`max_tokens` requis par Anthropic).
  static const int defaultMaxTokens = 16384;

  /// Version de l'API Anthropic Messages ciblée.
  static const String anthropicApiVersion = '2023-06-01';

  static const String _baseUrl = 'https://api.anthropic.com/v1';
  static final Uri _messagesUri = Uri.parse('$_baseUrl/messages');

  /// Seuil minimal de longueur de `staticGuide` pour activer `cache_control`.
  final int minGuideCharsForPromptCache;

  /// Plafond `max_tokens` transmis dans chaque requête Messages.
  final int maxTokens;

  final ClaudeHttpTransport _transport;
  final Future<String> Function() _apiKeyResolver;
  final Future<String> Function() _fallbackApiKeyResolver;

  final Set<String> _unavailableModels = <String>{};
  final Set<String> _unsupportedThinkingModels = <String>{};
  final Set<String> _failedApiKeys = <String>{};
  bool _cacheControlUnsupported = false;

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

  /// Vide les mémorisations de repli en mémoire.
  void clearCaches() {
    _unavailableModels.clear();
    _unsupportedThinkingModels.clear();
    _failedApiKeys.clear();
    _cacheControlUnsupported = false;
  }

  /// Ferme le transport HTTP sous-jacent et réinitialise l'état en mémoire.
  void close({bool force = false}) {
    clearCaches();
    _transport.close(force: force);
  }

  /// Retourne la liste ordonnée des modèles Claude candidats pour [speedMode].
  List<String> resolveModelCandidates(VibeAiSpeedMode speedMode) {
    final candidates = <String>[];
    void addCandidate(String? raw) {
      if (raw == null) return;
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty && !candidates.contains(trimmed)) {
        candidates.add(trimmed);
      }
    }

    if (dotenv.isInitialized) {
      addCandidate(dotenv.env['ANTHROPIC_MODEL']);
    }

    switch (speedMode) {
      case VibeAiSpeedMode.ultraFast:
        addCandidate('claude-haiku-4-5');
        addCandidate('claude-3-5-haiku-latest');
      case VibeAiSpeedMode.fast:
        addCandidate('claude-sonnet-4-6');
        addCandidate('claude-sonnet-4-5');
        addCandidate('claude-3-7-sonnet-latest');
      case VibeAiSpeedMode.reasoning:
        addCandidate('claude-sonnet-4-6');
        addCandidate('claude-sonnet-4-5');
        addCandidate('claude-3-7-sonnet-latest');
    }

    final available = candidates
        .where((m) => !_unavailableModels.contains(m))
        .toList();
    return available.isNotEmpty ? available : <String>[candidates.last];
  }

  /// Retourne le modèle Claude actif pour [speedMode].
  String resolveModel(VibeAiSpeedMode speedMode) =>
      resolveModelCandidates(speedMode).first;

  /// Indique si la réponse HTTP correspond à une clé API invalide, refusée ou
  /// dont le quota est dépassé.
  static bool isApiKeyFailureResponse(int statusCode, String errorBody) {
    if (statusCode == 401 || statusCode == 403 || statusCode == 429) {
      return true;
    }
    if (statusCode == 400) {
      final lower = errorBody.toLowerCase();
      return lower.contains('authentication_error') ||
          lower.contains('invalid x-api-key') ||
          lower.contains('api key') ||
          lower.contains('permission_error');
    }
    return false;
  }

  Future<({String key, bool isFallback})> _resolveEffectiveApiKey({
    String? explicitApiKey,
  }) async {
    if (explicitApiKey != null) {
      return (key: explicitApiKey.trim(), isFallback: false);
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

  Future<String?> _resolveFallbackAfterFailure(String failedKey) async {
    final trimmedFailed = failedKey.trim();
    if (trimmedFailed.isNotEmpty) {
      _failedApiKeys.add(trimmedFailed);
    }
    final fallback = (await _fallbackApiKeyResolver()).trim();
    if (fallback.isEmpty ||
        fallback == trimmedFailed ||
        _failedApiKeys.contains(fallback)) {
      return null;
    }
    return fallback;
  }

  /// Préchauffe silencieusement la connexion TLS Keep-Alive vers l'API Anthropic.
  Future<void> warmUp({
    String? apiKey,
    String? systemInstruction,
    String? staticGuide,
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {
    try {
      final keyInfo = await _resolveEffectiveApiKey(explicitApiKey: apiKey);
      if (keyInfo.key.isEmpty) {
        debugPrint(
          '[Vibe IA][Claude REST] warmUp ignoré : clé ANTHROPIC_API_KEY absente.',
        );
        return;
      }
      await _transport.warmUp(_messagesUri);
    } catch (error) {
      debugPrint('[Vibe IA][Claude REST] warmUp ignoré après erreur : $error');
    }
  }

  /// Diffuse en flux SSE ([GeminiStreamEvent]) la génération Claude pour [prompt].
  Stream<GeminiStreamEvent> streamGenerate(
    String prompt, {
    String? apiKey,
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
        final keyInfo = await _raceWithCancellation(
          _resolveEffectiveApiKey(explicitApiKey: apiKey),
          cancellationToken,
        );
        var resolvedKey = keyInfo.key;
        var usingFallbackKey = keyInfo.isFallback;
        cancellationToken?.throwIfCancelled();
        if (resolvedKey.isEmpty) {
          throw Exception('ANTHROPIC_API_KEY is not defined');
        }

        var model = resolveModel(speedMode);
        final triedModels = <String>{model};
        final totalStopwatch = Stopwatch()..start();

        final allAttachments = <VibeChatAttachment>[
          ...attachments,
          ...cachedAttachments,
        ];
        final messages = conversationContents != null &&
                conversationContents.isNotEmpty
            ? convertGeminiContentsToAnthropicMessages(conversationContents)
            : <Map<String, Object?>>[
                <String, Object?>{
                  'role': 'user',
                  'content': buildUserContentBlocks(prompt, allAttachments),
                },
              ];

        var retriedWithoutThinking = false;
        var retriedWithoutCacheControl = false;
        late GeminiHttpStreamResponse streamResponse;

        while (true) {
          cancellationToken?.throwIfCancelled();
          if (consumerCancelled || controller.isClosed) return;

          final includeThinking =
              speedMode == VibeAiSpeedMode.reasoning &&
              !retriedWithoutThinking &&
              !_unsupportedThinkingModels.contains(model);
          final includeCacheControl =
              !retriedWithoutCacheControl && !_cacheControlUnsupported;

          final requestBody = _buildMessagesRequestBody(
            model: model,
            messages: messages,
            systemInstruction: systemInstruction,
            staticGuide: staticGuide,
            tools: tools,
            speedMode: speedMode,
            includeThinking: includeThinking,
            includeCacheControl: includeCacheControl,
            enforceJsonResponse: enforceJsonResponse && tools.isEmpty,
          );

          streamResponse = await _transport.postSseStreamCancellable(
            _messagesUri,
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
              _resolveFallbackAfterFailure(resolvedKey),
              cancellationToken,
            );
            cancellationToken?.throwIfCancelled();
            if (fallback != null) {
              debugPrint(
                '[Vibe IA][Claude REST] Clé API en échec (HTTP $status), '
                'bascule automatique sur la clé de repli.',
              );
              resolvedKey = fallback;
              usingFallbackKey = true;
              retriedWithoutThinking = false;
              retriedWithoutCacheControl = false;
              continue;
            }
          }

          if (status == 404 && _isModelNotFoundError(errorBody)) {
            _unavailableModels.add(model);
            final nextModel = resolveModelCandidates(speedMode)
                .where((m) => !triedModels.contains(m))
                .firstOrNull;
            if (nextModel != null) {
              debugPrint(
                '[Vibe IA][Claude REST] Modèle $model indisponible (HTTP 404), '
                'bascule vers $nextModel.',
              );
              model = nextModel;
              triedModels.add(model);
              retriedWithoutThinking = false;
              retriedWithoutCacheControl = false;
              continue;
            }
          }

          if (includeThinking &&
              !retriedWithoutThinking &&
              status == 400 &&
              _mentionsThinkingError(errorBody)) {
            _unsupportedThinkingModels.add(model);
            retriedWithoutThinking = true;
            continue;
          }

          if (includeCacheControl &&
              !retriedWithoutCacheControl &&
              status == 400 &&
              _mentionsCacheControlError(errorBody)) {
            _cacheControlUnsupported = true;
            retriedWithoutCacheControl = true;
            continue;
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
        final blockTypes = <int, String>{};
        final textBlocks = <int, StringBuffer>{};
        final thinkingBlocks = <int, StringBuffer>{};
        final thinkingSignatures = <int, StringBuffer>{};
        final toolBlocks = <int, _InProgressToolBlock>{};
        var usedCache = false;
        int? ttftMs;
        var resolvedModel = model;
        var inputTokens = 0;
        var cacheReadTokens = 0;
        var cacheWriteTokens = 0;
        var outputTokens = 0;
        var hasUsageData = false;

        AiUsageMetrics? buildLiveUsage() => hasUsageData
            ? AiUsageMetrics(
                model: resolvedModel,
                inputTokens: inputTokens,
                cachedInputTokens: cacheReadTokens,
                cacheWriteTokens: cacheWriteTokens,
                outputTokens: outputTokens,
                durationMs: totalStopwatch.elapsedMilliseconds,
                ttftMs: ttftMs,
              )
            : null;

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
              return;
            }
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

            final eventType = decoded['type']?.toString() ?? '';
            switch (eventType) {
              case 'error':
                final err = decoded['error'];
                final msg = err is Map
                    ? (err['message']?.toString() ?? 'Erreur SSE Anthropic')
                    : 'Erreur SSE Anthropic';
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

              case 'message_start':
                final message = decoded['message'];
                if (message is Map) {
                  final rawModel = message['model']?.toString().trim() ?? '';
                  if (rawModel.isNotEmpty) {
                    resolvedModel = rawModel;
                  }
                  if (message['usage'] is Map) {
                    final usage = message['usage'] as Map;
                    hasUsageData = true;
                    inputTokens =
                        (usage['input_tokens'] as num?)?.toInt() ?? inputTokens;
                    cacheReadTokens =
                        (usage['cache_read_input_tokens'] as num?)?.toInt() ??
                        cacheReadTokens;
                    cacheWriteTokens =
                        (usage['cache_creation_input_tokens'] as num?)
                            ?.toInt() ??
                        cacheWriteTokens;
                    final out = (usage['output_tokens'] as num?)?.toInt();
                    if (out != null && out > outputTokens) {
                      outputTokens = out;
                    }
                    if (cacheReadTokens > 0) {
                      usedCache = true;
                    }
                  }
                }

              case 'message_delta':
                if (decoded['usage'] is Map) {
                  final usage = decoded['usage'] as Map;
                  hasUsageData = true;
                  final out = (usage['output_tokens'] as num?)?.toInt();
                  if (out != null && out >= 0) {
                    outputTokens = out;
                  }
                  final inp = (usage['input_tokens'] as num?)?.toInt();
                  if (inp != null && inp > inputTokens) {
                    inputTokens = inp;
                  }
                  final cacheRead =
                      (usage['cache_read_input_tokens'] as num?)?.toInt();
                  if (cacheRead != null && cacheRead > cacheReadTokens) {
                    cacheReadTokens = cacheRead;
                    if (cacheReadTokens > 0) usedCache = true;
                  }
                  final cacheWrite =
                      (usage['cache_creation_input_tokens'] as num?)?.toInt();
                  if (cacheWrite != null && cacheWrite > cacheWriteTokens) {
                    cacheWriteTokens = cacheWrite;
                  }
                }

              case 'content_block_start':
                final index = (decoded['index'] as num?)?.toInt() ?? 0;
                final block = decoded['content_block'];
                if (block is Map) {
                  final type = block['type']?.toString() ?? '';
                  blockTypes[index] = type;
                  if (type == 'text') {
                    final buf = textBlocks[index] ??= StringBuffer();
                    final initialText = block['text']?.toString() ?? '';
                    if (initialText.isNotEmpty) {
                      buf.write(initialText);
                      accumulatedBuffer.write(initialText);
                      ttftMs ??= totalStopwatch.elapsedMilliseconds;
                      controller.add(
                        GeminiStreamEvent(
                          deltaText: initialText,
                          accumulatedText: accumulatedBuffer.toString(),
                          isDone: false,
                          usedContextCache: usedCache,
                          functionCalls: List<VibeToolCall>.unmodifiable(
                            accumulatedCalls,
                          ),
                          rawModelParts: List<Map<String, Object?>>.unmodifiable(
                            accumulatedModelParts,
                          ),
                          liveUsage: buildLiveUsage(),
                        ),
                      );
                    }
                  } else if (type == 'thinking') {
                    final buf = thinkingBlocks[index] ??= StringBuffer();
                    final initial = block['thinking']?.toString() ?? '';
                    if (initial.isNotEmpty) buf.write(initial);
                    final sig = block['signature']?.toString() ?? '';
                    if (sig.isNotEmpty) {
                      (thinkingSignatures[index] ??= StringBuffer()).write(sig);
                    }
                  } else if (type == 'tool_use') {
                    final rawInput = block['input'];
                    final initialInput = <String, Object?>{};
                    if (rawInput is Map) {
                      for (final entry in rawInput.entries) {
                        initialInput['${entry.key}'] = entry.value;
                      }
                    }
                    toolBlocks[index] = _InProgressToolBlock(
                      id:
                          block['id']?.toString() ??
                          'toolu_${accumulatedCalls.length}',
                      name: block['name']?.toString() ?? '',
                      initialInput: initialInput,
                    );
                  }
                }

              case 'content_block_delta':
                final index = (decoded['index'] as num?)?.toInt() ?? 0;
                final delta = decoded['delta'];
                if (delta is Map) {
                  final deltaType = delta['type']?.toString() ?? '';
                  if (deltaType == 'text_delta') {
                    final text = delta['text']?.toString() ?? '';
                    if (text.isNotEmpty) {
                      (textBlocks[index] ??= StringBuffer()).write(text);
                      accumulatedBuffer.write(text);
                      ttftMs ??= totalStopwatch.elapsedMilliseconds;
                      controller.add(
                        GeminiStreamEvent(
                          deltaText: text,
                          accumulatedText: accumulatedBuffer.toString(),
                          isDone: false,
                          usedContextCache: usedCache,
                          functionCalls: List<VibeToolCall>.unmodifiable(
                            accumulatedCalls,
                          ),
                          rawModelParts: List<Map<String, Object?>>.unmodifiable(
                            accumulatedModelParts,
                          ),
                          liveUsage: buildLiveUsage(),
                        ),
                      );
                    }
                  } else if (deltaType == 'thinking_delta') {
                    final thinking = delta['thinking']?.toString() ?? '';
                    if (thinking.isNotEmpty) {
                      (thinkingBlocks[index] ??= StringBuffer()).write(
                        thinking,
                      );
                    }
                  } else if (deltaType == 'signature_delta') {
                    final sig = delta['signature']?.toString() ?? '';
                    if (sig.isNotEmpty) {
                      (thinkingSignatures[index] ??= StringBuffer()).write(sig);
                    }
                  } else if (deltaType == 'input_json_delta') {
                    final partial = delta['partial_json']?.toString() ?? '';
                    toolBlocks[index]?.inputJsonBuffer.write(partial);
                  }
                }

              case 'content_block_stop':
                final index = (decoded['index'] as num?)?.toInt() ?? 0;
                final type = blockTypes[index];
                if (type == 'text') {
                  final text = textBlocks[index]?.toString() ?? '';
                  if (text.isNotEmpty) {
                    accumulatedModelParts.add(<String, Object?>{
                      'type': 'text',
                      'text': text,
                    });
                  }
                } else if (type == 'thinking') {
                  final thinking = thinkingBlocks[index]?.toString() ?? '';
                  final signature = thinkingSignatures[index]?.toString() ?? '';
                  accumulatedModelParts.add(<String, Object?>{
                    'type': 'thinking',
                    'thinking': thinking,
                    if (signature.isNotEmpty) 'signature': signature,
                  });
                } else if (type == 'tool_use') {
                  final tb = toolBlocks[index];
                  if (tb != null && tb.name.isNotEmpty) {
                    var args = tb.initialInput;
                    final rawJson = tb.inputJsonBuffer.toString().trim();
                    if (rawJson.isNotEmpty) {
                      try {
                        final parsed = jsonDecode(rawJson);
                        if (parsed is Map) {
                          args = <String, Object?>{
                            for (final entry in parsed.entries)
                              '${entry.key}': entry.value,
                          };
                        }
                      } on FormatException {
                        // Conserve initialInput si l'accumulation JSON est invalide.
                      }
                    }
                    final call = VibeToolCall(
                      id: tb.id,
                      name: tb.name,
                      arguments: args,
                    );
                    accumulatedCalls.add(call);
                    accumulatedModelParts.add(<String, Object?>{
                      'type': 'tool_use',
                      'id': tb.id,
                      'name': tb.name,
                      'input': args,
                    });
                  }
                }
            }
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

        totalStopwatch.stop();
        debugPrint(
          '[Vibe IA][Claude REST] $model (${speedMode.name}) terminé — '
          'TTFT: ${ttftMs ?? totalStopwatch.elapsedMilliseconds} ms, '
          'total: ${totalStopwatch.elapsedMilliseconds} ms, '
          'cache: ${usedCache ? "HIT" : "MISS"}'
          '${accumulatedCalls.isNotEmpty ? ", tools=${accumulatedCalls.length}" : ""}.',
        );

        final usageMetrics = hasUsageData
            ? AiUsageMetrics(
                model: resolvedModel,
                inputTokens: inputTokens,
                cachedInputTokens: cacheReadTokens,
                cacheWriteTokens: cacheWriteTokens,
                outputTokens: outputTokens,
                durationMs: totalStopwatch.elapsedMilliseconds,
                ttftMs: ttftMs,
              )
            : null;

        controller.add(
          GeminiStreamEvent(
            deltaText: '',
            accumulatedText: accumulatedBuffer.toString(),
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

  /// Construit les blocs `content` utilisateur Anthropic à partir de [prompt] et [attachments].
  static List<Map<String, Object?>> buildUserContentBlocks(
    String prompt,
    List<VibeChatAttachment> attachments,
  ) {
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
          'type': 'image',
          'source': <String, Object?>{
            'type': 'base64',
            'media_type': a.mimeType,
            'data': base64Encode(a.bytes),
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
  /// `SpecForgeController`) vers le tableau `messages` attendu par Anthropic.
  static List<Map<String, Object?>> convertGeminiContentsToAnthropicMessages(
    List<Map<String, Object?>> contents,
  ) {
    final messages = <Map<String, Object?>>[];
    var pendingToolUseIds = <String>[];
    var fallbackIdCounter = 0;

    for (final entry in contents) {
      final rawRole = entry['role']?.toString() ?? 'user';
      final role = rawRole == 'model' || rawRole == 'assistant'
          ? 'assistant'
          : 'user';
      final parts = entry['parts'];
      final blocks = <Map<String, Object?>>[];

      if (role == 'assistant') {
        pendingToolUseIds = <String>[];
      }

      if (parts is List) {
        var toolResultIndex = 0;
        for (final part in parts) {
          if (part is! Map) continue;
          final partType = part['type']?.toString();
          if (partType == 'tool_use') {
            final id =
                part['id']?.toString() ?? 'toolu_auto_${fallbackIdCounter++}';
            pendingToolUseIds.add(id);
            blocks.add(<String, Object?>{
              'type': 'tool_use',
              'id': id,
              'name': part['name']?.toString() ?? '',
              'input': part['input'] is Map
                  ? part['input']
                  : const <String, Object?>{},
            });
            continue;
          }
          if (partType == 'text' || partType == 'thinking') {
            blocks.add(<String, Object?>{
              for (final e in part.entries) '${e.key}': e.value,
            });
            continue;
          }
          if (part['functionCall'] case final Map fc) {
            final id = 'toolu_auto_${fallbackIdCounter++}';
            pendingToolUseIds.add(id);
            blocks.add(<String, Object?>{
              'type': 'tool_use',
              'id': id,
              'name': fc['name']?.toString() ?? '',
              'input': fc['args'] is Map
                  ? fc['args']
                  : const <String, Object?>{},
            });
            continue;
          }
          if (part['functionResponse'] case final Map fr) {
            final toolUseId = toolResultIndex < pendingToolUseIds.length
                ? pendingToolUseIds[toolResultIndex]
                : 'toolu_auto_${fallbackIdCounter++}';
            toolResultIndex++;
            final response = fr['response'];
            final isError = response is Map && response['ok'] == false;
            blocks.add(<String, Object?>{
              'type': 'tool_result',
              'tool_use_id': toolUseId,
              'content': jsonEncode(response ?? const <String, Object?>{}),
              if (isError) 'is_error': true,
            });
            continue;
          }
          if (part['text'] case final String text when text.isNotEmpty) {
            blocks.add(<String, Object?>{'type': 'text', 'text': text});
            continue;
          }
          if (part['inlineData'] case final Map inlineData) {
            final mimeType =
                inlineData['mimeType']?.toString() ?? 'image/png';
            final data = inlineData['data']?.toString() ?? '';
            if (data.isNotEmpty) {
              blocks.add(<String, Object?>{
                'type': 'image',
                'source': <String, Object?>{
                  'type': 'base64',
                  'media_type': mimeType,
                  'data': data,
                },
              });
            }
          }
        }
      }

      if (blocks.isNotEmpty) {
        messages.add(<String, Object?>{'role': role, 'content': blocks});
      }
    }
    return messages;
  }

  Map<String, Object?> _buildMessagesRequestBody({
    required String model,
    required List<Map<String, Object?>> messages,
    required String? systemInstruction,
    required String? staticGuide,
    required List<VibeToolDeclaration> tools,
    required VibeAiSpeedMode speedMode,
    required bool includeThinking,
    required bool includeCacheControl,
    required bool enforceJsonResponse,
  }) {
    final systemBlocks = <Map<String, Object?>>[];
    final trimmedSystem = systemInstruction?.trim() ?? '';
    final trimmedGuide = staticGuide?.trim() ?? '';
    final cacheGuide =
        includeCacheControl &&
        trimmedGuide.length >= minGuideCharsForPromptCache;

    if (trimmedSystem.isNotEmpty) {
      systemBlocks.add(<String, Object?>{
        'type': 'text',
        'text': trimmedSystem,
      });
    }
    if (trimmedGuide.isNotEmpty) {
      systemBlocks.add(<String, Object?>{
        'type': 'text',
        'text': 'GUIDE DE MODÉLISATION DE RÉFÉRENCE :\n$trimmedGuide',
        if (cacheGuide) 'cache_control': <String, Object?>{'type': 'ephemeral'},
      });
    }
    if (enforceJsonResponse) {
      systemBlocks.add(<String, Object?>{
        'type': 'text',
        'text':
            'FORMAT DE SORTIE OBLIGATOIRE : réponds exclusivement par un objet JSON valide, sans texte hors JSON ni bloc Markdown.',
      });
    }

    final anthropicTools = <Map<String, Object?>>[
      for (var i = 0; i < tools.length; i++)
        <String, Object?>{
          ...tools[i].toAnthropicTool(),
          if (includeCacheControl &&
              cacheGuide &&
              i == tools.length - 1)
            'cache_control': <String, Object?>{'type': 'ephemeral'},
        },
    ];

    return <String, Object?>{
      'model': model,
      'max_tokens': maxTokens,
      'stream': true,
      if (!includeThinking) 'temperature': 0.15,
      if (includeThinking)
        'thinking': <String, Object?>{
          'type': 'enabled',
          'budget_tokens': speedMode.thinkingBudget > 0
              ? speedMode.thinkingBudget
              : 2048,
        },
      if (systemBlocks.isNotEmpty) 'system': systemBlocks,
      if (anthropicTools.isNotEmpty) 'tools': anthropicTools,
      'messages': messages,
    };
  }

  static Map<String, String> _sseHeaders(String apiKey) => <String, String>{
    'x-api-key': apiKey,
    'anthropic-version': anthropicApiVersion,
    'content-type': 'application/json; charset=utf-8',
    'accept': 'text/event-stream',
  };

  static bool _isModelNotFoundError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('not_found_error') ||
        lower.contains('model:') ||
        lower.contains('model not found');
  }

  static bool _mentionsThinkingError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('thinking') || lower.contains('budget_tokens');
  }

  static bool _mentionsCacheControlError(String errorBody) {
    final lower = errorBody.toLowerCase();
    return lower.contains('cache_control') || lower.contains('ephemeral');
  }

  static String? _extractApiErrorMessage(String errorBody) {
    if (errorBody.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(errorBody);
      if (decoded is Map && decoded['error'] is Map) {
        final message = (decoded['error'] as Map)['message'];
        if (message is String && message.trim().isNotEmpty) {
          return message.trim();
        }
      }
    } catch (_) {}
    return null;
  }
}
