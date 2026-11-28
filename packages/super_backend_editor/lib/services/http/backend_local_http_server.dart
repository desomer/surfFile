/// Serveur HTTP local réel (`dart:io` [HttpServer]) exposant sur `127.0.0.1:<port>`
/// (y compris port éphémère `0` pour les tests d'intégration) l'ensemble des
/// routes REST SCRUD, CQRS et OpenAPI 3.1.0 de [BackendDomainHttpRouter].
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'backend_domain_http_router.dart';

/// Serveur HTTP local `dart:io` adossé à [BackendDomainHttpRouter].
class BackendLocalHttpServer extends ChangeNotifier {
  /// Crée un serveur HTTP local encapsulant [router].
  BackendLocalHttpServer({required this.router});

  /// Routeur HTTP métier traitant chaque requête entrante et alimentant le journal de trafic.
  final BackendDomainHttpRouter router;

  HttpServer? _server;
  StreamSubscription<HttpRequest>? _subscription;
  String? _boundHost;
  Object? _lastError;

  /// Indique si le serveur écoute actuellement sur une socket TCP locale.
  bool get isRunning => _server != null;

  /// Hôte d'écoute courant (`127.0.0.1`, `localhost`, etc.), ou `null` à l'arrêt.
  String? get boundHost => _boundHost;

  /// Port TCP effectivement lié (résout le port attribué par l'OS si `port: 0`), ou `null` à l'arrêt.
  int? get boundPort => _server?.port;

  /// URI racine du serveur actif (`http://<boundHost>:<boundPort>`), ou `null` à l'arrêt.
  Uri? get baseUri {
    final host = _boundHost;
    final port = boundPort;
    if (host == null || port == null) return null;
    return Uri(scheme: 'http', host: host, port: port);
  }

  /// URI de base incluant l'`apiPrefix` configuré dans l'overlay (ex. `http://127.0.0.1:8080/api`).
  Uri? get apiBaseUri {
    final root = baseUri;
    if (root == null) return null;
    final prefix = router.provisionedBackend.overlay.server.apiPrefix.trim();
    if (prefix.isEmpty || prefix == '/') return root;
    return root.replace(path: prefix.startsWith('/') ? prefix : '/$prefix');
  }

  /// Dernière erreur d'écoute ou de liaison réseau éventuelle.
  Object? get lastError => _lastError;

  /// Démarre le serveur HTTP sur [host] et [port] (`port: 0` demande un port
  /// libre éphémère au système d'exploitation) et retourne [baseUri].
  Future<Uri> start({String host = '127.0.0.1', int port = 8080}) async {
    final cleanHost = host.trim().isEmpty ? '127.0.0.1' : host.trim();
    if (_server != null) {
      if (_boundHost == cleanHost && port != 0 && _server!.port == port) {
        return baseUri!;
      }
      await stop();
    }

    _lastError = null;
    try {
      final server = await HttpServer.bind(cleanHost, port);
      _server = server;
      _boundHost = cleanHost;
      _subscription = server.listen(
        _handleIoRequest,
        onError: (Object error, StackTrace _) {
          _lastError = error;
          notifyListeners();
        },
      );
      notifyListeners();
      return baseUri!;
    } on Object catch (error) {
      _lastError = error;
      notifyListeners();
      rethrow;
    }
  }

  /// Démarre le serveur en reprenant les paramètres `host` et `port` de
  /// `router.provisionedBackend.overlay.server`.
  Future<Uri> startFromOverlayConfig() {
    final cfg = router.provisionedBackend.overlay.server;
    return start(host: cfg.host, port: cfg.port);
  }

  /// Arrête proprement le serveur HTTP local et ferme les connexions actives.
  Future<void> stop() async {
    final sub = _subscription;
    final server = _server;
    _subscription = null;
    _server = null;
    _boundHost = null;
    if (sub != null) {
      await sub.cancel();
    }
    if (server != null) {
      await server.close(force: true);
      notifyListeners();
    }
  }

  /// Liste bornée des échanges HTTP enregistrés par [router].
  List<BackendHttpTrafficEntry> get trafficLog => router.trafficLog;

  /// Flux en direct des échanges HTTP traités par [router].
  Stream<BackendHttpTrafficEntry> get trafficStream => router.trafficStream;

  Future<void> _handleIoRequest(HttpRequest ioRequest) async {
    try {
      final headers = <String, String>{};
      ioRequest.headers.forEach((name, values) {
        headers[name] = values.join(', ');
      });

      final rawBytes = await ioRequest.fold<List<int>>(
        <int>[],
        (buffer, chunk) => buffer..addAll(chunk),
      );
      final bodyText = rawBytes.isEmpty
          ? null
          : utf8.decode(rawBytes, allowMalformed: true);

      final backendRequest = BackendHttpRequest(
        method: ioRequest.method,
        uri: ioRequest.requestedUri,
        headers: headers,
        body: bodyText,
      );

      final backendResponse = await router.handle(backendRequest);

      final ioResponse = ioRequest.response..statusCode = backendResponse.statusCode;
      backendResponse.headers.forEach((key, value) {
        ioResponse.headers.set(key, value);
      });

      if (backendResponse.body.isNotEmpty) {
        final encodedBody = utf8.encode(backendResponse.body);
        ioResponse.headers.contentLength = encodedBody.length;
        ioResponse.add(encodedBody);
      } else {
        ioResponse.headers.contentLength = 0;
      }
      await ioResponse.close();
    } on Object catch (error) {
      try {
        ioRequest.response
          ..statusCode = HttpStatus.internalServerError
          ..headers.contentType = ContentType.json
          ..write(
            jsonEncode(<String, Object?>{
              'code': 'io_transport_error',
              'message': error.toString(),
              'statusCode': 500,
            }),
          );
        await ioRequest.response.close();
      } on Object {
        // Ignore une fermeture prématurée de la socket cliente.
      }
    }
  }

  @override
  void dispose() {
    final server = _server;
    _subscription?.cancel();
    _subscription = null;
    _server = null;
    _boundHost = null;
    server?.close(force: true);
    super.dispose();
  }
}
