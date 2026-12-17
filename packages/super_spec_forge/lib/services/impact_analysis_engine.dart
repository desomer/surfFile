/// Moteur déterministe de recherche d'impact et de proposition de similitudes
/// d'architecture ([ImpactAnalysisEngine]) croisant la feature active avec les
/// domaines, services, capacités, objets métiers Design, Value Objects et
/// features sœurs existants.
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/domain_catalog.dart';
import '../models/hybrid_search_models.dart';
import '../models/impact_analysis_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../models/system_capability.dart';
import '../models/value_object_spec.dart';
import 'feature_object_sync_engine.dart';

/// Inventaire synthétique des actifs existants indexés dans le workspace.
@immutable
class ImpactWorkspaceInventory {
  /// Construit un inventaire des actifs analysables.
  const ImpactWorkspaceInventory({
    required this.activeDomainsCount,
    required this.activeServicesCount,
    required this.activeCapabilitiesCount,
    required this.designObjectsCount,
    required this.siblingFeatureObjectsCount,
    required this.valueObjectsCount,
  });

  /// Nombre de domaines fonctionnels actifs dans le catalogue Design.
  final int activeDomainsCount;

  /// Nombre de systèmes / services actifs dans le catalogue Design.
  final int activeServicesCount;

  /// Nombre de capacités actives portées par les services.
  final int activeCapabilitiesCount;

  /// Nombre de modèles / objets métiers conçus dans les domaines Design actifs.
  final int designObjectsCount;

  /// Nombre d'objets métiers définis dans les autres features non archivées du projet.
  final int siblingFeatureObjectsCount;

  /// Nombre de Value Objects (Shared Kernel + domaines actifs).
  final int valueObjectsCount;

  /// Nombre total d'objets métiers existants (Design + features sœurs).
  int get totalExistingObjectsCount =>
      designObjectsCount + siblingFeatureObjectsCount;

  /// Vrai si au moins un actif existant est disponible pour la recherche d'impact.
  bool get hasAnyAsset =>
      activeDomainsCount > 0 ||
      activeServicesCount > 0 ||
      activeCapabilitiesCount > 0 ||
      totalExistingObjectsCount > 0 ||
      valueObjectsCount > 0;
}

/// Résultat d'une analyse automatique d'impact et de fusion avec l'état existant.
@immutable
class ImpactAnalysisScanResult {
  /// Construit un résultat d'analyse d'impact.
  const ImpactAnalysisScanResult({
    required this.spec,
    required this.inventory,
    required this.addedFindingsCount,
    required this.updatedFindingsCount,
    required this.addedSimilaritiesCount,
    required this.updatedSimilaritiesCount,
  });

  /// Livrable [ImpactAnalysisSpec] mis à jour.
  final ImpactAnalysisSpec spec;

  /// Inventaire des actifs parcourus durant l'analyse.
  final ImpactWorkspaceInventory inventory;

  /// Nombre de nouveaux constats ajoutés.
  final int addedFindingsCount;

  /// Nombre de constats existants mis à jour.
  final int updatedFindingsCount;

  /// Nombre de nouvelles similitudes d'architecture ajoutées.
  final int addedSimilaritiesCount;

  /// Nombre de similitudes existantes mises à jour.
  final int updatedSimilaritiesCount;
}

/// Résultat de l'alimentation de l'étape 6 (Objets métiers) depuis les constats
/// `businessObject` validés à l'étape 5 (Recherche d'impact).
@immutable
class ImpactBusinessObjectSyncResult {
  /// Construit un résultat d'import/synchronisation vers Objets métiers.
  ImpactBusinessObjectSyncResult({
    required this.updatedProject,
    List<String> importedObjectIds = const <String>[],
    List<String> mergedObjectIds = const <String>[],
    List<String> createdStubObjectIds = const <String>[],
    List<String> skippedFindingNames = const <String>[],
  }) : importedObjectIds = List<String>.unmodifiable(importedObjectIds),
       mergedObjectIds = List<String>.unmodifiable(mergedObjectIds),
       createdStubObjectIds = List<String>.unmodifiable(createdStubObjectIds),
       skippedFindingNames = List<String>.unmodifiable(skippedFindingNames);

  /// Projet mis à jour avec les objets métiers importés / fusionnés et leurs `objectSyncBaselines`.
  final SpecForgeProject updatedProject;

  /// Identifiants des objets métiers importés depuis Design ou une feature sœur.
  final List<String> importedObjectIds;

  /// Identifiants des objets métiers existants fusionnés en 3-voies.
  final List<String> mergedObjectIds;

  /// Identifiants des squelettes d'objets créés pour des constats manuels sans source amont.
  final List<String> createdStubObjectIds;

  /// Libellés des constats déjà présents à l'identique ou ignorés.
  final List<String> skippedFindingNames;

  /// Nombre total d'objets créés, importés ou enrichis dans l'étape 6.
  int get totalAppliedCount =>
      importedObjectIds.length +
      mergedObjectIds.length +
      createdStubObjectIds.length;
}

/// Moteur pur et déterministe de détection d'impacts et de similitudes d'architecture.
abstract final class ImpactAnalysisEngine {
  static const Set<String> _stopWords = <String>{
    // Français
    'le', 'la', 'les', 'un', 'une', 'des', 'du', 'de', 'd', 'l', 'au', 'aux',
    'et', 'ou', 'mais', 'donc', 'or', 'ni', 'car', 'a', 'en', 'par', 'pour',
    'sur', 'sous', 'dans', 'avec', 'sans', 'chez', 'vers', 'entre', 'depuis',
    'est', 'sont', 'etre', 'avoir', 'fait', 'faire', 'peut', 'doit', 'tout',
    'tous', 'toute', 'toutes', 'plus', 'moins', 'tres', 'bien', 'son', 'sa',
    'ses', 'leur', 'leurs', 'notre', 'votre', 'ce', 'cet', 'cette', 'ces',
    'qui', 'que', 'quoi', 'dont', 'si', 'comme', 'ainsi', 'afin', 'lors',
    'permet', 'permettre', 'gestion', 'systeme', 'application', 'feature',
    'projet', 'module', 'ecran', 'donnee', 'donnees', 'utilisateur', 'acteurs',
    'acteur', 'etape', 'initiale', 'nouveau', 'nouvelle', 'existant', 'existante',
    // Anglais
    'the', 'and', 'for', 'with', 'from', 'that', 'this', 'into', 'onto',
    'over', 'under', 'about', 'using', 'used', 'can', 'must', 'should', 'will',
    'data', 'item', 'items', 'list', 'info', 'type', 'status', 'state', 'name',
    'code', 'id', 'value', 'values', 'new', 'old', 'get', 'set', 'add', 'all',
  };

  /// Calcule l'inventaire des actifs existants du workspace pour [project] et [domainCatalog].
  static ImpactWorkspaceInventory computeInventory({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
  }) {
    final activeDomains = <FunctionalDomain>[
      for (final d in domainCatalog.domains)
        if (d.isActive) d,
    ];
    final activeDomainIds = <String>{for (final d in activeDomains) d.id};
    final activeServices = <Microservice>[
      for (final s in domainCatalog.microservices)
        if (s.isActive && activeDomainIds.contains(s.domainId)) s,
    ];
    var capCount = 0;
    for (final svc in activeServices) {
      capCount += svc.capabilities.where((c) => c.isActive).length;
    }
    var designObjectsCount = 0;
    for (final domain in activeDomains) {
      designObjectsCount +=
          FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
            domain: domain,
            catalog: domainCatalog,
            modelPreferences: project.businessObjectModelPreferences,
          ).length;
    }
    var siblingObjectsCount = 0;
    for (final f in project.allFeatures) {
      if (f.id == project.activeFeatureId ||
          f.effectiveStatus == SpecPortfolioStatus.archived) {
        continue;
      }
      siblingObjectsCount += f.businessObjects.length;
    }
    var voCount = domainCatalog.sharedValueObjects.length;
    for (final d in activeDomains) {
      voCount += d.valueObjects.length;
    }
    return ImpactWorkspaceInventory(
      activeDomainsCount: activeDomains.length,
      activeServicesCount: activeServices.length,
      activeCapabilitiesCount: capCount,
      designObjectsCount: designObjectsCount,
      siblingFeatureObjectsCount: siblingObjectsCount,
      valueObjectsCount: voCount,
    );
  }

  /// Exécute la recherche déterministe [analyze] puis l'enrichit par les
  /// rapprochements hybrides (FTS5 + vecteurs sémantiques) sur les domaines,
  /// services, capacités, modèles Design, Value Objects, features sœurs et ADR.
  ///
  /// Ne supprime aucun constat déterministe et préserve les décisions utilisateur
  /// (`accepted` / `rejected`) déjà enregistrées.
  static Future<ImpactAnalysisScanResult> analyzeHybrid({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    required Future<HybridSearchResponse> Function(HybridSearchQuery query)
    hybridSearch,
    DateTime? now,
    double minSemanticScore = 36.0,
  }) async {
    final baseResult = analyze(
      project: project,
      domainCatalog: domainCatalog,
      now: now,
    );

    final queryText = _buildFeatureConceptualQuery(project);
    if (queryText.isEmpty) return baseResult;

    final response = await hybridSearch(
      HybridSearchQuery(
        query: queryText,
        entityKinds: const <HybridEntityKind>{
          HybridEntityKind.domain,
          HybridEntityKind.service,
          HybridEntityKind.capability,
          HybridEntityKind.designContract,
          HybridEntityKind.valueObject,
          HybridEntityKind.businessObject,
          HybridEntityKind.adr,
        },
        mode: HybridSearchMode.hybrid,
        limit: 40,
        minScore: minSemanticScore,
      ),
    );
    if (response.hits.isEmpty) return baseResult;

    final existingDecisionsById = <String, ImpactDecisionStatus>{
      for (final f in project.impactAnalysis.findings) f.id: f.status,
    };
    final existingSimDecisionsById = <String, ImpactDecisionStatus>{
      for (final s in project.impactAnalysis.similarities) s.id: s.status,
    };

    final findings = List<ImpactFindingSpec>.from(baseResult.spec.findings);
    final findingsIndexByTargetKey = <String, int>{
      for (var i = 0; i < findings.length; i++)
        '${findings[i].targetKind.name}:${findings[i].targetId}': i,
    };
    final findingIds = <String>{for (final f in findings) f.id};

    final similarities = List<ArchitectureSimilaritySpec>.from(
      baseResult.spec.similarities,
    );
    final simIds = <String>{for (final s in similarities) s.id};

    var addedFindings = baseResult.addedFindingsCount;
    var updatedFindings = baseResult.updatedFindingsCount;
    var addedSims = baseResult.addedSimilaritiesCount;

    for (final hit in response.hits) {
      // Ignore les objets appartenant déjà à la feature courante du même projet.
      if (hit.projectId == project.id &&
          hit.featureId == project.activeFeatureId) {
        continue;
      }

      final scoreInt = hit.score.round().clamp(1, 99);
      final matchTag = hit.matchKind == HybridMatchKind.semantic
          ? 'sémantique ($scoreInt%)'
          : 'hybride ($scoreInt%)';

      if (hit.entityKind == HybridEntityKind.adr) {
        final simId = 'sim_adr_${_slugId(hit.entityId)}';
        if (simIds.contains(simId)) continue;
        simIds.add(simId);
        similarities.add(
          ArchitectureSimilaritySpec(
            id: simId,
            title:
                'ADR applicable : ${hit.code.isNotEmpty ? '${hit.code} — ' : ''}${hit.title}',
            category: ArchitectureSimilarityCategory.crossCutting,
            sourceLabel: hit.domainName.isNotEmpty
                ? 'Registre ADR (${hit.domainName})'
                : 'Registre ADR (Transverse)',
            sourceDomainId: hit.domainId,
            similarityScore: scoreInt,
            similarityDescription:
                'Rapprochement ${hit.matchKind.label.toLowerCase()} ($scoreInt%) avec la décision ${hit.code.isNotEmpty ? hit.code : hit.title} : ${hit.snippet}',
            designRecommendation:
                'Vérifier la conformité de cette feature vis-à-vis de ${hit.code.isNotEmpty ? hit.code : hit.title} avant d’entrer en phase Design.',
            reusableElements: <String>[
              if (hit.code.isNotEmpty) hit.code,
              hit.title,
            ],
            status:
                existingSimDecisionsById[simId] ??
                ImpactDecisionStatus.proposed,
            autoDetected: true,
          ),
        );
        addedSims++;
        continue;
      }

      final (ImpactTargetKind targetKind, String idPrefix, String sourceScope) =
          switch (hit.entityKind) {
            HybridEntityKind.domain => (
              ImpactTargetKind.domain,
              'imp_dom_',
              'design',
            ),
            HybridEntityKind.service => (
              ImpactTargetKind.service,
              'imp_svc_',
              'design',
            ),
            HybridEntityKind.capability => (
              ImpactTargetKind.capability,
              'imp_cap_',
              'design',
            ),
            HybridEntityKind.designContract => (
              ImpactTargetKind.businessObject,
              'imp_dobj_',
              'design',
            ),
            HybridEntityKind.valueObject => (
              ImpactTargetKind.businessObject,
              'imp_vo_',
              'design',
            ),
            HybridEntityKind.businessObject => (
              ImpactTargetKind.businessObject,
              'imp_fobj_',
              'feature',
            ),
            _ => (ImpactTargetKind.businessObject, 'imp_hyb_', 'design'),
          };

      final targetKey = '${targetKind.name}:${hit.entityId}';
      final existingIdx = findingsIndexByTargetKey[targetKey];
      if (existingIdx != null) {
        // Renforce le score si la similarité sémantique dépasse le score lexical.
        final prev = findings[existingIdx];
        final boostedScore = scoreInt > prev.similarityScore
            ? scoreInt
            : prev.similarityScore;
        final nextTerms = <String>{...prev.matchedTerms, matchTag}.toList();
        if (boostedScore != prev.similarityScore ||
            nextTerms.length != prev.matchedTerms.length) {
          findings[existingIdx] = prev.copyWith(
            similarityScore: boostedScore,
            matchedTerms: nextTerms,
          );
          updatedFindings++;
        }
        continue;
      }

      final findingId = '$idPrefix${_slugId('${hit.domainId}_${hit.entityId}')}';
      if (findingIds.contains(findingId)) continue;
      findingIds.add(findingId);
      findingsIndexByTargetKey[targetKey] = findings.length;

      final level = scoreInt >= 65
          ? ImpactLevel.high
          : (scoreInt >= 45 ? ImpactLevel.medium : ImpactLevel.low);
      final action = targetKind == ImpactTargetKind.businessObject
          ? (scoreInt >= 70 ? ImpactActionType.reuse : ImpactActionType.extend)
          : (scoreInt >= 65
                ? ImpactActionType.extend
                : ImpactActionType.integrate);

      findings.add(
        ImpactFindingSpec(
          id: findingId,
          targetKind: targetKind,
          targetId: hit.entityId,
          targetCode: hit.code,
          targetName: hit.title,
          targetDomainId: hit.domainId,
          targetDomainName: hit.domainName.isNotEmpty
              ? hit.domainName
              : (hit.projectName.isNotEmpty
                    ? '${hit.projectName}${hit.featureName.isNotEmpty ? ' · ${hit.featureName}' : ''}'
                    : ''),
          sourceScope: sourceScope,
          impactLevel: level,
          actionType: action,
          similarityScore: scoreInt,
          matchedTerms: <String>[matchTag],
          rationale:
              'Rapprochement ${hit.matchKind.label.toLowerCase()} ($scoreInt%) détecté par le moteur hybride sur « ${hit.title} » : ${hit.snippet}',
          proposedChanges: targetKind == ImpactTargetKind.businessObject
              ? 'Évaluer la réutilisation ou l’extension additive de « ${hit.title} » avant de créer un nouvel objet métier.'
              : 'Vérifier l’alignement fonctionnel et l’intégration avec « ${hit.title} ».',
          status:
              existingDecisionsById[findingId] ?? ImpactDecisionStatus.proposed,
          autoDetected: true,
        ),
      );
      addedFindings++;
    }

    findings.sort((a, b) {
      final scoreCmp = b.similarityScore.compareTo(a.similarityScore);
      if (scoreCmp != 0) return scoreCmp;
      return a.targetKind.index.compareTo(b.targetKind.index);
    });
    similarities.sort((a, b) => b.similarityScore.compareTo(a.similarityScore));

    return ImpactAnalysisScanResult(
      spec: baseResult.spec.copyWith(
        findings: findings,
        similarities: similarities,
      ),
      inventory: baseResult.inventory,
      addedFindingsCount: addedFindings,
      updatedFindingsCount: updatedFindings,
      addedSimilaritiesCount: addedSims,
      updatedSimilaritiesCount: baseResult.updatedSimilaritiesCount,
    );
  }

  static String _buildFeatureConceptualQuery(SpecForgeProject project) {
    final feat = project.activeFeature;
    final parts = <String>[
      if (feat.name.trim().isNotEmpty) feat.name.trim(),
      if (feat.description.trim().isNotEmpty) feat.description.trim(),
      if (feat.vision.ideaSummary.trim().isNotEmpty)
        feat.vision.ideaSummary.trim(),
      if (feat.vision.problemStatement.trim().isNotEmpty)
        feat.vision.problemStatement.trim(),
      for (final req in feat.cahierDesCharges.functionalRequirements.take(8))
        req.title.trim(),
      for (final term in project.lexicon.terms.take(8)) term.term.trim(),
      for (final obj in feat.businessObjects.take(6))
        '${obj.name} ${obj.technicalName}'.trim(),
    ].where((s) => s.isNotEmpty).toList();
    final joined = parts.join(' — ');
    return joined.length <= 1200 ? joined : joined.substring(0, 1200);
  }

  /// Exécute une recherche d'impact complète sur [project] vis-à-vis de
  /// [domainCatalog] et des features sœurs, puis fusionne avec
  /// `project.impactAnalysis` en préservant les décisions utilisateur.
  static ImpactAnalysisScanResult analyze({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final inventory = computeInventory(
      project: project,
      domainCatalog: domainCatalog,
    );
    final profile = _FeatureSignalProfile.fromProject(project);

    final activeDomains = <FunctionalDomain>[
      for (final d in domainCatalog.domains)
        if (d.isActive) d,
    ];
    final domainsById = <String, FunctionalDomain>{
      for (final d in activeDomains) d.id: d,
    };
    final activeServices = <Microservice>[
      for (final s in domainCatalog.microservices)
        if (s.isActive && domainsById.containsKey(s.domainId)) s,
    ];
    final servicesByDomain = <String, List<Microservice>>{};
    for (final svc in activeServices) {
      servicesByDomain.putIfAbsent(svc.domainId, () => <Microservice>[]).add(
        svc,
      );
    }

    final designCandidatesByDomain =
        <String, List<FeatureObjectSyncCandidate>>{};
    for (final domain in activeDomains) {
      designCandidatesByDomain[domain.id] =
          FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
            domain: domain,
            catalog: domainCatalog,
            modelPreferences: project.businessObjectModelPreferences,
          );
    }

    final detectedFindings = <ImpactFindingSpec>[];
    final detectedSimilarities = <ArchitectureSimilaritySpec>[];
    final detectedRisks = <String>[];

    // 1. Recherche parmi les Domaines existants.
    final matchedDomainScores = <String, int>{};
    for (final domain in activeDomains) {
      final services = servicesByDomain[domain.id] ?? const <Microservice>[];
      final candidates =
          designCandidatesByDomain[domain.id] ??
          const <FeatureObjectSyncCandidate>[];

      final primaryTokens = _tokenize('${domain.name} ${domain.domainCode}');
      final secondaryText = StringBuffer()
        ..writeln(domain.description)
        ..writeln(services.map((s) => '${s.name} ${s.serviceCode}').join(' '))
        ..writeln(
          services
              .expand((s) => s.capabilities)
              .where((c) => c.isActive)
              .map((c) => '${c.name} ${c.code}')
              .join(' '),
        )
        ..writeln(
          candidates
              .map((c) => '${c.rawObject.name} ${c.rawObject.technicalName}')
              .join(' '),
        );
      final match = profile.matchAgainst(
        primaryTokens: primaryTokens,
        secondaryTokens: _tokenize(secondaryText.toString()),
        exactNames: <String>[domain.name, domain.domainCode],
      );

      if (match.score < 22) continue;
      matchedDomainScores[domain.id] = match.score;

      final action = match.score >= 70
          ? ImpactActionType.extend
          : (match.score >= 45
                ? ImpactActionType.integrate
                : ImpactActionType.integrate);
      final level = match.score >= 60
          ? ImpactLevel.high
          : (match.score >= 35 ? ImpactLevel.medium : ImpactLevel.low);

      final assetSummaryParts = <String>[
        if (services.isNotEmpty) '${services.length} service(s)',
        if (candidates.isNotEmpty) '${candidates.length} modèle(s)',
        if (domain.valueObjects.isNotEmpty)
          '${domain.valueObjects.length} Value Object(s)',
      ];
      final assetSummary = assetSummaryParts.isEmpty
          ? 'domaine sans modèle détaillé'
          : assetSummaryParts.join(', ');

      detectedFindings.add(
        ImpactFindingSpec(
          id: 'imp_dom_${_slugId(domain.id)}',
          targetKind: ImpactTargetKind.domain,
          targetId: domain.id,
          targetCode: domain.domainCode,
          targetName: domain.name,
          targetDomainId: domain.id,
          targetDomainName: domain.name,
          sourceScope: 'design',
          impactLevel: level,
          actionType: action,
          similarityScore: match.score,
          matchedTerms: match.matchedTerms,
          rationale:
              'Le domaine existant « ${domain.name} » (${domain.domainCode} · $assetSummary) recouvre les concepts : ${match.matchedTerms.join(', ')}.',
          proposedChanges: match.score >= 60
              ? 'Rattacher la feature au Bounded Context « ${domain.name} » ou aligner ses contrats/modèles sur ce domaine.'
              : 'Prévoir une intégration inter-domaines (API ou événements domaine) avec « ${domain.name} ».',
          linkedRequirementIds: match.linkedRefs,
          autoDetected: true,
        ),
      );
    }

    // 2. Recherche parmi les Services / Systèmes existants.
    final matchedServicesByDomain = <String, List<(Microservice, int)>>{};
    for (final svc in activeServices) {
      final domain = domainsById[svc.domainId]!;
      final primaryTokens = _tokenize(
        '${svc.name} ${svc.serviceCode} ${svc.vendor}',
      );
      final secondaryText = StringBuffer()
        ..writeln(svc.description)
        ..writeln(
          svc.capabilities
              .where((c) => c.isActive)
              .map((c) => '${c.name} ${c.code} ${c.description}')
              .join(' '),
        );
      var match = profile.matchAgainst(
        primaryTokens: primaryTokens,
        secondaryTokens: _tokenize(secondaryText.toString()),
        exactNames: <String>[
          svc.name,
          svc.serviceCode,
          if (svc.vendor.isNotEmpty) svc.vendor,
        ],
      );

      // Bonus explicite si un système externe EXT-* de l'Event Storming cite ce service.
      final extExact = profile.externalSystemNames.any(
        (ext) =>
            _normCompact(ext) == _normCompact(svc.name) ||
            _normCompact(ext) == _normCompact(svc.serviceCode) ||
            (svc.vendor.isNotEmpty &&
                _normCompact(ext) == _normCompact(svc.vendor)),
      );
      if (extExact && match.score < 85) {
        match = _MatchResult(
          score: 88,
          matchedTerms: <String>{
            ...match.matchedTerms,
            svc.name.toLowerCase(),
          }.toList(),
          linkedRefs: match.linkedRefs,
        );
      }

      if (match.score < 24) continue;
      matchedServicesByDomain
          .putIfAbsent(domain.id, () => <(Microservice, int)>[])
          .add((svc, match.score));

      final action = svc.kind.isOffTheShelf
          ? ImpactActionType.integrate
          : (match.score >= 65
                ? ImpactActionType.extend
                : ImpactActionType.integrate);
      final level = match.score >= 60
          ? ImpactLevel.high
          : (match.score >= 38 ? ImpactLevel.medium : ImpactLevel.low);

      detectedFindings.add(
        ImpactFindingSpec(
          id: 'imp_svc_${_slugId(svc.id)}',
          targetKind: ImpactTargetKind.service,
          targetId: svc.id,
          targetCode: svc.serviceCode,
          targetName: svc.name,
          targetDomainId: domain.id,
          targetDomainName: '${domain.name} · ${svc.kind.shortLabel}',
          sourceScope: 'design',
          impactLevel: level,
          actionType: action,
          similarityScore: match.score,
          matchedTerms: match.matchedTerms,
          rationale:
              '${svc.kind.label} « ${svc.name} » (${svc.serviceCode}, domaine ${domain.name}) partage les concepts : ${match.matchedTerms.join(', ')}.'
              '${extExact ? ' Référencé explicitement comme système externe dans l’Event Storming.' : ''}',
          proposedChanges: svc.kind.isOffTheShelf
              ? 'Consommer « ${svc.name} » via un adaptateur sortant / ACL dédié sans dupliquer l’intégration.'
              : 'Vérifier si les nouveaux cas d’usage étendent « ${svc.name} » (endpoints / contrats) ou consomment son API existante.',
          linkedRequirementIds: match.linkedRefs,
          autoDetected: true,
        ),
      );
    }

    // 3. Recherche parmi les Capacités et Sous-capacités existantes.
    final matchedCapabilities =
        <(FunctionalDomain, Microservice, SystemCapability, int, List<String>)>[];
    for (final svc in activeServices) {
      final domain = domainsById[svc.domainId]!;
      for (final cap in svc.capabilities) {
        if (!cap.isActive) continue;
        final activeSubs = cap.subCapabilities.where((s) => s.isActive).toList();
        final primaryTokens = _tokenize('${cap.name} ${cap.code}');
        final secondaryText = StringBuffer()
          ..writeln(cap.description)
          ..writeln(
            activeSubs
                .map((s) => '${s.name} ${s.code} ${s.description}')
                .join(' '),
          );
        final match = profile.matchAgainst(
          primaryTokens: primaryTokens,
          secondaryTokens: _tokenize(secondaryText.toString()),
          exactNames: <String>[
            cap.name,
            cap.code,
            for (final sub in activeSubs) sub.name,
          ],
        );

        if (match.score < 24) continue;
        matchedCapabilities.add((domain, svc, cap, match.score, match.matchedTerms));

        final isDecommissioning =
            cap.maturity == CapabilityMaturity.decommissioning;
        final action = isDecommissioning
            ? ImpactActionType.createNew
            : (cap.maturity == CapabilityMaturity.existing
                  ? (match.score >= 65
                        ? ImpactActionType.reuse
                        : ImpactActionType.integrate)
                  : ImpactActionType.extend);
        final level = isDecommissioning || match.score >= 60
            ? ImpactLevel.high
            : (match.score >= 38 ? ImpactLevel.medium : ImpactLevel.low);

        final matchedSubNames = <String>[
          for (final sub in activeSubs)
            if (profile
                    .matchAgainst(
                      primaryTokens: _tokenize('${sub.name} ${sub.code}'),
                      secondaryTokens: _tokenize(sub.description),
                      exactNames: <String>[sub.name, sub.code],
                    )
                    .score >=
                25)
              sub.name,
        ];

        detectedFindings.add(
          ImpactFindingSpec(
            id: 'imp_cap_${_slugId('${svc.id}_${cap.id}')}',
            targetKind: ImpactTargetKind.capability,
            targetId: cap.id,
            targetCode: cap.code,
            targetName: cap.name,
            targetDomainId: domain.id,
            targetDomainName: '${domain.name} › ${svc.name}',
            sourceScope: 'design',
            impactLevel: level,
            actionType: action,
            similarityScore: match.score,
            matchedTerms: match.matchedTerms,
            rationale:
                'Capacité ${cap.strategicType.label} (${cap.maturity.label}) portée par « ${svc.name} » (${domain.name}). '
                'Termes communs : ${match.matchedTerms.join(', ')}.'
                '${matchedSubNames.isNotEmpty ? ' Sous-capacités proches : ${matchedSubNames.join(', ')}.' : ''}',
            proposedChanges: isDecommissioning
                ? 'Attention : capacité en cours de décommissionnement — ne pas s’y coupler durablement, prévoir une trajectoire cible.'
                : (cap.maturity == CapabilityMaturity.existing
                      ? 'Mutualiser / réutiliser la capacité existante « ${cap.name} » au lieu de la redévelopper.'
                      : 'Aligner le périmètre de la feature avec la capacité « ${cap.name} » (${cap.maturity.label}).'),
            linkedRequirementIds: match.linkedRefs,
            autoDetected: true,
          ),
        );

        if (isDecommissioning) {
          detectedRisks.add(
            'La capacité « ${cap.name} » (${svc.name} / ${domain.name}) est marquée « À décommissionner » : éviter toute nouvelle dépendance directe.',
          );
        }
      }
    }

    // 4a. Recherche parmi les Objets métiers existants dans les domaines Design.
    final matchedDesignObjects =
        <(FunctionalDomain, FeatureObjectSyncCandidate, int, List<String>)>[];
    for (final domain in activeDomains) {
      final candidates =
          designCandidatesByDomain[domain.id] ??
          const <FeatureObjectSyncCandidate>[];
      for (final candidate in candidates) {
        final obj = candidate.rawObject;
        final primaryTokens = _tokenize('${obj.name} ${obj.technicalName}');
        final secondaryText = StringBuffer()
          ..writeln(obj.description)
          ..writeln(
            obj.attributes
                .map((a) => '${a.name} ${a.description}')
                .join(' '),
          )
          ..writeln(
            obj.lifecycleStates
                .map((s) => '${s.name} ${s.label}')
                .join(' '),
          );
        final match = profile.matchAgainst(
          primaryTokens: primaryTokens,
          secondaryTokens: _tokenize(secondaryText.toString()),
          exactNames: <String>[obj.name, obj.technicalName],
        );
        if (match.score < 24) continue;
        matchedDesignObjects.add((domain, candidate, match.score, match.matchedTerms));

        final action = match.score >= 70
            ? ImpactActionType.reuse
            : ImpactActionType.extend;
        final level = match.score >= 60
            ? ImpactLevel.high
            : (match.score >= 38 ? ImpactLevel.medium : ImpactLevel.low);

        detectedFindings.add(
          ImpactFindingSpec(
            id: 'imp_dobj_${_slugId('${domain.id}_${obj.technicalName}')}',
            targetKind: ImpactTargetKind.businessObject,
            targetId: obj.id,
            targetCode: obj.technicalName,
            targetName: obj.name,
            targetDomainId: domain.id,
            targetDomainName: 'Design · ${domain.name}',
            sourceScope: 'design',
            impactLevel: level,
            actionType: action,
            similarityScore: match.score,
            matchedTerms: match.matchedTerms,
            rationale:
                'Modèle Design « ${obj.technicalName} » (${candidate.contractType}, ${obj.attributes.length} attribut(s)) déjà défini dans le domaine ${domain.name}. '
                'Concepts communs : ${match.matchedTerms.join(', ')}.',
            proposedChanges:
                'À l’étape Objets métiers, importer / réutiliser « ${obj.technicalName} » (id: ${obj.id}) depuis Design et n’y ajouter que des extensions additives compatibles.',
            linkedRequirementIds: match.linkedRefs,
            autoDetected: true,
          ),
        );
      }
    }

    // 4b. Recherche parmi les Objets métiers existants dans les features sœurs.
    final matchedSiblingObjects =
        <(SpecFeatureSpec, BusinessObjectSpec, int, List<String>)>[];
    for (final feature in project.allFeatures) {
      if (feature.id == project.activeFeatureId ||
          feature.effectiveStatus == SpecPortfolioStatus.archived) {
        continue;
      }
      for (final obj in feature.businessObjects) {
        final primaryTokens = _tokenize('${obj.name} ${obj.technicalName}');
        final secondaryText = StringBuffer()
          ..writeln(obj.description)
          ..writeln(
            obj.attributes
                .map((a) => '${a.name} ${a.description}')
                .join(' '),
          );
        final match = profile.matchAgainst(
          primaryTokens: primaryTokens,
          secondaryTokens: _tokenize(secondaryText.toString()),
          exactNames: <String>[obj.name, obj.technicalName],
        );
        if (match.score < 24) continue;
        matchedSiblingObjects.add((feature, obj, match.score, match.matchedTerms));

        final isValidated =
            feature.effectiveStatus == SpecPortfolioStatus.validated;
        final action = match.score >= 70
            ? ImpactActionType.reuse
            : ImpactActionType.extend;
        final level = isValidated || match.score >= 60
            ? ImpactLevel.high
            : (match.score >= 38 ? ImpactLevel.medium : ImpactLevel.low);

        detectedFindings.add(
          ImpactFindingSpec(
            id: 'imp_fobj_${_slugId('${feature.id}_${obj.id}')}',
            targetKind: ImpactTargetKind.businessObject,
            targetId: obj.id,
            targetCode: obj.technicalName,
            targetName: obj.name,
            targetDomainName:
                '${feature.displayLabel} (${feature.effectiveStatus.label})',
            sourceScope: 'feature',
            impactLevel: level,
            actionType: action,
            similarityScore: match.score,
            matchedTerms: match.matchedTerms,
            rationale:
                'Objet métier « ${obj.technicalName} » (${obj.attributes.length} attribut(s)) déjà modélisé dans la feature sœur ${feature.displayLabel} (${feature.effectiveStatus.label}). '
                'Concepts communs : ${match.matchedTerms.join(', ')}.',
            proposedChanges: isValidated
                ? 'Politique additive_warn_on_validated : réutiliser exactement l’id « ${obj.id} » et « ${obj.technicalName} » sans casser les attributs ou états existants.'
                : 'Importer / synchroniser « ${obj.technicalName} » depuis ${feature.displayLabel} à l’étape Objets métiers pour éviter toute duplication.',
            linkedRequirementIds: match.linkedRefs,
            autoDetected: true,
          ),
        );

        if (isValidated) {
          detectedRisks.add(
            'L’objet métier « ${obj.technicalName} » appartient à la feature validée ${feature.displayLabel} : toute évolution doit rester strictement additive (politique additive_warn_on_validated).',
          );
        }
      }
    }

    // 5. Génération des Propositions de similitudes dans le design de l'architecture.
    _generateArchitectureSimilarities(
      project: project,
      domainCatalog: domainCatalog,
      activeDomains: activeDomains,
      domainsById: domainsById,
      servicesByDomain: servicesByDomain,
      designCandidatesByDomain: designCandidatesByDomain,
      matchedDomainScores: matchedDomainScores,
      matchedServicesByDomain: matchedServicesByDomain,
      matchedCapabilities: matchedCapabilities,
      matchedDesignObjects: matchedDesignObjects,
      matchedSiblingObjects: matchedSiblingObjects,
      profile: profile,
      outSimilarities: detectedSimilarities,
    );

    // Tri par pertinence décroissante.
    detectedFindings.sort((a, b) {
      final scoreCmp = b.similarityScore.compareTo(a.similarityScore);
      if (scoreCmp != 0) return scoreCmp;
      return a.targetKind.index.compareTo(b.targetKind.index);
    });
    detectedSimilarities.sort(
      (a, b) => b.similarityScore.compareTo(a.similarityScore),
    );

    // Fusion intelligente avec l'existant pour préserver les décisions utilisateur
    // et les ajouts manuels / IA.
    final existing = project.impactAnalysis;
    final existingFindingsById = <String, ImpactFindingSpec>{
      for (final f in existing.findings) f.id: f,
    };
    final existingSimsById = <String, ArchitectureSimilaritySpec>{
      for (final s in existing.similarities) s.id: s,
    };

    var addedFindings = 0;
    var updatedFindings = 0;
    final mergedFindings = <ImpactFindingSpec>[];
    final seenFindingIds = <String>{};

    // Conserve d'abord les éléments manuels/IA non auto-détectés.
    for (final f in existing.findings) {
      if (!f.autoDetected) {
        mergedFindings.add(f);
        seenFindingIds.add(f.id);
      }
    }
    for (final detected in detectedFindings) {
      if (!seenFindingIds.add(detected.id)) continue;
      final prev = existingFindingsById[detected.id];
      if (prev != null) {
        updatedFindings++;
        mergedFindings.add(
          detected.copyWith(
            code: prev.code,
            status: prev.status,
          ),
        );
      } else {
        addedFindings++;
        mergedFindings.add(detected);
      }
    }
    // Conserve aussi les anciens constats auto-détectés déjà validés/écartés par l'utilisateur.
    for (final f in existing.findings) {
      if (f.autoDetected &&
          f.status != ImpactDecisionStatus.proposed &&
          seenFindingIds.add(f.id)) {
        mergedFindings.add(f);
      }
    }

    var addedSims = 0;
    var updatedSims = 0;
    final mergedSimilarities = <ArchitectureSimilaritySpec>[];
    final seenSimIds = <String>{};

    for (final s in existing.similarities) {
      if (!s.autoDetected) {
        mergedSimilarities.add(s);
        seenSimIds.add(s.id);
      }
    }
    for (final detected in detectedSimilarities) {
      if (!seenSimIds.add(detected.id)) continue;
      final prev = existingSimsById[detected.id];
      if (prev != null) {
        updatedSims++;
        mergedSimilarities.add(
          detected.copyWith(
            code: prev.code,
            status: prev.status,
          ),
        );
      } else {
        addedSims++;
        mergedSimilarities.add(detected);
      }
    }
    for (final s in existing.similarities) {
      if (s.autoDetected &&
          s.status != ImpactDecisionStatus.proposed &&
          seenSimIds.add(s.id)) {
        mergedSimilarities.add(s);
      }
    }

    // Attribution des codes IMP-xxx et SIM-xxx manquants.
    final numberedFindings = _assignFindingCodes(mergedFindings);
    final numberedSimilarities = _assignSimilarityCodes(mergedSimilarities);

    final mergedRisks = <String>{
      ...existing.risks,
      ...detectedRisks,
    }.toList();

    final summary = existing.summary.trim().isNotEmpty
        ? existing.summary
        : _buildAutoSummary(
            findings: numberedFindings,
            similarities: numberedSimilarities,
            inventory: inventory,
          );

    final nextSpec = ImpactAnalysisSpec(
      summary: summary,
      findings: numberedFindings,
      similarities: numberedSimilarities,
      risks: mergedRisks,
      lastAnalyzedAt: timestamp,
    );

    return ImpactAnalysisScanResult(
      spec: nextSpec,
      inventory: inventory,
      addedFindingsCount: addedFindings,
      updatedFindingsCount: updatedFindings,
      addedSimilaritiesCount: addedSims,
      updatedSimilaritiesCount: updatedSims,
    );
  }

  /// Retourne les constats `businessObject` validés (`accepted`) éligibles à
  /// alimenter l'étape 6 (Objets métiers) : actions `reuse`, `extend`, `modify` ou `createNew`.
  static List<ImpactFindingSpec> eligibleAcceptedBusinessObjectFindings(
    ImpactAnalysisSpec spec,
  ) => <ImpactFindingSpec>[
    for (final f in spec.findings)
      if (f.targetKind == ImpactTargetKind.businessObject &&
          f.status == ImpactDecisionStatus.accepted &&
          f.actionType != ImpactActionType.integrate)
        f,
  ];

  /// Alimente l'étape 6 (Objets métiers) à partir des constats `businessObject`
  /// validés (`accepted`) de `project.impactAnalysis` :
  /// - réutilise/fusionne en 3-voies les objets provenant d'un domaine Design ou
  ///   d'une feature sœur via [FeatureObjectSyncEngine.executeSync] (en posant
  ///   les `objectSyncBaselines`),
  /// - crée un squelette d'objet métier propre pour tout constat manuel validé
  ///   sans source amont.
  static ImpactBusinessObjectSyncResult applyAcceptedBusinessObjectsToSpec({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    DateTime? now,
  }) {
    final eligible = eligibleAcceptedBusinessObjectFindings(
      project.impactAnalysis,
    );
    if (eligible.isEmpty) {
      return ImpactBusinessObjectSyncResult(updatedProject: project);
    }

    // Construit le pool des candidats Design (domaines actifs).
    final designCandidatesByDomain =
        <String, List<FeatureObjectSyncCandidate>>{};
    final allDesignCandidates = <FeatureObjectSyncCandidate>[];
    for (final domain in domainCatalog.domains) {
      if (!domain.isActive) continue;
      final list = FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
        domain: domain,
        catalog: domainCatalog,
        modelPreferences: project.businessObjectModelPreferences,
      );
      designCandidatesByDomain[domain.id] = list;
      allDesignCandidates.addAll(list);
    }

    // Construit le pool des candidats des features sœurs non archivées.
    final allFeatureCandidates = <FeatureObjectSyncCandidate>[];
    for (final f in project.allFeatures) {
      if (f.id == project.activeFeatureId ||
          f.effectiveStatus == SpecPortfolioStatus.archived) {
        continue;
      }
      allFeatureCandidates.addAll(
        FeatureObjectSyncEngine.listCandidatesFromFeature(
          project: project,
          sourceFeatureId: f.id,
        ),
      );
    }

    FeatureObjectSyncCandidate? findCandidate(
      ImpactFindingSpec finding,
      List<FeatureObjectSyncCandidate> pool,
    ) {
      final idNorm = finding.targetId.trim().toLowerCase();
      final codeNorm = finding.targetCode.trim().toLowerCase();
      final nameNorm = finding.targetName.trim().toLowerCase();
      for (final c in pool) {
        if (idNorm.isNotEmpty &&
            (c.id.trim().toLowerCase() == idNorm ||
                c.rawObject.id.trim().toLowerCase() == idNorm ||
                c.sourceEntryId.trim().toLowerCase() == idNorm)) {
          return c;
        }
      }
      for (final c in pool) {
        if (codeNorm.isNotEmpty &&
            c.rawObject.technicalName.trim().toLowerCase() == codeNorm) {
          return c;
        }
      }
      for (final c in pool) {
        if (nameNorm.isNotEmpty &&
            (c.rawObject.name.trim().toLowerCase() == nameNorm ||
                c.rawObject.technicalName.trim().toLowerCase() == nameNorm)) {
          return c;
        }
      }
      return null;
    }

    final syncChoices = <FeatureObjectSyncChoice>[];
    final seenChoiceKeys = <String>{};
    final unmatchedManualFindings = <ImpactFindingSpec>[];
    final skippedNames = <String>[];

    for (final finding in eligible) {
      FeatureObjectSyncCandidate? matched;
      if (finding.sourceScope == 'feature') {
        matched = findCandidate(finding, allFeatureCandidates);
        matched ??= findCandidate(finding, allDesignCandidates);
      } else {
        final scopedDesign = finding.targetDomainId.trim().isNotEmpty
            ? (designCandidatesByDomain[finding.targetDomainId.trim()] ??
                  const <FeatureObjectSyncCandidate>[])
            : allDesignCandidates;
        matched = findCandidate(finding, scopedDesign);
        matched ??= findCandidate(finding, allDesignCandidates);
        matched ??= findCandidate(finding, allFeatureCandidates);
      }

      if (matched != null) {
        final dedupeKey =
            '${matched.sourceKind.name}:${matched.sourceDomainId}:${matched.sourceFeatureId}:${matched.id}';
        if (seenChoiceKeys.add(dedupeKey)) {
          syncChoices.add(
            matched.toChoice(
              resolution: FeatureObjectSyncResolution.smartMerge,
            ),
          );
        }
      } else {
        unmatchedManualFindings.add(finding);
      }
    }

    var current = project;
    final importedIds = <String>[];
    final mergedIds = <String>[];
    final createdStubIds = <String>[];

    if (syncChoices.isNotEmpty) {
      final syncRes = FeatureObjectSyncEngine.executeSync(
        project: current,
        catalog: domainCatalog,
        modelPreferences: current.businessObjectModelPreferences,
        choices: syncChoices,
        now: now,
      );
      current = syncRes.updatedProject;
      importedIds.addAll(syncRes.importedObjectIds);
      mergedIds.addAll(syncRes.mergedObjectIds);
      skippedNames.addAll(syncRes.skippedObjectNames);
    }

    if (unmatchedManualFindings.isNotEmpty) {
      final existingObjects = List<BusinessObjectSpec>.from(
        current.businessObjects,
      );
      var addedAnyStub = false;
      for (final finding in unmatchedManualFindings) {
        final techNameRaw = finding.targetCode.trim().isNotEmpty
            ? finding.targetCode.trim()
            : finding.targetName.trim();
        final techName = BusinessAttribute.isValidDslIdentifier(techNameRaw)
            ? techNameRaw
            : BusinessAttribute.toPascalCaseDslIdentifier(techNameRaw);
        final alreadyPresent = existingObjects.any(
          (o) =>
              o.technicalName.toLowerCase() == techName.toLowerCase() ||
              o.name.toLowerCase() == finding.targetName.trim().toLowerCase(),
        );
        if (alreadyPresent) {
          skippedNames.add(finding.targetName);
          continue;
        }
        final stubId = finding.targetId.trim().isNotEmpty
            ? finding.targetId.trim()
            : 'obj_${_slugId(techName)}';
        final finalId = existingObjects.any((o) => o.id == stubId)
            ? '${stubId}_impact'
            : stubId;
        final descParts = <String>[
          if (finding.rationale.trim().isNotEmpty) finding.rationale.trim(),
          if (finding.proposedChanges.trim().isNotEmpty)
            finding.proposedChanges.trim(),
        ];
        existingObjects.add(
          BusinessObjectSpec(
            id: finalId,
            name: finding.targetName.trim(),
            technicalName: techName,
            description: descParts.join(' — '),
          ),
        );
        createdStubIds.add(finalId);
        addedAnyStub = true;
      }
      if (addedAnyStub) {
        current = current.copyWith(businessObjects: existingObjects);
      }
    }

    return ImpactBusinessObjectSyncResult(
      updatedProject: current,
      importedObjectIds: importedIds,
      mergedObjectIds: mergedIds,
      createdStubObjectIds: createdStubIds,
      skippedFindingNames: skippedNames,
    );
  }

  static void _generateArchitectureSimilarities({
    required SpecForgeProject project,
    required DomainCatalog domainCatalog,
    required List<FunctionalDomain> activeDomains,
    required Map<String, FunctionalDomain> domainsById,
    required Map<String, List<Microservice>> servicesByDomain,
    required Map<String, List<FeatureObjectSyncCandidate>>
    designCandidatesByDomain,
    required Map<String, int> matchedDomainScores,
    required Map<String, List<(Microservice, int)>> matchedServicesByDomain,
    required List<
      (FunctionalDomain, Microservice, SystemCapability, int, List<String>)
    >
    matchedCapabilities,
    required List<
      (FunctionalDomain, FeatureObjectSyncCandidate, int, List<String>)
    >
    matchedDesignObjects,
    required List<(SpecFeatureSpec, BusinessObjectSpec, int, List<String>)>
    matchedSiblingObjects,
    required _FeatureSignalProfile profile,
    required List<ArchitectureSimilaritySpec> outSimilarities,
  }) {
    // A. Similitudes de frontière de domaine & topologie de services par domaine pertinent.
    final relevantDomainIds = <String>{
      ...matchedDomainScores.keys,
      ...matchedServicesByDomain.keys,
      for (final item in matchedDesignObjects) item.$1.id,
      for (final item in matchedCapabilities) item.$1.id,
    };

    for (final domainId in relevantDomainIds) {
      final domain = domainsById[domainId];
      if (domain == null) continue;
      final services = servicesByDomain[domainId] ?? const <Microservice>[];
      final domainScore = matchedDomainScores[domainId] ?? 50;

      // Topologie de services similaire (ex. Front + BFF + Microservice + App externe).
      if (services.length >= 2) {
        final kinds = services.map((s) => s.kind.shortLabel).toSet().toList();
        final reusable = <String>[
          'Domaine applicatif ${domain.name} (${domain.domainCode})',
          for (final s in services.take(5))
            '${s.kind.shortLabel} : ${s.name} (${s.serviceCode})',
        ];
        outSimilarities.add(
          ArchitectureSimilaritySpec(
            id: 'sim_topo_${_slugId(domain.id)}',
            title:
                'S’aligner sur la topologie d’applicatifs du domaine applicatif « ${domain.name} »',
            category: ArchitectureSimilarityCategory.serviceTopology,
            sourceLabel:
                'Domaine applicatif ${domain.name} (${domain.domainCode})',
            sourceDomainId: domain.id,
            similarityScore: (domainScore + 8).clamp(40, 95),
            similarityDescription:
                'Le domaine applicatif « ${domain.name} » structure déjà ${services.length} composant(s) (${kinds.join(', ')}) couvrant un périmètre proche de cette feature.',
            designRecommendation:
                'Reproduire ou étendre ce découpage d’urbanisme (${kinds.join(' + ')}) plutôt que d’introduire une architecture parallèle, et réutiliser les connecteurs externes déjà déclarés.',
            reusableElements: reusable,
            tradeoffs:
                'Vérifier l’autonomie de déploiement et les frontières de responsabilité entre services pour éviter un couplage excessif.',
            autoDetected: true,
          ),
        );
      }

      // Similitudes de patterns d'intégration (Inbound API, Outbound ACL, Orchestration / Sagas).
      final inboundCount = domain.inboundEndpoints?.roots.length ?? 0;
      final outboundCount = domain.outboundMappings?.roots.length ?? 0;
      final ucSpec = domain.useCaseOrchestration;
      final useCaseCount = ucSpec?.useCases.length ?? 0;
      final sagaCount = ucSpec?.sagas.length ?? 0;
      final patterns = <String>{
        if (ucSpec != null) ...[
          for (final uc in ucSpec.useCases)
            for (final p in uc.designPatterns) p.pattern.label,
          for (final saga in ucSpec.sagas)
            for (final p in saga.designPatterns) p.pattern.label,
        ],
      }.where((p) => p.trim().isNotEmpty).toList();

      if (inboundCount > 0 ||
          outboundCount > 0 ||
          useCaseCount > 0 ||
          sagaCount > 0) {
        final patternParts = <String>[
          if (inboundCount > 0) '$inboundCount point(s) d’entrée API/Event',
          if (outboundCount > 0) '$outboundCount mapping(s) sortant(s) ACL',
          if (useCaseCount > 0) '$useCaseCount cas d’usage applicatif(s)',
          if (sagaCount > 0) '$sagaCount saga(s) d’orchestration',
        ];
        outSimilarities.add(
          ArchitectureSimilaritySpec(
            id: 'sim_int_${_slugId(domain.id)}',
            title:
                'Réutiliser les patterns d’intégration & orchestration de « ${domain.name} »',
            category: ArchitectureSimilarityCategory.integrationPattern,
            sourceLabel:
                'Domaine applicatif ${domain.name} (${domain.domainCode})',
            sourceDomainId: domain.id,
            similarityScore: (domainScore + 5).clamp(40, 92),
            similarityDescription:
                'Le domaine applicatif « ${domain.name} » formalise déjà ${patternParts.join(', ')}'
                '${patterns.isNotEmpty ? ' avec les design patterns : ${patterns.take(5).join(', ')}' : ''}.',
            designRecommendation:
                'Adopter les mêmes conventions d’exposition entrante, de couche anti-corruption (ACL) sortante et d’orchestration applicative pour garantir l’homogénéité du SI.',
            reusableElements: <String>[
              ...patternParts,
              for (final p in patterns.take(5)) 'Pattern : $p',
              if (domain.frontendDesign?.hasContent == true)
                'Design System & écrans Frontend de ${domain.name}',
            ],
            tradeoffs:
                'Adapter la granularité synchrone/asynchrone aux contraintes non fonctionnelles (ENF) spécifiques à la feature.',
            autoDetected: true,
          ),
        );
      }
    }

    // B. Similitude de mutualisation de capacités existantes.
    final reusableCaps = matchedCapabilities
        .where((e) => e.$3.maturity != CapabilityMaturity.decommissioning)
        .toList();
    if (reusableCaps.isNotEmpty) {
      final topCap = reusableCaps.first;
      outSimilarities.add(
        ArchitectureSimilaritySpec(
          id: 'sim_cap_mutualization',
          title: 'Mutualiser les capacités existantes identifiées (${reusableCaps.length})',
          category: ArchitectureSimilarityCategory.capabilityReuse,
          sourceLabel: '${topCap.$1.name} › ${topCap.$2.name}',
          sourceDomainId: topCap.$1.id,
          similarityScore: topCap.$4.clamp(45, 95),
          similarityDescription:
              '${reusableCaps.length} capacité(s) déjà cartographiée(s) couvrent tout ou partie des besoins exprimés dans le cahier d’exigence / Event Storming.',
          designRecommendation:
              'Privilégier la consommation ou l’extension des capacités existantes (notamment les capacités Generic/Supporting) afin de limiter la dette d’architecture et la duplication fonctionnelle.',
          reusableElements: <String>[
            for (final item in reusableCaps.take(6))
              '${item.$3.name} [${item.$3.strategicType.label} · ${item.$3.maturity.shortLabel}] (${item.$2.name})',
          ],
          tradeoffs:
              'Coordonner la feuille de route avec les équipes propriétaires si des évolutions de contrat de capacité sont nécessaires.',
          autoDetected: true,
        ),
      );
    }

    // C. Similitude de modèle de données (Objets métiers Design & Features sœurs + Value Objects).
    final matchedVos = <(ValueObjectSpec, String, int)>[];
    for (final vo in domainCatalog.sharedValueObjects) {
      final match = profile.matchAgainst(
        primaryTokens: _tokenize('${vo.name} ${vo.technicalName}'),
        secondaryTokens: _tokenize(vo.description),
        exactNames: <String>[vo.name, vo.technicalName],
      );
      if (match.score >= 25) {
        matchedVos.add((vo, 'Shared Kernel', match.score));
      }
    }
    for (final d in activeDomains) {
      for (final vo in d.valueObjects) {
        final match = profile.matchAgainst(
          primaryTokens: _tokenize('${vo.name} ${vo.technicalName}'),
          secondaryTokens: _tokenize(vo.description),
          exactNames: <String>[vo.name, vo.technicalName],
        );
        if (match.score >= 25) {
          matchedVos.add((vo, 'Domaine ${d.name}', match.score));
        }
      }
    }

    if (matchedDesignObjects.isNotEmpty ||
        matchedSiblingObjects.isNotEmpty ||
        matchedVos.isNotEmpty) {
      final topScore = <int>[
        for (final o in matchedDesignObjects) o.$3,
        for (final o in matchedSiblingObjects) o.$3,
        for (final v in matchedVos) v.$3,
      ].fold<int>(50, (a, b) => a > b ? a : b);

      final reusable = <String>[
        for (final item in matchedDesignObjects.take(5))
          'Design ${item.$1.domainCode} : ${item.$2.rawObject.technicalName}',
        for (final item in matchedSiblingObjects.take(5))
          '${item.$1.displayLabel} : ${item.$2.technicalName}',
        for (final item in matchedVos.take(5))
          'VO ${item.$1.technicalName} (${item.$2})',
      ];
      outSimilarities.add(
        ArchitectureSimilaritySpec(
          id: 'sim_data_model_reuse',
          title:
              'Aligner les futurs Objets métiers sur les modèles et Value Objects existants',
          category: ArchitectureSimilarityCategory.dataModel,
          sourceLabel: matchedDesignObjects.isNotEmpty
              ? 'Design · ${matchedDesignObjects.first.$1.name}'
              : (matchedSiblingObjects.isNotEmpty
                    ? matchedSiblingObjects.first.$1.displayLabel
                    : 'Shared Kernel Value Objects'),
          sourceDomainId: matchedDesignObjects.isNotEmpty
              ? matchedDesignObjects.first.$1.id
              : '',
          similarityScore: topScore.clamp(45, 96),
          similarityDescription:
              '${matchedDesignObjects.length} modèle(s) Design, ${matchedSiblingObjects.length} objet(s) de features sœurs et ${matchedVos.length} Value Object(s) correspondent aux concepts de la feature.',
          designRecommendation:
              'À l’étape suivante (Objets métiers), réutiliser exactement leurs noms techniques (`technicalName`) et identifiants canoniques via l’import/synchronisation, et reprendre les conventions des Value Objects existants.',
          reusableElements: reusable,
          tradeoffs:
              'Appliquer des ajouts strictement additifs sur les objets déjà promus en Design ou issus de features validées.',
          autoDetected: true,
        ),
      );
    }

    // D. Si le projet utilise un Event Storming multi-contextes et des domaines existent : frontière de domaine.
    if (project.eventStorming.documents.isNotEmpty &&
        matchedDomainScores.isNotEmpty) {
      final topDomainEntry = matchedDomainScores.entries.reduce(
        (a, b) => a.value >= b.value ? a : b,
      );
      final domain = domainsById[topDomainEntry.key];
      if (domain != null) {
        final ctxNames = project.eventStorming.documents
            .map((d) => d.meta.boundedContext)
            .where((c) => c.trim().isNotEmpty)
            .toList();
        outSimilarities.add(
          ArchitectureSimilaritySpec(
            id: 'sim_boundary_${_slugId(domain.id)}',
            title:
                'Cartographier les Bounded Contexts Event Storming vers « ${domain.name} »',
            category: ArchitectureSimilarityCategory.domainBoundary,
            sourceLabel:
                'Domaine applicatif ${domain.name} (${domain.domainCode})',
            sourceDomainId: domain.id,
            similarityScore: topDomainEntry.value.clamp(45, 95),
            similarityDescription:
                'Les Bounded Contexts modélisés en Event Storming (${ctxNames.join(', ')}) recoupent fortement le domaine applicatif existant « ${domain.name} ».',
            designRecommendation:
                'Confirmer si chaque Bounded Context enrichit le domaine applicatif « ${domain.name} » ou justifie un nouveau domaine applicatif autonome dialoguant par événements domaine.',
            reusableElements: <String>[
              'Domaine applicatif cible : ${domain.name} (${domain.domainCode})',
              for (final c in ctxNames.take(4)) 'Bounded Context : $c',
            ],
            tradeoffs:
                'Éviter la fragmentation en micro-domaines trop fins tout en préservant l’autonomie des agrégats cœur.',
            autoDetected: true,
          ),
        );
      }
    }
  }

  static List<ImpactFindingSpec> _assignFindingCodes(
    List<ImpactFindingSpec> findings,
  ) {
    final used = <String>{
      for (final f in findings)
        if (f.code.trim().isNotEmpty) f.code.trim().toUpperCase(),
    };
    var nextIndex = 1;
    String allocate() {
      while (true) {
        final candidate = 'IMP-${nextIndex.toString().padLeft(3, '0')}';
        nextIndex++;
        if (used.add(candidate)) return candidate;
      }
    }

    return [
      for (final f in findings)
        f.code.trim().isNotEmpty ? f : f.copyWith(code: allocate()),
    ];
  }

  static List<ArchitectureSimilaritySpec> _assignSimilarityCodes(
    List<ArchitectureSimilaritySpec> similarities,
  ) {
    final used = <String>{
      for (final s in similarities)
        if (s.code.trim().isNotEmpty) s.code.trim().toUpperCase(),
    };
    var nextIndex = 1;
    String allocate() {
      while (true) {
        final candidate = 'SIM-${nextIndex.toString().padLeft(3, '0')}';
        nextIndex++;
        if (used.add(candidate)) return candidate;
      }
    }

    return [
      for (final s in similarities)
        s.code.trim().isNotEmpty ? s : s.copyWith(code: allocate()),
    ];
  }

  static String _buildAutoSummary({
    required List<ImpactFindingSpec> findings,
    required List<ArchitectureSimilaritySpec> similarities,
    required ImpactWorkspaceInventory inventory,
  }) {
    if (!inventory.hasAnyAsset) {
      return 'Aucun domaine applicatif, applicatif, capacité ou objet métier existant n’est encore référencé dans le workspace : la feature peut être conçue en création nouvelle (greenfield).';
    }
    if (findings.isEmpty && similarities.isEmpty) {
      return 'Analyse réalisée sur ${inventory.activeDomainsCount} domaine(s) applicatif(s), ${inventory.activeServicesCount} applicatif(s), ${inventory.activeCapabilitiesCount} capacité(s) et ${inventory.totalExistingObjectsCount} objet(s) métier existant(s) : aucun recoupement automatique significatif détecté.';
    }
    final domCount = findings
        .where((f) => f.targetKind == ImpactTargetKind.domain)
        .length;
    final svcCount = findings
        .where((f) => f.targetKind == ImpactTargetKind.service)
        .length;
    final capCount = findings
        .where((f) => f.targetKind == ImpactTargetKind.capability)
        .length;
    final objCount = findings
        .where((f) => f.targetKind == ImpactTargetKind.businessObject)
        .length;
    return 'Recherche d’impact exécutée sur le patrimoine existant : '
        '$domCount domaine(s) applicatif(s), $svcCount applicatif(s), $capCount capacité(s) et $objCount objet(s) métier impacté(s), '
        'avec ${similarities.length} proposition(s) de similitude d’architecture à arbitrer avant l’étape Objets métiers.';
  }

  static String _slugId(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');

  static String _normCompact(String raw) => _stripDiacritics(raw)
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '');

  /// Extrait les tokens normalisés (sans accents, camelCase/PascalCase découpés,
  /// sans mots vides) d'un texte métier ou technique.
  static Set<String> _tokenize(String input) {
    if (input.trim().isEmpty) return const <String>{};
    // Sépare camelCase / PascalCase avant passage en minuscules.
    final splitCamel = input.replaceAllMapped(
      RegExp(r'([a-z0-9])([A-Z])'),
      (m) => '${m[1]} ${m[2]}',
    );
    final stripped = _stripDiacritics(splitCamel).toLowerCase();
    final tokens = <String>{};
    for (final raw in stripped.split(RegExp(r'[^a-z0-9]+'))) {
      if (raw.length < 3) continue;
      if (_stopWords.contains(raw)) continue;
      tokens.add(raw);
      // Ajoute aussi la forme singulière basique pour rapprocher pluriels FR/EN.
      if (raw.length >= 5 && raw.endsWith('s') && !raw.endsWith('ss')) {
        tokens.add(raw.substring(0, raw.length - 1));
      }
    }
    return tokens;
  }

  static String _stripDiacritics(String input) {
    const replacements = <String, String>{
      'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a',
      'ç': 'c',
      'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e',
      'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i',
      'ñ': 'n',
      'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
      'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u',
      'ý': 'y', 'ÿ': 'y',
      'œ': 'oe', 'æ': 'ae',
      'À': 'A', 'Á': 'A', 'Â': 'A', 'Ã': 'A', 'Ä': 'A', 'Å': 'A',
      'Ç': 'C',
      'È': 'E', 'É': 'E', 'Ê': 'E', 'Ë': 'E',
      'Ì': 'I', 'Í': 'I', 'Î': 'I', 'Ï': 'I',
      'Ñ': 'N',
      'Ò': 'O', 'Ó': 'O', 'Ô': 'O', 'Õ': 'O', 'Ö': 'O',
      'Ù': 'U', 'Ú': 'U', 'Û': 'U', 'Ü': 'U',
      'Ý': 'Y',
      'Œ': 'OE', 'Æ': 'AE',
    };
    final buf = StringBuffer();
    for (var i = 0; i < input.length; i++) {
      final ch = input[i];
      buf.write(replacements[ch] ?? ch);
    }
    return buf.toString();
  }
}

class _MatchResult {
  const _MatchResult({
    required this.score,
    required this.matchedTerms,
    required this.linkedRefs,
  });

  final int score;
  final List<String> matchedTerms;
  final List<String> linkedRefs;
}

class _FeatureSignalProfile {
  _FeatureSignalProfile({
    required this.highWeightTokens,
    required this.normalWeightTokens,
    required this.exactPhraseNorms,
    required this.externalSystemNames,
    required this.tokenToRefs,
  });

  final Set<String> highWeightTokens;
  final Set<String> normalWeightTokens;
  final Set<String> exactPhraseNorms;
  final List<String> externalSystemNames;
  final Map<String, Set<String>> tokenToRefs;

  factory _FeatureSignalProfile.fromProject(SpecForgeProject project) {
    final high = <String>{};
    final normal = <String>{};
    final phrases = <String>{};
    final extNames = <String>[];
    final tokenToRefs = <String, Set<String>>{};

    void addHigh(String text, {String? ref}) {
      final trimmed = text.trim();
      if (trimmed.isEmpty) return;
      final compact = ImpactAnalysisEngine._normCompact(trimmed);
      if (compact.length >= 4) phrases.add(compact);
      for (final tok in ImpactAnalysisEngine._tokenize(trimmed)) {
        high.add(tok);
        if (ref != null && ref.isNotEmpty) {
          tokenToRefs.putIfAbsent(tok, () => <String>{}).add(ref);
        }
      }
    }

    void addNormal(String text, {String? ref}) {
      final trimmed = text.trim();
      if (trimmed.isEmpty) return;
      for (final tok in ImpactAnalysisEngine._tokenize(trimmed)) {
        normal.add(tok);
        if (ref != null && ref.isNotEmpty) {
          tokenToRefs.putIfAbsent(tok, () => <String>{}).add(ref);
        }
      }
    }

    addHigh(project.name);
    addNormal(project.initialIdea);
    final feat = project.activeFeature;
    if (!feat.isDefaultMetadata) {
      addHigh(feat.name);
      addNormal(feat.description);
    }

    // Étape 1 : Vision
    addNormal(project.vision.ideaSummary);
    addNormal(project.vision.problemStatement);
    addNormal(project.vision.valueProposition);
    for (final obj in project.vision.objectives) {
      addNormal(obj);
    }
    for (final p in project.vision.personas) {
      addHigh(p.name);
      addNormal(p.role);
    }
    for (final c in project.vision.constraints) {
      addNormal(c);
    }

    // Étape 2 : Lexique
    for (final t in project.lexicon.terms) {
      addHigh(t.term);
      addHigh(t.domain);
      for (final syn in t.synonyms) {
        addHigh(syn);
      }
      addNormal(t.definition);
    }

    // Étape 3 : Cahier des charges
    for (final mod in project.cahierDesCharges.modules) {
      addHigh(mod.name, ref: mod.name);
      addNormal(mod.description, ref: mod.name);
    }
    for (final req in project.cahierDesCharges.functionalRequirements) {
      final ref = req.code.isNotEmpty ? req.code : req.id;
      addHigh(req.title, ref: ref);
      addNormal(req.description, ref: ref);
    }
    for (final uc in project.cahierDesCharges.useCases) {
      addHigh(uc.title, ref: uc.id);
      for (final step in uc.mainFlow) {
        addNormal(step, ref: uc.id);
      }
    }
    for (final nfr in project.cahierDesCharges.nonFunctionalRequirements) {
      final ref = nfr.code.isNotEmpty ? nfr.code : nfr.id;
      addNormal('${nfr.title} ${nfr.description}', ref: ref);
    }

    // Étape 4 : Event Storming
    if (project.isStageEnabled(SpecForgeStage.eventStorming)) {
      for (final doc in project.eventStorming.documents) {
        addHigh(doc.meta.domain);
        addHigh(doc.meta.boundedContext);
        for (final agg in doc.catalog.aggregates) {
          addHigh(agg.name, ref: agg.id);
        }
        for (final ext in doc.catalog.externalSystems) {
          extNames.add(ext.name);
          addHigh(ext.name, ref: ext.id);
        }
        for (final act in doc.catalog.actors) {
          addNormal(act.name, ref: act.id);
        }
        for (final step in doc.flow) {
          addHigh(step.command.name);
          if (step.readModel != null) {
            addNormal(step.readModel!.name);
          }
          if (step.policy != null) {
            addNormal('${step.policy!.name} ${step.policy!.rule}');
          }
          for (final ev in step.emittedEvents) {
            addNormal(ev.name, ref: ev.id);
          }
        }
      }
    }

    // Objets déjà présents dans la feature active (si retour en arrière)
    for (final obj in project.businessObjects) {
      addHigh(obj.name);
      addHigh(obj.technicalName);
    }

    return _FeatureSignalProfile(
      highWeightTokens: high,
      normalWeightTokens: normal,
      exactPhraseNorms: phrases,
      externalSystemNames: extNames,
      tokenToRefs: tokenToRefs,
    );
  }

  _MatchResult matchAgainst({
    required Set<String> primaryTokens,
    required Set<String> secondaryTokens,
    required List<String> exactNames,
  }) {
    final allFeatureTokens = <String>{...highWeightTokens, ...normalWeightTokens};
    if (allFeatureTokens.isEmpty) {
      return const _MatchResult(score: 0, matchedTerms: [], linkedRefs: []);
    }

    var exactBonus = false;
    for (final rawName in exactNames) {
      final compact = ImpactAnalysisEngine._normCompact(rawName);
      if (compact.length >= 4 && exactPhraseNorms.contains(compact)) {
        exactBonus = true;
        break;
      }
    }

    final matchedPrimaryHigh = <String>[];
    final matchedPrimaryNormal = <String>[];
    final matchedSecondary = <String>[];

    for (final tok in primaryTokens) {
      if (highWeightTokens.contains(tok)) {
        matchedPrimaryHigh.add(tok);
      } else if (normalWeightTokens.contains(tok)) {
        matchedPrimaryNormal.add(tok);
      }
    }
    for (final tok in secondaryTokens) {
      if (primaryTokens.contains(tok)) continue;
      if (allFeatureTokens.contains(tok)) {
        matchedSecondary.add(tok);
      }
    }

    if (!exactBonus &&
        matchedPrimaryHigh.isEmpty &&
        matchedPrimaryNormal.isEmpty &&
        matchedSecondary.length < 2) {
      return const _MatchResult(score: 0, matchedTerms: [], linkedRefs: []);
    }

    final primaryDenom = primaryTokens.isEmpty ? 1 : primaryTokens.length;
    final primaryCoverage =
        (matchedPrimaryHigh.length * 1.0 + matchedPrimaryNormal.length * 0.65) /
        primaryDenom;
    final secondaryPoints = (matchedSecondary.length * 7).clamp(0, 28);

    var rawScore = (primaryCoverage * 70).round() + secondaryPoints;
    if (exactBonus) {
      rawScore = rawScore < 82 ? 82 : (rawScore + 12);
    } else if (matchedPrimaryHigh.isNotEmpty && rawScore < 36) {
      rawScore = 36 + (matchedPrimaryHigh.length * 8);
    }
    final clamped = rawScore.clamp(0, 98);

    final matchedTerms = <String>{
      ...matchedPrimaryHigh,
      ...matchedPrimaryNormal,
      ...matchedSecondary.take(5),
    }.take(8).toList();

    final refs = <String>{};
    for (final tok in matchedTerms) {
      final r = tokenToRefs[tok];
      if (r != null) refs.addAll(r);
    }

    return _MatchResult(
      score: clamped,
      matchedTerms: matchedTerms,
      linkedRefs: refs.take(6).toList(),
    );
  }
}
