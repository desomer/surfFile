/// Abonnement multi-plateforme aux événements SSE de synchronisation de bundle
/// (`GET /api/app/events`).
library;

export 'bundle_sync_listener_io.dart'
    if (dart.library.js_interop) 'bundle_sync_listener_web.dart';
