/// Implémentation VM/Desktop (`dart:io` [HttpClient]) du transport HTTP des providers.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show BytesBuilder;

import '../../models/providers/data_provider.dart' show DataProviderException;
import 'data_provider_http_transport.dart';

/// Implémentation de [DataProviderHttpTransport] fondée sur `dart:io`.
class DartIoDataProviderHttpTransport extends DataProviderHttpTransport {
  /// Crée un transport `dart:io` ; [httpClient] permet d'injecter un client
  /// configuré (proxy, certificats de test).
  DartIoDataProviderHttpTransport({HttpClient? httpClient})
    : _injectedClient = httpClient;

  /// Délai maximal d'établissement d'une connexion.
  static const Duration connectionTimeout = Duration(seconds: 15);

  final HttpClient? _injectedClient;
  HttpClient? _ownedClient;

  HttpClient _ensureClient() {
    final injected = _injectedClient;
    if (injected != null) return injected;
    return _ownedClient ??= HttpClient()..connectionTimeout = connectionTimeout;
  }

  @override
  Future<DataProviderHttpResponse> send(DataProviderHttpRequest request) async {
    HttpClientRequest? pending;
    var expired = false;
    try {
      return await _exchange(
        request,
        onRequest: (value) => pending = value,
        isExpired: () => expired,
      ).timeout(request.timeout);
    } on TimeoutException {
      expired = true;
      pending?.abort();
      throw DataProviderException(
        'Délai de ${request.timeout.inSeconds} s dépassé '
        '(${request.uri.host}).',
      );
    } on SocketException catch (error) {
      final osMessage = error.osError?.message.trim() ?? '';
      final reason = osMessage.isEmpty ? error.message.trim() : osMessage;
      throw DataProviderException(
        'Connexion impossible à ${request.uri.host}'
        '${reason.isEmpty ? '' : ' : $reason'}.',
      );
    } on TlsException {
      throw DataProviderException(
        'Échec de la connexion sécurisée (TLS) à ${request.uri.host}.',
      );
    } on HttpException catch (error) {
      throw DataProviderException(
        'Réponse HTTP invalide de ${request.uri.host} : ${error.message}.',
      );
    } on FormatException {
      throw const DataProviderException(
        'La requête contient un en-tête invalide.',
      );
    }
  }

  Future<DataProviderHttpResponse> _exchange(
    DataProviderHttpRequest request, {
    required void Function(HttpClientRequest) onRequest,
    required bool Function() isExpired,
  }) async {
    final client = _ensureClient();
    final httpRequest = await client.openUrl(request.method, request.uri);
    onRequest(httpRequest);
    httpRequest.followRedirects = false;
    request.headers.forEach(httpRequest.headers.set);
    final payload = request.body;
    if (payload != null) {
      final bytes = utf8.encode(payload);
      httpRequest.contentLength = bytes.length;
      httpRequest.add(bytes);
    } else if (const {'POST', 'PUT', 'PATCH'}.contains(request.method)) {
      httpRequest.contentLength = 0;
    }
    final response = await httpRequest.close();
    if (response.contentLength > request.maxResponseBytes) {
      throw _tooLarge(request);
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (isExpired()) {
        throw TimeoutException('Délai dépassé', request.timeout);
      }
      builder.add(chunk);
      if (builder.length > request.maxResponseBytes) throw _tooLarge(request);
    }
    return DataProviderHttpResponse(
      statusCode: response.statusCode,
      body: utf8.decode(builder.takeBytes(), allowMalformed: true),
    );
  }

  DataProviderException _tooLarge(DataProviderHttpRequest request) {
    final limit = request.maxResponseBytes;
    final text = limit >= 1024 * 1024
        ? '${limit ~/ (1024 * 1024)} Mio'
        : '$limit octets';
    return DataProviderException('Réponse trop volumineuse (plus de $text).');
  }

  @override
  void close({bool force = false}) {
    _ownedClient?.close(force: force);
    _ownedClient = null;
  }
}

/// Crée le transport HTTP par défaut sur VM/Desktop.
DataProviderHttpTransport createDefaultDataProviderHttpTransport() =>
    DartIoDataProviderHttpTransport();
