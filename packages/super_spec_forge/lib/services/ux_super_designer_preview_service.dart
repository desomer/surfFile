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
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_document_spec.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import '../models/ux/ux_shell_spec.dart';
import 'business_object_examples_builder.dart';
import 'exporters/spec_super_designer_exporter.dart';
import 'exporters/ux_super_designer_prompt_exporter.dart';
import 'spec_storage_slug.dart';
import 'ux_project_aggregator.dart';

/// Portée de régénération du bac à sable `SuperDesigner` depuis la spécification UX.
enum UxPreviewRegenerateScope {
  /// Conserve le bac à sable existant et n'injecte que les nouvelles pages ou cadres manquants.
  none,

  /// Régénère uniquement l'écran, le document A4 ou le cadre applicatif actuellement ciblé,
  /// sans écraser les autres pages ni les données des repositories existants.
  currentTarget,

  /// Régénère toutes les pages (écrans, documents et routes) de la feature active,
  /// sans écraser les pages des autres features ni les données des repositories existants.
  activeFeature,

  /// Supprime et reconstruit intégralement le bac à sable (toutes les pages de toutes les features,
  /// tous les cadres, le thème et les données seed des repositories).
  wholeProject,
}

/// Session prête à être montée dans [SuperDesignerApp] pour prévisualiser le projet UX.
@immutable
class UxSuperDesignerPreviewSession {
  /// Crée un descripteur de session de preview.
  UxSuperDesignerPreviewSession({
    required this.applicationDirectory,
    required this.initialLocation,
    required this.wasExistingSandbox,
    required this.applicationStore,
    required this.projectName,
    required this.customDesignGuide,
    required this.superDesignerPrompt,
    required this.specBridgeBundle,
    required this.specBridgeDirectory,
    Map<String, String> aliasToRepositoryId = const <String, String>{},
    Map<String, String> screenPromptsByPageId = const <String, String>{},
  }) : aliasToRepositoryId = Map<String, String>.unmodifiable(
         aliasToRepositoryId,
       ),
       screenPromptsByPageId = Map<String, String>.unmodifiable(
         screenPromptsByPageId,
       );

  /// Dossier de l'application sandboxée sur disque.
  final Directory applicationDirectory;

  /// Route initiale (`'/'` ou `'/...'`) correspondant à l'écran sélectionné.
  final String initialLocation;

  /// `true` si un sandbox existant (potentiellement personnalisé) a été réutilisé sans écrasement.
  final bool wasExistingSandbox;

  /// Magasin d'applications isolé dédié aux previews UX (ne modifie pas les apps récentes de `SuperDesigner` standalone).
  final SandboxedApplicationStore applicationStore;

  /// Nom du projet source utilisé pour générer ce bac à sable.
  final String projectName;

  /// Charte `DESIGN.md` transmise à `SuperDesignerApp.customDesignGuide` (injectée dans le guide statique Vibe IA).
  final String customDesignGuide;

  /// Prompt Markdown projet complet généré par `SuperSpecForge` (`UxSuperDesignerPromptExporter`).
  final String superDesignerPrompt;

  /// Bundle `SpecBridge` généré depuis la spec UX et chargé automatiquement par `SuperDesignerApp`.
  final SpecBridgeBundle specBridgeBundle;

  /// Dossier `<sandbox>/spec_bridge` lié dans `app.json` (`specBridgeDirectory`).
  final Directory specBridgeDirectory;

  /// Correspondance exacte `<repoAlias> -> <repositoryId 32 hex>` dans le sandbox actif.
  final Map<String, String> aliasToRepositoryId;

  /// Prompts Markdown ciblés par écran (`<pageId> -> prompt écran`), ne contenant
  /// que les repositories, routes, règles et parcours utiles à chaque écran.
  final Map<String, String> screenPromptsByPageId;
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

  /// Exporte la maquette partagée Écrans/Documents telle qu'elle est enregistrée.
  static Future<Directory> exportSavedPreview({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required Directory exportDirectory,
  }) async {
    final source = resolveSandboxDirectory(
      workspaceRoot: workspaceRoot,
      project: project,
    );
    if (!await SandboxedApplicationStore.appearanceFileFor(source).exists()) {
      throw const FileSystemException(
        'Aucune maquette enregistrée. Ouvrez d’abord un aperçu depuis Écrans ou Documents.',
      );
    }
    final target = Directory(
      '${exportDirectory.path}${Platform.pathSeparator}super_designer_app',
    );
    return SandboxedApplicationStore().exportSnapshot(source, target);
  }

  /// Prépare (ou régénère selon [regenerateScope] / [regenerate]) le sandbox d'aperçu
  /// pour [screen] et retourne la [UxSuperDesignerPreviewSession] prête à monter dans
  /// [SuperDesignerApp].
  static Future<UxSuperDesignerPreviewSession> prepareSession({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required UxScreenSpec screen,
    bool wholeProject = true,
    bool regenerate = false,
    UxPreviewRegenerateScope? regenerateScope,
    String? targetPageIdOverride,
    String? regenerateShellId,
    BusinessObjectModelPreferences? modelPreferencesOverride,
    SandboxedApplicationStore? applicationStore,
  }) async {
    final effectiveScope =
        regenerateScope ??
        (regenerate
            ? UxPreviewRegenerateScope.wholeProject
            : UxPreviewRegenerateScope.none);
    final isFullRegenerate =
        effectiveScope == UxPreviewRegenerateScope.wholeProject;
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

    if (isFullRegenerate && await targetDir.exists()) {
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
      seedCount: BusinessObjectExamplesBuilder.defaultExampleCount,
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
        overwriteExisting: isFullRegenerate || !alreadyExists,
      );

      // Sauvegarde également le DESIGN.md du projet dans le store de design systems du sandbox
      final designMd =
          bundle.designMarkdown ??
          SpecSuperDesignerExporter.toDesignMarkdown(effectiveBaseProject);
      if (effectiveBaseProject.uxSpec.hasContent) {
        try {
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
      EditorPageCatalog activeCatalog = rewrittenFreshAppearance.pageCatalog;

      if (!alreadyExists || isFullRegenerate) {
        // Premier lancement ou régénération complète : sauvegarde l'apparence fraîche complète.
        await appearanceStore.save(rewrittenFreshAppearance);
        initialLocation = _resolveLocationForScreen(
          screen: targetScreen,
          pageByScreenId: builtBlueprint.pageByScreenId,
          activeCatalog: rewrittenFreshAppearance.pageCatalog,
          targetPageIdOverride: targetPageIdOverride,
        );
      } else {
        // Sandbox déjà existant : préserve toutes les retouches utilisateur hors portée demandée.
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
              loadedPageIds: <String>{
                for (final p in rewrittenFreshAppearance.pageCatalog.pages) p.id,
              },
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

        // Détermine les pages (ou le shell) à régénérer de manière ciblée.
        final targetFreshPages = <EditorPageConfig>[];
        if (effectiveScope == UxPreviewRegenerateScope.currentTarget) {
          if (regenerateShellId != null && regenerateShellId.trim().isNotEmpty) {
            final freshShell = freshShells
                .where((s) => s.id == regenerateShellId.trim())
                .firstOrNull;
            if (freshShell != null) {
              persistedAppearance = _replaceShellInPersistedAppearance(
                persisted: persistedAppearance,
                freshAppearance: rewrittenFreshAppearance,
                freshShell: freshShell,
                registry: registry,
              );
              catalogChanged = true;
            }
          } else {
            final targetPage = _resolveTargetFreshPage(
              screen: targetScreen,
              pageByScreenId: builtBlueprint.pageByScreenId,
              freshCatalog: rewrittenFreshAppearance.pageCatalog,
              targetPageIdOverride: targetPageIdOverride,
            );
            if (targetPage != null) {
              targetFreshPages.add(targetPage);
            }
          }
        } else if (effectiveScope == UxPreviewRegenerateScope.activeFeature) {
          targetFreshPages.addAll(
            _resolveActiveFeatureFreshPages(
              activeFeatureId: project.activeFeatureId,
              effectiveBaseProject: effectiveBaseProject,
              projection: projection,
              pageByScreenId: builtBlueprint.pageByScreenId,
              freshCatalog: rewrittenFreshAppearance.pageCatalog,
            ),
          );
        }

        final targetFreshPageIds = <String>{
          for (final p in targetFreshPages) p.id,
        };
        for (final freshPage in rewrittenFreshAppearance.pageCatalog.pages) {
          if (targetFreshPageIds.contains(freshPage.id)) continue;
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

        if (targetFreshPages.isNotEmpty) {
          persistedAppearance = await _replacePagesInPersistedAppearance(
            persisted: persistedAppearance,
            freshAppearance: rewrittenFreshAppearance,
            targetFreshPages: targetFreshPages,
            appearanceStore: appearanceStore,
            registry: registry,
          );
          catalogChanged = true;
        }

        if (catalogChanged) {
          await appearanceStore.save(persistedAppearance);
        }

        activeCatalog = persistedAppearance.pageCatalog;
        initialLocation = _resolveLocationForScreen(
          screen: targetScreen,
          pageByScreenId: builtBlueprint.pageByScreenId,
          activeCatalog: persistedAppearance.pageCatalog,
          targetPageIdOverride: targetPageIdOverride,
        );
      }

      // 3. Synchronise le contexte IA SuperSpecForge (SpecBridge + prompt_super_designer.md)
      // sans jamais écraser les retouches visuelles ni les données saisies dans le sandbox.
      final superDesignerPrompt =
          bundle.superDesignerChatPrompt ??
          SpecSuperDesignerExporter.toSuperDesignerChatPrompt(
            effectiveBaseProject,
          );
      final specBridgeDir = Directory(
        '${targetDir.path}${Platform.pathSeparator}spec_bridge',
      );
      final specBridgeBundle = buildSpecBridgeBundle(
        project: effectiveBaseProject,
        bundle: bundle,
        pageByScreenId: builtBlueprint.pageByScreenId,
        activeCatalog: activeCatalog,
        designMarkdown: designMd,
      );
      await const SpecBridgeFolderStore().writeBundle(
        specBridgeDir,
        specBridgeBundle,
      );
      await appStore.updateManifestSpecBridgeDirectory(
        targetDir,
        specBridgeDir.path,
      );
      await File(
        '${targetDir.path}${Platform.pathSeparator}prompt_super_designer.md',
      ).writeAsString(superDesignerPrompt, flush: true);

      final screenById = <String, UxScreenSpec>{
        for (final s in effectiveBaseProject.uxSpec.screens) s.id: s,
        for (final d in effectiveBaseProject.uxSpec.documents)
          d.toEquivalentScreenSpec().id: d.toEquivalentScreenSpec(),
      };
      final screenPromptsByPageId = <String, String>{};
      for (final page in specBridgeBundle.pages) {
        final matchedScreen = screenById[page.screenId];
        if (matchedScreen != null) {
          screenPromptsByPageId[page.pageId] =
              UxSuperDesignerPromptExporter.exportForScreen(
                effectiveBaseProject,
                matchedScreen,
              );
        }
      }

      return UxSuperDesignerPreviewSession(
        applicationDirectory: targetDir,
        initialLocation: initialLocation,
        wasExistingSandbox: alreadyExists && !isFullRegenerate,
        applicationStore: appStore,
        projectName: effectiveBaseProject.name,
        customDesignGuide: designMd,
        superDesignerPrompt: superDesignerPrompt,
        specBridgeBundle: specBridgeBundle,
        specBridgeDirectory: specBridgeDir,
        aliasToRepositoryId: aliasToRepoId,
        screenPromptsByPageId: screenPromptsByPageId,
      );
    } finally {
      repoStore.dispose();
      registry.dispose();
    }
  }

  /// Prépare (ou régénère selon [regenerateScope] / [regenerate]) le sandbox d'aperçu `fullApp`
  /// centré sur un cadre applicatif [shell] (ou sur le cadre principal du projet).
  static Future<UxSuperDesignerPreviewSession> prepareShellSession({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    UxShellSpec? shell,
    bool wholeProject = true,
    bool regenerate = false,
    UxPreviewRegenerateScope? regenerateScope,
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

    final targetShellId =
        shell?.id ??
        (nav.rootShellId.trim().isNotEmpty
            ? nav.rootShellId.trim()
            : nav.shells.firstOrNull?.id);

    return prepareSession(
      workspaceRoot: workspaceRoot,
      project: project,
      screen: targetScreen,
      wholeProject: wholeProject,
      regenerate: regenerate,
      regenerateScope: regenerateScope,
      regenerateShellId: targetShellId,
      modelPreferencesOverride: modelPreferencesOverride,
      applicationStore: applicationStore,
    );
  }

  /// Prépare (ou régénère selon [regenerateScope] / [regenerate]) le sandbox d'aperçu pour un
  /// document A4 [document] et retourne la [UxSuperDesignerPreviewSession] prête à monter.
  static Future<UxSuperDesignerPreviewSession> prepareDocumentSession({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required UxDocumentSpec document,
    bool wholeProject = true,
    bool regenerate = false,
    UxPreviewRegenerateScope? regenerateScope,
    String? targetPageIdOverride,
    BusinessObjectModelPreferences? modelPreferencesOverride,
    SandboxedApplicationStore? applicationStore,
  }) => prepareSession(
    workspaceRoot: workspaceRoot,
    project: project,
    screen: document.toEquivalentScreenSpec(),
    wholeProject: wholeProject,
    regenerate: regenerate,
    regenerateScope: regenerateScope,
    targetPageIdOverride: targetPageIdOverride,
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

  static EditorPageConfig? _resolveTargetFreshPage({
    required UxScreenSpec screen,
    required Map<String, EditorPageConfig> pageByScreenId,
    required EditorPageCatalog freshCatalog,
    String? targetPageIdOverride,
  }) {
    final overrideId = targetPageIdOverride?.trim() ?? '';
    if (overrideId.isNotEmpty) {
      for (final page in freshCatalog.pages) {
        if (page.id == overrideId) return page;
      }
    }
    final expected = pageByScreenId[screen.id];
    if (expected != null) {
      for (final page in freshCatalog.pages) {
        if (page.id == expected.id) return page;
      }
      for (final page in freshCatalog.pages) {
        if (page.path.toLowerCase() == expected.path.toLowerCase()) {
          return page;
        }
      }
    }
    return null;
  }

  static List<EditorPageConfig> _resolveActiveFeatureFreshPages({
    required String activeFeatureId,
    required SpecForgeProject effectiveBaseProject,
    required UxWholeProjectProjectionResult? projection,
    required Map<String, EditorPageConfig> pageByScreenId,
    required EditorPageCatalog freshCatalog,
  }) {
    if (projection == null) {
      return List<EditorPageConfig>.from(freshCatalog.pages);
    }
    final ownedScreenIds = <String>{
      for (final entry in projection.ownershipMap.screens.entries)
        if (entry.value.featureId == activeFeatureId) entry.key,
      for (final entry in projection.ownershipMap.documents.entries)
        if (entry.value.featureId == activeFeatureId) entry.key,
    };
    final ownedRoutePaths = <String>{
      for (final route in effectiveBaseProject.uxSpec.navigation.routes)
        if (projection.ownershipMap.ownerOfRoute(route.id)?.featureId ==
            activeFeatureId)
          route.path.toLowerCase(),
    };
    final ownedPageIds = <String>{
      for (final sid in ownedScreenIds)
        if (pageByScreenId[sid] != null) pageByScreenId[sid]!.id,
    };
    return <EditorPageConfig>[
      for (final page in freshCatalog.pages)
        if (ownedPageIds.contains(page.id) ||
            ownedRoutePaths.contains(page.path.toLowerCase()))
          page,
    ];
  }

  static Future<Appearance> _replacePagesInPersistedAppearance({
    required Appearance persisted,
    required Appearance freshAppearance,
    required List<EditorPageConfig> targetFreshPages,
    required PagedFileAppearanceStore appearanceStore,
    required Registry registry,
  }) async {
    final allFreshPageIds = <String>{
      for (final p in freshAppearance.pageCatalog.pages) p.id,
    };
    final freshPartition = EditorPageGraph.partitionForPages(
      appearance: freshAppearance,
      registry: registry,
      loadedPageIds: allFreshPageIds,
    );

    var merged = persisted;
    for (final freshPage in targetFreshPages) {
      final existingIdx = merged.pageCatalog.pages.indexWhere(
        (p) =>
            p.id == freshPage.id ||
            (!p.pageType.isModal &&
                !freshPage.pageType.isModal &&
                p.path.toLowerCase() == freshPage.path.toLowerCase()),
      );

      final nextPages = List<EditorPageConfig>.from(merged.pageCatalog.pages);
      var nextHomePageId = merged.pageCatalog.homePageId;

      if (existingIdx >= 0) {
        final existingPage = nextPages[existingIdx];
        final existingSlice = await appearanceStore.loadPage(existingPage.id);
        merged = existingSlice.mergeInto(merged, overwriteExisting: true);
        merged = EditorPageGraph.remove(
          appearance: merged,
          registry: registry,
          pageId: existingPage.id,
        );
        nextPages[existingIdx] = freshPage;
        if (nextHomePageId == existingPage.id) {
          nextHomePageId = freshPage.id;
        }
      } else {
        nextPages.add(freshPage);
      }

      if (nextHomePageId == null || nextHomePageId.trim().isEmpty) {
        nextHomePageId = freshAppearance.pageCatalog.homePageId;
      }

      final mergedShells = List<EditorShellConfig>.from(
        merged.pageCatalog.shells,
      );
      final targetShellId = freshPage.shellId;
      if (targetShellId != null &&
          targetShellId.isNotEmpty &&
          !mergedShells.any((s) => s.id == targetShellId)) {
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

      merged = merged.copyWith(
        pageCatalog: merged.pageCatalog.copyWith(
          pages: nextPages,
          shells: mergedShells,
          homePageId: nextHomePageId,
        ),
      );

      final freshSlice = freshPartition.pages[freshPage.id];
      if (freshSlice != null && !freshSlice.isEmpty) {
        merged = freshSlice.mergeInto(merged, overwriteExisting: true);
      }
    }

    return merged;
  }

  static Appearance _replaceShellInPersistedAppearance({
    required Appearance persisted,
    required Appearance freshAppearance,
    required EditorShellConfig freshShell,
    required Registry registry,
  }) {
    final originalCatalog = persisted.pageCatalog;
    var merged = persisted;
    if (originalCatalog.shells.any((s) => s.id == freshShell.id)) {
      merged = EditorPageGraph.removeShell(
        appearance: merged,
        registry: registry,
        shellId: freshShell.id,
      ).appearance;
    }

    final nextShells = <EditorShellConfig>[];
    var replaced = false;
    for (final s in originalCatalog.shells) {
      if (s.id == freshShell.id) {
        nextShells.add(freshShell);
        replaced = true;
      } else {
        nextShells.add(s);
      }
    }
    if (!replaced) {
      nextShells.add(freshShell);
    }

    merged = merged.copyWith(
      pageCatalog: originalCatalog.copyWith(
        shells: nextShells,
        rootShellId:
            originalCatalog.rootShellId ??
            freshAppearance.pageCatalog.rootShellId,
      ),
    );

    final freshRemoval = EditorPageGraph.removeShell(
      appearance: freshAppearance,
      registry: registry,
      shellId: freshShell.id,
    );
    final exclusiveIds = <String>{
      freshShell.id,
      for (final ref in freshRemoval.removed) ref.id,
    };
    final sharedIds = <String>{
      for (final ref in freshRemoval.preserved) ref.id,
    };

    EditorPageAppearanceSlice sliceForIds(Set<String> ids) =>
        EditorPageAppearanceSlice(
          styles: <String, ContainerStyle>{
            for (final id in ids)
              if (freshAppearance.styles.containsKey(id))
                id: freshAppearance.styles[id]!,
          },
          components: <String, ComponentConfig>{
            for (final id in ids)
              if (freshAppearance.components.containsKey(id))
                id: freshAppearance.components[id]!,
          },
          behaviors: <String, List<ComponentBehavior>>{
            for (final id in ids)
              if (freshAppearance.behaviors.containsKey(id))
                id: freshAppearance.behaviors[id]!,
          },
          usages: <String, ComponentUsage>{
            for (final id in ids)
              if (freshAppearance.usages.containsKey(id))
                id: freshAppearance.usages[id]!,
          },
        );

    final sharedSlice = sliceForIds(sharedIds);
    if (!sharedSlice.isEmpty) {
      merged = sharedSlice.mergeInto(merged, overwriteExisting: false);
    }
    final exclusiveSlice = sliceForIds(exclusiveIds);
    if (!exclusiveSlice.isEmpty) {
      merged = exclusiveSlice.mergeInto(merged, overwriteExisting: true);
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
    final docs = projection.projectedProject.uxSpec.documents;
    final docOwnerById = projection.ownershipMap.ownerOfDocument(screen.id);
    if (docOwnerById != null && docOwnerById.featureId == activeFeatureId) {
      return docs
              .where((d) => d.id == screen.id)
              .firstOrNull
              ?.toEquivalentScreenSpec() ??
          screen;
    }
    for (final entry in projection.ownershipMap.documents.entries) {
      if (entry.value.featureId == activeFeatureId &&
          entry.value.originalItemId == screen.id) {
        return docs
                .where((d) => d.id == entry.key)
                .firstOrNull
                ?.toEquivalentScreenSpec() ??
            screen;
      }
    }
    return screens.where((s) => s.id == screen.id).firstOrNull ?? screen;
  }

  static String _resolveLocationForScreen({
    required UxScreenSpec screen,
    required Map<String, EditorPageConfig> pageByScreenId,
    required EditorPageCatalog activeCatalog,
    String? targetPageIdOverride,
  }) {
    final overrideId = targetPageIdOverride?.trim() ?? '';
    if (overrideId.isNotEmpty) {
      for (final page in activeCatalog.pages) {
        if (page.id == overrideId) {
          return _materializeLocation(page);
        }
      }
    }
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

  /// Construit le [SpecBridgeBundle] complet à partir du projet UX [project],
  /// de son [bundle] de repositories et du catalogue de pages actif.
  ///
  /// Ce bundle est écrit dans `<sandbox>/spec_bridge/` et lié via
  /// `app.json` (`specBridgeDirectory`) afin que le `VibeChatDialog` embarqué
  /// dans `SuperDesigner` injecte automatiquement la spécification exacte de
  /// chaque page dans son contexte IA.
  static SpecBridgeBundle buildSpecBridgeBundle({
    required SpecForgeProject project,
    required SuperDesignerExportBundle bundle,
    required Map<String, EditorPageConfig> pageByScreenId,
    required EditorPageCatalog activeCatalog,
    String? designMarkdown,
    DateTime? now,
  }) {
    final generatedAt = (now ?? DateTime.now()).toUtc();
    final safeAliasPattern = RegExp(r'^[a-zA-Z_][a-zA-Z0-9_-]{0,63}$');

    // 1. Repositories (schémas, seeds, chemins d'attributs et règles métier)
    final repositories = <String, SpecBridgeRepositorySpec>{};
    final objectIdToRepo = <String, SpecBridgeRepositorySpec>{};
    for (final obj in project.businessObjects) {
      final alias = SpecSuperDesignerExporter.repoAliasFor(obj);
      if (!safeAliasPattern.hasMatch(alias) ||
          repositories.containsKey(alias)) {
        continue;
      }
      final schema = bundle.repositoriesJsonSchemas[alias];
      final seed = bundle.repositoriesSeedData[alias];
      if (schema == null || schema.isEmpty || seed == null) continue;
      final collectionKey = SpecSuperDesignerExporter.collectionKeyFor(alias);
      final objRules = <SpecBridgePageRule>[
        for (final rule in project.businessRules)
          if (rule.active &&
              rule.targetObjectIds.contains(obj.id) &&
              (rule.code.trim().isNotEmpty || rule.title.trim().isNotEmpty))
            SpecBridgePageRule(
              code: rule.code.trim(),
              title: rule.title.trim(),
              category: rule.category.label,
              condition: rule.condition.trim(),
              effect: rule.effect.trim(),
              errorMessage: rule.errorMessage.trim(),
            ),
      ];
      final repoSpec = SpecBridgeRepositorySpec(
        alias: alias,
        collectionKey: collectionKey,
        title: obj.name.trim().isNotEmpty ? obj.name.trim() : alias,
        technicalName: obj.technicalName.trim().isNotEmpty
            ? obj.technicalName.trim()
            : alias,
        description: obj.description.trim(),
        jsonSchema: schema,
        seedData: seed,
        fieldPaths: _flattenBusinessObjectFields(obj.attributes),
        businessRules: objRules,
      );
      repositories[alias] = repoSpec;
      objectIdToRepo[obj.id] = repoSpec;
    }

    // 2. Cadres applicatifs (Shells)
    final nav = project.uxSpec.navigation;
    final shellEntries = <SpecBridgeShellEntry>[];
    final seenShellIds = <String>{};
    for (final shell in nav.shells) {
      final id = shell.id.trim();
      final name = shell.name.trim().isNotEmpty ? shell.name.trim() : id;
      if (id.isEmpty || !seenShellIds.add(id)) continue;
      shellEntries.add(
        SpecBridgeShellEntry(
          id: id,
          name: name,
          pattern: shell.pattern.name,
          isRootShell:
              nav.rootShellId == id || activeCatalog.rootShellId == id,
          description: shell.description.trim(),
          hasAppBar: shell.hasAppBar,
          hasBreadcrumbs: shell.hasBreadcrumbs,
          hasGlobalSearch: shell.hasGlobalSearch,
          hasSidebarStart: shell.hasSidebarStart,
          sidebarStartWidth: shell.sidebarStartWidth,
          hasSidebarEnd: shell.hasSidebarEnd,
          sidebarEndWidth: shell.sidebarEndWidth,
          hasDrawer: shell.hasDrawer,
          hasEndDrawer: shell.hasEndDrawer,
          hasBottomNavigationBar: shell.hasBottomNavigationBar,
          hasFloatingActionButton: shell.hasFloatingActionButton,
          hasBottomSheet: shell.hasBottomSheet,
          headerSpan: shell.headerSpan.name,
          responsiveSidebarToDrawer: shell.responsiveSidebarToDrawer,
          bodyMode: shell.bodyMode.name,
        ),
      );
    }

    // 3. Pages (écrans UX + documents A4 convertis en écrans équivalents)
    final allScreens = <UxScreenSpec>[
      ...project.uxSpec.screens,
      for (final doc in project.uxSpec.documents) doc.toEquivalentScreenSpec(),
    ];
    final pages = <SpecBridgePageSpec>[];
    final usedPageIds = <String>{};
    final usedSlugsLower = <String>{};

    for (var i = 0; i < allScreens.length; i++) {
      final screen = allScreens[i];
      final mappedPage = pageByScreenId[screen.id];
      final route = nav.findRoute(screen.routeId);
      final rawRoutePath = (mappedPage?.path ?? route?.path ?? '/').trim();
      final routePath = rawRoutePath.isEmpty
          ? '/'
          : (rawRoutePath.startsWith('/') ? rawRoutePath : '/$rawRoutePath');

      final rawPageId = (mappedPage?.id ?? '').trim().isNotEmpty
          ? mappedPage!.id.trim()
          : (routePath == '/'
                ? 'root'
                : 'page_${SpecStorageSlug.slugify(screen.id, fallback: 'scr_${i + 1}', maxLength: 48)}');
      final pageId = _uniqueValue(rawPageId, usedPageIds);
      final slug = _uniqueBridgeSlug(
        screen.code.trim().isNotEmpty
            ? '${screen.code}_${screen.name}'
            : (screen.name.trim().isNotEmpty ? screen.name : pageId),
        usedSlugsLower,
        fallback: 'page_${i + 1}',
      );
      final pageType =
          mappedPage?.pageType ?? route?.pageType ?? EditorPageType.standard;
      final rawShellId =
          mappedPage?.shellId ??
          (route != null && !route.pageType.isModal && route.shellId.isNotEmpty
              ? route.shellId
              : null);
      final shellId = (rawShellId != null && rawShellId.trim().isNotEmpty)
          ? rawShellId.trim()
          : null;

      // Repositories liés (principal + secondaires référencés par les slots)
      final linkedRepos = <SpecBridgePageRepositoryLink>[];
      final linkedRepoAliases = <String>{};
      final slotsByRepoAlias = <String, List<String>>{};
      final bridgeSlots = <SpecBridgePageSlot>[];

      var slotIdx = 0;
      for (final zone in screen.zones) {
        if (!zone.enabled) continue;
        for (final slot in zone.slots) {
          slotIdx++;
          final rawObjId = slot.businessObjectId.trim().isNotEmpty
              ? slot.businessObjectId.trim()
              : screen.primaryObjectId.trim();
          final repo = objectIdToRepo[rawObjId];
          final obj = rawObjId.isNotEmpty
              ? project.findBusinessObject(rawObjId)
              : null;
          final slotId = slot.id.trim().isNotEmpty
              ? slot.id.trim()
              : 'slot_${zone.zone.name}_$slotIdx';
          final slotTitle = slot.title.trim().isNotEmpty
              ? slot.title.trim()
              : slot.kind.label;
          if (repo != null) {
            slotsByRepoAlias
                .putIfAbsent(repo.alias, () => <String>[])
                .add(slotId);
          }
          final notesParts = <String>[
            if (slot.attributeNames.isNotEmpty)
              'Champs : ${slot.attributeNames.join(', ')}',
            if (slot.summary.trim().isNotEmpty) slot.summary.trim(),
          ];
          bridgeSlots.add(
            SpecBridgePageSlot(
              id: slotId,
              zone: zone.zone.name,
              title: slotTitle,
              componentName: slot.kind.label,
              boundContractName: obj?.technicalName.trim() ?? '',
              linkedRepoAlias: repo?.alias ?? '',
              notes: notesParts.join(' — '),
            ),
          );
        }
      }

      void addRepoLink(
        SpecBridgeRepositorySpec repo,
        SpecBridgeRepositoryRole role,
      ) {
        if (!linkedRepoAliases.add(repo.alias)) return;
        linkedRepos.add(
          SpecBridgePageRepositoryLink(
            alias: repo.alias,
            collectionKey: repo.collectionKey,
            role: role,
            contractName: repo.technicalName,
            boundSlotIds: slotsByRepoAlias[repo.alias] ?? const <String>[],
          ),
        );
      }

      final primaryRepo = objectIdToRepo[screen.primaryObjectId.trim()];
      if (primaryRepo != null) {
        addRepoLink(primaryRepo, SpecBridgeRepositoryRole.primary);
      }
      for (final alias in slotsByRepoAlias.keys) {
        final repo = repositories[alias];
        if (repo != null) {
          addRepoLink(
            repo,
            linkedRepos.isEmpty
                ? SpecBridgeRepositoryRole.primary
                : SpecBridgeRepositoryRole.secondary,
          );
        }
      }

      // Règles de gestion applicables à l'écran
      final matchedRules = _collectScreenBusinessRules(project, screen);
      final bridgeRules = <SpecBridgePageRule>[
        for (final rule in matchedRules)
          if (rule.code.trim().isNotEmpty || rule.title.trim().isNotEmpty)
            SpecBridgePageRule(
              code: rule.code.trim(),
              title: rule.title.trim(),
              category: rule.category.label,
              condition: rule.condition.trim(),
              effect: rule.effect.trim(),
              errorMessage: rule.errorMessage.trim(),
            ),
      ];

      final pageName = screen.name.trim().isNotEmpty
          ? screen.name.trim()
          : (route?.title.trim().isNotEmpty == true
                ? route!.title.trim()
                : pageId);
      final technicalName = SpecStorageSlug.slugify(
        pageName,
        fallback: pageId,
        maxLength: 60,
      );

      final specMarkdown = _buildPageSpecMarkdown(
        project: project,
        screen: screen,
        route: route,
        routePath: routePath,
        pageName: pageName,
        shellId: shellId,
        linkedRepos: linkedRepos,
        rules: matchedRules,
      );

      pages.add(
        SpecBridgePageSpec(
          pageId: pageId,
          slug: slug,
          name: pageName,
          technicalName: technicalName,
          routePath: routePath,
          code: screen.code.trim(),
          screenId: screen.id.trim(),
          pageType: pageType,
          shellId: shellId,
          pattern: screen.pattern.name,
          linkedRepositories: linkedRepos,
          slots: bridgeSlots,
          businessRules: bridgeRules,
          loadingState: screen.states.loadingPattern.trim(),
          emptyState: screen.states.emptyStateTitle.trim(),
          errorState: screen.states.errorHandling.trim(),
          notesForDesigner: screen.purpose.trim(),
          specMarkdown: specMarkdown,
        ),
      );
    }

    final domainId = project.id.trim().isNotEmpty
        ? project.id.trim()
        : 'spec_forge_project';
    final domainCode = SpecStorageSlug.slugify(
      project.id.trim().isNotEmpty ? project.id : project.name,
      fallback: 'project',
      maxLength: 32,
    );
    final domainName = project.name.trim().isNotEmpty
        ? project.name.trim()
        : 'Projet UX';
    final trimmedDesign = designMarkdown?.trim() ?? '';

    final manifest = SpecBridgeManifest(
      domainId: domainId,
      domainCode: domainCode,
      domainName: domainName,
      generatedAt: generatedAt,
      shells: shellEntries,
      repositories: <SpecBridgeRepositoryRef>[
        for (final repo in repositories.values) repo.toRef(),
      ],
      pages: <SpecBridgePageRef>[for (final page in pages) page.toRef()],
      designMarkdownPath: trimmedDesign.isNotEmpty ? 'design/DESIGN.md' : null,
    );

    final result = SpecBridgeBundle(
      manifest: manifest,
      repositories: repositories,
      pages: pages,
      designMarkdown: trimmedDesign.isNotEmpty ? trimmedDesign : null,
    );
    result.validate();
    return result;
  }

  static List<String> _flattenBusinessObjectFields(
    List<BusinessAttribute> attributes, {
    String prefix = '',
  }) {
    final paths = <String>[];
    for (final attr in attributes) {
      final name = attr.name.trim();
      if (name.isEmpty) continue;
      final full = prefix.isEmpty ? name : '$prefix.$name';
      paths.add(full);
      if (attr.children.isNotEmpty) {
        paths.addAll(
          _flattenBusinessObjectFields(attr.children, prefix: full),
        );
      }
    }
    return paths;
  }

  static String _uniqueValue(String candidate, Set<String> used) {
    if (used.add(candidate)) return candidate;
    var suffix = 2;
    while (!used.add('${candidate}_$suffix')) {
      suffix++;
    }
    return '${candidate}_$suffix';
  }

  static String _uniqueBridgeSlug(
    String raw,
    Set<String> usedLower, {
    required String fallback,
  }) {
    final base = SpecStorageSlug.slugify(
      raw,
      fallback: fallback,
      maxLength: 70,
    ).toLowerCase();
    final safeBase = isValidSpecBridgeSlug(base) ? base : fallback;
    if (usedLower.add(safeBase)) return safeBase;
    var suffix = 2;
    while (true) {
      final candidate = '${safeBase}_$suffix';
      if (isValidSpecBridgeSlug(candidate) && usedLower.add(candidate)) {
        return candidate;
      }
      suffix++;
    }
  }

  static List<BusinessRuleSpec> _collectScreenBusinessRules(
    SpecForgeProject project,
    UxScreenSpec screen,
  ) {
    final referencedTokens = <String>{
      for (final action in screen.actions)
        for (final token in action.businessRuleIds) token.trim().toLowerCase(),
      for (final token in screen.states.readOnlyRuleIds)
        token.trim().toLowerCase(),
    }..remove('');
    final linkedObjectIds = <String>{
      if (screen.primaryObjectId.trim().isNotEmpty)
        screen.primaryObjectId.trim(),
      for (final z in screen.zones)
        if (z.enabled)
          for (final slot in z.slots)
            if (slot.businessObjectId.trim().isNotEmpty)
              slot.businessObjectId.trim(),
    };

    final matched = <BusinessRuleSpec>[];
    final seenIds = <String>{};
    for (final rule in project.businessRules) {
      if (!rule.active) continue;
      final byRef =
          referencedTokens.contains(rule.id.trim().toLowerCase()) ||
          referencedTokens.contains(rule.code.trim().toLowerCase());
      final byObj = rule.targetObjectIds.any(linkedObjectIds.contains);
      if ((byRef || byObj) && seenIds.add(rule.id)) {
        matched.add(rule);
      }
    }
    return matched;
  }

  static String _buildPageSpecMarkdown({
    required SpecForgeProject project,
    required UxScreenSpec screen,
    required UxRouteNode? route,
    required String routePath,
    required String pageName,
    required String? shellId,
    required List<SpecBridgePageRepositoryLink> linkedRepos,
    required List<BusinessRuleSpec> rules,
  }) {
    final codePrefix = screen.code.trim().isNotEmpty
        ? '${screen.code.trim()} — '
        : '';
    final buf = StringBuffer()
      ..writeln('# $codePrefix$pageName')
      ..writeln();

    if (screen.purpose.trim().isNotEmpty) {
      buf.writeln('**Objectif UX** : ${screen.purpose.trim()}');
    }
    buf.writeln(
      '**Route** : `$routePath` · **Pattern** : `${screen.pattern.name}` (${screen.pattern.label})'
      '${shellId != null ? ' · **Shell** : `$shellId`' : ''}',
    );
    if (route != null && route.allowedPersonaIds.isNotEmpty) {
      final personaLabels = <String>[
        for (final pid in route.allowedPersonaIds)
          project.vision.personas
                  .where((p) => p.id == pid)
                  .firstOrNull
                  ?.name ??
              pid,
      ];
      buf.writeln('**Personas autorisés** : ${personaLabels.join(', ')}');
    }

    final enabledZones = screen.zones.where((z) => z.enabled).toList();
    if (enabledZones.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Zones & composants (`SuperLayout`)');
      for (final z in enabledZones) {
        final sizePart = z.sizePx != null
            ? ', taille `${z.sizePx!.toStringAsFixed(0)}px`'
            : '';
        final scrollPart = z.scrollable ? ', `scrollable: true`' : '';
        buf.writeln('- **Zone `${z.zone.name}`** (`axis: "${z.axis}"`$sizePart$scrollPart)');
        for (final slot in z.slots) {
          final objId = slot.businessObjectId.trim().isNotEmpty
              ? slot.businessObjectId.trim()
              : screen.primaryObjectId.trim();
          final obj = objId.isNotEmpty
              ? project.findBusinessObject(objId)
              : null;
          final repoPart = obj != null
              ? () {
                  final alias = SpecSuperDesignerExporter.repoAliasFor(obj);
                  final col = SpecSuperDesignerExporter.collectionKeyFor(alias);
                  return ' · repo `$alias.$col`';
                }()
              : '';
          final attrsPart = slot.attributeNames.isNotEmpty
              ? ' · champs: ${slot.attributeNames.map((a) => '`$a`').join(', ')}'
              : '';
          final summaryPart = slot.summary.trim().isNotEmpty
              ? ' — ${slot.summary.trim()}'
              : '';
          buf.writeln(
            '  - **${slot.title}** (${slot.kind.label}$repoPart)$attrsPart$summaryPart',
          );
        }
      }
    }

    if (screen.actions.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Actions & boutons (`SuperAction`)');
      for (final action in screen.actions) {
        final targetRoute = action.targetRouteId.trim().isNotEmpty
            ? project.uxSpec.navigation.findRoute(action.targetRouteId)
            : null;
        final navPart = targetRoute != null
            ? ' → navigue vers `${targetRoute.path}`'
            : '';
        final rgPart = action.businessRuleIds.isNotEmpty
            ? ' · règles: ${action.businessRuleIds.join(', ')}'
            : '';
        final confirmPart = action.confirmationMessage.trim().isNotEmpty
            ? ' · confirmation: « ${action.confirmationMessage.trim()} »'
            : '';
        final descPart = action.description.trim().isNotEmpty
            ? ' — ${action.description.trim()}'
            : '';
        final esResolved = action.eventStormStepRef.trim().isNotEmpty
            ? project.eventStorming.resolveStepRef(action.eventStormStepRef)
            : null;
        final esPart = esResolved != null
            ? () {
                final step = esResolved.step;
                final emitted = step.emittedEvents
                    .map((e) => '${e.id}:${e.name}')
                    .join(', ');
                return ' · CMD Event Storming « ${step.command.name} »${emitted.isNotEmpty ? ' ⇒ $emitted' : ''}';
              }()
            : '';
        buf.writeln(
          '- **[${action.hierarchy.label}] « ${action.label} »**$descPart$navPart$rgPart$confirmPart$esPart',
        );
      }
    }

    if (screen.states.hasContent) {
      buf
        ..writeln()
        ..writeln('## États UX');
      if (screen.states.emptyStateTitle.trim().isNotEmpty) {
        final cta = screen.states.emptyStateCta.trim().isNotEmpty
            ? ' (CTA : « ${screen.states.emptyStateCta.trim()} »)'
            : '';
        buf.writeln('- **État vide** : ${screen.states.emptyStateTitle.trim()}$cta');
      }
      if (screen.states.loadingPattern.trim().isNotEmpty) {
        buf.writeln('- **Chargement** : ${screen.states.loadingPattern.trim()}');
      }
      if (screen.states.errorHandling.trim().isNotEmpty) {
        buf.writeln('- **Erreurs** : ${screen.states.errorHandling.trim()}');
      }
      if (screen.states.readOnlyRuleIds.isNotEmpty) {
        buf.writeln(
          '- **Lecture seule selon** : ${screen.states.readOnlyRuleIds.join(', ')}',
        );
      }
    }

    if (rules.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Règles de gestion applicables');
      for (final rule in rules) {
        final details = <String>[
          if (rule.trigger.trim().isNotEmpty) 'Quand ${rule.trigger.trim()}',
          if (rule.condition.trim().isNotEmpty) 'Si ${rule.condition.trim()}',
          if (rule.effect.trim().isNotEmpty) 'Alors ${rule.effect.trim()}',
          if (rule.errorMessage.trim().isNotEmpty)
            'Erreur : « ${rule.errorMessage.trim()} »',
        ];
        final suffix = details.isNotEmpty ? ' — ${details.join(' · ')}' : '';
        buf.writeln(
          '- **${rule.code}** (${rule.category.label}) — ${rule.title}$suffix',
        );
      }
    }

    final relatedJourneys = project.uxSpec.journeys.where((j) {
      final targetRouteId = route?.id ?? screen.routeId;
      if (targetRouteId.trim().isEmpty) return false;
      return j.steps.any((step) => step.targetRouteId == targetRouteId);
    }).toList();
    if (relatedJourneys.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Parcours utilisateurs liés');
      for (final journey in relatedJourneys) {
        final goalPart = journey.goal.trim().isNotEmpty
            ? ' : ${journey.goal.trim()}'
            : '';
        buf.writeln('- **${journey.name}**$goalPart');
      }
    }

    if (project.lexicon.terms.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Terminologie canonique du projet');
      for (final term in project.lexicon.terms.take(20)) {
        final def = term.definition.trim().isNotEmpty
            ? ' : ${term.definition.trim()}'
            : '';
        buf.writeln('- **${term.term}**$def');
      }
    }

    if (linkedRepos.isEmpty && project.vision.ideaSummary.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Contexte produit')
        ..writeln(project.vision.ideaSummary.trim());
    }

    return '${buf.toString().trimRight()}\n';
  }

  static Future<void> _resetSandboxDirectoryContents(Directory dir) async {
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      await entity.delete(recursive: true);
    }
  }
}
