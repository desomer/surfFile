/// Application incrémentale et déterministe des patches JSON IA ([SpecPatchApplier]) sur [SpecForgeProject].
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/event_storming_spec.dart';
import '../models/example_mapping_spec.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/impact_analysis_spec.dart';
import '../models/implementation_state.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_lexicon.dart';
import '../models/spec_vision.dart';
import '../services/feature_object_sync_engine.dart';

/// Entrée individuelle d'un patch IA rejetée lors d'une validation partielle.
@immutable
class SpecPatchRejectedEntry {
  /// Construit une entrée rejetée.
  const SpecPatchRejectedEntry({
    required this.section,
    required this.key,
    required this.reason,
  });

  /// Section du patch (`vision`, `cahierDesCharges`, `businessObjects`, `businessRules`, `coherenceIssues`).
  final String section;

  /// Identifiant, code ou nom de l'élément fautif.
  final String key;

  /// Cause lisible de l'exception rencontrée.
  final String reason;

  @override
  String toString() => '$section[$key] : $reason';
}

/// Résultat immuable d'application d'un patch `"specPatch"`.
@immutable
class SpecPatchResult {
  /// Construit un résultat d'application de patch.
  const SpecPatchResult({required this.project, required this.summary});

  /// Projet mis à jour.
  final SpecForgeProject project;

  /// Résumé lisible en français des sections modifiées.
  final String summary;
}

/// Résultat d'une application tolérante par item conservant les éléments valides.
@immutable
class SpecPartialPatchResult {
  /// Construit un résultat d'application partielle.
  SpecPartialPatchResult({
    required this.project,
    required this.summary,
    List<SpecPatchRejectedEntry> rejectedEntries = const [],
  }) : rejectedEntries = List<SpecPatchRejectedEntry>.unmodifiable(
         rejectedEntries,
       );

  /// Projet mis à jour avec uniquement les éléments valides.
  final SpecForgeProject project;

  /// Résumé des éléments valides retenus.
  final String summary;

  /// Éléments rejetés avec la raison exacte de chaque échec.
  final List<SpecPatchRejectedEntry> rejectedEntries;

  /// Vrai si au moins un changement valide a été conservé.
  bool get hasAppliedChanges => summary.isNotEmpty;
}

/// Fusionne incrémentalement un objet `specPatch` dans un [SpecForgeProject].
abstract final class SpecPatchApplier {
  /// Plafond d'objets métiers détaillés individuellement dans le résumé du patch.
  static const int maxDetailedSummaryObjects = 6;

  /// Applique [patch] sur [project] sans muter les instances existantes.
  static SpecPatchResult apply(
    SpecForgeProject project,
    Map<String, Object?> patch, {
    DomainCatalog? domainCatalog,
    DateTime? now,
  }) {
    var next = project;
    final summaries = <String>[];

    final rawName = patch['projectName'];
    if (rawName is String && rawName.trim().isNotEmpty) {
      next = next.copyWith(name: rawName.trim());
      summaries.add('nom du projet');
    }

    if (patch['lexicon'] is Map || patch['removeLexiconTermIds'] is List) {
      final updatedLexicon = _applyLexiconPatch(
        next.lexicon,
        patch['lexicon'],
        removeTermIds: _stringSet(patch['removeLexiconTermIds']),
      );
      if (updatedLexicon != next.lexicon) {
        next = next.copyWith(lexicon: updatedLexicon);
        summaries.add('lexique métier (${updatedLexicon.terms.length} terme(s))');
      }
    }

    if (patch['vision'] is Map || patch['removePersonaIds'] is List) {
      final updatedVision = _applyVisionPatch(
        next.vision,
        patch['vision'],
        removePersonaIds: _stringSet(patch['removePersonaIds']),
      );
      if (updatedVision != next.vision) {
        next = next.copyWith(vision: updatedVision);
        summaries.add('cadrage & acteurs');
      }
    }

    if (patch['cahierDesCharges'] is Map ||
        patch['removeModuleIds'] is List ||
        patch['removeRequirementIds'] is List ||
        patch['removeUseCaseIds'] is List ||
        patch['removeNfrIds'] is List) {
      final updatedCdc = _applyCdcPatch(
        next.cahierDesCharges,
        patch['cahierDesCharges'],
        removeModuleIds: _stringSet(patch['removeModuleIds']),
        removeReqIds: _stringSet(patch['removeRequirementIds']),
        removeUseCaseIds: _stringSet(patch['removeUseCaseIds']),
        removeNfrIds: _stringSet(patch['removeNfrIds']),
      );
      if (updatedCdc != next.cahierDesCharges) {
        next = next.copyWith(cahierDesCharges: updatedCdc);
        summaries.add('cahier d’exigence');
      }
    }

    if (patch['eventStorming'] is Map ||
        patch['event_storming'] is Map ||
        patch['removeDocumentIds'] is List ||
        patch['removeBoundedContextIds'] is List ||
        patch['removeFlowIds'] is List) {
      final rawEs = patch['eventStorming'] ?? patch['event_storming'];
      final esMap = rawEs is Map ? rawEs : const <Object?, Object?>{};
      final updatedEs = _applyEventStormingPatch(
        next.eventStorming,
        rawEs,
        removeDocumentIds: {
          ..._stringSet(patch['removeDocumentIds']),
          ..._stringSet(esMap['removeDocumentIds']),
          ..._stringSet(patch['removeBoundedContextIds']),
          ..._stringSet(esMap['removeBoundedContextIds']),
          ..._stringSet(patch['removeFlowIds']),
          ..._stringSet(esMap['removeFlowIds']),
        },
        fallbackDomain: next.name,
      );
      if (updatedEs != next.eventStorming) {
        next = next.copyWith(eventStorming: updatedEs);
        summaries.add(
          'event storming (${updatedEs.documents.length} contexte(s), ${updatedEs.totalStepCount} étape(s), ${updatedEs.totalEventCount} événement(s))',
        );
      }
    }

    if (patch['impactAnalysis'] is Map ||
        patch['impact_analysis'] is Map ||
        patch['removeFindingIds'] is List ||
        patch['removeSimilarityIds'] is List) {
      final rawImpact = patch['impactAnalysis'] ?? patch['impact_analysis'];
      final impactMap = rawImpact is Map
          ? rawImpact
          : const <Object?, Object?>{};
      final updatedImpact = _applyImpactAnalysisPatch(
        next.impactAnalysis,
        rawImpact,
        removeFindingIds: {
          ..._stringSet(patch['removeFindingIds']),
          ..._stringSet(impactMap['removeFindingIds']),
        },
        removeSimilarityIds: {
          ..._stringSet(patch['removeSimilarityIds']),
          ..._stringSet(impactMap['removeSimilarityIds']),
        },
      );
      if (updatedImpact != next.impactAnalysis) {
        next = next.copyWith(impactAnalysis: updatedImpact);
        summaries.add(
          'recherche d’impact (${updatedImpact.findings.length} impact(s), ${updatedImpact.similarities.length} similitude(s))',
        );
      }
    }

    if (patch['businessObjects'] is List ||
        patch['removeBusinessObjectIds'] is List) {
      final previousObjects = next.businessObjects;
      final previousById = <String, BusinessObjectSpec>{
        for (final o in previousObjects) o.id: o,
      };
      final removeIds = _stringSet(patch['removeBusinessObjectIds']);
      final rawIncoming = patch['businessObjects'] is List
          ? [
              for (final item in patch['businessObjects'] as List)
                BusinessObjectSpec.fromJson(item),
            ]
          : const <BusinessObjectSpec>[];
      final incoming = _reconcileIncomingBusinessObjects(
        existing: previousObjects,
        incoming: rawIncoming,
        removeIds: removeIds,
        syncBaselines: next.activeFeature.objectSyncBaselines,
      );
      final merged = _mergeById<BusinessObjectSpec>(
        existing: previousObjects,
        incoming: incoming,
        removeIds: removeIds,
        idOf: (o) => o.id,
      );

      final timestamp = (now ?? DateTime.now()).toUtc();
      final nextBaselines = Map<String, FeatureObjectSyncBaseline>.from(
        next.activeFeature.objectSyncBaselines,
      );
      for (final removedId in removeIds) {
        nextBaselines.remove(removedId);
      }

      final orderedSiblings = <SpecFeatureSpec>[
        for (final f in next.allFeatures)
          if (f.id != next.activeFeatureId &&
              f.effectiveStatus.isSettled)
            f,
        for (final f in next.allFeatures)
          if (f.id != next.activeFeatureId &&
              !f.effectiveStatus.isExcluded &&
              !f.effectiveStatus.isSettled)
            f,
      ];

      List<(FunctionalDomain, FeatureObjectSyncCandidate)>? designPool;
      List<(FunctionalDomain, FeatureObjectSyncCandidate)> getDesignPool() {
        return designPool ??= <(FunctionalDomain, FeatureObjectSyncCandidate)>[
          if (domainCatalog != null)
            for (final d in domainCatalog.domains)
              if (d.isActive)
                for (final c
                    in FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
                      domain: d,
                      catalog: domainCatalog,
                      modelPreferences: next.businessObjectModelPreferences,
                    ))
                  (d, c),
        ];
      }

      final matchedUpstreamByObjId =
          <
            String,
            ({FeatureObjectSyncBaseline baseline, String sourceLabel})
          >{};

      for (final obj in merged) {
        if (previousById.containsKey(obj.id)) continue;
        final matched = _matchUpstreamSource(
          object: obj,
          orderedSiblings: orderedSiblings,
          getDesignPool: getDesignPool,
          timestamp: timestamp,
        );
        if (matched != null) {
          matchedUpstreamByObjId[obj.id] = matched;
          if (!nextBaselines.containsKey(obj.id)) {
            nextBaselines[obj.id] = matched.baseline;
          }
        }
      }

      final summaryText = _buildBusinessObjectsPatchSummary(
        previousObjects: previousObjects,
        previousById: previousById,
        incoming: incoming,
        merged: merged,
        removeIds: removeIds,
        matchedUpstreamByObjId: matchedUpstreamByObjId,
      );

      next = next.copyWith(
        businessObjects: merged,
        objectSyncBaselines: nextBaselines,
      );
      summaries.add(summaryText);
    }

    if (patch['exampleMappings'] is List ||
        patch['removeExampleMapIds'] is List) {
      final removeIds = _stringSet(patch['removeExampleMapIds']);
      final incoming = patch['exampleMappings'] is List
          ? [
              for (final item in patch['exampleMappings'] as List)
                ExampleMapStory.fromJson(item),
            ]
          : const <ExampleMapStory>[];
      final merged = _mergeById<ExampleMapStory>(
        existing: next.exampleMappings,
        incoming: incoming,
        removeIds: removeIds,
        idOf: (s) => s.id,
      );
      next = next.copyWith(exampleMappings: merged);
      summaries.add('${merged.length} tableau(x) Example Mapping');
    }

    if (patch['businessRules'] is List ||
        patch['removeBusinessRuleIds'] is List) {
      final removeIds = _stringSet(patch['removeBusinessRuleIds']);
      final existingRules = {for (final r in next.businessRules) r.id: r};
      final incoming = patch['businessRules'] is List
          ? [
              for (final item in patch['businessRules'] as List)
                _preserveRuleDetail(
                  BusinessRuleSpec.fromJson(item),
                  existingRules,
                ),
            ]
          : const <BusinessRuleSpec>[];
      final merged = _mergeById<BusinessRuleSpec>(
        existing: next.businessRules,
        incoming: incoming,
        removeIds: removeIds,
        idOf: (r) => r.id,
      );
      next = next.copyWith(businessRules: merged);
      summaries.add('${merged.length} règle(s) de gestion');
    }

    next = _applyImplementationStates(next, patch);

    if (patch['coherenceIssues'] is List) {
      final aiIssues = [
        for (final item in patch['coherenceIssues'] as List)
          SpecCoherenceIssue.fromJson(item).copyWith(source: 'ai'),
      ];
      final localIssues = next.coherenceIssues
          .where((i) => i.source == 'local')
          .toList();
      next = next.copyWith(coherenceIssues: [...localIssues, ...aiIssues]);
      summaries.add('${aiIssues.length} point(s) d’audit IA');
    }

    next.validate();
    return SpecPatchResult(
      project: next,
      summary: summaries.isEmpty
          ? 'Aucune modification structurelle'
          : summaries.join(', '),
    );
  }

  /// Tente d'appliquer chaque section et chaque élément individuellement afin
  /// de conserver un checkpoint sain en cas d'erreur ponctuelle.
  static SpecPartialPatchResult applyPartial(
    SpecForgeProject project,
    Map<String, Object?> patch, {
    DomainCatalog? domainCatalog,
    DateTime? now,
  }) {
    var current = project;
    final appliedSummaries = <String>[];
    final rejected = <SpecPatchRejectedEntry>[];

    final rawName = patch['projectName'];
    if (rawName is String && rawName.trim().isNotEmpty) {
      final candidate = current.copyWith(name: rawName.trim());
      try {
        candidate.validate();
        current = candidate;
        appliedSummaries.add('nom du projet');
      } catch (e) {
        rejected.add(
          SpecPatchRejectedEntry(
            section: 'projectName',
            key: rawName.trim(),
            reason: _reasonOf(e),
          ),
        );
      }
    }

    if (patch['lexicon'] is Map || patch['removeLexiconTermIds'] is List) {
      final rawLexicon = patch['lexicon'];
      if (rawLexicon is Map) {
        final scalarPatch = <String, Object?>{
          for (final entry in rawLexicon.entries)
            if (entry.key is String && entry.key != 'terms')
              entry.key as String: entry.value,
        };
        if (scalarPatch.isNotEmpty || patch['removeLexiconTermIds'] is List) {
          try {
            final res = apply(current, {
              if (scalarPatch.isNotEmpty) 'lexicon': scalarPatch,
              if (patch['removeLexiconTermIds'] is List)
                'removeLexiconTermIds': patch['removeLexiconTermIds'],
            });
            current = res.project;
            appliedSummaries.add('lexique');
          } catch (e) {
            rejected.add(
              SpecPatchRejectedEntry(
                section: 'lexicon',
                key: 'conventions',
                reason: _reasonOf(e),
              ),
            );
          }
        }
        final rawTerms = rawLexicon['terms'];
        if (rawTerms is List) {
          var count = 0;
          for (var i = 0; i < rawTerms.length; i++) {
            final item = rawTerms[i];
            try {
              final res = apply(current, {
                'lexicon': {
                  'terms': [item],
                },
              });
              current = res.project;
              count++;
            } catch (e) {
              rejected.add(
                SpecPatchRejectedEntry(
                  section: 'lexicon.terms',
                  key: _labelForItem(item, fallback: '#$i'),
                  reason: _reasonOf(e),
                ),
              );
            }
          }
          if (count > 0) appliedSummaries.add('$count terme(s)');
        }
      }
    }

    if (patch['vision'] is Map || patch['removePersonaIds'] is List) {
      final rawVision = patch['vision'];
      if (rawVision is Map) {
        final scalarPatch = <String, Object?>{
          for (final entry in rawVision.entries)
            if (entry.key is String && entry.key != 'personas')
              entry.key as String: entry.value,
        };
        if (scalarPatch.isNotEmpty || patch['removePersonaIds'] is List) {
          try {
            final res = apply(current, {
              if (scalarPatch.isNotEmpty) 'vision': scalarPatch,
              if (patch['removePersonaIds'] is List)
                'removePersonaIds': patch['removePersonaIds'],
            });
            current = res.project;
            appliedSummaries.add('cadrage');
          } catch (e) {
            rejected.add(
              SpecPatchRejectedEntry(
                section: 'vision',
                key: 'synthèse',
                reason: _reasonOf(e),
              ),
            );
          }
        }
        final rawPersonas = rawVision['personas'];
        if (rawPersonas is List) {
          var count = 0;
          for (var i = 0; i < rawPersonas.length; i++) {
            final item = rawPersonas[i];
            try {
              final res = apply(current, {
                'vision': {
                  'personas': [item],
                },
              });
              current = res.project;
              count++;
            } catch (e) {
              rejected.add(
                SpecPatchRejectedEntry(
                  section: 'vision.personas',
                  key: _labelForItem(item, fallback: '#$i'),
                  reason: _reasonOf(e),
                ),
              );
            }
          }
          if (count > 0) appliedSummaries.add('$count persona(s)');
        }
      }
    }

    if (patch['cahierDesCharges'] is Map ||
        patch['removeModuleIds'] is List ||
        patch['removeRequirementIds'] is List ||
        patch['removeUseCaseIds'] is List ||
        patch['removeNfrIds'] is List) {
      final rawCdc = patch['cahierDesCharges'];
      final cdcMap = rawCdc is Map ? rawCdc : const <Object?, Object?>{};

      void applyListSection(String key, String label) {
        final rawList = cdcMap[key];
        if (rawList is! List) return;
        var count = 0;
        for (var i = 0; i < rawList.length; i++) {
          final item = rawList[i];
          try {
            final res = apply(current, {
              'cahierDesCharges': {
                key: [item],
              },
            });
            current = res.project;
            count++;
          } catch (e) {
            rejected.add(
              SpecPatchRejectedEntry(
                section: 'cahierDesCharges.$key',
                key: _labelForItem(item, fallback: '#$i'),
                reason: _reasonOf(e),
              ),
            );
          }
        }
        if (count > 0) appliedSummaries.add('$count $label');
      }

      applyListSection('modules', 'module(s)');
      applyListSection('functionalRequirements', 'exigence(s)');
      applyListSection('useCases', 'capacité(s) fonctionnelle(s)');
      applyListSection('nonFunctionalRequirements', 'ENF');
    }

    if (patch['eventStorming'] is Map ||
        patch['event_storming'] is Map ||
        patch['removeDocumentIds'] is List ||
        patch['removeBoundedContextIds'] is List ||
        patch['removeFlowIds'] is List) {
      final rawEs = patch['eventStorming'] ?? patch['event_storming'];
      final esMap = rawEs is Map ? rawEs : const <Object?, Object?>{};

      final rawDocs = esMap['documents'];
      if (rawDocs is List) {
        var count = 0;
        for (var i = 0; i < rawDocs.length; i++) {
          final item = rawDocs[i];
          try {
            final res = apply(current, {
              'eventStorming': {
                'documents': [item],
              },
            });
            current = res.project;
            count++;
          } catch (e) {
            rejected.add(
              SpecPatchRejectedEntry(
                section: 'eventStorming.documents',
                key: _labelForItem(item, fallback: '#$i'),
                reason: _reasonOf(e),
              ),
            );
          }
        }
        if (count > 0) appliedSummaries.add('$count document(s) Event Storming');
      } else if (esMap.containsKey('event_storming') ||
          esMap.containsKey('dsl_version') ||
          esMap.containsKey('flow') ||
          esMap.containsKey('flows') ||
          esMap.containsKey('boundedContexts')) {
        try {
          final res = apply(current, {'eventStorming': esMap});
          current = res.project;
          appliedSummaries.add('event storming');
        } catch (e) {
          rejected.add(
            SpecPatchRejectedEntry(
              section: 'eventStorming',
              key: 'document',
              reason: _reasonOf(e),
            ),
          );
        }
      }

      final removeDocs = [
        if (patch['removeDocumentIds'] is List)
          ...patch['removeDocumentIds'] as List,
        if (esMap['removeDocumentIds'] is List)
          ...esMap['removeDocumentIds'] as List,
        if (patch['removeBoundedContextIds'] is List)
          ...patch['removeBoundedContextIds'] as List,
        if (esMap['removeBoundedContextIds'] is List)
          ...esMap['removeBoundedContextIds'] as List,
        if (patch['removeFlowIds'] is List) ...patch['removeFlowIds'] as List,
        if (esMap['removeFlowIds'] is List) ...esMap['removeFlowIds'] as List,
      ];
      if (removeDocs.isNotEmpty) {
        try {
          final res = apply(current, {'removeDocumentIds': removeDocs});
          current = res.project;
        } catch (e) {
          rejected.add(
            SpecPatchRejectedEntry(
              section: 'eventStorming',
              key: 'remove',
              reason: _reasonOf(e),
            ),
          );
        }
      }
    }

    if (patch['impactAnalysis'] is Map ||
        patch['impact_analysis'] is Map ||
        patch['removeFindingIds'] is List ||
        patch['removeSimilarityIds'] is List) {
      final rawImpact = patch['impactAnalysis'] ?? patch['impact_analysis'];
      final impactMap = rawImpact is Map
          ? rawImpact
          : const <Object?, Object?>{};
      final scalarPatch = <String, Object?>{
        for (final entry in impactMap.entries)
          if (entry.key is String &&
              entry.key != 'findings' &&
              entry.key != 'similarities' &&
              entry.key != 'removeFindingIds' &&
              entry.key != 'removeSimilarityIds')
            entry.key as String: entry.value,
      };
      final removeFindingIds = [
        ..._stringSet(patch['removeFindingIds']),
        ..._stringSet(impactMap['removeFindingIds']),
      ];
      final removeSimilarityIds = [
        ..._stringSet(patch['removeSimilarityIds']),
        ..._stringSet(impactMap['removeSimilarityIds']),
      ];
      if (scalarPatch.isNotEmpty ||
          removeFindingIds.isNotEmpty ||
          removeSimilarityIds.isNotEmpty) {
        try {
          final res = apply(current, {
            if (scalarPatch.isNotEmpty) 'impactAnalysis': scalarPatch,
            if (removeFindingIds.isNotEmpty)
              'removeFindingIds': removeFindingIds,
            if (removeSimilarityIds.isNotEmpty)
              'removeSimilarityIds': removeSimilarityIds,
          });
          current = res.project;
          appliedSummaries.add('synthèse impact');
        } catch (e) {
          rejected.add(
            SpecPatchRejectedEntry(
              section: 'impactAnalysis',
              key: 'synthèse',
              reason: _reasonOf(e),
            ),
          );
        }
      }
      final rawFindings = impactMap['findings'];
      if (rawFindings is List) {
        var count = 0;
        for (var i = 0; i < rawFindings.length; i++) {
          final item = rawFindings[i];
          try {
            final res = apply(current, {
              'impactAnalysis': {
                'findings': [item],
              },
            });
            current = res.project;
            count++;
          } catch (e) {
            rejected.add(
              SpecPatchRejectedEntry(
                section: 'impactAnalysis.findings',
                key: _labelForItem(item, fallback: '#$i'),
                reason: _reasonOf(e),
              ),
            );
          }
        }
        if (count > 0) appliedSummaries.add('$count impact(s)');
      }
      final rawSimilarities = impactMap['similarities'];
      if (rawSimilarities is List) {
        var count = 0;
        for (var i = 0; i < rawSimilarities.length; i++) {
          final item = rawSimilarities[i];
          try {
            final res = apply(current, {
              'impactAnalysis': {
                'similarities': [item],
              },
            });
            current = res.project;
            count++;
          } catch (e) {
            rejected.add(
              SpecPatchRejectedEntry(
                section: 'impactAnalysis.similarities',
                key: _labelForItem(item, fallback: '#$i'),
                reason: _reasonOf(e),
              ),
            );
          }
        }
        if (count > 0) appliedSummaries.add('$count similitude(s)');
      }
    }

    if (patch['businessObjects'] is List) {
      final list = patch['businessObjects'] as List;
      var count = 0;
      for (var i = 0; i < list.length; i++) {
        final item = list[i];
        try {
          final res = apply(
            current,
            {'businessObjects': [item]},
            domainCatalog: domainCatalog,
            now: now,
          );
          current = res.project;
          count++;
        } catch (e) {
          rejected.add(
            SpecPatchRejectedEntry(
              section: 'businessObjects',
              key: _labelForItem(item, fallback: '#$i'),
              reason: _reasonOf(e),
            ),
          );
        }
      }
      if (count > 0) appliedSummaries.add('$count objet(s) métier(s)');
    }

    if (patch['removeBusinessObjectIds'] is List) {
      try {
        final res = apply(
          current,
          {'removeBusinessObjectIds': patch['removeBusinessObjectIds']},
          domainCatalog: domainCatalog,
          now: now,
        );
        current = res.project;
      } catch (e) {
        rejected.add(
          SpecPatchRejectedEntry(
            section: 'removeBusinessObjectIds',
            key: 'remove',
            reason: _reasonOf(e),
          ),
        );
      }
    }

    if (patch['exampleMappings'] is List) {
      final list = patch['exampleMappings'] as List;
      var count = 0;
      for (var i = 0; i < list.length; i++) {
        final item = list[i];
        try {
          final res = apply(current, {
            'exampleMappings': [item],
          });
          current = res.project;
          count++;
        } catch (e) {
          rejected.add(
            SpecPatchRejectedEntry(
              section: 'exampleMappings',
              key: _labelForItem(item, fallback: '#$i'),
              reason: _reasonOf(e),
            ),
          );
        }
      }
      if (count > 0) appliedSummaries.add('$count tableau(x) Example Mapping');
    }

    if (patch['removeExampleMapIds'] is List) {
      try {
        final res = apply(current, {
          'removeExampleMapIds': patch['removeExampleMapIds'],
        });
        current = res.project;
      } catch (e) {
        rejected.add(
          SpecPatchRejectedEntry(
            section: 'removeExampleMapIds',
            key: 'remove',
            reason: _reasonOf(e),
          ),
        );
      }
    }

    if (patch['businessRules'] is List) {
      final list = patch['businessRules'] as List;
      var count = 0;
      for (var i = 0; i < list.length; i++) {
        final item = list[i];
        try {
          final res = apply(current, {
            'businessRules': [item],
          });
          current = res.project;
          count++;
        } catch (e) {
          rejected.add(
            SpecPatchRejectedEntry(
              section: 'businessRules',
              key: _labelForItem(item, fallback: '#$i'),
              reason: _reasonOf(e),
            ),
          );
        }
      }
      if (count > 0) appliedSummaries.add('$count règle(s)');
    }

    if (patch['coherenceIssues'] is List) {
      try {
        final res = apply(current, {'coherenceIssues': patch['coherenceIssues']});
        current = res.project;
        appliedSummaries.add('points d’audit');
      } catch (e) {
        rejected.add(
          SpecPatchRejectedEntry(
            section: 'coherenceIssues',
            key: 'audit',
            reason: _reasonOf(e),
          ),
        );
      }
    }

    return SpecPartialPatchResult(
      project: current,
      summary: appliedSummaries.join(', '),
      rejectedEntries: rejected,
    );
  }

  static String _labelForItem(Object? raw, {required String fallback}) {
    if (raw is Map) {
      for (final key in const ['code', 'id', 'technicalName', 'name', 'title']) {
        final v = raw[key];
        if (v is String && v.trim().isNotEmpty) return v.trim();
      }
    }
    return fallback;
  }

  static String _reasonOf(Object error) {
    if (error is FormatException) return error.message;
    if (error is ArgumentError) return error.message?.toString() ?? '$error';
    if (error is StateError) return error.message;
    return error.toString();
  }

  static ImpactAnalysisSpec _applyImpactAnalysisPatch(
    ImpactAnalysisSpec current,
    Object? rawImpact, {
    required Set<String> removeFindingIds,
    required Set<String> removeSimilarityIds,
  }) {
    final map = rawImpact is Map ? rawImpact : const <Object?, Object?>{};
    final incomingFindings = map['findings'] is List
        ? [
            for (final item in map['findings'] as List)
              ImpactFindingSpec.fromJson(item),
          ]
        : const <ImpactFindingSpec>[];
    final incomingSimilarities = map['similarities'] is List
        ? [
            for (final item in map['similarities'] as List)
              ArchitectureSimilaritySpec.fromJson(item),
          ]
        : const <ArchitectureSimilaritySpec>[];

    final mergedFindings = _mergeById<ImpactFindingSpec>(
      existing: current.findings,
      incoming: incomingFindings,
      removeIds: removeFindingIds,
      idOf: (f) => f.id,
    );
    final mergedSimilarities = _mergeById<ArchitectureSimilaritySpec>(
      existing: current.similarities,
      incoming: incomingSimilarities,
      removeIds: removeSimilarityIds,
      idOf: (s) => s.id,
    );

    return current.copyWith(
      summary: map['summary'] is String
          ? (map['summary'] as String).trim()
          : null,
      findings: mergedFindings,
      similarities: mergedSimilarities,
      risks: map.containsKey('risks') ? _stringList(map['risks']) : null,
    );
  }

  static SpecLexicon _applyLexiconPatch(
    SpecLexicon current,
    Object? rawLexicon, {
    required Set<String> removeTermIds,
  }) {
    final map = rawLexicon is Map ? rawLexicon : const <Object?, Object?>{};
    final incomingTerms = map['terms'] is List
        ? [
            for (final item in map['terms'] as List) LexiconTerm.fromJson(item),
          ]
        : const <LexiconTerm>[];
    final terms = _mergeById<LexiconTerm>(
      existing: current.terms,
      incoming: incomingTerms,
      removeIds: removeTermIds,
      idOf: (t) => t.id,
    );
    return current.copyWith(
      terms: terms,
      ambiguousTerms: map.containsKey('ambiguousTerms')
          ? _stringList(map['ambiguousTerms'])
          : null,
      conventions: map.containsKey('conventions')
          ? _stringList(map['conventions'])
          : null,
    );
  }

  static SpecVision _applyVisionPatch(
    SpecVision current,
    Object? rawVision, {
    required Set<String> removePersonaIds,
  }) {
    final map = rawVision is Map ? rawVision : const <Object?, Object?>{};
    final incomingPersonas = map['personas'] is List
        ? [
            for (final item in map['personas'] as List)
              SpecPersona.fromJson(item),
          ]
        : const <SpecPersona>[];
    final personas = _mergeById<SpecPersona>(
      existing: current.personas,
      incoming: incomingPersonas,
      removeIds: removePersonaIds,
      idOf: (p) => p.id,
    );

    return current.copyWith(
      ideaSummary: _nonEmptyStringOrNull(map['ideaSummary']),
      problemStatement: _nonEmptyStringOrNull(map['problemStatement']),
      valueProposition: _nonEmptyStringOrNull(map['valueProposition']),
      objectives: map.containsKey('objectives')
          ? _stringList(map['objectives'])
          : null,
      personas: personas,
      constraints: map.containsKey('constraints')
          ? _stringList(map['constraints'])
          : null,
      outOfScope: map.containsKey('outOfScope')
          ? _stringList(map['outOfScope'])
          : null,
    );
  }

  /// Reporte les `implementationState` portés par les exigences, objets métiers et
  /// impacts du patch, sans toucher aux artefacts qui n'en précisent pas.
  static SpecForgeProject _applyImplementationStates(
    SpecForgeProject project,
    Map<String, Object?> patch,
  ) {
    final cdc = patch['cahierDesCharges'];
    final impact = patch['impactAnalysis'] ?? patch['impact_analysis'];
    final states = <String, ImplementationState>{};

    void collect(Object? rawItems, Map<String, List<String>> refsById) {
      if (rawItems is! List) return;
      for (final item in rawItems) {
        if (item is! Map) continue;
        final state = ImplementationState.tryFromJson(
          item['implementationState'],
        );
        if (state == null) continue;
        // L'identifiant d'abord ; sinon le code ou le nom (rapprochement par l'IA).
        final refs = [
          for (final key in const ['id', 'code', 'technicalName', 'title', 'name'])
            if (item[key] case final String value when value.trim().isNotEmpty)
              value.trim().toLowerCase(),
        ];
        for (final ref in refs) {
          final id = refsById.entries
              .where((e) => e.value.contains(ref))
              .firstOrNull
              ?.key;
          if (id != null) {
            states[id] = state;
            break;
          }
        }
      }
    }

    List<String> keys(List<String> values) => [
      for (final value in values)
        if (value.trim().isNotEmpty) value.trim().toLowerCase(),
    ];

    if (cdc is Map) {
      collect(cdc['functionalRequirements'], {
        for (final r in project.cahierDesCharges.functionalRequirements)
          r.id: keys([r.id, r.code, r.title]),
      });
      collect(cdc['nonFunctionalRequirements'], {
        for (final n in project.cahierDesCharges.nonFunctionalRequirements)
          n.id: keys([n.id, n.code, n.title]),
      });
    }
    collect(patch['businessObjects'], {
      for (final o in project.businessObjects)
        o.id: keys([o.id, o.technicalName, o.name]),
    });
    if (impact is Map) {
      collect(impact['findings'], {
        for (final f in project.impactAnalysis.findings)
          f.id: keys([f.id, f.code]),
      });
    }
    return states.isEmpty
        ? project
        : project.copyWith(
            implementationStates: {...project.implementationStates, ...states},
          );
  }

  static SpecCahierDesCharges _applyCdcPatch(
    SpecCahierDesCharges current,
    Object? rawCdc, {
    required Set<String> removeModuleIds,
    required Set<String> removeReqIds,
    required Set<String> removeUseCaseIds,
    required Set<String> removeNfrIds,
  }) {
    final map = rawCdc is Map ? rawCdc : const <Object?, Object?>{};

    final modules = _mergeById<SpecModule>(
      existing: current.modules,
      incoming: map['modules'] is List
          ? [for (final item in map['modules'] as List) SpecModule.fromJson(item)]
          : const <SpecModule>[],
      removeIds: removeModuleIds,
      idOf: (m) => m.id,
    );

    final reqs = _mergeById<FunctionalRequirement>(
      existing: current.functionalRequirements,
      incoming: map['functionalRequirements'] is List
          ? [
              for (final item in map['functionalRequirements'] as List)
                FunctionalRequirement.fromJson(item),
            ]
          : const <FunctionalRequirement>[],
      removeIds: removeReqIds,
      idOf: (r) => r.id,
    );

    final useCases = _mergeById<UseCaseSpec>(
      existing: current.useCases,
      incoming: map['useCases'] is List
          ? [
              for (final item in map['useCases'] as List)
                UseCaseSpec.fromJson(item),
            ]
          : const <UseCaseSpec>[],
      removeIds: removeUseCaseIds,
      idOf: (u) => u.id,
    );

    final nfrs = _mergeById<NonFunctionalRequirement>(
      existing: current.nonFunctionalRequirements,
      incoming: map['nonFunctionalRequirements'] is List
          ? [
              for (final item in map['nonFunctionalRequirements'] as List)
                NonFunctionalRequirement.fromJson(item),
            ]
          : const <NonFunctionalRequirement>[],
      removeIds: removeNfrIds,
      idOf: (n) => n.id,
    );

    return current.copyWith(
      modules: modules,
      functionalRequirements: reqs,
      useCases: useCases,
      nonFunctionalRequirements: nfrs,
    );
  }

  static EventStormingSpec _applyEventStormingPatch(
    EventStormingSpec current,
    Object? rawEs, {
    required Set<String> removeDocumentIds,
    String fallbackDomain = 'Domaine métier',
  }) {
    final map = rawEs is Map ? rawEs : const <Object?, Object?>{};
    final incomingDocs = <EventStormDocument>[];
    if (map['documents'] is List) {
      for (final item in map['documents'] as List) {
        incomingDocs.add(
          EventStormDocument.fromJson(item, fallbackDomain: fallbackDomain),
        );
      }
    } else if (map.containsKey('event_storming') ||
        map.containsKey('dsl_version') ||
        map.containsKey('flow')) {
      incomingDocs.add(
        EventStormDocument.fromJson(map, fallbackDomain: fallbackDomain),
      );
    } else if (map['boundedContexts'] is List ||
        map['flows'] is List ||
        map['boards'] is List) {
      incomingDocs.addAll(EventStormingSpec.fromJson(map).documents);
    }

    final removeLower = {for (final id in removeDocumentIds) id.toLowerCase()};
    final result = <EventStormDocument>[
      for (final doc in current.documents)
        if (!removeLower.contains(doc.id.toLowerCase()) &&
            !removeLower.contains(doc.meta.boundedContext.toLowerCase()))
          doc,
    ];
    for (final doc in incomingDocs) {
      if (removeLower.contains(doc.id.toLowerCase())) continue;
      final index = result.indexWhere(
        (existing) =>
            existing.id.toLowerCase() == doc.id.toLowerCase() ||
            existing.meta.boundedContext.toLowerCase() ==
                doc.meta.boundedContext.toLowerCase(),
      );
      if (index >= 0) {
        result[index] = doc;
      } else {
        result.add(doc);
      }
    }

    return current.copyWith(documents: result);
  }

  /// Réconcilie les objets entrants dont l'`id` a été réinventé par l'IA alors
  /// qu'un objet existant (souvent importé depuis Impact Architect / Design /
  /// une feature sœur) porte déjà le même `technicalName` :
  /// - réaligne l'`id` sur l'objet canonique existant (préservant sa baseline),
  /// - fusionne additivement ses attributs/relations/cycle de vie existants,
  /// - remappe les références (`referenceObjectId` / `relations[].targetObjectId`)
  ///   dans le reste du patch vers l'`id` canonique.
  static List<BusinessObjectSpec> _reconcileIncomingBusinessObjects({
    required List<BusinessObjectSpec> existing,
    required List<BusinessObjectSpec> incoming,
    required Set<String> removeIds,
    required Map<String, FeatureObjectSyncBaseline> syncBaselines,
  }) {
    if (incoming.isEmpty || existing.isEmpty) return incoming;
    final activeExisting = <BusinessObjectSpec>[
      for (final o in existing)
        if (!removeIds.contains(o.id)) o,
    ];
    final existingById = <String, BusinessObjectSpec>{
      for (final o in activeExisting) o.id: o,
    };
    final existingByTechLower = <String, BusinessObjectSpec>{
      for (final o in activeExisting) o.technicalName.trim().toLowerCase(): o,
    };

    final idRemap = <String, String>{};
    final reconciled = <BusinessObjectSpec>[];

    for (final item in incoming) {
      final known = existingById[item.id];
      if (known != null) {
        // L'IA réécrit l'objet sans toujours rappeler son parent.
        reconciled.add(
          item.copyWith(
            extendsObjectId: item.extendsObjectId ?? known.extendsObjectId,
          ),
        );
        continue;
      }
      final matched =
          existingByTechLower[item.technicalName.trim().toLowerCase()];
      if (matched == null) {
        reconciled.add(item);
        continue;
      }
      idRemap[item.id] = matched.id;

      // Préserve les attributs existants de l'objet canonique en fusionnant par
      // nom (insensible à la casse) afin qu'une recréation partielle par l'IA
      // n'efface jamais les attributs déjà importés.
      final incomingByAttrName = <String, BusinessAttribute>{
        for (final a in item.attributes) a.name.trim().toLowerCase(): a,
      };
      final mergedAttrs = <BusinessAttribute>[];
      final seenAttrNames = <String>{};
      for (final baseAttr in matched.attributes) {
        final key = baseAttr.name.trim().toLowerCase();
        seenAttrNames.add(key);
        final replacement = incomingByAttrName[key];
        mergedAttrs.add(
          replacement != null
              ? replacement.copyWith(id: baseAttr.id)
              : baseAttr,
        );
      }
      for (final newAttr in item.attributes) {
        final key = newAttr.name.trim().toLowerCase();
        if (seenAttrNames.add(key)) {
          mergedAttrs.add(newAttr);
        }
      }

      // Fusionne les relations par nom en conservant les relations importées.
      final incomingRelByName = <String, BusinessRelation>{
        for (final r in item.relations) r.name.trim().toLowerCase(): r,
      };
      final mergedRels = <BusinessRelation>[];
      final seenRelNames = <String>{};
      for (final baseRel in matched.relations) {
        final key = baseRel.name.trim().toLowerCase();
        seenRelNames.add(key);
        final replacement = incomingRelByName[key];
        mergedRels.add(
          replacement != null ? replacement.copyWith(id: baseRel.id) : baseRel,
        );
      }
      for (final newRel in item.relations) {
        final key = newRel.name.trim().toLowerCase();
        if (seenRelNames.add(key)) {
          mergedRels.add(newRel);
        }
      }

      final mergedStates = item.lifecycleStates.isNotEmpty
          ? item.lifecycleStates
          : matched.lifecycleStates;
      final mergedTransitions = item.lifecycleTransitions.isNotEmpty
          ? item.lifecycleTransitions
          : matched.lifecycleTransitions;

      reconciled.add(
        item.copyWith(
          id: matched.id,
          extendsObjectId: item.extendsObjectId ?? matched.extendsObjectId,
          name: item.name.trim().isNotEmpty ? item.name : matched.name,
          description: item.description.trim().isNotEmpty
              ? item.description
              : matched.description,
          attributes: mergedAttrs,
          relations: mergedRels,
          lifecycleStates: mergedStates,
          lifecycleTransitions: mergedTransitions,
        ),
      );
    }

    if (idRemap.isEmpty) return reconciled;

    BusinessAttribute remapAttr(BusinessAttribute attr) {
      final mappedRef = idRemap[attr.referenceObjectId];
      final mappedChildren = attr.children.isEmpty
          ? attr.children
          : [for (final c in attr.children) remapAttr(c)];
      if (mappedRef == null &&
          identical(mappedChildren, attr.children)) {
        return attr;
      }
      return attr.copyWith(
        referenceObjectId: mappedRef ?? attr.referenceObjectId,
        children: mappedChildren,
      );
    }

    return [
      for (final obj in reconciled)
        obj.copyWith(
          extendsObjectId: idRemap[obj.extendsObjectId],
          attributes: [for (final a in obj.attributes) remapAttr(a)],
          relations: [
            for (final r in obj.relations)
              idRemap.containsKey(r.targetObjectId)
                  ? r.copyWith(targetObjectId: idRemap[r.targetObjectId]!)
                  : r,
          ],
        ),
    ];
  }

  /// Conserve la règle détaillée (Markdown, pièces jointes, chat) d'une règle
  /// existante lorsque le patch IA la réécrit sans ces champs.
  static BusinessRuleSpec _preserveRuleDetail(
    BusinessRuleSpec incoming,
    Map<String, BusinessRuleSpec> existing,
  ) {
    final previous = existing[incoming.id];
    return previous == null ? incoming : incoming.withDetailFrom(previous);
  }

  static List<T> _mergeById<T>({
    required List<T> existing,
    required List<T> incoming,
    required Set<String> removeIds,
    required String Function(T item) idOf,
  }) {
    final result = <T>[
      for (final item in existing)
        if (!removeIds.contains(idOf(item))) item,
    ];
    for (final item in incoming) {
      final id = idOf(item);
      if (removeIds.contains(id)) continue;
      final index = result.indexWhere((e) => idOf(e) == id);
      if (index >= 0) {
        result[index] = item;
      } else {
        result.add(item);
      }
    }
    return result;
  }

  static Set<String> _stringSet(Object? raw) {
    if (raw is! List) return const <String>{};
    return {
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    };
  }

  static List<String> _stringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return [
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }

  static String? _nonEmptyStringOrNull(Object? raw) {
    if (raw is! String) return null;
    final trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static ({FeatureObjectSyncBaseline baseline, String sourceLabel})?
  _matchUpstreamSource({
    required BusinessObjectSpec object,
    required List<SpecFeatureSpec> orderedSiblings,
    required List<(FunctionalDomain, FeatureObjectSyncCandidate)> Function()
    getDesignPool,
    required DateTime timestamp,
  }) {
    final objIdLower = object.id.trim().toLowerCase();
    final objTechLower = object.technicalName.trim().toLowerCase();

    for (final siblingFeat in orderedSiblings) {
      for (final siblingObj in siblingFeat.businessObjects) {
        if (siblingObj.id.trim().toLowerCase() == objIdLower ||
            siblingObj.technicalName.trim().toLowerCase() == objTechLower) {
          final baseObj = siblingObj.copyWith(
            id: object.id,
            technicalName: object.technicalName,
          );
          final sourceLabel = siblingFeat.code.trim().isNotEmpty
              ? siblingFeat.code.trim()
              : (siblingFeat.name.trim().isNotEmpty
                    ? siblingFeat.name.trim()
                    : 'Feature');
          return (
            baseline: FeatureObjectSyncBaseline(
              objectId: object.id,
              sourceKind: ObjectSyncSourceKind.feature,
              sourceFeatureId: siblingFeat.id,
              sourceFeatureCode: siblingFeat.code,
              sourceFeatureName: siblingFeat.name,
              sourceEntryId: siblingObj.id,
              syncedAt: timestamp,
              baseObject: baseObj,
            ),
            sourceLabel: sourceLabel,
          );
        }
      }
    }

    for (final (domain, candidate) in getDesignPool()) {
      final raw = candidate.rawObject;
      if (raw.id.trim().toLowerCase() == objIdLower ||
          raw.technicalName.trim().toLowerCase() == objTechLower ||
          (candidate.sourceEntryId.trim().isNotEmpty &&
              candidate.sourceEntryId.trim().toLowerCase() == objIdLower)) {
        final baseObj = raw.copyWith(
          id: object.id,
          technicalName: object.technicalName,
        );
        final sourceLabel = domain.name.trim().isNotEmpty
            ? 'Design · ${domain.name.trim()}'
            : 'Domaine Design';
        return (
          baseline: FeatureObjectSyncBaseline(
            objectId: object.id,
            sourceKind: ObjectSyncSourceKind.designDomain,
            sourceDomainId: domain.id,
            sourceDomainName: domain.name,
            sourceEntryId: candidate.sourceEntryId,
            syncedAt: timestamp,
            baseObject: baseObj,
          ),
          sourceLabel: sourceLabel,
        );
      }
    }

    return null;
  }

  static String _buildBusinessObjectsPatchSummary({
    required List<BusinessObjectSpec> previousObjects,
    required Map<String, BusinessObjectSpec> previousById,
    required List<BusinessObjectSpec> incoming,
    required List<BusinessObjectSpec> merged,
    required Set<String> removeIds,
    required Map<
      String,
      ({FeatureObjectSyncBaseline baseline, String sourceLabel})
    >
    matchedUpstreamByObjId,
  }) {
    final changedDetails = <String>[];
    final unchangedDetails = <String>[];
    final mergedIds = <String>{for (final o in merged) o.id};

    for (final obj in incoming) {
      if (removeIds.contains(obj.id)) continue;
      final prevObj = previousById[obj.id];
      if (prevObj != null) {
        if (obj == prevObj) {
          unchangedDetails.add('${obj.technicalName} (= inchangé)');
        } else {
          final delta = _computeRecursiveAttributeDelta(
            prevObj.attributes,
            obj.attributes,
            compareDescriptions: true,
          );
          changedDetails.add(
            '${obj.technicalName} (Δ +${delta.added}/~${delta.modified}/-${delta.removed} attr.)',
          );
        }
        continue;
      }

      final matched = matchedUpstreamByObjId[obj.id];
      if (matched != null) {
        final delta = _computeRecursiveAttributeDelta(
          matched.baseline.baseObject.attributes,
          obj.attributes,
          compareDescriptions: false,
        );
        if (delta.added == 0 && delta.modified == 0 && delta.removed == 0) {
          changedDetails.add(
            '${obj.technicalName} (réutilisé ${matched.sourceLabel} · = identique)',
          );
        } else {
          changedDetails.add(
            '${obj.technicalName} (réutilisé ${matched.sourceLabel} · Δ +${delta.added}/~${delta.modified}/-${delta.removed})',
          );
        }
      } else {
        changedDetails.add(
          '${obj.technicalName} (+ nouveau · ${obj.totalAttributeCount} attr.)',
        );
      }
    }

    for (final prevObj in previousObjects) {
      if (removeIds.contains(prevObj.id) && !mergedIds.contains(prevObj.id)) {
        changedDetails.add('${prevObj.technicalName} (- supprimé)');
      }
    }

    final effectiveDetails = changedDetails.isNotEmpty
        ? changedDetails
        : unchangedDetails;
    if (effectiveDetails.isEmpty) {
      return '${merged.length} objet(s) métier(s)';
    }

    final shown = effectiveDetails.length <= maxDetailedSummaryObjects
        ? effectiveDetails
        : effectiveDetails.sublist(0, maxDetailedSummaryObjects);
    final extraCount = effectiveDetails.length - shown.length;
    final detailsText = extraCount > 0
        ? '${shown.join(', ')}, +$extraCount autre(s)'
        : shown.join(', ');
    return '${merged.length} objet(s) métier(s) : $detailsText';
  }

  static ({int added, int modified, int removed})
  _computeRecursiveAttributeDelta(
    List<BusinessAttribute> beforeAttrs,
    List<BusinessAttribute> afterAttrs, {
    required bool compareDescriptions,
  }) {
    var added = 0;
    var modified = 0;
    var removed = 0;

    final beforeByName = <String, BusinessAttribute>{
      for (final a in beforeAttrs) a.name.trim().toLowerCase(): a,
    };
    final afterByName = <String, BusinessAttribute>{
      for (final a in afterAttrs) a.name.trim().toLowerCase(): a,
    };

    for (final afterAttr in afterAttrs) {
      final key = afterAttr.name.trim().toLowerCase();
      final beforeAttr = beforeByName[key];
      if (beforeAttr == null) {
        added += afterAttr.totalAttributeCount;
      } else {
        if (_isShallowAttributeModified(
          beforeAttr,
          afterAttr,
          compareDescriptions: compareDescriptions,
        )) {
          modified++;
        }
        if (beforeAttr.children.isNotEmpty || afterAttr.children.isNotEmpty) {
          final childDelta = _computeRecursiveAttributeDelta(
            beforeAttr.children,
            afterAttr.children,
            compareDescriptions: compareDescriptions,
          );
          added += childDelta.added;
          modified += childDelta.modified;
          removed += childDelta.removed;
        }
      }
    }

    for (final beforeAttr in beforeAttrs) {
      final key = beforeAttr.name.trim().toLowerCase();
      if (!afterByName.containsKey(key)) {
        removed += beforeAttr.totalAttributeCount;
      }
    }

    return (added: added, modified: modified, removed: removed);
  }

  static bool _isShallowAttributeModified(
    BusinessAttribute before,
    BusinessAttribute after, {
    required bool compareDescriptions,
  }) {
    if (before.type != after.type ||
        before.required != after.required ||
        before.nullable != after.nullable ||
        before.unique != after.unique ||
        before.isArray != after.isArray ||
        before.estimatedMaxRows != after.estimatedMaxRows ||
        (before.defaultValue ?? '') != (after.defaultValue ?? '') ||
        !listEquals(before.enumValues, after.enumValues) ||
        before.referenceObjectId.trim() != after.referenceObjectId.trim() ||
        before.valueObjectId.trim() != after.valueObjectId.trim() ||
        before.constraints.trim() != after.constraints.trim() ||
        before.schemaConstraints != after.schemaConstraints) {
      return true;
    }
    if (compareDescriptions &&
        before.description.trim() != after.description.trim()) {
      return true;
    }
    return false;
  }
}
