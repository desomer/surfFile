/// Client sous-processus pour la CLI locale Claude Code (`claude -p`)
/// ([ClaudeCliClient], [ClaudeCliProcessRunner], [ClaudeCliAvailability]).
///
/// Permet d'exploiter un abonnement Claude Pro/Max via la CLI `claude` locale
/// en mode non-interactif (`--output-format stream-json`), avec envoi du
/// contexte via `stdin` (sans limite de ligne de commande Windows) et support
/// du protocole JSON `"toolCalls"`.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, immutable, kIsWeb;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'gemini_rest_client.dart';
import 'vibe_app_tools.dart';
import 'vibe_chat_attachment.dart';

/// Résultat synchrone d'une commande courte exécutée sur la CLI Claude Code.
@immutable
class ClaudeCliCommandResult {
  /// Crée un résultat de commande CLI.
  const ClaudeCliCommandResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
  });

  /// Code de sortie du processus (`0` en cas de succès).
  final int exitCode;

  /// Sortie standard décodée en UTF-8.
  final String stdout;

  /// Sortie d'erreur décodée en UTF-8.
  final String stderr;
}

/// Session de processus en streaming lancée par [ClaudeCliProcessRunner.start].
abstract interface class ClaudeCliProcessSession {
  /// Flux brut d'octets de la sortie standard (`stdout`).
  Stream<List<int>> get stdout;

  /// Flux brut d'octets de la sortie d'erreur (`stderr`).
  Stream<List<int>> get stderr;

  /// Code de sortie final du processus.
  Future<int> get exitCode;

  /// Termine le processus en cours (utilisé lors d'une annulation utilisateur).
  Future<void> kill();
}

/// Abstraction injectable d'exécution de la CLI `claude` (mockable en tests).
abstract interface class ClaudeCliProcessRunner {
  /// Exécute une commande rapide (ex. `claude --version`) avec délai maximal.
  Future<ClaudeCliCommandResult> run(
    String executable,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 5),
  });

  /// Démarre une session `claude -p` en streaming et écrit [stdinText] sur `stdin`.
  Future<ClaudeCliProcessSession> start(
    String executable,
    List<String> arguments, {
    required String stdinText,
  });
}

class _DartIoClaudeCliSession implements ClaudeCliProcessSession {
  _DartIoClaudeCliSession(this._process);

  final Process _process;

  @override
  Stream<List<int>> get stdout => _process.stdout;

  @override
  Stream<List<int>> get stderr => _process.stderr;

  @override
  Future<int> get exitCode => _process.exitCode;

  @override
  Future<void> kill() async {
    try {
      _process.kill(ProcessSignal.sigterm);
    } catch (_) {}
  }
}

/// Implémentation `dart:io` de [ClaudeCliProcessRunner].
class DartIoClaudeCliProcessRunner implements ClaudeCliProcessRunner {
  /// Crée le lanceur de processus `dart:io`.
  const DartIoClaudeCliProcessRunner();

  static bool _shouldRunInShell(String executable) =>
      Platform.isWindows && !executable.toLowerCase().endsWith('.exe');

  @override
  Future<ClaudeCliCommandResult> run(
    String executable,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 5),
  }) async {
    final result = await Process.run(
      executable,
      arguments,
      runInShell: _shouldRunInShell(executable),
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    ).timeout(timeout);
    return ClaudeCliCommandResult(
      exitCode: result.exitCode,
      stdout: (result.stdout ?? '').toString(),
      stderr: (result.stderr ?? '').toString(),
    );
  }

  @override
  Future<ClaudeCliProcessSession> start(
    String executable,
    List<String> arguments, {
    required String stdinText,
  }) async {
    final process = await Process.start(
      executable,
      arguments,
      runInShell: _shouldRunInShell(executable),
    );
    process.stdin.write(stdinText);
    await process.stdin.close();
    return _DartIoClaudeCliSession(process);
  }
}

/// État de disponibilité de la CLI locale Claude Code sur la machine.
@immutable
class ClaudeCliAvailability {
  /// Crée un diagnostic de disponibilité CLI.
  const ClaudeCliAvailability({
    required this.isAvailable,
    required this.executable,
    this.version = '',
    this.errorMessage = '',
  });

  /// Vrai lorsque le binaire `claude` répond à `--version` avec succès.
  final bool isAvailable;

  /// Chemin ou commande résolue pour le binaire `claude`.
  final String executable;

  /// Version renvoyée par `claude --version` (le cas échéant).
  final String version;

  /// Raison de l'indisponibilité lorsque [isAvailable] vaut `false`.
  final String errorMessage;
}

/// Client pilotant la CLI locale Claude Code (`claude -p --output-format stream-json`).
class ClaudeCliClient {
  /// Crée un client CLI Claude Code (avec runner injectable pour les tests).
  ClaudeCliClient({
    ClaudeCliProcessRunner? processRunner,
    String Function()? executableResolver,
  }) : _processRunner = processRunner ?? const DartIoClaudeCliProcessRunner(),
       _executableResolver = executableResolver ?? defaultExecutableResolver;

  /// Instance singleton partagée par défaut.
  static final ClaudeCliClient instance = ClaudeCliClient();

  /// Chemin personnalisé en mémoire (optionnel) vers le binaire `claude`.
  static String? _configuredExecutablePath;

  /// Définit le chemin personnalisé vers le binaire `claude` (`null` ou vide = `claude` du PATH).
  static void setConfiguredExecutablePath(String? path) {
    final trimmed = path?.trim();
    _configuredExecutablePath =
        (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  /// Retourne le chemin personnalisé configuré en mémoire, ou `null`.
  static String? get configuredExecutablePath => _configuredExecutablePath;

  /// Résout la commande ou le chemin vers la CLI `claude`.
  static String defaultExecutableResolver() {
    final configured = _configuredExecutablePath;
    if (configured != null && configured.isNotEmpty) {
      return configured;
    }
    if (dotenv.isInitialized) {
      final fromDotenv = dotenv.env['CLAUDE_CLI_PATH']?.trim();
      if (fromDotenv != null && fromDotenv.isNotEmpty) {
        return fromDotenv;
      }
    }
    if (!kIsWeb) {
      final fromEnv = Platform.environment['CLAUDE_CLI_PATH']?.trim();
      if (fromEnv != null && fromEnv.isNotEmpty) {
        return fromEnv;
      }
    }
    return 'claude';
  }

  final ClaudeCliProcessRunner _processRunner;
  final String Function() _executableResolver;

  /// Résout le nom de modèle Claude CLI associé à [speedMode].
  static String resolveModel(VibeAiSpeedMode speedMode) {
    if (dotenv.isInitialized) {
      final override = dotenv.env['CLAUDE_CLI_MODEL']?.trim();
      if (override != null && override.isNotEmpty) {
        return override;
      }
    }
    return switch (speedMode) {
      VibeAiSpeedMode.ultraFast => 'claude-haiku-4-5',
      VibeAiSpeedMode.fast || VibeAiSpeedMode.reasoning => 'claude-sonnet-4-6',
    };
  }

  /// Vérifie si la CLI `claude` est installée et exécutable sur ce poste.
  Future<ClaudeCliAvailability> detectAvailability({
    String? executableOverride,
  }) async {
    if (kIsWeb) {
      return const ClaudeCliAvailability(
        isAvailable: false,
        executable: 'claude',
        errorMessage: 'CLI non disponible sur le Web.',
      );
    }
    final exe = (executableOverride ?? _executableResolver()).trim();
    final targetExe = exe.isEmpty ? 'claude' : exe;
    try {
      final res = await _processRunner.run(targetExe, const ['--version']);
      if (res.exitCode == 0) {
        return ClaudeCliAvailability(
          isAvailable: true,
          executable: targetExe,
          version: res.stdout.trim(),
        );
      }
      final err = res.stderr.trim().isNotEmpty
          ? res.stderr.trim()
          : res.stdout.trim();
      return ClaudeCliAvailability(
        isAvailable: false,
        executable: targetExe,
        errorMessage: err.isEmpty ? 'Code sortie ${res.exitCode}' : err,
      );
    } catch (error) {
      return ClaudeCliAvailability(
        isAvailable: false,
        executable: targetExe,
        errorMessage: error.toString(),
      );
    }
  }

  /// Diffuse en flux NDJSON ([GeminiStreamEvent]) la génération via `claude -p`.
  Stream<GeminiStreamEvent> streamGenerate(
    String prompt, {
    String? systemInstruction,
    String? staticGuide,
    List<VibeChatAttachment> attachments = const [],
    List<VibeChatAttachment> cachedAttachments = const [],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    bool enforceJsonResponse = true,
    VibeCancellationToken? cancellationToken,
  }) {
    late final StreamController<GeminiStreamEvent> controller;
    ClaudeCliProcessSession? activeSession;
    StreamSubscription<String>? stdoutSub;
    StreamSubscription<String>? stderrSub;
    void Function()? removeCancelListener;
    var consumerCancelled = false;

    void abortWithCancellation() {
      if (controller.isClosed) return;
      unawaited(stdoutSub?.cancel() ?? Future<void>.value());
      unawaited(stderrSub?.cancel() ?? Future<void>.value());
      unawaited(activeSession?.kill() ?? Future<void>.value());
      if (!consumerCancelled) {
        controller.addError(const VibeCancelledException());
      }
      unawaited(controller.close());
    }

    Future<void> drive() async {
      Directory? tempAttachDir;
      try {
        if (kIsWeb) {
          throw Exception('Claude Code CLI non supportée sur le Web.');
        }
        cancellationToken?.throwIfCancelled();

        final exe = _executableResolver().trim();
        final targetExe = exe.isEmpty ? 'claude' : exe;
        final model = resolveModel(speedMode);

        final allAttachments = <VibeChatAttachment>[
          ...attachments,
          ...cachedAttachments,
        ];
        final imagePaths = <String>[];
        if (allAttachments.any((a) => a.isImage)) {
          tempAttachDir = await Directory.systemTemp.createTemp(
            'claude_cli_att_',
          );
          var idx = 0;
          for (final a in allAttachments) {
            if (!a.isImage) continue;
            final safeName = a.name.replaceAll(
              RegExp(r'[^A-Za-z0-9._-]'),
              '_',
            );
            final file = File(
              '${tempAttachDir.path}${Platform.pathSeparator}${idx++}_$safeName',
            );
            await file.writeAsBytes(a.bytes, flush: true);
            imagePaths.add(file.path);
          }
        }

        final stdinPayload = buildStdinPrompt(
          prompt: prompt,
          systemInstruction: systemInstruction,
          staticGuide: staticGuide,
          attachments: allAttachments,
          imagePaths: imagePaths,
          tools: tools,
          enforceJsonResponse: enforceJsonResponse,
        );

        final args = <String>[
          '-p',
          '--output-format',
          'stream-json',
          '--verbose',
          '--include-partial-messages',
          '--tools',
          '',
          '--model',
          model,
        ];

        final totalStopwatch = Stopwatch()..start();
        final session = await _processRunner.start(
          targetExe,
          args,
          stdinText: stdinPayload,
        );
        activeSession = session;
        if (cancellationToken?.isCancelled == true || consumerCancelled) {
          await session.kill();
          throw const VibeCancelledException();
        }

        final stderrBuffer = StringBuffer();
        stderrSub = utf8.decoder
            .bind(session.stderr)
            .transform(const LineSplitter())
            .listen(
              (line) {
                if (line.trim().isNotEmpty) {
                  stderrBuffer.writeln(line);
                }
              },
              onError: (_) {},
            );

        final accumulatedBuffer = StringBuffer();
        var sawPartialStream = false;
        String? resultErrorMessage;
        int? ttftMs;
        var resolvedModel = model;
        var inputTokens = 0;
        var cacheReadTokens = 0;
        var cacheWriteTokens = 0;
        var outputTokens = 0;
        double? reportedCostUsd;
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
                reportedCostUsd: reportedCostUsd,
              )
            : null;

        void absorbAnthropicUsage(Map<Object?, Object?> usage) {
          hasUsageData = true;
          final inp = (usage['input_tokens'] as num?)?.toInt();
          if (inp != null && inp >= 0) inputTokens = inp;
          final cacheRead =
              (usage['cache_read_input_tokens'] as num?)?.toInt();
          if (cacheRead != null && cacheRead >= 0) cacheReadTokens = cacheRead;
          final cacheWrite =
              (usage['cache_creation_input_tokens'] as num?)?.toInt();
          if (cacheWrite != null && cacheWrite >= 0) {
            cacheWriteTokens = cacheWrite;
          }
          final out = (usage['output_tokens'] as num?)?.toInt();
          if (out != null && out >= 0) outputTokens = out;
        }

        final stdoutDone = Completer<void>();
        stdoutSub = utf8.decoder
            .bind(session.stdout)
            .transform(const LineSplitter())
            .listen(
              (rawLine) {
                if (cancellationToken?.isCancelled == true ||
                    consumerCancelled ||
                    controller.isClosed) {
                  return;
                }
                final line = rawLine.trim();
                if (line.isEmpty) return;

                final Object? decoded;
                try {
                  decoded = jsonDecode(line);
                } on FormatException {
                  return;
                }
                if (decoded is! Map<String, dynamic>) return;

                final type = decoded['type']?.toString() ?? '';
                if (type == 'stream_event') {
                  final ev = decoded['event'];
                  if (ev is Map) {
                    final evType = ev['type']?.toString() ?? '';
                    if (evType == 'message_start') {
                      final message = ev['message'];
                      if (message is Map) {
                        final rawModel =
                            message['model']?.toString().trim() ?? '';
                        if (rawModel.isNotEmpty) resolvedModel = rawModel;
                        if (message['usage'] is Map) {
                          absorbAnthropicUsage(
                            message['usage'] as Map<Object?, Object?>,
                          );
                        }
                      }
                    } else if (evType == 'message_delta') {
                      if (ev['usage'] is Map) {
                        absorbAnthropicUsage(
                          ev['usage'] as Map<Object?, Object?>,
                        );
                      }
                    } else if (evType == 'content_block_delta') {
                      final delta = ev['delta'];
                      if (delta is Map && delta['type'] == 'text_delta') {
                        final text = delta['text']?.toString() ?? '';
                        if (text.isNotEmpty) {
                          sawPartialStream = true;
                          ttftMs ??= totalStopwatch.elapsedMilliseconds;
                          accumulatedBuffer.write(text);
                          controller.add(
                            GeminiStreamEvent(
                              deltaText: text,
                              accumulatedText: accumulatedBuffer.toString(),
                              isDone: false,
                              usedContextCache: cacheReadTokens > 0,
                              liveUsage: buildLiveUsage(),
                            ),
                          );
                        }
                      }
                    }
                  }
                } else if (type == 'assistant' && !sawPartialStream) {
                  final message = decoded['message'];
                  if (message is Map && message['content'] is List) {
                    final buf = StringBuffer();
                    for (final block in message['content'] as List) {
                      if (block is Map && block['type'] == 'text') {
                        buf.write(block['text']?.toString() ?? '');
                      }
                    }
                    final full = buf.toString();
                    final existing = accumulatedBuffer.toString();
                    if (full.length > existing.length &&
                        full.startsWith(existing)) {
                      final delta = full.substring(existing.length);
                      ttftMs ??= totalStopwatch.elapsedMilliseconds;
                      accumulatedBuffer.write(delta);
                      controller.add(
                        GeminiStreamEvent(
                          deltaText: delta,
                          accumulatedText: accumulatedBuffer.toString(),
                          isDone: false,
                          usedContextCache: false,
                        ),
                      );
                    }
                  }
                } else if (type == 'result') {
                  if (decoded['usage'] is Map) {
                    absorbAnthropicUsage(
                      decoded['usage'] as Map<Object?, Object?>,
                    );
                  }
                  final costNum =
                      decoded['total_cost_usd'] ?? decoded['cost_usd'];
                  if (costNum is num && costNum.isFinite && costNum >= 0) {
                    reportedCostUsd = costNum.toDouble();
                    hasUsageData = true;
                  }
                  if (decoded['modelUsage'] is Map) {
                    final mu = decoded['modelUsage'] as Map;
                    if (mu.keys.length == 1) {
                      final key = mu.keys.first.toString().trim();
                      if (key.isNotEmpty) resolvedModel = key;
                    }
                  }
                  final isErr = decoded['is_error'] == true;
                  final resText = decoded['result']?.toString() ?? '';
                  if (isErr) {
                    resultErrorMessage = resText.trim().isNotEmpty
                        ? resText.trim()
                        : 'Erreur Claude Code CLI';
                  } else if (accumulatedBuffer.isEmpty && resText.isNotEmpty) {
                    ttftMs ??= totalStopwatch.elapsedMilliseconds;
                    accumulatedBuffer.write(resText);
                    controller.add(
                      GeminiStreamEvent(
                        deltaText: resText,
                        accumulatedText: accumulatedBuffer.toString(),
                        isDone: false,
                        usedContextCache: false,
                      ),
                    );
                  }
                } else if (type == 'error') {
                  final err = decoded['error'];
                  resultErrorMessage = err is Map
                      ? (err['message']?.toString() ?? 'Erreur Claude Code CLI')
                      : decoded['message']?.toString() ??
                            'Erreur Claude Code CLI';
                }
              },
              onError: (Object error, StackTrace stackTrace) {
                if (!stdoutDone.isCompleted) {
                  stdoutDone.completeError(error, stackTrace);
                }
              },
              onDone: () {
                if (!stdoutDone.isCompleted) {
                  stdoutDone.complete();
                }
              },
              cancelOnError: true,
            );

        await stdoutDone.future;
        final exitCode = await session.exitCode;
        await stderrSub?.cancel();
        stdoutSub = null;
        stderrSub = null;
        activeSession = null;

        cancellationToken?.throwIfCancelled();
        if (consumerCancelled || controller.isClosed) return;

        if (resultErrorMessage != null) {
          throw GeminiApiException(
            statusCode: exitCode == 0 ? 500 : exitCode,
            message: resultErrorMessage!,
            responseBody: stderrBuffer.toString().trim(),
          );
        }
        if (exitCode != 0 && accumulatedBuffer.isEmpty) {
          final stderrText = stderrBuffer.toString().trim();
          throw GeminiApiException(
            statusCode: exitCode,
            message: stderrText.isNotEmpty
                ? stderrText
                : 'Claude Code CLI a quitté avec le code $exitCode.',
            responseBody: stderrText,
          );
        }

        totalStopwatch.stop();
        debugPrint(
          '[Vibe IA][Claude CLI] $model (${speedMode.name}) terminé — '
          'TTFT: ${ttftMs ?? totalStopwatch.elapsedMilliseconds} ms, '
          'total: ${totalStopwatch.elapsedMilliseconds} ms.',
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
                reportedCostUsd: reportedCostUsd,
              )
            : null;

        controller.add(
          GeminiStreamEvent(
            deltaText: '',
            accumulatedText: accumulatedBuffer.toString(),
            isDone: true,
            usedContextCache: cacheReadTokens > 0,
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
        if (tempAttachDir != null) {
          try {
            await tempAttachDir.delete(recursive: true);
          } catch (_) {}
        }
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
        await stdoutSub?.cancel();
        await stderrSub?.cancel();
        await activeSession?.kill();
      },
    );

    return controller.stream;
  }

  /// Assemble le contexte complet transmis sur `stdin` à `claude -p`.
  static String buildStdinPrompt({
    required String prompt,
    String? systemInstruction,
    String? staticGuide,
    List<VibeChatAttachment> attachments = const [],
    List<String> imagePaths = const [],
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    bool enforceJsonResponse = true,
  }) {
    final buf = StringBuffer();
    if (systemInstruction != null && systemInstruction.trim().isNotEmpty) {
      buf
        ..writeln('=== INSTRUCTIONS SYSTÈME ===')
        ..writeln(systemInstruction.trim())
        ..writeln();
    }
    if (staticGuide != null && staticGuide.trim().isNotEmpty) {
      buf
        ..writeln('=== GUIDE DE MODÉLISATION DE RÉFÉRENCE ===')
        ..writeln(staticGuide.trim())
        ..writeln();
    }
    if (tools.isNotEmpty) {
      buf
        ..writeln('=== APPELS D\'OUTILS VIA PROTOCOLE JSON ===')
        ..writeln(
          'Les outils natifs shell/fichiers sont désactivés. Si tu dois appeler un ou plusieurs outils déclarés ci-dessous, réponds uniquement par un JSON de la forme {"message":"Consultation des outils…","toolCalls":[{"name":"<nom_outil>","arguments":{...}}]} sans autre patch.',
        )
        ..writeln(
          jsonEncode([
            for (final t in tools)
              <String, Object?>{
                'name': t.name,
                'description': t.description,
                'parameters': t.parametersSchema,
              },
          ]),
        )
        ..writeln();
    }
    if (enforceJsonResponse && tools.isEmpty) {
      buf
        ..writeln('=== FORMAT DE SORTIE OBLIGATOIRE ===')
        ..writeln(
          'Réponds exclusivement par un objet JSON valide, sans texte hors JSON.',
        )
        ..writeln();
    }
    for (final a in attachments) {
      if (a.isText && !prompt.contains(a.textContent!)) {
        buf
          ..writeln('=== FICHIER JOINT : ${a.name} (${a.mimeType}) ===')
          ..writeln(a.textContent)
          ..writeln();
      }
    }
    if (imagePaths.isNotEmpty) {
      buf.writeln('=== IMAGES JOINTES ===');
      for (final p in imagePaths) {
        buf.writeln('- $p');
      }
      buf.writeln();
    }
    buf
      ..writeln('=== DEMANDE UTILISATEUR ===')
      ..writeln(prompt);
    return buf.toString();
  }
}
