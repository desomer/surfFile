part of '../spec_forge_controller.dart';

/// Orchestration de cas d’usage, points d’entrée Inbound et mappings Outbound avec leurs chats IA.
mixin _SpecForgeDesignOrchestrationMixin
    on
        _SpecForgeControllerBase,
        _SpecForgeAiCoreMixin,
        _SpecForgeDesignDomainsMixin {
  /// Spécification « Cas d’usage & orchestration » du domaine [domainId].
  UseCaseOrchestrationSpec useCaseOrchestrationOf(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.useCaseOrchestration ??
      UseCaseOrchestrationSpec.empty;

  /// Historique du chat IA « Cas d’usage & orchestration » du domaine [domainId].
  List<SpecChatMessage> useCaseOrchestrationChat(String domainId) =>
      useCaseOrchestrationOf(domainId).chatMessages;

  /// Vrai lorsqu'un tour IA « Cas d’usage & orchestration » est en cours pour [domainId].
  bool isSendingUseCaseOrchestration(String domainId) =>
      _isSending && _sendingUseCaseDomainId == domainId;

  /// Document « Points d’entrée entrants » du domaine [domainId].
  DomainInboundEndpoints inboundEndpointsOf(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.inboundEndpoints ??
      DomainInboundEndpoints.empty;

  /// Historique du chat IA « Points d’entrée entrants » du domaine [domainId].
  List<SpecChatMessage> inboundEndpointsChat(String domainId) =>
      inboundEndpointsOf(domainId).chatMessages;

  /// Vrai lorsqu'un tour IA « Points d’entrée entrants » est en cours pour [domainId].
  bool isSendingInboundEndpoints(String domainId) =>
      _isSending && _sendingInboundDomainId == domainId;

  /// Document « Mapping sortant » du domaine [domainId].
  DomainOutboundMappings outboundMappingsOf(String domainId) =>
      _domainCatalog.domains
          .where((d) => d.id == domainId)
          .firstOrNull
          ?.outboundMappings ??
      DomainOutboundMappings.empty;

  /// Historique du chat IA « Mapping sortant » du domaine [domainId].
  List<SpecChatMessage> outboundMappingsChat(String domainId) =>
      outboundMappingsOf(domainId).chatMessages;

  /// Vrai lorsqu'un tour IA « Mapping sortant » est en cours pour [domainId].
  bool isSendingOutboundMappings(String domainId) =>
      _isSending && _sendingOutboundDomainId == domainId;

  /// Onglet actif consulté sur la page « Cas d’usage & orchestration » de [domainId].
  UseCaseOrchestrationTab useCaseOrchestrationActiveTab(String domainId) =>
      _useCaseActiveTab[domainId] ?? UseCaseOrchestrationTab.cartography;

  /// Mémorise l'onglet actif de « Cas d’usage & orchestration » pour [domainId].
  void setUseCaseOrchestrationActiveTab(
    String domainId,
    UseCaseOrchestrationTab tab,
  ) {
    if (_useCaseActiveTab[domainId] == tab) return;
    _useCaseActiveTab[domainId] = tab;
    notifyListeners();
  }

  /// Enregistre la spécification « Cas d’usage & orchestration » du domaine [domainId].
  Future<void> updateUseCaseOrchestration(
    String domainId,
    UseCaseOrchestrationSpec spec, {
    bool recordUndo = true,
  }) {
    if (!_domainCatalog.domains.any((d) => d.id == domainId)) {
      throw StateError('Le domaine sélectionné n’existe plus.');
    }
    spec.validate();
    return updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final domain in _domainCatalog.domains)
            if (domain.id == domainId)
              domain.copyWith(useCaseOrchestration: spec)
            else
              domain,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
      recordUndo: recordUndo,
    );
  }

  Future<bool> _updateUseCaseOrchestrationChat(
    String domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) update,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final current =
        domain.useCaseOrchestration ?? UseCaseOrchestrationSpec.empty;
    await updateUseCaseOrchestration(
      domainId,
      current.copyWith(chatMessages: update(current.chatMessages)),
      recordUndo: false,
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Cas d’usage & orchestration » pour [domainId].
  Future<void> sendUseCaseOrchestrationMessage(
    String domainId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final activeTab = useCaseOrchestrationActiveTab(domainId);
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner « ${activeTab.label} ».'
              : 'Analyse les pièces jointes et complète les cas d’usage et Sagas.');
    await _runUseCaseOrchestrationTurn(
      domainId,
      userDisplayText: effectiveText,
      promptInput: applyFocus?.call(effectiveText) ?? effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Cas d’usage & orchestration ».
  Future<void> submitUseCaseOrchestrationAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final target = useCaseOrchestrationChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    final prompt = _buildAskUserPromptInput(summary, answers);
    await _runUseCaseOrchestrationTurn(
      domainId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Cas d’usage & orchestration » avec les valeurs par défaut.
  Future<void> skipUseCaseOrchestrationAskUser(
    String domainId,
    String messageId, {
    String Function(String)? applyFocus,
  }) async {
    if (_isSending) return;
    final target = useCaseOrchestrationChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    final prompt =
        'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}';
    await _runUseCaseOrchestrationTurn(
      domainId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput: applyFocus?.call(prompt) ?? prompt,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Cas d’usage & orchestration ».
  Future<void> retryLastUseCaseOrchestrationTurn(String domainId) async {
    if (_isSending) return;
    final lastUser = useCaseOrchestrationChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et complète les cas d’usage et Sagas.',
      ),
    );
    await _runUseCaseOrchestrationTurn(
      domainId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Cas d’usage & orchestration » d'un domaine.
  Future<void> clearUseCaseOrchestrationChat(String domainId) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_useCaseContextKey(domainId));
    await _updateUseCaseOrchestrationChat(domainId, (_) => const []);
  }

  Future<void> _runUseCaseOrchestrationTurn(
    String domainId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt(FunctionalDomain domain, {required bool afterReply}) =>
        UseCaseOrchestrationAiAgent.buildTurnPrompt(
          domain: domain,
          catalog: _domainCatalog,
          activeTab: useCaseOrchestrationActiveTab(domainId),
          history:
              domain.useCaseOrchestration?.chatMessages ??
              const <SpecChatMessage>[],
          userInput: promptInput,
          modelPreferences: _modelPreferences,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
          adrCatalog: _adrCatalog,
        );

    var currentPrompt = buildPrompt(
      initialDomain,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'ucmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateUseCaseOrchestrationChat(domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? UseCaseOrchestrationAiAgent.toolNames
        : UseCaseOrchestrationAiAgent.workspaceToolNames;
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
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingUseCaseDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Conception des Use Cases & Sagas (${initialDomain.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateUseCaseOrchestrationChat(
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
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
            patchStatus: 'Mise à jour des Use Cases & Sagas…',
            systemInstructionOverride:
                UseCaseOrchestrationAiAgent.systemInstruction,
            staticGuideOverride: UseCaseOrchestrationAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _useCaseContextKey(domainId),
            contextTitle: 'Architecte Use Cases · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'ucmsg_${shortid.generate()}',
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

          final currentDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (currentDomain == null) return;
          var nextSpec =
              currentDomain.useCaseOrchestration ??
              UseCaseOrchestrationSpec.empty;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final previousUseCaseIds = {
              for (final u in nextSpec.useCases) u.id,
            };
            final previousSagaIds = {for (final s in nextSpec.sagas) s.id};
            final applied = UseCaseOrchestrationAiAgent.applyPatch(
              nextSpec,
              patch,
            );
            var patchedSpec = applied.spec;
            final activeServiceId = activeDesignBackendServiceIdFor(domainId);
            if (activeServiceId != null) {
              patchedSpec = patchedSpec.copyWith(
                useCases: [
                  for (final u in patchedSpec.useCases)
                    if (!previousUseCaseIds.contains(u.id) &&
                        u.serviceId == null)
                      u.copyWith(serviceId: activeServiceId)
                    else
                      u,
                ],
                sagas: [
                  for (final s in patchedSpec.sagas)
                    if (!previousSagaIds.contains(s.id) && s.serviceId == null)
                      s.copyWith(serviceId: activeServiceId)
                    else
                      s,
                ],
              );
            }
            nextSpec = patchedSpec;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'ucmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateUseCaseOrchestration(
            domainId,
            nextSpec.copyWith(
              chatMessages: [...nextSpec.chatMessages, assistantMessage],
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge UseCase Orchestration IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestDomain.name,
                  name: latestDomain.name,
                  id: 'uc_retry_$domainId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                afterReply: afterAskUserReply,
              ),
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
              id: 'ucmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Cas d’usage & orchestration '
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
      });
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingUseCaseDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Set<String> _inboundExternalTypesFor(FunctionalDomain domain) {
    final types = <String>{};
    final contracts = domain.contracts;
    if (contracts != null) {
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          types.add(DomainContracts.technicalNameOf(entry));
          types.add(entry.name);
        }
      }
    }
    for (final vo in _domainCatalog.resolvedValueObjectsForDomain(domain.id)) {
      types.add(vo.spec.technicalName);
    }
    return types;
  }

  Future<bool> _updateInboundEndpointsChat(
    String domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> current) transform,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final current = domain.inboundEndpoints ?? DomainInboundEndpoints.empty;
    await updateDomainInboundEndpoints(
      domainId,
      current.withChatMessages(transform(current.chatMessages)),
      recordUndo: false,
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Points d’entrée entrants » pour [domainId].
  Future<void> sendInboundEndpointsMessage(
    String domainId,
    String text, {
    String? focusedEndpointId,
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
              ? 'Pose-moi des questions complémentaires pour affiner la conception des routes API.'
              : 'Analyse les pièces jointes et propose ou complète les routes API.');
    await _runInboundEndpointsTurn(
      domainId,
      focusedEndpointId: focusedEndpointId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Points d’entrée entrants ».
  Future<void> submitInboundEndpointsAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    String? focusedEndpointId,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = inboundEndpointsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runInboundEndpointsTurn(
      domainId,
      focusedEndpointId: focusedEndpointId,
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

  /// Ignore un questionnaire du chat « Points d’entrée entrants » avec les valeurs par défaut.
  Future<void> skipInboundEndpointsAskUser(
    String domainId,
    String messageId, {
    String? focusedEndpointId,
  }) async {
    if (_isSending) return;
    final target = inboundEndpointsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runInboundEndpointsTurn(
      domainId,
      focusedEndpointId: focusedEndpointId,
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

  /// Relance le dernier tour en erreur du chat « Points d’entrée entrants ».
  Future<void> retryLastInboundEndpointsTurn(
    String domainId, {
    String? focusedEndpointId,
  }) async {
    if (_isSending) return;
    final lastUser = inboundEndpointsChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et propose les routes API.',
      ),
    );
    await _runInboundEndpointsTurn(
      domainId,
      focusedEndpointId: focusedEndpointId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Points d’entrée entrants » d'un domaine.
  Future<void> clearInboundEndpointsChat(String domainId) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_inboundContextKey(domainId));
    await _updateInboundEndpointsChat(domainId, (_) => const []);
  }

  Future<void> _runInboundEndpointsTurn(
    String domainId, {
    String? focusedEndpointId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt(FunctionalDomain domain, {required bool afterReply}) =>
        InboundEndpointsAiAgent.buildTurnPrompt(
          domain: domain,
          catalog: _domainCatalog,
          history:
              domain.inboundEndpoints?.chatMessages ??
              const <SpecChatMessage>[],
          userInput: promptInput,
          modelPreferences: _modelPreferences,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedEndpointId: focusedEndpointId,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
          adrCatalog: _adrCatalog,
        );

    var currentPrompt = buildPrompt(
      initialDomain,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'inbmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateInboundEndpointsChat(domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? InboundEndpointsAiAgent.toolNames
        : InboundEndpointsAiAgent.workspaceToolNames;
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
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingInboundDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Conception des routes API entrantes (${initialDomain.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateInboundEndpointsChat(
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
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
            patchStatus: 'Mise à jour des routes API entrantes…',
            systemInstructionOverride:
                InboundEndpointsAiAgent.systemInstruction,
            staticGuideOverride: InboundEndpointsAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _inboundContextKey(domainId),
            contextTitle: 'Architecte API · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'inbmsg_${shortid.generate()}',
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

          final currentDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (currentDomain == null) return;
          var nextDoc =
              currentDomain.inboundEndpoints ?? DomainInboundEndpoints.empty;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final previousEndpointIds = {
              for (final ep in nextDoc.endpoints) ep.id,
            };
            final applied = InboundEndpointsAiAgent.applyPatch(
              nextDoc,
              patch,
              domain: currentDomain,
              catalog: _domainCatalog,
              activeProject: _project,
              externalTypes: _inboundExternalTypesFor(currentDomain),
            );
            var patchedDoc = applied.document;
            final activeServiceId = activeDesignBackendServiceIdFor(domainId);
            if (activeServiceId != null) {
              for (final ep in patchedDoc.endpoints) {
                if (!previousEndpointIds.contains(ep.id)) {
                  final existingDetail = patchedDoc.detailsFor(ep.id);
                  if (existingDetail.serviceId == null) {
                    patchedDoc = patchedDoc.withDetails(
                      ep.id,
                      existingDetail.copyWith(serviceId: activeServiceId),
                    );
                  }
                }
              }
            }
            nextDoc = patchedDoc;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'inbmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainInboundEndpoints(
            domainId,
            nextDoc.withChatMessages([
              ...nextDoc.chatMessages,
              assistantMessage,
            ]),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Inbound Endpoints IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestDomain.name,
                  name: latestDomain.name,
                  id: 'inb_retry_$domainId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                afterReply: afterAskUserReply,
              ),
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
              id: 'inbmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Points d’entrée entrants '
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
      });
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingInboundDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<bool> _updateOutboundMappingsChat(
    String domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> current) transform,
  ) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final current = domain.outboundMappings ?? DomainOutboundMappings.empty;
    await updateDomainOutboundMappings(
      domainId,
      current.withChatMessages(transform(current.chatMessages)),
      recordUndo: false,
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Mapping sortant » pour [domainId].
  Future<void> sendOutboundMappingsMessage(
    String domainId,
    String text, {
    String? focusedCallId,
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
              ? 'Pose-moi des questions complémentaires pour affiner les appels externes et le mapping Modèle ↔ API.'
              : 'Analyse les pièces jointes et propose les appels d’API externes et leur mapping ACL.');
    await _runOutboundMappingsTurn(
      domainId,
      focusedCallId: focusedCallId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Mapping sortant ».
  Future<void> submitOutboundMappingsAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    String? focusedCallId,
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = outboundMappingsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runOutboundMappingsTurn(
      domainId,
      focusedCallId: focusedCallId,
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

  /// Ignore un questionnaire du chat « Mapping sortant » avec les valeurs par défaut.
  Future<void> skipOutboundMappingsAskUser(
    String domainId,
    String messageId, {
    String? focusedCallId,
  }) async {
    if (_isSending) return;
    final target = outboundMappingsChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runOutboundMappingsTurn(
      domainId,
      focusedCallId: focusedCallId,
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

  /// Relance le dernier tour en erreur du chat « Mapping sortant ».
  Future<void> retryLastOutboundMappingsTurn(
    String domainId, {
    String? focusedCallId,
  }) async {
    if (_isSending) return;
    final lastUser = outboundMappingsChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et propose les appels externes et leurs mappings.',
      ),
    );
    await _runOutboundMappingsTurn(
      domainId,
      focusedCallId: focusedCallId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Mapping sortant » d'un domaine.
  Future<void> clearOutboundMappingsChat(String domainId) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_outboundContextKey(domainId));
    await _updateOutboundMappingsChat(domainId, (_) => const []);
  }

  Future<void> _runOutboundMappingsTurn(
    String domainId, {
    String? focusedCallId,
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    final initialDomain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (initialDomain == null) return;

    String buildPrompt(FunctionalDomain domain, {required bool afterReply}) =>
        OutboundMappingsAiAgent.buildTurnPrompt(
          domain: domain,
          catalog: _domainCatalog,
          history:
              domain.outboundMappings?.chatMessages ??
              const <SpecChatMessage>[],
          userInput: promptInput,
          modelPreferences: _modelPreferences,
          questioningLevel: _questioningLevel,
          afterAskUserReply: afterReply,
          focusedCallId: focusedCallId,
          forceFollowUpQuestions: forceFollowUpQuestions,
          activeProject: _project,
          companyGlossary: _companyGlossary,
          adrCatalog: _adrCatalog,
        );

    var currentPrompt = buildPrompt(
      initialDomain,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'outmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateOutboundMappingsChat(domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? OutboundMappingsAiAgent.toolNames
        : OutboundMappingsAiAgent.workspaceToolNames;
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
          toolNames: activeTools,
        );

    _isSending = true;
    _sendingOutboundDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Conception des mappings sortants & ACL (${initialDomain.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateOutboundMappingsChat(
        domainId,
        (chat) => [
          for (final message in chat)
            if (message.id == answered?.id) answered! else message,
          userMessage,
        ],
      );
      if (!started) return;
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
            patchStatus: 'Mise à jour des appels externes & mappings ACL…',
            systemInstructionOverride:
                OutboundMappingsAiAgent.systemInstruction,
            staticGuideOverride: OutboundMappingsAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _outboundContextKey(domainId),
            contextTitle: 'Architecte Outbound & ACL · ${initialDomain.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'outmsg_${shortid.generate()}',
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

          final currentDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (currentDomain == null) return;
          var nextDoc =
              currentDomain.outboundMappings ?? DomainOutboundMappings.empty;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final previousCallIds = {for (final c in nextDoc.calls) c.id};
            final applied = OutboundMappingsAiAgent.applyPatch(
              nextDoc,
              patch,
              domain: currentDomain,
              catalog: _domainCatalog,
              activeProject: _project,
              externalTypes: _inboundExternalTypesFor(currentDomain),
            );
            var patchedDoc = applied.document;
            final activeServiceId = activeDesignBackendServiceIdFor(domainId);
            if (activeServiceId != null) {
              for (final call in patchedDoc.calls) {
                if (!previousCallIds.contains(call.id)) {
                  final existingDetail = patchedDoc.detailsFor(call.id);
                  if (existingDetail.serviceId == null) {
                    patchedDoc = patchedDoc.withDetails(
                      call.id,
                      existingDetail.copyWith(serviceId: activeServiceId),
                    );
                  }
                }
              }
            }
            nextDoc = patchedDoc;
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'outmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainOutboundMappings(
            domainId,
            nextDoc.withChatMessages([
              ...nextDoc.chatMessages,
              assistantMessage,
            ]),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Outbound Mappings IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestDomain.name,
                  name: latestDomain.name,
                  id: 'out_retry_$domainId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                afterReply: afterAskUserReply,
              ),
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
              id: 'outmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Mapping sortant '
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
      });
    } finally {
      _activeStreamSubscription = null;
      _activeStreamCompleter = null;
      _stopRequested = false;
      _activeTurnUsage = null;
      _isSending = false;
      _sendingOutboundDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }
}
