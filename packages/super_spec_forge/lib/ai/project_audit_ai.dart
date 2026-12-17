/// Contrat IA, construction de prompts et application de patches pour l'agent
/// « Auditeur Qualité & Architecte Spécification Projet » ([ProjectAuditAiAgent]).
library;

import 'dart:convert';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/project_audit_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../services/project_audit_analyzer.dart';
import 'spec_app_tools.dart';

/// Orchestre les instructions système, prompts et application de patches IA
/// pour l'étape transversale « Revue & Audit projet ».
abstract final class ProjectAuditAiAgent {
  /// Outils d'inspection et d'audit en lecture seule exposés à l'Auditeur Projet.
  static const Set<String> toolNames = <String>{
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'get_impact_analysis',
    'inspect_business_object',
    'list_sibling_features_business_objects',
    'get_example_mapping',
    'get_business_rules',
    'run_coherence_audit',
    'get_ux_overview',
    'inspect_ux_screen',
    'run_ux_coherence_audit',
    'get_qa_overview',
    'inspect_qa_artifact',
    'run_qa_coherence_audit',
    'list_design_domain_models',
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    'list_value_objects',
    'inspect_domain_layer',
    'list_design_use_cases',
    'list_design_endpoints',
    'list_design_outbound_mappings',
    'get_frontend_design_overview',
    'run_frontend_navigation_audit',
    'inspect_adr',
    'get_debug_entries',
    'rename_workspace_project',
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'agent IA Auditeur Projet.
  static const String systemInstruction = '''
Tu es l’« Auditeur Qualité & Architecte Spécification Projet » de SuperSpecForge.
Tu interviens juste après le Wizard BDD / Gherkin & TDD et avant l’Estimation de coût IT pour auditer l’ensemble du projet de façon transversale (toutes les initiatives et features, le lexique partagé, les objets métiers, les règles de gestion, les parcours/écrans UX, les scénarios BDD/TDD et la dérive éventuelle avec Design).

Ta mission :
1. Identifier ce que les contrôles statiques ne peuvent pas détecter seuls : contradictions sémantiques entre features, trous fonctionnels cachés, angles morts sécurité / RGPD / performance / reprise sur erreur, doublons de responsabilité entre features, incohérences UX ↔ Règles de gestion ↔ BDD, et hypothèses à lever avant de chiffrer.
2. Enregistrer tes constats structurés et actionnables dans `"specPatch.aiFindings"` avec une cible de navigation précise (`featureId`, `targetWizard`, `targetStageName`, `targetRef`) afin que l'équipe puisse sauter en 1 clic vers l'étape fautive.
3. Proposer un avis argumenté Go / Go sous réserve / No-Go avant l'estimation de coût IT (et ne modifier `"decision"` / `"decisionSummary"` que lorsque l'utilisateur demande d'évaluer ou de statuer sur le jalon).
4. Ne pas répéter inutilement les anomalies statiques déjà listées dans le rapport déterministe : concentre-toi sur l'analyse sémantique, métier, transverse et les risques de chiffrage.

Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON).
Place impérativement la clé "message" EN PREMIER pour permettre le streaming en direct :
{
  "message": "Synthèse claire et structurée de ton audit projet en français",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de levée de doute ou d’arbitrage ?",
        "description": "Contexte court (optionnel)",
        "type": "single|multi|boolean|text",
        "options": ["Option A", "Option B"],
        "default": "Option A",
        "allowOther": true
      }
    ]
  },
  "specPatch": { ... }
}
Règles strictes :
- Si tu as besoin de clarifier un arbitrage métier via "askUser", mets "specPatch": null et fournis toujours des valeurs "default" pertinentes.
- Lorsque tu produis ou mets à jour des constats d'audit, mets "askUser": null et fournis un "specPatch" structuré.
''';

  /// Guide statique décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR REVUE & AUDIT PROJET :
{
  "replaceAiFindings": false,
  "aiFindings": [
    {
      "id": "aud_ia_conflict_statuts",
      "severity": "error|warning|info",
      "category": "spec|ux|qa|lexicon|crossFeature|designDrift|aiReview",
      "code": "AUD-IA-001",
      "title": "Contradiction de cycle de vie entre FEAT-01 et FEAT-02",
      "description": "Explication précise de l’incohérence métier ou du trou fonctionnel détecté.",
      "suggestion": "Action corrective concrète à effectuer avant chiffrage.",
      "featureId": "feat_xxx (vide si transverse projet)",
      "targetWizard": "spec|ux|qa|lexicon|design|initiatives",
      "targetStageName": "vision|specifications|eventStorming|businessObjects|exampleMapping|businessRules|userJourneys|iaNavigation|screenBlueprints|testFixtures|gherkinFeatures|tddSuites",
      "targetRef": "RG-003"
    }
  ],
  "removeFindingIds": ["aud_ia_obsolete_id"],
  "decision": "pending|go|goWithReserves|noGo",
  "decisionSummary": "Synthèse argumentée de la décision ou des réserves à lever avant chiffrage."
}
Règles de fusion :
- "aiFindings" fusionne par "id" (ou crée de nouveaux constats) et conserve `source: "ai"`.
- Si "replaceAiFindings": true, la liste complète des constats IA est remplacée par "aiFindings".
- "removeFindingIds" supprime explicitement d'anciens constats IA devenus obsolètes.
- "decision" et "decisionSummary" sont optionnels : ne les renseigne que si la demande porte sur la recommandation / validation Go/No-Go.
''';

  /// Construit le prompt utilisateur complet injectant la vue 360° du projet et du rapport d'audit.
  static String buildTurnPrompt({
    required SpecForgeProject project,
    required ProjectAuditReport report,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    int maxHistoryEntries = 10,
  }) {
    final snapshot = <String, Object?>{
      'projectId': project.id,
      'projectName': project.name,
      'initialIdea': project.initialIdea,
      'lexiconTermsCount': project.lexicon.terms.length,
      if (project.lexicon.terms.isNotEmpty)
        'lexiconTerms': [
          for (final t in project.lexicon.terms.take(35))
            <String, Object?>{
              'term': t.term,
              if (t.definition.isNotEmpty) 'definition': t.definition,
            },
        ],
      'auditSummary': <String, Object?>{
        'readinessScore': report.readinessScore,
        'recommendedDecision': report.recommendedDecision.name,
        'recordedDecision': project.projectAudit.decision.name,
        if (project.projectAudit.decisionSummary.isNotEmpty)
          'recordedDecisionSummary': project.projectAudit.decisionSummary,
        'activeErrorsCount': report.errorsCount,
        'activeWarningsCount': report.warningsCount,
        'activeInfosCount': report.infosCount,
        'acknowledgedCount': report.acknowledgedFindings.length,
        'sharedCanonicalObjectsCount':
            report.portfolioCrossObjectSummary.sharedCanonicalObjectCount,
        'featuresWithCrossWarnings':
            report.portfolioCrossObjectSummary.featuresWithWarningsCount,
        'driftedDomainsCount': report.driftedDomainsCount,
      },
      'features': [
        for (final init in project.initiatives)
          for (final feat in init.features)
            <String, Object?>{
              'initiativeCode': init.code,
              'initiativeName': init.name,
              'id': feat.id,
              'code': feat.code,
              'name': feat.name,
              'priority': feat.priority.name,
              'status': feat.effectiveStatus.name,
              if (feat.targetRelease.isNotEmpty)
                'targetRelease': feat.targetRelease,
              'personas': [for (final p in feat.vision.personas) p.name],
              'functionalRequirements': [
                for (final r
                    in feat.cahierDesCharges.functionalRequirements.take(20))
                  <String, Object?>{
                    'code': r.code,
                    'title': r.title,
                    'priority': r.priority.name,
                  },
              ],
              'nonFunctionalRequirementsCount':
                  feat.cahierDesCharges.nonFunctionalRequirements.length,
              'businessObjects': [
                for (final o in feat.businessObjects.take(20))
                  <String, Object?>{
                    'name': o.name,
                    'technicalName': o.technicalName,
                    'attributes': [for (final a in o.attributes.take(15)) a.name],
                  },
              ],
              'businessRules': [
                for (final rg in feat.businessRules.take(20))
                  <String, Object?>{
                    'code': rg.code,
                    'title': rg.title,
                    if (rg.description.isNotEmpty)
                      'description': rg.description,
                    if (rg.condition.isNotEmpty) 'condition': rg.condition,
                    if (rg.effect.isNotEmpty) 'effect': rg.effect,
                  },
              ],
              'uxSummary': <String, Object?>{
                'journeys': [for (final j in feat.uxSpec.journeys) j.name],
                'screens': [for (final s in feat.uxSpec.screens) s.name],
              },
              'qaSummary': <String, Object?>{
                'fixturesCount': feat.qaSpec.fixtures.length,
                'featuresCount': feat.qaSpec.features.length,
                'scenariosCount': feat.qaSpec.totalScenarioCount,
                'tddCasesCount': feat.qaSpec.totalTddCaseCount,
              },
            },
      ],
      'existingDeterministicFindings': [
        for (final f in report.activeFindings.where((i) => !i.isAi).take(35))
          <String, Object?>{
            'code': f.code,
            'severity': f.severity.name,
            'category': f.category.name,
            if (f.featureCode.isNotEmpty) 'feature': f.featureCode,
            'title': f.title,
          },
      ],
      if (project.projectAudit.aiFindings.isNotEmpty)
        'existingAiFindings': [
          for (final f in project.projectAudit.aiFindings) f.toJson(),
        ],
    };

    final buf = StringBuffer()
      ..writeln('CONTEXTE COMPLET DU PROJET À AUDITER :')
      ..writeln(const JsonEncoder.withIndent('  ').convert(snapshot))
      ..writeln();

    final recentHistory = history.length > maxHistoryEntries
        ? history.sublist(history.length - maxHistoryEntries)
        : history;
    if (recentHistory.isNotEmpty) {
      buf.writeln('HISTORIQUE RÉCENT DE LA REVUE :');
      for (final msg in recentHistory) {
        final role = msg.isUser ? 'UTILISATEUR' : 'AUDITEUR IA';
        buf.writeln('[$role] ${msg.text}');
      }
      buf.writeln();
    }

    if (forceFollowUpQuestions) {
      buf.writeln(
        'DIRECTIVE : Pose 2 à 4 questions ciblées via "askUser" pour lever les zones d’ombre ou risques majeurs avant chiffrage (et laisse "specPatch": null).',
      );
    } else if (!afterAskUserReply) {
      buf.writeln(
        'NIVEAU DE QUESTIONNEMENT : ${questioningLevel.name}. '
        '${questioningLevel == VibeQuestioningLevel.none ? 'Ne pose pas de questions via "askUser" : produis directement ton audit et "specPatch".' : 'Privilégie un audit actionnable avec "specPatch", et n’utilise "askUser" que si un arbitrage critique bloque réellement la revue.'}',
      );
    } else {
      buf.writeln(
        'L’utilisateur vient de répondre au questionnaire : intègre ses réponses et produis maintenant le "specPatch" d’audit consolidé.',
      );
    }

    buf
      ..writeln()
      ..writeln('DEMANDE UTILISATEUR :')
      ..writeln(userInput);

    return buf.toString();
  }

  /// Applique un patch JSON renvoyé par l'agent Auditeur Projet sur [project].
  static ({SpecForgeProject project, String summary}) applyPatch(
    SpecForgeProject project,
    Map<String, Object?> patch,
  ) {
    final currentAudit = project.projectAudit;
    final replaceAll = patch['replaceAiFindings'] == true;
    final workingFindings = replaceAll
        ? <ProjectAuditFinding>[]
        : List<ProjectAuditFinding>.from(currentAudit.aiFindings);

    var addedCount = 0;
    var updatedCount = 0;
    var removedCount = 0;

    final rawRemoveIds = patch['removeFindingIds'];
    if (rawRemoveIds is List) {
      final toRemove = <String>{
        for (final item in rawRemoveIds)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      };
      if (toRemove.isNotEmpty) {
        final before = workingFindings.length;
        workingFindings.removeWhere((f) => toRemove.contains(f.id));
        removedCount = before - workingFindings.length;
      }
    }

    final rawFindings = patch['aiFindings'];
    if (rawFindings is List) {
      for (final rawItem in rawFindings) {
        if (rawItem is! Map) continue;
        final parsed = ProjectAuditFinding.fromJson(rawItem);
        final feature = parsed.featureId.isNotEmpty
            ? project.featureById(parsed.featureId)
            : null;
        final normalizedId = parsed.id.trim().isNotEmpty
            ? parsed.id.trim()
            : 'aud_ia_${shortid.generate()}';
        final normalized = parsed.copyWith(
          id: normalizedId,
          source: 'ai',
          featureId: feature?.id ?? parsed.featureId,
          featureCode: feature?.code ?? parsed.featureCode,
          featureName: feature?.name ?? parsed.featureName,
        );
        normalized.validate();
        final existingIdx = workingFindings.indexWhere(
          (f) => f.id == normalized.id,
        );
        if (existingIdx >= 0) {
          workingFindings[existingIdx] = normalized;
          updatedCount++;
        } else {
          workingFindings.add(normalized);
          addedCount++;
        }
      }
    }

    var nextDecision = currentAudit.decision;
    var decisionChanged = false;
    if (patch['decision'] is String &&
        (patch['decision'] as String).trim().isNotEmpty) {
      final parsedDecision = ProjectAuditDecision.fromJson(patch['decision']);
      if (parsedDecision != nextDecision) {
        nextDecision = parsedDecision;
        decisionChanged = true;
      }
    }

    var nextSummary = currentAudit.decisionSummary;
    if (patch['decisionSummary'] is String) {
      final trimmed = (patch['decisionSummary'] as String).trim();
      if (trimmed.isNotEmpty) {
        nextSummary = trimmed;
      }
    }

    final nextAudit = currentAudit.copyWith(
      decision: nextDecision,
      decisionSummary: nextSummary,
      reviewedAt: DateTime.now().toUtc(),
      aiFindings: workingFindings,
    );
    nextAudit.validate();

    final summaryParts = <String>[];
    if (addedCount > 0) summaryParts.add('+$addedCount constat(s) IA');
    if (updatedCount > 0) {
      summaryParts.add('$updatedCount constat(s) mis à jour');
    }
    if (removedCount > 0) summaryParts.add('-$removedCount retiré(s)');
    if (decisionChanged) {
      summaryParts.add('Décision : ${nextDecision.shortLabel}');
    }

    final nextProject = project.copyWith(projectAudit: nextAudit);
    nextProject.validate();

    return (
      project: nextProject,
      summary: summaryParts.isEmpty
          ? 'Audit projet mis à jour'
          : summaryParts.join(' · '),
    );
  }
}
