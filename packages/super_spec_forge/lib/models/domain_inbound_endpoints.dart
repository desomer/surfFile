/// Catalogue DSL des points d'entrée entrants (endpoints API) d'un domaine,
/// métadonnées associées, schémas Request/Responses et historique de versions
/// ([DomainInboundEndpoints], [EndpointDetails]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:yaml/yaml.dart';

import 'domain_contracts.dart';
import 'spec_stage_chat.dart';

/// Métadonnées UI enrichissant un paramètre ou une propriété dans les arbres
/// Request / Responses d'un endpoint.
@immutable
class EndpointPropertyMeta {
  /// Crée les métadonnées d'une propriété d'endpoint.
  const EndpointPropertyMeta({
    this.description = '',
    this.example = '',
    this.format = '',
    this.deprecated = false,
  });

  /// Métadonnées vides par défaut.
  static const empty = EndpointPropertyMeta();

  /// Description fonctionnelle / Swagger du champ.
  final String description;

  /// Valeur d'exemple affichée dans la documentation et l'aperçu OpenAPI.
  final String example;

  /// Format OpenAPI optionnel (`uuid`, `date-time`, `email`, `int64`…).
  final String format;

  /// Indique si ce paramètre/champ est déprécié.
  final bool deprecated;

  /// Vrai lorsqu'aucune métadonnée n'est renseignée.
  bool get isEmpty =>
      description.trim().isEmpty &&
      example.trim().isEmpty &&
      format.trim().isEmpty &&
      !deprecated;

  /// Copie modifiée.
  EndpointPropertyMeta copyWith({
    String? description,
    String? example,
    String? format,
    bool? deprecated,
  }) => EndpointPropertyMeta(
    description: description ?? this.description,
    example: example ?? this.example,
    format: format ?? this.format,
    deprecated: deprecated ?? this.deprecated,
  );

  /// Sérialise les métadonnées de propriété.
  Map<String, Object?> toJson() => {
    if (description.isNotEmpty) 'description': description,
    if (example.isNotEmpty) 'example': example,
    if (format.isNotEmpty) 'format': format,
    if (deprecated) 'deprecated': true,
  };

  static String _stringifyMetaField(Object? raw) {
    if (raw == null) return '';
    if (raw is String) return raw;
    if (raw is num || raw is bool) return raw.toString();
    return jsonEncode(raw);
  }

  /// Désérialise les métadonnées de propriété.
  factory EndpointPropertyMeta.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Métadonnées de propriété d’endpoint invalides.');
    }
    return EndpointPropertyMeta(
      description: _stringifyMetaField(raw['description']),
      example: _stringifyMetaField(raw['example']),
      format: _stringifyMetaField(raw['format']),
      deprecated: raw['deprecated'] is bool ? raw['deprecated']! as bool : false,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EndpointPropertyMeta &&
          other.description == description &&
          other.example == example &&
          other.format == format &&
          other.deprecated == deprecated;

  @override
  int get hashCode => Object.hash(description, example, format, deprecated);
}

/// Entrée du journal des versions d'un endpoint entrant.
@immutable
class EndpointVersionEntry {
  /// Crée une entrée d'historique de version.
  EndpointVersionEntry({
    required this.version,
    required this.date,
    this.summary = '',
    this.author = '',
  }) {
    validate();
  }

  /// Version sémantique (`x.y.z`).
  final String version;

  /// Horodatage UTC de la version.
  final DateTime date;

  /// Résumé des changements apportés dans cette version.
  final String summary;

  /// Auteur optionnel de la modification.
  final String author;

  /// Vérifie les invariants de l'entrée de version.
  void validate() {
    if (!ContractDetails.versionPattern.hasMatch(version)) {
      throw const FormatException('La version doit être au format x.y.z.');
    }
  }

  /// Sérialise l'entrée de version.
  Map<String, Object?> toJson() => {
    'version': version,
    'date': date.toUtc().toIso8601String(),
    if (summary.isNotEmpty) 'summary': summary,
    if (author.isNotEmpty) 'author': author,
  };

  /// Désérialise une entrée de version.
  factory EndpointVersionEntry.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Entrée de version d’endpoint invalide.');
    }
    final version = raw['version'] as String? ?? '';
    final dateRaw = raw['date'] as String? ?? '';
    final parsedDate = DateTime.tryParse(dateRaw);
    if (parsedDate == null) {
      throw const FormatException('Date de version d’endpoint invalide.');
    }
    return EndpointVersionEntry(
      version: version,
      date: parsedDate.toUtc(),
      summary: raw['summary'] as String? ?? '',
      author: raw['author'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EndpointVersionEntry &&
          other.version == version &&
          other.date.toUtc() == date.toUtc() &&
          other.summary == summary &&
          other.author == author;

  @override
  int get hashCode => Object.hash(version, date.toUtc(), summary, author);
}

List<String> _normalizeEndpointLinkIds(Iterable<String> raw) {
  final out = <String>[];
  final seen = <String>{};
  for (final item in raw) {
    final clean = item.trim();
    if (clean.isNotEmpty && seen.add(clean)) {
      out.add(clean);
    }
  }
  return List<String>.unmodifiable(out);
}

List<String> _parseEndpointLinkIdsJson(Object? raw) {
  if (raw is! List) return const <String>[];
  return _normalizeEndpointLinkIds(
    raw.where((e) => e != null).map((e) => '$e'),
  );
}

/// Métadonnées complètes, définitions Request/Responses et documentation
/// associées à un endpoint entrant.
@immutable
class EndpointDetails {
  /// Crée les détails d'un endpoint entrant.
  EndpointDetails({
    this.title = '',
    this.description = '',
    this.operationId = '',
    this.version = '0.0.1',
    Map<ContractStage, ContractStatus> states = const {},
    this.deprecated = false,
    this.security = '',
    List<String> tags = const [],
    this.asyncProtocol = '',
    this.messageName = '',
    this.contentType = '',
    this.correlationId = '',
    this.graphqlEndpoint = '',
    this.requestSource = defaultRequestSource,
    this.responsesSource = defaultResponsesSource,
    Map<String, EndpointPropertyMeta> requestPropertyMeta = const {},
    Map<String, EndpointPropertyMeta> responsePropertyMeta = const {},
    this.environmentId,
    List<EndpointVersionEntry> versions = const [],
    this.serviceId,
    List<String> linkedUseCaseIds = const <String>[],
    List<String> linkedBusinessRuleIds = const <String>[],
    List<String> linkedSagaIds = const <String>[],
  }) : states = Map.unmodifiable(states),
       tags = List.unmodifiable(tags),
       requestPropertyMeta = Map.unmodifiable({
         for (final entry in requestPropertyMeta.entries)
           if (!entry.value.isEmpty) entry.key: entry.value,
       }),
       responsePropertyMeta = Map.unmodifiable({
         for (final entry in responsePropertyMeta.entries)
           if (!entry.value.isEmpty) entry.key: entry.value,
       }),
       versions = List.unmodifiable(versions),
       linkedUseCaseIds = _normalizeEndpointLinkIds(linkedUseCaseIds),
       linkedBusinessRuleIds = _normalizeEndpointLinkIds(
         linkedBusinessRuleIds,
       ),
       linkedSagaIds = _normalizeEndpointLinkIds(linkedSagaIds) {
    validate();
  }

  /// Gabarit YAML par défaut de l'onglet Request (REST / OpenAPI).
  static const String defaultRequestSource =
      'path:\nquery:\nheader:\ncookie:\nbody:\n';

  /// Gabarit YAML par défaut de l'onglet Responses (REST / OpenAPI).
  static const String defaultResponsesSource = '200:\n';

  /// Gabarit YAML par défaut de l'onglet Message (AsyncAPI 3.0.0).
  static const String defaultAsyncRequestSource =
      'parameters:\nheaders:\npayload:\n';

  /// Gabarit YAML par défaut de l'onglet Reply / DLQ (AsyncAPI 3.0.0).
  static const String defaultAsyncResponsesSource =
      'reply:\n  status: string!\ndlq:\n  error: string!\n';

  /// Chemin HTTP/WS par défaut d'un endpoint GraphQL.
  static const String defaultGraphQlEndpoint = '/graphql';

  /// Gabarit YAML par défaut de la requête GraphQL (`headers` + `arguments`).
  static const String defaultGraphQlRequestSource = 'headers:\narguments:\n';

  /// Gabarit YAML par défaut de la réponse GraphQL (`data` + `errors`).
  static const String defaultGraphQlResponsesSource = 'data:\nerrors:\n';

  /// Détails par défaut d'un nouvel endpoint REST.
  static final defaults = EndpointDetails();

  /// Détails par défaut d'un nouvel endpoint AsyncAPI.
  static final asyncDefaults = EndpointDetails(
    asyncProtocol: 'kafka',
    contentType: 'application/json',
    requestSource: defaultAsyncRequestSource,
    responsesSource: defaultAsyncResponsesSource,
  );

  /// Détails par défaut d'une nouvelle opération GraphQL.
  static final graphqlDefaults = EndpointDetails(
    graphqlEndpoint: defaultGraphQlEndpoint,
    contentType: 'application/json',
    requestSource: defaultGraphQlRequestSource,
    responsesSource: defaultGraphQlResponsesSource,
  );

  /// Résumé court de la route (`summary` OpenAPI).
  final String title;

  /// Documentation Markdown détaillée de la route.
  final String description;

  /// Identifiant d'opération OpenAPI optionnel (ex. `getRootPrice`).
  final String operationId;

  /// Version sémantique (`x.y.z`).
  final String version;

  /// Avancement par étape ([ContractStage]).
  final Map<ContractStage, ContractStatus> states;

  /// Indique si l'endpoint est déprécié.
  final bool deprecated;

  /// Schéma de sécurité (`''`, `public`, `bearerAuth`, `apiKey`, `oauth2`, `basicAuth`).
  final String security;

  /// Tags OpenAPI / AsyncAPI additionnels.
  final List<String> tags;

  /// Protocole broker AsyncAPI (`kafka`, `amqp`, `mqtt`, `ws`, `nats`, `redis`, `sqs`, `sns`…).
  final String asyncProtocol;

  /// Nom symbolique du message AsyncAPI (ex. `OrderCreatedEvent`).
  final String messageName;

  /// Type MIME du message (ex. `application/json`, `application/avro`).
  final String contentType;

  /// Localisation AsyncAPI de l'identifiant de corrélation (ex. `$message.header#/correlationId`).
  final String correlationId;

  /// Chemin HTTP/WS du serveur GraphQL (ex. `/graphql`, `/api/v2/graphql`).
  final String graphqlEndpoint;

  /// Chemin GraphQL effectif (`/graphql` si [graphqlEndpoint] est vide).
  String get effectiveGraphQlEndpoint => graphqlEndpoint.trim().isEmpty
      ? defaultGraphQlEndpoint
      : graphqlEndpoint.trim();

  /// Source YAML DSL de la requête (`path`, `query`, `header`, `cookie`, `body`),
  /// du message AsyncAPI (`parameters`, `headers`, `payload`) ou de l'opération
  /// GraphQL (`headers`, `arguments`).
  final String requestSource;

  /// Source YAML DSL des réponses par code HTTP (`200`, `400`, `404`…),
  /// AsyncAPI (`reply`, `dlq`) ou GraphQL (`data`, `errors`).
  final String responsesSource;

  /// Métadonnées UI des propriétés Request, indexées par chemin `JsonNode.path`.
  final Map<String, EndpointPropertyMeta> requestPropertyMeta;

  /// Métadonnées UI des propriétés Responses, indexées par chemin `JsonNode.path`.
  final Map<String, EndpointPropertyMeta> responsePropertyMeta;

  /// Identifiant ou code d'environnement sélectionné par défaut sur la fiche.
  final String? environmentId;

  /// Historique des versions de cet endpoint.
  final List<EndpointVersionEntry> versions;

  /// Identifiant optionnel du service backend propriétaire (`null` = partagé sur tout le domaine).
  final String? serviceId;

  /// Identifiants des Use Cases Design ([ApplicationUseCaseSpec.id]) explicitement liés à cet endpoint.
  final List<String> linkedUseCaseIds;

  /// Identifiants des règles de gestion ([BusinessRuleSpec.id]) explicitement liées à cet endpoint.
  final List<String> linkedBusinessRuleIds;

  /// Identifiants des Sagas Design ([OrchestrationSagaSpec.id]) explicitement liées à cet endpoint.
  final List<String> linkedSagaIds;

  /// Indique si cet endpoint est visible pour le service [targetServiceId].
  bool matchesService(String? targetServiceId) =>
      targetServiceId == null ||
      serviceId == null ||
      serviceId == targetServiceId;

  /// Vérifie les invariants des détails d'endpoint.
  void validate() {
    if (!ContractDetails.versionPattern.hasMatch(version)) {
      throw const FormatException('La version doit être au format x.y.z.');
    }
    if (serviceId != null && serviceId!.trim().isEmpty) {
      throw const FormatException(
        'EndpointDetails.serviceId ne peut pas être une chaîne vide.',
      );
    }
    for (final entry in versions) {
      entry.validate();
    }
  }

  /// Copie modifiée.
  EndpointDetails copyWith({
    String? title,
    String? description,
    String? operationId,
    String? version,
    Map<ContractStage, ContractStatus>? states,
    bool? deprecated,
    String? security,
    List<String>? tags,
    String? asyncProtocol,
    String? messageName,
    String? contentType,
    String? correlationId,
    String? graphqlEndpoint,
    String? requestSource,
    String? responsesSource,
    Map<String, EndpointPropertyMeta>? requestPropertyMeta,
    Map<String, EndpointPropertyMeta>? responsePropertyMeta,
    String? environmentId,
    bool clearEnvironmentId = false,
    List<EndpointVersionEntry>? versions,
    String? serviceId,
    bool clearServiceId = false,
    List<String>? linkedUseCaseIds,
    List<String>? linkedBusinessRuleIds,
    List<String>? linkedSagaIds,
  }) => EndpointDetails(
    title: title ?? this.title,
    description: description ?? this.description,
    operationId: operationId ?? this.operationId,
    version: version ?? this.version,
    states: states ?? this.states,
    deprecated: deprecated ?? this.deprecated,
    security: security ?? this.security,
    tags: tags ?? this.tags,
    asyncProtocol: asyncProtocol ?? this.asyncProtocol,
    messageName: messageName ?? this.messageName,
    contentType: contentType ?? this.contentType,
    correlationId: correlationId ?? this.correlationId,
    graphqlEndpoint: graphqlEndpoint ?? this.graphqlEndpoint,
    requestSource: requestSource ?? this.requestSource,
    responsesSource: responsesSource ?? this.responsesSource,
    requestPropertyMeta: requestPropertyMeta ?? this.requestPropertyMeta,
    responsePropertyMeta: responsePropertyMeta ?? this.responsePropertyMeta,
    environmentId: clearEnvironmentId
        ? null
        : (environmentId ?? this.environmentId),
    versions: versions ?? this.versions,
    serviceId: clearServiceId ? null : (serviceId ?? this.serviceId),
    linkedUseCaseIds: linkedUseCaseIds ?? this.linkedUseCaseIds,
    linkedBusinessRuleIds: linkedBusinessRuleIds ?? this.linkedBusinessRuleIds,
    linkedSagaIds: linkedSagaIds ?? this.linkedSagaIds,
  );

  /// Sérialise les détails d'endpoint en JSON.
  Map<String, Object?> toJson() => {
    'title': title,
    if (description.isNotEmpty) 'description': description,
    if (operationId.isNotEmpty) 'operationId': operationId,
    'version': version,
    'states': contractStatesToJson(states),
    if (deprecated) 'deprecated': true,
    if (security.isNotEmpty) 'security': security,
    if (tags.isNotEmpty) 'tags': tags,
    if (asyncProtocol.isNotEmpty) 'asyncProtocol': asyncProtocol,
    if (messageName.isNotEmpty) 'messageName': messageName,
    if (contentType.isNotEmpty) 'contentType': contentType,
    if (correlationId.isNotEmpty) 'correlationId': correlationId,
    if (graphqlEndpoint.isNotEmpty) 'graphqlEndpoint': graphqlEndpoint,
    'requestSource': requestSource,
    'responsesSource': responsesSource,
    if (requestPropertyMeta.isNotEmpty)
      'requestPropertyMeta': {
        for (final entry in requestPropertyMeta.entries)
          entry.key: entry.value.toJson(),
      },
    if (responsePropertyMeta.isNotEmpty)
      'responsePropertyMeta': {
        for (final entry in responsePropertyMeta.entries)
          entry.key: entry.value.toJson(),
      },
    if (environmentId != null && environmentId!.trim().isNotEmpty)
      'environmentId': environmentId,
    if (versions.isNotEmpty)
      'versions': [for (final item in versions) item.toJson()],
    if (serviceId != null) 'serviceId': serviceId,
    if (linkedUseCaseIds.isNotEmpty) 'linkedUseCaseIds': linkedUseCaseIds,
    if (linkedBusinessRuleIds.isNotEmpty)
      'linkedBusinessRuleIds': linkedBusinessRuleIds,
    if (linkedSagaIds.isNotEmpty) 'linkedSagaIds': linkedSagaIds,
  };

  /// Désérialise les détails d'endpoint depuis JSON.
  factory EndpointDetails.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Métadonnées de l’endpoint invalides.');
    }
    final rawStates = raw['states'];
    final parsedStates = rawStates is Map
        ? parseContractStatesJson(rawStates, strict: true)
        : const <ContractStage, ContractStatus>{};
    final rawTags = raw['tags'];
    final rawReqMeta = raw['requestPropertyMeta'];
    final rawResMeta = raw['responsePropertyMeta'];
    final rawVersions = raw['versions'];
    final envId = (raw['environmentId'] as String?)?.trim();
    final rawServiceId = (raw['serviceId'] as String?)?.trim();
    return EndpointDetails(
      title: raw['title'] as String? ?? '',
      description: raw['description'] as String? ?? '',
      operationId: raw['operationId'] as String? ?? '',
      version: raw['version'] as String? ?? '0.0.1',
      states: parsedStates,
      deprecated: raw['deprecated'] as bool? ?? false,
      security: raw['security'] as String? ?? '',
      tags: rawTags is List ? [for (final t in rawTags) '$t'] : const [],
      asyncProtocol: raw['asyncProtocol'] as String? ?? '',
      messageName: raw['messageName'] as String? ?? '',
      contentType: raw['contentType'] as String? ?? '',
      correlationId: raw['correlationId'] as String? ?? '',
      graphqlEndpoint: raw['graphqlEndpoint'] as String? ?? '',
      requestSource: raw['requestSource'] as String? ?? defaultRequestSource,
      responsesSource:
          raw['responsesSource'] as String? ?? defaultResponsesSource,
      requestPropertyMeta: rawReqMeta is Map
          ? {
              for (final entry in rawReqMeta.entries)
                '${entry.key}': EndpointPropertyMeta.fromJson(entry.value),
            }
          : const {},
      responsePropertyMeta: rawResMeta is Map
          ? {
              for (final entry in rawResMeta.entries)
                '${entry.key}': EndpointPropertyMeta.fromJson(entry.value),
            }
          : const {},
      environmentId: (envId == null || envId.isEmpty) ? null : envId,
      versions: rawVersions is List
          ? [for (final item in rawVersions) EndpointVersionEntry.fromJson(item)]
          : const [],
      serviceId: (rawServiceId == null || rawServiceId.isEmpty)
          ? null
          : rawServiceId,
      linkedUseCaseIds: _parseEndpointLinkIdsJson(raw['linkedUseCaseIds']),
      linkedBusinessRuleIds: _parseEndpointLinkIdsJson(
        raw['linkedBusinessRuleIds'],
      ),
      linkedSagaIds: _parseEndpointLinkIdsJson(raw['linkedSagaIds']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EndpointDetails &&
          other.title == title &&
          other.description == description &&
          other.operationId == operationId &&
          other.version == version &&
          mapEquals(other.states, states) &&
          other.deprecated == deprecated &&
          other.security == security &&
          listEquals(other.tags, tags) &&
          other.asyncProtocol == asyncProtocol &&
          other.messageName == messageName &&
          other.contentType == contentType &&
          other.correlationId == correlationId &&
          other.graphqlEndpoint == graphqlEndpoint &&
          other.requestSource == requestSource &&
          other.responsesSource == responsesSource &&
          mapEquals(other.requestPropertyMeta, requestPropertyMeta) &&
          mapEquals(other.responsePropertyMeta, responsePropertyMeta) &&
          other.environmentId == environmentId &&
          listEquals(other.versions, versions) &&
          other.serviceId == serviceId &&
          listEquals(other.linkedUseCaseIds, linkedUseCaseIds) &&
          listEquals(other.linkedBusinessRuleIds, linkedBusinessRuleIds) &&
          listEquals(other.linkedSagaIds, linkedSagaIds);

  @override
  int get hashCode => Object.hashAll([
    title,
    description,
    operationId,
    version,
    Object.hashAllUnordered([
      for (final e in states.entries) Object.hash(e.key, e.value),
    ]),
    deprecated,
    security,
    Object.hashAll(tags),
    asyncProtocol,
    messageName,
    contentType,
    correlationId,
    graphqlEndpoint,
    requestSource,
    responsesSource,
    Object.hashAllUnordered([
      for (final e in requestPropertyMeta.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAllUnordered([
      for (final e in responsePropertyMeta.entries) Object.hash(e.key, e.value),
    ]),
    environmentId,
    Object.hashAll(versions),
    serviceId,
    Object.hashAll(linkedUseCaseIds),
    Object.hashAll(linkedBusinessRuleIds),
    Object.hashAll(linkedSagaIds),
  ]);
}

/// Source YAML DSL des points d'entrée entrants, arbre aux ID stables et
/// métadonnées indexées par ID d'endpoint.
///
/// Accepte aussi bien des routes regroupées par rubrique/contrôleur :
/// ```yaml
/// prices:
///   GET /root/price:
///   POST /root/price:
/// ```
/// que des routes déclarées directement à la racine :
/// ```yaml
/// GET /root/price:
/// POST /root/price:
/// ```
@immutable
class DomainInboundEndpoints {
  const DomainInboundEndpoints._(
    this.source,
    this.roots,
    this.removed,
    this.details, {
    this.chatMessages = const <SpecChatMessage>[],
  });

  /// Méthodes HTTP REST reconnues par [Yaml2JsonSchemasParser].
  static const List<String> httpMethods = <String>[
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
    'HEAD',
    'OPTIONS',
  ];

  /// Opérations AsyncAPI 3.0.0 entrantes (consommateurs uniquement) reconnues
  /// dans les points d'entrée entrants.
  static const List<String> asyncMethods = <String>[
    'SUBSCRIBE',
    'RECEIVE',
  ];

  /// Opérations GraphQL reconnues dans les points d'entrée entrants.
  static const List<String> graphqlMethods = <String>[
    'QUERY',
    'MUTATION',
    'SUBSCRIPTION',
  ];

  /// Toutes les méthodes/opérations prises en charge (REST + AsyncAPI + GraphQL).
  static const List<String> allMethods = <String>[
    ...httpMethods,
    ...asyncMethods,
    ...graphqlMethods,
  ];

  /// Protocoles broker proposés pour les canaux AsyncAPI.
  static const List<String> asyncProtocols = <String>[
    'kafka',
    'amqp',
    'mqtt',
    'ws',
    'nats',
    'redis',
    'sqs',
    'sns',
    'googlepubsub',
    'stomp',
  ];

  /// Content-Types courants pour les messages AsyncAPI.
  static const List<String> asyncContentTypes = <String>[
    'application/json',
    'application/avro',
    'application/protobuf',
    'application/cloudevents+json',
  ];

  /// Schémas de sécurité proposés dans les formulaires d'endpoint.
  static const List<String> securitySchemes = <String>[
    '',
    'public',
    'bearerAuth',
    'apiKey',
    'oauth2',
    'basicAuth',
  ];

  /// Document initial vierge prêt à recevoir des routes REST, GraphQL et canaux AsyncAPI.
  static final DomainInboundEndpoints empty = parse(
    '# Exemple REST, GraphQL & AsyncAPI :\n'
    '# rest:\n'
    '#   GET /root/price/{sku:uuid}?currency:string!&limit:int=20:\n'
    '# graphql:\n'
    '#   QUERY companyById:\n'
    '# events:\n'
    '#   SUBSCRIBE orders.{orderId:uuid}.created:\n'
    'rest:\n',
  );

  /// Source YAML brute éditée dans `SuperCode`.
  final String source;

  /// Nœuds racines (rubriques ou endpoints directs) aux ID stables.
  final List<JsonNode> roots;

  /// Sous-arbres supprimés ([JsonModel.removedNodes]) permettant de restaurer
  /// l'ID et les détails d'un endpoint coupé puis recollé.
  final List<JsonNode> removed;

  /// Détails (titre, version, Request/Responses DSL, docs…) indexés par [JsonNode.id].
  final Map<String, EndpointDetails> details;

  /// Historique de conversation IA « Points d'entrée entrants » du domaine.
  final List<SpecChatMessage> chatMessages;

  static Yaml2JsonSchemasParser _parser({Set<String> externalTypes = const {}}) =>
      Yaml2JsonSchemasParser(externalTypes: externalTypes);

  /// Extrait la méthode HTTP d'un nœud endpoint.
  static String methodOf(JsonNode node) {
    final prop = node.properties['method'];
    if (prop is String && prop.isNotEmpty) return prop.toUpperCase();
    final idx = node.name.indexOf(' ');
    return idx > 0 ? node.name.substring(0, idx).toUpperCase() : 'GET';
  }

  /// Extrait le chemin URL brut d'un nœud endpoint (ex. `/root/price/{sku:uuid}?limit:int=20`).
  static String pathOf(JsonNode node) {
    final prop = node.properties['path'];
    if (prop is String && prop.isNotEmpty) return prop;
    final idx = node.name.indexOf(' ');
    return idx > 0 ? node.name.substring(idx + 1).trim() : node.name;
  }

  /// Analyse l'URL d'un endpoint pour en extraire le chemin OpenAPI 3.0.3
  /// ainsi que les paramètres `path` et `query`.
  static ParsedEndpointUrl parsedUrlOf(JsonNode node) =>
      Yaml2JsonSchemasParser.parseEndpointUrl(pathOf(node));

  /// Chemin normalisé OpenAPI 3.0.3 (ex. `/root/price/{sku}`).
  static String openApiPathOf(JsonNode node) => parsedUrlOf(node).openApiPath;

  /// Retourne `true` si [node] est un nœud de type `endpoint`.
  static bool isEndpoint(JsonNode node) =>
      node.type == Yaml2JsonSchemasParser.endpointType;

  /// Retourne `true` si [node] est un canal / consommateur AsyncAPI entrant
  /// (`SUBSCRIBE`, `RECEIVE`).
  static bool isAsyncEndpoint(JsonNode node) =>
      node.properties['protocol'] == 'asyncapi' ||
      asyncMethods.contains(methodOf(node));

  /// Retourne `true` si [node] est une opération GraphQL entrante
  /// (`QUERY`, `MUTATION`, `SUBSCRIPTION`).
  static bool isGraphQlEndpoint(JsonNode node) =>
      node.properties['protocol'] == 'graphql' ||
      graphqlMethods.contains(methodOf(node));

  /// Retourne `true` si [node] est un endpoint HTTP REST (ni AsyncAPI ni GraphQL).
  static bool isRestEndpoint(JsonNode node) =>
      isEndpoint(node) && !isAsyncEndpoint(node) && !isGraphQlEndpoint(node);

  /// Nom d'opération GraphQL (ex. `companyById`) ou chemin URL normalisé.
  static String operationNameOf(JsonNode node) => pathOf(node).trim();

  /// Retourne `true` si [node] est une déclaration de type SDL partagé
  /// (`interface`, `input`, `type ... implements ...`) en racine du document.
  static bool isSchemaType(JsonNode node) =>
      node.type == Yaml2JsonSchemasParser.objectType &&
      (node.properties.containsKey('kind') ||
          node.properties.containsKey('implements'));

  /// Analyse la signature inline d'une opération GraphQL (`QUERY nom(a:id!): Type?`).
  static ParsedGraphQlOperation? parsedGraphQlOperationOf(JsonNode node) {
    if (!isGraphQlEndpoint(node)) return null;
    final returns = node.properties['returns'] as String?;
    try {
      return Yaml2JsonSchemasParser.parseGraphQlOperation(
        node.name,
        returnType: returns,
      );
    } on FormatException {
      return ParsedGraphQlOperation(
        method: methodOf(node),
        name: operationNameOf(node),
        arguments: const <ParsedUrlParam>[],
        returnType: returns,
      );
    }
  }

  /// Synchronise la section `arguments:` d'une source `requestSource` GraphQL
  /// avec les arguments déclarés dans la signature inline `QUERY nom(...)`.
  static String syncGraphQlRequestSource(
    String currentSource,
    List<ParsedUrlParam> nextArgs, {
    List<ParsedUrlParam> prevArgs = const <ParsedUrlParam>[],
  }) {
    if (nextArgs.isEmpty && prevArgs.isEmpty) return currentSource;
    final normalized = currentSource.replaceAll('\r\n', '\n');
    final hadTrailingNewline = normalized.isEmpty || normalized.endsWith('\n');
    final lines = normalized.isEmpty
        ? EndpointDetails.defaultGraphQlRequestSource.trimRight().split('\n')
        : (normalized.endsWith('\n')
              ? normalized.substring(0, normalized.length - 1).split('\n')
              : normalized.split('\n'));

    _syncRequestSection(
      lines,
      sectionName: 'arguments',
      nextParams: nextArgs,
      prevParams: prevArgs,
      insertAfterSection: 'headers',
    );

    final joined = lines.join('\n');
    return hadTrailingNewline ? '$joined\n' : joined;
  }

  /// Synchronise la section `data:` d'une source `responsesSource` GraphQL
  /// avec le type de retour inline (`QUERY nom(...): ReturnType`).
  static String syncGraphQlResponsesSource(
    String currentSource,
    String? nextReturnType, {
    String? prevReturnType,
  }) {
    final next = nextReturnType?.trim() ?? '';
    final prev = prevReturnType?.trim() ?? '';
    if (next.isEmpty && prev.isEmpty) return currentSource;

    final normalized = currentSource.replaceAll('\r\n', '\n');
    final hadTrailingNewline = normalized.isEmpty || normalized.endsWith('\n');
    final lines = normalized.isEmpty
        ? EndpointDetails.defaultGraphQlResponsesSource.trimRight().split('\n')
        : (normalized.endsWith('\n')
              ? normalized.substring(0, normalized.length - 1).split('\n')
              : normalized.split('\n'));

    final dataHeaderPattern = RegExp(r'^data\s*:(.*)$');
    final dataIdx = lines.indexWhere(dataHeaderPattern.hasMatch);

    if (next.isNotEmpty) {
      if (dataIdx < 0) {
        lines.insert(0, 'data: $next');
      } else {
        final match = dataHeaderPattern.firstMatch(lines[dataIdx])!;
        final rawRest = match[1]!.trim();
        final currentScalar = rawRest.startsWith('#') ? '' : rawRest;
        final sectionEnd = _sectionEndIndex(lines, dataIdx);
        var hasNestedChildren = false;
        for (var i = dataIdx + 1; i < sectionEnd; i++) {
          final l = lines[i].trim();
          if (l.isNotEmpty && !l.startsWith('#')) {
            hasNestedChildren = true;
            break;
          }
        }
        if (!hasNestedChildren &&
            (currentScalar.isEmpty ||
                prev != next ||
                currentScalar == prev)) {
          lines[dataIdx] = 'data: $next';
        }
      }
    } else if (prev.isNotEmpty && dataIdx >= 0) {
      final match = dataHeaderPattern.firstMatch(lines[dataIdx])!;
      final currentScalar = match[1]!.trim();
      if (currentScalar == prev) {
        lines[dataIdx] = 'data:';
      }
    }

    final joined = lines.join('\n');
    return hadTrailingNewline ? '$joined\n' : joined;
  }

  /// Gabarit YAML `Request` (REST), `Message` (AsyncAPI) ou `Arguments & Headers`
  /// (GraphQL) pré-rempli avec les paramètres extraits de [rawUrl].
  static String defaultRequestSourceForUrl(
    String rawUrl, {
    bool isAsync = false,
    bool isGraphQl = false,
  }) {
    if (isGraphQl) return EndpointDetails.defaultGraphQlRequestSource;
    return syncRequestSourceWithUrl(
      isAsync
          ? EndpointDetails.defaultAsyncRequestSource
          : EndpointDetails.defaultRequestSource,
      rawUrl,
      isAsync: isAsync,
    );
  }

  /// Synchronise les sections `path:`/`query:` (REST) ou `parameters:` (AsyncAPI)
  /// d'une source YAML avec les paramètres déclarés dans [rawUrl].
  static String syncRequestSourceWithUrl(
    String currentSource,
    String rawUrl, {
    String? previousRawUrl,
    bool isAsync = false,
  }) {
    final nextUrl = Yaml2JsonSchemasParser.parseEndpointUrl(rawUrl);
    final prevUrl = previousRawUrl == null
        ? null
        : Yaml2JsonSchemasParser.parseEndpointUrl(previousRawUrl);
    if (nextUrl.pathParams.isEmpty &&
        nextUrl.queryParams.isEmpty &&
        (prevUrl == null ||
            (prevUrl.pathParams.isEmpty && prevUrl.queryParams.isEmpty))) {
      return currentSource;
    }

    final normalized = currentSource.replaceAll('\r\n', '\n');
    final hadTrailingNewline = normalized.isEmpty || normalized.endsWith('\n');
    final fallbackTemplate = isAsync
        ? EndpointDetails.defaultAsyncRequestSource
        : EndpointDetails.defaultRequestSource;
    final lines = normalized.isEmpty
        ? fallbackTemplate.trimRight().split('\n')
        : (normalized.endsWith('\n')
              ? normalized.substring(0, normalized.length - 1).split('\n')
              : normalized.split('\n'));

    _syncRequestSection(
      lines,
      sectionName: isAsync ? 'parameters' : 'path',
      nextParams: nextUrl.pathParams,
      prevParams: prevUrl?.pathParams ?? const [],
      insertAfterSection: null,
    );
    if (!isAsync || nextUrl.queryParams.isNotEmpty) {
      _syncRequestSection(
        lines,
        sectionName: 'query',
        nextParams: nextUrl.queryParams,
        prevParams: prevUrl?.queryParams ?? const [],
        insertAfterSection: isAsync ? 'parameters' : 'path',
      );
    }

    final joined = lines.join('\n');
    return hadTrailingNewline ? '$joined\n' : joined;
  }

  static void _syncRequestSection(
    List<String> lines, {
    required String sectionName,
    required List<ParsedUrlParam> nextParams,
    required List<ParsedUrlParam> prevParams,
    required String? insertAfterSection,
  }) {
    if (nextParams.isEmpty && prevParams.isEmpty) return;

    final sectionHeaderPattern = RegExp('^$sectionName\\s*:(?:\\s*#.*)?\$');
    var headerIndex = lines.indexWhere(sectionHeaderPattern.hasMatch);

    if (headerIndex < 0) {
      if (nextParams.isEmpty) return;
      var insertAt = 0;
      if (insertAfterSection != null) {
        final anchorPattern = RegExp(
          '^$insertAfterSection\\s*:(?:\\s*#.*)?\$',
        );
        final anchorIndex = lines.indexWhere(anchorPattern.hasMatch);
        if (anchorIndex >= 0) {
          insertAt = _sectionEndIndex(lines, anchorIndex);
        }
      }
      lines.insert(insertAt, '$sectionName:');
      headerIndex = insertAt;
    }

    final sectionEnd = _sectionEndIndex(lines, headerIndex);
    final childPattern = RegExp(
      r'^([ \t]+)([A-Za-z_][\w-]*)(?:\[\])?[!?]{0,2}\s*:(.*)$',
    );

    // Détecte les clés directes existantes dans la section.
    int? directIndentLen;
    String indent = '  ';
    final existingIndexByName = <String, int>{};
    for (var i = headerIndex + 1; i < sectionEnd; i++) {
      final line = lines[i];
      if (line.trim().isEmpty || line.trimLeft().startsWith('#')) continue;
      final match = childPattern.firstMatch(line);
      if (match == null) continue;
      final lineIndent = match[1]!;
      directIndentLen ??= lineIndent.length;
      if (lineIndent.length == directIndentLen) {
        indent = lineIndent;
        existingIndexByName[match[2]!] = i;
      }
    }

    final nextByName = <String, ParsedUrlParam>{
      for (final p in nextParams) p.name: p,
    };
    final prevByName = <String, ParsedUrlParam>{
      for (final p in prevParams) p.name: p,
    };

    // 1. Mettre à jour les paramètres existants dont le type inline dans l'URL
    //    vient d'être précisé ou modifié.
    for (final param in nextParams) {
      final idx = existingIndexByName[param.name];
      if (idx == null) continue;
      final prev = prevByName[param.name];
      final explicitChanged =
          param.hasExplicitType &&
          (prev == null ||
              !prev.hasExplicitType ||
              prev.typeExpression != param.typeExpression);
      if (explicitChanged) {
        lines[idx] = '$indent${param.name}: ${param.typeExpression}';
      }
    }

    // 2. Supprimer les paramètres qui étaient pilotés par l'URL précédente et
    //    ont été retirés de la nouvelle URL (en descendant pour préserver les index).
    final indicesToRemove = <int>[];
    for (final prev in prevParams) {
      if (!nextByName.containsKey(prev.name)) {
        final idx = existingIndexByName[prev.name];
        if (idx != null) indicesToRemove.add(idx);
      }
    }
    indicesToRemove.sort((a, b) => b.compareTo(a));
    var adjustedEnd = sectionEnd;
    for (final idx in indicesToRemove) {
      lines.removeAt(idx);
      adjustedEnd--;
    }

    // 3. Insérer les nouveaux paramètres dans l'ordre de l'URL avant d'éventuelles
    //    lignes vides de fin de section.
    var insertPos = adjustedEnd;
    while (insertPos > headerIndex + 1 &&
        lines[insertPos - 1].trim().isEmpty) {
      insertPos--;
    }
    for (final param in nextParams) {
      if (existingIndexByName.containsKey(param.name)) continue;
      lines.insert(insertPos, '$indent${param.name}: ${param.typeExpression}');
      insertPos++;
    }
  }

  static int _sectionEndIndex(List<String> lines, int headerIndex) {
    var i = headerIndex + 1;
    while (i < lines.length) {
      final line = lines[i];
      if (line.trim().isNotEmpty &&
          !line.startsWith(' ') &&
          !line.startsWith('\t')) {
        break;
      }
      i++;
    }
    return i;
  }

  /// Déclarations de types SDL partagés (`interface`, `input`, `type ... implements ...`)
  /// présentes en racine du document.
  List<JsonNode> get schemaTypes => [
    for (final root in roots)
      if (isSchemaType(root)) root,
  ];

  /// Noms des types SDL partagés déclarés en racine du document.
  Set<String> get schemaTypeNames => {
    for (final node in schemaTypes) node.name,
  };

  /// Liste à plat de tous les nœuds endpoint (racines ou dans des rubriques).
  List<JsonNode> get endpoints => [
    for (final root in roots)
      if (isEndpoint(root))
        root
      else if (!isSchemaType(root))
        for (final child in root.children)
          if (isEndpoint(child)) child,
  ];

  /// Retrouve l'endpoint courant d'ID [id], ou `null` s'il n'existe plus.
  JsonNode? endpointById(String? id) {
    if (id == null) return null;
    for (final ep in endpoints) {
      if (ep.id == id) return ep;
    }
    return null;
  }

  /// Détails effectifs d'un endpoint (ou valeurs par défaut REST / AsyncAPI / GraphQL).
  EndpointDetails detailsFor(String id) {
    final stored = details[id];
    if (stored != null) return stored;
    final node = endpointById(id);
    if (node != null) {
      if (isAsyncEndpoint(node)) return EndpointDetails.asyncDefaults;
      if (isGraphQlEndpoint(node)) return EndpointDetails.graphqlDefaults;
    }
    return EndpointDetails.defaults;
  }

  /// Parse une nouvelle source YAML en générant des IDs initiaux.
  static DomainInboundEndpoints parse(
    String source, {
    Set<String> externalTypes = const {},
  }) {
    final model = _parser(externalTypes: externalTypes).model('endpoints', source);
    return _publish(source, model.nodes, model.removedNodes, const {});
  }

  /// Applique une nouvelle source YAML en conservant au maximum les IDs et
  /// métadonnées des endpoints existants ou récemment supprimés.
  DomainInboundEndpoints patch(
    String next, {
    Map<String, EndpointDetails>? details,
    Set<String> externalTypes = const {},
    String? defaultServiceId,
  }) {
    final previousPathsById = <String, String>{
      for (final ep in endpoints) ep.id: pathOf(ep),
    };
    final previousGraphQlOpsById = <String, ParsedGraphQlOperation>{
      for (final ep in endpoints)
        if (isGraphQlEndpoint(ep)) ep.id: ?parsedGraphQlOperationOf(ep),
    };
    final model = JsonModel(
      name: 'endpoints',
      json: null,
      nodes: roots,
      removedNodes: removed,
    );
    _parser(externalTypes: externalTypes).patch(model, next);
    final baseDetails = details ?? this.details;
    final trimmedService = defaultServiceId?.trim();
    Map<String, EndpointDetails> effectiveDetails = baseDetails;
    if (trimmedService != null && trimmedService.isNotEmpty) {
      final enriched = Map<String, EndpointDetails>.of(baseDetails);
      for (final root in model.nodes) {
        if (isSchemaType(root)) continue;
        final candidates = isEndpoint(root) ? <JsonNode>[root] : root.children;
        for (final ep in candidates) {
          if (isEndpoint(ep) &&
              !previousPathsById.containsKey(ep.id) &&
              !enriched.containsKey(ep.id)) {
            final base = isAsyncEndpoint(ep)
                ? EndpointDetails.asyncDefaults
                : (isGraphQlEndpoint(ep)
                      ? EndpointDetails.graphqlDefaults
                      : EndpointDetails.defaults);
            enriched[ep.id] = base.copyWith(serviceId: trimmedService);
          }
        }
      }
      effectiveDetails = enriched;
    }
    return _publish(
      next,
      model.nodes,
      model.removedNodes,
      effectiveDetails,
      previousPathsById: previousPathsById,
      previousGraphQlOpsById: previousGraphQlOpsById,
      chatMessages: chatMessages,
    );
  }

  /// Met à jour uniquement les métadonnées [detail] de l'endpoint [id].
  DomainInboundEndpoints withDetails(String id, EndpointDetails detail) {
    if (endpointById(id) == null) {
      throw FormatException('Endpoint introuvable : $id.');
    }
    detail.validate();
    return DomainInboundEndpoints._(
      source,
      roots,
      removed,
      Map.unmodifiable({...details, id: detail}),
      chatMessages: chatMessages,
    );
  }

  /// Retourne une copie dont l'historique de chat IA est remplacé par [messages].
  DomainInboundEndpoints withChatMessages(List<SpecChatMessage> messages) =>
      DomainInboundEndpoints._(
        source,
        roots,
        removed,
        details,
        chatMessages: List<SpecChatMessage>.unmodifiable(messages),
      );

  /// Modifie la méthode HTTP dans le DSL (sans reformater les autres lignes)
  /// et/ou les métadonnées d'un endpoint.
  DomainInboundEndpoints edit(
    JsonNode node, {
    String? method,
    EndpointDetails? detail,
    Set<String> externalTypes = const {},
  }) {
    final live = endpointById(node.id);
    if (live == null) {
      throw FormatException('Endpoint introuvable : ${node.path}.');
    }
    final nextMethod = (method ?? methodOf(live)).toUpperCase();
    if (!allMethods.contains(nextMethod)) {
      throw FormatException('Méthode / opération inconnue : $nextMethod.');
    }
    final nextDetails = detail == null
        ? details
        : {...details, live.id: detail};
    if (nextMethod == methodOf(live)) {
      return detail == null ? this : withDetails(live.id, detail);
    }
    final yaml = loadYamlNode(source);
    YamlMap? container;
    if (live.parent == null) {
      container = yaml is YamlMap ? yaml : null;
    } else {
      final parentNode = yaml is YamlMap ? yaml.nodes[live.parent!.name] : null;
      container = parentNode is YamlMap ? parentNode : null;
    }
    YamlScalar? keyScalar;
    if (container != null) {
      for (final key in container.nodes.keys) {
        if (key is YamlScalar && '${key.value}'.trim() == live.name) {
          keyScalar = key;
          break;
        }
      }
    }
    if (keyScalar == null) {
      throw FormatException(
        'Modifiez la méthode de ${live.path} directement dans le DSL.',
      );
    }
    final newKey = live.name.replaceFirst(RegExp(r'^[A-Za-z]+'), nextMethod);
    final nextSource = source.replaceRange(
      keyScalar.span.start.offset,
      keyScalar.span.end.offset,
      newKey,
    );
    return patch(
      nextSource,
      details: nextDetails,
      externalTypes: externalTypes,
    );
  }

  static DomainInboundEndpoints _publish(
    String source,
    List<JsonNode> roots,
    List<JsonNode> removed,
    Map<String, EndpointDetails> details, {
    Map<String, String> previousPathsById = const {},
    Map<String, ParsedGraphQlOperation> previousGraphQlOpsById = const {},
    List<SpecChatMessage> chatMessages = const <SpecChatMessage>[],
  }) {
    void validateEndpointMethod(JsonNode ep) {
      final method = methodOf(ep);
      if (!allMethods.contains(method)) {
        throw FormatException(
          '${ep.path} : opération « $method » non autorisée dans les points '
          'd’entrée entrants (utilisez GET/POST/PUT/PATCH/DELETE/HEAD/OPTIONS, '
          'QUERY/MUTATION/SUBSCRIPTION pour GraphQL ou SUBSCRIBE/RECEIVE pour '
          'un message entrant).',
        );
      }
    }

    for (final root in roots) {
      if (isEndpoint(root)) {
        validateEndpointMethod(root);
        continue;
      }
      if (isSchemaType(root)) {
        continue;
      }
      if ((root.type != Yaml2JsonSchemasParser.objectType &&
              root.type != 'null') ||
          root.properties.isNotEmpty) {
        throw FormatException(
          '${root.name} : rubrique ou endpoint (ex. GET /chemin, QUERY nom) attendu.',
        );
      }
      for (final child in root.children) {
        if (!isEndpoint(child)) {
          throw FormatException(
            '${child.path} : endpoint attendu (ex. GET /chemin, QUERY nom, SUBSCRIBE canal…).',
          );
        }
        validateEndpointMethod(child);
      }
    }
    final ids = {for (final node in _walk([...roots, ...removed])) node.id};
    final nextDetails = <String, EndpointDetails>{
      for (final entry in details.entries)
        if (ids.contains(entry.key)) entry.key: entry.value,
    };

    // Synchronise automatiquement les paramètres URL ({param:type}, :param, ?query)
    // dans la section path:/query: (REST) ou parameters: (AsyncAPI) de requestSource,
    // ainsi que les signatures GraphQL inline dans arguments:/data:.
    for (final node in _walk(roots)) {
      if (!isEndpoint(node)) continue;
      final isAsync = isAsyncEndpoint(node);
      final isGraphQl = isGraphQlEndpoint(node);
      final existing = nextDetails[node.id];
      if (isGraphQl) {
        final base = existing ?? EndpointDetails.graphqlDefaults;
        final nextOp = parsedGraphQlOperationOf(node);
        final prevOp = previousGraphQlOpsById[node.id];
        var syncedRequest = base.requestSource;
        var syncedResponses = base.responsesSource;
        if (nextOp != null) {
          syncedRequest = syncGraphQlRequestSource(
            syncedRequest,
            nextOp.arguments,
            prevArgs: prevOp?.arguments ?? const <ParsedUrlParam>[],
          );
          syncedResponses = syncGraphQlResponsesSource(
            syncedResponses,
            nextOp.returnType,
            prevReturnType: prevOp?.returnType,
          );
        }
        if (existing == null ||
            syncedRequest != base.requestSource ||
            syncedResponses != base.responsesSource) {
          nextDetails[node.id] = base.copyWith(
            requestSource: syncedRequest,
            responsesSource: syncedResponses,
          );
        }
        continue;
      }
      final rawUrl = pathOf(node);
      final prevRawUrl = previousPathsById[node.id];
      final base =
          existing ??
          (isAsync ? EndpointDetails.asyncDefaults : EndpointDetails.defaults);
      final syncedRequest = syncRequestSourceWithUrl(
        base.requestSource,
        rawUrl,
        previousRawUrl: prevRawUrl,
        isAsync: isAsync,
      );
      if (existing == null && isAsync) {
        nextDetails[node.id] = base.copyWith(requestSource: syncedRequest);
      } else if (syncedRequest != base.requestSource) {
        nextDetails[node.id] = base.copyWith(requestSource: syncedRequest);
      }
    }

    return DomainInboundEndpoints._(
      source,
      List.unmodifiable(roots),
      List.unmodifiable(removed),
      Map<String, EndpointDetails>.unmodifiable(nextDetails),
      chatMessages: List<SpecChatMessage>.unmodifiable(chatMessages),
    );
  }

  static Iterable<JsonNode> _walk(List<JsonNode> nodes) sync* {
    for (final node in nodes) {
      yield node;
      yield* _walk(node.children);
    }
  }

  /// Sérialise le document d'endpoints entrants en JSON.
  Map<String, Object?> toJson() => {
    'source': source,
    'nodes': [for (final node in roots) _nodeToJson(node)],
    if (removed.isNotEmpty)
      'removed': [for (final node in removed) _nodeToJson(node)],
    'details': {for (final e in details.entries) e.key: e.value.toJson()},
    if (chatMessages.isNotEmpty)
      'chatMessages': [for (final msg in chatMessages) _messageToJson(msg)],
  };

  static Map<String, Object?> _messageToJson(SpecChatMessage message) => message
      .copyWith(
        attachments: [
          for (final a in message.attachments)
            VibeChatAttachment(
              name: a.name,
              mimeType: a.mimeType,
              bytes: Uint8List(0),
            ),
        ],
      )
      .toJson();

  static Map<String, Object?> _nodeToJson(JsonNode node) => {
    'id': node.id,
    'name': node.name,
    'type': node.type,
    if (node.value != null && !node.isContainer) 'value': node.value,
    if (node.properties.isNotEmpty) 'properties': node.properties,
    if (node.children.isNotEmpty)
      'children': [for (final child in node.children) _nodeToJson(child)],
  };

  static List<JsonNode> _restore(
    Object? raw,
    JsonNode? parent,
    Set<String>? ids,
  ) {
    if (raw is! List) {
      throw const FormatException('Arbre d’endpoints invalide.');
    }
    final nodes = <JsonNode>[];
    for (final item in raw) {
      if (item case {'id': String id, 'name': String name, 'type': String type}
          when ids?.add(id) ?? true) {
        final rawProps = item['properties'];
        final props = rawProps is Map
            ? Map<String, Object?>.from(rawProps)
            : <String, Object?>{};
        final node = JsonNode(
          id: id,
          name: name,
          type: type,
          value: item['value'],
          parent: parent,
          properties: props,
        );
        node.children.addAll(_restore(item['children'] ?? const [], node, ids));
        nodes.add(node);
      } else {
        throw const FormatException('Nœud d’endpoint invalide.');
      }
    }
    return nodes;
  }

  /// Désérialise le document d'endpoints entrants depuis JSON.
  factory DomainInboundEndpoints.fromJson(Object? raw) {
    if (raw case {
      'source': String source,
      'details': Map<String, dynamic> rawDetails,
    }) {
      final parsedDetails = rawDetails.map(
        (key, value) => MapEntry(key, EndpointDetails.fromJson(value)),
      );
      final rawChat = raw['chatMessages'];
      final parsedChat = rawChat is List
          ? List<SpecChatMessage>.unmodifiable(<SpecChatMessage>[
              for (final msg in rawChat)
                if (msg is Map)
                  SpecChatMessage.fromJson(Map<String, Object?>.from(msg)),
            ])
          : const <SpecChatMessage>[];
      final rawNodes = raw['nodes'];
      if (rawNodes == null) {
        final fresh = parse(source);
        return _publish(
          source,
          fresh.roots,
          fresh.removed,
          parsedDetails,
          chatMessages: parsedChat,
        );
      }
      return DomainInboundEndpoints._(
        source,
        List.unmodifiable(_restore(rawNodes, null, {})),
        List.unmodifiable(_restore(raw['removed'] ?? const [], null, null)),
        Map.unmodifiable(parsedDetails),
        chatMessages: parsedChat,
      );
    }
    throw const FormatException('Document de points d’entrée entrants invalide.');
  }

  /// Compte les propriétés feuilles d'un arbre parsé de Request ou Responses.
  static int countLeafProperties(List<JsonNode> sections) {
    var count = 0;
    void walk(JsonNode node) {
      if (node.children.isEmpty) {
        if (node.type != 'null' && node.type != Yaml2JsonSchemasParser.objectType) {
          count++;
        }
        return;
      }
      for (final child in node.children) {
        walk(child);
      }
    }

    for (final section in sections) {
      for (final child in section.children) {
        walk(child);
      }
    }
    return count;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DomainInboundEndpoints &&
          other.source == source &&
          mapEquals(other.details, details) &&
          listEquals(other.chatMessages, chatMessages);

  @override
  int get hashCode => Object.hash(
    source,
    Object.hashAllUnordered([
      for (final e in details.entries) Object.hash(e.key, e.value),
    ]),
    Object.hashAll(chatMessages),
  );
}
