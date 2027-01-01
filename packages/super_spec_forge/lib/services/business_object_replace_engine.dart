/// Moteur déterministe de remplacement ou fusion 3-voies ciblé d'un objet
/// métier Spec existant depuis un candidat similaire (Domaine Design, Feature
/// sœur ou autre projet du workspace), avec conservation d'ID Spec, recâblage
/// ou remplacement en cascade des sous-objets référencés, propagation aux
/// Features partageant l'objet, import optionnel des règles de gestion Design
/// et synchronisation bidirectionnelle de `SpecOriginBaseline`
/// ([BusinessObjectReplaceEngine], [TargetObjectReplaceRequest],
/// [TargetObjectReplacePreview], [TargetObjectReplaceResult]).
library;

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import 'business_object_similarity_analyzer.dart';
import 'feature_object_sync_engine.dart';
import 'spec_design_merge_engine.dart';
import 'spec_design_promoter.dart';

/// Cible d'une Feature sœur partageant le même objet métier dans le projet actif.
@immutable
class SharedFeatureObjectTarget {
  /// Construit une cible de propagation vers une Feature sœur.
  const SharedFeatureObjectTarget({
    required this.featureId,
    required this.featureLabel,
    required this.objectId,
    required this.objectName,
  });

  /// Identifiant de la Feature sœur.
  final String featureId;

  /// Libellé affichable de la Feature (`FEAT-02 · ...`).
  final String featureLabel;

  /// Identifiant de l'objet correspondant dans cette Feature.
  final String objectId;

  /// Nom affiché de l'objet dans cette Feature.
  final String objectName;
}

/// Requête immuable de remplacement ou fusion d'un objet Spec existant depuis
/// un [SimilarObjectMatch].
@immutable
class TargetObjectReplaceRequest {
  /// Crée une requête de remplacement / fusion ciblé.
  TargetObjectReplaceRequest({
    required this.targetObjectId,
    required this.sourceMatch,
    this.resolution = FeatureObjectSyncResolution.overwriteFromSource,
    this.adoptSourceIdentity = false,
    this.preserveSpecDescriptionNotes = true,
    Map<String, SubObjectResolutionAction> subObjectActions =
        const <String, SubObjectResolutionAction>{},
    this.importMissingDesignBusinessRules = false,
    this.syncDesignSpecOriginBaseline = true,
    Set<String> propagateToFeatureIds = const <String>{},
  }) : subObjectActions = Map<String, SubObjectResolutionAction>.unmodifiable(
         subObjectActions,
       ),
       propagateToFeatureIds = Set<String>.unmodifiable(propagateToFeatureIds);

  /// Identifiant de l'objet Spec courant à mettre à jour (conservé à l'identique).
  final String targetObjectId;

  /// Candidat similaire choisi comme source.
  final SimilarObjectMatch sourceMatch;

  /// Stratégie appliquée : remplacement complet du contenu (défaut) ou fusion 3-voies.
  final FeatureObjectSyncResolution resolution;

  /// Si vrai, adopte le `technicalName` et le `name` du candidat source.
  final bool adoptSourceIdentity;

  /// Si vrai, préserve les notes/invariants/alias de la description Spec existante.
  final bool preserveSpecDescriptionNotes;

  /// Action retenue par sous-objet référencé (`sourceCandidateKey -> action`).
  final Map<String, SubObjectResolutionAction> subObjectActions;

  /// Si vrai et source Design, importe les règles de gestion (`RG`) manquantes du contrat.
  final bool importMissingDesignBusinessRules;

  /// Si vrai et source Design, initialise `ContractDetails.specOrigin` si absent.
  final bool syncDesignSpecOriginBaseline;

  /// Identifiants des Features sœurs vers lesquelles propager la même opération.
  final Set<String> propagateToFeatureIds;
}

/// Aperçu détaillé et sans effet de bord d'un [TargetObjectReplaceRequest].
@immutable
class TargetObjectReplacePreview {
  /// Crée un aperçu de remplacement ciblé.
  TargetObjectReplacePreview({
    required this.beforeObject,
    required this.afterObject,
    List<String> addedAttributes = const <String>[],
    List<String> updatedAttributes = const <String>[],
    List<String> removedAttributes = const <String>[],
    this.subObjectsToImportCount = 0,
    this.subObjectsToCascadeCount = 0,
    this.subObjectsToRewireCount = 0,
    this.unresolvedExternalRefCount = 0,
    this.designRulesToImportCount = 0,
    List<SharedFeatureObjectTarget> sharedFeatureTargets =
        const <SharedFeatureObjectTarget>[],
    List<String> localImpactedWarnings = const <String>[],
  }) : addedAttributes = List<String>.unmodifiable(addedAttributes),
       updatedAttributes = List<String>.unmodifiable(updatedAttributes),
       removedAttributes = List<String>.unmodifiable(removedAttributes),
       sharedFeatureTargets = List<SharedFeatureObjectTarget>.unmodifiable(
         sharedFeatureTargets,
       ),
       localImpactedWarnings = List<String>.unmodifiable(localImpactedWarnings);

  /// Objet Spec courant avant opération.
  final BusinessObjectSpec beforeObject;

  /// Objet Spec résultant après opération.
  final BusinessObjectSpec afterObject;

  /// Noms des attributs ajoutés.
  final List<String> addedAttributes;

  /// Noms des attributs modifiés / retypés / enrichis.
  final List<String> updatedAttributes;

  /// Noms des attributs supprimés.
  final List<String> removedAttributes;

  /// Sous-objets qui seront créés dans la Feature.
  final int subObjectsToImportCount;

  /// Sous-objets existants qui seront remplacés en cascade.
  final int subObjectsToCascadeCount;

  /// Sous-objets existants qui seront simplement recâblés.
  final int subObjectsToRewireCount;

  /// Nombre de références externes non résolues converties en identifiant scalaire.
  final int unresolvedExternalRefCount;

  /// Nombre de règles de gestion (`RG`) Design qui seront importées.
  final int designRulesToImportCount;

  /// Autres Features du projet partageant cet objet (éligibles à la propagation).
  final List<SharedFeatureObjectTarget> sharedFeatureTargets;

  /// Avertissements sur les règles / écrans locaux pouvant être impactés.
  final List<String> localImpactedWarnings;

  /// Indique si au moins une modification sera appliquée.
  bool get hasChanges =>
      beforeObject != afterObject ||
      subObjectsToImportCount > 0 ||
      subObjectsToCascadeCount > 0 ||
      designRulesToImportCount > 0;
}

/// Résultat validé d'un remplacement / fusion ciblé.
@immutable
class TargetObjectReplaceResult {
  /// Crée un résultat de remplacement ciblé.
  const TargetObjectReplaceResult({
    required this.updatedProject,
    this.updatedCatalog,
    required this.updatedObject,
    this.importedSubObjectsCount = 0,
    this.cascadeReplacedSubObjectsCount = 0,
    this.rewiredSubObjectsCount = 0,
    this.importedRulesCount = 0,
    this.propagatedFeatureCount = 0,
    this.linkedDesignSpecOriginsCount = 0,
  });

  /// Projet Spec mis à jour et validé.
  final SpecForgeProject updatedProject;

  /// Catalogue Design mis à jour (uniquement si un `SpecOriginBaseline` a été initialisé).
  final DomainCatalog? updatedCatalog;

  /// Objet Spec cible mis à jour dans la Feature active.
  final BusinessObjectSpec updatedObject;

  /// Nombre de nouveaux sous-objets importés.
  final int importedSubObjectsCount;

  /// Nombre de sous-objets existants remplacés en cascade.
  final int cascadeReplacedSubObjectsCount;

  /// Nombre de sous-objets existants recâblés.
  final int rewiredSubObjectsCount;

  /// Nombre de règles de gestion (`RG`) importées depuis le contrat Design.
  final int importedRulesCount;

  /// Nombre de Features sœurs également mises à jour par propagation.
  final int propagatedFeatureCount;

  /// Nombre de contrats Design reliés via `SpecOriginBaseline`.
  final int linkedDesignSpecOriginsCount;

  /// Résumé français concis pour notification `SnackBar`.
  String formatSummary() {
    final parts = <String>[
      '« ${updatedObject.name} » mis à jour (${updatedObject.totalAttributeCount} attribut(s))',
      if (importedSubObjectsCount > 0)
        '+$importedSubObjectsCount sous-objet(s) importé(s)',
      if (cascadeReplacedSubObjectsCount > 0)
        '$cascadeReplacedSubObjectsCount sous-objet(s) remplacé(s) en cascade',
      if (importedRulesCount > 0) '+$importedRulesCount RG importée(s)',
      if (propagatedFeatureCount > 0)
        'propagé à $propagatedFeatureCount autre(s) Feature(s)',
      if (linkedDesignSpecOriginsCount > 0) 'lien Spec ↔ Design établi',
    ];
    return '${parts.join(' · ')}.';
  }
}

/// Moteur pur de remplacement et de fusion ciblée sur un objet Spec existant.
abstract final class BusinessObjectReplaceEngine {
  /// Recherche les autres Features du [project] actif qui partagent l'objet
  /// [targetObject] (même `id`, même `technicalName`, ou même racine technique).
  static List<SharedFeatureObjectTarget> findSharedFeatureTargets({
    required SpecForgeProject project,
    required BusinessObjectSpec targetObject,
    String? excludeFeatureId,
  }) {
    final excluded = excludeFeatureId ?? project.activeFeatureId;
    final targetTechLower = targetObject.technicalName.trim().toLowerCase();
    final targetRoot = BusinessObjectSimilarityAnalyzer.normalizeTechnicalRoot(
      targetObject.technicalName.isNotEmpty
          ? targetObject.technicalName
          : targetObject.name,
    );
    final out = <SharedFeatureObjectTarget>[];
    for (final feature in project.allFeatures) {
      if (feature.id == excluded) continue;
      if (feature.effectiveStatus.isExcluded) continue;
      BusinessObjectSpec? match;
      for (final obj in feature.businessObjects) {
        if (obj.id == targetObject.id ||
            (targetTechLower.isNotEmpty &&
                obj.technicalName.trim().toLowerCase() == targetTechLower)) {
          match = obj;
          break;
        }
      }
      if (match == null && targetRoot.length >= 4) {
        for (final obj in feature.businessObjects) {
          final root = BusinessObjectSimilarityAnalyzer.normalizeTechnicalRoot(
            obj.technicalName.isNotEmpty ? obj.technicalName : obj.name,
          );
          if (root == targetRoot) {
            match = obj;
            break;
          }
        }
      }
      if (match != null) {
        out.add(
          SharedFeatureObjectTarget(
            featureId: feature.id,
            featureLabel: feature.displayLabel,
            objectId: match.id,
            objectName: match.name,
          ),
        );
      }
    }
    return List<SharedFeatureObjectTarget>.unmodifiable(out);
  }

  /// Calcule sans effet de bord l'aperçu détaillé d'un remplacement/fusion.
  static TargetObjectReplacePreview preview({
    required SpecForgeProject project,
    DomainCatalog? domainCatalog,
    required TargetObjectReplaceRequest request,
    String? targetFeatureId,
  }) {
    final feature = targetFeatureId == null
        ? project.activeFeature
        : (project.featureById(targetFeatureId) ?? project.activeFeature);
    final beforeObj = feature.businessObjects
        .where((o) => o.id == request.targetObjectId)
        .firstOrNull;
    if (beforeObj == null) {
      throw FormatException(
        'Objet métier cible introuvable : ${request.targetObjectId}.',
      );
    }

    final planned = _applyOnFeature(
      feature: feature,
      targetObjectId: request.targetObjectId,
      request: request,
      domainCatalog: domainCatalog,
      timestamp: DateTime.now().toUtc(),
    );

    final diff = _computeAttributeDelta(beforeObj, planned.updatedObject);
    final warnings = _computeLocalImpactedWarnings(
      feature: feature,
      beforeObj: beforeObj,
      removedAttributes: diff.removed,
    );
    final sharedTargets = findSharedFeatureTargets(
      project: project,
      targetObject: beforeObj,
      excludeFeatureId: feature.id,
    );

    return TargetObjectReplacePreview(
      beforeObject: beforeObj,
      afterObject: planned.updatedObject,
      addedAttributes: diff.added,
      updatedAttributes: diff.updated,
      removedAttributes: diff.removed,
      subObjectsToImportCount: planned.importedSubCount,
      subObjectsToCascadeCount: planned.cascadeSubCount,
      subObjectsToRewireCount: planned.rewiredSubCount,
      unresolvedExternalRefCount: planned.unresolvedExternalRefCount,
      designRulesToImportCount: planned.importedRulesCount,
      sharedFeatureTargets: sharedTargets,
      localImpactedWarnings: warnings,
    );
  }

  /// Exécute de manière déterministe le remplacement/fusion ciblé dans la Feature
  /// active, propage aux Features sœurs cochées et met à jour `SpecOriginBaseline`
  /// côté Design si demandé.
  static TargetObjectReplaceResult execute({
    required SpecForgeProject project,
    DomainCatalog? domainCatalog,
    required TargetObjectReplaceRequest request,
    String? targetFeatureId,
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final primaryFeature = targetFeatureId == null
        ? project.activeFeature
        : (project.featureById(targetFeatureId) ?? project.activeFeature);
    final primaryBefore = primaryFeature.businessObjects
        .where((o) => o.id == request.targetObjectId)
        .firstOrNull;
    if (primaryBefore == null) {
      throw FormatException(
        'Objet métier cible introuvable : ${request.targetObjectId}.',
      );
    }

    final primaryPlan = _applyOnFeature(
      feature: primaryFeature,
      targetObjectId: primaryBefore.id,
      request: request,
      domainCatalog: domainCatalog,
      timestamp: timestamp,
    );

    var updatedProject = project.updateFeature(
      primaryPlan.updatedFeature,
      updatedAt: timestamp,
    );

    // Propagation optionnelle vers les Features sœurs partageant le même objet.
    var propagatedCount = 0;
    if (request.propagateToFeatureIds.isNotEmpty) {
      final sharedTargets = findSharedFeatureTargets(
        project: project,
        targetObject: primaryBefore,
        excludeFeatureId: primaryFeature.id,
      );
      for (final shared in sharedTargets) {
        if (!request.propagateToFeatureIds.contains(shared.featureId)) continue;
        final siblingFeature = updatedProject.featureById(shared.featureId);
        if (siblingFeature == null) continue;
        final siblingPlan = _applyOnFeature(
          feature: siblingFeature,
          targetObjectId: shared.objectId,
          request: request,
          domainCatalog: domainCatalog,
          timestamp: timestamp,
        );
        updatedProject = updatedProject.updateFeature(
          siblingPlan.updatedFeature,
          updatedAt: timestamp,
        );
        propagatedCount++;
      }
    }
    updatedProject.validate();

    // Synchronisation bidirectionnelle `SpecOriginBaseline` côté Design (si absent).
    DomainCatalog? nextCatalog;
    var linkedOriginsCount = 0;
    if (request.syncDesignSpecOriginBaseline &&
        domainCatalog != null &&
        request.sourceMatch.sourceKind == SimilarObjectSourceKind.designDomain &&
        request.sourceMatch.sourceDomainId.isNotEmpty) {
      final linked = _linkDesignSpecOriginBaselines(
        catalog: domainCatalog,
        project: updatedProject,
        domainId: request.sourceMatch.sourceDomainId,
        primaryEntryId: request.sourceMatch.sourceEntryId,
        primarySpecObject: primaryPlan.updatedObject,
        cascadeLinkedPairs: primaryPlan.cascadeDesignEntryToSpecObject,
        timestamp: timestamp,
      );
      if (linked.linkedCount > 0) {
        nextCatalog = linked.catalog;
        linkedOriginsCount = linked.linkedCount;
      }
    }

    return TargetObjectReplaceResult(
      updatedProject: updatedProject,
      updatedCatalog: nextCatalog,
      updatedObject: primaryPlan.updatedObject,
      importedSubObjectsCount: primaryPlan.importedSubCount,
      cascadeReplacedSubObjectsCount: primaryPlan.cascadeSubCount,
      rewiredSubObjectsCount: primaryPlan.rewiredSubCount,
      importedRulesCount: primaryPlan.importedRulesCount,
      propagatedFeatureCount: propagatedCount,
      linkedDesignSpecOriginsCount: linkedOriginsCount,
    );
  }

  static ({
    SpecFeatureSpec updatedFeature,
    BusinessObjectSpec updatedObject,
    int importedSubCount,
    int cascadeSubCount,
    int rewiredSubCount,
    int unresolvedExternalRefCount,
    int importedRulesCount,
    Map<String, BusinessObjectSpec> cascadeDesignEntryToSpecObject,
  })
  _applyOnFeature({
    required SpecFeatureSpec feature,
    required String targetObjectId,
    required TargetObjectReplaceRequest request,
    required DomainCatalog? domainCatalog,
    required DateTime timestamp,
  }) {
    final existing = feature.businessObjects.firstWhere(
      (o) => o.id == targetObjectId,
    );
    final nextObjects = List<BusinessObjectSpec>.from(feature.businessObjects);
    final nextBaselines = Map<String, FeatureObjectSyncBaseline>.from(
      feature.objectSyncBaselines,
    );
    final availableIdByAliasLower = <String, String>{};
    void registerAlias(String alias, String canonicalId) {
      final clean = alias.trim().toLowerCase();
      if (clean.isNotEmpty) {
        availableIdByAliasLower[clean] = canonicalId;
      }
    }

    for (final obj in nextObjects) {
      registerAlias(obj.id, obj.id);
      registerAlias(obj.technicalName, obj.id);
    }

    final usedIds = <String>{for (final o in nextObjects) o.id};
    final usedTechLower = <String>{
      for (final o in nextObjects)
        if (o.id != existing.id) o.technicalName.toLowerCase(),
    };

    // 1. Traiter les sous-objets référencés (`ref` / `relations`)
    var importedSubCount = 0;
    var cascadeSubCount = 0;
    var rewiredSubCount = 0;
    final cascadeDesignEntryToSpecObject = <String, BusinessObjectSpec>{};

    for (final sub in request.sourceMatch.relatedSubObjects) {
      final action =
          request.subObjectActions[sub.sourceCandidateKey] ??
          SubObjectResolutionAction.ignore;
      if (action == SubObjectResolutionAction.ignore) continue;

      if (action == SubObjectResolutionAction.rewireExisting &&
          sub.existingSimilarTargetObject != null) {
        final targetSub = sub.existingSimilarTargetObject!;
        final liveSubIdx = nextObjects.indexWhere((o) => o.id == targetSub.id);
        var effectiveSub = targetSub;
        if (liveSubIdx >= 0 && request.adoptSourceIdentity) {
          final liveSub = nextObjects[liveSubIdx];
          final subTech = _uniqueTechnicalName(
            sub.sourceObject.technicalName,
            usedTechLower: {
              for (final o in nextObjects)
                if (o.id != liveSub.id) o.technicalName.toLowerCase(),
            },
          );
          final subName = sub.sourceObject.name.trim().isNotEmpty
              ? sub.sourceObject.name.trim()
              : liveSub.name;
          effectiveSub = liveSub.copyWith(
            name: subName,
            technicalName: subTech,
          );
          effectiveSub.validate();
          nextObjects[liveSubIdx] = effectiveSub;
        }
        registerAlias(sub.sourceCandidateKey, effectiveSub.id);
        registerAlias(sub.sourceObject.id, effectiveSub.id);
        registerAlias(sub.sourceObject.technicalName, effectiveSub.id);
        registerAlias(effectiveSub.technicalName, effectiveSub.id);
        if (request.sourceMatch.sourceKind ==
            SimilarObjectSourceKind.designDomain) {
          cascadeDesignEntryToSpecObject[sub.sourceCandidateKey] = effectiveSub;
        }
        rewiredSubCount++;
        continue;
      }

      if (action == SubObjectResolutionAction.cascadeReplaceExisting &&
          sub.existingSimilarTargetObject != null) {
        final targetSub = sub.existingSimilarTargetObject!;
        final liveSubIdx = nextObjects.indexWhere((o) => o.id == targetSub.id);
        if (liveSubIdx >= 0) {
          final liveSub = nextObjects[liveSubIdx];
          final subTech = request.adoptSourceIdentity
              ? _uniqueTechnicalName(
                  sub.sourceObject.technicalName,
                  usedTechLower: {
                    for (final o in nextObjects)
                      if (o.id != liveSub.id) o.technicalName.toLowerCase(),
                  },
                )
              : liveSub.technicalName;
          final subName =
              request.adoptSourceIdentity &&
                  sub.sourceObject.name.trim().isNotEmpty
              ? sub.sourceObject.name.trim()
              : liveSub.name;
          final subDesc = _resolveDescription(
            existingDescription: liveSub.description,
            sourceDescription: sub.sourceObject.description,
            preserveSpecNotes: request.preserveSpecDescriptionNotes,
          );
          final projectedSub = sub.sourceObject.copyWith(
            id: liveSub.id,
            name: subName,
            technicalName: subTech,
            description: subDesc,
          );
          final finalSub =
              request.resolution == FeatureObjectSyncResolution.smartMerge
              ? SpecDesignMergeEngine.merge(
                  baseSpec: feature.syncBaselineFor(liveSub.id)?.baseObject,
                  nextSpecResolved: projectedSub,
                  currentDesign: liveSub,
                ).mergedObject
              : projectedSub;
          finalSub.validate();
          nextObjects[liveSubIdx] = finalSub;
          registerAlias(sub.sourceCandidateKey, liveSub.id);
          registerAlias(sub.sourceObject.id, liveSub.id);
          registerAlias(sub.sourceObject.technicalName, liveSub.id);
          registerAlias(finalSub.technicalName, liveSub.id);
          final subBaseline = _buildBaseline(
            objectId: liveSub.id,
            sourceMatch: request.sourceMatch,
            sourceEntryIdOverride: sub.sourceCandidateKey,
            baseObject: projectedSub.copyWith(
              name: sub.sourceObject.name,
              description: sub.sourceObject.description,
            ),
            syncedAt: timestamp,
          );
          if (subBaseline != null) {
            nextBaselines[liveSub.id] = subBaseline;
          }
          if (request.sourceMatch.sourceKind ==
              SimilarObjectSourceKind.designDomain) {
            cascadeDesignEntryToSpecObject[sub.sourceCandidateKey] = finalSub;
          }
          cascadeSubCount++;
        }
        continue;
      }

      if (action == SubObjectResolutionAction.importNew) {
        var newId = sub.sourceObject.id;
        var suffix = 2;
        while (!usedIds.add(newId)) {
          newId = '${sub.sourceObject.id}_$suffix';
          suffix++;
        }
        final newTech = _uniqueTechnicalName(
          sub.sourceObject.technicalName,
          usedTechLower: {
            for (final o in nextObjects) o.technicalName.toLowerCase(),
          },
        );
        final importedSub = sub.sourceObject.copyWith(
          id: newId,
          technicalName: newTech,
        );
        importedSub.validate();
        nextObjects.add(importedSub);
        registerAlias(sub.sourceCandidateKey, newId);
        registerAlias(sub.sourceObject.id, newId);
        registerAlias(sub.sourceObject.technicalName, newId);
        registerAlias(newTech, newId);
        final subBaseline = _buildBaseline(
          objectId: newId,
          sourceMatch: request.sourceMatch,
          sourceEntryIdOverride: sub.sourceCandidateKey,
          baseObject: importedSub,
          syncedAt: timestamp,
        );
        if (subBaseline != null) {
          nextBaselines[newId] = subBaseline;
        }
        importedSubCount++;
      }
    }

    // Enregistrer aussi les alias de l'objet principal (auto-références)
    registerAlias(request.sourceMatch.sourceCandidateKey, existing.id);
    registerAlias(request.sourceMatch.candidateObject.id, existing.id);
    registerAlias(
      request.sourceMatch.candidateObject.technicalName,
      existing.id,
    );

    // 2. Recâbler les attributs `ref` et relations de l'objet source vers la Feature cible
    final rewired = _rewireObject(
      source: request.sourceMatch.candidateObject,
      targetObjectId: existing.id,
      targetTechnicalName: request.adoptSourceIdentity
          ? _uniqueTechnicalName(
              request.sourceMatch.candidateObject.technicalName,
              usedTechLower: usedTechLower,
            )
          : existing.technicalName,
      targetName:
          request.adoptSourceIdentity &&
              request.sourceMatch.candidateObject.name.trim().isNotEmpty
          ? request.sourceMatch.candidateObject.name.trim()
          : existing.name,
      targetDescription: _resolveDescription(
        existingDescription: existing.description,
        sourceDescription: request.sourceMatch.candidateObject.description,
        preserveSpecNotes: request.preserveSpecDescriptionNotes,
      ),
      availableIdByAliasLower: availableIdByAliasLower,
    );

    // 3. Appliquer la stratégie Remplacer vs Fusion 3-voies
    final BusinessObjectSpec finalObj;
    if (request.resolution == FeatureObjectSyncResolution.smartMerge) {
      final merged = SpecDesignMergeEngine.merge(
        baseSpec: feature.syncBaselineFor(existing.id)?.baseObject,
        nextSpecResolved: rewired.object,
        currentDesign: existing,
      ).mergedObject;
      finalObj = merged.copyWith(
        id: existing.id,
        name: rewired.object.name,
        technicalName: rewired.object.technicalName,
        description: rewired.object.description,
      );
    } else {
      finalObj = rewired.object;
    }
    finalObj.validate();

    final targetIdx = nextObjects.indexWhere((o) => o.id == existing.id);
    nextObjects[targetIdx] = finalObj;

    // Aussi recâbler les sous-objets nouvellement importés ou remplacés en cascade
    // si ceux-ci se référencent mutuellement.
    for (var i = 0; i < nextObjects.length; i++) {
      final obj = nextObjects[i];
      if (obj.id == finalObj.id) continue;
      if (cascadeDesignEntryToSpecObject.values.any((c) => c.id == obj.id) ||
          !feature.businessObjects.any((orig) => orig.id == obj.id)) {
        final subRewired = _rewireObject(
          source: obj,
          targetObjectId: obj.id,
          targetTechnicalName: obj.technicalName,
          targetName: obj.name,
          targetDescription: obj.description,
          availableIdByAliasLower: availableIdByAliasLower,
        );
        nextObjects[i] = subRewired.object;
      }
    }

    final canonicalSourceProjection = rewired.object.copyWith(
      name: request.sourceMatch.candidateObject.name,
      description: request.sourceMatch.candidateObject.description,
    );
    final primaryBaseline = _buildBaseline(
      objectId: existing.id,
      sourceMatch: request.sourceMatch,
      baseObject: canonicalSourceProjection,
      syncedAt: timestamp,
    );
    if (primaryBaseline != null) {
      nextBaselines[existing.id] = primaryBaseline;
    }

    // 4. Import optionnel des règles de gestion (`RG`) portées par le contrat Design
    var nextRules = List<BusinessRuleSpec>.from(feature.businessRules);
    var importedRulesCount = 0;
    if (request.importMissingDesignBusinessRules &&
        domainCatalog != null &&
        request.sourceMatch.sourceKind == SimilarObjectSourceKind.designDomain) {
      final domain = domainCatalog.domains
          .where((d) => d.id == request.sourceMatch.sourceDomainId)
          .firstOrNull;
      final contracts = domain?.contracts;
      final node = contracts?.entryById(request.sourceMatch.sourceEntryId);
      if (contracts != null && node != null) {
        final designRules = contracts.businessRulesFor(node);
        final existingTitlesLower = {
          for (final r in nextRules) r.title.trim().toLowerCase(),
        };
        final existingCodesLower = {
          for (final r in nextRules) r.code.trim().toLowerCase(),
        };
        var nextNum = nextRules.length + 1;
        for (final rule in designRules) {
          final titleLower = rule.title.trim().toLowerCase();
          if (titleLower.isEmpty || existingTitlesLower.contains(titleLower)) {
            continue;
          }
          var code = rule.code.trim();
          if (code.isEmpty || existingCodesLower.contains(code.toLowerCase())) {
            do {
              code = 'RG-${nextNum.toString().padLeft(3, '0')}';
              nextNum++;
            } while (existingCodesLower.contains(code.toLowerCase()));
          }
          existingCodesLower.add(code.toLowerCase());
          existingTitlesLower.add(titleLower);
          nextRules.add(
            rule.copyWith(
              id: 'rg_imp_${shortid.generate()}',
              code: code,
              targetObjectIds: <String>[existing.id],
            ),
          );
          importedRulesCount++;
        }
      }
    }

    final updatedFeature = feature.copyWith(
      businessObjects: nextObjects,
      objectSyncBaselines: nextBaselines,
      businessRules: nextRules,
    );
    updatedFeature.validate();

    return (
      updatedFeature: updatedFeature,
      updatedObject: finalObj,
      importedSubCount: importedSubCount,
      cascadeSubCount: cascadeSubCount,
      rewiredSubCount: rewiredSubCount,
      unresolvedExternalRefCount: rewired.unresolvedExternalRefCount,
      importedRulesCount: importedRulesCount,
      cascadeDesignEntryToSpecObject: cascadeDesignEntryToSpecObject,
    );
  }

  static ({BusinessObjectSpec object, int unresolvedExternalRefCount})
  _rewireObject({
    required BusinessObjectSpec source,
    required String targetObjectId,
    required String targetTechnicalName,
    required String targetName,
    required String targetDescription,
    required Map<String, String> availableIdByAliasLower,
  }) {
    var unresolvedCount = 0;

    String? resolveTarget(String rawRef) {
      final clean = rawRef.trim();
      if (clean.isEmpty) return null;
      final lower = clean.toLowerCase();
      if (lower == source.id.toLowerCase() ||
          lower == source.technicalName.toLowerCase()) {
        return targetObjectId;
      }
      return availableIdByAliasLower[lower];
    }

    BusinessAttribute transformAttr(BusinessAttribute attr) {
      final nextChildren = attr.children.isEmpty
          ? const <BusinessAttribute>[]
          : <BusinessAttribute>[for (final c in attr.children) transformAttr(c)];
      if (attr.type != BusinessAttributeType.reference) {
        return nextChildren.isEmpty && attr.children.isEmpty
            ? attr
            : attr.copyWith(children: nextChildren);
      }
      final resolvedId = resolveTarget(attr.referenceObjectId);
      if (resolvedId != null) {
        return attr.copyWith(
          referenceObjectId: resolvedId,
          children: nextChildren,
        );
      }
      unresolvedCount++;
      final refLabel = attr.referenceObjectId.trim();
      final marker = refLabel.isEmpty ? '' : '(réf. externe : $refLabel)';
      final nextDesc = marker.isEmpty
          ? attr.description
          : (attr.description.trim().isEmpty
                ? marker
                : (attr.description.contains(marker)
                      ? attr.description
                      : '${attr.description.trim()} $marker'));
      return attr.copyWith(
        type: BusinessAttributeType.string,
        referenceObjectId: '',
        description: nextDesc,
        children: nextChildren,
      );
    }

    final rewiredAttrs = <BusinessAttribute>[
      for (final a in source.attributes) transformAttr(a),
    ];

    final rewiredRels = <BusinessRelation>[];
    final seenRelKeys = <String>{};
    for (final rel in source.relations) {
      final resolvedId = resolveTarget(rel.targetObjectId);
      if (resolvedId == null) {
        unresolvedCount++;
        continue;
      }
      final key = '${rel.name.toLowerCase()}|$resolvedId';
      if (seenRelKeys.add(key)) {
        rewiredRels.add(rel.copyWith(targetObjectId: resolvedId));
      }
    }

    final result = BusinessObjectSpec(
      id: targetObjectId,
      name: targetName,
      technicalName: targetTechnicalName,
      extendsObjectId: resolveTarget(source.extendsObjectId ?? ''),
      description: targetDescription,
      aggregateRoot: source.aggregateRoot,
      valueObject: source.valueObject,
      attributes: rewiredAttrs,
      relations: rewiredRels,
      lifecycleStates: source.lifecycleStates,
      lifecycleTransitions: source.lifecycleTransitions,
    );
    result.validate();
    return (object: result, unresolvedExternalRefCount: unresolvedCount);
  }

  static String _resolveDescription({
    required String existingDescription,
    required String sourceDescription,
    required bool preserveSpecNotes,
  }) {
    final src = sourceDescription.trim();
    final cur = existingDescription.trim();
    if (!preserveSpecNotes) {
      return src.isNotEmpty ? src : cur;
    }
    if (src.isEmpty) return cur;
    if (cur.isEmpty || src.toLowerCase() == cur.toLowerCase()) return src;

    // Préserver les lignes d'alias et d'invariants Spec non déjà présentes dans la source.
    final preservedLines = <String>[];
    var inInvariantsBlock = false;
    for (final rawLine in cur.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        inInvariantsBlock = false;
        continue;
      }
      final lower = line.toLowerCase();
      if (lower.startsWith('alias code') ||
          lower.startsWith('alias technique')) {
        if (!src.toLowerCase().contains(lower)) {
          preservedLines.add(line);
        }
        inInvariantsBlock = false;
      } else if (lower.startsWith('invariants')) {
        inInvariantsBlock = true;
        if (!src.toLowerCase().contains('invariants')) {
          preservedLines.add(line);
        }
      } else if (inInvariantsBlock && line.startsWith('-')) {
        if (!src.toLowerCase().contains(lower)) {
          preservedLines.add(line);
        }
      } else {
        inInvariantsBlock = false;
      }
    }

    if (preservedLines.isEmpty) {
      return src;
    }
    return '$src\n${preservedLines.join('\n')}';
  }

  static String _uniqueTechnicalName(
    String candidate, {
    required Set<String> usedTechLower,
  }) {
    final base = candidate.trim().isEmpty
        ? 'BusinessObject'
        : (BusinessAttribute.isValidDslIdentifier(candidate.trim())
              ? candidate.trim()
              : BusinessAttribute.toPascalCaseDslIdentifier(candidate));
    if (!usedTechLower.contains(base.toLowerCase())) {
      return base;
    }
    var suffix = 2;
    while (usedTechLower.contains('$base$suffix'.toLowerCase())) {
      suffix++;
    }
    return '$base$suffix';
  }

  static FeatureObjectSyncBaseline? _buildBaseline({
    required String objectId,
    required SimilarObjectMatch sourceMatch,
    String? sourceEntryIdOverride,
    required BusinessObjectSpec baseObject,
    required DateTime syncedAt,
  }) {
    switch (sourceMatch.sourceKind) {
      case SimilarObjectSourceKind.designDomain:
        if (sourceMatch.sourceDomainId.isEmpty) return null;
        return FeatureObjectSyncBaseline(
          objectId: objectId,
          sourceKind: ObjectSyncSourceKind.designDomain,
          sourceDomainId: sourceMatch.sourceDomainId,
          sourceDomainName: sourceMatch.sourceDomainName,
          sourceEntryId: sourceEntryIdOverride ?? sourceMatch.sourceEntryId,
          syncedAt: syncedAt,
          baseObject: baseObject,
        );
      case SimilarObjectSourceKind.siblingFeature:
        if (sourceMatch.sourceFeatureId.isEmpty) return null;
        return FeatureObjectSyncBaseline(
          objectId: objectId,
          sourceKind: ObjectSyncSourceKind.feature,
          sourceFeatureId: sourceMatch.sourceFeatureId,
          sourceFeatureCode: sourceMatch.sourceFeatureCode,
          sourceFeatureName: sourceMatch.sourceFeatureName,
          sourceEntryId:
              sourceEntryIdOverride ?? sourceMatch.candidateObject.id,
          syncedAt: syncedAt,
          baseObject: baseObject,
        );
      case SimilarObjectSourceKind.otherProject:
        // Pas de baseline inter-projets persistée (hors portée du graphe intra-projet/Design).
        return null;
    }
  }

  static ({DomainCatalog catalog, int linkedCount})
  _linkDesignSpecOriginBaselines({
    required DomainCatalog catalog,
    required SpecForgeProject project,
    required String domainId,
    required String primaryEntryId,
    required BusinessObjectSpec primarySpecObject,
    required Map<String, BusinessObjectSpec> cascadeLinkedPairs,
    required DateTime timestamp,
  }) {
    final domIdx = catalog.domains.indexWhere((d) => d.id == domainId);
    if (domIdx < 0) return (catalog: catalog, linkedCount: 0);
    final domain = catalog.domains[domIdx];
    final contracts = domain.contracts;
    if (contracts == null) return (catalog: catalog, linkedCount: 0);

    final pairs = <String, BusinessObjectSpec>{
      if (primaryEntryId.isNotEmpty) primaryEntryId: primarySpecObject,
      ...cascadeLinkedPairs,
    };
    final nextDetails = Map<String, ContractDetails>.of(contracts.details);
    var linkedCount = 0;

    for (final entry in pairs.entries) {
      final node = contracts.entryById(entry.key);
      if (node == null) continue;
      final current = nextDetails[node.id] ?? ContractDetails.defaults;
      if (current.specOrigin != null) continue;
      final baseline = SpecDesignPromoter.buildSpecOriginBaseline(
        project: project,
        specObject: entry.value,
        promotedAt: timestamp,
      );
      nextDetails[node.id] = current.copyWith(specOrigin: baseline);
      linkedCount++;
    }

    if (linkedCount == 0) return (catalog: catalog, linkedCount: 0);
    final nextContracts = contracts.patch(contracts.source, nextDetails);
    final nextDomains = List<FunctionalDomain>.from(catalog.domains);
    nextDomains[domIdx] = domain.copyWith(contracts: nextContracts);
    final nextCatalog = catalog.copyWith(
      domains: nextDomains,
      updatedAt: timestamp,
    );
    nextCatalog.validate();
    return (catalog: nextCatalog, linkedCount: linkedCount);
  }

  static ({
    List<String> added,
    List<String> updated,
    List<String> removed,
  })
  _computeAttributeDelta(
    BusinessObjectSpec before,
    BusinessObjectSpec after,
  ) {
    final beforeByName = <String, BusinessAttribute>{
      for (final a in before.attributes) a.name.toLowerCase(): a,
    };
    final afterByName = <String, BusinessAttribute>{
      for (final a in after.attributes) a.name.toLowerCase(): a,
    };
    final added = <String>[];
    final updated = <String>[];
    final removed = <String>[];

    for (final a in after.attributes) {
      final prev = beforeByName[a.name.toLowerCase()];
      if (prev == null) {
        added.add(a.name);
      } else if (prev.type != a.type ||
          prev.isArray != a.isArray ||
          prev.required != a.required ||
          prev.nullable != a.nullable ||
          prev.referenceObjectId != a.referenceObjectId ||
          prev.children.length != a.children.length ||
          prev.schemaConstraints != a.schemaConstraints) {
        updated.add(a.name);
      }
    }
    for (final b in before.attributes) {
      if (!afterByName.containsKey(b.name.toLowerCase())) {
        removed.add(b.name);
      }
    }
    return (added: added, updated: updated, removed: removed);
  }

  static List<String> _computeLocalImpactedWarnings({
    required SpecFeatureSpec feature,
    required BusinessObjectSpec beforeObj,
    required List<String> removedAttributes,
  }) {
    if (removedAttributes.isEmpty) return const <String>[];
    final removedLower = {for (final a in removedAttributes) a.toLowerCase()};
    final warnings = <String>[];
    for (final rule in feature.businessRules) {
      if (!rule.targetObjectIds.contains(beforeObj.id)) continue;
      final hitAttrs = <String>[
        for (final ta in rule.targetAttributes)
          if (removedLower.contains(
            ta.contains('.') ? ta.split('.').last.toLowerCase() : ta.toLowerCase(),
          ))
            ta,
      ];
      if (hitAttrs.isNotEmpty) {
        warnings.add(
          '${rule.code} (« ${rule.title} ») cible ${hitAttrs.join(', ')} qui sera remplacé/supprimé.',
        );
      }
    }
    return warnings;
  }
}
