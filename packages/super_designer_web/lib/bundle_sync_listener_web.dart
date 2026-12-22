/// Implémentation Web/WASM de l'abonnement SSE (`EventSource`) aux mises à jour de bundle.
library;

import 'dart:convert';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Handle d'abonnement aux événements SSE du serveur d'aperçu local.
abstract interface class BundleSyncSubscription {
  /// Ferme l'abonnement et libère les ressources associées.
  void cancel();
}

/// Callback invoqué lorsqu'une nouvelle révision du bundle est annoncée.
typedef BundleSyncEventCallback = void Function(int version, bool syncEnabled);

final class _WebBundleSyncSubscription implements BundleSyncSubscription {
  _WebBundleSyncSubscription(this._source, this._listener);

  final web.EventSource _source;
  final web.EventListener _listener;

  @override
  void cancel() {
    _source.removeEventListener('bundle', _listener);
    _source.close();
  }
}

/// Ouvre un flux `EventSource` sur [eventsUri] et notifie [onEvent] à chaque
/// événement `bundle` reçu depuis `UxWebPreviewServer`.
BundleSyncSubscription? listenToBundleEvents(
  Uri eventsUri,
  BundleSyncEventCallback onEvent,
) {
  final source = web.EventSource(eventsUri.toString());
  final listener = ((web.Event rawEvent) {
    if (!rawEvent.isA<web.MessageEvent>()) return;
    final message = rawEvent as web.MessageEvent;
    final data = message.data;
    if (data == null || !data.isA<JSString>()) return;
    final text = (data as JSString).toDart;
    try {
      final decoded = jsonDecode(text);
      if (decoded is! Map) return;
      final version = decoded['version'];
      final syncEnabled = decoded['syncEnabled'];
      if (version is int) {
        onEvent(version, syncEnabled == true);
      } else if (version is num) {
        onEvent(version.toInt(), syncEnabled == true);
      }
    } on Object {
      // Ignore les trames malformées sans interrompre le flux SSE.
    }
  }).toJS;

  source.addEventListener('bundle', listener);
  return _WebBundleSyncSubscription(source, listener);
}
