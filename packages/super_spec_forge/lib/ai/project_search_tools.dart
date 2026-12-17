/// Implémentations des outils IA dédiés à la recherche, l'exploration multi-projets,
/// le filtrage en direct et l'ouverture de projets du workspace
/// ([ProjectSearchToolExecutor]).
library;

import 'package:super_container_layout/super_container_layout.dart';

import '../models/business_object_spec.dart';
import '../models/domain_catalog.dart';
import '../models/hybrid_search_models.dart';
import '../models/project_search_filters.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../services/spec_project_store.dart';

/// Exécute les 5 outils IA de la page « Recherche de projet ».
abstract final class ProjectSearchToolExecutor {
  /// Tous les périmètres d'artefacts inspectables dans [executeSearchAcrossProjects].
  static const Set<String> allSearchScopes = <String>{
    'metadata',
    'initiatives',
    'vision',
    'lexicon',
    'requirements',
    'eventStorming',
    'impactAnalysis',
    'businessObjects',
    'exampleMapping',
    'businessRules',
    'ux',
    'qa',
    'cost',
    'audit',
  };

  /// Exécute l'outil `list_workspace_projects`.
  static VibeToolResult executeListWorkspaceProjects({
    required VibeToolCall call,
    required List<SpecProjectSummary> projects,
    required DomainCatalog catalog,
    required SpecForgeProject? activeProject,
    required ProjectSearchFilterState currentFilters,
    required DateTime now,
  }) {
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final impactedByProject =
        ProjectSearchEngine.resolveImpactedDomainsByProject(
          projects: projects,
          catalog: catalog,
          activeProject: activeProject,
        );

    final domainCounts = <String, int>{
      for (final d in catalog.domains) d.id: 0,
    };
    var unassignedDomainCount = 0;
    for (final p in projects) {
      final domIds = impactedByProject[p.id] ?? const <String>{};
      if (domIds.isEmpty) {
        unassignedDomainCount++;
      } else {
        for (final id in domIds) {
          domainCounts[id] = (domainCounts[id] ?? 0) + 1;
        }
      }
    }

    final warnings = <String>[];
    final effectiveFilters = _buildFilterStateFromArgs(
      args: call.arguments,
      base: ProjectSearchFilterState.initial,
      catalog: catalog,
      projects: projects,
      warnings: warnings,
    );

    final filtered = ProjectSearchEngine.filterAndSort(
      projects: projects,
      filters: effectiveFilters,
      catalog: catalog,
      activeProject: activeProject,
      precomputedImpactedByProject: impactedByProject,
      now: now,
    );

    final rawLimit = call.arguments['limit'];
    final limit = rawLimit is num ? rawLimit.toInt().clamp(1, 200) : 50;
    final returned = filtered.take(limit).toList();

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'today': _formatIsoDate(now),
        'totalCount': projects.length,
        'matchedCount': filtered.length,
        'returnedCount': returned.length,
        'activeProjectId': activeProject?.id,
        'activeFilters': currentFilters.toJson(),
        'availableDomains': <Object?>[
          for (final d in catalog.domains)
            <String, Object?>{
              'id': d.id,
              'domainCode': d.domainCode,
              'name': d.name,
              'projectCount': domainCounts[d.id] ?? 0,
            },
        ],
        'unassignedDomainProjectCount': unassignedDomainCount,
        if (warnings.isNotEmpty) 'warnings': warnings,
        'projects': <Object?>[
          for (final p in returned)
            _projectSummaryToToolJson(
              p,
              impactedDomainIds: impactedByProject[p.id] ?? const <String>{},
              domainById: domainById,
              isActive: activeProject?.id == p.id,
            ),
        ],
      },
    );
  }

  /// Exécute l'outil `search_across_projects` (recherche hybride FTS5 + vecteurs
  /// prioritaire avec repli automatique sur scan complet des projets du workspace).
  static Future<VibeToolResult> executeSearchAcrossProjects({
    required VibeToolCall call,
    required List<SpecProjectSummary> projects,
    required DomainCatalog catalog,
    required SpecForgeProject? activeProject,
    required Future<SpecForgeProject?> Function(String projectId) loadProject,
    Future<HybridSearchResponse> Function(HybridSearchQuery query)? hybridSearch,
  }) async {
    final rawQuery = (call.arguments['query'] as String?)?.trim() ?? '';
    final rawKeywords = _stringList(call.arguments['keywords']);
    final matchAllKeywords = call.arguments['matchAllKeywords'] == true;
    final rawScopes = _stringList(call.arguments['scopes']);
    final rawProjectIds = _stringList(call.arguments['projectIds']);
    final rawMode = (call.arguments['mode'] as String?)?.trim();
    final rawMax = call.arguments['maxMatchesPerProject'];
    final maxMatchesPerProject = rawMax is num
        ? rawMax.toInt().clamp(1, 25)
        : 8;

    final searchTerms = <String>[
      if (rawQuery.isNotEmpty) rawQuery,
      ...rawKeywords,
    ];
    if (searchTerms.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Indique au moins "query" ou "keywords" pour lancer une recherche multi-projets.',
      );
    }

    final normalizedNeedles = <({String raw, String folded})>[
      for (final term in searchTerms)
        if (term.trim().isNotEmpty)
          (raw: term.trim(), folded: _fold(term.trim())),
    ];
    final effectiveScopes = _resolveScopes(rawScopes);

    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final impactedByProject =
        ProjectSearchEngine.resolveImpactedDomainsByProject(
          projects: projects,
          catalog: catalog,
          activeProject: activeProject,
        );

    final allowedProjectIds = rawProjectIds.isEmpty
        ? null
        : _resolveProjectIds(rawProjectIds, projects);
    final candidateSummaries = allowedProjectIds == null
        ? projects
        : projects.where((p) => allowedProjectIds.contains(p.id)).toList();

    // Passe rapide hybride (SQLite FTS5 + vecteurs RRF) si disponible et non restreinte à matchAllKeywords strict.
    if (hybridSearch != null && !matchAllKeywords) {
      final summaryById = <String, SpecProjectSummary>{
        for (final s in candidateSummaries) s.id: s,
      };
      final hybridScopes = <String>{
        ...effectiveScopes,
        if (rawScopes.isEmpty) 'briefs',
      };
      final hybridResponse = await hybridSearch(
        HybridSearchQuery(
          query: searchTerms.join(' '),
          scopes: hybridScopes,
          projectIds: allowedProjectIds ?? const <String>{},
          mode: HybridSearchMode.fromId(rawMode),
          limit: (candidateSummaries.length * maxMatchesPerProject).clamp(
            24,
            160,
          ),
          minScore: 18.0,
        ),
      );
      if (hybridResponse.hits.isNotEmpty) {
        final grouped = <String, List<HybridSearchHit>>{};
        for (final hit in hybridResponse.hits) {
          if (hit.projectId.isEmpty) continue;
          if (!summaryById.containsKey(hit.projectId)) continue;
          grouped
              .putIfAbsent(hit.projectId, () => <HybridSearchHit>[])
              .add(hit);
        }
        if (grouped.isNotEmpty) {
          final hybridMatches = <Map<String, Object?>>[];
          var totalHits = 0;
          for (final entry in grouped.entries) {
            final summary = summaryById[entry.key]!;
            final domainIds = impactedByProject[summary.id] ?? const <String>{};
            final hits = entry.value;
            totalHits += hits.length;
            final topScore = hits.first.score;
            hybridMatches.add(<String, Object?>{
              'projectId': summary.id,
              'projectName': summary.name,
              'isActive': activeProject?.id == summary.id,
              'currentStage': summary.currentStage.name,
              'currentStageTitle': summary.currentStage.title,
              'updatedAt': summary.updatedAt.toUtc().toIso8601String(),
              'impactedDomains': <Object?>[
                for (final id in domainIds)
                  if (domainById[id] != null)
                    <String, Object?>{
                      'id': id,
                      'domainCode': domainById[id]!.domainCode,
                      'name': domainById[id]!.name,
                    },
              ],
              'hitCount': hits.length,
              'topScore': double.parse(topScore.toStringAsFixed(1)),
              'snippets': <Object?>[
                for (final h in hits.take(maxMatchesPerProject))
                  <String, Object?>{
                    'scope': h.scope,
                    'entityKind': h.entityKind.id,
                    if (h.featureName.isNotEmpty) 'feature': h.featureName,
                    if (h.code.isNotEmpty) 'codeOrId': h.code,
                    if (h.title.isNotEmpty) 'title': h.title,
                    'matchKind': h.matchKind.id,
                    'score': double.parse(h.score.toStringAsFixed(1)),
                    'excerpt': h.snippet,
                  },
              ],
            });
          }
          hybridMatches.sort((a, b) {
            final sc = (b['topScore'] as num).compareTo(a['topScore'] as num);
            if (sc != 0) return sc;
            return (b['hitCount'] as int).compareTo(a['hitCount'] as int);
          });
          return VibeToolResult(
            callId: call.id,
            name: call.name,
            data: <String, Object?>{
              'query': rawQuery,
              if (rawKeywords.isNotEmpty) 'keywords': rawKeywords,
              'searchEngine': 'sqlite_hybrid',
              'effectiveMode': hybridResponse.effectiveMode.id,
              'usedVectors': hybridResponse.usedVectors,
              'durationMs': hybridResponse.durationMs,
              'scopes': hybridScopes.toList(),
              'scannedProjectCount': candidateSummaries.length,
              'matchedProjectCount': hybridMatches.length,
              'totalHitCount': totalHits,
              'matchedProjectIds': <String>[
                for (final m in hybridMatches) m['projectId'] as String,
              ],
              'matches': hybridMatches,
            },
          );
        }
      }
    }

    final loadedById = <String, SpecForgeProject?>{};
    for (final summary in candidateSummaries) {
      loadedById[summary.id] = activeProject?.id == summary.id
          ? activeProject
          : await loadProject(summary.id);
    }

    ({List<Map<String, Object?>> matches, int totalHitCount}) runPass({
      required List<({String raw, String folded})> needles,
      required bool requireAll,
    }) {
      final passMatches = <Map<String, Object?>>[];
      var passHits = 0;

      for (final summary in candidateSummaries) {
        final loaded = loadedById[summary.id];
        final domainIds = impactedByProject[summary.id] ?? const <String>{};
        final snippets = <Map<String, Object?>>[];
        final matchedTermsInProject = <String>{};
        var projectHits = 0;

        void probe({
          required String scope,
          required String featureName,
          required String codeOrId,
          required String title,
          required String content,
        }) {
          if (!effectiveScopes.contains(scope)) return;
          final combined = [
            codeOrId,
            title,
            content,
          ].where((s) => s.trim().isNotEmpty).join(' — ');
          if (combined.isEmpty) return;
          final foldedCombined = _fold(combined);
          final hitTerms = <String>[];
          for (final needle in needles) {
            if (foldedCombined.contains(needle.folded)) {
              hitTerms.add(needle.raw);
            }
          }
          if (hitTerms.isEmpty) return;
          matchedTermsInProject.addAll(hitTerms);
          projectHits++;
          if (snippets.length < maxMatchesPerProject) {
            snippets.add(<String, Object?>{
              'scope': scope,
              if (featureName.isNotEmpty) 'feature': featureName,
              if (codeOrId.isNotEmpty) 'codeOrId': codeOrId,
              if (title.isNotEmpty) 'title': title,
              'matchedTerms': hitTerms,
              'excerpt': _buildExcerpt(combined, hitTerms.first),
            });
          }
        }

        // 1. Métadonnées & domaines impactés
        if (effectiveScopes.contains('metadata')) {
          final domNames = [
            for (final id in domainIds)
              if (domainById[id] != null)
                '${domainById[id]!.name} (${domainById[id]!.domainCode})',
          ].join(', ');
          probe(
            scope: 'metadata',
            featureName: '',
            codeOrId: summary.id,
            title: summary.name,
            content: [
              summary.initialIdea,
              summary.activeFeatureName,
              if (domNames.isNotEmpty) 'Domaines impactés : $domNames',
            ].where((s) => s.trim().isNotEmpty).join(' | '),
          );
        }

        if (loaded != null) {
          // 2. Lexique projet
          if (effectiveScopes.contains('lexicon')) {
            for (final term in loaded.lexicon.terms) {
              probe(
                scope: 'lexicon',
                featureName: '',
                codeOrId: term.id,
                title: term.term,
                content: [
                  term.definition,
                  if (term.synonyms.isNotEmpty)
                    'Synonymes : ${term.synonyms.join(', ')}',
                ].where((s) => s.trim().isNotEmpty).join(' | '),
              );
            }
          }

          // 2b. Audit projet 360° & décision Go/No-Go
          if (effectiveScopes.contains('audit')) {
            final audit = loaded.projectAudit;
            if (audit.decisionSummary.trim().isNotEmpty ||
                audit.aiFindings.isNotEmpty) {
              probe(
                scope: 'audit',
                featureName: '',
                codeOrId: audit.decision.name,
                title: 'Audit projet (${audit.decision.label})',
                content: [
                  audit.decisionSummary,
                  audit.reviewerName,
                ].where((s) => s.trim().isNotEmpty).join(' | '),
              );
              for (final finding in audit.aiFindings) {
                probe(
                  scope: 'audit',
                  featureName: finding.featureName,
                  codeOrId: finding.code.isNotEmpty ? finding.code : finding.id,
                  title: finding.title,
                  content: [
                    finding.category.label,
                    finding.description,
                    finding.suggestion,
                  ].where((s) => s.trim().isNotEmpty).join(' | '),
                );
              }
            }
          }

          // 3. Initiatives & Features
          for (final initiative in loaded.initiatives) {
            if (effectiveScopes.contains('initiatives')) {
              probe(
                scope: 'initiatives',
                featureName: '',
                codeOrId: initiative.code.isNotEmpty
                    ? initiative.code
                    : initiative.id,
                title: initiative.name,
                content: [
                  initiative.description,
                  initiative.owner,
                  initiative.targetTimeframe,
                ].where((s) => s.trim().isNotEmpty).join(' | '),
              );
            }

            for (final feature in initiative.features) {
              final featLabel = feature.displayLabel;
              if (effectiveScopes.contains('initiatives')) {
                probe(
                  scope: 'initiatives',
                  featureName: featLabel,
                  codeOrId: feature.code.isNotEmpty ? feature.code : feature.id,
                  title: feature.name,
                  content: [
                    feature.description,
                    feature.targetRelease,
                    feature.status.label,
                  ].where((s) => s.trim().isNotEmpty).join(' | '),
                );
              }

              // Vision / Cadrage
              if (effectiveScopes.contains('vision')) {
                final v = feature.vision;
                probe(
                  scope: 'vision',
                  featureName: featLabel,
                  codeOrId: 'vision',
                  title: 'Cadrage & Vision',
                  content: [
                    v.ideaSummary,
                    v.problemStatement,
                    v.valueProposition,
                    ...v.objectives,
                    ...v.constraints,
                    ...v.outOfScope,
                    for (final p in v.personas)
                      '${p.name} (${p.role}) ${p.goals.join(' ')} ${p.painPoints.join(' ')}',
                  ].where((s) => s.trim().isNotEmpty).join(' | '),
                );
              }

              // Cahier des charges (modules, EXF, capacités fonctionnelles, ENF)
              if (effectiveScopes.contains('requirements')) {
                final cdc = feature.cahierDesCharges;
                for (final mod in cdc.modules) {
                  probe(
                    scope: 'requirements',
                    featureName: featLabel,
                    codeOrId: mod.id,
                    title: 'Module ${mod.name}',
                    content: mod.description,
                  );
                }
                for (final req in cdc.functionalRequirements) {
                  probe(
                    scope: 'requirements',
                    featureName: featLabel,
                    codeOrId: req.code.isNotEmpty ? req.code : req.id,
                    title: req.title,
                    content: [
                      req.description,
                      ...req.acceptanceCriteria,
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
                for (final uc in cdc.useCases) {
                  probe(
                    scope: 'requirements',
                    featureName: featLabel,
                    codeOrId: uc.id,
                    title: uc.title,
                    content: [
                      ...uc.preconditions,
                      ...uc.mainFlow,
                      ...uc.alternativeFlows,
                      ...uc.postconditions,
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
                for (final nfr in cdc.nonFunctionalRequirements) {
                  probe(
                    scope: 'requirements',
                    featureName: featLabel,
                    codeOrId: nfr.code.isNotEmpty ? nfr.code : nfr.id,
                    title: '${nfr.category.label} · ${nfr.title}',
                    content: [
                      nfr.description,
                      nfr.targetMetric,
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
              }

              // Event Storming
              if (effectiveScopes.contains('eventStorming')) {
                for (final doc in feature.eventStorming.documents) {
                  final parts = <String>[
                    doc.meta.domain,
                    doc.meta.boundedContext,
                    for (final a in doc.catalog.actors) '${a.id} ${a.name}',
                    for (final a in doc.catalog.aggregates) '${a.id} ${a.name}',
                    for (final e in doc.catalog.externalSystems)
                      '${e.id} ${e.name}',
                    for (final step in doc.flow)
                      '${step.command} ${step.actor} ${step.aggregate} ${step.externalSystem} '
                          '${step.domainEvent ?? ''} ${step.policy ?? ''} ${step.readModel ?? ''} '
                          '${step.outcomes.map((o) => '${o.condition} ${o.domainEvent}').join(' ')}',
                    for (final step in doc.flow)
                      for (final hs in step.hotspots) '${hs.id} ${hs.question}',
                  ];
                  probe(
                    scope: 'eventStorming',
                    featureName: featLabel,
                    codeOrId: doc.id,
                    title: doc.meta.boundedContext.isNotEmpty
                        ? doc.meta.boundedContext
                        : doc.meta.domain,
                    content: parts.where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
              }

              // Analyse d'impact
              if (effectiveScopes.contains('impactAnalysis')) {
                for (final finding in feature.impactAnalysis.findings) {
                  probe(
                    scope: 'impactAnalysis',
                    featureName: featLabel,
                    codeOrId: finding.code.isNotEmpty
                        ? finding.code
                        : finding.id,
                    title:
                        '${finding.targetKind.label} ${finding.targetName} (${finding.targetDomainName})',
                    content: [
                      finding.targetCode,
                      finding.rationale,
                      finding.proposedChanges,
                      ...finding.matchedTerms,
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
                for (final sim in feature.impactAnalysis.similarities) {
                  probe(
                    scope: 'impactAnalysis',
                    featureName: featLabel,
                    codeOrId: sim.code.isNotEmpty ? sim.code : sim.id,
                    title: sim.title,
                    content: [
                      sim.category.label,
                      sim.sourceLabel,
                      sim.similarityDescription,
                      sim.designRecommendation,
                      sim.tradeoffs,
                      ...sim.reusableElements,
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
              }

              // Objets métiers & attributs (récursif)
              if (effectiveScopes.contains('businessObjects')) {
                for (final obj in feature.businessObjects) {
                  final attrSummary = _flattenAttributesForSearch(
                    obj.attributes,
                  );
                  probe(
                    scope: 'businessObjects',
                    featureName: featLabel,
                    codeOrId: obj.technicalName.isNotEmpty
                        ? obj.technicalName
                        : obj.id,
                    title: obj.name,
                    content: [
                      obj.description,
                      if (obj.lifecycleStates.isNotEmpty)
                        'États : ${obj.lifecycleStates.join(', ')}',
                      if (attrSummary.isNotEmpty) 'Attributs : $attrSummary',
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
              }

              // Example Mapping
              if (effectiveScopes.contains('exampleMapping')) {
                for (final story in feature.exampleMappings) {
                  probe(
                    scope: 'exampleMapping',
                    featureName: featLabel,
                    codeOrId: story.code.isNotEmpty ? story.code : story.id,
                    title: story.title,
                    content: [
                      story.description,
                      for (final r in story.rules)
                        '${r.title} ${r.description} ${r.examples.map((e) => '${e.title} ${e.given} ${e.when} ${e.then}').join(' ')}',
                      for (final q in story.questions)
                        '${q.question} ${q.answer}',
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
              }

              // Règles de gestion RG-xxx
              if (effectiveScopes.contains('businessRules')) {
                for (final rule in feature.businessRules) {
                  probe(
                    scope: 'businessRules',
                    featureName: featLabel,
                    codeOrId: rule.code.isNotEmpty ? rule.code : rule.id,
                    title: rule.title,
                    content: [
                      rule.description,
                      rule.trigger,
                      rule.condition,
                      rule.effect,
                      rule.errorMessage,
                      rule.detailedSpec,
                      ...rule.targetAttributes,
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
              }

              // UX (parcours & écrans)
              if (effectiveScopes.contains('ux')) {
                for (final journey in feature.uxSpec.journeys) {
                  probe(
                    scope: 'ux',
                    featureName: featLabel,
                    codeOrId: journey.code.isNotEmpty
                        ? journey.code
                        : journey.id,
                    title: journey.name,
                    content: [
                      journey.trigger,
                      journey.goal,
                      for (final s in journey.steps)
                        '${s.title} ${s.actorAction} ${s.systemResponse}',
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
                for (final screen in feature.uxSpec.screens) {
                  probe(
                    scope: 'ux',
                    featureName: featLabel,
                    codeOrId: screen.code.isNotEmpty ? screen.code : screen.id,
                    title: screen.name,
                    content: [
                      screen.purpose,
                      screen.pattern.label,
                      for (final z in screen.zones)
                        for (final slot in z.slots)
                          '${slot.title} ${slot.summary} ${slot.attributeNames.join(' ')}',
                      for (final a in screen.actions)
                        '${a.label} ${a.confirmationMessage}',
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
              }

              // QA (fixtures, Gherkin, TDD)
              if (effectiveScopes.contains('qa')) {
                for (final fix in feature.qaSpec.fixtures) {
                  probe(
                    scope: 'qa',
                    featureName: featLabel,
                    codeOrId: fix.code.isNotEmpty ? fix.code : fix.id,
                    title: fix.name,
                    content: [
                      fix.description,
                      fix.expectedErrorHint,
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
                for (final gf in feature.qaSpec.features) {
                  probe(
                    scope: 'qa',
                    featureName: featLabel,
                    codeOrId: gf.code.isNotEmpty ? gf.code : gf.id,
                    title: gf.title,
                    content: [
                      gf.narrative,
                      ...gf.tags,
                      for (final sc in gf.scenarios)
                        '${sc.code} ${sc.title} ${sc.steps.map((st) => st.text).join(' ')}',
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
                for (final suite in feature.qaSpec.tddSuites) {
                  probe(
                    scope: 'qa',
                    featureName: featLabel,
                    codeOrId: suite.code.isNotEmpty ? suite.code : suite.id,
                    title: suite.name,
                    content: [
                      suite.description,
                      for (final tc in suite.cases)
                        '${tc.code} ${tc.title} ${tc.assertExpected} ${tc.expectedErrorMessage}',
                    ].where((s) => s.trim().isNotEmpty).join(' | '),
                  );
                }
              }

              // FinOps & Chiffrage IT
              if (effectiveScopes.contains('cost')) {
                for (final wbs in feature.costSpec.wbsItems) {
                  probe(
                    scope: 'cost',
                    featureName: featLabel,
                    codeOrId: wbs.code.isNotEmpty ? wbs.code : wbs.id,
                    title: wbs.title,
                    content: '${wbs.discipline.label} ${wbs.description}',
                  );
                }
                for (final run in feature.costSpec.runItems) {
                  probe(
                    scope: 'cost',
                    featureName: featLabel,
                    codeOrId: run.code.isNotEmpty ? run.code : run.id,
                    title: run.name,
                    content: '${run.category.label} ${run.description}',
                  );
                }
                for (final risk in feature.costSpec.riskItems) {
                  probe(
                    scope: 'cost',
                    featureName: featLabel,
                    codeOrId: risk.code.isNotEmpty ? risk.code : risk.id,
                    title: risk.title,
                    content: '${risk.description} ${risk.mitigation}',
                  );
                }
              }
            }
          }
        }

        if (projectHits == 0) continue;
        if (requireAll && matchedTermsInProject.length < needles.length) {
          continue;
        }

        passHits += projectHits;
        passMatches.add(<String, Object?>{
          'projectId': summary.id,
          'projectName': summary.name,
          'isActive': activeProject?.id == summary.id,
          'currentStage': summary.currentStage.name,
          'currentStageTitle': summary.currentStage.title,
          'updatedAt': summary.updatedAt.toUtc().toIso8601String(),
          'impactedDomains': <Object?>[
            for (final id in domainIds)
              if (domainById[id] != null)
                <String, Object?>{
                  'id': id,
                  'domainCode': domainById[id]!.domainCode,
                  'name': domainById[id]!.name,
                },
          ],
          'hitCount': projectHits,
          'matchedTerms': matchedTermsInProject.toList(),
          'snippets': snippets,
        });
      }

      passMatches.sort((a, b) {
        final hitCmp = (b['hitCount'] as int).compareTo(a['hitCount'] as int);
        if (hitCmp != 0) return hitCmp;
        return (b['updatedAt'] as String).compareTo(a['updatedAt'] as String);
      });
      return (matches: passMatches, totalHitCount: passHits);
    }

    var outcome = runPass(
      needles: normalizedNeedles,
      requireAll: matchAllKeywords,
    );
    var fallbackTokenizedMatch = false;
    if (outcome.matches.isEmpty &&
        rawQuery.isNotEmpty &&
        rawKeywords.isEmpty) {
      final tokens = rawQuery
          .split(RegExp(r'\s+'))
          .map((t) => t.trim())
          .where((t) => t.length >= 3)
          .toSet()
          .toList();
      if (tokens.length >= 2) {
        final tokenNeedles = [
          for (final t in tokens) (raw: t, folded: _fold(t)),
        ];
        final retry = runPass(needles: tokenNeedles, requireAll: true);
        if (retry.matches.isNotEmpty) {
          outcome = retry;
          fallbackTokenizedMatch = true;
        }
      }
    }

    final matches = outcome.matches;
    final totalHitCount = outcome.totalHitCount;

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'query': rawQuery,
        if (rawKeywords.isNotEmpty) 'keywords': rawKeywords,
        'matchAllKeywords': matchAllKeywords,
        if (fallbackTokenizedMatch) 'fallbackTokenizedMatch': true,
        'scopes': effectiveScopes.toList(),
        'searchedProjectCount': candidateSummaries.length,
        'matchedProjectCount': matches.length,
        'totalHitCount': totalHitCount,
        'matchedProjectIds': [for (final m in matches) m['projectId']],
        'matches': matches,
      },
    );
  }

  /// Exécute l'outil `inspect_workspace_project` (inspection en profondeur d'un
  /// projet du workspace, actif ou non, sans modifier le projet courant).
  static Future<VibeToolResult> executeInspectWorkspaceProject({
    required VibeToolCall call,
    required List<SpecProjectSummary> projects,
    required DomainCatalog catalog,
    required SpecForgeProject? activeProject,
    required Future<SpecForgeProject?> Function(String projectId) loadProject,
  }) async {
    final targetQuery =
        (call.arguments['projectIdOrName'] as String?)?.trim() ?? '';
    if (targetQuery.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le paramètre "projectIdOrName" est obligatoire.',
      );
    }

    final summary = _resolveSingleProject(targetQuery, projects);
    if (summary == null) {
      final available = projects
          .take(20)
          .map((p) => '${p.name} (${p.id})')
          .join(', ');
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Projet introuvable pour "$targetQuery". '
            '${available.isEmpty ? 'Aucun projet dans le workspace.' : 'Disponibles : $available.'}',
      );
    }

    final loaded = activeProject?.id == summary.id
        ? activeProject
        : await loadProject(summary.id);
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final impactedByProject =
        ProjectSearchEngine.resolveImpactedDomainsByProject(
          projects: [summary],
          catalog: catalog,
          activeProject: loaded,
        );
    final domainIds = impactedByProject[summary.id] ?? const <String>{};

    if (loaded == null) {
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'loadedFromDisk': false,
          'project': _projectSummaryToToolJson(
            summary,
            impactedDomainIds: domainIds,
            domainById: domainById,
            isActive: activeProject?.id == summary.id,
          ),
        },
      );
    }

    final rawSections = _stringList(call.arguments['sections']);
    final sections = rawSections.isEmpty
        ? const <String>{
            'overview',
            'initiatives',
            'vision',
            'lexicon',
            'requirements',
            'eventStorming',
            'impactAnalysis',
            'businessObjects',
            'businessRules',
            'ux',
            'qa',
            'cost',
          }
        : rawSections.toSet();
    final featureFilter =
        (call.arguments['featureIdOrName'] as String?)?.trim() ?? '';
    final featuresToInspect = featureFilter.isEmpty
        ? loaded.allFeatures
        : loaded.allFeatures.where((f) {
            final needle = _fold(featureFilter);
            return f.id.toLowerCase() == featureFilter.toLowerCase() ||
                _fold(f.code) == needle ||
                _fold(f.name).contains(needle) ||
                _fold(f.displayLabel).contains(needle);
          }).toList();

    final featureDetails = <Map<String, Object?>>[
      for (final f in featuresToInspect)
        <String, Object?>{
          'id': f.id,
          'code': f.code,
          'name': f.name,
          'description': f.description,
          'status': f.status.name,
          'statusLabel': f.status.label,
          'priority': f.priority.name,
          'currentStage': f.currentStage.name,
          'currentStageTitle': f.currentStage.title,
          if (sections.contains('vision'))
            'vision': <String, Object?>{
              'ideaSummary': f.vision.ideaSummary,
              'problemStatement': f.vision.problemStatement,
              'valueProposition': f.vision.valueProposition,
              'objectives': f.vision.objectives,
              'personas': [for (final p in f.vision.personas) p.name],
              'constraints': f.vision.constraints,
              'outOfScope': f.vision.outOfScope,
            },
          if (sections.contains('requirements'))
            'requirements': <String, Object?>{
              'modules': [for (final m in f.cahierDesCharges.modules) m.name],
              'functionalRequirements': [
                for (final r in f.cahierDesCharges.functionalRequirements.take(
                  25,
                ))
                  '${r.code} (${r.priority.code}) : ${r.title}',
              ],
              'useCases': [
                for (final uc in f.cahierDesCharges.useCases.take(20)) uc.title,
              ],
              'nonFunctionalRequirements': [
                for (final nfr
                    in f.cahierDesCharges.nonFunctionalRequirements.take(15))
                  '${nfr.code} (${nfr.category.label}) : ${nfr.title}',
              ],
            },
          if (sections.contains('eventStorming'))
            'eventStorming': [
              for (final doc in f.eventStorming.documents)
                <String, Object?>{
                  'id': doc.id,
                  'domain': doc.meta.domain,
                  'boundedContext': doc.meta.boundedContext,
                  'stepCount': doc.flow.length,
                  'aggregates': [
                    for (final a in doc.catalog.aggregates) a.name,
                  ],
                  'externalSystems': [
                    for (final e in doc.catalog.externalSystems) e.name,
                  ],
                },
            ],
          if (sections.contains('impactAnalysis'))
            'impactAnalysis': <String, Object?>{
              'findings': [
                for (final finding in f.impactAnalysis.findings.take(25))
                  <String, Object?>{
                    'code': finding.code,
                    'targetKind': finding.targetKind.name,
                    'targetName': finding.targetName,
                    'targetDomainName': finding.targetDomainName,
                    'impactLevel': finding.impactLevel.name,
                    'actionType': finding.actionType.name,
                    'status': finding.status.name,
                  },
              ],
              'similarities': [
                for (final sim in f.impactAnalysis.similarities.take(15))
                  '${sim.code} (${sim.category.label}) : ${sim.title}',
              ],
            },
          if (sections.contains('businessObjects'))
            'businessObjects': [
              for (final obj in f.businessObjects.take(30))
                <String, Object?>{
                  'id': obj.id,
                  'name': obj.name,
                  'technicalName': obj.technicalName,
                  'description': obj.description,
                  'attributeCount': obj.totalAttributeCount,
                  'attributes': [
                    for (final a in obj.attributes.take(15))
                      '${a.name}:${a.type.dslKeyword}',
                  ],
                  if (obj.lifecycleStates.isNotEmpty)
                    'lifecycleStates': obj.lifecycleStates,
                },
            ],
          if (sections.contains('exampleMapping'))
            'exampleMapping': [
              for (final s in f.exampleMappings.take(20))
                <String, Object?>{
                  'code': s.code,
                  'title': s.title,
                  'ruleCount': s.rules.length,
                  'openQuestionCount': s.questions
                      .where((q) => !q.resolved)
                      .length,
                },
            ],
          if (sections.contains('businessRules'))
            'businessRules': [
              for (final r in f.businessRules.take(30))
                <String, Object?>{
                  'code': r.code,
                  'title': r.title,
                  'category': r.category.name,
                  'priority': r.priority.name,
                  'description': r.description,
                },
            ],
          if (sections.contains('ux'))
            'ux': <String, Object?>{
              'journeys': [
                for (final j in f.uxSpec.journeys.take(20))
                  '${j.code} : ${j.name}',
              ],
              'screens': [
                for (final s in f.uxSpec.screens.take(20))
                  '${s.code} (${s.pattern.label}) : ${s.name}',
              ],
            },
          if (sections.contains('qa'))
            'qa': <String, Object?>{
              'fixtureCount': f.qaSpec.fixtures.length,
              'gherkinFeatures': [
                for (final gf in f.qaSpec.features.take(20))
                  '${gf.code} : ${gf.title} (${gf.scenarios.length} sc.)',
              ],
              'tddSuites': [
                for (final ts in f.qaSpec.tddSuites.take(20))
                  '${ts.code} : ${ts.name} (${ts.cases.length} cas)',
              ],
            },
          if (sections.contains('cost'))
            'cost': <String, Object?>{
              'wbsItemCount': f.costSpec.wbsItems.length,
              'runItemCount': f.costSpec.runItems.length,
              'riskCount': f.costSpec.riskItems.length,
              'wbsItems': [
                for (final w in f.costSpec.wbsItems.take(20))
                  '${w.code} (${w.discipline.label}) : ${w.title}',
              ],
              'runItems': [
                for (final r in f.costSpec.runItems.take(15))
                  '${r.code} : ${r.name}',
              ],
            },
        },
    ];

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'loadedFromDisk': true,
        'project': <String, Object?>{
          ..._projectSummaryToToolJson(
            summary,
            impactedDomainIds: domainIds,
            domainById: domainById,
            isActive: activeProject?.id == summary.id,
          ),
          'featureCount': loaded.allFeatures.length,
          if (sections.contains('initiatives'))
            'initiatives': [
              for (final init in loaded.initiatives)
                <String, Object?>{
                  'id': init.id,
                  'code': init.code,
                  'name': init.name,
                  'status': init.status.name,
                  'featureIds': [for (final f in init.features) f.id],
                },
            ],
          if (sections.contains('lexicon'))
            'lexiconTerms': [
              for (final t in loaded.lexicon.terms.take(40))
                <String, Object?>{
                  'term': t.term,
                  'definition': t.definition,
                  if (t.synonyms.isNotEmpty) 'synonyms': t.synonyms,
                },
            ],
          if (sections.contains('audit') ||
              loaded.projectAudit.aiFindings.isNotEmpty ||
              loaded.projectAudit.decisionSummary.trim().isNotEmpty)
            'projectAudit': <String, Object?>{
              'decision': loaded.projectAudit.decision.name,
              'decisionLabel': loaded.projectAudit.decision.label,
              if (loaded.projectAudit.decisionSummary.trim().isNotEmpty)
                'decisionSummary': loaded.projectAudit.decisionSummary.trim(),
              'findingCount': loaded.projectAudit.aiFindings.length,
            },
          'features': featureDetails,
        },
      },
    );
  }

  /// Exécute l'outil `apply_project_search_filters` pour piloter en direct
  /// les filtres, le tri et/ou la sélection IA de `ProjectSearchView`.
  static VibeToolResult executeApplyProjectSearchFilters({
    required VibeToolCall call,
    required List<SpecProjectSummary> projects,
    required DomainCatalog catalog,
    required SpecForgeProject? activeProject,
    required ProjectSearchFilterState currentFilters,
    required void Function(ProjectSearchFilterState next) onApplyFilters,
    required DateTime now,
  }) {
    final reset = call.arguments['reset'] == true;
    final base = reset ? ProjectSearchFilterState.initial : currentFilters;
    final warnings = <String>[];

    final nextFilters = _buildFilterStateFromArgs(
      args: call.arguments,
      base: base,
      catalog: catalog,
      projects: projects,
      warnings: warnings,
    );

    onApplyFilters(nextFilters);

    final visible = ProjectSearchEngine.filterAndSort(
      projects: projects,
      filters: nextFilters,
      catalog: catalog,
      activeProject: activeProject,
      now: now,
    );

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'reset': reset,
        'appliedFilters': nextFilters.toJson(),
        'totalCount': projects.length,
        'visibleCount': visible.length,
        'visibleProjects': [
          for (final p in visible.take(30))
            <String, Object?>{'id': p.id, 'name': p.name},
        ],
        if (warnings.isNotEmpty) 'warnings': warnings,
      },
    );
  }

  /// Exécute l'outil `open_workspace_project` pour activer/ouvrir un projet.
  static Future<VibeToolResult> executeOpenWorkspaceProject({
    required VibeToolCall call,
    required List<SpecProjectSummary> projects,
    required Future<bool> Function(String projectId, {String destination})
    onOpenProject,
  }) async {
    final targetQuery =
        (call.arguments['projectIdOrName'] as String?)?.trim() ?? '';
    if (targetQuery.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le paramètre "projectIdOrName" est obligatoire.',
      );
    }

    final target = _resolveSingleProject(targetQuery, projects);
    if (target == null) {
      final available = projects
          .take(20)
          .map((p) => '${p.name} (${p.id})')
          .join(', ');
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Projet introuvable pour "$targetQuery". '
            '${available.isEmpty ? 'Aucun projet dans le workspace.' : 'Disponibles : $available.'}',
      );
    }

    final rawDest = (call.arguments['destination'] as String?)
        ?.trim()
        .toLowerCase();
    final destination = switch (rawDest) {
      'wizard' || 'spec' || 'spec_wizard' => 'wizard',
      'initiatives' || 'features' || 'portfolio' => 'initiatives',
      _ => 'activate',
    };
    final destinationLabel = switch (destination) {
      'wizard' => 'Wizard Spec',
      'initiatives' => 'Initiatives & Features',
      _ => 'Accueil Spec',
    };

    final opened = await onOpenProject(target.id, destination: destination);
    if (!opened) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Impossible d’ouvrir le projet « ${target.name} ».',
      );
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'opened': true,
        'projectId': target.id,
        'projectName': target.name,
        'destination': destination,
        'destinationLabel': destinationLabel,
      },
    );
  }

  /// Exécute l'outil `rename_workspace_project` pour renommer un projet.
  static Future<VibeToolResult> executeRenameWorkspaceProject({
    required VibeToolCall call,
    required List<SpecProjectSummary> projects,
    required SpecForgeProject? activeProject,
    required Future<
      ({
        bool renamed,
        String previousName,
        String newName,
        String projectId,
      })
    >
    Function({String? projectId, required String newName})
    onRenameProject,
  }) async {
    final newName = (call.arguments['newName'] as String?)?.trim() ?? '';
    if (newName.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le paramètre "newName" est obligatoire et ne peut pas être vide.',
      );
    }

    final targetQuery =
        (call.arguments['projectIdOrName'] as String?)?.trim() ?? '';
    String? resolvedId;
    String previousName = '';

    if (targetQuery.isEmpty) {
      if (activeProject == null) {
        final available = projects
            .take(20)
            .map((p) => '${p.name} (${p.id})')
            .join(', ');
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Aucun projet actif : précisez "projectIdOrName". '
              '${available.isEmpty ? 'Aucun projet dans le workspace.' : 'Disponibles : $available.'}',
        );
      }
      resolvedId = activeProject.id;
      previousName = activeProject.name;
    } else {
      if (activeProject != null &&
          (activeProject.id == targetQuery ||
              _fold(activeProject.name) == _fold(targetQuery))) {
        resolvedId = activeProject.id;
        previousName = activeProject.name;
      } else {
        final target = _resolveSingleProject(targetQuery, projects);
        if (target == null) {
          final available = projects
              .take(20)
              .map((p) => '${p.name} (${p.id})')
              .join(', ');
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'Projet introuvable pour "$targetQuery". '
                '${available.isEmpty ? 'Aucun projet dans le workspace.' : 'Disponibles : $available.'}',
          );
        }
        resolvedId = target.id;
        previousName = target.name;
      }
    }

    final outcome = await onRenameProject(
      projectId: resolvedId,
      newName: newName,
    );
    if (!outcome.renamed) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Impossible de renommer le projet en « $newName ».',
      );
    }

    final effectivePrevious = outcome.previousName.isNotEmpty
        ? outcome.previousName
        : previousName;
    final effectiveNew = outcome.newName.isNotEmpty ? outcome.newName : newName;

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'renamed': true,
        'projectId': outcome.projectId.isNotEmpty
            ? outcome.projectId
            : resolvedId,
        'previousName': effectivePrevious,
        'newName': effectiveNew,
        'unchanged': effectivePrevious == effectiveNew,
      },
    );
  }

  static ProjectSearchFilterState _buildFilterStateFromArgs({
    required Map<String, Object?> args,
    required ProjectSearchFilterState base,
    required DomainCatalog catalog,
    required List<SpecProjectSummary> projects,
    required List<String> warnings,
  }) {
    var next = base;

    if (args.containsKey('query') && args['query'] is String) {
      next = next.copyWith(query: (args['query'] as String).trim());
    }

    if (args.containsKey('dateTarget') && args['dateTarget'] != null) {
      final parsed = ProjectSearchDateTarget.tryParse(args['dateTarget']);
      if (parsed != null) {
        next = next.copyWith(dateTarget: parsed);
      } else {
        warnings.add('dateTarget inconnu ignoré : ${args['dateTarget']}');
      }
    }

    DateTime? parsedStart;
    DateTime? parsedEnd;
    final hasStartArg =
        args.containsKey('customStartDate') || args.containsKey('startDate');
    final hasEndArg =
        args.containsKey('customEndDate') || args.containsKey('endDate');
    if (hasStartArg) {
      final raw = (args['customStartDate'] ?? args['startDate'])?.toString();
      if (raw != null && raw.trim().isNotEmpty) {
        parsedStart = DateTime.tryParse(raw.trim());
        if (parsedStart == null) {
          warnings.add('Date de début invalide (format YYYY-MM-DD) : $raw');
        }
      }
    }
    if (hasEndArg) {
      final raw = (args['customEndDate'] ?? args['endDate'])?.toString();
      if (raw != null && raw.trim().isNotEmpty) {
        parsedEnd = DateTime.tryParse(raw.trim());
        if (parsedEnd == null) {
          warnings.add('Date de fin invalide (format YYYY-MM-DD) : $raw');
        }
      }
    }

    if (args.containsKey('datePreset') && args['datePreset'] != null) {
      final parsed = ProjectSearchDatePreset.tryParse(args['datePreset']);
      if (parsed != null) {
        next = next.copyWith(
          datePreset: parsed,
          clearCustomDateRange: parsed != ProjectSearchDatePreset.custom,
        );
      } else {
        warnings.add('datePreset inconnu ignoré : ${args['datePreset']}');
      }
    }
    if (parsedStart != null || parsedEnd != null) {
      final start = parsedStart ?? next.customStartDate ?? parsedEnd;
      final end = parsedEnd ?? next.customEndDate ?? parsedStart;
      if (start != null && end != null && start.isAfter(end)) {
        next = next.copyWith(
          datePreset: ProjectSearchDatePreset.custom,
          customStartDate: end,
          customEndDate: start,
        );
      } else {
        next = next.copyWith(
          datePreset: ProjectSearchDatePreset.custom,
          customStartDate: start,
          customEndDate: end,
        );
      }
    }

    if (args.containsKey('domainIds')) {
      final rawDomains = _stringList(args['domainIds']);
      final resolved = <String>{};
      for (final raw in rawDomains) {
        final norm = _fold(raw);
        if (norm == ProjectSearchFilterState.noDomainFilterId ||
            norm == 'unassigned' ||
            norm == 'none' ||
            norm == 'sansdomaine' ||
            norm == 'sans domaine') {
          resolved.add(ProjectSearchFilterState.noDomainFilterId);
          continue;
        }
        final domain = _resolveDomain(catalog, raw);
        if (domain != null) {
          resolved.add(domain.id);
        } else {
          warnings.add('Domaine applicatif introuvable ignoré : $raw');
        }
      }
      next = next.copyWith(selectedDomainIds: resolved);
    }

    if (args.containsKey('stage')) {
      final rawStage = args['stage']?.toString().trim() ?? '';
      if (rawStage.isEmpty ||
          rawStage.toLowerCase() == 'all' ||
          rawStage.toLowerCase() == 'toutes') {
        next = next.copyWith(clearSelectedStage: true);
      } else {
        final stage = _resolveStage(rawStage);
        if (stage != null) {
          next = next.copyWith(selectedStage: stage);
        } else {
          warnings.add('Étape du Wizard inconnue ignorée : $rawStage');
        }
      }
    }

    if (args.containsKey('deliverables')) {
      final rawDeliverables = _stringList(args['deliverables']);
      final resolved = <ProjectSearchDeliverableFilter>{};
      for (final raw in rawDeliverables) {
        final parsed = ProjectSearchDeliverableFilter.tryParse(raw);
        if (parsed != null) {
          resolved.add(parsed);
        } else {
          warnings.add('Filtre de livrable inconnu ignoré : $raw');
        }
      }
      next = next.copyWith(selectedDeliverables: resolved);
    }

    if (args.containsKey('sortOrder') && args['sortOrder'] != null) {
      final parsed = ProjectSearchSortOrder.tryParse(args['sortOrder']);
      if (parsed != null) {
        next = next.copyWith(sortOrder: parsed);
      } else {
        warnings.add('Critère de tri inconnu ignoré : ${args['sortOrder']}');
      }
    }

    if (args.containsKey('matchedProjectIds')) {
      final rawIds = _stringList(args['matchedProjectIds']);
      final resolvedIds = _resolveProjectIds(rawIds, projects);
      final label = (args['shortlistLabel'] as String?)?.trim();
      next = next.copyWith(
        aiMatchedProjectIds: resolvedIds,
        aiShortlistLabel: resolvedIds.isEmpty
            ? ''
            : (label != null && label.isNotEmpty
                  ? label
                  : (next.aiShortlistLabel.isNotEmpty
                        ? next.aiShortlistLabel
                        : 'Sélection IA')),
      );
    } else if (args.containsKey('shortlistLabel') &&
        args['shortlistLabel'] is String) {
      next = next.copyWith(
        aiShortlistLabel: (args['shortlistLabel'] as String).trim(),
      );
    }

    return next;
  }

  static Map<String, Object?> _projectSummaryToToolJson(
    SpecProjectSummary p, {
    required Set<String> impactedDomainIds,
    required Map<String, FunctionalDomain> domainById,
    required bool isActive,
  }) => <String, Object?>{
    'id': p.id,
    'name': p.name,
    'initialIdea': p.initialIdea,
    if (p.folderName != null && p.folderName!.isNotEmpty)
      'folderName': p.folderName,
    'isActive': isActive,
    'currentStage': p.currentStage.name,
    'currentStageTitle': p.currentStage.title,
    if (p.createdAt != null) 'createdAt': p.createdAt!.toUtc().toIso8601String(),
    'updatedAt': p.updatedAt.toUtc().toIso8601String(),
    'impactedDomains': <Object?>[
      for (final domId in impactedDomainIds)
        if (domainById[domId] != null)
          <String, Object?>{
            'id': domId,
            'domainCode': domainById[domId]!.domainCode,
            'name': domainById[domId]!.name,
          },
    ],
    'initiativeCount': p.initiativeCount,
    'specFeatureCount': p.specFeatureCount,
    'activeFeatureName': p.activeFeatureName,
    'objectCount': p.objectCount,
    'ruleCount': p.ruleCount,
    'exampleMapCount': p.exampleMapCount,
    'uxJourneyCount': p.journeyCount,
    'uxScreenCount': p.screenCount,
    'qaFeatureCount': p.featureCount,
    'qaTddCaseCount': p.tddCaseCount,
    'costWbsItemCount': p.wbsItemCount,
    'costRunItemCount': p.runItemCount,
  };

  static SpecProjectSummary? _resolveSingleProject(
    String query,
    List<SpecProjectSummary> projects,
  ) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;
    for (final p in projects) {
      if (p.id == trimmed) return p;
    }
    final folded = _fold(trimmed);
    for (final p in projects) {
      if (_fold(p.name) == folded ||
          (p.folderName != null && _fold(p.folderName!) == folded)) {
        return p;
      }
    }
    for (final p in projects) {
      if (_fold(p.name).contains(folded) ||
          p.id.toLowerCase().contains(trimmed.toLowerCase())) {
        return p;
      }
    }
    return null;
  }

  static Set<String> _resolveProjectIds(
    List<String> rawIdsOrNames,
    List<SpecProjectSummary> projects,
  ) {
    final result = <String>{};
    for (final raw in rawIdsOrNames) {
      final found = _resolveSingleProject(raw, projects);
      if (found != null) result.add(found.id);
    }
    return result;
  }

  static FunctionalDomain? _resolveDomain(
    DomainCatalog catalog,
    String query,
  ) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return null;
    for (final d in catalog.domains) {
      if (d.id == trimmed) return d;
    }
    final folded = _fold(trimmed);
    for (final d in catalog.domains) {
      if (_fold(d.domainCode) == folded || _fold(d.name) == folded) {
        return d;
      }
    }
    for (final d in catalog.domains) {
      if (_fold(d.name).contains(folded) ||
          _fold(d.domainCode).contains(folded)) {
        return d;
      }
    }
    return null;
  }

  static SpecForgeStage? _resolveStage(String raw) {
    final folded = _fold(raw).replaceAll(RegExp(r'[\s_-]+'), '');
    for (final stage in SpecForgeStage.values) {
      if (stage.name.toLowerCase() == folded ||
          _fold(stage.title).replaceAll(RegExp(r'[\s_-]+'), '') == folded) {
        return stage;
      }
    }
    return null;
  }

  static Set<String> _resolveScopes(List<String> rawScopes) {
    if (rawScopes.isEmpty) return allSearchScopes;
    final resolved = <String>{};
    for (final raw in rawScopes) {
      final norm = _fold(raw).replaceAll(RegExp(r'[\s_-]+'), '');
      for (final scope in allSearchScopes) {
        if (scope.toLowerCase() == norm) {
          resolved.add(scope);
          break;
        }
      }
      switch (norm) {
        case 'objects':
        case 'objets':
          resolved.add('businessObjects');
        case 'rules':
        case 'regles':
        case 'rg':
          resolved.add('businessRules');
        case 'cdc':
        case 'exigences':
        case 'exf':
          resolved.add('requirements');
        case 'cadrage':
          resolved.add('vision');
        case 'lexique':
          resolved.add('lexicon');
        case 'impact':
        case 'impacts':
          resolved.add('impactAnalysis');
        case 'examples':
          resolved.add('exampleMapping');
        case 'gherkin':
        case 'tdd':
        case 'tests':
          resolved.add('qa');
        case 'finops':
        case 'chiffrage':
        case 'wbs':
        case 'couts':
          resolved.add('cost');
        case 'features':
        case 'portfolio':
          resolved.add('initiatives');
      }
    }
    return resolved.isEmpty ? allSearchScopes : resolved;
  }

  static String _flattenAttributesForSearch(
    List<BusinessAttribute> attributes, [
    String prefix = '',
  ]) {
    final parts = <String>[];
    for (final attr in attributes) {
      final path = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
      parts.add(
        attr.description.trim().isEmpty
            ? '$path (${attr.type.dslKeyword})'
            : '$path (${attr.type.dslKeyword}: ${attr.description.trim()})',
      );
      if (attr.children.isNotEmpty) {
        parts.add(_flattenAttributesForSearch(attr.children, path));
      }
    }
    return parts.join(', ');
  }

  static String _buildExcerpt(String text, String matchedTerm) {
    final cleaned = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (cleaned.length <= 180) return cleaned;
    final idx = _fold(cleaned).indexOf(_fold(matchedTerm));
    if (idx < 0) return '${cleaned.substring(0, 177)}…';
    final start = (idx - 55).clamp(0, cleaned.length);
    final end = (idx + matchedTerm.length + 100).clamp(0, cleaned.length);
    final prefix = start > 0 ? '…' : '';
    final suffix = end < cleaned.length ? '…' : '';
    return '$prefix${cleaned.substring(start, end).trim()}$suffix';
  }

  static List<String> _stringList(Object? raw) {
    if (raw is List) {
      return [
        for (final item in raw)
          if (item != null && item.toString().trim().isNotEmpty)
            item.toString().trim(),
      ];
    }
    if (raw is String && raw.trim().isNotEmpty) {
      return <String>[raw.trim()];
    }
    return const <String>[];
  }

  static String _formatIsoDate(DateTime date) {
    final local = date.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static String _fold(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[àáâãäå]'), 'a')
      .replaceAll(RegExp(r'[ç]'), 'c')
      .replaceAll(RegExp(r'[èéêë]'), 'e')
      .replaceAll(RegExp(r'[ìíîï]'), 'i')
      .replaceAll(RegExp(r'[ñ]'), 'n')
      .replaceAll(RegExp(r'[òóôõö]'), 'o')
      .replaceAll(RegExp(r'[ùúûü]'), 'u')
      .replaceAll(RegExp(r'[ýÿ]'), 'y')
      .replaceAll('œ', 'oe')
      .replaceAll('æ', 'ae')
      .replaceAll('’', "'");
}
