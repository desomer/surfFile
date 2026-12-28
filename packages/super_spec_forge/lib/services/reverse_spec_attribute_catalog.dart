/// Résolution des attributs détaillés (type, description, contraintes,
/// sous-champs) des objets métier d'un Reverse Spec, complétés sans IA depuis
/// le Reverse Design Backend associé ([ReverseSpecAttributeCatalog]).
library;

import '../models/business_object_spec.dart';
import '../models/json_schema_constraints.dart';
import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_spec_bundle.dart';
import '../models/value_object_spec.dart';

/// Vrai si [constraints] limite réellement les valeurs : exemples, titres et
/// extensions `x-*` documentent le champ sans le contraindre.
bool hasValidationConstraint(JsonSchemaConstraints constraints) =>
    constraints.toJson().keys.any(
      (key) =>
          !key.startsWith('x-') &&
          !const {
            'examples',
            'title',
            r'$comment',
            'readOnly',
            'writeOnly',
            'deprecated',
          }.contains(key),
    );

/// Fournit, pour chaque objet métier d'un bundle, ses attributs complets.
///
/// Priorité des sources : détail déclaré dans `reverse-spec/`, puis contrat ou
/// Value Object Backend de même nom technique, puis type déduit du nom. Dans
/// les attributs retournés, `referenceObjectId` désigne l'`id` d'un objet du
/// bundle Spec et non celui d'un projet.
class ReverseSpecAttributeCatalog {
  /// Indexe [bundle] et, s'il est disponible, son audit Backend.
  ReverseSpecAttributeCatalog(
    this.bundle, {
    ReverseDesignBackendBundle? backend,
  }) {
    for (final ctx in bundle.contextFilesByBcId.values) {
      for (final object in ctx.businessObjects) {
        _objectsById.putIfAbsent(object.id, () => object);
      }
    }
    for (final object in _objectsById.values) {
      for (final name in object.technicalNames) {
        _objectByName.putIfAbsent(_key(name), () => object);
      }
    }
    backend ??= bundle.backend;
    if (backend != null) {
      for (final contract in backend.contracts) {
        _contractByName.putIfAbsent(_key(contract.technicalName), () => contract);
        _contractByName.putIfAbsent(_key(contract.object.id), () => contract);
        final stem = _stem(contract.technicalName);
        for (final attribute in contract.object.attributes) {
          final known = _documentation['$stem|${_key(attribute.name)}'];
          _documentation['$stem|${_key(attribute.name)}'] = (
            description: known != null && known.description.isNotEmpty
                ? known.description
                : attribute.description,
            examples: known != null && known.examples.isNotEmpty
                ? known.examples
                : attribute.schemaConstraints.examples,
          );
        }
      }
      for (final entry in backend.valueObjects) {
        _valueObjectByName.putIfAbsent(
          _key(entry.spec.technicalName),
          () => entry.spec,
        );
        _valueObjectByName.putIfAbsent(_key(entry.spec.id), () => entry.spec);
      }
    }
    _distributePaths();
  }

  /// Bundle source.
  final ReverseSpecBundle bundle;

  final Map<String, ReverseSpecBusinessObject> _objectsById = {};
  final Map<String, ReverseSpecBusinessObject> _objectByName = {};
  final Map<String, ReverseDesignBackendContractEntry> _contractByName = {};
  final Map<String, ValueObjectSpec> _valueObjectByName = {};
  final Map<String, ({String description, List<Object?> examples})>
  _documentation = {};

  /// Chemins déclarés par objet, premier segment en clé (`enhancement` →
  /// `enhancementDone`).
  final Map<String, Map<String, Set<String>>> _pathsByObject = {};
  final Map<String, List<BusinessAttribute>> _cache = {};

  static const int _maxDepth = 3;

  /// Attributs complets de [object].
  List<BusinessAttribute> attributesOf(ReverseSpecBusinessObject object) =>
      _cache.putIfAbsent(object.id, () => _build(object));

  /// Modèle Backend de même nom technique que [object].
  BusinessObjectSpec? backendObjectOf(ReverseSpecBusinessObject object) =>
      _mainContract(object)?.object;

  /// Attribut [name] de [object] tel que décrit par le Backend, Value Objects
  /// résolus.
  BusinessAttribute? backendAttributeOf(
    ReverseSpecBusinessObject object,
    String name,
  ) {
    final attribute = _backendAttribute(object, name);
    return attribute == null
        ? null
        : _resolve(attribute, depth: 0, owners: {_key(object.id)});
  }

  /// Identifiants des objets reliés à [object], par relation ou par attribut.
  Set<String> linkedObjectIds(ReverseSpecBusinessObject object) => {
    for (final relation in object.relations)
      if (relation.targetObjectId.isNotEmpty) relation.targetObjectId,
    for (final attribute in attributesOf(object))
      if (attribute.type == BusinessAttributeType.reference)
        attribute.referenceObjectId,
  };

  /// Couverture du détail des attributs sur l'ensemble du bundle.
  ({
    int total,
    int described,
    int typed,
    int constrained,
    int withExamples,
    int masked,
  })
  get coverage {
    var total = 0;
    var described = 0;
    var typed = 0;
    var constrained = 0;
    var withExamples = 0;
    var masked = 0;
    for (final object in _objectsById.values) {
      for (final attribute in attributesOf(object)) {
        total++;
        if (attribute.description.isNotEmpty) described++;
        final schema = attribute.schemaConstraints;
        if (hasValidationConstraint(schema)) constrained++;
        if (schema.examples.isNotEmpty) withExamples++;
        if (schema.xMask != null) masked++;
        if (object.attributeDetails.containsKey(attribute.name) ||
            _backendAttribute(object, attribute.name) != null ||
            attribute.type == BusinessAttributeType.reference) {
          typed++;
        }
      }
    }
    return (
      total: total,
      described: described,
      typed: typed,
      constrained: constrained,
      withExamples: withExamples,
      masked: masked,
    );
  }

  /// Range chaque chemin pointé sous son premier segment. Si celui-ci désigne
  /// un sous-objet, la suite du chemin lui est transmise : elle n'est jamais un
  /// attribut du parent.
  void _distributePaths() {
    final pending = <(ReverseSpecBusinessObject, String, int)>[
      for (final object in _objectsById.values) ...[
        for (final path in object.attributes) (object, path, 0),
        for (final relation in object.relations)
          if (relation.attribute.isNotEmpty) (object, relation.attribute, 0),
      ],
    ];
    while (pending.isNotEmpty) {
      final (object, path, depth) = pending.removeLast();
      final segments = [
        for (final segment in path.split('.'))
          if (segment.replaceAll('[]', '').trim().isNotEmpty)
            segment.replaceAll('[]', '').trim(),
      ];
      if (segments.isEmpty) continue;
      final paths = _pathsByObject.putIfAbsent(object.id, () => {});
      final leaves = paths.putIfAbsent(segments.first, () => <String>{});
      if (segments.length == 1) continue;
      final rest = segments.skip(1).join('.');
      final root = _detail(object, segments.first);
      final target = root.type == BusinessAttributeType.reference
          ? _objectsById[root.referenceObjectId]
          : null;
      if (target == null) {
        leaves.add(rest);
      } else if (depth < 6) {
        pending.add((target, rest, depth + 1));
      }
    }
  }

  List<BusinessAttribute> _build(ReverseSpecBusinessObject object) {
    final paths = _pathsByObject[object.id] ?? const <String, Set<String>>{};
    // Conserver l'ordre de l'audit, puis les ajouts issus des chemins.
    final names = <String>{
      for (final path in object.attributes)
        if (paths.containsKey(path.split('.').first.replaceAll('[]', '').trim()))
          path.split('.').first.replaceAll('[]', '').trim(),
      ...paths.keys,
    };
    final result = <BusinessAttribute>[];
    final seen = <String>{};
    for (final name in names) {
      if (!seen.add(_key(name))) continue;
      result.add(
        _withLeaves(_detail(object, name), paths[name] ?? const <String>{}),
      );
    }
    final main = _mainContract(object);
    if (main != null) {
      for (final attribute in main.object.attributes) {
        if (seen.add(_key(attribute.name))) {
          result.add(_detail(object, attribute.name));
        }
      }
    }
    return List<BusinessAttribute>.unmodifiable(result);
  }

  BusinessAttribute _withLeaves(BusinessAttribute root, Set<String> leaves) {
    if (leaves.isEmpty || root.type == BusinessAttributeType.reference) {
      return root;
    }
    final children = [...root.children];
    final grouped = <String, Set<String>>{};
    for (final leaf in leaves) {
      final segments = leaf.split('.');
      final rest = grouped.putIfAbsent(segments.first, () => <String>{});
      if (segments.length > 1) rest.add(segments.skip(1).join('.'));
    }
    for (final entry in grouped.entries) {
      final index = children.indexWhere((c) => _key(c.name) == _key(entry.key));
      if (index >= 0) {
        children[index] = _withLeaves(children[index], entry.value);
      } else {
        children.add(_withLeaves(_guess(entry.key), entry.value));
      }
    }
    return root.copyWith(type: BusinessAttributeType.object, children: children);
  }

  BusinessAttribute _detail(ReverseSpecBusinessObject object, String name) {
    final declared = object.attributeDetails[name];
    final backend = _backendAttribute(object, name);
    final relation = object.relations
        .where((r) => r.attribute == name)
        .firstOrNull;

    var result = declared == null
        ? _guess(name)
        : _resolve(declared, depth: 0, owners: {_key(object.id)});
    if (backend != null) {
      final resolved = _resolve(backend, depth: 0, owners: {_key(object.id)});
      result = declared == null ? resolved : _complete(result, resolved);
    }
    final target = _objectsById[relation?.targetObjectId];
    if (relation != null &&
        target != null &&
        _holdsObject(target, backend, result)) {
      result = result.copyWith(
        type: BusinessAttributeType.reference,
        referenceObjectId: relation.targetObjectId,
        isArray:
            backend?.isArray ??
            (relation.hasCardinality ? relation.isMany : result.isArray),
        required: result.required || relation.required,
        children: const <BusinessAttribute>[],
        description: result.description.isEmpty
            ? relation.description
            : result.description,
      );
    }
    for (final technicalName in object.technicalNames) {
      result = _document(result, technicalName);
    }
    return result.copyWith(name: name);
  }

  /// Vrai si l'attribut contient réellement [target], et pas seulement son
  /// identifiant : `orderId: string` ou un groupe `identifiers` relie bien un
  /// autre agrégat, mais ne peut pas être typé par lui.
  bool _holdsObject(
    ReverseSpecBusinessObject target,
    BusinessAttribute? backend,
    BusinessAttribute resolved,
  ) {
    if (backend == null || !target.isAggregateRoot) return true;
    return resolved.type == BusinessAttributeType.reference &&
        resolved.referenceObjectId == target.id;
  }

  /// Texte généré à partir du seul nom de classe, sans valeur métier.
  static final RegExp _boilerplate = RegExp(
    r'^(DTO|Objet|Classe|Composant|Structure|Type)\b.*\bdéfinie? par (la classe|le type|l.interface) \S+$',
    caseSensitive: false,
  );

  static String _meaningful(String description) =>
      _boilerplate.hasMatch(description.trim()) ? '' : description;

  /// Complète [attribute] avec la documentation portée par un contrat voisin
  /// (`CreateSaleDto` documente souvent mieux que `SaleData`).
  BusinessAttribute _document(BusinessAttribute attribute, String owner) {
    final doc = _documentation['${_stem(owner)}|${_key(attribute.name)}'];
    if (doc == null) return attribute;
    return attribute.copyWith(
      description: attribute.description.isEmpty
          ? doc.description
          : attribute.description,
      schemaConstraints:
          attribute.schemaConstraints.examples.isEmpty &&
              doc.examples.isNotEmpty
          ? attribute.schemaConstraints.copyWith(examples: doc.examples)
          : attribute.schemaConstraints,
    );
  }

  ReverseDesignBackendContractEntry? _mainContract(
    ReverseSpecBusinessObject object,
  ) {
    for (final name in object.technicalNames) {
      if (_contractByName[_key(name)] case final contract?) return contract;
    }
    return null;
  }

  BusinessAttribute? _backendAttribute(
    ReverseSpecBusinessObject object,
    String name,
  ) {
    for (final technicalName in object.technicalNames) {
      final key = _key(technicalName);
      final attributes =
          _contractByName[key]?.object.attributes ??
          _valueObjectByName[key]?.fields ??
          const <BusinessAttribute>[];
      for (final attribute in attributes) {
        if (_key(attribute.name) == _key(name)) return attribute;
      }
    }
    return null;
  }

  /// Traduit références et Value Objects vers les objets Spec ; à défaut, le
  /// contenu du type est déplié en sous-champs.
  BusinessAttribute _resolve(
    BusinessAttribute attribute, {
    required int depth,
    required Set<String> owners,
  }) {
    if (attribute.type == BusinessAttributeType.reference) {
      final ref = _key(attribute.referenceObjectId);
      final target =
          _objectsById[attribute.referenceObjectId] ?? _objectByName[ref];
      if (target != null) {
        return attribute.copyWith(referenceObjectId: target.id);
      }
      final contract = _contractByName[ref];
      if (contract != null) {
        return _unfold(
          attribute,
          contract.object.attributes,
          typeName: contract.technicalName,
          description: contract.object.description,
          depth: depth,
          owners: owners,
        );
      }
      if (_valueObjectByName.containsKey(ref)) {
        return _resolve(
          attribute.copyWith(
            type: BusinessAttributeType.valueObject,
            valueObjectId: attribute.referenceObjectId,
            referenceObjectId: '',
          ),
          depth: depth,
          owners: owners,
        );
      }
      return _opaque(attribute, attribute.referenceObjectId);
    }
    if (attribute.type == BusinessAttributeType.valueObject) {
      final ref = _key(attribute.valueObjectId);
      final target = _objectByName[ref] ?? _objectsById[attribute.valueObjectId];
      if (target != null) {
        return attribute.copyWith(
          type: BusinessAttributeType.reference,
          referenceObjectId: target.id,
          valueObjectId: '',
        );
      }
      final spec = _valueObjectByName[ref];
      if (spec == null) return _opaque(attribute, attribute.valueObjectId);
      if (spec.kind == ValueObjectKind.composite) {
        return _unfold(
          attribute,
          spec.fields,
          typeName: spec.technicalName,
          description: spec.description,
          depth: depth,
          owners: owners,
        );
      }
      return attribute.copyWith(
        type: spec.primitiveType,
        valueObjectId: '',
        enumValues: attribute.enumValues.isEmpty
            ? spec.enumValues
            : attribute.enumValues,
        description: attribute.description.isEmpty
            ? spec.description
            : attribute.description,
        constraints: attribute.constraints.isEmpty
            ? spec.constraints
            : attribute.constraints,
        schemaConstraints: attribute.schemaConstraints.isEmpty
            ? _withExamples(spec)
            : attribute.schemaConstraints,
      );
    }
    if (attribute.children.isEmpty) return attribute;
    return attribute.copyWith(
      children: [
        for (final child in attribute.children)
          _resolve(child, depth: depth + 1, owners: owners),
      ],
    );
  }

  JsonSchemaConstraints _withExamples(ValueObjectSpec spec) {
    if (spec.schemaConstraints.examples.isNotEmpty) {
      return spec.schemaConstraints;
    }
    final examples = [
      for (final example in spec.examples)
        if (example.isValid) example.value,
    ];
    return examples.isEmpty || spec.enumValues.isNotEmpty
        ? spec.schemaConstraints
        : spec.schemaConstraints.copyWith(examples: examples);
  }

  BusinessAttribute _unfold(
    BusinessAttribute attribute,
    List<BusinessAttribute> fields, {
    required String typeName,
    required String description,
    required int depth,
    required Set<String> owners,
  }) {
    final key = _key(typeName);
    if (depth >= _maxDepth || owners.contains(key) || fields.isEmpty) {
      return _opaque(attribute, typeName);
    }
    return attribute.copyWith(
      type: BusinessAttributeType.object,
      referenceObjectId: '',
      valueObjectId: '',
      description: attribute.description.isEmpty
          ? _meaningful(description)
          : attribute.description,
      children: [
        for (final field in fields)
          _document(
            _resolve(field, depth: depth + 1, owners: {...owners, key}),
            typeName,
          ),
      ],
    );
  }

  /// Structure dont le contenu n'est pas décrit : le type du code est cité.
  static BusinessAttribute _opaque(BusinessAttribute attribute, String type) =>
      attribute.copyWith(
        type: BusinessAttributeType.json,
        referenceObjectId: '',
        valueObjectId: '',
        constraints: attribute.constraints.isEmpty && type.isNotEmpty
            ? 'Type du code : $type'
            : attribute.constraints,
      );

  static BusinessAttribute _complete(
    BusinessAttribute declared,
    BusinessAttribute backend,
  ) {
    // `string` est aussi la valeur par défaut d'un type non précisé.
    final keepType =
        declared.type != BusinessAttributeType.string ||
        declared.enumValues.isNotEmpty;
    return backend.copyWith(
      type: keepType ? declared.type : backend.type,
      referenceObjectId: keepType
          ? declared.referenceObjectId
          : backend.referenceObjectId,
      children: keepType && declared.children.isNotEmpty
          ? declared.children
          : (keepType && declared.type != BusinessAttributeType.object
                ? const <BusinessAttribute>[]
                : backend.children),
      required: declared.required || backend.required,
      nullable: declared.nullable || backend.nullable,
      unique: declared.unique || backend.unique,
      isArray: declared.isArray || backend.isArray,
      defaultValue: declared.defaultValue ?? backend.defaultValue,
      enumValues: declared.enumValues.isEmpty
          ? backend.enumValues
          : declared.enumValues,
      description: declared.description.isEmpty
          ? backend.description
          : declared.description,
      constraints: declared.constraints.isEmpty
          ? backend.constraints
          : declared.constraints,
      schemaConstraints: declared.schemaConstraints.isEmpty
          ? backend.schemaConstraints
          : declared.schemaConstraints,
      estimatedMaxRows: declared.estimatedMaxRows,
    );
  }

  static BusinessAttribute _guess(String name) => BusinessAttribute(
    id: 'attr',
    name: name,
    type: guessAttributeType(name),
  );

  /// Déduit un type du seul [name], mot par mot : `directMail` n'est pas une
  /// adresse email, ni `format` une date.
  static BusinessAttributeType guessAttributeType(String name) {
    final words = name
        .replaceAllMapped(RegExp(r'([a-z0-9])([A-Z])'), (m) => '${m[1]}_${m[2]}')
        .toLowerCase()
        .split(RegExp(r'[^a-z0-9]+'))
        .where((w) => w.isNotEmpty)
        .toList(growable: false);
    if (words.isEmpty) return BusinessAttributeType.string;
    bool has(Set<String> candidates) => words.any(candidates.contains);
    if ((words.length > 1 && words.last == 'at') || has({'timestamp'})) {
      return BusinessAttributeType.datetime;
    }
    if (has({'date'})) return BusinessAttributeType.date;
    if (words.length > 1 && {'is', 'has'}.contains(words.first)) {
      return BusinessAttributeType.boolean;
    }
    if (has({'email'}) || words.join() == 'mail') {
      return BusinessAttributeType.email;
    }
    if (has({'count', 'quantity', 'qty'})) return BusinessAttributeType.integer;
    if (has({'amount', 'montant', 'total', 'price', 'prix', 'rate', 'taux'})) {
      return BusinessAttributeType.number;
    }
    return BusinessAttributeType.string;
  }

  static final RegExp _placeholderDescription = RegExp(
    r'^Attribut extrait de l’audit \((.*)\)\.$',
  );

  /// Vrai si [attribute] ne porte que ce qu'un import a pu deviner de son nom :
  /// il peut être remplacé sans perdre une saisie de l'utilisateur.
  static bool isUndetailed(BusinessAttribute attribute) {
    if (attribute.children.isNotEmpty ||
        attribute.enumValues.isNotEmpty ||
        attribute.referenceObjectId.isNotEmpty ||
        attribute.valueObjectId.isNotEmpty ||
        attribute.constraints.isNotEmpty ||
        attribute.schemaConstraints.isNotEmpty ||
        attribute.defaultValue != null ||
        attribute.estimatedMaxRows != null ||
        attribute.required ||
        attribute.unique) {
      return false;
    }
    // Les anciens imports devinaient d'autres types que [guessAttributeType].
    if (isPlaceholderDescription(attribute.description)) {
      return const {
        BusinessAttributeType.string,
        BusinessAttributeType.integer,
        BusinessAttributeType.number,
        BusinessAttributeType.boolean,
        BusinessAttributeType.date,
        BusinessAttributeType.datetime,
        BusinessAttributeType.email,
      }.contains(attribute.type);
    }
    return attribute.description.isEmpty &&
        attribute.type == guessAttributeType(attribute.name);
  }

  /// Vrai si [description] est le texte générique des anciens imports.
  static bool isPlaceholderDescription(String description) =>
      _placeholderDescription.hasMatch(description);

  /// Premier segment du chemin pointé (`enhancement`) dont un ancien import a
  /// tiré l'attribut aplati [attribute] (`enhancement_enhancementDone`), ou
  /// `null` si ce n'en est pas un ou s'il a été modifié.
  static String? flattenedPathRoot(BusinessAttribute attribute) {
    final path = _placeholderDescription
        .firstMatch(attribute.description)
        ?.group(1);
    if (path == null || !path.contains('.') || !isUndetailed(attribute)) {
      return null;
    }
    return path.split('.').first.trim();
  }

  static String _key(String raw) => raw.trim().toLowerCase();

  /// Radical commun aux variantes d'un modèle (`CreateSaleDto`, `SaleData`).
  static String technicalStem(String technicalName) => _stem(technicalName);

  static String _stem(String technicalName) => technicalName
      .trim()
      .replaceFirst(RegExp(r'^(Create|Update|Patch)(?=[A-Z])'), '')
      .replaceFirst(
        RegExp(r'(Response|Request|Query|ListItem)?(Data|Dto|DTO|Entity)$'),
        '',
      )
      .toLowerCase();
}
