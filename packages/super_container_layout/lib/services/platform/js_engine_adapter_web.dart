/// Implémentation Web/WASM du moteur JS utilisant directement le moteur JavaScript
/// du navigateur via `dart:js_interop` (sans `flutter_js` ni FFI).
library;

import 'dart:js_interop';

@JS('eval')
external JSAny? _jsEval(JSString code);

/// Résultat normalisé d'une évaluation JavaScript.
typedef JsEngineEvalResult = ({
  String stringResult,
  bool isError,
  Object? rawResult,
});

/// Substitut de type compatible sur Web pour le paramètre optionnel `runtimeFactory`.
abstract class JavascriptRuntime {
  /// Évalue le script [code].
  JsEvalResult evaluate(String code);

  /// Libère le runtime.
  void dispose();
}

/// Substitut de résultat d'évaluation compatible sur Web.
class JsEvalResult {
  /// Crée un résultat d'évaluation.
  const JsEvalResult(
    this.stringResult, {
    this.isError = false,
    this.rawResult,
  });

  /// Sortie textuelle.
  final String stringResult;

  /// Vrai si l'évaluation a échoué.
  final bool isError;

  /// Valeur brute éventuelle.
  final Object? rawResult;
}

/// Interface minimale d'un runtime JavaScript synchrone.
abstract interface class JsEngineRuntime {
  /// Évalue le script [code] et retourne sa sortie texte ou l'erreur.
  JsEngineEvalResult evaluate(String code);

  /// Libère les ressources associées au runtime.
  void dispose();
}

/// Adaptateur compatible Web encapsulant un [JavascriptRuntime] injecté.
class FlutterJsEngineRuntime implements JsEngineRuntime {
  /// Encapsule [runtime].
  FlutterJsEngineRuntime(this._runtime);

  final JavascriptRuntime _runtime;

  @override
  JsEngineEvalResult evaluate(String code) {
    final result = _runtime.evaluate(code);
    return (
      stringResult: result.stringResult,
      isError: result.isError,
      rawResult: result.rawResult,
    );
  }

  @override
  void dispose() => _runtime.dispose();
}

/// Runtime JS navigateur natif s'appuyant sur `globalThis.eval`.
class BrowserJsEngineRuntime implements JsEngineRuntime {
  bool _disposed = false;

  @override
  JsEngineEvalResult evaluate(String code) {
    if (_disposed) {
      return (
        stringResult: 'Le runtime JavaScript est fermé.',
        isError: true,
        rawResult: null,
      );
    }
    try {
      final result = _jsEval(code.toJS);
      if (result.isUndefinedOrNull) {
        return (stringResult: '', isError: false, rawResult: null);
      }
      if (result.isA<JSString>()) {
        final str = (result as JSString).toDart;
        return (stringResult: str, isError: false, rawResult: str);
      }
      final dartValue = result.dartify();
      return (
        stringResult: dartValue == null ? '' : dartValue.toString(),
        isError: false,
        rawResult: dartValue,
      );
    } on Object catch (error) {
      return (
        stringResult: error.toString(),
        isError: true,
        rawResult: error,
      );
    }
  }

  @override
  void dispose() {
    _disposed = true;
  }
}

/// Crée le runtime JS par défaut sur Web/WASM ([BrowserJsEngineRuntime]).
JsEngineRuntime createDefaultJsEngineRuntime() => BrowserJsEngineRuntime();
