// ignore_for_file: deprecated_member_use

/// Coquille applicative principale ([SuperApp]) du moteur `super_container_layout`.
///
/// Orchestre le routeur `go_router` ([EditorPageRouter]), le magasin de persistance
/// ([AppearanceStore]), le registre de composants ([Registry]), l'historique undo/redo
/// ([EditorHistoryController]), les repositories JSON ([JsonRepositoryStore]) et
/// l'adaptation de thème Material 3 / transparence de fenêtre.
library;

import 'dart:async';
import 'package:super_container_layout/services/platform/platform_io.dart';

import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    as flutter_localizations;
import 'package:flutter_acrylic/window_effect.dart' show WindowEffect;
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'theme/theme_color.dart';

import 'package:super_container_layout/models/super_layout_config.dart';
import 'package:super_container_layout/widgets/components/internal_widget/material_compatibility_bridge.dart';

import 'models/registry.dart';
import 'models/responsive_layout_config.dart';

import 'services/appearance/appearance_store.dart';
import 'services/appearance/custom_design_system_store.dart';
import 'services/appearance/paged_file_appearance_store.dart';
import 'services/behaviors/behavior_runtime_state_controller.dart';
import 'services/diagnostics/debug_entry.dart';
import 'services/events/super_event_bus.dart';
import 'services/fonts/dynamic_font_manager.dart';
import 'services/inspection/vibe_debug_capture.dart';
import 'services/inspection/vibe_mounted_slot_index.dart';
import 'services/pages/editor_page_router.dart';
import 'services/repositories/json_repository_store.dart';
import 'services/repositories/json_repository_scope.dart';
import 'services/spec_bridge/spec_bridge_session_controller.dart';
import 'services/state_machines/app_state_machine_runtime.dart';
import 'services/state_machines/route_guard_coordinator.dart';
import 'services/window/window_transparency.dart';
import 'widgets/appearance/application_selector_dialog.dart'
    show DirectoryPickerCallback;
import 'widgets/appearance/state_machine_scope.dart';
import 'theme/appearance.dart';
import 'theme/container_style.dart';
import 'theme/neon_style.dart';
import 'widgets/editing/history/editor_history.dart';
import 'widgets/editing/pages/editor_page_manager.dart';
import 'widgets/editing/repositories/floating_repository_shortcut.dart';
import 'widgets/components/super_layout/layout_reset_shortcut.dart';
import 'widgets/surfaces/neon_surface.dart';
import 'widgets/surfaces/styled_surface.dart';
import 'widgets/editing/overlay/editor_viewport_preview.dart';
import 'widgets/editing/overlay/editor_page_annotations.dart';
import 'widgets/editing/ai/vibe_auto_improve.dart';
import 'widgets/editing/overlay/style_edit_banner_bridge.dart';
import 'widgets/editing/slots/editor_slot.dart';
import 'widgets/appearance/appearance_scope.dart';
import 'widgets/appearance/dynamic_font_scope.dart';
import 'widgets/surfaces/surface_image_providers.dart';

/// Application shell managing appearance persistence, layout reset, window
/// transparency and GoRouter navigation.
class SuperApp extends StatefulWidget {
  /// Uses an application-owned router, which is not disposed by this widget.
  const SuperApp({
    required this.router,
    this.appearanceStore,
    this.title = '',
    super.key,
    this.registry,
    this.pageRouting,
    this.repositoryStore,
    this.eventBus,
    this.editorBannerAlignment,
    this.customDesignGuide,
    this.replaceDefaultDesignGuide = false,
    this.customDesignSystemStore,
    this.specBridgeController,
    this.vibeAutomationController,
    this.aiResponseGenerator,
    this.pickDirectory,
    this.fontManager,
    this.manageWindowEffects = true,
    this.initialLocation,
    this.enablePageAnnotations = false,
    this.readOnly = false,
  });

  final GoRouter router;
  final AppearanceStore? appearanceStore;
  final String title;
  final Registry? registry;
  final JsonRepositoryStore? repositoryStore;

  /// Position initiale de la bannière d'édition ; `null` la place en haut.
  final Alignment? editorBannerAlignment;

  /// Directives de design spécifiques à l'application hôte injectées dans le chat Vibe IA.
  final String? customDesignGuide;

  /// Lorsque `true` et que [customDesignGuide] est renseigné, remplace le guide de design par défaut.
  final bool replaceDefaultDesignGuide;

  /// Magasin global ou personnalisé de systèmes de design `DESIGN.md` transmis à [StyleEditBanner].
  final CustomDesignSystemStore? customDesignSystemStore;

  /// Contrôleur optionnel du pont Spec ↔ SuperDesigner (specs par page).
  final SpecBridgeSessionController? specBridgeController;

  /// Contrôleur optionnel pilotant la séquence « Amélioration auto » dans le chat Vibe IA.
  final VibeChatAutomationController? vibeAutomationController;

  /// Générateur de réponse IA injectable (principalement utilisé pour les tests).
  final Future<String> Function(String prompt)? aiResponseGenerator;

  /// Sélecteur de dossier injectable transmis aux dialogues éditeur (ex. SpecBridge).
  final DirectoryPickerCallback? pickDirectory;

  /// Gestionnaire de téléchargement dynamique de polices (par défaut [DynamicFontManager.shared]).
  final DynamicFontManager? fontManager;

  /// Contrôle si cette instance pilote la transparence / le thème de fenêtre OS
  /// (`false` lorsqu'elle est embarquée dans une modale d'une autre application).
  final bool manageWindowEffects;

  /// Destination initiale optionnelle ouverte via [pageRouting] une fois le catalogue restauré.
  final String? initialLocation;

  /// Active le dessin temporaire Alt + clic gauche et sa capture dans le chat F1.
  final bool enablePageAnnotations;

  /// Active le mode lecteur strictement en lecture seule : désactive la bannière
  /// d'édition, le chat IA, tous les raccourcis clavier `Fx` et les annotations.
  final bool readOnly;

  /// Application-owned event bus; this widget never closes it.
  final SuperEventBus? eventBus;

  /// Optional editable routing. Its router must be [router]; owned by the caller.
  final EditorPageRouter? pageRouting;

  /// Returns the nearest application and subscribes to its configuration.
  static SuperApp? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SuperAppScope>()?.app;

  /// Returns the nearest application, or throws if none encloses [context].
  static SuperApp of(BuildContext context) {
    final app = maybeOf(context);
    if (app == null) {
      throw FlutterError(
        'SuperApp.of() called with a context that does not contain a SuperApp.',
      );
    }
    return app;
  }

  @override
  State<SuperApp> createState() => _SuperAppState();

  ValueNotifier<SuperLayoutConfig> getLayoutConfigById(String id) {
    final currentRegistry = registry;
    if (currentRegistry == null) {
      throw StateError(
        'SuperApp requires a registry for ID-based controllers.',
      );
    }
    return currentRegistry.layoutController(id);
  }

  ValueNotifier<ContainerStyle> getContainerStyleById(String id) {
    final currentRegistry = registry;
    if (currentRegistry == null) {
      throw StateError(
        'SuperApp requires a registry for ID-based controllers.',
      );
    }
    return currentRegistry.styleController(id);
  }
}

class _SuperAppState extends State<SuperApp> with WidgetsBindingObserver {
  late PersistentAppearanceController _appearance;
  late EditorHistoryController _editorHistory;
  late JsonRepositoryStore _repositories;
  DynamicFontManager get _fontManager =>
      widget.fontManager ?? DynamicFontManager.shared;
  final _styleEditMode = ValueNotifier(false);
  final _behaviorRuntimeState = BehaviorRuntimeStateController();
  late AppStateMachineRuntime _stateMachineRuntime;
  late RouteGuardCoordinator _routeGuardCoordinator;
  final _viewportPreview = ValueNotifier<ResponsiveBreakpoint?>(null);
  final _appearanceToolbarPosition = ValueNotifier<Offset?>(null);
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _appRootBoundaryKey = GlobalKey();
  final _pageAnnotations = EditorPageAnnotationsController();
  late Uri _annotationRoute;
  bool _loading = true;
  bool _pagesScheduled = false;
  String? _loadError;
  Future<void> _windowUpdates = Future.value();
  (double, WindowEffect, bool)? _appliedWindow;
  String? _lastRepositorySnackError;
  DateTime? _lastRepositorySnackAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _annotationRoute = widget.router.routeInformationProvider.value.uri;
    widget.router.routeInformationProvider.addListener(_annotationRouteChanged);
    _styleEditMode.addListener(_handleEditModeChanged);
    VibeDebugCapture.attachAppListener();
    VibeMountedSlotIndex.instance.registerAppRoot(_appRootBoundaryKey);
    _checkPageRouting();
    _repositories =
        widget.repositoryStore ?? JsonRepositoryStore.defaultStore();
    _repositories.errors.addListener(_repositoryFailed);
    unawaited(_repositories.providers.ensureLoaded());
    unawaited(_fontManager.loadCachedFonts());
    _appearance = _createAppearanceController();
    _stateMachineRuntime = _createStateMachineRuntime();
    _routeGuardCoordinator = RouteGuardCoordinator(
      runtime: _stateMachineRuntime,
      isEditMode: () => _styleEditMode.value,
    );
    _stateMachineRuntime.synchronizeCatalog(_appearance.value.stateMachines);
    _editorHistory = _createEditorHistory();
    widget.registry?.bindAppearance(_appearance);
    _restore();
  }

  AppStateMachineRuntime _createStateMachineRuntime() => AppStateMachineRuntime(
    repositoryStore: _repositories,
    behaviorRuntimeState: _behaviorRuntimeState,
    eventBus: widget.eventBus,
    pageRouting: widget.pageRouting,
    scaffoldMessengerKey: _messenger,
    isEditMode: () => _styleEditMode.value,
  );

  void _stateMachinesChanged() {
    _stateMachineRuntime.synchronizeCatalog(_appearance.value.stateMachines);
  }

  void _checkPageRouting() {
    if (widget.pageRouting != null &&
        !identical(widget.pageRouting!.router, widget.router)) {
      throw ArgumentError('SuperApp.router must be pageRouting.router.');
    }
  }

  bool _hasMountedScaffold() {
    final ctx = _messenger.currentContext;
    if (ctx == null || !ctx.mounted) return false;
    var found = false;
    void visit(Element element) {
      if (found) return;
      if (element.widget is Scaffold) {
        found = true;
        return;
      }
      element.visitChildren(visit);
    }

    (ctx as Element).visitChildren(visit);
    return found;
  }

  void _showSnackBarIfPossible(
    SnackBar snackBar, {
    bool replaceCurrent = false,
  }) {
    if (!mounted || !_hasMountedScaffold()) return;
    final messenger = _messenger.currentState;
    if (messenger == null) return;
    if (replaceCurrent) {
      messenger
        ..clearSnackBars()
        ..removeCurrentSnackBar();
    }
    messenger.showSnackBar(snackBar);
  }

  void _repositoryFailed() {
    final error = _repositories.errors.value;
    if (error == null || !mounted) return;
    final report = _repositories.errorReports.value;
    final matchesReport = report != null && report.message == error;
    final category = matchesReport
        ? report.category
        : DebugErrorCategory.binding;
    final severity = matchesReport
        ? report.severity
        : category.defaultSeverity;
    VibeDebugCapture.recordTypedError(
      message: matchesReport ? error : '[REPOSITORY ERROR] $error',
      category: category,
      severity: severity,
      stackTrace: matchesReport ? report.stackTrace : null,
      componentId: matchesReport ? report.componentId : null,
      source: matchesReport ? report.source : 'JsonRepositoryStore',
      visibleInUi: true,
      dedupCoreText: error,
    );
    final now = DateTime.now();
    final lastAt = _lastRepositorySnackAt;
    if (_lastRepositorySnackError == error &&
        lastAt != null &&
        now.difference(lastAt).inSeconds < 3) {
      return;
    }
    _lastRepositorySnackError = error;
    _lastRepositorySnackAt = now;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final messengerCtx = _messenger.currentContext;
      final scheme = messengerCtx != null && messengerCtx.mounted
          ? Theme.of(messengerCtx).colorScheme
          : null;
      final bg = scheme?.errorContainer ?? const Color(0xFFB71C1C);
      final fg = scheme?.onErrorContainer ?? Colors.white;
      _showSnackBarIfPossible(
        SnackBar(
          backgroundColor: bg,
          content: Row(
            children: [
              TextButton(
                onPressed: () => _messenger.currentState?.hideCurrentSnackBar(),
                style: TextButton.styleFrom(
                  foregroundColor: fg,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                child: const Text('Fermer'),
              ),
              const SizedBox(width: 8),
              Icon(
                severity == DebugSeverity.critical
                    ? Icons.dangerous_outlined
                    : Icons.error_outline,
                size: 18,
                color: fg,
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  category.label,
                  style: TextStyle(
                    color: fg,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  error,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg),
                ),
              ),
            ],
          ),
        ),
        replaceCurrent: true,
      );
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  PersistentAppearanceController _createAppearanceController() {
    final store = widget.appearanceStore ?? AppearanceStore();
    if (store is PagedFileAppearanceStore) {
      store.bindRegistry(widget.registry);
    }
    return PersistentAppearanceController(
        store,
        _saveFailed,
        validateAppearance: (value) =>
            widget.pageRouting?.validate(value.pageCatalog),
      )
      ..addListener(_updateWindow)
      ..addListener(_pagesChanged)
      ..addListener(_stateMachinesChanged);
  }

  void _pagesChanged() {
    if (_pagesScheduled || widget.pageRouting == null || _loading) return;
    _pagesScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _pagesScheduled = false;
      if (!mounted || _loading || widget.pageRouting == null) return;
      final notice = widget.pageRouting!.synchronize(
        _appearance.value.pageCatalog,
      );
      if (notice != null) {
        _messenger.currentState?.showSnackBar(SnackBar(content: Text(notice)));
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didUpdateWidget(SuperApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.router != widget.router) {
      oldWidget.router.routeInformationProvider.removeListener(
        _annotationRouteChanged,
      );
      widget.router.routeInformationProvider.addListener(
        _annotationRouteChanged,
      );
      _annotationRoute = widget.router.routeInformationProvider.value.uri;
      _pageAnnotations.reset();
    } else if (oldWidget.enablePageAnnotations !=
        widget.enablePageAnnotations) {
      _pageAnnotations.reset();
    }
    _checkPageRouting();
    if (oldWidget.repositoryStore != widget.repositoryStore) {
      _repositories.errors.removeListener(_repositoryFailed);
      if (oldWidget.repositoryStore == null) _repositories.dispose();
      _repositories =
          widget.repositoryStore ?? JsonRepositoryStore.defaultStore();
      _repositories.errors.addListener(_repositoryFailed);
      unawaited(_repositories.providers.ensureLoaded());
    }
    if (oldWidget.appearanceStore != widget.appearanceStore) {
      oldWidget.registry?.unbindAppearance();
      _editorHistory.dispose();
      _appearance.removeListener(_updateWindow);
      _appearance.removeListener(_pagesChanged);
      _appearance.removeListener(_stateMachinesChanged);
      _appearance.dispose();
      _appearance = _createAppearanceController();
      _stateMachineRuntime.synchronizeCatalog(_appearance.value.stateMachines);
      _editorHistory = _createEditorHistory();
      widget.registry?.bindAppearance(_appearance);
      _restore();
    } else if (oldWidget.registry != widget.registry) {
      if (_appearance.store case final PagedFileAppearanceStore paged) {
        paged.bindRegistry(widget.registry);
      }
      oldWidget.registry?.unbindAppearance();
      widget.registry?.bindAppearance(_appearance);
    }
    if (oldWidget.pageRouting != widget.pageRouting) _pagesChanged();
  }

  EditorHistoryController _createEditorHistory() => EditorHistoryController(
    appearance: _appearance,
    editMode: _styleEditMode,
  );

  @override
  void didChangePlatformBrightness() => _updateWindow();

  void _saveFailed(Object error) {
    debugPrint('Error saving appearance: $error');
    if (!mounted) return;
    _messenger.currentState?.showSnackBar(
      SnackBar(
        content: Text('Impossible d’enregistrer les paramètres : $error'),
        action: SnackBarAction(
          label: 'Réessayer',
          onPressed: () => _appearance.value = _appearance.value,
        ),
      ),
    );
  }

  void _resetLayouts() {
    _appearance.value = _appearance.value.resetLayouts();
    _messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(content: Text('Zones et slots remis par défaut.')),
      );
  }

  void _updateWindow() {
    if (!widget.manageWindowEffects || widget.readOnly) return;
    final value = _appearance.value;
    final dark = switch (value.mode) {
      ThemeMode.light => false,
      ThemeMode.dark => true,
      ThemeMode.system =>
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark,
    };
    final window = (value.windowOpacity, value.windowEffect, dark);
    if (_appliedWindow == window) return;
    _appliedWindow = window;
    _windowUpdates = _windowUpdates.then((_) async {
      try {
        await WindowTransparency.apply(
          window.$1,
          effect: window.$2,
          dark: window.$3,
        );
      } on PlatformException catch (error) {
        _windowUpdateFailed(error);
      } on MissingPluginException catch (error) {
        _windowUpdateFailed(error);
      }
    });
  }

  void _windowUpdateFailed(Object error) {
    _appliedWindow = null;
    debugPrint('Error applying window transparency: $error');
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showSnackBarIfPossible(
        SnackBar(
          content: const Text(
            'Impossible d’appliquer la transparence Windows. '
            'Arrêtez puis relancez l’application.',
          ),
          action: SnackBarAction(label: 'Réessayer', onPressed: _updateWindow),
        ),
      );
    });
  }

  Future<void> _preloadInitialPageIfNeeded() async {
    final routing = widget.pageRouting;
    if (routing == null) return;
    final catalog = _appearance.value.pageCatalog;
    if (catalog.pages.isEmpty) return;
    final uri = routing.router.routeInformationProvider.value.uri;
    final matched = routing.pageAt(uri, catalog: catalog);
    final targetId =
        matched?.id ?? (uri.path == '/' ? catalog.homePageId : null);
    if (targetId != null) {
      await _appearance.ensurePageLoaded(targetId);
    }
  }

  Future<void> _restore() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      await _appearance.restore();
      if (!mounted) return;
      if (_fontManager.autoDownloadEnabled) {
        unawaited(_fontManager.ensureAppearanceFonts(_appearance.value));
      }
      await _preloadInitialPageIfNeeded();
      if (!mounted) return;
      widget.pageRouting?.synchronize(_appearance.value.pageCatalog);
      _stateMachineRuntime.synchronizeCatalog(_appearance.value.stateMachines);
      await _applyRequestedInitialLocation();
      if (!mounted) return;
      _editorHistory.clear();
      _updateWindow();
      if (mounted) setState(() => _loading = false);
    } on FormatException catch (error) {
      _restoreFailed(error);
    } on PlatformException catch (error) {
      _restoreFailed(error);
    } on MissingPluginException catch (error) {
      _restoreFailed(error);
    } on StateError catch (error) {
      _restoreFailed(error);
    } on FileSystemException catch (error) {
      _restoreFailed(error);
    }
  }

  Future<void> _ensureLocationPageLoaded(String location) async {
    final routing = widget.pageRouting;
    if (routing == null) return;
    final uri = Uri.tryParse(location);
    if (uri == null) return;
    final matchedPage = routing.pageAt(
      uri,
      catalog: _appearance.value.pageCatalog,
    );
    if (matchedPage != null) {
      await _appearance.ensurePageLoaded(matchedPage.id);
    }
  }

  Future<void> _applyRequestedInitialLocation() async {
    final routing = widget.pageRouting;
    if (routing == null) return;
    final requested = widget.initialLocation?.trim();
    final hasExplicitRequest = requested != null && requested.isNotEmpty;
    final target = hasExplicitRequest ? requested : routing.currentUri.toString();
    final uri = Uri.tryParse(target);
    if (uri == null) return;

    await _ensureLocationPageLoaded(target);
    if (!mounted) return;

    // Évalue les gardes canActivate / resolve dès l'ouverture initiale de la route.
    final guardResult = await _routeGuardCoordinator.evaluateNavigation(
      fromPath: routing.currentUri.path,
      targetPath: target,
      evaluateDeactivate: false,
      origin: hasExplicitRequest
          ? 'Ouverture initiale ($target)'
          : 'Démarrage application ($target)',
    );
    if (!mounted) return;

    final String? effectiveDestination;
    if (guardResult.isAllowed) {
      effectiveDestination = hasExplicitRequest ? target : null;
    } else if (guardResult.isRedirected) {
      effectiveDestination = guardResult.redirectLocation;
    } else {
      return;
    }

    if (effectiveDestination == null || effectiveDestination.isEmpty) return;
    final destUri = Uri.tryParse(effectiveDestination);
    if (destUri == null) return;
    await _ensureLocationPageLoaded(effectiveDestination);
    if (!mounted) return;
    final match = routing.router.configuration.findMatch(destUri);
    if (!match.isError) {
      routing.openLocation(effectiveDestination);
    }
  }

  void _restoreFailed(Object error) {
    debugPrint('Error loading appearance: $error');
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadError = 'Impossible de charger les paramètres : $error';
    });
  }

  void _handleEditModeChanged() {
    if (!_styleEditMode.value && _viewportPreview.value != null) {
      _viewportPreview.value = null;
    }
  }

  void _annotationRouteChanged() {
    final route = widget.router.routeInformationProvider.value.uri;
    if (route == _annotationRoute) return;
    _annotationRoute = route;
    if (widget.enablePageAnnotations) _pageAnnotations.reset();
  }

  @override
  void dispose() {
    widget.router.routeInformationProvider.removeListener(
      _annotationRouteChanged,
    );
    _pageAnnotations.dispose();
    VibeMountedSlotIndex.instance.unregisterAppRoot(_appRootBoundaryKey);
    VibeDebugCapture.detachAppListener();
    WidgetsBinding.instance.removeObserver(this);
    _styleEditMode.removeListener(_handleEditModeChanged);
    widget.registry?.unbindAppearance();
    _editorHistory.dispose();
    _appearance
      ..removeListener(_updateWindow)
      ..removeListener(_pagesChanged)
      ..removeListener(_stateMachinesChanged)
      ..dispose();
    _styleEditMode.dispose();
    _routeGuardCoordinator.dispose();
    _stateMachineRuntime.dispose();
    _behaviorRuntimeState.dispose();
    _viewportPreview.dispose();
    _appearanceToolbarPosition.dispose();
    _repositories.errors.removeListener(_repositoryFailed);
    if (widget.repositoryStore == null) _repositories.dispose();
    super.dispose();
  }

  Widget _wrapOptionalSpecBridgeScope(Widget child) {
    final controller = widget.specBridgeController;
    if (controller == null) return child;
    return SpecBridgeScope(controller: controller, child: child);
  }

  @override
  Widget build(BuildContext context) {
    Widget body = EditorHistoryScope(
      controller: _editorHistory,
      child: EditorViewportPreviewScope(
        controller: _viewportPreview,
        child: StyleEditScope(
          controller: _styleEditMode,
          child: ValueListenableBuilder<Appearance>(
            valueListenable: _appearance,
            builder: (context, value, _) => _buildApp(value),
          ),
        ),
      ),
    );
    if (!widget.readOnly) {
      body = LayoutResetShortcut(
        onReset: _resetLayouts,
        child: FloatingRepositoryShortcut(
          navigatorKey: widget.router.routerDelegate.navigatorKey,
          store: _repositories,
          appearance: _appearance,
          registry: widget.registry,
          child: EditorHistoryShortcut(
            editMode: _styleEditMode,
            history: _editorHistory,
            child: body,
          ),
        ),
      );
    }
    return SuperAppScope(
      app: widget,
      appearanceToolbarPosition: _appearanceToolbarPosition,
      child: AppStateMachineScope(
        runtime: _stateMachineRuntime,
        guardCoordinator: _routeGuardCoordinator,
        child: BehaviorRuntimeStateScope(
          controller: _behaviorRuntimeState,
          child: DynamicFontScope(
            manager: _fontManager,
            child: JsonRepositoryScope(
              store: _repositories,
              child: _wrapOptionalSpecBridgeScope(
                AppearanceServicesScope(
                  codec: _appearance.store.codec,
                  child: AppearanceScope(
                    controller: _appearance,
                    child: body,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildApp(Appearance value) {
    final router = widget.router;
    return MaterialApp.router(
      routerConfig: router,
      title: widget.title,
      debugShowCheckedModeBanner: false,
      showSemanticsDebugger: false,

      //showPerformanceOverlay: true,
      scaffoldMessengerKey: _messenger,
      localizationsDelegates: [
        ...GlobalMaterialLocalizations.delegates,
        ...flutter_localizations.GlobalMaterialLocalizations.delegates,
      ],
      themeMode: value.mode,
      theme: _withHitTestablePages(value.theme(Brightness.light)),
      darkTheme: _withHitTestablePages(value.theme(Brightness.dark)),
      builder: (context, child) => MaterialCompatibilityBridge(
        child: (widget.enablePageAnnotations && !widget.readOnly)
            ? EditorPageAnnotationsScope(
                controller: _pageAnnotations,
                child: Builder(
                  builder: (context) =>
                      _buildApplicationView(context, child!, value),
                ),
              )
            : _buildApplicationView(context, child!, value),
      ),
    );
  }

  Widget _buildApplicationView(
    BuildContext context,
    Widget child,
    Appearance value,
  ) => _buildShell(
    context,
    ValueListenableBuilder<ResponsiveBreakpoint?>(
      valueListenable: _viewportPreview,
      builder: (context, previewBp, content) => EditorViewportPreviewFrame(
        breakpoint: previewBp,
        breakpointsConfig: value.responsiveLayout.breakpoints,
        onReset: () => _viewportPreview.value = null,
        child: (widget.enablePageAnnotations && !widget.readOnly)
            ? EditorPageAnnotationSurface(
                controller: _pageAnnotations,
                child: _buildBackground(context, content!, value),
              )
            : content!,
      ),
      child: RepaintBoundary(
        key: _appRootBoundaryKey,
        child: _buildContent(child),
      ),
    ),
    value,
    widget.router.routerDelegate.navigatorKey,
  );

  static ThemeData _withHitTestablePages(ThemeData theme) {
    final builders = theme.pageTransitionsTheme.builders;
    return theme.copyWith(
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          for (final platform in TargetPlatform.values)
            platform: _HitTestablePageTransitionsBuilder(
              builders[platform] ?? const ZoomPageTransitionsBuilder(),
            ),
        },
      ),
    );
  }

  Widget _buildShell(
    BuildContext context,
    Widget child,
    Appearance value,
    GlobalKey<NavigatorState> navigatorKey,
  ) => Stack(
    children: [
      Positioned.fill(
        child: (widget.enablePageAnnotations && !widget.readOnly)
            ? child
            : _buildBackground(context, child, value),
      ),
      if (!widget.readOnly && !_loading && _loadError == null)
        Positioned.fill(
          child: RepaintBoundary(
            child: buildPlatformStyleEditBanner(
              navigatorKey: navigatorKey,
              initialAlignment: widget.editorBannerAlignment,
              customDesignGuide: widget.customDesignGuide,
              replaceDefaultDesignGuide: widget.replaceDefaultDesignGuide,
              customDesignSystemStore: widget.customDesignSystemStore,
              specBridgeController: widget.specBridgeController,
              vibeAutomationController: widget.vibeAutomationController,
              aiResponseGenerator: widget.aiResponseGenerator,
              pickDirectory: widget.pickDirectory,
              validateAppearance: (appearance) =>
                  widget.pageRouting?.validate(appearance.pageCatalog),
              onManagePages:
                  widget.pageRouting == null || widget.registry == null
                  ? null
                  : () async {
                      final target = navigatorKey.currentContext;
                      if (target == null) return;
                      await showEditorPageManager(
                        context: target,
                        appearance: _appearance,
                        routing: widget.pageRouting!,
                        registry: widget.registry!,
                      );
                    },
            ),
          ),
        ),
    ],
  );

  Widget _buildBackground(
    BuildContext context,
    Widget child,
    Appearance value,
  ) => NeonSurface(
    key: const ValueKey('background-neon'),
    style: value.backgroundStyle.neon ?? const NeonStyle(),
    accent: value.accent,
    radius: 0,
    child: DecoratedBox(
      key: const ValueKey('background-border'),
      position: DecorationPosition.foreground,
      decoration: BoxDecoration(
        border: Border.all(
          color:
              value.backgroundStyle.borderColor.resolveTheme(context) ??
              Theme.of(context).colorScheme.outlineVariant,
          width: value.backgroundStyle.borderWidth,
          style: value.backgroundStyle.borderWidth == 0
              ? BorderStyle.none
              : BorderStyle.solid,
        ),
      ),
      child: BoundContainerFill(
        fill: value.backgroundStyle.fill,
        binding: value.backgroundStyle.imageBinding,
        builder: (context, fill) => DecoratedBox(
          decoration: BoxDecoration(
            gradient: fill.gradient(
              opacity: value.backgroundOpacity,
              colorScheme: Theme.of(context).colorScheme,
            ),
            image: fill.decorationImage(opacity: value.backgroundOpacity),
          ),
          child: child,
        ),
      ),
    ),
  );

  Widget _buildContent(Widget child) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_loadError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_loadError!, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _restore,
                  child: const Text('Réessayer'),
                ),
                TextButton(
                  onPressed: () {
                    _appearance.reset();
                    setState(() => _loadError = null);
                  },
                  child: const Text('Réinitialiser les paramètres'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return child;
  }
}

/// Contexte runtime sans montage ni persistance de la coquille applicative.
///
/// Permet notamment au renderer de fournir ses propres registre et routeur.
class SuperAppScope extends InheritedWidget {
  const SuperAppScope({
    required this.app,
    this.appearanceToolbarPosition,
    required super.child,
    super.key,
  });

  final SuperApp app;

  /// Position partagée de la barre d'outils flottante entre les routes de l'application.
  final ValueNotifier<Offset?>? appearanceToolbarPosition;

  /// Retourne le [ValueNotifier] stockant la position courante de la barre d'outils flottante.
  static ValueNotifier<Offset?>? toolbarPositionOf(BuildContext context) =>
      context
          .getInheritedWidgetOfExactType<SuperAppScope>()
          ?.appearanceToolbarPosition;

  @override
  bool updateShouldNotify(SuperAppScope oldWidget) =>
      app != oldWidget.app ||
      appearanceToolbarPosition != oldWidget.appearanceToolbarPosition;
}

/// Makes every page opaque to hit testing. Otherwise a click on an empty area
/// reaches the route's non-dismissible ModalBarrier, which plays the system
/// alert sound (Windows beep).
class _HitTestablePageTransitionsBuilder extends PageTransitionsBuilder {
  const _HitTestablePageTransitionsBuilder(this.inner);

  final PageTransitionsBuilder inner;

  @override
  DelegatedTransitionBuilder? get delegatedTransition =>
      inner.delegatedTransition;

  @override
  Duration get transitionDuration => inner.transitionDuration;

  @override
  Duration get reverseTransitionDuration => inner.reverseTransitionDuration;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => inner.buildTransitions<T>(
    route,
    context,
    animation,
    secondaryAnimation,
    ColoredBox(color: const Color(0x00000000), child: child),
  );

  @override
  bool operator ==(Object other) =>
      other is _HitTestablePageTransitionsBuilder && other.inner == inner;

  @override
  int get hashCode => inner.hashCode;
}
