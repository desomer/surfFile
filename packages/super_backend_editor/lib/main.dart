/// Point d'entrée Desktop de l'application autonome `SuperBackendEditor`.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show AppThemeSettings, AppThemeSettingsController;

import 'ai/backend_editor_ai_service.dart';
import 'services/backend_editor_controller.dart';
import 'services/backend_workspace_store.dart';
import 'services/runtime/backend_quickjs_engine.dart';
import 'widgets/backend_editor_shell.dart';

/// Lance l'application de bureau `SuperBackendEditor`.
void main() {
  FlutterError.onError = FlutterError.dumpErrorToConsole;
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    FlutterError.dumpErrorToConsole(
      FlutterErrorDetails(exception: error, stack: stack),
    );
    return true;
  };

  runZonedGuarded(
    () {
      WidgetsFlutterBinding.ensureInitialized();
      if (!dotenv.isInitialized) {
        dotenv.loadFromString(envString: '', isOptional: true);
      }
      preloadWindowsQuickJsBridge();
      runApp(const SuperBackendEditorApp());
    },
    (Object error, StackTrace stack) {
      FlutterError.dumpErrorToConsole(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    },
  );
}

/// Widget racine de l'application Desktop `SuperBackendEditor`.
class SuperBackendEditorApp extends StatefulWidget {
  /// Couleur principale (seed) par défaut du studio Backend.
  static const Color defaultSeedColor = Color(0xFF0F766E);

  /// Crée l'application `SuperBackendEditor`.
  ///
  /// Si [controller] est fourni, l'application utilise cette instance sans la
  /// détruire lors du démontage ; sinon elle instancie et initialise son propre
  /// [BackendEditorController] ancré sur [workspaceDirectory].
  const SuperBackendEditorApp({
    this.controller,
    this.workspaceDirectory,
    this.aiService,
    this.useInMemorySqlite = false,
    this.initialSpecForgeWorkspacePath,
    this.initialThemeMode,
    this.initialSeedColor,
    this.persistThemeSettings = true,
    super.key,
  });

  /// Contrôleur externe optionnel.
  final BackendEditorController? controller;

  /// Répertoire racine optionnel du workspace Backend lorsque [controller] est `null`.
  final Directory? workspaceDirectory;

  /// Service d'assistance IA optionnel lorsque [controller] est `null`.
  final BackendEditorAiService? aiService;

  /// Utilise SQLite en mémoire lorsque [controller] est `null`.
  final bool useInMemorySqlite;

  /// Chemin initial optionnel proposé pour l'import depuis un workspace `SuperSpecForge`.
  final String? initialSpecForgeWorkspacePath;

  /// Mode de thème initial optionnel (`ThemeMode.system` par défaut).
  final ThemeMode? initialThemeMode;

  /// Couleur seed initiale optionnelle ([defaultSeedColor] par défaut).
  final Color? initialSeedColor;

  /// Persiste localement les préférences de thème via `SharedPreferences`.
  final bool persistThemeSettings;

  @override
  State<SuperBackendEditorApp> createState() => _SuperBackendEditorAppState();
}

class _SuperBackendEditorAppState extends State<SuperBackendEditorApp> {
  late BackendEditorController _controller;
  late bool _ownsController;
  late final AppThemeSettingsController _themeController;

  @override
  void initState() {
    super.initState();
    _themeController = AppThemeSettingsController(
      defaultSeedColor: SuperBackendEditorApp.defaultSeedColor,
      defaultThemeMode: ThemeMode.system,
      initialThemeMode: widget.initialThemeMode,
      initialSeedColor: widget.initialSeedColor,
      storageKeyPrefix: 'super_backend_editor.theme',
      persist: widget.persistThemeSettings,
    );
    unawaited(_themeController.load());
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = BackendEditorController(
        workspaceStore: BackendWorkspaceStore(widget.workspaceDirectory),
        aiService: widget.aiService,
        useInMemorySqlite: widget.useInMemorySqlite,
      );
      _ownsController = true;
      unawaited(_controller.initialize());
    }
  }

  @override
  void didUpdateWidget(covariant SuperBackendEditorApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != null && widget.controller != _controller) {
      if (_ownsController) {
        _controller.dispose();
      }
      _controller = widget.controller!;
      _ownsController = false;
    }
  }

  @override
  void dispose() {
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
          title: 'SuperBackendEditor',
          debugShowCheckedModeBanner: false,
          themeMode: themeSettings.themeMode,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: themeSettings.seedColor,
              brightness: Brightness.light,
            ),
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: themeSettings.seedColor,
              brightness: Brightness.dark,
            ),
            useMaterial3: true,
          ),
          home: BackendEditorShell(
            controller: _controller,
            themeSettings: _themeController,
            defaultSeedColor: SuperBackendEditorApp.defaultSeedColor,
            onThemeSettingsChanged: _themeController.update,
            initialSpecForgeWorkspacePath: widget.initialSpecForgeWorkspacePath,
          ),
        );
      },
    );
  }
}
