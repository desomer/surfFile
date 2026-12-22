/// Registre d'outils IA de browsing lecture seule sur un [BackendDomainProject]
/// ([BackendAiToolRegistry]).
///
/// Permet à l'assistant IA Backend d'explorer précisément les collections
/// `super_backend`, les modèles persistants et leur couche Domain hexagonale,
/// les Value Objects, les Use Cases CQRS, les Sagas, la cartographie, les
/// endpoints HTTP, les scripts QuickJS, les environnements/configurations (sans
/// jamais divulguer de secret en clair) et l'historique d'imports Design.
library;

import 'package:super_container_layout/super_container_layout.dart';

import '../models/backend_domain_project.dart';

/// Construit et documente les outils de browsing lecture seule exposés à
/// l'assistant IA de `super_backend_editor`.
abstract final class BackendAiToolRegistry {
  /// Lignes descriptives injectées dans le guide statique de l'assistant IA.
  static const List<(String, String)> _guideLines = <(String, String)>[
    (
      'list_backend_collections_and_models',
      'liste les collections `super_backend`, modèles persistants et Value Objects du domaine, ou inspecte en détail le JSON Schema et les 7 onglets de la couche Domain hexagonale d’une cible (`collectionOrModel`).',
    ),
    (
      'list_backend_use_cases_and_sagas',
      'liste ou inspecte en détail (`idOrCode`, `kind`: `all|useCase|saga|cartography`) les Use Cases CQRS (règles métier, schémas input/output, scénarios Given/When/Then), Sagas (Mermaid, étapes, compensations) et la cartographie.',
    ),
    (
      'list_backend_endpoints_and_scripts',
      'liste les endpoints HTTP configurés dans l’overlay Backend et les liaisons de scripts QuickJS (filtrables par méthode HTTP, nature ou texte).',
    ),
    (
      'list_backend_environments_and_configs',
      'consulte les environnements, systèmes et clés de configuration du domaine (les valeurs secrètes sont toujours masquées et accessibles uniquement via `ctx.env`).',
    ),
    (
      'inspect_backend_design_dsl',
      'liste ou inspecte les entrées du catalogue de contrats Design (models, components, dto, message) et la source DSL.',
    ),
    (
      'list_backend_import_history',
      'consulte l’historique des imports Design et leurs diffs appliqués sur le projet Backend.',
    ),
  ];

  /// Guide succinct documentant les outils disponibles pour l'assistant IA.
  static String toolsGuide() => [
    'OUTILS D’INTROSPECTION LECTURE SEULE DISPONIBLES :',
    for (var i = 0; i < _guideLines.length; i++)
      '${i + 1}. `${_guideLines[i].$1}` : ${_guideLines[i].$2}',
    'Utilise ces outils à bon escient pour inspecter les schémas complets, Use Cases, Sagas, endpoints ou scripts avant de produire ta réponse JSON.',
  ].join('\n');

  /// Déclarations statiques des outils exposés au modèle LLM.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    VibeToolDeclaration(
      name: 'list_backend_collections_and_models',
      description:
          'Liste les collections super_backend, modèles persistants et Value Objects du projet, ou inspecte le JSON Schema complet et la couche Domain hexagonale (7 onglets) d’un modèle/collection précis.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'collectionOrModel': <String, Object?>{
            'type': 'string',
            'description':
                'Nom, identifiant ou technicalName d’une collection ou d’un modèle précis à inspecter en détail.',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
          'includeDetails': <String, Object?>{
            'type': 'boolean',
            'description':
                'Inclut le JSON Schema et la couche Domain hexagonale (true par défaut si collectionOrModel est renseigné).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_backend_use_cases_and_sagas',
      description:
          'Liste ou inspecte en détail les Use Cases CQRS (règles métier, schémas input/output, événements, scénarios Given/When/Then), Sagas distribuées (Mermaid, étapes, compensations) et la cartographie du domaine.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'kind': <String, Object?>{
            'type': 'string',
            'description':
                'Section ciblée : "all" (défaut), "useCase", "saga" ou "cartography".',
          },
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant, code (UC-001, SAGA-001) ou nom d’un Use Case ou d’une Saga à inspecter en détail.',
          },
          'cqrsType': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel CQRS des Use Cases (command ou query).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle.',
          },
          'includeDetails': <String, Object?>{
            'type': 'boolean',
            'description':
                'Inclut les schémas input/output, scénarios et diagramme Mermaid (true par défaut si idOrCode est renseigné).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_backend_endpoints_and_scripts',
      description:
          'Liste les endpoints HTTP de l’overlay Backend et les liaisons de scripts QuickJS.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'method': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par méthode HTTP (GET, POST, PUT, PATCH, DELETE).',
          },
          'query': <String, Object?>{
            'type': 'string',
            'description': 'Recherche texte optionnelle sur le chemin, l’identifiant ou le script.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_backend_environments_and_configs',
      description:
          'Consulte les environnements, systèmes et clés de configuration du domaine (valeurs secrètes systématiquement masquées).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'environmentId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par identifiant ou code d’environnement.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_backend_design_dsl',
      description:
          'Liste les entrées de contrats Design (models, components, dto, message) ou retourne la source DSL du domaine.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'groupName': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel par rubrique (models, components, dto, message).',
          },
          'nameOrId': <String, Object?>{
            'type': 'string',
            'description': 'Nom ou entryId d’une entrée de contrat à inspecter.',
          },
          'includeDslSource': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut le texte brut de la source DSL (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_backend_import_history',
      description:
          'Consulte l’historique des imports Design et leurs diffs sur le projet Backend.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal d’entrées retournées (défaut : 10).',
          },
        },
      },
    ),
  ];

  /// Construit un [VibeAppToolRegistry] lecture seule connecté à [readProject].
  static VibeAppToolRegistry build({
    required BackendDomainProject Function() readProject,
  }) {
    final handlers = <String, VibeToolHandler>{
      'list_backend_collections_and_models': (call) async =>
          _execCollectionsAndModels(call, readProject()),
      'list_backend_use_cases_and_sagas': (call) async =>
          _execUseCasesAndSagas(call, readProject()),
      'list_backend_endpoints_and_scripts': (call) async =>
          _execEndpointsAndScripts(call, readProject()),
      'list_backend_environments_and_configs': (call) async =>
          _execEnvironmentsAndConfigs(call, readProject()),
      'inspect_backend_design_dsl': (call) async =>
          _execInspectDsl(call, readProject()),
      'list_backend_import_history': (call) async =>
          _execImportHistory(call, readProject()),
    };

    return VibeAppToolRegistry([
      for (final decl in declarations)
        VibeRegisteredTool(declaration: decl, handler: handlers[decl.name]!),
    ]);
  }

  /// Formate un résumé court pour l'affichage dans [VibeToolTrace].
  static String summarizeResult(VibeToolCall call, VibeToolResult result) {
    final data = result.data;
    if (result.isError) {
      return (data['error'] as String?) ?? 'Erreur';
    }
    return switch (call.name) {
      'list_backend_collections_and_models' =>
        '${data['collectionsCount'] ?? 0} collection(s), ${data['modelsCount'] ?? 0} modèle(s), ${data['valueObjectsCount'] ?? 0} VO',
      'list_backend_use_cases_and_sagas' =>
        '${data['useCasesCount'] ?? 0} Use Case(s), ${data['sagasCount'] ?? 0} Saga(s)',
      'list_backend_endpoints_and_scripts' =>
        '${data['endpointsCount'] ?? 0} endpoint(s), ${data['scriptsCount'] ?? 0} script(s)',
      'list_backend_environments_and_configs' =>
        '${data['environmentsCount'] ?? 0} env., ${data['configurationsCount'] ?? 0} config(s)',
      'inspect_backend_design_dsl' =>
        '${data['contractsCount'] ?? 0} contrat(s) Design',
      'list_backend_import_history' =>
        '${data['importsCount'] ?? 0} import(s) Design',
      _ => 'OK',
    };
  }

  static String _norm(String raw) => raw.trim().toLowerCase();

  static VibeToolResult _execCollectionsAndModels(
    VibeToolCall call,
    BackendDomainProject project,
  ) {
    final target = _norm((call.arguments['collectionOrModel'] as String?) ?? '');
    final query = _norm((call.arguments['query'] as String?) ?? '');
    final includeDetails =
        call.arguments['includeDetails'] as bool? ?? target.isNotEmpty;

    final collections = <Map<String, Object?>>[];
    for (final col in project.overlay.collections) {
      if (target.isNotEmpty &&
          _norm(col.id) != target &&
          _norm(col.collectionName) != target &&
          _norm(col.label) != target &&
          _norm(col.contractEntryId ?? '') != target) {
        continue;
      }
      if (query.isNotEmpty) {
        final hay = _norm(
          '${col.id} ${col.collectionName} ${col.label} ${col.contractEntryId ?? ''}',
        );
        if (!hay.contains(query)) continue;
      }
      final linkedModel = col.contractEntryId != null
          ? project.designSpec.findContractById(col.contractEntryId!)
          : null;
      collections.add(<String, Object?>{
        'id': col.id,
        'collectionName': col.collectionName,
        'label': col.label,
        'enabled': col.enabled,
        'keyField': col.keyField,
        'deletionMode': col.deletionMode.name,
        'concurrencyMode': col.concurrencyMode.name,
        if (col.contractEntryId != null) 'contractEntryId': col.contractEntryId,
        if (col.invariantScriptPath != null)
          'invariantScriptPath': col.invariantScriptPath,
        if (includeDetails && linkedModel != null) ...<String, Object?>{
          'jsonSchema': linkedModel.jsonSchema,
          if (linkedModel.domainLayerJson.isNotEmpty)
            'domainLayer': linkedModel.domainLayerJson,
        },
      });
    }

    final models = <Map<String, Object?>>[];
    for (final model in project.designSpec.models) {
      if (target.isNotEmpty &&
          _norm(model.entryId) != target &&
          _norm(model.name) != target &&
          _norm(model.technicalName) != target) {
        continue;
      }
      if (query.isNotEmpty) {
        final hay = _norm(
          '${model.entryId} ${model.name} ${model.technicalName} ${model.title} ${model.description}',
        );
        if (!hay.contains(query)) continue;
      }
      models.add(<String, Object?>{
        'entryId': model.entryId,
        'name': model.name,
        'technicalName': model.technicalName,
        'title': model.title,
        'version': model.version,
        'attributesCount': model.attributes.length,
        'invariantsCount': model.invariants.length,
        'stateChangingCount': model.stateChangingMethods.length,
        'queryMethodsCount': model.queryMethods.length,
        'domainEventsCount': model.domainEvents.length,
        if (includeDetails) ...<String, Object?>{
          'jsonSchema': model.jsonSchema,
          'domainLayer': model.domainLayerJson,
        },
      });
    }

    final valueObjects = <Map<String, Object?>>[];
    if (target.isEmpty) {
      for (final vo in project.designSpec.valueObjects) {
        if (query.isNotEmpty) {
          final hay = _norm(
            '${vo.id} ${vo.technicalName} ${vo.name} ${vo.description}',
          );
          if (!hay.contains(query)) continue;
        }
        valueObjects.add(<String, Object?>{
          'id': vo.id,
          'technicalName': vo.technicalName,
          'name': vo.name,
          'scope': vo.scope,
          'isScalar': vo.isScalar,
          if (vo.primitiveType != null) 'primitiveType': vo.primitiveType,
          if (includeDetails) ...<String, Object?>{
            'description': vo.description,
            'fields': vo.fields,
            'examples': vo.examples,
          },
        });
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'collectionsCount': collections.length,
        'modelsCount': models.length,
        'valueObjectsCount': valueObjects.length,
        'collections': collections,
        'models': models,
        'valueObjects': valueObjects,
      },
    );
  }

  static VibeToolResult _execUseCasesAndSagas(
    VibeToolCall call,
    BackendDomainProject project,
  ) {
    final kindRaw = _norm((call.arguments['kind'] as String?) ?? 'all');
    final kind = switch (kindRaw) {
      'usecase' || 'use_case' || 'usecases' || 'uc' => 'useCase',
      'saga' || 'sagas' => 'saga',
      'cartography' || 'cartographie' => 'cartography',
      _ => 'all',
    };
    final idOrCode = _norm((call.arguments['idOrCode'] as String?) ?? '');
    final cqrsType = _norm((call.arguments['cqrsType'] as String?) ?? '');
    final query = _norm((call.arguments['query'] as String?) ?? '');
    final includeDetails =
        call.arguments['includeDetails'] as bool? ?? idOrCode.isNotEmpty;

    final includeUseCases = kind == 'all' || kind == 'useCase';
    final includeSagas =
        (kind == 'all' && cqrsType.isEmpty) || kind == 'saga';
    final includeCartography =
        (kind == 'all' && idOrCode.isEmpty && cqrsType.isEmpty) ||
        kind == 'cartography';

    final useCases = <Map<String, Object?>>[];
    if (includeUseCases) {
      for (final uc in project.designSpec.useCases) {
        if (idOrCode.isNotEmpty &&
            _norm(uc.id) != idOrCode &&
            _norm(uc.code) != idOrCode &&
            _norm(uc.name) != idOrCode) {
          continue;
        }
        if (cqrsType.isNotEmpty && _norm(uc.cqrsType) != cqrsType) {
          continue;
        }
        if (query.isNotEmpty) {
          final hay = _norm(
            '${uc.id} ${uc.code} ${uc.name} ${uc.title} ${uc.targetAggregate} ${uc.businessGoal} ${uc.businessRules.join(' ')}',
          );
          if (!hay.contains(query)) continue;
        }
        useCases.add(<String, Object?>{
          'id': uc.id,
          'code': uc.code,
          'name': uc.name,
          'title': uc.effectiveTitle,
          'cqrsType': uc.cqrsType,
          'boundedContext': uc.boundedContext,
          'targetAggregate': uc.targetAggregate,
          'businessGoal': uc.businessGoal,
          'businessRules': uc.businessRules,
          'emittedEvents': uc.emittedEvents,
          'possibleErrors': uc.possibleErrors,
          'scenariosCount': uc.scenarios.length,
          if (includeDetails) ...<String, Object?>{
            'inboundPort': uc.inboundPort,
            'outboundPorts': uc.outboundPorts,
            'detailedProcess': uc.detailedProcess,
            'scenarios': uc.scenarios,
            'inputJsonSchema': uc.inputJsonSchema,
            'outputJsonSchema': uc.outputJsonSchema,
          },
        });
      }
    }

    final sagas = <Map<String, Object?>>[];
    if (includeSagas) {
      for (final saga in project.designSpec.sagas) {
        if (idOrCode.isNotEmpty &&
            _norm(saga.id) != idOrCode &&
            _norm(saga.code) != idOrCode &&
            _norm(saga.name) != idOrCode) {
          continue;
        }
        if (query.isNotEmpty) {
          final hay = _norm(
            '${saga.id} ${saga.code} ${saga.name} ${saga.title} ${saga.boundedContext} ${saga.triggerEvent}',
          );
          if (!hay.contains(query)) continue;
        }
        sagas.add(<String, Object?>{
          'id': saga.id,
          'code': saga.code,
          'name': saga.name,
          'title': saga.title,
          'boundedContext': saga.boundedContext,
          'coordinationMode': saga.coordinationMode,
          'triggerEvent': saga.triggerEvent,
          'stepsCount': saga.steps.length,
          'compensationsCount': saga.compensations.length,
          if (includeDetails) ...<String, Object?>{
            'mermaidDiagram': saga.mermaidDiagram,
            'steps': saga.steps,
            'compensations': saga.compensations,
          },
        });
      }
    }

    final cartography = <Map<String, Object?>>[];
    if (includeCartography) {
      for (final entry in project.designSpec.cartography) {
        if (query.isNotEmpty && !_norm('$entry').contains(query)) continue;
        cartography.add(entry);
      }
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'kind': kind,
        'useCasesCount': useCases.length,
        'sagasCount': sagas.length,
        'cartographyCount': cartography.length,
        'useCases': useCases,
        'sagas': sagas,
        if (cartography.isNotEmpty || kind == 'cartography')
          'cartography': cartography,
      },
    );
  }

  static VibeToolResult _execEndpointsAndScripts(
    VibeToolCall call,
    BackendDomainProject project,
  ) {
    final methodFilter = _norm((call.arguments['method'] as String?) ?? '');
    final query = _norm((call.arguments['query'] as String?) ?? '');

    final endpoints = <Map<String, Object?>>[];
    for (final ep in project.overlay.endpoints) {
      if (methodFilter.isNotEmpty && _norm(ep.method) != methodFilter) {
        continue;
      }
      if (query.isNotEmpty) {
        final hay = _norm(
          '${ep.id} ${ep.method} ${ep.path} ${ep.kind.name} ${ep.useCaseId ?? ''} ${ep.collectionId ?? ''} ${ep.handlerScriptPath ?? ''}',
        );
        if (!hay.contains(query)) continue;
      }
      endpoints.add(<String, Object?>{
        'id': ep.id,
        'method': ep.method,
        'path': ep.path,
        'kind': ep.kind.name,
        'enabled': ep.enabled,
        if (ep.useCaseId != null) 'useCaseId': ep.useCaseId,
        if (ep.collectionId != null) 'collectionId': ep.collectionId,
        if (ep.handlerScriptPath != null)
          'handlerScriptPath': ep.handlerScriptPath,
      });
    }

    final scripts = <Map<String, Object?>>[];
    for (final sb in project.overlay.scripts) {
      if (query.isNotEmpty) {
        final hay = _norm('${sb.scriptPath} ${sb.targetKind.name} ${sb.targetId}');
        if (!hay.contains(query)) continue;
      }
      scripts.add(<String, Object?>{
        'scriptPath': sb.scriptPath,
        'targetKind': sb.targetKind.name,
        'targetId': sb.targetId,
        'enabled': sb.enabled,
      });
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'endpointsCount': endpoints.length,
        'scriptsCount': scripts.length,
        'endpoints': endpoints,
        'scripts': scripts,
      },
    );
  }

  static VibeToolResult _execEnvironmentsAndConfigs(
    VibeToolCall call,
    BackendDomainProject project,
  ) {
    final envFilter = _norm((call.arguments['environmentId'] as String?) ?? '');
    final envs = <Map<String, Object?>>[
      for (final env in project.designSpec.environments)
        if (envFilter.isEmpty ||
            _norm(env.id) == envFilter ||
            _norm(env.name) == envFilter)
          <String, Object?>{
            'id': env.id,
            'name': env.name,
            'status': env.status,
            'isActive': env.id == project.overlay.activeEnvironmentId,
          },
    ];
    final configs = <Map<String, Object?>>[
      for (final cfg in project.designSpec.configurations)
        if (envFilter.isEmpty || _norm(cfg.environmentId) == envFilter)
          <String, Object?>{
            'environmentId': cfg.environmentId,
            'configKey': cfg.configKey,
            'isSecret': cfg.isSecret,
            if (!cfg.isSecret) 'plainValue': cfg.plainValue ?? '',
          },
    ];
    final systems = <Map<String, Object?>>[
      for (final sys in project.designSpec.systems)
        <String, Object?>{
          'id': sys.id,
          'serviceCode': sys.serviceCode,
          'name': sys.name,
          'kind': sys.kind,
        },
    ];
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'activeEnvironmentId': project.overlay.activeEnvironmentId,
        'environmentsCount': envs.length,
        'configurationsCount': configs.length,
        'systemsCount': systems.length,
        'environments': envs,
        'configurations': configs,
        'systems': systems,
      },
    );
  }

  static VibeToolResult _execInspectDsl(
    VibeToolCall call,
    BackendDomainProject project,
  ) {
    final groupFilter = _norm((call.arguments['groupName'] as String?) ?? '');
    final nameOrId = _norm((call.arguments['nameOrId'] as String?) ?? '');
    final includeDslSource = call.arguments['includeDslSource'] as bool? ?? false;

    final contracts = <Map<String, Object?>>[];
    for (final entry in project.designSpec.contractEntries) {
      if (groupFilter.isNotEmpty && _norm(entry.groupName) != groupFilter) {
        continue;
      }
      if (nameOrId.isNotEmpty &&
          _norm(entry.entryId) != nameOrId &&
          _norm(entry.name) != nameOrId &&
          _norm(entry.technicalName) != nameOrId) {
        continue;
      }
      contracts.add(<String, Object?>{
        'entryId': entry.entryId,
        'name': entry.name,
        'technicalName': entry.technicalName,
        'groupName': entry.groupName,
        'dslType': entry.dslType,
        'title': entry.title,
        'version': entry.version,
        'states': entry.states,
        if (nameOrId.isNotEmpty) ...<String, Object?>{
          'jsonSchema': entry.jsonSchema,
          if (entry.domainLayerJson.isNotEmpty)
            'domainLayer': entry.domainLayerJson,
        },
      });
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'contractsCount': contracts.length,
        'contracts': contracts,
        if (includeDslSource) 'dslSource': project.designSpec.dslSource,
      },
    );
  }

  static VibeToolResult _execImportHistory(
    VibeToolCall call,
    BackendDomainProject project,
  ) {
    final rawLimit = call.arguments['limit'];
    final limit = rawLimit is num ? rawLimit.toInt().clamp(1, 50) : 10;
    final history = project.importHistory.reversed.take(limit).toList();
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'importsCount': history.length,
        'totalImportsCount': project.importHistory.length,
        'imports': [for (final item in history) item.toJson()],
      },
    );
  }
}
