/// Service d'agrégation multi-features et de routage d'écriture pour le Wizard UX
/// ([UxWorkspaceScopeMode], [UxFeatureOwnerInfo], [UxProjectOwnershipMap],
/// [UxProjectAggregator]).
///
/// Permet au Wizard UX de fonctionner selon deux portées complémentaires :
/// - [UxWorkspaceScopeMode.activeFeature] : affiche, audite, exporte et prévisualise
///   uniquement les livrables de la **feature active** (`FEAT` sélectionnée dans l'`AppBar`) ;
/// - [UxWorkspaceScopeMode.wholeProject] : consolide sans collision les parcours,
///   la navigation, les écrans, les documents A4 et le modèle métier de toutes les
///   features non archivées du projet, tout en routant les modifications d'éléments
///   existants vers leur feature propriétaire et les créations vers la feature active.
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/event_storming_spec.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_vision.dart';
import '../models/ux/ux_coherence_issue.dart';
import '../models/ux/ux_document_spec.dart';
import '../models/ux/ux_forge_spec.dart';
import '../models/ux/ux_journey_spec.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import '../models/ux/ux_shell_spec.dart';
import 'spec_storage_slug.dart';

/// Portée d'affichage et d'exploitation sélectionnée dans le Wizard UX.
enum UxWorkspaceScopeMode {
  /// Cible uniquement la feature active sélectionnée dans l'AppBar (`FEAT-xx`).
  activeFeature('FEAT en cours'),

  /// Consolide l'ensemble des features non archivées du projet.
  wholeProject('Tout le projet');

  /// Construit un mode de portée UX.
  const UxWorkspaceScopeMode(this.label);

  /// Libellé court affiché dans l'interface.
  final String label;
}

/// Identité synthétique de la feature propriétaire d'un livrable UX.
@immutable
class UxFeatureOwnerInfo {
  /// Construit un descripteur d'appartenance à une feature.
  const UxFeatureOwnerInfo({
    required this.initiativeId,
    required this.initiativeCode,
    required this.initiativeName,
    required this.featureId,
    required this.featureCode,
    required this.featureName,
    required this.originalItemId,
    this.originalRoutePath,
  });

  /// Crée un descripteur depuis [initiative] et [feature] pour [originalItemId].
  factory UxFeatureOwnerInfo.fromFeature({
    required SpecInitiative initiative,
    required SpecFeatureSpec feature,
    required String originalItemId,
    String? originalRoutePath,
  }) => UxFeatureOwnerInfo(
    initiativeId: initiative.id,
    initiativeCode: initiative.code,
    initiativeName: initiative.name,
    featureId: feature.id,
    featureCode: feature.code,
    featureName: feature.name,
    originalItemId: originalItemId,
    originalRoutePath: originalRoutePath,
  );

  /// Identifiant de l'initiative parente.
  final String initiativeId;

  /// Code court de l'initiative parente (ex. `INIT-01`).
  final String initiativeCode;

  /// Nom de l'initiative parente.
  final String initiativeName;

  /// Identifiant de la feature propriétaire.
  final String featureId;

  /// Code court de la feature propriétaire (ex. `FEAT-02`).
  final String featureCode;

  /// Nom fonctionnel de la feature propriétaire.
  final String featureName;

  /// Identifiant original de l'élément dans sa feature propriétaire.
  final String originalItemId;

  /// Chemin original éventuel si une route non modale a été désambiguïsée en projection.
  final String? originalRoutePath;

  /// Badge compact affiché sur les tuiles (ex. `FEAT-02`).
  String get badgeLabel =>
      featureCode.trim().isNotEmpty ? featureCode.trim() : featureName.trim();

  /// Libellé complet lisible (ex. `FEAT-02 — Facturation clients`).
  String get displayLabel => featureCode.trim().isNotEmpty
      ? '${featureCode.trim()} — $featureName'
      : featureName;
}

/// Table d'appartenance des éléments UX consolidés vers leur feature d'origine.
@immutable
class UxProjectOwnershipMap {
  /// Construit la carte d'appartenance UX.
  UxProjectOwnershipMap({
    Map<String, UxFeatureOwnerInfo> journeys =
        const <String, UxFeatureOwnerInfo>{},
    Map<String, UxFeatureOwnerInfo> routes =
        const <String, UxFeatureOwnerInfo>{},
    Map<String, UxFeatureOwnerInfo> screens =
        const <String, UxFeatureOwnerInfo>{},
    Map<String, UxFeatureOwnerInfo> documents =
        const <String, UxFeatureOwnerInfo>{},
  }) : journeys = Map<String, UxFeatureOwnerInfo>.unmodifiable(journeys),
       routes = Map<String, UxFeatureOwnerInfo>.unmodifiable(routes),
       screens = Map<String, UxFeatureOwnerInfo>.unmodifiable(screens),
       documents = Map<String, UxFeatureOwnerInfo>.unmodifiable(documents);

  /// Carte vide.
  static final UxProjectOwnershipMap empty = UxProjectOwnershipMap();

  /// Propriétaire par identifiant projeté de parcours (`journey.id`).
  final Map<String, UxFeatureOwnerInfo> journeys;

  /// Propriétaire par identifiant projeté de route (`route.id`).
  final Map<String, UxFeatureOwnerInfo> routes;

  /// Propriétaire par identifiant projeté d'écran (`screen.id`).
  final Map<String, UxFeatureOwnerInfo> screens;

  /// Propriétaire par identifiant projeté de document (`document.id`).
  final Map<String, UxFeatureOwnerInfo> documents;

  /// Retourne le propriétaire du parcours [journeyId], ou `null`.
  UxFeatureOwnerInfo? ownerOfJourney(String journeyId) => journeys[journeyId];

  /// Retourne le propriétaire de la route [routeId], ou `null`.
  UxFeatureOwnerInfo? ownerOfRoute(String routeId) => routes[routeId];

  /// Retourne le propriétaire de l'écran [screenId], ou `null`.
  UxFeatureOwnerInfo? ownerOfScreen(String screenId) => screens[screenId];

  /// Retourne le propriétaire du document [documentId], ou `null`.
  UxFeatureOwnerInfo? ownerOfDocument(String documentId) =>
      documents[documentId];
}

/// Compteurs synthétiques des éléments UX présents dans les features sœurs.
@immutable
class UxSiblingFeaturesCounts {
  /// Construit un résumé chiffré des éléments UX hors feature active.
  const UxSiblingFeaturesCounts({
    this.siblingFeatureCount = 0,
    this.journeyCount = 0,
    this.routeCount = 0,
    this.screenCount = 0,
    this.documentCount = 0,
  });

  /// Nombre de features sœurs non archivées dans le projet.
  final int siblingFeatureCount;

  /// Nombre total de parcours dans les features sœurs.
  final int journeyCount;

  /// Nombre total de routes dans les features sœurs.
  final int routeCount;

  /// Nombre total d'écrans dans les features sœurs.
  final int screenCount;

  /// Nombre total de documents dans les features sœurs.
  final int documentCount;

  /// Vrai si au moins un livrable UX existe dans une autre feature du projet.
  bool get hasAnyUxContent =>
      journeyCount > 0 ||
      routeCount > 0 ||
      screenCount > 0 ||
      documentCount > 0;
}

/// Résultat complet d'une projection UX à l'échelle de tout le projet.
@immutable
class UxWholeProjectProjectionResult {
  /// Construit le résultat immuable de projection consolidée.
  const UxWholeProjectProjectionResult({
    required this.projectedProject,
    required this.ownershipMap,
  });

  /// Projet synthétique consolidant toutes les features non archivées.
  final SpecForgeProject projectedProject;

  /// Table de correspondance vers les features propriétaires d'origine.
  final UxProjectOwnershipMap ownershipMap;
}

/// Agrégateur pur et routeur de mises à jour inter-features pour le Wizard UX.
abstract final class UxProjectAggregator {
  /// Liste ordonnée des couples `(initiative, feature)` retenus dans la vue projet
  /// (toutes les features non archivées, plus toujours la feature active courante).
  static List<(SpecInitiative, SpecFeatureSpec)> scopedFeatures(
    SpecForgeProject project,
  ) {
    final entries = <(SpecInitiative, SpecFeatureSpec)>[];
    for (final initiative in project.initiatives) {
      for (final feature in initiative.features) {
        final isActive = feature.id == project.activeFeatureId;
        final isArchived =
            initiative.status == SpecPortfolioStatus.archived ||
            feature.status == SpecPortfolioStatus.archived;
        if (isActive || !isArchived) {
          entries.add((initiative, feature));
        }
      }
    }
    if (entries.isEmpty) {
      entries.add((project.activeInitiative, project.activeFeature));
    }
    return entries;
  }

  /// Calcule les compteurs d'éléments UX présents dans les features sœurs (hors feature active).
  static UxSiblingFeaturesCounts countSiblingUxItems(SpecForgeProject project) {
    var featCount = 0;
    var journeys = 0;
    var routes = 0;
    var screens = 0;
    var documents = 0;
    for (final (_, feature) in scopedFeatures(project)) {
      if (feature.id == project.activeFeatureId) continue;
      featCount++;
      journeys += feature.uxSpec.journeys.length;
      routes += feature.uxSpec.navigation.routes.length;
      screens += feature.uxSpec.screens.length;
      documents += feature.uxSpec.documents.length;
    }
    return UxSiblingFeaturesCounts(
      siblingFeatureCount: featCount,
      journeyCount: journeys,
      routeCount: routes,
      screenCount: screens,
      documentCount: documents,
    );
  }

  /// Résout le projet effectif à exposer au Wizard UX selon [mode].
  static SpecForgeProject resolveEffectiveProject(
    SpecForgeProject project,
    UxWorkspaceScopeMode mode,
  ) {
    if (mode == UxWorkspaceScopeMode.activeFeature ||
        project.totalFeatureCount <= 1) {
      return project;
    }
    return buildWholeProjectProjectionWithOwnership(project).projectedProject;
  }

  /// Construit la carte d'appartenance UX pour [project] selon [mode].
  static UxProjectOwnershipMap buildOwnershipMap(
    SpecForgeProject project, {
    UxWorkspaceScopeMode mode = UxWorkspaceScopeMode.wholeProject,
  }) {
    if (mode == UxWorkspaceScopeMode.activeFeature ||
        project.totalFeatureCount <= 1) {
      final init = project.activeInitiative;
      final feat = project.activeFeature;
      return UxProjectOwnershipMap(
        journeys: <String, UxFeatureOwnerInfo>{
          for (final j in feat.uxSpec.journeys)
            j.id: UxFeatureOwnerInfo.fromFeature(
              initiative: init,
              feature: feat,
              originalItemId: j.id,
            ),
        },
        routes: <String, UxFeatureOwnerInfo>{
          for (final r in feat.uxSpec.navigation.routes)
            r.id: UxFeatureOwnerInfo.fromFeature(
              initiative: init,
              feature: feat,
              originalItemId: r.id,
              originalRoutePath: r.path,
            ),
        },
        screens: <String, UxFeatureOwnerInfo>{
          for (final s in feat.uxSpec.screens)
            s.id: UxFeatureOwnerInfo.fromFeature(
              initiative: init,
              feature: feat,
              originalItemId: s.id,
            ),
        },
        documents: <String, UxFeatureOwnerInfo>{
          for (final d in feat.uxSpec.documents)
            d.id: UxFeatureOwnerInfo.fromFeature(
              initiative: init,
              feature: feat,
              originalItemId: d.id,
            ),
        },
      );
    }
    return buildWholeProjectProjectionWithOwnership(project).ownershipMap;
  }

  /// Construit une projection consolidée `SpecForgeProject` à l'échelle de tout le projet.
  static SpecForgeProject buildWholeProjectProjection(
    SpecForgeProject project,
  ) => buildWholeProjectProjectionWithOwnership(project).projectedProject;

  /// Construit conjointement la projection consolidée et sa [UxProjectOwnershipMap].
  static UxWholeProjectProjectionResult
  buildWholeProjectProjectionWithOwnership(SpecForgeProject project) {
    final entries = scopedFeatures(project);
    if (entries.length <= 1) {
      return UxWholeProjectProjectionResult(
        projectedProject: project,
        ownershipMap: buildOwnershipMap(
          project,
          mode: UxWorkspaceScopeMode.activeFeature,
        ),
      );
    }

    final activeInit = project.activeInitiative;
    final activeFeat = project.activeFeature;

    // 1. Consolidation Métier (Vision, Cahier des charges, Objets, Règles).
    final personasById = <String, SpecPersona>{};
    final objectives = <String>[];
    final constraints = <String>[];
    final outOfScope = <String>[];
    final modulesById = <String, SpecModule>{};
    final funcReqsById = <String, FunctionalRequirement>{};
    final useCasesById = <String, UseCaseSpec>{};
    final nonFuncReqsById = <String, NonFunctionalRequirement>{};
    final objectsList = <BusinessObjectSpec>[];
    final rulesById = <String, BusinessRuleSpec>{};
    final eventStormDocsById = <String, EventStormDocument>{};

    // On place les définitions de la feature active en priorité, puis les features dans l'ordre.
    final orderedForDomain = <(SpecInitiative, SpecFeatureSpec)>[
      (activeInit, activeFeat),
      for (final e in entries)
        if (e.$2.id != activeFeat.id) e,
    ];

    for (final (_, feat) in orderedForDomain) {
      for (final p in feat.vision.personas) {
        personasById.putIfAbsent(p.id, () => p);
      }
      for (final obj in feat.vision.objectives) {
        if (!objectives.contains(obj)) objectives.add(obj);
      }
      for (final c in feat.vision.constraints) {
        if (!constraints.contains(c)) constraints.add(c);
      }
      for (final oos in feat.vision.outOfScope) {
        if (!outOfScope.contains(oos)) outOfScope.add(oos);
      }
      for (final m in feat.cahierDesCharges.modules) {
        modulesById.putIfAbsent(m.id, () => m);
      }
      for (final r in feat.cahierDesCharges.functionalRequirements) {
        funcReqsById.putIfAbsent(r.id, () => r);
      }
      for (final uc in feat.cahierDesCharges.useCases) {
        useCasesById.putIfAbsent(uc.id, () => uc);
      }
      for (final nfr in feat.cahierDesCharges.nonFunctionalRequirements) {
        nonFuncReqsById.putIfAbsent(nfr.id, () => nfr);
      }
      for (final bo in feat.businessObjects) {
        final existingIdx = objectsList.indexWhere(
          (item) =>
              item.id.toLowerCase() == bo.id.toLowerCase() ||
              item.technicalName.toLowerCase() ==
                  bo.technicalName.toLowerCase(),
        );
        if (existingIdx < 0) {
          objectsList.add(bo);
        } else {
          objectsList[existingIdx] = _mergeBusinessObjects(
            objectsList[existingIdx],
            bo,
          );
        }
      }
      for (final rule in feat.businessRules) {
        rulesById.putIfAbsent(rule.id, () => rule);
      }
      for (final esDoc in feat.eventStorming.documents) {
        eventStormDocsById.putIfAbsent(esDoc.id, () => esDoc);
      }
    }

    // 2. Consolidation UX dans l'ordre naturel du portefeuille (pour une lecture stable).
    final routeOwners = <String, UxFeatureOwnerInfo>{};
    final journeyOwners = <String, UxFeatureOwnerInfo>{};
    final screenOwners = <String, UxFeatureOwnerInfo>{};
    final docOwners = <String, UxFeatureOwnerInfo>{};

    final consolidatedRoutes = <UxRouteNode>[];
    final usedRouteIds = <String>{};
    final canonicalRouteByNonModalPath = <String, UxRouteNode>{};

    // Par feature, correspondance `originalRouteId -> projectedRouteId`.
    final routeIdRemapByFeature = <String, Map<String, String>>{};

    for (final (init, feat) in entries) {
      final featRemap = <String, String>{};
      routeIdRemapByFeature[feat.id] = featRemap;
      final featSlug = SpecStorageSlug.slugify(
        feat.code.trim().isNotEmpty ? feat.code : feat.id,
        fallback: 'feat',
        maxLength: 20,
      );
      final referencedByOwnScreenOrDoc = <String>{
        for (final s in feat.uxSpec.screens)
          if (s.routeId.trim().isNotEmpty) s.routeId.trim(),
        for (final d in feat.uxSpec.documents)
          if (d.routeId.trim().isNotEmpty) d.routeId.trim(),
      };

      for (final route in feat.uxSpec.navigation.routes) {
        final existingSamePath = route.pageType.isModal
            ? null
            : canonicalRouteByNonModalPath[route.path.toLowerCase()];

        // Si une route non modale de même chemin existe déjà et que cette feature
        // n'y attache pas un écran/document distinct (ex. route `/` d'accueil partagée),
        // on mutualise vers la route canonique déjà enregistrée.
        if (existingSamePath != null &&
            !referencedByOwnScreenOrDoc.contains(route.id)) {
          featRemap[route.id] = existingSamePath.id;
          continue;
        }

        final projectedId = usedRouteIds.contains(route.id)
            ? _uniqueId('${route.id}_$featSlug', usedRouteIds)
            : route.id;
        usedRouteIds.add(projectedId);

        var projectedPath = route.path;
        if (!route.pageType.isModal &&
            canonicalRouteByNonModalPath.containsKey(
              projectedPath.toLowerCase(),
            )) {
          final base = projectedPath == '/' ? '' : projectedPath;
          var candidate = '$base/$featSlug';
          var suffix = 2;
          while (canonicalRouteByNonModalPath.containsKey(
            candidate.toLowerCase(),
          )) {
            candidate = '$base/$featSlug-$suffix';
            suffix++;
          }
          projectedPath = candidate;
        }

        final projectedRoute = route.copyWith(
          id: projectedId,
          path: projectedPath,
        );
        consolidatedRoutes.add(projectedRoute);
        if (!projectedRoute.pageType.isModal) {
          canonicalRouteByNonModalPath[projectedRoute.path.toLowerCase()] =
              projectedRoute;
        }
        featRemap[route.id] = projectedId;
        routeOwners[projectedId] = UxFeatureOwnerInfo.fromFeature(
          initiative: init,
          feature: feat,
          originalItemId: route.id,
          originalRoutePath: projectedPath != route.path ? route.path : null,
        );
      }
    }

    // Remap des parentRouteId éventuels.
    final normalizedRoutes = <UxRouteNode>[
      for (final r in consolidatedRoutes)
        () {
          final owner = routeOwners[r.id];
          if (owner == null || r.parentRouteId.trim().isEmpty) return r;
          final remappedParent =
              routeIdRemapByFeature[owner.featureId]?[r.parentRouteId];
          if (remappedParent != null && remappedParent != r.id) {
            return r.copyWith(parentRouteId: remappedParent);
          }
          return r;
        }(),
    ];

    // Sélection de la configuration shell & thème visuel :
    // priorité à la feature active si elle a personnalisé sa navigation/shells, sinon première feature configurée.
    UxNavigationSpec baseNav = activeFeat.uxSpec.navigation;
    if (!baseNav.hasShellContent) {
      for (final (_, feat) in entries) {
        if (feat.uxSpec.navigation.hasShellContent) {
          baseNav = feat.uxSpec.navigation;
          break;
        }
      }
    }

    // Consolidation des cadres applicatifs partagés (shells) sur le projet (dédupliqués par id).
    final consolidatedShells = <UxShellSpec>[];
    final seenShellIds = <String>{};
    for (final shell in baseNav.shells) {
      if (seenShellIds.add(shell.id.toLowerCase())) {
        consolidatedShells.add(shell);
      }
    }
    for (final (_, feat) in entries) {
      for (final shell in feat.uxSpec.navigation.shells) {
        if (seenShellIds.add(shell.id.toLowerCase())) {
          consolidatedShells.add(shell);
        }
      }
    }
    var resolvedRootShellId = baseNav.rootShellId;
    if (resolvedRootShellId.isEmpty) {
      for (final (_, feat) in entries) {
        if (feat.uxSpec.navigation.rootShellId.isNotEmpty) {
          resolvedRootShellId = feat.uxSpec.navigation.rootShellId;
          break;
        }
      }
    }
    if (resolvedRootShellId.isNotEmpty &&
        !consolidatedShells.any(
          (s) => s.id.toLowerCase() == resolvedRootShellId.toLowerCase(),
        )) {
      resolvedRootShellId = '';
    }

    String resolvedHomeRouteId = '';
    if (activeFeat.uxSpec.navigation.homeRouteId.trim().isNotEmpty) {
      resolvedHomeRouteId =
          routeIdRemapByFeature[activeFeat.id]?[activeFeat
              .uxSpec
              .navigation
              .homeRouteId] ??
          activeFeat.uxSpec.navigation.homeRouteId;
    }
    if (resolvedHomeRouteId.isEmpty ||
        !normalizedRoutes.any((r) => r.id == resolvedHomeRouteId)) {
      for (final (_, feat) in entries) {
        final candidate = feat.uxSpec.navigation.homeRouteId.trim();
        if (candidate.isEmpty) continue;
        final mapped = routeIdRemapByFeature[feat.id]?[candidate] ?? candidate;
        if (normalizedRoutes.any((r) => r.id == mapped)) {
          resolvedHomeRouteId = mapped;
          break;
        }
      }
    }
    if (resolvedHomeRouteId.isEmpty) {
      resolvedHomeRouteId =
          normalizedRoutes.where((r) => !r.pageType.isModal).firstOrNull?.id ??
          '';
    }

    // Parcours, Écrans, Documents et Issues UX consolidés.
    final consolidatedJourneys = <UxJourneySpec>[];
    final usedJourneyIds = <String>{};
    final consolidatedScreens = <UxScreenSpec>[];
    final usedScreenIds = <String>{};
    final consolidatedDocs = <UxDocumentSpec>[];
    final usedDocIds = <String>{};
    final consolidatedIssues = <UxCoherenceIssue>[];
    final usedIssueIds = <String>{};

    for (final (init, feat) in entries) {
      final featSlug = SpecStorageSlug.slugify(
        feat.code.trim().isNotEmpty ? feat.code : feat.id,
        fallback: 'feat',
        maxLength: 20,
      );
      final featRouteRemap =
          routeIdRemapByFeature[feat.id] ?? const <String, String>{};

      for (final journey in feat.uxSpec.journeys) {
        final projectedId = usedJourneyIds.contains(journey.id)
            ? _uniqueId('${journey.id}_$featSlug', usedJourneyIds)
            : journey.id;
        usedJourneyIds.add(projectedId);
        final remappedSteps = <UxJourneyStep>[
          for (final step in journey.steps)
            step.targetRouteId.isNotEmpty &&
                    featRouteRemap.containsKey(step.targetRouteId)
                ? step.copyWith(
                    targetRouteId: featRouteRemap[step.targetRouteId],
                  )
                : step,
        ];
        consolidatedJourneys.add(
          journey.copyWith(id: projectedId, steps: remappedSteps),
        );
        journeyOwners[projectedId] = UxFeatureOwnerInfo.fromFeature(
          initiative: init,
          feature: feat,
          originalItemId: journey.id,
        );
      }

      for (final screen in feat.uxSpec.screens) {
        final projectedId = usedScreenIds.contains(screen.id)
            ? _uniqueId('${screen.id}_$featSlug', usedScreenIds)
            : screen.id;
        usedScreenIds.add(projectedId);
        final mappedRouteId = featRouteRemap[screen.routeId] ?? screen.routeId;
        consolidatedScreens.add(
          screen.copyWith(id: projectedId, routeId: mappedRouteId),
        );
        screenOwners[projectedId] = UxFeatureOwnerInfo.fromFeature(
          initiative: init,
          feature: feat,
          originalItemId: screen.id,
        );
      }

      for (final doc in feat.uxSpec.documents) {
        final projectedId = usedDocIds.contains(doc.id)
            ? _uniqueId('${doc.id}_$featSlug', usedDocIds)
            : doc.id;
        usedDocIds.add(projectedId);
        final mappedRouteId = featRouteRemap[doc.routeId] ?? doc.routeId;
        consolidatedDocs.add(
          doc.copyWith(id: projectedId, routeId: mappedRouteId),
        );
        docOwners[projectedId] = UxFeatureOwnerInfo.fromFeature(
          initiative: init,
          feature: feat,
          originalItemId: doc.id,
        );
      }

      for (final issue in feat.uxSpec.coherenceIssues) {
        final projectedIssueId = usedIssueIds.contains(issue.id)
            ? _uniqueId('${issue.id}_$featSlug', usedIssueIds)
            : issue.id;
        usedIssueIds.add(projectedIssueId);
        consolidatedIssues.add(issue.copyWith(id: projectedIssueId));
      }
    }

    final consolidatedUx = UxForgeSpec(
      currentStage: activeFeat.uxSpec.currentStage,
      journeys: consolidatedJourneys,
      navigation: UxNavigationSpec(
        shellPattern: baseNav.shellPattern,
        hasAppBar: baseNav.hasAppBar,
        hasBreadcrumbs: baseNav.hasBreadcrumbs,
        hasGlobalSearch: baseNav.hasGlobalSearch,
        homeRouteId: resolvedHomeRouteId,
        routes: normalizedRoutes,
        shells: consolidatedShells,
        rootShellId: resolvedRootShellId,
        visualTheme: baseNav.visualTheme,
      ),
      screens: consolidatedScreens,
      documents: consolidatedDocs,
      stageStates: activeFeat.uxSpec.stageStates,
      coherenceIssues: consolidatedIssues,
    );

    final consolidatedVision = SpecVision(
      ideaSummary: project.initialIdea.trim().isNotEmpty
          ? project.initialIdea
          : activeFeat.vision.ideaSummary,
      problemStatement: activeFeat.vision.problemStatement,
      valueProposition: activeFeat.vision.valueProposition,
      objectives: objectives,
      personas: personasById.values.toList(),
      constraints: constraints,
      outOfScope: outOfScope,
    );

    final consolidatedCdc = SpecCahierDesCharges(
      modules: modulesById.values.toList(),
      functionalRequirements: funcReqsById.values.toList(),
      useCases: useCasesById.values.toList(),
      nonFunctionalRequirements: nonFuncReqsById.values.toList(),
    );

    final projectedActiveFeature = activeFeat.copyWith(
      vision: consolidatedVision,
      cahierDesCharges: consolidatedCdc,
      eventStorming: EventStormingSpec(
        documents: eventStormDocsById.values.toList(),
      ),
      businessObjects: objectsList,
      businessRules: rulesById.values.toList(),
      uxSpec: consolidatedUx,
    );

    final projectedInitiatives = <SpecInitiative>[
      for (final init in project.initiatives)
        init.id == activeInit.id
            ? init.copyWith(
                features: <SpecFeatureSpec>[
                  for (final f in init.features)
                    f.id == activeFeat.id ? projectedActiveFeature : f,
                ],
              )
            : init,
    ];

    final projectedProject = project.copyWith(initiatives: projectedInitiatives);
    final ownership = UxProjectOwnershipMap(
      journeys: journeyOwners,
      routes: routeOwners,
      screens: screenOwners,
      documents: docOwners,
    );
    return UxWholeProjectProjectionResult(
      projectedProject: projectedProject,
      ownershipMap: ownership,
    );
  }

  /// Répercute une modification effectuée sur la vue consolidée [updatedConsolidatedUx]
  /// vers chacune des features propriétaires de [originalProject] :
  /// - un élément existant est mis à jour dans sa feature d'origine ;
  /// - un élément supprimé est retiré de sa feature d'origine ;
  /// - un nouvel élément est rattaché à `originalProject.activeFeature`.
  static SpecForgeProject applyConsolidatedUxSpecToProject({
    required SpecForgeProject originalProject,
    required UxForgeSpec updatedConsolidatedUx,
  }) {
    if (originalProject.totalFeatureCount <= 1) {
      return originalProject.copyWith(uxSpec: updatedConsolidatedUx);
    }

    final baseline = buildWholeProjectProjectionWithOwnership(originalProject);
    final ownership = baseline.ownershipMap;
    final baselineNav = baseline.projectedProject.uxSpec.navigation;
    final updatedNav = updatedConsolidatedUx.navigation;
    final shellOrThemeChanged =
        updatedNav.shellPattern != baselineNav.shellPattern ||
        updatedNav.hasAppBar != baselineNav.hasAppBar ||
        updatedNav.hasBreadcrumbs != baselineNav.hasBreadcrumbs ||
        updatedNav.hasGlobalSearch != baselineNav.hasGlobalSearch ||
        updatedNav.rootShellId != baselineNav.rootShellId ||
        !listEquals(updatedNav.shells, baselineNav.shells) ||
        updatedNav.visualTheme != baselineNav.visualTheme;

    final activeFeatureId = originalProject.activeFeatureId;
    final scopedIds = <String>{
      for (final (_, f) in scopedFeatures(originalProject)) f.id,
    };

    // Groupement des éléments mis à jour par `featureId`.
    final journeysByFeature = <String, List<UxJourneySpec>>{
      for (final id in scopedIds) id: <UxJourneySpec>[],
    };
    for (final j in updatedConsolidatedUx.journeys) {
      final owner = ownership.ownerOfJourney(j.id);
      final targetFeatId = owner?.featureId ?? activeFeatureId;
      final restored = owner != null && owner.originalItemId != j.id
          ? j.copyWith(id: owner.originalItemId)
          : j;
      (journeysByFeature[targetFeatId] ??= <UxJourneySpec>[]).add(restored);
    }

    final routesByFeature = <String, List<UxRouteNode>>{
      for (final id in scopedIds) id: <UxRouteNode>[],
    };
    for (final r in updatedConsolidatedUx.navigation.routes) {
      final owner = ownership.ownerOfRoute(r.id);
      final targetFeatId = owner?.featureId ?? activeFeatureId;
      var restored = owner != null && owner.originalItemId != r.id
          ? r.copyWith(id: owner.originalItemId)
          : r;
      // Si l'utilisateur n'a pas renommé manuellement un chemin désambiguïsé,
      // on restaure son chemin original dans sa feature d'origine.
      if (owner?.originalRoutePath != null) {
        final previousProjected = baselineNav.routes
            .where((item) => item.id == r.id)
            .firstOrNull;
        if (previousProjected != null && r.path == previousProjected.path) {
          restored = restored.copyWith(path: owner!.originalRoutePath);
        }
      }
      (routesByFeature[targetFeatId] ??= <UxRouteNode>[]).add(restored);
    }

    final screensByFeature = <String, List<UxScreenSpec>>{
      for (final id in scopedIds) id: <UxScreenSpec>[],
    };
    for (final s in updatedConsolidatedUx.screens) {
      final owner = ownership.ownerOfScreen(s.id);
      final targetFeatId = owner?.featureId ?? activeFeatureId;
      final routeOwner = ownership.ownerOfRoute(s.routeId);
      final restoredRouteId =
          routeOwner != null && routeOwner.featureId == targetFeatId
          ? routeOwner.originalItemId
          : s.routeId;
      final restored = s.copyWith(
        id: owner?.originalItemId ?? s.id,
        routeId: restoredRouteId,
      );
      (screensByFeature[targetFeatId] ??= <UxScreenSpec>[]).add(restored);
    }

    final docsByFeature = <String, List<UxDocumentSpec>>{
      for (final id in scopedIds) id: <UxDocumentSpec>[],
    };
    for (final d in updatedConsolidatedUx.documents) {
      final owner = ownership.ownerOfDocument(d.id);
      final targetFeatId = owner?.featureId ?? activeFeatureId;
      final routeOwner = ownership.ownerOfRoute(d.routeId);
      final restoredRouteId =
          routeOwner != null && routeOwner.featureId == targetFeatId
          ? routeOwner.originalItemId
          : d.routeId;
      final restored = d.copyWith(
        id: owner?.originalItemId ?? d.id,
        routeId: restoredRouteId,
      );
      (docsByFeature[targetFeatId] ??= <UxDocumentSpec>[]).add(restored);
    }

    final nextInitiatives = <SpecInitiative>[
      for (final init in originalProject.initiatives)
        init.copyWith(
          features: <SpecFeatureSpec>[
            for (final feat in init.features)
              if (!scopedIds.contains(feat.id))
                feat
              else
                _rebuildFeatureUx(
                  feature: feat,
                  isActive: feat.id == activeFeatureId,
                  updatedConsolidatedUx: updatedConsolidatedUx,
                  shellOrThemeChanged: shellOrThemeChanged,
                  journeys: journeysByFeature[feat.id] ?? const <UxJourneySpec>[],
                  routes: routesByFeature[feat.id] ?? const <UxRouteNode>[],
                  screens: screensByFeature[feat.id] ?? const <UxScreenSpec>[],
                  documents: docsByFeature[feat.id] ?? const <UxDocumentSpec>[],
                ),
          ],
        ),
    ];

    return originalProject.copyWith(initiatives: nextInitiatives);
  }

  /// Génère le prochain code `JRN-xxx` libre sur l'ensemble des features de [project].
  static String nextJourneyCode(SpecForgeProject project) => _nextPrefixedCode(
    prefix: 'JRN',
    existingCodes: <String>[
      for (final f in project.allFeatures)
        for (final j in f.uxSpec.journeys) j.code,
    ],
  );

  /// Génère le prochain code `SCR-xxx` libre sur l'ensemble des features de [project].
  static String nextScreenCode(SpecForgeProject project) => _nextPrefixedCode(
    prefix: 'SCR',
    existingCodes: <String>[
      for (final f in project.allFeatures)
        for (final s in f.uxSpec.screens) s.code,
    ],
  );

  /// Génère le prochain code `DOC-xxx` libre sur l'ensemble des features de [project].
  static String nextDocumentCode(SpecForgeProject project) => _nextPrefixedCode(
    prefix: 'DOC',
    existingCodes: <String>[
      for (final f in project.allFeatures)
        for (final d in f.uxSpec.documents) d.code,
    ],
  );

  static String _nextPrefixedCode({
    required String prefix,
    required Iterable<String> existingCodes,
  }) {
    final pattern = RegExp(
      '^${RegExp.escape(prefix)}-(\\d+)\$',
      caseSensitive: false,
    );
    var maxNum = 0;
    for (final raw in existingCodes) {
      final match = pattern.firstMatch(raw.trim());
      if (match != null) {
        final parsed = int.tryParse(match.group(1)!) ?? 0;
        if (parsed > maxNum) maxNum = parsed;
      }
    }
    return '$prefix-${(maxNum + 1).toString().padLeft(3, '0')}';
  }

  static SpecFeatureSpec _rebuildFeatureUx({
    required SpecFeatureSpec feature,
    required bool isActive,
    required UxForgeSpec updatedConsolidatedUx,
    required bool shellOrThemeChanged,
    required List<UxJourneySpec> journeys,
    required List<UxRouteNode> routes,
    required List<UxScreenSpec> screens,
    required List<UxDocumentSpec> documents,
  }) {
    final prevNav = feature.uxSpec.navigation;
    final updatedNav = updatedConsolidatedUx.navigation;

    // Préserve les routes mutualisées (ex. `/` d'accueil) qui figuraient déjà dans
    // cette feature si elles n'ont pas été supprimées globalement.
    final mergedRoutes = List<UxRouteNode>.from(routes);
    final seenIds = <String>{for (final r in mergedRoutes) r.id};
    final seenNonModalPaths = <String>{
      for (final r in mergedRoutes)
        if (!r.pageType.isModal) r.path.toLowerCase(),
    };
    for (final oldRoute in prevNav.routes) {
      if (seenIds.contains(oldRoute.id)) continue;
      if (!oldRoute.pageType.isModal &&
          seenNonModalPaths.contains(oldRoute.path.toLowerCase())) {
        continue;
      }
      final stillExistsByPath = updatedNav.routes.any(
        (r) => r.path.toLowerCase() == oldRoute.path.toLowerCase(),
      );
      if (stillExistsByPath) {
        mergedRoutes.add(oldRoute);
        seenIds.add(oldRoute.id);
        if (!oldRoute.pageType.isModal) {
          seenNonModalPaths.add(oldRoute.path.toLowerCase());
        }
      }
    }

    final applyGlobalNav =
        isActive || (shellOrThemeChanged && prevNav.hasContent);
    String nextHomeId = prevNav.homeRouteId;
    if (isActive &&
        updatedNav.homeRouteId.isNotEmpty &&
        mergedRoutes.any((r) => r.id == updatedNav.homeRouteId)) {
      nextHomeId = updatedNav.homeRouteId;
    } else if (nextHomeId.isNotEmpty &&
        !mergedRoutes.any((r) => r.id == nextHomeId)) {
      nextHomeId =
          mergedRoutes.where((r) => !r.pageType.isModal).firstOrNull?.id ?? '';
    }

    final nextNav = UxNavigationSpec(
      shellPattern: applyGlobalNav
          ? updatedNav.shellPattern
          : prevNav.shellPattern,
      hasAppBar: applyGlobalNav ? updatedNav.hasAppBar : prevNav.hasAppBar,
      hasBreadcrumbs: applyGlobalNav
          ? updatedNav.hasBreadcrumbs
          : prevNav.hasBreadcrumbs,
      hasGlobalSearch: applyGlobalNav
          ? updatedNav.hasGlobalSearch
          : prevNav.hasGlobalSearch,
      homeRouteId: nextHomeId,
      routes: mergedRoutes,
      shells: applyGlobalNav ? updatedNav.shells : prevNav.shells,
      rootShellId: applyGlobalNav
          ? updatedNav.rootShellId
          : prevNav.rootShellId,
      visualTheme: applyGlobalNav
          ? updatedNav.visualTheme
          : prevNav.visualTheme,
    );

    final nextUx = feature.uxSpec.copyWith(
      currentStage: isActive
          ? updatedConsolidatedUx.currentStage
          : feature.uxSpec.currentStage,
      stageStates: isActive
          ? updatedConsolidatedUx.stageStates
          : feature.uxSpec.stageStates,
      journeys: journeys,
      navigation: nextNav,
      screens: screens,
      documents: documents,
    );
    return feature.copyWith(uxSpec: nextUx);
  }

  static BusinessObjectSpec _mergeBusinessObjects(
    BusinessObjectSpec primary,
    BusinessObjectSpec secondary,
  ) {
    final attrNames = <String>{
      for (final a in primary.attributes) a.name.toLowerCase(),
    };
    final mergedAttrs = <BusinessAttribute>[
      ...primary.attributes,
      for (final a in secondary.attributes)
        if (attrNames.add(a.name.toLowerCase())) a,
    ];
    final stateNames = <String>{
      for (final s in primary.lifecycleStates) s.name.toLowerCase(),
    };
    final mergedStates = <LifecycleState>[
      ...primary.lifecycleStates,
      for (final s in secondary.lifecycleStates)
        if (stateNames.add(s.name.toLowerCase())) s,
    ];
    final relIds = <String>{
      for (final r in primary.relations) r.id.toLowerCase(),
    };
    final mergedRelations = <BusinessRelation>[
      ...primary.relations,
      for (final r in secondary.relations)
        if (relIds.add(r.id.toLowerCase())) r,
    ];
    return primary.copyWith(
      attributes: mergedAttrs,
      lifecycleStates: mergedStates,
      relations: mergedRelations,
    );
  }

  static String _uniqueId(String base, Set<String> used) {
    if (!used.contains(base)) return base;
    var index = 2;
    while (used.contains('${base}_$index')) {
      index++;
    }
    return '${base}_$index';
  }
}
