/// Chargeur multi-fichiers et monolithique d'un bundle d'audit **Reverse Design
/// — API Backend** (`index.json`, `value-objects.json`, `models-contracts.json`,
/// `outbound-mapping.json`, `usecases-orchestration.json`,
/// `inbound-endpoints.json`) depuis le disque ou la mémoire
/// ([ReverseDesignBackendBundleLoader]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:super_schema_dsl/super_schema_dsl.dart';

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

/// Charge et normalise un [ReverseDesignBackendBundle] depuis un dossier
/// d'audit, un fichier JSON unique ou une map de fichiers JSON en mémoire.
abstract final class ReverseDesignBackendBundleLoader {
  /// Noms de fichiers standard reconnus dans le dossier d'audit.
  static const String indexFileName = 'index.json';
  static const String valueObjectsFileName = 'value-objects.json';
  static const String modelsContractsFileName = 'models-contracts.json';
  static const String outboundMappingFileName = 'outbound-mapping.json';
  static const String useCasesOrchestrationFileName =
      'usecases-orchestration.json';
  static const String inboundEndpointsFileName = 'inbound-endpoints.json';

  static const List<String> _knownSubFiles = <String>[
    valueObjectsFileName,
    modelsContractsFileName,
    outboundMappingFileName,
    useCasesOrchestrationFileName,
    inboundEndpointsFileName,
  ];

  /// Charge un bundle depuis [directoryOrFilePath] (dossier contenant
  /// `index.json` et/ou les 5 fichiers JSON, ou chemin direct vers un fichier
  /// `index.json` / export monolithique).
  static Future<ReverseDesignBackendBundle> loadFromPath(
    String directoryOrFilePath,
  ) async {
    final trimmed = directoryOrFilePath.trim();
    if (trimmed.isEmpty) {
      throw const FormatException(
        'Indiquez le chemin du dossier d’audit (ex. reverse-design-backend) ou d’un fichier JSON.',
      );
    }
    final entityType = await FileSystemEntity.type(trimmed);
    if (entityType == FileSystemEntityType.notFound) {
      throw FormatException('Chemin introuvable : $trimmed');
    }

    final filesByRelPath = <String, String>{};
    final warnings = <String>[];
    Directory rootDir;

    if (entityType == FileSystemEntityType.file) {
      final file = File(trimmed);
      rootDir = file.parent;
      final fileName = _baseName(file.path);
      final content = await file.readAsString();
      filesByRelPath[fileName] = content;

      // Si le fichier choisi est `index.json`, charger automatiquement les fichiers frères référencés.
      if (fileName.toLowerCase() == indexFileName) {
        await _loadSiblingFiles(
          rootDir: rootDir,
          indexRaw: content,
          filesByRelPath: filesByRelPath,
          warnings: warnings,
        );
      }
    } else {
      rootDir = Directory(trimmed);
      final indexFile = File(
        '${rootDir.path}${Platform.pathSeparator}$indexFileName',
      );
      String? indexRaw;
      if (await indexFile.exists()) {
        indexRaw = await indexFile.readAsString();
        filesByRelPath[indexFileName] = indexRaw;
      }

      await _loadSiblingFiles(
        rootDir: rootDir,
        indexRaw: indexRaw,
        filesByRelPath: filesByRelPath,
        warnings: warnings,
      );

      if (filesByRelPath.isEmpty) {
        // Repli : chercher un fichier .json unique à la racine du dossier.
        final rootJsonFiles = await rootDir
            .list(followLinks: false)
            .where((e) => e is File && e.path.toLowerCase().endsWith('.json'))
            .cast<File>()
            .toList();
        if (rootJsonFiles.length == 1) {
          final only = rootJsonFiles.first;
          filesByRelPath[_baseName(only.path)] = await only.readAsString();
        } else {
          throw FormatException(
            'Aucun fichier d’audit Reverse Design Backend trouvé dans « ${rootDir.path} ».',
          );
        }
      }
    }

    return loadFromInMemoryFiles(
      filesByRelPath,
      sourceLocation: rootDir.path,
      extraWarnings: warnings,
    );
  }

  static Future<void> _loadSiblingFiles({
    required Directory rootDir,
    required String? indexRaw,
    required Map<String, String> filesByRelPath,
    required List<String> warnings,
  }) async {
    final candidatePaths = <String>{..._knownSubFiles};
    final explicitlyReferenced = <String>{};
    if (indexRaw != null) {
      try {
        final decoded = _decodeJsonMap(indexRaw, label: indexFileName);
        final manifest = decoded['manifest'];
        if (manifest is Map) {
          for (final key in const <String>[
            'valueObjectsFile',
            'modelsContractsFile',
            'outboundMappingFile',
            'useCasesOrchestrationFile',
            'inboundEndpointsFile',
          ]) {
            final p = _normalizeRelPath(_str(manifest[key]));
            if (p.isNotEmpty) {
              candidatePaths.add(p);
              explicitlyReferenced.add(p);
            }
          }
        }
      } on FormatException {
        // L'erreur de syntaxe sera remontée proprement lors du parsing final.
      }
    }

    for (final relPath in candidatePaths) {
      final normalized = _normalizeRelPath(relPath);
      if (normalized.isEmpty || filesByRelPath.containsKey(normalized)) {
        continue;
      }
      final file = File(
        '${rootDir.path}${Platform.pathSeparator}${normalized.replaceAll('/', Platform.pathSeparator)}',
      );
      if (await file.exists()) {
        filesByRelPath[normalized] = await file.readAsString();
      } else if (explicitlyReferenced.contains(normalized)) {
        warnings.add('Fichier référencé dans le manifeste absent : $normalized');
      }
    }
  }

  /// Charge un [ReverseDesignBackendBundle] depuis une map `chemin -> contenu JSON`
  /// (supporte le format multi-fichiers v1 et le format monolithique).
  static ReverseDesignBackendBundle loadFromInMemoryFiles(
    Map<String, String> filesByRelativePath, {
    String sourceLocation = 'mémoire',
    List<String> extraWarnings = const <String>[],
  }) {
    if (filesByRelativePath.isEmpty) {
      throw const FormatException('Aucun fichier JSON d’audit fourni.');
    }
    final normalizedFiles = <String, String>{
      for (final entry in filesByRelativePath.entries)
        _normalizeRelPath(entry.key): entry.value,
    };

    final warnings = <String>[...extraWarnings];
    final decodedByPath = <String, Map<String, Object?>>{};
    for (final entry in normalizedFiles.entries) {
      decodedByPath[entry.key] = _decodeJsonMap(entry.value, label: entry.key);
    }

    // Repérer les fichiers par format déclaré, nom de fichier ou présence des clés.
    Map<String, Object?>? indexMap;
    Map<String, Object?>? voMap;
    Map<String, Object?>? contractsMap;
    Map<String, Object?>? outboundMap;
    Map<String, Object?>? orchestrationMap;
    Map<String, Object?>? inboundMap;
    var indexPath = indexFileName;
    var voPath = valueObjectsFileName;
    var contractsPath = modelsContractsFileName;
    var outboundPath = outboundMappingFileName;
    var orchestrationPath = useCasesOrchestrationFileName;
    var inboundPath = inboundEndpointsFileName;

    for (final entry in decodedByPath.entries) {
      final lower = entry.key.toLowerCase();
      final map = entry.value;
      final fmt = _str(map['format']).toLowerCase();

      if (fmt.contains('reverse_design_backend.index') ||
          lower == indexFileName ||
          lower.endsWith('/$indexFileName') ||
          map.containsKey('audit')) {
        if (indexMap == null) {
          indexMap = map;
          indexPath = entry.key;
        }
      }
      if (fmt.contains('value_objects') ||
          lower.endsWith(valueObjectsFileName) ||
          map.containsKey('valueObjects')) {
        if (voMap == null) {
          voMap = map;
          voPath = entry.key;
        }
      }
      if (fmt.contains('models_contracts') ||
          lower.endsWith(modelsContractsFileName) ||
          map.containsKey('contracts')) {
        if (contractsMap == null) {
          contractsMap = map;
          contractsPath = entry.key;
        }
      }
      if (fmt.contains('outbound_mapping') ||
          lower.endsWith(outboundMappingFileName) ||
          map.containsKey('calls') ||
          map.containsKey('outboundCalls')) {
        if (outboundMap == null) {
          outboundMap = map;
          outboundPath = entry.key;
        }
      }
      if (fmt.contains('usecases_orchestration') ||
          lower.endsWith(useCasesOrchestrationFileName) ||
          map.containsKey('useCases') ||
          map.containsKey('sagas') ||
          map.containsKey('orchestration')) {
        if (orchestrationMap == null) {
          orchestrationMap = map;
          orchestrationPath = entry.key;
        }
      }
      if (fmt.contains('inbound_endpoints') ||
          lower.endsWith(inboundEndpointsFileName) ||
          map.containsKey('endpoints') ||
          map.containsKey('inboundEndpoints')) {
        if (inboundMap == null) {
          inboundMap = map;
          inboundPath = entry.key;
        }
      }
    }

    // Permet aussi au manifeste de résoudre des noms personnalisés.
    final manifest = indexMap?['manifest'];
    if (manifest is Map) {
      Map<String, Object?>? byManifestKey(
        String key,
        void Function(String path) setPath,
      ) {
        final rel = _normalizeRelPath(_str(manifest[key]));
        if (rel.isEmpty) return null;
        final found = decodedByPath[rel];
        if (found != null) setPath(rel);
        return found;
      }

      voMap ??= byManifestKey('valueObjectsFile', (p) => voPath = p);
      contractsMap ??= byManifestKey('modelsContractsFile', (p) => contractsPath = p);
      outboundMap ??= byManifestKey('outboundMappingFile', (p) => outboundPath = p);
      orchestrationMap ??= byManifestKey(
        'useCasesOrchestrationFile',
        (p) => orchestrationPath = p,
      );
      inboundMap ??= byManifestKey('inboundEndpointsFile', (p) => inboundPath = p);
    }

    final validationIssues = <ReverseDesignValidationIssue>[];
    final audit = _parseAuditMeta(indexMap?['audit']);
    final services = _parseServices(indexMap?['services'], warnings);
    final evidenceById = _parseEvidenceIndex(indexMap?['evidence']);
    final openQuestions = _parseOpenQuestions(
      indexMap?['openQuestions'],
      evidenceById: evidenceById,
    );

    final valueObjects = _parseValueObjects(
      voMap,
      warnings,
      evidenceById: evidenceById,
    );
    final contracts = _parseContracts(
      contractsMap,
      warnings,
      evidenceById: evidenceById,
      fileLabel: contractsPath,
      validationIssues: validationIssues,
    );
    final outboundCalls = _parseOutboundCalls(
      outboundMap,
      warnings,
      evidenceById: evidenceById,
    );
    final parsedOrchestration = _parseOrchestration(
      orchestrationMap,
      warnings,
      evidenceById: evidenceById,
    );
    final inboundEndpoints = _parseInboundEndpoints(
      inboundMap,
      warnings,
      evidenceById: evidenceById,
    );

    _collectBundleValidationIssues(
      decodedByPath: decodedByPath,
      indexMap: indexMap,
      indexPath: indexPath,
      voMap: voMap,
      voPath: voPath,
      contractsMap: contractsMap,
      contractsPath: contractsPath,
      outboundMap: outboundMap,
      outboundPath: outboundPath,
      orchestrationMap: orchestrationMap,
      orchestrationPath: orchestrationPath,
      inboundMap: inboundMap,
      inboundPath: inboundPath,
      valueObjects: valueObjects,
      contracts: contracts,
      outboundCalls: outboundCalls,
      orchestration: parsedOrchestration.spec,
      inboundEndpoints: inboundEndpoints,
      issues: validationIssues,
    );

    final bundle = ReverseDesignBackendBundle(
      sourceLocation: sourceLocation,
      audit: audit,
      services: services,
      valueObjects: valueObjects,
      contracts: contracts,
      outboundCalls: outboundCalls,
      orchestration: parsedOrchestration.spec,
      useCaseProvenanceById: parsedOrchestration.useCaseProvenanceById,
      useCaseApplicationFunctionCodesById:
          parsedOrchestration.useCaseApplicationFunctionCodesById,
      sagaProvenanceById: parsedOrchestration.sagaProvenanceById,
      inboundEndpoints: inboundEndpoints,
      openQuestions: openQuestions,
      warnings: warnings,
      validationReport: ReverseDesignValidationReport(issues: validationIssues),
    );

    if (bundle.isEmpty && indexMap == null) {
      throw const FormatException(
        'Les fichiers JSON fournis ne correspondent pas au format Reverse Design Backend '
        '(aucun Value Object, contrat, appel sortant, Use Case, Saga ni endpoint entrant trouvé).',
      );
    }

    return bundle;
  }

  static ReverseDesignBackendAuditMeta _parseAuditMeta(Object? raw) {
    if (raw is! Map) return const ReverseDesignBackendAuditMeta();
    return ReverseDesignBackendAuditMeta(
      repository: _str(raw['repository']),
      revision: _str(raw['revision']),
      generatedAt: _str(raw['generatedAt']),
      status: _str(raw['status']).isEmpty ? 'complete' : _str(raw['status']),
      detectedTechStack: _str(raw['detectedTechStack']),
      detectedArchitecture: _str(raw['detectedArchitecture']),
      suggestedDomainName: _str(raw['suggestedDomainName']),
      suggestedDomainCode: _str(raw['suggestedDomainCode']),
      summary: _str(raw['summary']),
      nextSteps: _stringList(raw['nextSteps']),
    );
  }

  static List<ReverseDesignBackendServiceInfo> _parseServices(
    Object? raw,
    List<String> warnings,
  ) {
    if (raw is! List) return const <ReverseDesignBackendServiceInfo>[];
    final out = <ReverseDesignBackendServiceInfo>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is! Map) continue;
      final name = _str(item['name']);
      final rawCode = _str(item['serviceCode']);
      final code = _toKebabCode(rawCode.isNotEmpty ? rawCode : name, i);
      if (name.isEmpty && code.isEmpty) continue;
      var kind = DomainSystemKind.microservice;
      try {
        kind = DomainSystemKind.fromJson(item['kind']);
      } on FormatException catch (e) {
        warnings.add('Service #${i + 1} : ${e.message}');
      }
      out.add(
        ReverseDesignBackendServiceInfo(
          serviceCode: code,
          name: name.isEmpty ? code : name,
          kind: kind,
          description: _str(item['description']),
          baseUrl: _str(item['baseUrl']),
        ),
      );
    }
    return out;
  }

  static Map<String, String> _parseEvidenceIndex(Object? raw) {
    if (raw is! List) return const <String, String>{};
    final out = <String, String>{};
    for (final item in raw) {
      if (item is! Map) continue;
      final id = _str(item['id']);
      if (id.isEmpty) continue;
      final path = _str(item['path']);
      final symbol = _str(item['symbol']);
      final label = symbol.isNotEmpty
          ? (path.isNotEmpty ? '$path ($symbol)' : symbol)
          : path;
      if (label.isNotEmpty) {
        out[id] = label;
      }
    }
    return out;
  }

  static List<String> _extractEvidenceRefs(
    Map<String, Object?> raw,
    Map<String, String> evidenceById,
  ) {
    final seen = <String>{};
    final refs = <String>[];
    for (final ref in _stringList(raw['evidenceRefs'] ?? raw['evidenceIds'])) {
      final resolved = evidenceById[ref] ?? ref;
      if (seen.add(resolved)) {
        refs.add(resolved);
      }
    }
    return refs;
  }

  static List<ReverseDesignBackendOpenQuestion> _parseOpenQuestions(
    Object? raw, {
    Map<String, String> evidenceById = const <String, String>{},
  }) {
    if (raw is! List) return const <ReverseDesignBackendOpenQuestion>[];
    final out = <ReverseDesignBackendOpenQuestion>[];
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is String && item.trim().isNotEmpty) {
        out.add(
          ReverseDesignBackendOpenQuestion(
            id: 'oq_${i + 1}',
            question: item.trim(),
          ),
        );
        continue;
      }
      if (item is! Map) continue;
      final itemMap = Map<String, Object?>.from(item);
      final question = _str(itemMap['question']);
      if (question.isEmpty) continue;
      final rawId = _str(itemMap['id']);
      out.add(
        ReverseDesignBackendOpenQuestion(
          id: rawId.isEmpty ? 'oq_${i + 1}' : rawId,
          question: question,
          impact: _str(itemMap['impact']),
          context: _str(itemMap['context']),
          evidenceRefs: _extractEvidenceRefs(itemMap, evidenceById),
        ),
      );
    }
    return out;
  }

  static List<ReverseDesignBackendValueObjectEntry> _parseValueObjects(
    Map<String, Object?>? map,
    List<String> warnings, {
    Map<String, String> evidenceById = const <String, String>{},
  }) {
    if (map == null) return const <ReverseDesignBackendValueObjectEntry>[];
    final rawList = map['valueObjects'];
    if (rawList is! List) return const <ReverseDesignBackendValueObjectEntry>[];
    final out = <ReverseDesignBackendValueObjectEntry>[];
    final seenTechLower = <String>{};

    for (var i = 0; i < rawList.length; i++) {
      final rawItem = rawList[i];
      if (rawItem is! Map) continue;
      try {
        final itemMap = Map<String, Object?>.from(rawItem);
        final sanitized = _sanitizeValueObjectJson(
          itemMap,
          index: i,
        );
        final spec = ValueObjectSpec.fromJson(sanitized);
        if (!seenTechLower.add(spec.technicalName.toLowerCase())) {
          warnings.add(
            'Value Object dupliqué ignoré : « ${spec.technicalName} ».',
          );
          continue;
        }
        out.add(
          ReverseDesignBackendValueObjectEntry(
            spec: spec,
            scope: ValueObjectScope.fromJson(itemMap['scope']),
            assessment: ReverseSpecAssessment.fromJson(itemMap['assessment']),
            evidenceRefs: _extractEvidenceRefs(itemMap, evidenceById),
          ),
        );
      } on Object catch (e) {
        final rawLabel = _str(rawItem['technicalName']).isNotEmpty
            ? ' « ${_str(rawItem['technicalName'])} »'
            : '';
        warnings.add(
          'Value Object #${i + 1}$rawLabel ignoré (${_formatErrorDetail(e)}).',
        );
      }
    }
    return out;
  }

  static Map<String, Object?> _sanitizeValueObjectJson(
    Map<String, Object?> raw, {
    required int index,
  }) {
    final copy = Map<String, Object?>.from(raw);
    if (_str(copy['name']).isEmpty && _str(copy['displayName']).isNotEmpty) {
      copy['name'] = _str(copy['displayName']);
    }
    if (_str(copy['constraints']).isEmpty) {
      final validationRules = _stringList(copy['validationRules']);
      if (validationRules.isNotEmpty) {
        copy['constraints'] = validationRules.join(' ; ');
      }
    }
    final rawFields = copy['fields'];
    if (rawFields is List) {
      copy['fields'] = [
        for (var j = 0; j < rawFields.length; j++)
          if (rawFields[j] is Map)
            _sanitizeAttributeJson(
              Map<String, Object?>.from(rawFields[j] as Map),
              index: j,
            ),
      ];
    }
    // Si kind == composite mais aucun champ fourni, basculer en scalar string plutôt que rejeter.
    final kind = ValueObjectKind.fromJson(copy['kind']);
    final fieldsList = copy['fields'] is List ? copy['fields'] as List : const [];
    if (kind == ValueObjectKind.composite && fieldsList.isEmpty) {
      copy['kind'] = 'scalar';
    }
    final rawExamples = copy['examples'];
    if (rawExamples is List) {
      copy['examples'] = [
        for (var j = 0; j < rawExamples.length; j++)
          if (rawExamples[j] is Map &&
              '${(rawExamples[j] as Map)['value'] ?? ''}'.trim().isNotEmpty)
            rawExamples[j]
          else if (rawExamples[j] is Map && (rawExamples[j] as Map).isNotEmpty)
            <String, Object?>{
              'value': jsonEncode(rawExamples[j]),
              'isValid': true,
            }
          else if (rawExamples[j] is String &&
              (rawExamples[j] as String).trim().isNotEmpty)
            rawExamples[j],
      ];
    }
    if (_str(copy['technicalName']).isEmpty && _str(copy['name']).isEmpty) {
      copy['technicalName'] = 'ValueObject${index + 1}';
      copy['name'] = 'Value Object ${index + 1}';
    }
    return copy;
  }

  static List<ReverseDesignBackendContractEntry> _parseContracts(
    Map<String, Object?>? map,
    List<String> warnings, {
    Map<String, String> evidenceById = const <String, String>{},
    String fileLabel = modelsContractsFileName,
    List<ReverseDesignValidationIssue>? validationIssues,
  }) {
    if (map == null) return const <ReverseDesignBackendContractEntry>[];
    final rawList = map['contracts'] ?? map['models'];
    if (rawList is! List) return const <ReverseDesignBackendContractEntry>[];
    final out = <ReverseDesignBackendContractEntry>[];
    final seenTechLower = <String>{};

    for (var i = 0; i < rawList.length; i++) {
      final rawItem = rawList[i];
      if (rawItem is! Map) continue;
      try {
        final item = Map<String, Object?>.from(rawItem);
        final rawTech = _str(item['technicalName']);
        final rawTitle = _str(item['title']).isNotEmpty
            ? _str(item['title'])
            : (_str(item['name']).isNotEmpty
                  ? _str(item['name'])
                  : _str(item['displayName']));
        final technicalName = rawTech.isNotEmpty
            ? (BusinessAttribute.isValidDslIdentifier(rawTech)
                  ? rawTech
                  : BusinessAttribute.toPascalCaseDslIdentifier(rawTech))
            : BusinessAttribute.toPascalCaseDslIdentifier(
                rawTitle.isEmpty ? 'Contract${i + 1}' : rawTitle,
              );
        if (!seenTechLower.add(technicalName.toLowerCase())) {
          warnings.add('Contrat dupliqué ignoré : « $technicalName ».');
          continue;
        }

        final rawType = _str(item['contractType']).toLowerCase();
        final contractType = DomainContracts.types.contains(rawType)
            ? rawType
            : 'model';
        final rawGroup = _str(item['group']);
        final group = _sanitizeContractGroup(rawGroup, contractType);
        final rawVersion = _str(item['version']);
        final version = ContractDetails.versionPattern.hasMatch(rawVersion)
            ? rawVersion
            : '1.0.0';
        final title = rawTitle.isEmpty ? technicalName : rawTitle;

        final attributes = <BusinessAttribute>[];
        final seenAttrNames = <String>{};
        final rawAttrs = item['attributes'];
        if (rawAttrs is List) {
          for (var j = 0; j < rawAttrs.length; j++) {
            final rawAttr = rawAttrs[j];
            if (rawAttr is! Map) continue;
            final sanitizedAttr = _sanitizeAttributeJson(
              Map<String, Object?>.from(rawAttr),
              index: j,
            );
            final attr = BusinessAttribute.fromJson(sanitizedAttr);
            if (seenAttrNames.add(attr.name.toLowerCase())) {
              attributes.add(attr);
            }
          }
        }

        final relations = <BusinessRelation>[];
        final rawRels = item['relations'];
        if (rawRels is List) {
          for (var j = 0; j < rawRels.length; j++) {
            final rawRel = rawRels[j];
            if (rawRel is! Map) continue;
            final relName = _str(rawRel['name']);
            final targetObj = _str(
              rawRel['targetObject'] ?? rawRel['targetObjectId'],
            );
            if (relName.isEmpty || targetObj.isEmpty) continue;
            relations.add(
              BusinessRelation(
                id: _str(rawRel['id']).isEmpty
                    ? 'rel_${technicalName.toLowerCase()}_$j'
                    : _str(rawRel['id']),
                name: relName,
                targetObjectId: targetObj,
                cardinality: BusinessRelationCardinality.fromJson(
                  rawRel['cardinality'],
                ),
                description: _str(rawRel['description']),
                inverseName: _str(rawRel['inverseName']),
                required: rawRel['required'] == true,
              ),
            );
          }
        }

        final rawStates = item['lifecycleStates'];
        final lifecycleStates = <LifecycleState>[
          if (rawStates is List)
            for (var sIdx = 0; sIdx < rawStates.length; sIdx++)
              if (rawStates[sIdx] != null && '${rawStates[sIdx]}'.trim().isNotEmpty)
                LifecycleState.fromJson(rawStates[sIdx]).copyWith(
                  // Sans détail, le premier état est présumé initial.
                  isInitial: sIdx == 0 && rawStates[sIdx] is! Map
                      ? true
                      : null,
                ),
        ];

        final transitionIds = <String>{};
        final lifecycleTransitions = <LifecycleTransition>[];
        if (item['lifecycleTransitions'] case final List<Object?> rawList) {
          for (final raw in rawList.whereType<Map<Object?, Object?>>()) {
            final parsed = LifecycleTransition.fromJson(<String, Object?>{
              for (final key in const [
                'id',
                'fromState',
                'toState',
                'trigger',
                'guardSummary',
              ])
                key: _str(raw[key]),
            });
            final known = lifecycleStates.map((s) => s.name);
            if (!known.contains(parsed.fromState) ||
                !known.contains(parsed.toState)) {
              warnings.add(
                '$technicalName : transition « ${parsed.fromState} → ${parsed.toState} » ignorée, état absent de `lifecycleStates`.',
              );
              continue;
            }
            var id = parsed.id;
            for (var n = 2; !transitionIds.add(id); n++) {
              id = '${parsed.id}_$n';
            }
            lifecycleTransitions.add(parsed.copyWith(id: id));
          }
        }

        final rawExtends = _str(item['extendsObjectId']).isNotEmpty
            ? _str(item['extendsObjectId'])
            : _str(item['extends']);
        final baseDescription = _str(item['description']);
        final polyHints = <String>[
          if (rawExtends.isNotEmpty) 'Hérite de : $rawExtends',
          if (_str(item['discriminatorValue']).isNotEmpty)
            'Valeur discriminateur : ${_str(item['discriminatorValue'])}',
          if (item['discriminator'] is Map)
            () {
              final disc = item['discriminator'] as Map;
              final prop = _str(disc['propertyName']);
              final mapping = disc['mapping'] is Map
                  ? (disc['mapping'] as Map).entries
                        .map((e) => '${e.key} -> ${e.value}')
                        .join(', ')
                  : '';
              return 'Discriminateur${prop.isNotEmpty ? ' ($prop)' : ''}'
                  '${mapping.isNotEmpty ? ' : $mapping' : ''}';
            }(),
        ];
        final effectiveDescription = [
          if (baseDescription.isNotEmpty) baseDescription,
          for (final hint in polyHints)
            if (hint.isNotEmpty && !baseDescription.contains(hint)) hint,
        ].join('\n');

        final normWarnings = <String>[];
        final normErrors = <String>[];
        final rawObj = BusinessObjectSpec(
          id: 'obj_${technicalName.toLowerCase()}',
          name: title,
          technicalName: technicalName,
          extendsObjectId: rawExtends.isEmpty ? null : rawExtends,
          description: effectiveDescription,
          aggregateRoot:
              item['isAggregateRoot'] == true ||
              item['aggregateRoot'] == true ||
              contractType == 'model',
          attributes: attributes,
          relations: relations,
          lifecycleStates: lifecycleStates,
          lifecycleTransitions: lifecycleTransitions,
        );
        final obj = rawObj.normalizedRelations(
          warnings: normWarnings,
          errors: normErrors,
        );
        for (final w in normWarnings) {
          warnings.add(w);
          validationIssues?.add(
            ReverseDesignValidationIssue(
              severity: ReverseDesignValidationSeverity.warning,
              category: ReverseDesignValidationCategory.contractNormalization,
              path: '$fileLabel#/contracts[$i]/relations',
              message: w,
            ),
          );
        }
        for (final err in normErrors) {
          validationIssues?.add(
            ReverseDesignValidationIssue(
              severity: ReverseDesignValidationSeverity.error,
              category: ReverseDesignValidationCategory.duplicate,
              path: '$fileLabel#/contracts[$i]/relations',
              message: err,
            ),
          );
        }
        obj.validate();

        HexagonalDomainLayerSpec? domainLayer;
        if (item['domainLayer'] != null &&
            HexagonalDomainLayerSpec.isEligibleType(contractType)) {
          domainLayer = _parseDomainLayer(
            item['domainLayer'],
            contractName: technicalName,
            warnings: warnings,
          );
        }

        final businessRules = <BusinessRuleSpec>[];
        final rawRules = item['businessRules'];
        if (rawRules is List) {
          for (var rIdx = 0; rIdx < rawRules.length; rIdx++) {
            final rawRule = rawRules[rIdx];
            if (rawRule is String) {
              final cleaned = rawRule.trim();
              if (cleaned.isEmpty) continue;
              final parsed = _parseBusinessRuleShorthand(
                cleaned,
                technicalName: technicalName,
                index: rIdx,
              );
              businessRules.add(parsed);
              continue;
            }
            if (rawRule is! Map) {
              warnings.add(
                'Contrat « $technicalName » — businessRules[${rIdx + 1}] ignorée '
                '(objet ou chaîne attendu, ${_describeRawValue(rawRule)}).',
              );
              continue;
            }
            final rawCode = _str(rawRule['code']);
            final rawRuleTitle = _str(rawRule['title']).isNotEmpty
                ? _str(rawRule['title'])
                : (_str(rawRule['description']).isNotEmpty
                      ? _str(rawRule['description'])
                      : rawCode);
            if (rawRuleTitle.isEmpty) {
              warnings.add(
                'Contrat « $technicalName » — businessRules[${rIdx + 1}] ignorée '
                '(title manquant ; clés reçues : ${_formatKeys(rawRule)}).',
              );
              continue;
            }
            final code = rawCode.isEmpty
                ? 'RG-${(rIdx + 1).toString().padLeft(3, '0')}'
                : rawCode;
            final ruleId = _str(rawRule['id']).isEmpty
                ? 'rg_${technicalName.toLowerCase()}_${rIdx + 1}'
                : _str(rawRule['id']);
            businessRules.add(
              BusinessRuleSpec(
                id: ruleId,
                code: code,
                title: rawRuleTitle,
                category: BusinessRuleCategory.fromJson(rawRule['category']),
                priority: BusinessRulePriority.fromJson(rawRule['priority']),
                description: _str(rawRule['description']),
                targetObjectIds: <String>[technicalName],
                targetAttributes: _stringList(rawRule['targetAttributes']),
                trigger: _str(rawRule['trigger']),
                condition: _str(rawRule['condition']),
                effect: _str(rawRule['effect']),
                errorMessage: _str(rawRule['errorMessage']),
                examples: _stringList(rawRule['examples']),
                active: rawRule['active'] != false,
                detailedSpec: _str(rawRule['detailedSpec']),
              ),
            );
          }
        }

        out.add(
          ReverseDesignBackendContractEntry(
            group: group,
            contractType: contractType,
            technicalName: technicalName,
            title: title,
            version: version,
            object: obj,
            domainLayer: domainLayer,
            assessment: ReverseSpecAssessment.fromJson(item['assessment']),
            businessRules: businessRules,
            evidenceRefs: _extractEvidenceRefs(item, evidenceById),
          ),
        );
      } on Object catch (e) {
        final rawLabel = _str(rawItem['technicalName']).isNotEmpty
            ? ' « ${_str(rawItem['technicalName'])} »'
            : '';
        warnings.add(
          'Contrat #${i + 1}$rawLabel ignoré (${_formatErrorDetail(e)}).',
        );
      }
    }
    return out;
  }

  static BusinessRuleSpec _parseBusinessRuleShorthand(
    String rawText, {
    required String technicalName,
    required int index,
  }) {
    final match = RegExp(
      r'^(RG[-_ ]?\d+)\s*[:\-–—]?\s*(.*)$',
      caseSensitive: false,
    ).firstMatch(rawText);
    final code = match != null
        ? match.group(1)!.toUpperCase().replaceAll(RegExp(r'[_ ]+'), '-')
        : 'RG-${(index + 1).toString().padLeft(3, '0')}';
    final rest = match != null ? match.group(2)!.trim() : '';
    final title = rest.isNotEmpty ? rest : rawText;
    return BusinessRuleSpec(
      id: 'rg_${technicalName.toLowerCase()}_${index + 1}',
      code: code,
      title: title,
      targetObjectIds: <String>[technicalName],
    );
  }

  static HexagonalDomainLayerSpec? _parseDomainLayer(
    Object? rawLayer, {
    required String contractName,
    required List<String> warnings,
  }) {
    if (rawLayer is! Map) {
      warnings.add(
        'Couche Domain de « $contractName » ignorée '
        '(objet JSON attendu, ${_describeRawValue(rawLayer)}).',
      );
      return null;
    }

    List<T> parseSection<T>({
      required Object? rawSection,
      required String sectionName,
      required T Function(Object? item) parser,
      required Map<String, Object?> Function(String text, int index)
      fromShorthand,
    }) {
      if (rawSection == null) return <T>[];
      if (rawSection is! List) {
        warnings.add(
          'Couche Domain de « $contractName » — $sectionName ignoré '
          '(tableau JSON attendu, ${_describeRawValue(rawSection)}).',
        );
        return <T>[];
      }
      final items = <T>[];
      for (var idx = 0; idx < rawSection.length; idx++) {
        final rawItem = rawSection[idx];
        try {
          if (rawItem is String) {
            final trimmed = rawItem.trim();
            if (trimmed.isEmpty) continue;
            items.add(parser(fromShorthand(trimmed, idx)));
          } else {
            items.add(parser(rawItem));
          }
        } on Object catch (e) {
          warnings.add(
            'Couche Domain de « $contractName » — $sectionName[${idx + 1}] ignoré '
            '(${_formatErrorDetail(e)}).',
          );
        }
      }
      return items;
    }

    final invariants = parseSection<DomainInvariantSpec>(
      rawSection: rawLayer['invariant_behaviors'] ?? rawLayer['invariants'],
      sectionName: 'invariants',
      parser: DomainInvariantSpec.fromJson,
      fromShorthand: (text, idx) => <String, Object?>{
        'code': 'INV-${(idx + 1).toString().padLeft(3, '0')}',
        'title': text,
        'rules': <String>[text],
      },
    );

    final stateChanges = parseSection<DomainStateChangeSpec>(
      rawSection:
          rawLayer['state_changing_behaviors'] ?? rawLayer['stateChanges'],
      sectionName: 'stateChanges',
      parser: DomainStateChangeSpec.fromJson,
      fromShorthand: (text, _) => <String, Object?>{
        'name': _extractMethodNameFromShorthand(text, fallback: 'applyChange'),
        'title': text,
        'associatedMethods': <String>[text],
      },
    );

    final queries = parseSection<DomainQuerySpec>(
      rawSection: rawLayer['query_behaviors'] ?? rawLayer['queries'],
      sectionName: 'queries',
      parser: DomainQuerySpec.fromJson,
      fromShorthand: (text, _) => <String, Object?>{
        'name': _extractMethodNameFromShorthand(text, fallback: 'queryState'),
        'title': text,
        'associatedMethods': <String>[text],
      },
    );

    final policyServices = parseSection<DomainPolicyServiceSpec>(
      rawSection:
          rawLayer['policy_service_behaviors'] ?? rawLayer['policyServices'],
      sectionName: 'policyServices',
      parser: DomainPolicyServiceSpec.fromJson,
      fromShorthand: (text, _) => <String, Object?>{
        'name': _extractMethodNameFromShorthand(text, fallback: 'DomainPolicy'),
        'title': text,
        'associatedMethods': <String>[text],
      },
    );

    final factories = parseSection<DomainFactorySpec>(
      rawSection: rawLayer['factory_behaviors'] ?? rawLayer['factories'],
      sectionName: 'factories',
      parser: DomainFactorySpec.fromJson,
      fromShorthand: (text, _) => <String, Object?>{
        'name': _extractMethodNameFromShorthand(text, fallback: 'createEntity'),
        'title': text,
        'associatedMethods': <String>[text],
      },
    );

    final domainEvents = parseSection<DomainEventSpec>(
      rawSection:
          rawLayer['domain_event_behaviors'] ?? rawLayer['domainEvents'],
      sectionName: 'domainEvents',
      parser: DomainEventSpec.fromJson,
      fromShorthand: (text, _) => <String, Object?>{
        'name': _extractMethodNameFromShorthand(text, fallback: 'DomainEvent'),
        'title': text,
      },
    );

    var persistencePolicy = DomainPersistencePolicySpec.empty;
    final rawPersistence =
        rawLayer['persistence_policy_behaviors'] ??
        rawLayer['persistencePolicy'];
    if (rawPersistence != null) {
      if (rawPersistence is List) {
        final methods = parseSection<DomainRepositoryMethodSpec>(
          rawSection: rawPersistence,
          sectionName: 'persistencePolicy.portMethods',
          parser: DomainRepositoryMethodSpec.fromJson,
          fromShorthand: (text, _) => <String, Object?>{
            'name': _extractMethodNameFromShorthand(text, fallback: 'save'),
            'associatedMethods': <String>[
              text.contains('(') ? text : '$text()',
            ],
          },
        );
        persistencePolicy = DomainPersistencePolicySpec(portMethods: methods);
      } else if (rawPersistence is Map) {
        final rawMethods =
            rawPersistence['portMethods'] ??
            rawPersistence['behaviors'] ??
            rawPersistence['items'];
        final methods = parseSection<DomainRepositoryMethodSpec>(
          rawSection: rawMethods,
          sectionName: 'persistencePolicy.portMethods',
          parser: DomainRepositoryMethodSpec.fromJson,
          fromShorthand: (text, _) => <String, Object?>{
            'name': _extractMethodNameFromShorthand(text, fallback: 'save'),
            'associatedMethods': <String>[
              text.contains('(') ? text : '$text()',
            ],
          },
        );
        persistencePolicy = DomainPersistencePolicySpec(
          repositoryPortName: _str(rawPersistence['repositoryPortName']),
          aggregateBoundary: _str(rawPersistence['aggregateBoundary']),
          concurrencyStrategy: DomainConcurrencyStrategy.fromJson(
            rawPersistence['concurrencyStrategy'],
          ),
          deletionStrategy: DomainDeletionStrategy.fromJson(
            rawPersistence['deletionStrategy'],
          ),
          consistencyNotes: _str(rawPersistence['consistencyNotes']),
          rules: _stringList(rawPersistence['rules']),
          portMethods: methods,
        );
      } else {
        warnings.add(
          'Couche Domain de « $contractName » — persistencePolicy ignorée '
          '(objet ou tableau JSON attendu, ${_describeRawValue(rawPersistence)}).',
        );
      }
    }

    final parsedLayer = HexagonalDomainLayerSpec(
      invariants: invariants,
      stateChanges: stateChanges,
      queries: queries,
      policyServices: policyServices,
      factories: factories,
      domainEvents: domainEvents,
      persistencePolicy: persistencePolicy,
    );
    return parsedLayer.isNotEmpty ? parsedLayer : null;
  }

  static String _extractMethodNameFromShorthand(
    String raw, {
    required String fallback,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return fallback;
    final openParen = trimmed.indexOf('(');
    final head = (openParen > 0 ? trimmed.substring(0, openParen) : trimmed)
        .trim();
    return head.isEmpty ? fallback : head;
  }

  static Map<String, Object?> _sanitizeAttributeJson(
    Map<String, Object?> raw, {
    required int index,
  }) {
    final copy = Map<String, Object?>.from(raw);
    final rawName = _str(copy['name']);
    final safeName = rawName.isEmpty
        ? 'field${index + 1}'
        : (BusinessAttribute.isValidDslIdentifier(rawName)
              ? rawName
              : BusinessAttribute.normalizeDslIdentifier(
                  rawName,
                  fallback: 'field${index + 1}',
                ));
    copy['name'] = safeName;

    if (copy['isArray'] == null && copy['array'] is bool) {
      copy['isArray'] = copy['array'];
    }

    // Si l'IA a émis `constraints` sous forme de Map (ex. {"maxLength": 64, "min": 1}),
    // basculer ses mots-clés dans `schemaConstraints`, extraire `default` vers
    // `defaultValue`, et conserver un résumé texte dans `constraints`.
    final rawConstraints = copy['constraints'];
    if (rawConstraints is Map) {
      final existingSchema = copy['schemaConstraints'] is Map
          ? Map<String, Object?>.from(copy['schemaConstraints'] as Map)
          : <String, Object?>{};
      for (final entry in rawConstraints.entries) {
        final key = entry.key?.toString().trim() ?? '';
        if (key.isEmpty) continue;
        if (key == 'min') {
          existingSchema.putIfAbsent('minimum', () => entry.value);
        } else if (key == 'max') {
          existingSchema.putIfAbsent('maximum', () => entry.value);
        } else if (key == 'default') {
          copy['defaultValue'] ??= entry.value?.toString();
        } else {
          existingSchema.putIfAbsent(key, () => entry.value);
        }
      }
      if (existingSchema.isNotEmpty) {
        copy['schemaConstraints'] = existingSchema;
      }
      copy['constraints'] = [
        for (final entry in rawConstraints.entries)
          if (entry.key != null) '${entry.key}: ${entry.value}',
      ].join(', ');
    }

    // Supporte les alias `valueObject`/`voRef` et `referenceObject`/`refTarget`.
    if (_str(copy['valueObjectId']).isEmpty) {
      final voAlias = _str(copy['valueObject']).isNotEmpty
          ? _str(copy['valueObject'])
          : _str(copy['voRef']);
      if (voAlias.isNotEmpty) {
        copy['valueObjectId'] = voAlias;
      }
    }
    if (_str(copy['referenceObjectId']).isEmpty) {
      final refAlias = _str(copy['referenceObject']).isNotEmpty
          ? _str(copy['referenceObject'])
          : _str(copy['refTarget']);
      if (refAlias.isNotEmpty) {
        copy['referenceObjectId'] = refAlias;
      }
    }

    final rawChildren = copy['children'];
    if (rawChildren is List) {
      final seenChildNames = <String>{};
      final sanitizedChildren = <Map<String, Object?>>[];
      for (var c = 0; c < rawChildren.length; c++) {
        if (rawChildren[c] is! Map) continue;
        final child = _sanitizeAttributeJson(
          Map<String, Object?>.from(rawChildren[c] as Map),
          index: c,
        );
        final childName = '${child['name']}'.toLowerCase();
        if (seenChildNames.add(childName)) {
          sanitizedChildren.add(child);
        }
      }
      copy['children'] = sanitizedChildren;
    }
    return copy;
  }

  static String _sanitizeContractGroup(String rawGroup, String contractType) {
    final trimmed = rawGroup.trim();
    if (trimmed.isNotEmpty && BusinessAttribute.isValidDslIdentifier(trimmed)) {
      return trimmed;
    }
    if (trimmed.isNotEmpty) {
      return BusinessAttribute.normalizeDslIdentifier(
        trimmed,
        fallback: 'models',
      );
    }
    switch (contractType) {
      case 'model':
      case 'part':
        return 'models';
      case 'component':
        return 'components';
      case 'eventxpayloaddto':
      case 'eventxenvelopedto':
        return 'message';
      default:
        return 'dto';
    }
  }

  static List<ReverseDesignBackendOutboundCallEntry> _parseOutboundCalls(
    Map<String, Object?>? map,
    List<String> warnings, {
    Map<String, String> evidenceById = const <String, String>{},
  }) {
    if (map == null) return const <ReverseDesignBackendOutboundCallEntry>[];
    final rawList = map['calls'] ?? map['outboundCalls'];
    if (rawList is! List) return const <ReverseDesignBackendOutboundCallEntry>[];
    final out = <ReverseDesignBackendOutboundCallEntry>[];

    for (var i = 0; i < rawList.length; i++) {
      final raw = rawList[i];
      if (raw is! Map) continue;
      final item = Map<String, Object?>.from(raw);
      final method = _str(item['method']).toUpperCase();
      final path = _str(item['path']);
      if (method.isEmpty || path.isEmpty) {
        warnings.add('Appel sortant #${i + 1} ignoré (method ou path manquant).');
        continue;
      }
      if (!DomainOutboundMappings.allMethods.contains(method)) {
        warnings.add(
          'Appel sortant « $method $path » ignoré : opération non autorisée en Mapping sortant.',
        );
        continue;
      }
      final sanitized = _sanitizeOutboundCallJson(
        item,
        callLabel: '$method $path',
        warnings: warnings,
      );
      final reqCount = sanitized['requestMappings'] is List
          ? (sanitized['requestMappings'] as List).length
          : 0;
      final resCount = sanitized['responseMappings'] is List
          ? (sanitized['responseMappings'] as List).length
          : 0;
      final errCount = sanitized['errorMappings'] is List
          ? (sanitized['errorMappings'] as List).length
          : 0;

      out.add(
        ReverseDesignBackendOutboundCallEntry(
          group: _str(sanitized['group']).isEmpty
              ? (DomainOutboundMappings.graphqlMethods.contains(method)
                    ? 'graphql'
                    : 'external')
              : _str(sanitized['group']),
          method: method,
          path: path,
          title: _str(sanitized['title']),
          outboundPortName: _str(sanitized['outboundPortName']),
          outboundPortMethod: _str(sanitized['outboundPortMethod']),
          targetService: _str(sanitized['targetService']),
          mappingsCount: reqCount + resCount + errCount,
          assessment: ReverseSpecAssessment.fromJson(sanitized['assessment']),
          rawPatchItem: sanitized,
          evidenceRefs: _extractEvidenceRefs(sanitized, evidenceById),
        ),
      );
    }
    return out;
  }

  static Map<String, Object?> _sanitizeOutboundCallJson(
    Map<String, Object?> raw, {
    required String callLabel,
    required List<String> warnings,
  }) {
    final copy = Map<String, Object?>.from(raw);

    // Assainir la politique de résilience pour éviter qu'une valeur hors borne
    // (ex. timeoutMs négatif ou backoff inconnu) ne fasse rejeter tout l'appel.
    final rawRes = copy['resilience'];
    if (rawRes is Map) {
      final res = Map<String, Object?>.from(rawRes);
      final authScheme = _str(res['authScheme']);
      if (authScheme.isNotEmpty &&
          !OutboundResiliencePolicy.supportedAuthSchemes.contains(authScheme)) {
        res['authScheme'] = 'none';
      }
      final backoff = _str(res['backoffStrategy']);
      if (backoff.isNotEmpty &&
          !OutboundResiliencePolicy.supportedBackoffs.contains(backoff)) {
        res['backoffStrategy'] = 'none';
      }
      final rawTimeout = res['timeoutMs'];
      if (rawTimeout is num) {
        final t = rawTimeout.toInt();
        res['timeoutMs'] = t <= 0 ? 0 : t.clamp(50, 600000);
      }
      final rawRetries = res['maxRetries'];
      if (rawRetries is num) {
        res['maxRetries'] = rawRetries.toInt().clamp(0, 20);
      }
      final cbEnabled = res['circuitBreakerEnabled'] == true;
      final rawThreshold = res['failureThreshold'];
      if (rawThreshold is num) {
        final th = rawThreshold.toInt();
        res['failureThreshold'] = cbEnabled
            ? th.clamp(1, 1000)
            : th.clamp(0, 1000);
      }
      copy['resilience'] = res;
    }
    // Un audit muet sur les relances ne doit pas en inventer pour une écriture.
    if (DomainOutboundMappings.isWriteMethod(callLabel.split(' ').first)) {
      final res = copy['resilience'];
      copy['resilience'] = <String, Object?>{
        'maxRetries': 0,
        if (res is Map) ...Map<String, Object?>.from(res),
      };
    }

    // Filtrer et normaliser les règles de mapping au lieu de faire échouer l'appel entier.
    for (final key in const <String>['requestMappings', 'responseMappings']) {
      final rawList = copy[key];
      if (rawList is! List) continue;
      final valid = <Map<String, Object?>>[];
      for (var idx = 0; idx < rawList.length; idx++) {
        final entry = rawList[idx];
        if (entry is! Map) {
          warnings.add(
            'Appel sortant « $callLabel » : $key[${idx + 1}] ignorée '
            '(objet JSON attendu, ${_describeRawValue(entry)}).',
          );
          continue;
        }
        final normalized = Map<String, Object?>.from(entry);
        final src = _firstNonEmpty(normalized, const <String>[
          'sourcePath',
          'sourceField',
          'source',
        ]);
        final dst = _firstNonEmpty(normalized, const <String>[
          'targetPath',
          'targetField',
          'target',
        ]);
        if (src.isEmpty || dst.isEmpty) {
          warnings.add(
            'Appel sortant « $callLabel » : $key[${idx + 1}] ignorée '
            '(sourcePath ou targetPath vide ; clés reçues : ${_formatKeys(entry)}).',
          );
          continue;
        }
        normalized['sourcePath'] = src;
        normalized['targetPath'] = dst;
        final rawTransform = _str(normalized['transformation']);
        if (rawTransform.isNotEmpty &&
            _str(normalized['transformExpression']).isEmpty) {
          if (rawTransform.toLowerCase() == 'direct') {
            normalized['transformKind'] ??= 'direct';
          } else {
            normalized['transformKind'] ??= 'formula';
            normalized['transformExpression'] = rawTransform;
          }
        }
        valid.add(normalized);
      }
      copy[key] = valid;
    }

    final rawErrs = copy['errorMappings'];
    if (rawErrs is List) {
      final validErrs = <Map<String, Object?>>[];
      for (var idx = 0; idx < rawErrs.length; idx++) {
        final entry = rawErrs[idx];
        if (entry is! Map) {
          warnings.add(
            'Appel sortant « $callLabel » : errorMappings[${idx + 1}] ignorée '
            '(objet JSON attendu, ${_describeRawValue(entry)}).',
          );
          continue;
        }
        final normalized = Map<String, Object?>.from(entry);
        final code = _firstNonEmpty(normalized, const <String>[
          'externalStatusOrCode',
          'externalError',
          'statusCode',
          'httpStatus',
          'code',
        ]);
        final domainErr = _firstNonEmpty(normalized, const <String>[
          'domainErrorName',
          'domainError',
        ]);
        final fallback = _firstNonEmpty(normalized, const <String>[
          'fallbackStrategy',
          'fallback',
        ]);
        if (code.isEmpty || (domainErr.isEmpty && fallback.isEmpty)) {
          warnings.add(
            'Appel sortant « $callLabel » : errorMappings[${idx + 1}] ignorée '
            '(externalStatusOrCode ou domainErrorName/fallbackStrategy manquant ; '
            'clés reçues : ${_formatKeys(entry)}).',
          );
          continue;
        }
        normalized['externalStatusOrCode'] = code;
        if (domainErr.isNotEmpty) normalized['domainErrorName'] = domainErr;
        if (fallback.isNotEmpty) normalized['fallbackStrategy'] = fallback;
        validErrs.add(normalized);
      }
      copy['errorMappings'] = validErrs;
    }

    return copy;
  }

  static ({
    UseCaseOrchestrationSpec spec,
    Map<String, ReverseDesignArtifactProvenance> useCaseProvenanceById,
    Map<String, List<String>> useCaseApplicationFunctionCodesById,
    Map<String, ReverseDesignArtifactProvenance> sagaProvenanceById,
  })
  _parseOrchestration(
    Map<String, Object?>? map,
    List<String> warnings, {
    Map<String, String> evidenceById = const <String, String>{},
  }) {
    if (map == null) {
      return (
        spec: UseCaseOrchestrationSpec.empty,
        useCaseProvenanceById: const <String, ReverseDesignArtifactProvenance>{},
        useCaseApplicationFunctionCodesById: const <String, List<String>>{},
        sagaProvenanceById: const <String, ReverseDesignArtifactProvenance>{},
      );
    }
    final source = map['orchestration'] is Map
        ? Map<String, Object?>.from(map['orchestration'] as Map)
        : map;

    final cartography = <BoundedContextUseCaseMap>[];
    final rawCarto = source['cartography'];
    if (rawCarto is List) {
      for (var i = 0; i < rawCarto.length; i++) {
        try {
          final rawEntry = rawCarto[i];
          final sanitizedCarto = rawEntry is Map
              ? _sanitizeCartographyJson(Map<String, Object?>.from(rawEntry))
              : rawEntry;
          cartography.add(
            BoundedContextUseCaseMap.fromJson(sanitizedCarto, fallbackIndex: i),
          );
        } on Object catch (e) {
          warnings.add(
            'Entrée cartographie #${i + 1} ignorée (${_formatErrorDetail(e)}).',
          );
        }
      }
    }

    final useCases = <ApplicationUseCaseSpec>[];
    final useCaseProvenanceById = <String, ReverseDesignArtifactProvenance>{};
    final useCaseApplicationFunctionCodesById = <String, List<String>>{};
    final rawUseCases = source['useCases'];
    if (rawUseCases is List) {
      for (var i = 0; i < rawUseCases.length; i++) {
        try {
          final rawUc = rawUseCases[i];
          if (rawUc is Map) {
            final sanitized = _sanitizeUseCaseJson(
              Map<String, Object?>.from(rawUc),
            );
            final uc = ApplicationUseCaseSpec.fromJson(
              sanitized,
              fallbackIndex: i,
            );
            useCases.add(uc);
            useCaseProvenanceById[uc.id] = ReverseDesignArtifactProvenance(
              assessment: ReverseSpecAssessment.fromJson(
                sanitized['assessment'],
              ),
              evidenceRefs: _extractEvidenceRefs(sanitized, evidenceById),
            );
            final fnCodes = <String>[
              ..._stringList(sanitized['applicationFunctionCodes']),
              ..._stringList(sanitized['linkedCapabilityCodes']),
            ];
            if (fnCodes.isNotEmpty) {
              useCaseApplicationFunctionCodesById[uc.id] = fnCodes;
            }
          } else {
            warnings.add(
              'Use Case #${i + 1} ignoré '
              '(objet JSON attendu, ${_describeRawValue(rawUc)}).',
            );
          }
        } on Object catch (e) {
          warnings.add(
            'Use Case #${i + 1} ignoré (${_formatErrorDetail(e)}).',
          );
        }
      }
    }

    final sagas = <OrchestrationSagaSpec>[];
    final sagaProvenanceById = <String, ReverseDesignArtifactProvenance>{};
    final rawSagas = source['sagas'];
    if (rawSagas is List) {
      for (var i = 0; i < rawSagas.length; i++) {
        try {
          final rawSaga = rawSagas[i];
          if (rawSaga is Map) {
            final sanitized = _sanitizeSagaJson(
              Map<String, Object?>.from(rawSaga),
            );
            final saga = OrchestrationSagaSpec.fromJson(
              sanitized,
              fallbackIndex: i,
            );
            sagas.add(saga);
            sagaProvenanceById[saga.id] = ReverseDesignArtifactProvenance(
              assessment: ReverseSpecAssessment.fromJson(
                sanitized['assessment'],
              ),
              evidenceRefs: _extractEvidenceRefs(sanitized, evidenceById),
            );
          } else {
            warnings.add(
              'Saga #${i + 1} ignorée '
              '(objet JSON attendu, ${_describeRawValue(rawSaga)}).',
            );
          }
        } on Object catch (e) {
          warnings.add('Saga #${i + 1} ignorée (${_formatErrorDetail(e)}).');
        }
      }
    }

    return (
      spec: UseCaseOrchestrationSpec(
        cartography: cartography,
        useCases: useCases,
        sagas: sagas,
      ),
      useCaseProvenanceById: useCaseProvenanceById,
      useCaseApplicationFunctionCodesById: useCaseApplicationFunctionCodesById,
      sagaProvenanceById: sagaProvenanceById,
    );
  }

  static List<ReverseDesignBackendInboundEndpointEntry> _parseInboundEndpoints(
    Map<String, Object?>? map,
    List<String> warnings, {
    Map<String, String> evidenceById = const <String, String>{},
  }) {
    if (map == null) return const <ReverseDesignBackendInboundEndpointEntry>[];
    final rawList = map['endpoints'] ?? map['inboundEndpoints'];
    if (rawList is! List) {
      return const <ReverseDesignBackendInboundEndpointEntry>[];
    }
    final out = <ReverseDesignBackendInboundEndpointEntry>[];

    for (var i = 0; i < rawList.length; i++) {
      final raw = rawList[i];
      if (raw is! Map) continue;
      final item = Map<String, Object?>.from(raw);
      final method = _str(item['method']).toUpperCase();
      final path = _str(item['path']);
      if (method.isEmpty || path.isEmpty) {
        warnings.add('Endpoint entrant #${i + 1} ignoré (method ou path manquant).');
        continue;
      }
      if (!DomainInboundEndpoints.allMethods.contains(method)) {
        warnings.add(
          'Endpoint entrant « $method $path » ignoré : opération non autorisée en Points d’entrée entrants.',
        );
        continue;
      }
      final sanitized = _sanitizeInboundEndpointJson(item);
      out.add(
        ReverseDesignBackendInboundEndpointEntry(
          group: _str(sanitized['group']).isEmpty
              ? (DomainInboundEndpoints.graphqlMethods.contains(method)
                    ? 'graphql'
                    : 'rest')
              : _str(sanitized['group']),
          method: method,
          path: path,
          title: _str(sanitized['title']),
          operationId: _str(sanitized['operationId']),
          security: _str(sanitized['security']),
          assessment: ReverseSpecAssessment.fromJson(sanitized['assessment']),
          rawPatchItem: sanitized,
          evidenceRefs: _extractEvidenceRefs(sanitized, evidenceById),
        ),
      );
    }
    return out;
  }

  static Map<String, Object?> _sanitizeCartographyJson(
    Map<String, Object?> raw,
  ) {
    final copy = Map<String, Object?>.from(raw);
    if (copy['useCaseCodes'] == null && copy['useCaseIds'] != null) {
      copy['useCaseCodes'] = copy['useCaseIds'];
    }
    if (copy['sagaCodes'] == null && copy['sagaIds'] != null) {
      copy['sagaCodes'] = copy['sagaIds'];
    }
    return copy;
  }

  static Map<String, Object?> _sanitizeUseCaseJson(Map<String, Object?> raw) {
    final copy = Map<String, Object?>.from(raw);
    final rawVer = _str(copy['version']);
    if (rawVer.isNotEmpty && !ContractDetails.versionPattern.hasMatch(rawVer)) {
      copy['version'] = '1.0.0';
    }
    if (_str(copy['code']).isEmpty &&
        RegExp(r'^UC[-_]?\d+$', caseSensitive: false).hasMatch(_str(copy['id']))) {
      copy['code'] = _str(copy['id']).toUpperCase();
    }
    for (final key in const <String>['triggerInputs', 'outputs']) {
      final val = copy[key];
      if (val is Map) {
        copy[key] = <Map<String, Object?>>[
          for (final entry in val.entries)
            if ('${entry.key}'.trim().isNotEmpty)
              <String, Object?>{
                'name': '${entry.key}'.trim(),
                'type': _str(entry.value).isEmpty
                    ? 'string'
                    : _str(entry.value),
              },
        ];
      }
    }
    return copy;
  }

  static Map<String, Object?> _sanitizeSagaJson(Map<String, Object?> raw) {
    final copy = Map<String, Object?>.from(raw);
    final rawVer = _str(copy['version']);
    if (rawVer.isNotEmpty && !ContractDetails.versionPattern.hasMatch(rawVer)) {
      copy['version'] = '1.0.0';
    }
    if (_str(copy['code']).isEmpty &&
        RegExp(
          r'^SAGA[-_]?\d+$',
          caseSensitive: false,
        ).hasMatch(_str(copy['id']))) {
      copy['code'] = _str(copy['id']).toUpperCase();
    }
    if (copy['boundedContexts'] == null &&
        _str(copy['boundedContext']).isNotEmpty) {
      copy['boundedContexts'] = <String>[_str(copy['boundedContext'])];
    }
    return copy;
  }

  static Map<String, Object?> _sanitizeInboundEndpointJson(
    Map<String, Object?> raw,
  ) {
    final copy = Map<String, Object?>.from(raw);
    if (_str(copy['title']).isEmpty) {
      final fallbackTitle = _firstNonEmpty(copy, const <String>[
        'name',
        'summary',
      ]);
      if (fallbackTitle.isNotEmpty) {
        copy['title'] = fallbackTitle;
      }
    }
    if (_str(copy['description']).isEmpty && _str(copy['summary']).isNotEmpty) {
      copy['description'] = _str(copy['summary']);
    }
    final rawSecurity = copy['security'];
    if (rawSecurity is Map) {
      final secType = _firstNonEmpty(
        Map<String, Object?>.from(rawSecurity),
        const <String>['type', 'scheme', 'mode', 'kind'],
      );
      copy['security'] = _normalizeInboundSecurity(secType);
    } else if (rawSecurity != null && rawSecurity is! String) {
      copy['security'] = _normalizeInboundSecurity(_str(rawSecurity));
    }
    return copy;
  }

  static String _normalizeInboundSecurity(String raw) {
    final norm = raw.trim().toLowerCase();
    if (norm.isEmpty ||
        norm == 'none' ||
        norm == 'none_in_app' ||
        norm == 'public' ||
        norm.contains('unauthenticated')) {
      return 'public';
    }
    if (norm.contains('bearer') || norm.contains('jwt')) return 'bearerAuth';
    if (norm.contains('apikey') || norm.contains('api_key')) return 'apiKey';
    if (norm.contains('oauth')) return 'oauth2';
    if (norm.contains('basic')) return 'basicAuth';
    return raw.trim();
  }

  static String _firstNonEmpty(Map<String, Object?> map, List<String> keys) {
    for (final k in keys) {
      final v = _str(map[k]);
      if (v.isNotEmpty) return v;
    }
    return '';
  }

  static String _formatErrorDetail(Object error) =>
      error is FormatException ? error.message : '$error';

  static String _formatKeys(Map<dynamic, dynamic> map) {
    if (map.isEmpty) return '(objet vide)';
    final keys = map.keys.take(8).map((k) => '$k').join(', ');
    final extra = map.length > 8 ? ', +${map.length - 8}' : '';
    return '$keys$extra';
  }

  static String _describeRawValue(Object? raw) {
    if (raw == null) return 'reçu null';
    if (raw is String) {
      final compact = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
      final preview = compact.length > 80
          ? '${compact.substring(0, 77)}…'
          : compact;
      return 'reçu String (« $preview »)';
    }
    if (raw is List) return 'reçu List (${raw.length} élément(s))';
    if (raw is Map) return 'reçu Map (clés : ${_formatKeys(raw)})';
    return 'reçu ${raw.runtimeType} ($raw)';
  }

  static Map<String, Object?> _decodeJsonMap(
    String raw, {
    required String label,
  }) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^\uFEFF'), '');
    if (cleaned.isEmpty) {
      throw FormatException('Le fichier JSON « $label » est vide.');
    }
    final dynamic decoded;
    try {
      decoded = jsonDecode(cleaned);
    } on FormatException catch (e) {
      throw FormatException('JSON invalide dans « $label » : ${e.message}');
    }
    if (decoded is! Map) {
      throw FormatException(
        'Le fichier « $label » doit contenir un objet JSON à la racine.',
      );
    }
    return Map<String, Object?>.from(decoded);
  }

  static String _normalizeRelPath(String raw) {
    var normalized = raw.trim().replaceAll(r'\', '/');
    while (normalized.startsWith('./')) {
      normalized = normalized.substring(2);
    }
    return normalized.replaceAll(RegExp(r'^/+|/+$'), '');
  }

  static String _baseName(String filePath) {
    final normalized = filePath.replaceAll(r'\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  static String _toKebabCode(String raw, int index) {
    final folded = BusinessAttribute.foldLatinAccents(raw).toLowerCase();
    var code = folded
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    if (code.length < 2) {
      code = 'backend-svc-${index + 1}';
    }
    if (code.length > 64) {
      code = code.substring(0, 64).replaceAll(RegExp(r'-+$'), '');
    }
    return code;
  }

  static const Set<String> _supportedSchemaVersions = <String>{'1.0'};

  static const Set<String> _indexRootKeys = <String>{
    'format',
    'schemaVersion',
    'audit',
    'manifest',
    'services',
    'coverage',
    'openQuestions',
    'evidence',
    'valueObjects',
    'contracts',
    'models',
    'calls',
    'outboundCalls',
    'orchestration',
    'useCases',
    'sagas',
    'cartography',
    'endpoints',
    'inboundEndpoints',
  };
  static const Set<String> _manifestKeys = <String>{
    'valueObjectsFile',
    'modelsContractsFile',
    'outboundMappingFile',
    'useCasesOrchestrationFile',
    'inboundEndpointsFile',
    'counts',
  };
  static const Set<String> _manifestCountKeys = <String>{
    'valueObjects',
    'contracts',
    'outboundCalls',
    'useCases',
    'sagas',
    'inboundEndpoints',
  };
  static const Set<String> _voRootKeys = <String>{
    'format',
    'schemaVersion',
    'valueObjects',
  };
  static const Set<String> _voItemKeys = <String>{
    'id',
    'scope',
    'technicalName',
    'name',
    'displayName',
    'description',
    'category',
    'version',
    'kind',
    'primitiveType',
    'enumValues',
    'schemaConstraints',
    'normalizationRules',
    'constraints',
    'validationRules',
    'fields',
    'crossFieldRules',
    'examples',
    'assessment',
    'evidenceRefs',
    'evidenceIds',
  };
  static const Set<String> _contractsRootKeys = <String>{
    'format',
    'schemaVersion',
    'contracts',
    'models',
  };
  static const Set<String> _contractItemKeys = <String>{
    'group',
    'contractType',
    'technicalName',
    'title',
    'name',
    'displayName',
    'version',
    'description',
    'isAggregateRoot',
    'aggregateRoot',
    'extends',
    'extendsObjectId',
    'discriminatorValue',
    'discriminator',
    'lifecycleStates',
    'lifecycleTransitions',
    'attributes',
    'relations',
    'businessRules',
    'domainLayer',
    'assessment',
    'evidenceRefs',
    'evidenceIds',
  };
  static const Set<String> _attributeKeys = <String>{
    'id',
    'name',
    'type',
    'required',
    'nullable',
    'unique',
    'isArray',
    'array',
    'estimatedMaxRows',
    'defaultValue',
    'default',
    'enumValues',
    'referenceObject',
    'referenceObjectId',
    'refTarget',
    'valueObject',
    'valueObjectId',
    'voRef',
    'description',
    'constraints',
    'schemaConstraints',
    'children',
    'minimum',
    'maximum',
    'exclusiveMinimum',
    'exclusiveMaximum',
    'multipleOf',
    'minLength',
    'maxLength',
    'pattern',
    'format',
    'minItems',
    'maxItems',
    'uniqueItems',
    'const',
    'examples',
    'title',
  };
  static const Set<String> _relationKeys = <String>{
    'id',
    'name',
    'targetObject',
    'targetObjectId',
    'cardinality',
    'description',
    'inverseName',
    'required',
  };
  static const Set<String> _outboundRootKeys = <String>{
    'format',
    'schemaVersion',
    'calls',
    'outboundCalls',
  };
  static const Set<String> _outboundCallKeys = <String>{
    'group',
    'method',
    'path',
    'graphqlEndpoint',
    'title',
    'operationId',
    'description',
    'version',
    'tags',
    'targetService',
    'outboundPortName',
    'outboundPortMethod',
    'requestDomainModel',
    'responseDomainModel',
    'linkedUseCaseCodes',
    'linkedUseCaseIds',
    'linkedSagaCodes',
    'linkedSagaIds',
    'linkedBusinessRuleCodes',
    'linkedBusinessRuleIds',
    'asyncProtocol',
    'messageName',
    'contentType',
    'correlationId',
    'requestSource',
    'responsesSource',
    'requestMappings',
    'responseMappings',
    'errorMappings',
    'resilience',
    'assessment',
    'evidenceRefs',
    'evidenceIds',
  };
  static const Set<String> _orchestrationRootKeys = <String>{
    'format',
    'schemaVersion',
    'orchestration',
    'cartography',
    'useCases',
    'sagas',
  };
  static const Set<String> _cartographyKeys = <String>{
    'id',
    'boundedContext',
    'description',
    'useCaseCodes',
    'useCaseIds',
    'sagaCodes',
    'sagaIds',
    'notes',
  };
  static const Set<String> _useCaseKeys = <String>{
    'id',
    'code',
    'name',
    'title',
    'version',
    'boundedContext',
    'cqrsType',
    'targetAggregate',
    'businessGoal',
    'triggerInputs',
    'businessRules',
    'inboundPort',
    'outboundPorts',
    'emittedEvents',
    'detailedProcess',
    'outputs',
    'possibleErrors',
    'scenarios',
    'acceptanceCriteria',
    'nonGoals',
    'concurrencyAndIdempotency',
    'applicationFunctionCodes',
    'linkedCapabilityCodes',
    'linkedSpecRefs',
    'usedObjects',
    'designPatterns',
    'assessment',
    'evidenceRefs',
    'evidenceIds',
  };
  static const Set<String> _sagaKeys = <String>{
    'id',
    'code',
    'name',
    'title',
    'version',
    'boundedContexts',
    'boundedContext',
    'coordinationMode',
    'triggerEventOrCommand',
    'correlationKey',
    'failureRecoveryStrategy',
    'mermaidDiagram',
    'compensationMatrix',
    'designPatterns',
    'assessment',
    'evidenceRefs',
    'evidenceIds',
  };
  static const Set<String> _inboundRootKeys = <String>{
    'format',
    'schemaVersion',
    'endpoints',
    'inboundEndpoints',
  };
  static const Set<String> _inboundEndpointKeys = <String>{
    'group',
    'method',
    'path',
    'graphqlEndpoint',
    'title',
    'name',
    'operationId',
    'description',
    'summary',
    'version',
    'deprecated',
    'security',
    'tags',
    'linkedUseCaseCodes',
    'linkedUseCaseIds',
    'linkedSagaCodes',
    'linkedSagaIds',
    'linkedBusinessRuleCodes',
    'linkedBusinessRuleIds',
    'asyncProtocol',
    'messageName',
    'contentType',
    'correlationId',
    'requestSource',
    'responsesSource',
    'requestPropertyMeta',
    'responsePropertyMeta',
    'assessment',
    'evidenceRefs',
    'evidenceIds',
  };

  static void _checkUnknownKeys(
    Map<dynamic, dynamic> map, {
    required Set<String> allowed,
    required String path,
    required List<ReverseDesignValidationIssue> issues,
  }) {
    for (final rawKey in map.keys) {
      final key = '$rawKey';
      if (!allowed.contains(key)) {
        issues.add(
          ReverseDesignValidationIssue(
            severity: ReverseDesignValidationSeverity.error,
            category: ReverseDesignValidationCategory.unknownKey,
            path: '$path/$key',
            message: 'Clé inconnue « $key ».',
          ),
        );
      }
    }
  }

  static void _collectBundleValidationIssues({
    required Map<String, Map<String, Object?>> decodedByPath,
    required Map<String, Object?>? indexMap,
    required String indexPath,
    required Map<String, Object?>? voMap,
    required String voPath,
    required Map<String, Object?>? contractsMap,
    required String contractsPath,
    required Map<String, Object?>? outboundMap,
    required String outboundPath,
    required Map<String, Object?>? orchestrationMap,
    required String orchestrationPath,
    required Map<String, Object?>? inboundMap,
    required String inboundPath,
    required List<ReverseDesignBackendValueObjectEntry> valueObjects,
    required List<ReverseDesignBackendContractEntry> contracts,
    required List<ReverseDesignBackendOutboundCallEntry> outboundCalls,
    required UseCaseOrchestrationSpec orchestration,
    required List<ReverseDesignBackendInboundEndpointEntry> inboundEndpoints,
    required List<ReverseDesignValidationIssue> issues,
  }) {
    // 1. Contrôle `schemaVersion` sur tous les fichiers chargés.
    for (final entry in decodedByPath.entries) {
      final ver = _str(entry.value['schemaVersion']);
      if (ver.isEmpty) {
        issues.add(
          ReverseDesignValidationIssue(
            severity: ReverseDesignValidationSeverity.error,
            category: ReverseDesignValidationCategory.schemaVersion,
            path: '${entry.key}#/schemaVersion',
            message: 'Champ "schemaVersion" manquant (attendu : "1.0").',
          ),
        );
      } else if (!_supportedSchemaVersions.contains(ver)) {
        issues.add(
          ReverseDesignValidationIssue(
            severity: ReverseDesignValidationSeverity.error,
            category: ReverseDesignValidationCategory.schemaVersion,
            path: '${entry.key}#/schemaVersion',
            message:
                'Version de schéma non supportée « $ver » (attendu : "1.0").',
          ),
        );
      }
    }

    // 2. Contrôle des clés inconnues + compteurs du `manifest`.
    if (indexMap != null) {
      _checkUnknownKeys(
        indexMap,
        allowed: _indexRootKeys,
        path: '$indexPath#',
        issues: issues,
      );
      final manifest = indexMap['manifest'];
      if (manifest is Map) {
        _checkUnknownKeys(
          manifest,
          allowed: _manifestKeys,
          path: '$indexPath#/manifest',
          issues: issues,
        );
        final counts = manifest['counts'];
        if (counts is Map) {
          _checkUnknownKeys(
            counts,
            allowed: _manifestCountKeys,
            path: '$indexPath#/manifest/counts',
            issues: issues,
          );
          final orchSource = orchestrationMap?['orchestration'] is Map
              ? orchestrationMap!['orchestration']! as Map
              : orchestrationMap;
          final actualByKey = <String, int?>{
            'valueObjects': voMap != null && voMap['valueObjects'] is List
                ? (voMap['valueObjects']! as List).length
                : (voMap != null ? 0 : null),
            'contracts': contractsMap != null
                ? ((contractsMap['contracts'] ?? contractsMap['models'])
                          as List?)
                      ?.length ??
                    0
                : null,
            'outboundCalls': outboundMap != null
                ? ((outboundMap['calls'] ?? outboundMap['outboundCalls'])
                          as List?)
                      ?.length ??
                    0
                : null,
            'useCases': orchSource != null
                ? (orchSource['useCases'] as List?)?.length ?? 0
                : null,
            'sagas': orchSource != null
                ? (orchSource['sagas'] as List?)?.length ?? 0
                : null,
            'inboundEndpoints': inboundMap != null
                ? ((inboundMap['endpoints'] ?? inboundMap['inboundEndpoints'])
                          as List?)
                      ?.length ??
                    0
                : null,
          };
          for (final countKey in _manifestCountKeys) {
            if (!counts.containsKey(countKey)) continue;
            final declared = counts[countKey];
            if (declared is! int || declared < 0) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.error,
                  category: ReverseDesignValidationCategory.manifestCount,
                  path: '$indexPath#/manifest/counts/$countKey',
                  message:
                      'Compteur manifest.$countKey invalide (« $declared », entier >= 0 attendu).',
                ),
              );
              continue;
            }
            final actual = actualByKey[countKey];
            if (actual != null && declared != actual) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.error,
                  category: ReverseDesignValidationCategory.manifestCount,
                  path: '$indexPath#/manifest/counts/$countKey',
                  message:
                      'Compteur manifest.$countKey = $declared différent du nombre réel ($actual).',
                ),
              );
            }
          }
        }
      }
    }

    // Index des noms connus pour la validation des références.
    final voTechLower = <String>{
      for (final vo in valueObjects) vo.spec.technicalName.toLowerCase(),
    };
    final contractTechLower = <String>{
      for (final c in contracts) c.technicalName.toLowerCase(),
    };
    final ucCodesLower = <String>{
      for (final uc in orchestration.useCases)
        if (uc.code.trim().isNotEmpty) uc.code.trim().toLowerCase(),
    };
    final ucRefsLower = <String>{
      ...ucCodesLower,
      for (final uc in orchestration.useCases) ...<String>[
        uc.id.trim().toLowerCase(),
        uc.name.trim().toLowerCase(),
      ],
    };
    final sagaCodesLower = <String>{
      for (final s in orchestration.sagas)
        if (s.code.trim().isNotEmpty) s.code.trim().toLowerCase(),
    };
    final sagaRefsLower = <String>{
      ...sagaCodesLower,
      for (final s in orchestration.sagas) ...<String>[
        s.id.trim().toLowerCase(),
        s.name.trim().toLowerCase(),
      ],
    };

    // 3. Value Objects : clés inconnues, doublons, références internes.
    if (voMap != null) {
      if (!identical(voMap, indexMap)) {
        _checkUnknownKeys(
          voMap,
          allowed: _voRootKeys,
          path: '$voPath#',
          issues: issues,
        );
      }
      final rawVos = voMap['valueObjects'];
      if (rawVos is List) {
        final seenVoNames = <String>{};
        for (var i = 0; i < rawVos.length; i++) {
          final rawVo = rawVos[i];
          if (rawVo is! Map) continue;
          _checkUnknownKeys(
            rawVo,
            allowed: _voItemKeys,
            path: '$voPath#/valueObjects[$i]',
            issues: issues,
          );
          final tech = _str(rawVo['technicalName']);
          if (tech.isNotEmpty && !seenVoNames.add(tech.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.error,
                category: ReverseDesignValidationCategory.duplicate,
                path: '$voPath#/valueObjects[$i]/technicalName',
                message: 'Value Object dupliqué « $tech ».',
              ),
            );
          }
          final rawFields = rawVo['fields'];
          if (rawFields is List) {
            final seenFieldNames = <String>{};
            for (var j = 0; j < rawFields.length; j++) {
              final rawField = rawFields[j];
              if (rawField is! Map) continue;
              _checkUnknownKeys(
                rawField,
                allowed: _attributeKeys,
                path: '$voPath#/valueObjects[$i]/fields[$j]',
                issues: issues,
              );
              final fieldName = _str(rawField['name']);
              if (fieldName.isNotEmpty &&
                  !seenFieldNames.add(fieldName.toLowerCase())) {
                issues.add(
                  ReverseDesignValidationIssue(
                    severity: ReverseDesignValidationSeverity.error,
                    category: ReverseDesignValidationCategory.duplicate,
                    path: '$voPath#/valueObjects[$i]/fields[$j]/name',
                    message:
                        'Champ dupliqué « $fieldName » dans le Value Object « ${tech.isEmpty ? '#${i + 1}' : tech} ».',
                  ),
                );
              }
              final voRef = _firstNonEmpty(
                Map<String, Object?>.from(rawField),
                const <String>['valueObject', 'valueObjectId', 'voRef'],
              );
              if (voRef.isNotEmpty && !voTechLower.contains(voRef.toLowerCase())) {
                issues.add(
                  ReverseDesignValidationIssue(
                    severity: ReverseDesignValidationSeverity.warning,
                    category: ReverseDesignValidationCategory.reference,
                    path: '$voPath#/valueObjects[$i]/fields[$j]/valueObject',
                    message: 'Value Object référencé introuvable « $voRef ».',
                    unresolvedTargetName: voRef,
                    referenceKind: 'valueObject',
                  ),
                );
              }
            }
          }
        }
      }
    }

    // 4. Modèles & Contrats : clés inconnues, doublons (attributs/enfants/relations),
    // héritage circulaire et références.
    void validateAttributeTree({
      required List<dynamic> rawAttrs,
      required String parentPath,
      required String ownerLabel,
    }) {
      final seenNames = <String>{};
      for (var j = 0; j < rawAttrs.length; j++) {
        final rawAttr = rawAttrs[j];
        if (rawAttr is! Map) continue;
        final attrPath = '$parentPath[$j]';
        _checkUnknownKeys(
          rawAttr,
          allowed: _attributeKeys,
          path: attrPath,
          issues: issues,
        );
        final attrName = _str(rawAttr['name']);
        if (attrName.isNotEmpty && !seenNames.add(attrName.toLowerCase())) {
          issues.add(
            ReverseDesignValidationIssue(
              severity: ReverseDesignValidationSeverity.error,
              category: ReverseDesignValidationCategory.duplicate,
              path: '$attrPath/name',
              message:
                  'Attribut dupliqué « $attrName » dans « $ownerLabel ».',
            ),
          );
        }
        final attrMap = Map<String, Object?>.from(rawAttr);
        final typeNorm = _str(rawAttr['type']).toLowerCase();
        final refTarget = _firstNonEmpty(attrMap, const <String>[
          'referenceObject',
          'referenceObjectId',
          'refTarget',
        ]);
        if ((typeNorm == 'ref' || typeNorm == 'reference') &&
            refTarget.isNotEmpty &&
            !contractTechLower.contains(refTarget.toLowerCase())) {
          issues.add(
            ReverseDesignValidationIssue(
              severity: ReverseDesignValidationSeverity.warning,
              category: ReverseDesignValidationCategory.reference,
              path: '$attrPath/referenceObject',
              message:
                  'Contrat référencé introuvable « $refTarget » depuis « $ownerLabel.$attrName ».',
              unresolvedTargetName: refTarget,
              referenceKind: 'contract',
            ),
          );
        }
        final voRef = _firstNonEmpty(attrMap, const <String>[
          'valueObject',
          'valueObjectId',
          'voRef',
        ]);
        if ((typeNorm == 'vo' ||
                typeNorm == 'valueobject' ||
                typeNorm == 'value_object' ||
                typeNorm == 'value-object') &&
            voRef.isNotEmpty &&
            !voTechLower.contains(voRef.toLowerCase())) {
          issues.add(
            ReverseDesignValidationIssue(
              severity: ReverseDesignValidationSeverity.warning,
              category: ReverseDesignValidationCategory.reference,
              path: '$attrPath/valueObject',
              message:
                  'Value Object référencé introuvable « $voRef » depuis « $ownerLabel.$attrName ».',
              unresolvedTargetName: voRef,
              referenceKind: 'valueObject',
            ),
          );
        }
        final rawChildren = rawAttr['children'];
        if (rawChildren is List) {
          validateAttributeTree(
            rawAttrs: rawChildren,
            parentPath: '$attrPath/children',
            ownerLabel: '$ownerLabel.$attrName',
          );
        }
      }
    }

    if (contractsMap != null) {
      if (!identical(contractsMap, indexMap)) {
        _checkUnknownKeys(
          contractsMap,
          allowed: _contractsRootKeys,
          path: '$contractsPath#',
          issues: issues,
        );
      }
      final rawContracts = contractsMap['contracts'] ?? contractsMap['models'];
      if (rawContracts is List) {
        final seenContractTech = <String>{};
        final extendsByTechLower =
            <String, ({int index, String tech, String parent})>{};

        for (var i = 0; i < rawContracts.length; i++) {
          final rawContract = rawContracts[i];
          if (rawContract is! Map) continue;
          final cPath = '$contractsPath#/contracts[$i]';
          _checkUnknownKeys(
            rawContract,
            allowed: _contractItemKeys,
            path: cPath,
            issues: issues,
          );
          final tech = _str(rawContract['technicalName']);
          final ownerLabel = tech.isEmpty ? '#${i + 1}' : tech;
          if (tech.isNotEmpty && !seenContractTech.add(tech.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.error,
                category: ReverseDesignValidationCategory.duplicate,
                path: '$cPath/technicalName',
                message: 'Contrat dupliqué « $tech ».',
              ),
            );
          }

          final rawExt = _str(rawContract['extendsObjectId']).isNotEmpty
              ? _str(rawContract['extendsObjectId'])
              : _str(rawContract['extends']);
          if (tech.isNotEmpty && rawExt.isNotEmpty) {
            extendsByTechLower.putIfAbsent(
              tech.toLowerCase(),
              () => (index: i, tech: tech, parent: rawExt),
            );
            if (!contractTechLower.contains(rawExt.toLowerCase())) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.reference,
                  path: '$cPath/extends',
                  message:
                      'Contrat parent « $rawExt » introuvable pour « $ownerLabel ».',
                  unresolvedTargetName: rawExt,
                  referenceKind: 'contract',
                ),
              );
            }
          }

          final rawAttrs = rawContract['attributes'];
          if (rawAttrs is List) {
            validateAttributeTree(
              rawAttrs: rawAttrs,
              parentPath: '$cPath/attributes',
              ownerLabel: ownerLabel,
            );
          }

          final rawRels = rawContract['relations'];
          if (rawRels is List) {
            final seenRelNames = <String>{};
            for (var j = 0; j < rawRels.length; j++) {
              final rawRel = rawRels[j];
              if (rawRel is! Map) continue;
              final relPath = '$cPath/relations[$j]';
              _checkUnknownKeys(
                rawRel,
                allowed: _relationKeys,
                path: relPath,
                issues: issues,
              );
              final relName = _str(rawRel['name']);
              if (relName.isNotEmpty && !seenRelNames.add(relName.toLowerCase())) {
                issues.add(
                  ReverseDesignValidationIssue(
                    severity: ReverseDesignValidationSeverity.error,
                    category: ReverseDesignValidationCategory.duplicate,
                    path: '$relPath/name',
                    message:
                        'Relation dupliquée « $relName » dans « $ownerLabel ».',
                  ),
                );
              }
              final targetObj = _str(
                rawRel['targetObject'] ?? rawRel['targetObjectId'],
              );
              if (targetObj.isNotEmpty &&
                  !contractTechLower.contains(targetObj.toLowerCase())) {
                issues.add(
                  ReverseDesignValidationIssue(
                    severity: ReverseDesignValidationSeverity.warning,
                    category: ReverseDesignValidationCategory.reference,
                    path: '$relPath/targetObject',
                    message:
                        'Contrat cible « $targetObj » introuvable pour la relation « $ownerLabel.$relName ».',
                    unresolvedTargetName: targetObj,
                    referenceKind: 'contract',
                  ),
                );
              }
            }
          }
        }

        // Détection des cycles d'héritage `extends`.
        for (final entry in extendsByTechLower.entries) {
          final visited = <String>{entry.key};
          final chain = <String>[entry.value.tech];
          var cur = entry.value.parent.toLowerCase();
          while (extendsByTechLower.containsKey(cur)) {
            final next = extendsByTechLower[cur]!;
            chain.add(next.tech);
            if (!visited.add(cur)) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.error,
                  category: ReverseDesignValidationCategory.circularInheritance,
                  path:
                      '$contractsPath#/contracts[${entry.value.index}]/extends',
                  message:
                      'Héritage circulaire détecté : ${chain.join(' -> ')}.',
                ),
              );
              break;
            }
            cur = next.parent.toLowerCase();
          }
        }

        // Détection des collisions entre une relation et un attribut hérité,
        // ainsi que des relations techniques d'héritage redondantes avec `extends`.
        final contractByTechLower = <String, ReverseDesignBackendContractEntry>{
          for (final c in contracts) c.technicalName.toLowerCase(): c,
        };
        for (final entry in extendsByTechLower.entries) {
          final child = contractByTechLower[entry.key];
          if (child == null || child.object.relations.isEmpty) continue;
          final inheritedAttrNames = <String>{};
          final ancestorTechs = <String>{};
          final visited = <String>{entry.key};
          var cur = entry.value.parent.toLowerCase();
          while (contractByTechLower.containsKey(cur) && visited.add(cur)) {
            ancestorTechs.add(cur);
            final parent = contractByTechLower[cur]!;
            for (final attr in parent.object.attributes) {
              inheritedAttrNames.add(attr.name.toLowerCase());
            }
            final nextExt = parent.object.extendsObjectId?.trim().toLowerCase();
            if (nextExt == null || nextExt.isEmpty) break;
            cur = nextExt;
          }
          for (var rIdx = 0; rIdx < child.object.relations.length; rIdx++) {
            final rel = child.object.relations[rIdx];
            final relNameLower = rel.name.toLowerCase();
            final targetLower = rel.targetObjectId.trim().toLowerCase();
            if (inheritedAttrNames.contains(relNameLower)) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.contractNormalization,
                  path:
                      '$contractsPath#/contracts[${entry.value.index}]/relations[$rIdx]',
                  message:
                      '${child.technicalName}.${rel.name} : relation redondante avec un attribut hérité via extends.',
                ),
              );
            } else if ((relNameLower == 'extends' ||
                    relNameLower.startsWith('inherits')) &&
                ancestorTechs.contains(targetLower)) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.contractNormalization,
                  path:
                      '$contractsPath#/contracts[${entry.value.index}]/relations[$rIdx]',
                  message:
                      '${child.technicalName}.${rel.name} : relation d’héritage redondante avec extends « ${rel.targetObjectId} ».',
                ),
              );
            }
          }
        }
      }
    }

    final dslExternalTypes = <String>{
      for (final vo in valueObjects) vo.spec.technicalName,
      for (final c in contracts) c.technicalName,
    };

    void checkDslSource({
      required String source,
      required String path,
    }) {
      if (source.trim().isEmpty) return;
      try {
        Yaml2JsonSchemasParser(externalTypes: dslExternalTypes).parse(source);
      } on FormatException catch (e) {
        final unknownTypeMatch = RegExp(
          r'type inconnu « ([^»]+) »',
        ).firstMatch(e.message);
        if (unknownTypeMatch != null) {
          final target = unknownTypeMatch.group(1)!;
          issues.add(
            ReverseDesignValidationIssue(
              severity: ReverseDesignValidationSeverity.warning,
              category: ReverseDesignValidationCategory.reference,
              path: path,
              message: e.message,
              unresolvedTargetName: target,
              referenceKind: 'contractOrValueObject',
            ),
          );
        } else {
          issues.add(
            ReverseDesignValidationIssue(
              severity: ReverseDesignValidationSeverity.error,
              category: ReverseDesignValidationCategory.syntax,
              path: path,
              message: e.message,
            ),
          );
        }
      }
    }

    // 5. Outbound Mapping : clés inconnues, références modèles et DSL.
    if (outboundMap != null) {
      if (!identical(outboundMap, indexMap)) {
        _checkUnknownKeys(
          outboundMap,
          allowed: _outboundRootKeys,
          path: '$outboundPath#',
          issues: issues,
        );
      }
      final rawCalls = outboundMap['calls'] ?? outboundMap['outboundCalls'];
      if (rawCalls is List) {
        final seenCallSigs = <String>{};
        for (var i = 0; i < rawCalls.length; i++) {
          final rawCall = rawCalls[i];
          if (rawCall is! Map) continue;
          final cPath = '$outboundPath#/calls[$i]';
          _checkUnknownKeys(
            rawCall,
            allowed: _outboundCallKeys,
            path: cPath,
            issues: issues,
          );
          final method = _str(rawCall['method']).toUpperCase();
          final rawCallPath = _str(rawCall['path']);
          if (method.isNotEmpty && rawCallPath.isNotEmpty) {
            final openApiPath = Yaml2JsonSchemasParser.parseEndpointUrl(
              rawCallPath,
            ).openApiPath;
            final sig = '$method $openApiPath';
            if (!seenCallSigs.add(sig)) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.duplicate,
                  path: cPath,
                  message:
                      'Appel sortant dupliqué « $sig » : le DSL n’autorise qu’une entrée par couple méthode + chemin.',
                ),
              );
            }
          }
          final reqModel = _str(rawCall['requestDomainModel']);
          if (reqModel.isNotEmpty &&
              !contractTechLower.contains(reqModel.toLowerCase()) &&
              !voTechLower.contains(reqModel.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.warning,
                category: ReverseDesignValidationCategory.reference,
                path: '$cPath/requestDomainModel',
                message: 'Modèle domaine requête introuvable « $reqModel ».',
                unresolvedTargetName: reqModel,
                referenceKind: 'contractOrValueObject',
              ),
            );
          }
          final resModel = _str(rawCall['responseDomainModel']);
          if (resModel.isNotEmpty &&
              !contractTechLower.contains(resModel.toLowerCase()) &&
              !voTechLower.contains(resModel.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.warning,
                category: ReverseDesignValidationCategory.reference,
                path: '$cPath/responseDomainModel',
                message: 'Modèle domaine réponse introuvable « $resModel ».',
                unresolvedTargetName: resModel,
                referenceKind: 'contractOrValueObject',
              ),
            );
          }
          checkDslSource(
            source: _str(rawCall['requestSource']),
            path: '$cPath/requestSource',
          );
          checkDslSource(
            source: _str(rawCall['responsesSource']),
            path: '$cPath/responsesSource',
          );
          for (final ucRef in <String>[
            ..._stringList(rawCall['linkedUseCaseCodes']),
            ..._stringList(rawCall['linkedUseCaseIds']),
          ]) {
            if (ucRefsLower.isNotEmpty &&
                !ucRefsLower.contains(ucRef.toLowerCase())) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.reference,
                  path: '$cPath/linkedUseCaseCodes',
                  message: 'Use Case référencé introuvable « $ucRef ».',
                  unresolvedTargetName: ucRef,
                  referenceKind: 'useCase',
                ),
              );
            }
          }
          for (final sagaRef in <String>[
            ..._stringList(rawCall['linkedSagaCodes']),
            ..._stringList(rawCall['linkedSagaIds']),
          ]) {
            if (sagaRefsLower.isNotEmpty &&
                !sagaRefsLower.contains(sagaRef.toLowerCase())) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.reference,
                  path: '$cPath/linkedSagaCodes',
                  message: 'Saga référencée introuvable « $sagaRef ».',
                  unresolvedTargetName: sagaRef,
                  referenceKind: 'saga',
                ),
              );
            }
          }
        }
      }
    }

    // 6. Use Cases & Orchestration : clés inconnues, doublons et références.
    if (orchestrationMap != null) {
      if (!identical(orchestrationMap, indexMap)) {
        _checkUnknownKeys(
          orchestrationMap,
          allowed: _orchestrationRootKeys,
          path: '$orchestrationPath#',
          issues: issues,
        );
      }
      final source = orchestrationMap['orchestration'] is Map
          ? orchestrationMap['orchestration']! as Map
          : orchestrationMap;
      final rawCarto = source['cartography'];
      if (rawCarto is List) {
        for (var i = 0; i < rawCarto.length; i++) {
          final item = rawCarto[i];
          if (item is! Map) continue;
          final cPath = '$orchestrationPath#/cartography[$i]';
          _checkUnknownKeys(
            item,
            allowed: _cartographyKeys,
            path: cPath,
            issues: issues,
          );
          for (final code in _stringList(item['useCaseCodes'] ?? item['useCaseIds'])) {
            if (!ucCodesLower.contains(code.toLowerCase())) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.reference,
                  path: '$cPath/useCaseCodes',
                  message: 'Use Case référencé introuvable « $code ».',
                  unresolvedTargetName: code,
                  referenceKind: 'useCase',
                ),
              );
            }
          }
          for (final code in _stringList(item['sagaCodes'] ?? item['sagaIds'])) {
            if (!sagaCodesLower.contains(code.toLowerCase())) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.reference,
                  path: '$cPath/sagaCodes',
                  message: 'Saga référencée introuvable « $code ».',
                  unresolvedTargetName: code,
                  referenceKind: 'saga',
                ),
              );
            }
          }
        }
      }
      final rawUcs = source['useCases'];
      if (rawUcs is List) {
        // Un audit antérieur à `usedObjects` n'en a aucun : rien à signaler.
        final useCasesDeclareObjects = rawUcs.any(
          (item) =>
              item is Map &&
              UseCaseObjectUsage.listFromJson(item['usedObjects']).isNotEmpty,
        );
        final seenUcCodes = <String>{};
        final seenUcNames = <String>{};
        for (var i = 0; i < rawUcs.length; i++) {
          final item = rawUcs[i];
          if (item is! Map) continue;
          final uPath = '$orchestrationPath#/useCases[$i]';
          _checkUnknownKeys(
            item,
            allowed: _useCaseKeys,
            path: uPath,
            issues: issues,
          );
          final code = _str(item['code']);
          final name = _str(item['name']);
          if (code.isNotEmpty && !seenUcCodes.add(code.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.error,
                category: ReverseDesignValidationCategory.duplicate,
                path: '$uPath/code',
                message: 'Code Use Case dupliqué « $code ».',
              ),
            );
          }
          if (name.isNotEmpty && !seenUcNames.add(name.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.error,
                category: ReverseDesignValidationCategory.duplicate,
                path: '$uPath/name',
                message: 'Nom Use Case dupliqué « $name ».',
              ),
            );
          }
          final targetAgg = _str(item['targetAggregate']);
          if (targetAgg.isNotEmpty &&
              !contractTechLower.contains(targetAgg.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.warning,
                category: ReverseDesignValidationCategory.reference,
                path: '$uPath/targetAggregate',
                message: 'Agrégat cible introuvable « $targetAgg ».',
                unresolvedTargetName: targetAgg,
                referenceKind: 'contract',
              ),
            );
          }
          _checkUsedObjects(
            item['usedObjects'],
            path: '$uPath/usedObjects',
            useCaseLabel: code.isEmpty ? name : code,
            requiresUsage: useCasesDeclareObjects,
            contractTechLower: contractTechLower,
            issues: issues,
          );
        }
      }
      final rawSagas = source['sagas'];
      if (rawSagas is List) {
        final seenSagaCodes = <String>{};
        final seenSagaNames = <String>{};
        for (var i = 0; i < rawSagas.length; i++) {
          final item = rawSagas[i];
          if (item is! Map) continue;
          final sPath = '$orchestrationPath#/sagas[$i]';
          _checkUnknownKeys(
            item,
            allowed: _sagaKeys,
            path: sPath,
            issues: issues,
          );
          final code = _str(item['code']);
          final name = _str(item['name']);
          if (code.isNotEmpty && !seenSagaCodes.add(code.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.error,
                category: ReverseDesignValidationCategory.duplicate,
                path: '$sPath/code',
                message: 'Code Saga dupliqué « $code ».',
              ),
            );
          }
          if (name.isNotEmpty && !seenSagaNames.add(name.toLowerCase())) {
            issues.add(
              ReverseDesignValidationIssue(
                severity: ReverseDesignValidationSeverity.error,
                category: ReverseDesignValidationCategory.duplicate,
                path: '$sPath/name',
                message: 'Nom Saga dupliqué « $name ».',
              ),
            );
          }
        }
      }
    }

    // Sans `usedObjects` (audit antérieur), l'usage réel n'est pas connu.
    if (orchestration.useCases.any((uc) => uc.usedObjects.isNotEmpty)) {
      _checkOrphanComponents(
        contracts: contracts,
        orchestration: orchestration,
        endpointFiles: [inboundMap, outboundMap],
        contractsPath: contractsPath,
        issues: issues,
      );
    }

    // 7. Inbound Endpoints : clés inconnues, doublons `(method, path)` et DSL.
    if (inboundMap != null) {
      if (!identical(inboundMap, indexMap)) {
        _checkUnknownKeys(
          inboundMap,
          allowed: _inboundRootKeys,
          path: '$inboundPath#',
          issues: issues,
        );
      }
      final rawEps = inboundMap['endpoints'] ?? inboundMap['inboundEndpoints'];
      if (rawEps is List) {
        final seenSigs = <String>{};
        for (var i = 0; i < rawEps.length; i++) {
          final item = rawEps[i];
          if (item is! Map) continue;
          final ePath = '$inboundPath#/endpoints[$i]';
          _checkUnknownKeys(
            item,
            allowed: _inboundEndpointKeys,
            path: ePath,
            issues: issues,
          );
          final method = _str(item['method']).toUpperCase();
          final rawEpPath = _str(item['path']);
          if (method.isNotEmpty && rawEpPath.isNotEmpty) {
            final openApiPath = Yaml2JsonSchemasParser.parseEndpointUrl(
              rawEpPath,
            ).openApiPath;
            final sig = '$method $openApiPath';
            if (!seenSigs.add(sig)) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.error,
                  category: ReverseDesignValidationCategory.duplicate,
                  path: ePath,
                  message: 'Endpoint entrant dupliqué « $sig ».',
                ),
              );
            }
          }
          checkDslSource(
            source: _str(item['requestSource']),
            path: '$ePath/requestSource',
          );
          checkDslSource(
            source: _str(item['responsesSource']),
            path: '$ePath/responsesSource',
          );
          for (final ucRef in <String>[
            ..._stringList(item['linkedUseCaseCodes']),
            ..._stringList(item['linkedUseCaseIds']),
          ]) {
            if (ucRefsLower.isNotEmpty &&
                !ucRefsLower.contains(ucRef.toLowerCase())) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.reference,
                  path: '$ePath/linkedUseCaseCodes',
                  message: 'Use Case référencé introuvable « $ucRef ».',
                  unresolvedTargetName: ucRef,
                  referenceKind: 'useCase',
                ),
              );
            }
          }
          for (final sagaRef in <String>[
            ..._stringList(item['linkedSagaCodes']),
            ..._stringList(item['linkedSagaIds']),
          ]) {
            if (sagaRefsLower.isNotEmpty &&
                !sagaRefsLower.contains(sagaRef.toLowerCase())) {
              issues.add(
                ReverseDesignValidationIssue(
                  severity: ReverseDesignValidationSeverity.warning,
                  category: ReverseDesignValidationCategory.reference,
                  path: '$ePath/linkedSagaCodes',
                  message: 'Saga référencée introuvable « $sagaRef ».',
                  unresolvedTargetName: sagaRef,
                  referenceKind: 'saga',
                ),
              );
            }
          }
        }
      }
    }
  }

  /// Signale les composants qu'aucun objet, aucune route ni aucun Use Case
  /// n'utilise : il leur manque un parent, ou ils sont morts dans le code.
  static void _checkOrphanComponents({
    required List<ReverseDesignBackendContractEntry> contracts,
    required UseCaseOrchestrationSpec orchestration,
    required List<Map<String, Object?>?> endpointFiles,
    required String contractsPath,
    required List<ReverseDesignValidationIssue> issues,
  }) {
    final used = <String>{
      for (final uc in orchestration.useCases) ...[
        uc.targetAggregate.toLowerCase(),
        for (final usage in uc.usedObjects) usage.object.toLowerCase(),
      ],
    };
    void visit(String owner, List<BusinessAttribute> attributes) {
      for (final attribute in attributes) {
        final target = attribute.referenceObjectId.toLowerCase();
        if (target != owner) used.add(target);
        visit(owner, attribute.children);
      }
    }

    for (final contract in contracts) {
      visit(contract.technicalName.toLowerCase(), contract.object.attributes);
      used.add((contract.object.extendsObjectId ?? '').toLowerCase());
      for (final relation in contract.object.relations) {
        used
          ..add(relation.targetObjectId.toLowerCase())
          ..add(contract.technicalName.toLowerCase());
      }
    }
    final identifier = RegExp('[A-Za-z_][A-Za-z0-9_-]*');
    for (final file in endpointFiles) {
      for (final match in identifier.allMatches(jsonEncode(file))) {
        used.add(match.group(0)!.toLowerCase());
      }
    }
    final orphans = <String>[
      for (final contract in contracts)
        if ((contract.contractType == 'component' ||
                contract.contractType == 'part') &&
            (contract.object.extendsObjectId ?? '').isEmpty &&
            !used.contains(contract.technicalName.toLowerCase()))
          contract.technicalName,
    ];
    if (orphans.isEmpty) return;
    issues.add(
      ReverseDesignValidationIssue(
        severity: ReverseDesignValidationSeverity.warning,
        category: ReverseDesignValidationCategory.reference,
        path: '$contractsPath#/contracts',
        message:
            '${orphans.length} composant(s) sans objet parent ni utilisation : '
            '${orphans.take(15).join(', ')}${orphans.length > 15 ? '…' : ''}.',
      ),
    );
  }

  /// Vérifie les objets qu'un Use Case déclare manipuler.
  static void _checkUsedObjects(
    Object? raw, {
    required String path,
    required String useCaseLabel,
    required bool requiresUsage,
    required Set<String> contractTechLower,
    required List<ReverseDesignValidationIssue> issues,
  }) {
    void warn(String message, {String? unresolved}) => issues.add(
      ReverseDesignValidationIssue(
        severity: ReverseDesignValidationSeverity.warning,
        category: ReverseDesignValidationCategory.reference,
        path: path,
        message: message,
        unresolvedTargetName: unresolved,
        referenceKind: unresolved == null ? null : 'contract',
      ),
    );
    final usages = UseCaseObjectUsage.listFromJson(raw);
    if (usages.isEmpty) {
      if (requiresUsage) {
        warn('Aucun objet utilisé déclaré pour « $useCaseLabel ».');
      }
      return;
    }
    for (final usage in usages) {
      if (!contractTechLower.contains(usage.object.toLowerCase())) {
        warn(
          'Objet utilisé introuvable « ${usage.object} » dans « $useCaseLabel ».',
          unresolved: usage.object,
        );
      }
    }
    if (raw is! List) return;
    for (final item in raw.whereType<Map<Object?, Object?>>()) {
      for (final access in _stringList(item['access'])) {
        if (UseCaseObjectAccess.tryFromJson(access) == null) {
          warn(
            'Accès « $access » inconnu pour « ${item['object']} » dans '
            '« $useCaseLabel » (input, output, read ou write).',
          );
        }
      }
    }
  }

  static String _str(Object? v) => v == null ? '' : '$v'.trim();

  static List<String> _stringList(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) return <String>[raw.trim()];
    if (raw is! List) return const <String>[];
    return <String>[
      for (final item in raw)
        if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }
}
