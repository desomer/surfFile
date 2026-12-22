/// Magasin réactif multi-documents JSON ([JsonRepositoryStore]).
///
/// Gère l'ajout, la mise à jour, la suppression et l'indexation des entrées
/// [JsonRepositoryEntry] ainsi que leurs [JsonRepositoryBinding] associés.
library;

import 'dart:convert';
import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../models/calculated_attribute_definition.dart';
import '../../models/json_text_binding.dart';
import '../../models/repository_json_schema.dart';
import '../../theme/appearance.dart';
import '../datasources/datasource_registry.dart';
import '../datasources/super_backend_datasource_bridge.dart';
import '../diagnostics/debug_entry.dart';
import '../inspection/vibe_debug_capture.dart';
import '../platform/compute_isolate.dart';
import '../platform/platform_io.dart';
import '../providers/data_provider_registry.dart';
import '../providers/json_definition_folder.dart';
import 'calculated_attribute.dart';
import 'json_list_scope.dart';
import 'json_repository_binding.dart';
import 'json_schema_validator.dart';
import 'js_calculated_attribute_runtime.dart';

/// Entrée immuable décrivant un repository JSON enregistré (identifiant, nom et contenu JSON).
typedef JsonRepositoryEntry = ({String name, String id});

/// Couple associant un chemin d'attribut JSON à sa valeur brute ou résolue.
typedef JsonAttributeValue = ({Object? value, String text});

/// Conflit détecté lors d'une modification conditionnelle d'un repository.
class JsonRepositoryConflictException extends FormatException {
  const JsonRepositoryConflictException(super.message);
}

/// Rapport d'erreur typé émis par [JsonRepositoryStore.reportBindingError].
@immutable
class RepositoryErrorReport {
  /// Crée un rapport d'erreur structuré pour l'IHM et les journaux IA.
  const RepositoryErrorReport({
    required this.message,
    required this.category,
    required this.severity,
    required this.timestamp,
    this.componentId,
    this.source,
    this.stackTrace,
    this.visibleInUi = true,
  });

  /// Message d'erreur lisible.
  final String message;

  /// Catégorie fonctionnelle de l'erreur.
  final DebugErrorCategory category;

  /// Niveau d'importance de l'erreur.
  final DebugSeverity severity;

  /// Horodatage d'émission.
  final DateTime timestamp;

  /// Identifiant optionnel du composant concerné.
  final String? componentId;

  /// Origine technique optionnelle.
  final String? source;

  /// Pile d'appels optionnelle.
  final Object? stackTrace;

  /// Indique si l'erreur est affichée dans l'IHM.
  final bool visibleInUi;
}

/// Describes a change made to a registered in-memory repository.
///
/// An empty [path] denotes replacement of the whole document.
class ChangeContext {
  ChangeContext({
    required this.repositoryId,
    required this.path,
    required Object? oldValue,
    required Object? newValue,
    this.componentId,
    this.isReload = false,
  }) : oldValue = _snapshot(oldValue),
       newValue = _snapshot(newValue);

  final String repositoryId;
  final String path;
  final Object? oldValue;
  final Object? newValue;
  final String? componentId;

  /// Indique que le document entier provient d'un rechargement explicite.
  final bool isReload;

  static Object? _snapshot(Object? value) => switch (value) {
    Map() => Map<Object?, Object?>.unmodifiable({
      for (final entry in value.entries) entry.key: _snapshot(entry.value),
    }),
    List() => List<Object?>.unmodifiable(value.map(_snapshot)),
    _ => value,
  };
}

Object? _deepCloneJson(Object? value) {
  if (value == null || value is bool || value is String || value is int) {
    return value;
  }
  if (value is double) {
    if (!value.isFinite) {
      throw JsonUnsupportedObjectError(value);
    }
    return value;
  }
  if (value is List) {
    return <dynamic>[for (final item in value) _deepCloneJson(item)];
  }
  if (value is Map) {
    final copy = <String, dynamic>{};
    for (final entry in value.entries) {
      final key = entry.key;
      if (key is! String) {
        throw JsonUnsupportedObjectError(value);
      }
      copy[key] = _deepCloneJson(entry.value);
    }
    return copy;
  }
  throw JsonUnsupportedObjectError(value);
}

Object? _decodeRepositoryJsonInIsolate(String text) {
  try {
    return jsonDecode(text);
  } on FormatException {
    // Parser diagnostics can contain repository data, including passwords.
    throw const FormatException('Le repository contient un JSON invalide.');
  }
}

String _encodeRepositoryJsonInIsolate(Object? document) =>
    '${const JsonEncoder.withIndent('  ').convert(document)}\n';

/// Repository JSON fourni par l'application et conservé en mémoire.
class RepositoryImpl {
  factory RepositoryImpl({
    required String id,
    required Map<String, Object?> json,
    ValueChanged<ChangeContext>? onChanged,
    Map<String, Object?>? jsonSchema,
  }) {
    if (!isValidRepositoryId(id)) {
      throw FormatException('ID de repository invalide. $id');
    }
    final copy = _deepCloneJson(json);
    if (copy is! Map<String, dynamic>) {
      throw const FormatException('Le repository doit être un objet JSON.');
    }
    Map<String, Object?>? frozenSchema;
    if (jsonSchema != null) {
      final normalizedSchema = JsonSchemaValidator.validateSchemaDefinition(
        jsonSchema,
      );
      JsonSchemaValidator.assertValid(
        repositoryId: id,
        document: copy,
        schema: normalizedSchema,
      );
      frozenSchema = RepositoryJsonSchemaDocument(
        repositoryId: id,
        schema: normalizedSchema,
      ).schema;
    }
    return RepositoryImpl._(
      id,
      Map<String, Object?>.unmodifiable(copy),
      onChanged,
      frozenSchema,
    );
  }

  RepositoryImpl._(this.id, this.json, this.onChanged, this.jsonSchema);

  final String id;
  final Map<String, Object?> json;
  final ValueChanged<ChangeContext>? onChanged;

  /// JSON Schema optionnel déclaré par l'application pour valider ce
  /// repository à chaque écriture.
  final Map<String, Object?>? jsonSchema;

  final _calculatedAttributes = <String, CalculatedAttributeFunction>{};
  final _jsCalculatedAttributes = <CalculatedAttributeDefinition>[];
  bool _registered = false;

  /// Fonctions de calcul Dart déclarées, indexées par nom (copie en lecture seule).
  Map<String, CalculatedAttributeFunction> get calculatedAttributes =>
      Map.unmodifiable(_calculatedAttributes);

  /// Définitions d'attributs calculés JavaScript déclarées sur ce repository.
  List<CalculatedAttributeDefinition> get jsCalculatedAttributes =>
      List.unmodifiable(_jsCalculatedAttributes);

  /// Déclare l'attribut calculé [name], lu par les composants via le chemin
  /// de liaison `@name` (lecture seule).
  ///
  /// [function] reçoit un [CalculatedAttributeContext] : chaque
  /// `ctx.getValue(...)` enregistre une dépendance et le résultat est mis en
  /// cache jusqu'à la modification d'une dépendance. À appeler avant
  /// l'enregistrement du repository dans le store.
  ///
  /// [scope] déclare un calcul par ligne (par exemple `articles[?]`),
  /// accessible avec le chemin `articles[?].@name`.
  ///
  /// Lève une [FormatException] si le nom est invalide, une [ArgumentError]
  /// s'il est déjà déclaré et une [StateError] après enregistrement.
  void addCalculatedAttribute(
    String name,
    CalculatedAttributeFunction function, {
    String? scope,
  }) {
    if (_registered) {
      throw StateError(
        'Attributs calculés figés : déclarez-les avant registerRepository.',
      );
    }
    CalculatedAttributeEngine.validateName(name);
    final key = scope == null
        ? name
        : '${CalculatedAttributeEngine.validateScope(scope)}.@$name';
    final normalizedPath = key.contains('@') ? key : '@$key';
    if (_calculatedAttributes.containsKey(key) ||
        _jsCalculatedAttributes.any((d) => d.path == normalizedPath)) {
      throw ArgumentError.value(name, 'name', 'Attribut calculé déjà déclaré.');
    }
    _calculatedAttributes[key] = function;
  }

  /// Déclare un attribut calculé JavaScript évalué dans le runtime JS du store.
  ///
  /// À appeler avant l'enregistrement du repository dans le store.
  void addJsCalculatedAttribute(
    String name,
    String code, {
    String? scope,
    String? description,
  }) {
    if (_registered) {
      throw StateError(
        'Attributs calculés figés : déclarez-les avant registerRepository.',
      );
    }
    final def = CalculatedAttributeDefinition(
      name: name,
      scope: scope,
      code: code,
      description: description,
    );
    final dartKey = def.scope == null ? def.name : def.path;
    if (_calculatedAttributes.containsKey(dartKey) ||
        _calculatedAttributes.containsKey(def.path) ||
        _jsCalculatedAttributes.any((d) => d.path == def.path)) {
      throw ArgumentError.value(name, 'name', 'Attribut calculé déjà déclaré.');
    }
    _jsCalculatedAttributes.add(def);
  }
}

class _RegisteredRepositoryPersistence {
  _RegisteredRepositoryPersistence({
    required this.file,
    required this.autoSave,
  });

  final File file;
  final bool autoSave;
  String? savedText;
}

/// One repository is one named JSON file, without an application envelope.
class JsonRepositoryStore extends ChangeNotifier {
  JsonRepositoryStore(
    this.directory, {
    this.isolateThresholdBytes = defaultIsolateThresholdBytes,
    this.jsEvaluator,
    this.isInMemoryOnly = false,
  });

  /// Crée un store purement en mémoire (sans accès disque ni `super_backend`),
  /// adapté au lecteur Web/WASM en lecture seule et aux tests sans système de fichiers.
  factory JsonRepositoryStore.inMemory({
    int isolateThresholdBytes = defaultIsolateThresholdBytes,
    JsCalculatedEvaluator? jsEvaluator,
  }) => JsonRepositoryStore(
    Directory('/memory/repositories'),
    isolateThresholdBytes: isolateThresholdBytes,
    jsEvaluator: jsEvaluator,
    isInMemoryOnly: true,
  );

  /// Taille minimale (en caractères UTF-16) à partir de laquelle le store
  /// déporte le décodage/encodage JSON asynchrone dans un `Isolate`.
  static const int defaultIsolateThresholdBytes = 32 * 1024;

  factory JsonRepositoryStore.defaultStore() {
    if (kIsWeb) {
      return JsonRepositoryStore.inMemory();
    }
    final home =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (home == null || home.isEmpty) {
      throw const FileSystemException('Dossier utilisateur introuvable.');
    }
    return JsonRepositoryStore(
      Directory(
        '$home${Platform.pathSeparator}.super_container_layout'
        '${Platform.pathSeparator}repositories',
      ),
    );
  }

  final Directory directory;
  final int isolateThresholdBytes;
  final JsCalculatedEvaluator? jsEvaluator;

  /// Indique que ce store fonctionne strictement en mémoire (sans disque ni SQLite).
  final bool isInMemoryOnly;
  final errors = ValueNotifier<String?>(null);

  /// Dernier rapport d'erreur typé émis sur ce store (catégorie, sévérité, composant).
  final errorReports = ValueNotifier<RepositoryErrorReport?>(null);

  DataProviderRegistry? _providers;
  DatasourceRegistry? _datasources;
  SuperBackend? _superBackend;
  SuperBackendDatasourceBridge? _superBackendBridge;

  /// Instance [SuperBackend] locale de ce store (base SQLite
  /// `<directory>/super_backend.db`), créée à la première utilisation.
  SuperBackend get superBackend => _superBackend ??= SuperBackend(
    store: SqliteCollectionStore(
      '${directory.path}${Platform.pathSeparator}super_backend.db',
    ),
  );

  /// Indique si une instance [SuperBackend] est déjà active en mémoire ou si
  /// sa base SQLite `<directory>/super_backend.db` existe sur le disque.
  bool get hasSuperBackendData =>
      !isInMemoryOnly &&
      (_superBackend != null ||
          File(
            '${directory.path}${Platform.pathSeparator}super_backend.db',
          ).existsSync());

  /// Remplace l'instance [SuperBackend] locale de ce store (par exemple en
  /// mémoire pour les tests) et réinstalle son transport HTTP sur [providers].
  set superBackend(SuperBackend value) {
    final previous = _superBackend;
    if (identical(previous, value)) return;
    if (previous != null) unawaited(previous.close());
    _superBackend = value;
    _superBackendBridge = SuperBackendDatasourceBridge(
      backend: value,
      store: this,
    );
    if (_providers != null) {
      _superBackendBridge!.installHttpTransport();
    }
  }

  /// Pont connectant [superBackend] aux registres [providers] et [datasources]
  /// de ce store.
  SuperBackendDatasourceBridge get superBackendBridge => _superBackendBridge ??=
      SuperBackendDatasourceBridge(backend: superBackend, store: this);

  /// Registre des providers de données qui alimentent les repositories de ce
  /// store (appel d'API, etc.), créé à la première utilisation.
  DataProviderRegistry get providers {
    _ensureDataRegistries();
    return _providers!;
  }

  /// Registre des datasources (regroupements Search / Create / Read /
  /// Update / Delete de providers d'une même notion), créé à la première
  /// utilisation avec [providers], qu'il coordonne.
  DatasourceRegistry get datasources {
    _ensureDataRegistries();
    return _datasources!;
  }

  void _ensureDataRegistries() {
    if (_providers == null) {
      final created = DataProviderRegistry(this);
      _providers = created;
      if (!isInMemoryOnly && !kIsWeb) {
        superBackendBridge.installHttpTransport();
      }
    }
    _datasources ??= DatasourceRegistry(this, _providers!);
  }

  final _bindings = <String, JsonRepositoryBinding>{};
  final _activeBindings = <Object, Set<String>>{};
  final _documentCache = <String, Object?>{};
  final _memoryRepositories = <String, Object?>{};
  final _memoryRepositoryCallbacks = <String, ValueChanged<ChangeContext>?>{};
  late final _calculatedEngine = CalculatedAttributeEngine.forStore(
    document: _calculatedDocument,
    onAsyncValue: _changed,
    jsEvaluator: jsEvaluator,
  );
  JsRepositoryActionEvaluator? _ownedScriptEvaluator;
  JsRepositoryActionEvaluator get _scriptEvaluator {
    final injected = jsEvaluator;
    if (injected case final JsRepositoryActionEvaluator evaluator) {
      return evaluator;
    }
    return _ownedScriptEvaluator ??= QuickJsCalculatedEvaluator();
  }

  late final _calculatedFolder =
      JsonDefinitionFolder<RepositoryCalculatedAttributesDocument>(
        directory: () =>
            Directory('${directory.path}${Platform.pathSeparator}calculated'),
        ofOne: 'd’attributs calculés',
        plural: 'attributs calculés',
        maxFiles: 500,
        decode: RepositoryCalculatedAttributesDocument.fromJson,
        encode: (doc) => doc.toJson(),
        idOf: (doc) => doc.repositoryId,
        isValidId: isValidRepositoryId,
      );
  bool _allCalculatedLoaded = false;
  Future<void>? _loadingAllCalculated;
  final _loadedCalculatedRepos = <String>{};
  late final _schemasFolder =
      JsonDefinitionFolder<RepositoryJsonSchemaDocument>(
        directory: () =>
            Directory('${directory.path}${Platform.pathSeparator}schemas'),
        ofOne: 'de JSON Schema',
        plural: 'JSON Schemas',
        maxFiles: 500,
        decode: RepositoryJsonSchemaDocument.fromJson,
        encode: (doc) => doc.toJson(),
        idOf: (doc) => doc.repositoryId,
        isValidId: isValidRepositoryId,
      );
  bool _allSchemasLoaded = false;
  Future<void>? _loadingAllSchemas;
  final _loadedSchemaRepos = <String>{};
  final _schemasByRepoId = <String, RepositoryJsonSchemaDocument>{};
  final _codeSchemaRepoIds = <String>{};
  Map<String, _RegisteredRepositoryPersistence>? _persistentRepositoryState;
  Map<String, _RegisteredRepositoryPersistence> get _persistentRepositories =>
      _persistentRepositoryState ??= {};
  final _loadingDocuments = <String, Future<Object?>>{};
  Map<String, String>? _idToNameCache;
  Future<Map<String, String>>? _loadingCatalog;
  int _activeMutations = 0;

  /// Indique si au moins une écriture ou mutation exclusive est en cours.
  bool get hasActiveMutations => _activeMutations > 0;

  /// Registers an application-provided repository without writing it to disk.
  void registerRepository(RepositoryImpl repository) {
    if (_memoryRepositories.containsKey(repository.id)) {
      throw ArgumentError.value(
        repository.id,
        'repository.id',
        'Repository déjà enregistré.',
      );
    }
    final document = _deepCloneJson(repository.json);
    if (repository.jsonSchema case final codeSchema?) {
      final normalized = JsonSchemaValidator.validateSchemaDefinition(
        codeSchema,
      );
      JsonSchemaValidator.assertValid(
        repositoryId: repository.id,
        document: document,
        schema: normalized,
      );
      _schemasByRepoId[repository.id] = RepositoryJsonSchemaDocument(
        repositoryId: repository.id,
        schema: normalized,
      );
      _codeSchemaRepoIds.add(repository.id);
      _loadedSchemaRepos.add(repository.id);
    }
    _memoryRepositories[repository.id] = document;
    _memoryRepositoryCallbacks[repository.id] = repository.onChanged;
    _loadingDocuments.remove(repository.id);
    _calculatedEngine.registerRepository(
      repository.id,
      repository._calculatedAttributes,
    );
    if (repository._jsCalculatedAttributes.isNotEmpty) {
      _calculatedEngine.registerJsAttributes(
        repository.id,
        repository._jsCalculatedAttributes,
      );
    }
    _loadedCalculatedRepos.add(repository.id);
    _loadedSchemaRepos.add(repository.id);
    repository._registered = true;
    _documentCache[repository.id] = document;
    _idToNameCache?[repository.id] = repository.id;
    _changed();
  }

  /// Enregistre un repository applicatif et restaure son document s'il existe.
  ///
  /// Le fichier est `registered/<id>.json` dans [directory]. Par défaut,
  /// chaque modification est enregistrée avant d'être publiée. Avec
  /// [autoSave] désactivé, [saveRepository] effectue les écritures explicites.
  /// Retourne `true` si un document existant a été chargé.
  Future<bool> registerPersistentRepository(
    RepositoryImpl repository, {
    bool autoSave = true,
  }) => _exclusive(() async {
    if (_memoryRepositories.containsKey(repository.id)) {
      throw ArgumentError.value(
        repository.id,
        'repository.id',
        'Repository déjà enregistré.',
      );
    }
    final catalog = await _catalog();
    if (catalog.any(
      (entry) =>
          entry.id == repository.id ||
          entry.name.toLowerCase() == repository.id,
    )) {
      throw const FormatException(
        'Un repository utilise déjà cet identifiant ou ce nom.',
      );
    }
    final persistence = _RegisteredRepositoryPersistence(
      file: File(
        '${directory.path}${Platform.pathSeparator}registered'
        '${Platform.pathSeparator}${repository.id}.json',
      ),
      autoSave: autoSave,
    );
    final text = await _readRegisteredText(persistence.file);
    final document = text == null
        ? repository.json
        : await _decodeRegisteredDocumentAsync(text);
    final effectiveSchema =
        repository.jsonSchema ?? _schemasByRepoId[repository.id]?.schema;
    if (effectiveSchema != null) {
      JsonSchemaValidator.assertValid(
        repositoryId: repository.id,
        document: document,
        schema: effectiveSchema,
      );
    }
    persistence.savedText = text;
    if (autoSave && text == null) {
      await _writeRegisteredDocument(persistence, document);
    }
    if (_memoryRepositories.containsKey(repository.id)) {
      throw ArgumentError.value(
        repository.id,
        'repository.id',
        'Repository déjà enregistré.',
      );
    }
    final persistedJs = _calculatedEngine.jsAttributesOf(repository.id);
    final effectiveJs = persistedJs.isNotEmpty
        ? persistedJs
        : repository._jsCalculatedAttributes;
    if (persistedJs.isEmpty &&
        autoSave &&
        repository._jsCalculatedAttributes.isNotEmpty) {
      await _calculatedFolder.serial(
        () => _calculatedFolder.write(
          RepositoryCalculatedAttributesDocument(
            repositoryId: repository.id,
            attributes: repository._jsCalculatedAttributes,
          ),
        ),
      );
    }
    _persistentRepositories[repository.id] = persistence;
    registerRepository(
      RepositoryImpl(
          id: repository.id,
          json: document,
          onChanged: repository.onChanged,
          jsonSchema: repository.jsonSchema,
        )
        .._calculatedAttributes.addAll(repository._calculatedAttributes)
        .._jsCalculatedAttributes.addAll(effectiveJs),
    );
    repository._registered = true;
    return text != null;
  });

  /// Enregistre explicitement l'état courant d'un repository persistant.
  ///
  /// Les liaisons en attente sont d'abord vidées. Une modification externe
  /// du fichier depuis le dernier chargement ou enregistrement est refusée.
  Future<void> saveRepository(String repositoryId) async {
    await flushBindings();
    await _exclusive(() async {
      final persistence = _registeredPersistenceOf(repositoryId);
      await _assertValidDocument(
        repositoryId,
        _memoryRepositories[repositoryId],
      );
      await _writeRegisteredDocument(
        persistence,
        _memoryRepositories[repositoryId],
      );
    });
  }

  /// Recharge un repository persistant et notifie ses composants liés.
  ///
  /// Les modifications locales non enregistrées sont protégées, sauf si
  /// [discardChanges] vaut `true`. Le callback reçoit un chemin vide lorsque
  /// le document entier a changé.
  Future<void> loadRepository(
    String repositoryId, {
    bool discardChanges = false,
  }) async {
    await flushBindings();
    await _exclusive(() async {
      final persistence = _registeredPersistenceOf(repositoryId);
      final text = await _readRegisteredText(persistence.file);
      if (text == null) {
        throw FileSystemException(
          'Fichier du repository persistant introuvable.',
          persistence.file.path,
        );
      }
      final document = await _decodeRegisteredDocumentAsync(text);
      await _assertValidDocument(repositoryId, document);
      final previous = _memoryRepositories[repositoryId];
      final savedText = persistence.savedText;
      if (!discardChanges &&
          (savedText == null ||
              !jsonEquals(
                previous,
                await _decodeRegisteredDocumentAsync(savedText),
              ))) {
        throw const FormatException(
          'Le repository contient des modifications non enregistrées.',
        );
      }
      _memoryRepositories[repositoryId] = document;
      _documentCache[repositoryId] = document;
      _invalidateCalculated(repositoryId, '');
      persistence.savedText = text;
      _changed();
      _notifyMemoryRepositoryChanged(
        repositoryId: repositoryId,
        path: '',
        oldValue: previous,
        newValue: document,
        isReload: true,
      );
    });
  }

  _RegisteredRepositoryPersistence _registeredPersistenceOf(String id) {
    final persistence = _persistentRepositories[id];
    if (persistence == null || !_memoryRepositories.containsKey(id)) {
      throw ArgumentError.value(
        id,
        'repositoryId',
        'Repository non persistant.',
      );
    }
    return persistence;
  }

  /// Indique si [repositoryId] est un repository applicatif enregistré (mémoire pure ou persistant).
  bool isRegisteredRepository(String repositoryId) =>
      _memoryRepositories.containsKey(repositoryId);

  /// Indique si un repository applicatif est associé à un fichier persistant.
  bool isPersistentRepository(String repositoryId) =>
      _persistentRepositoryState?.containsKey(repositoryId) ?? false;

  /// Indique si le repository applicatif existe uniquement en mémoire.
  bool isMemoryOnlyRepository(String repositoryId) =>
      _memoryRepositories.containsKey(repositoryId) &&
      !isPersistentRepository(repositoryId);

  Future<String?> _readRegisteredText(File file) async {
    final parentType = await FileSystemEntity.type(
      file.parent.path,
      followLinks: false,
    );
    if (parentType == FileSystemEntityType.notFound) return null;
    if (parentType != FileSystemEntityType.directory) {
      throw FileSystemException(
        'Dossier des repositories applicatifs invalide ou lien refusé.',
        file.parent.path,
      );
    }
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) return null;
    if (type != FileSystemEntityType.file) {
      throw FileSystemException(
        'Fichier du repository persistant invalide ou lien refusé.',
        file.path,
      );
    }
    return file.readAsString();
  }

  Future<Map<String, Object?>> _decodeRegisteredDocumentAsync(
    String text,
  ) async {
    final document = await _decodeAsync(text);
    if (document is! Map<String, dynamic>) {
      throw const FormatException(
        'Le repository applicatif doit être un objet JSON.',
      );
    }
    return Map<String, Object?>.from(document);
  }

  Future<void> _writeRegisteredDocument(
    _RegisteredRepositoryPersistence persistence,
    Object? document,
  ) async {
    if (document is! Map<String, Object?>) {
      throw const FormatException(
        'Le repository applicatif doit être un objet JSON.',
      );
    }
    final file = persistence.file;
    if (await _readRegisteredText(file) != persistence.savedText) {
      throw const FormatException(
        'Le repository a été modifié sur le disque. Rechargez-le avant '
        'de réessayer.',
      );
    }
    final text = await _encodeAsync(document);
    if (text == persistence.savedText) return;
    await file.parent.create(recursive: true);
    if (await _readRegisteredText(file) != persistence.savedText) {
      throw const FormatException(
        'Le repository a été modifié sur le disque. Rechargez-le avant '
        'de réessayer.',
      );
    }
    final random = Random.secure();
    final suffix = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final temporary = File('${file.path}.$suffix.tmp');
    await temporary.create(exclusive: true);
    try {
      await temporary.writeAsString(text, flush: true);
      if (await _readRegisteredText(file) != persistence.savedText) {
        throw const FormatException(
          'Le repository a été modifié sur le disque. Rechargez-le avant '
          'de réessayer.',
        );
      }
      await temporary.rename(file.path);
      persistence.savedText = text;
    } finally {
      if (await FileSystemEntity.type(temporary.path, followLinks: false) ==
          FileSystemEntityType.file) {
        await temporary.delete();
      }
    }
  }

  Future<void> _saveRegisteredAutomatically(String id, Object? document) async {
    final persistence = _persistentRepositories[id];
    if (persistence != null && persistence.autoSave) {
      await _writeRegisteredDocument(persistence, document);
    }
  }

  /// Vide le cache mémoire des documents JSON (ou uniquement celui de
  /// [repositoryId] s'il est précisé) afin de forcer une relecture sur disque.
  void invalidateCache([String? repositoryId]) {
    if (repositoryId == null) {
      _documentCache.clear();
      _loadingDocuments.clear();
      _idToNameCache = null;
      _calculatedEngine.invalidateAll();
    } else {
      _documentCache.remove(repositoryId);
      _invalidateCalculated(repositoryId, '');
    }
  }

  void _invalidateCalculated(String repositoryId, String path) {
    _loadingDocuments.remove(repositoryId);
    _calculatedEngine.invalidateForChange(path, repositoryId: repositoryId);
  }

  /// Runtime selections and bound components of [repositoryId]'s arrays.
  JsonRepositoryBinding bindingOf(String repositoryId) => _bindings.putIfAbsent(
    repositoryId,
    () => JsonRepositoryBinding(repositoryId),
  );

  /// Enregistre les identifiants de repositories utilisés par un bind actif [owner].
  void registerBindings(Object owner, Iterable<String?> repositoryIds) {
    final ids = {
      for (final id in repositoryIds)
        if (id != null && id.isNotEmpty) id,
    };
    if (ids.isEmpty) {
      _activeBindings.remove(owner);
    } else {
      _activeBindings[owner] = ids;
    }
  }

  /// Désenregistre les liaisons actives associées à [owner].
  void unregisterBindings(Object owner) => _activeBindings.remove(owner);

  /// Indique si [repositoryId] est actuellement utilisé par un bind actif du store.
  bool isRepositoryBound(String repositoryId) =>
      (_bindings[repositoryId]?.isBound ?? false) ||
      _activeBindings.values.any((ids) => ids.contains(repositoryId));

  /// Indique si le repository [name] est utilisé par un bind actif du store,
  /// par une liaison configurée dans [appearance] ou par un provider.
  Future<bool> isRepositoryInUse(String name, {Appearance? appearance}) =>
      _exclusive(() => _isRepositoryInUse(name, appearance: appearance));

  Future<bool> _isRepositoryInUse(String name, {Appearance? appearance}) async {
    final validated = validateName(name);
    final String id;
    if (_memoryRepositories.containsKey(validated)) {
      id = validated;
    } else {
      final idFile = _idFile(validated);
      if (await FileSystemEntity.type(idFile.path, followLinks: false) !=
          FileSystemEntityType.file) {
        return false;
      }
      id = (await idFile.readAsString()).trim();
      if (id.isEmpty) return false;
    }
    return isRepositoryBound(id) ||
        (appearance?.usesRepository(id) ?? false) ||
        (_providers?.usesRepository(id) ?? false) ||
        (_datasources?.usesRepository(id) ?? false);
  }

  Future<void> _pending = Future.value();
  final Object _flushers = <Future<void> Function()>{};
  Set<Future<void> Function()>? _migratedFlushers;
  Map<Future<void> Function(), String? Function()>? _flusherErrors;
  bool _disposed = false;

  Set<Future<void> Function()> get _activeFlushers {
    final flushers = _flushers;
    if (flushers is Set<Future<void> Function()>) return flushers;
    // Une session rechargée à chaud peut encore contenir l'ancienne map.
    if (flushers is Map<Future<void> Function(), String? Function()?>) {
      final migrated = _migratedFlushers;
      if (migrated != null) return migrated;
      final errors = _flusherErrors ??= {};
      for (final entry in flushers.entries) {
        final pendingError = entry.value;
        if (pendingError != null) errors[entry.key] = pendingError;
      }
      return _migratedFlushers = flushers.keys.toSet();
    }
    throw StateError('Collection de liaisons en attente invalide.');
  }

  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = Completer<T>();
    _activeMutations++;
    _pending = _pending.then((_) async {
      try {
        result.complete(await action());
      } catch (error, stack) {
        result.completeError(error, stack);
      } finally {
        _activeMutations--;
      }
    });
    return result.future;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _notifyMemoryRepositoryChanged({
    required String repositoryId,
    required String path,
    required Object? oldValue,
    required Object? newValue,
    String? componentId,
    bool isReload = false,
  }) {
    if (jsonEquals(oldValue, newValue)) return;
    _memoryRepositoryCallbacks[repositoryId]?.call(
      ChangeContext(
        repositoryId: repositoryId,
        path: path,
        oldValue: oldValue,
        newValue: newValue,
        componentId: componentId,
        isReload: isReload,
      ),
    );
  }

  /// Enregistre une liaison et, si fourni, son éventuel échec non résolu.
  void addFlusher(
    Future<void> Function() flush, {
    String? Function()? pendingError,
  }) {
    _activeFlushers.add(flush);
    if (pendingError == null) {
      _flusherErrors?.remove(flush);
    } else {
      (_flusherErrors ??= {})[flush] = pendingError;
    }
  }

  /// Désenregistre une liaison de la synchronisation des saisies en attente.
  void removeFlusher(Future<void> Function() flush) {
    _activeFlushers.remove(flush);
    _flusherErrors?.remove(flush);
  }

  /// Enregistre les saisies liées ou signale celles qui restent en échec.
  Future<void> flushBindings() async {
    final flushers = {
      for (final flusher in _activeFlushers) flusher: _flusherErrors?[flusher],
    };
    await Future.wait([for (final flusher in flushers.keys) flusher()]);
    for (final pendingError in flushers.values) {
      final error = pendingError?.call();
      if (error != null) throw FormatException(error);
    }
  }

  /// Signale une erreur typée sur ce store (affichée dans l'IHM et journalisée pour l'IA).
  void reportBindingError(
    String message, {
    DebugErrorCategory category = DebugErrorCategory.binding,
    DebugSeverity? severity,
    String? componentId,
    String? source,
    Object? stackTrace,
    bool visibleInUi = true,
  }) {
    if (_disposed) return;
    final resolvedSeverity = severity ?? category.defaultSeverity;
    errorReports.value = RepositoryErrorReport(
      message: message,
      category: category,
      severity: resolvedSeverity,
      timestamp: DateTime.now(),
      componentId: componentId,
      source: source,
      stackTrace: stackTrace,
      visibleInUi: visibleInUi,
    );
    errors.value = message;
    VibeDebugCapture.recordTypedError(
      message: message,
      category: category,
      severity: resolvedSeverity,
      stackTrace: stackTrace,
      componentId: componentId,
      source: source ?? 'JsonRepositoryStore',
      visibleInUi: visibleInUi,
    );
  }

  @override
  void dispose() {
    _disposed = true;
    _datasources?.dispose();
    _providers?.dispose();
    final backend = _superBackend;
    if (backend != null) unawaited(backend.close());
    _calculatedEngine.dispose();
    _ownedScriptEvaluator?.dispose();
    _ownedScriptEvaluator = null;
    errorReports.dispose();
    errors.dispose();
    for (final binding in _bindings.values) {
      binding.dispose();
    }
    super.dispose();
  }

  static String validateName(String value) {
    final name = value.trim();
    if (name.isEmpty ||
        name.endsWith('.') ||
        RegExp(r'[<>:"/\\|?*\x00-\x1f]').hasMatch(name) ||
        RegExp(
          r'^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)',
          caseSensitive: false,
        ).hasMatch(name)) {
      throw const FormatException('Nom de repository invalide.');
    }
    return name;
  }

  File _file(String name) => File(
    '${directory.path}${Platform.pathSeparator}${validateName(name)}.json',
  );

  File _idFile(String name) => File('${_file(name).path}.id');

  /// Assigned once, outside the editable JSON, and preserved when renamed.
  /// Existing repositories receive their ID on first access.
  Future<String> idOf(String name) => _exclusive(() => _idOf(name));

  Future<String> _idOf(String name) async {
    if (_memoryRepositories.containsKey(name)) return name;
    final jsonFile = _file(name);
    if (await FileSystemEntity.type(jsonFile.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException(
        'Fichier JSON introuvable ou lien refusé.',
        jsonFile.path,
      );
    }
    final file = _idFile(name);
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      final random = Random.secure();
      final id = List.generate(
        16,
        (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
      ).join();
      await file.create(exclusive: true);
      await file.writeAsString(id, flush: true);
      return id;
    }
    if (type != FileSystemEntityType.file) {
      throw FileSystemException('Fichier d’identifiant invalide.', file.path);
    }
    final id = await file.readAsString();
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) {
      throw const FormatException(
        'Identifiant technique corrompu : restaurez le fichier .json.id '
        'depuis une sauvegarde.',
      );
    }
    return id;
  }

  Future<List<String>> list() async {
    await directory.create(recursive: true);
    final names = <String>{..._memoryRepositories.keys};
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is! File || !entity.path.endsWith('.json')) continue;
      final filename = entity.uri.pathSegments.last;
      names.add(filename.substring(0, filename.length - 5));
    }
    final result = names.toList();
    result.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return result;
  }

  Future<List<JsonRepositoryEntry>> catalog() => _exclusive(_catalog);

  Future<List<JsonRepositoryEntry>> _catalog() async {
    await ensureCalculatedAttributesLoaded();
    await ensureSchemasLoaded();
    final names = await list();
    final entries = <JsonRepositoryEntry>[];
    final ids = <String>{};
    final idToName = <String, String>{};
    for (final name in names) {
      final id = await _idOf(name);
      if (!ids.add(id)) {
        _idToNameCache = null;
        _documentCache.clear();
        throw const FormatException('ID technique de repository dupliqué.');
      }
      entries.add((name: name, id: id));
      idToName[id] = name;
    }
    entries.sort(
      (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
    );
    _idToNameCache = idToName;
    return entries;
  }

  Future<Map<String, String>> _ensureCatalogMap() {
    final cached = _idToNameCache;
    if (cached != null) return Future.value(cached);
    final inFlight = _loadingCatalog;
    if (inFlight != null) return inFlight;
    final future = () async {
      try {
        await _catalog();
        return _idToNameCache!;
      } finally {
        _loadingCatalog = null;
      }
    }();
    _loadingCatalog = future;
    return future;
  }

  Future<String> _resolveNameOf(String id) async {
    final cached = _idToNameCache?[id];
    if (cached != null) return cached;
    final map = await _ensureCatalogMap();
    final name = map[id];
    if (name == null) {
      throw const FormatException('Repository lié introuvable.');
    }
    return name;
  }

  Future<String> _nameOf(String id) async {
    if (_memoryRepositories.containsKey(id)) return id;
    final matches = (await _catalog()).where((entry) => entry.id == id);
    if (matches.isEmpty) {
      throw const FormatException('Repository lié introuvable.');
    }
    return matches.single.name;
  }

  Object? _decode(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      // Parser diagnostics can contain repository data, including passwords.
      throw const FormatException('Le repository contient un JSON invalide.');
    }
  }

  static String _encode(Object? document) =>
      '${const JsonEncoder.withIndent('  ').convert(document)}\n';

  static bool _exceedsNodeLimit(Object? root, int limit) {
    var count = 0;
    bool visit(Object? node) {
      if (++count >= limit) return true;
      if (node is Map) {
        for (final value in node.values) {
          if (visit(value)) return true;
        }
      } else if (node is List) {
        for (final item in node) {
          if (visit(item)) return true;
        }
      }
      return false;
    }

    return visit(root);
  }

  Future<Object?> _decodeAsync(String text) =>
      text.length >= isolateThresholdBytes
      ? runInBackgroundIsolate(() => _decodeRepositoryJsonInIsolate(text))
      : Future<Object?>.value(_decode(text));

  Future<String> _encodeAsync(Object? document) {
    final nodeLimit = isolateThresholdBytes <= 0
        ? 1
        : (isolateThresholdBytes ~/ 128).clamp(16, 512);
    if (_exceedsNodeLimit(document, nodeLimit)) {
      return runInBackgroundIsolate(
        () => _encodeRepositoryJsonInIsolate(document),
      );
    }
    return Future<String>.value(_encode(document));
  }

  Future<Object?> _getDocument(String repoId) async {
    if (_activeMutations > 0) {
      await _pending;
      await Future<void>.delayed(Duration.zero);
    }
    if (_documentCache.containsKey(repoId)) {
      return _documentCache[repoId];
    }
    if (_memoryRepositories.containsKey(repoId)) {
      return _documentCache[repoId] = _memoryRepositories[repoId];
    }
    final inFlight = _loadingDocuments[repoId];
    if (inFlight != null) {
      return inFlight;
    }
    late final Future<Object?> future;
    future = () async {
      try {
        final name = await _resolveNameOf(repoId);
        final root = await _decodeAsync(await read(name));
        if (!identical(_loadingDocuments[repoId], future)) {
          return await _getDocument(repoId);
        }
        _documentCache[repoId] = root;
        return root;
      } finally {
        if (identical(_loadingDocuments[repoId], future)) {
          _loadingDocuments.remove(repoId);
        }
      }
    }();
    _loadingDocuments[repoId] = future;
    return future;
  }

  /// Précharge en mémoire le catalogue et les documents JSON des repositories
  /// existants afin de permettre un binding synchrone dès le premier frame.
  Future<void> preload() async {
    if (isInMemoryOnly) return;
    try {
      await ensureCalculatedAttributesLoaded();
      await ensureSchemasLoaded();
      if (await FileSystemEntity.type(directory.path, followLinks: false) !=
          FileSystemEntityType.directory) {
        return;
      }
      final map = await _ensureCatalogMap();
      await Future.wait([
        for (final id in map.keys)
          _getDocument(id).then<void>((_) {}, onError: (_) {}),
      ]);
    } catch (_) {
      // Les erreurs de lecture ou de format sont gérées par les composants liés.
    }
  }

  /// Charge les définitions JavaScript persistées dans `calculated/<id>.json`.
  Future<void> ensureCalculatedAttributesLoaded() {
    if (isInMemoryOnly || _allCalculatedLoaded) {
      _allCalculatedLoaded = true;
      return Future.value();
    }
    final inFlight = _loadingAllCalculated;
    if (inFlight != null) return inFlight;
    final future = _calculatedFolder
        .serial(() async {
          if (_allCalculatedLoaded || _disposed) return;
          final result = await _calculatedFolder.readAll(
            describe: (error) => error.toString(),
          );
          if (_disposed) return;
          for (final entry in result.loaded.entries) {
            if (_loadedCalculatedRepos.contains(entry.key) &&
                isMemoryOnlyRepository(entry.key)) {
              continue;
            }
            try {
              _calculatedEngine.registerJsAttributes(
                entry.key,
                entry.value.attributes,
              );
              _loadedCalculatedRepos.add(entry.key);
            } on FormatException catch (error) {
              reportBindingError(error.message);
            }
          }
          _allCalculatedLoaded = true;
        })
        .whenComplete(() => _loadingAllCalculated = null);
    _loadingAllCalculated = future;
    return future;
  }

  /// Définitions JavaScript actuellement enregistrées pour [repositoryId].
  List<CalculatedAttributeDefinition> jsCalculatedAttributesOf(
    String repositoryId,
  ) => _calculatedEngine.jsAttributesOf(repositoryId);

  /// Lit les définitions JavaScript de [repositoryId] après chargement disque.
  Future<List<CalculatedAttributeDefinition>> readCalculatedAttributes(
    String repositoryId,
  ) async {
    await ensureCalculatedAttributesLoaded();
    return _calculatedEngine.jsAttributesOf(repositoryId);
  }

  /// Enregistre et persiste les définitions JavaScript de [repositoryId].
  Future<void> saveCalculatedAttributes(
    String repositoryId,
    List<CalculatedAttributeDefinition> definitions,
  ) => _exclusive(() async {
    await ensureCalculatedAttributesLoaded();
    final catalog = await _catalog();
    final exists =
        _memoryRepositories.containsKey(repositoryId) ||
        catalog.any((entry) => entry.id == repositoryId);
    if (!exists) {
      throw const FormatException('Repository introuvable.');
    }
    final doc = RepositoryCalculatedAttributesDocument(
      repositoryId: repositoryId,
      attributes: definitions,
    );
    final previous = _calculatedEngine.jsAttributesOf(repositoryId);
    _calculatedEngine.registerJsAttributes(repositoryId, doc.attributes);
    try {
      await _calculatedFolder.serial(
        () => doc.attributes.isEmpty
            ? _calculatedFolder.delete(repositoryId)
            : _calculatedFolder.write(doc),
      );
    } catch (_) {
      _calculatedEngine.registerJsAttributes(repositoryId, previous);
      rethrow;
    }
    _loadedCalculatedRepos.add(repositoryId);
    _changed();
  });

  /// Charge les JSON Schemas persistés dans `schemas/<id>.json`.
  Future<void> ensureSchemasLoaded() {
    if (isInMemoryOnly || _allSchemasLoaded) {
      _allSchemasLoaded = true;
      return Future.value();
    }
    final inFlight = _loadingAllSchemas;
    if (inFlight != null) return inFlight;
    final future = _schemasFolder
        .serial(() async {
          if (_allSchemasLoaded || _disposed) return;
          final result = await _schemasFolder.readAll(
            describe: (error) => error.toString(),
          );
          if (_disposed) return;
          for (final entry in result.loaded.entries) {
            if (_codeSchemaRepoIds.contains(entry.key) ||
                (_loadedSchemaRepos.contains(entry.key) &&
                    isMemoryOnlyRepository(entry.key))) {
              continue;
            }
            try {
              JsonSchemaValidator.validateSchemaDefinition(entry.value.schema);
              _schemasByRepoId[entry.key] = entry.value;
              _loadedSchemaRepos.add(entry.key);
            } on FormatException catch (error) {
              reportBindingError(error.message);
            }
          }
          _allSchemasLoaded = true;
        })
        .whenComplete(() => _loadingAllSchemas = null);
    _loadingAllSchemas = future;
    return future;
  }

  /// Indique si le JSON Schema de [repositoryId] est figé dans le code via
  /// [RepositoryImpl.jsonSchema].
  bool isCodeJsonSchema(String repositoryId) =>
      _codeSchemaRepoIds.contains(repositoryId);

  /// Retourne le JSON Schema actuellement en cache pour [repositoryId], ou `null`.
  Map<String, Object?>? jsonSchemaOf(String repositoryId) =>
      _schemasByRepoId[repositoryId]?.schema;

  /// Lit le JSON Schema associé à [repositoryId] après chargement disque.
  Future<Map<String, Object?>?> readJsonSchema(String repositoryId) async {
    await ensureSchemasLoaded();
    return _schemasByRepoId[repositoryId]?.schema;
  }

  /// Associe ou met à jour le JSON Schema de [repositoryId] (ou le supprime si
  /// [schema] vaut `null`).
  ///
  /// Par défaut ([validateCurrentDocument] = `true`), le document actuel du
  /// repository est validé contre [schema] avant d'accepter l'association.
  Future<void> saveJsonSchema(
    String repositoryId,
    Map<String, Object?>? schema, {
    bool validateCurrentDocument = true,
  }) => _exclusive(() async {
    await ensureSchemasLoaded();
    if (_codeSchemaRepoIds.contains(repositoryId)) {
      throw const FormatException(
        'Le JSON Schema déclaré par l’application sur ce repository ne peut '
        'pas être modifié.',
      );
    }
    final catalog = await _catalog();
    final exists =
        _memoryRepositories.containsKey(repositoryId) ||
        catalog.any((entry) => entry.id == repositoryId);
    if (!exists) {
      throw const FormatException('Repository introuvable.');
    }

    final previous = _schemasByRepoId[repositoryId];
    if (schema == null) {
      _schemasByRepoId.remove(repositoryId);
      _loadedSchemaRepos.remove(repositoryId);
      try {
        await _schemasFolder.serial(() => _schemasFolder.delete(repositoryId));
      } catch (_) {
        if (previous != null) {
          _schemasByRepoId[repositoryId] = previous;
          _loadedSchemaRepos.add(repositoryId);
        }
        rethrow;
      }
      _changed();
      return;
    }

    final normalizedSchema = JsonSchemaValidator.validateSchemaDefinition(
      schema,
    );
    final doc = RepositoryJsonSchemaDocument(
      repositoryId: repositoryId,
      schema: normalizedSchema,
    );

    if (validateCurrentDocument) {
      final currentDoc = _memoryRepositories.containsKey(repositoryId)
          ? _memoryRepositories[repositoryId]
          : await _decodeAsync(await read(await _nameOf(repositoryId)));
      JsonSchemaValidator.assertValid(
        repositoryId: repositoryId,
        document: currentDoc,
        schema: doc.schema,
      );
    }

    _schemasByRepoId[repositoryId] = doc;
    _loadedSchemaRepos.add(repositoryId);
    try {
      await _schemasFolder.serial(() => _schemasFolder.write(doc));
    } catch (_) {
      if (previous == null) {
        _schemasByRepoId.remove(repositoryId);
        _loadedSchemaRepos.remove(repositoryId);
      } else {
        _schemasByRepoId[repositoryId] = previous;
      }
      rethrow;
    }
    _changed();
  });

  /// Valide [document] contre le JSON Schema en cache de [repositoryId] (ou
  /// [schemaOverride] s'il est fourni).
  JsonSchemaValidationResult validateDocumentAgainstSchema(
    String repositoryId,
    Object? document, {
    Map<String, Object?>? schemaOverride,
  }) {
    final schema = schemaOverride ?? _schemasByRepoId[repositoryId]?.schema;
    if (schema == null) return JsonSchemaValidationResult.valid;
    return JsonSchemaValidator.validate(document, schema);
  }

  /// Charge le schéma et le document de [repositoryId] puis retourne le
  /// résultat de validation complet.
  Future<JsonSchemaValidationResult> validateRepository(
    String repositoryId,
  ) async {
    await ensureSchemasLoaded();
    final schema = _schemasByRepoId[repositoryId]?.schema;
    if (schema == null) return JsonSchemaValidationResult.valid;
    final document = await readDocument(repositoryId);
    return JsonSchemaValidator.validate(document, schema);
  }

  Future<void> _assertValidDocument(
    String repositoryId,
    Object? document,
  ) async {
    if (!_allSchemasLoaded && !_loadedSchemaRepos.contains(repositoryId)) {
      await ensureSchemasLoaded();
    }
    final schema = _schemasByRepoId[repositoryId]?.schema;
    if (schema == null) return;
    JsonSchemaValidator.assertValid(
      repositoryId: repositoryId,
      document: document,
      schema: schema,
    );
  }

  /// Évalue ponctuellement une formule JS sans la persister ni la mettre en cache.
  Future<Object?> testCalculatedAttribute(
    String repositoryId,
    CalculatedAttributeDefinition definition, {
    List<int> indices = const [],
  }) async {
    await ensureCalculatedAttributesLoaded();
    return _calculatedEngine.evaluateAdHocJs(
      repositoryId: repositoryId,
      definition: definition,
      indices: indices,
    );
  }

  /// Exécute un comportement JavaScript et applique ses écritures et
  /// suppressions en une seule transaction atomique du repository, puis les
  /// éventuelles sélections demandées via `ctx.select(...)`.
  ///
  /// API exposée au script sous `ctx` :
  /// - `ctx.get(path, repositoryId?, defaultValue?)` : lecture seule
  ///   cross-repository (avec résolution `[?]` et attributs calculés `@`) ;
  /// - `ctx.set(path, value)` : écriture JSON (hors `@...`) ;
  /// - `ctx.removeAt(arrayPath, index)` / `ctx.remove(path)` : suppression
  ///   d'élément de tableau ;
  /// - `ctx.select(arrayPath, index, repositoryId?)` : sélection de ligne.
  Future<void> runJavaScriptAction({
    required String repositoryId,
    required String code,
    JsonListScope? scope,
    Map<String, Object?> eventData = const {},
    String? componentId,
  }) async {
    JsonTextBinding(repositoryId: repositoryId, path: '_').validate();
    if (code.trim().isEmpty) {
      throw const FormatException(
        'Le script JavaScript ne peut pas être vide.',
      );
    }
    final expectedDocument = await readDocument(repositoryId);
    final extraDocs = <String, Object?>{};

    Future<Object?> readScriptValue(
      String rawPath,
      String? targetRepoId,
    ) async {
      final explicitRepo =
          targetRepoId != null && targetRepoId.trim().isNotEmpty
          ? targetRepoId.trim()
          : null;
      final target = explicitRepo ?? repositoryId;
      JsonTextBinding(repositoryId: target, path: rawPath).validate();
      final effectiveScope =
          target == repositoryId &&
              (scope?.repositoryId == null ||
                  scope?.repositoryId == repositoryId)
          ? scope
          : null;
      final selected = JsonListScope.resolveSelected(
        JsonTextBinding(repositoryId: target, path: rawPath),
        effectiveScope,
        this,
      );
      final binding = selected.binding;
      if (binding == null) return null;
      binding.validateResolved();
      if (JsonTextBinding.isCalculatedPath(binding.path)) {
        if (!_allCalculatedLoaded && !_loadedCalculatedRepos.contains(target)) {
          await ensureCalculatedAttributesLoaded();
        }
        return _calculatedEngine.read(binding.path, repositoryId: target);
      }
      final Object? doc;
      if (target == repositoryId) {
        doc = expectedDocument;
      } else if (extraDocs.containsKey(target)) {
        doc = extraDocs[target];
      } else {
        doc = await readDocument(target);
        extraDocs[target] = doc;
      }
      return JsonAttributePath(binding.path).readNode(doc);
    }

    final evaluator = _scriptEvaluator;
    final JsRepositoryActionResult actionResult;
    if (evaluator case final JsRepositoryRichActionEvaluator richEvaluator) {
      actionResult = await richEvaluator.executeRichAction(
        code: code,
        rootData: expectedDocument,
        eventData: eventData,
        repositoryId: repositoryId,
        readValue: readScriptValue,
      );
    } else {
      final writes = await evaluator.executeAction(
        code: code,
        rootData: expectedDocument,
        eventData: eventData,
        repositoryId: repositoryId,
      );
      actionResult = JsRepositoryActionResult(writes: writes);
    }
    if (actionResult.isEmpty) return;

    final resolvedWrites = <JsRepositoryScriptWrite>[];
    for (final write in actionResult.writes) {
      final selected = JsonListScope.resolveSelected(
        JsonTextBinding(repositoryId: repositoryId, path: write.path),
        scope,
        this,
      );
      final binding = selected.binding;
      if (binding == null) {
        throw FormatException(
          'Aucune ligne sélectionnée pour le chemin « ${write.path} ».',
        );
      }
      binding.validateResolved();
      if (JsonTextBinding.isCalculatedPath(binding.path)) {
        throw FormatException(
          'L’attribut calculé « ${binding.path} » est en lecture seule.',
        );
      }
      resolvedWrites.add((path: binding.path, value: write.value));
    }

    final resolvedRemovals = <({String arrayPath, int index})>[];
    for (final removal in actionResult.removals) {
      final removalIndex = removal.index;
      if (removalIndex == null) {
        final pattern = '${removal.arrayPath}[?]';
        final selected = JsonListScope.resolveSelected(
          JsonTextBinding(repositoryId: repositoryId, path: pattern),
          scope,
          this,
        );
        final binding = selected.binding;
        if (binding == null) {
          throw FormatException(
            'Aucune ligne sélectionnée pour le chemin « $pattern ».',
          );
        }
        binding.validateResolved();
        if (JsonTextBinding.isCalculatedPath(binding.path)) {
          throw FormatException(
            'L’attribut calculé « ${binding.path} » est en lecture seule.',
          );
        }
        final steps = JsonAttributePath(binding.path).steps;
        if (steps.length < 2 || steps.last.index == null) {
          throw FormatException(
            'Le chemin de suppression « ${binding.path} » doit désigner un élément de tableau.',
          );
        }
        final arrayPath = _formatPathSteps(steps.sublist(0, steps.length - 1));
        resolvedRemovals.add((arrayPath: arrayPath, index: steps.last.index!));
      } else {
        if (removalIndex < 0) {
          throw RangeError.value(removalIndex, 'index');
        }
        final selected = JsonListScope.resolveSelected(
          JsonTextBinding(repositoryId: repositoryId, path: removal.arrayPath),
          scope,
          this,
        );
        final binding = selected.binding;
        if (binding == null) {
          throw FormatException(
            'Aucune ligne sélectionnée pour le chemin « ${removal.arrayPath} ».',
          );
        }
        binding.validateResolved();
        if (JsonTextBinding.isCalculatedPath(binding.path)) {
          throw FormatException(
            'L’attribut calculé « ${binding.path} » est en lecture seule.',
          );
        }
        resolvedRemovals.add((arrayPath: binding.path, index: removalIndex));
      }
    }

    for (final sel in actionResult.selections) {
      final targetRepo =
          sel.repositoryId != null && sel.repositoryId!.trim().isNotEmpty
          ? sel.repositoryId!.trim()
          : repositoryId;
      JsonTextBinding(repositoryId: targetRepo, path: sel.arrayPath).validate();
      if (JsonTextBinding.isCalculatedPath(sel.arrayPath)) {
        throw FormatException(
          'L’attribut calculé « ${sel.arrayPath} » ne peut pas être sélectionné.',
        );
      }
      if (sel.index < 0) {
        throw RangeError.value(sel.index, 'index');
      }
    }

    if (resolvedWrites.isNotEmpty || resolvedRemovals.isNotEmpty) {
      await _applyScriptWrites(
        repositoryId,
        expectedDocument,
        resolvedWrites,
        removals: resolvedRemovals,
        componentId: componentId,
      );
    }

    for (final sel in actionResult.selections) {
      final targetRepo =
          sel.repositoryId != null && sel.repositoryId!.trim().isNotEmpty
          ? sel.repositoryId!.trim()
          : repositoryId;
      final effectiveScope =
          targetRepo == repositoryId &&
              (scope?.repositoryId == null ||
                  scope?.repositoryId == repositoryId)
          ? scope
          : null;
      final selected = JsonListScope.resolveSelected(
        JsonTextBinding(repositoryId: targetRepo, path: sel.arrayPath),
        effectiveScope,
        this,
      );
      final binding = selected.binding;
      if (binding == null) {
        throw FormatException(
          'Aucune ligne sélectionnée pour le chemin « ${sel.arrayPath} ».',
        );
      }
      binding.validateResolved();
      final resolvedPath = JsonAttributePath(binding.path);
      final template = _arrayTemplateFromResolvedPath(resolvedPath);
      bindingOf(targetRepo)
          .array(template)
          .select(resolvedPath.indices, sel.index);
    }
  }

  static String _formatPathSteps(
    List<({String? key, int? index, bool isWildcard})> steps,
  ) {
    final buffer = StringBuffer();
    for (final step in steps) {
      if (step.key != null) {
        if (buffer.isNotEmpty) buffer.write('.');
        buffer.write(step.key);
      } else {
        buffer.write(step.isWildcard ? '[?]' : '[${step.index}]');
      }
    }
    return buffer.toString();
  }

  static String _arrayTemplateFromResolvedPath(JsonAttributePath path) {
    final buffer = StringBuffer();
    for (final step in path.steps) {
      if (step.key != null) {
        if (buffer.isNotEmpty) buffer.write('.');
        buffer.write(step.key);
      } else {
        buffer.write('[?]');
      }
    }
    return buffer.toString();
  }

  Future<void> _applyScriptWrites(
    String repositoryId,
    Object? expectedDocument,
    List<JsRepositoryScriptWrite> writes, {
    List<({String arrayPath, int index})> removals = const [],
    String? componentId,
  }) => _exclusive(() async {
    Object? current;
    String? name;
    String? originalText;
    final isMemory = _memoryRepositories.containsKey(repositoryId);
    if (isMemory) {
      current = _memoryRepositories[repositoryId];
    } else {
      name = await _nameOf(repositoryId);
      originalText = await read(name);
      current = await _decodeAsync(originalText);
    }
    if (!jsonEquals(current, expectedDocument)) {
      throw const JsonRepositoryConflictException(
        'Le repository a changé pendant l’exécution du script. Réessayez.',
      );
    }

    var updated = _deepCloneJson(current);
    final changedPaths = <String>{};
    for (final write in writes) {
      final binding = JsonTextBinding(
        repositoryId: repositoryId,
        path: write.path,
      )..validateResolved();
      if (JsonTextBinding.isCalculatedPath(binding.path)) {
        throw FormatException(
          'L’attribut calculé « ${binding.path} » est en lecture seule.',
        );
      }
      final path = JsonAttributePath(binding.path);
      final next = path.replaceNode(updated, _deepCloneJson(write.value));
      if (!jsonEquals(updated, next)) changedPaths.add(binding.path);
      updated = next;
    }

    final appliedRemovals =
        <({String template, List<int> parents, List<int> indices})>[];
    if (removals.isNotEmpty) {
      final grouped = <String, Set<int>>{};
      for (final removal in removals) {
        final binding = JsonTextBinding(
          repositoryId: repositoryId,
          path: removal.arrayPath,
        )..validateResolved();
        if (JsonTextBinding.isCalculatedPath(binding.path)) {
          throw FormatException(
            'L’attribut calculé « ${binding.path} » est en lecture seule.',
          );
        }
        grouped.putIfAbsent(binding.path, () => <int>{}).add(removal.index);
      }
      final sortedEntries = grouped.entries.toList()
        ..sort(
          (a, b) =>
              JsonAttributePath(b.key).steps.length
                  .compareTo(JsonAttributePath(a.key).steps.length),
        );
      for (final entry in sortedEntries) {
        final path = JsonAttributePath(entry.key);
        final node = path.readNode(updated);
        if (node is! List) {
          throw FormatException(
            'Le chemin « ${entry.key} » doit être un tableau JSON.',
          );
        }
        final indicesDesc = entry.value.toList()
          ..sort((a, b) => b.compareTo(a));
        for (final idx in indicesDesc) {
          if (idx < 0 || idx >= node.length) {
            throw const FormatException('Indice de tableau JSON inexistant.');
          }
        }
        final nextList = List<Object?>.of(node);
        for (final idx in indicesDesc) {
          nextList.removeAt(idx);
        }
        updated = path.replaceNode(updated, nextList);
        changedPaths.add(entry.key);
        appliedRemovals.add((
          template: _arrayTemplateFromResolvedPath(path),
          parents: path.indices,
          indices: indicesDesc,
        ));
      }
    }

    if (changedPaths.isEmpty) return;
    await _assertValidDocument(repositoryId, updated);

    if (isMemory) {
      await _saveRegisteredAutomatically(repositoryId, updated);
      _memoryRepositories[repositoryId] = updated;
      _documentCache[repositoryId] = updated;
      for (final path in changedPaths) {
        _invalidateCalculated(repositoryId, path);
      }
      final repoBinding = _bindings[repositoryId];
      if (repoBinding != null) {
        for (final removed in appliedRemovals) {
          for (final idx in removed.indices) {
            repoBinding.removed(removed.template, removed.parents, idx);
          }
        }
      }
      _changed();
      _notifyMemoryRepositoryChanged(
        repositoryId: repositoryId,
        path: '',
        oldValue: current,
        newValue: updated,
        componentId: componentId,
      );
      return;
    }

    final original = originalText!;
    final repositoryName = name!;
    await _save(
      repositoryName,
      await _encodeAsync(updated),
      expectedText: original,
      changedPath: changedPaths.first,
    );
    for (final path in changedPaths.skip(1)) {
      _invalidateCalculated(repositoryId, path);
    }
    final repoBinding = _bindings[repositoryId];
    if (repoBinding != null) {
      for (final removed in appliedRemovals) {
        for (final idx in removed.indices) {
          repoBinding.removed(removed.template, removed.parents, idx);
        }
      }
    }
  });

  static String _formatAttributeText(Object? value) {
    if (value is List) {
      return value
          .map((e) => e?.toString().trim() ?? '')
          .where((s) => s.isNotEmpty)
          .join(',');
    }
    return value?.toString() ?? '';
  }

  FutureOr<Object?> _calculatedDocument(String repositoryId) {
    if (_memoryRepositories.containsKey(repositoryId)) {
      return _memoryRepositories[repositoryId];
    }
    if (_documentCache.containsKey(repositoryId)) {
      return _documentCache[repositoryId];
    }
    return _getDocument(repositoryId);
  }

  /// Définitions disponibles pour les suggestions, sans exécuter les calculs.
  List<CalculatedAttributeDescriptor> calculatedAttributeCatalog(
    String repositoryId,
  ) => _calculatedEngine.catalog(repositoryId);

  /// Vérifie une définition, y compris les modèles de ligne et sous-chemins.
  bool hasCalculatedAttribute(String repositoryId, String path) =>
      JsonTextBinding.isCalculatedPath(path) &&
      _calculatedEngine.contains(path, repositoryId: repositoryId);

  /// Relance volontairement un calcul et ses lecteurs après une erreur.
  Future<JsonAttributeValue> refreshCalculatedAttribute(
    JsonTextBinding binding,
  ) async {
    binding.validateResolved();
    _calculatedEngine.invalidateCalculation(
      binding.repositoryId!,
      binding.path,
    );
    _changed();
    return readAttribute(binding);
  }

  /// Lit de manière synchrone la valeur de [binding] depuis le cache mémoire
  /// du repository lorsque le document JSON a déjà été chargé.
  ///
  /// Retourne `null` si le repository n'est pas encore en cache ou si le
  /// chemin ne peut pas être résolu sans erreur.
  JsonAttributeValue? peekAttribute(
    JsonTextBinding binding, {
    bool allowStringList = false,
  }) {
    final repoId = binding.repositoryId;
    if (repoId == null) return null;
    try {
      binding.validateResolved();
      if (JsonTextBinding.isCalculatedPath(binding.path)) {
        final result = _calculatedEngine.peek(
          binding.path,
          repositoryId: repoId,
        );
        if (result == null) return null;
        return (value: result.value, text: _formatAttributeText(result.value));
      }
      if (!_documentCache.containsKey(repoId)) return null;
      final root = _documentCache[repoId];
      final value = JsonAttributePath(binding.path)
          .read(root, allowStringList: allowStringList);
      return (value: value, text: _formatAttributeText(value));
    } on FormatException {
      return null;
    }
  }

  /// Lit de manière synchrone le tableau à [path] depuis le cache mémoire
  /// du repository lorsque le document JSON a déjà été chargé.
  ///
  /// Retourne `null` si le repository n'est pas encore en cache ou si le
  /// chemin ne peut pas être résolu sans erreur.
  List<Object?>? peekArray(String repositoryId, String path) {
    try {
      final binding = JsonTextBinding(repositoryId: repositoryId, path: path)
        ..validateResolved();
      if (JsonTextBinding.isCalculatedPath(binding.path)) {
        final result = _calculatedEngine.peek(
          binding.path,
          repositoryId: repositoryId,
        );
        if (result == null) return null;
        return List<Object?>.unmodifiable(_array(result.value));
      }
      if (!_documentCache.containsKey(repositoryId)) return null;
      final root = _documentCache[repositoryId];
      return List<Object?>.unmodifiable(
        _array(JsonAttributePath(binding.path).readNode(root)),
      );
    } on FormatException {
      return null;
    }
  }

  /// Lit de manière synchrone la racine d'un arbre JSON à [path] depuis le
  /// cache mémoire lorsque le document JSON a déjà été chargé.
  ///
  /// Retourne `null` si le repository n'est pas encore en cache ou si le
  /// chemin ne peut pas être résolu sans erreur.
  ({List<Object?> nodes, bool singleRootObject})? peekTreeNodes(
    String repositoryId,
    String path,
  ) {
    try {
      final binding = JsonTextBinding(repositoryId: repositoryId, path: path)
        ..validateResolved();
      Object? node;
      if (JsonTextBinding.isCalculatedPath(binding.path)) {
        final result = _calculatedEngine.peek(
          binding.path,
          repositoryId: repositoryId,
        );
        if (result == null) return null;
        node = result.value;
      } else {
        if (!_documentCache.containsKey(repositoryId)) return null;
        node = JsonAttributePath(binding.path)
            .readNode(_documentCache[repositoryId]);
      }
      if (node == null) {
        return (nodes: const <Object?>[], singleRootObject: false);
      }
      if (node is List) {
        return (
          nodes: List<Object?>.unmodifiable(node),
          singleRootObject: false,
        );
      }
      if (node is Map<String, dynamic>) {
        return (
          nodes: List<Object?>.unmodifiable([node]),
          singleRootObject: true,
        );
      }
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Document JSON complet de [repositoryId] lu de manière synchrone depuis le
  /// cache, ou `null` si le repository n'est pas encore chargé.
  ///
  /// L'arbre appartient au cache (aucune copie) : il ne doit jamais être
  /// modifié. Utilisez [readDocument] pour obtenir une copie.
  ({Object? document})? peekDocument(String repositoryId) =>
      _documentCache.containsKey(repositoryId)
      ? (document: _documentCache[repositoryId])
      : null;

  /// Copie profonde du document JSON complet de [repositoryId], par exemple
  /// pour lire les paramètres d'un provider.
  ///
  /// Attend les écritures en cours. Lève une [FormatException] si l'ID est
  /// invalide ou si le repository est introuvable.
  Future<Object?> readDocument(String repositoryId) async {
    JsonTextBinding(repositoryId: repositoryId, path: '_').validate();
    return _deepCloneJson(await _getDocument(repositoryId));
  }

  Future<JsonAttributeValue> readAttribute(
    JsonTextBinding binding, {
    bool allowStringList = false,
  }) async {
    binding.validateResolved();
    final repoId = binding.repositoryId!;
    if (JsonTextBinding.isCalculatedPath(binding.path)) {
      if (!_allCalculatedLoaded && !_loadedCalculatedRepos.contains(repoId)) {
        await ensureCalculatedAttributesLoaded();
      }
      final value = await _calculatedEngine.read(
        binding.path,
        repositoryId: repoId,
      );
      return (value: value, text: _formatAttributeText(value));
    }
    final root = await _getDocument(repoId);
    final value = JsonAttributePath(binding.path)
        .read(root, allowStringList: allowStringList);
    return (value: value, text: _formatAttributeText(value));
  }

  Future<JsonAttributeValue> writeAttribute(
    JsonTextBinding binding,
    String text, {
    required Object? expectedValue,
    bool asBool = false,
    bool asStringList = false,
    String? componentId,
  }) => _exclusive(() async {
    binding.validateResolved();
    final repoId = binding.repositoryId!;
    if (JsonTextBinding.isCalculatedPath(binding.path)) {
      throw FormatException(
        'L’attribut calculé « ${binding.path} » est en lecture seule.',
      );
    }
    if (_memoryRepositories.containsKey(repoId)) {
      final root = _memoryRepositories[repoId];
      final path = JsonAttributePath(binding.path);
      final current = path.read(root, allowStringList: asStringList);
      if (!jsonEquals(current, expectedValue)) {
        throw const FormatException(
          'L’attribut lié a été modifié. Rechargez la liaison avant de réessayer.',
        );
      }
      final updated = path.write(
        root,
        text,
        expectedValue,
        asBool: asBool,
        asStringList: asStringList,
      );
      await _assertValidDocument(repoId, updated);
      await _saveRegisteredAutomatically(repoId, updated);
      final value = path.read(updated, allowStringList: asStringList);
      _memoryRepositories[repoId] = updated;
      _documentCache[repoId] = updated;
      if (!jsonEquals(current, value)) {
        _invalidateCalculated(repoId, binding.path);
      }
      _changed();
      _notifyMemoryRepositoryChanged(
        repositoryId: repoId,
        path: binding.path,
        oldValue: expectedValue,
        newValue: value,
        componentId: componentId,
      );
      return (value: value, text: _formatAttributeText(value));
    }
    final name = await _nameOf(repoId);
    final original = await read(name);
    final root = await _decodeAsync(original);
    final path = JsonAttributePath(binding.path);
    final current = path.read(root, allowStringList: asStringList);
    if (!jsonEquals(current, expectedValue)) {
      throw const FormatException(
        'L’attribut lié a été modifié. Rechargez la liaison avant de réessayer.',
      );
    }
    final updated = path.write(
      root,
      text,
      expectedValue,
      asBool: asBool,
      asStringList: asStringList,
    );
    await _save(
      name,
      await _encodeAsync(updated),
      expectedText: original,
      changedPath: binding.path,
    );
    _documentCache[repoId] = updated;
    final value = path.read(updated, allowStringList: asStringList);
    return (value: value, text: _formatAttributeText(value));
  });

  /// Elements of the array at [path]; a missing attribute is an empty list.
  Future<List<Object?>> readArray(String repositoryId, String path) async {
    final binding = JsonTextBinding(repositoryId: repositoryId, path: path)
      ..validateResolved();
    if (JsonTextBinding.isCalculatedPath(binding.path)) {
      if (!_allCalculatedLoaded &&
          !_loadedCalculatedRepos.contains(repositoryId)) {
        await ensureCalculatedAttributesLoaded();
      }
      final value = await _calculatedEngine.read(
        binding.path,
        repositoryId: repositoryId,
      );
      return List<Object?>.unmodifiable(_array(value));
    }
    final root = await _getDocument(repositoryId);
    return List<Object?>.unmodifiable(
      _array(JsonAttributePath(binding.path).readNode(root)),
    );
  }

  static List<Object?> _array(Object? node) {
    if (node == null) return const [];
    if (node is! List) {
      throw const FormatException(
        'Le chemin de la liste doit désigner un tableau JSON.',
      );
    }
    return node;
  }

  /// Reads a JSON tree root at [path] (either a JSON array of node objects or
  /// a single root JSON object).
  Future<({List<Object?> nodes, bool singleRootObject})> readTreeNodes(
    String repositoryId,
    String path,
  ) async {
    final binding = JsonTextBinding(repositoryId: repositoryId, path: path)
      ..validateResolved();
    if (JsonTextBinding.isCalculatedPath(binding.path) &&
        !_allCalculatedLoaded &&
        !_loadedCalculatedRepos.contains(repositoryId)) {
      await ensureCalculatedAttributesLoaded();
    }
    final node = JsonTextBinding.isCalculatedPath(binding.path)
        ? await _calculatedEngine.read(binding.path, repositoryId: repositoryId)
        : JsonAttributePath(binding.path)
              .readNode(await _getDocument(repositoryId));
    if (node == null) {
      return (nodes: const <Object?>[], singleRootObject: false);
    }
    if (node is List) {
      return (nodes: List<Object?>.unmodifiable(node), singleRootObject: false);
    }
    if (node is Map<String, dynamic>) {
      return (
        nodes: List<Object?>.unmodifiable([node]),
        singleRootObject: true,
      );
    }
    throw const FormatException(
      'Le chemin du TreeView doit désigner un tableau ou un objet JSON.',
    );
  }

  /// Appends [initialItem] if provided, otherwise a blank copy of the last
  /// element, or `{}` to an empty array.
  Future<int> appendArrayItem(
    String repositoryId,
    String path, {
    int? expectedLength,
    String? componentId,
    Object? initialItem,
  }) => _updateArray(repositoryId, path, (items) {
    if (expectedLength != null && items.length != expectedLength) {
      _arrayConflict();
    }
    final nextItem = initialItem != null
        ? _deepCloneJson(initialItem)
        : (items.isEmpty ? <String, dynamic>{} : blank(items.last));
    return [...items, nextItem];
  }, componentId: componentId);

  Future<int> removeArrayItem(
    String repositoryId,
    String path,
    int index, {
    required Object? expectedItem,
    String? componentId,
  }) => _updateArray(repositoryId, path, (items) {
    if (index < 0 ||
        index >= items.length ||
        !jsonEquals(items[index], expectedItem)) {
      _arrayConflict();
    }
    return [...items]..removeAt(index);
  }, componentId: componentId);

  static Never _arrayConflict() => throw const FormatException(
    'La liste a été modifiée. Rechargez-la avant de réessayer.',
  );

  /// Remplace un tableau entier (créé s'il est absent) par [items].
  ///
  /// Les chemins et valeurs de [expectedValues] doivent encore correspondre
  /// au document au moment de l'écriture, sinon un
  /// [JsonRepositoryConflictException] est levé.
  Future<int> replaceArray(
    String repositoryId,
    String path,
    List<Object?> items, {
    String? componentId,
    Map<String, Object?>? expectedValues,
  }) {
    final copy = _deepCloneJson(items) as List<Object?>;
    final expectations = expectedValues == null
        ? null
        : Map<String, Object?>.from(
            _deepCloneJson(expectedValues) as Map<String, dynamic>,
          );
    return _updateArray(
      repositoryId,
      path,
      (_) => copy,
      componentId: componentId,
      expectedValues: expectations,
    );
  }

  static void _checkExpectedValues(
    Object? root,
    Map<String, Object?>? expectedValues,
  ) {
    if (expectedValues == null) return;
    for (final entry in expectedValues.entries) {
      final path = JsonAttributePath(entry.key)..requireResolved();
      if (!jsonEquals(path.readNode(root), entry.value)) {
        throw const JsonRepositoryConflictException(
          'Le repository a été modifié. Rechargez les données avant de réessayer.',
        );
      }
    }
  }

  Future<int> _updateArray(
    String repositoryId,
    String path,
    List<Object?> Function(List<Object?>) change, {
    String? componentId,
    Map<String, Object?>? expectedValues,
  }) async {
    final items = await _updateNode(
      repositoryId,
      path,
      (node) => change(_array(node)),
      componentId: componentId,
      expectedValues: expectedValues,
    );
    return (items as List).length;
  }

  /// Remplace la valeur à [path] (attributs intermédiaires créés s'ils sont
  /// absents) par une copie de [value].
  ///
  /// Les chemins et valeurs de [expectedValues] doivent encore correspondre
  /// au document au moment de l'écriture, sinon un
  /// [JsonRepositoryConflictException] est levé.
  Future<void> replaceValue(
    String repositoryId,
    String path,
    Object? value, {
    String? componentId,
    Map<String, Object?>? expectedValues,
  }) {
    final copy = _deepCloneJson(value);
    final expectations = expectedValues == null
        ? null
        : Map<String, Object?>.from(
            _deepCloneJson(expectedValues) as Map<String, dynamic>,
          );
    return _updateNode(
      repositoryId,
      path,
      (_) => copy,
      componentId: componentId,
      expectedValues: expectations,
    );
  }

  /// Met à jour atomiquement la valeur à [path] : [change] reçoit une copie
  /// modifiable de la valeur courante (`null` si absente) et retourne la
  /// nouvelle valeur, écrite seulement si elle diffère.
  ///
  /// [change] s'exécute dans la section exclusive du store : il peut vérifier
  /// une précondition et lever une exception pour annuler l'écriture.
  /// Retourne une copie de la valeur finale.
  Future<Object?> updateValue(
    String repositoryId,
    String path,
    Object? Function(Object? current) change, {
    String? componentId,
  }) async {
    final result = await _updateNode(
      repositoryId,
      path,
      (node) => _deepCloneJson(change(_deepCloneJson(node))),
      componentId: componentId,
      skipUnchanged: true,
    );
    return _deepCloneJson(result);
  }

  /// Met à jour atomiquement le tableau à [path] (vide s'il est absent) :
  /// [change] reçoit une copie modifiable des éléments et retourne la
  /// nouvelle liste, écrite seulement si elle diffère.
  ///
  /// [change] s'exécute dans la section exclusive du store : il peut vérifier
  /// une précondition et lever une exception pour annuler l'écriture.
  /// Retourne une copie immuable des éléments finaux.
  Future<List<Object?>> updateArray(
    String repositoryId,
    String path,
    List<Object?> Function(List<Object?> items) change, {
    String? componentId,
  }) async {
    final result = await updateValue(repositoryId, path, (node) {
      final items = _array(node);
      return change(List<Object?>.of(items));
    }, componentId: componentId);
    return List<Object?>.unmodifiable(result as List);
  }

  Future<Object?> _updateNode(
    String repositoryId,
    String path,
    Object? Function(Object?) change, {
    String? componentId,
    Map<String, Object?>? expectedValues,
    bool skipUnchanged = false,
  }) => _exclusive(() async {
    final binding = JsonTextBinding(repositoryId: repositoryId, path: path)
      ..validateResolved();
    if (JsonTextBinding.isCalculatedPath(binding.path)) {
      throw FormatException(
        'L’attribut calculé « ${binding.path} » est en lecture seule.',
      );
    }
    if (_memoryRepositories.containsKey(repositoryId)) {
      final root = _memoryRepositories[repositoryId];
      _checkExpectedValues(root, expectedValues);
      final attribute = JsonAttributePath(binding.path);
      final previous = attribute.readNode(root);
      final next = change(previous);
      if (skipUnchanged && jsonEquals(previous, next)) return previous;
      final updated = attribute.replaceNode(root, next);
      await _assertValidDocument(repositoryId, updated);
      await _saveRegisteredAutomatically(repositoryId, updated);
      _memoryRepositories[repositoryId] = updated;
      _documentCache[repositoryId] = updated;
      if (!jsonEquals(previous, next)) {
        _invalidateCalculated(repositoryId, binding.path);
      }
      _changed();
      _notifyMemoryRepositoryChanged(
        repositoryId: repositoryId,
        path: binding.path,
        oldValue: previous,
        newValue: next,
        componentId: componentId,
      );
      return next;
    }
    final name = await _nameOf(repositoryId);
    final original = await read(name);
    final root = await _decodeAsync(original);
    _checkExpectedValues(root, expectedValues);
    final attribute = JsonAttributePath(binding.path);
    final previous = attribute.readNode(root);
    final next = change(previous);
    if (skipUnchanged && jsonEquals(previous, next)) return previous;
    final updated = attribute.replaceNode(root, next);
    await _save(
      name,
      await _encodeAsync(updated),
      expectedText: original,
      changedPath: binding.path,
    );
    return next;
  });

  /// Same structure with empty values: "", 0, false, [] and null.
  static Object? blank(Object? value) => switch (value) {
    String() => '',
    num() => 0,
    bool() => false,
    List() => <Object?>[],
    Map() => <String, dynamic>{
      for (final entry in value.entries)
        entry.key as String: blank(entry.value),
    },
    _ => null,
  };

  static bool jsonEquals(Object? a, Object? b) {
    if (a is Map && b is Map) {
      return a.length == b.length &&
          a.entries.every(
            (entry) =>
                b.containsKey(entry.key) &&
                jsonEquals(entry.value, b[entry.key]),
          );
    }
    if (a is List && b is List) {
      if (a.length != b.length) return false;
      for (var i = 0; i < a.length; i++) {
        if (!jsonEquals(a[i], b[i])) return false;
      }
      return true;
    }
    return a == b;
  }

  Future<void> _checkAvailable(String name) async {
    final normalized = validateName(name).toLowerCase();
    if ((await list()).any((entry) => entry.toLowerCase() == normalized) ||
        await FileSystemEntity.type(_file(name).path, followLinks: false) !=
            FileSystemEntityType.notFound ||
        await FileSystemEntity.type(_idFile(name).path, followLinks: false) !=
            FileSystemEntityType.notFound) {
      throw const FormatException('Un repository porte déjà ce nom.');
    }
  }

  Future<String> read(String name) async {
    if (_memoryRepositories.containsKey(name)) {
      return _encodeAsync(_memoryRepositories[name]);
    }
    final file = _file(name);
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException(
        'Fichier JSON introuvable ou lien refusé.',
        file.path,
      );
    }
    return file.readAsString();
  }

  Future<void> create(String name) => _exclusive(() async {
    await _checkAvailable(name);
    await _file(name).create(exclusive: true);
    await _file(name).writeAsString('{}\n', flush: true);
    final id = await _idOf(name);
    _idToNameCache = null;
    _documentCache.clear();
    _invalidateCalculated(id, '');
    _changed();
  });

  static Map<String, dynamic> _normalizeObjectDocument(
    Map<String, Object?> document,
  ) {
    final Object? decoded;
    try {
      decoded = _deepCloneJson(document);
    } on JsonUnsupportedObjectError {
      throw const FormatException(
        'Le repository contient une valeur JSON non supportée.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Le repository doit être un objet JSON.');
    }
    return decoded;
  }

  /// Crée un nouveau repository fichier [name] avec un identifiant technique 32 hex explicite [id], le contenu objet [initialDocument] et un [jsonSchema] optionnel.
  Future<String> createWithId(
    String name, {
    required String id,
    Map<String, Object?> initialDocument = const {},
    Map<String, Object?>? jsonSchema,
  }) {
    final validatedName = validateName(name);
    if (!RegExp(r'^[0-9a-f]{32}$').hasMatch(id)) {
      throw FormatException(
        'Identifiant technique de repository invalide : $id',
      );
    }
    final copy = _normalizeObjectDocument(initialDocument);
    RepositoryJsonSchemaDocument? schemaDoc;
    if (jsonSchema != null) {
      final normalizedSchema = JsonSchemaValidator.validateSchemaDefinition(
        jsonSchema,
      );
      schemaDoc = RepositoryJsonSchemaDocument(
        repositoryId: id,
        schema: normalizedSchema,
      );
      JsonSchemaValidator.assertValid(
        repositoryId: id,
        document: copy,
        schema: schemaDoc.schema,
      );
    }
    return _exclusive(() async {
      await _checkAvailable(validatedName);
      final existingCatalog = await _catalog();
      if (_memoryRepositories.containsKey(id) ||
          existingCatalog.any((entry) => entry.id == id)) {
        throw const FormatException(
          'Un repository utilise déjà cet identifiant technique.',
        );
      }
      await directory.create(recursive: true);
      final idFile = _idFile(validatedName);
      final jsonFile = _file(validatedName);
      await idFile.create(exclusive: true);
      try {
        await idFile.writeAsString(id, flush: true);
        await jsonFile.create(exclusive: true);
        await jsonFile.writeAsString(await _encodeAsync(copy), flush: true);
        if (schemaDoc case final createdSchema?) {
          await _schemasFolder.serial(
            () => _schemasFolder.write(createdSchema),
          );
          _schemasByRepoId[id] = createdSchema;
          _loadedSchemaRepos.add(id);
        }
      } catch (_) {
        _schemasByRepoId.remove(id);
        _loadedSchemaRepos.remove(id);
        if (schemaDoc != null) {
          await _schemasFolder.serial(() => _schemasFolder.delete(id));
        }
        if (await FileSystemEntity.type(jsonFile.path, followLinks: false) ==
            FileSystemEntityType.file) {
          await jsonFile.delete();
        }
        if (await FileSystemEntity.type(idFile.path, followLinks: false) ==
            FileSystemEntityType.file) {
          await idFile.delete();
        }
        rethrow;
      }
      _documentCache[id] = copy;
      _idToNameCache = null;
      _invalidateCalculated(id, '');
      _changed();
      return id;
    });
  }

  /// Remplace intégralement le document JSON racine du repository [repositoryId] par l'objet [document].
  Future<void> replaceDocumentById(
    String repositoryId,
    Map<String, Object?> document,
  ) {
    JsonTextBinding(repositoryId: repositoryId, path: '_').validate();
    final decoded = _normalizeObjectDocument(document);
    return _exclusive(() async {
      await _assertValidDocument(repositoryId, decoded);
      if (_memoryRepositories.containsKey(repositoryId)) {
        final previous = _memoryRepositories[repositoryId];
        if (jsonEquals(previous, decoded)) return;
        await _saveRegisteredAutomatically(repositoryId, decoded);
        _memoryRepositories[repositoryId] = decoded;
        _documentCache[repositoryId] = decoded;
        _invalidateCalculated(repositoryId, '');
        _changed();
        _notifyMemoryRepositoryChanged(
          repositoryId: repositoryId,
          path: '',
          oldValue: previous,
          newValue: decoded,
        );
        return;
      }
      final name = await _nameOf(repositoryId);
      final original = await read(name);
      if (jsonEquals(await _decodeAsync(original), decoded)) return;
      await _file(name).writeAsString(await _encodeAsync(decoded), flush: true);
      _documentCache[repositoryId] = decoded;
      _idToNameCache?[repositoryId] = validateName(name);
      _invalidateCalculated(repositoryId, '');
      _changed();
    });
  }

  /// Supprime un repository fichier par son [repositoryId] sans vérifier les liaisons d'Appearance (utilisé pour le rollback transactionnel et l'Undo d'une création IA).
  Future<void> deleteCreatedFileRepositoryById(
    String repositoryId,
  ) => _exclusive(() async {
    if (_memoryRepositories.containsKey(repositoryId)) {
      throw FormatException(
        'Impossible de supprimer le repository applicatif enregistré « $repositoryId ».',
      );
    }
    final entries = await _catalog();
    final match = entries
        .where((entry) => entry.id == repositoryId)
        .firstOrNull;
    if (match == null) return;
    final name = match.name;
    _checkUnusedByProviders(name, repositoryId);
    final file = _file(name);
    if (await FileSystemEntity.type(file.path, followLinks: false) ==
        FileSystemEntityType.file) {
      await file.delete();
    }
    final idFile = _idFile(name);
    if (await FileSystemEntity.type(idFile.path, followLinks: false) ==
        FileSystemEntityType.file) {
      await idFile.delete();
    }
    _documentCache.remove(repositoryId);
    _calculatedEngine.unregisterRepository(repositoryId);
    _loadedCalculatedRepos.remove(repositoryId);
    await _calculatedFolder.serial(
      () => _calculatedFolder.delete(repositoryId),
    );
    _schemasByRepoId.remove(repositoryId);
    _codeSchemaRepoIds.remove(repositoryId);
    _loadedSchemaRepos.remove(repositoryId);
    await _schemasFolder.serial(() => _schemasFolder.delete(repositoryId));
    _idToNameCache = null;
    final binding = _bindings[repositoryId];
    if (binding != null) {
      for (final array in binding.arrays) {
        array.clear();
      }
    }
    _changed();
  });

  /// Enregistre un document entier après contrôle de sa version précédente.
  ///
  /// Pour un repository applicatif persistant, les liaisons sont vidées et
  /// le fichier est enregistré même lorsque la sauvegarde automatique est
  /// désactivée. La version précédente est comparée comme un document JSON,
  /// indépendamment de sa mise en forme.
  Future<void> save(
    String name,
    String text, {
    required String expectedText,
  }) async {
    if (isPersistentRepository(name)) await flushBindings();
    await _exclusive(() => _save(name, text, expectedText: expectedText));
  }

  Future<void> _save(
    String name,
    String text, {
    required String expectedText,
    String changedPath = '',
  }) async {
    final decoded = await _decodeAsync(text);
    if (_memoryRepositories.containsKey(name)) {
      final persistence = _persistentRepositories[name];
      final matches = persistence == null
          ? await read(name) == expectedText
          : jsonEquals(
              _memoryRepositories[name],
              await _decodeAsync(expectedText),
            );
      if (!matches) {
        throw const FormatException(
          'Le repository a été modifié. Copiez vos modifications puis rechargez-le.',
        );
      }
      if (persistence != null && decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'Le repository applicatif doit être un objet JSON.',
        );
      }
      await _assertValidDocument(name, decoded);
      final previous = _memoryRepositories[name];
      if (persistence != null) {
        await _writeRegisteredDocument(persistence, decoded);
      }
      _memoryRepositories[name] = decoded;
      _documentCache[name] = decoded;
      if (!jsonEquals(previous, decoded)) {
        _invalidateCalculated(name, changedPath);
      }
      _changed();
      _notifyMemoryRepositoryChanged(
        repositoryId: name,
        path: '',
        oldValue: previous,
        newValue: decoded,
      );
      return;
    }
    if (await read(name) != expectedText) {
      throw const FormatException(
        'Le fichier a été modifié sur le disque. '
        'Copiez vos modifications puis rechargez le repository.',
      );
    }
    final id = await _idOf(name);
    await _assertValidDocument(id, decoded);
    await _file(name).writeAsString(text, flush: true);
    _documentCache[id] = decoded;
    _idToNameCache?[id] = validateName(name);
    if (changedPath.isEmpty ||
        !jsonEquals(await _decodeAsync(expectedText), decoded)) {
      _invalidateCalculated(id, changedPath);
    }
    _changed();
  }

  Future<void> rename(String name, String newName) => _exclusive(() async {
    if (_memoryRepositories.containsKey(name)) {
      throw const FormatException(
        'Le nom d’un repository fourni par l’application ne peut pas être modifié.',
      );
    }
    final validated = validateName(newName);
    if (name == validated) return;
    await _checkAvailable(validated);
    await _idOf(name);
    final metadata = await _idFile(name).rename(_idFile(validated).path);
    try {
      await _file(name).rename(_file(validated).path);
    } on FileSystemException {
      await metadata.rename(_idFile(name).path);
      rethrow;
    }
    _idToNameCache = null;
    _changed();
  });

  /// Refuse la suppression du repository [name] (ID [repositoryId]) tant
  /// qu'un provider déjà chargé le lit ou l'alimente, ou qu'une datasource y
  /// écrit son état.
  void _checkUnusedByProviders(String name, String repositoryId) {
    final provider = _providers?.providerUsing(repositoryId);
    if (provider != null) {
      throw FormatException(
        'Impossible de supprimer « $name » : '
        'ce repository est encore utilisé par le provider « ${provider.label} ».',
      );
    }
    final datasource = _datasources?.datasourceUsingRepository(repositoryId);
    if (datasource != null) {
      throw FormatException(
        'Impossible de supprimer « $name » : ce repository est encore '
        'utilisé par la datasource « ${datasource.label} ».',
      );
    }
  }

  /// Supprime le repository [name].
  ///
  /// Refuse la suppression si le repository est utilisé par une liaison,
  /// [appearance], un provider ou une datasource, sauf lorsque [force] vaut
  /// `true` (confirmation explicite de l'utilisateur).
  Future<void> delete(
    String name, {
    Appearance? appearance,
    bool force = false,
  }) => _exclusive(() async {
    final validated = validateName(name);
    if (_memoryRepositories.containsKey(validated)) {
      if (!force) {
        if (isRepositoryBound(validated) ||
            (appearance?.usesRepository(validated) ?? false)) {
          throw FormatException(
            'Impossible de supprimer « $validated » : '
            'ce repository est encore utilisé par un bind de l’application.',
          );
        }
        _checkUnusedByProviders(validated, validated);
      }
      final persistence = _persistentRepositories[validated];
      if (persistence != null) {
        final text = await _readRegisteredText(persistence.file);
        if (text != persistence.savedText) {
          throw const FormatException(
            'Le repository a été modifié sur le disque. Rechargez-le avant '
            'de le supprimer.',
          );
        }
        if (text != null) await persistence.file.delete();
        _persistentRepositories.remove(validated);
        final binding = _bindings[validated];
        if (binding != null) {
          for (final array in binding.arrays) {
            array.clear();
          }
        }
      }
      _memoryRepositories.remove(validated);
      _memoryRepositoryCallbacks.remove(validated);
      _documentCache.remove(validated);
      _idToNameCache?.remove(validated);
      _loadingDocuments.remove(validated);
      _calculatedEngine.unregisterRepository(validated);
      _loadedCalculatedRepos.remove(validated);
      await _calculatedFolder.serial(() => _calculatedFolder.delete(validated));
      _schemasByRepoId.remove(validated);
      _codeSchemaRepoIds.remove(validated);
      _loadedSchemaRepos.remove(validated);
      await _schemasFolder.serial(() => _schemasFolder.delete(validated));
      _changed();
      return;
    }
    final file = _file(validated);
    if (await FileSystemEntity.type(file.path, followLinks: false) !=
        FileSystemEntityType.file) {
      throw FileSystemException(
        'Fichier JSON introuvable ou lien refusé.',
        file.path,
      );
    }
    final idFile = _idFile(validated);
    final idType = await FileSystemEntity.type(idFile.path, followLinks: false);
    if (idType != FileSystemEntityType.notFound &&
        idType != FileSystemEntityType.file) {
      throw FileSystemException('Fichier d’identifiant invalide.', idFile.path);
    }
    String? id;
    if (idType == FileSystemEntityType.file) {
      id = (await idFile.readAsString()).trim();
    }
    if (!force &&
        id != null &&
        id.isNotEmpty &&
        (isRepositoryBound(id) || (appearance?.usesRepository(id) ?? false))) {
      throw FormatException(
        'Impossible de supprimer « $validated » : '
        'ce repository est encore utilisé par un bind de l’application.',
      );
    }
    if (!force && id != null && id.isNotEmpty) {
      _checkUnusedByProviders(validated, id);
    }
    await file.delete();
    if (idType == FileSystemEntityType.file) {
      await idFile.delete();
    }
    if (id case final deletedId?) {
      _documentCache.remove(deletedId);
      _calculatedEngine.unregisterRepository(deletedId);
      _loadedCalculatedRepos.remove(deletedId);
      await _calculatedFolder.serial(() => _calculatedFolder.delete(deletedId));
      _schemasByRepoId.remove(deletedId);
      _codeSchemaRepoIds.remove(deletedId);
      _loadedSchemaRepos.remove(deletedId);
      await _schemasFolder.serial(() => _schemasFolder.delete(deletedId));
    }
    _idToNameCache = null;
    final binding = id == null ? null : _bindings[id];
    if (binding != null) {
      for (final array in binding.arrays) {
        array.clear();
      }
    }
    _changed();
  });
}
