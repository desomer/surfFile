/// Application lecteur Web/WASM en lecture seule ([SuperDesignerWebApp]).
///
/// Charge le bundle JSON livré par le mini-serveur HTTP (`GET /api/app/bundle`),
/// hydrate les repositories strictement en mémoire (sans `super_backend`) et
/// monte [SuperApp] en mode `readOnly: true` (sans chat IA, sans raccourcis `Fx`,
/// sans bannière d'édition ni barre d'outils flottante).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Brightness, PlatformDispatcher;

import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_extensions/super_container_extensions.dart';
import 'package:super_container_layout/super_container_layout_runtime.dart';

import 'bundle_sync_listener.dart';
import 'in_memory_appearance_store.dart';
import 'splash_helper.dart';
import 'super_designer_web_bundle.dart';

/// Crée un [Registry] contenant tous les composants du moteur (`bootstrap`)
/// ainsi que les extensions (`SuperChart`, `SuperCode`, etc.).
Registry createSuperDesignerWebRegistry({
  List<String> availableFontFamilies = Registry.defaultAvailableFontFamilies,
}) => Registry()
  ..bootstrap(availableFontFamilies: availableFontFamilies)
  ..registerAllExtensions(availableFontFamilies: availableFontFamilies);

/// Widget racine du lecteur Web/WASM en lecture seule.
class SuperDesignerWebApp extends StatefulWidget {
  /// Crée le lecteur Web/WASM.
  ///
  /// Si [initialBundle] est fourni (par exemple en test), aucun appel HTTP
  /// n'est effectué. Sinon le bundle est téléchargé depuis [bundleUri]
  /// (par défaut `Uri.base.resolve('/api/app/bundle')`).
  const SuperDesignerWebApp({
    super.key,
    this.initialBundle,
    this.bundleUri,
    this.httpClient,
    this.versionUpdates,
  });

  /// Bundle déjà chargé en mémoire (utile pour les tests ou le rendu embarqué).
  final SuperDesignerWebBundle? initialBundle;

  /// URL personnalisée du bundle JSON ; `null` utilise `/api/app/bundle` sur l'origine courante.
  final Uri? bundleUri;

  /// Client HTTP injectable (tests).
  final http.Client? httpClient;

  /// Flux optionnel de numéros de version pour déclencher un rechargement à chaud (tests).
  final Stream<int>? versionUpdates;

  @override
  State<SuperDesignerWebApp> createState() => _SuperDesignerWebAppState();
}

class _SuperDesignerWebAppState extends State<SuperDesignerWebApp> {
  final SuperEventBus _eventBus = SuperEventBus();
  final DynamicFontManager _fontManager = DynamicFontManager(
    useDefaultCacheDirectory: false,
    autoDownloadEnabled: false,
  );

  late Registry _registry;
  late EditorPageRouter _pageRouting;
  JsonRepositoryStore? _repositoryStore;
  InMemoryAppearanceStore? _appearanceStore;
  SuperDesignerWebBundle? _bundle;
  String? _initialLocation;
  String? _loadError;
  bool _loading = true;
  int _sessionGeneration = 0;
  int? _lastLoadedVersion;
  bool _isBackgroundReloading = false;
  bool _backgroundReloadQueued = false;
  BundleSyncSubscription? _syncSubscription;
  StreamSubscription<int>? _versionStreamSubscription;

  @override
  void initState() {
    super.initState();
    _registry = createSuperDesignerWebRegistry();
    _pageRouting = _createPageRouting();
    _attachVersionStream();
    unawaited(_loadBundle());
  }

  @override
  void didUpdateWidget(SuperDesignerWebApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.versionUpdates, widget.versionUpdates)) {
      unawaited(_versionStreamSubscription?.cancel());
      _versionStreamSubscription = null;
      _attachVersionStream();
    }
  }

  void _attachVersionStream() {
    final stream = widget.versionUpdates;
    if (stream == null) return;
    _versionStreamSubscription = stream.listen((version) {
      _onRemoteBundleVersion(version, true);
    });
  }

  EditorPageRouter _createPageRouting() => EditorPageRouter(
    initialLocation: '/',
    overridePlatformDefaultLocation: true,
    pageWrapper: (context, state, child) => _wrapReadOnlyPage(child),
    baseConfig: RoutingConfig(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => _buildRootPage(),
        ),
      ],
    ),
  );

  Uri _resolveBundleUri() {
    final explicit = widget.bundleUri;
    if (explicit != null) return explicit;
    return Uri.base.resolve('/api/app/bundle');
  }

  Uri _resolveEventsUri() => _resolveBundleUri().resolve('/api/app/events');

  void _ensureSyncSubscription() {
    if (_syncSubscription != null || widget.initialBundle != null) return;
    _syncSubscription = listenToBundleEvents(
      _resolveEventsUri(),
      _onRemoteBundleVersion,
    );
  }

  void _onRemoteBundleVersion(int version, bool syncEnabled) {
    if (!mounted || !syncEnabled || version <= 0) return;
    if (_lastLoadedVersion != null && version == _lastLoadedVersion) return;
    unawaited(_reloadBundleInBackground());
  }

  Future<({SuperDesignerWebBundle bundle, int? version})>
  _fetchBundleFromServer() async {
    final uri = _resolveBundleUri();
    final client = widget.httpClient ?? http.Client();
    try {
      final response = await client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw FormatException(
          'Le serveur local a retourné HTTP ${response.statusCode}.',
        );
      }
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'Réponse JSON du bundle applicatif invalide.',
        );
      }
      final versionHeader = response.headers['x-bundle-version'];
      final version = versionHeader == null ? null : int.tryParse(versionHeader);
      return (
        bundle: SuperDesignerWebBundle.fromJson(decoded),
        version: version,
      );
    } finally {
      if (widget.httpClient == null) {
        client.close();
      }
    }
  }

  String? _resolveInitialLocation(SuperDesignerWebBundle bundle) {
    final queryRoute = Uri.base.queryParameters['route']?.trim();
    if (queryRoute != null && queryRoute.isNotEmpty) {
      return queryRoute.startsWith('/') ? queryRoute : '/$queryRoute';
    }
    final fromBundle = bundle.initialLocation?.trim();
    if (fromBundle != null && fromBundle.isNotEmpty) {
      return fromBundle.startsWith('/') ? fromBundle : '/$fromBundle';
    }
    return null;
  }

  Future<void> _loadBundle() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });

    try {
      final SuperDesignerWebBundle bundle;
      int? version;
      if (widget.initialBundle != null) {
        bundle = widget.initialBundle!;
      } else {
        final fetched = await _fetchBundleFromServer();
        bundle = fetched.bundle;
        version = fetched.version;
      }

      if (!mounted) return;
      _activateBundle(bundle, bundleVersion: version);
      _ensureSyncSubscription();
    } on Object catch (error) {
      if (!mounted) return;
      dismissHtmlLoadingSplash();
      setState(() {
        _loading = false;
        _loadError = '$error';
      });
    }
  }

  Future<void> _reloadBundleInBackground() async {
    if (widget.initialBundle != null || !mounted) return;
    if (_isBackgroundReloading) {
      _backgroundReloadQueued = true;
      return;
    }

    _isBackgroundReloading = true;
    try {
      final fetched = await _fetchBundleFromServer();
      if (!mounted) return;
      _activateBundle(
        fetched.bundle,
        preserveCurrentRoute: true,
        bundleVersion: fetched.version,
      );
    } on Object {
      // Préserve silencieusement l'aperçu courant en cas d'erreur transitoire.
    } finally {
      _isBackgroundReloading = false;
      if (_backgroundReloadQueued && mounted) {
        _backgroundReloadQueued = false;
        unawaited(_reloadBundleInBackground());
      } else {
        _backgroundReloadQueued = false;
      }
    }
  }

  void _activateBundle(
    SuperDesignerWebBundle bundle, {
    bool preserveCurrentRoute = false,
    int? bundleVersion,
  }) {
    final previousStore = _repositoryStore;
    final previousRegistry = _registry;
    final previousPageRouting = _pageRouting;

    String? preservedRoute;
    if (preserveCurrentRoute) {
      try {
        final current = previousPageRouting.currentUri.toString().trim();
        if (current.isNotEmpty) {
          preservedRoute = current;
        }
      } on Object {
        preservedRoute = null;
      }
    }

    final store = JsonRepositoryStore.inMemory();

    for (final repoPayload in bundle.repositories) {
      if (repoPayload.id.isEmpty) continue;
      _registerInMemoryRepository(store, repoPayload);
    }

    final nextRegistry = createSuperDesignerWebRegistry();
    final nextPageRouting = _createPageRouting();
    final appearanceStore = InMemoryAppearanceStore(bundle.appearanceJson);
    final initialLocation = preservedRoute ?? _resolveInitialLocation(bundle);

    setBrowserDocumentTitle(bundle.appName);
    dismissHtmlLoadingSplash();

    setState(() {
      _bundle = bundle;
      _registry = nextRegistry;
      _pageRouting = nextPageRouting;
      _repositoryStore = store;
      _appearanceStore = appearanceStore;
      _initialLocation = initialLocation;
      if (bundleVersion != null) {
        _lastLoadedVersion = bundleVersion;
      }
      _loading = false;
      _loadError = null;
      _sessionGeneration++;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      previousPageRouting.dispose();
      previousStore?.dispose();
      previousRegistry.dispose();
    });
  }

  void _registerInMemoryRepository(
    JsonRepositoryStore store,
    SuperDesignerWebRepositoryPayload payload,
  ) {
    RepositoryImpl buildRepo({required bool includeSchema}) {
      final repo = RepositoryImpl(
        id: payload.id,
        json: payload.document,
        jsonSchema: includeSchema ? payload.jsonSchema : null,
      );
      for (final calc in payload.calculatedAttributes) {
        try {
          repo.addJsCalculatedAttribute(
            calc.name,
            calc.code,
            scope: calc.scope,
            description: calc.description,
          );
        } on Object {
          // Ignore un attribut calculé en doublon ou invalide sans bloquer l'aperçu.
        }
      }
      return repo;
    }

    try {
      store.registerRepository(buildRepo(includeSchema: true));
    } on FormatException {
      // Si les données seed ne satisfont pas strictement le JSON Schema,
      // on hydrate tout de même le repository en mémoire pour permettre l'aperçu.
      try {
        store.registerRepository(buildRepo(includeSchema: false));
      } on Object {
        // Ignore les identifiants de repository invalides.
      }
    } on Object {
      // Ignore les doublons éventuels.
    }
  }

  @override
  void dispose() {
    _syncSubscription?.cancel();
    _syncSubscription = null;
    unawaited(_versionStreamSubscription?.cancel());
    _versionStreamSubscription = null;
    unawaited(_eventBus.close());
    _pageRouting.dispose();
    _repositoryStore?.dispose();
    _fontManager.dispose();
    _registry.dispose();
    super.dispose();
  }

  Widget _wrapReadOnlyPage(Widget page) => Builder(
    builder: (context) {
      if (SuperShellScope.maybeOf(context)?.wrapsAppearanceShell == true) {
        return page;
      }
      final padding = AppearanceScope.of(context).backgroundStyle.padding;
      if (padding <= 0) return page;
      return Padding(padding: EdgeInsets.all(padding), child: page);
    },
  );

  Widget _buildRootPage() => Builder(
    builder: (context) {
      final superLayoutConfig = SuperApp.of(
        context,
      ).getLayoutConfigById('mainLayout');
      return _wrapReadOnlyPage(
        SuperPage(
          menuIcon: Icons.article_outlined,
          child: ValueListenableBuilder<SuperLayoutConfig>(
            valueListenable: superLayoutConfig,
            builder: (context, config, _) => SuperLayout(
              id: 'mainLayout',
              config: config,
              onChanged: (value) => superLayoutConfig.value = value,
            ),
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      final isDark =
          PlatformDispatcher.instance.platformBrightness == Brightness.dark;
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          backgroundColor: isDark
              ? const Color(0xFF111318)
              : const Color(0xFFF8F9FC),
          body: const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircularProgressIndicator(),
                SizedBox(height: 16),
                Text('Chargement de l’application SuperDesigner…'),
              ],
            ),
          ),
        ),
      );
    }

    if (_loadError != null || _bundle == null) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: ThemeData.dark(useMaterial3: true),
        home: Scaffold(
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Card(
                margin: const EdgeInsets.all(24),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.error_outline, color: Colors.redAccent),
                          SizedBox(width: 10),
                          Text(
                            'Impossible de charger l’aperçu',
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _loadError ?? 'Bundle applicatif introuvable.',
                        style: const TextStyle(fontSize: 13),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        onPressed: _loadBundle,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Réessayer'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return SuperApp(
      key: ValueKey('super-designer-web-$_sessionGeneration'),
      router: _pageRouting.router,
      pageRouting: _pageRouting,
      title: _bundle!.appName,
      registry: _registry,
      appearanceStore: _appearanceStore,
      repositoryStore: _repositoryStore,
      fontManager: _fontManager,
      eventBus: _eventBus,
      manageWindowEffects: false,
      initialLocation: _initialLocation,
      enablePageAnnotations: false,
      readOnly: true,
    );
  }
}
