/// Analyseur de déduplication (demandes Run, règles `RG-xxx`, ADR) et de
/// découverte de synonymes cachés pour la Gouvernance Glossaire
/// ([WorkspaceSimilarityAnalyzer], [WorkspaceDuplicateCandidate],
/// [HiddenSynonymCandidate]).
///
/// S'appuie sur [WorkspaceSearchIndexService] (FTS5 + vecteurs RRF) pour
/// proposer des rapprochements non intrusifs ; ne modifie jamais les règles
/// déterministes existantes sans validation humaine explicite.
library;

import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../models/architecture_decision_record.dart';
import '../../models/business_rule_spec.dart';
import '../../models/company_glossary.dart';
import '../../models/glossary_governance.dart';
import '../../models/hybrid_search_models.dart';
import '../../models/run/run_request.dart';
import 'sqlite_hybrid_search_store.dart';
import 'workspace_search_index_service.dart';

/// Artefact similaire (quasi-doublon potentiel) détecté dans le workspace.
@immutable
class WorkspaceDuplicateCandidate {
  /// Construit un candidat quasi-doublon.
  const WorkspaceDuplicateCandidate({
    required this.entityKind,
    required this.entityId,
    required this.code,
    required this.title,
    required this.snippet,
    required this.similarityScore,
    required this.matchKind,
    this.projectId = '',
    this.projectName = '',
    this.featureName = '',
    this.domainName = '',
  });

  /// Nature de l'artefact similaire.
  final HybridEntityKind entityKind;

  /// Identifiant technique de l'artefact.
  final String entityId;

  /// Code court (`REQ-004`, `RG-012`, `ADR-003`…).
  final String code;

  /// Intitulé de l'artefact.
  final String title;

  /// Extrait de contexte.
  final String snippet;

  /// Score de similarité (`0..100`).
  final double similarityScore;

  /// Mode de détection (`hybrid`, `semantic`, `lexical`).
  final HybridMatchKind matchKind;

  /// Identifiant du projet porteur (vide pour les référentiels globaux).
  final String projectId;

  /// Nom du projet porteur.
  final String projectName;

  /// Nom de la feature porteuse.
  final String featureName;

  /// Nom du domaine associé.
  final String domainName;

  /// Libellé court combinant code et titre.
  String get displayLabel {
    final c = code.trim();
    final t = title.trim();
    if (c.isEmpty) return t;
    if (t.isEmpty) return c;
    return '$c · $t';
  }

  /// Contexte lisible d'emplacement.
  String get locationLabel {
    final parts = <String>[
      if (projectName.trim().isNotEmpty) projectName.trim(),
      if (featureName.trim().isNotEmpty) featureName.trim(),
      if (domainName.trim().isNotEmpty) domainName.trim(),
    ];
    return parts.join(' › ');
  }

  /// Sérialise en JSON pour les outils IA / MCP.
  Map<String, Object?> toJson() => <String, Object?>{
    'entityKind': entityKind.id,
    'entityId': entityId,
    if (code.isNotEmpty) 'code': code,
    'title': title,
    if (projectId.isNotEmpty) 'projectId': projectId,
    if (projectName.isNotEmpty) 'projectName': projectName,
    if (featureName.isNotEmpty) 'featureName': featureName,
    if (domainName.isNotEmpty) 'domainName': domainName,
    'similarityScore': double.parse(similarityScore.toStringAsFixed(1)),
    'matchKind': matchKind.id,
    'snippet': snippet,
  };
}

/// Candidat synonyme caché détecté par proximité sémantique/hybride et non encore
/// couvert par les règles morphologiques de la Gouvernance Glossaire.
@immutable
class HiddenSynonymCandidate {
  /// Construit un candidat synonyme sémantique.
  const HiddenSynonymCandidate({
    required this.canonicalTerm,
    required this.candidateTerm,
    required this.sourceEntityKind,
    required this.sourceLocation,
    required this.similarityScore,
    required this.matchKind,
    required this.rationale,
  });

  /// Terme canonique de référence (issu du glossaire d'entreprise ou d'une règle existante).
  final String canonicalTerm;

  /// Terme ou identifiant proche non encore déclaré comme synonyme.
  final String candidateTerm;

  /// Catégorie de l'artefact où [candidateTerm] a été repéré.
  final HybridEntityKind sourceEntityKind;

  /// Emplacement lisible (projet, feature ou domaine).
  final String sourceLocation;

  /// Score de proximité (`0..100`).
  final double similarityScore;

  /// Origine de la détection (`semantic`, `hybrid`, `lexical`).
  final HybridMatchKind matchKind;

  /// Explication courte de la proximité détectée.
  final String rationale;
}

/// Service d'analyse de quasi-doublons et de synonymes cachés appuyé sur
/// [WorkspaceSearchIndexService].
abstract final class WorkspaceSimilarityAnalyzer {
  /// Détecte les demandes Run (`RunRequest`) les plus proches de [request].
  static Future<List<WorkspaceDuplicateCandidate>> findSimilarRunRequests({
    required WorkspaceSearchIndexService index,
    required RunRequest request,
    int limit = 5,
    double minScore = 40.0,
  }) async {
    final docId = 'run:req:${request.id}';
    final queryText = '${request.title} ${request.description}'.trim();
    if (queryText.isEmpty) return const <WorkspaceDuplicateCandidate>[];

    var response = await index.findSimilarToDoc(
      docId: docId,
      entityKinds: const <HybridEntityKind>{HybridEntityKind.runRequest},
      limit: limit,
      minScore: minScore,
    );
    if (response.hits.isEmpty) {
      response = await index.findSimilarToText(
        text: queryText,
        entityKinds: const <HybridEntityKind>{HybridEntityKind.runRequest},
        excludeDocIds: <String>{docId},
        limit: limit,
        minScore: minScore,
      );
    }
    return _toDuplicates(response.hits, excludeEntityId: request.id);
  }

  /// Détecte les règles de gestion (`RG-xxx`) similaires à [rule] dans tout le workspace.
  static Future<List<WorkspaceDuplicateCandidate>> findSimilarBusinessRules({
    required WorkspaceSearchIndexService index,
    required String projectId,
    required String featureId,
    required BusinessRuleSpec rule,
    int limit = 5,
    double minScore = 40.0,
  }) async {
    final docId = 'proj:$projectId:feat:$featureId:rg:${rule.id}';
    final queryText =
        '${rule.title} ${rule.description} ${rule.trigger} ${rule.condition} ${rule.effect}'
            .trim();
    if (queryText.isEmpty) return const <WorkspaceDuplicateCandidate>[];

    var response = await index.findSimilarToDoc(
      docId: docId,
      entityKinds: const <HybridEntityKind>{HybridEntityKind.businessRule},
      limit: limit,
      minScore: minScore,
    );
    if (response.hits.isEmpty) {
      response = await index.findSimilarToText(
        text: queryText,
        entityKinds: const <HybridEntityKind>{HybridEntityKind.businessRule},
        excludeDocIds: <String>{docId},
        limit: limit,
        minScore: minScore,
      );
    }
    return _toDuplicates(response.hits, excludeDocId: docId);
  }

  /// Détecte les ADR similaires à [adr] dans le registre workspace.
  static Future<List<WorkspaceDuplicateCandidate>> findSimilarAdrs({
    required WorkspaceSearchIndexService index,
    required ArchitectureDecisionRecord adr,
    int limit = 5,
    double minScore = 40.0,
  }) async {
    final docId = 'adr:${adr.id}';
    final queryText = '${adr.title} ${adr.context} ${adr.decision}'.trim();
    if (queryText.isEmpty) return const <WorkspaceDuplicateCandidate>[];

    var response = await index.findSimilarToDoc(
      docId: docId,
      entityKinds: const <HybridEntityKind>{HybridEntityKind.adr},
      limit: limit,
      minScore: minScore,
    );
    if (response.hits.isEmpty) {
      response = await index.findSimilarToText(
        text: queryText,
        entityKinds: const <HybridEntityKind>{HybridEntityKind.adr},
        excludeDocIds: <String>{docId},
        limit: limit,
        minScore: minScore,
      );
    }
    return _toDuplicates(response.hits, excludeEntityId: adr.id);
  }

  /// Découvre des candidats synonymes cachés en croisant les termes canoniques
  /// (glossaire d'entreprise + règles de gouvernance existantes) avec les
  /// termes de lexiques projet, objets métiers, contrats Design et Value Objects.
  ///
  /// Utilise en priorité la similarité cosinus vectorielle directe ; en l'absence
  /// de vecteurs, exploite la recherche FTS5 sur les définitions/descriptions.
  static Future<List<HiddenSynonymCandidate>> discoverHiddenSynonymCandidates({
    required WorkspaceSearchIndexService index,
    required CompanyGlossary companyGlossary,
    required GlossaryGovernanceCatalog governanceCatalog,
    int limit = 20,
    double minCosine = 0.62,
  }) async {
    if (!index.isReady) return const <HiddenSynonymCandidate>[];

    // Construit l'ensemble des paires déjà connues (canonique ↔ synonyme/interdit/règle).
    final knownPairs = <String>{};
    void registerKnown(String a, String b) {
      final na = _norm(a);
      final nb = _norm(b);
      if (na.isEmpty || nb.isEmpty) return;
      knownPairs.add('$na|$nb');
      knownPairs.add('$nb|$na');
    }

    for (final term in companyGlossary.terms) {
      for (final s in term.synonyms) {
        registerKnown(term.term, s);
        if (term.technicalNameHint.isNotEmpty) {
          registerKnown(term.technicalNameHint, s);
        }
      }
      for (final f in term.forbiddenTerms) {
        registerKnown(term.term, f);
        if (term.technicalNameHint.isNotEmpty) {
          registerKnown(term.technicalNameHint, f);
        }
      }
    }
    for (final rule in governanceCatalog.rules) {
      for (final syn in rule.toxicSynonyms) {
        registerKnown(rule.canonicalTerm, syn);
      }
      for (final stem in rule.toxicStems) {
        registerKnown(rule.canonicalTerm, stem);
      }
    }

    final candidates = <HiddenSynonymCandidate>[];
    final seenPairKeys = <String>{};
    final modelKey = index.embeddingProvider.modelKey.trim();

    // 1. Voie vectorielle directe (précise même sans mot commun entre les deux noms).
    if (modelKey.isNotEmpty) {
      final anchors = index.store.loadVectorsForKinds(
        entityKinds: const <HybridEntityKind>{HybridEntityKind.glossaryTerm},
        modelKey: modelKey,
      );
      final targets = index.store.loadVectorsForKinds(
        entityKinds: const <HybridEntityKind>{
          HybridEntityKind.lexiconTerm,
          HybridEntityKind.businessObject,
          HybridEntityKind.designContract,
          HybridEntityKind.valueObject,
          HybridEntityKind.glossaryTerm,
        },
        modelKey: modelKey,
      );

      for (final anchor in anchors) {
        final canonicalLabel = anchor.doc.code.trim().isNotEmpty
            ? anchor.doc.code.trim()
            : anchor.doc.title.trim();
        final normCanonical = _norm(canonicalLabel);
        final normTitle = _norm(anchor.doc.title);
        if (normCanonical.isEmpty) continue;

        for (final target in targets) {
          if (target.doc.docId == anchor.doc.docId) continue;
          final targetTerm = target.doc.code.trim().isNotEmpty &&
                  target.doc.entityKind != HybridEntityKind.lexiconTerm
              ? target.doc.code.trim()
              : target.doc.title.trim();
          final normTarget = _norm(targetTerm);
          if (normTarget.isEmpty ||
              normTarget == normCanonical ||
              normTarget == normTitle) {
            continue;
          }
          if (knownPairs.contains('$normCanonical|$normTarget') ||
              knownPairs.contains('$normTitle|$normTarget')) {
            continue;
          }

          final cosine = SqliteHybridSearchStore.cosineSimilarity(
            anchor.vector,
            target.vector,
          );
          if (cosine < minCosine) continue;

          final pairKey = normCanonical.compareTo(normTarget) <= 0
              ? '$normCanonical|$normTarget'
              : '$normTarget|$normCanonical';
          if (!seenPairKeys.add(pairKey)) continue;

          final pct = (cosine * 100.0).clamp(0.0, 100.0);
          candidates.add(
            HiddenSynonymCandidate(
              canonicalTerm: canonicalLabel,
              candidateTerm: targetTerm,
              sourceEntityKind: target.doc.entityKind,
              sourceLocation: _formatHitLocation(target.doc),
              similarityScore: pct,
              matchKind: HybridMatchKind.semantic,
              rationale:
                  'Proximité vectorielle de ${pct.round()}% entre « $canonicalLabel » '
                  'et ${target.doc.entityKind.label.toLowerCase()} « $targetTerm ».',
            ),
          );
        }
      }
    }

    // 2. Voie hybride / FTS5 en complément si peu ou pas de vecteurs.
    if (candidates.length < limit) {
      for (final term in companyGlossary.terms.take(40)) {
        final canonical = term.technicalNameHint.trim().isNotEmpty
            ? term.technicalNameHint.trim()
            : term.term.trim();
        final normCanonical = _norm(canonical);
        final normTitle = _norm(term.term);
        final queryText = '${term.term} ${term.definition}'.trim();
        if (normCanonical.isEmpty || queryText.length < 6) continue;

        final response = await index.search(
          HybridSearchQuery(
            query: queryText,
            entityKinds: const <HybridEntityKind>{
              HybridEntityKind.lexiconTerm,
              HybridEntityKind.businessObject,
              HybridEntityKind.designContract,
              HybridEntityKind.valueObject,
            },
            excludeDocIds: <String>{'glossary:${term.id}'},
            mode: HybridSearchMode.hybrid,
            limit: 6,
            minScore: 45.0,
          ),
        );
        for (final hit in response.hits) {
          final targetTerm = hit.code.trim().isNotEmpty &&
                  hit.entityKind != HybridEntityKind.lexiconTerm
              ? hit.code.trim()
              : hit.title.trim();
          final normTarget = _norm(targetTerm);
          if (normTarget.isEmpty ||
              normTarget == normCanonical ||
              normTarget == normTitle) {
            continue;
          }
          if (knownPairs.contains('$normCanonical|$normTarget') ||
              knownPairs.contains('$normTitle|$normTarget')) {
            continue;
          }
          final pairKey = normCanonical.compareTo(normTarget) <= 0
              ? '$normCanonical|$normTarget'
              : '$normTarget|$normCanonical';
          if (!seenPairKeys.add(pairKey)) continue;

          candidates.add(
            HiddenSynonymCandidate(
              canonicalTerm: canonical,
              candidateTerm: targetTerm,
              sourceEntityKind: hit.entityKind,
              sourceLocation: _formatHitLocation(hit),
              similarityScore: hit.score,
              matchKind: hit.matchKind,
              rationale:
                  'Définition/contexte proche (${hit.score.round()}%, ${hit.matchKind.label}) '
                  'de « ${term.term} » sur ${hit.entityKind.label.toLowerCase()} « $targetTerm ».',
            ),
          );
        }
      }
    }

    candidates.sort((a, b) => b.similarityScore.compareTo(a.similarityScore));
    return candidates.take(math.max(1, limit)).toList();
  }

  static List<WorkspaceDuplicateCandidate> _toDuplicates(
    List<HybridSearchHit> hits, {
    String? excludeEntityId,
    String? excludeDocId,
  }) {
    final out = <WorkspaceDuplicateCandidate>[];
    for (final h in hits) {
      if (excludeEntityId != null && h.entityId == excludeEntityId) continue;
      if (excludeDocId != null && h.docId == excludeDocId) continue;
      out.add(
        WorkspaceDuplicateCandidate(
          entityKind: h.entityKind,
          entityId: h.entityId,
          code: h.code,
          title: h.title,
          snippet: h.snippet,
          similarityScore: h.score,
          matchKind: h.matchKind,
          projectId: h.projectId,
          projectName: h.projectName,
          featureName: h.featureName,
          domainName: h.domainName,
        ),
      );
    }
    return out;
  }

  static String _formatHitLocation(HybridSearchHit hit) {
    final parts = <String>[
      if (hit.projectName.trim().isNotEmpty) hit.projectName.trim(),
      if (hit.featureName.trim().isNotEmpty) hit.featureName.trim(),
      if (hit.domainName.trim().isNotEmpty) hit.domainName.trim(),
    ];
    return parts.isEmpty ? hit.entityKind.label : parts.join(' › ');
  }

  static String _norm(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9àâäéèêëîïôöùûüç]+'), '');
}
