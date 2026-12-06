/// Service de provisionnement et de gestion des bacs à sable persistants
/// d'aperçu `SuperDesigner` depuis l'étape **Wizard UX › Écrans**
/// ([UxSuperDesignerPreviewService]).
///
/// Propose deux périmètres complémentaires ([UxSuperDesignerPreviewScope]) :
/// - [UxSuperDesignerPreviewScope.fullApp] : l'application UX complète du projet/feature,
///   ouverte directement sur la route de l'écran UX sélectionné ;
/// - [UxSuperDesignerPreviewScope.isolatedScreen] : un bac à sable dédié au seul
///   écran UX sélectionné et à ses objets métiers liés.
///
/// Les dossiers sont persistés sous `<workspaceRoot>/exports/ux_preview/<project>/<feature>/`
/// afin de conserver les retouches faites dans `SuperDesigner` entre deux ouvertures,
/// tout en offrant une action explicite de régénération depuis la spec UX.
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show immutable;
import 'package:super_designer/super_designer.dart';

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_document_spec.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import 'exporters/spec_super_designer_exporter.dart';
import 'spec_storage_slug.dart';
import 'ux_project_aggregator.dart';

/// Périmètre chargé dans la preview `SuperDesigner` d'un écran UX.
enum UxSuperDesignerPreviewScope {
  /// Application UX complète (toutes les pages + tous les repos), ciblée sur la route de l'écran.
  fullApp('Écran + Navigation UX'),

  /// Écran isolé uniquement (l'écran sélectionné + ses objets métiers liés).
  isolatedScreen('Écran isolé');

  /// Construit un mode de périmètre d'aperçu.
  const UxSuperDesignerPreviewScope(this.label);

  /// Libellé court affiché dans l'interface.
  final String label;
}

/// Session prête à être montée dans [SuperDesignerApp] pour prévisualiser un écran UX.
@immutable
class UxSuperDesignerPreviewSession {
  /// Crée un descripteur de session de preview.
  const UxSuperDesignerPreviewSession({
    required this.scope,
    required this.applicationDirectory,
    required this.initialLocation,
    required this.wasExistingSandbox,
    required this.applicationStore,
  });

  /// Périmètre actif de cette session.
  final UxSuperDesignerPreviewScope scope;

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
/// régénération des dossiers d'aperçu `SuperDesigner` pour le Wizard UX.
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

  /// Résout le dossier sandboxé persistant pour [project], [screen] et [scope]
  /// sous `<workspaceRoot>/exports/ux_preview/<projectSlug>/<featureOrWholeSlug>/`.
  static Directory resolveSandboxDirectory({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required UxScreenSpec screen,
    required UxSuperDesignerPreviewScope scope,
    bool wholeProject = true,
  }) {
    final sep = Platform.pathSeparator;
    final projectSeg = SpecStorageSlug.slugify(
      project.id,
      fallback: 'project',
      maxLength: 48,
    );
    final featureSeg = wholeProject
        ? '_whole_project'
        : SpecStorageSlug.slugify(
            project.activeFeatureId,
            fallback: 'default',
            maxLength: 48,
          );
    final basePath =
        '${SandboxedApplicationStore.normalizePath(workspaceRoot.path)}'
        '${sep}exports${sep}ux_preview$sep$projectSeg$sep$featureSeg';
    if (scope == UxSuperDesignerPreviewScope.fullApp) {
      return Directory('$basePath${sep}full_app');
    }
    final screenSeg = SpecStorageSlug.slugify(
      '${screen.code}_${screen.id}',
      fallback: 'screen',
      maxLength: 56,
    );
    return Directory('$basePath${sep}isolated$sep$screenSeg');
  }

  /// Indique si le dossier sandboxé de [scope] existe déjà sur disque avec une apparence persistée.
  static Future<bool> hasExistingSandbox({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required UxScreenSpec screen,
    required UxSuperDesignerPreviewScope scope,
    bool wholeProject = true,
  }) async {
    final dir = resolveSandboxDirectory(
      workspaceRoot: workspaceRoot,
      project: project,
      screen: screen,
      scope: scope,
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
    required UxSuperDesignerPreviewScope scope,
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
      screen: targetScreen,
      scope: scope,
      wholeProject: wholeProject,
    );

    final scopedProject = scope == UxSuperDesignerPreviewScope.fullApp
        ? effectiveBaseProject
        : projectSingleScreenScope(effectiveBaseProject, targetScreen);

    final appearanceFile = SandboxedApplicationStore.appearanceFileFor(
      targetDir,
    );
    final alreadyExists = await appearanceFile.exists();

    if (regenerate && await targetDir.exists()) {
      await _resetSandboxDirectoryContents(targetDir);
    }

    final appName = scope == UxSuperDesignerPreviewScope.fullApp
        ? '${project.name} — Aperçu UX'
        : '${targetScreen.code} — ${targetScreen.name}';

    final inspection = await appStore.inspectDirectory(targetDir);
    if (!inspection.exists) {
      await appStore.createApplication(targetDir, name: appName);
    } else {
      await appStore.openApplication(targetDir, initializeNonEmpty: true);
    }

    // 1. Synchronise / provisionne les repositories fichier (<alias>.json + <alias>.id + schemas/)
    final bundle = SpecSuperDesignerExporter.toBundle(
      scopedProject,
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
      if (scopedProject.uxSpec.hasContent) {
        try {
          final designMd =
              bundle.designMarkdown ??
              SpecSuperDesignerExporter.toDesignMarkdown(scopedProject);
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
            scopedProject,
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
          scope: scope,
          pageByScreenId: builtBlueprint.pageByScreenId,
          activeCatalog: rewrittenFreshAppearance.pageCatalog,
        );
      } else {
        // Sandbox déjà existant : préserve toutes les retouches utilisateur sur toutes les FEATs !
        // En mode fullApp, toute nouvelle page UX ajoutée (sur la FEAT active ou une autre FEAT)
        // et absente du catalogue persisté est injectée sans écraser les pages existantes.
        var persistedAppearance = await appearanceStore.load();
        if (scope == UxSuperDesignerPreviewScope.fullApp) {
          var catalogChanged = false;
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
        }

        initialLocation = _resolveLocationForScreen(
          screen: targetScreen,
          scope: scope,
          pageByScreenId: builtBlueprint.pageByScreenId,
          activeCatalog: persistedAppearance.pageCatalog,
        );
      }

      return UxSuperDesignerPreviewSession(
        scope: scope,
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

  /// Prépare (ou régénère si [regenerate] vaut `true`) le sandbox d'aperçu pour un
  /// document A4 [document] et retourne la [UxSuperDesignerPreviewSession] prête à monter.
  static Future<UxSuperDesignerPreviewSession> prepareDocumentSession({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required UxDocumentSpec document,
    required UxSuperDesignerPreviewScope scope,
    bool wholeProject = true,
    bool regenerate = false,
    BusinessObjectModelPreferences? modelPreferencesOverride,
    SandboxedApplicationStore? applicationStore,
  }) async {
    final equivalentScreen = document.toEquivalentScreenSpec();
    if (scope == UxSuperDesignerPreviewScope.fullApp) {
      return prepareSession(
        workspaceRoot: workspaceRoot,
        project: project,
        screen: equivalentScreen,
        scope: UxSuperDesignerPreviewScope.fullApp,
        wholeProject: wholeProject,
        regenerate: regenerate,
        modelPreferencesOverride: modelPreferencesOverride,
        applicationStore: applicationStore,
      );
    }

    final appStore = applicationStore ?? createIsolatedApplicationStore();
    final projection = wholeProject
        ? UxProjectAggregator.buildWholeProjectProjectionWithOwnership(project)
        : null;
    final effectiveBaseProject = projection?.projectedProject ?? project;
    final targetDocument = _resolveProjectedDocument(
      document: document,
      activeFeatureId: project.activeFeatureId,
      projection: projection,
    );
    final targetDir = resolveDocumentSandboxDirectory(
      workspaceRoot: workspaceRoot,
      project: effectiveBaseProject,
      document: targetDocument,
      scope: UxSuperDesignerPreviewScope.isolatedScreen,
      wholeProject: wholeProject,
    );
    final scopedProject = projectSingleDocumentScope(
      effectiveBaseProject,
      targetDocument,
    );
    final appearanceFile = SandboxedApplicationStore.appearanceFileFor(
      targetDir,
    );
    final alreadyExists = await appearanceFile.exists();

    if (regenerate && await targetDir.exists()) {
      await _resetSandboxDirectoryContents(targetDir);
    }

    final appName = '${document.code} — ${document.name}';
    final inspection = await appStore.inspectDirectory(targetDir);
    if (!inspection.exists) {
      await appStore.createApplication(targetDir, name: appName);
    } else {
      await appStore.openApplication(targetDir, initializeNonEmpty: true);
    }

    final bundle = SpecSuperDesignerExporter.toBundle(
      scopedProject,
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

      final builtBlueprint =
          SpecSuperDesignerExporter.buildInitialAppearanceWithScreenMap(
            scopedProject,
          );
      final rewrittenFreshAppearance = _rewriteAppearanceAliases(
        builtBlueprint.appearance,
        aliasToRepoId,
        codec: appearanceStore.codec,
      );

      final EditorPageCatalog activeCatalog;
      if (!alreadyExists || regenerate) {
        await appearanceStore.save(rewrittenFreshAppearance);
        activeCatalog = rewrittenFreshAppearance.pageCatalog;
      } else {
        final persisted = await appearanceStore.load();
        activeCatalog = persisted.pageCatalog;
      }

      final initialLocation = _resolveLocationForScreen(
        screen: targetDocument.toEquivalentScreenSpec(),
        scope: UxSuperDesignerPreviewScope.isolatedScreen,
        pageByScreenId: builtBlueprint.pageByScreenId,
        activeCatalog: activeCatalog,
      );

      return UxSuperDesignerPreviewSession(
        scope: UxSuperDesignerPreviewScope.isolatedScreen,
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

  /// Résout le dossier sandboxé persistant pour un [UxDocumentSpec].
  static Directory resolveDocumentSandboxDirectory({
    required Directory workspaceRoot,
    required SpecForgeProject project,
    required UxDocumentSpec document,
    required UxSuperDesignerPreviewScope scope,
    bool wholeProject = true,
  }) {
    if (scope == UxSuperDesignerPreviewScope.fullApp) {
      return resolveSandboxDirectory(
        workspaceRoot: workspaceRoot,
        project: project,
        screen: document.toEquivalentScreenSpec(),
        scope: UxSuperDesignerPreviewScope.fullApp,
        wholeProject: wholeProject,
      );
    }
    final sep = Platform.pathSeparator;
    final projectSeg = SpecStorageSlug.slugify(
      project.id,
      fallback: 'project',
      maxLength: 48,
    );
    final featureSeg = wholeProject
        ? '_whole_project'
        : SpecStorageSlug.slugify(
            project.activeFeatureId,
            fallback: 'default',
            maxLength: 48,
          );
    final docSeg = SpecStorageSlug.slugify(
      'doc_${document.code}_${document.id}',
      fallback: 'document',
      maxLength: 56,
    );
    return Directory(
      '${SandboxedApplicationStore.normalizePath(workspaceRoot.path)}'
      '${sep}exports${sep}ux_preview$sep$projectSeg$sep$featureSeg${sep}isolated$sep$docSeg',
    );
  }

  /// Projette [project] sur l'unique document A4 [document] et ses objets métiers liés.
  static SpecForgeProject projectSingleDocumentScope(
    SpecForgeProject project,
    UxDocumentSpec document,
  ) {
    final nav = project.uxSpec.navigation;
    final matchedRoute = document.routeId.trim().isNotEmpty
        ? nav.findRoute(document.routeId)
        : null;
    final isolatedRouteId =
        matchedRoute?.id ?? 'route_doc_isolated_${document.id}';
    final isolatedPath =
        (matchedRoute != null &&
            matchedRoute.path.trim().isNotEmpty &&
            matchedRoute.path.trim() != '/')
        ? matchedRoute.path
        : '/documents/${SpecStorageSlug.slugify(document.name, fallback: 'apercu-a4', separator: '-')}';

    final isolatedRoute = UxRouteNode(
      id: isolatedRouteId,
      path: isolatedPath,
      title: document.name,
      pageType: EditorPageType.a4Document,
      showInPrimaryNav: false,
      allowedPersonaIds: document.personaIds,
    );

    final isolatedDoc = document.copyWith(routeId: isolatedRouteId);
    final relevantObjects = _collectRelevantObjectsForScreen(
      project,
      document.toEquivalentScreenSpec(),
    );

    return project.copyWith(
      businessObjects: relevantObjects,
      uxSpec: project.uxSpec.copyWith(
        journeys: const [],
        screens: const [],
        documents: <UxDocumentSpec>[isolatedDoc],
        navigation: nav.copyWith(
          homeRouteId: isolatedRouteId,
          routes: <UxRouteNode>[isolatedRoute],
        ),
      ),
    );
  }

  /// Projette [project] sur l'unique écran [screen] et ses objets métiers liés
  /// (pour le mode [UxSuperDesignerPreviewScope.isolatedScreen]).
  static SpecForgeProject projectSingleScreenScope(
    SpecForgeProject project,
    UxScreenSpec screen,
  ) {
    final nav = project.uxSpec.navigation;
    final matchedRoute = screen.routeId.trim().isNotEmpty
        ? nav.findRoute(screen.routeId)
        : null;
    final effectivePageType =
        screen.pattern == UxScreenPattern.documentA4
            ? EditorPageType.a4Document
            : (matchedRoute?.pageType ?? EditorPageType.standard);

    final isolatedRouteId = matchedRoute?.id ?? 'route_isolated_${screen.id}';
    final isolatedPath = effectivePageType == EditorPageType.standard
        ? '/'
        : (matchedRoute != null &&
                  matchedRoute.path.trim().isNotEmpty &&
                  matchedRoute.path.trim() != '/'
              ? matchedRoute.path
              : '/apercu-ecran');

    final isolatedRoute = UxRouteNode(
      id: isolatedRouteId,
      path: isolatedPath,
      title: screen.name,
      pageType: effectivePageType,
      showInPrimaryNav: false,
      allowedPersonaIds: screen.personaIds,
    );

    final isolatedScreen = screen.copyWith(routeId: isolatedRouteId);

    // Collecte les objets métiers directement utilisés par l'écran (+ leurs cibles de relations).
    final relevantObjects = _collectRelevantObjectsForScreen(project, screen);

    final isolatedUx = project.uxSpec.copyWith(
      journeys: const [],
      screens: <UxScreenSpec>[isolatedScreen],
      navigation: nav.copyWith(
        homeRouteId: effectivePageType.isModal ? '' : isolatedRouteId,
        routes: <UxRouteNode>[isolatedRoute],
      ),
    );

    return project.copyWith(
      businessObjects: relevantObjects,
      uxSpec: isolatedUx,
    );
  }

  static List<BusinessObjectSpec> _collectRelevantObjectsForScreen(
    SpecForgeProject project,
    UxScreenSpec screen,
  ) {
    if (project.businessObjects.isEmpty) return const <BusinessObjectSpec>[];
    final neededIds = <String>{};
    void addObjectAndTargets(BusinessObjectSpec? obj) {
      if (obj == null || !neededIds.add(obj.id)) return;
      for (final rel in obj.relations) {
        addObjectAndTargets(project.findBusinessObject(rel.targetObjectId));
      }
      for (final attr in obj.attributes) {
        if (attr.referenceObjectId.trim().isNotEmpty) {
          addObjectAndTargets(
            project.findBusinessObject(attr.referenceObjectId),
          );
        }
      }
    }

    if (screen.primaryObjectId.trim().isNotEmpty) {
      addObjectAndTargets(project.findBusinessObject(screen.primaryObjectId));
    }
    for (final zone in screen.zones) {
      for (final slot in zone.slots) {
        if (slot.businessObjectId.trim().isNotEmpty) {
          addObjectAndTargets(project.findBusinessObject(slot.businessObjectId));
        }
      }
    }

    if (neededIds.isEmpty) {
      // Repli sur le premier agrégat ou objet du projet si l'écran n'a pas encore de liaison explicite.
      return project.businessObjects;
    }

    return <BusinessObjectSpec>[
      for (final obj in project.businessObjects)
        if (neededIds.contains(obj.id)) obj,
    ];
  }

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

  static UxDocumentSpec _resolveProjectedDocument({
    required UxDocumentSpec document,
    required String activeFeatureId,
    required UxWholeProjectProjectionResult? projection,
  }) {
    if (projection == null) return document;
    final docs = projection.projectedProject.uxSpec.documents;
    final ownerById = projection.ownershipMap.ownerOfDocument(document.id);
    if (ownerById != null && ownerById.featureId == activeFeatureId) {
      return docs.where((d) => d.id == document.id).firstOrNull ?? document;
    }
    for (final entry in projection.ownershipMap.documents.entries) {
      if (entry.value.featureId == activeFeatureId &&
          entry.value.originalItemId == document.id) {
        return docs.where((d) => d.id == entry.key).firstOrNull ?? document;
      }
    }
    return docs.where((d) => d.id == document.id).firstOrNull ?? document;
  }

  static String _resolveLocationForScreen({
    required UxScreenSpec screen,
    required UxSuperDesignerPreviewScope scope,
    required Map<String, EditorPageConfig> pageByScreenId,
    required EditorPageCatalog activeCatalog,
  }) {
    if (scope == UxSuperDesignerPreviewScope.isolatedScreen) {
      final onlyPage = activeCatalog.pages.firstOrNull;
      if (onlyPage == null) return '/';
      return _materializeLocation(onlyPage);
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

  static Future<void> _resetSandboxDirectoryContents(Directory dir) async {
    if (!await dir.exists()) return;
    await for (final entity in dir.list(followLinks: false)) {
      await entity.delete(recursive: true);
    }
  }
}
