/// Catalogue DSL des appels et événements sortants d'un domaine, contrats API
/// externes, règles d'Anti-Corruption Layer (mapping Modèle ↔ API externe,
/// traduction d'erreurs) et politiques de résilience ([DomainOutboundMappings]).
library;

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;
import 'package:super_schema_dsl/super_schema_dsl.dart';
import 'package:yaml/yaml.dart';

import 'business_object_spec.dart';
import 'domain_contracts.dart';
import 'domain_inbound_endpoints.dart';
import 'schema_type_index.dart';
import 'spec_stage_chat.dart';

/// Origine de la valeur côté aller (`Domaine → API externe`) ou côté retour.
enum OutboundFieldSourceKind {
  /// Attribut d'un modèle, DTO ou Value Object du domaine (ex. `totalAmount`, `customer.email`).
  domainField('Champ Modèle', 'Modèle'),

  /// Constante littérale injectée dans l'appel externe (ex. `"v2"`, `true`, `100`).
  constant('Constante', 'Const'),

  /// Variable d'environnement ou secret issu du catalogue du domaine (ex. `STRIPE_ACCOUNT_ID`).
  envSecret('Variable / Secret', 'Env/Secret'),

  /// Donnée technique de contexte d'exécution (ex. `correlationId`, `nowUtc`, `idempotencyKey`).
  context('Contexte technique', 'Contexte');

  const OutboundFieldSourceKind(this.label, this.shortLabel);

  /// Libellé affiché dans les formulaires.
  final String label;

  /// Libellé compact affiché dans les badges de table.
  final String shortLabel;

  /// Désérialise une origine de champ (`domainField` par défaut).
  static OutboundFieldSourceKind fromJson(Object? raw) {
    if (raw is String) {
      for (final kind in values) {
        if (kind.name == raw.trim()) return kind;
      }
    }
    return OutboundFieldSourceKind.domainField;
  }
}

/// Nature de la transformation appliquée lors du mapping entre deux champs.
enum OutboundTransformKind {
  /// Copie directe de même nom et type compatible.
  direct('Direct', '='),

  /// Renommage de clé sans altération de valeur (ex. `orderId` → `order_id`).
  rename('Renommage', '⇄'),

  /// Expression ou formule de conversion (ex. `(amount * 100).round()`, `value.toUpperCase()`).
  formula('Formule / Conversion', 'ƒ(x)'),

  /// Table de correspondance d'énumération (ex. `paid -> succeeded, failed -> canceled`).
  enumMap('Table Enum', 'Enum'),

  /// Formatage ou parsing de date/heure (ex. `ISO-8601 UTC`, `yyyy-MM-dd`, `epochSeconds`).
  dateFormat('Format Date', 'Date');

  const OutboundTransformKind(this.label, this.badge);

  /// Libellé affiché dans les listes déroulantes.
  final String label;

  /// Symbole court affiché dans la colonne centrale du double arbre.
  final String badge;

  /// Désérialise un type de transformation (`direct` par défaut).
  static OutboundTransformKind fromJson(Object? raw) {
    if (raw is String) {
      for (final kind in values) {
        if (kind.name == raw.trim()) return kind;
      }
    }
    return OutboundTransformKind.direct;
  }
}

/// Règle unitaire de correspondance champ-à-champ dans l'Anti-Corruption Layer :
/// - En **Aller (`requestMappings`)** : [sourcePath] côté Domaine → [targetPath] côté API externe (`body.amount_cents`, `path.id`…).
/// - En **Retour (`responseMappings`)** : [sourcePath] côté Réponse API externe (`200.id`, `200.status`) → [targetPath] côté Domaine (`externalRef`, `status`).
@immutable
class OutboundFieldMappingRule {
  /// Crée une règle de mapping de champ.
  OutboundFieldMappingRule({
    required this.id,
    this.sourceKind = OutboundFieldSourceKind.domainField,
    required this.sourcePath,
    required this.targetPath,
    this.transformKind = OutboundTransformKind.direct,
    this.transformExpression = '',
    Map<String, String> enumMappings = const <String, String>{},
    this.notes = '',
  }) : enumMappings = Map<String, String>.unmodifiable(enumMappings) {
    validate();
  }

  /// Identifiant unique stable de la règle.
  final String id;

  /// Origine de la source (`domainField`, `constant`, `envSecret`, `context`).
  final OutboundFieldSourceKind sourceKind;

  /// Chemin ou valeur source (ex. `totalAmount`, `customer.email`, `"EUR"`, `STRIPE_API_VERSION`).
  final String sourcePath;

  /// Chemin cible (ex. `body.amount_cents`, `header.Idempotency-Key` en aller ; `externalId` en retour).
  final String targetPath;

  /// Type de transformation appliquée.
  final OutboundTransformKind transformKind;

  /// Formule, format de date ou expression de conversion optionnelle.
  final String transformExpression;

  /// Table de correspondance clé → valeur lorsque [transformKind] vaut [OutboundTransformKind.enumMap].
  final Map<String, String> enumMappings;

  /// Note métier ou règle de repli (fallback/null-handling).
  final String notes;

  /// Vérifie les invariants de la règle.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de règle de mapping requis.');
    }
    if (sourcePath.trim().isEmpty) {
      throw const FormatException('La source de la règle de mapping est requise.');
    }
    if (targetPath.trim().isEmpty) {
      throw const FormatException('La cible de la règle de mapping est requise.');
    }
  }

  /// Résumé lisible de la transformation pour l'affichage compact et l'export Markdown.
  String get transformationSummary {
    switch (transformKind) {
      case OutboundTransformKind.direct:
        return 'Direct';
      case OutboundTransformKind.rename:
        return 'Renommage';
      case OutboundTransformKind.formula:
        return transformExpression.trim().isEmpty
            ? 'Formule'
            : transformExpression.trim();
      case OutboundTransformKind.enumMap:
        if (enumMappings.isEmpty) {
          return transformExpression.trim().isEmpty
              ? 'Enum'
              : transformExpression.trim();
        }
        return enumMappings.entries
            .map((e) => '${e.key}→${e.value}')
            .join(', ');
      case OutboundTransformKind.dateFormat:
        return transformExpression.trim().isEmpty
            ? 'ISO-8601'
            : transformExpression.trim();
    }
  }

  /// Copie modifiée.
  OutboundFieldMappingRule copyWith({
    String? id,
    OutboundFieldSourceKind? sourceKind,
    String? sourcePath,
    String? targetPath,
    OutboundTransformKind? transformKind,
    String? transformExpression,
    Map<String, String>? enumMappings,
    String? notes,
  }) => OutboundFieldMappingRule(
    id: id ?? this.id,
    sourceKind: sourceKind ?? this.sourceKind,
    sourcePath: sourcePath ?? this.sourcePath,
    targetPath: targetPath ?? this.targetPath,
    transformKind: transformKind ?? this.transformKind,
    transformExpression: transformExpression ?? this.transformExpression,
    enumMappings: enumMappings ?? this.enumMappings,
    notes: notes ?? this.notes,
  );

  /// Sérialise la règle en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (sourceKind != OutboundFieldSourceKind.domainField)
      'sourceKind': sourceKind.name,
    'sourcePath': sourcePath,
    'targetPath': targetPath,
    if (transformKind != OutboundTransformKind.direct)
      'transformKind': transformKind.name,
    if (transformExpression.isNotEmpty)
      'transformExpression': transformExpression,
    if (enumMappings.isNotEmpty) 'enumMappings': enumMappings,
    if (notes.isNotEmpty) 'notes': notes,
  };

  /// Désérialise une règle depuis JSON.
  factory OutboundFieldMappingRule.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Règle de mapping sortant invalide.');
    }
    final rawEnums = raw['enumMappings'];
    final id = (raw['id'] as String?)?.trim();
    return OutboundFieldMappingRule(
      id: (id == null || id.isEmpty) ? 'fmap_${shortid.generate()}' : id,
      sourceKind: OutboundFieldSourceKind.fromJson(raw['sourceKind']),
      sourcePath: '${raw['sourcePath'] ?? ''}'.trim(),
      targetPath: '${raw['targetPath'] ?? ''}'.trim(),
      transformKind: OutboundTransformKind.fromJson(raw['transformKind']),
      transformExpression: raw['transformExpression'] as String? ?? '',
      enumMappings: rawEnums is Map
          ? <String, String>{
              for (final e in rawEnums.entries)
                '${e.key}'.trim(): '${e.value}'.trim(),
            }
          : const <String, String>{},
      notes: raw['notes'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OutboundFieldMappingRule &&
          other.id == id &&
          other.sourceKind == sourceKind &&
          other.sourcePath == sourcePath &&
          other.targetPath == targetPath &&
          other.transformKind == transformKind &&
          other.transformExpression == transformExpression &&
          mapEquals(other.enumMappings, enumMappings) &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(
    id,
    sourceKind,
    sourcePath,
    targetPath,
    transformKind,
    transformExpression,
    Object.hashAllUnordered([
      for (final e in enumMappings.entries) Object.hash(e.key, e.value),
    ]),
    notes,
  );
}

/// Règle de traduction d'une erreur technique ou code statut externe en erreur
/// métier typée du domaine (isolation Anti-Corruption Layer).
@immutable
class OutboundErrorMappingRule {
  /// Crée une règle de traduction d'erreur externe.
  OutboundErrorMappingRule({
    required this.id,
    required this.externalStatusOrCode,
    required this.domainErrorName,
    this.retryable = false,
    this.fallbackStrategy = '',
    this.description = '',
  }) {
    validate();
  }

  /// Identifiant unique stable.
  final String id;

  /// Code HTTP (`400`, `402`, `404`, `429`, `503`), erreur réseau (`TIMEOUT`) ou code métier tiers (`card_declined`).
  final String externalStatusOrCode;

  /// Nom technique de l'erreur du domaine levée par le port sortant (ex. `PaymentDeclinedError`).
  final String domainErrorName;

  /// Indique si l'adaptateur peut rejouer automatiquement l'appel avant d'échouer.
  final bool retryable;

  /// Stratégie de repli éventuelle (ex. `Cache stale`, `Valeur par défaut`, `DLQ`).
  final String fallbackStrategy;

  /// Condition ou détail complémentaire.
  final String description;

  /// Vérifie les invariants.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de règle d’erreur requis.');
    }
    if (externalStatusOrCode.trim().isEmpty) {
      throw const FormatException('Le code d’erreur externe est requis.');
    }
    if (domainErrorName.trim().isEmpty && fallbackStrategy.trim().isEmpty) {
      throw const FormatException(
        'Le nom de l’erreur métier du domaine ou une stratégie de repli est requis.',
      );
    }
  }

  /// Copie modifiée.
  OutboundErrorMappingRule copyWith({
    String? id,
    String? externalStatusOrCode,
    String? domainErrorName,
    bool? retryable,
    String? fallbackStrategy,
    String? description,
  }) => OutboundErrorMappingRule(
    id: id ?? this.id,
    externalStatusOrCode: externalStatusOrCode ?? this.externalStatusOrCode,
    domainErrorName: domainErrorName ?? this.domainErrorName,
    retryable: retryable ?? this.retryable,
    fallbackStrategy: fallbackStrategy ?? this.fallbackStrategy,
    description: description ?? this.description,
  );

  /// Sérialise la règle d'erreur en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'externalStatusOrCode': externalStatusOrCode,
    'domainErrorName': domainErrorName,
    if (retryable) 'retryable': true,
    if (fallbackStrategy.isNotEmpty) 'fallbackStrategy': fallbackStrategy,
    if (description.isNotEmpty) 'description': description,
  };

  /// Désérialise une règle d'erreur depuis JSON.
  factory OutboundErrorMappingRule.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Règle d’erreur sortante invalide.');
    }
    final id = (raw['id'] as String?)?.trim();
    return OutboundErrorMappingRule(
      id: (id == null || id.isEmpty) ? 'emap_${shortid.generate()}' : id,
      externalStatusOrCode: '${raw['externalStatusOrCode'] ?? ''}'.trim(),
      domainErrorName: '${raw['domainErrorName'] ?? ''}'.trim(),
      retryable: raw['retryable'] as bool? ?? false,
      fallbackStrategy: raw['fallbackStrategy'] as String? ?? '',
      description: raw['description'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OutboundErrorMappingRule &&
          other.id == id &&
          other.externalStatusOrCode == externalStatusOrCode &&
          other.domainErrorName == domainErrorName &&
          other.retryable == retryable &&
          other.fallbackStrategy == fallbackStrategy &&
          other.description == description;

  @override
  int get hashCode => Object.hash(
    id,
    externalStatusOrCode,
    domainErrorName,
    retryable,
    fallbackStrategy,
    description,
  );
}

/// Politique d'authentification cliente, de timeout, de retry, de circuit-breaker
/// et d'idempotence d'un appel sortant.
@immutable
class OutboundResiliencePolicy {
  /// Crée une politique de résilience et d'authentification sortante.
  OutboundResiliencePolicy({
    this.authScheme = 'bearerAuth',
    this.authHeaderOrParam = 'Authorization',
    this.secretConfigKey = '',
    this.timeoutMs = 5000,
    this.maxRetries = 2,
    this.backoffStrategy = 'exponential',
    this.circuitBreakerEnabled = true,
    this.failureThreshold = 5,
    this.idempotencyKeySource = '',
  }) {
    validate();
  }

  /// Politique standard par défaut.
  static final defaults = OutboundResiliencePolicy();

  /// Politique par défaut d'une écriture : aucune relance, car le système
  /// externe a pu exécuter l'appel resté sans réponse.
  static final writeDefaults = OutboundResiliencePolicy(maxRetries: 0);

  /// Schémas d'authentification cliente supportés.
  static const List<String> supportedAuthSchemes = <String>[
    'none',
    'bearerAuth',
    'apiKey',
    'oauth2ClientCredentials',
    'basicAuth',
    'mtls',
    'hmacSignature',
  ];

  /// Stratégies de backoff supportées.
  static const List<String> supportedBackoffs = <String>[
    'none',
    'fixed',
    'linear',
    'exponential',
    'exponentialWithJitter',
  ];

  /// Mécanisme d'authentification vers le système externe.
  final String authScheme;

  /// En-tête ou paramètre portant le jeton/clé (ex. `Authorization`, `X-API-Key`).
  final String authHeaderOrParam;

  /// Clé `ConfigurationEntry` (`UPPER_SNAKE_CASE`) fournissant le secret/token client.
  final String secretConfigKey;

  /// Délai maximal d'attente par tentative en millisecondes.
  final int timeoutMs;

  /// Nombre maximal de nouvelles tentatives en cas d'erreur transitoire (`0` = aucun retry).
  final int maxRetries;

  /// Stratégie d'espacement entre tentatives (`exponential`, `fixed`, etc.).
  final String backoffStrategy;

  /// Active un disjoncteur (Circuit Breaker) protégeant le domaine.
  final bool circuitBreakerEnabled;

  /// Seuil d'échecs consécutifs ouvrant le disjoncteur.
  final int failureThreshold;

  /// Expression ou champ fournissant la clé d'idempotence (ex. `Order.id` → `Idempotency-Key`).
  final String idempotencyKeySource;

  /// Vérifie les invariants numériques (`timeoutMs == 0` signifie aucun timeout
  /// explicite configuré ; `failureThreshold == 0` est autorisé lorsque le
  /// circuit-breaker est désactivé).
  void validate() {
    if (timeoutMs != 0 && (timeoutMs < 50 || timeoutMs > 600000)) {
      throw const FormatException(
        'Le timeout doit être égal à 0 (non configuré) ou compris entre 50 ms et 600 000 ms.',
      );
    }
    if (maxRetries < 0 || maxRetries > 20) {
      throw const FormatException(
        'Le nombre de retries doit être compris entre 0 et 20.',
      );
    }
    final minThreshold = circuitBreakerEnabled ? 1 : 0;
    if (failureThreshold < minThreshold || failureThreshold > 1000) {
      throw FormatException(
        'Le seuil du circuit-breaker doit être compris entre $minThreshold et 1000.',
      );
    }
  }

  /// Copie modifiée.
  OutboundResiliencePolicy copyWith({
    String? authScheme,
    String? authHeaderOrParam,
    String? secretConfigKey,
    int? timeoutMs,
    int? maxRetries,
    String? backoffStrategy,
    bool? circuitBreakerEnabled,
    int? failureThreshold,
    String? idempotencyKeySource,
  }) => OutboundResiliencePolicy(
    authScheme: authScheme ?? this.authScheme,
    authHeaderOrParam: authHeaderOrParam ?? this.authHeaderOrParam,
    secretConfigKey: secretConfigKey ?? this.secretConfigKey,
    timeoutMs: timeoutMs ?? this.timeoutMs,
    maxRetries: maxRetries ?? this.maxRetries,
    backoffStrategy: backoffStrategy ?? this.backoffStrategy,
    circuitBreakerEnabled: circuitBreakerEnabled ?? this.circuitBreakerEnabled,
    failureThreshold: failureThreshold ?? this.failureThreshold,
    idempotencyKeySource: idempotencyKeySource ?? this.idempotencyKeySource,
  );

  /// Sérialise la politique en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'authScheme': authScheme,
    // Toujours écrit : absent, il serait relu comme `Authorization`.
    'authHeaderOrParam': authHeaderOrParam,
    if (secretConfigKey.isNotEmpty) 'secretConfigKey': secretConfigKey,
    'timeoutMs': timeoutMs,
    'maxRetries': maxRetries,
    'backoffStrategy': backoffStrategy,
    'circuitBreakerEnabled': circuitBreakerEnabled,
    'failureThreshold': failureThreshold,
    if (idempotencyKeySource.isNotEmpty)
      'idempotencyKeySource': idempotencyKeySource,
  };

  /// Désérialise la politique depuis JSON.
  factory OutboundResiliencePolicy.fromJson(Object? raw) {
    if (raw is! Map) return OutboundResiliencePolicy.defaults;
    return OutboundResiliencePolicy(
      authScheme: raw['authScheme'] as String? ?? 'bearerAuth',
      authHeaderOrParam: raw['authHeaderOrParam'] as String? ?? 'Authorization',
      secretConfigKey: raw['secretConfigKey'] as String? ?? '',
      timeoutMs: (raw['timeoutMs'] as num?)?.toInt() ?? 5000,
      maxRetries: (raw['maxRetries'] as num?)?.toInt() ?? 2,
      backoffStrategy: raw['backoffStrategy'] as String? ?? 'exponential',
      circuitBreakerEnabled: raw['circuitBreakerEnabled'] as bool? ?? true,
      failureThreshold: (raw['failureThreshold'] as num?)?.toInt() ?? 5,
      idempotencyKeySource: raw['idempotencyKeySource'] as String? ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OutboundResiliencePolicy &&
          other.authScheme == authScheme &&
          other.authHeaderOrParam == authHeaderOrParam &&
          other.secretConfigKey == secretConfigKey &&
          other.timeoutMs == timeoutMs &&
          other.maxRetries == maxRetries &&
          other.backoffStrategy == backoffStrategy &&
          other.circuitBreakerEnabled == circuitBreakerEnabled &&
          other.failureThreshold == failureThreshold &&
          other.idempotencyKeySource == idempotencyKeySource;

  @override
  int get hashCode => Object.hash(
    authScheme,
    authHeaderOrParam,
    secretConfigKey,
    timeoutMs,
    maxRetries,
    backoffStrategy,
    circuitBreakerEnabled,
    failureThreshold,
    idempotencyKeySource,
  );
}

List<String> _normalizeOutboundLinkIds(Iterable<String> raw) {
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

List<String> _parseOutboundLinkIdsJson(Object? raw) {
  if (raw is! List) return const <String>[];
  return _normalizeOutboundLinkIds(
    raw.where((e) => e != null).map((e) => '$e'),
  );
}

/// Détails complets d'un appel sortant (contrat API externe, liens vers le
/// système externe / port sortant / modèles du domaine, mappings ACL et résilience).
@immutable
class OutboundCallDetails {
  /// Crée les détails d'un appel ou événement sortant.
  OutboundCallDetails({
    this.title = '',
    this.description = '',
    this.operationId = '',
    this.version = '0.0.1',
    Map<ContractStage, ContractStatus> states = const {},
    this.deprecated = false,
    List<String> tags = const [],
    this.targetServiceId,
    this.outboundPortName = '',
    this.outboundPortMethod = '',
    this.requestDomainEntryId,
    this.responseDomainEntryId,
    this.asyncProtocol = '',
    this.messageName = '',
    this.contentType = '',
    this.correlationId = '',
    this.graphqlEndpoint = '',
    this.requestSource = EndpointDetails.defaultRequestSource,
    this.responsesSource = EndpointDetails.defaultResponsesSource,
    Map<String, EndpointPropertyMeta> requestPropertyMeta = const {},
    Map<String, EndpointPropertyMeta> responsePropertyMeta = const {},
    List<OutboundFieldMappingRule> requestMappings = const [],
    List<OutboundFieldMappingRule> responseMappings = const [],
    List<OutboundErrorMappingRule> errorMappings = const [],
    OutboundResiliencePolicy? resilience,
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
       requestMappings = List.unmodifiable(requestMappings),
       responseMappings = List.unmodifiable(responseMappings),
       errorMappings = List.unmodifiable(errorMappings),
       resilience = resilience ?? OutboundResiliencePolicy.defaults,
       versions = List.unmodifiable(versions),
       linkedUseCaseIds = _normalizeOutboundLinkIds(linkedUseCaseIds),
       linkedBusinessRuleIds = _normalizeOutboundLinkIds(
         linkedBusinessRuleIds,
       ),
       linkedSagaIds = _normalizeOutboundLinkIds(linkedSagaIds) {
    validate();
  }

  /// Gabarit YAML par défaut pour un message sortant AsyncAPI (`PUBLISH` / `SEND`).
  static const String defaultAsyncRequestSource =
      'parameters:\nheaders:\npayload:\n';

  /// Gabarit YAML par défaut des acquittements / DLQ AsyncAPI sortant.
  static const String defaultAsyncResponsesSource =
      'ack:\n  accepted: bool!\ndlq:\n  error: string!\n';

  /// Valeurs par défaut pour un appel HTTP REST sortant.
  static final defaults = OutboundCallDetails();

  /// Valeurs par défaut pour une publication AsyncAPI sortante (`PUBLISH` / `SEND`).
  static final asyncDefaults = OutboundCallDetails(
    asyncProtocol: 'kafka',
    contentType: 'application/json',
    requestSource: defaultAsyncRequestSource,
    responsesSource: defaultAsyncResponsesSource,
  );

  /// Valeurs par défaut pour un appel GraphQL sortant (`QUERY` / `MUTATION` / `SUBSCRIPTION`).
  static final graphqlDefaults = OutboundCallDetails(
    graphqlEndpoint: EndpointDetails.defaultGraphQlEndpoint,
    contentType: 'application/json',
    requestSource: EndpointDetails.defaultGraphQlRequestSource,
    responsesSource: EndpointDetails.defaultGraphQlResponsesSource,
  );

  /// Valeurs par défaut d'une écriture REST sortante, sans relance.
  static final writeDefaults = defaults.copyWith(
    resilience: OutboundResiliencePolicy.writeDefaults,
  );

  /// Valeurs par défaut d'une mutation GraphQL sortante, sans relance.
  static final graphqlWriteDefaults = graphqlDefaults.copyWith(
    resilience: OutboundResiliencePolicy.writeDefaults,
  );

  /// Résumé court de l'appel externe.
  final String title;

  /// Documentation Markdown détaillée.
  final String description;

  /// Identifiant d'opération OpenAPI / AsyncAPI.
  final String operationId;

  /// Version sémantique (`x.y.z`).
  final String version;

  /// Avancement par étape ([ContractStage]).
  final Map<ContractStage, ContractStatus> states;

  /// Indique si l'appel externe est déprécié.
  final bool deprecated;

  /// Tags complémentaires.
  final List<String> tags;

  /// Identifiant optionnel du système cible dans `DomainCatalog.microservices` (`externalApp`, etc.).
  final String? targetServiceId;

  /// Nom de l'interface du port sortant Hexagonal (ex. `PaymentGatewayPort`).
  final String outboundPortName;

  /// Nom de la méthode sur le port sortant (ex. `createPaymentIntent`).
  final String outboundPortMethod;

  /// Identifiant d'entrée dans `DomainContracts` (ou `vo:<id>`) servant de source côté Domaine (Aller).
  final String? requestDomainEntryId;

  /// Identifiant d'entrée dans `DomainContracts` (ou `vo:<id>`) produite en retour côté Domaine.
  final String? responseDomainEntryId;

  /// Protocole broker AsyncAPI (`kafka`, `amqp`, `mqtt`, `sqs`, `sns`…).
  final String asyncProtocol;

  /// Nom du message AsyncAPI publié (ex. `ProductPriceUpdatedEvent`).
  final String messageName;

  /// Content-Type du message AsyncAPI (ex. `application/json`, `application/cloudevents+json`).
  final String contentType;

  /// Emplacement de l'identifiant de corrélation AsyncAPI.
  final String correlationId;

  /// Chemin HTTP/WS du serveur GraphQL cible (ex. `/graphql`, `/api/graphql`).
  final String graphqlEndpoint;

  /// Chemin GraphQL effectif (`/graphql` si [graphqlEndpoint] est vide).
  String get effectiveGraphQlEndpoint => graphqlEndpoint.trim().isEmpty
      ? EndpointDetails.defaultGraphQlEndpoint
      : graphqlEndpoint.trim();

  /// Source YAML DSL décrivant la requête externe (`path`, `query`, `header`, `cookie`, `body` ; `parameters`, `headers`, `payload` ; ou `headers`, `arguments`).
  final String requestSource;

  /// Source YAML DSL décrivant les réponses externes (`200`, `400`, `404`, `429`, `500` ; `ack`, `dlq` ; ou `data`, `errors`).
  final String responsesSource;

  /// Métadonnées UI des champs de requête externe.
  final Map<String, EndpointPropertyMeta> requestPropertyMeta;

  /// Métadonnées UI des champs de réponse externe.
  final Map<String, EndpointPropertyMeta> responsePropertyMeta;

  /// Règles de mapping Aller (`Modèle Domaine → Requête API externe`).
  final List<OutboundFieldMappingRule> requestMappings;

  /// Règles de mapping Retour (`Réponse API externe → Modèle Domaine`).
  final List<OutboundFieldMappingRule> responseMappings;

  /// Règles de traduction des erreurs externes vers les erreurs métier du domaine.
  final List<OutboundErrorMappingRule> errorMappings;

  /// Politique d'authentification cliente et de résilience réseau.
  final OutboundResiliencePolicy resilience;

  /// Environnement actif sélectionné sur la fiche.
  final String? environmentId;

  /// Journal des versions.
  final List<EndpointVersionEntry> versions;

  /// Identifiant optionnel du service backend propriétaire émettant cet appel (`null` = partagé sur tout le domaine).
  final String? serviceId;

  /// Identifiants des Use Cases Design ([ApplicationUseCaseSpec.id]) explicitement liés à cet appel sortant.
  final List<String> linkedUseCaseIds;

  /// Identifiants des règles de gestion ([BusinessRuleSpec.id]) explicitement liées à cet appel sortant.
  final List<String> linkedBusinessRuleIds;

  /// Identifiants des Sagas Design ([OrchestrationSagaSpec.id]) explicitement liées à cet appel sortant.
  final List<String> linkedSagaIds;

  /// Indique si cet appel sortant est visible pour le service [targetServiceId].
  bool matchesService(String? targetServiceId) =>
      targetServiceId == null ||
      serviceId == null ||
      serviceId == targetServiceId;

  /// Nombre total de règles de mapping définies (aller + retour + erreurs).
  int get totalMappingsCount =>
      requestMappings.length + responseMappings.length + errorMappings.length;

  /// Signature lisible du port sortant (`Port.method` ou `Port`).
  String get portSignature {
    final p = outboundPortName.trim();
    final m = outboundPortMethod.trim();
    if (p.isEmpty) return m;
    if (m.isEmpty) return p;
    return '$p.$m';
  }

  /// Convertit vers un [EndpointDetails] compatible avec `EndpointOpenApiExporter` / `EndpointAsyncApiExporter`.
  EndpointDetails toEndpointDetails() => EndpointDetails(
    title: title,
    description: description,
    operationId: operationId,
    version: version,
    states: states,
    deprecated: deprecated,
    security: resilience.authScheme == 'none' ||
            resilience.authScheme == 'mtls' ||
            resilience.authScheme == 'hmacSignature'
        ? ''
        : (resilience.authScheme == 'oauth2ClientCredentials'
              ? 'oauth2'
              : resilience.authScheme),
    tags: tags,
    asyncProtocol: asyncProtocol,
    messageName: messageName,
    contentType: contentType,
    correlationId: correlationId,
    graphqlEndpoint: graphqlEndpoint,
    requestSource: requestSource,
    responsesSource: responsesSource,
    requestPropertyMeta: requestPropertyMeta,
    responsePropertyMeta: responsePropertyMeta,
    environmentId: environmentId,
    versions: versions,
    serviceId: serviceId,
    linkedUseCaseIds: linkedUseCaseIds,
    linkedBusinessRuleIds: linkedBusinessRuleIds,
    linkedSagaIds: linkedSagaIds,
  );

  /// Vérifie les invariants.
  void validate() {
    if (!ContractDetails.versionPattern.hasMatch(version)) {
      throw const FormatException('La version doit être au format x.y.z.');
    }
    if (serviceId != null && serviceId!.trim().isEmpty) {
      throw const FormatException(
        'OutboundCallDetails.serviceId ne peut pas être une chaîne vide.',
      );
    }
    for (final rule in requestMappings) {
      rule.validate();
    }
    for (final rule in responseMappings) {
      rule.validate();
    }
    for (final err in errorMappings) {
      err.validate();
    }
    resilience.validate();
    for (final v in versions) {
      v.validate();
    }
  }

  /// Copie modifiée.
  OutboundCallDetails copyWith({
    String? title,
    String? description,
    String? operationId,
    String? version,
    Map<ContractStage, ContractStatus>? states,
    bool? deprecated,
    List<String>? tags,
    String? targetServiceId,
    bool clearTargetServiceId = false,
    String? outboundPortName,
    String? outboundPortMethod,
    String? requestDomainEntryId,
    bool clearRequestDomainEntryId = false,
    String? responseDomainEntryId,
    bool clearResponseDomainEntryId = false,
    String? asyncProtocol,
    String? messageName,
    String? contentType,
    String? correlationId,
    String? graphqlEndpoint,
    String? requestSource,
    String? responsesSource,
    Map<String, EndpointPropertyMeta>? requestPropertyMeta,
    Map<String, EndpointPropertyMeta>? responsePropertyMeta,
    List<OutboundFieldMappingRule>? requestMappings,
    List<OutboundFieldMappingRule>? responseMappings,
    List<OutboundErrorMappingRule>? errorMappings,
    OutboundResiliencePolicy? resilience,
    String? environmentId,
    bool clearEnvironmentId = false,
    List<EndpointVersionEntry>? versions,
    String? serviceId,
    bool clearServiceId = false,
    List<String>? linkedUseCaseIds,
    List<String>? linkedBusinessRuleIds,
    List<String>? linkedSagaIds,
  }) => OutboundCallDetails(
    title: title ?? this.title,
    description: description ?? this.description,
    operationId: operationId ?? this.operationId,
    version: version ?? this.version,
    states: states ?? this.states,
    deprecated: deprecated ?? this.deprecated,
    tags: tags ?? this.tags,
    targetServiceId: clearTargetServiceId
        ? null
        : (targetServiceId ?? this.targetServiceId),
    outboundPortName: outboundPortName ?? this.outboundPortName,
    outboundPortMethod: outboundPortMethod ?? this.outboundPortMethod,
    requestDomainEntryId: clearRequestDomainEntryId
        ? null
        : (requestDomainEntryId ?? this.requestDomainEntryId),
    responseDomainEntryId: clearResponseDomainEntryId
        ? null
        : (responseDomainEntryId ?? this.responseDomainEntryId),
    asyncProtocol: asyncProtocol ?? this.asyncProtocol,
    messageName: messageName ?? this.messageName,
    contentType: contentType ?? this.contentType,
    correlationId: correlationId ?? this.correlationId,
    graphqlEndpoint: graphqlEndpoint ?? this.graphqlEndpoint,
    requestSource: requestSource ?? this.requestSource,
    responsesSource: responsesSource ?? this.responsesSource,
    requestPropertyMeta: requestPropertyMeta ?? this.requestPropertyMeta,
    responsePropertyMeta: responsePropertyMeta ?? this.responsePropertyMeta,
    requestMappings: requestMappings ?? this.requestMappings,
    responseMappings: responseMappings ?? this.responseMappings,
    errorMappings: errorMappings ?? this.errorMappings,
    resilience: resilience ?? this.resilience,
    environmentId: clearEnvironmentId
        ? null
        : (environmentId ?? this.environmentId),
    versions: versions ?? this.versions,
    serviceId: clearServiceId ? null : (serviceId ?? this.serviceId),
    linkedUseCaseIds: linkedUseCaseIds ?? this.linkedUseCaseIds,
    linkedBusinessRuleIds: linkedBusinessRuleIds ?? this.linkedBusinessRuleIds,
    linkedSagaIds: linkedSagaIds ?? this.linkedSagaIds,
  );

  /// Sérialise les détails en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'title': title,
    if (description.isNotEmpty) 'description': description,
    if (operationId.isNotEmpty) 'operationId': operationId,
    'version': version,
    'states': contractStatesToJson(states),
    if (deprecated) 'deprecated': true,
    if (tags.isNotEmpty) 'tags': tags,
    if (targetServiceId != null && targetServiceId!.trim().isNotEmpty)
      'targetServiceId': targetServiceId,
    if (outboundPortName.isNotEmpty) 'outboundPortName': outboundPortName,
    if (outboundPortMethod.isNotEmpty) 'outboundPortMethod': outboundPortMethod,
    if (requestDomainEntryId != null && requestDomainEntryId!.trim().isNotEmpty)
      'requestDomainEntryId': requestDomainEntryId,
    if (responseDomainEntryId != null &&
        responseDomainEntryId!.trim().isNotEmpty)
      'responseDomainEntryId': responseDomainEntryId,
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
    if (requestMappings.isNotEmpty)
      'requestMappings': [for (final r in requestMappings) r.toJson()],
    if (responseMappings.isNotEmpty)
      'responseMappings': [for (final r in responseMappings) r.toJson()],
    if (errorMappings.isNotEmpty)
      'errorMappings': [for (final e in errorMappings) e.toJson()],
    'resilience': resilience.toJson(),
    if (environmentId != null && environmentId!.trim().isNotEmpty)
      'environmentId': environmentId,
    if (versions.isNotEmpty)
      'versions': [for (final v in versions) v.toJson()],
    if (serviceId != null) 'serviceId': serviceId,
    if (linkedUseCaseIds.isNotEmpty) 'linkedUseCaseIds': linkedUseCaseIds,
    if (linkedBusinessRuleIds.isNotEmpty)
      'linkedBusinessRuleIds': linkedBusinessRuleIds,
    if (linkedSagaIds.isNotEmpty) 'linkedSagaIds': linkedSagaIds,
  };

  /// Désérialise depuis JSON.
  factory OutboundCallDetails.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Détails d’appel sortant invalides.');
    }
    final rawStates = raw['states'];
    final parsedStates = rawStates is Map
        ? parseContractStatesJson(rawStates, strict: true)
        : const <ContractStage, ContractStatus>{};
    final rawTags = raw['tags'];
    final rawReqMeta = raw['requestPropertyMeta'];
    final rawResMeta = raw['responsePropertyMeta'];
    final rawReqMap = raw['requestMappings'];
    final rawResMap = raw['responseMappings'];
    final rawErrMap = raw['errorMappings'];
    final rawVersions = raw['versions'];

    String? nonEmptyString(Object? v) {
      final s = (v as String?)?.trim();
      return (s == null || s.isEmpty) ? null : s;
    }

    return OutboundCallDetails(
      title: raw['title'] as String? ?? '',
      description: raw['description'] as String? ?? '',
      operationId: raw['operationId'] as String? ?? '',
      version: raw['version'] as String? ?? '0.0.1',
      states: parsedStates,
      deprecated: raw['deprecated'] as bool? ?? false,
      tags: rawTags is List ? [for (final t in rawTags) '$t'] : const [],
      targetServiceId: nonEmptyString(raw['targetServiceId']),
      outboundPortName: raw['outboundPortName'] as String? ?? '',
      outboundPortMethod: raw['outboundPortMethod'] as String? ?? '',
      requestDomainEntryId: nonEmptyString(raw['requestDomainEntryId']),
      responseDomainEntryId: nonEmptyString(raw['responseDomainEntryId']),
      asyncProtocol: raw['asyncProtocol'] as String? ?? '',
      messageName: raw['messageName'] as String? ?? '',
      contentType: raw['contentType'] as String? ?? '',
      correlationId: raw['correlationId'] as String? ?? '',
      graphqlEndpoint: raw['graphqlEndpoint'] as String? ?? '',
      requestSource:
          raw['requestSource'] as String? ??
          EndpointDetails.defaultRequestSource,
      responsesSource:
          raw['responsesSource'] as String? ??
          EndpointDetails.defaultResponsesSource,
      requestPropertyMeta: rawReqMeta is Map
          ? {
              for (final e in rawReqMeta.entries)
                '${e.key}': EndpointPropertyMeta.fromJson(e.value),
            }
          : const {},
      responsePropertyMeta: rawResMeta is Map
          ? {
              for (final e in rawResMeta.entries)
                '${e.key}': EndpointPropertyMeta.fromJson(e.value),
            }
          : const {},
      requestMappings: rawReqMap is List
          ? [
              for (final item in rawReqMap)
                OutboundFieldMappingRule.fromJson(item),
            ]
          : const [],
      responseMappings: rawResMap is List
          ? [
              for (final item in rawResMap)
                OutboundFieldMappingRule.fromJson(item),
            ]
          : const [],
      errorMappings: rawErrMap is List
          ? [
              for (final item in rawErrMap)
                OutboundErrorMappingRule.fromJson(item),
            ]
          : const [],
      resilience: OutboundResiliencePolicy.fromJson(raw['resilience']),
      environmentId: nonEmptyString(raw['environmentId']),
      versions: rawVersions is List
          ? [for (final v in rawVersions) EndpointVersionEntry.fromJson(v)]
          : const [],
      serviceId: nonEmptyString(raw['serviceId']),
      linkedUseCaseIds: _parseOutboundLinkIdsJson(raw['linkedUseCaseIds']),
      linkedBusinessRuleIds: _parseOutboundLinkIdsJson(
        raw['linkedBusinessRuleIds'],
      ),
      linkedSagaIds: _parseOutboundLinkIdsJson(raw['linkedSagaIds']),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OutboundCallDetails &&
          other.title == title &&
          other.description == description &&
          other.operationId == operationId &&
          other.version == version &&
          mapEquals(other.states, states) &&
          other.deprecated == deprecated &&
          listEquals(other.tags, tags) &&
          other.targetServiceId == targetServiceId &&
          other.outboundPortName == outboundPortName &&
          other.outboundPortMethod == outboundPortMethod &&
          other.requestDomainEntryId == requestDomainEntryId &&
          other.responseDomainEntryId == responseDomainEntryId &&
          other.asyncProtocol == asyncProtocol &&
          other.messageName == messageName &&
          other.contentType == contentType &&
          other.correlationId == correlationId &&
          other.graphqlEndpoint == graphqlEndpoint &&
          other.requestSource == requestSource &&
          other.responsesSource == responsesSource &&
          mapEquals(other.requestPropertyMeta, requestPropertyMeta) &&
          mapEquals(other.responsePropertyMeta, responsePropertyMeta) &&
          listEquals(other.requestMappings, requestMappings) &&
          listEquals(other.responseMappings, responseMappings) &&
          listEquals(other.errorMappings, errorMappings) &&
          other.resilience == resilience &&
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
    Object.hashAll(tags),
    targetServiceId,
    outboundPortName,
    outboundPortMethod,
    requestDomainEntryId,
    responseDomainEntryId,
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
    Object.hashAll(requestMappings),
    Object.hashAll(responseMappings),
    Object.hashAll(errorMappings),
    resilience,
    environmentId,
    Object.hashAll(versions),
    serviceId,
    Object.hashAll(linkedUseCaseIds),
    Object.hashAll(linkedBusinessRuleIds),
    Object.hashAll(linkedSagaIds),
  ]);
}

/// Catalogue DSL des appels d'API externes et publications d'événements sortants
/// d'un domaine, avec conservation des IDs `JsonNode` et règles de mapping ACL.
///
/// Symétrique exact de [DomainInboundEndpoints] :
/// - Autorise les appels HTTP REST sortants (`GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `HEAD`, `OPTIONS`)
/// - Autorise uniquement les opérations AsyncAPI **sortantes** (`PUBLISH`, `SEND`)
/// - Rejette explicitement `SUBSCRIBE` et `RECEIVE` (réservés aux *Points d'entrée entrants*).
@immutable
class DomainOutboundMappings {
  const DomainOutboundMappings._(
    this.source,
    this.roots,
    this.removed,
    this.details, {
    this.chatMessages = const <SpecChatMessage>[],
  });

  /// Méthodes HTTP REST sortantes autorisées.
  static const List<String> httpMethods = DomainInboundEndpoints.httpMethods;

  /// Opérations AsyncAPI sortantes autorisées (publications uniquement).
  static const List<String> asyncMethods = <String>['PUBLISH', 'SEND'];

  /// Opérations GraphQL sortantes autorisées (`QUERY`, `MUTATION`, `SUBSCRIPTION`).
  static const List<String> graphqlMethods =
      DomainInboundEndpoints.graphqlMethods;

  /// Toutes les méthodes/opérations autorisées dans le Mapping sortant.
  static const List<String> allMethods = <String>[
    ...httpMethods,
    ...asyncMethods,
    ...graphqlMethods,
  ];

  /// Document initial vierge prêt à recevoir des appels d'API externes, GraphQL et publications.
  static final DomainOutboundMappings empty = parse(
    '# Exemple : regroupez vos appels externes par système ou port sortant\n'
    '# stripe:\n'
    '#   POST /v1/payment_intents:\n'
    '# crm:\n'
    '#   QUERY companyById:\n'
    '# events:\n'
    '#   PUBLISH pricing.price.updated:\n'
    'external:\n',
  );

  /// Source YAML brute éditée dans `SuperCode`.
  final String source;

  /// Nœuds racines (systèmes/groupes ou appels directs) aux IDs stables.
  final List<JsonNode> roots;

  /// Sous-arbres supprimés permettant de restaurer l'ID et les mappings d'un appel déplacé.
  final List<JsonNode> removed;

  /// Détails et mappings ACL indexés par [JsonNode.id].
  final Map<String, OutboundCallDetails> details;

  /// Historique de conversation IA « Mapping sortant » du domaine.
  final List<SpecChatMessage> chatMessages;

  static Yaml2JsonSchemasParser _parser({Set<String> externalTypes = const {}}) =>
      Yaml2JsonSchemasParser(externalTypes: externalTypes);

  /// Extrait la méthode HTTP ou l'opération AsyncAPI (`POST`, `GET`, `PUBLISH`, `SEND`).
  static String methodOf(JsonNode node) => DomainInboundEndpoints.methodOf(node);

  /// Extrait le chemin ou canal brut tel qu'écrit dans le DSL.
  static String pathOf(JsonNode node) => DomainInboundEndpoints.pathOf(node);

  /// Analyse l'URL / canal pour extraire les paramètres `path` et `query`.
  static ParsedEndpointUrl parsedUrlOf(JsonNode node) =>
      DomainInboundEndpoints.parsedUrlOf(node);

  /// Chemin normalisé OpenAPI 3.0.3 / adresse de canal AsyncAPI.
  static String openApiPathOf(JsonNode node) =>
      DomainInboundEndpoints.openApiPathOf(node);

  /// Nom d'opération GraphQL (ex. `companyById`) ou chemin URL normalisé.
  static String operationNameOf(JsonNode node) =>
      DomainInboundEndpoints.operationNameOf(node);

  /// Retourne `true` si [node] est une déclaration de type SDL partagé
  /// (`interface`, `input`, `type ... implements ...`) en racine du document.
  static bool isSchemaType(JsonNode node) =>
      DomainInboundEndpoints.isSchemaType(node);

  /// Analyse la signature inline d'une opération GraphQL sortante.
  static ParsedGraphQlOperation? parsedGraphQlOperationOf(JsonNode node) =>
      DomainInboundEndpoints.parsedGraphQlOperationOf(node);

  /// Vrai si [node] est un nœud de type `endpoint`.
  static bool isCall(JsonNode node) => DomainInboundEndpoints.isEndpoint(node);

  /// Vrai si [node] est une publication AsyncAPI sortante (`PUBLISH` ou `SEND`).
  static bool isAsyncCall(JsonNode node) =>
      node.properties['protocol'] == 'asyncapi' ||
      asyncMethods.contains(methodOf(node));

  /// Vrai si [node] est une opération GraphQL sortante (`QUERY`, `MUTATION`, `SUBSCRIPTION`).
  static bool isGraphQlCall(JsonNode node) =>
      node.properties['protocol'] == 'graphql' ||
      graphqlMethods.contains(methodOf(node));

  /// Vrai si [node] est un appel HTTP REST sortant (ni AsyncAPI ni GraphQL).
  static bool isRestCall(JsonNode node) =>
      isCall(node) && !isAsyncCall(node) && !isGraphQlCall(node);

  /// Déclarations de types SDL partagés présentes en racine du document.
  List<JsonNode> get schemaTypes => [
    for (final root in roots)
      if (isSchemaType(root)) root,
  ];

  /// Noms des types SDL partagés déclarés en racine du document.
  Set<String> get schemaTypeNames => {
    for (final node in schemaTypes) node.name,
  };

  /// Liste à plat de tous les appels sortants du document.
  List<JsonNode> get calls => [
    for (final root in roots)
      if (isCall(root))
        root
      else if (!isSchemaType(root))
        for (final child in root.children)
          if (isCall(child)) child,
  ];

  /// Nombre total de règles de mapping définies sur l'ensemble des appels actifs.
  int get totalMappingsCount => calls.fold<int>(
    0,
    (sum, node) => sum + detailsFor(node.id).totalMappingsCount,
  );

  /// Retrouve l'appel sortant d'ID [id], ou `null` s'il n'existe plus.
  JsonNode? callById(String? id) {
    if (id == null) return null;
    for (final call in calls) {
      if (call.id == id) return call;
    }
    return null;
  }

  /// Retourne les détails effectifs d'un appel sortant.
  OutboundCallDetails detailsFor(String id) {
    final stored = details[id];
    if (stored != null) return stored;
    final node = callById(id);
    return node == null ? OutboundCallDetails.defaults : defaultDetailsOf(node);
  }

  static const Set<String> _readMethods = <String>{
    'GET',
    'HEAD',
    'OPTIONS',
    'QUERY',
    'SUBSCRIPTION',
  };

  /// Vrai si l'opération REST ou GraphQL [method] peut produire un effet.
  static bool isWriteMethod(String method) {
    final name = method.trim().toUpperCase();
    return !asyncMethods.contains(name) && !_readMethods.contains(name);
  }

  /// Fiche par défaut de [node], avant toute saisie.
  static OutboundCallDetails defaultDetailsOf(JsonNode node) {
    if (isAsyncCall(node)) return OutboundCallDetails.asyncDefaults;
    final isWrite = isWriteMethod(methodOf(node));
    if (isGraphQlCall(node)) {
      return isWrite
          ? OutboundCallDetails.graphqlWriteDefaults
          : OutboundCallDetails.graphqlDefaults;
    }
    return isWrite
        ? OutboundCallDetails.writeDefaults
        : OutboundCallDetails.defaults;
  }

  /// Parse une nouvelle source YAML.
  static DomainOutboundMappings parse(
    String source, {
    Set<String> externalTypes = const {},
  }) {
    final model = _parser(externalTypes: externalTypes).model('outbound', source);
    return _publish(source, model.nodes, model.removedNodes, const {});
  }

  /// Applique une nouvelle source YAML en conservant au maximum les IDs et mappings.
  DomainOutboundMappings patch(
    String next, {
    Map<String, OutboundCallDetails>? details,
    Set<String> externalTypes = const {},
    String? defaultServiceId,
  }) {
    final previousPathsById = <String, String>{
      for (final call in calls) call.id: pathOf(call),
    };
    final previousGraphQlOpsById = <String, ParsedGraphQlOperation>{
      for (final call in calls)
        if (isGraphQlCall(call)) call.id: ?parsedGraphQlOperationOf(call),
    };
    final model = JsonModel(
      name: 'outbound',
      json: null,
      nodes: roots,
      removedNodes: removed,
    );
    _parser(externalTypes: externalTypes).patch(model, next);
    final baseDetails = details ?? this.details;
    final trimmedService = defaultServiceId?.trim();
    Map<String, OutboundCallDetails> effectiveDetails = baseDetails;
    if (trimmedService != null && trimmedService.isNotEmpty) {
      final enriched = Map<String, OutboundCallDetails>.of(baseDetails);
      for (final root in model.nodes) {
        if (isSchemaType(root)) continue;
        final candidates = isCall(root) ? <JsonNode>[root] : root.children;
        for (final call in candidates) {
          if (isCall(call) &&
              !previousPathsById.containsKey(call.id) &&
              !enriched.containsKey(call.id)) {
            enriched[call.id] = defaultDetailsOf(
              call,
            ).copyWith(serviceId: trimmedService);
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

  /// Met à jour les détails et mappings [detail] de l'appel [id].
  DomainOutboundMappings withDetails(String id, OutboundCallDetails detail) {
    if (callById(id) == null) {
      throw FormatException('Appel sortant introuvable : $id.');
    }
    detail.validate();
    return DomainOutboundMappings._(
      source,
      roots,
      removed,
      Map.unmodifiable({...details, id: detail}),
      chatMessages: chatMessages,
    );
  }

  /// Remplace l'historique du chat IA.
  DomainOutboundMappings withChatMessages(List<SpecChatMessage> messages) =>
      DomainOutboundMappings._(
        source,
        roots,
        removed,
        details,
        chatMessages: List<SpecChatMessage>.unmodifiable(messages),
      );

  /// Modifie la méthode/opération d'un appel dans le DSL et/ou ses détails.
  DomainOutboundMappings edit(
    JsonNode node, {
    String? method,
    OutboundCallDetails? detail,
    Set<String> externalTypes = const {},
  }) {
    final live = callById(node.id);
    if (live == null) {
      throw FormatException('Appel sortant introuvable : ${node.path}.');
    }
    final nextMethod = (method ?? methodOf(live)).toUpperCase();
    if (!allMethods.contains(nextMethod)) {
      throw FormatException(
        'Opération « $nextMethod » non autorisée en Mapping sortant.',
      );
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

  static DomainOutboundMappings _publish(
    String source,
    List<JsonNode> roots,
    List<JsonNode> removed,
    Map<String, OutboundCallDetails> details, {
    Map<String, String> previousPathsById = const {},
    Map<String, ParsedGraphQlOperation> previousGraphQlOpsById = const {},
    List<SpecChatMessage> chatMessages = const <SpecChatMessage>[],
  }) {
    void validateCallMethod(JsonNode node) {
      final method = methodOf(node);
      if (!allMethods.contains(method)) {
        throw FormatException(
          '${node.path} : opération « $method » non autorisée dans le Mapping '
          'sortant (utilisez GET/POST/PUT/PATCH/DELETE/HEAD/OPTIONS, '
          'QUERY/MUTATION/SUBSCRIPTION pour GraphQL ou PUBLISH/SEND pour une '
          'publication sortante ; SUBSCRIBE/RECEIVE relèvent des Points d’entrée entrants).',
        );
      }
    }

    for (final root in roots) {
      if (isCall(root)) {
        validateCallMethod(root);
        continue;
      }
      if (isSchemaType(root)) {
        continue;
      }
      if ((root.type != Yaml2JsonSchemasParser.objectType &&
              root.type != 'null') ||
          root.properties.isNotEmpty) {
        throw FormatException(
          '${root.name} : système externe/groupe ou appel (ex. POST /v1/..., QUERY nom) attendu.',
        );
      }
      for (final child in root.children) {
        if (!isCall(child)) {
          throw FormatException(
            '${child.path} : appel sortant attendu (ex. POST /v1/..., QUERY nom, PUBLISH topic...).',
          );
        }
        validateCallMethod(child);
      }
    }

    final ids = {for (final node in _walk([...roots, ...removed])) node.id};
    final nextDetails = <String, OutboundCallDetails>{
      for (final entry in details.entries)
        if (ids.contains(entry.key)) entry.key: entry.value,
    };

    for (final node in _walk(roots)) {
      if (!isCall(node)) continue;
      final isAsync = isAsyncCall(node);
      final isGraphQl = isGraphQlCall(node);
      final existing = nextDetails[node.id];
      if (isGraphQl) {
        final base = existing ?? defaultDetailsOf(node);
        final nextOp = parsedGraphQlOperationOf(node);
        final prevOp = previousGraphQlOpsById[node.id];
        var syncedRequest = base.requestSource;
        var syncedResponses = base.responsesSource;
        if (nextOp != null) {
          syncedRequest = DomainInboundEndpoints.syncGraphQlRequestSource(
            syncedRequest,
            nextOp.arguments,
            prevArgs: prevOp?.arguments ?? const <ParsedUrlParam>[],
          );
          syncedResponses = DomainInboundEndpoints.syncGraphQlResponsesSource(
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
      final base = existing ?? defaultDetailsOf(node);
      final syncedRequest = DomainInboundEndpoints.syncRequestSourceWithUrl(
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

    return DomainOutboundMappings._(
      source,
      List.unmodifiable(roots),
      List.unmodifiable(removed),
      Map<String, OutboundCallDetails>.unmodifiable(nextDetails),
      chatMessages: List<SpecChatMessage>.unmodifiable(chatMessages),
    );
  }

  static Iterable<JsonNode> _walk(List<JsonNode> nodes) sync* {
    for (final node in nodes) {
      yield node;
      yield* _walk(node.children);
    }
  }

  static void _walkExternalAttributes(
    List<BusinessAttribute> attrs,
    String prefix, {
    required List<({String path, String name, String type, bool required})>
    leaves,
    required SchemaTypeIndex? typeIndex,
    required bool parentRequired,
    required Set<String> visitedKeys,
    required int depth,
    required int maxExpansionDepth,
  }) {
    for (final attr in attrs) {
      final currentPath = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
      final effectiveRequired = parentRequired && attr.required;
      ResolvedContractModel? targetContract;
      var targetVo = attr.type == BusinessAttributeType.valueObject
          ? typeIndex?.valueObjectFor(attr.valueObjectId)
          : null;
      JsonNode? targetShared;
      late final String typeLabel;

      switch (attr.type) {
        case BusinessAttributeType.reference:
          targetContract = typeIndex?.contractFor(attr.referenceObjectId);
          targetVo ??= typeIndex?.valueObjectFor(attr.referenceObjectId);
          if (targetContract == null && targetVo == null) {
            targetShared = typeIndex?.sharedSchemaTypeFor(
              attr.referenceObjectId,
            );
          }
          typeLabel =
              targetContract?.technicalName ??
              targetVo?.technicalName ??
              targetShared?.name ??
              (attr.referenceObjectId.trim().isNotEmpty
                  ? attr.referenceObjectId.trim()
                  : 'ref');
        case BusinessAttributeType.valueObject:
          typeLabel =
              targetVo?.technicalName ??
              (attr.valueObjectId.trim().isNotEmpty
                  ? attr.valueObjectId.trim()
                  : 'vo');
        case BusinessAttributeType.object:
        case BusinessAttributeType.enumeration:
        case BusinessAttributeType.string:
        case BusinessAttributeType.integer:
        case BusinessAttributeType.number:
        case BusinessAttributeType.boolean:
        case BusinessAttributeType.date:
        case BusinessAttributeType.datetime:
        case BusinessAttributeType.uuid:
        case BusinessAttributeType.email:
        case BusinessAttributeType.url:
        case BusinessAttributeType.json:
          typeLabel = attr.type.dslKeyword;
      }

      if (targetContract != null &&
          targetContract.object.attributes.isNotEmpty) {
        if (!visitedKeys.contains(targetContract.canonicalKey) &&
            depth < maxExpansionDepth) {
          _walkExternalAttributes(
            targetContract.object.attributes,
            currentPath,
            leaves: leaves,
            typeIndex: typeIndex,
            parentRequired: effectiveRequired,
            visitedKeys: <String>{...visitedKeys, targetContract.canonicalKey},
            depth: depth + 1,
            maxExpansionDepth: maxExpansionDepth,
          );
          continue;
        }
      } else if (targetVo != null &&
          targetVo.isComposite &&
          targetVo.fields.isNotEmpty) {
        final voKey = 'vo:${targetVo.id}';
        if (!visitedKeys.contains(voKey) && depth < maxExpansionDepth) {
          _walkExternalAttributes(
            targetVo.fields,
            currentPath,
            leaves: leaves,
            typeIndex: typeIndex,
            parentRequired: effectiveRequired,
            visitedKeys: <String>{...visitedKeys, voKey},
            depth: depth + 1,
            maxExpansionDepth: maxExpansionDepth,
          );
          continue;
        }
      } else if (targetShared != null && targetShared.children.isNotEmpty) {
        final sdlKey = 'sdl:${targetShared.name.toLowerCase()}';
        if (!visitedKeys.contains(sdlKey) && depth < maxExpansionDepth) {
          for (final child in targetShared.children) {
            _walkExternalSharedNode(
              child,
              currentPath,
              leaves: leaves,
              typeIndex: typeIndex,
              parentRequired: effectiveRequired,
              visitedKeys: <String>{...visitedKeys, sdlKey},
              depth: depth + 1,
              maxExpansionDepth: maxExpansionDepth,
            );
          }
          continue;
        }
      } else if (attr.children.isNotEmpty && depth < maxExpansionDepth) {
        _walkExternalAttributes(
          attr.children,
          currentPath,
          leaves: leaves,
          typeIndex: typeIndex,
          parentRequired: effectiveRequired,
          visitedKeys: visitedKeys,
          depth: depth + 1,
          maxExpansionDepth: maxExpansionDepth,
        );
        continue;
      }

      leaves.add((
        path: currentPath,
        name: attr.name,
        type: typeLabel,
        required: effectiveRequired,
      ));
    }
  }

  static void _walkExternalSharedNode(
    JsonNode node,
    String prefix, {
    required List<({String path, String name, String type, bool required})>
    leaves,
    required SchemaTypeIndex? typeIndex,
    required bool parentRequired,
    required Set<String> visitedKeys,
    required int depth,
    required int maxExpansionDepth,
  }) {
    final currentPath = prefix.isEmpty ? node.name : '$prefix.${node.name}';
    final effectiveRequired =
        parentRequired && node.properties['required'] == true;
    if (node.children.isNotEmpty) {
      if (depth < maxExpansionDepth) {
        for (final child in node.children) {
          _walkExternalSharedNode(
            child,
            currentPath,
            leaves: leaves,
            typeIndex: typeIndex,
            parentRequired: effectiveRequired,
            visitedKeys: visitedKeys,
            depth: depth + 1,
            maxExpansionDepth: maxExpansionDepth,
          );
        }
        return;
      }
    } else if (typeIndex != null &&
        SchemaTypeIndex.isExternalReferenceType(node.type)) {
      final contract = typeIndex.contractFor(node.type);
      if (contract != null && contract.object.attributes.isNotEmpty) {
        if (!visitedKeys.contains(contract.canonicalKey) &&
            depth < maxExpansionDepth) {
          _walkExternalAttributes(
            contract.object.attributes,
            currentPath,
            leaves: leaves,
            typeIndex: typeIndex,
            parentRequired: effectiveRequired,
            visitedKeys: <String>{...visitedKeys, contract.canonicalKey},
            depth: depth + 1,
            maxExpansionDepth: maxExpansionDepth,
          );
          return;
        }
      } else {
        final vo = typeIndex.valueObjectFor(node.type);
        if (vo != null && vo.isComposite && vo.fields.isNotEmpty) {
          final voKey = 'vo:${vo.id}';
          if (!visitedKeys.contains(voKey) && depth < maxExpansionDepth) {
            _walkExternalAttributes(
              vo.fields,
              currentPath,
              leaves: leaves,
              typeIndex: typeIndex,
              parentRequired: effectiveRequired,
              visitedKeys: <String>{...visitedKeys, voKey},
              depth: depth + 1,
              maxExpansionDepth: maxExpansionDepth,
            );
            return;
          }
        } else {
          final shared = typeIndex.sharedSchemaTypeFor(node.type);
          if (shared != null && shared.children.isNotEmpty) {
            final sdlKey = 'sdl:${shared.name.toLowerCase()}';
            if (!visitedKeys.contains(sdlKey) && depth < maxExpansionDepth) {
              for (final child in shared.children) {
                _walkExternalSharedNode(
                  child,
                  currentPath,
                  leaves: leaves,
                  typeIndex: typeIndex,
                  parentRequired: effectiveRequired,
                  visitedKeys: <String>{...visitedKeys, sdlKey},
                  depth: depth + 1,
                  maxExpansionDepth: maxExpansionDepth,
                );
              }
              return;
            }
          }
        }
      }
    }
    if (node.type != 'null' && node.type != Yaml2JsonSchemasParser.objectType) {
      leaves.add((
        path: currentPath,
        name: node.name,
        type: node.type,
        required: effectiveRequired,
      ));
    }
  }

  /// Collecte les chemins feuilles d'un schéma DSL externe (`body.amount_cents`,
  /// `arguments.data.customerId`, `200.id`…).
  ///
  /// Lorsque [typeIndex] est fourni, déplie récursivement les types référencés
  /// (modèles de contrats, Value Objects composites et types SDL partagés) avec
  /// protection contre les cycles et plafond de profondeur.
  static List<({String path, String name, String type, bool required})>
  collectExternalLeafFields(
    List<JsonNode> sections, {
    SchemaTypeIndex? typeIndex,
    int maxExpansionDepth = SchemaTreeBuilder.defaultMaxExpansionDepth,
  }) {
    final leaves = <({String path, String name, String type, bool required})>[];

    void walk(JsonNode node, {required bool inPathSection}) {
      if (node.children.isEmpty) {
        if (node.type == 'null' ||
            node.type == Yaml2JsonSchemasParser.objectType) {
          return;
        }
        final nodeReq = inPathSection || node.properties['required'] == true;
        if (typeIndex != null &&
            SchemaTypeIndex.isExternalReferenceType(node.type)) {
          final contract = typeIndex.contractFor(node.type);
          if (contract != null && contract.object.attributes.isNotEmpty) {
            _walkExternalAttributes(
              contract.object.attributes,
              node.path,
              leaves: leaves,
              typeIndex: typeIndex,
              parentRequired: nodeReq,
              visitedKeys: <String>{contract.canonicalKey},
              depth: 1,
              maxExpansionDepth: maxExpansionDepth,
            );
            return;
          }
          final vo = typeIndex.valueObjectFor(node.type);
          if (vo != null && vo.isComposite && vo.fields.isNotEmpty) {
            _walkExternalAttributes(
              vo.fields,
              node.path,
              leaves: leaves,
              typeIndex: typeIndex,
              parentRequired: nodeReq,
              visitedKeys: <String>{'vo:${vo.id}'},
              depth: 1,
              maxExpansionDepth: maxExpansionDepth,
            );
            return;
          }
          final shared = typeIndex.sharedSchemaTypeFor(node.type);
          if (shared != null && shared.children.isNotEmpty) {
            final sdlKey = 'sdl:${shared.name.toLowerCase()}';
            for (final child in shared.children) {
              _walkExternalSharedNode(
                child,
                node.path,
                leaves: leaves,
                typeIndex: typeIndex,
                parentRequired: nodeReq,
                visitedKeys: <String>{sdlKey},
                depth: 1,
                maxExpansionDepth: maxExpansionDepth,
              );
            }
            return;
          }
        }
        leaves.add((
          path: node.path,
          name: node.name,
          type: node.type,
          required: nodeReq,
        ));
        return;
      }
      for (final child in node.children) {
        walk(child, inPathSection: inPathSection);
      }
    }

    for (final section in sections) {
      final isPath =
          section.name == 'path' ||
          section.name == 'params' ||
          section.name == 'parameters';
      if (section.children.isEmpty) {
        walk(section, inPathSection: isPath);
      } else {
        for (final child in section.children) {
          walk(child, inPathSection: isPath);
        }
      }
    }
    return leaves;
  }

  /// Collecte les chemins feuilles d'un [BusinessObjectSpec] (`id`,
  /// `identifiers.orderId`, `address.zipCode`…).
  ///
  /// Lorsque [typeIndex] est fourni, déplie récursivement les références
  /// (`referenceObjectId`), Value Objects composites et types SDL partagés.
  static List<({String path, String name, String type, bool required})>
  collectDomainObjectLeafFields(
    BusinessObjectSpec object, {
    SchemaTypeIndex? typeIndex,
    String? rootCanonicalKey,
    int maxExpansionDepth = SchemaTreeBuilder.defaultMaxExpansionDepth,
  }) {
    final leaves = <({String path, String name, String type, bool required})>[];
    final initialVisited = <String>{
      if (rootCanonicalKey != null && rootCanonicalKey.isNotEmpty)
        rootCanonicalKey,
    };

    void walk(
      List<BusinessAttribute> attrs,
      String prefix, {
      required Set<String> visitedKeys,
      required int depth,
    }) {
      for (final attr in attrs) {
        final currentPath = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
        if (typeIndex != null) {
          if (attr.type == BusinessAttributeType.reference) {
            final targetContract = typeIndex.contractFor(attr.referenceObjectId);
            if (targetContract != null &&
                targetContract.object.attributes.isNotEmpty &&
                !visitedKeys.contains(targetContract.canonicalKey) &&
                depth < maxExpansionDepth) {
              walk(
                targetContract.object.attributes,
                currentPath,
                visitedKeys: <String>{
                  ...visitedKeys,
                  targetContract.canonicalKey,
                },
                depth: depth + 1,
              );
              continue;
            }
            final targetVo = targetContract == null
                ? typeIndex.valueObjectFor(attr.referenceObjectId)
                : null;
            if (targetVo != null &&
                targetVo.isComposite &&
                targetVo.fields.isNotEmpty &&
                !visitedKeys.contains('vo:${targetVo.id}') &&
                depth < maxExpansionDepth) {
              walk(
                targetVo.fields,
                currentPath,
                visitedKeys: <String>{...visitedKeys, 'vo:${targetVo.id}'},
                depth: depth + 1,
              );
              continue;
            }
            leaves.add((
              path: currentPath,
              name: attr.name,
              type:
                  targetContract?.technicalName ??
                  targetVo?.technicalName ??
                  (attr.referenceObjectId.trim().isNotEmpty
                      ? attr.referenceObjectId.trim()
                      : 'ref'),
              required: attr.required,
            ));
            continue;
          }
          if (attr.type == BusinessAttributeType.valueObject) {
            final targetVo = typeIndex.valueObjectFor(attr.valueObjectId);
            if (targetVo != null &&
                targetVo.isComposite &&
                targetVo.fields.isNotEmpty &&
                !visitedKeys.contains('vo:${targetVo.id}') &&
                depth < maxExpansionDepth) {
              walk(
                targetVo.fields,
                currentPath,
                visitedKeys: <String>{...visitedKeys, 'vo:${targetVo.id}'},
                depth: depth + 1,
              );
              continue;
            }
            leaves.add((
              path: currentPath,
              name: attr.name,
              type:
                  targetVo?.technicalName ??
                  (attr.valueObjectId.trim().isNotEmpty
                      ? attr.valueObjectId.trim()
                      : 'vo'),
              required: attr.required,
            ));
            continue;
          }
        }
        if (attr.children.isEmpty) {
          leaves.add((
            path: currentPath,
            name: attr.name,
            type: attr.valueObjectId.isNotEmpty
                ? attr.valueObjectId
                : (attr.referenceObjectId.isNotEmpty
                      ? attr.referenceObjectId
                      : attr.type.dslKeyword),
            required: attr.required,
          ));
        } else if (depth < maxExpansionDepth) {
          walk(
            attr.children,
            currentPath,
            visitedKeys: visitedKeys,
            depth: depth + 1,
          );
        }
      }
    }

    walk(object.attributes, '', visitedKeys: initialVisited, depth: 0);
    return leaves;
  }

  /// Génère automatiquement les règles de correspondance évidentes (par nom
  /// normalisé `camelCase` ↔ `snake_case`) sans écraser les cibles déjà mappées.
  static List<OutboundFieldMappingRule> autoMatchFields({
    required BusinessObjectSpec domainObject,
    required List<JsonNode> externalSections,
    required List<OutboundFieldMappingRule> existingRules,
    required bool isRequestDirection,
    SchemaTypeIndex? typeIndex,
    String? rootCanonicalKey,
  }) {
    String norm(String raw) =>
        raw.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

    final domainLeaves = collectDomainObjectLeafFields(
      domainObject,
      typeIndex: typeIndex,
      rootCanonicalKey: rootCanonicalKey,
    );
    final externalLeaves = collectExternalLeafFields(
      externalSections,
      typeIndex: typeIndex,
    );
    if (domainLeaves.isEmpty || externalLeaves.isEmpty) {
      return existingRules;
    }

    final existingTargets = <String>{
      for (final r in existingRules) r.targetPath,
    };
    final added = <OutboundFieldMappingRule>[];

    if (isRequestDirection) {
      for (final ext in externalLeaves) {
        if (existingTargets.contains(ext.path)) continue;
        final extKey = norm(ext.name);
        final match = domainLeaves.where((d) => norm(d.name) == extKey).firstOrNull;
        if (match == null) continue;
        added.add(
          OutboundFieldMappingRule(
            id: 'fmap_${shortid.generate()}',
            sourceKind: OutboundFieldSourceKind.domainField,
            sourcePath: match.path,
            targetPath: ext.path,
            transformKind: match.name == ext.name
                ? OutboundTransformKind.direct
                : OutboundTransformKind.rename,
          ),
        );
        existingTargets.add(ext.path);
      }
    } else {
      for (final dom in domainLeaves) {
        if (existingTargets.contains(dom.path)) continue;
        final domKey = norm(dom.name);
        final match = externalLeaves.where((e) => norm(e.name) == domKey).firstOrNull;
        if (match == null) continue;
        added.add(
          OutboundFieldMappingRule(
            id: 'fmap_${shortid.generate()}',
            sourceKind: OutboundFieldSourceKind.domainField,
            sourcePath: match.path,
            targetPath: dom.path,
            transformKind: match.name == dom.name
                ? OutboundTransformKind.direct
                : OutboundTransformKind.rename,
          ),
        );
        existingTargets.add(dom.path);
      }
    }

    return <OutboundFieldMappingRule>[...existingRules, ...added];
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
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

  static Map<String, Object?> _nodeToJson(JsonNode node) => <String, Object?>{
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
      throw const FormatException('Arbre de mappings sortants invalide.');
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
        throw const FormatException('Nœud de mapping sortant invalide.');
      }
    }
    return nodes;
  }

  /// Désérialise depuis JSON.
  factory DomainOutboundMappings.fromJson(Object? raw) {
    if (raw case {
      'source': String source,
      'details': Map<String, dynamic> rawDetails,
    }) {
      final parsedDetails = rawDetails.map(
        (key, value) => MapEntry(key, OutboundCallDetails.fromJson(value)),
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
      return DomainOutboundMappings._(
        source,
        List.unmodifiable(_restore(rawNodes, null, {})),
        List.unmodifiable(_restore(raw['removed'] ?? const [], null, null)),
        Map.unmodifiable(parsedDetails),
        chatMessages: parsedChat,
      );
    }
    throw const FormatException('Document de mappings sortants invalide.');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is DomainOutboundMappings &&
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
