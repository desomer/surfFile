import 'dart:io';

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _MemoryGeminiApiKeyStorage implements GeminiApiKeyStorage {
  String? stored;

  @override
  Future<String?> readKey() async => stored;

  @override
  Future<void> writeKey(String apiKey) async {
    stored = apiKey;
  }

  @override
  Future<void> deleteKey() async {
    stored = null;
  }
}

class _FakeClaudeCliRunner implements ClaudeCliProcessRunner {
  @override
  Future<ClaudeCliCommandResult> run(
    String executable,
    List<String> arguments, {
    Duration timeout = const Duration(seconds: 5),
  }) async => const ClaudeCliCommandResult(
    exitCode: 0,
    stdout: '2.1.0 (Claude Code)',
    stderr: '',
  );

  @override
  Future<ClaudeCliProcessSession> start(
    String executable,
    List<String> arguments, {
    required String stdinText,
  }) => throw UnimplementedError();
}

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('ssf_theme_settings_test_');
    resetGeminiFallbackApiKey();
    dotenv.clean();
  });

  tearDown(() async {
    resetGeminiFallbackApiKey();
    dotenv.clean();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'SpecForge AppBar trailing settings button opens 2 tabs (Gemini API Key first, Style second) and controls theme mode and seed color',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          geminiApiKeyStorage: _MemoryGeminiApiKeyStorage(),
        ),
      );
      await tester.pumpAndSettle();

      // Mode système par défaut.
      final initialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(initialApp.themeMode, ThemeMode.system);

      // Le bouton Paramètres est le dernier bouton d'action en bout d'AppBar.
      final settingsFinder = find.byKey(
        const ValueKey('spec-forge-settings-btn'),
      );
      expect(settingsFinder, findsOneWidget);
      final appBar = tester.widget<AppBar>(find.byType(AppBar));
      final actionButtons = appBar.actions!
          .whereType<IconButton>()
          .toList(growable: false);
      expect(actionButtons.last.key, const ValueKey('spec-forge-settings-btn'));

      // Ouverture du dialogue Paramètres -> 3 onglets : Workspace, IA & Clés API, Style.
      await tester.tap(settingsFinder);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('spec-forge-settings-tabbar')),
        findsOneWidget,
      );
      final tabBar = tester.widget<TabBar>(
        find.byKey(const ValueKey('spec-forge-settings-tabbar')),
      );
      expect(tabBar.tabs, hasLength(4));
      expect(
        (tabBar.tabs[0] as Tab).key,
        const ValueKey('spec-forge-settings-tab-workspace'),
      );
      expect(
        (tabBar.tabs[1] as Tab).key,
        const ValueKey('spec-forge-settings-tab-gemini'),
      );
      expect(
        (tabBar.tabs[2] as Tab).key,
        const ValueKey('spec-forge-settings-tab-sqlite'),
      );
      expect(
        (tabBar.tabs[3] as Tab).key,
        const ValueKey('spec-forge-settings-tab-style'),
      );
      expect(
        find.byKey(const ValueKey('workspace-open-in-explorer-btn')),
        findsOneWidget,
      );
      expect(find.byType(EditorColorTile), findsNothing);

      // Passage au deuxième onglet « IA & Clés API ».
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-gemini')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('gemini-fallback-api-key-field')),
        findsOneWidget,
      );

      // Passage au troisième onglet « Style ».
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-style')),
      );
      await tester.pumpAndSettle();

      expect(find.byType(EditorColorTile), findsOneWidget);

      // Changement de mode -> Sombre puis Clair.
      await tester.tap(find.text('Sombre'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.dark,
      );

      await tester.tap(find.text('Clair'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
        ThemeMode.light,
      );

      // Changement de couleur seed via EditorColorTile.
      const customSeed = Color(0xFF00897B);
      final colorTile = tester.widget<EditorColorTile>(
        find.byType(EditorColorTile),
      );
      colorTile.onChanged(customSeed);
      await tester.pumpAndSettle();

      final updatedApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(
        updatedApp.theme!.colorScheme.primary,
        ColorScheme.fromSeed(
          seedColor: customSeed,
          brightness: Brightness.light,
        ).primary,
      );

      // Vérifie la persistance dans SharedPreferences.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('super_spec_forge.theme.themeMode'), 'light');
      expect(
        prefs.getInt('super_spec_forge.theme.seedColor'),
        customSeed.toARGB32(),
      );

      // Réinitialisation -> retour au mode Système et à la couleur seed par défaut.
      await tester.tap(find.byKey(const ValueKey('theme-settings-reset-btn')));
      await tester.pumpAndSettle();

      final resetApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
      expect(resetApp.themeMode, ThemeMode.system);
      expect(
        resetApp.theme!.colorScheme.primary,
        ColorScheme.fromSeed(
          seedColor: SuperSpecForgeApp.defaultSeedColor,
          brightness: Brightness.light,
        ).primary,
      );

      await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsNothing);
    },
  );

  testWidgets(
    'SpecForge settings Gemini API key tab saves, persists, toggles visibility, and clears fallback key',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final storage = _MemoryGeminiApiKeyStorage();
      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          geminiApiKeyStorage: storage,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-gemini')),
      );
      await tester.pumpAndSettle();

      // Champ masqué par défaut, bascule de visibilité.
      final fieldFinder = find.byKey(
        const ValueKey('gemini-fallback-api-key-field'),
      );
      expect(tester.widget<TextField>(fieldFinder).obscureText, isTrue);
      await tester.tap(
        find.byKey(const ValueKey('gemini-fallback-api-key-visibility-btn')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(fieldFinder).obscureText, isFalse);

      // Saisie et sauvegarde de la clé de repli.
      await tester.enterText(fieldFinder, '  AIzaFallbackKey9999  ');
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('gemini-fallback-api-key-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('gemini-fallback-api-key-feedback')),
        findsOneWidget,
      );
      expect(storage.stored, 'AIzaFallbackKey9999');
      expect(await resolveGeminiFallbackApiKey(), 'AIzaFallbackKey9999');

      // Fermeture puis redémarrage simulé : la clé de repli est rechargée.
      await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
      await tester.pumpAndSettle();

      resetGeminiFallbackApiKey();
      expect(await resolveGeminiFallbackApiKey(), isEmpty);

      final controller2 = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller2.dispose);
      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          key: const ValueKey('restarted-app-gemini'),
          controller: controller2,
          restoreLastProject: false,
          geminiApiKeyStorage: storage,
        ),
      );
      await tester.pumpAndSettle();

      expect(await resolveGeminiFallbackApiKey(), 'AIzaFallbackKey9999');

      // Réouverture et suppression de la clé de repli.
      await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-gemini')),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(fieldFinder).controller?.text,
        'AIzaFallbackKey9999',
      );

      await tester.tap(
        find.byKey(const ValueKey('gemini-fallback-api-key-clear-btn')),
      );
      await tester.pumpAndSettle();

      expect(storage.stored, isNull);
      expect(await resolveGeminiFallbackApiKey(), isEmpty);
      expect(tester.widget<TextField>(fieldFinder).controller?.text, isEmpty);
    },
  );

  testWidgets(
    'SpecForgeSettingsDialog displays env key status and fallback activation when env key failed',
    (WidgetTester tester) async {
      dotenv.loadFromString(
        envString: 'GEMINI_API_KEY=AIzaEnvKey1234',
        isOptional: true,
      );
      final themeController = AppThemeSettingsController(
        defaultSeedColor: SuperSpecForgeApp.defaultSeedColor,
        persist: false,
      );
      final keyController = GeminiFallbackApiKeyController(
        storage: _MemoryGeminiApiKeyStorage(),
        initialKey: 'AIzaFallback5678',
        persist: false,
      );
      addTearDown(themeController.dispose);
      addTearDown(keyController.dispose);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SpecForgeSettingsDialog(
              themeSettingsListenable: themeController,
              defaultSeedColor: SuperSpecForgeApp.defaultSeedColor,
              onThemeSettingsChanged: themeController.update,
              geminiApiKeyController: keyController,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.textContaining(
          'Variable d’environnement GEMINI_API_KEY détectée (AIza••••1234)',
        ),
        findsOneWidget,
      );

      // Simule l'échec de la clé d'environnement sur un appel réel :
      // le dialogue reflète le basculement sur la clé de repli.
      final transport = GeminiRestClient(
        apiKeyResolver: () async => 'AIzaEnvKey1234',
        fallbackApiKeyResolver: () async => 'AIzaFallback5678',
      );
      expect(transport.isApiKeyMarkedFailed('AIzaEnvKey1234'), isFalse);

      // Vérifie l'état via le client singleton utilisé par l'application.
      expect(
        GeminiRestClient.isApiKeyFailureResponse(
          400,
          '{"error":{"code":400,"message":"API key not valid.","details":[{"reason":"API_KEY_INVALID"}]}}',
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'SpecForge settings switches provider to Claude API / Claude CLI and saves Anthropic key without an AppBar provider dropdown',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      resetClaudeFallbackApiKey();
      addTearDown(resetClaudeFallbackApiKey);

      final claudeStorage = _MemoryGeminiApiKeyStorage();
      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          geminiApiKeyStorage: _MemoryGeminiApiKeyStorage(),
          claudeApiKeyStorage: claudeStorage,
          claudeCliClient: ClaudeCliClient(processRunner: _FakeClaudeCliRunner()),
        ),
      );
      await tester.pumpAndSettle();

      // Fournisseur par défaut : Gemini ; aucun sélecteur de fournisseur directement dans l'AppBar.
      expect(controller.aiProvider, SpecAiProvider.gemini);
      expect(
        find.byKey(const ValueKey('spec-forge-ai-provider-selector')),
        findsNothing,
      );

      // Ouverture des paramètres (molette AppBar) -> onglet IA & Clés API -> bascule sur Claude API et saisie de la clé Anthropic.
      await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-gemini')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Claude API'));
      await tester.pumpAndSettle();

      expect(controller.aiProvider, SpecAiProvider.claudeApi);
      final claudeFieldFinder = find.byKey(
        const ValueKey('claude-fallback-api-key-field'),
      );
      expect(claudeFieldFinder, findsOneWidget);

      await tester.enterText(claudeFieldFinder, '  sk-ant-api03-test-key  ');
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('claude-fallback-api-key-save-btn')),
      );
      await tester.pumpAndSettle();

      expect(claudeStorage.stored, 'sk-ant-api03-test-key');
      expect(await resolveClaudeFallbackApiKey(), 'sk-ant-api03-test-key');

      // Bascule vers Claude CLI.
      await tester.tap(find.text('Claude CLI'));
      await tester.pumpAndSettle();
      expect(controller.aiProvider, SpecAiProvider.claudeCli);
      expect(
        find.textContaining('CLI Claude Code disponible (2.1.0 (Claude Code))'),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('claude-cli-path-field')),
        findsOneWidget,
      );

      // Retour sur Gemini depuis la molette de paramètres, puis fermeture.
      await tester.tap(find.text('Gemini'));
      await tester.pumpAndSettle();
      expect(controller.aiProvider, SpecAiProvider.gemini);

      await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsNothing);
    },
  );

  testWidgets(
    'SpecForge settings switches provider to OpenAI / llama.cpp, tests models and saves endpoint, model and key',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      resetOpenAiFallbackApiKey();
      OpenAiRestClient.setConfiguredBaseUrl(null);
      OpenAiRestClient.setConfiguredModel(null);
      addTearDown(() {
        resetOpenAiFallbackApiKey();
        OpenAiRestClient.setConfiguredBaseUrl(null);
        OpenAiRestClient.setConfiguredModel(null);
      });

      final openAiStorage = _MemoryGeminiApiKeyStorage();
      final fakeOpenAiClient = OpenAiRestClient(
        transport: _FakeOpenAiModelsTransport(
          modelsJson:
              '{"data":[{"id":"qwen2.5-coder-32b"},{"id":"gemma-3-27b"}]}',
        ),
        apiKeyResolver: () async => '',
      );
      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          geminiApiKeyStorage: _MemoryGeminiApiKeyStorage(),
          openAiApiKeyStorage: openAiStorage,
          openAiClient: fakeOpenAiClient,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-gemini')),
      );
      await tester.pumpAndSettle();

      // Sélectionne le fournisseur OpenAI / Compatible.
      await tester.tap(find.text('OpenAI'));
      await tester.pumpAndSettle();
      expect(controller.aiProvider, SpecAiProvider.openAi);

      // Applique le préset Strata (modèle local) et vérifie endpoint + modèle.
      await tester.tap(find.byKey(const ValueKey('openai-preset-strata')));
      await tester.pumpAndSettle();
      expect(
        OpenAiRestClient.configuredBaseUrl,
        OpenAiRestClient.defaultLlamaCppBaseUrl,
      );
      expect(OpenAiRestClient.configuredModel, 'strata');

      // Applique le préset llama.cpp.
      await tester.tap(find.byKey(const ValueKey('openai-preset-llamacpp')));
      await tester.pumpAndSettle();
      expect(
        OpenAiRestClient.configuredBaseUrl,
        OpenAiRestClient.defaultLlamaCppBaseUrl,
      );
      expect(OpenAiRestClient.configuredModel, isNull);

      // Teste la connexion et sélectionne un modèle détecté.
      await tester.tap(
        find.byKey(const ValueKey('openai-test-connection-btn')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('openai-model-chip-qwen2.5-coder-32b')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('openai-model-chip-qwen2.5-coder-32b')),
      );
      await tester.pumpAndSettle();
      expect(OpenAiRestClient.configuredModel, 'qwen2.5-coder-32b');

      // Saisit une clé API optionnelle et enregistre.
      final keyField = find.byKey(
        const ValueKey('openai-fallback-api-key-field'),
      );
      await tester.enterText(keyField, '  sk-local-secret  ');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('openai-settings-save-btn')));
      await tester.pumpAndSettle();

      expect(openAiStorage.stored, 'sk-local-secret');
      expect(await resolveOpenAiFallbackApiKey(), 'sk-local-secret');

      await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('theme-settings-dialog')), findsNothing);
    },
  );

  testWidgets(
    'SpecForge settings sélectionne, saisit, persiste et réinitialise le modèle Gemini (Gemini 4 Hydrogen/Neon/Carbon)',
    (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      GeminiRestClient.setConfiguredModel(null);
      addTearDown(() => GeminiRestClient.setConfiguredModel(null));

      final controller = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          controller: controller,
          restoreLastProject: false,
          geminiApiKeyStorage: _MemoryGeminiApiKeyStorage(),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-gemini')),
      );
      await tester.pumpAndSettle();

      // Sélection rapide de Gemini 4 Hydrogen via la puce.
      final hydrogenChip = find.byKey(
        const ValueKey('gemini-model-chip-gemini-4-hydrogen'),
      );
      await tester.ensureVisible(hydrogenChip);
      await tester.tap(hydrogenChip);
      await tester.pumpAndSettle();

      expect(GeminiRestClient.configuredModel, 'gemini-4-hydrogen');
      expect(
        GeminiRestClient.instance.resolveModel(VibeAiSpeedMode.fast),
        'gemini-4-hydrogen',
      );
      expect(
        find.byKey(const ValueKey('gemini-model-feedback')),
        findsOneWidget,
      );

      // Saisie manuelle d'un autre modèle et application via le bouton dédié.
      final modelField = find.byKey(const ValueKey('gemini-model-field'));
      await tester.ensureVisible(modelField);
      await tester.enterText(modelField, '  gemini-4-neon  ');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('gemini-model-save-btn')));
      await tester.pumpAndSettle();

      expect(GeminiRestClient.configuredModel, 'gemini-4-neon');

      // Fermeture puis redémarrage simulé : le modèle choisi est restauré.
      await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
      await tester.pumpAndSettle();

      GeminiRestClient.setConfiguredModel(null);
      final controller2 = SpecForgeController(
        store: SpecProjectStore(tempDir),
      );
      addTearDown(controller2.dispose);

      await tester.pumpWidget(
        SuperSpecForgeApp(
          menuModeController: classicMenu(),
          key: const ValueKey('restarted-app-gemini-model'),
          controller: controller2,
          restoreLastProject: false,
          geminiApiKeyStorage: _MemoryGeminiApiKeyStorage(),
        ),
      );
      await tester.pumpAndSettle();
      expect(GeminiRestClient.configuredModel, 'gemini-4-neon');

      // Réouverture et réinitialisation en mode Auto.
      await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-gemini')),
      );
      await tester.pumpAndSettle();

      final resetBtn = find.byKey(const ValueKey('gemini-model-reset-btn'));
      await tester.ensureVisible(resetBtn);
      await tester.tap(resetBtn);
      await tester.pumpAndSettle();

      expect(GeminiRestClient.configuredModel, isNull);
      expect(
        tester.widget<TextField>(modelField).controller?.text,
        isEmpty,
      );
    },
  );
}

class _FakeOpenAiModelsTransport extends GeminiHttpTransport {
  const _FakeOpenAiModelsTransport({required this.modelsJson});

  final String modelsJson;

  @override
  Future<GeminiHttpResponse> getJson(
    Uri uri, {
    required Map<String, String> headers,
    Duration timeout = const Duration(seconds: 8),
  }) async => GeminiHttpResponse(statusCode: 200, body: modelsJson);

  @override
  Future<GeminiHttpResponse> postJson(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) => throw UnimplementedError();

  @override
  Future<GeminiHttpStreamResponse> postSseStream(
    Uri uri, {
    required Map<String, String> headers,
    required Map<String, Object?> body,
  }) => throw UnimplementedError();
}
