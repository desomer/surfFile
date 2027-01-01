part of '../spec_forge_controller.dart';

/// Gestion des tâches récurrentes Run, diagrammes d’Ishikawa IT et chat IA Run.
mixin _SpecForgeRunTasksMixin
    on _SpecForgeControllerBase, _SpecForgeAiCoreMixin {
  // ---------------------------------------------------------------------------
  // Gestion des tâches récurrentes Run & diagrammes d'Ishikawa IT
  // ---------------------------------------------------------------------------

  /// Valide, persiste et publie le catalogue Run [updated] (tâches récurrentes
  /// globales + backlog de demandes Run actif).
  Future<void> updateRunCatalog(RunCatalog updated) async {
    _requireEditablePage();
    updated.validate();
    if (_runCatalog == updated) return;
    _runCatalogStore.ensureWritable();
    final active = activeBacklogFor(RequestsBacklogScope.run);
    final tasksChanged = !listEquals(_runRecurringTasks, updated.tasks);
    _runRecurringTasks = updated.tasks;
    _runBacklogCatalogsById[active.id] = updated;
    _syncActiveBacklogCache(RequestsBacklogScope.run);
    if (active.usesRootStorage) {
      await _saveBacklog(RequestsBacklogScope.run, active);
    } else {
      if (tasksChanged) {
        final rootBacklog = _runBacklogRegistry.backlogs
            .where((b) => b.usesRootStorage)
            .firstOrNull;
        final rootCat = rootBacklog == null
            ? RunCatalog.empty
            : (_runBacklogCatalogsById[rootBacklog.id] ?? RunCatalog.empty);
        final rootWithTasks = RunCatalog(
          tasks: _runRecurringTasks,
          requests: rootCat.requests,
          kanbanWipLimits: rootCat.kanbanWipLimits,
          savedViews: rootCat.savedViews,
          updatedAt: DateTime.now().toUtc(),
        );
        if (rootBacklog != null) {
          _runBacklogCatalogsById[rootBacklog.id] = rootWithTasks;
          await _saveBacklog(RequestsBacklogScope.run, rootBacklog);
        } else {
          await _trackSave(
            'run:tasks',
            'Tâches d’exploitation',
            () => _runCatalogStore.saveCatalog(_withRunTasks(rootWithTasks)),
          );
        }
      }
      await _saveBacklog(RequestsBacklogScope.run, active);
    }
    _scheduleSearchIndexRunCatalogSync(_runCatalog);
    notifyListeners();
  }

  /// Crée ou met à jour une tâche récurrente Run [task] et la persiste.
  Future<RunRecurringTask> upsertRunTask(RunRecurringTask task) async {
    final now = DateTime.now().toUtc();
    final existing = _runCatalog.taskById(task.id);
    final effectiveCode = task.code.trim().isNotEmpty
        ? task.code.trim()
        : (existing?.code.trim().isNotEmpty == true
              ? existing!.code
              : _runCatalog.nextCode());
    final normalized = task.copyWith(
      code: effectiveCode,
      createdAt: existing?.createdAt ?? task.createdAt,
      updatedAt: now,
    );
    normalized.validate();
    await updateRunCatalog(_runCatalog.upsertTask(normalized));
    return normalized;
  }

  /// Supprime la tâche récurrente identifiée par [taskId].
  Future<void> deleteRunTask(String taskId) async {
    if (_runCatalog.taskById(taskId) == null) return;
    await updateRunCatalog(_runCatalog.deleteTask(taskId));
  }

  /// Active ou met en pause la tâche récurrente [taskId].
  Future<RunRecurringTask?> toggleRunTaskEnabled(String taskId) async {
    final existing = _runCatalog.taskById(taskId);
    if (existing == null) return null;
    final updated = existing.copyWith(
      enabled: !existing.enabled,
      updatedAt: DateTime.now().toUtc(),
    );
    await updateRunCatalog(_runCatalog.upsertTask(updated));
    return updated;
  }

  /// Enregistre une exécution de la tâche [taskId] dans son suivi d'usage.
  Future<RunRecurringTask?> recordRunTaskExecution(
    String taskId, {
    String? notes,
  }) async {
    final existing = _runCatalog.taskById(taskId);
    if (existing == null) return null;
    final now = DateTime.now().toUtc();
    final nextUsage = existing.usage.copyWith(
      executionCount: existing.usage.executionCount + 1,
      lastExecutedAt: now,
      lastExecutionNotes: notes?.trim() ?? existing.usage.lastExecutionNotes,
    );
    final updated = existing.copyWith(usage: nextUsage, updatedAt: now);
    await updateRunCatalog(_runCatalog.upsertTask(updated));
    return updated;
  }

  /// Amorçage de 3 tâches récurrentes SRE/IT de référence si elles sont absentes.
  Future<int> seedDefaultRunTasks() async {
    final existingCodes = {
      for (final task in _runCatalog.tasks) task.code.trim().toUpperCase(),
    };
    final now = DateTime.now().toUtc();
    final templates = <RunRecurringTask>[
      RunRecurringTask(
        id: 'run_task_tls_secrets',
        code: 'RUN-001',
        title: 'Contrôle des certificats TLS & expiration des secrets',
        description: 'Vérifier la validité des certificats TLS Ingress/API, la rotation des clés JWT/API et l’état des renouvellements cert-manager.',
        cadence: RunTaskCadence.weekly,
        scheduleExpression: 'Tous les lundis 08:00 UTC',
        priority: RunTaskPriority.critical,
        usage: const RunTaskUsage(
          kind: RunTaskUsageKind.securityCompliance,
          purposeSummary: 'Éviter les coupures brutales HTTPS/API et l’expiration silencieuse des secrets inter-services.',
          expectedOutcome: 'Aucun certificat à moins de 21 jours d’expiration et 100 % des secrets synchronisés.',
          executionMode: RunTaskExecutionMode.semiAutomated,
          estimatedDurationMinutes: 15,
          ownerRole: 'SRE / Sécurité',
        ),
        scope: RunTaskScope(
          level: RunTaskScopeLevel.environment,
          environmentIds: [
            for (final env in _domainCatalog.environments) env.id,
          ],
          itLayers: const [
            ItScopeLayer.network,
            ItScopeLayer.security,
            ItScopeLayer.infrastructure,
          ],
          scopeNotes: 'Ingress TLS, passerelles API et coffres de secrets.',
        ),
        ishikawa: ItIshikawaDiagram(
          problemEffect: 'Panne TLS / Erreurs 503 & rejet d’authentification',
          nodes: const [
            ItIshikawaActionNode(
              id: 'ish_tls_1',
              category: ItIshikawaCategory.infrastructure,
              cause: 'Challenge ACME bloqué par pare-feu ou DNS',
              actionTitle: 'Vérifier la résolution DNS & les ports 80/443',
              actionKind: ItIshikawaActionKind.diagnostic,
              risk: ItIshikawaActionRisk.safe,
              commandOrProcedure: 'kubectl describe certificate -A ; openssl s_client -connect api:443',
            ),
            ItIshikawaActionNode(
              id: 'ish_tls_2',
              category: ItIshikawaCategory.configuration,
              cause: 'Secret TLS monté non rechargé par le proxy',
              actionTitle: 'Forcer le rechargement du contrôleur Ingress',
              actionKind: ItIshikawaActionKind.remediation,
              risk: ItIshikawaActionRisk.moderate,
              commandOrProcedure:
                  'kubectl rollout restart deployment/ingress-nginx-controller',
            ),
            ItIshikawaActionNode(
              id: 'ish_tls_3',
              category: ItIshikawaCategory.dependenciesSecurity,
              cause: 'Token API externe ou clé OAuth proche d’expiration',
              actionTitle: 'Effectuer la rotation double-clé sans coupure',
              actionKind: ItIshikawaActionKind.remediation,
              risk: ItIshikawaActionRisk.high,
              commandOrProcedure: 'Générer clé secondaire -> déployer env -> révoquer ancienne clé',
            ),
            ItIshikawaActionNode(
              id: 'ish_tls_4',
              category: ItIshikawaCategory.operationsHuman,
              cause: 'Alerte d’expiration absente ou routée vers un canal mort',
              actionTitle: 'Configurer l’alerte Prometheus J-30 / J-14 / J-7',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.safe,
              automated: true,
              commandOrProcedure:
                  'probe_ssl_earliest_cert_expiry - time() < 86400 * 21',
            ),
          ],
        ),
        createdAt: now,
        updatedAt: now,
      ),
      RunRecurringTask(
        id: 'run_task_db_pool_health',
        code: 'RUN-002',
        title: 'Santé Base de données, requêtes lentes & pool de connexions',
        description: 'Analyser les requêtes lentes, la fragmentation d’index, les verrous longs et la saturation du pool de connexions.',
        cadence: RunTaskCadence.daily,
        scheduleExpression: 'Tous les jours 07:30 UTC',
        priority: RunTaskPriority.high,
        usage: const RunTaskUsage(
          kind: RunTaskUsageKind.incidentPrevention,
          purposeSummary: 'Prévenir les timeouts API en cascade causés par l’épuisement des connexions SQL ou des verrous.',
          expectedOutcome: 'Utilisation du pool < 75 %, 0 requête bloquante > 30s, latence p95 nominale.',
          executionMode: RunTaskExecutionMode.semiAutomated,
          estimatedDurationMinutes: 20,
          ownerRole: 'DBA / Backend SRE',
        ),
        scope: RunTaskScope(
          level: RunTaskScopeLevel.domain,
          domainIds: [for (final d in _domainCatalog.domains) d.id],
          itLayers: const [
            ItScopeLayer.database,
            ItScopeLayer.backend,
            ItScopeLayer.observability,
          ],
          scopeNotes: 'Bases PostgreSQL principales et pools PgBouncer.',
        ),
        ishikawa: ItIshikawaDiagram(
          problemEffect: 'Saturation pool SQL & timeouts HTTP 504',
          nodes: const [
            ItIshikawaActionNode(
              id: 'ish_db_1',
              category: ItIshikawaCategory.data,
              cause: 'Verrous longs ou transactions idle in transaction',
              actionTitle: 'Lister les sessions bloquantes (pg_stat_activity)',
              actionKind: ItIshikawaActionKind.diagnostic,
              risk: ItIshikawaActionRisk.safe,
              commandOrProcedure: "SELECT pid, state, wait_event, query FROM pg_stat_activity WHERE state <> 'idle';",
            ),
            ItIshikawaActionNode(
              id: 'ish_db_2',
              category: ItIshikawaCategory.software,
              cause: 'Requête N+1 ou connexion non fermée après exception',
              actionTitle:
                  'Activer le timeout de requête & inspecter les traces APM',
              actionKind: ItIshikawaActionKind.remediation,
              risk: ItIshikawaActionRisk.moderate,
              commandOrProcedure: 'SET statement_timeout = \'15s\';',
            ),
            ItIshikawaActionNode(
              id: 'ish_db_3',
              category: ItIshikawaCategory.data,
              cause: 'Index manquant ou statistiques périmées',
              actionTitle: 'Lancer ANALYZE et créer l’index CONCURRENTLY',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.moderate,
              commandOrProcedure: 'VACUUM ANALYZE;',
            ),
            ItIshikawaActionNode(
              id: 'ish_db_4',
              category: ItIshikawaCategory.configuration,
              cause: 'Taille max_connections sous-dimensionnée par pod',
              actionTitle: 'Ajuster le ratio pool applicatif / replicas',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.safe,
            ),
          ],
        ),
        createdAt: now,
        updatedAt: now,
      ),
      RunRecurringTask(
        id: 'run_task_disk_dlq_hygiene',
        code: 'RUN-003',
        title: 'Hygiène stockage, rétention logs & files Dead-Letter (DLQ)',
        description: 'Surveiller la croissance des volumes persistants, purger les artefacts expirés et rejouer ou analyser les messages en DLQ.',
        cadence: RunTaskCadence.weekly,
        scheduleExpression: 'Vendredi 14:00 UTC',
        priority: RunTaskPriority.medium,
        usage: const RunTaskUsage(
          kind: RunTaskUsageKind.maintenance,
          purposeSummary: 'Empêcher la saturation disque des nœuds/brokers et éviter la perte silencieuse d’événements métier en DLQ.',
          expectedOutcome: 'Disques < 70 % d’occupation et 0 message non traité en DLQ > 24h.',
          executionMode: RunTaskExecutionMode.automated,
          estimatedDurationMinutes: 25,
          ownerRole: 'Plateforme / Ops',
        ),
        scope: RunTaskScope(
          level: RunTaskScopeLevel.global,
          itLayers: const [
            ItScopeLayer.infrastructure,
            ItScopeLayer.messaging,
            ItScopeLayer.observability,
          ],
          scopeNotes:
              'Clusters Kubernetes, brokers Kafka/RabbitMQ et stockage objet.',
        ),
        ishikawa: ItIshikawaDiagram(
          problemEffect:
              'Disque plein (DiskPressure) & backlog messages bloqués',
          nodes: const [
            ItIshikawaActionNode(
              id: 'ish_dlq_1',
              category: ItIshikawaCategory.infrastructure,
              cause: 'Logs verbeux DEBUG oubliés en production',
              actionTitle: 'Vérifier l’occupation des PVC et top répertoires',
              actionKind: ItIshikawaActionKind.diagnostic,
              risk: ItIshikawaActionRisk.safe,
              commandOrProcedure: 'df -h ; du -sh /var/log/* | sort -h',
            ),
            ItIshikawaActionNode(
              id: 'ish_dlq_2',
              category: ItIshikawaCategory.data,
              cause: 'Messages empoisonnés (poison pill) en boucle',
              actionTitle: 'Isoler les payloads en DLQ et corriger le schéma',
              actionKind: ItIshikawaActionKind.remediation,
              risk: ItIshikawaActionRisk.moderate,
            ),
            ItIshikawaActionNode(
              id: 'ish_dlq_3',
              category: ItIshikawaCategory.dependenciesSecurity,
              cause: 'Service consommateur rejetant les appels (429 / 503)',
              actionTitle: 'Activer backoff exponentiel & circuit-breaker',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.safe,
            ),
            ItIshikawaActionNode(
              id: 'ish_dlq_4',
              category: ItIshikawaCategory.operationsHuman,
              cause: 'Absence de politique de rétention automatique (ILM/TTL)',
              actionTitle:
                  'Appliquer la politique de rétention 30j sur les index',
              actionKind: ItIshikawaActionKind.prevention,
              risk: ItIshikawaActionRisk.safe,
              automated: true,
            ),
          ],
        ),
        createdAt: now,
        updatedAt: now,
      ),
    ];

    var nextCatalog = _runCatalog;
    var added = 0;
    for (final template in templates) {
      if (nextCatalog.taskById(template.id) != null) {
        continue;
      }
      final codeConflict = existingCodes.contains(template.code.toUpperCase());
      final effective = codeConflict
          ? template.copyWith(code: nextCatalog.nextCode())
          : template;
      existingCodes.add(effective.code.toUpperCase());
      nextCatalog = nextCatalog.upsertTask(effective);
      added++;
    }
    if (added > 0) {
      await updateRunCatalog(nextCatalog);
    }
    return added;
  }

  Future<void> _setRunChatMessages(List<SpecChatMessage> next) async {
    _runChatMessages = List<SpecChatMessage>.unmodifiable(next);
    await _trackSave(
      'run:tasks_chat',
      'Conversation des tâches d’exploitation',
      () => _runCatalogStore.saveChatMessages(_runChatMessages),
    );
    notifyListeners();
  }

  /// Envoie un message à l'Assistant SRE & Run pour créer ou modifier des tâches récurrentes.
  Future<void> sendRunMessage(
    String text, {
    String? focusedTaskId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour cadrer la tâche récurrente Run et son diagramme d’Ishikawa IT.'
              : 'Analyse les pièces jointes et propose ou mets à jour les tâches récurrentes Run correspondantes.');
    await _runRunTurn(
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      focusedTaskId: focusedTaskId,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Run.
  Future<void> submitRunAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String? focusedTaskId,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = _runChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runRunTurn(
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      focusedTaskId: focusedTaskId,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Run avec les valeurs par défaut.
  Future<void> skipRunAskUser(String messageId, {String? focusedTaskId}) async {
    if (_isSending) return;
    final target = _runChatMessages.where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runRunTurn(
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      focusedTaskId: focusedTaskId,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Run.
  Future<void> retryLastRunTurn({String? focusedTaskId}) async {
    if (_isSending) return;
    final lastUser = _runChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour les tâches récurrentes Run.',
      ),
    );
    await _runRunTurn(
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      focusedTaskId: focusedTaskId,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Run.
  Future<void> clearRunChat() async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_runContextKey);
    await _setRunChatMessages(const <SpecChatMessage>[]);
  }

  Future<void> _runRunTurn({
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    String? focusedTaskId,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    String buildPrompt({required bool afterReply}) =>
        RunRecurringTasksAiAgent.buildTurnPrompt(
          runCatalog: _runCatalog,
          domainCatalog: _domainCatalog,
          history: _runChatMessages,
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedTaskId: focusedTaskId,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'runmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) =>
        _setRunChatMessages([..._runChatMessages, message]);

    final activeProject = _project;
    final allowedTools = activeProject != null
        ? RunRecurringTasksAiAgent.toolNames
        : RunRecurringTasksAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readGlossaryGovernance: () => _glossaryGovernance,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readRunCatalog: () => _runCatalog,
          readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
          readWorkshopCollabIndex: () => _workshopCollabIndex,
          readWorkshopCollabCache: () => _workshopCollabSessionsCache,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: allowedTools,
        );

    _isSending = true;
    _sendingRun = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Conception tâche Run & Ishikawa IT…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _setRunChatMessages([
        for (final message in _runChatMessages)
          if (message.id == answered?.id) answered! else message,
        userMessage,
      ]);

      for (
        var attempt = 0;
        attempt < SpecForgeController.maxRecoveryAttempts;
        attempt++
      ) {
        if (_stopRequested) break;
        if (attempt > 0) {
          _streamingMessage = null;
          _streamingStatus =
              'Reprise automatique (${attempt + 1}/${SpecForgeController.maxRecoveryAttempts})…';
          notifyListeners();
        }
        final parser = SpecStreamParser();
        SpecAgentResponse? parsedResponse;
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.specifications,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour des tâches récurrentes Run…',
            systemInstructionOverride:
                RunRecurringTasksAiAgent.systemInstruction,
            staticGuideOverride: RunRecurringTasksAiAgent.staticGuide,
            allowedToolNames: allowedTools,
            contextScopeKey: _runContextKey,
            contextTitle: 'Assistant SRE & Run',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'runmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partial.isNotEmpty
                    ? '$partial\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: traces,
              ),
            );
            return;
          }
          parsedResponse = response;

          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = RunRecurringTasksAiAgent.applyPatch(
              _runCatalog,
              domainCatalog: _domainCatalog,
              patch: patch,
            );
            if (applied.lastAffectedTaskId != null) {
              _lastRunAiAffectedTaskId = applied.lastAffectedTaskId;
            }
            await updateRunCatalog(applied.catalog);
            patchSummary = applied.summary;
          }
          await append(
            SpecChatMessage(
              id: 'runmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: traces,
              askUser: response.askUser,
              appliedPatchSummary: patchSummary,
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Run IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: 'Run SRE',
                  name: 'Run',
                  id: 'run_retry',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                retryProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'runmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’Assistant Run '
                  '(${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} tentative(s)) :\n'
                  '${priorCauses.length > 1 ? priorCauses.join('\n') : cause}',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
            ),
          );
          return;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingRun = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Assistant SRE & Run ».
  SpecAiContextInspection inspectRunAiContext({String? focusedTaskId}) {
    final allowedTools = _project != null
        ? RunRecurringTasksAiAgent.toolNames
        : RunRecurringTasksAiAgent.workspaceToolNames;
    final prompt = RunRecurringTasksAiAgent.buildTurnPrompt(
      runCatalog: _runCatalog,
      domainCatalog: _domainCatalog,
      history: _runChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedTaskId: focusedTaskId,
      forceFollowUpQuestions: false,
      activeProject: _project,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations(
      toolNames: allowedTools,
      allowedToolNames: allowedTools,
    );
    return _buildInspection(
      scopeKey: _runContextKey,
      title: 'Assistant SRE & Run',
      systemInstruction: RunRecurringTasksAiAgent.systemInstruction,
      staticGuide: RunRecurringTasksAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }
}
