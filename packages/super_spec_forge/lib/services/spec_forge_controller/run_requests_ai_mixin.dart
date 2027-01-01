part of '../spec_forge_controller.dart';

/// Découpage IA de User Stories, actions d’outils et chat IA des demandes Run & Build.
mixin _SpecForgeRunRequestsAiMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeAiCoreMixin,
        _SpecForgeRunRequestsMixin {
  /// Inspecte le contexte IA complet (instruction système, schéma de patch,
  /// contexte Feature Spec+UX+Gherkin et dernier contexte réellement envoyé)
  /// pour le Chat IA du Wizard User Stories.
  SpecAiContextInspection inspectUserStorySlicingAiContext({
    required SpecForgeProject project,
    required SpecInitiative initiative,
    required SpecFeatureSpec feature,
    required UserStorySlicingConfig config,
    required List<UserStoryDraft> currentDrafts,
    String userInstruction = '',
  }) {
    final prompt = UserStorySlicingAiAgent.buildPrompt(
      project: project,
      initiative: initiative,
      feature: feature,
      config: config,
      currentDrafts: currentDrafts,
      userInstruction: userInstruction.trim().isNotEmpty
          ? userInstruction.trim()
          : _previewPlaceholderUserInput,
    );
    final tools = _previewToolDeclarations(
      toolNames: UserStorySlicingAiAgent.toolNames,
      allowedToolNames: UserStorySlicingAiAgent.toolNames,
    );
    return _buildInspection(
      scopeKey: 'user_story_slicing:${feature.id}',
      title: 'Assistant User Stories · ${feature.displayLabel}',
      systemInstruction: UserStorySlicingAiAgent.systemInstruction,
      staticGuide: UserStorySlicingAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
      enforceJsonResponse: false,
    );
  }

  /// Exécute un tour de l'agent IA [UserStorySlicingAiAgent] pour affiner le
  /// découpage SPIDR / INVEST des User Stories d'une Feature validée, tout en
  /// enregistrant le contexte envoyé (bouton « Context ») et les métriques
  /// temps/tokens/coût.
  Future<UserStorySlicingAiResult> runUserStorySlicingAi({
    required SpecForgeProject project,
    required SpecInitiative initiative,
    required SpecFeatureSpec feature,
    required UserStorySlicingConfig config,
    required List<UserStoryDraft> currentDrafts,
    required String userInstruction,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    ValueChanged<String>? onStreamMessage,
    ValueChanged<String>? onStreamStatus,
    ValueChanged<List<VibeToolTrace>>? onToolTraces,
    ValueChanged<AiUsageMetrics>? onLiveUsage,
    ValueChanged<int>? onStreamCharCount,
  }) async {
    final prompt = UserStorySlicingAiAgent.buildPrompt(
      project: project,
      initiative: initiative,
      feature: feature,
      config: config,
      currentDrafts: currentDrafts,
      userInstruction: userInstruction,
    );

    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => project,
          readCompanyGlossary: () => _companyGlossary,
          readGlossaryGovernance: () => _glossaryGovernance,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readEnterpriseRateCard: () => _enterpriseRateCard,
          readAdrCatalog: () => _adrCatalog,
          readRunCatalog: () => _runCatalog,
          readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
          readWorkshopCollabIndex: () => _workshopCollabIndex,
          readWorkshopCollabCache: () => _workshopCollabSessionsCache,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: UserStorySlicingAiAgent.toolNames,
        );
    final effectiveTools = _resolveEffectiveToolDeclarations(
      registry,
      UserStorySlicingAiAgent.toolNames,
    );

    final conversationContents = <Map<String, Object?>>[
      <String, Object?>{
        'role': 'user',
        'parts': GeminiRestClient.buildUserParts(prompt, attachments),
      },
    ];
    final toolTraces = <VibeToolTrace>[];
    final parser = SpecStreamParser();
    var roundPrompt = prompt;
    var accumulated = '';
    AiUsageMetrics? finalUsage;
    final stopwatch = Stopwatch()..start();

    for (var round = 0; round <= SpecForgeController.maxToolRounds; round++) {
      final allowTools =
          round < SpecForgeController.maxToolRounds &&
          effectiveTools.isNotEmpty;
      final activeTools = allowTools
          ? effectiveTools
          : const <VibeToolDeclaration>[];

      _recordSentAiContext(
        scopeKey: 'user_story_slicing:${feature.id}',
        title: 'Assistant User Stories · ${feature.displayLabel}',
        systemInstruction: UserStorySlicingAiAgent.systemInstruction,
        staticGuide: UserStorySlicingAiAgent.staticGuide,
        prompt: prompt,
        tools: activeTools,
        attachments: attachments,
        conversationContents: conversationContents,
        enforceJsonResponse: !allowTools,
      );

      parser.reset();
      accumulated = '';
      var nativeCalls = const <VibeToolCall>[];
      var rawModelParts = const <Map<String, Object?>>[];

      final stream = _aiService.streamTurn(
        stage: SpecForgeStage.specifications,
        prompt: roundPrompt,
        attachments: attachments,
        speedMode: _speedMode,
        tools: activeTools,
        conversationContents: conversationContents,
        enforceJsonResponse: !allowTools,
        systemInstructionOverride: UserStorySlicingAiAgent.systemInstruction,
        staticGuideOverride: UserStorySlicingAiAgent.staticGuide,
      );

      await for (final event in stream) {
        if (event.deltaText.isNotEmpty) {
          accumulated += event.deltaText;
          onStreamCharCount?.call(accumulated.length);
          final snap = parser.addChunk(event.deltaText);
          if (onStreamMessage != null && snap.message != null) {
            onStreamMessage(snap.message!);
          }
        } else if (event.accumulatedText.isNotEmpty) {
          accumulated = event.accumulatedText;
          onStreamCharCount?.call(accumulated.length);
        }
        if (event.functionCalls.isNotEmpty) {
          nativeCalls = event.functionCalls;
        }
        if (event.rawModelParts.isNotEmpty) {
          rawModelParts = event.rawModelParts;
        }
        if (event.liveUsage case final live?) {
          onLiveUsage?.call(live);
        }
        if (event.usage case final usage?) {
          finalUsage = finalUsage == null ? usage : finalUsage.merge(usage);
        }
      }

      if (allowTools && nativeCalls.isNotEmpty) {
        final modelParts = rawModelParts.isNotEmpty
            ? rawModelParts
            : <Map<String, Object?>>[
                if (accumulated.trim().isNotEmpty)
                  <String, Object?>{'text': accumulated.trim()},
                for (final c in nativeCalls)
                  <String, Object?>{'functionCall': c.toGeminiFunctionCall()},
              ];
        conversationContents.add(<String, Object?>{
          'role': 'model',
          'parts': modelParts,
        });

        final responseParts = <Map<String, Object?>>[];
        for (final call in nativeCalls) {
          onStreamStatus?.call('Outil ${call.name}…');
          final res = await registry.execute(call);
          toolTraces.add(
            VibeToolTrace(
              name: call.name,
              summary: SpecForgeToolRegistry.summarizeResult(call, res),
              isError: res.isError,
            ),
          );
          onToolTraces?.call(List<VibeToolTrace>.unmodifiable(toolTraces));
          responseParts.add(<String, Object?>{
            'functionResponse': <String, Object?>{
              'name': res.name,
              'response': res.toGeminiFunctionResponsePayload(),
            },
          });
        }
        conversationContents.add(<String, Object?>{
          'role': 'user',
          'parts': responseParts,
        });
        roundPrompt = '';
        continue;
      }

      final raw = accumulated.trim();
      if (raw.isEmpty) {
        throw StateError('Réponse vide de l’assistant IA de découpage.');
      }
      final parsed = SpecAgentResponse.parse(raw);
      if (allowTools && parsed.toolCalls.isNotEmpty) {
        conversationContents.add(<String, Object?>{
          'role': 'model',
          'parts': <Map<String, Object?>>[
            <String, Object?>{'text': raw},
          ],
        });
        final resultsJson = <Map<String, Object?>>[];
        for (final call in parsed.toolCalls) {
          onStreamStatus?.call('Outil ${call.name}…');
          final res = await registry.execute(call);
          toolTraces.add(
            VibeToolTrace(
              name: call.name,
              summary: SpecForgeToolRegistry.summarizeResult(call, res),
              isError: res.isError,
            ),
          );
          onToolTraces?.call(List<VibeToolTrace>.unmodifiable(toolTraces));
          resultsJson.add(res.toJson());
        }
        roundPrompt =
            'RÉSULTATS DES OUTILS :\n${jsonEncode(resultsJson)}\n\n'
            'Produis maintenant la réponse JSON finale ("message", "askUser", "specPatch").';
        conversationContents.add(<String, Object?>{
          'role': 'user',
          'parts': <Map<String, Object?>>[
            <String, Object?>{'text': roundPrompt},
          ],
        });
        continue;
      }

      stopwatch.stop();
      final effectiveUsage =
          finalUsage ??
          AiUsageMetrics(
            model: _aiProvider.label,
            durationMs: stopwatch.elapsedMilliseconds,
          );
      return UserStorySlicingAiAgent.applyPatch(
        feature: feature,
        currentDrafts: currentDrafts,
        message: parsed.message,
        specPatch: parsed.specPatch,
        askUser: parsed.askUser,
        usage: effectiveUsage,
        toolTraces: List<VibeToolTrace>.unmodifiable(toolTraces),
      );
    }

    stopwatch.stop();
    throw StateError('Nombre maximal de tours d’outils atteint.');
  }

  /// Construit le jeu de callbacks exclusivement dédiés aux demandes du backlog
  /// [scope] pour les outils IA (`RunRequestsToolExecutor`).
  RunRequestsToolActions buildRunRequestsToolActions({
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) => RunRequestsToolActions(
    readRunCatalog: () => requestsCatalogFor(scope),
    readUiState: () => requestsUiStateFor(scope),
    onUpdateUiState: (next) =>
        updateRunRequestsUiState(next, fromAiTool: true, scope: scope),
    onUpsertRequest: (req, {String author = 'Assistant IA'}) async {
      final saved = await upsertRunRequest(req, author: author, scope: scope);
      _setLastAiAffectedRequestId(scope, saved.id);
      return saved;
    },
    onDeleteRequest: (id) => deleteRunRequest(id, scope: scope),
    onUpdateStatus:
        (id, status, {String? triageNotes, String author = 'Assistant IA'}) =>
            updateRunRequestStatus(
              id,
              status,
              triageNotes: triageNotes,
              author: author,
              scope: scope,
            ),
    onAddComment: (id, comment, {String author = 'Assistant IA'}) =>
        addRunRequestComment(id, comment, author: author, scope: scope),
    onAddSubtask: (id, title, {String owner = ''}) =>
        addRunRequestSubtask(id, title, owner: owner, scope: scope),
    onToggleSubtask: (id, subId) =>
        toggleRunRequestSubtask(id, subId, scope: scope),
    onDeleteSubtask: (id, subId) =>
        deleteRunRequestSubtask(id, subId, scope: scope),
    onAddRelation: (src, tgt, kind) =>
        addRunRequestRelation(src, tgt, kind, scope: scope),
    onRemoveRelation: (src, tgt, kind) =>
        removeRunRequestRelation(src, tgt, kind, scope: scope),
    onUpdateWipLimits: (limits) =>
        updateRunKanbanWipLimits(limits, scope: scope),
    onUpsertSavedView: (view) => upsertRunRequestSavedView(view, scope: scope),
    onDeleteSavedView: (viewId) =>
        deleteRunRequestSavedView(viewId, scope: scope),
    onSeedDefaults: () => seedDefaultRunRequests(scope: scope),
  );

  Future<void> _setRequestsChatMessagesFor(
    RequestsBacklogScope scope,
    List<SpecChatMessage> next,
  ) async {
    final frozen = List<SpecChatMessage>.unmodifiable(next);
    final active = activeBacklogFor(scope);
    _chatMapFor(scope)[active.id] = frozen;
    _syncActiveBacklogCache(scope);
    await _trackSave(
      '${scope.name}:chat:${active.id}',
      '${_SpecForgeControllerBase._backlogScopeLabel(scope)}, conversation « ${active.name} »',
      () => _storeFor(scope).saveRequestsChatMessagesForBacklog(
        active,
        _chatMapFor(scope)[active.id] ?? frozen,
      ),
    );
    notifyListeners();
  }

  /// Envoie un message à l'Assistant Demandes / Backlog pour [scope].
  Future<void> sendRunRequestsMessage(
    String text, {
    String? focusedRequestId,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour qualifier le type, l’impact, la complexité et le risque de la demande.'
              : 'Analyse les pièces jointes et crée ou mets à jour les demandes ${scope.shortLabel} correspondantes.');
    await _runRunRequestsTurn(
      scope: scope,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      focusedRequestId: focusedRequestId,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat Demandes pour [scope].
  Future<void> submitRunRequestsAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String? focusedRequestId,
    bool usedDefaults = false,
    bool askMore = false,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    if (_isSending) return;
    final target = requestsChatMessagesFor(scope)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runRunRequestsTurn(
      scope: scope,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      focusedRequestId: focusedRequestId,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat Demandes avec les valeurs par défaut.
  Future<void> skipRunRequestsAskUser(
    String messageId, {
    String? focusedRequestId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    if (_isSending) return;
    final target = requestsChatMessagesFor(scope)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runRunRequestsTurn(
      scope: scope,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      focusedRequestId: focusedRequestId,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat Demandes pour [scope].
  Future<void> retryLastRunRequestsTurn({
    String? focusedRequestId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    if (_isSending) return;
    final lastUser = requestsChatMessagesFor(scope).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text:
            'La tentative précédente a échoué. Corrige le format JSON et mets à jour les demandes ${scope.shortLabel}.',
      ),
    );
    await _runRunRequestsTurn(
      scope: scope,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      focusedRequestId: focusedRequestId,
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA Demandes pour [scope].
  Future<void> clearRunRequestsChat({
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(scope.contextKey);
    await _setRequestsChatMessagesFor(scope, const <SpecChatMessage>[]);
  }

  Future<void> _runRunRequestsTurn({
    required RequestsBacklogScope scope,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    String? focusedRequestId,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    String buildPrompt({required bool afterReply}) =>
        RunRequestsAiAgent.buildTurnPrompt(
          runCatalog: requestsCatalogFor(scope),
          domainCatalog: _domainCatalog,
          adrCatalog: _adrCatalog,
          history: requestsChatMessagesFor(scope),
          userInput: promptInput,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedRequestId:
              focusedRequestId ?? requestsUiStateFor(scope).selectedRequestId,
          uiState: requestsUiStateFor(scope),
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          recentProjects: _recentProjects,
          companyGlossary: _companyGlossary,
        );

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final userMessage = SpecChatMessage(
      id: 'runreqmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) => _setRequestsChatMessagesFor(
      scope,
      [...requestsChatMessagesFor(scope), message],
    );

    final activeProject = _project;
    final allowedTools = activeProject != null
        ? RunRequestsAiAgent.toolNames
        : RunRequestsAiAgent.workspaceToolNames;
    final registry =
        _customToolRegistry ??
        SpecForgeToolRegistry.build(
          readProject: () => _project,
          readCompanyGlossary: () => _companyGlossary,
          readGlossaryGovernance: () => _glossaryGovernance,
          readDomainCatalog: () => _domainCatalog,
          readModelPreferences: () => _modelPreferences,
          readAdrCatalog: () => _adrCatalog,
          readRunCatalog: () => requestsCatalogFor(scope),
          readBuildCatalog: () => requestsCatalogFor(RequestsBacklogScope.build),
          readWorkshopCollabIndex: () => _workshopCollabIndex,
          readWorkshopCollabCache: () => _workshopCollabSessionsCache,
          runRequestsActions: buildRunRequestsToolActions(scope: scope),
          onHybridSearchWorkspace: hybridSearchWorkspace,
          onFindSimilarWorkspaceItems: findSimilarWorkspaceItems,
          onUpdateProject: (_) async {},
          onNavigateStage: (_) async {},
          toolNames: allowedTools,
        );

    _isSending = true;
    switch (scope) {
      case RequestsBacklogScope.run:
        _sendingRunRequests = true;
      case RequestsBacklogScope.build:
        _sendingBuildBacklog = true;
    }
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Qualification et triage de la demande ${scope.shortLabel}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _setRequestsChatMessagesFor(scope, [
        for (final message in requestsChatMessagesFor(scope))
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
            patchStatus: 'Mise à jour du backlog ${scope.shortLabel}…',
            systemInstructionOverride: RunRequestsAiAgent.systemInstruction,
            staticGuideOverride: RunRequestsAiAgent.staticGuide,
            allowedToolNames: allowedTools,
            contextScopeKey: scope.contextKey,
            contextTitle: scope.contextTitle,
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'runreqmsg_${shortid.generate()}',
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
            final applied = RunRequestsAiAgent.applyPatch(
              requestsCatalogFor(scope),
              domainCatalog: _domainCatalog,
              adrCatalog: _adrCatalog,
              patch: patch,
            );
            if (applied.lastAffectedRequestId != null) {
              _setLastAiAffectedRequestId(scope, applied.lastAffectedRequestId);
            }
            await _updateRequestsCatalogFor(scope, applied.catalog);
            patchSummary = applied.summary;
          }
          await append(
            SpecChatMessage(
              id: 'runreqmsg_${shortid.generate()}',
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
            '[SpecForge ${scope.shortLabel} Requests IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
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
                  idea: '${scope.shortLabel} Requests',
                  name: scope.shortLabel,
                  id: '${scope.id}_requests_retry',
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
              id: 'runreqmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à ${scope.assistantTitle} '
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
      switch (scope) {
        case RequestsBacklogScope.run:
          _sendingRunRequests = false;
        case RequestsBacklogScope.build:
          _sendingBuildBacklog = false;
      }
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat Demandes / Backlog pour [scope].
  SpecAiContextInspection inspectRunRequestsAiContext({
    String? focusedRequestId,
    RequestsBacklogScope scope = RequestsBacklogScope.run,
  }) {
    final allowedTools = _project != null
        ? RunRequestsAiAgent.toolNames
        : RunRequestsAiAgent.workspaceToolNames;
    final uiState = requestsUiStateFor(scope);
    final prompt = RunRequestsAiAgent.buildTurnPrompt(
      runCatalog: requestsCatalogFor(scope),
      domainCatalog: _domainCatalog,
      adrCatalog: _adrCatalog,
      history: requestsChatMessagesFor(scope),
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      focusedRequestId: focusedRequestId ?? uiState.selectedRequestId,
      uiState: uiState,
      forceFollowUpQuestions: false,
      activeProject: _project,
      recentProjects: _recentProjects,
      companyGlossary: _companyGlossary,
    );
    final tools = _previewToolDeclarations(
      toolNames: allowedTools,
      allowedToolNames: allowedTools,
    );
    return _buildInspection(
      scopeKey: scope.contextKey,
      title: scope.contextTitle,
      systemInstruction: RunRequestsAiAgent.systemInstruction,
      staticGuide: RunRequestsAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }
}
