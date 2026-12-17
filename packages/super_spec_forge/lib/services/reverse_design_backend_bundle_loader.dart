/// Chargeur multi-fichiers et monolithique d'un bundle d'audit **Reverse Design
/// — API Backend** (`index.json`, `value-objects.json`, `models-contracts.json`,
/// `outbound-mapping.json`, `usecases-orchestration.json`,
/// `inbound-endpoints.json`) depuis le disque ou la mémoire
/// ([ReverseDesignBackendBundleLoader]).
library;

import 'dart:convert';
import 'dart:io';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_layer_spec.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/reverse_design_backend_bundle.dart';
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

    for (final entry in decodedByPath.entries) {
      final lower = entry.key.toLowerCase();
      final map = entry.value;
      final fmt = _str(map['format']).toLowerCase();

      if (fmt.contains('reverse_design_backend.index') ||
          lower == indexFileName ||
          lower.endsWith('/$indexFileName') ||
          map.containsKey('audit')) {
        indexMap ??= map;
      }
      if (fmt.contains('value_objects') ||
          lower.endsWith(valueObjectsFileName) ||
          map.containsKey('valueObjects')) {
        voMap ??= map;
      }
      if (fmt.contains('models_contracts') ||
          lower.endsWith(modelsContractsFileName) ||
          map.containsKey('contracts')) {
        contractsMap ??= map;
      }
      if (fmt.contains('outbound_mapping') ||
          lower.endsWith(outboundMappingFileName) ||
          map.containsKey('calls') ||
          map.containsKey('outboundCalls')) {
        outboundMap ??= map;
      }
      if (fmt.contains('usecases_orchestration') ||
          lower.endsWith(useCasesOrchestrationFileName) ||
          map.containsKey('useCases') ||
          map.containsKey('sagas') ||
          map.containsKey('orchestration')) {
        orchestrationMap ??= map;
      }
      if (fmt.contains('inbound_endpoints') ||
          lower.endsWith(inboundEndpointsFileName) ||
          map.containsKey('endpoints') ||
          map.containsKey('inboundEndpoints')) {
        inboundMap ??= map;
      }
    }

    // Permet aussi au manifeste de résoudre des noms personnalisés.
    final manifest = indexMap?['manifest'];
    if (manifest is Map) {
      Map<String, Object?>? byManifestKey(String key) {
        final rel = _normalizeRelPath(_str(manifest[key]));
        return rel.isEmpty ? null : decodedByPath[rel];
      }

      voMap ??= byManifestKey('valueObjectsFile');
      contractsMap ??= byManifestKey('modelsContractsFile');
      outboundMap ??= byManifestKey('outboundMappingFile');
      orchestrationMap ??= byManifestKey('useCasesOrchestrationFile');
      inboundMap ??= byManifestKey('inboundEndpointsFile');
    }

    final audit = _parseAuditMeta(indexMap?['audit']);
    final services = _parseServices(indexMap?['services'], warnings);
    final openQuestions = _parseOpenQuestions(indexMap?['openQuestions']);

    final valueObjects = _parseValueObjects(voMap, warnings);
    final contracts = _parseContracts(contractsMap, warnings);
    final outboundCalls = _parseOutboundCalls(outboundMap, warnings);
    final orchestration = _parseOrchestration(orchestrationMap, warnings);
    final inboundEndpoints = _parseInboundEndpoints(inboundMap, warnings);

    final bundle = ReverseDesignBackendBundle(
      sourceLocation: sourceLocation,
      audit: audit,
      services: services,
      valueObjects: valueObjects,
      contracts: contracts,
      outboundCalls: outboundCalls,
      orchestration: orchestration,
      inboundEndpoints: inboundEndpoints,
      openQuestions: openQuestions,
      warnings: warnings,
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

  static List<ReverseDesignBackendOpenQuestion> _parseOpenQuestions(
    Object? raw,
  ) {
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
      final question = _str(item['question']);
      if (question.isEmpty) continue;
      final rawId = _str(item['id']);
      out.add(
        ReverseDesignBackendOpenQuestion(
          id: rawId.isEmpty ? 'oq_${i + 1}' : rawId,
          question: question,
          impact: _str(item['impact']),
          context: _str(item['context']),
          evidenceRefs: _stringList(item['evidenceRefs'] ?? item['evidenceIds']),
        ),
      );
    }
    return out;
  }

  static List<ReverseDesignBackendValueObjectEntry> _parseValueObjects(
    Map<String, Object?>? map,
    List<String> warnings,
  ) {
    if (map == null) return const <ReverseDesignBackendValueObjectEntry>[];
    final rawList = map['valueObjects'];
    if (rawList is! List) return const <ReverseDesignBackendValueObjectEntry>[];
    final out = <ReverseDesignBackendValueObjectEntry>[];
    final seenTechLower = <String>{};

    for (var i = 0; i < rawList.length; i++) {
      final rawItem = rawList[i];
      if (rawItem is! Map) continue;
      try {
        final sanitized = _sanitizeValueObjectJson(
          Map<String, Object?>.from(rawItem),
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
            scope: ValueObjectScope.fromJson(rawItem['scope']),
            evidenceRefs: _stringList(rawItem['evidenceRefs']),
          ),
        );
      } on Object catch (e) {
        warnings.add('Value Object #${i + 1} ignoré ($e).');
      }
    }
    return out;
  }

  static Map<String, Object?> _sanitizeValueObjectJson(
    Map<String, Object?> raw, {
    required int index,
  }) {
    final copy = Map<String, Object?>.from(raw);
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
    List<String> warnings,
  ) {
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
            : _str(item['name']);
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
                  isInitial: sIdx == 0 ? true : null,
                ),
        ];

        final obj = BusinessObjectSpec(
          id: 'obj_${technicalName.toLowerCase()}',
          name: title,
          technicalName: technicalName,
          description: _str(item['description']),
          aggregateRoot:
              item['isAggregateRoot'] == true ||
              item['aggregateRoot'] == true ||
              contractType == 'model',
          attributes: attributes,
          relations: relations,
          lifecycleStates: lifecycleStates,
        );
        obj.validate();

        HexagonalDomainLayerSpec? domainLayer;
        if (item['domainLayer'] is Map &&
            HexagonalDomainLayerSpec.isEligibleType(contractType)) {
          try {
            final parsedLayer = HexagonalDomainLayerSpec.fromJson(
              item['domainLayer'],
            );
            if (parsedLayer.isNotEmpty) {
              domainLayer = parsedLayer;
            }
          } on Object catch (e) {
            warnings.add(
              'Couche Domain de « $technicalName » partiellement ignorée ($e).',
            );
          }
        }

        final businessRules = <BusinessRuleSpec>[];
        final rawRules = item['businessRules'];
        if (rawRules is List) {
          for (var rIdx = 0; rIdx < rawRules.length; rIdx++) {
            final rawRule = rawRules[rIdx];
            if (rawRule is! Map) continue;
            final ruleTitle = _str(rawRule['title']);
            if (ruleTitle.isEmpty) continue;
            final rawCode = _str(rawRule['code']);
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
                title: ruleTitle,
                category: BusinessRuleCategory.fromJson(rawRule['category']),
                priority: BusinessRulePriority.fromJson(rawRule['priority']),
                description: _str(rawRule['description']),
                targetObjectIds: <String>[technicalName],
                targetAttributes: _stringList(rawRule['targetAttributes']),
                trigger: _str(rawRule['trigger']),
                condition: _str(rawRule['condition']),
                effect: _str(rawRule['effect']),
                errorMessage: _str(rawRule['errorMessage']),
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
            businessRules: businessRules,
            evidenceRefs: _stringList(item['evidenceRefs']),
          ),
        );
      } on Object catch (e) {
        warnings.add('Contrat #${i + 1} ignoré ($e).');
      }
    }
    return out;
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

    // Supporte les alias `valueObject` et `referenceObject` du contrat Reverse Design.
    if (_str(copy['valueObjectId']).isEmpty &&
        _str(copy['valueObject']).isNotEmpty) {
      copy['valueObjectId'] = _str(copy['valueObject']);
    }
    if (_str(copy['referenceObjectId']).isEmpty &&
        _str(copy['referenceObject']).isNotEmpty) {
      copy['referenceObjectId'] = _str(copy['referenceObject']);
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
    List<String> warnings,
  ) {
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
              ? 'external'
              : _str(sanitized['group']),
          method: method,
          path: path,
          title: _str(sanitized['title']),
          outboundPortName: _str(sanitized['outboundPortName']),
          outboundPortMethod: _str(sanitized['outboundPortMethod']),
          targetService: _str(sanitized['targetService']),
          mappingsCount: reqCount + resCount + errCount,
          rawPatchItem: sanitized,
          evidenceRefs: _stringList(sanitized['evidenceRefs']),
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

    // Filtrer les règles de mapping incomplètes au lieu de faire échouer l'appel entier.
    for (final key in const <String>['requestMappings', 'responseMappings']) {
      final rawList = copy[key];
      if (rawList is! List) continue;
      final valid = <Map<String, Object?>>[];
      for (final entry in rawList) {
        if (entry is! Map) continue;
        final src = _str(entry['sourcePath']);
        final dst = _str(entry['targetPath']);
        if (src.isEmpty || dst.isEmpty) {
          warnings.add(
            'Appel sortant « $callLabel » : règle $key ignorée (sourcePath ou targetPath vide).',
          );
          continue;
        }
        valid.add(Map<String, Object?>.from(entry));
      }
      copy[key] = valid;
    }

    final rawErrs = copy['errorMappings'];
    if (rawErrs is List) {
      final validErrs = <Map<String, Object?>>[];
      for (final entry in rawErrs) {
        if (entry is! Map) continue;
        final code = _str(entry['externalStatusOrCode']);
        final domainErr = _str(entry['domainErrorName']);
        final fallback = _str(entry['fallbackStrategy']);
        if (code.isEmpty || (domainErr.isEmpty && fallback.isEmpty)) {
          warnings.add(
            'Appel sortant « $callLabel » : règle errorMappings ignorée (code externe ou erreur/repli manquant).',
          );
          continue;
        }
        validErrs.add(Map<String, Object?>.from(entry));
      }
      copy['errorMappings'] = validErrs;
    }

    return copy;
  }

  static UseCaseOrchestrationSpec _parseOrchestration(
    Map<String, Object?>? map,
    List<String> warnings,
  ) {
    if (map == null) return UseCaseOrchestrationSpec.empty;
    final source = map['orchestration'] is Map
        ? Map<String, Object?>.from(map['orchestration'] as Map)
        : map;

    final cartography = <BoundedContextUseCaseMap>[];
    final rawCarto = source['cartography'];
    if (rawCarto is List) {
      for (var i = 0; i < rawCarto.length; i++) {
        try {
          cartography.add(
            BoundedContextUseCaseMap.fromJson(rawCarto[i], fallbackIndex: i),
          );
        } on Object catch (e) {
          warnings.add('Entrée cartographie #${i + 1} ignorée ($e).');
        }
      }
    }

    final useCases = <ApplicationUseCaseSpec>[];
    final rawUseCases = source['useCases'];
    if (rawUseCases is List) {
      for (var i = 0; i < rawUseCases.length; i++) {
        try {
          final rawUc = rawUseCases[i];
          if (rawUc is Map) {
            final sanitized = Map<String, Object?>.from(rawUc);
            final rawVer = _str(sanitized['version']);
            if (rawVer.isNotEmpty &&
                !ContractDetails.versionPattern.hasMatch(rawVer)) {
              sanitized['version'] = '1.0.0';
            }
            useCases.add(
              ApplicationUseCaseSpec.fromJson(sanitized, fallbackIndex: i),
            );
          }
        } on Object catch (e) {
          warnings.add('Use Case #${i + 1} ignoré ($e).');
        }
      }
    }

    final sagas = <OrchestrationSagaSpec>[];
    final rawSagas = source['sagas'];
    if (rawSagas is List) {
      for (var i = 0; i < rawSagas.length; i++) {
        try {
          final rawSaga = rawSagas[i];
          if (rawSaga is Map) {
            final sanitized = Map<String, Object?>.from(rawSaga);
            final rawVer = _str(sanitized['version']);
            if (rawVer.isNotEmpty &&
                !ContractDetails.versionPattern.hasMatch(rawVer)) {
              sanitized['version'] = '1.0.0';
            }
            sagas.add(
              OrchestrationSagaSpec.fromJson(sanitized, fallbackIndex: i),
            );
          }
        } on Object catch (e) {
          warnings.add('Saga #${i + 1} ignorée ($e).');
        }
      }
    }

    return UseCaseOrchestrationSpec(
      cartography: cartography,
      useCases: useCases,
      sagas: sagas,
    );
  }

  static List<ReverseDesignBackendInboundEndpointEntry> _parseInboundEndpoints(
    Map<String, Object?>? map,
    List<String> warnings,
  ) {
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
      out.add(
        ReverseDesignBackendInboundEndpointEntry(
          group: _str(item['group']).isEmpty ? 'rest' : _str(item['group']),
          method: method,
          path: path,
          title: _str(item['title']),
          operationId: _str(item['operationId']),
          security: _str(item['security']),
          rawPatchItem: item,
          evidenceRefs: _stringList(item['evidenceRefs']),
        ),
      );
    }
    return out;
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
