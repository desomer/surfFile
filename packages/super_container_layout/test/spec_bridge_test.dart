import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_container_layout/widgets/editing/ai/vibe_prompt_builder.dart';

SpecBridgeBundle _sampleBundle({
  bool strictStatusEnum = false,
  bool includeSecondPage = true,
}) {
  final orderSchema = <String, Object?>{
    r'$schema': 'https://json-schema.org/draft/2020-12/schema',
    'title': 'Commande',
    'type': 'object',
    'required': ['orders'],
    'properties': <String, Object?>{
      'orders': <String, Object?>{
        'type': 'array',
        'items': <String, Object?>{
          'type': 'object',
          'required': ['reference', 'status'],
          'properties': <String, Object?>{
            'reference': <String, Object?>{'type': 'string'},
            'status': <String, Object?>{
              'type': 'string',
              if (strictStatusEnum) 'enum': ['CONFIRMED', 'SHIPPED'],
            },
          },
        },
      },
    },
  };

  final orderSeed = <String, Object?>{
    'orders': <Object?>[
      <String, Object?>{'reference': 'CMD-001', 'status': 'CONFIRMED'},
    ],
  };

  final orderRepo = SpecBridgeRepositorySpec(
    alias: 'order',
    collectionKey: 'orders',
    title: 'Commande',
    technicalName: 'Order',
    contractEntryId: 'entry_order',
    version: '1.0.0',
    jsonSchema: orderSchema,
    seedData: orderSeed,
    fieldPaths: const ['reference', 'status'],
    businessRules: const [
      SpecBridgePageRule(
        code: 'RG-001',
        title: 'Référence obligatoire',
        effect: 'Bloque la création sans référence.',
      ),
    ],
  );

  final pageSlice = EditorPageAppearanceSlice(
    components: <String, ComponentConfig>{
      'page_orders': SuperLayoutConfig(
        autoSides: const <SuperLayoutZone>{},
        placements: const <SuperLayoutZone, List<String>>{
          SuperLayoutZone.center: <String>['orders_val'],
        },
        slotTypes: const <String, String>{'orders_val': 'registry:Value'},
        slotLabels: const <String, String>{'orders_val': 'Référence'},
      ),
      'orders_val': SuperValueConfig(
        label: 'Référence',
        binding: JsonTextBinding(
          repositoryId: 'order',
          path: 'orders[?].reference',
        ),
      ),
    },
  );

  final rootSlice = EditorPageAppearanceSlice(
    components: <String, ComponentConfig>{
      'mainLayout': SuperLayoutConfig(
        autoSides: const <SuperLayoutZone>{},
        placements: const <SuperLayoutZone, List<String>>{
          SuperLayoutZone.center: <String>['home_title'],
        },
        slotTypes: const <String, String>{'home_title': 'registry:Value'},
        slotLabels: const <String, String>{'home_title': 'Titre accueil'},
      ),
      'home_title': SuperValueConfig(initialText: 'Accueil'),
    },
  );

  final pages = <SpecBridgePageSpec>[
    SpecBridgePageSpec(
      pageId: 'root',
      slug: 'accueil',
      name: 'Accueil',
      technicalName: 'HomeScreen',
      routePath: '/',
      specMarkdown: '# Accueil\nPage principale.\n',
      initialSlice: rootSlice,
    ),
    if (includeSecondPage)
      SpecBridgePageSpec(
        pageId: 'page_orders',
        slug: 'scr-001-orders',
        name: 'Commandes',
        technicalName: 'OrdersScreen',
        routePath: '/orders',
        code: 'SCR-001',
        shellId: 'shell_main',
        pattern: 'masterDetail',
        linkedRepositories: [
          SpecBridgePageRepositoryLink(
            alias: 'order',
            collectionKey: 'orders',
            role: SpecBridgeRepositoryRole.primary,
            contractName: 'Order',
          ),
        ],
        specMarkdown: '# SCR-001 — Commandes\nListe et fiche commande.\n',
        initialSlice: pageSlice,
      ),
  ];

  final manifest = SpecBridgeManifest(
    domainId: 'dom-1',
    domainCode: 'commerce',
    domainName: 'Commerce',
    generatedAt: DateTime.utc(2026, 12, 4, 10, 0),
    shells: [
      SpecBridgeShellEntry(
        id: 'shell_main',
        name: 'Navigation principale',
        pattern: 'sidebar',
        isRootShell: true,
      ),
    ],
    repositories: [orderRepo.toRef()],
    pages: [for (final p in pages) p.toRef()],
    designMarkdownPath: 'design/DESIGN.md',
  );

  return SpecBridgeBundle(
    manifest: manifest,
    repositories: {'order': orderRepo},
    pages: pages,
    designMarkdown: '# Commerce — DESIGN.md\n',
  );
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('spec_bridge_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('SpecBridgeFolderStore writes 1 subfolder per page and round-trips', () async {
    const store = SpecBridgeFolderStore();
    final bridgeDir = Directory('${tempDir.path}${Platform.pathSeparator}bridge');
    final bundle = _sampleBundle();

    await store.writeBundle(bridgeDir, bundle);

    expect(
      File('${bridgeDir.path}${Platform.pathSeparator}spec_bridge.manifest.json')
          .existsSync(),
      isTrue,
    );
    expect(
      File(
        '${bridgeDir.path}${Platform.pathSeparator}repositories${Platform.pathSeparator}order.schema.json',
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        '${bridgeDir.path}${Platform.pathSeparator}pages${Platform.pathSeparator}scr-001-orders${Platform.pathSeparator}page_spec.md',
      ).existsSync(),
      isTrue,
    );
    expect(
      File(
        '${bridgeDir.path}${Platform.pathSeparator}pages${Platform.pathSeparator}scr-001-orders${Platform.pathSeparator}initial_layout.json',
      ).existsSync(),
      isTrue,
    );

    final loaded = await store.loadBundle(bridgeDir);
    expect(loaded.manifest.domainName, 'Commerce');
    expect(loaded.repositories.keys, ['order']);
    expect(loaded.pages.map((p) => p.slug).toList(), [
      'accueil',
      'scr-001-orders',
    ]);
    expect(loaded.pages.last.initialSlice?.components.containsKey('page_orders'), isTrue);

    // Pruning removed page folder on resync
    await store.writeBundle(bridgeDir, _sampleBundle(includeSecondPage: false));
    expect(
      Directory(
        '${bridgeDir.path}${Platform.pathSeparator}pages${Platform.pathSeparator}scr-001-orders',
      ).existsSync(),
      isFalse,
    );
  });

  test('SpecBridgeManifest rejects unsafe traversal paths', () {
    expect(
      () => SpecBridgePageRef(
        pageId: 'p1',
        slug: 'ok',
        name: 'Bad',
        routePath: '/bad',
        folderPath: '../escape',
        contentFingerprint: 'abc',
      ).validate(),
      throwsFormatException,
    );
  });

  test(
    'DiffAnalyzer & SyncService create repos/pages, rewrite aliases, and handle conflicts safely',
    () async {
      final repoDir = Directory('${tempDir.path}${Platform.pathSeparator}repos');
      final repoStore = JsonRepositoryStore(repoDir);
      addTearDown(repoStore.dispose);
      final appearance = ValueNotifier<Appearance>(DefaultAppearance());
      addTearDown(appearance.dispose);

      // 1. First sync: creates repo + schema + shell + pages (root mapped to mainLayout, /orders in catalog)
      final initialBundle = _sampleBundle();
      final plan1 = await SpecBridgeDiffAnalyzer.analyze(
        bundle: initialBundle,
        appearance: appearance.value,
        repositoryStore: repoStore,
      );
      expect(plan1.repositories.single.kind, SpecBridgeRepoDiffKind.added);
      expect(plan1.pages.length, 2);

      final result1 = await SpecBridgeSyncService.apply(
        plan: plan1,
        repositoryStore: repoStore,
        appearanceController: appearance,
      );
      expect(result1.createdRepositories, 1);
      expect(result1.createdShells, 1);
      expect(result1.createdPages, 2);
      // Root '/' must never be inserted into EditorPageCatalog.pages
      expect(
        appearance.value.pageCatalog.pages.any((p) => p.path == '/'),
        isFalse,
      );
      expect(
        appearance.value.pageCatalog.pages.map((p) => p.path).toList(),
        ['/orders'],
      );
      // Binding alias 'order' must have been rewritten to the actual 32-hex repo ID
      final actualRepoId = result1.aliasToRepositoryId['order']!;
      expect(RegExp(r'^[0-9a-f]{32}$').hasMatch(actualRepoId), isTrue);
      final syncedValue =
          appearance.value.components['orders_val']! as SuperValueConfig;
      expect(syncedValue.binding?.repositoryId, actualRepoId);

      // Simulate user editing data in super_designer with a status that violates the upcoming strict schema
      await repoStore.replaceDocumentById(actualRepoId, <String, Object?>{
        'orders': <Object?>[
          <String, Object?>{'reference': 'CMD-001', 'status': 'LEGACY_DRAFT'},
        ],
      });
      // Simulate user customizing the UI layout of /orders
      appearance.value = appearance.value.withComponent(
        'orders_val',
        syncedValue.copyWith(label: 'Référence personnalisée'),
      );

      // 2. Resync with stricter schema -> detects schema conflict + data incompatibility & preserves UI layout by default
      final stricterBundle = _sampleBundle(strictStatusEnum: true);
      final plan2 = await SpecBridgeDiffAnalyzer.analyze(
        bundle: stricterBundle,
        appearance: appearance.value,
        repositoryStore: repoStore,
      );
      final repoDiff = plan2.repositories.single;
      expect(repoDiff.kind, SpecBridgeRepoDiffKind.schemaChanged);
      expect(repoDiff.hasDataIncompatibility, isTrue);
      // Defaults to skip when existing data would fail validation
      expect(repoDiff.action, SpecBridgeRepoAction.skip);
      // Existing page defaults to updateSpecOnly (preserves custom UI)
      final ordersPageDiff = plan2.pages.firstWhere(
        (p) => p.spec.pageId == 'page_orders',
      );
      expect(ordersPageDiff.action, SpecBridgePageAction.updateSpecOnly);

      // User chooses resetDataAndSchema for repo, while keeping updateSpecOnly for UI
      final resolvedPlan = plan2.withRepositoryAction(
        'order',
        SpecBridgeRepoAction.resetDataAndSchema,
      );
      final result2 = await SpecBridgeSyncService.apply(
        plan: resolvedPlan,
        repositoryStore: repoStore,
        appearanceController: appearance,
      );
      expect(result2.resetRepositories, 1);
      expect(result2.preservedPages, 2);

      // Verify custom UI label was preserved!
      final preservedValue =
          appearance.value.components['orders_val']! as SuperValueConfig;
      expect(preservedValue.label, 'Référence personnalisée');

      // Verify repo data now matches strict schema seed
      final docAfterReset =
          await repoStore.readDocument(actualRepoId) as Map<String, dynamic>;
      expect(
        ((docAfterReset['orders'] as List).first as Map)['status'],
        'CONFIRMED',
      );
    },
  );

  test(
    'SpecBridgeSessionController builds Vibe context and SandboxedApplicationManifest persists specBridgeDirectory',
    () async {
      final bridgeDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}bridge',
      );
      const folderStore = SpecBridgeFolderStore();
      final bundle = _sampleBundle();
      await folderStore.writeBundle(bridgeDir, bundle);

      final session = SpecBridgeSessionController(store: folderStore);
      addTearDown(session.dispose);
      final ok = await session.loadReadOnlyFromDirectory(bridgeDir);
      expect(ok, isTrue);
      expect(session.hasBundle, isTrue);
      expect(await session.checkForDiskUpdates(), isFalse);

      final ordersPage = session.bundle!.findPage(routePath: '/orders')!;
      final vibeCtx = session.buildVibeContextForPage(ordersPage);
      expect(vibeCtx, contains('SPÉCIFICATION DE LA PAGE COURANTE'));
      expect(vibeCtx, contains('SCR-001'));
      expect(vibeCtx, contains('order.orders'));

      final turnPrompt = VibePromptBuilder.buildTurnPrompt(
        questioningDirective: 'Direct',
        conversation: 'Construis la page',
        appearance: DefaultAppearance(),
        codec: const AppearanceCodec(),
        scope: null,
        pageSpecContext: vibeCtx,
      );
      expect(turnPrompt, contains('SPÉCIFICATION DE LA PAGE COURANTE'));

      // Manifest persistence of specBridgeDirectory
      final appDir = Directory('${tempDir.path}${Platform.pathSeparator}app');
      await appDir.create(recursive: true);
      final appStore = SandboxedApplicationStore();
      final updated = await appStore.updateManifestSpecBridgeDirectory(
        appDir,
        bridgeDir.path,
      );
      expect(
        SandboxedApplicationStore.samePath(
          updated.specBridgeDirectory!,
          bridgeDir.path,
        ),
        isTrue,
      );
      final inspection = await appStore.inspectDirectory(appDir);
      expect(
        SandboxedApplicationStore.samePath(
          inspection.manifest!.specBridgeDirectory!,
          bridgeDir.path,
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'SpecBridgeSyncDialog does not overflow on long repo titles or page names',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      final longSchema = <String, Object?>{
        r'$schema': 'https://json-schema.org/draft/2020-12/schema',
        'title': 'TrèsLongTitre',
        'type': 'object',
        'required': ['items'],
        'properties': <String, Object?>{
          'items': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'object'},
          },
        },
      };
      final longRepo = SpecBridgeRepositorySpec(
        alias: 'very_long_repository_alias_identifier_exceeding_row',
        collectionKey: 'items',
        title:
            'Catalogue très détaillé des commandes clients internationales multi-devises',
        technicalName: 'VeryLongRepository',
        contractEntryId: 'entry_long',
        version: '1.0.0',
        jsonSchema: longSchema,
        seedData: const <String, Object?>{'items': <Object?>[]},
        fieldPaths: const ['id'],
      );
      final longPage = SpecBridgePageSpec(
        pageId: 'page_long',
        slug: 'scr-long',
        name:
            'Écran de gestion très détaillé avec un titre extrêmement long qui dépasse la largeur disponible',
        technicalName: 'LongScreen',
        routePath: '/long-route-path-for-overflow-check',
        specMarkdown: '# Long\n',
        initialSlice: EditorPageAppearanceSlice(
          components: <String, ComponentConfig>{
            'page_long': SuperLayoutConfig(autoSides: const <SuperLayoutZone>{}),
          },
        ),
      );
      final bundle = SpecBridgeBundle(
        manifest: SpecBridgeManifest(
          domainId: 'dom-long',
          domainCode: 'long',
          domainName: 'Domaine très long pour tester le bandeau récapitulatif',
          applicationName: 'Application très longue également',
          generatedAt: DateTime.utc(2026, 12, 13, 12, 0),
          repositories: [longRepo.toRef()],
          pages: [longPage.toRef()],
        ),
        repositories: {longRepo.alias: longRepo},
        pages: [longPage],
      );

      final bridgeDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}bridge_long',
      );
      await tester.runAsync(() async {
        await const SpecBridgeFolderStore().writeBundle(bridgeDir, bundle);
      });

      final repoDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}repos_long',
      );
      final repoStore = JsonRepositoryStore(repoDir);
      addTearDown(repoStore.dispose);
      final appearance = ValueNotifier<Appearance>(DefaultAppearance());
      addTearDown(appearance.dispose);
      final session = SpecBridgeSessionController();
      addTearDown(session.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpecBridgeSyncDialog(
              appearance: appearance,
              repositoryStore: repoStore,
              sessionController: session,
              initialDirectory: bridgeDir,
              autoAnalyzeInitial: true,
            ),
          ),
        ),
      );

      // Let post-frame async directory analysis complete.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(ValueKey('spec-bridge-repo-action-${longRepo.alias}')),
        findsOneWidget,
      );

      // Switch to Pages & Squelettes tab and verify no overflow there either.
      await tester.tap(find.textContaining('Pages & Squelettes'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(ValueKey('spec-bridge-page-action-${longPage.pageId}')),
        findsOneWidget,
      );
    },
  );
}
