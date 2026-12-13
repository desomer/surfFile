import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryModelDictionaryStore extends ModelDictionaryStore {
  _MemoryModelDictionaryStore() : super(Directory('memory_shell_store'));
  BusinessObjectModelPreferences _prefs =
      BusinessObjectModelPreferences.defaults;
  @override
  Future<BusinessObjectModelPreferences> load() async => _prefs;
  @override
  Future<void> save(BusinessObjectModelPreferences preferences) async {
    _prefs = preferences;
  }
}

class _MemoryCompanyGlossaryStore extends CompanyGlossaryStore {
  _MemoryCompanyGlossaryStore() : super(Directory('memory_shell_store'));
  @override
  Future<CompanyGlossary> loadGlossary() async => CompanyGlossary.empty;
  @override
  Future<void> saveGlossary(CompanyGlossary glossary) async {}
  @override
  Future<List<SpecChatMessage>> loadChatMessages() async => const [];
  @override
  Future<void> saveChatMessages(List<SpecChatMessage> messages) async {}
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore() : super(Directory('memory_shell_store'));
  @override
  Future<DomainCatalog> load() async => DomainCatalog.empty;
  @override
  Future<void> save(DomainCatalog catalog) async {}
}

class _MemorySpecProjectStore extends SpecProjectStore {
  _MemorySpecProjectStore(super.rootDirectory);
  final Map<String, SpecForgeProject> _projects = {};
  String? _lastId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    project.validate();
    _projects[project.id] = project;
    _lastId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in _projects.values)
      SpecProjectSummary(
        id: p.id,
        name: p.name,
        initialIdea: p.initialIdea,
        currentStage: p.currentStage,
        updatedAt: p.updatedAt,
        objectCount: p.businessObjects.length,
        ruleCount: p.businessRules.length,
      ),
  ];

  @override
  Future<String?> getLastActiveProjectId() async => _lastId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastId = projectId;
  }
}

SpecForgeProject _buildProjectWithShells() {
  final base = SpecForgeProject.fromIdea(
    id: 'proj_budget',
    name: 'Gestion Budget IT',
    idea: 'Suivi des engagements et dépenses IT',
  );
  final mainShell = UxShellSpec.fromPattern(
    id: 'shell_principal',
    name: 'Cadre principal',
    description: 'Rail de navigation et barre supérieure avec recherche globale',
    pattern: UxShellPattern.navigationRail,
    hasAppBar: true,
    hasBreadcrumbs: true,
    hasGlobalSearch: true,
  );
  return base.copyWith(
    uxSpec: UxForgeSpec(
      currentStage: UxForgeStage.appShell,
      navigation: UxNavigationSpec(
        shellPattern: UxShellPattern.navigationRail,
        hasAppBar: true,
        hasBreadcrumbs: true,
        hasGlobalSearch: true,
        homeRouteId: 'route_dashboard',
        rootShellId: 'shell_principal',
        shells: [mainShell],
        routes: [
          UxRouteNode(
            id: 'route_dashboard',
            path: '/',
            title: 'Tableau de bord',
            iconName: 'dashboard_outlined',
            shellId: 'shell_principal',
            showInPrimaryNav: true,
          ),
          UxRouteNode(
            id: 'route_engagements',
            path: '/engagements',
            title: 'Engagements IT',
            iconName: 'receipt_long_outlined',
            shellId: 'shell_principal',
            showInPrimaryNav: true,
          ),
          UxRouteNode(
            id: 'route_derogation',
            path: '/engagements/derogation',
            title: 'Dérogation',
            pageType: EditorPageType.sideSheet,
            parentRouteId: 'route_engagements',
            showInPrimaryNav: false,
          ),
        ],
      ),
      screens: [
        UxScreenSpec(
          id: 'scr_dashboard',
          code: 'SCR-001',
          name: 'Tableau de bord',
          routeId: 'route_dashboard',
          pattern: UxScreenPattern.dashboard,
        ),
        UxScreenSpec(
          id: 'scr_engagements',
          code: 'SCR-002',
          name: 'Engagements & Dépenses',
          routeId: 'route_engagements',
          pattern: UxScreenPattern.masterDetail,
        ),
      ],
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Étape UX Cadre applicatif (UxForgeStage.appShell & UxShellSpec)', () {
    test('positionne appShell en étape 3 entre Navigation et Écrans en français', () {
      expect(UxForgeStage.values.length, 6);
      expect(UxForgeStage.iaNavigation.stepNumber, 2);
      expect(UxForgeStage.iaNavigation.next, UxForgeStage.appShell);
      expect(UxForgeStage.appShell.stepNumber, 3);
      expect(UxForgeStage.appShell.shortLabel, 'Cadre applicatif');
      expect(UxForgeStage.appShell.title, 'Cadre applicatif');
      expect(UxForgeStage.appShell.agentSubtitle, isNot(contains('thème')));
      expect(UxForgeStage.appShell.next, UxForgeStage.screenBlueprints);
      expect(UxForgeStage.screenBlueprints.stepNumber, 4);
      expect(UxForgeStage.documentBlueprints.stepNumber, 5);
      expect(UxForgeStage.uxReviewExport.stepNumber, 6);

      expect(UxForgeStage.fromJson(3), UxForgeStage.appShell);
      expect(UxForgeStage.fromJson('shell'), UxForgeStage.appShell);
      expect(UxForgeStage.fromJson('cadre_applicatif'), UxForgeStage.appShell);
      expect(UxForgeStage.fromJson('appShell'), UxForgeStage.appShell);
      expect(UxForgeStage.fromJson('4'), UxForgeStage.screenBlueprints);
    });

    test('UxShellSpec round-trip JSON et conversion SuperDesigner (EditorShellConfig + ScaffoldPageConfig)', () {
      final shell = UxShellSpec.fromPattern(
        id: 'shell_principal',
        name: 'Cadre principal',
        description: 'Espace métier',
        pattern: UxShellPattern.sidebar,
        hasGlobalSearch: true,
      ).copyWith(
        hasSidebarEnd: true,
        sidebarEndWidth: 300,
        hasFloatingActionButton: true,
      );

      final decoded = UxShellSpec.fromJson(shell.toJson());
      expect(decoded, equals(shell));

      final editorShell = shell.toEditorShellConfig();
      expect(editorShell.id, 'shell_principal');
      expect(editorShell.name, 'Cadre principal');

      final scaffold = shell.toBaseScaffoldPageConfig();
      expect(scaffold.isEnabled(ScaffoldPageRegion.appBar), isTrue);
      expect(scaffold.isEnabled(ScaffoldPageRegion.sidebarStart), isTrue);
      expect(scaffold.isEnabled(ScaffoldPageRegion.sidebarEnd), isTrue);
      expect(scaffold.isEnabled(ScaffoldPageRegion.floatingActionButton), isTrue);
      expect(scaffold.sidebarStartWidth, 240.0);
      expect(scaffold.sidebarEndWidth, 300.0);
      expect(scaffold.headerSpan, ScaffoldHeaderSpan.contentOnly);
      expect(scaffold.responsiveSidebarToDrawer, isTrue);
      expect(
        scaffold.slotsOf(ScaffoldPageRegion.body),
        const [EditorPageGraph.outletSlotId],
      );
    });

    test('UxPatchApplier gère shells, rootShellId, routeShellAssignments et removeShellIds', () {
      final base = SpecForgeProject.fromIdea(
        id: 'proj_patch',
        name: 'App Patch',
        idea: 'Test patch shell',
      ).copyWith(
        uxSpec: UxForgeSpec(
          navigation: UxNavigationSpec(
            routes: [
              UxRouteNode(id: 'route_home', path: '/', title: 'Accueil'),
              UxRouteNode(id: 'route_list', path: '/items', title: 'Éléments'),
              UxRouteNode(
                id: 'route_modal',
                path: '/items/new',
                title: 'Nouveau',
                pageType: EditorPageType.dialog,
              ),
            ],
          ),
        ),
      );

      final applied = UxPatchApplier.apply(
        base,
        uxPatch: <String, Object?>{
          'navigation': <String, Object?>{
            'rootShellId': 'shell_main',
            'shells': [
              <String, Object?>{
                'id': 'shell_main',
                'name': 'Cadre principal',
                'pattern': 'navigationRail',
                'hasAppBar': true,
                'hasSidebarStart': true,
                'sidebarStartWidth': 80,
                'hasGlobalSearch': true,
                'responsiveSidebarToDrawer': true,
              },
            ],
            'routeShellAssignments': <String, Object?>{
              'route_home': 'shell_main',
              'route_list': 'shell_main',
              'route_modal': 'shell_main',
            },
          },
        },
      );

      final nav = applied.project.uxSpec.navigation;
      expect(applied.summary, isNot(contains('thème')));
      expect(applied.summary, contains('navigation (3 route(s), 1 cadre(s))'));
      expect(nav.shells, hasLength(1));
      expect(nav.shells.single.id, 'shell_main');
      expect(nav.rootShellId, 'shell_main');
      expect(nav.hasGlobalSearch, isTrue);
      expect(nav.findRoute('route_home')!.shellId, 'shell_main');
      expect(nav.findRoute('route_list')!.shellId, 'shell_main');
      // Les routes modales ne sont jamais rattachées à un shell (invariant SuperDesigner).
      expect(nav.findRoute('route_modal')!.shellId, isEmpty);

      final removed = UxPatchApplier.apply(
        applied.project,
        uxPatch: const <String, Object?>{
          'removeShellIds': ['shell_main'],
        },
      );
      expect(removed.project.uxSpec.navigation.shells, isEmpty);
      expect(removed.project.uxSpec.navigation.rootShellId, isEmpty);
      expect(
        removed.project.uxSpec.navigation.findRoute('route_list')!.shellId,
        isEmpty,
      );
    });

    test('UxCoherenceAnalyzer détecte les anomalies de shell (COH-UX-SHL-001 / COH-UX-SHL-002)', () {
      final project = _buildProjectWithShells();
      final broken = project.copyWith(
        uxSpec: project.uxSpec.copyWith(
          navigation: project.uxSpec.navigation.copyWith(
            rootShellId: 'shell_inexistant',
            shells: [
              const UxShellSpec(
                id: 'shell_vide',
                name: 'Cadre sans navigation',
                pattern: UxShellPattern.navigationRail,
                hasAppBar: false,
                hasSidebarStart: false,
                hasBottomNavigationBar: false,
                hasDrawer: false,
              ),
            ],
            routes: [
              UxRouteNode(
                id: 'route_dashboard',
                path: '/',
                title: 'Accueil',
                shellId: 'shell_fantome',
              ),
            ],
          ),
        ),
      );

      final issues = UxCoherenceAnalyzer.analyze(broken);
      final shellIssues = issues
          .where((i) => i.stage == UxForgeStage.appShell)
          .toList();
      expect(
        shellIssues.map((i) => i.code),
        containsAll(['COH-UX-SHL-001', 'COH-UX-SHL-002']),
      );
    });

    test('SpecSuperDesignerExporter génère un EditorPageCatalog et ScaffoldPageConfig natifs SuperDesigner', () {
      final project = _buildProjectWithShells();
      final built = SpecSuperDesignerExporter.buildInitialAppearance(project);
      final catalog = built.pageCatalog;

      expect(catalog.shells, hasLength(1));
      expect(catalog.shells.single.id, 'shell_principal');
      expect(catalog.shells.single.name, 'Cadre principal');
      expect(catalog.rootShellId, 'shell_principal');

      // Vérifie le composant Scaffold du shell avec scaffold:outlet, appBar et NavigationRail.
      final shellComp = built.components['shell_principal'];
      expect(shellComp, isA<ScaffoldPageConfig>());
      final shellScaffold = shellComp as ScaffoldPageConfig;
      expect(
        shellScaffold.slotsOf(ScaffoldPageRegion.body),
        const [EditorPageGraph.outletSlotId],
      );
      expect(shellScaffold.isEnabled(ScaffoldPageRegion.appBar), isTrue);
      expect(shellScaffold.isEnabled(ScaffoldPageRegion.sidebarStart), isTrue);
      expect(shellScaffold.sidebarStartWidth, 80.0);
      expect(shellScaffold.responsiveSidebarToDrawer, isTrue);

      final railSlotId =
          shellScaffold.slotsOf(ScaffoldPageRegion.sidebarStart).single;
      expect(shellScaffold.slotTypeOf(railSlotId), 'registry:NavigationRail');
      final railConfig = built.components[railSlotId] as NativeComponentConfig;
      expect(railConfig.slotsOf('destinations'), hasLength(2));

      // Les pages standard rattachées au shell sont directement des SuperLayoutConfig (sans Scaffold dupliqué).
      final engPage = catalog.pages.firstWhere((p) => p.path == '/engagements');
      expect(engPage.shellId, 'shell_principal');
      expect(built.components[engPage.id], isA<SuperLayoutConfig>());

      // Les pages modales (sideSheet) ne portent jamais de shellId.
      final modalPage = catalog.pages.firstWhere(
        (p) => p.path == '/engagements/derogation',
      );
      expect(modalPage.pageType, EditorPageType.sideSheet);
      expect(modalPage.shellId, isNull);

      // Le prompt, DESIGN.md et le Markdown mentionnent bien les cadres partagés.
      expect(
        UxSuperDesignerPromptExporter.export(project),
        contains('shell_principal'),
      );
      expect(UxDesignMdExporter.export(project), contains('shell_principal'));
      expect(UxMarkdownExporter.export(project), contains('shell_principal'));
    });

    test('UxSuperDesignerPreviewService.prepareShellSession provisionne le sandbox avec les shells', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final channels = [
        const MethodChannel('com.alexmercerind/flutter_acrylic'),
        WindowTransparency.channel,
      ];
      for (final ch in channels) {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ch, (_) async => null);
      }
      final tempDir = await Directory.systemTemp.createTemp('ux_shell_preview_');
      addTearDown(() async {
        for (final ch in channels) {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(ch, null);
        }
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final project = _buildProjectWithShells();
      final session = await UxSuperDesignerPreviewService.prepareShellSession(
        workspaceRoot: tempDir,
        project: project,
        shell: project.uxSpec.navigation.shells.single,
      );
      final appStore = SandboxedApplicationStore.appearanceStoreFor(
        session.applicationDirectory,
      );
      final loaded = await appStore.load();
      expect(loaded.pageCatalog.shells, hasLength(1));
      expect(loaded.pageCatalog.rootShellId, 'shell_principal');
      expect(loaded.components['shell_principal'], isA<ScaffoldPageConfig>());
    });

    testWidgets('UxShellEditorView permet d’initialiser, configurer les régions et rattacher des routes', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final store = _MemorySpecProjectStore(Directory('memory_shell_widget'));
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(),
      );
      addTearDown(controller.dispose);

      final initial = SpecForgeProject.fromIdea(
        id: 'proj_ui_shell',
        name: 'App UI Shell',
        idea: 'Test UI',
      ).copyWith(
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.appShell,
          navigation: UxNavigationSpec(
            routes: [
              UxRouteNode(id: 'r_home', path: '/', title: 'Accueil'),
              UxRouteNode(id: 'r_list', path: '/dossiers', title: 'Dossiers'),
            ],
          ),
        ),
      );
      await store.saveProject(initial);
      await controller.openProject(initial.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UxShellEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // La carte Identité visuelle Material 3 & DESIGN.md est retirée de l'étape Cadre applicatif.
      expect(find.text('Cadre applicatif'), findsOneWidget);
      expect(find.text('Cadre applicatif & Thème'), findsNothing);
      expect(
        find.byKey(const ValueKey('ux-shell-visual-theme-card')),
        findsNothing,
      );
      expect(
        find.text('Identité visuelle Material 3 & DESIGN.md'),
        findsNothing,
      );

      // Aucun shell initialement -> bouton d'initialisation visible.
      expect(find.byKey(const ValueKey('ux-seed-shell-btn')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('ux-seed-shell-btn')));
      await tester.pumpAndSettle();

      final navAfterSeed = controller.project!.uxSpec.navigation;
      expect(navAfterSeed.shells, hasLength(1));
      expect(navAfterSeed.rootShellId, navAfterSeed.shells.single.id);
      expect(
        navAfterSeed.findRoute('r_list')!.shellId,
        navAfterSeed.shells.single.id,
      );

      // Active la région panneau droit (sidebarEnd).
      final sidebarEndChip = find.byKey(
        const ValueKey('ux-shell-region-sidebarEnd'),
      );
      await tester.ensureVisible(sidebarEndChip);
      await tester.pumpAndSettle();
      await tester.tap(sidebarEndChip);
      await tester.pumpAndSettle();
      expect(
        controller.project!.uxSpec.navigation.shells.single.hasSidebarEnd,
        isTrue,
      );

      // Détache la route /dossiers du cadre.
      final routeChip = find.byKey(
        const ValueKey('ux-shell-route-chip-r_list'),
      );
      await tester.ensureVisible(routeChip);
      await tester.pumpAndSettle();
      await tester.tap(routeChip);
      await tester.pumpAndSettle();
      expect(
        controller.project!.uxSpec.navigation.findRoute('r_list')!.shellId,
        isEmpty,
      );
    });

    testWidgets('UxScreensEditorView affiche et permet de sélectionner le cadre applicatif d’un écran', (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final store = _MemorySpecProjectStore(Directory('memory_screen_shell'));
      final controller = SpecForgeController(
        store: store,
        glossaryStore: _MemoryCompanyGlossaryStore(),
        modelDictionaryStore: _MemoryModelDictionaryStore(),
        domainCatalogStore: _MemoryDomainCatalogStore(),
      );
      addTearDown(controller.dispose);

      final secondShell = UxShellSpec.fromPattern(
        id: 'shell_admin',
        name: 'Cadre Administration',
        pattern: UxShellPattern.sidebar,
      );
      final base = _buildProjectWithShells();
      final seeded = base.copyWith(
        uxSpec: base.uxSpec.copyWith(
          currentStage: UxForgeStage.screenBlueprints,
          navigation: base.uxSpec.navigation.copyWith(
            shells: [...base.uxSpec.navigation.shells, secondShell],
          ),
        ),
      );
      await store.saveProject(seeded);
      await controller.openProject(seeded.id);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UxScreensEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Le sélecteur de cadre applicatif est visible dans l'en-tête de SCR-001.
      final selector = find.byKey(
        const ValueKey('ux-screen-shell-selector-scr_dashboard'),
      );
      expect(selector, findsOneWidget);
      expect(find.text('Cadre : Cadre principal'), findsOneWidget);

      // Changement du cadre directement depuis l'écran -> met à jour route_dashboard.shellId.
      await tester.tap(selector);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cadre Administration (Barre latérale)'));
      await tester.pumpAndSettle();

      expect(
        controller.project!.uxSpec.navigation
            .findRoute('route_dashboard')!
            .shellId,
        'shell_admin',
      );
      expect(find.text('Cadre : Cadre Administration'), findsOneWidget);

      // Vérifie également les exports Markdown et Prompt SuperDesigner par écran.
      final updatedProject = controller.project!;
      final md = UxMarkdownExporter.export(updatedProject);
      expect(md, contains('| ID | Chemin | Titre | Type de page | Cadre (Shell) |'));
      expect(md, contains('- **Cadre applicatif (Shell)** : Cadre Administration (`shell_admin`)'));
      final prompt = UxSuperDesignerPromptExporter.export(updatedProject);
      expect(prompt, contains('**Cadre applicatif** : `shell_admin` (**Cadre Administration**'));
      expect(prompt, contains('scaffold:outlet'));
    });

    test('SpecBridge transmet les détails SuperScaffold du shell au moteur et au prompt Vibe IA', () async {
      final shellEntry = SpecBridgeShellEntry(
        id: 'shell_principal',
        name: 'Cadre principal',
        pattern: 'sidebar',
        isRootShell: true,
        hasAppBar: true,
        hasBreadcrumbs: true,
        hasGlobalSearch: true,
        hasSidebarStart: true,
        sidebarStartWidth: 240,
        headerSpan: 'contentOnly',
        responsiveSidebarToDrawer: true,
      );
      expect(SpecBridgeShellEntry.fromJson(shellEntry.toJson()), shellEntry);

      final pageSpec = SpecBridgePageSpec(
        pageId: 'page_engagements',
        slug: 'engagements',
        name: 'Engagements IT',
        technicalName: 'EngagementsPage',
        routePath: '/engagements',
        shellId: 'shell_principal',
        pattern: 'masterDetail',
        specMarkdown: '# Engagements',
      );
      final manifest = SpecBridgeManifest(
        domainId: 'dom_1',
        domainCode: 'budget_it',
        domainName: 'Budget IT',
        generatedAt: DateTime.utc(2026, 12, 6),
        shells: [shellEntry],
        pages: [pageSpec.toRef()],
      );
      final bundle = SpecBridgeBundle(
        manifest: manifest,
        repositories: const <String, SpecBridgeRepositorySpec>{},
        pages: [pageSpec],
      );
      final controller = SpecBridgeSessionController();
      await controller.setLoadedBundle(
        directory: Directory('memory_bridge'),
        bundle: bundle,
        persistLink: false,
      );
      final vibeContext = controller.buildVibeContextForPage(pageSpec);

      expect(vibeContext, contains('Cadre principal'));
      expect(vibeContext, contains('sidebarStartWidth `240px`'));
      expect(vibeContext, contains('headerSpan `contentOnly`'));
      expect(vibeContext, contains('scaffold:outlet'));
      expect(vibeContext, contains('"type": "layout"'));
    });

    test('Étape UX 3 exclut l’identité visuelle des prompts IA, du contexte compact et des actions rapides', () {
      final project = _buildProjectWithShells();

      final agent = UxStageAgent.forStage(UxForgeStage.appShell);
      expect(agent.systemInstruction, isNot(contains('Cadre applicatif & Thème')));
      expect(agent.patchSchemaGuide, isNot(contains('"visualTheme"')));
      expect(agent.patchSchemaGuide, isNot(contains('accentHex')));

      final kickoff = UxPromptBuilder.buildStageKickoffPrompt(
        project,
        UxForgeStage.appShell,
      );
      expect(kickoff, contains('Cadre applicatif'));
      expect(kickoff, isNot(contains('Cadre applicatif & Thème')));
      expect(kickoff, isNot(contains('Material 3')));

      final compactNav =
          project.uxSpec.toCompactContextJson(UxForgeStage.appShell)['navigation']
              as Map<String, Object?>;
      expect(compactNav.containsKey('visualTheme'), isFalse);

      final actions = buildUxStageQuickActions(
        project: project,
        stage: UxForgeStage.appShell,
        onSendPrompt: (_) {},
      );
      expect(
        actions.map((a) => a.id),
        isNot(contains('ux-chat-appShell-theme-action')),
      );
      for (final action in actions) {
        expect(action.label.toLowerCase(), isNot(contains('thème')));
      }
    });
  });
}
