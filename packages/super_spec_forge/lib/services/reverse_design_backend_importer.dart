/// Service pur d'import d'un [ReverseDesignBackendBundle] dans le [DomainCatalog]
/// de l'espace Design afin de pré-remplir les 5 assistants backend :
/// 1. Catalogue des Value Objects (Shared Kernel & Domaine applicatif),
/// 2. Modèles & Contrats (DSL YAML, attributs, relations, RG & couche Domain Hexagonale),
/// 3. Mapping sortant (appels REST externes, publications AsyncAPI & règles ACL),
/// 4. Cas d'usage & orchestration (cartographie, Use Cases CQRS & Sagas Mermaid),
/// 5. Points d'entrée entrants (routes REST OpenAPI & consommateurs AsyncAPI)
/// ([ReverseDesignBackendImporter]).
library;

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../ai/inbound_endpoints_ai.dart';
import '../ai/outbound_mappings_ai.dart';
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_layer_spec.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/usecase_orchestration_spec.dart';
import '../models/value_object_spec.dart';
import 'contract_rename_service.dart';
import 'reverse_kept_difference.dart';
import 'reverse_spec_feature_merger.dart';
import 'reverse_spec_project_importer.dart';
import 'spec_design_promoter.dart';

/// Stratégie de résolution de conflit lorsqu'un artefact backend de même nom
/// technique ou signature existe déjà dans le domaine cible.
enum ReverseDesignConflictStrategy {
  /// Préserve intégralement les éléments déjà présents et n'ajoute que les nouveaux.
  skipExisting(
    'Ignorer existants',
    'Préserve les éléments déjà présents et n’ajoute que les nouveaux.',
  ),

  /// Ajoute les nouveaux éléments et enrichit les existants (attributs, règles,
  /// invariants, scénarios) sans écraser les personnalisations Design.
  smartMerge(
    'Fusion intelligente',
    'Ajoute les nouveaux éléments et enrichit les existants sans écraser vos personnalisations Design.',
  ),

  /// Remplace les éléments existants de même nom technique ou signature.
  overwriteExisting(
    'Remplacer existants',
    'Met à jour les éléments de même nom technique ou signature depuis l’audit.',
  );

  /// Construit une stratégie de résolution de conflit.
  const ReverseDesignConflictStrategy(this.label, this.description);

  /// Libellé court affiché dans l'interface.
  final String label;

  /// Description explicative affichée dans l'interface.
  final String description;
}

/// Conflit unitaire détecté lors de la prévisualisation d'un import Reverse Design.
@immutable
class ReverseDesignConflictItem {
  /// Crée une fiche de conflit unitaire.
  const ReverseDesignConflictItem({
    required this.wizardLabel,
    required this.artifactName,
    this.detail = '',
  });

  /// Nom de l'assistant concerné (ex. `Modèles & Contrats`).
  final String wizardLabel;

  /// Nom technique ou signature en conflit (ex. `Order`, `POST /api/v1/orders`).
  final String artifactName;

  /// Précision facultative sur l'élément existant.
  final String detail;
}

/// Résultat pur de prévisualisation d'un import Reverse Design Backend avant écriture.
@immutable
class ReverseDesignBackendMergePreview {
  /// Crée une prévisualisation de fusion.
  ReverseDesignBackendMergePreview({
    this.valueObjectsToAdd = 0,
    this.valueObjectsConflicting = 0,
    this.contractsToAdd = 0,
    this.contractsConflicting = 0,
    this.useCasesToAdd = 0,
    this.useCasesConflicting = 0,
    this.sagasToAdd = 0,
    this.sagasConflicting = 0,
    this.outboundCallsToAdd = 0,
    this.outboundCallsConflicting = 0,
    this.inboundEndpointsToAdd = 0,
    this.inboundEndpointsConflicting = 0,
    this.servicesToAdd = 0,
    this.specBaselinesMatchable = 0,
    List<ReverseDesignConflictItem> conflicts =
        const <ReverseDesignConflictItem>[],
  }) : conflicts = List<ReverseDesignConflictItem>.unmodifiable(conflicts);

  /// Value Objects nouveaux à ajouter.
  final int valueObjectsToAdd;

  /// Value Objects déjà présents dans le catalogue/domaine.
  final int valueObjectsConflicting;

  /// Contrats nouveaux à ajouter.
  final int contractsToAdd;

  /// Contrats déjà présents dans le domaine.
  final int contractsConflicting;

  /// Use Cases CQRS nouveaux à ajouter.
  final int useCasesToAdd;

  /// Use Cases CQRS déjà présents.
  final int useCasesConflicting;

  /// Sagas nouvelles à ajouter.
  final int sagasToAdd;

  /// Sagas déjà présentes.
  final int sagasConflicting;

  /// Appels sortants nouveaux à ajouter.
  final int outboundCallsToAdd;

  /// Appels sortants déjà présents.
  final int outboundCallsConflicting;

  /// Endpoints entrants nouveaux à ajouter.
  final int inboundEndpointsToAdd;

  /// Endpoints entrants déjà présents.
  final int inboundEndpointsConflicting;

  /// Services backend nouveaux détectés dans `index.json`.
  final int servicesToAdd;

  /// Contrats `model`/`part` pouvant être rattachés automatiquement au projet Spec.
  final int specBaselinesMatchable;

  /// Liste détaillée des conflits détectés.
  final List<ReverseDesignConflictItem> conflicts;

  /// Nombre total de nouveaux artefacts à ajouter.
  int get totalToAdd =>
      valueObjectsToAdd +
      contractsToAdd +
      useCasesToAdd +
      sagasToAdd +
      outboundCallsToAdd +
      inboundEndpointsToAdd;

  /// Nombre total d'artefacts en conflit avec l'existant.
  int get totalConflicts =>
      valueObjectsConflicting +
      contractsConflicting +
      useCasesConflicting +
      sagasConflicting +
      outboundCallsConflicting +
      inboundEndpointsConflicting;
}

/// Options contrôlant l'import d'un [ReverseDesignBackendBundle] dans le
/// catalogue Design.
@immutable
class ReverseDesignBackendImportOptions {
  /// Crée les options d'import Reverse Design Backend.
  const ReverseDesignBackendImportOptions({
    this.targetDomainId,
    this.newDomainName = '',
    this.newDomainCode = '',
    this.targetServiceId,
    this.importValueObjects = true,
    this.importModelsContracts = true,
    this.importOutboundMappings = true,
    this.importUseCaseOrchestration = true,
    this.importInboundEndpoints = true,
    this.overwriteExisting = false,
    this.conflictStrategy,
    this.importDetectedServices = false,
    this.syncOutboundDependencies = false,
    this.linkSpecOriginBaselines = true,
  });

  /// Identifiant du domaine applicatif existant à enrichir (`null` = créer un nouveau domaine).
  final String? targetDomainId;

  /// Nom du nouveau domaine applicatif lorsque [targetDomainId] est `null`.
  final String newDomainName;

  /// Code kebab-case optionnel du nouveau domaine applicatif.
  final String newDomainCode;

  /// Identifiant optionnel d'un service backend (`Microservice.id`) auquel
  /// rattacher les artefacts importés (`null` = partagé sur tout le domaine).
  final String? targetServiceId;

  /// Pré-remplir le « Catalogue des Value Objects ».
  final bool importValueObjects;

  /// Pré-remplir « Modèles & Contrats » (dont la couche Domain Hexagonale et les RG).
  final bool importModelsContracts;

  /// Pré-remplir « Mapping sortant ».
  final bool importOutboundMappings;

  /// Pré-remplir « Cas d’usage & orchestration ».
  final bool importUseCaseOrchestration;

  /// Pré-remplir « Points d’entrée entrants ».
  final bool importInboundEndpoints;

  /// Rétrocompatible : si `true` et [conflictStrategy] est `null`, équivaut à
  /// [ReverseDesignConflictStrategy.overwriteExisting].
  final bool overwriteExisting;

  /// Stratégie explicite de résolution des conflits (`skipExisting`, `smartMerge`, `overwriteExisting`).
  final ReverseDesignConflictStrategy? conflictStrategy;

  /// Importe `bundle.services` dans `DomainCatalog.microservices` et rattache
  /// automatiquement les artefacts si un unique service est détecté sans [targetServiceId].
  final bool importDetectedServices;

  /// Crée les systèmes externes et `ContextDependency` correspondants dans la
  /// Context Map à partir des appels `outbound-mapping.json`.
  final bool syncOutboundDependencies;

  /// Rattache automatiquement `ContractDetails.specOrigin` (`SpecOriginBaseline`)
  /// aux objets métier correspondants du projet Spec de référence lorsqu'il est fourni.
  final bool linkSpecOriginBaselines;

  /// Stratégie effective de résolution des conflits.
  ReverseDesignConflictStrategy get effectiveConflictStrategy =>
      conflictStrategy ??
      (overwriteExisting
          ? ReverseDesignConflictStrategy.overwriteExisting
          : ReverseDesignConflictStrategy.skipExisting);

  /// Vrai si au moins un des 5 assistants est sélectionné pour l'import.
  bool get hasAnySelectedWizard =>
      importValueObjects ||
      importModelsContracts ||
      importOutboundMappings ||
      importUseCaseOrchestration ||
      importInboundEndpoints;

  /// Copie modifiée.
  ReverseDesignBackendImportOptions copyWith({
    String? targetDomainId,
    bool clearTargetDomainId = false,
    String? newDomainName,
    String? newDomainCode,
    String? targetServiceId,
    bool clearTargetServiceId = false,
    bool? importValueObjects,
    bool? importModelsContracts,
    bool? importOutboundMappings,
    bool? importUseCaseOrchestration,
    bool? importInboundEndpoints,
    bool? overwriteExisting,
    ReverseDesignConflictStrategy? conflictStrategy,
    bool clearConflictStrategy = false,
    bool? importDetectedServices,
    bool? syncOutboundDependencies,
    bool? linkSpecOriginBaselines,
  }) => ReverseDesignBackendImportOptions(
    targetDomainId: clearTargetDomainId
        ? null
        : (targetDomainId ?? this.targetDomainId),
    newDomainName: newDomainName ?? this.newDomainName,
    newDomainCode: newDomainCode ?? this.newDomainCode,
    targetServiceId: clearTargetServiceId
        ? null
        : (targetServiceId ?? this.targetServiceId),
    importValueObjects: importValueObjects ?? this.importValueObjects,
    importModelsContracts: importModelsContracts ?? this.importModelsContracts,
    importOutboundMappings:
        importOutboundMappings ?? this.importOutboundMappings,
    importUseCaseOrchestration:
        importUseCaseOrchestration ?? this.importUseCaseOrchestration,
    importInboundEndpoints:
        importInboundEndpoints ?? this.importInboundEndpoints,
    overwriteExisting: overwriteExisting ?? this.overwriteExisting,
    conflictStrategy: clearConflictStrategy
        ? null
        : (conflictStrategy ?? this.conflictStrategy),
    importDetectedServices:
        importDetectedServices ?? this.importDetectedServices,
    syncOutboundDependencies:
        syncOutboundDependencies ?? this.syncOutboundDependencies,
    linkSpecOriginBaselines:
        linkSpecOriginBaselines ?? this.linkSpecOriginBaselines,
  );
}

/// Compteurs détaillés des éléments importés dans les 5 assistants backend.
@immutable
class ReverseDesignBackendImportStats {
  /// Crée le bilan chiffré d'un import Reverse Design Backend.
  const ReverseDesignBackendImportStats({
    this.domainCreated = false,
    this.servicesCreated = 0,
    this.sharedValueObjectsImported = 0,
    this.domainValueObjectsImported = 0,
    this.contractsImported = 0,
    this.domainLayersImported = 0,
    this.businessRulesImported = 0,
    this.outboundCallsImported = 0,
    this.outboundMappingsRulesImported = 0,
    this.outboundDependenciesAdded = 0,
    this.useCasesImported = 0,
    this.sagasImported = 0,
    this.cartographyImported = 0,
    this.inboundEndpointsImported = 0,
    this.specBaselinesLinked = 0,
    this.moderationEntriesRecorded = 0,
  });

  /// Indique si un nouveau [FunctionalDomain] a été créé lors de l'import.
  final bool domainCreated;

  /// Nombre de [Microservice] créés depuis `index.json -> services[]` ou systèmes externes.
  final int servicesCreated;

  /// Value Objects importés dans le Shared Kernel.
  final int sharedValueObjectsImported;

  /// Value Objects importés dans le domaine applicatif cible.
  final int domainValueObjectsImported;

  /// Modèles, DTOs, composants et messages importés dans « Modèles & Contrats ».
  final int contractsImported;

  /// Couches Domain Hexagonales renseignées sur les modèles importés.
  final int domainLayersImported;

  /// Règles de gestion (`RG-xxx`) rattachées aux modèles importés.
  final int businessRulesImported;

  /// Appels REST sortants / publications AsyncAPI importés dans « Mapping sortant ».
  final int outboundCallsImported;

  /// Règles de mapping ACL (`requestMappings` + `responseMappings` + `errorMappings`) importées.
  final int outboundMappingsRulesImported;

  /// Dépendances techniques (`ContextDependency`) ajoutées dans la Context Map.
  final int outboundDependenciesAdded;

  /// Cas d'usage CQRS importés dans « Cas d’usage & orchestration ».
  final int useCasesImported;

  /// Sagas importées dans « Cas d’usage & orchestration ».
  final int sagasImported;

  /// Fiches de cartographie Bounded Context importées.
  final int cartographyImported;

  /// Routes REST / canaux AsyncAPI importés dans « Points d’entrée entrants ».
  final int inboundEndpointsImported;

  /// Nombre de contrats `model`/`part` rattachés automatiquement à un objet Spec (`SpecOriginBaseline`).
  final int specBaselinesLinked;

  /// Nombre d'entrées de modération enregistrées (`origin: reverseDesign`).
  final int moderationEntriesRecorded;

  /// Nombre total de Value Objects importés (Shared Kernel + domaine).
  int get totalValueObjectsImported =>
      sharedValueObjectsImported + domainValueObjectsImported;

  /// Nombre total d'éléments majeurs importés.
  int get totalImported =>
      totalValueObjectsImported +
      contractsImported +
      outboundCallsImported +
      useCasesImported +
      sagasImported +
      inboundEndpointsImported;

  /// Résumé compact lisible dans un bandeau ou un `SnackBar`.
  String formatCompactSummary() {
    final parts = <String>[
      if (servicesCreated > 0) '$servicesCreated service(s)',
      if (contractsImported > 0) '$contractsImported contrat(s)',
      if (totalValueObjectsImported > 0) '$totalValueObjectsImported VO',
      if (outboundCallsImported > 0) '$outboundCallsImported appel(s) sortant(s)',
      if (outboundDependenciesAdded > 0)
        '$outboundDependenciesAdded dépendance(s) Context Map',
      if (useCasesImported > 0 || sagasImported > 0)
        '$useCasesImported UC${sagasImported > 0 ? ' · $sagasImported saga(s)' : ''}',
      if (inboundEndpointsImported > 0)
        '$inboundEndpointsImported endpoint(s) entrant(s)',
      if (specBaselinesLinked > 0) '$specBaselinesLinked lien(s) Spec',
    ];
    return parts.isEmpty ? 'Aucun nouvel élément importé' : parts.join(' · ');
  }
}

/// Résultat validé d'un import Reverse Design Backend dans le [DomainCatalog].
@immutable
class ReverseDesignBackendImportResult {
  /// Crée un résultat d'import.
  ReverseDesignBackendImportResult({
    required this.catalog,
    required this.domainId,
    required this.domainName,
    this.resolvedServiceId,
    required this.stats,
    List<String> warnings = const <String>[],
    List<ReverseKeptDifference> keptDifferences =
        const <ReverseKeptDifference>[],
  }) : warnings = List<String>.unmodifiable(warnings),
       keptDifferences = List<ReverseKeptDifference>.unmodifiable(
         keptDifferences,
       );

  /// Nouveau [DomainCatalog] validé prêt à être persisté.
  final DomainCatalog catalog;

  /// Identifiant du domaine applicatif cible enrichi ou créé.
  final String domainId;

  /// Nom du domaine applicatif cible.
  final String domainName;

  /// Identifiant du service backend rattaché (explicite ou auto-détecté).
  final String? resolvedServiceId;

  /// Statistiques détaillées de l'import.
  final ReverseDesignBackendImportStats stats;

  /// Avertissements non bloquants rencontrés pendant la fusion.
  final List<String> warnings;

  /// Valeurs que `smartMerge` a laissées telles quelles malgré un audit différent.
  final List<ReverseKeptDifference> keptDifferences;
}

/// Moteur pur de fusion d'un [ReverseDesignBackendBundle] dans [DomainCatalog].
abstract final class ReverseDesignBackendImporter {
  /// Suggère un code domaine kebab-case valide (2 à 64 caractères) à partir d'un nom libre.
  static String suggestDomainCode(
    String rawNameOrCode, {
    Iterable<String> existingCodes = const <String>[],
  }) {
    final folded = BusinessAttribute.foldLatinAccents(rawNameOrCode)
        .toLowerCase();
    var base = folded
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (base.length < 2) base = 'backend-api';
    if (base.length > 56) {
      base = base.substring(0, 56).replaceAll(RegExp(r'-+$'), '');
    }
    final used = <String>{for (final c in existingCodes) c.toLowerCase()};
    if (!used.contains(base)) return base;
    for (var i = 2; i < 1000; i++) {
      final candidate = '$base-$i';
      if (!used.contains(candidate)) return candidate;
    }
    return '$base-${shortid.generate().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '')}';
  }

  /// Calcule sans mutation une prévisualisation des ajouts, conflits et liens
  /// Spec potentiels avant d'exécuter [mergeIntoCatalog].
  static ReverseDesignBackendMergePreview previewMerge({
    required DomainCatalog existing,
    required ReverseDesignBackendBundle bundle,
    required ReverseDesignBackendImportOptions options,
    SpecForgeProject? referenceSpecProject,
  }) {
    final requestedDomainId = options.targetDomainId?.trim();
    final targetDomain =
        (requestedDomainId != null && requestedDomainId.isNotEmpty)
        ? existing.domains.where((d) => d.id == requestedDomainId).firstOrNull
        : null;
    bundle = ContractRenameService.alignBundle(
      bundle,
      domain: targetDomain,
      moderation: existing.reverseSpecModeration,
    ).bundle;

    final conflicts = <ReverseDesignConflictItem>[];

    // Services détectés
    var servicesToAdd = 0;
    if (options.importDetectedServices && bundle.services.isNotEmpty) {
      final existingSvcCodes = <String>{
        for (final s in existing.microservices)
          if (targetDomain == null || s.domainId == targetDomain.id)
            s.serviceCode.toLowerCase(),
      };
      final existingSvcNames = <String>{
        for (final s in existing.microservices)
          if (targetDomain == null || s.domainId == targetDomain.id)
            s.name.trim().toLowerCase(),
      };
      for (final svc in bundle.services) {
        if (!existingSvcCodes.contains(svc.serviceCode.toLowerCase()) &&
            !existingSvcNames.contains(svc.name.trim().toLowerCase())) {
          servicesToAdd++;
        }
      }
    }

    // Value Objects
    var voToAdd = 0;
    var voConflicting = 0;
    if (options.importValueObjects) {
      final sharedTechs = {
        for (final vo in existing.sharedValueObjects)
          vo.technicalName.toLowerCase(),
      };
      final domainTechs = {
        for (final vo in targetDomain?.valueObjects ?? const <ValueObjectSpec>[])
          vo.technicalName.toLowerCase(),
      };
      for (final entry in bundle.valueObjects) {
        final key = entry.spec.technicalName.toLowerCase();
        final exists = entry.scope == ValueObjectScope.shared
            ? sharedTechs.contains(key)
            : domainTechs.contains(key);
        if (exists) {
          voConflicting++;
          conflicts.add(
            ReverseDesignConflictItem(
              wizardLabel: 'Value Objects',
              artifactName: entry.spec.technicalName,
              detail: entry.scope == ValueObjectScope.shared
                  ? 'Shared Kernel'
                  : 'Domaine',
            ),
          );
        } else {
          voToAdd++;
        }
      }
    }

    // Contrats & Modèles + réconciliation Spec
    var contractsToAdd = 0;
    var contractsConflicting = 0;
    var specBaselinesMatchable = 0;
    final specObjectsByTechLower = _indexSpecObjects(referenceSpecProject);
    if (options.importModelsContracts) {
      final contractsDoc = targetDomain?.contracts ?? DomainContracts.empty;
      for (final entry in bundle.contracts) {
        final existingNode = _findContractEntryByTechName(
          contractsDoc,
          entry.technicalName,
        );
        if (existingNode != null) {
          contractsConflicting++;
          conflicts.add(
            ReverseDesignConflictItem(
              wizardLabel: 'Modèles & Contrats',
              artifactName: entry.technicalName,
              detail: existingNode.type,
            ),
          );
          final existingDetail = contractsDoc.details[existingNode.id];
          if (options.linkSpecOriginBaselines &&
              existingDetail?.specOrigin == null &&
              HexagonalDomainLayerSpec.isEligibleType(entry.contractType) &&
              specObjectsByTechLower.containsKey(
                entry.technicalName.toLowerCase(),
              )) {
            specBaselinesMatchable++;
          }
        } else {
          contractsToAdd++;
          if (options.linkSpecOriginBaselines &&
              HexagonalDomainLayerSpec.isEligibleType(entry.contractType) &&
              specObjectsByTechLower.containsKey(
                entry.technicalName.toLowerCase(),
              )) {
            specBaselinesMatchable++;
          }
        }
      }
    }

    // Use Cases & Sagas
    var ucToAdd = 0;
    var ucConflicting = 0;
    var sagasToAdd = 0;
    var sagasConflicting = 0;
    if (options.importUseCaseOrchestration) {
      final orch =
          targetDomain?.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;
      final ucPlan = _alignItems(
        orch.useCases,
        bundle.orchestration.useCases,
        name: (e) => e.name,
        code: (e) => e.code,
      );
      for (final (i, uc) in bundle.orchestration.useCases.indexed) {
        final exists = ucPlan.indexes[i] >= 0;
        if (exists) {
          ucConflicting++;
          conflicts.add(
            ReverseDesignConflictItem(
              wizardLabel: 'Cas d’usage',
              artifactName: uc.code.isNotEmpty ? '${uc.code} · ${uc.name}' : uc.name,
            ),
          );
        } else {
          ucToAdd++;
        }
      }
      final sagaPlan = _alignItems(
        orch.sagas,
        bundle.orchestration.sagas,
        name: (e) => e.name,
        code: (e) => e.code,
      );
      for (final (i, saga) in bundle.orchestration.sagas.indexed) {
        final exists = sagaPlan.indexes[i] >= 0;
        if (exists) {
          sagasConflicting++;
          conflicts.add(
            ReverseDesignConflictItem(
              wizardLabel: 'Sagas',
              artifactName: saga.code.isNotEmpty
                  ? '${saga.code} · ${saga.name}'
                  : saga.name,
            ),
          );
        } else {
          sagasToAdd++;
        }
      }
    }

    // Outbound calls
    var outboundToAdd = 0;
    var outboundConflicting = 0;
    if (options.importOutboundMappings) {
      final outboundDoc =
          targetDomain?.outboundMappings ?? DomainOutboundMappings.empty;
      final existingSigs = <String>{
        for (final call in outboundDoc.calls)
          '${DomainOutboundMappings.methodOf(call)} '
          '${DomainOutboundMappings.openApiPathOf(call)}',
      };
      final seenBundleSigs = <String>{};
      for (final call in bundle.outboundCalls) {
        final sig =
            '${call.method} '
            '${Yaml2JsonSchemasParser.parseEndpointUrl(call.path).openApiPath}';
        if (!seenBundleSigs.add(sig)) continue;
        if (existingSigs.contains(sig)) {
          outboundConflicting++;
          conflicts.add(
            ReverseDesignConflictItem(
              wizardLabel: 'Mapping sortant',
              artifactName: sig,
            ),
          );
        } else {
          outboundToAdd++;
        }
      }
    }

    // Inbound endpoints
    var inboundToAdd = 0;
    var inboundConflicting = 0;
    if (options.importInboundEndpoints) {
      final inboundDoc =
          targetDomain?.inboundEndpoints ?? DomainInboundEndpoints.empty;
      final existingSigs = <String>{
        for (final ep in inboundDoc.endpoints)
          '${DomainInboundEndpoints.methodOf(ep)} '
          '${DomainInboundEndpoints.openApiPathOf(ep)}',
      };
      for (final ep in bundle.inboundEndpoints) {
        final sig =
            '${ep.method} '
            '${Yaml2JsonSchemasParser.parseEndpointUrl(ep.path).openApiPath}';
        if (existingSigs.contains(sig)) {
          inboundConflicting++;
          conflicts.add(
            ReverseDesignConflictItem(
              wizardLabel: 'Points d’entrée entrants',
              artifactName: sig,
            ),
          );
        } else {
          inboundToAdd++;
        }
      }
    }

    return ReverseDesignBackendMergePreview(
      valueObjectsToAdd: voToAdd,
      valueObjectsConflicting: voConflicting,
      contractsToAdd: contractsToAdd,
      contractsConflicting: contractsConflicting,
      useCasesToAdd: ucToAdd,
      useCasesConflicting: ucConflicting,
      sagasToAdd: sagasToAdd,
      sagasConflicting: sagasConflicting,
      outboundCallsToAdd: outboundToAdd,
      outboundCallsConflicting: outboundConflicting,
      inboundEndpointsToAdd: inboundToAdd,
      inboundEndpointsConflicting: inboundConflicting,
      servicesToAdd: servicesToAdd,
      specBaselinesMatchable: specBaselinesMatchable,
      conflicts: conflicts,
    );
  }

  /// Valide un [bundle] avant enregistrement dans [existing] selon [options].
  ///
  /// Collecte en une seule passe toutes les erreurs localisées par leur chemin
  /// (`schemaVersion`, doublons, références non résolues lorsque
  /// [strictReferences] vaut `true`, héritage circulaire, clés inconnues et
  /// compteurs du `manifest`) sans s'arrêter à la première anomalie.
  static ReverseDesignValidationReport validateForImport({
    required DomainCatalog existing,
    required ReverseDesignBackendBundle bundle,
    required ReverseDesignBackendImportOptions options,
    bool strictReferences = true,
  }) {
    final requestedDomainId = options.targetDomainId?.trim();
    final targetDomain =
        (requestedDomainId != null && requestedDomainId.isNotEmpty)
        ? existing.domains.where((d) => d.id == requestedDomainId).firstOrNull
        : null;

    final knownContractsLower = <String>{
      for (final c in bundle.contracts) c.technicalName.toLowerCase(),
      if (targetDomain?.contracts != null)
        for (final group in targetDomain!.contracts!.groups)
          for (final entry in group.children)
            DomainContracts.technicalNameOf(entry).toLowerCase(),
    };
    final knownVosLower = <String>{
      for (final vo in bundle.valueObjects) vo.spec.technicalName.toLowerCase(),
      for (final vo in existing.sharedValueObjects)
        vo.technicalName.toLowerCase(),
      if (targetDomain != null)
        for (final vo in targetDomain.valueObjects)
          vo.technicalName.toLowerCase(),
    };
    final knownUcCodesLower = <String>{
      for (final uc in bundle.orchestration.useCases)
        if (uc.code.trim().isNotEmpty) uc.code.trim().toLowerCase(),
      if (targetDomain?.useCaseOrchestration != null)
        for (final uc in targetDomain!.useCaseOrchestration!.useCases)
          if (uc.code.trim().isNotEmpty) uc.code.trim().toLowerCase(),
    };
    final knownSagaCodesLower = <String>{
      for (final s in bundle.orchestration.sagas)
        if (s.code.trim().isNotEmpty) s.code.trim().toLowerCase(),
      if (targetDomain?.useCaseOrchestration != null)
        for (final s in targetDomain!.useCaseOrchestration!.sagas)
          if (s.code.trim().isNotEmpty) s.code.trim().toLowerCase(),
    };

    bool isResolvedReference(ReverseDesignValidationIssue issue) {
      final target = issue.unresolvedTargetName?.trim().toLowerCase() ?? '';
      if (target.isEmpty) return true;
      return switch (issue.referenceKind) {
        'contract' => knownContractsLower.contains(target),
        'valueObject' => knownVosLower.contains(target),
        'contractOrValueObject' =>
          knownContractsLower.contains(target) ||
              knownVosLower.contains(target),
        'useCase' => knownUcCodesLower.contains(target),
        'saga' => knownSagaCodesLower.contains(target),
        _ => false,
      };
    }

    final issues = <ReverseDesignValidationIssue>[];
    for (final issue in bundle.validationReport.issues) {
      if (issue.category == ReverseDesignValidationCategory.reference) {
        if (isResolvedReference(issue)) continue;
        issues.add(
          strictReferences
              ? issue.copyWith(severity: ReverseDesignValidationSeverity.error)
              : issue,
        );
      } else {
        issues.add(issue);
      }
    }

    // Vérifier aussi les cycles d'héritage qui traverseraient des contrats déjà présents dans le domaine cible.
    if (targetDomain?.contracts != null && bundle.contracts.isNotEmpty) {
      final extendsByTech = <String, String>{};
      final existingContracts = targetDomain!.contracts!;
      for (final group in existingContracts.groups) {
        for (final node in group.children) {
          final obj = existingContracts.objectFor(node);
          final ext = obj.extendsObjectId?.trim();
          if (ext != null && ext.isNotEmpty) {
            final resolvedExtNode = existingContracts.entryById(ext);
            final extTech = resolvedExtNode != null
                ? DomainContracts.technicalNameOf(resolvedExtNode)
                : ext;
            extendsByTech[DomainContracts.technicalNameOf(node).toLowerCase()] =
                extTech.toLowerCase();
          }
        }
      }
      for (var i = 0; i < bundle.contracts.length; i++) {
        final c = bundle.contracts[i];
        final ext = c.object.extendsObjectId?.trim();
        if (ext != null && ext.isNotEmpty) {
          extendsByTech[c.technicalName.toLowerCase()] = ext.toLowerCase();
        } else {
          extendsByTech.remove(c.technicalName.toLowerCase());
        }
      }
      for (var i = 0; i < bundle.contracts.length; i++) {
        final c = bundle.contracts[i];
        final start = c.technicalName.toLowerCase();
        final ext = extendsByTech[start];
        if (ext == null) continue;
        final visited = <String>{start};
        final chain = <String>[c.technicalName];
        var cur = ext;
        while (extendsByTech.containsKey(cur)) {
          chain.add(cur);
          if (!visited.add(cur)) {
            final path = 'models-contracts.json#/contracts[$i]/extends';
            final alreadyReported = issues.any(
              (e) =>
                  e.category ==
                      ReverseDesignValidationCategory.circularInheritance &&
                  e.path == path,
            );
            if (!alreadyReported) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.error,
                  category: ReverseDesignValidationCategory.circularInheritance,
                  path: path,
                  message:
                      'Héritage circulaire détecté avec le domaine cible : ${chain.join(' -> ')}.',
                ),
              );
            }
            break;
          }
          cur = extendsByTech[cur]!;
        }
      }
    }

    return ReverseDesignValidationReport(issues: issues);
  }

  /// Fusionne [bundle] dans [existing] selon [options], dans l'ordre exact des
  /// dépendances entre les 5 assistants backend :
  /// Services détectés → Value Objects → Modèles & Contrats → Cas d'usage &
  /// orchestration → Mapping sortant (+ Context Map opt-in) → Points d'entrée entrants.
  static ReverseDesignBackendImportResult mergeIntoCatalog({
    required DomainCatalog existing,
    required ReverseDesignBackendBundle bundle,
    required ReverseDesignBackendImportOptions options,
    SpecForgeProject? referenceSpecProject,
    DateTime? now,
    bool validateBeforeSave = true,
    bool strictReferences = false,
  }) {
    if (validateBeforeSave) {
      final validationReport = validateForImport(
        existing: existing,
        bundle: bundle,
        options: options,
        strictReferences: strictReferences,
      );
      if (validationReport.hasErrors) {
        throw FormatException(validationReport.formatAllErrors());
      }
    }
    // Un contrat renommé dans le projet reste celui que l'audit décrit.
    final (bundle: aligned, :auditNames) = ContractRenameService.alignBundle(
      bundle,
      domain: existing.domains
          .where((d) => d.id == options.targetDomainId?.trim())
          .firstOrNull,
      moderation: existing.reverseSpecModeration,
    );
    bundle = aligned;
    final timestamp = (now ?? DateTime.now()).toUtc();
    final warnings = <String>[...bundle.warnings];
    final strategy = options.effectiveConflictStrategy;
    final reverseDesignModerationEntries = <ReverseSpecModerationEntry>[];
    final keptDifferences = <ReverseKeptDifference>[];
    void noteKept(
      String artifact,
      Map<String, Object?> kept,
      Map<String, Object?> audit,
    ) => ReverseKeptDifference.collect(
      artifact,
      kept: kept,
      audit: audit,
      out: keptDifferences,
    );

    final overwriting = strategy == ReverseDesignConflictStrategy.overwriteExisting;
    final skippedRejected = <String>[];
    final replacedSchemas = <String>[];
    // Un élément rejeté en modération puis supprimé n'est jamais réintroduit.
    bool isRejected(ReverseSpecArtifactKind kind, String id, String name) {
      final rejected =
          existing.reverseSpecModeration.entryFor(kind, id)?.status ==
          ReverseSpecModerationStatus.rejected;
      if (rejected) skippedRejected.add(name);
      return rejected;
    }

    // 1. Résoudre ou créer le domaine cible.
    var domains = List<FunctionalDomain>.from(existing.domains);
    var microservices = List<Microservice>.from(existing.microservices);
    var boundedContexts = List<BoundedContext>.from(existing.boundedContexts);
    var contextDependencies = List<ContextDependency>.from(
      existing.contextDependencies,
    );
    var domainCreated = false;
    late FunctionalDomain targetDomain;
    int targetIndex;

    final requestedDomainId = options.targetDomainId?.trim();
    if (requestedDomainId != null && requestedDomainId.isNotEmpty) {
      targetIndex = domains.indexWhere((d) => d.id == requestedDomainId);
      if (targetIndex < 0) {
        throw FormatException(
          'Domaine cible introuvable dans le catalogue : $requestedDomainId.',
        );
      }
      targetDomain = domains[targetIndex];
    } else {
      final rawName = options.newDomainName.trim().isNotEmpty
          ? options.newDomainName.trim()
          : (bundle.audit.suggestedDomainName.trim().isNotEmpty
                ? bundle.audit.suggestedDomainName.trim()
                : (bundle.audit.repository.trim().isNotEmpty
                      ? bundle.audit.repository.trim()
                      : 'Backend API'));
      final rawCode = options.newDomainCode.trim().isNotEmpty
          ? options.newDomainCode.trim()
          : (bundle.audit.suggestedDomainCode.trim().isNotEmpty
                ? bundle.audit.suggestedDomainCode.trim()
                : rawName);
      final code = suggestDomainCode(
        rawCode,
        existingCodes: domains.map((d) => d.domainCode),
      );
      final newId = 'dom_${code.replaceAll('-', '_')}_${shortid.generate()}';
      targetDomain = FunctionalDomain(
        id: newId,
        domainCode: code,
        name: rawName,
        description: bundle.audit.summary.trim().isNotEmpty
            ? bundle.audit.summary.trim()
            : 'Domaine initialisé par Reverse Design API Backend.',
      );
      domains.add(targetDomain);
      targetIndex = domains.length - 1;
      domainCreated = true;
    }

    // 1b. Importer `services[]` détectés dans `index.json` (opt-in).
    var servicesCreated = 0;
    var normalizedServiceId =
        (options.targetServiceId == null ||
            options.targetServiceId!.trim().isEmpty)
        ? null
        : options.targetServiceId!.trim();
    if (options.importDetectedServices && bundle.services.isNotEmpty) {
      final resolvedDetectedServiceIds = <String>[];
      final usedSvcCodes = <String>{
        for (final s in microservices)
          if (s.domainId == targetDomain.id) s.serviceCode.toLowerCase(),
      };
      for (final svc in bundle.services) {
        final existingIdx = _findMatchingMicroserviceIndex(
          microservices,
          domainId: targetDomain.id,
          idOrCode: svc.serviceCode,
          name: svc.name,
          crossDomainOffTheShelf: false,
        );
        if (existingIdx >= 0) {
          resolvedDetectedServiceIds.add(microservices[existingIdx].id);
          if (strategy == ReverseDesignConflictStrategy.overwriteExisting ||
              (strategy == ReverseDesignConflictStrategy.smartMerge &&
                  microservices[existingIdx].description.trim().isEmpty &&
                  svc.description.trim().isNotEmpty)) {
            final cur = microservices[existingIdx];
            microservices[existingIdx] = cur.copyWith(
              description: svc.description.trim().isNotEmpty
                  ? svc.description.trim()
                  : cur.description,
              kind: strategy == ReverseDesignConflictStrategy.overwriteExisting
                  ? svc.kind
                  : cur.kind,
            );
            reverseDesignModerationEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: ReverseSpecArtifactKind.system,
                artifactId: cur.id,
                origin: ReverseSpecModerationOrigin.reverseDesign,
                changeKind: ReverseSpecChangeKind.modified,
                assessment: ReverseSpecAssessment.observed,
                sourceContext: targetDomain.name,
              ),
            );
          }
        } else {
          final safeCode = suggestDomainCode(
            svc.serviceCode.isNotEmpty ? svc.serviceCode : svc.name,
            existingCodes: usedSvcCodes,
          );
          usedSvcCodes.add(safeCode.toLowerCase());
          final created = Microservice(
            id: 'svc_${safeCode.replaceAll('-', '_')}_${shortid.generate()}',
            domainId: targetDomain.id,
            serviceCode: safeCode,
            name: svc.name.trim().isEmpty ? safeCode : svc.name.trim(),
            kind: svc.kind,
            description: svc.description.trim(),
          );
          microservices.add(created);
          resolvedDetectedServiceIds.add(created.id);
          servicesCreated++;
          if (!created.kind.isExternal) {
            final domainBcs = boundedContexts
                .where((bc) => bc.domainId == targetDomain.id && bc.isActive)
                .toList();
            if (domainBcs.isNotEmpty) {
              final declaredBcKeys = <String>{
                for (final c in bundle.orchestration.cartography)
                  if (c.boundedContext.trim().isNotEmpty)
                    c.boundedContext.trim().toLowerCase(),
                for (final uc in bundle.orchestration.useCases)
                  if (uc.boundedContext.trim().isNotEmpty)
                    uc.boundedContext.trim().toLowerCase(),
              };
              final matchedBcs = declaredBcKeys.isNotEmpty
                  ? domainBcs
                        .where(
                          (bc) =>
                              declaredBcKeys.contains(bc.code.toLowerCase()) ||
                              declaredBcKeys.contains(
                                bc.name.trim().toLowerCase(),
                              ),
                        )
                        .toList()
                  : const <BoundedContext>[];
              final targetBcs = matchedBcs.isNotEmpty
                  ? matchedBcs
                  : (domainBcs.length == 1
                        ? domainBcs
                        : const <BoundedContext>[]);
              for (final targetBc in targetBcs) {
                final bcIdx = boundedContexts.indexWhere(
                  (bc) => bc.id == targetBc.id,
                );
                if (bcIdx >= 0 &&
                    !boundedContexts[bcIdx].systemIds.contains(created.id)) {
                  boundedContexts[bcIdx] = boundedContexts[bcIdx].copyWith(
                    systemIds: <String>[
                      ...boundedContexts[bcIdx].systemIds,
                      created.id,
                    ],
                  );
                }
              }
            }
          }
          reverseDesignModerationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.system,
              artifactId: created.id,
              origin: ReverseSpecModerationOrigin.reverseDesign,
              changeKind: ReverseSpecChangeKind.added,
              assessment: ReverseSpecAssessment.observed,
              sourceContext: targetDomain.name,
            ),
          );
        }
      }
      if (normalizedServiceId == null &&
          resolvedDetectedServiceIds.length == 1) {
        normalizedServiceId = resolvedDetectedServiceIds.single;
      }
    }

    // 2. Catalogue des Value Objects (Shared Kernel + domaine).
    var sharedVos = List<ValueObjectSpec>.from(existing.sharedValueObjects);
    var domainVos = List<ValueObjectSpec>.from(targetDomain.valueObjects);
    var sharedVosImported = 0;
    var domainVosImported = 0;

    if (options.importValueObjects && bundle.valueObjects.isNotEmpty) {
      final sharedIndexByTech = <String, int>{
        for (var i = 0; i < sharedVos.length; i++)
          sharedVos[i].technicalName.toLowerCase(): i,
      };
      final domainIndexByTech = <String, int>{
        for (var i = 0; i < domainVos.length; i++)
          domainVos[i].technicalName.toLowerCase(): i,
      };
      final usedIds = <String>{
        for (final vo in sharedVos) vo.id,
        for (final vo in domainVos) vo.id,
      };

      for (final entry in bundle.valueObjects) {
        final key = entry.spec.technicalName.toLowerCase();
        if (entry.scope == ValueObjectScope.shared) {
          final existingIdx = sharedIndexByTech[key];
          if (existingIdx != null) {
            if (strategy == ReverseDesignConflictStrategy.overwriteExisting) {
              final nextVo = entry.spec.copyWith(
                version: sharedVos[existingIdx].version,
                states: sharedVos[existingIdx].states,
                id: sharedVos[existingIdx].id,
                clearServiceId: true,
              );
              sharedVos[existingIdx] = nextVo;
              sharedVosImported++;
              reverseDesignModerationEntries.add(
                ReverseSpecModerationEntry(
                  artifactKind: ReverseSpecArtifactKind.valueObject,
                  artifactId: nextVo.id,
                  origin: ReverseSpecModerationOrigin.reverseDesign,
                  changeKind: ReverseSpecChangeKind.modified,
                  assessment: entry.assessment,
                  sourceContext: 'Shared Kernel',
                  evidenceRefs: entry.evidenceRefs,
                ),
              );
            } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
              final merged = _smartMergeValueObject(
                sharedVos[existingIdx],
                entry.spec.copyWith(clearServiceId: true),
              );
              noteKept(
                merged.technicalName,
                merged.toJson(),
                entry.spec.toJson(),
              );
              if (merged != sharedVos[existingIdx]) {
                sharedVos[existingIdx] = merged;
                sharedVosImported++;
                reverseDesignModerationEntries.add(
                  ReverseSpecModerationEntry(
                    artifactKind: ReverseSpecArtifactKind.valueObject,
                    artifactId: merged.id,
                    origin: ReverseSpecModerationOrigin.reverseDesign,
                    changeKind: ReverseSpecChangeKind.modified,
                    assessment: entry.assessment,
                    sourceContext: 'Shared Kernel',
                    evidenceRefs: entry.evidenceRefs,
                  ),
                );
              }
            }
            if (strategy != ReverseDesignConflictStrategy.skipExisting) {
              sharedVos[existingIdx] = sharedVos[existingIdx].copyWith(
                states: _auditedStates(
                  sharedVos[existingIdx].states,
                  entry.assessment, entry.evidenceRefs,
                ),
              );
            }
          } else {
            if (isRejected(
              ReverseSpecArtifactKind.valueObject,
              entry.spec.id,
              entry.spec.technicalName,
            )) {
              continue;
            }
            final safeId = _ensureUniqueId(entry.spec.id, usedIds);
            final created = entry.spec.copyWith(
              id: safeId,
              states: _auditedStates(entry.spec.states, entry.assessment, entry.evidenceRefs),
              clearServiceId: true,
            );
            sharedVos.add(created);
            sharedIndexByTech[key] = sharedVos.length - 1;
            sharedVosImported++;
            reverseDesignModerationEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: ReverseSpecArtifactKind.valueObject,
                artifactId: created.id,
                origin: ReverseSpecModerationOrigin.reverseDesign,
                changeKind: ReverseSpecChangeKind.added,
                assessment: entry.assessment,
                sourceContext: 'Shared Kernel',
                evidenceRefs: entry.evidenceRefs,
              ),
            );
          }
        } else {
          final existingIdx = domainIndexByTech[key];
          final scopedSpec = normalizedServiceId == null
              ? entry.spec
              : entry.spec.copyWith(serviceId: normalizedServiceId);
          if (existingIdx != null) {
            if (strategy == ReverseDesignConflictStrategy.overwriteExisting) {
              final nextVo = scopedSpec.copyWith(
                id: domainVos[existingIdx].id,
                version: domainVos[existingIdx].version,
                states: domainVos[existingIdx].states,
                serviceId:
                    scopedSpec.serviceId ?? domainVos[existingIdx].serviceId,
              );
              domainVos[existingIdx] = nextVo;
              domainVosImported++;
              reverseDesignModerationEntries.add(
                ReverseSpecModerationEntry(
                  artifactKind: ReverseSpecArtifactKind.valueObject,
                  artifactId: nextVo.id,
                  origin: ReverseSpecModerationOrigin.reverseDesign,
                  changeKind: ReverseSpecChangeKind.modified,
                  assessment: entry.assessment,
                  sourceContext: targetDomain.name,
                  evidenceRefs: entry.evidenceRefs,
                ),
              );
            } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
              final merged = _smartMergeValueObject(
                domainVos[existingIdx],
                scopedSpec,
              );
              noteKept(
                merged.technicalName,
                merged.toJson(),
                scopedSpec.toJson(),
              );
              if (merged != domainVos[existingIdx]) {
                domainVos[existingIdx] = merged;
                domainVosImported++;
                reverseDesignModerationEntries.add(
                  ReverseSpecModerationEntry(
                    artifactKind: ReverseSpecArtifactKind.valueObject,
                    artifactId: merged.id,
                    origin: ReverseSpecModerationOrigin.reverseDesign,
                    changeKind: ReverseSpecChangeKind.modified,
                    assessment: entry.assessment,
                    sourceContext: targetDomain.name,
                    evidenceRefs: entry.evidenceRefs,
                  ),
                );
              }
            }
            if (strategy != ReverseDesignConflictStrategy.skipExisting) {
              domainVos[existingIdx] = domainVos[existingIdx].copyWith(
                states: _auditedStates(
                  domainVos[existingIdx].states,
                  entry.assessment, entry.evidenceRefs,
                ),
              );
            }
          } else {
            if (isRejected(
              ReverseSpecArtifactKind.valueObject,
              scopedSpec.id,
              scopedSpec.technicalName,
            )) {
              continue;
            }
            final safeId = _ensureUniqueId(scopedSpec.id, usedIds);
            final created = scopedSpec.copyWith(
              id: safeId,
              states: _auditedStates(scopedSpec.states, entry.assessment, entry.evidenceRefs),
            );
            domainVos.add(created);
            domainIndexByTech[key] = domainVos.length - 1;
            domainVosImported++;
            reverseDesignModerationEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: ReverseSpecArtifactKind.valueObject,
                artifactId: created.id,
                origin: ReverseSpecModerationOrigin.reverseDesign,
                changeKind: ReverseSpecChangeKind.added,
                assessment: entry.assessment,
                sourceContext: targetDomain.name,
                evidenceRefs: entry.evidenceRefs,
              ),
            );
          }
        }
      }

      // Résoudre les références `valueObjectId` par nom technique dans les VOs composites.
      final voIdByTech = <String, String>{
        for (final vo in sharedVos) vo.technicalName.toLowerCase(): vo.id,
        for (final vo in domainVos) vo.technicalName.toLowerCase(): vo.id,
      };
      sharedVos = [
        for (final vo in sharedVos) _resolveVoCompositeReferences(vo, voIdByTech),
      ];
      domainVos = [
        for (final vo in domainVos) _resolveVoCompositeReferences(vo, voIdByTech),
      ];

      try {
        ValueObjectSpec.validateNoCycles([...sharedVos, ...domainVos]);
      } on FormatException catch (e) {
        warnings.add('Cycle détecté dans les Value Objects composites : ${e.message}');
      }

      targetDomain = targetDomain.copyWith(valueObjects: domainVos);
    }

    // Lookup complet des Value Objects disponibles pour la résolution des attributs.
    final voIdByTech = <String, String>{
      for (final vo in sharedVos) vo.technicalName.toLowerCase(): vo.id,
      for (final vo in targetDomain.valueObjects)
        vo.technicalName.toLowerCase(): vo.id,
    };

    // Index des objets métier du projet Spec de référence pour réconciliation `SpecOriginBaseline`.
    final specObjectsByTechLower = options.linkSpecOriginBaselines
        ? _indexSpecObjects(referenceSpecProject)
        : const <String, ({SpecForgeProject project, BusinessObjectSpec obj})>{};

    // 3. Modèles & Contrats (DSL YAML + métadonnées + BusinessObjectSpec + DomainLayer + RG).
    var contractsImported = 0;
    var domainLayersImported = 0;
    var businessRulesImported = 0;
    var specBaselinesLinked = 0;

    // Règles renumérotées : code d'audit -> règle réellement enregistrée.
    final auditRules =
        <String, List<({String title, String id, String code})>>{};

    if (options.importModelsContracts && bundle.contracts.isNotEmpty) {
      var contractsDoc = targetDomain.contracts ?? DomainContracts.empty;
      final removedIdByTechLower = <String, String>{
        for (final node in _withDescendants(contractsDoc.removed))
          DomainContracts.technicalNameOf(node).toLowerCase(): node.id,
      };
      final incomingContracts = <ReverseDesignBackendContractEntry>[
        for (final entry in bundle.contracts)
          if (_findContractEntryByTechName(contractsDoc, entry.technicalName) !=
                  null ||
              !isRejected(
                ReverseSpecArtifactKind.domainContract,
                removedIdByTechLower[entry.technicalName.toLowerCase()] ?? '',
                entry.technicalName,
              ))
            entry,
      ];
      final usedRuleCodes = <String>{
        for (final rules in contractsDoc.businessRules.values)
          for (final rule in rules) rule.code.toLowerCase(),
        for (final entry in bundle.contracts)
          for (final rule in entry.businessRules) rule.code.toLowerCase(),
      };
      // Une même règle portée par plusieurs contrats garde un code commun.
      final newCodeByRule = <String, String>{};

      // Passe 1 : insérer les entrées manquantes dans la source YAML.
      final newlyCreatedTechLower = <String>{};

      for (final entry in incomingContracts) {
        final techLower = entry.technicalName.toLowerCase();
        final existingNode = _findContractEntryByTechName(
          contractsDoc,
          entry.technicalName,
        );
        if (existingNode == null) {
          final nextYaml = _insertContractEntryIntoYaml(
            contractsDoc.source,
            groupName: entry.group,
            technicalName: entry.technicalName,
            contractType: entry.contractType,
          );
          contractsDoc = contractsDoc.patch(
            nextYaml,
            null,
            normalizedServiceId,
          );
          newlyCreatedTechLower.add(techLower);
        }
      }

      // Passe 2 : reconstruire l'index `technicalNameLower -> JsonNode.id` pour résoudre les références.
      final nodeByTechLower = <String, JsonNode>{};
      for (final group in contractsDoc.groups) {
        for (final child in group.children) {
          nodeByTechLower[DomainContracts.technicalNameOf(child).toLowerCase()] =
              child;
        }
      }
      final contractIdByTechLower = <String, String>{
        for (final e in nodeByTechLower.entries) e.key: e.value.id,
      };

      // Mettre à jour ContractDetails (et lier `specOrigin` si applicable).
      final nextDetails = Map<String, ContractDetails>.of(contractsDoc.details);
      for (final entry in incomingContracts) {
        final techLower = entry.technicalName.toLowerCase();
        final node = nodeByTechLower[techLower];
        if (node == null) continue;
        final isNew = newlyCreatedTechLower.contains(techLower);
        final currentDetail = nextDetails[node.id] ?? ContractDetails.defaults;

        final auditName = currentDetail.auditName.isEmpty
            ? auditNames[techLower]
            : null;

        var nextSpecOrigin = currentDetail.specOrigin;
        if (nextSpecOrigin == null &&
            HexagonalDomainLayerSpec.isEligibleType(node.type)) {
          final matchedSpec = specObjectsByTechLower[techLower];
          if (matchedSpec != null) {
            nextSpecOrigin = SpecDesignPromoter.buildSpecOriginBaseline(
              project: matchedSpec.project,
              specObject: matchedSpec.obj,
              promotedAt: timestamp,
            );
            specBaselinesLinked++;
          }
        }

        if (isNew || overwriting) {
          nextDetails[node.id] = currentDetail.copyWith(
            title: entry.title,
            // La version SemVer d'un contrat existant est gérée côté Design.
            version: isNew ? entry.version : currentDetail.version,
            states: _auditedStates(currentDetail.states, entry.assessment, entry.evidenceRefs),
            serviceId: normalizedServiceId ?? currentDetail.serviceId,
            specOrigin: nextSpecOrigin,
            auditName: auditName,
          );
        } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
          nextDetails[node.id] = currentDetail.copyWith(
            title: currentDetail.title.trim().isEmpty
                ? entry.title
                : currentDetail.title,
            states: _auditedStates(currentDetail.states, entry.assessment, entry.evidenceRefs),
            serviceId: currentDetail.serviceId ?? normalizedServiceId,
            specOrigin: nextSpecOrigin,
            auditName: auditName,
          );
        } else if (nextSpecOrigin != currentDetail.specOrigin) {
          nextDetails[node.id] = currentDetail.copyWith(
            specOrigin: nextSpecOrigin,
          );
        }
      }
      contractsDoc = contractsDoc.patch(contractsDoc.source, nextDetails);

      // Passe 3 : renseigner les attributs, relations, couche Domain et règles de gestion.
      final smartMergedIncomingByNodeId =
          <
            String,
            ({
              ReverseDesignBackendContractEntry entry,
              BusinessObjectSpec incoming,
              bool alreadyCounted,
            })
          >{};
      for (final entry in incomingContracts) {
        final techLower = entry.technicalName.toLowerCase();
        final node = nodeByTechLower[techLower];
        if (node == null) continue;
        final isNew = newlyCreatedTechLower.contains(techLower);
        if (!isNew && strategy == ReverseDesignConflictStrategy.skipExisting) {
          continue;
        }

        final resolvedAttrs = [
          for (final attr in entry.object.attributes)
            _resolveAttributeRefs(
              attr,
              contractIdByTechLower: contractIdByTechLower,
              voIdByTechLower: voIdByTech,
            ),
        ];
        final resolvedRelations = [
          for (final rel in entry.object.relations)
            rel.copyWith(
              targetObjectId:
                  contractIdByTechLower[rel.targetObjectId.toLowerCase()] ??
                  rel.targetObjectId,
            ),
        ];
        final rawExtends = entry.object.extendsObjectId?.trim() ?? '';
        final resolvedExtends = rawExtends.isEmpty
            ? null
            : (contractIdByTechLower[rawExtends.toLowerCase()] ?? rawExtends);
        final incomingObject = entry.object.copyWith(
          id: node.id,
          name: entry.title,
          technicalName: DomainContracts.technicalNameOf(node),
          extendsObjectId: resolvedExtends,
          clearExtendsObjectId: resolvedExtends == null,
          attributes: resolvedAttrs,
          relations: resolvedRelations,
        );

        var contractChanged = false;
        var contractCounted = false;
        if (isNew ||
            strategy == ReverseDesignConflictStrategy.overwriteExisting) {
          contractsDoc = contractsDoc.withModel(
            node.id,
            object: incomingObject,
          );
          contractsImported++;
          contractChanged = true;
          contractCounted = true;
        } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
          final existingObject = contractsDoc.objectFor(node);
          final mergedObject = _smartMergeBusinessObject(
            existingObject,
            incomingObject,
          );
          noteKept(
            entry.technicalName,
            mergedObject.toJson(),
            incomingObject.toJson(),
          );
          if (mergedObject != existingObject) {
            contractsDoc = contractsDoc.withModel(
              node.id,
              object: mergedObject,
            );
            contractsImported++;
            contractChanged = true;
            contractCounted = true;
          }
          smartMergedIncomingByNodeId[node.id] = (
            entry: entry,
            incoming: incomingObject,
            alreadyCounted: contractCounted,
          );
        }

        if (entry.hasDomainLayer &&
            HexagonalDomainLayerSpec.isEligibleType(node.type)) {
          final existingLayer = contractsDoc.domainLayerFor(node);
          if (isNew ||
              strategy == ReverseDesignConflictStrategy.overwriteExisting ||
              existingLayer.isEmpty) {
            contractsDoc = contractsDoc.withDomainLayer(
              node.id,
              layer: entry.domainLayer!,
            );
            domainLayersImported++;
            contractChanged = true;
          } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
            final mergedLayer = _smartMergeDomainLayer(
              existingLayer,
              entry.domainLayer!,
            );
            noteKept(
              entry.technicalName,
              mergedLayer.toJson(),
              entry.domainLayer!.toJson(),
            );
            if (mergedLayer != existingLayer) {
              contractsDoc = contractsDoc.withDomainLayer(
                node.id,
                layer: mergedLayer,
              );
              domainLayersImported++;
              contractChanged = true;
            }
          }
        }

        if (entry.businessRules.isNotEmpty) {
          final existingRules = contractsDoc.businessRulesFor(node);
          final mergedRules = _mergeBusinessRules(
            existing: existingRules,
            incoming: [
              for (final rule in entry.businessRules)
                rule.copyWith(targetObjectIds: <String>[node.id]),
            ],
            strategy: strategy,
            freeCode: (rule) => newCodeByRule.putIfAbsent(
              '${rule.code}|${rule.title}'.toLowerCase(),
              () => _freeCode(rule.code, usedRuleCodes),
            ),
          );
          for (var i = 0; i < entry.businessRules.length; i++) {
            final rule = entry.businessRules[i];
            final saved = mergedRules.saved[i];
            auditRules.putIfAbsent(rule.code.toLowerCase(), () => []).add((
              title: rule.title.trim().toLowerCase(),
              id: saved.id,
              code: saved.code,
            ));
            if (strategy == ReverseDesignConflictStrategy.smartMerge) {
              noteKept(
                '${entry.technicalName} / ${saved.code}',
                saved.toJson(),
                rule.toJson(),
              );
            }
          }
          for (final recoded in mergedRules.recoded) {
            warnings.add('${entry.technicalName} : $recoded');
          }
          if (mergedRules.addedOrUpdated > 0) {
            contractsDoc = contractsDoc.withBusinessRules(
              node.id,
              mergedRules.rules,
            );
            businessRulesImported += mergedRules.addedOrUpdated;
            contractChanged = true;
          }
        }

        if (contractChanged) {
          reverseDesignModerationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.domainContract,
              artifactId: node.id,
              origin: ReverseSpecModerationOrigin.reverseDesign,
              changeKind: isNew
                  ? ReverseSpecChangeKind.added
                  : ReverseSpecChangeKind.modified,
              assessment: entry.assessment,
              sourceContext: targetDomain.name,
              evidenceRefs: entry.evidenceRefs,
            ),
          );
        }
      }

      // Passe 3b : en mode `smartMerge`, une fois tous les parents mis à jour
      // (indépendamment de l'ordre enfant/parent dans le JSON), supprimer des
      // sous-classes les anciens attributs hérités répétés non déclarés dans le
      // nouvel import ainsi que les anciennes relations d'héritage redondantes.
      if (strategy == ReverseDesignConflictStrategy.smartMerge &&
          smartMergedIncomingByNodeId.isNotEmpty) {
        for (final MapEntry(key: nodeId, value: info)
            in smartMergedIncomingByNodeId.entries) {
          final node = contractsDoc.entryById(nodeId);
          if (node == null) continue;
          final parentEntry = contractsDoc.parentEntryOf(node);
          if (parentEntry == null) continue;

          final currentObj = contractsDoc.objectFor(node);
          final inheritedAttrs = contractsDoc.effectiveAttributesOf(
            parentEntry,
          );
          final ancestorChain = contractsDoc.inheritanceChainOf(parentEntry);
          final ancestorIdsAndTechs = <String>{
            for (final anc in ancestorChain) ...<String>[
              anc.id.toLowerCase(),
              DomainContracts.technicalNameOf(anc).toLowerCase(),
            ],
          };
          final cleaned = _dedupeInheritedOnSmartMerge(
            current: currentObj,
            incoming: info.incoming,
            inheritedAttributes: inheritedAttrs,
            ancestorIdsAndTechs: ancestorIdsAndTechs,
          );
          if (cleaned != currentObj) {
            contractsDoc = contractsDoc.withModel(node.id, object: cleaned);
            if (!info.alreadyCounted) {
              contractsImported++;
              reverseDesignModerationEntries.add(
                ReverseSpecModerationEntry(
                  artifactKind: ReverseSpecArtifactKind.domainContract,
                  artifactId: node.id,
                  origin: ReverseSpecModerationOrigin.reverseDesign,
                  changeKind: ReverseSpecChangeKind.modified,
                  assessment: info.entry.assessment,
                  sourceContext: targetDomain.name,
                  evidenceRefs: info.entry.evidenceRefs,
                ),
              );
            }
          }
        }
      }

      targetDomain = targetDomain.copyWith(contracts: contractsDoc);
    }

    // Construire l'ensemble des types externes disponibles (contrats + VOs) pour
    // valider les YAML DSL d'Outbound Mapping et d'Inbound Endpoints.
    final externalTypes = <String>{
      for (final vo in sharedVos) vo.technicalName,
      for (final vo in targetDomain.valueObjects) vo.technicalName,
      if (targetDomain.contracts != null)
        for (final group in targetDomain.contracts!.groups)
          for (final entry in group.children)
            DomainContracts.technicalNameOf(entry),
    };

    // 4. Cas d'usage & orchestration (Cartographie, Use Cases CQRS & Sagas).
    var useCasesImported = 0;
    var sagasImported = 0;
    var cartographyImported = 0;

    final knownOrch =
        targetDomain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;
    final useCasePlan = _alignItems<ApplicationUseCaseSpec>(
      knownOrch.useCases,
      bundle.orchestration.useCases,
      name: (uc) => uc.name,
      code: (uc) => uc.code,
      overwriting: overwriting,
    );
    final sagaPlan = _alignItems<OrchestrationSagaSpec>(
      knownOrch.sagas,
      bundle.orchestration.sagas,
      name: (saga) => saga.name,
      code: (saga) => saga.code,
      overwriting: overwriting,
    );
    // Référence sûre d'un cas d'usage ou d'une règle dont le code a changé.
    final useCaseRefs = <String, String>{
      for (var i = 0; i < bundle.orchestration.useCases.length; i++)
        if (useCasePlan.codes[i].toLowerCase() !=
            bundle.orchestration.useCases[i].code.toLowerCase())
          bundle.orchestration.useCases[i].code.toLowerCase():
              useCasePlan.indexes[i] >= 0
              ? knownOrch.useCases[useCasePlan.indexes[i]].id
              : bundle.orchestration.useCases[i].name,
    };
    final sagaRefs = <String, String>{
      for (var i = 0; i < bundle.orchestration.sagas.length; i++)
        if (sagaPlan.codes[i].toLowerCase() !=
            bundle.orchestration.sagas[i].code.toLowerCase())
          bundle.orchestration.sagas[i].code.toLowerCase():
              sagaPlan.indexes[i] >= 0
              ? knownOrch.sagas[sagaPlan.indexes[i]].id
              : bundle.orchestration.sagas[i].name,
    };
    final renumberedRules = <String, ({String id, String code})>{
      for (final MapEntry(key: auditCode, value: saved) in auditRules.entries)
        if (saved.any((r) => r.code.toLowerCase() != auditCode) &&
            saved.map((r) => r.title).toSet().length == 1)
          auditCode: (id: saved.first.id, code: saved.first.code),
    };
    final ruleRefs = <String, String>{
      for (final e in renumberedRules.entries) e.key: e.value.id,
    };

    if (options.importUseCaseOrchestration &&
        (bundle.orchestration.cartography.isNotEmpty ||
            bundle.orchestration.useCases.isNotEmpty ||
            bundle.orchestration.sagas.isNotEmpty)) {
      final currentOrch =
          targetDomain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;

      final mergedCarto = List<BoundedContextUseCaseMap>.from(
        currentOrch.cartography,
      );
      for (final rawItem in bundle.orchestration.cartography) {
        final item = rawItem.copyWith(
          useCaseCodes: [
            for (final code in rawItem.useCaseCodes)
              useCasePlan.codeByAuditCode[code.toLowerCase()] ?? code,
          ],
          sagaCodes: [
            for (final code in rawItem.sagaCodes)
              sagaPlan.codeByAuditCode[code.toLowerCase()] ?? code,
          ],
        );
        final idx = mergedCarto.indexWhere(
          (c) =>
              c.boundedContext.toLowerCase() ==
              item.boundedContext.toLowerCase(),
        );
        if (idx >= 0) {
          if (strategy == ReverseDesignConflictStrategy.overwriteExisting) {
            mergedCarto[idx] = item.copyWith(id: mergedCarto[idx].id);
            cartographyImported++;
          } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
            final cur = mergedCarto[idx];
            final nextUcCodes = _mergeUniqueStrings(
              cur.useCaseCodes,
              item.useCaseCodes,
            );
            final nextSagaCodes = _mergeUniqueStrings(
              cur.sagaCodes,
              item.sagaCodes,
            );
            final merged = cur.copyWith(
              description: cur.description.trim().isEmpty
                  ? item.description
                  : cur.description,
              notes: cur.notes.trim().isEmpty ? item.notes : cur.notes,
              useCaseCodes: nextUcCodes,
              sagaCodes: nextSagaCodes,
            );
            if (merged != cur) {
              mergedCarto[idx] = merged;
              cartographyImported++;
            }
          }
        } else {
          mergedCarto.add(item);
          cartographyImported++;
        }
      }

      final mergedUseCases = List<ApplicationUseCaseSpec>.from(
        currentOrch.useCases,
      );
      warnings
        ..addAll(useCasePlan.notes.map((n) => 'Cas d’usage : $n'))
        ..addAll(sagaPlan.notes.map((n) => 'Saga : $n'));
      for (final MapEntry(key: i, value: code)
          in useCasePlan.recodedExisting.entries) {
        mergedUseCases[i] = mergedUseCases[i].copyWith(code: code);
      }
      final usedUseCaseIds = <String>{for (final uc in mergedUseCases) uc.id};
      final persistedUseCaseIdByBundleId = <String, String>{};
      for (var i = 0; i < bundle.orchestration.useCases.length; i++) {
        final uc = bundle.orchestration.useCases[i];
        final provenance = bundle.useCaseProvenanceById[uc.id];
        final assessment =
            provenance?.assessment ?? ReverseSpecAssessment.observed;
        final scopedUc = uc.copyWith(
          code: useCasePlan.codes[i],
          serviceId: normalizedServiceId ?? uc.serviceId,
          businessRules: [
            for (final text in uc.businessRules)
              _replaceRuleCodes(text, renumberedRules),
          ],
        );
        final idx = useCasePlan.indexes[i] >= 0
            ? useCasePlan.indexes[i]
            : mergedUseCases.indexWhere(
                (e) => e.name.toLowerCase() == scopedUc.name.toLowerCase(),
              );
        if (idx < 0 &&
            isRejected(
              ReverseSpecArtifactKind.useCaseOrchestration,
              uc.id,
              uc.name,
            )) {
          continue;
        }
        if (idx >= 0) {
          persistedUseCaseIdByBundleId[uc.id] = mergedUseCases[idx].id;
          if (strategy == ReverseDesignConflictStrategy.overwriteExisting) {
            // L'audit ignore l'avancement et la version tenus côté Design.
            final current = mergedUseCases[idx];
            final updated = scopedUc.copyWith(
              id: current.id,
              version: current.version,
              states: current.states,
              serviceId: scopedUc.serviceId ?? current.serviceId,
              designPatterns: _keepList(
                scopedUc.designPatterns,
                current.designPatterns,
              ),
            );
            mergedUseCases[idx] = updated;
            useCasesImported++;
            reverseDesignModerationEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: ReverseSpecArtifactKind.useCaseOrchestration,
                artifactId: updated.id,
                origin: ReverseSpecModerationOrigin.reverseDesign,
                changeKind: ReverseSpecChangeKind.modified,
                assessment:
                    provenance?.assessment ?? ReverseSpecAssessment.observed,
                sourceContext: targetDomain.name,
                evidenceRefs: provenance?.evidenceRefs ?? const <String>[],
              ),
            );
          } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
            final merged = _smartMergeUseCase(mergedUseCases[idx], scopedUc);
            noteKept(merged.name, merged.toJson(), scopedUc.toJson());
            if (merged != mergedUseCases[idx]) {
              mergedUseCases[idx] = merged;
              useCasesImported++;
              reverseDesignModerationEntries.add(
                ReverseSpecModerationEntry(
                  artifactKind: ReverseSpecArtifactKind.useCaseOrchestration,
                  artifactId: merged.id,
                  origin: ReverseSpecModerationOrigin.reverseDesign,
                  changeKind: ReverseSpecChangeKind.modified,
                  assessment:
                      provenance?.assessment ?? ReverseSpecAssessment.observed,
                  sourceContext: targetDomain.name,
                  evidenceRefs: provenance?.evidenceRefs ?? const <String>[],
                ),
              );
            }
          }
          // Après la comparaison : l'avancement seul ne rouvre pas la modération.
          if (strategy != ReverseDesignConflictStrategy.skipExisting) {
            mergedUseCases[idx] = mergedUseCases[idx].copyWith(
              states: _auditedStates(mergedUseCases[idx].states, assessment, provenance?.evidenceRefs ?? const []),
            );
          }
        } else {
          final added = scopedUc.copyWith(
            id: _ensureUniqueId(scopedUc.id, usedUseCaseIds),
            states: _auditedStates(scopedUc.states, assessment, provenance?.evidenceRefs ?? const []),
          );
          mergedUseCases.add(added);
          persistedUseCaseIdByBundleId[uc.id] = added.id;
          useCasesImported++;
          reverseDesignModerationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.useCaseOrchestration,
              artifactId: added.id,
              origin: ReverseSpecModerationOrigin.reverseDesign,
              changeKind: ReverseSpecChangeKind.added,
              assessment:
                  provenance?.assessment ?? ReverseSpecAssessment.observed,
              sourceContext: targetDomain.name,
              evidenceRefs: provenance?.evidenceRefs ?? const <String>[],
            ),
          );
        }
      }

      final mergedSagas = List<OrchestrationSagaSpec>.from(currentOrch.sagas);
      for (final MapEntry(key: i, value: code)
          in sagaPlan.recodedExisting.entries) {
        mergedSagas[i] = mergedSagas[i].copyWith(code: code);
      }
      final usedSagaIds = <String>{for (final saga in mergedSagas) saga.id};
      for (var i = 0; i < bundle.orchestration.sagas.length; i++) {
        final saga = bundle.orchestration.sagas[i];
        final provenance = bundle.sagaProvenanceById[saga.id];
        final assessment =
            provenance?.assessment ?? ReverseSpecAssessment.observed;
        final scopedSaga = saga.copyWith(
          code: sagaPlan.codes[i],
          serviceId: normalizedServiceId ?? saga.serviceId,
        );
        final idx = sagaPlan.indexes[i] >= 0
            ? sagaPlan.indexes[i]
            : mergedSagas.indexWhere(
                (e) => e.name.toLowerCase() == scopedSaga.name.toLowerCase(),
              );
        if (idx < 0 &&
            isRejected(
              ReverseSpecArtifactKind.orchestrationSaga,
              saga.id,
              saga.name,
            )) {
          continue;
        }
        if (idx >= 0) {
          if (strategy == ReverseDesignConflictStrategy.overwriteExisting) {
            final current = mergedSagas[idx];
            final updated = scopedSaga.copyWith(
              id: current.id,
              version: current.version,
              states: current.states,
              serviceId: scopedSaga.serviceId ?? current.serviceId,
              designPatterns: _keepList(
                scopedSaga.designPatterns,
                current.designPatterns,
              ),
            );
            mergedSagas[idx] = updated;
            sagasImported++;
            reverseDesignModerationEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: ReverseSpecArtifactKind.orchestrationSaga,
                artifactId: updated.id,
                origin: ReverseSpecModerationOrigin.reverseDesign,
                changeKind: ReverseSpecChangeKind.modified,
                assessment:
                    provenance?.assessment ?? ReverseSpecAssessment.observed,
                sourceContext: targetDomain.name,
                evidenceRefs: provenance?.evidenceRefs ?? const <String>[],
              ),
            );
          } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
            final merged = _smartMergeSaga(mergedSagas[idx], scopedSaga);
            noteKept(merged.name, merged.toJson(), scopedSaga.toJson());
            if (merged != mergedSagas[idx]) {
              mergedSagas[idx] = merged;
              sagasImported++;
              reverseDesignModerationEntries.add(
                ReverseSpecModerationEntry(
                  artifactKind: ReverseSpecArtifactKind.orchestrationSaga,
                  artifactId: merged.id,
                  origin: ReverseSpecModerationOrigin.reverseDesign,
                  changeKind: ReverseSpecChangeKind.modified,
                  assessment:
                      provenance?.assessment ?? ReverseSpecAssessment.observed,
                  sourceContext: targetDomain.name,
                  evidenceRefs: provenance?.evidenceRefs ?? const <String>[],
                ),
              );
            }
          }
          if (strategy != ReverseDesignConflictStrategy.skipExisting) {
            mergedSagas[idx] = mergedSagas[idx].copyWith(
              states: _auditedStates(mergedSagas[idx].states, assessment, provenance?.evidenceRefs ?? const []),
            );
          }
        } else {
          final added = scopedSaga.copyWith(
            id: _ensureUniqueId(scopedSaga.id, usedSagaIds),
            states: _auditedStates(scopedSaga.states, assessment, provenance?.evidenceRefs ?? const []),
          );
          mergedSagas.add(added);
          sagasImported++;
          reverseDesignModerationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.orchestrationSaga,
              artifactId: added.id,
              origin: ReverseSpecModerationOrigin.reverseDesign,
              changeKind: ReverseSpecChangeKind.added,
              assessment:
                  provenance?.assessment ?? ReverseSpecAssessment.observed,
              sourceContext: targetDomain.name,
              evidenceRefs: provenance?.evidenceRefs ?? const <String>[],
            ),
          );
        }
      }

      final nextOrch = currentOrch.copyWith(
        cartography: mergedCarto,
        useCases: mergedUseCases,
        sagas: mergedSagas,
      );
      nextOrch.validate();
      targetDomain = targetDomain.copyWith(useCaseOrchestration: nextOrch);

      // 4b. Auto-liaison Use Cases → Fonctions applicatives (`SystemCapability.linkedUseCaseIds`).
      if (bundle.useCaseApplicationFunctionCodesById.isNotEmpty) {
        final candidateSvcIndices = <int>[
          for (var i = 0; i < microservices.length; i++)
            if (microservices[i].domainId == targetDomain.id &&
                !microservices[i].kind.isExternal &&
                (normalizedServiceId == null ||
                    microservices[i].id == normalizedServiceId))
              i,
        ];
        for (final entry in bundle.useCaseApplicationFunctionCodesById.entries) {
          final persistedUcId = persistedUseCaseIdByBundleId[entry.key];
          if (persistedUcId == null || entry.value.isEmpty) continue;
          for (final rawToken in entry.value) {
            final token = rawToken.trim().toLowerCase();
            if (token.isEmpty) continue;
            for (final svcIdx in candidateSvcIndices) {
              final svc = microservices[svcIdx];
              final svcCode = svc.serviceCode.toLowerCase();
              var svcModified = false;
              final updatedCaps = [
                for (final cap in svc.capabilities)
                  () {
                    final capCode = cap.code.toLowerCase();
                    final capMatches =
                        cap.id.toLowerCase() == token ||
                        capCode == token ||
                        '$svcCode:$capCode' == token ||
                        cap.name.trim().toLowerCase() == token;
                    var subMatched = false;
                    final updatedSubs = [
                      for (final sub in cap.subCapabilities)
                        () {
                          final subCode = sub.code.toLowerCase();
                          final matchesSub =
                              sub.id.toLowerCase() == token ||
                              subCode == token ||
                              '$capCode/$subCode' == token ||
                              '$svcCode:$capCode/$subCode' == token ||
                              sub.name.trim().toLowerCase() == token;
                          if (matchesSub) {
                            subMatched = true;
                            if (!sub.linkedUseCaseIds.contains(persistedUcId)) {
                              svcModified = true;
                              return sub.copyWith(
                                linkedUseCaseIds: <String>[
                                  ...sub.linkedUseCaseIds,
                                  persistedUcId,
                                ],
                              );
                            }
                          }
                          return sub;
                        }(),
                    ];
                    if (subMatched) {
                      return cap.copyWith(subCapabilities: updatedSubs);
                    }
                    if (capMatches &&
                        !cap.linkedUseCaseIds.contains(persistedUcId)) {
                      svcModified = true;
                      return cap.copyWith(
                        linkedUseCaseIds: <String>[
                          ...cap.linkedUseCaseIds,
                          persistedUcId,
                        ],
                      );
                    }
                    return cap;
                  }(),
              ];
              if (svcModified) {
                microservices[svcIdx] = svc.copyWith(capabilities: updatedCaps);
              }
            }
          }
        }
      }
    }

    // Mettre à jour le domaine et les services avant la résolution Outbound (qui consulte catalog).
    domains[targetIndex] = targetDomain;
    final intermediateCatalog = existing.copyWith(
      domains: domains,
      microservices: microservices,
      sharedValueObjects: sharedVos,
    );

    // 5. Mapping sortant (appels externes REST & publications AsyncAPI + ACL).
    var outboundCallsImported = 0;
    var outboundMappingsRulesImported = 0;
    var outboundDependenciesAdded = 0;
    final outboundNodeIdBySignature = <String, String>{};

    if (options.importOutboundMappings && bundle.outboundCalls.isNotEmpty) {
      var outboundDoc =
          targetDomain.outboundMappings ?? DomainOutboundMappings.empty;
      final existingSignatures = <String>{
        for (final call in outboundDoc.calls)
          '${DomainOutboundMappings.methodOf(call)} '
          '${DomainOutboundMappings.openApiPathOf(call)}',
      };
      final importedBundleSignatures = <String>{};
      final removedCallIdBySignature = <String, String>{
        for (final node in _withDescendants(outboundDoc.removed))
          if (node.children.isEmpty)
            '${DomainOutboundMappings.methodOf(node)} '
                    '${DomainOutboundMappings.openApiPathOf(node)}':
                node.id,
      };

      for (final call in bundle.outboundCalls) {
        final openApiPath = Yaml2JsonSchemasParser.parseEndpointUrl(
          call.path,
        ).openApiPath;
        final sig = '${call.method} $openApiPath';
        if (importedBundleSignatures.contains(sig)) {
          final label = call.outboundPortMethod.isNotEmpty
              ? call.outboundPortMethod
              : (call.title.isNotEmpty ? call.title : call.path);
          warnings.add(
            'Appel sortant supplémentaire sur la même route « $sig » ($label) '
            'non dupliqué : le DSL Mapping sortant n’autorise qu’une entrée par couple méthode + chemin.',
          );
          continue;
        }
        final alreadyExisted = existingSignatures.contains(sig);
        if (alreadyExisted &&
            strategy == ReverseDesignConflictStrategy.skipExisting) {
          continue;
        }
        if (!alreadyExisted &&
            isRejected(
              ReverseSpecArtifactKind.outboundCall,
              removedCallIdBySignature[sig] ?? '',
              sig,
            )) {
          continue;
        }
        try {
          final previousDoc = outboundDoc;
          final previousNode = alreadyExisted
              ? outboundDoc.calls
                    .where(
                      (c) =>
                          '${DomainOutboundMappings.methodOf(c)} '
                              '${DomainOutboundMappings.openApiPathOf(c)}' ==
                          sig,
                    )
                    .firstOrNull
              : null;
          final previousDetail = previousNode != null
              ? outboundDoc.detailsFor(previousNode.id)
              : null;
          final applied = OutboundMappingsAiAgent.applyPatch(
            outboundDoc,
            <String, Object?>{
              'calls': <Object?>[
                _remapLinks(call.rawPatchItem, useCaseRefs, ruleRefs, sagaRefs),
              ],
            },
            domain: targetDomain,
            catalog: intermediateCatalog,
            activeProject: referenceSpecProject,
            externalTypes: externalTypes,
          );
          outboundDoc = applied.document;
          existingSignatures.add(sig);
          importedBundleSignatures.add(sig);
          final matchingNode = outboundDoc.calls
              .where(
                (c) =>
                    '${DomainOutboundMappings.methodOf(c)} '
                        '${DomainOutboundMappings.openApiPathOf(c)}' ==
                    sig,
              )
              .firstOrNull;
          if (matchingNode != null) {
            outboundNodeIdBySignature[sig] = matchingNode.id;
            var nextDetail = outboundDoc.detailsFor(matchingNode.id);
            if (alreadyExisted &&
                previousDetail != null &&
                strategy == ReverseDesignConflictStrategy.smartMerge) {
              final audited = nextDetail;
              nextDetail = _preserveOutboundSmartMergeCustomizations(
                previous: previousDetail,
                updated: audited,
              );
              noteKept(sig, nextDetail.toJson(), audited.toJson());
              if (previousDetail.requestSource.trim() !=
                      nextDetail.requestSource.trim() ||
                  previousDetail.responsesSource.trim() !=
                      nextDetail.responsesSource.trim()) {
                replacedSchemas.add(sig);
              }
            }
            if (normalizedServiceId != null &&
                (nextDetail.serviceId == null ||
                    strategy ==
                        ReverseDesignConflictStrategy.overwriteExisting)) {
              nextDetail = nextDetail.copyWith(serviceId: normalizedServiceId);
            }
            outboundDoc = outboundDoc.withDetails(matchingNode.id, nextDetail);
            final changed =
                !alreadyExisted ||
                strategy == ReverseDesignConflictStrategy.overwriteExisting ||
                outboundDoc != previousDoc;
            outboundDoc = outboundDoc.withDetails(
              matchingNode.id,
              nextDetail.copyWith(
                states: _auditedStates(
                  previousDetail?.states ?? nextDetail.states,
                  call.assessment, call.evidenceRefs,
                ),
              ),
            );
            if (changed) {
              outboundCallsImported++;
              outboundMappingsRulesImported += call.mappingsCount;
              reverseDesignModerationEntries.add(
                ReverseSpecModerationEntry(
                  artifactKind: ReverseSpecArtifactKind.outboundCall,
                  artifactId: matchingNode.id,
                  origin: ReverseSpecModerationOrigin.reverseDesign,
                  changeKind: alreadyExisted
                      ? ReverseSpecChangeKind.modified
                      : ReverseSpecChangeKind.added,
                  assessment: call.assessment,
                  sourceContext: targetDomain.name,
                  evidenceRefs: call.evidenceRefs,
                ),
              );
            }
          }
        } on Object catch (e) {
          warnings.add(
            'Appel sortant « ${call.method} ${call.path} » ignoré : $e',
          );
        }
      }

      targetDomain = targetDomain.copyWith(outboundMappings: outboundDoc);

      // 5b. Synchronisation opt-in des dépendances techniques dans la Context Map.
      if (options.syncOutboundDependencies) {
        final sourceBc = (normalizedServiceId != null
                ? boundedContexts
                      .where(
                        (bc) =>
                            bc.domainId == targetDomain.id &&
                            bc.systemIds.contains(normalizedServiceId),
                      )
                      .firstOrNull
                : null) ??
            boundedContexts
                .where((bc) => bc.domainId == targetDomain.id)
                .firstOrNull;
        if (sourceBc == null) {
          warnings.add(
            'Synchronisation Context Map partielle : aucun Bounded Context n’est '
            'encore rattaché au domaine « ${targetDomain.name} » (seuls les '
            'systèmes externes ont été recensés).',
          );
        }
        final usedSvcCodes = <String>{
          for (final s in microservices)
            if (s.domainId == targetDomain.id) s.serviceCode.toLowerCase(),
        };
        for (final call in bundle.outboundCalls) {
          final targetLabel = call.targetService.trim().isNotEmpty
              ? call.targetService.trim()
              : call.group.trim();
          if (targetLabel.isEmpty) continue;

          final matchedIdx = _findMatchingMicroserviceIndex(
            microservices,
            domainId: targetDomain.id,
            idOrCode: targetLabel,
            name: targetLabel,
            crossDomainOffTheShelf: true,
          );
          var targetSystem = matchedIdx >= 0 ? microservices[matchedIdx] : null;
          if (targetSystem == null) {
            final extCode = suggestDomainCode(
              targetLabel,
              existingCodes: usedSvcCodes,
            );
            usedSvcCodes.add(extCode.toLowerCase());
            targetSystem = Microservice(
              id: 'svc_ext_${extCode.replaceAll('-', '_')}_${shortid.generate()}',
              domainId: targetDomain.id,
              serviceCode: extCode,
              name: targetLabel,
              kind: DomainSystemKind.externalApp,
              description:
                  'Système externe détecté via Reverse Design Backend (${call.outboundPortName.isNotEmpty ? call.outboundPortName : call.group}).',
            );
            microservices.add(targetSystem);
            servicesCreated++;
            reverseDesignModerationEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: ReverseSpecArtifactKind.system,
                artifactId: targetSystem.id,
                origin: ReverseSpecModerationOrigin.reverseDesign,
                changeKind: ReverseSpecChangeKind.added,
                assessment: call.assessment,
                sourceContext: targetDomain.name,
                evidenceRefs: call.evidenceRefs,
              ),
            );
          }

          if (sourceBc == null) continue;
          final openApiPath = Yaml2JsonSchemasParser.parseEndpointUrl(
            call.path,
          ).openApiPath;
          final sig = '${call.method} $openApiPath';
          final linkedCallId = outboundNodeIdBySignature[sig];
          final mode = call.isAsync
              ? ContextDependencyMode.asyncEvent
              : ContextDependencyMode.syncApi;
          final alreadyLinked = contextDependencies.any(
            (dep) =>
                dep.sourceContextId == sourceBc.id &&
                dep.targetSystemId == targetSystem!.id &&
                ((linkedCallId != null &&
                        dep.linkedOutboundCallId == linkedCallId) ||
                    (dep.mode == mode &&
                        dep.contractOrEvent.trim().toLowerCase() ==
                            sig.toLowerCase())),
          );
          if (alreadyLinked) continue;

          final dep = ContextDependency(
            id: 'dep_rev_be_${shortid.generate()}',
            sourceContextId: sourceBc.id,
            sourceServiceId: normalizedServiceId,
            targetSystemId: targetSystem.id,
            mode: mode,
            protocol: call.isAsync
                ? 'AsyncAPI'
                : (call.isGraphQl ? 'GraphQL' : 'REST'),
            contractOrEvent: sig,
            description: call.title.trim().isNotEmpty
                ? call.title.trim()
                : 'Appel sortant détecté sur ${call.outboundPortName}',
            linkedOutboundCallId: linkedCallId,
          );
          contextDependencies.add(dep);
          outboundDependenciesAdded++;
          reverseDesignModerationEntries.add(
            ReverseSpecModerationEntry(
              artifactKind: ReverseSpecArtifactKind.contextDependency,
              artifactId: dep.id,
              origin: ReverseSpecModerationOrigin.reverseDesign,
              changeKind: ReverseSpecChangeKind.added,
              assessment: call.assessment,
              sourceContext: targetDomain.name,
              evidenceRefs: call.evidenceRefs,
            ),
          );
        }
      }
    }

    // 6. Points d'entrée entrants (Routes REST & consommateurs AsyncAPI).
    var inboundEndpointsImported = 0;

    if (options.importInboundEndpoints && bundle.inboundEndpoints.isNotEmpty) {
      var inboundDoc =
          targetDomain.inboundEndpoints ?? DomainInboundEndpoints.empty;
      final existingSignatures = <String>{
        for (final ep in inboundDoc.endpoints)
          '${DomainInboundEndpoints.methodOf(ep)} '
          '${DomainInboundEndpoints.openApiPathOf(ep)}',
      };

      final removedEndpointIdBySignature = <String, String>{
        for (final node in _withDescendants(inboundDoc.removed))
          if (node.children.isEmpty)
            '${DomainInboundEndpoints.methodOf(node)} '
                    '${DomainInboundEndpoints.openApiPathOf(node)}':
                node.id,
      };
      for (final ep in bundle.inboundEndpoints) {
        final sig =
            '${ep.method} '
            '${Yaml2JsonSchemasParser.parseEndpointUrl(ep.path).openApiPath}';
        final alreadyExisted = existingSignatures.contains(sig);
        if (alreadyExisted &&
            strategy == ReverseDesignConflictStrategy.skipExisting) {
          continue;
        }
        if (!alreadyExisted &&
            isRejected(
              ReverseSpecArtifactKind.inboundEndpoint,
              removedEndpointIdBySignature[sig] ?? '',
              sig,
            )) {
          continue;
        }
        try {
          final previousDoc = inboundDoc;
          final previousNode = alreadyExisted
              ? inboundDoc.endpoints
                    .where(
                      (node) =>
                          '${DomainInboundEndpoints.methodOf(node)} '
                              '${DomainInboundEndpoints.openApiPathOf(node)}' ==
                          sig,
                    )
                    .firstOrNull
              : null;
          final previousDetail = previousNode != null
              ? inboundDoc.detailsFor(previousNode.id)
              : null;
          final applied = InboundEndpointsAiAgent.applyPatch(
            inboundDoc,
            <String, Object?>{
              'endpoints': <Object?>[
                _remapLinks(ep.rawPatchItem, useCaseRefs, ruleRefs, sagaRefs),
              ],
            },
            domain: targetDomain,
            catalog: intermediateCatalog,
            activeProject: referenceSpecProject,
            externalTypes: externalTypes,
          );
          inboundDoc = applied.document;
          existingSignatures.add(sig);
          final matchingNode = inboundDoc.endpoints
              .where(
                (node) =>
                    '${DomainInboundEndpoints.methodOf(node)} '
                        '${DomainInboundEndpoints.openApiPathOf(node)}' ==
                    sig,
              )
              .firstOrNull;
          if (matchingNode != null) {
            var detail = inboundDoc.detailsFor(matchingNode.id);
            if (alreadyExisted &&
                previousDetail != null &&
                strategy == ReverseDesignConflictStrategy.smartMerge) {
              final audited = detail;
              detail = _preserveInboundSmartMergeCustomizations(
                previous: previousDetail,
                updated: audited,
              );
              noteKept(sig, detail.toJson(), audited.toJson());
              if (previousDetail.requestSource.trim() !=
                      detail.requestSource.trim() ||
                  previousDetail.responsesSource.trim() !=
                      detail.responsesSource.trim()) {
                replacedSchemas.add(sig);
              }
            }
            if (normalizedServiceId != null &&
                (detail.serviceId == null ||
                    strategy ==
                        ReverseDesignConflictStrategy.overwriteExisting)) {
              detail = detail.copyWith(serviceId: normalizedServiceId);
            }
            inboundDoc = inboundDoc.withDetails(matchingNode.id, detail);
            final changed =
                !alreadyExisted ||
                strategy == ReverseDesignConflictStrategy.overwriteExisting ||
                inboundDoc != previousDoc;
            inboundDoc = inboundDoc.withDetails(
              matchingNode.id,
              detail.copyWith(
                states: _auditedStates(
                  previousDetail?.states ?? detail.states,
                  ep.assessment, ep.evidenceRefs,
                ),
              ),
            );
            if (changed) {
              inboundEndpointsImported++;
              reverseDesignModerationEntries.add(
                ReverseSpecModerationEntry(
                  artifactKind: ReverseSpecArtifactKind.inboundEndpoint,
                  artifactId: matchingNode.id,
                  origin: ReverseSpecModerationOrigin.reverseDesign,
                  changeKind: alreadyExisted
                      ? ReverseSpecChangeKind.modified
                      : ReverseSpecChangeKind.added,
                  assessment: ep.assessment,
                  sourceContext: targetDomain.name,
                  evidenceRefs: ep.evidenceRefs,
                ),
              );
            }
          }
        } on Object catch (e) {
          warnings.add(
            'Endpoint entrant « ${ep.method} ${ep.path} » ignoré : $e',
          );
        }
      }

      targetDomain = targetDomain.copyWith(inboundEndpoints: inboundDoc);
    }

    domains[targetIndex] = targetDomain;

    String sample(List<String> names) =>
        '${names.take(8).join(', ')}${names.length > 8 ? ', …' : ''}';
    if (skippedRejected.isNotEmpty) {
      warnings.add(
        '${skippedRejected.length} élément(s) rejeté(s) en modération non '
        'réintroduit(s) : ${sample(skippedRejected)}.',
      );
    }
    if (replacedSchemas.isNotEmpty) {
      warnings.add(
        'Schéma de requête ou de réponse mis à jour depuis l’audit pour '
        '${replacedSchemas.length} route(s) : ${sample(replacedSchemas)}.',
      );
    }
    if (keptDifferences.isNotEmpty) {
      final names = <String>{for (final d in keptDifferences) d.artifactName};
      warnings.add(
        'Fusion intelligente : ${keptDifferences.length} valeur(s) de l’audit '
        'non appliquée(s), car le Design en contient déjà une autre '
        '(${names.take(8).join(', ')}${names.length > 8 ? ', …' : ''}).',
      );
    }

    final nextModeration = reverseDesignModerationEntries.isEmpty
        ? existing.reverseSpecModeration
        : existing.reverseSpecModeration.mergeOverwriting(
            ReverseSpecModerationRegistry.fromEntries(
              reverseDesignModerationEntries,
            ),
          );

    final stats = ReverseDesignBackendImportStats(
      domainCreated: domainCreated,
      servicesCreated: servicesCreated,
      sharedValueObjectsImported: sharedVosImported,
      domainValueObjectsImported: domainVosImported,
      contractsImported: contractsImported,
      domainLayersImported: domainLayersImported,
      businessRulesImported: businessRulesImported,
      outboundCallsImported: outboundCallsImported,
      outboundMappingsRulesImported: outboundMappingsRulesImported,
      outboundDependenciesAdded: outboundDependenciesAdded,
      useCasesImported: useCasesImported,
      sagasImported: sagasImported,
      cartographyImported: cartographyImported,
      inboundEndpointsImported: inboundEndpointsImported,
      specBaselinesLinked: specBaselinesLinked,
      moderationEntriesRecorded: reverseDesignModerationEntries.length,
    );

    final auditEntry = AuditLogEntry(
      id: 'aud_rev_be_${shortid.generate()}',
      recordedAt: timestamp,
      actorUsername: 'reverse-design-backend',
      domainId: targetDomain.id,
      actionType: domainCreated
          ? DomainAuditAction.create
          : DomainAuditAction.update,
      details:
          'Reverse Design API Backend (${bundle.sourceLocation}) : '
          '${stats.formatCompactSummary()}',
    );

    final nextCatalog = existing.copyWith(
      domains: domains,
      microservices: microservices,
      boundedContexts: boundedContexts,
      contextDependencies: contextDependencies,
      sharedValueObjects: sharedVos,
      auditLog: <AuditLogEntry>[...existing.auditLog, auditEntry],
      reverseSpecModeration: nextModeration,
      updatedAt: timestamp,
    );
    nextCatalog.validate();

    return ReverseDesignBackendImportResult(
      catalog: nextCatalog,
      domainId: targetDomain.id,
      domainName: targetDomain.name,
      resolvedServiceId: normalizedServiceId,
      stats: stats,
      warnings: warnings,
      keptDifferences: keptDifferences,
    );
  }

  static Map<String, ({SpecForgeProject project, BusinessObjectSpec obj})>
  _indexSpecObjects(SpecForgeProject? project) {
    if (project == null) {
      return const <
        String,
        ({SpecForgeProject project, BusinessObjectSpec obj})
      >{};
    }
    final out =
        <String, ({SpecForgeProject project, BusinessObjectSpec obj})>{};
    // Priorité à la feature active puis aux autres features du projet.
    final orderedFeatures = <SpecFeatureSpec>[
      project.activeFeature,
      for (final f in project.allFeatures)
        if (f.id != project.activeFeature.id) f,
    ];
    for (final feature in orderedFeatures) {
      final featureProject = feature.id == project.activeFeatureId
          ? project
          : project.selectFeature(feature.id);
      for (final obj in feature.businessObjects) {
        final tech = obj.technicalName.trim().toLowerCase();
        if (tech.isNotEmpty) {
          out.putIfAbsent(tech, () => (project: featureProject, obj: obj));
        }
        final nameKey = BusinessAttribute.toPascalCaseDslIdentifier(
          obj.name,
        ).toLowerCase();
        if (nameKey.isNotEmpty) {
          out.putIfAbsent(nameKey, () => (project: featureProject, obj: obj));
        }
        for (final alias
            in ReverseSpecProjectImporter.extractTechnicalNamesFromDisplayName(
              obj.name,
            )) {
          final aliasKey = BusinessAttribute.toPascalCaseDslIdentifier(
            alias,
          ).toLowerCase();
          if (aliasKey.isNotEmpty) {
            out.putIfAbsent(
              aliasKey,
              () => (project: featureProject, obj: obj),
            );
          }
        }
      }
    }
    return out;
  }

  static List<String> _mergeUniqueStrings(
    List<String> existing,
    List<String> incoming,
  ) {
    final seen = <String>{for (final s in existing) s.trim().toLowerCase()};
    final merged = List<String>.from(existing);
    for (final s in incoming) {
      final trimmed = s.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed.toLowerCase())) {
        merged.add(trimmed);
      }
    }
    return merged;
  }

  static ValueObjectSpec _smartMergeValueObject(
    ValueObjectSpec existing,
    ValueObjectSpec incoming,
  ) {
    final nextNorm = _mergeUniqueStrings(
      existing.normalizationRules,
      incoming.normalizationRules,
    );
    final nextCross = _mergeUniqueStrings(
      existing.crossFieldRules,
      incoming.crossFieldRules,
    );
    final existingExampleVals = {
      for (final ex in existing.examples) ex.value.trim().toLowerCase(),
    };
    final nextExamples = <ValueObjectExample>[
      ...existing.examples,
      for (final ex in incoming.examples)
        if (existingExampleVals.add(ex.value.trim().toLowerCase())) ex,
    ];
    var nextFields = existing.fields;
    if (existing.isComposite && incoming.isComposite) {
      nextFields = _smartMergeAttributes(existing.fields, incoming.fields);
    }
    return existing.copyWith(
      description: existing.description.trim().isEmpty
          ? incoming.description
          : existing.description,
      constraints: existing.constraints.trim().isEmpty
          ? incoming.constraints
          : existing.constraints,
      normalizationRules: nextNorm,
      crossFieldRules: nextCross,
      examples: nextExamples,
      fields: nextFields,
      serviceId: existing.serviceId ?? incoming.serviceId,
    );
  }

  static String _keepText(String kept, String incoming) =>
      kept.trim().isEmpty ? incoming : kept;

  static List<T> _keepList<T>(List<T> kept, List<T> incoming) =>
      kept.isEmpty ? incoming : kept;

  /// Ajoute les attributs inconnus et complète les champs vides des autres.
  static List<BusinessAttribute> _smartMergeAttributes(
    List<BusinessAttribute> existing,
    List<BusinessAttribute> incoming,
  ) {
    final incomingByName = {for (final a in incoming) a.name.toLowerCase(): a};
    final names = {for (final a in existing) a.name.toLowerCase()};
    return <BusinessAttribute>[
      for (final a in existing)
        if (incomingByName[a.name.toLowerCase()] case final audited?)
          _smartMergeAttribute(a, audited)
        else
          a,
      for (final a in incoming)
        if (names.add(a.name.toLowerCase())) a,
    ];
  }

  static BusinessAttribute _smartMergeAttribute(
    BusinessAttribute kept,
    BusinessAttribute incoming,
  ) {
    final described = kept.copyWith(
      description: _keepText(kept.description, incoming.description),
      constraints: _keepText(kept.constraints, incoming.constraints),
    );
    // Bornes, énumérations et sous-champs n'ont de sens que pour un même type.
    if (kept.type != incoming.type || kept.isArray != incoming.isArray) {
      return described;
    }
    return described.copyWith(
      schemaConstraints: kept.schemaConstraints.isEmpty
          ? incoming.schemaConstraints
          : kept.schemaConstraints,
      enumValues: _keepList(kept.enumValues, incoming.enumValues),
      defaultValue: kept.defaultValue ?? incoming.defaultValue,
      estimatedMaxRows: kept.estimatedMaxRows ?? incoming.estimatedMaxRows,
      children: _smartMergeAttributes(kept.children, incoming.children),
    );
  }

  static List<UseCaseFieldSpec> _smartMergeUseCaseFields(
    List<UseCaseFieldSpec> existing,
    List<UseCaseFieldSpec> incoming,
  ) {
    final incomingByName = {for (final f in incoming) f.name.toLowerCase(): f};
    final names = {for (final f in existing) f.name.toLowerCase()};
    return <UseCaseFieldSpec>[
      for (final f in existing)
        if (incomingByName[f.name.toLowerCase()] case final audited?)
          f.copyWith(
            description: _keepText(f.description, audited.description),
            constraints: _keepText(f.constraints, audited.constraints),
          )
        else
          f,
      for (final f in incoming)
        if (names.add(f.name.toLowerCase())) f,
    ];
  }

  static BusinessObjectSpec _smartMergeBusinessObject(
    BusinessObjectSpec existing,
    BusinessObjectSpec incoming,
  ) {
    final mergedAttrs = _smartMergeAttributes(
      existing.attributes,
      incoming.attributes,
    );
    // Les relations d'un ancien import sont remplacées par celles du nouveau
    // fichier ; celles ajoutées à la main sont conservées.
    final importedRelationId = RegExp(
      '^rel_${RegExp.escape(existing.technicalName.toLowerCase())}_\\d+\$',
    );
    final incomingRelNames = <String>{
      for (final rel in incoming.relations) rel.name.toLowerCase(),
    };
    final incomingRelIds = <String>{for (final rel in incoming.relations) rel.id};
    final mergedRels = <BusinessRelation>[
      ...incoming.relations,
      for (final rel in existing.relations)
        if (!importedRelationId.hasMatch(rel.id) &&
            !incomingRelIds.contains(rel.id) &&
            !incomingRelNames.contains(rel.name.toLowerCase()))
          rel,
    ];
    final lifecycle = ReverseSpecFeatureMerger.mergeLifecycle(
      existing,
      incoming,
    );
    return existing.copyWith(
      description: existing.description.trim().isEmpty
          ? incoming.description
          : existing.description,
      extendsObjectId: incoming.extendsObjectId ?? existing.extendsObjectId,
      attributes: mergedAttrs,
      relations: mergedRels,
      lifecycleStates: lifecycle.states,
      lifecycleTransitions: lifecycle.transitions,
    );
  }

  static HexagonalDomainLayerSpec _smartMergeDomainLayer(
    HexagonalDomainLayerSpec existing,
    HexagonalDomainLayerSpec incoming,
  ) {
    final invKeys = {
      for (final i in existing.invariants)
        (i.code.isNotEmpty ? i.code : i.title).trim().toLowerCase(),
    };
    final mergedInvariants = <DomainInvariantSpec>[
      ...existing.invariants,
      for (final i in incoming.invariants)
        if (invKeys.add(
          (i.code.isNotEmpty ? i.code : i.title).trim().toLowerCase(),
        ))
          i,
    ];

    final scKeys = {for (final s in existing.stateChanges) s.name.toLowerCase()};
    final mergedStateChanges = <DomainStateChangeSpec>[
      ...existing.stateChanges,
      for (final s in incoming.stateChanges)
        if (scKeys.add(s.name.toLowerCase())) s,
    ];

    final qKeys = {for (final q in existing.queries) q.name.toLowerCase()};
    final mergedQueries = <DomainQuerySpec>[
      ...existing.queries,
      for (final q in incoming.queries)
        if (qKeys.add(q.name.toLowerCase())) q,
    ];

    final psKeys = {
      for (final p in existing.policyServices) p.name.toLowerCase(),
    };
    final mergedPolicies = <DomainPolicyServiceSpec>[
      ...existing.policyServices,
      for (final p in incoming.policyServices)
        if (psKeys.add(p.name.toLowerCase())) p,
    ];

    final fKeys = {for (final f in existing.factories) f.name.toLowerCase()};
    final mergedFactories = <DomainFactorySpec>[
      ...existing.factories,
      for (final f in incoming.factories)
        if (fKeys.add(f.name.toLowerCase())) f,
    ];

    final evKeys = {
      for (final e in existing.domainEvents) e.name.toLowerCase(),
    };
    final mergedEvents = <DomainEventSpec>[
      ...existing.domainEvents,
      for (final e in incoming.domainEvents)
        if (evKeys.add(e.name.toLowerCase())) e,
    ];

    final curPers = existing.persistencePolicy;
    final incPers = incoming.persistencePolicy;
    final mergedPersistence = curPers == DomainPersistencePolicySpec.empty
        ? incPers
        : curPers.copyWith(
            repositoryPortName: curPers.repositoryPortName.trim().isEmpty
                ? incPers.repositoryPortName
                : curPers.repositoryPortName,
            aggregateBoundary: curPers.aggregateBoundary.trim().isEmpty
                ? incPers.aggregateBoundary
                : curPers.aggregateBoundary,
            consistencyNotes: curPers.consistencyNotes.trim().isEmpty
                ? incPers.consistencyNotes
                : curPers.consistencyNotes,
            rules: _mergeUniqueStrings(curPers.rules, incPers.rules),
            portMethods: <DomainRepositoryMethodSpec>[
              ...curPers.portMethods,
              for (final pm in incPers.portMethods)
                if (!curPers.portMethods.any(
                  (e) => e.name.toLowerCase() == pm.name.toLowerCase(),
                ))
                  pm,
            ],
          );

    return existing.copyWith(
      invariants: mergedInvariants,
      stateChanges: mergedStateChanges,
      queries: mergedQueries,
      policyServices: mergedPolicies,
      factories: mergedFactories,
      domainEvents: mergedEvents,
      persistencePolicy: mergedPersistence,
    );
  }

  /// Avancement d'un élément audité : observé dans le code, preuve à l'appui, il
  /// est conçu et codé.
  /// La validation et la livraison restent à décider, et un avancement déjà
  /// renseigné dans le projet n'est jamais modifié.
  static Map<ContractStage, ContractStatus> _auditedStates(
    Map<ContractStage, ContractStatus> current,
    ReverseSpecAssessment assessment,
    List<String> evidenceRefs,
  ) =>
      current.isNotEmpty ||
          assessment != ReverseSpecAssessment.observed ||
          evidenceRefs.isEmpty
      ? current
      : const <ContractStage, ContractStatus>{
          ContractStage.design: ContractStatus.done,
          ContractStage.code: ContractStatus.done,
        };

  static ApplicationUseCaseSpec _smartMergeUseCase(
    ApplicationUseCaseSpec existing,
    ApplicationUseCaseSpec incoming,
  ) {
    final existingScenarioNames = {
      for (final s in existing.scenarios) s.name.trim().toLowerCase(),
    };
    return existing.copyWith(
      businessGoal: existing.businessGoal.trim().isEmpty
          ? incoming.businessGoal
          : existing.businessGoal,
      inboundPort: existing.inboundPort.trim().isEmpty
          ? incoming.inboundPort
          : existing.inboundPort,
      targetAggregate: existing.targetAggregate.trim().isEmpty
          ? incoming.targetAggregate
          : existing.targetAggregate,
      concurrencyAndIdempotency:
          existing.concurrencyAndIdempotency.trim().isEmpty
          ? incoming.concurrencyAndIdempotency
          : existing.concurrencyAndIdempotency,
      serviceId: existing.serviceId ?? incoming.serviceId,
      designPatterns: _keepList(
        existing.designPatterns,
        incoming.designPatterns,
      ),
      triggerInputs: _smartMergeUseCaseFields(
        existing.triggerInputs,
        incoming.triggerInputs,
      ),
      outputs: _smartMergeUseCaseFields(existing.outputs, incoming.outputs),
      detailedProcess: _keepList(
        existing.detailedProcess,
        incoming.detailedProcess,
      ),
      acceptanceCriteria: _keepList(
        existing.acceptanceCriteria,
        incoming.acceptanceCriteria,
      ),
      nonGoals: _keepList(existing.nonGoals, incoming.nonGoals),
      outboundPorts: _mergeUniqueStrings(
        existing.outboundPorts,
        incoming.outboundPorts,
      ),
      emittedEvents: _mergeUniqueStrings(
        existing.emittedEvents,
        incoming.emittedEvents,
      ),
      possibleErrors: _mergeUniqueStrings(
        existing.possibleErrors,
        incoming.possibleErrors,
      ),
      businessRules: _mergeUniqueStrings(
        existing.businessRules,
        incoming.businessRules,
      ),
      linkedSpecRefs: _mergeUniqueStrings(
        existing.linkedSpecRefs,
        incoming.linkedSpecRefs,
      ),
      usedObjects: UseCaseObjectUsage.merge(
        existing.usedObjects,
        incoming.usedObjects,
      ),
      scenarios: <UseCaseScenarioSpec>[
        ...existing.scenarios,
        for (final s in incoming.scenarios)
          if (existingScenarioNames.add(s.name.trim().toLowerCase())) s,
      ],
    );
  }

  static OrchestrationSagaSpec _smartMergeSaga(
    OrchestrationSagaSpec existing,
    OrchestrationSagaSpec incoming,
  ) {
    final existingSteps = {
      for (final c in existing.compensationMatrix) c.step.trim().toLowerCase(),
    };
    final incomingByStep = {
      for (final c in incoming.compensationMatrix)
        c.step.trim().toLowerCase(): c,
    };
    return existing.copyWith(
      triggerEventOrCommand: existing.triggerEventOrCommand.trim().isEmpty
          ? incoming.triggerEventOrCommand
          : existing.triggerEventOrCommand,
      correlationKey: existing.correlationKey.trim().isEmpty
          ? incoming.correlationKey
          : existing.correlationKey,
      failureRecoveryStrategy: existing.failureRecoveryStrategy.trim().isEmpty
          ? incoming.failureRecoveryStrategy
          : existing.failureRecoveryStrategy,
      mermaidDiagram: existing.mermaidDiagram.trim().isEmpty
          ? incoming.mermaidDiagram
          : existing.mermaidDiagram,
      serviceId: existing.serviceId ?? incoming.serviceId,
      designPatterns: _keepList(
        existing.designPatterns,
        incoming.designPatterns,
      ),
      boundedContexts: _mergeUniqueStrings(
        existing.boundedContexts,
        incoming.boundedContexts,
      ),
      compensationMatrix: <SagaCompensationRow>[
        for (final row in existing.compensationMatrix)
          if (incomingByStep[row.step.trim().toLowerCase()] case final audited?)
            row.copyWith(
              nominalAction: _keepText(
                row.nominalAction,
                audited.nominalAction,
              ),
              compensationAction: _keepText(
                row.compensationAction,
                audited.compensationAction,
              ),
              rollbackTrigger: _keepText(
                row.rollbackTrigger,
                audited.rollbackTrigger,
              ),
            )
          else
            row,
        for (final row in incoming.compensationMatrix)
          if (existingSteps.add(row.step.trim().toLowerCase())) row,
      ],
    );
  }

  static String _compactSystemKey(String raw) {
    final folded = BusinessAttribute.foldLatinAccents(raw).toLowerCase();
    var compact = folded.replaceAll(RegExp(r'[^a-z0-9]+'), '');
    if (compact.startsWith('sys') && compact.length > 3) {
      compact = compact.substring(3);
    }
    return compact;
  }

  static Set<String> _expandedSystemKeys(String raw) {
    final base = _compactSystemKey(raw);
    if (base.isEmpty) return const <String>{};
    final keys = <String>{base};
    if (base.startsWith('gcp') && base.length > 3) {
      keys.add('google${base.substring(3)}');
    }
    if (base.startsWith('google') && base.length > 6) {
      keys.add('gcp${base.substring(6)}');
    }
    if (base == 'gcs' || base == 'gcpstorage' || base == 'gcpbucket') {
      keys.addAll(const <String>['googlecloudstorage', 'gcs']);
    }
    if (base == 'googlecloudstorage') {
      keys.addAll(const <String>['gcs', 'gcpstorage']);
    }
    return keys;
  }

  static int _findMatchingMicroserviceIndex(
    List<Microservice> microservices, {
    required String domainId,
    required String idOrCode,
    required String name,
    required bool crossDomainOffTheShelf,
  }) {
    final needleKeys = <String>{
      ..._expandedSystemKeys(idOrCode),
      ..._expandedSystemKeys(name),
    };
    if (needleKeys.isEmpty) return -1;

    // 1. Match exact id / serviceCode / name dans le domaine cible (prioritaire),
    // puis dans les systèmes transverses (externalApp / openSourceTool).
    for (final passCrossDomain in <bool>[false, if (crossDomainOffTheShelf) true]) {
      for (var i = 0; i < microservices.length; i++) {
        final m = microservices[i];
        if (passCrossDomain) {
          if (m.domainId == domainId || !m.kind.isOffTheShelf) continue;
        } else {
          if (m.domainId != domainId) continue;
        }
        final exactCandidates = <String>{
          m.id.trim().toLowerCase(),
          m.serviceCode.trim().toLowerCase(),
          m.name.trim().toLowerCase(),
        };
        if (exactCandidates.contains(idOrCode.trim().toLowerCase()) ||
            exactCandidates.contains(name.trim().toLowerCase())) {
          return i;
        }
      }
      // 2. Match normalisé sans séparateurs et alias cloud (ex. GcpPubSub <-> Google Pub/Sub).
      for (var i = 0; i < microservices.length; i++) {
        final m = microservices[i];
        if (passCrossDomain) {
          if (m.domainId == domainId || !m.kind.isOffTheShelf) continue;
        } else {
          if (m.domainId != domainId) continue;
        }
        final candidateKeys = <String>{
          ..._expandedSystemKeys(m.id),
          ..._expandedSystemKeys(m.serviceCode),
          ..._expandedSystemKeys(m.name),
          if (m.vendor.trim().isNotEmpty &&
              m.serviceCode.trim().isNotEmpty &&
              !m.serviceCode.toLowerCase().contains(
                _compactSystemKey(m.vendor),
              ))
            ..._expandedSystemKeys('${m.vendor} ${m.name}'),
        };
        if (needleKeys.any(candidateKeys.contains)) {
          return i;
        }
      }
    }
    return -1;
  }

  static String _ensureUniqueId(String candidate, Set<String> usedIds) {
    final base = candidate.trim().isEmpty
        ? 'vo_${shortid.generate()}'
        : candidate.trim();
    if (usedIds.add(base)) return base;
    for (var i = 2; i < 1000; i++) {
      final next = '${base}_$i';
      if (usedIds.add(next)) return next;
    }
    final fallback = '${base}_${shortid.generate()}';
    usedIds.add(fallback);
    return fallback;
  }

  static ValueObjectSpec _resolveVoCompositeReferences(
    ValueObjectSpec vo,
    Map<String, String> voIdByTech,
  ) {
    if (!vo.isComposite || vo.fields.isEmpty) return vo;
    final resolvedFields = [
      for (final f in vo.fields)
        _resolveAttributeRefs(
          f,
          contractIdByTechLower: const <String, String>{},
          voIdByTechLower: voIdByTech,
        ),
    ];
    return vo.copyWith(fields: resolvedFields);
  }

  static BusinessAttribute _resolveAttributeRefs(
    BusinessAttribute attr, {
    required Map<String, String> contractIdByTechLower,
    required Map<String, String> voIdByTechLower,
  }) {
    var nextVoId = attr.valueObjectId;
    if (attr.type == BusinessAttributeType.valueObject &&
        nextVoId.trim().isNotEmpty) {
      nextVoId = voIdByTechLower[nextVoId.trim().toLowerCase()] ?? nextVoId;
    }
    var nextRefId = attr.referenceObjectId;
    if (attr.type == BusinessAttributeType.reference &&
        nextRefId.trim().isNotEmpty) {
      nextRefId =
          contractIdByTechLower[nextRefId.trim().toLowerCase()] ?? nextRefId;
    }
    final nextChildren = attr.children.isEmpty
        ? attr.children
        : [
            for (final c in attr.children)
              _resolveAttributeRefs(
                c,
                contractIdByTechLower: contractIdByTechLower,
                voIdByTechLower: voIdByTechLower,
              ),
          ];
    return attr.copyWith(
      valueObjectId: nextVoId,
      referenceObjectId: nextRefId,
      children: nextChildren,
    );
  }

  static JsonNode? _findContractEntryByTechName(
    DomainContracts contracts,
    String technicalName,
  ) {
    final needle = technicalName.trim().toLowerCase();
    for (final group in contracts.groups) {
      for (final entry in group.children) {
        if (DomainContracts.technicalNameOf(entry).toLowerCase() == needle) {
          return entry;
        }
      }
    }
    return null;
  }

  static String _insertContractEntryIntoYaml(
    String source, {
    required String groupName,
    required String technicalName,
    required String contractType,
  }) {
    final normalized = source.replaceAll('\r\n', '\n');
    final lines = normalized.trim().isEmpty
        ? <String>[]
        : (normalized.endsWith('\n')
              ? normalized.substring(0, normalized.length - 1).split('\n')
              : normalized.split('\n'));

    final groupHeaderPattern = RegExp('^${RegExp.escape(groupName)}\\s*:(?:\\s*#.*)?\$');
    final headerIndex = lines.indexWhere(groupHeaderPattern.hasMatch);
    final entryLine = '  $technicalName: $contractType';

    if (headerIndex < 0) {
      if (lines.isNotEmpty && lines.last.trim().isNotEmpty) {
        lines.add('');
      }
      lines
        ..add('$groupName:')
        ..add(entryLine);
    } else {
      var insertAt = headerIndex + 1;
      while (insertAt < lines.length) {
        final line = lines[insertAt];
        if (line.trim().isNotEmpty &&
            !line.startsWith(' ') &&
            !line.startsWith('\t')) {
          break;
        }
        insertAt++;
      }
      while (insertAt > headerIndex + 1 && lines[insertAt - 1].trim().isEmpty) {
        insertAt--;
      }
      lines.insert(insertAt, entryLine);
    }

    return '${lines.join('\n')}\n';
  }

  /// Fusionne les règles d'un contrat. `saved[i]` est la version enregistrée de
  /// `incoming[i]`, et `recoded` décrit les codes attribués ou rapprochés.
  static ({
    List<BusinessRuleSpec> rules,
    List<BusinessRuleSpec> saved,
    List<String> recoded,
    int addedOrUpdated,
  })
  _mergeBusinessRules({
    required List<BusinessRuleSpec> existing,
    required List<BusinessRuleSpec> incoming,
    required ReverseDesignConflictStrategy strategy,
    required String Function(BusinessRuleSpec rule) freeCode,
  }) {
    final overwriting =
        strategy == ReverseDesignConflictStrategy.overwriteExisting;
    final plan = _alignItems<BusinessRuleSpec>(
      existing,
      incoming,
      name: (r) => r.title,
      code: (r) => r.code,
      overwriting: overwriting,
      freeCode: freeCode,
    );
    final merged = List<BusinessRuleSpec>.from(existing);
    for (final MapEntry(key: i, value: code) in plan.recodedExisting.entries) {
      merged[i] = merged[i].copyWith(code: code);
    }
    final usedIds = <String>{for (final r in existing) r.id};
    final savedIndexes = <int>[];
    var count = plan.recodedExisting.length;
    for (var i = 0; i < incoming.length; i++) {
      final rule = incoming[i].copyWith(code: plan.codes[i]);
      final idx = plan.indexes[i] >= 0
          ? plan.indexes[i]
          : merged.indexWhere(
              (r) => r.title.toLowerCase() == rule.title.toLowerCase(),
            );
      if (idx < 0) {
        // L'id d'audit dépend du rang de la règle : une règle insérée peut
        // reprendre celui d'une règle déjà importée.
        savedIndexes.add(merged.length);
        merged.add(rule.copyWith(id: _ensureUniqueId(rule.id, usedIds)));
        count++;
        continue;
      }
      savedIndexes.add(idx);
      final cur = merged[idx];
      if (overwriting) {
        // Le détail rédigé dans SpecForge n'existe pas dans l'audit.
        merged[idx] = rule.copyWith(
          id: cur.id,
          active: cur.active,
          parentRuleCode: _keepText(rule.parentRuleCode, cur.parentRuleCode),
          examples: _keepList(rule.examples, cur.examples),
          detailedSpec: _keepText(rule.detailedSpec, cur.detailedSpec),
          detailAttachments: cur.detailAttachments,
          detailChatMessages: cur.detailChatMessages,
        );
        count++;
      } else if (strategy == ReverseDesignConflictStrategy.smartMerge) {
        final enriched = cur.copyWith(
          description: _keepText(cur.description, rule.description),
          trigger: _keepText(cur.trigger, rule.trigger),
          condition: _keepText(cur.condition, rule.condition),
          effect: _keepText(cur.effect, rule.effect),
          errorMessage: _keepText(cur.errorMessage, rule.errorMessage),
          examples: _keepList(cur.examples, rule.examples),
          detailedSpec: _keepText(cur.detailedSpec, rule.detailedSpec),
          targetAttributes: _mergeUniqueStrings(
            cur.targetAttributes,
            rule.targetAttributes,
          ),
        );
        if (enriched != cur) {
          merged[idx] = enriched;
          count++;
        }
      }
    }
    return (
      rules: merged,
      saved: [for (final i in savedIndexes) merged[i]],
      recoded: plan.notes,
      addedOrUpdated: count,
    );
  }

  /// Rapproche [incoming] de [existing] par nom, puis par code.
  ///
  /// Un code seul ne suffit pas quand l'audit décrit ailleurs l'élément qui le
  /// portait : l'audit a été renuméroté et il s'agit d'un nouvel élément.
  static ({
    /// Rang dans [existing] de chaque élément d'audit, `-1` s'il est nouveau.
    List<int> indexes,

    /// Code à enregistrer pour chaque élément d'audit.
    List<String> codes,

    /// Codes à redonner aux éléments existants évincés par un écrasement.
    Map<int, String> recodedExisting,

    /// Code d'audit (minuscules) -> code enregistré, s'ils diffèrent.
    Map<String, String> codeByAuditCode,
    List<String> notes,
  })
  _alignItems<T>(
    List<T> existing,
    List<T> incoming, {
    required String Function(T) name,
    required String Function(T) code,
    bool overwriting = false,
    String Function(T)? freeCode,
  }) {
    String key(String raw) => raw.trim().toLowerCase();
    final incomingNames = <String>{for (final i in incoming) key(name(i))};
    final indexes = <int>[
      for (final item in incoming)
        key(name(item)).isEmpty
            ? -1
            : existing.indexWhere((e) => key(name(e)) == key(name(item))),
    ];
    final claimed = indexes.toSet();
    final notes = <String>[];
    for (var i = 0; i < incoming.length; i++) {
      final wanted = key(code(incoming[i]));
      if (indexes[i] >= 0 || wanted.isEmpty) continue;
      final index = existing.indexed
          .where(
            (e) =>
                key(code(e.$2)) == wanted &&
                !claimed.contains(e.$1) &&
                !incomingNames.contains(key(name(e.$2))),
          )
          .firstOrNull
          ?.$1;
      if (index == null) continue;
      indexes[i] = index;
      claimed.add(index);
      notes.add(
        '« ${name(incoming[i])} » rapproché de « ${name(existing[index])} » '
        'par son seul code ${code(incoming[i])}, à vérifier.',
      );
    }

    final used = <String>{
      for (final e in existing) key(code(e)),
      for (final i in incoming) key(code(i)),
    };
    final kept = <String>{for (final e in existing) key(code(e))};
    final codes = <String>[];
    for (var i = 0; i < incoming.length; i++) {
      final audited = code(incoming[i]);
      if (audited.trim().isEmpty || overwriting) {
        codes.add(
          audited.trim().isEmpty && indexes[i] >= 0
              ? code(existing[indexes[i]])
              : audited,
        );
      } else if (indexes[i] >= 0) {
        final current = code(existing[indexes[i]]);
        codes.add(current.trim().isEmpty ? audited : current);
      } else if (kept.add(key(audited))) {
        codes.add(audited);
      } else {
        final next =
            freeCode?.call(incoming[i]) ?? _freeCode(audited, used);
        codes.add(next);
        notes.add(
          '« ${name(incoming[i])} » enregistré sous $next, car $audited '
          'désigne déjà un autre élément.',
        );
      }
    }

    final recodedExisting = <int, String>{};
    if (overwriting) {
      final audited = <String>{for (final i in incoming) key(code(i))};
      for (final (i, item) in existing.indexed) {
        if (claimed.contains(i) ||
            key(code(item)).isEmpty ||
            !audited.contains(key(code(item)))) {
          continue;
        }
        final next = _freeCode(code(item), used);
        recodedExisting[i] = next;
        notes.add(
          '« ${name(item)} », absent de l’audit, passe de ${code(item)} à $next.',
        );
      }
    }
    return (
      indexes: indexes,
      codes: codes,
      recodedExisting: recodedExisting,
      codeByAuditCode: <String, String>{
        for (var i = 0; i < incoming.length; i++)
          if (key(code(incoming[i])) != key(codes[i]))
            key(code(incoming[i])): codes[i],
      },
      notes: notes,
    );
  }

  /// Prochain code libre de la même série que [code] (`UC-007` → `UC-008`),
  /// aussitôt réservé dans [used] (codes en minuscules).
  static String _freeCode(String code, Set<String> used) {
    final match = RegExp(r'^(.*?)(\d+)$').firstMatch(code.trim());
    final prefix = match?.group(1) ?? '${code.trim()}-';
    final digits = match?.group(2) ?? '1';
    for (var n = int.parse(digits) + 1; ; n++) {
      final candidate = '$prefix${n.toString().padLeft(digits.length, '0')}';
      if (used.add(candidate.toLowerCase())) return candidate;
    }
  }

  static String _replaceRuleCodes(
    String text,
    Map<String, ({String id, String code})> renumbered,
  ) {
    if (renumbered.isEmpty) return text;
    final codes = renumbered.keys.map(RegExp.escape).join('|');
    // Une seule passe : un code remplacé ne doit pas l'être une seconde fois.
    return text.replaceAllMapped(
      RegExp('(?<![\\w-])(?:$codes)(?![\\w-])', caseSensitive: false),
      (m) => renumbered[m.group(0)!.toLowerCase()]!.code,
    );
  }

  static Map<String, Object?> _remapLinks(
    Map<String, Object?> item,
    Map<String, String> useCaseRefs,
    Map<String, String> ruleRefs,
    Map<String, String> sagaRefs,
  ) {
    Object? remap(Object? raw, Map<String, String> refs) => switch (raw) {
      final String ref => refs[ref.trim().toLowerCase()] ?? ref,
      final List<Object?> list => [for (final e in list) remap(e, refs)],
      _ => raw,
    };
    return <String, Object?>{
      for (final e in item.entries)
        e.key: switch (e.key) {
          'linkedUseCaseCodes' ||
          'linkedUseCaseIds' => remap(e.value, useCaseRefs),
          'linkedBusinessRuleCodes' ||
          'linkedBusinessRuleIds' => remap(e.value, ruleRefs),
          'linkedSagaCodes' ||
          'linkedSagaIds' => remap(e.value, sagaRefs),
          _ => e.value,
        },
    };
  }

  static Iterable<JsonNode> _withDescendants(Iterable<JsonNode> nodes) sync* {
    for (final node in nodes) {
      yield node;
      yield* _withDescendants(node.children);
    }
  }

  static BusinessObjectSpec _dedupeInheritedOnSmartMerge({
    required BusinessObjectSpec current,
    required BusinessObjectSpec incoming,
    required List<BusinessAttribute> inheritedAttributes,
    required Set<String> ancestorIdsAndTechs,
  }) {
    final incomingAttrNames = <String>{
      for (final a in incoming.attributes) a.name.toLowerCase(),
    };
    final inheritedByName = <String, BusinessAttribute>{
      for (final a in inheritedAttributes) a.name.toLowerCase(): a,
    };

    final nextAttributes = <BusinessAttribute>[
      for (final attr in current.attributes)
        if (incomingAttrNames.contains(attr.name.toLowerCase()) ||
            !_sameInheritedAttribute(
              attr,
              inheritedByName[attr.name.toLowerCase()],
            ))
          attr,
    ];

    final nextRelations = <BusinessRelation>[
      for (final rel in current.relations)
        if (!inheritedByName.containsKey(rel.name.toLowerCase()) &&
            !_isLegacyInheritanceRelation(rel, ancestorIdsAndTechs))
          rel,
    ];

    return current.copyWith(
      attributes: nextAttributes,
      relations: nextRelations,
    );
  }

  static bool _isLegacyInheritanceRelation(
    BusinessRelation rel,
    Set<String> ancestorIdsAndTechs,
  ) {
    final nameLower = rel.name.trim().toLowerCase();
    if (nameLower == 'extends') return true;
    if (nameLower.startsWith('inherits') &&
        ancestorIdsAndTechs.contains(rel.targetObjectId.trim().toLowerCase())) {
      return true;
    }
    return false;
  }

  static bool _sameInheritedAttribute(
    BusinessAttribute a,
    BusinessAttribute? b,
  ) {
    if (b == null) return false;
    if (a.name.toLowerCase() != b.name.toLowerCase() ||
        a.type != b.type ||
        a.required != b.required ||
        a.nullable != b.nullable ||
        a.isArray != b.isArray ||
        a.referenceObjectId.toLowerCase() != b.referenceObjectId.toLowerCase() ||
        a.valueObjectId.toLowerCase() != b.valueObjectId.toLowerCase() ||
        a.enumValues.length != b.enumValues.length ||
        a.children.length != b.children.length) {
      return false;
    }
    for (var i = 0; i < a.enumValues.length; i++) {
      if (a.enumValues[i] != b.enumValues[i]) return false;
    }
    for (var i = 0; i < a.children.length; i++) {
      if (!_sameInheritedAttribute(a.children[i], b.children[i])) return false;
    }
    return true;
  }

  /// Complète [previous] depuis l'audit. Seuls les schémas de requête et de
  /// réponse, qui décrivent le contrat technique réel, suivent l'audit.
  static OutboundCallDetails _preserveOutboundSmartMergeCustomizations({
    required OutboundCallDetails previous,
    required OutboundCallDetails updated,
  }) {
    // Les identifiants existants sont gardés : l'import en génère de nouveaux.
    List<OutboundFieldMappingRule> mergeFieldRules(
      List<OutboundFieldMappingRule> kept,
      List<OutboundFieldMappingRule> audited,
    ) {
      String key(OutboundFieldMappingRule r) =>
          '${r.sourcePath.trim().toLowerCase()}->${r.targetPath.trim().toLowerCase()}';
      final known = <String>{for (final r in kept) key(r)};
      return <OutboundFieldMappingRule>[
        ...kept,
        for (final r in audited)
          if (!known.contains(key(r))) r,
      ];
    }

    final knownErrors = <String>{
      for (final e in previous.errorMappings)
        e.externalStatusOrCode.trim().toLowerCase(),
    };
    return previous.copyWith(
      title: _keepText(previous.title, updated.title),
      description: _keepText(previous.description, updated.description),
      operationId: _keepText(previous.operationId, updated.operationId),
      tags: _keepList(previous.tags, updated.tags),
      targetServiceId: previous.targetServiceId ?? updated.targetServiceId,
      outboundPortName: _keepText(
        previous.outboundPortName,
        updated.outboundPortName,
      ),
      outboundPortMethod: _keepText(
        previous.outboundPortMethod,
        updated.outboundPortMethod,
      ),
      requestDomainEntryId:
          previous.requestDomainEntryId ?? updated.requestDomainEntryId,
      responseDomainEntryId:
          previous.responseDomainEntryId ?? updated.responseDomainEntryId,
      asyncProtocol: _keepText(previous.asyncProtocol, updated.asyncProtocol),
      messageName: _keepText(previous.messageName, updated.messageName),
      contentType: _keepText(previous.contentType, updated.contentType),
      correlationId: _keepText(previous.correlationId, updated.correlationId),
      graphqlEndpoint: _keepText(
        previous.graphqlEndpoint,
        updated.graphqlEndpoint,
      ),
      requestSource: updated.requestSource,
      responsesSource: updated.responsesSource,
      requestPropertyMeta: _mergePropertyMeta(
        previous.requestPropertyMeta,
        updated.requestPropertyMeta,
      ),
      responsePropertyMeta: _mergePropertyMeta(
        previous.responsePropertyMeta,
        updated.responsePropertyMeta,
      ),
      resilience:
          previous.resilience == OutboundResiliencePolicy.defaults ||
              previous.resilience == OutboundResiliencePolicy.writeDefaults
          ? updated.resilience
          : previous.resilience,
      serviceId: previous.serviceId ?? updated.serviceId,
      requestMappings: mergeFieldRules(
        previous.requestMappings,
        updated.requestMappings,
      ),
      responseMappings: mergeFieldRules(
        previous.responseMappings,
        updated.responseMappings,
      ),
      errorMappings: <OutboundErrorMappingRule>[
        ...previous.errorMappings,
        for (final e in updated.errorMappings)
          if (!knownErrors.contains(e.externalStatusOrCode.trim().toLowerCase()))
            e,
      ],
      linkedUseCaseIds: _mergeUniqueStrings(
        previous.linkedUseCaseIds,
        updated.linkedUseCaseIds,
      ),
      linkedBusinessRuleIds: _mergeUniqueStrings(
        previous.linkedBusinessRuleIds,
        updated.linkedBusinessRuleIds,
      ),
      linkedSagaIds: _mergeUniqueStrings(
        previous.linkedSagaIds,
        updated.linkedSagaIds,
      ),
    );
  }

  static Map<String, EndpointPropertyMeta> _mergePropertyMeta(
    Map<String, EndpointPropertyMeta> kept,
    Map<String, EndpointPropertyMeta> audited,
  ) => <String, EndpointPropertyMeta>{
    ...audited,
    for (final e in kept.entries)
      e.key: EndpointPropertyMeta(
        description: _keepText(
          e.value.description,
          audited[e.key]?.description ?? '',
        ),
        example: _keepText(e.value.example, audited[e.key]?.example ?? ''),
        format: _keepText(e.value.format, audited[e.key]?.format ?? ''),
        deprecated: e.value.deprecated,
      ),
  };

  /// Même politique que [_preserveOutboundSmartMergeCustomizations].
  static EndpointDetails _preserveInboundSmartMergeCustomizations({
    required EndpointDetails previous,
    required EndpointDetails updated,
  }) => previous.copyWith(
    title: _keepText(previous.title, updated.title),
    description: _keepText(previous.description, updated.description),
    operationId: _keepText(previous.operationId, updated.operationId),
    security: _keepText(previous.security, updated.security),
    tags: _keepList(previous.tags, updated.tags),
    asyncProtocol: _keepText(previous.asyncProtocol, updated.asyncProtocol),
    messageName: _keepText(previous.messageName, updated.messageName),
    contentType: _keepText(previous.contentType, updated.contentType),
    correlationId: _keepText(previous.correlationId, updated.correlationId),
    graphqlEndpoint: _keepText(
      previous.graphqlEndpoint,
      updated.graphqlEndpoint,
    ),
    requestSource: updated.requestSource,
    responsesSource: updated.responsesSource,
    requestPropertyMeta: _mergePropertyMeta(
      previous.requestPropertyMeta,
      updated.requestPropertyMeta,
    ),
    responsePropertyMeta: _mergePropertyMeta(
      previous.responsePropertyMeta,
      updated.responsePropertyMeta,
    ),
    serviceId: previous.serviceId ?? updated.serviceId,
    linkedUseCaseIds: _mergeUniqueStrings(
      previous.linkedUseCaseIds,
      updated.linkedUseCaseIds,
    ),
    linkedBusinessRuleIds: _mergeUniqueStrings(
      previous.linkedBusinessRuleIds,
      updated.linkedBusinessRuleIds,
    ),
    linkedSagaIds: _mergeUniqueStrings(
      previous.linkedSagaIds,
      updated.linkedSagaIds,
    ),
  );
}
