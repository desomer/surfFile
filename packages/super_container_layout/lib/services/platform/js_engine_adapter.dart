/// Abstraction de moteur d'exécution JavaScript synchrone pour les attributs
/// calculés et scripts de comportement (QuickJS via `flutter_js` sur VM/Desktop,
/// moteur JS natif du navigateur via `dart:js_interop` sur Web/WASM).
library;

export 'js_engine_adapter_io.dart'
    if (dart.library.js_interop) 'js_engine_adapter_web.dart';
