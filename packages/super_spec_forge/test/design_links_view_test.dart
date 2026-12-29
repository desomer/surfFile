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
    test('expose les 6 sections dans l’ordre attendu avec les identifiants alignés sur Build et Reverse Design', () {
      final sections = DesignLinksView.defaultSections;
      expect(sections.map((s) => s.id).toList(), <String>[
        'urban_planner_architect',
        'conventions_governance',
        'backend_designer',
        'frontend_designer',
        'bff_designer',
        'reverse_design',
      ]);
      expect(sections[0].showSeparatorAfter, isFalse);
      expect(
        sections[0].items.firstWhere((i) => i.id == 'context_map').label,
        'Urbanisation & Context Map',
      );
      expect(sections[1].title, 'Conventions & Gouvernance Glossaire');
      expect(sections[1].showSeparatorAfter, isTrue);
      expect(sections[1].items.map((i) => i.id).toList(), <String>[
        'modeling_dictionary',
        'glossary_governance',
      ]);
      expect(sections[2].showSeparatorAfter, isFalse);
      expect(sections[2].items.map((i) => i.id).toList(), <String>[
        'models_contracts',
        'value_objects',
        'outbound_mapping',
        'usecase_orchestration',
        'inbound_entry_points',
        'infra_adapters',
        'openspec',
      ]);
      expect(
        sections[2].items.firstWhere((i) => i.id == 'openspec').isComingSoon,
        isFalse,
      );
      expect(sections[3].title, 'Pour le concepteur frontend');
      expect(sections[3].items.map((i) => i.id).toList(), <String>[
        'front_presentation',
        'front_navigation',
        'front_design_system',
        'front_state',
        'front_data',
        'front_platform',
      ]);
      expect(sections[4].title, 'Pour le concepteur BFF');
      expect(sections[4].showSeparatorAfter, isTrue);
      expect(sections[4].items.map((i) => i.id).toList(), <String>[
        'bff_contracts',
        'bff_orchestration',
        'bff_downstream',
        'bff_auth_session',
      ]);
      expect(sections[5].title, 'Reverse Design');
      expect(sections[5].items.map((i) => i.id).toList(), <String>[
        'reverse_design_backend_api',
        'reverse_design_front',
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
      );
      expect(sections.map((s) => s.title).toList(), <String>[
        'Pour l’urbaniste & architecte',
        'Conventions & Gouvernance Glossaire',
        'Pour le concepteur backend',
        'Pour le concepteur frontend',
        'Pour le concepteur BFF',
        'Reverse Design',
      ]);
      expect(sections[2].domainSelector, isNotNull);
      expect(sections[2].domainSelector!.selectedDomain.id, 'dom_sales');
      expect(sections[2].domainSelector!.selectedDomain.name, 'Ventes');
      expect(sections[0].domainSelector, isNull);
      expect(sections[1].domainSelector, isNull);
      expect(sections[3].domainSelector, isNull);
      expect(sections[4].domainSelector, isNull);
      expect(sections[5].domainSelector, isNull);
      expect(sections[0].showSeparatorAfter, isFalse);
      expect(sections[1].showSeparatorAfter, isTrue);
      final byId = <String, DesignLinkItem>{
        for (final section in sections)
          for (final item in section.items) item.id: item,
      };

      expect(
        byId['context_map']!.label,
        'Urbanisation & Context Map',
      );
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
        expect(
          find.text('Conventions & Gouvernance Glossaire'),
          findsOneWidget,
        );
        final separatorFinder = find.byKey(
          const ValueKey('design-section-separator-conventions_governance'),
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
          lessThan(
            tester
                .getTopLeft(
                  find.byKey(
                    const ValueKey(
                      'design-section-header-conventions_governance',
                    ),
                  ),
                )
                .dy,
          ),
        );
        expect(
          tester
              .getTopLeft(
                find.byKey(
                  const ValueKey(
                    'design-section-header-conventions_governance',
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
          find.text('Pour le concepteur backend'),
          findsOneWidget,
        );
        expect(
          find.text('Pour le concepteur frontend'),
          findsOneWidget,
        );
        expect(find.text('Pour le concepteur BFF'), findsOneWidget);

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
            matching: find.text('Gestion des domaines applicatifs'),
          ),
        );
        final comingSoonLabelText = tester.widget<Text>(
          find.descendant(
            of: frontStateCard,
            matching: find.text('Gestion d’état & Flux UI'),
          ),
        );
        expect(
          comingSoonLabelText.style?.color?.a,
          lessThan(activeLabelText.style!.color!.a),
        );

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

    test('filtre les métriques Backend/Frontend/BFF sur les domaines impactés du projet actif, replie sur activeDesignDomainId et affiche les compteurs explicites à 0', () {
      final projectAlpha = SpecForgeProject.fromIdea(
        id: 'proj_alpha',
        name: 'Alpha',
        idea: 'Gestion des ventes',
      );
      final projectBeta =
          SpecForgeProject.fromIdea(
            id: 'proj_beta',
            name: 'Beta',
            idea: 'Portail client autonome',
          ).copyWith(
            uxSpec: UxForgeSpec(
              screens: <UxScreenSpec>[
                UxScreenSpec(
                  id: 'scr_beta_home',
                  code: 'SCR-001',
                  name: 'Accueil Beta',
                  routeId: 'r_beta_home',
                ),
              ],
              navigation: UxNavigationSpec(
                shellPattern: UxShellPattern.topBar,
                routes: <UxRouteNode>[
                  UxRouteNode(
                    id: 'r_beta_home',
                    path: '/beta',
                    title: 'Accueil Beta',
                  ),
                ],
              ),
            ),
          );

      var salesContracts = DomainContracts.parse(
        'models:\n'
        '  Order: model\n'
        '  OrderLine: part\n',
      );
      final orderEntry = salesContracts.groups
          .expand((g) => g.children)
          .firstWhere((e) => e.name == 'Order');
      salesContracts = salesContracts.patch(
        salesContracts.source,
        <String, ContractDetails>{
          ...salesContracts.details,
          orderEntry.id: ContractDetails(
            title: 'Commande',
            specOrigin: SpecOriginBaseline(
              projectId: projectAlpha.id,
              projectName: projectAlpha.name,
              specObjectId: 'obj_order',
              promotedAt: DateTime.utc(2026, 12, 1),
              baseSpecObject: BusinessObjectSpec(
                id: 'obj_order',
                name: 'Commande',
                technicalName: 'Order',
              ),
            ),
          ),
        },
      );

      final shippingContracts = DomainContracts.parse(
        'models:\n'
        '  Parcel: model\n',
      );

      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[
          FunctionalDomain(
            id: 'dom_sales',
            domainCode: 'sales',
            name: 'Ventes',
            contracts: salesContracts,
            valueObjects: <ValueObjectSpec>[
              ValueObjectSpec(
                id: 'vo_order_ref',
                technicalName: 'OrderRef',
                name: 'Référence commande',
              ),
            ],
            useCaseOrchestration: UseCaseOrchestrationSpec(
              useCases: <ApplicationUseCaseSpec>[
                ApplicationUseCaseSpec(
                  id: 'uc_create_order',
                  code: 'UC-001',
                  name: 'CreateOrder',
                  title: 'Créer une commande',
                ),
              ],
            ),
            frontendDesign: FrontendDesignSpec(
              screens: <FrontendScreenDesignSpec>[
                FrontendScreenDesignSpec(
                  id: 'fe_sales_orders',
                  code: 'SCR-001',
                  technicalName: 'SalesOrdersScreen',
                  name: 'Commandes',
                  routePath: '/orders',
                ),
              ],
            ),
          ),
          FunctionalDomain(
            id: 'dom_shipping',
            domainCode: 'shipping',
            name: 'Logistique',
            contracts: shippingContracts,
            valueObjects: <ValueObjectSpec>[
              ValueObjectSpec(
                id: 'vo_tracking',
                technicalName: 'TrackingCode',
                name: 'Code suivi',
              ),
              ValueObjectSpec(
                id: 'vo_weight',
                technicalName: 'ParcelWeight',
                name: 'Poids colis',
              ),
            ],
          ),
        ],
        sharedValueObjects: <ValueObjectSpec>[
          ValueObjectSpec(
            id: 'vo_email',
            technicalName: 'EmailAddress',
            name: 'Adresse email',
          ),
        ],
        microservices: const <Microservice>[
          Microservice(
            id: 'svc_sales_bff',
            domainId: 'dom_sales',
            serviceCode: 'sales-bff',
            name: 'Sales BFF',
            kind: DomainSystemKind.bff,
          ),
          Microservice(
            id: 'svc_sales_web',
            domainId: 'dom_sales',
            serviceCode: 'sales-web',
            name: 'Sales Web',
            kind: DomainSystemKind.webFront,
          ),
          Microservice(
            id: 'svc_shipping_api',
            domainId: 'dom_shipping',
            serviceCode: 'shipping-api',
            name: 'Shipping API',
            kind: DomainSystemKind.microservice,
          ),
        ],
      );

      Map<String, DesignLinkItem> indexById(List<DesignLinkSection> sections) =>
          <String, DesignLinkItem>{
            for (final s in sections)
              for (final item in s.items) item.id: item,
          };

      // 1. activeDesignDomainId='dom_sales' : les 3 sections concepteurs
      //    affichent uniquement les métriques de dom_sales.
      final salesSections = DesignLinksView.buildDefaultSections(
        domainCatalog: catalog,
        activeProject: projectAlpha,
        activeDesignDomainId: 'dom_sales',
      );
      final salesItems = indexById(salesSections);
      // Section globale urbaniste = tout le workspace (2 domaines, 3 apps).
      expect(
        salesItems['domain_management']!.subtitle,
        '2 domaine(s) applicatif(s) · 0 env. · 3 app.',
      );
      expect(
        salesItems['systems_services']!.subtitle,
        '3 applicatif(s) recensé(s)',
      );
      // Sections concepteurs = uniquement dom_sales.
      expect(
        salesSections[2].domainSelector!.selectedDomain.id,
        'dom_sales',
      );
      expect(
        salesItems['models_contracts']!.subtitle,
        '2 modèle(s) & contrat(s)',
      );
      expect(
        salesItems['value_objects']!.subtitle,
        '1 domaine applicatif · 1 partagé(s)',
      );
      expect(
        salesItems['usecase_orchestration']!.subtitle,
        '1 cas d’usage défini(s)',
      );
      expect(salesItems['outbound_mapping']!.subtitle, '0 appel(s) sortant(s)');
      expect(
        salesItems['inbound_entry_points']!.subtitle,
        '0 endpoint(s) défini(s)',
      );
      expect(
        salesItems['front_presentation']!.subtitle,
        '1 écran(s) conçu(s) · 4 états',
      );
      expect(
        salesItems['bff_contracts']!.subtitle,
        '1 BFF · ViewModels & RFC 7807',
      );

      // 2. Sans activeDesignDomainId explicite : repli sur le premier domaine
      //    du catalogue (dom_sales), identique au fil d'Ariane Design.
      final defaultDomainSections = DesignLinksView.buildDefaultSections(
        domainCatalog: catalog,
        activeProject: projectBeta,
      );
      expect(
        defaultDomainSections[2].domainSelector!.selectedDomain.id,
        'dom_sales',
      );
      expect(
        indexById(defaultDomainSections)['models_contracts']!.subtitle,
        '2 modèle(s) & contrat(s)',
      );

      // 3. Catalogue vide avec projet actif : aucun sélecteur de domaine,
      //    compteurs explicites à 0 et sous-titres UX du projet actif.
      final emptyCatalogItems = indexById(
        DesignLinksView.buildDefaultSections(
          domainCatalog: DomainCatalog(),
          activeProject: projectBeta,
        ),
      );
      expect(
        emptyCatalogItems['models_contracts']!.subtitle,
        '0 modèle(s) & contrat(s)',
      );
      expect(
        emptyCatalogItems['outbound_mapping']!.subtitle,
        '0 appel(s) sortant(s)',
      );
      expect(
        emptyCatalogItems['usecase_orchestration']!.subtitle,
        '0 cas d’usage · 0 saga(s)',
      );
      expect(
        emptyCatalogItems['inbound_entry_points']!.subtitle,
        '0 endpoint(s) défini(s)',
      );
      expect(
        emptyCatalogItems['front_presentation']!.subtitle,
        '1 écran(s) UX · Formulaires & 4 états',
      );
      expect(
        emptyCatalogItems['front_navigation']!.subtitle,
        '1 route(s) · Barre supérieure',
      );
      expect(
        emptyCatalogItems['bff_contracts']!.subtitle,
        '0 BFF · 1 écran(s) cibles',
      );

      // 4. activeDesignDomainId='dom_shipping' : filtre sur dom_shipping,
      //    indépendamment du projet actif.
      final shippingSections = DesignLinksView.buildDefaultSections(
        domainCatalog: catalog,
        activeProject: projectAlpha,
        activeDesignDomainId: 'dom_shipping',
      );
      final shippingItems = indexById(shippingSections);
      expect(
        shippingSections[2].domainSelector!.selectedDomain.id,
        'dom_shipping',
      );
      expect(
        shippingItems['models_contracts']!.subtitle,
        '1 modèle(s) & contrat(s)',
      );
      expect(
        shippingItems['value_objects']!.subtitle,
        '2 domaine applicatif · 1 partagé(s)',
      );
      expect(
        shippingItems['bff_downstream']!.subtitle,
        '1 cible(s) · ACL & résilience',
      );
    });

    testWidgets(
      'SpecForgeShell > Design : le sélecteur de domaine actif dans les en-têtes change le domaine et met à jour les compteurs',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final projectStore = _MemorySpecProjectStore();
        final domainStore = _MemoryDomainCatalogStore();
        final controller = SpecForgeController(
          store: projectStore,
          domainCatalogStore: domainStore,
        );
        addTearDown(controller.dispose);

        await controller.createProjectFromIdea(
          idea: 'Gestion commandes',
          name: 'ProjetA',
          autoKickoff: false,
        );

        final salesContracts = DomainContracts.parse(
          'models:\n'
          '  Order: model\n',
        );
        final billingContracts = DomainContracts.parse(
          'models:\n'
          '  Invoice: model\n'
          '  CreditNote: model\n',
        );
        await controller.updateDomainCatalog(
          DomainCatalog(
            domains: <FunctionalDomain>[
              FunctionalDomain(
                id: 'dom_sales',
                domainCode: 'sales',
                name: 'Ventes',
                contracts: salesContracts,
                valueObjects: <ValueObjectSpec>[
                  ValueObjectSpec(
                    id: 'vo_money',
                    technicalName: 'Money',
                    name: 'Montant',
                  ),
                ],
              ),
              FunctionalDomain(
                id: 'dom_billing',
                domainCode: 'billing',
                name: 'Facturation',
                contracts: billingContracts,
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          SuperSpecForgeApp(controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        // Par défaut, le 1er domaine (Ventes) est actif sur le sélecteur unique
        // de la section backend (sans doublon sur frontend / BFF).
        final backendSelector = find.byKey(
          const ValueKey('design-section-domain-selector-backend_designer'),
        );
        expect(backendSelector, findsOneWidget);
        expect(
          find.descendant(of: backendSelector, matching: find.text('Ventes')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('design-section-domain-selector-frontend_designer'),
          ),
          findsNothing,
        );
        expect(
          find.byKey(
            const ValueKey('design-section-domain-selector-bff_designer'),
          ),
          findsNothing,
        );
        expect(find.text('1 modèle(s) & contrat(s)'), findsOneWidget);
        expect(find.text('1 Value Object(s)'), findsOneWidget);
        expect(find.text('0 appel(s) sortant(s)'), findsOneWidget);

        // Changement vers Facturation via le menu déroulant de la section backend.
        await tester.tap(backendSelector);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey(
              'design-section-domain-option-backend_designer-dom_billing',
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(controller.activeDesignDomainId, 'dom_billing');
        expect(
          find.descendant(
            of: backendSelector,
            matching: find.text('Facturation'),
          ),
          findsOneWidget,
        );
        expect(find.text('2 modèle(s) & contrat(s)'), findsOneWidget);
        expect(find.text('0 Value Object(s)'), findsOneWidget);
        expect(find.text('0 cas d’usage · 0 saga(s)'), findsOneWidget);
        // La section globale conserve les 2 domaines applicatifs.
        expect(
          find.text('2 domaine(s) applicatif(s) · 0 env. · 0 app.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'menus Spec & Design : colore le nom du projet et la feature active avec la couleur Seed (colorScheme.primary)',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        const customSeed = Color(0xFF0F766E);
        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);

        await controller.createProjectFromIdea(
          idea: 'Mobilité partagée',
          name: 'MobilityHub',
          autoKickoff: false,
        );
        final project = controller.project!;
        final initiative = project.initiatives.single;
        final updatedProject = project.copyWith(
          initiatives: <SpecInitiative>[
            initiative.copyWith(
              features: <SpecFeatureSpec>[
                initiative.features.single.copyWith(
                  code: 'FEAT-01',
                  name: 'Parc véhicules',
                ),
                SpecFeatureSpec(
                  id: 'feat_booking',
                  code: 'FEAT-02',
                  name: 'Réservation bornes',
                ),
              ],
            ),
          ],
          activeFeatureId: 'feat_booking',
        );
        await controller.updateProject(updatedProject);
        await controller.updateDomainCatalog(
          DomainCatalog(
            domains: const <FunctionalDomain>[
              FunctionalDomain(
                id: 'dom_mobility',
                domainCode: 'mobility',
                name: 'Référentiel mobilité',
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          SuperSpecForgeApp(
            controller: controller,
            restoreLastProject: false,
            initialThemeMode: ThemeMode.light,
            initialSeedColor: customSeed,
            persistThemeSettings: false,
          ),
        );
        await tester.pumpAndSettle();

        final expectedPrimary = ColorScheme.fromSeed(
          seedColor: customSeed,
          brightness: Brightness.light,
        ).primary;

        // 1. Menu Spec : section Spécifications encadrée (projet en couleur Seed)
        // + sélecteur déroulant de FEAT actif (style DesignDomainSelectorPill).
        final specFrame = find.byKey(
          const ValueKey('spec-section-frame-spec_specification'),
        );
        expect(specFrame, findsOneWidget);
        final specFrameBox = tester.widget<Container>(specFrame).decoration
            as BoxDecoration?;
        expect(specFrameBox, isNotNull);
        expect(specFrameBox!.border, isNotNull);
        expect(specFrameBox.color, isNotNull);

        final specHeader = find.byKey(
          const ValueKey('spec-section-header-spec_specification'),
        );
        expect(
          find.descendant(of: specFrame, matching: specHeader),
          findsOneWidget,
        );
        final specHeaderText = tester.widget<Text>(
          find.descendant(
            of: specHeader,
            matching: find.text('Spécifications — MobilityHub'),
          ),
        );
        final specSpans = specHeaderText.textSpan!.toPlainText();
        expect(specSpans, 'Spécifications — MobilityHub');
        final specChildren = (specHeaderText.textSpan! as TextSpan).children!;
        expect(specChildren, hasLength(2));
        expect((specChildren[0] as TextSpan).text, 'Spécifications — ');
        expect((specChildren[0] as TextSpan).style, isNull);
        final specAccentSpan = specChildren[1] as TextSpan;
        expect(specAccentSpan.text, 'MobilityHub');
        expect(specAccentSpan.style?.color, expectedPrimary);

        final specFeatSelector = find.byKey(
          const ValueKey('spec-section-feature-selector-spec_specification'),
        );
        expect(
          find.descendant(of: specFrame, matching: specFeatSelector),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: specFeatSelector,
            matching: find.text('FEAT-02 · Réservation bornes'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: specFrame,
            matching: find.byKey(
              const ValueKey('spec-section-header-spec_estimation'),
            ),
          ),
          findsNothing,
        );

        // Sous-titre projet › feature de la carte Wizard de spécification en couleur Seed.
        final wizardSubtitle = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('spec-link-wizard')),
            matching: find.text('MobilityHub › FEAT-02 · Réservation bornes'),
          ),
        );
        expect(wizardSubtitle.style?.color, expectedPrimary);

        // Section Estimation (nom du projet) en couleur Seed, entre Spécifications et Promouvoir vers Design.
        final estimationHeader = find.byKey(
          const ValueKey('spec-section-header-spec_estimation'),
        );
        final estimationText = tester.widget<Text>(
          find.descendant(
            of: estimationHeader,
            matching: find.text('Estimation — MobilityHub'),
          ),
        );
        final estimationChildren =
            (estimationText.textSpan! as TextSpan).children!;
        expect(estimationChildren, hasLength(2));
        expect((estimationChildren[0] as TextSpan).text, 'Estimation — ');
        expect((estimationChildren[1] as TextSpan).text, 'MobilityHub');
        expect(
          (estimationChildren[1] as TextSpan).style?.color,
          expectedPrimary,
        );

        // Placement des cartes : project_lexicon dans Projets / Évolutions,
        // project_audit et cost_wizard dans Estimation.
        final workspaceSep = find.byKey(
          const ValueKey('spec-section-separator-spec_workspace'),
        );
        final estimationSep = find.byKey(
          const ValueKey('spec-section-separator-spec_estimation'),
        );
        expect(workspaceSep, findsOneWidget);
        expect(estimationSep, findsOneWidget);

        final docPos = tester.getTopLeft(
          find.byKey(const ValueKey('spec-link-project_documentation')),
        );
        final lexiconPos = tester.getTopLeft(
          find.byKey(const ValueKey('spec-link-project_lexicon')),
        );
        final workspaceSepPos = tester.getTopLeft(workspaceSep);
        expect(lexiconPos.dy, lessThan(workspaceSepPos.dy));
        expect(lexiconPos.dy, docPos.dy);
        expect(lexiconPos.dx, greaterThan(docPos.dx));

        final estimationHeaderPos = tester.getTopLeft(estimationHeader);
        final auditPos = tester.getTopLeft(
          find.byKey(const ValueKey('spec-link-project_audit')),
        );
        final costPos = tester.getTopLeft(
          find.byKey(const ValueKey('spec-link-cost_wizard')),
        );
        final estimationSepPos = tester.getTopLeft(estimationSep);
        expect(auditPos.dy, greaterThan(estimationHeaderPos.dy));
        expect(auditPos.dy, lessThan(estimationSepPos.dy));
        expect(costPos.dy, auditPos.dy);
        expect(costPos.dx, greaterThan(auditPos.dx));

        // Section Promouvoir vers Design (nom du projet) en couleur Seed.
        final promoteHeader = find.byKey(
          const ValueKey('spec-section-header-spec_promote_to_design'),
        );
        expect(
          tester.getTopLeft(promoteHeader).dy,
          greaterThan(estimationSepPos.dy),
        );
        final promoteText = tester.widget<Text>(
          find.descendant(
            of: promoteHeader,
            matching: find.text('Promouvoir vers Design — MobilityHub'),
          ),
        );
        final promoteChildren = (promoteText.textSpan! as TextSpan).children!;
        expect(promoteChildren, hasLength(2));
        expect((promoteChildren[0] as TextSpan).text, 'Promouvoir vers Design — ');
        expect((promoteChildren[1] as TextSpan).text, 'MobilityHub');
        expect((promoteChildren[1] as TextSpan).style?.color, expectedPrimary);

        // Section Entreprise (sans projet) : pas de TextSpan accentué.
        final enterpriseText = tester.widget<Text>(
          find.descendant(
            of: find.byKey(const ValueKey('spec-section-header-enterprise')),
            matching: find.text('Entreprise'),
          ),
        );
        expect(enterpriseText.textSpan, isNull);

        // 2. Menu Design : sélecteur unique de domaine actif sur Backend en couleur Seed.
        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        for (final entry in const <String, String>{
          'backend_designer': 'Pour le concepteur backend',
          'frontend_designer': 'Pour le concepteur frontend',
          'bff_designer': 'Pour le concepteur BFF',
        }.entries) {
          final header = find.byKey(
            ValueKey('design-section-header-${entry.key}'),
          );
          expect(
            find.descendant(of: header, matching: find.text(entry.value)),
            findsOneWidget,
          );
        }
        final backendSelector = find.byKey(
          const ValueKey('design-section-domain-selector-backend_designer'),
        );
        expect(backendSelector, findsOneWidget);
        expect(
          find.descendant(
            of: backendSelector,
            matching: find.text('Référentiel mobilité'),
          ),
          findsOneWidget,
        );
        final material = tester.widget<Material>(
          find
              .ancestor(of: backendSelector, matching: find.byType(Material))
              .first,
        );
        expect(material.color, expectedPrimary);
        expect(
          find.byKey(
            const ValueKey('design-section-domain-selector-frontend_designer'),
          ),
          findsNothing,
        );
        expect(
          find.byKey(
            const ValueKey('design-section-domain-selector-bff_designer'),
          ),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Spec > Promouvoir vers Design : le bouton Reverse spec ouvre la page ReverseEngineeringView et revient au menu Spec',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          SuperSpecForgeApp(controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        final promoteHeader = find.byKey(
          const ValueKey('spec-section-header-spec_promote_to_design'),
        );
        final reverseSpecCard = find.byKey(
          const ValueKey('spec-link-reverse_spec'),
        );
        expect(promoteHeader, findsOneWidget);
        expect(reverseSpecCard, findsOneWidget);
        expect(
          find.descendant(
            of: reverseSpecCard,
            matching: find.text(SpecLinksView.reverseSpecLabel),
          ),
          findsOneWidget,
        );
        expect(
          tester.getTopLeft(reverseSpecCard).dy,
          greaterThan(tester.getTopLeft(promoteHeader).dy),
        );

        await tester.ensureVisible(reverseSpecCard);
        await tester.pumpAndSettle();
        await tester.tap(reverseSpecCard);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-reverse-spec-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-engineering-dialog')),
          findsNothing,
        );
        expect(
          find.descendant(
            of: find.byType(AppBar),
            matching: find.text('Spec › Reverse spec'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-engineering-mcp-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-mcp-status-banner')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-mcp-prompt-copy-btn')),
          findsOneWidget,
        );

        // Bascule vers le mode manuel (Prompt complet & import JSON)
        await tester.tap(
          find.byKey(const ValueKey('reverse-engineering-mode-manual')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('reverse-engineering-included-paths')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('reverse-engineering-copy')),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('spec-forge-appbar-back-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-spec-menu-view')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Onglet Design : l’icône d’aide ArchiMate 3.2 dans l’AppBar ouvre le tableau de correspondance et se ferme',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 950));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemorySpecProjectStore(),
          domainCatalogStore: _MemoryDomainCatalogStore(),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          SuperSpecForgeApp(controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        // Absent sur l'onglet Spec
        expect(
          find.byKey(const ValueKey('design-archimate-help-btn')),
          findsNothing,
        );

        // Basculer sur l'onglet Design
        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        final helpBtn = find.byKey(const ValueKey('design-archimate-help-btn'));
        expect(helpBtn, findsOneWidget);

        await tester.tap(helpBtn);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('design-archimate-help-dialog')),
          findsOneWidget,
        );
        expect(find.text('Domaine applicatif'), findsOneWidget);
        expect(
          find.textContaining('Grouping («Application Domain»)'),
          findsAtLeastNWidgets(1),
        );
        expect(find.text('Business Capability (L1 / L2)'), findsOneWidget);
        expect(find.text('Application Component'), findsOneWidget);
        expect(find.text('Application Function'), findsOneWidget);
        expect(
          find.textContaining('Application Interface'),
          findsAtLeastNWidgets(1),
        );
        expect(
          find.byKey(const ValueKey('design-archimate-execution-chain-card')),
          findsOneWidget,
        );
        expect(find.text('Capability (L1/L2)'), findsOneWidget);
        expect(find.text('réalisée par'), findsOneWidget);
        expect(find.text('implémenté par'), findsOneWidget);
        expect(find.text('porte'), findsOneWidget);
        expect(find.text('orchestrée par'), findsOneWidget);
        expect(find.text('Use Cases / Sagas'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('design-archimate-dual-approach-card')),
          findsOneWidget,
        );
        expect(
          find.text(
            'Pourquoi la double approche Urbanisme / DDD et ArchiMate 3.2 ?',
          ),
          findsOneWidget,
        );

        await tester.tap(
          find.byKey(const ValueKey('design-archimate-help-close-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('design-archimate-help-dialog')),
          findsNothing,
        );
      },
    );
  });
}
