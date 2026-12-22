/// Substitut Web/WASM du pont `super_backend` (aucun accès SQLite ni `super_backend` sur Web).
library;

import '../../models/datasources/datasource_config.dart';
import '../providers/data_provider_http_transport.dart';
import '../repositories/json_repository_store.dart';

/// Substitut Web indisponible pour `SuperBackendException`.
class SuperBackendException implements Exception {
  /// Crée une exception backend.
  const SuperBackendException(this.message);

  /// Message d'erreur.
  final String message;

  @override
  String toString() => 'SuperBackendException: $message';
}

/// Substitut Web indisponible pour `ScrudDatasourceBlueprint`.
class ScrudDatasourceBlueprint {
  /// Crée un descripteur factice sur Web.
  const ScrudDatasourceBlueprint({
    required this.datasourceId,
    required this.collection,
    this.label = '',
    this.keyPath = 'id',
    this.listTarget,
    this.detailTarget,
    this.stateTarget,
    this.searchFilterRepositoryId,
    this.formRepositoryId,
    this.pageSize = 20,
    this.sortFields = const <String>[],
    this.mergeUpdates = true,
  });

  /// Identifiant de la datasource.
  final String datasourceId;

  /// Nom de collection.
  final String collection;

  /// Libellé.
  final String label;

  /// Clé primaire.
  final String keyPath;

  /// Cible liste.
  final Object? listTarget;

  /// Cible détail.
  final Object? detailTarget;

  /// Cible état.
  final Object? stateTarget;

  /// Filtre de recherche.
  final String? searchFilterRepositoryId;

  /// Repository formulaire.
  final String? formRepositoryId;

  /// Taille de page.
  final int pageSize;

  /// Champs de tri.
  final List<String> sortFields;

  /// Fusion des mises à jour.
  final bool mergeUpdates;
}

/// Substitut Web indisponible pour `CollectionStore`.
abstract class CollectionStore {}

/// Substitut Web indisponible pour `SqliteCollectionStore`.
class SqliteCollectionStore implements CollectionStore {
  /// Non supporté sur Web/WASM.
  SqliteCollectionStore(String path) {
    throw UnsupportedError('SqliteCollectionStore est indisponible sur Web.');
  }
}

/// Substitut Web indisponible pour `SuperBackend`.
class SuperBackend {
  /// Non supporté sur Web/WASM.
  SuperBackend({required CollectionStore store}) {
    throw UnsupportedError('SuperBackend est indisponible sur Web.');
  }

  /// Initialisation sans effet sur Web.
  Future<void> init() async {}

  /// Liste vide de collections sur Web.
  Future<List<String>> listCollections() async => const <String>[];

  /// Retourne `0` sur Web.
  Future<int> count(String collection) async => 0;

  /// Retourne `0` sur Web.
  Future<int> clearCollection(String collection) async => 0;

  /// Ferme l'instance (sans effet sur Web).
  Future<void> close() async {}
}

/// Substitut Web indisponible pour `SuperBackendHttpTransport`.
class SuperBackendHttpTransport extends DataProviderHttpTransport {
  /// Crée un transport de repli sans routeur `super_backend`.
  SuperBackendHttpTransport({DataProviderHttpTransport? fallback})
    : _fallback = fallback ?? createDefaultDataProviderHttpTransport();

  final DataProviderHttpTransport _fallback;

  @override
  Future<DataProviderHttpResponse> send(DataProviderHttpRequest request) =>
      _fallback.send(request);

  @override
  void close({bool force = false}) => _fallback.close(force: force);
}

/// Substitut Web du pont `SuperBackendDatasourceBridge` (sans effet sur Web).
class SuperBackendDatasourceBridge {
  /// Crée un pont inactif sur Web.
  SuperBackendDatasourceBridge({
    required this.backend,
    required this.store,
  });

  /// Instance backend (non utilisée sur Web).
  final SuperBackend backend;

  /// Store cible.
  final JsonRepositoryStore store;

  /// Retourne toujours `null` sur Web.
  static String? collectionFromUrl(String url) => null;

  /// Sans effet sur Web : aucun transport `super_backend` n'est installé.
  void installHttpTransport({DataProviderHttpTransport? fallback}) {}

  /// Non supporté sur Web.
  Future<DatasourceConfig> saveEditorDatasource(
    ScrudDatasourceBlueprint blueprint,
  ) => throw UnsupportedError('SuperBackend est indisponible sur Web.');

  /// Non supporté sur Web.
  Future<DatasourceConfig> saveEditorProviders(
    ScrudDatasourceBlueprint blueprint,
  ) => throw UnsupportedError('SuperBackend est indisponible sur Web.');
}
