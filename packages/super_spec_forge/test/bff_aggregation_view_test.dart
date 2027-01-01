import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

const _bff = Microservice(
  id: 'svc_bff',
  domainId: 'dom_shop',
  serviceCode: 'portail-bff',
  name: 'Portail BFF',
  kind: DomainSystemKind.bff,
);
const _otherBff = Microservice(
  id: 'svc_bff2',
  domainId: 'dom_shop',
  serviceCode: 'mobile-bff',
  name: 'Mobile BFF',
  kind: DomainSystemKind.bff,
);
const _orders = Microservice(
  id: 'svc_orders',
  domainId: 'dom_shop',
  serviceCode: 'orders-api',
  name: 'Orders API',
  kind: DomainSystemKind.microservice,
);
const _delivery = Microservice(
  id: 'svc_delivery',
  domainId: 'dom_shop',
  serviceCode: 'delivery-api',
  name: 'Delivery API',
  kind: DomainSystemKind.microservice,
);

FrontendScreenApiCallSpec _call(
  String method,
  String path, [
  FrontendApiCallTrigger trigger = FrontendApiCallTrigger.load,
]) => FrontendScreenApiCallSpec(method: method, path: path, trigger: trigger);

FrontendScreenDesignSpec _screen(
  String id,
  String name,
  List<FrontendScreenApiCallSpec> calls,
) => FrontendScreenDesignSpec(
  id: id,
  technicalName: '${id}Screen',
  name: name,
  routePath: '/$id',
  apiCalls: calls,
);

FunctionalDomain _domain({List<FrontendScreenDesignSpec>? screens}) {
  final contracts = DomainContracts.empty.patch(
    'dto:\n  HomeViewModel: xresponsedto\n',
    null,
    _bff.id,
  );
  var inbound = DomainInboundEndpoints.empty.patch(
    'bff:\n'
    '  GET /home:\n'
    '  GET /me:\n'
    '  POST /orders/{id}/cancel:\n'
    '  GET /tracking/{id}:\n'
    '  GET /mobile:\n'
    '  GET /raw/orders:\n',
    externalTypes: const {'HomeViewModel'},
  );
  void endpoint(String path, String serviceId, List<String> useCases) {
    final node = inbound.endpoints.firstWhere(
      (n) => DomainInboundEndpoints.openApiPathOf(n) == path,
    );
    inbound = inbound.withDetails(
      node.id,
      inbound
          .detailsFor(node.id)
          .copyWith(
            serviceId: serviceId,
            linkedUseCaseIds: useCases,
            responsesSource: path == '/home'
                ? '200:\n  home: HomeViewModel\n'
                : null,
          ),
    );
  }

  endpoint('/home', _bff.id, const ['uc_home']);
  endpoint('/me', _bff.id, const ['uc_me']);
  endpoint('/orders/{id}/cancel', _bff.id, const ['uc_cancel']);
  endpoint('/tracking/{id}', _bff.id, const []);
  endpoint('/mobile', _otherBff.id, const ['uc_home']);
  endpoint('/raw/orders', _orders.id, const []);

  var outbound = DomainOutboundMappings.empty.patch(
    'orders:\n  GET /orders:\n  POST /orders/{id}/cancel:\n'
    'delivery:\n  DELETE /shipments/{id}:\n'
    'promo:\n  GET /promo:\n',
    defaultServiceId: _bff.id,
  );
  void call(
    String path, {
    String? target,
    List<String> useCases = const [],
    String port = '',
  }) {
    final node = outbound.calls.firstWhere(
      (n) => DomainOutboundMappings.openApiPathOf(n) == path,
    );
    outbound = outbound.withDetails(
      node.id,
      outbound
          .detailsFor(node.id)
          .copyWith(
            targetServiceId: target,
            linkedUseCaseIds: useCases,
            outboundPortName: port,
            errorMappings: path == '/orders'
                ? [
                    OutboundErrorMappingRule(
                      id: 'e1',
                      externalStatusOrCode: '503',
                      domainErrorName: 'OrdersUnavailable',
                      fallbackStrategy: 'Liste vide',
                    ),
                  ]
                : null,
          ),
    );
  }

  call('/orders', target: _orders.id, port: 'OrdersPort');
  call('/orders/{id}/cancel', target: _orders.id, useCases: ['uc_cancel']);
  call('/shipments/{id}', target: _delivery.id, useCases: ['uc_cancel']);
  call('/promo', useCases: ['uc_me']);

  return FunctionalDomain(
    id: 'dom_shop',
    domainCode: 'shop',
    name: 'Boutique',
    contracts: contracts,
    inboundEndpoints: inbound,
    outboundMappings: outbound,
    useCaseOrchestration: UseCaseOrchestrationSpec(
      useCases: [
        ApplicationUseCaseSpec(
          id: 'uc_home',
          code: 'UC-001',
          name: 'GetHome',
          outboundPorts: const ['OrdersPort.list'],
        ),
        ApplicationUseCaseSpec(id: 'uc_me', code: 'UC-002', name: 'GetMe'),
        ApplicationUseCaseSpec(
          id: 'uc_cancel',
          code: 'UC-003',
          name: 'CancelOrder',
        ),
      ],
    ),
    frontendDesign: FrontendDesignSpec(
      screens:
          screens ??
          [
            _screen('home', 'Accueil', [
              _call('GET', '/home'),
              _call('GET', '/me'),
            ]),
            _screen('order', 'Détail commande', [
              _call('GET', '/raw/orders'),
              _call(
                'POST',
                '/orders/:id/cancel',
                FrontendApiCallTrigger.submit,
              ),
            ]),
            _screen('tracking', 'Suivi', [_call('GET', '/tracking/:id')]),
            _screen('profile', 'Mon profil', [
              _call('GET', '/me'),
              _call('PUT', '/me', FrontendApiCallTrigger.submit),
            ]),
            _screen('mobile', 'Mobile', [_call('GET', '/mobile')]),
            _screen('about', 'À propos', const []),
          ],
    ),
  );
}

DomainCatalog _catalog(FunctionalDomain domain) => DomainCatalog(
  domains: [domain],
  microservices: const [_bff, _otherBff, _orders, _delivery],
);

BffAggregationOverview _resolve({String? bffId}) {
  final domain = _domain();
  return BffScreenChainResolver.resolve(
    domain,
    catalog: _catalog(domain),
    bffId: bffId,
  );
}

class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore(super.rootDirectory);
  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async =>
      const <SpecProjectSummary>[];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemDomainCatalogStore extends DomainCatalogStore {
  _MemDomainCatalogStore(super.rootDirectory, this._catalog);
  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

class _MemGlossaryStore extends CompanyGlossaryStore {
  _MemGlossaryStore(super.rootDirectory);
  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;
  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async =>
      const <SpecChatMessage>[];
  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemDictionaryStore extends ModelDictionaryStore {
  _MemDictionaryStore(super.rootDirectory);
  @override
  Future<BusinessObjectModelPreferences> load() async =>
      BusinessObjectModelPreferences.defaults;
  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {}
}

class _MemRateCardStore extends EnterpriseRateCardStore {
  _MemRateCardStore(super.rootDirectory);
  @override
  Future<EnterpriseRateCard> load() async => EnterpriseRateCard.defaults;
  @override
  Future<void> save(EnterpriseRateCard card) async {}
}

class _MemAdrStore extends AdrCatalogStore {
  _MemAdrStore(super.rootDirectory);
  @override
  Future<AdrCatalog> loadCatalog() async => AdrCatalog.empty;
  @override
  Future<void> saveCatalog(AdrCatalog catalog) async {}
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async =>
      const <SpecChatMessage>[];
  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

Future<SpecForgeController> _createController(
  Directory tempDir, {
  required DomainCatalog catalog,
  SpecForgeProject? project,
}) async {
  final projectStore = _MemProjectStore(tempDir);
  if (project != null) {
    await projectStore.saveProject(project);
  }
  final controller = SpecForgeController(
    store: projectStore,
    domainCatalogStore: _MemDomainCatalogStore(tempDir, catalog),
    glossaryStore: _MemGlossaryStore(tempDir),
    modelDictionaryStore: _MemDictionaryStore(tempDir),
    enterpriseRateCardStore: _MemRateCardStore(tempDir),
    adrCatalogStore: _MemAdrStore(tempDir),
  );
  await controller.initialize();
  if (project != null) {
    await controller.openProject(project.id);
  }
  return controller;
}

void main() {
  group('BffScreenChainResolver', () {
    BffScreenChain screen(String id, [BffAggregationOverview? overview]) =>
        (overview ?? _resolve()).screens.firstWhere((s) => s.screen.id == id);

    test('suit la chaîne jusqu’aux microservices, par port ou lien', () {
      final home = screen('home').endpoints.first;
      expect(home.owner, _bff);
      expect(home.contractNames, ['HomeViewModel']);
      expect(home.useCases.single.name, 'GetHome');
      expect(home.outboundCalls.single.signature, 'GET /orders');
      expect(home.targets.single.service, _orders);
      expect(home.gaps, isEmpty);

      final cancel = screen('order').endpoints.last;
      expect(cancel.targets.map((t) => t.name), ['Orders API', 'Delivery API']);
      expect(cancel.gaps, isEmpty);
    });

    test('signale chaque maillon manquant', () {
      expect(screen('tracking').endpoints.single.gaps, [BffChainGap.useCase]);
      expect(screen('profile').endpoints.last.gaps, [BffChainGap.endpoint]);
      final me = screen('home').endpoints.last;
      expect(me.gaps, [BffChainGap.target]);
      expect(me.targets.single.name, 'promo');
      expect(me.targets.single.service, isNull);
      expect(screen('about').endpoints, isEmpty);
      expect(screen('about').gapsCount, 0);
    });

    test('signale un cas d’usage sans appel sortant', () {
      final base = _domain();
      final domain = base.copyWith(
        outboundMappings: DomainOutboundMappings.empty,
      );
      final overview = BffScreenChainResolver.resolve(
        domain,
        catalog: _catalog(domain),
      );
      expect(screen('home', overview).endpoints.first.gaps, [
        BffChainGap.outbound,
      ]);
    });

    test('distingue un appel direct et partage les endpoints', () {
      final overview = _resolve();
      final raw = screen('order').endpoints.first;
      expect(raw.isDirect, isTrue);
      expect(raw.targets.single.service, _orders);
      expect(raw.gaps, isEmpty);

      final me = screen('home', overview).endpoints.last;
      expect(
        overview.screensSharing(me.endpointId, 'home').map((s) => s.screen.id),
        ['profile'],
      );
      expect(overview.screensSharing(null, 'home'), isEmpty);
    });

    test('trie les services par usage et filtre par BFF', () {
      final all = _resolve();
      expect(all.targets.first.name, 'Orders API');
      expect(all.screens, hasLength(6));

      final portal = _resolve(bffId: _bff.id);
      expect(portal.screens.map((s) => s.screen.id), isNot(contains('mobile')));
      final mobile = _resolve(bffId: _otherBff.id);
      expect(mobile.screens.map((s) => s.screen.id), contains('mobile'));
      expect(mobile.screens.map((s) => s.screen.id), isNot(contains('home')));
    });
  });

  group('BffAggregationView', () {
    late Directory root;
    late SpecForgeController controller;
    late BffAggregationNavigationController nav;
    late List<String> opened;

    setUp(() {
      root = Directory.systemTemp.createTempSync('bff_view_');
      nav = BffAggregationNavigationController();
      opened = [];
    });

    Future<void> pump(
      WidgetTester tester, {
      List<FrontendScreenDesignSpec>? screens,
      Size size = const Size(1440, 1000),
      Brightness brightness = Brightness.light,
    }) async {
      await tester.binding.setSurfaceSize(size);
      final domain = _domain(screens: screens);
      controller = await _createController(root, catalog: _catalog(domain));
      addTearDown(() async {
        await tester.binding.setSurfaceSize(null);
        await tester.pumpWidget(const SizedBox());
        controller.dispose();
        nav.dispose();
        root.deleteSync(recursive: true);
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: BffAggregationView(
              controller: controller,
              navigationController: nav,
              onManageDomains: () => opened.add('domains'),
              onOpenScreen: (_, id) => opened.add('screen:$id'),
              onOpenInbound: (_, {serviceId, searchQuery}) =>
                  opened.add('inbound:$serviceId:$searchQuery'),
              onOpenOutbound: (_, {serviceId, searchQuery}) =>
                  opened.add('outbound:$serviceId:$searchQuery'),
              onOpenUseCase: (_, id) => opened.add('usecase:$id'),
              onOpenContracts: (_) => opened.add('contracts'),
              onOpenReverseFront: () => opened.add('reverse'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder key(String value) => find.byKey(ValueKey(value));
    Future<void> tap(WidgetTester tester, String value) async {
      await tester.ensureVisible(key(value));
      await tester.pumpAndSettle();
      await tester.tap(key(value));
      await tester.pumpAndSettle();
    }

    testWidgets('matrice : déplie, détaille et ouvre la bonne fiche', (
      tester,
    ) async {
      await pump(tester);
      expect(find.text('Quel écran dépend de quel service ?'), findsOneWidget);
      expect(key('bff-open-home-0'), findsNothing);
      await tap(tester, 'bff-expand-home');
      expect(key('bff-open-home-0'), findsOneWidget);

      await tap(tester, 'bff-cell-order-all-svc_orders');
      final detail = key('bff-detail');
      expect(
        find.descendant(
          of: detail,
          matching: find.text('Appel direct, sans passer par un BFF'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: detail,
          matching: find.text('Appelé par 2 endpoints de cet écran.'),
        ),
        findsOneWidget,
      );

      await tap(tester, 'bff-cell-order-all-svc_delivery');
      await tap(tester, 'bff-detail-open-screen');
      expect(nav.screenId, 'order');
      expect(nav.callIndex, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('fiche : liens vers les ateliers et endpoint partagé', (
      tester,
    ) async {
      await pump(tester);
      await tap(tester, 'bff-open-home');
      expect(find.text('Chaîne de GET /home'), findsOneWidget);
      expect(find.textContaining('repli : Liste vide'), findsOneWidget);

      await tap(tester, 'bff-step-endpoint');
      await tap(tester, 'bff-step-contract');
      await tap(tester, 'bff-step-usecase');
      await tap(tester, 'bff-outbound-0');
      await tap(tester, 'bff-sheet-open-screen');
      expect(opened, [
        'inbound:svc_bff:/home',
        'contracts',
        'usecase:uc_home',
        'outbound:svc_bff:/orders',
        'screen:home',
      ]);

      await tap(tester, 'bff-endpoint-1');
      await tap(tester, 'bff-shared-profile');
      expect(nav.screenId, 'profile');
      expect(find.textContaining('Le front appelle PUT /me'), findsOneWidget);
      await tap(tester, 'bff-sheet-back');
      expect(nav.level, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('sans appel API, oriente vers l’import du front', (
      tester,
    ) async {
      await pump(tester, screens: [_screen('about', 'À propos', const [])]);
      expect(key('bff-empty-state'), findsOneWidget);
      await tap(tester, 'bff-open-reverse-front-btn');
      await tap(tester, 'bff-open-screens-btn');
      expect(opened, ['reverse', 'screen:null']);
    });

    testWidgets('reste utilisable dans une fenêtre étroite et en sombre', (
      tester,
    ) async {
      await pump(
        tester,
        size: const Size(700, 900),
        brightness: Brightness.dark,
      );
      expect(tester.takeException(), isNull);
      for (final id in ['home', 'order', 'tracking', 'about']) {
        nav.openScreen(id);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: id);
      }
    });
  });

  testWidgets('shell : ouvre l’atelier, puis y revient sur la même fiche', (
    tester,
  ) async {
    final root = Directory.systemTemp.createTempSync('bff_shell_');
    await tester.binding.setSurfaceSize(const Size(1500, 1000));
    final domain = _domain();
    final controller = await _createController(root, catalog: _catalog(domain));
    addTearDown(() async {
      await tester.binding.setSurfaceSize(null);
      await tester.pumpWidget(const SizedBox());
      controller.dispose();
      root.deleteSync(recursive: true);
    });
    await tester.pumpWidget(
      MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
    );
    await tester.pumpAndSettle();
    Finder key(String value) => find.byKey(ValueKey(value));

    await tester.tap(find.text('Design').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('design-link-bff_screens'));
    await tester.pumpAndSettle();
    await tester.tap(key('design-link-bff_screens'));
    await tester.pumpAndSettle();
    await tester.tap(key('bff-open-tracking'));
    await tester.pumpAndSettle();
    await tester.tap(key('bff-gap-action-0-useCase'));
    await tester.pumpAndSettle();
    expect(find.byType(InboundEntryPointsView), findsOneWidget);

    tester
        .widget<InboundEntryPointsView>(find.byType(InboundEntryPointsView))
        .onBack();
    await tester.pumpAndSettle();
    expect(find.text('Chaîne de GET /tracking/{id}'), findsOneWidget);

    await tester.tap(key('bff-sheet-open-screen'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FrontendScreensViewsView>(
            find.byType(FrontendScreensViewsView),
          )
          .initialScreenId,
      'tracking',
    );
    expect(tester.takeException(), isNull);
  });
}
