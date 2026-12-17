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
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_layer_spec.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/usecase_orchestration_spec.dart';
import '../models/value_object_spec.dart';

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

  /// Si `true`, met à jour / remplace les éléments existants de même nom technique
  /// ou signature ; si `false`, préserve l'existant et ajoute uniquement les nouveaux éléments.
  final bool overwriteExisting;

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
  );
}

/// Compteurs détaillés des éléments importés dans les 5 assistants backend.
@immutable
class ReverseDesignBackendImportStats {
  /// Crée le bilan chiffré d'un import Reverse Design Backend.
  const ReverseDesignBackendImportStats({
    this.domainCreated = false,
    this.sharedValueObjectsImported = 0,
    this.domainValueObjectsImported = 0,
    this.contractsImported = 0,
    this.domainLayersImported = 0,
    this.businessRulesImported = 0,
    this.outboundCallsImported = 0,
    this.outboundMappingsRulesImported = 0,
    this.useCasesImported = 0,
    this.sagasImported = 0,
    this.cartographyImported = 0,
    this.inboundEndpointsImported = 0,
  });

  /// Indique si un nouveau [FunctionalDomain] a été créé lors de l'import.
  final bool domainCreated;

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

  /// Cas d'usage CQRS importés dans « Cas d’usage & orchestration ».
  final int useCasesImported;

  /// Sagas importées dans « Cas d’usage & orchestration ».
  final int sagasImported;

  /// Fiches de cartographie Bounded Context importées.
  final int cartographyImported;

  /// Routes REST / canaux AsyncAPI importés dans « Points d’entrée entrants ».
  final int inboundEndpointsImported;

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
      if (contractsImported > 0) '$contractsImported contrat(s)',
      if (totalValueObjectsImported > 0) '$totalValueObjectsImported VO',
      if (outboundCallsImported > 0) '$outboundCallsImported appel(s) sortant(s)',
      if (useCasesImported > 0 || sagasImported > 0)
        '$useCasesImported UC${sagasImported > 0 ? ' · $sagasImported saga(s)' : ''}',
      if (inboundEndpointsImported > 0)
        '$inboundEndpointsImported endpoint(s) entrant(s)',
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
    required this.stats,
    List<String> warnings = const <String>[],
  }) : warnings = List<String>.unmodifiable(warnings);

  /// Nouveau [DomainCatalog] validé prêt à être persisté.
  final DomainCatalog catalog;

  /// Identifiant du domaine applicatif cible enrichi ou créé.
  final String domainId;

  /// Nom du domaine applicatif cible.
  final String domainName;

  /// Statistiques détaillées de l'import.
  final ReverseDesignBackendImportStats stats;

  /// Avertissements non bloquants rencontrés pendant la fusion.
  final List<String> warnings;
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

  /// Fusionne [bundle] dans [existing] selon [options], dans l'ordre exact des
  /// dépendances entre les 5 assistants backend :
  /// Value Objects → Modèles & Contrats → Cas d'usage & orchestration →
  /// Mapping sortant → Points d'entrée entrants.
  static ReverseDesignBackendImportResult mergeIntoCatalog({
    required DomainCatalog existing,
    required ReverseDesignBackendBundle bundle,
    required ReverseDesignBackendImportOptions options,
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final warnings = <String>[...bundle.warnings];
    final normalizedServiceId =
        (options.targetServiceId == null ||
            options.targetServiceId!.trim().isEmpty)
        ? null
        : options.targetServiceId!.trim();

    // 1. Résoudre ou créer le domaine cible.
    var domains = List<FunctionalDomain>.from(existing.domains);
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
            if (options.overwriteExisting) {
              sharedVos[existingIdx] = entry.spec.copyWith(
                id: sharedVos[existingIdx].id,
                clearServiceId: true,
              );
              sharedVosImported++;
            }
          } else {
            final safeId = _ensureUniqueId(entry.spec.id, usedIds);
            sharedVos.add(
              entry.spec.copyWith(id: safeId, clearServiceId: true),
            );
            sharedIndexByTech[key] = sharedVos.length - 1;
            sharedVosImported++;
          }
        } else {
          final existingIdx = domainIndexByTech[key];
          final scopedSpec = normalizedServiceId == null
              ? entry.spec
              : entry.spec.copyWith(serviceId: normalizedServiceId);
          if (existingIdx != null) {
            if (options.overwriteExisting) {
              domainVos[existingIdx] = scopedSpec.copyWith(
                id: domainVos[existingIdx].id,
              );
              domainVosImported++;
            }
          } else {
            final safeId = _ensureUniqueId(scopedSpec.id, usedIds);
            domainVos.add(scopedSpec.copyWith(id: safeId));
            domainIndexByTech[key] = domainVos.length - 1;
            domainVosImported++;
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

    // 3. Modèles & Contrats (DSL YAML + métadonnées + BusinessObjectSpec + DomainLayer + RG).
    var contractsImported = 0;
    var domainLayersImported = 0;
    var businessRulesImported = 0;

    if (options.importModelsContracts && bundle.contracts.isNotEmpty) {
      var contractsDoc = targetDomain.contracts ?? DomainContracts.empty;

      // Passe 1 : insérer les entrées manquantes dans la source YAML et mettre à jour ContractDetails.
      final importedEntriesByTechLower =
          <String, ReverseDesignBackendContractEntry>{};
      final newlyCreatedTechLower = <String>{};

      for (final entry in bundle.contracts) {
        final techLower = entry.technicalName.toLowerCase();
        importedEntriesByTechLower[techLower] = entry;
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

      // Mettre à jour ContractDetails pour les entrées importées.
      final nextDetails = Map<String, ContractDetails>.of(contractsDoc.details);
      for (final entry in bundle.contracts) {
        final techLower = entry.technicalName.toLowerCase();
        final node = nodeByTechLower[techLower];
        if (node == null) continue;
        final isNew = newlyCreatedTechLower.contains(techLower);
        if (!isNew && !options.overwriteExisting) continue;
        final currentDetail = nextDetails[node.id] ?? ContractDetails.defaults;
        nextDetails[node.id] = currentDetail.copyWith(
          title: entry.title,
          version: entry.version,
          serviceId: normalizedServiceId ?? currentDetail.serviceId,
        );
      }
      contractsDoc = contractsDoc.patch(contractsDoc.source, nextDetails);

      // Passe 3 : renseigner les attributs, relations, couche Domain et règles de gestion.
      for (final entry in bundle.contracts) {
        final techLower = entry.technicalName.toLowerCase();
        final node = nodeByTechLower[techLower];
        if (node == null) continue;
        final isNew = newlyCreatedTechLower.contains(techLower);
        if (!isNew && !options.overwriteExisting) continue;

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
        final resolvedObject = entry.object.copyWith(
          id: node.id,
          name: entry.title,
          technicalName: DomainContracts.technicalNameOf(node),
          attributes: resolvedAttrs,
          relations: resolvedRelations,
        );
        contractsDoc = contractsDoc.withModel(node.id, object: resolvedObject);
        contractsImported++;

        if (entry.hasDomainLayer &&
            HexagonalDomainLayerSpec.isEligibleType(node.type)) {
          final existingLayer = contractsDoc.domainLayerFor(node);
          if (isNew || options.overwriteExisting || existingLayer.isEmpty) {
            contractsDoc = contractsDoc.withDomainLayer(
              node.id,
              layer: entry.domainLayer!,
            );
            domainLayersImported++;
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
            overwriteExisting: options.overwriteExisting,
          );
          if (mergedRules.addedOrUpdated > 0) {
            contractsDoc = contractsDoc.withBusinessRules(
              node.id,
              mergedRules.rules,
            );
            businessRulesImported += mergedRules.addedOrUpdated;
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

    if (options.importUseCaseOrchestration &&
        (bundle.orchestration.cartography.isNotEmpty ||
            bundle.orchestration.useCases.isNotEmpty ||
            bundle.orchestration.sagas.isNotEmpty)) {
      final currentOrch =
          targetDomain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;

      final mergedCarto = List<BoundedContextUseCaseMap>.from(
        currentOrch.cartography,
      );
      for (final item in bundle.orchestration.cartography) {
        final idx = mergedCarto.indexWhere(
          (c) =>
              c.boundedContext.toLowerCase() ==
              item.boundedContext.toLowerCase(),
        );
        if (idx >= 0) {
          if (options.overwriteExisting) {
            mergedCarto[idx] = item.copyWith(id: mergedCarto[idx].id);
            cartographyImported++;
          }
        } else {
          mergedCarto.add(item);
          cartographyImported++;
        }
      }

      final mergedUseCases = List<ApplicationUseCaseSpec>.from(
        currentOrch.useCases,
      );
      for (final uc in bundle.orchestration.useCases) {
        final scopedUc = normalizedServiceId == null
            ? uc
            : uc.copyWith(serviceId: normalizedServiceId);
        final idx = mergedUseCases.indexWhere(
          (existingUc) =>
              existingUc.name.toLowerCase() == scopedUc.name.toLowerCase() ||
              (scopedUc.code.isNotEmpty &&
                  existingUc.code.toLowerCase() == scopedUc.code.toLowerCase()),
        );
        if (idx >= 0) {
          if (options.overwriteExisting) {
            mergedUseCases[idx] = scopedUc.copyWith(id: mergedUseCases[idx].id);
            useCasesImported++;
          }
        } else {
          mergedUseCases.add(scopedUc);
          useCasesImported++;
        }
      }

      final mergedSagas = List<OrchestrationSagaSpec>.from(currentOrch.sagas);
      for (final saga in bundle.orchestration.sagas) {
        final scopedSaga = normalizedServiceId == null
            ? saga
            : saga.copyWith(serviceId: normalizedServiceId);
        final idx = mergedSagas.indexWhere(
          (existingSaga) =>
              existingSaga.name.toLowerCase() == scopedSaga.name.toLowerCase() ||
              (scopedSaga.code.isNotEmpty &&
                  existingSaga.code.toLowerCase() ==
                      scopedSaga.code.toLowerCase()),
        );
        if (idx >= 0) {
          if (options.overwriteExisting) {
            mergedSagas[idx] = scopedSaga.copyWith(id: mergedSagas[idx].id);
            sagasImported++;
          }
        } else {
          mergedSagas.add(scopedSaga);
          sagasImported++;
        }
      }

      final nextOrch = currentOrch.copyWith(
        cartography: mergedCarto,
        useCases: mergedUseCases,
        sagas: mergedSagas,
      );
      nextOrch.validate();
      targetDomain = targetDomain.copyWith(useCaseOrchestration: nextOrch);
    }

    // Mettre à jour le domaine dans la liste avant la résolution Outbound (qui consulte catalog).
    domains[targetIndex] = targetDomain;
    final intermediateCatalog = existing.copyWith(
      domains: domains,
      sharedValueObjects: sharedVos,
    );

    // 5. Mapping sortant (appels externes REST & publications AsyncAPI + ACL).
    var outboundCallsImported = 0;
    var outboundMappingsRulesImported = 0;

    if (options.importOutboundMappings && bundle.outboundCalls.isNotEmpty) {
      var outboundDoc =
          targetDomain.outboundMappings ?? DomainOutboundMappings.empty;
      final existingSignatures = <String>{
        for (final call in outboundDoc.calls)
          '${DomainOutboundMappings.methodOf(call)} '
          '${DomainOutboundMappings.openApiPathOf(call)}',
      };
      final importedBundleSignatures = <String>{};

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
        if (!options.overwriteExisting && existingSignatures.contains(sig)) {
          continue;
        }
        try {
          final applied = OutboundMappingsAiAgent.applyPatch(
            outboundDoc,
            <String, Object?>{
              'calls': <Object?>[call.rawPatchItem],
            },
            domain: targetDomain,
            catalog: intermediateCatalog,
            externalTypes: externalTypes,
          );
          outboundDoc = applied.document;
          existingSignatures.add(sig);
          importedBundleSignatures.add(sig);
          outboundCallsImported++;
          outboundMappingsRulesImported += call.mappingsCount;
          if (normalizedServiceId != null) {
            final matchingNode = outboundDoc.calls
                .where(
                  (c) =>
                      '${DomainOutboundMappings.methodOf(c)} '
                          '${DomainOutboundMappings.openApiPathOf(c)}' ==
                      sig,
                )
                .firstOrNull;
            if (matchingNode != null) {
              final detail = outboundDoc.detailsFor(matchingNode.id);
              outboundDoc = outboundDoc.withDetails(
                matchingNode.id,
                detail.copyWith(serviceId: normalizedServiceId),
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
    }

    // 6. Points d'entrée entrants (Routes REST & consommateurs AsyncAPI).
    var inboundEndpointsImported = 0;
    final reverseDesignModerationEntries = <ReverseSpecModerationEntry>[];

    if (options.importInboundEndpoints && bundle.inboundEndpoints.isNotEmpty) {
      var inboundDoc =
          targetDomain.inboundEndpoints ?? DomainInboundEndpoints.empty;
      final existingSignatures = <String>{
        for (final ep in inboundDoc.endpoints)
          '${DomainInboundEndpoints.methodOf(ep)} '
          '${DomainInboundEndpoints.openApiPathOf(ep)}',
      };

      for (final ep in bundle.inboundEndpoints) {
        final sig =
            '${ep.method} '
            '${Yaml2JsonSchemasParser.parseEndpointUrl(ep.path).openApiPath}';
        final alreadyExisted = existingSignatures.contains(sig);
        if (!options.overwriteExisting && alreadyExisted) {
          continue;
        }
        try {
          final applied = InboundEndpointsAiAgent.applyPatch(
            inboundDoc,
            <String, Object?>{
              'endpoints': <Object?>[ep.rawPatchItem],
            },
            externalTypes: externalTypes,
          );
          inboundDoc = applied.document;
          existingSignatures.add(sig);
          inboundEndpointsImported++;
          final matchingNode = inboundDoc.endpoints
              .where(
                (node) =>
                    '${DomainInboundEndpoints.methodOf(node)} '
                        '${DomainInboundEndpoints.openApiPathOf(node)}' ==
                    sig,
              )
              .firstOrNull;
          if (matchingNode != null) {
            if (normalizedServiceId != null) {
              final detail = inboundDoc.detailsFor(matchingNode.id);
              inboundDoc = inboundDoc.withDetails(
                matchingNode.id,
                detail.copyWith(serviceId: normalizedServiceId),
              );
            }
            reverseDesignModerationEntries.add(
              ReverseSpecModerationEntry(
                artifactKind: ReverseSpecArtifactKind.inboundEndpoint,
                artifactId: matchingNode.id,
                origin: ReverseSpecModerationOrigin.reverseDesign,
                changeKind: alreadyExisted
                    ? ReverseSpecChangeKind.modified
                    : ReverseSpecChangeKind.added,
                assessment: ReverseSpecAssessment.observed,
                sourceContext: targetDomain.name,
              ),
            );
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

    final nextModeration = reverseDesignModerationEntries.isEmpty
        ? existing.reverseSpecModeration
        : existing.reverseSpecModeration.mergeOverwriting(
            ReverseSpecModerationRegistry.fromEntries(
              reverseDesignModerationEntries,
            ),
          );

    final stats = ReverseDesignBackendImportStats(
      domainCreated: domainCreated,
      sharedValueObjectsImported: sharedVosImported,
      domainValueObjectsImported: domainVosImported,
      contractsImported: contractsImported,
      domainLayersImported: domainLayersImported,
      businessRulesImported: businessRulesImported,
      outboundCallsImported: outboundCallsImported,
      outboundMappingsRulesImported: outboundMappingsRulesImported,
      useCasesImported: useCasesImported,
      sagasImported: sagasImported,
      cartographyImported: cartographyImported,
      inboundEndpointsImported: inboundEndpointsImported,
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
      stats: stats,
      warnings: warnings,
    );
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

  static ({List<BusinessRuleSpec> rules, int addedOrUpdated})
  _mergeBusinessRules({
    required List<BusinessRuleSpec> existing,
    required List<BusinessRuleSpec> incoming,
    required bool overwriteExisting,
  }) {
    final merged = List<BusinessRuleSpec>.from(existing);
    var count = 0;
    for (final rule in incoming) {
      final idx = merged.indexWhere(
        (r) =>
            r.code.toLowerCase() == rule.code.toLowerCase() ||
            r.title.toLowerCase() == rule.title.toLowerCase(),
      );
      if (idx >= 0) {
        if (overwriteExisting) {
          merged[idx] = rule.copyWith(id: merged[idx].id);
          count++;
        }
      } else {
        merged.add(rule);
        count++;
      }
    }
    return (rules: merged, addedOrUpdated: count);
  }
}
