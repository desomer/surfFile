/// Moteur de recherche de similarité hybride multi-critères pour les objets
/// métiers Spec et contrats Design ([BusinessObjectSimilarityAnalyzer],
/// [SimilarObjectSourceKind], [SimilarObjectMatch], [RelatedSubObjectMatch]).
///
/// Combine une analyse déterministe (normalisation d'identité/suffixes
/// techniques, alias extraits de la description, recouvrement structurel
/// des attributs/sous-tokens/relations) et un bonus sémantique optionnel via
/// [WorkspaceSearchIndexService] (SQLite FTS5 + vecteurs RRF).
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/domain_catalog.dart';
import '../models/hybrid_search_models.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import 'feature_object_sync_engine.dart';
import 'search/workspace_search_index_service.dart';

/// Origine d'un objet métier candidat proposé par la recherche de similarité.
enum SimilarObjectSourceKind {
  /// Contrat/modèle d'un domaine applicatif de l'espace Design.
  designDomain('Design'),

  /// Objet métier d'une autre Feature du projet Spec actif.
  siblingFeature('Autre Feature'),

  /// Objet métier d'un autre projet Spec du workspace.
  otherProject('Autre projet');

  /// Construit une nature de source.
  const SimilarObjectSourceKind(this.label);

  /// Libellé court affiché dans les badges et filtres.
  final String label;
}

/// Action suggérée pour un sous-objet référencé (`ref` / `relations`) du
/// candidat lors d'un remplacement ciblé.
enum SubObjectResolutionAction {
  /// Ne pas importer ce sous-objet (l'attribut `ref` est conservé ou converti en ID scalaire).
  ignore('Ignorer'),

  /// Recâbler la référence vers l'objet similaire déjà présent dans la Feature.
  rewireExisting('Recâbler sur l’existant'),

  /// Remplacer l'objet similaire existant en cascade (conserve son ID Spec).
  cascadeReplaceExisting('Remplacer en cascade'),

  /// Importer ce sous-objet comme nouvel objet dans la Feature.
  importNew('Importer comme nouvel objet');

  /// Construit une action sur sous-objet.
  const SubObjectResolutionAction(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Sous-objet référencé (`ref` ou `relation`) par un [SimilarObjectMatch] dans
/// sa source, accompagné de l'éventuel objet similaire déjà présent dans la
/// Feature cible (anti-doublon `DeliverySite ↔ DeliverySiteEntity`).
@immutable
class RelatedSubObjectMatch {
  /// Construit une suggestion de résolution pour un sous-objet référencé.
  const RelatedSubObjectMatch({
    required this.sourceCandidateKey,
    required this.sourceObject,
    this.existingSimilarTargetObject,
    this.existingMatchScore = 0.0,
    required this.defaultAction,
  });

  /// Clé identifiant le sous-objet dans sa source (`sourceEntryId` Design ou `obj.id`).
  final String sourceCandidateKey;

  /// Sous-objet projeté au format Spec depuis la source.
  final BusinessObjectSpec sourceObject;

  /// Objet déjà présent dans la Feature cible correspondant par identité ou similarité, le cas échéant.
  final BusinessObjectSpec? existingSimilarTargetObject;

  /// Score de similarité (`0..100`) avec [existingSimilarTargetObject].
  final double existingMatchScore;

  /// Action recommandée par défaut.
  final SubObjectResolutionAction defaultAction;

  /// Indique si un objet similaire existe déjà dans la Feature cible.
  bool get hasExistingMatch => existingSimilarTargetObject != null;
}

/// Résultat classé d'un objet métier similaire détecté dans les domaines Design,
/// les Features sœurs ou les autres projets du workspace.
@immutable
class SimilarObjectMatch {
  /// Construit une fiche de correspondance immuable.
  SimilarObjectMatch({
    required this.matchKey,
    required this.sourceKind,
    required this.sourceLabel,
    required this.candidateObject,
    required this.similarityScore,
    required this.identityScore,
    required this.structureScore,
    this.semanticScore = 0.0,
    List<String> matchReasons = const <String>[],
    this.sharedAttributesCount = 0,
    this.sourceAttributeCount = 0,
    this.targetAttributeCount = 0,
    this.sourceDomainId = '',
    this.sourceDomainName = '',
    this.sourceEntryId = '',
    this.contractType = '',
    this.sourceProjectId = '',
    this.sourceProjectName = '',
    this.sourceFeatureId = '',
    this.sourceFeatureCode = '',
    this.sourceFeatureName = '',
    this.designBusinessRulesCount = 0,
    this.designMissingSpecOrigin = false,
    List<RelatedSubObjectMatch> relatedSubObjects =
        const <RelatedSubObjectMatch>[],
  }) : matchReasons = List<String>.unmodifiable(matchReasons),
       relatedSubObjects = List<RelatedSubObjectMatch>.unmodifiable(
         relatedSubObjects,
       );

  /// Clé unique stable identifiant ce résultat (`dom:...`, `feat:...`, `proj:...`).
  final String matchKey;

  /// Nature de la source (`designDomain`, `siblingFeature`, `otherProject`).
  final SimilarObjectSourceKind sourceKind;

  /// Libellé lisible de l'emplacement source.
  final String sourceLabel;

  /// Objet métier candidat (déjà projeté au format Spec s'il provient du Design).
  final BusinessObjectSpec candidateObject;

  /// Score global de similarité (`0..100`).
  final double similarityScore;

  /// Sous-score d'identité / alias / normalisation de noms (`0..100`).
  final double identityScore;

  /// Sous-score structurel (attributs, sous-tokens, types, relations) (`0..100`).
  final double structureScore;

  /// Sous-score sémantique hybride issu de SQLite/embeddings (`0..100`).
  final double semanticScore;

  /// Explications courtes lisibles par l'utilisateur (ex. `Alias exact : EnhancementOrder`).
  final List<String> matchReasons;

  /// Nombre d'attributs (ou sous-tokens) communs entre la cible et le candidat.
  final int sharedAttributesCount;

  /// Nombre total d'attributs du candidat.
  final int sourceAttributeCount;

  /// Nombre total d'attributs de l'objet cible actuel.
  final int targetAttributeCount;

  /// Identifiant du domaine Design source (si [sourceKind] == `designDomain`).
  final String sourceDomainId;

  /// Nom du domaine Design source.
  final String sourceDomainName;

  /// Identifiant d'entrée DSL Design (si [sourceKind] == `designDomain`).
  final String sourceEntryId;

  /// Type de contrat DSL (`model`, `part`, `component`, `createxdto`…).
  final String contractType;

  /// Identifiant du projet Spec source (si `siblingFeature` ou `otherProject`).
  final String sourceProjectId;

  /// Nom du projet Spec source.
  final String sourceProjectName;

  /// Identifiant de la Feature source (si `siblingFeature` ou `otherProject`).
  final String sourceFeatureId;

  /// Code métier de la Feature source (`FEAT-02`…).
  final String sourceFeatureCode;

  /// Nom fonctionnel de la Feature source.
  final String sourceFeatureName;

  /// Nombre de règles de gestion (`RG`) portées par le contrat Design source.
  final int designBusinessRulesCount;

  /// Indique que le contrat Design source n'a pas encore de `SpecOriginBaseline`.
  final bool designMissingSpecOrigin;

  /// Sous-objets référencés (`ref` / `relations`) dans la même source avec détection anti-doublon.
  final List<RelatedSubObjectMatch> relatedSubObjects;

  /// Delta de richesse en nombre total d'attributs (`candidat - cible`).
  int get attributeRichnessDelta => sourceAttributeCount - targetAttributeCount;

  /// Identifiant de la source dans [FeatureObjectSyncEngine] (`sourceEntryId` ou `candidateObject.id`).
  String get sourceCandidateKey =>
      sourceEntryId.isNotEmpty ? sourceEntryId : candidateObject.id;

  /// Retourne une copie enrichie d'un score sémantique et d'un nouveau score global.
  SimilarObjectMatch withSemanticBoost({
    required double semanticScore,
    required double combinedScore,
    List<String>? extraReasons,
  }) => SimilarObjectMatch(
    matchKey: matchKey,
    sourceKind: sourceKind,
    sourceLabel: sourceLabel,
    candidateObject: candidateObject,
    similarityScore: combinedScore,
    identityScore: identityScore,
    structureScore: structureScore,
    semanticScore: semanticScore,
    matchReasons: <String>[
      ...matchReasons,
      if (extraReasons != null)
        for (final r in extraReasons)
          if (!matchReasons.contains(r)) r,
    ],
    sharedAttributesCount: sharedAttributesCount,
    sourceAttributeCount: sourceAttributeCount,
    targetAttributeCount: targetAttributeCount,
    sourceDomainId: sourceDomainId,
    sourceDomainName: sourceDomainName,
    sourceEntryId: sourceEntryId,
    contractType: contractType,
    sourceProjectId: sourceProjectId,
    sourceProjectName: sourceProjectName,
    sourceFeatureId: sourceFeatureId,
    sourceFeatureCode: sourceFeatureCode,
    sourceFeatureName: sourceFeatureName,
    designBusinessRulesCount: designBusinessRulesCount,
    designMissingSpecOrigin: designMissingSpecOrigin,
    relatedSubObjects: relatedSubObjects,
  );
}

/// Service pur d'analyse de similarité d'objets métiers (Domaines Design,
/// Features sœurs et autres Projets du workspace).
abstract final class BusinessObjectSimilarityAnalyzer {
  static const List<String> _technicalSuffixes = <String>[
    'responsedto',
    'requestdto',
    'listitemdto',
    'payloaddto',
    'envelopedto',
    'querydto',
    'commanddto',
    'inputdto',
    'outputdto',
    'schemaentity',
    'entitydata',
    'document',
    'aggregate',
    'entity',
    'schema',
    'model',
    'record',
    'payload',
    'params',
    'param',
    'query',
    'data',
    'dto',
    'vo',
    'bo',
  ];

  static const List<String> _technicalPrefixes = <String>[
    'create',
    'update',
    'updated',
    'patch',
    'delete',
    'find',
    'search',
    'base',
    'abstract',
  ];

  static const Set<String> _stopTokens = <String>{
    'de',
    'du',
    'des',
    'la',
    'le',
    'les',
    'un',
    'une',
    'd',
    'l',
    'et',
    'ou',
    'a',
    'au',
    'aux',
    'en',
    'par',
    'pour',
    'sur',
    'avec',
    'dans',
    'of',
    'the',
    'and',
    'or',
    'for',
    'by',
    'to',
    'from',
    'in',
    'on',
  };

  /// Découpe un identifiant (`CamelCase`, `snake_case`, `kebab-case` ou phrase)
  /// en tokens minuscules sans accents.
  static List<String> tokenizeIdentifier(String raw) {
    final folded = BusinessAttribute.foldLatinAccents(raw).trim();
    if (folded.isEmpty) return const <String>[];
    final spaced = folded
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAllMapped(
          RegExp(r'([A-Z]+)([A-Z][a-z])'),
          (m) => '${m.group(1)} ${m.group(2)}',
        )
        .replaceAll(RegExp(r'[^A-Za-z0-9]+'), ' ')
        .toLowerCase();
    return <String>[
      for (final token in spaced.split(RegExp(r'\s+')))
        if (token.isNotEmpty && !_stopTokens.contains(token)) token,
    ];
  }

  /// Normalise un nom technique en supprimant les suffixes techniques courants
  /// (`Entity`, `Data`, `Dto`, `Model`, `Schema`, etc.) pour rapprocher par ex.
  /// `EnhancementOrderEntity` et `EnhancementOrderData` avec `EnhancementOrder`.
  static String normalizeTechnicalRoot(String raw) {
    final folded = BusinessAttribute.foldLatinAccents(raw)
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '');
    if (folded.isEmpty) return '';
    var current = folded;
    var stripped = true;
    while (stripped) {
      stripped = false;
      for (final suffix in _technicalSuffixes) {
        if (current.length > suffix.length + 2 && current.endsWith(suffix)) {
          current = current.substring(0, current.length - suffix.length);
          stripped = true;
          break;
        }
      }
    }
    return current;
  }

  /// Variante plus souple retirant aussi les préfixes de commande (`Create…`, `Updated…`).
  static String normalizeSemanticRoot(String raw) {
    var root = normalizeTechnicalRoot(raw);
    for (final prefix in _technicalPrefixes) {
      if (root.length > prefix.length + 3 && root.startsWith(prefix)) {
        root = root.substring(prefix.length);
        break;
      }
    }
    return root;
  }

  /// Extrait tous les noms et alias connus d'un [BusinessObjectSpec] :
  /// `technicalName`, `name`, parenthèses dans `name` (`Commande (Sale)`),
  /// et lignes `Alias code : A, B, C` dans `description`.
  static Set<String> extractAliases(BusinessObjectSpec obj) {
    final aliases = <String>{};
    void addIfValid(String raw) {
      final trimmed = raw.trim();
      if (trimmed.length >= 2) aliases.add(trimmed);
    }

    addIfValid(obj.technicalName);
    addIfValid(obj.name);

    // Extraire les fragments entre parenthèses dans `name` (ex. `Commande enrichie (EnhancementOrderEntity)`).
    for (final match in RegExp(r'\(([^()]{2,80})\)').allMatches(obj.name)) {
      final inside = match.group(1)?.trim() ?? '';
      for (final part in inside.split(RegExp(r'[,;/|]'))) {
        addIfValid(part);
      }
    }

    // Extraire les alias déclarés dans `description` (ex. `Alias code : EnhancementOrderEntity, EnhancementOrderData`).
    for (final line in obj.description.split('\n')) {
      final aliasMatch = RegExp(
        r'alias(?:\s+code|\s+technique)?s?\s*[:：]\s*(.+)$',
        caseSensitive: false,
      ).firstMatch(line.trim());
      if (aliasMatch != null) {
        final rawList = aliasMatch.group(1) ?? '';
        for (final item in rawList.split(RegExp(r'[,;/|]'))) {
          final cleaned = item.replaceAll(RegExp(r'[`"\x27.]'), '').trim();
          addIfValid(cleaned);
        }
      }
    }
    return aliases;
  }

  /// Recherche synchrone et déterministe des objets métiers similaires à
  /// [targetObject] dans les sources fournies (Domaines Design, Features sœurs
  /// et autres projets déjà chargés en mémoire).
  static List<SimilarObjectMatch> findSimilarDeterministic({
    required BusinessObjectSpec targetObject,
    required SpecForgeProject activeProject,
    DomainCatalog? domainCatalog,
    List<SpecForgeProject> otherWorkspaceProjects = const <SpecForgeProject>[],
    BusinessObjectModelPreferences? modelPreferences,
    Set<SimilarObjectSourceKind> enabledSources = const {
      SimilarObjectSourceKind.designDomain,
      SimilarObjectSourceKind.siblingFeature,
      SimilarObjectSourceKind.otherProject,
    },
    bool includeDtosAndMessages = false,
    double minScore = 0.0,
    int? limit,
  }) {
    final targetFeature = activeProject.activeFeature;
    final targetSignature = _ObjectSignature.fromObject(
      targetObject,
      contextObjects: targetFeature.businessObjects,
    );
    final matches = <SimilarObjectMatch>[];

    // 1. Domaines applicatifs Design
    if (enabledSources.contains(SimilarObjectSourceKind.designDomain) &&
        domainCatalog != null) {
      for (final domain in domainCatalog.domains) {
        final candidates = FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
          domain: domain,
          catalog: domainCatalog,
          project: activeProject,
          modelPreferences:
              modelPreferences ?? activeProject.businessObjectModelPreferences,
          includeDtosAndMessages: includeDtosAndMessages,
        );
        if (candidates.isEmpty) continue;

        final allDomainCandidates = includeDtosAndMessages
            ? candidates
            : FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
                domain: domain,
                catalog: domainCatalog,
                project: activeProject,
                modelPreferences:
                    modelPreferences ??
                    activeProject.businessObjectModelPreferences,
                includeDtosAndMessages: true,
              );
        final domainPoolBySpecId = <String, FeatureObjectSyncCandidate>{
          for (final c in allDomainCandidates) c.rawObject.id: c,
        };
        final domainPoolByTechLower = <String, FeatureObjectSyncCandidate>{
          for (final c in allDomainCandidates)
            c.rawObject.technicalName.toLowerCase(): c,
        };
        final domainContextObjects = <BusinessObjectSpec>[
          for (final c in allDomainCandidates) c.rawObject,
        ];

        for (final candidate in candidates) {
          final scored = _scorePair(
            target: targetSignature,
            candidate: _ObjectSignature.fromObject(
              candidate.rawObject,
              contextObjects: domainContextObjects,
            ),
          );
          if (scored.totalScore < minScore) continue;

          final contracts = domain.contracts;
          final node = contracts?.entryById(candidate.sourceEntryId);
          final rulesCount = node == null
              ? 0
              : contracts!.businessRulesFor(node).length;
          final missingSpecOrigin =
              node != null && contracts!.details[node.id]?.specOrigin == null;

          final relatedSubs = _resolveRelatedSubObjects(
            sourceObject: candidate.rawObject,
            sourcePoolById: {
              for (final e in domainPoolBySpecId.entries)
                e.key: (
                  candidateKey: e.value.sourceEntryId,
                  object: e.value.rawObject,
                ),
            },
            sourcePoolByTechLower: {
              for (final e in domainPoolByTechLower.entries)
                e.key: (
                  candidateKey: e.value.sourceEntryId,
                  object: e.value.rawObject,
                ),
            },
            targetFeature: targetFeature,
            excludeTargetObjectId: targetObject.id,
            preferCascadeOnDesign: true,
          );

          matches.add(
            SimilarObjectMatch(
              matchKey: 'dom:${domain.id}:contract:${candidate.sourceEntryId}',
              sourceKind: SimilarObjectSourceKind.designDomain,
              sourceLabel: 'Design · ${domain.name}',
              candidateObject: candidate.rawObject,
              similarityScore: scored.totalScore,
              identityScore: scored.identityScore,
              structureScore: scored.structureScore,
              matchReasons: scored.reasons,
              sharedAttributesCount: scored.sharedAttributesCount,
              sourceAttributeCount: candidate.rawObject.totalAttributeCount,
              targetAttributeCount: targetObject.totalAttributeCount,
              sourceDomainId: domain.id,
              sourceDomainName: domain.name,
              sourceEntryId: candidate.sourceEntryId,
              contractType: candidate.contractType,
              designBusinessRulesCount: rulesCount,
              designMissingSpecOrigin: missingSpecOrigin,
              relatedSubObjects: relatedSubs,
            ),
          );
        }
      }
    }

    // 2. Autres Features du projet actif
    if (enabledSources.contains(SimilarObjectSourceKind.siblingFeature)) {
      for (final feature in activeProject.allFeatures) {
        if (feature.id == targetFeature.id) continue;
        if (feature.effectiveStatus == SpecPortfolioStatus.archived) continue;
        final poolById = <String, ({String candidateKey, BusinessObjectSpec object})>{
          for (final o in feature.businessObjects)
            o.id: (candidateKey: o.id, object: o),
        };
        final poolByTech =
            <String, ({String candidateKey, BusinessObjectSpec object})>{
              for (final o in feature.businessObjects)
                o.technicalName.toLowerCase(): (candidateKey: o.id, object: o),
            };
        for (final obj in feature.businessObjects) {
          final scored = _scorePair(
            target: targetSignature,
            candidate: _ObjectSignature.fromObject(
              obj,
              contextObjects: feature.businessObjects,
            ),
          );
          if (scored.totalScore < minScore) continue;

          final relatedSubs = _resolveRelatedSubObjects(
            sourceObject: obj,
            sourcePoolById: poolById,
            sourcePoolByTechLower: poolByTech,
            targetFeature: targetFeature,
            excludeTargetObjectId: targetObject.id,
          );

          matches.add(
            SimilarObjectMatch(
              matchKey:
                  'proj:${activeProject.id}:feat:${feature.id}:obj:${obj.id}',
              sourceKind: SimilarObjectSourceKind.siblingFeature,
              sourceLabel: feature.displayLabel,
              candidateObject: obj,
              similarityScore: scored.totalScore,
              identityScore: scored.identityScore,
              structureScore: scored.structureScore,
              matchReasons: scored.reasons,
              sharedAttributesCount: scored.sharedAttributesCount,
              sourceAttributeCount: obj.totalAttributeCount,
              targetAttributeCount: targetObject.totalAttributeCount,
              sourceProjectId: activeProject.id,
              sourceProjectName: activeProject.name,
              sourceFeatureId: feature.id,
              sourceFeatureCode: feature.code,
              sourceFeatureName: feature.name,
              relatedSubObjects: relatedSubs,
            ),
          );
        }
      }
    }

    // 3. Autres Projets du workspace
    if (enabledSources.contains(SimilarObjectSourceKind.otherProject)) {
      for (final otherProject in otherWorkspaceProjects) {
        if (otherProject.id == activeProject.id) continue;
        for (final feature in otherProject.allFeatures) {
          if (feature.effectiveStatus == SpecPortfolioStatus.archived) continue;
          final poolById =
              <String, ({String candidateKey, BusinessObjectSpec object})>{
                for (final o in feature.businessObjects)
                  o.id: (candidateKey: o.id, object: o),
              };
          final poolByTech =
              <String, ({String candidateKey, BusinessObjectSpec object})>{
                for (final o in feature.businessObjects)
                  o.technicalName.toLowerCase(): (
                    candidateKey: o.id,
                    object: o,
                  ),
              };
          for (final obj in feature.businessObjects) {
            final scored = _scorePair(
              target: targetSignature,
              candidate: _ObjectSignature.fromObject(
                obj,
                contextObjects: feature.businessObjects,
              ),
            );
            if (scored.totalScore < minScore) continue;

            final relatedSubs = _resolveRelatedSubObjects(
              sourceObject: obj,
              sourcePoolById: poolById,
              sourcePoolByTechLower: poolByTech,
              targetFeature: targetFeature,
              excludeTargetObjectId: targetObject.id,
            );

            matches.add(
              SimilarObjectMatch(
                matchKey:
                    'proj:${otherProject.id}:feat:${feature.id}:obj:${obj.id}',
                sourceKind: SimilarObjectSourceKind.otherProject,
                sourceLabel: '${otherProject.name} › ${feature.displayLabel}',
                candidateObject: obj,
                similarityScore: scored.totalScore,
                identityScore: scored.identityScore,
                structureScore: scored.structureScore,
                matchReasons: scored.reasons,
                sharedAttributesCount: scored.sharedAttributesCount,
                sourceAttributeCount: obj.totalAttributeCount,
                targetAttributeCount: targetObject.totalAttributeCount,
                sourceProjectId: otherProject.id,
                sourceProjectName: otherProject.name,
                sourceFeatureId: feature.id,
                sourceFeatureCode: feature.code,
                sourceFeatureName: feature.name,
                relatedSubObjects: relatedSubs,
              ),
            );
          }
        }
      }
    }

    _sortMatches(matches, targetObject: targetObject);
    if (limit != null && limit > 0 && matches.length > limit) {
      return List<SimilarObjectMatch>.unmodifiable(matches.take(limit));
    }
    return List<SimilarObjectMatch>.unmodifiable(matches);
  }

  /// Exécute la recherche hybride complète : scoring déterministe + bonus
  /// sémantique via [searchIndex] (SQLite FTS5 / embeddings) lorsque disponible.
  static Future<List<SimilarObjectMatch>> findSimilarHybrid({
    required BusinessObjectSpec targetObject,
    required SpecForgeProject activeProject,
    DomainCatalog? domainCatalog,
    List<SpecForgeProject> otherWorkspaceProjects = const <SpecForgeProject>[],
    WorkspaceSearchIndexService? searchIndex,
    BusinessObjectModelPreferences? modelPreferences,
    Set<SimilarObjectSourceKind> enabledSources = const {
      SimilarObjectSourceKind.designDomain,
      SimilarObjectSourceKind.siblingFeature,
      SimilarObjectSourceKind.otherProject,
    },
    bool includeDtosAndMessages = false,
    double minScore = 0.0,
    int? limit,
  }) async {
    final baseMatches = findSimilarDeterministic(
      targetObject: targetObject,
      activeProject: activeProject,
      domainCatalog: domainCatalog,
      otherWorkspaceProjects: otherWorkspaceProjects,
      modelPreferences: modelPreferences,
      enabledSources: enabledSources,
      includeDtosAndMessages: includeDtosAndMessages,
      minScore: 0.0,
    );
    if (baseMatches.isEmpty) return const <SimilarObjectMatch>[];

    Map<String, double> semanticByDocId = const <String, double>{};
    if (searchIndex != null && searchIndex.isReady) {
      final queryParts = <String>[
        targetObject.name,
        targetObject.technicalName,
        ...extractAliases(targetObject).take(4),
        for (final attr in targetObject.attributes.take(12)) attr.name,
      ];
      final queryText = queryParts
          .where((p) => p.trim().isNotEmpty)
          .join(' ')
          .trim();
      if (queryText.isNotEmpty) {
        try {
          final targetDocId =
              'proj:${activeProject.id}:feat:${activeProject.activeFeatureId}:obj:${targetObject.id}';
          final response = await searchIndex.search(
            HybridSearchQuery(
              query: queryText,
              entityKinds: const <HybridEntityKind>{
                HybridEntityKind.designContract,
                HybridEntityKind.businessObject,
              },
              excludeDocIds: <String>{targetDocId},
              mode: HybridSearchMode.hybrid,
              limit: 40,
            ),
          );
          if (response.hits.isNotEmpty) {
            final maxScore = response.hits
                .map((h) => h.score)
                .fold<double>(0.0, math.max);
            final normalized = <String, double>{};
            for (final hit in response.hits) {
              final norm = hit.semanticScore > 0
                  ? (hit.semanticScore * 100.0).clamp(0.0, 100.0)
                  : (maxScore > 0
                        ? ((hit.score / maxScore) * 100.0).clamp(0.0, 100.0)
                        : 0.0);
              if (norm > 0) {
                normalized[hit.docId] = norm;
              }
            }
            semanticByDocId = normalized;
          }
        } on Object {
          // Dégradation silencieuse vers le score déterministe pur.
        }
      }
    }

    final enriched = <SimilarObjectMatch>[];
    for (final match in baseMatches) {
      final semScore = semanticByDocId[match.matchKey] ?? 0.0;
      if (semScore > 0) {
        // Pondération hybride : 35% identité + 45% structure + 20% sémantique,
        // sans jamais pénaliser un match déterministe déjà très fort.
        final weighted =
            (match.identityScore * 0.35) +
            (match.structureScore * 0.45) +
            (semScore * 0.20);
        final nextScore = math.max(match.similarityScore, weighted).clamp(
          0.0,
          100.0,
        );
        final updated = match.withSemanticBoost(
          semanticScore: semScore,
          combinedScore: nextScore,
          extraReasons: semScore >= 35
              ? const <String>['Proximité sémantique']
              : null,
        );
        if (updated.similarityScore >= minScore) {
          enriched.add(updated);
        }
      } else if (match.similarityScore >= minScore) {
        enriched.add(match);
      }
    }

    _sortMatches(enriched, targetObject: targetObject);
    if (limit != null && limit > 0 && enriched.length > limit) {
      return List<SimilarObjectMatch>.unmodifiable(enriched.take(limit));
    }
    return List<SimilarObjectMatch>.unmodifiable(enriched);
  }

  /// Trouve l'objet existant le plus similaire à [candidateObject] au sein de
  /// [existingObjects] (utile pour le recâblage anti-doublon des sous-objets `ref`).
  static ({BusinessObjectSpec object, double score})? findBestMatchInPool({
    required BusinessObjectSpec candidateObject,
    required List<BusinessObjectSpec> existingObjects,
    String? excludeObjectId,
    double minScore = 52.0,
  }) {
    if (existingObjects.isEmpty) return null;
    final candSig = _ObjectSignature.fromObject(candidateObject);
    BusinessObjectSpec? bestObj;
    var bestScore = 0.0;
    for (final existing in existingObjects) {
      if (excludeObjectId != null && existing.id == excludeObjectId) continue;
      final scored = _scorePair(
        target: _ObjectSignature.fromObject(
          existing,
          contextObjects: existingObjects,
        ),
        candidate: candSig,
      );
      if (scored.totalScore > bestScore) {
        bestScore = scored.totalScore;
        bestObj = existing;
      }
    }
    if (bestObj == null || bestScore < minScore) return null;
    return (object: bestObj, score: bestScore);
  }

  static List<RelatedSubObjectMatch> _resolveRelatedSubObjects({
    required BusinessObjectSpec sourceObject,
    required Map<String, ({String candidateKey, BusinessObjectSpec object})>
    sourcePoolById,
    required Map<String, ({String candidateKey, BusinessObjectSpec object})>
    sourcePoolByTechLower,
    required SpecFeatureSpec targetFeature,
    required String excludeTargetObjectId,
    bool preferCascadeOnDesign = false,
  }) {
    final referencedKeys = <String>{};
    void collectAttrs(List<BusinessAttribute> attrs) {
      for (final attr in attrs) {
        if (attr.type == BusinessAttributeType.reference &&
            attr.referenceObjectId.trim().isNotEmpty) {
          referencedKeys.add(attr.referenceObjectId.trim());
        }
        if (attr.children.isNotEmpty) collectAttrs(attr.children);
      }
    }

    collectAttrs(sourceObject.attributes);
    for (final rel in sourceObject.relations) {
      if (rel.targetObjectId.trim().isNotEmpty) {
        referencedKeys.add(rel.targetObjectId.trim());
      }
    }
    if (referencedKeys.isEmpty) return const <RelatedSubObjectMatch>[];

    final out = <RelatedSubObjectMatch>[];
    final seenSubKeys = <String>{};
    for (final refKey in referencedKeys) {
      final resolved =
          sourcePoolById[refKey] ?? sourcePoolByTechLower[refKey.toLowerCase()];
      if (resolved == null) continue;
      if (resolved.object.id == sourceObject.id ||
          resolved.object.technicalName.toLowerCase() ==
              sourceObject.technicalName.toLowerCase()) {
        continue;
      }
      if (!seenSubKeys.add(resolved.candidateKey)) continue;

      final existingMatch = findBestMatchInPool(
        candidateObject: resolved.object,
        existingObjects: targetFeature.businessObjects,
        excludeObjectId: excludeTargetObjectId,
      );
      final isAlreadyIdentical =
          existingMatch != null &&
          existingMatch.object.technicalName.toLowerCase() ==
              resolved.object.technicalName.toLowerCase() &&
          listEquals(existingMatch.object.attributes, resolved.object.attributes);
      final defaultAction = existingMatch != null
          ? (isAlreadyIdentical
                ? SubObjectResolutionAction.rewireExisting
                : (preferCascadeOnDesign ||
                          resolved.object.totalAttributeCount >=
                              existingMatch.object.totalAttributeCount
                      ? SubObjectResolutionAction.cascadeReplaceExisting
                      : SubObjectResolutionAction.rewireExisting))
          : SubObjectResolutionAction.importNew;

      out.add(
        RelatedSubObjectMatch(
          sourceCandidateKey: resolved.candidateKey,
          sourceObject: resolved.object,
          existingSimilarTargetObject: existingMatch?.object,
          existingMatchScore: existingMatch?.score ?? 0.0,
          defaultAction: defaultAction,
        ),
      );
    }
    return out;
  }

  static void _sortMatches(
    List<SimilarObjectMatch> matches, {
    required BusinessObjectSpec targetObject,
  }) {
    bool isStrictDuplicate(SimilarObjectMatch m) =>
        m.sourceKind != SimilarObjectSourceKind.designDomain &&
        m.candidateObject.technicalName.toLowerCase() ==
            targetObject.technicalName.toLowerCase() &&
        listEquals(m.candidateObject.attributes, targetObject.attributes);

    matches.sort((a, b) {
      // Un clone strictement identique d'une autre Feature n'apporte aucun enrichissement :
      // le classer après les candidats pertinents (ex. modèle Design plus riche).
      final aDup = isStrictDuplicate(a);
      final bDup = isStrictDuplicate(b);
      if (aDup != bDup) return aDup ? 1 : -1;

      final byScore = b.similarityScore.compareTo(a.similarityScore);
      if (byScore != 0) return byScore;
      // En cas d'égalité, privilégier le domaine Design puis la richesse en attributs.
      final aDesign = a.sourceKind == SimilarObjectSourceKind.designDomain
          ? 0
          : 1;
      final bDesign = b.sourceKind == SimilarObjectSourceKind.designDomain
          ? 0
          : 1;
      if (aDesign != bDesign) return aDesign.compareTo(bDesign);
      return b.sourceAttributeCount.compareTo(a.sourceAttributeCount);
    });
  }

  static ({
    double totalScore,
    double identityScore,
    double structureScore,
    int sharedAttributesCount,
    List<String> reasons,
  })
  _scorePair({
    required _ObjectSignature target,
    required _ObjectSignature candidate,
  }) {
    final reasons = <String>[];

    // 1. Score d'identité (alias, racines techniques normalisées, tokens nom/libellé)
    var identityScore = 0.0;
    final exactTechMatch =
        target.technicalNameLower.isNotEmpty &&
        target.technicalNameLower == candidate.technicalNameLower;
    final sharedStrictRoots = target.strictRoots.intersection(
      candidate.strictRoots,
    );
    final sharedSemanticRoots = target.semanticRoots.intersection(
      candidate.semanticRoots,
    );

    if (exactTechMatch) {
      identityScore = 100.0;
      reasons.add('Nom technique identique : ${candidate.object.technicalName}');
    } else if (sharedStrictRoots.isNotEmpty) {
      identityScore = 95.0;
      reasons.add(
        'Alias / racine technique : ${candidate.object.technicalName}',
      );
    } else if (sharedSemanticRoots.isNotEmpty) {
      identityScore = 82.0;
      reasons.add('Famille technique proche : ${candidate.object.technicalName}');
    } else {
      final tokenSim = _diceCoefficient(target.nameTokens, candidate.nameTokens);
      final rootContainment = _bestRootContainment(
        target.strictRoots,
        candidate.strictRoots,
      );
      identityScore = math.max(tokenSim * 100.0, rootContainment * 85.0);
      if (identityScore >= 50.0) {
        reasons.add('Nom proche (${identityScore.round()}%)');
      }
    }

    // 2. Score structurel (attributs exacts, sous-tokens d'attributs concaténés,
    // compatibilité de types, cibles de relations normalisées).
    var structureScore = 0.0;
    var sharedAttrs = 0;

    if (target.attrExactNames.isNotEmpty &&
        candidate.attrExactNames.isNotEmpty) {
      final exactMatched = target.attrExactNames.intersection(
        candidate.attrExactNames,
      );
      var typeMatches = 0;
      for (final name in exactMatched) {
        final tType = target.attrTypeByName[name];
        final cType = candidate.attrTypeByName[name];
        if (tType != null && cType != null && _areTypesCompatible(tType, cType)) {
          typeMatches++;
        }
      }

      // Aussi détecter les attributs dont le nom concaténé côté Reverse Spec
      // contient un attribut du candidat (ex. `identifiers_institutionId_orderId` ↔ `identifiers`, `institutionId`, `orderId`).
      final tokenMatched = target.attrSubTokens.intersection(
        candidate.attrSubTokens,
      );
      sharedAttrs = math.max(exactMatched.length, tokenMatched.length);

      final minExactCount = math.min(
        target.attrExactNames.length,
        candidate.attrExactNames.length,
      );
      final exactOverlap = minExactCount == 0
          ? 0.0
          : exactMatched.length / minExactCount;
      final exactJaccard = _jaccardCoefficient(
        target.attrExactNames,
        candidate.attrExactNames,
      );
      final tokenOverlap = _overlapCoefficient(
        target.attrSubTokens,
        candidate.attrSubTokens,
      );
      final typeBonus = exactMatched.isEmpty
          ? 0.0
          : (typeMatches / exactMatched.length) * 10.0;

      final attrScore =
          (exactOverlap * 45.0 +
                  exactJaccard * 25.0 +
                  tokenOverlap * 30.0 +
                  typeBonus)
              .clamp(0.0, 100.0);

      final sharedRels = target.relationRoots.intersection(
        candidate.relationRoots,
      );
      final relOverlap = _overlapCoefficient(
        target.relationRoots,
        candidate.relationRoots,
      );

      if (target.relationRoots.isNotEmpty &&
          candidate.relationRoots.isNotEmpty) {
        structureScore = (attrScore * 0.8 + relOverlap * 100.0 * 0.2).clamp(
          0.0,
          100.0,
        );
      } else {
        structureScore = attrScore;
      }

      if (exactMatched.isNotEmpty) {
        reasons.add(
          '${exactMatched.length}/${target.attrExactNames.length} attribut(s) commun(s)',
        );
      } else if (tokenMatched.length >= 2) {
        reasons.add('${tokenMatched.length} champs/sous-champs communs');
      }
      if (sharedRels.isNotEmpty) {
        reasons.add('${sharedRels.length} relation(s) commune(s)');
      }
    } else if (target.relationRoots.isNotEmpty &&
        candidate.relationRoots.isNotEmpty) {
      final sharedRels = target.relationRoots.intersection(
        candidate.relationRoots,
      );
      structureScore =
          (_overlapCoefficient(target.relationRoots, candidate.relationRoots) *
                  100.0)
              .clamp(0.0, 100.0);
      if (sharedRels.isNotEmpty) {
        reasons.add('${sharedRels.length} relation(s) commune(s)');
      }
    }

    // Pondération déterministe (renormalisée sur 100% : 44% identité + 56% structure).
    // Si l'un des deux objets n'a aucun attribut, on ne pénalise pas la structure.
    final double totalScore;
    if (target.attrExactNames.isEmpty || candidate.attrExactNames.isEmpty) {
      totalScore = identityScore;
    } else {
      totalScore = (identityScore * 0.44 + structureScore * 0.56).clamp(
        0.0,
        100.0,
      );
    }

    return (
      totalScore: double.parse(totalScore.toStringAsFixed(1)),
      identityScore: double.parse(identityScore.toStringAsFixed(1)),
      structureScore: double.parse(structureScore.toStringAsFixed(1)),
      sharedAttributesCount: sharedAttrs,
      reasons: reasons,
    );
  }

  static bool _areTypesCompatible(
    BusinessAttributeType a,
    BusinessAttributeType b,
  ) {
    if (a == b) return true;
    const numeric = {BusinessAttributeType.integer, BusinessAttributeType.number};
    if (numeric.contains(a) && numeric.contains(b)) return true;
    const dateLike = {BusinessAttributeType.date, BusinessAttributeType.datetime};
    if (dateLike.contains(a) && dateLike.contains(b)) return true;
    const stringLike = {
      BusinessAttributeType.string,
      BusinessAttributeType.email,
      BusinessAttributeType.url,
      BusinessAttributeType.uuid,
      BusinessAttributeType.enumeration,
    };
    if (stringLike.contains(a) && stringLike.contains(b)) return true;
    const complex = {
      BusinessAttributeType.object,
      BusinessAttributeType.reference,
      BusinessAttributeType.json,
    };
    if (complex.contains(a) && complex.contains(b)) return true;
    return false;
  }

  static double _diceCoefficient(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final inter = a.intersection(b).length;
    return (2.0 * inter) / (a.length + b.length);
  }

  static double _jaccardCoefficient(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final union = a.union(b).length;
    if (union == 0) return 0.0;
    return a.intersection(b).length / union;
  }

  static double _overlapCoefficient(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0.0;
    final denom = math.min(a.length, b.length);
    if (denom == 0) return 0.0;
    return a.intersection(b).length / denom;
  }

  static double _bestRootContainment(Set<String> a, Set<String> b) {
    var best = 0.0;
    for (final x in a) {
      if (x.length < 4) continue;
      for (final y in b) {
        if (y.length < 4) continue;
        if (x.contains(y) || y.contains(x)) {
          final ratio = math.min(x.length, y.length) / math.max(x.length, y.length);
          if (ratio > best) best = ratio;
        }
      }
    }
    return best;
  }
}

class _ObjectSignature {
  const _ObjectSignature({
    required this.object,
    required this.technicalNameLower,
    required this.strictRoots,
    required this.semanticRoots,
    required this.nameTokens,
    required this.attrExactNames,
    required this.attrSubTokens,
    required this.attrTypeByName,
    required this.relationRoots,
  });

  factory _ObjectSignature.fromObject(
    BusinessObjectSpec obj, {
    List<BusinessObjectSpec> contextObjects = const <BusinessObjectSpec>[],
  }) {
    final aliases = BusinessObjectSimilarityAnalyzer.extractAliases(obj);
    final strictRoots = <String>{};
    final semanticRoots = <String>{};
    final nameTokens = <String>{};

    for (final alias in aliases) {
      final strict = BusinessObjectSimilarityAnalyzer.normalizeTechnicalRoot(
        alias,
      );
      if (strict.length >= 2) strictRoots.add(strict);
      final sem = BusinessObjectSimilarityAnalyzer.normalizeSemanticRoot(alias);
      if (sem.length >= 2) semanticRoots.add(sem);
      nameTokens.addAll(
        BusinessObjectSimilarityAnalyzer.tokenizeIdentifier(alias),
      );
    }

    final attrExactNames = <String>{};
    final attrSubTokens = <String>{};
    final attrTypeByName = <String, BusinessAttributeType>{};
    final relationRoots = <String>{};

    final contextById = <String, BusinessObjectSpec>{
      for (final o in contextObjects) o.id: o,
    };

    void visitAttrs(List<BusinessAttribute> attrs) {
      for (final attr in attrs) {
        final lower = attr.name.trim().toLowerCase();
        if (lower.isNotEmpty) {
          attrExactNames.add(lower);
          attrTypeByName.putIfAbsent(lower, () => attr.type);
          // Sous-segments séparés par `_` pour rattraper les attributs concaténés
          // du Reverse Spec (ex. `identifiers_institutionId_orderId`).
          for (final seg in attr.name.split('_')) {
            final cleanSeg = seg.trim().toLowerCase();
            if (cleanSeg.length >= 2) attrSubTokens.add(cleanSeg);
          }
          for (final tok in BusinessObjectSimilarityAnalyzer.tokenizeIdentifier(
            attr.name,
          )) {
            if (tok.length >= 2) attrSubTokens.add(tok);
          }
        }
        if (attr.type == BusinessAttributeType.reference &&
            attr.referenceObjectId.trim().isNotEmpty) {
          final targetObj = contextById[attr.referenceObjectId.trim()];
          final refLabel = targetObj?.technicalName ?? attr.referenceObjectId;
          final root = BusinessObjectSimilarityAnalyzer.normalizeTechnicalRoot(
            refLabel,
          );
          if (root.length >= 2) relationRoots.add(root);
        }
        if (attr.children.isNotEmpty) visitAttrs(attr.children);
      }
    }

    visitAttrs(obj.attributes);

    for (final rel in obj.relations) {
      final targetObj = contextById[rel.targetObjectId.trim()];
      final refLabel = targetObj?.technicalName ?? rel.targetObjectId;
      final root = BusinessObjectSimilarityAnalyzer.normalizeTechnicalRoot(
        refLabel,
      );
      if (root.length >= 2) relationRoots.add(root);
      final relNameRoot =
          BusinessObjectSimilarityAnalyzer.normalizeTechnicalRoot(rel.name);
      if (relNameRoot.length >= 2) relationRoots.add(relNameRoot);
    }

    return _ObjectSignature(
      object: obj,
      technicalNameLower: obj.technicalName.trim().toLowerCase(),
      strictRoots: strictRoots,
      semanticRoots: semanticRoots,
      nameTokens: nameTokens,
      attrExactNames: attrExactNames,
      attrSubTokens: attrSubTokens,
      attrTypeByName: attrTypeByName,
      relationRoots: relationRoots,
    );
  }

  final BusinessObjectSpec object;
  final String technicalNameLower;
  final Set<String> strictRoots;
  final Set<String> semanticRoots;
  final Set<String> nameTokens;
  final Set<String> attrExactNames;
  final Set<String> attrSubTokens;
  final Map<String, BusinessAttributeType> attrTypeByName;
  final Set<String> relationRoots;
}
