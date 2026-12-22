/// Implémentation neutre hors navigateur de l'abonnement SSE aux mises à jour de bundle.
library;

/// Handle d'abonnement aux événements SSE du serveur d'aperçu local.
abstract interface class BundleSyncSubscription {
  /// Ferme l'abonnement et libère les ressources associées.
  void cancel();
}

/// Callback invoqué lorsqu'une nouvelle révision du bundle est annoncée.
typedef BundleSyncEventCallback = void Function(int version, bool syncEnabled);

/// Hors navigateur, aucun `EventSource` DOM n'est ouvert.
BundleSyncSubscription? listenToBundleEvents(
  Uri eventsUri,
  BundleSyncEventCallback onEvent,
) => null;
