/// Moteur IA unifié du **Party Mode** (table ronde multi-personas) et de
/// l'**Advanced Elicitation** (challenge par lentilles) pour tous les ateliers
/// SpecForge ([WorkshopCollabAiEngine], [WorkshopCollabSynthesisDraft],
/// [WorkshopCollabElicitationDraft]).
///
/// Garantit une isolation stricte en **lecture seule** (aucun outil mutateur ni
/// patch direct) et compile des prompts de handoff sélectifs vers l'agent natif
/// de l'atelier.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeAskUserRequest;

import '../models/collab/elicitation_lens.dart';
import '../models/collab/workshop_collab_session.dart';
import '../models/collab/workshop_collab_target.dart';
import '../models/run/codebase_source_root.dart';
import '../models/run/three_amigos_session.dart';
import '../models/spec_ai_context_snapshot.dart';
import '../models/spec_forge_prism.dart';
import '../services/spec_mcp_server.dart';
import 'spec_app_tools.dart';
import 'spec_stream_parser.dart';
import 'three_amigos_ai.dart';

/// Résultat décodé d'une synthèse Facilitateur (Party Mode).
@immutable
class WorkshopCollabSynthesisDraft {
  /// Crée un brouillon de synthèse.
  const WorkshopCollabSynthesisDraft({
    required this.message,
    required this.synthesis,
    this.askUser,
  });

  /// Résumé narratif du Facilitateur.
  final String message;

  /// Synthèse structurée avec actions cochables, risques et questions ouvertes.
  final WorkshopCollabSynthesis synthesis;

  /// Questionnaire interactif optionnel posé par le Facilitateur.
  final VibeAskUserRequest? askUser;
}

/// Résultat décodé d'une passe d'Advanced Elicitation par lentille(s).
@immutable
class WorkshopCollabElicitationDraft {
  /// Crée un brouillon d'élicitation.
  const WorkshopCollabElicitationDraft({
    required this.message,
    required this.synthesis,
    this.keyPoints = const <String>[],
    this.risksIdentified = const <String>[],
    this.openQuestions = const <String>[],
    this.askUser,
  });

  /// Synthèse narrative du Challenger.
  final String message;

  /// Constats sourcés et actions cochables.
  final WorkshopCollabSynthesis synthesis;

  /// Points saillants résumés pour la carte de tour.
  final List<String> keyPoints;

  /// Risques majeurs détectés.
  final List<String> risksIdentified;

  /// Questions ouvertes restant à trancher.
  final List<String> openQuestions;

  /// Questionnaire interactif optionnel.
  final VibeAskUserRequest? askUser;
}

/// Construit les instructions système, prompts contextuels, parseurs JSON,
/// filtres lecture seule et prompts de handoff natif pour tous les ateliers.
abstract final class WorkshopCollabAiEngine {
  /// Plafond de caractères injectés depuis `SpecAiContextInspection.prompt`
  /// pour conserver des tours rapides et sobres en tokens.
  static const int maxContextSnapshotChars = 22000;

  static const List<String> _forbiddenToolPrefixes = <String>[
    'create_',
    'update_',
    'delete_',
    'apply_',
    'sync_',
    'extract_',
    'seed_',
    'rename_',
    'open_',
    'focus_',
    'filter_',
    'set_',
    'remove_',
    'mutate_',
    'write_',
  ];

  /// Détermine si [toolName] est strictement en lecture seule (aucune mutation
  /// de données ni pilotage destructif/UI).
  static bool isStrictlyReadOnlyTool(String toolName) {
    final clean = toolName.trim();
    if (clean.isEmpty) return false;
    if (SpecMcpServerController.mutatingOrUiToolNames.contains(clean)) {
      return false;
    }
    if (SpecForgeToolRegistry.runRequestActionToolNames.contains(clean)) {
      return false;
    }
    final lower = clean.toLowerCase();
    for (final prefix in _forbiddenToolPrefixes) {
      if (lower.startsWith(prefix)) return false;
    }
    return true;
  }

  /// Retourne l'ensemble strictement lecture seule des outils exposables à une
  /// session collaborative à partir de l'[inspection] de l'atelier et des
  /// éventuels dossiers [codebaseRoots] locaux.
  static Set<String> readOnlyToolsFor({
    required SpecAiContextInspection? inspection,
    bool hasActiveProject = false,
    bool allowCodebaseTools = false,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
  }) {
    final result = <String>{
      ...ThreeAmigosAiAgent.workspaceReadToolNames,
      if (hasActiveProject) ...ThreeAmigosAiAgent.projectReadToolNames,
    };
    if (inspection != null) {
      for (final tool in inspection.preview.tools) {
        if (isStrictlyReadOnlyTool(tool.name)) {
          result.add(tool.name);
        }
      }
    }
    if (allowCodebaseTools) {
      final validRoots = codebaseRoots.where((r) => r.existsOnDisk).toList();
      if (validRoots.isNotEmpty) {
        result.addAll(SpecForgeToolRegistry.codebaseFileToolNames);
        if (validRoots.any((r) => r.isGitRepo)) {
          result.addAll(SpecForgeToolRegistry.codebaseGitToolNames);
        }
      }
    }
    return result.where(isStrictlyReadOnlyTool).toSet();
  }

  /// Nettoie et borne le prompt d'inspection de l'atelier pour l'injecter comme
  /// instantané de contexte (sans placeholder d'aperçu).
  static String sanitizeContextSnapshot(SpecAiContextInspection? inspection) {
    if (inspection == null || inspection.preview.prompt.trim().isEmpty) {
      return '(Aucun contexte structuré disponible pour cet atelier.)';
    }
    var raw = inspection.preview.prompt.trim();
    raw = raw.replaceAll('<message utilisateur (aperçu)>', '').trim();
    if (raw.length > maxContextSnapshotChars) {
      raw =
          '${raw.substring(0, maxContextSnapshotChars)}\n\n'
          '[… contexte atelier tronqué à $maxContextSnapshotChars caractères ; '
          'utilise les outils lecture seule si tu dois inspecter un élément précis.]';
    }
    return raw;
  }

  /// Instruction système d'un intervenant en **Party Mode**.
  static String buildPartyParticipantSystemInstruction({
    required ThreeAmigosParticipant participant,
    required WorkshopCollabTarget target,
    required List<ElicitationLens> activeLenses,
    required SpecForgePrism prism,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
  }) {
    final buf = StringBuffer()
      ..writeln(
        'Tu incarnes « ${participant.name} » (${participant.role}) dans une '
        'table ronde collaborative **Party Mode** de SpecForge portant sur '
        'l’atelier « ${target.title} » (${target.workshopKind.domainTag}).',
      )
      ..writeln()
      ..writeln('TON ANGLE D’ANALYSE SPÉCIFIQUE :')
      ..writeln(participant.focusPrompt)
      ..writeln()
      ..writeln(
        'PRISME UTILISATEUR ACTIF : profil ${prism.role.label} '
        '(${prism.roleLevel.label}, niveau d’information ${prism.infoLevel.label}). '
        'Adapte la clarté de ton vocabulaire et de tes éventuelles questions à ce profil.',
      );

    if (activeLenses.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'CADRE D’ÉLICITATION AVANCÉE IMPOSÉ À LA TABLE RONDE '
          '(applique cet angle depuis ton rôle de ${participant.name}) :',
        );
      for (final lens in activeLenses) {
        buf.writeln('- ${lens.name} : ${lens.promptDirective}');
      }
    }

    final validRoots = codebaseRoots.where((r) => r.existsOnDisk).toList();
    if (validRoots.isNotEmpty &&
        ThreeAmigosAiAgent.participantHasCodebaseAccess(participant)) {
      buf
        ..writeln()
        ..writeln(
          'CODEBASE LOCAL EN LECTURE SEULE : tu peux inspecter les dépôts '
          'attachés (${validRoots.map((r) => r.label).join(', ')}) via les '
          'outils codebase et citer `chemin/fichier:ligne`.',
        );
    }

    buf
      ..writeln()
      ..writeln('RÈGLES DE CONTRIBUTION :')
      ..writeln(
        '1. Tu es STRICTEMENT en lecture seule : ne modifie aucun artefact et '
        'ne renvoie aucun patch JSON.',
      )
      ..writeln(
        '2. Appuie-toi sur les identifiants réels présents dans l’atelier '
        '(EXF-xxx, ENF-xxx, RG-xxx, JRN-xxx, SCR-xxx, BDD-xxx, ADR-xxxx, objets, '
        'attributs, domaines…).',
      )
      ..writeln(
        '3. Construis sur les tours précédents : valide, nuance, contredis de '
        'manière constructive ou complète les autres intervenants sans les répéter.',
      )
      ..writeln(
        '4. Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide :',
      )
      ..writeln(
        '{"message": "Ta prise de parole structurée en Markdown concis", '
        '"keyPoints": ["Point concret 1", "..."], '
        '"openQuestions": ["Question ouverte 1"], '
        '"risksIdentified": ["Risque ou angle mort 1"], '
        '"askUser": null}',
      );
    return buf.toString();
  }

  /// Guide statique (outils lecture seule) pour un intervenant Party Mode.
  static String staticGuideForTools(Set<String> allowedTools) {
    if (allowedTools.isEmpty) {
      return 'Aucun outil externe actif sur ce tour : appuie-toi sur le contexte atelier fourni.';
    }
    return SpecForgeToolRegistry.toolsGuide(toolNames: allowedTools);
  }

  /// Prompt utilisateur pour un tour d'intervenant en **Party Mode**.
  static String buildPartyParticipantTurnPrompt({
    required WorkshopCollabTarget target,
    required SpecAiContextInspection? inspection,
    required ThreeAmigosParticipant participant,
    required List<ThreeAmigosParticipant> allParticipants,
    required List<ElicitationLens> activeLenses,
    required int roundNumber,
    required int totalRounds,
    required int participantPosition,
    required List<ThreeAmigosTurn> previousTurns,
    required String goalNotes,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
    bool allowInteractiveQuestions = true,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'PARTY MODE SPECFORGE — ATELIER : ${target.title.toUpperCase()} '
        '(${target.workshopKind.domainTag})',
      );
    if (target.subtitle.trim().isNotEmpty) {
      buf.writeln('Périmètre : ${target.subtitle.trim()}');
    }
    buf
      ..writeln(
        'Tour de table $roundNumber / $totalRounds · Intervenant '
        '$participantPosition / ${allParticipants.length} : '
        '${participant.name} (${participant.role})',
      )
      ..writeln(
        'Participants autour de la table : '
        '${allParticipants.map((p) => '${p.name} (${p.role})').join(', ')}',
      );
    if (activeLenses.isNotEmpty) {
      buf.writeln(
        'Lentille(s) active(s) : '
        '${activeLenses.map((l) => l.name).join(' + ')}',
      );
    }
    if (goalNotes.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('OBJECTIF / FOCUS DE LA SESSION :')
        ..writeln(goalNotes.trim());
    }
    _writeCodebaseBlock(
      buf,
      codebaseRoots: codebaseRoots,
      canInspectCode: ThreeAmigosAiAgent.participantHasCodebaseAccess(
        participant,
      ),
    );
    buf
      ..writeln()
      ..writeln('--- INSTANTANÉ ACTUEL DE L’ATELIER (LECTURE SEULE) ---')
      ..writeln(sanitizeContextSnapshot(inspection))
      ..writeln('--- FIN INSTANTANÉ ATELIER ---');

    _writeTranscript(buf, previousTurns);

    buf
      ..writeln()
      ..writeln(
        'CONSIGNE (${participant.name}) : apporte des constats concrets, '
        'chiffrés ou sourcés et des propositions actionnables adaptées à cet atelier.',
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

  /// Instruction système du Facilitateur pour la synthèse finale **Party Mode**.
  static String buildPartySynthesisSystemInstruction({
    required WorkshopCollabTarget target,
    required List<ElicitationLens> activeLenses,
    required SpecForgePrism prism,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'Tu es le **Facilitateur** de la table ronde Party Mode SpecForge '
        'pour l’atelier « ${target.title} » (${target.workshopKind.domainTag}).',
      )
      ..writeln(
        'Ta mission : synthétiser les apports et arbitrages de tous les '
        'intervenants (et les réponses humaines éventuelles) en une liste '
        'd’**actions concrètes, atomiques et cochables** que l’utilisateur '
        'pourra choisir d’appliquer sélectivement via l’agent natif de l’atelier.',
      )
      ..writeln(
        'PRISME UTILISATEUR : ${prism.role.label} (${prism.roleLevel.label}).',
      );
    if (activeLenses.isNotEmpty) {
      buf.writeln(
        'Lentilles utilisées pendant la table ronde : '
        '${activeLenses.map((l) => l.shortLabel).join(', ')}.',
      );
    }
    buf
      ..writeln()
      ..writeln('RÈGLES DE SYNTHÈSE :')
      ..writeln(
        '1. Produis entre 3 et 10 `actionItems` distincts, concrets et '
        'directement exécutables par l’agent spécialiste de cet atelier.',
      )
      ..writeln(
        '2. Cite toujours les codes/identifiants réels (`targetRef`) lorsqu’ils '
        'existent (ex. `EXF-004`, `RG-012`, `ADR-0002`, `SCR-03`, `Client.email`).',
      )
      ..writeln(
        '3. Classe chaque action par priorité (`must` | `should` | `could`) '
        'et catégorie (`add` | `modify` | `remove` | `clarify` | `risk_mitigation`).',
      )
      ..writeln(
        '4. Pré-coche (`"selectedByDefault": true`) les actions `must` et `should` '
        'consensuelles ; mets `false` sur les pistes `could` ou optionnelles.',
      )
      ..writeln(
        '5. Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide :',
      )
      ..writeln('''
{
  "message": "Synthèse claire et structurée des arbitrages de la table ronde",
  "executiveSummary": "Résumé exécutif en 2-4 phrases",
  "decisions": ["Arbitrage ou consensus 1", "..."],
  "actionItems": [
    {
      "id": "act_1",
      "title": "Titre court de l'action",
      "concreteChange": "Modification précise à appliquer dans l'atelier",
      "rationale": "Pourquoi (valeur, risque évité ou compromis tranché)",
      "targetRef": "EXF-001 / RG-003 / nom d'artefact",
      "priority": "must",
      "category": "add",
      "sourceLabel": "Architecte SI & QA",
      "selectedByDefault": true
    }
  ],
  "risks": ["Risque résiduel 1"],
  "openQuestions": ["Question encore ouverte 1"],
  "askUser": null
}''');
    return buf.toString();
  }

  /// Prompt utilisateur du tour de synthèse Facilitateur (**Party Mode**).
  static String buildPartySynthesisTurnPrompt({
    required WorkshopCollabTarget target,
    required SpecAiContextInspection? inspection,
    required List<ThreeAmigosParticipant> allParticipants,
    required List<ElicitationLens> activeLenses,
    required List<ThreeAmigosTurn> allTurns,
    required String goalNotes,
    bool allowInteractiveQuestions = true,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'PARTY MODE SPECFORGE — SYNTHÈSE FACILITATEUR — ${target.title.toUpperCase()}',
      )
      ..writeln(
        'Intervenants : ${allParticipants.map((p) => '${p.name} (${p.role})').join(', ')}',
      );
    if (activeLenses.isNotEmpty) {
      buf.writeln(
        'Lentille(s) : ${activeLenses.map((l) => l.name).join(' + ')}',
      );
    }
    if (goalNotes.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('OBJECTIF INITIAL :')
        ..writeln(goalNotes.trim());
    }
    buf
      ..writeln()
      ..writeln('--- INSTANTANÉ ACTUEL DE L’ATELIER ---')
      ..writeln(sanitizeContextSnapshot(inspection))
      ..writeln('--- FIN INSTANTANÉ ATELIER ---');

    _writeTranscript(buf, allTurns);

    buf
      ..writeln()
      ..writeln(
        'CONSIGNE FACILITATEUR : consolide les échanges ci-dessus en une '
        'synthèse actionnable (`actionItems` précis et atomiques) prête pour '
        'validation humaine puis application sélective via l’agent natif.',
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

  /// Instruction système de l'agent Challenger (**Advanced Elicitation**).
  static String buildElicitationSystemInstruction({
    required WorkshopCollabTarget target,
    required List<ElicitationLens> lenses,
    required SpecForgePrism prism,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
  }) {
    final buf = StringBuffer()
      ..writeln(
        'Tu es le **Challenger d’Élicitation Avancée** de SpecForge pour '
        'l’atelier « ${target.title} » (${target.workshopKind.domainTag}).',
      )
      ..writeln(
        'Ta mission : soumettre les artefacts actuels de cet atelier à un '
        'examen chirurgical selon les lentilles suivantes, sans complaisance '
        'mais de manière constructive, factuelle et sourcée.',
      )
      ..writeln(
        'PRISME UTILISATEUR : ${prism.role.label} (${prism.roleLevel.label}).',
      )
      ..writeln()
      ..writeln('LENTILLES D’ÉLICITATION À APPLIQUER :');
    for (final lens in lenses) {
      buf.writeln(
        '- [${lens.id}] **${lens.name}** (${lens.category.label}) : '
        '${lens.promptDirective}',
      );
    }
    final validRoots = codebaseRoots.where((r) => r.existsOnDisk).toList();
    if (validRoots.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'CODEBASE LOCAL EN LECTURE SEULE : tu peux vérifier tes constats '
          'dans ${validRoots.map((r) => r.label).join(', ')} via les outils '
          'codebase et citer `chemin/fichier:ligne`.',
        );
    }
    buf
      ..writeln()
      ..writeln('RÈGLES DE SORTIE :')
      ..writeln(
        '1. STRICTEMENT en lecture seule : aucune mutation directe, aucun patch.',
      )
      ..writeln(
        '2. Chaque constat (`findings`) doit citer un élément concret de '
        'l’atelier (`evidence` + `targetRef`), évaluer la sévérité '
        '(`critical` | `high` | `medium` | `info`) et lier une action concrète '
        '(`linkedActionId`) présente dans `actionItems`.',
      )
      ..writeln(
        '3. Évite les banalités génériques : chaque constat doit être spécifique '
        'aux données réelles de cet atelier.',
      )
      ..writeln(
        '4. Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT un objet JSON valide :',
      )
      ..writeln('''
{
  "message": "Vue d'ensemble claire et incisive du challenge effectué",
  "executiveSummary": "Synthèse en 2-3 phrases des failles/opportunités majeures",
  "keyPoints": ["Point clé 1", "..."],
  "risksIdentified": ["Risque majeur 1"],
  "openQuestions": ["Question de clarification 1"],
  "findings": [
    {
      "id": "fnd_1",
      "lensId": "${lenses.isNotEmpty ? lenses.first.id : 'red_team'}",
      "lensName": "${lenses.isNotEmpty ? lenses.first.shortLabel : 'Red Team'}",
      "severity": "critical",
      "title": "Titre précis du constat",
      "evidence": "Élément précis observé ou manquant dans l'atelier",
      "impact": "Conséquence métier, technique, sécurité ou budget",
      "recommendation": "Correction ou garde-fou concret recommandé",
      "targetRef": "EXF-004 / RG-012 / artefact",
      "linkedActionId": "act_1"
    }
  ],
  "actionItems": [
    {
      "id": "act_1",
      "title": "Action concrète associée",
      "concreteChange": "Modification exacte à demander à l'agent natif",
      "rationale": "Justification issue du constat fnd_1",
      "targetRef": "EXF-004 / RG-012 / artefact",
      "priority": "must",
      "category": "risk_mitigation",
      "sourceLabel": "${lenses.isNotEmpty ? lenses.first.shortLabel : 'Red Team'}",
      "selectedByDefault": true
    }
  ],
  "askUser": null
}''');
    return buf.toString();
  }

  /// Prompt utilisateur pour une passe d'**Advanced Elicitation**.
  static String buildElicitationTurnPrompt({
    required WorkshopCollabTarget target,
    required SpecAiContextInspection? inspection,
    required List<ElicitationLens> lenses,
    required String focusNotes,
    List<ThreeAmigosTurn> previousTurns = const <ThreeAmigosTurn>[],
    WorkshopCollabSynthesis? previousSynthesis,
    List<CodebaseSourceRoot> codebaseRoots = const <CodebaseSourceRoot>[],
    bool allowInteractiveQuestions = true,
    bool afterAskUserReply = false,
  }) {
    final buf = StringBuffer()
      ..writeln(
        'ADVANCED ELICITATION SPECFORGE — ATELIER : ${target.title.toUpperCase()} '
        '(${target.workshopKind.domainTag})',
      );
    if (target.subtitle.trim().isNotEmpty) {
      buf.writeln('Périmètre : ${target.subtitle.trim()}');
    }
    buf.writeln(
      'Lentille(s) de cette passe : ${lenses.map((l) => l.name).join(' + ')}',
    );
    if (focusNotes.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('FOCUS DEMANDÉ PAR L’UTILISATEUR :')
        ..writeln(focusNotes.trim());
    }
    _writeCodebaseBlock(
      buf,
      codebaseRoots: codebaseRoots,
      canInspectCode: true,
    );
    buf
      ..writeln()
      ..writeln('--- INSTANTANÉ ACTUEL DE L’ATELIER (LECTURE SEULE) ---')
      ..writeln(sanitizeContextSnapshot(inspection))
      ..writeln('--- FIN INSTANTANÉ ATELIER ---');

    if (previousSynthesis != null && previousSynthesis.findings.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'CONSTATS DÉJÀ IDENTIFIÉS DANS LES PASSES PRÉCÉDENTES '
          '(ne les duplique pas ; apporte des angles nouveaux ou approfondis) :',
        );
      for (final f in previousSynthesis.findings) {
        buf.writeln(
          '- [${f.severity.label} · ${f.lensName}] ${f.title}'
          '${f.targetRef.isNotEmpty ? ' (${f.targetRef})' : ''}',
        );
      }
    }

    _writeTranscript(buf, previousTurns);

    buf
      ..writeln()
      ..writeln(
        'CONSIGNE : produis 3 à 8 constats sourcés (`findings`) triés par '
        'sévérité décroissante et leurs `actionItems` correspondants.',
      )
      ..writeln(
        _interactiveQuestionDirective(
          isSynthesis: true,
          allowInteractiveQuestions: allowInteractiveQuestions,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: false,
        ),
      );
    return buf.toString();
  }

  /// Décode la réponse JSON d'un intervenant Party Mode.
  static ThreeAmigosTurnDraft parseParticipantResponse(
    SpecAgentResponse response,
  ) => ThreeAmigosAiAgent.parseParticipantResponse(response);

  /// Décode la réponse JSON de synthèse du Facilitateur (Party Mode).
  static WorkshopCollabSynthesisDraft parseSynthesisResponse(
    SpecAgentResponse response,
  ) => parseSynthesisRaw(
    response.rawJson.isNotEmpty ? response.rawJson : response.message,
    fallbackMessage: response.message,
    fallbackAskUser: response.askUser,
  );

  /// Décode une synthèse Facilitateur depuis une chaîne JSON brute (utilisé
  /// aussi par les tests unitaires).
  static WorkshopCollabSynthesisDraft parseSynthesisRaw(
    String rawResponse, {
    String? fallbackMessage,
    VibeAskUserRequest? fallbackAskUser,
  }) {
    final map = _extractMap(rawResponse);
    if (map == null) {
      final fallback = (fallbackMessage ?? rawResponse).trim();
      return WorkshopCollabSynthesisDraft(
        message: fallback,
        synthesis: WorkshopCollabSynthesis(executiveSummary: fallback),
        askUser: fallbackAskUser,
      );
    }
    final message = (map['message'] as String? ?? fallbackMessage ?? '').trim();
    final synthesis = WorkshopCollabSynthesis.fromJson(map);
    final effectiveMessage = message.isNotEmpty
        ? message
        : (synthesis.executiveSummary.isNotEmpty
              ? synthesis.executiveSummary
              : rawResponse.trim());
    return WorkshopCollabSynthesisDraft(
      message: effectiveMessage,
      synthesis: _ensureUniqueActionIds(synthesis),
      askUser: _tryParseAskUser(map['askUser']) ?? fallbackAskUser,
    );
  }

  /// Décode la réponse JSON d'une passe d'Advanced Elicitation.
  static WorkshopCollabElicitationDraft parseElicitationResponse(
    SpecAgentResponse response, {
    required List<ElicitationLens> activeLenses,
  }) => parseElicitationRaw(
    response.rawJson.isNotEmpty ? response.rawJson : response.message,
    activeLenses: activeLenses,
    fallbackMessage: response.message,
    fallbackAskUser: response.askUser,
  );

  /// Décode une passe d'Advanced Elicitation depuis une chaîne JSON brute.
  static WorkshopCollabElicitationDraft parseElicitationRaw(
    String rawResponse, {
    required List<ElicitationLens> activeLenses,
    String? fallbackMessage,
    VibeAskUserRequest? fallbackAskUser,
  }) {
    final map = _extractMap(rawResponse);
    if (map == null) {
      final fallback = (fallbackMessage ?? rawResponse).trim();
      return WorkshopCollabElicitationDraft(
        message: fallback,
        synthesis: WorkshopCollabSynthesis(executiveSummary: fallback),
        askUser: fallbackAskUser,
      );
    }
    final message = (map['message'] as String? ?? fallbackMessage ?? '').trim();
    var synthesis = WorkshopCollabSynthesis.fromJson(map);

    // Garantit que chaque constat porte bien un lensId / lensName renseigné.
    final defaultLens = activeLenses.isNotEmpty ? activeLenses.first : null;
    final normalizedFindings = <CollabFinding>[
      for (var i = 0; i < synthesis.findings.length; i++)
        _normalizeFinding(
          synthesis.findings[i],
          defaultLens: defaultLens,
          index: i + 1,
        ),
    ]..sort((a, b) => b.severity.weight.compareTo(a.severity.weight));

    // Si l'IA a renvoyé des findings sans actionItems, synthétise automatiquement
    // un actionItem par constat portant une recommandation.
    var actions = synthesis.actionItems;
    if (actions.isEmpty && normalizedFindings.isNotEmpty) {
      actions = <CollabActionItem>[
        for (var i = 0; i < normalizedFindings.length; i++)
          CollabActionItem(
            id: normalizedFindings[i].linkedActionId.isNotEmpty
                ? normalizedFindings[i].linkedActionId
                : 'act_${shortid.generate()}',
            title: normalizedFindings[i].title,
            concreteChange: normalizedFindings[i].recommendation.isNotEmpty
                ? normalizedFindings[i].recommendation
                : normalizedFindings[i].evidence,
            rationale: normalizedFindings[i].impact,
            targetRef: normalizedFindings[i].targetRef,
            priority:
                normalizedFindings[i].severity == CollabFindingSeverity.critical
                ? CollabActionPriority.must
                : normalizedFindings[i].severity == CollabFindingSeverity.high
                ? CollabActionPriority.should
                : CollabActionPriority.could,
            category: CollabActionCategory.riskMitigation,
            sourceLabel: normalizedFindings[i].lensName,
            selectedByDefault:
                normalizedFindings[i].severity.weight >=
                CollabFindingSeverity.high.weight,
          ),
      ];
    }

    synthesis = _ensureUniqueActionIds(
      synthesis.copyWith(findings: normalizedFindings, actionItems: actions),
    );
    final keyPoints = _readStringList(map['keyPoints']);
    final risks = _readStringList(map['risksIdentified'] ?? map['risks']);
    final openQuestions = _readStringList(map['openQuestions']);

    return WorkshopCollabElicitationDraft(
      message: message.isNotEmpty
          ? message
          : (synthesis.executiveSummary.isNotEmpty
                ? synthesis.executiveSummary
                : rawResponse.trim()),
      synthesis: synthesis,
      keyPoints: keyPoints,
      risksIdentified: risks,
      openQuestions: openQuestions,
      askUser: _tryParseAskUser(map['askUser']) ?? fallbackAskUser,
    );
  }

  /// Fusionne une nouvelle passe d'élicitation avec une synthèse existante
  /// (enchaînement multi-lentilles sans perte des constats antérieurs).
  static WorkshopCollabSynthesis mergeSyntheses(
    WorkshopCollabSynthesis? existing,
    WorkshopCollabSynthesis incoming,
  ) {
    if (existing == null || !existing.hasContent) return incoming;
    final usedActionIds = <String>{for (final a in existing.actionItems) a.id};
    final idRemap = <String, String>{};
    final mergedActions = <CollabActionItem>[...existing.actionItems];
    for (final act in incoming.actionItems) {
      var effectiveId = act.id;
      if (!usedActionIds.add(effectiveId)) {
        effectiveId = 'act_${shortid.generate()}';
        usedActionIds.add(effectiveId);
      }
      idRemap[act.id] = effectiveId;
      mergedActions.add(
        effectiveId == act.id ? act : act.copyWith(id: effectiveId),
      );
    }
    final usedFindingIds = <String>{for (final f in existing.findings) f.id};
    final mergedFindings = <CollabFinding>[...existing.findings];
    for (final f in incoming.findings) {
      var effectiveId = f.id;
      if (!usedFindingIds.add(effectiveId)) {
        effectiveId = 'fnd_${shortid.generate()}';
        usedFindingIds.add(effectiveId);
      }
      final remappedAction = idRemap[f.linkedActionId] ?? f.linkedActionId;
      mergedFindings.add(
        CollabFinding(
          id: effectiveId,
          lensId: f.lensId,
          lensName: f.lensName,
          severity: f.severity,
          title: f.title,
          evidence: f.evidence,
          impact: f.impact,
          recommendation: f.recommendation,
          targetRef: f.targetRef,
          linkedActionId: remappedAction,
        ),
      );
    }
    mergedFindings.sort(
      (a, b) => b.severity.weight.compareTo(a.severity.weight),
    );
    return WorkshopCollabSynthesis(
      executiveSummary: incoming.executiveSummary.isNotEmpty
          ? incoming.executiveSummary
          : existing.executiveSummary,
      decisions: _dedupeStrings(<String>[
        ...existing.decisions,
        ...incoming.decisions,
      ]),
      actionItems: mergedActions,
      findings: mergedFindings,
      risks: _dedupeStrings(<String>[...existing.risks, ...incoming.risks]),
      openQuestions: _dedupeStrings(<String>[
        ...existing.openQuestions,
        ...incoming.openQuestions,
      ]),
    );
  }

  /// Compile le prompt de handoff envoyé à l'agent natif de l'atelier à partir
  /// des [selectedActions] cochées par l'utilisateur.
  static String buildNativeApplyPrompt({
    required WorkshopCollabSession session,
    required List<CollabActionItem> selectedActions,
    Map<String, String> dismissedReasons = const <String, String>{},
  }) {
    final modeLabel = session.mode == WorkshopCollabMode.partyMode
        ? 'la table ronde Party Mode'
        : 'la séance d’Advanced Elicitation';
    final buf = StringBuffer()
      ..writeln(
        'Applique dans cet atelier (${session.workshopTitle}) les '
        '${selectedActions.length} arbitrage(s) validé(s) par l’utilisateur à '
        'l’issue de $modeLabel :',
      );
    if (session.mode == WorkshopCollabMode.partyMode &&
        session.participants.isNotEmpty) {
      buf.writeln(
        '- Intervenants : ${session.participants.map((p) => p.name).join(', ')}',
      );
    }
    if (session.lenses.isNotEmpty) {
      buf.writeln(
        '- Lentille(s) d’élicitation : ${session.lenses.map((l) => l.name).join(', ')}',
      );
    }
    if (session.synthesis != null &&
        session.synthesis!.executiveSummary.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('Contexte de synthèse :')
        ..writeln(session.synthesis!.executiveSummary.trim());
    }
    buf
      ..writeln()
      ..writeln('MODIFICATIONS VALIDÉES À APPLIQUER :');
    for (var i = 0; i < selectedActions.length; i++) {
      final a = selectedActions[i];
      final refPart = a.targetRef.isNotEmpty ? ' [${a.targetRef}]' : '';
      buf.writeln(
        '${i + 1}. (${a.priority.shortLabel} · ${a.category.label})$refPart '
        '**${a.title}**',
      );
      buf.writeln('   - Action attendue : ${a.concreteChange}');
      if (a.rationale.isNotEmpty) {
        buf.writeln('   - Justification : ${a.rationale}');
      }
    }
    if (dismissedReasons.isNotEmpty) {
      final dismissedEntries = dismissedReasons.entries
          .where((e) => e.value.trim().isNotEmpty)
          .toList();
      if (dismissedEntries.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('POINTS VOLONTAIREMENT ÉCARTÉS (ne pas appliquer) :');
        final actionsById = <String, CollabActionItem>{
          for (final a in session.synthesis?.actionItems ?? const <CollabActionItem>[])
            a.id: a,
        };
        for (final entry in dismissedEntries) {
          final title = actionsById[entry.key]?.title ?? entry.key;
          buf.writeln('- $title : ${entry.value.trim()}');
        }
      }
    }
    buf
      ..writeln()
      ..writeln(
        'Consigne : applique directement ces modifications de manière cohérente '
        'et non destructive via le patch natif de cet atelier, en préservant '
        'l’existant non concerné.',
      );
    return buf.toString().trim();
  }

  /// Construit le bloc `goalNotes` d'escalade lorsqu'on ouvre un **Party Mode**
  /// à partir des constats d'une séance d'**Advanced Elicitation**.
  static String buildEscalationGoalNotes(WorkshopCollabSession elicitation) {
    final findings = elicitation.synthesis?.findings ?? const <CollabFinding>[];
    final buf = StringBuffer()
      ..writeln(
        'Escalade en Party Mode suite à l’Élicitation avancée '
        '(${elicitation.lenses.map((l) => l.shortLabel).join(' + ')}) :',
      );
    if (elicitation.synthesis != null &&
        elicitation.synthesis!.executiveSummary.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(elicitation.synthesis!.executiveSummary);
    }
    if (findings.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('Constats prioritaires à arbitrer collectivement :');
      for (final f in findings.take(8)) {
        final refPart = f.targetRef.isNotEmpty ? ' (${f.targetRef})' : '';
        buf.writeln('- [${f.severity.label}] ${f.title}$refPart : ${f.evidence}');
      }
    }
    return buf.toString().trim();
  }

  /// Exporte une session collaborative complète en rapport Markdown autonome.
  static String exportSessionMarkdown(WorkshopCollabSession session) {
    final buf = StringBuffer()
      ..writeln('# ${session.mode.label} — ${session.workshopTitle}')
      ..writeln()
      ..writeln('- **Atelier** : ${session.workshopKind.label} (`${session.scopeKey}`)')
      ..writeln('- **Mode** : ${session.mode.label}');
    if (session.participants.isNotEmpty) {
      buf.writeln(
        '- **Intervenants** : '
        '${session.participants.map((p) => '${p.name} (${p.role})').join(', ')}',
      );
    }
    if (session.lenses.isNotEmpty) {
      buf.writeln(
        '- **Lentilles** : ${session.lenses.map((l) => l.name).join(', ')}',
      );
    }
    if (session.goalNotes.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Objectif / Focus')
        ..writeln(session.goalNotes);
    }
    final syn = session.synthesis;
    if (syn != null && syn.hasContent) {
      buf
        ..writeln()
        ..writeln('## Synthèse');
      if (syn.executiveSummary.isNotEmpty) {
        buf
          ..writeln()
          ..writeln(syn.executiveSummary);
      }
      if (syn.decisions.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Arbitrages & Décisions');
        for (final d in syn.decisions) {
          buf.writeln('- $d');
        }
      }
      if (syn.findings.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Constats d’élicitation (${syn.findings.length})');
        for (final f in syn.findings) {
          final refPart = f.targetRef.isNotEmpty ? ' · `${f.targetRef}`' : '';
          buf
            ..writeln()
            ..writeln('#### [${f.severity.label}] ${f.title}$refPart')
            ..writeln('- **Lentille** : ${f.lensName}')
            ..writeln('- **Constat** : ${f.evidence}');
          if (f.impact.isNotEmpty) buf.writeln('- **Impact** : ${f.impact}');
          if (f.recommendation.isNotEmpty) {
            buf.writeln('- **Recommandation** : ${f.recommendation}');
          }
        }
      }
      if (syn.actionItems.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Plan d’actions (${syn.actionItems.length})');
        for (final a in syn.actionItems) {
          final checked = session.appliedActionIds.contains(a.id) ? 'x' : ' ';
          final refPart = a.targetRef.isNotEmpty ? ' (`${a.targetRef}`)' : '';
          buf.writeln(
            '- [$checked] **[${a.priority.shortLabel} · ${a.category.label}] '
            '${a.title}**$refPart — ${a.concreteChange}',
          );
        }
      }
      if (syn.risks.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Risques & Angles morts');
        for (final r in syn.risks) {
          buf.writeln('- $r');
        }
      }
      if (syn.openQuestions.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Questions ouvertes');
        for (final q in syn.openQuestions) {
          buf.writeln('- $q');
        }
      }
    }
    if (session.turns.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Transcript (${session.turns.length} tour(s))');
      for (final t in session.turns) {
        buf
          ..writeln()
          ..writeln(
            '### Tour ${t.roundNumber} — ${t.participantName} (${t.participantRole})',
          )
          ..writeln(t.message);
      }
    }
    return buf.toString().trim();
  }

  static void _writeCodebaseBlock(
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
        buf.writeln(
          '- rootId="${root.id}" · ${root.label}'
          '${root.isGitRepo ? ' (Git disponible)' : ''}',
        );
      }
    } else {
      buf.writeln(
        'CODE SOURCE LOCAL ATTACHÉ : ${validRoots.map((r) => r.label).join(', ')} '
        '(inspectable par les profils techniques autour de la table).',
      );
    }
  }

  static void _writeTranscript(StringBuffer buf, List<ThreeAmigosTurn> turns) {
    if (turns.isEmpty) return;
    buf
      ..writeln()
      ..writeln('--- HISTORIQUE DE LA SESSION (${turns.length} tour(s)) ---');
    for (final turn in turns) {
      buf
        ..writeln()
        ..writeln(
          '[Tour ${turn.roundNumber} · ${turn.participantName} — ${turn.participantRole}]',
        )
        ..writeln(turn.message);
      if (turn.keyPoints.isNotEmpty) {
        buf.writeln('Points clés : ${turn.keyPoints.join(' | ')}');
      }
      if (turn.risksIdentified.isNotEmpty) {
        buf.writeln('Risques : ${turn.risksIdentified.join(' | ')}');
      }
      if (turn.openQuestions.isNotEmpty) {
        buf.writeln('Questions : ${turn.openQuestions.join(' | ')}');
      }
    }
    buf.writeln('--- FIN HISTORIQUE ---');
  }

  static String _interactiveQuestionDirective({
    required bool isSynthesis,
    required bool allowInteractiveQuestions,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
  }) {
    if (forceFollowUpQuestions) {
      return 'QUESTIONS INTERACTIVES DEMANDÉES : remplis `"askUser"` avec un '
          'questionnaire concis (2 à 4 questions fermées/choix multiples avec '
          'recommandation par défaut) pour lever les zones d’ombre majeures.';
    }
    if (!allowInteractiveQuestions || afterAskUserReply) {
      return 'Laisse `"askUser": null` sur ce tour.';
    }
    return isSynthesis
        ? 'Tu peux remplir `"askUser"` (max 3 questions) UNIQUEMENT si un '
              'arbitrage critique bloque la synthèse ; sinon laisse `"askUser": null`.'
        : 'Tu peux remplir `"askUser"` (max 2 questions ciblées) UNIQUEMENT si '
              'une ambiguïté bloquante empêche ton analyse ; sinon laisse `"askUser": null`.';
  }

  static Map<String, Object?>? _extractMap(String rawResponse) {
    final trimmed = rawResponse.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map) return decoded.cast<String, Object?>();
    } catch (_) {}
    final start = trimmed.indexOf('{');
    final end = trimmed.lastIndexOf('}');
    if (start >= 0 && end > start) {
      final candidate = trimmed.substring(start, end + 1);
      try {
        final decoded = jsonDecode(candidate);
        if (decoded is Map) return decoded.cast<String, Object?>();
      } catch (_) {}
    }
    return null;
  }

  static VibeAskUserRequest? _tryParseAskUser(Object? raw) {
    final req = VibeAskUserRequest.tryFromJson(raw);
    if (req == null || req.questions.isEmpty) return null;
    return req;
  }

  static CollabFinding _normalizeFinding(
    CollabFinding f, {
    required ElicitationLens? defaultLens,
    required int index,
  }) {
    final lensId = f.lensId.isNotEmpty
        ? f.lensId
        : (defaultLens?.id ?? ElicitationCatalog.redTeamId);
    final lensName = f.lensName.isNotEmpty
        ? f.lensName
        : (ElicitationCatalog.byId(lensId)?.shortLabel ??
              defaultLens?.shortLabel ??
              'Élicitation');
    return CollabFinding(
      id: f.id.isNotEmpty ? f.id : 'fnd_$index',
      lensId: lensId,
      lensName: lensName,
      severity: f.severity,
      title: f.title.isNotEmpty ? f.title : 'Constat $index',
      evidence: f.evidence,
      impact: f.impact,
      recommendation: f.recommendation,
      targetRef: f.targetRef,
      linkedActionId: f.linkedActionId,
    );
  }

  static WorkshopCollabSynthesis _ensureUniqueActionIds(
    WorkshopCollabSynthesis synthesis,
  ) {
    final seen = <String>{};
    final fixed = <CollabActionItem>[];
    for (final act in synthesis.actionItems) {
      var id = act.id.trim().isEmpty ? 'act_${shortid.generate()}' : act.id;
      while (!seen.add(id)) {
        id = 'act_${shortid.generate()}';
      }
      fixed.add(id == act.id ? act : act.copyWith(id: id));
    }
    return synthesis.copyWith(actionItems: fixed);
  }

  static List<String> _readStringList(Object? raw) {
    if (raw is! List) return const <String>[];
    return <String>[
      for (final item in raw)
        if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }

  static List<String> _dedupeStrings(List<String> input) {
    final seen = <String>{};
    final result = <String>[];
    for (final item in input) {
      final clean = item.trim();
      if (clean.isNotEmpty && seen.add(clean.toLowerCase())) {
        result.add(clean);
      }
    }
    return result;
  }
}
