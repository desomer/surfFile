import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_designer/super_designer.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

SpecForgeProject _buildSampleUxProject() {
  final orderObj = BusinessObjectSpec(
    id: 'obj_order',
    name: 'Commande',
    technicalName: 'Order',
    aggregateRoot: true,
    attributes: [
      BusinessAttribute(
        id: 'attr_ref',
        name: 'reference',
        type: BusinessAttributeType.string,
        required: true,
        description: 'Référence commande',
      ),
      BusinessAttribute(
        id: 'attr_amount',
        name: 'totalHt',
        type: BusinessAttributeType.number,
        required: true,
        description: 'Total HT',
      ),
    ],
  );
  final customerObj = BusinessObjectSpec(
    id: 'obj_customer',
    name: 'Client',
    technicalName: 'Customer',
    aggregateRoot: true,
    attributes: [
      BusinessAttribute(
        id: 'attr_cname',
        name: 'companyName',
        type: BusinessAttributeType.string,
        required: true,
      ),
    ],
  );

  final uxSpec = UxForgeSpec(
    currentStage: UxForgeStage.screenBlueprints,
    navigation: UxNavigationSpec(
      homeRouteId: 'route_home',
      routes: [
        UxRouteNode(
          id: 'route_home',
          path: '/',
          title: 'Accueil',
        ),
        UxRouteNode(
          id: 'route_orders',
          path: '/commandes',
          title: 'Commandes B2B',
        ),
      ],
    ),
    screens: [
      UxScreenSpec(
        id: 'scr_home',
        code: 'SCR-001',
        name: 'Tableau de bord',
        routeId: 'route_home',
        pattern: UxScreenPattern.dashboard,
        primaryObjectId: 'obj_customer',
      ),
      UxScreenSpec(
        id: 'scr_orders',
        code: 'SCR-002',
        name: 'Explorateur des commandes',
        routeId: 'route_orders',
        pattern: UxScreenPattern.masterDetail,
        primaryObjectId: 'obj_order',
      ),
    ],
  );

  return SpecForgeProject(
    id: 'proj_b2b',
    name: 'Portail B2B',
    initialIdea: 'Gestion des commandes B2B',
    createdAt: DateTime.utc(2026, 12, 5),
    updatedAt: DateTime.utc(2026, 12, 5),
    businessObjects: [orderObj, customerObj],
    uxSpec: uxSpec,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final channels = [
    const MethodChannel('com.alexmercerind/flutter_acrylic'),
    WindowTransparency.channel,
  ];
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'super_container_layout.active_application.v1': r'C:\standalone\user_app',
    });
    tempDir = await Directory.systemTemp.createTemp('ux_sd_preview_test_');
    for (final channel in channels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => null);
    }
  });

  tearDown(() async {
    for (final channel in channels) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    }
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test(
    'exportSavedPreview copies edited screens, A4 documents and repositories without rebuilding',
    () async {
      final baseProject = _buildSampleUxProject();
      final project = baseProject.copyWith(
        uxSpec: baseProject.uxSpec.copyWith(
          documents: [
            UxDocumentSpec(
              id: 'doc_invoice',
              code: 'DOC-001',
              name: 'Facture',
              primaryObjectId: 'obj_order',
              defaultFileName: 'facture.pdf',
            ),
          ],
        ),
      );
      final session = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: project.uxSpec.screens.last,
      );
      final source = session.applicationDirectory;
      final store = SandboxedApplicationStore.appearanceStoreFor(source);
      final initial = await store.load();
      final docPage = initial.pageCatalog.pages.singleWhere(
        (page) => page.pageType == EditorPageType.a4Document,
      );
      final screenPage = initial.pageCatalog.pages.singleWhere(
        (page) => page.path == '/commandes',
      );
      final screenSlice = await store.loadPage(screenPage.id);
      final docSlice = await store.loadPage(docPage.id);
      final document = docSlice.components[docPage.id]! as A4PageConfig;
      await store.save(
        screenSlice
            .mergeInto(docSlice.mergeInto(initial.copyWith(mode: ThemeMode.dark)))
            .withStyle(screenPage.id, const ContainerStyle(padding: 23))
            .withComponent(
              docPage.id,
              document.copyWith(defaultFileName: 'facture-retouchee.pdf'),
            ),
      );
      const addedRepoId = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
      final sourceRepos = SandboxedApplicationStore.repositoryStoreFor(source);
      try {
        await sourceRepos.createWithId(
          'retouches',
          id: addedRepoId,
          initialDocument: {'status': 'validé'},
        );
      } finally {
        sourceRepos.dispose();
      }

      final sep = Platform.pathSeparator;
      final target = Directory('${tempDir.path}${sep}Handoff UX');
      Future<Directory> exportTo(Directory directory) =>
          UxSuperDesignerPreviewService.exportSavedPreview(
            workspaceRoot: tempDir,
            project: project,
            exportDirectory: directory,
          );

      final exported = await exportTo(target);
      expect(exported.path, '${target.path}${sep}super_designer_app');
      expect(
        await File('${target.path}${sep}specification_ux.md').exists(),
        isFalse,
      );
      await expectLater(exportTo(target), throwsA(isA<FileSystemException>()));
      await expectLater(
        exportTo(Directory('${source.path}${sep}nested')),
        throwsA(isA<FileSystemException>()),
      );
      expect(await Directory('${source.path}${sep}nested').exists(), isFalse);

      final moved = await exported.rename('${tempDir.path}${sep}Moved handoff');
      final copyStore = SandboxedApplicationStore.appearanceStoreFor(moved);
      final copyAppearance = await copyStore.load();
      expect(copyAppearance.mode, ThemeMode.dark);
      expect(copyAppearance.pageCatalog, initial.pageCatalog);
      final copiedScreen = await copyStore.loadPage(screenPage.id);
      expect(
        copiedScreen.mergeInto(copyAppearance).styles[screenPage.id]?.padding,
        23,
      );
      final copiedDoc =
          (await copyStore.loadPage(docPage.id)).components[docPage.id]!
              as A4PageConfig;
      expect(copiedDoc.defaultFileName, 'facture-retouchee.pdf');

      final copyRepos = SandboxedApplicationStore.repositoryStoreFor(moved);
      try {
        expect(await copyRepos.readDocument(addedRepoId), {'status': 'validé'});
      } finally {
        copyRepos.dispose();
      }
      final inspection = await session.applicationStore.inspectDirectory(moved);
      final bridge = inspection.manifest!.resolveSpecBridgeDirectory(moved)!;
      expect(bridge.parent.path, moved.path);
      final bundle = await const SpecBridgeFolderStore().loadBundle(bridge);
      expect(bundle.manifest, session.specBridgeBundle.manifest);
      expect(
        await session.applicationStore.loadActiveApplicationPath(),
        source.path,
      );
    },
  );

  test('exportSavedPreview does not generate a missing preview', () async {
    final target = Directory('${tempDir.path}${Platform.pathSeparator}export');
    await expectLater(
      UxSuperDesignerPreviewService.exportSavedPreview(
        workspaceRoot: tempDir,
        project: _buildSampleUxProject(),
        exportDirectory: target,
      ),
      throwsA(
        isA<FileSystemException>().having(
          (error) => error.message,
          'message',
          contains('Aucune maquette enregistrée'),
        ),
      ),
    );
    expect(await target.exists(), isFalse);
  });

  test(
    'UxSuperDesignerPreviewService provisions flat project sandbox, preserves edits, and regenerates on demand',
    () async {
      final project = _buildSampleUxProject();
      final ordersScreen = project.uxSpec.screens.last;

      // 1. First prepare -> opens on /commandes, creates flat sandbox exports/ux_preview/<project>
      final session1 = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: ordersScreen,
      );
      expect(session1.wasExistingSandbox, isFalse);
      expect(session1.initialLocation, '/commandes');
      expect(
        session1.applicationDirectory.path,
        endsWith('${Platform.pathSeparator}proj-b2b'),
      );

      // Standalone SuperDesigner active app preference was untouched!
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getString('super_container_layout.active_application.v1'),
        r'C:\standalone\user_app',
      );

      final repoStore = SandboxedApplicationStore.repositoryStoreFor(
        session1.applicationDirectory,
      );
      final catalog = await repoStore.catalog();
      expect(
        catalog.map((e) => e.name).toSet(),
        containsAll(['order', 'customer']),
      );
      final orderRepoId = catalog.firstWhere((e) => e.name == 'order').id;
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(orderRepoId), isTrue);

      // Appearance bindings were rewritten to the 32-hex ID (no raw 'order' repositoryId left)
      final appStore = SandboxedApplicationStore.appearanceStoreFor(
        session1.applicationDirectory,
      );
      final loadedApp = await appStore.load();
      await appStore.loadPage('page_route_orders');
      // Customize the persisted appearance to simulate user edits inside SuperDesigner
      final customized = loadedApp.copyWith(mode: ThemeMode.dark);
      await appStore.save(customized);
      repoStore.dispose();

      // 2. Reopen without regenerate -> preserves user's dark mode customization
      final session2 = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: ordersScreen,
      );
      expect(session2.wasExistingSandbox, isTrue);
      final reloadedStore = SandboxedApplicationStore.appearanceStoreFor(
        session2.applicationDirectory,
      );
      expect((await reloadedStore.load()).mode, ThemeMode.dark);

      // 3. Explicit regenerate -> restores theme & blueprint from UX spec
      final session3 = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: ordersScreen,
        regenerate: true,
      );
      expect(session3.wasExistingSandbox, isFalse);
      final regeneratedStore = SandboxedApplicationStore.appearanceStoreFor(
        session3.applicationDirectory,
      );
      expect((await regeneratedStore.load()).mode, ThemeMode.system);
    },
  );

  testWidgets(
    'UxScreensEditorView preview button opens SuperDesignerApp modal and closes cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> pumpReal(
        Future<void> Function() action, {
        bool Function()? until,
      }) async {
        await tester.runAsync(() async {
          await action();
          final elapsed = Stopwatch()..start();
          const step = Duration(milliseconds: 40);
          await tester.pump(step);
          while (until != null &&
              !until() &&
              elapsed.elapsed < const Duration(seconds: 15)) {
            await Future<void>.delayed(step);
            await tester.pump(step);
          }
        });
        if (until != null) {
          expect(
            until(),
            isTrue,
            reason: 'La transition de maquette attendue n’est pas terminée.',
          );
        }
      }

      final wsDir = Directory('${tempDir.path}${Platform.pathSeparator}ws');
      final store = SpecProjectStore(wsDir);
      final controller = SpecForgeController(
        store: store,
        enableAutoSearchIndex: false,
      );
      addTearDown(controller.dispose);

      final project = _buildSampleUxProject();
      await tester.runAsync(() => store.saveProject(project));
      await tester.runAsync(() => controller.openProject(project.id));
      controller.focusUxItem(screenId: 'scr_orders');

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UxScreensEditorView(controller: controller),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final previewBtn = find.byKey(
        const ValueKey('ux-preview-super-designer-btn'),
      );
      expect(previewBtn, findsOneWidget);
      expect(find.text('Maquette'), findsOneWidget);

      // Open modal preview
      final annotationSurface = find.byType(EditorPageAnnotationSurface);
      final pageLoading = find.descendant(
        of: annotationSurface,
        matching: find.byType(CircularProgressIndicator),
      );
      await pumpReal(
        () => tester.tap(previewBtn),
        until: () =>
            annotationSurface.evaluate().isNotEmpty &&
            pageLoading.evaluate().isEmpty,
      );
      expect(
        find.descendant(
          of: annotationSurface,
          matching: find.text('Réinitialiser les paramètres'),
        ),
        findsNothing,
      );

      expect(
        find.byKey(const ValueKey('ux-super-designer-preview-dialog')),
        findsOneWidget,
      );
      expect(find.byType(SuperDesignerApp), findsOneWidget);
      final previewApp = tester.widget<SuperApp>(find.byType(SuperApp));
      expect(previewApp.enablePageAnnotations, isTrue);
      expect(find.byType(EditorPageAnnotationSurface), findsOneWidget);
      final pageSize = tester.getSize(find.byType(EditorPageAnnotationSurface));
      expect(pageSize.height, lessThan(900));
      expect(pageSize.width, lessThan(1440));
      final annotations = EditorPageAnnotationsScope.maybeOf(
        tester.element(find.byType(EditorPageAnnotationSurface)),
      )!;
      await pumpReal(() async {
        final capture = annotations.capture();
        await tester.pump();
        final attachment = await capture;
        final codec = await ui.instantiateImageCodec(attachment.bytes);
        try {
          final image = (await codec.getNextFrame()).image;
          try {
            expect(image.width, pageSize.width.ceil());
            expect(image.height, pageSize.height.ceil());
          } finally {
            image.dispose();
          }
        } finally {
          codec.dispose();
        }
      });
      // Embedded mode hides global application switcher button
      expect(
        find.byKey(const ValueKey('appearance-applications')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ux-preview-scope-selector')),
        findsNothing,
      );

      // Close modal cleanly (flushes session)
      final previewDialog = find.byKey(
        const ValueKey('ux-super-designer-preview-dialog'),
      );
      await pumpReal(
        () => tester.tap(find.byKey(const ValueKey('ux-preview-close-btn'))),
        until: () => previewDialog.evaluate().isEmpty,
      );
      expect(previewDialog, findsNothing);
    },
  );

  testWidgets(
    'Wizard UX includes Documents stage after Screens, persists UxDocumentSpec, and opens A4 SuperDesigner preview',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> pumpReal(Future<void> Function() action) async {
        await tester.runAsync(() async {
          await action();
          for (var i = 0; i < 20; i++) {
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 40));
          }
        });
        await tester.pumpAndSettle();
      }

      // Verify stage order: screenBlueprints (3) -> documentBlueprints (4) -> uxReviewExport (5)
      expect(UxForgeStage.screenBlueprints.next, UxForgeStage.documentBlueprints);
      expect(UxForgeStage.documentBlueprints.next, UxForgeStage.uxReviewExport);
      expect(UxForgeStage.documentBlueprints.shortLabel, 'Documents');

      final wsDir = Directory('${tempDir.path}${Platform.pathSeparator}ws_doc');
      final store = SpecProjectStore(wsDir);
      final controller = SpecForgeController(store: store);
      addTearDown(controller.dispose);

      final baseProject = _buildSampleUxProject();
      final invoiceDoc = UxDocumentSpec(
        id: 'doc_invoice',
        code: 'DOC-001',
        name: 'Facture client A4',
        purpose: 'Facture fiscale PDF',
        orientation: UxDocumentOrientation.landscape,
        defaultFileName: 'facture_b2b.pdf',
        primaryObjectId: 'obj_order',
      );
      final patched = UxPatchApplier.apply(
        baseProject,
        uxPatch: <String, Object?>{
          'documents': <Object?>[invoiceDoc.toJson()],
        },
      );
      final projectWithDoc = patched.project.copyWith(
        uxSpec: patched.project.uxSpec.copyWith(
          currentStage: UxForgeStage.documentBlueprints,
        ),
      );

      // Save & reload through SpecProjectStore
      await tester.runAsync(() => store.saveProject(projectWithDoc));
      await tester.runAsync(() => controller.openProject(projectWithDoc.id));
      expect(controller.project!.uxSpec.documents.length, 1);
      expect(
        controller.project!.uxSpec.documents.single.orientation,
        UxDocumentOrientation.landscape,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                UxWizardStepper(
                  project: controller.project!,
                  onSelectStage: controller.goToUxStage,
                ),
                Expanded(
                  child: UxDocumentsEditorView(controller: controller),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-step-tile-documentBlueprints')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('ux-documents-editor-view')),
        findsOneWidget,
      );
      expect(find.text('Facture client A4'), findsWidgets);

      // Open SuperDesigner A4 preview modal from Documents stage
      final docPreviewBtn = find.byKey(
        const ValueKey('ux-doc-preview-super-designer-btn'),
      );
      expect(docPreviewBtn, findsOneWidget);
      await pumpReal(() async {
        await tester.tap(docPreviewBtn);
      });

      expect(
        find.byKey(const ValueKey('ux-super-designer-preview-dialog')),
        findsOneWidget,
      );
      expect(find.byType(SuperDesignerApp), findsOneWidget);

      // Verify generated A4PageConfig inside the sandbox preserves Landscape & filename
      final previewDir =
          UxSuperDesignerPreviewService.resolveDocumentSandboxDirectory(
            workspaceRoot: wsDir,
            project: controller.project!,
          );
      final appStore = SandboxedApplicationStore.appearanceStoreFor(previewDir);
      final loadedAppearance = await tester.runAsync(() => appStore.load());
      final a4PageEntry = loadedAppearance!.pageCatalog.pages.firstWhere(
        (p) => p.pageType == EditorPageType.a4Document,
      );
      final pageSlice = await tester.runAsync(
        () => appStore.loadPage(a4PageEntry.id),
      );
      final a4Config = pageSlice!.components[a4PageEntry.id]! as A4PageConfig;
      expect(a4Config.orientation, A4Orientation.landscape);
      expect(a4Config.defaultFileName, 'facture_b2b.pdf');

      // Close modal
      await pumpReal(() async {
        await tester.tap(find.byKey(const ValueKey('ux-preview-close-btn')));
      });
      expect(
        find.byKey(const ValueKey('ux-super-designer-preview-dialog')),
        findsNothing,
      );
    },
  );

  test(
    'UxSuperDesignerPreviewService provisions SpecBridge bundle, links app.json, and exposes AI context',
    () async {
      final project = _buildSampleUxProject();
      final ordersScreen = project.uxSpec.screens.last;

      final session = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: ordersScreen,
      );

      expect(session.projectName, 'Portail B2B');
      expect(session.customDesignGuide, contains('Portail B2B'));
      expect(
        session.superDesignerPrompt,
        contains('# Prompt Vibe Chat SuperDesigner — Portail B2B'),
      );
      expect(session.specBridgeBundle.pages.length, 2);
      expect(
        session.specBridgeBundle.repositories.keys,
        containsAll(['order', 'customer']),
      );
      expect(
        RegExp(r'^[0-9a-f]{32}$').hasMatch(session.aliasToRepositoryId['order']!),
        isTrue,
      );

      // Verify spec_bridge/ folder and app.json manifest link on disk
      final manifestFile = SpecBridgeFolderStore.manifestFileFor(
        session.specBridgeDirectory,
      );
      expect(await manifestFile.exists(), isTrue);
      final inspection = await session.applicationStore.inspectDirectory(
        session.applicationDirectory,
      );
      expect(
        inspection.manifest?.specBridgeDirectory,
        session.specBridgeDirectory.path,
      );

      final promptFile = File(
        '${session.applicationDirectory.path}${Platform.pathSeparator}prompt_super_designer.md',
      );
      expect(await promptFile.exists(), isTrue);
      expect(
        await promptFile.readAsString(),
        contains('Explorateur des commandes'),
      );

      // Verify SpecBridge bundle round-trips cleanly from disk with exact 32-hex IDs
      final bridgeCtrl = SpecBridgeSessionController();
      addTearDown(bridgeCtrl.dispose);
      final loaded = await bridgeCtrl.loadReadOnlyFromDirectory(
        session.specBridgeDirectory,
        aliasToRepositoryId: session.aliasToRepositoryId,
      );
      expect(loaded, isTrue);
      final ordersPage = bridgeCtrl.bundle!.findPage(routePath: '/commandes');
      expect(ordersPage, isNotNull);
      final vibeCtx = bridgeCtrl.buildVibeContextForPage(ordersPage!);
      expect(vibeCtx, contains('SCR-002 — Explorateur des commandes'));
      expect(vibeCtx, contains(session.aliasToRepositoryId['order']!));
    },
  );

  testWidgets(
    'UxSuperDesignerPreviewDialog header exposes Contexte IA button to the left of Régénérer and opens AI context viewer',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> pumpReal(Future<void> Function() action) async {
        await tester.runAsync(() async {
          await action();
          for (var i = 0; i < 20; i++) {
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 40));
          }
        });
        await tester.pumpAndSettle();
      }

      final wsDir = Directory('${tempDir.path}${Platform.pathSeparator}ws_ctx');
      final project = _buildSampleUxProject();
      final ordersScreen = project.uxSpec.screens.last;

      await pumpReal(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UxSuperDesignerPreviewDialog(
                workspaceRoot: wsDir,
                project: project,
                screen: ordersScreen,
              ),
            ),
          ),
        );
      });

      final aiContextBtn = find.byKey(
        const ValueKey('ux-preview-ai-context-btn'),
      );
      final regenerateBtn = find.byKey(
        const ValueKey('ux-preview-regenerate-btn'),
      );
      expect(aiContextBtn, findsOneWidget);
      expect(regenerateBtn, findsOneWidget);

      // Contexte IA button is positioned immediately to the left of Régénérer depuis UX
      expect(
        tester.getTopLeft(aiContextBtn).dx,
        lessThan(tester.getTopLeft(regenerateBtn).dx),
      );

      // SuperDesignerApp receives customDesignGuide
      final sdApp = tester.widget<SuperDesignerApp>(
        find.byType(SuperDesignerApp),
      );
      expect(sdApp.customDesignGuide, isNotNull);
      expect(sdApp.customDesignGuide!, contains('Portail B2B'));

      // Tap Contexte IA -> opens read-only viewer
      await tester.tap(aiContextBtn);
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('ux-preview-ai-context-dialog')),
        findsOneWidget,
      );

      String readContentText() {
        final widget = tester.widget<SelectableText>(
          find.byKey(const ValueKey('ux-preview-ai-context-content')),
        );
        return widget.textSpan?.toPlainText() ?? widget.data ?? '';
      }

      // Full view combines active SpecBridge page, DESIGN.md, and ONLY repositories useful to SCR-002 (order, NOT customer)
      final fullText = readContentText();
      expect(fullText, contains('SCR-002 — Explorateur des commandes'));
      expect(fullText, contains('DESIGN.md'));
      expect(fullText, contains('Repository `order`'));
      expect(fullText, isNot(contains('### Repository `customer`')));
      expect(fullText, contains('1 / 2'));

      // Switch to active SpecBridge page tab
      await tester.tap(
        find.byKey(const ValueKey('ux-preview-ai-context-tab-page-spec')),
      );
      await tester.pumpAndSettle();
      final pageSpecText = readContentText();
      expect(pageSpecText, contains('SPÉCIFICATION DE LA PAGE COURANTE'));
      expect(pageSpecText, contains('SCR-002 — Explorateur des commandes'));
      expect(pageSpecText, contains('id technique:'));

      // Switch to Prompt écran tab -> only includes order repository, not customer
      await tester.tap(
        find.byKey(const ValueKey('ux-preview-ai-context-tab-project-prompt')),
      );
      await tester.pumpAndSettle();
      final promptText = readContentText();
      expect(promptText, contains('# Prompt Vibe Chat SuperDesigner'));
      expect(promptText, contains('### Repository `order`'));
      expect(promptText, isNot(contains('### Repository `customer`')));

      // Search inside tab highlights and reports count
      await tester.enterText(
        find.byKey(const ValueKey('ux-preview-ai-context-search')),
        'SCR-002',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-preview-ai-context-search-count')),
        findsOneWidget,
      );

      // Switch to Repositories tab -> only shows order schema, omits customer
      await tester.tap(
        find.byKey(const ValueKey('ux-preview-ai-context-tab-repositories')),
      );
      await tester.pumpAndSettle();
      final reposText = readContentText();
      expect(reposText, contains('Repository `order`'));
      expect(reposText, contains('JSON Schema Draft 2020-12'));
      expect(reposText, isNot(contains('### Repository `customer`')));
      expect(reposText, contains('omis pour alléger le prompt : 1'));

      // Close AI context dialog
      await tester.tap(
        find.byKey(const ValueKey('ux-preview-ai-context-close-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-preview-ai-context-dialog')),
        findsNothing,
      );

      // Close preview dialog cleanly
      await pumpReal(() async {
        await tester.tap(find.byKey(const ValueKey('ux-preview-close-btn')));
      });
    },
  );

  test(
    'UxSuperDesignerPreviewService supports scoped regeneration: currentTarget, activeFeature, and wholeProject',
    () async {
      final now = DateTime.utc(2026, 12, 13);
      final orderObj = BusinessObjectSpec(
        id: 'obj_order',
        name: 'Commande',
        technicalName: 'Order',
        aggregateRoot: true,
        attributes: [
          BusinessAttribute(
            id: 'attr_ref',
            name: 'reference',
            type: BusinessAttributeType.string,
            required: true,
          ),
        ],
      );
      final feat1 = SpecFeatureSpec(
        id: 'feat_orders',
        code: 'FEAT-001',
        name: 'Commandes',
        businessObjects: [orderObj],
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.screenBlueprints,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_home',
            routes: [
              UxRouteNode(id: 'route_home', path: '/', title: 'Accueil'),
              UxRouteNode(
                id: 'route_orders',
                path: '/commandes',
                title: 'Commandes',
              ),
            ],
          ),
          screens: [
            UxScreenSpec(
              id: 'scr_home',
              code: 'SCR-001',
              name: 'Tableau de bord',
              routeId: 'route_home',
              pattern: UxScreenPattern.dashboard,
              primaryObjectId: 'obj_order',
            ),
            UxScreenSpec(
              id: 'scr_orders',
              code: 'SCR-002',
              name: 'Liste des commandes',
              routeId: 'route_orders',
              pattern: UxScreenPattern.masterDetail,
              primaryObjectId: 'obj_order',
            ),
          ],
        ),
      );
      final feat2 = SpecFeatureSpec(
        id: 'feat_billing',
        code: 'FEAT-002',
        name: 'Facturation',
        uxSpec: UxForgeSpec(
          currentStage: UxForgeStage.screenBlueprints,
          navigation: UxNavigationSpec(
            homeRouteId: 'route_invoices',
            routes: [
              UxRouteNode(
                id: 'route_invoices',
                path: '/factures',
                title: 'Factures',
              ),
            ],
          ),
          screens: [
            UxScreenSpec(
              id: 'scr_invoices',
              code: 'SCR-003',
              name: 'Factures clients',
              routeId: 'route_invoices',
              pattern: UxScreenPattern.tableExplorer,
            ),
          ],
        ),
      );
      final project = SpecForgeProject(
        id: 'proj_scoped_regen',
        name: 'ERP Multi-Feat',
        initialIdea: 'Test régénération ciblée',
        createdAt: now,
        updatedAt: now,
        initiatives: [
          SpecInitiative(
            id: 'init_main',
            code: 'INIT-01',
            name: 'Socle',
            features: [feat1, feat2],
          ),
        ],
        activeFeatureId: 'feat_orders',
      );
      final scrOrders = feat1.uxSpec.screens[1];

      // 1. Initial provision of all 3 pages across 2 features
      final session1 = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: scrOrders,
      );
      expect(session1.wasExistingSandbox, isFalse);

      // Helper to mark a page's root style with a custom padding & check it
      Future<void> markPagePadding(String pageId, double padding) async {
        final registry = createSuperDesignerRegistry();
        try {
          final store = SandboxedApplicationStore.appearanceStoreFor(
            session1.applicationDirectory,
            registry: registry,
          );
          var app = await store.load();
          final slice = await store.loadPage(pageId);
          app = slice.mergeInto(app, overwriteExisting: true);
          final existingStyle = app.styles[pageId] ?? const ContainerStyle();
          app = app.copyWith(
            styles: {
              ...app.styles,
              pageId: existingStyle.copyWith(padding: padding),
            },
          );
          await store.save(app);
        } finally {
          registry.dispose();
        }
      }

      Future<double?> readPagePadding(String pageId) async {
        final registry = createSuperDesignerRegistry();
        try {
          final store = SandboxedApplicationStore.appearanceStoreFor(
            session1.applicationDirectory,
            registry: registry,
          );
          final app = await store.load();
          final slice = await store.loadPage(pageId);
          final merged = slice.mergeInto(app, overwriteExisting: true);
          return merged.styles[pageId]?.padding;
        } finally {
          registry.dispose();
        }
      }

      final pageIds = <String, String>{};
      {
        final store = SandboxedApplicationStore.appearanceStoreFor(
          session1.applicationDirectory,
        );
        final app = await store.load();
        for (final p in app.pageCatalog.pages) {
          pageIds[p.path] = p.id;
        }
        // Customize global theme mode too
        await store.save(app.copyWith(mode: ThemeMode.dark));
      }
      final homePageId = pageIds['/accueil']!;
      final ordersPageId = pageIds['/commandes']!;
      final invoicesPageId = pageIds['/factures']!;

      await markPagePadding(homePageId, 33.0);
      await markPagePadding(ordersPageId, 44.0);
      await markPagePadding(invoicesPageId, 55.0);

      // Customize repository data
      {
        final repoStore = SandboxedApplicationStore.repositoryStoreFor(
          session1.applicationDirectory,
        );
        final current = await repoStore.read('order');
        await repoStore.save(
          'order',
          '{"orders":[{"reference":"CUSTOM-USER-ORDER"}]}',
          expectedText: current,
        );
        repoStore.dispose();
      }

      // 2. Regenerate ONLY currentTarget (SCR-002 /commandes)
      final sessionCurrent = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: scrOrders,
        regenerateScope: UxPreviewRegenerateScope.currentTarget,
      );
      expect(sessionCurrent.wasExistingSandbox, isTrue);
      expect(sessionCurrent.initialLocation, '/commandes');

      // SCR-002 was reset, while SCR-001, SCR-003, dark mode, and repo edits remain untouched!
      expect(await readPagePadding(ordersPageId), isNot(44.0));
      expect(await readPagePadding(homePageId), 33.0);
      expect(await readPagePadding(invoicesPageId), 55.0);
      {
        final store = SandboxedApplicationStore.appearanceStoreFor(
          session1.applicationDirectory,
        );
        expect((await store.load()).mode, ThemeMode.dark);
        final repoStore = SandboxedApplicationStore.repositoryStoreFor(
          session1.applicationDirectory,
        );
        final data = await repoStore.read('order');
        expect(data, contains('CUSTOM-USER-ORDER'));
        repoStore.dispose();
      }

      // Re-mark SCR-002, then regenerate activeFeature (FEAT-001 = SCR-001 + SCR-002)
      await markPagePadding(ordersPageId, 44.0);
      final sessionFeat = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: scrOrders,
        regenerateScope: UxPreviewRegenerateScope.activeFeature,
      );
      expect(sessionFeat.wasExistingSandbox, isTrue);

      // Both FEAT-001 pages reset; FEAT-002 page, dark mode, and repo edits preserved!
      expect(await readPagePadding(homePageId), isNot(33.0));
      expect(await readPagePadding(ordersPageId), isNot(44.0));
      expect(await readPagePadding(invoicesPageId), 55.0);
      {
        final store = SandboxedApplicationStore.appearanceStoreFor(
          session1.applicationDirectory,
        );
        expect((await store.load()).mode, ThemeMode.dark);
        final repoStore = SandboxedApplicationStore.repositoryStoreFor(
          session1.applicationDirectory,
        );
        final data = await repoStore.read('order');
        expect(data, contains('CUSTOM-USER-ORDER'));
        repoStore.dispose();
      }

      // 3. Regenerate wholeProject -> wipes everything (FEAT-002, dark mode, custom repo data)
      final sessionAll = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: scrOrders,
        regenerateScope: UxPreviewRegenerateScope.wholeProject,
      );
      expect(sessionAll.wasExistingSandbox, isFalse);
      expect(await readPagePadding(invoicesPageId), isNot(55.0));
      {
        final store = SandboxedApplicationStore.appearanceStoreFor(
          session1.applicationDirectory,
        );
        expect((await store.load()).mode, ThemeMode.system);
        final repoStore = SandboxedApplicationStore.repositoryStoreFor(
          session1.applicationDirectory,
        );
        final data = await repoStore.read('order');
        expect(data, isNot(contains('CUSTOM-USER-ORDER')));
        repoStore.dispose();
      }
    },
  );

  testWidgets(
    'UxSuperDesignerPreviewDialog groups regeneration into 1 button opening a choices dialog with dedicated confirmations',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> pumpReal(Future<void> Function() action) async {
        await tester.runAsync(() async {
          await action();
          for (var i = 0; i < 40; i++) {
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await tester.pumpAndSettle();
      }

      final now = DateTime.utc(2026, 12, 13);
      final feat1 = SpecFeatureSpec(
        id: 'feat_1',
        code: 'FEAT-001',
        name: 'Commandes',
        uxSpec: UxForgeSpec(
          navigation: UxNavigationSpec(
            homeRouteId: 'r1',
            routes: [UxRouteNode(id: 'r1', path: '/', title: 'Accueil')],
          ),
          screens: [
            UxScreenSpec(
              id: 'scr_1',
              code: 'SCR-001',
              name: 'Accueil',
              routeId: 'r1',
            ),
          ],
        ),
      );
      final feat2 = SpecFeatureSpec(
        id: 'feat_2',
        code: 'FEAT-002',
        name: 'Factures',
        uxSpec: UxForgeSpec(
          navigation: UxNavigationSpec(
            homeRouteId: 'r2',
            routes: [
              UxRouteNode(id: 'r2', path: '/factures', title: 'Factures'),
            ],
          ),
          screens: [
            UxScreenSpec(
              id: 'scr_2',
              code: 'SCR-002',
              name: 'Factures',
              routeId: 'r2',
            ),
          ],
        ),
      );
      final project = SpecForgeProject(
        id: 'proj_regen_ui',
        name: 'Test UI Regen',
        initialIdea: 'Test boutons regen',
        createdAt: now,
        updatedAt: now,
        initiatives: [
          SpecInitiative(
            id: 'init_1',
            code: 'INIT-01',
            name: 'Init',
            features: [feat1, feat2],
          ),
        ],
        activeFeatureId: 'feat_1',
      );

      final wsDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}ws_regen_ui',
      );

      await pumpReal(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UxSuperDesignerPreviewDialog(
                workspaceRoot: wsDir,
                project: project,
                screen: feat1.uxSpec.screens.single,
              ),
            ),
          ),
        );
      });

      final regenBtn = find.byKey(const ValueKey('ux-preview-regenerate-btn'));
      expect(regenBtn, findsOneWidget);
      expect(find.text('Régénérer'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('ux-preview-regenerate-feature-btn')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ux-preview-regenerate-project-btn')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('ux-preview-auto-improve-btn')),
        findsOneWidget,
      );

      // 1. Open choices dialog -> verify all 3 options -> select current screen + cancel
      await tester.tap(regenBtn);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('ux-preview-regenerate-choices-dialog')),
        findsOneWidget,
      );
      expect(find.text('Régénérer cet écran'), findsOneWidget);
      expect(find.text('Régénérer FEAT-001'), findsOneWidget);
      expect(find.text('Tout régénérer'), findsOneWidget);

      await tester.tap(
        find.byKey(const ValueKey('ux-preview-regenerate-choice-currentTarget')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('ux-preview-regenerate-confirm-dialog-currentTarget'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('ux-preview-regenerate-cancel-btn')),
      );
      await tester.pumpAndSettle();

      // 2. Open choices dialog -> active feature confirmation dialog + cancel
      await tester.tap(regenBtn);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('ux-preview-regenerate-choice-activeFeature')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('ux-preview-regenerate-confirm-dialog-activeFeature'),
        ),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('ux-preview-regenerate-cancel-btn')),
      );
      await tester.pumpAndSettle();

      // 3. Open choices dialog -> whole project confirmation dialog + confirm
      await tester.runAsync(() async {
        await tester.tap(regenBtn);
        await tester.pump();
      });
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(
          find.byKey(const ValueKey('ux-preview-regenerate-choice-wholeProject')),
        );
        await tester.pump();
      });
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('ux-preview-regenerate-confirm-dialog-wholeProject'),
        ),
        findsOneWidget,
      );
      await pumpReal(() async {
        await tester.tap(
          find.byKey(const ValueKey('ux-preview-regenerate-confirm-btn')),
        );
      });
      expect(
        find.text('Préparation de l’aperçu SuperDesigner…'),
        findsNothing,
        reason: 'UxSuperDesignerPreviewDialog should have finished _loadSession',
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.byType(SuperDesignerApp), findsOneWidget);

      await pumpReal(() async {
        await tester.tap(find.byKey(const ValueKey('ux-preview-close-btn')));
      });
    },
  );

  testWidgets(
    'UxSuperDesignerPreviewDialog Amélioration auto button runs the 6 SuperDesigner AI quick actions sequentially',
    (tester) async {
      tester.view.physicalSize = const Size(1600, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> pumpReal(Future<void> Function() action) async {
        await tester.runAsync(() async {
          await action();
          for (var i = 0; i < 40; i++) {
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        });
        await tester.pumpAndSettle();
      }

      final wsDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}ws_auto_improve',
      );
      final project = _buildSampleUxProject();
      final ordersScreen = project.uxSpec.screens.last;
      final capturedPrompts = <String>[];

      await pumpReal(() async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: UxSuperDesignerPreviewDialog(
                workspaceRoot: wsDir,
                project: project,
                screen: ordersScreen,
                aiResponseGenerator: (prompt) async {
                  capturedPrompts.add(prompt);
                  if (prompt.contains('MODE « AUDIT & CORRECTION »')) {
                    return jsonEncode(<String, Object?>{
                      'message': 'Audit OK : 1 lot correctif.',
                      'plan': <String, Object?>{
                        'title': 'Plan d’audit et correction',
                        'lots': <Map<String, Object?>>[
                          <String, Object?>{
                            'id': 'lot-1',
                            'title': 'Harmoniser les marges',
                            'description': 'Ajuster les espacements.',
                          },
                        ],
                      },
                      'vibe': null,
                    });
                  }
                  if (prompt.contains('PHASE 2 — EXÉCUTION DU LOT')) {
                    return jsonEncode(<String, Object?>{
                      'message': 'Lot appliqué.',
                      'vibe': <String, Object?>{
                        'styles': <String, Object?>{
                          'background': <String, Object?>{
                            'padding': 0,
                          },
                        },
                      },
                    });
                  }
                  return jsonEncode(<String, Object?>{
                    'message': 'Étape appliquée.',
                    'vibe': null,
                  });
                },
              ),
            ),
          ),
        );
      });

      final autoImproveBtn = find.byKey(
        const ValueKey('ux-preview-auto-improve-btn'),
      );
      expect(autoImproveBtn, findsOneWidget);
      expect(find.text('Amélioration auto'), findsOneWidget);

      await pumpReal(() async {
        await tester.tap(autoImproveBtn);
      });

      // All 6 quick actions + 1 audit plan lot execution ran in exact order
      expect(capturedPrompts, hasLength(7));
      expect(
        capturedPrompts[0],
        contains('Construis et finalise la page « Explorateur des commandes »'),
      );
      expect(capturedPrompts[1], contains('indicateurs clés (KPI)'));
      expect(capturedPrompts[2], contains('Améliore l’ergonomie'));
      expect(capturedPrompts[3], contains('MODE « AUDIT & CORRECTION »'));
      expect(capturedPrompts[4], contains('PHASE 2 — EXÉCUTION DU LOT'));
      expect(capturedPrompts[5], contains('pleinement interactif'));
      expect(capturedPrompts[6], contains('jeu de données métier cohérent'));

      // Chat dialog was opened and displays the completion summary
      expect(find.byKey(const ValueKey('vibe-chat-dialog')), findsOneWidget);
      expect(find.text('Amélioration auto'), findsOneWidget);

      await pumpReal(() async {
        await tester.tap(find.byKey(const ValueKey('ux-preview-close-btn')));
      });
    },
  );

  testWidgets(
    'UxSuperDesignerPreviewDialog fullscreen button expands beyond DialogTheme maxWidth to full viewport and toggles back cleanly',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      Future<void> pumpReal(Future<void> Function() action) async {
        await tester.runAsync(() async {
          await action();
          for (var i = 0; i < 20; i++) {
            await tester.pump();
            await Future<void>.delayed(const Duration(milliseconds: 40));
          }
        });
        await tester.pumpAndSettle();
      }

      final wsDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}ws_fullscreen',
      );
      final project = _buildSampleUxProject();
      final ordersScreen = project.uxSpec.screens.last;

      await pumpReal(() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(
              useMaterial3: true,
              dialogTheme: const DialogThemeData(
                insetPadding: EdgeInsets.all(20),
                constraints: BoxConstraints(maxWidth: 1440),
              ),
            ),
            home: Scaffold(
              body: UxSuperDesignerPreviewDialog(
                workspaceRoot: wsDir,
                project: project,
                screen: ordersScreen,
              ),
            ),
          ),
        );
      });

      final closeBtn = find.byKey(const ValueKey('ux-preview-close-btn'));
      final fullscreenBtn = find.byKey(
        const ValueKey('ux-preview-fullscreen-btn'),
      );
      final dialogContentFinder = find.descendant(
        of: find.byKey(const ValueKey('ux-super-designer-preview-dialog')),
        matching: find.byType(SizedBox),
      );
      expect(closeBtn, findsOneWidget);
      expect(fullscreenBtn, findsOneWidget);
      expect(find.byIcon(Icons.fullscreen_rounded), findsOneWidget);
      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsNothing);
      expect(
        tester.getTopLeft(fullscreenBtn).dx,
        greaterThan(tester.getTopLeft(closeBtn).dx),
      );

      final initialSize = tester.getSize(dialogContentFinder.first);
      expect(initialSize.width, lessThanOrEqualTo(1440));
      expect(initialSize.height, lessThan(1080));
      final initialAppKey = tester
          .widget<SuperDesignerApp>(find.byType(SuperDesignerApp))
          .key;

      // Enter fullscreen
      await tester.tap(fullscreenBtn);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsOneWidget);
      expect(find.byIcon(Icons.fullscreen_rounded), findsNothing);
      final fullscreenSize = tester.getSize(dialogContentFinder.first);
      expect(fullscreenSize, const Size(1920, 1080));
      expect(
        tester.widget<SuperDesignerApp>(find.byType(SuperDesignerApp)).key,
        initialAppKey,
      );

      // Exit fullscreen
      await tester.tap(fullscreenBtn);
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.fullscreen_rounded), findsOneWidget);
      expect(find.byIcon(Icons.fullscreen_exit_rounded), findsNothing);
      final restoredSize = tester.getSize(dialogContentFinder.first);
      expect(restoredSize, initialSize);

      await pumpReal(() async {
        await tester.tap(closeBtn);
      });
    },
  );
}
