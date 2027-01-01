part of '../spec_forge_controller.dart';

/// Navigation et chat IA des étapes UX.
mixin _SpecForgeUxChatMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin {
  /// Navigue vers l'étape UX [targetStage], valide optionnellement l'étape UX courante
  /// et amorce l'agent spécialisé de [targetStage] si [autoKickoffIfEmpty] vaut `true`
  /// et que sa conversation est vide.
  /// [navigationOnly] change uniquement l'étape affichée.
  Future<void> goToUxStage(
    UxForgeStage targetStage, {
    bool validateCurrent = false,
    bool autoKickoffIfEmpty = false,
    bool navigationOnly = false,
  }) async {
    final current = _project;
    if (current == null) return;
    if (navigationOnly || _isPageReadOnly) {
      if (current.uxSpec.currentStage == targetStage) return;
      final next = current.copyWith(
        uxSpec: current.uxSpec.copyWith(currentStage: targetStage),
      );
      _project = next;
      notifyListeners();
      await _persistProject(next);
      return;
    }
    final movedUx = current.uxSpec.moveToStage(
      targetStage,
      validateCurrentStage: validateCurrent,
    );
    var effectiveProject = current;
    if (movedUx != current.uxSpec) {
      effectiveProject = current.copyWith(uxSpec: movedUx);
      _project = effectiveProject;
      notifyListeners();
      await _persistProject(effectiveProject);
    }
    if (autoKickoffIfEmpty &&
        !_isSending &&
        effectiveProject.uxSpec.stageStateFor(targetStage).messages.isEmpty) {
      await kickoffUxStageIfEmpty(targetStage);
    }
  }

  /// Clôture ou rouvre l'étape UX [stage] de la feature active, sans navigation.
  Future<void> setUxStageStatus(UxForgeStage stage, SpecStageStatus status) async {
    final current = _project;
    if (current == null) return;
    final state = current.uxSpec.stageStateFor(stage);
    if (state.status == status) return;
    await updateProject(
      current.copyWith(
        uxSpec: current.uxSpec.withStageState(state.copyWith(status: status)),
      ),
      recordUndo: false,
    );
  }

  /// Déclenche le message initial de l'agent UX spécialisé si l'étape [stage] n'a aucun échange.
  Future<void> kickoffUxStageIfEmpty(UxForgeStage stage) async {
    final current = _project;
    if (current == null || _isSending) return;
    if (current.uxSpec.stageStateFor(stage).messages.isNotEmpty) return;
    final kickoffPrompt = UxPromptBuilder.buildStageKickoffPrompt(
      current,
      stage,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: _uxScopeMode,
    );
    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: switch (stage) {
        UxForgeStage.userJourneys => 'Modéliser les parcours utilisateurs à partir des personas et du cahier d’exigence.',
        UxForgeStage.iaNavigation => 'Structurer l’architecture de navigation, les routes et la matrice d’accès.',
        UxForgeStage.appShell => 'Concevoir les cadres applicatifs partagés (Shells compatibles SuperDesigner).',
        UxForgeStage.screenBlueprints =>
          'Concevoir les schémas directeurs d’écrans, zones et interactions.',
        UxForgeStage.documentBlueprints => 'Concevoir les modèles de documents éditables A4 / PDF, sections et mentions RG.',
        UxForgeStage.uxReviewExport => 'Lancer l’audit de cohérence Métier↔UX et préparer l’export SuperDesigner.',
      },
      promptInput: kickoffPrompt,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Envoie un message utilisateur libre (avec pièces jointes éventuelles) à l'agent de l'étape UX courante.
  Future<void> sendUxUserMessage(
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
    final stage = current.uxSpec.currentStage;
    final effectiveDisplay = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour approfondir cette étape UX.'
              : 'Analyse les pièces jointes et mets à jour la spécification UX correspondante.');
    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: effectiveDisplay,
      promptInput: applyFocus?.call(effectiveDisplay) ?? effectiveDisplay,
      attachments: effectiveAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` à l'agent de l'étape UX courante.
  Future<void> submitUxAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
    String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.uxSpec.currentStage;
    final stageState = current.uxSpec.stageStateFor(stage);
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
      uxSpec: current.uxSpec.withStageState(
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

    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: displaySummary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
    );
  }

  /// Ignore un questionnaire UX en appliquant ses valeurs par défaut pour passer à la génération.
  Future<void> skipUxAskUser(
    String messageId, {
    String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.uxSpec.currentStage;
    final stageState = current.uxSpec.stageStateFor(stage);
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
      uxSpec: current.uxSpec.withStageState(
        stageState.copyWith(messages: updatedMessages),
      ),
    );
    notifyListeners();

    final formatted =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(formatted) ?? formatted,
      afterAskUserReply: true,
      forceFollowUpQuestions: false,
    );
  }

  /// Relance manuellement le dernier tour en erreur sur l'étape UX active avec contexte de correction.
  Future<void> retryLastFailedUxTurn() async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = current.uxSpec.currentStage;
    final messages = current.uxSpec.stageStateFor(stage).messages;
    String retryInput =
        'La tentative précédente a échoué. Corrige le format JSON et applique la mise à jour UX demandée.';
    List<VibeChatAttachment> lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryInput = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runUxAgentTurn(
      stage: stage,
      userDisplayText: 'Reprise de la génération UX suite à erreur…',
      promptInput:
          '$retryInput\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Efface l'historique conversationnel de l'étape UX active (ou de [stage]) du wizard UX.
  Future<void> clearUxStageChat([UxForgeStage? stage]) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (current == null || _isSending) return;
    final targetStage = stage ?? current.uxSpec.currentStage;
    final stageState = current.uxSpec.stageStateFor(targetStage);
    if (stageState.messages.isEmpty && !stageState.readyToAdvance) return;
    final cleared = current.copyWith(
      uxSpec: current.uxSpec.withStageState(
        stageState.copyWith(
          messages: const <SpecChatMessage>[],
          readyToAdvance: false,
        ),
      ),
    );
    _lastSentAiContexts.remove(_uxStageContextKey(targetStage));
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  Future<void> _runUxAgentTurn({
    required UxForgeStage stage,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_refusePageEdit()) return;
    final initialProject = _project;
    if (initialProject == null) return;
    if (_refuseIfActiveFeatureLocked()) return;

    final userMessage = SpecChatMessage(
      id: 'uxmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );

    final initialStageState = initialProject.uxSpec.stageStateFor(stage);
    final withUserMsg = initialProject.copyWith(
      uxSpec: initialProject.uxSpec.withStageState(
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
    _sendingUxStage = stage;
    _sendingQaStage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse par ${stage.agentTitle}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    final uxAgent = UxStageAgent.forStage(stage);
    final staticGuide =
        '${uxAgent.patchSchemaGuide}\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: SpecForgeToolRegistry.uxStageToolNames)}';

    var workingProject = withUserMsg;
    final turnScopeMode = _uxScopeMode;
    final baseSnapshotBeforeTurn = initialProject;
    var currentPrompt = UxPromptBuilder.buildTurnPrompt(
      project: initialProject,
      stage: stage,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      companyGlossary: _companyGlossary,
      modelPreferencesOverride: _modelPreferences,
      scopeMode: turnScopeMode,
      focusedJourneyId: _focusedJourneyId,
      focusedRouteId: _focusedRouteId,
      focusedScreenId: _focusedScreenId,
      focusedDocumentId: _focusedDocumentId,
      focusedZone: _focusedScreenZone,
      toolNames: SpecForgeToolRegistry.uxStageToolNames,
    );

    final priorCauses = <String>[];
    final checkpointSummaries = <String>[];
    final turnToolTraces = <VibeToolTrace>[];
    var recovered = false;

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () =>
          turnScopeMode == UxWorkspaceScopeMode.wholeProject
          ? UxProjectAggregator.resolveEffectiveProject(
              workingProject,
              turnScopeMode,
            )
          : workingProject,
      writeWorkingProject: (next) {
        if (turnScopeMode == UxWorkspaceScopeMode.wholeProject &&
            workingProject.totalFeatureCount > 1) {
          final merged = UxProjectAggregator.applyConsolidatedUxSpecToProject(
            originalProject: workingProject,
            updatedConsolidatedUx: next.uxSpec,
          );
          workingProject = next.name != workingProject.name
              ? merged.copyWith(name: next.name)
              : merged;
        } else {
          workingProject = next;
        }
      },
      toolNames: SpecForgeToolRegistry.uxStageToolNames,
    );

    try {
      for (
        var attempt = 0;
        attempt < SpecForgeController.maxRecoveryAttempts;
        attempt++
      ) {
        if (_stopRequested) break;
        debugPrint(
          '[SpecForge UX IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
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
            patchStatus: 'Mise à jour de la spécification UX…',
            writingStatus: 'Rédaction de la réponse…',
            systemInstructionOverride: uxAgent.systemInstruction,
            staticGuideOverride: staticGuide,
            allowedToolNames: SpecForgeToolRegistry.uxStageToolNames,
            contextScopeKey: _uxStageContextKey(stage),
            contextTitle: '${stage.agentTitle} · Étape UX',
          );
          if (response == null) {
            final partialText = parser.snapshot().message?.trim() ?? '';
            if (checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            final stoppedMessage = SpecChatMessage(
              id: 'uxmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partialText.isNotEmpty
                  ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              appliedPatchSummary: checkpointSummaries.join(', '),
            );
            final currentStageState = workingProject.uxSpec.stageStateFor(
              stage,
            );
            _project = workingProject.copyWith(
              uxSpec: workingProject.uxSpec.withStageState(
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
          final sanitizedUxPatch = _sanitizeUxPatchForStage(
            stage,
            response.uxPatch,
          );
          final hasUxPatch =
              sanitizedUxPatch != null && sanitizedUxPatch.isNotEmpty;
          final hasSpecPatch =
              response.specPatch != null && response.specPatch!.isNotEmpty;

          if (hasUxPatch || hasSpecPatch) {
            final UxPatchResult applied;
            if (turnScopeMode == UxWorkspaceScopeMode.wholeProject &&
                workingProject.totalFeatureCount > 1) {
              final projected = UxProjectAggregator.buildWholeProjectProjection(
                workingProject,
              );
              final uxApplied = UxPatchApplier.apply(
                projected,
                uxPatch: sanitizedUxPatch,
                specPatch: null,
              );
              var routed = UxProjectAggregator.applyConsolidatedUxSpecToProject(
                originalProject: workingProject,
                updatedConsolidatedUx: uxApplied.project.uxSpec,
              );
              final summaryParts = <String>[
                if (uxApplied.summary.isNotEmpty) uxApplied.summary,
              ];
              if (hasSpecPatch) {
                final specApplied = UxPatchApplier.apply(
                  routed,
                  uxPatch: null,
                  specPatch: response.specPatch,
                );
                routed = specApplied.project;
                if (specApplied.summary.isNotEmpty) {
                  summaryParts.add(specApplied.summary);
                }
              }
              applied = UxPatchResult(
                project: routed,
                summary: summaryParts.join(', '),
              );
            } else {
              applied = UxPatchApplier.apply(
                workingProject,
                uxPatch: sanitizedUxPatch,
                specPatch: response.specPatch,
              );
            }
            final didMutate = applied.project != workingProject;
            if (didMutate || checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            var trackedProject = ProjectWizardModerationTracker.recordUxChanges(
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
            id: 'uxmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            stageReadyToAdvance: response.stageReadyToAdvance,
          );

          final currentStageState = updatedProject.uxSpec.stageStateFor(stage);
          updatedProject = updatedProject.copyWith(
            uxSpec: updatedProject.uxSpec.withStageState(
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
            '[SpecForge UX IA] Échec tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
            '(${stage.agentTitle}) : $cause',
          );
          saveError(
            '[SpecForge UX IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
            '(${stage.name}) : $cause',
            stack,
          );

          final salvage = UxPatchApplier.salvageFailedAttempt(
            workingProject: workingProject,
            rawResponse: parser.rawText,
            decodedUxPatch: _sanitizeUxPatchForStage(
              stage,
              parsedResponse?.uxPatch,
            ),
            decodedSpecPatch: parsedResponse?.specPatch,
          );
          if (salvage.hasCheckpoint) {
            workingProject = ProjectWizardModerationTracker.recordUxChanges(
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
                  ? '[SpecForge UX IA] Checkpoint partiel conservé (${salvage.appliedSummary}), relance delta…'
                  : '[SpecForge UX IA] Aucun checkpoint partiel, relance corrective…',
            );

            final refreshedTurnPrompt = UxPromptBuilder.buildTurnPrompt(
              project: workingProject,
              stage: stage,
              userInput: promptInput,
              questioningLevel: _questioningLevel,
              afterAskUserReply: afterAskUserReply || salvage.hasCheckpoint,
              forceFollowUpQuestions: forceFollowUpQuestions,
              companyGlossary: _companyGlossary,
              modelPreferencesOverride: _modelPreferences,
              scopeMode: turnScopeMode,
              focusedJourneyId: _focusedJourneyId,
              focusedRouteId: _focusedRouteId,
              focusedScreenId: _focusedScreenId,
              focusedDocumentId: _focusedDocumentId,
              focusedZone: _focusedScreenZone,
              toolNames: SpecForgeToolRegistry.uxStageToolNames,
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
            id: 'uxmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text:
                'Erreur lors de l’appel à ${stage.agentTitle} '
                '(${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} tentative(s)) :\n$failedDetail',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            appliedPatchSummary: checkpointSummaries.join(', '),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          final currentStageState = workingProject.uxSpec.stageStateFor(stage);
          _project = workingProject.copyWith(
            uxSpec: workingProject.uxSpec.withStageState(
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
          '[SpecForge UX IA] Fin du tour en erreur (${stage.agentTitle}) : $_lastError',
        );
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingUxStage = null;
      _sendingQaStage = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Filtre un `uxPatch` selon l'étape UX active : sur [UxForgeStage.appShell],
  /// toute clé `visualTheme` éventuellement émise par l'IA est ignorée.
  static Map<String, Object?>? _sanitizeUxPatchForStage(
    UxForgeStage stage,
    Map<String, Object?>? uxPatch,
  ) {
    if (uxPatch == null || stage != UxForgeStage.appShell) return uxPatch;
    final sanitized = Map<String, Object?>.from(uxPatch)..remove('visualTheme');
    final rawNav = sanitized['navigation'];
    if (rawNav is Map) {
      final navCopy = <String, Object?>{
        for (final entry in rawNav.entries)
          if (entry.key is String && entry.key != 'visualTheme')
            entry.key as String: entry.value,
      };
      if (navCopy.isEmpty) {
        sanitized.remove('navigation');
      } else {
        sanitized['navigation'] = navCopy;
      }
    }
    return sanitized;
  }
}
