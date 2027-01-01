/// Résolveur du pont **Construire › Application no code** ([FrontNoCodeBridgeResolver]).
///
/// Relie les écrans/routes/shells/tokens du Design Frontend d'un [FunctionalDomain]
/// aux objets métier de `DomainContracts` (et Value Objects du domaine / Shared Kernel),
/// auto-détecte les liaisons par défaut, génère les JSON Schemas Draft 2020-12,
/// les seeds JSON, les fiches `page_spec.md` et les squelettes initiaux
/// [EditorPageAppearanceSlice] prêts pour `super_designer`.
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show immutable;
import 'package:material_ui/material_ui.dart'
    show Axis, CrossAxisAlignment, EdgeInsets, FontWeight, MainAxisAlignment;
import 'package:super_container_layout/super_container_layout.dart';

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/front_nocode_bridge_config.dart';
import '../models/frontend_design_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import '../models/value_object_spec.dart';
import 'exporters/spec_super_designer_exporter.dart';
import 'frontend_mockup_store.dart';
import 'spec_storage_slug.dart';

/// Entrée résolue d'un objet métier / contrat disponible dans [DomainContracts].
@immutable
class FrontNoCodeContractCandidate {
  /// Crée un candidat de contrat métier.
  const FrontNoCodeContractCandidate({
    required this.entryId,
    required this.groupName,
    required this.object,
    required this.version,
    required this.defaultRepoAlias,
    required this.collectionKey,
    required this.businessRules,
  });

  /// Identifiant stable de l'entrée dans [DomainContracts].
  final String entryId;

  /// Nom de la rubrique DSL (`models`, `dto`, `components`, `message`...).
  final String groupName;

  /// Objet métier résolu via `DomainContracts.objectFor`.
  final BusinessObjectSpec object;

  /// Version sémantique déclarée dans `ContractDetails`.
  final String version;

  /// Alias snake_case par défaut pour le repository.
  final String defaultRepoAlias;

  /// Clé de collection plurielle par défaut.
  final String collectionKey;

  /// Règles de gestion attachées à ce contrat côté Design.
  final List<BusinessRuleSpec> businessRules;
}

/// Résultat complet de résolution d'un domaine vers un [SpecBridgeBundle]
/// accompagné de la table des fichiers de maquettes à copier.
@immutable
class FrontNoCodeResolvedBundle {
  /// Crée un bundle résolu prêt à être prévisualisé ou exporté.
  const FrontNoCodeResolvedBundle({
    required this.bundle,
    required this.mockupFilesByPageSlug,
    required this.availableContracts,
  });

  /// Bundle SpecBridge complet validé.
  final SpecBridgeBundle bundle;

  /// Carte `<pageSlug> -> { <relativeMockupPath>: File }` pour copie disque.
  final Map<String, Map<String, File>> mockupFilesByPageSlug;

  /// Tous les objets métier disponibles dans le domaine.
  final List<FrontNoCodeContractCandidate> availableContracts;
}

/// Service pur résolvant un [FunctionalDomain] (Design Frontend + Contrats) en [SpecBridgeBundle].
abstract final class FrontNoCodeBridgeResolver {
  /// Collecte tous les objets métier disponibles dans `domain.contracts`.
  static List<FrontNoCodeContractCandidate> listContractCandidates(
    FunctionalDomain domain,
  ) {
    final contracts = domain.contracts;
    if (contracts == null) return const <FrontNoCodeContractCandidate>[];
    final result = <FrontNoCodeContractCandidate>[];
    final seenIds = <String>{};
    for (final group in contracts.groups) {
      for (final entry in group.children) {
        if (!seenIds.add(entry.id)) continue;
        final obj = contracts.objectFor(entry);
        final details = contracts.details[entry.id];
        final alias = SpecSuperDesignerExporter.repoAliasFor(obj);
        final collection = SpecSuperDesignerExporter.collectionKeyFor(alias);
        result.add(
          FrontNoCodeContractCandidate(
            entryId: entry.id,
            groupName: group.name,
            object: obj,
            version: details?.version ?? '0.0.1',
            defaultRepoAlias: alias,
            collectionKey: collection,
            businessRules: contracts.businessRulesFor(entry),
          ),
        );
      }
    }
    return List<FrontNoCodeContractCandidate>.unmodifiable(result);
  }

  /// Auto-suggère un [FrontNoCodePageLink] pour [screen] en analysant ses slots,
  /// ses champs de formulaire et son nom technique par rapport à [contracts].
  static FrontNoCodePageLink suggestLinkForScreen(
    FrontendScreenDesignSpec screen,
    List<FrontNoCodeContractCandidate> contracts, {
    FrontNoCodePageLink? existing,
  }) {
    if (existing != null && existing.effectiveContractIds.isNotEmpty) {
      return existing;
    }

    final matchedIds = <String>[];
    void addMatch(FrontNoCodeContractCandidate c) {
      if (!matchedIds.contains(c.entryId)) {
        matchedIds.add(c.entryId);
      }
    }

    // 1. Correspondance directe depuis boundContractName des slots
    for (final slot in screen.slots) {
      final needle = slot.boundContractName.trim();
      if (needle.isEmpty) continue;
      final hit = _matchContractByName(needle, contracts);
      if (hit != null) addMatch(hit);
    }

    // 2. Correspondance heuristique depuis le nom technique / titre de l'écran
    if (matchedIds.isEmpty) {
      final screenTokens = _extractTokens(
        '${screen.technicalName} ${screen.name} ${screen.routePath}',
      );
      for (final c in contracts) {
        final objTokens = _extractTokens(
          '${c.object.technicalName} ${c.object.name}',
        );
        if (objTokens.any(screenTokens.contains)) {
          addMatch(c);
        }
      }
    }

    return (existing ?? FrontNoCodePageLink(screenId: screen.id)).copyWith(
      primaryContractId: matchedIds.isEmpty ? null : matchedIds.first,
      linkedContractIds: matchedIds,
    );
  }

  /// Retourne une [FrontNoCodeBridgeConfig] enrichie des suggestions automatiques
  /// pour tous les écrans de [domain] (pour l'applicatif [applicationId]).
  static FrontNoCodeBridgeConfig autoDetectLinks({
    required FunctionalDomain domain,
    String? applicationId,
    bool overwriteExisting = false,
  }) {
    final frontend = domain.frontendDesign;
    if (frontend == null) {
      return domain.frontNoCodeBridge ?? FrontNoCodeBridgeConfig.empty;
    }
    final screens = frontend.screensForApplication(applicationId);
    final candidates = listContractCandidates(domain);
    final baseConfig =
        domain.frontNoCodeBridge ?? FrontNoCodeBridgeConfig.empty;
    final nextLinks = Map<String, FrontNoCodePageLink>.from(
      baseConfig.pageLinks,
    );

    for (final screen in screens) {
      final existing = nextLinks[screen.id];
      final suggested = suggestLinkForScreen(
        screen,
        candidates,
        existing: overwriteExisting ? null : existing,
      );
      nextLinks[screen.id] = existing != null && overwriteExisting
          ? existing.copyWith(
              primaryContractId: suggested.primaryContractId,
              clearPrimaryContractId: suggested.primaryContractId == null,
              linkedContractIds: suggested.linkedContractIds,
            )
          : suggested;
    }

    return baseConfig.copyWith(pageLinks: nextLinks);
  }

  /// Construit le [SpecBridgeBundle] complet pour [domain] (et [applicationId] optionnel).
  static FrontNoCodeResolvedBundle resolve({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    String? applicationId,
    FrontNoCodeBridgeConfig? configOverride,
    BusinessObjectModelPreferences? modelPreferences,
    FrontendMockupStore? mockupStore,
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final frontend = domain.frontendDesign ?? FrontendDesignSpec.empty;
    final config =
        configOverride ??
        domain.frontNoCodeBridge ??
        FrontNoCodeBridgeConfig.empty;
    final candidates = listContractCandidates(domain);
    final candidatesById = <String, FrontNoCodeContractCandidate>{
      for (final c in candidates) c.entryId: c,
    };

    final targetApp = applicationId == null
        ? null
        : catalog.microservices
              .where((m) => m.id == applicationId && m.domainId == domain.id)
              .firstOrNull;

    final screens = frontend.screensForApplication(applicationId);
    final routes = frontend.navigation.routesForApplication(applicationId);
    final shells = frontend.navigation.shellsForApplication(applicationId);
    final guards = frontend.navigation.guardsForApplication(applicationId);
    final uiComponents = frontend.componentsForApplication(applicationId);

    // Value objects combinés (domaine + Shared Kernel)
    final allValueObjects = <ValueObjectSpec>[
      ...domain.valueObjects,
      ...catalog.sharedValueObjects,
    ];
    final voScopes = <String, ValueObjectScope>{
      for (final vo in domain.valueObjects) vo.id: ValueObjectScope.domain,
      for (final vo in catalog.sharedValueObjects)
        vo.id: ValueObjectScope.shared,
    };

    // Projet synthétique léger permettant de réutiliser SpecSuperDesignerExporter
    // avec résolution inter-objets complète sur tous les contrats du domaine.
    final syntheticProject = SpecForgeProject(
      id: 'domain_${domain.id}',
      name: domain.name,
      initialIdea: domain.description.isNotEmpty
          ? domain.description
          : domain.name,
      createdAt: timestamp,
      updatedAt: timestamp,
      businessObjects: [for (final c in candidates) c.object],
      businessObjectModelPreferences:
          modelPreferences ?? BusinessObjectModelPreferences.defaults,
    );

    // 1. Collecte des contrats nécessaires + résolution des alias uniques
    final includedScreens = <({
      FrontendScreenDesignSpec screen,
      FrontNoCodePageLink link,
      FrontendRouteSpec? route,
    })>[];
    final neededContractIds = <String>{};
    final aliasOverrides = <String, String>{
      ...config.globalRepoAliasOverrides,
    };

    for (final screen in screens) {
      final link =
          config.pageLinks[screen.id] ??
          suggestLinkForScreen(screen, candidates);
      if (!link.includeInExport) continue;
      final route = _findRouteForScreen(screen, routes);
      includedScreens.add((screen: screen, link: link, route: route));
      for (final contractId in link.effectiveContractIds) {
        if (candidatesById.containsKey(contractId)) {
          neededContractIds.add(contractId);
        }
      }
      aliasOverrides.addAll(link.repoAliasOverrides);
    }

    for (final extraId in config.extraRepositoryContractIds) {
      if (candidatesById.containsKey(extraId)) {
        neededContractIds.add(extraId);
      }
    }

    // Construction des SpecBridgeRepositorySpec
    final repositories = <String, SpecBridgeRepositorySpec>{};
    final contractIdToRepo = <String, SpecBridgeRepositorySpec>{};
    final usedAliases = <String>{};

    for (final contractId in neededContractIds) {
      final candidate = candidatesById[contractId]!;
      final preview = SpecSuperDesignerExporter.buildRepositoryPreview(
        syntheticProject,
        candidate.object,
        modelPreferencesOverride: modelPreferences,
        valueObjects: allValueObjects,
        valueObjectScopes: voScopes,
      );
      final rawAlias = aliasOverrides[contractId] ?? preview.alias;
      final alias = _uniqueAlias(rawAlias, usedAliases);
      final collectionKey = SpecSuperDesignerExporter.collectionKeyFor(alias);
      final adjustedSchema = alias == preview.alias
          ? preview.schema
          : _rekeyCollectionInSchema(
              preview.schema,
              oldKey: SpecSuperDesignerExporter.collectionKeyFor(preview.alias),
              newKey: collectionKey,
            );
      final adjustedSeed = alias == preview.alias
          ? preview.seed
          : _rekeyCollectionInSeed(
              preview.seed,
              oldKey: SpecSuperDesignerExporter.collectionKeyFor(preview.alias),
              newKey: collectionKey,
            );

      final repoSpec = SpecBridgeRepositorySpec(
        alias: alias,
        collectionKey: collectionKey,
        title: candidate.object.name,
        technicalName: candidate.object.technicalName,
        contractEntryId: candidate.entryId,
        version: candidate.version,
        description: candidate.object.description,
        jsonSchema: adjustedSchema,
        seedData: adjustedSeed,
        fieldPaths: _flattenObjectFieldPaths(candidate.object),
        businessRules: [
          for (final r in candidate.businessRules)
            SpecBridgePageRule(
              code: r.code,
              title: r.title,
              category: r.category.label,
              condition: r.condition,
              effect: r.effect,
              errorMessage: r.errorMessage,
            ),
        ],
      );
      repositories[alias] = repoSpec;
      contractIdToRepo[contractId] = repoSpec;
    }

    // 2. Shells
    final shellEntries = <SpecBridgeShellEntry>[];
    final validShellIds = <String>{};
    for (final shell in shells) {
      final shellId = _safeShellId(shell);
      if (!validShellIds.add(shellId)) continue;
      final isRoot =
          shell.homeRouteId.isNotEmpty &&
          routes.any((r) => r.id == shell.homeRouteId && r.path == '/');
      final pat = shell.desktopPattern;
      final hasSidebarStart =
          pat == UxShellPattern.navigationRail || pat == UxShellPattern.sidebar;
      final hasBottomNav = pat == UxShellPattern.tabs;
      shellEntries.add(
        SpecBridgeShellEntry(
          id: shellId,
          name: shell.name,
          pattern: pat.name,
          isRootShell: isRoot,
          description: shell.notes,
          hasAppBar: shell.hasAppBar,
          hasBreadcrumbs: shell.hasBreadcrumbs,
          hasGlobalSearch: shell.hasGlobalSearch,
          hasSidebarStart: hasSidebarStart,
          sidebarStartWidth: pat == UxShellPattern.sidebar
              ? 240.0
              : (pat == UxShellPattern.navigationRail ? 80.0 : null),
          hasBottomNavigationBar: hasBottomNav,
          headerSpan: pat == UxShellPattern.sidebar
              ? ScaffoldHeaderSpan.contentOnly.name
              : ScaffoldHeaderSpan.fullWidth.name,
          responsiveSidebarToDrawer: hasSidebarStart,
        ),
      );
    }

    // 3. Pages (1 dossier par page)
    final pageSpecs = <SpecBridgePageSpec>[];
    final mockupFilesByPageSlug = <String, Map<String, File>>{};
    final usedSlugs = <String>{};
    final usedPageIds = <String>{};

    for (var i = 0; i < includedScreens.length; i++) {
      final item = includedScreens[i];
      final screen = item.screen;
      final link = item.link;
      final route = item.route;

      final routePath = FrontendScreenDesignSpec.normalizeRoutePath(
        link.routePathOverride ??
            (route != null && route.path.isNotEmpty
                ? route.path
                : (screen.routePath.isNotEmpty
                      ? screen.routePath
                      : '/${_slugifyForBridge(screen.technicalName, fallback: 'page-${i + 1}')}')),
      );
      final normalizedRoutePath = routePath.isEmpty ? '/' : routePath;

      final baseSlug = link.pageSlugOverride?.trim().isNotEmpty == true
          ? _slugifyForBridge(link.pageSlugOverride!, fallback: 'page-${i + 1}')
          : _slugifyForBridge(
              screen.code.isNotEmpty
                  ? '${screen.code}-${screen.technicalName}'
                  : screen.technicalName,
              fallback: 'page-${i + 1}',
            );
      final slug = _uniqueSlug(baseSlug, usedSlugs);

      final pageId = normalizedRoutePath == '/'
          ? 'root'
          : _uniquePageId('page_$slug', usedPageIds);

      final pageType = _resolveEditorPageType(route?.presentation);
      final shellSpec = route?.shellId != null
          ? shells.where((s) => s.id == route!.shellId).firstOrNull
          : null;
      final resolvedShellId = shellSpec != null
          ? _safeShellId(shellSpec)
          : null;

      // Résolution des liens page -> repositories
      final pageRepoLinks = <SpecBridgePageRepositoryLink>[];
      final pageRules = <SpecBridgePageRule>[];
      final seenRuleKeys = <String>{};

      final effectiveContractIds = link.effectiveContractIds
          .where(contractIdToRepo.containsKey)
          .toList();

      for (var rIdx = 0; rIdx < effectiveContractIds.length; rIdx++) {
        final cid = effectiveContractIds[rIdx];
        final repo = contractIdToRepo[cid]!;
        final role =
            (link.primaryContractId == cid ||
                (link.primaryContractId == null && rIdx == 0))
            ? SpecBridgeRepositoryRole.primary
            : SpecBridgeRepositoryRole.secondary;
        final boundSlotIds = <String>[
          for (final slot in screen.slots)
            if (_slotMatchesContract(slot, repo)) slot.id,
        ];
        pageRepoLinks.add(
          SpecBridgePageRepositoryLink(
            alias: repo.alias,
            collectionKey: repo.collectionKey,
            role: role,
            contractName: repo.technicalName,
            boundSlotIds: boundSlotIds,
          ),
        );
        for (final rule in repo.businessRules) {
          final key = '${rule.code}:${rule.title}';
          if (seenRuleKeys.add(key)) pageRules.add(rule);
        }
      }

      // Slots enrichis
      final bridgeSlots = <SpecBridgePageSlot>[
        for (final slot in screen.slots)
          () {
            final comp = slot.componentId != null
                ? uiComponents
                      .where((c) => c.id == slot.componentId)
                      .firstOrNull
                : null;
            final matchedRepo = _resolveRepoForSlot(
              slot,
              pageRepoLinks,
              repositories,
            );
            return SpecBridgePageSlot(
              id: slot.id,
              zone: slot.zone.name,
              title: slot.title,
              componentName: comp?.technicalName ?? '',
              boundContractName: slot.boundContractName,
              linkedRepoAlias: matchedRepo?.alias ?? '',
              testKey: slot.testKey,
              notes: slot.notes,
            );
          }(),
      ];

      // Champs de formulaire
      final bridgeFields = <SpecBridgePageFormField>[
        for (final f in screen.formFields)
          SpecBridgePageFormField(
            name: f.name,
            label: f.label,
            controlType: f.controlType,
            required: f.required,
            validationRule: f.validationRule,
            linkedRuleCode: f.linkedRuleCode,
            linkedValueObjectName: f.linkedValueObjectName,
          ),
      ];

      // Guards de navigation de la route
      final guardSummaries = <String>[
        if (route != null)
          for (final guardId in route.guardIds)
            if (guards.where((g) => g.id == guardId).firstOrNull
                case final guard?)
              '${guard.name} (${guard.kind.label}) → échec : ${guard.failureAction.label}',
      ];

      // Maquettes locales
      final mockupRelativePaths = <String>[];
      final pageMockupSources = <String, File>{};
      if (mockupStore != null && screen.mockups.isNotEmpty) {
        final usedNames = <String>{};
        for (final mockup in screen.mockups) {
          try {
            final file = mockupStore.resolveFile(mockup);
            if (!file.existsSync()) continue;
            final rawBase = file.uri.pathSegments.isNotEmpty
                ? file.uri.pathSegments.last
                : '${mockup.id}.png';
            var fileName = rawBase.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
            if (!usedNames.add(fileName.toLowerCase())) {
              fileName = '${mockup.id}_$fileName';
            }
            final rel = 'mockups/$fileName';
            mockupRelativePaths.add(rel);
            pageMockupSources[rel] = file;
          } catch (_) {
            // Ignore les références de maquettes corrompues ou manquantes.
          }
        }
      }
      if (pageMockupSources.isNotEmpty) {
        mockupFilesByPageSlug[slug] = pageMockupSources;
      }

      // Génération du page_spec.md dédié à cette page
      final pageMd = _buildPageSpecMarkdown(
        domain: domain,
        screen: screen,
        routePath: normalizedRoutePath,
        pageType: pageType,
        shellId: resolvedShellId,
        repoLinks: pageRepoLinks,
        repositories: repositories,
        slots: bridgeSlots,
        formFields: bridgeFields,
        rules: pageRules,
        guardSummaries: guardSummaries,
        notesForDesigner: link.notesForDesigner,
        mockupRelativePaths: mockupRelativePaths,
      );

      // Génération du squelette initial validé (EditorPageAppearanceSlice)
      final initialSlice = _buildInitialPageSlice(
        pageId: pageId,
        isRootRoute: normalizedRoutePath == '/',
        screen: screen,
        repoLinks: pageRepoLinks,
        repositories: repositories,
        candidatesById: candidatesById,
        contractIds: effectiveContractIds,
        tokens: frontend.tokens,
      );

      pageSpecs.add(
        SpecBridgePageSpec(
          pageId: pageId,
          slug: slug,
          name: screen.name,
          technicalName: screen.technicalName,
          routePath: normalizedRoutePath,
          code: screen.code,
          screenId: screen.id,
          pageType: pageType,
          shellId: resolvedShellId,
          pattern: screen.pattern.name,
          version: screen.version,
          linkedRepositories: pageRepoLinks,
          slots: bridgeSlots,
          formFields: bridgeFields,
          businessRules: pageRules,
          guardSummaries: guardSummaries,
          loadingState: screen.loadingState,
          emptyState: screen.emptyState,
          errorState: screen.errorState,
          responsiveNotes: screen.responsiveNotes,
          figmaUrl: screen.figmaRef?.url ?? '',
          notesForDesigner: link.notesForDesigner,
          mockupRelativePaths: mockupRelativePaths,
          specMarkdown: pageMd,
          initialSlice: initialSlice,
        ),
      );
    }

    // 4. Design System (DESIGN.md + tokens.json)
    final hasTokens = frontend.tokens.hasContent;
    final designMd = hasTokens
        ? frontend.tokens.toDesignMarkdown(title: domain.name)
        : null;
    final tokensJson = hasTokens
        ? Map<String, Object?>.from(frontend.tokens.toTokensJsonMap())
        : null;

    // 5. Machines à états & gardes de navigation dérivées de FrontendNavigationSpec.guards
    final stateMachines = _buildStateMachinesFromNavigationGuards(
      guards: guards,
      routes: routes,
    );

    final manifest = SpecBridgeManifest(
      domainId: domain.id,
      domainCode: domain.domainCode,
      domainName: domain.name,
      applicationId: targetApp?.id,
      applicationName: targetApp?.name,
      generatedAt: timestamp,
      shells: shellEntries,
      repositories: [for (final repo in repositories.values) repo.toRef()],
      pages: [for (final page in pageSpecs) page.toRef()],
      designMarkdownPath: designMd != null ? 'design/DESIGN.md' : null,
      tokensJsonPath: tokensJson != null ? 'design/tokens.json' : null,
      stateMachinesPath: stateMachines.isNotEmpty ? 'state_machines.json' : null,
    );

    final bundle = SpecBridgeBundle(
      manifest: manifest,
      repositories: repositories,
      pages: pageSpecs,
      designMarkdown: designMd,
      tokensJson: tokensJson,
      stateMachines: stateMachines.isNotEmpty ? stateMachines : null,
    );
    bundle.validate();

    return FrontNoCodeResolvedBundle(
      bundle: bundle,
      mockupFilesByPageSlug: mockupFilesByPageSlug,
      availableContracts: candidates,
    );
  }

  /// Construit un [SuperDesignerExportBundle] compatible avec `showSpecJsonSchemaViewerDialog`
  /// à partir d'un [SpecBridgeBundle] résolu.
  static SuperDesignerExportBundle toSchemaPreviewBundle(
    SpecBridgeBundle bundle,
  ) {
    final schemas = <String, Map<String, Object?>>{
      for (final entry in bundle.repositories.entries)
        entry.key: entry.value.jsonSchema,
    };
    final seeds = <String, Map<String, Object?>>{
      for (final entry in bundle.repositories.entries)
        entry.key: entry.value.seedData,
    };
    return SuperDesignerExportBundle(
      yamlLightSchema: '# Repositories liés (${bundle.manifest.domainName})\n',
      repositoriesJsonSchemas: schemas,
      repositoriesSeedData: seeds,
      designMarkdown: bundle.designMarkdown,
    );
  }

  static FrontNoCodeContractCandidate? _matchContractByName(
    String needle,
    List<FrontNoCodeContractCandidate> contracts,
  ) {
    final lower = needle.trim().toLowerCase();
    for (final c in contracts) {
      if (c.object.technicalName.toLowerCase() == lower ||
          c.object.name.toLowerCase() == lower ||
          c.defaultRepoAlias.toLowerCase() == lower) {
        return c;
      }
    }
    for (final c in contracts) {
      final tech = c.object.technicalName.toLowerCase();
      if (lower.contains(tech) || tech.contains(lower)) {
        return c;
      }
    }
    return null;
  }

  static Set<String> _extractTokens(String raw) {
    final spaced = raw.replaceAllMapped(
      RegExp(r'([a-z0-9])([A-Z])'),
      (m) => '${m.group(1)} ${m.group(2)}',
    );
    const stopWords = <String>{
      'screen',
      'page',
      'view',
      'list',
      'detail',
      'form',
      'dashboard',
      'explorer',
      'manager',
      'dto',
      'response',
      'create',
      'update',
      'query',
      'item',
      'ecran',
      'vue',
      'liste',
    };
    final tokens = <String>{};
    for (final rawToken in spaced.toLowerCase().split(RegExp(r'[^a-z0-9]+'))) {
      if (rawToken.length < 3 || stopWords.contains(rawToken)) continue;
      tokens.add(rawToken);
      if (rawToken.endsWith('s') && rawToken.length > 3) {
        tokens.add(rawToken.substring(0, rawToken.length - 1));
      }
    }
    return tokens;
  }

  static FrontendRouteSpec? _findRouteForScreen(
    FrontendScreenDesignSpec screen,
    List<FrontendRouteSpec> routes,
  ) {
    for (final r in routes) {
      if (r.linkedScreenId == screen.id) return r;
    }
    if (screen.routePath.isNotEmpty) {
      for (final r in routes) {
        if (r.path.toLowerCase() == screen.routePath.toLowerCase()) return r;
      }
    }
    return null;
  }

  static EditorPageType _resolveEditorPageType(
    FrontendRoutePresentation? presentation,
  ) => switch (presentation) {
    FrontendRoutePresentation.dialog => EditorPageType.dialog,
    FrontendRoutePresentation.bottomSheet => EditorPageType.bottomSheet,
    FrontendRoutePresentation.sideSheet ||
    FrontendRoutePresentation.drawer => EditorPageType.sideSheet,
    FrontendRoutePresentation.page ||
    FrontendRoutePresentation.shellBranch ||
    null => EditorPageType.standard,
  };

  static String _safeShellId(FrontendShellSpec shell) {
    final slug = _slugifyForBridge(shell.technicalName, fallback: 'main');
    return 'shell_$slug';
  }

  static bool _slotMatchesContract(
    FrontendScreenSlotSpec slot,
    SpecBridgeRepositorySpec repo,
  ) {
    final bound = slot.boundContractName.trim().toLowerCase();
    if (bound.isEmpty) return false;
    return bound == repo.technicalName.toLowerCase() ||
        bound == repo.title.toLowerCase() ||
        bound == repo.alias.toLowerCase() ||
        bound.contains(repo.technicalName.toLowerCase());
  }

  static SpecBridgeRepositorySpec? _resolveRepoForSlot(
    FrontendScreenSlotSpec slot,
    List<SpecBridgePageRepositoryLink> pageLinks,
    Map<String, SpecBridgeRepositorySpec> repositories,
  ) {
    for (final link in pageLinks) {
      final repo = repositories[link.alias];
      if (repo != null && _slotMatchesContract(slot, repo)) return repo;
    }
    if (pageLinks.isNotEmpty) {
      return repositories[pageLinks.first.alias];
    }
    return null;
  }

  static List<String> _flattenObjectFieldPaths(BusinessObjectSpec obj) {
    final paths = <String>[];
    void walk(List<BusinessAttribute> attrs, String prefix) {
      for (final attr in attrs) {
        final path = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
        if (attr.type == BusinessAttributeType.object &&
            attr.children.isNotEmpty) {
          walk(attr.children, path);
        } else {
          paths.add(path);
        }
      }
    }

    walk(obj.attributes, '');
    return paths;
  }

  static String _uniqueAlias(String raw, Set<String> used) {
    var clean = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9_]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    if (clean.isEmpty || RegExp(r'^[0-9]').hasMatch(clean)) {
      clean = 'repo_$clean';
    }
    if (clean.length > repositoryIdMaxLength) {
      clean = clean
          .substring(0, repositoryIdMaxLength)
          .replaceAll(RegExp(r'_+$'), '');
      if (clean.isEmpty) clean = 'repo';
    }
    var candidate = clean;
    var suffix = 2;
    while (!used.add(candidate)) {
      final suffixStr = '_$suffix';
      final maxStem = repositoryIdMaxLength - suffixStr.length;
      final rawStem =
          clean.length > maxStem ? clean.substring(0, maxStem) : clean;
      final stem = rawStem.replaceAll(RegExp(r'_+$'), '');
      candidate = '${stem.isEmpty ? 'repo' : stem}$suffixStr';
      suffix++;
    }
    return candidate;
  }

  static String _slugifyForBridge(String input, {required String fallback}) {
    final slug = SpecStorageSlug.slugify(
      input,
      fallback: fallback,
      separator: '-',
      maxLength: 60,
    ).toLowerCase();
    return isValidSpecBridgeSlug(slug) ? slug : fallback;
  }

  static String _uniqueSlug(String base, Set<String> used) {
    var candidate = base;
    var suffix = 2;
    while (!used.add(candidate.toLowerCase())) {
      candidate = '$base-$suffix';
      suffix++;
    }
    return candidate;
  }

  static String _uniquePageId(String base, Set<String> used) {
    var candidate = base;
    var suffix = 2;
    while (!used.add(candidate)) {
      candidate = '${base}_$suffix';
      suffix++;
    }
    return candidate;
  }

  static Map<String, Object?> _rekeyCollectionInSchema(
    Map<String, Object?> schema, {
    required String oldKey,
    required String newKey,
  }) {
    if (oldKey == newKey) return schema;
    final copy = Map<String, Object?>.from(schema);
    if (copy['required'] is List) {
      copy['required'] = [
        for (final item in copy['required'] as List)
          item == oldKey ? newKey : item,
      ];
    }
    if (copy['properties'] is Map) {
      final props = Map<String, Object?>.from(copy['properties'] as Map);
      if (props.containsKey(oldKey)) {
        props[newKey] = props.remove(oldKey);
      }
      copy['properties'] = props;
    }
    return copy;
  }

  static Map<String, Object?> _rekeyCollectionInSeed(
    Map<String, Object?> seed, {
    required String oldKey,
    required String newKey,
  }) {
    if (oldKey == newKey) return seed;
    final copy = Map<String, Object?>.from(seed);
    if (copy.containsKey(oldKey)) {
      copy[newKey] = copy.remove(oldKey);
    }
    return copy;
  }

  static String _buildPageSpecMarkdown({
    required FunctionalDomain domain,
    required FrontendScreenDesignSpec screen,
    required String routePath,
    required EditorPageType pageType,
    required String? shellId,
    required List<SpecBridgePageRepositoryLink> repoLinks,
    required Map<String, SpecBridgeRepositorySpec> repositories,
    required List<SpecBridgePageSlot> slots,
    required List<SpecBridgePageFormField> formFields,
    required List<SpecBridgePageRule> rules,
    required List<String> guardSummaries,
    required String notesForDesigner,
    required List<String> mockupRelativePaths,
  }) {
    final buf = StringBuffer()
      ..writeln(
        '# ${screen.code.isNotEmpty ? '${screen.code} — ' : ''}${screen.name}',
      )
      ..writeln()
      ..writeln(
        '- **Domaine** : ${domain.name} (`${domain.domainCode}`) · **Écran** : `${screen.technicalName}` (v${screen.version})',
      )
      ..writeln(
        '- **Route** : `$routePath` · **Type** : `${pageType.name}` · **Pattern spatial** : `${screen.pattern.name}` (${screen.pattern.label})${shellId != null ? ' · **Shell** : `$shellId`' : ''}',
      );
    if (screen.figmaRef != null && screen.figmaRef!.url.isNotEmpty) {
      buf.writeln('- **Figma** : ${screen.figmaRef!.url}');
    }
    buf.writeln();

    buf.writeln('## Repositories JSON & Liaisons de données');
    if (repoLinks.isEmpty) {
      buf
        ..writeln(
          '_Aucun objet métier lié pour l’instant. Lie des contrats dans SuperSpecForge › Construire › Application no code._',
        )
        ..writeln();
    } else {
      for (final link in repoLinks) {
        final repo = repositories[link.alias];
        buf.writeln(
          '### `${link.alias}` [${link.role.label}] — ${repo?.title ?? link.contractName}',
        );
        buf
          ..writeln(
            '- **Collection** : `${link.alias}.${link.collectionKey}`',
          )
          ..writeln(
            '- **Liaison ligne / Maître-Détail** : `${link.alias}.${link.collectionKey}[?].<attribut>`',
          );
        if (repo != null && repo.fieldPaths.isNotEmpty) {
          final fieldsPreview = repo.fieldPaths
              .take(24)
              .map((f) => '`$f`')
              .join(', ');
          buf.writeln('- **Champs du schéma** : $fieldsPreview');
        }
        buf.writeln();
      }
    }

    if (slots.isNotEmpty) {
      buf.writeln('## Zones & Slots (`SuperLayout`)');
      for (final slot in slots) {
        final extras = <String>[
          'zone `${slot.zone}`',
          if (slot.componentName.isNotEmpty)
            'composant `${slot.componentName}`',
          if (slot.linkedRepoAlias.isNotEmpty)
            'repo `${slot.linkedRepoAlias}`',
          if (slot.boundContractName.isNotEmpty)
            'contrat `${slot.boundContractName}`',
          if (slot.testKey.isNotEmpty) 'testKey `${slot.testKey}`',
        ];
        final notes = slot.notes.isNotEmpty ? ' — ${slot.notes}' : '';
        buf.writeln('- **${slot.title}** (${extras.join(' · ')})$notes');
      }
      buf.writeln();
    }

    if (formFields.isNotEmpty) {
      buf.writeln('## Champs de formulaire & Validations');
      for (final field in formFields) {
        final meta = <String>[
          field.controlType,
          if (field.required) 'requis' else 'optionnel',
          if (field.linkedValueObjectName.isNotEmpty)
            'VO `${field.linkedValueObjectName}`',
          if (field.linkedRuleCode.isNotEmpty) 'règle `${field.linkedRuleCode}`',
        ];
        final validation = field.validationRule.isNotEmpty
            ? ' — ${field.validationRule}'
            : '';
        buf.writeln(
          '- **${field.label}** (`${field.name}`, ${meta.join(', ')})$validation',
        );
      }
      buf.writeln();
    }

    if (rules.isNotEmpty) {
      buf.writeln('## Règles de gestion (`RG-xxx`)');
      for (final r in rules) {
        final clauses = <String>[
          if (r.condition.isNotEmpty) 'Si : ${r.condition}',
          if (r.effect.isNotEmpty) 'Alors : ${r.effect}',
          if (r.errorMessage.isNotEmpty) 'Erreur : « ${r.errorMessage} »',
        ];
        buf.writeln(
          '- **${r.code.isNotEmpty ? '${r.code} — ' : ''}${r.title}**${r.category.isNotEmpty ? ' [${r.category}]' : ''}${clauses.isNotEmpty ? ' : ${clauses.join(' · ')}' : ''}',
        );
      }
      buf.writeln();
    }

    if (guardSummaries.isNotEmpty) {
      buf.writeln('## Guards de navigation');
      for (final g in guardSummaries) {
        buf.writeln('- $g');
      }
      buf.writeln();
    }

    final statesParts = <String>[
      if (screen.loadingState.isNotEmpty)
        '- **Chargement** : ${screen.loadingState}',
      if (screen.emptyState.isNotEmpty) '- **État vide** : ${screen.emptyState}',
      if (screen.errorState.isNotEmpty) '- **Erreur** : ${screen.errorState}',
      if (screen.responsiveNotes.isNotEmpty)
        '- **Responsive** : ${screen.responsiveNotes}',
    ];
    if (statesParts.isNotEmpty) {
      buf.writeln('## États UX & Responsive');
      for (final line in statesParts) {
        buf.writeln(line);
      }
      buf.writeln();
    }

    if (mockupRelativePaths.isNotEmpty) {
      buf.writeln('## Maquettes attachées');
      for (final m in mockupRelativePaths) {
        buf.writeln('- `$m`');
      }
      buf.writeln();
    }

    if (notesForDesigner.trim().isNotEmpty) {
      buf
        ..writeln('## Notes complémentaires pour SuperDesigner')
        ..writeln(notesForDesigner.trim())
        ..writeln();
    }

    return '${buf.toString().trimRight()}\n';
  }

  /// Génère un squelette [EditorPageAppearanceSlice] propre et validé pour [screen].
  static EditorPageAppearanceSlice _buildInitialPageSlice({
    required String pageId,
    required bool isRootRoute,
    required FrontendScreenDesignSpec screen,
    required List<SpecBridgePageRepositoryLink> repoLinks,
    required Map<String, SpecBridgeRepositorySpec> repositories,
    required Map<String, FrontNoCodeContractCandidate> candidatesById,
    required List<String> contractIds,
    required FrontendDesignTokensSpec tokens,
  }) {
    final prefix = _slugifyForBridge(
      isRootRoute ? 'home_${screen.technicalName}' : pageId,
      fallback: 'page',
    ).replaceAll('-', '_');
    final rootLayoutId = isRootRoute ? 'mainLayout' : pageId;

    final styles = <String, ContainerStyle>{};
    final components = <String, ComponentConfig>{};
    final behaviors = <String, List<ComponentBehavior>>{};
    final usages = <String, ComponentUsage>{};

    final primaryLink = repoLinks.isEmpty ? null : repoLinks.first;
    final primaryRepo = primaryLink != null
        ? repositories[primaryLink.alias]
        : null;
    final primaryCandidate = contractIds.isNotEmpty
        ? candidatesById[contractIds.first]
        : null;

    final headerId = '${prefix}_header';
    final titleId = '${prefix}_title';
    final subtitleId = '${prefix}_subtitle';

    styles[headerId] = const ContainerStyle(
      color: ThemeColor(ThemeColorRole.surfaceContainerLow),
      paddingInsets: Quad(14, 20, 14, 20),
      radius: 12,
    );
    components[titleId] = SuperValueConfig(
      initialText: screen.name,
      fontSize: 20,
      fontWeight: FontWeight.w700,
    );
    components[subtitleId] = SuperValueConfig(
      initialText:
          '${screen.routePath.isEmpty ? '/' : screen.routePath} · ${screen.pattern.label}',
      fontSize: 12,
      color: const ThemeColor(ThemeColorRole.onSurfaceVariant),
    );
    components[headerId] = SuperLayoutConfig(
      autoSides: const <SuperLayoutZone>{},
      zoneAxes: const <SuperLayoutZone, Axis>{
        SuperLayoutZone.center: Axis.vertical,
      },
      zoneFlows: const <SuperLayoutZone, ZoneFlowConfig>{
        SuperLayoutZone.center: ZoneFlowConfig(
          spacing: 4,
          crossAxisAlignment: CrossAxisAlignment.start,
          expandSlots: false,
        ),
      },
      placements: <SuperLayoutZone, List<String>>{
        SuperLayoutZone.center: <String>[titleId, subtitleId],
      },
      slotTypes: <String, String>{
        titleId: 'registry:Value',
        subtitleId: 'registry:Value',
      },
      slotLabels: <String, String>{
        titleId: 'Titre de page',
        subtitleId: 'Sous-titre',
      },
    );

    final centerSlots = <String>[];
    final centerSlotTypes = <String, String>{};
    final centerSlotLabels = <String, String>{};
    final westSlots = <String>[];
    final westSlotTypes = <String, String>{};
    final westSlotLabels = <String, String>{};

    final fields = primaryRepo?.fieldPaths.take(6).toList() ?? const <String>[];
    final isMasterDetail =
        screen.pattern == UxScreenPattern.masterDetail &&
        primaryLink != null &&
        fields.isNotEmpty;
    final isTable =
        screen.pattern == UxScreenPattern.tableExplorer &&
        primaryLink != null &&
        fields.isNotEmpty;

    if (isMasterDetail) {
      final listId = '${prefix}_list';
      final listTitleId = '${prefix}_list_title';
      final detailCardId = '${prefix}_detail_card';
      final detailFieldIds = <String>[];
      final detailTypes = <String, String>{};
      final detailLabels = <String, String>{};

      components[listTitleId] = SuperValueConfig(
        label: _humanizeField(fields.first),
        binding: JsonTextBinding(
          repositoryId: primaryLink.alias,
          path: '${primaryLink.collectionKey}[?].${fields.first}',
        ),
        fontWeight: FontWeight.w600,
      );
      components[listId] = SuperListViewConfig(
        binding: JsonTextBinding(
          repositoryId: primaryLink.alias,
          path: primaryLink.collectionKey,
        ),
        itemExtent: 56,
        allowAdd: true,
        allowRemove: true,
        template: SuperLayoutConfig(
          autoSides: const <SuperLayoutZone>{},
          zoneFlows: const <SuperLayoutZone, ZoneFlowConfig>{
            SuperLayoutZone.center: ZoneFlowConfig(
              expandSlots: false,
              spacing: 4,
            ),
          },
          placements: <SuperLayoutZone, List<String>>{
            SuperLayoutZone.center: <String>[listTitleId],
          },
          slotTypes: <String, String>{listTitleId: 'registry:Value'},
          slotLabels: <String, String>{
            listTitleId: _humanizeField(fields.first),
          },
        ),
      );
      westSlots.add(listId);
      westSlotTypes[listId] = 'registry:ListView';
      westSlotLabels[listId] = 'Liste ${primaryRepo?.title ?? screen.name}';

      for (var fIdx = 0; fIdx < fields.length; fIdx++) {
        final fieldPath = fields[fIdx];
        final fieldId = '${prefix}_field_$fIdx';
        final attr = primaryCandidate?.object.attributes
            .where((a) => a.name == fieldPath)
            .firstOrNull;
        components[fieldId] = SuperValueConfig(
          label: attr != null
              ? _humanizeField(fieldPath)
              : _humanizeField(fieldPath),
          mode: SuperValueMode.input,
          binding: JsonTextBinding(
            repositoryId: primaryLink.alias,
            path: '${primaryLink.collectionKey}[?].$fieldPath',
          ),
        );
        detailFieldIds.add(fieldId);
        detailTypes[fieldId] = 'registry:Value';
        detailLabels[fieldId] = _humanizeField(fieldPath);
      }

      styles[detailCardId] = ContainerStyle(
        color: const ThemeColor(ThemeColorRole.surfaceContainerLowest),
        paddingInsets: const Quad(20, 20, 20, 20),
        radius: tokens.borderRadiusPx.clamp(4.0, 24.0),
      );
      components[detailCardId] = SuperLayoutConfig(
        autoSides: const <SuperLayoutZone>{},
        zoneAxes: const <SuperLayoutZone, Axis>{
          SuperLayoutZone.center: Axis.vertical,
        },
        zoneFlows: const <SuperLayoutZone, ZoneFlowConfig>{
          SuperLayoutZone.center: ZoneFlowConfig(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            expandSlots: false,
          ),
        },
        placements: <SuperLayoutZone, List<String>>{
          SuperLayoutZone.center: detailFieldIds,
        },
        slotTypes: detailTypes,
        slotLabels: detailLabels,
      );
      centerSlots.add(detailCardId);
      centerSlotTypes[detailCardId] = 'registry:IterableContent';
      centerSlotLabels[detailCardId] =
          'Fiche ${primaryRepo?.title ?? screen.name}';
    } else if (isTable) {
      final tableId = '${prefix}_table';
      final cols = <SuperTableColumnConfig>[];
      final cellPlacements = <String, List<String>>{};
      final cellTypes = <String, String>{};
      final cellLabels = <String, String>{};
      for (var cIdx = 0; cIdx < fields.length; cIdx++) {
        final fieldPath = fields[cIdx];
        final colId = 'col_$cIdx';
        final cellId = '${prefix}_cell_$cIdx';
        cols.add(
          SuperTableColumnConfig(
            id: colId,
            title: _humanizeField(fieldPath),
            width: 160,
            fillPercent: cIdx == 0 ? 100 : 0,
          ),
        );
        components[cellId] = SuperValueConfig(
          binding: JsonTextBinding(
            repositoryId: primaryLink.alias,
            path: '${primaryLink.collectionKey}[?].$fieldPath',
          ),
        );
        cellPlacements[SuperTableConfig.cellZoneFor(colId)] = <String>[cellId];
        cellTypes[cellId] = 'registry:Value';
        cellLabels[cellId] = _humanizeField(fieldPath);
      }
      components[tableId] = SuperTableConfig(
        binding: JsonTextBinding(
          repositoryId: primaryLink.alias,
          path: primaryLink.collectionKey,
        ),
        columns: cols,
        placements: cellPlacements,
        rowHeight: 40,
        allowAdd: true,
        allowRemove: true,
        slotTypes: cellTypes,
        slotLabels: cellLabels,
      );
      centerSlots.add(tableId);
      centerSlotTypes[tableId] = 'registry:Table';
      centerSlotLabels[tableId] = 'Tableau ${primaryRepo?.title ?? screen.name}';
    } else {
      // Formulaire ou vue générique : champs du formulaire ou du repo principal
      final formCardId = '${prefix}_content_card';
      final childIds = <String>[];
      final childTypes = <String, String>{};
      final childLabels = <String, String>{};

      if (screen.formFields.isNotEmpty) {
        for (var i = 0; i < screen.formFields.length; i++) {
          final f = screen.formFields[i];
          final fid = '${prefix}_input_$i';
          components[fid] = SuperValueConfig(
            label: f.label,
            mode: SuperValueMode.input,
            binding: primaryLink != null
                ? JsonTextBinding(
                    repositoryId: primaryLink.alias,
                    path: '${primaryLink.collectionKey}[?].${f.name}',
                  )
                : null,
          );
          childIds.add(fid);
          childTypes[fid] = 'registry:Value';
          childLabels[fid] = f.label;
        }
      } else if (primaryLink != null && fields.isNotEmpty) {
        for (var i = 0; i < fields.length; i++) {
          final fieldPath = fields[i];
          final fid = '${prefix}_val_$i';
          components[fid] = SuperValueConfig(
            label: _humanizeField(fieldPath),
            mode: SuperValueMode.input,
            binding: JsonTextBinding(
              repositoryId: primaryLink.alias,
              path: '${primaryLink.collectionKey}[?].$fieldPath',
            ),
          );
          childIds.add(fid);
          childTypes[fid] = 'registry:Value';
          childLabels[fid] = _humanizeField(fieldPath);
        }
      } else {
        final placeholderId = '${prefix}_placeholder';
        components[placeholderId] = SuperValueConfig(
          initialText:
              'Squelette initial de « ${screen.name} » — ouvre Vibe IA pour construire cette page depuis sa spec.',
        );
        childIds.add(placeholderId);
        childTypes[placeholderId] = 'registry:Value';
        childLabels[placeholderId] = 'Description';
      }

      styles[formCardId] = ContainerStyle(
        color: const ThemeColor(ThemeColorRole.surfaceContainerLowest),
        paddingInsets: const Quad(20, 20, 20, 20),
        radius: tokens.borderRadiusPx.clamp(4.0, 24.0),
      );
      components[formCardId] = SuperLayoutConfig(
        autoSides: const <SuperLayoutZone>{},
        zoneAxes: const <SuperLayoutZone, Axis>{
          SuperLayoutZone.center: Axis.vertical,
        },
        zoneFlows: const <SuperLayoutZone, ZoneFlowConfig>{
          SuperLayoutZone.center: ZoneFlowConfig(
            spacing: 12,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            expandSlots: false,
          ),
        },
        placements: <SuperLayoutZone, List<String>>{
          SuperLayoutZone.center: childIds,
        },
        slotTypes: childTypes,
        slotLabels: childLabels,
      );
      centerSlots.add(formCardId);
      centerSlotTypes[formCardId] = 'registry:IterableContent';
      centerSlotLabels[formCardId] = screen.name;
    }

    components[rootLayoutId] = SuperLayoutConfig(
      north: true,
      west: westSlots.isNotEmpty,
      northSize: 78,
      westSize: westSlots.isNotEmpty ? 300 : 240,
      nw: westSlots.isNotEmpty ? CornerMerge.row : CornerMerge.none,
      autoSides: const <SuperLayoutZone>{},
      zoneAxes: const <SuperLayoutZone, Axis>{
        SuperLayoutZone.north: Axis.vertical,
        SuperLayoutZone.west: Axis.vertical,
        SuperLayoutZone.center: Axis.vertical,
      },
      zoneFlows: <SuperLayoutZone, ZoneFlowConfig>{
        SuperLayoutZone.north: const ZoneFlowConfig(
          paddingInsets: EdgeInsets.fromLTRB(16, 12, 16, 4),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          expandSlots: false,
        ),
        if (westSlots.isNotEmpty)
          SuperLayoutZone.west: const ZoneFlowConfig(
            paddingInsets: EdgeInsets.fromLTRB(16, 8, 8, 16),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            expandSlots: true,
          ),
        SuperLayoutZone.center: ZoneFlowConfig(
          spacing: 16,
          paddingInsets: const EdgeInsets.all(16),
          mainAxisAlignment: MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          scrollable: !isTable,
          expandSlots: isTable,
        ),
      },
      placements: <SuperLayoutZone, List<String>>{
        SuperLayoutZone.north: <String>[headerId],
        if (westSlots.isNotEmpty) SuperLayoutZone.west: westSlots,
        SuperLayoutZone.center: centerSlots,
      },
      slotTypes: <String, String>{
        headerId: 'registry:IterableContent',
        ...westSlotTypes,
        ...centerSlotTypes,
      },
      slotLabels: <String, String>{
        headerId: 'En-tête',
        ...westSlotLabels,
        ...centerSlotLabels,
      },
    );

    final slice = EditorPageAppearanceSlice(
      styles: styles,
      components: components,
      behaviors: behaviors,
      usages: usages,
    );

    // Validation round-trip codec pour garantir qu'aucun layout corrompu n'est exporté.
    const codec = AppearanceCodec();
    final encoded = SpecBridgePageSpec.encodeSlice(slice, codec: codec);
    SpecBridgePageSpec.decodeSlice(encoded, codec: codec);
    return slice;
  }

  static String _humanizeField(String raw) {
    final leaf = raw.contains('.') ? raw.split('.').last : raw;
    final spaced = leaf
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .trim();
    if (spaced.isEmpty) return raw;
    return '${spaced[0].toUpperCase()}${spaced.substring(1)}';
  }

  /// Traduit les [FrontendRouteGuardSpec] et routes associées en un
  /// [AppStateMachineCatalog] standard (XState v5 JSON + [RouteGuardBinding]).
  static AppStateMachineCatalog _buildStateMachinesFromNavigationGuards({
    required List<FrontendRouteGuardSpec> guards,
    required List<FrontendRouteSpec> routes,
  }) {
    if (guards.isEmpty) return const AppStateMachineCatalog.empty();
    final routePathById = <String, String>{
      for (final route in routes)
        if (route.id.trim().isNotEmpty && route.path.trim().isNotEmpty)
          route.id: route.path.trim(),
    };

    final machines = <String, StateMachineConfig>{};
    final routeGuards = <RouteGuardBinding>[];

    for (final guard in guards) {
      final matchingRoutes = routes
          .where((r) => r.guardIds.contains(guard.id) && r.path.trim().isNotEmpty)
          .map((r) => r.path.trim())
          .toList(growable: false);
      final targetPatterns = matchingRoutes.isEmpty
          ? const <String>['*']
          : matchingRoutes;
      final redirectPath = routePathById[guard.redirectRouteId];

      final String machineId;
      final RouteGuardPhase phase;
      final String? triggerEvent;
      final List<String> allowStates;
      final List<String> denyStates;
      final List<String> redirectStates;

      switch (guard.kind) {
        case FrontendGuardKind.unsavedChanges:
          machineId = 'formExitGuard';
          machines.putIfAbsent(
            machineId,
            () => StateMachineTemplates.unsavedFormExitGuard(customId: machineId),
          );
          phase = RouteGuardPhase.canDeactivate;
          triggerEvent = 'ATTEMPT_LEAVE';
          allowStates = const <String>['clean', 'leaving'];
          denyStates = const <String>['dirty'];
          redirectStates = const <String>[];
        case FrontendGuardKind.precondition:
        case FrontendGuardKind.featureFlag:
          machineId = 'dataHydration';
          machines.putIfAbsent(
            machineId,
            () => StateMachineTemplates.postNavigationHydration(
              customId: machineId,
            ),
          );
          phase = RouteGuardPhase.resolve;
          triggerEvent = null;
          allowStates = const <String>['ready'];
          denyStates = const <String>['error'];
          redirectStates = const <String>[];
        case FrontendGuardKind.guestOnly:
          machineId = 'authFlow';
          machines.putIfAbsent(
            machineId,
            () => StateMachineTemplates.blockingAuthFlow(customId: machineId),
          );
          phase = RouteGuardPhase.canActivate;
          triggerEvent = null;
          allowStates = const <String>['idle', 'auth_error', 'timed_out'];
          denyStates = const <String>[];
          redirectStates = const <String>['authenticated'];
        case FrontendGuardKind.authentication:
        case FrontendGuardKind.rbacPermission:
          machineId = 'authFlow';
          machines.putIfAbsent(
            machineId,
            () => StateMachineTemplates.blockingAuthFlow(customId: machineId),
          );
          phase = RouteGuardPhase.canActivate;
          triggerEvent = null;
          allowStates = const <String>['authenticated'];
          denyStates = const <String>[];
          redirectStates = const <String>[
            'idle',
            'auth_error',
            'context_error',
            'timed_out',
          ];
      }

      final fallback =
          guard.failureAction == FrontendGuardFailureAction.redirect &&
              (redirectPath != null && redirectPath.isNotEmpty)
          ? RouteGuardDecision.redirect
          : RouteGuardDecision.deny;

      for (var i = 0; i < targetPatterns.length; i++) {
        final suffix = targetPatterns.length == 1 ? '' : '_$i';
        routeGuards.add(
          RouteGuardBinding(
            id: 'spec_guard_${guard.id}$suffix',
            name: guard.name.isEmpty ? guard.technicalName : guard.name,
            description: guard.description,
            routePattern: targetPatterns[i],
            phase: phase,
            machineId: machineId,
            triggerEvent: triggerEvent,
            allowStates: allowStates,
            denyStates: denyStates,
            redirectStates: fallback == RouteGuardDecision.redirect
                ? redirectStates
                : const <String>[],
            redirectPath: fallback == RouteGuardDecision.redirect
                ? (redirectPath ?? '/login')
                : null,
            appendReturnUrl: guard.preserveRedirectParam,
            fallbackDecision: fallback,
          ),
        );
      }
    }

    return AppStateMachineCatalog(
      machines: machines,
      routeGuards: routeGuards,
    );
  }
}
