/// Contrôleur de session réactif ([SpecBridgeSessionController]) et portée
/// [SpecBridgeScope] exposant le dossier de specs SuperSpecForge chargé dans
/// `super_designer` / `SuperApp`.
library;

import 'package:super_container_layout/services/platform/platform_io.dart';

import 'package:material_ui/material_ui.dart';

import '../../models/editor_page_config.dart';
import '../../models/spec_bridge/spec_bridge_models.dart';
import '../pages/editor_page_router.dart';
import 'spec_bridge_folder_store.dart';

/// Contrôleur `ChangeNotifier` conservant l'état du dossier de specs lié à
/// l'application active (bundle chargé, détection de mises à jour disque,
/// correspondance alias → ID de repository, et résolution de la spec de page active).
class SpecBridgeSessionController extends ChangeNotifier {
  /// Crée un contrôleur de session SpecBridge.
  SpecBridgeSessionController({
    SpecBridgeFolderStore? store,
    this.onDirectoryLinked,
  }) : store = store ?? const SpecBridgeFolderStore();

  /// Magasin disque utilisé pour inspecter et charger le dossier lié.
  final SpecBridgeFolderStore store;

  /// Callback optionnelle appelée lorsqu'un dossier de specs est lié ou délié
  /// (permet à l'hôte de persister `specBridgeDirectory` dans `app.json`).
  final Future<void> Function(Directory? directory)? onDirectoryLinked;

  Directory? _directory;
  SpecBridgeBundle? _bundle;
  DateTime? _lastLoadedAt;
  bool _hasDiskUpdates = false;
  Map<String, String> _aliasToRepositoryId = const <String, String>{};
  String? _lastError;

  /// Dossier de specs actuellement lié à la session, ou `null`.
  Directory? get directory => _directory;

  /// Bundle complet actuellement chargé en mémoire, ou `null`.
  SpecBridgeBundle? get bundle => _bundle;

  /// Indique si un bundle de specs est actif.
  bool get hasBundle => _bundle != null;

  /// Date UTC du dernier chargement ou synchronisation.
  DateTime? get lastLoadedAt => _lastLoadedAt;

  /// Indique si le manifeste sur disque a évolué depuis le dernier chargement.
  bool get hasDiskUpdates => _hasDiskUpdates;

  /// Dernière erreur éventuelle lors d'un chargement silencieux.
  String? get lastError => _lastError;

  /// Correspondance `<repoAlias> -> <repositoryId 32 hex>` issue de la dernière synchro.
  Map<String, String> get aliasToRepositoryId => _aliasToRepositoryId;

  /// Attache un [bundle] déjà chargé depuis [directory] et notifie l'hôte.
  Future<void> setLoadedBundle({
    required Directory directory,
    required SpecBridgeBundle bundle,
    Map<String, String>? aliasToRepositoryId,
    bool persistLink = true,
  }) async {
    _directory = directory;
    _bundle = bundle;
    _lastLoadedAt = DateTime.now().toUtc();
    _hasDiskUpdates = false;
    _lastError = null;
    if (aliasToRepositoryId != null) {
      _aliasToRepositoryId = Map<String, String>.unmodifiable(
        aliasToRepositoryId,
      );
    }
    notifyListeners();
    if (persistLink && onDirectoryLinked != null) {
      await onDirectoryLinked!(directory);
    }
  }

  /// Charge un dossier de specs en lecture seule (sans muter les repos ni l'UI).
  ///
  /// Utilisé au démarrage d'une application sandboxée déjà liée à un `specBridgeDirectory`.
  /// Lorsque [aliasToRepositoryId] est fourni, met également à jour la correspondance
  /// `<repoAlias> -> <repositoryId 32 hex>` utilisée par [buildVibeContextForPage].
  Future<bool> loadReadOnlyFromDirectory(
    Directory directory, {
    Map<String, String>? aliasToRepositoryId,
  }) async {
    try {
      final loaded = await store.loadBundle(directory);
      _directory = directory;
      _bundle = loaded;
      _lastLoadedAt = DateTime.now().toUtc();
      _hasDiskUpdates = false;
      _lastError = null;
      if (aliasToRepositoryId != null) {
        _aliasToRepositoryId = Map<String, String>.unmodifiable(
          aliasToRepositoryId,
        );
      }
      notifyListeners();
      return true;
    } catch (error) {
      _directory = directory;
      _lastError = error.toString();
      notifyListeners();
      return false;
    }
  }

  /// Vérifie sur disque si l'empreinte du manifeste a changé depuis le dernier chargement.
  Future<bool> checkForDiskUpdates() async {
    final dir = _directory;
    final current = _bundle;
    if (dir == null || current == null) return false;
    final diskFingerprint = await store.readManifestFingerprint(dir);
    final changed =
        diskFingerprint != null &&
        diskFingerprint != current.manifest.bundleFingerprint;
    if (changed != _hasDiskUpdates) {
      _hasDiskUpdates = changed;
      notifyListeners();
    }
    return changed;
  }

  /// Détache le dossier de specs de la session courante.
  Future<void> clear({bool persistUnlink = true}) async {
    _directory = null;
    _bundle = null;
    _lastLoadedAt = null;
    _hasDiskUpdates = false;
    _aliasToRepositoryId = const <String, String>{};
    _lastError = null;
    notifyListeners();
    if (persistUnlink && onDirectoryLinked != null) {
      await onDirectoryLinked!(null);
    }
  }

  /// Résout la [SpecBridgePageSpec] correspondant à la route active du [pageRouting]
  /// (et/ou au catalogue [pageCatalog]).
  SpecBridgePageSpec? resolveActivePage({
    EditorPageRouter? pageRouting,
    EditorPageCatalog? pageCatalog,
  }) {
    final currentBundle = _bundle;
    if (currentBundle == null) return null;
    final location = _currentRoutePath(pageRouting);
    if (location == null || location.isEmpty) {
      return currentBundle.findPage(routePath: '/');
    }

    // 1. Match exact par chemin de route
    final byRoute = currentBundle.findPage(routePath: location);
    if (byRoute != null) return byRoute;

    // 2. Match par pageId du catalogue dont le pattern correspond au chemin courant
    if (pageCatalog != null) {
      for (final page in pageCatalog.pages) {
        if (_routeMatchesPattern(location, page.path)) {
          final byId = currentBundle.findPage(
            pageId: page.id,
            routePath: page.path,
          );
          if (byId != null) return byId;
        }
      }
    }

    // 3. Match paramétrique direct sur les routes du bundle (ex. /orders/:id)
    for (final page in currentBundle.pages) {
      if (_routeMatchesPattern(location, page.routePath)) {
        return page;
      }
    }
    return null;
  }

  /// Construit le bloc de contexte Markdown à injecter dans le prompt Vibe IA pour [page].
  String buildVibeContextForPage(SpecBridgePageSpec page) {
    final currentBundle = _bundle;
    final buf = StringBuffer()
      ..writeln(
        'SPÉCIFICATION DE LA PAGE COURANTE (SuperSpecForge — ${currentBundle?.manifest.domainName ?? ''}) :',
      )
      ..writeln(
        '- Page : ${page.code.isNotEmpty ? '${page.code} — ' : ''}${page.name} (`${page.technicalName}`)',
      )
      ..writeln(
        '- Route : `${page.routePath}` · Type : `${page.pageType.name}`${page.pattern.isNotEmpty ? ' · Pattern : `${page.pattern}`' : ''}${page.shellId != null ? ' · Shell : `${page.shellId}`' : ''}',
      );

    if (page.shellId != null && currentBundle != null) {
      final shellEntry = currentBundle.manifest.shells
          .where((s) => s.id == page.shellId)
          .firstOrNull;
      if (shellEntry != null) {
        final extras = <String>[
          if (shellEntry.pattern.isNotEmpty) 'pattern `${shellEntry.pattern}`',
          if (shellEntry.hasAppBar != null ||
              shellEntry.hasSidebarStart != null ||
              shellEntry.hasBottomNavigationBar != null)
            'régions `[${shellEntry.enabledRegionNames.join(', ')}]`',
          if (shellEntry.sidebarStartWidth != null)
            'sidebarStartWidth `${shellEntry.sidebarStartWidth!.toInt()}px`',
          if (shellEntry.headerSpan.isNotEmpty)
            'headerSpan `${shellEntry.headerSpan}`',
          if (shellEntry.responsiveSidebarToDrawer == true)
            'repli responsive en tiroir',
          if (shellEntry.hasBreadcrumbs == true) 'fil d’Ariane',
          if (shellEntry.hasGlobalSearch == true) 'recherche globale',
        ];
        buf.writeln(
          '- Cadre applicatif (Shell) : **${shellEntry.name}** (`${shellEntry.id}`)${extras.isNotEmpty ? ' — ${extras.join(', ')}' : ''}. '
          'Cette page est montée dans le slot `scaffold:outlet` du shell : ne duplique pas de `Scaffold`, d’`AppBar` ni de menu latéral dans `components["${page.pageId}"]` (utilise directement `"type": "layout"`).',
        );
      }
    }

    if (page.linkedRepositories.isNotEmpty) {
      buf.writeln('- Repositories liés à utiliser prioritairement :');
      for (final link in page.linkedRepositories) {
        final actualId = _aliasToRepositoryId[link.alias];
        final idInfo = actualId != null ? ' (id technique: `$actualId`)' : '';
        buf.writeln(
          '  - `${link.alias}`$idInfo [${link.role.label}] — collection: `${link.alias}.${link.collectionKey}`, binding ligne: `${actualId ?? link.alias}:${link.collectionKey}[?].<champ>`',
        );
      }
    }

    if (page.specMarkdown.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln(page.specMarkdown.trim());
    }

    return buf.toString().trim();
  }

  static String? _currentRoutePath(EditorPageRouter? routing) {
    if (routing == null) return null;
    try {
      final uri = routing.router.routeInformationProvider.value.uri;
      final path = uri.path.trim();
      return path.isEmpty ? '/' : path;
    } catch (_) {
      return null;
    }
  }

  static bool _routeMatchesPattern(String actualPath, String patternPath) {
    final actual = _cleanSegments(actualPath);
    final pattern = _cleanSegments(patternPath);
    if (actual.length != pattern.length) return false;
    for (var i = 0; i < pattern.length; i++) {
      final patSeg = pattern[i];
      if (patSeg.startsWith(':') ||
          (patSeg.startsWith('{') && patSeg.endsWith('}'))) {
        continue;
      }
      if (patSeg.toLowerCase() != actual[i].toLowerCase()) {
        return false;
      }
    }
    return true;
  }

  static List<String> _cleanSegments(String raw) {
    var trimmed = raw.trim();
    final q = trimmed.indexOf('?');
    if (q >= 0) trimmed = trimmed.substring(0, q);
    return trimmed
        .split('/')
        .where((segment) => segment.trim().isNotEmpty)
        .toList();
  }
}

/// Portée `InheritedNotifier` exposant [SpecBridgeSessionController] aux widgets
/// d'édition (`StyleEditBanner`, `VibeChatDialog`, `SpecBridgeInspectorPanel`).
class SpecBridgeScope extends InheritedNotifier<SpecBridgeSessionController> {
  /// Crée une portée exposant [controller].
  const SpecBridgeScope({
    required SpecBridgeSessionController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// Retourne le contrôleur le plus proche dans [context], ou `null`.
  static SpecBridgeSessionController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SpecBridgeScope>()?.notifier;
}
