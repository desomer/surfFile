import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/models/architecture_decision_record.dart';
import 'package:super_spec_forge/models/business_object_model_preferences.dart';
import 'package:super_spec_forge/models/company_glossary.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/enterprise_rate_card.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/models/ux/ux_forge_spec.dart';
import 'package:super_spec_forge/models/ux/ux_navigation_spec.dart';
import 'package:super_spec_forge/models/ux/ux_screen_spec.dart';
import 'package:super_spec_forge/services/adr_catalog_store.dart';
import 'package:super_spec_forge/services/company_glossary_store.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/enterprise_rate_card_store.dart';
import 'package:super_spec_forge/services/model_dictionary_store.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/build/build_design_items_view.dart';
import 'package:super_spec_forge/widgets/design/frontend/frontend_navigation_guards_view.dart';
import 'package:super_spec_forge/widgets/design_links_view.dart';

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
  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('super_spec_forge_nav_ui_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  testWidgets(
    'FrontendNavigationGuardsView : 4 onglets, promotion Spec UX, matrice interactive Routes x Guards et diagnostics',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final domain = FunctionalDomain(
        id: 'dom_orders',
        name: 'Commandes',
        domainCode: 'orders',
      );
      final catalog = DomainCatalog(domains: <FunctionalDomain>[domain]);
      final project = SpecForgeProject.fromIdea(
        id: 'proj_1',
        name: 'Portail Commandes',
        idea: 'Suivi commandes',
      ).copyWith(
        uxSpec: UxForgeSpec(
          navigation: UxNavigationSpec(
            shellPattern: UxShellPattern.navigationRail,
            routes: <UxRouteNode>[
              UxRouteNode(
                id: 'ux_rt_orders',
                path: '/orders',
                title: 'Commandes',
                permissionRuleIds: const <String>['RG-001'],
              ),
              UxRouteNode(
                id: 'ux_rt_public',
                path: '/login',
                title: 'Connexion',
                showInPrimaryNav: false,
              ),
            ],
          ),
          screens: <UxScreenSpec>[
            UxScreenSpec(
              id: 'ux_scr_orders',
              code: 'SCR-001',
              name: 'Commandes',
              routeId: 'ux_rt_orders',
            ),
          ],
        ),
      );

      final controller = await _createController(
        tempDir,
        catalog: catalog,
        project: project,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FrontendNavigationGuardsView(
              controller: controller,
              initialDomainId: 'dom_orders',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('frontend-navigation-guards-view')),
        findsOneWidget,
      );

      // 1. Promotion Spec UX -> crée shell, 2 routes, 2 guards
      await tester.tap(
        find.byKey(const ValueKey('front-nav-promote-ux-btn')),
      );
      await tester.pumpAndSettle();

      final promotedNav =
          controller.frontendDesignForDomain('dom_orders').navigation;
      expect(promotedNav.shells.length, 1);
      expect(promotedNav.routes.length, 2);
      expect(promotedNav.guards.length, 2);

      // Bandeau de diagnostics présent (ex. AuthGuard sans redirectRouteId au départ)
      expect(
        find.byKey(const ValueKey('front-nav-diagnostics-banner')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('front-nav-diagnostics-toggle')),
      );
      await tester.pumpAndSettle();

      // 2. Onglet Routes & Paramètres : ajout d'un paramètre query
      await tester.tap(find.byKey(const ValueKey('front-nav-tab-routes')));
      await tester.pumpAndSettle();
      for (final route in promotedNav.routes) {
        final focusButton = find.descendant(
          of: find.byKey(ValueKey('route-tile-${route.id}')),
          matching: find.byIcon(Icons.center_focus_weak_outlined),
        );
        await tester.tap(focusButton);
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('Focus IA (2)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('front-nav-add-param-btn')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('param-dialog-name')),
        'status',
      );
      await tester.tap(find.byKey(const ValueKey('param-dialog-save')));
      await tester.pumpAndSettle();

      final updatedRoutes =
          controller.frontendDesignForDomain('dom_orders').navigation.routes;
      expect(
        updatedRoutes.first.params.any((p) => p.name == 'status'),
        isTrue,
      );

      // 3. Onglet Guards & Matrice : toggle checkbox dans la matrice Routes x Guards
      await tester.tap(find.byKey(const ValueKey('front-nav-tab-guards')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Focus IA (2)'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('front-nav-access-matrix')),
        findsOneWidget,
      );

      final loginRoute = updatedRoutes.firstWhere((r) => r.path == '/login');
      final firstGuard =
          controller.frontendDesignForDomain('dom_orders').navigation.guards.first;
      final cellFinder = find.byKey(
        ValueKey('front-nav-matrix-cell-${loginRoute.id}-${firstGuard.id}'),
      );
      await tester.ensureVisible(cellFinder);
      await tester.tap(cellFinder);
      await tester.pumpAndSettle();

      final afterToggle = controller
          .frontendDesignForDomain('dom_orders')
          .navigation
          .routeById(loginRoute.id)!;
      expect(afterToggle.guardIds, contains(firstGuard.id));

      // 4. Onglet Deep Links & Erreurs : ajout deep link + enregistrement message fallback
      await tester.tap(find.byKey(const ValueKey('front-nav-tab-deeplinks')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('front-nav-add-deeplink-btn')),
      );
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('deeplink-dialog-name')),
        'Lien commandes',
      );
      await tester.enterText(
        find.byKey(const ValueKey('deeplink-dialog-uri')),
        'https://app.example.com/orders',
      );
      await tester.tap(find.byKey(const ValueKey('deeplink-dialog-save')));
      await tester.pumpAndSettle();

      expect(
        controller
            .frontendDesignForDomain('dom_orders')
            .navigation
            .deepLinks
            .length,
        1,
      );

      // 5. Sous-titre dynamique dans DesignLinksView
      final sections = DesignLinksView.buildDefaultSections(
        domainCatalog: controller.domainCatalog,
      );
      final frontSection = sections.firstWhere(
        (s) => s.id == 'frontend_designer',
      );
      final navLink = frontSection.items.firstWhere(
        (i) => i.id == 'front_navigation',
      );
      expect(navLink.subtitle, '2 route(s) · 2 guard(s) · 1 shell(s)');
    },
  );

  testWidgets(
    'BuildDesignItemsView affiche Routes Front et Guards Navigation et cycle leurs 4 jalons',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1440, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final domain = FunctionalDomain(
        id: 'dom_orders',
        name: 'Commandes',
        domainCode: 'orders',
        frontendDesign: FrontendDesignSpec(
          navigation: FrontendNavigationSpec(
            routes: <FrontendRouteSpec>[
              FrontendRouteSpec(
                id: 'rt_orders',
                technicalName: 'OrdersListRoute',
                name: 'Commandes',
                path: '/orders',
              ),
            ],
            guards: <FrontendRouteGuardSpec>[
              FrontendRouteGuardSpec(
                id: 'gd_auth',
                technicalName: 'AuthGuard',
                name: 'Authentification',
                kind: FrontendGuardKind.authentication,
              ),
            ],
          ),
        ),
      );
      final catalog = DomainCatalog(domains: <FunctionalDomain>[domain]);
      final controller = await _createController(tempDir, catalog: catalog);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BuildDesignItemsView(
              controller: controller,
              initialDomainId: 'dom_orders',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('build-filter-code-ready')));
      await tester.pumpAndSettle();

      expect(find.text('Routes Front (1)'), findsWidgets);
      expect(find.text('Guards Navigation (1)'), findsOneWidget);
      expect(find.text('OrdersListRoute'), findsOneWidget);
      expect(find.text('AuthGuard'), findsOneWidget);
    },
  );
}
