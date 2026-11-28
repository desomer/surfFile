/// Constructeur dynamique de la spécification **OpenAPI 3.1.0** (compatible
/// JSON Schema Draft 2020-12) pour [BackendDomainHttpRouter].
library;

import '../../models/backend_overlay_config.dart';
import '../../models/domain_design_spec.dart';
import '../../models/json_value_utils.dart';
import '../runtime/provisioned_backend_service.dart';
import '../validation/json_schema_payload_validator.dart';

/// Générateur pur du document OpenAPI 3.1.0 d'un domaine provisionné.
abstract final class OpenApiSpecBuilder {
  /// Construit le document OpenAPI 3.1.0 décrivant les routes SCRUD, CQRS et
  /// personnalisées actives ainsi que les JSON Schemas Draft 2020-12.
  static Map<String, Object?> build({
    required ProvisionedBackendService provisionedBackend,
    Uri? serverUriOverride,
  }) {
    final spec = provisionedBackend.designSpec;
    final overlay = provisionedBackend.overlay;
    final server = overlay.server;
    final cleanPrefix = _cleanPrefix(server.apiPrefix);
    final serverUrl = serverUriOverride != null
        ? serverUriOverride.toString().replaceAll(RegExp(r'/+$'), '')
        : 'http://${server.host}:${server.port}';

    final schemas = <String, Object?>{};
    final rootDefs = <String, Object?>{};

    for (final vo in spec.valueObjects) {
      final voSchema = vo.jsonSchema.isNotEmpty
          ? vo.jsonSchema
          : JsonSchemaPayloadValidator.synthesizeValueObjectSchema(vo);
      if (voSchema.isNotEmpty) {
        schemas[vo.technicalName] = voSchema;
        rootDefs[vo.technicalName] = voSchema;
      }
    }

    for (final entry in spec.contractEntries) {
      if (entry.jsonSchema.isNotEmpty) {
        schemas[entry.technicalName] = entry.jsonSchema;
        if (entry.jsonSchema[r'$defs'] case final Map defs) {
          for (final d in defs.entries) {
            rootDefs.putIfAbsent('${d.key}', () => d.value);
          }
        }
      }
    }

    final paths = <String, Object?>{
      '$cleanPrefix/health': <String, Object?>{
        'get': const <String, Object?>{
          'operationId': 'getHealth',
          'summary': 'État de santé du backend local',
          'responses': <String, Object?>{
            '200': <String, Object?>{
              'description': 'Serveur opérationnel',
              'content': <String, Object?>{
                'application/json': <String, Object?>{
                  'schema': <String, Object?>{'type': 'object'},
                },
              },
            },
          },
        },
      },
    };

    for (final col in overlay.collections) {
      if (!col.enabled) continue;
      final scrudEp = overlay.endpoints
          .where(
            (e) =>
                e.kind == BackendEndpointKind.scrudCollection &&
                e.collectionId == col.id,
          )
          .firstOrNull;
      if (scrudEp != null && !scrudEp.enabled) continue;

      _addScrudPaths(
        paths: paths,
        col: col,
        collectionPath: scrudEp?.path ?? '$cleanPrefix/${col.collectionName}',
        contract: provisionedBackend.contractForCollection(col),
        schemas: schemas,
      );
    }

    for (final ep in overlay.endpoints) {
      if (!ep.enabled || ep.kind == BackendEndpointKind.scrudCollection) {
        continue;
      }
      _addConfiguredEndpointPath(paths: paths, spec: spec, ep: ep);
    }

    return freezeJsonMap(<String, Object?>{
      'openapi': '3.1.0',
      'jsonSchemaDialect': 'https://json-schema.org/draft/2020-12/schema',
      'info': <String, Object?>{
        'title': spec.domain.name,
        'version': '1.0.0',
        'description': spec.domain.description,
        'x-domain-code': spec.domain.domainCode,
      },
      'servers': <Map<String, Object?>>[
        <String, Object?>{'url': serverUrl},
      ],
      'paths': paths,
      'components': <String, Object?>{'schemas': schemas},
      if (rootDefs.isNotEmpty) r'$defs': rootDefs,
    });
  }

  static void _addScrudPaths({
    required Map<String, Object?> paths,
    required BackendCollectionConfig col,
    required String collectionPath,
    required ImportedContractEntry? contract,
    required Map<String, Object?> schemas,
  }) {
    final itemPath = '$collectionPath/{id}';
    final Object entitySchema =
        (contract != null && schemas.containsKey(contract.technicalName))
        ? <String, Object?>{
            r'$ref': '#/components/schemas/${contract.technicalName}',
          }
        : const <String, Object?>{'type': 'object'};

    final collectionOps = paths[collectionPath] is Map
        ? Map<String, Object?>.from(paths[collectionPath] as Map)
        : <String, Object?>{};

    collectionOps['get'] = <String, Object?>{
      'operationId': 'search_${col.collectionName}',
      'summary': 'Rechercher dans ${col.label}',
      'tags': <String>[col.collectionName],
      'parameters': const <Map<String, Object?>>[
        <String, Object?>{
          'name': 'page',
          'in': 'query',
          'schema': <String, Object?>{'type': 'integer', 'minimum': 1},
        },
        <String, Object?>{
          'name': 'pageSize',
          'in': 'query',
          'schema': <String, Object?>{'type': 'integer', 'minimum': 1},
        },
        <String, Object?>{
          'name': 'sort',
          'in': 'query',
          'schema': <String, Object?>{'type': 'string'},
        },
        <String, Object?>{
          'name': 'q',
          'in': 'query',
          'schema': <String, Object?>{'type': 'string'},
        },
      ],
      'responses': <String, Object?>{
        '200': <String, Object?>{
          'description': 'Page de résultats SCRUD',
          'content': <String, Object?>{
            'application/json': <String, Object?>{
              'schema': <String, Object?>{
                'type': 'object',
                'required': <String>['items', 'total'],
                'properties': <String, Object?>{
                  'items': <String, Object?>{
                    'type': 'array',
                    'items': entitySchema,
                  },
                  'total': const <String, Object?>{'type': 'integer'},
                  'page': const <String, Object?>{'type': 'integer'},
                  'pageSize': const <String, Object?>{'type': 'integer'},
                  'hasNext': const <String, Object?>{'type': 'boolean'},
                  'hasPrevious': const <String, Object?>{'type': 'boolean'},
                  'nextCursor': const <String, Object?>{
                    'type': <String>['string', 'null'],
                  },
                },
              },
            },
          },
        },
      },
    };

    collectionOps['post'] = <String, Object?>{
      'operationId': 'create_${col.collectionName}',
      'summary': 'Créer une entité ${col.label}',
      'tags': <String>[col.collectionName],
      'requestBody': <String, Object?>{
        'required': true,
        'content': <String, Object?>{
          'application/json': <String, Object?>{'schema': entitySchema},
        },
      },
      'responses': <String, Object?>{
        '201': <String, Object?>{
          'description': 'Entité créée',
          'content': <String, Object?>{
            'application/json': <String, Object?>{'schema': entitySchema},
          },
        },
        '400': const <String, Object?>{'description': 'Violation JSON Schema'},
        '422': const <String, Object?>{
          'description': 'Violation d’invariant métier',
        },
      },
    };
    paths[collectionPath] = collectionOps;

    final versionHeaders =
        col.concurrencyMode == BackendConcurrencyMode.optimisticVersion
        ? const <Map<String, Object?>>[
            <String, Object?>{
              'name': 'X-Expected-Version',
              'in': 'header',
              'required': false,
              'schema': <String, Object?>{'type': 'integer'},
            },
          ]
        : const <Map<String, Object?>>[];

    paths[itemPath] = <String, Object?>{
      'parameters': const <Map<String, Object?>>[
        <String, Object?>{
          'name': 'id',
          'in': 'path',
          'required': true,
          'schema': <String, Object?>{'type': 'string'},
        },
      ],
      'get': <String, Object?>{
        'operationId': 'read_${col.collectionName}',
        'summary': 'Lire une entité ${col.label}',
        'tags': <String>[col.collectionName],
        'responses': <String, Object?>{
          '200': <String, Object?>{
            'description': 'Entité trouvée',
            'content': <String, Object?>{
              'application/json': <String, Object?>{'schema': entitySchema},
            },
          },
          '404': const <String, Object?>{'description': 'Entité introuvable'},
        },
      },
      'put': <String, Object?>{
        'operationId': 'replace_${col.collectionName}',
        'summary': 'Remplacer une entité ${col.label}',
        'tags': <String>[col.collectionName],
        if (versionHeaders.isNotEmpty) 'parameters': versionHeaders,
        'requestBody': <String, Object?>{
          'required': true,
          'content': <String, Object?>{
            'application/json': <String, Object?>{'schema': entitySchema},
          },
        },
        'responses': <String, Object?>{
          '200': <String, Object?>{
            'description': 'Entité remplacée',
            'content': <String, Object?>{
              'application/json': <String, Object?>{'schema': entitySchema},
            },
          },
          '400': const <String, Object?>{
            'description': 'Violation JSON Schema',
          },
          '404': const <String, Object?>{'description': 'Entité introuvable'},
          '409': const <String, Object?>{
            'description': 'Conflit de version optimiste',
          },
          '422': const <String, Object?>{
            'description': 'Violation d’invariant métier',
          },
        },
      },
      'patch': <String, Object?>{
        'operationId': 'patch_${col.collectionName}',
        'summary': 'Mettre à jour partiellement une entité ${col.label}',
        'tags': <String>[col.collectionName],
        if (versionHeaders.isNotEmpty) 'parameters': versionHeaders,
        'requestBody': const <String, Object?>{
          'required': true,
          'content': <String, Object?>{
            'application/json': <String, Object?>{
              'schema': <String, Object?>{'type': 'object'},
            },
          },
        },
        'responses': <String, Object?>{
          '200': <String, Object?>{
            'description': 'Entité mise à jour',
            'content': <String, Object?>{
              'application/json': <String, Object?>{'schema': entitySchema},
            },
          },
          '400': const <String, Object?>{
            'description': 'Violation JSON Schema',
          },
          '404': const <String, Object?>{'description': 'Entité introuvable'},
          '409': const <String, Object?>{
            'description': 'Conflit de version optimiste',
          },
          '422': const <String, Object?>{
            'description': 'Violation d’invariant métier',
          },
        },
      },
      'delete': <String, Object?>{
        'operationId': 'delete_${col.collectionName}',
        'summary': 'Supprimer une entité ${col.label}',
        'tags': <String>[col.collectionName],
        'responses': const <String, Object?>{
          '204': <String, Object?>{'description': 'Entité supprimée'},
          '404': <String, Object?>{'description': 'Entité introuvable'},
          '409': <String, Object?>{'description': 'Archivage immuable'},
        },
      },
    };
  }

  static void _addConfiguredEndpointPath({
    required Map<String, Object?> paths,
    required DomainDesignSpec spec,
    required BackendEndpointConfig ep,
  }) {
    final openApiPath = _toOpenApiPath(ep.path);
    final pathParamNames = _extractPathParamNames(ep.path);
    final uc = ep.useCaseId != null ? spec.findUseCaseById(ep.useCaseId!) : null;
    final inSchema = _resolveInputSchema(spec, ep, uc);
    final outSchema = _resolveOutputSchema(spec, ep, uc);

    final parameters = <Map<String, Object?>>[
      for (final pName in pathParamNames)
        <String, Object?>{
          'name': pName,
          'in': 'path',
          'required': true,
          'schema': const <String, Object?>{'type': 'string'},
        },
    ];

    final methodLower = ep.method.toLowerCase();
    if (methodLower == 'get' && inSchema['properties'] is Map) {
      final reqSet = <String>{
        if (inSchema['required'] case final List rList)
          for (final r in rList) '$r',
      };
      for (final propEntry in (inSchema['properties'] as Map).entries) {
        final pKey = '${propEntry.key}';
        if (pathParamNames.contains(pKey)) continue;
        parameters.add(<String, Object?>{
          'name': pKey,
          'in': 'query',
          'required': reqSet.contains(pKey),
          'schema': propEntry.value is Map
              ? freezeJsonMap(propEntry.value as Map)
              : const <String, Object?>{'type': 'string'},
        });
      }
    }

    final opMap = <String, Object?>{
      'operationId': ep.id,
      'summary': ep.summary.isNotEmpty ? ep.summary : ep.path,
      'tags': <String>[
        switch (ep.kind) {
          BackendEndpointKind.cqrsCommand => 'cqrs-commands',
          BackendEndpointKind.cqrsQuery => 'cqrs-queries',
          _ => 'custom',
        },
      ],
      if (parameters.isNotEmpty) 'parameters': parameters,
      if (methodLower != 'get' && methodLower != 'delete')
        'requestBody': <String, Object?>{
          'required': inSchema['required'] is List,
          'content': <String, Object?>{
            'application/json': <String, Object?>{
              'schema': inSchema.isNotEmpty
                  ? inSchema
                  : const <String, Object?>{'type': 'object'},
            },
          },
        },
      'responses': <String, Object?>{
        '200': <String, Object?>{
          'description': 'Exécution réussie',
          'content': <String, Object?>{
            'application/json': <String, Object?>{
              'schema': outSchema.isNotEmpty
                  ? outSchema
                  : const <String, Object?>{'type': 'object'},
            },
          },
        },
        '400': const <String, Object?>{
          'description': 'Paramètres ou payload invalides',
        },
        '422': const <String, Object?>{'description': 'Invariant métier violé'},
      },
    };

    final pathOps = paths[openApiPath] is Map
        ? Map<String, Object?>.from(paths[openApiPath] as Map)
        : <String, Object?>{};
    pathOps[methodLower] = opMap;
    paths[openApiPath] = pathOps;
  }

  static Map<String, Object?> _resolveInputSchema(
    DomainDesignSpec spec,
    BackendEndpointConfig ep,
    ImportedUseCaseSpec? uc,
  ) {
    if (uc != null && uc.inputJsonSchema.isNotEmpty) return uc.inputJsonSchema;
    if (ep.inputContractEntryId != null) {
      final entry = spec.findContractById(ep.inputContractEntryId!);
      if (entry != null && entry.jsonSchema.isNotEmpty) return entry.jsonSchema;
    }
    return const <String, Object?>{};
  }

  static Map<String, Object?> _resolveOutputSchema(
    DomainDesignSpec spec,
    BackendEndpointConfig ep,
    ImportedUseCaseSpec? uc,
  ) {
    if (uc != null && uc.outputJsonSchema.isNotEmpty) {
      return uc.outputJsonSchema;
    }
    if (ep.outputContractEntryId != null) {
      final entry = spec.findContractById(ep.outputContractEntryId!);
      if (entry != null && entry.jsonSchema.isNotEmpty) return entry.jsonSchema;
    }
    return const <String, Object?>{};
  }

  static String _cleanPrefix(String apiPrefix) {
    final trimmed = apiPrefix.trim();
    if (trimmed.isEmpty || trimmed == '/') return '';
    final withSlash = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    return withSlash.replaceAll(RegExp(r'/+$'), '');
  }

  static String _toOpenApiPath(String rawPath) {
    final norm = rawPath.trim().isEmpty
        ? '/'
        : (rawPath.startsWith('/') ? rawPath : '/$rawPath');
    return norm
        .split('/')
        .map(
          (seg) => (seg.startsWith(':') && seg.length > 1)
              ? '{${seg.substring(1)}}'
              : seg,
        )
        .join('/');
  }

  static List<String> _extractPathParamNames(String rawPath) {
    final names = <String>[];
    for (final seg in rawPath.split('/').map((s) => s.trim())) {
      if (seg.startsWith(':') && seg.length > 1) {
        names.add(seg.substring(1));
      } else if (seg.startsWith('{') && seg.endsWith('}') && seg.length > 2) {
        names.add(seg.substring(1, seg.length - 1));
      }
    }
    return names;
  }
}
