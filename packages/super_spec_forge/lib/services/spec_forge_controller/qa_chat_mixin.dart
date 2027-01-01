part of '../spec_forge_controller.dart';

/// Navigation et chat IA des étapes QA.
mixin _SpecForgeQaChatMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin {
  /// Navigue vers l'étape QA [targetStage], valide optionnellement l'étape QA courante
  /// et amorce l'agent spécialisé de [targetStage] si [autoKickoffIfEmpty] vaut `true`
  /// et que sa conversation est vide.
  Future<void> goToQaStage(
    QaForgeStage targetStage, {
    bool validateCurrent = false,
    bool autoKickoffIfEmpty = false,
  }) async {
    final current = _project;
    if (current == null) return;
    final movedQa = current.qaSpec.moveToStage(
      targetStage,
      validateCurrentStage: validateCurrent,
    );
    var effectiveProject = current;
    if (movedQa != current.qaSpec) {
      effectiveProject = current.copyWith(qaSpec: movedQa);
      await updateProject(effectiveProject, recordUndo: false);
    }
    if (autoKickoffIfEmpty &&
        !_isSending &&
        effectiveProject.qaSpec.stageStateFor(targetStage).messages.isEmpty) {
      await kickoffQaStageIfEmpty(targetStage);
    }
  }

  /// Clôture ou rouvre l'étape QA [stage] sans changer d'étape active.
  Future<void> setQaStageStatus(
    QaForgeStage stage,
    SpecStageStatus status,
  ) async {
    final current = _project;
    if (current == null) return;
    final state = current.qaSpec.stageStateFor(stage);
    if (state.status == status) return;
    await updateProject(
      current.copyWith(
        qaSpec: current.qaSpec.withStageState(state.copyWith(status: status)),
      ),
      recordUndo: false,
    );
  }

  /// Déclenche le message initial de l'agent QA spécialisé si l'étape [stage] n'a aucun échange.
  Future<void> kickoffQaStageIfEmpty(QaForgeStage stage) async {
    final current = _project;
    if (current == null || _isSending) return;
    if (current.qaSpec.stageStateFor(stage).messages.isNotEmpty) return;
    final kickoffPrompt = QaPromptBuilder.buildStageKickoffPrompt(
      current,
      stage,
      modelPreferencesOverride: _modelPreferences,
    );
    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: switch (stage) {
        QaForgeStage.testFixtures => 'Concevoir les jeux d’essais déterministes et cas aux bornes à partir du modèle métier.',
        QaForgeStage.gherkinFeatures => 'Structurer les fonctionnalités et scénarios Gherkin BDD exécutables (.feature).',
        QaForgeStage.tddSuites => 'Formaliser les suites unitaires TDD Arrange / Act / Assert en progression Red → Green → Refactor.',
        QaForgeStage.qaReviewExport => 'Lancer l’audit de couverture 360° Métier+UX↔QA et préparer l’export BDD/TDD.',
      },
      promptInput: kickoffPrompt,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Envoie un message utilisateur libre (avec pièces jointes éventuelles) à l'agent de l'étape QA courante.
  Future<void> sendQaUserMessage(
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
    final stage = current.qaSpec.currentStage;
    final effectiveDisplay = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour approfondir cette étape QA.'
              : 'Analyse les pièces jointes et mets à jour les spécifications BDD / TDD correspondantes.');
    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: effectiveDisplay,
      promptInput: applyFocus?.call(effectiveDisplay) ?? effectiveDisplay,
      attachments: effectiveAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` à l'agent de l'étape QA courante.
  Future<void> submitQaAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
    String Function(String)? applyFocus,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.qaSpec.currentStage;
    final stageState = current.qaSpec.stageStateFor(stage);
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
    _project = current.copyWith(
      qaSpec: current.qaSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formattedSummary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final displaySummary = askMore
        ? '$formattedSummary\n(+ questions complémentaires demandées)'
        : formattedSummary;
    final prompt = _buildAskUserPromptInput(formattedSummary, answers);

    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: displaySummary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
    );
  }

  /// Ignore un questionnaire QA en appliquant ses valeurs par défaut pour passer à la génération.
  Future<void> skipQaAskUser(
    String messageId, {
    String Function(String)? applyFocus,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.qaSpec.currentStage;
    final stageState = current.qaSpec.stageStateFor(stage);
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
    _project = current.copyWith(
      qaSpec: current.qaSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formatted =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(formatted) ?? formatted,
      afterAskUserReply: true,
      forceFollowUpQuestions: false,
    );
  }

  /// Relance manuellement le dernier tour en erreur sur l'étape QA active avec contexte de correction.
  Future<void> retryLastFailedQaTurn() async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.qaSpec.currentStage;
    final messages = current.qaSpec.stageStateFor(stage).messages;
    String retryInput =
        'La tentative précédente a échoué. Corrige le format JSON et applique la mise à jour QA demandée.';
    List<VibeChatAttachment> lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryInput = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runQaAgentTurn(
      stage: stage,
      userDisplayText: 'Reprise de la génération QA suite à erreur…',
      promptInput:
          '$retryInput\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Efface l'historique conversationnel de l'étape QA active (ou de [stage]) du wizard QA.
  Future<void> clearQaStageChat([QaForgeStage? stage]) async {
    final current = _project;
    if (current == null || _isSending) return;
    final targetStage = stage ?? current.qaSpec.currentStage;
    final stageState = current.qaSpec.stageStateFor(targetStage);
    if (stageState.messages.isEmpty && !stageState.readyToAdvance) return;
    final cleared = current.copyWith(
      qaSpec: current.qaSpec.withStageState(
        stageState.copyWith(
          messages: const <SpecChatMessage>[],
          readyToAdvance: false,
        ),
      ),
    );
    _lastSentAiContexts.remove(_qaStageContextKey(targetStage));
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  Future<void> _runQaAgentTurn({
    required QaForgeStage stage,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;
    if (_refuseIfActiveFeatureLocked()) return;

    final userMessage = SpecChatMessage(
      id: 'qamsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );

    final initialStageState = initialProject.qaSpec.stageStateFor(stage);
    final withUserMsg = initialProject.copyWith(
      qaSpec: initialProject.qaSpec.withStageState(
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
    _sendingQaStage = stage;
    _sendingUxStage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse par ${stage.agentTitle}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final qaAgent = QaStageAgent.forStage(stage);
    final staticGuide =
        '${qaAgent.patchSchemaGuide}\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: SpecForgeToolRegistry.qaStageToolNames)}';

    var workingProject = withUserMsg;
    final baseSnapshotBeforeTurn = initialProject;
    var currentPrompt = QaPromptBuilder.buildTurnPrompt(
      project: initialProject,
      stage: stage,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      focusedFixtureId: _focusedFixtureId,
      focusedFeatureId: _focusedFeatureId,
      focusedScenarioId: _focusedScenarioId,
      focusedTddSuiteId: _focusedTddSuiteId,
      toolNames: SpecForgeToolRegistry.qaStageToolNames,
    );

    final priorCauses = <String>[];
    final checkpointSummaries = <String>[];
    final turnToolTraces = <VibeToolTrace>[];
    var recovered = false;

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () => workingProject,
      writeWorkingProject: (next) => workingProject = next,
      toolNames: SpecForgeToolRegistry.qaStageToolNames,
    );

    try {
      for (
        var attempt = 0;
        attempt < SpecForgeController.maxRecoveryAttempts;
        attempt++
      ) {
        if (_stopRequested) break;
        debugPrint(
          '[SpecForge QA IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
          '(${stage.agentTitle}) — prompt ${currentPrompt.length} car., '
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
            patchStatus: 'Mise à jour des tests BDD / TDD…',
            writingStatus: 'Rédaction de la réponse…',
            systemInstructionOverride: qaAgent.systemInstruction,
            staticGuideOverride: staticGuide,
            allowedToolNames: SpecForgeToolRegistry.qaStageToolNames,
            contextScopeKey: _qaStageContextKey(stage),
            contextTitle: '${stage.agentTitle} · Étape QA',
          );
          if (response == null) {
            final partialText = parser.snapshot().message?.trim() ?? '';
            if (checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            final stoppedMessage = SpecChatMessage(
              id: 'qamsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partialText.isNotEmpty
                  ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              appliedPatchSummary: checkpointSummaries.join(', '),
            );
            final currentStageState = workingProject.qaSpec.stageStateFor(
              stage,
            );
            _project = workingProject.copyWith(
              qaSpec: workingProject.qaSpec.withStageState(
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
          final hasQaPatch =
              response.qaPatch != null && response.qaPatch!.isNotEmpty;
          final hasSpecPatch =
              response.specPatch != null && response.specPatch!.isNotEmpty;

          if (hasQaPatch || hasSpecPatch) {
            final applied = QaPatchApplier.apply(
              workingProject,
              qaPatch: response.qaPatch,
              specPatch: response.specPatch,
            );
            final didMutate = applied.project != workingProject;
            if (didMutate || checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            var trackedProject = ProjectWizardModerationTracker.recordQaChanges(
              before: workingProject,
              after: applied.project,
              origin: ReverseSpecModerationOrigin.ai,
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
            id: 'qamsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            stageReadyToAdvance: response.stageReadyToAdvance,
          );

          final currentStageState = updatedProject.qaSpec.stageStateFor(stage);
          updatedProject = updatedProject.copyWith(
            qaSpec: updatedProject.qaSpec.withStageState(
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
            '[SpecForge QA IA] Échec tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
            '(${stage.agentTitle}) : $cause',
          );
          saveError(
            '[SpecForge QA IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
            '(${stage.name}) : $cause',
            stack,
          );

          final salvage = QaPatchApplier.salvageFailedAttempt(
            workingProject: workingProject,
            rawResponse: parser.rawText,
            decodedQaPatch: parsedResponse?.qaPatch,
            decodedSpecPatch: parsedResponse?.specPatch,
          );
          if (salvage.hasCheckpoint) {
            workingProject = ProjectWizardModerationTracker.recordQaChanges(
              before: workingProject,
              after: salvage.checkpointProject,
              origin: ReverseSpecModerationOrigin.ai,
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
            debugPrint(
              salvage.hasCheckpoint
                  ? '[SpecForge QA IA] Checkpoint partiel conservé (${salvage.appliedSummary}), relance delta…'
                  : '[SpecForge QA IA] Aucun checkpoint partiel, relance corrective…',
            );

            final refreshedTurnPrompt = QaPromptBuilder.buildTurnPrompt(
              project: workingProject,
              stage: stage,
              userInput: promptInput,
              questioningLevel: _questioningLevel,
              afterAskUserReply: afterAskUserReply || salvage.hasCheckpoint,
              forceFollowUpQuestions: forceFollowUpQuestions,
              companyGlossary: _companyGlossary,
              modelPreferencesOverride: _modelPreferences,
              focusedFixtureId: _focusedFixtureId,
              focusedFeatureId: _focusedFeatureId,
              focusedScenarioId: _focusedScenarioId,
              focusedTddSuiteId: _focusedTddSuiteId,
              toolNames: SpecForgeToolRegistry.qaStageToolNames,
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
            id: 'qamsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text:
                'Erreur lors de l’appel à ${stage.agentTitle} '
                '(${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} tentative(s)) :\n$failedDetail',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            appliedPatchSummary: checkpointSummaries.join(', '),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          final currentStageState = workingProject.qaSpec.stageStateFor(stage);
          _project = workingProject.copyWith(
            qaSpec: workingProject.qaSpec.withStageState(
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
          '[SpecForge QA IA] Fin du tour en erreur (${stage.agentTitle}) : $_lastError',
        );
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingQaStage = null;
      _sendingCostStage = null;
      _sendingUxStage = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }
}
