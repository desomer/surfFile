import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore() : super(Directory('memory_store'));

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
    if (_lastActiveId == projectId) _lastActiveId = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async =>
      <SpecProjectSummary>[];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore() : super(Directory('memory_store'));

  DomainCatalog _catalog = DomainCatalog.empty;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

void main() {
  group('DesignLinksView — sections BFF & Frontend', () {
    test('expose les 4 sections dans l’ordre attendu avec les identifiants alignés sur Build', () {
      final sections = DesignLinksView.defaultSections;
      expect(sections.map((s) => s.id).toList(), <String>[
        'urban_planner_architect',
        'backend_designer',
        'frontend_designer',
        'bff_designer',
      ]);
      expect(sections[0].showSeparatorAfter, isTrue);
      expect(sections[1].showSeparatorAfter, isFalse);
      expect(sections[2].title, 'Pour le concepteur frontend');
      expect(sections[2].items.map((i) => i.id).toList(), <String>[
        'front_presentation',
        'front_navigation',
        'front_design_system',
        'front_state',
        'front_data',
        'front_platform',
      ]);
      expect(sections[3].title, 'Pour le concepteur BFF');
      expect(sections[3].items.map((i) => i.id).toList(), <String>[
        'bff_contracts',
        'bff_orchestration',
        'bff_downstream',
        'bff_auth_session',
      ]);
    });

    test('calcule les sous-titres dynamiques BFF et Frontend depuis DomainCatalog et UxForgeSpec', () {
      final catalog = DomainCatalog(
        domains: const <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_sales',
            domainCode: 'sales',
            name: 'Ventes',
          ),
        ],
        microservices: const <Microservice>[
          Microservice(
            id: 'svc_bff_portal',
            domainId: 'dom_sales',
            serviceCode: 'portal-bff',
            name: 'Portail BFF',
            kind: DomainSystemKind.bff,
          ),
          Microservice(
            id: 'svc_orders',
            domainId: 'dom_sales',
            serviceCode: 'orders-api',
            name: 'Orders Service',
            kind: DomainSystemKind.microservice,
          ),
          Microservice(
            id: 'svc_stripe',
            domainId: 'dom_sales',
            serviceCode: 'stripe-ext',
            name: 'Stripe',
            kind: DomainSystemKind.externalApp,
          ),
          Microservice(
            id: 'svc_web',
            domainId: 'dom_sales',
            serviceCode: 'customer-web',
            name: 'Portail Web',
            kind: DomainSystemKind.webFront,
          ),
          Microservice(
            id: 'svc_mobile',
            domainId: 'dom_sales',
            serviceCode: 'sales-mobile',
            name: 'App Mobile',
            kind: DomainSystemKind.mobileApp,
          ),
        ],
        techStacks: const <BuildTechStackProfile>[
          BuildTechStackProfile.tsNestJsPreset,
          BuildTechStackProfile.bffTsNestJsPreset,
          BuildTechStackProfile.frontFlutterRiverpodPreset,
        ],
      );

      final uxSpec = UxForgeSpec(
        navigation: UxNavigationSpec(
          shellPattern: UxShellPattern.sidebar,
          routes: <UxRouteNode>[
            UxRouteNode(id: 'r_home', path: '/', title: 'Accueil'),
            UxRouteNode(id: 'r_orders', path: '/orders', title: 'Commandes'),
          ],
          visualTheme: const UxVisualThemeSeed(
            accentHex: '#0F766E',
            density: UxDensityProfile.comfortable,
          ),
        ),
        screens: <UxScreenSpec>[
          UxScreenSpec(
            id: 'scr_home',
            code: 'SCR-001',
            name: 'Tableau de bord',
            routeId: 'r_home',
          ),
          UxScreenSpec(
            id: 'scr_orders',
            code: 'SCR-002',
            name: 'Commandes',
            routeId: 'r_orders',
          ),
          UxScreenSpec(
            id: 'scr_order_detail',
            code: 'SCR-003',
            name: 'Détail commande',
            routeId: 'r_orders',
          ),
        ],
      );

      final sections = DesignLinksView.buildDefaultSections(
        domainCatalog: catalog,
        uxSpec: uxSpec,
        activeProjectName: 'Atlas',
      );
      expect(sections.map((s) => s.title).toList(), <String>[
        'Pour l’urbaniste & architecte',
        'Pour le concepteur backend — Atlas',
        'Pour le concepteur frontend — Atlas',
        'Pour le concepteur BFF — Atlas',
      ]);
      expect(sections.first.showSeparatorAfter, isTrue);
      final byId = <String, DesignLinkItem>{
        for (final section in sections)
          for (final item in section.items) item.id: item,
      };

      expect(byId['bff_contracts']!.subtitle, '1 BFF · 3 écran(s) cibles');
      expect(
        byId['bff_orchestration']!.subtitle,
        '1 BFF · Fan-out/fan-in & fallbacks',
      );
      expect(byId['bff_downstream']!.subtitle, '2 cible(s) · ACL & résilience');
      expect(
        byId['bff_auth_session']!.subtitle,
        '1 BFF · Sessions, Redis & quotas',
      );

      expect(
        byId['front_design_system']!.subtitle,
        'Thème #0F766E · Équilibrée',
      );
      expect(
        byId['front_presentation']!.subtitle,
        '3 écran(s) UX · Formulaires & 4 états',
      );
      expect(byId['front_navigation']!.subtitle, '2 route(s) · Barre latérale');
      expect(
        byId['front_state']!.subtitle,
        '2 front(s) · États & invalidation',
      );
      expect(byId['front_data']!.subtitle, '1 BFF cible(s) · DTOs & mappers');
      expect(
        byId['front_platform']!.subtitle,
        '1 mobile · 1 web · Offline-first',
      );

      // Quand domain.frontendDesign contient des composants UI et écrans conçus,
      // leurs compteurs priment sur les sous-titres issus de UxForgeSpec.
      final catalogWithFrontendDesign = catalog.copyWith(
        domains: <FunctionalDomain>[
          catalog.domains.single.copyWith(
            frontendDesign: FrontendDesignSpec(
              components: <FrontendUiComponentSpec>[
                FrontendUiComponentSpec(
                  id: 'comp_badge',
                  technicalName: 'OrderStatusBadge',
                  name: 'Badge statut commande',
                ),
                FrontendUiComponentSpec(
                  id: 'comp_card',
                  technicalName: 'OrderSummaryCard',
                  name: 'Carte résumé commande',
                ),
              ],
              screens: <FrontendScreenDesignSpec>[
                FrontendScreenDesignSpec(
                  id: 'scr_fe_orders',
                  code: 'SCR-001',
                  technicalName: 'OrdersListScreen',
                  name: 'Liste des commandes',
                  routePath: '/orders',
                ),
                FrontendScreenDesignSpec(
                  id: 'scr_fe_detail',
                  code: 'SCR-002',
                  technicalName: 'OrderDetailScreen',
                  name: 'Détail commande',
                  routePath: '/orders/:id',
                ),
              ],
            ),
          ),
        ],
      );
      final designedSections = DesignLinksView.buildDefaultSections(
        domainCatalog: catalogWithFrontendDesign,
        uxSpec: uxSpec,
        activeProjectName: 'Atlas',
      );
      final byIdDesigned = <String, DesignLinkItem>{
        for (final section in designedSections)
          for (final item in section.items) item.id: item,
      };
      expect(
        byIdDesigned['front_design_system']!.subtitle,
        '2 composant(s) UI · Tokens',
      );
      expect(
        byIdDesigned['front_presentation']!.subtitle,
        '2 écran(s) conçu(s) · 4 états',
      );
    });

    testWidgets(
      'SpecForgeShell > Design : repli/dépli BFF & Frontend, sous-titres UX dynamiques et SnackBar au clic',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);

        await controller.createProjectFromIdea(
          idea: 'Portail client omnicanal',
          name: 'OmniApp',
          autoKickoff: false,
        );
        await controller.updateProject(
          controller.project!.copyWith(
            uxSpec: UxForgeSpec(
              screens: <UxScreenSpec>[
                UxScreenSpec(
                  id: 'scr_1',
                  code: 'SCR-001',
                  name: 'Accueil',
                  routeId: 'r_1',
                ),
              ],
            ),
          ),
        );

        await tester.pumpWidget(
          SuperSpecForgeApp(controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Design — OmniApp'),
          ),
          findsOneWidget,
        );
        expect(find.text('Pour l’urbaniste & architecte'), findsOneWidget);
        expect(
          find.text('Pour l’urbaniste & architecte — OmniApp'),
          findsNothing,
        );
        final separatorFinder = find.byKey(
          const ValueKey('design-section-separator-urban_planner_architect'),
        );
        expect(separatorFinder, findsOneWidget);
        expect(
          tester
              .getTopLeft(
                find.byKey(
                  const ValueKey(
                    'design-section-header-urban_planner_architect',
                  ),
                ),
              )
              .dy,
          lessThan(tester.getTopLeft(separatorFinder).dy),
        );
        expect(
          tester.getTopLeft(separatorFinder).dy,
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(
                    const ValueKey('design-section-header-backend_designer'),
                  ),
                )
                .dy,
          ),
        );
        expect(
          find.text('Pour le concepteur backend — OmniApp'),
          findsOneWidget,
        );
        expect(
          find.text('Pour le concepteur frontend — OmniApp'),
          findsOneWidget,
        );
        expect(find.text('Pour le concepteur BFF — OmniApp'), findsOneWidget);

        // Sous-titre dynamique alimenté par l'UxSpec du projet actif.
        expect(
          find.text('1 écran(s) UX · Formulaires & 4 états'),
          findsOneWidget,
        );

        // Repli puis dépli de la section « Pour le concepteur BFF ».
        final bffHeader = find.byKey(
          const ValueKey('design-section-header-bff_designer'),
        );
        await tester.ensureVisible(bffHeader);
        await tester.pumpAndSettle();
        await tester.tap(bffHeader);
        await tester.pumpAndSettle();
        expect(find.text('Contrats d’écran & ViewModels'), findsNothing);

        await tester.tap(bffHeader);
        await tester.pumpAndSettle();
        expect(find.text('Contrats d’écran & ViewModels'), findsOneWidget);

        // Clic sur front_presentation -> ouvre FrontendScreensViewsView puis retour vers DesignLinksView.
        final frontPresentationCard = find.byKey(
          const ValueKey('design-link-front_presentation'),
        );
        await tester.ensureVisible(frontPresentationCard);
        await tester.pumpAndSettle();
        await tester.tap(frontPresentationCard);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('frontend-screens-views-view')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-design-view')),
          findsOneWidget,
        );

        // Clic sur front_design_system -> ouvre DesignSystemComponentsView puis retour vers DesignLinksView.
        final frontDesignSystemCard = find.byKey(
          const ValueKey('design-link-front_design_system'),
        );
        await tester.ensureVisible(frontDesignSystemCard);
        await tester.pumpAndSettle();
        await tester.tap(frontDesignSystemCard);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('design-system-components-view')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-design-view')),
          findsOneWidget,
        );

        // Clic sur la carte Frontend Navigation, Shell & Guards -> ouvre l'atelier dédié.
        final frontNavigationCard = find.byKey(
          const ValueKey('design-link-front_navigation'),
        );
        await tester.ensureVisible(frontNavigationCard);
        await tester.pumpAndSettle();
        await tester.tap(frontNavigationCard);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('frontend-navigation-guards-view')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();

        // Clic sur une carte Frontend Lot suivant (front_state) -> grisée + SnackBar « bientôt disponible ».
        final frontStateCard = find.byKey(
          const ValueKey('design-link-front_state'),
        );
        await tester.ensureVisible(frontStateCard);
        await tester.pumpAndSettle();

        final activeLabelText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('design-link-domain_management')),
            matching: find.text('Gestion des domaines'),
          ),
        );
        final comingSoonLabelText = tester.widget<Text>(
          find.descendant(
            of: frontStateCard,
            matching: find.text('Gestion d’état & Flux UI'),
          ),
        );
        expect(comingSoonLabelText.style?.color?.a, lessThan(activeLabelText.style!.color!.a));

        await tester.tap(frontStateCard);
        await tester.pump();
        expect(
          find.text('Gestion d’état & Flux UI — bientôt disponible'),
          findsOneWidget,
        );
      },
    );

    test(
      'marque uniquement les entrées « bientôt disponible » avec isComingSoon',
      () {
        const expectedComingSoonIds = <String>{
          'system_flow_maps',
          'infra_adapters',
          'front_state',
          'front_data',
          'front_platform',
          'bff_contracts',
          'bff_orchestration',
          'bff_downstream',
          'bff_auth_session',
        };

        for (final sections in <List<DesignLinkSection>>[
          DesignLinksView.defaultSections,
          DesignLinksView.buildDefaultSections(),
        ]) {
          final items = sections.expand((s) => s.items).toList();
          final actualComingSoonIds = items
              .where((item) => item.isComingSoon)
              .map((item) => item.id)
              .toSet();
          expect(actualComingSoonIds, expectedComingSoonIds);
        }
      },
    );
  });
}
