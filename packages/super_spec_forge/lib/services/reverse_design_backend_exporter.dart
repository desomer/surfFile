/// Exporteur et synchroniseur déterministe d'un domaine applicatif Design
/// ([DomainCatalog] / [FunctionalDomain]) vers le bundle multi-fichiers
/// `reverse-design-backend/` (`index.json`, `value-objects.json`,
/// `models-contracts.json`, `outbound-mapping.json`,
/// `usecases-orchestration.json`, `inbound-endpoints.json`)
/// ([ReverseDesignBackendExporter], [ReverseDesignBackendExportResult]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_layer_spec.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_forge_project.dart';
import '../models/usecase_orchestration_spec.dart';
import '../models/value_object_spec.dart';
import 'reverse_design_backend_bundle_loader.dart';

/// Résultat d'une synchronisation ou d'un export vers `reverse-design-backend/`.
@immutable
class ReverseDesignBackendExportResult {
  /// Construit un résultat d'export Reverse Design Backend.
  ReverseDesignBackendExportResult({
    required this.directoryPath,
    required this.domainId,
    required this.domainCode,
    required this.domainName,
    required List<String> writtenFiles,
    required this.valueObjectsCount,
    required this.contractsCount,
    required this.outboundCallsCount,
    required this.useCasesCount,
    required this.sagasCount,
    required this.inboundEndpointsCount,
  }) : writtenFiles = List<String>.unmodifiable(writtenFiles);

  /// Dossier cible écrit sur disque.
  final String directoryPath;

  /// Identifiant du domaine exporté.
  final String domainId;

  /// Code du domaine exporté.
  final String domainCode;

  /// Nom du domaine exporté.
  final String domainName;

  /// Chemins relatifs des fichiers JSON écrits.
  final List<String> writtenFiles;

  /// Nombre de Value Objects exportés.
  final int valueObjectsCount;

  /// Nombre de contrats exportés.
  final int contractsCount;

  /// Nombre d'appels sortants exportés.
  final int outboundCallsCount;

  /// Nombre de Use Cases CQRS exportés.
  final int useCasesCount;

  /// Nombre de Sagas exportées.
  final int sagasCount;

  /// Nombre d'endpoints entrants exportés.
  final int inboundEndpointsCount;
}

/// Exporte un domaine du [DomainCatalog] au format multi-fichiers
/// `reverse-design-backend/` compatible avec [ReverseDesignBackendBundleLoader].
abstract final class ReverseDesignBackendExporter {
  /// Construit en mémoire les 6 fichiers JSON (`nom -> Map JSON`) pour [domain].
  ///
  /// Lorsque [existingDiskFiles] est fourni (map nom relatif -> JSON décodé),
  /// les métadonnées d'audit existantes (`audit`, `coverage`, `openQuestions`,
  /// `evidence`, ainsi que `assessment` / `evidenceRefs` par élément) sont
  /// préservées.
  static Map<String, Map<String, Object?>> buildFiles({
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    String? serviceIdFilter,
    SpecForgeProject? referenceSpecProject,
    Map<String, Map<String, Object?>> existingDiskFiles =
        const <String, Map<String, Object?>>{},
  }) {
    final existingIndex =
        existingDiskFiles[ReverseDesignBackendBundleLoader.indexFileName];
    final existingVo =
        existingDiskFiles[ReverseDesignBackendBundleLoader.valueObjectsFileName];
    final existingContracts =
        existingDiskFiles[ReverseDesignBackendBundleLoader
            .modelsContractsFileName];
    final existingOutbound =
        existingDiskFiles[ReverseDesignBackendBundleLoader
            .outboundMappingFileName];
    final existingOrchestration =
        existingDiskFiles[ReverseDesignBackendBundleLoader
            .useCasesOrchestrationFileName];
    final existingInbound =
        existingDiskFiles[ReverseDesignBackendBundleLoader
            .inboundEndpointsFileName];

    // Index des provenances existantes par clé stable pour préserver evidenceRefs/assessment.
    final voMetaByTech = _indexByKey(
      existingVo?['valueObjects'],
      (m) => _str(m['technicalName']).toLowerCase(),
    );
    final contractMetaByTech = _indexByKey(
      existingContracts?['contracts'] ?? existingContracts?['models'],
      (m) => _str(m['technicalName']).toLowerCase(),
    );
    final outboundMetaBySig = _indexByKey(
      existingOutbound?['calls'] ?? existingOutbound?['outboundCalls'],
      (m) =>
          '${_str(m['method']).toUpperCase()} ${_normalizeSigPath(_str(m['path']))}',
    );
    final ucMetaByCodeOrName = _indexByKey(
      existingOrchestration?['useCases'],
      (m) => _str(m['code']).isNotEmpty
          ? _str(m['code']).toLowerCase()
          : _str(m['name']).toLowerCase(),
    );
    final sagaMetaByCodeOrName = _indexByKey(
      existingOrchestration?['sagas'],
      (m) => _str(m['code']).isNotEmpty
          ? _str(m['code']).toLowerCase()
          : _str(m['name']).toLowerCase(),
    );
    final inboundMetaBySig = _indexByKey(
      existingInbound?['endpoints'] ?? existingInbound?['inboundEndpoints'],
      (m) =>
          '${_str(m['method']).toUpperCase()} ${_normalizeSigPath(_str(m['path']))}',
    );

    // Provenance du fichier existant, sinon celle relevée à l'import. Un élément
    // créé dans SpecForge n'a été observé nulle part dans le code.
    Map<String, Object?> provenance(
      Map<String, Object?>? prev,
      ReverseSpecArtifactKind kind,
      String id,
    ) {
      if (prev != null) {
        return <String, Object?>{
          'assessment': _str(prev['assessment']).isNotEmpty
              ? _str(prev['assessment'])
              : ReverseSpecAssessment.observed.name,
          if (prev['evidenceRefs'] is List) 'evidenceRefs': prev['evidenceRefs'],
        };
      }
      final known = catalog.reverseSpecModeration.entryFor(kind, id);
      return <String, Object?>{
        'assessment':
            (known?.assessment ?? ReverseSpecAssessment.documentedOnly).name,
        if (known != null && known.evidenceRefs.isNotEmpty)
          'evidenceRefs': known.evidenceRefs,
      };
    }

    // Tables de résolution ID -> code/technicalName
    final voTechById = <String, String>{
      for (final vo in catalog.sharedValueObjects) vo.id: vo.technicalName,
      for (final vo in domain.valueObjects) vo.id: vo.technicalName,
    };
    final contractsDoc = domain.contracts ?? DomainContracts.empty;
    final contractTechById = <String, String>{};
    for (final group in contractsDoc.groups) {
      for (final entry in group.children) {
        contractTechById[entry.id] = DomainContracts.technicalNameOf(entry);
      }
    }

    final orch = domain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;
    final ucCodeById = <String, String>{
      for (final uc in orch.useCases) uc.id: uc.code.isNotEmpty ? uc.code : uc.name,
    };
    final sagaCodeById = <String, String>{
      for (final saga in orch.sagas)
        saga.id: saga.code.isNotEmpty ? saga.code : saga.name,
    };
    final ruleCodeById = <String, String>{};
    for (final entry in contractsDoc.businessRules.entries) {
      for (final r in entry.value) {
        ruleCodeById[r.id] = r.code.isNotEmpty ? r.code : r.id;
      }
    }
    if (referenceSpecProject != null) {
      for (final feat in referenceSpecProject.allFeatures) {
        for (final r in feat.businessRules) {
          ruleCodeById.putIfAbsent(r.id, () => r.code.isNotEmpty ? r.code : r.id);
        }
      }
    }

    final serviceById = <String, Microservice>{
      for (final s in catalog.microservices) s.id: s,
    };

    // 1. Value Objects
    final exportedVos = <Map<String, Object?>>[];
    void addVo(ValueObjectSpec vo, String scope) {
      final prev = voMetaByTech[vo.technicalName.toLowerCase()];
      exportedVos.add(<String, Object?>{
        'id': vo.id,
        'scope': scope,
        'technicalName': vo.technicalName,
        'name': vo.name,
        if (vo.description.trim().isNotEmpty) 'description': vo.description,
        'category': vo.category,
        'version': vo.version,
        'kind': vo.kind.name,
        'primitiveType': vo.primitiveType.name,
        if (vo.enumValues.isNotEmpty) 'enumValues': vo.enumValues,
        if (vo.schemaConstraints.isNotEmpty)
          'schemaConstraints': vo.schemaConstraints.toJson(),
        if (vo.normalizationRules.isNotEmpty)
          'normalizationRules': vo.normalizationRules,
        if (vo.constraints.trim().isNotEmpty) 'constraints': vo.constraints,
        'fields': [
          for (final field in vo.fields)
            _exportAttribute(field, voTechById: voTechById, contractTechById: contractTechById),
        ],
        if (vo.crossFieldRules.isNotEmpty) 'crossFieldRules': vo.crossFieldRules,
        if (vo.examples.isNotEmpty)
          'examples': [for (final ex in vo.examples) ex.toJson()],
        ...provenance(prev, ReverseSpecArtifactKind.valueObject, vo.id),
      });
    }

    for (final vo in catalog.sharedValueObjects) {
      addVo(vo, 'shared');
    }
    for (final vo in domain.valueObjects) {
      addVo(vo, 'domain');
    }

    // 2. Modèles & Contrats
    final exportedContracts = <Map<String, Object?>>[];
    for (final group in contractsDoc.groups) {
      for (final node in group.children) {
        final detail = contractsDoc.details[node.id] ?? ContractDetails.defaults;
        if (!detail.matchesService(serviceIdFilter)) continue;
        final obj = contractsDoc.objectFor(node);
        final tech = DomainContracts.technicalNameOf(node);
        final prev = contractMetaByTech[tech.toLowerCase()];
        final layer = contractsDoc.domainLayers[node.id];
        final rules = contractsDoc.businessRules[node.id] ?? const <BusinessRuleSpec>[];
        final parentNode = contractsDoc.parentEntryOf(node);

        exportedContracts.add(<String, Object?>{
          'group': group.name,
          'contractType': node.type,
          'technicalName': tech,
          'title': detail.title.trim().isNotEmpty ? detail.title.trim() : obj.name,
          'version': detail.version,
          if (obj.description.trim().isNotEmpty) 'description': obj.description,
          'isAggregateRoot': obj.aggregateRoot,
          if (obj.lifecycleStates.isNotEmpty)
            'lifecycleStates': [
              for (final (i, s) in obj.lifecycleStates.indexed)
                // Un simple nom suffit tant qu'aucun détail n'est connu.
                if (obj.lifecycleTransitions.isEmpty &&
                    obj.lifecycleStates.every(
                      (s) =>
                          !s.isTerminal &&
                          s.description.isEmpty &&
                          (s.label.isEmpty || s.label == s.name),
                    ) &&
                    s.isInitial == (i == 0))
                  s.name
                else
                  <String, Object?>{
                    'name': s.name,
                    'label': s.effectiveLabel,
                    'isInitial': s.isInitial,
                    'isTerminal': s.isTerminal,
                    if (s.description.isNotEmpty) 'description': s.description,
                  },
            ],
          if (obj.lifecycleTransitions.isNotEmpty)
            'lifecycleTransitions': [
              for (final t in obj.lifecycleTransitions)
                <String, Object?>{
                  'fromState': t.fromState,
                  'toState': t.toState,
                  if (t.trigger.isNotEmpty) 'trigger': t.trigger,
                  if (t.guardSummary.isNotEmpty) 'guardSummary': t.guardSummary,
                },
            ],
          if (parentNode != null)
            'extends': DomainContracts.technicalNameOf(parentNode)
          else if (obj.extendsObjectId != null &&
              obj.extendsObjectId!.trim().isNotEmpty)
            'extends': obj.extendsObjectId!.trim(),
          'attributes': [
            for (final attr in obj.attributes)
              _exportAttribute(
                attr,
                voTechById: voTechById,
                contractTechById: contractTechById,
              ),
          ],
          if (obj.relations.isNotEmpty)
            'relations': [
              for (final rel in obj.relations)
                <String, Object?>{
                  'id': rel.id,
                  'name': rel.name,
                  'targetObject':
                      contractTechById[rel.targetObjectId] ?? rel.targetObjectId,
                  'cardinality': rel.cardinality.name,
                  'required': rel.required,
                  if (rel.description.trim().isNotEmpty)
                    'description': rel.description,
                  if (rel.inverseName.trim().isNotEmpty)
                    'inverseName': rel.inverseName,
                },
            ],
          if (rules.isNotEmpty)
            'businessRules': [
              for (final r in rules)
                <String, Object?>{
                  'id': r.id,
                  'code': r.code,
                  'title': r.title,
                  'category': r.category.name,
                  'priority': r.priority.name,
                  if (r.trigger.trim().isNotEmpty) 'trigger': r.trigger,
                  if (r.condition.trim().isNotEmpty) 'condition': r.condition,
                  if (r.effect.trim().isNotEmpty) 'effect': r.effect,
                  if (r.errorMessage.trim().isNotEmpty)
                    'errorMessage': r.errorMessage,
                  if (r.targetAttributes.isNotEmpty)
                    'targetAttributes': r.targetAttributes,
                  if (r.description.trim().isNotEmpty)
                    'description': r.description,
                  if (r.examples.isNotEmpty) 'examples': r.examples,
                  if (!r.active) 'active': false,
                  if (r.detailedSpec.trim().isNotEmpty)
                    'detailedSpec': r.detailedSpec,
                },
            ],
          if (layer != null &&
              layer.isNotEmpty &&
              HexagonalDomainLayerSpec.isEligibleType(node.type))
            'domainLayer': _exportDomainLayer(layer),
          ...provenance(prev, ReverseSpecArtifactKind.domainContract, node.id),
        });
      }
    }

    // 3. Mapping sortant
    final outboundDoc = domain.outboundMappings ?? DomainOutboundMappings.empty;
    final exportedOutbound = <Map<String, Object?>>[];
    for (final root in outboundDoc.roots) {
      final isDirectCall = DomainOutboundMappings.isCall(root);
      final groupName = isDirectCall ? 'external' : root.name;
      final callNodes = isDirectCall
          ? <JsonNode>[root]
          : [for (final c in root.children) if (DomainOutboundMappings.isCall(c)) c];
      for (final node in callNodes) {
        final detail = outboundDoc.detailsFor(node.id);
        if (!detail.matchesService(serviceIdFilter)) continue;
        final method = DomainOutboundMappings.methodOf(node);
        final path = DomainOutboundMappings.pathOf(node);
        final sig = '$method ${_normalizeSigPath(path)}';
        final prev = outboundMetaBySig[sig];
        final targetSvc = detail.targetServiceId != null
            ? serviceById[detail.targetServiceId!]
            : null;
        final reqModel = detail.requestDomainEntryId != null
            ? (contractTechById[detail.requestDomainEntryId!] ??
                  voTechById[detail.requestDomainEntryId!] ??
                  detail.requestDomainEntryId!)
            : '';
        final resModel = detail.responseDomainEntryId != null
            ? (contractTechById[detail.responseDomainEntryId!] ??
                  voTechById[detail.responseDomainEntryId!] ??
                  detail.responseDomainEntryId!)
            : '';

        exportedOutbound.add(<String, Object?>{
          'group': groupName,
          'method': method,
          'path': path,
          if (DomainOutboundMappings.isGraphQlCall(node) ||
              detail.graphqlEndpoint.trim().isNotEmpty)
            'graphqlEndpoint': detail.effectiveGraphQlEndpoint,
          if (detail.title.trim().isNotEmpty) 'title': detail.title,
          if (detail.operationId.trim().isNotEmpty)
            'operationId': detail.operationId,
          if (detail.description.trim().isNotEmpty)
            'description': detail.description,
          'version': detail.version,
          if (detail.tags.isNotEmpty) 'tags': detail.tags,
          if (targetSvc != null) 'targetService': targetSvc.serviceCode,
          if (detail.outboundPortName.trim().isNotEmpty)
            'outboundPortName': detail.outboundPortName,
          if (detail.outboundPortMethod.trim().isNotEmpty)
            'outboundPortMethod': detail.outboundPortMethod,
          if (reqModel.isNotEmpty) 'requestDomainModel': reqModel,
          if (resModel.isNotEmpty) 'responseDomainModel': resModel,
          if (detail.linkedUseCaseIds.isNotEmpty)
            'linkedUseCaseCodes': [
              for (final id in detail.linkedUseCaseIds) ucCodeById[id] ?? id,
            ],
          if (detail.linkedSagaIds.isNotEmpty)
            'linkedSagaCodes': [
              for (final id in detail.linkedSagaIds) sagaCodeById[id] ?? id,
            ],
          if (detail.linkedBusinessRuleIds.isNotEmpty)
            'linkedBusinessRuleCodes': [
              for (final id in detail.linkedBusinessRuleIds)
                ruleCodeById[id] ?? id,
            ],
          if (detail.asyncProtocol.trim().isNotEmpty)
            'asyncProtocol': detail.asyncProtocol,
          if (detail.messageName.trim().isNotEmpty)
            'messageName': detail.messageName,
          if (detail.contentType.trim().isNotEmpty)
            'contentType': detail.contentType,
          if (detail.correlationId.trim().isNotEmpty)
            'correlationId': detail.correlationId,
          'requestSource': detail.requestSource,
          'responsesSource': detail.responsesSource,
          if (detail.requestPropertyMeta.isNotEmpty)
            'requestPropertyMeta': {
              for (final e in detail.requestPropertyMeta.entries)
                e.key: e.value.toJson(),
            },
          if (detail.responsePropertyMeta.isNotEmpty)
            'responsePropertyMeta': {
              for (final e in detail.responsePropertyMeta.entries)
                e.key: e.value.toJson(),
            },
          'requestMappings': [
            for (final r in detail.requestMappings) r.toJson(),
          ],
          'responseMappings': [
            for (final r in detail.responseMappings) r.toJson(),
          ],
          'errorMappings': [for (final e in detail.errorMappings) e.toJson()],
          'resilience': detail.resilience.toJson(),
          ...provenance(prev, ReverseSpecArtifactKind.outboundCall, node.id),
        });
      }
    }

    // 4. Use Cases & Orchestration
    final domainServices = catalog.microservices
        .where((s) => s.domainId == domain.id)
        .toList(growable: false);
    final fnCodeByCapId = <String, String>{};
    for (final svc in domainServices) {
      for (final cap in svc.capabilities) {
        fnCodeByCapId[cap.id] = '${svc.serviceCode}:${cap.code}';
        for (final sub in cap.subCapabilities) {
          fnCodeByCapId[sub.id] = '${svc.serviceCode}:${cap.code}/${sub.code}';
        }
      }
    }

    final exportedUseCases = <Map<String, Object?>>[];
    for (final uc in orch.useCases) {
      if (!uc.matchesService(serviceIdFilter)) continue;
      final key = uc.code.isNotEmpty
          ? uc.code.toLowerCase()
          : uc.name.toLowerCase();
      final prev = ucMetaByCodeOrName[key];
      final fnCodes = <String>[
        for (final svc in domainServices)
          for (final cap in svc.capabilities) ...[
            if (cap.linkedUseCaseIds.contains(uc.id) &&
                fnCodeByCapId.containsKey(cap.id))
              fnCodeByCapId[cap.id]!,
            for (final sub in cap.subCapabilities)
              if (sub.linkedUseCaseIds.contains(uc.id) &&
                  fnCodeByCapId.containsKey(sub.id))
                fnCodeByCapId[sub.id]!,
          ],
      ];
      exportedUseCases.add(<String, Object?>{
        'id': uc.id,
        'code': uc.code,
        'name': uc.name,
        if (uc.title.trim().isNotEmpty) 'title': uc.title,
        'version': uc.version,
        if (uc.boundedContext.trim().isNotEmpty)
          'boundedContext': uc.boundedContext,
        'cqrsType': uc.cqrsType.name,
        if (uc.targetAggregate.trim().isNotEmpty)
          'targetAggregate': uc.targetAggregate,
        if (uc.businessGoal.trim().isNotEmpty) 'businessGoal': uc.businessGoal,
        'triggerInputs': [for (final f in uc.triggerInputs) f.toJson()],
        if (uc.businessRules.isNotEmpty) 'businessRules': uc.businessRules,
        if (uc.inboundPort.trim().isNotEmpty) 'inboundPort': uc.inboundPort,
        if (uc.outboundPorts.isNotEmpty) 'outboundPorts': uc.outboundPorts,
        if (uc.emittedEvents.isNotEmpty) 'emittedEvents': uc.emittedEvents,
        if (uc.detailedProcess.isNotEmpty)
          'detailedProcess': uc.detailedProcess,
        'outputs': [for (final f in uc.outputs) f.toJson()],
        if (uc.possibleErrors.isNotEmpty) 'possibleErrors': uc.possibleErrors,
        if (uc.scenarios.isNotEmpty)
          'scenarios': [for (final s in uc.scenarios) s.toJson()],
        if (uc.acceptanceCriteria.isNotEmpty)
          'acceptanceCriteria': uc.acceptanceCriteria,
        if (uc.nonGoals.isNotEmpty) 'nonGoals': uc.nonGoals,
        if (uc.concurrencyAndIdempotency.trim().isNotEmpty)
          'concurrencyAndIdempotency': uc.concurrencyAndIdempotency,
        if (fnCodes.isNotEmpty) 'applicationFunctionCodes': fnCodes,
        if (uc.linkedSpecRefs.isNotEmpty) 'linkedSpecRefs': uc.linkedSpecRefs,
        if (uc.usedObjects.isNotEmpty)
          'usedObjects': [for (final u in uc.usedObjects) u.toJson()],
        if (uc.designPatterns.isNotEmpty)
          'designPatterns': [for (final p in uc.designPatterns) p.toJson()],
        ...provenance(prev, ReverseSpecArtifactKind.useCaseOrchestration, uc.id),
      });
    }

    final exportedSagas = <Map<String, Object?>>[];
    for (final saga in orch.sagas) {
      if (!saga.matchesService(serviceIdFilter)) continue;
      final key = saga.code.isNotEmpty
          ? saga.code.toLowerCase()
          : saga.name.toLowerCase();
      final prev = sagaMetaByCodeOrName[key];
      exportedSagas.add(<String, Object?>{
        'id': saga.id,
        'code': saga.code,
        'name': saga.name,
        if (saga.title.trim().isNotEmpty) 'title': saga.title,
        'version': saga.version,
        if (saga.boundedContexts.isNotEmpty)
          'boundedContexts': saga.boundedContexts,
        'coordinationMode': saga.coordinationMode.name,
        if (saga.triggerEventOrCommand.trim().isNotEmpty)
          'triggerEventOrCommand': saga.triggerEventOrCommand,
        if (saga.correlationKey.trim().isNotEmpty)
          'correlationKey': saga.correlationKey,
        if (saga.failureRecoveryStrategy.trim().isNotEmpty)
          'failureRecoveryStrategy': saga.failureRecoveryStrategy,
        if (saga.mermaidDiagram.trim().isNotEmpty)
          'mermaidDiagram': saga.mermaidDiagram,
        if (saga.compensationMatrix.isNotEmpty)
          'compensationMatrix': [
            for (final r in saga.compensationMatrix) r.toJson(),
          ],
        if (saga.designPatterns.isNotEmpty)
          'designPatterns': [for (final p in saga.designPatterns) p.toJson()],
        ...provenance(prev, ReverseSpecArtifactKind.orchestrationSaga, saga.id),
      });
    }

    // 5. Points d'entrée entrants
    final inboundDoc = domain.inboundEndpoints ?? DomainInboundEndpoints.empty;
    final exportedInbound = <Map<String, Object?>>[];
    for (final root in inboundDoc.roots) {
      final isDirectEp = DomainInboundEndpoints.isEndpoint(root);
      final groupName = isDirectEp ? 'rest' : root.name;
      final epNodes = isDirectEp
          ? <JsonNode>[root]
          : [for (final c in root.children) if (DomainInboundEndpoints.isEndpoint(c)) c];
      for (final node in epNodes) {
        final detail = inboundDoc.details[node.id] ?? EndpointDetails.defaults;
        if (!detail.matchesService(serviceIdFilter)) continue;
        final method = DomainInboundEndpoints.methodOf(node);
        final path = DomainInboundEndpoints.pathOf(node);
        final sig = '$method ${_normalizeSigPath(path)}';
        final prev = inboundMetaBySig[sig];
        exportedInbound.add(<String, Object?>{
          'group': groupName,
          'method': method,
          'path': path,
          if (DomainInboundEndpoints.isGraphQlEndpoint(node) ||
              detail.graphqlEndpoint.trim().isNotEmpty)
            'graphqlEndpoint': detail.effectiveGraphQlEndpoint,
          if (detail.title.trim().isNotEmpty) 'title': detail.title,
          if (detail.operationId.trim().isNotEmpty)
            'operationId': detail.operationId,
          if (detail.description.trim().isNotEmpty)
            'description': detail.description,
          'version': detail.version,
          'deprecated': detail.deprecated,
          if (detail.security.trim().isNotEmpty) 'security': detail.security,
          if (detail.tags.isNotEmpty) 'tags': detail.tags,
          if (detail.linkedUseCaseIds.isNotEmpty)
            'linkedUseCaseCodes': [
              for (final id in detail.linkedUseCaseIds) ucCodeById[id] ?? id,
            ],
          if (detail.linkedSagaIds.isNotEmpty)
            'linkedSagaCodes': [
              for (final id in detail.linkedSagaIds) sagaCodeById[id] ?? id,
            ],
          if (detail.linkedBusinessRuleIds.isNotEmpty)
            'linkedBusinessRuleCodes': [
              for (final id in detail.linkedBusinessRuleIds)
                ruleCodeById[id] ?? id,
            ],
          if (detail.asyncProtocol.trim().isNotEmpty)
            'asyncProtocol': detail.asyncProtocol,
          if (detail.messageName.trim().isNotEmpty)
            'messageName': detail.messageName,
          if (detail.contentType.trim().isNotEmpty)
            'contentType': detail.contentType,
          if (detail.correlationId.trim().isNotEmpty)
            'correlationId': detail.correlationId,
          'requestSource': detail.requestSource,
          'responsesSource': detail.responsesSource,
          if (detail.requestPropertyMeta.isNotEmpty)
            'requestPropertyMeta': {
              for (final e in detail.requestPropertyMeta.entries)
                e.key: e.value.toJson(),
            },
          if (detail.responsePropertyMeta.isNotEmpty)
            'responsePropertyMeta': {
              for (final e in detail.responsePropertyMeta.entries)
                e.key: e.value.toJson(),
            },
          ...provenance(prev, ReverseSpecArtifactKind.inboundEndpoint, node.id),
        });
      }
    }

    // 6. Index global (préserve audit/coverage/openQuestions/evidence existants)
    final existingAudit = existingIndex?['audit'] is Map
        ? Map<String, Object?>.from(existingIndex!['audit'] as Map)
        : <String, Object?>{};
    // `generatedAt` date l'analyse du code : une synchronisation n'en est pas une.
    final now = DateTime.now().toUtc().toIso8601String();
    existingAudit.putIfAbsent('generatedAt', () => now);
    existingAudit['syncedAt'] = now;
    existingAudit.putIfAbsent('status', () => 'complete');
    existingAudit['suggestedDomainName'] = domain.name;
    existingAudit['suggestedDomainCode'] = domain.domainCode;
    if ((_str(existingAudit['summary'])).isEmpty) {
      existingAudit['summary'] = domain.description.trim().isNotEmpty
          ? domain.description.trim()
          : 'Synchronisé depuis SuperSpecForge (${domain.name}).';
    }

    final exportedServices = <Map<String, Object?>>[
      for (final svc in domainServices)
        if (svc.kind.isBackend &&
            (serviceIdFilter == null || svc.id == serviceIdFilter))
          <String, Object?>{
            'serviceCode': svc.serviceCode,
            'name': svc.name,
            'kind': svc.kind.name,
            if (svc.description.trim().isNotEmpty)
              'description': svc.description,
          },
    ];

    final indexJson = <String, Object?>{
      'format': 'super_spec_forge.reverse_design_backend.index',
      'schemaVersion': '1.0',
      'audit': existingAudit,
      'manifest': <String, Object?>{
        'valueObjectsFile':
            ReverseDesignBackendBundleLoader.valueObjectsFileName,
        'modelsContractsFile':
            ReverseDesignBackendBundleLoader.modelsContractsFileName,
        'outboundMappingFile':
            ReverseDesignBackendBundleLoader.outboundMappingFileName,
        'useCasesOrchestrationFile':
            ReverseDesignBackendBundleLoader.useCasesOrchestrationFileName,
        'inboundEndpointsFile':
            ReverseDesignBackendBundleLoader.inboundEndpointsFileName,
        'counts': <String, Object?>{
          'valueObjects': exportedVos.length,
          'contracts': exportedContracts.length,
          'outboundCalls': exportedOutbound.length,
          'useCases': exportedUseCases.length,
          'sagas': exportedSagas.length,
          'inboundEndpoints': exportedInbound.length,
        },
      },
      'services': exportedServices,
      if (existingIndex?['coverage'] is List)
        'coverage': existingIndex!['coverage'],
      if (existingIndex?['openQuestions'] is List)
        'openQuestions': existingIndex!['openQuestions'],
      if (existingIndex?['evidence'] is List)
        'evidence': existingIndex!['evidence'],
    };

    return <String, Map<String, Object?>>{
      ReverseDesignBackendBundleLoader.indexFileName: indexJson,
      ReverseDesignBackendBundleLoader.valueObjectsFileName: <String, Object?>{
        'format': 'super_spec_forge.reverse_design_backend.value_objects',
        'schemaVersion': '1.0',
        'valueObjects': exportedVos,
      },
      ReverseDesignBackendBundleLoader.modelsContractsFileName:
          <String, Object?>{
            'format':
                'super_spec_forge.reverse_design_backend.models_contracts',
            'schemaVersion': '1.0',
            'contracts': exportedContracts,
          },
      ReverseDesignBackendBundleLoader.outboundMappingFileName:
          <String, Object?>{
            'format':
                'super_spec_forge.reverse_design_backend.outbound_mapping',
            'schemaVersion': '1.0',
            'calls': exportedOutbound,
          },
      ReverseDesignBackendBundleLoader.useCasesOrchestrationFileName:
          <String, Object?>{
            'format':
                'super_spec_forge.reverse_design_backend.usecases_orchestration',
            'schemaVersion': '1.0',
            'cartography': [
              for (final c in orch.cartography)
                <String, Object?>{
                  'id': c.id,
                  'boundedContext': c.boundedContext,
                  if (c.description.trim().isNotEmpty)
                    'description': c.description,
                  'useCaseCodes': c.useCaseCodes,
                  'sagaCodes': c.sagaCodes,
                  if (c.notes.trim().isNotEmpty) 'notes': c.notes,
                },
            ],
            'useCases': exportedUseCases,
            'sagas': exportedSagas,
          },
      ReverseDesignBackendBundleLoader.inboundEndpointsFileName:
          <String, Object?>{
            'format':
                'super_spec_forge.reverse_design_backend.inbound_endpoints',
            'schemaVersion': '1.0',
            'endpoints': exportedInbound,
          },
    };
  }

  /// Écrit ou met à jour sur disque les 6 fichiers JSON de
  /// `reverse-design-backend/` dans [directoryPath].
  static Future<ReverseDesignBackendExportResult> writeToDirectory({
    required String directoryPath,
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    String? serviceIdFilter,
    SpecForgeProject? referenceSpecProject,
  }) async {
    final trimmed = directoryPath.trim();
    if (trimmed.isEmpty) {
      throw const FormatException('directoryPath requis pour l’export.');
    }
    final dir = Directory(trimmed);
    if (!dir.existsSync()) {
      dir.createSync(recursive: true);
    }

    // Charger les fichiers JSON existants pour préserver audit/evidence/openQuestions.
    final existingDiskFiles = <String, Map<String, Object?>>{};
    for (final fileName in const <String>[
      ReverseDesignBackendBundleLoader.indexFileName,
      ReverseDesignBackendBundleLoader.valueObjectsFileName,
      ReverseDesignBackendBundleLoader.modelsContractsFileName,
      ReverseDesignBackendBundleLoader.outboundMappingFileName,
      ReverseDesignBackendBundleLoader.useCasesOrchestrationFileName,
      ReverseDesignBackendBundleLoader.inboundEndpointsFileName,
    ]) {
      final file = File('${dir.path}${Platform.pathSeparator}$fileName');
      if (!file.existsSync()) continue;
      try {
        final decoded = jsonDecode(await file.readAsString());
        if (decoded is Map) {
          existingDiskFiles[fileName] = Map<String, Object?>.from(
            decoded.map((k, v) => MapEntry(k.toString(), v)),
          );
        }
      } catch (_) {
        // Ignore un fichier illisible et le réécrit proprement.
      }
    }

    final files = buildFiles(
      catalog: catalog,
      domain: domain,
      serviceIdFilter: serviceIdFilter,
      referenceSpecProject: referenceSpecProject,
      existingDiskFiles: existingDiskFiles,
    );

    const encoder = JsonEncoder.withIndent('  ');
    final written = <String>[];
    for (final entry in files.entries) {
      final target = File('${dir.path}${Platform.pathSeparator}${entry.key}');
      final tmp = File(
        '${target.path}.tmp.${DateTime.now().microsecondsSinceEpoch}',
      );
      await tmp.writeAsString('${encoder.convert(entry.value)}\n');
      try {
        await tmp.rename(target.path);
      } catch (_) {
        await target.writeAsString('${encoder.convert(entry.value)}\n');
        if (tmp.existsSync()) {
          tmp.deleteSync();
        }
      }
      written.add(entry.key);
    }

    final indexCounts =
        (files[ReverseDesignBackendBundleLoader.indexFileName]!['manifest']
                as Map<String, Object?>)['counts']
            as Map<String, Object?>;

    return ReverseDesignBackendExportResult(
      directoryPath: dir.path,
      domainId: domain.id,
      domainCode: domain.domainCode,
      domainName: domain.name,
      writtenFiles: written,
      valueObjectsCount: (indexCounts['valueObjects'] as int?) ?? 0,
      contractsCount: (indexCounts['contracts'] as int?) ?? 0,
      outboundCallsCount: (indexCounts['outboundCalls'] as int?) ?? 0,
      useCasesCount: (indexCounts['useCases'] as int?) ?? 0,
      sagasCount: (indexCounts['sagas'] as int?) ?? 0,
      inboundEndpointsCount: (indexCounts['inboundEndpoints'] as int?) ?? 0,
    );
  }

  static Map<String, Object?> _exportAttribute(
    BusinessAttribute attr, {
    required Map<String, String> voTechById,
    required Map<String, String> contractTechById,
  }) => <String, Object?>{
    'name': attr.name,
    'type': attr.type.name,
    'required': attr.required,
    if (attr.nullable) 'nullable': true,
    if (attr.unique) 'unique': true,
    if (attr.isArray) 'isArray': true,
    if (attr.estimatedMaxRows != null)
      'estimatedMaxRows': attr.estimatedMaxRows,
    if (attr.defaultValue != null && attr.defaultValue!.isNotEmpty)
      'defaultValue': attr.defaultValue,
    if (attr.enumValues.isNotEmpty) 'enumValues': attr.enumValues,
    if (attr.referenceObjectId.isNotEmpty)
      'referenceObject':
          contractTechById[attr.referenceObjectId] ?? attr.referenceObjectId,
    if (attr.valueObjectId.isNotEmpty)
      'valueObject': voTechById[attr.valueObjectId] ?? attr.valueObjectId,
    if (attr.description.trim().isNotEmpty) 'description': attr.description,
    if (attr.constraints.trim().isNotEmpty) 'constraints': attr.constraints,
    if (attr.schemaConstraints.isNotEmpty)
      'schemaConstraints': attr.schemaConstraints.toJson(),
    if (attr.children.isNotEmpty)
      'children': [
        for (final child in attr.children)
          _exportAttribute(
            child,
            voTechById: voTechById,
            contractTechById: contractTechById,
          ),
      ],
  };

  static Map<String, Object?> _exportDomainLayer(HexagonalDomainLayerSpec l) =>
      <String, Object?>{
        if (l.invariants.isNotEmpty)
          'invariants': [for (final i in l.invariants) i.toJson()],
        if (l.stateChanges.isNotEmpty)
          'stateChanges': [for (final s in l.stateChanges) s.toJson()],
        if (l.queries.isNotEmpty)
          'queries': [for (final q in l.queries) q.toJson()],
        if (l.policyServices.isNotEmpty)
          'policyServices': [for (final p in l.policyServices) p.toJson()],
        if (l.factories.isNotEmpty)
          'factories': [for (final f in l.factories) f.toJson()],
        if (l.domainEvents.isNotEmpty)
          'domainEvents': [for (final e in l.domainEvents) e.toJson()],
        if (l.persistencePolicy.isConfigured)
          'persistencePolicy': l.persistencePolicy.toJson(),
      };

  static Map<String, Map<String, Object?>> _indexByKey(
    Object? rawList,
    String Function(Map<String, Object?> item) keyOf,
  ) {
    if (rawList is! List) return const <String, Map<String, Object?>>{};
    final out = <String, Map<String, Object?>>{};
    for (final raw in rawList) {
      if (raw is! Map) continue;
      final map = Map<String, Object?>.from(
        raw.map((k, v) => MapEntry(k.toString(), v)),
      );
      final k = keyOf(map);
      if (k.isNotEmpty) out[k] = map;
    }
    return out;
  }

  static String _normalizeSigPath(String rawPath) {
    try {
      return Yaml2JsonSchemasParser.parseEndpointUrl(rawPath).openApiPath;
    } catch (_) {
      return rawPath.trim();
    }
  }

  static String _str(Object? v) => v is String ? v.trim() : '';
}
