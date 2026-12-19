import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/models/architecture_plan_graph.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_contracts.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/models/usecase_orchestration_spec.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/design/context_map/c4_model_tab.dart';
import 'package:super_spec_forge/widgets/design/context_map/capability_map_tab.dart';
import 'package:super_spec_forge/widgets/design/plan/architecture_plan_view.dart';
import 'package:super_spec_forge/widgets/design_links_view.dart';

class _MemProjectStore extends SpecProjectStore {
  _MemProjectStore() : super(Directory('mem_plan_proj'));

  final Map<String, SpecForgeProject> _projects = {};
  String? _last;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    _projects[project.id] = project;
    _last = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async =>
      _projects.remove(projectId);

  @override
  Future<List<SpecProjectSummary>> listProjects() async => const [];

  @override
  Future<String?> getLastActiveProjectId() async => _last;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async =>
      _last = projectId;
}

class _MemDomainStore extends DomainCatalogStore {
  _MemDomainStore(this._catalog) : super(Directory('mem_plan_dom'));

  DomainCatalog _catalog;

  @override
  Future<DomainCatalog> load() async => _catalog;

  @override
  Future<void> save(DomainCatalog catalog) async {
    catalog.validate();
    _catalog = catalog;
  }
}

DomainCatalog _samplePlanCatalog() {
  final contracts = DomainContracts.parse('models:\n  Budget: model\n');
  final budgetEntry = contracts.groups.first.children.first;
  final enrichedContracts = contracts
      .patch(contracts.source, <String, ContractDetails>{
        budgetEntry.id: ContractDetails(
          title: 'Budget IT',
          serviceId: 'svc_budget_api',
        ),
      })
      .withModel(
        budgetEntry.id,
        object: BusinessObjectSpec(
          id: budgetEntry.id,
          name: 'Budget IT',
          technicalName: 'Budget',
          aggregateRoot: true,
        ),
      );

  return DomainCatalog(
    domains: [
      FunctionalDomain(
        id: 'dom_it',
        domainCode: 'it-budget',
        name: 'Budget IT',
        contracts: enrichedContracts,
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: [
            ApplicationUseCaseSpec(
              id: 'uc_alloc',
              code: 'UC-01',
              name: 'AllocateBudget',
              title: 'Allouer un budget',
              boundedContext: 'Allocation',
              targetAggregate: 'Budget',
            ),
          ],
        ),
      ),
    ],
    microservices: const [
      Microservice(
        id: 'svc_budget_api',
        domainId: 'dom_it',
        serviceCode: 'budget-api',
        name: 'Budget API',
        kind: DomainSystemKind.microservice,
      ),
    ],
    enterpriseCapabilities: [
      EnterpriseCapability(
        id: 'cap_finops',
        code: 'finops',
        name: 'Pilotage FinOps',
        strategicType: CapabilityStrategicType.core,
        linkedDomainIds: ['dom_it'],
        linkedBoundedContextIds: ['bc_alloc'],
      ),
    ],
    boundedContexts: [
      BoundedContext(
        id: 'bc_alloc',
        domainId: 'dom_it',
        code: 'allocation',
        name: 'Allocation',
        ownerTeam: 'Squad FinOps',
        strategicType: CapabilityStrategicType.core,
        systemIds: ['svc_budget_api'],
        capabilityIds: ['cap_finops'],
        exposedApis: const [
          ExposedApiSpec(
            id: 'api_alloc',
            name: 'POST /allocations',
            ownerServiceId: 'svc_budget_api',
          ),
        ],
      ),
    ],
  );
}

void main() {
  group('Menu Plan & ArchitecturePlanView', () {
    test('DesignLinksView déclare la carte Plan dans la section urbaniste & architecte', () {
      final urbanSection = DesignLinksView.defaultSections.firstWhere(
        (s) => s.id == 'urban_planner_architect',
      );
      expect(
        urbanSection.items.map((i) => i.id).toList(),
        containsAllInOrder(<String>['context_map', 'architecture_plan']),
      );
      final planItem = urbanSection.items.firstWhere(
        (i) => i.id == 'architecture_plan',
      );
      expect(planItem.label, 'Plan');
      expect(planItem.isComingSoon, isFalse);
    });

    testWidgets(
      'SpecForgeShell > Design > Plan ouvre ArchitecturePlanView et supporte drill-down + inspecteur',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());

        await tester.pumpWidget(
          SuperSpecForgeApp(controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();

        final planCard = find.byKey(
          const ValueKey('design-link-architecture_plan'),
        );
        expect(planCard, findsOneWidget);
        await tester.tap(planCard);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('architecture-plan-view')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-nested-canvas')),
          findsOneWidget,
        );
        final groupingToggle = tester.widget<SegmentedButton<PlanGroupingMode>>(
          find.byKey(const ValueKey('plan-grouping-toggle')),
        );
        expect(
          groupingToggle.segments.map((s) => s.value).toList(),
          <PlanGroupingMode>[
            PlanGroupingMode.byCapability,
            PlanGroupingMode.byProduct,
            PlanGroupingMode.byDomain,
          ],
        );
        expect(
          groupingToggle.selected,
          <PlanGroupingMode>{PlanGroupingMode.byCapability},
        );
        final depthDropdown = tester.widget<DropdownButton<PlanZoomDepth>>(
          find.byKey(const ValueKey('plan-depth-dropdown')),
        );
        expect(depthDropdown.value, PlanZoomDepth.l1DomainsCapabilities);
        expect(find.text('Pilotage FinOps'), findsWidgets);
        expect(find.text('Allocation'), findsNothing);

        // Passer au niveau L3 pour afficher et explorer les Bounded Contexts
        await tester.tap(find.byKey(const ValueKey('plan-depth-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(PlanZoomDepth.l3Applications.label).last);
        await tester.pumpAndSettle();

        expect(find.text('Allocation'), findsWidgets);

        // Drill-down sur le Bounded Context Allocation
        final drillBcBtn = find.byKey(
          const ValueKey(
            'plan-drill-plan_capmap_cap_cap_finops_bc_bc_alloc',
          ),
        );
        expect(drillBcBtn, findsOneWidget);
        await tester.tap(drillBcBtn);
        await tester.pumpAndSettle();

        // Le fil d'Ariane contient le BC focalisé et l'inspecteur affiche ses détails
        expect(
          find.byKey(
            const ValueKey(
              'plan-breadcrumb-plan_capmap_cap_cap_finops_bc_bc_alloc',
            ),
          ),
          findsOneWidget,
        );
        expect(find.text('Budget API'), findsWidgets);
        expect(find.text('POST /allocations'), findsWidgets);
        expect(find.textContaining('Squad FinOps'), findsWidgets);

        final interactiveViewer = tester.widget<InteractiveViewer>(
          find.byType(InteractiveViewer),
        );
        expect(interactiveViewer.scaleEnabled, isFalse);
      },
    );

    testWidgets(
      'Molette seule fait le zoom visuel ±10 % (avec détail progressif) et Ctrl + molette fait le zoom sémantique sans changer la taille des textes',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitecturePlanView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('100%'), findsOneWidget);
        expect(find.text('POST /allocations'), findsNothing);

        // Passer au palier L3 pour afficher la boîte applicative
        await tester.tap(find.byKey(const ValueKey('plan-depth-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(PlanZoomDepth.l3Applications.label).last);
        await tester.pumpAndSettle();

        // 1. Molette SANS Ctrl : zoom visuel +10 % centré sur la boîte survolée
        final appFinder = find.byKey(
          const ValueKey(
            'plan-node-plan_capmap_cap_cap_finops_bc_bc_alloc_app_svc_budget_api',
          ),
        );
        expect(appFinder, findsOneWidget);
        final appTopLeft = tester.getTopLeft(appFinder);
        final appCenterBefore = tester.getCenter(appFinder);
        final hoverPos = appTopLeft + const Offset(12, 12);

        final pointer = TestPointer(1, PointerDeviceKind.mouse);
        await tester.sendEventToBinding(pointer.hover(hoverPos));
        await tester.pump();
        await tester.sendEventToBinding(
          pointer.scroll(const Offset(0, -120)),
        );
        await tester.pumpAndSettle();

        expect(find.text('110%'), findsOneWidget);
        final appCenterAfterVisual = tester.getCenter(appFinder);
        expect(
          (appCenterAfterVisual.dx - appCenterBefore.dx).abs(),
          lessThan(1.0),
        );
        expect(
          (appCenterAfterVisual.dy - appCenterBefore.dy).abs(),
          lessThan(1.0),
        );

        // Boutons +10 % et -10 %, puis zoom visuel >= 160 % révélant plus de détail
        await tester.tap(find.byKey(const ValueKey('plan-zoom-in-btn')));
        await tester.pumpAndSettle();
        expect(find.text('120%'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('plan-zoom-out-btn')));
        await tester.pumpAndSettle();
        expect(find.text('110%'), findsOneWidget);

        for (var i = 0; i < 5; i++) {
          await tester.tap(find.byKey(const ValueKey('plan-zoom-in-btn')));
          await tester.pumpAndSettle();
        }
        expect(find.text('160%'), findsOneWidget);
        expect(find.text('POST /allocations'), findsOneWidget);

        // Réinitialisation à 100 %
        await tester.tap(find.byKey(const ValueKey('plan-zoom-reset-btn')));
        await tester.pumpAndSettle();
        expect(find.text('100%'), findsOneWidget);
        expect(find.text('POST /allocations'), findsNothing);

        // Dézoom sous 100 % par bouton (-10 %) puis par molette vers le bas (-10 %)
        await tester.tap(find.byKey(const ValueKey('plan-zoom-out-btn')));
        await tester.pumpAndSettle();
        expect(find.text('90%'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('plan-zoom-out-btn')));
        await tester.pumpAndSettle();
        expect(find.text('80%'), findsOneWidget);

        final zoomOutHoverPos =
            tester.getTopLeft(appFinder) + const Offset(12, 12);
        await tester.sendEventToBinding(pointer.hover(zoomOutHoverPos));
        await tester.pump();
        await tester.sendEventToBinding(pointer.scroll(const Offset(0, 120)));
        await tester.pumpAndSettle();
        expect(find.text('70%'), findsOneWidget);

        // Retour à 100 % avant le test de zoom sémantique
        await tester.tap(find.byKey(const ValueKey('plan-zoom-reset-btn')));
        await tester.pumpAndSettle();
        expect(find.text('100%'), findsOneWidget);

        // 2. Molette AVEC Ctrl : zoom sémantique L3 → L4 sans changer le zoom visuel (100 %)
        final appCenterBeforeSemantic = tester.getCenter(appFinder);
        final semanticHoverPos = tester.getTopLeft(appFinder) + const Offset(12, 12);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        addTearDown(() async {
          if (HardwareKeyboard.instance.isControlPressed) {
            await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          }
        });
        await tester.sendEventToBinding(pointer.hover(semanticHoverPos));
        await tester.pump();
        await tester.sendEventToBinding(
          pointer.scroll(const Offset(0, -120)),
        );
        await tester.pumpAndSettle();
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();

        expect(find.text('100%'), findsOneWidget);
        expect(find.text('POST /allocations'), findsOneWidget);
        final interactiveViewer = tester.widget<InteractiveViewer>(
          find.byType(InteractiveViewer),
        );
        expect(
          interactiveViewer.transformationController!.value
              .getMaxScaleOnAxis(),
          closeTo(1.0, 0.0001),
        );
        final appCenterAfterSemantic = tester.getCenter(appFinder);
        expect(
          (appCenterAfterSemantic.dx - appCenterBeforeSemantic.dx).abs(),
          lessThan(1.0),
        );
        expect(
          (appCenterAfterSemantic.dy - appCenterBeforeSemantic.dy).abs(),
          lessThan(1.0),
        );
      },
    );

    testWidgets(
      'ArchitecturePlanView déclenche onOpenDesignTarget depuis l’inspecteur et bascule en mode Par Domaine',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());

        PlanDesignTarget? openedTarget;
        String? openedDomainId;

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitecturePlanView(
                controller: controller,
                onOpenDesignTarget: (target, domainId) {
                  openedTarget = target;
                  openedDomainId = domainId;
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Pilotage FinOps'), findsWidgets);

        // Passer au niveau L3 pour afficher les Bounded Contexts
        await tester.tap(find.byKey(const ValueKey('plan-depth-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(PlanZoomDepth.l3Applications.label).last);
        await tester.pumpAndSettle();

        // Sélectionner le Bounded Context
        await tester.tap(
          find.byKey(
            const ValueKey(
              'plan-node-plan_capmap_cap_cap_finops_bc_bc_alloc',
            ),
          ),
        );
        await tester.pumpAndSettle();

        final openEditorBtn = find.byKey(
          const ValueKey('plan-inspector-open-editor-btn'),
        );
        expect(openEditorBtn, findsOneWidget);
        await tester.tap(openEditorBtn);
        await tester.pumpAndSettle();

        expect(openedTarget, PlanDesignTarget.contextMap);
        expect(openedDomainId, 'dom_it');

        // Basculer en vue Par Domaine
        await tester.tap(find.text('Par Domaine'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-node-plan_dom_dom_it_bc_bc_alloc')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'PlanNestedCanvas reste sans overflow aux niveaux L5 et L6 même avec texte agrandi et attributs',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());

        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(1.25)),
              child: Scaffold(
                body: ArchitecturePlanView(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('plan-depth-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(PlanZoomDepth.l5ComponentsAggregates.label).last);
        await tester.pumpAndSettle();

        expect(find.text('Budget IT'), findsWidgets);
        expect(tester.takeException(), isNull);

        await tester.tap(
          find.byKey(const ValueKey('plan-depth-dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text(PlanZoomDepth.l6DetailedSpecs.label).last);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'CapabilityMapTab gère Fonctions & Produits et Value Streams & Processus, et C4ModelTab gère L3 Component',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        var catalog = _samplePlanCatalog().copyWith(
          c4Architecture: C4ArchitectureSpec(
            containers: const [
              C4ContainerNode(
                id: 'c4_budget_api',
                name: 'Budget API',
                kind: C4ContainerKind.apiService,
                boundedContextId: 'bc_alloc',
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: StatefulBuilder(
                builder: (context, setState) => Column(
                  children: [
                    Expanded(
                      child: CapabilityMapTab(
                        catalog: catalog,
                        onCatalogChanged: (next) async =>
                            setState(() => catalog = next),
                      ),
                    ),
                    Expanded(
                      child: C4ModelTab(
                        catalog: catalog,
                        onCatalogChanged: (next) async =>
                            setState(() => catalog = next),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Basculer CapabilityMapTab sur Business Functions & Produits et créer un produit
        await tester.tap(find.textContaining('Business Functions & Produits'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('add-product-btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('prod-name-field')),
          'FinOps Suite',
        );
        await tester.tap(find.byKey(const ValueKey('prod-save-btn')));
        await tester.pumpAndSettle();
        expect(catalog.products, hasLength(1));
        expect(find.text('FinOps Suite'), findsOneWidget);

        // 2. Basculer CapabilityMapTab sur Value Streams & Processus et créer un Value Stream
        await tester.tap(find.textContaining('Value Streams & Processus'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('add-value-stream-btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('vs-name-field')),
          'Plan-to-Budget',
        );
        await tester.tap(find.byKey(const ValueKey('vs-save-btn')));
        await tester.pumpAndSettle();
        expect(catalog.valueStreams, hasLength(1));
        expect(find.text('Plan-to-Budget'), findsOneWidget);

        // 3. Basculer C4ModelTab sur L3 · Component Diagram et créer un composant L3
        await tester.tap(find.text('L3 · Component Diagram'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('c4-add-component-btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('c4-component-name-field')),
          'AllocationService',
        );
        await tester.tap(find.byKey(const ValueKey('c4-component-save-btn')));
        await tester.pumpAndSettle();
        expect(catalog.c4Architecture.components, hasLength(1));
        expect(find.text('AllocationService'), findsOneWidget);
      },
    );

    testWidgets(
      'C4ModelTab ouvre le dialogue de flux C4 sans débordement avec des libellés longs',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1280, 860));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final catalog = _samplePlanCatalog().copyWith(
          c4Architecture: C4ArchitectureSpec(
            containers: const [
              C4ContainerNode(
                id: 'c4_long_1',
                name:
                    'Service Orchestrateur de Facturation Internationale et Conformité Réglementaire Multi-Entités',
                kind: C4ContainerKind.apiService,
                boundedContextId: 'bc_alloc',
              ),
              C4ContainerNode(
                id: 'c4_long_2',
                name:
                    'Base de Données Analytique Consolidée pour le Pilotage Financier et la Gouvernance Budgétaire',
                kind: C4ContainerKind.database,
                boundedContextId: 'bc_alloc',
              ),
            ],
          ),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: C4ModelTab(
                catalog: catalog,
                onCatalogChanged: (_) async {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Flux C4'));
        await tester.pumpAndSettle();

        expect(find.text('Nouveau flux C4'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanFilterBar s’affiche au-dessus du fil d’Ariane et gère filtres principaux, Plus de filtres, chips actifs et réinitialisation',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitecturePlanView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final filterBarFinder = find.byKey(const ValueKey('plan-filter-bar'));
        final breadcrumbFinder = find.byKey(
          const ValueKey('plan-breadcrumb-bar'),
        );
        expect(filterBarFinder, findsOneWidget);
        expect(breadcrumbFinder, findsOneWidget);

        // La barre de filtres est placée strictement AU-DESSUS du fil d'Ariane
        final filterBarBottom = tester.getBottomLeft(filterBarFinder).dy;
        final breadcrumbTop = tester.getTopLeft(breadcrumbFinder).dy;
        expect(filterBarBottom, lessThanOrEqualTo(breadcrumbTop));

        // Filtres principaux visibles (recherche, Domaine, Bounded Context, Classification DDD, Équipe, Plus de filtres)
        expect(find.byKey(const ValueKey('plan-search-field')), findsOneWidget);
        expect(find.text('Domaine'), findsOneWidget);
        expect(find.text('Bounded Context'), findsOneWidget);
        expect(find.text('Classification DDD'), findsOneWidget);
        expect(find.text('Équipe'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('plan-more-filters-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-advanced-filters-row')),
          findsNothing,
        );

        // Déplier « Plus de filtres »
        await tester.tap(find.byKey(const ValueKey('plan-more-filters-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-advanced-filters-row')),
          findsOneWidget,
        );
        expect(find.text('Maturité'), findsOneWidget);
        expect(find.text('Pattern DDD'), findsOneWidget);
        expect(find.text('Mode d’échange'), findsOneWidget);
        expect(find.text('Criticité'), findsOneWidget);
        expect(find.text('Type d’applicatif'), findsOneWidget);
        expect(find.text('Type C4'), findsOneWidget);
        expect(find.text('Type d’élément'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('plan-unlinked-filter')),
          findsOneWidget,
        );

        // Activer le filtre « Non rattachés », replier la 2e ligne et vérifier le chip actif
        await tester.tap(find.byKey(const ValueKey('plan-unlinked-filter')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-reset-filters-btn')),
          findsOneWidget,
        );
        expect(find.text('Plus de filtres (1)'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('plan-more-filters-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-active-advanced-chips')),
          findsOneWidget,
        );

        // Réinitialiser tous les filtres
        await tester.tap(find.byKey(const ValueKey('plan-reset-filters-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-reset-filters-btn')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('plan-active-advanced-chips')),
          findsNothing,
        );
        expect(find.text('Pilotage FinOps'), findsWidgets);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanFilterBar coche tout quand "Tous" est actif, expose Tout cocher / Tout décocher et gère les choix multiples',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitecturePlanView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        bool? checkboxValueFor(String key) {
          final item = find.byKey(ValueKey(key));
          final checkbox = tester.widget<Checkbox>(
            find.descendant(of: item, matching: find.byType(Checkbox)),
          );
          return checkbox.value;
        }

        // 1. Ouvrir Classification DDD (« Toutes ») : toutes les cases doivent être cochées
        await tester.tap(find.byKey(const ValueKey('plan-strategic-filter')));
        await tester.pumpAndSettle();

        expect(checkboxValueFor('plan-strategic-filter-all'), isTrue);
        expect(checkboxValueFor('plan-strategic-option-core'), isTrue);
        expect(checkboxValueFor('plan-strategic-option-supporting'), isTrue);
        expect(checkboxValueFor('plan-strategic-option-generic'), isTrue);

        // 2. Raccourci « Tout décocher » : toutes les cases passent à false et le menu reste ouvert
        await tester.tap(
          find.byKey(const ValueKey('plan-strategic-uncheck-all')),
        );
        await tester.pumpAndSettle();

        expect(checkboxValueFor('plan-strategic-filter-all'), isFalse);
        expect(checkboxValueFor('plan-strategic-option-core'), isFalse);
        expect(checkboxValueFor('plan-strategic-option-supporting'), isFalse);
        expect(checkboxValueFor('plan-strategic-option-generic'), isFalse);

        // Cocher 2 options sans rouvrir le menu
        await tester.tap(
          find.byKey(const ValueKey('plan-strategic-option-core')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-strategic-option-supporting')),
        );
        await tester.pumpAndSettle();

        expect(checkboxValueFor('plan-strategic-filter-all'), isNull);
        expect(checkboxValueFor('plan-strategic-option-core'), isTrue);
        expect(checkboxValueFor('plan-strategic-option-supporting'), isTrue);
        expect(checkboxValueFor('plan-strategic-option-generic'), isFalse);
        expect(
          find.byKey(const ValueKey('plan-strategic-count-badge')),
          findsOneWidget,
        );
        expect(find.text('Core, Supporting'), findsOneWidget);
        expect(find.text('Réinitialiser (2)'), findsOneWidget);

        // 3. Raccourci « Tout cocher » : recoche tout, réinitialise le filtre et garde le menu ouvert
        await tester.tap(
          find.byKey(const ValueKey('plan-strategic-check-all')),
        );
        await tester.pumpAndSettle();

        expect(checkboxValueFor('plan-strategic-filter-all'), isTrue);
        expect(checkboxValueFor('plan-strategic-option-generic'), isTrue);
        expect(
          find.byKey(const ValueKey('plan-reset-filters-btn')),
          findsNothing,
        );

        // Décocher une option directement depuis « Toutes » ne garde que les autres
        await tester.tap(
          find.byKey(const ValueKey('plan-strategic-option-generic')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Core, Supporting'), findsOneWidget);
        expect(find.text('Réinitialiser (2)'), findsOneWidget);

        // Fermer et réinitialiser via l'en-tête « Toutes »
        await tester.tap(
          find.byKey(const ValueKey('plan-strategic-filter-all')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-reset-filters-btn')),
          findsNothing,
        );

        // 4. Déplier Plus de filtres : vérifier Type d'élément (« Tous les éléments » => tout coché)
        await tester.tap(find.byKey(const ValueKey('plan-more-filters-btn')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('plan-node-kind-filter')));
        await tester.pumpAndSettle();
        expect(checkboxValueFor('plan-node-kind-filter-all'), isTrue);
        expect(checkboxValueFor('plan-node-kind-option-domain'), isTrue);
        expect(checkboxValueFor('plan-node-kind-option-capability'), isTrue);
        expect(
          find.byKey(const ValueKey('plan-node-kind-check-all')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-node-kind-uncheck-all')),
          findsOneWidget,
        );
        // Fermer Type d'élément via l'en-tête
        await tester.tap(
          find.byKey(const ValueKey('plan-node-kind-filter-all')),
        );
        await tester.pumpAndSettle();

        // 5. Maturité : Tout décocher, cocher 2 maturités, replier et supprimer un seul chip
        await tester.tap(find.byKey(const ValueKey('plan-maturity-filter')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-maturity-uncheck-all')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-maturity-option-target')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-maturity-option-existing')),
        );
        await tester.pumpAndSettle();

        // Fermer le menu en recliquant le bouton trigger
        await tester.tap(find.byKey(const ValueKey('plan-maturity-filter')));
        await tester.pumpAndSettle();

        expect(find.text('Plus de filtres (2)'), findsOneWidget);

        // Replier la ligne avancée : 2 chips distincts s'affichent
        await tester.tap(find.byKey(const ValueKey('plan-more-filters-btn')));
        await tester.pumpAndSettle();
        expect(
          find.text('Maturité : ${CapabilityMaturity.target.label}'),
          findsOneWidget,
        );
        expect(
          find.text('Maturité : ${CapabilityMaturity.existing.label}'),
          findsOneWidget,
        );

        // Supprimer uniquement le chip Cible -> il reste Existante (1)
        final targetChip = find.widgetWithText(
          InputChip,
          'Maturité : ${CapabilityMaturity.target.label}',
        );
        await tester.tap(
          find.descendant(of: targetChip, matching: find.byIcon(Icons.clear)),
        );
        await tester.pumpAndSettle();

        expect(find.text('Plus de filtres (1)'), findsOneWidget);
        expect(
          find.text('Maturité : ${CapabilityMaturity.target.label}'),
          findsNothing,
        );
        expect(
          find.text('Maturité : ${CapabilityMaturity.existing.label}'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    test(
      'PlanViewProfile sérialise ses filtres et persiste via DomainCatalogStore',
      () async {
        final tmpDir = await Directory.systemTemp.createTemp(
          'spec_forge_plan_profiles_',
        );
        addTearDown(() async {
          if (await tmpDir.exists()) {
            await tmpDir.delete(recursive: true);
          }
        });

        final profile = PlanViewProfile(
          id: 'prof_core_l2',
          name: 'Vue Core L2',
          description: 'Suivi trimestriel des domaines Core',
          groupingMode: PlanGroupingMode.byDomain,
          zoomDepth: PlanZoomDepth.l2BoundedContexts,
          filters: const ArchitecturePlanFilter(
            searchQuery: 'budget',
            domainIds: {'dom_it'},
            boundedContextIds: {'bc_alloc'},
            strategicTypes: {CapabilityStrategicType.core},
            ownerTeams: {'Squad FinOps'},
            maturities: {CapabilityMaturity.existing},
            nodeKinds: {PlanNodeKind.boundedContext},
            unlinkedOnly: true,
          ),
          activeFlowId: 'flow_alloc',
          focusNodeId: 'plan_dom_dom_it',
          showEdges: false,
          hideEmptyContainers: true,
          inspectorVisible: false,
          zoomScale: 1.25,
          isDefault: true,
          updatedAt: DateTime.utc(2026, 12, 17, 18, 0),
        );

        final roundTripped = PlanViewProfile.fromJson(profile.toJson());
        expect(roundTripped, profile);

        final store = DomainCatalogStore(tmpDir);
        final catalog = _samplePlanCatalog().copyWith(
          planViewProfiles: [profile],
        );
        await store.save(catalog);

        final loaded = await store.load();
        expect(loaded.planViewProfiles, [profile]);
        final profilesFile = File(
          '${tmpDir.path}${Platform.pathSeparator}domains'
          '${Platform.pathSeparator}architecture'
          '${Platform.pathSeparator}plan_view_profiles.json',
        );
        expect(profilesFile.existsSync(), isTrue);
      },
    );

    testWidgets(
      'PlanViewProfilesControl sauvegarde, recharge, met à jour, charge par défaut et supprime les profils de vue',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1600, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitecturePlanView(controller: controller),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Le bouton Profils est positionné entre Masquer vides et le zoom (-)
        final hideEmptyRect = tester.getRect(
          find.byKey(const ValueKey('plan-hide-empty-toggle')),
        );
        final profilesBtnFinder = find.byKey(
          const ValueKey('plan-view-profiles-btn'),
        );
        final zoomOutRect = tester.getRect(
          find.byKey(const ValueKey('plan-zoom-out-btn')),
        );
        expect(profilesBtnFinder, findsOneWidget);
        final profilesRect = tester.getRect(profilesBtnFinder);
        expect(profilesRect.left, greaterThanOrEqualTo(hideEmptyRect.right));
        expect(profilesRect.right, lessThanOrEqualTo(zoomOutRect.left));

        // Configurer une vue personnalisée : Par Domaine, L3, Masquer vides, sans Flux, zoom 110%
        await tester.tap(find.text('Par Domaine'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-depth-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(PlanZoomDepth.l3Applications.label).last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-edges-toggle')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-hide-empty-toggle')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-zoom-in-btn')));
        await tester.pumpAndSettle();
        expect(find.text('110%'), findsOneWidget);

        // Ouvrir le popover Profils et enregistrer la vue (profil par défaut coché par défaut car liste vide)
        await tester.tap(profilesBtnFinder);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-profile-save-new-btn')),
        );
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('plan-profile-name-field')),
          'Vue Domaine L3',
        );
        await tester.enterText(
          find.byKey(const ValueKey('plan-profile-description-field')),
          'Revue architecture domaine',
        );
        await tester.tap(
          find.byKey(const ValueKey('plan-profile-dialog-save-btn')),
        );
        await tester.pumpAndSettle();

        expect(controller.domainCatalog.planViewProfiles, hasLength(1));
        final saved = controller.domainCatalog.planViewProfiles.first;
        expect(saved.name, 'Vue Domaine L3');
        expect(saved.groupingMode, PlanGroupingMode.byDomain);
        expect(saved.zoomDepth, PlanZoomDepth.l3Applications);
        expect(saved.showEdges, isFalse);
        expect(saved.hideEmptyContainers, isTrue);
        expect(saved.zoomScale, closeTo(1.10, 0.01));
        expect(saved.isDefault, isTrue);
        expect(find.text('Vue Domaine L3'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('plan-profile-dirty-dot')),
          findsNothing,
        );

        // Modifier un réglage -> l'indicateur modifié apparaît et on peut mettre à jour
        await tester.tap(find.byKey(const ValueKey('plan-zoom-in-btn')));
        await tester.pumpAndSettle();
        expect(find.text('120%'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('plan-profile-dirty-dot')),
          findsOneWidget,
        );

        await tester.tap(profilesBtnFinder);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-profile-update-active-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          controller.domainCatalog.planViewProfiles.first.zoomScale,
          closeTo(1.20, 0.01),
        );
        expect(
          find.byKey(const ValueKey('plan-profile-dirty-dot')),
          findsNothing,
        );

        // Réinitialiser la vue -> retour L1, Par Capability Map, 100%, Flux actif
        await tester.tap(profilesBtnFinder);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-profile-reset-view-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('100%'), findsOneWidget);
        expect(
          tester
              .widget<DropdownButton<PlanZoomDepth>>(
                find.byKey(const ValueKey('plan-depth-dropdown')),
              )
              .value,
          PlanZoomDepth.l1DomainsCapabilities,
        );

        // Recharger le profil depuis le popover -> tous les réglages sont restaurés
        await tester.tap(profilesBtnFinder);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey('plan-profile-item-${saved.id}')),
        );
        await tester.pumpAndSettle();
        expect(find.text('120%'), findsOneWidget);
        expect(
          tester
              .widget<DropdownButton<PlanZoomDepth>>(
                find.byKey(const ValueKey('plan-depth-dropdown')),
              )
              .value,
          PlanZoomDepth.l3Applications,
        );

        // Rouvrir une nouvelle instance d'ArchitecturePlanView -> charge le profil par défaut automatiquement
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitecturePlanView(
                key: const ValueKey('reopened-plan-view'),
                controller: controller,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Vue Domaine L3'), findsOneWidget);
        expect(find.text('120%'), findsOneWidget);
        expect(
          tester
              .widget<DropdownButton<PlanZoomDepth>>(
                find.byKey(const ValueKey('plan-depth-dropdown')),
              )
              .value,
          PlanZoomDepth.l3Applications,
        );

        // Supprimer le profil via confirmation
        await tester.tap(profilesBtnFinder);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(ValueKey('plan-profile-delete-${saved.id}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-profile-confirm-delete-btn')),
        );
        await tester.pumpAndSettle();

        expect(controller.domainCatalog.planViewProfiles, isEmpty);
        expect(find.text('Profils'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
