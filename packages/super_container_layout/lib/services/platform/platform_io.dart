/// Façade multi-plateforme pour les types d'entrées/sorties (`dart:io` sur VM/Desktop,
/// équivalents mémoire sans `dart:io` sur Web/WASM).
library;

export 'platform_io_native.dart'
    if (dart.library.js_interop) 'platform_io_web.dart';
