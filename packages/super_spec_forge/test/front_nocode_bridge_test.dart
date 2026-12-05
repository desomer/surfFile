import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

FunctionalDomain _buildSampleDomain() {
  var contracts = DomainContracts.parse('''
models:
  Order: model
  Customer: model
''');
  final orderEntry = contracts.groups.first.children.firstWhere(
    (n) => n.name == 'Order',
  );
  final customerEntry = contracts.groups.first.children.firstWhere(
    (n) => n.name == 'Customer',
  );
  contracts = contracts
      .withModel(
        orderEntry.id,
        object: BusinessObjectSpec(
          id: orderEntry.id,
          name: 'Commande',
          technicalName: 'Order',
          description: 'Commande client',
          attributes: [
            BusinessAttribute(
              id: 'attr_ref',
              name: 'reference',
              type: BusinessAttributeType.string,
              required: true,
              description: 'Référence commande',
            ),
            BusinessAttribute(
              id: 'attr_total',
              name: 'totalAmount',
              type: BusinessAttributeType.number,
              required: true,
              description: 'Montant TTC',
            ),
          ],
        ),
      )
      .withModel(
        customerEntry.id,
        object: BusinessObjectSpec(
          id: customerEntry.id,
          name: 'Client',
          technicalName: 'Customer',
          attributes: [
            BusinessAttribute(
              id: 'attr_name',
              name: 'fullName',
              type: BusinessAttributeType.string,
              required: true,
            ),
          ],
        ),
      );

  final frontendDesign = FrontendDesignSpec(
    tokens: FrontendDesignTokensSpec(
      primaryHex: '#2563EB',
      uxRules: 'Utiliser des cartes aérées.',
    ),
    screens: [
      FrontendScreenDesignSpec(
        id: 'scr_orders',
        code: 'SCR-001',
        technicalName: 'OrdersExplorerScreen',
        name: 'Gestion des commandes',
        routePath: '/orders',
        pattern: UxScreenPattern.masterDetail,
        slots: const [
          FrontendScreenSlotSpec(
            id: 'slot_list',
            zone: UxLayoutZoneName.west,
            title: 'Liste des commandes',
            boundContractName: 'Order',
          ),
        ],
        formFields: const [
          FrontendFormFieldSpec(
            name: 'reference',
            label: 'Référence',
            required: true,
          ),
        ],
      ),
      FrontendScreenDesignSpec(
        id: 'scr_home',
        code: 'SCR-000',
        technicalName: 'HomeDashboardScreen',
        name: 'Tableau de bord',
        routePath: '/',
        pattern: UxScreenPattern.dashboard,
      ),
    ],
  );

  return FunctionalDomain(
    id: 'dom_sales',
    domainCode: 'sales',
    name: 'Ventes',
    contracts: contracts,
    frontendDesign: frontendDesign,
  );
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('front_nocode_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('FrontNoCodeBridgeConfig round-trips on FunctionalDomain JSON', () {
    final domain = _buildSampleDomain().copyWith(
      frontNoCodeBridge: FrontNoCodeBridgeConfig(
        exportDirectoryByAppId: const {'': r'C:\tmp\sales_bridge'},
        pageLinks: {
          'scr_orders': FrontNoCodePageLink(
            screenId: 'scr_orders',
            primaryContractId: 'c1',
            linkedContractIds: const ['c1', 'c2'],
            notesForDesigner: 'Afficher les KPIs en haut.',
          ),
        },
        extraRepositoryContractIds: const ['c2'],
        lastExportedAt: DateTime.utc(2026, 12, 4, 12, 0),
      ),
    );

    final decoded = FunctionalDomain.fromJson(domain.toJson());
    expect(decoded.frontNoCodeBridge, domain.frontNoCodeBridge);
    expect(
      decoded.frontNoCodeBridge!.exportDirectoryFor(null),
      r'C:\tmp\sales_bridge',
    );
    expect(
      decoded.frontNoCodeBridge!.pageLinks['scr_orders']!.notesForDesigner,
      'Afficher les KPIs en haut.',
    );
  });

  test(
    'FrontNoCodeBridgeResolver auto-links contracts and FrontNoCodeSpecFolderExporter writes readable per-page folders',
    () async {
      final domain = _buildSampleDomain();
      final catalog = DomainCatalog(
        domains: [domain],
        updatedAt: DateTime.utc(2026, 12, 4),
      );

      final autoConfig = FrontNoCodeBridgeResolver.autoDetectLinks(
        domain: domain,
      );
      final orderContract = FrontNoCodeBridgeResolver.listContractCandidates(
        domain,
      ).firstWhere((c) => c.object.technicalName == 'Order');
      expect(
        autoConfig.pageLinks['scr_orders']?.primaryContractId,
        orderContract.entryId,
      );

      final outDir = Directory('${tempDir.path}${Platform.pathSeparator}out');
      final exportResult = await FrontNoCodeSpecFolderExporter.exportToDirectory(
        domain: domain,
        catalog: catalog,
        targetDirectory: outDir,
        configOverride: autoConfig,
      );

      expect(exportResult.pageCount, 2);
      expect(exportResult.repositoryCount, 1);
      expect(exportResult.bundle.repositories.containsKey('order'), isTrue);

      // Load back via super_container_layout's SpecBridgeFolderStore
      const bridgeStore = SpecBridgeFolderStore();
      final loaded = await bridgeStore.loadBundle(outDir);
      expect(loaded.manifest.domainCode, 'sales');
      expect(loaded.pages.length, 2);
      final ordersPage = loaded.findPage(routePath: '/orders')!;
      expect(ordersPage.linkedRepositories.single.alias, 'order');
      expect(ordersPage.specMarkdown, contains('order.orders'));
      expect(ordersPage.initialSlice, isNotNull);
      expect(ordersPage.initialSlice!.isEmpty, isFalse);
    },
  );

  testWidgets(
    'BuildFrontNoCodeView lets user link contracts and initialize spec folder',
    (tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final wsDir = Directory('${tempDir.path}${Platform.pathSeparator}ws');
      final exportDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}nocode_out',
      );
      final store = SpecProjectStore(wsDir);
      final controller = SpecForgeController(store: store);
      addTearDown(controller.dispose);

      final domain = _buildSampleDomain();
      await tester.runAsync(
        () => controller.updateDomainCatalog(
          DomainCatalog(
            domains: [domain],
            updatedAt: DateTime.utc(2026, 12, 4),
          ),
        ),
      );

      FrontNoCodeFolderExportResult? capturedExport;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BuildFrontNoCodeView(
              controller: controller,
              pickDirectory: (_) async => exportDir.path,
              onExportedFolder: (result) => capturedExport = result,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('build-front-nocode-view')),
        findsOneWidget,
      );
      expect(find.text('SCR-001 — Gestion des commandes'), findsWidgets);

      // Pick directory via injected callback
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('front-nocode-browse-btn')));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      // Link the Customer contract in addition to auto-linked Order
      final customerContract = FrontNoCodeBridgeResolver.listContractCandidates(
        domain,
      ).firstWhere((c) => c.object.technicalName == 'Customer');
      await tester.runAsync(() async {
        await tester.tap(
          find.byKey(
            ValueKey('front-nocode-link-contract-${customerContract.entryId}'),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      // Export folder
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('front-nocode-export-btn')));
        for (var i = 0; i < 20; i++) {
          await tester.pump();
          if (capturedExport != null) break;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      });
      await tester.pumpAndSettle();

      expect(capturedExport, isNotNull);
      expect(capturedExport!.pageCount, 2);
      expect(capturedExport!.repositoryCount, 2);
      expect(
        File(
          '${exportDir.path}${Platform.pathSeparator}spec_bridge.manifest.json',
        ).existsSync(),
        isTrue,
      );
    },
  );
}
