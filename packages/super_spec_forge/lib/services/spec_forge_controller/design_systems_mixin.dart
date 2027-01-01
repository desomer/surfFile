part of '../spec_forge_controller.dart';

String _systemCapabilitiesKey(String domainId, String serviceId) =>
    '$domainId:$serviceId';

String _systemCapabilitiesContextKey(String domainId, String serviceId) =>
    'systemCapabilities:$domainId:$serviceId';

/// Systèmes & services applicatifs et capacités systèmes avec découverte et chats IA.
mixin _SpecForgeDesignSystemsMixin
    on _SpecForgeControllerBase, _SpecForgeAiCoreMixin {
  /// Historique du chat IA « Systèmes & Services » du domaine [domainId]
  /// (ou du mode « Tous les domaines » pour [SystemsServicesAiAgent.allDomainsScopeId]).
  List<SpecChatMessage> systemsServicesChat(String domainId) {
    if (domainId == SystemsServicesAiAgent.allDomainsScopeId) {
      return _allDomainsSystemsServicesChat;
    }
    return _domainCatalog.domains
            .where((d) => d.id == domainId)
            .firstOrNull
            ?.systemsServicesChat ??
        const <SpecChatMessage>[];
  }

  /// Vrai lorsqu'un tour IA « Systèmes & Services » est en cours pour [domainId].
  bool isSendingSystemsServices(String domainId) =>
      _isSending && _sendingSystemsServicesDomainId == domainId;

  /// Historique du chat IA « Capabilities » d'un système [serviceId] dans [domainId].
  List<SpecChatMessage> systemCapabilitiesChat(
    String domainId,
    String serviceId,
  ) =>
      _domainCatalog.microservices
          .where((s) => s.domainId == domainId && s.id == serviceId)
          .firstOrNull
          ?.capabilitiesChat ??
      const <SpecChatMessage>[];

  /// Vrai lorsqu'un tour IA « Capabilities » est en cours pour [domainId]/[serviceId].
  bool isSendingSystemCapabilities(String domainId, String serviceId) =>
      _isSending &&
      _sendingSystemCapabilitiesKey ==
          _systemCapabilitiesKey(domainId, serviceId);

  /// Filtres de catégories actifs (multi-sélection, vide = toutes) sur la page
  /// « Systèmes & Services » de [domainId].
  Set<DomainSystemKind> systemsServicesActiveFilters(String domainId) =>
      Set<DomainSystemKind>.unmodifiable(
        _systemsServicesActiveFilters[domainId] ?? const <DomainSystemKind>{},
      );

  /// Filtre unique actif (ou `null` si vide ou multiple) sur « Systèmes & Services ».
  DomainSystemKind? systemsServicesActiveFilter(String domainId) {
    final active = _systemsServicesActiveFilters[domainId];
    if (active == null || active.length != 1) return null;
    return active.first;
  }

  /// Mémorise l'ensemble des catégories filtrées de « Systèmes & Services » pour [domainId].
  void setSystemsServicesActiveFilters(
    String domainId,
    Set<DomainSystemKind> filterKinds,
  ) {
    final normalized =
        filterKinds.isEmpty ||
            filterKinds.length >= DomainSystemKind.values.length
        ? const <DomainSystemKind>{}
        : Set<DomainSystemKind>.unmodifiable(filterKinds);
    final current =
        _systemsServicesActiveFilters[domainId] ?? const <DomainSystemKind>{};
    if (setEquals(current, normalized)) return;
    if (normalized.isEmpty) {
      _systemsServicesActiveFilters.remove(domainId);
    } else {
      _systemsServicesActiveFilters[domainId] = normalized;
    }
    notifyListeners();
  }

  /// Bascule une catégorie individuelle dans le multi-filtre « Systèmes & Services ».
  void toggleSystemsServicesFilter(String domainId, DomainSystemKind kind) {
    final next = Set<DomainSystemKind>.of(
      _systemsServicesActiveFilters[domainId] ?? const <DomainSystemKind>{},
    );
    if (!next.add(kind)) {
      next.remove(kind);
    }
    setSystemsServicesActiveFilters(domainId, next);
  }

  /// Bascule toute une famille [DomainSystemFamily] dans le multi-filtre « Systèmes & Services ».
  void toggleSystemsServicesFamilyFilter(
    String domainId,
    DomainSystemFamily family,
  ) {
    final familyKinds = family.kinds;
    final next = Set<DomainSystemKind>.of(
      _systemsServicesActiveFilters[domainId] ?? const <DomainSystemKind>{},
    );
    final allSelected = familyKinds.every(next.contains);
    if (allSelected) {
      next.removeAll(familyKinds);
    } else {
      next.addAll(familyKinds);
    }
    setSystemsServicesActiveFilters(domainId, next);
  }

  /// Mémorise un filtre de catégorie unique (ou `null` pour tout afficher) pour [domainId].
  void setSystemsServicesActiveFilter(
    String domainId,
    DomainSystemKind? filterKind,
  ) {
    setSystemsServicesActiveFilters(
      domainId,
      filterKind == null
          ? const <DomainSystemKind>{}
          : <DomainSystemKind>{filterKind},
    );
  }

  Future<bool> _updateSystemsServicesChat(
    String domainId,
    List<SpecChatMessage> Function(List<SpecChatMessage> chat) update,
  ) async {
    if (domainId == SystemsServicesAiAgent.allDomainsScopeId) {
      _allDomainsSystemsServicesChat = List<SpecChatMessage>.unmodifiable(
        update(_allDomainsSystemsServicesChat),
      );
      notifyListeners();
      return true;
    }
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    if (domain == null) return false;
    final nextMessages = update(domain.systemsServicesChat);
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        domains: [
          for (final item in _domainCatalog.domains)
            if (item.id == domainId)
              item.copyWith(systemsServicesChat: nextMessages)
            else
              item,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
      recordUndo: false,
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Systèmes & Services » pour [domainId]
  /// (ou [SystemsServicesAiAgent.allDomainsScopeId] pour tous les domaines).
  Future<void> sendSystemsServicesMessage(
    String domainId,
    String text, {
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    bool requestsMoreQuestions = false,
    List<String> focusedServiceIds = const <String>[],
  }) async {
    if (_isSending) return;
    final trimmed = text.trim();
    if (trimmed.isEmpty && attachments.isEmpty && !requestsMoreQuestions) {
      return;
    }
    final filterKinds = systemsServicesActiveFilters(domainId);
    final filterFocusText = filterKinds.isEmpty
        ? 'applicatifs'
        : filterKinds.map((k) => k.pluralLabel.toLowerCase()).join(', ');
    final effectiveText = trimmed.isNotEmpty
        ? trimmed
        : (requestsMoreQuestions
              ? 'Pose-moi des questions complémentaires pour affiner les $filterFocusText.'
              : 'Analyse les pièces jointes et complète les applicatifs.');
    await _runSystemsServicesTurn(
      domainId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      focusedServiceIds: focusedServiceIds,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Systèmes & Services ».
  Future<void> submitSystemsServicesAskUserAnswers(
    String domainId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
    List<String> focusedServiceIds = const <String>[],
  }) async {
    if (_isSending) return;
    final target = systemsServicesChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runSystemsServicesTurn(
      domainId,
      userDisplayText: askMore
          ? '$summary\n(+ questions complémentaires demandées)'
          : summary,
      promptInput: _buildAskUserPromptInput(summary, answers),
      focusedServiceIds: focusedServiceIds,
      afterAskUserReply: !askMore,
      forceFollowUpQuestions: askMore,
      answered: target.copyWith(
        askUserAnswers: answers,
        askUserUsedDefaults: usedDefaults,
        askUserRequestedMore: askMore,
      ),
    );
  }

  /// Ignore un questionnaire du chat « Systèmes & Services » avec les valeurs par défaut.
  Future<void> skipSystemsServicesAskUser(
    String domainId,
    String messageId, {
    List<String> focusedServiceIds = const <String>[],
  }) async {
    if (_isSending) return;
    final target = systemsServicesChat(domainId)
        .where((m) => m.id == messageId)
        .firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runSystemsServicesTurn(
      domainId,
      userDisplayText: 'Valeurs par défaut appliquées.',
      promptInput:
          'Valeurs par défaut retenues :\n${askUser.formatDisplaySummary(defaults, usedDefaults: true)}',
      focusedServiceIds: focusedServiceIds,
      afterAskUserReply: true,
      answered: target.copyWith(
        askUserAnswers: defaults,
        askUserUsedDefaults: true,
        askUserDismissed: true,
      ),
    );
  }

  /// Relance le dernier tour en erreur du chat « Systèmes & Services ».
  Future<void> retryLastSystemsServicesTurn(
    String domainId, {
    List<String> focusedServiceIds = const <String>[],
  }) async {
    if (_isSending) return;
    final lastUser = systemsServicesChat(domainId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et complète la cartographie Applicatifs.',
      ),
    );
    await _runSystemsServicesTurn(
      domainId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      focusedServiceIds: focusedServiceIds,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Systèmes & Services » d'un domaine.
  Future<void> clearSystemsServicesChat(String domainId) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(_systemsServicesContextKey(domainId));
    await _updateSystemsServicesChat(domainId, (_) => const []);
  }

  Future<void> _runSystemsServicesTurn(
    String domainId, {
    required String userDisplayText,
    required String promptInput,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    List<String> focusedServiceIds = const <String>[],
    SpecChatMessage? answered,
  }) async {
    if (_refusePageEdit()) return;
    final isAllDomains = domainId == SystemsServicesAiAgent.allDomainsScopeId;
    final FunctionalDomain? initialDomain = isAllDomains
        ? null
        : _domainCatalog.domains.where((d) => d.id == domainId).firstOrNull;
    if (!isAllDomains && initialDomain == null) return;
    final scopeDisplayName = initialDomain?.name ?? 'Tous les domaines';

    String buildPrompt(
      FunctionalDomain? domain, {
      required bool afterReply,
    }) => SystemsServicesAiAgent.buildTurnPrompt(
      domain: domain,
      catalog: _domainCatalog,
      activeFilterKinds: systemsServicesActiveFilters(domainId),
      focusedServiceIds: focusedServiceIds,
      history: systemsServicesChat(domainId),
      userInput: promptInput,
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
      id: 'sysmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateSystemsServicesChat(domainId, (chat) => [...chat, message]);

    final activeProject = _project;
    final activeTools = activeProject != null
        ? SystemsServicesAiAgent.toolNames
        : SystemsServicesAiAgent.workspaceToolNames;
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
    _sendingSystemsServicesDomainId = domainId;
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus = 'Cartographie Applicatifs ($scopeDisplayName)…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateSystemsServicesChat(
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
            patchStatus: 'Mise à jour des Applicatifs…',
            systemInstructionOverride: SystemsServicesAiAgent.systemInstruction,
            staticGuideOverride: SystemsServicesAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _systemsServicesContextKey(domainId),
            contextTitle: 'Architecte Urbaniste · $scopeDisplayName',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'sysmsg_${shortid.generate()}',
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

          final FunctionalDomain? currentDomain = isAllDomains
              ? null
              : _domainCatalog.domains
                    .where((d) => d.id == domainId)
                    .firstOrNull;
          if (!isAllDomains && currentDomain == null) return;
          var nextCatalog = _domainCatalog;
          final catalogBeforePatch = nextCatalog;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = SystemsServicesAiAgent.applyPatch(
              nextCatalog,
              domainId: isAllDomains ? null : domainId,
              patch: patch,
            );
            nextCatalog = ContextMapModerationTracker.recordCatalogChanges(
              before: catalogBeforePatch,
              after: applied.catalog,
              origin: ReverseSpecModerationOrigin.ai,
              sourceContext: 'IA · Applicatifs ($scopeDisplayName)',
              assessment: ReverseSpecAssessment.inferred,
            );
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'sysmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          if (isAllDomains) {
            if (nextCatalog != _domainCatalog) {
              await updateDomainCatalog(nextCatalog);
            }
            await append(assistantMessage);
          } else {
            await updateDomainCatalog(
              nextCatalog.copyWith(
                domains: [
                  for (final item in nextCatalog.domains)
                    if (item.id == domainId)
                      item.copyWith(
                        systemsServicesChat: [
                          ...item.systemsServicesChat,
                          assistantMessage,
                        ],
                      )
                    else
                      item,
                ],
                updatedAt: DateTime.now().toUtc(),
              ),
            );
          }
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Applicatifs IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final FunctionalDomain? latestDomain = isAllDomains
              ? null
              : _domainCatalog.domains
                    .where((d) => d.id == domainId)
                    .firstOrNull;
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError &&
              (isAllDomains || latestDomain != null)) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestDomain?.name ?? scopeDisplayName,
                  name: latestDomain?.name ?? scopeDisplayName,
                  id: 'sys_retry_$domainId',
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
              id: 'sysmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Applicatifs '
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
      _sendingSystemsServicesDomainId = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  Future<bool> _updateSystemCapabilitiesChat(
    String domainId,
    String serviceId,
    List<SpecChatMessage> Function(List<SpecChatMessage> current) update,
  ) async {
    final service = _domainCatalog.microservices
        .where((s) => s.domainId == domainId && s.id == serviceId)
        .firstOrNull;
    if (service == null) return false;
    final nextMessages = update(service.capabilitiesChat);
    await updateDomainCatalog(
      _domainCatalog.copyWith(
        microservices: [
          for (final item in _domainCatalog.microservices)
            if (item.id == serviceId && item.domainId == domainId)
              item.copyWith(capabilitiesChat: nextMessages)
            else
              item,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
      recordUndo: false,
    );
    return true;
  }

  /// Envoie un message à l'agent IA « Capabilities & Sous-capabilities » pour
  /// le système [serviceId] du domaine [domainId].
  Future<void> sendSystemCapabilitiesMessage(
    String domainId,
    String serviceId,
    String text, {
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
              ? 'Pose-moi des questions complémentaires pour affiner les capabilities et sous-capabilities de ce système.'
              : 'Analyse les pièces jointes et complète les capabilities et sous-capabilities de ce système.');
    await _runSystemCapabilitiesTurn(
      domainId,
      serviceId,
      userDisplayText: effectiveText,
      promptInput: effectiveText,
      attachments: attachments,
      afterAskUserReply: false,
      forceFollowUpQuestions: requestsMoreQuestions,
    );
  }

  /// Soumet les réponses d'un questionnaire du chat « Capabilities ».
  Future<void> submitSystemCapabilitiesAskUserAnswers(
    String domainId,
    String serviceId,
    String messageId,
    Map<String, Object?> answers, {
    bool usedDefaults = false,
    bool askMore = false,
  }) async {
    if (_isSending) return;
    final target = systemCapabilitiesChat(
      domainId,
      serviceId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final summary =
        'Réponses enregistrées :\n${askUser.formatDisplaySummary(answers, usedDefaults: usedDefaults)}';
    await _runSystemCapabilitiesTurn(
      domainId,
      serviceId,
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

  /// Ignore un questionnaire du chat « Capabilities » avec les valeurs par défaut.
  Future<void> skipSystemCapabilitiesAskUser(
    String domainId,
    String serviceId,
    String messageId,
  ) async {
    if (_isSending) return;
    final target = systemCapabilitiesChat(
      domainId,
      serviceId,
    ).where((m) => m.id == messageId).firstOrNull;
    final askUser = target?.askUser;
    if (target == null || askUser == null) return;
    final defaults = askUser.defaultAnswers();
    await _runSystemCapabilitiesTurn(
      domainId,
      serviceId,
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

  /// Relance le dernier tour en erreur du chat « Capabilities ».
  Future<void> retryLastSystemCapabilitiesTurn(
    String domainId,
    String serviceId,
  ) async {
    if (_isSending) return;
    final lastUser = systemCapabilitiesChat(domainId, serviceId).lastWhere(
      (m) => m.isUser,
      orElse: () => SpecChatMessage(
        id: '',
        isUser: true,
        text: 'La tentative précédente a échoué. Corrige le format JSON et complète les capabilities et sous-capabilities.',
      ),
    );
    await _runSystemCapabilitiesTurn(
      domainId,
      serviceId,
      userDisplayText: 'Reprise de la génération suite à erreur…',
      promptInput:
          '${(lastUser.promptText ?? lastUser.text).trim()}\n\nNOTE DE REPRISE : corrige l’erreur précédente et renvoie strictement un JSON valide.',
      attachments: lastUser.attachments,
      afterAskUserReply: false,
    );
  }

  /// Efface l'historique du chat IA « Capabilities » pour [serviceId].
  Future<void> clearSystemCapabilitiesChat(
    String domainId,
    String serviceId,
  ) async {
    if (_refusePageEdit()) return;
    if (_isSending) return;
    _lastSentAiContexts.remove(
      _systemCapabilitiesContextKey(domainId, serviceId),
    );
    await _updateSystemCapabilitiesChat(domainId, serviceId, (_) => const []);
  }

  Future<void> _runSystemCapabilitiesTurn(
    String domainId,
    String serviceId, {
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
    final initialService = _domainCatalog.microservices
        .where((s) => s.domainId == domainId && s.id == serviceId)
        .firstOrNull;
    if (initialDomain == null || initialService == null) return;

    List<SpecForgeProject> workspaceProjects;
    try {
      workspaceProjects = await loadAllWorkspaceProjects();
    } on Object {
      workspaceProjects = cachedWorkspaceProjects;
    }

    String buildPrompt(
      FunctionalDomain domain,
      Microservice service, {
      required bool afterReply,
    }) => SystemCapabilitiesAiAgent.buildTurnPrompt(
      domain: domain,
      service: service,
      catalog: _domainCatalog,
      history: service.capabilitiesChat,
      userInput: promptInput,
      questioningLevel: _questioningLevel,
      afterAskUserReply: afterReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      activeProject: _project,
      workspaceProjects: workspaceProjects,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );

    var currentPrompt = buildPrompt(
      initialDomain,
      initialService,
      afterReply: afterAskUserReply,
    );
    final userMessage = SpecChatMessage(
      id: 'capmsg_${shortid.generate()}',
      isUser: true,
      text: userDisplayText,
      promptText: promptInput,
      attachments: attachments,
      requestsMoreQuestions: forceFollowUpQuestions,
    );
    final turnToolTraces = <VibeToolTrace>[];
    final priorCauses = <String>[];
    Future<bool> append(SpecChatMessage message) =>
        _updateSystemCapabilitiesChat(
          domainId,
          serviceId,
          (chat) => [...chat, message],
        );

    final activeProject = _project;
    final activeTools = activeProject != null
        ? SystemCapabilitiesAiAgent.toolNames
        : SystemCapabilitiesAiAgent.workspaceToolNames;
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
    _sendingSystemCapabilitiesKey = _systemCapabilitiesKey(domainId, serviceId);
    _stopRequested = false;
    _activeTurnUsage = null;
    _sendingStage = null;
    _streamingMessage = null;
    _streamingStatus =
        'Cartographie des capabilities (${initialService.name})…';
    _streamingToolTraces = const <VibeToolTrace>[];
    _lastError = null;
    notifyListeners();

    try {
      await _runDomainCatalogUndoBatch(() async {
      final started = await _updateSystemCapabilitiesChat(
        domainId,
        serviceId,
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
            patchStatus: 'Mise à jour des capabilities…',
            systemInstructionOverride:
                SystemCapabilitiesAiAgent.systemInstruction,
            staticGuideOverride: SystemCapabilitiesAiAgent.staticGuide,
            allowedToolNames: activeTools,
            contextScopeKey: _systemCapabilitiesContextKey(domainId, serviceId),
            contextTitle: 'Architecte Capacitaire · ${initialService.name}',
          );
          final traces = List<VibeToolTrace>.unmodifiable(turnToolTraces);
          if (response == null) {
            final partial = parser.snapshot().message?.trim() ?? '';
            await append(
              SpecChatMessage(
                id: 'capmsg_${shortid.generate()}',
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

          var nextCatalog = _domainCatalog;
          final catalogBeforePatch = nextCatalog;
          var patchSummary = '';
          final patch = response.specPatch;
          if (patch != null && patch.isNotEmpty) {
            final applied = SystemCapabilitiesAiAgent.applyPatch(
              nextCatalog,
              domainId: domainId,
              serviceId: serviceId,
              patch: patch,
              activeProject: _project,
              workspaceProjects: workspaceProjects,
            );
            nextCatalog = ContextMapModerationTracker.recordCatalogChanges(
              before: catalogBeforePatch,
              after: applied.catalog,
              origin: ReverseSpecModerationOrigin.ai,
              sourceContext: 'IA · Fonctions applicatives',
              assessment: ReverseSpecAssessment.inferred,
            );
            patchSummary = applied.summary;
          }
          final assistantMessage = SpecChatMessage(
            id: 'capmsg_${shortid.generate()}',
            isUser: false,
            usage: _consumeActiveTurnUsage(),
            text: response.message,
            toolTraces: traces,
            askUser: response.askUser,
            appliedPatchSummary: patchSummary,
          );
          await updateDomainCatalog(
            nextCatalog.copyWith(
              microservices: [
                for (final item in nextCatalog.microservices)
                  if (item.id == serviceId && item.domainId == domainId)
                    item.copyWith(
                      capabilitiesChat: [
                        ...item.capabilitiesChat,
                        assistantMessage,
                      ],
                    )
                  else
                    item,
              ],
              updatedAt: DateTime.now().toUtc(),
            ),
          );
          return;
        } catch (error, stack) {
          final cause = _describeErrorCause(error);
          priorCauses.add(
            'Tentative ${attempt + 1} (${error.runtimeType}) : $cause',
          );
          saveError(
            '[SpecForge Capabilities IA] Tentative ${attempt + 1}/${SpecForgeController.maxRecoveryAttempts} : $cause',
            stack,
          );
          final isValidationError =
              error is FormatException ||
              error is ArgumentError ||
              error is StateError;
          final latestDomain = _domainCatalog.domains
              .where((d) => d.id == domainId)
              .firstOrNull;
          final latestService = _domainCatalog.microservices
              .where((s) => s.domainId == domainId && s.id == serviceId)
              .firstOrNull;
          if (attempt < SpecForgeController.maxRecoveryAttempts - 1 &&
              isValidationError &&
              latestDomain != null &&
              latestService != null) {
            final retryProject =
                _project ??
                SpecForgeProject.fromIdea(
                  idea: latestService.name,
                  name: latestService.name,
                  id: 'cap_retry_$serviceId',
                );
            currentPrompt = SpecDeltaRecovery.buildDeltaRetryPrompt(
              refreshedTurnPrompt: buildPrompt(
                latestDomain,
                latestService,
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
              id: 'capmsg_${shortid.generate()}',
              isUser: false,
              usage: _consumeActiveTurnUsage(),
              text:
                  'Erreur lors de l’appel à l’assistant Capabilities '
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
      _sendingSystemCapabilitiesKey = null;
      _sendingStage = null;
      _streamingMessage = null;
      _streamingStatus = '';
      _streamingToolTraces = const <VibeToolTrace>[];
      notifyListeners();
    }
  }

  /// Interroge l'IA pour proposer des Capabilities et/ou Sous-capabilities
  /// sélectionnables sans modifier le catalogue tant que l'utilisateur n'a pas validé.
  Future<CapabilityDiscoveryResult> discoverSystemCapabilitiesProposals(
    String domainId,
    String serviceId, {
    String? parentCapabilityId,
    String? userGuidance,
    ValueChanged<String>? onStatus,
  }) async {
    final domain = _domainCatalog.domains
        .where((d) => d.id == domainId)
        .firstOrNull;
    final service = _domainCatalog.microservices
        .where((s) => s.domainId == domainId && s.id == serviceId)
        .firstOrNull;
    if (domain == null || service == null) {
      throw const FormatException('Domaine ou système introuvable.');
    }
    final parentCap = parentCapabilityId == null
        ? null
        : service.capabilities
              .where((c) => c.id == parentCapabilityId)
              .firstOrNull;

    List<SpecForgeProject> workspaceProjects;
    try {
      workspaceProjects = await loadAllWorkspaceProjects();
    } on Object {
      workspaceProjects = cachedWorkspaceProjects;
    }

    final prompt = SystemCapabilitiesAiAgent.buildDiscoveryPrompt(
      domain: domain,
      service: service,
      catalog: _domainCatalog,
      parentCapability: parentCap,
      userGuidance: userGuidance,
      activeProject: _project,
      workspaceProjects: workspaceProjects,
      companyGlossary: _companyGlossary,
      adrCatalog: _adrCatalog,
    );

    onStatus?.call(
      parentCap == null
          ? 'Analyse de « ${service.name} » et proposition de capabilities…'
          : 'Proposition de sous-capabilities pour « ${parentCap.name} »…',
    );

    final stream = _aiService.streamTurn(
      stage: SpecForgeStage.specifications,
      prompt: prompt,
      speedMode: _speedMode,
      enforceJsonResponse: true,
      systemInstructionOverride:
          SystemCapabilitiesAiAgent.discoverySystemInstruction,
      staticGuideOverride: SystemCapabilitiesAiAgent.discoverySchemaGuide,
    );

    var accumulated = '';
    await for (final event in stream) {
      if (event.accumulatedText.isNotEmpty) {
        accumulated = event.accumulatedText;
      } else if (event.deltaText.isNotEmpty) {
        accumulated += event.deltaText;
      }
      if (accumulated.isNotEmpty) {
        onStatus?.call('Structuration des propositions IA…');
      }
    }

    return SystemCapabilitiesAiAgent.parseDiscoveryResponse(
      accumulated,
      catalog: _domainCatalog,
      domainId: domainId,
      serviceId: serviceId,
      parentCapabilityId: parentCap?.id,
      activeProject: _project,
      workspaceProjects: workspaceProjects,
    );
  }

  /// Applique et persiste les [selectedProposals] validées par l'utilisateur.
  Future<SystemCapabilitiesPatchResult> applySystemCapabilityProposals(
    String domainId,
    String serviceId,
    List<CapabilityProposal> selectedProposals,
  ) async {
    final applied = SystemCapabilitiesAiAgent.applyProposals(
      _domainCatalog,
      domainId: domainId,
      serviceId: serviceId,
      selectedProposals: selectedProposals,
      activeProject: _project,
      workspaceProjects: cachedWorkspaceProjects,
    );
    if (applied.hasChanges) {
      await updateDomainCatalog(applied.catalog);
    }
    return applied;
  }
}
