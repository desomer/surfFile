/// Implémentation VM/Desktop du moteur JS s'appuyant sur `flutter_js` (QuickJS).
library;

import 'package:flutter_js/flutter_js.dart';

export 'package:flutter_js/flutter_js.dart'
    show JavascriptRuntime, JsEvalResult, QuickJsRuntime2;

/// Résultat normalisé d'une évaluation JavaScript.
typedef JsEngineEvalResult = ({
  String stringResult,
  bool isError,
  Object? rawResult,
});

/// Interface minimale d'un runtime JavaScript synchrone.
abstract interface class JsEngineRuntime {
  /// Évalue le script [code] et retourne sa sortie texte ou l'erreur.
  JsEngineEvalResult evaluate(String code);

  /// Libère les ressources associées au runtime.
  void dispose();
}

/// Adaptateur exposant un [JavascriptRuntime] `flutter_js` comme [JsEngineRuntime].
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

/// Crée le runtime JS par défaut sur VM/Desktop ([QuickJsRuntime2]).
JsEngineRuntime createDefaultJsEngineRuntime() =>
    FlutterJsEngineRuntime(QuickJsRuntime2());
