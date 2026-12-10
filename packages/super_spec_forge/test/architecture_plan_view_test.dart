import 'dart:io';

import 'package:flutter/gestures.dart';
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
        expect(find.text('Budget IT'), findsWidgets);
        expect(find.text('Allocation'), findsWidgets);

        // Drill-down sur le Bounded Context Allocation
        final drillBcBtn = find.byKey(
          const ValueKey('plan-drill-plan_dom_dom_it_bc_bc_alloc'),
        );
        expect(drillBcBtn, findsOneWidget);
        await tester.tap(drillBcBtn);
        await tester.pumpAndSettle();

        // Le fil d'Ariane contient le BC focalisé et l'inspecteur affiche ses détails
        expect(
          find.byKey(
            const ValueKey('plan-breadcrumb-plan_dom_dom_it_bc_bc_alloc'),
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
      'Zoom molette par pas de 10 % centré sur le composant survolé et boutons ±10 %',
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

        // Survoler le coin haut-gauche du composant Budget API (hors de son centre)
        final appFinder = find.byKey(
          const ValueKey('plan-node-plan_dom_dom_it_bc_bc_alloc_app_svc_budget_api'),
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
        final appCenterAfter = tester.getCenter(appFinder);
        // Le centre du composant survolé reste figé (zoom centré sur lui)
        expect((appCenterAfter.dx - appCenterBefore.dx).abs(), lessThan(1.0));
        expect((appCenterAfter.dy - appCenterBefore.dy).abs(), lessThan(1.0));

        // Boutons +10 % et -10 %
        await tester.tap(find.byKey(const ValueKey('plan-zoom-in-btn')));
        await tester.pumpAndSettle();
        expect(find.text('120%'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('plan-zoom-out-btn')));
        await tester.pumpAndSettle();
        expect(find.text('110%'), findsOneWidget);
      },
    );

    testWidgets(
      'ArchitecturePlanView déclenche onOpenDesignTarget depuis l’inspecteur et bascule en mode Capability Map',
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

        // Sélectionner le Bounded Context
        await tester.tap(
          find.byKey(const ValueKey('plan-node-plan_dom_dom_it_bc_bc_alloc')),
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

        // Basculer en vue Par Capability Map
        await tester.tap(find.text('Par Capability Map'));
        await tester.pumpAndSettle();
        expect(find.text('Pilotage FinOps'), findsWidgets);
      },
    );

    testWidgets(
      'PlanNestedCanvas reste sans overflow au niveau L5 même avec texte agrandi et attributs',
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

        // 1. Basculer CapabilityMapTab sur Fonctions & Produits et créer un produit
        await tester.tap(find.textContaining('Fonctions & Produits'));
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
  });
}
