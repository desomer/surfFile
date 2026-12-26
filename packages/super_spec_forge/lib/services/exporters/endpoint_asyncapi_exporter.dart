/// Générateur AsyncAPI 3.0.0 (YAML et JSON) pour un canal / opération
/// événementielle (`SUBSCRIBE`, `PUBLISH`, `RECEIVE`, `SEND`)
/// ([EndpointAsyncApiExporter]).
library;

import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/value_object_spec.dart';
import 'endpoint_openapi_exporter.dart';

/// Construit une spécification **AsyncAPI 3.0.0** complète à partir d'un nœud
/// endpoint AsyncAPI, de ses schémas `Message` (`parameters`, `headers`,
/// `payload`) et `Reply / DLQ`, et des contrats du domaine.
abstract final class EndpointAsyncApiExporter {
  /// Produit le document AsyncAPI 3.0.0 sous forme de carte sérialisable.
  static Map<String, Object?> buildDocument({
    required JsonNode endpoint,
    required EndpointDetails details,
    required List<JsonNode> messageSections,
    required List<JsonNode> replySections,
    FunctionalDomain? domain,
    LogicalEnvironment? environment,
    List<ValueObjectSpec> valueObjects = const [],
  }) {
    final verb = DomainInboundEndpoints.methodOf(endpoint);
    final action = (verb == 'PUBLISH' || verb == 'SEND') ? 'send' : 'receive';
    final parsedUrl = DomainInboundEndpoints.parsedUrlOf(endpoint);
    final address = parsedUrl.openApiPath;
    final protocol = details.asyncProtocol.trim().isNotEmpty
        ? details.asyncProtocol.trim().toLowerCase()
        : 'kafka';
    final contentType = details.contentType.trim().isNotEmpty
        ? details.contentType.trim()
        : 'application/json';
    final channelKey = _identifier(address, fallback: 'eventChannel');
    final messageKey = details.messageName.trim().isNotEmpty
        ? _preserveCaseIdentifier(
            details.messageName.trim(),
            fallback: 'EventMessage',
          )
        : _pascalCase('${channelKey}Message');
    final operationKey = details.operationId.trim().isNotEmpty
        ? _preserveCaseIdentifier(
            details.operationId.trim(),
            fallback: '${action}Event',
          )
        : '$action${_pascalCase(channelKey)}';

    final groupTag = endpoint.parent?.name;
    final tags = <String>{
      if (groupTag != null && groupTag.trim().isNotEmpty) groupTag.trim(),
      ...details.tags.where((t) => t.trim().isNotEmpty),
    }.toList();

    final referencedTypes = <String>{};
    final channelParameters = <String, Object?>{};
    Map<String, Object?>? headersSchema;
    Map<String, Object?>? payloadSchema;

    for (final section in messageSections) {
      final name = section.name.toLowerCase();
      if (name == 'parameters' || name == 'params' || name == 'path') {
        for (final param in section.children) {
          if (param.type == 'null' && param.children.isEmpty) continue;
          final meta =
              details.requestPropertyMeta[param.path] ??
              EndpointPropertyMeta.empty;
          channelParameters[param.name] = <String, Object?>{
            if (meta.description.isNotEmpty) 'description': meta.description,
            if (param.properties['enum'] is List &&
                (param.properties['enum'] as List).isNotEmpty)
              'enum': param.properties['enum'],
            if (param.properties.containsKey('default'))
              'default': '${param.properties['default']}',
            if (meta.example.isNotEmpty) 'examples': <String>[meta.example],
          };
        }
      } else if (name == 'headers' || name == 'header') {
        if (section.children.isNotEmpty ||
            (section.type != 'null' &&
                section.type != Yaml2JsonSchemasParser.objectType)) {
          headersSchema = _nodeToSchema(
            section,
            metaByPath: details.requestPropertyMeta,
            referencedTypes: referencedTypes,
          );
        }
      } else if (name == 'payload' || name == 'body') {
        if (section.children.isNotEmpty ||
            (section.type != 'null' &&
                section.type != Yaml2JsonSchemasParser.objectType)) {
          payloadSchema = _nodeToSchema(
            section,
            metaByPath: details.requestPropertyMeta,
            referencedTypes: referencedTypes,
          );
        }
      }
    }

    // Complète tout paramètre extrait de l'adresse de canal s'il n'est pas déjà listé.
    for (final urlParam in parsedUrl.pathParams) {
      channelParameters.putIfAbsent(
        urlParam.name,
        () => <String, Object?>{'description': 'Channel parameter (${urlParam.typeExpression})'},
      );
    }

    final componentsMessages = <String, Object?>{
      messageKey: <String, Object?>{
        'name': messageKey,
        if (details.title.trim().isNotEmpty) 'title': details.title.trim(),
        'contentType': contentType,
        if (details.correlationId.trim().isNotEmpty)
          'correlationId': <String, Object?>{
            'location': details.correlationId.trim(),
          },
        'headers': ?headersSchema,
        'payload': payloadSchema ?? <String, Object?>{'type': 'object'},
      },
    };

    final channels = <String, Object?>{
      channelKey: <String, Object?>{
        'address': address,
        if (channelParameters.isNotEmpty) 'parameters': channelParameters,
        'messages': <String, Object?>{
          messageKey: <String, Object?>{
            '\$ref': '#/components/messages/$messageKey',
          },
        },
      },
    };

    // Sections Reply / Ack / DLQ dans AsyncAPI 3.0.0
    Map<String, Object?>? replyBlock;
    final replyMessagesRefs = <Map<String, Object?>>[];
    final dlqSchemas = <String, Object?>{};
    for (final section in replySections) {
      final hasPayload =
          section.children.isNotEmpty ||
          (section.type != 'null' &&
              section.type != Yaml2JsonSchemasParser.objectType);
      if (!hasPayload) continue;
      final lower = section.name.toLowerCase();
      final schema = _nodeToSchema(
        section,
        metaByPath: details.responsePropertyMeta,
        referencedTypes: referencedTypes,
      );
      if (lower == 'dlq' || lower == 'error' || lower == 'errors') {
        final dlqChannelKey = '${channelKey}Dlq';
        final dlqMsgKey = '${messageKey}Dlq';
        componentsMessages[dlqMsgKey] = <String, Object?>{
          'name': dlqMsgKey,
          'contentType': contentType,
          'payload': schema,
        };
        channels[dlqChannelKey] = <String, Object?>{
          'address': '$address.dlq',
          'messages': <String, Object?>{
            dlqMsgKey: <String, Object?>{
              '\$ref': '#/components/messages/$dlqMsgKey',
            },
          },
        };
        dlqSchemas[section.name] = schema;
      } else {
        final replyMsgKey = _pascalCase('${messageKey}_${section.name}');
        componentsMessages[replyMsgKey] = <String, Object?>{
          'name': replyMsgKey,
          'contentType': contentType,
          'payload': schema,
        };
        replyMessagesRefs.add(<String, Object?>{
          '\$ref': '#/channels/${channelKey}Reply/messages/$replyMsgKey',
        });
      }
    }

    if (replyMessagesRefs.isNotEmpty) {
      final replyChannelKey = '${channelKey}Reply';
      channels[replyChannelKey] = <String, Object?>{
        'address': '$address.reply',
        'messages': <String, Object?>{
          for (final ref in replyMessagesRefs)
            (ref['\$ref']! as String).split('/').last: <String, Object?>{
              '\$ref':
                  '#/components/messages/${(ref['\$ref']! as String).split('/').last}',
            },
        },
      };
      replyBlock = <String, Object?>{
        'channel': <String, Object?>{'\$ref': '#/channels/$replyChannelKey'},
        'messages': replyMessagesRefs,
      };
    }

    final operation = <String, Object?>{
      'action': action,
      'channel': <String, Object?>{'\$ref': '#/channels/$channelKey'},
      if (details.title.trim().isNotEmpty) 'summary': details.title.trim(),
      if (details.description.trim().isNotEmpty)
        'description': details.description.trim(),
      if (tags.isNotEmpty)
        'tags': [
          for (final tag in tags) <String, Object?>{'name': tag},
        ],
      'messages': <Object?>[
        <String, Object?>{
          '\$ref': '#/channels/$channelKey/messages/$messageKey',
        },
      ],
      'reply': ?replyBlock,
    };

    final envSlug = environment?.environmentCode ?? 'prod';
    final envLabel = environment?.name ?? 'Prod';
    final domainSlug = domain?.domainCode ?? 'events';
    final defaultPort = _defaultPortFor(protocol);
    final host = defaultPort == null
        ? '$envSlug.$domainSlug.local'
        : '$envSlug.$domainSlug.local:$defaultPort';

    final schemas = _buildComponentSchemas(
      referencedTypes: referencedTypes,
      domain: domain,
      valueObjects: valueObjects,
    );
    final securitySchemes = _buildSecuritySchemes(details.security);

    return <String, Object?>{
      'asyncapi': '3.0.0',
      'info': <String, Object?>{
        'title': details.title.trim().isNotEmpty
            ? details.title.trim()
            : '${domain?.name ?? 'Events'} — $verb $address',
        'version': details.version,
        if (details.description.trim().isNotEmpty)
          'description': details.description.trim(),
      },
      'defaultContentType': contentType,
      'servers': <String, Object?>{
        envSlug: <String, Object?>{
          'host': host,
          'protocol': protocol,
          'description': envLabel,
          if (securitySchemes.isNotEmpty)
            'security': <Object?>[
              <String, Object?>{
                '\$ref': '#/components/securitySchemes/${securitySchemes.keys.first}',
              },
            ],
        },
      },
      'channels': channels,
      'operations': <String, Object?>{operationKey: operation},
      'components': <String, Object?>{
        'messages': componentsMessages,
        if (schemas.isNotEmpty) 'schemas': schemas,
        if (securitySchemes.isNotEmpty) 'securitySchemes': securitySchemes,
      },
    };
  }

  /// Rend le document AsyncAPI 3.0.0 en YAML lisible.
  static String toYaml(Map<String, Object?> document) =>
      EndpointOpenApiExporter.toYaml(document);

  /// Rend le document AsyncAPI 3.0.0 en JSON indenté (2 espaces).
  static String toPrettyJson(Map<String, Object?> document) =>
      EndpointOpenApiExporter.toPrettyJson(document);

  /// Retourne l'adresse serveur formatée pour l'aperçu (ex. `kafka://prod.pricing.local:9092`).
  static String serverPreviewUrl({
    required String protocol,
    required String envCode,
    required String domainCode,
  }) {
    final norm = protocol.trim().isEmpty ? 'kafka' : protocol.trim().toLowerCase();
    final port = _defaultPortFor(norm);
    return port == null
        ? '$norm://$envCode.$domainCode.local'
        : '$norm://$envCode.$domainCode.local:$port';
  }

  static int? _defaultPortFor(String protocol) => switch (protocol) {
    'kafka' => 9092,
    'amqp' => 5672,
    'mqtt' => 1883,
    'nats' => 4222,
    'redis' => 6379,
    'stomp' => 61613,
    _ => null,
  };

  static Map<String, Object?> _buildComponentSchemas({
    required Set<String> referencedTypes,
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
        JsonNode? matched;
        for (final group in contracts.groups) {
          for (final entry in group.children) {
            if (DomainContracts.technicalNameOf(entry) == refName ||
                entry.name == refName) {
              matched = entry;
              break;
            }
          }
          if (matched != null) break;
        }
        if (matched != null) {
          final obj = contracts.objectFor(matched);
          final effectiveAttrs = contracts.effectiveAttributesOf(matched);
          final props = <String, Object?>{};
          final required = <String>[];
          for (final attr in effectiveAttrs) {
            props[attr.name] = <String, Object?>{
              'type': _jsonSchemaType(attr.type.dslKeyword),
              if (attr.description.isNotEmpty) 'description': attr.description,
            };
            if (attr.required) required.add(attr.name);
          }
          schemas[refName] = <String, Object?>{
            'type': 'object',
            if (obj.description.isNotEmpty) 'description': obj.description,
            if (props.isNotEmpty) 'properties': props,
            if (required.isNotEmpty) 'required': required,
          };
          continue;
        }
      }
      final vo = voByName[refName];
      if (vo != null) {
        schemas[refName] = <String, Object?>{
          'type': _jsonSchemaType(vo.primitiveType.dslKeyword),
          if (vo.description.isNotEmpty) 'description': vo.description,
        };
        continue;
      }
      schemas[refName] = <String, Object?>{'type': 'object'};
    }
    return schemas;
  }

  static Map<String, Object?> _buildSecuritySchemes(String security) {
    return switch (security) {
      'bearerAuth' => <String, Object?>{
        'bearerAuth': <String, Object?>{
          'type': 'http',
          'scheme': 'bearer',
          'bearerFormat': 'JWT',
        },
      },
      'apiKey' => <String, Object?>{
        'apiKey': <String, Object?>{'type': 'apiKey', 'in': 'user'},
      },
      'basicAuth' => <String, Object?>{
        'basicAuth': <String, Object?>{'type': 'userPassword'},
      },
      'oauth2' => <String, Object?>{
        'oauth2': <String, Object?>{
          'type': 'oauth2',
          'flows': <String, Object?>{
            'clientCredentials': <String, Object?>{
              'tokenUrl': '/oauth/token',
              'availableScopes': const <String, Object?>{},
            },
          },
        },
      },
      _ => const <String, Object?>{},
    };
  }

  static Map<String, Object?> _nodeToSchema(
    JsonNode node, {
    required Map<String, EndpointPropertyMeta> metaByPath,
    required Set<String> referencedTypes,
  }) {
    final meta = metaByPath[node.path] ?? EndpointPropertyMeta.empty;
    final isArray = node.properties['array'] == true;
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
      core['examples'] = <Object>[meta.example];
    }
    return core;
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
    _ => <String, Object?>{'type': 'string'},
  };

  static String _jsonSchemaType(String keyword) => switch (keyword) {
    'int' || 'integer' => 'integer',
    'number' || 'float' || 'double' || 'decimal' => 'number',
    'bool' || 'boolean' => 'boolean',
    'json' || 'object' => 'object',
    _ => 'string',
  };

  static String _preserveCaseIdentifier(
    String raw, {
    required String fallback,
  }) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9_]+'), '');
    if (cleaned.isEmpty) return fallback;
    return RegExp(r'^[A-Za-z_]').hasMatch(cleaned) ? cleaned : '_$cleaned';
  }

  static String _identifier(String raw, {required String fallback}) {
    final parts = raw
        .replaceAll(RegExp(r'\{[^}]*\}'), ' ')
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return fallback;
    final first = parts.first.toLowerCase();
    final rest = parts
        .skip(1)
        .map((p) => '${p[0].toUpperCase()}${p.substring(1).toLowerCase()}')
        .join();
    final combined = '$first$rest';
    return RegExp(r'^[A-Za-z_]').hasMatch(combined) ? combined : '_$combined';
  }

  static String _pascalCase(String raw) {
    final parts = raw
        .split(RegExp(r'[^A-Za-z0-9]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return 'Event';
    return parts
        .map((p) => '${p[0].toUpperCase()}${p.substring(1)}')
        .join();
  }
}
