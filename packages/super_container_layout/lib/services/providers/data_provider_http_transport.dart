/// Transport HTTP injectable des providers de données.
///
/// [DataProviderHttpTransport] isole l'accès réseau de `HttpDataProvider` :
/// les tests injectent un transport simulé, l'application utilise
/// [DartIoDataProviderHttpTransport] (`dart:io` sur Desktop, `package:http` sur Web).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show immutable;

export 'data_provider_http_transport_io.dart'
    if (dart.library.js_interop) 'data_provider_http_transport_web.dart';

/// Taille maximale par défaut d'un corps de réponse (10 Mio).
const defaultDataProviderMaxResponseBytes = 10 * 1024 * 1024;

/// Requête HTTP à envoyer par un [DataProviderHttpTransport].
@immutable
class DataProviderHttpRequest {
  /// Crée une requête [method] vers [uri] ; [body] est du texte (JSON) encodé
  /// en UTF-8 par le transport.
  const DataProviderHttpRequest({
    required this.method,
    required this.uri,
    this.headers = const <String, String>{},
    this.body,
    this.timeout = const Duration(seconds: 30),
    this.maxResponseBytes = defaultDataProviderMaxResponseBytes,
  });

  /// Méthode HTTP (`GET`, `POST`, `PUT`, `PATCH` ou `DELETE`).
  final String method;

  /// Adresse complète, paramètres de requête compris.
  final Uri uri;

  /// En-têtes de la requête.
  final Map<String, String> headers;

  /// Corps texte de la requête, ou `null`.
  final String? body;

  /// Durée maximale de l'échange complet (connexion, envoi, réponse).
  final Duration timeout;

  /// Taille maximale acceptée pour le corps de la réponse, en octets.
  final int maxResponseBytes;
}

/// Réponse HTTP complète d'un [DataProviderHttpTransport].
@immutable
class DataProviderHttpResponse {
  /// Crée une réponse de statut [statusCode] et de corps [body].
  const DataProviderHttpResponse({
    required this.statusCode,
    required this.body,
  });

  /// Code de statut HTTP.
  final int statusCode;

  /// Corps de la réponse décodé en UTF-8.
  final String body;
}

/// Abstraction injectable du transport HTTP utilisée par `HttpDataProvider`.
abstract class DataProviderHttpTransport {
  /// Constructeur de base pour les implémentations de transport.
  const DataProviderHttpTransport();

  /// Envoie [request] et retourne la réponse complète, quel que soit son
  /// statut HTTP.
  ///
  /// Lève une [DataProviderException] si l'échange échoue (réseau, TLS,
  /// délai dépassé, réponse trop volumineuse).
  Future<DataProviderHttpResponse> send(DataProviderHttpRequest request);

  /// Libère les ressources sous-jacentes éventuelles du transport.
  void close({bool force = false}) {}
}
