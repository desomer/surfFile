/// Implémentation VM/Desktop utilisant `Isolate.run`.
library;

import 'dart:isolate' show Isolate;

/// Exécute [computation] dans un isolate d'arrière-plan.
Future<T> runInBackgroundIsolate<T>(T Function() computation) =>
    Isolate.run(computation);
