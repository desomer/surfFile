/// Implémentation Web/WASM (`package:http`) du transport HTTP des providers.
library;

import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../models/providers/data_provider.dart' show DataProviderException;
import 'data_provider_http_transport.dart';

/// Implémentation Web/WASM de [DataProviderHttpTransport] fondée sur `package:http`.
class DartIoDataProviderHttpTransport extends DataProviderHttpTransport {
  /// Crée un transport HTTP navigateur ; [client] permet d'injecter un client de test.
  DartIoDataProviderHttpTransport({http.Client? client})
    : _injectedClient = client;

  final http.Client? _injectedClient;
  http.Client? _ownedClient;

  http.Client _ensureClient() =>
      _injectedClient ?? (_ownedClient ??= http.Client());

  @override
  Future<DataProviderHttpResponse> send(DataProviderHttpRequest request) async {
    try {
      final httpRequest = http.Request(request.method, request.uri)
        ..followRedirects = false
        ..headers.addAll(request.headers);
      if (request.body != null) {
        httpRequest.body = request.body!;
      }
      final streamed = await _ensureClient()
          .send(httpRequest)
          .timeout(request.timeout);
      final bytes = await streamed.stream.toBytes().timeout(request.timeout);
      if (bytes.length > request.maxResponseBytes) {
        final limit = request.maxResponseBytes;
        final text = limit >= 1024 * 1024
            ? '${limit ~/ (1024 * 1024)} Mio'
            : '$limit octets';
        throw DataProviderException(
          'Réponse trop volumineuse (plus de $text).',
        );
      }
      return DataProviderHttpResponse(
        statusCode: streamed.statusCode,
        body: utf8.decode(bytes, allowMalformed: true),
      );
    } on TimeoutException {
      throw DataProviderException(
        'Délai de ${request.timeout.inSeconds} s dépassé '
        '(${request.uri.host}).',
      );
    } on DataProviderException {
      rethrow;
    } on Object catch (error) {
      throw DataProviderException(
        'Connexion impossible à ${request.uri.host} : $error.',
      );
    }
  }

  @override
  void close({bool force = false}) {
    _ownedClient?.close();
    _ownedClient = null;
  }
}

/// Crée le transport HTTP par défaut sur Web/WASM.
DataProviderHttpTransport createDefaultDataProviderHttpTransport() =>
    DartIoDataProviderHttpTransport();
