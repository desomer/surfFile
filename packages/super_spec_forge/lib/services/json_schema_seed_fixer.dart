/// Correcteur déterministe de documents JSON Seed par rapport à un JSON Schema
/// Draft 7 / Draft 2020-12 ([JsonSchemaSeedFixer]).
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout.dart';

/// Résultat d'une tentative de correction automatique d'un document Seed JSON.
class JsonSchemaSeedFixResult {
  /// Construit le résultat d'une correction.
  const JsonSchemaSeedFixResult({
    required this.rawJson,
    required this.fixedJson,
    required this.changed,
    required this.repairedSyntax,
    this.syntaxError,
    this.validation,
  });

  /// Texte JSON brut d'origine.
  final String rawJson;

  /// Texte JSON corrigé (ou [rawJson] inchangé si la syntaxe est irréparable).
  final String fixedJson;

  /// Indique si le texte JSON a été modifié.
  final bool changed;

  /// Indique si une erreur de syntaxe JSON a été réparée automatiquement.
  final bool repairedSyntax;

  /// Message d'erreur de syntaxe résiduel si le JSON reste illisible.
  final String? syntaxError;

  /// Résultat final de [JsonSchemaValidator.validate] après correction.
  final JsonSchemaValidationResult? validation;

  /// Indique si le document final est syntaxiquement et sémantiquement valide.
  bool get isValid => syntaxError == null && (validation?.isValid ?? true);
}

/// Corrige de façon déterministe un document JSON Seed pour le rendre conforme
/// à son JSON Schema Draft 7 / Draft 2020-12 sans appel réseau ni IA.
abstract final class JsonSchemaSeedFixer {
  static final RegExp _uuidPattern = RegExp(
    r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
  );
  static final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final RegExp _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static final RegExp _timePattern = RegExp(
    r'^(\d{2}):(\d{2}):(\d{2})(\.\d+)?(Z|[+-]\d{2}:\d{2})?$',
    caseSensitive: false,
  );
  static final RegExp _dateTimePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})[Tt](\d{2}):(\d{2}):(\d{2})(\.\d+)?(Z|[+-]\d{2}:\d{2})$',
  );
  static final RegExp _ipv4Pattern = RegExp(
    r'^((25[0-5]|2[0-4]\d|[01]?\d\d?)\.){3}(25[0-5]|2[0-4]\d|[01]?\d\d?)$',
  );
  static final RegExp _hostnamePattern = RegExp(
    r'^(?=.{1,253}$)(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?\.)*[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$',
  );

  /// Tente de réparer la syntaxe JSON de [rawJson] puis de mettre le document
  /// en conformité avec [schema].
  static JsonSchemaSeedFixResult fix(
    String rawJson,
    Map<String, Object?>? schema,
  ) {
    final parsed = _tryParseWithSyntaxRepair(rawJson);
    if (parsed.syntaxError != null) {
      return JsonSchemaSeedFixResult(
        rawJson: rawJson,
        fixedJson: rawJson,
        changed: false,
        repairedSyntax: false,
        syntaxError: parsed.syntaxError,
      );
    }

    Object? fixedDoc = parsed.decoded;
    JsonSchemaValidationResult? validation;

    if (schema != null && schema.isNotEmpty) {
      final rootSchema = JsonSchemaValidator.validateSchemaDefinition(schema);
      fixedDoc = _fixValue(
        value: fixedDoc,
        schemaNode: rootSchema,
        rootSchema: rootSchema,
        fieldName: 'item',
        index: 0,
        activeRefs: <String>{},
      );
      validation = JsonSchemaValidator.validate(fixedDoc, rootSchema);
    }

    final formatted = '${const JsonEncoder.withIndent('  ').convert(fixedDoc)}\n';
    final changed = formatted != rawJson;
    return JsonSchemaSeedFixResult(
      rawJson: rawJson,
      fixedJson: formatted,
      changed: changed,
      repairedSyntax: parsed.repairedSyntax,
      validation: validation,
    );
  }

  static ({Object? decoded, bool repairedSyntax, String? syntaxError})
  _tryParseWithSyntaxRepair(String rawText) {
    try {
      return (
        decoded: jsonDecode(rawText),
        repairedSyntax: false,
        syntaxError: null,
      );
    } on FormatException catch (originalError) {
      final cleaned = _repairJsonSyntax(rawText);
      try {
        return (
          decoded: jsonDecode(cleaned),
          repairedSyntax: true,
          syntaxError: null,
        );
      } on FormatException {
        return (
          decoded: null,
          repairedSyntax: false,
          syntaxError: originalError.message,
        );
      }
    }
  }

  static String _repairJsonSyntax(String raw) {
    var text = raw.replaceFirst('\uFEFF', '').trim();
    final fenceMatch = RegExp(
      r'^```(?:json)?\s*\r?\n([\s\S]*?)\r?\n```\s*$',
      caseSensitive: false,
    ).firstMatch(text);
    if (fenceMatch != null) {
      text = fenceMatch.group(1)!.trim();
    }

    // Supprime les virgules finales avant `}` ou `]` hors chaînes JSON.
    final out = StringBuffer();
    var inString = false;
    var escaped = false;
    for (var i = 0; i < text.length; i++) {
      final ch = text[i];
      if (inString) {
        out.write(ch);
        if (escaped) {
          escaped = false;
        } else if (ch == r'\') {
          escaped = true;
        } else if (ch == '"') {
          inString = false;
        }
        continue;
      }
      if (ch == '"') {
        inString = true;
        out.write(ch);
        continue;
      }
      if (ch == ',') {
        var lookahead = i + 1;
        while (lookahead < text.length &&
            _isWhitespace(text.codeUnitAt(lookahead))) {
          lookahead++;
        }
        if (lookahead < text.length &&
            (text[lookahead] == '}' || text[lookahead] == ']')) {
          continue;
        }
      }
      out.write(ch);
    }
    return out.toString();
  }

  static bool _isWhitespace(int codeUnit) =>
      codeUnit == 0x20 ||
      codeUnit == 0x09 ||
      codeUnit == 0x0A ||
      codeUnit == 0x0D;

  static Object? _fixValue({
    required Object? value,
    required Object? schemaNode,
    required Map<String, Object?> rootSchema,
    required String fieldName,
    required int index,
    required Set<String> activeRefs,
  }) {
    if (schemaNode is! Map) {
      return value;
    }

    final resolved = _resolveRef(schemaNode, rootSchema, activeRefs);
    var current = value;

    // 1. Branches allOf
    if (resolved['allOf'] is List) {
      for (final branch in resolved['allOf'] as List) {
        current = _fixValue(
          value: current,
          schemaNode: branch,
          rootSchema: rootSchema,
          fieldName: fieldName,
          index: index,
          activeRefs: activeRefs,
        );
      }
    }

    // 2. Branches anyOf / oneOf : conserver si déjà valide, sinon aligner sur une branche
    for (final comboKey in const ['oneOf', 'anyOf']) {
      if (resolved[comboKey] is List) {
        final branches = resolved[comboKey] as List;
        if (branches.isNotEmpty) {
          var alreadyValid = false;
          for (final branch in branches) {
            if (branch is Map<String, Object?> &&
                JsonSchemaValidator.validate(current, branch).isValid) {
              alreadyValid = true;
              break;
            }
          }
          if (!alreadyValid) {
            final preferred = branches.firstWhere(
              (b) => b is Map && b['type'] != 'null',
              orElse: () => branches.first,
            );
            current = _fixValue(
              value: current,
              schemaNode: preferred,
              rootSchema: rootSchema,
              fieldName: fieldName,
              index: index,
              activeRefs: activeRefs,
            );
          }
        }
      }
    }

    // 3. const
    if (resolved.containsKey('const')) {
      return _deepClone(resolved['const']);
    }

    // 4. enum
    if (resolved['enum'] is List && (resolved['enum'] as List).isNotEmpty) {
      final allowed = resolved['enum'] as List;
      if (!allowed.any((candidate) => _deepEquals(current, candidate))) {
        current = _deepClone(allowed[index % allowed.length]);
      }
      return current;
    }

    // 5. Type
    final allowedTypes = _allowedTypes(resolved);
    if (allowedTypes.isNotEmpty &&
        !allowedTypes.any((t) => _matchesType(current, t))) {
      current = _coerceOrBuildForTypes(
        current,
        allowedTypes: allowedTypes,
        schemaNode: resolved,
        rootSchema: rootSchema,
        fieldName: fieldName,
        index: index,
        activeRefs: activeRefs,
      );
    }

    // 6. Contraintes spécifiques au type effectif
    if (current is Map) {
      current = _fixObject(
        current,
        schemaNode: resolved,
        rootSchema: rootSchema,
        index: index,
        activeRefs: activeRefs,
      );
    } else if (current is List) {
      current = _fixArray(
        current,
        schemaNode: resolved,
        rootSchema: rootSchema,
        fieldName: fieldName,
        activeRefs: activeRefs,
      );
    } else if (current is String) {
      current = _fixString(
        current,
        schemaNode: resolved,
        fieldName: fieldName,
        index: index,
      );
    } else if (current is num) {
      current = _fixNumber(
        current,
        schemaNode: resolved,
        preferInteger: allowedTypes.contains('integer') &&
            !allowedTypes.contains('number'),
        index: index,
      );
    }

    // 7. if / then / else
    if (resolved['if'] is Map) {
      final ifSchema = _asStringMap(resolved['if'] as Map);
      final condValid = JsonSchemaValidator.validate(current, {
        ...ifSchema,
        if (rootSchema.containsKey(r'$defs')) r'$defs': rootSchema[r'$defs'],
        if (rootSchema.containsKey('definitions'))
          'definitions': rootSchema['definitions'],
      }).isValid;
      if (condValid && resolved['then'] is Map) {
        current = _fixValue(
          value: current,
          schemaNode: resolved['then'],
          rootSchema: rootSchema,
          fieldName: fieldName,
          index: index,
          activeRefs: activeRefs,
        );
      } else if (!condValid && resolved['else'] is Map) {
        current = _fixValue(
          value: current,
          schemaNode: resolved['else'],
          rootSchema: rootSchema,
          fieldName: fieldName,
          index: index,
          activeRefs: activeRefs,
        );
      }
    }

    return current;
  }

  static Map<String, Object?> _fixObject(
    Map rawMap, {
    required Map<String, Object?> schemaNode,
    required Map<String, Object?> rootSchema,
    required int index,
    required Set<String> activeRefs,
  }) {
    final map = <String, Object?>{
      for (final entry in rawMap.entries) entry.key.toString(): entry.value,
    };

    final props = schemaNode['properties'] is Map
        ? _asStringMap(schemaNode['properties'] as Map)
        : const <String, Object?>{};
    final patternProps = schemaNode['patternProperties'] is Map
        ? _asStringMap(schemaNode['patternProperties'] as Map)
        : const <String, Object?>{};
    final additionalProps = schemaNode['additionalProperties'];

    if (additionalProps == false) {
      final regexes = [
        for (final pat in patternProps.keys) RegExp(pat),
      ];
      map.removeWhere((key, _) {
        if (props.containsKey(key)) return false;
        return !regexes.any((r) => r.hasMatch(key));
      });
    }

    // Corrige les propriétés existantes.
    for (final key in map.keys.toList()) {
      if (props.containsKey(key)) {
        map[key] = _fixValue(
          value: map[key],
          schemaNode: props[key],
          rootSchema: rootSchema,
          fieldName: key,
          index: index,
          activeRefs: activeRefs,
        );
        continue;
      }
      var matchedPattern = false;
      for (final patEntry in patternProps.entries) {
        if (RegExp(patEntry.key).hasMatch(key)) {
          matchedPattern = true;
          map[key] = _fixValue(
            value: map[key],
            schemaNode: patEntry.value,
            rootSchema: rootSchema,
            fieldName: key,
            index: index,
            activeRefs: activeRefs,
          );
          break;
        }
      }
      if (!matchedPattern && additionalProps is Map) {
        map[key] = _fixValue(
          value: map[key],
          schemaNode: additionalProps,
          rootSchema: rootSchema,
          fieldName: key,
          index: index,
          activeRefs: activeRefs,
        );
      }
    }

    // Ajoute les propriétés requises manquantes.
    final requiredKeys = <String>[
      if (schemaNode['required'] is List)
        ...(schemaNode['required'] as List).whereType<String>(),
    ];
    for (final reqKey in requiredKeys) {
      if (!map.containsKey(reqKey)) {
        map[reqKey] = _buildDefaultValue(
          props[reqKey],
          rootSchema: rootSchema,
          fieldName: reqKey,
          index: index,
          activeRefs: activeRefs,
        );
      }
    }

    // dependentRequired
    if (schemaNode['dependentRequired'] is Map) {
      final depReq = schemaNode['dependentRequired'] as Map;
      for (final entry in depReq.entries) {
        final trigger = entry.key.toString();
        if (!map.containsKey(trigger) || entry.value is! List) continue;
        for (final reqKey in (entry.value as List).whereType<String>()) {
          if (!map.containsKey(reqKey)) {
            map[reqKey] = _buildDefaultValue(
              props[reqKey],
              rootSchema: rootSchema,
              fieldName: reqKey,
              index: index,
              activeRefs: activeRefs,
            );
          }
        }
      }
    }

    // maxProperties / minProperties
    final requiredSet = requiredKeys.toSet();
    final maxProps = schemaNode['maxProperties'] as int?;
    if (maxProps != null && map.length > maxProps) {
      final removable = map.keys.where((k) => !requiredSet.contains(k)).toList();
      for (final k in removable.reversed) {
        if (map.length <= maxProps) break;
        map.remove(k);
      }
    }
    final minProps = schemaNode['minProperties'] as int?;
    if (minProps != null && map.length < minProps) {
      for (final entry in props.entries) {
        if (map.length >= minProps) break;
        if (!map.containsKey(entry.key)) {
          map[entry.key] = _buildDefaultValue(
            entry.value,
            rootSchema: rootSchema,
            fieldName: entry.key,
            index: index,
            activeRefs: activeRefs,
          );
        }
      }
      var extraIndex = 1;
      while (map.length < minProps && additionalProps != false) {
        final key = 'prop_$extraIndex';
        extraIndex++;
        if (!map.containsKey(key)) {
          map[key] = _buildDefaultValue(
            additionalProps is Map ? additionalProps : null,
            rootSchema: rootSchema,
            fieldName: key,
            index: extraIndex,
            activeRefs: activeRefs,
          );
        }
      }
    }

    return map;
  }

  static List<Object?> _fixArray(
    List rawList, {
    required Map<String, Object?> schemaNode,
    required Map<String, Object?> rootSchema,
    required String fieldName,
    required Set<String> activeRefs,
  }) {
    final list = List<Object?>.from(rawList);
    final prefixItems = schemaNode['prefixItems'] is List
        ? schemaNode['prefixItems'] as List
        : null;
    final rawItems = schemaNode['items'];
    final tupleItems = rawItems is List ? rawItems : null;
    final singleItemSchema = rawItems is Map || rawItems is bool
        ? rawItems
        : null;
    final additionalItems = schemaNode['additionalItems'];

    Object? schemaForIndex(int idx) {
      if (prefixItems != null && idx < prefixItems.length) {
        return prefixItems[idx];
      }
      if (tupleItems != null) {
        if (idx < tupleItems.length) return tupleItems[idx];
        return additionalItems;
      }
      return singleItemSchema;
    }

    for (var i = 0; i < list.length; i++) {
      final itemSchema = schemaForIndex(i);
      if (itemSchema != null) {
        list[i] = _fixValue(
          value: list[i],
          schemaNode: itemSchema,
          rootSchema: rootSchema,
          fieldName: fieldName,
          index: i,
          activeRefs: activeRefs,
        );
      }
    }

    final minItems = schemaNode['minItems'] as int?;
    final maxItems = schemaNode['maxItems'] as int?;

    if (minItems != null && list.length < minItems) {
      final targetCount =
          (maxItems != null && maxItems < minItems) ? maxItems : minItems;
      for (var i = list.length; i < targetCount; i++) {
        final itemSchema = schemaForIndex(i);
        if (itemSchema is Map && itemSchema.isNotEmpty) {
          list.add(
            _buildDefaultValue(
              itemSchema,
              rootSchema: rootSchema,
              fieldName: fieldName,
              index: i,
              activeRefs: activeRefs,
            ),
          );
        } else if (list.isNotEmpty) {
          list.add(_deepClone(list.last));
        } else {
          list.add(
            _buildDefaultValue(
              itemSchema,
              rootSchema: rootSchema,
              fieldName: fieldName,
              index: i,
              activeRefs: activeRefs,
            ),
          );
        }
      }
    }

    if (maxItems != null && list.length > maxItems) {
      list.removeRange(maxItems < 0 ? 0 : maxItems, list.length);
    }

    if (schemaNode['uniqueItems'] == true) {
      _ensureUniqueItems(
        list,
        schemaForIndex: schemaForIndex,
        rootSchema: rootSchema,
        fieldName: fieldName,
        activeRefs: activeRefs,
      );
    }

    if (schemaNode['contains'] is Map) {
      final containsSchema = _asStringMap(schemaNode['contains'] as Map);
      final wrappedContains = {
        ...containsSchema,
        if (rootSchema.containsKey(r'$defs')) r'$defs': rootSchema[r'$defs'],
        if (rootSchema.containsKey('definitions'))
          'definitions': rootSchema['definitions'],
      };
      final hasMatch = list.any(
        (item) => JsonSchemaValidator.validate(item, wrappedContains).isValid,
      );
      if (!hasMatch) {
        final tupleLen = prefixItems?.length ?? tupleItems?.length ?? 0;
        final built = _buildDefaultValue(
          containsSchema,
          rootSchema: rootSchema,
          fieldName: fieldName,
          index: list.length,
          activeRefs: activeRefs,
        );
        if (list.length > tupleLen) {
          list[list.length - 1] = built;
        } else if (maxItems == null || list.length < maxItems) {
          list.add(built);
        }
      }
    }

    return list;
  }

  static void _ensureUniqueItems(
    List<Object?> list, {
    required Object? Function(int index) schemaForIndex,
    required Map<String, Object?> rootSchema,
    required String fieldName,
    required Set<String> activeRefs,
  }) {
    for (var i = 0; i < list.length; i++) {
      var isDup = false;
      for (var prev = 0; prev < i; prev++) {
        if (_deepEquals(list[prev], list[i])) {
          isDup = true;
          break;
        }
      }
      if (!isDup) continue;

      final itemSchema = schemaForIndex(i);
      for (var attempt = 1; attempt <= 64; attempt++) {
        final candidate = _mutateForUniqueness(
          list[i],
          schemaNode: itemSchema,
          rootSchema: rootSchema,
          fieldName: fieldName,
          salt: i + attempt * 10,
          activeRefs: activeRefs,
        );
        final stillDup = [
          for (var prev = 0; prev < i; prev++) list[prev],
        ].any((other) => _deepEquals(other, candidate));
        if (!stillDup) {
          list[i] = candidate;
          break;
        }
      }
    }
  }

  static Object? _mutateForUniqueness(
    Object? current, {
    required Object? schemaNode,
    required Map<String, Object?> rootSchema,
    required String fieldName,
    required int salt,
    required Set<String> activeRefs,
  }) {
    if (schemaNode is Map) {
      final candidate = _buildDefaultValue(
        schemaNode,
        rootSchema: rootSchema,
        fieldName: fieldName,
        index: salt,
        activeRefs: activeRefs,
      );
      if (!_deepEquals(candidate, current)) return candidate;
    }
    if (current is String) return '${current}_$salt';
    if (current is int) return current + salt;
    if (current is num) return current + salt;
    if (current is Map) {
      final copy = Map<String, Object?>.from(_deepClone(current) as Map);
      for (final entry in copy.entries) {
        if (entry.value is String || entry.value is num) {
          copy[entry.key] = entry.value is String
              ? '${entry.value}_$salt'
              : (entry.value as num) + salt;
          return copy;
        }
      }
      copy['_index'] = salt;
      return copy;
    }
    return current;
  }

  static String _fixString(
    String value, {
    required Map<String, Object?> schemaNode,
    required String fieldName,
    required int index,
  }) {
    var result = value;

    final format = schemaNode['format'] as String?;
    if (format != null && !_matchesFormat(result, format)) {
      result = _sampleForFormat(format, index: index);
    }

    final xMask = schemaNode['x-mask'] as String?;
    if (xMask != null && xMask.isNotEmpty) {
      final pattern = schemaNode['pattern'] as String?;
      final matchesPattern =
          pattern == null || RegExp(pattern).hasMatch(result);
      if (!matchesPattern || result.isEmpty) {
        try {
          PatternMask.validatePattern(xMask);
          final maskModel = PatternMask(xMask);
          final explicitInclude = schemaNode['x-maskIncludeLiterals'];
          final includeLiterals = explicitInclude is bool
              ? explicitInclude
              : (JsonSchemaFieldResolver.inferMaskIncludeLiteralsFromSchemaNode(
                      mask: xMask,
                      node: schemaNode,
                    ) ??
                    true);
          result = maskModel.buildSample(
            index: index,
            includeLiterals: includeLiterals,
          );
        } on FormatException {
          // Masque invalide : repli ci-dessous.
        }
      }
    }

    final pattern = schemaNode['pattern'] as String?;
    if (pattern != null) {
      final regex = RegExp(pattern);
      if (!regex.hasMatch(result)) {
        result = _repairStringForPattern(
          result,
          regex: regex,
          schemaNode: schemaNode,
          fieldName: fieldName,
          index: index,
        );
      }
    }

    final minLength = schemaNode['minLength'] as int?;
    final maxLength = schemaNode['maxLength'] as int?;
    if (minLength != null && result.runes.length < minLength) {
      if (result.isEmpty) {
        result = 'exemple_${fieldName}_$index';
      }
      while (result.runes.length < minLength) {
        result = '${result}x';
      }
    }
    if (maxLength != null && result.runes.length > maxLength) {
      final runes = result.runes.take(maxLength).toList();
      result = String.fromCharCodes(runes);
    }

    return result;
  }

  static String _repairStringForPattern(
    String current, {
    required RegExp regex,
    required Map<String, Object?> schemaNode,
    required String fieldName,
    required int index,
  }) {
    final candidates = <String>[
      if (schemaNode['default'] is String) schemaNode['default'] as String,
      if (schemaNode['examples'] is List)
        for (final ex in schemaNode['examples'] as List)
          if (ex is String) ex,
      current.trim(),
      current.toUpperCase(),
      current.toLowerCase(),
      current.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9_-]+'), '-'),
      '${fieldName.toUpperCase()}-${(index + 1).toString().padLeft(3, '0')}',
      '${fieldName.toLowerCase()}_${(index + 1).toString().padLeft(3, '0')}',
      'CODE-${(index + 1).toString().padLeft(3, '0')}',
      (index + 1).toString().padLeft(4, '0'),
      'ABC',
      'abc',
    ];
    for (final candidate in candidates) {
      if (candidate.isNotEmpty && regex.hasMatch(candidate)) {
        return candidate;
      }
    }
    return current;
  }

  static num _fixNumber(
    num value, {
    required Map<String, Object?> schemaNode,
    required bool preferInteger,
    required int index,
  }) {
    var result = value;
    final isIntTarget = preferInteger || schemaNode['type'] == 'integer';

    final minRaw = schemaNode['minimum'] as num?;
    final exMinBool = schemaNode['exclusiveMinimum'] == true;
    final exMinNum = schemaNode['exclusiveMinimum'] is num
        ? schemaNode['exclusiveMinimum'] as num
        : null;
    final maxRaw = schemaNode['maximum'] as num?;
    final exMaxBool = schemaNode['exclusiveMaximum'] == true;
    final exMaxNum = schemaNode['exclusiveMaximum'] is num
        ? schemaNode['exclusiveMaximum'] as num
        : null;
    final step = schemaNode['multipleOf'] as num?;

    num? lowBound;
    if (minRaw != null) {
      lowBound = exMinBool
          ? (isIntTarget ? minRaw.floor() + 1 : minRaw + (step ?? 0.01))
          : minRaw;
    }
    if (exMinNum != null) {
      final b = isIntTarget ? exMinNum.floor() + 1 : exMinNum + (step ?? 0.01);
      lowBound = lowBound == null ? b : (b > lowBound ? b : lowBound);
    }

    num? highBound;
    if (maxRaw != null) {
      highBound = exMaxBool
          ? (isIntTarget ? maxRaw.ceil() - 1 : maxRaw - (step ?? 0.01))
          : maxRaw;
    }
    if (exMaxNum != null) {
      final b = isIntTarget ? exMaxNum.ceil() - 1 : exMaxNum - (step ?? 0.01);
      highBound = highBound == null ? b : (b < highBound ? b : highBound);
    }

    if (lowBound != null && result < lowBound) {
      result = lowBound + (isIntTarget ? index : 0);
    }
    if (highBound != null && result > highBound) {
      result = highBound;
      if (lowBound != null && result < lowBound) {
        result = lowBound;
      }
    }

    if (step != null && step > 0) {
      final k = (result / step).round();
      var aligned = k * step;
      if (lowBound != null && aligned < lowBound) {
        aligned = ((lowBound / step).ceil()) * step;
      }
      if (highBound != null && aligned > highBound) {
        aligned = ((highBound / step).floor()) * step;
      }
      result = aligned;
    }

    if (isIntTarget) {
      return result.round();
    }
    return result;
  }

  static Object? _coerceOrBuildForTypes(
    Object? current, {
    required List<String> allowedTypes,
    required Map<String, Object?> schemaNode,
    required Map<String, Object?> rootSchema,
    required String fieldName,
    required int index,
    required Set<String> activeRefs,
  }) {
    for (final t in allowedTypes) {
      switch (t) {
        case 'string':
          if (current is num || current is bool) {
            return _fixString(
              current.toString(),
              schemaNode: schemaNode,
              fieldName: fieldName,
              index: index,
            );
          }
        case 'integer':
          if (current is num) {
            return _fixNumber(
              current.round(),
              schemaNode: schemaNode,
              preferInteger: true,
              index: index,
            );
          }
          if (current is String) {
            final parsed = int.tryParse(current.trim());
            if (parsed != null) {
              return _fixNumber(
                parsed,
                schemaNode: schemaNode,
                preferInteger: true,
                index: index,
              );
            }
          }
        case 'number':
          if (current is String) {
            final parsed = double.tryParse(current.trim().replaceAll(',', '.'));
            if (parsed != null && parsed.isFinite) {
              return _fixNumber(
                parsed,
                schemaNode: schemaNode,
                preferInteger: false,
                index: index,
              );
            }
          }
        case 'boolean':
          if (current is String) {
            final low = current.trim().toLowerCase();
            if (low == 'true') return true;
            if (low == 'false') return false;
          }
      }
    }
    return _buildDefaultValue(
      schemaNode,
      rootSchema: rootSchema,
      fieldName: fieldName,
      index: index,
      activeRefs: activeRefs,
    );
  }

  static Object? _buildDefaultValue(
    Object? schemaNode, {
    required Map<String, Object?> rootSchema,
    required String fieldName,
    required int index,
    required Set<String> activeRefs,
  }) {
    if (schemaNode is! Map) {
      return 'exemple_${fieldName}_${index + 1}';
    }

    final resolved = _resolveRef(schemaNode, rootSchema, activeRefs);

    if (resolved.containsKey('const')) {
      return _deepClone(resolved['const']);
    }
    if (resolved['enum'] is List && (resolved['enum'] as List).isNotEmpty) {
      final allowed = resolved['enum'] as List;
      return _deepClone(allowed[index % allowed.length]);
    }
    if (resolved.containsKey('default')) {
      return _fixValue(
        value: _deepClone(resolved['default']),
        schemaNode: resolved,
        rootSchema: rootSchema,
        fieldName: fieldName,
        index: index,
        activeRefs: activeRefs,
      );
    }
    if (resolved['examples'] is List &&
        (resolved['examples'] as List).isNotEmpty) {
      final examples = resolved['examples'] as List;
      final candidate = _deepClone(examples[index % examples.length]);
      return _fixValue(
        value: candidate,
        schemaNode: resolved,
        rootSchema: rootSchema,
        fieldName: fieldName,
        index: index,
        activeRefs: activeRefs,
      );
    }

    if (resolved['allOf'] is List && (resolved['allOf'] as List).isNotEmpty) {
      var built = _buildDefaultValue(
        (resolved['allOf'] as List).first,
        rootSchema: rootSchema,
        fieldName: fieldName,
        index: index,
        activeRefs: activeRefs,
      );
      for (final branch in (resolved['allOf'] as List).skip(1)) {
        built = _fixValue(
          value: built,
          schemaNode: branch,
          rootSchema: rootSchema,
          fieldName: fieldName,
          index: index,
          activeRefs: activeRefs,
        );
      }
      return built;
    }

    for (final comboKey in const ['oneOf', 'anyOf']) {
      if (resolved[comboKey] is List &&
          (resolved[comboKey] as List).isNotEmpty) {
        final branches = resolved[comboKey] as List;
        final preferred = branches.firstWhere(
          (b) => b is Map && b['type'] != 'null',
          orElse: () => branches.first,
        );
        return _buildDefaultValue(
          preferred,
          rootSchema: rootSchema,
          fieldName: fieldName,
          index: index,
          activeRefs: activeRefs,
        );
      }
    }

    final allowed = _allowedTypes(resolved);
    final primary = allowed.firstWhere(
      (t) => t != 'null',
      orElse: () => allowed.isNotEmpty
          ? allowed.first
          : (resolved.containsKey('properties')
                ? 'object'
                : (resolved.containsKey('items') ||
                          resolved.containsKey('minItems')
                      ? 'array'
                      : 'string')),
    );

    switch (primary) {
      case 'null':
        return null;
      case 'boolean':
        return index.isEven;
      case 'integer':
        final baseInt = (resolved['minimum'] as num?)?.ceil() ??
            (resolved['exclusiveMinimum'] is num
                ? (resolved['exclusiveMinimum'] as num).floor() + 1
                : 1);
        return _fixNumber(
          baseInt + index,
          schemaNode: resolved,
          preferInteger: true,
          index: index,
        );
      case 'number':
        final baseNum = (resolved['minimum'] as num?)?.toDouble() ??
            (resolved['exclusiveMinimum'] is num
                ? (resolved['exclusiveMinimum'] as num).toDouble() + 1.0
                : 10.0);
        return _fixNumber(
          baseNum + index,
          schemaNode: resolved,
          preferInteger: false,
          index: index,
        );
      case 'array':
        return _fixArray(
          const <Object?>[],
          schemaNode: resolved,
          rootSchema: rootSchema,
          fieldName: fieldName,
          activeRefs: activeRefs,
        );
      case 'object':
        return _fixObject(
          const <String, Object?>{},
          schemaNode: resolved,
          rootSchema: rootSchema,
          index: index,
          activeRefs: activeRefs,
        );
      case 'string':
      default:
        final format = resolved['format'] as String?;
        final initial = format != null
            ? _sampleForFormat(format, index: index)
            : 'Exemple $fieldName ${index + 1}';
        return _fixString(
          initial,
          schemaNode: resolved,
          fieldName: fieldName,
          index: index,
        );
    }
  }

  static Map<String, Object?> _resolveRef(
    Map rawNode,
    Map<String, Object?> rootSchema,
    Set<String> activeRefs,
  ) {
    final node = _asStringMap(rawNode);
    final ref = node[r'$ref'];
    if (ref is! String || !activeRefs.add(ref)) {
      return node;
    }
    try {
      final target = _resolveLocalRef(rootSchema, ref);
      if (target is! Map) return node;
      final resolvedTarget = _resolveRef(target, rootSchema, activeRefs);
      if (node.length == 1) return resolvedTarget;
      return <String, Object?>{
        ...resolvedTarget,
        for (final entry in node.entries)
          if (entry.key != r'$ref') entry.key: entry.value,
      };
    } finally {
      activeRefs.remove(ref);
    }
  }

  static Object? _resolveLocalRef(Map<String, Object?> rootSchema, String ref) {
    if (ref == '#') return rootSchema;
    if (!ref.startsWith('#/')) return null;
    final segments = ref
        .substring(2)
        .split('/')
        .map((t) => t.replaceAll('~1', '/').replaceAll('~0', '~'));
    Object? current = rootSchema;
    for (final segment in segments) {
      if (current is Map && current.containsKey(segment)) {
        current = current[segment];
      } else if (current is List) {
        final idx = int.tryParse(segment);
        if (idx == null || idx < 0 || idx >= current.length) return null;
        current = current[idx];
      } else {
        return null;
      }
    }
    return current;
  }

  static List<String> _allowedTypes(Map<String, Object?> schemaNode) {
    final raw = schemaNode['type'];
    if (raw is String) return <String>[raw];
    if (raw is List) return raw.whereType<String>().toList();
    return const <String>[];
  }

  static bool _matchesType(Object? value, String type) => switch (type) {
    'object' => value is Map,
    'array' => value is List,
    'string' => value is String,
    'integer' =>
      value is int || (value is num && value.isFinite && value % 1 == 0),
    'number' => value is num && value.isFinite,
    'boolean' => value is bool,
    'null' => value == null,
    _ => false,
  };

  static bool _matchesFormat(String value, String format) => switch (format) {
    'uuid' => _uuidPattern.hasMatch(value),
    'email' => _emailPattern.hasMatch(value),
    'date' => _datePattern.hasMatch(value),
    'time' => _timePattern.hasMatch(value),
    'date-time' => _dateTimePattern.hasMatch(value),
    'ipv4' => _ipv4Pattern.hasMatch(value),
    'hostname' => _hostnamePattern.hasMatch(value),
    'uri' || 'url' =>
      Uri.tryParse(value) != null && Uri.tryParse(value)!.hasScheme,
    _ => true,
  };

  static String _sampleForFormat(String format, {required int index}) =>
      switch (format) {
        'uuid' =>
          '00000000-0000-4000-8000-${(index + 1).toString().padLeft(12, '0')}',
        'email' => index == 0 ? 'exemple@domaine.fr' : 'exemple$index@domaine.fr',
        'date' => '2026-01-${(15 + (index % 14)).toString().padLeft(2, '0')}',
        'time' => '10:${(15 + (index % 45)).toString().padLeft(2, '0')}:00Z',
        'date-time' =>
          '2026-01-${(15 + (index % 14)).toString().padLeft(2, '0')}T10:30:00Z',
        'ipv4' => '192.168.1.${1 + (index % 250)}',
        'hostname' => index == 0 ? 'exemple.fr' : 'service-$index.exemple.fr',
        'uri' || 'url' =>
          index == 0 ? 'https://exemple.fr' : 'https://exemple.fr/items/$index',
        _ => 'exemple_${index + 1}',
      };

  static Map<String, Object?> _asStringMap(Map raw) => <String, Object?>{
    for (final entry in raw.entries) entry.key.toString(): entry.value,
  };

  static Object? _deepClone(Object? value) {
    if (value is Map) {
      return <String, Object?>{
        for (final entry in value.entries)
          entry.key.toString(): _deepClone(entry.value),
      };
    }
    if (value is List) {
      return <Object?>[for (final item in value) _deepClone(item)];
    }
    return value;
  }

  static bool _deepEquals(Object? a, Object? b) {
    if (identical(a, b)) return true;
    if (a is num && b is num) return a == b;
    if (a is Map && b is Map) {
      if (a.length != b.length) return false;
      for (final entry in a.entries) {
        if (!b.containsKey(entry.key) ||
            !_deepEquals(entry.value, b[entry.key])) {
          return false;
        }
      }
      return true;
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!_deepEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }
}
