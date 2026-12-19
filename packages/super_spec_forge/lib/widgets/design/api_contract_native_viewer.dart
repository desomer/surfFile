/// Visualisateur natif Flutter pour les contrats **OpenAPI 3.x**,
/// **AsyncAPI 3.x** et **Event Schema YAML** ([ApiContractNativeViewer]).
///
/// Parse le document YAML en mémoire (via `package:yaml`) et propose un rendu
/// interactif riche sans WebView :
/// - **OpenAPI 3.x** : en-tête Info/Serveurs/Sécurité, recherche & filtres par
///   méthode HTTP, opérations dépliables par Tag (Paramètres, Request Body,
///   Responses avec codes colorés) et arbre de schémas avec résolution `$ref` ;
/// - **AsyncAPI 3.x** : en-tête Info/Brokers, recherche & filtres `SEND` /
///   `RECEIVE`, opérations et canaux dépliables (paramètres, messages, headers,
///   payload, reply/DLQ) et composants Messages / Schemas ;
/// - **Event Schema** : métadonnées de l'événement (canal, domaine, trigger) et
///   arbre de schéma du payload.
library;

import 'package:material_ui/material_ui.dart';
import 'package:yaml/yaml.dart';

import 'domain_inbound_endpoints_editor.dart'
    show HttpMethodBadge, httpMethodColor, httpStatusCodeColor;

/// Visualisateur natif interactif d'un document YAML OpenAPI, AsyncAPI ou Event.
class ApiContractNativeViewer extends StatefulWidget {
  /// Crée le visualisateur natif pour [yamlSource].
  const ApiContractNativeViewer({
    required this.yamlSource,
    this.fileLabel = '',
    super.key,
  });

  /// Source YAML du contrat OpenAPI 3.x, AsyncAPI 3.x ou Event Schema.
  final String yamlSource;

  /// Libellé optionnel du fichier affiché (ex. `specs/contracts/rest/openapi-order.yaml`).
  final String fileLabel;

  @override
  State<ApiContractNativeViewer> createState() =>
      _ApiContractNativeViewerState();
}

class _ApiContractNativeViewerState extends State<ApiContractNativeViewer> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _methodFilter = 'ALL';
  final Set<String> _expandedKeys = <String>{};
  bool _initializedExpansion = false;
  String? _lastSource;

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
  }

  @override
  void dispose() {
    _searchCtrl
      ..removeListener(_onSearchChanged)
      ..dispose();
    super.dispose();
  }

  void _onSearchChanged() {
    if (mounted) setState(() {});
  }

  void _toggleKey(String key) {
    setState(() {
      if (!_expandedKeys.remove(key)) {
        _expandedKeys.add(key);
      }
    });
  }

  Map<String, Object?>? _parseYamlDoc() {
    try {
      final parsed = loadYaml(widget.yamlSource);
      final normalized = _normalizeYamlValue(parsed);
      if (normalized is Map<String, Object?>) {
        return normalized;
      }
      return null;
    } on Object {
      return null;
    }
  }

  static Object? _normalizeYamlValue(Object? value) {
    if (value is YamlMap) {
      return <String, Object?>{
        for (final entry in value.entries)
          '${entry.key}': _normalizeYamlValue(entry.value),
      };
    }
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          '${entry.key}': _normalizeYamlValue(entry.value),
      };
    }
    if (value is YamlList) {
      return <Object?>[for (final item in value) _normalizeYamlValue(item)];
    }
    if (value is List) {
      return <Object?>[for (final item in value) _normalizeYamlValue(item)];
    }
    return value;
  }

  static Map<String, Object?> _asMap(Object? raw) =>
      raw is Map<String, Object?> ? raw : const <String, Object?>{};

  static List<Object?> _asList(Object? raw) =>
      raw is List<Object?> ? raw : const <Object?>[];

  static String _asString(Object? raw, [String fallback = '']) =>
      raw == null ? fallback : '$raw'.trim();

  static Map<String, Object?> _resolveRef(
    Map<String, Object?> rootDoc,
    Map<String, Object?> node, {
    int maxDepth = 6,
  }) {
    var current = node;
    for (var depth = 0; depth < maxDepth; depth++) {
      final ref = current[r'$ref'];
      if (ref is! String || !ref.startsWith('#/')) return current;
      final segments = ref.substring(2).split('/');
      Object? cursor = rootDoc;
      for (final rawSeg in segments) {
        final seg = rawSeg.replaceAll('~1', '/').replaceAll('~0', '~');
        if (cursor is Map<String, Object?> && cursor.containsKey(seg)) {
          cursor = cursor[seg];
        } else {
          return current;
        }
      }
      if (cursor is Map<String, Object?>) {
        current = cursor;
      } else {
        return current;
      }
    }
    return current;
  }

  @override
  Widget build(BuildContext context) {
    if (_lastSource != widget.yamlSource) {
      _lastSource = widget.yamlSource;
      _expandedKeys.clear();
      _initializedExpansion = false;
      _methodFilter = 'ALL';
    }

    if (_looksLikeGraphQlSdl(widget.yamlSource, widget.fileLabel)) {
      return _buildGraphQlSdlView(context, widget.yamlSource);
    }

    final doc = _parseYamlDoc();
    if (doc == null) {
      return _buildParseFallback(context);
    }
    if (doc.containsKey('openapi')) {
      return _buildOpenApiView(context, doc);
    }
    if (doc.containsKey('asyncapi')) {
      return _buildAsyncApiView(context, doc);
    }
    if (doc.containsKey('event')) {
      return _buildEventSchemaView(context, doc);
    }
    return _buildParseFallback(context);
  }

  static bool _looksLikeGraphQlSdl(String source, String fileLabel) {
    if (fileLabel.toLowerCase().endsWith('.graphql') ||
        fileLabel.toLowerCase().endsWith('.gql')) {
      return true;
    }
    return RegExp(
      r'^\s*(?:type\s+(?:Query|Mutation|Subscription)\s*\{|input\s+\w+\s*\{|interface\s+\w+\s*(?:implements\s+[^{]+)?\{|union\s+\w+\s*=|scalar\s+\w+)',
      multiLine: true,
    ).hasMatch(source);
  }

  Widget _buildGraphQlSdlView(BuildContext context, String sdl) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    String headerTitle = 'GraphQL Schema';
    String endpointUrl = '';
    for (final rawLine in sdl.split('\n')) {
      final line = rawLine.trim();
      if (line.startsWith('# GraphQL SDL —')) {
        headerTitle = line.substring('# GraphQL SDL —'.length).trim();
      } else if (line.startsWith('# Endpoint:')) {
        endpointUrl = line.substring('# Endpoint:'.length).trim();
      } else if (line.isNotEmpty && !line.startsWith('#')) {
        break;
      }
    }

    final operations = <({String kind, String name, String signature, String doc})>[];
    final declarations = <({String kind, String name, String header, String body})>[];

    final blockPattern = RegExp(
      r'^(type|input|enum|interface)\s+([A-Za-z_]\w*)(\s+implements\s+[^{]+?)?\s*\{([\s\S]*?)^\}',
      multiLine: true,
    );
    for (final match in blockPattern.allMatches(sdl)) {
      final kind = match[1]!;
      final name = match[2]!;
      final implClause = (match[3] ?? '').trimRight();
      final body = (match[4] ?? '').trim();
      if (kind == 'type' &&
          (name == 'Query' || name == 'Mutation' || name == 'Subscription')) {
        final opKind = name.toUpperCase();
        String pendingDoc = '';
        var inTripleQuote = false;
        final docBuf = StringBuffer();
        for (final rawLine in body.split('\n')) {
          final line = rawLine.trim();
          if (line.isEmpty || line.startsWith('#')) continue;
          if (inTripleQuote) {
            if (line.endsWith('"""')) {
              final piece = line.substring(0, line.length - 3).trim();
              if (piece.isNotEmpty) docBuf.writeln(piece);
              pendingDoc = docBuf.toString().trim();
              docBuf.clear();
              inTripleQuote = false;
            } else {
              docBuf.writeln(line);
            }
            continue;
          }
          if (line.startsWith('"""')) {
            if (line.length >= 6 && line.endsWith('"""')) {
              pendingDoc = line.substring(3, line.length - 3).trim();
            } else {
              inTripleQuote = true;
              final piece = line.substring(3).trim();
              if (piece.isNotEmpty) docBuf.writeln(piece);
            }
            continue;
          }
          final fieldMatch = RegExp(r'^([A-Za-z_]\w*)(.*)$').firstMatch(line);
          if (fieldMatch != null) {
            operations.add((
              kind: opKind,
              name: fieldMatch[1]!,
              signature: line,
              doc: pendingDoc,
            ));
            pendingDoc = '';
          }
        }
      } else {
        declarations.add((
          kind: kind,
          name: name,
          header: '$kind $name$implClause',
          body: body,
        ));
      }
    }

    final unionPattern = RegExp(
      r'^union\s+([A-Za-z_]\w*)\s*=\s*(.+)$',
      multiLine: true,
    );
    final unions = [
      for (final m in unionPattern.allMatches(sdl))
        (name: m[1]!, members: m[2]!.trim()),
    ];

    final scalarPattern = RegExp(r'^scalar\s+([A-Za-z_]\w*)\s*$', multiLine: true);
    final scalars = [
      for (final m in scalarPattern.allMatches(sdl)) m[1]!,
    ];

    final query = _searchCtrl.text.trim().toLowerCase();
    final filteredOps = operations.where((op) {
      if (_methodFilter != 'ALL' && op.kind != _methodFilter) return false;
      if (query.isEmpty) return true;
      return op.name.toLowerCase().contains(query) ||
          op.signature.toLowerCase().contains(query) ||
          op.doc.toLowerCase().contains(query);
    }).toList(growable: false);

    return ListView(
      key: const ValueKey('api-contract-graphql-viewer'),
      padding: const EdgeInsets.all(14),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const HttpMethodBadge(method: 'QUERY', compact: false),
                  Text(
                    headerTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${operations.length} opération(s) · ${declarations.length} type(s)',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (endpointUrl.isNotEmpty)
                SelectableText(
                  endpointUrl,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    color: const Color(0xFFE10098),
                  ),
                ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 240,
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Filtrer opérations GraphQL…',
                        prefixIcon: Icon(Icons.search, size: 16),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  for (final filter in const ['ALL', 'QUERY', 'MUTATION', 'SUBSCRIPTION'])
                    ChoiceChip(
                      label: Text(filter == 'ALL' ? 'Toutes' : filter),
                      selected: _methodFilter == filter,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() => _methodFilter = filter),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final op in filteredOps)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: httpMethodColor(op.kind).withValues(alpha: 0.35),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Row(
                    spacing: 8,
                    children: [
                      HttpMethodBadge(method: op.kind),
                      Expanded(
                        child: SelectableText(
                          op.signature,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (op.doc.isNotEmpty)
                    Text(
                      op.doc,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        if (declarations.isNotEmpty || unions.isNotEmpty || scalars.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(
            'Types, Interfaces, Unions, Inputs, Enums & Scalars',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          if (scalars.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in scalars)
                    Chip(
                      label: Text(
                        'scalar $s',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ),
          for (final u in unions)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: SelectableText(
                  'union ${u.name} = ${u.members}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    height: 1.4,
                  ),
                ),
              ),
            ),
          for (final decl in declarations)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: SelectableText(
                  '${decl.header} {\n${decl.body}\n}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                    height: 1.4,
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildParseFallback(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: const ValueKey('api-contract-fallback-viewer'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: SingleChildScrollView(
        child: SelectableText(
          widget.yamlSource,
          style: theme.textTheme.bodySmall?.copyWith(
            fontFamily: 'monospace',
            height: 1.45,
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // 1. OPENAPI 3.x NATIVE VIEWER (SWAGGER UI STYLE)
  // ===========================================================================
  Widget _buildOpenApiView(BuildContext context, Map<String, Object?> doc) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final version = _asString(doc['openapi'], '3.0.3');
    final info = _asMap(doc['info']);
    final title = _asString(info['title'], 'OpenAPI Specification');
    final apiVersion = _asString(info['version'], '1.0.0');
    final description = _asString(info['description']);
    final servers = _asList(doc['servers']).map(_asMap).toList(growable: false);
    final components = _asMap(doc['components']);
    final schemas = _asMap(components['schemas']);
    final securitySchemes = _asMap(components['securitySchemes']);
    final paths = _asMap(doc['paths']);

    final allOps = <_OpenApiOperation>[];
    const httpOrder = <String>[
      'get',
      'post',
      'put',
      'patch',
      'delete',
      'head',
      'options',
    ];
    for (final pathEntry in paths.entries) {
      final pathUrl = pathEntry.key;
      final methodsMap = _asMap(pathEntry.value);
      final orderedMethods = <String>[
        for (final m in httpOrder)
          if (methodsMap.containsKey(m)) m,
        for (final k in methodsMap.keys)
          if (!httpOrder.contains(k.toLowerCase()) &&
              k != 'parameters' &&
              k != 'summary' &&
              k != 'description')
            k,
      ];
      for (final method in orderedMethods) {
        final opMap = _asMap(methodsMap[method]);
        final tags = _asList(opMap['tags'])
            .map((t) => _asString(t))
            .where((t) => t.isNotEmpty)
            .toList(growable: false);
        allOps.add(
          _OpenApiOperation(
            id: 'op:${method.toUpperCase()}:$pathUrl',
            method: method.toUpperCase(),
            path: pathUrl,
            tag: tags.isNotEmpty ? tags.first : 'default',
            summary: _asString(opMap['summary']),
            description: _asString(opMap['description']),
            operationId: _asString(opMap['operationId']),
            deprecated: opMap['deprecated'] == true,
            hasSecurity: _asList(opMap['security']).isNotEmpty,
            parameters: _asList(opMap['parameters'])
                .map((p) => _resolveRef(doc, _asMap(p)))
                .toList(growable: false),
            requestBody: opMap['requestBody'] is Map
                ? _resolveRef(doc, _asMap(opMap['requestBody']))
                : null,
            responses: _asMap(opMap['responses']),
          ),
        );
      }
    }

    if (!_initializedExpansion) {
      _initializedExpansion = true;
      if (allOps.length <= 3) {
        for (final op in allOps) {
          _expandedKeys.add(op.id);
        }
      } else if (allOps.isNotEmpty) {
        _expandedKeys.add(allOps.first.id);
      }
    }

    final query = _searchCtrl.text.trim().toLowerCase();
    final filteredOps = allOps.where((op) {
      if (_methodFilter != 'ALL' && op.method != _methodFilter) return false;
      if (query.isEmpty) return true;
      return op.path.toLowerCase().contains(query) ||
          op.summary.toLowerCase().contains(query) ||
          op.operationId.toLowerCase().contains(query) ||
          op.tag.toLowerCase().contains(query) ||
          op.method.toLowerCase().contains(query);
    }).toList(growable: false);

    final availableMethods = <String>{for (final op in allOps) op.method};
    final groupedByTag = <String, List<_OpenApiOperation>>{};
    for (final op in filteredOps) {
      groupedByTag.putIfAbsent(op.tag, () => <_OpenApiOperation>[]).add(op);
    }

    return SingleChildScrollView(
      key: const ValueKey('api-contract-openapi-viewer'),
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _buildHeaderBanner(
            theme,
            colors,
            specBadge: 'OpenAPI $version',
            specBadgeColor: const Color(0xFF2E7D32),
            title: title,
            apiVersion: apiVersion,
            description: description,
            extraBadges: [
              _InfoPill(
                icon: Icons.route_rounded,
                label: '${allOps.length} endpoint(s)',
              ),
              if (schemas.isNotEmpty)
                _InfoPill(
                  icon: Icons.data_object_rounded,
                  label: '${schemas.length} schéma(s)',
                ),
              for (final sec in securitySchemes.entries)
                _InfoPill(
                  icon: Icons.lock_outline_rounded,
                  label:
                      '${sec.key} (${_asString(_asMap(sec.value)['scheme'], _asString(_asMap(sec.value)['type']))})',
                ),
            ],
            serversBlock: servers.isEmpty
                ? null
                : Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final s in servers)
                        _ServerChip(
                          url: _asString(s['url']),
                          description: _asString(s['description']),
                        ),
                    ],
                  ),
          ),
          _buildFilterToolbar(
            theme,
            colors,
            hint: 'Filtrer par route, tag, summary ou operationId…',
            filterValues: <String>['ALL', ...availableMethods],
            labelForFilter: (v) => v == 'ALL' ? 'Tous (${allOps.length})' : v,
            colorForFilter: (v) =>
                v == 'ALL' ? colors.primary : httpMethodColor(v),
            onExpandAll: () => setState(() {
              for (final op in filteredOps) {
                _expandedKeys.add(op.id);
              }
            }),
            onCollapseAll: () => setState(() {
              for (final op in filteredOps) {
                _expandedKeys.remove(op.id);
              }
            }),
          ),
          if (filteredOps.isEmpty)
            _buildEmptyBanner(
              theme,
              colors,
              allOps.isEmpty
                  ? 'Aucun endpoint REST n’est encore défini dans ce contrat OpenAPI.'
                  : 'Aucun endpoint ne correspond au filtre courant.',
            )
          else
            for (final entry in groupedByTag.entries)
              _buildTagGroup(
                context,
                theme,
                colors,
                tag: entry.key,
                count: entry.value.length,
                children: [
                  for (final op in entry.value)
                    _buildOpenApiOperationCard(context, doc, op),
                ],
              ),
          if (schemas.isNotEmpty)
            _buildComponentsSchemasSection(context, doc, schemas),
        ],
      ),
    );
  }

  Widget _buildOpenApiOperationCard(
    BuildContext context,
    Map<String, Object?> rootDoc,
    _OpenApiOperation op,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = httpMethodColor(op.method);
    final isExpanded = _expandedKeys.contains(op.id);

    return Container(
      key: ValueKey('openapi-op-${op.method}-${op.path}'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isExpanded
              ? accent.withValues(alpha: 0.55)
              : colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: accent.withValues(alpha: isExpanded ? 0.11 : 0.06),
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(9),
              bottom: Radius.circular(isExpanded ? 0 : 9),
            ),
            child: InkWell(
              borderRadius: BorderRadius.vertical(
                top: const Radius.circular(9),
                bottom: Radius.circular(isExpanded ? 0 : 9),
              ),
              onTap: () => _toggleKey(op.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    HttpMethodBadge(method: op.method, compact: false),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            op.path,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                              decoration: op.deprecated
                                  ? TextDecoration.lineThrough
                                  : null,
                            ),
                          ),
                          if (op.summary.isNotEmpty)
                            Text(
                              op.summary,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (op.operationId.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            op.operationId,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    if (op.deprecated)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: colors.errorContainer,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            'DEPRECATED',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: colors.onErrorContainer,
                            ),
                          ),
                        ),
                      ),
                    if (op.hasSecurity)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.lock_outline_rounded,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    Icon(
                      isExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 14,
                children: [
                  if (op.description.isNotEmpty)
                    Text(
                      op.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (op.parameters.isNotEmpty)
                    _buildParametersSection(theme, colors, rootDoc, op.parameters),
                  if (op.requestBody != null)
                    _buildRequestBodySection(
                      theme,
                      colors,
                      rootDoc,
                      op.requestBody!,
                    ),
                  _buildResponsesSection(theme, colors, rootDoc, op.responses),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildParametersSection(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc,
    List<Map<String, Object?>> params,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        _SubSectionHeader(
          title: 'Parameters (${params.length})',
          icon: Icons.tune_rounded,
        ),
        Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.7),
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              for (var i = 0; i < params.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.5),
                  ),
                _buildParameterRow(theme, colors, rootDoc, params[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildParameterRow(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc,
    Map<String, Object?> param,
  ) {
    final name = _asString(param['name']);
    final location = _asString(param['in'], 'query');
    final required = param['required'] == true;
    final desc = _asString(param['description']);
    final example = param['example'];
    final schema = _resolveRef(rootDoc, _asMap(param['schema']));
    final typeLabel = _schemaTypeBadge(rootDoc, schema);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 190,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      name,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (required)
                      Text(
                        '*',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  children: [
                    _MiniBadge(
                      label: location,
                      bg: colors.secondaryContainer,
                      fg: colors.onSecondaryContainer,
                    ),
                    _MiniBadge(
                      label: typeLabel,
                      bg: colors.surfaceContainerHighest,
                      fg: colors.onSurfaceVariant,
                      monospace: true,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  desc.isEmpty ? '—' : desc,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: desc.isEmpty
                        ? colors.onSurfaceVariant.withValues(alpha: 0.6)
                        : colors.onSurface,
                  ),
                ),
                if (example != null)
                  Text(
                    'Exemple : $example',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestBodySection(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc,
    Map<String, Object?> body,
  ) {
    final required = body['required'] == true;
    final desc = _asString(body['description']);
    final content = _asMap(body['content']);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Row(
          children: [
            const _SubSectionHeader(
              title: 'Request Body',
              icon: Icons.input_rounded,
            ),
            if (required) ...[
              const SizedBox(width: 8),
              _MiniBadge(
                label: 'required',
                bg: colors.errorContainer,
                fg: colors.onErrorContainer,
              ),
            ],
          ],
        ),
        if (desc.isNotEmpty)
          Text(
            desc,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        for (final media in content.entries)
          _buildMediaSchemaBox(
            theme,
            colors,
            rootDoc,
            mediaType: media.key,
            schema: _asMap(_asMap(media.value)['schema']),
          ),
      ],
    );
  }

  Widget _buildResponsesSection(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc,
    Map<String, Object?> responses,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        _SubSectionHeader(
          title: 'Responses (${responses.length})',
          icon: Icons.output_rounded,
        ),
        for (final entry in responses.entries)
          _buildResponseCard(
            theme,
            colors,
            rootDoc,
            code: entry.key,
            response: _resolveRef(rootDoc, _asMap(entry.value)),
          ),
      ],
    );
  }

  Widget _buildResponseCard(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc, {
    required String code,
    required Map<String, Object?> response,
  }) {
    final statusColor = httpStatusCodeColor(code);
    final desc = _asString(response['description']);
    final content = _asMap(response['content']);

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                ),
                child: Text(
                  code,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  desc.isEmpty ? 'Response' : desc,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
          for (final media in content.entries)
            _buildMediaSchemaBox(
              theme,
              colors,
              rootDoc,
              mediaType: media.key,
              schema: _asMap(_asMap(media.value)['schema']),
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 2. ASYNCAPI 3.x NATIVE VIEWER (ASYNCAPI STUDIO STYLE)
  // ===========================================================================
  Widget _buildAsyncApiView(BuildContext context, Map<String, Object?> doc) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final version = _asString(doc['asyncapi'], '3.0.0');
    final info = _asMap(doc['info']);
    final title = _asString(info['title'], 'AsyncAPI Specification');
    final apiVersion = _asString(info['version'], '1.0.0');
    final description = _asString(info['description']);
    final defaultContentType = _asString(
      doc['defaultContentType'],
      'application/json',
    );
    final servers = _asMap(doc['servers']);
    final channels = _asMap(doc['channels']);
    final operations = _asMap(doc['operations']);
    final components = _asMap(doc['components']);
    final compMessages = _asMap(components['messages']);
    final compSchemas = _asMap(components['schemas']);

    final allOps = <_AsyncApiOperation>[];
    for (final entry in operations.entries) {
      final opMap = _asMap(entry.value);
      final action = _asString(opMap['action'], 'receive').toUpperCase();
      final channelRef = _asMap(opMap['channel']);
      final resolvedChannel = _resolveRef(doc, channelRef);
      final address = _asString(resolvedChannel['address'], entry.key);
      final opMessages = <Map<String, Object?>>[
        for (final m in _asList(opMap['messages']))
          _resolveRef(doc, _asMap(m)),
      ];
      final tags = _asList(opMap['tags'])
          .map((t) => t is Map ? _asString(t['name']) : _asString(t))
          .where((t) => t.isNotEmpty)
          .toList(growable: false);
      allOps.add(
        _AsyncApiOperation(
          id: 'async-op:${entry.key}',
          name: entry.key,
          action: action,
          channelAddress: address,
          channelParameters: _asMap(resolvedChannel['parameters']),
          summary: _asString(opMap['summary']),
          description: _asString(opMap['description']),
          tags: tags,
          messages: opMessages,
          reply: opMap['reply'] is Map ? _asMap(opMap['reply']) : null,
        ),
      );
    }

    if (!_initializedExpansion) {
      _initializedExpansion = true;
      if (allOps.length <= 3) {
        for (final op in allOps) {
          _expandedKeys.add(op.id);
        }
      } else if (allOps.isNotEmpty) {
        _expandedKeys.add(allOps.first.id);
      }
    }

    final query = _searchCtrl.text.trim().toLowerCase();
    final filteredOps = allOps.where((op) {
      if (_methodFilter != 'ALL' && op.action != _methodFilter) return false;
      if (query.isEmpty) return true;
      return op.name.toLowerCase().contains(query) ||
          op.channelAddress.toLowerCase().contains(query) ||
          op.summary.toLowerCase().contains(query) ||
          op.action.toLowerCase().contains(query);
    }).toList(growable: false);

    final availableActions = <String>{for (final op in allOps) op.action};

    return SingleChildScrollView(
      key: const ValueKey('api-contract-asyncapi-viewer'),
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _buildHeaderBanner(
            theme,
            colors,
            specBadge: 'AsyncAPI $version',
            specBadgeColor: const Color(0xFF5E35B1),
            title: title,
            apiVersion: apiVersion,
            description: description,
            extraBadges: [
              _InfoPill(
                icon: Icons.swap_horiz_rounded,
                label: '${allOps.length} opération(s)',
              ),
              _InfoPill(
                icon: Icons.hub_outlined,
                label: '${channels.length} canal(aux)',
              ),
              _InfoPill(
                icon: Icons.mail_outline_rounded,
                label: '${compMessages.length} message(s)',
              ),
              _InfoPill(
                icon: Icons.code_rounded,
                label: defaultContentType,
              ),
            ],
            serversBlock: servers.isEmpty
                ? null
                : Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final s in servers.entries)
                        _ServerChip(
                          url:
                              '${_asString(_asMap(s.value)['protocol'], 'kafka')}://${_asString(_asMap(s.value)['host'])}',
                          description:
                              '${s.key}${_asString(_asMap(s.value)['description']).isNotEmpty ? ' · ${_asString(_asMap(s.value)['description'])}' : ''}',
                          badge: _asString(
                            _asMap(s.value)['protocol'],
                            'kafka',
                          ).toUpperCase(),
                        ),
                    ],
                  ),
          ),
          _buildFilterToolbar(
            theme,
            colors,
            hint: 'Filtrer par canal, opération ou message…',
            filterValues: <String>['ALL', ...availableActions],
            labelForFilter: (v) => v == 'ALL' ? 'Tous (${allOps.length})' : v,
            colorForFilter: (v) =>
                v == 'ALL' ? colors.primary : httpMethodColor(v),
            onExpandAll: () => setState(() {
              for (final op in filteredOps) {
                _expandedKeys.add(op.id);
              }
            }),
            onCollapseAll: () => setState(() {
              for (final op in filteredOps) {
                _expandedKeys.remove(op.id);
              }
            }),
          ),
          if (filteredOps.isEmpty)
            _buildEmptyBanner(
              theme,
              colors,
              allOps.isEmpty
                  ? 'Aucune opération AsyncAPI (SEND / RECEIVE) n’est encore définie sur ce périmètre.'
                  : 'Aucune opération AsyncAPI ne correspond au filtre courant.',
            )
          else
            _buildTagGroup(
              context,
              theme,
              colors,
              tag: 'Operations (${filteredOps.length})',
              count: filteredOps.length,
              children: [
                for (final op in filteredOps)
                  _buildAsyncOperationCard(context, doc, op),
              ],
            ),
          if (compMessages.isNotEmpty)
            _buildAsyncMessagesSection(context, doc, compMessages),
          if (compSchemas.isNotEmpty)
            _buildComponentsSchemasSection(context, doc, compSchemas),
        ],
      ),
    );
  }

  Widget _buildAsyncOperationCard(
    BuildContext context,
    Map<String, Object?> rootDoc,
    _AsyncApiOperation op,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = httpMethodColor(op.action);
    final isExpanded = _expandedKeys.contains(op.id);

    return Container(
      key: ValueKey('asyncapi-op-${op.name}'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isExpanded
              ? accent.withValues(alpha: 0.55)
              : colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            color: accent.withValues(alpha: isExpanded ? 0.11 : 0.06),
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(9),
              bottom: Radius.circular(isExpanded ? 0 : 9),
            ),
            child: InkWell(
              borderRadius: BorderRadius.vertical(
                top: const Radius.circular(9),
                bottom: Radius.circular(isExpanded ? 0 : 9),
              ),
              onTap: () => _toggleKey(op.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                child: Row(
                  children: [
                    HttpMethodBadge(method: op.action, compact: false),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            op.channelAddress,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          if (op.summary.isNotEmpty)
                            Text(
                              op.summary,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        op.name,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Icon(
                      isExpanded
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (isExpanded)
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (op.description.isNotEmpty)
                    Text(
                      op.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (op.channelParameters.isNotEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 6,
                      children: [
                        _SubSectionHeader(
                          title:
                              'Channel Parameters (${op.channelParameters.length})',
                          icon: Icons.tune_rounded,
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final p in op.channelParameters.entries)
                              _InfoPill(
                                icon: Icons.code_rounded,
                                label:
                                    '${p.key}${_asString(_asMap(p.value)['description']).isNotEmpty ? ' — ${_asString(_asMap(p.value)['description'])}' : ''}',
                              ),
                          ],
                        ),
                      ],
                    ),
                  for (final msg in op.messages)
                    _buildAsyncMessageCard(theme, colors, rootDoc, msg),
                  if (op.reply != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.tertiaryContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: colors.tertiary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        'Reply configuré : ${_asString(op.reply!['address'] ?? op.reply!['channel'])}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAsyncMessagesSection(
    BuildContext context,
    Map<String, Object?> rootDoc,
    Map<String, Object?> messages,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _buildTagGroup(
      context,
      theme,
      colors,
      tag: 'Components · Messages (${messages.length})',
      count: messages.length,
      children: [
        for (final entry in messages.entries)
          _buildAsyncMessageCard(
            theme,
            colors,
            rootDoc,
            _resolveRef(rootDoc, _asMap(entry.value)),
            fallbackName: entry.key,
          ),
      ],
    );
  }

  Widget _buildAsyncMessageCard(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc,
    Map<String, Object?> msg, {
    String fallbackName = 'Message',
  }) {
    final name = _asString(msg['name'], fallbackName);
    final title = _asString(msg['title']);
    final contentType = _asString(msg['contentType'], 'application/json');
    final corrLoc = _asString(_asMap(msg['correlationId'])['location']);
    final headers = _asMap(msg['headers']);
    final payload = _asMap(msg['payload']);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.mail_outline_rounded, size: 16, color: colors.primary),
              Text(
                name,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (title.isNotEmpty && title != name)
                Text(
                  title,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              _MiniBadge(
                label: contentType,
                bg: colors.secondaryContainer,
                fg: colors.onSecondaryContainer,
                monospace: true,
              ),
              if (corrLoc.isNotEmpty)
                _MiniBadge(
                  label: 'correlationId: $corrLoc',
                  bg: colors.surfaceContainerHighest,
                  fg: colors.onSurfaceVariant,
                  monospace: true,
                ),
            ],
          ),
          if (headers.isNotEmpty)
            _buildMediaSchemaBox(
              theme,
              colors,
              rootDoc,
              mediaType: 'Headers',
              schema: headers,
            ),
          if (payload.isNotEmpty)
            _buildMediaSchemaBox(
              theme,
              colors,
              rootDoc,
              mediaType: 'Payload',
              schema: payload,
            ),
        ],
      ),
    );
  }

  // ===========================================================================
  // 3. EVENT SCHEMA NATIVE VIEWER
  // ===========================================================================
  Widget _buildEventSchemaView(BuildContext context, Map<String, Object?> doc) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final eventName = _asString(doc['event'], 'DomainEvent');
    final version = _asString(doc['version'], '1.0.0');
    final domain = _asString(doc['domain']);
    final channel = _asString(doc['channel']);
    final trigger = _asString(doc['trigger']);
    final title = _asString(doc['title']);
    final description = _asString(doc['description']);
    final payload = _asMap(doc['payload']);

    return SingleChildScrollView(
      key: const ValueKey('api-contract-event-viewer'),
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _buildHeaderBanner(
            theme,
            colors,
            specBadge: 'Event Schema',
            specBadgeColor: const Color(0xFF00796B),
            title: eventName,
            apiVersion: version,
            description: description.isNotEmpty ? description : title,
            extraBadges: [
              if (domain.isNotEmpty)
                _InfoPill(icon: Icons.domain_rounded, label: domain),
              if (channel.isNotEmpty)
                _InfoPill(icon: Icons.hub_outlined, label: channel),
              if (trigger.isNotEmpty)
                _InfoPill(icon: Icons.bolt_rounded, label: 'Trigger: $trigger'),
            ],
          ),
          _buildMediaSchemaBox(
            theme,
            colors,
            doc,
            mediaType: 'Event Payload Schema',
            schema: payload,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // SHARED SCHEMA TREE & UI BUILDING BLOCKS
  // ===========================================================================
  Widget _buildComponentsSchemasSection(
    BuildContext context,
    Map<String, Object?> rootDoc,
    Map<String, Object?> schemas,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _buildTagGroup(
      context,
      theme,
      colors,
      tag: 'Schemas (${schemas.length})',
      count: schemas.length,
      children: [
        for (final entry in schemas.entries)
          _buildNamedSchemaCard(
            theme,
            colors,
            rootDoc,
            name: entry.key,
            schema: _asMap(entry.value),
          ),
      ],
    );
  }

  Widget _buildNamedSchemaCard(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc, {
    required String name,
    required Map<String, Object?> schema,
  }) {
    final key = 'schema:$name';
    final expanded = _expandedKeys.contains(key);
    final typeLabel = _schemaTypeBadge(rootDoc, schema);
    final desc = _asString(schema['description']);

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(9),
            onTap: () => _toggleKey(key),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.data_object_rounded,
                    size: 16,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      name,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  _MiniBadge(
                    label: typeLabel,
                    bg: colors.surfaceContainerHighest,
                    fg: colors.onSurfaceVariant,
                    monospace: true,
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  if (desc.isNotEmpty)
                    Text(
                      desc,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  _buildSchemaTree(theme, colors, rootDoc, schema, depth: 0),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMediaSchemaBox(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc, {
    required String mediaType,
    required Map<String, Object?> schema,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            children: [
              _MiniBadge(
                label: mediaType,
                bg: colors.primaryContainer.withValues(alpha: 0.7),
                fg: colors.onPrimaryContainer,
                monospace: true,
              ),
              const SizedBox(width: 8),
              _MiniBadge(
                label: _schemaTypeBadge(rootDoc, schema),
                bg: colors.surfaceContainerHighest,
                fg: colors.onSurfaceVariant,
                monospace: true,
              ),
            ],
          ),
          _buildSchemaTree(theme, colors, rootDoc, schema, depth: 0),
        ],
      ),
    );
  }

  Widget _buildSchemaTree(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc,
    Map<String, Object?> rawSchema, {
    required int depth,
  }) {
    if (depth > 5) {
      return Text(
        '…',
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      );
    }

    final refLabel = rawSchema[r'$ref'] is String
        ? (rawSchema[r'$ref'] as String).split('/').last
        : null;
    final schema = _resolveRef(rootDoc, rawSchema);
    final type = _asString(schema['type']);
    final properties = _asMap(schema['properties']);
    final requiredSet = <String>{
      for (final r in _asList(schema['required'])) _asString(r),
    };

    if (properties.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          if (refLabel != null)
            Padding(
              padding: EdgeInsets.only(left: depth * 14.0, bottom: 2),
              child: Text(
                '\$ref → $refLabel',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontFamily: 'monospace',
                  color: colors.primary,
                ),
              ),
            ),
          for (final prop in properties.entries)
            _buildPropertyNode(
              theme,
              colors,
              rootDoc,
              name: prop.key,
              schema: _asMap(prop.value),
              required: requiredSet.contains(prop.key),
              depth: depth,
            ),
        ],
      );
    }

    if (type == 'array' && schema['items'] is Map) {
      final itemSchema = _asMap(schema['items']);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Padding(
            padding: EdgeInsets.only(left: depth * 14.0),
            child: Text(
              'array<${_schemaTypeBadge(rootDoc, itemSchema)}>',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                color: colors.primary,
              ),
            ),
          ),
          _buildSchemaTree(
            theme,
            colors,
            rootDoc,
            itemSchema,
            depth: depth + 1,
          ),
        ],
      );
    }

    final summary = _schemaTypeBadge(rootDoc, schema);
    final enumValues = _asList(schema['enum']);
    final desc = _asString(schema['description']);
    return Padding(
      padding: EdgeInsets.only(left: depth * 14.0),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            summary.isEmpty ? 'object' : summary,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              color: colors.onSurfaceVariant,
            ),
          ),
          if (enumValues.isNotEmpty)
            Text(
              'enum: [${enumValues.join(', ')}]',
              style: theme.textTheme.labelSmall?.copyWith(
                fontFamily: 'monospace',
                color: colors.tertiary,
              ),
            ),
          if (desc.isNotEmpty)
            Text(
              desc,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPropertyNode(
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> rootDoc, {
    required String name,
    required Map<String, Object?> schema,
    required bool required,
    required int depth,
  }) {
    final resolved = _resolveRef(rootDoc, schema);
    final typeLabel = _schemaTypeBadge(rootDoc, schema);
    final desc = _asString(resolved['description'], _asString(schema['description']));
    final enumVals = _asList(resolved['enum']);
    final hasNested =
        _asMap(resolved['properties']).isNotEmpty ||
        (_asString(resolved['type']) == 'array' &&
            _asMap(_resolveRef(rootDoc, _asMap(resolved['items']))['properties'])
                .isNotEmpty);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.only(left: depth * 14.0, top: 2, bottom: 2),
          child: Wrap(
            spacing: 6,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                name,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (required)
                Text(
                  '*',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.error,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              _MiniBadge(
                label: typeLabel,
                bg: colors.surfaceContainerHighest,
                fg: colors.onSurfaceVariant,
                monospace: true,
              ),
              if (resolved['nullable'] == true)
                _MiniBadge(
                  label: 'nullable',
                  bg: colors.surfaceContainerHigh,
                  fg: colors.onSurfaceVariant,
                ),
              if (enumVals.isNotEmpty)
                Text(
                  '[${enumVals.join(' | ')}]',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    color: colors.tertiary,
                  ),
                ),
              if (desc.isNotEmpty)
                Text(
                  desc,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        if (hasNested)
          _buildSchemaTree(
            theme,
            colors,
            rootDoc,
            resolved,
            depth: depth + 1,
          ),
      ],
    );
  }

  String _schemaTypeBadge(
    Map<String, Object?> rootDoc,
    Map<String, Object?> schema,
  ) {
    final ref = schema[r'$ref'];
    if (ref is String && ref.contains('/')) {
      return ref.split('/').last;
    }
    final type = _asString(schema['type']);
    final format = _asString(schema['format']);
    if (type == 'array') {
      final item = _asMap(schema['items']);
      return '${_schemaTypeBadge(rootDoc, item)}[]';
    }
    if (type.isNotEmpty && format.isNotEmpty) return '$type($format)';
    if (type.isNotEmpty) return type;
    if (_asMap(schema['properties']).isNotEmpty) return 'object';
    return 'any';
  }

  Widget _buildHeaderBanner(
    ThemeData theme,
    ColorScheme colors, {
    required String specBadge,
    required Color specBadgeColor,
    required String title,
    required String apiVersion,
    required String description,
    required List<Widget> extraBadges,
    Widget? serversBlock,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: specBadgeColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: specBadgeColor.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  specBadge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: specBadgeColor,
                  ),
                ),
              ),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              _MiniBadge(
                label: 'v$apiVersion',
                bg: colors.secondaryContainer,
                fg: colors.onSecondaryContainer,
                monospace: true,
              ),
            ],
          ),
          if (description.isNotEmpty)
            Text(
              description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          if (extraBadges.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 6, children: extraBadges),
          ?serversBlock,
        ],
      ),
    );
  }

  Widget _buildFilterToolbar(
    ThemeData theme,
    ColorScheme colors, {
    required String hint,
    required List<String> filterValues,
    required String Function(String) labelForFilter,
    required Color Function(String) colorForFilter,
    required VoidCallback onExpandAll,
    required VoidCallback onCollapseAll,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 280,
          child: TextField(
            key: const ValueKey('api-contract-search-field'),
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: hint,
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        for (final val in filterValues)
          FilterChip(
            key: ValueKey('api-contract-filter-$val'),
            selected: _methodFilter == val,
            label: Text(
              labelForFilter(val),
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: _methodFilter == val ? colorForFilter(val) : null,
              ),
            ),
            onSelected: (_) => setState(() => _methodFilter = val),
          ),
        TextButton.icon(
          onPressed: onExpandAll,
          icon: const Icon(Icons.unfold_more_rounded, size: 16),
          label: const Text('Tout déplier'),
        ),
        TextButton.icon(
          onPressed: onCollapseAll,
          icon: const Icon(Icons.unfold_less_rounded, size: 16),
          label: const Text('Tout replier'),
        ),
      ],
    );
  }

  Widget _buildTagGroup(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors, {
    required String tag,
    required int count,
    required List<Widget> children,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            Text(
              tag,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            _MiniBadge(
              label: '$count',
              bg: colors.surfaceContainerHighest,
              fg: colors.onSurfaceVariant,
            ),
          ],
        ),
        ...children,
      ],
    );
  }

  Widget _buildEmptyBanner(ThemeData theme, ColorScheme colors, String text) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Text(
        text,
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontStyle: FontStyle.italic,
        ),
      ),
    );
  }
}

class _OpenApiOperation {
  const _OpenApiOperation({
    required this.id,
    required this.method,
    required this.path,
    required this.tag,
    required this.summary,
    required this.description,
    required this.operationId,
    required this.deprecated,
    required this.hasSecurity,
    required this.parameters,
    required this.requestBody,
    required this.responses,
  });

  final String id;
  final String method;
  final String path;
  final String tag;
  final String summary;
  final String description;
  final String operationId;
  final bool deprecated;
  final bool hasSecurity;
  final List<Map<String, Object?>> parameters;
  final Map<String, Object?>? requestBody;
  final Map<String, Object?> responses;
}

class _AsyncApiOperation {
  const _AsyncApiOperation({
    required this.id,
    required this.name,
    required this.action,
    required this.channelAddress,
    required this.channelParameters,
    required this.summary,
    required this.description,
    required this.tags,
    required this.messages,
    required this.reply,
  });

  final String id;
  final String name;
  final String action;
  final String channelAddress;
  final Map<String, Object?> channelParameters;
  final String summary;
  final String description;
  final List<String> tags;
  final List<Map<String, Object?>> messages;
  final Map<String, Object?>? reply;
}

class _SubSectionHeader extends StatelessWidget {
  const _SubSectionHeader({required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: colors.primary),
        const SizedBox(width: 6),
        Text(
          title,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colors.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _ServerChip extends StatelessWidget {
  const _ServerChip({
    required this.url,
    required this.description,
    this.badge,
  });

  final String url;
  final String description;
  final String? badge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(7),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Wrap(
        spacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Icon(Icons.dns_outlined, size: 14, color: colors.primary),
          if (badge != null && badge!.isNotEmpty)
            _MiniBadge(
              label: badge!,
              bg: colors.primaryContainer,
              fg: colors.onPrimaryContainer,
            ),
          SelectableText(
            url,
            style: theme.textTheme.labelSmall?.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
          if (description.isNotEmpty)
            Text(
              '($description)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.label,
    required this.bg,
    required this.fg,
    this.monospace = false,
  });

  final String label;
  final Color bg;
  final Color fg;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          fontFamily: monospace ? 'monospace' : null,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}
