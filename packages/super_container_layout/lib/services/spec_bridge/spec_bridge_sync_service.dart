/// Service d'application d'un [SpecBridgeSyncPlan] sur le store de repositories,
/// l'[Appearance] et le routeur [EditorPageRouter] de `super_designer`
/// ([SpecBridgeSyncService]).
library;

import 'package:flutter/foundation.dart' show ValueNotifier, immutable;

import '../../models/editor_page_config.dart';
import '../../models/native_component_config.dart';
import '../../models/scaffold_page_config.dart';
import '../../models/spec_bridge/spec_bridge_models.dart';
import '../../theme/appearance.dart';
import '../../widgets/editing/ai/vibe_repository_applier.dart'
    show rewriteVibePatchRepositoryAliases;
import '../appearance/appearance_codec.dart';
import '../pages/editor_page_graph.dart';
import '../pages/editor_page_router.dart';
import '../repositories/json_repository_store.dart';
import 'spec_bridge_diff_analyzer.dart';

/// Résumé d'exécution produit par [SpecBridgeSyncService.apply].
@immutable
class SpecBridgeSyncResult {
  /// Crée un résultat de synchronisation.
  SpecBridgeSyncResult({
    required this.createdRepositories,
    required this.updatedSchemas,
    required this.resetRepositories,
    required this.createdShells,
    required this.createdPages,
    required this.regeneratedPages,
    required this.preservedPages,
    required Map<String, String> aliasToRepositoryId,
    List<String> warnings = const <String>[],
  }) : aliasToRepositoryId = Map<String, String>.unmodifiable(
         aliasToRepositoryId,
       ),
       warnings = List<String>.unmodifiable(warnings);

  /// Nombre de repositories nouvellement créés.
  final int createdRepositories;

  /// Nombre de schémas JSON mis à jour sans toucher aux données.
  final int updatedSchemas;

  /// Nombre de repositories réinitialisés (données seed + schéma).
  final int resetRepositories;

  /// Nombre de shells créés dans `pageCatalog.shells`.
  final int createdShells;

  /// Nombre de nouvelles pages ajoutées au catalogue (ou page racine initialisée).
  final int createdPages;

  /// Nombre de pages existantes dont le squelette visuel a été régénéré.
  final int regeneratedPages;

  /// Nombre de pages existantes dont le layout UI a été préservé.
  final int preservedPages;

  /// Correspondance `<repoAlias> -> <repositoryId 32 hex>` dans le store actif.
  final Map<String, String> aliasToRepositoryId;

  /// Avertissements non bloquants rencontrés durant la synchronisation.
  final List<String> warnings;

  /// Résumé lisible en français pour notification utilisateur.
  String toSummaryMessage() {
    final parts = <String>[
      if (createdRepositories > 0) '$createdRepositories repo(s) créé(s)',
      if (updatedSchemas > 0) '$updatedSchemas schéma(s) mis à jour',
      if (resetRepositories > 0) '$resetRepositories repo(s) réinitialisé(s)',
      if (createdShells > 0) '$createdShells shell(s) ajouté(s)',
      if (createdPages > 0) '$createdPages page(s) créée(s)',
      if (regeneratedPages > 0) '$regeneratedPages squelette(s) régénéré(s)',
      if (preservedPages > 0) '$preservedPages layout(s) préservé(s)',
    ];
    if (parts.isEmpty) {
      return 'Specs chargées (aucune modification nécessaire sur les repos ou pages).';
    }
    return 'Synchronisation appliquée : ${parts.join(' · ')}.';
  }
}

/// Applique un [SpecBridgeSyncPlan] validé sur l'application `super_designer` active.
abstract final class SpecBridgeSyncService {
  /// Exécute [plan] sur [repositoryStore], [appearanceController] et [pageRouting].
  static Future<SpecBridgeSyncResult> apply({
    required SpecBridgeSyncPlan plan,
    required JsonRepositoryStore repositoryStore,
    required ValueNotifier<Appearance> appearanceController,
    EditorPageRouter? pageRouting,
    AppearanceCodec codec = const AppearanceCodec(),
  }) async {
    var createdRepos = 0;
    var updatedSchemas = 0;
    var resetRepos = 0;
    var createdShells = 0;
    var createdPages = 0;
    var regeneratedPages = 0;
    var preservedPages = 0;
    final warnings = <String>[];
    final aliasToRepositoryId = <String, String>{};

    // 1. Synchronisation des repositories & JSON Schemas
    for (final entry in plan.repositories) {
      final spec = entry.spec;
      if (entry.existingRepositoryId != null) {
        aliasToRepositoryId[spec.alias] = entry.existingRepositoryId!;
      }

      switch (entry.action) {
        case SpecBridgeRepoAction.skip:
          break;
        case SpecBridgeRepoAction.create:
          final desiredId =
              SpecBridgeDiffAnalyzer.deterministicRepositoryIdForAlias(
                spec.alias,
              );
          final createdId = await repositoryStore.createWithId(
            spec.alias,
            id: desiredId,
            initialDocument: spec.seedData,
            jsonSchema: spec.jsonSchema,
          );
          aliasToRepositoryId[spec.alias] = createdId;
          createdRepos++;
          break;
        case SpecBridgeRepoAction.updateSchemaOnly:
          final repoId = entry.existingRepositoryId;
          if (repoId == null) break;
          await repositoryStore.saveJsonSchema(
            repoId,
            spec.jsonSchema,
            validateCurrentDocument: true,
          );
          updatedSchemas++;
          break;
        case SpecBridgeRepoAction.resetDataAndSchema:
          final repoId = entry.existingRepositoryId;
          if (repoId == null) break;
          // Dissocie temporairement l'ancien schéma si besoin pour écrire le seed conforme au nouveau schéma.
          await repositoryStore.saveJsonSchema(
            repoId,
            null,
            validateCurrentDocument: false,
          );
          await repositoryStore.replaceDocumentById(repoId, spec.seedData);
          await repositoryStore.saveJsonSchema(
            repoId,
            spec.jsonSchema,
            validateCurrentDocument: true,
          );
          resetRepos++;
          break;
      }
    }

    // Complète la carte d'alias avec d'éventuels repositories préexistants non inclus dans la boucle.
    final freshCatalog = await repositoryStore.catalog();
    for (final item in freshCatalog) {
      aliasToRepositoryId.putIfAbsent(item.name, () => item.id);
    }

    // 2. Synchronisation des shells, du catalogue de pages et des squelettes visuels
    var nextAppearance = appearanceController.value;
    var catalog = nextAppearance.pageCatalog;
    final nextShells = List<EditorShellConfig>.from(catalog.shells);
    var nextRootShellId = catalog.rootShellId;

    for (final shellDiff in plan.shells) {
      if (shellDiff.exists || !shellDiff.createIfMissing) continue;
      final shellEntry = shellDiff.shell;
      final config = EditorShellConfig(
        id: shellEntry.id,
        name: shellEntry.name,
      );
      nextShells.add(config);
      if (shellEntry.isRootShell &&
          (nextRootShellId == null || nextRootShellId.isEmpty)) {
        nextRootShellId = shellEntry.id;
      }
      if (!nextAppearance.components.containsKey(shellEntry.id)) {
        nextAppearance = nextAppearance.withComponent(
          shellEntry.id,
          _buildShellScaffold(shellEntry),
        );
      }
      createdShells++;
    }

    final nextPages = List<EditorPageConfig>.from(catalog.pages);

    for (final pageDiff in plan.pages) {
      final spec = pageDiff.spec;
      if (pageDiff.action == SpecBridgePageAction.skip) {
        if (pageDiff.kind == SpecBridgePageDiffKind.existing) {
          preservedPages++;
        }
        continue;
      }

      if (pageDiff.action == SpecBridgePageAction.updateSpecOnly) {
        if (pageDiff.kind == SpecBridgePageDiffKind.existing) {
          preservedPages++;
        }
        continue;
      }

      // Route racine '/' : ne jamais l'ajouter à EditorPageCatalog.pages
      if (pageDiff.isRootRoute) {
        final slice = spec.initialSlice;
        if (slice != null && !slice.isEmpty) {
          final rewritten = _rewriteSliceAliases(
            slice,
            aliasToRepositoryId,
            codec: codec,
          );
          final overwrite =
              pageDiff.action == SpecBridgePageAction.regenerateLayout;
          nextAppearance = rewritten.mergeInto(
            nextAppearance,
            overwriteExisting: overwrite,
          );
          if (overwrite) {
            regeneratedPages++;
          } else {
            createdPages++;
          }
        }
        continue;
      }

      final targetShellId =
          (spec.shellId != null &&
              nextShells.any((s) => s.id == spec.shellId))
          ? spec.shellId
          : null;

      if (pageDiff.kind == SpecBridgePageDiffKind.added) {
        final effectivePath = _resolveUniqueCatalogPath(
          spec.routePath,
          nextPages,
        );
        final effectivePageId = _resolveUniquePageId(spec.pageId, nextPages);
        if (effectivePath != spec.routePath) {
          warnings.add(
            'La route "${spec.routePath}" existait déjà : page "${spec.name}" créée sur "$effectivePath".',
          );
        }
        nextPages.add(
          EditorPageConfig(
            id: effectivePageId,
            name: spec.name,
            path: effectivePath,
            pageType: spec.pageType,
            shellId: targetShellId,
          ),
        );
        if (pageDiff.action == SpecBridgePageAction.createWithLayout &&
            spec.initialSlice != null &&
            !spec.initialSlice!.isEmpty) {
          final remapped = _remapRootPageIdInSlice(
            spec.initialSlice!,
            fromPageId: spec.pageId,
            toPageId: effectivePageId,
          );
          final rewritten = _rewriteSliceAliases(
            remapped,
            aliasToRepositoryId,
            codec: codec,
          );
          nextAppearance = rewritten.mergeInto(
            nextAppearance,
            overwriteExisting: false,
          );
        }
        createdPages++;
      } else if (pageDiff.action == SpecBridgePageAction.regenerateLayout) {
        final targetId = pageDiff.existingPage?.id ?? spec.pageId;
        if (spec.initialSlice != null && !spec.initialSlice!.isEmpty) {
          final remapped = _remapRootPageIdInSlice(
            spec.initialSlice!,
            fromPageId: spec.pageId,
            toPageId: targetId,
          );
          final rewritten = _rewriteSliceAliases(
            remapped,
            aliasToRepositoryId,
            codec: codec,
          );
          nextAppearance = rewritten.mergeInto(
            nextAppearance,
            overwriteExisting: true,
          );
          regeneratedPages++;
        }
      }
    }

    nextAppearance = nextAppearance.copyWith(
      pageCatalog: catalog.copyWith(
        shells: nextShells,
        pages: nextPages,
        rootShellId: nextRootShellId,
      ),
    );

    // 3. Synchronisation non destructive des machines à états & gardes de navigation SpecBridge
    final bundleStateMachines = plan.bundle.stateMachines;
    if (bundleStateMachines != null && bundleStateMachines.isNotEmpty) {
      var mergedSm = nextAppearance.stateMachines;
      for (final machine in bundleStateMachines.machines.values) {
        if (!mergedSm.machines.containsKey(machine.id)) {
          mergedSm = mergedSm.withMachine(machine);
        }
      }
      final existingGuardIds = mergedSm.routeGuards.map((g) => g.id).toSet();
      for (final guard in bundleStateMachines.routeGuards) {
        if (!existingGuardIds.contains(guard.id)) {
          mergedSm = mergedSm.withRouteGuard(guard);
        }
      }
      nextAppearance = nextAppearance.copyWith(stateMachines: mergedSm);
    }

    if (nextAppearance != appearanceController.value) {
      appearanceController.value = nextAppearance;
      pageRouting?.synchronize(nextAppearance.pageCatalog);
    }

    return SpecBridgeSyncResult(
      createdRepositories: createdRepos,
      updatedSchemas: updatedSchemas,
      resetRepositories: resetRepos,
      createdShells: createdShells,
      createdPages: createdPages,
      regeneratedPages: regeneratedPages,
      preservedPages: preservedPages,
      aliasToRepositoryId: aliasToRepositoryId,
      warnings: warnings,
    );
  }

  static ScaffoldPageConfig _buildShellScaffold(SpecBridgeShellEntry shell) {
    final patternLower = shell.pattern.trim().toLowerCase();
    final isMinimal = patternLower == 'minimal';
    final isTopBar = patternLower == 'topbar';
    final isTabs = patternLower == 'tabs';
    final isSidebar = patternLower == 'sidebar';

    final appBar = shell.hasAppBar ?? !isMinimal;
    final sidebarStart =
        shell.hasSidebarStart ?? (!isMinimal && !isTopBar && !isTabs);
    final bottomNav = shell.hasBottomNavigationBar ?? isTabs;

    final startWidth = sidebarStart
        ? (shell.sidebarStartWidth ?? (isSidebar ? 240.0 : 80.0)).clamp(
            ScaffoldPageConfig.minSidebarWidth,
            ScaffoldPageConfig.maxSidebarWidth,
          )
        : null;
    final endWidth = shell.hasSidebarEnd == true && shell.sidebarEndWidth != null
        ? shell.sidebarEndWidth!.clamp(
            ScaffoldPageConfig.minSidebarWidth,
            ScaffoldPageConfig.maxSidebarWidth,
          )
        : null;

    return ScaffoldPageConfig.fromNative(
      NativeComponentConfig(
        properties: <String, Object>{
          if (shell.headerSpan.trim().isNotEmpty &&
              shell.headerSpan.trim() != ScaffoldHeaderSpan.fullWidth.name)
            'headerSpan': ScaffoldHeaderSpan.fromName(shell.headerSpan).name,
          'sidebarStartWidth': ?startWidth,
          'sidebarEndWidth': ?endWidth,
          if (shell.responsiveSidebarToDrawer == true)
            'responsiveSidebarToDrawer': true,
          if (shell.bodyMode.trim().isNotEmpty &&
              shell.bodyMode.trim() != ScaffoldBodyMode.standard.name)
            'bodyMode': ScaffoldBodyMode.fromName(shell.bodyMode).name,
        },
        regions: <String, bool>{
          if (appBar) ScaffoldPageRegion.appBar.name: true,
          if (sidebarStart) ScaffoldPageRegion.sidebarStart.name: true,
          ScaffoldPageRegion.body.name: true,
          if (shell.hasSidebarEnd == true) ScaffoldPageRegion.sidebarEnd.name: true,
          if (shell.hasDrawer == true) ScaffoldPageRegion.drawer.name: true,
          if (shell.hasEndDrawer == true) ScaffoldPageRegion.endDrawer.name: true,
          if (bottomNav) ScaffoldPageRegion.bottomNavigationBar.name: true,
          if (shell.hasFloatingActionButton == true)
            ScaffoldPageRegion.floatingActionButton.name: true,
          if (shell.hasBottomSheet == true)
            ScaffoldPageRegion.bottomSheet.name: true,
        },
        placements: const <String, List<String>>{
          'body': <String>[EditorPageGraph.outletSlotId],
        },
        slotTypes: const <String, String>{
          EditorPageGraph.outletSlotId: EditorPageGraph.outletSlotId,
        },
        slotLabels: const <String, String>{
          EditorPageGraph.outletSlotId: 'Contenu de la page',
        },
      ),
    );
  }

  static EditorPageAppearanceSlice _rewriteSliceAliases(
    EditorPageAppearanceSlice slice,
    Map<String, String> aliasToRepositoryId, {
    required AppearanceCodec codec,
  }) {
    if (aliasToRepositoryId.isEmpty) return slice;
    final encoded = SpecBridgePageSpec.encodeSlice(slice, codec: codec);
    final rewritten = rewriteVibePatchRepositoryAliases(
      Map<String, dynamic>.from(encoded),
      aliasToRepositoryId,
    );
    return SpecBridgePageSpec.decodeSlice(rewritten, codec: codec);
  }

  static EditorPageAppearanceSlice _remapRootPageIdInSlice(
    EditorPageAppearanceSlice slice, {
    required String fromPageId,
    required String toPageId,
  }) {
    if (fromPageId == toPageId) return slice;
    final components = Map.of(slice.components);
    if (components.containsKey(fromPageId)) {
      components[toPageId] = components.remove(fromPageId)!;
    }
    final styles = Map.of(slice.styles);
    if (styles.containsKey(fromPageId)) {
      styles[toPageId] = styles.remove(fromPageId)!;
    }
    final behaviors = Map.of(slice.behaviors);
    if (behaviors.containsKey(fromPageId)) {
      behaviors[toPageId] = behaviors.remove(fromPageId)!;
    }
    final usages = Map.of(slice.usages);
    if (usages.containsKey(fromPageId)) {
      usages[toPageId] = usages.remove(fromPageId)!;
    }
    return EditorPageAppearanceSlice(
      styles: styles,
      components: components,
      behaviors: behaviors,
      usages: usages,
    );
  }

  static String _resolveUniqueCatalogPath(
    String rawPath,
    List<EditorPageConfig> existingPages,
  ) {
    var candidate = rawPath.trim();
    if (candidate.isEmpty || candidate == '/') {
      candidate = '/page';
    }
    if (!candidate.startsWith('/')) {
      candidate = '/$candidate';
    }
    if (candidate.length > 1 && candidate.endsWith('/')) {
      candidate = candidate.substring(0, candidate.length - 1);
    }
    final existingPaths = <String>{
      for (final page in existingPages) page.path.toLowerCase(),
    };
    if (!existingPaths.contains(candidate.toLowerCase())) {
      return candidate;
    }
    var suffix = 2;
    while (existingPaths.contains('$candidate-$suffix'.toLowerCase())) {
      suffix++;
    }
    return '$candidate-$suffix';
  }

  static String _resolveUniquePageId(
    String rawId,
    List<EditorPageConfig> existingPages,
  ) {
    final base = rawId.trim().isEmpty ? 'page' : rawId.trim();
    final existingIds = <String>{for (final page in existingPages) page.id};
    if (!existingIds.contains(base)) return base;
    var suffix = 2;
    while (existingIds.contains('${base}_$suffix')) {
      suffix++;
    }
    return '${base}_$suffix';
  }
}
