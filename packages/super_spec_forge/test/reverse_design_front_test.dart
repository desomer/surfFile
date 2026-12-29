import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeToolCall, VibeToolHandler, VibeToolResult;
import 'package:super_spec_forge/ai/reverse_automation_tools.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryCatalogStore extends DomainCatalogStore {
  _MemoryCatalogStore(this._catalog) : super(Directory('memory_store'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

const _bff = Microservice(
  id: 'svc_bff',
  domainId: 'dom',
  serviceCode: 'portail-bff',
  name: 'Portail BFF',
  kind: DomainSystemKind.bff,
);

DomainCatalog _catalog({
  FrontendDesignSpec? design,
  bool withBff = true,
  List<Microservice> services = const [],
}) => DomainCatalog(
  domains: [
    FunctionalDomain(
      id: 'dom',
      domainCode: 'boutique',
      name: 'Boutique',
      frontendDesign: design,
      inboundEndpoints: withBff
          ? DomainInboundEndpoints.empty.patch(
              'orders:\n  GET /orders/{orderId}:\n  POST /orders/{orderId}/comments:\n',
              defaultServiceId: _bff.id,
            )
          : null,
    ),
  ],
  microservices: [_bff, ...services],
);

/// Audit du mini-projet Nuxt écrit par [_writeProject].
Map<String, Map<String, Object?>> _audit() => {
  'index.json': {
    'format': 'super_spec_forge.reverse_design_front.index',
    'schemaVersion': '1.0',
    'audit': {'repository': 'portail-web', 'summary': 'Deux pages.'},
    'application': {
      'serviceCode': 'portail-web',
      'name': 'Portail client',
      'kind': 'webFront',
      'framework': 'nuxt 3.12',
    },
    'serverRoutes': [
      {'method': 'get', 'path': '/api/home'},
    ],
    'coverage': [
      {'area': 'pages', 'status': 'inspected'},
      {'area': 'layers/admin', 'status': 'not_inspected', 'notes': 'package'},
    ],
    'openQuestions': [
      {'question': 'URL de l’export ?'},
    ],
  },
  'screens.json': {
    'format': 'super_spec_forge.reverse_design_front.screens',
    'schemaVersion': '1.0',
    'screens': [
      {
        'technicalName': 'OrderDetailPage',
        'name': 'Détail d’une commande',
        'routePath': '/orders/:id',
        'pattern': 'form',
        'slots': [
          {
            'zone': 'center',
            'title': 'Résumé',
            'boundContractName': 'OrderDetail',
          },
        ],
        'formFields': [
          {'name': 'comment', 'label': 'Commentaire', 'required': true},
        ],
        'apiCalls': [
          {
            'method': 'GET',
            'path': '/api/orders/{id}',
            'trigger': 'load',
            'boundContractName': 'OrderDetail',
            'sourceRef': 'composables/useOrder.ts:2',
          },
          {
            'method': 'POST',
            'path': r'/api/orders/${id}/comments',
            'trigger': 'submit',
            'sourceRef': 'pages/orders/[id].vue:3',
          },
        ],
        'emptyState': 'Commande introuvable',
        'evidenceRefs': ['pages/orders/[id].vue:1-3'],
      },
      {
        'technicalName': 'LoginPage',
        'name': 'Connexion',
        'routePath': '/login',
        'apiCalls': [
          {
            'method': 'POST',
            'path': '/api/session',
            'trigger': 'submit',
            'sourceRef': 'pages/(auth)/login.vue:2',
          },
        ],
        'evidenceRefs': ['pages/(auth)/login.vue:1'],
      },
    ],
  },
  'navigation.json': {
    'format': 'super_spec_forge.reverse_design_front.navigation',
    'schemaVersion': '1.0',
    'shells': [
      {
        'technicalName': 'DefaultLayout',
        'name': 'Principal',
        'homeRoute': 'OrderDetailRoute',
        'evidenceRefs': ['layouts/default.vue:1'],
      },
    ],
    'guards': [
      {
        'technicalName': 'AuthGuard',
        'name': 'Connexion requise',
        'kind': 'authentication',
        'redirectRoute': 'LoginRoute',
        'evidenceRefs': ['middleware/auth.ts:1'],
      },
    ],
    'routes': [
      {
        'technicalName': 'OrderDetailRoute',
        'name': 'Détail',
        'path': '/orders/:id',
        'linkedScreen': 'OrderDetailPage',
        'shell': 'DefaultLayout',
        'guards': ['AuthGuard'],
        'evidenceRefs': ['pages/orders/[id].vue:1'],
      },
      {
        'technicalName': 'LoginRoute',
        'name': 'Connexion',
        'path': '/login',
        'linkedScreen': 'LoginPage',
        'isPublic': true,
        'evidenceRefs': ['pages/(auth)/login.vue:1'],
      },
    ],
  },
};

Map<String, String> _files([Map<String, Map<String, Object?>>? audit]) => {
  for (final e in (audit ?? _audit()).entries) e.key: jsonEncode(e.value),
};

ReverseDesignFrontBundle _bundle([Map<String, Map<String, Object?>>? audit]) =>
    ReverseDesignFrontBundleLoader.loadFromInMemoryFiles(_files(audit));

Map<String, Object?> _screen(
  Map<String, Map<String, Object?>> audit, [
  int i = 0,
]) => (audit['screens.json']!['screens']! as List)[i] as Map<String, Object?>;

Map<String, Object?> _route(Map<String, Map<String, Object?>> audit) =>
    (audit['navigation.json']!['routes']! as List).first
        as Map<String, Object?>;

/// Écrit un mini-projet Nuxt et son audit, et retourne le dossier d'audit.
Directory _writeProject() {
  final root = Directory.systemTemp.createTempSync('nuxt_front_');
  addTearDown(() => root.deleteSync(recursive: true));
  void write(String path, String content) => File('${root.path}/$path')
    ..createSync(recursive: true)
    ..writeAsStringSync(content);
  write('pages/orders/[id].vue', '<script setup>\nuseOrder()\n\$fetch()\n');
  write('pages/(auth)/login.vue', '<script setup>\n\$fetch()\n');
  write('composables/useOrder.ts', 'export\nuseFetch()\n');
  write('layouts/default.vue', '<template/>\n');
  write('middleware/auth.ts', 'export default 1\n');
  for (final e in _files().entries) {
    write('reverse-design-front/${e.key}', e.value);
  }
  return Directory('${root.path}/reverse-design-front');
}

FrontendDesignSpec _designOf(DomainCatalog catalog) =>
    catalog.domains.single.frontendDesign!;

void main() {
  group('Appel API d’un écran', () {
    test('normalise la route telle qu’écrite dans le code', () {
      String path(String raw) => FrontendScreenApiCallSpec.normalizePath(raw);
      expect(path('https://api.test/v1/orders?page=1'), '/v1/orders');
      expect(path(r'/api/orders/${route.params.id}'), '/api/orders/{id}');
      expect(path(r'/api/orders/${id.value}/'), '/api/orders/{id}');
      expect(path('orders/:id'), '/orders/{id}');
      expect(path('/files/[...slug]'), '/files/{slug}');
      expect(path(r'/orders/$orderId/lines'), '/orders/{orderId}/lines');
      expect(path(r'/orders/${order.id}'), '/orders/{id}');
    });

    test('se sérialise avec l’écran et survit à un patch du chat IA', () {
      final screen = FrontendScreenDesignSpec(
        id: 's',
        technicalName: 'HomePage',
        name: 'Accueil',
        apiCalls: [FrontendScreenApiCallSpec(method: 'get', path: '/home')],
      );
      expect(FrontendScreenDesignSpec.fromJson(screen.toJson()), screen);
      final patched = FrontendDesignAiAgent.applyPatch(
        current: FrontendDesignSpec(screens: [screen]),
        patch: const {
          'upsertScreens': [
            {'id': 's', 'name': 'Accueil client'},
          ],
        },
      );
      expect(patched.updatedSpec.screens.single.name, 'Accueil client');
      expect(patched.updatedSpec.screens.single.apiCalls, screen.apiCalls);
    });

    test('retrouve l’endpoint, avec ou sans préfixe', () {
      final domain = _catalog().domains.single;
      FrontendApiCallMatch? find(String method, String path) =>
          FrontendApiCallResolver.resolve(
            domain,
            FrontendScreenApiCallSpec(method: method, path: path),
          );
      expect(find('GET', '/orders/{id}')!.exact, isTrue);
      expect(find('GET', '/api/orders/{id}')!.exact, isFalse);
      expect(find('DELETE', '/orders/{id}'), isNull);
      expect(find('GET', '/customers/{id}/orders/{o}'), isNull);
    });
  });

  group('Chargement et validation', () {
    test('lit un audit valide', () {
      final bundle = _bundle();
      expect(bundle.issues.map((i) => i.format()), isEmpty);
      expect(bundle.apiCallsCount, 3);
      expect(bundle.serverRoutes, ['GET /api/home']);
      expect(bundle.uncoveredAreas, ['layers/admin — package']);
      // Le paramètre absent de l'audit est déduit du chemin.
      expect(bundle.routes.first.spec.params.single.name, 'id');
    });

    test('localise chaque erreur sans s’arrêter à la première', () {
      final audit = _audit();
      _screen(audit)['routePath'] = '/orders/[id]';
      ((_screen(audit, 1)['apiCalls']! as List).first as Map)['method'] = 'GO';
      _route(audit)['guards'] = ['Unknown'];
      audit['index.json']!['schemaVersion'] = '9';
      final errors = _bundle(audit).errors.map((e) => e.format()).join('\n');
      expect(errors, contains('screens[0] (OrderDetailPage)'));
      expect(errors, contains('« GO »'));
      expect(errors, contains('« guards » cite « Unknown »'));
      expect(errors, contains('« schemaVersion »'));
    });

    test('refuse un fichier manquant, illisible ou un type inattendu', () {
      expect(
        ReverseDesignFrontBundleLoader.loadFromInMemoryFiles(const {
          'index.json': '{',
        }).errors.map((e) => e.path),
        containsAll(['index.json', 'screens.json', 'navigation.json']),
      );
      final audit = _audit();
      _screen(audit)['name'] = 12;
      expect(
        _bundle(audit).errors.map((e) => e.message),
        contains('Un champ n’a pas le type attendu.'),
      );
    });

    test('vérifie les preuves, y compris dans un groupe de routes', () async {
      final directory = _writeProject();
      final bundle = await ReverseDesignFrontBundleLoader.loadFromPath(
        directory.path,
      );
      final ok = await ReverseEvidenceVerifier.verifyFront(bundle);
      expect(ok.checked, isTrue);
      expect(ok.issues.map((i) => i.message), isEmpty);
      expect(
        ReverseEvidenceVerifier.frontCitations(bundle).evidence.map(
          (e) => e.path,
        ),
        contains('pages/(auth)/login.vue'),
      );

      File(
        '${directory.parent.path}/pages/(auth)/login.vue',
      ).deleteSync();
      final broken = await ReverseEvidenceVerifier.verifyFront(bundle);
      expect(
        broken.issues.first.problem,
        ReverseEvidenceProblem.fileMissing,
      );
    });
  });

  group('Import', () {
    test('crée l’applicatif, relie les références et les appels', () {
      final result = ReverseDesignFrontImporter.merge(
        catalog: _catalog(),
        bundle: _bundle(),
        domainId: 'dom',
      );
      expect(result.applicationCreated, isTrue);
      expect(result.application.kind, DomainSystemKind.webFront);
      expect(result.linkedCalls, 2);
      expect(result.pendingCalls, ['POST /api/session (LoginPage)']);

      final design = _designOf(result.catalog);
      final screen = design.screens.first;
      final route = design.navigation.routes.first;
      expect(screen.applicationId, result.application.id);
      expect(route.linkedScreenId, screen.id);
      expect(route.shellId, design.navigation.shells.single.id);
      expect(route.guardIds, [design.navigation.guards.single.id]);
      expect(
        design.navigation.guards.single.redirectRouteId,
        design.navigation.routes.last.id,
      );
      expect(design.navigation.shells.single.homeRouteId, route.id);
    });

    test('un second import identique ne change rien', () {
      final first = ReverseDesignFrontImporter.merge(
        catalog: _catalog(),
        bundle: _bundle(),
        domainId: 'dom',
      );
      final second = ReverseDesignFrontImporter.merge(
        catalog: first.catalog,
        bundle: _bundle(),
        domainId: 'dom',
      );
      expect(second.applicationCreated, isFalse);
      expect((second.added, second.completed), (0, 0));
      expect(second.keptDifferences, isEmpty);
      expect(_designOf(second.catalog), _designOf(first.catalog));
    });

    test('complète les vides, garde l’existant et signale les écarts', () {
      final existing = FrontendDesignSpec(
        screens: [
          FrontendScreenDesignSpec(
            id: 'mine',
            technicalName: 'OrderScreen',
            name: 'Ma commande',
            routePath: '/orders/:id',
            pattern: UxScreenPattern.form,
            apiCalls: [
              FrontendScreenApiCallSpec(method: 'GET', path: '/api/old'),
            ],
          ),
        ],
      );
      final result = ReverseDesignFrontImporter.merge(
        catalog: _catalog(design: existing),
        bundle: _bundle(),
        domainId: 'dom',
      );
      final design = _designOf(result.catalog);
      expect(design.screens, hasLength(2));
      final screen = design.screenById('mine')!;
      expect(screen.name, 'Ma commande');
      expect(screen.technicalName, 'OrderScreen');
      expect(screen.applicationId, isNull);
      expect(screen.emptyState, 'Commande introuvable');
      expect(screen.apiCalls, hasLength(3));
      expect(design.navigation.routes.first.linkedScreenId, 'mine');
      expect(
        result.keptDifferences.map((d) => d.field),
        containsAll(['nom', 'appel API']),
      );
    });

    test('les appels en attente se relient quand le BFF arrive ensuite', () {
      final front = ReverseDesignFrontImporter.merge(
        catalog: _catalog(withBff: false),
        bundle: _bundle(),
        domainId: 'dom',
      );
      expect(front.linkedCalls, 0);
      final domain = front.catalog.domains.single.copyWith(
        inboundEndpoints: _catalog().domains.single.inboundEndpoints,
      );
      expect(
        FrontendApiCallResolver.screensCalling(
          domain,
          domain.inboundEndpoints!.endpoints.first.id,
        ).single.technicalName,
        'OrderDetailPage',
      );
    });

    test('refuse un audit en erreur ou un code déjà pris par un service', () {
      final audit = _audit();
      _route(audit)['shell'] = 'Unknown';
      expect(
        () => ReverseDesignFrontImporter.merge(
          catalog: _catalog(),
          bundle: _bundle(audit),
          domainId: 'dom',
        ),
        throwsFormatException,
      );
      expect(
        () => ReverseDesignFrontImporter.merge(
          catalog: _catalog(
            services: const [
              Microservice(
                id: 'api',
                domainId: 'dom',
                serviceCode: 'portail-web',
                name: 'API',
              ),
            ],
          ),
          bundle: _bundle(),
          domainId: 'dom',
        ),
        throwsFormatException,
      );
    });

    test('le prompt BFF cite les écrans consommateurs', () {
      final catalog = ReverseDesignFrontImporter.merge(
        catalog: _catalog(),
        bundle: _bundle(),
        domainId: 'dom',
      ).catalog;
      final prompt = BuildHexaPromptGenerator.generateGroups(
        domain: catalog.domains.single,
        catalog: catalog,
        selectedItems: const [],
        techStack: BuildTechStackProfile.bffTsNestJsPreset,
        targetService: _bff,
      ).first.prompts.first.promptMarkdown;
      expect(prompt, contains('**Écrans consommateurs** : `OrderDetailPage`'));
    });
  });

  test('le prompt décrit Nuxt et reprend les noms du Design', () {
    final catalog = _catalog();
    final prompt = buildReverseDesignFrontPrompt(
      framework: ReverseFrontFramework.nuxt,
      domain: catalog.domains.single,
      outputDirectory: '../ailleurs',
    );
    expect(prompt, contains('app/pages/'));
    expect(prompt, contains('server/api/'));
    expect(prompt, contains('GET /orders/{orderId}'));
    expect(prompt, contains('`reverse-design-front/screens.json`'));
    expect(prompt, isNot(contains('../ailleurs')));
  });

  test('chaque technologie a son guide et un contrat JSON lisible', () {
    const markers = {
      ReverseFrontFramework.nuxt: 'definePageMeta',
      ReverseFrontFramework.vue: 'router.beforeEach',
      ReverseFrontFramework.next: 'Server Actions',
      ReverseFrontFramework.react: 'createBrowserRouter',
      ReverseFrontFramework.angular: 'canActivate',
      ReverseFrontFramework.svelteKit: '+page.svelte',
      ReverseFrontFramework.flutter: 'GoRoute',
      ReverseFrontFramework.reactNative: 'Expo Router',
      ReverseFrontFramework.other: 'autre technologie',
    };
    expect(markers.keys.toSet(), ReverseFrontFramework.values.toSet());
    for (final MapEntry(key: framework, value: marker) in markers.entries) {
      final prompt = buildReverseDesignFrontPrompt(framework: framework);
      expect(prompt, contains(marker), reason: framework.name);
      final blocks = [
        for (final m in RegExp(
          r'```json\n(.*?)\n```',
          dotAll: true,
        ).allMatches(prompt))
          jsonDecode(m[1]!) as Map<String, Object?>,
      ];
      expect(blocks, hasLength(4), reason: framework.name);
      expect(
        (blocks[1]['application']! as Map)['kind'],
        framework.isMobile ? 'mobileApp' : 'webFront',
      );
      expect(prompt.contains('definePageMeta'), framework.name == 'nuxt');
    }
  });

  test('le guide Flutter détaille go_router et Riverpod', () {
    final prompt = buildReverseDesignFrontPrompt(
      framework: ReverseFrontFramework.flutter,
    );
    for (final marker in [
      'StatefulShellRoute',
      '@TypedGoRoute',
      'state.extra',
      'AsyncNotifier',
      'ref.invalidate',
      'refreshListenable',
    ]) {
      expect(prompt, contains(marker));
    }
  });

  test('reconnaît les noms usuels et refuse de deviner', () {
    expect(
      ReverseFrontFramework.fromJson('Next.js'),
      ReverseFrontFramework.next,
    );
    expect(
      ReverseFrontFramework.fromJson('react-native'),
      ReverseFrontFramework.reactNative,
    );
    expect(
      ReverseFrontFramework.fromJson('Expo'),
      ReverseFrontFramework.reactNative,
    );
    expect(() => ReverseFrontFramework.fromJson(null), throwsFormatException);
    expect(() => ReverseFrontFramework.fromJson('qt'), throwsFormatException);
    final declared = ReverseDesignFrontTools.declarations.first;
    expect(
      ((declared.parametersSchema['properties']! as Map)['framework']!
          as Map)['enum'],
      [for (final f in ReverseFrontFramework.values) f.name],
    );
  });

  test('un audit Flutter crée une application mobile', () {
    final audit = _audit();
    audit['index.json']!['application'] = {
      'serviceCode': 'app-client',
      'name': 'App client',
      'kind': 'mobileApp',
      'framework': 'flutter 3.27',
    };
    final result = ReverseDesignFrontImporter.merge(
      catalog: _catalog(),
      bundle: _bundle(audit),
      domainId: 'dom',
    );
    expect(result.application.kind, DomainSystemKind.mobileApp);

    for (final path in ['/orders/:id?', '/files/*', '/o/<id>']) {
      _route(audit)['path'] = path;
      expect(_bundle(audit).errors, isNotEmpty, reason: path);
    }
  });

  group('Outils MCP', () {
    late DomainCatalog catalog;
    late Map<String, VibeToolHandler> handlers;
    setUp(() {
      catalog = _catalog();
      handlers = {};
      ReverseAutomationToolExecutor.register(
        handlers,
        readProject: () => null,
        readDomainCatalog: () => catalog,
        onUpdateDomainCatalog: (next) async => catalog = next,
      );
    });
    Future<VibeToolResult> run(String name, Map<String, Object?> args) async =>
        handlers[name]!(VibeToolCall(id: '1', name: name, arguments: args));

    test('prépare, valide sans écrire, puis importe', () async {
      final names = ReverseAutomationToolExecutor.declarations
          .map((d) => d.name)
          .toSet();
      expect(names, ReverseAutomationToolExecutor.allToolNames);

      final prepared = await run(ReverseDesignFrontTools.prepareToolName, {
        'framework': 'flutter',
        'domainIdOrCode': 'boutique',
      });
      expect(prepared.isError, isFalse);
      expect(prepared.data['expectedFiles'], hasLength(3));

      final args = {
        'directoryOrIndexPath': _writeProject().path,
        'targetDomainIdOrCode': 'boutique',
      };
      final before = catalog;
      final checked = await run(ReverseDesignFrontTools.validateToolName, args);
      expect(checked.data['valid'], isTrue);
      expect((checked.data['evidenceCheck']! as Map)['issuesCount'], 0);
      expect((checked.data['importPreview']! as Map)['linkedApiCalls'], 2);
      expect(catalog, same(before));

      final imported = await run(ReverseDesignFrontTools.importToolName, args);
      expect(imported.isError, isFalse);
      expect(imported.data['serverRoutes'], ['GET /api/home']);
      expect(_designOf(catalog).screens, hasLength(2));
    });

    test('refuse une cible inconnue', () async {
      final result = await run(ReverseDesignFrontTools.importToolName, {
        'files': _files(),
        'targetDomainIdOrCode': 'inconnu',
      });
      expect(result.isError, isTrue);
    });
  });

  group('Volets, historique et rejeu', () {
    ReverseDesignFrontImportResult import(
      DomainCatalog catalog,
      Set<ReverseFrontSection> sections,
    ) => ReverseDesignFrontImporter.merge(
      catalog: catalog,
      bundle: _bundle(),
      domainId: 'dom',
      sections: sections,
    );

    test('chaque volet s’importe séparément', () {
      final screensOnly = _designOf(
        import(_catalog(), {ReverseFrontSection.screens}).catalog,
      );
      expect(screensOnly.screens, hasLength(2));
      expect(screensOnly.screens.first.apiCalls, isEmpty);
      expect(screensOnly.screens.first.formFields, isEmpty);
      expect(screensOnly.navigation.routes, isEmpty);

      final navigation = _designOf(
        import(_catalog(), {ReverseFrontSection.navigation}).catalog,
      );
      expect(navigation.screens, isEmpty);
      // Aucun lien vers un écran qui n'existe pas.
      expect(navigation.navigation.routes.first.linkedScreenId, isNull);

      final later = import(
        _catalog(design: screensOnly, services: [
          import(_catalog(), {ReverseFrontSection.screens}).application,
        ]),
        {ReverseFrontSection.apiCalls},
      );
      expect((later.added, later.completed), (0, 2));
      expect(_designOf(later.catalog).screens.first.apiCalls, hasLength(2));
    });

    test('un nouveau domaine a un code unique', () {
      final (next, id) = ReverseDesignFrontImporter.addDomain(
        _catalog(),
        name: 'Portail client',
      );
      expect(next.domains.last.id, id);
      expect(next.domains.last.domainCode, 'portail-client');
      expect(
        () => ReverseDesignFrontImporter.addDomain(next, name: 'Portail client'),
        throwsFormatException,
      );
    });

    test('un import mémorisé se rejoue avec ses options', () async {
      var catalog = _catalog();
      var history = ReverseImportHistory.empty;
      final handlers = <String, VibeToolHandler>{};
      ReverseAutomationToolExecutor.register(
        handlers,
        readProject: () => null,
        readDomainCatalog: () => catalog,
        onUpdateDomainCatalog: (next) async => catalog = next,
        readReverseImportHistory: () => history,
        onRecordReverseImport: (e) async => history = history.recordImport(e),
      );
      Future<VibeToolResult> run(String name, Map<String, Object?> args) async =>
          handlers[name]!(VibeToolCall(id: '1', name: name, arguments: args));

      final path = _writeProject().path;
      await run(ReverseDesignFrontTools.importToolName, {
        'directoryOrIndexPath': path,
        'targetDomainIdOrCode': 'boutique',
        'sections': ['screens'],
      });
      final saved = history.entries.single;
      expect(saved.kind, ReverseImportKind.reverseDesignFront);
      expect(SavedReverseImportEntry.fromJson(saved.toJson()), saved);

      final listed = await run('list_saved_reverse_imports', {
        'kind': 'reverseDesignFront',
      });
      expect(listed.data['count'], 1);

      final dryRun = await run('replay_reverse_import', {
        'importIdOrPath': path,
        'dryRun': true,
      });
      expect(dryRun.isError, isFalse, reason: '${dryRun.data}');
      expect(dryRun.data['kind'], 'reverseDesignFront');
      expect((dryRun.data['importPreview']! as Map)['added'], 0);

      await run('replay_reverse_import', {
        'importIdOrPath': path,
        'sections': ['screens', 'navigation'],
      });
      expect(_designOf(catalog).navigation.routes, hasLength(2));
      expect(_designOf(catalog).screens.first.apiCalls, isEmpty);

      final unknown = await run(ReverseDesignFrontTools.importToolName, {
        'directoryOrIndexPath': path,
        'targetDomainIdOrCode': 'boutique',
        'sections': ['styles'],
      });
      expect(unknown.isError, isTrue);
    });

    test('les scénarios MCP visent les outils Front et la cible choisie', () {
      final templates = buildReverseMcpPromptTemplates(
        mode: ReverseMcpPromptMode.reverseDesignFront,
        outputDirectory: 'reverse-design-front',
        domainCode: 'boutique',
        domainName: 'Boutique',
        frontFramework: 'flutter',
        lastSavedDirectoryPath: 'C:/front/reverse-design-front',
      );
      expect(
        templates.map((t) => t.id),
        containsAll(['full_e2e', 'chained_front_and_bff', 'dry_run', 'replay']),
      );
      final text = {for (final t in templates) t.id: t.promptText};
      expect(text['full_e2e'], contains('`framework`: "flutter"'));
      expect(text['full_e2e'], contains('targetDomainIdOrCode: "boutique"'));
      expect(text['dry_run'], contains('N’appelle PAS l’import'));
      expect(text['replay'], contains('C:/front/reverse-design-front'));
      for (final t in templates) {
        // Tout outil cité doit exister.
        for (final m in RegExp(
          r'`((?:prepare|validate|import|list|replay)_\w+)`',
        ).allMatches(t.promptText)) {
          expect(
            {
              ...ReverseAutomationToolExecutor.allToolNames,
              'list_domain_systems_and_capabilities',
              'list_design_endpoints',
            },
            contains(m[1]),
            reason: t.id,
          );
        }
      }
    });
  });

  group('Page', () {
    late SpecForgeController controller;
    String? copied;

    Future<void> pump(
      WidgetTester tester, {
      ReverseWorkflowMode mode = ReverseWorkflowMode.manual,
      ReverseDesignFrontBundle? bundle,
      void Function(String, String)? onOpenWizard,
      Size size = const Size(1300, 2400),
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = Directory.systemTemp.createTempSync('front_view_');
      addTearDown(() => store.deleteSync(recursive: true));
      copied = null;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      controller = SpecForgeController(
        store: SpecProjectStore(store),
        domainCatalogStore: _MemoryCatalogStore(_catalog()),
        reverseImportHistoryStore: ReverseImportHistoryStore(store),
      );
      addTearDown(controller.dispose);
      await tester.runAsync(() => controller.updateDomainCatalog(_catalog()));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ReverseDesignFrontView(
              controller: controller,
              initialDomainId: 'dom',
              initialMode: mode,
              initialBundle: bundle,
              onOpenWizard: onOpenWizard,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> settle(WidgetTester tester, bool Function() done) async {
      for (var i = 0; i < 100 && !done(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      await tester.pumpAndSettle();
    }

    Finder key(String value) => find.byKey(ValueKey(value));

    testWidgets('s’ouvre en pilotage MCP avec les scénarios Front', (
      tester,
    ) async {
      await pump(tester, mode: ReverseWorkflowMode.mcp);
      expect(key('reverse-mcp-prompt-item-chained_front_and_bff'), findsOne);
      await tester.tap(key('reverse-mcp-prompt-copy-btn'));
      await tester.pumpAndSettle();
      expect(copied, contains('prepare_reverse_design_front_audit'));
      await tester.tap(key('reverse-design-front-mode-manual'));
      await tester.pumpAndSettle();
      expect(key('reverse-design-front-stepper'), findsOne);
      expect(tester.takeException(), isNull);
    });

    testWidgets('parcours manuel : prompt, contrôle, import, bilan', (
      tester,
    ) async {
      String? opened;
      await pump(tester, onOpenWizard: (id, _) => opened = id);
      final copy = key('reverse-front-copy-prompt');
      await tester.tap(copy);
      await tester.pump();
      expect(copied, isNull, reason: 'technologie non choisie');
      await tester.tap(key('reverse-front-framework'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Flutter').last);
      await tester.pumpAndSettle();
      await tester.tap(copy);
      await tester.pumpAndSettle();
      expect(copied, contains('Audit Flutter'));

      await tester.tap(key('reverse-design-front-next-to-preview'));
      await tester.pumpAndSettle();
      await tester.enterText(key('reverse-front-path'), _writeProject().path);
      await tester.tap(key('reverse-front-load'));
      await settle(
        tester,
        () => key('reverse-front-screen-filter').evaluate().isNotEmpty,
      );
      expect(find.textContaining('Preuves vérifiées'), findsOne);
      expect(find.textContaining('BFF probable'), findsOne);
      expect(find.text('2/2 relié(s)'), findsOne);
      expect(find.text('0/1 relié(s)'), findsOne);

      await tester.tap(key('reverse-front-only-pending'));
      await tester.pumpAndSettle();
      expect(key('reverse-front-screen-OrderDetailPage'), findsNothing);
      expect(key('reverse-front-screen-LoginPage'), findsOne);

      await tester.tap(key('reverse-front-section-forms'));
      await tester.pumpAndSettle();
      await tester.tap(key('reverse-design-front-next-to-target'));
      await tester.pumpAndSettle();
      expect(key('reverse-front-preview'), findsOne);
      await tester.tap(key('reverse-front-import'));
      await settle(
        tester,
        () => key('reverse-front-result').evaluate().isNotEmpty,
      );
      final screens = controller.frontendDesignForDomain('dom').screens;
      expect(screens, hasLength(2));
      expect(screens.first.formFields, isEmpty);
      expect(
        controller.reverseImportHistory
            .entriesForKind(ReverseImportKind.reverseDesignFront)
            .single
            .lastOptions['sections'],
        isNot(contains('forms')),
      );
      await tester.tap(find.text('Navigation & Guards'));
      expect(opened, 'front_navigation');
      expect(tester.takeException(), isNull);
    });

    testWidgets('un audit en erreur ne peut pas être importé', (tester) async {
      final audit = _audit();
      _route(audit)['shell'] = 'Unknown';
      await pump(tester, bundle: _bundle(audit));
      expect(find.textContaining('À corriger avant l’import (1)'), findsOne);
      expect(
        tester
            .widget<FilledButton>(key('reverse-design-front-next-to-target'))
            .onPressed,
        isNull,
      );
    });

    testWidgets('importe dans un nouveau domaine', (tester) async {
      await pump(tester, bundle: _bundle());
      await tester.tap(key('reverse-design-front-next-to-target'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nouveau domaine'));
      await tester.pumpAndSettle();
      await tester.tap(key('reverse-front-import'));
      await settle(
        tester,
        () => key('reverse-front-result').evaluate().isNotEmpty,
      );
      expect(controller.domainCatalog.domains.last.name, 'Portail client');
      expect(controller.domainCatalog.domains.last.frontendDesign, isNotNull);
    });

    testWidgets('reste lisible sur une fenêtre étroite', (tester) async {
      await pump(tester, bundle: _bundle(), size: const Size(760, 1600));
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(key('reverse-design-front-next-to-target'));
      await tester.pumpAndSettle();
      await tester.tap(key('reverse-design-front-next-to-target'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
