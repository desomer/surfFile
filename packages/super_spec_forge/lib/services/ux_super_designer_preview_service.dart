/// Service de provisionnement et de gestion du bac à sable persistant
/// d'aperçu `SuperDesigner` depuis le Wizard UX ([UxSuperDesignerPreviewService]).
///
/// L'application UX complète du projet (toutes les pages, cadres et repositories)
/// est persistée directement sous `<workspaceRoot>/exports/ux_preview/<projectSlug>/`
/// afin de conserver les retouches faites dans `SuperDesigner` entre deux ouvertures,
/// tout en offrant une action explicite de régénération depuis la spec UX.
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show immutable;
import 'package:super_designer/super_designer.dart';

import '../models/business_object_model_preferences.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_document_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import '../models/ux/ux_shell_spec.dart';
import 'exporters/spec_super_designer_exporter.dart';
import 'spec_storage_slug.dart';
import 'ux_project_aggregator.dart';

/// Session prête à être montée dans [SuperDesignerApp] pour prévisualiser le projet UX.
@immutable
class UxSuperDesignerPreviewSession {
  /// Crée un descripteur de session de preview.
  const UxSuperDesignerPreviewSession({
    required this.applicationDirectory,
    required this.initialLocation,
    required this.wasExistingSandbox,
    required this.applicationStore,
  });

  /// Dossier de l'application sandboxée sur disque.
  final Directory applicationDirectory;

  /// Route initiale (`'/'` ou `'/...'`) correspondant à l'écran sélectionné.
  final String initialLocation;

  /// `true` si un sandbox existant (potentiellement personnalisé) a été réutilisé sans écrasement.
  final bool wasExistingSandbox;

  /// Magasin d'applications isolé dédié aux previews UX (ne modifie pas les apps récentes de `SuperDesigner` standalone).
  final SandboxedApplicationStore applicationStore;
}

/// Service orchestrant la création, la synchronisation non destructive et la
/// régénération du dossier d'aperçu `SuperDesigner` pour le Wizard UX.
abstract final class UxSuperDesignerPreviewService {
  /// Clé `SharedPreferences` dédiée au chemin actif des previews UX.
  static const String previewActivePathKey =
      'super_spec_forge.ux_preview.active_app.v1';

  /// Clé `SharedPreferences` dédiée aux entrées récentes des previews UX.
  static const String previewRecentAppsKey =
      'super_spec_forge.ux_preview.recent_apps.v1';

  /// Crée un [SandboxedApplicationStore] isolé des préférences globales de `SuperDesigner`.
  static SandboxedApplicationStore createIsolatedApplicationStore() =>
      SandboxedApplicationStore(
        activePathKey: previewActivePathKey,
        recentAppsKey: previewRecentAppsKey,
        maxRecentCount: 10,
      );

  /// Résout le dossier sandboxé persistant pour [project] sous
  /// `<workspaceRoot>/exports/ux_preview/<projectSlug>` (ou
  /// `<workspaceRoot>/exports/ux_preview/<projectSlug>/<featureSlug>` lorsque
  /// [wholeProject] vaut `false`).
  static Directory resolveSandboxDirectory({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    bool wholeProject = true,
  }) {
    final sep = Platform.pathSeparator;
    final projectSeg = SpecStorageSlug.slugify(
      project.id,
      fallback: 'project',
      maxLength: 48,
    );
    final featurePart = wholeProject
        ? ''
        : '$sep${SpecStorageSlug.slugify(project.activeFeatureId, fallback: 'default', maxLength: 48)}';
    return Directory(
      '${SandboxedApplicationStore.normalizePath(workspaceRoot.path)}'
      '${sep}exports${sep}ux_preview$sep$projectSeg$featurePart',
    );
  }

  /// Indique si le dossier sandboxé existe déjà sur disque avec une apparence persistée.
  static Future<bool> hasExistingSandbox({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    bool wholeProject = true,
  }) async {
    final dir = resolveSandboxDirectory(
      workspaceRoot: workspaceRoot,
      project: project,
      wholeProject: wholeProject,
    );
    return SandboxedApplicationStore.appearanceFileFor(dir).exists();
  }

  /// Prépare (ou régénère si [regenerate] vaut `true`) le sandbox d'aperçu pour [screen]
  /// et retourne la [UxSuperDesignerPreviewSession] prête à monter dans [SuperDesignerApp].
  static Future<UxSuperDesignerPreviewSession> prepareSession({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required UxScreenSpec screen,
    bool wholeProject = true,
    bool regenerate = false,
    BusinessObjectModelPreferences? modelPreferencesOverride,
    SandboxedApplicationStore? applicationStore,
  }) async {
    final appStore = applicationStore ?? createIsolatedApplicationStore();
    final projection = wholeProject
        ? UxProjectAggregator.buildWholeProjectProjectionWithOwnership(project)
        : null;
    final effectiveBaseProject = projection?.projectedProject ?? project;
    final targetScreen = _resolveProjectedScreen(
      screen: screen,
      activeFeatureId: project.activeFeatureId,
      projection: projection,
    );
    final targetDir = resolveSandboxDirectory(
      workspaceRoot: workspaceRoot,
      project: effectiveBaseProject,
      wholeProject: wholeProject,
    );

    final appearanceFile = SandboxedApplicationStore.appearanceFileFor(
      targetDir,
    );
    final alreadyExists = await appearanceFile.exists();

    if (regenerate && await targetDir.exists()) {
      await _resetSandboxDirectoryContents(targetDir);
    }

    final appName = '${project.name} — Aperçu UX';

    final inspection = await appStore.inspectDirectory(targetDir);
    if (!inspection.exists) {
      await appStore.createApplication(targetDir, name: appName);
    } else {
      await appStore.openApplication(targetDir, initializeNonEmpty: true);
    }

    // 1. Synchronise / provisionne les repositories fichier (<alias>.json + <alias>.id + schemas/)
    final bundle = SpecSuperDesignerExporter.toBundle(
      effectiveBaseProject,
      modelPreferencesOverride: modelPreferencesOverride,
    );
    final registry = createSuperDesignerRegistry();
    final repoStore = SandboxedApplicationStore.repositoryStoreFor(targetDir);
    final appearanceStore = SandboxedApplicationStore.appearanceStoreFor(
      targetDir,
      registry: registry,
    );

    try {
      final aliasToRepoId = await _ensureFileRepositories(
        repoStore: repoStore,
        bundle: bundle,
        overwriteExisting: regenerate || !alreadyExists,
      );

      // Sauvegarde également le DESIGN.md du projet dans le store de design systems du sandbox
      if (effectiveBaseProject.uxSpec.hasContent) {
        try {
          final designMd =
              bundle.designMarkdown ??
              SpecSuperDesignerExporter.toDesignMarkdown(effectiveBaseProject);
          final preset = DesignMdParser.parseExternal(designMd);
          await CustomDesignSystemStore.forRepositoryStore(
            repoStore,
          ).save(preset);
        } on Object {
          // Tolérant si le DESIGN.md ne peut pas être parsé.
        }
      }

      // 2. Génère l'apparence de référence (et la table screenId -> EditorPageConfig)
      final builtBlueprint =
          SpecSuperDesignerExporter.buildInitialAppearanceWithScreenMap(
            effectiveBaseProject,
          );
      final rewrittenFreshAppearance = _rewriteAppearanceAliases(
        builtBlueprint.appearance,
        aliasToRepoId,
        codec: appearanceStore.codec,
      );

      String initialLocation = '/';

      if (!alreadyExists || regenerate) {
        // Premier lancement ou régénération explicite : sauvegarde l'apparence fraîche complète.
        await appearanceStore.save(rewrittenFreshAppearance);
        initialLocation = _resolveLocationForScreen(
          screen: targetScreen,
          pageByScreenId: builtBlueprint.pageByScreenId,
          activeCatalog: rewrittenFreshAppearance.pageCatalog,
        );
      } else {
        // Sandbox déjà existant : préserve toutes les retouches utilisateur sur toutes les FEATs !
        // Toute nouvelle page UX ou cadre ajouté (sur la FEAT active ou une autre FEAT)
        // et absent du catalogue persisté est injecté sans écraser les pages existantes.
        var persistedAppearance = await appearanceStore.load();
        var catalogChanged = false;
        final freshShells = rewrittenFreshAppearance.pageCatalog.shells;
        if (freshShells.isNotEmpty) {
          final existingShellIds = <String>{
            for (final s in persistedAppearance.pageCatalog.shells) s.id,
          };
          final missingShells = <EditorShellConfig>[
            for (final s in freshShells)
              if (!existingShellIds.contains(s.id)) s,
          ];
          if (missingShells.isNotEmpty) {
            final freshPartition = EditorPageGraph.partitionForPages(
              appearance: rewrittenFreshAppearance,
              registry: registry,
              loadedPageIds: const <String>{},
            );
            final globalSlice = EditorPageAppearanceSlice(
              styles: freshPartition.global.styles,
              components: freshPartition.global.components,
              behaviors: freshPartition.global.behaviors,
              usages: freshPartition.global.usages,
            );
            if (!globalSlice.isEmpty) {
              persistedAppearance = globalSlice.mergeInto(
                persistedAppearance,
                overwriteExisting: false,
              );
            }
            persistedAppearance = persistedAppearance.copyWith(
              pageCatalog: persistedAppearance.pageCatalog.copyWith(
                shells: <EditorShellConfig>[
                  ...persistedAppearance.pageCatalog.shells,
                  ...missingShells,
                ],
                rootShellId:
                    persistedAppearance.pageCatalog.rootShellId ??
                    rewrittenFreshAppearance.pageCatalog.rootShellId,
              ),
            );
            catalogChanged = true;
          }
        }
        for (final freshPage in rewrittenFreshAppearance.pageCatalog.pages) {
          if (!_catalogContainsPageOrPath(
            persistedAppearance.pageCatalog,
            freshPage,
          )) {
            persistedAppearance = _mergeMissingPageIntoPersistedAppearance(
              persisted: persistedAppearance,
              freshAppearance: rewrittenFreshAppearance,
              missingPage: freshPage,
              registry: registry,
            );
            catalogChanged = true;
          }
        }
        if (catalogChanged) {
          await appearanceStore.save(persistedAppearance);
        }

        initialLocation = _resolveLocationForScreen(
          screen: targetScreen,
          pageByScreenId: builtBlueprint.pageByScreenId,
          activeCatalog: persistedAppearance.pageCatalog,
        );
      }

      return UxSuperDesignerPreviewSession(
        applicationDirectory: targetDir,
        initialLocation: initialLocation,
        wasExistingSandbox: alreadyExists && !regenerate,
        applicationStore: appStore,
      );
    } finally {
      repoStore.dispose();
      registry.dispose();
    }
  }

  /// Prépare (ou régénère si [regenerate] vaut `true`) le sandbox d'aperçu `fullApp`
  /// centré sur un cadre applicatif [shell] (ou sur le cadre principal du projet).
  static Future<UxSuperDesignerPreviewSession> prepareShellSession({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    UxShellSpec? shell,
    bool wholeProject = true,
    bool regenerate = false,
    BusinessObjectModelPreferences? modelPreferencesOverride,
    SandboxedApplicationStore? applicationStore,
  }) async {
    final projection = wholeProject
        ? UxProjectAggregator.buildWholeProjectProjectionWithOwnership(project)
        : null;
    final effectiveProject = projection?.projectedProject ?? project;
    final nav = effectiveProject.uxSpec.navigation;

    UxScreenSpec? targetScreen;
    if (shell != null) {
      final shellRoutes = nav.routes
          .where((r) => !r.pageType.isModal && r.shellId == shell.id)
          .toList();
      for (final route in shellRoutes) {
        final matched = effectiveProject.uxSpec.screens
            .where((s) => s.routeId == route.id)
            .firstOrNull;
        if (matched != null) {
          targetScreen = matched;
          break;
        }
      }
      if (targetScreen == null && shellRoutes.isNotEmpty) {
        final r = shellRoutes.first;
        targetScreen = UxScreenSpec(
          id: 'scr_shell_preview_${r.id}',
          code: 'SHELL',
          name: r.title,
          routeId: r.id,
        );
      }
    }
    targetScreen ??=
        effectiveProject.uxSpec.screens.firstOrNull ??
        UxScreenSpec(
          id: 'scr_shell_preview',
          code: 'SHELL',
          name: shell?.name ?? 'Cadre applicatif',
          routeId: nav.homeRouteId,
        );

    return prepareSession(
      workspaceRoot: workspaceRoot,
      project: project,
      screen: targetScreen,
      wholeProject: wholeProject,
      regenerate: regenerate,
      modelPreferencesOverride: modelPreferencesOverride,
      applicationStore: applicationStore,
    );
  }

  /// Prépare (ou régénère si [regenerate] vaut `true`) le sandbox d'aperçu pour un
  /// document A4 [document] et retourne la [UxSuperDesignerPreviewSession] prête à monter.
  static Future<UxSuperDesignerPreviewSession> prepareDocumentSession({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required UxDocumentSpec document,
    bool wholeProject = true,
    bool regenerate = false,
    BusinessObjectModelPreferences? modelPreferencesOverride,
    SandboxedApplicationStore? applicationStore,
  }) => prepareSession(
    workspaceRoot: workspaceRoot,
    project: project,
    screen: document.toEquivalentScreenSpec(),
    wholeProject: wholeProject,
    regenerate: regenerate,
    modelPreferencesOverride: modelPreferencesOverride,
    applicationStore: applicationStore,
  );

  /// Résout le dossier sandboxé persistant pour un document A4 (partagé avec le projet).
  static Directory resolveDocumentSandboxDirectory({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    bool wholeProject = true,
  }) => resolveSandboxDirectory(
    workspaceRoot: workspaceRoot,
    project: project,
    wholeProject: wholeProject,
  );

  static Future<Map<String, String>> _ensureFileRepositories({
    required JsonRepositoryStore repoStore,
    required SuperDesignerExportBundle bundle,
    required bool overwriteExisting,
  }) async {
    final existingCatalog = await repoStore.catalog();
    final byLowerName = <String, JsonRepositoryEntry>{
      for (final entry in existingCatalog) entry.name.toLowerCase(): entry,
    };
    final byId = <String, JsonRepositoryEntry>{
      for (final entry in existingCatalog) entry.id: entry,
    };
    final aliasToId = <String, String>{
      for (final entry in existingCatalog) entry.name: entry.id,
    };

    for (final seedEntry in bundle.repositoriesSeedData.entries) {
      final alias = seedEntry.key;
      final seed = seedEntry.value;
      final schema = bundle.repositoriesJsonSchemas[alias];
      final deterministicId =
          SpecBridgeDiffAnalyzer.deterministicRepositoryIdForAlias(alias);

      final existing =
          byLowerName[alias.toLowerCase()] ?? byId[deterministicId];
      if (existing == null) {
        final createdId = await repoStore.createWithId(
          alias,
          id: deterministicId,
          initialDocument: seed,
          jsonSchema: schema,
        );
        aliasToId[alias] = createdId;
      } else {
        aliasToId[alias] = existing.id;
        if (overwriteExisting) {
          await repoStore.saveJsonSchema(
            existing.id,
            null,
            validateCurrentDocument: false,
          );
          await repoStore.replaceDocumentById(existing.id, seed);
          if (schema != null) {
            await repoStore.saveJsonSchema(
              existing.id,
              schema,
              validateCurrentDocument: true,
            );
          }
        }
      }
    }
    return aliasToId;
  }

  static Appearance _rewriteAppearanceAliases(
    Appearance appearance,
    Map<String, String> aliasToRepoId, {
    required AppearanceCodec codec,
  }) {
    if (aliasToRepoId.isEmpty) return appearance;
    final raw = codec.toJson(appearance);
    final rewritten = rewriteVibePatchRepositoryAliases(
      Map<String, dynamic>.from(raw),
      aliasToRepoId,
    );
    return codec.fromJson(rewritten);
  }

  static bool _catalogContainsPageOrPath(
    EditorPageCatalog catalog,
    EditorPageConfig target,
  ) {
    for (final page in catalog.pages) {
      if (page.id == target.id ||
          page.path.toLowerCase() == target.path.toLowerCase()) {
        return true;
      }
    }
    return false;
  }

  static Appearance _mergeMissingPageIntoPersistedAppearance({
    required Appearance persisted,
    required Appearance freshAppearance,
    required EditorPageConfig missingPage,
    required Registry registry,
  }) {
    final freshPartition = EditorPageGraph.partitionForPages(
      appearance: freshAppearance,
      registry: registry,
      loadedPageIds: <String>{missingPage.id},
    );
    final slice = freshPartition.pages[missingPage.id];
    final mergedShells = List<EditorShellConfig>.from(
      persisted.pageCatalog.shells,
    );
    final knownShellIds = <String>{for (final s in mergedShells) s.id};
    var merged = persisted;
    final targetShellId = missingPage.shellId;
    if (targetShellId != null &&
        targetShellId.isNotEmpty &&
        !knownShellIds.contains(targetShellId)) {
      final freshShell = freshAppearance.pageCatalog.shells
          .where((s) => s.id == targetShellId)
          .firstOrNull;
      if (freshShell != null) {
        mergedShells.add(freshShell);
        final globalSlice = EditorPageAppearanceSlice(
          styles: freshPartition.global.styles,
          components: freshPartition.global.components,
          behaviors: freshPartition.global.behaviors,
          usages: freshPartition.global.usages,
        );
        if (!globalSlice.isEmpty) {
          merged = globalSlice.mergeInto(merged, overwriteExisting: false);
        }
      }
    }
    final nextHomePageId =
        (merged.pageCatalog.homePageId == null ||
            merged.pageCatalog.homePageId!.trim().isEmpty)
        ? freshAppearance.pageCatalog.homePageId
        : merged.pageCatalog.homePageId;
    merged = merged.copyWith(
      pageCatalog: merged.pageCatalog.copyWith(
        pages: <EditorPageConfig>[
          ...merged.pageCatalog.pages,
          missingPage,
        ],
        shells: mergedShells,
        homePageId: nextHomePageId,
      ),
    );
    if (slice != null && !slice.isEmpty) {
      merged = slice.mergeInto(merged, overwriteExisting: false);
    }
    return merged;
  }

  static UxScreenSpec _resolveProjectedScreen({
    required UxScreenSpec screen,
    required String activeFeatureId,
    required UxWholeProjectProjectionResult? projection,
  }) {
    if (projection == null) return screen;
    final screens = projection.projectedProject.uxSpec.screens;
    final ownerById = projection.ownershipMap.ownerOfScreen(screen.id);
    if (ownerById != null && ownerById.featureId == activeFeatureId) {
      return screens.where((s) => s.id == screen.id).firstOrNull ?? screen;
    }
    for (final entry in projection.ownershipMap.screens.entries) {
      if (entry.value.featureId == activeFeatureId &&
          entry.value.originalItemId == screen.id) {
        return screens.where((s) => s.id == entry.key).firstOrNull ?? screen;
      }
    }
    return screens.where((s) => s.id == screen.id).firstOrNull ?? screen;
  }

  static String _resolveLocationForScreen({
    required UxScreenSpec screen,
    required Map<String, EditorPageConfig> pageByScreenId,
    required EditorPageCatalog activeCatalog,
  }) {
    final expected = pageByScreenId[screen.id];
    if (expected != null) {
      for (final page in activeCatalog.pages) {
        if (page.id == expected.id) {
          return _materializeLocation(page);
        }
      }
      for (final page in activeCatalog.pages) {
        if (page.path.toLowerCase() == expected.path.toLowerCase()) {
          return _materializeLocation(page);
        }
      }
    }
    return '/';
  }

  static String _materializeLocation(EditorPageConfig page) {
    final segments = page.path.split('/');
    final resolved = <String>[];
    for (final seg in segments) {
      if (seg.startsWith(':')) {
        final match = RegExp(r'^:(\w+)').firstMatch(seg);
        final paramName = match?.group(1) ?? '';
        final value = page.defaultParameters[paramName];
        resolved.add(
          Uri.encodeComponent(
            (value != null && value.trim().isNotEmpty) ? value.trim() : '1',
          ),
        );
      } else {
        resolved.add(seg);
      }
    }
    final joined = resolved.join('/');
    return joined.isEmpty ? '/' : (joined.startsWith('/') ? joined : '/$joined');
  }

  static Future<void> _resetSandboxDirectoryContents(Directory dir) async {
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      await entity.delete(recursive: true);
    }
  }
}
