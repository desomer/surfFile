/// Agent IA spécialisé pour la conception et l'évolution des tâches récurrentes
/// Run, de leur usage, de leur scope et de leur diagramme d'Ishikawa IT
/// ([RunRecurringTasksAiAgent]).
library;

import 'dart:convert';

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/run/run_recurring_task.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

/// Résultat d'application d'un patch IA sur le [RunCatalog].
class RunTasksPatchResult {
  /// Crée un résultat d'application de patch Run.
  const RunTasksPatchResult({
    required this.catalog,
    required this.summary,
    required this.addedCount,
    required this.updatedCount,
    required this.removedCount,
    this.lastAffectedTaskId,
  });

  /// Catalogue Run mis à jour et validé.
  final RunCatalog catalog;

  /// Résumé synthétique en français affiché dans le chat.
  final String summary;

  /// Nombre de tâches créées.
  final int addedCount;

  /// Nombre de tâches modifiées.
  final int updatedCount;

  /// Nombre de tâches supprimées.
  final int removedCount;

  /// Identifiant de la dernière tâche créée ou modifiée par ce patch.
  final String? lastAffectedTaskId;

  /// Indique si au moins une modification a été appliquée.
  bool get hasChanges =>
      addedCount > 0 || updatedCount > 0 || removedCount > 0;
}

/// Orchestre les instructions système, la construction du contexte et la fusion
/// déterministe des patches JSON pour les tâches récurrentes Run.
abstract final class RunRecurringTasksAiAgent {
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames = <String>{
    ...SpecForgeToolRegistry.runToolNames,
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
    'inspect_business_object',
    'get_business_rules',
    'get_project_audit_report',
  };

  /// Ensemble complet des outils déclarables pour l'agent Run & Ishikawa IT.
  static const Set<String> toolNames = <String>{
    ...workspaceToolNames,
    ...projectToolNames,
  };

  /// Guide statique combinant le schéma `"specPatch"` et le guide des outils.
  static String get staticGuide =>
      '$patchSchemaGuide\n\n---\n\n${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';

  /// Instruction système de l'Architecte SRE & Exploitation Run.
  static const String systemInstruction = r'''
Tu es un Architecte SRE / DevOps & Exploitation IT senior, spécialiste de la gestion des tâches récurrentes Run, de l’analyse causale (diagrammes d’Ishikawa adaptés aux problèmes informatiques) et de la remédiation opérationnelle.

Ta mission dans la rubrique **Demandes et exploitation › Tâches récurrentes** est d’aider l’utilisateur à créer, structurer, compléter et maintenir des tâches récurrentes d’exploitation :
1. **Définition opérationnelle** : titre clair, description, cadence (`continuous|hourly|daily|weekly|monthly|quarterly|onIncident`), planification lisible/cron (`scheduleExpression`), priorité (`critical|high|medium|low`) et activation (`enabled`).
2. **Usage** (`usage`) :
   - `kind` : `incidentPrevention`, `maintenance`, `monitoringAudit`, `securityCompliance`, `capacityFinOps`, `backupRecovery`
   - `purposeSummary` : à quoi sert la tâche et quels incidents elle prévient
   - `expectedOutcome` : critère concret de conformité/succès
   - `executionMode` : `manual`, `semiAutomated`, `automated`
   - `estimatedDurationMinutes` : entier ≥ 0
   - `ownerRole` : équipe ou rôle responsable (ex. `SRE / Ops`, `DBA`, `Sécurité`)
3. **Scope** (`scope`) :
   - `level` : `global`, `domain`, `environment`, `service`
   - `domainIds`, `environmentIds`, `serviceIds` : rattache aux identifiants (ou codes) existants du `DomainCatalog` fournis dans le contexte
   - `itLayers` : sous-ensemble de `infrastructure`, `network`, `database`, `messaging`, `backend`, `frontend`, `security`, `observability`
   - `scopeNotes` : précisions libres (cluster, région, plage horaire…)
4. **Diagramme d’Ishikawa IT** (`ishikawa`) :
   - `problemEffect` : le problème ou incident informatique cible (tête du poisson)
   - `nodes` : actions possibles réparties sur les 6 axes informatiques :
     * `infrastructure` (Infra & Réseau)
     * `software` (Logiciel & Code)
     * `data` (Données & Stockage)
     * `configuration` (Config & Déploiement)
     * `dependenciesSecurity` (Dépendances & Sécurité)
     * `operationsHuman` (Exploitation & Humain)
   - Chaque nœud précise : `cause` (cause/symptôme IT), `actionTitle` (action concrète), `actionKind` (`diagnostic|remediation|prevention`), `risk` (`safe|moderate|high`), `commandOrProcedure` (commande CLI, requête SQL/PromQL ou procédure courte) et `automated` (`true|false`).

RÈGLES STRICTES :
- Lors de la création d’une nouvelle tâche, omets `"id"` (ou mets null) pour générer un identifiant unique et génère un diagramme d’Ishikawa IT réaliste avec au moins 3 à 6 actions couvrant plusieurs axes pertinents (`diagnostic`, `remediation`, `prevention`).
- Lors de la modification d’une tâche existante (notamment la tâche sélectionnée dans l’atelier), conserve son `"id"` et son `"code"` exacts et ne perds pas les nœuds Ishikawa existants sauf demande de suppression.
- Réponds EXCLUSIVEMENT en français pour les explications et contenus métier (`message`, `askUser`, champs Run) et renvoie UNIQUEMENT un objet JSON valide (aucun Markdown, aucun texte hors JSON) en plaçant `"message"` EN PREMIER :
{
  "message": "Synthèse SRE en français",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de cadrage Run ?",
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
- Lorsque la demande est suffisamment claire pour créer ou mettre à jour une tâche, mets `"askUser": null` et fournis un `"specPatch"`.
''';

  /// Guide décrivant le schéma JSON attendu dans `"specPatch"`.
  static const String patchSchemaGuide = '''
SCHÉMA "specPatch" POUR LES TÂCHES RÉCURRENTES RUN :
{
  "tasks": [
    {
      "id": "runtask_existant (optionnel — omettre pour créer)",
      "code": "RUN-004 (optionnel — auto-incrémenté si omis)",
      "title": "Audit des sauvegardes PostgreSQL et test de restauration",
      "description": "Vérifier l’intégrité des snapshots quotidiens et exécuter un test de restauration en sandbox.",
      "cadence": "continuous|hourly|daily|weekly|monthly|quarterly|onIncident",
      "scheduleExpression": "Tous les mercredis 06:00 UTC",
      "priority": "critical|high|medium|low",
      "enabled": true,
      "usage": {
        "kind": "incidentPrevention|maintenance|monitoringAudit|securityCompliance|capacityFinOps|backupRecovery",
        "purposeSummary": "Garantir la capacité de reprise après sinistre (RPO/RTO).",
        "expectedOutcome": "Restauration complète validée sous 30 min avec 0 erreur de checksum.",
        "executionMode": "manual|semiAutomated|automated",
        "estimatedDurationMinutes": 30,
        "ownerRole": "DBA / SRE"
      },
      "scope": {
        "level": "global|domain|environment|service",
        "domainIds": ["id_ou_domainCode"],
        "environmentIds": ["id_ou_environmentCode"],
        "serviceIds": ["id_ou_serviceCode"],
        "itLayers": ["infrastructure", "network", "database", "messaging", "backend", "frontend", "security", "observability"],
        "scopeNotes": "Clusters PostgreSQL production & staging"
      },
      "ishikawa": {
        "problemEffect": "Impossibilité de restaurer la base en cas d’incident majeur",
        "nodes": [
          {
            "id": "ish_existant (optionnel — omettre pour créer)",
            "category": "infrastructure|software|data|configuration|dependenciesSecurity|operationsHuman",
            "cause": "Volume de snapshots saturé ou droits KMS expirés",
            "actionTitle": "Vérifier l’espace S3 et la dernière sauvegarde WAL",
            "actionKind": "diagnostic|remediation|prevention",
            "risk": "safe|moderate|high",
            "commandOrProcedure": "pgbackrest --stanza=main info",
            "automated": false
          }
        ]
      }
    }
  ],
  "removeTasks": ["id ou RUN-xxx à supprimer"]
}
''';

  /// Construit le prompt complet envoyé au modèle pour un tour de chat Run.
  static String buildTurnPrompt({
    required RunCatalog runCatalog,
    required DomainCatalog domainCatalog,
    required List<SpecChatMessage> history,
    required String userInput,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    String? focusedTaskId,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
    int maxHistoryEntries = 10,
  }) {
    final selectedTask = runCatalog.taskById(focusedTaskId);
    final buf = StringBuffer()
      ..writeln('CONTEXTE : ATELIER RUN — TÂCHES RÉCURRENTES & ISHIKAWA IT')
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

    if (activeProject != null) {
      buf
        ..writeln()
        ..writeln(
          'PROJET SPEC ACTIF : « ${activeProject.name} » — ${activeProject.vision.ideaSummary.isNotEmpty ? activeProject.vision.ideaSummary : activeProject.initialIdea}',
        );
    }

    buf
      ..writeln()
      ..writeln(
        'TÂCHES RÉCURRENTES EXISTANTES (${runCatalog.tasks.length}) :',
      );
    if (runCatalog.tasks.isEmpty) {
      buf.writeln('- Aucune tâche récurrente enregistrée.');
    } else {
      for (final task in runCatalog.tasks) {
        buf.writeln(
          '- ${task.code} (id=${task.id}) : « ${task.title} » | cadence=${task.cadence.name} | '
          'usage=${task.usage.kind.name} | scope=${task.scope.level.name} | '
          'ishikawa=${task.ishikawa.nodes.length} action(s) | active=${task.enabled}',
        );
      }
    }

    if (selectedTask != null) {
      buf
        ..writeln()
        ..writeln('FOCUS COURANT (TÂCHE SÉLECTIONNÉE DANS L’ATELIER) :')
        ..writeln(
          const JsonEncoder.withIndent('  ').convert(selectedTask.toJson()),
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
        final role = msg.isUser ? 'UTILISATEUR' : 'ASSISTANT SRE';
        buf.writeln('[$role] ${msg.text}');
      }
    }

    buf
      ..writeln()
      ..writeln('DEMANDE UTILISATEUR :')
      ..writeln(userInput.trim());

    return buf.toString().trimRight();
  }

  /// Applique de façon déterministe un `"specPatch"` sur [current].
  static RunTasksPatchResult applyPatch(
    RunCatalog current, {
    required DomainCatalog domainCatalog,
    required Map<String, Object?> patch,
  }) {
    final now = DateTime.now().toUtc();
    var workingCatalog = current;
    var added = 0;
    var updated = 0;
    var removed = 0;
    String? lastAffectedId;

    final rawRemove = patch['removeTasks'];
    if (rawRemove is List) {
      final removeKeys = <String>{
        for (final item in rawRemove)
          if (item is String && item.trim().isNotEmpty)
            item.trim().toLowerCase(),
      };
      if (removeKeys.isNotEmpty) {
        final kept = <RunRecurringTask>[];
        for (final task in workingCatalog.tasks) {
          if (removeKeys.contains(task.id.toLowerCase()) ||
              removeKeys.contains(task.code.toLowerCase())) {
            removed++;
          } else {
            kept.add(task);
          }
        }
        workingCatalog = RunCatalog(
          tasks: kept,
          requests: workingCatalog.requests,
          kanbanWipLimits: workingCatalog.kanbanWipLimits,
          savedViews: workingCatalog.savedViews,
          updatedAt: now,
        );
      }
    }

    final rawTasks = patch['tasks'];
    if (rawTasks is List) {
      for (final rawItem in rawTasks) {
        if (rawItem is! Map) continue;
        final item = Map<String, Object?>.from(rawItem);
        final rawId = (item['id'] as String? ?? '').trim();
        final rawCode = (item['code'] as String? ?? '').trim();

        RunRecurringTask? existing = rawId.isNotEmpty
            ? workingCatalog.taskById(rawId)
            : null;
        existing ??= rawCode.isNotEmpty
            ? workingCatalog.tasks
                  .where((t) => t.code.toLowerCase() == rawCode.toLowerCase())
                  .firstOrNull
            : null;

        final effectiveId = existing?.id ??
            (rawId.isNotEmpty ? rawId : 'runtask_${shortid.generate()}');
        final effectiveCode = rawCode.isNotEmpty
            ? rawCode
            : (existing?.code.isNotEmpty == true
                  ? existing!.code
                  : workingCatalog.nextCode());
        final title = (item['title'] as String? ?? existing?.title ?? '').trim();
        if (title.isEmpty) {
          throw const FormatException(
            'Chaque tâche du specPatch doit contenir un titre non vide.',
          );
        }

        final nextUsage = _parseUsage(item['usage'], existing?.usage);
        final nextScope = _parseScope(
          item['scope'],
          existing?.scope,
          domainCatalog,
        );
        final nextIshikawa = _parseIshikawa(
          item['ishikawa'],
          existing?.ishikawa,
        );

        final task = RunRecurringTask(
          id: effectiveId,
          code: effectiveCode,
          title: title,
          description:
              (item['description'] as String? ?? existing?.description ?? '')
                  .trim(),
          cadence: item.containsKey('cadence')
              ? RunTaskCadence.fromJson(item['cadence'])
              : (existing?.cadence ?? RunTaskCadence.weekly),
          scheduleExpression:
              (item['scheduleExpression'] as String? ??
                      existing?.scheduleExpression ??
                      '')
                  .trim(),
          priority: item.containsKey('priority')
              ? RunTaskPriority.fromJson(item['priority'])
              : (existing?.priority ?? RunTaskPriority.medium),
          enabled: item.containsKey('enabled')
              ? item['enabled'] != false
              : (existing?.enabled ?? true),
          usage: nextUsage,
          scope: nextScope,
          ishikawa: nextIshikawa,
          createdAt: existing?.createdAt ?? now,
          updatedAt: now,
        );
        task.validate();

        if (existing == null) {
          added++;
        } else {
          updated++;
        }
        lastAffectedId = task.id;
        workingCatalog = workingCatalog.upsertTask(task);
      }
    }

    workingCatalog.validate();
    final parts = <String>[
      if (added > 0) '$added tâche(s) ajoutée(s)',
      if (updated > 0) '$updated tâche(s) mise(s) à jour',
      if (removed > 0) '$removed tâche(s) supprimée(s)',
    ];
    return RunTasksPatchResult(
      catalog: workingCatalog,
      summary: parts.isEmpty ? 'Aucune modification Run appliquée.' : parts.join(' · '),
      addedCount: added,
      updatedCount: updated,
      removedCount: removed,
      lastAffectedTaskId: lastAffectedId,
    );
  }

  static RunTaskUsage _parseUsage(Object? raw, RunTaskUsage? existing) {
    final base = existing ?? RunTaskUsage.empty;
    if (raw is! Map) return base;
    final map = Map<String, Object?>.from(raw);
    final parsedDuration = map['estimatedDurationMinutes'];
    return base.copyWith(
      kind: map.containsKey('kind')
          ? RunTaskUsageKind.fromJson(map['kind'])
          : base.kind,
      purposeSummary: map.containsKey('purposeSummary')
          ? (map['purposeSummary'] as String? ?? '').trim()
          : base.purposeSummary,
      expectedOutcome: map.containsKey('expectedOutcome')
          ? (map['expectedOutcome'] as String? ?? '').trim()
          : base.expectedOutcome,
      executionMode: map.containsKey('executionMode')
          ? RunTaskExecutionMode.fromJson(map['executionMode'])
          : base.executionMode,
      estimatedDurationMinutes: parsedDuration is int
          ? parsedDuration.clamp(0, 100000)
          : (parsedDuration is num
                ? parsedDuration.round().clamp(0, 100000)
                : base.estimatedDurationMinutes),
      ownerRole: map.containsKey('ownerRole')
          ? (map['ownerRole'] as String? ?? '').trim()
          : base.ownerRole,
    );
  }

  static RunTaskScope _parseScope(
    Object? raw,
    RunTaskScope? existing,
    DomainCatalog domainCatalog,
  ) {
    final base = existing ?? RunTaskScope.empty;
    if (raw is! Map) return base;
    final map = Map<String, Object?>.from(raw);

    List<String> resolveDomains(Object? val) {
      if (val is! List) return base.domainIds;
      final out = <String>[];
      for (final entry in val) {
        if (entry is! String || entry.trim().isEmpty) continue;
        final token = entry.trim();
        final match = domainCatalog.domains
            .where(
              (d) =>
                  d.id == token ||
                  d.domainCode.toLowerCase() == token.toLowerCase() ||
                  d.name.toLowerCase() == token.toLowerCase(),
            )
            .firstOrNull;
        out.add(match?.id ?? token);
      }
      return out;
    }

    List<String> resolveEnvironments(Object? val) {
      if (val is! List) return base.environmentIds;
      final out = <String>[];
      for (final entry in val) {
        if (entry is! String || entry.trim().isEmpty) continue;
        final token = entry.trim();
        final match = domainCatalog.environments
            .where(
              (e) =>
                  e.id == token ||
                  e.environmentCode.toLowerCase() == token.toLowerCase() ||
                  e.name.toLowerCase() == token.toLowerCase(),
            )
            .firstOrNull;
        out.add(match?.id ?? token);
      }
      return out;
    }

    List<String> resolveServices(Object? val) {
      if (val is! List) return base.serviceIds;
      final out = <String>[];
      for (final entry in val) {
        if (entry is! String || entry.trim().isEmpty) continue;
        final token = entry.trim();
        final match = domainCatalog.microservices
            .where(
              (s) =>
                  s.id == token ||
                  s.serviceCode.toLowerCase() == token.toLowerCase() ||
                  s.name.toLowerCase() == token.toLowerCase(),
            )
            .firstOrNull;
        out.add(match?.id ?? token);
      }
      return out;
    }

    List<ItScopeLayer> parseLayers(Object? val) {
      if (val is! List) return base.itLayers;
      return [
        for (final entry in val)
          ?ItScopeLayer.fromJson(entry),
      ];
    }

    return RunTaskScope(
      level: map.containsKey('level')
          ? RunTaskScopeLevel.fromJson(map['level'])
          : base.level,
      domainIds: resolveDomains(map['domainIds']),
      environmentIds: resolveEnvironments(map['environmentIds']),
      serviceIds: resolveServices(map['serviceIds']),
      itLayers: parseLayers(map['itLayers']),
      scopeNotes: map.containsKey('scopeNotes')
          ? (map['scopeNotes'] as String? ?? '').trim()
          : base.scopeNotes,
    );
  }

  static ItIshikawaDiagram _parseIshikawa(
    Object? raw,
    ItIshikawaDiagram? existing,
  ) {
    final base = existing ?? ItIshikawaDiagram.empty;
    if (raw is! Map) return base;
    final map = Map<String, Object?>.from(raw);
    final problemEffect = map.containsKey('problemEffect')
        ? (map['problemEffect'] as String? ?? '').trim()
        : base.problemEffect;

    final rawNodes = map['nodes'];
    if (rawNodes is! List) {
      return base.copyWith(problemEffect: problemEffect);
    }

    final nodes = <ItIshikawaActionNode>[];
    final seenIds = <String>{};
    for (final item in rawNodes) {
      if (item is! Map) continue;
      final nodeMap = Map<String, Object?>.from(item);
      final rawId = (nodeMap['id'] as String? ?? '').trim();
      var id = rawId.isNotEmpty ? rawId : 'ish_${shortid.generate()}';
      while (!seenIds.add(id)) {
        id = 'ish_${shortid.generate()}';
      }
      final actionTitle = (nodeMap['actionTitle'] as String? ?? '').trim();
      if (actionTitle.isEmpty) continue;
      nodes.add(
        ItIshikawaActionNode(
          id: id,
          category: ItIshikawaCategory.fromJson(nodeMap['category']),
          cause: (nodeMap['cause'] as String? ?? '').trim(),
          actionTitle: actionTitle,
          actionKind: ItIshikawaActionKind.fromJson(nodeMap['actionKind']),
          risk: ItIshikawaActionRisk.fromJson(nodeMap['risk']),
          commandOrProcedure:
              (nodeMap['commandOrProcedure'] as String? ?? '').trim(),
          automated: nodeMap['automated'] == true,
        ),
      );
    }

    return ItIshikawaDiagram(problemEffect: problemEffect, nodes: nodes);
  }
}
