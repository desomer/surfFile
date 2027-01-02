/// Modèles immuables du catalogue de domaines, environnements, microservices,
/// configurations et événements d'audit ([DomainCatalog]).
library;

import 'package:flutter/foundation.dart';

import 'architecture_plan_graph.dart';
import 'build_tech_stack_profile.dart';
import 'business_rule_spec.dart';
import 'c4_architecture_spec.dart';
import 'context_map_spec.dart';
import 'context_map_view_profile.dart';
import 'domain_contracts.dart';
import 'domain_inbound_endpoints.dart';
import 'domain_iteration_snapshot.dart';
import 'domain_outbound_mappings.dart';
import 'front_nocode_bridge_config.dart';
import 'frontend_design_spec.dart';
import 'reverse_spec_moderation.dart';
import 'spec_stage_chat.dart';
import 'system_capability.dart';
import 'usecase_orchestration_spec.dart';
import 'value_object_spec.dart';

/// Famille d'urbanisme regroupant les catégories de [DomainSystemKind] pour
/// les filtres rapides et la matrice Capabilities × Applicatifs.
enum DomainSystemFamily {
  /// Canaux et interfaces utilisateurs (Front Web, App Mobile, BFF).
  channels('Canaux / Fronts', 'Canaux'),

  /// Applicatifs serveur internes (Services, Monolithes, Batchs / Workers / CLI).
  backend('Applicatifs Backend', 'Backend'),

  /// Briques techniques, données et infrastructure (Bases de données, Brokers, Outils OSS).
  dataAndInfra('Données & Infra', 'Données & Infra'),

  /// Systèmes et APIs externes / tiers hors organisation.
  external('Externes / Tiers', 'Externes');

  /// Construit une famille d'urbanisme.
  const DomainSystemFamily(this.label, this.shortLabel);

  /// Libellé complet affiché dans les menus et infobulles.
  final String label;

  /// Libellé compact affiché dans les filtres rapides et badges.
  final String shortLabel;

  /// Ensemble des catégories [DomainSystemKind] appartenant à cette famille.
  Set<DomainSystemKind> get kinds => <DomainSystemKind>{
    for (final kind in DomainSystemKind.values)
      if (kind.family == this) kind,
  };
}

/// Catégorie d'urbanisme d'un système ou service rattaché à un domaine.
enum DomainSystemKind {
  /// Application Front Web (SPA, portail client, back-office web).
  webFront('Front Web', 'Front Web', 'Fronts Web'),

  /// Application mobile native ou hybride (iOS / Android).
  mobileApp('App Mobile', 'App Mobile', 'Apps Mobiles'),

  /// Backend For Frontend dédié à un canal client.
  bff('BFF (Backend For Frontend)', 'BFF', 'BFF'),

  /// Service métier autonome ou microservice (valeur par défaut rétrocompatible).
  microservice('(Micro)Service', 'Service', '(Micro)Services'),

  /// Application monolithique ou cœur applicatif unifié.
  monolith('Application monolithique', 'Monolithe', 'Applications monolithiques'),

  /// Traitement batch, worker asynchrone, consumer ou outil CLI interne.
  worker('Batch / Worker / CLI', 'Worker / CLI', 'Batchs / Workers / CLI'),

  /// Base de données, moteur de recherche, cache ou stockage objet.
  dataStore(
    'Base de données / Stockage',
    'Base / Stockage',
    'Bases de données & Stockage',
  ),

  /// Broker de messages, bus d'événements, file ou API Gateway.
  messaging(
    'Broker / Bus / Gateway',
    'Broker / Bus',
    'Brokers / Bus & Gateways',
  ),

  /// Application ou API externe / tierce (Stripe, SendGrid, SAP, etc.).
  externalApp('Application externe', 'App externe', 'Applications externes'),

  /// Outil open-source auto-hébergé ou déployé (Keycloak, Camunda, Grafana…).
  openSourceTool('Tools openSource', 'Tools openSource', 'Tools openSource');

  /// Construit une catégorie d'urbanisme.
  const DomainSystemKind(this.label, this.shortLabel, this.pluralLabel);

  /// Libellé complet affiché dans les formulaires et en-têtes.
  final String label;

  /// Libellé compact affiché dans les badges et filtres.
  final String shortLabel;

  /// Libellé pluriel utilisé dans les regroupements.
  final String pluralLabel;

  /// Famille d'urbanisme à laquelle appartient cette catégorie.
  DomainSystemFamily get family => switch (this) {
    DomainSystemKind.webFront ||
    DomainSystemKind.mobileApp ||
    DomainSystemKind.bff => DomainSystemFamily.channels,
    DomainSystemKind.microservice ||
    DomainSystemKind.monolith ||
    DomainSystemKind.worker => DomainSystemFamily.backend,
    DomainSystemKind.dataStore ||
    DomainSystemKind.messaging ||
    DomainSystemKind.openSourceTool => DomainSystemFamily.dataAndInfra,
    DomainSystemKind.externalApp => DomainSystemFamily.external,
  };

  /// Indique s'il s'agit d'une application/API externe au SI ou au domaine.
  bool get isExternal => this == DomainSystemKind.externalApp;

  /// Indique s'il s'agit d'un outil open-source déployé / auto-hébergé.
  bool get isOpenSourceTool => this == DomainSystemKind.openSourceTool;

  /// Indique s'il s'agit d'un traitement batch, worker ou CLI interne.
  bool get isWorker => this == DomainSystemKind.worker;

  /// Indique s'il s'agit d'une base de données, d'un cache ou d'un stockage.
  bool get isDataStore => this == DomainSystemKind.dataStore;

  /// Indique s'il s'agit d'un broker, bus d'événements ou gateway.
  bool get isMessaging => this == DomainSystemKind.messaging;

  /// Indique s'il s'agit d'une brique technique de données ou d'infrastructure
  /// (Base / Stockage, Broker / Bus, Tools openSource).
  bool get isInfrastructure => isDataStore || isMessaging || isOpenSourceTool;

  /// Indique s'il s'agit d'un outil, brique infra ou système tiers hors code
  /// interne (sans stack Build dédiée).
  bool get isOffTheShelf => isExternal || isInfrastructure;

  /// Indique s'il s'agit d'une application frontale (Web ou Mobile).
  bool get isFrontend =>
      this == DomainSystemKind.webFront || this == DomainSystemKind.mobileApp;

  /// Indique s'il s'agit d'un composant serveur interne (BFF, Service, Monolithe, Worker/CLI).
  bool get isBackend =>
      this == DomainSystemKind.bff ||
      this == DomainSystemKind.microservice ||
      this == DomainSystemKind.monolith ||
      this == DomainSystemKind.worker;

  /// Désérialise une catégorie de système (`microservice` par défaut si absente).
  static DomainSystemKind fromJson(Object? raw) {
    if (raw == null) return DomainSystemKind.microservice;
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return DomainSystemKind.microservice;
      for (final kind in values) {
        if (trimmed == kind.name) return kind;
      }
      final norm = trimmed.toLowerCase().replaceAll(RegExp(r'[\s\-/]+'), '_');
      switch (norm) {
        case 'externalapp':
        case 'external_app':
        case 'external':
        case 'external_system':
        case 'application_externe':
        case 'app_externe':
          return DomainSystemKind.externalApp;
        case 'opensourcetool':
        case 'open_source_tool':
        case 'open_source':
        case 'opensource':
        case 'tools_opensource':
        case 'tool_opensource':
        case 'tools_open_source':
        case 'tool_open_source':
        case 'oss':
        case 'oss_tool':
          return DomainSystemKind.openSourceTool;
        case 'webfront':
        case 'web_front':
        case 'front_web':
        case 'web':
        case 'spa':
          return DomainSystemKind.webFront;
        case 'mobileapp':
        case 'mobile_app':
        case 'app_mobile':
        case 'mobile':
          return DomainSystemKind.mobileApp;
        case 'bff':
        case 'backend_for_frontend':
          return DomainSystemKind.bff;
        case 'microservice':
        case 'micro_service':
        case 'service':
          return DomainSystemKind.microservice;
        case 'monolith':
        case 'monolithe':
        case 'monolithic':
        case 'application_monolithique':
        case 'app_monolithique':
          return DomainSystemKind.monolith;
        case 'worker':
        case 'batch':
        case 'cli':
        case 'job':
        case 'cron':
        case 'consumer':
        case 'batch_worker':
        case 'worker_cli':
        case 'batch_worker_cli':
        case 'async_worker':
          return DomainSystemKind.worker;
        case 'datastore':
        case 'data_store':
        case 'database':
        case 'db':
        case 'bdd':
        case 'storage':
        case 'cache':
        case 'base_de_donnees':
        case 'base_de_données':
        case 'base_stockage':
        case 'stockage':
          return DomainSystemKind.dataStore;
        case 'messaging':
        case 'message_broker':
        case 'messagebroker':
        case 'broker':
        case 'bus':
        case 'event_bus':
        case 'eventbus':
        case 'gateway':
        case 'api_gateway':
        case 'apigateway':
        case 'queue':
        case 'broker_bus':
        case 'broker_bus_gateway':
          return DomainSystemKind.messaging;
      }
    }
    throw FormatException('Catégorie de système inconnue : $raw');
  }
}

/// Statut du cycle de vie d'un environnement logique.
enum LogicalEnvironmentStatus {
  /// Environnement opérationnel.
  active,

  /// Environnement en fin de cycle de vie.
  deprecated,

  /// Environnement figé et archivé.
  archived;

  /// Libellé affiché.
  String get label => switch (this) {
    active => 'Actif',
    deprecated => 'Obsolète',
    archived => 'Archivé',
  };

  /// Désérialise un statut d'environnement.
  static LogicalEnvironmentStatus fromJson(Object? raw) {
    for (final status in values) {
      if (raw == status.name) return status;
    }
    throw FormatException('Statut d’environnement inconnu : $raw');
  }
}

/// Classification d'une entrée de configuration.
enum ConfigurationEntryType {
  /// Valeur persistée en clair.
  plainVariable,

  /// Valeur chiffrée avant persistance.
  secret;

  /// Désérialise une classification.
  static ConfigurationEntryType fromJson(Object? raw) {
    for (final type in values) {
      if (raw == type.name) return type;
    }
    throw FormatException('Type de configuration inconnu : $raw');
  }
}

/// Nature d'une opération consignée dans le journal d'audit.
enum DomainAuditAction {
  /// Création d'une entité.
  create,

  /// Modification d'une entité.
  update,

  /// Suppression d'une entité.
  delete,

  /// Clonage d'un environnement.
  clone;

  /// Désérialise un type d'action.
  static DomainAuditAction fromJson(Object? raw) {
    for (final action in values) {
      if (raw == action.name) return action;
    }
    throw FormatException('Action d’audit inconnue : $raw');
  }
}

final RegExp _domainCodePattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
final RegExp _configKeyPattern = RegExp(r'^[A-Z0-9]+(?:_[A-Z0-9]+)*$');

void _validateDomainCode(String code, String field) {
  if (code.length < 2 || code.length > 64 || !_domainCodePattern.hasMatch(code)) {
    throw FormatException(
      '$field doit être en kebab-case (2 à 64 caractères).',
    );
  }
}

/// Domaine fonctionnel autonome (Bounded Context).
@immutable
class FunctionalDomain {
  /// Crée un domaine fonctionnel.
  const FunctionalDomain({
    required this.id,
    required this.domainCode,
    required this.name,
    this.description = '',
    this.isActive = true,
    this.techStackId,
    this.promptsExportDirectory,
    this.contracts,
    this.inboundEndpoints,
    this.outboundMappings,
    this.useCaseOrchestration,
    this.frontendDesign,
    this.frontNoCodeBridge,
    this.systemsServicesChat = const <SpecChatMessage>[],
    this.valueObjects = const <ValueObjectSpec>[],
    this.valueObjectsChat = const <SpecChatMessage>[],
    this.iterationSnapshots = const <DomainIterationSnapshot>[],
    this.activeBaselineSnapshotId,
    this.acknowledgedSpecDriftSignature,
  });

  /// Identifiant technique.
  final String id;

  /// Identifiant canonique en kebab-case.
  final String domainCode;

  /// Nom affiché.
  final String name;

  /// Description métier.
  final String description;

  /// Indique si le domaine est actif.
  final bool isActive;

  /// Identifiant optionnel du profil de stack technique ([BuildTechStackProfile.id])
  /// associé à ce domaine pour la génération des prompts Build.
  final String? techStackId;

  /// Chemin optionnel du dossier local persistant utilisé pour exporter les
  /// prompts agentiques Markdown de ce domaine.
  final String? promptsExportDirectory;

  /// Catalogue de modèles et contrats, absent pour un domaine encore vierge.
  final DomainContracts? contracts;

  /// Catalogue des points d'entrée entrants (endpoints API), absent si vierge.
  final DomainInboundEndpoints? inboundEndpoints;

  /// Catalogue des appels externes et mappings sortants (ACL), absent si vierge.
  final DomainOutboundMappings? outboundMappings;

  /// Spécification « Cas d’usage & orchestration » du domaine, absente si vierge.
  final UseCaseOrchestrationSpec? useCaseOrchestration;

  /// Spécification Frontend (Design System, composants UI, écrans & maquettes) du domaine.
  final FrontendDesignSpec? frontendDesign;

  /// Configuration du pont **Construire › Application no code** vers `super_designer`
  /// (dossier cible et liens écrans ↔ objets métier / repositories).
  final FrontNoCodeBridgeConfig? frontNoCodeBridge;

  /// Historique de conversation IA « Systèmes & Services » du domaine.
  final List<SpecChatMessage> systemsServicesChat;

  /// Catalogue des Value Objects (Architecture Hexagonale) propres à ce domaine.
  final List<ValueObjectSpec> valueObjects;

  /// Historique de conversation IA du catalogue de Value Objects de ce domaine.
  final List<SpecChatMessage> valueObjectsChat;

  /// Historique ordonné des snapshots d'itération (jalons figés) de ce domaine.
  final List<DomainIterationSnapshot> iterationSnapshots;

  /// Identifiant optionnel du snapshot servant de baseline active pour la détection de dérive.
  final String? activeBaselineSnapshotId;

  /// Signature persistée de la dernière dérive Spec ↔ Design acquittée par l'utilisateur.
  final String? acknowledgedSpecDriftSignature;

  /// Retourne le snapshot d'itération servant de baseline active, ou `null` si
  /// aucune baseline n'est activée.
  DomainIterationSnapshot? get activeBaselineSnapshot {
    final targetId = activeBaselineSnapshotId?.trim();
    if (targetId == null || targetId.isEmpty) return null;
    return iterationSnapshots.where((s) => s.id == targetId).firstOrNull;
  }

  /// Vérifie les invariants du domaine.
  void validate() {
    if (id.trim().isEmpty) throw const FormatException('Domaine.id requis.');
    _validateDomainCode(domainCode, 'Domaine.domainCode');
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException('Le nom du domaine doit contenir 2 à 255 caractères.');
    }
    if (description.length > 2000) {
      throw const FormatException('La description du domaine dépasse 2000 caractères.');
    }
    useCaseOrchestration?.validate();
    frontendDesign?.validate();
    frontNoCodeBridge?.validate();
    final voIds = <String>{};
    final voTechNames = <String>{};
    for (final vo in valueObjects) {
      vo.validate();
      if (!voIds.add(vo.id)) {
        throw FormatException(
          'Identifiant de Value Object dupliqué dans $domainCode : ${vo.id}',
        );
      }
      if (!voTechNames.add(vo.technicalName.toLowerCase())) {
        throw FormatException(
          'Nom technique de Value Object dupliqué dans $domainCode : ${vo.technicalName}',
        );
      }
    }
    final snapshotIds = <String>{};
    for (final snapshot in iterationSnapshots) {
      snapshot.validate();
      if (!snapshotIds.add(snapshot.id)) {
        throw FormatException(
          'Identifiant de snapshot d’itération dupliqué dans $domainCode : ${snapshot.id}',
        );
      }
    }
    final baselineId = activeBaselineSnapshotId?.trim();
    if (baselineId != null &&
        baselineId.isNotEmpty &&
        !snapshotIds.contains(baselineId)) {
      throw FormatException(
        'Snapshot de baseline active introuvable dans $domainCode : $baselineId',
      );
    }
  }

  /// Copie modifiée.
  FunctionalDomain copyWith({
    String? id,
    String? domainCode,
    String? name,
    String? description,
    bool? isActive,
    String? techStackId,
    bool clearTechStackId = false,
    String? promptsExportDirectory,
    bool clearPromptsExportDirectory = false,
    DomainContracts? contracts,
    DomainInboundEndpoints? inboundEndpoints,
    DomainOutboundMappings? outboundMappings,
    UseCaseOrchestrationSpec? useCaseOrchestration,
    FrontendDesignSpec? frontendDesign,
    bool clearFrontendDesign = false,
    FrontNoCodeBridgeConfig? frontNoCodeBridge,
    bool clearFrontNoCodeBridge = false,
    List<SpecChatMessage>? systemsServicesChat,
    List<ValueObjectSpec>? valueObjects,
    List<SpecChatMessage>? valueObjectsChat,
    List<DomainIterationSnapshot>? iterationSnapshots,
    String? activeBaselineSnapshotId,
    bool clearActiveBaselineSnapshotId = false,
    String? acknowledgedSpecDriftSignature,
    bool clearAcknowledgedSpecDriftSignature = false,
  }) => FunctionalDomain(
    id: id ?? this.id,
    domainCode: domainCode ?? this.domainCode,
    name: name ?? this.name,
    description: description ?? this.description,
    isActive: isActive ?? this.isActive,
    techStackId: clearTechStackId ? null : (techStackId ?? this.techStackId),
    promptsExportDirectory: clearPromptsExportDirectory
        ? null
        : (promptsExportDirectory ?? this.promptsExportDirectory),
    contracts: contracts ?? this.contracts,
    inboundEndpoints: inboundEndpoints ?? this.inboundEndpoints,
    outboundMappings: outboundMappings ?? this.outboundMappings,
    useCaseOrchestration: useCaseOrchestration ?? this.useCaseOrchestration,
    frontendDesign: clearFrontendDesign
        ? null
        : (frontendDesign ?? this.frontendDesign),
    frontNoCodeBridge: clearFrontNoCodeBridge
        ? null
        : (frontNoCodeBridge ?? this.frontNoCodeBridge),
    systemsServicesChat: systemsServicesChat == null
        ? this.systemsServicesChat
        : List<SpecChatMessage>.unmodifiable(systemsServicesChat),
    valueObjects: valueObjects == null
        ? this.valueObjects
        : List<ValueObjectSpec>.unmodifiable(valueObjects),
    valueObjectsChat: valueObjectsChat == null
        ? this.valueObjectsChat
        : List<SpecChatMessage>.unmodifiable(valueObjectsChat),
    iterationSnapshots: iterationSnapshots == null
        ? this.iterationSnapshots
        : List<DomainIterationSnapshot>.unmodifiable(iterationSnapshots),
    activeBaselineSnapshotId: clearActiveBaselineSnapshotId
        ? null
        : (activeBaselineSnapshotId ?? this.activeBaselineSnapshotId),
    acknowledgedSpecDriftSignature: clearAcknowledgedSpecDriftSignature
        ? null
        : (acknowledgedSpecDriftSignature ??
              this.acknowledgedSpecDriftSignature),
  );

  /// Sérialise le domaine.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'domainCode': domainCode,
    'name': name,
    'description': description,
    'isActive': isActive,
    if (techStackId != null && techStackId!.trim().isNotEmpty)
      'techStackId': techStackId,
    if (promptsExportDirectory != null &&
        promptsExportDirectory!.trim().isNotEmpty)
      'promptsExportDirectory': promptsExportDirectory,
    if (contracts != null) 'contracts': contracts!.toJson(),
    if (inboundEndpoints != null)
      'inboundEndpoints': inboundEndpoints!.toJson(),
    if (outboundMappings != null)
      'outboundMappings': outboundMappings!.toJson(),
    if (useCaseOrchestration != null && !useCaseOrchestration!.isEmpty)
      'useCaseOrchestration': useCaseOrchestration!.toJson(),
    if (frontendDesign != null && frontendDesign!.hasContent)
      'frontendDesign': frontendDesign!.toJson(),
    if (frontNoCodeBridge != null && frontNoCodeBridge!.hasContent)
      'frontNoCodeBridge': frontNoCodeBridge!.toJson(),
    if (systemsServicesChat.isNotEmpty)
      'systemsServicesChat': [
        for (final msg in systemsServicesChat) msg.toJson(),
      ],
    if (valueObjects.isNotEmpty)
      'valueObjects': [for (final vo in valueObjects) vo.toJson()],
    if (valueObjectsChat.isNotEmpty)
      'valueObjectsChat': [
        for (final msg in valueObjectsChat) msg.toJson(),
      ],
    if (iterationSnapshots.isNotEmpty)
      'iterationSnapshots': [
        for (final snap in iterationSnapshots) snap.toJson(),
      ],
    if (activeBaselineSnapshotId != null &&
        activeBaselineSnapshotId!.trim().isNotEmpty)
      'activeBaselineSnapshotId': activeBaselineSnapshotId,
    if (acknowledgedSpecDriftSignature != null &&
        acknowledgedSpecDriftSignature!.trim().isNotEmpty)
      'acknowledgedSpecDriftSignature': acknowledgedSpecDriftSignature,
  };

  /// Désérialise un domaine.
  factory FunctionalDomain.fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('Domaine invalide.');
    final rawStackId = (raw['techStackId'] as String?)?.trim();
    final rawExportDir = (raw['promptsExportDirectory'] as String?)?.trim();
    final rawChat = raw['systemsServicesChat'];
    final rawVos = raw['valueObjects'];
    final rawVoChat = raw['valueObjectsChat'];
    final rawSnapshots = raw['iterationSnapshots'];
    if (rawSnapshots != null && rawSnapshots is! List) {
      throw const FormatException(
        'Historique d’itérations du domaine invalide.',
      );
    }
    final rawBaselineId = (raw['activeBaselineSnapshotId'] as String?)?.trim();
    final rawAckSpecDriftSig =
        (raw['acknowledgedSpecDriftSignature'] as String?)?.trim();
    final item = FunctionalDomain(
      id: raw['id'] as String? ?? '',
      domainCode: raw['domainCode'] as String? ?? '',
      name: raw['name'] as String? ?? '',
      description: raw['description'] as String? ?? '',
      isActive: raw['isActive'] as bool? ?? true,
      techStackId: (rawStackId == null || rawStackId.isEmpty)
          ? null
          : rawStackId,
      promptsExportDirectory: (rawExportDir == null || rawExportDir.isEmpty)
          ? null
          : rawExportDir,
      contracts: raw.containsKey('contracts') ? DomainContracts.fromJson(raw['contracts']) : null,
      inboundEndpoints: raw['inboundEndpoints'] != null
          ? DomainInboundEndpoints.fromJson(raw['inboundEndpoints'])
          : null,
      outboundMappings: raw['outboundMappings'] != null
          ? DomainOutboundMappings.fromJson(raw['outboundMappings'])
          : null,
      useCaseOrchestration: raw['useCaseOrchestration'] != null
          ? UseCaseOrchestrationSpec.fromJson(raw['useCaseOrchestration'])
          : null,
      frontendDesign: raw['frontendDesign'] == null
          ? null
          : FrontendDesignSpec.fromJson(raw['frontendDesign']),
      frontNoCodeBridge: raw['frontNoCodeBridge'] == null
          ? null
          : FrontNoCodeBridgeConfig.fromJson(raw['frontNoCodeBridge']),
      systemsServicesChat: rawChat is List
          ? List<SpecChatMessage>.unmodifiable(<SpecChatMessage>[
              for (final msg in rawChat)
                if (msg is Map)
                  SpecChatMessage.fromJson(Map<String, Object?>.from(msg)),
            ])
          : const <SpecChatMessage>[],
      valueObjects: rawVos is List
          ? List<ValueObjectSpec>.unmodifiable(<ValueObjectSpec>[
              for (final vo in rawVos) ValueObjectSpec.fromJson(vo),
            ])
          : const <ValueObjectSpec>[],
      valueObjectsChat: rawVoChat is List
          ? List<SpecChatMessage>.unmodifiable(<SpecChatMessage>[
              for (final msg in rawVoChat)
                if (msg is Map)
                  SpecChatMessage.fromJson(Map<String, Object?>.from(msg)),
            ])
          : const <SpecChatMessage>[],
      iterationSnapshots: rawSnapshots is List
          ? List<DomainIterationSnapshot>.unmodifiable(<DomainIterationSnapshot>[
              for (final snap in rawSnapshots)
                DomainIterationSnapshot.fromJson(snap),
            ])
          : const <DomainIterationSnapshot>[],
      activeBaselineSnapshotId:
          (rawBaselineId == null || rawBaselineId.isEmpty)
          ? null
          : rawBaselineId,
      acknowledgedSpecDriftSignature:
          (rawAckSpecDriftSig == null || rawAckSpecDriftSig.isEmpty)
          ? null
          : rawAckSpecDriftSig,
    );
    item.validate();
    return item;
  }

  static bool _chatMapEquals(
    Map<String, List<SpecChatMessage>> a,
    Map<String, List<SpecChatMessage>> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final otherList = b[entry.key];
      if (otherList == null || !listEquals(entry.value, otherList)) {
        return false;
      }
    }
    return true;
  }

  static bool _businessRulesMapEquals(
    Map<String, List<BusinessRuleSpec>> a,
    Map<String, List<BusinessRuleSpec>> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      final otherList = b[entry.key];
      if (otherList == null || !listEquals(entry.value, otherList)) {
        return false;
      }
    }
    return true;
  }

  static bool _contractsEqual(DomainContracts? a, DomainContracts? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null) return false;
    return a.source == b.source &&
        mapEquals(a.details, b.details) &&
        mapEquals(a.objects, b.objects) &&
        mapEquals(a.domainLayers, b.domainLayers) &&
        _chatMapEquals(a.chats, b.chats) &&
        _chatMapEquals(a.domainLayerChats, b.domainLayerChats) &&
        _businessRulesMapEquals(a.businessRules, b.businessRules) &&
        listEquals(a.catalogChatMessages, b.catalogChatMessages);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FunctionalDomain &&
          other.id == id &&
          other.domainCode == domainCode &&
          other.name == name &&
          other.description == description &&
          other.isActive == isActive &&
          other.techStackId == techStackId &&
          other.promptsExportDirectory == promptsExportDirectory &&
          _contractsEqual(other.contracts, contracts) &&
          other.inboundEndpoints == inboundEndpoints &&
          other.outboundMappings == outboundMappings &&
          other.useCaseOrchestration == useCaseOrchestration &&
          other.frontendDesign == frontendDesign &&
          other.frontNoCodeBridge == frontNoCodeBridge &&
          listEquals(other.systemsServicesChat, systemsServicesChat) &&
          listEquals(other.valueObjects, valueObjects) &&
          listEquals(other.valueObjectsChat, valueObjectsChat) &&
          listEquals(other.iterationSnapshots, iterationSnapshots) &&
          other.activeBaselineSnapshotId == activeBaselineSnapshotId &&
          other.acknowledgedSpecDriftSignature ==
              acknowledgedSpecDriftSignature;

  @override
  int get hashCode => Object.hash(
    id,
    domainCode,
    name,
    description,
    isActive,
    techStackId,
    promptsExportDirectory,
    contracts?.source,
    inboundEndpoints,
    outboundMappings,
    useCaseOrchestration,
    frontendDesign,
    frontNoCodeBridge,
    Object.hashAll(systemsServicesChat),
    Object.hashAll(valueObjects),
    Object.hashAll(valueObjectsChat),
    Object.hashAll(iterationSnapshots),
    activeBaselineSnapshotId,
    acknowledgedSpecDriftSignature,
  );
}

/// Environnement logique, librement nommé, rattaché à un domaine.
@immutable
class LogicalEnvironment {
  /// Crée un environnement logique.
  const LogicalEnvironment({
    required this.id,
    required this.domainId,
    required this.environmentCode,
    required this.name,
    this.description = '',
    this.status = LogicalEnvironmentStatus.active,
    this.isCloned = false,
    this.sourceEnvironmentId,
  });

  /// Identifiant technique.
  final String id;

  /// Identifiant du domaine parent.
  final String domainId;

  /// Code canonique en kebab-case, unique dans le domaine.
  final String environmentCode;

  /// Nom affiché.
  final String name;

  /// Description de l'usage de l'environnement.
  final String description;

  /// Statut de cycle de vie.
  final LogicalEnvironmentStatus status;

  /// Indique si l'environnement a été cloné.
  final bool isCloned;

  /// Identifiant de l'environnement source, le cas échéant.
  final String? sourceEnvironmentId;

  /// Vérifie les invariants de l'environnement.
  void validate() {
    if (id.trim().isEmpty || domainId.trim().isEmpty) {
      throw const FormatException('Identifiants d’environnement requis.');
    }
    _validateDomainCode(environmentCode, 'LogicalEnvironment.environmentCode');
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException('Le nom d’environnement doit contenir 2 à 255 caractères.');
    }
    if (description.length > 2000) {
      throw const FormatException('La description d’environnement dépasse 2000 caractères.');
    }
  }

  /// Copie modifiée.
  LogicalEnvironment copyWith({
    String? id,
    String? domainId,
    String? environmentCode,
    String? name,
    String? description,
    LogicalEnvironmentStatus? status,
    bool? isCloned,
    String? sourceEnvironmentId,
    bool clearSourceEnvironmentId = false,
  }) => LogicalEnvironment(
    id: id ?? this.id,
    domainId: domainId ?? this.domainId,
    environmentCode: environmentCode ?? this.environmentCode,
    name: name ?? this.name,
    description: description ?? this.description,
    status: status ?? this.status,
    isCloned: isCloned ?? this.isCloned,
    sourceEnvironmentId: clearSourceEnvironmentId
        ? null
        : sourceEnvironmentId ?? this.sourceEnvironmentId,
  );

  /// Sérialise l'environnement.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'domainId': domainId,
    'environmentCode': environmentCode,
    'name': name,
    'description': description,
    'status': status.name,
    'isCloned': isCloned,
    if (sourceEnvironmentId != null) 'sourceEnvironmentId': sourceEnvironmentId,
  };

  /// Désérialise un environnement.
  factory LogicalEnvironment.fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('Environnement invalide.');
    final item = LogicalEnvironment(
      id: raw['id'] as String? ?? '',
      domainId: raw['domainId'] as String? ?? '',
      environmentCode: raw['environmentCode'] as String? ?? '',
      name: raw['name'] as String? ?? '',
      description: raw['description'] as String? ?? '',
      status: LogicalEnvironmentStatus.fromJson(raw['status'] ?? 'active'),
      isCloned: raw['isCloned'] as bool? ?? false,
      sourceEnvironmentId: raw['sourceEnvironmentId'] as String?,
    );
    item.validate();
    return item;
  }
}

/// Système ou service (application externe, front Web/Mobile, BFF, microservice
/// ou monolithe) rattaché à un unique domaine fonctionnel.
@immutable
class Microservice {
  /// Crée un système ou service rattaché à un domaine.
  const Microservice({
    required this.id,
    required this.domainId,
    required this.serviceCode,
    required this.name,
    this.kind = DomainSystemKind.microservice,
    this.description = '',
    this.isActive = true,
    this.techStackId,
    this.promptsExportDirectory,
    this.vendor = '',
    this.capabilities = const <SystemCapability>[],
    this.capabilitiesChat = const <SpecChatMessage>[],
    this.canvasX,
    this.canvasY,
  });

  /// Identifiant technique.
  final String id;

  /// Identifiant du domaine parent.
  final String domainId;

  /// Code technique en kebab-case.
  final String serviceCode;

  /// Nom affiché.
  final String name;

  /// Catégorie d'urbanisme ([DomainSystemKind.microservice] par défaut).
  final DomainSystemKind kind;

  /// Description de la responsabilité du système ou service.
  final String description;

  /// Indique si le système ou service est actif.
  final bool isActive;

  /// Identifiant optionnel du profil de stack technique ([BuildTechStackProfile.id]).
  final String? techStackId;

  /// Chemin optionnel du dossier local persistant utilisé pour exporter les
  /// prompts agentiques Markdown de cet applicatif (repli sur le domaine).
  final String? promptsExportDirectory;

  /// Fournisseur, éditeur ou propriétaire tiers optionnel (ex. `Stripe`, `SendGrid`).
  final String vendor;

  /// Capabilities (et leurs sous-capabilities) portées par ce système ou service.
  final List<SystemCapability> capabilities;

  /// Historique de conversation IA dédié aux capabilities de ce système ou service.
  final List<SpecChatMessage> capabilitiesChat;

  /// Position horizontale persistée sur le graphe Context Map (optionnelle).
  final double? canvasX;

  /// Position verticale persistée sur le graphe Context Map (optionnelle).
  final double? canvasY;

  /// Nombre total de sous-capabilities rattachées aux capabilities de ce système.
  int get totalSubCapabilitiesCount => capabilities.fold<int>(
    0,
    (sum, cap) => sum + cap.subCapabilities.length,
  );

  /// Retourne une copie de ce système après retrait de [removedServiceId] de
  /// tous les `linkedSystemIds` de ses capabilities et sous-capabilities.
  Microservice withoutLinkedSystemReference(String removedServiceId) {
    if (capabilities.isEmpty) return this;
    var changed = false;
    final nextCaps = <SystemCapability>[];
    for (final cap in capabilities) {
      final capHas = cap.linkedSystemIds.contains(removedServiceId);
      var subChanged = false;
      final nextSubs = <SystemSubCapability>[];
      for (final sub in cap.subCapabilities) {
        if (sub.linkedSystemIds.contains(removedServiceId)) {
          subChanged = true;
          nextSubs.add(
            sub.copyWith(
              linkedSystemIds: sub.linkedSystemIds
                  .where((id) => id != removedServiceId)
                  .toList(),
            ),
          );
        } else {
          nextSubs.add(sub);
        }
      }
      if (capHas || subChanged) {
        changed = true;
        nextCaps.add(
          cap.copyWith(
            linkedSystemIds: capHas
                ? cap.linkedSystemIds
                      .where((id) => id != removedServiceId)
                      .toList()
                : cap.linkedSystemIds,
            subCapabilities: subChanged ? nextSubs : cap.subCapabilities,
          ),
        );
      } else {
        nextCaps.add(cap);
      }
    }
    return changed ? copyWith(capabilities: nextCaps) : this;
  }

  /// Vérifie les invariants du système ou service.
  void validate() {
    if (id.trim().isEmpty || domainId.trim().isEmpty) {
      throw const FormatException('Identifiants de microservice requis.');
    }
    _validateDomainCode(serviceCode, 'Microservice.serviceCode');
    if (name.trim().length < 2 || name.trim().length > 255) {
      throw const FormatException('Le nom du microservice doit contenir 2 à 255 caractères.');
    }
    if (description.length > 2000) {
      throw const FormatException('La description du microservice dépasse 2000 caractères.');
    }
    if (vendor.length > 255) {
      throw const FormatException('Le fournisseur dépasse 255 caractères.');
    }
    if (promptsExportDirectory != null && promptsExportDirectory!.length > 1024) {
      throw const FormatException(
        'Le dossier d’export des prompts de l’applicatif dépasse 1024 caractères.',
      );
    }
    final capIds = <String>{};
    final capCodes = <String>{};
    for (final cap in capabilities) {
      cap.validate();
      if (!capIds.add(cap.id)) {
        throw FormatException(
          'Identifiant de capability dupliqué dans $serviceCode : ${cap.id}',
        );
      }
      if (!capCodes.add(cap.code.toLowerCase())) {
        throw FormatException(
          'Code de capability dupliqué dans $serviceCode : ${cap.code}',
        );
      }
    }
  }

  /// Copie modifiée.
  Microservice copyWith({
    String? id,
    String? domainId,
    String? serviceCode,
    String? name,
    DomainSystemKind? kind,
    String? description,
    bool? isActive,
    String? techStackId,
    bool clearTechStackId = false,
    String? promptsExportDirectory,
    bool clearPromptsExportDirectory = false,
    String? vendor,
    List<SystemCapability>? capabilities,
    List<SpecChatMessage>? capabilitiesChat,
    double? canvasX,
    double? canvasY,
    bool clearCanvasPosition = false,
  }) => Microservice(
    id: id ?? this.id,
    domainId: domainId ?? this.domainId,
    serviceCode: serviceCode ?? this.serviceCode,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    description: description ?? this.description,
    isActive: isActive ?? this.isActive,
    techStackId: clearTechStackId ? null : (techStackId ?? this.techStackId),
    promptsExportDirectory: clearPromptsExportDirectory
        ? null
        : (promptsExportDirectory ?? this.promptsExportDirectory),
    vendor: vendor ?? this.vendor,
    capabilities: capabilities == null
        ? this.capabilities
        : List<SystemCapability>.unmodifiable(capabilities),
    capabilitiesChat: capabilitiesChat == null
        ? this.capabilitiesChat
        : List<SpecChatMessage>.unmodifiable(capabilitiesChat),
    canvasX: clearCanvasPosition ? null : (canvasX ?? this.canvasX),
    canvasY: clearCanvasPosition ? null : (canvasY ?? this.canvasY),
  );

  /// Sérialise le système ou service.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'domainId': domainId,
    'serviceCode': serviceCode,
    'name': name,
    'kind': kind.name,
    'description': description,
    'isActive': isActive,
    if (techStackId != null && techStackId!.trim().isNotEmpty)
      'techStackId': techStackId,
    if (promptsExportDirectory != null &&
        promptsExportDirectory!.trim().isNotEmpty)
      'promptsExportDirectory': promptsExportDirectory,
    if (vendor.trim().isNotEmpty) 'vendor': vendor,
    if (capabilities.isNotEmpty)
      'capabilities': [for (final cap in capabilities) cap.toJson()],
    if (capabilitiesChat.isNotEmpty)
      'capabilitiesChat': [for (final msg in capabilitiesChat) msg.toJson()],
    if (canvasX != null) 'canvasX': canvasX,
    if (canvasY != null) 'canvasY': canvasY,
  };

  /// Désérialise un système ou service (rétrocompatible si `kind` ou `capabilities` sont absents).
  factory Microservice.fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('Microservice invalide.');
    final rawStackId = (raw['techStackId'] as String?)?.trim();
    final rawExportDir = (raw['promptsExportDirectory'] as String?)?.trim();
    final rawCaps = raw['capabilities'];
    if (rawCaps != null && rawCaps is! List) {
      throw const FormatException('Liste de capabilities du système invalide.');
    }
    final rawCapsChat = raw['capabilitiesChat'];
    final item = Microservice(
      id: raw['id'] as String? ?? '',
      domainId: raw['domainId'] as String? ?? '',
      serviceCode: raw['serviceCode'] as String? ?? '',
      name: raw['name'] as String? ?? '',
      kind: DomainSystemKind.fromJson(raw['kind']),
      description: raw['description'] as String? ?? '',
      isActive: raw['isActive'] as bool? ?? true,
      techStackId: (rawStackId == null || rawStackId.isEmpty)
          ? null
          : rawStackId,
      promptsExportDirectory: (rawExportDir == null || rawExportDir.isEmpty)
          ? null
          : rawExportDir,
      vendor: (raw['vendor'] as String? ?? '').trim(),
      capabilities: rawCaps is List
          ? List<SystemCapability>.unmodifiable(<SystemCapability>[
              for (final cap in rawCaps) SystemCapability.fromJson(cap),
            ])
          : const <SystemCapability>[],
      capabilitiesChat: rawCapsChat is List
          ? List<SpecChatMessage>.unmodifiable(<SpecChatMessage>[
              for (final msg in rawCapsChat)
                if (msg is Map)
                  SpecChatMessage.fromJson(Map<String, Object?>.from(msg)),
            ])
          : const <SpecChatMessage>[],
      canvasX: (raw['canvasX'] as num?)?.toDouble(),
      canvasY: (raw['canvasY'] as num?)?.toDouble(),
    );
    item.validate();
    return item;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Microservice &&
          other.id == id &&
          other.domainId == domainId &&
          other.serviceCode == serviceCode &&
          other.name == name &&
          other.kind == kind &&
          other.description == description &&
          other.isActive == isActive &&
          other.techStackId == techStackId &&
          other.promptsExportDirectory == promptsExportDirectory &&
          other.vendor == vendor &&
          listEquals(other.capabilities, capabilities) &&
          listEquals(other.capabilitiesChat, capabilitiesChat) &&
          other.canvasX == canvasX &&
          other.canvasY == canvasY;

  @override
  int get hashCode => Object.hash(
    id,
    domainId,
    serviceCode,
    name,
    kind,
    description,
    isActive,
    techStackId,
    promptsExportDirectory,
    vendor,
    Object.hashAll(capabilities),
    Object.hashAll(capabilitiesChat),
    canvasX,
    canvasY,
  );
}

/// Variable en clair ou secret chiffré, ciblé optionnellement sur un microservice.
@immutable
class ConfigurationEntry {
  /// Crée une entrée de configuration.
  const ConfigurationEntry({
    required this.id,
    required this.domainId,
    required this.environmentId,
    required this.configKey,
    required this.entryType,
    this.microserviceId,
    this.plainValue,
    this.encryptedValue,
    this.isInitialized = true,
    this.description = '',
  });

  /// Identifiant technique.
  final String id;

  /// Identifiant du domaine.
  final String domainId;

  /// Identifiant de l'environnement.
  final String environmentId;

  /// Identifiant du microservice ciblé, ou `null` pour la portée du domaine.
  final String? microserviceId;

  /// Clé au format UPPER_SNAKE_CASE.
  final String configKey;

  /// Classification en clair ou secrète.
  final ConfigurationEntryType entryType;

  /// Valeur en clair ; uniquement pour [ConfigurationEntryType.plainVariable].
  final String? plainValue;

  /// Ciphertext ; uniquement pour [ConfigurationEntryType.secret].
  final String? encryptedValue;

  /// Indique si la valeur a été initialisée.
  final bool isInitialized;

  /// Description facultative.
  final String description;

  /// Vérifie les invariants et l'étanchéité des valeurs.
  void validate() {
    if (id.trim().isEmpty ||
        domainId.trim().isEmpty ||
        environmentId.trim().isEmpty) {
      throw const FormatException('Identifiants de configuration requis.');
    }
    if (configKey.length < 2 ||
        configKey.length > 128 ||
        !_configKeyPattern.hasMatch(configKey)) {
      throw const FormatException(
        'La clé doit respecter UPPER_SNAKE_CASE (2 à 128 caractères).',
      );
    }
    if (description.length > 2000) {
      throw const FormatException('La description dépasse 2000 caractères.');
    }
    switch (entryType) {
      case ConfigurationEntryType.plainVariable:
        if (plainValue == null || encryptedValue != null || !isInitialized) {
          throw const FormatException(
            'Une variable en clair doit avoir plainValue uniquement et être initialisée.',
          );
        }
        if (plainValue!.length > 2000) {
          throw const FormatException('La valeur de configuration dépasse 2000 caractères.');
        }
      case ConfigurationEntryType.secret:
        if (plainValue != null ||
            (isInitialized && (encryptedValue == null || encryptedValue!.isEmpty)) ||
            (!isInitialized && encryptedValue != null)) {
          throw const FormatException(
            'Un secret doit être chiffré, ou non initialisé sans valeur.',
          );
        }
    }
  }

  /// Copie modifiée.
  ConfigurationEntry copyWith({
    String? id,
    String? domainId,
    String? environmentId,
    String? microserviceId,
    bool clearMicroserviceId = false,
    String? configKey,
    ConfigurationEntryType? entryType,
    String? plainValue,
    bool clearPlainValue = false,
    String? encryptedValue,
    bool clearEncryptedValue = false,
    bool? isInitialized,
    String? description,
  }) => ConfigurationEntry(
    id: id ?? this.id,
    domainId: domainId ?? this.domainId,
    environmentId: environmentId ?? this.environmentId,
    microserviceId: clearMicroserviceId
        ? null
        : microserviceId ?? this.microserviceId,
    configKey: configKey ?? this.configKey,
    entryType: entryType ?? this.entryType,
    plainValue: clearPlainValue ? null : plainValue ?? this.plainValue,
    encryptedValue: clearEncryptedValue
        ? null
        : encryptedValue ?? this.encryptedValue,
    isInitialized: isInitialized ?? this.isInitialized,
    description: description ?? this.description,
  );

  /// Sérialise l'entrée sans jamais inclure une valeur secrète en clair.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'domainId': domainId,
    'environmentId': environmentId,
    if (microserviceId != null) 'microserviceId': microserviceId,
    'configKey': configKey,
    'entryType': entryType.name,
    if (plainValue != null) 'plainValue': plainValue,
    if (encryptedValue != null) 'encryptedValue': encryptedValue,
    'isInitialized': isInitialized,
    'description': description,
  };

  /// Désérialise une entrée et vérifie son stockage.
  factory ConfigurationEntry.fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('Configuration invalide.');
    final item = ConfigurationEntry(
      id: raw['id'] as String? ?? '',
      domainId: raw['domainId'] as String? ?? '',
      environmentId: raw['environmentId'] as String? ?? '',
      microserviceId: raw['microserviceId'] as String?,
      configKey: raw['configKey'] as String? ?? '',
      entryType: ConfigurationEntryType.fromJson(raw['entryType']),
      plainValue: raw['plainValue'] as String?,
      encryptedValue: raw['encryptedValue'] as String?,
      isInitialized: raw['isInitialized'] as bool? ?? true,
      description: raw['description'] as String? ?? '',
    );
    item.validate();
    return item;
  }
}

/// Événement d'audit sans valeurs de configuration ni de secrets.
@immutable
class AuditLogEntry {
  /// Crée un événement d'audit.
  AuditLogEntry({
    required this.id,
    required DateTime recordedAt,
    required this.actorUsername,
    required this.domainId,
    required this.actionType,
    this.environmentId,
    this.clientIpAddress,
    this.userAgent,
    this.targetKey,
    this.isSecret = false,
    this.details = '',
  }) : recordedAt = recordedAt.toUtc();

  /// Identifiant technique.
  final String id;

  /// Horodatage UTC.
  final DateTime recordedAt;

  /// Acteur local déclaré par l'application.
  final String actorUsername;

  /// Adresse IP cliente si connue.
  final String? clientIpAddress;

  /// User-Agent si connu.
  final String? userAgent;

  /// Domaine concerné.
  final String domainId;

  /// Environnement concerné.
  final String? environmentId;

  /// Opération effectuée.
  final DomainAuditAction actionType;

  /// Clé de configuration concernée.
  final String? targetKey;

  /// Indique si l'opération portait sur un secret.
  final bool isSecret;

  /// Détails non sensibles.
  final String details;

  /// Vérifie les invariants et rejette les tentatives de journaliser une valeur.
  void validate() {
    if (id.trim().isEmpty ||
        actorUsername.trim().isEmpty ||
        domainId.trim().isEmpty) {
      throw const FormatException('Identifiants d’audit requis.');
    }
    if (details.length > 2000 ||
        (clientIpAddress?.length ?? 0) > 45 ||
        (userAgent?.length ?? 0) > 512) {
      throw const FormatException('Métadonnées d’audit trop longues.');
    }
  }

  /// Sérialise l'événement d'audit.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'recordedAt': recordedAt.toUtc().toIso8601String(),
    'actorUsername': actorUsername,
    if (clientIpAddress != null) 'clientIpAddress': clientIpAddress,
    if (userAgent != null) 'userAgent': userAgent,
    'domainId': domainId,
    if (environmentId != null) 'environmentId': environmentId,
    'actionType': actionType.name,
    if (targetKey != null) 'targetKey': targetKey,
    'isSecret': isSecret,
    'details': details,
  };

  /// Désérialise un événement d'audit.
  factory AuditLogEntry.fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('Événement d’audit invalide.');
    final date = DateTime.tryParse(raw['recordedAt'] as String? ?? '');
    if (date == null) throw const FormatException('Date d’audit invalide.');
    final item = AuditLogEntry(
      id: raw['id'] as String? ?? '',
      recordedAt: date,
      actorUsername: raw['actorUsername'] as String? ?? '',
      clientIpAddress: raw['clientIpAddress'] as String?,
      userAgent: raw['userAgent'] as String?,
      domainId: raw['domainId'] as String? ?? '',
      environmentId: raw['environmentId'] as String?,
      actionType: DomainAuditAction.fromJson(raw['actionType']),
      targetKey: raw['targetKey'] as String?,
      isSecret: raw['isSecret'] as bool? ?? false,
      details: raw['details'] as String? ?? '',
    );
    item.validate();
    return item;
  }
}

/// Référentiel complet et cohérent des domaines fonctionnels du workspace.
@immutable
class DomainCatalog {
  /// Crée un catalogue immuable.
  DomainCatalog({
    List<FunctionalDomain> domains = const <FunctionalDomain>[],
    List<LogicalEnvironment> environments = const <LogicalEnvironment>[],
    List<Microservice> microservices = const <Microservice>[],
    List<ConfigurationEntry> configurationEntries =
        const <ConfigurationEntry>[],
    List<AuditLogEntry> auditLog = const <AuditLogEntry>[],
    List<BuildTechStackProfile>? techStacks,
    List<ValueObjectSpec> sharedValueObjects = const <ValueObjectSpec>[],
    List<SpecChatMessage> sharedValueObjectsChat = const <SpecChatMessage>[],
    List<BoundedContext> boundedContexts = const <BoundedContext>[],
    List<ContextMapRelation> contextMapRelations = const <ContextMapRelation>[],
    List<ContextDependency> contextDependencies = const <ContextDependency>[],
    List<EnterpriseCapability> enterpriseCapabilities =
        const <EnterpriseCapability>[],
    List<BusinessFunctionSpec> businessFunctions =
        const <BusinessFunctionSpec>[],
    List<ProductSpec> products = const <ProductSpec>[],
    List<ValueStreamSpec> valueStreams = const <ValueStreamSpec>[],
    List<BusinessProcessSpec> businessProcesses =
        const <BusinessProcessSpec>[],
    C4ArchitectureSpec? c4Architecture,
    List<PlanViewProfile> planViewProfiles = const <PlanViewProfile>[],
    List<ContextMapViewProfile> contextMapViewProfiles =
        const <ContextMapViewProfile>[],
    List<SpecChatMessage> architectureChat = const <SpecChatMessage>[],
    List<SpecChatMessage> domainsChat = const <SpecChatMessage>[],
    ReverseSpecModerationRegistry? reverseSpecModeration,
    DateTime? updatedAt,
  }) : domains = List<FunctionalDomain>.unmodifiable(domains),
       environments = List<LogicalEnvironment>.unmodifiable(environments),
       microservices = List<Microservice>.unmodifiable(microservices),
       configurationEntries = List<ConfigurationEntry>.unmodifiable(
         configurationEntries,
       ),
       auditLog = List<AuditLogEntry>.unmodifiable(auditLog),
       techStacks = List<BuildTechStackProfile>.unmodifiable(
         techStacks ?? BuildTechStackProfile.defaults,
       ),
       sharedValueObjects = List<ValueObjectSpec>.unmodifiable(
         sharedValueObjects,
       ),
       sharedValueObjectsChat = List<SpecChatMessage>.unmodifiable(
         sharedValueObjectsChat,
       ),
       boundedContexts = List<BoundedContext>.unmodifiable(boundedContexts),
       contextMapRelations = List<ContextMapRelation>.unmodifiable(
         contextMapRelations,
       ),
       contextDependencies = List<ContextDependency>.unmodifiable(
         contextDependencies,
       ),
       enterpriseCapabilities = List<EnterpriseCapability>.unmodifiable(
         enterpriseCapabilities,
       ),
       businessFunctions = List<BusinessFunctionSpec>.unmodifiable(
         businessFunctions,
       ),
       products = List<ProductSpec>.unmodifiable(products),
       valueStreams = List<ValueStreamSpec>.unmodifiable(valueStreams),
       businessProcesses = List<BusinessProcessSpec>.unmodifiable(
         businessProcesses,
       ),
       c4Architecture = c4Architecture ?? C4ArchitectureSpec.empty,
       planViewProfiles = List<PlanViewProfile>.unmodifiable(planViewProfiles),
       contextMapViewProfiles = List<ContextMapViewProfile>.unmodifiable(
         contextMapViewProfiles,
       ),
       architectureChat = List<SpecChatMessage>.unmodifiable(architectureChat),
       domainsChat = List<SpecChatMessage>.unmodifiable(domainsChat),
       reverseSpecModeration =
           reverseSpecModeration ?? ReverseSpecModerationRegistry.empty,
       updatedAt = updatedAt?.toUtc();

  /// Catalogue vide.
  static final DomainCatalog empty = DomainCatalog();

  /// Domaines fonctionnels.
  final List<FunctionalDomain> domains;

  /// Environnements logiques.
  final List<LogicalEnvironment> environments;

  /// Microservices inventoriés.
  final List<Microservice> microservices;

  /// Variables et secrets.
  final List<ConfigurationEntry> configurationEntries;

  /// Journal append-only de l'application.
  final List<AuditLogEntry> auditLog;

  /// Profils de stacks techniques configurés dans le workspace pour les prompts Build.
  final List<BuildTechStackProfile> techStacks;

  /// Catalogue Shared Kernel des Value Objects partagés entre tous les domaines du workspace.
  final List<ValueObjectSpec> sharedValueObjects;

  /// Registre de provenance et modération Reverse Spec pour les actifs d'urbanisme.
  final ReverseSpecModerationRegistry reverseSpecModeration;

  /// Historique de conversation IA du Shared Kernel de Value Objects.
  final List<SpecChatMessage> sharedValueObjectsChat;

  /// Bounded Contexts DDD rattachés aux domaines applicatifs du workspace.
  final List<BoundedContext> boundedContexts;

  /// Relations stratégiques DDD du Context Map entre Bounded Contexts.
  final List<ContextMapRelation> contextMapRelations;

  /// Dépendances techniques/opérationnelles entre Bounded Contexts et systèmes externes.
  final List<ContextDependency> contextDependencies;

  /// Capability Map d'entreprise (capabilities métier L1/L2 reliées aux Bounded Contexts).
  final List<EnterpriseCapability> enterpriseCapabilities;

  /// Fonctions métier d'entreprise positionnées entre Capabilities et Produits/BC.
  final List<BusinessFunctionSpec> businessFunctions;

  /// Produits regroupant des Bounded Contexts et applicatifs.
  final List<ProductSpec> products;

  /// Chaînes de valeur transverses (`ValueStreamSpec`).
  final List<ValueStreamSpec> valueStreams;

  /// Processus métier de bout en bout (`BusinessProcessSpec`).
  final List<BusinessProcessSpec> businessProcesses;

  /// Modèle C4 du workspace (acteurs, conteneurs, composants L3 et flux C4).
  final C4ArchitectureSpec c4Architecture;

  /// Profils de vue sauvegardés pour le visualiseur « Design > Plan ».
  final List<PlanViewProfile> planViewProfiles;

  /// Profils de vue sauvegardés pour l'atelier « Design > Urbanisation & Context Map ».
  final List<ContextMapViewProfile> contextMapViewProfiles;

  /// Historique de conversation IA de l'atelier d'urbanisme (Capability Map / Context Map / C4).
  final List<SpecChatMessage> architectureChat;

  /// Historique de conversation IA de l'atelier « Gestion des domaines applicatifs ».
  final List<SpecChatMessage> domainsChat;

  /// Horodatage UTC de la dernière modification.
  final DateTime? updatedAt;

  /// Retourne tous les Value Objects visibles pour [domainId] avec leur portée
  /// effective : les VOs du domaine priment sur le Shared Kernel en cas d'homonyme
  /// de `technicalName`.
  List<ResolvedValueObject> resolvedValueObjectsForDomain(String? domainId) {
    final domain = domainId == null
        ? null
        : domains.where((d) => d.id == domainId).firstOrNull;
    final resolved = <ResolvedValueObject>[];
    final seenTechNames = <String>{};
    if (domain != null) {
      for (final vo in domain.valueObjects) {
        seenTechNames.add(vo.technicalName.toLowerCase());
        resolved.add(
          ResolvedValueObject(
            spec: vo,
            scope: ValueObjectScope.domain,
            domainId: domain.id,
          ),
        );
      }
    }
    for (final vo in sharedValueObjects) {
      if (seenTechNames.add(vo.technicalName.toLowerCase())) {
        resolved.add(
          ResolvedValueObject(spec: vo, scope: ValueObjectScope.shared),
        );
      }
    }
    return List<ResolvedValueObject>.unmodifiable(resolved);
  }

  /// Retourne la liste fusionnée des [ValueObjectSpec] utilisables dans [domainId].
  List<ValueObjectSpec> valueObjectsForDomain(String? domainId) => [
    for (final item in resolvedValueObjectsForDomain(domainId)) item.spec,
  ];

  /// Recherche un Value Object par [idOrTechnicalName] dans [domainId] (prioritaire)
  /// puis dans le Shared Kernel.
  ResolvedValueObject? findValueObject(
    String idOrTechnicalName, {
    String? domainId,
  }) {
    final needle = idOrTechnicalName.trim();
    if (needle.isEmpty) return null;
    final lower = needle.toLowerCase();
    final visible = resolvedValueObjectsForDomain(domainId);
    for (final item in visible) {
      if (item.spec.id == needle) return item;
    }
    for (final item in visible) {
      if (item.spec.technicalName.toLowerCase() == lower) return item;
    }
    // Repli : un VO du Shared Kernel masqué par un homonyme de domaine reste
    // résoluble par son ID exact.
    for (final vo in sharedValueObjects) {
      if (vo.id == needle) {
        return ResolvedValueObject(spec: vo, scope: ValueObjectScope.shared);
      }
    }
    return null;
  }

  /// Retourne le profil de stack technique associé à [domain], ou `null` si aucun.
  BuildTechStackProfile? techStackForDomain(FunctionalDomain domain) {
    final stackId = domain.techStackId;
    if (stackId == null || stackId.isEmpty) return null;
    return techStacks.where((stack) => stack.id == stackId).firstOrNull;
  }

  /// Retourne le profil de stack technique associé à [service], ou `null` si aucun.
  BuildTechStackProfile? techStackForService(Microservice service) {
    final stackId = service.techStackId;
    if (stackId == null || stackId.isEmpty) return null;
    return techStacks.where((stack) => stack.id == stackId).firstOrNull;
  }

  /// Retourne les applicatifs internes constructibles (hors applications externes
  /// et outils open-source sur étagère) rattachés au domaine [domainId].
  List<Microservice> buildableServicesForDomain(String domainId) =>
      List<Microservice>.unmodifiable(
        microservices.where(
          (service) =>
              service.domainId == domainId && !service.kind.isOffTheShelf,
        ),
      );

  /// Retourne les services backend internes (BFF, Microservice, Monolithe) du domaine [domainId].
  List<Microservice> backendServicesForDomain(String domainId) =>
      List<Microservice>.unmodifiable(
        microservices.where(
          (service) => service.domainId == domainId && service.kind.isBackend,
        ),
      );

  /// Retourne les applicatifs frontend internes (Front Web, App Mobile) du domaine [domainId].
  List<Microservice> frontendServicesForDomain(String domainId) =>
      List<Microservice>.unmodifiable(
        microservices.where(
          (service) => service.domainId == domainId && service.kind.isFrontend,
        ),
      );

  /// Recherche un système ou service du catalogue par son identifiant [serviceId].
  Microservice? serviceById(String? serviceId) {
    final trimmed = serviceId?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return microservices.where((s) => s.id == trimmed).firstOrNull;
  }

  /// Retourne la liste des microservices après suppression de [removedServiceId]
  /// et nettoyage des références `linkedSystemIds` dans les capabilities restantes.
  List<Microservice> microservicesWithout(String removedServiceId) => [
    for (final service in microservices)
      if (service.id != removedServiceId)
        service.withoutLinkedSystemReference(removedServiceId),
  ];

  /// Retourne les Bounded Contexts rattachés au domaine [domainId].
  List<BoundedContext> boundedContextsForDomain(String domainId) =>
      List<BoundedContext>.unmodifiable(
        boundedContexts.where((bc) => bc.domainId == domainId),
      );

  /// Recherche un Bounded Context par son identifiant [boundedContextId].
  BoundedContext? boundedContextById(String? boundedContextId) {
    final trimmed = boundedContextId?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return boundedContexts.where((bc) => bc.id == trimmed).firstOrNull;
  }

  /// Retourne les Bounded Contexts qui référencent l'applicatif [serviceId].
  List<BoundedContext> boundedContextsForService(String serviceId) =>
      List<BoundedContext>.unmodifiable(
        boundedContexts.where((bc) => bc.systemIds.contains(serviceId)),
      );

  /// Recherche une fonction applicative ([SystemCapability]) et son applicatif
  /// propriétaire par son identifiant [systemCapabilityId].
  ({Microservice service, SystemCapability capability})? systemCapabilityById(
    String? systemCapabilityId,
  ) {
    final trimmed = systemCapabilityId?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    for (final svc in microservices) {
      for (final cap in svc.capabilities) {
        if (cap.id == trimmed) {
          return (service: svc, capability: cap);
        }
      }
    }
    return null;
  }

  /// Retourne les Business Capabilities ([EnterpriseCapability]) réalisées par
  /// la fonction applicative [systemCapabilityId] (lien ArchiMate *Realization*).
  List<EnterpriseCapability> enterpriseCapabilitiesForSystemCapability(
    String systemCapabilityId,
  ) {
    final trimmed = systemCapabilityId.trim();
    if (trimmed.isEmpty) return const <EnterpriseCapability>[];
    return List<EnterpriseCapability>.unmodifiable(
      enterpriseCapabilities.where(
        (cap) => cap.linkedSystemCapabilityIds.contains(trimmed),
      ),
    );
  }

  /// Retourne l'ensemble des Business Capabilities ([EnterpriseCapability])
  /// réalisées par l'applicatif [serviceId], soit directement via ses fonctions
  /// applicatives (`linkedSystemCapabilityIds`), soit via ses Bounded Contexts.
  List<EnterpriseCapability> enterpriseCapabilitiesForService(
    String serviceId,
  ) {
    final svc = serviceById(serviceId);
    if (svc == null) return const <EnterpriseCapability>[];
    final bcIds = <String>{
      for (final bc in boundedContextsForService(serviceId)) bc.id,
    };
    final bcCapIds = <String>{
      for (final bc in boundedContextsForService(serviceId))
        ...bc.capabilityIds,
    };
    final svcCapIds = <String>{for (final c in svc.capabilities) c.id};
    return List<EnterpriseCapability>.unmodifiable([
      for (final cap in enterpriseCapabilities)
        if (bcCapIds.contains(cap.id) ||
            cap.linkedBoundedContextIds.any(bcIds.contains) ||
            cap.linkedSystemCapabilityIds.any(svcCapIds.contains))
          cap,
    ]);
  }

  /// Retourne une copie du catalogue après suppression d'un applicatif
  /// ([removedServiceId]) et nettoyage en cascade de ses références dans les
  /// capabilities, Bounded Contexts, dépendances et modèle C4.
  DomainCatalog withoutService(String removedServiceId) {
    final removedSysCapIds = <String>{
      for (final svc in microservices)
        if (svc.id == removedServiceId)
          for (final cap in svc.capabilities) cap.id,
    };
    return copyWith(
      microservices: microservicesWithout(removedServiceId),
      enterpriseCapabilities: removedSysCapIds.isEmpty
          ? enterpriseCapabilities
          : [
              for (final cap in enterpriseCapabilities)
                cap.linkedSystemCapabilityIds.any(removedSysCapIds.contains)
                    ? cap.copyWith(
                        linkedSystemCapabilityIds: cap.linkedSystemCapabilityIds
                            .where((id) => !removedSysCapIds.contains(id))
                            .toList(),
                      )
                    : cap,
            ],
      boundedContexts: [
        for (final bc in boundedContexts)
          bc.withoutSystemReference(removedServiceId),
      ],
      contextDependencies: [
        for (final dep in contextDependencies)
          if (dep.targetSystemId == removedServiceId &&
              (dep.targetContextId == null ||
                  dep.targetContextId!.trim().isEmpty))
            // La dépendance pointait uniquement vers le système supprimé : on la retire.
            ...const <ContextDependency>[]
          else
            dep.copyWith(
              clearSourceServiceId: dep.sourceServiceId == removedServiceId,
              clearTargetSystemId: dep.targetSystemId == removedServiceId,
            ),
      ],
      c4Architecture: c4Architecture.withoutMicroserviceReference(
        removedServiceId,
      ),
      products: [
        for (final prod in products)
          prod.linkedSystemIds.contains(removedServiceId)
              ? prod.copyWith(
                  linkedSystemIds: prod.linkedSystemIds
                      .where((id) => id != removedServiceId)
                      .toList(),
                )
              : prod,
      ],
      businessProcesses: [
        for (final proc in businessProcesses)
          proc.steps.any((s) => s.serviceId == removedServiceId)
              ? proc.copyWith(
                  steps: [
                    for (final step in proc.steps)
                      step.serviceId == removedServiceId
                          ? step.copyWith(clearServiceId: true)
                          : step,
                  ],
                )
              : proc,
      ],
    );
  }

  /// Retourne une copie du catalogue après suppression d'un Bounded Context
  /// ([removedBcId]) et nettoyage en cascade des relations, dépendances,
  /// capabilities d'entreprise et modèle C4.
  DomainCatalog withoutBoundedContext(String removedBcId) => copyWith(
    boundedContexts: [
      for (final bc in boundedContexts)
        if (bc.id != removedBcId) bc,
    ],
    contextMapRelations: [
      for (final rel in contextMapRelations)
        if (rel.upstreamContextId != removedBcId &&
            rel.downstreamContextId != removedBcId)
          rel,
    ],
    contextDependencies: [
      for (final dep in contextDependencies)
        if (dep.sourceContextId != removedBcId &&
            dep.targetContextId != removedBcId)
          dep,
    ],
    enterpriseCapabilities: [
      for (final cap in enterpriseCapabilities)
        cap.linkedBoundedContextIds.contains(removedBcId)
            ? cap.copyWith(
                linkedBoundedContextIds: cap.linkedBoundedContextIds
                    .where((id) => id != removedBcId)
                    .toList(),
              )
            : cap,
    ],
    businessFunctions: [
      for (final fn in businessFunctions)
        fn.linkedBoundedContextIds.contains(removedBcId)
            ? fn.copyWith(
                linkedBoundedContextIds: fn.linkedBoundedContextIds
                    .where((id) => id != removedBcId)
                    .toList(),
              )
            : fn,
    ],
    products: [
      for (final prod in products)
        prod.linkedBoundedContextIds.contains(removedBcId)
            ? prod.copyWith(
                linkedBoundedContextIds: prod.linkedBoundedContextIds
                    .where((id) => id != removedBcId)
                    .toList(),
              )
            : prod,
    ],
    valueStreams: [
      for (final vs in valueStreams)
        (vs.linkedBoundedContextIds.contains(removedBcId) ||
                vs.steps.any((s) => s.boundedContextId == removedBcId))
            ? vs.copyWith(
                linkedBoundedContextIds: vs.linkedBoundedContextIds
                    .where((id) => id != removedBcId)
                    .toList(),
                steps: [
                  for (final step in vs.steps)
                    step.boundedContextId == removedBcId
                        ? step.copyWith(clearBoundedContextId: true)
                        : step,
                ],
              )
            : vs,
    ],
    businessProcesses: [
      for (final proc in businessProcesses)
        (proc.linkedBoundedContextIds.contains(removedBcId) ||
                proc.steps.any((s) => s.boundedContextId == removedBcId))
            ? proc.copyWith(
                linkedBoundedContextIds: proc.linkedBoundedContextIds
                    .where((id) => id != removedBcId)
                    .toList(),
                steps: [
                  for (final step in proc.steps)
                    step.boundedContextId == removedBcId
                        ? step.copyWith(clearBoundedContextId: true)
                        : step,
                ],
              )
            : proc,
    ],
    c4Architecture: c4Architecture.withoutBoundedContextReference(removedBcId),
  );

  /// Retourne une copie du catalogue après nettoyage des références d'urbanisme
  /// liées au domaine supprimé [removedDomainId] (Bounded Contexts, relations,
  /// dépendances, capabilities d'entreprise et modèle C4).
  DomainCatalog withoutDomainArchitectureReferences(String removedDomainId) {
    var next = this;
    for (final bc in boundedContextsForDomain(removedDomainId)) {
      next = next.withoutBoundedContext(bc.id);
    }
    return next.copyWith(
      enterpriseCapabilities: [
        for (final cap in next.enterpriseCapabilities)
          cap.linkedDomainIds.contains(removedDomainId)
              ? cap.copyWith(
                  linkedDomainIds: cap.linkedDomainIds
                      .where((id) => id != removedDomainId)
                      .toList(),
                )
              : cap,
      ],
      businessFunctions: [
        for (final fn in next.businessFunctions)
          fn.linkedDomainIds.contains(removedDomainId)
              ? fn.copyWith(
                  linkedDomainIds: fn.linkedDomainIds
                      .where((id) => id != removedDomainId)
                      .toList(),
                )
              : fn,
      ],
      products: [
        for (final prod in next.products)
          prod.linkedDomainIds.contains(removedDomainId)
              ? prod.copyWith(
                  linkedDomainIds: prod.linkedDomainIds
                      .where((id) => id != removedDomainId)
                      .toList(),
                )
              : prod,
      ],
    );
  }

  /// Valide l'intégrité référentielle et l'unicité de toutes les entités.
  void validate() {
    _validateUniqueIds(domains.map((e) => e.id), 'domaine');
    _validateUniqueIds(environments.map((e) => e.id), 'environnement');
    _validateUniqueIds(microservices.map((e) => e.id), 'microservice');
    _validateUniqueIds(configurationEntries.map((e) => e.id), 'configuration');
    _validateUniqueIds(auditLog.map((e) => e.id), 'audit');
    _validateUniqueIds(techStacks.map((e) => e.id), 'stack technique');
    _validateUniqueIds(
      sharedValueObjects.map((e) => e.id),
      'Value Object partagé',
    );
    _validateUniqueBy(
      sharedValueObjects,
      (v) => v.technicalName.toLowerCase(),
      'Nom technique de Value Object partagé dupliqué',
    );
    for (final vo in sharedValueObjects) {
      vo.validate();
    }
    ValueObjectSpec.validateNoCycles(sharedValueObjects);

    _validateUniqueBy(
      techStacks,
      (s) => s.code,
      'Code de stack technique dupliqué',
    );
    for (final stack in techStacks) {
      stack.validate();
    }
    final techStackIds = techStacks.map((s) => s.id).toSet();

    final domainIds = domains.map((e) => e.id).toSet();
    final environmentById = {for (final e in environments) e.id: e};
    final serviceById = {for (final service in microservices) service.id: service};
    _validateUniqueBy(
      domains,
      (d) => d.domainCode,
      'Code de domaine dupliqué',
    );
    for (final domain in domains) {
      domain.validate();
      if (domain.valueObjects.isNotEmpty) {
        ValueObjectSpec.validateNoCycles([
          ...domain.valueObjects,
          ...sharedValueObjects,
        ]);
      }
      if (domain.techStackId != null &&
          !techStackIds.contains(domain.techStackId)) {
        throw FormatException(
          'Stack technique introuvable pour le domaine ${domain.domainCode} : ${domain.techStackId}',
        );
      }
    }

    final environmentCodes = <String>{};
    for (final environment in environments) {
      environment.validate();
      if (!domainIds.contains(environment.domainId)) {
        throw FormatException('Domaine introuvable pour ${environment.environmentCode}.');
      }
      if (!environmentCodes.add('${environment.domainId}\u0000${environment.environmentCode}')) {
        throw FormatException('Code d’environnement dupliqué : ${environment.environmentCode}');
      }
      if (environment.sourceEnvironmentId != null &&
          !environmentById.containsKey(environment.sourceEnvironmentId)) {
        throw FormatException('Environnement source introuvable : ${environment.sourceEnvironmentId}');
      }
    }

    final serviceCodes = <String>{};
    for (final service in microservices) {
      service.validate();
      if (!domainIds.contains(service.domainId)) {
        throw FormatException('Domaine introuvable pour ${service.serviceCode}.');
      }
      if (!serviceCodes.add('${service.domainId}\u0000${service.serviceCode}')) {
        throw FormatException('Code de microservice dupliqué : ${service.serviceCode}');
      }
      if (service.techStackId != null &&
          !techStackIds.contains(service.techStackId)) {
        throw FormatException(
          'Stack technique introuvable pour le système ${service.serviceCode} : ${service.techStackId}',
        );
      }
      for (final cap in service.capabilities) {
        for (final linkedId in cap.linkedSystemIds) {
          final target = serviceById[linkedId];
          if (target == null || target.domainId != service.domainId) {
            throw FormatException(
              'Système lié introuvable dans le domaine pour la capability '
              '${cap.code} de ${service.serviceCode} : $linkedId',
            );
          }
        }
        for (final sub in cap.subCapabilities) {
          for (final linkedId in sub.linkedSystemIds) {
            final target = serviceById[linkedId];
            if (target == null || target.domainId != service.domainId) {
              throw FormatException(
                'Système lié introuvable dans le domaine pour la sous-capability '
                '${sub.code} de ${service.serviceCode} : $linkedId',
              );
            }
          }
        }
      }
    }

    final configKeys = <String>{};
    for (final entry in configurationEntries) {
      entry.validate();
      final environment = environmentById[entry.environmentId];
      if (environment == null ||
          environment.domainId != entry.domainId ||
          !domainIds.contains(entry.domainId)) {
        throw FormatException('Domaine ou environnement incohérent pour ${entry.configKey}.');
      }
      if (entry.microserviceId != null &&
          serviceById[entry.microserviceId]?.domainId != entry.domainId) {
        throw FormatException('Microservice invalide pour ${entry.configKey}.');
      }
      final key = '${entry.domainId}\u0000${entry.environmentId}\u0000${entry.microserviceId ?? ''}\u0000${entry.configKey}';
      if (!configKeys.add(key)) {
        throw FormatException('Clé de configuration dupliquée : ${entry.configKey}');
      }
    }

    for (final event in auditLog) {
      event.validate();
    }

    _validateUniqueIds(
      boundedContexts.map((bc) => bc.id),
      'Bounded Context',
    );
    final bcById = <String, BoundedContext>{
      for (final bc in boundedContexts) bc.id: bc,
    };
    final bcCodes = <String>{};
    for (final bc in boundedContexts) {
      bc.validate();
      if (!domainIds.contains(bc.domainId)) {
        throw FormatException(
          'Domaine introuvable pour le Bounded Context ${bc.code} : ${bc.domainId}',
        );
      }
      if (!bcCodes.add('${bc.domainId}\u0000${bc.code.toLowerCase()}')) {
        throw FormatException(
          'Code de Bounded Context dupliqué dans le domaine : ${bc.code}',
        );
      }
      for (final sysId in bc.systemIds) {
        if (!serviceById.containsKey(sysId)) {
          throw FormatException(
            'Applicatif introuvable pour le Bounded Context ${bc.code} : $sysId',
          );
        }
      }
      for (final api in bc.exposedApis) {
        if (api.ownerServiceId != null &&
            !serviceById.containsKey(api.ownerServiceId)) {
          throw FormatException(
            'Applicatif propriétaire introuvable pour l’API ${api.name} : ${api.ownerServiceId}',
          );
        }
      }
      for (final ev in bc.publishedEvents) {
        if (ev.ownerServiceId != null &&
            !serviceById.containsKey(ev.ownerServiceId)) {
          throw FormatException(
            'Applicatif émetteur introuvable pour l’événement ${ev.name} : ${ev.ownerServiceId}',
          );
        }
      }
    }

    _validateUniqueIds(
      contextMapRelations.map((r) => r.id),
      'relation Context Map',
    );
    for (final rel in contextMapRelations) {
      rel.validate();
      if (!bcById.containsKey(rel.upstreamContextId)) {
        throw FormatException(
          'Bounded Context Upstream introuvable pour la relation ${rel.id} : ${rel.upstreamContextId}',
        );
      }
      if (!bcById.containsKey(rel.downstreamContextId)) {
        throw FormatException(
          'Bounded Context Downstream introuvable pour la relation ${rel.id} : ${rel.downstreamContextId}',
        );
      }
    }

    _validateUniqueIds(
      contextDependencies.map((d) => d.id),
      'dépendance Context Map',
    );
    for (final dep in contextDependencies) {
      dep.validate();
      if (!bcById.containsKey(dep.sourceContextId)) {
        throw FormatException(
          'Bounded Context source introuvable pour la dépendance ${dep.id} : ${dep.sourceContextId}',
        );
      }
      if (dep.sourceServiceId != null &&
          !serviceById.containsKey(dep.sourceServiceId)) {
        throw FormatException(
          'Applicatif source introuvable pour la dépendance ${dep.id} : ${dep.sourceServiceId}',
        );
      }
      if (dep.targetContextId != null &&
          !bcById.containsKey(dep.targetContextId)) {
        throw FormatException(
          'Bounded Context cible introuvable pour la dépendance ${dep.id} : ${dep.targetContextId}',
        );
      }
      if (dep.targetSystemId != null &&
          !serviceById.containsKey(dep.targetSystemId)) {
        throw FormatException(
          'Applicatif cible introuvable pour la dépendance ${dep.id} : ${dep.targetSystemId}',
        );
      }
    }

    _validateUniqueIds(
      enterpriseCapabilities.map((c) => c.id),
      'capability d’entreprise',
    );
    _validateUniqueBy(
      enterpriseCapabilities,
      (c) => c.code.toLowerCase(),
      'Code de capability d’entreprise dupliqué',
    );
    for (final cap in enterpriseCapabilities) {
      cap.validate();
      for (final dId in cap.linkedDomainIds) {
        if (!domainIds.contains(dId)) {
          throw FormatException(
            'Domaine introuvable pour la capability ${cap.code} : $dId',
          );
        }
      }
      for (final bcId in cap.linkedBoundedContextIds) {
        if (!bcById.containsKey(bcId)) {
          throw FormatException(
            'Bounded Context introuvable pour la capability ${cap.code} : $bcId',
          );
        }
      }
    }
    EnterpriseCapability.validateNoCycles(enterpriseCapabilities);
    final capIds = {for (final c in enterpriseCapabilities) c.id};

    _validateUniqueIds(
      businessFunctions.map((f) => f.id),
      'fonction métier',
    );
    _validateUniqueBy(
      businessFunctions,
      (f) => f.code.toLowerCase(),
      'Code de fonction métier dupliqué',
    );
    for (final fn in businessFunctions) {
      fn.validate();
      if (fn.capabilityId != null && !capIds.contains(fn.capabilityId)) {
        throw FormatException(
          'Capability introuvable pour la fonction métier ${fn.code} : ${fn.capabilityId}',
        );
      }
      for (final dId in fn.linkedDomainIds) {
        if (!domainIds.contains(dId)) {
          throw FormatException(
            'Domaine introuvable pour la fonction métier ${fn.code} : $dId',
          );
        }
      }
      for (final bcId in fn.linkedBoundedContextIds) {
        if (!bcById.containsKey(bcId)) {
          throw FormatException(
            'Bounded Context introuvable pour la fonction métier ${fn.code} : $bcId',
          );
        }
      }
    }
    final fnIds = {for (final f in businessFunctions) f.id};

    _validateUniqueIds(products.map((p) => p.id), 'produit');
    _validateUniqueBy(
      products,
      (p) => p.code.toLowerCase(),
      'Code de produit dupliqué',
    );
    for (final prod in products) {
      prod.validate();
      if (prod.businessFunctionId != null &&
          !fnIds.contains(prod.businessFunctionId)) {
        throw FormatException(
          'Fonction métier introuvable pour le produit ${prod.code} : ${prod.businessFunctionId}',
        );
      }
      for (final cId in prod.linkedCapabilityIds) {
        if (!capIds.contains(cId)) {
          throw FormatException(
            'Capability introuvable pour le produit ${prod.code} : $cId',
          );
        }
      }
      for (final dId in prod.linkedDomainIds) {
        if (!domainIds.contains(dId)) {
          throw FormatException(
            'Domaine introuvable pour le produit ${prod.code} : $dId',
          );
        }
      }
      for (final bcId in prod.linkedBoundedContextIds) {
        if (!bcById.containsKey(bcId)) {
          throw FormatException(
            'Bounded Context introuvable pour le produit ${prod.code} : $bcId',
          );
        }
      }
      for (final sysId in prod.linkedSystemIds) {
        if (!serviceById.containsKey(sysId)) {
          throw FormatException(
            'Applicatif introuvable pour le produit ${prod.code} : $sysId',
          );
        }
      }
    }

    _validateUniqueIds(valueStreams.map((v) => v.id), 'Value Stream');
    _validateUniqueBy(
      valueStreams,
      (v) => v.code.toLowerCase(),
      'Code de Value Stream dupliqué',
    );
    for (final vs in valueStreams) {
      vs.validate();
      for (final cId in vs.linkedCapabilityIds) {
        if (!capIds.contains(cId)) {
          throw FormatException(
            'Capability introuvable pour le Value Stream ${vs.code} : $cId',
          );
        }
      }
      for (final bcId in vs.linkedBoundedContextIds) {
        if (!bcById.containsKey(bcId)) {
          throw FormatException(
            'Bounded Context introuvable pour le Value Stream ${vs.code} : $bcId',
          );
        }
      }
      for (final step in vs.steps) {
        if (step.capabilityId != null && !capIds.contains(step.capabilityId)) {
          throw FormatException(
            'Capability introuvable pour l’étape ${step.name} du Value Stream ${vs.code} : ${step.capabilityId}',
          );
        }
        if (step.boundedContextId != null &&
            !bcById.containsKey(step.boundedContextId)) {
          throw FormatException(
            'Bounded Context introuvable pour l’étape ${step.name} du Value Stream ${vs.code} : ${step.boundedContextId}',
          );
        }
      }
    }
    final vsIds = {for (final v in valueStreams) v.id};

    _validateUniqueIds(
      businessProcesses.map((p) => p.id),
      'processus métier',
    );
    _validateUniqueBy(
      businessProcesses,
      (p) => p.code.toLowerCase(),
      'Code de processus métier dupliqué',
    );
    for (final proc in businessProcesses) {
      proc.validate();
      if (proc.valueStreamId != null && !vsIds.contains(proc.valueStreamId)) {
        throw FormatException(
          'Value Stream introuvable pour le processus ${proc.code} : ${proc.valueStreamId}',
        );
      }
      for (final bcId in proc.linkedBoundedContextIds) {
        if (!bcById.containsKey(bcId)) {
          throw FormatException(
            'Bounded Context introuvable pour le processus ${proc.code} : $bcId',
          );
        }
      }
      for (final step in proc.steps) {
        if (step.boundedContextId != null &&
            !bcById.containsKey(step.boundedContextId)) {
          throw FormatException(
            'Bounded Context introuvable pour l’étape ${step.name} du processus ${proc.code} : ${step.boundedContextId}',
          );
        }
        if (step.serviceId != null && !serviceById.containsKey(step.serviceId)) {
          throw FormatException(
            'Applicatif introuvable pour l’étape ${step.name} du processus ${proc.code} : ${step.serviceId}',
          );
        }
      }
    }

    c4Architecture.validate(validBoundedContextIds: bcById.keys.toSet());

    _validateUniqueIds(
      planViewProfiles.map((p) => p.id),
      'profil de vue Plan',
    );
    for (final profile in planViewProfiles) {
      profile.validate();
    }

    _validateUniqueIds(
      contextMapViewProfiles.map((p) => p.id),
      'profil de vue Context Map',
    );
    for (final profile in contextMapViewProfiles) {
      profile.validate();
    }
  }

  static void _validateUniqueIds(Iterable<String> ids, String entity) {
    final seen = <String>{};
    for (final id in ids) {
      if (id.trim().isEmpty || !seen.add(id)) {
        throw FormatException('Identifiant $entity vide ou dupliqué : $id');
      }
    }
  }

  static void _validateUniqueBy<T>(
    Iterable<T> items,
    String Function(T) keyOf,
    String message,
  ) {
    final seen = <String>{};
    for (final item in items) {
      if (!seen.add(keyOf(item))) throw FormatException(message);
    }
  }

  /// Copie modifiée.
  DomainCatalog copyWith({
    List<FunctionalDomain>? domains,
    List<LogicalEnvironment>? environments,
    List<Microservice>? microservices,
    List<ConfigurationEntry>? configurationEntries,
    List<AuditLogEntry>? auditLog,
    List<BuildTechStackProfile>? techStacks,
    List<ValueObjectSpec>? sharedValueObjects,
    List<SpecChatMessage>? sharedValueObjectsChat,
    List<BoundedContext>? boundedContexts,
    List<ContextMapRelation>? contextMapRelations,
    List<ContextDependency>? contextDependencies,
    List<EnterpriseCapability>? enterpriseCapabilities,
    List<BusinessFunctionSpec>? businessFunctions,
    List<ProductSpec>? products,
    List<ValueStreamSpec>? valueStreams,
    List<BusinessProcessSpec>? businessProcesses,
    C4ArchitectureSpec? c4Architecture,
    List<PlanViewProfile>? planViewProfiles,
    List<ContextMapViewProfile>? contextMapViewProfiles,
    List<SpecChatMessage>? architectureChat,
    List<SpecChatMessage>? domainsChat,
    ReverseSpecModerationRegistry? reverseSpecModeration,
    DateTime? updatedAt,
  }) => DomainCatalog(
    domains: domains ?? this.domains,
    environments: environments ?? this.environments,
    microservices: microservices ?? this.microservices,
    configurationEntries: configurationEntries ?? this.configurationEntries,
    auditLog: auditLog ?? this.auditLog,
    techStacks: techStacks ?? this.techStacks,
    sharedValueObjects: sharedValueObjects ?? this.sharedValueObjects,
    sharedValueObjectsChat:
        sharedValueObjectsChat ?? this.sharedValueObjectsChat,
    boundedContexts: boundedContexts ?? this.boundedContexts,
    contextMapRelations: contextMapRelations ?? this.contextMapRelations,
    contextDependencies: contextDependencies ?? this.contextDependencies,
    enterpriseCapabilities:
        enterpriseCapabilities ?? this.enterpriseCapabilities,
    businessFunctions: businessFunctions ?? this.businessFunctions,
    products: products ?? this.products,
    valueStreams: valueStreams ?? this.valueStreams,
    businessProcesses: businessProcesses ?? this.businessProcesses,
    c4Architecture: c4Architecture ?? this.c4Architecture,
    planViewProfiles: planViewProfiles ?? this.planViewProfiles,
    contextMapViewProfiles:
        contextMapViewProfiles ?? this.contextMapViewProfiles,
    architectureChat: architectureChat ?? this.architectureChat,
    domainsChat: domainsChat ?? this.domainsChat,
    reverseSpecModeration:
        reverseSpecModeration ?? this.reverseSpecModeration,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Sérialise le catalogue complet.
  Map<String, Object?> toJson() => <String, Object?>{
    'domains': [for (final item in domains) item.toJson()],
    'environments': [for (final item in environments) item.toJson()],
    'microservices': [for (final item in microservices) item.toJson()],
    'configurationEntries': [
      for (final item in configurationEntries) item.toJson(),
    ],
    'auditLog': [for (final item in auditLog) item.toJson()],
    'techStacks': [for (final item in techStacks) item.toJson()],
    if (sharedValueObjects.isNotEmpty)
      'sharedValueObjects': [
        for (final item in sharedValueObjects) item.toJson(),
      ],
    if (sharedValueObjectsChat.isNotEmpty)
      'sharedValueObjectsChat': [
        for (final msg in sharedValueObjectsChat) msg.toJson(),
      ],
    if (boundedContexts.isNotEmpty)
      'boundedContexts': [for (final item in boundedContexts) item.toJson()],
    if (contextMapRelations.isNotEmpty)
      'contextMapRelations': [
        for (final item in contextMapRelations) item.toJson(),
      ],
    if (contextDependencies.isNotEmpty)
      'contextDependencies': [
        for (final item in contextDependencies) item.toJson(),
      ],
    if (enterpriseCapabilities.isNotEmpty)
      'enterpriseCapabilities': [
        for (final item in enterpriseCapabilities) item.toJson(),
      ],
    if (businessFunctions.isNotEmpty)
      'businessFunctions': [
        for (final item in businessFunctions) item.toJson(),
      ],
    if (products.isNotEmpty)
      'products': [for (final item in products) item.toJson()],
    if (valueStreams.isNotEmpty)
      'valueStreams': [for (final item in valueStreams) item.toJson()],
    if (businessProcesses.isNotEmpty)
      'businessProcesses': [
        for (final item in businessProcesses) item.toJson(),
      ],
    if (!c4Architecture.isEmpty) 'c4Architecture': c4Architecture.toJson(),
    if (planViewProfiles.isNotEmpty)
      'planViewProfiles': [for (final item in planViewProfiles) item.toJson()],
    if (contextMapViewProfiles.isNotEmpty)
      'contextMapViewProfiles': [
        for (final item in contextMapViewProfiles) item.toJson(),
      ],
    if (architectureChat.isNotEmpty)
      'architectureChat': [for (final msg in architectureChat) msg.toJson()],
    if (domainsChat.isNotEmpty)
      'domainsChat': [for (final msg in domainsChat) msg.toJson()],
    if (reverseSpecModeration.isNotEmpty)
      'reverseSpecModeration': reverseSpecModeration.toJson(),
    if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
  };

  /// Désérialise et valide le catalogue.
  factory DomainCatalog.fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('Catalogue de domaines invalide.');
    final date = raw['updatedAt'] is String
        ? DateTime.tryParse(raw['updatedAt'] as String)
        : null;
    final parsedTechStacks = raw.containsKey('techStacks') && raw['techStacks'] is List
        ? <BuildTechStackProfile>[
            for (final item in raw['techStacks'] as List)
              BuildTechStackProfile.fromJson(item),
          ]
        : null;
    final rawSharedVos = raw['sharedValueObjects'];
    final rawSharedVoChat = raw['sharedValueObjectsChat'];
    final rawBoundedContexts = raw['boundedContexts'];
    final rawRelations = raw['contextMapRelations'];
    final rawDependencies = raw['contextDependencies'];
    final rawEnterpriseCapabilities = raw['enterpriseCapabilities'];
    final rawBusinessFunctions = raw['businessFunctions'];
    final rawProducts = raw['products'];
    final rawValueStreams = raw['valueStreams'];
    final rawBusinessProcesses = raw['businessProcesses'];
    final rawC4 = raw['c4Architecture'];
    final rawPlanProfiles = raw['planViewProfiles'];
    final rawContextMapProfiles = raw['contextMapViewProfiles'];
    final rawArchChat = raw['architectureChat'];
    final rawDomainsChat = raw['domainsChat'];
    final catalog = DomainCatalog(
      domains: [
        if (raw['domains'] is List)
          for (final item in raw['domains'] as List)
            FunctionalDomain.fromJson(item),
      ],
      environments: [
        if (raw['environments'] is List)
          for (final item in raw['environments'] as List)
            LogicalEnvironment.fromJson(item),
      ],
      microservices: [
        if (raw['microservices'] is List)
          for (final item in raw['microservices'] as List)
            Microservice.fromJson(item),
      ],
      configurationEntries: [
        if (raw['configurationEntries'] is List)
          for (final item in raw['configurationEntries'] as List)
            ConfigurationEntry.fromJson(item),
      ],
      auditLog: [
        if (raw['auditLog'] is List)
          for (final item in raw['auditLog'] as List) AuditLogEntry.fromJson(item),
      ],
      techStacks: parsedTechStacks,
      sharedValueObjects: rawSharedVos is List
          ? <ValueObjectSpec>[
              for (final item in rawSharedVos) ValueObjectSpec.fromJson(item),
            ]
          : const <ValueObjectSpec>[],
      sharedValueObjectsChat: rawSharedVoChat is List
          ? <SpecChatMessage>[
              for (final msg in rawSharedVoChat)
                if (msg is Map)
                  SpecChatMessage.fromJson(Map<String, Object?>.from(msg)),
            ]
          : const <SpecChatMessage>[],
      boundedContexts: rawBoundedContexts is List
          ? <BoundedContext>[
              for (final item in rawBoundedContexts)
                BoundedContext.fromJson(item),
            ]
          : const <BoundedContext>[],
      contextMapRelations: rawRelations is List
          ? <ContextMapRelation>[
              for (final item in rawRelations)
                ContextMapRelation.fromJson(item),
            ]
          : const <ContextMapRelation>[],
      contextDependencies: rawDependencies is List
          ? <ContextDependency>[
              for (final item in rawDependencies)
                ContextDependency.fromJson(item),
            ]
          : const <ContextDependency>[],
      enterpriseCapabilities: rawEnterpriseCapabilities is List
          ? <EnterpriseCapability>[
              for (final item in rawEnterpriseCapabilities)
                EnterpriseCapability.fromJson(item),
            ]
          : const <EnterpriseCapability>[],
      businessFunctions: rawBusinessFunctions is List
          ? <BusinessFunctionSpec>[
              for (final item in rawBusinessFunctions)
                BusinessFunctionSpec.fromJson(item),
            ]
          : const <BusinessFunctionSpec>[],
      products: rawProducts is List
          ? <ProductSpec>[
              for (final item in rawProducts) ProductSpec.fromJson(item),
            ]
          : const <ProductSpec>[],
      valueStreams: rawValueStreams is List
          ? <ValueStreamSpec>[
              for (final item in rawValueStreams)
                ValueStreamSpec.fromJson(item),
            ]
          : const <ValueStreamSpec>[],
      businessProcesses: rawBusinessProcesses is List
          ? <BusinessProcessSpec>[
              for (final item in rawBusinessProcesses)
                BusinessProcessSpec.fromJson(item),
            ]
          : const <BusinessProcessSpec>[],
      c4Architecture: rawC4 == null
          ? C4ArchitectureSpec.empty
          : C4ArchitectureSpec.fromJson(rawC4),
      planViewProfiles: rawPlanProfiles is List
          ? <PlanViewProfile>[
              for (final item in rawPlanProfiles)
                PlanViewProfile.fromJson(item),
            ]
          : const <PlanViewProfile>[],
      contextMapViewProfiles: rawContextMapProfiles is List
          ? <ContextMapViewProfile>[
              for (final item in rawContextMapProfiles)
                ContextMapViewProfile.fromJson(item),
            ]
          : const <ContextMapViewProfile>[],
      architectureChat: rawArchChat is List
          ? <SpecChatMessage>[
              for (final msg in rawArchChat)
                if (msg is Map)
                  SpecChatMessage.fromJson(Map<String, Object?>.from(msg)),
            ]
          : const <SpecChatMessage>[],
      domainsChat: rawDomainsChat is List
          ? <SpecChatMessage>[
              for (final msg in rawDomainsChat)
                if (msg is Map)
                  SpecChatMessage.fromJson(Map<String, Object?>.from(msg)),
            ]
          : const <SpecChatMessage>[],
      reverseSpecModeration: ReverseSpecModerationRegistry.fromJson(
        raw['reverseSpecModeration'],
      ),
      updatedAt: date,
    );
    catalog.validate();
    return catalog;
  }
}
