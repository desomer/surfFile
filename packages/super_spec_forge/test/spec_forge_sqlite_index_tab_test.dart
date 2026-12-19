import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _TabTestEmbeddingProvider implements WorkspaceEmbeddingProvider {
  @override
  String get modelKey => 'test:sqlite-tab:3';

  @override
  String get displayLabel => 'Test Vectors (3d)';

  @override
  bool get isConfigured => true;

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<Float32List>> embedTexts(
    List<String> texts, {
    EmbeddingTaskType taskType = EmbeddingTaskType.document,
  }) async => <Float32List>[
    for (final t in texts)
      Float32List.fromList(<double>[
        t.toLowerCase().contains('sepa') ||
                t.toLowerCase().contains('facturation')
            ? 0.98
            : 0.1,
        t.toLowerCase().contains('oauth') ? 0.98 : 0.1,
        0.2,
      ]),
  ];

  @override
  Future<EmbeddingConnectionStatus> testConnection() async =>
      const EmbeddingConnectionStatus(
        isAvailable: true,
        providerLabel: 'Test Vectors (3d)',
        modelKey: 'test:sqlite-tab:3',
        dimensions: 3,
        latencyMs: 2,
        message: 'Connexion OK (3 dimensions, 2 ms).',
      );
}

void main() {
  late Directory tempDir;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = Directory.systemTemp.createTempSync('spec_forge_sqlite_tab_');
  });

  tearDown(() {
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test(
    'SqliteHybridSearchStore : inspectDiagnostics, optimizeAndVacuum, checkIntegrity, purge & reset',
    () async {
      final dbPath = WorkspaceSearchIndexService.databasePathForWorkspace(
        tempDir.path,
      );
      final store = SqliteHybridSearchStore(dbPath)..open();
      final service = WorkspaceSearchIndexService(
        store: store,
        embeddingProvider: _TabTestEmbeddingProvider(),
      )..initialize();
      addTearDown(service.dispose);

      final proj = SpecForgeProject.fromIdea(
        id: 'p1',
        name: 'Paiements SEPA',
        idea: 'Prélèvement SEPA récurrent',
      ).copyWith(
        businessRules: <BusinessRuleSpec>[
          BusinessRuleSpec(
            id: 'r1',
            code: 'RG-001',
            title: 'Prélèvement mensuel',
            description: 'Exécute le prélèvement SEPA le 5 du mois.',
          ),
        ],
      );
      service.indexProjectNow(proj, triggerVectors: false);
      await service.runVectorPassNow();

      final diag = service.inspectDiagnostics();
      expect(diag.isOpen, isTrue);
      expect(diag.databasePath, dbPath);
      expect(diag.fileSizeBytes, greaterThan(0));
      expect(diag.totalDocs, greaterThanOrEqualTo(2));
      expect(diag.vectorizedDocs, diag.totalDocs);
      expect(diag.vectorDimension, 3);
      expect(diag.countByEntityKind[HybridEntityKind.businessRule], 1);
      expect(diag.projectSummaries, isNotEmpty);

      final integrity = service.checkIntegrity();
      expect(integrity.isOk, isTrue);
      expect(integrity.ftsOk, isTrue);

      final opt = service.optimizeAndVacuum();
      expect(opt.sizeAfterBytes, greaterThan(0));

      service.purgeVectorsOnly();
      final afterPurge = service.inspectDiagnostics();
      expect(afterPurge.totalDocs, diag.totalDocs);
      expect(afterPurge.vectorizedDocs, 0);

      await service.resetDatabaseFile();
      expect(File(dbPath).existsSync(), isTrue);
      expect(service.checkIntegrity().isOk, isTrue);
    },
  );

  testWidgets(
    'SpecForgeSettingsDialog place l’onglet Index SQLite entre IA & Clés API et Style et exécute stats, actions et banc de test',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
        embeddingProvider: _TabTestEmbeddingProvider(),
        useInMemorySearchIndex: true,
        enableAutoSearchIndex: false,
      );
      addTearDown(controller.dispose);
      final demoProject = SpecForgeProject.fromIdea(
        id: 'proj_sepa_tab',
        name: 'Facturation SEPA',
        idea: 'Gestion des prélèvements SEPA mensuels.',
      ).copyWith(
        businessRules: <BusinessRuleSpec>[
          BusinessRuleSpec(
            id: 'r1',
            code: 'RG-001',
            title: 'Prélèvement mensuel',
            description: 'Exécute le prélèvement SEPA le 5 du mois.',
          ),
        ],
      );
      await tester.runAsync(() async {
        controller.searchIndexService.indexProjectNow(
          demoProject,
          triggerVectors: false,
        );
        await controller.runSearchIndexVectorPassNow();
      });

      final geminiKeyCtrl = GeminiFallbackApiKeyController(persist: false);
      addTearDown(geminiKeyCtrl.dispose);
      final themeNotifier = ValueNotifier<AppThemeSettings>(
        const AppThemeSettings(
          themeMode: ThemeMode.dark,
          seedColor: Color(0xFF3F51B5),
        ),
      );
      addTearDown(themeNotifier.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpecForgeSettingsDialog(
              geminiApiKeyController: geminiKeyCtrl,
              workspaceController: controller,
              themeSettingsListenable: themeNotifier,
              onThemeSettingsChanged: (next) => themeNotifier.value = next,
              resolveEnvApiKey: () async => '',
              resolveClaudeEnvApiKey: () async => '',
              resolveOpenAiEnvApiKey: () async => '',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Vérifie l'ordre exact des 4 onglets : Workspace -> IA & Clés API -> Index SQLite -> Style
      final wsX = tester
          .getCenter(find.byKey(const ValueKey('spec-forge-settings-tab-workspace')))
          .dx;
      final aiX = tester
          .getCenter(find.byKey(const ValueKey('spec-forge-settings-tab-gemini')))
          .dx;
      final sqliteX = tester
          .getCenter(find.byKey(const ValueKey('spec-forge-settings-tab-sqlite')))
          .dx;
      final styleX = tester
          .getCenter(find.byKey(const ValueKey('spec-forge-settings-tab-style')))
          .dx;
      expect(wsX, lessThan(aiX));
      expect(aiX, lessThan(sqliteX));
      expect(sqliteX, lessThan(styleX));

      // Ouvre l'onglet Index SQLite
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-sqlite')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('spec-forge-sqlite-index-tab')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('sqlite-kpi-docs')), findsOneWidget);
      expect(find.byKey(const ValueKey('sqlite-kpi-vectors')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('sqlite-kind-breakdown')),
        findsOneWidget,
      );

      // Action : Vérifier l'intégrité
      await tester.tap(find.byKey(const ValueKey('sqlite-integrity-btn')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('sqlite-action-feedback')),
        findsOneWidget,
      );
      expect(find.textContaining('Intégrité OK'), findsOneWidget);

      // Action : Optimiser & Compacter (VACUUM)
      await tester.tap(find.byKey(const ValueKey('sqlite-vacuum-btn')));
      await tester.pumpAndSettle();
      expect(find.textContaining('VACUUM terminé'), findsOneWidget);

      // Banc de test hybride en direct
      await tester.ensureVisible(
        find.byKey(const ValueKey('sqlite-sandbox-query-field')),
      );
      await tester.enterText(
        find.byKey(const ValueKey('sqlite-sandbox-query-field')),
        'facturation',
      );
      await tester.tap(find.byKey(const ValueKey('sqlite-sandbox-run-btn')));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('sqlite-sandbox-summary')),
        findsOneWidget,
      );
      expect(find.textContaining('Facturation SEPA'), findsWidgets);
    },
  );

  test(
    'SpecForgeController bascule automatiquement sur SQLite :memory: pour une sous-classe mémoire de SpecProjectStore',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'spec_forge_inmem_auto_',
      );
      addTearDown(() async {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
      });

      final fakeStoreDir = Directory(
        '${tempDir.path}${Platform.pathSeparator}memory_fake_store',
      );
      final memoryController = SpecForgeController(
        store: _FakeMemorySpecProjectStore(fakeStoreDir),
      );
      addTearDown(memoryController.dispose);
      expect(memoryController.useInMemorySearchIndex, isTrue);
      expect(memoryController.enableAutoSearchIndex, isFalse);

      // L'accès au service SQLite ne doit rien créer sur disque.
      expect(memoryController.searchIndexService.isReady, isTrue);
      expect(fakeStoreDir.existsSync(), isFalse);

      // Un SpecProjectStore standard continue d'utiliser le fichier sur disque.
      final diskController = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(diskController.dispose);
      expect(diskController.useInMemorySearchIndex, isFalse);
      expect(diskController.enableAutoSearchIndex, isTrue);

      // Les overrides explicites restent respectés.
      final forcedDiskController = SpecForgeController(
        store: _FakeMemorySpecProjectStore(fakeStoreDir),
        useInMemorySearchIndex: false,
        enableAutoSearchIndex: true,
      );
      addTearDown(forcedDiskController.dispose);
      expect(forcedDiskController.useInMemorySearchIndex, isFalse);
      expect(forcedDiskController.enableAutoSearchIndex, isTrue);
    },
  );
}

class _FakeMemorySpecProjectStore extends SpecProjectStore {
  _FakeMemorySpecProjectStore(super.rootDirectory);
}

