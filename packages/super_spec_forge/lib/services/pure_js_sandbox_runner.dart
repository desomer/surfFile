/// Service d'exécution locale sandboxée de code JavaScript pur (ES2022) via
/// QuickJS (`flutter_js` / `QuickJsRuntime2`) avec capture des sorties console
/// (`console.log`, `console.info`, `console.warn`, `console.error`)
/// ([JsSandboxExecutor], [QuickJsSandboxRunner]).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi' as ffi;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_js/flutter_js.dart';

bool _windowsQuickJsBridgeLoaded = false;

/// Précharge de manière opportuniste `quickjs_c_bridge.dll` sur Windows afin
/// que `QuickJsRuntime2` fonctionne aussi bien sous `flutter test` qu'en
/// exécution Desktop Debug/Release.
bool preloadSuperSpecForgeQuickJsBridge({
  List<String> additionalCandidates = const <String>[],
}) {
  if (!Platform.isWindows) return false;
  if (_windowsQuickJsBridgeLoaded) return true;

  final cwd = Directory.current.path;
  final sep = Platform.pathSeparator;
  final candidates = <String>[
    ...additionalCandidates,
    'quickjs_c_bridge.dll',
    '$cwd${sep}build${sep}windows${sep}x64${sep}runner${sep}Debug${sep}quickjs_c_bridge.dll',
    '$cwd${sep}build${sep}windows${sep}x64${sep}runner${sep}Release${sep}quickjs_c_bridge.dll',
    '$cwd${sep}packages${sep}super_spec_forge${sep}build${sep}windows${sep}x64${sep}runner${sep}Debug${sep}quickjs_c_bridge.dll',
    '$cwd${sep}packages${sep}super_spec_forge${sep}build${sep}windows${sep}x64${sep}runner${sep}Release${sep}quickjs_c_bridge.dll',
    '$cwd${sep}packages${sep}super_container_layout${sep}build${sep}windows${sep}x64${sep}runner${sep}Debug${sep}quickjs_c_bridge.dll',
    '$cwd${sep}packages${sep}super_container_layout${sep}build${sep}windows${sep}x64${sep}runner${sep}Release${sep}quickjs_c_bridge.dll',
    '$cwd${sep}packages${sep}super_backend_editor${sep}build${sep}windows${sep}x64${sep}runner${sep}Debug${sep}quickjs_c_bridge.dll',
    '$cwd${sep}packages${sep}super_backend_editor${sep}build${sep}windows${sep}x64${sep}runner${sep}Release${sep}quickjs_c_bridge.dll',
  ];

  for (final candidate in candidates) {
    final trimmed = candidate.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed != 'quickjs_c_bridge.dll' && !File(trimmed).existsSync()) {
      continue;
    }
    try {
      ffi.DynamicLibrary.open(trimmed);
      _windowsQuickJsBridgeLoaded = true;
      return true;
    } catch (_) {
      // Essayer l'emplacement candidat suivant.
    }
  }
  return false;
}

/// Niveau de gravité d'une ligne de sortie console capturée dans la sandbox.
enum JsConsoleLevel {
  /// Sortie standard (`console.log`).
  log('LOG'),

  /// Information (`console.info`).
  info('INFO'),

  /// Avertissement (`console.warn`).
  warn('WARN'),

  /// Erreur (`console.error` / `console.assert`).
  error('ERROR');

  const JsConsoleLevel(this.badgeLabel);

  /// Étiquette courte affichée dans la console.
  final String badgeLabel;

  /// Résout un niveau depuis son nom JSON.
  static JsConsoleLevel fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final level in JsConsoleLevel.values) {
        if (level.name == norm) return level;
      }
    }
    return JsConsoleLevel.log;
  }
}

/// Ligne immuable capturée dans la console de la sandbox QuickJS.
@immutable
class JsConsoleEntry {
  /// Crée une entrée de console.
  const JsConsoleEntry({required this.level, required this.message});

  /// Niveau de log.
  final JsConsoleLevel level;

  /// Texte formaté.
  final String message;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsConsoleEntry &&
          other.level == level &&
          other.message == message;

  @override
  int get hashCode => Object.hash(level, message);
}

/// Résultat immuable d'une exécution dans la sandbox JavaScript QuickJS.
@immutable
class JsSandboxExecutionResult {
  /// Crée un résultat d'exécution sandboxée.
  JsSandboxExecutionResult({
    required this.success,
    List<JsConsoleEntry> logs = const <JsConsoleEntry>[],
    this.returnValue,
    this.errorMessage,
    this.durationMs = 0,
  }) : logs = List<JsConsoleEntry>.unmodifiable(logs);

  /// Indique si le script s'est exécuté sans exception ni erreur de syntaxe.
  final bool success;

  /// Entrées console capturées dans l'ordre d'émission.
  final List<JsConsoleEntry> logs;

  /// Représentation texte optionnelle de la valeur retournée (si non vide).
  final String? returnValue;

  /// Message d'erreur (syntaxe, exception JS ou moteur indisponible) en cas d'échec.
  final String? errorMessage;

  /// Durée totale d'exécution en millisecondes.
  final int durationMs;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is JsSandboxExecutionResult &&
          other.success == success &&
          listEquals(other.logs, logs) &&
          other.returnValue == returnValue &&
          other.errorMessage == errorMessage &&
          other.durationMs == durationMs;

  @override
  int get hashCode => Object.hash(
    success,
    Object.hashAll(logs),
    returnValue,
    errorMessage,
    durationMs,
  );
}

/// Interface abstraite d'exécution locale de code JavaScript pur (injectable en test).
abstract interface class JsSandboxExecutor {
  /// Exécute [code] de façon isolée et retourne ses sorties console et son statut.
  Future<JsSandboxExecutionResult> execute(String code);
}

/// Implémentation QuickJS (`flutter_js` / `QuickJsRuntime2`) de [JsSandboxExecutor].
///
/// Chaque appel à [execute] crée un runtime QuickJS neuf et isolé afin d'éviter
/// toute fuite d'état ou collision de déclarations `class`/`const` entre deux
/// exécutions successives.
class QuickJsSandboxRunner implements JsSandboxExecutor {
  /// Crée un exécuteur QuickJS ; [runtimeFactory] permet d'injecter un runtime
  /// personnalisé dans les tests.
  QuickJsSandboxRunner({this.runtimeFactory});

  /// Fabrique optionnelle de runtime QuickJS (tests).
  final JavascriptRuntime Function()? runtimeFactory;

  /// Normalise les mots-clés ES module (`export default`, `export class`, etc.)
  /// éventuellement présents en début de ligne pour que le script s'exécute
  /// proprement en mode script QuickJS.
  static String normalizeScriptForQuickJs(String source) {
    var result = source.replaceAll('\r\n', '\n');
    result = result.replaceAllMapped(
      RegExp(
        r'^([ \t]*)export\s+default\s+(?=(?:async\s+)?function\b|class\b)',
        multiLine: true,
      ),
      (m) => m.group(1)!,
    );
    result = result.replaceAllMapped(
      RegExp(
        r'^([ \t]*)export\s+(?=(?:async\s+)?function\b|class\b|const\b|let\b|var\b)',
        multiLine: true,
      ),
      (m) => m.group(1)!,
    );
    result = result.replaceAllMapped(
      RegExp(r'^[ \t]*export\s*\{[^}]*\}\s*;?[ \t]*$', multiLine: true),
      (_) => '',
    );
    return result;
  }

  /// Construit le script enveloppe QuickJS capturant `console.*`, les erreurs
  /// et une éventuelle valeur de retour.
  static String buildSandboxWrapper(String userCode) {
    final normalized = normalizeScriptForQuickJs(userCode);
    final encodedCode = jsonEncode(normalized);
    return '''
(function() {
  const __logs = [];
  function __formatArg(arg) {
    if (arg === undefined) return 'undefined';
    if (arg === null) return 'null';
    if (typeof arg === 'string') return arg;
    if (arg instanceof Error) {
      return arg.stack ? String(arg.stack) : (arg.name + ': ' + arg.message);
    }
    if (typeof arg === 'object') {
      try {
        return JSON.stringify(arg, null, 2);
      } catch (_) {
        return String(arg);
      }
    }
    return String(arg);
  }
  function __pushLog(level, args) {
    const parts = [];
    for (let i = 0; i < args.length; i++) {
      parts.push(__formatArg(args[i]));
    }
    __logs.push({ level: level, message: parts.join(' ') });
  }
  const __sandboxConsole = {
    log: function() { __pushLog('log', arguments); },
    info: function() { __pushLog('info', arguments); },
    warn: function() { __pushLog('warn', arguments); },
    error: function() { __pushLog('error', arguments); },
    debug: function() { __pushLog('info', arguments); },
    assert: function(cond) {
      if (!cond) {
        const rest = Array.prototype.slice.call(arguments, 1);
        __pushLog('error', rest.length ? ['Assertion failed:'].concat(rest) : ['Assertion failed']);
      }
    },
    clear: function() { __logs.length = 0; }
  };
  const __prevConsole = globalThis.console;
  globalThis.console = __sandboxConsole;
  try {
    const __runner = new Function('console', $encodedCode);
    const __ret = __runner(__sandboxConsole);
    let __retText = null;
    if (__ret !== undefined) {
      __retText = __formatArg(__ret);
    }
    return JSON.stringify({
      ok: true,
      logs: __logs,
      returnValue: __retText
    });
  } catch (err) {
    const msg = err && err.stack
      ? (err.name ? err.name + ': ' + err.message + '\\n' + err.stack : String(err.stack))
      : String(err);
    return JSON.stringify({
      ok: false,
      logs: __logs,
      error: msg
    });
  } finally {
    globalThis.console = __prevConsole;
  }
})();
''';
  }

  @override
  Future<JsSandboxExecutionResult> execute(String code) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty) {
      return JsSandboxExecutionResult(
        success: false,
        errorMessage: 'Aucun code JavaScript à exécuter.',
      );
    }

    final watch = Stopwatch()..start();
    JavascriptRuntime? runtime;
    try {
      if (runtimeFactory != null) {
        runtime = runtimeFactory!();
      } else {
        preloadSuperSpecForgeQuickJsBridge();
        runtime = QuickJsRuntime2();
      }

      final evalResult = runtime.evaluate(buildSandboxWrapper(code));
      watch.stop();

      if (evalResult.isError) {
        return JsSandboxExecutionResult(
          success: false,
          errorMessage: evalResult.stringResult.trim().isEmpty
              ? 'Erreur d’exécution QuickJS.'
              : evalResult.stringResult.trim(),
          durationMs: watch.elapsedMilliseconds,
        );
      }

      final rawPayload = evalResult.stringResult.trim();
      final decoded = jsonDecode(rawPayload);
      if (decoded is! Map) {
        return JsSandboxExecutionResult(
          success: true,
          returnValue: rawPayload.isEmpty ? null : rawPayload,
          durationMs: watch.elapsedMilliseconds,
        );
      }

      final rawLogs = decoded['logs'];
      final logs = <JsConsoleEntry>[
        if (rawLogs is List)
          for (final entry in rawLogs)
            if (entry is Map)
              JsConsoleEntry(
                level: JsConsoleLevel.fromJson(entry['level']),
                message: (entry['message'] ?? '').toString(),
              ),
      ];

      final ok = decoded['ok'] == true;
      final returnVal = decoded['returnValue']?.toString();
      final errorText = decoded['error']?.toString();

      return JsSandboxExecutionResult(
        success: ok,
        logs: logs,
        returnValue: returnVal != null && returnVal.isNotEmpty
            ? returnVal
            : null,
        errorMessage: ok
            ? null
            : (errorText?.trim().isNotEmpty == true
                  ? errorText!.trim()
                  : 'Erreur d’exécution JavaScript.'),
        durationMs: watch.elapsedMilliseconds,
      );
    } on Object catch (err) {
      watch.stop();
      return JsSandboxExecutionResult(
        success: false,
        errorMessage: 'Impossible d’exécuter dans QuickJS : $err',
        durationMs: watch.elapsedMilliseconds,
      );
    } finally {
      try {
        runtime?.dispose();
      } catch (_) {}
    }
  }
}
