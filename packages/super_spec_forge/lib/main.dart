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
      if (!dotenv.isInitialized) {
        dotenv.loadFromString(envString: '', isOptional: true);
      }
      if (geminiKey.isNotEmpty) {
        unawaited(
          const GeminiSpecAiService().warmUp(SpecForgeStage.vision),
        );
      }
      // Contournement Flutter Windows (flutter/flutter#182444) : les Tooltips
      // dans les ListView corrompent ui::AXTree et font planter le processus
      // nativement (STATUS_FATAL_USER_CALLBACK_EXCEPTION) lors des mises à jour.
      Widget app = const SuperSpecForgeApp();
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
    this.restoreLastProject = true,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.pickDirectory,
    this.initialThemeMode,
    this.initialSeedColor,
    this.persistThemeSettings = true,
    this.initialUiScale,
    this.persistUiScale = true,
    super.key,
  });

  /// Contrôleur injectable pour les tests ou l'intégration hôte.
  final SpecForgeController? controller;

  /// Service Git injectable pour l'onglet Git du rail.
  final SpecGitService? gitService;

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

  @override
  State<SuperSpecForgeApp> createState() => _SuperSpecForgeAppState();
}

class _SuperSpecForgeAppState extends State<SuperSpecForgeApp> {
  late final SpecForgeController _controller;
  late final bool _ownsController;
  late final AppThemeSettingsController _themeController;
  late final SpecForgeUiScaleController _uiScaleController;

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
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? SpecForgeController();
    unawaited(
      _controller.initialize(restoreLastProject: widget.restoreLastProject),
    );
  }

  @override
  void dispose() {
    _uiScaleController.dispose();
    _themeController.dispose();
    if (_ownsController) {
      _controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeSettings>(
      valueListenable: _themeController,
      builder: (context, themeSettings, _) {
        return MaterialApp(
          title: 'SpecForge by Gauthier Desomer',
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: themeSettings.seedColor,
            brightness: Brightness.light,
            appBarTheme: const AppBarTheme(toolbarHeight: 40),
            snackBarTheme: const SnackBarThemeData(showCloseIcon: true),
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorSchemeSeed: themeSettings.seedColor,
            brightness: Brightness.dark,
            appBarTheme: const AppBarTheme(toolbarHeight: 40),
            snackBarTheme: const SnackBarThemeData(showCloseIcon: true),
          ),
          themeMode: themeSettings.themeMode,
          builder: (context, child) {
            if (child == null) return const SizedBox.shrink();
            return SpecForgeUiScaleViewport(
              controller: _uiScaleController,
              child: child,
            );
          },
          home: SpecForgeShell(
            controller: _controller,
            gitService: widget.gitService,
            pickAttachments: widget.pickAttachments,
            pasteAttachments: widget.pasteAttachments,
            hasClipboardMedia: widget.hasClipboardMedia,
            pasteClipboardMedia: widget.pasteClipboardMedia,
            pickDirectory: widget.pickDirectory,
            themeSettings: _themeController,
            defaultSeedColor: SuperSpecForgeApp.defaultSeedColor,
            onThemeSettingsChanged: _themeController.update,
            uiScaleController: _uiScaleController,
          ),
        );
      },
    );
  }
}
