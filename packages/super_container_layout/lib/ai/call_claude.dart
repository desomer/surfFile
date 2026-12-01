/// Points d'entrée d'appel aux modèles Anthropic Claude pour l'assistant IA.
///
/// Expose la résolution mise en cache de `ANTHROPIC_API_KEY` ([resolveClaudeApiKey]),
/// la gestion d'une clé de repli ([setClaudeFallbackApiKey], [resolveClaudeFallbackApiKey]),
/// le préchauffage ([warmUpClaude]), le flux SSE incrémental ([streamClaude]) et
/// l'appel complet ([callClaude]) appuyés sur [ClaudeRestClient].
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'claude_rest_client.dart';
import 'gemini_rest_client.dart';
import 'vibe_app_tools.dart';
import 'vibe_chat_attachment.dart';

export 'claude_rest_client.dart';

const String _dartDefineClaudeApiKey = String.fromEnvironment(
  'ANTHROPIC_API_KEY',
);

String? _cachedClaudeApiKey;
Future<String>? _inFlightClaudeApiKeyResolution;
String? _fallbackClaudeApiKey;
Future<String> Function()? _fallbackClaudeApiKeyResolver;

/// Réinitialise la clé `ANTHROPIC_API_KEY` mémorisée en mémoire par [resolveClaudeApiKey].
void resetClaudeApiKeyCache() {
  _cachedClaudeApiKey = null;
  _inFlightClaudeApiKeyResolution = null;
  ClaudeRestClient.instance.clearFailedApiKeys();
}

/// Définit une clé API Anthropic de repli en mémoire, utilisée si
/// `ANTHROPIC_API_KEY` issue de l'environnement est absente ou échoue.
void setClaudeFallbackApiKey(String? apiKey) {
  final trimmed = apiKey?.trim();
  _fallbackClaudeApiKey =
      (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  if (_fallbackClaudeApiKey != null) {
    ClaudeRestClient.instance.clearFailedApiKey(_fallbackClaudeApiKey!);
  }
}

/// Retourne la clé API Anthropic de repli actuellement configurée en mémoire, ou `null`.
String? get claudeFallbackApiKey => _fallbackClaudeApiKey;

/// Configure un résolveur asynchrone optionnel pour la clé API Anthropic de repli.
void setClaudeFallbackApiKeyResolver(Future<String> Function()? resolver) {
  _fallbackClaudeApiKeyResolver = resolver;
  ClaudeRestClient.instance.clearFailedApiKeys();
}

/// Réinitialise la clé API Anthropic de repli et son résolveur en mémoire.
void resetClaudeFallbackApiKey() {
  _fallbackClaudeApiKey = null;
  _fallbackClaudeApiKeyResolver = null;
  ClaudeRestClient.instance.clearFailedApiKeys();
}

/// Résout la clé API Anthropic de repli configurée en mémoire ou via le résolveur.
Future<String> resolveClaudeFallbackApiKey() async {
  final direct = _fallbackClaudeApiKey;
  if (direct != null && direct.isNotEmpty) {
    return direct;
  }
  final resolver = _fallbackClaudeApiKeyResolver;
  if (resolver != null) {
    final resolved = (await resolver()).trim();
    if (resolved.isNotEmpty) {
      return resolved;
    }
  }
  return '';
}

/// Résout la clé d'API Anthropic en interrogeant dans l'ordre :
/// 1. Les variables déjà chargées dans [dotenv] (`ANTHROPIC_API_KEY`).
/// 2. La clé précédemment résolue et mise en cache en mémoire.
/// 3. Les variables d'environnement système (`Platform.environment['ANTHROPIC_API_KEY']`).
/// 4. La constante de compilation `--dart-define=ANTHROPIC_API_KEY=...`.
/// 5. Les fichiers `env` ou `.env` découverts depuis le répertoire courant,
///    le répertoire de l'exécutable, leurs ancêtres et `~/.super_container_layout`.
Future<String> resolveClaudeApiKey() async {
  if (dotenv.isInitialized) {
    final key = dotenv.env['ANTHROPIC_API_KEY'];
    if (key != null && key.trim().isNotEmpty) {
      final trimmed = key.trim();
      _cachedClaudeApiKey = trimmed;
      return trimmed;
    }
  }

  final cached = _cachedClaudeApiKey;
  if (cached != null && cached.isNotEmpty) {
    _populateDotenvClaudeKey(cached);
    return cached;
  }

  final inFlight = _inFlightClaudeApiKeyResolution;
  if (inFlight != null) {
    return inFlight;
  }

  final future = _discoverClaudeApiKey();
  _inFlightClaudeApiKeyResolution = future;
  try {
    final resolved = await future;
    if (resolved.isNotEmpty) {
      _cachedClaudeApiKey = resolved;
    }
    return resolved;
  } finally {
    if (identical(_inFlightClaudeApiKeyResolution, future)) {
      _inFlightClaudeApiKeyResolution = null;
    }
  }
}

void _populateDotenvClaudeKey(String key) {
  if (!dotenv.isInitialized) {
    dotenv.loadFromString(
      envString: '',
      isOptional: true,
      mergeWith: {'ANTHROPIC_API_KEY': key},
    );
  } else if ((dotenv.env['ANTHROPIC_API_KEY'] ?? '').trim().isEmpty) {
    dotenv.env['ANTHROPIC_API_KEY'] = key;
  }
}

Future<String> _discoverClaudeApiKey() {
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
  return discoverClaudeApiKeyForTesting(
    environment: environment,
    dartDefineKey: _dartDefineClaudeApiKey,
    currentDirectoryPath: currentDir,
    executablePath: executablePath,
    homeDirectoryPath: environment['USERPROFILE'] ?? environment['HOME'],
  );
}

/// Recherche `ANTHROPIC_API_KEY` à partir de sources configurables (exposée pour les tests unitaires).
@visibleForTesting
Future<String> discoverClaudeApiKeyForTesting({
  required Map<String, String> environment,
  String dartDefineKey = '',
  String? currentDirectoryPath,
  String? executablePath,
  String? homeDirectoryPath,
  bool isWeb = kIsWeb,
}) async {
  final envKey = environment['ANTHROPIC_API_KEY'];
  if (envKey != null && envKey.trim().isNotEmpty) {
    final key = envKey.trim();
    _populateDotenvClaudeKey(key);
    return key;
  }

  final definedKey = dartDefineKey.trim();
  if (definedKey.isNotEmpty) {
    _populateDotenvClaudeKey(definedKey);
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
    final key = probe.env['ANTHROPIC_API_KEY'];
    if (key != null && key.trim().isNotEmpty) {
      final existing = dotenv.isInitialized
          ? Map<String, String>.from(dotenv.env)
          : <String, String>{};
      existing.removeWhere(
        (k, v) => k == 'ANTHROPIC_API_KEY' && v.trim().isEmpty,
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

/// Préchauffe silencieusement la connexion Keep-Alive TLS vers l'API Anthropic.
Future<void> warmUpClaude({
  String? systemInstruction,
  String? staticGuide,
  VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
  List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
}) => ClaudeRestClient.instance.warmUp(
  systemInstruction: systemInstruction,
  staticGuide: staticGuide,
  speedMode: speedMode,
  tools: tools,
);

/// Diffuse en flux SSE ([GeminiStreamEvent]) la génération Claude pour [prompt].
Stream<GeminiStreamEvent> streamClaude(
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
}) => ClaudeRestClient.instance.streamGenerate(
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

/// Génère une réponse Claude complète pour [prompt].
Future<String> callClaude(
  String prompt, {
  List<VibeChatAttachment> attachments = const [],
  String? systemInstruction,
  String? staticGuide,
  VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
  VibeCancellationToken? cancellationToken,
}) => ClaudeRestClient.instance.generate(
  prompt,
  attachments: attachments,
  systemInstruction: systemInstruction,
  staticGuide: staticGuide,
  speedMode: speedMode,
  cancellationToken: cancellationToken,
);
