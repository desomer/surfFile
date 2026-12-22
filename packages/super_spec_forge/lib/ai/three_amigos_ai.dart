/// Orchestration des prompts, parseurs et fusion sélective du brief pour
/// l'atelier multi-agents « Three Amigos » ([ThreeAmigosAiAgent],
/// [ThreeAmigosTurnDraft]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeAskUserRequest;

import '../models/architecture_decision_record.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/run/codebase_source_root.dart';
import '../models/run/run_recurring_task.dart';
import '../models/run/run_request.dart';
import '../models/run/run_requests_ui_state.dart';
import '../models/run/three_amigos_session.dart';
import '../models/spec_forge_project.dart';
import '../services/spec_project_store.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';
import 'spec_stream_parser.dart';

/// Résultat décodé d'un tour individuel d'intervenant Three Amigos.
@immutable
class ThreeAmigosTurnDraft {
  /// Crée un brouillon de tour d'intervenant.
  const ThreeAmigosTurnDraft({
    required this.message,
    this.keyPoints = const <String>[],
    this.openQuestions = const <String>[],
    this.risksIdentified = const <String>[],
    this.askUser,
  });

  /// Contribution principale en français (Markdown léger accepté).
  final String message;

  /// Points clés concrets à retenir pour le brief.
  final List<String> keyPoints;

  /// Questions ouvertes / points à trancher.
  final List<String> openQuestions;

  /// Risques et points de vigilance identifiés.
  final List<String> risksIdentified;

  /// Questionnaire interactif structuré optionnel posé à l'utilisateur.
  final VibeAskUserRequest? askUser;
}

/// Orchestre les instructions système, prompts contextuels, parseurs JSON et
/// fusion sélective du brief pour l'atelier « Three Amigos ».
abstract final class ThreeAmigosAiAgent {
  /// Outils en lecture seule du workspace (jamais d'écriture directe durant la
  /// table ronde afin de préserver la validation humaine avant application).
  static const Set<String> workspaceReadToolNames = <String>{
    ...SpecForgeToolRegistry.runToolNames,
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    'list_design_domain_models',
    'inspect_adr',
  };

  /// Outils en lecture seule du projet Spec actif lorsqu'un projet est ouvert.
  static const Set<String> projectReadToolNames = <String>{
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'inspect_business_object',
    'get_example_mapping',
    'get_business_rules',
    'get_project_audit_report',
  };

  /// Ensemble complet des outils en lecture seule utilisables dans Three Amigos.
  static const Set<String> toolNames = <String>{
    ...workspaceReadToolNames,
    ...projectReadToolNames,
  };

  /// Identifiants des profils techniques par défaut autorisés à inspecter le
  /// code source local en lecture seule (plus tout intervenant personnalisé).
  static const Set<String> technicalCodebaseParticipantIds = <String>{
    'dev',
    'qa',
    'architect',
    'security',
    'sre',
    'data_ai',
  };

  /// Indique si [participant] bénéficie de l'accès lecture seule aux outils
  /// codebase lorsque des dossiers sources sont attachés à l'atelier.
  static bool participantHasCodebaseAccess(ThreeAmigosParticipant participant) =>
      participant.isCustom ||
      technicalCodebaseParticipantIds.contains(participant.id);

  /// Calcule les noms d'outils autorisés pour [participant] en combinant les
  /// outils workspace/projet et, si [participant] est un profil technique et
  /// que des racines valides existent, les outils codebase fichiers + Git.
  static Set<String> toolNamesForParticipant({
    required ThreeAmigosParticipant participant,
    required bool hasActiveProject,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
  }) {
    final base = hasActiveProject ? toolNames : workspaceReadToolNames;
    final validRoots = codebaseRoots.where((r) => r.existsOnDisk).toList();
    if (validRoots.isEmpty || !participantHasCodebaseAccess(participant)) {
      return base;
    }
    final hasGit = validRoots.any((r) => r.isGitRepo);
    return <String>{
      ...base,
      ...SpecForgeToolRegistry.codebaseFileToolNames,
      if (hasGit) ...SpecForgeToolRegistry.codebaseGitToolNames,
    };
  }

  /// Guide statique partagé pour les tours d'intervenants.
  static String get participantStaticGuide =>
      participantStaticGuideFor(toolNames);

  /// Guide statique pour un tour d'intervenant filtré sur [allowedTools].
  static String participantStaticGuideFor(Set<String> allowedTools) =>
      '$_participantOutputGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: allowedTools)}';

  /// Guide statique partagé pour le tour final Facilitateur / Synthèse.
  static String get synthesisStaticGuide => synthesisStaticGuideFor(toolNames);

  /// Guide statique pour le tour Facilitateur filtré sur [allowedTools].
  static String synthesisStaticGuideFor(Set<String> allowedTools) =>
      '$_synthesisOutputGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: allowedTools)}';

  static const String _participantOutputGuide = r'''
FORMAT DE RÉPONSE JSON STRICT (INTERVENANT THREE AMIGOS) :
Renvoie UNIQUEMENT un objet JSON valide (aucun texte hors JSON), avec "message" EN PREMIER :
{
  "message": "Ton intervention concise et structurée en français (120 à 250 mots max), en réagissant aux intervenants précédents sans les répéter.",
  "askUser": {
    "title": "Arbitrage rapide requis (optionnel — mettre askUser à null si aucun point bloquant)",
    "description": "Pourquoi ton rôle a besoin de cette décision avant de poursuivre.",
    "questions": [
      {
        "id": "q1",
        "title": "Question courte et précise ?",
        "description": "Impact concret de la réponse sur le brief.",
        "type": "single|multi|boolean|text",
        "options": ["Option A", "Option B"],
        "allowOther": true,
        "default": "Option A",
        "required": false
      }
    ]
  },
  "specPatch": {
    "keyPoints": [
      "Point concret à intégrer dans le brief (règle, contrat, scénario, recommandation de découpage multi-tickets...)"
    ],
    "openQuestions": [
      "Question ouverte éventuelle à clarifier (liste vide si aucune)"
    ],
    "risksIdentified": [
      "Risque ou cas limite concret identifié sous ton prisme (liste vide si aucun)"
    ]
  }
}
RÈGLES `askUser` (INTERVENANT) :
- Mettre `"askUser": null` dans la majorité des cas si tu peux avancer raisonnablement ou si un autre intervenant peut éclaircir le point.
- N'utilise `"askUser"` (1 à 3 questions max, avec `"default"` obligatoire et `"allowOther": true` sur les questions `single`/`multi`/`boolean`) QUE si un choix métier/technique réellement bloquant sous ton prisme nécessite une réponse humaine immédiate avant la suite de la table ronde.
- Ne repose JAMAIS une question déjà répondue ou marquée « Question rejetée (ignorée) » dans le transcript.
''';

  static const String _synthesisOutputGuide = r'''
FORMAT DE RÉPONSE JSON STRICT (FACILITATEUR THREE AMIGOS — SYNTHÈSE DU BRIEF) :
Renvoie UNIQUEMENT un objet JSON valide (aucun texte hors JSON), avec "message" EN PREMIER :
{
  "message": "Synthèse exécutive claire en français résumant les décisions, consensus, éventuelle recommandation de découpage et points à arbitrer issus des échanges.",
  "askUser": {
    "title": "Points à arbitrer avant finalisation du brief (mettre askUser à null si le brief est prêt)",
    "description": "Arbitrages consolidés issus de la table ronde.",
    "questions": [
      {
        "id": "q1",
        "title": "Question d'arbitrage ?",
        "description": "Conséquence de chaque choix sur le périmètre ou le découpage.",
        "type": "single|multi|boolean|text",
        "options": ["Option recommandée", "Alternative"],
        "allowOther": true,
        "default": "Option recommandée",
        "required": false
      }
    ]
  },
  "specPatch": {
    "summary": "Résumé en 2 à 4 phrases de l'enrichissement apporté au brief.",
    "title": "Titre affiné uniquement s'il gagne en clarté (sinon omettre ou conserver l'existant)",
    "description": "Brief complet et structuré (Contexte, Objectif, Périmètre inclus/exclu, Impacts techniques & UX, Points d'attention) fusionnant le ticket initial et les apports des intervenants.",
    "acceptanceCriteria": "Critères d'acceptation vérifiables et scénarios Given/When/Then consolidés.",
    "triageNotes": "Arbitrages, hypothèses, risques majeurs, garde-fous et justification impact/complexité/risque.",
    "type": "incident|defect|productEnhancement|technicalEnhancement|technicalDebt|architecture|aiInitiative",
    "impact": {
      "business": "low|medium|high|critical",
      "technical": "low|medium|high|critical"
    },
    "complexity": "low|medium|high",
    "risk": "low|medium|high",
    "slaTargetHours": 24,
    "tags": ["tag-pertinent"],
    "subtasks": [
      { "title": "Action concrète issue de la discussion", "owner": "Dev|QA|PO|Archi|UX|Sec|SRE" }
    ],
    "scope": {
      "level": "global|domain|environment|service",
      "domainIds": ["id_ou_code_du_catalogue"],
      "environmentIds": ["id_ou_code_du_catalogue"],
      "serviceIds": ["id_ou_code_du_catalogue"],
      "itLayers": ["infrastructure|network|database|messaging|backend|frontend|security|observability"],
      "scopeNotes": "Précisions de périmètre SI"
    },
    "typeDetails": {
      "businessValue": "...",
      "targetUsers": "...",
      "successMetrics": "...",
      "architecturalDrivers": "...",
      "impactedContracts": "...",
      "migrationStrategy": "...",
      "currentPainPoint": "...",
      "targetApproach": "...",
      "reproductionSteps": "...",
      "expectedBehavior": "...",
      "actualBehavior": "...",
      "workaround": "...",
      "rootCause": "...",
      "aiUseCase": "...",
      "dataPrivacyPii": "...",
      "humanInTheLoop": true,
      "evaluationMetrics": "..."
    },
    "openQuestions": [
      "Question encore ouverte nécessitant un arbitrage humain"
    ],
    "splitProposal": {
      "recommended": true,
      "rationale": "Justification synthétique du découpage (ex. 2+ domaines SI impactés, complexité élevée ou livrables déployables indépendamment).",
      "triggers": ["multi_domains", "high_complexity"],
      "suggestedParentAction": "keepAsUmbrella|markPlanned|closeAsSplit",
      "tickets": [
        {
          "tempId": "split_1",
          "title": "Titre autonome et actionnable du ticket découpé 1",
          "rationale": "Périmètre isolé (ex. Domaine Facturation — contrat API & persistance)",
          "description": "Brief complet et autonome pour ce sous-ticket.",
          "acceptanceCriteria": "Critères Given/When/Then propres à ce sous-ticket.",
          "triageNotes": "Risques et points de vigilance propres à ce sous-ticket.",
          "type": "productEnhancement|technicalEnhancement|architecture|...",
          "impact": { "business": "medium", "technical": "medium" },
          "complexity": "low|medium|high",
          "risk": "low|medium|high",
          "ownerRole": "Équipe / rôle propriétaire suggéré",
          "tags": ["domaine-x"],
          "subtasks": [
            { "title": "Sous-tâche concrète propre à ce ticket", "owner": "Dev" }
          ],
          "scope": {
            "level": "domain|service|environment|global",
            "domainIds": ["id_ou_code_du_catalogue"],
            "environmentIds": [],
            "serviceIds": ["id_ou_code_du_catalogue"],
            "itLayers": ["backend"],
            "scopeNotes": "Périmètre ciblé"
          },
          "dependsOn": []
        }
      ]
    }
  }
}
RÈGLES IMPORTANTES :
- N'invente pas d'identifiants de domaines/services hors du catalogue fourni.
- Ne perds aucune information utile déjà présente sur le ticket : enrichis et structure.
- Ne remplis dans `typeDetails` que les clés pertinentes pour le `type` du ticket.
- Omettre `slaTargetHours` si non pertinent (ex. hors Incident/Defect).
- Omettre `splitProposal` (ou mettre `"recommended": false`) si le ticket reste cohérent, mono-domaine et maîtrisable en un seul ticket. Si un découpage est recommandé, fournir au moins 2 tickets autonomes avec `tempId` unique (`split_1`, `split_2`, ...) et renseigner `dependsOn` lorsque l'ordre d'exécution compte.
- Si tu poses des questions structurées via `"askUser"` (2 à 4 questions max, avec `"default"` obligatoire et `"allowOther": true` sur les choix), tu peux mettre `"specPatch": null` (ou conserver une première proposition). Dès que les informations suffisent ou après réception des réponses utilisateur, mets `"askUser": null` et produis le `"specPatch"` complet. Ne repose jamais une question déjà répondue ou rejetée.
''';

  /// Construit l'instruction système dédiée à l'intervenant [participant].
  static String buildParticipantSystemInstruction(
    ThreeAmigosParticipant participant, {
    required RequestsBacklogScope scope,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
  }) {
    final validRoots = codebaseRoots.where((r) => r.existsOnDisk).toList();
    final canInspectCode =
        validRoots.isNotEmpty && participantHasCodebaseAccess(participant);
    final codeRule = canInspectCode
        ? '''
5. **Inspection du code source local (lecture seule)** : tu disposes des outils codebase (`get_codebase_overview`, `find_files`, `search_code`, `read_file_lines`, `get_file_outline`${validRoots.any((r) => r.isGitRepo) ? ', `get_git_log`, `get_git_diff`' : ''}). Utilise-les de façon ciblée (overview/search avant read) pour vérifier l’implémentation réelle au lieu de supposer. Cite systématiquement `chemin/fichier:ligne` et les symboles clés vérifiés dans tes `keyPoints` et `risksIdentified` afin que les intervenants suivants et le Facilitateur puissent s’appuyer dessus sans répéter tes recherches.
'''
        : '';
    final nextRuleIndex = canInspectCode ? 6 : 5;
    return '''
Tu participes à un atelier collaboratif **Three Amigos** dans l'espace **${scope.label}** (${scope.shortLabel}).

TON RÔLE EXCLUSIF : **${participant.name}** (${participant.role}).
TON ANGLE D'ANALYSE PRIORITAIRE : ${participant.focusPrompt}

RÈGLES DE PRISE DE PAROLE :
1. Exprime-toi uniquement depuis la perspective de **${participant.name}** en apportant une vraie valeur ajoutée concrète pour compléter le brief du ticket.
2. Si d'autres intervenants ont déjà parlé avant toi, rebondis sur leurs points (complète, nuance, challenge ou lève une zone d'ombre) sans paraphraser ce qui a déjà été dit.
3. Reste concret, actionnable et ancré dans le SI du workspace fourni (domaines, services, environnements, ADR, glossaire).
4. **Évaluation du découpage multi-tickets** : si le ticket impacte **au moins 2 domaines métier/SI** (ou plusieurs services autonomes aux cycles de livraison distincts), présente une **complexité élevée (`high`)**, ou mélange un prérequis structurant et des incréments livrables séparément, signale-le explicitement et propose un axe de découpage concret (par domaine, contrat ou incrément MVP).
$codeRule$nextRuleIndex. Ne modifie rien directement : tu contribues à la discussion ; un Facilitateur consolidera ensuite le brief final et la proposition éventuelle de découpage.
${nextRuleIndex + 1}. Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un JSON strict conforme au guide (avec `"message"` en premier et `"specPatch"` contenant `keyPoints`, `openQuestions`, `risksIdentified`).
''';
  }

  /// Construit l'instruction système du Facilitateur chargé de la synthèse finale.
  static String buildSynthesisSystemInstruction({
    required RequestsBacklogScope scope,
  }) =>
      '''
Tu es le **Facilitateur Three Amigos** dans l'espace **${scope.label}** (${scope.shortLabel}).

Ta mission est de synthétiser l'ensemble des tours de parole des intervenants afin de produire une **proposition complète, cohérente et actionnable d'enrichissement du brief du ticket** (et, si pertinent, une **recommandation structurée de découpage en plusieurs tickets**) que l'utilisateur pourra prévisualiser et appliquer en un clic.

RÈGLES DE SYNTHÈSE :
1. Fusionne le ticket initial avec tous les apports pertinents de chaque intervenant (valeur métier, découpage technique, critères d'acceptation & cas limites, architecture, UX, sécurité, SRE/FinOps, data/IA…).
2. Résous les ambiguïtés tranchées pendant la discussion et isole clairement les rares questions restant ouvertes dans `openQuestions`.
3. Rédige une `description` claire et structurée, des `acceptanceCriteria` vérifiables (scénarios Given/When/Then si pertinent), des `triageNotes` synthétiques (risques + justification de la qualification), et une liste réaliste de `subtasks` concrètes.
4. Ajuste la qualification (`impact.business`, `impact.technical`, `complexity`, `risk`) uniquement si la discussion met en évidence un niveau plus juste.
5. **Recommandation de découpage multi-tickets (`splitProposal`)** : évalue systématiquement si le ticket devrait être scindé en plusieurs tickets autonomes. Produis `"splitProposal": { "recommended": true, ... }` (avec au moins 2 tickets dans `tickets`) dès que l'un de ces critères est constaté :
   - **Multi-domaines** (`multi_domains`) : au moins **2 domaines** du catalogue SI (ou ≥ 3 services autonomes) sont impactés avec des responsabilités ou déploiements distincts ;
   - **Complexité élevée** (`high_complexity`) : la complexité est `high` ou la taille du changement expose à un risque élevé si livré en un seul bloc ;
   - **Livrables indépendants** (`independent_deliverables`) : un prérequis technique/architecture (contrat API, migration, ADR) ou un MVP prioritaire peut être livré séparément.
   Chaque ticket de `splitProposal.tickets` doit avoir son propre `scope` ciblé (domaine/service), ses propres critères d'acceptation, sous-tâches, qualification et éventuelles dépendances (`dependsOn` référençant les `tempId` prérequis). Si un seul ticket suffit, omettre `splitProposal` ou renseigner `"recommended": false`.
6. Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un JSON strict conforme au guide (avec `"message"` en premier et `"specPatch"` contenant la proposition structurée).
''';

  /// Construit le prompt utilisateur d'un tour d'intervenant.
  static String buildParticipantTurnPrompt({
    required RunRequest request,
    required RequestsBacklogScope scope,
    required ThreeAmigosParticipant participant,
    required List<ThreeAmigosParticipant> allParticipants,
    required int roundNumber,
    required int totalRounds,
    required int participantPosition,
    required List<ThreeAmigosTurn> previousTurns,
    required String goalNotes,
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
    SpecForgeProject? activeProject,
    List<SpecProjectSummary> recentProjects = const <SpecProjectSummary>[],
    CompanyGlossary? companyGlossary,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
    bool allowInteractiveQuestions = true,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'ATELIER THREE AMIGOS — ${scope.label.toUpperCase()} — '
        'TOUR $roundNumber/$totalRounds · INTERVENANT $participantPosition/${allParticipants.length}',
      )
      ..writeln(
        'Intervenant actif : ${participant.name} (${participant.role})',
      )
      ..writeln(
        'Table ronde complète (${allParticipants.length}) : '
        '${allParticipants.map((p) => '${p.name} (${p.role})').join(', ')}',
      );
    if (goalNotes.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('OBJECTIF / FOCUS DEMANDÉ PAR L’UTILISATEUR :')
        ..writeln(goalNotes.trim());
    }

    _writeCodebaseContext(
      buf,
      codebaseRoots: codebaseRoots,
      canInspectCode: participantHasCodebaseAccess(participant),
    );
    _writeWorkspaceContext(
      buf,
      domainCatalog: domainCatalog,
      adrCatalog: adrCatalog,
      activeProject: activeProject,
      recentProjects: recentProjects,
      companyGlossary: companyGlossary,
    );
    _writeTicketContext(buf, request);
    _writeTranscript(buf, previousTurns);

    buf
      ..writeln()
      ..writeln(
        'CONSIGNE POUR CE TOUR (${participant.name}) : '
        'Apporte ta contribution ciblée pour enrichir le brief de ${request.code} '
        'et répondre aux points des tours précédents le cas échéant.',
      )
      ..writeln(
        _interactiveQuestionDirective(
          isSynthesis: false,
          allowInteractiveQuestions: allowInteractiveQuestions,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );
    return buf.toString();
  }

  static void _writeCodebaseContext(
    StringBuffer buf, {
    required List<CodebaseSourceRoot> codebaseRoots,
    required bool canInspectCode,
  }) {
    final validRoots = codebaseRoots.where((r) => r.existsOnDisk).toList();
    if (validRoots.isEmpty) return;
    buf.writeln();
    if (canInspectCode) {
      buf.writeln('CODE SOURCE LOCAL ATTACHÉ (LECTURE SEULE — OUTILS ACTIFS) :');
      for (final root in validRoots) {
        final origin = root.serviceName != null && root.serviceName!.isNotEmpty
            ? 'service SI « ${root.serviceName} »'
            : 'dossier attaché au ticket';
        final gitBadge = root.isGitRepo ? 'Git disponible' : 'hors Git';
        buf.writeln(
          '- rootId="${root.id}" · ${root.label} ($origin · $gitBadge)',
        );
      }
      buf.writeln(
        'Utilise `get_codebase_overview` puis `search_code` / `find_files` / `get_file_outline` puis `read_file_lines` (et cite `chemin/fichier:ligne` dans tes constats).',
      );
    } else {
      buf.writeln(
        'CODE SOURCE LOCAL ATTACHÉ : ${validRoots.map((r) => r.label).join(', ')} '
        '(inspectable par les intervenants techniques de la table ronde ; appuie-toi sur leurs constats cités dans le transcript).',
      );
    }
  }

  /// Construit le prompt utilisateur du tour final Facilitateur / Synthèse.
  static String buildSynthesisTurnPrompt({
    required RunRequest request,
    required RequestsBacklogScope scope,
    required List<ThreeAmigosParticipant> allParticipants,
    required List<ThreeAmigosTurn> allTurns,
    required String goalNotes,
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
    SpecForgeProject? activeProject,
    List<SpecProjectSummary> recentProjects = const <SpecProjectSummary>[],
    CompanyGlossary? companyGlossary,
    bool allowInteractiveQuestions = true,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'ATELIER THREE AMIGOS — ${scope.label.toUpperCase()} — SYNTHÈSE FINALE DU BRIEF',
      )
      ..writeln(
        'Intervenants ayant participé (${allParticipants.length}) : '
        '${allParticipants.map((p) => '${p.name} (${p.role})').join(', ')}',
      );
    if (goalNotes.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('OBJECTIF / FOCUS INITIAL :')
        ..writeln(goalNotes.trim());
    }

    _writeWorkspaceContext(
      buf,
      domainCatalog: domainCatalog,
      adrCatalog: adrCatalog,
      activeProject: activeProject,
      recentProjects: recentProjects,
      companyGlossary: companyGlossary,
    );
    _writeTicketContext(buf, request);
    _writeTranscript(buf, allTurns);

    buf
      ..writeln()
      ..writeln(
        'CONSIGNE FINALE (FACILITATEUR) : '
        'Consolide tous les apports de cette discussion en une synthèse claire (`message`) '
        'et une proposition structurée (`specPatch`) permettant de compléter le brief du ticket ${request.code}.',
      )
      ..writeln(
        _interactiveQuestionDirective(
          isSynthesis: true,
          allowInteractiveQuestions: allowInteractiveQuestions,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );
    return buf.toString();
  }

  static String _interactiveQuestionDirective({
    required bool isSynthesis,
    required bool allowInteractiveQuestions,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
  }) {
    if (forceFollowUpQuestions) {
      return isSynthesis
          ? 'QUESTIONS INTERACTIVES DEMANDÉES : Pose impérativement 2 à 4 nouvelles questions '
                'd’arbitrage ciblées et non redondantes via `"askUser"` (avec `"default"` obligatoire '
                'et `"allowOther": true` sur chaque question à choix, sans répéter les questions déjà '
                'répondues ou rejetées), et mets `"specPatch": null` sur ce tour.'
          : 'QUESTIONS INTERACTIVES DEMANDÉES : Pose impérativement 1 à 3 nouvelles questions '
                'complémentaires ciblées sous ton prisme via `"askUser"` (avec `"default"` obligatoire '
                'et `"allowOther": true` sur chaque question à choix, sans répéter les questions déjà '
                'répondues ou rejetées).';
    }
    if (!allowInteractiveQuestions || afterAskUserReply) {
      return 'QUESTIONNEMENT INTERACTIF DÉSACTIVÉ POUR CE TOUR : INTERDICTION d’utiliser `"askUser"` '
          '(`"askUser": null` obligatoire). Intègre les éléments déjà fournis et produis directement '
          'ta contribution complète.';
    }
    return isSynthesis
        ? 'QUESTIONNEMENT INTERACTIF AUTORISÉ : Si des arbitrages majeurs non tranchés empêchent '
              'encore de finaliser un brief fiable, consolide 2 à 4 questions structurées dans `"askUser"` '
              '(avec `"default"` et `"allowOther": true` sur les choix). Si le contexte suffit, mets '
              '`"askUser": null` et produis directement le `"specPatch"` complet.'
        : 'QUESTIONNEMENT INTERACTIF AUTORISÉ : Si un point bloquant sous ton rôle exige impérativement '
              'une décision humaine immédiate avant la suite du tour de table, pose 1 à 3 questions courtes '
              'dans `"askUser"` (avec `"default"` et `"allowOther": true` sur les choix). Sinon mets '
              '`"askUser": null`.';
  }

  /// Décode la réponse [response] d'un intervenant en [ThreeAmigosTurnDraft].
  static ThreeAmigosTurnDraft parseParticipantResponse(
    SpecAgentResponse response,
  ) {
    final map = _extractPayloadMap(response);
    final rawMessage = response.message.trim().isNotEmpty
        ? response.message.trim()
        : (map['message'] as String? ?? '').trim();
    return ThreeAmigosTurnDraft(
      message: rawMessage.isEmpty ? '(Contribution vide)' : rawMessage,
      keyPoints: _readStrings(map['keyPoints']),
      openQuestions: _readStrings(map['openQuestions']),
      risksIdentified: _readStrings(map['risksIdentified']),
      askUser: response.askUser,
    );
  }

  /// Décode la réponse [response] du Facilitateur en `(message, proposal, askUser)`.
  static ({
    String message,
    ThreeAmigosBriefProposal proposal,
    VibeAskUserRequest? askUser,
  })
  parseSynthesisResponse(SpecAgentResponse response) {
    final map = _extractPayloadMap(response);
    final rawProposal = map['briefProposal'] is Map
        ? Map<String, Object?>.from(map['briefProposal'] as Map)
        : map;
    final proposal = ThreeAmigosBriefProposal.fromJson(rawProposal);
    final askUser = response.askUser;
    final message = response.message.trim().isNotEmpty
        ? response.message.trim()
        : (askUser != null
              ? 'Quelques précisions sont nécessaires avant de finaliser le brief.'
              : (proposal.summary.isNotEmpty
                    ? proposal.summary
                    : 'Synthèse Three Amigos prête à être appliquée au ticket.'));
    return (message: message, proposal: proposal, askUser: askUser);
  }

  /// Fusionne sélectivement les sections [selectedSections] de [proposal] dans
  /// [request], sans perte d'information et avec résolution des références SI.
  static RunRequest applyProposalToRequest(
    RunRequest request,
    ThreeAmigosBriefProposal proposal, {
    required Set<String> selectedSections,
    required DomainCatalog domainCatalog,
  }) {
    var next = request;

    if (selectedSections.contains(ThreeAmigosProposalSection.title) &&
        proposal.title != null &&
        proposal.title!.trim().isNotEmpty) {
      next = next.copyWith(title: proposal.title!.trim());
    }

    if (selectedSections.contains(ThreeAmigosProposalSection.description) &&
        proposal.description != null &&
        proposal.description!.trim().isNotEmpty) {
      next = next.copyWith(description: proposal.description!.trim());
    }

    if (selectedSections.contains(
          ThreeAmigosProposalSection.acceptanceCriteria,
        ) &&
        proposal.acceptanceCriteria != null &&
        proposal.acceptanceCriteria!.trim().isNotEmpty) {
      next = next.copyWith(
        acceptanceCriteria: proposal.acceptanceCriteria!.trim(),
      );
    }

    if (selectedSections.contains(ThreeAmigosProposalSection.triageNotes) &&
        proposal.triageNotes != null &&
        proposal.triageNotes!.trim().isNotEmpty) {
      next = next.copyWith(triageNotes: proposal.triageNotes!.trim());
    }

    if (selectedSections.contains(ThreeAmigosProposalSection.qualification) &&
        proposal.hasQualificationChanges) {
      final nextType = proposal.typeName != null &&
              proposal.typeName!.trim().isNotEmpty
          ? RunRequestType.fromJson(proposal.typeName)
          : next.type;
      final nextImpact = RunRequestImpact(
        business: proposal.businessImpact != null
            ? RunImpactLevel.fromJson(proposal.businessImpact)
            : next.impact.business,
        technical: proposal.technicalImpact != null
            ? RunImpactLevel.fromJson(proposal.technicalImpact)
            : next.impact.technical,
      );
      final nextComplexity = proposal.complexity != null
          ? RunRequestLevel.fromJson(proposal.complexity)
          : next.complexity;
      final nextRisk = proposal.risk != null
          ? RunRequestLevel.fromJson(proposal.risk)
          : next.risk;
      next = next.copyWith(
        type: nextType,
        impact: nextImpact,
        complexity: nextComplexity,
        risk: nextRisk,
        slaTargetHours: proposal.slaTargetHours ?? next.slaTargetHours,
      );
    }

    if (selectedSections.contains(ThreeAmigosProposalSection.tags) &&
        proposal.tags.isNotEmpty) {
      final mergedTags = <String>[...next.tags];
      final seen = {for (final t in mergedTags) t.toLowerCase()};
      for (final tag in proposal.tags) {
        final clean = tag.trim();
        if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
          mergedTags.add(clean);
        }
      }
      next = next.copyWith(tags: mergedTags);
    }

    if (selectedSections.contains(ThreeAmigosProposalSection.subtasks) &&
        proposal.subtasks.isNotEmpty) {
      final merged = <RunRequestSubtask>[...next.subtasks];
      final existingTitles = {
        for (final s in merged) s.title.trim().toLowerCase(),
      };
      for (final item in proposal.subtasks) {
        final clean = item.title.trim();
        if (clean.isEmpty) continue;
        if (existingTitles.add(clean.toLowerCase())) {
          merged.add(
            RunRequestSubtask(
              id: 'sub_${shortid.generate()}',
              title: clean,
              owner: item.owner.trim(),
            ),
          );
        }
      }
      next = next.copyWith(subtasks: merged);
    }

    if (selectedSections.contains(ThreeAmigosProposalSection.scope) &&
        proposal.scopeJson != null &&
        proposal.scopeJson!.isNotEmpty) {
      next = next.copyWith(
        scope: _mergeScope(next.scope, proposal.scopeJson!, domainCatalog),
      );
    }

    if (selectedSections.contains(ThreeAmigosProposalSection.typeDetails) &&
        proposal.typeDetailsJson != null &&
        proposal.typeDetailsJson!.isNotEmpty) {
      next = next.copyWith(
        typeDetails: _mergeTypeDetails(
          next.typeDetails,
          proposal.typeDetailsJson!,
        ),
      );
    }

    return next;
  }

  /// Détecte les signaux objectifs sur [request] indiquant qu'un découpage en
  /// plusieurs tickets mérite d'être évalué (≥ 2 domaines, ≥ 3 services,
  /// complexité élevée, ou grand nombre de sous-tâches).
  static List<String> detectSplitSignals(RunRequest request) {
    final signals = <String>[];
    if (request.scope.domainIds.length >= 2) {
      signals.add('${request.scope.domainIds.length} domaines impactés');
    }
    if (request.scope.serviceIds.length >= 3) {
      signals.add('${request.scope.serviceIds.length} services impactés');
    }
    if (request.complexity == RunRequestLevel.high) {
      signals.add('complexité élevée');
    }
    if (request.subtasks.length >= 6) {
      signals.add('${request.subtasks.length} sous-tâches');
    }
    return signals;
  }

  /// Construit le catalogue mis à jour et les nouveaux tickets issus de la
  /// proposition de découpage [splitProposal] pour les brouillons [selectedTempIds].
  ///
  /// Crée séquentiellement les codes `REQ-xxx`, résout les périmètres SI par
  /// rapport à [domainCatalog], relie chaque ticket créé au ticket parent
  /// (`relatesTo`), câble les dépendances inter-tickets (`isBlockedBy`), et
  /// applique [parentAction] sur [parentRequest].
  static ({
    RunCatalog catalog,
    RunRequest parent,
    List<RunRequest> created,
  })
  buildSplitRequests({
    required RunCatalog catalog,
    required RunRequest parentRequest,
    required ThreeAmigosSplitProposal splitProposal,
    required Set<String> selectedTempIds,
    required DomainCatalog domainCatalog,
    required ThreeAmigosSplitParentAction parentAction,
    required String author,
    DateTime? now,
  }) {
    final timestamp = (now ?? DateTime.now()).toUtc();
    final selectedDrafts = <ThreeAmigosSplitTicketDraft>[
      for (final draft in splitProposal.tickets)
        if (selectedTempIds.contains(draft.tempId) &&
            draft.title.trim().isNotEmpty)
          draft,
    ];
    if (selectedDrafts.isEmpty) {
      return (
        catalog: catalog,
        parent: parentRequest,
        created: const <RunRequest>[],
      );
    }

    var workingCatalog = catalog;
    final tempIdToRequestId = <String, String>{};
    final draftIds = <String>[];
    final allocatedCodes = <String>[];

    // 1. Alloue les identifiants et codes séquentiels sans collision.
    for (final draft in selectedDrafts) {
      final newId = 'req_${shortid.generate()}';
      final nextCode = workingCatalog.nextRequestCode();
      tempIdToRequestId[draft.tempId] = newId;
      draftIds.add(newId);
      allocatedCodes.add(nextCode);
      // Réserve le code dans workingCatalog avec un placeholder léger qui sera remplacé juste après.
      workingCatalog = workingCatalog.upsertRequest(
        RunRequest(
          id: newId,
          code: nextCode,
          title: draft.title.trim(),
          createdAt: timestamp,
          updatedAt: timestamp,
        ),
      );
    }

    // 2. Construit les tickets complets avec scope, sous-tâches et relations typées.
    final created = <RunRequest>[];
    for (var i = 0; i < selectedDrafts.length; i++) {
      final draft = selectedDrafts[i];
      final newId = draftIds[i];
      final code = allocatedCodes[i];

      final resolvedScope =
          (draft.scopeJson != null && draft.scopeJson!.isNotEmpty)
          ? _mergeScope(RunTaskScope.empty, draft.scopeJson!, domainCatalog)
          : parentRequest.scope;

      final mergedTags = <String>[];
      final seenTags = <String>{};
      for (final tag in <String>[...parentRequest.tags, ...draft.tags]) {
        final clean = tag.trim();
        if (clean.isNotEmpty && seenTags.add(clean.toLowerCase())) {
          mergedTags.add(clean);
        }
      }

      final subtasks = <RunRequestSubtask>[
        for (final s in draft.subtasks)
          if (s.title.trim().isNotEmpty)
            RunRequestSubtask(
              id: 'sub_${shortid.generate()}',
              title: s.title.trim(),
              owner: s.owner.trim(),
            ),
      ];

      final relations = <RunRequestRelation>[
        RunRequestRelation(
          targetRequestId: parentRequest.id,
          kind: RunRequestLinkKind.relatesTo,
        ),
      ];
      final seenDeps = <String>{};
      for (final depTempId in draft.dependsOn) {
        final depReqId = tempIdToRequestId[depTempId];
        if (depReqId != null &&
            depReqId != newId &&
            seenDeps.add(depReqId)) {
          relations.add(
            RunRequestRelation(
              targetRequestId: depReqId,
              kind: RunRequestLinkKind.isBlockedBy,
            ),
          );
        }
      }

      final effectiveType =
          (draft.typeName != null && draft.typeName!.trim().isNotEmpty)
          ? RunRequestType.fromJson(draft.typeName)
          : parentRequest.type;
      final effectiveImpact = RunRequestImpact(
        business: draft.businessImpact != null
            ? RunImpactLevel.fromJson(draft.businessImpact)
            : parentRequest.impact.business,
        technical: draft.technicalImpact != null
            ? RunImpactLevel.fromJson(draft.technicalImpact)
            : parentRequest.impact.technical,
      );
      final effectiveComplexity = draft.complexity != null
          ? RunRequestLevel.fromJson(draft.complexity)
          : RunRequestLevel.medium;
      final effectiveRisk = draft.risk != null
          ? RunRequestLevel.fromJson(draft.risk)
          : parentRequest.risk;

      final triageParts = <String>[
        if (draft.rationale.trim().isNotEmpty)
          'Découpage Three Amigos depuis ${parentRequest.code} : ${draft.rationale.trim()}',
        if (draft.triageNotes.trim().isNotEmpty) draft.triageNotes.trim(),
      ];

      final ticket = RunRequest(
        id: newId,
        code: code,
        title: draft.title.trim(),
        description: draft.description.trim().isNotEmpty
            ? draft.description.trim()
            : (draft.rationale.trim().isNotEmpty
                  ? draft.rationale.trim()
                  : 'Ticket issu du découpage Three Amigos de ${parentRequest.displayLabel}.'),
        type: effectiveType,
        impact: effectiveImpact,
        complexity: effectiveComplexity,
        risk: effectiveRisk,
        status: RunRequestStatus.newRequest,
        requester: parentRequest.requester,
        ownerRole: draft.ownerRole.trim().isNotEmpty
            ? draft.ownerRole.trim()
            : parentRequest.ownerRole,
        tags: mergedTags,
        scope: resolvedScope,
        acceptanceCriteria: draft.acceptanceCriteria.trim(),
        triageNotes: triageParts.join('\n\n'),
        subtasks: subtasks,
        links: RunRequestLinks(
          projectId: parentRequest.links.projectId,
          initiativeId: parentRequest.links.initiativeId,
          adrIds: parentRequest.links.adrIds,
          relations: relations,
        ),
        activities: <RunRequestActivityEntry>[
          RunRequestActivityEntry(
            id: 'act_${shortid.generate()}',
            kind: RunRequestActivityKind.threeAmigos,
            author: author,
            message:
                'Ticket créé par découpage Three Amigos depuis ${parentRequest.displayLabel}.',
            timestamp: timestamp,
          ),
        ],
        createdAt: timestamp,
        updatedAt: timestamp,
        statusChangedAt: timestamp,
      );
      ticket.validate();
      workingCatalog = workingCatalog.upsertRequest(ticket);
      created.add(ticket);
    }

    // 3. Met à jour le ticket parent selon [parentAction].
    final createdSummary = created
        .map((r) => '${r.code} « ${r.title} »')
        .join(', ');
    final nextParentStatus = switch (parentAction) {
      ThreeAmigosSplitParentAction.keepAsUmbrella => parentRequest.status,
      ThreeAmigosSplitParentAction.markPlanned => RunRequestStatus.planned,
      ThreeAmigosSplitParentAction.closeAsSplit => RunRequestStatus.rejected,
    };
    final statusChanged = nextParentStatus != parentRequest.status;
    final splitNote =
        'Découpage Three Amigos (${parentAction.label}) → $createdSummary.';
    final nextTriageNotes = parentRequest.triageNotes.trim().isEmpty
        ? splitNote
        : '${parentRequest.triageNotes.trim()}\n\n$splitNote';

    final updatedParent = parentRequest.copyWith(
      status: nextParentStatus,
      statusChangedAt: statusChanged ? timestamp : parentRequest.statusChangedAt,
      triageNotes: nextTriageNotes,
      activities: <RunRequestActivityEntry>[
        ...parentRequest.activities,
        RunRequestActivityEntry(
          id: 'act_${shortid.generate()}',
          kind: RunRequestActivityKind.threeAmigos,
          author: author,
          message:
              'Ticket découpé en ${created.length} ticket(s) (${created.map((r) => r.code).join(', ')}) · Action parent : ${parentAction.label}.',
          timestamp: timestamp,
        ),
      ],
      updatedAt: timestamp,
    );
    updatedParent.validate();
    workingCatalog = workingCatalog.upsertRequest(updatedParent);

    return (catalog: workingCatalog, parent: updatedParent, created: created);
  }

  static void _writeWorkspaceContext(
    StringBuffer buf, {
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
    SpecForgeProject? activeProject,
    List<SpecProjectSummary> recentProjects = const <SpecProjectSummary>[],
    CompanyGlossary? companyGlossary,
  }) {
    final glossaryBlock = companyGlossary == null
        ? ''
        : SpecPromptBuilder.companyGlossaryBlock(companyGlossary);
    if (glossaryBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(glossaryBlock);
    }
    buf
      ..writeln()
      ..writeln('RÉFÉRENTIEL SI DU WORKSPACE :')
      ..writeln(
        '- Domaines (${domainCatalog.domains.length}) : '
        '${domainCatalog.domains.isEmpty ? '(aucun)' : domainCatalog.domains.map((d) => '${d.name} [id=${d.id}, code=${d.domainCode}]').join(', ')}',
      )
      ..writeln(
        '- Environnements (${domainCatalog.environments.length}) : '
        '${domainCatalog.environments.isEmpty ? '(aucun)' : domainCatalog.environments.map((e) => '${e.name} [id=${e.id}, code=${e.environmentCode}]').join(', ')}',
      )
      ..writeln(
        '- Applicatifs / Services (${domainCatalog.microservices.length}) : '
        '${domainCatalog.microservices.isEmpty ? '(aucun)' : domainCatalog.microservices.map((s) => '${s.name} [id=${s.id}, code=${s.serviceCode}]').join(', ')}',
      )
      ..writeln(
        '- ADR (${adrCatalog.records.length}) : '
        '${adrCatalog.records.isEmpty ? '(aucun)' : adrCatalog.records.take(12).map((a) => '${a.code} « ${a.title} »').join(' ; ')}',
      );
    if (activeProject != null) {
      buf.writeln(
        '- Projet Spec actif : ${activeProject.name} [id=${activeProject.id}]',
      );
    } else if (recentProjects.isNotEmpty) {
      buf.writeln(
        '- Projets Spec récents : ${recentProjects.take(5).map((p) => p.name).join(', ')}',
      );
    }
  }

  static void _writeTicketContext(StringBuffer buf, RunRequest request) {
    buf
      ..writeln()
      ..writeln('BRIEF ACTUEL DU TICKET À COMPLÉTER :')
      ..writeln(const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'code': request.code,
        'title': request.title,
        'type': request.type.name,
        'status': request.status.name,
        'impact': request.impact.toJson(),
        'complexity': request.complexity.name,
        'risk': request.risk.name,
        if (request.requester.isNotEmpty) 'requester': request.requester,
        if (request.ownerRole.isNotEmpty) 'ownerRole': request.ownerRole,
        'description': request.description,
        'acceptanceCriteria': request.acceptanceCriteria,
        'triageNotes': request.triageNotes,
        if (request.tags.isNotEmpty) 'tags': request.tags,
        'scope': request.scope.toJson(),
        if (request.subtasks.isNotEmpty)
          'subtasks': [for (final s in request.subtasks) s.toJson()],
        if (request.typeDetails != RunRequestTypeDetails.empty)
          'typeDetails': request.typeDetails.toJson(),
        if (request.slaTargetHours != null)
          'slaTargetHours': request.slaTargetHours,
      }));
    final splitSignals = detectSplitSignals(request);
    if (splitSignals.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'SIGNAL DE DÉCOUPAGE DÉTECTÉ SUR LE TICKET INITIAL : '
          '${splitSignals.join(', ')} — évaluez explicitement s’il convient de scinder ce ticket en plusieurs tickets autonomes (splitProposal).',
        );
    }
  }

  static void _writeTranscript(
    StringBuffer buf,
    List<ThreeAmigosTurn> turns,
  ) {
    buf
      ..writeln()
      ..writeln('TRANSCRIPTION DE LA DISCUSSION EN COURS (${turns.length} tour(s)) :');
    if (turns.isEmpty) {
      buf.writeln('(Aucun tour précédent — tu ouvres la discussion.)');
      return;
    }
    for (final turn in turns) {
      final header = turn.isHumanNote
          ? '[Tour ${turn.roundNumber} · PRÉCISION UTILISATEUR]'
          : (turn.isSynthesis
                ? '[Tour ${turn.roundNumber} · SYNTHÈSE FACILITATEUR]'
                : '[Tour ${turn.roundNumber} · ${turn.participantName} (${turn.participantRole})]');
      buf
        ..writeln()
        ..writeln(header)
        ..writeln(turn.message);
      if (turn.keyPoints.isNotEmpty) {
        buf.writeln('  • Points clés : ${turn.keyPoints.join(' | ')}');
      }
      if (turn.openQuestions.isNotEmpty) {
        buf.writeln('  • Questions ouvertes : ${turn.openQuestions.join(' | ')}');
      }
      if (turn.risksIdentified.isNotEmpty) {
        buf.writeln('  • Risques : ${turn.risksIdentified.join(' | ')}');
      }
      if (turn.askUser != null && turn.askUser!.questions.isNotEmpty) {
        final qTitles = turn.askUser!.questions.map((q) => q.title).join(' | ');
        final status = turn.askUserDismissed
            ? 'ignoré (valeurs par défaut)'
            : (turn.askUserAnswers != null ? 'répondu' : 'en attente');
        buf.writeln('  • Questionnaire interactif ($status) : $qTitles');
      }
    }
  }

  static Map<String, Object?> _extractPayloadMap(SpecAgentResponse response) {
    if (response.specPatch != null && response.specPatch!.isNotEmpty) {
      return response.specPatch!;
    }
    if (response.rawJson.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(response.rawJson);
        if (decoded is Map) {
          final map = Map<String, Object?>.from(decoded);
          if (map['specPatch'] is Map) {
            return Map<String, Object?>.from(map['specPatch'] as Map);
          }
          return map;
        }
      } catch (_) {}
    }
    return const <String, Object?>{};
  }

  static List<String> _readStrings(Object? raw) {
    if (raw is! List) return const <String>[];
    return [
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
  }

  static RunTaskScope _mergeScope(
    RunTaskScope current,
    Map<String, Object?> raw,
    DomainCatalog domainCatalog,
  ) {
    List<String> resolveIds(
      Object? listRaw,
      List<String> fallback,
      String? Function(String token) lookup,
    ) {
      if (listRaw is! List) return fallback;
      final out = <String>[];
      for (final item in listRaw) {
        if (item is! String) continue;
        final token = item.trim();
        if (token.isEmpty) continue;
        final resolved = lookup(token);
        if (resolved != null && !out.contains(resolved)) {
          out.add(resolved);
        }
      }
      return out;
    }

    final domainIds = resolveIds(raw['domainIds'], current.domainIds, (token) {
      final low = token.toLowerCase();
      for (final d in domainCatalog.domains) {
        if (d.id.toLowerCase() == low ||
            d.domainCode.toLowerCase() == low ||
            d.name.toLowerCase() == low) {
          return d.id;
        }
      }
      return null;
    });
    final envIds = resolveIds(
      raw['environmentIds'],
      current.environmentIds,
      (token) {
        final low = token.toLowerCase();
        for (final e in domainCatalog.environments) {
          if (e.id.toLowerCase() == low ||
              e.environmentCode.toLowerCase() == low ||
              e.name.toLowerCase() == low) {
            return e.id;
          }
        }
        return null;
      },
    );
    final serviceIds = resolveIds(raw['serviceIds'], current.serviceIds, (
      token,
    ) {
      final low = token.toLowerCase();
      for (final s in domainCatalog.microservices) {
        if (s.id.toLowerCase() == low ||
            s.serviceCode.toLowerCase() == low ||
            s.name.toLowerCase() == low) {
          return s.id;
        }
      }
      return null;
    });
    final itLayers = raw['itLayers'] is List
        ? <ItScopeLayer>[
            for (final item in (raw['itLayers'] as List))
              if (ItScopeLayer.fromJson(item) != null)
                ItScopeLayer.fromJson(item)!,
          ]
        : current.itLayers;

    return RunTaskScope(
      level: raw['level'] != null
          ? RunTaskScopeLevel.fromJson(raw['level'])
          : current.level,
      domainIds: domainIds,
      environmentIds: envIds,
      serviceIds: serviceIds,
      itLayers: itLayers,
      scopeNotes: raw['scopeNotes'] is String
          ? (raw['scopeNotes'] as String).trim()
          : current.scopeNotes,
    );
  }

  static RunRequestTypeDetails _mergeTypeDetails(
    RunRequestTypeDetails current,
    Map<String, Object?> raw,
  ) {
    String pick(String key, String fallback) {
      final v = raw[key];
      return v is String && v.trim().isNotEmpty ? v.trim() : fallback;
    }

    final rawEffort = raw['estimatedEffortDays'];
    final effort = rawEffort is num
        ? rawEffort.toDouble()
        : current.estimatedEffortDays;
    final rawHitl = raw['humanInTheLoop'];
    final hitl = rawHitl is bool ? rawHitl : current.humanInTheLoop;

    return RunRequestTypeDetails(
      incidentSeverity: pick('incidentSeverity', current.incidentSeverity),
      affectedUsers: pick('affectedUsers', current.affectedUsers),
      workaround: pick('workaround', current.workaround),
      rootCause: pick('rootCause', current.rootCause),
      reproductionSteps: pick('reproductionSteps', current.reproductionSteps),
      expectedBehavior: pick('expectedBehavior', current.expectedBehavior),
      actualBehavior: pick('actualBehavior', current.actualBehavior),
      affectedVersion: pick('affectedVersion', current.affectedVersion),
      businessValue: pick('businessValue', current.businessValue),
      targetUsers: pick('targetUsers', current.targetUsers),
      successMetrics: pick('successMetrics', current.successMetrics),
      currentPainPoint: pick('currentPainPoint', current.currentPainPoint),
      targetApproach: pick('targetApproach', current.targetApproach),
      estimatedEffortDays: effort,
      architecturalDrivers: pick(
        'architecturalDrivers',
        current.architecturalDrivers,
      ),
      impactedContracts: pick('impactedContracts', current.impactedContracts),
      migrationStrategy: pick('migrationStrategy', current.migrationStrategy),
      aiUseCase: pick('aiUseCase', current.aiUseCase),
      dataPrivacyPii: pick('dataPrivacyPii', current.dataPrivacyPii),
      humanInTheLoop: hitl,
      evaluationMetrics: pick('evaluationMetrics', current.evaluationMetrics),
    );
  }
}
