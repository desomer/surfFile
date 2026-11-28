/// Routeur HTTP en processus exposant les collections REST SCRUD, les commandes
/// et requêtes CQRS, les routes personnalisées QuickJS, la sonde de santé
/// `/health`, le document dynamique **OpenAPI 3.1.0** (`/openapi.json`) et le
/// journal borné du trafic HTTP en direct ([BackendDomainHttpRouter]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:super_backend/super_backend.dart';
import 'package:uuid/uuid.dart';

import '../../models/backend_overlay_config.dart';
import '../../models/domain_design_spec.dart';
import '../../models/json_value_utils.dart';
import '../runtime/backend_quickjs_engine.dart';
import '../runtime/provisioned_backend_service.dart';
import '../validation/json_schema_payload_validator.dart';
import 'openapi_spec_builder.dart';

const Uuid _trafficUuid = Uuid();

/// Requête HTTP entrante traitée en processus par [BackendDomainHttpRouter].
@immutable
class BackendHttpRequest {
  /// Crée une requête HTTP immuable.
  BackendHttpRequest({
    required String method,
    required this.uri,
    Map<String, String> headers = const <String, String>{},
    this.body,
  }) : method = method.trim().toUpperCase(),
       headers = Map<String, String>.unmodifiable(
         Map<String, String>.of(headers),
       );

  /// Méthode HTTP normalisée en majuscules (`GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `OPTIONS`).
  final String method;

  /// URI cible incluant le chemin et la query string.
  final Uri uri;

  /// En-têtes HTTP de la requête.
  final Map<String, String> headers;

  /// Corps brut UTF-8 optionnel de la requête.
  final String? body;

  /// Recherche la valeur d'un en-tête HTTP de façon insensible à la casse.
  String? header(String name) {
    final lower = name.trim().toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lower) {
        return entry.value;
      }
    }
    return null;
  }

  /// Retourne une copie modifiée de la requête.
  BackendHttpRequest copyWith({
    String? method,
    Uri? uri,
    Map<String, String>? headers,
    String? body,
    bool clearBody = false,
  }) => BackendHttpRequest(
    method: method ?? this.method,
    uri: uri ?? this.uri,
    headers: headers ?? this.headers,
    body: clearBody ? null : (body ?? this.body),
  );

  /// Sérialise la requête en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'method': method,
    'uri': uri.toString(),
    'headers': headers,
    if (body != null) 'body': body,
  };

  /// Désérialise une requête depuis JSON.
  factory BackendHttpRequest.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('BackendHttpRequest invalide.');
    }
    final parsedHeaders = <String, String>{};
    if (raw['headers'] case final Map h) {
      for (final e in h.entries) {
        if (e.value != null) parsedHeaders['${e.key}'] = '${e.value}';
      }
    }
    return BackendHttpRequest(
      method: (raw['method'] as String?) ?? 'GET',
      uri: Uri.parse((raw['uri'] as String?) ?? '/'),
      headers: parsedHeaders,
      body: raw['body'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BackendHttpRequest &&
          other.method == method &&
          other.uri == uri &&
          mapEquals(other.headers, headers) &&
          other.body == body;

  @override
  int get hashCode => Object.hash(
    method,
    uri,
    Object.hashAllUnordered(<int>[
      for (final e in headers.entries) Object.hash(e.key, e.value),
    ]),
    body,
  );
}

/// Réponse HTTP immuable retournée par [BackendDomainHttpRouter].
@immutable
class BackendHttpResponse {
  /// Crée une réponse HTTP immuable.
  BackendHttpResponse({
    required this.statusCode,
    this.body = '',
    Map<String, String> headers = const <String, String>{},
  }) : headers = Map<String, String>.unmodifiable(
         Map<String, String>.of(headers),
       );

  /// Construit une réponse JSON encodée en UTF-8 pour [payload].
  factory BackendHttpResponse.json(
    int statusCode,
    Object? payload, {
    Map<String, String> extraHeaders = const <String, String>{},
  }) => BackendHttpResponse(
    statusCode: statusCode,
    body: payload == null ? '' : jsonEncode(payload),
    headers: <String, String>{
      'Content-Type': 'application/json; charset=utf-8',
      ...extraHeaders,
    },
  );

  /// Construit une réponse sans corps (ex. `204 No Content`).
  factory BackendHttpResponse.empty(
    int statusCode, {
    Map<String, String> extraHeaders = const <String, String>{},
  }) => BackendHttpResponse(
    statusCode: statusCode,
    body: '',
    headers: extraHeaders,
  );

  /// Code de statut HTTP (`200`, `201`, `204`, `400`, `403`, `404`, `405`, `409`, `422`, `500`).
  final int statusCode;

  /// Corps texte de la réponse (chaîne vide pour `204`).
  final String body;

  /// En-têtes HTTP de la réponse.
  final Map<String, String> headers;

  /// Décode [body] en valeur JSON immuable (`null` si le corps est vide ou non-JSON).
  Object? get jsonBody {
    final trimmed = body.trim();
    if (trimmed.isEmpty) return null;
    try {
      return freezeJsonValue(jsonDecode(trimmed));
    } on FormatException {
      return null;
    }
  }

  /// Recherche un en-tête de réponse de façon insensible à la casse.
  String? header(String name) {
    final lower = name.trim().toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == lower) {
        return entry.value;
      }
    }
    return null;
  }

  /// Retourne une copie modifiée de la réponse.
  BackendHttpResponse copyWith({
    int? statusCode,
    String? body,
    Map<String, String>? headers,
  }) => BackendHttpResponse(
    statusCode: statusCode ?? this.statusCode,
    body: body ?? this.body,
    headers: headers ?? this.headers,
  );

  /// Sérialise la réponse en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'statusCode': statusCode,
    'body': body,
    'headers': headers,
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BackendHttpResponse &&
          other.statusCode == statusCode &&
          other.body == body &&
          mapEquals(other.headers, headers);

  @override
  int get hashCode => Object.hash(
    statusCode,
    body,
    Object.hashAllUnordered(<int>[
      for (final e in headers.entries) Object.hash(e.key, e.value),
    ]),
  );
}

/// Entrée immuable du journal de trafic HTTP capturée par [BackendDomainHttpRouter].
@immutable
class BackendHttpTrafficEntry {
  /// Crée une entrée de journal de trafic HTTP immuable.
  BackendHttpTrafficEntry({
    required this.id,
    DateTime? timestamp,
    required this.method,
    required this.path,
    this.query = '',
    required this.statusCode,
    required this.durationMs,
    this.requestBody,
    this.responseBody,
    this.matchedEndpointId,
  }) : timestamp = (timestamp ?? DateTime.now().toUtc()).toUtc();

  /// Identifiant unique de l'échange HTTP.
  final String id;

  /// Horodatage UTC de réception de la requête.
  final DateTime timestamp;

  /// Méthode HTTP exécutée.
  final String method;

  /// Chemin d'URL appelé.
  final String path;

  /// Query string brute éventuelle (sans `?`).
  final String query;

  /// Code de statut HTTP retourné.
  final int statusCode;

  /// Durée de traitement en millisecondes.
  final int durationMs;

  /// Corps brut de la requête (s'il est non vide).
  final String? requestBody;

  /// Corps brut de la réponse (s'il est non vide).
  final String? responseBody;

  /// Identifiant de l'endpoint ou route système résolu (`ep_*`, `system:health`, `system:openapi`, etc.).
  final String? matchedEndpointId;

  /// Vérifie les invariants de l'entrée de trafic.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('BackendHttpTrafficEntry.id requis.');
    }
    if (method.trim().isEmpty) {
      throw const FormatException('BackendHttpTrafficEntry.method requis.');
    }
    if (path.trim().isEmpty) {
      throw const FormatException('BackendHttpTrafficEntry.path requis.');
    }
  }

  /// Retourne une copie modifiée.
  BackendHttpTrafficEntry copyWith({
    String? id,
    DateTime? timestamp,
    String? method,
    String? path,
    String? query,
    int? statusCode,
    int? durationMs,
    String? requestBody,
    String? responseBody,
    String? matchedEndpointId,
  }) => BackendHttpTrafficEntry(
    id: id ?? this.id,
    timestamp: timestamp ?? this.timestamp,
    method: method ?? this.method,
    path: path ?? this.path,
    query: query ?? this.query,
    statusCode: statusCode ?? this.statusCode,
    durationMs: durationMs ?? this.durationMs,
    requestBody: requestBody ?? this.requestBody,
    responseBody: responseBody ?? this.responseBody,
    matchedEndpointId: matchedEndpointId ?? this.matchedEndpointId,
  );

  /// Sérialise l'entrée de trafic en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'timestamp': timestamp.toUtc().toIso8601String(),
    'method': method,
    'path': path,
    if (query.isNotEmpty) 'query': query,
    'statusCode': statusCode,
    'durationMs': durationMs,
    if (requestBody != null) 'requestBody': requestBody,
    if (responseBody != null) 'responseBody': responseBody,
    if (matchedEndpointId != null) 'matchedEndpointId': matchedEndpointId,
  };

  /// Désérialise une entrée de trafic depuis JSON.
  factory BackendHttpTrafficEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('BackendHttpTrafficEntry invalide.');
    }
    final item = BackendHttpTrafficEntry(
      id: (raw['id'] as String?)?.trim() ?? _trafficUuid.v4(),
      timestamp: parseUtcDateTimeOrEpoch(raw['timestamp']),
      method: (raw['method'] as String?)?.trim() ?? 'GET',
      path: (raw['path'] as String?)?.trim() ?? '/',
      query: (raw['query'] as String?) ?? '',
      statusCode: (raw['statusCode'] as num?)?.toInt() ?? 200,
      durationMs: (raw['durationMs'] as num?)?.toInt() ?? 0,
      requestBody: raw['requestBody'] as String?,
      responseBody: raw['responseBody'] as String?,
      matchedEndpointId: raw['matchedEndpointId'] as String?,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BackendHttpTrafficEntry &&
          other.id == id &&
          other.timestamp == timestamp &&
          other.method == method &&
          other.path == path &&
          other.query == query &&
          other.statusCode == statusCode &&
          other.durationMs == durationMs &&
          other.requestBody == requestBody &&
          other.responseBody == responseBody &&
          other.matchedEndpointId == matchedEndpointId;

  @override
  int get hashCode => Object.hash(
    id,
    timestamp,
    method,
    path,
    query,
    statusCode,
    durationMs,
    requestBody,
    responseBody,
    matchedEndpointId,
  );
}

/// Routeur HTTP déterministe en processus orchestrant CORS, `/health`,
/// `/openapi.json` (OpenAPI 3.1.0), endpoints CQRS / personnalisés (QuickJS ou
/// repli déclaratif) et collections REST SCRUD.
class BackendDomainHttpRouter extends ChangeNotifier {
  /// Crée un routeur HTTP pour [provisionedBackend] et [quickJsEngine].
  BackendDomainHttpRouter({
    required this.provisionedBackend,
    this.quickJsEngine,
    JsonSchemaPayloadValidator? validator,
    this.strictOutputValidation = false,
    this.maxTrafficEntries = 200,
    this.onTrafficChanged,
  }) : _customValidator = validator;

  /// En-têtes CORS permissifs émis lorsque `server.enableCors` vaut `true`.
  static const Map<String, String> corsHeaders = <String, String>{
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    'Access-Control-Allow-Headers':
        'Content-Type, Authorization, If-Match, X-Expected-Version',
  };

  /// Service SCRUD provisionné sous-jacent.
  final ProvisionedBackendService provisionedBackend;

  /// Moteur QuickJS optionnel exécutant les handlers CQRS et personnalisés.
  final BackendQuickJsEngine? quickJsEngine;

  /// Lorsque `true`, une sortie CQRS non conforme à `outputJsonSchema` renvoie `500`.
  final bool strictOutputValidation;

  /// Capacité maximale du journal borné [trafficLog] (`200` par défaut).
  final int maxTrafficEntries;

  /// Callback optionnel invoqué à chaque ajout ou vidage de [trafficLog].
  final VoidCallback? onTrafficChanged;

  final JsonSchemaPayloadValidator? _customValidator;
  final List<BackendHttpTrafficEntry> _trafficLog = <BackendHttpTrafficEntry>[];
  final StreamController<BackendHttpTrafficEntry> _trafficStreamController =
      StreamController<BackendHttpTrafficEntry>.broadcast();

  /// Validateur JSON Schema actif (suit automatiquement [provisionedBackend]).
  JsonSchemaPayloadValidator get validator =>
      _customValidator ?? provisionedBackend.validator;

  /// Journal borné des échanges HTTP traités (ordre chronologique).
  List<BackendHttpTrafficEntry> get trafficLog =>
      List<BackendHttpTrafficEntry>.unmodifiable(_trafficLog);

  /// Flux temps réel des entrées de trafic HTTP traitées.
  Stream<BackendHttpTrafficEntry> get trafficStream =>
      _trafficStreamController.stream;

  /// Vide le journal de trafic HTTP et notifie les écouteurs.
  void clearTrafficLog() {
    if (_trafficLog.isEmpty) return;
    _trafficLog.clear();
    notifyListeners();
    onTrafficChanged?.call();
  }

  /// Traite une [BackendHttpRequest] sans jamais propager d'exception non
  /// interceptée et enregistre l'échange dans [trafficLog].
  Future<BackendHttpResponse> handle(BackendHttpRequest request) async {
    final startedAt = DateTime.now().toUtc();
    final stopwatch = Stopwatch()..start();
    String? matchedEndpointId;

    BackendHttpResponse rawResponse;
    try {
      final routed = await _routeInternal(request);
      rawResponse = routed.response;
      matchedEndpointId = routed.matchedEndpointId;
    } on PayloadValidationException catch (error) {
      rawResponse = BackendHttpResponse.json(400, <String, Object?>{
        ...error.toJson(),
        'statusCode': 400,
      });
    } on BackendScriptAssertionException catch (error) {
      rawResponse = BackendHttpResponse.json(422, error.toJson());
    } on EntityNotFoundException catch (error) {
      rawResponse = BackendHttpResponse.json(404, error.toJson());
    } on OptimisticConcurrencyException catch (error) {
      rawResponse = BackendHttpResponse.json(409, error.toJson());
    } on EntityAlreadyExistsException catch (error) {
      rawResponse = BackendHttpResponse.json(409, error.toJson());
    } on ImmutableCollectionArchiveException catch (error) {
      rawResponse = BackendHttpResponse.json(409, error.toJson());
    } on CollectionDisabledOrUnknownException catch (error) {
      final code = error.isDisabled ? 403 : 404;
      rawResponse = BackendHttpResponse.json(code, error.toJson());
    } on InvalidQueryException catch (error) {
      rawResponse = BackendHttpResponse.json(400, error.toJson());
    } on InvalidJsonPayloadException catch (error) {
      rawResponse = BackendHttpResponse.json(400, error.toJson());
    } on InvalidCollectionException catch (error) {
      rawResponse = BackendHttpResponse.json(400, error.toJson());
    } on InvalidEntityIdException catch (error) {
      rawResponse = BackendHttpResponse.json(400, error.toJson());
    } on BackendScriptExecutionException catch (error) {
      rawResponse = BackendHttpResponse.json(500, error.toJson());
    } on SuperBackendException catch (error) {
      rawResponse = BackendHttpResponse.json(error.statusCode, error.toJson());
    } on Object catch (error) {
      rawResponse = BackendHttpResponse.json(500, <String, Object?>{
        'code': 'internal_server_error',
        'message': error.toString(),
        'statusCode': 500,
      });
    }

    stopwatch.stop();
    final overlay = provisionedBackend.overlay;
    final finalResponse = overlay.server.enableCors
        ? rawResponse.copyWith(
            headers: <String, String>{...corsHeaders, ...rawResponse.headers},
          )
        : rawResponse;

    final entry = BackendHttpTrafficEntry(
      id: _trafficUuid.v4(),
      timestamp: startedAt,
      method: request.method,
      path: request.uri.path.isEmpty ? '/' : request.uri.path,
      query: request.uri.query,
      statusCode: finalResponse.statusCode,
      durationMs: stopwatch.elapsedMilliseconds,
      requestBody: (request.body != null && request.body!.isNotEmpty)
          ? request.body
          : null,
      responseBody: finalResponse.body.isNotEmpty ? finalResponse.body : null,
      matchedEndpointId: matchedEndpointId,
    );
    _recordTrafficEntry(entry);
    return finalResponse;
  }

  /// Génère dynamiquement le document **OpenAPI 3.1.0** décrivant tous les
  /// endpoints actifs (SCRUD, CQRS et personnalisés) ainsi que les JSON Schemas
  /// Draft 2020-12 de [DomainDesignSpec].
  Map<String, Object?> buildOpenApiSpec({Uri? serverUriOverride}) =>
      OpenApiSpecBuilder.build(
        provisionedBackend: provisionedBackend,
        serverUriOverride: serverUriOverride,
      );

  Future<({BackendHttpResponse response, String? matchedEndpointId})>
  _routeInternal(BackendHttpRequest request) async {
    final overlay = provisionedBackend.overlay;
    final spec = provisionedBackend.designSpec;
    final cleanPrefix = _cleanPrefix(overlay.server.apiPrefix);
    final normalizedPath = _normalizePath(request.uri.path);

    // 1. Pré-vol CORS OPTIONS.
    if (request.method == 'OPTIONS' && overlay.server.enableCors) {
      return (
        response: BackendHttpResponse.empty(204, extraHeaders: corsHeaders),
        matchedEndpointId: 'system:cors-preflight',
      );
    }

    // 2. Routes de découverte système : /health et /openapi.json.
    final healthPath = '$cleanPrefix/health';
    final openApiPath = '$cleanPrefix/openapi.json';

    if (normalizedPath == healthPath) {
      if (request.method != 'GET') {
        return (
          response: _methodNotAllowed(request.method, normalizedPath),
          matchedEndpointId: 'system:health',
        );
      }
      final activeCollections = overlay.collections
          .where((c) => c.enabled)
          .length;
      final activeEndpoints = overlay.endpoints.where((e) => e.enabled).length;
      return (
        response: BackendHttpResponse.json(200, <String, Object?>{
          'status': 'ok',
          'domain': spec.domain.domainCode,
          'domainName': spec.domain.name,
          'collections': activeCollections,
          'endpoints': activeEndpoints,
        }),
        matchedEndpointId: 'system:health',
      );
    }

    if (normalizedPath == openApiPath) {
      if (request.method != 'GET') {
        return (
          response: _methodNotAllowed(request.method, normalizedPath),
          matchedEndpointId: 'system:openapi',
        );
      }
      final originUri = request.uri.hasAuthority
          ? Uri(
              scheme: request.uri.scheme.isEmpty ? 'http' : request.uri.scheme,
              host: request.uri.host,
              port: request.uri.hasPort ? request.uri.port : null,
            )
          : null;
      return (
        response: BackendHttpResponse.json(
          200,
          buildOpenApiSpec(serverUriOverride: originUri),
        ),
        matchedEndpointId: 'system:openapi',
      );
    }

    // 3. Endpoints CQRS et personnalisés configurés dans l'overlay.
    final customMatch = _matchConfiguredEndpoint(
      request.method,
      normalizedPath,
    );
    if (customMatch != null) {
      final epResponse = await _handleConfiguredEndpoint(
        request: request,
        endpoint: customMatch.endpoint,
        pathParams: customMatch.params,
      );
      return (response: epResponse, matchedEndpointId: customMatch.endpoint.id);
    }

    // Si le chemin correspond exactement à un endpoint CQRS/custom mais avec une autre méthode HTTP.
    if (_hasAnyMethodForConfiguredPath(normalizedPath)) {
      return (
        response: _methodNotAllowed(request.method, normalizedPath),
        matchedEndpointId: null,
      );
    }

    // 4. Endpoints REST SCRUD sur les collections.
    final scrudRoute = _matchScrudRoute(normalizedPath, cleanPrefix);
    if (scrudRoute != null) {
      if (scrudRoute.endpointDisabled) {
        return (
          response: BackendHttpResponse.json(403, <String, Object?>{
            'code': 'endpoint_disabled',
            'message':
                'L’endpoint SCRUD « $normalizedPath » est désactivé dans la configuration Backend.',
            'statusCode': 403,
          }),
          matchedEndpointId: scrudRoute.matchedEndpointId,
        );
      }
      final scrudResponse = await _handleScrudRequest(
        request: request,
        collectionName: scrudRoute.collectionName,
        entityId: scrudRoute.entityId,
      );
      return (
        response: scrudResponse,
        matchedEndpointId: scrudRoute.matchedEndpointId,
      );
    }

    return (
      response: BackendHttpResponse.json(404, <String, Object?>{
        'code': 'route_not_found',
        'message': 'Route HTTP introuvable : ${request.method} $normalizedPath',
        'statusCode': 404,
      }),
      matchedEndpointId: null,
    );
  }

  ({BackendEndpointConfig endpoint, Map<String, String> params})?
  _matchConfiguredEndpoint(String method, String normalizedPath) {
    final reqSegments = _splitSegments(normalizedPath);
    ({
      BackendEndpointConfig endpoint,
      Map<String, String> params,
      int literalScore,
    })?
    best;

    for (final ep in provisionedBackend.overlay.endpoints) {
      if (!ep.enabled || ep.kind == BackendEndpointKind.scrudCollection) {
        continue;
      }
      if (ep.method != method) continue;

      final m = _tryMatchPatternSegments(reqSegments, _splitSegments(ep.path));
      if (m == null) continue;

      if (best == null || m.literalScore > best.literalScore) {
        best = (endpoint: ep, params: m.params, literalScore: m.literalScore);
      }
    }

    if (best == null) return null;
    return (endpoint: best.endpoint, params: best.params);
  }

  bool _hasAnyMethodForConfiguredPath(String normalizedPath) {
    final reqSegments = _splitSegments(normalizedPath);
    for (final ep in provisionedBackend.overlay.endpoints) {
      if (!ep.enabled || ep.kind == BackendEndpointKind.scrudCollection) {
        continue;
      }
      final patSegs = _splitSegments(ep.path);
      // N'intercepte en 405 que si tous les segments du motif sont littéraux ou hors collision SCRUD directe.
      final hasParamSeg = patSegs.any(
        (s) => s.startsWith(':') || (s.startsWith('{') && s.endsWith('}')),
      );
      if (hasParamSeg && patSegs.length <= 3) continue;
      if (_tryMatchPatternSegments(reqSegments, patSegs) != null) {
        return true;
      }
    }
    return false;
  }

  static ({Map<String, String> params, int literalScore})?
  _tryMatchPatternSegments(
    List<String> requestSegments,
    List<String> patternSegments,
  ) {
    if (requestSegments.length != patternSegments.length) return null;
    final params = <String, String>{};
    var literalScore = 0;

    for (var i = 0; i < patternSegments.length; i++) {
      final pat = patternSegments[i];
      final actual = Uri.decodeComponent(requestSegments[i]);
      if (pat.startsWith(':') && pat.length > 1) {
        params[pat.substring(1)] = actual;
      } else if (pat.startsWith('{') && pat.endsWith('}') && pat.length > 2) {
        params[pat.substring(1, pat.length - 1)] = actual;
      } else if (pat == actual) {
        literalScore++;
      } else {
        return null;
      }
    }
    return (
      params: Map<String, String>.unmodifiable(params),
      literalScore: literalScore,
    );
  }

  Future<BackendHttpResponse> _handleConfiguredEndpoint({
    required BackendHttpRequest request,
    required BackendEndpointConfig endpoint,
    required Map<String, String> pathParams,
  }) async {
    final spec = provisionedBackend.designSpec;
    final useCase = endpoint.useCaseId != null
        ? spec.findUseCaseById(endpoint.useCaseId!)
        : null;
    final inputSchema = _resolveEndpointInputSchema(endpoint, useCase);
    final outputSchema = _resolveEndpointOutputSchema(endpoint, useCase);

    final Object? decodedInput;
    if (request.method == 'GET') {
      decodedInput = _coerceQueryAccordingToSchema(request.uri, inputSchema);
    } else {
      decodedInput = _decodeAnyJsonBody(request.body);
    }

    if (inputSchema.isNotEmpty) {
      final validation = validator.validate(decodedInput, inputSchema);
      if (!validation.isValid) {
        return BackendHttpResponse.json(400, <String, Object?>{
          ...validation.toErrorPayload(),
          'statusCode': 400,
        });
      }
    }

    final scriptPath = _resolveEndpointScriptPath(endpoint);
    Object? outputPayload;
    var scriptExecuted = false;

    if (scriptPath != null && quickJsEngine != null) {
      final jsSource = await quickJsEngine!.readScriptSource(scriptPath);
      if (jsSource != null) {
        final execResult = await quickJsEngine!.executeScript(
          jsSource,
          context: BackendScriptExecutionContext(
            input: decodedInput,
            params: pathParams,
            query: request.uri.queryParameters,
            operation: switch (endpoint.kind) {
              BackendEndpointKind.cqrsCommand => 'command',
              BackendEndpointKind.cqrsQuery => 'query',
              _ => 'custom',
            },
            scriptPath: scriptPath,
            sourceKind: endpoint.kind.name,
          ),
        );
        outputPayload =
            execResult.output ?? const <String, Object?>{'ok': true};
        scriptExecuted = true;
      }
    }

    if (!scriptExecuted) {
      outputPayload = await _executeDeclarativeEndpointFallback(
        request: request,
        endpoint: endpoint,
        useCase: useCase,
        decodedInput: decodedInput,
        pathParams: pathParams,
      );
    }

    final extraHeaders = <String, String>{};
    if (outputSchema.isNotEmpty) {
      final outValidation = validator.validate(
        outputPayload,
        outputSchema,
        allowSystemFields: true,
      );
      if (!outValidation.isValid) {
        if (strictOutputValidation) {
          return BackendHttpResponse.json(500, <String, Object?>{
            'code': 'output_validation_failed',
            'message':
                'La réponse de l’endpoint « ${endpoint.path} » ne respecte pas le JSON Schema de sortie.',
            'violations': <Map<String, Object?>>[
              for (final v in outValidation.violations) v.toJson(),
            ],
            'statusCode': 500,
          });
        }
        extraHeaders['X-Output-Validation-Warning'] =
            '${outValidation.violations.length} violation(s)';
      }
    }

    return BackendHttpResponse.json(
      200,
      outputPayload,
      extraHeaders: extraHeaders,
    );
  }

  Future<Object?> _executeDeclarativeEndpointFallback({
    required BackendHttpRequest request,
    required BackendEndpointConfig endpoint,
    required ImportedUseCaseSpec? useCase,
    required Object? decodedInput,
    required Map<String, String> pathParams,
  }) async {
    final targetCol = _resolveTargetCollectionForEndpoint(endpoint, useCase);

    switch (endpoint.kind) {
      case BackendEndpointKind.cqrsQuery:
        if (targetCol != null && targetCol.enabled) {
          final searchParams = _buildSafeScrudSearchParams(request.uri);
          final page = await provisionedBackend.search(
            targetCol.collectionName,
            parameters: searchParams.isEmpty ? null : searchParams,
          );
          return <String, Object?>{
            ...page.toJson(),
            'useCase': useCase?.code ?? endpoint.id,
          };
        }
        return <String, Object?>{
          'items': const <Object?>[],
          'total': 0,
          'useCase': useCase?.code ?? endpoint.id,
        };

      case BackendEndpointKind.cqrsCommand:
        final eventNames = useCase?.emittedEvents ?? const <String>[];
        Map<String, Object?>? mutatedEntity;
        if (targetCol != null &&
            targetCol.enabled &&
            decodedInput is Map<String, Object?> &&
            decodedInput.isNotEmpty) {
          final contract = provisionedBackend.contractForCollection(targetCol);
          final targetId =
              pathParams['id'] ??
              (decodedInput[targetCol.keyField] is String
                  ? (decodedInput[targetCol.keyField] as String).trim()
                  : null);
          if (targetId != null && targetId.isNotEmpty) {
            try {
              final existing = await provisionedBackend.read(
                targetCol.collectionName,
                targetId,
              );
              if (existing.isNotEmpty) {
                mutatedEntity = await provisionedBackend.update(
                  targetCol.collectionName,
                  targetId,
                  decodedInput,
                  merge: true,
                );
              }
            } on SuperBackendException {
              // Repli déclaratif si le DTO de commande diffère du schéma entité.
            }
          }
          if (mutatedEntity == null && contract != null) {
            final canCreateDirectly =
                contract.jsonSchema.isEmpty ||
                validator
                    .validate(
                      decodedInput,
                      contract.jsonSchema,
                      allowSystemFields: true,
                    )
                    .isValid;
            if (canCreateDirectly) {
              try {
                mutatedEntity = await provisionedBackend.create(
                  targetCol.collectionName,
                  decodedInput,
                );
              } on SuperBackendException {
                // Repli déclaratif sans écriture si l'entité ne peut être créée telle quelle.
              }
            }
          }
        }

        if (eventNames.isNotEmpty && quickJsEngine != null) {
          final now = DateTime.now().toUtc();
          final payloadMap =
              mutatedEntity ??
              (decodedInput is Map<String, Object?>
                  ? decodedInput
                  : <String, Object?>{'input': decodedInput});
          quickJsEngine!.recordDomainEvents(<EmittedDomainEvent>[
            for (final evName in eventNames)
              EmittedDomainEvent(
                id: _trafficUuid.v4(),
                name: evName,
                payload: payloadMap,
                emittedAt: now,
                sourceKind: 'declarativeStub',
              ),
          ]);
        }

        return <String, Object?>{
          'executed': true,
          'mode': 'declarative_stub',
          'useCase': useCase?.code ?? endpoint.id,
          'input': decodedInput,
          'emittedEvents': eventNames,
          'entity': ?mutatedEntity,
        };

      case BackendEndpointKind.custom:
      case BackendEndpointKind.scrudCollection:
        return <String, Object?>{
          'executed': true,
          'mode': 'declarative_stub',
          'endpointId': endpoint.id,
          'params': pathParams,
          'input': decodedInput,
        };
    }
  }

  BackendCollectionConfig? _resolveTargetCollectionForEndpoint(
    BackendEndpointConfig endpoint,
    ImportedUseCaseSpec? useCase,
  ) {
    if (endpoint.collectionId != null &&
        endpoint.collectionId!.trim().isNotEmpty) {
      final byId = provisionedBackend.findCollection(endpoint.collectionId!);
      if (byId != null) return byId;
    }
    final targetAgg = useCase?.targetAggregate.trim() ?? '';
    if (targetAgg.isEmpty) return null;
    final direct = provisionedBackend.findCollection(targetAgg);
    if (direct != null) return direct;
    final contract = provisionedBackend.designSpec.findContractByTechnicalName(
      targetAgg,
    );
    if (contract != null) {
      return provisionedBackend.overlay.findCollectionForContract(
        contract.entryId,
      );
    }
    return null;
  }

  String? _resolveEndpointScriptPath(BackendEndpointConfig endpoint) {
    final explicit = endpoint.handlerScriptPath?.trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;

    for (final binding in provisionedBackend.overlay.scripts) {
      if (!binding.enabled) continue;
      if (binding.targetKind == BackendScriptTargetKind.customEndpoint &&
          binding.targetId == endpoint.id) {
        return binding.scriptPath;
      }
      if (endpoint.useCaseId != null &&
          binding.targetKind == BackendScriptTargetKind.useCase &&
          binding.targetId == endpoint.useCaseId) {
        return binding.scriptPath;
      }
    }
    return null;
  }

  Map<String, Object?> _resolveEndpointInputSchema(
    BackendEndpointConfig endpoint,
    ImportedUseCaseSpec? useCase,
  ) {
    if (useCase != null && useCase.inputJsonSchema.isNotEmpty) {
      return useCase.inputJsonSchema;
    }
    if (endpoint.inputContractEntryId != null) {
      final entry = provisionedBackend.designSpec.findContractById(
        endpoint.inputContractEntryId!,
      );
      if (entry != null && entry.jsonSchema.isNotEmpty) {
        return entry.jsonSchema;
      }
    }
    return const <String, Object?>{};
  }

  Map<String, Object?> _resolveEndpointOutputSchema(
    BackendEndpointConfig endpoint,
    ImportedUseCaseSpec? useCase,
  ) {
    if (useCase != null && useCase.outputJsonSchema.isNotEmpty) {
      return useCase.outputJsonSchema;
    }
    if (endpoint.outputContractEntryId != null) {
      final entry = provisionedBackend.designSpec.findContractById(
        endpoint.outputContractEntryId!,
      );
      if (entry != null && entry.jsonSchema.isNotEmpty) {
        return entry.jsonSchema;
      }
    }
    return const <String, Object?>{};
  }

  ({
    String collectionName,
    String? entityId,
    String? matchedEndpointId,
    bool endpointDisabled,
  })?
  _matchScrudRoute(String normalizedPath, String cleanPrefix) {
    final overlay = provisionedBackend.overlay;
    final reqSegments = _splitSegments(normalizedPath);

    // 1. Correspondance explicite via un BackendEndpointConfig scrudCollection.
    for (final ep in overlay.endpoints) {
      if (ep.kind != BackendEndpointKind.scrudCollection) continue;
      final baseSegs = _splitSegments(ep.path);
      if (reqSegments.length < baseSegs.length ||
          reqSegments.length > baseSegs.length + 1) {
        continue;
      }
      var matchesPrefix = true;
      for (var i = 0; i < baseSegs.length; i++) {
        if (reqSegments[i] != baseSegs[i]) {
          matchesPrefix = false;
          break;
        }
      }
      if (!matchesPrefix) continue;

      final col = ep.collectionId != null
          ? overlay.findCollectionById(ep.collectionId!)
          : (baseSegs.isNotEmpty
                ? overlay.findCollectionByName(baseSegs.last)
                : null);
      final colName =
          col?.collectionName ??
          (baseSegs.isNotEmpty ? Uri.decodeComponent(baseSegs.last) : '');
      final entityId = reqSegments.length == baseSegs.length + 1
          ? Uri.decodeComponent(reqSegments.last)
          : null;
      return (
        collectionName: colName,
        entityId: entityId,
        matchedEndpointId: ep.id,
        endpointDisabled: !ep.enabled,
      );
    }

    // 2. Correspondance conventionnelle <apiPrefix>/<collection>[/<id>].
    final prefixSegs = _splitSegments(cleanPrefix);
    if (reqSegments.length < prefixSegs.length + 1 ||
        reqSegments.length > prefixSegs.length + 2) {
      return null;
    }
    for (var i = 0; i < prefixSegs.length; i++) {
      if (reqSegments[i] != prefixSegs[i]) return null;
    }
    final collectionSeg = Uri.decodeComponent(reqSegments[prefixSegs.length]);
    final entityId = reqSegments.length == prefixSegs.length + 2
        ? Uri.decodeComponent(reqSegments[prefixSegs.length + 1])
        : null;

    final col = overlay.findCollectionByName(collectionSeg);
    if (col != null) {
      final linkedEp = overlay.endpoints
          .where(
            (e) =>
                e.kind == BackendEndpointKind.scrudCollection &&
                e.collectionId == col.id,
          )
          .firstOrNull;
      if (linkedEp != null && !linkedEp.enabled) {
        return (
          collectionName: col.collectionName,
          entityId: entityId,
          matchedEndpointId: linkedEp.id,
          endpointDisabled: true,
        );
      }
      return (
        collectionName: col.collectionName,
        entityId: entityId,
        matchedEndpointId: linkedEp?.id,
        endpointDisabled: false,
      );
    }

    return (
      collectionName: collectionSeg,
      entityId: entityId,
      matchedEndpointId: null,
      endpointDisabled: false,
    );
  }

  Future<BackendHttpResponse> _handleScrudRequest({
    required BackendHttpRequest request,
    required String collectionName,
    required String? entityId,
  }) async {
    if (entityId == null) {
      switch (request.method) {
        case 'GET':
          final params = _decodeScrudQueryParameters(request.uri);
          final includeSoftDeleted =
              params.remove('includeSoftDeleted') == true;
          final result = await provisionedBackend.search(
            collectionName,
            parameters: params.isEmpty ? null : params,
            includeSoftDeleted: includeSoftDeleted,
          );
          return BackendHttpResponse.json(200, result.toJson());

        case 'POST':
          final payload = _decodeJsonObjectBody(request.body);
          final upsert =
              request.uri.queryParameters['upsert']?.toLowerCase() == 'true';
          final created = await provisionedBackend.create(
            collectionName,
            payload,
            upsert: upsert,
          );
          return BackendHttpResponse.json(201, created);

        default:
          return _methodNotAllowed(request.method, request.uri.path);
      }
    }

    switch (request.method) {
      case 'GET':
        final includeSoftDeleted =
            request.uri.queryParameters['includeSoftDeleted']?.toLowerCase() ==
            'true';
        final entity = await provisionedBackend.read(
          collectionName,
          entityId,
          includeSoftDeleted: includeSoftDeleted,
        );
        return BackendHttpResponse.json(200, entity);

      case 'PUT':
        final payload = _decodeJsonObjectBody(request.body);
        final expectedVersion = _parseExpectedVersionHeader(request);
        final updated = await provisionedBackend.update(
          collectionName,
          entityId,
          payload,
          merge: false,
          expectedVersion: expectedVersion,
        );
        return BackendHttpResponse.json(200, updated);

      case 'PATCH':
        final payload = _decodeJsonObjectBody(request.body);
        final expectedVersion = _parseExpectedVersionHeader(request);
        final updated = await provisionedBackend.update(
          collectionName,
          entityId,
          payload,
          merge: true,
          expectedVersion: expectedVersion,
        );
        return BackendHttpResponse.json(200, updated);

      case 'DELETE':
        final hard =
            request.uri.queryParameters['hard']?.toLowerCase() == 'true';
        await provisionedBackend.delete(collectionName, entityId, hard: hard);
        return BackendHttpResponse.empty(204);

      default:
        return _methodNotAllowed(request.method, request.uri.path);
    }
  }

  static int? _parseExpectedVersionHeader(BackendHttpRequest request) {
    final rawExpected = request.header('X-Expected-Version');
    if (rawExpected != null && rawExpected.trim().isNotEmpty) {
      final parsed = int.tryParse(rawExpected.trim());
      if (parsed == null) {
        throw InvalidQueryException(
          'En-tête X-Expected-Version invalide : « $rawExpected ».',
        );
      }
      return parsed;
    }

    final rawIfMatch = request.header('If-Match');
    if (rawIfMatch != null && rawIfMatch.trim().isNotEmpty) {
      var cleaned = rawIfMatch.trim();
      if (cleaned == '*') return null;
      if (cleaned.startsWith('W/') || cleaned.startsWith('w/')) {
        cleaned = cleaned.substring(2).trim();
      }
      if (cleaned.length >= 2 &&
          cleaned.startsWith('"') &&
          cleaned.endsWith('"')) {
        cleaned = cleaned.substring(1, cleaned.length - 1).trim();
      }
      final parsed = int.tryParse(cleaned);
      if (parsed == null) {
        throw InvalidQueryException(
          'En-tête If-Match invalide pour une version entière : « $rawIfMatch ».',
        );
      }
      return parsed;
    }
    return null;
  }

  static Map<String, Object?> _decodeJsonObjectBody(String? rawBody) {
    if (rawBody == null || rawBody.trim().isEmpty) {
      return <String, Object?>{};
    }
    final decoded = _decodeAnyJsonBody(rawBody);
    if (decoded is Map<String, Object?>) {
      return Map<String, Object?>.of(decoded);
    }
    if (decoded is Map) {
      return <String, Object?>{
        for (final e in decoded.entries) '${e.key}': e.value,
      };
    }
    throw const InvalidJsonPayloadException(
      'Le corps de la requête HTTP doit être un objet JSON.',
    );
  }

  static Object? _decodeAnyJsonBody(String? rawBody) {
    if (rawBody == null || rawBody.trim().isEmpty) {
      return <String, Object?>{};
    }
    try {
      final decoded = jsonDecode(rawBody);
      return freezeJsonValue(decoded);
    } on FormatException catch (error) {
      throw InvalidJsonPayloadException(
        'Corps de requête JSON invalide : ${error.message}',
        cause: error,
      );
    }
  }

  static Map<String, Object?> _coerceQueryAccordingToSchema(
    Uri uri,
    Map<String, Object?> inputSchema,
  ) {
    final props = inputSchema['properties'] is Map
        ? inputSchema['properties'] as Map
        : const <dynamic, dynamic>{};
    final out = <String, Object?>{};

    uri.queryParametersAll.forEach((key, values) {
      if (values.isEmpty) return;
      final propSchema = props[key];
      final expectedType = _extractPrimarySchemaType(propSchema);

      if (expectedType == 'array') {
        final itemSchema = propSchema is Map ? propSchema['items'] : null;
        final itemType = _extractPrimarySchemaType(itemSchema);
        final expanded = <String>[
          for (final v in values)
            if (values.length == 1 && v.contains(',')) ...v.split(',') else v,
        ];
        out[key] = <Object?>[
          for (final item in expanded) _coerceBySchemaType(item, itemType),
        ];
      } else if (values.length > 1) {
        out[key] = <Object?>[
          for (final item in values) _coerceBySchemaType(item, expectedType),
        ];
      } else {
        out[key] = _coerceBySchemaType(values.single, expectedType);
      }
    });

    return freezeJsonMap(out);
  }

  static String? _extractPrimarySchemaType(Object? propSchema) {
    if (propSchema is! Map) return null;
    final rawType = propSchema['type'];
    if (rawType is String) return rawType;
    if (rawType is List) {
      for (final item in rawType) {
        if (item is String && item != 'null') return item;
      }
    }
    return null;
  }

  static Object? _coerceBySchemaType(String raw, String? expectedType) {
    final trimmed = raw.trim();
    switch (expectedType) {
      case 'integer':
        return int.tryParse(trimmed) ?? raw;
      case 'number':
        return int.tryParse(trimmed) ?? double.tryParse(trimmed) ?? raw;
      case 'boolean':
        final lower = trimmed.toLowerCase();
        if (lower == 'true') return true;
        if (lower == 'false') return false;
        return raw;
      case 'string':
        return raw;
      default:
        return raw;
    }
  }

  static Map<String, Object?> _decodeScrudQueryParameters(Uri uri) {
    final result = <String, Object?>{};
    uri.queryParametersAll.forEach((key, values) {
      if (values.isEmpty) return;
      if (values.length == 1 && !key.endsWith('__in')) {
        result[key] = _coerceScrudScalar(values.single);
      } else {
        final listValues = values.length == 1 && key.endsWith('__in')
            ? values.single.split(',')
            : values;
        result[key] = <Object?>[
          for (final v in listValues) _coerceScrudScalar(v),
        ];
      }
    });
    if (result.containsKey('pageSize')) {
      final rawPageSize = result.remove('pageSize');
      if (!result.containsKey('size') &&
          !result.containsKey('limit') &&
          rawPageSize != null) {
        result['size'] = rawPageSize;
      }
    }
    return result;
  }

  static Map<String, Object?> _buildSafeScrudSearchParams(Uri uri) {
    final raw = _decodeScrudQueryParameters(uri);
    raw.remove('includeSoftDeleted');
    try {
      ScrudSearchRequest.fromParameters(raw).validate();
      return raw;
    } on SuperBackendException {
      const reserved = <String>{
        'page',
        'size',
        'pageSize',
        'offset',
        'limit',
        'cursor',
        'sort',
        'direction',
        'q',
      };
      return <String, Object?>{
        for (final e in raw.entries)
          if (reserved.contains(e.key)) e.key: e.value,
      };
    }
  }

  static Object? _coerceScrudScalar(String raw) {
    final trimmed = raw.trim();
    if (trimmed == 'true') return true;
    if (trimmed == 'false') return false;
    final asInt = int.tryParse(trimmed);
    if (asInt != null) return asInt;
    final asDouble = double.tryParse(trimmed);
    if (asDouble != null) return asDouble;
    return raw;
  }

  static BackendHttpResponse _methodNotAllowed(String method, String path) =>
      BackendHttpResponse.json(405, <String, Object?>{
        'code': 'method_not_allowed',
        'message': 'Méthode HTTP « $method » non autorisée sur « $path ».',
        'statusCode': 405,
      });

  static String _cleanPrefix(String apiPrefix) {
    final trimmed = apiPrefix.trim();
    if (trimmed.isEmpty || trimmed == '/') return '';
    final withSlash = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return withSlash.replaceAll(RegExp(r'/+$'), '');
  }

  static String _normalizePath(String rawPath) {
    if (rawPath.trim().isEmpty) return '/';
    final withLeading = rawPath.startsWith('/') ? rawPath : '/$rawPath';
    if (withLeading.length > 1 && withLeading.endsWith('/')) {
      return withLeading.replaceAll(RegExp(r'/+$'), '');
    }
    return withLeading;
  }

  static List<String> _splitSegments(String path) => path
      .split('/')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);

  void _recordTrafficEntry(BackendHttpTrafficEntry entry) {
    _trafficLog.add(entry);
    if (maxTrafficEntries > 0 && _trafficLog.length > maxTrafficEntries) {
      _trafficLog.removeRange(0, _trafficLog.length - maxTrafficEntries);
    }
    if (!_trafficStreamController.isClosed) {
      _trafficStreamController.add(entry);
    }
    notifyListeners();
    onTrafficChanged?.call();
  }

  @override
  void dispose() {
    _trafficStreamController.close();
    super.dispose();
  }
}
