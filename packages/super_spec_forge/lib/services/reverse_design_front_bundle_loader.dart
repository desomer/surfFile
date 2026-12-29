/// Charge et contrôle un audit **Reverse Design Front** (`index.json`,
/// `screens.json`, `navigation.json`) depuis le disque ou la mémoire
/// ([ReverseDesignFrontBundleLoader]).
library;

import 'dart:convert';
import 'dart:io';

import '../models/domain_catalog.dart';
import '../models/frontend_design_spec.dart';
import '../models/reverse_design_front_bundle.dart';

/// Lit un audit Front en localisant chaque anomalie au lieu de s'arrêter à la
/// première.
abstract final class ReverseDesignFrontBundleLoader {
  /// Manifeste de l'audit.
  static const String indexFileName = 'index.json';

  /// Écrans, formulaires et appels API.
  static const String screensFileName = 'screens.json';

  /// Shells, routes et guards.
  static const String navigationFileName = 'navigation.json';

  /// Les trois fichiers attendus.
  static const List<String> fileNames = <String>[
    indexFileName,
    screensFileName,
    navigationFileName,
  ];

  /// Préfixe du champ `format` de chaque fichier.
  static const String formatPrefix = 'super_spec_forge.reverse_design_front';

  /// Version de format prise en charge.
  static const String schemaVersion = '1.0';

  /// Charge l'audit du dossier [directoryOrIndexPath] (ou de son
  /// `index.json`).
  static Future<ReverseDesignFrontBundle> loadFromPath(
    String directoryOrIndexPath,
  ) async {
    final path = directoryOrIndexPath.trim();
    if (path.isEmpty) {
      throw const FormatException(
        'Indiquez le chemin du dossier d’audit (ex. reverse-design-front).',
      );
    }
    final directory = switch (await FileSystemEntity.type(path)) {
      FileSystemEntityType.directory => Directory(path),
      FileSystemEntityType.file => File(path).parent,
      _ => throw FormatException('Chemin introuvable : $path'),
    };
    final files = <String, String>{};
    for (final name in fileNames) {
      final file = File('${directory.path}${Platform.pathSeparator}$name');
      if (await file.exists()) files[name] = await file.readAsString();
    }
    if (files.isEmpty) {
      throw FormatException(
        'Aucun fichier d’audit Reverse Design Front dans « ${directory.path} » '
        '(attendus : ${fileNames.join(', ')}).',
      );
    }
    return loadFromInMemoryFiles(files, sourceLocation: directory.path);
  }

  /// Charge l'audit depuis [files], indexés par nom ou chemin relatif.
  static ReverseDesignFrontBundle loadFromInMemoryFiles(
    Map<String, String> files, {
    String sourceLocation = '',
  }) => _FrontBundleReader(<String, String>{
    for (final entry in files.entries)
      entry.key.replaceAll(r'\', '/').split('/').last.toLowerCase():
          entry.value,
  }, sourceLocation).read();
}

class _FrontBundleReader {
  _FrontBundleReader(this.files, this.sourceLocation);

  final Map<String, String> files;
  final String sourceLocation;
  final List<ReverseFrontIssue> issues = <ReverseFrontIssue>[];

  static const String _screensFile =
      ReverseDesignFrontBundleLoader.screensFileName;
  static const String _navigationFile =
      ReverseDesignFrontBundleLoader.navigationFileName;

  void _error(String path, String message) =>
      issues.add(ReverseFrontIssue.error(path, message));

  void _warn(String path, String message) =>
      issues.add(ReverseFrontIssue.warning(path, message));

  ReverseDesignFrontBundle read() {
    final index = _file(ReverseDesignFrontBundleLoader.indexFileName, 'index');
    final screensDoc = _file(_screensFile, 'screens');
    final navigationDoc = _file(_navigationFile, 'navigation');

    final screens = _items(
      screensDoc,
      'screens',
      _screensFile,
      _screen,
      (s) => s.technicalName,
    );
    final shells = _items(
      navigationDoc,
      'shells',
      _navigationFile,
      (raw, _) => FrontendShellSpec.fromJson(<String, Object?>{
        ...raw,
        'id': raw['technicalName'],
        'applicationId': null,
        'homeRouteId': raw['homeRoute'],
        'postLoginRouteId': raw['postLoginRoute'],
      }),
      (s) => s.technicalName,
    );
    final routes = _items(
      navigationDoc,
      'routes',
      _navigationFile,
      _route,
      (r) => r.technicalName,
    );
    final guards = _items(
      navigationDoc,
      'guards',
      _navigationFile,
      (raw, _) => FrontendRouteGuardSpec.fromJson(<String, Object?>{
        ...raw,
        'id': raw['technicalName'],
        'applicationId': null,
        'redirectRouteId': raw['redirectRoute'],
      }),
      (g) => g.technicalName,
    );
    if (screens.isEmpty && routes.isEmpty) {
      _error(_screensFile, 'L’audit ne contient ni écran ni route.');
    }
    _checkReferences(screens, shells, routes, guards);

    final audit = _map(index['audit']);
    return ReverseDesignFrontBundle(
      sourceLocation: sourceLocation,
      repository: _text(audit['repository']),
      revision: _text(audit['revision']),
      generatedAt: _text(audit['generatedAt']),
      summary: _text(audit['summary']),
      application: _application(_map(index['application'])),
      screens: screens,
      shells: shells,
      routes: routes,
      guards: guards,
      serverRoutes: <String>[
        for (final raw in _list(index['serverRoutes']))
          if (raw is Map)
            '${_text(raw['method']).toUpperCase()} ${_text(raw['path'])}'.trim()
          else
            _text(raw),
      ]..removeWhere((r) => r.isEmpty),
      uncoveredAreas: <String>[
        for (final raw in _list(index['coverage']))
          if (raw is Map && _text(raw['status']) != 'inspected')
            [
              _text(raw['area']),
              _text(raw['notes']),
            ].where((t) => t.isNotEmpty).join(' — '),
      ],
      openQuestions: <String>[
        for (final raw in _list(index['openQuestions']))
          raw is Map ? _text(raw['question']) : _text(raw),
      ]..removeWhere((q) => q.isEmpty),
      issues: issues,
    );
  }

  Map<String, Object?> _file(String name, String kind) {
    final content = files[name];
    if (content == null) {
      _error(name, 'Fichier manquant.');
      return const <String, Object?>{};
    }
    Object? raw;
    try {
      raw = jsonDecode(content);
    } on FormatException catch (error) {
      _error(name, 'JSON illisible : ${error.message}.');
      return const <String, Object?>{};
    }
    if (raw is! Map) {
      _error(name, 'Le fichier doit contenir un objet JSON.');
      return const <String, Object?>{};
    }
    final doc = Map<String, Object?>.from(raw);
    final expected = '${ReverseDesignFrontBundleLoader.formatPrefix}.$kind';
    if (doc['format'] != expected) {
      _error(name, '« format » doit valoir "$expected".');
    }
    if (doc['schemaVersion'] != ReverseDesignFrontBundleLoader.schemaVersion) {
      _error(
        name,
        '« schemaVersion » doit valoir "${ReverseDesignFrontBundleLoader.schemaVersion}".',
      );
    }
    return doc;
  }

  List<ReverseFrontItem<T>> _items<T>(
    Map<String, Object?> doc,
    String key,
    String fileName,
    T Function(Map<String, Object?> raw, String path) parse,
    String Function(T spec) nameOf,
  ) {
    final raw = doc[key];
    if (raw != null && raw is! List) {
      _error('$fileName → $key', 'Une liste est attendue.');
    }
    final items = <ReverseFrontItem<T>>[];
    final names = <String>{};
    for (final (i, entry) in _list(raw).indexed) {
      final name = entry is Map ? _text(entry['technicalName']) : '';
      final path = '$fileName → $key[$i]${name.isEmpty ? '' : ' ($name)'}';
      if (entry is! Map) {
        _error(path, 'Un objet JSON est attendu.');
        continue;
      }
      try {
        final spec = parse(Map<String, Object?>.from(entry), path);
        if (!names.add(nameOf(spec).toLowerCase())) {
          _error(path, '« technicalName » déjà utilisé.');
          continue;
        }
        final evidence = <String>[
          for (final ref in _list(entry['evidenceRefs']))
            if (_text(ref).isNotEmpty) _text(ref),
        ];
        if (evidence.isEmpty) {
          _warn(path, 'Aucune preuve (« evidenceRefs »).');
        }
        items.add(ReverseFrontItem<T>(spec, evidenceRefs: evidence));
      } on FormatException catch (error) {
        _error(path, error.message);
      } on TypeError {
        _error(path, 'Un champ n’a pas le type attendu.');
      }
    }
    return items;
  }

  FrontendScreenDesignSpec _screen(Map<String, Object?> raw, String path) {
    _checkRoutePath(_text(raw['routePath']));
    final screen = FrontendScreenDesignSpec.fromJson(<String, Object?>{
      ...raw,
      'id': raw['technicalName'],
      'routePath': _text(raw['routePath']),
      'applicationId': null,
      'pattern': raw['pattern'] ?? 'custom',
      'states': null,
      'mockups': null,
      'figmaRef': null,
      // Les composants ne sont pas audités : une référence serait orpheline.
      'slots': <Object?>[
        for (final (i, slot) in _list(raw['slots']).indexed)
          if (slot is Map)
            <String, Object?>{
              ...Map<String, Object?>.from(slot),
              'id': _text(slot['id']).isEmpty ? 'slot_${i + 1}' : slot['id'],
              'componentId': null,
            }
          else
            slot,
      ],
    });
    for (final call in screen.apiCalls) {
      if (call.sourceRef.isEmpty) {
        _warn(path, 'Appel `${call.signature}` sans « sourceRef ».');
      }
    }
    return screen;
  }

  FrontendRouteSpec _route(Map<String, Object?> raw, String path) {
    final routePath = _text(raw['path']);
    if (routePath.isEmpty) {
      throw const FormatException('« path » est obligatoire.');
    }
    _checkRoutePath(routePath);
    final route = FrontendRouteSpec.fromJson(<String, Object?>{
      ...raw,
      'id': raw['technicalName'],
      'applicationId': null,
      'linkedScreenId': raw['linkedScreen'],
      'shellId': raw['shell'],
      'parentRouteId': raw['parentRoute'],
      'guardIds': raw['guards'],
      'states': null,
    });
    final declared = <String>{for (final p in route.pathParams) p.name};
    return route.copyWith(
      params: <FrontendRouteParamSpec>[
        ...route.params,
        for (final name in FrontendRouteSpec.extractPathParamNames(route.path))
          if (!declared.contains(name)) FrontendRouteParamSpec(name: name),
      ],
    );
  }

  static void _checkRoutePath(String path) {
    if (path.contains(RegExp(r'[\[{*?$<]'))) {
      throw FormatException(
        'Route « $path » : écris les paramètres sous la forme « :id », sans '
        '« ? » ni « * » (facultatif : « required: false »).',
      );
    }
  }

  void _checkReferences(
    List<ReverseFrontItem<FrontendScreenDesignSpec>> screens,
    List<ReverseFrontItem<FrontendShellSpec>> shells,
    List<ReverseFrontItem<FrontendRouteSpec>> routes,
    List<ReverseFrontItem<FrontendRouteGuardSpec>> guards,
  ) {
    final screenNames = {for (final s in screens) s.spec.technicalName};
    final shellNames = {for (final s in shells) s.spec.technicalName};
    final routeNames = {for (final r in routes) r.spec.technicalName};
    final guardNames = {for (final g in guards) g.spec.technicalName};
    void check(String owner, String field, String? ref, Set<String> known) {
      if (ref == null || ref.isEmpty || known.contains(ref)) return;
      _error(
        '$_navigationFile → $owner',
        '« $field » cite « $ref », absent de l’audit.',
      );
    }

    final reached = <String>{};
    for (final item in routes) {
      final route = item.spec;
      final name = route.technicalName;
      check(name, 'linkedScreen', route.linkedScreenId, screenNames);
      check(name, 'shell', route.shellId, shellNames);
      check(name, 'parentRoute', route.parentRouteId, routeNames);
      for (final guard in route.guardIds) {
        check(name, 'guards', guard, guardNames);
      }
      if (route.linkedScreenId case final screen?) {
        reached.add(screen);
      } else {
        _warn('$_navigationFile → $name', 'Route sans écran lié.');
      }
    }
    for (final item in shells) {
      final shell = item.spec;
      check(shell.technicalName, 'homeRoute', shell.homeRouteId, routeNames);
      check(
        shell.technicalName,
        'postLoginRoute',
        shell.postLoginRouteId,
        routeNames,
      );
    }
    for (final item in guards) {
      check(
        item.spec.technicalName,
        'redirectRoute',
        item.spec.redirectRouteId,
        routeNames,
      );
    }
    for (final name in screenNames.difference(reached)) {
      _warn('$_screensFile → $name', 'Aucune route ne mène à cet écran.');
    }
  }

  ReverseFrontApplication _application(Map<String, Object?> raw) {
    var kind = DomainSystemKind.webFront;
    try {
      if (raw['kind'] != null) kind = DomainSystemKind.fromJson(raw['kind']);
    } on FormatException catch (error) {
      _error('index.json → application', error.message);
    }
    if (!kind.isFrontend) {
      _error(
        'index.json → application',
        '« kind » doit valoir "webFront" ou "mobileApp".',
      );
      kind = DomainSystemKind.webFront;
    }
    final name = _text(raw['name']);
    if (name.isEmpty) {
      _error('index.json → application', '« name » est obligatoire.');
    }
    return ReverseFrontApplication(
      serviceCode: _text(raw['serviceCode']),
      name: name,
      kind: kind,
      framework: _text(raw['framework']),
      description: _text(raw['description']),
    );
  }

  static String _text(Object? raw) => raw is String ? raw.trim() : '';

  static List<Object?> _list(Object? raw) =>
      raw is List ? raw : const <Object?>[];

  static Map<String, Object?> _map(Object? raw) =>
      raw is Map ? Map<String, Object?>.from(raw) : const <String, Object?>{};
}
