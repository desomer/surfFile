/// Façade multi-plateforme du pont d'intégration `super_backend` / datasources.
///
/// Expose l'implémentation SQLite complète sur VM/Desktop et un substitut neutre
/// sans dépendance `super_backend`/`sqlite3` sur Web/WASM.
library;

export 'super_backend_datasource_bridge_io.dart'
    if (dart.library.js_interop) 'super_backend_datasource_bridge_web.dart';
