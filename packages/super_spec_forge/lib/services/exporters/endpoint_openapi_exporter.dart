/// Générateur OpenAPI 3.0.3 (YAML et JSON) pour un point d'entrée entrant
/// ([EndpointOpenApiExporter]).
library;

import 'dart:convert';

import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/business_object_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/spec_forge_project.dart';
import '../../models/value_object_spec.dart';
import 'spec_super_designer_exporter.dart';

/// Construit la spécification OpenAPI 3.0.3 d'un endpoint à partir de ses
/// schémas DSL `Request` / `Responses`, de ses métadonnées et des contrats
/// du domaine.
abstract final class EndpointOpenApiExporter {
  /// Produit le document OpenAPI 3.0.3 sous forme de carte sérialisable.
  static Map<String, Object?> buildDocument({
    required JsonNode endpoint,
    required EndpointDetails details,
    required List<JsonNode> requestSections,
    required List<JsonNode> responseSections,
    FunctionalDomain? domain,
    LogicalEnvironment? environment,
    List<ValueObjectSpec> valueObjects = const [],
  }) {
    final method = DomainInboundEndpoints.methodOf(endpoint).toLowerCase();
    final parsedUrl = DomainInboundEndpoints.parsedUrlOf(endpoint);
    final path = parsedUrl.openApiPath;
    final groupTag = endpoint.parent?.name;
    final tags = <String>{
      if (groupTag != null && groupTag.trim().isNotEmpty) groupTag.trim(),
      ...details.tags.where((t) => t.trim().isNotEmpty),
    }.toList();

    final referencedTypes = <String>{};
    final parameters = <Map<String, Object?>>[];
    final emittedParams = <String>{};
    Map<String, Object?>? requestBody;

    for (final section in requestSections) {
      final location = section.name.toLowerCase();
      if (location == 'path' ||
          location == 'params' ||
          location == 'query' ||
          location == 'header' ||
          location == 'cookie') {
        final inLocation = location == 'params' ? 'path' : location;
        for (final param in section.children) {
          if (param.type == 'null' && param.children.isEmpty) continue;
          emittedParams.add('$inLocation:${param.name}');
          final meta =
              details.requestPropertyMeta[param.path] ??
              EndpointPropertyMeta.empty;
          final required =
              inLocation == 'path' || param.properties['required'] == true;
          parameters.add(<String, Object?>{
            'name': param.name,
            'in': inLocation,
            'required': required,
            if (meta.description.isNotEmpty) 'description': meta.description,
            if (meta.deprecated) 'deprecated': true,
            'schema': _nodeToSchema(
              param,
              metaByPath: details.requestPropertyMeta,
              referencedTypes: referencedTypes,
            ),
            if (meta.example.isNotEmpty) 'example': _coerceExample(meta.example),
          });
        }
      } else if (location == 'body') {
        final hasFields =
            section.children.isNotEmpty ||
            (section.type != 'null' &&
                section.type != Yaml2JsonSchemasParser.objectType);
        if (hasFields) {
          final bodySchema = _nodeToSchema(
            section,
            metaByPath: details.requestPropertyMeta,
            referencedTypes: referencedTypes,
          );
          final bodyMeta =
              details.requestPropertyMeta[section.path] ??
              EndpointPropertyMeta.empty;
          requestBody = <String, Object?>{
            if (bodyMeta.description.isNotEmpty)
              'description': bodyMeta.description,
            'required': section.properties['required'] == true || true,
            'content': <String, Object?>{
              'application/json': <String, Object?>{'schema': bodySchema},
            },
          };
        }
      }
    }

    // Complète automatiquement tout paramètre URL (path / query) non présent
    // dans requestSections afin que le contrat OpenAPI 3.0.3 reste complet.
    void addFallbackUrlParams(String inLocation, List<ParsedUrlParam> params) {
      for (final p in params) {
        if (!emittedParams.add('$inLocation:${p.name}')) continue;
        final synthetic = _tryParseSingleParam(p);
        parameters.add(<String, Object?>{
          'name': p.name,
          'in': inLocation,
          'required':
              inLocation == 'path' ||
              (synthetic?.properties['required'] == true),
          'schema': synthetic != null
              ? _nodeToSchema(
                  synthetic,
                  metaByPath: details.requestPropertyMeta,
                  referencedTypes: referencedTypes,
                )
              : <String, Object?>{'type': 'string'},
        });
      }
    }

    addFallbackUrlParams('path', parsedUrl.pathParams);
    addFallbackUrlParams('query', parsedUrl.queryParams);

    final responses = <String, Object?>{};
    for (final statusNode in responseSections) {
      final rawCode = statusNode.name;
      final code = RegExp(r'^[1-5][xX]{2}$').hasMatch(rawCode)
          ? rawCode.toUpperCase()
          : rawCode;
      final statusMeta =
          details.responsePropertyMeta[statusNode.path] ??
          EndpointPropertyMeta.empty;
      final hasPayload =
          statusNode.children.isNotEmpty ||
          (statusNode.type != 'null' &&
              statusNode.type != Yaml2JsonSchemasParser.objectType);
      responses[code] = <String, Object?>{
        'description': statusMeta.description.isNotEmpty
            ? statusMeta.description
            : _defaultStatusDescription(code),
        if (hasPayload)
          'content': <String, Object?>{
            'application/json': <String, Object?>{
              'schema': _nodeToSchema(
                statusNode,
                metaByPath: details.responsePropertyMeta,
                referencedTypes: referencedTypes,
              ),
            },
          },
      };
    }
    if (responses.isEmpty) {
      responses['200'] = <String, Object?>{'description': 'OK'};
    }

    final operation = <String, Object?>{
      if (tags.isNotEmpty) 'tags': tags,
      if (details.title.trim().isNotEmpty) 'summary': details.title.trim(),
      if (details.description.trim().isNotEmpty)
        'description': details.description.trim(),
      if (details.operationId.trim().isNotEmpty)
        'operationId': details.operationId.trim(),
      if (details.deprecated) 'deprecated': true,
      if (details.security.isNotEmpty && details.security != 'public')
        'security': <Object?>[
          <String, Object?>{details.security: const <String>[]},
        ],
      if (parameters.isNotEmpty) 'parameters': parameters,
      'requestBody': ?requestBody,
      'responses': responses,
    };

    final envSlug = environment?.environmentCode ?? 'prod';
    final envLabel = environment?.name ?? 'Prod';
    final domainSlug = domain?.domainCode ?? 'api';
    final components = _buildComponents(
      referencedTypes: referencedTypes,
      security: details.security,
      domain: domain,
      valueObjects: valueObjects,
    );

    return <String, Object?>{
      'openapi': '3.0.3',
      'info': <String, Object?>{
        'title': details.title.trim().isNotEmpty
            ? details.title.trim()
            : '${domain?.name ?? 'API'} — ${DomainInboundEndpoints.methodOf(endpoint)} $path',
        'version': details.version,
        if (details.description.trim().isNotEmpty)
          'description': details.description.trim(),
      },
      'servers': <Object?>[
        <String, Object?>{
          'url': 'https://$envSlug.$domainSlug.local',
          'description': envLabel,
        },
      ],
      'paths': <String, Object?>{
        path: <String, Object?>{method: operation},
      },
      if (components.isNotEmpty) 'components': components,
    };
  }

  /// Rend le document OpenAPI en JSON indenté (2 espaces).
  static String toPrettyJson(Map<String, Object?> document) =>
      const JsonEncoder.withIndent('  ').convert(document);

  /// Rend le document OpenAPI en YAML lisible.
  static String toYaml(Map<String, Object?> document) {
    final buffer = StringBuffer();
    _writeYamlMap(buffer, document, 0);
    return buffer.toString();
  }

  static Map<String, Object?> _buildComponents({
    required Set<String> referencedTypes,
    required String security,
    required FunctionalDomain? domain,
    required List<ValueObjectSpec> valueObjects,
  }) {
    final schemas = <String, Object?>{};
    final contracts = domain?.contracts;
    final voByName = <String, ValueObjectSpec>{
      for (final vo in valueObjects) vo.technicalName: vo,
    };

    for (final refName in referencedTypes) {
      if (contracts != null) {
        JsonNode? matchedEntry;
        for (final group in contracts.groups) {
          for (final entry in group.children) {
            if (DomainContracts.technicalNameOf(entry) == refName ||
                entry.name == refName) {
              matchedEntry = entry;
              break;
            }
          }
          if (matchedEntry != null) break;
        }
        if (matchedEntry != null) {
          final obj = contracts.objectFor(matchedEntry);
          final contractObjects = <BusinessObjectSpec>[
            for (final group in contracts.groups)
              for (final child in group.children) contracts.objectFor(child),
          ];
          final effectiveAttrs =
              SpecSuperDesignerExporter.resolveEffectiveAttributes(
                SpecForgeProject(
                  id: 'openapi_tmp',
                  name: domain?.name ?? 'API',
                  initialIdea: '',
                  createdAt: DateTime.fromMillisecondsSinceEpoch(0),
                  updatedAt: DateTime.fromMillisecondsSinceEpoch(0),
                  businessObjects: contractObjects,
                ),
                obj,
              );
          final props = <String, Object?>{};
          final required = <String>{};
          for (final attr in effectiveAttrs) {
            props[attr.name] = <String, Object?>{
              'type': _openApiTypeForDslKeyword(attr.type.dslKeyword),
              if (attr.description.isNotEmpty) 'description': attr.description,
            };
            if (attr.required) {
              required.add(attr.name);
            } else {
              required.remove(attr.name);
            }
          }
          schemas[refName] = <String, Object?>{
            'type': 'object',
            if (obj.description.isNotEmpty) 'description': obj.description,
            if (props.isNotEmpty) 'properties': props,
            if (required.isNotEmpty) 'required': required.toList(growable: false),
          };
          continue;
        }
      }
      final vo = voByName[refName];
      if (vo != null) {
        schemas[refName] = <String, Object?>{
          'type': _openApiTypeForDslKeyword(vo.primitiveType.dslKeyword),
          if (vo.description.isNotEmpty) 'description': vo.description,
        };
        continue;
      }
      schemas[refName] = <String, Object?>{'type': 'object'};
    }

    final securitySchemes = <String, Object?>{};
    switch (security) {
      case 'bearerAuth':
        securitySchemes['bearerAuth'] = <String, Object?>{
          'type': 'http',
          'scheme': 'bearer',
          'bearerFormat': 'JWT',
        };
      case 'apiKey':
        securitySchemes['apiKey'] = <String, Object?>{
          'type': 'apiKey',
          'in': 'header',
          'name': 'X-API-Key',
        };
      case 'basicAuth':
        securitySchemes['basicAuth'] = <String, Object?>{
          'type': 'http',
          'scheme': 'basic',
        };
      case 'oauth2':
        securitySchemes['oauth2'] = <String, Object?>{
          'type': 'oauth2',
          'flows': <String, Object?>{
            'clientCredentials': <String, Object?>{
              'tokenUrl': '/oauth/token',
              'scopes': const <String, Object?>{},
            },
          },
        };
    }

    return <String, Object?>{
      if (schemas.isNotEmpty) 'schemas': schemas,
      if (securitySchemes.isNotEmpty) 'securitySchemes': securitySchemes,
    };
  }

  static Map<String, Object?> _nodeToSchema(
    JsonNode node, {
    required Map<String, EndpointPropertyMeta> metaByPath,
    required Set<String> referencedTypes,
  }) {
    final meta = metaByPath[node.path] ?? EndpointPropertyMeta.empty;
    final isArray = node.properties['array'] == true;
    final isNullable = node.properties['nullable'] == true;
    final enumValues = node.properties['enum'];
    final hasDefault = node.properties.containsKey('default');
    final defaultValue = node.properties['default'];

    Map<String, Object?> core;
    if (node.type == Yaml2JsonSchemasParser.objectType) {
      final props = <String, Object?>{};
      final required = <String>[];
      for (final child in node.children) {
        if (child.type == Yaml2JsonSchemasParser.whenType) continue;
        props[child.name] = _nodeToSchema(
          child,
          metaByPath: metaByPath,
          referencedTypes: referencedTypes,
        );
        if (child.properties['required'] == true) {
          required.add(child.name);
        }
      }
      core = <String, Object?>{
        'type': 'object',
        if (props.isNotEmpty) 'properties': props,
        if (required.isNotEmpty) 'required': required,
      };
    } else if (node.type == Yaml2JsonSchemasParser.unionType ||
        Yaml2JsonSchemasParser.compositions.contains(node.type)) {
      final key = node.type == Yaml2JsonSchemasParser.unionType
          ? 'oneOf'
          : node.type;
      core = <String, Object?>{
        key: [
          for (final child in node.children)
            _nodeToSchema(
              child,
              metaByPath: metaByPath,
              referencedTypes: referencedTypes,
            ),
        ],
      };
    } else if (node.type == Yaml2JsonSchemasParser.enumType) {
      core = <String, Object?>{
        'type': 'string',
        if (enumValues is List && enumValues.isNotEmpty) 'enum': enumValues,
      };
    } else if (Yaml2JsonSchemasParser.primitives.contains(node.type)) {
      core = _primitiveSchema(node.type);
      if (enumValues is List && enumValues.isNotEmpty) {
        core['enum'] = enumValues;
      }
    } else {
      referencedTypes.add(node.type);
      core = <String, Object?>{'\$ref': '#/components/schemas/${node.type}'};
    }

    if (isArray) {
      core = <String, Object?>{'type': 'array', 'items': core};
    }
    if (isNullable && !core.containsKey('\$ref')) {
      core['nullable'] = true;
    }
    if (hasDefault && !core.containsKey('\$ref')) {
      core['default'] = defaultValue;
    }
    if (meta.format.isNotEmpty && !core.containsKey('\$ref')) {
      core['format'] = meta.format;
    }
    if (meta.description.isNotEmpty && !core.containsKey('\$ref')) {
      core['description'] = meta.description;
    }
    if (meta.example.isNotEmpty && !core.containsKey('\$ref')) {
      core['example'] = _coerceExample(meta.example);
    }
    if (meta.deprecated && !core.containsKey('\$ref')) {
      core['deprecated'] = true;
    }
    return core;
  }

  static JsonNode? _tryParseSingleParam(ParsedUrlParam param) {
    try {
      final roots = Yaml2JsonSchemasParser().parse(
        '_tmp:\n  ${param.name}: ${param.typeExpression}\n',
      );
      return roots.firstOrNull?.children.firstOrNull;
    } on FormatException {
      return null;
    }
  }

  static Map<String, Object?> _primitiveSchema(String type) => switch (type) {
    'int' || 'integer' => <String, Object?>{'type': 'integer'},
    'number' || 'float' || 'double' || 'decimal' => <String, Object?>{
      'type': 'number',
    },
    'bool' || 'boolean' => <String, Object?>{'type': 'boolean'},
    'uuid' => <String, Object?>{'type': 'string', 'format': 'uuid'},
    'email' => <String, Object?>{'type': 'string', 'format': 'email'},
    'url' || 'uri' => <String, Object?>{'type': 'string', 'format': 'uri'},
    'date' => <String, Object?>{'type': 'string', 'format': 'date'},
    'datetime' => <String, Object?>{'type': 'string', 'format': 'date-time'},
    'time' => <String, Object?>{'type': 'string', 'format': 'time'},
    'json' || 'any' => <String, Object?>{'type': 'object'},
    'null' => <String, Object?>{'type': 'string', 'nullable': true},
    _ => <String, Object?>{'type': 'string'},
  };

  static String _openApiTypeForDslKeyword(String keyword) => switch (keyword) {
    'int' || 'integer' => 'integer',
    'number' || 'float' || 'double' || 'decimal' => 'number',
    'bool' || 'boolean' => 'boolean',
    'json' || 'object' => 'object',
    _ => 'string',
  };

  static Object _coerceExample(String raw) {
    final trimmed = raw.trim();
    if (trimmed == 'true') return true;
    if (trimmed == 'false') return false;
    final asInt = int.tryParse(trimmed);
    if (asInt != null) return asInt;
    final asDouble = double.tryParse(trimmed);
    if (asDouble != null) return asDouble;
    return raw;
  }

  static String _defaultStatusDescription(String code) => switch (code) {
    '200' => 'OK',
    '201' => 'Created',
    '202' => 'Accepted',
    '204' => 'No Content',
    '400' => 'Bad Request',
    '401' => 'Unauthorized',
    '403' => 'Forbidden',
    '404' => 'Not Found',
    '409' => 'Conflict',
    '422' => 'Unprocessable Entity',
    '429' => 'Too Many Requests',
    '500' => 'Internal Server Error',
    '502' => 'Bad Gateway',
    '503' => 'Service Unavailable',
    '1XX' => 'Informational',
    '2XX' => 'Success',
    '3XX' => 'Redirection',
    '4XX' => 'Client Error',
    '5XX' => 'Server Error',
    _ => 'Response $code',
  };

  static void _writeYamlMap(
    StringBuffer buffer,
    Map<String, Object?> map,
    int indent,
  ) {
    final pad = ' ' * indent;
    for (final entry in map.entries) {
      final key = _yamlKey(entry.key);
      final value = entry.value;
      if (value is Map<String, Object?>) {
        if (value.isEmpty) {
          buffer.writeln('$pad$key: {}');
        } else {
          buffer.writeln('$pad$key:');
          _writeYamlMap(buffer, value, indent + 2);
        }
      } else if (value is List) {
        if (value.isEmpty) {
          buffer.writeln('$pad$key: []');
        } else {
          buffer.writeln('$pad$key:');
          _writeYamlList(buffer, value, indent + 2);
        }
      } else {
        buffer.writeln('$pad$key: ${_yamlScalar(value)}');
      }
    }
  }

  static void _writeYamlList(StringBuffer buffer, List<Object?> list, int indent) {
    final pad = ' ' * indent;
    for (final item in list) {
      if (item is Map<String, Object?>) {
        if (item.isEmpty) {
          buffer.writeln('$pad- {}');
          continue;
        }
        final entries = item.entries.toList();
        final first = entries.first;
        final firstKey = _yamlKey(first.key);
        final firstVal = first.value;
        if (firstVal is Map<String, Object?> && firstVal.isNotEmpty) {
          buffer.writeln('$pad- $firstKey:');
          _writeYamlMap(buffer, firstVal, indent + 4);
        } else if (firstVal is List && firstVal.isNotEmpty) {
          buffer.writeln('$pad- $firstKey:');
          _writeYamlList(buffer, firstVal, indent + 4);
        } else {
          buffer.writeln('$pad- $firstKey: ${_yamlScalar(firstVal)}');
        }
        if (entries.length > 1) {
          _writeYamlMap(
            buffer,
            {for (final e in entries.skip(1)) e.key: e.value},
            indent + 2,
          );
        }
      } else if (item is List) {
        buffer.writeln('$pad-');
        _writeYamlList(buffer, item, indent + 2);
      } else {
        buffer.writeln('$pad- ${_yamlScalar(item)}');
      }
    }
  }

  static String _yamlKey(String key) {
    if (RegExp(r'^[A-Za-z_][\w-]*$').hasMatch(key) &&
        !const {'true', 'false', 'null', 'yes', 'no'}.contains(key.toLowerCase())) {
      return key;
    }
    return "'${key.replaceAll("'", "''")}'";
  }

  static String _yamlScalar(Object? value) {
    if (value == null) return 'null';
    if (value is bool || value is num) return '$value';
    final text = '$value';
    if (text.isEmpty) return "''";
    if (text.contains('\n')) {
      final indented = text.split('\n').map((l) => '  $l').join('\n');
      return '|\n$indented';
    }
    final needsQuote =
        text.startsWith(RegExp(r'''[\s#&*!|>'"%@`{}\[\],?-]''')) ||
        text.endsWith(' ') ||
        text.contains(': ') ||
        text.contains(' #') ||
        RegExp(r'^(true|false|null|yes|no|\d+(\.\d+)?)$', caseSensitive: false)
            .hasMatch(text);
    if (!needsQuote) return text;
    return "'${text.replaceAll("'", "''")}'";
  }
}
