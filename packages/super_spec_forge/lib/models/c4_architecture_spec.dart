/// Modèles immuables du Modèle C4 (Niveau 1 System Context, Niveau 2
/// Container Diagram & Niveau 3 Component Diagram) intégrés au catalogue de
/// domaines ([C4ArchitectureSpec], [C4Actor], [C4ContainerNode],
/// [C4ComponentNode], [C4Relation], [C4ContainerKind], [C4ComponentKind]).
library;

import 'package:flutter/foundation.dart';

/// Catégorie technique d'un composant C4 (Niveau 3 Component Diagram).
enum C4ComponentKind {
  /// Contrôleur REST/GraphQL/gRPC ou listener d'événements.
  controller('Contrôleur / Endpoint', 'API'),

  /// Service applicatif ou handler de Use Case CQRS.
  useCaseHandler('Use Case / Service', 'UseCase'),

  /// Agrégat, entité ou service de la couche Domain.
  domainAggregate('Agrégat / Domaine', 'Domaine'),

  /// Port sortant ou Repository de persistance.
  repositoryPort('Port / Repository', 'Repo'),

  /// Adaptateur technique ou Anti-Corruption Layer.
  aclAdapter('Adaptateur / ACL', 'Adapter'),

  /// Écran ou composant d'interface utilisateur.
  uiComponent('Composant UI / Écran', 'UI'),

  /// Module ou composant interne générique.
  module('Module / Composant', 'Module');

  /// Construit une catégorie de composant C4.
  const C4ComponentKind(this.label, this.shortLabel);

  /// Libellé complet.
  final String label;

  /// Libellé court pour badges.
  final String shortLabel;

  /// Désérialise une catégorie de composant C4 (`module` par défaut).
  static C4ComponentKind fromJson(Object? raw) {
    if (raw == null) return C4ComponentKind.module;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return C4ComponentKind.module;
      for (final value in values) {
        if (trimmed == value.name) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s\-/]+'), '_');
      switch (norm) {
        case 'controller':
        case 'api':
        case 'endpoint':
          return C4ComponentKind.controller;
        case 'usecase':
        case 'use_case':
        case 'usecasehandler':
        case 'use_case_handler':
        case 'handler':
        case 'service':
          return C4ComponentKind.useCaseHandler;
        case 'domain':
        case 'aggregate':
        case 'domainaggregate':
        case 'domain_aggregate':
          return C4ComponentKind.domainAggregate;
        case 'repo':
        case 'repository':
        case 'port':
        case 'repositoryport':
        case 'repository_port':
          return C4ComponentKind.repositoryPort;
        case 'adapter':
        case 'acl':
        case 'acladapter':
        case 'acl_adapter':
          return C4ComponentKind.aclAdapter;
        case 'ui':
        case 'uicomponent':
        case 'ui_component':
        case 'screen':
          return C4ComponentKind.uiComponent;
        case 'module':
        case 'component':
          return C4ComponentKind.module;
      }
    }
    throw FormatException('Type de composant C4 inconnu : $raw');
  }
}

/// Catégorie technique d'un conteneur C4 (Niveau 2 Container Diagram).
enum C4ContainerKind {
  /// Application Web SPA / SSR.
  webApp('Application Web', 'Web'),

  /// Application mobile iOS / Android.
  mobileApp('Application Mobile', 'Mobile'),

  /// Backend For Frontend.
  bff('BFF', 'BFF'),

  /// Microservice ou API backend.
  apiService('Service / API', 'Service'),

  /// Worker asynchrone, job ou consommateur d'événements.
  worker('Worker / Consumer', 'Worker'),

  /// Base de données relationnelle ou NoSQL.
  database('Base de données', 'DB'),

  /// Bus d'événements ou broker de messages (Kafka, RabbitMQ, NATS…).
  messageBroker('Message Broker', 'Broker'),

  /// Cache distribué ou store en mémoire (Redis, Memcached…).
  cache('Cache', 'Cache'),

  /// Système externe tiers hors organisation.
  externalSystem('Système Externe', 'Externe');

  /// Construit une catégorie de conteneur C4.
  const C4ContainerKind(this.label, this.shortLabel);

  /// Libellé complet affiché dans les formulaires.
  final String label;

  /// Libellé court affiché sur les cartes C4.
  final String shortLabel;

  /// Vrai si le conteneur représente un stockage de données (cylindre C4).
  bool get isDataStore =>
      this == C4ContainerKind.database || this == C4ContainerKind.cache;

  /// Vrai si le conteneur représente une infrastructure de messaging.
  bool get isMessaging => this == C4ContainerKind.messageBroker;

  /// Vrai si le conteneur est externe au SI.
  bool get isExternal => this == C4ContainerKind.externalSystem;

  /// Désérialise une catégorie de conteneur C4 (`apiService` par défaut).
  static C4ContainerKind fromJson(Object? raw) {
    if (raw == null) return C4ContainerKind.apiService;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return C4ContainerKind.apiService;
      for (final value in values) {
        if (trimmed == value.name) return value;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s\-/]+'), '_');
      switch (norm) {
        case 'web':
        case 'webapp':
        case 'web_app':
        case 'front_web':
        case 'spa':
          return C4ContainerKind.webApp;
        case 'mobile':
        case 'mobileapp':
        case 'mobile_app':
          return C4ContainerKind.mobileApp;
        case 'bff':
          return C4ContainerKind.bff;
        case 'service':
        case 'api':
        case 'apiservice':
        case 'api_service':
        case 'microservice':
        case 'monolith':
          return C4ContainerKind.apiService;
        case 'worker':
        case 'consumer':
        case 'job':
          return C4ContainerKind.worker;
        case 'db':
        case 'database':
        case 'bdd':
        case 'storage':
          return C4ContainerKind.database;
        case 'broker':
        case 'queue':
        case 'kafka':
        case 'rabbitmq':
        case 'messagebroker':
        case 'message_broker':
          return C4ContainerKind.messageBroker;
        case 'cache':
        case 'redis':
          return C4ContainerKind.cache;
        case 'external':
        case 'externalsystem':
        case 'external_system':
        case 'external_app':
          return C4ContainerKind.externalSystem;
      }
    }
    throw FormatException('Type de conteneur C4 inconnu : $raw');
  }
}

/// Acteur humain ou système utilisateur du Modèle C4 (`Person` / `Person_Ext`).
@immutable
class C4Actor {
  /// Crée un acteur C4.
  const C4Actor({
    required this.id,
    required this.name,
    this.description = '',
    this.isExternal = false,
    this.linkedPersonaName = '',
  });

  /// Identifiant technique unique.
  final String id;

  /// Nom de l'acteur (ex. `Client Final`, `Opérateur Back-office`).
  final String name;

  /// Rôle ou objectif principal de l'acteur.
  final String description;

  /// Indique si l'acteur est externe à l'entreprise (`Person_Ext`).
  final bool isExternal;

  /// Nom optionnel du persona Spec lié.
  final String linkedPersonaName;

  /// Vérifie les invariants de l'acteur.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant d’acteur C4 requis.');
    }
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom d’un acteur C4 doit contenir 2 à 255 caractères.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description d’un acteur C4 dépasse 2000 caractères.',
      );
    }
  }

  /// Copie modifiée.
  C4Actor copyWith({
    String? id,
    String? name,
    String? description,
    bool? isExternal,
    String? linkedPersonaName,
  }) => C4Actor(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    isExternal: isExternal ?? this.isExternal,
    linkedPersonaName: linkedPersonaName ?? this.linkedPersonaName,
  );

  /// Sérialise l'acteur en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    if (isExternal) 'isExternal': true,
    if (linkedPersonaName.trim().isNotEmpty)
      'linkedPersonaName': linkedPersonaName.trim(),
  };

  /// Désérialise et valide un acteur C4.
  factory C4Actor.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Acteur C4 invalide.');
    }
    final item = C4Actor(
      id: (raw['id'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      description: raw['description'] as String? ?? '',
      isExternal: raw['isExternal'] as bool? ?? false,
      linkedPersonaName: (raw['linkedPersonaName'] as String? ?? '').trim(),
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is C4Actor &&
          other.id == id &&
          other.name == name &&
          other.description == description &&
          other.isExternal == isExternal &&
          other.linkedPersonaName == linkedPersonaName;

  @override
  int get hashCode =>
      Object.hash(id, name, description, isExternal, linkedPersonaName);
}

/// Conteneur applicatif ou d'infrastructure du Modèle C4 (Niveau 2 Container).
@immutable
class C4ContainerNode {
  /// Crée un conteneur C4.
  const C4ContainerNode({
    required this.id,
    required this.name,
    this.technology = '',
    this.kind = C4ContainerKind.apiService,
    this.description = '',
    this.boundedContextId,
    this.linkedMicroserviceId,
  });

  /// Identifiant technique unique.
  final String id;

  /// Nom du conteneur (ex. `Orders API`, `Orders DB`, `Kafka Cluster`).
  final String name;

  /// Stack ou technologie principale (ex. `Java / Spring Boot`, `PostgreSQL 16`, `Flutter Web`).
  final String technology;

  /// Catégorie C4 du conteneur.
  final C4ContainerKind kind;

  /// Responsabilité technique/fonctionnelle.
  final String description;

  /// Identifiant optionnel du [BoundedContext] contenant ce conteneur.
  final String? boundedContextId;

  /// Identifiant optionnel du [Microservice] synchronisé.
  final String? linkedMicroserviceId;

  /// Vérifie les invariants du conteneur.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de conteneur C4 requis.');
    }
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom d’un conteneur C4 doit contenir 2 à 255 caractères.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description d’un conteneur C4 dépasse 2000 caractères.',
      );
    }
  }

  /// Copie modifiée.
  C4ContainerNode copyWith({
    String? id,
    String? name,
    String? technology,
    C4ContainerKind? kind,
    String? description,
    String? boundedContextId,
    bool clearBoundedContextId = false,
    String? linkedMicroserviceId,
    bool clearLinkedMicroserviceId = false,
  }) => C4ContainerNode(
    id: id ?? this.id,
    name: name ?? this.name,
    technology: technology ?? this.technology,
    kind: kind ?? this.kind,
    description: description ?? this.description,
    boundedContextId: clearBoundedContextId
        ? null
        : (boundedContextId ?? this.boundedContextId),
    linkedMicroserviceId: clearLinkedMicroserviceId
        ? null
        : (linkedMicroserviceId ?? this.linkedMicroserviceId),
  );

  /// Sérialise le conteneur en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (technology.trim().isNotEmpty) 'technology': technology.trim(),
    'kind': kind.name,
    if (description.isNotEmpty) 'description': description,
    if (boundedContextId != null && boundedContextId!.trim().isNotEmpty)
      'boundedContextId': boundedContextId!.trim(),
    if (linkedMicroserviceId != null && linkedMicroserviceId!.trim().isNotEmpty)
      'linkedMicroserviceId': linkedMicroserviceId!.trim(),
  };

  /// Désérialise et valide un conteneur C4.
  factory C4ContainerNode.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Conteneur C4 invalide.');
    }
    String? nonEmpty(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    final item = C4ContainerNode(
      id: (raw['id'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      technology: (raw['technology'] as String? ?? '').trim(),
      kind: C4ContainerKind.fromJson(raw['kind']),
      description: raw['description'] as String? ?? '',
      boundedContextId: nonEmpty(raw['boundedContextId']),
      linkedMicroserviceId: nonEmpty(raw['linkedMicroserviceId']),
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is C4ContainerNode &&
          other.id == id &&
          other.name == name &&
          other.technology == technology &&
          other.kind == kind &&
          other.description == description &&
          other.boundedContextId == boundedContextId &&
          other.linkedMicroserviceId == linkedMicroserviceId;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    technology,
    kind,
    description,
    boundedContextId,
    linkedMicroserviceId,
  );
}

/// Flux orienté entre deux nœuds du Modèle C4 (`sourceId` → `targetId`),
/// où chaque extrémité référence un `C4Actor.id`, un `C4ContainerNode.id` ou un `BoundedContext.id`.
@immutable
class C4Relation {
  /// Crée un flux C4.
  const C4Relation({
    required this.id,
    required this.sourceId,
    required this.targetId,
    required this.label,
    this.technology = '',
    this.isAsync = false,
  });

  /// Identifiant unique du flux.
  final String id;

  /// Identifiant du nœud émetteur (acteur, conteneur ou Bounded Context).
  final String sourceId;

  /// Identifiant du nœud récepteur (conteneur ou Bounded Context).
  final String targetId;

  /// Verbe d'action décrivant l'interaction (ex. `Soumet une commande`, `Lit/Écrit`).
  final String label;

  /// Protocole ou transport (ex. `HTTPS / JSON`, `Kafka`, `SQL / TCP`).
  final String technology;

  /// Indique si l'interaction est asynchrone (flèche pointillée).
  final bool isAsync;

  /// Vérifie les invariants du flux C4.
  void validate() {
    if (id.trim().isEmpty ||
        sourceId.trim().isEmpty ||
        targetId.trim().isEmpty) {
      throw const FormatException(
        'Identifiants de relation C4, source et cible requis.',
      );
    }
    if (sourceId.trim() == targetId.trim()) {
      throw const FormatException(
        'Une relation C4 ne peut pas relier un élément à lui-même.',
      );
    }
    if (label.trim().isEmpty || label.length > 255) {
      throw const FormatException(
        'Le libellé d’une relation C4 est requis (max 255 caractères).',
      );
    }
  }

  /// Copie modifiée.
  C4Relation copyWith({
    String? id,
    String? sourceId,
    String? targetId,
    String? label,
    String? technology,
    bool? isAsync,
  }) => C4Relation(
    id: id ?? this.id,
    sourceId: sourceId ?? this.sourceId,
    targetId: targetId ?? this.targetId,
    label: label ?? this.label,
    technology: technology ?? this.technology,
    isAsync: isAsync ?? this.isAsync,
  );

  /// Sérialise le flux C4 en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'sourceId': sourceId,
    'targetId': targetId,
    'label': label,
    if (technology.trim().isNotEmpty) 'technology': technology.trim(),
    if (isAsync) 'isAsync': true,
  };

  /// Désérialise et valide un flux C4.
  factory C4Relation.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Relation C4 invalide.');
    }
    final item = C4Relation(
      id: (raw['id'] as String? ?? '').trim(),
      sourceId: (raw['sourceId'] as String? ?? '').trim(),
      targetId: (raw['targetId'] as String? ?? '').trim(),
      label: (raw['label'] as String? ?? '').trim(),
      technology: (raw['technology'] as String? ?? '').trim(),
      isAsync: raw['isAsync'] as bool? ?? false,
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is C4Relation &&
          other.id == id &&
          other.sourceId == sourceId &&
          other.targetId == targetId &&
          other.label == label &&
          other.technology == technology &&
          other.isAsync == isAsync;

  @override
  int get hashCode =>
      Object.hash(id, sourceId, targetId, label, technology, isAsync);
}

/// Composant applicatif interne d'un [C4ContainerNode] (Modèle C4 Niveau 3).
@immutable
class C4ComponentNode {
  /// Crée un composant C4 L3.
  C4ComponentNode({
    required this.id,
    required this.containerId,
    required this.name,
    this.technology = '',
    this.kind = C4ComponentKind.module,
    this.description = '',
    this.linkedContractId,
    this.linkedUseCaseId,
    List<String> responsibilities = const <String>[],
  }) : responsibilities = List<String>.unmodifiable([
         for (final r in responsibilities)
           if (r.trim().isNotEmpty) r.trim(),
       ]);

  /// Identifiant technique unique.
  final String id;

  /// Identifiant du [C4ContainerNode] parent contenant ce composant.
  final String containerId;

  /// Nom du composant (ex. `OrderController`, `OrderAggregate`).
  final String name;

  /// Technologie ou pattern d'implémentation (ex. `NestJS Controller`, `Hexagonal Aggregate`).
  final String technology;

  /// Catégorie C4 L3 du composant.
  final C4ComponentKind kind;

  /// Responsabilité fonctionnelle ou technique.
  final String description;

  /// Identifiant optionnel d'un contrat / modèle (`DomainContracts`) lié.
  final String? linkedContractId;

  /// Identifiant optionnel d'un Use Case (`ApplicationUseCaseSpec`) lié.
  final String? linkedUseCaseId;

  /// Liste concise des responsabilités ou méthodes clés du composant.
  final List<String> responsibilities;

  /// Vérifie les invariants du composant C4 L3.
  void validate() {
    if (id.trim().isEmpty || containerId.trim().isEmpty) {
      throw const FormatException(
        'Identifiants de composant C4 et de conteneur parent requis.',
      );
    }
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException(
        'Le nom d’un composant C4 doit contenir 2 à 255 caractères.',
      );
    }
    if (description.length > 2000) {
      throw const FormatException(
        'La description d’un composant C4 dépasse 2000 caractères.',
      );
    }
  }

  /// Copie modifiée.
  C4ComponentNode copyWith({
    String? id,
    String? containerId,
    String? name,
    String? technology,
    C4ComponentKind? kind,
    String? description,
    String? linkedContractId,
    bool clearLinkedContractId = false,
    String? linkedUseCaseId,
    bool clearLinkedUseCaseId = false,
    List<String>? responsibilities,
  }) => C4ComponentNode(
    id: id ?? this.id,
    containerId: containerId ?? this.containerId,
    name: name ?? this.name,
    technology: technology ?? this.technology,
    kind: kind ?? this.kind,
    description: description ?? this.description,
    linkedContractId: clearLinkedContractId
        ? null
        : (linkedContractId ?? this.linkedContractId),
    linkedUseCaseId: clearLinkedUseCaseId
        ? null
        : (linkedUseCaseId ?? this.linkedUseCaseId),
    responsibilities: responsibilities ?? this.responsibilities,
  );

  /// Sérialise le composant C4 L3 en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'containerId': containerId,
    'name': name,
    if (technology.trim().isNotEmpty) 'technology': technology.trim(),
    'kind': kind.name,
    if (description.isNotEmpty) 'description': description,
    if (linkedContractId != null && linkedContractId!.trim().isNotEmpty)
      'linkedContractId': linkedContractId!.trim(),
    if (linkedUseCaseId != null && linkedUseCaseId!.trim().isNotEmpty)
      'linkedUseCaseId': linkedUseCaseId!.trim(),
    if (responsibilities.isNotEmpty) 'responsibilities': responsibilities,
  };

  /// Désérialise et valide un composant C4 L3.
  factory C4ComponentNode.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Composant C4 invalide.');
    }
    String? nonEmpty(Object? v) {
      if (v is! String) return null;
      final t = v.trim();
      return t.isEmpty ? null : t;
    }

    final rawResp = raw['responsibilities'];
    final item = C4ComponentNode(
      id: (raw['id'] as String? ?? '').trim(),
      containerId: (raw['containerId'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      technology: (raw['technology'] as String? ?? '').trim(),
      kind: C4ComponentKind.fromJson(raw['kind']),
      description: raw['description'] as String? ?? '',
      linkedContractId: nonEmpty(raw['linkedContractId']),
      linkedUseCaseId: nonEmpty(raw['linkedUseCaseId']),
      responsibilities: rawResp is List
          ? [
              for (final r in rawResp)
                if (r is String && r.trim().isNotEmpty) r.trim(),
            ]
          : const <String>[],
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is C4ComponentNode &&
          other.id == id &&
          other.containerId == containerId &&
          other.name == name &&
          other.technology == technology &&
          other.kind == kind &&
          other.description == description &&
          other.linkedContractId == linkedContractId &&
          other.linkedUseCaseId == linkedUseCaseId &&
          listEquals(other.responsibilities, responsibilities);

  @override
  int get hashCode => Object.hash(
    id,
    containerId,
    name,
    technology,
    kind,
    description,
    linkedContractId,
    linkedUseCaseId,
    Object.hashAll(responsibilities),
  );
}

/// Spécification C4 complète du workspace (acteurs, conteneurs, composants L3 et flux C4).
@immutable
class C4ArchitectureSpec {
  /// Crée une spécification C4 immuable.
  C4ArchitectureSpec({
    this.systemTitle = '',
    List<C4Actor> actors = const <C4Actor>[],
    List<C4ContainerNode> containers = const <C4ContainerNode>[],
    List<C4ComponentNode> components = const <C4ComponentNode>[],
    List<C4Relation> relations = const <C4Relation>[],
  }) : actors = List<C4Actor>.unmodifiable(actors),
       containers = List<C4ContainerNode>.unmodifiable(containers),
       components = List<C4ComponentNode>.unmodifiable(components),
       relations = List<C4Relation>.unmodifiable(relations);

  /// Spécification C4 vide.
  static final C4ArchitectureSpec empty = C4ArchitectureSpec();

  /// Titre global du système représenté dans les diagrammes C4.
  final String systemTitle;

  /// Acteurs humains ou externes (`Person` / `Person_Ext`).
  final List<C4Actor> actors;

  /// Conteneurs applicatifs et d'infrastructure (Fronts, BFF, Services, DB, Broker…).
  final List<C4ContainerNode> containers;

  /// Composants internes de niveau L3 rattachés à un [C4ContainerNode].
  final List<C4ComponentNode> components;

  /// Flux orientés entre acteurs, conteneurs, composants et Bounded Contexts.
  final List<C4Relation> relations;

  /// Vrai lorsqu'aucun élément C4 n'est défini.
  bool get isEmpty =>
      systemTitle.trim().isEmpty &&
      actors.isEmpty &&
      containers.isEmpty &&
      components.isEmpty &&
      relations.isEmpty;

  /// Retourne une copie nettoyée des références vers un microservice supprimé.
  C4ArchitectureSpec withoutMicroserviceReference(String removedServiceId) {
    final affected = containers.any(
      (c) => c.linkedMicroserviceId == removedServiceId,
    );
    if (!affected) return this;
    return copyWith(
      containers: [
        for (final c in containers)
          c.linkedMicroserviceId == removedServiceId
              ? c.copyWith(clearLinkedMicroserviceId: true)
              : c,
      ],
    );
  }

  /// Retourne une copie nettoyée des références vers un conteneur C4 supprimé.
  C4ArchitectureSpec withoutContainerReference(String removedContainerId) {
    final removedComponentIds = <String>{
      for (final comp in components)
        if (comp.containerId == removedContainerId) comp.id,
    };
    return copyWith(
      containers: containers
          .where((c) => c.id != removedContainerId)
          .toList(),
      components: components
          .where((c) => c.containerId != removedContainerId)
          .toList(),
      relations: relations
          .where(
            (r) =>
                r.sourceId != removedContainerId &&
                r.targetId != removedContainerId &&
                !removedComponentIds.contains(r.sourceId) &&
                !removedComponentIds.contains(r.targetId),
          )
          .toList(),
    );
  }

  /// Retourne une copie nettoyée des références vers un Bounded Context supprimé.
  C4ArchitectureSpec withoutBoundedContextReference(String removedBcId) {
    final containerAffected = containers.any(
      (c) => c.boundedContextId == removedBcId,
    );
    final relationAffected = relations.any(
      (r) => r.sourceId == removedBcId || r.targetId == removedBcId,
    );
    if (!containerAffected && !relationAffected) return this;
    return copyWith(
      containers: containerAffected
          ? [
              for (final c in containers)
                c.boundedContextId == removedBcId
                    ? c.copyWith(clearBoundedContextId: true)
                    : c,
            ]
          : containers,
      relations: relationAffected
          ? [
              for (final r in relations)
                if (r.sourceId != removedBcId && r.targetId != removedBcId) r,
            ]
          : relations,
    );
  }

  /// Vérifie les invariants internes de la spécification C4.
  void validate({Set<String> validBoundedContextIds = const <String>{}}) {
    final actorIds = <String>{};
    for (final actor in actors) {
      actor.validate();
      if (!actorIds.add(actor.id)) {
        throw FormatException('Identifiant d’acteur C4 dupliqué : ${actor.id}');
      }
    }
    final containerIds = <String>{};
    for (final container in containers) {
      container.validate();
      if (!containerIds.add(container.id)) {
        throw FormatException(
          'Identifiant de conteneur C4 dupliqué : ${container.id}',
        );
      }
      if (actorIds.contains(container.id)) {
        throw FormatException(
          'Collision d’identifiant C4 entre acteur et conteneur : ${container.id}',
        );
      }
      if (container.boundedContextId != null &&
          validBoundedContextIds.isNotEmpty &&
          !validBoundedContextIds.contains(container.boundedContextId)) {
        throw FormatException(
          'Bounded Context introuvable pour le conteneur C4 ${container.name} : ${container.boundedContextId}',
        );
      }
    }
    final componentIds = <String>{};
    for (final component in components) {
      component.validate();
      if (!componentIds.add(component.id)) {
        throw FormatException(
          'Identifiant de composant C4 dupliqué : ${component.id}',
        );
      }
      if (actorIds.contains(component.id) ||
          containerIds.contains(component.id)) {
        throw FormatException(
          'Collision d’identifiant C4 sur le composant : ${component.id}',
        );
      }
      if (!containerIds.contains(component.containerId)) {
        throw FormatException(
          'Conteneur C4 introuvable pour le composant ${component.name} : ${component.containerId}',
        );
      }
    }
    final validNodeIds = <String>{
      ...actorIds,
      ...containerIds,
      ...componentIds,
      ...validBoundedContextIds,
    };
    final relIds = <String>{};
    for (final rel in relations) {
      rel.validate();
      if (!relIds.add(rel.id)) {
        throw FormatException('Identifiant de relation C4 dupliqué : ${rel.id}');
      }
      if (!validNodeIds.contains(rel.sourceId)) {
        throw FormatException(
          'Nœud source introuvable pour la relation C4 ${rel.id} : ${rel.sourceId}',
        );
      }
      if (!validNodeIds.contains(rel.targetId)) {
        throw FormatException(
          'Nœud cible introuvable pour la relation C4 ${rel.id} : ${rel.targetId}',
        );
      }
    }
  }

  /// Copie modifiée.
  C4ArchitectureSpec copyWith({
    String? systemTitle,
    List<C4Actor>? actors,
    List<C4ContainerNode>? containers,
    List<C4ComponentNode>? components,
    List<C4Relation>? relations,
  }) => C4ArchitectureSpec(
    systemTitle: systemTitle ?? this.systemTitle,
    actors: actors ?? this.actors,
    containers: containers ?? this.containers,
    components: components ?? this.components,
    relations: relations ?? this.relations,
  );

  /// Sérialise la spécification C4 en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (systemTitle.trim().isNotEmpty) 'systemTitle': systemTitle.trim(),
    if (actors.isNotEmpty) 'actors': [for (final a in actors) a.toJson()],
    if (containers.isNotEmpty)
      'containers': [for (final c in containers) c.toJson()],
    if (components.isNotEmpty)
      'components': [for (final c in components) c.toJson()],
    if (relations.isNotEmpty)
      'relations': [for (final r in relations) r.toJson()],
  };

  /// Désérialise une spécification C4.
  factory C4ArchitectureSpec.fromJson(Object? raw) {
    if (raw == null) return C4ArchitectureSpec.empty;
    if (raw is! Map) {
      throw const FormatException('Spécification C4 invalide.');
    }
    final rawActors = raw['actors'];
    final rawContainers = raw['containers'];
    final rawComponents = raw['components'];
    final rawRelations = raw['relations'];
    return C4ArchitectureSpec(
      systemTitle: (raw['systemTitle'] as String? ?? '').trim(),
      actors: rawActors is List
          ? [for (final a in rawActors) C4Actor.fromJson(a)]
          : const <C4Actor>[],
      containers: rawContainers is List
          ? [for (final c in rawContainers) C4ContainerNode.fromJson(c)]
          : const <C4ContainerNode>[],
      components: rawComponents is List
          ? [for (final c in rawComponents) C4ComponentNode.fromJson(c)]
          : const <C4ComponentNode>[],
      relations: rawRelations is List
          ? [for (final r in rawRelations) C4Relation.fromJson(r)]
          : const <C4Relation>[],
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is C4ArchitectureSpec &&
          other.systemTitle == systemTitle &&
          listEquals(other.actors, actors) &&
          listEquals(other.containers, containers) &&
          listEquals(other.components, components) &&
          listEquals(other.relations, relations);

  @override
  int get hashCode => Object.hash(
    systemTitle,
    Object.hashAll(actors),
    Object.hashAll(containers),
    Object.hashAll(components),
    Object.hashAll(relations),
  );
}
