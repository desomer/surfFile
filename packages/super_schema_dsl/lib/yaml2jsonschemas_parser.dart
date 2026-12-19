/// Parser du DSL YAML « JSON Schemas Light », orienté humain.
///
/// Chaque clé de premier niveau définit un type nommé (`User:`, `Page:`…) ;
/// ses clés sont des champs. Règles d'un champ :
///
/// | Syntaxe                      | Nœud produit                               |
/// |------------------------------|--------------------------------------------|
/// | `string`, `int`, `uuid`…     | type primitif                              |
/// | `string!`                    | `properties.required = true`               |
/// | `string?`                    | `properties.nullable = true`               |
/// | `T = valeur`                 | `properties.default = valeur`              |
/// | `string(enum)`, `int(enum)`  | énumération typée, `properties.enum = []`  |
/// | `enum(a, b, c)`              | type `enum`, `properties.enum = [a, b, c]` |
/// | `User`                       | référence à une définition                 |
/// | `users[]: User`, `User[]`    | `properties.array = true`                  |
/// | `json`                       | structure libre                            |
/// | `A \| B`                     | type `union`, une alternative par enfant   |
/// | `A \| null`, `A?`            | `properties.nullable = true`               |
/// | `oneOf:` / `anyOf:` / `allOf:` | type de la composition, un enfant par alternative |
/// | sous-objet YAML              | type `object`, un enfant par champ         |
/// | `when field == value:`       | type `when`, champs conditionnels enfants |
/// | `METHOD /path:`              | type `endpoint`, `properties.method`, `properties.path` |
/// | `QUERY name(a:id!): Type?`   | type `endpoint` GraphQL (`protocol: graphql`, `args`, `returns`) |
/// | `interface Node:` / `input X:` / `type A implements Node:` | `properties.kind`, `properties.implements` |
///
/// Un bloc `when` appartient à un objet et référence un champ du même objet.
/// `properties.condition` contient `field`, `operator` (`==`) et `value`
/// (scalaire YAML : texte, nombre, booléen ou null). La condition décrit le
/// schéma ; elle n'est pas évaluée sur des données par ce parser.
///
/// Les valeurs d'une énumération `string(enum)` sont laissées vides pour être
/// saisies plus tard (IHM) ; [mergeProperties] les conserve lors d'un patch.
library;

import 'package:shortid/shortid.dart';
import 'package:yaml/yaml.dart';

import 'json_browser.dart';

/// Convertit le DSL YAML en arbre de [JsonNode] (un nœud racine par
/// définition), réutilisable dans un [JsonModel].
class Yaml2JsonSchemasParser {
  /// [externalTypes] déclare des types de référence fournis par l'application.
  Yaml2JsonSchemasParser({String Function()? generateId, Set<String> externalTypes = const {}})
    : _externalTypes = Set.unmodifiable(externalTypes),
      _generateId = generateId ?? shortid.generate;

  /// Types primitifs reconnus.
  static const primitives = {
    'string',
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
    'email',
    'url',
    'uri',
    'date',
    'datetime',
    'time',
    'json',
    'any',
    'null',
  };

  static const _numeric = {
    'int',
    'integer',
    'number',
    'float',
    'double',
    'decimal',
  };

  /// Clés YAML de composition, devenant le type du nœud.
  static const compositions = {'oneOf', 'anyOf', 'allOf'};

  static const objectType = 'object';
  static const unionType = 'union';
  static const enumType = 'enum';
  static const whenType = 'when';
  static const endpointType = 'endpoint';

  /// Propriétés dérivées du DSL ; les autres viennent de l'IHM.
  static const dslProperties = {
    'required',
    'nullable',
    'array',
    'enum',
    'condition',
    'default',
    'method',
    'path',
    'protocol',
    'args',
    'returns',
    'kind',
    'implements',
  };

  static final _endpointPattern = RegExp(
    r'^(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS)\s+(/[^\s]*)$',
    caseSensitive: false,
  );
  static final _asyncEndpointPattern = RegExp(
    r'^(SUBSCRIBE|PUBLISH|RECEIVE|SEND)\s+([^\s]+)$',
    caseSensitive: false,
  );
  static final _graphqlEndpointPattern = RegExp(
    r'^(QUERY|MUTATION|SUBSCRIPTION)\s+([A-Za-z_][A-Za-z0-9_]*)(?:\s*\(([^)]*)\))?$',
    caseSensitive: false,
  );
  static final _typedDefinitionPattern = RegExp(
    r'^(?:(interface|input|type)\s+)?([A-Za-z_][\w-]*)(?:\s+implements\s+([A-Za-z_][\w-]*(?:\s*[,&]\s*[A-Za-z_][\w-]*)*))?$',
  );
  static final _whenPrefix = RegExp(r'^when(?:\s|$)');
  static final _whenPattern = RegExp(r'^when\s+([A-Za-z_][\w-]*)\s*==\s*(.+)$');
  static final _keyPattern = RegExp(
    r'^([A-Za-z_][\w-]*|[1-5](?:\d{2}|[xX]{2}))(\[\])?([!?]{1,2})?$',
  );
  static final _termPattern = RegExp(
    r'^([A-Za-z_]\w*)\s*(?:\((.*)\))?\s*(\[\])?\s*([!?]{1,2})?$',
  );

  final String Function() _generateId;
  final Set<String> _externalTypes;
  final Set<String> _ids = {};
  Set<String> _definitions = const {};

  /// Nœuds racines (un par définition) du schéma [yaml].
  ///
  /// Lève une [FormatException] (avec le chemin fautif) si le YAML ou le DSL
  /// est invalide, ou si un type référencé n'est pas défini.
  List<JsonNode> parse(String yaml) => _parse(yaml).nodes;

  /// Crée un [JsonModel] nommé [name] à partir du schéma [yaml].
  JsonModel model(String name, String yaml) {
    final result = _parse(yaml);
    return JsonModel(
      name: name,
      json: result.document,
      nodes: result.nodes,
      generateId: _generateId,
    );
  }

  /// Applique le schéma [yaml] à [model] en conservant au maximum les ID
  /// et les propriétés saisies dans l'IHM. En cas d'erreur, [model] reste
  /// inchangé.
  void patch(JsonModel model, String yaml) {
    final result = _parse(yaml);
    model.patchNodes(result.document, result.nodes, merge: mergeProperties);
  }

  /// Propriétés d'un nœud retrouvé : celles de l'IHM sont conservées, celles
  /// du DSL ([dslProperties]) recalculées. Les valeurs d'une énumération
  /// laissées vides par le DSL (`string(enum)`) gardent celles déjà saisies si
  /// le type n'a pas changé.
  static Map<String, Object?> mergeProperties(JsonNode old, JsonNode fresh) {
    final merged = <String, Object?>{
      for (final entry in old.properties.entries)
        if (!dslProperties.contains(entry.key)) entry.key: entry.value,
      ...fresh.properties,
    };
    final oldEnum = old.properties['enum'];
    final freshEnum = fresh.properties['enum'];
    if (freshEnum is List &&
        freshEnum.isEmpty &&
        oldEnum is List &&
        oldEnum.isNotEmpty &&
        old.type == fresh.type) {
      merged['enum'] = List<Object?>.of(oldEnum);
    }
    return merged;
  }

  ({Object? document, List<JsonNode> nodes}) _parse(String yaml) {
    final Object? document;
    try {
      document = _plain(loadYaml(yaml));
    } on YamlException catch (error) {
      throw FormatException(error.toString());
    }
    if (document == null) return (document: null, nodes: const []);
    if (document is! Map<String, Object?>) {
      throw const FormatException(
        'Le schéma doit être un objet YAML de définitions (Nom: …).',
      );
    }
    _ids.clear();
    _definitions = {};
    for (final key in document.keys) {
      final trimmed = key.trim();
      if (_endpointPattern.hasMatch(trimmed) ||
          _asyncEndpointPattern.hasMatch(trimmed) ||
          _graphqlEndpointPattern.hasMatch(trimmed)) {
        continue;
      }
      final typedHeader = _parseTypedDefinitionHeader(trimmed);
      final String name;
      if (typedHeader != null) {
        if (typedHeader.kind == 'input' && typedHeader.implements.isNotEmpty) {
          throw FormatException(
            '$key : un type input ne peut pas implémenter d’interface.',
          );
        }
        name = typedHeader.name;
      } else {
        name = _key(key, key).name;
      }
      if (primitives.contains(name) ||
          compositions.contains(name) ||
          {objectType, unionType, enumType, whenType, endpointType}.contains(name)) {
        throw FormatException('$key : nom de définition réservé.');
      }
      _definitions.add(name);
    }
    final nodes = [
      for (final entry in document.entries)
        _field(entry.key, entry.value, null),
    ];
    for (final node in _walk(nodes)) {
      if (!_isKnown(node.type)) {
        throw FormatException('${node.path} : type inconnu « ${node.type} ».');
      }
      final impls = node.properties['implements'];
      if (impls is List) {
        for (final iface in impls) {
          final ifaceName = '$iface';
          if (!_definitions.contains(ifaceName) &&
              !_externalTypes.contains(ifaceName)) {
            throw FormatException(
              '${node.path} : interface inconnue « $ifaceName ».',
            );
          }
        }
      }
      if (node.type == whenType) {
        final condition = node.properties['condition'];
        final parent = node.parent;
        if (condition is! Map<String, Object?> || parent == null) {
          throw FormatException(
            '${node.path} : when attend un bloc conditionnel.',
          );
        }
        if (!parent.children.any(
          (sibling) =>
              sibling.name == condition['field'] && sibling.type != whenType,
        )) {
          throw FormatException(
            '${node.path} : champ de condition inconnu « ${condition['field']} ».',
          );
        }
      }
    }
    return (document: document, nodes: nodes);
  }

  bool _isKnown(String type) =>
      primitives.contains(type) ||
      compositions.contains(type) ||
      type == objectType ||
      type == unionType ||
      type == enumType ||
      type == whenType ||
      type == endpointType ||
      _externalTypes.contains(type) ||
      _definitions.contains(type);

  static Iterable<JsonNode> _walk(List<JsonNode> nodes) sync* {
    for (final node in nodes) {
      yield node;
      yield* _walk(node.children);
    }
  }

  ({String name, bool array, bool required, bool nullable}) _key(
    String raw,
    String where,
  ) {
    final match = _keyPattern.firstMatch(raw.trim());
    if (match == null) {
      throw FormatException('$where : nom de champ invalide « $raw ».');
    }
    final modifiers = match[3] ?? '';
    return (
      name: match[1]!,
      array: match[2] != null,
      required: modifiers.contains('!'),
      nullable: modifiers.contains('?'),
    );
  }

  static String _location(JsonNode? parent, String name) {
    if (parent == null) return name;
    return name.startsWith('[')
        ? '${parent.path}$name'
        : '${parent.path}.$name';
  }

  JsonNode _field(String rawKey, Object? value, JsonNode? parent) {
    final trimmedKey = rawKey.trim();
    if (_whenPrefix.hasMatch(trimmedKey)) {
      return _when(trimmedKey, value, parent);
    }
    if (parent == null || parent.type == objectType) {
      final restMatch = _endpointPattern.firstMatch(trimmedKey);
      if (restMatch != null) {
        return _endpoint(trimmedKey, restMatch, value, parent);
      }
      final asyncMatch = _asyncEndpointPattern.firstMatch(trimmedKey);
      if (asyncMatch != null) {
        return _endpoint(
          trimmedKey,
          asyncMatch,
          value,
          parent,
          protocol: 'asyncapi',
        );
      }
      final graphqlMatch = _graphqlEndpointPattern.firstMatch(trimmedKey);
      if (graphqlMatch != null) {
        return _graphqlEndpoint(trimmedKey, graphqlMatch, value, parent);
      }
    }
    if (parent == null) {
      final typedHeader = _parseTypedDefinitionHeader(trimmedKey);
      if (typedHeader != null) {
        final mapValue = (value is Map<String, Object?>)
            ? value
            : (value == null ? const <String, Object?>{} : null);
        if (mapValue == null) {
          throw FormatException(
            '$trimmedKey : une définition ${typedHeader.kind ?? 'type'} attend un objet de champs.',
          );
        }
        final node = _object(typedHeader.name, mapValue, null);
        if (typedHeader.kind != null) {
          node.properties['kind'] = typedHeader.kind;
        }
        if (typedHeader.implements.isNotEmpty) {
          node.properties['implements'] = List<String>.of(
            typedHeader.implements,
          );
        }
        return node;
      }
    }
    final key = _key(rawKey, _location(parent, rawKey));
    final node = _typed(key.name, value, parent);
    if (key.array) node.properties['array'] = true;
    if (key.required) node.properties['required'] = true;
    if (key.nullable) node.properties['nullable'] = true;
    return node;
  }

  static ({String? kind, String name, List<String> implements})?
  _parseTypedDefinitionHeader(String trimmedKey) {
    final match = _typedDefinitionPattern.firstMatch(trimmedKey);
    if (match == null) return null;
    final kind = match[1];
    final implRaw = match[3];
    if (kind == null && implRaw == null) return null;
    final name = match[2]!;
    final impls = <String>[];
    if (implRaw != null && implRaw.trim().isNotEmpty) {
      final seen = <String>{};
      for (final raw in implRaw.split(RegExp(r'\s*[,&]\s*'))) {
        final item = raw.trim();
        if (item.isNotEmpty && seen.add(item)) {
          impls.add(item);
        }
      }
    }
    return (kind: kind, name: name, implements: impls);
  }

  JsonNode _graphqlEndpoint(
    String name,
    Match match,
    Object? value,
    JsonNode? parent,
  ) {
    final method = match[1]!.toUpperCase();
    final opName = match[2]!;
    final rawArgs = match[3];

    final Map<String, Object?> mapValue;
    String? returnType;
    if (value is Map<String, Object?>) {
      mapValue = value;
    } else if (value == null) {
      mapValue = const <String, Object?>{};
    } else if (value is String) {
      mapValue = const <String, Object?>{};
      final trimmedReturn = value.trim();
      if (trimmedReturn.isNotEmpty) {
        _validateReturnTypeSyntax(trimmedReturn, name);
        returnType = trimmedReturn;
      }
    } else {
      throw FormatException(
        '$name : une opération GraphQL attend un objet de sections ou un type de retour.',
      );
    }

    final parsedArgs = rawArgs == null
        ? const <ParsedUrlParam>[]
        : _parseGraphQlArgs(rawArgs, name);

    final node = _object(name, mapValue, parent, type: endpointType);
    node.properties['method'] = method;
    node.properties['path'] = opName;
    node.properties['protocol'] = 'graphql';
    if (parsedArgs.isNotEmpty) {
      node.properties['args'] = [
        for (final arg in parsedArgs)
          <String, Object?>{'name': arg.name, 'type': arg.typeExpression},
      ];
    }
    if (returnType != null) {
      node.properties['returns'] = returnType;
    }
    return node;
  }

  static void _validateReturnTypeSyntax(String returnType, String where) {
    var expr = returnType.trim();
    while (expr.endsWith('!') || expr.endsWith('?')) {
      expr = expr.substring(0, expr.length - 1).trimRight();
    }
    final parts = _split(expr, '|');
    if (parts.isEmpty || parts.any((part) => part.isEmpty)) {
      throw FormatException(
        '$where : type de retour GraphQL invalide « $returnType ».',
      );
    }
    for (final part in parts) {
      if (part == 'null' && parts.length > 1) continue;
      if (!_termPattern.hasMatch(part)) {
        throw FormatException(
          '$where : type de retour GraphQL invalide « $returnType ».',
        );
      }
    }
  }

  JsonNode _endpoint(
    String name,
    Match match,
    Object? value,
    JsonNode? parent, {
    String? protocol,
  }) {
    final method = match[1]!.toUpperCase();
    final path = match[2]!;
    final mapValue = (value is Map<String, Object?>)
        ? value
        : (value == null ? const <String, Object?>{} : null);
    if (mapValue == null) {
      throw FormatException(
        '$name : un endpoint attend un objet de sections (params, query, body, response…).',
      );
    }
    final node = _object(name, mapValue, parent, type: endpointType);
    node.properties['method'] = method;
    node.properties['path'] = path;
    if (protocol != null) {
      node.properties['protocol'] = protocol;
    }
    return node;
  }

  JsonNode _when(String name, Object? value, JsonNode? parent) {
    final where = _location(parent, name);
    final match = _whenPattern.firstMatch(name);
    if (parent == null || match == null) {
      throw FormatException(
        '$where : condition attendue : when champ == valeur.',
      );
    }
    if (value is! Map<String, Object?> || value.isEmpty) {
      throw FormatException(
        '$where : when attend un objet de champs non vide.',
      );
    }
    final literal = match[2]!.trim();
    final Object? expected;
    try {
      expected = loadYaml(literal);
    } on YamlException catch (error) {
      throw FormatException('$where : valeur de condition invalide : $error');
    }
    final quoted = literal.startsWith('"') || literal.startsWith("'");
    if ((expected != null &&
            expected is! String &&
            expected is! num &&
            expected is! bool) ||
        (expected is String &&
            !quoted &&
            !RegExp(r'^[A-Za-z_][\w-]*$').hasMatch(literal))) {
      throw FormatException(
        '$where : la condition attend une valeur scalaire.',
      );
    }
    final node = _object(name, value, parent, type: whenType);
    node.properties['condition'] = <String, Object?>{
      'field': match[1]!,
      'operator': '==',
      'value': expected,
    };
    return node;
  }

  JsonNode _object(
    String name,
    Map<String, Object?> value,
    JsonNode? parent, {
    String type = objectType,
  }) {
    final node = _node(name, type, value, parent);
    node.children.addAll([
      for (final entry in value.entries) _field(entry.key, entry.value, node),
    ]);
    return node;
  }

  /// Nœud d'une valeur YAML : expression, objet ou composition.
  JsonNode _typed(String name, Object? value, JsonNode? parent) {
    final where = _location(parent, name);
    switch (value) {
      case null:
        return _expression(name, 'null', parent);
      case String():
        return _expression(name, value, parent);
      case Map<String, Object?>():
        final kinds = value.keys.where(compositions.contains).toList();
        if (kinds.isEmpty) {
          return _object(name, value, parent);
        }
        if (value.length != 1) {
          throw FormatException(
            '$where : ${kinds.first} doit être la seule clé de l’objet.',
          );
        }
        return _composition(name, kinds.single, value, parent);
      case List():
        throw FormatException(
          '$where : liste inattendue, utilisez oneOf, anyOf ou allOf.',
        );
      default:
        throw FormatException('$where : type attendu, « $value » trouvé.');
    }
  }

  JsonNode _composition(
    String name,
    String kind,
    Map<String, Object?> value,
    JsonNode? parent,
  ) {
    final node = _node(name, kind, value, parent);
    final where = _location(parent, name);
    final alternatives = switch (value[kind]) {
      final String text => _split(text, '|'),
      final List<Object?> items => items,
      _ => throw FormatException(
        '$where : $kind attend une liste d’alternatives.',
      ),
    };
    if (alternatives.isEmpty) {
      throw FormatException('$where : $kind sans alternative.');
    }
    for (var i = 0; i < alternatives.length; i++) {
      node.children.add(_typed('[$i]', alternatives[i], node));
    }
    return node;
  }

  /// Expression d'un champ : `T`, `T!`, `T?`, `T = val`, `T(enum)`, `T[]`, `A | B | null`…
  JsonNode _expression(String name, String text, JsonNode? parent) {
    final where = _location(parent, name);
    final (typePart, defaultRaw) = _splitDefault(text);
    final hasDefault = defaultRaw != null;

    var expression = typePart;
    var required = false;
    var nullable = false;
    while (expression.endsWith('!') || expression.endsWith('?')) {
      if (expression.endsWith('!')) {
        required = true;
        expression = expression.substring(0, expression.length - 1).trimRight();
      } else if (expression.endsWith('?')) {
        nullable = true;
        expression = expression.substring(0, expression.length - 1).trimRight();
      }
    }

    final parts = _split(expression, '|');
    if (parts.isEmpty || parts.any((part) => part.isEmpty)) {
      throw FormatException('$where : expression de type vide dans « $text ».');
    }
    final terms = <_Term>[];
    for (final part in parts) {
      if (part == 'null' && parts.length > 1) {
        nullable = true;
      } else {
        terms.add(_term(part, where));
      }
    }
    final JsonNode node;
    if (terms.length == 1) {
      node = _node(name, terms.single.type, text, parent);
      terms.single.applyTo(node.properties);
    } else {
      node = _node(name, unionType, text, parent);
      for (var i = 0; i < terms.length; i++) {
        final child = _node('[$i]', terms[i].type, terms[i].text, node);
        terms[i].applyTo(child.properties);
        node.children.add(child);
      }
    }
    for (final term in terms) {
      if (term.nullable) nullable = true;
      if (term.required) required = true;
    }
    if (nullable) node.properties['nullable'] = true;
    if (required) node.properties['required'] = true;

    if (hasDefault) {
      if (defaultRaw.isEmpty) {
        throw FormatException(
          '$where : valeur par défaut attendue après « = ».',
        );
      }
      Object? defaultValue;
      try {
        defaultValue = _plain(loadYaml(defaultRaw));
      } on YamlException catch (error) {
        throw FormatException('$where : valeur par défaut invalide : $error');
      }

      if (defaultValue == null && !nullable && node.type != 'null') {
        throw FormatException(
          '$where : la valeur par défaut ne peut pas être null sur un champ non nullable.',
        );
      }
      if (defaultValue != null) {
        if (node.type == 'int' || node.type == 'integer') {
          if (defaultValue is num && defaultValue == defaultValue.toInt()) {
            defaultValue = defaultValue.toInt();
          } else {
            throw FormatException(
              '$where : la valeur par défaut pour ${node.type} doit être un entier.',
            );
          }
        } else if (node.type == 'bool' || node.type == 'boolean') {
          if (defaultValue is! bool) {
            throw FormatException(
              '$where : la valeur par défaut pour ${node.type} doit être un booléen.',
            );
          }
        } else if (_numeric.contains(node.type)) {
          if (defaultValue is! num) {
            throw FormatException(
              '$where : la valeur par défaut pour ${node.type} doit être un nombre.',
            );
          }
        }
      }

      node.properties['default'] = defaultValue;
    }

    return node;
  }

  /// Sépare l'expression de type et la valeur par défaut au premier `=` hors parenthèses/crochets/guillemets.
  static (String typeExpr, String? defaultRaw) _splitDefault(String text) {
    var depth = 0;
    String? quote;
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (quote != null) {
        if (char == quote) quote = null;
        continue;
      }
      if (char == '"' || char == "'") {
        quote = char;
        continue;
      }
      if (char == '(' || char == '[' || char == '{') depth++;
      if (char == ')' || char == ']' || char == '}') depth--;
      if (char == '=' && depth == 0) {
        return (
          text.substring(0, i).trim(),
          text.substring(i + 1).trim(),
        );
      }
    }
    return (text.trim(), null);
  }

  _Term _term(String text, String where) {
    final match = _termPattern.firstMatch(text);
    if (match == null) {
      throw FormatException('$where : type invalide « $text ».');
    }
    final type = match[1]!;
    final arguments = match[2]?.trim();
    List<Object?>? values;
    if (arguments != null || type == enumType) {
      if (arguments == null || arguments.isEmpty || arguments == 'enum') {
        if (type == enumType && arguments != null && arguments.isNotEmpty) {
          throw FormatException('$where : enum(…) attend des valeurs.');
        }
        values = [];
      } else {
        values = [
          for (final raw in _split(arguments, ','))
            _enumValue(raw, type, where),
        ];
      }
    }
    final modifiers = match[4] ?? '';
    return _Term(
      text: text,
      type: type,
      array: match[3] != null,
      required: modifiers.contains('!'),
      nullable: modifiers.contains('?'),
      values: values,
    );
  }

  static Object? _enumValue(String raw, String type, String where) {
    if (raw.isEmpty) {
      throw FormatException('$where : valeur d’énumération vide.');
    }
    final quoted =
        raw.length >= 2 &&
        (raw[0] == '"' || raw[0] == "'") &&
        raw[raw.length - 1] == raw[0];
    if (quoted) return raw.substring(1, raw.length - 1);
    if (_numeric.contains(type)) {
      final number = num.tryParse(raw);
      if (number == null) {
        throw FormatException('$where : « $raw » n’est pas un nombre.');
      }
      return type == 'int' || type == 'integer' ? number.toInt() : number;
    }
    if (type == enumType) {
      return num.tryParse(raw) ??
          switch (raw) {
            'true' => true,
            'false' => false,
            _ => raw,
          };
    }
    return raw;
  }

  /// Découpe [text] sur [separator] hors parenthèses et guillemets.
  static List<String> _split(String text, String separator) {
    final parts = <String>[];
    var depth = 0;
    var start = 0;
    String? quote;
    for (var i = 0; i < text.length; i++) {
      final char = text[i];
      if (quote != null) {
        if (char == quote) quote = null;
        continue;
      }
      if (char == '"' || char == "'") {
        quote = char;
        continue;
      }
      if (char == '(') depth++;
      if (char == ')') depth--;
      if (char == separator && depth == 0) {
        parts.add(text.substring(start, i).trim());
        start = i + 1;
      }
    }
    final last = text.substring(start).trim();
    if (last.isNotEmpty || parts.isNotEmpty) parts.add(last);
    return parts;
  }

  JsonNode _node(String name, String type, Object? value, JsonNode? parent) {
    var id = _generateId();
    while (!_ids.add(id)) {
      id = _generateId();
    }
    return JsonNode(
      id: id,
      name: name,
      type: type,
      value: value,
      parent: parent,
    );
  }

  static Object? _plain(Object? value) => switch (value) {
    Map() => <String, Object?>{
      for (final entry in value.entries) '${entry.key}': _plain(entry.value),
    },
    List() => [for (final item in value) _plain(item)],
    _ => value,
  };

  static final _queryParamPattern = RegExp(
    r'^([A-Za-z_][\w-]*)(\[\])?([!?]{1,2})?(?::([^=]+))?(?:=(.+))?$',
  );

  /// Analyse une URL d'endpoint DSL (ex. `/users/{id:uuid}?limit:int=20&active=true`
  /// ou `/users/:id/orders/:orderId(uuid)`), extrait les paramètres `path` et `query`
  /// avec leurs types DSL et calcule le chemin normalisé OpenAPI 3.0.3 (`/users/{id}`).
  static ParsedEndpointUrl parseEndpointUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    final qIndex = trimmed.indexOf('?');
    final rawPath = qIndex >= 0 ? trimmed.substring(0, qIndex) : trimmed;
    final rawQuery = qIndex >= 0 ? trimmed.substring(qIndex + 1) : '';

    final pathParams = <ParsedUrlParam>[];
    final seenPath = <String>{};
    final openApiPath = rawPath.replaceAllMapped(
      RegExp(
        r'\{([A-Za-z_][\w-]*)(?::([^}\s]+))?\}|(?<=^|/)\:([A-Za-z_][\w-]*)(?:\(([^)\s]+)\))?(?=/|$)',
      ),
      (match) {
        final openApiName = match[1];
        final openApiType = match[2];
        final postmanName = match[3];
        final postmanType = match[4];
        final name = openApiName ?? postmanName!;
        final rawType = (openApiType ?? postmanType)?.trim();
        final hasExplicitType = rawType != null && rawType.isNotEmpty;
        final baseType = hasExplicitType ? rawType : 'string';
        final typeExpr = baseType.endsWith('!') ? baseType : '$baseType!';
        if (seenPath.add(name)) {
          pathParams.add(
            ParsedUrlParam(
              name: name,
              typeExpression: typeExpr,
              hasExplicitType: hasExplicitType,
            ),
          );
        }
        return '{$name}';
      },
    );

    final queryParams = <ParsedUrlParam>[];
    final seenQuery = <String>{};
    if (rawQuery.isNotEmpty) {
      for (final rawPart in _split(rawQuery, '&')) {
        final segment = rawPart.trim();
        if (segment.isEmpty) continue;
        final match = _queryParamPattern.firstMatch(segment);
        if (match == null) continue;
        final name = match[1]!;
        final keyArray = match[2] != null;
        final keyModifiers = match[3] ?? '';
        final explicitType = match[4]?.trim();
        final defaultVal = match[5]?.trim();

        final String typeBase;
        final bool hasExplicitType;
        if (explicitType != null && explicitType.isNotEmpty) {
          typeBase = explicitType;
          hasExplicitType = true;
        } else if (defaultVal != null && defaultVal.isNotEmpty) {
          typeBase = _inferQueryDefaultType(defaultVal);
          hasExplicitType = true;
        } else {
          typeBase = 'string';
          hasExplicitType = keyArray || keyModifiers.isNotEmpty;
        }

        final buffer = StringBuffer(typeBase);
        if (keyArray && !typeBase.contains('[]')) {
          buffer.write('[]');
        }
        if (keyModifiers.isNotEmpty &&
            !typeBase.endsWith('!') &&
            !typeBase.endsWith('?')) {
          buffer.write(keyModifiers);
        }
        if (defaultVal != null && defaultVal.isNotEmpty) {
          buffer.write(' = $defaultVal');
        }

        if (seenQuery.add(name)) {
          queryParams.add(
            ParsedUrlParam(
              name: name,
              typeExpression: buffer.toString(),
              hasExplicitType: hasExplicitType,
            ),
          );
        }
      }
    }

    return ParsedEndpointUrl(
      rawUrl: trimmed,
      rawPath: rawPath,
      openApiPath: openApiPath,
      pathParams: List<ParsedUrlParam>.unmodifiable(pathParams),
      queryParams: List<ParsedUrlParam>.unmodifiable(queryParams),
    );
  }

  static String _inferQueryDefaultType(String literal) {
    if (literal == 'true' || literal == 'false') return 'bool';
    if (int.tryParse(literal) != null) return 'int';
    if (double.tryParse(literal) != null) return 'number';
    return 'string';
  }

  /// Analyse une signature d'opération GraphQL DSL
  /// (ex. `QUERY companyById(id:id!, includeArchived:bool=false)` avec retour
  /// optionnel `Company?`) et extrait le verbe, le nom, les arguments typés
  /// ainsi que le type de retour.
  static ParsedGraphQlOperation parseGraphQlOperation(
    String rawHeader, {
    String? returnType,
  }) {
    final trimmed = rawHeader.trim();
    final match = _graphqlEndpointPattern.firstMatch(trimmed);
    if (match == null) {
      throw FormatException('Opération GraphQL invalide « $rawHeader ».');
    }
    final method = match[1]!.toUpperCase();
    final name = match[2]!;
    final rawArgs = match[3];
    final args = rawArgs == null
        ? const <ParsedUrlParam>[]
        : _parseGraphQlArgs(rawArgs, trimmed);
    final trimmedReturn = returnType?.trim();
    if (trimmedReturn != null && trimmedReturn.isNotEmpty) {
      _validateReturnTypeSyntax(trimmedReturn, trimmed);
    }
    return ParsedGraphQlOperation(
      method: method,
      name: name,
      arguments: List<ParsedUrlParam>.unmodifiable(args),
      returnType:
          (trimmedReturn == null || trimmedReturn.isEmpty) ? null : trimmedReturn,
    );
  }

  static List<ParsedUrlParam> _parseGraphQlArgs(String rawArgs, String where) {
    final trimmed = rawArgs.trim();
    if (trimmed.isEmpty) return const <ParsedUrlParam>[];
    final args = <ParsedUrlParam>[];
    final seen = <String>{};
    for (final rawPart in _split(trimmed, ',')) {
      final segment = rawPart.trim();
      if (segment.isEmpty) continue;
      final match = _queryParamPattern.firstMatch(segment);
      if (match == null) {
        throw FormatException('$where : argument GraphQL invalide « $segment ».');
      }
      final name = match[1]!;
      final keyArray = match[2] != null;
      final keyModifiers = match[3] ?? '';
      final explicitType = match[4]?.trim();
      final defaultVal = match[5]?.trim();

      String typeBase;
      final bool hasExplicitType;
      if (explicitType != null && explicitType.isNotEmpty) {
        typeBase = explicitType;
        hasExplicitType = true;
      } else if (defaultVal != null && defaultVal.isNotEmpty) {
        typeBase = _inferQueryDefaultType(defaultVal);
        hasExplicitType = true;
      } else {
        typeBase = 'string';
        hasExplicitType = keyArray || keyModifiers.isNotEmpty;
      }

      var trailingModifiers = '';
      while (typeBase.endsWith('!') || typeBase.endsWith('?')) {
        trailingModifiers = typeBase[typeBase.length - 1] + trailingModifiers;
        typeBase = typeBase.substring(0, typeBase.length - 1).trimRight();
      }
      final effectiveModifiers =
          trailingModifiers.isNotEmpty ? trailingModifiers : keyModifiers;

      final buffer = StringBuffer(typeBase);
      if (keyArray && !typeBase.contains('[]')) {
        buffer.write('[]');
      }
      if (effectiveModifiers.isNotEmpty) {
        buffer.write(effectiveModifiers);
      }
      if (defaultVal != null && defaultVal.isNotEmpty) {
        buffer.write(' = $defaultVal');
      }

      if (seen.add(name)) {
        args.add(
          ParsedUrlParam(
            name: name,
            typeExpression: buffer.toString(),
            hasExplicitType: hasExplicitType,
          ),
        );
      }
    }
    return args;
  }
}

/// Résultat d'analyse d'une signature d'opération GraphQL DSL.
class ParsedGraphQlOperation {
  /// Crée un résultat d'analyse d'opération GraphQL.
  const ParsedGraphQlOperation({
    required this.method,
    required this.name,
    required this.arguments,
    this.returnType,
  });

  /// Verbe GraphQL (`QUERY`, `MUTATION` ou `SUBSCRIPTION`).
  final String method;

  /// Nom d'opération GraphQL (ex. `companyById`).
  final String name;

  /// Arguments extraits de la signature `(a:id!, b:bool=false)`.
  final List<ParsedUrlParam> arguments;

  /// Expression DSL du type de retour (ex. `Company?`, `Company | NotFoundError`).
  final String? returnType;
}

/// Paramètre extrait d'une URL d'endpoint (`path` ou `query`).
class ParsedUrlParam {
  /// Crée un paramètre URL extrait.
  const ParsedUrlParam({
    required this.name,
    required this.typeExpression,
    required this.hasExplicitType,
  });

  /// Nom du paramètre (ex. `sku`, `currency`, `limit`).
  final String name;

  /// Expression DSL produite (ex. `uuid!`, `string!`, `int = 20`, `string`).
  final String typeExpression;

  /// Indique si le type/modificateur a été précisé explicitement dans l'URL.
  final bool hasExplicitType;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ParsedUrlParam &&
          other.name == name &&
          other.typeExpression == typeExpression &&
          other.hasExplicitType == hasExplicitType;

  @override
  int get hashCode => Object.hash(name, typeExpression, hasExplicitType);

  @override
  String toString() => '$name: $typeExpression';
}

/// Résultat d'analyse d'une URL d'endpoint DSL (chemin OpenAPI + paramètres).
class ParsedEndpointUrl {
  /// Crée un résultat d'analyse d'URL d'endpoint.
  const ParsedEndpointUrl({
    required this.rawUrl,
    required this.rawPath,
    required this.openApiPath,
    required this.pathParams,
    required this.queryParams,
  });

  /// URL brute telle que saisie dans le DSL.
  final String rawUrl;

  /// Partie chemin avant `?`.
  final String rawPath;

  /// Chemin normalisé OpenAPI 3.0.3 (ex. `/users/{id}/prices/{sku}`).
  final String openApiPath;

  /// Paramètres de chemin extraits dans l'ordre d'apparition.
  final List<ParsedUrlParam> pathParams;

  /// Paramètres de requête (`?a&b:int=10`) extraits dans l'ordre d'apparition.
  final List<ParsedUrlParam> queryParams;
}

class _Term {
  const _Term({
    required this.text,
    required this.type,
    required this.array,
    required this.required,
    required this.nullable,
    required this.values,
  });

  final String text;
  final String type;
  final bool array;
  final bool required;
  final bool nullable;
  final List<Object?>? values;

  void applyTo(Map<String, Object?> properties) {
    if (array) properties['array'] = true;
    if (required) properties['required'] = true;
    if (nullable) properties['nullable'] = true;
    if (values != null) properties['enum'] = values;
  }
}
