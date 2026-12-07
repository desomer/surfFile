/// Modèles immuables de l'atelier d'urbanisme DDD & Context Map :
/// Capability Map d'entreprise ([EnterpriseCapability]), Bounded Contexts
/// ([BoundedContext], [ExposedApiSpec], [PublishedEventSpec]), Relations DDD
/// stratégiques ([DddRelationType], [ContextMapRelation]) et Dépendances
/// inter-contextes / externes ([ContextDependency], [ContextDependencyMode],
/// [ContextDependencyCriticality]).
library;

import 'package:flutter/foundation.dart';

import 'system_capability.dart';

final RegExp _contextCodePattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

void _validateKebabCode(String code, String field) {
  if (code.length < 2 ||
      code.length > 64 ||
      !_contextCodePattern.hasMatch(code)) {
    throw FormatException('$field doit être en kebab-case (2 à 64 caractères).');
  }
}

List<String> _normalizeStringList(Iterable<String> items) {
  final seen = <String>{};
  final result = <String>[];
  for (final raw in items) {
    final trimmed = raw.trim();
    if (trimmed.isNotEmpty && seen.add(trimmed)) {
      result.add(trimmed);
    }
  }
  return List<String>.unmodifiable(result);
}

List<String> _readStringList(Object? raw) {
  if (raw is! List) return const <String>[];
  return _normalizeStringList([
    for (final item in raw)
      if (item is String) item,
  ]);
}

/// Pattern stratégique DDD de relation dans un Context Map.
enum DddRelationType {
  /// Partenariat bidirectionnel à objectifs et rythmes coordonnés.
  partnership(
    'Partnership',
    'P',
    'Équipes qui coordonnent conjointement leurs évolutions et livraisons.',
    isSymmetric: true,
  ),

  /// Noyau de modèle ou bibliothèque partagé explicitement entre deux contextes.
  sharedKernel(
    'Shared Kernel',
    'SK',
    'Sous-ensemble de modèle et/ou code partagé nécessitant une gouvernance commune.',
    isSymmetric: true,
  ),

  /// Relation Upstream/Downstream où l'Upstream prend en compte les besoins du Downstream.
  customerSupplier(
    'Customer-Supplier',
    'U/D · CS',
    'Le fournisseur (Upstream) planifie les évolutions en concertation avec le client (Downstream).',
    isSymmetric: false,
  ),

  /// Le Downstream adopte tel quel le modèle de l'Upstream sans traduction.
  conformist(
    'Conformist',
    'U/D · CF',
    'Le Downstream se conforme directement au modèle imposé par l’Upstream.',
    isSymmetric: false,
  ),

  /// Le Downstream isole son modèle métier via une couche de traduction dédiée.
  antiCorruptionLayer(
    'Anti-Corruption Layer (ACL)',
    'U/D · ACL',
    'Le Downstream protège son modèle interne par une couche d’adaptation et de traduction.',
    isSymmetric: false,
  ),

  /// L'Upstream expose un protocole/API standardisé pour plusieurs consommateurs.
  openHostService(
    'Open Host Service (OHS)',
    'U/D · OHS',
    'L’Upstream expose une interface de service formalisée et stable pour ses consommateurs.',
    isSymmetric: false,
  ),

  /// L'Upstream publie un langage d'échange documenté (schéma, événements, standard).
  publishedLanguage(
    'Published Language (PL)',
    'U/D · PL',
    'Échange fondé sur un langage/contrat documenté partagé (OpenAPI, AsyncAPI, JSON Schema).',
    isSymmetric: false,
  ),

  /// Combinaison classique Open Host Service + Published Language.
  ohsPublishedLanguage(
    'OHS / Published Language',
    'U/D · OHS/PL',
    'Service ouvert exposé avec un contrat publié standardisé pour de multiples consommateurs.',
    isSymmetric: false,
  ),

  /// Deux contextes choisissent explicitement de ne pas s'intégrer.
  separateWays(
    'Separate Ways',
    'SW',
    'Absence volontaire d’intégration pour préserver l’autonomie des équipes.',
    isSymmetric: true,
  ),

  /// Zone legacy fortement couplée à circonscrire (souvent via ACL).
  bigBallOfMud(
    'Big Ball of Mud',
    'BBoM',
    'Système ou zone legacy à fort couplage nécessitant isolation et précautions.',
    isSymmetric: false,
  );

  /// Construit un type de relation stratégique DDD.
  const DddRelationType(
    this.label,
    this.shortCode,
    this.description, {
    required this.isSymmetric,
  });

  /// Libellé complet affiché dans les formulaires et légendes.
  final String label;

  /// Code compact affiché sur les arêtes du graphe et les badges.
  final String shortCode;

  /// Explication courte du pattern DDD.
  final String description;

  /// Vrai si la relation est symétrique (pas d'orientation Upstream → Downstream stricte).
  final bool isSymmetric;

  /// Désérialise un type de relation DDD (`customerSupplier` par défaut si absent).
  static DddRelationType fromJson(Object? raw) {
    if (raw == null) return DddRelationType.customerSupplier;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return DddRelationType.customerSupplier;
      for (final value in values) {
        if (trimmed == value.name) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s\-/]+'), '_');
      switch (norm) {
        case 'p':
        case 'partnership':
        case 'partenariat':
          return DddRelationType.partnership;
        case 'sk':
        case 'shared_kernel':
        case 'sharedkernel':
          return DddRelationType.sharedKernel;
        case 'cs':
        case 'customer_supplier':
        case 'customersupplier':
        case 'client_fournisseur':
          return DddRelationType.customerSupplier;
        case 'cf':
        case 'conformist':
        case 'conformiste':
          return DddRelationType.conformist;
        case 'acl':
        case 'anti_corruption_layer':
        case 'anticorruptionlayer':
          return DddRelationType.antiCorruptionLayer;
        case 'ohs':
        case 'open_host_service':
        case 'openhostservice':
          return DddRelationType.openHostService;
        case 'pl':
        case 'published_language':
        case 'publishedlanguage':
          return DddRelationType.publishedLanguage;
        case 'ohs_pl':
        case 'ohs_published_language':
        case 'ohspublishedlanguage':
          return DddRelationType.ohsPublishedLanguage;
        case 'sw':
        case 'separate_ways':
        case 'separateways':
          return DddRelationType.separateWays;
        case 'bbom':
        case 'big_ball_of_mud':
        case 'bigballofmud':
          return DddRelationType.bigBallOfMud;
      }
    }
    throw FormatException('Type de relation DDD inconnu : $raw');
  }
}

/// Mode technique d'interaction / dépendance entre contextes ou systèmes.
enum ContextDependencyMode {
  /// Appel API synchrone (REST, GraphQL, gRPC, SOAP).
  syncApi('API Synchrone', 'Sync'),

  /// Échange asynchrone par événements / messages (Kafka, RabbitMQ, SNS/SQS…).
  asyncEvent('Événement Asynchrone', 'Async'),

  /// Partage direct de base de données (couplage fort / legacy).
  sharedDatabase('Base partagée', 'DB'),

  /// Échange par batch, fichier plat ou ETL.
  batchFile('Batch / Fichier', 'Batch'),

  /// Couplage compile-time via bibliothèque, package ou SDK.
  librarySdk('Librairie / SDK', 'SDK');

  /// Construit un mode de dépendance.
  const ContextDependencyMode(this.label, this.shortLabel);

  /// Libellé complet.
  final String label;

  /// Libellé court pour les badges et arêtes.
  final String shortLabel;

  /// Désérialise un mode de dépendance (`syncApi` par défaut si absent).
  static ContextDependencyMode fromJson(Object? raw) {
    if (raw == null) return ContextDependencyMode.syncApi;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return ContextDependencyMode.syncApi;
      for (final value in values) {
        if (trimmed == value.name) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s\-/]+'), '_');
      switch (norm) {
        case 'sync':
        case 'sync_api':
        case 'syncapi':
        case 'api':
        case 'rest':
        case 'http':
        case 'grpc':
          return ContextDependencyMode.syncApi;
        case 'async':
        case 'async_event':
        case 'asyncevent':
        case 'event':
        case 'messaging':
        case 'pubsub':
          return ContextDependencyMode.asyncEvent;
        case 'db':
        case 'database':
        case 'shared_db':
        case 'shared_database':
        case 'shareddatabase':
          return ContextDependencyMode.sharedDatabase;
        case 'batch':
        case 'file':
        case 'etl':
        case 'batch_file':
        case 'batchfile':
          return ContextDependencyMode.batchFile;
        case 'sdk':
        case 'library':
        case 'package':
        case 'library_sdk':
        case 'librarysdk':
          return ContextDependencyMode.librarySdk;
      }
    }
    throw FormatException('Mode de dépendance inconnu : $raw');
  }
}

/// Criticité opérationnelle d'une relation ou dépendance inter-contextes.
enum ContextDependencyCriticality {
  /// Faible impact en cas d'indisponibilité.
  low('Faible'),

  /// Impact modéré ou contournable.
  medium('Moyenne'),

  /// Impact métier significatif.
  high('Haute'),

  /// Dépendance bloquante pour le parcours critique.
  critical('Critique');

  /// Construit un niveau de criticité.
  const ContextDependencyCriticality(this.label);

  /// Libellé affiché.
  final String label;

  /// Désérialise une criticité (`medium` par défaut si absente).
  static ContextDependencyCriticality fromJson(Object? raw) {
    if (raw == null) return ContextDependencyCriticality.medium;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return ContextDependencyCriticality.medium;
      for (final value in values) {
        if (trimmed == value.name) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s-]+'), '_');
      switch (norm) {
        case 'low':
        case 'faible':
          return ContextDependencyCriticality.low;
        case 'medium':
        case 'moyenne':
        case 'moderate':
          return ContextDependencyCriticality.medium;
        case 'high':
        case 'haute':
        case 'elevee':
        case 'élevée':
          return ContextDependencyCriticality.high;
        case 'critical':
        case 'critique':
        case 'bloquant':
          return ContextDependencyCriticality.critical;
      }
    }
    throw FormatException('Criticité de dépendance inconnue : $raw');
  }
}

/// API exposée par un [BoundedContext] (contrat entrant publié pour ses consommateurs).
@immutable
class ExposedApiSpec {
  /// Crée une spécification d'API exposée.
  const ExposedApiSpec({
    required this.id,
    required this.name,
    this.protocol = 'REST',
    this.endpoint = '',
    this.description = '',
    this.ownerServiceId,
    this.linkedInboundEndpointName,
    this.isPublic = false,
    this.sla = '',
  });

  /// Identifiant unique au sein du Bounded Context.
  final String id;

  /// Nom lisible de l'API (ex. `Orders API v1`, `POST /orders`).
  final String name;

  /// Protocole d'exposition (`REST`, `GraphQL`, `gRPC`, `WebSocket`, `SOAP`…).
  final String protocol;

  /// Chemin de base, opération ou route exposée (ex. `/api/v1/orders`).
  final String endpoint;

  /// Description fonctionnelle / contrat de service.
  final String description;

  /// Identifiant optionnel du [Microservice] portant cette API.
  final String? ownerServiceId;

  /// Nom optionnel de l'endpoint entrant synchronisé depuis `domain.inboundEndpoints`.
  final String? linkedInboundEndpointName;

  /// Indique si cette API est exposée publiquement / en dehors de l'organisation.
  final bool isPublic;

  /// Engagement de service optionnel (ex. `99.9% · p95 < 200ms`).
  final String sla;

  /// Vérifie les invariants de l'API exposée.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant d’API exposée requis.');
    }
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom d’une API exposée doit contenir 2 à 255 caractères.',
      );
    }
    if (protocol.trim().isEmpty || protocol.length > 64) {
      throw const FormatException(
        'Le protocole d’une API exposée est requis (max 64 caractères).',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description de l’API exposée dépasse 2000 caractères.',
      );
    }
  }

  /// Copie modifiée.
  ExposedApiSpec copyWith({
    String? id,
    String? name,
    String? protocol,
    String? endpoint,
    String? description,
    String? ownerServiceId,
    bool clearOwnerServiceId = false,
    String? linkedInboundEndpointName,
    bool clearLinkedInboundEndpointName = false,
    bool? isPublic,
    String? sla,
  }) => ExposedApiSpec(
    id: id ?? this.id,
    name: name ?? this.name,
    protocol: protocol ?? this.protocol,
    endpoint: endpoint ?? this.endpoint,
    description: description ?? this.description,
    ownerServiceId: clearOwnerServiceId
        ? null
        : (ownerServiceId ?? this.ownerServiceId),
    linkedInboundEndpointName: clearLinkedInboundEndpointName
        ? null
        : (linkedInboundEndpointName ?? this.linkedInboundEndpointName),
    isPublic: isPublic ?? this.isPublic,
    sla: sla ?? this.sla,
  );

  /// Sérialise l'API exposée en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'protocol': protocol,
    if (endpoint.trim().isNotEmpty) 'endpoint': endpoint.trim(),
    if (description.trim().isNotEmpty) 'description': description,
    if (ownerServiceId != null && ownerServiceId!.trim().isNotEmpty)
      'ownerServiceId': ownerServiceId!.trim(),
    if (linkedInboundEndpointName != null &&
        linkedInboundEndpointName!.trim().isNotEmpty)
      'linkedInboundEndpointName': linkedInboundEndpointName!.trim(),
    if (isPublic) 'isPublic': true,
    if (sla.trim().isNotEmpty) 'sla': sla.trim(),
  };

  /// Désérialise et valide une API exposée.
  factory ExposedApiSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('API exposée invalide.');
    }
    final rawOwner = (raw['ownerServiceId'] as String?)?.trim();
    final rawLinked = (raw['linkedInboundEndpointName'] as String?)?.trim();
    final item = ExposedApiSpec(
      id: (raw['id'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      protocol: ((raw['protocol'] as String?)?.trim().isNotEmpty ?? false)
          ? (raw['protocol'] as String).trim()
          : 'REST',
      endpoint: (raw['endpoint'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      ownerServiceId: (rawOwner == null || rawOwner.isEmpty) ? null : rawOwner,
      linkedInboundEndpointName: (rawLinked == null || rawLinked.isEmpty)
          ? null
          : rawLinked,
      isPublic: raw['isPublic'] as bool? ?? false,
      sla: (raw['sla'] as String? ?? '').trim(),
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ExposedApiSpec &&
          other.id == id &&
          other.name == name &&
          other.protocol == protocol &&
          other.endpoint == endpoint &&
          other.description == description &&
          other.ownerServiceId == ownerServiceId &&
          other.linkedInboundEndpointName == linkedInboundEndpointName &&
          other.isPublic == isPublic &&
          other.sla == sla;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    protocol,
    endpoint,
    description,
    ownerServiceId,
    linkedInboundEndpointName,
    isPublic,
    sla,
  );
}

/// Événement métier publié par un [BoundedContext] sur un bus / canal d'événements.
@immutable
class PublishedEventSpec {
  /// Crée une spécification d'événement publié.
  PublishedEventSpec({
    required this.id,
    required this.name,
    this.channel = '',
    this.description = '',
    List<String> payloadSummary = const <String>[],
    this.ownerServiceId,
    this.linkedSourceRef,
  }) : payloadSummary = _normalizeStringList(payloadSummary);

  /// Identifiant unique au sein du Bounded Context.
  final String id;

  /// Nom de l'événement métier (au passé, ex. `OrderSubmitted`, `CommandeValidée`).
  final String name;

  /// Canal, topic ou exchange de publication (ex. `orders.events.v1`).
  final String channel;

  /// Description métier de l'événement.
  final String description;

  /// Champs métier clés publiés dans le payload.
  final List<String> payloadSummary;

  /// Identifiant optionnel du [Microservice] émetteur.
  final String? ownerServiceId;

  /// Référence optionnelle d'origine (endpoint AsyncAPI, appel sortant ou Event Storming).
  final String? linkedSourceRef;

  /// Vérifie les invariants de l'événement publié.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant d’événement publié requis.');
    }
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom d’un événement publié doit contenir 2 à 255 caractères.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description de l’événement publié dépasse 2000 caractères.',
      );
    }
  }

  /// Copie modifiée.
  PublishedEventSpec copyWith({
    String? id,
    String? name,
    String? channel,
    String? description,
    List<String>? payloadSummary,
    String? ownerServiceId,
    bool clearOwnerServiceId = false,
    String? linkedSourceRef,
    bool clearLinkedSourceRef = false,
  }) => PublishedEventSpec(
    id: id ?? this.id,
    name: name ?? this.name,
    channel: channel ?? this.channel,
    description: description ?? this.description,
    payloadSummary: payloadSummary ?? this.payloadSummary,
    ownerServiceId: clearOwnerServiceId
        ? null
        : (ownerServiceId ?? this.ownerServiceId),
    linkedSourceRef: clearLinkedSourceRef
        ? null
        : (linkedSourceRef ?? this.linkedSourceRef),
  );

  /// Sérialise l'événement publié en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (channel.trim().isNotEmpty) 'channel': channel.trim(),
    if (description.trim().isNotEmpty) 'description': description,
    if (payloadSummary.isNotEmpty) 'payloadSummary': payloadSummary,
    if (ownerServiceId != null && ownerServiceId!.trim().isNotEmpty)
      'ownerServiceId': ownerServiceId!.trim(),
    if (linkedSourceRef != null && linkedSourceRef!.trim().isNotEmpty)
      'linkedSourceRef': linkedSourceRef!.trim(),
  };

  /// Désérialise et valide un événement publié.
  factory PublishedEventSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Événement publié invalide.');
    }
    final rawOwner = (raw['ownerServiceId'] as String?)?.trim();
    final rawRef = (raw['linkedSourceRef'] as String?)?.trim();
    final item = PublishedEventSpec(
      id: (raw['id'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      channel: (raw['channel'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      payloadSummary: _readStringList(raw['payloadSummary']),
      ownerServiceId: (rawOwner == null || rawOwner.isEmpty) ? null : rawOwner,
      linkedSourceRef: (rawRef == null || rawRef.isEmpty) ? null : rawRef,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PublishedEventSpec &&
          other.id == id &&
          other.name == name &&
          other.channel == channel &&
          other.description == description &&
          listEquals(other.payloadSummary, payloadSummary) &&
          other.ownerServiceId == ownerServiceId &&
          other.linkedSourceRef == linkedSourceRef;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    channel,
    description,
    Object.hashAll(payloadSummary),
    ownerServiceId,
    linkedSourceRef,
  );
}

/// Bounded Context DDD rattaché à un [FunctionalDomain] (relation 1 Domaine → N Bounded Contexts).
///
/// Porte tous les attributs d'un Context Map moderne : équipe propriétaire
/// (`ownerTeam`), classification stratégique (`Core` / `Supporting` / `Generic`),
/// applicatifs rattachés (`systemIds`), capabilities réalisées (`capabilityIds`),
/// APIs exposées (`exposedApis`) et événements publiés (`publishedEvents`).
@immutable
class BoundedContext {
  /// Crée un Bounded Context immuable.
  BoundedContext({
    required this.id,
    required this.domainId,
    required this.code,
    required this.name,
    this.description = '',
    this.ownerTeam = '',
    this.strategicType = CapabilityStrategicType.core,
    this.ubiquitousLanguageSummary = '',
    List<String> systemIds = const <String>[],
    List<String> capabilityIds = const <String>[],
    List<ExposedApiSpec> exposedApis = const <ExposedApiSpec>[],
    List<PublishedEventSpec> publishedEvents = const <PublishedEventSpec>[],
    this.canvasX,
    this.canvasY,
    this.isActive = true,
  }) : systemIds = _normalizeStringList(systemIds),
       capabilityIds = _normalizeStringList(capabilityIds),
       exposedApis = List<ExposedApiSpec>.unmodifiable(exposedApis),
       publishedEvents = List<PublishedEventSpec>.unmodifiable(publishedEvents);

  /// Identifiant technique unique dans le workspace.
  final String id;

  /// Identifiant du domaine applicatif parent (`FunctionalDomain.id`).
  final String domainId;

  /// Code canonique en kebab-case, unique dans le domaine.
  final String code;

  /// Nom affiché du Bounded Context.
  final String name;

  /// Description de la frontière métier et des responsabilités.
  final String description;

  /// Équipe produit / engineering propriétaire (ex. `Squad Checkout`).
  final String ownerTeam;

  /// Classification stratégique DDD (`Core`, `Supporting`, `Generic`).
  final CapabilityStrategicType strategicType;

  /// Synthèse du langage ubiquitaire et des concepts clés du contexte.
  final String ubiquitousLanguageSummary;

  /// Identifiants des applicatifs (`Microservice.id`) implémentant ce contexte.
  final List<String> systemIds;

  /// Identifiants des capabilities (`EnterpriseCapability.id` ou `SystemCapability.id`).
  final List<String> capabilityIds;

  /// APIs synchrones exposées par ce Bounded Context.
  final List<ExposedApiSpec> exposedApis;

  /// Événements de domaine publiés par ce Bounded Context.
  final List<PublishedEventSpec> publishedEvents;

  /// Position horizontale persistée sur le graphe Context Map (optionnelle).
  final double? canvasX;

  /// Position verticale persistée sur le graphe Context Map (optionnelle).
  final double? canvasY;

  /// Indique si le Bounded Context est actif.
  final bool isActive;

  /// Retourne une copie nettoyée des références vers un applicatif supprimé.
  BoundedContext withoutSystemReference(String removedServiceId) {
    final hasSystem = systemIds.contains(removedServiceId);
    final hasApiOwner = exposedApis.any(
      (a) => a.ownerServiceId == removedServiceId,
    );
    final hasEventOwner = publishedEvents.any(
      (e) => e.ownerServiceId == removedServiceId,
    );
    if (!hasSystem && !hasApiOwner && !hasEventOwner) return this;
    return copyWith(
      systemIds: hasSystem
          ? systemIds.where((id) => id != removedServiceId).toList()
          : systemIds,
      exposedApis: hasApiOwner
          ? [
              for (final api in exposedApis)
                api.ownerServiceId == removedServiceId
                    ? api.copyWith(clearOwnerServiceId: true)
                    : api,
            ]
          : exposedApis,
      publishedEvents: hasEventOwner
          ? [
              for (final ev in publishedEvents)
                ev.ownerServiceId == removedServiceId
                    ? ev.copyWith(clearOwnerServiceId: true)
                    : ev,
            ]
          : publishedEvents,
    );
  }

  /// Vérifie les invariants du Bounded Context.
  void validate() {
    if (id.trim().isEmpty || domainId.trim().isEmpty) {
      throw const FormatException(
        'Identifiants de Bounded Context et de domaine requis.',
      );
    }
    _validateKebabCode(code, 'BoundedContext.code');
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom du Bounded Context doit contenir 2 à 255 caractères.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description du Bounded Context dépasse 2000 caractères.',
      );
    }
    if (ownerTeam.length > 255) {
      throw const FormatException(
        'Le nom de l’équipe propriétaire (Owner Team) dépasse 255 caractères.',
      );
    }
    if (ubiquitousLanguageSummary.length > 2000) {
      throw const FormatException(
        'La synthèse du langage ubiquitaire dépasse 2000 caractères.',
      );
    }
    final apiIds = <String>{};
    for (final api in exposedApis) {
      api.validate();
      if (!apiIds.add(api.id)) {
        throw FormatException(
          'Identifiant d’API exposée dupliqué dans $code : ${api.id}',
        );
      }
    }
    final eventIds = <String>{};
    for (final ev in publishedEvents) {
      ev.validate();
      if (!eventIds.add(ev.id)) {
        throw FormatException(
          'Identifiant d’événement publié dupliqué dans $code : ${ev.id}',
        );
      }
    }
  }

  /// Copie modifiée.
  BoundedContext copyWith({
    String? id,
    String? domainId,
    String? code,
    String? name,
    String? description,
    String? ownerTeam,
    CapabilityStrategicType? strategicType,
    String? ubiquitousLanguageSummary,
    List<String>? systemIds,
    List<String>? capabilityIds,
    List<ExposedApiSpec>? exposedApis,
    List<PublishedEventSpec>? publishedEvents,
    double? canvasX,
    double? canvasY,
    bool clearCanvasPosition = false,
    bool? isActive,
  }) => BoundedContext(
    id: id ?? this.id,
    domainId: domainId ?? this.domainId,
    code: code ?? this.code,
    name: name ?? this.name,
    description: description ?? this.description,
    ownerTeam: ownerTeam ?? this.ownerTeam,
    strategicType: strategicType ?? this.strategicType,
    ubiquitousLanguageSummary:
        ubiquitousLanguageSummary ?? this.ubiquitousLanguageSummary,
    systemIds: systemIds ?? this.systemIds,
    capabilityIds: capabilityIds ?? this.capabilityIds,
    exposedApis: exposedApis ?? this.exposedApis,
    publishedEvents: publishedEvents ?? this.publishedEvents,
    canvasX: clearCanvasPosition ? null : (canvasX ?? this.canvasX),
    canvasY: clearCanvasPosition ? null : (canvasY ?? this.canvasY),
    isActive: isActive ?? this.isActive,
  );

  /// Sérialise le Bounded Context en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'domainId': domainId,
    'code': code,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    if (ownerTeam.trim().isNotEmpty) 'ownerTeam': ownerTeam.trim(),
    'strategicType': strategicType.name,
    if (ubiquitousLanguageSummary.trim().isNotEmpty)
      'ubiquitousLanguageSummary': ubiquitousLanguageSummary.trim(),
    if (systemIds.isNotEmpty) 'systemIds': systemIds,
    if (capabilityIds.isNotEmpty) 'capabilityIds': capabilityIds,
    if (exposedApis.isNotEmpty)
      'exposedApis': [for (final api in exposedApis) api.toJson()],
    if (publishedEvents.isNotEmpty)
      'publishedEvents': [for (final ev in publishedEvents) ev.toJson()],
    if (canvasX != null) 'canvasX': canvasX,
    if (canvasY != null) 'canvasY': canvasY,
    'isActive': isActive,
  };

  /// Désérialise et valide un Bounded Context.
  factory BoundedContext.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Bounded Context invalide.');
    }
    final rawApis = raw['exposedApis'];
    final rawEvents = raw['publishedEvents'];
    final item = BoundedContext(
      id: (raw['id'] as String? ?? '').trim(),
      domainId: (raw['domainId'] as String? ?? '').trim(),
      code: (raw['code'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      ownerTeam: (raw['ownerTeam'] as String? ?? '').trim(),
      strategicType: CapabilityStrategicType.fromJson(
        raw['strategicType'],
        defaultValue: CapabilityStrategicType.core,
      ),
      ubiquitousLanguageSummary:
          (raw['ubiquitousLanguageSummary'] as String? ?? '').trim(),
      systemIds: _readStringList(raw['systemIds']),
      capabilityIds: _readStringList(raw['capabilityIds']),
      exposedApis: rawApis is List
          ? [for (final api in rawApis) ExposedApiSpec.fromJson(api)]
          : const <ExposedApiSpec>[],
      publishedEvents: rawEvents is List
          ? [for (final ev in rawEvents) PublishedEventSpec.fromJson(ev)]
          : const <PublishedEventSpec>[],
      canvasX: (raw['canvasX'] as num?)?.toDouble(),
      canvasY: (raw['canvasY'] as num?)?.toDouble(),
      isActive: raw['isActive'] as bool? ?? true,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is BoundedContext &&
          other.id == id &&
          other.domainId == domainId &&
          other.code == code &&
          other.name == name &&
          other.description == description &&
          other.ownerTeam == ownerTeam &&
          other.strategicType == strategicType &&
          other.ubiquitousLanguageSummary == ubiquitousLanguageSummary &&
          listEquals(other.systemIds, systemIds) &&
          listEquals(other.capabilityIds, capabilityIds) &&
          listEquals(other.exposedApis, exposedApis) &&
          listEquals(other.publishedEvents, publishedEvents) &&
          other.canvasX == canvasX &&
          other.canvasY == canvasY &&
          other.isActive == isActive;

  @override
  int get hashCode => Object.hash(
    id,
    domainId,
    code,
    name,
    description,
    ownerTeam,
    strategicType,
    ubiquitousLanguageSummary,
    Object.hashAll(systemIds),
    Object.hashAll(capabilityIds),
    Object.hashAll(exposedApis),
    Object.hashAll(publishedEvents),
    canvasX,
    canvasY,
    isActive,
  );
}

/// Relation stratégique DDD entre deux [BoundedContext] dans le Context Map.
@immutable
class ContextMapRelation {
  /// Crée une relation DDD de Context Map.
  ContextMapRelation({
    required this.id,
    required this.upstreamContextId,
    required this.downstreamContextId,
    required this.relationType,
    this.dependencyMode = ContextDependencyMode.syncApi,
    this.criticality = ContextDependencyCriticality.medium,
    this.protocol = '',
    this.description = '',
    List<String> consumedApis = const <String>[],
    List<String> consumedEvents = const <String>[],
    this.notes = '',
  }) : consumedApis = _normalizeStringList(consumedApis),
       consumedEvents = _normalizeStringList(consumedEvents);

  /// Identifiant unique de la relation.
  final String id;

  /// Bounded Context fournisseur / Upstream (ou pair A pour les relations symétriques).
  final String upstreamContextId;

  /// Bounded Context consommateur / Downstream (ou pair B pour les relations symétriques).
  final String downstreamContextId;

  /// Pattern stratégique DDD de la relation.
  final DddRelationType relationType;

  /// Mode d'intégration principal (synchrone, événementiel, DB partagée, batch, SDK).
  final ContextDependencyMode dependencyMode;

  /// Criticité opérationnelle de la relation.
  final ContextDependencyCriticality criticality;

  /// Protocole ou canal précis (ex. `REST / HTTPS`, `Kafka`, `gRPC`).
  final String protocol;

  /// Description fonctionnelle de l'échange.
  final String description;

  /// Noms ou IDs des APIs consommées depuis l'Upstream.
  final List<String> consumedApis;

  /// Noms ou IDs des événements consommés depuis l'Upstream.
  final List<String> consumedEvents;

  /// Notes d'architecture, risques de couplage ou plan d'évolution.
  final String notes;

  /// Vérifie les invariants de la relation DDD.
  void validate() {
    if (id.trim().isEmpty ||
        upstreamContextId.trim().isEmpty ||
        downstreamContextId.trim().isEmpty) {
      throw const FormatException(
        'Identifiants de relation DDD, Upstream et Downstream requis.',
      );
    }
    if (upstreamContextId.trim() == downstreamContextId.trim()) {
      throw const FormatException(
        'Une relation DDD ne peut pas relier un Bounded Context à lui-même.',
      );
    }
    if (description.length > 2000 || notes.length > 2000) {
      throw const FormatException(
        'La description ou les notes de relation DDD dépassent 2000 caractères.',
      );
    }
  }

  /// Copie modifiée.
  ContextMapRelation copyWith({
    String? id,
    String? upstreamContextId,
    String? downstreamContextId,
    DddRelationType? relationType,
    ContextDependencyMode? dependencyMode,
    ContextDependencyCriticality? criticality,
    String? protocol,
    String? description,
    List<String>? consumedApis,
    List<String>? consumedEvents,
    String? notes,
  }) => ContextMapRelation(
    id: id ?? this.id,
    upstreamContextId: upstreamContextId ?? this.upstreamContextId,
    downstreamContextId: downstreamContextId ?? this.downstreamContextId,
    relationType: relationType ?? this.relationType,
    dependencyMode: dependencyMode ?? this.dependencyMode,
    criticality: criticality ?? this.criticality,
    protocol: protocol ?? this.protocol,
    description: description ?? this.description,
    consumedApis: consumedApis ?? this.consumedApis,
    consumedEvents: consumedEvents ?? this.consumedEvents,
    notes: notes ?? this.notes,
  );

  /// Sérialise la relation DDD en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'upstreamContextId': upstreamContextId,
    'downstreamContextId': downstreamContextId,
    'relationType': relationType.name,
    'dependencyMode': dependencyMode.name,
    'criticality': criticality.name,
    if (protocol.trim().isNotEmpty) 'protocol': protocol.trim(),
    if (description.trim().isNotEmpty) 'description': description,
    if (consumedApis.isNotEmpty) 'consumedApis': consumedApis,
    if (consumedEvents.isNotEmpty) 'consumedEvents': consumedEvents,
    if (notes.trim().isNotEmpty) 'notes': notes,
  };

  /// Désérialise et valide une relation DDD.
  factory ContextMapRelation.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Relation Context Map invalide.');
    }
    final item = ContextMapRelation(
      id: (raw['id'] as String? ?? '').trim(),
      upstreamContextId: (raw['upstreamContextId'] as String? ?? '').trim(),
      downstreamContextId: (raw['downstreamContextId'] as String? ?? '').trim(),
      relationType: DddRelationType.fromJson(raw['relationType']),
      dependencyMode: ContextDependencyMode.fromJson(raw['dependencyMode']),
      criticality: ContextDependencyCriticality.fromJson(raw['criticality']),
      protocol: (raw['protocol'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      consumedApis: _readStringList(raw['consumedApis']),
      consumedEvents: _readStringList(raw['consumedEvents']),
      notes: raw['notes'] as String? ?? '',
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContextMapRelation &&
          other.id == id &&
          other.upstreamContextId == upstreamContextId &&
          other.downstreamContextId == downstreamContextId &&
          other.relationType == relationType &&
          other.dependencyMode == dependencyMode &&
          other.criticality == criticality &&
          other.protocol == protocol &&
          other.description == description &&
          listEquals(other.consumedApis, consumedApis) &&
          listEquals(other.consumedEvents, consumedEvents) &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(
    id,
    upstreamContextId,
    downstreamContextId,
    relationType,
    dependencyMode,
    criticality,
    protocol,
    description,
    Object.hashAll(consumedApis),
    Object.hashAll(consumedEvents),
    notes,
  );
}

/// Dépendance technique ou opérationnelle d'un [BoundedContext] vers un autre
/// [BoundedContext] ou vers un système externe / outil open-source (`Microservice`).
@immutable
class ContextDependency {
  /// Crée une dépendance inter-contexte ou externe.
  const ContextDependency({
    required this.id,
    required this.sourceContextId,
    this.sourceServiceId,
    this.targetContextId,
    this.targetSystemId,
    this.mode = ContextDependencyMode.syncApi,
    this.criticality = ContextDependencyCriticality.medium,
    this.protocol = '',
    this.contractOrEvent = '',
    this.description = '',
    this.linkedOutboundCallId,
  });

  /// Identifiant technique unique.
  final String id;

  /// Identifiant du [BoundedContext] consommateur.
  final String sourceContextId;

  /// Identifiant optionnel du [Microservice] consommateur au sein du contexte source.
  final String? sourceServiceId;

  /// Identifiant optionnel du [BoundedContext] cible.
  final String? targetContextId;

  /// Identifiant optionnel du système cible (`Microservice.id`, ex. app externe / OSS).
  final String? targetSystemId;

  /// Mode d'échange (Sync API, Async Event, DB partagée, Batch, SDK).
  final ContextDependencyMode mode;

  /// Criticité opérationnelle.
  final ContextDependencyCriticality criticality;

  /// Protocole ou transport (ex. `REST / HTTPS`, `Kafka`, `SMTP`, `JDBC`).
  final String protocol;

  /// Nom du contrat API, endpoint ou événement échangé.
  final String contractOrEvent;

  /// Description fonctionnelle ou contrainte de résilience.
  final String description;

  /// Identifiant optionnel de l'appel sortant synchronisé depuis `domain.outboundMappings`.
  final String? linkedOutboundCallId;

  /// Vérifie les invariants de la dépendance.
  void validate() {
    if (id.trim().isEmpty || sourceContextId.trim().isEmpty) {
      throw const FormatException(
        'Identifiants de dépendance et de Bounded Context source requis.',
      );
    }
    final hasTargetBc = targetContextId != null && targetContextId!.trim().isNotEmpty;
    final hasTargetSys = targetSystemId != null && targetSystemId!.trim().isNotEmpty;
    if (!hasTargetBc && !hasTargetSys) {
      throw const FormatException(
        'Une dépendance doit cibler un Bounded Context ou un applicatif/système.',
      );
    }
    if (hasTargetBc &&
        !hasTargetSys &&
        targetContextId!.trim() == sourceContextId.trim()) {
      throw const FormatException(
        'Une dépendance inter-contexte ne peut pas cibler le même Bounded Context sans système distinct.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description de dépendance dépasse 2000 caractères.',
      );
    }
  }

  /// Copie modifiée.
  ContextDependency copyWith({
    String? id,
    String? sourceContextId,
    String? sourceServiceId,
    bool clearSourceServiceId = false,
    String? targetContextId,
    bool clearTargetContextId = false,
    String? targetSystemId,
    bool clearTargetSystemId = false,
    ContextDependencyMode? mode,
    ContextDependencyCriticality? criticality,
    String? protocol,
    String? contractOrEvent,
    String? description,
    String? linkedOutboundCallId,
    bool clearLinkedOutboundCallId = false,
  }) => ContextDependency(
    id: id ?? this.id,
    sourceContextId: sourceContextId ?? this.sourceContextId,
    sourceServiceId: clearSourceServiceId
        ? null
        : (sourceServiceId ?? this.sourceServiceId),
    targetContextId: clearTargetContextId
        ? null
        : (targetContextId ?? this.targetContextId),
    targetSystemId: clearTargetSystemId
        ? null
        : (targetSystemId ?? this.targetSystemId),
    mode: mode ?? this.mode,
    criticality: criticality ?? this.criticality,
    protocol: protocol ?? this.protocol,
    contractOrEvent: contractOrEvent ?? this.contractOrEvent,
    description: description ?? this.description,
    linkedOutboundCallId: clearLinkedOutboundCallId
        ? null
        : (linkedOutboundCallId ?? this.linkedOutboundCallId),
  );

  /// Sérialise la dépendance en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'sourceContextId': sourceContextId,
    if (sourceServiceId != null && sourceServiceId!.trim().isNotEmpty)
      'sourceServiceId': sourceServiceId!.trim(),
    if (targetContextId != null && targetContextId!.trim().isNotEmpty)
      'targetContextId': targetContextId!.trim(),
    if (targetSystemId != null && targetSystemId!.trim().isNotEmpty)
      'targetSystemId': targetSystemId!.trim(),
    'mode': mode.name,
    'criticality': criticality.name,
    if (protocol.trim().isNotEmpty) 'protocol': protocol.trim(),
    if (contractOrEvent.trim().isNotEmpty)
      'contractOrEvent': contractOrEvent.trim(),
    if (description.trim().isNotEmpty) 'description': description,
    if (linkedOutboundCallId != null && linkedOutboundCallId!.trim().isNotEmpty)
      'linkedOutboundCallId': linkedOutboundCallId!.trim(),
  };

  /// Désérialise et valide une dépendance.
  factory ContextDependency.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Dépendance de Context Map invalide.');
    }
    String? nonEmpty(Object? value) {
      if (value is! String) return null;
      final t = value.trim();
      return t.isEmpty ? null : t;
    }

    final item = ContextDependency(
      id: (raw['id'] as String? ?? '').trim(),
      sourceContextId: (raw['sourceContextId'] as String? ?? '').trim(),
      sourceServiceId: nonEmpty(raw['sourceServiceId']),
      targetContextId: nonEmpty(raw['targetContextId']),
      targetSystemId: nonEmpty(raw['targetSystemId']),
      mode: ContextDependencyMode.fromJson(raw['mode']),
      criticality: ContextDependencyCriticality.fromJson(raw['criticality']),
      protocol: (raw['protocol'] as String? ?? '').trim(),
      contractOrEvent: (raw['contractOrEvent'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      linkedOutboundCallId: nonEmpty(raw['linkedOutboundCallId']),
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContextDependency &&
          other.id == id &&
          other.sourceContextId == sourceContextId &&
          other.sourceServiceId == sourceServiceId &&
          other.targetContextId == targetContextId &&
          other.targetSystemId == targetSystemId &&
          other.mode == mode &&
          other.criticality == criticality &&
          other.protocol == protocol &&
          other.contractOrEvent == contractOrEvent &&
          other.description == description &&
          other.linkedOutboundCallId == linkedOutboundCallId;

  @override
  int get hashCode => Object.hash(
    id,
    sourceContextId,
    sourceServiceId,
    targetContextId,
    targetSystemId,
    mode,
    criticality,
    protocol,
    contractOrEvent,
    description,
    linkedOutboundCallId,
  );
}

/// Business Capability d'entreprise (niveau L1 ou L2) de la **Capability Map**,
/// positionnée en amont des [BoundedContext] et reliée aux [SystemCapability]
/// portées par les applicatifs.
@immutable
class EnterpriseCapability {
  /// Crée une capability d'entreprise.
  EnterpriseCapability({
    required this.id,
    required this.code,
    required this.name,
    this.description = '',
    this.parentCapabilityId,
    this.strategicType = CapabilityStrategicType.core,
    this.maturity = CapabilityMaturity.existing,
    this.ownerTeam = '',
    List<String> linkedDomainIds = const <String>[],
    List<String> linkedBoundedContextIds = const <String>[],
    List<String> linkedSystemCapabilityIds = const <String>[],
    this.isActive = true,
  }) : linkedDomainIds = _normalizeStringList(linkedDomainIds),
       linkedBoundedContextIds = _normalizeStringList(linkedBoundedContextIds),
       linkedSystemCapabilityIds = _normalizeStringList(
         linkedSystemCapabilityIds,
       );

  /// Identifiant technique unique.
  final String id;

  /// Code canonique en kebab-case.
  final String code;

  /// Nom métier de la capability (ex. `Gestion des Commandes`, `Facturation`).
  final String name;

  /// Description du savoir-faire métier stable.
  final String description;

  /// Identifiant optionnel de la capability L1 parente (`null` = L1).
  final String? parentCapabilityId;

  /// Classification stratégique DDD (`Core`, `Supporting`, `Generic`).
  final CapabilityStrategicType strategicType;

  /// Niveau de maturité (`Cible`, `Existante`, `En évolution`, `À décommissionner`).
  final CapabilityMaturity maturity;

  /// Équipe / direction métier propriétaire.
  final String ownerTeam;

  /// Domaines applicatifs (`FunctionalDomain.id`) associés.
  final List<String> linkedDomainIds;

  /// Bounded Contexts (`BoundedContext.id`) réalisant cette capability.
  final List<String> linkedBoundedContextIds;

  /// Identifiants optionnels de [SystemCapability] d'applicatifs rattachées.
  final List<String> linkedSystemCapabilityIds;

  /// Indique si la capability est active.
  final bool isActive;

  /// Vrai lorsqu'il s'agit d'une capability racine (niveau L1).
  bool get isRoot =>
      parentCapabilityId == null || parentCapabilityId!.trim().isEmpty;

  /// Vérifie les invariants locaux de la capability.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de capability d’entreprise requis.');
    }
    _validateKebabCode(code, 'EnterpriseCapability.code');
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom d’une capability d’entreprise doit contenir 2 à 255 caractères.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description de capability d’entreprise dépasse 2000 caractères.',
      );
    }
    if (parentCapabilityId != null && parentCapabilityId!.trim() == id.trim()) {
      throw const FormatException(
        'Une capability ne peut pas être sa propre parente.',
      );
    }
  }

  /// Vérifie l'absence de cycle dans la hiérarchie parent/enfant.
  static void validateNoCycles(List<EnterpriseCapability> capabilities) {
    final byId = <String, EnterpriseCapability>{
      for (final cap in capabilities) cap.id: cap,
    };
    for (final cap in capabilities) {
      final visited = <String>{cap.id};
      var cursor = cap.parentCapabilityId;
      while (cursor != null && cursor.isNotEmpty) {
        if (!visited.add(cursor)) {
          throw FormatException(
            'Cycle détecté dans la hiérarchie Capability Map autour de ${cap.code}.',
          );
        }
        final parent = byId[cursor];
        if (parent == null) {
          throw FormatException(
            'Capability parente introuvable pour ${cap.code} : $cursor',
          );
        }
        cursor = parent.parentCapabilityId;
      }
    }
  }

  /// Copie modifiée.
  EnterpriseCapability copyWith({
    String? id,
    String? code,
    String? name,
    String? description,
    String? parentCapabilityId,
    bool clearParentCapabilityId = false,
    CapabilityStrategicType? strategicType,
    CapabilityMaturity? maturity,
    String? ownerTeam,
    List<String>? linkedDomainIds,
    List<String>? linkedBoundedContextIds,
    List<String>? linkedSystemCapabilityIds,
    bool? isActive,
  }) => EnterpriseCapability(
    id: id ?? this.id,
    code: code ?? this.code,
    name: name ?? this.name,
    description: description ?? this.description,
    parentCapabilityId: clearParentCapabilityId
        ? null
        : (parentCapabilityId ?? this.parentCapabilityId),
    strategicType: strategicType ?? this.strategicType,
    maturity: maturity ?? this.maturity,
    ownerTeam: ownerTeam ?? this.ownerTeam,
    linkedDomainIds: linkedDomainIds ?? this.linkedDomainIds,
    linkedBoundedContextIds:
        linkedBoundedContextIds ?? this.linkedBoundedContextIds,
    linkedSystemCapabilityIds:
        linkedSystemCapabilityIds ?? this.linkedSystemCapabilityIds,
    isActive: isActive ?? this.isActive,
  );

  /// Sérialise la capability d'entreprise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'code': code,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    if (parentCapabilityId != null && parentCapabilityId!.trim().isNotEmpty)
      'parentCapabilityId': parentCapabilityId!.trim(),
    'strategicType': strategicType.name,
    'maturity': maturity.name,
    if (ownerTeam.trim().isNotEmpty) 'ownerTeam': ownerTeam.trim(),
    if (linkedDomainIds.isNotEmpty) 'linkedDomainIds': linkedDomainIds,
    if (linkedBoundedContextIds.isNotEmpty)
      'linkedBoundedContextIds': linkedBoundedContextIds,
    if (linkedSystemCapabilityIds.isNotEmpty)
      'linkedSystemCapabilityIds': linkedSystemCapabilityIds,
    'isActive': isActive,
  };

  /// Désérialise et valide une capability d'entreprise.
  factory EnterpriseCapability.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Capability d’entreprise invalide.');
    }
    final rawParent = (raw['parentCapabilityId'] as String?)?.trim();
    final item = EnterpriseCapability(
      id: (raw['id'] as String? ?? '').trim(),
      code: (raw['code'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      parentCapabilityId: (rawParent == null || rawParent.isEmpty)
          ? null
          : rawParent,
      strategicType: CapabilityStrategicType.fromJson(
        raw['strategicType'],
        defaultValue: CapabilityStrategicType.core,
      ),
      maturity: CapabilityMaturity.fromJson(raw['maturity']),
      ownerTeam: (raw['ownerTeam'] as String? ?? '').trim(),
      linkedDomainIds: _readStringList(raw['linkedDomainIds']),
      linkedBoundedContextIds: _readStringList(raw['linkedBoundedContextIds']),
      linkedSystemCapabilityIds: _readStringList(
        raw['linkedSystemCapabilityIds'],
      ),
      isActive: raw['isActive'] as bool? ?? true,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EnterpriseCapability &&
          other.id == id &&
          other.code == code &&
          other.name == name &&
          other.description == description &&
          other.parentCapabilityId == parentCapabilityId &&
          other.strategicType == strategicType &&
          other.maturity == maturity &&
          other.ownerTeam == ownerTeam &&
          listEquals(other.linkedDomainIds, linkedDomainIds) &&
          listEquals(other.linkedBoundedContextIds, linkedBoundedContextIds) &&
          listEquals(other.linkedSystemCapabilityIds, linkedSystemCapabilityIds) &&
          other.isActive == isActive;

  @override
  int get hashCode => Object.hash(
    id,
    code,
    name,
    description,
    parentCapabilityId,
    strategicType,
    maturity,
    ownerTeam,
    Object.hashAll(linkedDomainIds),
    Object.hashAll(linkedBoundedContextIds),
    Object.hashAll(linkedSystemCapabilityIds),
    isActive,
  );
}
