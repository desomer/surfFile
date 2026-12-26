/// Générateur de schéma **GraphQL SDL** (`.graphql`) et de document d'opération
/// cliente pour les points d'entrée entrants et appels sortants GraphQL
/// (`QUERY`, `MUTATION`, `SUBSCRIPTION`) ([EndpointGraphQlExporter]).
library;

import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/value_object_spec.dart';

/// Entrée unitaire transmise à [EndpointGraphQlExporter.buildConsolidatedSdl].
class GraphQlOperationInput {
  /// Crée une opération GraphQL à consolider dans un schéma SDL.
  const GraphQlOperationInput({
    required this.endpoint,
    required this.details,
    required this.requestSections,
    required this.responseSections,
  });

  /// Nœud endpoint DSL (`QUERY <name>`, `MUTATION <name>`, `SUBSCRIPTION <name>`).
  final JsonNode endpoint;

  /// Métadonnées et sources YAML associées à l'opération.
  final EndpointDetails details;

  /// Sections parsées de `requestSource` (`headers`, `arguments`).
  final List<JsonNode> requestSections;

  /// Sections parsées de `responsesSource` (`data`, `errors`).
  final List<JsonNode> responseSections;
}

/// Génère un schéma **GraphQL SDL** (`.graphql`) ainsi qu'un document
/// d'opération cliente (`query` / `mutation` / `subscription`) à partir des
/// définitions YAML DSL d'opérations GraphQL.
abstract final class EndpointGraphQlExporter {
  /// URL d'aperçu du serveur GraphQL pour l'environnement donné.
  static String endpointPreviewUrl({
    required String graphqlEndpoint,
    required String envCode,
    required String domainCode,
  }) {
    final normalizedPath = graphqlEndpoint.trim().isEmpty
        ? EndpointDetails.defaultGraphQlEndpoint
        : (graphqlEndpoint.trim().startsWith('/')
              ? graphqlEndpoint.trim()
              : '/${graphqlEndpoint.trim()}');
    final env = envCode.trim().isEmpty ? 'prod' : envCode.trim();
    final dom = domainCode.trim().isEmpty ? 'api' : domainCode.trim();
    return 'https://$env.$dom.local$normalizedPath';
  }

  /// Construit le schéma **GraphQL SDL** (`.graphql`) pour une seule opération.
  static String buildOperationSdl({
    required JsonNode endpoint,
    required EndpointDetails details,
    required List<JsonNode> requestSections,
    required List<JsonNode> responseSections,
    FunctionalDomain? domain,
    LogicalEnvironment? environment,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
    List<JsonNode> sharedTypes = const <JsonNode>[],
  }) => buildConsolidatedSdl(
    operations: <GraphQlOperationInput>[
      GraphQlOperationInput(
        endpoint: endpoint,
        details: details,
        requestSections: requestSections,
        responseSections: responseSections,
      ),
    ],
    domain: domain,
    environment: environment,
    valueObjects: valueObjects,
    sharedTypes: sharedTypes,
  );

  /// Construit un schéma **GraphQL SDL** consolidé pour un ensemble d'opérations
  /// GraphQL d'un domaine (utilisé pour l'aperçu et OpenSpec `contracts/graphql/`).
  static String buildConsolidatedSdl({
    required List<GraphQlOperationInput> operations,
    FunctionalDomain? domain,
    LogicalEnvironment? environment,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
    List<JsonNode> sharedTypes = const <JsonNode>[],
  }) {
    final collector = _SdlCollector(
      domain: domain,
      valueObjects: valueObjects,
    );

    collector.registerSharedTypes(sharedTypes);
    for (final op in operations) {
      collector.registerSharedTypes(
        [
          for (final section in op.requestSections)
            if (DomainInboundEndpoints.isSchemaType(section)) section,
        ],
        metaByPath: op.details.requestPropertyMeta,
      );
      collector.registerSharedTypes(
        [
          for (final section in op.responseSections)
            if (DomainInboundEndpoints.isSchemaType(section)) section,
        ],
        metaByPath: op.details.responsePropertyMeta,
      );
    }

    final queries = <String>[];
    final mutations = <String>[];
    final subscriptions = <String>[];
    final endpointPaths = <String>{};

    for (final op in operations) {
      final verb = DomainInboundEndpoints.methodOf(op.endpoint).toUpperCase();
      final fieldName = _sanitizeFieldName(
        DomainInboundEndpoints.operationNameOf(op.endpoint),
      );
      endpointPaths.add(op.details.effectiveGraphQlEndpoint);

      final argDefs = <String>[];
      for (final section in op.requestSections) {
        if (DomainInboundEndpoints.isSchemaType(section)) continue;
        final lower = section.name.toLowerCase();
        if (lower == 'arguments' || lower == 'args' || lower == 'variables') {
          for (final arg in section.children) {
            if (arg.type == 'null' && arg.children.isEmpty) continue;
            final gqlType = collector.resolveType(
              arg,
              hintPrefix: '${_pascalCase(fieldName)}${_pascalCase(arg.name)}',
              isInput: true,
              metaByPath: op.details.requestPropertyMeta,
            );
            final defaultLiteral = arg.properties.containsKey('default')
                ? ' = ${_graphqlLiteral(arg.properties['default'])}'
                : '';
            final meta = op.details.requestPropertyMeta[arg.path];
            final deprecatedDir = (meta?.deprecated ?? false)
                ? ' @deprecated'
                : '';
            argDefs.add('${arg.name}: $gqlType$defaultLiteral$deprecatedDir');
          }
        }
      }

      String returnType = 'Boolean';
      for (final section in op.responseSections) {
        if (DomainInboundEndpoints.isSchemaType(section)) continue;
        final lower = section.name.toLowerCase();
        if (lower == 'data' || lower == 'result' || lower == 'payload') {
          if (section.type == Yaml2JsonSchemasParser.objectType &&
              section.children.isNotEmpty) {
            final payloadTypeName = '${_pascalCase(fieldName)}Payload';
            collector.defineObjectType(
              typeName: payloadTypeName,
              fields: section.children,
              isInput: false,
              metaByPath: op.details.responsePropertyMeta,
              description: op.details.responsePropertyMeta[section.path]?.description,
            );
            returnType = section.properties['array'] == true
                ? '[$payloadTypeName!]!'
                : (section.properties['nullable'] == true
                      ? payloadTypeName
                      : '$payloadTypeName!');
          } else if (section.type != 'null' &&
              section.type != Yaml2JsonSchemasParser.objectType) {
            returnType = collector.resolveType(
              section,
              hintPrefix: '${_pascalCase(fieldName)}Result',
              isInput: false,
              metaByPath: op.details.responsePropertyMeta,
            );
          }
        } else if (lower == 'errors' || lower == 'error') {
          if (section.type == Yaml2JsonSchemasParser.objectType &&
              section.children.isNotEmpty) {
            collector.defineObjectType(
              typeName: '${_pascalCase(fieldName)}Error',
              fields: section.children,
              isInput: false,
              metaByPath: op.details.responsePropertyMeta,
              description:
                  'Extensions d’erreur GraphQL documentées pour `$fieldName`.',
            );
          }
        }
      }

      final fieldBlock = StringBuffer();
      final docParts = <String>[
        if (op.details.title.trim().isNotEmpty) op.details.title.trim(),
        if (op.details.description.trim().isNotEmpty)
          op.details.description.trim(),
      ];
      if (docParts.isNotEmpty) {
        _writeDocString(fieldBlock, docParts.join('\n'), indent: '  ');
      }
      final argsText = argDefs.isEmpty ? '' : '(${argDefs.join(', ')})';
      final deprecatedDir = op.details.deprecated ? ' @deprecated' : '';
      fieldBlock.writeln('  $fieldName$argsText: $returnType$deprecatedDir');

      switch (verb) {
        case 'MUTATION':
          mutations.add(fieldBlock.toString().trimRight());
        case 'SUBSCRIPTION':
          subscriptions.add(fieldBlock.toString().trimRight());
        default:
          queries.add(fieldBlock.toString().trimRight());
      }
    }

    collector.materializeReferencedDomainModels();

    final out = StringBuffer();
    final domainLabel = domain != null
        ? '${domain.name} (${domain.domainCode})'
        : 'GraphQL API';
    out.writeln('# GraphQL SDL — $domainLabel');
    if (endpointPaths.isNotEmpty) {
      final envCode = environment?.environmentCode ?? 'prod';
      final domCode = domain?.domainCode ?? 'api';
      final urls = endpointPaths
          .map(
            (p) => endpointPreviewUrl(
              graphqlEndpoint: p,
              envCode: envCode,
              domainCode: domCode,
            ),
          )
          .join(', ');
      out.writeln('# Endpoint: $urls');
    }
    out.writeln();

    if (collector.scalars.isNotEmpty) {
      for (final entry in collector.scalars.entries) {
        if (entry.value.isNotEmpty) {
          _writeDocString(out, entry.value);
        }
        out.writeln('scalar ${entry.key}');
      }
      out.writeln();
    }

    if (collector.enums.isNotEmpty) {
      for (final block in collector.enums.values) {
        out
          ..writeln(block)
          ..writeln();
      }
    }

    if (collector.interfaces.isNotEmpty) {
      for (final block in collector.interfaces.values) {
        out
          ..writeln(block)
          ..writeln();
      }
    }

    if (collector.unions.isNotEmpty) {
      for (final block in collector.unions.values) {
        out
          ..writeln(block)
          ..writeln();
      }
    }

    if (queries.isNotEmpty) {
      out.writeln('type Query {');
      for (final q in queries) {
        out.writeln(q);
      }
      out
        ..writeln('}')
        ..writeln();
    }

    if (mutations.isNotEmpty) {
      out.writeln('type Mutation {');
      for (final m in mutations) {
        out.writeln(m);
      }
      out
        ..writeln('}')
        ..writeln();
    }

    if (subscriptions.isNotEmpty) {
      out.writeln('type Subscription {');
      for (final s in subscriptions) {
        out.writeln(s);
      }
      out
        ..writeln('}')
        ..writeln();
    }

    for (final block in collector.inputs.values) {
      out
        ..writeln(block)
        ..writeln();
    }

    for (final block in collector.types.values) {
      out
        ..writeln(block)
        ..writeln();
    }

    return '${out.toString().trimRight()}\n';
  }

  /// Génère un document d'opération cliente GraphQL prêt à l'exécution
  /// (`query`, `mutation` ou `subscription`), utile en aperçu de Mapping sortant.
  static String buildClientOperationDocument({
    required JsonNode endpoint,
    required EndpointDetails details,
    required List<JsonNode> requestSections,
    required List<JsonNode> responseSections,
    FunctionalDomain? domain,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
    List<JsonNode> sharedTypes = const <JsonNode>[],
  }) {
    final verb = DomainInboundEndpoints.methodOf(endpoint).toLowerCase();
    final opKind = (verb == 'mutation' || verb == 'subscription')
        ? verb
        : 'query';
    final fieldName = _sanitizeFieldName(
      DomainInboundEndpoints.operationNameOf(endpoint),
    );
    final opName = details.operationId.trim().isNotEmpty
        ? _pascalCase(details.operationId.trim())
        : _pascalCase(fieldName);

    final collector = _SdlCollector(
      domain: domain,
      valueObjects: valueObjects,
    )..registerSharedTypes(sharedTypes);

    final varDecls = <String>[];
    final argBindings = <String>[];
    final headers = <String>[];
    for (final section in requestSections) {
      if (DomainInboundEndpoints.isSchemaType(section)) continue;
      final lower = section.name.toLowerCase();
      if (lower == 'arguments' || lower == 'args' || lower == 'variables') {
        for (final arg in section.children) {
          if (arg.type == 'null' && arg.children.isEmpty) continue;
          final gqlType = collector.resolveType(
            arg,
            hintPrefix: '${_pascalCase(fieldName)}${_pascalCase(arg.name)}',
            isInput: true,
            metaByPath: details.requestPropertyMeta,
          );
          varDecls.add('\$${arg.name}: $gqlType');
          argBindings.add('${arg.name}: \$${arg.name}');
        }
      } else if (lower == 'headers' || lower == 'header') {
        for (final h in section.children) {
          headers.add(h.name);
        }
      }
    }

    final sharedByName = <String, JsonNode>{
      for (final node in sharedTypes) node.name: node,
    };
    List<String> fieldsForNamedType(String typeName) {
      final shared = sharedByName[typeName];
      if (shared != null && shared.children.isNotEmpty) {
        return [
          for (final c in shared.children)
            if (c.type != Yaml2JsonSchemasParser.whenType) c.name,
        ];
      }
      return _contractFieldsForType(typeName, domain);
    }

    final selectionLines = <String>[];
    for (final section in responseSections) {
      if (DomainInboundEndpoints.isSchemaType(section)) continue;
      final lower = section.name.toLowerCase();
      if (lower == 'data' || lower == 'result' || lower == 'payload') {
        if (section.type == Yaml2JsonSchemasParser.objectType &&
            section.children.isNotEmpty) {
          for (final child in section.children) {
            _writeSelectionNode(child, selectionLines, indent: '    ');
          }
        } else if ((section.type == Yaml2JsonSchemasParser.unionType ||
                section.type == 'oneOf') &&
            section.children.isNotEmpty) {
          selectionLines.add('    __typename');
          for (final member in section.children) {
            final fields = fieldsForNamedType(member.type);
            if (fields.isEmpty) {
              selectionLines.add('    ... on ${member.type} { id }');
            } else {
              selectionLines.add('    ... on ${member.type} {');
              for (final field in fields) {
                selectionLines.add('      $field');
              }
              selectionLines.add('    }');
            }
          }
        } else if (section.type != 'null' &&
            section.type != Yaml2JsonSchemasParser.objectType) {
          // Essaie de développer les champs du modèle du domaine ou type partagé.
          final fields = fieldsForNamedType(section.type);
          for (final field in fields) {
            selectionLines.add('    $field');
          }
        }
      }
    }

    final buf = StringBuffer()
      ..writeln('# Endpoint: ${details.effectiveGraphQlEndpoint}');
    if (headers.isNotEmpty) {
      buf.writeln('# Headers: ${headers.join(', ')}');
    }
    final varPart = varDecls.isEmpty ? '' : '(${varDecls.join(', ')})';
    final argPart = argBindings.isEmpty ? '' : '(${argBindings.join(', ')})';
    buf.writeln('$opKind $opName$varPart {');
    if (selectionLines.isEmpty) {
      buf.writeln('  $fieldName$argPart');
    } else {
      buf.writeln('  $fieldName$argPart {');
      for (final line in selectionLines) {
        buf.writeln(line);
      }
      buf.writeln('  }');
    }
    buf.writeln('}');
    return buf.toString();
  }

  static void _writeSelectionNode(
    JsonNode node,
    List<String> lines, {
    required String indent,
  }) {
    if (node.type == Yaml2JsonSchemasParser.whenType) return;
    if (node.children.isEmpty) {
      lines.add('$indent${node.name}');
      return;
    }
    lines.add('$indent${node.name} {');
    for (final child in node.children) {
      _writeSelectionNode(child, lines, indent: '$indent  ');
    }
    lines.add('$indent}');
  }

  static List<String> _contractFieldsForType(
    String typeName,
    FunctionalDomain? domain,
  ) {
    final contracts = domain?.contracts;
    if (contracts == null) return const <String>[];
    for (final group in contracts.groups) {
      for (final entry in group.children) {
        if (DomainContracts.technicalNameOf(entry) == typeName ||
            entry.name == typeName) {
          final effectiveAttrs = contracts.effectiveAttributesOf(entry);
          return [for (final attr in effectiveAttrs) attr.name];
        }
      }
    }
    return const <String>[];
  }

  static void _writeDocString(
    StringBuffer out,
    String text, {
    String indent = '',
  }) {
    final cleaned = text.trim().replaceAll('"""', r'\"""');
    if (cleaned.isEmpty) return;
    if (!cleaned.contains('\n')) {
      out.writeln('$indent"""$cleaned"""');
      return;
    }
    out.writeln('$indent"""');
    for (final line in cleaned.split('\n')) {
      out.writeln('$indent$line');
    }
    out.writeln('$indent"""');
  }

  static String _sanitizeFieldName(String raw) {
    final cleaned = raw.trim().replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
    if (cleaned.isEmpty) return 'operation';
    if (RegExp(r'^[0-9]').hasMatch(cleaned)) return '_$cleaned';
    return cleaned;
  }

  static String _pascalCase(String raw) {
    final parts = raw
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), ' ')
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty);
    if (parts.isEmpty) return 'Type';
    final buf = StringBuffer();
    for (final part in parts) {
      buf
        ..write(part[0].toUpperCase())
        ..write(part.length > 1 ? part.substring(1) : '');
    }
    final result = buf.toString();
    return RegExp(r'^[0-9]').hasMatch(result) ? 'T$result' : result;
  }

  static String _graphqlLiteral(Object? value) {
    if (value == null) return 'null';
    if (value is bool || value is num) return '$value';
    if (value is List) {
      return '[${value.map(_graphqlLiteral).join(', ')}]';
    }
    final escaped = '$value'.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    return '"$escaped"';
  }
}

class _SdlCollector {
  _SdlCollector({
    required this.domain,
    required this.valueObjects,
  });

  final FunctionalDomain? domain;
  final List<ValueObjectSpec> valueObjects;

  final Map<String, String> scalars = <String, String>{};
  final Map<String, String> enums = <String, String>{};
  final Map<String, String> interfaces = <String, String>{};
  final Map<String, String> unions = <String, String>{};
  final Map<String, String> inputs = <String, String>{};
  final Map<String, String> types = <String, String>{};
  final Set<String> _declaredInputs = <String>{};
  final Set<String> _declaredOutputs = <String>{};
  final Set<String> _referencedInputModels = <String>{};
  final Set<String> _referencedOutputModels = <String>{};

  void registerSharedTypes(
    List<JsonNode> nodes, {
    Map<String, EndpointPropertyMeta> metaByPath =
        const <String, EndpointPropertyMeta>{},
  }) {
    if (nodes.isEmpty) return;
    for (final node in nodes) {
      final kind = (node.properties['kind'] as String?) ?? 'type';
      if (kind == 'input') {
        _declaredInputs.add(node.name);
      } else {
        _declaredOutputs.add(node.name);
      }
    }
    for (final node in nodes) {
      final kind = (node.properties['kind'] as String?) ?? 'type';
      final rawImpls = node.properties['implements'];
      final implementsList = rawImpls is List
          ? [for (final item in rawImpls) '$item']
          : const <String>[];
      defineObjectType(
        typeName: node.name,
        fields: node.children,
        isInput: kind == 'input',
        isInterface: kind == 'interface',
        implementsList: implementsList,
        metaByPath: metaByPath,
        description: metaByPath[node.path]?.description,
      );
    }
  }

  String resolveType(
    JsonNode node, {
    required String hintPrefix,
    required bool isInput,
    required Map<String, EndpointPropertyMeta> metaByPath,
  }) {
    final isArray = node.properties['array'] == true;
    final isRequired = node.properties['required'] == true;
    final isNullable = node.properties['nullable'] == true;

    String baseType;
    if (node.type == Yaml2JsonSchemasParser.objectType) {
      final typeName = isInput && !hintPrefix.endsWith('Input')
          ? '${hintPrefix}Input'
          : hintPrefix;
      defineObjectType(
        typeName: typeName,
        fields: node.children,
        isInput: isInput,
        metaByPath: metaByPath,
        description: metaByPath[node.path]?.description,
      );
      baseType = typeName;
    } else if (node.type == Yaml2JsonSchemasParser.enumType ||
        (node.properties['enum'] is List &&
            (node.properties['enum'] as List).isNotEmpty)) {
      final enumName = EndpointGraphQlExporter._pascalCase(hintPrefix);
      final rawValues = (node.properties['enum'] as List?) ?? const [];
      _defineEnum(enumName, rawValues);
      baseType = enumName;
    } else if (node.type == Yaml2JsonSchemasParser.unionType ||
        Yaml2JsonSchemasParser.compositions.contains(node.type)) {
      final unionName = _tryDefineUnion(
        node,
        hintPrefix: hintPrefix,
        isInput: isInput,
      );
      if (unionName != null) {
        baseType = unionName;
      } else {
        scalars.putIfAbsent('JSON', () => 'Structure JSON libre.');
        baseType = 'JSON';
      }
    } else {
      baseType = _mapScalarOrRef(node.type, isInput: isInput);
    }

    if (isArray) {
      final inner = isNullable ? baseType : '$baseType!';
      return isRequired && !isNullable ? '[$inner]!' : '[$inner]';
    }
    return isRequired && !isNullable ? '$baseType!' : baseType;
  }

  String? _tryDefineUnion(
    JsonNode node, {
    required String hintPrefix,
    required bool isInput,
  }) {
    // GraphQL n'autorise pas les unions en position input.
    if (isInput) return null;
    if (node.type != Yaml2JsonSchemasParser.unionType && node.type != 'oneOf') {
      return null;
    }
    if (node.children.isEmpty) return null;

    final members = <String>[];
    final seen = <String>{};
    for (final child in node.children) {
      if (child.properties['array'] == true) return null;
      final t = child.type;
      final lower = t.toLowerCase();
      if (_isPrimitive(lower) ||
          t == Yaml2JsonSchemasParser.objectType ||
          t == Yaml2JsonSchemasParser.enumType ||
          t == Yaml2JsonSchemasParser.unionType ||
          t == Yaml2JsonSchemasParser.whenType ||
          Yaml2JsonSchemasParser.compositions.contains(t) ||
          valueObjects.any((vo) => vo.technicalName == t)) {
        return null;
      }
      if (seen.add(t)) {
        members.add(t);
      }
    }
    if (members.isEmpty) return null;

    final unionName = EndpointGraphQlExporter._pascalCase(hintPrefix);
    unions.putIfAbsent(
      unionName,
      () => 'union $unionName = ${members.join(' | ')}',
    );
    for (final member in members) {
      if (!_declaredOutputs.contains(member)) {
        _referencedOutputModels.add(member);
      }
    }
    return unionName;
  }

  void defineObjectType({
    required String typeName,
    required List<JsonNode> fields,
    required bool isInput,
    bool isInterface = false,
    List<String> implementsList = const <String>[],
    required Map<String, EndpointPropertyMeta> metaByPath,
    String? description,
  }) {
    final targetMap = isInterface ? interfaces : (isInput ? inputs : types);
    if (targetMap.containsKey(typeName)) return;

    final buf = StringBuffer();
    if (description != null && description.trim().isNotEmpty) {
      EndpointGraphQlExporter._writeDocString(buf, description);
    }
    final keyword = isInterface ? 'interface' : (isInput ? 'input' : 'type');
    final implClause = (!isInput && implementsList.isNotEmpty)
        ? ' implements ${implementsList.join(' & ')}'
        : '';
    buf.writeln('$keyword $typeName$implClause {');
    var emittedCount = 0;
    for (final child in fields) {
      if (child.type == Yaml2JsonSchemasParser.whenType) continue;
      final meta = metaByPath[child.path];
      if (meta != null && meta.description.trim().isNotEmpty) {
        EndpointGraphQlExporter._writeDocString(
          buf,
          meta.description,
          indent: '  ',
        );
      }
      final childType = resolveType(
        child,
        hintPrefix: '$typeName${EndpointGraphQlExporter._pascalCase(child.name)}',
        isInput: isInput,
        metaByPath: metaByPath,
      );
      final defaultPart = isInput && child.properties.containsKey('default')
          ? ' = ${EndpointGraphQlExporter._graphqlLiteral(child.properties['default'])}'
          : '';
      final deprecatedDir = (meta?.deprecated ?? false) ? ' @deprecated' : '';
      buf.writeln('  ${child.name}: $childType$defaultPart$deprecatedDir');
      emittedCount++;
    }
    if (emittedCount == 0) {
      buf.writeln('  _empty: Boolean');
    }
    buf.write('}');
    targetMap[typeName] = buf.toString();
  }

  void materializeReferencedDomainModels() {
    final contracts = domain?.contracts;
    final voByName = <String, ValueObjectSpec>{
      for (final vo in valueObjects) vo.technicalName: vo,
    };

    void materialize(String refName, {required bool isInput}) {
      if (isInput && _declaredInputs.contains(refName)) return;
      if (!isInput &&
          (_declaredOutputs.contains(refName) ||
              interfaces.containsKey(refName) ||
              unions.containsKey(refName))) {
        return;
      }

      final vo = voByName[refName];
      if (vo != null) {
        scalars.putIfAbsent(
          vo.technicalName,
          () => vo.description.trim().isNotEmpty
              ? vo.description.trim()
              : 'Value Object (${vo.primitiveType.dslKeyword}).',
        );
        return;
      }

      final targetName = isInput && !refName.endsWith('Input')
          ? '${refName}Input'
          : refName;
      final targetMap = isInput ? inputs : types;
      if (targetMap.containsKey(targetName)) return;

      JsonNode? matchedEntry;
      if (contracts != null) {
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
      }

      final buf = StringBuffer();
      final keyword = isInput ? 'input' : 'type';
      if (matchedEntry != null && contracts != null) {
        final obj = contracts.objectFor(matchedEntry);
        final effectiveAttrs = contracts.effectiveAttributesOf(matchedEntry);
        if (obj.description.trim().isNotEmpty) {
          EndpointGraphQlExporter._writeDocString(buf, obj.description);
        }
        buf.writeln('$keyword $targetName {');
        if (effectiveAttrs.isEmpty) {
          buf.writeln('  _empty: Boolean');
        } else {
          for (final attr in effectiveAttrs) {
            if (attr.description.trim().isNotEmpty) {
              EndpointGraphQlExporter._writeDocString(
                buf,
                attr.description,
                indent: '  ',
              );
            }
            final scalar = _mapPrimitiveKeyword(attr.type.dslKeyword);
            final nonNull = attr.required ? '!' : '';
            buf.writeln('  ${attr.name}: $scalar$nonNull');
          }
        }
        buf.write('}');
      } else {
        buf
          ..writeln('$keyword $targetName {')
          ..writeln('  id: ID')
          ..write('}');
      }
      targetMap[targetName] = buf.toString();
    }

    for (final name in _referencedInputModels.toList()) {
      materialize(name, isInput: true);
    }
    for (final name in _referencedOutputModels.toList()) {
      materialize(name, isInput: false);
    }
  }

  void _defineEnum(String enumName, List<Object?> values) {
    if (enums.containsKey(enumName)) return;
    final buf = StringBuffer()..writeln('enum $enumName {');
    if (values.isEmpty) {
      buf.writeln('  UNKNOWN');
    } else {
      for (final raw in values) {
        final token = '$raw'
            .trim()
            .replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_')
            .toUpperCase();
        buf.writeln('  ${token.isEmpty ? 'UNKNOWN' : token}');
      }
    }
    buf.write('}');
    enums[enumName] = buf.toString();
  }

  String _mapScalarOrRef(String rawType, {required bool isInput}) {
    final lower = rawType.toLowerCase();
    if (_isPrimitive(lower)) {
      return _mapPrimitiveKeyword(lower);
    }
    final isVo = valueObjects.any((vo) => vo.technicalName == rawType);
    if (isVo) {
      if (isInput) {
        _referencedInputModels.add(rawType);
      } else {
        _referencedOutputModels.add(rawType);
      }
      return rawType;
    }
    if (isInput) {
      if (_declaredInputs.contains(rawType)) {
        return rawType;
      }
      _referencedInputModels.add(rawType);
      return rawType.endsWith('Input') ? rawType : '${rawType}Input';
    }
    if (!_declaredOutputs.contains(rawType)) {
      _referencedOutputModels.add(rawType);
    }
    return rawType;
  }

  bool _isPrimitive(String lower) => const <String>{
    'string',
    'email',
    'url',
    'uri',
    'int',
    'integer',
    'number',
    'float',
    'double',
    'decimal',
    'bool',
    'boolean',
    'id',
    'uuid',
    'date',
    'datetime',
    'time',
    'json',
    'any',
    'null',
  }.contains(lower);

  String _mapPrimitiveKeyword(String dslKeyword) {
    switch (dslKeyword.toLowerCase()) {
      case 'id':
        return 'ID';
      case 'int':
      case 'integer':
        return 'Int';
      case 'number':
      case 'float':
      case 'double':
        return 'Float';
      case 'decimal':
        scalars.putIfAbsent('Decimal', () => 'Nombre décimal de précision arbitraire.');
        return 'Decimal';
      case 'bool':
      case 'boolean':
        return 'Boolean';
      case 'uuid':
        scalars.putIfAbsent('UUID', () => 'Identifiant UUID RFC 4122.');
        return 'UUID';
      case 'date':
        scalars.putIfAbsent('Date', () => 'Date ISO-8601 (YYYY-MM-DD).');
        return 'Date';
      case 'datetime':
        scalars.putIfAbsent('DateTime', () => 'Horodatage ISO-8601 UTC.');
        return 'DateTime';
      case 'time':
        scalars.putIfAbsent('Time', () => 'Heure ISO-8601 (HH:mm:ss).');
        return 'Time';
      case 'json':
      case 'any':
        scalars.putIfAbsent('JSON', () => 'Structure JSON libre.');
        return 'JSON';
      default:
        return 'String';
    }
  }
}
