/// Implémentation Web/WASM exécutant [computation] en microtask (sans `dart:isolate`).
library;

/// Exécute [computation] de manière asynchrone sur Web/WASM.
Future<T> runInBackgroundIsolate<T>(T Function() computation) =>
    Future<T>.microtask(computation);
