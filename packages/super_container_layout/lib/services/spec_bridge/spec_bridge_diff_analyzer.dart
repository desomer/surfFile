/// Analyseur de différences et de conflits entre un [SpecBridgeBundle] sur disque
/// et l'état courant d'une application `super_designer` ([SpecBridgeDiffAnalyzer]).
///
/// Produit un [SpecBridgeSyncPlan] détaillant pour chaque repository, shell et page
/// l'état actuel, les éventuels conflits de schéma ou de données, ainsi que les
/// décisions par défaut préservant les layouts UI et les données existantes.
library;

import 'package:flutter/foundation.dart' show immutable, listEquals;

import '../../models/editor_page_config.dart';
import '../../models/spec_bridge/spec_bridge_models.dart';
import '../../theme/appearance.dart';
import '../repositories/json_repository_store.dart';
import '../repositories/json_schema_validator.dart';

/// État détecté pour un repository du bundle par rapport au [JsonRepositoryStore].
enum SpecBridgeRepoDiffKind {
  /// Repository absent du store : sera créé avec son schéma et ses données de seed.
  added('Nouveau'),

  /// Repository déjà présent avec un JSON Schema strictement identique.
  unchanged('Inchangé'),

  /// Repository déjà présent avec un JSON Schema modifié ou nouvellement ajouté.
  schemaChanged('Schéma modifié');

  /// Crée une catégorie de diff de repository.
  const SpecBridgeRepoDiffKind(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Décision applicable à un repository lors de la synchronisation.
enum SpecBridgeRepoAction {
  /// Créer le repository avec son schéma et son seed.
  create('Créer (schéma + seed)'),

  /// Mettre à jour uniquement le JSON Schema en conservant les données existantes.
  updateSchemaOnly('Mettre à jour le schéma (préserver données)'),

  /// Réinitialiser le document JSON avec le seed et appliquer le nouveau schéma.
  resetDataAndSchema('Réinitialiser données + schéma'),

  /// Ne pas modifier ce repository.
  skip('Ignorer');

  /// Crée une action de synchronisation de repository.
  const SpecBridgeRepoAction(this.label);

  /// Libellé affiché dans le dialogue de diff/conflits.
  final String label;
}

/// Entrée de diff pour un repository.
@immutable
class SpecBridgeRepoDiffEntry {
  /// Crée une entrée de diff de repository.
  SpecBridgeRepoDiffEntry({
    required this.spec,
    required this.kind,
    required this.action,
    this.existingRepositoryId,
    this.existingRepositoryName,
    this.hasExistingSchema = false,
    List<String> existingDataValidationIssues = const <String>[],
  }) : existingDataValidationIssues = List<String>.unmodifiable(
         existingDataValidationIssues,
       );

  /// Spécification du repository issue du bundle.
  final SpecBridgeRepositorySpec spec;

  /// Nature de la différence détectée.
  final SpecBridgeRepoDiffKind kind;

  /// Action retenue pour la synchronisation.
  final SpecBridgeRepoAction action;

  /// Identifiant technique du repository déjà existant dans le store, le cas échéant.
  final String? existingRepositoryId;

  /// Nom du repository déjà existant dans le store, le cas échéant.
  final String? existingRepositoryName;

  /// Indique si le repository existant possède déjà un JSON Schema.
  final bool hasExistingSchema;

  /// Anomalies de validation détectées si le document existant est confronté au nouveau schéma.
  final List<String> existingDataValidationIssues;

  /// Indique si les données actuelles violent le nouveau schéma.
  bool get hasDataIncompatibility => existingDataValidationIssues.isNotEmpty;

  /// Retourne une copie avec une nouvelle [action].
  SpecBridgeRepoDiffEntry copyWith({SpecBridgeRepoAction? action}) =>
      SpecBridgeRepoDiffEntry(
        spec: spec,
        kind: kind,
        action: action ?? this.action,
        existingRepositoryId: existingRepositoryId,
        existingRepositoryName: existingRepositoryName,
        hasExistingSchema: hasExistingSchema,
        existingDataValidationIssues: existingDataValidationIssues,
      );
}

/// État détecté pour une page du bundle par rapport à [Appearance.pageCatalog].
enum SpecBridgePageDiffKind {
  /// Nouvelle page absente du catalogue (ou route `'/'` encore vierge).
  added('Nouvelle page'),

  /// Page déjà présente dans l'application (matchée par `pageId` ou `routePath`).
  existing('Page existante');

  /// Crée une catégorie de diff de page.
  const SpecBridgePageDiffKind(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Décision applicable à une page lors de la synchronisation.
enum SpecBridgePageAction {
  /// Créer la page dans le catalogue et injecter le squelette visuel initial.
  createWithLayout('Créer + squelette initial'),

  /// Créer uniquement l'entrée de page vide dans le catalogue.
  createEmpty('Créer page vide'),

  /// Conserver le layout UI existant et mettre à jour uniquement la spec liée.
  updateSpecOnly('Préserver le layout UI (spec seule)'),

  /// Régénérer le squelette visuel initial (écrase le layout de cette page).
  regenerateLayout('Régénérer le squelette UI'),

  /// Ne pas toucher à cette page.
  skip('Ignorer');

  /// Crée une action de synchronisation de page.
  const SpecBridgePageAction(this.label);

  /// Libellé affiché dans le dialogue de diff/conflits.
  final String label;
}

/// Entrée de diff pour une page.
@immutable
class SpecBridgePageDiffEntry {
  /// Crée une entrée de diff de page.
  const SpecBridgePageDiffEntry({
    required this.spec,
    required this.kind,
    required this.action,
    this.existingPage,
    this.hasInitialLayout = false,
    this.isRootRoute = false,
  });

  /// Spécification complète de la page issue du bundle.
  final SpecBridgePageSpec spec;

  /// Nature de la différence détectée.
  final SpecBridgePageDiffKind kind;

  /// Action retenue pour la synchronisation.
  final SpecBridgePageAction action;

  /// Page existante correspondante dans [EditorPageCatalog], ou `null`.
  final EditorPageConfig? existingPage;

  /// Indique si le dossier de la page contient un `initial_layout.json` non vide.
  final bool hasInitialLayout;

  /// Indique si cette page correspond à la route racine `'/'`.
  final bool isRootRoute;

  /// Retourne une copie avec une nouvelle [action].
  SpecBridgePageDiffEntry copyWith({SpecBridgePageAction? action}) =>
      SpecBridgePageDiffEntry(
        spec: spec,
        kind: kind,
        action: action ?? this.action,
        existingPage: existingPage,
        hasInitialLayout: hasInitialLayout,
        isRootRoute: isRootRoute,
      );
}

/// Entrée de diff pour un shell partagé.
@immutable
class SpecBridgeShellDiffEntry {
  /// Crée une entrée de diff de shell.
  const SpecBridgeShellDiffEntry({
    required this.shell,
    required this.exists,
    required this.createIfMissing,
  });

  /// Shell déclaré dans le manifeste.
  final SpecBridgeShellEntry shell;

  /// Indique si ce shell existe déjà dans `pageCatalog.shells`.
  final bool exists;

  /// Indique s'il faut créer ce shell s'il est absent.
  final bool createIfMissing;

  /// Retourne une copie modifiée.
  SpecBridgeShellDiffEntry copyWith({bool? createIfMissing}) =>
      SpecBridgeShellDiffEntry(
        shell: shell,
        exists: exists,
        createIfMissing: createIfMissing ?? this.createIfMissing,
      );
}

/// Plan complet et éditable de synchronisation d'un [SpecBridgeBundle].
@immutable
class SpecBridgeSyncPlan {
  /// Crée un plan de synchronisation.
  SpecBridgeSyncPlan({
    required this.bundle,
    required List<SpecBridgeShellDiffEntry> shells,
    required List<SpecBridgeRepoDiffEntry> repositories,
    required List<SpecBridgePageDiffEntry> pages,
  }) : shells = List<SpecBridgeShellDiffEntry>.unmodifiable(shells),
       repositories = List<SpecBridgeRepoDiffEntry>.unmodifiable(repositories),
       pages = List<SpecBridgePageDiffEntry>.unmodifiable(pages);

  /// Bundle source à appliquer.
  final SpecBridgeBundle bundle;

  /// Diff des shells partagés.
  final List<SpecBridgeShellDiffEntry> shells;

  /// Diff des repositories JSON et schémas.
  final List<SpecBridgeRepoDiffEntry> repositories;

  /// Diff des pages et squelettes visuels.
  final List<SpecBridgePageDiffEntry> pages;

  /// Indique si au moins un conflit de schéma ou d'incompatibilité de données existe.
  bool get hasConflicts =>
      repositories.any(
        (r) =>
            r.kind == SpecBridgeRepoDiffKind.schemaChanged ||
            r.hasDataIncompatibility,
      ) ||
      pages.any((p) => p.kind == SpecBridgePageDiffKind.existing);

  /// Nombre de repositories qui seront créés ou mis à jour.
  int get activeRepositoryChanges =>
      repositories.where((r) => r.action != SpecBridgeRepoAction.skip).length;

  /// Nombre de pages qui seront créées ou régénérées.
  int get activePageLayoutChanges => pages
      .where(
        (p) =>
            p.action == SpecBridgePageAction.createWithLayout ||
            p.action == SpecBridgePageAction.createEmpty ||
            p.action == SpecBridgePageAction.regenerateLayout,
      )
      .length;

  /// Retourne une copie mettant à jour l'action du repository d'alias [alias].
  SpecBridgeSyncPlan withRepositoryAction(
    String alias,
    SpecBridgeRepoAction action,
  ) => SpecBridgeSyncPlan(
    bundle: bundle,
    shells: shells,
    repositories: [
      for (final entry in repositories)
        entry.spec.alias == alias ? entry.copyWith(action: action) : entry,
    ],
    pages: pages,
  );

  /// Retourne une copie mettant à jour l'action de la page [pageId].
  SpecBridgeSyncPlan withPageAction(
    String pageId,
    SpecBridgePageAction action,
  ) => SpecBridgeSyncPlan(
    bundle: bundle,
    shells: shells,
    repositories: repositories,
    pages: [
      for (final entry in pages)
        entry.spec.pageId == pageId ? entry.copyWith(action: action) : entry,
    ],
  );

  /// Retourne une copie mettant à jour la création du shell [shellId].
  SpecBridgeSyncPlan withShellCreate(String shellId, bool createIfMissing) =>
      SpecBridgeSyncPlan(
        bundle: bundle,
        shells: [
          for (final entry in shells)
            entry.shell.id == shellId
                ? entry.copyWith(createIfMissing: createIfMissing)
                : entry,
        ],
        repositories: repositories,
        pages: pages,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecBridgeSyncPlan &&
          other.bundle == bundle &&
          listEquals(other.shells, shells) &&
          listEquals(other.repositories, repositories) &&
          listEquals(other.pages, pages);

  @override
  int get hashCode => Object.hash(
    bundle,
    Object.hashAll(shells),
    Object.hashAll(repositories),
    Object.hashAll(pages),
  );
}

/// Analyseur comparant un [SpecBridgeBundle] à l'état courant de l'application.
abstract final class SpecBridgeDiffAnalyzer {
  /// Calcule un [SpecBridgeSyncPlan] prêt à être affiché dans le dialogue de conflits.
  static Future<SpecBridgeSyncPlan> analyze({
    required SpecBridgeBundle bundle,
    required Appearance appearance,
    required JsonRepositoryStore repositoryStore,
  }) async {
    final catalog = await repositoryStore.catalog();
    final byLowerName = <String, JsonRepositoryEntry>{
      for (final entry in catalog) entry.name.toLowerCase(): entry,
    };
    final byId = <String, JsonRepositoryEntry>{
      for (final entry in catalog) entry.id: entry,
    };

    // 1. Analyse des shells
    final shellEntries = <SpecBridgeShellDiffEntry>[];
    for (final shell in bundle.manifest.shells) {
      final exists = appearance.pageCatalog.shellById(shell.id) != null;
      shellEntries.add(
        SpecBridgeShellDiffEntry(
          shell: shell,
          exists: exists,
          createIfMissing: !exists,
        ),
      );
    }

    // 2. Analyse des repositories
    final repoEntries = <SpecBridgeRepoDiffEntry>[];
    for (final repoRef in bundle.manifest.repositories) {
      final spec = bundle.repositories[repoRef.alias];
      if (spec == null) continue;
      final expectedId = deterministicRepositoryIdForAlias(spec.alias);
      final existing =
          byLowerName[spec.alias.toLowerCase()] ?? byId[expectedId];

      if (existing == null) {
        repoEntries.add(
          SpecBridgeRepoDiffEntry(
            spec: spec,
            kind: SpecBridgeRepoDiffKind.added,
            action: SpecBridgeRepoAction.create,
          ),
        );
        continue;
      }

      final currentSchema = await repositoryStore.readJsonSchema(existing.id);
      final currentFingerprint = currentSchema == null
          ? null
          : computeSpecBridgeJsonFingerprint(currentSchema);
      final incomingFingerprint = computeSpecBridgeJsonFingerprint(
        spec.jsonSchema,
      );
      final schemaChanged = currentFingerprint != incomingFingerprint;

      final validationIssues = <String>[];
      if (schemaChanged) {
        try {
          final currentDoc = await repositoryStore.readDocument(existing.id);
          final result = JsonSchemaValidator.validate(
            currentDoc,
            spec.jsonSchema,
          );
          if (!result.isValid) {
            for (final issue in result.issues.take(5)) {
              validationIssues.add(issue.formatLine());
            }
          }
        } catch (error) {
          validationIssues.add(error.toString());
        }
      }

      repoEntries.add(
        SpecBridgeRepoDiffEntry(
          spec: spec,
          kind: schemaChanged
              ? SpecBridgeRepoDiffKind.schemaChanged
              : SpecBridgeRepoDiffKind.unchanged,
          action: schemaChanged
              ? (validationIssues.isNotEmpty
                    ? SpecBridgeRepoAction.skip
                    : SpecBridgeRepoAction.updateSchemaOnly)
              : SpecBridgeRepoAction.skip,
          existingRepositoryId: existing.id,
          existingRepositoryName: existing.name,
          hasExistingSchema: currentSchema != null,
          existingDataValidationIssues: validationIssues,
        ),
      );
    }

    // 3. Analyse des pages
    final pageEntries = <SpecBridgePageDiffEntry>[];
    for (final pageSpec in bundle.pages) {
      final hasLayout =
          pageSpec.initialSlice != null && !pageSpec.initialSlice!.isEmpty;
      if (pageSpec.isRootRoute) {
        final hasRootContent = _hasCustomRootLayout(appearance);
        pageEntries.add(
          SpecBridgePageDiffEntry(
            spec: pageSpec,
            kind: hasRootContent
                ? SpecBridgePageDiffKind.existing
                : SpecBridgePageDiffKind.added,
            action: hasRootContent
                ? SpecBridgePageAction.updateSpecOnly
                : (hasLayout
                      ? SpecBridgePageAction.createWithLayout
                      : SpecBridgePageAction.updateSpecOnly),
            hasInitialLayout: hasLayout,
            isRootRoute: true,
          ),
        );
        continue;
      }

      final existing = _findExistingCatalogPage(
        appearance.pageCatalog,
        pageSpec,
      );
      if (existing == null) {
        pageEntries.add(
          SpecBridgePageDiffEntry(
            spec: pageSpec,
            kind: SpecBridgePageDiffKind.added,
            action: hasLayout
                ? SpecBridgePageAction.createWithLayout
                : SpecBridgePageAction.createEmpty,
            hasInitialLayout: hasLayout,
          ),
        );
      } else {
        pageEntries.add(
          SpecBridgePageDiffEntry(
            spec: pageSpec,
            kind: SpecBridgePageDiffKind.existing,
            action: SpecBridgePageAction.updateSpecOnly,
            existingPage: existing,
            hasInitialLayout: hasLayout,
          ),
        );
      }
    }

    return SpecBridgeSyncPlan(
      bundle: bundle,
      shells: shellEntries,
      repositories: repoEntries,
      pages: pageEntries,
    );
  }

  /// Dérive un identifiant technique 32 caractères hexadécimaux déterministe à partir de [alias].
  static String deterministicRepositoryIdForAlias(String alias) {
    final normalized = alias.trim().toLowerCase();
    final hi = computeSpecBridgeFingerprint('spec_bridge_repo_hi:$normalized');
    final lo = computeSpecBridgeFingerprint('spec_bridge_repo_lo:$normalized');
    return '$hi$lo';
  }

  static EditorPageConfig? _findExistingCatalogPage(
    EditorPageCatalog catalog,
    SpecBridgePageSpec spec,
  ) {
    for (final page in catalog.pages) {
      if (page.id == spec.pageId) return page;
    }
    final normalizedRoute = _normalizeRoute(spec.routePath);
    for (final page in catalog.pages) {
      if (_normalizeRoute(page.path) == normalizedRoute) return page;
    }
    return null;
  }

  static bool _hasCustomRootLayout(Appearance appearance) {
    final mainLayout = appearance.layout('mainLayout');
    return mainLayout.placements.values.any((slots) => slots.isNotEmpty);
  }

  static String _normalizeRoute(String raw) {
    var trimmed = raw.trim();
    if (trimmed.length > 1 && trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed.isEmpty ? '/' : trimmed;
  }
}
