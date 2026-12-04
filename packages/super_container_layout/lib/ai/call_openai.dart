/// Points d'entrée d'appel aux modèles OpenAI et serveurs compatibles
/// (`llama.cpp`, Ollama, LM Studio, vLLM, OpenRouter…) pour l'assistant IA.
///
/// Expose la résolution mise en cache de `OPENAI_API_KEY` ([resolveOpenAiApiKey]),
/// la gestion d'une clé de repli ([setOpenAiFallbackApiKey],
/// [resolveOpenAiFallbackApiKey]), le préchauffage ([warmUpOpenAi]), le flux
/// SSE incrémental ([streamOpenAi]) et l'appel complet ([callOpenAi]) appuyés
/// sur [OpenAiRestClient].
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'gemini_rest_client.dart';
import 'openai_rest_client.dart';
import 'vibe_app_tools.dart';
import 'vibe_chat_attachment.dart';

export 'openai_rest_client.dart';

const String _dartDefineOpenAiApiKey = String.fromEnvironment(
  'OPENAI_API_KEY',
);

String? _cachedOpenAiApiKey;
Future<String>? _inFlightOpenAiApiKeyResolution;
String? _fallbackOpenAiApiKey;
Future<String> Function()? _fallbackOpenAiApiKeyResolver;

/// Réinitialise la clé `OPENAI_API_KEY` mémorisée en mémoire par [resolveOpenAiApiKey].
void resetOpenAiApiKeyCache() {
  _cachedOpenAiApiKey = null;
  _inFlightOpenAiApiKeyResolution = null;
  OpenAiRestClient.instance.clearFailedApiKeys();
}

/// Définit une clé API OpenAI / compatible de repli en mémoire, utilisée
/// directement pour les endpoints personnalisés ou en repli si `OPENAI_API_KEY`
/// issue de l'environnement est absente ou échoue.
void setOpenAiFallbackApiKey(String? apiKey) {
  final trimmed = apiKey?.trim();
  _fallbackOpenAiApiKey =
      (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  if (_fallbackOpenAiApiKey != null) {
    OpenAiRestClient.instance.clearFailedApiKey(_fallbackOpenAiApiKey!);
  }
}

/// Retourne la clé API OpenAI / compatible de repli configurée en mémoire, ou `null`.
String? get openAiFallbackApiKey => _fallbackOpenAiApiKey;

/// Configure un résolveur asynchrone optionnel pour la clé API OpenAI de repli.
void setOpenAiFallbackApiKeyResolver(Future<String> Function()? resolver) {
  _fallbackOpenAiApiKeyResolver = resolver;
  OpenAiRestClient.instance.clearFailedApiKeys();
}

/// Réinitialise la clé API OpenAI de repli et son résolveur en mémoire.
void resetOpenAiFallbackApiKey() {
  _fallbackOpenAiApiKey = null;
  _fallbackOpenAiApiKeyResolver = null;
  OpenAiRestClient.instance.clearFailedApiKeys();
}

/// Résout la clé API OpenAI de repli configurée en mémoire ou via le résolveur.
Future<String> resolveOpenAiFallbackApiKey() async {
  final direct = _fallbackOpenAiApiKey;
  if (direct != null && direct.isNotEmpty) {
    return direct;
  }
  final resolver = _fallbackOpenAiApiKeyResolver;
  if (resolver != null) {
    final resolved = (await resolver()).trim();
    if (resolved.isNotEmpty) {
      return resolved;
    }
  }
  return '';
}

/// Résout la clé d'API OpenAI en interrogeant dans l'ordre :
/// 1. Les variables déjà chargées dans [dotenv] (`OPENAI_API_KEY`).
/// 2. La clé précédemment résolue et mise en cache en mémoire.
/// 3. Les variables d'environnement système (`Platform.environment['OPENAI_API_KEY']`).
/// 4. La constante de compilation `--dart-define=OPENAI_API_KEY=...`.
/// 5. Les fichiers `env` ou `.env` découverts depuis le répertoire courant,
///    le répertoire de l'exécutable, leurs ancêtres et `~/.super_container_layout`.
Future<String> resolveOpenAiApiKey() async {
  if (dotenv.isInitialized) {
    final key = dotenv.env['OPENAI_API_KEY'];
    if (key != null && key.trim().isNotEmpty) {
      final trimmed = key.trim();
      _cachedOpenAiApiKey = trimmed;
      return trimmed;
    }
  }

  final cached = _cachedOpenAiApiKey;
  if (cached != null && cached.isNotEmpty) {
    _populateDotenvOpenAiKey(cached);
    return cached;
  }

  final inFlight = _inFlightOpenAiApiKeyResolution;
  if (inFlight != null) {
    return inFlight;
  }

  final future = _discoverOpenAiApiKey();
  _inFlightOpenAiApiKeyResolution = future;
  try {
    final resolved = await future;
    if (resolved.isNotEmpty) {
      _cachedOpenAiApiKey = resolved;
    }
    return resolved;
  } finally {
    if (identical(_inFlightOpenAiApiKeyResolution, future)) {
      _inFlightOpenAiApiKeyResolution = null;
    }
  }
}

void _populateDotenvOpenAiKey(String key) {
  if (!dotenv.isInitialized) {
    dotenv.loadFromString(
      envString: '',
      isOptional: true,
      mergeWith: {'OPENAI_API_KEY': key},
    );
  } else if ((dotenv.env['OPENAI_API_KEY'] ?? '').trim().isEmpty) {
    dotenv.env['OPENAI_API_KEY'] = key;
  }
}

Future<String> _discoverOpenAiApiKey() {
  String? currentDir;
  String? executablePath;
  if (!kIsWeb) {
    try {
      currentDir = Directory.current.path;
    } catch (_) {}
    try {
      executablePath = Platform.resolvedExecutable;
    } catch (_) {}
  }
  final environment = kIsWeb ? const <String, String>{} : Platform.environment;
  return discoverOpenAiApiKeyForTesting(
    environment: environment,
    dartDefineKey: _dartDefineOpenAiApiKey,
    currentDirectoryPath: currentDir,
    executablePath: executablePath,
    homeDirectoryPath: environment['USERPROFILE'] ?? environment['HOME'],
  );
}

/// Recherche `OPENAI_API_KEY` à partir de sources configurables (exposée pour les tests unitaires).
@visibleForTesting
Future<String> discoverOpenAiApiKeyForTesting({
  required Map<String, String> environment,
  String dartDefineKey = '',
  String? currentDirectoryPath,
  String? executablePath,
  String? homeDirectoryPath,
  bool isWeb = kIsWeb,
}) async {
  final envKey = environment['OPENAI_API_KEY'];
  if (envKey != null && envKey.trim().isNotEmpty) {
    final key = envKey.trim();
    _populateDotenvOpenAiKey(key);
    return key;
  }

  final definedKey = dartDefineKey.trim();
  if (definedKey.isNotEmpty) {
    _populateDotenvOpenAiKey(definedKey);
    return definedKey;
  }

  if (isWeb) {
    return '';
  }

  final sep = Platform.pathSeparator;
  final seenPaths = <String>{};
  final candidatePaths = <String>[];

  void addCandidate(String path) {
    final normalizedKey = Platform.isWindows ? path.toLowerCase() : path;
    if (seenPaths.add(normalizedKey)) {
      candidatePaths.add(path);
    }
  }

  void addDirectoryTreeCandidates(String? startDirPath) {
    if (startDirPath == null || startDirPath.trim().isEmpty) return;
    try {
      var dir = Directory(startDirPath).absolute;
      while (true) {
        final base = dir.path.endsWith(sep) && dir.path.length > 1
            ? dir.path.substring(0, dir.path.length - 1)
            : dir.path;
        for (final relativeParts in const [
          ['env'],
          ['.env'],
          ['packages', 'super_spec_forge', 'env'],
          ['packages', 'super_spec_forge', '.env'],
          ['packages', 'super_container_layout', 'env'],
          ['packages', 'super_container_layout', '.env'],
        ]) {
          addCandidate('$base$sep${relativeParts.join(sep)}');
        }
        if (dir.parent.path == dir.path) break;
        dir = dir.parent;
      }
    } catch (_) {}
  }

  addDirectoryTreeCandidates(currentDirectoryPath);
  if (executablePath != null && executablePath.trim().isNotEmpty) {
    try {
      addDirectoryTreeCandidates(File(executablePath).parent.path);
    } catch (_) {}
  }
  if (homeDirectoryPath != null && homeDirectoryPath.trim().isNotEmpty) {
    final home = homeDirectoryPath.endsWith(sep) && homeDirectoryPath.length > 1
        ? homeDirectoryPath.substring(0, homeDirectoryPath.length - 1)
        : homeDirectoryPath;
    addCandidate('$home$sep.super_container_layout${sep}env');
    addCandidate('$home$sep.super_container_layout$sep.env');
  }

  for (final path in candidatePaths) {
    final file = File(path);
    if (!await file.exists()) continue;
    final content = await file.readAsString();
    final probe = DotEnv();
    probe.loadFromString(envString: content, isOptional: true);
    final key = probe.env['OPENAI_API_KEY'];
    if (key != null && key.trim().isNotEmpty) {
      final existing = dotenv.isInitialized
          ? Map<String, String>.from(dotenv.env)
          : <String, String>{};
      existing.removeWhere(
        (k, v) => k == 'OPENAI_API_KEY' && v.trim().isEmpty,
      );
      dotenv.loadFromString(
        envString: content,
        isOptional: true,
        mergeWith: existing,
      );
      return key.trim();
    }
  }

  return '';
}

/// Préchauffe silencieusement la connexion Keep-Alive vers l'endpoint OpenAI / compatible.
Future<void> warmUpOpenAi({
  String? systemInstruction,
  String? staticGuide,
  VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
  List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
}) => OpenAiRestClient.instance.warmUp(
  systemInstruction: systemInstruction,
  staticGuide: staticGuide,
  speedMode: speedMode,
  tools: tools,
);

/// Diffuse en flux SSE ([GeminiStreamEvent]) la génération OpenAI / compatible
/// pour [prompt].
Stream<GeminiStreamEvent> streamOpenAi(
  String prompt, {
  String? systemInstruction,
  String? staticGuide,
  List<VibeChatAttachment> attachments = const [],
  List<VibeChatAttachment> cachedAttachments = const [],
  VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
  List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  List<Map<String, Object?>>? conversationContents,
  bool enforceJsonResponse = true,
  VibeCancellationToken? cancellationToken,
}) => OpenAiRestClient.instance.streamGenerate(
  prompt,
  systemInstruction: systemInstruction,
  staticGuide: staticGuide,
  attachments: attachments,
  cachedAttachments: cachedAttachments,
  speedMode: speedMode,
  tools: tools,
  conversationContents: conversationContents,
  enforceJsonResponse: enforceJsonResponse,
  cancellationToken: cancellationToken,
);

/// Génère une réponse OpenAI / compatible complète pour [prompt].
Future<String> callOpenAi(
  String prompt, {
  List<VibeChatAttachment> attachments = const [],
  String? systemInstruction,
  String? staticGuide,
  VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
  VibeCancellationToken? cancellationToken,
}) => OpenAiRestClient.instance.generate(
  prompt,
  attachments: attachments,
  systemInstruction: systemInstruction,
  staticGuide: staticGuide,
  speedMode: speedMode,
  cancellationToken: cancellationToken,
);
