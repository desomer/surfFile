import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_designer/super_designer.dart';

Future<Directory> _writeSampleBridgeFolder(Directory root) async {
  final bridgeDir = Directory('${root.path}${Platform.pathSeparator}specs');
  final repo = SpecBridgeRepositorySpec(
    alias: 'invoice',
    collectionKey: 'invoices',
    title: 'Facture',
    technicalName: 'Invoice',
    jsonSchema: const <String, Object?>{
      r'$schema': 'https://json-schema.org/draft/2020-12/schema',
      'type': 'object',
      'required': ['invoices'],
      'properties': <String, Object?>{
        'invoices': <String, Object?>{
          'type': 'array',
          'items': <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{
              'number': <String, Object?>{'type': 'string'},
            },
          },
        },
      },
    },
    seedData: const <String, Object?>{
      'invoices': <Object?>[
        <String, Object?>{'number': 'FAC-2026-001'},
      ],
    },
    fieldPaths: const ['number'],
  );

  final page = SpecBridgePageSpec(
    pageId: 'page_invoices',
    slug: 'factures',
    name: 'Factures',
    technicalName: 'InvoicesScreen',
    routePath: '/invoices',
    code: 'SCR-010',
    linkedRepositories: [
      SpecBridgePageRepositoryLink(
        alias: 'invoice',
        collectionKey: 'invoices',
        role: SpecBridgeRepositoryRole.primary,
        contractName: 'Invoice',
      ),
    ],
    specMarkdown: '# SCR-010 — Factures\nConsultation des factures.\n',
    initialSlice: EditorPageAppearanceSlice(
      components: <String, ComponentConfig>{
        'page_invoices': SuperLayoutConfig(
          autoSides: const <SuperLayoutZone>{},
          placements: const <SuperLayoutZone, List<String>>{
            SuperLayoutZone.center: <String>['inv_label'],
          },
          slotTypes: const <String, String>{'inv_label': 'registry:Value'},
          slotLabels: const <String, String>{'inv_label': 'Numéro'},
        ),
        'inv_label': SuperValueConfig(
          label: 'Numéro',
          binding: JsonTextBinding(
            repositoryId: 'invoice',
            path: 'invoices[?].number',
          ),
        ),
      },
    ),
  );

  final manifest = SpecBridgeManifest(
    domainId: 'dom-billing',
    domainCode: 'billing',
    domainName: 'Facturation',
    generatedAt: DateTime.utc(2026, 12, 4),
    repositories: [repo.toRef()],
    pages: [page.toRef()],
  );

  await const SpecBridgeFolderStore().writeBundle(
    bridgeDir,
    SpecBridgeBundle(
      manifest: manifest,
      repositories: {'invoice': repo},
      pages: [page],
    ),
  );
  return bridgeDir;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final channels = [
    const MethodChannel('com.alexmercerind/flutter_acrylic'),
    WindowTransparency.channel,
  ];
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('sd_spec_bridge_test_');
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

  Future<void> pumpReal(
    WidgetTester tester,
    Future<void> Function() action,
  ) async {
    await tester.runAsync(() async {
      await action();
      for (var i = 0; i < 15; i++) {
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 40));
      }
    });
    await tester.pumpAndSettle();
  }

  testWidgets(
    'SuperDesignerApp loads SpecBridge folder, syncs repos/pages, and opens inspector',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final appDir = Directory('${tempDir.path}${Platform.pathSeparator}app');
      final bridgeDir = (await tester.runAsync(
        () => _writeSampleBridgeFolder(tempDir),
      ))!;

      await pumpReal(tester, () async {
        await tester.pumpWidget(
          SuperDesignerApp(
            persistRepository: true,
            applicationDirectory: appDir,
            pickDirectory: (_) async => bridgeDir.path,
          ),
        );
      });

      // Enter Edit Mode to access StyleEditBanner
      await tester.tap(find.byKey(const ValueKey('style-edit-mode')));
      await tester.pumpAndSettle();

      // Open SpecBridge Sync Dialog
      final specBridgeBtn = find.byKey(
        const ValueKey('style-edit-banner-spec-bridge'),
      );
      expect(specBridgeBtn, findsOneWidget);
      await tester.tap(specBridgeBtn);
      await tester.pumpAndSettle();

      // Pick spec folder & auto-analyze
      await pumpReal(tester, () async {
        await tester.tap(
          find.byKey(const ValueKey('spec-bridge-sync-browse-btn')),
        );
      });

      expect(find.textContaining('Domaine : Facturation'), findsOneWidget);
      expect(find.textContaining('invoice (Facture)'), findsOneWidget);

      // Apply sync
      await pumpReal(tester, () async {
        await tester.tap(
          find.byKey(const ValueKey('spec-bridge-sync-apply-btn')),
        );
      });

      // Verify specBridgeDirectory persisted in app.json
      final appStore = SandboxedApplicationStore();
      final inspection = await tester.runAsync(
        () => appStore.inspectDirectory(appDir),
      );
      expect(
        SandboxedApplicationStore.samePath(
          inspection!.manifest!.specBridgeDirectory!,
          bridgeDir.path,
        ),
        isTrue,
      );

      // Verify repository persisted in <appDir>/repositories
      final repoStore = SandboxedApplicationStore.repositoryStoreFor(appDir);
      addTearDown(repoStore.dispose);
      final repoCatalog = await tester.runAsync(() => repoStore.catalog());
      expect(repoCatalog!.any((e) => e.name == 'invoice'), isTrue);

      // Tap Specs button again -> now opens SpecBridgeInspectorPanel directly!
      await pumpReal(tester, () async {
        await tester.tap(specBridgeBtn);
      });
      expect(find.text('Specs SuperSpecForge — Facturation'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('spec-bridge-inspector-page-page_invoices')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('spec-bridge-inspector-resync-btn')),
        findsOneWidget,
      );
    },
  );
}
