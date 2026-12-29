/// Service d'agrégation multi-features, de déduplication des objets métiers mutualisés
/// et de consolidation budgétaire à l'échelle projet ([CostWorkspaceScopeMode],
/// [ProjectMutualizedObjectInfo], [CostMutualizationReport],
/// [CostWholeProjectProjectionResult], [CostConsolidationResult],
/// [CostProjectAggregator]).
///
/// Permet au Wizard Coûts IT de fonctionner selon deux portées complémentaires :
/// - [CostWorkspaceScopeMode.wholeProject] : chiffrage consolidé sur l'ensemble des
///   features non archivées du projet, stocké dans [SpecForgeProject.projectCostSpec],
///   avec fusion canonique des objets métiers mutualisés (chiffrés une seule fois en
///   socle Data), socle Run/Cloud unique et ventilation budgétaire Socle / FEAT ;
/// - [CostWorkspaceScopeMode.activeFeature] : chiffrage isolé de la feature active
///   ([SpecFeatureSpec.costSpec]).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/cost/cost_forge_spec.dart';
import '../models/cost/cost_risk_item_spec.dart';
import '../models/cost/cost_run_item_spec.dart';
import '../models/cost/cost_wbs_item_spec.dart';
import '../models/enterprise_rate_card.dart';
import '../models/event_storming_spec.dart';
import '../models/impact_analysis_spec.dart';
import '../models/implementation_state.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_fixture_spec.dart';
import '../models/qa/qa_forge_spec.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_vision.dart';
import 'cost_impact_links.dart';
import 'project_si_impact_aggregator.dart';
import 'spec_storage_slug.dart';
import 'ux_project_aggregator.dart';

/// Portée d'édition, de calcul, d'IA et d'export sélectionnée dans le Wizard Coûts IT.
enum CostWorkspaceScopeMode {
  /// Chiffrage isolé de la feature active sélectionnée dans l'AppBar (`FEAT-xx`).
  activeFeature('FEAT en cours'),

  /// Chiffrage consolidé à l'échelle de tout le projet avec déduplication des objets mutualisés.
  wholeProject('Tout le projet');

  /// Construit une portée de chiffrage Coûts IT.
  const CostWorkspaceScopeMode(this.label);

  /// Libellé court affiché dans les sélecteurs et badges d'interface.
  final String label;
}

/// Synthèse canonique d'un objet métier consolidé à travers les features du projet.
@immutable
class ProjectMutualizedObjectInfo {
  /// Construit un descripteur d'objet métier canonique inter-features.
  ProjectMutualizedObjectInfo({
    required this.canonicalObject,
    required this.canonicalKey,
    List<String> sourceObjectIds = const <String>[],
    List<String> featureIds = const <String>[],
    List<String> featureCodes = const <String>[],
    List<String> featureLabels = const <String>[],
  }) : sourceObjectIds = List<String>.unmodifiable(sourceObjectIds),
       featureIds = List<String>.unmodifiable(featureIds),
       featureCodes = List<String>.unmodifiable(featureCodes),
       featureLabels = List<String>.unmodifiable(featureLabels);

  /// Définition fusionnée (union des attributs, relations et cycle de vie) de l'objet métier.
  final BusinessObjectSpec canonicalObject;

  /// Clé canonique normalisée en minuscules (`technicalName` ou `id`).
  final String canonicalKey;

  /// Tous les identifiants bruts (`BusinessObjectSpec.id`) rencontrés dans les features.
  final List<String> sourceObjectIds;

  /// Identifiants des features non archivées qui déclarent cet objet métier.
  final List<String> featureIds;

  /// Codes courts (ou noms de repli) des features utilisatrices (ex. `FEAT-01`, `FEAT-02`).
  final List<String> featureCodes;

  /// Libellés lisibles complets des features utilisatrices.
  final List<String> featureLabels;

  /// Vrai lorsque cet objet métier est partagé par au moins deux features du projet.
  bool get isMutualized => featureIds.length > 1;

  /// Indique si une référence [ref] (id, nom technique ou nom métier) correspond à cet objet.
  bool matchesRef(String ref) {
    final norm = ref.trim().toLowerCase();
    if (norm.isEmpty) return false;
    if (canonicalKey == norm ||
        canonicalObject.id.trim().toLowerCase() == norm ||
        canonicalObject.technicalName.trim().toLowerCase() == norm ||
        canonicalObject.name.trim().toLowerCase() == norm) {
      return true;
    }
    for (final srcId in sourceObjectIds) {
      if (srcId.trim().toLowerCase() == norm) return true;
    }
    return false;
  }

  /// Sérialise un résumé compact pour les prompts IA FinOps et l'outil `get_cost_overview`.
  Map<String, Object?> toAiJson() => <String, Object?>{
    'id': canonicalObject.id,
    'name': canonicalObject.name,
    'technicalName': canonicalObject.technicalName,
    'attributeCount': canonicalObject.attributes.length,
    'relationCount': canonicalObject.relations.length,
    'lifecycleStateCount': canonicalObject.lifecycleStates.length,
    'isMutualized': isMutualized,
    'featureIds': featureIds,
    'featureCodes': featureCodes,
  };
}

/// Rapport consolidé de mutualisation des objets métiers et d'état des chiffrages par FEAT.
@immutable
class CostMutualizationReport {
  /// Construit un rapport immuable de mutualisation projet.
  CostMutualizationReport({
    required this.totalScopedFeatures,
    required this.rawBusinessObjectDeclarations,
    List<ProjectMutualizedObjectInfo> canonicalObjects =
        const <ProjectMutualizedObjectInfo>[],
    this.featuresWithCostCount = 0,
    this.totalPerFeatureWbsCount = 0,
    this.totalPerFeatureRunCount = 0,
    this.totalPerFeatureRiskCount = 0,
    Map<String, List<String>> requirementFeatureIds =
        const <String, List<String>>{},
    Map<String, List<String>> nfrFeatureIds = const <String, List<String>>{},
    Map<String, List<String>> screenFeatureIds = const <String, List<String>>{},
    Map<String, List<String>> qaFeatureIdsMap = const <String, List<String>>{},
    Map<String, List<String>> tddSuiteFeatureIds =
        const <String, List<String>>{},
    Map<String, List<String>> impactFeatureIds = const <String, List<String>>{},
    Map<String, List<String>> hotspotFeatureIds =
        const <String, List<String>>{},
    Map<String, String> featureCodeById = const <String, String>{},
  }) : canonicalObjects = List<ProjectMutualizedObjectInfo>.unmodifiable(
         canonicalObjects,
       ),
       requirementFeatureIds = Map<String, List<String>>.unmodifiable({
         for (final e in requirementFeatureIds.entries)
           e.key: List<String>.unmodifiable(e.value),
       }),
       nfrFeatureIds = Map<String, List<String>>.unmodifiable({
         for (final e in nfrFeatureIds.entries)
           e.key: List<String>.unmodifiable(e.value),
       }),
       screenFeatureIds = Map<String, List<String>>.unmodifiable({
         for (final e in screenFeatureIds.entries)
           e.key: List<String>.unmodifiable(e.value),
       }),
       qaFeatureIdsMap = Map<String, List<String>>.unmodifiable({
         for (final e in qaFeatureIdsMap.entries)
           e.key: List<String>.unmodifiable(e.value),
       }),
       tddSuiteFeatureIds = Map<String, List<String>>.unmodifiable({
         for (final e in tddSuiteFeatureIds.entries)
           e.key: List<String>.unmodifiable(e.value),
       }),
       impactFeatureIds = Map<String, List<String>>.unmodifiable({
         for (final e in impactFeatureIds.entries)
           e.key: List<String>.unmodifiable(e.value),
       }),
       hotspotFeatureIds = Map<String, List<String>>.unmodifiable({
         for (final e in hotspotFeatureIds.entries)
           e.key: List<String>.unmodifiable(e.value),
       }),
       featureCodeById = Map<String, String>.unmodifiable(featureCodeById);

  /// Nombre de features non archivées incluses dans le périmètre projet.
  final int totalScopedFeatures;

  /// Somme brute des déclarations d'objets métiers à travers toutes les features.
  final int rawBusinessObjectDeclarations;

  /// Liste dédupliquée des objets métiers canoniques du projet.
  final List<ProjectMutualizedObjectInfo> canonicalObjects;

  /// Nombre de features possédant déjà un chiffrage unitaire (`feat.costSpec.hasContent`).
  final int featuresWithCostCount;

  /// Nombre cumulé de lots WBS saisis dans les chiffrages unitaires par FEAT.
  final int totalPerFeatureWbsCount;

  /// Nombre cumulé de postes Run saisis dans les chiffrages unitaires par FEAT.
  final int totalPerFeatureRunCount;

  /// Nombre cumulé de risques EMV saisis dans les chiffrages unitaires par FEAT.
  final int totalPerFeatureRiskCount;

  /// Features propriétaires par identifiant projeté d'exigence fonctionnelle.
  final Map<String, List<String>> requirementFeatureIds;

  /// Features propriétaires par identifiant projeté d'exigence non fonctionnelle.
  final Map<String, List<String>> nfrFeatureIds;

  /// Features propriétaires par identifiant projeté d'écran UX.
  final Map<String, List<String>> screenFeatureIds;

  /// Features propriétaires par identifiant projeté de feature Gherkin BDD.
  final Map<String, List<String>> qaFeatureIdsMap;

  /// Features propriétaires par identifiant projeté de suite TDD.
  final Map<String, List<String>> tddSuiteFeatureIds;

  /// Features propriétaires par identifiant projeté (qualifié) d'impact SI.
  final Map<String, List<String>> impactFeatureIds;

  /// Features propriétaires par identifiant projeté de hotspot Event Storming.
  final Map<String, List<String>> hotspotFeatureIds;

  /// Libellé court (`FEAT-xx`) indexé par `feature.id`.
  final Map<String, String> featureCodeById;

  /// Sous-ensemble des objets métiers réellement mutualisés (présents dans >= 2 features).
  List<ProjectMutualizedObjectInfo> get mutualizedObjects =>
      canonicalObjects.where((o) => o.isMutualized).toList(growable: false);

  /// Nombre de déclarations redondantes éliminées par déduplication canonique.
  int get deduplicatedObjectDeclarationsCount => math.max(
    0,
    rawBusinessObjectDeclarations - canonicalObjects.length,
  );

  /// Vrai lorsqu'au moins une feature du projet possède un chiffrage unitaire importable.
  bool get hasPerFeatureCosts =>
      totalPerFeatureWbsCount > 0 ||
      totalPerFeatureRunCount > 0 ||
      totalPerFeatureRiskCount > 0;

  /// Recherche l'objet métier canonique correspondant à [ref] (`id`, `technicalName` ou `name`).
  ProjectMutualizedObjectInfo? findCanonicalObject(String ref) {
    for (final info in canonicalObjects) {
      if (info.matchesRef(ref)) return info;
    }
    return null;
  }

  /// Sérialise un résumé compact destiné à l'IA FinOps et aux diagnostics.
  Map<String, Object?> toAiJson(SpecForgeProject rawProject) {
    final mutualized = mutualizedObjects;
    return <String, Object?>{
      'scopeMode': CostWorkspaceScopeMode.wholeProject.name,
      'totalScopedFeatures': totalScopedFeatures,
      'rawBusinessObjectDeclarations': rawBusinessObjectDeclarations,
      'uniqueCanonicalObjectCount': canonicalObjects.length,
      'mutualizedObjectCount': mutualized.length,
      'deduplicatedDeclarationsSaved': deduplicatedObjectDeclarationsCount,
      'featuresWithUnitCostCount': featuresWithCostCount,
      'totalPerFeatureWbsCount': totalPerFeatureWbsCount,
      'totalPerFeatureRunCount': totalPerFeatureRunCount,
      'totalPerFeatureRiskCount': totalPerFeatureRiskCount,
      'mutualizedBusinessObjects': [for (final o in mutualized) o.toAiJson()],
      'portfolioFeatures': [
        for (final (init, feat) in CostProjectAggregator.scopedFeatures(
          rawProject,
        ))
          <String, Object?>{
            'initiativeCode': init.code,
            'initiativeName': init.name,
            'featureId': feat.id,
            'featureCode': feat.code.trim().isNotEmpty ? feat.code : feat.id,
            'featureName': feat.name,
            'priority': feat.priority.name,
            'status': feat.status.name,
            'requirementCount':
                feat.cahierDesCharges.functionalRequirements.length,
            'businessObjectCount': feat.businessObjects.length,
            'uxScreenCount': feat.uxSpec.screens.length,
            'qaFeatureCount': feat.qaSpec.features.length,
            'tddSuiteCount': feat.qaSpec.tddSuites.length,
            'hasUnitCost': feat.costSpec.hasContent,
            if (feat.costSpec.wbsItems.isNotEmpty)
              'unitWbsCount': feat.costSpec.wbsItems.length,
          },
      ],
    };
  }
}

/// Résultat complet d'une projection FinOps consolidée à l'échelle de tout le projet.
@immutable
class CostWholeProjectProjectionResult {
  /// Construit le résultat immuable de projection projet.
  const CostWholeProjectProjectionResult({
    required this.projectedProject,
    required this.report,
  });

  /// Projet synthétique dont `costSpec` porte [SpecForgeProject.projectCostSpec]
  /// et dont les spécifications (objets métiers dédupliqués, exigences, UX, QA, ES)
  /// consolident toutes les features non archivées.
  final SpecForgeProject projectedProject;

  /// Rapport de mutualisation et tables d'attribution par feature.
  final CostMutualizationReport report;
}

/// Bilan détaillé d'une consolidation des chiffrages FEAT existants vers le niveau Projet.
@immutable
class CostConsolidationResult {
  /// Construit le bilan immuable de consolidation inter-features.
  CostConsolidationResult({
    required this.spec,
    this.importedFeatureCount = 0,
    this.addedWbsCount = 0,
    this.mergedDuplicateWbsCount = 0,
    List<String> deduplicatedBusinessObjectNames = const <String>[],
    this.addedRunCount = 0,
    this.deduplicatedRunCount = 0,
    this.addedRiskCount = 0,
    this.deduplicatedRiskCount = 0,
    this.savedDaysFromDeduplication = 0.0,
  }) : deduplicatedBusinessObjectNames = List<String>.unmodifiable(
         deduplicatedBusinessObjectNames,
       );

  /// Spécification FinOps projet enrichie et dédupliquée.
  final CostForgeSpec spec;

  /// Nombre de features contenant des éléments financiers examinées.
  final int importedFeatureCount;

  /// Nombre de nouveaux lots Build WBS ajoutés au niveau projet.
  final int addedWbsCount;

  /// Nombre de lots WBS redondants fusionnés (objets métiers mutualisés déjà couverts).
  final int mergedDuplicateWbsCount;

  /// Noms des objets métiers mutualisés dédupliqués durant la consolidation.
  final List<String> deduplicatedBusinessObjectNames;

  /// Nombre de nouveaux postes Run OPEX ajoutés au niveau projet.
  final int addedRunCount;

  /// Nombre de postes Run redondants mutualisés (Prod, BDD, MCO, etc.).
  final int deduplicatedRunCount;

  /// Nombre de nouveaux risques EMV ajoutés au niveau projet.
  final int addedRiskCount;

  /// Nombre de risques redondants fusionnés.
  final int deduplicatedRiskCount;

  /// Estimation des jours/homme évités grâce à la déduplication des lots WBS redondants.
  final double savedDaysFromDeduplication;

  /// Nombre total de nouveaux éléments ajoutés.
  int get totalAdded => addedWbsCount + addedRunCount + addedRiskCount;

  /// Nombre total de doublons éliminés ou fusionnés.
  int get totalDeduplicated =>
      mergedDuplicateWbsCount + deduplicatedRunCount + deduplicatedRiskCount;
}

/// Agrégateur pur et moteur de mutualisation FinOps inter-features.
abstract final class CostProjectAggregator {
  static final RegExp _wbsCodeRegex = RegExp(
    r'^WBS-(\d+)$',
    caseSensitive: false,
  );
  static final RegExp _runCodeRegex = RegExp(
    r'^RUN-(\d+)$',
    caseSensitive: false,
  );
  static final RegExp _riskCodeRegex = RegExp(
    r'^RSK-(\d+)$',
    caseSensitive: false,
  );

  /// Liste ordonnée des couples `(initiative, feature)` non archivés inclus dans
  /// le chiffrage projet (identique à [UxProjectAggregator.scopedFeatures]).
  static List<(SpecInitiative, SpecFeatureSpec)> scopedFeatures(
    SpecForgeProject project,
  ) => UxProjectAggregator.scopedFeatures(project);

  /// Résout la portée effective : force [CostWorkspaceScopeMode.activeFeature]
  /// lorsqu'il n'y a qu'une seule feature et aucun `projectCostSpec` distinct.
  static CostWorkspaceScopeMode effectiveScopeMode(
    SpecForgeProject project,
    CostWorkspaceScopeMode requested,
  ) {
    if (project.totalFeatureCount <= 1 && !project.hasProjectCostContent) {
      return CostWorkspaceScopeMode.activeFeature;
    }
    return requested;
  }

  /// Retourne le [CostForgeSpec] cible correspondant à [mode].
  static CostForgeSpec resolveEffectiveCostSpec(
    SpecForgeProject project,
    CostWorkspaceScopeMode mode,
  ) {
    final eff = effectiveScopeMode(project, mode);
    return eff == CostWorkspaceScopeMode.wholeProject
        ? project.projectCostSpec
        : project.costSpec;
  }

  /// Retourne le [SpecForgeProject] effectif exposé au Wizard Coûts selon [mode].
  static SpecForgeProject resolveEffectiveProject(
    SpecForgeProject project,
    CostWorkspaceScopeMode mode,
  ) {
    final eff = effectiveScopeMode(project, mode);
    if (eff == CostWorkspaceScopeMode.activeFeature) {
      return project;
    }
    return buildWholeProjectProjectionWithReport(project).projectedProject;
  }

  /// Construit uniquement le [CostMutualizationReport] du projet.
  static CostMutualizationReport buildMutualizationReport(
    SpecForgeProject project,
  ) => buildWholeProjectProjectionWithReport(project).report;

  /// Construit conjointement la projection consolidée [SpecForgeProject] (dont
  /// `costSpec == project.projectCostSpec`) et son [CostMutualizationReport].
  static CostWholeProjectProjectionResult
  buildWholeProjectProjectionWithReport(SpecForgeProject project) {
    final entries = scopedFeatures(project);
    final activeInit = project.activeInitiative;
    final activeFeat = project.activeFeature;

    final featureCodeById = <String, String>{
      for (final (_, f) in entries)
        f.id: f.code.trim().isNotEmpty ? f.code.trim() : f.name.trim(),
    };

    // 1. Consolidation Vision & Cahier des charges avec traçabilité par feature.
    final personasById = <String, SpecPersona>{};
    final objectives = <String>[];
    final constraints = <String>[];
    final outOfScope = <String>[];
    final modulesById = <String, SpecModule>{};
    final functionalReqs = <FunctionalRequirement>[];
    final usedReqIds = <String>{};
    final requirementFeatureIds = <String, List<String>>{};
    final useCasesById = <String, UseCaseSpec>{};
    final nonFunctionalReqs = <NonFunctionalRequirement>[];
    final nfrIndexByKey = <String, int>{};
    final nfrFeatureIds = <String, List<String>>{};
    final rulesById = <String, BusinessRuleSpec>{};
    final eventStormDocs = <EventStormDocument>[];
    final usedEsDocIds = <String>{};
    final hotspotFeatureIds = <String, List<String>>{};
    final impactSummaries = <String>[];
    final impactFindings = <ImpactFindingSpec>[];
    final impactSimilarities = <ArchitectureSimilaritySpec>[];
    final impactRisks = <String>[];
    final impactFeatureIds = <String, List<String>>{};
    final statesByArtifactId = <String, List<ImplementationState>>{};
    final statesByObjectKey = <String, List<ImplementationState>>{};

    // 2. Consolidation canonique et déduplication des objets métiers mutualisés.
    final canonicalObjectsByKey = <String, _MutableObjectAggregate>{};
    var rawObjectDeclarations = 0;

    // 3. Consolidation QA BDD/TDD avec désambiguïsation des IDs.
    final qaFixtures = <QaFixtureSpec>[];
    final usedFixtureIds = <String>{};
    final qaFeatures = <GherkinFeatureSpec>[];
    final usedQaFeatureIds = <String>{};
    final qaFeatureIdsMap = <String, List<String>>{};
    final tddSuites = <TddTestSuiteSpec>[];
    final usedTddIds = <String>{};
    final tddSuiteFeatureIds = <String, List<String>>{};

    // 4. Compteurs de chiffrages unitaires existants par FEAT.
    var featuresWithCostCount = 0;
    var totalPerFeatureWbs = 0;
    var totalPerFeatureRun = 0;
    var totalPerFeatureRisk = 0;

    for (final (_, feat) in entries) {
      final featCode = featureCodeById[feat.id] ?? feat.id;
      final featSlug = SpecStorageSlug.slugify(
        featCode,
        fallback: 'feat',
        maxLength: 20,
      );

      if (feat.costSpec.hasContent) {
        featuresWithCostCount++;
        totalPerFeatureWbs += feat.costSpec.wbsItems.length;
        totalPerFeatureRun += feat.costSpec.runItems.length;
        totalPerFeatureRisk += feat.costSpec.riskItems.length;
      }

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

      final moduleRemap = <String, String>{};
      for (final mod in feat.cahierDesCharges.modules) {
        if (!modulesById.containsKey(mod.id)) {
          modulesById[mod.id] = mod;
          moduleRemap[mod.id] = mod.id;
        } else {
          final existing = modulesById[mod.id]!;
          if (existing.name.trim().toLowerCase() ==
              mod.name.trim().toLowerCase()) {
            moduleRemap[mod.id] = mod.id;
          } else {
            final disambiguatedId = _uniqueId(
              '${mod.id}_$featSlug',
              modulesById.keys.toSet(),
            );
            modulesById[disambiguatedId] = mod.copyWith(id: disambiguatedId);
            moduleRemap[mod.id] = disambiguatedId;
          }
        }
      }

      final requirementRemap = <String, String>{};
      for (final req in feat.cahierDesCharges.functionalRequirements) {
        final projectedId = usedReqIds.contains(req.id)
            ? _uniqueId('${req.id}_$featSlug', usedReqIds)
            : req.id;
        usedReqIds.add(projectedId);
        final mappedModuleId = moduleRemap[req.moduleId] ?? req.moduleId;
        final projectedCode =
            (entries.length > 1 &&
                req.code.trim().isNotEmpty &&
                functionalReqs.any(
                  (r) =>
                      r.code.trim().toLowerCase() ==
                      req.code.trim().toLowerCase(),
                ))
            ? '$featCode:${req.code.trim()}'
            : req.code;
        functionalReqs.add(
          req.copyWith(
            id: projectedId,
            code: projectedCode,
            moduleId: mappedModuleId,
          ),
        );
        requirementFeatureIds[projectedId] = <String>[feat.id];
        statesByArtifactId[projectedId] = [feat.implementationStateOf(req.id)];
        requirementRemap[req.id.trim().toLowerCase()] = projectedId;
        if (req.code.trim().isNotEmpty) {
          requirementRemap[req.code.trim().toLowerCase()] = projectedId;
        }
      }

      for (final uc in feat.cahierDesCharges.useCases) {
        useCasesById.putIfAbsent(uc.id, () => uc);
      }

      for (final nfr in feat.cahierDesCharges.nonFunctionalRequirements) {
        final key =
            '${nfr.category.name}|${nfr.title.trim().toLowerCase()}';
        final existingIdx = nfrIndexByKey[key];
        if (existingIdx == null) {
          final projectedId =
              nonFunctionalReqs.any((e) => e.id == nfr.id)
              ? _uniqueId(
                  '${nfr.id}_$featSlug',
                  nonFunctionalReqs.map((e) => e.id).toSet(),
                )
              : nfr.id;
          nfrIndexByKey[key] = nonFunctionalReqs.length;
          nonFunctionalReqs.add(nfr.copyWith(id: projectedId));
          nfrFeatureIds[projectedId] = <String>[feat.id];
          statesByArtifactId[projectedId] = [
            feat.implementationStateOf(nfr.id),
          ];
        } else {
          final existingId = nonFunctionalReqs[existingIdx].id;
          final list = nfrFeatureIds[existingId] ?? <String>[];
          if (!list.contains(feat.id)) list.add(feat.id);
          nfrFeatureIds[existingId] = list;
          statesByArtifactId[existingId]?.add(
            feat.implementationStateOf(nfr.id),
          );
        }
      }

      for (final bo in feat.businessObjects) {
        rawObjectDeclarations++;
        final key = _canonicalObjectKey(bo);
        (statesByObjectKey[key] ??= <ImplementationState>[]).add(
          feat.implementationStateOf(bo.id),
        );
        final agg = canonicalObjectsByKey[key];
        if (agg == null) {
          canonicalObjectsByKey[key] = _MutableObjectAggregate(
            canonicalKey: key,
            mergedObject: bo,
            sourceIds: <String>[bo.id],
            featureIds: <String>[feat.id],
            featureCodes: <String>[featCode],
            featureLabels: <String>[feat.displayLabel],
          );
        } else {
          agg.mergedObject = _mergeBusinessObjects(agg.mergedObject, bo);
          if (!agg.sourceIds.contains(bo.id)) agg.sourceIds.add(bo.id);
          if (!agg.featureIds.contains(feat.id)) {
            agg.featureIds.add(feat.id);
            agg.featureCodes.add(featCode);
            agg.featureLabels.add(feat.displayLabel);
          }
        }
      }

      for (final rule in feat.businessRules) {
        rulesById.putIfAbsent(rule.id, () => rule);
      }

      for (final esDoc in feat.eventStorming.documents) {
        final projectedDocId = usedEsDocIds.contains(esDoc.id)
            ? _uniqueId('${esDoc.id}_$featSlug', usedEsDocIds)
            : esDoc.id;
        usedEsDocIds.add(projectedDocId);
        final projectedDoc = projectedDocId == esDoc.id
            ? esDoc
            : esDoc.copyWith(id: projectedDocId);
        eventStormDocs.add(projectedDoc);
        for (final hsEntry in projectedDoc.allHotspots) {
          final hsKey = hsEntry.hotspot.id.trim();
          if (hsKey.isEmpty) continue;
          final owners = hotspotFeatureIds[hsKey] ?? <String>[];
          if (!owners.contains(feat.id)) owners.add(feat.id);
          hotspotFeatureIds[hsKey] = owners;
        }
      }

      // Impacts SI : identifiants toujours qualifiés par FEAT (`IMP-001` se répète).
      final impact = feat.impactAnalysis;
      if (impact.summary.trim().isNotEmpty) {
        impactSummaries.add('$featCode : ${impact.summary.trim()}');
      }
      for (final finding in impact.findings) {
        final projectedId = CostImpactLinks.qualifiedId(feat.id, finding.id);
        impactFindings.add(
          finding.copyWith(
            id: projectedId,
            code: CostImpactLinks.qualifiedCode(featCode, finding.code),
            linkedRequirementIds: [
              for (final ref in finding.linkedRequirementIds)
                requirementRemap[ref.trim().toLowerCase()] ?? ref,
            ],
          ),
        );
        impactFeatureIds[projectedId] = <String>[feat.id];
        statesByArtifactId[projectedId] = [
          feat.implementationStateOf(finding.id),
        ];
      }
      for (final similarity in impact.similarities) {
        impactSimilarities.add(
          similarity.copyWith(
            id: CostImpactLinks.qualifiedId(feat.id, similarity.id),
            code: CostImpactLinks.qualifiedCode(featCode, similarity.code),
          ),
        );
      }
      for (final risk in impact.risks) {
        impactRisks.add('$featCode : $risk');
      }

      for (final fix in feat.qaSpec.fixtures) {
        final projectedId = usedFixtureIds.contains(fix.id)
            ? _uniqueId('${fix.id}_$featSlug', usedFixtureIds)
            : fix.id;
        usedFixtureIds.add(projectedId);
        qaFixtures.add(fix.copyWith(id: projectedId));
      }

      for (final gf in feat.qaSpec.features) {
        final projectedId = usedQaFeatureIds.contains(gf.id)
            ? _uniqueId('${gf.id}_$featSlug', usedQaFeatureIds)
            : gf.id;
        usedQaFeatureIds.add(projectedId);
        final projectedCode =
            (entries.length > 1 &&
                gf.code.trim().isNotEmpty &&
                qaFeatures.any(
                  (existing) =>
                      existing.code.trim().toLowerCase() ==
                      gf.code.trim().toLowerCase(),
                ))
            ? '$featCode:${gf.code.trim()}'
            : gf.code;
        qaFeatures.add(
          gf.copyWith(
            id: projectedId,
            code: projectedCode,
            moduleId: moduleRemap[gf.moduleId] ?? gf.moduleId,
          ),
        );
        qaFeatureIdsMap[projectedId] = <String>[feat.id];
      }

      for (final suite in feat.qaSpec.tddSuites) {
        final projectedId = usedTddIds.contains(suite.id)
            ? _uniqueId('${suite.id}_$featSlug', usedTddIds)
            : suite.id;
        usedTddIds.add(projectedId);
        final projectedCode =
            (entries.length > 1 &&
                suite.code.trim().isNotEmpty &&
                tddSuites.any(
                  (existing) =>
                      existing.code.trim().toLowerCase() ==
                      suite.code.trim().toLowerCase(),
                ))
            ? '$featCode:${suite.code.trim()}'
            : suite.code;
        tddSuites.add(
          suite.copyWith(
            id: projectedId,
            code: projectedCode,
            moduleId: moduleRemap[suite.moduleId] ?? suite.moduleId,
          ),
        );
        tddSuiteFeatureIds[projectedId] = <String>[feat.id];
      }
    }

    // 5. Réutiliser la projection UX consolidée (routes/écrans/parcours sans collision).
    final uxProjection = UxProjectAggregator
        .buildWholeProjectProjectionWithOwnership(project);
    final screenFeatureIds = <String, List<String>>{};
    for (final screen in uxProjection.projectedProject.uxSpec.screens) {
      final owner = uxProjection.ownershipMap.ownerOfScreen(screen.id);
      if (owner != null) {
        screenFeatureIds[screen.id] = <String>[owner.featureId];
      }
    }

    final canonicalObjects = <ProjectMutualizedObjectInfo>[
      for (final agg in canonicalObjectsByKey.values)
        ProjectMutualizedObjectInfo(
          canonicalObject: agg.mergedObject,
          canonicalKey: agg.canonicalKey,
          sourceObjectIds: agg.sourceIds,
          featureIds: agg.featureIds,
          featureCodes: agg.featureCodes,
          featureLabels: agg.featureLabels,
        ),
    ];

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
      functionalRequirements: functionalReqs,
      useCases: useCasesById.values.toList(),
      nonFunctionalRequirements: nonFunctionalReqs,
    );

    final consolidatedQa = QaForgeSpec(
      currentStage: activeFeat.qaSpec.currentStage,
      gherkinLanguage: activeFeat.qaSpec.gherkinLanguage,
      fixtures: qaFixtures,
      features: qaFeatures,
      tddSuites: tddSuites,
    );

    final projectedActiveFeature = activeFeat.copyWith(
      vision: consolidatedVision,
      cahierDesCharges: consolidatedCdc,
      eventStorming: EventStormingSpec(documents: eventStormDocs),
      impactAnalysis: ImpactAnalysisSpec(
        summary: impactSummaries.join('\n'),
        findings: impactFindings,
        similarities: impactSimilarities,
        risks: impactRisks,
        lastAnalyzedAt: activeFeat.impactAnalysis.lastAnalyzedAt,
      ),
      businessObjects: [for (final o in canonicalObjects) o.canonicalObject],
      implementationStates: {
        for (final entry in statesByArtifactId.entries)
          entry.key: ImplementationState.combine(entry.value),
        for (final o in canonicalObjects)
          o.canonicalObject.id: ImplementationState.combine(
            statesByObjectKey[o.canonicalKey] ?? const [],
          ),
      },
      businessRules: rulesById.values.toList(),
      uxSpec: uxProjection.projectedProject.uxSpec,
      qaSpec: consolidatedQa,
      costSpec: project.projectCostSpec,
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

    final projectedProject = project.copyWith(
      initiatives: projectedInitiatives,
      updatedAt: project.updatedAt,
    );

    final report = CostMutualizationReport(
      totalScopedFeatures: entries.length,
      rawBusinessObjectDeclarations: rawObjectDeclarations,
      canonicalObjects: canonicalObjects,
      featuresWithCostCount: featuresWithCostCount,
      totalPerFeatureWbsCount: totalPerFeatureWbs,
      totalPerFeatureRunCount: totalPerFeatureRun,
      totalPerFeatureRiskCount: totalPerFeatureRisk,
      requirementFeatureIds: requirementFeatureIds,
      nfrFeatureIds: nfrFeatureIds,
      screenFeatureIds: screenFeatureIds,
      qaFeatureIdsMap: qaFeatureIdsMap,
      tddSuiteFeatureIds: tddSuiteFeatureIds,
      impactFeatureIds: impactFeatureIds,
      hotspotFeatureIds: hotspotFeatureIds,
      featureCodeById: featureCodeById,
    );

    return CostWholeProjectProjectionResult(
      projectedProject: projectedProject,
      report: report,
    );
  }

  /// Importe et consolide de manière non destructive et idempotente les chiffrages
  /// unitaires existants des features ([SpecFeatureSpec.costSpec]) dans
  /// [SpecForgeProject.projectCostSpec] tout en dédupliquant :
  /// - les lots `dataModel` couvrant des objets métiers mutualisés entre features ;
  /// - les postes Run OPEX d'infrastructure / MCO partagés ;
  /// - les risques budgétaires redondants (même hotspot ou même intitulé).
  static CostConsolidationResult consolidateFromFeatures(
    SpecForgeProject project, {
    EnterpriseRateCard? enterpriseRateCard,
  }) {
    final entries = scopedFeatures(project);
    final projection = buildWholeProjectProjectionWithReport(project);
    final report = projection.report;

    var workingSpec = project.projectCostSpec;

    // Initialiser la grille TJM & hypothèses depuis la 1ère feature chiffrée (ou RateCard) si vierge.
    if (!workingSpec.hasCustomAssumptions &&
        workingSpec.wbsItems.isEmpty &&
        workingSpec.runItems.isEmpty) {
      CostForgeSpec? seedAssumptions;
      for (final (_, feat) in entries) {
        if (feat.costSpec.hasCustomAssumptions ||
            feat.costSpec.wbsItems.isNotEmpty) {
          seedAssumptions = feat.costSpec;
          break;
        }
      }
      if (seedAssumptions != null) {
        workingSpec = workingSpec.copyWith(
          currency: seedAssumptions.currency,
          hoursPerDay: seedAssumptions.hoursPerDay,
          deliveryMode: seedAssumptions.deliveryMode,
          targetUsersCount: seedAssumptions.targetUsersCount,
          profiles: seedAssumptions.profiles,
          tshirtPresets: seedAssumptions.tshirtPresets,
          transverseRatios: seedAssumptions.transverseRatios,
          aiProductivity: seedAssumptions.aiProductivity,
          assumptionsNotes: seedAssumptions.assumptionsNotes,
        );
      } else if (enterpriseRateCard != null) {
        workingSpec = workingSpec.applyEnterpriseRateCard(enterpriseRateCard);
      }
    }

    final nextWbs = List<CostWbsItemSpec>.from(workingSpec.wbsItems);
    final nextRun = List<CostRunItemSpec>.from(workingSpec.runItems);
    final nextRisks = List<CostRiskItemSpec>.from(workingSpec.riskItems);

    final usedWbsIds = <String>{for (final w in nextWbs) w.id};
    final usedWbsCodes = <String>{
      for (final w in nextWbs) w.code.trim().toUpperCase(),
    };
    var wbsCounter = _maxSequenceNumber(
      nextWbs.map((w) => w.code),
      _wbsCodeRegex,
    );

    final usedRunIds = <String>{for (final r in nextRun) r.id};
    final usedRunCodes = <String>{
      for (final r in nextRun) r.code.trim().toUpperCase(),
    };
    var runCounter = _maxSequenceNumber(
      nextRun.map((r) => r.code),
      _runCodeRegex,
    );

    final usedRiskIds = <String>{for (final r in nextRisks) r.id};
    final usedRiskCodes = <String>{
      for (final r in nextRisks) r.code.trim().toUpperCase(),
    };
    var riskCounter = _maxSequenceNumber(
      nextRisks.map((r) => r.code),
      _riskCodeRegex,
    );

    // Suivi des objets métiers canoniques déjà couverts par un lot `dataModel` dans `nextWbs`.
    final dataModelWbsIndexByCanonicalKey = <String, int>{};
    for (var i = 0; i < nextWbs.length; i++) {
      final item = nextWbs[i];
      if (item.discipline != CostDiscipline.dataModel) continue;
      for (final ref in item.businessObjectIds) {
        final canonical = report.findCanonicalObject(ref);
        if (canonical != null) {
          dataModelWbsIndexByCanonicalKey.putIfAbsent(
            canonical.canonicalKey,
            () => i,
          );
        }
      }
    }

    // Suivi des actifs SI déjà portés par un lot d'impact dans `nextWbs`.
    final assetKeyByImpactRef = <String, String>{
      for (final finding
          in projection.projectedProject.impactAnalysis.findings)
        finding.id: ProjectSiImpactAggregator.assetKeyFor(finding),
    };
    String? singleAssetKeyOf(CostWbsItemSpec item) {
      if (!CostImpactLinks.isPureImpactLot(item)) return null;
      final keys = <String?>{
        for (final ref in item.impactFindingIds) assetKeyByImpactRef[ref],
      };
      return keys.length == 1 ? keys.single : null;
    }

    final impactWbsIndexByAssetKey = <String, int>{};
    for (var i = 0; i < nextWbs.length; i++) {
      final assetKey = singleAssetKeyOf(nextWbs[i]);
      if (assetKey != null) {
        impactWbsIndexByAssetKey.putIfAbsent(assetKey, () => i);
      }
    }

    var importedFeatureCount = 0;
    var addedWbs = 0;
    var mergedDuplicateWbs = 0;
    var savedDays = 0.0;
    final deduplicatedObjNames = <String>{};
    var addedRun = 0;
    var deduplicatedRun = 0;
    var addedRisks = 0;
    var deduplicatedRisks = 0;

    for (final (_, feat) in entries) {
      final fc = feat.costSpec;
      if (fc.wbsItems.isEmpty && fc.runItems.isEmpty && fc.riskItems.isEmpty) {
        continue;
      }
      importedFeatureCount++;
      final featCode = report.featureCodeById[feat.id] ?? feat.id;
      final featSlug = SpecStorageSlug.slugify(
        featCode,
        fallback: 'feat',
        maxLength: 20,
      );

      // --- 1. Consolidation WBS avec déduplication des objets métiers mutualisés ---
      for (final featureItem in fc.wbsItems) {
        // Les références d'impact, locales à la FEAT, sont qualifiées pour le projet.
        final rawItem = featureItem.impactFindingIds.isEmpty
            ? featureItem
            : featureItem.copyWith(
                impactFindingIds: <String>{
                  for (final ref in featureItem.impactFindingIds)
                    _qualifyImpactRef(feat, ref),
                }.toList(),
              );
        final projectedIdHint = '${rawItem.id}_$featSlug';
        // Idempotence : ignorer un lot déjà consolidé depuis la même feature.
        final alreadyImported = nextWbs.any(
          (existing) =>
              existing.id == projectedIdHint ||
              (existing.featureIds.contains(feat.id) &&
                  _normalizeLabel(existing.title) ==
                      _normalizeLabel(rawItem.title)),
        );
        if (alreadyImported) continue;

        // Résoudre les objets métiers vers leurs clés/IDs canoniques.
        final canonicalInfos = <ProjectMutualizedObjectInfo>[];
        final resolvedObjIds = <String>[];
        for (final ref in rawItem.businessObjectIds) {
          final info = report.findCanonicalObject(ref);
          if (info != null) {
            if (!canonicalInfos.any(
              (c) => c.canonicalKey == info.canonicalKey,
            )) {
              canonicalInfos.add(info);
            }
            if (!resolvedObjIds.contains(info.canonicalObject.id)) {
              resolvedObjIds.add(info.canonicalObject.id);
            }
          } else if (!resolvedObjIds.contains(ref)) {
            resolvedObjIds.add(ref);
          }
        }

        // Déterminer les features concernées (inclut les features partageant un objet mutualisé en Data).
        final itemFeatureIds = <String>{feat.id, ...rawItem.featureIds};
        var itemIsSharedCore = rawItem.isSharedCore;
        if (rawItem.discipline == CostDiscipline.dataModel) {
          for (final info in canonicalInfos) {
            if (info.isMutualized) {
              itemIsSharedCore = true;
              itemFeatureIds.addAll(info.featureIds);
            }
          }
        }

        // Vérifier le recouvrement `dataModel` sur des objets métiers canoniques déjà chiffrés.
        if (rawItem.discipline == CostDiscipline.dataModel &&
            canonicalInfos.isNotEmpty) {
          final alreadyCoveredInfos = <ProjectMutualizedObjectInfo>[];
          final uncoveredInfos = <ProjectMutualizedObjectInfo>[];
          for (final info in canonicalInfos) {
            if (dataModelWbsIndexByCanonicalKey.containsKey(
              info.canonicalKey,
            )) {
              alreadyCoveredInfos.add(info);
            } else {
              uncoveredInfos.add(info);
            }
          }

          if (alreadyCoveredInfos.isNotEmpty) {
            for (final info in alreadyCoveredInfos) {
              deduplicatedObjNames.add(info.canonicalObject.name);
              final targetIdx =
                  dataModelWbsIndexByCanonicalKey[info.canonicalKey]!;
              final target = nextWbs[targetIdx];
              final mergedFeatures = <String>{
                ...target.featureIds,
                feat.id,
                ...info.featureIds,
              }.toList();
              final mergedReqs = <String>{
                ...target.requirementIds,
                if (uncoveredInfos.isEmpty) ...rawItem.requirementIds,
              }.toList();
              final mergedTdds = <String>{
                ...target.tddSuiteIds,
                if (uncoveredInfos.isEmpty) ...rawItem.tddSuiteIds,
              }.toList();

              if (uncoveredInfos.isEmpty) {
                // Tous les objets de ce lot sont déjà couverts : fusion pure sans double comptage.
                final keepLargerEffort =
                    rawItem.expectedDays > target.expectedDays;
                nextWbs[targetIdx] = target.copyWith(
                  featureIds: mergedFeatures,
                  isSharedCore: true,
                  requirementIds: mergedReqs,
                  tddSuiteIds: mergedTdds,
                  tshirtSize: keepLargerEffort
                      ? rawItem.tshirtSize
                      : target.tshirtSize,
                  optimisticDays: keepLargerEffort
                      ? rawItem.optimisticDays
                      : target.optimisticDays,
                  mostLikelyDays: keepLargerEffort
                      ? rawItem.mostLikelyDays
                      : target.mostLikelyDays,
                  pessimisticDays: keepLargerEffort
                      ? rawItem.pessimisticDays
                      : target.pessimisticDays,
                );
              } else {
                // Recouvrement partiel : on rattache la feature au lot socle existant.
                nextWbs[targetIdx] = target.copyWith(
                  featureIds: mergedFeatures,
                  isSharedCore: true,
                );
              }
            }

            if (uncoveredInfos.isEmpty) {
              mergedDuplicateWbs++;
              savedDays += rawItem.expectedDays;
              continue;
            }

            // Recouvrement partiel : on crée un lot réduit aux seuls objets non couverts.
            final ratio =
                uncoveredInfos.length / canonicalInfos.length.toDouble();
            final scaledO = _roundHalfDay(rawItem.optimisticDays * ratio);
            final scaledM = math.max(
              scaledO,
              _roundHalfDay(rawItem.mostLikelyDays * ratio),
            );
            final scaledP = math.max(
              scaledM,
              _roundHalfDay(rawItem.pessimisticDays * ratio),
            );
            final reducedDays = math.max(
              0.0,
              rawItem.expectedDays -
                  ((scaledO + 4.0 * scaledM + scaledP) / 6.0),
            );
            savedDays += reducedDays;

            final code = _nextCode('WBS', () => ++wbsCounter, usedWbsCodes);
            final id = _uniqueId(projectedIdHint, usedWbsIds);
            final resolvedProfileId =
                workingSpec.findProfile(rawItem.profileId)?.id ??
                workingSpec.resolveProfileForDiscipline(rawItem.discipline).id;
            final dedupNote =
                'Objets mutualisés déjà chiffrés dans le socle exclus : '
                '${alreadyCoveredInfos.map((e) => e.canonicalObject.name).join(', ')}.';
            final newItem = rawItem.copyWith(
              id: id,
              code: code,
              profileId: resolvedProfileId,
              tshirtSize: CostTShirtSize.custom,
              optimisticDays: scaledO,
              mostLikelyDays: scaledM,
              pessimisticDays: scaledP,
              description: rawItem.description.isEmpty
                  ? dedupNote
                  : '${rawItem.description}\n$dedupNote',
              businessObjectIds: [
                for (final info in uncoveredInfos) info.canonicalObject.id,
              ],
              featureIds: <String>{
                feat.id,
                for (final info in uncoveredInfos) ...info.featureIds,
              }.toList(),
              isSharedCore: uncoveredInfos.any((i) => i.isMutualized),
            );
            final newIdx = nextWbs.length;
            nextWbs.add(newItem);
            for (final info in uncoveredInfos) {
              dataModelWbsIndexByCanonicalKey.putIfAbsent(
                info.canonicalKey,
                () => newIdx,
              );
            }
            addedWbs++;
            continue;
          }
        }

        // Même actif SI impacté par plusieurs features : un seul lot, charge la plus forte.
        final impactAssetKey = singleAssetKeyOf(rawItem);
        final impactTargetIdx = impactAssetKey == null
            ? null
            : impactWbsIndexByAssetKey[impactAssetKey];
        if (impactTargetIdx != null) {
          final target = nextWbs[impactTargetIdx];
          final heavier = rawItem.expectedDays > target.expectedDays
              ? rawItem
              : target;
          final mergedFeatures = <String>{
            ...target.featureIds,
            ...itemFeatureIds,
          }.toList();
          nextWbs[impactTargetIdx] = target.copyWith(
            impactFindingIds: <String>{
              ...target.impactFindingIds,
              ...rawItem.impactFindingIds,
            }.toList(),
            featureIds: mergedFeatures,
            isSharedCore: target.isSharedCore || mergedFeatures.length > 1,
            priority: rawItem.priority.index < target.priority.index
                ? rawItem.priority
                : target.priority,
            tshirtSize: heavier.tshirtSize,
            optimisticDays: heavier.optimisticDays,
            mostLikelyDays: heavier.mostLikelyDays,
            pessimisticDays: heavier.pessimisticDays,
          );
          mergedDuplicateWbs++;
          savedDays += math.min(rawItem.expectedDays, target.expectedDays);
          continue;
        }

        // Ajout standard du lot WBS au niveau projet.
        final code = _nextCode('WBS', () => ++wbsCounter, usedWbsCodes);
        final id = _uniqueId(projectedIdHint, usedWbsIds);
        final resolvedProfileId =
            workingSpec.findProfile(rawItem.profileId)?.id ??
            workingSpec.resolveProfileForDiscipline(rawItem.discipline).id;
        final newItem = rawItem.copyWith(
          id: id,
          code: code,
          profileId: resolvedProfileId,
          businessObjectIds: resolvedObjIds,
          featureIds: itemFeatureIds.toList(),
          isSharedCore: itemIsSharedCore || itemFeatureIds.length > 1,
        );
        final newIdx = nextWbs.length;
        nextWbs.add(newItem);
        if (impactAssetKey != null) {
          impactWbsIndexByAssetKey[impactAssetKey] = newIdx;
        }
        if (newItem.discipline == CostDiscipline.dataModel) {
          for (final info in canonicalInfos) {
            dataModelWbsIndexByCanonicalKey.putIfAbsent(
              info.canonicalKey,
              () => newIdx,
            );
          }
        }
        addedWbs++;
      }

      // --- 2. Consolidation Run OPEX (mutualisation des socles Cloud/DB/MCO) ---
      for (final rawRun in fc.runItems) {
        final matchIdx = _findMatchingRunIndex(nextRun, rawRun);
        if (matchIdx >= 0) {
          final existing = nextRun[matchIdx];
          // Conserver la capacité la plus dimensionnante sans sommer 2 fois la Prod/MCO.
          if (rawRun.monthlyCost > existing.monthlyCost) {
            nextRun[matchIdx] = existing.copyWith(
              unitCost: rawRun.unitCost,
              quantity: rawRun.quantity,
              billingCycle: rawRun.billingCycle,
              annualGrowthPct: math.max(
                existing.annualGrowthPct,
                rawRun.annualGrowthPct,
              ),
            );
          }
          deduplicatedRun++;
          continue;
        }
        final code = _nextCode('RUN', () => ++runCounter, usedRunCodes);
        final id = _uniqueId('${rawRun.id}_$featSlug', usedRunIds);
        nextRun.add(rawRun.copyWith(id: id, code: code));
        addedRun++;
      }

      // --- 3. Consolidation Risques EMV (fusion par hotspot ou titre normalisé) ---
      for (final rawRisk in fc.riskItems) {
        final matchIdx = _findMatchingRiskIndex(nextRisks, rawRisk);
        if (matchIdx >= 0) {
          final existing = nextRisks[matchIdx];
          final mergedFeatures = <String>{
            ...existing.featureIds,
            feat.id,
            ...rawRisk.featureIds,
          }.toList();
          final mergedReqs = <String>{
            ...existing.linkedRequirementIds,
            ...rawRisk.linkedRequirementIds,
          }.toList();
          nextRisks[matchIdx] = existing.copyWith(
            featureIds: mergedFeatures,
            linkedRequirementIds: mergedReqs,
            probabilityPct: math.max(
              existing.probabilityPct,
              rawRisk.probabilityPct,
            ),
            impactDays: math.max(existing.impactDays, rawRisk.impactDays),
            fixedCostImpact: math.max(
              existing.fixedCostImpact,
              rawRisk.fixedCostImpact,
            ),
          );
          deduplicatedRisks++;
          continue;
        }
        final code = _nextCode('RSK', () => ++riskCounter, usedRiskCodes);
        final id = _uniqueId('${rawRisk.id}_$featSlug', usedRiskIds);
        final resolvedProfileId =
            workingSpec.findProfile(rawRisk.profileId)?.id ??
            workingSpec.resolveProfileForDiscipline(CostDiscipline.backend).id;
        nextRisks.add(
          rawRisk.copyWith(
            id: id,
            code: code,
            profileId: resolvedProfileId,
            featureIds: <String>{feat.id, ...rawRisk.featureIds}.toList(),
          ),
        );
        addedRisks++;
      }
    }

    final nextSpec = workingSpec.copyWith(
      wbsItems: nextWbs,
      runItems: nextRun,
      riskItems: nextRisks,
    );

    return CostConsolidationResult(
      spec: nextSpec,
      importedFeatureCount: importedFeatureCount,
      addedWbsCount: addedWbs,
      mergedDuplicateWbsCount: mergedDuplicateWbs,
      deduplicatedBusinessObjectNames: deduplicatedObjNames.toList()..sort(),
      addedRunCount: addedRun,
      deduplicatedRunCount: deduplicatedRun,
      addedRiskCount: addedRisks,
      deduplicatedRiskCount: deduplicatedRisks,
      savedDaysFromDeduplication: savedDays,
    );
  }

  static String _qualifyImpactRef(SpecFeatureSpec feature, String ref) {
    for (final finding in feature.impactAnalysis.findings) {
      if (CostImpactLinks.matchesRef(finding, ref)) {
        return CostImpactLinks.qualifiedId(feature.id, finding.id);
      }
    }
    return ref;
  }

  static String _canonicalObjectKey(BusinessObjectSpec bo) {
    final tech = bo.technicalName.trim().toLowerCase();
    if (tech.isNotEmpty) return tech;
    final id = bo.id.trim().toLowerCase();
    if (id.isNotEmpty) return id;
    return bo.name.trim().toLowerCase();
  }

  static BusinessObjectSpec _mergeBusinessObjects(
    BusinessObjectSpec base,
    BusinessObjectSpec extra,
  ) {
    final attrs = List<BusinessAttribute>.from(base.attributes);
    final attrKeys = <String>{
      for (final a in attrs) a.name.trim().toLowerCase(),
    };
    for (final a in extra.attributes) {
      if (attrKeys.add(a.name.trim().toLowerCase())) {
        attrs.add(a);
      }
    }
    final rels = List<BusinessRelation>.from(base.relations);
    final relKeys = <String>{
      for (final r in rels)
        '${r.name.trim().toLowerCase()}->${r.targetObjectId.trim().toLowerCase()}',
    };
    for (final r in extra.relations) {
      final k =
          '${r.name.trim().toLowerCase()}->${r.targetObjectId.trim().toLowerCase()}';
      if (relKeys.add(k)) {
        rels.add(r);
      }
    }
    final states = List<LifecycleState>.from(base.lifecycleStates);
    final stateNames = <String>{
      for (final s in states) s.name.trim().toLowerCase(),
    };
    for (final s in extra.lifecycleStates) {
      if (stateNames.add(s.name.trim().toLowerCase())) {
        states.add(s);
      }
    }
    return base.copyWith(
      description: base.description.trim().isNotEmpty
          ? base.description
          : extra.description,
      attributes: attrs,
      relations: rels,
      lifecycleStates: states,
    );
  }

  static int _findMatchingRunIndex(
    List<CostRunItemSpec> existing,
    CostRunItemSpec candidate,
  ) {
    final candNorm = _normalizeLabel(candidate.name);
    for (var i = 0; i < existing.length; i++) {
      final item = existing[i];
      if (item.category != candidate.category ||
          item.environment != candidate.environment) {
        continue;
      }
      if (_normalizeLabel(item.name) == candNorm) return i;
      // Pour les postes socles uniques par (catégorie, environnement), mutualiser automatiquement.
      if (candidate.category == CostRunCategory.cloudInfra ||
          candidate.category == CostRunCategory.databaseStorage ||
          candidate.category == CostRunCategory.supportTma ||
          candidate.category == CostRunCategory.securityCompliance) {
        return i;
      }
    }
    return -1;
  }

  static int _findMatchingRiskIndex(
    List<CostRiskItemSpec> existing,
    CostRiskItemSpec candidate,
  ) {
    final candHotspot = candidate.linkedHotspotId.trim().toLowerCase();
    final candTitle = _normalizeLabel(candidate.title);
    for (var i = 0; i < existing.length; i++) {
      final item = existing[i];
      if (candHotspot.isNotEmpty &&
          item.linkedHotspotId.trim().toLowerCase() == candHotspot) {
        return i;
      }
      if (_normalizeLabel(item.title) == candTitle) {
        return i;
      }
    }
    return -1;
  }

  static String _normalizeLabel(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static double _roundHalfDay(double value) {
    if (!value.isFinite || value <= 0.0) return 0.5;
    final rounded = (value * 2.0).round() / 2.0;
    return rounded < 0.5 ? 0.5 : rounded;
  }

  static int _maxSequenceNumber(Iterable<String> codes, RegExp pattern) {
    var maxNum = 0;
    for (final code in codes) {
      final match = pattern.firstMatch(code.trim());
      if (match != null) {
        final parsed = int.tryParse(match.group(1)!) ?? 0;
        if (parsed > maxNum) maxNum = parsed;
      }
    }
    return maxNum;
  }

  static String _nextCode(
    String prefix,
    int Function() nextSeq,
    Set<String> usedCodes,
  ) {
    String code;
    do {
      final num = nextSeq();
      code = '$prefix-${num.toString().padLeft(3, '0')}';
    } while (!usedCodes.add(code.toUpperCase()));
    return code;
  }

  static String _uniqueId(String base, Set<String> usedIds) {
    if (usedIds.add(base)) return base;
    var index = 2;
    while (!usedIds.add('${base}_$index')) {
      index++;
    }
    return '${base}_$index';
  }
}

class _MutableObjectAggregate {
  _MutableObjectAggregate({
    required this.canonicalKey,
    required this.mergedObject,
    required this.sourceIds,
    required this.featureIds,
    required this.featureCodes,
    required this.featureLabels,
  });

  final String canonicalKey;
  BusinessObjectSpec mergedObject;
  final List<String> sourceIds;
  final List<String> featureIds;
  final List<String> featureCodes;
  final List<String> featureLabels;
}
