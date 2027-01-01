part of '../spec_forge_controller.dart';

List<VibeChatAttachment> _mergeRuleAttachments(
  List<VibeChatAttachment> existing,
  List<VibeChatAttachment> added,
) {
  final byName = <String, VibeChatAttachment>{
    for (final a in existing) a.name: a,
  };
  for (final a in added) {
    byName[a.name] = a;
  }
  return byName.values.toList();
}

/// Navigation et chats IA des étapes de spécification, question globale et règle de gestion détaillée.
mixin _SpecForgeSpecChatMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin {
  /// Efface la surbrillance des termes de lexique ajoutés ou modifiés par l'IA
  /// au cours du dernier tour d'étape.
  void clearLexiconAiTurnChanges() {
    if (!_lexiconAiTurnChanges.hasChanges) return;
    _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    notifyListeners();
  }

  /// Active ou désactive une étape de spécification optionnelle ([stage]) sur [featureId].
  Future<void> setFeatureStageEnabled({
    required String featureId,
    required SpecForgeStage stage,
    required bool enabled,
  }) async {
    if (!stage.isOptional) return;
    final current = _project;
    if (current == null) return;
    final existing = current.featureById(featureId);
    if (existing == null) return;
    final nextDisabled = Set<SpecForgeStage>.from(existing.disabledSpecStages);
    if (enabled) {
      nextDisabled.remove(stage);
    } else {
      nextDisabled.add(stage);
    }
    if (setEquals(nextDisabled, existing.disabledSpecStages)) return;
    final next = current.updateFeature(
      existing.copyWith(disabledSpecStages: nextDisabled),
    );
    next.validate();
    await updateProject(next);
  }

  /// Navigue vers [targetStage], valide optionnellement l'étape précédente et
  /// lance l'agent spécialisé de [targetStage] uniquement si [autoKickoffIfEmpty]
  /// vaut `true` et que sa conversation est vide.
  Future<void> goToStage(
    SpecForgeStage targetStage, {
    bool validateCurrent = false,
    bool autoKickoffIfEmpty = false,
  }) async {
    final current = _project;
    if (current == null || !current.isStageEnabled(targetStage)) return;
    final moved = current.moveToStage(
      targetStage,
      validateCurrentStage: validateCurrent,
    );
    if (moved != current) {
      _project = moved;
      notifyListeners();
      await _persistProject(moved);
    }
    if (autoKickoffIfEmpty &&
        !_isSending &&
        moved.stageStateFor(targetStage).messages.isEmpty) {
      await kickoffStageIfEmpty(targetStage);
    }
  }

  /// Met à jour explicitement le statut d'avancement de [stage] dans le wizard de spécification
  /// (permet notamment de clôturer ou rouvrir la dernière étape [SpecForgeStage.reviewExport]).
  Future<void> setSpecStageStatus(
    SpecForgeStage stage,
    SpecStageStatus status,
  ) async {
    final current = _project;
    if (current == null || !current.isStageEnabled(stage)) return;
    final state = current.stageStateFor(stage);
    if (state.status == status) return;
    await updateProject(
      current.withStageState(state.copyWith(status: status)),
      recordUndo: false,
    );
  }

  /// Déclenche le message initial de l'agent spécialisé si l'étape n'a aucun échange.
  Future<void> kickoffStageIfEmpty(SpecForgeStage stage) async {
    final current = _project;
    if (current == null || _isSending || !current.isStageEnabled(stage)) return;
    if (current.stageStateFor(stage).messages.isNotEmpty) return;
    final kickoffPrompt = SpecPromptBuilder.buildStageKickoffPrompt(
      current,
      stage,
      modelPreferencesOverride: _modelPreferences,
      domainCatalog: _domainCatalog,
    );
    await _runAgentTurn(
      stage: stage,
      userDisplayText: switch (stage) {
        SpecForgeStage.vision => 'Idée initiale : ${current.initialIdea}',
        SpecForgeStage.lexicon =>
          'Établir le lexique métier partagé à partir du cadrage.',
        SpecForgeStage.specifications =>
          'Démarrer le cahier d’exigence à partir du cadrage et du lexique.',
        SpecForgeStage.eventStorming =>
          'Lancer l’atelier Event Storming à partir du cahier d’exigence.',
        SpecForgeStage.impactAnalysis => 'Lancer la recherche d’impact parmi les domaines, services, capacités et objets métiers existants et proposer des similitudes d’architecture.',
        SpecForgeStage.businessObjects =>
          current.isStageEnabled(SpecForgeStage.eventStorming)
              ? 'Modéliser les objets métiers à partir de l’Event Storming, de la recherche d’impact et du cahier d’exigence.'
              : 'Modéliser les objets métiers à partir du cahier d’exigence et de la recherche d’impact.',
        SpecForgeStage.exampleMapping => 'Lancer l’Example Mapping pour affiner les objets métiers par des exemples concrets.',
        SpecForgeStage.businessRules =>
          'Formaliser les règles de gestion sur les objets métiers.',
        SpecForgeStage.reviewExport =>
          'Lancer l’audit de cohérence global du projet.',
      },
      promptInput: kickoffPrompt,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Envoie un message utilisateur libre (avec pièces jointes éventuelles) à l'agent de l'étape courante (ou [stageOverride]).
  Future<void> sendUserMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool includeBriefDocuments = false,
    SpecForgeStage? stageOverride,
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
    final stage = stageOverride ?? current.currentStage;
    final effectiveDisplay = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour approfondir cette étape.'
              : 'Analyse les pièces jointes et mets à jour les spécifications correspondantes.');
    await _runAgentTurn(
      stage: stage,
      userDisplayText: effectiveDisplay,
      promptInput: applyFocus?.call(effectiveDisplay) ?? effectiveDisplay,
      attachments: effectiveAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Lance une recherche ciblée de complément de lexique métier pour la feature active.
  ///
  /// Lorsque [navigateToStage] vaut `false` (par ex. depuis le référentiel transverse
  /// de niveau projet), `currentStage` de la feature active n'est pas modifié.
  Future<void> requestLexiconComplementForActiveFeature({
    bool navigateToStage = true,
  }) async {
    var current = _project;
    if (current == null || _isSending) return;
    if (navigateToStage && current.currentStage != SpecForgeStage.lexicon) {
      await goToStage(SpecForgeStage.lexicon);
      current = _project;
      if (current == null) return;
    }
    final displayText = current.hasSingleDefaultFeature
        ? 'Rechercher un complément de lexique pour le projet.'
        : 'Compléter le lexique métier pour ${current.activeFeature.displayLabel}.';
    final promptInput = SpecPromptBuilder.buildLexiconComplementPrompt(current);
    await _runAgentTurn(
      stage: SpecForgeStage.lexicon,
      userDisplayText: displayText,
      promptInput: promptInput,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Soumet les réponses d'un questionnaire `VibeAskUserCard` à l'agent de l'étape (ou [stageOverride]).
  Future<void> submitAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
    SpecForgeStage? stageOverride,
    String Function(String)? applyFocus,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = stageOverride ?? current.currentStage;
    final stageState = current.stageStateFor(stage);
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
    _project = current.withStageState(
      stageState.copyWith(messages: updatedMessages),
    );
    notifyListeners();

    final formattedSummary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final displaySummary = askMore
        ? '$formattedSummary\n(+ questions complémentaires demandées)'
        : formattedSummary;
    final prompt = _buildAskUserPromptInput(formattedSummary, answers);

    await _runAgentTurn(
      stage: stage,
      userDisplayText: displaySummary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
    );
  }

  /// Ignore un questionnaire en proposant de passer directement à la génération avec hypothèses.
  Future<void> skipAskUser(
    String messageId, {
    SpecForgeStage? stageOverride,
    String Function(String)? applyFocus,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = stageOverride ?? current.currentStage;
    final stageState = current.stageStateFor(stage);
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
    _project = current.withStageState(
      stageState.copyWith(messages: updatedMessages),
    );
    notifyListeners();

    final formatted =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runAgentTurn(
      stage: stage,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(formatted) ?? formatted,
      afterAskUserReply: true,
      forceFollowUpQuestions: false,
    );
  }

  /// Relance manuellement le dernier tour en erreur sur l'étape active (ou [stageOverride]) avec contexte de correction.
  Future<void> retryLastFailedTurn({SpecForgeStage? stageOverride}) async {
    final current = _project;
    if (current == null || _isSending) return;
    final stage = stageOverride ?? current.currentStage;
    final messages = current.stageStateFor(stage).messages;
    String retryInput =
        'La tentative précédente a échoué. Corrige le format JSON et applique la mise à jour demandée.';
    List<VibeChatAttachment> lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      final msg = messages[i];
      if (msg.isUser) {
        retryInput = (msg.promptText ?? msg.text).trim();
        lastAttachments = msg.attachments;
        break;
      }
    }
    await _runAgentTurn(
      stage: stage,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '$retryInput\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastAttachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: false,
    );
  }

  /// Efface l'historique conversationnel de l'étape active (ou de [stage]) du wizard Spec.
  Future<void> clearStageChat([SpecForgeStage? stage]) async {
    final current = _project;
    if (current == null || _isSending) return;
    final targetStage = stage ?? current.currentStage;
    final stageState = current.stageStateFor(targetStage);
    if (stageState.messages.isEmpty && !stageState.readyToAdvance) return;
    final cleared = current.withStageState(
      stageState.copyWith(
        messages: const <SpecChatMessage>[],
        readyToAdvance: false,
      ),
    );
    _lastSentAiContexts.remove(_specStageContextKey(targetStage));
    if (targetStage == SpecForgeStage.lexicon) {
      _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    }
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  /// Pose une question libre portant sur la globalité du projet dans l'onglet « Question ».
  Future<void> sendGlobalQuestion(
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool includeBriefDocuments = false,
  }) async {
    final current = _project;
    if (current == null || _isSending) return;
    final trimmed = text.trim();
    final effectiveAttachments = _mergeBriefDocumentsIfRequested(
      current,
      attachments,
      includeBriefDocuments,
    );
    if (trimmed.isEmpty && effectiveAttachments.isEmpty) return;
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : 'Analyse les pièces jointes au regard de l’ensemble du projet.';
    await _runGlobalQuestionTurn(
      userDisplayText: effectiveText,
      questionInput: effectiveText,
      attachments: effectiveAttachments,
    );
  }

  /// Relance la dernière question globale en erreur.
  Future<void> retryLastGlobalQuestion() async {
    final current = _project;
    if (current == null || _isSending) return;
    final messages = current.globalChatMessages;
    var retryText =
        'Réponds à ma dernière question sur la globalité du projet.';
    var lastAttachments = const <VibeChatAttachment>[];
    for (var i = messages.length - 1; i >= 0; i--) {
      if (messages[i].isUser) {
        retryText = (messages[i].promptText ?? messages[i].text).trim();
        lastAttachments = messages[i].attachments;
        break;
      }
    }
    await _runGlobalQuestionTurn(
      userDisplayText: 'Nouvelle tentative sur la question précédente…',
      questionInput: retryText,
      attachments: lastAttachments,
    );
  }

  /// Efface l'historique du chat global de questions sur le projet courant.
  Future<void> clearGlobalChat() async {
    final current = _project;
    if (current == null || _isSending) return;
    final cleared = current.copyWith(globalChatMessages: const []);
    _lastSentAiContexts.remove(_globalContextKey);
    _project = cleared;
    notifyListeners();
    await _persistProject(cleared);
  }

  Future<void> _runGlobalQuestionTurn({
    required String userDisplayText,
    required String questionInput,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;

    final userMessage = SpecChatMessage(
      id: 'gmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: questionInput,
      attachments: attachments,
    );

    final withUserMsg = initialProject.copyWith(
      globalChatMessages: [...initialProject.globalChatMessages, userMessage],
    );
    _project = withUserMsg;
    _isSending = true;
    _sendingGlobalQuestion = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _sendingUxStage = null;
    _sendingQaStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse transverse du projet…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    var workingProject = withUserMsg;
    var currentPrompt = SpecPromptBuilder.buildGlobalQuestionPrompt(
      project: initialProject,
      userInput: questionInput,
      companyGlossary: _companyGlossary,
    );
    final turnToolTraces = <VibeToolTrace>[];

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () => workingProject,
      writeWorkingProject: (next) => workingProject = next,
    );

    try {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          var roundPrompt = currentPrompt;
          final conversationContents = <Map<String, Object?>>[
            <String, Object?>{
              'role': 'user',
              'parts': GeminiRestClient.buildUserParts(
                currentPrompt,
                attachments,
              ),
            },
          ];

          for (
            var round = 0;
            round <= SpecForgeController.maxToolRounds;
            round++
          ) {
            if (_stopRequested) break;
            final allowTools = round < SpecForgeController.maxToolRounds;
            parser.reset();
            var nativeCalls = const <VibeToolCall>[];
            var rawModelParts = const <Map<String, Object?>>[];

            final activeTools = allowTools
                ? registry.declarations
                : const <VibeToolDeclaration>[];
            _recordSentAiContext(
              scopeKey: _globalContextKey,
              title: 'Architecte Transverse · Questions globales',
              systemInstruction: SpecStageAgent.globalQuestionSystemInstruction,
              staticGuide: SpecForgeToolRegistry.toolsGuide(),
              prompt: currentPrompt,
              tools: activeTools,
              attachments: attachments,
              conversationContents: conversationContents,
              enforceJsonResponse: !allowTools,
            );

            final completer = Completer<void>();
            _activeStreamCompleter = completer;
            _beginActiveStreamRound();
            _activeStreamSubscription = _aiService
                .streamTurn(
                  stage: SpecForgeStage.reviewExport,
                  prompt: roundPrompt,
                  attachments: attachments,
                  speedMode: _speedMode,
                  tools: activeTools,
                  conversationContents: conversationContents,
                  enforceJsonResponse: !allowTools,
                  systemInstructionOverride:
                      SpecStageAgent.globalQuestionSystemInstruction,
                  staticGuideOverride: SpecForgeToolRegistry.toolsGuide(),
                )
                .listen(
                  (event) {
                    _recordActiveStreamEvent(event);
                    if (_stopRequested) return;
                    if (event.functionCalls.isNotEmpty) {
                      nativeCalls = event.functionCalls;
                    }
                    if (event.rawModelParts.isNotEmpty) {
                      rawModelParts = event.rawModelParts;
                    }
                    if (event.deltaText.isNotEmpty) {
                      final snap = parser.addChunk(event.deltaText);
                      _streamingMessage = snap.message;
                      if (snap.hasMarkdownDocument) {
                        _streamingStatus =
                            'Rédaction du document Markdown / Mermaid…';
                      } else if (snap.message != null) {
                        _streamingStatus = 'Rédaction de la réponse…';
                      }
                      notifyListeners();
                    }
                  },
                  onError: (Object error, StackTrace stack) {
                    _activeStreamSubscription = null;
                    if (!completer.isCompleted) {
                      completer.completeError(error, stack);
                    }
                  },
                  onDone: () {
                    _activeStreamSubscription = null;
                    if (!completer.isCompleted) {
                      completer.complete();
                    }
                  },
                  cancelOnError: true,
                );

            await completer.future;
            _activeStreamSubscription = null;
            _activeStreamCompleter = null;

            if (_stopRequested) {
              final partialText = parser.snapshot().message?.trim() ?? '';
              final stoppedMsg = SpecChatMessage(
                id: 'gmsg_${shortid.generate()}',
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: partialText.isNotEmpty
                    ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                    : 'Réflexion IA interrompue par l’utilisateur.',
                toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              );
              _project = workingProject.copyWith(
                globalChatMessages: [
                  ...workingProject.globalChatMessages,
                  stoppedMsg,
                ],
              );
              await _persistProject(_project!);
              return;
            }

            List<VibeToolCall> callsToRun = nativeCalls;
            SpecAgentResponse? roundParsed;
            if (callsToRun.isEmpty && parser.rawText.trim().isNotEmpty) {
              roundParsed = SpecAgentResponse.parse(parser.rawText);
              if (roundParsed.uxPatch == null &&
                  roundParsed.qaPatch == null &&
                  roundParsed.costPatch == null &&
                  roundParsed.specPatch == null &&
                  roundParsed.toolCalls.isNotEmpty) {
                callsToRun = roundParsed.toolCalls;
              }
            }

            if (callsToRun.isNotEmpty && allowTools) {
              _streamingMessage = null;
              _streamingStatus =
                  'Outil : ${callsToRun.map((c) => c.name).join(', ')}…';
              notifyListeners();

              final results = await registry.executeAll(callsToRun);
              for (var i = 0; i < callsToRun.length; i++) {
                final call = callsToRun[i];
                final res = results[i];
                turnToolTraces.add(
                  VibeToolTrace(
                    name: call.name,
                    arguments: call.arguments,
                    isError: res.isError,
                    summary: SpecForgeToolRegistry.summarizeResult(call, res),
                  ),
                );
              }
              _streamingToolTraces = List<VibeToolTrace>.unmodifiable(
                turnToolTraces,
              );
              notifyListeners();

              conversationContents.add(<String, Object?>{
                'role': 'model',
                'parts': rawModelParts.isNotEmpty
                    ? rawModelParts
                    : <Map<String, Object?>>[
                        for (final c in callsToRun)
                          <String, Object?>{
                            'functionCall': c.toGeminiFunctionCall(),
                          },
                      ],
              });
              conversationContents.add(<String, Object?>{
                'role': 'user',
                'parts': <Map<String, Object?>>[
                  for (final r in results)
                    <String, Object?>{
                      'functionResponse': <String, Object?>{
                        'name': r.name,
                        'response': r.toGeminiFunctionResponsePayload(),
                      },
                    },
                ],
              });
              roundPrompt =
                  '$roundPrompt\n\nRÉSULTATS DES OUTILS :\n'
                  '${jsonEncode([for (final r in results) r.toJson()])}\n'
                  'Réponds maintenant au format {"message":"...","markdownDocument":null,"askUser":null,"specPatch":null} (ou renseigne "markdownDocument":{"title":"...","markdown":"..."} si un document Markdown/Mermaid est pertinent).';
              continue;
            }

            final response =
                roundParsed ?? SpecAgentResponse.parse(parser.rawText);
            final assistantMessage = SpecChatMessage(
              id: 'gmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              markdownDocument: response.markdownDocument,
            );
            _project = workingProject.copyWith(
              globalChatMessages: [
                ...workingProject.globalChatMessages,
                assistantMessage,
              ],
            );
            await _persistProject(_project!);
            return;
          }
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge Global Q&A] Tentative ${attempt + 1} : $cause',
            stack,
          );
          debugPrint(
            '[SpecForge Global Q&A] Échec tentative ${attempt + 1} : $cause',
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            currentPrompt =
                '$currentPrompt\n\nErreur JSON précédente ($cause). Renvoie uniquement {"message":"...","markdownDocument":null,"askUser":null,"specPatch":null}.';
            continue;
          }
          final errMessage = SpecChatMessage(
            id: 'gmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: 'Erreur lors de l’analyse du projet : $cause',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          _project = workingProject.copyWith(
            globalChatMessages: [
              ...workingProject.globalChatMessages,
              errMessage,
            ],
          );
          _lastError = cause;
          await _persistProject(_project!);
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
      _sendingGlobalQuestion = false;
      _sendingStage = null;
      _sendingUxStage = null;
      _sendingQaStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<void> _runAgentTurn({
    required SpecForgeStage stage,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    required bool forceFollowUpQuestions,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    final initialProject = _project;
    if (initialProject == null) return;
    // Le lexique appartient au projet, pas à la feature.
    if (stage != SpecForgeStage.lexicon && _refuseIfActiveFeatureLocked()) {
      return;
    }

    final userMessage = SpecChatMessage(
      id: 'msg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );

    final initialStageState = initialProject.stageStateFor(stage);
    final withUserMsg = initialProject.withStageState(
      initialStageState.copyWith(
        status: initialStageState.status == SpecStageStatus.notStarted
            ? SpecStageStatus.inProgress
            : initialStageState.status,
        messages: [...initialStageState.messages, userMessage],
      ),
    );
    _project = withUserMsg;
    if (stage == SpecForgeStage.lexicon) {
      _lexiconAiTurnChanges = LexiconAiTurnChanges.empty;
    }
    _isSending = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = stage;
    _sendingUxStage = null;
    _sendingQaStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Analyse par ${stage.agentTitle}…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    var workingProject = withUserMsg;
    final baseSnapshotBeforeTurn = initialProject;
    void syncLexiconTurnChanges(SpecLexicon nextLexicon) {
      final diff = LexiconAiTurnChanges.diff(
        before: baseSnapshotBeforeTurn.lexicon,
        after: nextLexicon,
      );
      if (stage == SpecForgeStage.lexicon || diff.hasChanges) {
        _lexiconAiTurnChanges = diff;
      }
    }

    var currentPrompt = SpecPromptBuilder.buildTurnPrompt(
      project: initialProject,
      stage: stage,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      companyGlossary: _companyGlossary,
      glossaryGovernance: _glossaryGovernance,
      domainCatalog: _domainCatalog,
      adrCatalog: _adrCatalog,
      modelPreferencesOverride: _modelPreferences,
      focusedObjectId: _focusedObjectId,
      focusedAttributePath: _focusedAttributePath,
      businessObjectFilter: _businessObjectFilter,
      focusedEventStormFlowId: _focusedEventStormFlowId,
      focusedEventStormNodeId: _focusedEventStormNodeId,
      focusedExampleStoryId: _focusedExampleStoryId,
    );

    final priorCauses = <String>[];
    final checkpointSummaries = <String>[];
    final turnToolTraces = <VibeToolTrace>[];
    var recovered = false;

    final registry = _buildProjectToolRegistry(
      readWorkingProject: () => workingProject,
      writeWorkingProject: (next) => workingProject = next,
    );

    try {
      for (
        var attempt = 0;
        attempt < SpecForgeController.maxRecoveryAttempts;
        attempt++
      ) {
        if (_stopRequested) break;
        debugPrint(
          '[SpecForge IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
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
            stage: stage,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            contextScopeKey: _specStageContextKey(stage),
            contextTitle: '${stage.agentTitle} · Étape Spec',
          );
          if (response == null) {
            final partialText = parser.snapshot().message?.trim() ?? '';
            if (checkpointSummaries.isNotEmpty) {
              _pushUndo(baseSnapshotBeforeTurn);
            }
            final stoppedMessage = SpecChatMessage(
              id: 'msg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: partialText.isNotEmpty
                  ? '$partialText\n\n[Réflexion IA interrompue par l’utilisateur.]'
                  : 'Réflexion IA interrompue par l’utilisateur.',
              toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
              appliedPatchSummary: checkpointSummaries.join(', '),
            );
            final currentStageState = workingProject.stageStateFor(stage);
            _project = workingProject.withStageState(
              currentStageState.copyWith(
                messages: [...currentStageState.messages, stoppedMessage],
              ),
            );
            syncLexiconTurnChanges(_project!.lexicon);
            await _persistProject(_project!);
            recovered = true;
            break;
          }
          parsedResponse = response;

          var updatedProject = workingProject;
          var patchSummary = '';

          if (response.specPatch != null && response.specPatch!.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
            final applied = SpecPatchApplier.apply(
              workingProject,
              response.specPatch!,
              domainCatalog: _domainCatalog,
            );
            updatedProject = ProjectWizardModerationTracker.recordSpecChanges(
              before: workingProject,
              after: applied.project,
              origin: ReverseSpecModerationOrigin.ai,
              sourceContext: stage.agentTitle,
            );
            patchSummary = [
              ...checkpointSummaries,
              if (applied.summary.isNotEmpty) applied.summary,
            ].join(', ');
          } else if (checkpointSummaries.isNotEmpty) {
            _pushUndo(baseSnapshotBeforeTurn);
            patchSummary = checkpointSummaries.join(', ');
          }

          final assistantMessage = SpecChatMessage(
            id: 'msg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
            stageReadyToAdvance: response.stageReadyToAdvance,
          );

          final currentStageState = updatedProject.stageStateFor(stage);
          updatedProject = updatedProject.withStageState(
            currentStageState.copyWith(
              messages: [...currentStageState.messages, assistantMessage],
              stageSummary: response.stageSummary.isNotEmpty
                  ? response.stageSummary
                  : currentStageState.stageSummary,
              readyToAdvance:
                  response.stageReadyToAdvance ||
                  currentStageState.readyToAdvance,
            ),
          );

          _project = updatedProject;
          syncLexiconTurnChanges(updatedProject.lexicon);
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
            '[SpecForge IA] Échec tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
            '(${stage.agentTitle}) : $cause',
          );
          saveError(
            '[SpecForge IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} '
            '(${stage.name}) : $cause',
            stack,
          );

          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError) {
            final salvage = SpecDeltaRecovery.salvageFailedAttempt(
              workingProject: workingProject,
              rawResponse: parser.rawText,
              decodedPatch: parsedResponse?.specPatch,
              domainCatalog: _domainCatalog,
            );
            if (salvage.hasCheckpoint) {
              workingProject = ProjectWizardModerationTracker.recordSpecChanges(
                before: workingProject,
                after: salvage.checkpointProject,
                origin: ReverseSpecModerationOrigin.ai,
                sourceContext: stage.agentTitle,
              );
              if (salvage.appliedSummary.isNotEmpty) {
                checkpointSummaries.add(salvage.appliedSummary);
              }
              _project = workingProject;
              syncLexiconTurnChanges(workingProject.lexicon);
              notifyListeners();
              debugPrint(
                '[SpecForge IA] Checkpoint partiel conservé '
                '(${salvage.appliedSummary}), relance delta…',
              );
            } else {
              debugPrint(
                '[SpecForge IA] Aucun checkpoint partiel, relance corrective…',
              );
            }

            final refreshedTurnPrompt = SpecPromptBuilder.buildTurnPrompt(
              project: workingProject,
              stage: stage,
              userInput: promptInput,
              questioningLevel: _questioningLevel,
              afterAskUserReply: afterAskUserReply || salvage.hasCheckpoint,
              forceFollowUpQuestions: forceFollowUpQuestions,
              companyGlossary: _companyGlossary,
              glossaryGovernance: _glossaryGovernance,
              domainCatalog: _domainCatalog,
              modelPreferencesOverride: _modelPreferences,
              focusedObjectId: _focusedObjectId,
              focusedAttributePath: _focusedAttributePath,
              businessObjectFilter: _businessObjectFilter,
              focusedEventStormFlowId: _focusedEventStormFlowId,
              focusedEventStormNodeId: _focusedEventStormNodeId,
              focusedExampleStoryId: _focusedExampleStoryId,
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
            id: 'msg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text:
                'Erreur lors de l’appel à ${stage.agentTitle} '
                '(${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} tentative(s)) :\n$failedDetail',
            toolTraces: List<VibeToolTrace>.unmodifiable(turnToolTraces),
            appliedPatchSummary: checkpointSummaries.join(', '),
            failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
          );
          final currentStageState = workingProject.stageStateFor(stage);
          _project = workingProject.withStageState(
            currentStageState.copyWith(
              messages: [...currentStageState.messages, errMessage],
            ),
          );
          syncLexiconTurnChanges(_project!.lexicon);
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
          '[SpecForge IA] Fin du tour en erreur (${stage.agentTitle}) : $_lastError',
        );
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingStage = null;
      _sendingUxStage = null;
      _sendingQaStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  // ===========================================================================
  // Règle détaillée d'une règle de gestion (chat IA + Markdown + pièces jointes)
  // ===========================================================================

  /// Règle de gestion [ruleId] du projet actif (ou `null`).
  BusinessRuleSpec? businessRuleById(String ruleId) =>
      _project?.businessRules.where((r) => r.id == ruleId).firstOrNull;

  /// Remplace la règle de même identifiant que [rule] dans le projet actif.
  ///
  /// [recordUndo] vaut `false` pour les écritures techniques (historique du
  /// chat) afin de ne pas polluer la pile d'annulation.
  Future<void> updateBusinessRule(
    BusinessRuleSpec rule, {
    bool recordUndo = true,
  }) async {
    final current = _project;
    if (current == null) return;
    final index = current.businessRules.indexWhere((r) => r.id == rule.id);
    if (index < 0 || current.businessRules[index] == rule) return;
    final rules = List<BusinessRuleSpec>.of(current.businessRules);
    rules[index] = rule;
    await updateProject(
      current.copyWith(businessRules: rules),
      recordUndo: recordUndo,
    );
  }

  /// Met à jour la spécification Markdown détaillée de la règle [ruleId].
  Future<void> updateBusinessRuleDetailedSpec(
    String ruleId,
    String markdown,
  ) async {
    final rule = businessRuleById(ruleId);
    if (rule == null || rule.detailedSpec == markdown) return;
    await updateBusinessRule(rule.copyWith(detailedSpec: markdown));
  }

  /// Ajoute [attachments] aux pièces jointes de la règle [ruleId] (un fichier
  /// de même nom est remplacé) et retourne le nombre de fichiers ajoutés.
  Future<int> addBusinessRuleDetailAttachments(
    String ruleId,
    List<VibeChatAttachment> attachments,
  ) async {
    final rule = businessRuleById(ruleId);
    if (rule == null || attachments.isEmpty) return 0;
    final merged = _mergeRuleAttachments(rule.detailAttachments, attachments);
    await updateBusinessRule(rule.copyWith(detailAttachments: merged));
    return attachments.length;
  }

  /// Retire la pièce jointe [name] de la règle [ruleId].
  Future<void> removeBusinessRuleDetailAttachment(
    String ruleId,
    String name,
  ) async {
    final rule = businessRuleById(ruleId);
    if (rule == null) return;
    final next = [
      for (final a in rule.detailAttachments)
        if (a.name != name) a,
    ];
    if (next.length == rule.detailAttachments.length) return;
    await updateBusinessRule(rule.copyWith(detailAttachments: next));
  }

  Future<void> _setRuleDetailChatMessages(
    String ruleId,
    List<SpecChatMessage> next,
  ) async {
    final rule = businessRuleById(ruleId);
    if (rule == null) return;
    await updateBusinessRule(
      rule.copyWith(detailChatMessages: next),
      recordUndo: false,
    );
  }

  /// Envoie un message au chat IA « Règle détaillée » de la règle [ruleId].
  ///
  /// Les [attachments] du message sont aussi ajoutés aux pièces jointes de la
  /// règle, qui sont toutes transmises à l'IA à chaque tour.
  Future<void> sendBusinessRuleDetailMessage(
    String ruleId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
  }) async {
    if (_isSending || businessRuleById(ruleId) == null) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour préciser la règle détaillée.'
              : 'Analyse les pièces jointes et rédige ou complète la règle détaillée.');
    if (attachments.isNotEmpty) {
      await addBusinessRuleDetailAttachments(ruleId, attachments);
    }
    await _runRuleDetailTurn(
      ruleId: ruleId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      messageAttachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Règle détaillée ».
  Future<void> submitBusinessRuleDetailAskUserAnswers(
    String ruleId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = businessRuleById(ruleId)?.detailChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runRuleDetailTurn(
      ruleId: ruleId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Règle détaillée » (valeurs par défaut).
  Future<void> skipBusinessRuleDetailAskUser(
    String ruleId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = businessRuleById(ruleId)?.detailChatMessages
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runRuleDetailTurn(
      ruleId: ruleId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Règle détaillée ».
  Future<void> retryLastBusinessRuleDetailTurn(String ruleId) async {
    if (_isSending) return;
    final rule = businessRuleById(ruleId);
    if (rule == null) return;
    final lastUser = rule.detailChatMessages.lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et mets à jour la règle détaillée.',
      ),
    );
    await _runRuleDetailTurn(
      ruleId: ruleId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat « Règle détaillée » de la règle [ruleId].
  Future<void> clearBusinessRuleDetailChat(String ruleId) async {
    if (_isSending) return;
    _lastSentAiContexts.remove(_ruleDetailContextKey(ruleId));
    await _setRuleDetailChatMessages(ruleId, const <SpecChatMessage>[]);
  }

  Future<void> _runRuleDetailTurn({
    required String ruleId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> messageAttachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    final initialRule = businessRuleById(ruleId);
    final initialProject = _project;
    if (initialRule == null || initialProject == null) return;
    if (_refuseIfActiveFeatureLocked()) return;

    String buildPrompt({required bool afterReply}) {
      final project = _project ?? initialProject;
      final rule = businessRuleById(ruleId) ?? initialRule;
      return BusinessRuleDetailAiAgent.buildTurnPrompt(
        project: project,
        rule: rule,
        history: rule.detailChatMessages,
        userInput: promptInput,
        questioningLevel: _questioningLevel,
        afterAskUserReply: afterReply,
        forceFollowUpQuestions: forceFollowUpQuestions,
        companyGlossary: _companyGlossary,
      );
    }

    var currentPrompt = buildPrompt(afterReply: afterAskUserReply);
    final attachments = List<VibeChatAttachment>.unmodifiable(
      initialRule.detailAttachments,
    );
    final userMessage = SpecChatMessage(
      id: 'rulemsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: messageAttachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<void> append(SpecChatMessage message) async {
      final rule = businessRuleById(ruleId);
      if (rule == null) return;
      await _setRuleDetailChatMessages(ruleId, [
        ...rule.detailChatMessages,
        message,
      ]);
    }

    const allowedTools = BusinessRuleDetailAiAgent.projectToolNames;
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
    _sendingRuleDetailId = ruleId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Rédaction de la règle détaillée…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _setRuleDetailChatMessages(ruleId, [
        for (final message in initialRule.detailChatMessages)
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
            stage: SpecForgeStage.businessRules,
            prompt: currentPrompt,
            attachments: attachments,
            registry: registry,
            toolTraces: turnToolTraces,
            patchStatus: 'Mise à jour de la règle détaillée…',
            systemInstructionOverride:
                BusinessRuleDetailAiAgent.systemInstruction,
            staticGuideOverride: BusinessRuleDetailAiAgent.staticGuide,
            allowedToolNames: allowedTools,
            contextScopeKey: _ruleDetailContextKey(ruleId),
            contextTitle: 'Règle détaillée ${initialRule.code}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'rulemsg_${shortid.generate()}',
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
          final currentRule = businessRuleById(ruleId);
          if (patch != null && patch.isNotEmpty && currentRule != null) {
            final applied = BusinessRuleDetailAiAgent.applyPatch(
              currentRule,
              patch,
            );
            if (applied.hasChanges) {
              final beforeRuleProject = _project;
              await updateBusinessRule(applied.rule);
              final afterRuleProject = _project;
              if (beforeRuleProject != null && afterRuleProject != null) {
                final tracked =
                    ProjectWizardModerationTracker.recordSpecChanges(
                      before: beforeRuleProject,
                      after: afterRuleProject,
                      origin: ReverseSpecModerationOrigin.ai,
                      sourceContext: 'Règle détaillée',
                    );
                if (tracked != afterRuleProject) {
                  await updateProject(tracked);
                }
              }
              patchSummary = applied.summary;
            }
          }
          await append(
            SpecChatMessage(
              id: 'rulemsg_${shortid.generate()}',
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
            '[SpecForge Règle détaillée IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError) {
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(afterReply: afterAskUserReply),
              priorCauses: priorCauses,
              salvage: SpecSalvageOutcome.none(
                _project ?? initialProject,
                wasTruncated: parsedResponse == null,
              ),
              rawFailedResponse: parser.rawText,
            );
            continue;
          }
          _lastError = cause;
          await append(
            SpecChatMessage(
              id: 'rulemsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de la rédaction de la règle détaillée '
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
      _sendingRuleDetailId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Inspecte le contexte IA complet du chat « Règle détaillée » de [ruleId].
  SpecAiContextInspection? inspectBusinessRuleDetailAiContext(String ruleId) {
    final project = _project;
    final rule = businessRuleById(ruleId);
    if (project == null || rule == null) return null;
    final prompt = BusinessRuleDetailAiAgent.buildTurnPrompt(
      project: project,
      rule: rule,
      history: rule.detailChatMessages,
      userInput: _previewPlaceholderUserInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: false,
      companyGlossary: _companyGlossary,
    );
    const allowedTools = BusinessRuleDetailAiAgent.projectToolNames;
    final tools = _previewToolDeclarations(
      toolNames: allowedTools,
      allowedToolNames: allowedTools,
    );
    return _buildInspection(
      scopeKey: _ruleDetailContextKey(ruleId),
      title: 'Règle détaillée ${rule.code}',
      systemInstruction: BusinessRuleDetailAiAgent.systemInstruction,
      staticGuide: BusinessRuleDetailAiAgent.staticGuide,
      prompt: prompt,
      tools: tools,
    );
  }
}
