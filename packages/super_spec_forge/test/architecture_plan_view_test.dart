import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/ai/spec_ai_service.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/models/architecture_plan_graph.dart';
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/c4_architecture_spec.dart';
import 'package:super_spec_forge/models/context_map_spec.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/domain_contracts.dart';
import 'package:super_spec_forge/models/spec_forge_prism.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_forge_stage.dart';
import 'package:super_spec_forge/models/system_capability.dart';
import 'package:super_spec_forge/models/usecase_orchestration_spec.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/spec_forge_controller.dart';
import 'package:super_spec_forge/services/spec_forge_prism_controller.dart';
import 'package:super_spec_forge/services/spec_project_store.dart';
import 'package:super_spec_forge/widgets/design/context_map/c4_model_tab.dart';
import 'package:super_spec_forge/widgets/design/context_map/capability_map_tab.dart';
import 'package:super_spec_forge/widgets/design/plan/architecture_plan_view.dart';
import 'package:super_spec_forge/widgets/design/plan/plan_history_controller.dart';
import 'package:super_spec_forge/widgets/design/plan/plan_nested_canvas.dart';
import 'package:super_spec_forge/widgets/design_links_view.dart';
import 'package:super_spec_forge/widgets/spec_forge_prism_scope.dart';
import 'package:super_spec_forge/widgets/spec_forge_tooltip.dart';

import 'menu_navigation.dart';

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
      expect(planItem.label, 'Plan interactif du SI');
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

        openMenuSection(tester, SpecForgeNavSection.architecture);
        await tester.pumpAndSettle();

        final planCard = find.byKey(
          const ValueKey('nav-link-architecture_plan'),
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
            PlanGroupingMode.byApplication,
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
      'Molette seule fait le zoom visuel ±10 % (sans ajouter de boîtes) et Ctrl + molette fait le zoom sémantique sans changer la taille des textes',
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

        // Boutons +10 % et -10 %, puis zoom visuel jusqu'au maximum : le palier
        // L3 reste respecté, aucune API n'apparaît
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
        expect(find.text('POST /allocations'), findsNothing);
        for (var i = 0; i < 6; i++) {
          await tester.tap(find.byKey(const ValueKey('plan-zoom-in-btn')));
          await tester.pumpAndSettle();
        }
        expect(find.text('220%'), findsOneWidget);
        expect(find.text('POST /allocations'), findsNothing);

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

        // Sélectionner le Bounded Context par son en-tête : en L3, son centre
        // est occupé par ses applications
        await tester.tapAt(
          tester.getTopLeft(
                find.byKey(
                  const ValueKey(
                    'plan-node-plan_capmap_cap_cap_finops_bc_bc_alloc',
                  ),
                ),
              ) +
              const Offset(60, 20),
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
      'Annuler / Rétablir de la barre supérieure agit sur le plan, pas sur les données',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());
        final catalog = controller.domainCatalog;
        await tester.pumpWidget(
          SuperSpecForgeApp(controller: controller, restoreLastProject: false),
        );
        await tester.pumpAndSettle();
        openMenuSection(tester, SpecForgeNavSection.design);
        await tester.pumpAndSettle();
        openMenuPage(tester, 'architecture_plan');
        await tester.pumpAndSettle();

        Finder byKey(String key) => find.byKey(ValueKey(key));
        bool isEnabled(String key) =>
            tester.widget<IconButton>(byKey(key)).onPressed != null;
        Future<void> tap(String key) async {
          await tester.tap(byKey(key));
          await tester.pumpAndSettle();
        }

        const undo = 'spec-appbar-undo-btn';
        const redo = 'spec-appbar-redo-btn';
        // Le catalogue a bien une modification annulable : elle est ignorée ici
        expect(controller.canUndoDomainCatalog, isTrue);
        expect(isEnabled(undo), isFalse);

        PlanNestedCanvas canvas() =>
            tester.widget<PlanNestedCanvas>(find.byType(PlanNestedCanvas));
        Map<String, PlanLayoutOffset> moved() =>
            canvas().layoutPlan?.manualOffsets ?? const {};

        // Masquer les liens
        await tap('plan-display-menu-btn');
        await tap('plan-edges-toggle');
        await tap('plan-display-menu-btn');
        expect(canvas().showEdges, isFalse);

        // Déplacer une boîte en plusieurs mouvements : une seule étape
        await tap('plan-move-boxes-toggle');
        final gesture = await tester.startGesture(
          tester.getCenter(byKey('plan-node-plan_capmap_cap_cap_finops')),
        );
        for (var i = 0; i < 4; i++) {
          await gesture.moveBy(const Offset(12, 6));
          await tester.pump();
        }
        await gesture.up();
        await tester.pumpAndSettle();
        expect(moved(), isNotEmpty);

        await tap(undo);
        expect(moved(), isEmpty);
        expect(canvas().showEdges, isFalse);
        await tap(undo);
        expect(canvas().showEdges, isTrue);
        expect(isEnabled(undo), isFalse);

        await tap(redo);
        await tap(redo);
        expect(canvas().showEdges, isFalse);
        expect(moved(), isNotEmpty);
        expect(isEnabled(redo), isFalse);

        // Zoomer dans une boîte est aussi une étape
        canvas().onDrillDownNode(
          canvas().graph.nodeById('plan_capmap_cap_cap_finops')!,
        );
        await tester.pumpAndSettle();
        expect(canvas().focusNode.id, 'plan_capmap_cap_cap_finops');
        await tap(undo);
        expect(canvas().focusNode.depth, 0);

        expect(identical(controller.domainCatalog, catalog), isTrue);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'La vue rapide Capabilities & applications montre les applications dans leur capability',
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
            home: Scaffold(body: ArchitecturePlanView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('plan-view-profiles-btn')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-lens-capability_apps')),
        );
        await tester.pumpAndSettle();

        // Regroupement sans bouton : aucun n'est actif, tous restent cliquables
        Set<PlanGroupingMode> selected() => tester
            .widget<SegmentedButton<PlanGroupingMode>>(
              find.byKey(const ValueKey('plan-grouping-toggle')),
            )
            .selected;
        expect(selected(), isEmpty);

        final depth = tester.widget<DropdownButton<PlanZoomDepth>>(
          find.byKey(const ValueKey('plan-depth-dropdown')),
        );
        expect(depth.value, PlanZoomDepth.l3Applications);
        expect(
          find.byWidgetPredicate((w) {
            final key = w.key;
            return key is ValueKey<String> &&
                key.value.startsWith('plan-node-plan_capapps_cap_finops_app_');
          }),
          findsWidgets,
        );

        // Le bouton actif, recliqué, reste actif
        for (var i = 0; i < 2; i++) {
          await tester.tap(find.text(PlanGroupingMode.byCapability.label));
          await tester.pumpAndSettle();
          expect(selected(), {PlanGroupingMode.byCapability});
        }
        expect(tester.takeException(), isNull);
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

        final expertPrism = SpecForgePrismController(
          initialPrism: const SpecForgePrism(infoLevel: SpecForgeInfoLevel.expert),
          persist: false,
        );
        addTearDown(expertPrism.dispose);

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
                      child: SpecForgePrismScope(
                        controller: expertPrism,
                        child: C4ModelTab(
                          catalog: catalog,
                          onCatalogChanged: (next) async =>
                              setState(() => catalog = next),
                        ),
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

    for (final width in <double>[2600, 1280, 900]) {
      testWidgets(
        'La barre du Plan range les réglages dans des menus persistants (${width.toInt()} px)',
        (WidgetTester tester) async {
          await tester.binding.setSurfaceSize(Size(width, 1000));
          addTearDown(() => tester.binding.setSurfaceSize(null));

          final controller = SpecForgeController(
            store: _MemProjectStore(),
            domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
          );
          addTearDown(controller.dispose);
          await controller.updateDomainCatalog(_samplePlanCatalog());
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(body: ArchitecturePlanView(controller: controller)),
            ),
          );
          await tester.pumpAndSettle();

          Finder byKey(String key) => find.byKey(ValueKey(key));
          Future<void> tap(String key) async {
            await tester.tap(byKey(key));
            await tester.pumpAndSettle();
          }

          // Police de test plus large que la police réelle : 2600 px ici
          // équivalent à environ 1500 px dans l'application.
          if (width >= 2600) {
            expect(
              tester.getSize(byKey('plan-main-toolbar')).height,
              lessThan(70),
            );
            expect(
              tester.getSize(byKey('plan-filter-bar')).height,
              lessThan(46),
            );
          }
          // L'assistant IA ouvre un panneau à gauche : son bouton y est aussi
          expect(
            tester.getTopLeft(byKey('plan-ai-layout-btn')).dx,
            lessThan(tester.getTopLeft(byKey('plan-main-toolbar')).dx + 24),
          );
          for (final key in [
            'plan-algorithm-dropdown',
            'plan-edges-toggle',
            'plan-domain-filter',
            'plan-nl-lens-btn',
          ]) {
            expect(byKey(key), findsNothing);
          }

          // Choisir dans une liste ne ferme pas le menu Affichage
          await tap('plan-display-menu-btn');
          await tap('plan-edge-curve-dropdown');
          await tester.tap(
            find.text(PlanEdgeCurveStyle.orthogonal.shortLabel).last,
          );
          await tester.pumpAndSettle();
          expect(byKey('plan-edge-curve-dropdown'), findsOneWidget);
          expect(byKey('plan-edge-curvature-dropdown'), findsNothing);
          await tap('plan-edges-toggle');
          expect(byKey('plan-edge-curve-dropdown'), findsNothing);
          expect(byKey('plan-hide-empty-toggle'), findsOneWidget);
          await tap('plan-display-menu-btn');

          await tap('plan-layout-menu-btn');
          expect(byKey('plan-hub-rail-toggle'), findsOneWidget);
          await tap('plan-layout-menu-btn');

          await tap('plan-view-profiles-btn');
          expect(byKey('plan-lens-app_landscape'), findsOneWidget);
          expect(byKey('plan-view-profiles-popover'), findsOneWidget);
          await tester.tap(find.text('Fermer'));
          await tester.pumpAndSettle();

          await tap('plan-filters-menu-btn');
          await tap('plan-more-filters-btn');
          expect(byKey('plan-advanced-filters-row'), findsOneWidget);
          await tap('plan-dedup-toggle');
          expect(byKey('plan-chip-dedup'), findsOneWidget);
          await tap('plan-filters-menu-btn');
          expect(byKey('plan-chip-dedup'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }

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

        // La recherche reste visible ; les sélecteurs vivent dans le menu Filtres
        expect(find.text('Bounded Context'), findsNothing);
        await tester.tap(find.byKey(const ValueKey('plan-filters-menu-btn')));
        await tester.pumpAndSettle();
        // Filtres principaux du menu (recherche, Domaine, Bounded Context, Classification DDD, Équipe, Plus de filtres)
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

        await tester.tap(find.byKey(const ValueKey('plan-filters-menu-btn')));
        await tester.pumpAndSettle();
        expect(find.text('Filtres · 1'), findsOneWidget);
        expect(
          find.widgetWithText(InputChip, 'Non rattachés'),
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
          find.widgetWithText(InputChip, 'Non rattachés'),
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

        await tester.tap(find.byKey(const ValueKey('plan-filters-menu-btn')));
        await tester.pumpAndSettle();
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
        expect(
          find.byKey(
            const ValueKey(
              'plan-chip-strategic-CapabilityStrategicType.core',
            ),
          ),
          findsOneWidget,
        );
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

        // Fermer le menu Filtres : 2 chips distincts restent affichés
        await tester.tap(find.byKey(const ValueKey('plan-filters-menu-btn')));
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

        expect(find.text('Filtres · 1'), findsOneWidget);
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

        final profilesBtnFinder = find.byKey(
          const ValueKey('plan-view-profiles-btn'),
        );
        expect(profilesBtnFinder, findsOneWidget);
        expect(find.text('Vues'), findsOneWidget);

        // Configurer une vue personnalisée : Par Domaine, L3, Masquer vides, sans Flux, zoom 110%
        await tester.tap(find.text('Par Domaine'));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-depth-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(PlanZoomDepth.l3Applications.label).last);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-display-menu-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-edges-toggle')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-hide-empty-toggle')));
        await tester.pumpAndSettle();
        // Le menu Affichage reste ouvert pendant les réglages
        await tester.tap(find.byKey(const ValueKey('plan-display-menu-btn')));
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
          find.byKey(ValueKey('plan-profile-menu-${saved.id}')),
        );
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
        expect(find.text('Vues'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ArchitecturePlanView active Auto-disposition dès l’affichage (acteurs au-dessus des capabilities) et permet de basculer',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final catalog = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_1', domainCode: 'orders', name: 'Orders'),
          ],
          microservices: const [
            Microservice(
              id: 'svc_orders',
              domainId: 'dom_1',
              serviceCode: 'orders-api',
              name: 'Orders API',
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'cap_orders',
              code: 'orders',
              name: 'Commandes',
              strategicType: CapabilityStrategicType.core,
              linkedDomainIds: ['dom_1'],
              linkedBoundedContextIds: ['bc_orders'],
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_orders',
              domainId: 'dom_1',
              code: 'orders',
              name: 'Commandes',
              systemIds: ['svc_orders'],
              capabilityIds: ['cap_orders'],
            ),
          ],
          c4Architecture: C4ArchitectureSpec(
            actors: [
              const C4Actor(
                id: 'act_buyer',
                name: 'Acheteur',
                isExternal: true,
              ),
            ],
            containers: [
              const C4ContainerNode(
                id: 'c4_orders',
                name: 'Orders API',
                linkedMicroserviceId: 'svc_orders',
                boundedContextId: 'bc_orders',
              ),
            ],
            relations: [
              const C4Relation(
                id: 'c4_rel_1',
                sourceId: 'act_buyer',
                targetId: 'c4_orders',
                label: 'Passe commande',
              ),
            ],
          ),
        );

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(catalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ArchitecturePlanView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();
        final toggleFinder = find.byKey(
          const ValueKey('plan-auto-layout-toggle'),
        );
        expect(toggleFinder, findsOneWidget);
        expect(tester.widget<CheckboxListTile>(toggleFinder).value, isTrue);

        final actorFinder = find.byKey(
          const ValueKey('plan-node-plan_actor_act_buyer'),
        );
        final capFinder = find.byKey(
          const ValueKey('plan-node-plan_capmap_cap_cap_orders'),
        );
        expect(actorFinder, findsOneWidget);
        expect(capFinder, findsOneWidget);

        // En mode Auto-disposition (actif dès l'ouverture), l'acteur connecté est placé AU-DESSUS de la capability
        expect(
          tester.getTopLeft(actorFinder).dy,
          lessThan(tester.getTopLeft(capFinder).dy),
        );

        // Désactiver Auto-disposition revient à la grille compacte (capability avant acteur sur la même ligne)
        await tester.tap(toggleFinder);
        await tester.pumpAndSettle();
        expect(tester.widget<CheckboxListTile>(toggleFinder).value, isFalse);
        expect(
          tester.getTopLeft(actorFinder).dy,
          closeTo(tester.getTopLeft(capFinder).dy, 1.0),
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanNestedCanvas affiche des tooltips détaillés sur les boîtes (conteneur et feuilles) et sur les pastilles d’arêtes',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final catalog = DomainCatalog(
          domains: [
            FunctionalDomain(
              id: 'dom_ref',
              domainCode: 'referentiel',
              name: 'Référentiel Clients & Partenaires',
            ),
          ],
          microservices: const [
            Microservice(
              id: 'svc_ref',
              domainId: 'dom_ref',
              serviceCode: 'referentiel-api',
              name: 'Referentiel Service',
              kind: DomainSystemKind.microservice,
            ),
          ],
          enterpriseCapabilities: [
            EnterpriseCapability(
              id: 'cap_identity',
              code: 'identity-access',
              name: 'Gestion des identités et accès fédérés',
              description:
                  'Centralise l’authentification SSO, les rôles et les habilitations.',
              ownerTeam: 'Squad Identités & Sécurité',
              strategicType: CapabilityStrategicType.supporting,
              maturity: CapabilityMaturity.existing,
              linkedDomainIds: ['dom_ref'],
              linkedBoundedContextIds: ['bc_identity'],
            ),
          ],
          boundedContexts: [
            BoundedContext(
              id: 'bc_identity',
              domainId: 'dom_ref',
              code: 'identity',
              name: 'Identités & Accès',
              ownerTeam: 'Squad Identités & Sécurité',
              systemIds: ['svc_ref'],
              capabilityIds: ['cap_identity'],
            ),
          ],
          c4Architecture: C4ArchitectureSpec(
            actors: [
              const C4Actor(
                id: 'act_api_consumer',
                name: 'Consommateur d’API partenaires externes',
                description: 'Système partenaire interrogeant les API REST.',
                isExternal: true,
              ),
            ],
            containers: [
              const C4ContainerNode(
                id: 'c4_ref',
                name: 'Referentiel API',
                linkedMicroserviceId: 'svc_ref',
                boundedContextId: 'bc_identity',
              ),
            ],
            relations: [
              const C4Relation(
                id: 'c4_rel_sync',
                sourceId: 'act_api_consumer',
                targetId: 'c4_ref',
                label: 'Vérifie l’état de synchronisation des identités',
                technology: 'HTTPS / REST',
              ),
            ],
          ),
        );

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(catalog);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(body: ArchitecturePlanView(controller: controller)),
          ),
        );
        await tester.pumpAndSettle();

        // 0. Tooltip sur l'en-tête du conteneur racine Entreprise
        final rootTooltipFinder = find.byKey(
          const ValueKey('plan-node-tooltip-plan_enterprise_root'),
        );
        expect(rootTooltipFinder, findsOneWidget);
        final rootTooltip = tester.widget<SpecForgeTooltip>(rootTooltipFinder);
        expect(rootTooltip.title, 'Entreprise · Architecture SI');
        expect(rootTooltip.message, contains('Entreprise'));
        expect(rootTooltip.message, contains('Contenu :'));

        // 1. Tooltip sur la boîte feuille acteur (sans bouton de drill-down)
        final actorTooltipFinder = find.byKey(
          const ValueKey('plan-node-tooltip-plan_actor_act_api_consumer'),
        );
        expect(actorTooltipFinder, findsOneWidget);
        final actorTooltip = tester.widget<SpecForgeTooltip>(
          actorTooltipFinder,
        );
        expect(actorTooltip.title, 'Consommateur d’API partenaires externes');
        expect(actorTooltip.message, contains('Acteur C4'));
        expect(
          actorTooltip.message,
          contains('Système partenaire interrogeant les API REST.'),
        );

        // 2. Tooltip sur la boîte feuille capability (avec bouton de drill-down séparé)
        final capTooltipFinder = find.byKey(
          const ValueKey('plan-node-tooltip-plan_capmap_cap_cap_identity'),
        );
        expect(capTooltipFinder, findsOneWidget);
        final capTooltip = tester.widget<SpecForgeTooltip>(capTooltipFinder);
        expect(capTooltip.title, 'Gestion des identités et accès fédérés');
        expect(capTooltip.message, contains('Business Capability'));
        expect(capTooltip.message, contains('Squad Identités & Sécurité'));
        expect(capTooltip.message, contains('Contenu :'));
        expect(
          find.byKey(
            const ValueKey('plan-drill-plan_capmap_cap_cap_identity'),
          ),
          findsOneWidget,
        );

        // 3. Tooltip sur la pastille d'arête (libellé tronqué rendu complet au survol)
        final edgeTooltipFinder = find.byKey(
          const ValueKey('plan-edge-tooltip-edge_c4_c4_rel_sync'),
        );
        expect(edgeTooltipFinder, findsOneWidget);
        final edgeTooltip = tester.widget<SpecForgeTooltip>(edgeTooltipFinder);
        expect(
          edgeTooltip.title,
          'Vérifie l’état de synchronisation des identités',
        );
        expect(edgeTooltip.message, contains('Flux C4'));
        expect(edgeTooltip.message, contains('HTTPS / REST'));
        expect(
          edgeTooltip.message,
          contains('Consommateur d’API partenaires externes →'),
        );

        // 4. Survol effectif d'une boîte feuille puis d'une pastille d'arête
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: Offset.zero);
        addTearDown(mouse.removePointer);

        await mouse.moveTo(tester.getCenter(capTooltipFinder));
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          find.byKey(const ValueKey('spec-forge-tooltip-card')),
          findsOneWidget,
        );

        await mouse.moveTo(tester.getCenter(edgeTooltipFinder));
        await tester.pump(const Duration(milliseconds: 350));
        expect(
          find.byKey(const ValueKey('spec-forge-tooltip-card')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanNestedCanvas applique le budget de boîtes, la carte +N autres et le basculement Tout afficher / Optimiser',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final root = PlanNode(
          id: 'root',
          kind: PlanNodeKind.enterprise,
          title: 'Entreprise',
          depth: 0,
          children: [
            for (var c = 0; c < 2; c++)
              PlanNode(
                id: 'cap_$c',
                kind: PlanNodeKind.capability,
                title: 'Capability $c',
                depth: 1,
                children: [
                  for (var s = 0; s < 5; s++)
                    PlanNode(
                      id: 'sub_${c}_$s',
                      kind: PlanNodeKind.subCapability,
                      title: 'Sous-cap $c.$s',
                      depth: 2,
                    ),
                ],
              ),
          ],
        );
        final graph = ArchitecturePlanGraph(root: root);
        final transformCtrl = TransformationController();
        addTearDown(transformCtrl.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PlanNestedCanvas(
                graph: graph,
                focusNode: root,
                zoomDepth: PlanZoomDepth.l2BoundedContexts,
                minZoomDepth: 1,
                transformationController: transformCtrl,
                selectedNodeId: null,
                selectedEdgeId: null,
                activeFlow: null,
                showEdges: true,
                autoLayout: false,
                maxVisibleNodes: 9,
                maxDirectChildren: 3,
                onZoomDepthChanged: (_) {},
                onSelectNode: (_) {},
                onSelectEdge: (_) {},
                onDrillDownNode: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Le bandeau de budget est affiché et cap_0 a tronqué ses 5 enfants à 3 + carte "+2 autres"
        expect(
          find.byKey(const ValueKey('plan-canvas-budget-banner')),
          findsOneWidget,
        );
        expect(find.text('+2 autres'), findsOneWidget);
        expect(find.text('Sous-cap 0.4'), findsNothing);
        // cap_1 reste repliée par le budget global maxVisibleNodes = 9
        expect(find.text('Sous-cap 1.0'), findsNothing);

        // Cliquer sur "+2 autres" déplie les frères masqués de cap_0
        await tester.tap(find.text('+2 autres'));
        await tester.pumpAndSettle();
        expect(find.text('Sous-cap 0.4'), findsOneWidget);

        // Cliquer sur "Tout afficher" lève toutes les limites (cap_1 se déplie aussi)
        await tester.tap(
          find.byKey(const ValueKey('plan-canvas-toggle-limits-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sous-cap 1.4'), findsOneWidget);
        expect(find.text('Optimiser'), findsOneWidget);

        // Revenir en mode optimisé réactive le budget
        await tester.tap(
          find.byKey(const ValueKey('plan-canvas-toggle-limits-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Sous-cap 1.4'), findsNothing);
        expect(find.text('Tout afficher'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanNestedCanvas regroupe les arêtes parallèles en faisceau avec tooltip complet et menu de sélection',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final root = PlanNode(
          id: 'root',
          kind: PlanNodeKind.enterprise,
          title: 'Entreprise',
          depth: 0,
          children: [
            PlanNode(
              id: 'cap_a',
              kind: PlanNodeKind.capability,
              title: 'Gestion du référentiel',
              depth: 1,
            ),
            PlanNode(
              id: 'cap_b',
              kind: PlanNodeKind.capability,
              title: 'Gestion des identités',
              depth: 1,
            ),
          ],
        );
        final edges = <PlanEdge>[
          const PlanEdge(
            id: 'real_1',
            sourceNodeId: 'cap_a',
            targetNodeId: 'cap_b',
            kind: PlanEdgeKind.realization,
            label: 'Réalise · Convergence',
            protocol: 'ArchiMate Realization',
            isAsync: true,
          ),
          const PlanEdge(
            id: 'real_2',
            sourceNodeId: 'cap_a',
            targetNodeId: 'cap_b',
            kind: PlanEdgeKind.realization,
            label: 'Réalise · Webhooks',
            protocol: 'ArchiMate Realization',
            isAsync: true,
          ),
          const PlanEdge(
            id: 'real_3',
            sourceNodeId: 'cap_a',
            targetNodeId: 'cap_b',
            kind: PlanEdgeKind.realization,
            label: 'Réalise · Archivage',
            protocol: 'ArchiMate Realization',
            isAsync: true,
          ),
        ];
        final graph = ArchitecturePlanGraph(root: root, edges: edges);
        final transformCtrl = TransformationController();
        addTearDown(transformCtrl.dispose);

        PlanEdge? selectedEdge;
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PlanNestedCanvas(
                graph: graph,
                focusNode: root,
                zoomDepth: PlanZoomDepth.l1DomainsCapabilities,
                minZoomDepth: 1,
                transformationController: transformCtrl,
                selectedNodeId: null,
                selectedEdgeId: null,
                activeFlow: null,
                showEdges: true,
                onZoomDepthChanged: (_) {},
                onSelectNode: (_) {},
                onSelectEdge: (e) => selectedEdge = e,
                onDrillDownNode: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Les 3 arêtes parallèles sont fusionnées en une seule pastille « 3 Réalisations »
        expect(find.text('3 Réalisations'), findsOneWidget);
        expect(find.text('Réalise · Convergence'), findsNothing);

        final bundleTooltip = tester.widget<SpecForgeTooltip>(
          find.byKey(const ValueKey('plan-edge-tooltip-real_1')),
        );
        expect(bundleTooltip.title, '3 Réalisations');
        expect(bundleTooltip.message, contains('Réalise · Convergence'));
        expect(bundleTooltip.message, contains('Réalise · Webhooks'));
        expect(bundleTooltip.message, contains('Réalise · Archivage'));

        // Cliquer sur la pastille ouvre le menu de choix et permet de sélectionner une liaison précise
        await tester.tap(find.text('3 Réalisations'));
        await tester.pumpAndSettle();
        expect(find.text('Réalise · Webhooks'), findsOneWidget);
        await tester.tap(find.text('Réalise · Webhooks'));
        await tester.pumpAndSettle();
        expect(selectedEdge?.id, 'real_2');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanNestedCanvas virtualise les cartes hors viewport (culling) et active le LOD allégé en fort dézoom',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(640, 480));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final root = PlanNode(
          id: 'root',
          kind: PlanNodeKind.enterprise,
          title: 'Entreprise',
          depth: 0,
          children: [
            for (var i = 0; i < 40; i++)
              PlanNode(
                id: 'node_$i',
                kind: PlanNodeKind.capability,
                title: 'Capability $i',
                badges: const ['Core', 'Existante'],
                depth: 1,
              ),
          ],
        );
        final graph = ArchitecturePlanGraph(
          root: root,
          edges: const [
            PlanEdge(
              id: 'e_0_1',
              sourceNodeId: 'node_0',
              targetNodeId: 'node_1',
              kind: PlanEdgeKind.dddRelation,
              label: 'OHS/PL · API',
            ),
          ],
        );
        final transformCtrl = TransformationController();
        addTearDown(transformCtrl.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PlanNestedCanvas(
                graph: graph,
                focusNode: root,
                zoomDepth: PlanZoomDepth.l1DomainsCapabilities,
                minZoomDepth: 1,
                transformationController: transformCtrl,
                selectedNodeId: null,
                selectedEdgeId: null,
                activeFlow: null,
                showEdges: true,
                autoLayout: false,
                maxDirectChildren: null,
                onZoomDepthChanged: (_) {},
                onSelectNode: (_) {},
                onSelectEdge: (_) {},
                onDrillDownNode: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Avec un petit viewport (640x480), les nœuds lointains en bas/droite sont cullés
        expect(find.byKey(const ValueKey('plan-node-node_0')), findsOneWidget);
        expect(find.byKey(const ValueKey('plan-node-node_39')), findsNothing);
        expect(find.text('OHS/PL · API'), findsOneWidget);

        // Fort dézoom (0.40 < 0.45) : passage en LOD allégé et masquage des pastilles d'arêtes
        transformCtrl.value = Matrix4.diagonal3Values(0.40, 0.40, 0.40);
        await tester.pumpAndSettle();
        expect(find.text('OHS/PL · API'), findsNothing);
        // En mode LOD, les cartes feuilles restent affichées et cliquables sans les badges détaillés
        expect(find.byKey(const ValueKey('plan-node-node_0')), findsOneWidget);
        expect(find.text('Core'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'ArchitecturePlanView expose Lenses, Outliner, Vue IA, Sans doublon, Centrage pivot et Exclusions',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1600, 1000));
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

        // Statistiques live, bouton Sans doublon, Lenses, Vue IA, Inventaire, Centrer/Chemin
        expect(find.byKey(const ValueKey('plan-stats-badge')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('plan-outliner-toggle-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-focus-scope-btn')),
          findsOneWidget,
        );

        // 1. Appliquer un Lens rapide (« Paysage applicatif »)
        await tester.tap(find.byKey(const ValueKey('plan-view-profiles-btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('plan-nl-lens-btn')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('plan-lens-app_landscape')));
        await tester.pumpAndSettle();
        expect(find.text('Budget API'), findsWidgets);

        // 2. Ouvrir l'Outliner (Inventaire) et centrer sur Budget API
        await tester.tap(
          find.byKey(const ValueKey('plan-outliner-toggle-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-outliner-panel')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('plan-outliner-center-app:svc_budget_api')),
        );
        await tester.pumpAndSettle();

        // Le bandeau contextuel actif affiche le pivot + rayon + sens
        expect(
          find.byKey(const ValueKey('plan-focus-curation-strip')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-pivot-chip-app:svc_budget_api')),
          findsOneWidget,
        );

        // 3. Ouvrir le dialogue Vue IA, saisir une requête et appliquer
        await tester.tap(find.byKey(const ValueKey('plan-view-profiles-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-nl-lens-btn')));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('plan-nl-query-field')),
          'Par application sans doublon',
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-nl-preview-box')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('plan-nl-apply-btn')));
        await tester.pumpAndSettle();
        expect(find.text('Budget API'), findsWidgets);

        // 4. Tester le mode Exclure (Sauf…) dans le filtre Classification DDD
        await tester.tap(find.byKey(const ValueKey('plan-filters-menu-btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('plan-dedup-toggle')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('plan-strategic-filter')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Exclure (Sauf)'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('plan-strategic-option-generic')),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('Sauf : Generic'), findsWidgets);
        // Fermer le menu Classification DDD avant d'ouvrir Centrer / Chemin
        await tester.tap(find.byKey(const ValueKey('plan-strategic-filter')));
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('plan-filters-menu-btn')));
        await tester.pumpAndSettle();
        
        // 5. Ouvrir le popover Centrer / Chemin (sans erreur RenderShrinkWrappingViewport)
        await tester.tap(find.byKey(const ValueKey('plan-focus-scope-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-pivot-option-app:svc_budget_api')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('plan-pivot-option-app:svc_budget_api')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Chemin A → B'));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-path-source-dropdown')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanNestedCanvas centre le graphe sur grand écran et reste librement déplaçable par drag-and-drop même dézoomé',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(2560, 1000));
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

        final canvasFinder = find.byKey(const ValueKey('plan-nested-canvas'));
        final capFinder = find.byKey(
          const ValueKey('plan-node-plan_capmap_cap_cap_finops'),
        );
        expect(capFinder, findsOneWidget);

        // Sur écran 2560px, le graphe n'est plus collé à gauche : il est centré dans le canevas
        final canvasCenter = tester.getCenter(canvasFinder);
        final capCenterInitial = tester.getCenter(capFinder);
        expect(
          (capCenterInitial.dx - canvasCenter.dx).abs(),
          lessThan(180),
        );

        // Même après un fort dézoom (50 %), le drag-and-drop déplace librement le graphe vers la droite
        for (var i = 0; i < 5; i++) {
          await tester.tap(find.byKey(const ValueKey('plan-zoom-out-btn')));
          await tester.pumpAndSettle();
        }
        final beforeDrag = tester.getCenter(capFinder);
        await tester.drag(canvasFinder, const Offset(320, 140));
        await tester.pumpAndSettle();
        final afterDrag = tester.getCenter(capFinder);
        expect(afterDrag.dx - beforeDrag.dx, greaterThan(250));
        expect(afterDrag.dy - beforeDrag.dy, greaterThan(100));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'Dialogue Vue IA exécute LLM + Tools, affiche les traces d’outils et applique la vue proposée',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1600, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fakeAi = _FakePlanViewAiService([
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'c1',
                  name: 'apply_architecture_plan_view',
                  arguments: const <String, Object?>{
                    'groupingMode': 'byApplication',
                    'zoomDepth': 'L3',
                    'pivots': <String>['Budget API'],
                    'neighborhoodHops': 1,
                    'deduplicate': true,
                    'explanation': 'Centré autour de Budget API sans doublon',
                  },
                ),
              ],
            ),
          ],
          const [
            GeminiStreamEvent(
              deltaText:
                  '{"message": "J’ai centré le graphe sur Budget API sans doublon."}',
              accumulatedText:
                  '{"message": "J’ai centré le graphe sur Budget API sans doublon."}',
              usedContextCache: false,
              isDone: true,
            ),
          ],
        ]);

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
          aiService: fakeAi,
        );
        addTearDown(controller.dispose);
        await controller.updateDomainCatalog(_samplePlanCatalog());

        final history = PlanHistoryController();
        addTearDown(history.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: ArchitecturePlanView(
                controller: controller,
                historyController: history,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('plan-view-profiles-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-nl-lens-btn')));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('plan-nl-query-field')),
          'Quel est l’impact si Budget API tombe ?',
        );
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('plan-nl-ask-ai-btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('plan-nl-ai-traces-box')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-nl-ai-response-box')),
          findsOneWidget,
        );
        expect(
          find.textContaining('Budget API sans doublon'),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('plan-nl-apply-btn')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('plan-pivot-chip-app:svc_budget_api')),
          findsOneWidget,
        );

        // Annuler / Rétablir de l'hôte
        expect(history.canRedo, isFalse);
        history.undo();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-pivot-chip-app:svc_budget_api')),
          findsNothing,
        );
        expect(history.canRedo, isTrue);
        history.redo();
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-pivot-chip-app:svc_budget_api')),
          findsOneWidget,
        );

        // Ajuster à l'écran (Fit)
        await tester.tap(find.byKey(const ValueKey('plan-zoom-fit-btn')));
        await tester.pumpAndSettle();

        // Mode de coloration Heatmap + légende
        await tester.tap(find.byKey(const ValueKey('plan-filters-menu-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-more-filters-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-color-mode-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Heatmap Couplage').last);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('plan-color-legend')), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('plan-filters-menu-btn')));
        await tester.pumpAndSettle();
        
        // Dialogue d'export Mermaid / PNG
        await tester.tap(find.byKey(const ValueKey('plan-export-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-export-mermaid-preview')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-export-copy-mermaid-btn')),
          findsOneWidget,
        );
        await tester.tap(find.text('Fermer'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanNestedCanvas gère les 3 modes d’affichage des liens au survol (origine, destination, les deux)',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1200, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final srcNode = PlanNode(
          id: 'app_src',
          kind: PlanNodeKind.application,
          title: 'App Origine',
          depth: 1,
          canonicalEntityKey: 'app:src',
        );
        final dstNode = PlanNode(
          id: 'app_dst',
          kind: PlanNodeKind.application,
          title: 'App Destination',
          depth: 1,
          canonicalEntityKey: 'app:dst',
        );
        final root = PlanNode(
          id: 'root',
          kind: PlanNodeKind.enterprise,
          title: 'Entreprise',
          depth: 0,
          children: [srcNode, dstNode],
        );
        final graph = ArchitecturePlanGraph(
          root: root,
          edges: const [
            PlanEdge(
              id: 'edge_src_dst',
              sourceNodeId: 'app_src',
              targetNodeId: 'app_dst',
              kind: PlanEdgeKind.c4Flow,
              label: 'POST /sync',
            ),
          ],
        );
        final transformCtrl = TransformationController();
        addTearDown(transformCtrl.dispose);

        Future<void> pumpMode(PlanEdgeHoverVisibility mode) async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: PlanNestedCanvas(
                  graph: graph,
                  focusNode: root,
                  zoomDepth: PlanZoomDepth.l3Applications,
                  minZoomDepth: 1,
                  transformationController: transformCtrl,
                  selectedNodeId: null,
                  selectedEdgeId: null,
                  activeFlow: null,
                  showEdges: true,
                  autoLayout: false,
                  edgeHoverVisibility: mode,
                  onZoomDepthChanged: (_) {},
                  onSelectNode: (_) {},
                  onSelectEdge: (_) {},
                  onDrillDownNode: (_) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        final edgeFinder = find.byKey(const ValueKey('plan-edge-edge_src_dst'));
        final srcFinder = find.byKey(const ValueKey('plan-node-app_src'));
        final dstFinder = find.byKey(const ValueKey('plan-node-app_dst'));

        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse.addPointer(location: const Offset(4, 4));
        addTearDown(mouse.removePointer);

        // 1. Mode Survol origine →
        await pumpMode(PlanEdgeHoverVisibility.onHoverSource);
        expect(find.byKey(const ValueKey('plan-edge-hover-hint')), findsOneWidget);
        expect(edgeFinder, findsNothing);

        await mouse.moveTo(tester.getCenter(srcFinder));
        await tester.pump();
        expect(edgeFinder, findsOneWidget);

        await mouse.moveTo(tester.getCenter(dstFinder));
        await tester.pump();
        expect(edgeFinder, findsNothing);

        // 2. Mode Survol destination ←
        await pumpMode(PlanEdgeHoverVisibility.onHoverTarget);
        await mouse.moveTo(const Offset(4, 4));
        await tester.pump();
        expect(edgeFinder, findsNothing);

        await mouse.moveTo(tester.getCenter(srcFinder));
        await tester.pump();
        expect(edgeFinder, findsNothing);

        await mouse.moveTo(tester.getCenter(dstFinder));
        await tester.pump();
        expect(edgeFinder, findsOneWidget);

        // 3. Mode Survol origine & destination ↔
        await pumpMode(PlanEdgeHoverVisibility.onHoverBoth);
        await mouse.moveTo(const Offset(4, 4));
        await tester.pump();
        expect(edgeFinder, findsNothing);

        await mouse.moveTo(tester.getCenter(srcFinder));
        await tester.pump();
        expect(edgeFinder, findsOneWidget);

        await mouse.moveTo(tester.getCenter(dstFinder));
        await tester.pump();
        expect(edgeFinder, findsOneWidget);

        // Aller-retour JSON
        const f = ArchitecturePlanFilter(
          edgeHoverVisibility: PlanEdgeHoverVisibility.onHoverTarget,
        );
        expect(ArchitecturePlanFilter.fromJson(f.toJson()), f);
      },
    );

    testWidgets(
      'PlanNestedCanvas adapte la largeur des cartes feuilles selon PlanCardSizeMode (Compact, Confort, Large, Auto)',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final shortNode = PlanNode(
          id: 'dom_short',
          kind: PlanNodeKind.domain,
          title: 'CRM',
          subtitle: '1 BC',
          depth: 1,
        );
        final longNode = PlanNode(
          id: 'dom_long',
          kind: PlanNodeKind.domain,
          title: 'Gestion et Orchestration Complète des Commandes Entreprise',
          subtitle: '5 BC · 14 app. · 237 modèles',
          depth: 1,
          isProjectImpacted: true,
        );
        final root = PlanNode(
          id: 'root',
          kind: PlanNodeKind.enterprise,
          title: 'Entreprise',
          depth: 0,
          children: [shortNode, longNode],
        );
        final graph = ArchitecturePlanGraph(root: root);
        final transformCtrl = TransformationController();
        addTearDown(transformCtrl.dispose);

        Future<void> pumpSize(PlanCardSizeMode mode) async {
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: PlanNestedCanvas(
                  graph: graph,
                  focusNode: root,
                  zoomDepth: PlanZoomDepth.l1DomainsCapabilities,
                  minZoomDepth: 1,
                  transformationController: transformCtrl,
                  selectedNodeId: null,
                  selectedEdgeId: null,
                  activeFlow: null,
                  showEdges: false,
                  autoLayout: false,
                  cardSizeMode: mode,
                  onZoomDepthChanged: (_) {},
                  onSelectNode: (_) {},
                  onSelectEdge: (_) {},
                  onDrillDownNode: (_) {},
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        final shortFinder = find.byKey(const ValueKey('plan-node-dom_short'));
        final longFinder = find.byKey(const ValueKey('plan-node-dom_long'));

        await pumpSize(PlanCardSizeMode.compact);
        expect(tester.getSize(longFinder).width, closeTo(248.0, 1.0));

        await pumpSize(PlanCardSizeMode.comfortable);
        expect(tester.getSize(longFinder).width, closeTo(320.0, 1.0));

        await pumpSize(PlanCardSizeMode.wide);
        expect(tester.getSize(longFinder).width, closeTo(400.0, 1.0));

        await pumpSize(PlanCardSizeMode.autoFit);
        expect(
          tester.getSize(longFinder).width,
          greaterThan(tester.getSize(shortFinder).width),
        );
        expect(tester.getSize(longFinder).width, greaterThanOrEqualTo(400.0));
        expect(tester.takeException(), isNull);

        const f = ArchitecturePlanFilter(
          cardSizeMode: PlanCardSizeMode.autoFit,
        );
        expect(ArchitecturePlanFilter.fromJson(f.toJson()), f);
      },
    );

    testWidgets(
      'PlanNestedCanvas place les tooltips du côté opposé aux liens en mode survol (évite de recouvrir les flux)',
      (WidgetTester tester) async {
        // 1. Vérification unitaire de computePlanTooltipPlacement
        const box = Rect.fromLTWH(100, 200, 320, 100);
        final linksBelow = computePlanTooltipPlacement(
          boxRect: box,
          linkPoints: const [Offset(260, 420), Offset(280, 360)],
          currentScale: 1.0,
        );
        expect(linksBelow.preferBelow, isFalse);
        expect(linksBelow.verticalOffset, greaterThan(50.0));
        expect(linksBelow.waitDuration, const Duration(milliseconds: 650));

        final linksAbove = computePlanTooltipPlacement(
          boxRect: box,
          linkPoints: const [Offset(260, 60), Offset(280, 120)],
          currentScale: 1.0,
        );
        expect(linksAbove.preferBelow, isTrue);

        // 2. Vérification intégrée sur PlanNestedCanvas avec disposition verticale (autoLayout: true)
        await tester.binding.setSurfaceSize(const Size(1200, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final topApp = PlanNode(
          id: 'app_top',
          kind: PlanNodeKind.application,
          title: 'App Amont',
          depth: 1,
          canonicalEntityKey: 'app:top',
        );
        final bottomApp = PlanNode(
          id: 'app_bottom',
          kind: PlanNodeKind.application,
          title: 'App Aval',
          depth: 1,
          canonicalEntityKey: 'app:bottom',
        );
        final root = PlanNode(
          id: 'root',
          kind: PlanNodeKind.enterprise,
          title: 'Entreprise',
          depth: 0,
          children: [topApp, bottomApp],
        );
        final graph = ArchitecturePlanGraph(
          root: root,
          edges: const [
            PlanEdge(
              id: 'edge_tb',
              sourceNodeId: 'app_top',
              targetNodeId: 'app_bottom',
              kind: PlanEdgeKind.c4Flow,
              label: 'Appelle',
            ),
          ],
        );
        final transformCtrl = TransformationController();
        addTearDown(transformCtrl.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: PlanNestedCanvas(
                graph: graph,
                focusNode: root,
                zoomDepth: PlanZoomDepth.l3Applications,
                minZoomDepth: 1,
                transformationController: transformCtrl,
                selectedNodeId: null,
                selectedEdgeId: null,
                activeFlow: null,
                showEdges: true,
                autoLayout: true,
                edgeHoverVisibility: PlanEdgeHoverVisibility.onHoverBoth,
                onZoomDepthChanged: (_) {},
                onSelectNode: (_) {},
                onSelectEdge: (_) {},
                onDrillDownNode: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final topTooltip = tester.widget<SpecForgeTooltip>(
          find.byKey(const ValueKey('plan-node-tooltip-app_top')),
        );
        final bottomTooltip = tester.widget<SpecForgeTooltip>(
          find.byKey(const ValueKey('plan-node-tooltip-app_bottom')),
        );
        // App Amont est au-dessus (flux vers le bas) -> tooltip au-dessus ;
        // App Aval est en dessous (flux venant du haut) -> tooltip en dessous.
        expect(topTooltip.preferBelow, isFalse);
        expect(bottomTooltip.preferBelow, isTrue);
        expect(topTooltip.waitDuration, const Duration(milliseconds: 650));
        expect(bottomTooltip.waitDuration, const Duration(milliseconds: 650));
      },
    );

    testWidgets(
      'ArchitecturePlanView gère Layout IA (couloirs + orientation), déplacement manuel des boîtes et réinitialisation',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1600, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fakeAi = _FakePlanViewAiService([
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'c_layout',
                  name: 'propose_plan_layout',
                  arguments: const <String, Object?>{
                    'orientation': 'leftToRight',
                    'lanes': <Map<String, Object?>>[
                      <String, Object?>{
                        'title': 'Pilotage FinOps',
                        'entities': <String>['Pilotage FinOps'],
                      },
                    ],
                    'explanation': 'Couloir dédié Pilotage FinOps',
                  },
                ),
              ],
            ),
          ],
          const [
            GeminiStreamEvent(
              deltaText: '{"message": "Mise en page optimisée en couloirs."}',
              accumulatedText:
                  '{"message": "Mise en page optimisée en couloirs."}',
              usedContextCache: false,
              isDone: true,
            ),
          ],
        ]);

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
          aiService: fakeAi,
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

        // 1. Bascule orientation Haut → Bas / Gauche → Droite
        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-orientation-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Gauche → Droite').last);
        await tester.pumpAndSettle();
        expect(find.text('Gauche → Droite'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('plan-reset-layout-btn')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();
        
        // 2. Bouton Layout IA (auto-submit LLM + propose_plan_layout)
        await tester.tap(find.byKey(const ValueKey('plan-ai-layout-btn')));
        await tester.pumpAndSettle();
        final startAudit = find.byKey(
          const ValueKey('plan-ai-start-guided-btn'),
        );
        await tester.ensureVisible(startAudit);
        await tester.pumpAndSettle();
        await tester.tap(startAudit);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-nl-apply-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-lane-backdrop-Pilotage FinOps')),
          findsOneWidget,
        );

        // 3. Mode Déplacer boîtes + drag-and-drop d'une boîte
        await tester.tap(find.byKey(const ValueKey('plan-move-boxes-toggle')));
        await tester.pumpAndSettle();
        final capFinder = find.byKey(
          const ValueKey('plan-node-plan_capmap_cap_cap_finops'),
        );
        final beforePos = tester.getCenter(capFinder);
        await tester.drag(capFinder, const Offset(120, 60));
        await tester.pumpAndSettle();
        final afterPos = tester.getCenter(capFinder);
        expect((afterPos.dx - beforePos.dx).abs(), greaterThan(50));

        // 4. Réinitialiser le layout
        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-reset-layout-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-lane-backdrop-Pilotage FinOps')),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanNestedCanvas gère les 4 styles de courbe (Cubique, Arc, Orthogonal, Droit), la tension et la poignée déplaçable',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1200, 800));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final srcNode = PlanNode(
          id: 'app_src',
          kind: PlanNodeKind.application,
          title: 'App A',
          depth: 1,
          canonicalEntityKey: 'app:a',
        );
        final dstNode = PlanNode(
          id: 'app_dst',
          kind: PlanNodeKind.application,
          title: 'App B',
          depth: 1,
          canonicalEntityKey: 'app:b',
        );
        final root = PlanNode(
          id: 'root',
          kind: PlanNodeKind.enterprise,
          title: 'Entreprise',
          depth: 0,
          children: [srcNode, dstNode],
        );
        final graph = ArchitecturePlanGraph(
          root: root,
          edges: const [
            PlanEdge(
              id: 'edge_ab',
              sourceNodeId: 'app_src',
              targetNodeId: 'app_dst',
              kind: PlanEdgeKind.c4Flow,
              label: 'GET /items',
            ),
          ],
        );
        final transformCtrl = TransformationController();
        addTearDown(transformCtrl.dispose);

        var plan = PlanLayoutPlan.empty;
        String? resetKey;

        Future<void> pumpPlan(PlanLayoutPlan nextPlan) async {
          plan = nextPlan;
          await tester.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: PlanNestedCanvas(
                  graph: graph,
                  focusNode: root,
                  zoomDepth: PlanZoomDepth.l3Applications,
                  minZoomDepth: 1,
                  transformationController: transformCtrl,
                  selectedNodeId: null,
                  selectedEdgeId: 'edge_ab',
                  activeFlow: null,
                  showEdges: true,
                  autoLayout: false,
                  layoutPlan: plan,
                  onZoomDepthChanged: (_) {},
                  onSelectNode: (_) {},
                  onSelectEdge: (_) {},
                  onDrillDownNode: (_) {},
                  onEdgeHandleDragged: (key, delta) {
                    final prev =
                        plan.manualEdgeHandles[key] ??
                        const PlanLayoutOffset(0, 0);
                    plan = plan.copyWith(
                      manualEdgeHandles: {
                        ...plan.manualEdgeHandles,
                        key: PlanLayoutOffset(
                          prev.dx + delta.dx,
                          prev.dy + delta.dy,
                        ),
                      },
                    );
                  },
                  onEdgeHandleReset: (key) => resetKey = key,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
        }

        // La poignée est centrée sur le tracé réellement peint
        void expectHandleOnLine(String reason) {
          final paintFinder = find.byWidgetPredicate(
            (w) =>
                w is CustomPaint &&
                w.painter.runtimeType.toString() == '_PlanEdgesPainter',
          );
          final dynamic painter = tester
              .widget<CustomPaint>(paintFinder)
              .painter;
          final path = painter.edges.single.solidPath as Path;
          final handle = tester
              .renderObject<RenderBox>(paintFinder)
              .globalToLocal(
                tester.getCenter(
                  find.byKey(const ValueKey('plan-edge-handle-edge_ab')),
                ),
              );
          var distance = double.infinity;
          for (final metric in path.computeMetrics()) {
            for (var d = 0.0; d <= metric.length; d++) {
              final gap =
                  (metric.getTangentForOffset(d)!.position - handle).distance;
              if (gap < distance) distance = gap;
            }
          }
          expect(distance, lessThan(1.5), reason: reason);
        }

        for (final style in PlanEdgeCurveStyle.values) {
          await pumpPlan(
            PlanLayoutPlan(
              edgeCurveStyle: style,
              manualEdgeHandles: const {'edge_ab': PlanLayoutOffset(30, -50)},
            ),
          );
          expectHandleOnLine('${style.name} déplacé');
          await pumpPlan(PlanLayoutPlan(edgeCurveStyle: style));
          expectHandleOnLine(style.name);
        }

        // Tous les 4 styles de courbe + tension rendent proprement
        for (final style in PlanEdgeCurveStyle.values) {
          await pumpPlan(
            PlanLayoutPlan(edgeCurveStyle: style, edgeCurvature: 1.5),
          );
          expect(
            find.byKey(const ValueKey('plan-edge-handle-edge_ab')),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }

        // Drag sur la poignée met à jour manualEdgeHandles
        await pumpPlan(PlanLayoutPlan.empty);
        final handleFinder = find.byKey(
          const ValueKey('plan-edge-handle-edge_ab'),
        );
        await tester.drag(handleFinder, const Offset(0, -60));
        await tester.pumpAndSettle();
        expect(plan.manualEdgeHandles['edge_ab'], isNotNull);
        expect(plan.manualEdgeHandles['edge_ab']!.dy, lessThan(-20));

        // Double-clic sur la poignée déclenche la réinitialisation
        await tester.tap(handleFinder);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tap(handleFinder);
        await tester.pumpAndSettle();
        expect(resetKey, 'edge_ab');

        // Aller-retour JSON complet
        final rt = PlanLayoutPlan.fromJson(plan.toJson());
        expect(rt, plan);

        // Mode Épuré (edgeLabelsOnHoverOnly) + Rail Hub Transverse (plan-hub-rail-...)
        await pumpPlan(
          PlanLayoutPlan(
            hubRailEntityKeys: const {'app:b'},
            edgeCurveStyle: PlanEdgeCurveStyle.orthogonal,
            edgeLabelsOnHoverOnly: true,
          ),
        );
        expect(
          find.byKey(const ValueKey('plan-hub-rail-app_dst')),
          findsOneWidget,
        );
        expect(find.text('Rail Bas · Bus'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Rail Hub vertical sur le bord Gauche (avec texte pivoté via RotatedBox)
        await pumpPlan(
          PlanLayoutPlan.empty
              .withHubRailSide('app:b', PlanHubRailSide.left)
              .copyWith(edgeCurveStyle: PlanEdgeCurveStyle.orthogonal),
        );
        expect(
          find.byKey(const ValueKey('plan-hub-rail-app_dst')),
          findsOneWidget,
        );
        expect(find.text('Rail Gauche'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanAiChatPanel ancré à gauche affiche le benchmark des 5 algorithmes, pose les questions VibeAskUserCard et applique l’algorithme choisi en direct',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1600, 1000));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final fakeAi = _FakePlanViewAiService([
          // Tour 1, round 1 : audit_plan_readability
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'c_audit',
                  name: 'audit_plan_readability',
                  arguments: const <String, Object?>{},
                ),
              ],
            ),
          ],
          // Tour 1, round 2 : ask_layout_questions -> VibeAskUserCard
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'c_ask',
                  name: 'ask_layout_questions',
                  arguments: const <String, Object?>{
                    'message':
                        'Audit terminé : 5 algorithmes comparés sur la vue courante.',
                    'questions': <Map<String, Object?>>[
                      <String, Object?>{
                        'id': 'algo_choice',
                        'title': 'Algorithme de mise en page',
                        'type': 'single',
                        'options': <String>[
                          'Bento / POS 16:9',
                          'Radial / Concentrique',
                          'ELK + TALA',
                        ],
                        'defaultOption': 'Bento / POS 16:9',
                      },
                    ],
                  },
                ),
              ],
            ),
          ],
          // Tour 2, round 1 (après validation VibeAskUserCard) : propose_plan_layout bentoPos
          [
            GeminiStreamEvent(
              deltaText: '',
              accumulatedText: '',
              usedContextCache: false,
              isDone: true,
              functionCalls: [
                VibeToolCall(
                  id: 'c_bento',
                  name: 'propose_plan_layout',
                  arguments: const <String, Object?>{
                    'algorithm': 'bentoPos',
                    'lanes': <Map<String, Object?>>[
                      <String, Object?>{
                        'title': 'Pavé FinOps COMEX',
                        'entities': <String>['Pilotage FinOps'],
                      },
                    ],
                    'explanation': 'Vue Bento POS 16:9 appliquée.',
                  },
                ),
              ],
            ),
          ],
          const [
            GeminiStreamEvent(
              deltaText:
                  '{"message": "Disposition Bento / POS 16:9 appliquée en direct."}',
              accumulatedText:
                  '{"message": "Disposition Bento / POS 16:9 appliquée en direct."}',
              usedContextCache: false,
              isDone: true,
            ),
          ],
        ]);

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
          aiService: fakeAi,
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

        // 1. Sélecteur manuel d'algorithme présent dans le menu Disposition
        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();
                expect(
          find.byKey(const ValueKey('plan-algorithm-dropdown')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('plan-algorithm-dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Radial').last);
        await tester.pumpAndSettle();
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('plan-algorithm-dropdown')),
            matching: find.text('Radial'),
          ),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();

        // 2. Ouvrir le panneau latéral Chat Layout IA : rien ne part tout seul,
        // l'audit + questionnaire attend un clic
        await tester.tap(find.byKey(const ValueKey('plan-ai-layout-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-ai-benchmark-card')),
          findsNothing,
        );
        final startAudit = find.byKey(
          const ValueKey('plan-ai-start-guided-btn'),
        );
        await tester.ensureVisible(startAudit);
        await tester.pumpAndSettle();
        await tester.tap(startAudit);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('plan-ai-chat-panel')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-ai-benchmark-card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('plan-ai-ask-user-card-1')),
          findsOneWidget,
        );

        // 3. Tester un algorithme en 1 clic directement depuis la carte Benchmark
        final benchRowFinder = find.byKey(
          const ValueKey('plan-ai-bench-row-orthogonalPlanar'),
        );
        await tester.ensureVisible(benchRowFinder);
        await tester.pumpAndSettle();
        await tester.tap(benchRowFinder);
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<DropdownButton<PlanLayoutAlgorithm>>(
                find.byKey(const ValueKey('plan-algorithm-dropdown')),
              )
              .value,
          PlanLayoutAlgorithm.orthogonalPlanar,
        );
        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();

        // 4. Ignorer / valider avec les recommandations par défaut de la VibeAskUserCard
        final askCard = tester.widget<VibeAskUserCard>(
          find.byKey(const ValueKey('plan-ai-ask-user-card-1')),
        );
        askCard.onSkip();
        await tester.pumpAndSettle();

        // Le layout Bento 16:9 proposé au tour 2 s'applique automatiquement en direct sur le canevas !
        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();
        expect(
          tester
              .widget<DropdownButton<PlanLayoutAlgorithm>>(
                find.byKey(const ValueKey('plan-algorithm-dropdown')),
              )
              .value,
          PlanLayoutAlgorithm.bentoPos,
        );
        await tester.tap(find.byKey(const ValueKey('plan-layout-menu-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('plan-lane-backdrop-Pavé FinOps COMEX')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'PlanAiChatPanel affiche les puces Questions et Actions rapides en Wrap sans coupure et se redimensionne via SpecSplitHandle',
      (WidgetTester tester) async {
        await tester.binding.setSurfaceSize(const Size(1440, 960));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final controller = SpecForgeController(
          store: _MemProjectStore(),
          domainCatalogStore: _MemDomainStore(DomainCatalog.empty),
          aiService: _FakePlanViewAiService(const [
            [
              GeminiStreamEvent(
                deltaText: '{"message": "Audit terminé."}',
                accumulatedText: '{"message": "Audit terminé."}',
                usedContextCache: false,
                isDone: true,
              ),
            ],
          ]),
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

        await tester.tap(find.byKey(const ValueKey('plan-ai-layout-btn')));
        await tester.pumpAndSettle();

        final chatPanelFinder = find.byKey(
          const ValueKey('plan-ai-chat-panel'),
        );
        final canvasFinder = find.byKey(
          const ValueKey('plan-nested-canvas'),
        );
        final inspectorFinder = find.byKey(
          const ValueKey('plan-inspector-panel'),
        );
        final splitHandleFinder = find.byKey(
          const ValueKey('plan-left-split-handle'),
        );
        expect(chatPanelFinder, findsOneWidget);
        expect(canvasFinder, findsOneWidget);
        expect(inspectorFinder, findsOneWidget);
        expect(splitHandleFinder, findsOneWidget);
        expect(
          find.byKey(const ValueKey('plan-right-split-handle')),
          findsOneWidget,
        );
        // L'assistant IA est ancré à gauche du canevas, et l'inspecteur reste à droite
        expect(
          tester.getRect(chatPanelFinder).right,
          lessThanOrEqualTo(tester.getRect(canvasFinder).left),
        );
        expect(
          tester.getRect(inspectorFinder).left,
          greaterThanOrEqualTo(tester.getRect(canvasFinder).right),
        );
        expect(tester.getSize(chatPanelFinder).width, closeTo(404.0, 0.5));

        // Les barres Questions et Actions rapides utilisent toutes deux un Wrap
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('plan-ai-questioning-toolbar')),
            matching: find.byType(Wrap),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('plan-ai-quick-prompts-bar')),
            matching: find.byType(Wrap),
          ),
          findsOneWidget,
        );

        void expectAllChipsInsidePanel() {
          final panelRect = tester.getRect(chatPanelFinder);
          for (final key in const <String>[
            'plan-ai-qlevel-none',
            'plan-ai-qlevel-light',
            'plan-ai-qlevel-balanced',
            'plan-ai-qlevel-thorough',
            'plan-ai-quick-chip-questions-audit',
            'plan-ai-quick-chip-comex-bento',
            'plan-ai-quick-chip-radial-star',
            'plan-ai-quick-chip-clusters-organic',
          ]) {
            final chipRect = tester.getRect(find.byKey(ValueKey<String>(key)));
            expect(
              chipRect.left,
              greaterThanOrEqualTo(panelRect.left),
              reason: '$key déborde à gauche du panneau',
            );
            expect(
              chipRect.right,
              lessThanOrEqualTo(panelRect.right),
              reason: '$key est coupé à droite du panneau',
            );
          }
        }

        // À 404 px, aucune puce (notamment Approfondi et Clusters maillés) n'est coupée
        expectAllChipsInsidePanel();

        // Glisser le split de 140 px vers la droite agrandit le panneau à 544 px
        await tester.drag(splitHandleFinder, const Offset(140, 0));
        await tester.pumpAndSettle();
        expect(tester.getSize(chatPanelFinder).width, closeTo(544.0, 1.0));
        expect(
          controller.panelWidth(SpecForgeController.planAiChatPanelKey),
          closeTo(544.0, 1.0),
        );
        expectAllChipsInsidePanel();

        // Glisser le split fortement vers la gauche borne le panneau à sa largeur minimale (280 px) sans overflow
        await tester.drag(splitHandleFinder, const Offset(-420, 0));
        await tester.pumpAndSettle();
        expect(tester.getSize(chatPanelFinder).width, closeTo(280.0, 1.0));
        expectAllChipsInsidePanel();
        expect(tester.takeException(), isNull);

        // Un double-clic sur la poignée réinitialise la largeur par défaut (404 px)
        final handleCenter = tester.getCenter(splitHandleFinder);
        await tester.tapAt(handleCenter);
        await tester.pump(const Duration(milliseconds: 50));
        await tester.tapAt(handleCenter);
        await tester.pumpAndSettle();
        expect(tester.getSize(chatPanelFinder).width, closeTo(404.0, 0.5));
        expect(
          controller.panelWidth(SpecForgeController.planAiChatPanelKey),
          isNull,
        );
      },
    );
  });
}

class _FakePlanViewAiService implements SpecAiService {
  _FakePlanViewAiService(this._rounds);

  final List<List<GeminiStreamEvent>> _rounds;
  int _idx = 0;

  @override
  Stream<GeminiStreamEvent> streamTurn({
    required SpecForgeStage stage,
    required String prompt,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<Map<String, Object?>>? conversationContents,
    bool enforceJsonResponse = true,
    String? systemInstructionOverride,
    String? staticGuideOverride,
  }) async* {
    final events = _idx < _rounds.length ? _rounds[_idx++] : const [];
    for (final ev in events) {
      yield ev;
    }
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}
