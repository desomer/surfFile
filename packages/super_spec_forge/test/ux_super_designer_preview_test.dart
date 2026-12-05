import 'dart:io';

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
    'UxSuperDesignerPreviewService provisions fullApp & isolatedScreen sandboxes, preserves edits, and regenerates on demand',
    () async {
      final project = _buildSampleUxProject();
      final ordersScreen = project.uxSpec.screens.last;

      // 1. First prepare in fullApp mode -> opens on /commandes, creates file repos & rewrites aliases
      final session1 = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: ordersScreen,
        scope: UxSuperDesignerPreviewScope.fullApp,
      );
      expect(session1.wasExistingSandbox, isFalse);
      expect(session1.initialLocation, '/commandes');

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
        scope: UxSuperDesignerPreviewScope.fullApp,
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
        scope: UxSuperDesignerPreviewScope.fullApp,
        regenerate: true,
      );
      expect(session3.wasExistingSandbox, isFalse);
      final regeneratedStore = SandboxedApplicationStore.appearanceStoreFor(
        session3.applicationDirectory,
      );
      expect((await regeneratedStore.load()).mode, ThemeMode.system);

      // 4. Isolated screen mode -> isolates only Order repository & single screen
      final isolatedSession = await UxSuperDesignerPreviewService.prepareSession(
        workspaceRoot: tempDir,
        project: project,
        screen: ordersScreen,
        scope: UxSuperDesignerPreviewScope.isolatedScreen,
      );
      expect(isolatedSession.wasExistingSandbox, isFalse);
      final isolatedRepoStore = SandboxedApplicationStore.repositoryStoreFor(
        isolatedSession.applicationDirectory,
      );
      addTearDown(isolatedRepoStore.dispose);
      final isolatedRepos = await isolatedRepoStore.catalog();
      expect(isolatedRepos.map((e) => e.name).toList(), ['order']);
    },
  );

  testWidgets(
    'UxScreensEditorView preview button opens SuperDesignerApp modal, switches scope and closes cleanly',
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

      final wsDir = Directory('${tempDir.path}${Platform.pathSeparator}ws');
      final store = SpecProjectStore(wsDir);
      final controller = SpecForgeController(store: store);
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
      expect(find.text('Aperçu SuperDesigner'), findsOneWidget);

      // Open modal preview
      await pumpReal(() async {
        await tester.tap(previewBtn);
      });

      expect(
        find.byKey(const ValueKey('ux-super-designer-preview-dialog')),
        findsOneWidget,
      );
      expect(find.byType(SuperDesignerApp), findsOneWidget);
      // Embedded mode hides global application switcher button
      expect(
        find.byKey(const ValueKey('appearance-applications')),
        findsNothing,
      );

      // Switch to "Écran isolé" scope inside the modal header
      await pumpReal(() async {
        await tester.tap(find.text('Écran isolé'));
      });
      expect(find.byType(SuperDesignerApp), findsOneWidget);

      // Close modal cleanly (flushes session)
      await pumpReal(() async {
        await tester.tap(find.byKey(const ValueKey('ux-preview-close-btn')));
      });
      expect(
        find.byKey(const ValueKey('ux-super-designer-preview-dialog')),
        findsNothing,
      );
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
      expect(find.text('Document + Navigation UX'), findsOneWidget);
      expect(find.text('Document isolé'), findsOneWidget);
      expect(find.byType(SuperDesignerApp), findsOneWidget);

      // Verify generated A4PageConfig inside the sandbox preserves Landscape & filename
      final fullAppDir = UxSuperDesignerPreviewService.resolveDocumentSandboxDirectory(
        workspaceRoot: wsDir,
        project: controller.project!,
        document: invoiceDoc,
        scope: UxSuperDesignerPreviewScope.fullApp,
      );
      final appStore = SandboxedApplicationStore.appearanceStoreFor(fullAppDir);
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
}
