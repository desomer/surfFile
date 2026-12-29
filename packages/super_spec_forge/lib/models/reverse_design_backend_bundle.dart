/// Modèles immuables d'un bundle d'audit **Reverse Design — API Backend**
/// (`index.json`, `value-objects.json`, `models-contracts.json`,
/// `outbound-mapping.json`, `usecases-orchestration.json`,
/// `inbound-endpoints.json`) ([ReverseDesignBackendBundle]).
library;

import 'package:flutter/foundation.dart';

import 'business_object_spec.dart';
import 'business_rule_spec.dart';
import 'domain_catalog.dart';
import 'domain_contracts.dart';
import 'domain_inbound_endpoints.dart';
import 'domain_layer_spec.dart';
import 'domain_outbound_mappings.dart';
import 'reverse_spec_moderation.dart';
import 'usecase_orchestration_spec.dart';
import 'value_object_spec.dart';

/// Gravité d'un diagnostic issu de la validation d'un bundle Reverse Design.
enum ReverseDesignValidationSeverity {
  /// Erreur bloquante devant empêcher l'enregistrement.
  error,

  /// Avertissement non bloquant (ex. relation redondante fusionnée).
  warning,
}

/// Catégorie d'un contrôle effectué avant enregistrement d'un bundle Reverse Design.
enum ReverseDesignValidationCategory {
  /// Version de schéma (`schemaVersion`) manquante ou non supportée.
  schemaVersion,

  /// Doublon d'identifiant, de nom d'attribut/relation ou collision de cibles.
  duplicate,

  /// Référence non résolue vers un contrat, un Value Object, un UC ou une Saga.
  reference,

  /// Cycle dans la chaîne d'héritage (`extends`).
  circularInheritance,

  /// Clé JSON inconnue dans un fichier ou un objet du bundle.
  unknownKey,

  /// Écart entre les compteurs déclarés dans `manifest.counts` et le contenu réel.
  manifestCount,

  /// Normalisation automatique appliquée à un contrat (ex. relation redondante).
  contractNormalization,

  /// Erreur de syntaxe DSL ou de structure JSON.
  syntax,
}

/// Diagnostic unitaire localisé par son chemin JSON dans un bundle Reverse Design.
@immutable
class ReverseDesignValidationIssue {
  /// Crée un diagnostic de validation.
  const ReverseDesignValidationIssue({
    required this.severity,
    required this.category,
    required this.path,
    required this.message,
    this.unresolvedTargetName,
    this.referenceKind,
  });

  /// Gravité (`error` ou `warning`).
  final ReverseDesignValidationSeverity severity;

  /// Catégorie du contrôle.
  final ReverseDesignValidationCategory category;

  /// Chemin JSON précis de l'anomalie (ex. `models-contracts.json#/contracts[0]/relations[1]`).
  final String path;

  /// Message explicatif destiné à l'utilisateur.
  final String message;

  /// Nom technique ciblé lorsque [category] vaut [ReverseDesignValidationCategory.reference].
  final String? unresolvedTargetName;

  /// Nature de la référence (`contract`, `valueObject`, `contractOrValueObject`, `useCase`, `saga`).
  final String? referenceKind;

  /// Indique si ce diagnostic est bloquant.
  bool get isError => severity == ReverseDesignValidationSeverity.error;

  /// Copie modifiée.
  ReverseDesignValidationIssue copyWith({
    ReverseDesignValidationSeverity? severity,
  }) => ReverseDesignValidationIssue(
    severity: severity ?? this.severity,
    category: category,
    path: path,
    message: message,
    unresolvedTargetName: unresolvedTargetName,
    referenceKind: referenceKind,
  );

  /// Représentation texte incluant le chemin.
  String format() => '[$path] $message';
}

/// Rapport consolidé de validation d'un [ReverseDesignBackendBundle].
@immutable
class ReverseDesignValidationReport {
  /// Crée un rapport de validation immuable.
  ReverseDesignValidationReport({
    List<ReverseDesignValidationIssue> issues =
        const <ReverseDesignValidationIssue>[],
  }) : issues = List<ReverseDesignValidationIssue>.unmodifiable(issues);

  /// Rapport vide sans anomalie.
  static final ReverseDesignValidationReport empty =
      ReverseDesignValidationReport();

  /// Ensemble des diagnostics collectés (erreurs et avertissements).
  final List<ReverseDesignValidationIssue> issues;

  /// Diagnostics bloquants uniquement.
  List<ReverseDesignValidationIssue> get errors => List.unmodifiable([
    for (final issue in issues)
      if (issue.isError) issue,
  ]);

  /// Avertissements non bloquants uniquement.
  List<ReverseDesignValidationIssue> get warnings => List.unmodifiable([
    for (final issue in issues)
      if (!issue.isError) issue,
  ]);

  /// Vrai si au moins une erreur bloquante a été relevée.
  bool get hasErrors => issues.any((i) => i.isError);

  /// Vrai si aucune erreur bloquante n'a été relevée.
  bool get isValid => !hasErrors;

  /// Fusionne deux rapports de validation en conservant tous les diagnostics.
  ReverseDesignValidationReport merge(ReverseDesignValidationReport other) {
    if (other.issues.isEmpty) return this;
    if (issues.isEmpty) return other;
    return ReverseDesignValidationReport(
      issues: <ReverseDesignValidationIssue>[...issues, ...other.issues],
    );
  }

  /// Formate toutes les erreurs bloquantes avec leur chemin en une seule chaîne.
  String formatAllErrors() => [
    for (final err in errors) err.format(),
  ].join('\n');
}

/// Métadonnées de provenance (`assessment` + `evidenceRefs`) extraites par
/// l'audit Reverse Design pour un artefact (ex. Use Case CQRS ou Saga).
@immutable
class ReverseDesignArtifactProvenance {
  /// Crée une fiche de provenance immuable.
  ReverseDesignArtifactProvenance({
    this.assessment = ReverseSpecAssessment.observed,
    List<String> evidenceRefs = const <String>[],
  }) : evidenceRefs = List<String>.unmodifiable(evidenceRefs);

  /// Niveau de certitude de l'audit (`observed`, `inferred`, `documentedOnly`).
  final ReverseSpecAssessment assessment;

  /// Références de preuves source (`fichier:lignes` ou symbole).
  final List<String> evidenceRefs;
}

/// Métadonnées globales d'un audit Reverse Design API Backend.
@immutable
class ReverseDesignBackendAuditMeta {
  /// Crée les métadonnées d'audit.
  const ReverseDesignBackendAuditMeta({
    this.repository = '',
    this.revision = '',
    this.generatedAt = '',
    this.status = 'complete',
    this.detectedTechStack = '',
    this.detectedArchitecture = '',
    this.suggestedDomainName = '',
    this.suggestedDomainCode = '',
    this.summary = '',
    this.nextSteps = const <String>[],
  });

  /// Nom ou chemin du dépôt audité.
  final String repository;

  /// Branche / commit inspecté.
  final String revision;

  /// Horodatage ISO-8601 de génération.
  final String generatedAt;

  /// Statut global de l'audit (`complete` ou `partial`).
  final String status;

  /// Stack technique backend détectée (ex. `TypeScript / NestJS / Prisma`).
  final String detectedTechStack;

  /// Style d'architecture détecté (ex. `Architecture Hexagonale`).
  final String detectedArchitecture;

  /// Nom de domaine applicatif suggéré par l'audit.
  final String suggestedDomainName;

  /// Code kebab-case de domaine applicatif suggéré par l'audit.
  final String suggestedDomainCode;

  /// Synthèse factuelle de l'audit.
  final String summary;

  /// Prochaines étapes conseillées si l'audit est partiel.
  final List<String> nextSteps;
}

/// Service backend recensé dans `index.json`.
@immutable
class ReverseDesignBackendServiceInfo {
  /// Crée une fiche de service backend détecté.
  const ReverseDesignBackendServiceInfo({
    required this.serviceCode,
    required this.name,
    this.kind = DomainSystemKind.microservice,
    this.description = '',
    this.baseUrl = '',
  });

  /// Code technique du service (kebab-case).
  final String serviceCode;

  /// Nom lisible du service.
  final String name;

  /// Catégorie d'urbanisme (`microservice`, `monolith`, `bff`…).
  final DomainSystemKind kind;

  /// Description de responsabilité.
  final String description;

  /// Préfixe ou URL de base détectée (ex. `/api/v1`).
  final String baseUrl;
}

/// Question ouverte consignée pendant l'audit Reverse Design Backend.
@immutable
class ReverseDesignBackendOpenQuestion {
  /// Crée une question ouverte.
  const ReverseDesignBackendOpenQuestion({
    required this.id,
    required this.question,
    this.impact = '',
    this.context = '',
    this.evidenceRefs = const <String>[],
  });

  /// Identifiant stable de la question.
  final String id;

  /// Intitulé de la question.
  final String question;

  /// Impact sur le design.
  final String impact;

  /// Fichier ou module concerné.
  final String context;

  /// Références de preuves source.
  final List<String> evidenceRefs;
}

/// Entrée de Value Object issue de `value-objects.json` avec sa portée cible.
@immutable
class ReverseDesignBackendValueObjectEntry {
  /// Crée une entrée de Value Object à importer.
  const ReverseDesignBackendValueObjectEntry({
    required this.spec,
    this.scope = ValueObjectScope.domain,
    this.assessment = ReverseSpecAssessment.observed,
    this.evidenceRefs = const <String>[],
  });

  /// Spécification validée du Value Object.
  final ValueObjectSpec spec;

  /// Portée cible (`shared` pour Shared Kernel, `domain` pour le domaine applicatif).
  final ValueObjectScope scope;

  /// Niveau de certitude issu de l'audit source.
  final ReverseSpecAssessment assessment;

  /// Références de fichiers source prouvant ce Value Object.
  final List<String> evidenceRefs;
}

/// Entrée de contrat / modèle issue de `models-contracts.json`.
@immutable
class ReverseDesignBackendContractEntry {
  /// Crée une entrée de modèle / DTO / message à importer dans « Modèles & Contrats ».
  ReverseDesignBackendContractEntry({
    required this.group,
    required this.contractType,
    required this.technicalName,
    required this.title,
    this.version = '0.0.1',
    required this.object,
    this.domainLayer,
    this.assessment = ReverseSpecAssessment.observed,
    List<BusinessRuleSpec> businessRules = const <BusinessRuleSpec>[],
    List<String> evidenceRefs = const <String>[],
  }) : businessRules = List<BusinessRuleSpec>.unmodifiable(businessRules),
       evidenceRefs = List<String>.unmodifiable(evidenceRefs);

  /// Rubrique cible dans le DSL (`models`, `components`, `dto`, `message`…).
  final String group;

  /// Type DSL parmi [DomainContracts.types] (`model`, `part`, `createxdto`…).
  final String contractType;

  /// Nom technique PascalCase ASCII (ex. `Order`, `CreateOrderDto`).
  final String technicalName;

  /// Libellé métier en français.
  final String title;

  /// Version sémantique `x.y.z`.
  final String version;

  /// Définition complète des attributs, relations et cycle de vie.
  final BusinessObjectSpec object;

  /// Spécification optionnelle de la couche Domain Hexagonale (pour `model`/`part`).
  final HexagonalDomainLayerSpec? domainLayer;

  /// Niveau de certitude issu de l'audit source.
  final ReverseSpecAssessment assessment;

  /// Règles de gestion (`RG-xxx`) rattachées à ce modèle.
  final List<BusinessRuleSpec> businessRules;

  /// Preuves source associées.
  final List<String> evidenceRefs;

  /// Même entrée portant un autre nom et la définition [object].
  ReverseDesignBackendContractEntry withObject({
    required String technicalName,
    required BusinessObjectSpec object,
  }) => ReverseDesignBackendContractEntry(
    group: group,
    contractType: contractType,
    technicalName: technicalName,
    title: title,
    version: version,
    object: object,
    domainLayer: domainLayer,
    assessment: assessment,
    businessRules: businessRules,
    evidenceRefs: evidenceRefs,
  );

  /// Indique si cette entrée possède une couche Domain Hexagonale non vide.
  bool get hasDomainLayer => domainLayer != null && domainLayer!.isNotEmpty;
}

/// Appel sortant issu de `outbound-mapping.json` (format compatible avec
/// `OutboundMappingsAiAgent.applyPatch`).
@immutable
class ReverseDesignBackendOutboundCallEntry {
  /// Crée une entrée d'appel sortant.
  ReverseDesignBackendOutboundCallEntry({
    required this.group,
    required this.method,
    required this.path,
    this.title = '',
    this.outboundPortName = '',
    this.outboundPortMethod = '',
    this.targetService = '',
    this.mappingsCount = 0,
    this.assessment = ReverseSpecAssessment.observed,
    required Map<String, Object?> rawPatchItem,
    List<String> evidenceRefs = const <String>[],
  }) : rawPatchItem = Map<String, Object?>.unmodifiable(rawPatchItem),
       evidenceRefs = List<String>.unmodifiable(evidenceRefs);

  /// Rubrique / système cible dans le DSL (ex. `stripe`, `events`).
  final String group;

  /// Méthode HTTP (`GET`..`OPTIONS`) ou opération AsyncAPI sortante (`PUBLISH`/`SEND`).
  final String method;

  /// Chemin URL ou canal AsyncAPI.
  final String path;

  /// Titre lisible de l'appel.
  final String title;

  /// Nom du port sortant Hexagonal.
  final String outboundPortName;

  /// Méthode du port sortant.
  final String outboundPortMethod;

  /// Code ou nom du système externe ciblé.
  final String targetService;

  /// Nombre total de règles ACL (`requestMappings` + `responseMappings` + `errorMappings`).
  final int mappingsCount;

  /// Niveau de certitude issu de l'audit source.
  final ReverseSpecAssessment assessment;

  /// Objet JSON prêt à être fusionné via `OutboundMappingsAiAgent.applyPatch`.
  final Map<String, Object?> rawPatchItem;

  /// Preuves source associées.
  final List<String> evidenceRefs;

  /// Même appel, avec [item] comme objet à fusionner.
  ReverseDesignBackendOutboundCallEntry withRawPatchItem(
    Map<String, Object?> item,
  ) => ReverseDesignBackendOutboundCallEntry(
    group: group,
    method: method,
    path: path,
    title: title,
    outboundPortName: outboundPortName,
    outboundPortMethod: outboundPortMethod,
    targetService: targetService,
    mappingsCount: mappingsCount,
    assessment: assessment,
    rawPatchItem: item,
    evidenceRefs: evidenceRefs,
  );

  /// Indique s'il s'agit d'une publication AsyncAPI sortante (`PUBLISH` / `SEND`).
  bool get isAsync => DomainOutboundMappings.asyncMethods.contains(method);

  /// Indique s'il s'agit d'un appel GraphQL sortant (`QUERY` / `MUTATION` / `SUBSCRIPTION`).
  bool get isGraphQl => DomainOutboundMappings.graphqlMethods.contains(method);
}

/// Point d'entrée entrant issu de `inbound-endpoints.json` (format compatible
/// avec `InboundEndpointsAiAgent.applyPatch`).
@immutable
class ReverseDesignBackendInboundEndpointEntry {
  /// Crée une entrée de point d'entrée entrant.
  ReverseDesignBackendInboundEndpointEntry({
    required this.group,
    required this.method,
    required this.path,
    this.title = '',
    this.operationId = '',
    this.security = '',
    this.assessment = ReverseSpecAssessment.observed,
    required Map<String, Object?> rawPatchItem,
    List<String> evidenceRefs = const <String>[],
  }) : rawPatchItem = Map<String, Object?>.unmodifiable(rawPatchItem),
       evidenceRefs = List<String>.unmodifiable(evidenceRefs);

  /// Rubrique / contrôleur dans le DSL (ex. `orders`, `events`).
  final String group;

  /// Méthode HTTP (`GET`..`OPTIONS`) ou consommateur AsyncAPI (`SUBSCRIBE`/`RECEIVE`).
  final String method;

  /// Chemin URL ou canal AsyncAPI.
  final String path;

  /// Résumé court de la route ou du canal.
  final String title;

  /// Identifiant d'opération OpenAPI.
  final String operationId;

  /// Schéma de sécurité (`bearerAuth`, `public`, etc.).
  final String security;

  /// Niveau de certitude issu de l'audit source.
  final ReverseSpecAssessment assessment;

  /// Objet JSON prêt à être fusionné via `InboundEndpointsAiAgent.applyPatch`.
  final Map<String, Object?> rawPatchItem;

  /// Preuves source associées.
  final List<String> evidenceRefs;

  /// Même point d'entrée, avec [item] comme objet à fusionner.
  ReverseDesignBackendInboundEndpointEntry withRawPatchItem(
    Map<String, Object?> item,
  ) => ReverseDesignBackendInboundEndpointEntry(
    group: group,
    method: method,
    path: path,
    title: title,
    operationId: operationId,
    security: security,
    assessment: assessment,
    rawPatchItem: item,
    evidenceRefs: evidenceRefs,
  );

  /// Indique s'il s'agit d'un consommateur AsyncAPI entrant (`SUBSCRIBE`/`RECEIVE`).
  bool get isAsync => DomainInboundEndpoints.asyncMethods.contains(method);

  /// Indique s'il s'agit d'une opération GraphQL entrante (`QUERY`/`MUTATION`/`SUBSCRIPTION`).
  bool get isGraphQl => DomainInboundEndpoints.graphqlMethods.contains(method);
}

/// Bundle complet chargé pour le wizard **Reverse Design — API Backend**,
/// structuré selon les 5 assistants backend cibles.
@immutable
class ReverseDesignBackendBundle {
  /// Crée un bundle Reverse Design Backend immuable.
  ReverseDesignBackendBundle({
    required this.sourceLocation,
    required this.audit,
    List<ReverseDesignBackendServiceInfo> services =
        const <ReverseDesignBackendServiceInfo>[],
    List<ReverseDesignBackendValueObjectEntry> valueObjects =
        const <ReverseDesignBackendValueObjectEntry>[],
    List<ReverseDesignBackendContractEntry> contracts =
        const <ReverseDesignBackendContractEntry>[],
    List<ReverseDesignBackendOutboundCallEntry> outboundCalls =
        const <ReverseDesignBackendOutboundCallEntry>[],
    UseCaseOrchestrationSpec? orchestration,
    Map<String, ReverseDesignArtifactProvenance> useCaseProvenanceById =
        const <String, ReverseDesignArtifactProvenance>{},
    Map<String, List<String>> useCaseApplicationFunctionCodesById =
        const <String, List<String>>{},
    Map<String, ReverseDesignArtifactProvenance> sagaProvenanceById =
        const <String, ReverseDesignArtifactProvenance>{},
    List<ReverseDesignBackendInboundEndpointEntry> inboundEndpoints =
        const <ReverseDesignBackendInboundEndpointEntry>[],
    List<ReverseDesignBackendOpenQuestion> openQuestions =
        const <ReverseDesignBackendOpenQuestion>[],
    List<String> warnings = const <String>[],
    ReverseDesignValidationReport? validationReport,
  }) : services = List<ReverseDesignBackendServiceInfo>.unmodifiable(services),
       valueObjects = List<ReverseDesignBackendValueObjectEntry>.unmodifiable(
         valueObjects,
       ),
       contracts = List<ReverseDesignBackendContractEntry>.unmodifiable(
         contracts,
       ),
       outboundCalls = List<ReverseDesignBackendOutboundCallEntry>.unmodifiable(
         outboundCalls,
       ),
       orchestration = orchestration ?? UseCaseOrchestrationSpec.empty,
       useCaseProvenanceById =
           Map<String, ReverseDesignArtifactProvenance>.unmodifiable(
             useCaseProvenanceById,
           ),
       useCaseApplicationFunctionCodesById =
           Map<String, List<String>>.unmodifiable({
             for (final entry in useCaseApplicationFunctionCodesById.entries)
               entry.key: List<String>.unmodifiable(entry.value),
           }),
       sagaProvenanceById =
           Map<String, ReverseDesignArtifactProvenance>.unmodifiable(
             sagaProvenanceById,
           ),
       inboundEndpoints =
           List<ReverseDesignBackendInboundEndpointEntry>.unmodifiable(
             inboundEndpoints,
           ),
       openQuestions = List<ReverseDesignBackendOpenQuestion>.unmodifiable(
         openQuestions,
       ),
       warnings = List<String>.unmodifiable(warnings),
       validationReport = validationReport ?? ReverseDesignValidationReport.empty;

  /// Même audit, avec d'autres contrats, cas d'usage et routes.
  ReverseDesignBackendBundle withContent({
    required List<ReverseDesignBackendContractEntry> contracts,
    required UseCaseOrchestrationSpec orchestration,
    required List<ReverseDesignBackendOutboundCallEntry> outboundCalls,
    required List<ReverseDesignBackendInboundEndpointEntry> inboundEndpoints,
  }) => ReverseDesignBackendBundle(
    sourceLocation: sourceLocation,
    audit: audit,
    services: services,
    valueObjects: valueObjects,
    contracts: contracts,
    outboundCalls: outboundCalls,
    orchestration: orchestration,
    useCaseProvenanceById: useCaseProvenanceById,
    useCaseApplicationFunctionCodesById: useCaseApplicationFunctionCodesById,
    sagaProvenanceById: sagaProvenanceById,
    inboundEndpoints: inboundEndpoints,
    openQuestions: openQuestions,
    warnings: warnings,
    validationReport: validationReport,
  );

  /// Chemin du dossier ou libellé de provenance des fichiers JSON.
  final String sourceLocation;

  /// Métadonnées globales de l'audit.
  final ReverseDesignBackendAuditMeta audit;

  /// Services backend détectés.
  final List<ReverseDesignBackendServiceInfo> services;

  /// 1. Catalogue des Value Objects (Shared Kernel & Domaine).
  final List<ReverseDesignBackendValueObjectEntry> valueObjects;

  /// 2. Modèles & Contrats (avec attributs, relations, RG & couche Domain).
  final List<ReverseDesignBackendContractEntry> contracts;

  /// 3. Mapping sortant (appels REST externes & publications AsyncAPI + ACL).
  final List<ReverseDesignBackendOutboundCallEntry> outboundCalls;

  /// 4. Cas d'usage & orchestration (Cartographie, Use Cases CQRS & Sagas).
  final UseCaseOrchestrationSpec orchestration;

  /// Provenance (`assessment` + `evidenceRefs`) indexée par `ApplicationUseCaseSpec.id`.
  final Map<String, ReverseDesignArtifactProvenance> useCaseProvenanceById;

  /// Codes de fonctions/sous-fonctions applicatives (`applicationFunctionCodes`)
  /// déclarés par chaque Use Case, indexés par `ApplicationUseCaseSpec.id`.
  final Map<String, List<String>> useCaseApplicationFunctionCodesById;

  /// Provenance (`assessment` + `evidenceRefs`) indexée par `OrchestrationSagaSpec.id`.
  final Map<String, ReverseDesignArtifactProvenance> sagaProvenanceById;

  /// 5. Points d'entrée entrants (Routes REST & consommateurs AsyncAPI).
  final List<ReverseDesignBackendInboundEndpointEntry> inboundEndpoints;

  /// Questions ouvertes consignées par l'audit.
  final List<ReverseDesignBackendOpenQuestion> openQuestions;

  /// Avertissements non bloquants émis au chargement.
  final List<String> warnings;

  /// Rapport complet de validation (erreurs bloquantes et avertissements localisés).
  final ReverseDesignValidationReport validationReport;

  /// Nombre de Value Objects Shared Kernel.
  int get sharedValueObjectsCount =>
      valueObjects.where((v) => v.scope == ValueObjectScope.shared).length;

  /// Nombre de Value Objects spécifiques au domaine.
  int get domainValueObjectsCount =>
      valueObjects.where((v) => v.scope == ValueObjectScope.domain).length;

  /// Nombre de contrats ayant une couche Domain Hexagonale renseignée.
  int get domainLayersCount => contracts.where((c) => c.hasDomainLayer).length;

  /// Nombre total de règles de gestion attachées aux contrats.
  int get businessRulesCount => contracts.fold<int>(
    0,
    (sum, entry) => sum + entry.businessRules.length,
  );

  /// Nombre total de règles de mapping ACL sur les appels sortants.
  int get outboundMappingsRulesCount => outboundCalls.fold<int>(
    0,
    (sum, call) => sum + call.mappingsCount,
  );

  /// Nombre d'endpoints entrants REST (hors AsyncAPI et GraphQL).
  int get inboundRestCount =>
      inboundEndpoints.where((e) => !e.isAsync && !e.isGraphQl).length;

  /// Nombre d'opérations entrantes GraphQL (`QUERY`/`MUTATION`/`SUBSCRIPTION`).
  int get inboundGraphQlCount =>
      inboundEndpoints.where((e) => e.isGraphQl).length;

  /// Nombre de canaux entrants AsyncAPI (`SUBSCRIBE`/`RECEIVE`).
  int get inboundAsyncCount => inboundEndpoints.where((e) => e.isAsync).length;

  /// Nombre d'opérations sortantes GraphQL (`QUERY`/`MUTATION`/`SUBSCRIPTION`).
  int get outboundGraphQlCount =>
      outboundCalls.where((c) => c.isGraphQl).length;

  /// Nombre total d'artefacts importables dans les 5 assistants backend.
  int get totalArtifactsCount =>
      valueObjects.length +
      contracts.length +
      outboundCalls.length +
      orchestration.useCases.length +
      orchestration.sagas.length +
      inboundEndpoints.length;

  /// Indique si le bundle contient au moins un artefact exploitable.
  bool get isEmpty => totalArtifactsCount == 0;
}
