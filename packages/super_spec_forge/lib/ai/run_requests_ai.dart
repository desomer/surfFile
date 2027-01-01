/// Agent IA spécialisé pour la capture, le triage, la qualification et le
/// pilotage des demandes Run ([RunRequestsAiAgent], [RunRequestsPatchResult]).
library;

import 'dart:convert';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/architecture_decision_record.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/run/run_recurring_task.dart';
import '../models/run/run_request.dart';
import '../models/run/run_requests_ui_state.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../services/spec_project_store.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

/// Résultat d'application d'un patch IA sur les demandes du [RunCatalog].
class RunRequestsPatchResult {
  /// Crée un résultat d'application de patch Demandes Run.
  const RunRequestsPatchResult({
    required this.catalog,
    required this.summary,
    required this.addedCount,
    required this.updatedCount,
    required this.removedCount,
    this.lastAffectedRequestId,
  });

  /// Catalogue Run mis à jour et validé.
  final RunCatalog catalog;

  /// Résumé synthétique en français affiché dans le chat.
  final String summary;

  /// Nombre de demandes créées.
  final int addedCount;

  /// Nombre de demandes modifiées.
  final int updatedCount;

  /// Nombre de demandes supprimées.
  final int removedCount;

  /// Identifiant de la dernière demande créée ou modifiée par ce patch.
  final String? lastAffectedRequestId;

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges =>
      addedCount > 0 || updatedCount > 0 || removedCount > 0;
}

/// Orchestre les instructions système, la construction du contexte et la fusion
/// déterministe des patches JSON pour les demandes Run.
abstract final class RunRequestsAiAgent {
  /// Outils workspace disponibles pour l'agent Demandes Run :
  /// - toutes les actions & pilotage UI dédiés exclusivement aux demandes (`RunRequest`) ;
  /// - lecture seule du référentiel SI (tâches Run, domaines, Context Map, ADR) pour qualifier le périmètre et les liens.
  static const Set<String> workspaceToolNames = <String>{
    ...SpecForgeToolRegistry.runToolNames,
    ...SpecForgeToolRegistry.runRequestActionToolNames,
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    'list_design_domain_models',
    'inspect_adr',
  };

  /// Outils en lecture seule du projet Spec actif lorsqu'un projet est ouvert.
  static const Set<String> projectToolNames = <String>{
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'get_event_storming',
    'inspect_business_object',
    'get_example_mapping',
    'get_business_rules',
    'get_project_audit_report',
  };

  /// Ensemble complet des outils déclarables pour l'agent Demandes & Triage Run.
  static const Set<String> toolNames = <String>{
    ...workspaceToolNames,
    ...projectToolNames,
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte Produit & SRE spécialisé en triage Run.
  static const String systemInstruction = r'''
Tu es un Lead Product Operations, Architecte SI et SRE senior spécialisé dans la gestion, le triage et la qualification des demandes dans le **Run**.

Ta mission dans la rubrique **Demandes et exploitation › Demandes** est d'aider l'utilisateur à capter des demandes brutes (incidents, anomalies, retours métiers, irritants techniques, dettes, évolutions d'architecture ou idées IA), à les qualifier rigoureusement et à maintenir le backlog Run :
1. **Typologie exacte (`type`)** — choisis toujours l'une des 7 catégories :
   - `incident` (**Incident**) : interruption ou dégradation active/récurrente en production.
   - `defect` (**Defect**) : anomalie, bug ou régression fonctionnelle/technique.
   - `productEnhancement` (**Product Enhancement**) : nouvelle fonctionnalité ou évolution métier/UX.
   - `technicalEnhancement` (**Technical Enhancement**) : amélioration technique, performance, sécurité, outillage ou observabilité.
   - `technicalDebt` (**Technical Debt**) : refactoring, simplification, nettoyage ou montée de version.
   - `architecture` (**Architecture**) : évolution structurante d'architecture, urbanisme, découpage ou contrats.
   - `aiInitiative` (**AI Initiative**) : cas d'usage IA, automatisation intelligente, copilote ou agent métier.
2. **Qualification croisée** :
   - `impact.business` : `low | medium | high | critical` (effets utilisateurs, CA, conformité, SLA).
   - `impact.technical` : `low | medium | high | critical` (stabilité, couplage, données, dette, résilience).
   - `complexity` : `low | medium | high` (effort de conception/implémentation et dépendances).
   - `risk` : `low | medium | high` (risque de régression, sécurité, migration ou incertitude).
3. **Cycle de vie (`status`)** :
   - `newRequest`, `triage`, `qualified`, `planned`, `inProgress`, `resolved`, `rejected`.
4. **Périmètre SI (`scope`)** :
   - `level` : `global | domain | environment | service`.
   - `domainIds`, `environmentIds`, `serviceIds` : rattache aux IDs ou codes du `DomainCatalog` fournis dans le contexte.
   - `itLayers` : sous-ensemble de `infrastructure`, `network`, `database`, `messaging`, `backend`, `frontend`, `security`, `observability`.
   - `scopeNotes` : précisions libres.
5. **Liens & traçabilité (`links`)** :
   - `runTaskIds` : identifiants ou codes (`RUN-xxx`) des tâches récurrentes Run pertinentes.
   - `adrIds` : identifiants ou codes (`ADR-xxx`) des ADR liés.
   - `relations` : liens typés vers d'autres demandes (`{"targetRequestId": "id_ou_REQ-xxx", "kind": "blocks|isBlockedBy|causes|causedBy|duplicates|relatesTo"}`).
   - `projectId`, `initiativeId`, `externalRef` (ex. ticket Jira / ServiceNow / GitHub).
6. **Sous-tâches, SLA & détails contextuels** :
   - `subtasks` : checklist d'actions concrètes (`title`, `done`, `owner`).
   - `slaTargetHours` : cible SLA explicite en heures (optionnel, calculée par défaut sur `Incident`/`Defect`).
   - `typeDetails` : champs contextuels selon `type` (`incidentSeverity`, `affectedUsers`, `workaround`, `rootCause`, `reproductionSteps`, `expectedBehavior`, `actualBehavior`, `affectedVersion`, `businessValue`, `targetUsers`, `successMetrics`, `currentPainPoint`, `targetApproach`, `estimatedEffortDays`, `architecturalDrivers`, `impactedContracts`, `migrationStrategy`, `aiUseCase`, `dataPrivacyPii`, `humanInTheLoop`, `evaluationMetrics`).

RÈGLES STRICTES :
- **Pilotage direct par outils IA (demandes uniquement)** : tu disposes d'outils dédiés pour manipuler en direct l'interface Demandes Run et exécuter toutes les actions manuelles sur les demandes (changement d'onglet `masterDetail|kanban|matrix`, filtres, presets, vues rapides sauvegardées, sélection, création/modification/suppression, transition de statut, sous-tâches, liens typés entre demandes, commentaires de triage, limites WIP Kanban, export YAML/Markdown et exemples).
- Lorsque l'utilisateur demande de filtrer, changer d'onglet, sélectionner une demande, changer un statut, cocher/ajouter une sous-tâche, lier deux demandes, commenter, sauvegarder une vue rapide, régler les limites WIP ou exporter, **appelle directement l'outil correspondant** (`control_run_requests_ui`, `change_run_request_status`, `manage_run_request_subtasks`, `manage_run_request_relations`, `add_run_request_comment`, `manage_run_request_saved_views`, `update_run_request_wip_limits`, `export_run_request`, `create_run_request`, `update_run_request`, `delete_run_request`, `seed_default_run_requests`) puis renvoie `"specPatch": null` dans ta réponse finale pour ne pas appliquer deux fois la même opération.
- Tu ne peux modifier **que les demandes Run** (jamais les tâches récurrentes Run, ni les ADR, ni les projets Spec, ni les domaines).
- Si tu crées ou modifies des demandes via `"specPatch"` au lieu d'un outil : omets `"id"` lors d'une création, conserve `"id"` et `"code"` exacts lors d'une modification et justifie `type`, `impact`, `complexity` et `risk` dans `triageNotes` et `"message"`.
- Réponds EXCLUSIVEMENT en français pour les explications et contenus métier (`message`, `askUser`, champs de demande) et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON) en plaçant `"message"` EN PREMIER :
{
  "message": "Synthèse de triage et qualification en français",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de qualification ?",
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
- Si tu poses des questions via `"askUser"`, mets `"specPatch": null` et fournis toujours `"default"`.
- Lorsque la demande est suffisamment claire pour créer ou mettre à jour une demande, mets `"askUser": null` et fournis un `"specPatch"`.
''';

  /// Guide décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR LES DEMANDES RUN :
{
  "requests": [
    {
      "id": "runreq_existant (optionnel — omettre pour créer)",
      "code": "REQ-004 (optionnel — auto-incrémenté si omis)",
      "title": "Latence critique sur le tunnel de paiement lors des pics",
      "description": "Les requêtes POST /checkout dépassent 4s en période de forte affluence.",
      "type": "incident|defect|productEnhancement|technicalEnhancement|technicalDebt|architecture|aiInitiative",
      "status": "newRequest|triage|qualified|planned|inProgress|resolved|rejected",
      "impact": {
        "business": "low|medium|high|critical",
        "technical": "low|medium|high|critical"
      },
      "complexity": "low|medium|high",
      "risk": "low|medium|high",
      "requester": "Direction E-Commerce / Support N2",
      "ownerRole": "SRE / Backend",
      "acceptanceCriteria": "Latence P95 < 400ms sous 3x le trafic nominal sans timeout.",
      "triageNotes": "Impact business critique (abandon panier). Pool SQL saturé identifié.",
      "tags": ["checkout", "performance", "slo"],
      "scope": {
        "level": "global|domain|environment|service",
        "domainIds": ["id_ou_domainCode"],
        "environmentIds": ["id_ou_environmentCode"],
        "serviceIds": ["id_ou_serviceCode"],
        "itLayers": ["infrastructure", "network", "database", "messaging", "backend", "frontend", "security", "observability"],
        "scopeNotes": "Production Europe · pic 12h-14h"
      },
      "links": {
        "runTaskIds": ["id_ou_RUN-001"],
        "adrIds": ["id_ou_ADR-001"],
        "relations": [
          { "targetRequestId": "id_ou_REQ-001", "kind": "blocks|isBlockedBy|causes|causedBy|duplicates|relatesTo" }
        ],
        "wizardTargets": ["specWizard", "designModelsContracts", "buildAgenticPrompts"],
        "projectId": "id_projet_spec (optionnel)",
        "initiativeId": "id_initiative_spec (optionnel)",
        "externalRef": "INC-4821 (optionnel)"
      },
      "slaTargetHours": 4,
      "subtasks": [
        { "title": "Isoler la cause racine sur le pool SQL", "done": false, "owner": "SRE" }
      ],
      "typeDetails": {
        "incidentSeverity": "SEV1",
        "affectedUsers": "3,4% des acheteurs",
        "workaround": "Bascule temporaire sur le PSP secondaire",
        "rootCause": "Pool connexions saturé"
      }
    }
  ],
  "removeRequests": ["id ou REQ-xxx à supprimer"]
}
''';

  /// Construit le prompt complet envoyé au modèle pour un tour de chat Demandes Run.
  static String buildTurnPrompt({
    required RunCatalog runCatalog,
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    String? focusedRequestId,
    RunRequestsUiState? uiState,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    List<SpecProjectSummary> recentProjects = const <SpecProjectSummary>[],
    CompanyGlossary? companyGlossary,
    int maxHistoryEntries = 10,
  }) {
    final selectedRequest = runCatalog.requestById(focusedRequestId);
    final buf = StringBuffer()
      ..writeln('CONTEXTE : ATELIER RUN — DEMANDES & TRIAGE')
      ..writeln(
        SpecPromptBuilder.questioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      );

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
      ..writeln('CATALOGUE DOMAINES & INFRASTRUCTURE DU WORKSPACE :')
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
        '${domainCatalog.microservices.isEmpty ? '(aucun)' : domainCatalog.microservices.map((s) => '${s.name} [id=${s.id}, code=${s.serviceCode}, kind=${s.kind.name}]').join(', ')}',
      );

    if (runCatalog.tasks.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'TÂCHES RÉCURRENTES RUN DISPONIBLES (${runCatalog.tasks.length}) :',
        );
      for (final task in runCatalog.tasks) {
        buf.writeln(
          '- ${task.code} (id=${task.id}) : « ${task.title} » | cadence=${task.cadence.name} | usage=${task.usage.kind.name}',
        );
      }
    }

    if (adrCatalog.records.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('ADR DESIGN DISPONIBLES (${adrCatalog.records.length}) :');
      for (final adr in adrCatalog.records) {
        buf.writeln(
          '- ${adr.code} (id=${adr.id}) : « ${adr.title} » | statut=${adr.status.name}',
        );
      }
    }

    if (activeProject != null) {
      buf
        ..writeln()
        ..writeln(
          'PROJET SPEC ACTIF : « ${activeProject.name} » (id=${activeProject.id}) — '
          '${activeProject.initiatives.length} initiative(s)',
        );
    } else if (recentProjects.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'PROJETS SPEC DU WORKSPACE : '
          '${recentProjects.take(8).map((p) => '${p.name} [id=${p.id}]').join(', ')}',
        );
    }

    buf
      ..writeln()
      ..writeln('DEMANDES RUN EXISTANTES (${runCatalog.requests.length}) :');
    if (runCatalog.requests.isEmpty) {
      buf.writeln('- Aucune demande Run enregistrée.');
    } else {
      for (final req in runCatalog.requests) {
        buf.writeln(
          '- ${req.code} (id=${req.id}) : « ${req.title} » | type=${req.type.name} | '
          'status=${req.status.name} | impact(B=${req.impact.business.name}, T=${req.impact.technical.name}) | '
          'complexity=${req.complexity.name} | risk=${req.risk.name}',
        );
      }
    }

    if (uiState != null) {
      buf
        ..writeln()
        ..writeln(
          'ÉTAT UI ACTUEL DE L’ATELIER DEMANDES : ${jsonEncode(uiState.toJson())}',
        )
        ..writeln(
          'LIMITES WIP KANBAN : ${jsonEncode(<String, int>{for (final e in runCatalog.kanbanWipLimits.entries) e.key.name: e.value})}',
        );
      if (runCatalog.savedViews.isNotEmpty) {
        buf.writeln(
          'VUES RAPIDES SAUVEGARDÉES : '
          '${runCatalog.savedViews.map((v) => '${v.name} [id=${v.id}]').join(', ')}',
        );
      }
    }

    if (selectedRequest != null) {
      buf
        ..writeln()
        ..writeln('FOCUS COURANT (DEMANDE SÉLECTIONNÉE DANS L’ATELIER) :')
        ..writeln(
          const JsonEncoder.withIndent('  ').convert(selectedRequest.toJson()),
        );
    }

    if (history.isNotEmpty) {
      final recent = history.length > maxHistoryEntries
          ? history.sublist(history.length - maxHistoryEntries)
          : history;
      buf
        ..writeln()
        ..writeln('HISTORIQUE RÉCENT DE LA CONVERSATION :');
      for (final msg in recent) {
        final role = msg.isUser ? 'UTILISATEUR' : 'ASSISTANT DEMANDES RUN';
        buf.writeln('[$role] ${msg.text}');
      }
    }

    buf
      ..writeln()
      ..writeln('DEMANDE UTILISATEUR :')
      ..writeln(userInput.trim());

    return buf.toString().trimRight();
  }

  /// Applique de façon déterministe un `"specPatch"` sur les demandes de [current].
  static RunRequestsPatchResult applyPatch(
    RunCatalog current, {
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
    required Map<String, Object?> patch,
  }) {
    final now = DateTime.now().toUtc();
    var workingCatalog = current;
    var added = 0;
    var updated = 0;
    var removed = 0;
    String? lastAffectedId;

    final rawRemove = patch['removeRequests'];
    if (rawRemove is List) {
      final removeKeys = <String>{
        for (final item in rawRemove)
          if (item is String && item.trim().isNotEmpty)
            item.trim().toLowerCase(),
      };
      if (removeKeys.isNotEmpty) {
        final kept = <RunRequest>[];
        for (final req in workingCatalog.requests) {
          if (removeKeys.contains(req.id.toLowerCase()) ||
              removeKeys.contains(req.code.toLowerCase())) {
            removed++;
          } else {
            kept.add(req);
          }
        }
        workingCatalog = RunCatalog(
          tasks: workingCatalog.tasks,
          requests: kept,
          kanbanWipLimits: workingCatalog.kanbanWipLimits,
          savedViews: workingCatalog.savedViews,
          updatedAt: now,
        );
      }
    }

    final rawRequests = patch['requests'];
    if (rawRequests is List) {
      for (final rawItem in rawRequests) {
        if (rawItem is! Map) continue;
        final item = Map<String, Object?>.from(rawItem);
        final rawId = (item['id'] as String? ?? '').trim();
        final rawCode = (item['code'] as String? ?? '').trim();

        RunRequest? existing = rawId.isNotEmpty
            ? workingCatalog.requestById(rawId)
            : null;
        existing ??= rawCode.isNotEmpty
            ? workingCatalog.requests
                  .where((r) => r.code.toLowerCase() == rawCode.toLowerCase())
                  .firstOrNull
            : null;

        final effectiveId = existing?.id ??
            (rawId.isNotEmpty ? rawId : 'runreq_${shortid.generate()}');
        final effectiveCode = rawCode.isNotEmpty
            ? rawCode
            : (existing?.code.isNotEmpty == true
                  ? existing!.code
                  : workingCatalog.nextRequestCode());
        final title = (item['title'] as String? ?? existing?.title ?? '').trim();
        if (title.isEmpty) {
          throw const FormatException(
            'Chaque demande du specPatch doit contenir un titre non vide.',
          );
        }

        final nextImpact = item['impact'] is Map
            ? _mergeImpact(
                existing?.impact ?? RunRequestImpact.defaultImpact,
                Map<String, Object?>.from(item['impact'] as Map),
              )
            : (existing?.impact ?? RunRequestImpact.defaultImpact);

        final nextScope = item['scope'] is Map
            ? _mergeScope(
                existing?.scope ?? RunTaskScope.empty,
                Map<String, Object?>.from(item['scope'] as Map),
                domainCatalog,
              )
            : (existing?.scope ?? RunTaskScope.empty);

        final nextLinks = item['links'] is Map
            ? _mergeLinks(
                existing?.links ?? RunRequestLinks.empty,
                Map<String, Object?>.from(item['links'] as Map),
                workingCatalog,
                adrCatalog,
              )
            : (existing?.links ?? RunRequestLinks.empty);

        final nextTags = item['tags'] is List
            ? <String>[
                for (final t in (item['tags'] as List))
                  if (t is String && t.trim().isNotEmpty) t.trim(),
              ]
            : (existing?.tags ?? const <String>[]);

        final nextSubtasks = item['subtasks'] is List
            ? _parseSubtasks(item['subtasks'] as List)
            : (existing?.subtasks ?? const <RunRequestSubtask>[]);

        final nextTypeDetails = item['typeDetails'] is Map
            ? _mergeTypeDetails(
                existing?.typeDetails ?? RunRequestTypeDetails.empty,
                Map<String, Object?>.from(item['typeDetails'] as Map),
              )
            : (existing?.typeDetails ?? RunRequestTypeDetails.empty);

        final nextStatus = item.containsKey('status')
            ? RunRequestStatus.fromJson(item['status'])
            : (existing?.status ?? RunRequestStatus.triage);
        final statusChanged =
            existing != null && existing.status != nextStatus;
        final nextSlaRaw = item['slaTargetHours'];
        final nextSlaHours = item.containsKey('slaTargetHours')
            ? (nextSlaRaw is int && nextSlaRaw > 0 ? nextSlaRaw : null)
            : existing?.slaTargetHours;

        final nextActivities = <RunRequestActivityEntry>[
          ...(existing?.activities ?? const <RunRequestActivityEntry>[]),
          if (existing == null)
            RunRequestActivityEntry(
              id: 'act_${shortid.generate()}',
              kind: RunRequestActivityKind.created,
              author: 'Assistant IA',
              message: 'Demande créée et qualifiée par l’Assistant IA.',
              timestamp: now,
            )
          else if (statusChanged)
            RunRequestActivityEntry(
              id: 'act_${shortid.generate()}',
              kind: RunRequestActivityKind.statusChange,
              author: 'Assistant IA',
              message:
                  'Statut passé de « ${existing.status.label} » à « ${nextStatus.label} ».',
              timestamp: now,
            ),
        ];

        final nextRequest = RunRequest(
          id: effectiveId,
          code: effectiveCode,
          title: title,
          description: item.containsKey('description')
              ? (item['description'] as String? ?? '').trim()
              : (existing?.description ?? ''),
          type: item.containsKey('type')
              ? RunRequestType.fromJson(item['type'])
              : (existing?.type ?? RunRequestType.productEnhancement),
          status: nextStatus,
          impact: nextImpact,
          complexity: item.containsKey('complexity')
              ? RunRequestLevel.fromJson(item['complexity'])
              : (existing?.complexity ?? RunRequestLevel.medium),
          risk: item.containsKey('risk')
              ? RunRequestLevel.fromJson(item['risk'])
              : (existing?.risk ?? RunRequestLevel.medium),
          requester: item.containsKey('requester')
              ? (item['requester'] as String? ?? '').trim()
              : (existing?.requester ?? ''),
          ownerRole: item.containsKey('ownerRole')
              ? (item['ownerRole'] as String? ?? '').trim()
              : (existing?.ownerRole ?? 'Product / SRE'),
          acceptanceCriteria: item.containsKey('acceptanceCriteria')
              ? (item['acceptanceCriteria'] as String? ?? '').trim()
              : (existing?.acceptanceCriteria ?? ''),
          triageNotes: item.containsKey('triageNotes')
              ? (item['triageNotes'] as String? ?? '').trim()
              : (existing?.triageNotes ?? ''),
          tags: nextTags,
          scope: nextScope,
          links: nextLinks,
          subtasks: nextSubtasks,
          activities: nextActivities,
          typeDetails: nextTypeDetails,
          slaTargetHours: nextSlaHours,
          statusChangedAt: existing == null || statusChanged
              ? now
              : existing.statusChangedAt,
          resolvedAt: nextStatus == RunRequestStatus.resolved
              ? (existing?.resolvedAt ?? now)
              : (nextStatus.isOpen ? null : existing?.resolvedAt),
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
        );
        nextRequest.validate();

        if (existing == null) {
          added++;
        } else {
          updated++;
        }
        lastAffectedId = nextRequest.id;
        workingCatalog = workingCatalog.upsertRequest(nextRequest);
      }
    }

    workingCatalog.validate();
    final parts = <String>[
      if (added > 0) '$added demande(s) créée(s)',
      if (updated > 0) '$updated demande(s) mise(s) à jour',
      if (removed > 0) '$removed demande(s) supprimée(s)',
    ];
    final summary = parts.isEmpty
        ? 'Aucune modification appliquée aux demandes Run.'
        : 'Demandes Run : ${parts.join(', ')}.';

    return RunRequestsPatchResult(
      catalog: workingCatalog,
      summary: summary,
      addedCount: added,
      updatedCount: updated,
      removedCount: removed,
      lastAffectedRequestId: lastAffectedId,
    );
  }

  static RunRequestImpact _mergeImpact(
    RunRequestImpact base,
    Map<String, Object?> raw,
  ) => base.copyWith(
    business: raw.containsKey('business')
        ? RunImpactLevel.fromJson(raw['business'])
        : null,
    technical: raw.containsKey('technical')
        ? RunImpactLevel.fromJson(raw['technical'])
        : null,
  );

  static RunTaskScope _mergeScope(
    RunTaskScope base,
    Map<String, Object?> raw,
    DomainCatalog domainCatalog,
  ) {
    List<String> resolveIds(
      Object? rawList,
      Iterable<({String id, String code, String name})> candidates,
      List<String> fallback,
    ) {
      if (rawList is! List) return fallback;
      final out = <String>[];
      final seen = <String>{};
      for (final item in rawList) {
        if (item is! String || item.trim().isEmpty) continue;
        final token = item.trim();
        final lower = token.toLowerCase();
        String? resolved;
        for (final c in candidates) {
          if (c.id == token ||
              c.code.toLowerCase() == lower ||
              c.name.toLowerCase() == lower) {
            resolved = c.id;
            break;
          }
        }
        final target = resolved ?? token;
        if (seen.add(target)) out.add(target);
      }
      return out;
    }

    final domainIds = resolveIds(
      raw['domainIds'],
      domainCatalog.domains.map(
        (d) => (id: d.id, code: d.domainCode, name: d.name),
      ),
      base.domainIds,
    );
    final envIds = resolveIds(
      raw['environmentIds'],
      domainCatalog.environments.map(
        (e) => (id: e.id, code: e.environmentCode, name: e.name),
      ),
      base.environmentIds,
    );
    final serviceIds = resolveIds(
      raw['serviceIds'],
      domainCatalog.microservices.map(
        (s) => (id: s.id, code: s.serviceCode, name: s.name),
      ),
      base.serviceIds,
    );
    final itLayers = raw['itLayers'] is List
        ? <ItScopeLayer>[
            for (final item in (raw['itLayers'] as List))
              if (ItScopeLayer.fromJson(item) != null)
                ItScopeLayer.fromJson(item)!,
          ]
        : base.itLayers;

    return base.copyWith(
      level: raw.containsKey('level')
          ? RunTaskScopeLevel.fromJson(raw['level'])
          : null,
      domainIds: domainIds,
      environmentIds: envIds,
      serviceIds: serviceIds,
      itLayers: itLayers,
      scopeNotes: raw.containsKey('scopeNotes')
          ? (raw['scopeNotes'] as String? ?? '').trim()
          : null,
    );
  }

  static RunRequestLinks _mergeLinks(
    RunRequestLinks base,
    Map<String, Object?> raw,
    RunCatalog runCatalog,
    AdrCatalog adrCatalog,
  ) {
    List<String> resolveRunTasks(Object? rawList) {
      if (rawList is! List) return base.runTaskIds;
      final out = <String>[];
      final seen = <String>{};
      for (final item in rawList) {
        if (item is! String || item.trim().isEmpty) continue;
        final token = item.trim();
        final lower = token.toLowerCase();
        String? resolved;
        for (final t in runCatalog.tasks) {
          if (t.id == token || t.code.toLowerCase() == lower) {
            resolved = t.id;
            break;
          }
        }
        final target = resolved ?? token;
        if (seen.add(target)) out.add(target);
      }
      return out;
    }

    List<String> resolveAdrs(Object? rawList) {
      if (rawList is! List) return base.adrIds;
      final out = <String>[];
      final seen = <String>{};
      for (final item in rawList) {
        if (item is! String || item.trim().isEmpty) continue;
        final token = item.trim();
        final matched = adrCatalog.findRecord(token);
        final target = matched?.id ?? token;
        if (seen.add(target)) out.add(target);
      }
      return out;
    }

    List<RunRequestRelation> resolveRelations(Object? rawList) {
      if (rawList is! List) return base.relations;
      final out = <RunRequestRelation>[];
      final seen = <String>{};
      for (final item in rawList) {
        if (item is! Map) continue;
        final rawTarget =
            (item['targetRequestId'] ?? item['target'] ?? '').toString().trim();
        if (rawTarget.isEmpty) continue;
        final lower = rawTarget.toLowerCase();
        String? resolved;
        for (final r in runCatalog.requests) {
          if (r.id == rawTarget || r.code.toLowerCase() == lower) {
            resolved = r.id;
            break;
          }
        }
        final targetId = resolved ?? rawTarget;
        final kind = RunRequestLinkKind.fromJson(item['kind']);
        final key = '${kind.name}:$targetId';
        if (seen.add(key)) {
          out.add(RunRequestRelation(targetRequestId: targetId, kind: kind));
        }
      }
      return out;
    }

    List<SpecForgeTaskTarget> resolveWizardTargets(Object? rawList) {
      if (rawList is! List) return base.wizardTargets;
      final out = <SpecForgeTaskTarget>[];
      final seen = <SpecForgeTaskTarget>{};
      for (final item in rawList) {
        final target = SpecForgeTaskTarget.fromJson(item);
        if (target != null && seen.add(target)) out.add(target);
      }
      return out;
    }

    String? parseNullable(Object? value) {
      if (value is! String) return null;
      final trimmed = value.trim();
      return trimmed.isEmpty ? null : trimmed;
    }

    return base.copyWith(
      runTaskIds: resolveRunTasks(raw['runTaskIds']),
      adrIds: resolveAdrs(raw['adrIds']),
      relations: resolveRelations(raw['relations']),
      wizardTargets: resolveWizardTargets(raw['wizardTargets']),
      projectId: raw.containsKey('projectId')
          ? parseNullable(raw['projectId'])
          : null,
      clearProjectId:
          raw.containsKey('projectId') && parseNullable(raw['projectId']) == null,
      initiativeId: raw.containsKey('initiativeId')
          ? parseNullable(raw['initiativeId'])
          : null,
      clearInitiativeId: raw.containsKey('initiativeId') &&
          parseNullable(raw['initiativeId']) == null,
      externalRef: raw.containsKey('externalRef')
          ? (raw['externalRef'] as String? ?? '').trim()
          : null,
    );
  }

  static List<RunRequestSubtask> _parseSubtasks(List<Object?> rawList) {
    final out = <RunRequestSubtask>[];
    final seenIds = <String>{};
    for (final item in rawList) {
      if (item is! Map) continue;
      final title = (item['title'] as String? ?? '').trim();
      if (title.isEmpty) continue;
      final rawId = (item['id'] as String? ?? '').trim();
      final id = (rawId.isNotEmpty && !seenIds.contains(rawId))
          ? rawId
          : 'sub_${shortid.generate()}';
      seenIds.add(id);
      out.add(
        RunRequestSubtask(
          id: id,
          title: title,
          done: item['done'] == true,
          owner: (item['owner'] as String? ?? '').trim(),
          wizardTarget: SpecForgeTaskTarget.fromJson(item['wizardTarget']),
        ),
      );
    }
    return out;
  }

  static RunRequestTypeDetails _mergeTypeDetails(
    RunRequestTypeDetails base,
    Map<String, Object?> raw,
  ) {
    final parsed = RunRequestTypeDetails.fromJson(raw);
    return base.copyWith(
      incidentSeverity: raw.containsKey('incidentSeverity')
          ? parsed.incidentSeverity
          : null,
      incidentStartedAt: raw.containsKey('incidentStartedAt')
          ? parsed.incidentStartedAt
          : null,
      affectedUsers: raw.containsKey('affectedUsers')
          ? parsed.affectedUsers
          : null,
      workaround: raw.containsKey('workaround') ? parsed.workaround : null,
      rootCause: raw.containsKey('rootCause') ? parsed.rootCause : null,
      reproductionSteps: raw.containsKey('reproductionSteps')
          ? parsed.reproductionSteps
          : null,
      expectedBehavior: raw.containsKey('expectedBehavior')
          ? parsed.expectedBehavior
          : null,
      actualBehavior: raw.containsKey('actualBehavior')
          ? parsed.actualBehavior
          : null,
      affectedVersion: raw.containsKey('affectedVersion')
          ? parsed.affectedVersion
          : null,
      businessValue: raw.containsKey('businessValue')
          ? parsed.businessValue
          : null,
      targetUsers: raw.containsKey('targetUsers') ? parsed.targetUsers : null,
      successMetrics: raw.containsKey('successMetrics')
          ? parsed.successMetrics
          : null,
      currentPainPoint: raw.containsKey('currentPainPoint')
          ? parsed.currentPainPoint
          : null,
      targetApproach: raw.containsKey('targetApproach')
          ? parsed.targetApproach
          : null,
      estimatedEffortDays: raw.containsKey('estimatedEffortDays')
          ? parsed.estimatedEffortDays
          : null,
      architecturalDrivers: raw.containsKey('architecturalDrivers')
          ? parsed.architecturalDrivers
          : null,
      impactedContracts: raw.containsKey('impactedContracts')
          ? parsed.impactedContracts
          : null,
      migrationStrategy: raw.containsKey('migrationStrategy')
          ? parsed.migrationStrategy
          : null,
      aiUseCase: raw.containsKey('aiUseCase') ? parsed.aiUseCase : null,
      dataPrivacyPii: raw.containsKey('dataPrivacyPii')
          ? parsed.dataPrivacyPii
          : null,
      humanInTheLoop: raw.containsKey('humanInTheLoop')
          ? parsed.humanInTheLoop
          : null,
      evaluationMetrics: raw.containsKey('evaluationMetrics')
          ? parsed.evaluationMetrics
          : null,
    );
  }
}
