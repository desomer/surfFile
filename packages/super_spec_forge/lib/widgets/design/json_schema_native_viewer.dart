/// Visualisateur natif Flutter pour les documents **JSON Schema Draft 2020-12**
/// au format YAML (ex. `specs/domains/<model>/schemas.yaml`)
/// ([JsonSchemaNativeViewer]).
///
/// Parse le document YAML en mémoire (via `package:yaml`) et propose un rendu
/// interactif structuré sans WebView :
/// - En-tête synthétique (dialecte `$schema`, titre, type racine, description,
///   compteurs de propriétés / champs requis, mode strict, agrégat racine,
///   règles transverses) ;
/// - Barre de recherche récursive et filtres rapides (`Tous`, `Requis`,
///   `Optionnels`, `Value Objects`, `Objets & Relations`), plus déplier/replier ;
/// - Arbre hiérarchique des propriétés avec badges de type colorés, format,
///   contraintes de validation (`minLength`/`maxLength`, `minimum`/`maximum`,
///   `pattern`, `enum`, `const`, `default`, `minItems`/`maxItems`,
///   `uniqueItems`), exemples, extensions métier (`x-value-object`,
///   `x-reference`, `x-searchable`, `x-database-index`, `x-unique`, etc.) et
///   résolution des `$ref` internes (`$defs` / `definitions`) ;
/// - Section dépliable des définitions (`$defs` / `definitions`) et aperçu
///   d'exemple JSON synthétisé copiable.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:yaml/yaml.dart';

/// Filtre rapide applicable aux propriétés racines d'un JSON Schema.
enum _SchemaPropertyFilter { all, requiredOnly, optionalOnly, valueObjects, complex }

/// Visualisateur natif interactif d'un document YAML JSON Schema Draft 2020-12.
class JsonSchemaNativeViewer extends StatefulWidget {
  /// Crée le visualisateur natif pour [yamlSource].
  const JsonSchemaNativeViewer({
    required this.yamlSource,
    this.fileLabel = '',
    super.key,
  });

  /// Source YAML (ou JSON) du document JSON Schema.
  final String yamlSource;

  /// Libellé optionnel du fichier affiché (ex. `specs/domains/direction/schemas.yaml`).
  final String fileLabel;

  @override
  State<JsonSchemaNativeViewer> createState() => _JsonSchemaNativeViewerState();
}

class _JsonSchemaNativeViewerState extends State<JsonSchemaNativeViewer> {
  static const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

  static const Set<String> _handledExtensions = <String>{
    'x-object-id',
    'x-technical-name',
    'x-aggregate-root',
    'x-alias-truncated',
    'x-value-object',
    'x-value-object-scope',
    'x-reference',
    'x-ref-technical-name',
    'x-ref-repository',
    'x-ref-object-id',
    'x-searchable',
    'x-database-index',
    'x-unique',
    'x-mask',
    'x-maskIncludeLiterals',
    'x-normalization',
    'x-cross-field-rules',
  };

  final TextEditingController _searchCtrl = TextEditingController();
  _SchemaPropertyFilter _filter = _SchemaPropertyFilter.all;
  final Set<String> _expandedKeys = <String>{};
  bool _initializedExpansion = false;
  bool _showJsonExample = false;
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
        current = <String, Object?>{
          ...cursor,
          for (final entry in current.entries)
            if (entry.key != r'$ref') entry.key: entry.value,
        };
      } else {
        return current;
      }
    }
    return current;
  }

  static String _dialectLabel(String schemaUri) {
    final lower = schemaUri.toLowerCase();
    if (lower.contains('2020-12')) return 'JSON Schema 2020-12';
    if (lower.contains('2019-09')) return 'JSON Schema 2019-09';
    if (lower.contains('draft-07')) return 'JSON Schema Draft-07';
    if (lower.contains('draft-06')) return 'JSON Schema Draft-06';
    if (lower.contains('draft-04')) return 'JSON Schema Draft-04';
    return 'JSON Schema';
  }

  static List<String> _extractTypes(Map<String, Object?> schema) {
    final raw = schema['type'];
    if (raw is String && raw.trim().isNotEmpty) {
      return <String>[raw.trim()];
    }
    if (raw is List) {
      return <String>[
        for (final item in raw)
          if (_asString(item).isNotEmpty) _asString(item),
      ];
    }
    if (_asMap(schema['properties']).isNotEmpty) return const <String>['object'];
    if (schema['items'] is Map) return const <String>['array'];
    return const <String>[];
  }

  static bool _isNullable(Map<String, Object?> schema) =>
      schema['nullable'] == true || _extractTypes(schema).contains('null');

  static String _primaryType(Map<String, Object?> schema) {
    final nonNull = _extractTypes(schema).where((t) => t != 'null').toList();
    if (nonNull.isNotEmpty) return nonNull.first;
    final all = _extractTypes(schema);
    return all.isNotEmpty ? all.first : 'any';
  }

  static String _schemaTypeLabel(
    Map<String, Object?> rootDoc,
    Map<String, Object?> rawSchema,
  ) {
    final ref = rawSchema[r'$ref'];
    if (ref is String && ref.contains('/')) {
      return ref.split('/').last;
    }
    final schema = _resolveRef(rootDoc, rawSchema);
    final nonNullTypes = _extractTypes(schema)
        .where((t) => t != 'null')
        .toList(growable: false);
    final format = _asString(schema['format']);
    if (nonNullTypes.length == 1 && nonNullTypes.first == 'array') {
      final item = _asMap(schema['items']);
      if (item.isNotEmpty) {
        return 'array<${_schemaTypeLabel(rootDoc, item)}>';
      }
      return 'array';
    }
    if (nonNullTypes.isNotEmpty) {
      final joined = nonNullTypes.join(' | ');
      return format.isNotEmpty ? '$joined ($format)' : joined;
    }
    if (schema['oneOf'] is List) return 'oneOf';
    if (schema['anyOf'] is List) return 'anyOf';
    if (schema['allOf'] is List) return 'allOf';
    if (schema['enum'] is List) return 'enum';
    if (schema.containsKey('const')) return 'const';
    return 'any';
  }

  static Color _typeAccentColor(String primaryType, Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    return switch (primaryType) {
      'string' => isDark ? const Color(0xFF64B5F6) : const Color(0xFF1565C0),
      'integer' || 'number' =>
        isDark ? const Color(0xFFCE93D8) : const Color(0xFF7B1FA2),
      'boolean' => isDark ? const Color(0xFFFFB74D) : const Color(0xFFEF6C00),
      'array' => isDark ? const Color(0xFF4DD0E1) : const Color(0xFF00838F),
      'object' => isDark ? const Color(0xFF81C784) : const Color(0xFF2E7D32),
      _ => isDark ? const Color(0xFFB0BEC5) : const Color(0xFF546E7A),
    };
  }

  static bool _hasExpandableChildren(
    Map<String, Object?> rootDoc,
    Map<String, Object?> rawSchema,
  ) {
    final resolved = _resolveRef(rootDoc, rawSchema);
    if (_asMap(resolved['properties']).isNotEmpty) return true;
    if (_primaryType(resolved) == 'array' && resolved['items'] is Map) {
      final item = _resolveRef(rootDoc, _asMap(resolved['items']));
      if (_asMap(item['properties']).isNotEmpty ||
          item['items'] is Map ||
          item['oneOf'] is List ||
          item['anyOf'] is List ||
          item['allOf'] is List) {
        return true;
      }
    }
    if (resolved['additionalProperties'] is Map) return true;
    for (final combiner in const <String>['allOf', 'anyOf', 'oneOf']) {
      if (_asList(resolved[combiner]).isNotEmpty) return true;
    }
    return false;
  }

  static bool _isValueObjectProperty(
    Map<String, Object?> rootDoc,
    Map<String, Object?> rawSchema,
  ) {
    final resolved = _resolveRef(rootDoc, rawSchema);
    if (_asString(resolved['x-value-object']).isNotEmpty) return true;
    if (_primaryType(resolved) == 'array' && resolved['items'] is Map) {
      final item = _resolveRef(rootDoc, _asMap(resolved['items']));
      if (_asString(item['x-value-object']).isNotEmpty) return true;
    }
    return false;
  }

  static bool _isComplexOrRelationProperty(
    Map<String, Object?> rootDoc,
    Map<String, Object?> rawSchema,
  ) {
    final resolved = _resolveRef(rootDoc, rawSchema);
    final primary = _primaryType(resolved);
    if (primary == 'object' || primary == 'array') return true;
    if (_asString(resolved['x-reference']).isNotEmpty ||
        _asString(resolved['x-ref-technical-name']).isNotEmpty) {
      return true;
    }
    if (_hasExpandableChildren(rootDoc, rawSchema)) return true;
    return false;
  }

  static int _countNestedProperties(
    Map<String, Object?> rootDoc,
    Map<String, Object?> rawSchema, {
    int depth = 0,
  }) {
    if (depth > 5) return 0;
    final resolved = _resolveRef(rootDoc, rawSchema);
    var total = 0;
    final props = _asMap(resolved['properties']);
    total += props.length;
    for (final value in props.values) {
      if (value is Map<String, Object?>) {
        total += _countNestedProperties(rootDoc, value, depth: depth + 1);
      }
    }
    if (resolved['items'] is Map<String, Object?>) {
      total += _countNestedProperties(
        rootDoc,
        resolved['items']! as Map<String, Object?>,
        depth: depth + 1,
      );
    }
    return total;
  }

  static void _collectExpandableKeys(
    Map<String, Object?> rootDoc,
    Map<String, Object?> rawSchema,
    String pathPrefix,
    Set<String> target, {
    int depth = 0,
  }) {
    if (depth > 5) return;
    final resolved = _resolveRef(rootDoc, rawSchema);
    final props = _asMap(resolved['properties']);
    for (final entry in props.entries) {
      final propPath = pathPrefix.isEmpty ? entry.key : '$pathPrefix.${entry.key}';
      final propSchema = _asMap(entry.value);
      if (_hasExpandableChildren(rootDoc, propSchema)) {
        target.add('prop:$propPath');
        _collectExpandableKeys(
          rootDoc,
          propSchema,
          propPath,
          target,
          depth: depth + 1,
        );
      }
    }
    if (resolved['items'] is Map<String, Object?>) {
      _collectExpandableKeys(
        rootDoc,
        resolved['items']! as Map<String, Object?>,
        '$pathPrefix[]',
        target,
        depth: depth + 1,
      );
    }
  }

  static bool _matchesSearch(
    Map<String, Object?> rootDoc,
    String name,
    Map<String, Object?> rawSchema,
    String query, {
    int depth = 0,
  }) {
    if (query.isEmpty) return true;
    if (depth > 6) return false;
    if (name.toLowerCase().contains(query)) return true;

    final resolved = _resolveRef(rootDoc, rawSchema);
    final searchableStrings = <String>[
      _schemaTypeLabel(rootDoc, rawSchema),
      _asString(resolved['description']),
      _asString(resolved['format']),
      _asString(resolved['pattern']),
      _asString(resolved['x-value-object']),
      _asString(resolved['x-value-object-scope']),
      _asString(resolved['x-reference']),
      _asString(resolved['x-ref-technical-name']),
      _asString(resolved['x-ref-repository']),
      _asString(resolved['default']),
      _asString(resolved['const']),
      for (final e in _asList(resolved['enum'])) _asString(e),
      for (final ex in _asList(resolved['examples'])) _asString(ex),
      if (resolved['example'] != null) _asString(resolved['example']),
    ];
    for (final candidate in searchableStrings) {
      if (candidate.isNotEmpty && candidate.toLowerCase().contains(query)) {
        return true;
      }
    }
    for (final entry in resolved.entries) {
      if (entry.key.startsWith('x-') &&
          ('${entry.key} ${entry.value}'.toLowerCase().contains(query))) {
        return true;
      }
    }

    final props = _asMap(resolved['properties']);
    for (final entry in props.entries) {
      if (_matchesSearch(
        rootDoc,
        entry.key,
        _asMap(entry.value),
        query,
        depth: depth + 1,
      )) {
        return true;
      }
    }
    if (resolved['items'] is Map<String, Object?>) {
      if (_matchesSearch(
        rootDoc,
        'items',
        resolved['items']! as Map<String, Object?>,
        query,
        depth: depth + 1,
      )) {
        return true;
      }
    }
    for (final combiner in const <String>['allOf', 'anyOf', 'oneOf']) {
      for (final branch in _asList(resolved[combiner])) {
        if (branch is Map<String, Object?> &&
            _matchesSearch(
              rootDoc,
              combiner,
              branch,
              query,
              depth: depth + 1,
            )) {
          return true;
        }
      }
    }
    return false;
  }

  static Object? _synthesizeExample(
    Map<String, Object?> rootDoc,
    Map<String, Object?> rawSchema, {
    int depth = 0,
  }) {
    if (depth > 5) return null;
    final schema = _resolveRef(rootDoc, rawSchema);
    final examples = _asList(schema['examples']);
    if (examples.isNotEmpty) return examples.first;
    if (schema.containsKey('example')) return schema['example'];
    if (schema.containsKey('const')) return schema['const'];
    if (schema.containsKey('default')) return schema['default'];
    final enumVals = _asList(schema['enum']);
    if (enumVals.isNotEmpty) return enumVals.first;

    final primary = _primaryType(schema);
    if (primary == 'object') {
      final props = _asMap(schema['properties']);
      return <String, Object?>{
        for (final entry in props.entries)
          entry.key: _synthesizeExample(
            rootDoc,
            _asMap(entry.value),
            depth: depth + 1,
          ),
      };
    }
    if (primary == 'array') {
      final item = _asMap(schema['items']);
      if (item.isEmpty) return const <Object?>[];
      return <Object?>[_synthesizeExample(rootDoc, item, depth: depth + 1)];
    }
    if (primary == 'boolean') return true;
    if (primary == 'integer') {
      final min = schema['minimum'];
      if (min is num) return min.ceil();
      return 0;
    }
    if (primary == 'number') {
      final min = schema['minimum'];
      if (min is num) return min.toDouble();
      return 0.0;
    }
    if (primary == 'null') return null;

    final format = _asString(schema['format']);
    return switch (format) {
      'uuid' => '00000000-0000-4000-8000-000000000000',
      'email' => 'contact@example.com',
      'date' => '2026-01-15',
      'date-time' => '2026-01-15T10:30:00Z',
      'uri' || 'url' => 'https://example.com',
      'ipv4' => '192.0.2.1',
      _ => 'string',
    };
  }

  @override
  Widget build(BuildContext context) {
    if (_lastSource != widget.yamlSource) {
      _lastSource = widget.yamlSource;
      _expandedKeys.clear();
      _initializedExpansion = false;
      _filter = _SchemaPropertyFilter.all;
      _showJsonExample = false;
    }

    final doc = _parseYamlDoc();
    if (doc == null) {
      return _buildParseFallback(context);
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final brightness = theme.brightness;

    final schemaUri = _asString(doc[r'$schema']);
    final dialectBadge = _dialectLabel(schemaUri);
    final fallbackTitle = widget.fileLabel.trim().isEmpty
        ? 'JSON Schema'
        : widget.fileLabel.split('/').last;
    final title = _asString(doc['title'], fallbackTitle);
    final description = _asString(doc['description']);
    final rootTypeLabel = _schemaTypeLabel(doc, doc);
    final rootPrimaryType = _primaryType(doc);
    final rootStrict = doc['additionalProperties'] == false;
    final isAggregateRoot = doc['x-aggregate-root'] == true;
    final rootVoName = _asString(doc['x-value-object']);
    final rootVoScope = _asString(doc['x-value-object-scope']);
    final rootTechName = _asString(doc['x-technical-name']);
    final schemaId = _asString(doc[r'$id']);
    final crossFieldRules = _asList(doc['x-cross-field-rules'])
        .map((e) => _asString(e))
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    final normalizationRules = _asList(doc['x-normalization'])
        .map((e) => _asString(e))
        .where((e) => e.isNotEmpty)
        .toList(growable: false);

    final properties = _asMap(doc['properties']);
    final requiredSet = <String>{
      for (final r in _asList(doc['required']))
        if (_asString(r).isNotEmpty) _asString(r),
    };
    final defs = _asMap(doc[r'$defs']).isNotEmpty
        ? _asMap(doc[r'$defs'])
        : _asMap(doc['definitions']);

    final allExpandableKeys = <String>{};
    _collectExpandableKeys(doc, doc, '', allExpandableKeys);
    for (final defKey in defs.keys) {
      allExpandableKeys.add('def:$defKey');
    }

    if (!_initializedExpansion) {
      _initializedExpansion = true;
      var autoExpanded = 0;
      for (final entry in properties.entries) {
        final propSchema = _asMap(entry.value);
        if (_hasExpandableChildren(doc, propSchema) && autoExpanded < 2) {
          _expandedKeys.add('prop:${entry.key}');
          autoExpanded++;
        }
      }
    }

    final requiredCount = properties.keys
        .where((k) => requiredSet.contains(k))
        .length;
    final optionalCount = properties.length - requiredCount;
    final voCount = properties.entries
        .where((e) => _isValueObjectProperty(doc, _asMap(e.value)))
        .length;
    final complexCount = properties.entries
        .where((e) => _isComplexOrRelationProperty(doc, _asMap(e.value)))
        .length;
    final totalNestedProps = _countNestedProperties(doc, doc) - properties.length;

    final query = _searchCtrl.text.trim().toLowerCase();
    final filteredProps = properties.entries.where((entry) {
      final propSchema = _asMap(entry.value);
      final isReq = requiredSet.contains(entry.key);
      final matchesFilter = switch (_filter) {
        _SchemaPropertyFilter.all => true,
        _SchemaPropertyFilter.requiredOnly => isReq,
        _SchemaPropertyFilter.optionalOnly => !isReq,
        _SchemaPropertyFilter.valueObjects =>
          _isValueObjectProperty(doc, propSchema),
        _SchemaPropertyFilter.complex =>
          _isComplexOrRelationProperty(doc, propSchema),
      };
      if (!matchesFilter) return false;
      return _matchesSearch(doc, entry.key, propSchema, query);
    }).toList(growable: false);

    final badgeAccent = brightness == Brightness.dark
        ? const Color(0xFF4DD0E1)
        : const Color(0xFF00838F);

    return SingleChildScrollView(
      key: const ValueKey('json-schema-native-viewer'),
      padding: const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          _buildHeaderBanner(
            theme,
            colors,
            brightness: brightness,
            dialectBadge: dialectBadge,
            dialectColor: badgeAccent,
            title: title,
            rootTypeLabel: rootTypeLabel,
            rootPrimaryType: rootPrimaryType,
            description: description,
            extraBadges: [
              if (properties.isNotEmpty)
                _SchemaInfoPill(
                  icon: Icons.list_alt_rounded,
                  label: totalNestedProps > 0
                      ? '${properties.length} propriété(s) · +$totalNestedProps imbriquée(s)'
                      : '${properties.length} propriété(s)',
                ),
              if (requiredCount > 0)
                _SchemaInfoPill(
                  icon: Icons.priority_high_rounded,
                  label: '$requiredCount requis',
                ),
              if (rootStrict)
                const _SchemaInfoPill(
                  icon: Icons.verified_user_outlined,
                  label: 'strict (additionalProperties: false)',
                ),
              if (isAggregateRoot)
                const _SchemaInfoPill(
                  icon: Icons.hub_outlined,
                  label: 'Agrégat racine',
                ),
              if (rootVoName.isNotEmpty)
                _SchemaInfoPill(
                  icon: Icons.diamond_outlined,
                  label: rootVoScope.isNotEmpty
                      ? 'VO · $rootVoName ($rootVoScope)'
                      : 'VO · $rootVoName',
                ),
              if (rootTechName.isNotEmpty && rootTechName != title)
                _SchemaInfoPill(
                  icon: Icons.code_rounded,
                  label: rootTechName,
                ),
              if (defs.isNotEmpty)
                _SchemaInfoPill(
                  icon: Icons.data_object_rounded,
                  label: '${defs.length} définition(s)',
                ),
              if (schemaId.isNotEmpty)
                _SchemaInfoPill(icon: Icons.link_rounded, label: schemaId),
            ],
            rulesBlock: (crossFieldRules.isEmpty && normalizationRules.isEmpty)
                ? null
                : _buildRootRulesBox(
                    theme,
                    colors,
                    crossFieldRules: crossFieldRules,
                    normalizationRules: normalizationRules,
                  ),
          ),
          if (properties.isNotEmpty)
            _buildFilterToolbar(
              theme,
              colors,
              totalCount: properties.length,
              requiredCount: requiredCount,
              optionalCount: optionalCount,
              voCount: voCount,
              complexCount: complexCount,
              hasExpandables: allExpandableKeys.isNotEmpty,
              onExpandAll: () => setState(() {
                _expandedKeys.addAll(allExpandableKeys);
              }),
              onCollapseAll: () => setState(() {
                _expandedKeys.clear();
              }),
            ),
          if (properties.isNotEmpty)
            _buildPropertiesSection(
              theme,
              colors,
              brightness,
              rootDoc: doc,
              filteredProps: filteredProps,
              totalCount: properties.length,
              requiredSet: requiredSet,
              searchQuery: query,
            )
          else
            _buildNonObjectRootCard(theme, colors, brightness, doc),
          if (defs.isNotEmpty)
            _buildDefsSection(theme, colors, brightness, doc, defs, query),
          _buildJsonExampleSection(context, theme, colors, doc),
        ],
      ),
    );
  }

  Widget _buildParseFallback(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: const ValueKey('json-schema-fallback-viewer'),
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

  Widget _buildHeaderBanner(
    ThemeData theme,
    ColorScheme colors, {
    required Brightness brightness,
    required String dialectBadge,
    required Color dialectColor,
    required String title,
    required String rootTypeLabel,
    required String rootPrimaryType,
    required String description,
    required List<Widget> extraBadges,
    Widget? rulesBlock,
  }) {
    final typeColor = _typeAccentColor(rootPrimaryType, brightness);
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
                  color: dialectColor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: dialectColor.withValues(alpha: 0.55),
                  ),
                ),
                child: Text(
                  dialectBadge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: dialectColor,
                  ),
                ),
              ),
              Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              _SchemaPill(
                label: rootTypeLabel,
                bg: typeColor.withValues(alpha: 0.15),
                fg: typeColor,
                borderColor: typeColor.withValues(alpha: 0.4),
                monospace: true,
              ),
            ],
          ),
          if (description.isNotEmpty)
            Text(
              description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          if (extraBadges.isNotEmpty)
            Wrap(spacing: 8, runSpacing: 6, children: extraBadges),
          ?rulesBlock,
        ],
      ),
    );
  }

  Widget _buildRootRulesBox(
    ThemeData theme,
    ColorScheme colors, {
    required List<String> crossFieldRules,
    required List<String> normalizationRules,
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
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          for (final rule in normalizationRules)
            Text(
              '• Normalisation : $rule',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          for (final rule in crossFieldRules)
            Text(
              '• Règle transverse : $rule',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFilterToolbar(
    ThemeData theme,
    ColorScheme colors, {
    required int totalCount,
    required int requiredCount,
    required int optionalCount,
    required int voCount,
    required int complexCount,
    required bool hasExpandables,
    required VoidCallback onExpandAll,
    required VoidCallback onCollapseAll,
  }) {
    final filterItems = <(_SchemaPropertyFilter, String, String)>[
      (_SchemaPropertyFilter.all, 'ALL', 'Tous ($totalCount)'),
      if (requiredCount > 0)
        (
          _SchemaPropertyFilter.requiredOnly,
          'REQUIRED',
          'Requis ($requiredCount)',
        ),
      if (optionalCount > 0)
        (
          _SchemaPropertyFilter.optionalOnly,
          'OPTIONAL',
          'Optionnels ($optionalCount)',
        ),
      if (voCount > 0)
        (
          _SchemaPropertyFilter.valueObjects,
          'VO',
          'Value Objects ($voCount)',
        ),
      if (complexCount > 0)
        (
          _SchemaPropertyFilter.complex,
          'COMPLEX',
          'Objets & Relations ($complexCount)',
        ),
    ];

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 290,
          child: TextField(
            key: const ValueKey('json-schema-search-field'),
            controller: _searchCtrl,
            decoration: InputDecoration(
              hintText: 'Filtrer propriété, type, format, VO, pattern…',
              prefixIcon: const Icon(Icons.search_rounded, size: 18),
              suffixIcon: _searchCtrl.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer',
                      onPressed: _searchCtrl.clear,
                      icon: const Icon(Icons.close_rounded, size: 16),
                    ),
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        for (final (value, keyTag, label) in filterItems)
          FilterChip(
            key: ValueKey('json-schema-filter-$keyTag'),
            selected: _filter == value,
            label: Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            onSelected: (_) => setState(() => _filter = value),
          ),
        if (hasExpandables) ...[
          TextButton.icon(
            key: const ValueKey('json-schema-expand-all'),
            onPressed: onExpandAll,
            icon: const Icon(Icons.unfold_more_rounded, size: 16),
            label: const Text('Tout déplier'),
          ),
          TextButton.icon(
            key: const ValueKey('json-schema-collapse-all'),
            onPressed: onCollapseAll,
            icon: const Icon(Icons.unfold_less_rounded, size: 16),
            label: const Text('Tout replier'),
          ),
        ],
      ],
    );
  }

  Widget _buildPropertiesSection(
    ThemeData theme,
    ColorScheme colors,
    Brightness brightness, {
    required Map<String, Object?> rootDoc,
    required List<MapEntry<String, Object?>> filteredProps,
    required int totalCount,
    required Set<String> requiredSet,
    required String searchQuery,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            Icon(Icons.schema_outlined, size: 16, color: colors.primary),
            const SizedBox(width: 6),
            Text(
              'Propriétés',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            _SchemaPill(
              label: filteredProps.length == totalCount
                  ? '$totalCount'
                  : '${filteredProps.length} / $totalCount',
              bg: colors.surfaceContainerHighest,
              fg: colors.onSurfaceVariant,
            ),
          ],
        ),
        if (filteredProps.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Text(
              'Aucune propriété ne correspond au filtre ou à la recherche.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontStyle: FontStyle.italic,
              ),
            ),
          )
        else
          for (final entry in filteredProps)
            _buildPropertyCard(
              theme,
              colors,
              brightness,
              rootDoc: rootDoc,
              name: entry.key,
              propPath: entry.key,
              rawSchema: _asMap(entry.value),
              isRequired: requiredSet.contains(entry.key),
              depth: 0,
              searchQuery: searchQuery,
            ),
      ],
    );
  }

  Widget _buildNonObjectRootCard(
    ThemeData theme,
    ColorScheme colors,
    Brightness brightness,
    Map<String, Object?> doc,
  ) {
    return _buildPropertyCard(
      theme,
      colors,
      brightness,
      rootDoc: doc,
      name: _asString(doc['title'], 'root'),
      propPath: 'root',
      rawSchema: doc,
      isRequired: false,
      depth: 0,
      searchQuery: _searchCtrl.text.trim().toLowerCase(),
    );
  }

  Widget _buildPropertyCard(
    ThemeData theme,
    ColorScheme colors,
    Brightness brightness, {
    required Map<String, Object?> rootDoc,
    required String name,
    required String propPath,
    required Map<String, Object?> rawSchema,
    required bool isRequired,
    required int depth,
    required String searchQuery,
  }) {
    final resolved = _resolveRef(rootDoc, rawSchema);
    final refName = rawSchema[r'$ref'] is String
        ? (rawSchema[r'$ref'] as String).split('/').last
        : null;
    final primaryType = _primaryType(resolved);
    final typeLabel = _schemaTypeLabel(rootDoc, rawSchema);
    final typeAccent = _typeAccentColor(primaryType, brightness);
    final nullable = _isNullable(resolved);
    final description = _asString(
      resolved['description'],
      _asString(rawSchema['description']),
    );
    final voName = _asString(resolved['x-value-object']);
    final voScope = _asString(resolved['x-value-object-scope']);
    final refTarget = _asString(
      resolved['x-reference'],
      _asString(resolved['x-ref-technical-name']),
    );
    final searchable = resolved['x-searchable'] == true;
    final dbIndex = resolved['x-database-index'] == true;
    final unique = resolved['x-unique'] == true;
    final deprecated = resolved['deprecated'] == true;
    final readOnly = resolved['readOnly'] == true;
    final writeOnly = resolved['writeOnly'] == true;
    final strictObject =
        primaryType == 'object' && resolved['additionalProperties'] == false;

    final constraints = _collectConstraintPills(resolved);
    final pattern = _asString(resolved['pattern']);
    final enumValues = _asList(resolved['enum']);
    final examples = <Object?>[
      ..._asList(resolved['examples']),
      if (resolved.containsKey('example')) resolved['example'],
    ];
    final extraExtensions = <MapEntry<String, Object?>>[
      for (final entry in resolved.entries)
        if (entry.key.startsWith('x-') &&
            !_handledExtensions.contains(entry.key))
          entry,
    ];
    final normRules = _asList(resolved['x-normalization'])
        .map((e) => _asString(e))
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
    final crossRules = _asList(resolved['x-cross-field-rules'])
        .map((e) => _asString(e))
        .where((e) => e.isNotEmpty)
        .toList(growable: false);

    final hasChildren = _hasExpandableChildren(rootDoc, rawSchema);
    final expandKey = 'prop:$propPath';
    final isExpanded =
        hasChildren &&
        (_expandedKeys.contains(expandKey) || searchQuery.isNotEmpty);

    final nestedChildCount = _asMap(resolved['properties']).isNotEmpty
        ? _asMap(resolved['properties']).length
        : (primaryType == 'array' && resolved['items'] is Map
              ? _asMap(_resolveRef(rootDoc, _asMap(resolved['items']))['properties'])
                    .length
              : 0);

    final voColor = brightness == Brightness.dark
        ? const Color(0xFFB39DDB)
        : const Color(0xFF5E35B1);

    return Container(
      key: ValueKey('json-schema-prop-$propPath'),
      decoration: BoxDecoration(
        color: depth.isEven
            ? colors.surfaceContainerLowest
            : colors.surfaceContainerLow.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isExpanded
              ? typeAccent.withValues(alpha: 0.5)
              : colors.outlineVariant.withValues(alpha: 0.72),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(9),
              bottom: Radius.circular(isExpanded ? 0 : 9),
            ),
            onTap: hasChildren ? () => _toggleKey(expandKey) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (hasChildren)
                        Padding(
                          padding: const EdgeInsets.only(right: 6, top: 1),
                          child: Icon(
                            isExpanded
                                ? Icons.expand_more_rounded
                                : Icons.chevron_right_rounded,
                            size: 18,
                            color: typeAccent,
                          ),
                        )
                      else
                        Padding(
                          padding: const EdgeInsets.only(right: 8, top: 3),
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: typeAccent.withValues(alpha: 0.8),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 5,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              name,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontFamily: 'monospace',
                                fontWeight: FontWeight.w700,
                                decoration: deprecated
                                    ? TextDecoration.lineThrough
                                    : null,
                              ),
                            ),
                            if (isRequired)
                              _SchemaPill(
                                label: 'requis',
                                bg: colors.errorContainer,
                                fg: colors.onErrorContainer,
                              ),
                            _SchemaPill(
                              label: typeLabel,
                              bg: typeAccent.withValues(alpha: 0.14),
                              fg: typeAccent,
                              borderColor: typeAccent.withValues(alpha: 0.35),
                              monospace: true,
                            ),
                            if (refName != null)
                              _SchemaPill(
                                label: '\$ref → $refName',
                                bg: colors.primaryContainer.withValues(
                                  alpha: 0.7,
                                ),
                                fg: colors.onPrimaryContainer,
                                monospace: true,
                              ),
                            if (nullable)
                              _SchemaPill(
                                label: 'nullable',
                                bg: colors.surfaceContainerHighest,
                                fg: colors.onSurfaceVariant,
                              ),
                            if (voName.isNotEmpty)
                              _SchemaPill(
                                icon: Icons.diamond_outlined,
                                label: voScope.isNotEmpty
                                    ? 'VO: $voName ($voScope)'
                                    : 'VO: $voName',
                                bg: voColor.withValues(alpha: 0.15),
                                fg: voColor,
                                borderColor: voColor.withValues(alpha: 0.38),
                              ),
                            if (refTarget.isNotEmpty)
                              _SchemaPill(
                                icon: Icons.link_rounded,
                                label: 'ref → $refTarget',
                                bg: colors.primaryContainer.withValues(
                                  alpha: 0.75,
                                ),
                                fg: colors.onPrimaryContainer,
                              ),
                            if (strictObject)
                              _SchemaPill(
                                label: 'strict',
                                bg: colors.surfaceContainerHighest,
                                fg: colors.onSurfaceVariant,
                              ),
                            if (unique)
                              _SchemaPill(
                                label: 'unique',
                                bg: colors.tertiaryContainer,
                                fg: colors.onTertiaryContainer,
                              ),
                            if (dbIndex)
                              _SchemaPill(
                                icon: Icons.bolt_rounded,
                                label: 'DB index',
                                bg: colors.secondaryContainer,
                                fg: colors.onSecondaryContainer,
                              ),
                            if (searchable)
                              _SchemaPill(
                                icon: Icons.search_rounded,
                                label: 'searchable',
                                bg: colors.secondaryContainer.withValues(
                                  alpha: 0.75,
                                ),
                                fg: colors.onSecondaryContainer,
                              ),
                            if (readOnly)
                              _SchemaPill(
                                label: 'readOnly',
                                bg: colors.surfaceContainerHighest,
                                fg: colors.onSurfaceVariant,
                              ),
                            if (writeOnly)
                              _SchemaPill(
                                label: 'writeOnly',
                                bg: colors.surfaceContainerHighest,
                                fg: colors.onSurfaceVariant,
                              ),
                            if (deprecated)
                              _SchemaPill(
                                label: 'DEPRECATED',
                                bg: colors.errorContainer,
                                fg: colors.onErrorContainer,
                              ),
                            if (nestedChildCount > 0)
                              _SchemaPill(
                                label: '$nestedChildCount champ(s)',
                                bg: colors.surfaceContainerHighest,
                                fg: colors.onSurfaceVariant,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (description.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: Text(
                        description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.38,
                        ),
                      ),
                    ),
                  if (constraints.isNotEmpty || pattern.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 5,
                        children: [
                          for (final c in constraints)
                            _SchemaPill(
                              label: c,
                              bg: colors.surfaceContainerHighest.withValues(
                                alpha: 0.85,
                              ),
                              fg: colors.onSurface,
                              monospace: true,
                            ),
                          if (pattern.isNotEmpty)
                            _SchemaPill(
                              icon: Icons.pattern_rounded,
                              label: 'pattern: $pattern',
                              bg: colors.surfaceContainerHighest.withValues(
                                alpha: 0.85,
                              ),
                              fg: colors.primary,
                              monospace: true,
                            ),
                        ],
                      ),
                    ),
                  if (enumValues.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Valeurs autorisées :',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          for (final val in enumValues)
                            _SchemaPill(
                              label: _formatScalar(val),
                              bg: colors.tertiaryContainer.withValues(
                                alpha: 0.7,
                              ),
                              fg: colors.onTertiaryContainer,
                              monospace: true,
                            ),
                        ],
                      ),
                    ),
                  if (examples.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Exemples :',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          for (final ex in examples)
                            _SchemaPill(
                              label: _formatScalar(ex),
                              bg: colors.surfaceContainerHigh,
                              fg: colors.onSurface,
                              borderColor: colors.outlineVariant.withValues(
                                alpha: 0.7,
                              ),
                              monospace: true,
                            ),
                        ],
                      ),
                    ),
                  if (normRules.isNotEmpty ||
                      crossRules.isNotEmpty ||
                      extraExtensions.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(left: 24),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final n in normRules)
                            _SchemaPill(
                              label: 'normalisation: $n',
                              bg: colors.surfaceContainerHighest,
                              fg: colors.onSurfaceVariant,
                            ),
                          for (final r in crossRules)
                            _SchemaPill(
                              label: 'règle: $r',
                              bg: colors.surfaceContainerHighest,
                              fg: colors.onSurfaceVariant,
                            ),
                          for (final ext in extraExtensions)
                            _SchemaPill(
                              label: '${ext.key}: ${_formatScalar(ext.value)}',
                              bg: colors.surfaceContainerHighest,
                              fg: colors.onSurfaceVariant,
                              monospace: true,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (isExpanded)
            Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 12, 12),
              padding: const EdgeInsets.only(left: 12, top: 6),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: typeAccent.withValues(alpha: 0.45),
                    width: 2,
                  ),
                ),
              ),
              child: _buildNestedChildren(
                theme,
                colors,
                brightness,
                rootDoc: rootDoc,
                schema: resolved,
                parentPath: propPath,
                depth: depth + 1,
                searchQuery: searchQuery,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNestedChildren(
    ThemeData theme,
    ColorScheme colors,
    Brightness brightness, {
    required Map<String, Object?> rootDoc,
    required Map<String, Object?> schema,
    required String parentPath,
    required int depth,
    required String searchQuery,
  }) {
    if (depth > 6) {
      return Text(
        '… (profondeur maximale atteinte)',
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontStyle: FontStyle.italic,
        ),
      );
    }

    final children = <Widget>[];
    final props = _asMap(schema['properties']);
    final reqSet = <String>{
      for (final r in _asList(schema['required']))
        if (_asString(r).isNotEmpty) _asString(r),
    };

    if (props.isNotEmpty) {
      for (final entry in props.entries) {
        final childSchema = _asMap(entry.value);
        if (searchQuery.isNotEmpty &&
            !_matchesSearch(rootDoc, entry.key, childSchema, searchQuery)) {
          continue;
        }
        children.add(
          _buildPropertyCard(
            theme,
            colors,
            brightness,
            rootDoc: rootDoc,
            name: entry.key,
            propPath: '$parentPath.${entry.key}',
            rawSchema: childSchema,
            isRequired: reqSet.contains(entry.key),
            depth: depth,
            searchQuery: searchQuery,
          ),
        );
      }
    }

    if (schema['items'] is Map<String, Object?>) {
      final rawItems = schema['items']! as Map<String, Object?>;
      final resolvedItems = _resolveRef(rootDoc, rawItems);
      final itemProps = _asMap(resolvedItems['properties']);
      final itemReq = <String>{
        for (final r in _asList(resolvedItems['required']))
          if (_asString(r).isNotEmpty) _asString(r),
      };
      final itemDesc = _asString(resolvedItems['description']);
      final itemVo = _asString(resolvedItems['x-value-object']);
      final itemRef = _asString(
        resolvedItems['x-reference'],
        _asString(resolvedItems['x-ref-technical-name']),
      );

      children.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Éléments du tableau (items)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                _SchemaPill(
                  label: _schemaTypeLabel(rootDoc, rawItems),
                  bg: colors.surfaceContainerHighest,
                  fg: colors.onSurfaceVariant,
                  monospace: true,
                ),
                if (itemVo.isNotEmpty)
                  _SchemaPill(
                    icon: Icons.diamond_outlined,
                    label: 'VO: $itemVo',
                    bg: colors.tertiaryContainer,
                    fg: colors.onTertiaryContainer,
                  ),
                if (itemRef.isNotEmpty)
                  _SchemaPill(
                    icon: Icons.link_rounded,
                    label: 'ref → $itemRef',
                    bg: colors.primaryContainer,
                    fg: colors.onPrimaryContainer,
                  ),
              ],
            ),
            if (itemDesc.isNotEmpty)
              Text(
                itemDesc,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            if (itemProps.isNotEmpty)
              for (final entry in itemProps.entries)
                if (searchQuery.isEmpty ||
                    _matchesSearch(
                      rootDoc,
                      entry.key,
                      _asMap(entry.value),
                      searchQuery,
                    ))
                  _buildPropertyCard(
                    theme,
                    colors,
                    brightness,
                    rootDoc: rootDoc,
                    name: entry.key,
                    propPath: '$parentPath[].${entry.key}',
                    rawSchema: _asMap(entry.value),
                    isRequired: itemReq.contains(entry.key),
                    depth: depth,
                    searchQuery: searchQuery,
                  )
            else
              _buildPropertyCard(
                theme,
                colors,
                brightness,
                rootDoc: rootDoc,
                name: 'item',
                propPath: '$parentPath[]',
                rawSchema: rawItems,
                isRequired: false,
                depth: depth,
                searchQuery: searchQuery,
              ),
          ],
        ),
      );
    }

    if (schema['additionalProperties'] is Map<String, Object?>) {
      children.add(
        _buildPropertyCard(
          theme,
          colors,
          brightness,
          rootDoc: rootDoc,
          name: '[additionalProperties]',
          propPath: '$parentPath.*',
          rawSchema: schema['additionalProperties']! as Map<String, Object?>,
          isRequired: false,
          depth: depth,
          searchQuery: searchQuery,
        ),
      );
    }

    for (final combiner in const <String>['allOf', 'anyOf', 'oneOf']) {
      final branches = _asList(schema[combiner]);
      for (var i = 0; i < branches.length; i++) {
        if (branches[i] is Map<String, Object?>) {
          children.add(
            _buildPropertyCard(
              theme,
              colors,
              brightness,
              rootDoc: rootDoc,
              name: '$combiner[${i + 1}]',
              propPath: '$parentPath.$combiner.$i',
              rawSchema: branches[i]! as Map<String, Object?>,
              isRequired: false,
              depth: depth,
              searchQuery: searchQuery,
            ),
          );
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: children,
    );
  }

  Widget _buildDefsSection(
    ThemeData theme,
    ColorScheme colors,
    Brightness brightness,
    Map<String, Object?> rootDoc,
    Map<String, Object?> defs,
    String searchQuery,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Row(
          children: [
            Icon(Icons.data_object_rounded, size: 16, color: colors.primary),
            const SizedBox(width: 6),
            Text(
              'Définitions (\$defs)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            _SchemaPill(
              label: '${defs.length}',
              bg: colors.surfaceContainerHighest,
              fg: colors.onSurfaceVariant,
            ),
          ],
        ),
        for (final entry in defs.entries)
          _buildDefCard(
            theme,
            colors,
            brightness,
            rootDoc: rootDoc,
            name: entry.key,
            schema: _asMap(entry.value),
            searchQuery: searchQuery,
          ),
      ],
    );
  }

  Widget _buildDefCard(
    ThemeData theme,
    ColorScheme colors,
    Brightness brightness, {
    required Map<String, Object?> rootDoc,
    required String name,
    required Map<String, Object?> schema,
    required String searchQuery,
  }) {
    final key = 'def:$name';
    final expanded = _expandedKeys.contains(key);
    final typeLabel = _schemaTypeLabel(rootDoc, schema);
    final desc = _asString(schema['description']);

    return Container(
      key: ValueKey('json-schema-def-$name'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.72),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _toggleKey(key),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                  _SchemaPill(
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
                spacing: 8,
                children: [
                  if (desc.isNotEmpty)
                    Text(
                      desc,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  _buildNestedChildren(
                    theme,
                    colors,
                    brightness,
                    rootDoc: rootDoc,
                    schema: schema,
                    parentPath: '\$defs.$name',
                    depth: 1,
                    searchQuery: searchQuery,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildJsonExampleSection(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    Map<String, Object?> doc,
  ) {
    final synthesized = _synthesizeExample(doc, doc);
    final pretty = _prettyJson.convert(synthesized);

    return Container(
      key: const ValueKey('json-schema-example-section'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.72),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: const ValueKey('json-schema-example-toggle'),
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(10),
              bottom: Radius.circular(_showJsonExample ? 0 : 10),
            ),
            onTap: () => setState(() => _showJsonExample = !_showJsonExample),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Icon(
                    Icons.data_array_rounded,
                    size: 16,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Exemple de payload JSON généré',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (_showJsonExample)
                    TextButton.icon(
                      key: const ValueKey('json-schema-copy-example-btn'),
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: pretty));
                        if (!context.mounted) return;
                        ScaffoldMessenger.maybeOf(context)
                          ?..hideCurrentSnackBar()
                          ..showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Exemple JSON copié dans le presse-papiers',
                              ),
                              behavior: SnackBarBehavior.floating,
                              duration: Duration(seconds: 2),
                            ),
                          );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Copier JSON'),
                    ),
                  Icon(
                    _showJsonExample
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_showJsonExample)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLowest,
                borderRadius: const BorderRadius.vertical(
                  bottom: Radius.circular(9),
                ),
                border: Border(
                  top: BorderSide(
                    color: colors.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
              ),
              child: SelectableText(
                pretty,
                key: const ValueKey('json-schema-example-text'),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  height: 1.45,
                ),
              ),
            ),
        ],
      ),
    );
  }

  static List<String> _collectConstraintPills(Map<String, Object?> schema) {
    final result = <String>[];
    final minLen = schema['minLength'];
    final maxLen = schema['maxLength'];
    if (minLen != null && maxLen != null) {
      result.add('longueur: $minLen..$maxLen');
    } else if (minLen != null) {
      result.add('minLength: $minLen');
    } else if (maxLen != null) {
      result.add('maxLength: $maxLen');
    }

    final min = schema['minimum'];
    final max = schema['maximum'];
    if (min != null && max != null) {
      result.add('valeur: $min..$max');
    } else if (min != null) {
      result.add('>= $min');
    } else if (max != null) {
      result.add('<= $max');
    }
    if (schema['exclusiveMinimum'] != null) {
      result.add('> ${schema['exclusiveMinimum']}');
    }
    if (schema['exclusiveMaximum'] != null) {
      result.add('< ${schema['exclusiveMaximum']}');
    }
    if (schema['multipleOf'] != null) {
      result.add('multipleOf: ${schema['multipleOf']}');
    }

    final minItems = schema['minItems'];
    final maxItems = schema['maxItems'];
    if (minItems != null && maxItems != null) {
      result.add('items: $minItems..$maxItems');
    } else if (minItems != null) {
      result.add('minItems: $minItems');
    } else if (maxItems != null) {
      result.add('maxItems: $maxItems');
    }
    if (schema['uniqueItems'] == true) {
      result.add('uniqueItems');
    }

    if (schema['minProperties'] != null) {
      result.add('minProperties: ${schema['minProperties']}');
    }
    if (schema['maxProperties'] != null) {
      result.add('maxProperties: ${schema['maxProperties']}');
    }
    if (schema.containsKey('const')) {
      result.add('const: ${_formatScalar(schema['const'])}');
    }
    if (schema.containsKey('default')) {
      result.add('défaut: ${_formatScalar(schema['default'])}');
    }
    if (_asString(schema['x-mask']).isNotEmpty) {
      result.add('masque: ${_asString(schema['x-mask'])}');
    }
    return result;
  }

  static String _formatScalar(Object? value) {
    if (value == null) return 'null';
    if (value is String) return value;
    if (value is num || value is bool) return '$value';
    try {
      return jsonEncode(value);
    } on Object {
      return '$value';
    }
  }
}

class _SchemaInfoPill extends StatelessWidget {
  const _SchemaInfoPill({required this.icon, required this.label});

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

class _SchemaPill extends StatelessWidget {
  const _SchemaPill({
    required this.label,
    required this.bg,
    required this.fg,
    this.borderColor,
    this.icon,
    this.monospace = false,
  });

  final String label;
  final Color bg;
  final Color fg;
  final Color? borderColor;
  final IconData? icon;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11.5, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontFamily: monospace ? 'monospace' : null,
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
