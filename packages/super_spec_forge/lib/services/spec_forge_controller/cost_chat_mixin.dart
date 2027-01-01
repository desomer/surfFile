part of '../spec_forge_controller.dart';

/// Navigation et chat IA des étapes Coûts & FinOps.
mixin _SpecForgeCostChatMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin {
  CostWorkspaceScopeMode _effectiveCostModeFor(SpecForgeProject project) =>
      CostProjectAggregator.effectiveScopeMode(project, _costScopeMode);

  CostForgeSpec _readScopedCostSpec(
    SpecForgeProject project,
    CostWorkspaceScopeMode mode,
  ) => mode == CostWorkspaceScopeMode.wholeProject
      ? project.projectCostSpec
      : project.costSpec;

  SpecForgeProject _writeScopedCostSpec(
    SpecForgeProject project,
    CostWorkspaceScopeMode mode,
    CostForgeSpec updatedCost,
  ) => mode == CostWorkspaceScopeMode.wholeProject
      ? project.copyWith(projectCostSpec: updatedCost)
      : project.copyWith(costSpec: updatedCost);

  /// Navigue vers l'étape Coûts [targetStage], valide optionnellement l'étape courante
  /// et amorce l'agent spécialisé de [targetStage] si [autoKickoffIfEmpty] vaut `true`.
  /// [navigationOnly] change uniquement l'étape affichée.
  Future<void> goToCostStage(
    CostForgeStage targetStage, {
    bool validateCurrent = false,
    bool autoKickoffIfEmpty = false,
    bool navigationOnly = false,
  }) async {
    final current = _project;
    if (current == null) return;
    final mode = _effectiveCostModeFor(current);
    final currentCost = _readScopedCostSpec(current, mode);
    if (navigationOnly || _isPageReadOnly) {
      if (currentCost.currentStage == targetStage) return;
      final next = _writeScopedCostSpec(
        current,
        mode,
        currentCost.copyWith(currentStage: targetStage),
      );
      _project = next;
      notifyListeners();
      await _persistProject(next);
      return;
    }
    final movedCost = currentCost.moveToStage(
      targetStage,
      validateCurrentStage: validateCurrent,
    );
    var effectiveProject = current;
    if (movedCost != currentCost) {
      effectiveProject = _writeScopedCostSpec(current, mode, movedCost);
      await updateProject(effectiveProject, recordUndo: false);
    }
    if (autoKickoffIfEmpty &&
        !_isSending &&
        _readScopedCostSpec(
          effectiveProject,
          mode,
        ).stageStateFor(targetStage).messages.isEmpty) {
      await kickoffCostStageIfEmpty(targetStage);
    }
  }

  /// Déclenche le message initial de l'agent FinOps spécialisé si l'étape [stage] n'a aucun échange.
  Future<void> kickoffCostStageIfEmpty(CostForgeStage stage) async {
    final current = _project;
    if (current == null || _isSending) return;
    final mode = _effectiveCostModeFor(current);
    if (_readScopedCostSpec(current, mode).stageStateFor(stage).messages.isNotEmpty) {
      return;
    }
    final kickoffPrompt = CostPromptBuilder.buildStageKickoffPrompt(
      current,
      stage,
      enterpriseRateCard: _enterpriseRateCard,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: mode,
    );
    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: switch (stage) {
        CostForgeStage.rateCardAssumptions => 'Calibrer les hypothèses, la grille TJM, le mode de réalisation et les gains IA du projet.',
        CostForgeStage.buildWbs => 'Chiffrer la structure de découpage Build (WBS) en jours/homme PERT et par lot MoSCoW.',
        CostForgeStage.runOpex => 'Dimensionner les coûts récurrents Run, Cloud, APIs/LLM, licences et TMA/MCO.',
        CostForgeStage.tcoReviewExport => 'Auditer les risques financiers (EMV), la cohérence du chiffrage et la synthèse TCO à 1, 3 et 5 ans.',
      },
      promptInput: kickoffPrompt,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Envoie un message utilisateur libre (avec pièces jointes éventuelles) à l'agent de l'étape Coûts courante.
  Future<void> sendCostUserMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool includeBriefDocuments = false,
    String Function(String)? applyFocus,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final trimmed = text.trim();
    final effectiveAttachments = _mergeBriefDocumentsIfRequested(
      current,
      attachments,
      includeBriefDocuments,
    );
    if (trimmed.isEmpty &&
        !requestsMoreQuestions &&
        effectiveAttachments.isEmpty) {
      return;
    }
    final mode = _effectiveCostModeFor(current);
    final stage = _readScopedCostSpec(current, mode).currentStage;
    final effectiveDisplay = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner cette étape de chiffrage IT.'
              : 'Analyse les pièces jointes et mets à jour le chiffrage IT correspondant.');
    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: effectiveDisplay,
      promptInput: applyFocus?.call(effectiveDisplay) ?? effectiveDisplay,
      attachments: effectiveAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` à l'agent de l'étape Coûts courante.
  Future<void> submitCostAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
    String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null || _isSending) return;
    final mode = _effectiveCostModeFor(current);
    final currentCost = _readScopedCostSpec(current, mode);
    final stage = currentCost.currentStage;
    final stageState = currentCost.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final updatedMsg = targetMsg.copyWith(
      askUserAnswers: answers,
      askUserUsedDefaults: usedDefaults,
      askUserRequestedMore: askMore,
    );
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = updatedMsg;
    _project = _writeScopedCostSpec(
      current,
      mode,
      currentCost.withStageState(stageState.copyWith(messages: updatedMessages)),
    );
    notifyListeners();

    final formattedSummary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final displaySummary = askMore
        ? '$formattedSummary\n(+ questions complémentaires demandées)'
        : formattedSummary;
    final prompt = _buildAskUserPromptInput(formattedSummary, answers);

    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: displaySummary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
    );
  }

  /// Ignore un questionnaire Coûts en appliquant ses valeurs par défaut pour passer à la génération.
  Future<void> skipCostAskUser(
    String messageId, {
    String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null || _isSending) return;
    final mode = _effectiveCostModeFor(current);
    final currentCost = _readScopedCostSpec(current, mode);
    final stage = currentCost.currentStage;
    final stageState = currentCost.stageStateFor(stage);
    final idx = stageState.messages.indexWhere((m) => m.id == messageId);
    if (idx < 0) return;
    final targetMsg = stageState.messages[idx];
    final askUser = targetMsg.askUser;
    if (askUser == null) return;

    final defaults = askUser.defaultAnswers();
    final updatedMessages = List<SpecChatMessage>.from(stageState.messages)
      ..[idx] = targetMsg.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      );
    _project = _writeScopedCostSpec(
      current,
      mode,
      currentCost.withStageState(stageState.copyWith(messages: updatedMessages)),
    );
    notifyListeners();

    final formatted =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(formatted) ?? formatted,
      afterAskUserReply: true,
      forceFollowUpQuestions: false,
    );
  }

  /// Relance manuellement le dernier tour en erreur sur l'étape Coûts active avec contexte de correction.
  Future<void> retryLastFailedCostTurn() async {
    final current = _project;
    if (current == null || _isSending) return;
    final mode = _effectiveCostModeFor(current);
    final currentCost = _readScopedCostSpec(current, mode);
    final stage = currentCost.currentStage;
    final messages = currentCost.stageStateFor(stage).messages;
    String retryInput =
        'La tentative précédente a échoué. Corrige le format JSON et applique la mise à jour du chiffrage IT demandée.';
    List<VibeChatAttachment> lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryInput = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runCostAgentTurn(
      stage: stage,
      userDisplayText: 'Reprise de la génération FinOps suite à erreur…',
      promptInput:
          '$retryInput\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Efface l'historique conversationnel de l'étape Coûts active (ou de [stage]) du wizard Coûts.
  Future<void> clearCostStageChat([CostForgeStage? stage]) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null || _isSending) return;
    final mode = _effectiveCostModeFor(current);
    final currentCost = _readScopedCostSpec(current, mode);
    final targetStage = stage ?? currentCost.currentStage;
    final stageState = currentCost.stageStateFor(targetStage);
    if (stageState.messages.isEmpty && !stageState.readyToAdvance) return;
    final cleared = _writeScopedCostSpec(
      current,
      mode,
      currentCost.withStageState(
        stageState.copyWith(
          messages: const <SpecChatMessage>[],
          readyToAdvance: false,
        ),
      ),
    );
    _lastSentAiContexts.remove(_costStageContextKey(targetStage));
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  Future<void> _runCostAgentTurn({
    required CostForgeStage stage,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_refusePageEdit()) return;
    final initialProject = _project;
    if (initialProject == null) return;
    final turnScopeMode = _effectiveCostModeFor(initialProject);
    if (turnScopeMode == CostWorkspaceScopeMode.activeFeature &&
        _refuseIfActiveFeatureLocked()) {
      return;
    }
    final initialCost = _readScopedCostSpec(initialProject, turnScopeMode);

    final userMessage = SpecChatMessage(
      id: 'costmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );

    final initialStageState = initialCost.stageStateFor(stage);
    final withUserMsg = _writeScopedCostSpec(
      initialProject,
      turnScopeMode,
      initialCost.withStageState(
        initialStageState.copyWith(
          status: initialStageState.status == SpecStageStatus.notStarted
              ? SpecStageStatus.inProgress
              : initialStageState.status,
          messages: [...initialStageState.messages, userMessage],
        ),
      ),
    );
    _project = withUserMsg;
    _isSending = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingCostStage = stage;
    _sendingQaStage = null;
    _sendingUxStage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse par ${stage.agentTitle}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final costAgent = CostStageAgent.forStage(stage);
    final staticGuide = CostPromptBuilder.buildStaticGuide(stage);

    var workingProject = withUserMsg;
    final baseSnapshotBeforeTurn = initialProject;
    var currentPrompt = CostPromptBuilder.buildTurnPrompt(
      project: initialProject,
      stage: stage,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      enterpriseRateCard: _enterpriseRateCard,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: turnScopeMode,
      focusedProfileId: _focusedCostProfileId,
      focusedWbsItemId: _focusedWbsItemId,
      focusedRunItemId: _focusedRunItemId,
      focusedRiskItemId: _focusedRiskItemId,
      toolNames: SpecForgeToolRegistry.costStageToolNames,
    );

    final priorCauses = <String>[];
    final checkpointSummaries = <String>[];
    final turnToolTraces = <VibeToolTrace>[];
    var recovered = false;

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () =>
          turnScopeMode == CostWorkspaceScopeMode.wholeProject
          ? CostProjectAggregator.resolveEffectiveProject(
              workingProject,
              turnScopeMode,
            )
          : workingProject,
      writeWorkingProject: (next) {
        if (turnScopeMode == CostWorkspaceScopeMode.wholeProject) {
          workingProject = workingProject.copyWith(
            projectCostSpec: next.costSpec,
          );
          _project = workingProject;
        } else {
          workingProject = next;
          _project = next;
        }
      },
      toolNames: SpecForgeToolRegistry.costStageToolNames,
    );

    try {
      for (
        var attempt = 0;
        attempt < SpecForgeController.maxRecoveryAttempts;
        attempt++
      ) {
        if (_stopRequested) break;
        debugPrint(
          '[SpecForge Cost IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
          '(${stage.agentTitle}, portée: ${turnScopeMode.name}) — prompt ${currentPrompt.length} car., '
          'pièces jointes: ${attachments.length}…',
        );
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
            stage: SpecForgeStage.reviewExport,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour du chiffrage FinOps…',
            writingStatus: 'Rédaction de la réponse…',
            systemInstructionOverride: costAgent.systemInstruction,
            staticGuideOverride: staticGuide,
            allowedToolNames: SpecForgeToolRegistry.costStageToolNames,
            contextScopeKey: _costStageContextKey(stage),
            contextTitle: turnScopeMode == CostWorkspaceScopeMode.wholeProject
                ? '${stage.agentTitle} · Chiffrage Projet'
                : '${stage.agentTitle} · Étape Chiffrage',
          );
          if (response == null) {
            final partialText = parser.snapshot().message?.trim() ?? '';
            if (checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            final stoppedMessage = SpecChatMessage(
              id: 'costmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partialText.isNotEmpty
                  ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              appliedPatchSummary: checkpointSummaries.join(', '),
            );
            final workingCost = _readScopedCostSpec(
              workingProject,
              turnScopeMode,
            );
            final currentStageState = workingCost.stageStateFor(stage);
            _project = _writeScopedCostSpec(
              workingProject,
              turnScopeMode,
              workingCost.withStageState(
                currentStageState.copyWith(
                  messages: [...currentStageState.messages, stoppedMessage],
                ),
              ),
            );
            await _persistProject(_project!);
            recovered = true;
            break;
          }
          parsedResponse = response;

          var updatedProject = workingProject;
          var patchSummary = '';
          final hasCostPatch =
              response.costPatch != null && response.costPatch!.isNotEmpty;
          final hasSpecPatch =
              response.specPatch != null && response.specPatch!.isNotEmpty;

          if (hasCostPatch || hasSpecPatch) {
            final applied = CostPatchApplier.apply(
              workingProject,
              costPatch: response.costPatch,
              specPatch: response.specPatch,
              scopeMode: turnScopeMode,
            );
            final didMutate = applied.project != workingProject;
            if (didMutate || checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            var trackedProject =
                ProjectWizardModerationTracker.recordCostChanges(
                  before: workingProject,
                  after: applied.project,
                  origin: ReverseSpecModerationOrigin.ai,
                  projectWide:
                      turnScopeMode == CostWorkspaceScopeMode.wholeProject,
                  sourceContext: stage.agentTitle,
                );
            if (hasSpecPatch) {
              trackedProject = ProjectWizardModerationTracker.recordSpecChanges(
                before: workingProject,
                after: trackedProject,
                origin: ReverseSpecModerationOrigin.ai,
                sourceContext: stage.agentTitle,
              );
            }
            updatedProject = trackedProject;
            patchSummary = [
              ...checkpointSummaries,
              if (didMutate && applied.summary.isNotEmpty) applied.summary,
            ].join(', ');
          } else if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
            patchSummary = checkpointSummaries.join(', ');
          }

          final assistantMessage = SpecChatMessage(
            id: 'costmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            stageReadyToAdvance: response.stageReadyToAdvance,
          );

          final updatedCost = _readScopedCostSpec(
            updatedProject,
            turnScopeMode,
          );
          final currentStageState = updatedCost.stageStateFor(stage);
          updatedProject = _writeScopedCostSpec(
            updatedProject,
            turnScopeMode,
            updatedCost.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, assistantMessage],
                stageSummary: response.stageSummary.isNotEmpty
                    ? response.stageSummary
                    : currentStageState.stageSummary,
                readyToAdvance:
                    response.stageReadyToAdvance ||
                    currentStageState.readyToAdvance,
              ),
            ),
          );

          _project = updatedProject;
          await _persistProject(updatedProject);
          recovered = true;
          break;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );

          debugPrint(
            '[SpecForge Cost IA] Échec tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
            '(${stage.agentTitle}) : $cause',
          );
          saveError(
            '[SpecForge Cost IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
            '(${stage.name}) : $cause',
            stack,
          );

          final salvage = CostPatchApplier.salvageFailedAttempt(
            workingProject: workingProject,
            rawResponse: parser.rawText,
            decodedCostPatch: parsedResponse?.costPatch,
            decodedSpecPatch: parsedResponse?.specPatch,
            scopeMode: turnScopeMode,
          );
          if (salvage.hasCheckpoint) {
            workingProject = ProjectWizardModerationTracker.recordCostChanges(
              before: workingProject,
              after: salvage.checkpointProject,
              origin: ReverseSpecModerationOrigin.ai,
              projectWide: turnScopeMode == CostWorkspaceScopeMode.wholeProject,
              sourceContext: stage.agentTitle,
            );
            if (salvage.appliedSummary.isNotEmpty) {
              checkpointSummaries.add(salvage.appliedSummary);
            }
            _project = workingProject;
            notifyListeners();
          }

          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError) {
            final refreshedTurnPrompt = CostPromptBuilder.buildTurnPrompt(
              project: workingProject,
              stage: stage,
              userInput: promptInput,
              questioningLevel: _questioningLevel,
              afterAskUserReply: afterAskUserReply || salvage.hasCheckpoint,
              forceFollowUpQuestions: forceFollowUpQuestions,
              enterpriseRateCard: _enterpriseRateCard,
              companyGlossary: _companyGlossary,
              modelPreferencesOverride: _modelPreferences,
              scopeMode: turnScopeMode,
              focusedProfileId: _focusedCostProfileId,
              focusedWbsItemId: _focusedWbsItemId,
              focusedRunItemId: _focusedRunItemId,
              focusedRiskItemId: _focusedRiskItemId,
              toolNames: SpecForgeToolRegistry.costStageToolNames,
            );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: refreshedTurnPrompt,
              priorCauses: priorCauses,
              salvage: salvage,
              rawFailedResponse: parser.rawText,
            );
            continue;
          }

          if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
          }

          final failedDetail = priorCauses.length > 1
              ? priorCauses.join('\n')
              : cause;
          final errMessage = SpecChatMessage(
            id: 'costmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text:
                'Erreur lors de l’appel à ${stage.agentTitle} '
                '(${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} tentative(s)) :\n$failedDetail',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            appliedPatchSummary: checkpointSummaries.join(', '),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          final workingCost = _readScopedCostSpec(
            workingProject,
            turnScopeMode,
          );
          final currentStageState = workingCost.stageStateFor(stage);
          _project = _writeScopedCostSpec(
            workingProject,
            turnScopeMode,
            workingCost.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, errMessage],
              ),
            ),
          );
          _lastError = cause;
          await _persistProject(_project!);
          break;
        } finally {
          _activeStreamSubscription = null;
          _activeStreamCompleter = null;
        }
      }

      if (!recovered && _lastError != null) {
        debugPrint(
          '[SpecForge Cost IA] Fin du tour en erreur (${stage.agentTitle}) : $_lastError',
        );
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingCostStage = null;
      _sendingQaStage = null;
      _sendingUxStage = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }
}
