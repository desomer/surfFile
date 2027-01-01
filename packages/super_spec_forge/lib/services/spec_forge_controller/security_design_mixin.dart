part of '../spec_forge_controller.dart';

/// Chat IA de la page « Sécurité by design ».
mixin _SpecForgeSecurityDesignMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeWorkspaceMixin,
        _SpecForgeAiCoreMixin,
        _SpecForgeProjectMixin,
        _SpecForgePortfolioAuditMixin {
  /// Vrai lorsqu'un tour de l'IA sécurité est en cours.
  bool get isSendingSecurityDesign => _isSending && _sendingSecurityDesign;

  /// Envoie un message à l'IA sécurité.
  Future<void> sendSecurityDesignMessage(
    String text, {
    bool requestsMoreQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    String Function(String)? applyFocus,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty && !requestsMoreQuestions && attachments.isEmpty) {
      return;
    }
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : requestsMoreQuestions
        ? 'Pose-moi des questions ciblées sur les volumes, les abus possibles '
              'et les droits.'
        : 'Analyse les pièces jointes et cherche des failles de conception.';
    await _runSecurityDesignTurn(
      userDisplayText: effectiveText,
      promptInput: applyFocus?.call(effectiveText) ?? effectiveText,
      attachments: attachments,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Transmet les réponses [answers] au questionnaire du message [messageId].
  Future<void> submitSecurityDesignAskUserAnswers(
    String messageId,
    Map<String, Object?> answers, {
    String Function(String)? applyFocus,
  }) => _answerSecurityDesignAskUser(
    messageId,
    answers,
    dismissed: false,
    applyFocus: applyFocus,
  );

  /// Ignore le questionnaire du message [messageId] : valeurs par défaut.
  Future<void> skipSecurityDesignAskUser(
    String messageId, {
    String Function(String)? applyFocus,
  }) => _answerSecurityDesignAskUser(
    messageId,
    null,
    dismissed: true,
    applyFocus: applyFocus,
  );

  Future<void> _answerSecurityDesignAskUser(
    String messageId,
    Map<String, Object?>? answers, {
    required bool dismissed,
    required String Function(String)? applyFocus,
  }) async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (_isSending || current == null) return;
    final messages = current.projectAudit.securityChatMessages;
    final index = messages.indexWhere((m) => m.id == messageId);
    final askUser = index < 0 ? null : messages[index].askUser;
    if (askUser == null) return;
    final values = answers ?? askUser.defaultAnswers();
    _project = current.copyWith(
      projectAudit: current.projectAudit.copyWith(
        securityChatMessages: List<SpecChatMessage>.of(messages)
          ..[index] = messages[index].copyWith(
            askUserAnswers: values,
            askUserUsedDefaults: dismissed,
            askUserDismissed: dismissed,
          ),
      ),
    );
    final summary =
        '${dismissed ? 'Valeurs par défaut retenues' : 'Réponses'} :\n'
        '${askUser.formatDisplaySummary(values, usedDefaults: dismissed)}';
    final prompt = dismissed
        ? summary
        : _buildAskUserPromptInput(summary, values);
    await _runSecurityDesignTurn(
      userDisplayText: dismissed ? 'Valeurs par défaut appliquées.' : summary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: true,
    );
  }

  /// Relance la dernière demande après une erreur.
  Future<void> retryLastSecurityDesignTurn() async {
    final last = _project?.projectAudit.securityChatMessages
        .where((m) => m.isUser)
        .lastOrNull;
    if (last == null) return;
    await _runSecurityDesignTurn(
      userDisplayText: 'Reprise après erreur…',
      promptInput: (last.promptText ?? last.text).trim(),
      attachments: last.attachments,
    );
  }

  /// Efface la conversation ; les failles enregistrées restent.
  Future<void> clearSecurityDesignChat() async {
    if (_refusePageEdit()) return;
    final current = _project;
    if (_isSending ||
        current == null ||
        current.projectAudit.securityChatMessages.isEmpty) {
      return;
    }
    _lastSentAiContexts.remove(_securityDesignContextKey);
    final next = current.copyWith(
      projectAudit: current.projectAudit.copyWith(
        securityChatMessages: const <SpecChatMessage>[],
      ),
    );
    _project = next;
    notifyListeners();
    await _persistProject(next);
  }

  SpecForgeProject _withSecurityMessage(
    SpecForgeProject project,
    SpecChatMessage message,
  ) => project.copyWith(
    projectAudit: project.projectAudit.copyWith(
      securityChatMessages: <SpecChatMessage>[
        ...project.projectAudit.securityChatMessages,
        message,
      ],
    ),
  );

  Future<void> _runSecurityDesignTurn({
    required String userDisplayText,
    required String promptInput,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) async {
    if (_refusePageEdit()) return;
    final initialProject = _project;
    if (_isSending || initialProject == null) return;

    String newId() => 'secmsg_${shortid.generate()}';
    final withUserMessage = _withSecurityMessage(
      initialProject,
      SpecChatMessage(
        id: newId(),
        isUser: true,
        text: userDisplayText,
        promptText: promptInput,
        attachments: attachments,
      ),
    );
    _project = withUserMessage;
    _isSending = true;
    _sendingSecurityDesign = true;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Recherche de failles de conception…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    /// Ajoute une réponse à l'état courant, puis enregistre.
    Future<void> reply(SpecForgeProject base, SpecChatMessage message) async {
      final next = _withSecurityMessage(base, message);
      _project = next;
      await _persistProject(next);
    }

    final toolTraces = <VibeToolTrace>[];
    try {
      var prompt = SecurityDesignAiAgent.buildTurnPrompt(
        project: withUserMessage,
        catalog: _domainCatalog,
        // La demande en cours figure déjà à la fin du prompt.
        history: initialProject.projectAudit.securityChatMessages,
        userInput: promptInput,
        questioningLevel: _questioningLevel,
        afterAskUserReply: afterAskUserReply,
        forceFollowUpQuestions: forceFollowUpQuestions,
      );
      final registry = _buildProjectReviewRegistry(
        SecurityDesignAiAgent.toolNames,
      );
      for (var attempt = 0; attempt < 2; attempt++) {
        if (_stopRequested) break;
        final parser = SpecStreamParser();
        try {
          final response = await _streamAgentResponse(
            parser: parser,
            stage: SpecForgeStage.reviewExport,
            prompt: prompt,
            attachments: attachments,
            registry: registry,
            toolTraces: toolTraces,
            patchStatus: 'Enregistrement des failles…',
            writingStatus: 'Rédaction de l’analyse…',
            systemInstructionOverride: SecurityDesignAiAgent.systemInstruction,
            staticGuideOverride: SecurityDesignAiAgent.staticGuide,
            allowedToolNames: SecurityDesignAiAgent.toolNames,
            contextScopeKey: _securityDesignContextKey,
            contextTitle: 'Architecte sécurité IA',
          );
          final base = _project;
          if (base == null) return;
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await reply(
              base,
              SpecChatMessage(
                id: newId(),
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: [
                  if (partial.isNotEmpty) partial,
                  'Analyse interrompue.',
                ].join('\n\n'),
                toolTraces: List<VibeToolTrace>.unmodifiable(toolTraces),
              ),
            );
            return;
          }
          var working = base;
          var summary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = SecurityDesignAiAgent.applyPatch(base, patch);
            working = applied.project;
            summary = applied.summary;
            if (!identical(working, base)) _pushUndo(initialProject);
          }
          await reply(
            working,
            SpecChatMessage(
              id: newId(),
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text: response.message,
              askUser: response.askUser,
              appliedPatchSummary: summary,
              toolTraces: List<VibeToolTrace>.unmodifiable(toolTraces),
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          saveError(
            '[SpecForge Sécurité IA] Tentative ${attempt + 1} : $cause',
            stack,
          );
          if (attempt == 0 &&
              (error is FormatException ||
                  error is ArgumentError ||
                  error is StateError)) {
            prompt =
                '$prompt\n\nRéponse précédente refusée ($cause). Renvoie '
                'uniquement un objet JSON valide.';
            continue;
          }
          final base = _project;
          if (base != null) {
            await reply(
              base,
              SpecChatMessage(
                id: newId(),
                isUser: false,
                usage: _consumeActiveTurnUsage(),
                text: 'Échec de l’analyse : $cause',
                failedResponse: parser.rawText.isEmpty ? null : parser.rawText,
              ),
            );
          }
          _lastError = cause;
          return;
        }
      }
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingSecurityDesign = false;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }
}
