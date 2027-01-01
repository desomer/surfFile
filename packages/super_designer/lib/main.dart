/// Point d'entrée de l'application autonome `super_designer`.
///
/// Combine le moteur `super_container_layout` et le catalogue d'extensions
/// `super_container_extensions` (`SuperChart`, `SuperCode`, etc.) au sein d'un
/// même [Registry], avec gestion des applications sandboxées et persistance paginée.
library;

import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse, Brightness, PlatformDispatcher;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_extensions/super_container_extensions.dart';
import 'package:super_container_layout/super_container_layout.dart';

export 'package:super_container_extensions/super_container_extensions.dart';
export 'package:super_container_layout/super_container_layout.dart';

/// Crée et initialise un [Registry] contenant tous les composants du moteur
/// (`bootstrap`) ainsi que toutes les extensions (`registerAllExtensions`).
Registry createSuperDesignerRegistry({
  List<String> availableFontFamilies = Registry.defaultAvailableFontFamilies,
}) => Registry()
  ..bootstrap(availableFontFamilies: availableFontFamilies)
  ..registerAllExtensions(availableFontFamilies: availableFontFamilies);

/// Alias conservé pour la compatibilité avec le `main.dart` de `super_container_layout`.
typedef TestApp = SuperDesignerApp;

/// Lance l'application autonome `super_designer` en capturant les journaux et erreurs.
void main() {
  FlutterError.onError = (FlutterErrorDetails details) {
    saveError('[FLUTTER ERROR] ${details.exceptionAsString()}', details.stack);
    FlutterError.dumpErrorToConsole(details);
  };

  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    saveError('[PLATFORM ERROR] $error\n$stack', stack);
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
      unawaited(_warmUpAiServices());
      runApp(const SuperDesignerApp(persistRepository: true));
    },
    (error, stack) {
      saveError('[DART ERROR] $error\n$stack', stack);
      FlutterError.dumpErrorToConsole(
        FlutterErrorDetails(exception: error, stack: stack),
      );
    },
    zoneSpecification: createSuperDesignerLogZoneSpecification(),
  );
}

Future<void> _warmUpAiServices() async {
  try {
    final geminiKey = await resolveGeminiApiKey();
    if (geminiKey.isNotEmpty) {
      await VibeChatDialog.warmUp(rootBundle);
    }
  } catch (error, stack) {
    saveError('[AI WARMUP ERROR] $error', stack);
  }
}

/// Construit la [ZoneSpecification] de journalisation console horodatée pour `super_designer`.
///
/// Enregistre la ligne brute dans [debugEntries] via [saveLog] et préfixe
/// la sortie console avec l'heure locale `[HH:MM:SS.mmm]` via [formatTimestampedConsoleLog].
ZoneSpecification createSuperDesignerLogZoneSpecification({
  DateTime Function()? clock,
}) => ZoneSpecification(
  print: (self, parent, zone, line) {
    saveLog(line, null);
    parent.print(
      zone,
      formatTimestampedConsoleLog(line, timestamp: clock?.call()),
    );
  },
);

ContainerStyle _readBackgroundStyle(Appearance appearance) =>
    appearance.backgroundStyle;

Appearance _writeBackgroundStyle(Appearance appearance, ContainerStyle style) =>
    appearance.withStyle('background', style);

Appearance _resetBackgroundStyle(Appearance appearance) =>
    appearance.withStyle('background', null);

/// Contrôleur externe optionnel permettant à un hôte parent (par ex. une
/// fenêtre modale d'aperçu) de vider et sauvegarder les modifications en attente
/// d'un [SuperDesignerApp] avant fermeture ou bascule de session, et d'inspecter
/// la route courante ainsi que le contexte IA `SpecBridge` actif.
class SuperDesignerSessionController {
  /// Contrôleur de la séquence « Amélioration auto » du chat Vibe IA embarqué.
  final VibeChatAutomationController vibeAutomation =
      VibeChatAutomationController();

  Future<void> Function()? _flushDelegate;
  String? Function()? _currentLocationDelegate;
  SpecBridgeSessionController? Function()? _specBridgeControllerDelegate;
  SpecBridgePageSpec? Function()? _activeSpecBridgePageDelegate;

  void _attach({
    required Future<void> Function() flushDelegate,
    required String? Function() currentLocationDelegate,
    required SpecBridgeSessionController? Function()
    specBridgeControllerDelegate,
    required SpecBridgePageSpec? Function() activeSpecBridgePageDelegate,
  }) {
    _flushDelegate = flushDelegate;
    _currentLocationDelegate = currentLocationDelegate;
    _specBridgeControllerDelegate = specBridgeControllerDelegate;
    _activeSpecBridgePageDelegate = activeSpecBridgePageDelegate;
  }

  void _detach(Future<void> Function() flushDelegate) {
    if (identical(_flushDelegate, flushDelegate)) {
      _flushDelegate = null;
      _currentLocationDelegate = null;
      _specBridgeControllerDelegate = null;
      _activeSpecBridgePageDelegate = null;
    }
  }

  /// Route actuellement affichée dans [SuperDesignerApp], ou `null` si non monté.
  String? get currentLocation => _currentLocationDelegate?.call();

  /// Contrôleur `SpecBridge` actif dans [SuperDesignerApp], ou `null` si non monté.
  SpecBridgeSessionController? get specBridgeController =>
      _specBridgeControllerDelegate?.call();

  /// Résout la [SpecBridgePageSpec] correspondant à la route actuellement ouverte.
  SpecBridgePageSpec? resolveActiveSpecBridgePage() =>
      _activeSpecBridgePageDelegate?.call();

  /// Construit le contexte Markdown `SpecBridge` exactement injecté dans Vibe IA
  /// pour la page courante (ou `null` si aucun bundle/page n'est résolu).
  String? buildActivePageVibeContext() {
    final controller = specBridgeController;
    final page = resolveActiveSpecBridgePage();
    if (controller == null || page == null) return null;
    return controller.buildVibeContextForPage(page);
  }

  /// Ouvre le chat Vibe IA si besoin et lance la séquence « Amélioration auto ».
  Future<bool> startAutoImprove({List<VibeAutoImproveStep>? steps}) =>
      vibeAutomation.startAutoImprove(steps: steps);

  /// Interrompt immédiatement la séquence « Amélioration auto » en cours.
  void stopAutoImprove() => vibeAutomation.stopAutoImprove();

  /// Enregistre immédiatement sur disque l'apparence et les liaisons de repositories en attente.
  Future<void> flush() async {
    final delegate = _flushDelegate;
    if (delegate != null) {
      await delegate();
    }
  }

  /// Libère les ressources associées au contrôleur de session.
  void dispose() {
    vibeAutomation.dispose();
  }
}

/// Widget racine de l'application d'édition visuelle et IA `super_designer`,
/// donnant accès au moteur `super_container_layout` et à ses extensions.
class SuperDesignerApp extends StatefulWidget {
  const SuperDesignerApp({
    super.key,
    this.persistRepository = false,
    this.repositoryDirectory,
    this.applicationDirectory,
    this.applicationStore,
    this.pickDirectory,
    this.initialLocation,
    this.embedded = false,
    this.allowApplicationSwitch,
    this.sessionController,
    this.customDesignGuide,
    this.replaceDefaultDesignGuide = false,
    this.aiResponseGenerator,
  });

  /// Active la restauration et l'enregistrement automatique des données.
  final bool persistRepository;

  /// Dossier explicite du store de repositories ; `null` utilise le mode
  /// application sandboxée (si [persistRepository] est actif) ou le dossier par défaut.
  final Directory? repositoryDirectory;

  /// Dossier initial de l'application sandboxée ; `null` ouvre la dernière
  /// application active (ou l'application par défaut) lorsque [persistRepository]
  /// est activé et que [repositoryDirectory] est absent.
  final Directory? applicationDirectory;

  /// Gestionnaire optionnel de dossiers d'applications sandboxées.
  final SandboxedApplicationStore? applicationStore;

  /// Sélecteur de dossier personnalisable (principalement utilisé pour les tests).
  final DirectoryPickerCallback? pickDirectory;

  /// Route initiale optionnelle à ouvrir une fois le catalogue de pages restauré.
  final String? initialLocation;

  /// Mode embarqué (ex. modale d'aperçu dans `SuperSpecForge`) : n'altère pas
  /// les effets de fenêtre OS de l'application hôte ni son cycle de fermeture global.
  final bool embedded;

  /// Autorise l'affichage du sélecteur d'applications dans la barre flottante
  /// (`true` par défaut hors mode [embedded], `false` par défaut en mode [embedded]).
  final bool? allowApplicationSwitch;

  /// Contrôleur optionnel permettant à l'hôte parent de forcer un `flush()`.
  final SuperDesignerSessionController? sessionController;

  /// Directives de design ou contexte applicatif transmis à `SuperApp` / `VibeChatDialog`.
  final String? customDesignGuide;

  /// Indique si [customDesignGuide] remplace le guide de design par défaut au lieu de le compléter.
  final bool replaceDefaultDesignGuide;

  /// Générateur de réponse IA injectable transmis à [SuperApp] (principalement pour les tests).
  final Future<String> Function(String prompt)? aiResponseGenerator;

  @override
  State<SuperDesignerApp> createState() => _SuperDesignerAppState();
}

class _SuperDesignerAppState extends State<SuperDesignerApp> {
  static const _backgroundSlot = AppearanceSlot(
    'Fond',
    name: 'demo-background',
    role: AppearanceSurfaceRole.applicationBackground,
    editShape: false,
    extendedLook: false,
    read: _readBackgroundStyle,
    write: _writeBackgroundStyle,
    reset: _resetBackgroundStyle,
  );

  Registry _registry = createSuperDesignerRegistry();
  final _eventBus = SuperEventBus();

  late final SandboxedApplicationStore _applicationStore =
      widget.applicationStore ?? SandboxedApplicationStore();
  late final CustomDesignSystemStore? _globalDesignSystemStore =
      CustomDesignSystemStore.tryDefaultStore();

  late EditorPageRouter _pageRouting;
  late SpecBridgeSessionController _specBridgeController;
  JsonRepositoryStore? _repositoryStore;
  PagedFileAppearanceStore? _appearanceStore;
  Directory? _currentAppDir;
  String? _currentAppName;
  int _appSessionGeneration = 0;

  Future<void>? _sessionInitialization;
  AppLifecycleListener? _lifecycle;

  GoRouter get _router => _pageRouting.router;

  bool get _usesSandboxedAppMode =>
      widget.repositoryDirectory == null &&
      (widget.persistRepository || widget.applicationDirectory != null);

  EditorPageRouter _createPageRouting() => EditorPageRouter(
    initialLocation: '/',
    overridePlatformDefaultLocation:
        widget.embedded || widget.initialLocation != null,
    pageWrapper: (context, state, child) => wrapPageWithAppearanceShell(child),
    baseConfig: RoutingConfig(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => _buildRootPage(),
        ),
      ],
    ),
  );

  SpecBridgeSessionController _createSpecBridgeController() =>
      SpecBridgeSessionController(
        onDirectoryLinked: (dir) async {
          final appDir = _currentAppDir;
          if (appDir == null) return;
          try {
            await _applicationStore.updateManifestSpecBridgeDirectory(
              appDir,
              dir?.path,
            );
          } catch (_) {
            // Ignore les erreurs d'écriture du lien si l'app n'est pas sandboxée.
          }
        },
      );

  Future<void> _flushFromSessionController() => _flushActiveApplication(null);

  String? _currentLocationFromSessionController() {
    try {
      final path = _pageRouting.router.routeInformationProvider.value.uri.path
          .trim();
      return path.isEmpty ? '/' : path;
    } catch (_) {
      return null;
    }
  }

  SpecBridgeSessionController? _specBridgeFromSessionController() =>
      _specBridgeController;

  SpecBridgePageSpec? _activeSpecBridgePageFromSessionController() {
    final navContext = _pageRouting.router.routerDelegate.navigatorKey
        .currentContext;
    final pageCatalog = navContext != null && navContext.mounted
        ? AppearanceScope.controllerOf(navContext)?.value.pageCatalog
        : null;
    return _specBridgeController.resolveActivePage(
      pageRouting: _pageRouting,
      pageCatalog: pageCatalog,
    );
  }

  void _attachSessionController(SuperDesignerSessionController? controller) {
    controller?._attach(
      flushDelegate: _flushFromSessionController,
      currentLocationDelegate: _currentLocationFromSessionController,
      specBridgeControllerDelegate: _specBridgeFromSessionController,
      activeSpecBridgePageDelegate: _activeSpecBridgePageFromSessionController,
    );
  }

  Future<void> _loadSpecBridgeForStore(
    SpecBridgeSessionController controller,
    Directory bridgeDir,
    JsonRepositoryStore? repoStore,
  ) async {
    Map<String, String>? aliasToRepoId;
    if (repoStore != null) {
      try {
        final entries = await repoStore.catalog();
        aliasToRepoId = <String, String>{
          for (final entry in entries) entry.name: entry.id,
        };
      } catch (_) {
        // Tolérant si le catalogue de repositories n'est pas encore lisible.
      }
    }
    await controller.loadReadOnlyFromDirectory(
      bridgeDir,
      aliasToRepositoryId: aliasToRepoId,
    );
  }

  @override
  void initState() {
    super.initState();
    _attachSessionController(widget.sessionController);
    if (!widget.embedded &&
        (widget.persistRepository || widget.applicationDirectory != null)) {
      // Annule la fermeture si des saisies ou leur sauvegarde échouent.
      _lifecycle = AppLifecycleListener(onExitRequested: _onExitRequested);
    }
    _pageRouting = _createPageRouting();
    _specBridgeController = _createSpecBridgeController();

    if (_usesSandboxedAppMode) {
      _sessionInitialization = _initializeSandboxedSession();
    } else {
      _repositoryStore = widget.repositoryDirectory == null
          ? JsonRepositoryStore.defaultStore()
          : JsonRepositoryStore(widget.repositoryDirectory!);
    }
  }

  @override
  void didUpdateWidget(SuperDesignerApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.sessionController, widget.sessionController)) {
      oldWidget.sessionController?._detach(_flushFromSessionController);
      _attachSessionController(widget.sessionController);
    }
  }

  Future<void> _initializeSandboxedSession() async {
    final requestedDir = widget.applicationDirectory;
    final Directory targetDir;
    final SandboxedApplicationManifest manifest;
    if (requestedDir != null) {
      final inspection = await _applicationStore.inspectDirectory(requestedDir);
      if (!inspection.exists) {
        manifest = await _applicationStore.createApplication(
          requestedDir,
          name: SandboxedApplicationStore.fallbackNameForDirectory(
            requestedDir,
          ),
        );
      } else {
        manifest = await _applicationStore.openApplication(
          requestedDir,
          initializeNonEmpty: true,
        );
      }
      targetDir = Directory(
        SandboxedApplicationStore.normalizePath(requestedDir.path),
      );
    } else {
      targetDir = await _applicationStore.ensureDefaultApplication();
      final inspection = await _applicationStore.inspectDirectory(targetDir);
      manifest =
          inspection.manifest ??
          SandboxedApplicationManifest(
            name: SandboxedApplicationStore.fallbackNameForDirectory(targetDir),
            createdAt: DateTime.now().toUtc(),
            updatedAt: DateTime.now().toUtc(),
          );
    }
    if (!mounted) return;
    _currentAppDir = targetDir;
    _currentAppName = manifest.name;
    _appearanceStore = SandboxedApplicationStore.appearanceStoreFor(
      targetDir,
      registry: _registry,
    );
    _repositoryStore = SandboxedApplicationStore.repositoryStoreFor(targetDir);
    final specBridgeDir = manifest.resolveSpecBridgeDirectory(targetDir);
    if (specBridgeDir != null) {
      await _loadSpecBridgeForStore(
        _specBridgeController,
        specBridgeDir,
        _repositoryStore,
      );
    }
  }

  /// Rend l'erreur visible à l'hôte et dans les liaisons de l'application.
  void _reportRepositoryFailure(Object error, StackTrace stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'super_designer',
      ),
    );
    _repositoryStore?.reportBindingError('Erreur du repository : $error');
  }

  /// Enregistre les modifications d'apparence et de repositories en attente.
  Future<void> _flushActiveApplication(BuildContext? appContext) async {
    final navContext =
        appContext ??
        _pageRouting.router.routerDelegate.navigatorKey.currentContext;
    if (navContext != null && navContext.mounted) {
      final controller = AppearanceScope.controllerOf(navContext);
      if (controller is PersistentAppearanceController) {
        await controller.flush();
      }
      if (_currentAppDir != null &&
          controller != null &&
          !SandboxedApplicationStore.appearanceFileFor(_currentAppDir!)
              .existsSync()) {
        await _appearanceStore?.save(controller.value);
      }
    }
    await _repositoryStore?.flushBindings();
  }

  /// Bascule à chaud toute l'application vers le dossier [targetDir].
  Future<void> _activateApplicationDirectory(
    Directory targetDir,
    SandboxedApplicationManifest manifest,
  ) async {
    if (!mounted) return;
    if (!widget.embedded) {
      _lifecycle ??= AppLifecycleListener(onExitRequested: _onExitRequested);
    }

    final previousRegistry = _registry;
    final previousPageRouting = _pageRouting;
    final previousRepositoryStore = _repositoryStore;
    final previousSpecBridge = _specBridgeController;

    LayoutSelection.clearAll();

    final nextRegistry = createSuperDesignerRegistry();
    final nextRepositoryStore = SandboxedApplicationStore.repositoryStoreFor(
      targetDir,
    );
    final nextAppearanceStore = SandboxedApplicationStore.appearanceStoreFor(
      targetDir,
      registry: nextRegistry,
    );
    final nextPageRouting = _createPageRouting();
    final nextSpecBridge = _createSpecBridgeController();

    _registry = nextRegistry;
    _repositoryStore = nextRepositoryStore;
    _appearanceStore = nextAppearanceStore;
    _pageRouting = nextPageRouting;
    _specBridgeController = nextSpecBridge;
    _currentAppDir = targetDir;
    _currentAppName = manifest.name;
    _sessionInitialization = null;
    _appSessionGeneration++;

    final specBridgeDir = manifest.resolveSpecBridgeDirectory(targetDir);
    if (specBridgeDir != null) {
      unawaited(
        _loadSpecBridgeForStore(
          nextSpecBridge,
          specBridgeDir,
          nextRepositoryStore,
        ),
      );
    }

    setState(() {});

    WidgetsBinding.instance.addPostFrameCallback((_) {
      previousPageRouting.dispose();
      previousRepositoryStore?.dispose();
      previousSpecBridge.dispose();
      previousRegistry.dispose();
    });
  }

  Future<void> _switchToApplication(
    BuildContext appContext,
    Directory targetDir, {
    required bool initializeNonEmpty,
  }) async {
    final normalized = Directory(
      SandboxedApplicationStore.normalizePath(targetDir.path),
    );
    await _flushActiveApplication(appContext);
    final manifest = await _applicationStore.openApplication(
      normalized,
      initializeNonEmpty: initializeNonEmpty,
    );
    await _activateApplicationDirectory(normalized, manifest);
  }

  Future<void> _createAndSwitchApplication(
    BuildContext appContext,
    Directory targetDir, {
    required String name,
    required bool cloneCurrent,
  }) async {
    final normalized = Directory(
      SandboxedApplicationStore.normalizePath(targetDir.path),
    );
    await _flushActiveApplication(appContext);
    final manifest = await _applicationStore.createApplication(
      normalized,
      name: name,
      cloneFromDirectory: cloneCurrent ? _currentAppDir : null,
    );
    await _activateApplicationDirectory(normalized, manifest);
  }

  Future<void> _openApplicationSelector(BuildContext appContext) =>
      ApplicationSelectorDialog.show(
        appContext,
        store: _applicationStore,
        currentDirectory: _currentAppDir,
        currentName: _currentAppName,
        canCloneCurrent: _currentAppDir != null,
        pickDirectory: widget.pickDirectory,
        onSelectDirectory: (directory, {required initializeNonEmpty}) =>
            _switchToApplication(
              appContext,
              directory,
              initializeNonEmpty: initializeNonEmpty,
            ),
        onCreateApplication:
            (directory, {required name, required cloneCurrent}) =>
                _createAndSwitchApplication(
                  appContext,
                  directory,
                  name: name,
                  cloneCurrent: cloneCurrent,
                ),
      );

  /// Attend l'initialisation et vide les saisies en cours avant de fermer.
  Future<AppExitResponse> _onExitRequested() async {
    final initialization = _sessionInitialization;
    if (initialization != null) {
      try {
        await initialization;
      } catch (error, stack) {
        _reportRepositoryFailure(error, stack);
        return AppExitResponse.exit;
      }
    }
    if (!mounted) return AppExitResponse.exit;
    try {
      await _flushActiveApplication(null);
      return AppExitResponse.exit;
    } catch (error, stack) {
      _reportRepositoryFailure(error, stack);
      return AppExitResponse.cancel;
    }
  }

  /// Libère les ressources asynchrones possédées par ce widget.
  @override
  void dispose() {
    widget.sessionController?._detach(_flushFromSessionController);
    _lifecycle?.dispose();
    unawaited(_eventBus.close());
    _pageRouting.dispose();
    _repositoryStore?.dispose();
    _specBridgeController.dispose();
    _registry.dispose();
    super.dispose();
  }

  /// Affiche l'application dès que la session initiale est prête.
  @override
  Widget build(BuildContext context) {
    final initialization = _sessionInitialization;
    if (initialization == null) return _buildApp();
    return FutureBuilder<void>(
      future: initialization,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return MaterialApp(
            debugShowCheckedModeBanner: false,
            home: Scaffold(
              body: Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    'Impossible d’initialiser l’application : ${snapshot.error}',
                  ),
                ),
              ),
            ),
          );
        }
        if (snapshot.connectionState != ConnectionState.done) {
          final isDark =
              PlatformDispatcher.instance.platformBrightness == Brightness.dark;
          return ColoredBox(
            color: isDark ? const Color(0xFF121212) : const Color(0xFFFAFAFA),
            child: const Directionality(
              textDirection: TextDirection.ltr,
              child: Center(child: CircularProgressIndicator()),
            ),
          );
        }
        return _buildApp();
      },
    );
  }

  /// Construit l'application hôte avec le routeur et le repository partagés.
  Widget _buildApp() => SuperApp(
    key: ValueKey('super-app-$_appSessionGeneration'),
    router: _router,
    pageRouting: _pageRouting,
    title: 'SURF UI by Desomer Gauthier',
    registry: _registry,
    appearanceStore: _appearanceStore,
    repositoryStore: _repositoryStore,
    customDesignGuide: widget.customDesignGuide,
    replaceDefaultDesignGuide: widget.replaceDefaultDesignGuide,
    customDesignSystemStore: _globalDesignSystemStore,
    specBridgeController: _specBridgeController,
    vibeAutomationController: widget.sessionController?.vibeAutomation,
    aiResponseGenerator: widget.aiResponseGenerator,
    pickDirectory: widget.pickDirectory,
    eventBus: _eventBus,
    editorBannerAlignment: Alignment.bottomCenter,
    manageWindowEffects: !widget.embedded,
    initialLocation: widget.initialLocation,
    enablePageAnnotations: true,
  );

  /// Enveloppe une page dans la surface de fond éditable et la barre d'outils flottante.
  Widget wrapPageWithAppearanceShell(Widget page) {
    final canSwitchApps = widget.allowApplicationSwitch ?? !widget.embedded;
    return Builder(
      builder: (context) {
        if (SuperShellScope.maybeOf(context)?.wrapsAppearanceShell == true) {
          return page;
        }
        return EditableSurface(
          slot: _backgroundSlot,
          menuIcon: Icons.wallpaper_outlined,
          decorate: false,
          applyPadding: true,
          child: Stack(
            children: [
              Positioned.fill(child: page),
              Positioned.fill(
                child: RepaintBoundary(
                  child: Builder(
                    builder: (toolbarContext) => FloatingAppearanceToolbar(
                      onOpenApplications: canSwitchApps
                          ? () => _openApplicationSelector(toolbarContext)
                          : null,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Construit la surface racine contenant la [SuperPage] et son layout principal.
  Widget _buildRootPage() {
    return Builder(
      builder: (context) {
        final superLayoutConfig = SuperApp.of(
          context,
        ).getLayoutConfigById('mainLayout');

        return wrapPageWithAppearanceShell(
          SuperPage(
            menuIcon: Icons.article_outlined,
            child: ValueListenableBuilder<SuperLayoutConfig>(
              valueListenable: superLayoutConfig,
              builder: (context, config, _) => SuperLayout(
                id: 'mainLayout',
                label: 'Main Layout',
                config: config,
                onChanged: (value) => superLayoutConfig.value = value,
                menuIcon: Icons.dashboard_outlined,
                slots: const [],
              ),
            ),
          ),
        );
      },
    );
  }
}
