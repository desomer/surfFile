/// Point d'entrée de l'application autonome `super_spec_forge`.
///
/// Initialise la clé API Gemini via [resolveGeminiApiKey], charge le dernier
/// projet depuis [SpecProjectStore] et lance [SuperSpecForgeApp].
library;

import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:super_container_layout/super_container_layout.dart';

import 'super_spec_forge.dart';

/// Lance l'application autonome `SuperSpecForge` en capturant les journaux et erreurs.
void main() {
  FlutterError.onError = (FlutterErrorDetails details) {
    final message = '[FLUTTER ERROR] ${details.exceptionAsString()}';
    saveError(message, details.stack);
    FlutterError.dumpErrorToConsole(details);
  };

  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      final geminiKey = await resolveGeminiApiKey();
      final claudeKey = await resolveClaudeApiKey();
      final openAiKey = await resolveOpenAiApiKey();
      if (!dotenv.isInitialized) {
        dotenv.loadFromString(envString: '', isOptional: true);
      }
      final fallbackGeminiKeyController = GeminiFallbackApiKeyController();
      await fallbackGeminiKeyController.load();
      final claudeKeyController = ClaudeFallbackApiKeyController();
      await claudeKeyController.load();
      final openAiKeyController = OpenAiFallbackApiKeyController();
      await openAiKeyController.load();
      final aiProviderController = SpecAiProviderSettingsController();
      await aiProviderController.load();

      switch (aiProviderController.value.provider) {
        case SpecAiProvider.gemini:
          if (geminiKey.isNotEmpty || fallbackGeminiKeyController.hasFallbackKey) {
            unawaited(
              const GeminiSpecAiService().warmUp(SpecForgeStage.vision),
            );
          }
        case SpecAiProvider.claudeApi:
          if (claudeKey.isNotEmpty || claudeKeyController.hasKey) {
            unawaited(
              const ClaudeRestSpecAiService().warmUp(SpecForgeStage.vision),
            );
          }
        case SpecAiProvider.claudeCli:
          break;
        case SpecAiProvider.openAi:
          final openAiBaseUrl = aiProviderController.value.openAiBaseUrl;
          final isCustomOpenAi =
              openAiBaseUrl.trim().isNotEmpty &&
              !OpenAiRestClient.isOfficialOpenAiEndpoint(openAiBaseUrl);
          if (isCustomOpenAi ||
              openAiKey.isNotEmpty ||
              openAiKeyController.hasKey) {
            unawaited(
              const OpenAiRestSpecAiService().warmUp(SpecForgeStage.vision),
            );
          }
      }
      // Contournement Flutter Windows (flutter/flutter#182444) : les Tooltips
      // dans les ListView corrompent ui::AXTree et font planter le processus
      // nativement (STATUS_FATAL_USER_CALLBACK_EXCEPTION) lors des mises à jour.
      Widget app = SuperSpecForgeApp(
        geminiApiKeyController: fallbackGeminiKeyController,
        aiProviderController: aiProviderController,
        claudeApiKeyController: claudeKeyController,
        openAiApiKeyController: openAiKeyController,
      );
      if (!kIsWeb && Platform.isWindows) {
        app = ExcludeSemantics(child: app);
      }
      runApp(app);
    },
    (error, stack) {
      final message = '[DART ERROR] $error\n$stack';
      saveError(message, stack);
      FlutterError.dumpErrorToConsole(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    },
    zoneSpecification: ZoneSpecification(
      print: (self, parent, zone, line) {
        saveLog(line, null);
        parent.print(zone, line);
      },
    ),
  );
}

/// Widget racine de l'application `SuperSpecForge`.
class SuperSpecForgeApp extends StatefulWidget {
  /// Couleur principale (seed) par défaut de `SuperSpecForge`.
  static const Color defaultSeedColor = Color(0xFF3F51B5);

  /// Crée l'application avec un contrôleur optionnel (utile pour les tests).
  const SuperSpecForgeApp({
    this.controller,
    this.gitService,
    this.mcpServerController,
    this.persistMcpSettings = true,
    this.restoreLastProject = true,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.pickDirectory,
    this.markdownViewerSurfaceBuilder,
    this.markdownBrowserLauncher,
    this.initialThemeMode,
    this.initialSeedColor,
    this.persistThemeSettings = true,
    this.initialUiScale,
    this.persistUiScale = true,
    this.initialPrism,
    this.prismController,
    this.persistPrism = true,
    this.recentPagesController,
    this.pageVisibilityController,
    this.persistPageVisibility = true,
    this.geminiApiKeyController,
    this.geminiApiKeyStorage,
    this.persistGeminiApiKey = true,
    this.aiProviderController,
    this.persistAiProviderSettings = true,
    this.claudeApiKeyController,
    this.claudeApiKeyStorage,
    this.persistClaudeApiKey = true,
    this.claudeCliClient,
    this.openAiApiKeyController,
    this.openAiApiKeyStorage,
    this.persistOpenAiApiKey = true,
    this.openAiClient,
    super.key,
  });

  /// Contrôleur injectable pour les tests ou l'intégration hôte.
  final SpecForgeController? controller;

  /// Service Git injectable pour le badge et la page Versions.
  final SpecGitService? gitService;

  /// Contrôleur injectable du serveur MCP local pour l'onglet MCP du rail.
  final SpecMcpServerController? mcpServerController;

  /// Persiste localement la configuration du serveur MCP via `SharedPreferences`.
  final bool persistMcpSettings;

  /// Indique si le dernier projet actif doit être rechargé automatiquement.
  final bool restoreLastProject;

  /// Sélecteur optionnel de pièces jointes pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers pour le chat IA.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant la présence d'un média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images/fichiers du presse-papiers sur `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Sélecteur de dossier personnalisable pour le choix du workspace Git.
  final DirectoryPickerCallback? pickDirectory;

  /// Substitut optionnel de la WebView dans le visualiseur Markdown/Mermaid (tests).
  final SpecMarkdownViewerSurfaceBuilder? markdownViewerSurfaceBuilder;

  /// Lanceur navigateur optionnel pour le visualiseur Markdown/Mermaid (tests).
  final SpecMarkdownBrowserLauncher? markdownBrowserLauncher;

  /// Mode de thème initial optionnel (`ThemeMode.system` par défaut).
  final ThemeMode? initialThemeMode;

  /// Couleur seed initiale optionnelle ([defaultSeedColor] par défaut).
  final Color? initialSeedColor;

  /// Persiste localement les préférences de thème via `SharedPreferences`.
  final bool persistThemeSettings;

  /// Facteur d'échelle IHM initial optionnel (`1.0` par défaut).
  final double? initialUiScale;

  /// Persiste localement la taille de l'IHM via `SharedPreferences`.
  final bool persistUiScale;

  /// Prisme de visualisation/utilisation initial optionnel (`Architect · Normal` par défaut).
  final SpecForgePrism? initialPrism;

  /// Contrôleur injectable du prisme de visualisation/utilisation.
  final SpecForgePrismController? prismController;

  /// Persiste localement le prisme actif via `SharedPreferences`.
  final bool persistPrism;

  /// Contrôleur injectable des pages récentes.
  final SpecForgeRecentPagesController? recentPagesController;

  /// Contrôleur injectable de visibilité par page et par profil métier.
  final SpecForgePageVisibilityController? pageVisibilityController;

  /// Persiste localement les réglages de visibilité par page via `SharedPreferences`.
  final bool persistPageVisibility;

  /// Contrôleur injectable pour la clé API Gemini de repli.
  final GeminiFallbackApiKeyController? geminiApiKeyController;

  /// Stockage sécurisé injectable pour la clé API Gemini de repli (tests).
  final GeminiApiKeyStorage? geminiApiKeyStorage;

  /// Persiste localement la clé API Gemini de repli.
  final bool persistGeminiApiKey;

  /// Contrôleur injectable pour le fournisseur IA actif et le chemin CLI Claude.
  final SpecAiProviderSettingsController? aiProviderController;

  /// Persiste localement les réglages du fournisseur IA via `SharedPreferences`.
  final bool persistAiProviderSettings;

  /// Contrôleur injectable pour la clé API Anthropic (Claude).
  final ClaudeFallbackApiKeyController? claudeApiKeyController;

  /// Stockage sécurisé injectable pour la clé API Anthropic (tests).
  final GeminiApiKeyStorage? claudeApiKeyStorage;

  /// Persiste localement la clé API Anthropic.
  final bool persistClaudeApiKey;

  /// Client CLI Claude optionnel pour le diagnostic de disponibilité (tests).
  final ClaudeCliClient? claudeCliClient;

  /// Contrôleur injectable pour la clé API OpenAI / compatible.
  final OpenAiFallbackApiKeyController? openAiApiKeyController;

  /// Stockage sécurisé injectable pour la clé API OpenAI / compatible (tests).
  final GeminiApiKeyStorage? openAiApiKeyStorage;

  /// Persiste localement la clé API OpenAI / compatible.
  final bool persistOpenAiApiKey;

  /// Client REST OpenAI / compatible optionnel pour le test de connexion (tests).
  final OpenAiRestClient? openAiClient;

  @override
  State<SuperSpecForgeApp> createState() => _SuperSpecForgeAppState();
}

class _SuperSpecForgeAppState extends State<SuperSpecForgeApp> {
  late final SpecForgeController _controller;
  late final bool _ownsController;
  late final AppThemeSettingsController _themeController;
  late final SpecForgeUiScaleController _uiScaleController;
  late final SpecForgePrismController _prismController;
  late final bool _ownsPrismController;
  late final SpecForgeRecentPagesController _recentPagesController;
  late final bool _ownsRecentPagesController;
  late final SpecForgePageVisibilityController _pageVisibilityController;
  late final bool _ownsPageVisibilityController;
  late final GeminiFallbackApiKeyController _geminiApiKeyController;
  late final bool _ownsGeminiApiKeyController;
  late final SpecAiProviderSettingsController _aiProviderController;
  late final bool _ownsAiProviderController;
  late final ClaudeFallbackApiKeyController _claudeApiKeyController;
  late final bool _ownsClaudeApiKeyController;
  late final OpenAiFallbackApiKeyController _openAiApiKeyController;
  late final bool _ownsOpenAiApiKeyController;
  late final SpecMcpServerController _mcpServerController;
  late final bool _ownsMcpServerController;

  void _syncAiProviderToController() {
    final settings = _aiProviderController.value;
    _controller.setAiProviderSettings(settings);
  }

  void _syncPrismToController() {
    _controller.setPrism(_prismController.value);
  }

  @override
  void initState() {
    super.initState();
    _themeController = AppThemeSettingsController(
      defaultSeedColor: SuperSpecForgeApp.defaultSeedColor,
      defaultThemeMode: ThemeMode.system,
      initialThemeMode: widget.initialThemeMode,
      initialSeedColor: widget.initialSeedColor,
      storageKeyPrefix: 'super_spec_forge.theme',
      persist: widget.persistThemeSettings,
    );
    unawaited(_themeController.load());
    _uiScaleController = SpecForgeUiScaleController(
      initialScale: widget.initialUiScale,
      persist: widget.persistUiScale,
    );
    unawaited(_uiScaleController.load());
    _ownsPrismController = widget.prismController == null;
    _prismController =
        widget.prismController ??
        SpecForgePrismController(
          initialPrism: widget.initialPrism,
          persist: widget.persistPrism,
        );
    if (_ownsPrismController) {
      unawaited(_prismController.load());
    }
    _ownsRecentPagesController = widget.recentPagesController == null;
    _recentPagesController =
        widget.recentPagesController ??
        SpecForgeRecentPagesController(persist: widget.persistPrism);
    if (_ownsRecentPagesController) {
      unawaited(_recentPagesController.load());
    }
    _ownsPageVisibilityController = widget.pageVisibilityController == null;
    _pageVisibilityController =
        widget.pageVisibilityController ??
        SpecForgePageVisibilityController(
          persist: widget.persistPageVisibility,
        );
    if (_ownsPageVisibilityController) {
      unawaited(_pageVisibilityController.load());
    }
    _ownsGeminiApiKeyController = widget.geminiApiKeyController == null;
    _geminiApiKeyController =
        widget.geminiApiKeyController ??
        GeminiFallbackApiKeyController(
          storage: widget.geminiApiKeyStorage,
          persist: widget.persistGeminiApiKey,
        );
    if (_ownsGeminiApiKeyController) {
      unawaited(_geminiApiKeyController.load());
    }
    _ownsAiProviderController = widget.aiProviderController == null;
    _aiProviderController =
        widget.aiProviderController ??
        SpecAiProviderSettingsController(
          persist: widget.persistAiProviderSettings,
        );
    _ownsClaudeApiKeyController = widget.claudeApiKeyController == null;
    _claudeApiKeyController =
        widget.claudeApiKeyController ??
        ClaudeFallbackApiKeyController(
          storage: widget.claudeApiKeyStorage,
          persist: widget.persistClaudeApiKey,
        );
    if (_ownsClaudeApiKeyController) {
      unawaited(_claudeApiKeyController.load());
    }
    _ownsOpenAiApiKeyController = widget.openAiApiKeyController == null;
    _openAiApiKeyController =
        widget.openAiApiKeyController ??
        OpenAiFallbackApiKeyController(
          storage: widget.openAiApiKeyStorage,
          persist: widget.persistOpenAiApiKey,
        );
    if (_ownsOpenAiApiKeyController) {
      unawaited(_openAiApiKeyController.load());
    }
    _ownsController = widget.controller == null;
    _controller =
        widget.controller ??
        SpecForgeController(
          initialAiProvider: _aiProviderController.value.provider,
        );
    _syncAiProviderToController();
    _aiProviderController.addListener(_syncAiProviderToController);
    _syncPrismToController();
    _prismController.addListener(_syncPrismToController);
    if (_ownsAiProviderController) {
      unawaited(_aiProviderController.load());
    }
    _ownsMcpServerController = widget.mcpServerController == null;
    _mcpServerController =
        widget.mcpServerController ??
        SpecMcpServerController(
          specController: _controller,
          persist: widget.persistMcpSettings,
        );
    if (_ownsMcpServerController) {
      unawaited(_mcpServerController.load());
    }
    unawaited(
      _controller.initialize(restoreLastProject: widget.restoreLastProject),
    );
  }

  @override
  void dispose() {
    _aiProviderController.removeListener(_syncAiProviderToController);
    _prismController.removeListener(_syncPrismToController);
    if (_ownsAiProviderController) {
      _aiProviderController.dispose();
    }
    if (_ownsClaudeApiKeyController) {
      _claudeApiKeyController.dispose();
    }
    if (_ownsOpenAiApiKeyController) {
      _openAiApiKeyController.dispose();
    }
    if (_ownsGeminiApiKeyController) {
      _geminiApiKeyController.dispose();
    }
    if (_ownsPageVisibilityController) {
      _pageVisibilityController.dispose();
    }
    if (_ownsPrismController) {
      _prismController.dispose();
    }
    if (_ownsRecentPagesController) {
      _recentPagesController.dispose();
    }
    _uiScaleController.dispose();
    _themeController.dispose();
    if (_ownsMcpServerController) {
      _mcpServerController.dispose();
    }
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  ThemeData _buildThemeData(Color seedColor, Brightness brightness) {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      appBarTheme: const AppBarTheme(toolbarHeight: 40),
      cardTheme: SpecForgeGlass.cardTheme(colorScheme),
      dialogTheme: const DialogThemeData(
        insetPadding: EdgeInsets.all(20),
        constraints: BoxConstraints(maxWidth: 1440),
      ),
      snackBarTheme: const SnackBarThemeData(showCloseIcon: true),
      tooltipTheme: SpecForgeTooltipTheme.build(colorScheme),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeSettings>(
      valueListenable: _themeController,
      builder: (context, themeSettings, _) {
        return MaterialApp(
          title: 'SpecForge by Gauthier Desomer',
          debugShowCheckedModeBanner: false,
          theme: _buildThemeData(themeSettings.seedColor, Brightness.light),
          darkTheme: _buildThemeData(themeSettings.seedColor, Brightness.dark),
          themeMode: themeSettings.themeMode,
          builder: (context, child) {
            if (child == null) return const SizedBox.shrink();
            return SpecForgeUiScaleViewport(
              controller: _uiScaleController,
              child: child,
            );
          },
          home: ReverseImportApprovalHost(
            approvals: _mcpServerController.approvals,
            pickDirectory: widget.pickDirectory,
            child: SpecForgeShell(
              controller: _controller,
              gitService: widget.gitService,
              mcpServerController: _mcpServerController,
              pickAttachments: widget.pickAttachments,
              pasteAttachments: widget.pasteAttachments,
              hasClipboardMedia: widget.hasClipboardMedia,
              pasteClipboardMedia: widget.pasteClipboardMedia,
              pickDirectory: widget.pickDirectory,
              markdownViewerSurfaceBuilder: widget.markdownViewerSurfaceBuilder,
              markdownBrowserLauncher: widget.markdownBrowserLauncher,
              themeSettings: _themeController,
              defaultSeedColor: SuperSpecForgeApp.defaultSeedColor,
              onThemeSettingsChanged: _themeController.update,
              uiScaleController: _uiScaleController,
              prismController: _prismController,
              recentPagesController: _recentPagesController,
              pageVisibilityController: _pageVisibilityController,
              geminiApiKeyController: _geminiApiKeyController,
              aiProviderController: _aiProviderController,
              claudeApiKeyController: _claudeApiKeyController,
              claudeCliClient: widget.claudeCliClient,
              openAiApiKeyController: _openAiApiKeyController,
              openAiClient: widget.openAiClient,
            ),
          ),
        );
      },
    );
  }
}
