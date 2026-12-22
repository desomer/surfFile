/// Exécution asynchrone déportée en `Isolate` sur VM/Desktop, ou en microtask sur Web/WASM.
library;

export 'compute_isolate_io.dart'
    if (dart.library.js_interop) 'compute_isolate_web.dart';
