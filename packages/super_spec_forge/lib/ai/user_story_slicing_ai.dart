/// Agent IA spécialisé dans le découpage vertical (SPIDR / INVEST) d'une
/// Feature validée (Spec + UX + Gherkin BDD) en User Stories traçables
/// ([UserStorySlicingAiAgent], [UserStorySlicingAiResult]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/run/run_recurring_task.dart';
import '../models/run/run_request.dart';
import '../models/run/user_story_wizard_models.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../services/user_story_slicing_engine.dart';
import 'spec_app_tools.dart';

/// Résultat structuré d'un tour de raffinement IA dans le Wizard User Stories.
@immutable
class UserStorySlicingAiResult {
  /// Crée un résultat d'exécution de [UserStorySlicingAiAgent].
  const UserStorySlicingAiResult({
    required this.message,
    required this.drafts,
    this.askUser,
    this.summary = '',
    this.hasChanges = false,
    this.usage,
    this.toolTraces = const <VibeToolTrace>[],
  });

  /// Synthèse explicative en français produite par l'agent.
  final String message;

  /// Liste mise à jour des brouillons de User Stories.
  final List<UserStoryDraft> drafts;

  /// Questionnaire interactif optionnel si l'agent a besoin d'arbitrage.
  final VibeAskUserRequest? askUser;

  /// Résumé court des opérations effectuées.
  final String summary;

  /// Vrai si les brouillons ont été modifiés.
  final bool hasChanges;

  /// Métriques d'exécution IA (modèle, durée, tokens, cache, coût estimé).
  final AiUsageMetrics? usage;

  /// Traces des outils d'introspection appelés durant le tour.
  final List<VibeToolTrace> toolTraces;
}

/// Orchestre le prompt, le schéma `"specPatch"` et l'application déterministe
/// des propositions de découpage de User Stories depuis une Feature validée.
abstract final class UserStorySlicingAiAgent {
  /// Outils en lecture seule exposés à l'Assistant User Stories (SPIDR/INVEST)
  /// pour explorer Spec, UX, QA, FinOps, Design (Use Cases/Sagas, Domain Layer,
  /// Endpoints, Outbound ACL, Frontend, Contrats), Run/Build et Glossaire.
  static const Set<String> toolNames = <String>{
    ...SpecForgeToolRegistry.briefDocumentToolNames,
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    ...SpecForgeToolRegistry.runToolNames,
    'list_design_domain_models',
    'inspect_adr',
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'get_impact_analysis',
    'inspect_business_object',
    'list_sibling_features_business_objects',
    'get_example_mapping',
    'get_business_rules',
    'get_ux_overview',
    'inspect_ux_screen',
    'get_qa_overview',
    'inspect_qa_artifact',
    'get_cost_overview',
    'get_project_audit_report',
    'get_debug_entries',
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';
  /// Instruction système de l'agent Agile Product Owner & Coach SPIDR/INVEST.
  static const String systemInstruction = r'''
Tu es un Lead Product Owner & Agile Slicing Coach senior spécialisé dans la transformation de spécifications validées (**Spec métier + UX + Gherkin BDD**) en **User Stories verticales INVEST** prêtes pour le Backlog de Build.

Ta mission :
1. Analyser l'ensemble de la Feature fournie : Vision/Personas, Exigences fonctionnelles (`EXF-xxx`), Use Cases, Règles de gestion (`RG-xxx`), Objets métier, Parcours UX (`JRN-xxx`), Écrans UX (`SCR-xxx`), Features & Scénarios Gherkin (`BDD-xxx` / `SCN-xxx`) et Fixtures (`FIX-xxx`).
2. Produire un découpage **vertical** (méthode **SPIDR** : *Spike, Paths, Interfaces, Data, Rules*) respectant **INVEST** (*Indépendante, Négociable, Valeur métier, Estimable, Petite, Testable*).
3. Assurer une **couverture de 100 %** : chaque `EXF` incluse dans les priorités MoSCoW demandées, chaque `RG` applicable, chaque `SCR` et chaque `SCN` Gherkin doit être rattaché à au moins une User Story.
4. Utiliser EXCLUSIVEMENT les identifiants exacts (`id` ou `code`) présents dans le contexte de la Feature pour `requirementIds`, `businessRuleIds`, `journeyIds`, `screenIds`, `gherkinScenarioIds`, `fixtureIds` (n'invente jamais d'identifiant).
5. Définir un ordre logique de livraison (`order` 1..N) et les dépendances strictement nécessaires (`dependsOnDraftIds`, sans aucun cycle).
6. Rédiger chaque User Story en français avec un titre orienté action, un récit canonique complet (`asA`, `iWant`, `soThat`), une qualification cohérente (`businessImpact`, `technicalImpact`, `complexity`, `risk`, `estimatedEffortDays`) et des sous-tâches concrètes (`Backend`, `Frontend`, `QA`).

RÈGLES DE SORTIE STRICTES :
- Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON).
- Place impérativement la clé `"message"` EN PREMIER pour le streaming en direct :
{
  "message": "Synthèse claire de ton découpage SPIDR / INVEST et de la couverture obtenue",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de cadrage courte ?",
        "description": "Contexte optionnel",
        "type": "single|multi|boolean|text",
        "options": ["Option A", "Option B"],
        "default": "Option A",
        "allowOther": true
      }
    ]
  },
  "specPatch": {
    "replaceAll": true,
    "stories": [ ... ]
  }
}
- Si tu poses des questions via `"askUser"`, mets `"specPatch": null` et fournis toujours `"default"`.
- Lorsque le contexte suffit pour proposer/affiner le découpage, mets `"askUser": null` et fournis `"specPatch"`.
''';

  /// Guide statique du schéma `"specPatch"` pour l'agent.
  static const String patchSchemaGuide = r'''
SCHÉMA "specPatch" POUR LE WIZARD USER STORIES :
{
  "replaceAll": true,
  "stories": [
    {
      "id": "us_1",
      "order": 1,
      "title": "Créer et soumettre une commande brouillon",
      "asA": "Acheteur connecté",
      "iWant": "créer une commande à partir de mon panier et la soumettre à validation",
      "soThat": "déclencher le traitement logistique sans ressaisie manuelle",
      "contextNotes": "S'appuie sur le modèle Order et l'écran SCR-001 (mode brouillon).",
      "outOfScope": "Paiement fractionné (couvert en US suivante).",
      "type": "productEnhancement|technicalEnhancement|architecture",
      "businessImpact": "low|medium|high|critical",
      "technicalImpact": "low|medium|high|critical",
      "complexity": "low|medium|high",
      "risk": "low|medium|high",
      "estimatedEffortDays": 2.5,
      "ownerRole": "Fullstack / PO",
      "tags": ["user-story", "feat-01", "mvp"],
      "requirementIds": ["req_1"],
      "businessRuleIds": ["rg_1"],
      "journeyIds": ["jrn_1"],
      "screenIds": ["scr_1"],
      "gherkinScenarioIds": ["scn_1", "scn_2"],
      "fixtureIds": ["fix_1"],
      "dependsOnDraftIds": [],
      "itLayers": ["backend", "frontend", "database"],
      "wizardTargets": ["specUxWizard", "specQaWizard", "buildAgenticPrompts"],
      "subtasks": [
        { "title": "Implémenter le command handler et les règles RG-001", "owner": "Backend" },
        { "title": "Construire le formulaire SCR-001", "owner": "Frontend" },
        { "title": "Automatiser les scénarios SCN-001 et SCN-002", "owner": "QA" }
      ],
      "acceptanceCriteriaOverride": ""
    }
  ]
}
''';

  /// Construit le prompt utilisateur complet contenant la Feature (Spec + UX +
  /// Gherkin BDD), la configuration de slicing, les brouillons actuels et la
  /// consigne de l'utilisateur.
  static String buildPrompt({
    required SpecForgeProject project,
    required SpecInitiative initiative,
    required SpecFeatureSpec feature,
    required UserStorySlicingConfig config,
    required List<UserStoryDraft> currentDrafts,
    required String userInstruction,
  }) {
    final contextMap = <String, Object?>{
      'project': <String, Object?>{
        'id': project.id,
        'name': project.name,
        'initiative': '${initiative.code} · ${initiative.name}',
      },
      'feature': <String, Object?>{
        'id': feature.id,
        'code': feature.code,
        'name': feature.name,
        'description': feature.description,
        'targetRelease': feature.targetRelease,
        'priority': feature.priority.code,
        'status': feature.effectiveStatus.label,
      },
      'slicingConfig': <String, Object?>{
        'strategy': config.strategy.label,
        'granularity': config.granularity.label,
        'maxScenariosPerStory': config.granularity.maxScenariosPerStory,
        'includedPriorities': [for (final p in config.includedPriorities) p.code],
        'includeTechnicalEnabler': config.includeTechnicalEnabler,
        if (config.customGuidance.trim().isNotEmpty)
          'customGuidance': config.customGuidance.trim(),
      },
      'spec': <String, Object?>{
        'valueProposition': feature.vision.valueProposition,
        'objectives': feature.vision.objectives,
        'outOfScope': feature.vision.outOfScope,
        'personas': [
          for (final p in feature.vision.personas)
            <String, Object?>{'id': p.id, 'name': p.name, 'role': p.role},
        ],
        'requirements': [
          for (final r in feature.cahierDesCharges.functionalRequirements)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'title': r.title,
              'priority': r.priority.code,
              'description': r.description,
              'actorIds': r.actorIds,
              'acceptanceCriteria': r.acceptanceCriteria,
            },
        ],
        'useCases': [
          for (final uc in feature.cahierDesCharges.useCases)
            <String, Object?>{
              'id': uc.id,
              'title': uc.title,
              'actorId': uc.actorId,
              'postconditions': uc.postconditions,
            },
        ],
        'businessRules': [
          for (final r in feature.businessRules)
            <String, Object?>{
              'id': r.id,
              'code': r.code,
              'title': r.title,
              'category': r.category.label,
              'condition': r.condition,
              'effect': r.effect,
            },
        ],
        'businessObjects': [
          for (final o in feature.businessObjects)
            <String, Object?>{'id': o.id, 'name': o.name},
        ],
      },
      'ux': <String, Object?>{
        'journeys': [
          for (final j in feature.uxSpec.journeys)
            <String, Object?>{
              'id': j.id,
              'code': j.code,
              'name': j.name,
              'personaId': j.personaId,
              'goal': j.goal,
              'requirementIds': j.requirementIds,
            },
        ],
        'screens': [
          for (final s in feature.uxSpec.screens)
            <String, Object?>{
              'id': s.id,
              'code': s.code,
              'name': s.name,
              'pattern': s.pattern.label,
              'purpose': s.purpose,
              'requirementIds': s.requirementIds,
              'actions': [
                for (final a in s.actions)
                  <String, Object?>{
                    'label': a.label,
                    'businessRuleIds': a.businessRuleIds,
                  },
              ],
            },
        ],
      },
      'qaBdd': <String, Object?>{
        'gherkinLanguage': feature.qaSpec.gherkinLanguage.name,
        'fixtures': [
          for (final f in feature.qaSpec.fixtures)
            <String, Object?>{'id': f.id, 'code': f.code, 'name': f.name},
        ],
        'features': [
          for (final bdd in feature.qaSpec.features)
            <String, Object?>{
              'id': bdd.id,
              'code': bdd.code,
              'title': bdd.title,
              'narrative': bdd.narrative,
              'scenarios': [
                for (final s in bdd.scenarios)
                  <String, Object?>{
                    'id': s.id,
                    'code': s.code,
                    'title': s.title,
                    'isOutline': s.isOutline,
                    'tags': s.tags,
                    'requirementIds': s.requirementIds,
                    'businessRuleIds': s.businessRuleIds,
                    'journeyIds': s.journeyIds,
                    'screenIds': s.screenIds,
                    'fixtureIds': s.fixtureIds,
                  },
              ],
            },
        ],
      },
      'currentDrafts': [
        for (final d in currentDrafts)
          <String, Object?>{
            'id': d.id,
            'order': d.order,
            'selected': d.selected,
            'title': d.title,
            'asA': d.asA,
            'iWant': d.iWant,
            'soThat': d.soThat,
            'complexity': d.complexity.name,
            if (d.estimatedEffortDays != null)
              'estimatedEffortDays': d.estimatedEffortDays,
            'requirementIds': d.requirementIds,
            'businessRuleIds': d.businessRuleIds,
            'journeyIds': d.journeyIds,
            'screenIds': d.screenIds,
            'gherkinScenarioIds': d.gherkinScenarioIds,
            'fixtureIds': d.fixtureIds,
            'dependsOnDraftIds': d.dependsOnDraftIds,
            if (d.acceptanceCriteriaOverride.trim().isNotEmpty)
              'acceptanceCriteriaOverride': d.acceptanceCriteriaOverride.trim(),
          },
      ],
      if (currentDrafts.isNotEmpty)
        'coverageAndInvest': () {
          final report = UserStorySlicingEngine.analyzeCoverageAndInvest(
            feature: feature,
            drafts: currentDrafts,
            granularity: config.granularity,
          );
          return <String, Object?>{
            'overallCoveragePercent': report.overallCoveragePercent,
            'totalUncoveredCount': report.totalUncoveredCount,
            'uncoveredRequirementIds': report.uncoveredRequirementIds,
            'uncoveredRuleIds': report.uncoveredRuleIds,
            'uncoveredScreenIds': report.uncoveredScreenIds,
            'uncoveredScenarioIds': report.uncoveredScenarioIds,
            'investScoresByDraftId': report.investScoresByDraftId,
            'investIssues': [
              for (final issue in report.investIssues)
                <String, Object?>{
                  'draftId': issue.draftId,
                  'criterion': issue.criterion,
                  'severity': issue.severity.name,
                  'message': issue.message,
                },
            ],
          };
        }(),
    };

    final prettyContext = const JsonEncoder.withIndent('  ').convert(contextMap);
    return '''
CONSIGNE UTILISATEUR :
${userInstruction.trim()}

CONTEXTE COMPLET DE LA FEATURE (SPEC + UX + GHERKIN BDD) :
$prettyContext
''';
  }

  /// Applique de manière déterministe un `"specPatch"` IA sur [currentDrafts],
  /// en validant chaque identifiant d'artefact contre [feature].
  static UserStorySlicingAiResult applyPatch({
    required SpecFeatureSpec feature,
    required List<UserStoryDraft> currentDrafts,
    required String message,
    required Map<String, Object?>? specPatch,
    VibeAskUserRequest? askUser,
    AiUsageMetrics? usage,
    List<VibeToolTrace> toolTraces = const <VibeToolTrace>[],
  }) {
    if (specPatch == null) {
      return UserStorySlicingAiResult(
        message: message,
        drafts: currentDrafts,
        askUser: askUser,
        summary: 'Aucune modification de découpage.',
        hasChanges: false,
        usage: usage,
        toolTraces: toolTraces,
      );
    }

    final rawStories = specPatch['stories'];
    if (rawStories is! List || rawStories.isEmpty) {
      return UserStorySlicingAiResult(
        message: message,
        drafts: currentDrafts,
        askUser: askUser,
        summary: 'Aucune User Story dans le patch IA.',
        hasChanges: false,
        usage: usage,
        toolTraces: toolTraces,
      );
    }

    final replaceAll = specPatch['replaceAll'] != false;

    // Index de résolution tolérant (id ou code -> id canonique de la Feature)
    final reqRefMap = <String, String>{};
    for (final r in feature.cahierDesCharges.functionalRequirements) {
      reqRefMap[r.id.toLowerCase()] = r.id;
      if (r.code.trim().isNotEmpty) reqRefMap[r.code.trim().toLowerCase()] = r.id;
    }
    final ruleRefMap = <String, String>{};
    for (final r in feature.businessRules) {
      ruleRefMap[r.id.toLowerCase()] = r.id;
      if (r.code.trim().isNotEmpty) ruleRefMap[r.code.trim().toLowerCase()] = r.id;
    }
    final jrnRefMap = <String, String>{};
    for (final j in feature.uxSpec.journeys) {
      jrnRefMap[j.id.toLowerCase()] = j.id;
      if (j.code.trim().isNotEmpty) jrnRefMap[j.code.trim().toLowerCase()] = j.id;
    }
    final scrRefMap = <String, String>{};
    for (final s in feature.uxSpec.screens) {
      scrRefMap[s.id.toLowerCase()] = s.id;
      if (s.code.trim().isNotEmpty) scrRefMap[s.code.trim().toLowerCase()] = s.id;
    }
    final scnRefMap = <String, String>{};
    for (final bdd in feature.qaSpec.features) {
      for (final s in bdd.scenarios) {
        scnRefMap[s.id.toLowerCase()] = s.id;
        if (s.code.trim().isNotEmpty) scnRefMap[s.code.trim().toLowerCase()] = s.id;
      }
    }
    final fixRefMap = <String, String>{};
    for (final f in feature.qaSpec.fixtures) {
      fixRefMap[f.id.toLowerCase()] = f.id;
      if (f.code.trim().isNotEmpty) fixRefMap[f.code.trim().toLowerCase()] = f.id;
    }

    List<String> resolveIds(Object? raw, Map<String, String> refMap) {
      if (raw is! List) return const <String>[];
      final seen = <String>{};
      final out = <String>[];
      for (final item in raw) {
        if (item is! String) continue;
        final resolved = refMap[item.trim().toLowerCase()];
        if (resolved != null && seen.add(resolved)) {
          out.add(resolved);
        }
      }
      return out;
    }

    final existingById = {for (final d in currentDrafts) d.id: d};
    final parsed = <UserStoryDraft>[];
    var seq = 1;

    for (final item in rawStories) {
      if (item is! Map) continue;
      final title = (item['title'] as String? ?? '').trim();
      if (title.isEmpty) continue;

      final rawId = (item['id'] as String? ?? '').trim();
      final id = rawId.isNotEmpty ? rawId : 'us_ai_${seq++}';
      final prev = existingById[id];

      final rawOrder = item['order'];
      final order = rawOrder is int && rawOrder > 0
          ? rawOrder
          : (parsed.length + 1);

      final rawEffort = item['estimatedEffortDays'];
      final effort = rawEffort is num
          ? rawEffort.toDouble()
          : (rawEffort is String
                ? double.tryParse(rawEffort.trim().replaceAll(',', '.'))
                : null);

      final rawTags = item['tags'] as List? ?? const <Object?>[];
      final tags = <String>[
        for (final t in rawTags)
          if (t is String && t.trim().isNotEmpty) t.trim(),
      ];

      final rawDeps = item['dependsOnDraftIds'] as List? ?? const <Object?>[];
      final deps = <String>[
        for (final dep in rawDeps)
          if (dep is String && dep.trim().isNotEmpty && dep.trim() != id)
            dep.trim(),
      ];

      final rawLayers = item['itLayers'] as List? ?? const <Object?>[];
      final itLayers = <ItScopeLayer>[];
      final seenLayers = <ItScopeLayer>{};
      for (final l in rawLayers) {
        if (l is String) {
          final parsedLayer = ItScopeLayer.fromJson(l);
          if (parsedLayer != null && seenLayers.add(parsedLayer)) {
            itLayers.add(parsedLayer);
          }
        }
      }

      final rawWizards = item['wizardTargets'] as List? ?? const <Object?>[];
      final wizardTargets = <SpecForgeTaskTarget>[];
      final seenWizards = <SpecForgeTaskTarget>{};
      for (final w in rawWizards) {
        final target = SpecForgeTaskTarget.fromJson(w);
        if (target != null && seenWizards.add(target)) {
          wizardTargets.add(target);
        }
      }

      final rawSubtasks = item['subtasks'] as List? ?? const <Object?>[];
      final subtasks = <RunRequestSubtask>[];
      for (final st in rawSubtasks) {
        if (st is Map) {
          final stTitle = (st['title'] as String? ?? '').trim();
          if (stTitle.isEmpty) continue;
          subtasks.add(
            RunRequestSubtask(
              id: 'sub_${shortid.generate()}',
              title: stTitle,
              owner: (st['owner'] as String? ?? '').trim(),
              wizardTarget: SpecForgeTaskTarget.fromJson(st['wizardTarget']),
            ),
          );
        } else if (st is String && st.trim().isNotEmpty) {
          subtasks.add(
            RunRequestSubtask(
              id: 'sub_${shortid.generate()}',
              title: st.trim(),
            ),
          );
        }
      }

      parsed.add(
        UserStoryDraft(
          id: id,
          selected: item['selected'] != false,
          order: order,
          title: title,
          asA: (item['asA'] as String? ?? prev?.asA ?? '').trim(),
          iWant: (item['iWant'] as String? ?? prev?.iWant ?? '').trim(),
          soThat: (item['soThat'] as String? ?? prev?.soThat ?? '').trim(),
          contextNotes:
              (item['contextNotes'] as String? ?? prev?.contextNotes ?? '')
                  .trim(),
          outOfScope:
              (item['outOfScope'] as String? ?? prev?.outOfScope ?? '').trim(),
          type: item['type'] != null
              ? RunRequestType.fromJson(item['type'])
              : (prev?.type ?? RunRequestType.productEnhancement),
          businessImpact: item['businessImpact'] != null
              ? RunImpactLevel.fromJson(item['businessImpact'])
              : (prev?.businessImpact ?? RunImpactLevel.medium),
          technicalImpact: item['technicalImpact'] != null
              ? RunImpactLevel.fromJson(item['technicalImpact'])
              : (prev?.technicalImpact ?? RunImpactLevel.medium),
          complexity: item['complexity'] != null
              ? RunRequestLevel.fromJson(item['complexity'])
              : (prev?.complexity ?? RunRequestLevel.medium),
          risk: item['risk'] != null
              ? RunRequestLevel.fromJson(item['risk'])
              : (prev?.risk ?? RunRequestLevel.low),
          estimatedEffortDays: effort != null && effort > 0
              ? double.parse(effort.toStringAsFixed(1))
              : prev?.estimatedEffortDays,
          ownerRole:
              (item['ownerRole'] as String? ?? prev?.ownerRole ?? 'Équipe Build')
                  .trim(),
          tags: tags.isNotEmpty ? tags : (prev?.tags ?? const <String>[]),
          requirementIds: resolveIds(item['requirementIds'], reqRefMap),
          businessRuleIds: resolveIds(item['businessRuleIds'], ruleRefMap),
          journeyIds: resolveIds(item['journeyIds'], jrnRefMap),
          screenIds: resolveIds(item['screenIds'], scrRefMap),
          gherkinScenarioIds: resolveIds(item['gherkinScenarioIds'], scnRefMap),
          fixtureIds: resolveIds(item['fixtureIds'], fixRefMap),
          dependsOnDraftIds: deps,
          subtasks: subtasks.isNotEmpty
              ? subtasks
              : (prev?.subtasks ?? const <RunRequestSubtask>[]),
          wizardTargets: wizardTargets.isNotEmpty
              ? wizardTargets
              : (prev?.wizardTargets ?? const <SpecForgeTaskTarget>[]),
          itLayers: itLayers.isNotEmpty
              ? itLayers
              : (prev?.itLayers ?? const <ItScopeLayer>[]),
          acceptanceCriteriaOverride:
              (item['acceptanceCriteriaOverride'] as String? ??
                      prev?.acceptanceCriteriaOverride ??
                      '')
                  .trim(),
          existingRequestId: prev?.existingRequestId,
        ),
      );
    }

    if (parsed.isEmpty) {
      return UserStorySlicingAiResult(
        message: message,
        drafts: currentDrafts,
        askUser: askUser,
        summary: 'Aucune User Story valide extraite du patch IA.',
        hasChanges: false,
        usage: usage,
        toolTraces: toolTraces,
      );
    }

    final merged = replaceAll
        ? parsed
        : <UserStoryDraft>[
            for (final d in currentDrafts)
              if (!parsed.any((p) => p.id == d.id)) d,
            ...parsed,
          ];

    // Filtre dependsOnDraftIds pour ne garder que les IDs effectivement présents
    final validIds = {for (final d in merged) d.id};
    merged.sort((a, b) => a.order.compareTo(b.order));
    final normalized = <UserStoryDraft>[
      for (var i = 0; i < merged.length; i++)
        merged[i].copyWith(
          order: i + 1,
          dependsOnDraftIds: [
            for (final dep in merged[i].dependsOnDraftIds)
              if (dep != merged[i].id && validIds.contains(dep)) dep,
          ],
        ),
    ];

    return UserStorySlicingAiResult(
      message: message,
      drafts: normalized,
      askUser: askUser,
      summary: replaceAll
          ? '${normalized.length} User Story(ies) proposées par l’IA.'
          : '${parsed.length} User Story(ies) affinée(s) (${normalized.length} au total).',
      hasChanges: true,
      usage: usage,
      toolTraces: toolTraces,
    );
  }
}
