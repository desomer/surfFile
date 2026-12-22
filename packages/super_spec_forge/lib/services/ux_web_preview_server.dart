/// Mini-serveur HTTP local (`127.0.0.1`) délivrant l'aperçu Web/WASM en lecture
/// seule de `super_designer_web` pour le projet `SuperSpecForge` actif
/// ([UxWebPreviewServer]).
///
/// Sert les fichiers statiques du build Flutter Web WASM (avec les en-têtes
/// `COOP`/`COEP` requis par `skwasm`) ainsi que l'endpoint JSON
/// `GET /api/app/bundle` assemblé depuis le bac à sable `SuperDesigner` du
/// projet (apparence complète fusionnée + repositories en mémoire, sans
/// `super_backend`).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:super_designer/super_designer.dart';

import '../models/business_object_model_preferences.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_screen_spec.dart';
import 'ux_project_aggregator.dart';
import 'ux_super_designer_preview_service.dart';

/// Mini-serveur HTTP loopback (`127.0.0.1`) hébergeant `super_designer_web`.
class UxWebPreviewServer extends ChangeNotifier {
  /// Crée une instance de serveur d'aperçu Web local.
  ///
  /// [webBuildDirectory] permet d'injecter un dossier `build/web` explicite
  /// (utile pour les tests ou un packaging personnalisé).
  UxWebPreviewServer({
    Directory? webBuildDirectory,
    this.watchDebounceDuration = const Duration(milliseconds: 300),
  }) : _explicitWebBuildDirectory = webBuildDirectory;

  final Directory? _explicitWebBuildDirectory;

  /// Délai de regroupement des écritures disque `SuperDesigner` avant
  /// reconstruction du bundle et notification des clients connectés.
  final Duration watchDebounceDuration;

  HttpServer? _server;
  Directory? _activeWebRoot;
  Directory? _watchedSandboxDir;
  Map<String, Object?>? _activeBundleJson;
  String? _activeBundleSignature;
  String? _activeProjectId;
  String? _activeAppName;
  String? _activeInitialLocation;
  String? _lastError;
  bool _starting = false;
  bool _liveSyncEnabled = false;
  bool _disposed = false;
  int _bundleVersion = 0;

  StreamSubscription<FileSystemEvent>? _sandboxWatchSub;
  Timer? _watchDebounceTimer;
  Timer? _sseHeartbeatTimer;
  final Set<HttpResponse> _sseClients = <HttpResponse>{};
  Future<bool>? _refreshInFlight;
  bool _refreshQueued = false;

  /// Vrai lorsque le serveur HTTP écoute activement sur `127.0.0.1`.
  bool get isRunning => _server != null;

  /// Vrai pendant le démarrage ou la préparation du bundle projet.
  bool get isStarting => _starting;

  /// Vrai lorsque la synchronisation temps réel avec le sandbox `SuperDesigner` est activée.
  bool get isLiveSyncEnabled => _liveSyncEnabled;

  /// Numéro de révision monotone du bundle actif (incrémenté à chaque modification).
  int get bundleVersion => _bundleVersion;

  /// Port TCP actif sur `127.0.0.1`, ou `null` si arrêté.
  int? get activePort => _server?.port;

  /// URL locale de l'aperçu Web (`http://127.0.0.1:<port>/`), ou `null`.
  Uri? get previewUri =>
      _server == null ? null : Uri.parse('http://127.0.0.1:${_server!.port}/');

  /// Identifiant du projet actuellement servi.
  String? get activeProjectId => _activeProjectId;

  /// Nom lisible de l'application actuellement servie.
  String? get activeAppName => _activeAppName;

  /// Dernier message d'erreur rencontré.
  String? get lastError => _lastError;

  /// Résout le dossier `build/web` de `super_designer_web`.
  ///
  /// Cherche d'abord [overrideDir], puis les emplacements packagés à côté de
  /// l'exécutable Desktop, puis remonte l'arborescence de développement jusqu'à
  /// `packages/super_designer_web/build/web`.
  static Directory? resolveWebBuildDirectory({Directory? overrideDir}) {
    final candidates = <Directory>[];
    if (overrideDir != null) {
      candidates.add(overrideDir);
    }

    final sep = Platform.pathSeparator;
    final exeDir = File(Platform.resolvedExecutable).parent;
    candidates.addAll(<Directory>[
      Directory('${exeDir.path}${sep}data${sep}super_designer_web'),
      Directory('${exeDir.path}${sep}super_designer_web'),
    ]);

    void addWalkUpCandidates(Directory start) {
      var current = start.absolute;
      for (var depth = 0; depth < 10; depth++) {
        candidates.add(
          Directory(
            '${current.path}${sep}packages${sep}super_designer_web'
            '${sep}build${sep}web',
          ),
        );
        candidates.add(
          Directory(
            '${current.path}${sep}super_designer_web${sep}build${sep}web',
          ),
        );
        final parent = current.parent;
        if (parent.path == current.path) break;
        current = parent;
      }
    }

    addWalkUpCandidates(Directory.current);
    addWalkUpCandidates(exeDir);

    final seen = <String>{};
    for (final candidate in candidates) {
      final normalized = candidate.absolute.path.toLowerCase();
      if (!seen.add(normalized)) continue;
      if (_isValidWebBuildDirectory(candidate)) {
        return candidate.absolute;
      }
    }
    return null;
  }

  static bool _isValidWebBuildDirectory(Directory dir) {
    if (!dir.existsSync()) return false;
    final sep = Platform.pathSeparator;
    final indexFile = File('${dir.path}${sep}index.html');
    if (!indexFile.existsSync()) return false;
    final wasmFile = File('${dir.path}${sep}main.dart.wasm');
    final jsFile = File('${dir.path}${sep}main.dart.js');
    return wasmFile.existsSync() || jsFile.existsSync();
  }

  /// Assemble le JSON du bundle `GET /api/app/bundle` depuis le dossier
  /// sandboxé `SuperDesigner` [applicationDirectory] (toutes les pages paginées
  /// fusionnées + repositories JSON en mémoire + attributs calculés JS +
  /// JSON Schemas, sans `super_backend`).
  static Future<Map<String, Object?>> buildBundleFromSandboxDirectory({
    required Directory applicationDirectory,
    required String appName,
    String? initialLocation,
  }) async {
    final registry = createSuperDesignerRegistry();
    final appearanceStore = SandboxedApplicationStore.appearanceStoreFor(
      applicationDirectory,
      registry: registry,
    );
    final repoStore = SandboxedApplicationStore.repositoryStoreFor(
      applicationDirectory,
    );

    try {
      var appearance = await appearanceStore.load();
      for (final page in appearance.pageCatalog.pages) {
        final slice = await appearanceStore.loadPage(page.id);
        if (!slice.isEmpty) {
          appearance = slice.mergeInto(appearance, overwriteExisting: false);
        }
      }
      final appearanceJson =
          jsonDecode(AppearanceStore.encode(appearance))
              as Map<String, dynamic>;

      await repoStore.ensureCalculatedAttributesLoaded();
      await repoStore.ensureSchemasLoaded();
      final catalog = await repoStore.catalog();
      final repositories = <Map<String, Object?>>[];

      for (final entry in catalog) {
        try {
          final rawText = await repoStore.read(entry.name);
          final decoded = jsonDecode(rawText);
          if (decoded is! Map) continue;
          final document = decoded.map(
            (key, value) => MapEntry(key.toString(), value),
          );
          final calculated = repoStore.jsCalculatedAttributesOf(entry.id);
          final schemaDoc = repoStore.jsonSchemaOf(entry.id);
          repositories.add(<String, Object?>{
            'id': entry.id,
            'name': entry.name,
            'document': document,
            if (calculated.isNotEmpty)
              'calculatedAttributes': [
                for (final attr in calculated) attr.toJson(),
              ],
            'jsonSchema': ?schemaDoc,
          });
        } on Object {
          // Ignore un repository corrompu sans bloquer le reste de l'aperçu.
        }
      }

      return <String, Object?>{
        'version': 1,
        'appName': appName,
        if (initialLocation != null && initialLocation.trim().isNotEmpty)
          'initialLocation': initialLocation.trim(),
        'appearance': appearanceJson,
        'repositories': repositories,
      };
    } finally {
      repoStore.dispose();
      registry.dispose();
    }
  }

  /// Prépare le bac à sable UX du projet [project], démarre (ou met à jour) le
  /// mini-serveur HTTP sur `127.0.0.1` et retourne l'URL prête à ouvrir.
  Future<Uri> startForProject({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    BusinessObjectModelPreferences? modelPreferences,
    bool wholeProject = true,
    int port = 0,
  }) async {
    _starting = true;
    _lastError = null;
    notifyListeners();

    try {
      final webRoot = resolveWebBuildDirectory(
        overrideDir: _explicitWebBuildDirectory,
      );
      if (webRoot == null) {
        throw StateError(
          'Build Web WASM introuvable pour super_designer_web. '
          'Exécutez « flutter build web --wasm --no-tree-shake-icons » '
          'dans packages/super_designer_web.',
        );
      }

      final appName = '${project.name} — Aperçu Web';
      final sandboxDir = UxSuperDesignerPreviewService.resolveSandboxDirectory(
        workspaceRoot: workspaceRoot,
        project: project,
        wholeProject: wholeProject,
      );
      final hasSandbox = await UxSuperDesignerPreviewService.hasExistingSandbox(
        workspaceRoot: workspaceRoot,
        project: project,
        wholeProject: wholeProject,
      );

      String? initialLocation;
      Directory effectiveSandboxDir = sandboxDir;

      final firstScreen = _resolveInitialScreen(
        project,
        wholeProject: wholeProject,
      );
      if (!hasSandbox) {
        final session = await UxSuperDesignerPreviewService.prepareSession(
          workspaceRoot: workspaceRoot,
          project: project,
          screen:
              firstScreen ??
              UxScreenSpec(
                id: 'screen-overview',
                code: 'SCR-01',
                name: project.name,
                purpose: 'Écran principal du projet ${project.name}',
              ),
          wholeProject: wholeProject,
          modelPreferencesOverride: modelPreferences,
        );
        effectiveSandboxDir = session.applicationDirectory;
        initialLocation = session.initialLocation;
      }

      final bundleJson = await buildBundleFromSandboxDirectory(
        applicationDirectory: effectiveSandboxDir,
        appName: appName,
        initialLocation: initialLocation,
      );

      return await startWithBundle(
        bundleJson: bundleJson,
        projectId: project.id,
        appName: appName,
        initialLocation: initialLocation,
        sandboxDirectory: effectiveSandboxDir,
        webBuildDirectory: webRoot,
        port: port,
      );
    } on Object catch (error) {
      _lastError = '$error';
      rethrow;
    } finally {
      _starting = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  /// Démarre (ou met à jour) le serveur HTTP loopback avec un bundle JSON prêt.
  ///
  /// [sandboxDirectory] permet de rattacher un dossier sandbox `SuperDesigner`
  /// à surveiller lorsque [isLiveSyncEnabled] vaut `true`.
  Future<Uri> startWithBundle({
    required Map<String, Object?> bundleJson,
    String? projectId,
    String? appName,
    String? initialLocation,
    Directory? sandboxDirectory,
    Directory? webBuildDirectory,
    int port = 0,
  }) async {
    final webRoot =
        webBuildDirectory ??
        resolveWebBuildDirectory(overrideDir: _explicitWebBuildDirectory);
    if (webRoot == null) {
      throw StateError(
        'Build Web WASM introuvable pour super_designer_web.',
      );
    }

    final signature = jsonEncode(bundleJson);
    final changed = _activeBundleSignature != signature || _bundleVersion == 0;

    _activeWebRoot = webRoot.absolute;
    _watchedSandboxDir = sandboxDirectory?.absolute;
    _activeBundleJson = bundleJson;
    _activeBundleSignature = signature;
    _activeProjectId = projectId;
    _activeAppName =
        appName ?? (bundleJson['appName'] as String?) ?? 'SuperDesigner';
    _activeInitialLocation =
        initialLocation ?? (bundleJson['initialLocation'] as String?);
    _lastError = null;
    if (changed) {
      _bundleVersion++;
    }

    if (_server == null) {
      final server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        port,
        shared: false,
      );
      _server = server;
      unawaited(_listenLoop(server));
      _startSseHeartbeat();
    }

    _updateSandboxWatcher();
    if (changed) {
      _broadcastSseEvent();
    }

    if (!_disposed) {
      notifyListeners();
    }
    return previewUri!;
  }

  /// Active ou désactive la synchronisation temps réel avec les modifications
  /// enregistrées sur disque par `SuperDesigner`.
  ///
  /// Si le serveur est déjà démarré et qu'un sandbox est associé, l'activation
  /// déclenche immédiatement une vérification/actualisation du bundle afin de
  /// pousser les éventuelles retouches effectuées pendant que la synchro était coupée.
  Future<void> setLiveSyncEnabled(bool enabled) async {
    if (_liveSyncEnabled != enabled) {
      _liveSyncEnabled = enabled;
      if (!_disposed) {
        notifyListeners();
      }
    }

    _updateSandboxWatcher();
    _broadcastSseEvent();

    if (enabled && isRunning && _watchedSandboxDir != null) {
      await refreshBundleFromDisk();
    }
  }

  /// Inverse l'état de la synchronisation temps réel ([isLiveSyncEnabled]).
  Future<void> toggleLiveSync() => setLiveSyncEnabled(!_liveSyncEnabled);

  /// Reconstruit le bundle actif depuis le sandbox surveillé et notifie les
  /// clients connectés si son contenu a évolué.
  ///
  /// Retourne `true` si le bundle a effectivement changé.
  Future<bool> refreshBundleFromDisk() {
    final inFlight = _refreshInFlight;
    if (inFlight != null) {
      _refreshQueued = true;
      return inFlight;
    }

    final future = _performRefreshBundleFromDisk();
    _refreshInFlight = future;
    return future.whenComplete(() {
      if (identical(_refreshInFlight, future)) {
        _refreshInFlight = null;
      }
      if (_refreshQueued && !_disposed && isRunning) {
        _refreshQueued = false;
        unawaited(refreshBundleFromDisk());
      } else {
        _refreshQueued = false;
      }
    });
  }

  Future<bool> _performRefreshBundleFromDisk() async {
    final sandboxDir = _watchedSandboxDir;
    if (_disposed || !isRunning || sandboxDir == null) {
      return false;
    }
    if (!await sandboxDir.exists()) {
      return false;
    }
    final appearanceFile = SandboxedApplicationStore.appearanceFileFor(
      sandboxDir,
    );
    if (!await appearanceFile.exists()) {
      return false;
    }

    try {
      final bundleJson = await buildBundleFromSandboxDirectory(
        applicationDirectory: sandboxDir,
        appName: _activeAppName ?? 'SuperDesigner',
        initialLocation: _activeInitialLocation,
      );
      if (_disposed || !isRunning) return false;
      final signature = jsonEncode(bundleJson);
      if (signature == _activeBundleSignature) {
        return false;
      }
      _activeBundleJson = bundleJson;
      _activeBundleSignature = signature;
      _bundleVersion++;
      _lastError = null;
      _broadcastSseEvent();
      if (!_disposed) {
        notifyListeners();
      }
      return true;
    } on Object catch (error) {
      _lastError = '$error';
      if (!_disposed) {
        notifyListeners();
      }
      return false;
    }
  }

  void _updateSandboxWatcher() {
    _watchDebounceTimer?.cancel();
    _watchDebounceTimer = null;
    final oldSub = _sandboxWatchSub;
    _sandboxWatchSub = null;
    if (oldSub != null) {
      unawaited(oldSub.cancel());
    }

    final sandboxDir = _watchedSandboxDir;
    if (_disposed || !_liveSyncEnabled || !isRunning || sandboxDir == null) {
      return;
    }
    if (!sandboxDir.existsSync()) {
      return;
    }

    try {
      _sandboxWatchSub = sandboxDir
          .watch(recursive: true)
          .listen(
            _handleSandboxFsEvent,
            onError: (Object _) {
              // Tolère les erreurs transitoires du watcher (ex. réinitialisation dossier).
            },
          );
    } on Object {
      // Tolère un échec d'ouverture du watcher sur systèmes restreints.
    }
  }

  void _handleSandboxFsEvent(FileSystemEvent event) {
    if (_disposed || !_liveSyncEnabled || !isRunning) return;
    if (!_isRelevantSandboxEvent(event)) return;

    _watchDebounceTimer?.cancel();
    _watchDebounceTimer = Timer(watchDebounceDuration, () {
      if (_disposed || !_liveSyncEnabled || !isRunning) return;
      unawaited(refreshBundleFromDisk());
    });
  }

  static bool _isRelevantSandboxEvent(FileSystemEvent event) {
    bool isTrackedPath(String? path) {
      if (path == null || path.isEmpty) return false;
      final lower = path.toLowerCase();
      return lower.endsWith('.json') || lower.endsWith('.id');
    }

    if (isTrackedPath(event.path)) return true;
    if (event is FileSystemMoveEvent && isTrackedPath(event.destination)) {
      return true;
    }
    return false;
  }

  void _startSseHeartbeat() {
    _sseHeartbeatTimer?.cancel();
    _sseHeartbeatTimer = Timer.periodic(
      const Duration(seconds: 20),
      (_) => _broadcastSseHeartbeat(),
    );
  }

  void _broadcastSseHeartbeat() {
    if (_sseClients.isEmpty) return;
    final payload = utf8.encode(': keepalive\n\n');
    for (final client in _sseClients.toList(growable: false)) {
      try {
        client.add(payload);
        unawaited(client.flush().catchError((Object _) => _removeSseClient(client)));
      } on Object {
        _removeSseClient(client);
      }
    }
  }

  void _broadcastSseEvent() {
    if (_sseClients.isEmpty) return;
    final frame = _encodeSseBundleFrame();
    for (final client in _sseClients.toList(growable: false)) {
      try {
        client.add(frame);
        unawaited(client.flush().catchError((Object _) => _removeSseClient(client)));
      } on Object {
        _removeSseClient(client);
      }
    }
  }

  List<int> _encodeSseBundleFrame() {
    final data = jsonEncode(<String, Object?>{
      'version': _bundleVersion,
      'syncEnabled': _liveSyncEnabled,
    });
    return utf8.encode('event: bundle\ndata: $data\n\n');
  }

  void _removeSseClient(HttpResponse client) {
    _sseClients.remove(client);
    try {
      unawaited(client.close().catchError((Object _) {}));
    } on Object {
      // Ignore les sockets déjà fermées.
    }
  }

  /// Arrête proprement le serveur HTTP local.
  Future<void> stop() async {
    _watchDebounceTimer?.cancel();
    _watchDebounceTimer = null;
    final watchSub = _sandboxWatchSub;
    _sandboxWatchSub = null;
    if (watchSub != null) {
      await watchSub.cancel();
    }
    _sseHeartbeatTimer?.cancel();
    _sseHeartbeatTimer = null;

    for (final client in _sseClients.toList(growable: false)) {
      try {
        await client.close();
      } on Object {
        // Ignore les erreurs de fermeture sur socket déjà coupée.
      }
    }
    _sseClients.clear();

    final server = _server;
    _server = null;
    if (server != null) {
      await server.close(force: true);
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Ouvre [url] dans le navigateur système par défaut.
  static Future<void> openInBrowser(Uri url) async {
    final target = url.toString();
    if (Platform.isWindows) {
      await Process.start(
        'cmd',
        <String>['/c', 'start', '', target],
        runInShell: false,
      );
    } else if (Platform.isMacOS) {
      await Process.start('open', <String>[target], runInShell: false);
    } else {
      await Process.start('xdg-open', <String>[target], runInShell: false);
    }
  }

  static UxScreenSpec? _resolveInitialScreen(
    SpecForgeProject project, {
    required bool wholeProject,
  }) {
    if (wholeProject) {
      final aggregated = UxProjectAggregator.buildWholeProjectProjection(
        project,
      );
      if (aggregated.uxSpec.screens.isNotEmpty) {
        return aggregated.uxSpec.screens.first;
      }
    }
    if (project.uxSpec.screens.isNotEmpty) {
      return project.uxSpec.screens.first;
    }
    for (final feature in project.allFeatures) {
      if (feature.uxSpec.screens.isNotEmpty) {
        return feature.uxSpec.screens.first;
      }
    }
    return null;
  }

  Future<void> _listenLoop(HttpServer server) async {
    await for (final request in server) {
      try {
        await _handleRequest(request);
      } on Object catch (error) {
        try {
          _applySecurityHeaders(request.response);
          request.response
            ..statusCode = HttpStatus.internalServerError
            ..headers.contentType = ContentType.json
            ..write(jsonEncode(<String, Object?>{'error': '$error'}));
          await request.response.close();
        } on Object {
          // Ignore les erreurs d'écriture sur une socket déjà fermée.
        }
      }
    }
  }

  Future<void> _handleRequest(HttpRequest request) async {
    final response = request.response;
    _applySecurityHeaders(response);

    if (request.method != 'GET' && request.method != 'HEAD') {
      response
        ..statusCode = HttpStatus.methodNotAllowed
        ..headers.set(HttpHeaders.allowHeader, 'GET, HEAD');
      await response.close();
      return;
    }

    final rawPath = request.uri.path;
    if (rawPath == '/api/health') {
      final bytes = utf8.encode(
        jsonEncode(<String, Object?>{
          'ok': true,
          'appName': _activeAppName,
          'projectId': _activeProjectId,
          'version': _bundleVersion,
          'syncEnabled': _liveSyncEnabled,
        }),
      );
      response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
        ..headers.contentLength = bytes.length;
      if (request.method != 'HEAD') {
        response.add(bytes);
      }
      await response.close();
      return;
    }

    if (rawPath == '/api/app/version') {
      final bytes = utf8.encode(
        jsonEncode(<String, Object?>{
          'version': _bundleVersion,
          'syncEnabled': _liveSyncEnabled,
          'projectId': _activeProjectId,
          'appName': _activeAppName,
        }),
      );
      response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
        ..headers.contentLength = bytes.length;
      if (request.method != 'HEAD') {
        response.add(bytes);
      }
      await response.close();
      return;
    }

    if (rawPath == '/api/app/events') {
      response
        ..statusCode = HttpStatus.ok
        ..bufferOutput = false
        ..headers.set(HttpHeaders.contentTypeHeader, 'text/event-stream; charset=utf-8')
        ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
        ..headers.set(HttpHeaders.connectionHeader, 'keep-alive');
      if (request.method == 'HEAD') {
        await response.close();
        return;
      }
      _sseClients.add(response);
      unawaited(
        response.done.then(
          (_) => _sseClients.remove(response),
          onError: (Object _) => _sseClients.remove(response),
        ),
      );
      try {
        response.add(_encodeSseBundleFrame());
        await response.flush();
      } on Object {
        _removeSseClient(response);
      }
      return;
    }

    if (rawPath == '/api/app/bundle') {
      final bundle = _activeBundleJson;
      if (bundle == null) {
        response
          ..statusCode = HttpStatus.notFound
          ..headers.contentType = ContentType.json
          ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
          ..write(
            jsonEncode(<String, Object?>{'error': 'Aucun bundle actif.'}),
          );
        await response.close();
        return;
      }
      final bytes = utf8.encode(jsonEncode(bundle));
      response
        ..statusCode = HttpStatus.ok
        ..headers.contentType = ContentType.json
        ..headers.set(HttpHeaders.cacheControlHeader, 'no-store')
        ..headers.set('x-bundle-version', '$_bundleVersion')
        ..headers.contentLength = bytes.length;
      if (request.method != 'HEAD') {
        response.add(bytes);
      }
      await response.close();
      return;
    }

    final webRoot = _activeWebRoot;
    if (webRoot == null) {
      response.statusCode = HttpStatus.serviceUnavailable;
      await response.close();
      return;
    }

    final file = _resolveStaticFile(webRoot, rawPath);
    if (file == null || !await file.exists()) {
      response.statusCode = HttpStatus.notFound;
      await response.close();
      return;
    }

    final mimeType = _mimeTypeForPath(file.path);
    final bytes = await file.readAsBytes();
    final isHtml = file.path.toLowerCase().endsWith('.html');
    response
      ..statusCode = HttpStatus.ok
      ..headers.set(HttpHeaders.contentTypeHeader, mimeType)
      ..headers.set(
        HttpHeaders.cacheControlHeader,
        isHtml ? 'no-store' : 'public, max-age=300',
      )
      ..headers.contentLength = bytes.length;
    if (request.method != 'HEAD') {
      response.add(bytes);
    }
    await response.close();
  }

  File? _resolveStaticFile(Directory webRoot, String urlPath) {
    final decoded = Uri.decodeComponent(urlPath);
    final segments = decoded
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList(growable: false);
    if (segments.any((s) => s == '..' || s.contains('\\'))) {
      return null;
    }
    final sep = Platform.pathSeparator;
    final rootPath = webRoot.absolute.path;
    final normalizedRoot = rootPath.endsWith(sep) ? rootPath : '$rootPath$sep';

    if (segments.isEmpty) {
      return File('${normalizedRoot}index.html');
    }

    final candidate = File('$normalizedRoot${segments.join(sep)}').absolute;
    if (!candidate.path.toLowerCase().startsWith(
      normalizedRoot.toLowerCase(),
    )) {
      return null;
    }
    if (candidate.existsSync()) {
      return candidate;
    }

    // Repli SPA pour les routes GoRouter sans extension de fichier.
    final last = segments.last;
    if (!last.contains('.') && !decoded.startsWith('/api/')) {
      return File('${normalizedRoot}index.html');
    }
    return null;
  }

  static void _applySecurityHeaders(HttpResponse response) {
    // Requis par Flutter Web WASM (skwasm / SharedArrayBuffer).
    response.headers
      ..set('Cross-Origin-Opener-Policy', 'same-origin')
      ..set('Cross-Origin-Embedder-Policy', 'require-corp')
      ..set('Cross-Origin-Resource-Policy', 'same-origin')
      ..set('X-Content-Type-Options', 'nosniff');
  }

  static String _mimeTypeForPath(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.html')) return 'text/html; charset=utf-8';
    if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
      return 'application/javascript; charset=utf-8';
    }
    if (lower.endsWith('.wasm')) return 'application/wasm';
    if (lower.endsWith('.json')) return 'application/json; charset=utf-8';
    if (lower.endsWith('.css')) return 'text/css; charset=utf-8';
    if (lower.endsWith('.svg')) return 'image/svg+xml';
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.ico')) return 'image/x-icon';
    if (lower.endsWith('.ttf')) return 'font/ttf';
    if (lower.endsWith('.otf')) return 'font/otf';
    if (lower.endsWith('.woff2')) return 'font/woff2';
    if (lower.endsWith('.woff')) return 'font/woff';
    if (lower.endsWith('.txt') || lower.endsWith('.md')) {
      return 'text/plain; charset=utf-8';
    }
    return 'application/octet-stream';
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(stop());
    super.dispose();
  }
}
